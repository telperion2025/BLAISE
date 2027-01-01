{ style_engine_unittest - makes the styles of the elements of the pages in
  tests/styles and compares them with what Chromium 150 says. See
  tools/computed_styles.py. Copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit style_engine_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, url.gurl, base.strings.string_view, blink.heap, blink.atomic_string, blink.qualified_name,
  blink.dom, blink.html_document_parser, blink.css_property_names, blink.css_value_keywords, blink.media_values,
  blink.computed_style, blink.computed_style_text, blink.font_cache, blink.style_engine;

type
  TStyledPage = record
    Html, Styles: AnsiString;
  end;

  { what Chromium says, one line after the other }
  TLines = record
    Text: AnsiString;
    Position: SizeInt;
    function AtEnd: Boolean;
    function Next: AnsiString;
  end;

const
  {$i computed_styles_data.inc}

{ the list has an end, but no empty line behind it }
function TLines.AtEnd: Boolean;
begin
  Result := Position > Length(Text);
end;

function TLines.Next: AnsiString;
var First: SizeInt;
begin
  First := Position;
  while not AtEnd and (Text[Position] <> #10) do Inc(Position);
  Result := Copy(Text, First, Position - First);
  Inc(Position);
end;

{ all properties of all elements of one page }
procedure ComparePage(const Page: TStyledPage);
var
  Names, First, Wanted: array of UnicodeString;
  Lines: TLines;
  Engine: TPersistent<TStyleEngine>;
  Element: TElement;
  Data: TMediaValuesData;
  Index: SizeInt;

  { the values of one element, up to the empty line }
  procedure ReadValues(IsFirst: Boolean);
  var
    Line: AnsiString;
    Name: UnicodeString;
    Colon, I: SizeInt;
  begin
    I := 0;
    while not Lines.AtEnd do
    begin
      Line := Lines.Next;
      if Line = '' then Exit;
      Colon := Pos(': ', Line);
      Name := UTF8Decode(Copy(Line, 1, Colon - 1));
      { the first element has all of them, and the others only what is
        different }
      if IsFirst then
      begin
        SetLength(Names, I + 1);
        SetLength(First, I + 1);
        Names[I] := Name;
      end
      { the names come in the same order }
      else while Names[I] <> Name do Inc(I);
      if IsFirst then First[I] := UTF8Decode(Copy(Line, Colon + 2, Length(Line)))
      else Wanted[I] := UTF8Decode(Copy(Line, Colon + 2, Length(Line)));
      Inc(I);
    end;
  end;

var
  Document: TDocument;
  I: SizeInt;
  Got: UnicodeString;
begin
  { nothing is shown, so nothing is laid out }
  Document := ParseHTMLDocument(UTF8Decode(Page.Html));
  Document.DocumentElement.SetAttribute(TQualifiedName(kStyleAttr), TAtomicString.Create('display: none'));
  { as Chromium without a window }
  Data := TMediaValuesData.Create(800, 600);
  Data.PrimaryPointer := Low(TPointerKind);
  Data.AvailablePointers := [];
  Data.PrimaryHover := False;
  Data.AnyHover := False;
  Data.Scripting := TCSSValueID.kEnabled;
  { what Chromium said was with fonts that are not here }
  FontCache.FontManager := nil;
  { a page without an address }
  Engine.Obj := TStyleEngine.Create(Document, TGURL.Create(SV('about:blank')), Data);
  Engine.Obj.UpdateActiveStyle;
  Engine.Obj.RecalcStyle(True);
  Lines.Text := Page.Styles;
  Lines.Position := 1;
  Index := 0;
  Element := NextElement(Document);
  while Element <> nil do
  begin
    { what is not named is as with the first element }
    Wanted := Copy(First);
    ReadValues(Index = 0);
    if Index = 0 then Wanted := Copy(First);
    for I := 0 to High(Names) do
    begin
      Got := ComputedStyleText(StyleOf(Element), CssPropertyID(Names[I]));
      { only told when it is wrong, as there are far too many }
      if Got <> Wanted[I] then
        EXPECT_EQ(Wanted[I], Got, UTF8Encode(Element.TagName + ' ' +
          UnicodeString(Element.GetAttribute(TQualifiedName(kStyleAttr))) + ' ' + Names[I]));
    end;
    Inc(Index);
    Element := NextElement(Element);
  end;
  { as many elements as Chromium has }
  EXPECT_TRUE(Lines.AtEnd);
  { and it was not an empty list }
  EXPECT_TRUE(Length(Names) > 300);
end;

procedure StyleEngineTest_Cascade;
begin
  ComparePage(kPages[0]);
end;

procedure StyleEngineTest_Elements;
begin
  ComparePage(kPages[1]);
end;

procedure StyleEngineTest_Quirks;
begin
  ComparePage(kPages[2]);
end;

procedure StyleEngineTest_Declarations;
begin
  ComparePage(kPages[3]);
end;

{ the root has no parent, so this is a share of the initial size }
procedure StyleEngineTest_RootFontSizeInPercent;
var
  Document: TDocument;
  Engine: TPersistent<TStyleEngine>;
begin
  Document := ParseHTMLDocument('<!DOCTYPE html><style>html { font-size: 125% }</style>');
  Engine.Obj := TStyleEngine.Create(Document, TGURL.Create(SV('about:blank')), TMediaValuesData.Create(800, 600));
  Engine.Obj.UpdateActiveStyle;
  Engine.Obj.RecalcStyle(True);
  EXPECT_DOUBLE_EQ(20, StyleOf(Document.DocumentElement).FontSize);
end;

procedure RegisterTests;
begin
  TEST('StyleEngineTest', 'Cascade', StyleEngineTest_Cascade);
  TEST('StyleEngineTest', 'Elements', StyleEngineTest_Elements);
  TEST('StyleEngineTest', 'Quirks', StyleEngineTest_Quirks);
  TEST('StyleEngineTest', 'Declarations', StyleEngineTest_Declarations);
  TEST('StyleEngineTest', 'RootFontSizeInPercent', StyleEngineTest_RootFontSizeInPercent);
end;

end.
