{ page_scripts_unittest - scripts in pages that use what blink gives them, and what they have to get. Each test is a
  page from a server that is not there, whose script sends back a text.
  The web platform tests go much further, but they are large and run on Linux only. These here show that the same works
  on every system.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit page_scripts_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.core_initializer, blink.event_loop, blink.fetcher, blink.local_frame, base.strings.string_view,
  url.gurl;

var
  IsInitialized: Boolean;
  Page, Answered: RawByteString;
  HasAnswered: Boolean;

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
  else
    Answer.Status := 404;
  Result := True;
end;

{ Script is the body of an async function, which gives a text. }
procedure ExpectScript(const Expected, Script: RawByteString);
var
  Frame: TFrame;
  Before: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
begin
  if not IsInitialized then
    InitializeCore;
  IsInitialized := True;
  Page := '<!DOCTYPE html><script>'#10 +
    'async function run() {'#10 + Script + #10'}'#10 +
    'run().catch(e => "threw " + e).then(text => fetch("/answer", { method: "POST", body: String(text) }));'#10 +
    '</script>';
  HasAnswered := False;
  Answered := '';
  Before := OnFetch;
  OnFetch := Serve;
  Frame := NewPage;
  Frame.Navigate(TGURL.Create(SV('http://blaise.test/page')));
  { Without anything left to do no answer will come any more. }
  while not HasAnswered and RunTask do
    ;
  OnFetch := Before;
  EXPECT_TRUE(HasAnswered, 'the script comes to its end');
  EXPECT_EQ(Expected, Answered);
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

procedure RegisterTests;
begin
  TEST('PageScriptTest', 'ReadableStream', PageScriptTest_ReadableStream);
  TEST('PageScriptTest', 'ByteStream', PageScriptTest_ByteStream);
  TEST('PageScriptTest', 'TeeAndPipe', PageScriptTest_TeeAndPipe);
  TEST('PageScriptTest', 'TextStreams', PageScriptTest_TextStreams);
  TEST('PageScriptTest', 'Compression', PageScriptTest_Compression);
  TEST('PageScriptTest', 'BodyStreams', PageScriptTest_BodyStreams);
  TEST('PageScriptTest', 'Upload', PageScriptTest_Upload);
  TEST('PageScriptTest', 'FormData', PageScriptTest_FormData);
end;

end.
