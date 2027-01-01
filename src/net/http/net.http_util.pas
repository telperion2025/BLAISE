{ net.http_util - the small rules of how HTTP is written: names and values, lists with
  commas, quotation marks, dates, types.
  Ported from net/http/http_util.h and .cc, and ParseMimeType of net/base/mime_util.cc,
  Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: texts are strings and not views of them, and what is taken
  apart comes as a list instead of one piece at a time. }
unit net.http_util;

{$mode delphi}{$H+}{$pointermath on}

interface

uses base.time.time, url.gurl;

type
  TStringArray = array of RawByteString;

  { HTTP/1.1 is $0101, so that they can be compared }
  THttpVersion = type Word;

  TNameValue = record
    Name, Value: RawByteString;
  end;
  TNameValues = array of TNameValue;

const
  HTTP_0_0 = THttpVersion(0);
  HTTP_0_9 = THttpVersion($0009);
  HTTP_1_0 = THttpVersion($0100);
  HTTP_1_1 = THttpVersion($0101);
  HTTP_2_0 = THttpVersion($0200);

{ ---- letters and words ---- }

{ "Linear white space": a space or a tab }
function IsLWS(C: AnsiChar): Boolean; inline;
function TrimLWS(const S: RawByteString): RawByteString;
function EqualsNoCase(const A, B: RawByteString): Boolean;
function StartsWithNoCase(const S, Prefix: RawByteString): Boolean;
{ what a token is made of: names of headers, methods, and values without quotation marks }
function IsTokenChar(C: AnsiChar): Boolean;
function IsToken(const S: RawByteString): Boolean;
function IsValidHeaderName(const Name: RawByteString): Boolean;
{ Without zeros and ends of lines: these could begin a header of their own. }
function IsValidHeaderValue(const Value: RawByteString): Boolean;
{ The text between quotation marks, where a backslash makes the next character an
  ordinary one; or just the text if there are none. }
function Unquote(const S: RawByteString): RawByteString;
{ False if it is not properly within quotation marks }
function StrictUnquote(const S: RawByteString; out Unquoted: RawByteString): Boolean;
function Quote(const S: RawByteString): RawByteString;

{ ---- lists ---- }

{ the pieces between Delimiter, without white space around them. A delimiter between
  quotation marks does not count. }
function SplitValues(const S: RawByteString; Delimiter: AnsiChar; IgnoreEmpty: Boolean = True): TStringArray;
{ name=value;name="value" … False if there is something that is not like that; then Pairs
  has those before it. OptionalValues: a name alone will do. StrictQuotes: the quotation
  marks must be right. }
function ParseNameValuePairs(const S: RawByteString; Delimiter: AnsiChar; out Pairs: TNameValues;
  OptionalValues: Boolean = False; StrictQuotes: Boolean = False): Boolean;
{ goes through 'name: value' in lines, and passes over what is none }
function ParseHeaderLines(const S: RawByteString; const Delimiters: RawByteString): TNameValues;

{ ---- methods and headers ---- }

{ these change nothing on the server }
function IsMethodSafe(const Method: RawByteString): Boolean;
{ these may be sent twice: the second time changes nothing }
function IsMethodIdempotent(const Method: RawByteString): Boolean;
{ whether a page may set this header itself }
function IsSafeHeader(const Name, Value: RawByteString): Boolean;
{ headers whose values may have commas in them, and are no lists }
function IsNonCoalescingHeader(const Name: RawByteString): Boolean;

{ ---- what is in particular headers ---- }

{ 'text/html; charset=utf-8' taken apart. False without a slash. }
function ParseMimeType(const S: RawByteString; out MimeType: RawByteString; out Params: TNameValues): Boolean;
{ A Content-Type. There may be several, and then the last one that says something counts:
  so MimeType, Charset and HadCharset go from one to the next. }
procedure ParseContentType(const S: RawByteString; var MimeType, Charset: RawByteString; var HadCharset: Boolean;
  var Boundary: RawByteString);
{ 'bytes 0-50/51' }
function ParseContentRangeHeaderFor206(const S: RawByteString; out First, Last, InstanceLength: Int64): Boolean;
{ a number of seconds, or a date }
function ParseRetryAfterHeader(const S: RawByteString; Now: TTime; var RetryAfter: TTimeDelta): Boolean;
{ which ways to compress an answer has gone through; False if it is not a list of them }
function ParseContentEncoding(const S: RawByteString; out Encodings: TStringArray): Boolean;
{ 'Tue, 15 Nov 1994 08:12:31 GMT' }
function TimeFormatHTTP(Time: TTime): RawByteString;
{ From 'de-DE,en' makes 'de-DE,de,en', }
function ExpandLanguageList(const Preferences: RawByteString): RawByteString;
{ and from that 'de-DE,de;q=0.9,en;q=0.8'. }
function GenerateAcceptLanguageHeader(const List: RawByteString): RawByteString;

{ ---- whether an answer that is kept can be asked about again ----
  A strong validator says that two answers are the same to the byte. '' stands for a
  header that is not there. }
function HasStrongValidators(Version: THttpVersion; const Etag, LastModified, Date: RawByteString): Boolean;
function HasValidators(Version: THttpVersion; const Etag, LastModified: RawByteString): Boolean;

{ ---- an answer as it comes ----
  Places are counted from 1, and 0 is nowhere. }

{ where 'HTTP' begins: there may be up to four bytes of rubbish before it }
function LocateStartOfStatusLine(P: PAnsiChar; Len: SizeInt): SizeInt;
{ how many bytes there are up to the empty line behind the headers, with it }
function LocateEndOfHeaders(P: PAnsiChar; Len: SizeInt; From: SizeInt = 0): SizeInt;
{ the same for headers that come after others, of which there may be none }
function LocateEndOfAdditionalHeaders(P: PAnsiChar; Len: SizeInt; From: SizeInt = 0): SizeInt;
{ Lines with a zero behind each, and one more at the end, with lines that go on in the
  next one put together. }
function AssembleRawHeaders(const Input: RawByteString): RawByteString;

{ 'GET /path HTTP/1.1' with the end of the line. A proxy needs the whole address. }
function GenerateRequestLine(const Method: RawByteString; const Url: TGURL; ToProxy: Boolean): RawByteString;
{ the address without the name and password in it, and without the part behind # }
function SpecForRequest(const Url: TGURL): RawByteString;

implementation

uses base.strings.string_view, base.strings.string_number_conversions, net.url_util;

function IsLWS(C: AnsiChar): Boolean;
begin
  Result := (C = ' ') or (C = #9);
end;

function TrimLWS(const S: RawByteString): RawByteString;
var A, B: SizeInt;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and IsLWS(S[A]) do Inc(A);
  while (B >= A) and IsLWS(S[B]) do Dec(B);
  if (A = 1) and (B = Length(S)) then Result := S else Result := Copy(S, A, B - A + 1);
end;

function Lower(C: AnsiChar): AnsiChar; inline;
begin
  if C in ['A'..'Z'] then Result := AnsiChar(Ord(C) + 32) else Result := C;
end;

function StartsWithNoCase(const S, Prefix: RawByteString): Boolean;
var I: SizeInt;
begin
  if Length(S) < Length(Prefix) then Exit(False);
  for I := 1 to Length(Prefix) do
    if Lower(S[I]) <> Lower(Prefix[I]) then Exit(False);
  Result := True;
end;

function EqualsNoCase(const A, B: RawByteString): Boolean;
begin
  Result := (Length(A) = Length(B)) and StartsWithNoCase(A, B);
end;

{ whether S is one of these }
function IsOneOf(const S: RawByteString; const List: array of RawByteString): Boolean;
var I: LongInt;
begin
  for I := 0 to High(List) do
    if EqualsNoCase(S, List[I]) then Exit(True);
  Result := False;
end;

function IsTokenChar(C: AnsiChar): Boolean;
begin
  Result := not (C in [#0..' ', #$7F..#$FF, '(', ')', '<', '>', '@', ',', ';', ':', '\', '"', '/', '[', ']', '?', '=',
    #$7B, #$7D]);
end;

function IsToken(const S: RawByteString): Boolean;
var I: SizeInt;
begin
  if S = '' then Exit(False);
  for I := 1 to Length(S) do
    if not IsTokenChar(S[I]) then Exit(False);
  Result := True;
end;

function IsValidHeaderName(const Name: RawByteString): Boolean;
begin
  Result := IsToken(Name);
end;

function IsValidHeaderValue(const Value: RawByteString): Boolean;
var I: SizeInt;
begin
  for I := 1 to Length(Value) do
    if Value[I] in [#0, #10, #13] then Exit(False);
  Result := True;
end;

function UnquoteImpl(const S: RawByteString; Strict: Boolean; out Unquoted: RawByteString): Boolean;
var
  I, N: SizeInt;
  Escaped: Boolean;
begin
  Unquoted := '';
  if (Length(S) < 2) or (S[1] <> '"') or (S[Length(S)] <> '"') then Exit(False);
  Escaped := False;
  SetLength(Unquoted, Length(S));
  N := 0;
  for I := 2 to Length(S) - 1 do
  begin
    if (S[I] = '\') and not Escaped then
    begin
      Escaped := True;
      Continue;
    end;
    { one in the middle }
    if Strict and not Escaped and (S[I] = '"') then Exit(False);
    Escaped := False;
    Inc(N);
    Unquoted[N] := S[I];
  end;
  { the last one was meant to be an ordinary character }
  if Strict and Escaped then Exit(False);
  SetLength(Unquoted, N);
  Result := True;
end;

function Unquote(const S: RawByteString): RawByteString;
begin
  if not UnquoteImpl(S, False, Result) then Result := S;
end;

function StrictUnquote(const S: RawByteString; out Unquoted: RawByteString): Boolean;
begin
  Result := UnquoteImpl(S, True, Unquoted);
end;

function Quote(const S: RawByteString): RawByteString;
var I: SizeInt;
begin
  Result := '"';
  for I := 1 to Length(S) do
  begin
    if S[I] in ['"', '\'] then Result := Result + '\';
    Result := Result + S[I];
  end;
  Result := Result + '"';
end;

{ ---- lists ---- }

function SplitValues(const S: RawByteString; Delimiter: AnsiChar; IgnoreEmpty: Boolean): TStringArray;
var
  I, Start, N: SizeInt;
  InQuotes, Escaped: Boolean;

  procedure Add(Behind: SizeInt);
  var Piece: RawByteString;
  begin
    Piece := TrimLWS(Copy(S, Start, Behind - Start));
    if IgnoreEmpty and (Piece = '') then Exit;
    if N = Length(Result) then SetLength(Result, 2 * N + 4);
    Result[N] := Piece;
    Inc(N);
  end;

begin
  Result := nil;
  N := 0;
  Start := 1;
  InQuotes := False;
  Escaped := False;
  for I := 1 to Length(S) do
    if InQuotes then
    begin
      if Escaped then Escaped := False
      else if S[I] = '\' then Escaped := True
      else if S[I] = '"' then InQuotes := False;
    end
    else if S[I] = Delimiter then
    begin
      Add(I);
      Start := I + 1;
    end
    else if S[I] = '"' then InQuotes := True;
  Add(Length(S) + 1);
  SetLength(Result, N);
end;

function ParseNameValuePairs(const S: RawByteString; Delimiter: AnsiChar; out Pairs: TNameValues; OptionalValues,
  StrictQuotes: Boolean): Boolean;
var
  Pieces: TStringArray;
  I, Equals: SizeInt;
  Name, Value, Unquoted: RawByteString;
begin
  Pairs := nil;
  Result := False;
  Pieces := SplitValues(S, Delimiter);
  for I := 0 to High(Pieces) do
  begin
    Equals := Pos(RawByteString('='), Pieces[I]);
    { a value without a name, or a name without a value }
    if (Equals = 1) or ((Equals = 0) and not OptionalValues) then Exit;
    Value := '';
    if Equals = 0 then Name := TrimLWS(Pieces[I])
    else
    begin
      Name := TrimLWS(Copy(Pieces[I], 1, Equals - 1));
      if Pos(RawByteString('"'), Name) > 0 then Exit;
      Value := TrimLWS(Copy(Pieces[I], Equals + 1, MaxInt));
      if Value = '' then Exit;
      if Value[1] = '"' then
        if StrictQuotes then
        begin
          if not StrictUnquote(Value, Unquoted) then Exit;
          Value := Unquoted;
        end
        { the second one has been forgotten: some servers do that }
        else if (Length(Value) = 1) or (Value[Length(Value)] <> '"') then Delete(Value, 1, 1)
        else Value := Unquote(Value);
    end;
    SetLength(Pairs, Length(Pairs) + 1);
    Pairs[High(Pairs)].Name := Name;
    Pairs[High(Pairs)].Value := Value;
  end;
  Result := True;
end;

function ParseHeaderLines(const S, Delimiters: RawByteString): TNameValues;
var
  I, Start, Colon: SizeInt;
  Line, Name: RawByteString;
begin
  Result := nil;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (Pos(S[I], Delimiters) > 0) then
    begin
      Line := Copy(S, Start, I - Start);
      Start := I + 1;
      Colon := Pos(RawByteString(':'), Line);
      { a line that begins with white space belongs to the one before, and here there is
        none that it could }
      if (Colon <= 1) or IsLWS(Line[1]) then Continue;
      Name := TrimLWS(Copy(Line, 1, Colon - 1));
      if not IsToken(Name) then Continue;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)].Name := Name;
      Result[High(Result)].Value := TrimLWS(Copy(Line, Colon + 1, MaxInt));
    end;
end;

{ ---- methods and headers ---- }

function IsMethodSafe(const Method: RawByteString): Boolean;
begin
  Result := (Method = 'GET') or (Method = 'HEAD') or (Method = 'OPTIONS') or (Method = 'TRACE');
end;

function IsMethodIdempotent(const Method: RawByteString): Boolean;
begin
  Result := IsMethodSafe(Method) or (Method = 'PUT') or (Method = 'DELETE');
end;

function IsSafeHeader(const Name, Value: RawByteString): Boolean;
var
  Methods: TStringArray;
  I: SizeInt;
begin
  if StartsWithNoCase(Name, 'proxy-') or StartsWithNoCase(Name, 'sec-') then Exit(False);
  if IsOneOf(Name, ['accept-charset', 'accept-encoding', 'access-control-request-headers',
    'access-control-request-method', 'access-control-request-private-network', 'connection', 'content-length',
    'cookie', 'cookie2', 'date', 'dnt', 'expect', 'host', 'keep-alive', 'origin', 'referer', 'set-cookie', 'te',
    'trailer', 'transfer-encoding', 'upgrade', 'user-agent', 'via']) then Exit(False);
  { some servers take these for the method }
  if IsOneOf(Name, ['x-http-method', 'x-http-method-override', 'x-method-override']) then
  begin
    Methods := SplitValues(Value, ',');
    for I := 0 to High(Methods) do
      if IsOneOf(Methods[I], ['connect', 'trace', 'track']) then Exit(False);
  end;
  Result := True;
end;

function IsNonCoalescingHeader(const Name: RawByteString): Boolean;
begin
  Result := IsOneOf(Name, ['date', 'expires', 'last-modified', 'location', 'retry-after', 'set-cookie',
    'www-authenticate', 'proxy-authenticate', 'strict-transport-security']);
end;

{ ---- particular headers ---- }

function ParseMimeType(const S: RawByteString; out MimeType: RawByteString; out Params: TNameValues): Boolean;
var
  I, First, Last, Slash: SizeInt;
  Name, Value: RawByteString;

  procedure SkipSpace;
  begin
    while (I <= Length(S)) and IsLWS(S[I]) do Inc(I);
  end;

  { to the next of these two, or behind the end }
  procedure SkipTo(A, B: AnsiChar);
  begin
    while (I <= Length(S)) and (S[I] <> A) and (S[I] <> B) do Inc(I);
  end;

begin
  MimeType := '';
  Params := nil;
  I := 1;
  SkipSpace;
  First := I;
  while (I <= Length(S)) and not (S[I] in [' ', #9, ';', '(']) do Inc(I);
  Slash := Pos(RawByteString('/'), S);
  if (Slash = 0) or (Slash > I) then Exit(False);
  MimeType := Copy(S, First, I - First);
  SkipTo(';', ';');
  while I <= Length(S) do
  begin
    Inc(I);
    SkipSpace;
    First := I;
    SkipTo(';', '=');
    if (I > Length(S)) or (S[I] = ';') then Continue;
    Name := Copy(S, First, I - First);
    Inc(I);
    SkipSpace;
    if (I > Length(S)) or (S[I] = ';') then Continue;
    Value := '';
    if S[I] <> '"' then
    begin
      First := I;
      SkipTo(';', ';');
      Last := I - 1;
      while (Last >= First) and IsLWS(S[Last]) do Dec(Last);
      Value := Copy(S, First, Last - First + 1);
    end
    else
    begin
      Inc(I);
      while (I <= Length(S)) and (S[I] <> '"') do
      begin
        if (S[I] = '\') and (I < Length(S)) then Inc(I);
        Value := Value + S[I];
        Inc(I);
      end;
      SkipTo(';', ';');
    end;
    SetLength(Params, Length(Params) + 1);
    Params[High(Params)].Name := Name;
    Params[High(Params)].Value := Value;
  end;
  Result := True;
end;

procedure ParseContentType(const S: RawByteString; var MimeType, Charset: RawByteString; var HadCharset: Boolean;
  var Boundary: RawByteString);
var
  NewType, NewCharset: RawByteString;
  Params: TNameValues;
  I: SizeInt;
  TypeHasCharset, TypeHasBoundary, Same: Boolean;
begin
  if not ParseMimeType(S, NewType, Params) or (S = '*/*') then Exit;
  NewCharset := '';
  TypeHasCharset := False;
  TypeHasBoundary := False;
  { the first of each name counts }
  for I := 0 to High(Params) do
    if not TypeHasCharset and EqualsNoCase(Params[I].Name, 'charset') then
    begin
      TypeHasCharset := True;
      NewCharset := TrimLWS(Params[I].Value);
    end
    else if not TypeHasBoundary and EqualsNoCase(Params[I].Name, 'boundary') then
    begin
      TypeHasBoundary := True;
      Boundary := TrimLWS(Params[I].Value);
    end;
  Same := EqualsNoCase(NewType, MimeType);
  if not Same then MimeType := LowerCase(NewType);
  { another type takes the character set of the one before away }
  if (not Same and HadCharset) or TypeHasCharset then
  begin
    HadCharset := True;
    Charset := LowerCase(NewCharset);
  end;
end;

function ParseContentRangeHeaderFor206(const S: RawByteString; out First, Last, InstanceLength: Int64): Boolean;
var
  Text: RawByteString;
  Space, Minus, Slash: SizeInt;

  function Number(A, B: SizeInt; out V: Int64): Boolean;
  begin
    V := -1;
    Result := StringToInt64(SV(TrimLWS(Copy(Text, A, B - A))), V);
  end;

begin
  Text := TrimLWS(S);
  Space := Pos(RawByteString(' '), Text);
  Minus := Pos(RawByteString('-'), Text, Space + 1);
  Slash := Pos(RawByteString('/'), Text, Minus + 1);
  Result := (Space > 0) and EqualsNoCase(TrimLWS(Copy(Text, 1, Space - 1)), 'bytes') and (Minus > 0) and (Slash > 0) and
    Number(Space + 1, Minus, First) and (First >= 0) and Number(Minus + 1, Slash, Last) and (Last >= First) and
    Number(Slash + 1, Length(Text) + 1, InstanceLength) and (InstanceLength > Last);
  if not Result then
  begin
    First := -1;
    Last := -1;
    InstanceLength := -1;
  end;
end;

{ digits only, and at most 2^32 - 1 }
function IsUint32(const S: RawByteString; out V: Int64): Boolean;
var I: SizeInt;
begin
  V := 0;
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then Exit(False);
  Result := Result and StringToInt64(SV(S), V) and (V <= High(LongWord));
end;

function ParseRetryAfterHeader(const S: RawByteString; Now: TTime; var RetryAfter: TTimeDelta): Boolean;
var
  V: Int64;
  Time: TTime;
  Interval: TTimeDelta;
begin
  if IsUint32(S, V) then Interval := Seconds(V)
  else if TTime.FromUTCString(PAnsiChar(S), Time) then Interval := Time - Now
  else Exit(False);
  if Interval < Seconds(Int64(0)) then Exit(False);
  RetryAfter := Interval;
  Result := True;
end;

function ParseContentEncoding(const S: RawByteString; out Encodings: TStringArray): Boolean;
var
  I, J, Start: SizeInt;
  Piece: RawByteString;
begin
  Encodings := nil;
  for I := 1 to Length(S) do
    if S[I] in ['"', '=', ';', '*'] then Exit(False);
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = ',') then
    begin
      if I > Start then
      begin
        Piece := TrimLWS(Copy(S, Start, I - Start));
        for J := 1 to Length(Piece) do
          if IsLWS(Piece[J]) then Exit(False);
        System.Insert(LowerCase(Piece), Encodings, MaxInt);
      end;
      Start := I + 1;
    end;
  Result := True;
end;

function TimeFormatHTTP(Time: TTime): RawByteString;
const
  kWeekdayName: array[0..6] of RawByteString = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  kMonthName: array[1..12] of RawByteString = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct',
    'Nov', 'Dec');
var E: TTime.TExploded;

  function Digits(V, Width: LongInt): RawByteString;
  begin
    Str(V, Result);
    while Length(Result) < Width do Result := '0' + Result;
  end;

begin
  Time.UTCExplode(E);
  Result := kWeekdayName[E.day_of_week] + ', ' + Digits(E.day_of_month, 2) + ' ' + kMonthName[E.month] + ' ' +
    Digits(E.year, 4) + ' ' + Digits(E.hour, 2) + ':' + Digits(E.minute, 2) + ':' + Digits(E.second, 2) + ' GMT';
end;

{ 'de' of 'de-DE' }
function GetBaseLanguageCode(const Language: RawByteString): RawByteString;
var Minus: SizeInt;
begin
  Minus := Pos(RawByteString('-'), Language);
  if Minus > 0 then Result := TrimLWS(Copy(Language, 1, Minus - 1)) else Result := TrimLWS(Language);
end;

function ExpandLanguageList(const Preferences: RawByteString): RawByteString;
var
  Languages, Seen: TStringArray;
  I, Start: SizeInt;
  Base: RawByteString;

  procedure Add(const Language: RawByteString);
  var J: SizeInt;
  begin
    for J := 0 to High(Seen) do
      if Seen[J] = Language then Exit;
    if Result <> '' then Result := Result + ',';
    Result := Result + Language;
    System.Insert(Language, Seen, MaxInt);
  end;

begin
  Result := '';
  if Preferences = '' then Exit;
  Languages := nil;
  Seen := nil;
  Start := 1;
  for I := 1 to Length(Preferences) + 1 do
    if (I > Length(Preferences)) or (Preferences[I] = ',') then
    begin
      System.Insert(TrimLWS(Copy(Preferences, Start, I - Start)), Languages, MaxInt);
      Start := I + 1;
    end;
  for I := 0 to High(Languages) do
  begin
    Add(Languages[I]);
    Base := GetBaseLanguageCode(Languages[I]);
    { x and i stand before languages that have no code }
    if (Base = 'x') or (Base = 'i') then Continue;
    { after the last of those with the same beginning }
    if (I = High(Languages)) or (GetBaseLanguageCode(Languages[I + 1]) <> Base) then Add(Base);
  end;
end;

function GenerateAcceptLanguageHeader(const List: RawByteString): RawByteString;
var
  I, Start: SizeInt;
  Q: LongInt;
begin
  Result := '';
  Q := 10;
  Start := 1;
  for I := 1 to Length(List) + 1 do
    if (I > Length(List)) or (List[I] = ',') then
    begin
      if I > Start then
      begin
        if Q = 10 then Result := Copy(List, Start, I - Start)
        else Result := Result + ',' + Copy(List, Start, I - Start) + ';q=0.' + AnsiChar(48 + Q);
        if Q > 1 then Dec(Q);
      end;
      Start := I + 1;
    end;
end;

function HasStrongValidators(Version: THttpVersion; const Etag, LastModified, Date: RawByteString): Boolean;
var
  Slash: SizeInt;
  Modified, Sent: TTime;
begin
  if Version < HTTP_1_1 then Exit(False);
  if Etag <> '' then
  begin
    { W/"…" is a weak one }
    Slash := Pos(RawByteString('/'), Etag);
    if (Slash <= 1) or not EqualsNoCase(TrimLWS(Copy(Etag, 1, Slash - 1)), 'w') then Exit(True);
  end;
  if not TTime.FromString(PAnsiChar(LastModified), Modified) or not TTime.FromString(PAnsiChar(Date), Sent) then
    Exit(False);
  { It could have changed twice within the same second, but not if that was long ago. }
  Result := (Sent - Modified).InSeconds >= 60;
end;

function HasValidators(Version: THttpVersion; const Etag, LastModified: RawByteString): Boolean;
var Modified: TTime;
begin
  if Version < HTTP_1_0 then Exit(False);
  if TTime.FromString(PAnsiChar(LastModified), Modified) then Exit(True);
  Result := (Version >= HTTP_1_1) and (Etag <> '');
end;

{ ---- an answer as it comes ---- }

function LocateStartOfStatusLine(P: PAnsiChar; Len: SizeInt): SizeInt;
var I: SizeInt;
begin
  for I := 0 to 4 do
    if (I + 4 <= Len) and (Lower(P[I]) = 'h') and (Lower(P[I + 1]) = 't') and (Lower(P[I + 2]) = 't') and
      (Lower(P[I + 3]) = 'p') then Exit(I + 1);
  Result := 0;
end;

function LocateEndOfHeadersHelper(P: PAnsiChar; Len, From: SizeInt; AcceptEmpty: Boolean): SizeInt;
var
  I: SizeInt;
  Last: AnsiChar;
  WasLf: Boolean;
begin
  if AcceptEmpty then Last := #10 else Last := #0;
  WasLf := AcceptEmpty;
  for I := From to Len - 1 do
  begin
    if P[I] = #10 then
    begin
      if WasLf then Exit(I + 1);
      WasLf := True;
    end
    else if (P[I] <> #13) or (Last <> #10) then WasLf := False;
    Last := P[I];
  end;
  Result := 0;
end;

function LocateEndOfHeaders(P: PAnsiChar; Len, From: SizeInt): SizeInt;
begin
  Result := LocateEndOfHeadersHelper(P, Len, From, False);
end;

function LocateEndOfAdditionalHeaders(P: PAnsiChar; Len, From: SizeInt): SizeInt;
begin
  Result := LocateEndOfHeadersHelper(P, Len, From, True);
end;

{ Only a line with a name can go on in the next one. }
function IsLineSegmentContinuable(const Line: RawByteString): Boolean;
begin
  Result := (Pos(RawByteString(':'), Line) > 1) and not IsLWS(Line[1]);
end;

function AssembleRawHeaders(const Input: RawByteString): RawByteString;
var
  I, Start, First: SizeInt;
  Line: RawByteString;
  Continuable: Boolean;

  { zeros are left out, since they stand for the ends of lines here }
  procedure Add(const S: RawByteString);
  var
    J, N: SizeInt;
    T: RawByteString;
  begin
    T := S;
    N := 0;
    for J := 1 to Length(T) do
      if T[J] <> #0 then
      begin
        Inc(N);
        T[N] := T[J];
      end;
    SetLength(T, N);
    Result := Result + T;
  end;

begin
  Result := '';
  Start := LocateStartOfStatusLine(PAnsiChar(Input), Length(Input));
  if Start = 0 then Start := 1;
  I := Start;
  while (I <= Length(Input)) and not (Input[I] in [#10, #13]) do Inc(I);
  Add(Copy(Input, Start, I - Start));
  Continuable := False;
  while I <= Length(Input) do
  begin
    if Input[I] in [#10, #13] then
    begin
      Inc(I);
      Continue;
    end;
    Start := I;
    while (I <= Length(Input)) and not (Input[I] in [#10, #13]) do Inc(I);
    Line := Copy(Input, Start, I - Start);
    if Continuable and IsLWS(Line[1]) then
    begin
      First := 1;
      while (First <= Length(Line)) and IsLWS(Line[First]) do Inc(First);
      Result := Result + ' ';
      Add(Copy(Line, First, MaxInt));
    end
    else
    begin
      Result := Result + #0;
      Add(Line);
      Continuable := IsLineSegmentContinuable(Line);
    end;
  end;
  Result := Result + #0#0;
end;

function SpecForRequest(const Url: TGURL): RawByteString;
begin
  Result := SimplifyUrlForRequest(Url).Spec;
end;

function GenerateRequestLine(const Method: RawByteString; const Url: TGURL; ToProxy: Boolean): RawByteString;
var Path: RawByteString;
begin
  if ToProxy then Path := SpecForRequest(Url) else Path := Url.PathForRequest;
  Result := Method + ' ' + Path + ' HTTP/1.1'#13#10;
end;

end.
