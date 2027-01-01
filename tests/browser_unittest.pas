{ browser_unittest - tests of what the browser has around its pages: what is typed into the address line, what keys are
  called, the page that says why there is none, and the numbers that stand for a picture. Some cases of the first are
  from Chromium's components/omnibox/browser/autocomplete_input_unittest.cc, Copyright 2012 The Chromium Authors.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit browser_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;
{ those that need the core of Blink, after the tests that do without it }
procedure RegisterPageTests;

implementation

uses
  base.strings.string_view, base.content_hash, url.gurl, net.net_errors, components.autocomplete_input,
  components.localized_error, ui.keycode_converter, ui.platform_window, blink.fetcher, chrome.downloads,
  chrome.popup, chrome.popup_contents, chrome.profile, base.time.time,
  net.cookie_monster, net.parsed_cookie, net.persistent_cookie_store, blink.v8_binding,
  page_scripts_unittest, SysUtils, gfx.geometry, blink.atomic_string, blink.dom,
    blink.element_geometry,
  blink.core_initializer, blink.event_handler, blink.focus_controller, blink.form_state, blink.keyboard_event_manager,
  blink.event_loop, blink.heap, blink.local_frame, blink.page_layout, blink.qualified_name,
  blink.selection, blink.shadow_elements, blink.text_finder,
  blink.web_frame_widget,
  skia.blend_mode, skia.canvas, skia.color, skia.image, skia.image_shader, skia.paint, skia.pixmap, skia.rect,
  blaise.testing;

procedure Expect(const Typed: UnicodeString; const Wanted: RawByteString);
begin
  EXPECT_EQ(Wanted, AddressFor(Typed), string(UTF8Encode(Typed)));
end;

{ what is an address goes there }
procedure Addresses;
begin
  Expect('', '');
  Expect('   ', '');
  Expect('http://foo/', 'http://foo/');
  Expect('https://foo.com/a b', 'https://foo.com/a b');
  Expect(' foo.com ', 'https://foo.com');
  Expect('foo.com/bar?x=1', 'https://foo.com/bar?x=1');
  Expect('localhost', 'http://localhost');
  Expect('localhost:8080/x', 'http://localhost:8080/x');
  Expect('127.0.0.1', 'http://127.0.0.1');
  Expect('foo.com:123', 'http://foo.com:123');
  Expect('about:blank', 'about:blank');
  Expect('bücher.de', 'https://bücher.de');
end;

{ what a page without a title is called }
procedure Titles;
  procedure Check(const Address: RawByteString; const Wanted: UnicodeString);
  begin
    EXPECT_EQ(UTF8Encode(Wanted), UTF8Encode(TitleForAddress(Address)), string(Address));
  end;
begin
  Check('', '');
  Check('https://www.foo.com/', 'foo.com');
  Check('http://foo.com/a%20b?x=%2F#c', 'foo.com/a b?x=%2F#c');
  Check('https://foo.com/b%C3%BCcher', 'foo.com/b'#$00FC'cher');
  { no letters }
  Check('https://foo.com/%FF%FE', 'foo.com/%FF%FE');
  Check('https://foo.com/100%', 'foo.com/100%');
  Check('file:///home/a/b%20c.txt?x=/y#/z', 'b c.txt');
  Check('file:///home/a/', 'a');
  Check('file:///', 'file:///');
  Check('about:srcdoc', 'about:srcdoc');
end;

{ and what is none is searched for }
procedure Searches;
begin
  Expect('foo', SearchAddress + 'foo');
  Expect('foo bar', SearchAddress + 'foo+bar');
  Expect('foo.c', SearchAddress + 'foo.c');
  Expect('a@b', SearchAddress + 'a%40b');
  Expect('?foo.com', SearchAddress + 'foo.com');
  Expect('grün', SearchAddress + 'gr%C3%BCn');
  Expect('c# & d', SearchAddress + 'c%23+%26+d');
end;

{ where a key is, by the numbers of three systems }
procedure PlacesOfKeys;
begin
  EXPECT_EQ(UnicodeString('KeyA'), CodeFromUsb($070004));
  EXPECT_EQ(UnicodeString('KeyA'), CodeFromEvdev(30));
  EXPECT_EQ(UnicodeString('KeyA'), CodeFromWindows($1E));
  EXPECT_EQ(UnicodeString('KeyA'), CodeFromMac(0));
  EXPECT_EQ(UnicodeString('ArrowLeft'), CodeFromWindows($E04B));
  EXPECT_EQ(UnicodeString('Numpad4'), CodeFromWindows($4B));
  EXPECT_EQ(UnicodeString(''), CodeFromEvdev(100000));
end;

{ what a key means }
procedure MeaningsOfKeys;
var
  Accent: WideChar;
begin
  EXPECT_EQ(UnicodeString('a'), KeyFromKeySym($61, Accent));
  EXPECT_EQ(UnicodeString('ä'), KeyFromKeySym($E4, Accent));
  EXPECT_EQ(UnicodeString('€'), KeyFromKeySym($20AC, Accent));
  EXPECT_EQ(UnicodeString('Enter'), KeyFromKeySym($FF0D, Accent));
  EXPECT_EQ(UnicodeString('ArrowLeft'), KeyFromKeySym($FF51, Accent));
  { a letter of Unicode beyond the old lists }
  EXPECT_EQ(UnicodeString('ш'), KeyFromKeySym($1000448, Accent));
  EXPECT_EQ(0, Ord(Accent));
  { ´ alone, which goes onto the next letter }
  EXPECT_EQ(UnicodeString('Dead'), KeyFromKeySym($FE51, Accent));
  EXPECT_EQ($0301, Ord(Accent));
  EXPECT_EQ(UnicodeString('é'), WithAccent(Accent, 'e'));
  EXPECT_EQ(UnicodeString('Ü'), WithAccent(#$0308, 'U'));
  { there is no such letter }
  EXPECT_EQ(UnicodeString('´x'), WithAccent(Accent, 'x'));
  EXPECT_EQ(UnicodeString('´'), WithAccent(Accent, ' '));
end;

{ the address in the page is only a text, whatever is in it }
procedure ErrorPages;
var
  Page: RawByteString;
begin
  Page := ErrorPageFor(TGURL.Create(SV(RawByteString('https://foo.com/?"><b>'))), ERR_NAME_NOT_RESOLVED);
  EXPECT_TRUE(Pos('ERR_NAME_NOT_RESOLVED', Page) > 0, 'the name of the error');
  EXPECT_TRUE(Pos('<b>foo.com</b>', Page) > 0, 'the name of the server');
  EXPECT_EQ(0, Pos('"><b>"', Page));
  Page := ErrorPageFor(TGURL.Create(SV(RawByteString('https://foo.com/'))), ERR_CERT_DATE_INVALID);
  EXPECT_TRUE(Pos('not private', Page) > 0, 'of a wrong certificate');
end;

{ the same content gives the same number, and nothing else does }
procedure ContentHashes;
var
  A, B: TContentHash;
  Text: RawByteString;
begin
  Text := 'hello, world';
  A := TContentHash.Start;
  B := TContentHash.Start;
  EXPECT_TRUE(A.Value = B.Value, 'both empty');
  A.Add(1);
  A.Add(2);
  B.Add(2);
  B.Add(1);
  EXPECT_FALSE(A.Value = B.Value, 'the order counts');
  A := TContentHash.Start;
  B := TContentHash.Start;
  A.AddBytes(Pointer(Text), Length(Text));
  B.AddBytes(Pointer(Text), Length(Text));
  EXPECT_TRUE(A.Value = B.Value, 'the same bytes');
  B.AddBytes(Pointer(Text), 1);
  EXPECT_FALSE(A.Value = B.Value, 'one more');
  { what cannot be known is never the same as anything }
  A := TContentHash.Start;
  B := TContentHash.Start;
  A.Unknown;
  B.Unknown;
  EXPECT_FALSE(A.Value = B.Value, 'unknown');
  A := TContentHash.Start;
  B := TContentHash.Start;
  A.AddSingle(0);
  B.AddSingle(1);
  EXPECT_FALSE(A.Value = B.Value, 'numbers with a point');
end;

{ an answer with that header, for the names of files }
function AnswerWith(const Disposition, Kind, Address: RawByteString): TFetched;
begin
  Result := Default(TFetched);
  Result.Url := TGURL.Create(SV(Address));
  AddHeader(Result.Headers, 'Content-Type', Kind);
  if Disposition <> '' then AddHeader(Result.Headers, 'Content-Disposition', Disposition);
end;

{ what a file is called that a page offers. Most of these are in Chromium's net/base/filename_util_unittest.cc }
procedure FileNames;

  procedure Check(const Disposition, Kind, Address: RawByteString; const Name, Wanted: UnicodeString);
  begin
    EXPECT_EQ(UTF8Encode(Wanted), UTF8Encode(SuggestedFileName(AnswerWith(Disposition, Kind, Address), Name)),
      string(Disposition + ' ' + Address));
  end;

const
  kPage = 'https://example.com/a/b.html?x=1';
begin
  Check('', 'text/html', kPage, '', 'b.html');
  Check('attachment; filename=test.txt', 'text/plain', kPage, 'other.txt', 'test.txt');
  Check('attachment; filename="with space; and more.txt"', 'text/plain', kPage, '', 'with space; and more.txt');
  Check('attachment; filename=plain.txt; filename*=UTF-8'#39'en'#39'na%C3%AFve.txt', 'text/plain', kPage, '',
    UTF8Decode(RawByteString('na'#$C3#$AF've.txt')));
  { neither to another folder nor hidden }
  Check('attachment; filename="../../../etc/passwd.txt"', 'text/plain', kPage, '', 'passwd.txt');
  Check('attachment; filename="C:\\Windows\\a.txt"', 'text/plain', kPage, '', 'a.txt');
  Check('attachment; filename=".bashrc"', '', kPage, '', 'bashrc');
  Check('attachment; filename=".."', '', 'https://example.com/', '', 'download');
  { devices of Windows }
  Check('attachment; filename=CON.txt', 'text/plain', kPage, '', '_CON.txt');
  Check('attachment; filename=lpt1', 'text/plain', kPage, '', '_lpt1.txt');
  Check('attachment; filename=console.txt', 'text/plain', kPage, '', 'console.txt');
  { the page says it }
  Check('', 'text/plain', kPage, 'my.txt', 'my.txt');
  { an ending from the kind, if there is none }
  Check('', 'image/png', 'https://example.com/picture', '', 'picture.png');
  Check('', 'application/zip', 'https://example.com/', '', 'download.zip');
  { a turned direction would make fdp.exe look like exe.pdf }
  Check('', '', kPage, 'a'#$202E'fdp.exe', 'afdp.exe');
  EXPECT_EQ('image/jpeg', UTF8Encode(MimeTypeOfFile('/a.b/Some.JPG')));
  EXPECT_EQ('', UTF8Encode(MimeTypeOfFile('/a.txt/none')));
end;

{ a list on top of a page, with the keys }
procedure ListWithKeys;
var
  Items: TPopupItems;
  Popup: TPopup;

  procedure Press(const Key: UnicodeString);
  var
    Event: TWindowEvent;
  begin
    Event := Default(TWindowEvent);
    Event.Kind := kKeyDown;
    Event.Key := Key;
    Popup.Handle(Event);
  end;

begin
  PrepareCore;
  SetLength(Items, 4);
  FillChar(Items[0], 4 * SizeOf(TPopupItem), 0);
  Items[0].Text := 'One';
  Items[0].Value := '1';
  Items[1].Text := '<b>Two & a half</b>';
  Items[1].Value := '2';
  Items[1].IsSelected := True;
  Items[2].Text := 'Nobody can choose this';
  Items[2].Value := '3';
  Items[2].IsDisabled := True;
  Items[3].Text := 'Four';
  Items[3].Value := '4';
  Popup := TPopup.CreateList(Items);
  EXPECT_FALSE(Popup.IsDone);
  { what is chosen is marked at first }
  Press('Enter');
  EXPECT_TRUE(Popup.IsDone);
  EXPECT_EQ('2', UTF8Encode(Popup.Choice));
  Popup := TPopup.CreateList(Items);
  Press('ArrowDown');
  Press('Enter');
  EXPECT_EQ('4', UTF8Encode(Popup.Choice));
  Popup := TPopup.CreateList(Items);
  Press('Home');
  Press('ArrowUp');
  Press(' ');
  EXPECT_EQ('1', UTF8Encode(Popup.Choice));
  Popup := TPopup.CreateList(Items);
  Press('Escape');
  EXPECT_TRUE(Popup.IsDone);
  EXPECT_EQ('', UTF8Encode(Popup.Choice));
end;

{ What a field for files says beside its button, and the lines of a folder. }
procedure FieldsWithFiles;
var
  Frame: TFrame;
  Document: TDocument;
  Input: THTMLInputElement;

  { the whole text of the parts of the field after its button }
  function Shown: string;
  begin
    BoundingClientRect(Input);
    Result := string(UTF8Encode(Input.ShadowRoot.TextContent));
  end;

begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Width := 800;
  Frame.Height := 600;
  Document := Frame.Window.Document;
  Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append('<!DOCTYPE html><form><input id=i type=file multiple></form>');
  Frame.Window.Parser.Finish;
  Input := THTMLInputElement(Document.GetElementById(TAtomicString.Create('i')));
  EXPECT_EQ('No file chosen', Shown);
  SetLength(Input.FileNames, 1);
  Input.FileNames[0] := 'one.txt';
  Input.NoteChange;
  EXPECT_EQ('one.txt', Shown);
  SetLength(Input.FileNames, 2);
  Input.FileNames[1] := 'two.txt';
  Input.NoteChange;
  EXPECT_EQ('2 files', Shown);
  Input.Reset;
  EXPECT_EQ('No file chosen', Shown);

  EXPECT_EQ('/a.txt', FileInFolder('/', 'a.txt'));
  EXPECT_EQ('/home/a.txt', FileInFolder('/home', 'a.txt'));
  EXPECT_EQ('/home', FolderAround('/home/somebody'));
  EXPECT_EQ('/', FolderAround('/home'));
  { There is a line to end with as soon as something is chosen, wherever it is. The folder need not exist for that. }
  EXPECT_EQ('../', UTF8Encode(ItemsOfFolder('/no such folder', [])[0].Value));
  EXPECT_EQ('./', UTF8Encode(ItemsOfFolder('/no such folder', ['/a.txt'])[0].Value));
  EXPECT_EQ('Take these 2 files', UTF8Encode(ItemsOfFolder('/no such folder', ['/a.txt', '/b.txt'])[0].Text));
end;

{ Cookies as a text and back. Only those with an end are kept, whatever is in them, and damaged lines do no harm. }
procedure CookiesInAFile;
var
  List, Back: TCookieList;
  Now: TTime;
  Text: RawByteString;
begin
  Now := TTime.Now;
  SetLength(List, 3);
  List[0] := Default(TCanonicalCookie);
  List[0].Name := 'a';
  List[0].Value := '1'#9'2%09'#$C3#$BC;
  List[0].Domain := '.example.com';
  List[0].Path := '/x';
  List[0].PartitionKey := 'https://other.example';
  List[0].Created := Now - Seconds(5);
  List[0].LastAccess := Now - Seconds(1);
  List[0].Expires := Now + Seconds(100);
  List[0].Secure := True;
  List[0].SameSite := High(TCookieSameSite);
  List[0].Priority := High(TCookiePriority);
  { ends with the program }
  List[1] := List[0];
  List[1].Name := 'b';
  List[1].Expires := Default(TTime);
  { has no value, which is allowed }
  List[2] := List[0];
  List[2].Name := 'c';
  List[2].Value := '';
  List[2].Secure := False;
  List[2].HttpOnly := True;
  Text := TextOfCookies(List, Now);
  Back := CookiesOfText(Text, Now);
  EXPECT_EQ(2, Length(Back));
  if Length(Back) <> 2 then Exit;
  EXPECT_EQ(List[0].Value, Back[0].Value);
  EXPECT_EQ('.example.com', Back[0].Domain);
  EXPECT_EQ('/x', Back[0].Path);
  EXPECT_EQ('https://other.example', Back[0].PartitionKey);
  EXPECT_TRUE(Back[0].Created = List[0].Created);
  EXPECT_TRUE(Back[0].Expires = List[0].Expires);
  EXPECT_TRUE(Back[0].LastAccess = List[0].LastAccess);
  EXPECT_TRUE(Back[0].Secure and not Back[0].HttpOnly);
  EXPECT_TRUE(Back[0].SameSite = High(TCookieSameSite));
  EXPECT_TRUE(Back[0].Priority = High(TCookiePriority));
  EXPECT_EQ('c', Back[1].Name);
  EXPECT_EQ('', Back[1].Value);
  EXPECT_TRUE(Back[1].HttpOnly and not Back[1].Secure);
  { later they are over }
  EXPECT_EQ(0, Length(CookiesOfText(Text, Now + Seconds(101))));
  { a file that ends too early, and one that is something else }
  EXPECT_EQ(1, Length(CookiesOfText(Copy(Text, 1, Length(Text) - 1), Now)));
  EXPECT_EQ(1, Length(CookiesOfText(StringReplace(Text, #9'c'#9, #9'c', []), Now)));
  EXPECT_EQ(0, Length(CookiesOfText('SQLite format 3'#0, Now)));
  EXPECT_EQ(0, Length(CookiesOfText('', Now)));
end;

{ What a page has stored as a text and back, with all that a script may put into it. }
procedure StorageInAFile;
var
  Keys, Values, OtherKeys, OtherValues: TNameArray;
  Text: RawByteString;
begin
  { an end of a line, a character of two halves, and one half alone }
  Keys := ['a'#10'%', '', #$D83D#$DE00];
  Values := ['', 'x'#$D800, #$00FC'%0041'#0];
  Text := TextOfArea(Keys, Values);
  AreaOfText(Text, OtherKeys, OtherValues);
  EXPECT_EQ(3, Length(OtherKeys));
  if Length(OtherKeys) <> 3 then Exit;
  EXPECT_TRUE((OtherKeys[0] = Keys[0]) and (OtherValues[0] = Values[0]));
  EXPECT_TRUE((OtherKeys[1] = Keys[1]) and (OtherValues[1] = Values[1]));
  EXPECT_TRUE((OtherKeys[2] = Keys[2]) and (OtherValues[2] = Values[2]));
  { without its last end of a line the last value is not whole }
  AreaOfText(Copy(Text, 1, Length(Text) - 1), OtherKeys, OtherValues);
  EXPECT_EQ(2, Length(OtherKeys));
  AreaOfText('something else', OtherKeys, OtherValues);
  EXPECT_EQ(0, Length(OtherKeys));
  EXPECT_EQ('https_3a_2f_2fa-b.example_3a81', FileOfOrigin('https://a-b.example:81'));
end;

{ Typing into an input for a date, one key after the other. It has a value once all of its fields have something, and only
  if there is such a date. }
procedure TypingDates;
var
  Frame: TFrame;
  Input: THTMLInputElement;

  procedure Load(const Html: UnicodeString);
  var
    Document: TDocument;
  begin
    Frame := TFrame.Create(nil, nil, '');
    Frame.LeaveGroup;
    Frame.Width := 800;
    Frame.Height := 600;
    Document := Frame.Window.Document;
    Document.ReplaceAll(nil);
    OpenDocument(Frame.Window);
    Frame.Window.Parser.Append('<!DOCTYPE html>' + Html);
    Frame.Window.Parser.Finish;
    Input := THTMLInputElement(Document.GetElementById(TAtomicString.Create('i')));
    SetFocusedElement(Document, Input, TFocusKind.kForward);
  end;

  { letters each on their own, and names of keys that begin with a capital letter as a whole }
  procedure Keys(const Text: array of UnicodeString);
  var
    Key: TKeyInput;
    Part: UnicodeString;
    I: LongInt;
  begin
    for Part in Text do
      for I := 1 to Length(Part) do
      begin
        Key := Default(TKeyInput);
        if (Part[1] >= 'A') and (Part[1] <= 'Z') then Key.Key := Part else Key.Key := Part[I];
        KeyGoesDown(Frame, Key);
        KeyGoesUp(Frame, Key);
        if Length(Key.Key) > 1 then Break;
      end;
  end;

  { what is seen of the fields, one after the other }
  function Shown: string;
  var
    Part: TElement;
  begin
    BoundingClientRect(Input);
    Result := '';
    Part := FindShadowPart(Input, TShadowPart.kDateField);
    while Part <> nil do
    begin
      Result := Result + string(UTF8Encode(Part.TextContent));
      Part := NextElementSibling(Part);
    end;
  end;

  function Value: string;
  begin
    Result := string(UTF8Encode(Input.Value));
  end;

var
  Box: TRectF;
  Press: TPointerInput;
begin
  PrepareCore;
  Load('<input id="i" type="date"><input id="next">');
  EXPECT_EQ('mm/dd/yyyy', Shown);
  { there is no month 40, but there could be a 10, 11 or 12 }
  Keys(['4']);
  EXPECT_EQ('04/dd/yyyy', Shown);
  Keys(['12']);
  EXPECT_EQ('04/12/yyyy', Shown);
  EXPECT_EQ('', Value);
  EXPECT_TRUE(ValidityOf(Input) = [kBadInput]);
  Keys(['2026']);
  EXPECT_EQ('2026-04-12', Value);
  EXPECT_TRUE(ValidityOf(Input) = []);
  { back to the day and up; then a date that there is not }
  Keys(['ArrowLeft', 'ArrowUp']);
  EXPECT_EQ('2026-04-13', Value);
  Keys(['31']);
  EXPECT_EQ('04/31/2026', Shown);
  EXPECT_EQ('', Value);
  Keys(['ArrowLeft', 'ArrowDown']);
  EXPECT_EQ('2026-04-30', Value);
  { from the first month down to the last }
  Keys(['ArrowLeft', '01', 'ArrowLeft', 'ArrowDown']);
  EXPECT_EQ('2026-12-30', Value);
  Keys(['Backspace']);
  EXPECT_EQ('mm/30/2026', Shown);
  { a script empties the other fields too, although there was no value }
  Input.SetValue('');
  EXPECT_EQ('mm/dd/yyyy', Shown);
  { the tabulator key goes through the fields before it leaves }
  Keys(['Tab', 'Tab']);
  EXPECT_TRUE(Frame.Window.Document.FocusedElement = Input);
  Keys(['Tab']);
  EXPECT_FALSE(Frame.Window.Document.FocusedElement = Input);
  { the mouse chooses a field }
  Input.SetValue('2026-12-27');
  Box := BoundingClientRect(Input);
  Press := PointerInput(TPointerKind.kMouse, Box.X + 30, Box.Y + Box.Height / 2);
  Press.Button := 0;
  Press.Buttons := 1;
  PointerGoesDown(Frame, Press);
  Press.Buttons := 0;
  PointerGoesUp(Frame, Press);
  Keys(['5']);
  EXPECT_EQ('2026-12-05', Value);

  Load('<input id="i" type="time" value="13:05">');
  EXPECT_EQ('01:05'#$E2#$80#$AF'PM', Shown);
  Keys(['12', '7', 'a']);
  EXPECT_EQ('00:07', Value);
  Load('<input id="i" type="datetime-local" step="1" value="2026-12-27T08:09">');
  Keys(['Tab', 'Tab', 'Tab', 'Tab', 'Tab', '42']);
  EXPECT_EQ('2026-12-27T08:09:42', Value);
  Load('<input id="i" type="month">');
  Keys(['ju', 'Tab', '2025']);
  EXPECT_EQ('2025-06', Value);
  Load('<input id="i" type="week">');
  Keys(['7', '2025']);
  EXPECT_EQ('2025-W07', Value);
  { years may have more than four digits }
  Load('<input id="i" type="date" value="12026-01-02">');
  EXPECT_EQ('01/02/12026', Shown);
  Load('<input id="i" type="date" value="2026-01-02" readonly>');
  Keys(['5', 'ArrowUp', 'Delete']);
  EXPECT_EQ('2026-01-02', Value);
end;

{ the mouse on sliders, numbers and lists. Each part is where the styles put it }
procedure ControlsWithTheMouse;
const
  kPage: UnicodeString = '<!DOCTYPE html><style>body{margin:0}input,select{position:absolute;left:0;box-sizing:border-box;' +
    'margin:0;width:200px;height:40px}</style>' +
    '<input id="slider" type="range" min="0" max="100" value="0" style="top:0">' +
    '<input id="number" type="number" value="5" style="top:50px">' +
    '<select id="list" multiple size="4" style="top:100px;height:auto;position:absolute">' +
    '<option>a<option>b<option disabled>c<option>d</select>' +
    '<input id="search" type="search" value="text" style="top:250px">';
var
  Frame: TFrame;
  Document: TDocument;

  function Control(const Id: UnicodeString): TElement;
  begin
    Result := Document.GetElementById(TAtomicString.Create(Id));
  end;

  procedure Mouse(X, Y: Double; IsDown: Boolean; Modifiers: TModifiers = []);
  var
    Input: TPointerInput;
  begin
    Input := PointerInput(TPointerKind.kMouse, X, Y);
    Input.Button := -1;
    Input.Buttons := Ord(IsDown);
    Input.Modifiers := Modifiers;
    PointerMoves(Frame, Input);
  end;

  procedure Press(X, Y: Double; Modifiers: TModifiers = []);
  var
    Input: TPointerInput;
  begin
    Mouse(X, Y, False, Modifiers);
    Input := PointerInput(TPointerKind.kMouse, X, Y);
    Input.Button := 0;
    Input.Buttons := 1;
    Input.Modifiers := Modifiers;
    PointerGoesDown(Frame, Input);
  end;

  procedure LetGo(X, Y: Double);
  var
    Input: TPointerInput;
  begin
    Input := PointerInput(TPointerKind.kMouse, X, Y);
    Input.Button := 0;
    PointerGoesUp(Frame, Input);
  end;

  { the middle of an option }
  procedure PressOption(Index: LongInt; Modifiers: TModifiers = []);
  var
    Option: TElement;
    Box: TRectF;
  begin
    Option := NextOption(Control('list'), Control('list'));
    while Index > 0 do
    begin
      Option := NextOption(Option, Control('list'));
      Dec(Index);
    end;
    Box := BoundingClientRect(Option);
    Press(Box.X + 5, Box.Y + Box.Height / 2, Modifiers);
    LetGo(Box.X + 5, Box.Y + Box.Height / 2);
  end;

  function Chosen: string;
  var
    Option: TElement;
  begin
    Result := '';
    Option := NextOption(Control('list'), Control('list'));
    while Option <> nil do
    begin
      if IsSelected(Option) then Result := Result + string(UTF8Encode(Option.TextContent));
      Option := NextOption(Option, Control('list'));
    end;
  end;

  { the parts of controls are made with the layout }
  function AreaOfPart(Element: TElement; Part: TShadowPart): TRectF;
  begin
    BoundingClientRect(Element);
    Result := BoundingClientRect(FindShadowPart(Element, Part));
  end;

  function Value(const Id: UnicodeString): string;
  begin
    Result := string(UTF8Encode(ControlValue(Control(Id))));
  end;

var
  Box: TRectF;
begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Width := 800;
  Frame.Height := 600;
  Document := Frame.Window.Document;
  Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append(kPage);
  Frame.Window.Parser.Finish;
  { a press beside the thumb brings it there, and it follows the mouse, also outside }
  Press(100, 20);
  EXPECT_EQ('50', Value('slider'));
  Mouse(150, 300, True);
  EXPECT_TRUE(StrToIntDef(Value('slider'), 0) in [72..80], Value('slider'));
  Mouse(900, 20, True);
  EXPECT_EQ('100', Value('slider'));
  LetGo(900, 20);
  Mouse(10, 20, False);
  EXPECT_EQ('100', Value('slider'));
  { the arrows beside a number }
  Box := AreaOfPart(Control('number'), TShadowPart.kSpinButton);
  Press(Box.X + Box.Width / 2, Box.Y + 2);
  LetGo(Box.X + Box.Width / 2, Box.Y + 2);
  EXPECT_EQ('6', Value('number'));
  Press(Box.X + Box.Width / 2, Box.Y + Box.Height - 2);
  LetGo(Box.X + Box.Width / 2, Box.Y + Box.Height - 2);
  EXPECT_EQ('5', Value('number'));
  { a list with several choices }
  PressOption(1);
  EXPECT_EQ('b', Chosen);
  PressOption(3, [TModifier.kShift]);
  { the one that is not to be chosen is left out }
  EXPECT_EQ('bd', Chosen);
  PressOption(0, [TModifier.kControl]);
  EXPECT_EQ('abd', Chosen);
  PressOption(1, [TModifier.kControl]);
  EXPECT_EQ('ad', Chosen);
  PressOption(0);
  EXPECT_EQ('a', Chosen);
  { the cross in a search field }
  Box := AreaOfPart(Control('search'), TShadowPart.kSearchCancelButton);
  Press(Box.X + Box.Width / 2, Box.Y + Box.Height / 2);
  LetGo(Box.X + Box.Width / 2, Box.Y + Box.Height / 2);
  EXPECT_EQ('', Value('search'));
end;

{ Text is marked from the first line to below the window, or below a box, and the mouse rests there. It is scrolled until
  nothing is left, and marked up to the last line. }
procedure MarkingBeyondTheEdge;

  procedure Check(const Style: UnicodeString; EndY: Double);
  var
    Frame: TFrame;
    Page, Marked: UnicodeString;
    Input: TPointerInput;
    I: LongInt;
  begin
    Page := '<!DOCTYPE html><style>body{margin:0}</style><div id="box" style="' + Style + '">';
    for I := 1 to 60 do
      Page := Page + 'line' + UnicodeString(IntToStr(I)) + '<br>';
    Frame := TFrame.Create(nil, nil, '');
    Frame.LeaveGroup;
    Frame.Width := 400;
    Frame.Height := 300;
    Frame.Window.Document.ReplaceAll(nil);
    OpenDocument(Frame.Window);
    Frame.Window.Parser.Append(Page + 'last</div>');
    Frame.Window.Parser.Finish;
    Input := PointerInput(TPointerKind.kMouse, 1, 5);
    PointerMoves(Frame, Input);
    Input.Button := 0;
    Input.Buttons := 1;
    PointerGoesDown(Frame, Input);
    Input := PointerInput(TPointerKind.kMouse, 200, EndY);
    Input.Buttons := 1;
    PointerMoves(Frame, Input);
    { a few steps, and it is not at the end at once }
    for I := 1 to 3 do
      RunTask;
    Marked := SelectionOf(Frame.Window).Text;
    EXPECT_TRUE(Pos('line1'#10, Marked) = 1);
    EXPECT_EQ(0, Pos('last', Marked));
    while RunTask do
      ;
    EXPECT_TRUE(Pos('last', SelectionOf(Frame.Window).Text) > 0);
    Input.Button := 0;
    Input.Buttons := 0;
    PointerGoesUp(Frame, Input);
  end;

begin
  PrepareCore;
  Check('', 340);
  Check('height:200px;overflow:auto', 230);
end;

{ Who comes to a field for one line with the tabulator key finds all in it marked. In a textarea the cursor is at the
  start, if nobody was in there yet. }
procedure TabMarksAll;
var
  Frame: TFrame;
  Document: TDocument;

  procedure Type_(const Key: UnicodeString);
  var
    Input: TKeyInput;
  begin
    Input := Default(TKeyInput);
    Input.Key := Key;
    KeyGoesDown(Frame, Input);
    KeyGoesUp(Frame, Input);
  end;

begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Width := 400;
  Frame.Height := 300;
  Document := Frame.Window.Document;
  Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append('<!DOCTYPE html><input value="old" id="a"><textarea id="b">old</textarea>');
  Frame.Window.Parser.Finish;
  Type_('Tab');
  Type_('n');
  Type_('Tab');
  Type_('n');
  EXPECT_EQ('n', THTMLInputElement(Document.GetElementById(TAtomicString.Create('a'))).Value);
  EXPECT_EQ('nold', THTMLTextAreaElement(Document.GetElementById(TAtomicString.Create('b'))).Value);
end;

{ The page and the boxes in it follow the caret, in a field that is larger than the window and in a part of the page that
  can be written in. }
procedure PageFollowsCaret;
var
  Frame: TFrame;
  Document: TDocument;
  Box: TElement;
  Before: Double;
  I: LongInt;

  procedure Type_(const Key: UnicodeString; Modifiers: TModifiers);
  var
    Input: TKeyInput;
  begin
    Input := Default(TKeyInput);
    Input.Key := Key;
    Input.Modifiers := Modifiers;
    KeyGoesDown(Frame, Input);
    KeyGoesUp(Frame, Input);
  end;

begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Width := 400;
  Frame.Height := 300;
  Document := Frame.Window.Document;
  Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append('<!DOCTYPE html><style>* { margin: 0; line-height: 20px }</style>' +
    '<textarea style="height: 2000px">a</textarea><div id="box" contenteditable style="height: 100px; ' +
    'overflow: auto"><p>a<p>b<p>c<p>d<p>e<p>f<p>g<p>h<p>i<p>j</div><p style="height: 1000px"></p>' +
    '<button id="last">x</button><a href="#" id="seen">y</a>');
  Frame.Window.Parser.Finish;
  { the lines go on below the window }
  Type_('Tab', []);
  for I := 1 to 20 do Type_('Enter', []);
  EXPECT_TRUE(ScrollPositionOf(Document).Y > 100, 'down with the caret');
  Type_('Home', [TModifier.kControl]);
  EXPECT_TRUE(ScrollPositionOf(Document).Y < 10, 'and up again');
  { a box that scrolls: it moves, and the page does only so that the box is there }
  Box := Document.GetElementById(TAtomicString.Create('box'));
  Type_('Tab', []);
  EXPECT_TRUE(ScrollPositionOf(Document).Y > 1700, 'the box is there');
  Type_('End', [TModifier.kControl]);
  EXPECT_TRUE(ScrollPositionOf(Box).Y > 90, 'its last line');
  Type_('Enter', []);
  EXPECT_TRUE(ScrollPositionOf(Box).Y > 110, 'and one more');
  Type_('Home', [TModifier.kControl]);
  EXPECT_TRUE(ScrollPositionOf(Box).Y < 5, 'its first line');
  { a button out of sight goes to the middle, one that is there already does not move }
  Type_('Tab', []);
  EXPECT_TRUE(ScrollPositionOf(Document).Y > 2700, 'the button');
  Before := ScrollPositionOf(Document).Y;
  Type_('Tab', []);
  EXPECT_TRUE(Document.FocusedElement = Document.GetElementById(TAtomicString.Create('seen')), 'the link');
  EXPECT_TRUE(ScrollPositionOf(Document).Y = Before, 'the link was there');
end;

{ What Control and F do. Neither capitals nor accents nor elements within a line matter, but blocks do. }
procedure FindInPage;
const
  kPage: UnicodeString = '<!DOCTYPE html><title>uber</title><p id="a">'#$00DC'ber <b>al</b>l'#10'  things</p><p>uber</p>' +
    '<p style="display:none">uber</p><p>'#$00FC'</p><p>ber UBER</p>';
var
  Frame: TFrame;
  Index, Count: LongInt;

  procedure Expect(const Text: UnicodeString; Way: TFindWay; WantedIndex, WantedCount: LongInt;
    const Marked: UnicodeString);
  begin
    EXPECT_EQ(WantedCount > 0, FindText(Frame.Window, Text, Way, Index, Count));
    EXPECT_EQ(WantedIndex, Index);
    EXPECT_EQ(WantedCount, Count);
    EXPECT_EQ(Marked, SelectionOf(Frame.Window).Text);
  end;

begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Width := 400;
  Frame.Height := 300;
  Frame.Window.Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append(kPage);
  Frame.Window.Parser.Finish;
  { while it is being typed it stays where it is }
  Expect('u', kFindHere, 1, 4, #$00DC);
  Expect('ub', kFindHere, 1, 3, #$00DC'b');
  Expect('uber', kFindHere, 1, 3, #$00DC'ber');
  Expect('uber', kFindNext, 2, 3, 'uber');
  Expect('uber', kFindNext, 3, 3, 'UBER');
  { and round again }
  Expect('uber', kFindNext, 1, 3, #$00DC'ber');
  Expect('uber', kFindPrevious, 3, 3, 'UBER');
  Expect('uber', kFindPrevious, 2, 3, 'uber');
  { over the end of an element and of a line in the file }
  Expect('ALL THINGS', kFindHere, 1, 1, 'all things');
  Expect('things uber', kFindHere, 0, 0, '');
end;

{ A page that is scrolled or marked is drawn again, and no other: other tabs and the parts of the browser itself are not
  told of it. }
procedure OnlyWhatHasChanged;

  function NewWidget: TWebFrameWidget;
  var
    Frame: TFrame;
    Pixels: TSkBitmap;
  begin
    Frame := TFrame.Create(nil, nil, '');
    Frame.LeaveGroup;
    Frame.Window.Document.ReplaceAll(nil);
    OpenDocument(Frame.Window);
    Frame.Window.Parser.Append('<!DOCTYPE html><p style="height: 900px">some text</p>');
    Frame.Window.Parser.Finish;
    Result := TWebFrameWidget.Create(Frame);
    Result.Resize(100, 50);
    Pixels.Allocate(100, 50);
    Result.Paint(Pixels.Pixmap);
  end;

var
  A, B: TWebFrameWidget;
begin
  PrepareCore;
  A := NewWidget;
  B := NewWidget;
  EXPECT_FALSE(A.NeedsPaint);
  EXPECT_FALSE(B.NeedsPaint);
  ScrollWindowTo(A.Frame.Window, 0, 30);
  EXPECT_TRUE(A.NeedsPaint);
  EXPECT_FALSE(B.NeedsPaint);
end;

{ A page with a picture that moves is painted again when the next frame of that is due. Once nobody sees the picture the
  page rests. }
procedure MovingPictures;
const
  { red and lime by turns, 40 milliseconds each }
  kGif = 'R0lGODlhAQABAIEAAP8AAAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQABAAAACwAAAAAAQABAAAIBAABBAQAIfkEAQQA' +
    'AQAsAAAAAAEAAQCBAP8AAAAAAAAAAAAACAQAAQQEADs=';
var
  Frame: TFrame;
  Widget: TWebFrameWidget;
  { nothing else would keep it while tasks run }
  Held: TPersistent<TWebFrameWidget>;
  Pixels: TSkBitmap;
  Began: Int64;
  Reds, Limes: LongInt;
begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Window.Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append('<!DOCTYPE html><style>html{background:url(data:image/gif;base64,' + kGif + ')}</style>');
  Frame.Window.Parser.Finish;
  Widget := TWebFrameWidget.Create(Frame);
  Held.Obj := Widget;
  Widget.Resize(20, 20);
  Pixels.Allocate(20, 20);
  Reds := 0;
  Limes := 0;
  Began := LoopTime;
  { As the browser does it: paint if something has changed, and do what is to be done. On a computer with much else to do
    some pictures are left out, and that may be all of one colour for a while. }
  while (LoopTime - Began < 5000000) and ((Reds + Limes < 6) or (Reds = 0) or (Limes = 0)) do
  begin
    if Widget.NeedsPaint then
    begin
      Widget.Paint(Pixels.Pixmap);
      case Pixels.Pixmap.Addr32(5, 5)^ of
        $FFFF0000: Inc(Reds);
        $FF00FF00: Inc(Limes);
      end;
    end;
    RunTask;
  end;
  EXPECT_TRUE(Reds >= 1);
  EXPECT_TRUE(Limes >= 1);
  EXPECT_TRUE(Reds + Limes >= 6);
  { now there is none }
  Frame.Window.Document.DocumentElement.SetAttribute(TQualifiedName(kStyleAttr),
    TAtomicString.Create('background:none'));
  Widget.Paint(Pixels.Pixmap);
  Began := LoopTime;
  while LoopTime - Began < 100000 do
  begin
    if Widget.NeedsPaint then
      Widget.Paint(Pixels.Pixmap);
    RunTask;
  end;
  EXPECT_FALSE(Widget.NeedsPaint);
  EXPECT_TRUE(Frame.Window.PictureDue = 0);
end;

{ What a script draws on a canvas is seen, and the page is painted again when there is something new on it, also if an
  OffscreenCanvas draws. }
procedure CanvasOnThePage;
const
  kPage = '<!DOCTYPE html><style>body{margin:0}canvas{display:block;width:20px;height:20px}</style>' +
    '<canvas id=a width=10 height=10></canvas><canvas id=b width=20 height=10 style="object-fit:contain"></canvas>' +
    '<canvas id=c width=1 height=1></canvas><script>' +
    'const g=a.getContext("2d");g.fillStyle="red";g.fillRect(0,0,5,10);' +
    'const h=b.getContext("2d");h.fillStyle="blue";h.fillRect(0,0,20,10);' +
    'const o=c.transferControlToOffscreen(),i=o.getContext("2d");' +
    'function later(){g.fillStyle="lime";g.fillRect(5,0,5,10);i.fillRect(0,0,1,1)}</script>';
var
  Frame: TFrame;
  Widget: TWebFrameWidget;
  { nothing else would keep it while tasks run }
  Held: TPersistent<TWebFrameWidget>;
  Pixels: TSkBitmap;

  procedure ExpectPixel(X, Y: LongInt; Color: LongWord);
  begin
    EXPECT_EQ(Color, Pixels.Pixmap.Addr32(X, Y)^, IntToStr(X) + ' ' + IntToStr(Y));
  end;

begin
  PrepareCore;
  Frame := NewPage;
  Widget := TWebFrameWidget.Create(Frame);
  Held.Obj := Widget;
  Widget.Resize(20, 60);
  Pixels.Allocate(20, 60);
  Frame.Navigate(TGURL.Create(SV('data:text/html,' + kPage)));
  while (Frame.Window.IsInitial or not Frame.Window.IsLoadDone) and RunTask do
    ;
  Widget.Paint(Pixels.Pixmap);
  { twice as large as it was drawn, and only the left half }
  ExpectPixel(4, 10, $FFFF0000);
  ExpectPixel(15, 10, $FFFFFFFF);
  { twice as wide as high, and so with room above and below }
  ExpectPixel(10, 22, $FFFFFFFF);
  ExpectPixel(10, 30, $FF0000FF);
  ExpectPixel(10, 37, $FFFFFFFF);
  ExpectPixel(10, 50, $FFFFFFFF);
  EXPECT_FALSE(Widget.NeedsPaint);
  { the same boxes, but something else in them }
  Frame.Navigate(TGURL.Create(SV('javascript:later()')));
  while not Widget.NeedsPaint and RunTask do
    ;
  Widget.Paint(Pixels.Pixmap);
  ExpectPixel(4, 10, $FFFF0000);
  ExpectPixel(15, 10, $FF00FF00);
  ExpectPixel(10, 50, $FF000000);
  EXPECT_FALSE(Widget.NeedsPaint);
  Frame.Detach;
end;

{ A part of a picture that is put down on whole pixels is copied, with what is transparent left out. }
procedure PartsOfPictures;
var
  Source, Target: TSkBitmap;
  Canvas: TSkCanvas;
  Paint: TSkPaint;
  X, Y: LongInt;
  Wanted: LongWord;
begin
  Source.Allocate(8, 8);
  for Y := 0 to 7 do
    for X := 0 to 7 do
      if Odd(X + Y) then Source.Pixmap.Addr32(X, Y)^ := $FF000000 or LongWord(X * 16 + Y);
  Target.Allocate(16, 16);
  Target.Pixmap.Erase($FF112233);
  Canvas := TSkCanvas.Create(Target.Pixmap);
  Canvas.Translate(4, 0);
  Paint := Default(TSkPaint);
  Paint.Color := TSkColor4f.Create(0, 0, 0, 1);
  Paint.BlendMode := kSkBlendSrcOver;
  Canvas.DrawImageRect(SkMakeImage(Source), TSkRect.MakeXYWH(2, 3, 5, 4), TSkRect.MakeXYWH(1, 6, 5, 4),
    TSkSampling.Make(kSkFilterLinear, kSkMipmapNone), Paint, True);
  Canvas.Free;
  for Y := 0 to 15 do
    for X := 0 to 15 do
    begin
      Wanted := $FF112233;
      if (X >= 5) and (X < 10) and (Y >= 6) and (Y < 10) and Odd(X + Y) then
        Wanted := $FF000000 or LongWord((X - 3) * 16 + Y - 3);
      EXPECT_EQ(Int64(Wanted), Int64(Target.Pixmap.Addr32(X, Y)^), Format('%d, %d', [X, Y]));
    end;
end;

{ On a screen with small pixels, or when somebody makes the page larger, each pixel of the page is drawn with several of
  the screen. The page has less room then, and finds out by devicePixelRatio and by media queries. }
procedure LargerPages;
const
  kPage: UnicodeString = '<!DOCTYPE html><style>html{background:white}body{margin:0}' +
    '#a{position:absolute;left:5px;top:5px;width:10px;height:10px;background:#f00}' +
    '#b{position:absolute;right:0;top:0;width:5px;height:5px;background:#00f}' +
    '@media (min-resolution:2dppx){#a{background:#0f0}}</style><div id="a"></div><div id="b"></div>';
  kWhite = $FFFFFFFF;
  kRed = $FFFF0000;
  kGreen = $FF00FF00;
  kBlue = $FF0000FF;
var
  Frame: TFrame;
  Widget: TWebFrameWidget;
  { nothing else would keep it while tasks run }
  Held: TPersistent<TWebFrameWidget>;
  Pixels: TSkBitmap;
  Event: TWindowEvent;

  procedure Look(X, Y: LongInt; Wanted: LongWord; const What: string);
  begin
    { they are in memory as blue, green, red }
    EXPECT_EQ(Int64(Wanted), Int64(PLongWord(Pixels.Pixmap.Pixels)[Y * Pixels.Pixmap.Width + X]), What);
  end;

begin
  PrepareCore;
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  Frame.Window.Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append(kPage);
  Frame.Window.Parser.Finish;
  Widget := TWebFrameWidget.Create(Frame);
  Held.Obj := Widget;
  Widget.Resize(100, 50);
  Pixels.Allocate(100, 50);
  Widget.Paint(Pixels.Pixmap);
  Look(4, 4, kWhite, 'before the box');
  Look(5, 5, kRed, 'its corner');
  Look(14, 14, kRed, 'its other corner');
  Look(15, 15, kWhite, 'behind it');
  { a screen with twice as many pixels: the page has as much room as before }
  Widget.ScreenScale := 2;
  EXPECT_TRUE(Widget.NeedsPaint);
  EXPECT_EQ(100, Frame.Width);
  Pixels.Allocate(200, 100);
  Widget.Paint(Pixels.Pixmap);
  Look(9, 9, kWhite, 'before the box, twice as large');
  Look(10, 10, kGreen, 'its corner, and the media query has seen it');
  Look(29, 29, kGreen, 'its other corner');
  Look(30, 30, kWhite, 'behind it');
  Look(190, 9, kBlue, 'the one on the right');
  Look(189, 9, kWhite, 'beside that');
  { and then it is made larger, so there is less room }
  Widget.Zoom := 2;
  EXPECT_EQ(50, Frame.Width);
  EXPECT_EQ(25, Frame.Height);
  Widget.Paint(Pixels.Pixmap);
  Look(19, 19, kWhite, 'before the box, four times as large');
  Look(20, 20, kGreen, 'its corner');
  Look(59, 59, kGreen, 'its other corner');
  Look(60, 60, kWhite, 'behind it');
  Look(180, 19, kBlue, 'the one on the right');
  { the mouse is in the pixels of the window, where the box now goes from 10 to 30 }
  Event := Default(TWindowEvent);
  Event.Kind := kMouseMove;
  Event.X := 29;
  Event.Y := 40 + 29;
  Widget.Handle(Event, 0, 40);
  EXPECT_TRUE(Widget.ElementUnderMouse <> nil);
  EXPECT_EQ('a', UTF8Encode(Widget.ElementUnderMouse.GetIdAttribute.Text));
  Event.X := 31;
  Widget.Handle(Event, 0, 40);
  EXPECT_EQ('', UTF8Encode(Widget.ElementUnderMouse.GetIdAttribute.Text));
  Pixels := Default(TSkBitmap);
end;

{ What the browser asks for by itself is not to be saved as a file, whatever lay in the memory of the request before.
  Pictures and scripts once ended up among the downloads because of that. }
procedure OrdinaryRequests;
var
  Request: TFetchRequest;
begin
  { a request for a download, in the memory that the next one is written to }
  Request := TFetchRequest.Get(TGURL.Create(SV(RawByteString('https://example.com/a.zip'))));
  Request.IsForFile := True;
  Request.FileName := 'a.zip';
  Request.HasBody := True;
  Request.Body := 'x';
  Request := TFetchRequest.Get(TGURL.Create(SV(RawByteString('https://example.com/a.png'))));
  EXPECT_FALSE(Request.IsForFile);
  EXPECT_TRUE(Request.FileName = '');
  EXPECT_FALSE(Request.HasBody);
  EXPECT_TRUE(Request.Body = '');
  EXPECT_TRUE(Request.Method = 'GET');
  EXPECT_TRUE(Request.Url.Spec = 'https://example.com/a.png');
end;

procedure RegisterPageTests;
begin
  TEST('Popup', 'ListWithKeys', ListWithKeys);
  TEST('FileInputType', 'Texts', FieldsWithFiles);
  TEST('Profile', 'Cookies', CookiesInAFile);
  TEST('Profile', 'Storage', StorageInAFile);
  TEST('ControlMouse', 'AllOfThem', ControlsWithTheMouse);
  TEST('Selection', 'BeyondTheEdge', MarkingBeyondTheEdge);
  TEST('KeyboardEventManager', 'TabMarksAll', TabMarksAll);
  TEST('KeyboardEventManager', 'PageFollowsCaret', PageFollowsCaret);
  TEST('DateTimeEdit', 'Typing', TypingDates);
  TEST('WebFrameWidget', 'LargerPages', LargerPages);
  TEST('WebFrameWidget', 'OnlyWhatHasChanged', OnlyWhatHasChanged);
  TEST('WebFrameWidget', 'PartsOfPictures', PartsOfPictures);
  TEST('WebFrameWidget', 'MovingPictures', MovingPictures);
  TEST('WebFrameWidget', 'Canvas', CanvasOnThePage);
  TEST('TextFinder', 'FindInPage', FindInPage);
end;

procedure RegisterTests;
begin
  TEST('Downloads', 'FileNames', FileNames);
  TEST('Downloads', 'OrdinaryRequests', OrdinaryRequests);
  TEST('AutocompleteInput', 'Addresses', Addresses);
  TEST('AutocompleteInput', 'Titles', Titles);
  TEST('AutocompleteInput', 'Searches', Searches);
  TEST('KeycodeConverter', 'Places', PlacesOfKeys);
  TEST('KeycodeConverter', 'Meanings', MeaningsOfKeys);
  TEST('LocalizedError', 'Pages', ErrorPages);
  TEST('ContentHash', 'Values', ContentHashes);
end;

end.
