{ page_scripts_unittest - scripts in pages that use what blink gives them, and what they have to get. Each test is a
  page from a server that is not there, whose script sends back a text.
  The web platform tests go much further, but they are large and run on Linux only. These here show that the same works
  on every system.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit page_scripts_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;
{ makes ready what pages need. Only the first time does something }
procedure PrepareCore;
{ Script is the body of an async function in the head of a page, and gives a text }
procedure ExpectScript(const Expected, Script: RawByteString; IsSlow: Boolean = False);

implementation

uses
  SysUtils, blaise.testing, base.strings.string_view, base.threading.worker_pool, url.gurl, skia.pixmap, skia.strike,
  blink.core_initializer, blink.event_loop, blink.heap,
  blink.html_document_parser,
  net.net_errors, blink.fetcher, blink.local_frame, blink.page_layout, blink.fragment_painter, blink.layer_drawing,
  blink.paint_artifact, blink.qualified_name, blink.session_history, v8.compilation_cache;

var
  IsInitialized: Boolean;
  Page, Answered: RawByteString;
  HasAnswered: Boolean;
  { the color in the corner of the page when it has answered. 0 if there is nothing to see }
  Corner: LongWord;

{ The server: the page itself, the place where the script sends its text, and one that sends back what it gets. }
function Serve(const Request: TFetchRequest; out Answer: TFetched): Boolean;
var
  Path: RawByteString;
begin
  Answer := Default(TFetched);
  Answer.Status := 200;
  Answer.Url := Request.Url;
  Path := Request.Url.Path;
  if Path = '/page' then
  begin
    AddHeader(Answer.Headers, 'Content-Type', 'text/html');
    Answer.Body := Page;
  end
  else if Path = '/answer' then
  begin
    Answered := Request.Body;
    HasAnswered := True;
  end
  else if Path = '/echo' then
    Answer.Body := Request.Body
  else if Path = '/frame' then
  begin
    AddHeader(Answer.Headers, 'Content-Type', 'text/html');
    Answer.Body := '<!DOCTYPE html><body style="margin:0"><script>document.body.style.background="lime"</script>';
  end
  else if (Path = '/outer.js') or (Path = '/inner.js') or (Path = '/broken.js') or (Path = '/both.js') or
    (Path = '/one.js') or (Path = '/two.js') then
  begin
    AddHeader(Answer.Headers, 'Content-Type', 'text/javascript');
    if Path = '/outer.js' then
      Answer.Body := 'import { inner } from "./inner.js"; export const outer = inner + 1;'
    else if Path = '/inner.js' then
      Answer.Body := 'export const inner = 41;'
    else if Path = '/both.js' then
      Answer.Body := 'import { one } from "./one.js"; import { two } from "./two.js"; export const sum = one + two;'
    else if Path = '/one.js' then
      Answer.Body := 'export const one = 1;'
    else if Path = '/two.js' then
      Answer.Body := 'export const two = 2;'
    else
      Answer.Body := 'import "./missing.js";';
  end
  else
    Answer.Status := 404;
  Result := True;
end;

type
  { An answer that takes a while, as over a network. }
  TSlowStep = class(TFetchStep)
  private
    FLeft: LongInt;
  public
    function IsDone: Boolean; override;
  end;

function TSlowStep.IsDone: Boolean;
begin
  if FLeft > 0 then
    Dec(FLeft);
  Result := FLeft = 0;
end;

function StartSlowly(const Request: TFetchRequest): TFetchStep;
begin
  Result := TSlowStep.Create;
  Result.IsThere := Serve(Request, Result.Answer);
  TSlowStep(Result).FLeft := 5;
  if Request.Url.Path = '/two.js' then
    TSlowStep(Result).FLeft := 8;
end;

{ Nothing to wait for: each time it is asked, the answers come a step nearer. }
procedure DoNotWait(Micros: Int64);
begin
  AdvanceFetches;
end;

{ Draws the window as it is now. }
function ColorInTheCorner(Window: TDOMWindow): LongWord;
var
  Layout: TPageLayout;
  Artifact: TPaintArtifact;
  Bitmap: TSkBitmap;
begin
  Layout := LaidOut(Window.Document);
  if Layout = nil then
    Exit(0);
  Artifact := TPaintArtifact.Create;
  try
    PaintPage(Layout.View, Layout.Result_.Box, Layout.Engine.Images, Artifact, True);
    Bitmap.Allocate(Layout.Size.Width, Layout.Size.Height);
    DrawArtifact(Artifact, Bitmap.Pixmap);
    Result := PLongWord(Bitmap.Pixmap.Pixels)^;
  finally
    Artifact.Free;
  end;
end;

procedure PrepareCore;
begin
  if not IsInitialized then
    InitializeCore;
  IsInitialized := True;
end;

{ Script is the body of an async function, which gives a text. IsSlow: no answer is there at once. }
procedure ExpectScript(const Expected, Script: RawByteString; IsSlow: Boolean);
var
  Frame: TFrame;
  Before: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
begin
  PrepareCore;
  Page := '<!DOCTYPE html><script>'#10 +
    'async function run() {'#10 + Script + #10'}'#10 +
    'run().catch(e => "threw " + e).then(text => fetch("/answer", { method: "POST", body: String(text) }));'#10 +
    '</script>';
  HasAnswered := False;
  Answered := '';
  Before := OnFetch;
  OnFetch := Serve;
  if IsSlow then
  begin
    OnStartFetch := StartSlowly;
    OnIsNetworkBusy := HasRunningFetches;
    OnWaitForNetwork := DoNotWait;
  end;
  Frame := NewPage;
  Frame.Navigate(TGURL.Create(SV('http://blaise.test/page')));
  { Without anything left to do no answer will come any more. }
  while not HasAnswered and RunTask do
    ;
  Corner := ColorInTheCorner(Frame.Window);
  OnFetch := Before;
  if IsSlow then
  begin
    OnStartFetch := nil;
    OnIsNetworkBusy := nil;
    OnWaitForNetwork := nil;
    DropFetches;
  end;
  EXPECT_TRUE(HasAnswered, 'the script comes to its end');
  EXPECT_EQ(Expected, Answered);
end;

type
  TIdleTask = class(TTask)
  public
    procedure Run; override;
  end;

procedure TIdleTask.Run;
begin
end;

{ An answer that is there but that nobody wants any more, because the navigation was canceled, is not given to the next
  one who asks for the same address. Neither is that of another frame. }
procedure PageScriptTest_AnswerNobodyWants;
var
  Request, Other: TFetchRequest;
  First, Second, Third: TPersistent<TIdleTask>;

  procedure LetCome;
  var
    I: LongInt;
  begin
    for I := 1 to 10 do
      AdvanceFetches;
  end;

begin
  OnStartFetch := StartSlowly;
  First.Obj := TIdleTask.Create;
  Second.Obj := TIdleTask.Create;
  Third.Obj := TIdleTask.Create;
  Request := TFetchRequest.Get(TGURL.Create(SV('http://blaise.test/one.js')));
  Request.Destination := 'iframe';
  Request.Frame := 7;
  EXPECT_TRUE(FetchLater(Request, First.Obj));
  LetCome;
  { its answer is there, and it could take that }
  EXPECT_FALSE(FetchLater(Request, First.Obj));
  Other := Request;
  Other.Frame := 8;
  EXPECT_TRUE(FetchLater(Other, Third.Obj));
  First.Obj.Cancel;
  EXPECT_TRUE(FetchLater(Request, Second.Obj));
  LetCome;
  EXPECT_FALSE(FetchLater(Request, Second.Obj));
  OnStartFetch := nil;
  DropFetches;
end;

{ --- streams --- }

procedure PageScriptTest_ReadableStream;
begin
  ExpectScript('1,2,3 closed 2',
    'let pulls = 0;'#10 +
    'const s = new ReadableStream({'#10 +
    '  start(c) { c.enqueue(1); },'#10 +
    '  pull(c) { pulls++; c.enqueue(pulls + 1); if (pulls == 2) c.close(); } }, { highWaterMark: 0 });'#10 +
    'const got = [];'#10 +
    'for await (const x of s) got.push(x);'#10 +
    'const r = s.getReader(); await r.closed;'#10 +
    'return got + " closed " + pulls;');
  ExpectScript('Error: no more true',
    'const s = new ReadableStream({ pull(c) { throw new Error("no more"); } });'#10 +
    'try { await s.getReader().read(); return "read"; } catch (e) { return e + " " + s.locked; }');
end;

{ The reader brings memory, which is filled and comes back as another object. }
procedure PageScriptTest_ByteStream;
begin
  ExpectScript('0 4 7,7,7,7 true',
    'const s = new ReadableStream({ type: "bytes", pull(c) {'#10 +
    '  const v = c.byobRequest.view; v.fill(7); c.byobRequest.respond(v.byteLength); } });'#10 +
    'const mine = new Uint8Array(4);'#10 +
    'const { value, done } = await s.getReader({ mode: "byob" }).read(mine);'#10 +
    'return mine.length + " " + value.length + " " + value + " " + !done;');
end;

procedure PageScriptTest_TeeAndPipe;
begin
  ExpectScript('a!b! | A,B | closed',
    'const source = new ReadableStream({ start(c) { c.enqueue("a"); c.enqueue("b"); c.close(); } });'#10 +
    'const [one, two] = source.tee();'#10 +
    'let text = "";'#10 +
    'const sink = new WritableStream({ write(x) { text += x; }, close() { ended = "closed"; } });'#10 +
    'let ended = "open";'#10 +
    'await one.pipeThrough(new TransformStream({ transform(x, c) { c.enqueue(x + "!"); } })).pipeTo(sink);'#10 +
    'const large = two.pipeThrough(new TransformStream({ transform(x, c) { c.enqueue(x.toUpperCase()); } }));'#10 +
    'return text + " | " + await Array.fromAsync(large) + " | " + ended;');
end;

{ Characters that are cut in two between the chunks come out whole. }
procedure PageScriptTest_TextStreams;
begin
  ExpectScript('226,130,172 8364 ok',
    'const bytes = await Array.fromAsync(new Blob(["\u20ac"]).stream());'#10 +
    'const cut = new ReadableStream({ start(c) {'#10 +
    '  c.enqueue(bytes[0].slice(0, 1)); c.enqueue(bytes[0].slice(1)); c.close(); } });'#10 +
    'const texts = await Array.fromAsync(cut.pipeThrough(new TextDecoderStream()));'#10 +
    'const halves = new ReadableStream({ start(c) { c.enqueue("\ud83d"); c.enqueue("\ude00"); c.close(); } });'#10 +
    'const back = await new Response(halves.pipeThrough(new TextEncoderStream())).text();'#10 +
    'return bytes[0] + " " + texts.join("").charCodeAt(0) + " " + (back == "\ud83d\ude00" ? "ok" : back);');
  ExpectScript('TypeError',
    'const bad = new Blob([new Uint8Array([255])]).stream();'#10 +
    'const texts = bad.pipeThrough(new TextDecoderStream("utf-8", { fatal: true }));'#10 +
    'try { await Array.fromAsync(texts); return "read"; }'#10 +
    'catch (e) { return e.name; }');
end;

procedure PageScriptTest_Compression;
begin
  ExpectScript('31,139 true 200000 true;120,156 true 200000 true;237,198 true 200000 true;',
    'const text = "0123456789".repeat(20000);'#10 +
    'let all = "";'#10 +
    'for (const format of ["gzip", "deflate", "deflate-raw"]) {'#10 +
    '  const packed = new Blob([text]).stream().pipeThrough(new CompressionStream(format));'#10 +
    '  const bytes = await new Response(packed).bytes();'#10 +
    '  const again = new Blob([bytes]).stream().pipeThrough(new DecompressionStream(format));'#10 +
    '  const out = await new Response(again).text();'#10 +
    '  all += bytes.slice(0, 2) + " " + (bytes.length < 2000) + " " + out.length + " " + (out == text) + ";";'#10 +
    '}'#10 +
    'return all;');
  ExpectScript('TypeError: Compressed input was truncated.',
    'const packed = new Uint8Array([120, 156, 75]);'#10 +
    'const out = new Blob([packed]).stream().pipeThrough(new DecompressionStream("deflate"));'#10 +
    'try { await new Response(out).text(); }'#10 +
    'catch (e) { return e; }');
end;

{ --- requests and answers --- }

procedure PageScriptTest_BodyStreams;
begin
  { reading some of it counts as reading it }
  ExpectScript('abc false true TypeError true',
    'const r = new Response("abc");'#10 +
    'const before = r.bodyUsed;'#10 +
    'const chunk = await r.body.getReader().read();'#10 +
    'let name = "none"; try { await r.text(); } catch (e) { name = e.name; }'#10 +
    'return new TextDecoder().decode(chunk.value) + " " + before + " " + r.bodyUsed + " " + name + " " +'#10 +
    '  (new Response().body === null);');
  { both copies can be read, whether the body is a text or a stream }
  ExpectScript('x x yz yz',
    'const a = new Response("x"), b = a.clone();'#10 +
    'const e = new TextEncoder();'#10 +
    'const c = new Response(new ReadableStream({ start(c) {'#10 +
    '  c.enqueue(e.encode("y")); c.enqueue(e.encode("z")); c.close(); } })), d = c.clone();'#10 +
    'return [await a.text(), await b.text(), await c.text(), await d.text()].join(" ");');
  { only bytes will do }
  ExpectScript('TypeError',
    'const r = new Response(new ReadableStream({ start(c) { c.enqueue("text"); c.close(); } }));'#10 +
    'try { return await r.text(); } catch (e) { return e.name; }');
end;

procedure PageScriptTest_Upload;
begin
  ExpectScript('one,two true',
    'const body = new ReadableStream({ start(c) { c.enqueue("one,"); c.enqueue("two"); c.close(); } })'#10 +
    '  .pipeThrough(new TextEncoderStream());'#10 +
    'const q = new Request("/echo", { method: "POST", body, duplex: "half" });'#10 +
    'const r = await fetch(q);'#10 +
    'return await r.text() + " " + q.bodyUsed;');
end;

{ Some write the names in the header without quotation marks and without spaces between. }
procedure PageScriptTest_FormData;
begin
  ExpectScript('1 f.txt text/plain x',
    'const text = "--b \r\nContent-Disposition: form-data;name=a\r\n\r\n1\r\n" +'#10 +
    '  "--b\r\nContent-Disposition: form-data; name=\"file\"; filename=f.txt\r\n\r\nx\r\n--b--\r\n";'#10 +
    'const r = new Response(text, { headers: { "Content-Type": "multipart/form-data; boundary=b" } });'#10 +
    'const f = await r.formData(), file = f.get("file");'#10 +
    'return [f.get("a"), file.name, file.type, await file.text()].join(" ");');
end;

{ --- modules --- }

procedure PageScriptTest_Import;
const
  { the module, one that is there already, and one that wants another that is missing }
  kScript =
    'const { outer } = await import("/outer.js"), { inner } = await import("/inner.js");'#10 +
    'let name = "none"; try { await import("/broken.js"); } catch (e) { name = e.name; }'#10 +
    'return outer + " " + inner + " " + name;';
begin
  ExpectScript('42 41 TypeError', kScript);
  { While the network is asked, the page goes on. }
  ExpectScript('42 41 TypeError', kScript, True);
  ExpectScript('timer,42',
    'const said = [];'#10 +
    'await Promise.all([import("/outer.js").then(m => said.push(m.outer)),'#10 +
    '  new Promise(done => setTimeout(done)).then(() => said.push("timer"))]);'#10 +
    'return said;', True);
  { Both need /two.js. When one of them has it, the other is ready as well, although what it asked for itself is still
    on its way. Even so each promise is settled only once. }
  ExpectScript('3 2',
    'const all = await Promise.all([import("/both.js"), import("/two.js")]);'#10 +
    'await new Promise(done => setTimeout(done, 20));'#10 +
    'return all[0].sum + " " + all[1].two;', True);
end;

{ A state is copied when it goes into the history and once more when somebody comes back to it. What the page gets is
  made of its own objects each time. }
procedure PageScriptTest_HistoryState;
begin
  ExpectScript('true 2 | true false 1 5 true null',
    'const given = { n: 1, b: new Blob(["bytes"]) };'#10 +
    'history.replaceState(given, "");'#10 +
    'const first = history.state;'#10 +
    'given.n = 7;'#10 +
    'let said = (first === history.state && first !== given) + " ";'#10 +
    'history.pushState({ n: 2 }, "", "#place");'#10 +
    'said += history.state.n + " | ";'#10 +
    'const e = await new Promise(done => { onpopstate = done; history.back(); });'#10 +
    'const s = history.state;'#10 +
    'said += (e.state === s) + " " + (s === first) + " " + s.n + " " + s.b.size + " " + (s instanceof Object);'#10 +
    'history.replaceState(null, "");'#10 +
    'return said + " " + history.state;');
end;

{ Back and forth between three pages. Those that were left are kept, and are shown again as they were. But if memory is
  short all but one go; then the one that is wanted now must not be among them, or it is read again. }
procedure PageScriptTest_KeptPages;

  procedure Check(IsShort: Boolean);
  const
    kSteps: array[0..7] of LongInt = (-1, 1, -1, -1, 1, 1, -2, 2);
  var
    Frame: TFrame;
    Before: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
    Much: Int64;
    Place, Step: LongInt;
    Windows: array[0..2] of TDOMWindow;

    procedure Wait;
    begin
      while RunTask do
        ;
      EXPECT_EQ(LongWord($FF00FF00), ColorInTheCorner(Frame.Window));
      EXPECT_EQ(Place, Frame.History.Index);
    end;

  begin
    Before := OnFetch;
    OnFetch := Serve;
    Much := MuchMemory;
    if IsShort then
      MuchMemory := 0
    else
      MuchMemory := High(Int64);
    Frame := NewPage;
    for Place := 0 to 2 do
    begin
      Frame.Navigate(TGURL.Create(SV(RawByteString('http://blaise.test/frame?') + AnsiChar(Ord('0') + Place))));
      Wait;
      Windows[Place] := Frame.Window;
    end;
    Place := 2;
    for Step in kSteps do
    begin
      Inc(Place, Step);
      Frame.Traverse(Step);
      Wait;
      if not IsShort then
        EXPECT_TRUE(Frame.Window = Windows[Place], 'the same page as before');
    end;
    MuchMemory := Much;
    OnFetch := Before;
  end;

begin
  PrepareCore;
  Check(False);
  Check(True);
end;

type
  { knows a page without keeping it }
  TWatched = class(TGarbageCollected)
  public
    Window: TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TWatched.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceWeak(Window);
end;

{ A page that nobody wants any more goes at once, whatever it has planned for later: timers for the next hour, a signal
  that will abort then, and a promise that failed and
    that somebody could still ask about. While it is only kept for going
  back, all of that stays with it. }
procedure PageScriptTest_OldPageGoes;
var
  Frame: TPersistent<TFrame>;
  Watched: TPersistent<TWatched>;
  Before: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
  Much: Int64;

  { Not until there is nothing to do, as that would be in an hour. }
  procedure Open(const Address: RawByteString);
  var
    Old: TDOMWindow;
    I: LongInt;
  begin
    Old := Frame.Obj.Window;
    Frame.Obj.Navigate(TGURL.Create(SV(Address)));
    for I := 1 to 100 do
      if (Frame.Obj.Window = Old) or (Frame.Obj.Window.Stage < TLoadStage.kLoaded) then
        RunTask;
    EXPECT_TRUE(Frame.Obj.Window <> Old, 'a new page');
  end;

begin
  PrepareCore;
  Before := OnFetch;
  OnFetch := Serve;
  Much := MuchMemory;
  MuchMemory := High(Int64);
  Page := '<!DOCTYPE html><script>setTimeout(() => 0, 3600000); setInterval(() => 0, 3600000);' +
    'AbortSignal.timeout(3600000); Promise.reject(new Error("no")); addEventListener("unhandledrejection", ' +
    'e => e.preventDefault())</script>';
  Frame.Obj := NewPage;
  Watched.Obj := TWatched.Create;
  Open('http://blaise.test/page');
  Watched.Obj.Window := Frame.Obj.Window;
  Open('http://blaise.test/frame');
  CollectAllGarbage;
  EXPECT_TRUE(Watched.Obj.Window <> nil, 'kept for going back');
  Frame.Obj.History.ForgetAllPages;
  CollectAllGarbage;
  EXPECT_TRUE(Watched.Obj.Window = nil, 'gone');
  { and nobody waits for those timers any more }
  while TimeToNextTask = 0 do
    RunTask;
  EXPECT_EQ(-1, TimeToNextTask);
  MuchMemory := Much;
  OnFetch := Before;
end;

{ What happens to pages when memory is short: their boxes go and come back when they are needed, and at last the page
  itself gives way to another one that says why, and can be loaded again. }
procedure PageScriptTest_ShortOfMemory;
var
  Frame: TFrame;
  Before: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
  First: TDOMWindow;

  procedure Wait;
  begin
    while RunTask do
      ;
  end;

begin
  PrepareCore;
  Before := OnFetch;
  OnFetch := Serve;
  Frame := NewPage;
  Frame.Navigate(TGURL.Create(SV(RawByteString('http://blaise.test/frame?1'))));
  Wait;
  First := Frame.Window;
  EXPECT_EQ(LongWord($FF00FF00), ColorInTheCorner(First));
  EXPECT_FALSE(Frame.ForgetLayouts(False), 'the page is still seen, and no other one is kept');
  EXPECT_TRUE(Frame.ForgetLayouts(True));
  EXPECT_FALSE(Frame.ForgetLayouts(True), 'they are gone already');
  EXPECT_EQ(LongWord($FF00FF00), ColorInTheCorner(First));
  { a page that is kept for going back }
  Frame.Navigate(TGURL.Create(SV(RawByteString('http://blaise.test/frame?2'))));
  Wait;
  Frame.ForgetLayouts(False);
  EXPECT_FALSE(Frame.ForgetLayouts(False));
  Frame.Traverse(-1);
  Wait;
  EXPECT_TRUE(Frame.Window = First);
  EXPECT_EQ(LongWord($FF00FF00), ColorInTheCorner(First));
  { the page goes, but its address and the history stay }
  EXPECT_TRUE(Frame.CanComeBack);
  Frame.GiveUp(ERR_OUT_OF_MEMORY);
  Wait;
  EXPECT_TRUE(Frame.Window.IsOfError);
  EXPECT_FALSE(Frame.Window = First);
  EXPECT_EQ('http://blaise.test/frame?1', UTF8Encode(Frame.Window.Document.Url));
  EXPECT_EQ(0, Frame.History.Index);
  Frame.Reload;
  Wait;
  EXPECT_FALSE(Frame.Window.IsOfError);
  EXPECT_EQ(LongWord($FF00FF00), ColorInTheCorner(Frame.Window));
  EXPECT_EQ(2, Frame.History.Count);
  OnFetch := Before;
  Frame.Detach;
end;

{ There is not enough memory for the boxes of all elements. The first ones have some, the others have none, and scripts
  see all of them. Once there is more memory, all are laid out. }
procedure PageScriptTest_TooLongForMemory;
const
  kScript = 'document.documentElement.append(document.createElement("body"));'#10 +
    'document.body.innerHTML = "<div>word</div>".repeat(6000);'#10 +
    'const all = document.body.children, high = i => all[i].getBoundingClientRect().height > 0;'#10 +
    'let said = all.length + " " + high(0) + " " + high(1000) + " " + high(5999);'#10 +
    '/* and again, when the old boxes are in the way */'#10 +
    'all[0].textContent = "other";'#10 +
    'said += " " + high(0) + " " + high(1000) + " " + high(5999);'#10 +
    '/* the line at the end stands below the last one that is shown */'#10 +
    'let last = 0; while (last < 5999 && high(last + 1)) ++last;'#10 +
    'said += " " + (document.body.getBoundingClientRect().bottom > all[last].getBoundingClientRect().bottom + 5);'#10 +
    'return said + " " + document.body.textContent.length;';
var
  Before: Int64;
begin
  PrepareCore;
  Before := MemoryOfMachine;
  { so there is only the least that a layout always gets }
  MemoryOfMachine := 1;
  ExpectScript('6000 true true false true true false true 24001', kScript);
  MemoryOfMachine := Before;
  ExpectScript('true', 'document.documentElement.append(document.createElement("body"));'#10 +
    'document.body.innerHTML = "<div>word</div>".repeat(6000);'#10 +
    'return document.body.lastChild.getBoundingClientRect().height > 0;');
end;

{ A long page is read in portions, and others have their turn in between. What a script writes still comes right after
  it, and the page is complete when it says so. }
procedure PageScriptTest_ReadInPortions;
var
  Frame: TFrame;
  Before: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
  Portion: Int64;
  Many: RawByteString;
  I: LongInt;
begin
  PrepareCore;
  Many := '';
  for I := 1 to 3000 do Many := Many + '<p>x</p>';
  Page := '<!DOCTYPE html><body><script>let seen = -1, state;'#10 +
    'const count = () => document.querySelectorAll("p").length;'#10 +
    'setTimeout(() => { seen = count(); state = document.readyState });'#10 +
    'document.addEventListener("DOMContentLoaded", () => fetch("/answer", { method: "POST", body: '#10 +
    '  [seen < 6001, state, count(), document.querySelector("i").previousSibling.textContent,'#10 +
    '  document.querySelector("i").nextSibling.id].join(" ") }));</script>' + Many +
    '<script>/*w*/document.write("<i>");document.write("written</i><u id=after></u>")</script>' + Many +
    '<p>last</p>';
  HasAnswered := False;
  Answered := '';
  Before := OnFetch;
  OnFetch := Serve;
  Portion := ParserPortion;
  ParserPortion := 0;
  Frame := NewPage;
  Frame.Navigate(TGURL.Create(SV('http://blaise.test/page')));
  while not HasAnswered and RunTask do
    ;
  ParserPortion := Portion;
  OnFetch := Before;
  EXPECT_EQ('true loading 6001 /*w*/document.write("<i>");document.write("written</i><u id=after></u>") after',
    Answered);
  Frame.Detach;
end;

{ What is marked has the colors of ::selection, or those of the browser. }
procedure PageScriptTest_SelectionColors;
const
  kScript = 'document.open();'#10 +
    'document.write("<!DOCTYPE html><style>body { margin: 0; font-size: 40px } " + rule + "</style><p><b>text</b>");'#10 +
    'document.close(); document.querySelector("p").style.margin = 0;'#10 +
    'getSelection().selectAllChildren(document.querySelector("b")); return "marked";';
begin
  ExpectScript('marked', 'const rule = "";'#10 + kScript);
  EXPECT_EQ(LongWord($FF1967D2), Corner);
  ExpectScript('marked', 'const rule = "::selection { background: rgb(1, 2, 3) }";'#10 + kScript);
  EXPECT_EQ(LongWord($FF010203), Corner);
  { it is that of the paragraph, as there is none for the element with the text }
  ExpectScript('marked', 'const rule = "p::selection { background: rgb(4, 5, 6) }";'#10 + kScript);
  EXPECT_EQ(LongWord($FF040506), Corner);
end;

{ Every change of a page gives new styles only to those elements that it can matter for. Here is one of each kind, and
  each time the color of an element that is not the one that has changed itself. }
procedure PageScriptTest_StylesAfterChanges;
begin
  ExpectScript('inherit class next nth has -has +has -+has attr link -link checked empty -empty first last focus dir',
    'const names = {}, rules = [];'#10 +
    '["inherit", "class", "next", "nth", "has", "hasnext", "attr", "link", "checked", "empty", "first", "last",'#10 +
    '  "focus", "dir"].forEach((name, i) => names["rgb(" + (i + 1) + ", 0, 0)"] = name);'#10 +
    'const color = name => "color: " + Object.keys(names).find(c => names[c] == name);'#10 +
    'const style = document.createElement("style");'#10 +
    'style.textContent = `div { color: black } .in b { ${color("class")} } .on + p { ${color("next")} }'#10 +
    '  :nth-child(2 of .n) { ${color("nth")} } .h:has(.deep) i { ${color("has")} }'#10 +
    '  .f:has(+ .g) { ${color("hasnext")} } [data-x="1"] > s { ${color("attr")} } a:link u { ${color("link")} }'#10 +
    '  input:checked + em { ${color("checked")} } .e:empty + q { ${color("empty")} }'#10 +
    '  .l > :first-child { ${color("first")} } .l > :last-child { ${color("last")} }'#10 +
    '  .w:focus-within h1 { ${color("focus")} } .d:dir(rtl) { ${color("dir")} }`;'#10 +
    'document.head.append(style);'#10 +
    'const make = html => { const e = document.createElement("div"); e.innerHTML = html;'#10 +
    '  document.documentElement.append(e); return e; };'#10 +
    'const of = e => names[getComputedStyle(e).color] || "none", said = [];'#10 +
    'const $ = (e, what) => e.querySelector(what);'#10 +
    '{ const e = make("<b>x</b>"); of($(e, "b")); e.style.color = "rgb(1, 0, 0)"; said.push(of($(e, "b")));'#10 +
    '  e.className = "in"; said.push(of($(e, "b"))); }'#10 +
    '{ const e = make("<h2></h2><p>x</p>"); of($(e, "p")); $(e, "h2").className = "on"; said.push(of($(e, "p"))); }'#10 +
    '{ const e = make("<h2></h2><h3 class=n></h3>"); of($(e, "h3")); $(e, "h2").className = "n";'#10 +
    '  said.push(of($(e, "h3"))); }'#10 +
    '{ const e = make("<div class=h><span></span><i>x</i></div>"), i = $(e, "i"), s = $(e, "span"); of(i);'#10 +
    '  const deep = document.createElement("span"); deep.className = "deep"; s.append(deep); said.push(of(i));'#10 +
    '  deep.remove(); said.push(of(i) == "none" ? "-has" : "wrong"); }'#10 +
    '{ const e = make("<h2 class=f></h2><h3></h3>"), f = $(e, "h2"); of(f); $(e, "h3").className = "g";'#10 +
    '  said.push(of(f) == "hasnext" ? "+has" : "wrong"); $(e, "h3").remove();'#10 +
    '  said.push(of(f) == "none" ? "-+has" : "wrong"); }'#10 +
    '{ const e = make("<s>x</s>"); of($(e, "s")); e.dataset.x = 1; said.push(of($(e, "s"))); }'#10 +
    '{ const e = make("<a><u>x</u></a>"), u = $(e, "u"); of(u); $(e, "a").href = "/x"; said.push(of(u));'#10 +
    '  $(e, "a").removeAttribute("href"); said.push(of(u) == "none" ? "-link" : "wrong"); }'#10 +
    '{ const e = make("<input type=checkbox><em>x</em>"); of($(e, "em")); $(e, "input").checked = true;'#10 +
    '  said.push(of($(e, "em"))); }'#10 +
    '{ const e = make("<h2 class=e>x</h2><q>x</q>"), q = $(e, "q"), h = $(e, "h2"); of(q); h.firstChild.remove();'#10 +
    '  said.push(of(q)); h.append("y"); said.push(of(q) == "none" ? "-empty" : "wrong"); }'#10 +
    '{ const e = make("<div class=l><h2></h2><h3></h3><h4></h4></div>"); of($(e, "h3")); $(e, "h2").remove();'#10 +
    '  said.push(of($(e, "h3"))); $(e, "h4").after($(e, "h3")); said.push(of($(e, "h3"))); }'#10 +
    '{ const e = make("<div class=w><h1>x</h1><button>y</button></div>"); of($(e, "h1")); $(e, "button").focus();'#10 +
    '  said.push(of($(e, "h1"))); $(e, "button").blur(); }'#10 +
    '{ const e = make("<h2 dir=auto class=d><b>x</b></h2>"), h = $(e, "h2"); of(h);'#10 +
    '  $(e, "b").firstChild.data = "\u05d0"; said.push(of(h)); }'#10 +
    'return said.join(" ");');
end;

{ A script has a page of five hundred paragraphs laid out again and again. Each layout takes some 5 MB, and they must not
  all wait until the script ends. How much may come together depends on the memory of the computer (blink.heap), so for
  this test every computer is one with 1 GB, and a collection makes the new limits count. If another test has used more
  before, this one sees nothing. }
procedure PageScriptTest_LayoutInLoop;
var
  Before: PtrUInt;
  Machine: Int64;
begin
  PrepareCore;
  Machine := MemoryOfMachine;
  MemoryOfMachine := 1024 * 1024 * 1024;
  CollectAllGarbage;
  Before := GetFPCHeapStatus.MaxHeapUsed;
  ExpectScript('true 500',
    'const body = document.body || document.documentElement.appendChild(document.createElement("body"));'#10 +
    'const e = body.appendChild(document.createElement("div"));'#10 +
    'for (let i = 0; i < 500; i++)'#10 +
    '  e.appendChild(document.createElement("p")).innerHTML = "one <b>two</b> three";'#10 +
    'let sum = 0;'#10 +
    'for (let i = 0; i < 40; i++) { e.style.width = 300 + i + "px"; sum += e.lastChild.offsetTop; }'#10 +
    'const said = (sum > 0) + " " + e.childNodes.length;'#10 +
    'e.remove();'#10 +
    'return said;');
  { With 1 GB it tidies up after 32 MB or a little more, and all forty layouts would be 200 MB }
  EXPECT_TRUE(GetFPCHeapStatus.MaxHeapUsed - Before < 100 * 1024 * 1024);
  MemoryOfMachine := Machine;
  CollectAllGarbage;
end;

{ Input elements of one type share a style, but never with those of another type: one for dates is always written from
  left to right, and a check box has no padding whatever the page says. Each stands beside others that have the same
  rules, and one changes its type afterwards. }
procedure PageScriptTest_StylesOfInputs;
begin
  ExpectScript('rtl ltr rtl ltr rtl | 7px 7px 0px 7px 0px | ltr 0px',
    'const body = document.body || document.documentElement.appendChild(document.createElement("body"));'#10 +
    'const make = html => { const e = body.appendChild(document.createElement("div")); e.innerHTML = html;'#10 +
    '  return [...e.querySelectorAll("input")]; };'#10 +
    'const style = document.createElement("style");'#10 +
    'style.textContent = ".s { direction: inherit } .p { padding: 7px }"; document.head.append(style);'#10 +
    'const all = (list, name) => list.map(e => getComputedStyle(e)[name]).join(" ");'#10 +
    'const a = make("<p dir=rtl>" + ["text", "date", "text", "date", "url"].map('#10 +
    '  t => `<input class=s type=${t}>`).join("") + "</p>");'#10 +
    'const b = make(["text", "tel", "checkbox", "text", "radio"].map('#10 +
    '  t => `<input class=p type=${t}>`).join(""));'#10 +
    'let said = all(a, "direction") + " | " + all(b, "paddingLeft");'#10 +
    'a[0].type = "date"; b[0].type = "checkbox";'#10 +
    'said += " | " + getComputedStyle(a[0]).direction + " " + getComputedStyle(b[0]).paddingLeft;'#10 +
    'style.remove(); body.replaceChildren();'#10 +
    'return said;');
end;

{ After a change only those boxes are made anew that something has changed in. Here 150 changes, one after the other, are
  made at places that a generator of numbers chooses, always the same ones. Each time all that is shown must be where it
  is if the whole page is laid out again, and an additional style sheet makes sure of that. }
procedure PageScriptTest_KeptBoxes;
begin
  ExpectScript('150 changes',
    'const style = document.createElement("style"), other = document.createElement("style");'#10 +
    'style.textContent = `ol { counter-reset: mine } .c { counter-increment: mine } .c::before { content: '#10 +
    '  counter(mine) } .f { float: left; width: 60px } .i { display: inline-block; border: 1px solid }'#10 +
    '  .x { display: flex } .a { position: absolute; top: 5px; left: 9px } .r { position: relative }'#10 +
    '  .n { display: none } .k { display: contents } .t { display: table-cell } .g { display: grid }'#10 +
    '  .l::first-letter { font-size: 40px } .z::first-line { font-size: 25px } .s { display: inline }`;'#10 +
    'document.head.append(style);'#10 +
    'other.textContent = "nothing { color: red }";'#10 +
    'const body = document.body || document.documentElement.appendChild(document.createElement("body"));'#10 +
    'body.innerHTML = "<div><p>one <b>two</b> three</p><ol><li>a<li>b<li><ul><li>c</ul><li>d</ol></div>" +'#10 +
    '  "<div><q>said <q>so</q></q><table><tr><td>1<td>2<tr><td>3</table></div>" +'#10 +
    '  "<section><h2>h</h2><div><div>x</div> <span>y</span></div><div id=host><i slot=s>in</i><u>rest</u></div>" +'#10 +
    '  "<svg width=20 height=20><rect width=9 height=9 /></svg><input value=v><textarea>w</textarea></section>";'#10 +
    'const root = document.getElementById("host").attachShadow({ mode: "open" });'#10 +
    'root.innerHTML = "<div>before</div><div><slot name=s></slot></div><p><slot></slot></p>";'#10 +
    'const narrow = new CSSStyleSheet, wide = new CSSStyleSheet, more = [];'#10 +
    'narrow.replaceSync("p { width: 90px } ::slotted(*) { border-left: 5px solid }");'#10 +
    'wide.replaceSync("div { letter-spacing: 2px } :host { margin-top: 7px } div:first-child { padding: 2px }");'#10 +
    'let seed = 7;'#10 +
    'const next = most => { seed = (seed * 1103515245 + 12345) % 2147483648; return (seed >> 8) % most; };'#10 +
    'const all = () => [...body.querySelectorAll("*"),'#10 +
    '  ...[root, ...more].flatMap(r => [...r.querySelectorAll("*")])];'#10 +
    'const places = () => all().map(e => { const r = e.getBoundingClientRect();'#10 +
    '  return [e.localName, e.className, r.x, r.y, r.width, r.height].join(" "); });'#10 +
    'const classes = "c f i x a r n k t g l z s".split(" ");'#10 +
    'const tags = "div span li p ol b q table td".split(" ");'#10 +
    'places();'#10 +
    'for (let i = 0; i < 150; i++) {'#10 +
    '  const list = all(), e = list[next(list.length)], what = next(12);'#10 +
    '  if (what < 3) e.classList.toggle(classes[next(classes.length)]);'#10 +
    '  else if (what == 3) e.append(["word ", "a much longer text ", " "][next(3)]);'#10 +
    '  else if (what == 4) { const c = document.createElement(tags[next(tags.length)]); c.textContent = "new" + i;'#10 +
    '    e.insertBefore(c, e.childNodes[next(e.childNodes.length + 1)] || null); }'#10 +
    '  else if (what == 5) { if (e.parentNode != body && e.localName != "slot" && !e.shadowRoot) e.remove(); }'#10 +
    '  else if (what == 6) { if (e.firstChild && e.firstChild.data) e.firstChild.data = "text " + i; }'#10 +
    '  else if (what == 7) e.style.width = next(3) ? 20 + next(200) + "px" : "";'#10 +
    { not possible if e has the other one in it, and that may be so through a shadow tree }
    '  else if (what == 8) try { list[next(list.length)].append(e); } catch { }'#10 +
    '  else if (what == 9) e.slot = ["s", "", "other"][next(3)];'#10 +
    '  else {'#10 +
    '    const all = [root, ...more], to = all[next(all.length)];'#10 +
    '    if (what == 10) to.adoptedStyleSheets = [[], [narrow], [wide, narrow]][next(3)];'#10 +
    '    else if (next(4) == 0) to.adoptedStyleSheets.push(wide);'#10 +
    '    else try {'#10 +
    '      const inner = e.attachShadow({ mode: "open" });'#10 +
    '      inner.innerHTML = "<style>:host { padding-left: 3px } div { height: " + next(30) + "px }</style>" +'#10 +
    '        "<div>in</div><slot></slot><p><slot name=s>none</slot></p>";'#10 +
    '      more.push(inner);'#10 +
    '    } catch {'#10 +
    '      const old = to.querySelector("style");'#10 +
    '      if (old) old.textContent = "slot { font-size: " + (9 + next(30)) +'#10 +
    '        "px } ::slotted(b) { padding: 4px }";'#10 +
    '    }'#10 +
    '  }'#10 +
    '  const now = places();'#10 +
    '  document.head.append(other);'#10 +
    '  const whole = places();'#10 +
    '  other.remove();'#10 +
    '  for (let j = 0; j < now.length; j++)'#10 +
    '    if (now[j] != whole[j])'#10 +
    '      return `change ${i} of kind ${what} at ${e.localName}: ${now[j]} not ${whole[j]}`;'#10 +
    '  places();'#10 +
    '}'#10 +
    'return "150 changes";');
end;

{ Scripts of the type module run in their order, after the page has been read. }
procedure PageScriptTest_ModuleScripts;
begin
  ExpectScript('late 42 41',
    'window.said = [];'#10 +
    'document.write("<script type=module>import { outer } from ''/outer.js''; said.push(outer)<\/script>" +'#10 +
    '  "<script type=module>import { inner } from ''/inner.js''; said.push(inner)<\/script>" +'#10 +
    '  "<script>said.push(''late'')<\/script>");'#10 +
    'await new Promise(done => addEventListener("load", done));'#10 +
    'return said.join(" ");', True);
end;

{ --- what scripts hand over --- }

{ The number 0 is a value like any other, also where nothing could be handed over. }
procedure PageScriptTest_Zero;
begin
  ExpectScript('0px 0 0 0 0',
    'const e = document.createElement("p"), said = [];'#10 +
    'e.style.margin = 0; e.dataset.x = 0;'#10 +
    'try { AbortSignal.abort(0).throwIfAborted(); } catch (error) { said.push(error); }'#10 +
    'const n = document.createNodeIterator(e, NodeFilter.SHOW_ALL, () => { throw 0; });'#10 +
    'try { n.nextNode(); } catch (error) { said.push(error); }'#10 +
    'const o = document.createElement("select"); o.length = 1;'#10 +
    'return [e.style.marginTop, e.dataset.x, ...said, o.selectedIndex].join(" ");');
end;

{ :focus and :focus-visible fit as soon as a script has moved the focus, and the ring is there. }
procedure PageScriptTest_FocusStyle;
begin
  ExpectScript('none auto none',
    'await new Promise(done => addEventListener("load", done));'#10 +
    'const e = document.createElement("input"), said = [];'#10 +
    'document.body.append(e);'#10 +
    'const look = () => said.push(getComputedStyle(e).outlineStyle);'#10 +
    'look(); e.focus(); look(); e.blur(); look();'#10 +
    'return said.join(" ");');
end;

{ --- writing into the page --- }

{ Writes Html, does Commands one after the other, and compares what is in the editable element then. A | is the caret,
  before and after; two of them stand around what is marked. }
procedure ExpectEdited(const Expected, Html, Commands: RawByteString; const Style: RawByteString = '');
begin
  ExpectScript(Expected,
    'await new Promise(done => addEventListener("load", done));'#10 +
    'const e = document.createElement("div"); e.contentEditable = true; document.body.append(e);'#10 +
    'e.setAttribute("style", "' + Style + '");'#10 +
    'e.innerHTML = "' + Html + '"; e.focus();'#10 +
    'const s = getSelection(), w = document.createTreeWalker(e, NodeFilter.SHOW_TEXT);'#10 +
    'let first = null;'#10 +
    'for (let n; n = w.nextNode();) for (let i; (i = n.data.indexOf("|")) >= 0;) {'#10 +
    '  n.deleteData(i, 1);'#10 +
    '  if (!first) first = [n, i]; s.setBaseAndExtent(first[0], first[1], n, i);'#10 +
    '}'#10 +
    'for (const c of "' + Commands + '".split(" ")) {'#10 +
    '  const [name, text] = c.split(":");'#10 +
    '  if (name == "go") s.modify("move", text, "character");'#10 +
    '  else document.execCommand(name, false, (text ?? "").replaceAll("_", " "));'#10 +
    '}'#10 +
    'if (s.focusNode) s.getRangeAt(0).insertNode(document.createTextNode("|"));'#10 +
    'return e.innerHTML;');
end;

{ What Chromium makes of the same. }
procedure PageScriptTest_InsertText;
begin
  ExpectEdited('abXc|d', 'ab|cd', 'insertText:X go:forward');
  ExpectEdited('aX|d', 'a|bc|d', 'insertText:X');
  ExpectEdited('hello|', '', 'insertText:hello');
  { spaces at the end are seen, and become ordinary ones when a letter follows }
  ExpectEdited('ab&nbsp;|', 'ab|', 'insertText:_');
  ExpectEdited('ab c|', 'ab|', 'insertText:_ insertText:c');
  ExpectEdited('ab &nbsp;|', 'ab|', 'insertText:_ insertText:_');
  ExpectEdited('ab  |', 'ab|', 'insertText:_ insertText:_', 'white-space: pre-wrap');
  { the br that held an empty line open goes }
  ExpectEdited('<div>a</div><div>x|</div>', '<div>a|</div>', 'insertParagraph insertText:x');
end;

procedure PageScriptTest_InsertParagraph;
begin
  ExpectEdited('ab<div>|cd</div>', 'ab|cd', 'insertParagraph');
  ExpectEdited('<p>ab</p><p><b>|cd</b></p>', '<p>ab|<b>cd</b></p>', 'insertParagraph');
  ExpectEdited('<p>a<b>b</b></p><p><b>|c</b>d</p>', '<p>a<b>b|c</b>d</p>', 'insertParagraph');
  ExpectEdited('<h1>ab</h1><div>x|</div>', '<h1>ab|</h1>', 'insertParagraph insertText:x');
  ExpectEdited('<ul><li>a</li><li>b|</li></ul>', '<ul><li>a|</li></ul>', 'insertParagraph insertText:b');
  { twice Enter ends a list }
  ExpectEdited('<ul><li>a</li></ul><div>b|</div>', '<ul><li>a|</li></ul>',
    'insertParagraph insertParagraph insertText:b');
  ExpectEdited('ab<br>|cd', 'ab|cd', 'insertLineBreak');
  ExpectEdited('ab<br>x|', 'ab|', 'insertLineBreak insertText:x');
  ExpectEdited('ab'#10'|cd', 'ab|cd', 'insertParagraph', 'white-space: pre');
end;

procedure PageScriptTest_Delete;
begin
  ExpectEdited('a|c', 'ab|c', 'delete');
  ExpectEdited('a|c', 'a|bc', 'forwardDelete');
  { two paragraphs become one }
  ExpectEdited('<p>ab|cd</p>', '<p>ab</p><p>|cd</p>', 'delete');
  ExpectEdited('<p>ab|cd</p>', '<p>ab|</p><p>cd</p>', 'forwardDelete');
  ExpectEdited('<p>a|<b>d</b>e</p>', '<p>a|b</p><p>c|<b>d</b>e</p>', 'delete');
  ExpectEdited('ab|cd', 'ab<div>|cd</div>', 'delete');
  ExpectEdited('ab|cd', 'ab<br>|cd', 'delete');
  ExpectEdited('<p>|<br></p>', '<p>a|</p>', 'delete');
  ExpectEdited('<p>|cd</p>', '<p>a|</p><p>cd</p>', 'delete forwardDelete');
  { at the very beginning nothing is before it }
  ExpectEdited('|ab', '|ab', 'delete');
end;

{ Each of the examples above has to come back as it was. }
procedure PageScriptTest_Undo;
begin
  { letters in a row are one step }
  ExpectEdited('a|b', 'a|b', 'insertText:x insertText:y undo');
  ExpectEdited('axy|b', 'a|b', 'insertText:x insertText:y undo redo');
  ExpectEdited('ax|b', 'a|b', 'insertText:x insertParagraph insertText:y undo undo');
  ExpectEdited('<p>ab|cd</p>', '<p>ab|cd</p>', 'insertParagraph undo');
  ExpectEdited('<p>ab</p><p>|cd</p>', '<p>ab|cd</p>', 'insertParagraph undo redo');
  ExpectEdited('<p>ab</p><p>|cd</p>', '<p>ab</p><p>|cd</p>', 'delete undo');
  ExpectEdited('<p>ab|cd</p>', '<p>ab</p><p>|cd</p>', 'delete undo redo');
  ExpectEdited('<p>a|b</p><p>c<b>d</b>e</p>', '<p>a|b</p><p>c<b>d</b>e</p>', 'insertLineBreak undo');
  ExpectEdited('<ul><li>a|</li></ul>', '<ul><li>a|</li></ul>', 'insertParagraph insertParagraph undo undo');
  { nothing to undo, and nothing to do again after something new }
  ExpectEdited('a|', 'a|', 'undo redo');
  ExpectEdited('az|', 'a|', 'insertText:x undo insertText:z redo');
  { fields }
  ExpectScript('hello world,5,11 | hello,5 | true,historyUndo | gone |  | gone',
    'await new Promise(done => addEventListener("load", done));'#10 +
    'document.body.innerHTML = "<input id=i value=''hello world''>";'#10 +
    'const i = document.getElementById("i"), said = [], types = [];'#10 +
    'i.focus(); i.setSelectionRange(5, 11);'#10 +
    'document.execCommand("delete");'#10 +
    'i.oninput = e => types.push(e.isTrusted, e.inputType);'#10 +
    'document.execCommand("undo");'#10 +
    'said.push([i.value, i.selectionStart, i.selectionEnd]);'#10 +
    'document.execCommand("redo");'#10 +
    'said.push([i.value, i.selectionStart], types.slice(0, 2));'#10 +
    { what a script writes is not undone, and ends what was before }
    'i.value = "gone"; document.execCommand("undo"); said.push(i.value);'#10 +
    'i.value = ""; for (const c of "gone") document.execCommand("insertText", false, c);'#10 +
    'document.execCommand("undo"); said.push(i.value);'#10 +
    'document.execCommand("redo"); said.push(i.value);'#10 +
    'return said.join(" | ");');
end;

{ The arrows stop once in each empty line, and once at each end of a paragraph. }
procedure PageScriptTest_MoveCaret;
begin
  ExpectEdited('<p>ab</p><p>|cd</p>', '<p>ab|</p><p>cd</p>', 'go:forward');
  ExpectEdited('<p>ab|</p><p>cd</p>', '<p>ab</p><p>|cd</p>', 'go:backward');
  ExpectEdited('<p>ab</p><p>|<br></p><p>cd</p>', '<p>ab|</p><p><br></p><p>cd</p>', 'go:forward');
  ExpectEdited('<p>ab</p><p><br></p><p>|cd</p>', '<p>ab|</p><p><br></p><p>cd</p>', 'go:forward go:forward');
  ExpectEdited('<p>a|b</p><p><br></p><p>cd</p>', '<p>ab</p><p><br></p><p>|cd</p>',
    'go:backward go:backward go:backward');
  ExpectEdited('ab<br>|cd', 'ab|<br>cd', 'go:forward');
  ExpectEdited('ab|<br>cd', 'ab<br>|cd', 'go:backward');
  ExpectEdited('ab<br>|<br>cd', 'ab|<br><br>cd', 'go:forward');
  ExpectEdited('ab<b>c|d</b>', 'ab|<b>cd</b>', 'go:forward');
end;

{ --- frames --- }

{ A frame is shown as its script has made it, and as other scripts have. }
procedure PageScriptTest_Frame;
const
  kScript =
    'await new Promise(done => addEventListener("load", done));'#10 +
    'document.body.style.margin = 0;'#10 +
    'const f = document.createElement("iframe"); f.src = "/frame"; f.style.border = 0;'#10 +
    'document.body.append(f);'#10 +
    'await new Promise(done => f.onload = done);'#10;
begin
  ExpectScript('lime', kScript + 'return f.contentDocument.body.style.background;');
  EXPECT_EQ($FF00FF00, Corner);
  ExpectScript('done', kScript + 'f.contentDocument.body.style.background = "white"; return "done";', True);
  EXPECT_EQ($FFFFFFFF, Corner);
end;

{ --- the clock of a page --- }

procedure PageScriptTest_Performance;
begin
  ExpectScript('a,m,b 5 7 {"x":1} 1 SyntaxError',
    'performance.mark("a", { startTime: 2 }); performance.mark("b", { startTime: 9, detail: { x: 1 } });'#10 +
    'const m = performance.measure("m", { start: 4, duration: 5 }), n = performance.measure("n", "a", "b");'#10 +
    'performance.clearMeasures("n");'#10 +
    'const names = performance.getEntries().filter(e => e.entryType != "navigation").map(e => e.name);'#10 +
    'let error = "none"; try { performance.measure("x", "no such mark"); } catch (e) { error = e.name; }'#10 +
    'return [names, m.duration, n.duration, JSON.stringify(performance.getEntriesByName("b")[0].detail),'#10 +
    '  performance.getEntriesByType("measure").length, error].join(" ");');
  ExpectScript('mark,measure,navigation 1 navigate true',
    'await new Promise(done => addEventListener("load", () => setTimeout(done)));'#10 +
    'const n = performance.getEntriesByType("navigation"), t = n[0];'#10 +
    'return [PerformanceObserver.supportedEntryTypes, n.length, t.type, t.responseEnd <= t.domInteractive &&'#10 +
    '  t.domInteractive <= t.domContentLoadedEventStart && t.domContentLoadedEventEnd <= t.loadEventStart &&'#10 +
    '  t.loadEventStart <= t.loadEventEnd && t.duration == t.loadEventEnd].join(" ");');
  { What was there before counts only for those that say so. }
  ExpectScript('early late | late',
    'performance.mark("early");'#10 +
    'const all = [], some = [];'#10 +
    'new PerformanceObserver(l => all.push(...l.getEntries().map(e => e.name)))'#10 +
    '  .observe({ type: "mark", buffered: true });'#10 +
    'new PerformanceObserver(l => some.push(...l.getEntries().map(e => e.name)))'#10 +
    '  .observe({ entryTypes: ["mark"] });'#10 +
    'performance.mark("late");'#10 +
    'await new Promise(done => setTimeout(done, 5));'#10 +
    'return all.join(" ") + " | " + some.join(" ");');
end;

{ Animations as a page sees them: from style sheets, from scripts, and what comes after each other. }
procedure PageScriptTest_Animations;
const
  kBox: RawByteString = 'document.head.innerHTML += "<style>@keyframes grow { from { width: 10px } to { width: 110px } }' +
    '</style>"; const box = document.createElement("div"); await 0; document.documentElement.append(box);' +
    'const now = name => getComputedStyle(box)[name];'#10;
begin
  { held in the middle }
  ExpectScript('0.5 paused 1',
    kBox + 'const a = box.animate({ opacity: [0, 1] }, 1000); a.pause(); a.currentTime = 500;' +
    'return now("opacity") + " " + a.playState + " " + box.getAnimations().length;');
  { over: what it did is gone, unless it is to stay }
  ExpectScript('1 0.25 finished',
    kBox + 'const a = box.animate({ opacity: [0, 0.25] }, 1000); a.finish(); let text = now("opacity");' +
    'a.effect.updateTiming({ fill: "forwards" }); return text + " " + now("opacity") + " " + a.playState;');
  { on top of what is there already, one after the other }
  ExpectScript('matrix(1, 0, 0, 1, 30, 0)',
    kBox + 'box.style.transform = "translateX(10px)"; const a = box.animate({ transform: ["translateX(20px)", ' +
    '"translateX(20px)"] }, { duration: 1000, composite: "add" }); a.pause(); return now("transform");');
  { from a style sheet, and its events }
  ExpectScript('60px animationstart animationend',
    kBox + 'let text = ""; const all = new Promise(done => { for (const kind of ["animationstart", "animationend"]) ' +
    'box.addEventListener(kind, e => { text += " " + e.type; if (kind == "animationend") done(); }); });' +
    'box.style.animation = "grow 1s linear"; const a = box.getAnimations()[0]; a.currentTime = 500;' +
    'text = now("width"); a.currentTime = 990; await all; return text;');
  { a transition begins where the element was }
  ExpectScript('10px 60px 110px',
    kBox + 'box.style.cssText = "width: 10px; transition: width 1s linear"; now("width"); box.style.width = "110px";' +
    'const a = box.getAnimations()[0]; a.pause(); a.currentTime = 0; let text = now("width"); a.currentTime = 500;' +
    'text += " " + now("width"); a.finish(); return text + " " + now("width");');
  { 0.001 is not a number that a Single has, so the end must be reached with all digits }
  ExpectScript('1',
    kBox + 'const a = box.animate({ opacity: [0, 0.5] }, 1); a.finish(); return now("opacity");');
  { a type for a property of the page''s own }
  ExpectScript('rgb(128, 0, 0)',
    kBox + 'CSS.registerProperty({ name: "--a", syntax: "<color>", inherits: false, initialValue: "black" });' +
    'const a = box.animate({ "--a": ["black", "red"] }, 1000); a.pause(); a.currentTime = 500;' +
    'return getComputedStyle(box).getPropertyValue("--a");');
end;

{ What getComputedStyle says of ::before and ::after comes from their boxes, as with elements. }
procedure PageScriptTest_PseudoElements;
const
  kBox: RawByteString = 'document.head.innerHTML += "<style>#a { width: 200px } #a::before { content: \"x\"; ' +
    'display: block; width: 50%; transform: translate(10px, 50%); height: 20px } ' +
    '#a > p::after { content: \"y\"; display: block; width: 7px }</style>";' +
    'const a = document.createElement("div"); a.id = "a"; a.innerHTML = "<p>z</p>"; ' +
    'document.documentElement.append(a); const of = (e, pseudo) => getComputedStyle(e, pseudo);'#10;
begin
  ExpectScript('matrix(1, 0, 0, 1, 10, 10) 100px',
    kBox + 'return of(a, "::before").transform + " " + of(a, "::before").width;');
  { the ::after of the paragraph is not that of the element around it, which has none }
  ExpectScript('7px auto none',
    kBox + 'return of(a.firstChild, "::after").width + " " + of(a, "::after").width + " " + ' +
    'of(a, "::after").transform;');
  { without a box the length is as it was written }
  ExpectScript('50% none',
    kBox + 'a.style.display = "none"; return of(a, "::before").width + " " + of(a, "::before").transform;');
end;

{ In a tab that nobody sees requestAnimationFrame waits. }
procedure PageScriptTest_HiddenTab;
var
  Frame: TFrame;
  I: LongInt;

  function Title: string;
  begin
    Result := string(UTF8Encode(Frame.Window.Document.DocumentElement.GetAttribute(TQualifiedName(kTitleAttr)).Text));
  end;

begin
  PrepareCore;
  Frame := NewPage;
  Frame.Window.Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.SetHidden(True);
  Frame.Window.Parser.Append('<!DOCTYPE html><html title=""><script>const root = document.documentElement;' +
    'document.addEventListener("visibilitychange", () => root.title += document.visibilityState + " ");' +
    'requestAnimationFrame(() => root.title += "frame");</script>');
  Frame.Window.Parser.Finish;
  for I := 1 to 50 do
    if not RunTask then Break;
  EXPECT_EQ('', Title);
  Frame.SetHidden(False);
  for I := 1 to 50 do
    if not RunTask then Break;
  EXPECT_EQ('visible frame', Title);
end;

{ A text that was compiled already is used again, but each run has functions, objects and variables of its own, and a
  text with a mistake makes the same mistake again. }
procedure PageScriptTest_SameScriptTwice;
const
  kText = 'var runs = window.runs || []; runs.push({}); (() => { let n = 0; window.count = () => ++n; })(); count(); ' +
    'document.documentElement.title += runs.length + ":" + count() + ":" + (runs[0] === runs[1]) + ":" + ' +
    '(window.before === count) + " "; window.before = count;';
  kWrong = 'document.documentElement.title += "never"; let let = 1;';
var
  Frame: TFrame;
  I: LongInt;
begin
  PrepareCore;
  for I := 1 to 3 do
  begin
    Frame := NewPage;
    Frame.Window.Document.ReplaceAll(nil);
    OpenDocument(Frame.Window);
    Frame.Window.Parser.Append('<!DOCTYPE html><html title=""><script>onerror = m => ' +
      'document.documentElement.title += "wrong ";</script><script>' + kText + '</script><script>' + kText +
      '</script><script>' + kWrong + '</script><script>' + kWrong + '</script>');
    Frame.Window.Parser.Finish;
    EXPECT_EQ('1:2:false:false 2:2:false:false wrong wrong ', string(UTF8Encode(
      Frame.Window.Document.DocumentElement.GetAttribute(TQualifiedName(kTitleAttr)).Text)));
    { the second page finds them compiled, the third does not }
    if I = 2 then
      ClearCompilationCache;
  end;
end;

{ The tiles of a page are drawn side by side by several cores. It must look the same to the last bit as with only one,
  also when all letters and all pictures in other sizes still have to be made. }
procedure PageTilesTest_AnyNumberOfCores;
const
  kStyle = '<!DOCTYPE html><style>body { background: linear-gradient(30deg, white, silver, #fe8) } ' +
    'div { float: left; width: 240px; height: 230px; margin: 5px; overflow: hidden } ' +
    'div:nth-child(3n) { filter: blur(2px) } div:nth-child(4n) { opacity: .7 } ' +
    'div:nth-child(5n) { text-shadow: 2px 2px 3px red; border-radius: 30px; background: rgba(0, 0, 255, .3) } ' +
    'svg { width: 100px }</style>';
var
  Frame: TFrame;
  Before: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
  I, J, Wrong, Usual: LongInt;
  Alone, Together: TSkBitmap;

  { from the beginning, with nothing kept }
  procedure Draw(Cores: LongInt; out Bitmap: TSkBitmap);
  var
    Layout: TPageLayout;
    Artifact: TPaintArtifact;
  begin
    UseCores(Cores);
    SkPurgeStrikes;
    Layout := LaidOut(Frame.Window.Document);
    Artifact := TPaintArtifact.Create;
    PaintPage(Layout.View, Layout.Result_.Box, Layout.Engine.Images, Artifact, True);
    Bitmap.Allocate(Layout.Size.Width, Layout.Size.Height);
    DrawArtifact(Artifact, Bitmap.Pixmap);
    Artifact.Free;
  end;

begin
  PrepareCore;
  Page := kStyle;
  for I := 1 to 24 do
    Page := Page + '<div style="font-size: ' + IntToStr(8 + I mod 17) + 'px">Letters ' + IntToStr(I) +
      ' of many sizes, quickly drawn by <b>any</b> number of <i>cores</i>, 0123456789 ' +
      '<svg viewBox="0 0 10 10"><path d="M1 1Q9 1 5 9T1 1" stroke="red" fill="none"/></svg></div>';
  Before := OnFetch;
  OnFetch := Serve;
  Frame := NewPage;
  Frame.Navigate(TGURL.Create(SV(RawByteString('http://blaise.test/page'))));
  while RunTask do
    ;
  Usual := CoresToUse;
  Draw(1, Alone);
  for I := 1 to 10 do
  begin
    Draw(2 + I mod 4, Together);
    Wrong := 0;
    for J := 0 to Alone.Pixmap.Width * Alone.Pixmap.Height - 1 do
      if PLongWord(Alone.Pixmap.Pixels)[J] <> PLongWord(Together.Pixmap.Pixels)[J] then Inc(Wrong);
    EXPECT_EQ(0, Wrong);
  end;
  UseCores(Usual);
  OnFetch := Before;
end;

procedure RegisterTests;
begin
  TEST('PageTilesTest', 'AnyNumberOfCores', PageTilesTest_AnyNumberOfCores);
  TEST('PageScriptTest', 'SameScriptTwice', PageScriptTest_SameScriptTwice);
  TEST('PageScriptTest', 'AnswerNobodyWants', PageScriptTest_AnswerNobodyWants);
  TEST('PageScriptTest', 'Import', PageScriptTest_Import);
  TEST('PageScriptTest', 'HistoryState', PageScriptTest_HistoryState);
  TEST('PageScriptTest', 'KeptPages', PageScriptTest_KeptPages);
  TEST('PageScriptTest', 'OldPageGoes', PageScriptTest_OldPageGoes);
  TEST('PageScriptTest', 'ShortOfMemory', PageScriptTest_ShortOfMemory);
  TEST('PageScriptTest', 'TooLongForMemory', PageScriptTest_TooLongForMemory);
  TEST('PageScriptTest', 'ReadInPortions', PageScriptTest_ReadInPortions);
  TEST('PageScriptTest', 'SelectionColors', PageScriptTest_SelectionColors);
  TEST('PageScriptTest', 'StylesAfterChanges', PageScriptTest_StylesAfterChanges);
  TEST('PageScriptTest', 'LayoutInLoop', PageScriptTest_LayoutInLoop);
  TEST('PageScriptTest', 'StylesOfInputs', PageScriptTest_StylesOfInputs);
  TEST('PageScriptTest', 'KeptBoxes', PageScriptTest_KeptBoxes);
  TEST('PageScriptTest', 'ModuleScripts', PageScriptTest_ModuleScripts);
  TEST('PageScriptTest', 'Zero', PageScriptTest_Zero);
  TEST('PageScriptTest', 'FocusStyle', PageScriptTest_FocusStyle);
  TEST('PageScriptTest', 'InsertText', PageScriptTest_InsertText);
  TEST('PageScriptTest', 'InsertParagraph', PageScriptTest_InsertParagraph);
  TEST('PageScriptTest', 'Delete', PageScriptTest_Delete);
  TEST('PageScriptTest', 'Undo', PageScriptTest_Undo);
  TEST('PageScriptTest', 'MoveCaret', PageScriptTest_MoveCaret);
  TEST('PageScriptTest', 'Frame', PageScriptTest_Frame);
  TEST('PageScriptTest', 'Performance', PageScriptTest_Performance);
  TEST('PageScriptTest', 'ReadableStream', PageScriptTest_ReadableStream);
  TEST('PageScriptTest', 'ByteStream', PageScriptTest_ByteStream);
  TEST('PageScriptTest', 'TeeAndPipe', PageScriptTest_TeeAndPipe);
  TEST('PageScriptTest', 'TextStreams', PageScriptTest_TextStreams);
  TEST('PageScriptTest', 'Compression', PageScriptTest_Compression);
  TEST('PageScriptTest', 'BodyStreams', PageScriptTest_BodyStreams);
  TEST('PageScriptTest', 'Upload', PageScriptTest_Upload);
  TEST('PageScriptTest', 'FormData', PageScriptTest_FormData);
  TEST('PageScriptTest', 'Animations', PageScriptTest_Animations);
  TEST('PageScriptTest', 'PseudoElements', PageScriptTest_PseudoElements);
  TEST('PageScriptTest', 'HiddenTab', PageScriptTest_HiddenTab);
end;

end.
