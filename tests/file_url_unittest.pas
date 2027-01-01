{ Files and folders of this computer as pages: the kinds of files, their names and addresses, the page about a folder, and
  above all what a page may not see. FilePathToFileURL and back is from Chromium's net/base/filename_util_unittest.cc,
  Kinds from net/base/mime_util_unittest.cc, Copyright 2012 The Chromium Authors, under its BSD licence, see LICENSE.
  Pascal version copyright (c) 2026 Andrew Christison. }
unit file_url_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;
{ those that need the whole of the browser }
procedure RegisterPageTests;

implementation

uses
  SysUtils, base.strings.string_view, url.gurl, blaise.platform, net.net_errors, net.mime_util, net.filename_util,
  net.directory_listing, content.file_url_loader_factory, components.autocomplete_input, components.localized_error,
  blink.core_initializer, blink.local_frame, page_scripts_unittest, blaise.testing;

procedure Kinds;
begin
  EXPECT_EQ('image/png', GetMimeTypeFromFile('/a/b.png'));
  EXPECT_EQ('text/html', GetMimeTypeFromFile('C:\x.y\page.HTM'));
  EXPECT_EQ('text/css', GetMimeTypeFromFile('a.b.css'));
  { the first of two that have the same end }
  EXPECT_EQ('video/webm', GetMimeTypeFromExtension('webm'));
  EXPECT_EQ('image/x-icon', GetMimeTypeFromExtension('ico'));
  { of the second table }
  EXPECT_EQ('application/pdf', GetMimeTypeFromExtension('pdf'));
  EXPECT_EQ('', GetMimeTypeFromFile('/folder.png/file'));
  EXPECT_EQ('', GetMimeTypeFromFile('/README'));
  EXPECT_EQ('', GetMimeTypeFromFile('/end.'));
  EXPECT_EQ('', GetMimeTypeFromExtension('xht,xhtm'));
  EXPECT_EQ('', GetMimeTypeFromExtension('nonsense'));
end;

procedure Names;

  procedure Expect(const Path, Address: RawByteString);
  var
    Back: RawByteString;
  begin
    EXPECT_EQ(Address, FilePathToFileURL(Path).Spec, string(Path));
    EXPECT_TRUE(FileURLToFilePath(FilePathToFileURL(Path), Back), string(Path));
    EXPECT_EQ(Path, Back);
  end;

  procedure ExpectNone(const Address: RawByteString);
  var
    Path: RawByteString;
  begin
    EXPECT_FALSE(FileURLToFilePath(TGURL.Create(SV(Address)), Path), string(Address));
    EXPECT_EQ('', Path);
  end;

var
  Path: RawByteString;
begin
  Expect('/foo/bar.txt', 'file:///foo/bar.txt');
  Expect('/foo/BAR.txt', 'file:///foo/BAR.txt');
  Expect('/C:/foo/bar.txt', 'file:///C:/foo/bar.txt');
  { what would have a meaning }
  Expect('/foo/some file %;#?.txt', 'file:///foo/some%20file%20%25%3B%23%3F.txt');
  Expect('/foo/a%2Fb', 'file:///foo/a%252Fb');
  Expect('/f'#$C3#$BC'r', 'file:///f%C3%BCr');
  { two slashes count as one, and what is behind the name does not belong to it }
  EXPECT_TRUE(FileURLToFilePath(TGURL.Create(SV('file:///a//b.txt?x#y')), Path));
  EXPECT_EQ('/a/b.txt', Path);
  EXPECT_TRUE(FileURLToFilePath(TGURL.Create(SV('file://localhost/a')), Path));
  EXPECT_EQ('/a', Path);
  { characters that no name has, another server, and what is no file }
  ExpectNone('file:///a%2Fb');
  ExpectNone('file:///a%00b');
  ExpectNone('file://server/share/a');
  ExpectNone('https://foo.com/a');
end;

procedure Listing;
var
  Names: TPlatformNames;
  Page: RawByteString;
begin
  EXPECT_EQ('0 B', GetSizeString(0));
  EXPECT_EQ('1023 B', GetSizeString(1023));
  EXPECT_EQ('1.0 kB', GetSizeString(1024));
  EXPECT_EQ('1.5 MB', GetSizeString(3 * 512 * 1024));
  EXPECT_EQ('512 kB', GetSizeString(512 * 1024));
  Names := nil;
  SetLength(Names, 3);
  Names[0].Name := 'b <&#.txt';
  Names[0].Size := 2048;
  Names[1].Name := 'A.txt';
  Names[2].Name := 'c:';
  Names[2].IsFolder := True;
  Page := GetDirectoryListing('/x/', Names);
  EXPECT_TRUE(Pos('<title>Index of /x/</title>', Page) > 0);
  EXPECT_TRUE(Pos('<a href="./b%20%3C%26%23.txt">b &lt;&amp;#.txt</a>', Page) > 0);
  EXPECT_TRUE(Pos('2.0 kB', Page) > 0);
  { the folder first, and capitals make no difference }
  EXPECT_TRUE(Pos('<a href="./c%3A/">c:/</a>', Page) > 0);
  EXPECT_TRUE(Pos('./c%3A/', Page) < Pos('./A.txt', Page));
  EXPECT_TRUE(Pos('./A.txt', Page) < Pos('./b%20', Page));
  EXPECT_TRUE(Pos('href=".."', Page) > 0);
  { nothing is around the root, and all drives are around a drive }
  EXPECT_EQ(0, Pos('parent', GetDirectoryListing('/', Names)));
  EXPECT_TRUE(Pos('href="file:///"', GetDirectoryListing('/C:/', Names)) > 0);
end;

{ what somebody writes into the line with the address }
procedure Addresses;
begin
  EXPECT_EQ('file:///a/b.html', AddressFor('file:///a/b.html'));
  EXPECT_EQ('file:///a/b%20c%23.html', AddressFor('/a/b c#.html'));
  if PlatformHome <> '' then
    EXPECT_EQ(FilePathToFileURL(PlatformHome + '/x').Spec, AddressFor('~/x'));
  {$ifdef WINDOWS}
  EXPECT_EQ('file:///C:/Users/x', AddressFor('C:\Users\x'));
  {$endif}
end;

const
  kFolder = '/tmp/blaise-test-pages';

function AddressOf(const Name: RawByteString): TGURL;
begin
  Result := FilePathToFileURL(kFolder + '/' + Name);
end;

procedure Loading;

  procedure Expect(const Name, Text, Kind: RawByteString);
  var
    Loaded: TLoadedFile;
  begin
    EXPECT_TRUE(PlatformWriteFile(kFolder + '/' + Name, Text));
    EXPECT_EQ(OK, LoadFile(AddressOf(Name), Loaded));
    EXPECT_EQ(Kind, Loaded.ContentType, string(Name));
    EXPECT_EQ(Text, Loaded.Bytes);
    EXPECT_TRUE(PlatformDeleteFile(kFolder + '/' + Name));
  end;

var
  Loaded: TLoadedFile;
begin
  EXPECT_TRUE(PlatformMakeFolder(kFolder));
  Expect('a.png', 'x', 'image/png');
  Expect('a.html', '<p>f'#$C3#$BC'r', 'text/html;charset=utf-8');
  Expect('b.html', '<p>f'#$FC'r', 'text/html');
  Expect('c.html', '<meta charset=latin1><p>', 'text/html');
  Expect('a.css', 'b{}', 'text/css');
  { the end of the name says nothing }
  Expect('README', 'text'#10, 'text/plain;charset=utf-8');
  Expect('data', 'a'#0'b', 'application/octet-stream');
  Expect('empty', '', 'text/plain;charset=utf-8');
  EXPECT_EQ(ERR_FILE_NOT_FOUND, LoadFile(AddressOf('none'), Loaded));
  EXPECT_EQ(ERR_FILE_NOT_FOUND, LoadFile(AddressOf('none/'), Loaded));
  { a folder that is empty, asked for without the / at its end }
  EXPECT_TRUE(PlatformMakeFolder(kFolder + '/nothing'));
  EXPECT_EQ(OK, LoadFile(AddressOf('nothing'), Loaded));
  EXPECT_EQ('file:///tmp/blaise-test-pages/nothing/', Loaded.Url.Spec);
  EXPECT_TRUE(Pos('Index of /tmp/blaise-test-pages/nothing/', Loaded.Bytes) > 0);
  EXPECT_EQ(OK, LoadFile(TGURL.Create(SV('file:///')), Loaded));
  EXPECT_TRUE(Pos('Index of /<', Loaded.Bytes) > 0);
  { the page that says so names the file }
  EXPECT_TRUE(Pos('<b>' + kFolder + '/none</b>', ErrorPageFor(AddressOf('none'), ERR_FILE_NOT_FOUND)) > 0);
end;

{ A page that is a file gets what it needs to be shown, but its script can read no other file. }
procedure PageOfFiles;
var
  Frame: TFrame;
begin
  PrepareCore;
  EXPECT_TRUE(PlatformMakeFolder(kFolder));
  PlatformWriteFile(kFolder + '/other.html', '<p id=x>secret');
  PlatformWriteFile(kFolder + '/style.css', 'body { width: 321px }');
  PlatformWriteFile(kFolder + '/picture.svg',
    '<svg xmlns="http://www.w3.org/2000/svg" width="7" height="8"><path d="M0 0h7v8z"/></svg>');
  PlatformWriteFile(kFolder + '/script.js',
    'const out = [], say = x => out.push(x);'#10 +
    'say(self.origin); localStorage.a = 1; say(localStorage.a); delete localStorage.a; say(document.cookie);'#10 +
    'async function go() {'#10 +
    '  await fetch("other.html").then(r => say("read"), e => say(e.name));'#10 +
    '  await fetch("other.html", { mode: "no-cors" }).then(r => say("read"), e => say(e.name));'#10 +
    '  const x = new XMLHttpRequest;'#10 +
    '  await new Promise(done => { x.onload = () => { say(x.responseText); done() };'#10 +
    '    x.onerror = () => { say("no"); done() }; x.open("GET", "other.html"); x.send() });'#10 +
    '  await import("./script.js").then(r => say("read"), e => say(e.name));'#10 +
    '  const f = document.querySelector("iframe");'#10 +
    '  say(f.contentDocument); try { say(f.contentWindow.document) } catch (e) { say(e.name) }'#10 +
    '  const c = document.createElement("canvas"), i = document.querySelector("img");'#10 +
    '  say(i.naturalWidth); say(getComputedStyle(document.body).width);'#10 +
    '  try { say(document.styleSheets[0].cssRules.length) } catch (e) { say(e.name) }'#10 +
    '  document.title = out.join();'#10 +
    '}'#10 +
    'onload = go;');
  PlatformWriteFile(kFolder + '/page.html', '<!DOCTYPE html><link rel=stylesheet href=style.css><body>' +
    '<img src=picture.svg><iframe src=other.html></iframe><script src=script.js></script>');
  Frame := NewPage;
  Frame.Navigate(AddressOf('page.html'));
  while (Frame.Window.Document.Title = '') and RunTask do
    ;
  EXPECT_EQ('null,1,,TypeError,TypeError,no,TypeError,,SecurityError,7,321px,SecurityError',
    UTF8Encode(Frame.Window.Document.Title));
  Frame.Detach;
end;

{ And a page from the network gets nothing at all: no picture, no frame, no window. }
procedure PagesFromElsewhere;
begin
  PrepareCore;
  EXPECT_TRUE(PlatformMakeFolder(kFolder));
  PlatformWriteFile(kFolder + '/picture.svg', '<svg xmlns="http://www.w3.org/2000/svg" width="7" height="8"/>');
  PlatformWriteFile(kFolder + '/other.html', '<title>secret</title>');
  ExpectScript('error,TypeError,about:blank,about:blank,http://blaise.test/page',
    'const base = "file:///tmp/blaise-test-pages/", out = [];'#10 +
    'const i = new Image;'#10 +
    'await new Promise(done => { i.onload = i.onerror = e => { out.push(e.type); done() };'#10 +
    '  i.src = base + "picture.svg" });'#10 +
    'await fetch(base + "other.html").catch(e => out.push(e.name));'#10 +
    'const f = document.createElement("iframe"); f.src = base + "other.html"; document.documentElement.append(f);'#10 +
    'const w = window.open(base + "other.html");'#10 +
    'location.href = base + "other.html";'#10 +
    'await new Promise(done => setTimeout(done, 50));'#10 +
    'out.push(f.contentWindow.location.href, w.location.href, location.href); w.close();'#10 +
    'return out.join();');
end;

procedure RegisterPageTests;
begin
  TEST('FileURLLoader', 'Page', PageOfFiles);
  TEST('FileURLLoader', 'PagesFromElsewhere', PagesFromElsewhere);
end;

procedure RegisterTests;
begin
  TEST('MimeUtil', 'Kinds', Kinds);
  TEST('FilenameUtil', 'Names', Names);
  TEST('DirectoryListing', 'Page', Listing);
  TEST('AutocompleteInput', 'Files', Addresses);
  TEST('FileURLLoader', 'Loading', Loading);
end;

end.
