{ net.http_response_headers - what a server says before its answer: the status, and lines
  with names and values; and how long an answer may be kept.
  Ported from net/http/http_response_headers.h and .cc, Chromium 150.0.7871.323.
  Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  Several lines with the same name mean the same as one with all their values and commas
  between them, except for a few names. So 'a, b' in one line counts as two values here.

  What is different here:
  - It is a record and no object, and a copy of it can be changed without the other.
  - The lines are kept as names and values, and not as one text. How many spaces there
    were around them is forgotten. }
unit net.http_response_headers;

{$mode delphi}{$H+}{$modeswitch advancedrecords}

interface

uses base.time.time, net.http_util;

type
  { whether an answer that has been kept must be asked about before it is used }
  TValidationType = (VALIDATION_NONE, VALIDATION_ASYNCHRONOUS, VALIDATION_SYNCHRONOUS);

  { how long it is fresh, and for how long after that it will do while a new one is
    fetched }
  TFreshnessLifetimes = record
    Freshness, Staleness: TTimeDelta;
  end;

  THttpResponseHeaders = record
  private
    FVersion: THttpVersion;
    FStatusLine: RawByteString;
    FResponseCode: LongInt;
    FLines: TNameValues;
    { every value by itself, with the number of its line. The first one of a line has the
      name. }
    FParsed: array of record
      Line: LongInt;
      First: Boolean;
      Value: RawByteString;
    end;
    procedure ParseStatusLine(const Line: RawByteString; HasHeaders: Boolean);
    procedure Split;
    function FindHeader(From: SizeInt; const Name: RawByteString): SizeInt;
    function GetTimeValuedHeader(const Name: RawByteString; out Time: TTime): Boolean;
    function CacheControlSeconds(const Directive: RawByteString; out Value: TTimeDelta): Boolean;
  public
    { as HttpUtil.AssembleRawHeaders makes it, with a zero behind every line }
    class function FromRaw(const Raw: RawByteString): THttpResponseHeaders; static;
    { as it comes from the server }
    class function FromText(const Text: RawByteString): THttpResponseHeaders; static;
    { as HTTP/2 has them. Status is '200 OK', and the text may be missing. }
    class function Build(Version: THttpVersion; const Status: RawByteString;
      const Headers: TNameValues): THttpResponseHeaders; static;
    function ToRaw: RawByteString;

    { The values of a name one after the other; Iter begins with 0. }
    function EnumerateHeader(var Iter: SizeInt; const Name: RawByteString; out Value: RawByteString): Boolean;
    { the first of them; '' if there is none }
    function FirstValue(const Name: RawByteString): RawByteString;
    { all of them with ', ' between; False if there are none }
    function GetNormalizedHeader(const Name: RawByteString; out Value: RawByteString): Boolean;
    function HasHeader(const Name: RawByteString): Boolean;
    function HasHeaderValue(const Name, Value: RawByteString): Boolean;
    function HeadersContainMultipleCopiesOfField(const Name: RawByteString): Boolean;
    function GetStatusText: RawByteString;

    procedure AddHeader(const Name, Value: RawByteString);
    procedure SetHeader(const Name, Value: RawByteString);
    procedure RemoveHeader(const Name: RawByteString);
    procedure RemoveHeaders(const Names: array of RawByteString);
    procedure ReplaceStatusLine(const Line: RawByteString);
    { The server says that what we have is still good: takes over what is new in what it
      says now. }
    procedure Update(const NewHeaders: THttpResponseHeaders);

    procedure GetMimeTypeAndCharset(out MimeType, Charset: RawByteString);
    { 301, 302, 303, 307 or 308, with an address }
    function IsRedirect(out Location: RawByteString): Boolean;
    { whether the connection can be used again }
    function IsKeepAlive: Boolean;
    { -1 if there is none, or it is none }
    function GetContentLength: Int64;
    function GetInt64HeaderValue(const Name: RawByteString): Int64;
    function GetContentRangeFor206(out First, Last, InstanceLength: Int64): Boolean;
    function HasStrongValidators: Boolean;
    function HasValidators: Boolean;

    { ---- how long it may be kept, RFC 9111 ---- }
    function RequiresValidation(RequestTime, ResponseTime, CurrentTime: TTime): TValidationType;
    function GetFreshnessLifetimes(ResponseTime: TTime): TFreshnessLifetimes;
    function GetCurrentAge(RequestTime, ResponseTime, CurrentTime: TTime): TTimeDelta;
    function GetMaxAgeValue(out Value: TTimeDelta): Boolean;
    function GetStaleWhileRevalidateValue(out Value: TTimeDelta): Boolean;
    function GetAgeValue(out Value: TTimeDelta): Boolean;
    function GetDateValue(out Time: TTime): Boolean;
    function GetLastModifiedValue(out Time: TTime): Boolean;
    function GetExpiresValue(out Time: TTime): Boolean;

    property Version: THttpVersion read FVersion;
    property ResponseCode: LongInt read FResponseCode;
    property StatusLine: RawByteString read FStatusLine;
    property Lines: TNameValues read FLines;
  end;

function IsRedirectResponseCode(Code: LongInt): Boolean;

implementation

uses base.strings.string_view, base.strings.string_number_conversions;

function IsRedirectResponseCode(Code: LongInt): Boolean;
begin
  Result := (Code >= 301) and (Code <= 303) or (Code = 307) or (Code = 308);
end;

{ ---- reading ---- }

{ The number and the text. A server that says no number means 200. }
function ParseStatus(const S: RawByteString; var AppendTo: RawByteString): LongInt;
var I, Start: SizeInt;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] = ' ') do Inc(I);
  Start := I;
  while (I <= Length(S)) and (S[I] in ['0'..'9']) do Inc(I);
  if I = Start then
  begin
    AppendTo := AppendTo + ' 200';
    Exit(200);
  end;
  AppendTo := AppendTo + ' ' + Copy(S, Start, I - Start);
  Result := 0;
  StringToInt(SV(Copy(S, Start, I - Start)), Result);
  while (I <= Length(S)) and (S[I] = ' ') do Inc(I);
  Start := I;
  I := Length(S);
  while (I >= Start) and (S[I] = ' ') do Dec(I);
  if I >= Start then AppendTo := AppendTo + ' ' + Copy(S, Start, I - Start + 1);
end;

{ of 'HTTP/1.1 …'; 0.0 if there is none }
function ParseVersion(const Line: RawByteString): THttpVersion;
var Dot: SizeInt;
begin
  Result := HTTP_0_0;
  if not StartsWithNoCase(Line, 'http/') then Exit;
  Dot := Pos(RawByteString('.'), Line, 5);
  if (Dot = 0) or (Dot = Length(Line)) or not (Line[6] in ['0'..'9']) or not (Line[Dot + 1] in ['0'..'9']) then Exit;
  Result := (Ord(Line[6]) - 48) shl 8 or (Ord(Line[Dot + 1]) - 48);
end;

procedure THttpResponseHeaders.ParseStatusLine(const Line: RawByteString; HasHeaders: Boolean);
var
  Said: THttpVersion;
  Space: SizeInt;
begin
  Said := ParseVersion(Line);
  if (Said = HTTP_0_9) and not HasHeaders then
  begin
    FVersion := HTTP_0_9;
    FStatusLine := 'HTTP/0.9';
  end
  else if Said = HTTP_2_0 then
  begin
    FVersion := HTTP_2_0;
    FStatusLine := 'HTTP/2.0';
  end
  else if Said >= HTTP_1_1 then
  begin
    FVersion := HTTP_1_1;
    FStatusLine := 'HTTP/1.1';
  end
  else
  begin
    { whatever it is, it is treated as the oldest that has headers }
    FVersion := HTTP_1_0;
    FStatusLine := 'HTTP/1.0';
  end;
  Space := Pos(RawByteString(' '), Line);
  if Space = 0 then
  begin
    FStatusLine := FStatusLine + ' 200 OK';
    FResponseCode := 200;
  end
  else FResponseCode := ParseStatus(Copy(Line, Space + 1, MaxInt), FStatusLine);
end;

{ makes FParsed from FLines }
procedure THttpResponseHeaders.Split;
var
  I, J, N: SizeInt;
  Values: TStringArray;

  procedure Add(First: Boolean; const Value: RawByteString);
  begin
    if N = Length(FParsed) then SetLength(FParsed, 2 * N + 8);
    FParsed[N].Line := I;
    FParsed[N].First := First;
    FParsed[N].Value := Value;
    Inc(N);
  end;

begin
  FParsed := nil;
  N := 0;
  for I := 0 to High(FLines) do
    if (FLines[I].Value = '') or (Pos(RawByteString(','), FLines[I].Value) = 0) or
      IsNonCoalescingHeader(FLines[I].Name) then Add(True, FLines[I].Value)
    else
    begin
      Values := SplitValues(FLines[I].Value, ',', False);
      for J := 0 to High(Values) do Add(J = 0, Values[J]);
    end;
  SetLength(FParsed, N);
end;

class function THttpResponseHeaders.FromRaw(const Raw: RawByteString): THttpResponseHeaders;
var LineEnd: SizeInt;
begin
  LineEnd := Pos(RawByteString(#0), Raw);
  if LineEnd = 0 then
  begin
    Result.ParseStatusLine(Raw, False);
    Result.FLines := nil;
  end
  else
  begin
    Result.ParseStatusLine(Copy(Raw, 1, LineEnd - 1), (LineEnd < Length(Raw)) and (Raw[LineEnd + 1] <> #0));
    Result.FLines := ParseHeaderLines(Copy(Raw, LineEnd + 1, MaxInt), #0);
  end;
  Result.Split;
end;

class function THttpResponseHeaders.FromText(const Text: RawByteString): THttpResponseHeaders;
begin
  Result := FromRaw(AssembleRawHeaders(Text));
end;

class function THttpResponseHeaders.Build(Version: THttpVersion; const Status: RawByteString;
  const Headers: TNameValues): THttpResponseHeaders;
var I: SizeInt;
begin
  Result.FVersion := Version;
  Result.FStatusLine := 'HTTP/' + AnsiChar(48 + Version shr 8) + '.' + AnsiChar(48 + Version and $FF);
  Result.FResponseCode := ParseStatus(Status, Result.FStatusLine);
  Result.FLines := Copy(Headers);
  for I := 0 to High(Result.FLines) do Result.FLines[I].Value := TrimLWS(Result.FLines[I].Value);
  Result.Split;
end;

function THttpResponseHeaders.ToRaw: RawByteString;
var I: SizeInt;
begin
  Result := FStatusLine + #0;
  for I := 0 to High(FLines) do Result := Result + FLines[I].Name + ': ' + FLines[I].Value + #0;
  Result := Result + #0;
end;

{ ---- looking something up ---- }

{ the place in FParsed of the next line with this name, or -1 }
function THttpResponseHeaders.FindHeader(From: SizeInt; const Name: RawByteString): SizeInt;
begin
  for Result := From to High(FParsed) do
    if FParsed[Result].First and EqualsNoCase(FLines[FParsed[Result].Line].Name, Name) then Exit;
  Result := -1;
end;

function THttpResponseHeaders.EnumerateHeader(var Iter: SizeInt; const Name: RawByteString;
  out Value: RawByteString): Boolean;
var I: SizeInt;
begin
  Value := '';
  I := Iter;
  if I > High(FParsed) then Exit(False);
  { in the middle of a line it goes on there }
  if (I = 0) or FParsed[I].First then I := FindHeader(I, Name);
  if I < 0 then Exit(False);
  Iter := I + 1;
  Value := FParsed[I].Value;
  Result := True;
end;

function THttpResponseHeaders.FirstValue(const Name: RawByteString): RawByteString;
var Iter: SizeInt;
begin
  Iter := 0;
  EnumerateHeader(Iter, Name, Result);
end;

function THttpResponseHeaders.GetNormalizedHeader(const Name: RawByteString; out Value: RawByteString): Boolean;
var I: SizeInt;
begin
  Value := '';
  Result := False;
  for I := 0 to High(FLines) do
    if EqualsNoCase(FLines[I].Name, Name) then
    begin
      if Result then Value := Value + ', ';
      Value := Value + FLines[I].Value;
      Result := True;
    end;
end;

function THttpResponseHeaders.HasHeader(const Name: RawByteString): Boolean;
begin
  Result := FindHeader(0, Name) >= 0;
end;

function THttpResponseHeaders.HasHeaderValue(const Name, Value: RawByteString): Boolean;
var
  Iter: SizeInt;
  V: RawByteString;
begin
  Iter := 0;
  while EnumerateHeader(Iter, Name, V) do
    if EqualsNoCase(V, Value) then Exit(True);
  Result := False;
end;

{ Two different lengths in one answer are a sign that somebody tries to smuggle in a
  second one. }
function THttpResponseHeaders.HeadersContainMultipleCopiesOfField(const Name: RawByteString): Boolean;
var
  Iter: SizeInt;
  First, V: RawByteString;
begin
  Result := False;
  Iter := 0;
  if EnumerateHeader(Iter, Name, First) then
    while EnumerateHeader(Iter, Name, V) do
      if V <> First then Exit(True);
end;

function THttpResponseHeaders.GetStatusText: RawByteString;
var Space: SizeInt;
begin
  Space := Pos(RawByteString(' '), FStatusLine);
  Space := Pos(RawByteString(' '), FStatusLine, Space + 1);
  if Space = 0 then Result := '' else Result := Copy(FStatusLine, Space + 1, MaxInt);
end;

{ ---- changing something ---- }

procedure THttpResponseHeaders.AddHeader(const Name, Value: RawByteString);
begin
  SetLength(FLines, Length(FLines) + 1);
  FLines[High(FLines)].Name := Name;
  FLines[High(FLines)].Value := TrimLWS(Value);
  Split;
end;

procedure THttpResponseHeaders.RemoveHeaders(const Names: array of RawByteString);
var
  I, J: SizeInt;
  Kept: TNameValues;
  Keep: Boolean;
begin
  Kept := nil;
  for I := 0 to High(FLines) do
  begin
    Keep := True;
    for J := 0 to High(Names) do
      if EqualsNoCase(FLines[I].Name, Names[J]) then Keep := False;
    if Keep then System.Insert(FLines[I], Kept, MaxInt);
  end;
  FLines := Kept;
  Split;
end;

procedure THttpResponseHeaders.RemoveHeader(const Name: RawByteString);
begin
  RemoveHeaders([Name]);
end;

procedure THttpResponseHeaders.SetHeader(const Name, Value: RawByteString);
begin
  RemoveHeader(Name);
  AddHeader(Name, Value);
end;

procedure THttpResponseHeaders.ReplaceStatusLine(const Line: RawByteString);
begin
  ParseStatusLine(Line, FLines <> nil);
end;

{ What belongs to the connection, or to the content that has not been sent again, stays
  as it was. }
function ShouldUpdateHeader(const Name: RawByteString): Boolean;
const
  kNonUpdatedHeaders: array[0..18] of RawByteString = ('connection', 'proxy-connection', 'keep-alive',
    'www-authenticate', 'proxy-authenticate', 'proxy-authorization', 'te', 'trailer', 'transfer-encoding', 'upgrade',
    'content-location', 'content-md5', 'etag', 'content-encoding', 'content-range', 'content-type', 'content-length',
    'x-frame-options', 'x-xss-protection');
var I: LongInt;
begin
  for I := 0 to High(kNonUpdatedHeaders) do
    if EqualsNoCase(Name, kNonUpdatedHeaders[I]) then Exit(False);
  Result := not StartsWithNoCase(Name, 'x-content-') and not StartsWithNoCase(Name, 'x-webkit-');
end;

procedure THttpResponseHeaders.Update(const NewHeaders: THttpResponseHeaders);
var
  New: TNameValues;
  Names: array of RawByteString;
  I, N: SizeInt;
begin
  New := nil;
  Names := nil;
  for I := 0 to High(NewHeaders.FLines) do
    if ShouldUpdateHeader(NewHeaders.FLines[I].Name) then
    begin
      System.Insert(NewHeaders.FLines[I], New, MaxInt);
      System.Insert(NewHeaders.FLines[I].Name, Names, MaxInt);
    end;
  RemoveHeaders(Names);
  { the new ones come first }
  N := Length(New);
  SetLength(New, N + Length(FLines));
  for I := 0 to High(FLines) do New[N + I] := FLines[I];
  FLines := New;
  Split;
end;

{ ---- particular headers ---- }

procedure THttpResponseHeaders.GetMimeTypeAndCharset(out MimeType, Charset: RawByteString);
var
  Iter: SizeInt;
  Value, Boundary: RawByteString;
  HadCharset: Boolean;
begin
  MimeType := '';
  Charset := '';
  Boundary := '';
  HadCharset := False;
  Iter := 0;
  while EnumerateHeader(Iter, 'content-type', Value) do
    ParseContentType(Value, MimeType, Charset, HadCharset, Boundary);
end;

function THttpResponseHeaders.IsRedirect(out Location: RawByteString): Boolean;
const kHex: array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  I, J: SizeInt;
  V: RawByteString;
begin
  Location := '';
  if not IsRedirectResponseCode(FResponseCode) then Exit(False);
  { the first that is not empty }
  I := -1;
  repeat
    I := FindHeader(I + 1, 'location');
    if I < 0 then Exit(False);
    V := FParsed[I].Value;
  until V <> '';
  { Whatever is not ASCII is escaped as it is, because nobody says what it is. }
  for J := 1 to Length(V) do
    if V[J] < #$80 then Location := Location + V[J]
    else Location := Location + '%' + kHex[Ord(V[J]) shr 4] + kHex[Ord(V[J]) and 15];
  Result := True;
end;

function THttpResponseHeaders.IsKeepAlive: Boolean;
var
  Iter: SizeInt;
  Which: LongInt;
  V: RawByteString;
begin
  if FVersion < HTTP_1_0 then Exit(False);
  for Which := 0 to 1 do
  begin
    Iter := 0;
    while (Which = 0) and EnumerateHeader(Iter, 'connection', V) or
      (Which = 1) and EnumerateHeader(Iter, 'proxy-connection', V) do
    begin
      if EqualsNoCase(V, 'keep-alive') then Exit(True);
      if EqualsNoCase(V, 'close') then Exit(False);
    end;
  end;
  Result := FVersion <> HTTP_1_0;
end;

function THttpResponseHeaders.GetInt64HeaderValue(const Name: RawByteString): Int64;
var V: RawByteString;
begin
  V := FirstValue(Name);
  if (V = '') or (V[1] = '+') or not StringToInt64(SV(V), Result) or (Result < 0) then Result := -1;
end;

function THttpResponseHeaders.GetContentLength: Int64;
begin
  Result := GetInt64HeaderValue('content-length');
end;

function THttpResponseHeaders.GetContentRangeFor206(out First, Last, InstanceLength: Int64): Boolean;
begin
  Result := ParseContentRangeHeaderFor206(FirstValue('content-range'), First, Last, InstanceLength);
end;

function THttpResponseHeaders.HasStrongValidators: Boolean;
begin
  Result := net.http_util.HasStrongValidators(FVersion, FirstValue('etag'), FirstValue('last-modified'),
    FirstValue('date'));
end;

function THttpResponseHeaders.HasValidators: Boolean;
begin
  Result := net.http_util.HasValidators(FVersion, FirstValue('etag'), FirstValue('last-modified'));
end;

{ ---- how long it may be kept ---- }

function THttpResponseHeaders.GetTimeValuedHeader(const Name: RawByteString; out Time: TTime): Boolean;
var
  Iter: SizeInt;
  V: RawByteString;
begin
  Time := TTime.UnixEpoch;
  Iter := 0;
  if not EnumerateHeader(Iter, Name, V) then Exit(False);
  { 0 is no date, but means that it is over already }
  if (Name = 'expires') and (V = '0') then
  begin
    Time := TTime.Min;
    Exit(True);
  end;
  Result := TTime.FromUTCString(PAnsiChar(V), Time);
end;

function THttpResponseHeaders.GetDateValue(out Time: TTime): Boolean;
begin
  Result := GetTimeValuedHeader('date', Time);
end;

function THttpResponseHeaders.GetLastModifiedValue(out Time: TTime): Boolean;
begin
  Result := GetTimeValuedHeader('last-modified', Time);
end;

function THttpResponseHeaders.GetExpiresValue(out Time: TTime): Boolean;
begin
  Result := GetTimeValuedHeader('expires', Time);
end;

{ how long some cache on the way has had it }
function THttpResponseHeaders.GetAgeValue(out Value: TTimeDelta): Boolean;
var
  Iter, I: SizeInt;
  V: RawByteString;
  N: Int64;
begin
  Value := Seconds(Int64(0));
  Iter := 0;
  if not EnumerateHeader(Iter, 'age', V) or (V = '') then Exit(False);
  for I := 1 to Length(V) do
    if not (V[I] in ['0'..'9']) then Exit(False);
  if not StringToInt64(SV(V), N) or (N > High(LongWord)) then N := High(LongWord);
  Value := Seconds(N);
  Result := True;
end;

{ 'max-age=' and so on, with digits behind it. The first that is right counts. }
function THttpResponseHeaders.CacheControlSeconds(const Directive: RawByteString; out Value: TTimeDelta): Boolean;
var
  Iter, I: SizeInt;
  V: RawByteString;
  N: Int64;
  Ok: Boolean;
begin
  Value := Seconds(Int64(0));
  Iter := 0;
  while EnumerateHeader(Iter, 'cache-control', V) do
  begin
    if not StartsWithNoCase(V, Directive) then Continue;
    V := TrimLWS(Copy(V, Length(Directive) + 1, MaxInt));
    Ok := V <> '';
    for I := 1 to Length(V) do
      if not (V[I] in ['0'..'9']) then Ok := False;
    if not Ok then Continue;
    { too large a number becomes the largest }
    StringToInt64(SV(V), N);
    if N > TTimeDelta.FiniteMax.InSeconds then N := TTimeDelta.FiniteMax.InSeconds;
    Value := Seconds(N);
    Exit(True);
  end;
  Result := False;
end;

function THttpResponseHeaders.GetMaxAgeValue(out Value: TTimeDelta): Boolean;
begin
  Result := CacheControlSeconds('max-age=', Value);
end;

function THttpResponseHeaders.GetStaleWhileRevalidateValue(out Value: TTimeDelta): Boolean;
begin
  Result := CacheControlSeconds('stale-while-revalidate=', Value);
end;

function THttpResponseHeaders.GetFreshnessLifetimes(ResponseTime: TTime): TFreshnessLifetimes;
var
  MustRevalidate: Boolean;
  Date, Expires, Modified: TTime;
begin
  Result.Freshness := Seconds(Int64(0));
  Result.Staleness := Seconds(Int64(0));
  if HasHeaderValue('cache-control', 'no-cache') or HasHeaderValue('cache-control', 'no-store') or
    HasHeaderValue('pragma', 'no-cache') then Exit;
  MustRevalidate := HasHeaderValue('cache-control', 'must-revalidate');
  if not MustRevalidate then GetStaleWhileRevalidateValue(Result.Staleness);
  if GetMaxAgeValue(Result.Freshness) then Exit;
  if not GetDateValue(Date) then Date := ResponseTime;
  if GetExpiresValue(Expires) then
  begin
    if Expires > Date then Result.Freshness := Expires - Date;
    Exit;
  end;
  { The server says nothing. What has not changed for ten days will not change today:
    a tenth of the time since then. }
  if ((FResponseCode = 200) or (FResponseCode = 203) or (FResponseCode = 206)) and not MustRevalidate and
    GetLastModifiedValue(Modified) and (Modified <= Date) then
  begin
    Result.Freshness := (Date - Modified) / 10;
    Exit;
  end;
  { these are for ever }
  if (FResponseCode = 300) or (FResponseCode = 301) or (FResponseCode = 308) or (FResponseCode = 410) then
  begin
    Result.Freshness := TTimeDelta.Max;
    Result.Staleness := Seconds(Int64(0));
  end;
end;

function THttpResponseHeaders.GetCurrentAge(RequestTime, ResponseTime, CurrentTime: TTime): TTimeDelta;
var
  Date: TTime;
  Age, Apparent: TTimeDelta;
begin
  if not GetDateValue(Date) then Date := ResponseTime;
  GetAgeValue(Age);
  { how old it seems from the server's clock, or how old the caches say it is and the
    way took: whichever is more }
  Apparent := ResponseTime - Date;
  Age := Age + (ResponseTime - RequestTime);
  if Apparent > Age then Age := Apparent;
  if Age < Seconds(Int64(0)) then Age := Seconds(Int64(0));
  Result := Age + (CurrentTime - ResponseTime);
end;

function THttpResponseHeaders.RequiresValidation(RequestTime, ResponseTime, CurrentTime: TTime): TValidationType;
var
  Lifetimes: TFreshnessLifetimes;
  Age: TTimeDelta;
begin
  Lifetimes := GetFreshnessLifetimes(ResponseTime);
  if Lifetimes.Freshness.is_zero and Lifetimes.Staleness.is_zero then Exit(VALIDATION_SYNCHRONOUS);
  Age := GetCurrentAge(RequestTime, ResponseTime, CurrentTime);
  if Lifetimes.Freshness > Age then Exit(VALIDATION_NONE);
  if Lifetimes.Freshness + Lifetimes.Staleness > Age then Exit(VALIDATION_ASYNCHRONOUS);
  Result := VALIDATION_SYNCHRONOUS;
end;

end.
