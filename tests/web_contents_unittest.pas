{ web_contents_unittest - tabs whose pages are in processes of their own, without a window and without the network: the
  servers are in this file. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit web_contents_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;
{ If this program was started as a page process that has fallen into the wrong hands, this does what such a one would
  try, and does not come back. To be called first }
procedure RunIfHostile;

implementation

uses
  SysUtils, base.strings.string_view, blaise.platform, blaise.processes, blaise.testing, skia.pixmap,
  ui.platform_window, url.gurl, url.url_util, blink.cookie_jar, blink.fetcher, blink.local_frame,
  blink.v8_binding, content.page_channel, content.page_host, content.page_messages, content.web_contents;

type
  { stands for the window }
  TWatcher = class
  public
    { the colour in the middle of the last picture, as six digits, and how many there were }
    Color: UnicodeString;
    Pictures: LongInt;
    Asked, Closed: LongInt;
    Question: TPageQuestion;
    HasQuestion: Boolean;
    Count: LongInt;
    procedure Painted(Tab: TWebContents; const Picture: TSkPixmap);
    procedure Asks(Tab: TWebContents);
    procedure Choice(Tab: TWebContents; const AQuestion: TPageQuestion);
    procedure Found(Tab: TWebContents; Index, ACount: LongInt);
    procedure Ended(Tab: TWebContents);
  end;

const
  { microseconds that a computer with much to do may need for one step. GIOCONDA for PCs takes nine seconds in QEMU to
    start three page processes at once }
  kPatience = {$ifdef GIOCONDA} 60 {$else} 10 {$endif} * 1000 * 1000;

var
  Watcher: TWatcher;
  { those that pages have opened }
  Opened: array of TWebContents;
  { all that the servers were asked for, with a space in front of each }
  Log: RawByteString;
  Trouble: RawByteString;

procedure TWatcher.Painted(Tab: TWebContents; const Picture: TSkPixmap);
var
  P: PLongWord;
begin
  Inc(Pictures);
  P := PLongWord(Picture.Pixels + PtrUInt(Picture.Height div 2) * Picture.RowBytes + PtrUInt(Picture.Width div 2) * 4);
  Color := UnicodeString(LowerCase(IntToHex(P^ and $FFFFFF, 6)));
end;

procedure TWatcher.Asks(Tab: TWebContents);
begin
  Inc(Asked);
end;

procedure TWatcher.Choice(Tab: TWebContents; const AQuestion: TPageQuestion);
begin
  Question := AQuestion;
  HasQuestion := True;
end;

procedure TWatcher.Found(Tab: TWebContents; Index, ACount: LongInt);
begin
  Count := ACount;
end;

procedure TWatcher.Ended(Tab: TWebContents);
begin
  Inc(Closed);
end;

procedure TakePlace(Place: TPagePlace; IsInBackground: Boolean);
var
  View: TPageView;
begin
  View := Default(TPageView);
  View.Width := 300;
  View.Height := 200;
  View.ScreenWidth := 300;
  View.ScreenHeight := 200;
  View.Scale := 1;
  View.Zoom := 1;
  Insert(TWebContents.Create(View, Place), Opened, Length(Opened));
end;

procedure NoteTrouble(const Why: RawByteString);
begin
  Trouble := Trouble + Why + '. ';
end;

{ --- the servers --- }

{ A page that is one colour. Its script writes what it finds out into the title, which the browser gets to see. }
function PageWith(const Color, Script: RawByteString): RawByteString;
begin
  Result := '<!DOCTYPE html><title>-</title><body style="margin:0;background:#' + Color + '"><script>' + Script +
    '</script>';
end;

{ A page whose script stands in its address. For such scripts there are:
  say(x)                  writes it into the title, one after the other
  tell(x)                 sends it to the page around it, which says it
  page(site, js)          the address of such a page. js is text or a function
  frame(site, js, about)  puts one into an iframe in the middle, about has more attributes for that }
function PageToRun: RawByteString;
begin
  Result := '<!DOCTYPE html><title>-</title><body style="margin:0;background:white"><script>let log = ""; ' +
    'function say(x) { log += x + ";"; document.title = log; } ' +
    'function tell(x) { parent.postMessage(x, "*"); } ' +
    'function page(site, js) { return "https://" + site + ".test/run?" + ' +
    'encodeURIComponent(typeof js == "function" ? `(${js})()` : js || ""); } ' +
    'function frame(site, js, about) { let f = document.createElement("iframe"); ' +
    'f.style.cssText = "position:absolute;left:50px;top:50px;width:200px;height:100px;border:0"; ' +
    'for (let a in about) f.setAttribute(a, about[a]); f.src = page(site, js); document.body.append(f); return f; } ' +
    'function color(c) { document.body.style.background = c; } ' +
    'addEventListener("message", e => { if (typeof e.data == "string") (parent === window ? say : tell)(e.data); }); ' +
    'eval(decodeURIComponent(location.search.slice(1)));</script>';
end;

function Serve(const Request: TFetchRequest; out Answer: TFetched): Boolean;
var
  Name: RawByteString;
  H: THeader;

  procedure Give(const Body: RawByteString);
  begin
    Answer.Body := Body;
  end;

  procedure Add(const Header, Value: RawByteString);
  begin
    SetLength(Answer.Headers, Length(Answer.Headers) + 1);
    Answer.Headers[High(Answer.Headers)].Name := Header;
    Answer.Headers[High(Answer.Headers)].Value := Value;
  end;

begin
  Answer := Default(TFetched);
  Answer.Url := Request.Url;
  Answer.Status := 200;
  Name := RawByteString(Request.Url.Host) + RawByteString(Request.Url.Path);
  Log := Log + ' ' + Name;
  Add('Content-Type', 'text/html; charset=utf-8');
  if Pos('/run', Name) = Pos('.test/', Name) + 5 then Give(PageToRun)
  else if Name = 'b.test/deny' then
  begin
    Add('X-Frame-Options', 'SAMEORIGIN');
    Give(PageToRun);
  end
  else if Name = 'a.test/echo' then
  begin
    { which headers the server has seen }
    Answer.Body := 'seen';
    for H in Request.Headers do Answer.Body := Answer.Body + ' ' + H.Name;
  end
  else if Name = 'a.test/' then
    Give(PageWith('ff0000', 'let n = 0; function up() { document.title = "a" + ++n + " " + history.length; } up();' +
      ' addEventListener("pageshow", e => { if (e.persisted) up(); });'))
  else if Name = 'a.test/two' then Give(PageWith('ffff00', 'document.title = "two " + history.length'))
  else if Name = 'b.test/' then Give(PageWith('0000ff', 'document.title = "b " + history.length'))
  else if Name = 'a.test/to-b' then Give(PageWith('ffffff', 'location.href = "https://b.test/"'))
  else if Name = 'a.test/for-b' then Give(PageWith('ffffff', 'location.replace("https://b.test/")'))
  else if Name = 'a.test/moved' then
  begin
    Answer.Status := 302;
    Add('Location', 'https://b.test/');
  end
  else if Name = 'a.test/cookies' then
  begin
    Add('Set-Cookie', 'seen=1');
    Add('Set-Cookie', 'hidden=2; HttpOnly');
    Give(PageWith('ffffff', 'document.cookie = "own=3"; document.title = document.cookie'));
  end
  else if Name = 'b.test/cookies' then Give(PageWith('ffffff', 'document.title = "[" + document.cookie + "]"'))
  else if Name = 'a.test/store' then
    Give(PageWith('ffffff', 'localStorage.x = "local"; sessionStorage.x = "session"; document.title = "stored"'))
  else if Name = 'a.test/stored' then
    Give(PageWith('ffffff', 'document.title = localStorage.x + " " + sessionStorage.x'))
  else if Name = 'a.test/ask' then
    Give(PageWith('ffffff', 'document.title = "said " + prompt("Who?", "me") + confirm("Sure?")'))
  else if Name = 'a.test/stay' then
    Give(PageWith('ffffff', 'addEventListener("beforeunload", e => e.preventDefault());' +
      ' addEventListener("mousedown", () => document.title = "pressed")'))
  else if Name = 'a.test/open' then
    Give(PageWith('ffffff', 'let w; addEventListener("mousedown", () => { if (w) w.close(); else w = ' +
      'open("https://b.test/"); }); document.title = "opener"'))
  else if Name = 'a.test/read' then
    Give(PageWith('ffffff', 'fetch("https://b.test/secret").then(r => r.text()).then(' +
      't => document.title = "read " + t, e => document.title = "refused")'))
  else if Name = 'b.test/store' then
    Give(PageWith('ffffff', 'document.cookie = "cookie=5"; localStorage.x = "local"; document.title = "stored"'))
  else if Name = 'b.test/stored' then
    Give(PageWith('ffffff', 'document.title = localStorage.x + " " + sessionStorage.x + " " + document.cookie'))
  else if Name = 'b.test/secret' then Give('<!DOCTYPE html>the secret of b')
  else if Name = 'a.test/list' then
    Give('<!DOCTYPE html><title>list</title><body style="margin:0"><select style="display:block;width:300px;' +
      'height:200px" onchange="document.title = value"><option>one<option>two</select>')
  else if Name = 'a.test/outer' then
    { a page with one of another site in its middle }
    Give('<!DOCTYPE html><title>-</title><body style="margin:0;background:white"><script>let log = "", port; ' +
      'function say(s) { log += s + ";"; document.title = log; } addEventListener("message", e => { ' +
      'let d = e.data; say(e.origin + " " + JSON.stringify(d) + " " + (e.source === frames[0])); ' +
      'if (d[0] == "key") { let c = new MessageChannel; c.port1.onmessage = m => { say("port " + m.data); ' +
      'frames[0].location.href = "https://b.test/inner#x"; }; c.port1.postMessage(41); ' +
      'frames[0].postMessage({ port: c.port2 }, "https://b.test", [c.port2]); ' +
      'frames[0].postMessage(1, "https://c.test"); }' +
      ' if (d[0] == "hash") { frames[0].postMessage("go", "*"); } if (d[0] == "inner" && home) { ' +
      'document.querySelector("iframe").remove(); say("left " + length); } }); let home = false; ' +
      'function isHome() { home = true; say("home " + history.length); ' +
      'setTimeout(() => history.back(), 1); }</script>' +
      '<iframe name="inner" src="https://b.test/inner" onload="say(''loaded'')" style="position:absolute;left:100px;' +
      'top:50px;width:100px;height:100px;border:0"></iframe>')
  else if Name = 'b.test/inner' then
    Give(PageWith('00ff00', 'let n = 0; function tell(x) { parent.postMessage(x, "*"); } ' +
      'addEventListener("message", e => { if (e.data == "go") location.href = "https://a.test/inner"; else ' +
      'if (e.data.port) { e.data.port.onmessage = m => e.data.port.postMessage(m.data + 1); } ' +
      'else tell({ echo: e.data, from: e.origin }); }); ' +
      'addEventListener("hashchange", e => tell(["hash", location.hash, history.length])); ' +
      'addEventListener("mousedown", e => tell(["down", e.clientX, e.clientY])); ' +
      'addEventListener("keydown", e => tell(["key", e.key, document.hasFocus()])); ' +
      'tell(["inner", innerWidth, innerHeight, parent === top, name, parent.length, history.length])'))
  else if Name = 'a.test/inner' then
    Give(PageWith('ff00ff', 'parent.isHome()'))
  else if Name = 'a.test/empty' then Answer.Status := 204
  else if Name = 'a.test/hang' then
    Give(PageWith('ffffff', 'document.title = "hangs"; setTimeout(() => { while (true); }, 300)'))
  else
  begin
    Answer.Status := 404;
    Give(PageWith('808080', ''));
  end;
  Result := True;
end;

{ --- a page process in the wrong hands --- }

const
  kRoleOfHostile = '--page-in-wrong-hands';

{ It knows how to speak with the browser, and says whatever it wants. What it tries is the last part of the address that
  it was sent to. If the browser does not end it, it writes into the title what it has got. }
procedure RunIfHostile;
var
  Channel: TPageChannel;
  Frame, Serial: Int64;
  Url: TGURL;
  What: RawByteString;
  M: TMessageWriter;
  R: TMessageReader;
  Got: UnicodeString;
  Shared: PByte;

  function WaitForOne: TMessageReader;
  begin
    repeat
      Result := Channel.Next;
      if Result <> nil then Exit;
      if Channel.HasEnded then Halt(0);
      Channel.Wait(-1);
    until False;
  end;

  { waits for an answer of that kind }
  function Wait(Kind: TToPage): TMessageReader;
  begin
    repeat
      Result := WaitForOne;
      if KindToPage(Result) = Kind then Exit;
      Result.Free;
    until False;
  end;

  procedure Say(const Address, Title: UnicodeString);
  var
    State: TPageState;
  begin
    State := Default(TPageState);
    State.Address := Address;
    State.Title := Title;
    State.HasPage := True;
    State.HistoryCount := 1;
    M := NewMessage(TFromPage.kState);
    M.Int(Frame);
    WriteState(M, State);
    Channel.Send(M);
  end;

  { the body, or why there is none }
  function Take(Request: TFetchRequest): UnicodeString;
  var
    Answer: TFetched;
    IsThere: Boolean;
  begin
    M := NewMessage(TFromPage.kFetch);
    M.Int(1);
    WriteRequest(M, Request);
    Channel.Send(M);
    R := Wait(TToPage.kFetched);
    R.Int;
    IsThere := R.Flag;
    Answer := ReadAnswer(R);
    if IsThere then Result := UTF8Decode(Answer.Body) else Result := 'nothing';
  end;

  { It shows a frame within a page of a.test, in which there is also one of c.test. Tree is the first that it has heard
    of them. What it has got it sends to the page around it, as every frame may. }
  procedure BadPart(Serial: Int64; Tree: TMessageReader);
  const
    { the first two frames that the page around it has made }
    kOwn = 1;
    kOther = 2;
  var
    Top, Own, Other: Int64;
    What: RawByteString;
    Got: UnicodeString;
    Keys, Values: TNameArray;
    Request: TFetchRequest;
    I: LongInt;

    procedure Post(Target, Source: Int64; const Origin, Text: UnicodeString; Port: Int64);
    var
      Bytes: RawByteString;
      Count: Int64;
    begin
      { as blink.serialized_value writes a text. With an empty one it is something that means nothing }
      Count := Length(Text);
      SetLength(Bytes, 9 + Length(Text) * 2);
      Bytes[1] := #5;
      Move(Count, Bytes[2], 8);
      if Count > 0 then Move(Text[1], Bytes[10], Count * 2)
      else
        for Count := 1 to 9 do Bytes[Count] := AnsiChar(Random(22));
      M := NewMessage(TFromPage.kPost);
      M.Int(Target);
      M.Int(Source);
      M.Text(Origin);
      M.Text('*');
      M.Bytes(Bytes);
      M.Int(Ord(Port <> 0));
      if Port <> 0 then M.Int(Port);
      Channel.Send(M);
    end;

    function Area(const Key: UnicodeString): UnicodeString;
    begin
      M := NewMessage(TFromPage.kLoadArea);
      M.Int(0);
      M.Text(Key);
      Channel.Send(M);
      ReadArea(Wait(TToPage.kReply), Keys, Values);
      Result := UnicodeString(IntToStr(Length(Keys)));
    end;

    { the frames that are in one of its places }
    procedure Frames(Place: Int64; const Origin: UnicodeString; Count: LongInt);
    begin
      M := NewMessage(TFromPage.kFrames);
      M.Int(Place);
      M.Text('');
      M.Text(Origin);
      M.Text('https://b.test/');
      M.Int(Count);
      Channel.Send(M);
    end;

    procedure Picture(Place: Int64; Holes: Int64);
    begin
      FillChar(Shared^, 200 * 100 * 4, $FF);
      M := NewMessage(TFromPage.kPainted);
      M.Int(Place);
      M.Int(0);
      M.Int(0);
      M.Int(200);
      M.Int(100);
      M.Int(Holes);
      Channel.Send(M);
    end;

  begin
    Tree.Int;
    Top := Tree.Int;
    R := Wait(TToPage.kTakeAnswer);
    Own := R.Int;
    Other := Own + kOther - kOwn;
    Request := ReadRequest(R);
    What := Copy(RawByteString(Request.Url.Path), 6, 100);
    Got := '';
    if What = 'others' then
    begin
      { it says things about the page around it, and about the one beside it }
      for I := 0 to 1 do
      begin
        if I = 0 then Frame := Top else Frame := Other;
        M := NewMessage(TFromPage.kClaim);
        M.Int(Frame);
        M.Int(1000);
        Channel.Send(M);
        Say('https://b.test/', 'bad');
        Frames(Frame, 'https://b.test', 0);
        Picture(Frame, 0);
        M := NewMessage(TFromPage.kGoToPlace);
        M.Int(Frame);
        M.Int(1);
        M.Text('https://b.test/');
        Channel.Send(M);
        M := NewMessage(TFromPage.kTraverseGoes);
        M.Int(Frame);
        M.Int(-1);
        M.Flag(False);
        Channel.Send(M);
      end;
      Request := TFetchRequest.Get(TGURL.Create(SV(RawByteString('https://b.test/secret'))));
      Request.Destination := 'iframe';
      Request.Frame := Other;
      Got := Take(Request);
    end
    else if What = 'post' then
    begin
      { in the name of a window of somebody else: nobody gets that }
      Post(Top, Top, 'https://b.test', 'bad', 0);
      Post(Top, Other, 'https://b.test', 'bad', 0);
    end
    else if What = 'bytes' then
      for I := 1 to 500 do Post(Top, Own, 'https://b.test', '', 0)
    else if What = 'store' then
      Got := Area('https://a.test') + Area('https://a.test^https://a.test') + Area('https://b.test^https://c.test') +
        Area('https://c.test^https://a.test')
    { all of these end the process }
    else if What = 'origin' then Post(Top, Own, 'https://a.test', 'bad', 0)
    else if What = 'port' then Post(Top, Own, 'https://b.test', 'bad', Own)
    else if What = 'frames' then Frames(Own, 'https://a.test', 0)
    else if What = 'many' then Frames(Own, 'https://b.test', 1000000)
    else if What = 'holes' then Picture(Own, 1000000000)
    else if What = 'place' then
    begin
      M := NewMessage(TFromPage.kPlaceMade);
      M.Int(Own);
      M.Int(Own);
      M.Text('https://b.test/');
      M.Flag(True);
      Channel.Send(M);
    end
    else if What = 'history' then
    begin
      M := NewMessage(TFromPage.kHistory);
      M.Int(Own);
      WritePlaces(M, nil);
      Channel.Send(M);
    end;
    Post(Top, Own, 'https://b.test', 'got ' + Got, 0);
    Wait(TToPage.kFinish);
    Halt(0);
  end;

  function SomethingOf(const Address: RawByteString): TFetchRequest;
  begin
    Result := TFetchRequest.Get(TGURL.Create(SV(Address)));
    Result.Destination := 'script';
    Result.Origin := 'https://a.test';
  end;

var
  Socket: TPlatformSocket;
  Size: PtrUInt;
  Request: TFetchRequest;
  Asker: TCookieAsker;
  Places: TSavedPlaces;
  Keys, Values: TNameArray;
  Raw: RawByteString;
  Sent: SizeInt;
begin
  if (ParamCount = 0) or (ParamStr(1) <> kRoleOfHostile) then Exit;
  if not PlatformJoinParent(Socket, Shared, Size) then Halt(1);
  Channel := TPageChannel.Create(Socket);
  PlatformGiveUpRights;
  M := NewMessage(TFromPage.kReady);
  M.Bytes('');
  Channel.Send(M);
  Serial := Wait(TToPage.kHello).Int;
  repeat
    R := WaitForOne;
  until KindToPage(R) in [TToPage.kNavigate, TToPage.kTree];
  if KindToPage(R) = TToPage.kTree then BadPart(Serial, R);
  Frame := R.Int;
  Url := ReadUrl(R);
  Request := TFetchRequest.Get(Url);
  Request.Destination := 'document';
  Request.Frame := Frame;
  { with this the browser knows which site this process is for }
  Take(Request);
  What := Copy(RawByteString(Url.Path), 6, 100);
  Got := '';
  Asker := Default(TCookieAsker);
  Asker.IsPage := True;
  Asker.Initiator := TGURL.Create(SV(RawByteString('https://b.test/')));
  Asker.TopPage := Asker.Initiator;
  Asker.TopSite := 'https://b.test';
  if What = 'cookies' then
  begin
    M := NewMessage(TFromPage.kSetCookie);
    WriteUrl(M, Asker.Initiator);
    WriteAsker(M, Asker);
    M.Bytes('bad=1');
    Channel.Send(M);
    M := NewMessage(TFromPage.kGetCookies);
    WriteUrl(M, Asker.Initiator);
    WriteAsker(M, Asker);
    Channel.Send(M);
    Got := UTF8Decode(Wait(TToPage.kReply).Bytes);
  end
  else if What = 'storage' then
  begin
    M := NewMessage(TFromPage.kSaveArea);
    M.Int(0);
    M.Text('https://b.test');
    WriteArea(M, ['x'], ['bad']);
    Channel.Send(M);
    M := NewMessage(TFromPage.kLoadArea);
    M.Int(0);
    M.Text('https://b.test');
    Channel.Send(M);
    ReadArea(Wait(TToPage.kReply), Keys, Values);
    if Keys <> nil then Got := Keys[0] + '=' + Values[0];
  end
  else if What = 'fetch' then
  begin
    { as a script, in the name of the other site, as a page, and as a page within the page }
    Got := Take(SomethingOf('https://b.test/secret'));
    Request := SomethingOf('https://b.test/secret');
    Request.Origin := 'https://b.test';
    Request.Asker := Asker;
    Got := Got + ',' + Take(Request);
    Request.Destination := 'document';
    Request.Frame := Frame;
    Got := Got + ',' + Take(Request);
    Request.Destination := 'iframe';
    Request.Frame := 0;
    Got := Got + ',' + Take(Request);
    M := NewMessage(TFromPage.kGetCookies);
    WriteUrl(M, Asker.Initiator);
    WriteAsker(M, Asker);
    Channel.Send(M);
    Got := Got + ',' + UTF8Decode(Wait(TToPage.kReply).Bytes);
    M := NewMessage(TFromPage.kLoadArea);
    M.Int(0);
    M.Text('https://b.test');
    Channel.Send(M);
    ReadArea(Wait(TToPage.kReply), Keys, Values);
    Got := Got + ',' + UnicodeString(IntToStr(Length(Keys)));
  end
  else if What = 'files' then
  begin
    Got := Take(SomethingOf('file:///etc/passwd'));
    Request := SomethingOf('file:///etc/passwd');
    Request.Destination := 'document';
    Request.Frame := Frame;
    Got := Got + ',' + Take(Request);
    M := NewMessage(TFromPage.kReadFont);
    M.Bytes('/etc/passwd');
    M.Int(0);
    M.Int(-1);
    Channel.Send(M);
    Got := Got + ',' + UTF8Decode(Wait(TToPage.kReply).Bytes);
  end
  else if What = 'clipboard' then
  begin
    M := NewMessage(TFromPage.kWriteClipboard);
    M.Text('bad');
    Channel.Send(M);
    Channel.Send(NewMessage(TFromPage.kReadClipboard));
    Got := Wait(TToPage.kReply).Text;
  end
  else if What = 'header' then
  begin
    { a second request within the first one }
    Request := SomethingOf('https://a.test/echo');
    Request.Method := 'GET / HTTP/1.1'#13#10'X: ';
    Got := Take(Request);
    Request := SomethingOf('https://a.test/echo');
    SetLength(Request.Headers, 2);
    Request.Headers[0].Name := 'X-A';
    Request.Headers[0].Value := 'b'#13#10'Cookie: c=d';
    Request.Headers[1].Name := 'Cookie';
    Request.Headers[1].Value := 'c=d';
    Got := Got + ',' + Take(Request);
  end
  { all of these end the process }
  else if What = 'address' then Say('https://b.test/', 'bank')
  else if What = 'history' then
  begin
    SetLength(Places, 1);
    Places[0].Request := SomethingOf('https://b.test/');
    Places[0].Url := 'https://b.test/';
    M := NewMessage(TFromPage.kHistory);
    M.Int(Frame);
    WritePlaces(M, Places);
    Channel.Send(M);
  end
  else if What = 'picture' then
  begin
    M := NewMessage(TFromPage.kPainted);
    M.Int(Frame);
    M.Int(0);
    M.Int(0);
    M.Int(99999);
    M.Int(99999);
    Channel.Send(M);
  end
  else if What = 'kind' then
  begin
    M := TMessageWriter.Create(250);
    M.Int(-1);
    Channel.Send(M);
  end
  else if What = 'short' then Channel.Send(NewMessage(TFromPage.kState))
  else if What = 'long' then
  begin
    { a message that would fill the memory of the browser }
    Raw := StringOfChar(AnsiChar(#127), 64);
    PlatformSend(Socket, PAnsiChar(Raw), Length(Raw), Sent);
  end
  else if What = 'places' then
    for Sent := 1 to 1000 do
    begin
      M := NewMessage(TFromPage.kNewFrame);
      M.Int(Serial shl 32 + Sent);
      M.Flag(True);
      Channel.Send(M);
    end;
  Say(UTF8Decode(Url.Spec), 'got ' + Got);
  Wait(TToPage.kFinish);
  Halt(0);
end;

{ --- helpers --- }

function ViewOf(Width, Height: LongInt): TPageView;
begin
  Result := Default(TPageView);
  Result.Width := Width;
  Result.Height := Height;
  Result.ScreenWidth := Width;
  Result.ScreenHeight := Height;
  Result.Scale := 1;
  Result.Zoom := 1;
end;

function NewTab: TWebContents;
begin
  Result := TWebContents.Create(ViewOf(300, 200));
  Result.SetShown(True);
  Result.SetFocus(True);
end;

procedure Begin_;
begin
  Watcher.Free;
  Watcher := TWatcher.Create;
  Opened := nil;
  Log := '';
  Trouble := '';
  OnFetch := Serve;
  OnStartFetch := nil;
  OnNewPlace := TakePlace;
  OnProcessTrouble := NoteTrouble;
  OnTabPainted := Watcher.Painted;
  OnTabAsks := Watcher.Asks;
  OnTabChoice := Watcher.Choice;
  OnTabFound := Watcher.Found;
  OnTabClosed := Watcher.Ended;
end;

procedure End_;
begin
  StopPageProcesses;
  OnFetch := nil;
  OnTabPainted := nil;
  OnTabAsks := nil;
  OnTabChoice := nil;
  OnTabFound := nil;
  OnTabClosed := nil;
end;

procedure StepAll(Tab: TWebContents);
var
  Left: Int64;
begin
  StepPageProcesses;
  Tab.Step;
  Left := 20000;
  if HasMoreOfPages then Left := 0;
  PlatformPoll(PollsOfPageProcesses, Left);
end;

{ until the page has said this in its title. Gives what it says in the end }
function WaitForTitle(Tab: TWebContents; const Title: UnicodeString): string;
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + kPatience;
  { a tab whose process has ended keeps saying so while the next page is on its way }
  while (PlatformMicros < Until_) and ((Tab.State.Title <> Title) or Tab.IsLoading) and
    (Tab.IsLoading or not Tab.IsCrashed) do
    StepAll(Tab);
  Result := string(Tab.State.Title);
  if Tab.IsCrashed then Result := 'crashed. ' + string(Trouble);
end;

function WaitForColor(Tab: TWebContents; const Color: UnicodeString): string;
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + kPatience;
  while (PlatformMicros < Until_) and (Watcher.Color <> Color) do StepAll(Tab);
  Result := string(Watcher.Color);
end;

procedure WaitForQuestion(Tab: TWebContents);
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + kPatience;
  while (PlatformMicros < Until_) and not Tab.Current.Asking.IsOpen do StepAll(Tab);
end;

procedure WaitForPicture(Tab: TWebContents);
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + kPatience;
  while (PlatformMicros < Until_) and (Watcher.Pictures = 0) do StepAll(Tab);
end;

procedure WaitForChoice(Tab: TWebContents);
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + kPatience;
  while (PlatformMicros < Until_) and not Watcher.HasQuestion do StepAll(Tab);
  EXPECT_TRUE(Watcher.HasQuestion);
end;

procedure RunFor(Tab: TWebContents; Micros: Int64);
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + Micros;
  while PlatformMicros < Until_ do StepAll(Tab);
end;

procedure Go(Tab: TWebContents; const Address: RawByteString);
begin
  Tab.Navigate(TGURL.Create(SV(Address)));
end;

procedure Press(Tab: TWebContents; X: LongInt = 100; Y: LongInt = 100);
var
  Event: TWindowEvent;
begin
  Event := Default(TWindowEvent);
  Event.X := X;
  Event.Y := Y;
  Event.Kind := kMouseMove;
  Tab.Current.SendEvent(Event);
  Event.Kind := kMouseDown;
  Tab.Current.SendEvent(Event);
  Event.Kind := kMouseUp;
  Tab.Current.SendEvent(Event);
end;

{ A tab of a.test with a page that runs this }
function Run(const Script: RawByteString): TWebContents;
begin
  Watcher.Color := '';
  Result := NewTab;
  Go(Result, 'https://a.test/run?' + EncodeUriComponent(SV(Script)));
end;

{ --- the tests --- }

{ a page in another process is seen here }
procedure Shows;
var
  Tab: TWebContents;
begin
  Begin_;
  Tab := NewTab;
  EXPECT_EQ('', string(Tab.Address));
  Go(Tab, 'https://a.test/');
  EXPECT_EQ('https://a.test/', string(Tab.Address));
  EXPECT_TRUE(Tab.IsLoading);
  EXPECT_EQ('a1 1', WaitForTitle(Tab, 'a1 1'));
  EXPECT_EQ('ff0000', WaitForColor(Tab, 'ff0000'));
  EXPECT_FALSE(Tab.CanGoBack);
  EXPECT_EQ('https:a.test', StringReplace(string(Tab.Current.Process.Lock.Site), '//', '', []));
  EXPECT_EQ(1, Length(PageProcesses));
  EXPECT_EQ('', string(Trouble));
  Tab.Free;
  End_;
end;

{ from one site to another, and back: each has a process, and the old page is as it was }
procedure Sites;
var
  Tab: TWebContents;
  First: TPageProcess;
begin
  Begin_;
  Tab := NewTab;
  Go(Tab, 'https://a.test/');
  EXPECT_EQ('a1 1', WaitForTitle(Tab, 'a1 1'));
  First := Tab.Current.Process;
  Go(Tab, 'https://a.test/two');
  EXPECT_EQ('two 2', WaitForTitle(Tab, 'two 2'));
  EXPECT_TRUE(First = Tab.Current.Process);
  Go(Tab, 'https://b.test/');
  EXPECT_EQ('b 3', WaitForTitle(Tab, 'b 3'));
  EXPECT_FALSE(First = Tab.Current.Process);
  EXPECT_EQ('0000ff', WaitForColor(Tab, '0000ff'));
  EXPECT_TRUE(Tab.CanGoBack);
  EXPECT_FALSE(Tab.CanGoForward);
  Tab.Traverse(-1);
  EXPECT_EQ('two 2', WaitForTitle(Tab, 'two 2'));
  EXPECT_TRUE(First = Tab.Current.Process);
  EXPECT_EQ('ffff00', WaitForColor(Tab, 'ffff00'));
  EXPECT_TRUE(Tab.CanGoForward);
  Tab.Traverse(1);
  EXPECT_EQ('b 3', WaitForTitle(Tab, 'b 3'));
  { over the edge of a piece to its middle. The page was kept }
  Tab.Traverse(-2);
  EXPECT_EQ('a2 3', WaitForTitle(Tab, 'a2 3'));
  EXPECT_FALSE(Tab.CanGoBack);
  EXPECT_TRUE(Tab.CanGoForward);
  Tab.Traverse(1);
  EXPECT_EQ('two 2', WaitForTitle(Tab, 'two 2'));
  Tab.Traverse(1);
  EXPECT_EQ('b 3', WaitForTitle(Tab, 'b 3'));
  { none of them was asked for twice }
  EXPECT_EQ(' a.test/ a.test/two b.test/', StringReplace(string(Log), ' a.test/favicon.ico', '', [rfReplaceAll]));
  { another way from the middle: what was behind it is gone }
  Tab.Traverse(-1);
  EXPECT_EQ('two 2', WaitForTitle(Tab, 'two 2'));
  Go(Tab, 'https://a.test/stored');
  WaitForTitle(Tab, 'undefined undefined');
  EXPECT_FALSE(Tab.CanGoForward);
  EXPECT_EQ('', string(Trouble));
  Tab.Free;
  End_;
end;

{ a page goes to another site by itself: by a link, instead of itself, and by its server }
procedure Leads;
var
  Tab: TWebContents;
begin
  Begin_;
  Tab := NewTab;
  Go(Tab, 'https://a.test/');
  EXPECT_EQ('a1 1', WaitForTitle(Tab, 'a1 1'));
  Go(Tab, 'https://a.test/moved');
  EXPECT_EQ('b 2', WaitForTitle(Tab, 'b 2'));
  EXPECT_EQ('https://b.test/', string(Tab.Address));
  EXPECT_EQ('https://b.test', string(Tab.Current.Process.Lock.Site));
  Tab.Traverse(-1);
  EXPECT_EQ('a2 2', WaitForTitle(Tab, 'a2 2'));
  Go(Tab, 'https://a.test/for-b');
  EXPECT_EQ('b 2', WaitForTitle(Tab, 'b 2'));
  Tab.Traverse(-1);
  WaitForTitle(Tab, 'a3 2');
  EXPECT_EQ('https://a.test/', string(Tab.Address));
  Tab.Free;
  { the same without a page before it }
  Tab := NewTab;
  Go(Tab, 'https://a.test/to-b');
  EXPECT_EQ('b 1', WaitForTitle(Tab, 'b 1'));
  EXPECT_FALSE(Tab.CanGoBack);
  Go(Tab, 'https://a.test/empty');
  WaitForTitle(Tab, 'b 1');
  EXPECT_FALSE(Tab.IsLoading);
  EXPECT_EQ('https://b.test/', string(Tab.Address));
  EXPECT_EQ('', string(Trouble));
  Tab.Free;
  End_;
end;

{ two tabs of one site are in one process, and a page that hangs or ends does not hold the others }
procedure Crashes;
var
  Tab, Same, Other, Fresh: TWebContents;
begin
  Begin_;
  Tab := NewTab;
  Same := NewTab;
  Other := NewTab;
  Go(Tab, 'https://a.test/');
  EXPECT_EQ('a1 1', WaitForTitle(Tab, 'a1 1'));
  Go(Same, 'https://a.test/two');
  EXPECT_EQ('two 1', WaitForTitle(Same, 'two 1'));
  EXPECT_TRUE(Tab.Current.Process = Same.Current.Process);
  Go(Other, 'https://b.test/');
  EXPECT_EQ('b 1', WaitForTitle(Other, 'b 1'));
  EXPECT_FALSE(Tab.Current.Process = Other.Current.Process);
  Tab.Current.Process.Distrust;
  StepPageProcesses;
  EXPECT_TRUE(Tab.IsCrashed);
  EXPECT_TRUE(Same.IsCrashed);
  EXPECT_FALSE(Other.IsCrashed);
  EXPECT_EQ('https://a.test/', string(Tab.Address));
  Other.Current.Navigate(TGURL.Create(SV(RawByteString('https://b.test/cookies'))), True);
  EXPECT_EQ('[]', WaitForTitle(Other, '[]'));
  { loaded again }
  Tab.Reload;
  EXPECT_EQ('a1 1', WaitForTitle(Tab, 'a1 1'));
  EXPECT_FALSE(Tab.IsCrashed);
  { the end comes before the first page does: the address is still known, and can be asked for again }
  Fresh := NewTab;
  Go(Fresh, 'https://b.test/');
  if Fresh.Current.Process.Lock.Site = '' then Fresh.Current.Process.Distrust;
  Other.Current.Process.Distrust;
  StepPageProcesses;
  EXPECT_TRUE(Fresh.IsCrashed);
  EXPECT_EQ('https://b.test/', string(Fresh.Address));
  Fresh.Reload;
  EXPECT_EQ('b 1', WaitForTitle(Fresh, 'b 1'));
  Fresh.Free;
  { a loop without an end }
  Go(Tab, 'https://a.test/hang');
  EXPECT_EQ('hangs', WaitForTitle(Tab, 'hangs'));
  RunFor(Tab, 500000);
  Go(Other, 'https://b.test/');
  EXPECT_EQ('b 3', WaitForTitle(Other, 'b 3'));
  Tab.Free;
  Same.Free;
  Other.Free;
  End_;
end;

{ each site sees only what is its own }
procedure Stores;
var
  Tab: TWebContents;
begin
  Begin_;
  Tab := NewTab;
  Go(Tab, 'https://a.test/cookies');
  EXPECT_EQ('seen=1; own=3', WaitForTitle(Tab, 'seen=1; own=3'));
  Go(Tab, 'https://b.test/cookies');
  EXPECT_EQ('[]', WaitForTitle(Tab, '[]'));
  Go(Tab, 'https://a.test/store');
  EXPECT_EQ('stored', WaitForTitle(Tab, 'stored'));
  { the process goes, and what it has stored stays. The other one has to be asked for again }
  Tab.Navigate(TGURL.Create(SV(RawByteString('data:text/html,<title>nothing</title>'))));
  EXPECT_EQ('nothing', WaitForTitle(Tab, 'nothing'));
  RunFor(Tab, 300000);
  ProcessForSite('https://a.test').Distrust;
  StepPageProcesses;
  Go(Tab, 'https://a.test/stored');
  EXPECT_EQ('local session', WaitForTitle(Tab, 'local session'));
  Go(Tab, 'https://a.test/read');
  EXPECT_EQ('refused', WaitForTitle(Tab, 'refused'));
  Tab.Free;
  End_;
end;

procedure Questions;
var
  Tab: TWebContents;
begin
  Begin_;
  Tab := NewTab;
  Go(Tab, 'https://a.test/ask');
  WaitForQuestion(Tab);
  EXPECT_TRUE(Tab.Current.Asking.IsOpen);
  EXPECT_EQ('Who?', string(Tab.Current.Asking.Text));
  EXPECT_EQ('me', string(Tab.Current.Asking.Fallback));
  Tab.Current.Answer(True, 'you ');
  WaitForQuestion(Tab);
  EXPECT_EQ('Sure?', string(Tab.Current.Asking.Text));
  Tab.Current.Answer(True, '');
  EXPECT_EQ('said you true', WaitForTitle(Tab, 'said you true'));
  EXPECT_EQ(2, Watcher.Asked);
  { a list }
  Watcher.Pictures := 0;
  Go(Tab, 'https://a.test/list');
  EXPECT_EQ('list', WaitForTitle(Tab, 'list'));
  WaitForPicture(Tab);
  Press(Tab);
  WaitForChoice(Tab);
  if not Watcher.HasQuestion then Exit;
  EXPECT_EQ(2, Length(Watcher.Question.Items));
  EXPECT_EQ(300, Watcher.Question.Area.Width);
  Tab.Current.Choose(Watcher.Question.Number, Watcher.Question.Items[1].Value);
  EXPECT_EQ('two', WaitForTitle(Tab, 'two'));
  { a page that wants to be asked before it is left }
  Go(Tab, 'https://a.test/stay');
  RunFor(Tab, 300000);
  Press(Tab);
  EXPECT_EQ('pressed', WaitForTitle(Tab, 'pressed'));
  Tab.Close;
  WaitForQuestion(Tab);
  EXPECT_TRUE(Tab.Current.Asking.Kind = kAskToStay);
  Tab.Current.Answer(True, '');
  RunFor(Tab, 200000);
  EXPECT_EQ(0, Watcher.Closed);
  Go(Tab, 'https://b.test/');
  WaitForQuestion(Tab);
  Tab.Current.Answer(False, '');
  EXPECT_EQ('b 4', WaitForTitle(Tab, 'b 4'));
  EXPECT_EQ('', string(Trouble));
  Tab.Free;
  End_;
end;

{ a page opens another one, of another site, and closes it }
procedure Opens;
var
  Tab: TWebContents;
  Until_: Int64;
begin
  Begin_;
  Tab := NewTab;
  Go(Tab, 'https://a.test/open');
  EXPECT_EQ('opener', WaitForTitle(Tab, 'opener'));
  Press(Tab);
  Until_ := PlatformMicros + kPatience;
  while (Opened = nil) and (PlatformMicros < Until_) do StepAll(Tab);
  EXPECT_EQ(1, Length(Opened));
  if Opened = nil then Exit;
  EXPECT_EQ('b 1', WaitForTitle(Opened[0], 'b 1'));
  EXPECT_FALSE(Opened[0].Current.Process = Tab.Current.Process);
  EXPECT_FALSE(Opened[0].CanGoBack);
  EXPECT_EQ(0, Watcher.Closed);
  Press(Tab);
  while (Watcher.Closed = 0) and (PlatformMicros < Until_) do StepAll(Tab);
  EXPECT_EQ(1, Watcher.Closed);
  Opened[0].Free;
  Opened := nil;
  Tab.Free;
  EXPECT_EQ('', string(Trouble));
  End_;
end;

{ a tab whose page was thrown away comes back when it is looked at }
procedure Discards;
var
  Tab, Other: TWebContents;
begin
  Begin_;
  Tab := NewTab;
  Go(Tab, 'https://a.test/');
  EXPECT_EQ('a1 1', WaitForTitle(Tab, 'a1 1'));
  EXPECT_FALSE(Tab.Discard);
  Tab.SetShown(False);
  Other := NewTab;
  RunFor(Tab, 200000);
  EXPECT_TRUE(Tab.Discard);
  EXPECT_EQ('https://a.test/', string(Tab.Address));
  EXPECT_FALSE(Tab.IsLoading);
  RunFor(Tab, 200000);
  EXPECT_EQ(1, Length(PageProcesses));
  Other.SetShown(False);
  Tab.SetShown(True);
  EXPECT_EQ('a1 1', WaitForTitle(Tab, 'a1 1'));
  EXPECT_EQ('ff0000', WaitForColor(Tab, 'ff0000'));
  Tab.Free;
  Other.Free;
  EXPECT_EQ('', string(Trouble));
  End_;
end;

function NoClipboard: UnicodeString;
begin
  Result := 'what somebody has copied';
end;

var
  Written: UnicodeString;

procedure NoteWritten(const Text: UnicodeString);
begin
  Written := Text;
end;

{ What a page process gets that says whatever it wants: only what is of its own site, and with other things it is ended
  }
procedure BreaksOut;

  function Try_(const What: RawByteString): string;
  var
    Tab: TWebContents;
    Until_: Int64;
  begin
    Tab := NewTab;
    Go(Tab, 'https://a.test/bad/' + What);
    Until_ := PlatformMicros + kPatience;
    while (PlatformMicros < Until_) and (Tab.State.Title = '') and not Tab.IsCrashed do StepAll(Tab);
    Result := string(Tab.State.Title);
    if Tab.IsCrashed then Result := 'ended';
    { nothing of the other site may stand above the page }
    EXPECT_FALSE(Pos('b.test', string(Tab.Address)) > 0);
    Tab.Free;
    StopPageProcesses;
  end;

  { The same as a frame in a page of a.test, where there is also one of c.test. Gives what the page says in the end.
    Neither that nor the frame of c.test may be any worse for it. }
  function TryPart(const What: RawByteString): string;
  var
    Tab: TWebContents;
    Until_: Int64;
    Count: SizeInt;
  begin
    Trouble := '';
    RoleOfPages := '--page';
    { the process of c.test is there already, and stays in the right hands }
    Tab := Run('onmousedown = () => { onmousedown = null; frame("b").src = "https://b.test/bad/' + What + '"; ' +
      'frame("c", "color(`#00ff00`)") }; localStorage.x = 1; frame("c", "localStorage.x = 1; tell(`1`)")');
    WaitForTitle(Tab, '1;');
    Count := Length(PageProcesses);
    RoleOfPages := kRoleOfHostile;
    Press(Tab, 10, 10);
    Until_ := PlatformMicros + kPatience;
    while (PlatformMicros < Until_) and (Tab.State.Title = '1;') and not Tab.IsCrashed and (Trouble = '') do
      StepAll(Tab);
    Result := string(Tab.State.Title);
    if Trouble <> '' then Result := Result + 'ended';
    EXPECT_FALSE(Tab.IsCrashed);
    EXPECT_EQ('https://a.test/run', Copy(string(Tab.Address), 1, 18));
    { the other frame lies above it, and is still there }
    EXPECT_EQ('00ff00', WaitForColor(Tab, '00ff00'));
    EXPECT_EQ(2, Count);
    Tab.Free;
    StopPageProcesses;
  end;

var
  Tab: TWebContents;
  I: SizeInt;
begin
  Begin_;
  OnReadText := NoClipboard;
  OnWriteText := NoteWritten;
  Written := '';
  { something that is worth having }
  Tab := NewTab;
  Go(Tab, 'https://b.test/store');
  EXPECT_EQ('stored', WaitForTitle(Tab, 'stored'));
  Tab.Free;
  StopPageProcesses;
  RoleOfPages := kRoleOfHostile;
  EXPECT_EQ('got ', Try_('cookies'));
  EXPECT_EQ('got ', Try_('storage'));
  EXPECT_EQ('got nothing,nothing,,nothing,,0', Try_('fetch'));
  EXPECT_EQ('got nothing,nothing,', Try_('files'));
  EXPECT_EQ('got ', Try_('clipboard'));
  EXPECT_EQ('', string(Written));
  EXPECT_EQ('got nothing,seen Accept Sec-Fetch-Site Sec-Fetch-Mode Sec-Fetch-Dest', Try_('header'));
  EXPECT_EQ('ended', Try_('address'));
  EXPECT_EQ('ended', Try_('history'));
  EXPECT_EQ('ended', Try_('picture'));
  EXPECT_EQ('ended', Try_('kind'));
  EXPECT_EQ('ended', Try_('short'));
  EXPECT_EQ('ended', Try_('long'));
  EXPECT_EQ('ended', Try_('places'));
  for I := 0 to High(Opened) do Opened[I].Free;
  Opened := nil;
  EXPECT_EQ('1;got nothing;', TryPart('others'));
  EXPECT_EQ('1;got ;', TryPart('post'));
  EXPECT_EQ('1;got ;', TryPart('bytes'));
  EXPECT_EQ('1;got 0000;', TryPart('store'));
  EXPECT_EQ('1;ended', TryPart('origin'));
  EXPECT_EQ('1;ended', TryPart('port'));
  EXPECT_EQ('1;ended', TryPart('frames'));
  EXPECT_EQ('1;ended', TryPart('many'));
  EXPECT_EQ('1;ended', TryPart('holes'));
  EXPECT_EQ('1;ended', TryPart('place'));
  EXPECT_EQ('1;ended', TryPart('history'));
  RoleOfPages := '--page';
  { and the other site has kept what it had }
  Tab := NewTab;
  Go(Tab, 'https://b.test/stored');
  EXPECT_EQ('local undefined cookie=5', WaitForTitle(Tab, 'local undefined cookie=5'));
  Tab.Free;
  End_;
  OnReadText := nil;
  OnWriteText := nil;
end;

{ A page within one of another site is in the process of its own site. }
procedure Frames;
var
  Tab: TWebContents;
  Said: UnicodeString;
  Event: TWindowEvent;
begin
  Begin_;
  Tab := NewTab;
  Go(Tab, 'https://a.test/outer');
  Said := 'https://b.test ["inner",100,100,true,"inner",1,1] true;loaded;';
  EXPECT_EQ(string(Said), WaitForTitle(Tab, Said));
  EXPECT_EQ(2, Length(PageProcesses));
  { its picture is in that of the page }
  EXPECT_EQ('00ff00', WaitForColor(Tab, '00ff00'));
  { the mouse is over it, and with that it gets the keyboard }
  Press(Tab);
  Said := Said + 'https://b.test ["down",0,50] true;';
  EXPECT_EQ(string(Said), WaitForTitle(Tab, Said));
  Event := Default(TWindowEvent);
  Event.Kind := kKeyDown;
  Event.Key := 'a';
  Event.Code := 'KeyA';
  Tab.Current.SendEvent(Event);
  Said := Said + 'https://b.test ["key","a",true] true;';
  { A port goes along with a message. Then the address of the frame changes behind #, then a page of the own site comes
    into it, and the history leads back to the one before. Then it is taken out }
  Said := Said + 'port 42;https://b.test ["hash","#x",2] true;home 3;loaded;' +
    'https://b.test ["inner",100,100,true,"inner",1,3] true;left 0;';
  EXPECT_EQ(string(Said), WaitForTitle(Tab, Said));
  Tab.Free;
  End_;
  EXPECT_EQ(Trouble, '');
end;

{ it has to say this }
procedure Says(const Script: RawByteString; const What: UnicodeString);
var
  Tab: TWebContents;
begin
  Tab := Run(Script);
  EXPECT_EQ(string(What), WaitForTitle(Tab, What));
  Tab.Free;
end;

{ what scripts see of frames in other processes }
procedure FramesWithin;
var
  Tab: TWebContents;
begin
  Begin_;
  { a page around b, around a, around c. The two of a are in the same process, and reach each other }
  Tab := Run('frame("b", () => frame("a", () => { top.say("same " + (top.frames[0][0] === window) + frames.length); ' +
    'let f = frame("c", () => { color("#0000ff"); tell([top.length, parent.length, parent.parent.length, ' +
    'parent.parent.parent === top].join()) }); f.style.left = f.style.top = 0; }).style.top = 0)');
  EXPECT_EQ('same true0;1,1,1,true;', WaitForTitle(Tab, 'same true0;1,1,1,true;'));
  EXPECT_EQ('0000ff', WaitForColor(Tab, '0000ff'));
  EXPECT_EQ(3, Length(PageProcesses));
  Tab.Free;
  { nothing of the other one can be reached }
  Says('let f = frame("b", "tell(\"there\")"); f.onload = () => { let w = f.contentWindow; ' +
    'for (let t of [() => w.document, () => w.location.href, () => w.x, () => w.localStorage]) ' +
    'try { t(); say("bad") } catch (e) { say(e.name) } say(f.contentDocument + typeof w.postMessage); }',
    'there;SecurityError;SecurityError;SecurityError;SecurityError;nullfunction;');
  { one of nobody }
  Says('addEventListener("message", e => say(e.origin)); frame("b", ' +
    '"try { localStorage } catch (e) { tell(e.name + origin) }", { sandbox: "allow-scripts" })',
    'SecurityErrornull;null;');
  { no scripts there }
  Says('frame("b", "tell(1)", { sandbox: "" }).onload = () => say("loaded")', 'loaded;');
  { a page that does not want to be there. The one around it is not told }
  Says('let f = frame("b", "tell(1)"); f.src = f.src.replace("run", "deny"); ' +
    'f.onload = () => say("loaded " + f.contentDocument)', 'loaded null;');
  { back to the first page that a frame had, which is of another site than the second one }
  Says('frame("b", () => tell("other")); let n = 0; frame("b", () => { onload = () => setTimeout(() => ' +
    'tell("first " + history.length)); onmessage = () => location.href = page("a", "parent.second()") }).name = "x"; ' +
    'addEventListener("message", e => { if (e.data == "first 1") frames[1].postMessage("go", "*") }); ' +
    'function second() { say("second " + ' +
    'history.length); setTimeout(() => history.back(), 50); }',
    'other;first 1;go;second 2;first 2;');
  { a page that leads the one around it elsewhere }
  Says('frame("b", "top.location = page(\"a\", \"say(`moved`)\")")', 'moved;');
  { the size of the frame, and pictures that come one after the other }
  Says('let f = frame("b", "onresize = () => { tell(`now ${innerWidth}`); requestAnimationFrame(() => ' +
    'requestAnimationFrame(() => tell(`drawn`))) }; tell(`was ${innerWidth}`)"); ' +
    'addEventListener("message", e => { if (e.data == "was 200") f.style.width = "80px" })',
    'was 200;now 80;drawn;');
  End_;
  EXPECT_EQ('', string(Trouble));
end;

{ storage and cookies of a site within another one are others than those that it has at home }
procedure FramesKeep;
var
  Tab: TWebContents;
begin
  Begin_;
  Says('frame("b", "localStorage.x = 1; sessionStorage.y = 2; document.cookie = `c=1; SameSite=None; Secure`; ' +
    'document.cookie = `d=1`; tell(`set ` + document.cookie)")', 'set c=1;');
  Says('frame("b", "tell(localStorage.x + sessionStorage.y)")', '1undefined;');
  Tab := NewTab;
  Go(Tab, 'https://b.test/run?say(localStorage.x)');
  EXPECT_EQ('undefined;', WaitForTitle(Tab, 'undefined;'));
  Tab.Free;
  { the other tests count the cookies }
  Says('frame("b", "document.cookie = `c=; SameSite=None; Secure; max-age=0`; tell(`now ` + document.cookie)")',
    'now ;');
  End_;
  EXPECT_EQ('', string(Trouble));
end;

{ the process of a frame ends, and the page around it goes on }
procedure FramesCrash;
var
  Tab: TWebContents;
  Process, Other: TPageProcess;
begin
  Begin_;
  Tab := Run('let f = frame("b", "color(`#00ff00`); tell(`one`)"); onmousedown = () => { say("go"); f.src = ' +
    'page("b", "color(`#ff0000`); tell(`two`)") }');
  EXPECT_EQ('one;', WaitForTitle(Tab, 'one;'));
  EXPECT_EQ('00ff00', WaitForColor(Tab, '00ff00'));
  Other := nil;
  for Process in PageProcesses do
    if Process <> Tab.Current.Process then Other := Process;
  EXPECT_TRUE(Other <> nil);
  if Other = nil then Exit;
  Other.Distrust;
  StepPageProcesses;
  EXPECT_FALSE(Tab.IsCrashed);
  RunFor(Tab, 300000);
  EXPECT_FALSE(Watcher.Color = '00ff00');
  Press(Tab, 10, 10);
  EXPECT_EQ('one;go;two;', WaitForTitle(Tab, 'one;go;two;'));
  EXPECT_EQ('ff0000', WaitForColor(Tab, 'ff0000'));
  { loaded again, everything starts anew }
  Tab.Reload;
  EXPECT_EQ('one;', WaitForTitle(Tab, 'one;'));
  EXPECT_EQ('00ff00', WaitForColor(Tab, '00ff00'));
  { once the page is gone, nobody needs the process of the frame any more }
  Go(Tab, 'https://a.test/run?say(1)');
  EXPECT_EQ('1;', WaitForTitle(Tab, '1;'));
  RunFor(Tab, 300000);
  EXPECT_EQ(1, Length(PageProcesses));
  Tab.Free;
  End_;
end;

{ mouse, wheel, keys, and what hangs over a page }
procedure FramesListen;
var
  Tab: TWebContents;
  Said: UnicodeString;

  procedure Send(Kind: TWindowEventKind; X, Y: LongInt; const Key: UnicodeString = ''; Delta: Double = 0);
  var
    Event: TWindowEvent;
  begin
    Event := Default(TWindowEvent);
    Event.Kind := Kind;
    Event.X := X;
    Event.Y := Y;
    Event.Key := Key;
    Event.Code := Key;
    Event.DeltaY := Delta;
    Tab.Current.SendEvent(Event);
  end;

  procedure Expect(const What: UnicodeString);
  begin
    Said := Said + What;
    EXPECT_EQ(string(Said), WaitForTitle(Tab, Said));
  end;

begin
  Begin_;
  Said := '';
  { something of the page lies over the frame, and the frame is twice as large as it thinks }
  Tab := Run('let f = frame("b", "onmousedown = e => tell(`in ${e.clientX},${e.clientY}`); onmouseout = e => ' +
    '{ if (!e.relatedTarget) tell(`left`) }; color(`#00ff00`); tell(`there`)"); ' +
    'f.style.cssText += ";width:100px;height:50px;transform-origin:0 0;transform:scale(2)"; ' +
    'let d = document.createElement("div"); d.style.cssText = ' +
    '"position:absolute;left:60px;top:60px;width:20px;height:20px;background:red"; document.body.append(d); ' +
    'onmousedown = e => say("out " + e.target.localName)');
  Expect('there;');
  { what nobody sees yet cannot be met by the mouse }
  EXPECT_EQ('00ff00', WaitForColor(Tab, '00ff00'));
  Send(kMouseMove, 150, 100);
  Send(kMouseDown, 150, 100);
  Send(kMouseUp, 150, 100);
  Expect('in 50,25;');
  Send(kMouseMove, 70, 70);
  Expect('left;');
  Send(kMouseDown, 70, 70);
  Send(kMouseUp, 70, 70);
  Expect('out div;');
  Tab.Free;
  { the wheel: first the frame, and when that is at its end the page around it }
  Said := '';
  Tab := Run('document.body.style.height = "1000px"; onscroll = () => say("page " + (scrollY > 0)); ' +
    'frame("b", "document.body.style.height = `110px`; onscroll = () => { if (scrollY == 10) tell(`frame`) }; ' +
    'color(`#00ff00`); tell(`there`)")');
  Expect('there;');
  EXPECT_EQ('00ff00', WaitForColor(Tab, '00ff00'));
  Send(kMouseMove, 150, 100);
  Send(kMouseWheel, 150, 100, '', 100);
  Expect('frame;');
  RunFor(Tab, 300000);
  Send(kMouseWheel, 150, 100, '', 30);
  Said := Said + 'page true;';
  EXPECT_EQ(string(Said), Copy(WaitForTitle(Tab, Said), 1, Length(Said)));
  Tab.Free;
  { Tab goes through the page, the frame and the page again }
  Said := '';
  Tab := Run('function field(n) { let i = document.createElement("input"); document.body.append(i); ' +
    'i.onfocus = () => say(n); i.onblur = () => say("-" + n); } field(1); ' +
    'frame("b", "for (let n of [2, 3]) { let i = document.createElement(`input`); document.body.append(i); ' +
    'i.onfocus = () => tell(`in` + n) } tell(`there`)"); field(4)');
  Expect('there;');
  Send(kKeyDown, 0, 0, 'Tab');
  Expect('1;');
  Send(kKeyDown, 0, 0, 'Tab');
  Expect('-1;in2;');
  Send(kKeyDown, 0, 0, 'Tab');
  Expect('in3;');
  Send(kKeyDown, 0, 0, 'Tab');
  Expect('4;');
  Tab.Free;
  { a list that hangs over the page, and a question }
  Said := '';
  Watcher.HasQuestion := False;
  Tab := Run('frame("b", () => { document.body.innerHTML = `<select style="display:block;width:200px;' +
    'height:100px;background:#00ff00"><option>one<option>two</select>`; ' +
    'document.querySelector("select").onchange = e => { alert("hello"); tell(e.target.value) }; tell("there") })');
  Expect('there;');
  EXPECT_EQ('00ff00', WaitForColor(Tab, '00ff00'));
  Press(Tab);
  WaitForChoice(Tab);
  EXPECT_TRUE(Watcher.HasQuestion);
  if not Watcher.HasQuestion then Exit;
  EXPECT_EQ(50, Watcher.Question.Area.X);
  EXPECT_EQ(50, Watcher.Question.Area.Y);
  EXPECT_EQ(200, Watcher.Question.Area.Width);
  Tab.Current.Choose(Watcher.Question.Number, Watcher.Question.Items[1].Value);
  WaitForQuestion(Tab);
  EXPECT_EQ('hello', string(Tab.Current.Asking.Text));
  Tab.Current.Answer(True, '');
  Expect('two;');
  Tab.Free;
  End_;
  EXPECT_EQ('', string(Trouble));
end;

procedure RegisterTests;
begin
  TEST('WebContentsTest', 'FramesWithin', FramesWithin);
  TEST('WebContentsTest', 'FramesKeep', FramesKeep);
  TEST('WebContentsTest', 'FramesCrash', FramesCrash);
  TEST('WebContentsTest', 'FramesListen', FramesListen);
  TEST('WebContentsTest', 'Frames', Frames);
  TEST('WebContentsTest', 'Shows', Shows);
  TEST('WebContentsTest', 'Sites', Sites);
  TEST('WebContentsTest', 'Leads', Leads);
  TEST('WebContentsTest', 'Crashes', Crashes);
  TEST('WebContentsTest', 'Stores', Stores);
  TEST('WebContentsTest', 'Questions', Questions);
  TEST('WebContentsTest', 'Opens', Opens);
  TEST('WebContentsTest', 'Discards', Discards);
  TEST('WebContentsTest', 'BreaksOut', BreaksOut);
end;

end.
