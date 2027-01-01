{ net.http_cache - keeps answers, so that the same thing need not be sent twice.
  Ported from net/http/http_cache.cc, http_cache_transaction.cc, http_cache_util.cc and
  http_vary_data.cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A server says how long an answer stays fresh (Cache-Control, Expires). During that time
  it is taken from here. Later the server is asked whether it still holds, with the mark
  that it has given to it (ETag) or its date: 304 means yes, and nothing else is sent.

  THttpCacheTransaction is used like THttpNetworkTransaction, which it has within: Start,
  then Read until nothing comes.

  What is different here:
  - Answers are kept in memory only, 64 MB of them. The one that has not been used for
    longest goes first.
  - An answer is kept when all of it has come. Two questions for the same thing at the
    same time both go out; Chromium lets one wait for the other.
  - Parts of a file (Range) are neither kept nor taken from what is here.
  - stale-while-revalidate counts as stale. }
unit net.http_cache;

{$mode delphi}{$H+}{$pointermath on}

interface

uses
  url.gurl, base.time.time, net.http_response_headers, net.http_stream, net.spdy_session, net.http_network_session;

type
  { how a question treats what is kept }
  TCacheMode = (
    { as long as it is fresh }
    cmDefault,
    { asks the server in any case, but it may answer 304: for loading a page again }
    cmValidate,
    { doesn't look, but keeps the answer }
    cmBypass,
    { doesn't look, and keeps nothing }
    cmDisable,
    { takes what is there, however old: for going back }
    cmPreferCache);

  THttpCacheEntry = record
    Key: RawByteString;
    Headers: THttpResponseHeaders;
    { as it was sent, perhaps packed }
    Body: RawByteString;
    { when it was asked for, and when the answer came }
    RequestTime, ResponseTime: TTime;
    { what the question had in the headers that Vary names }
    VaryData: RawByteString;
    LastUsed: Int64;
  end;
  PHttpCacheEntry = ^THttpCacheEntry;

  THttpCache = class
  private
    FEntries: array of PHttpCacheEntry;
    FSize, FCount: Int64;
    function Find(const Key: RawByteString): SizeInt;
    procedure Remove(Index: SizeInt);
  public
    MaxSize: Int64;
    constructor Create;
    destructor Destroy; override;
    { nil if it is not there }
    function Lookup(const Key: RawByteString): PHttpCacheEntry;
    procedure Store(const Entry: THttpCacheEntry);
    procedure Doom(const Key: RawByteString);
    procedure Clear;
    property Size: Int64 read FSize;
  end;

  THttpCacheTransaction = class
  private type
    TState = (tsBegin, tsNetwork, tsFromCache, tsReading);
  private
    FCache: THttpCache;
    FSession: THttpNetworkSession;
    { FRequest: as it was asked; the one that goes out may have a condition as well }
    FRequest: THttpRequestInfo;
    FPriority: TRequestPriority;
    FMode: TCacheMode;
    FKey: RawByteString;
    FNetwork: THttpNetworkTransaction;
    FState: TState;
    { the answer that is kept, or the one that is about to be }
    FEntry: THttpCacheEntry;
    FIsConditional, FKeeps, FWasCached: Boolean;
    FReadAt: SizeInt;
    function RequiresValidation: Boolean;
    { adds the condition. False if the answer that is kept has nothing to ask about }
    function Conditionalize(var Request: THttpRequestInfo): Boolean;
    function BeginCache: LongInt;
    function TakeAnswer: LongInt;
  public
    Response: THttpResponseHeaders;
    { Partition: the site of the page in the address line. What one site has loaded is not to be seen by another, who
      could learn from the time it takes }
    constructor Create(Cache: THttpCache; Session: THttpNetworkSession; const Request: THttpRequestInfo;
      Mode: TCacheMode; const Partition: RawByteString = ''; Priority: TRequestPriority = LOWEST);
    destructor Destroy; override;
    function Start: LongInt;
    function Read(P: Pointer; Len: SizeInt): SizeInt;
    { it was here, and maybe the server has said that it still holds }
    property WasCached: Boolean read FWasCached;
    { nil if nobody was asked }
    property Network: THttpNetworkTransaction read FNetwork;
  end;

{ what the question has in the headers that the answer depends on. '*' if on more than that }
function VaryDataOf(const Request: THttpRequestInfo; const Response: THttpResponseHeaders): RawByteString;

implementation

uses
  net.net_errors, net.http_util;

const
  kDefaultMaxSize = 64 * 1024 * 1024;
  { nothing may take more than an eighth of it }
  kMaxShare = 8;

function VaryDataOf(const Request: THttpRequestInfo; const Response: THttpResponseHeaders): RawByteString;
var
  Iter: SizeInt;
  Name: RawByteString;
begin
  Result := '';
  Iter := 0;
  while Response.EnumerateHeader(Iter, 'vary', Name) do
  begin
    if Name = '*' then
      Exit('*');
    Result := Result + LowerCase(Name) + ':' + Request.GetHeader(Name) + #10;
  end;
end;

{ --- the store --- }

constructor THttpCache.Create;
begin
  inherited;
  MaxSize := kDefaultMaxSize;
end;

destructor THttpCache.Destroy;
begin
  Clear;
  inherited;
end;

{ They are sorted by their keys }
function THttpCache.Find(const Key: RawByteString): SizeInt;
var
  Low_, High_: SizeInt;
begin
  Low_ := 0;
  High_ := Length(FEntries);
  while Low_ < High_ do
  begin
    Result := (Low_ + High_) div 2;
    if FEntries[Result].Key < Key then
      Low_ := Result + 1
    else
      High_ := Result;
  end;
  Result := Low_;
end;

function SizeOfEntry(const Entry: THttpCacheEntry): Int64;
begin
  Result := Length(Entry.Body) + Length(Entry.Key) + Length(Entry.VaryData) + 1024;
end;

procedure THttpCache.Remove(Index: SizeInt);
begin
  Dec(FSize, SizeOfEntry(FEntries[Index]^));
  Dispose(FEntries[Index]);
  System.Delete(FEntries, Index, 1);
end;

function THttpCache.Lookup(const Key: RawByteString): PHttpCacheEntry;
var
  I: SizeInt;
begin
  I := Find(Key);
  if (I = Length(FEntries)) or (FEntries[I].Key <> Key) then
    Exit(nil);
  Result := FEntries[I];
  Inc(FCount);
  Result.LastUsed := FCount;
end;

procedure THttpCache.Store(const Entry: THttpCacheEntry);
var
  I, Oldest: SizeInt;
  New: PHttpCacheEntry;
begin
  Doom(Entry.Key);
  if SizeOfEntry(Entry) > MaxSize div kMaxShare then
    Exit;
  while (FEntries <> nil) and (FSize + SizeOfEntry(Entry) > MaxSize) do
  begin
    Oldest := 0;
    for I := 1 to High(FEntries) do
      if FEntries[I].LastUsed < FEntries[Oldest].LastUsed then
        Oldest := I;
    Remove(Oldest);
  end;
  System.New(New);
  New^ := Entry;
  Inc(FCount);
  New.LastUsed := FCount;
  System.Insert(New, FEntries, Find(Entry.Key));
  Inc(FSize, SizeOfEntry(Entry));
end;

procedure THttpCache.Doom(const Key: RawByteString);
var
  I: SizeInt;
begin
  I := Find(Key);
  if (I < Length(FEntries)) and (FEntries[I].Key = Key) then
    Remove(I);
end;

procedure THttpCache.Clear;
begin
  while FEntries <> nil do
    Remove(High(FEntries));
end;

{ --- one question --- }

constructor THttpCacheTransaction.Create(Cache: THttpCache; Session: THttpNetworkSession;
  const Request: THttpRequestInfo; Mode: TCacheMode; const Partition: RawByteString; Priority: TRequestPriority);
const
  { whoever sends one of these looks after it by themselves }
  kPassThrough: array[0..5] of RawByteString = ('range', 'if-range', 'if-modified-since', 'if-none-match',
    'if-unmodified-since', 'if-match');
var
  Name, Url: RawByteString;
begin
  inherited Create;
  FCache := Cache;
  FSession := Session;
  FRequest := Request;
  FMode := Mode;
  FPriority := Priority;
  Url := Request.Url.Spec;
  if Request.Url.HasRef then
    Url := Request.Url.GetWithoutRef.Spec;
  FKey := Partition + ' ' + Url;
  for Name in kPassThrough do
    if Request.HasHeader(Name) then
      FMode := cmDisable;
  { what a script says with these is meant for all on the way, so for us, too }
  if FMode in [cmDefault, cmValidate, cmPreferCache] then
    if EqualsNoCase(Request.GetHeader('cache-control'), 'no-cache') or
      EqualsNoCase(Request.GetHeader('pragma'), 'no-cache') then
      FMode := cmBypass
    else if EqualsNoCase(Request.GetHeader('cache-control'), 'max-age=0') then
      FMode := cmValidate;
end;

destructor THttpCacheTransaction.Destroy;
begin
  FNetwork.Free;
  inherited;
end;

function THttpCacheTransaction.RequiresValidation: Boolean;
begin
  if FEntry.VaryData <> '' then
    if (FEntry.VaryData = '*') or (FEntry.VaryData <> VaryDataOf(FRequest, FEntry.Headers)) then
      Exit(True);
  case FMode of
    cmPreferCache:
      Result := False;
    cmValidate:
      Result := True;
  else
    Result := FEntry.Headers.RequiresValidation(FEntry.RequestTime, FEntry.ResponseTime, TTime.Now) <>
      VALIDATION_NONE;
  end;
end;

function THttpCacheTransaction.Conditionalize(var Request: THttpRequestInfo): Boolean;
var
  Tag, Date: RawByteString;
  IsOther: Boolean;
begin
  if FEntry.Headers.ResponseCode <> 200 then
    Exit(False);
  Tag := '';
  { that mark is one of HTTP/1.1 }
  if FEntry.Headers.Version >= HTTP_1_1 then
    Tag := FEntry.Headers.FirstValue('etag');
  Date := FEntry.Headers.FirstValue('last-modified');
  IsOther := (FEntry.VaryData <> '') and ((FEntry.VaryData = '*') or
    (FEntry.VaryData <> VaryDataOf(FRequest, FEntry.Headers)));
  { it is an answer to another question: then only its mark can say that it is the same all the same }
  if IsOther then
    Date := '';
  if Tag <> '' then
    Request.SetHeader('If-None-Match', Tag);
  if Date <> '' then
    Request.SetHeader('If-Modified-Since', Date);
  Result := (Tag <> '') or (Date <> '');
end;

{ Finds out whom to ask. OK if it is all here }
function THttpCacheTransaction.BeginCache: LongInt;
var
  Entry: PHttpCacheEntry;
  Request: THttpRequestInfo;
  IsGet: Boolean;
begin
  Request := FRequest;
  IsGet := (FRequest.Method = 'GET') or (FRequest.Method = 'HEAD');
  FKeeps := (FRequest.Method = 'GET') and (FMode <> cmDisable);
  if IsGet and (FMode in [cmDefault, cmValidate, cmPreferCache]) then
  begin
    Entry := FCache.Lookup(FKey);
    if Entry <> nil then
    begin
      FEntry := Entry^;
      if not RequiresValidation then
      begin
        FState := tsFromCache;
        FWasCached := True;
        Response := FEntry.Headers;
        Exit(OK);
      end;
      FIsConditional := Conditionalize(Request);
    end;
  end;
  if not FIsConditional then
    FEntry := Default(THttpCacheEntry);
  FEntry.RequestTime := TTime.Now;
  FNetwork := THttpNetworkTransaction.Create(FSession, Request, FPriority);
  FState := tsNetwork;
  Result := ERR_IO_PENDING;
end;

{ The network has answered }
function THttpCacheTransaction.TakeAnswer: LongInt;
begin
  Result := OK;
  Response := FNetwork.Response;
  if FIsConditional and (Response.ResponseCode = 304) then
  begin
    { it still holds, and what the server has said now is newer }
    FEntry.Headers.Update(Response);
    FEntry.ResponseTime := TTime.Now;
    if FEntry.Headers.HasHeaderValue('cache-control', 'no-store') then
      FCache.Doom(FKey)
    else
      FCache.Store(FEntry);
    Response := FEntry.Headers;
    FState := tsFromCache;
    FWasCached := True;
    Exit;
  end;
  FState := tsReading;
  { after something has been changed there, what is kept is no longer true }
  if not FKeeps and (FMode <> cmDisable) and (FRequest.Method <> 'HEAD') and (FRequest.Method <> 'GET') and
    (Response.ResponseCode div 100 in [2, 3]) then
    FCache.Doom(FKey);
  FKeeps := FKeeps and not Response.HasHeaderValue('cache-control', 'no-store') and
    not (Response.ResponseCode in [206]) and (Response.ResponseCode <> 416) and (Response.ResponseCode <> 401) and
    (Response.ResponseCode <> 407);
  if (FRequest.Method = 'GET') and (FMode <> cmDisable) and not FKeeps then
    FCache.Doom(FKey);
  if FKeeps then
  begin
    FEntry.Key := FKey;
    FEntry.Headers := Response;
    FEntry.ResponseTime := TTime.Now;
    FEntry.VaryData := VaryDataOf(FRequest, Response);
    FEntry.Body := '';
  end;
end;

function THttpCacheTransaction.Start: LongInt;
begin
  if FState = tsBegin then
    if BeginCache = OK then
      Exit(OK);
  if FState <> tsNetwork then
    Exit(OK);
  Result := FNetwork.Start;
  if Result = OK then
    Result := TakeAnswer;
end;

function THttpCacheTransaction.Read(P: Pointer; Len: SizeInt): SizeInt;
var
  Old: SizeInt;
begin
  if FState = tsFromCache then
  begin
    if FRequest.Method = 'HEAD' then
      Exit(0);
    Result := Length(FEntry.Body) - FReadAt;
    if Result > Len then
      Result := Len;
    if Result > 0 then
      Move(FEntry.Body[FReadAt + 1], P^, Result);
    Inc(FReadAt, Result);
    Exit;
  end;
  Result := FNetwork.Read(P, Len);
  if not FKeeps then
    Exit;
  if Result > 0 then
  begin
    { more than would be kept is not collected }
    Old := FReadAt;
    if Old + Result > FCache.MaxSize div kMaxShare then
    begin
      FKeeps := False;
      FEntry.Body := '';
      Exit;
    end;
    if Old + Result > Length(FEntry.Body) then
      SetLength(FEntry.Body, (Old + Result) * 3 div 2);
    Move(P^, FEntry.Body[Old + 1], Result);
    Inc(FReadAt, Result);
  end
  else if Result = 0 then
  begin
    FKeeps := False;
    SetLength(FEntry.Body, FReadAt);
    FCache.Store(FEntry);
  end
  else if Result <> ERR_IO_PENDING then
    FKeeps := False;
end;

end.
