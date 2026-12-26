{ page_boxes - lays out pages and says where each element is, to be compared with Chromium by tools/layout.py:
    page_boxes ROOT LIST FONTS AHEM PAGE...
  ROOT is the folder that the addresses in the pages begin at. LIST is tests/fonts.txt, FONTS the folder with those
  fonts, and AHEM the file of the font Ahem, for pages that ask for one that is not there. PAGE is within ROOT. After a
  line with # and the page there is one for each element: tag, id, x, y, width and height, as JSON. Copyright (c) 2026
  telperion2025. BSD licence, see LICENSE. }
program page_boxes;

{$mode delphi}{$H+}

uses
  SysUtils, Classes, blaise.platform, base.containers.span, base.strings.string_view, url.gurl, blink.text_encoding,
  blink.text_resource_decoder,
  blink.heap, blink.atomic_string, blink.hash_map, blink.font_cache, skia.font_manager, blink.dom,
  blink.html_document_parser, blink.media_values, blink.style_engine, blink.layout_object, blink.layout_tree_builder,
  blink.layout_unit, blink.writing_mode, blink.layout_style, blink.layout_geometry, blink.layout_result,
  blink.block_node, blink.table_types;

const
  kWidth = 800;
  kHeight = 600;

type
  TBounds = record
    Left, Top, Right, Bottom: Single;
    { more than a line or a point }
    HasArea: Boolean;
  end;

  TPage = class
  private
    FEngine: TPersistent<TStyleEngine>;
    FDocument: TPersistent<TDocument>;
    FView: TPersistent<TLayoutView>;
    FBuilder: TLayoutTreeBuilder;
    FEncoding: TTextEncoding;
    FBounds: THashMap<TLayoutObject, TBounds>;
    function LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
    function LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
    function LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
    procedure AddRect(Box: TLayoutObject; const Offset: TPhysicalOffset; const Size: TPhysicalSize);
    procedure AddRectOfItem(Item: TFragmentItem; const Offset: TPhysicalOffset);
    procedure AddColumns(Table: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure AddFragment(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure Write_(Element: TElement);
  public
    constructor Create(const Name: string);
    destructor Destroy; override;
    procedure Print;
  end;

var
  Root: string;
  { with PAGE_ITEMS=1 in the environment what is in the lines is printed too }
  PrintsItems: Boolean;

function ReadFile(const Name: RawByteString): TBytes;
var
  Text: RawByteString;
begin
  Result := nil;
  if not PlatformFile(Name, 100 * 1024 * 1024, Text) then
    Exit;
  SetLength(Result, Length(Text));
  if Text <> '' then
    Move(Text[1], Result[0], Length(Text));
end;

{ as short as JavaScript writes a number }
function Number(Value: Double): string;
var
  Settings: TFormatSettings;
  Digits: LongInt;
begin
  Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  for Digits := 1 to 17 do
  begin
    Result := FloatToStrF(Value, ffGeneral, Digits, 0, Settings);
    if StrToFloat(Result, Settings) = Value then
      Exit(FloatToStrF(Value, ffFixed, 18, 6, Settings));
  end;
end;

{ TPage }

constructor TPage.Create(const Name: string);
var
  PageResult: TPersistent<TLayoutResult>;
  Text: RawByteString;
  Decoder: TTextResourceDecoder;
begin
  if not PlatformFile(Root + '/' + Name, 100 * 1024 * 1024, Text) then
    raise Exception.Create('cannot read ' + Name);
  Decoder := TTextResourceDecoder.Create(TResourceContentType.kHTML, Latin1Encoding);
  FDocument.Obj := ParseHTMLDocument(Decoder.Decode(AsByteSpan(Text)));
  FEncoding := Decoder.Encoding;
  FEngine.Obj := TStyleEngine.Create(FDocument.Obj, TGURL.Create(SV('http://page.test/' + Name)),
    TMediaValuesData.Create(kWidth, kHeight));
  FEngine.Obj.OnLoadStyleSheet := LoadStyleSheet;
  FEngine.Obj.FontSelector.Loader.OnLoadFont := LoadFont;
  FEngine.Obj.Images.OnLoadImage := LoadImage;
  FEngine.Obj.UpdateActiveStyle;
  FEngine.Obj.RecalcStyle;
  { which fonts it takes is known only once there are letters to be drawn }
  repeat
    if FBuilder <> nil then
    begin
      FEngine.Obj.FontSelector.Loader.LoadWaiting;
      FEngine.Obj.RecalcStyle;
      FBuilder.Free;
    end;
    FBuilder := TLayoutTreeBuilder.Create(FEngine.Obj);
    FBuilder.IncludingHiddenContent := True;
    FView.Obj := FBuilder.Build(FDocument.Obj);
    PageResult.Obj := LayoutPage(FView.Obj);
  until not FEngine.Obj.FontSelector.Loader.HasWaiting;
  AddFragment(PageResult.Obj.Box, Default(TPhysicalOffset));
end;

destructor TPage.Destroy;
begin
  FBuilder.Free;
  inherited;
end;

function TPage.LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
begin
  Data := ReadFile(Root + Url.Path);
  if (Data = nil) and (ExtractFileName(Url.Path) = 'Ahem.ttf') then
    Data := ReadFile(ParamStr(4));
  Result := Data <> nil;
end;

function TPage.LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
begin
  Data := ReadFile(Root + Url.Path);
  Result := Data <> nil;
end;

function TPage.LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
var
  Bytes: RawByteString;
  Decoder: TTextResourceDecoder;
begin
  Result := PlatformFile(Root + Url.Path, 100 * 1024 * 1024, Bytes);
  if not Result then
    Exit;
  { one that does not say in what it is written is written as the page }
  Decoder := TTextResourceDecoder.Create(TResourceContentType.kCSS, FEncoding);
  Text := Decoder.Decode(AsByteSpan(Bytes));
end;

procedure TPage.AddRect(Box: TLayoutObject; const Offset: TPhysicalOffset; const Size: TPhysicalSize);
var
  New, Old: TBounds;
  Entry: THashMap<TLayoutObject, TBounds>.PEntry;
begin
  New.Left := Offset.Left.ToFloat;
  New.Top := Offset.Top.ToFloat;
  New.Right := New.Left + Size.Width.ToFloat;
  New.Bottom := New.Top + Size.Height.ToFloat;
  New.HasArea := (Size.Width > 0) and (Size.Height > 0);
  Entry := FBounds.Find(Box);
  if Entry <> nil then
  begin
    { those without any area count only if there is no other, and then only the last }
    Old := Entry.Value;
    if Old.HasArea and not New.HasArea then
      Exit;
    if Old.HasArea and New.HasArea then
    begin
      if Old.Left < New.Left then New.Left := Old.Left;
      if Old.Top < New.Top then New.Top := Old.Top;
      if Old.Right > New.Right then New.Right := Old.Right;
      if Old.Bottom > New.Bottom then New.Bottom := Old.Bottom;
    end;
  end;
  FBounds.Set_(Box, New);
end;

procedure PrintItem(Item: TFragmentItem; Items: TFragmentItems);
const
  kNames: array[TFragmentItemType] of string = ('text', 'line', 'box');
begin
  Write('  ', kNames[Item.ItemType], ' ', Number(Item.Rect.Left.ToFloat), ',', Number(Item.Rect.Top.ToFloat), ' ',
    Number(Item.Rect.Width.ToFloat), 'x', Number(Item.Rect.Height.ToFloat));
  if Item.ItemType = TFragmentItemType.kText then
    if Item.IsGeneratedText then
      Write(' "', UTF8Encode(Item.GeneratedText), '"')
    else
      Write(' "', UTF8Encode(Copy(Items.TextContent, Item.StartOffset + 1, Item.EndOffset - Item.StartOffset)), '"');
  WriteLn;
end;

{ an inline that is not drawn is where its content is }
procedure TPage.AddRectOfItem(Item: TFragmentItem; const Offset: TPhysicalOffset);
var
  Box: TLayoutObject;
begin
  if Item.LayoutObject.IsFloatingOrOutOfFlow or Item.LayoutObject.IsListMarker then
    Exit;
  Box := Item.LayoutObject.Parent;
  while (Box <> nil) and Box.IsLayoutInline and not TLayoutInline(Box).ShouldCreateBoxFragment do
  begin
    AddRect(Box, Offset + Item.Rect.Offset, Item.Rect.Size);
    Box := Box.Parent;
  end;
end;

{ columns have no fragment: they are as high as all sections. One that there is no room for is in the corner of the
  table or of its group }
procedure TPage.AddColumns(Table: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  Mode: TWritingDirectionMode;
  Converter: TWritingModeConverter;
  Data: TTableFragmentData;
  Sections: TLogicalRect;
  Before: TLayoutUnit;
  I: SizeInt;
  Child: TLayoutObject;

  procedure Add(Column: TLayoutObject; const Corner: TPhysicalOffset);
  var
    Rect, High_: TLogicalRect;
    Physical: TPhysicalRect;
    I: SizeInt;
  begin
    Physical := TPhysicalRect.Create(Corner, Default(TPhysicalSize));
    for I := 0 to High(Data.ColumnGeometries) do
      if Data.ColumnGeometries[I].Column = Column then
      begin
        Rect := TLogicalRect.Create(Before + Data.ColumnGeometries[I].InlineOffset, LayoutUnit(0),
          Data.ColumnGeometries[I].InlineSize, LayoutUnit(0));
        High_ := Sections;
        High_.Offset.InlineOffset := Rect.Offset.InlineOffset;
        High_.Size.InlineSize := Rect.Size.InlineSize;
        Rect.Unite(High_);
        Physical := Converter.ToPhysical(Rect);
        Physical.Offset := Physical.Offset + Offset;
      end;
    AddRect(Column, Physical.Offset, Physical.Size);
    Column := Column.FirstChild;
    while Column <> nil do
    begin
      Add(Column, Physical.Offset);
      Column := Column.NextSibling;
    end;
  end;

begin
  Mode := Table.Style.GetWritingDirection;
  Converter := TWritingModeConverter.Create(Mode, Table.Size);
  Data := Table.TableData as TTableFragmentData;
  Sections := Default(TLogicalRect);
  for I := 0 to High(Table.Children) do
    if Table.Children[I].Fragment.LayoutObject.IsTableSection then
      Sections.Unite(Converter.ToLogical(TPhysicalRect.Create(Table.Children[I].Offset,
        Table.Children[I].Fragment.Size)));
  Before := ToLogicalStrut(Table.Border + Table.Padding, Mode).InlineStart + Table.Style.TableBorderSpacing.InlineSize;
  Child := Table.LayoutObject.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTableColumn then
      Add(Child, Offset);
    Child := Child.NextSibling;
  end;
end;

procedure TPage.AddFragment(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  I: SizeInt;
  Item: TFragmentItem;
begin
  AddRect(Fragment.LayoutObject, Offset, Fragment.Size);
  if Fragment.IsTable then
    AddColumns(Fragment, Offset);
  for I := 0 to High(Fragment.Children) do
    if Fragment.Children[I].Fragment.IsBox then
      AddFragment(TPhysicalBoxFragment(Fragment.Children[I].Fragment), Offset + Fragment.Children[I].Offset);
  if Fragment.Items = nil then
    Exit;
  for I := 0 to High(Fragment.Items.Items) do
  begin
    Item := Fragment.Items.Items[I];
    if PrintsItems then
      PrintItem(Item, Fragment.Items);
    if Item.ItemType = TFragmentItemType.kLine then
      Continue;
    if (Item.Box <> nil) and Item.LayoutObject.IsBox then
      AddFragment(Item.Box, Offset + Item.Rect.Offset)
    else
      AddRect(Item.LayoutObject, Offset + Item.Rect.Offset, Item.Rect.Size);
    AddRectOfItem(Item, Offset);
  end;
end;

procedure TPage.Write_(Element: TElement);
var
  Entry: THashMap<TLayoutObject, TBounds>.PEntry;
  Bounds: TBounds;
  Box: TLayoutObject;
begin
  Bounds := Default(TBounds);
  Box := LayoutObjectOf(Element);
  if Box <> nil then
  begin
    Entry := FBounds.Find(Box);
    if Entry <> nil then
      Bounds := Entry.Value
    else if Box.IsLayoutInline then
    begin
      { an empty one is in the corner of what it is in }
      Entry := FBounds.Find(Box.ContainingBlock);
      if Entry <> nil then
      begin
        Bounds := Entry.Value;
        Bounds.Right := Bounds.Left;
        Bounds.Bottom := Bounds.Top;
      end;
    end;
  end;
  WriteLn('["', UTF8Encode(Element.LocalName.Text), '", "',
    UTF8Encode(StringReplace(Element.GetIdAttribute.Text, '"', '\"', [rfReplaceAll])), '", ', Number(Bounds.Left), ', ',
    Number(Bounds.Top), ', ', Number(Double(Bounds.Right) - Bounds.Left), ', ',
    Number(Double(Bounds.Bottom) - Bounds.Top), ']');
end;

procedure TPage.Print;
var
  Node: TNode;
  IsWithin: Boolean;
begin
  IsWithin := False;
  Node := FDocument.Obj;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      IsWithin := IsWithin or (TElement(Node).LocalName.Text = 'body');
      if IsWithin then
        Write_(TElement(Node));
    end;
    Node := NextElement(Node);
  end;
end;

procedure PrepareFonts;
var
  Manager: TSkFontManager;
  Lines: TStringList;
  Fields: TStringArray;
  I: LongInt;
begin
  Manager := TSkFontManager.Create(ReadFile);
  Lines := TStringList.Create;
  Lines.LoadFromFile(ParamStr(2));
  for I := 0 to Lines.Count - 1 do
  begin
    Fields := Lines[I].Split([#9]);
    if Length(Fields) < 3 then
      Continue;
    if Fields[0] = 'font' then
      Manager.AddFile(ParamStr(3) + '/' + Fields[1])
    else if Fields[0] = 'alias' then
      Manager.AddAlias(UnicodeString(Fields[1]), UnicodeString(Fields[2]));
  end;
  Lines.Free;
  FontCache.FontManager := Manager;
  FontCache.SystemFontFamily := TAtomicString.Create('sans');
end;

var
  Page: TPage;
  I: LongInt;
begin
  Root := ParamStr(1);
  PrintsItems := GetEnvironmentVariable('PAGE_ITEMS') <> '';
  PrepareFonts;
  for I := 5 to ParamCount do
  begin
    WriteLn('# ', ParamStr(I));
    try
      Page := TPage.Create(ParamStr(I));
      Page.Print;
      Page.Free;
    except
      on E: Exception do
      begin
        WriteLn('failed: ', E.ClassName, ': ', E.Message);
        if GetEnvironmentVariable('BLAISE_TRACE') <> '' then
          DumpExceptionBackTrace(Output);
      end;
    end;
    Flush(Output);
  end;
end.
