{ wpt_server - answers for the server of the web platform tests out of a folder with them: files with their headers,
  what is put into them, and the pages that belong to scripts. What needs a program is left to tools/wpt_handlers.py,
  if there is one. After tools/wptserve and
  tools/serve/serve.py of web-platform-tests, copyright the web-platform-tests contributors, 3-Clause BSD licence.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit wpt_server;

{$mode delphi}{$H+}

interface

uses
  blink.fetcher;

var
  { The folder with the web platform tests. }
  WptRoot: RawByteString;
  { the file tests/wpt_driver.js, or nothing }
  WptDriver: RawByteString;
  { the file tools/wpt_handlers.py, or nothing }
  WptHandlers: RawByteString;

const
  kWptHost = 'web-platform.test';
  kWptOrigin = 'http://web-platform.test:8000';

{ Answers a request as the server would. False if it is for somewhere else. }
function AnswerForWpt(const Request: TFetchRequest; out Answer: TFetched): Boolean;

implementation

uses
  {$ifdef unix}process,{$endif} SysUtils, base.base64, base.strings.string_view, blaise.platform, url.gurl,
    url.url_util;

const
  { What each page tells at its end: a script of the tests that is there to be replaced. The function __wpt_done belongs
    to the program that runs the tests. }
  kReport = 'setup({output: false});'#10 +
    'add_completion_callback(function (tests, status) {'#10 +
    '  if (window.__wpt_done) __wpt_done(JSON.stringify({status: status.status, message: status.message,'#10 +
    '    subtests: tests.map(function (t) { return [t.name, t.status, t.message]; })}));'#10 +
    '});'#10;

{ What the server says that a file is, by the end of its name. }
function TypeOfFile(const Name: RawByteString): RawByteString;
const
  kTypes: array[0..43, 0..1] of RawByteString = (('.html', 'text/html'), ('.htm', 'text/html'),
    ('.xhtml', 'application/xhtml+xml'), ('.xht', 'application/xhtml+xml'), ('.xml', 'application/xml'),
    ('.svg', 'image/svg+xml'), ('.js', 'text/javascript'), ('.mjs', 'text/javascript'), ('.css', 'text/css'),
    ('.json', 'application/json'), ('.txt', 'text/plain'), ('.png', 'image/png'), ('.gif', 'image/gif'),
    ('.jpg', 'image/jpeg'), ('.jpeg', 'image/jpeg'), ('.webp', 'image/webp'), ('.bmp', 'image/bmp'),
    ('.ico', 'image/x-icon'), ('.ttf', 'font/ttf'), ('.otf', 'font/otf'), ('.woff', 'font/woff'),
    ('.woff2', 'font/woff2'), ('.mp3', 'audio/mpeg'), ('.mp4', 'video/mp4'), ('.webm', 'video/webm'),
    ('.ogg', 'audio/ogg'), ('.oga', 'audio/ogg'), ('.ogv', 'video/ogg'), ('.wav', 'audio/wav'),
    ('.vtt', 'text/vtt'), ('.pdf', 'application/pdf'), ('.wasm', 'application/wasm'),
    ('.webmanifest', 'application/manifest+json'), ('.mht', 'message/rfc822'), ('.csv', 'text/csv'),
    ('.md', 'text/markdown'), ('.eot', 'application/vnd.ms-fontobject'), ('.event_stream', 'text/event-stream'),
    ('.m4a', 'audio/mp4'), ('.m4v', 'video/mp4'), ('.avif', 'image/avif'), ('.weba', 'audio/webm'),
    ('.asis', 'text/plain'), ('.headers', 'text/plain'));
var
  I: LongInt;
begin
  for I := 0 to High(kTypes) do
    if SameText(ExtractFileExt(Name), kTypes[I, 0]) then
      Exit(kTypes[I, 1]);
  Result := 'application/octet-stream';
end;

{ The value number Index of those that a script has under Name in its lines "// META: name=value" at the beginning.
  False if there are not as many. }
function Meta(const Script, Name: RawByteString; Index: LongInt; out Value: RawByteString): Boolean;
var
  I, Next: LongInt;
  Line: RawByteString;
begin
  I := 1;
  while I <= Length(Script) do
  begin
    Next := Pos(#10, Script, I);
    if Next = 0 then
      Next := Length(Script) + 1;
    Line := Trim(Copy(Script, I, Next - I));
    I := Next + 1;
    { The first line that is no comment ends them. }
    if Copy(Line, 1, 2) <> '//' then
      Break;
    Line := Trim(Copy(Line, 3, MaxInt));
    if Copy(Line, 1, 5) <> 'META:' then
      Continue;
    Line := Trim(Copy(Line, 6, MaxInt));
    if Copy(Line, 1, Length(Name) + 1) <> Name + '=' then
      Continue;
    if Index = 0 then
    begin
      Value := Copy(Line, Length(Name) + 2, MaxInt);
      Exit(True);
    end;
    Dec(Index);
  end;
  Result := False;
end;

{ A test may be no more than a script. This is the page that the server makes for it, with the files that it needs. }
function PageAround(const Script, Path, Query: RawByteString; IsAny: Boolean): RawByteString;
var
  Value: RawByteString;
  I: LongInt;
begin
  Result := '<!doctype html>'#10'<meta charset=utf-8>'#10;
  if Meta(Script, 'title', 0, Value) then
    Result := Result + '<title>' + StringReplace(StringReplace(Value, '&', '&amp;', [rfReplaceAll]), '<', '&lt;',
      [rfReplaceAll]) + '</title>'#10;
  if Meta(Script, 'timeout', 0, Value) then
    Result := Result + '<meta name="timeout" content="long">'#10;
  { Scripts that run in windows and in workers ask this object where they are. }
  if IsAny then
    Result := Result + '<script>'#10'self.GLOBAL = {'#10'  isWindow: function() { return true; },'#10 +
      '  isWorker: function() { return false; },'#10'  isShadowRealm: function() { return false; },'#10'};'#10 +
      '</script>'#10;
  Result := Result + '<script src="/resources/testharness.js"></script>'#10 +
    '<script src="/resources/testharnessreport.js"></script>'#10;
  I := 0;
  while Meta(Script, 'script', I, Value) do
  begin
    Result := Result + '<script src="' + Value + '"></script>'#10;
    Inc(I);
  end;
  Result := Result + '<div id=log></div>'#10'<script src="' + Path + Query + '"></script>'#10;
end;

{ The page that starts a worker and shows what it finds. Kind is what the constructor gets besides the address. }
function PageOfWorker(const Script, Constructor_, Path, Query, Kind: RawByteString): RawByteString;
var
  Value: RawByteString;
begin
  Result := '<!doctype html>'#10'<meta charset=utf-8>'#10;
  if Meta(Script, 'title', 0, Value) then
    Result := Result + '<title>' + StringReplace(StringReplace(Value, '&', '&amp;', [rfReplaceAll]), '<', '&lt;',
      [rfReplaceAll]) + '</title>'#10;
  if Meta(Script, 'timeout', 0, Value) then
    Result := Result + '<meta name="timeout" content="long">'#10;
  Result := Result + '<script src="/resources/testharness.js"></script>'#10 +
    '<script src="/resources/testharnessreport.js"></script>'#10'<div id=log></div>'#10'<script>'#10 +
    'fetch_tests_from_worker(new ' + Constructor_ + '("' + Path + Query + '"' + Kind + '));'#10'</script>'#10;
end;

{ The script with which such a worker begins. It loads that of the test, with import in a module and with importScripts
  otherwise. }
function WorkerAround(const Script, Path, Query: RawByteString; IsModule: Boolean): RawByteString;
var
  First, Last, Value: RawByteString;
  I: LongInt;
begin
  First := 'importScripts("';
  Last := '");'#10;
  if IsModule then
  begin
    First := 'import "';
    Last := '";'#10;
  end;
  Result := 'self.GLOBAL = {'#10'  isWindow: function() { return false; },'#10 +
    '  isWorker: function() { return true; },'#10'  isShadowRealm: function() { return false; },'#10'};'#10 +
    First + '/resources/testharness.js' + Last;
  if Meta(Script, 'title', 0, Value) then
    Result := Result + 'self.META_TITLE = "' + StringReplace(StringReplace(Value, '\', '\\', [rfReplaceAll]), '"', '\"',
      [rfReplaceAll]) + '";'#10;
  I := 0;
  while Meta(Script, 'script', I, Value) do
  begin
    Result := Result + First + Value + Last;
    Inc(I);
  end;
  Result := Result + First + Path + Query + Last + 'done();'#10;
end;

{ The value of Name in name=value&name=value, with its characters as they were meant. }
function QueryValue(const Query, Name: RawByteString): RawByteString;
var
  Rest, Part: RawByteString;
  I: LongInt;
begin
  Rest := Query + '&';
  while Rest <> '' do
  begin
    I := Pos('&', Rest);
    Part := Copy(Rest, 1, I - 1);
    Delete(Rest, 1, I);
    if Copy(Part, 1, Length(Name) + 1) = Name + '=' then
      Exit(DecodeUrlEscapeSequences(SV(StringReplace(Copy(Part, Length(Name) + 2, MaxInt), '+', ' ',
        [rfReplaceAll])), TDecodeUrlMode.kUtf8OrIsomorphic));
  end;
  Result := '';
end;

(* {{...}} in files whose names say .sub. *)
{ Files whose names say .sub. have places in them that the server fills in: names of hosts, ports, and what was asked
  for. }
function Substituted(const Text: RawByteString; const Request: TFetchRequest): RawByteString;
var
  I, Start, Stop: LongInt;
  Name, First, Second, Value: RawByteString;

  { Name[First][Second]: takes the three apart. }
  procedure Split;
  var
    A, B: LongInt;
  begin
    First := '';
    Second := '';
    A := Pos('[', Name);
    if A = 0 then
      Exit;
    B := Pos(']', Name);
    First := Copy(Name, A + 1, B - A - 1);
    Second := Copy(Name, B + 2, Length(Name) - B - 2);
    SetLength(Name, A - 1);
  end;

  { A host below another one. The two names in other scripts are written as hosts have to be. }
  function Domain(const Sub, Host: RawByteString): RawByteString;
  begin
    if Sub = '' then
      Exit(Host);
    if Sub = 'élève' then
      Exit('xn--lve-6lad.' + Host);
    if Sub = '天気の良い日' then
      Exit('xn--n8j6ds53lwwkrqhv28a.' + Host);
    Result := Sub + '.' + Host;
  end;

begin
  Result := '';
  I := 1;
  while True do
  begin
    { The next place to be filled in. }
    Start := Pos('{{', Text, I);
    if Start = 0 then
      Break;
    Stop := Pos('}}', Text, Start);
    if Stop = 0 then
      Break;
    Name := Trim(Copy(Text, Start + 2, Stop - Start - 2));
    Split;
    Value := '';
    if Name = 'host' then
      Value := kWptHost
    { Now what can stand there, one after the other. }
    else if Name = 'domains' then
      Value := Domain(First, kWptHost)
    { The second name of the server is there for tests that need another site. }
    else if Name = 'hosts' then
    begin
      Value := kWptHost;
      if First = 'alt' then
        Value := 'not-' + Value;
      Value := Domain(Second, Value);
    end
    { Each protocol has its own port, and http has two. }
    else if Name = 'ports' then
    begin
      if (First = 'https') then
        Value := '8443'
      else if First = 'ws' then
        Value := '8888'
      else if First = 'wss' then
        Value := '8889'
      else if First = 'h2' then
        Value := '9000'
      else if Second = '1' then
        Value := '8001'
      else
        Value := '8000';
    end
    { A value of the address, safe to be put into a page. }
    else if Name = 'GET' then
      Value := StringReplace(StringReplace(QueryValue(Request.Url.Query, First), '&', '&amp;', [rfReplaceAll]), '<',
        '&lt;', [rfReplaceAll])
    { What the browser sent, or the text behind the comma. }
    else if Copy(Name, 1, 18) = 'header_or_default(' then
    begin
      First := Trim(Copy(Name, 19, Pos(',', Name) - 19));
      Second := Copy(Name, Pos(',', Name) + 1, MaxInt);
      if not FindHeader(Request.Headers, First, Value) then
        Value := Trim(Copy(Second, 1, Length(Second) - 1));
    end
    { Parts of the address that was asked for. }
    else if Name = 'location' then
    begin
      if First = 'server' then
        Value := Request.Url.Scheme + '://' + Request.Url.Host + ':' + Request.Url.Port
      else if First = 'scheme' then
        Value := Request.Url.Scheme
      else if First = 'host' then
        Value := Request.Url.Host + ':' + Request.Url.Port
      else if First = 'hostname' then
        Value := Request.Url.Host
      else if First = 'port' then
        Value := Request.Url.Port
      else if First = 'path' then
        Value := Request.Url.Path
      else if First = 'pathname' then
        Value := Request.Url.Path
      else if (First = 'query') and Request.Url.HasQuery then
        Value := '?' + Request.Url.Query;
    end
    { It only has to look like one, as nothing is kept from one page to the next. }
    else if Copy(Name, 1, 4) = 'uuid' then
      Value := '3f1b2c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d'
    else if Name = 'url_base' then
      Value := '/';
    Result := Result + Copy(Text, I, Start - I) + Value;
    I := Stop + 2;
  end;
  Result := Result + Copy(Text, I, MaxInt);
end;

{ Beside a file may lie another one that says which headers the server sends with it. }
procedure AddHeaders(const Name: RawByteString; const Request: TFetchRequest; var Answer: TFetched);
var
  Text, Line: RawByteString;
  I, J: LongInt;
begin
  if not PlatformFile(Name + '.headers', 1 shl 20, Text) then
    if PlatformFile(Name + '.sub.headers', 1 shl 20, Text) then
      Text := Substituted(Text, Request)
    else
      Exit;
  Text := Text + #10;
  I := Pos(#10, Text);
  while I > 0 do
  begin
    Line := Trim(Copy(Text, 1, I - 1));
    Delete(Text, 1, I);
    I := Pos(#10, Text);
    J := Pos(':', Line);
    if J = 0 then
      Continue;
    { It replaces the type that comes from the name. }
    if SameText(Copy(Line, 1, J - 1), 'Content-Type') then
      Answer.Headers := nil;
    AddHeader(Answer.Headers, Copy(Line, 1, J - 1), Trim(Copy(Line, J + 1, MaxInt)));
  end;
end;

{$ifdef unix}
var
  Helper: TProcess;

{ Some tests need a program on the server. Those are in Python, so a helper runs them: it gets one line for each request
  and answers with one line. The fields are separated by tabs and encoded so that no line break can be in them. }
function AskHandlers(const Request: TFetchRequest; var Answer: TFetched): Boolean;
var
  Line, Part: RawByteString;
  Parts: array[0..4] of RawByteString;
  H: THeader;
  C: AnsiChar;
  I, J: SizeInt;
begin
  { It is started once, for all requests. }
  if Helper = nil then
  begin
    Helper := TProcess.Create(nil);
    Helper.Executable := '/usr/bin/env';
    Helper.Parameters.Add('python3');
    Helper.Parameters.Add('-I');
    Helper.Parameters.Add(WptHandlers);
    Helper.Parameters.Add(WptRoot);
    Helper.Options := [poUsePipes];
    Helper.PipeBufferSize := 1 shl 16;
    Helper.Execute;
  end;
  { The question: method, address, headers and body. }
  Part := '';
  for H in Request.Headers do
    Part := Part + H.Name + ': ' + H.Value + #10;
  Line := Request.Method + #9 + Base64Encode(SV(Request.Url.Spec)) + #9 +
    Base64Encode(SV(Part)) + #9 + Base64Encode(SV(Request.Body)) + #10;
  Helper.Input.WriteBuffer(Line[1], Length(Line));
  Line := '';
  SetLength(Part, 1 shl 16);
  { The answer may come in several pieces. }
  repeat
    I := Helper.Output.Read(Part[1], Length(Part));
    if I <= 0 then
      Exit(False);
    Line := Line + Copy(Part, 1, I);
  until Line[Length(Line)] = #10;
  SetLength(Line, Length(Line) - 1);
  { Status, delay, text of the status, headers and body. }
  for I := 0 to High(Parts) do
  begin
    J := Pos(#9, Line);
    if J = 0 then
      J := Length(Line) + 1;
    Parts[I] := Copy(Line, 1, J - 1);
    Delete(Line, 1, J);
  end;
  { Nothing there is taken for granted: a status of 0 means that it failed. }
  Answer.Status := StrToIntDef(Parts[0], 0);
  Answer.Delay := StrToIntDef(Parts[1], 0);
  Base64Decode(SV(Parts[2]), Answer.StatusText);
  Base64Decode(SV(Parts[4]), Answer.Body);
  Base64Decode(SV(Parts[3]), Line);
  Answer.Headers := nil;
  Part := '';
  Line := Line + #10;
  for C in Line do
    if C <> #10 then
      Part := Part + C
    else
    begin
      I := Pos(':', Part);
      if I > 0 then
        AddHeader(Answer.Headers, Copy(Part, 1, I - 1), Trim(Copy(Part, I + 1, MaxInt)));
      Part := '';
    end;
  Result := Answer.Status > 0;
end;
{$endif}

{ A pipe is something that the server does with a file before it sends it, such as waiting. Filling in is done here, the
  rest by the helper. }
function NeedsPipes(const Query: RawByteString): Boolean;
var
  Pipe: RawByteString;
begin
  Pipe := QueryValue(Query, 'pipe');
  Result := (Pipe <> '') and (Pipe <> 'sub');
end;

{ Looks for what is asked for in this order: scripts that are replaced, programs, files, and pages that are made for
  scripts. }
function AnswerForWpt(const Request: TFetchRequest; out Answer: TFetched): Boolean;
const
  kModule = ', { type: "module" }';
var
  Path, Name, Script, Query: RawByteString;

  { Replaced: what the file of the script has in place of Suffix }
  function ScriptBehind(const Suffix, Replaced: RawByteString): Boolean;
  begin
    Result := Copy(Path, Length(Path) - Length(Suffix) + 1, MaxInt) = Suffix;
    if Result then
    begin
      Name := Copy(Path, 1, Length(Path) - Length(Suffix));
      Result := PlatformFile(WptRoot + Name + Replaced, 100 shl 20, Script);
      { the server sends what belongs to the test with the page around it as well }
      if Result then
        AddHeaders(WptRoot + Name + Replaced, Request, Answer);
    end;
  end;

begin
  Result := True;
  Answer.Status := 200;
  Answer.StatusText := 'OK';
  Answer.Url := Request.Url;
  Answer.Headers := nil;
  Answer.Body := '';
  Answer.Delay := 0;
  { Only the hosts of the tests. Nothing here ever goes to a real network. }
  if not Request.Url.SchemeIsHTTPOrHTTPS or (Pos('web-platform.test', Request.Url.Host) = 0) then
    Exit(False);
  { From the address to the name of a file. }
  Path := DecodeUrlEscapeSequences(SV(Request.Url.Path), TDecodeUrlMode.kUtf8OrIsomorphic);
  if Path = '/resources/WebIDLParser.js' then
    Path := '/resources/webidl2/lib/webidl2.js';
  Query := '';
  if Request.Url.HasQuery then
    Query := '?' + Request.Url.Query;
  { The script with which the results come back. }
  if Path = '/resources/testharnessreport.js' then
  begin
    AddHeader(Answer.Headers, 'Content-Type', 'text/javascript');
    Answer.Body := kReport;
    Exit;
  end;
  { The script that lets tests press keys and move the mouse. }
  if (Path = '/resources/testdriver-vendor.js') and PlatformFile(WptDriver, 1 shl 20, Answer.Body) then
  begin
    AddHeader(Answer.Headers, 'Content-Type', 'text/javascript');
    Exit;
  end;
  Name := WptRoot + Path;
  {$ifdef unix}
  if (WptHandlers <> '') and ((ExtractFileExt(Path) = '.py') or (ExtractFileExt(Path) = '.asis') or
    NeedsPipes(Request.Url.Query)) then
    Exit(AskHandlers(Request, Answer));
  {$endif}
  { An ordinary file. A path may not lead out of the folder. }
  if (Pos('/../', Path) = 0) and (ExtractFileExt(Path) <> '.py') and
    PlatformFile(Name, 100 shl 20, Answer.Body) then
  begin
    AddHeader(Answer.Headers, 'Content-Type', TypeOfFile(Path));
    AddHeaders(Name, Request, Answer);
    if (Pos('.sub.', ExtractFileName(Path)) > 0) or (Pos('pipe=sub', Request.Url.Query) > 0) then
      Answer.Body := Substituted(Answer.Body, Request);
    Exit;
  end;
  { No such file: maybe a page or a worker that is made for a script. The end of its name says which. }
  AddHeader(Answer.Headers, 'Content-Type', 'text/html');
  if ScriptBehind('.any.html', '.any.js') then
    Answer.Body := PageAround(Script, Name + '.any.js', Query, True)
  else if ScriptBehind('.window.html', '.window.js') then
    Answer.Body := PageAround(Script, Name + '.window.js', Query, False)
  else if ScriptBehind('.any.worker.html', '.any.js') then
    Answer.Body := PageOfWorker(Script, 'Worker', Name + '.any.worker.js', Query, '')
  else if ScriptBehind('.any.worker-module.html', '.any.js') then
    Answer.Body := PageOfWorker(Script, 'Worker', Name + '.any.worker-module.js', Query, kModule)
  else if ScriptBehind('.any.sharedworker.html', '.any.js') then
    Answer.Body := PageOfWorker(Script, 'SharedWorker', Name + '.any.worker.js', Query, '')
  else if ScriptBehind('.any.sharedworker-module.html', '.any.js') then
    Answer.Body := PageOfWorker(Script, 'SharedWorker', Name + '.any.worker-module.js', Query, kModule)
  else if ScriptBehind('.worker.html', '.worker.js') then
    Answer.Body := PageOfWorker(Script, 'Worker', Name + '.worker.js', Query, '')
  else if ScriptBehind('.any.worker.js', '.any.js') then
  begin
    Answer.Headers[0].Value := 'text/javascript';
    Answer.Body := WorkerAround(Script, Name + '.any.js', Query, False);
  end
  else if ScriptBehind('.any.worker-module.js', '.any.js') then
  begin
    Answer.Headers[0].Value := 'text/javascript';
    Answer.Body := WorkerAround(Script, Name + '.any.js', Query, True);
  end
  else
  begin
    { There is nothing of the kind. }
    Answer.Status := 404;
    Answer.StatusText := 'Not Found';
    Answer.Body := '{"error": {"code": 404, "message": ""}}';
    Answer.Headers[0].Value := 'application/json';
  end;
end;

end.
