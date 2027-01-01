{ page_boxes - lays out pages and says where each element is, to be compared with Chromium by tools/layout.py:
    page_boxes ROOT LIST FONTS AHEM PAGE...
  ROOT is the folder that the addresses in the pages begin at. LIST is tests/fonts.txt, FONTS the folder with those
  fonts, and AHEM the file of the font Ahem, for pages that ask for one that is not there. PAGE is within ROOT. After a
  line with # and the page there is one for each element: tag, id, x, y, width and height, as JSON. Copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
program page_boxes;

{$mode delphi}{$H+}

uses
  SysUtils, blaise.platform, gfx.geometry, gfx.transform, blink.hash_map, blink.dom, blink.layout_object,
  blink.layout_unit, blink.writing_mode, blink.layout_style, blink.layout_geometry, blink.layout_result,
  blink.paint_layer, blink.qualified_name, blink.sticky_position, blink.paint_property_builder,
  blink.paint_property_nodes, blink.svg_layout_data, blink.table_types, loaded_page;

type
  { as numbers with 32 bits, since Chromium compares them so }
  TBounds = record
    Left, Top, Right, Bottom: Single;
    { more than a line or a point }
    HasArea: Boolean;
  end;

  TPage = class(TLoadedPage)
  private
    { the place of each box, from all its pieces }
    FBounds: THashMap<TLayoutObject, TBounds>;
    FTrees: TPropertyTrees;
    FLayers: TPaintLayerTree;
    { of the box that is being gone through: from it to the page, with all transforms. Unlike when it is drawn nothing
      is moved to whole pixels }
    FMatrix: TTransform;
    FOffset: TPhysicalOffset;
    { Rect as it is seen, with all transforms }
    function Shown(const Rect: TPhysicalRect): TRectF;
    procedure AddRect(Box: TLayoutObject; const Offset: TPhysicalOffset; const Size: TPhysicalSize);
    procedure AddRectOfItem(Item: TFragmentItem; const Offset: TPhysicalOffset);
    procedure AddColumns(Table: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    { what is in an svg. Matrix is from there to the page }
    procedure AddSVG(Parent: TLayoutObject; const Matrix: TTransform);
    procedure AddBounds(Box: TLayoutObject; const Rect: TRectF; HasArea: Boolean);
    procedure AddFragment(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure AddItems(Items: TFragmentItems; const Offset: TPhysicalOffset);
    procedure Write_(Element: TElement);
  public
    constructor Create(const Name: string);
    destructor Destroy; override;
    procedure Print;
  end;

var
  { with PAGE_ITEMS=1 in the environment what is in the lines is printed too }
  PrintsItems: Boolean;

{ as short as JavaScript writes a number }
function Number(Value: Double): string;
var
  Settings: TFormatSettings;
  Digits: LongInt;
begin
  Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  { as few digits as give the same number again }
  for Digits := 1 to 17 do
  begin
    Result := FloatToStrF(Value, ffGeneral, Digits, 0, Settings);
    if StrToFloat(Result, Settings) = Value then
      Exit(FloatToStrF(Value, ffFixed, 18, 6, Settings));
  end;
end;

{ TPage }

constructor TPage.Create(const Name: string);
begin
  inherited;
  { from here on the page is laid out, and only the places are looked for }
  FTrees := TPropertyTrees.Create;
  FLayers := TPaintLayerTree.Create(FView.Obj, FResult.Obj.Box);
  BuildPaintProperties(FView.Obj, FEngine.Obj.Images, FTrees);
  AddFragment(FResult.Obj.Box, Default(TPhysicalOffset));
end;

destructor TPage.Destroy;
begin
  FLayers.Free;
  FTrees.Free;
  inherited;
end;

{ how a box with its corner at PaintOffset is moved from Source to Destination, seen from that corner. What the
  perspective of the box around it does to it is not counted }
function MatrixBetween(Source, Destination: TTransformNode; const PaintOffset: TPhysicalOffset): TTransform;
var
  Middle: TTransform;
begin
  Result := TTransform.Translation(0, 0);
  if (Source = Destination) or not SourceToDestinationProjection(Source, Destination, Middle) then
    Exit;
  Result.Translate(-PaintOffset.Left.ToFloat, -PaintOffset.Top.ToFloat);
  Result.PreConcat(Middle);
  Result.Translate(PaintOffset.Left.ToFloat, PaintOffset.Top.ToFloat);
end;

{ seen from the corner of the box that FMatrix is for }
function TPage.Shown(const Rect: TPhysicalRect): TRectF;
begin
  Result := TPhysicalRect.Create(Rect.Offset - FOffset, Rect.Size).ToRectF;
  Result := FMatrix.MapRect(Result);
end;

procedure TPage.AddRect(Box: TLayoutObject; const Offset: TPhysicalOffset; const Size: TPhysicalSize);
begin
  AddBounds(Box, Shown(TPhysicalRect.Create(Offset, Size)), (Size.Width > 0) and (Size.Height > 0));
end;

{ a box can have several pieces, and the place is around all of them }
procedure TPage.AddBounds(Box: TLayoutObject; const Rect: TRectF; HasArea: Boolean);
var
  New, Old: TBounds;
  Entry: THashMap<TLayoutObject, TBounds>.PEntry;
begin
  New.Left := Rect.X;
  New.Top := Rect.Y;
  New.Right := Rect.X + Rect.Width;
  New.Bottom := Rect.Y + Rect.Height;
  New.HasArea := HasArea;
  Entry := FBounds.Find(Box);
  if Entry <> nil then
  begin
    { those without any area count only if there is no other, and then only the last }
    Old := Entry.Value;
    if Old.HasArea and not New.HasArea then
      Exit;
    if Old.HasArea and New.HasArea then
    begin
      { the smallest rectangle around both }
      if Old.Left < New.Left then New.Left := Old.Left;
      if Old.Top < New.Top then New.Top := Old.Top;
      if Old.Right > New.Right then New.Right := Old.Right;
      if Old.Bottom > New.Bottom then New.Bottom := Old.Bottom;
    end;
  end;
  FBounds.Set_(Box, New);
end;

{ what is in a line, for looking for mistakes }
procedure PrintItem(Item: TFragmentItem; Items: TFragmentItems);
const
  kNames: array[TFragmentItemType] of string = ('text', 'line', 'box');
begin
  { what it is, where it is, and how large }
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
  { those lie elsewhere }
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

  { one column, or a group of them }
  procedure Add(Column: TLayoutObject; const Corner: TPhysicalOffset);
  var
    Rect, High_: TLogicalRect;
    Physical: TPhysicalRect;
    I: SizeInt;
  begin
    Physical := TPhysicalRect.Create(Corner, Default(TPhysicalSize));
    { a group has a place only through its columns }
    for I := 0 to High(Data.ColumnGeometries) do
      if Data.ColumnGeometries[I].Column = Column then
      begin
        Rect := TLogicalRect.Create(Before + Data.ColumnGeometries[I].InlineOffset, LayoutUnit(0),
          Data.ColumnGeometries[I].InlineSize, LayoutUnit(0));
        { as high as all rows }
        High_ := Sections;
        High_.Offset.InlineOffset := Rect.Offset.InlineOffset;
        High_.Size.InlineSize := Rect.Size.InlineSize;
        Rect.Unite(High_);
        Physical := Converter.ToPhysical(Rect);
        Physical.Offset := Physical.Offset + Offset;
      end;
    AddRect(Column, Physical.Offset, Physical.Size);
    { the columns in a group }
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
  { around all groups of rows }
  Sections := Default(TLogicalRect);
  for I := 0 to High(Table.Children) do
    if Table.Children[I].Fragment.LayoutObject.IsTableSection then
      Sections.Unite(Converter.ToLogical(TPhysicalRect.Create(Table.Children[I].Offset,
        Table.Children[I].Fragment.Size)));
  { the first column begins after the border and one space }
  Before := ToLogicalStrut(Table.Border + Table.Padding, Mode).InlineStart + Table.Style.TableBorderSpacing.InlineSize;
  Child := Table.LayoutObject.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTableColumn then
      Add(Child, Offset);
    Child := Child.NextSibling;
  end;
end;

procedure TPage.AddSVG(Parent: TLayoutObject; const Matrix: TTransform);
var
  Child: TLayoutObject;
  ToPage, Outer: TTransform;
  OuterOffset: TPhysicalOffset;
begin
  Child := Parent.FirstChild;
  while Child <> nil do
  begin
    if (Child.SVG <> nil) and not Child.SVG.IsHidden then
    begin
      ToPage := Matrix * Child.SVG.ToParent.ToTransform;
      case Child.SVG.Kind of
        { a page within a picture, which begins anew }
        TSVGKind.kForeignObject:
          if Child.SVG.Content <> nil then
          begin
            Outer := FMatrix;
            OuterOffset := FOffset;
            FMatrix := ToPage;
            FOffset := Default(TPhysicalOffset);
            AddFragment(TPhysicalBoxFragment(Child.SVG.Content), Child.SVG.Location);
            FMatrix := Outer;
            FOffset := OuterOffset;
          end;
        { text in pictures is not asked for }
        TSVGKind.kInline, TSVGKind.kInlineText: ;
      else
        AddBounds(Child, ToPage.MapRect(Child.SVG.ObjectBox), not Child.SVG.ObjectBox.IsEmpty);
        if Child.SVG.IsContainer then
          AddSVG(Child, ToPage);
      end;
    end;
    Child := Child.NextSibling;
  end;
end;

{ a box, and all that is in it }
procedure TPage.AddFragment(Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
var
  I: SizeInt;
  Paint: TObjectPaint;
  Outer: TTransform;
  OuterOffset, Moved: TPhysicalOffset;
begin
  { kept, as the boxes beside it need them again }
  Outer := FMatrix;
  OuterOffset := FOffset;
  FMatrix.Translate((Offset.Left - FOffset.Left).ToFloat, (Offset.Top - FOffset.Top).ToFloat);
  FOffset := Offset;
  Paint := PaintOf(Fragment.LayoutObject);
  { moved, so that it stays in the window }
  if (Paint <> nil) and HasStickyPosition(Fragment.Style) then
  begin
    Moved := ComputeStickyOffset(Fragment.LayoutObject);
    FMatrix.Translate(Moved.Left.ToFloat, Moved.Top.ToFloat);
  end;
  { its own transform comes after its place }
  if Paint <> nil then
    FMatrix.PreConcat(MatrixBetween(Paint.State.Transform, Paint.TransformBefore, Paint.PaintOffset));
  AddRect(Fragment.LayoutObject, Offset, Fragment.Size);
  if (Fragment.LayoutObject.SVG <> nil) and (Fragment.LayoutObject.SVG.Kind = TSVGKind.kRoot) then
    AddSVG(Fragment.LayoutObject, FMatrix * Fragment.LayoutObject.SVG.ToParent.ToTransform);
  { the columns are not among what is in it }
  if Fragment.IsTable then
    AddColumns(Fragment, Offset);
  for I := 0 to High(Fragment.Children) do
    if Fragment.Children[I].Fragment.IsBox then
      AddFragment(TPhysicalBoxFragment(Fragment.Children[I].Fragment), Offset + Fragment.Children[I].Offset);
  { lines of text }
  if Fragment.Items <> nil then
    AddItems(Fragment.Items, Offset);
  FMatrix := Outer;
  FOffset := OuterOffset;
end;

{ how far the inlines around Box, up to the box with its lines, have been moved because they stick to something }
function StickyOffsetOfInlines(Box: TLayoutObject): TPhysicalOffset;
begin
  Result := Default(TPhysicalOffset);
  if not Box.IsLayoutInline then
    Box := Box.Parent;
  while (Box <> nil) and Box.IsLayoutInline do
  begin
    if HasStickyPosition(Box.Style) then
      Result := Result + ComputeStickyOffset(Box);
    Box := Box.Parent;
  end;
end;

procedure TPage.AddItems(Items: TFragmentItems; const Offset: TPhysicalOffset);
var
  I: SizeInt;
  Item: TFragmentItem;
  Moved: TPhysicalOffset;
begin
  for I := 0 to High(Items.Items) do
  begin
    Item := Items.Items[I];
    if PrintsItems then
      PrintItem(Item, Items);
    { a line itself is no element }
    if Item.ItemType = TFragmentItemType.kLine then
      Continue;
    Moved := Offset + StickyOffsetOfInlines(Item.LayoutObject);
    { a box in the line, as an inline-block }
    if (Item.Box <> nil) and Item.LayoutObject.IsBox then
      AddFragment(Item.Box, Moved + Item.Rect.Offset)
    else
      AddRect(Item.LayoutObject, Moved + Item.Rect.Offset, Item.Rect.Size);
    AddRectOfItem(Item, Moved);
  end;
end;

{ one line of the result }
procedure TPage.Write_(Element: TElement);
var
  Entry: THashMap<TLayoutObject, TBounds>.PEntry;
  Bounds: TBounds;
  Box: TLayoutObject;
begin
  Bounds := Default(TBounds);
  Box := LayoutObjectOf(Element);
  { Chromium has no box for a wbr that a page could ask for }
  if (Box <> nil) and not Element.HasTagName(kWbrTag) then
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

{ all elements from the body on }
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

var
  Page: TPage;
  I: LongInt;
begin
  PageRoot := ParamStr(1);
  AhemFile := ParamStr(4);
  { more than places, to look for mistakes }
  PrintsItems := GetEnvironmentVariable('PAGE_ITEMS') <> '';
  PrepareFonts(ParamStr(2), ParamStr(3));
  for I := 5 to ParamCount do
  begin
    WriteLn('# ', ParamStr(I));
    { one page that fails must not stop the others }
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
    { so that it can be seen how far it has come }
    Flush(Output);
  end;
end.
