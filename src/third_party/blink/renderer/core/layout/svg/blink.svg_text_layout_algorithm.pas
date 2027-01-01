{ blink.svg_text_layout_algorithm - gives the letters of a text in an svg their places, after they were laid out as one
  line. After Chromium 150's third_party/blink/renderer/core/layout/svg/svg_text_layout_algorithm.* and
  layout_svg_text_path.*, and those parts of core/layout/inline/fragment_item.cc that turn and stretch letters.
  Copyright 2020-2021 The Chromium Authors, 2006 Apple Inc., Nikolas Zimmermann, Research In Motion Limited.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE; what is of textPath LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - The size that all of it takes is not given back, since nobody asks for it. }
unit blink.svg_text_layout_algorithm;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, blink.affine_transform, blink.layout_geometry, blink.layout_result, blink.inline_item,
  blink.writing_mode;

{ Offsets are in the line, as it is before Items got places in the box }
procedure PlaceSVGText(Data: TInlineNodeData; Mode: TWritingMode; const Items: TArray<TFragmentItem>;
  const Offsets: TArray<TLogicalOffset>; Count: LongInt);

{ --- of a piece of text that has its place }

{ how a piece is turned and stretched when it is drawn, in the size that it is shaped in }
function SVGTransformForPaint(Item: TFragmentItem): TAffineTransform;
{ the same without stretching: the rectangle of it is that of the stretched piece }
function SVGTransformForBoundingBox(Item: TFragmentItem): TAffineTransform;
function SVGScalingFactorOf(Item: TFragmentItem): Single;
{ in the units of the text }
function ObjectBoxOfSVGText(Item: TFragmentItem): TRectF;

implementation

uses
  Math, libm.singles, skia.path, skia.path_measure, skia.rect, blink.css_primitive_value, blink.css_unit_type,
  blink.css_value_keywords, blink.dom, blink.embedded_content, blink.font_metrics, blink.layout_object,
  blink.layout_style, blink.layout_unit, blink.math_functions, blink.qualified_name, blink.simple_font_data,
  blink.svg_layout, blink.svg_length, blink.svg_parser_utilities, blink.svg_path, blink.svg_text_data,
  blink.svg_text_layout_attributes_builder, blink.text_direction;

type
  Kw = TCSSValueID;

  { of a character, at first where the line has it }
  TCharacterInfo = record
    X, Y: Single;
    HasRotate: Boolean;
    { with an angle that rotate gives, or the path }
    Rotate: Single;
    { it does not begin a piece }
    IsMiddle: Boolean;
    IsHidden: Boolean;
    IsAnchoredChunk: Boolean;
    { text-anchor counts from it on }
    IsTextLengthResolved: Boolean;
    { textLength of an element within was applied already }
    IsInTextPath: Boolean;
    { how far textLength has moved it }
    TextLengthShiftX, TextLengthShiftY: Single;
    { beside the path }
    BaselineShift: Single;
    { how much room it takes in the line }
    InlineSize: Single;
    { how much its letters are stretched }
    LengthAdjustScale: Single;
    { the piece of text it is in }
    ItemIndex: LongInt;
  end;

  { along the path of a textPath }
  TPathPositionMapper = record
    Path: TSkPath;
    { startOffset, in the length of the path }
    PathLength, StartOffset: Single;
    { where one is after so much of the way, and in which direction }
    function PointAt(Length: Single; out Point: TPointF; out Degrees: Single): Boolean;
  end;

  { does all the work, step by step as the specification has it }
  TPlacer = record
    Data: TInlineNodeData;
    Items: TArray<TFragmentItem>;
    { how the text runs }
    IsHorizontal, IsUpward: Boolean;
    { one for each character }
    Infos: TArray<TCharacterInfo>;
    { where the characters are in the line }
    CSSPositions: TArray<TPointF>;
    Count: LongInt;
    { step 1 and 2: where the line has them, and which begin a piece }
    procedure SetFlags(const Offsets: TArray<TLogicalOffset>; ItemCount: LongInt);
    { step 4: dx and dy }
    procedure AdjustPositionsDxDy;
    { step 5: textLength }
    procedure ResolveTextLength(const Range: TSVGTextContentRange; var Starts: TArray<LongInt>);
    { step 6: x and y }
    procedure AdjustPositionsXY;
    { step 7: text-anchor }
    procedure ApplyAnchoring;
    { step 8: along paths }
    procedure PositionOnPath;
    { to the pieces }
    procedure WriteBack;
    function ScalingFactorAt(Index: LongInt): Single;
    { a text on a path begins anew there }
    function IsFirstInTextPath(Index: LongInt): Boolean;
    { along the line, from its beginning }
    function PositionOf(const Info: TCharacterInfo): Single;
    { the other way if it runs upwards }
    procedure MoveAlong(var Info: TCharacterInfo; By: Single);
  end;

{ --- pieces that have their place --- }

function SVGScalingFactorOf(Item: TFragmentItem): Single;
begin
  { without an object of an svg it is as large as it is }
  Result := 1;
  if Item.LayoutObject.SVG <> nil then
    Result := Item.LayoutObject.SVG.ScalingFactor;
end;

function TransformForLengthAdjust(Item: TFragmentItem): TAffineTransform;
var
  Scale: Single;
  IsOnPath: Boolean;
begin
  Result := TAffineTransform.Identity;
  { 1 if there is no textLength for the letters }
  Scale := Item.SVG.LengthAdjustScale;
  if Scale = 1 then
    Exit;
  { without moving where it begins }
  IsOnPath := Item.SVG.IsInTextPath and (Item.SVG.Angle <> 0);
  { only along the line, and not across }
  if Item.Style.IsHorizontalWritingMode then
  begin
    Result := TAffineTransform.Create(Scale, 0, 0, 1, 0, 0);
    { its left side stays where it is }
    if not IsOnPath then
      Result.E := Single(Item.SVG.Rect.X - Single(Scale * Item.SVG.Rect.X));
  end
  else
  begin
    Result := TAffineTransform.Create(1, 0, 0, Scale, 0, 0);
    if not IsOnPath then
      Result.F := Single(Item.SVG.Rect.Y - Single(Scale * Item.SVG.Rect.Y));
  end;
end;

{ it is turned about the middle of its baseline }
function TransformForTextPath(Item: TFragmentItem; const LengthAdjust: TAffineTransform): TAffineTransform;
var
  Font: TSimpleFontData;
  Baseline: TFontBaseline;
  X, Y: Single;
  Rect: TRectF;
begin
  Result := TAffineTransform.Identity;
  Result.Rotate(Item.SVG.Angle);
  { the baseline of its first font }
  Font := Item.Font.PrimaryFont;
  Baseline := Item.Style.GetFontBaseline;
  Rect := Item.SVG.Rect;
  X := Rect.X;
  Y := Rect.Y;
  { where the baseline is depends on the writing mode }
  case Item.Style.GetWritingMode of
    TWritingMode.kHorizontalTb:
      begin
        if Font <> nil then
          Y := Y + Font.FontMetrics.FixedAscent(Baseline).ToFloat;
        { back by half its length, so that its middle is on the point }
        Result.Translate(-Rect.Width / 2, Item.SVG.BaselineShift);
      end;
    TWritingMode.kSidewaysLr:
      begin
        if Font <> nil then
          X := X + Font.FontMetrics.FixedAscent(Baseline).ToFloat;
        Y := Rect.Bottom;
        Result.Translate(-Item.SVG.BaselineShift, Rect.Height / 2);
      end;
  else
    if Font <> nil then
      X := X + Font.FontMetrics.FixedDescent(Baseline).ToFloat;
    Result.Translate(Item.SVG.BaselineShift, -Rect.Height / 2);
  end;
  { first the letters are wider, and then all is turned }
  Result.PreConcat(LengthAdjust);
  { the point to turn about }
  Result.E := Result.E + X;
  Result.F := Result.F + Y;
  Result.Translate(-X, -Y);
end;

function SVGTransformForBoundingBox(Item: TFragmentItem): TAffineTransform;
var
  X, Y: Single;
begin
  Result := TAffineTransform.Identity;
  { most text is not turned }
  if Item.SVG.Angle = 0 then
    Exit;
  if Item.SVG.IsInTextPath then
    { it is turned about its middle }
    Exit(TransformForTextPath(Item, Result));
  { about the left end of its baseline, whichever way it runs }
  Result.Rotate(Item.SVG.Angle);
  X := Item.SVG.Rect.X;
  Y := Item.SVG.Rect.Y;
  if Item.Font.PrimaryFont <> nil then
    Y := Y + Item.Font.PrimaryFont.FontMetrics.FixedAscent.ToFloat;
  Result.E := Result.E + X;
  Result.F := Result.F + Y;
  Result.Translate(-X, -Y);
end;

function SVGTransformForPaint(Item: TFragmentItem): TAffineTransform;
begin
  if Item.SVG.IsInTextPath then
  begin
    if Item.SVG.Angle = 0 then
      Exit(TransformForLengthAdjust(Item));
    Exit(TransformForTextPath(Item, TransformForLengthAdjust(Item)));
  end;
  { rotate turns a letter about its beginning }
  Result := SVGTransformForBoundingBox(Item);
  if Item.SVG.LengthAdjustScale <> 1 then
    Result.PostConcat(TransformForLengthAdjust(Item));
end;

function ObjectBoxOfSVGText(Item: TFragmentItem): TRectF;
var
  Rect: TRectF;
begin
  { the letters themselves may stand out of their box }
  Result := TRectF.Create(0, 0, 0, 0);
  if not Item.Font.ShouldSkipDrawing then
    Result := Item.ShapeResult.ComputeInkBounds;
  { from the baseline to the upper side }
  if Item.Font.PrimaryFont <> nil then
    Result.Offset(0, Item.Font.PrimaryFont.FontMetrics.FloatAscent);
  Result.Scale(Item.SVG.LengthAdjustScale, 1);
  Rect := Item.SVG.Rect;
  case Item.Style.GetWritingMode of
    { from the line to the page }
    TWritingMode.kHorizontalTb: ;
    TWritingMode.kSidewaysLr:
      Result := TRectF.Create(Result.Y, Rect.Height - Result.Right, Result.Height, Result.Width);
  else
    Result := TRectF.Create(Rect.Width - Result.Bottom, Result.X, Result.Height, Result.Width);
  end;
  Result.Offset(Rect.X, Rect.Y);
  { at least as large as the box of the piece }
  Result.Union(Rect);
  if Item.SVG.Angle <> 0 then
    Result := SVGTransformForBoundingBox(Item).MapRect(Result);
  { in the size that the page has, and not that of the shaping }
  Result.Scale(Single(1 / SVGScalingFactorOf(Item)));
end;

{ --- the path of a textPath --- }

{ False before and behind it }
function TPathPositionMapper.PointAt(Length: Single; out Point: TPointF; out Degrees: Single): Boolean;
var
  Measure: TSkPathMeasure;
  Start, Finish: Single;
  Position, Tangent: TSkPoint;
begin
  Point := TPointF.Create(0, 0);
  Degrees := 0;
  { letters outside of the path are not drawn }
  if (Length < 0) or (Length > PathLength) then
    Exit(False);
  Result := True;
  { it is so if the path has no length at all }
  if IsNan(Length) then
    Length := 0;
  Measure.Init(Path, False);
  Start := 0;
  { the path may have several parts }
  repeat
    Finish := Start + Measure.Length;
    { it is in this part }
    if (Length <= Finish) and Measure.PosTan(Length - Start, Position, Tangent) then
    begin
      Point := TPointF.Create(Position.X, Position.Y);
      Degrees := Rad2deg(Atan2F(Tangent.Y, Tangent.X));
      Exit;
    end;
    Start := Finish;
  until not Measure.NextContour;
  { only if there is no part at all }
  Position := Path.Points[0];
  Point := TPointF.Create(Position.X, Position.Y);
end;

{ False if there is none }
function PathOf(TextPath: TLayoutObject; out Mapper: TPathPositionMapper): Boolean;
var
  Element: TElement;
  View: TLayoutView;
  Segments: TSVGPathSegments;
  Measure: TSkPathMeasure;
  Text: UnicodeString;
  Cursor: TSVGCursor;
  AuthorLength, Scale: Single;
begin
  Mapper := Default(TPathPositionMapper);
  Element := TextPath.Element;
  Segments := nil;
  Text := '';
  { the attribute path of the textPath comes first }
  ParseSVGPath(SVGAttribute(Element, kSVGPathAttr), Segments);
  if Segments <> nil then
    Mapper.Path := BuildPath(Segments);
  { without it, or with something wrong, href says which path it is }
  if (Segments = nil) or Mapper.Path.IsEmpty then
  begin
    Element := ElementOfHref(TextPath.View, HrefOfSVG(Element), View);
    { only a <path> can be named }
    if (Element = nil) or not Element.IsSVGElement or (Element.TagQName.Impl.SVGTag <> kSVGPathTag) then
      Exit(False);
    Segments := SegmentsOf(Element);
    if Segments = nil then
      Exit(False);
    Mapper.Path := BuildPath(Segments);
    if Mapper.Path.IsEmpty then
      Exit(False);
    { the path is moved by its own transform, but not by those around it }
    if Element.LayoutObject <> nil then
      Mapper.Path := Mapper.Path.Transform(TransformOfStyle(LayoutObjectOf(Element)).ToSkMatrix);
    { pathLength counts only for a path that is named }
    Text := SVGAttribute(Element, kSVGPathLengthAttr);
  end;
  { how long the path really is }
  Measure.Init(Mapper.Path, False);
  repeat
    Mapper.PathLength := Mapper.PathLength + Measure.Length;
  until not Measure.NextContour;

  Scale := 1;
  AuthorLength := -1;
  if Text <> '' then
  begin
    Cursor.Init(Text);
    { what is wrong is as 0 }
    if not Cursor.ParseNumber(AuthorLength) or not Cursor.AtEnd then
      AuthorLength := 0;
  end;
  { without pathLength }
  if AuthorLength < 0 then
    AuthorLength := Mapper.PathLength
  { the path has no length, so neither has any part of it }
  else if Mapper.PathLength = 0 then
    Scale := 0
  else if AuthorLength = 0 then
    Scale := MaxSingle
  else
    Scale := ClampToFloat(Mapper.PathLength / AuthorLength);
  { a percentage is of the length that the path says it has }
  Mapper.StartOffset := SVGAttributeLength(TextPath, TextPath.Element,
    SVGAttribute(TextPath.Element, kSVGStartOffsetAttr), TCSSNumericLiteralValue.Create(0, TUnitType.kUserUnits),
    TSVGLengthMode.kWidth, TSizeF.Create(AuthorLength, AuthorLength)) * Scale;
  Result := True;
end;

{ --- places --- }

function TPlacer.ScalingFactorAt(Index: LongInt): Single;
begin
  Result := SVGScalingFactorOf(Items[Infos[Index].ItemIndex]);
end;

function TPlacer.IsFirstInTextPath(Index: LongInt): Boolean;
var
  Range: TSVGTextContentRange;
begin
  Result := False;
  { only the beginning of a chunk can be it }
  if Infos[Index].IsAnchoredChunk then
    for Range in Data.SVG.TextPathRanges do
      if Range.First = Index then
        Exit(True);
end;

function TPlacer.PositionOf(const Info: TCharacterInfo): Single;
begin
  if IsHorizontal then
    Result := Info.X
  { upwards the numbers get smaller }
  else if IsUpward then
    Result := -Info.Y
  else
    Result := Info.Y;
end;

procedure TPlacer.MoveAlong(var Info: TCharacterInfo; By: Single);
begin
  if IsHorizontal then
    Info.X := Info.X + By
  else if IsUpward then
    Info.Y := Info.Y - By
  else
    Info.Y := Info.Y + By;
end;

{ the pieces come in the order in which they are seen, the characters in that of the text }
procedure TPlacer.SetFlags(const Offsets: TArray<TLogicalOffset>; ItemCount: LongInt);
var
  Sorted: TArray<LongInt>;
  I, J, Offset: LongInt;
  Item: TFragmentItem;
  Info: TCharacterInfo;
  Ascent: TLayoutUnit;
  Position: TPointF;

  procedure Add;
  begin
    if Count = Length(Infos) then
    begin
      SetLength(Infos, 2 * Count + 16);
      SetLength(CSSPositions, Length(Infos));
    end;
    Infos[Count] := Info;
    CSSPositions[Count] := Position;
    Inc(Count);
  end;

begin
  { sorted by where they are in the text }
  SetLength(Sorted, ItemCount);
  J := 0;
  for I := 0 to ItemCount - 1 do
    { only text with letters }
    if (Items[I].ItemType = TFragmentItemType.kText) and (Items[I].EndOffset > Items[I].StartOffset) then
    begin
      { without text from right to left they are in order already }
      Offset := J;
      while Data.IsBidiEnabled and (Offset > 0) and (Items[Sorted[Offset - 1]].StartOffset > Items[I].StartOffset) do
      begin
        Sorted[Offset] := Sorted[Offset - 1];
        Dec(Offset);
      end;
      Sorted[Offset] := I;
      Inc(J);
    end;
  for I := 0 to J - 1 do
  begin
    Item := Items[Sorted[I]];
    { the first character of each piece }
    Info := Default(TCharacterInfo);
    Info.LengthAdjustScale := 1;
    Info.ItemIndex := Sorted[I];
    { the text itself begins a chunk }
    Info.IsAnchoredChunk := Count = 0;
    Ascent := LayoutUnit(0);
    if Item.Font.PrimaryFont <> nil then
      { places are on the baseline, and not at the upper side }
      Ascent := Item.Font.PrimaryFont.FontMetrics.FixedAscent(Item.Style.GetFontBaseline);
    Ascent := Offsets[Sorted[I]].BlockOffset + Ascent;
    { the line is always as if it ran from left to right }
    if IsHorizontal then
    begin
      Position := TPointF.Create(Offsets[Sorted[I]].InlineOffset.ToFloat, Ascent.ToFloat);
      Info.InlineSize := Item.Rect.Size.Width.ToFloat;
    end
    else
    begin
      Info.InlineSize := Item.Rect.Size.Height.ToFloat;
      if IsUpward then
        Position := TPointF.Create(Ascent.ToFloat, (-Offsets[Sorted[I]].InlineOffset).ToFloat)
      else
        Position := TPointF.Create((-Ascent).ToFloat, Offsets[Sorted[I]].InlineOffset.ToFloat);
    end;
    { it is the first character of its piece }
    Add;
    Info := Default(TCharacterInfo);
    Info.LengthAdjustScale := 1;
    Info.ItemIndex := Sorted[I];
    { all others go with the first }
    Info.IsMiddle := True;
    { characters, not halves of them }
    Offset := Item.StartOffset;
    while Offset < Item.EndOffset do
    begin
      if Offset > Item.StartOffset then
        Add;
      { two halves count as one }
      if (Ord(Data.Text[Offset + 1]) and $FC00 = $D800) and (Offset + 1 < Item.EndOffset) and
        (Ord(Data.Text[Offset + 2]) and $FC00 = $DC00) then
        Inc(Offset);
      Inc(Offset);
    end;
  end;
  SetLength(Infos, Count);
  SetLength(CSSPositions, Count);
end;

procedure TPlacer.AdjustPositionsDxDy;
var
  Shift: TPointF;
  Iterator: TSVGCharacterDataIterator;
  Said: TSVGCharacterData;
  I: LongInt;
  Factor: Single;
begin
  { dx and dy add up }
  Shift := TPointF.Create(0, 0);
  Iterator.Init(Data.SVG);
  for I := 0 to Count - 1 do
  begin
    Said := Iterator.AdvanceTo(I);
    { a new place begins without the ones before }
    if (TSVGCharacterValue.kX in Said.Has) or IsFirstInTextPath(I) then
      Shift.X := 0;
    if (TSVGCharacterValue.kY in Said.Has) or IsFirstInTextPath(I) then
      Shift.Y := 0;
    Shift.X := Shift.X + Said.DX;
    Shift.Y := Shift.Y + Said.DY;
    { numbers are in the units of the svg }
    Factor := ScalingFactorAt(I);
    Infos[I].X := ClampToFloat(CSSPositions[I].X + Single(Shift.X * Factor));
    Infos[I].Y := ClampToFloat(CSSPositions[I].Y + Single(Shift.Y * Factor));
  end;
end;

{ Starts: where the parts begin that have a textLength of their own and are done already }
procedure TPlacer.ResolveTextLength(const Range: TSVGTextContentRange; var Starts: TArray<LongInt>);

  { is it one of the characters of this element? }
  function IsWithin(Index: LongInt): Boolean;
  begin
    Result := (Range.First <= Index) and (Index <= Range.Last);
  end;

  function IsStart(Index: LongInt): Boolean;
  var
    I: LongInt;
  begin
    for I := 0 to High(Starts) do
      if Starts[I] = Index then
        Exit(True);
    Result := False;
  end;

var
  Wanted, Least, Most, Delta, Shift, Scale, X, Y, PerCharacter: Single;
  I, J, K, N: LongInt;
  Visual: TArray<LongInt>;
begin
  { how long the text should be }
  Wanted := ClampToFloat(TextLengthOf(TLayoutObject(Range.LayoutObject)) * ScalingFactorAt(Range.First));
  { from where to where it goes now }
  Least := Infinity;
  Most := NegInfinity;
  for K := Range.First to Range.Last do
  begin
    { the first and the last end of any character }
    X := PositionOf(Infos[K]);
    Least := Min(Least, X);
    Most := Max(Most, Single(X + Infos[K].InlineSize));
  end;
  if Least = Infinity then
    Exit;
  { what is too much or too little }
  Delta := Wanted - Single(Most - Least);
  { the letters get wider or narrower too }
  if AdjustsGlyphs(TLayoutObject(Range.LayoutObject)) then
  begin
    if Least >= Most then
      Exit;
    Scale := Wanted / Single(Most - Least);
    for K := Range.First to Range.Last do
    begin
      { each place is stretched from the beginning on }
      X := Infos[K].X;
      Y := Infos[K].Y;
      if IsHorizontal then
        Infos[K].X := Least + Single(Single(X - Least) * Scale)
      else if IsUpward then
        Infos[K].Y := -Least + Single(Single(Y + Least) * Scale)
      else
        Infos[K].Y := Least + Single(Single(Y - Least) * Scale);
      { remembered, as x and y are put on later }
      Infos[K].TextLengthShiftX := Infos[K].TextLengthShiftX + Single(Infos[K].X - X);
      Infos[K].TextLengthShiftY := Infos[K].TextLengthShiftY + Single(Infos[K].Y - Y);
      { what was stretched for an element within stays as it is }
      if not Infos[K].IsMiddle and not Infos[K].IsTextLengthResolved then
      begin
        Infos[K].LengthAdjustScale := Scale;
        Infos[K].InlineSize := Infos[K].InlineSize * Scale;
      end;
      Infos[K].IsTextLengthResolved := True;
    end;
    Shift := Delta;
  end
  else
  begin
    { the room goes between the letters, so there is one place less }
    N := -1;
    for K := Range.First to Range.Last do
      if not Infos[K].IsMiddle and not Infos[K].IsTextLengthResolved then
        Inc(N);
    { an element within that has its own textLength counts as one letter }
    for K := 0 to High(Starts) do
      if IsWithin(Starts[K]) then
        Inc(N);
    PerCharacter := 0;
    if N <> 0 then
      { the same for each place }
      PerCharacter := Delta / N;
    Shift := 0;
    { in the order in which they are seen }
    SetLength(Visual, Range.Last - Range.First + 1);
    for I := 0 to High(Visual) do
    begin
      J := I;
      while Data.IsBidiEnabled and (J > 0) and
        (Infos[Visual[J - 1]].ItemIndex > Infos[Range.First + I].ItemIndex) do
      begin
        Visual[J] := Visual[J - 1];
        Dec(J);
      end;
      Visual[J] := Range.First + I;
    end;
    { each one is moved by all the room before it }
    for K in Visual do
    begin
      MoveAlong(Infos[K], Shift);
      if IsHorizontal then
        Infos[K].TextLengthShiftX := Infos[K].TextLengthShiftX + Shift
      else if IsUpward then
        Infos[K].TextLengthShiftY := Infos[K].TextLengthShiftY - Shift
      else
        Infos[K].TextLengthShiftY := Infos[K].TextLengthShiftY + Shift;
      { there is room behind this one }
      if not Infos[K].IsMiddle and (IsStart(K) or not Infos[K].IsTextLengthResolved) then
        Shift := Shift + PerCharacter;
      Infos[K].IsTextLengthResolved := True;
    end;
  end;
  { what follows }
  for K := Range.Last + 1 to Count - 1 do
  begin
    { a new chunk is not moved by the text before it }
    if Infos[K].IsAnchoredChunk then
      Break;
    MoveAlong(Infos[K], Shift);
  end;
  { those within are now part of this one }
  for K := High(Starts) downto 0 do
    if IsWithin(Starts[K]) then
      Delete(Starts, K, 1);
  Insert(Range.First, Starts, Length(Starts));
end;

procedure TPlacer.AdjustPositionsXY;
var
  Shift: TPointF;
  Iterator: TSVGCharacterDataIterator;
  Said: TSVGCharacterData;
  I: LongInt;
  Factor: Single;
begin
  { how far the last x and y moved the text }
  Shift := TPointF.Create(0, 0);
  Iterator.Init(Data.SVG);
  for I := 0 to Count - 1 do
  begin
    Factor := ScalingFactorAt(I);
    Said := Iterator.AdvanceTo(I);
    if TSVGCharacterValue.kX in Said.Has then
    begin
      { to the place that is said, wherever dx and textLength have moved it }
      Shift.X := Single(Single(Said.X * Factor) - CSSPositions[I].X) - Infos[I].TextLengthShiftX;
      { across the line it is counted from the baseline }
      if not IsHorizontal then
        Shift.X := Shift.X + CSSPositions[I].X;
      Shift.X := ClampToFloat(Shift.X);
    end;
    if TSVGCharacterValue.kY in Said.Has then
    begin
      Shift.Y := Single(Single(Said.Y * Factor) - CSSPositions[I].Y) - Infos[I].TextLengthShiftY;
      if IsHorizontal then
        Shift.Y := Shift.Y + CSSPositions[I].Y;
      Shift.Y := ClampToFloat(Shift.Y);
    end;
    { on a path only the place along it counts }
    if IsFirstInTextPath(I) then
      if IsHorizontal then
        Shift.Y := 0
      else
        Shift.X := 0;
    { it holds for all characters after it }
    Infos[I].X := Infos[I].X + Shift.X;
    Infos[I].Y := Infos[I].Y + Shift.Y;
    { a chunk cannot begin in the middle of a piece }
    if Infos[I].IsMiddle and Infos[I].IsAnchoredChunk then
    begin
      Infos[I].IsAnchoredChunk := False;
      if I + 1 < Count then
        Infos[I + 1].IsAnchoredChunk := True;
    end;
  end;
end;

{ text-anchor, for each chunk }
procedure TPlacer.ApplyAnchoring;
var
  I, J, K: LongInt;
  Range: TSVGTextContentRange;
  Least, Most, Position, Shift: Single;
  Item: TFragmentItem;
  IsLtr: Boolean;
begin
  I := 0;
  while I < Count do
  begin
    { up to the next chunk }
    J := I + 1;
    while (J < Count) and not Infos[J].IsAnchoredChunk do
      Inc(J);
    Dec(J);
    { one in a path ends with it }
    for Range in Data.SVG.TextPathRanges do
      if (Range.First <= I) and (I <= Range.Last) then
      begin
        J := Min(J, Range.Last);
        Break;
      end;
    { from where to where the chunk goes }
    Least := Infinity;
    Most := NegInfinity;
    for K := I to J do
    begin
      Position := PositionOf(Infos[K]);
      Least := Min(Least, Position);
      Most := Max(Most, Single(Position + Infos[K].InlineSize));
    end;
    if Least <> Infinity then
    begin
      { so much to the place that x says }
      Shift := PositionOf(Infos[I]);
      Item := Items[Infos[I].ItemIndex];
      IsLtr := Item.Style.GetDirection = TTextDirection.kLtr;
      { its middle is there }
      if Item.Style.TextAnchor = Kw.kMiddle then
        Shift := Shift - Single(Single(Least + Most) / 2)
      { its end is there, which is the left side in text from right to left }
      else if (Item.Style.TextAnchor = Kw.kEnd) = IsLtr then
        Shift := Shift - Most
      else
        Shift := Shift - Least;
      for K := I to J do
        MoveAlong(Infos[K], Shift);
    end;
    I := J + 1;
  end;
end;

procedure TPlacer.PositionOnPath;
var
  RangeIndex, InPathIndex, I, J: LongInt;
  Mapper: TPathPositionMapper;
  HasPath, IsInPath, IsAfterPath: Boolean;
  End_, Point: TPointF;
  Factor, Middle, Degrees: Single;
  Info: ^TCharacterInfo;
  Ranges: TSVGTextContentRanges;
begin
  { the ranges are in the order of the text }
  Ranges := Data.SVG.TextPathRanges;
  if Ranges = nil then
    Exit;
  RangeIndex := 0;
  InPathIndex := -1;
  HasPath := False;
  IsInPath := False;
  IsAfterPath := False;
  End_ := TPointF.Create(0, 0);
  for I := 0 to Count - 1 do
  begin
    Info := @Infos[I];
    Factor := ScalingFactorAt(I);
    if (RangeIndex < Length(Ranges)) and (I >= Ranges[RangeIndex].First) and (I <= Ranges[RangeIndex].Last) then
    begin
      { the next path }
      if not IsInPath or (InPathIndex <> RangeIndex) then
        HasPath := PathOf(TLayoutObject(Ranges[RangeIndex].LayoutObject), Mapper);
      IsInPath := True;
      InPathIndex := RangeIndex;
      Info.IsInTextPath := True;
      { it goes with the first of its piece }
      if Info.IsMiddle then
      begin
        Info.X := Infos[I - 1].X;
        Info.Y := Infos[I - 1].Y;
        Info.Rotate := Infos[I - 1].Rotate;
        Info.HasRotate := Infos[I - 1].HasRotate;
      end
      { without a path the text is not drawn }
      else if not HasPath then
        Info.IsHidden := True
      else
      begin
        { the middle of the letter is on the path }
        Middle := Single(Single(PositionOf(Info^) + Single(Info.InlineSize / 2)) / Factor) + Mapper.StartOffset;
        if not Mapper.PointAt(Middle, Point, Degrees) then
          Info.IsHidden := True;
        { rotate comes on top of the angle of the path }
        if Info.HasRotate then
          Degrees := Degrees + Info.Rotate;
        { the path is made for letters that stand on it, so text in other modes is turned back }
        if IsUpward then
          Degrees := Degrees + 90
        else if not IsHorizontal then
          Degrees := Degrees - 90;
        Info.HasRotate := True;
        Info.Rotate := Degrees;
        Point := TPointF.Create(Point.X * Factor, Point.Y * Factor);
        { no angle: then its place is enough }
        if Degrees = 0 then
        begin
          if IsHorizontal then
          begin
            Info.X := Point.X - Single(Info.InlineSize / 2);
            Info.Y := Point.Y + Info.Y;
          end
          else
          begin
            Info.X := Point.X + Info.X;
            if IsUpward then
              Info.Y := Point.Y + Single(Info.InlineSize / 2)
            else
              Info.Y := Point.Y - Single(Info.InlineSize / 2);
          end;
        end
        { it is turned later, about this point }
        else
        begin
          if IsHorizontal then
            Info.BaselineShift := Info.Y
          else if IsUpward then
            Info.BaselineShift := -Info.X
          else
            Info.BaselineShift := Info.X;
          Info.X := Point.X;
          Info.Y := Point.Y;
        end;
        Info.X := ClampToFloat(Info.X);
        Info.Y := ClampToFloat(Info.Y);
      end;
    end
    else
    begin
      if IsInPath then
      begin
        { it goes on where the path ends }
        IsInPath := False;
        IsAfterPath := True;
        End_ := TPointF.Create(0, 0);
        if HasPath then
        begin
          { where the path ends }
          Mapper.PointAt(Mapper.PathLength, Point, Degrees);
          End_ := TPointF.Create(ClampToFloat(Single(Point.X * Factor) - Info.X),
            ClampToFloat(Single(Point.Y * Factor) - Info.Y));
        end
        else
        begin
          { or behind the last letter that is there }
          J := Count - 1;
          while (J >= I) and (Infos[J].IsHidden or Infos[J].IsMiddle) do
            Dec(J);
          if J >= I then
          begin
            End_ := TPointF.Create(Infos[J].X, Infos[J].Y);
            if IsHorizontal then
              End_.X := End_.X + Infos[J].InlineSize
            else if IsUpward then
              End_.Y := End_.Y - Infos[J].InlineSize
            else
              End_.Y := End_.Y + Infos[J].InlineSize;
          end;
          End_.X := End_.X - Info.X;
          End_.Y := End_.Y - Info.Y;
        end;
      end;
      { a new chunk has a place of its own }
      if Info.IsAnchoredChunk then
        IsAfterPath := False;
      if IsAfterPath then
      begin
        Info.X := Info.X + End_.X;
        Info.Y := Info.Y + End_.Y;
      end;
    end;
    { that was the last character on this path }
    if (RangeIndex < Length(Ranges)) and (I = Ranges[RangeIndex].Last) then
      Inc(RangeIndex);
  end;
end;

procedure TPlacer.WriteBack;
var
  I: LongInt;
  Item: TFragmentItem;
  Ascent, Descent, X, Y, Width, Height: Single;
  Rect: TRectF;
begin
  for I := 0 to Count - 1 do
  begin
    { a piece takes all from its first character }
    if Infos[I].IsMiddle then
      Continue;
    Item := Items[Infos[I].ItemIndex];
    Ascent := 0;
    Descent := 0;
    if Item.Font.PrimaryFont <> nil then
    begin
      Ascent := Item.Font.PrimaryFont.FontMetrics.FixedAscent(Item.Style.GetFontBaseline).ToFloat;
      Descent := Item.Font.PrimaryFont.FontMetrics.FixedDescent(Item.Style.GetFontBaseline).ToFloat;
    end;
    { from the baseline to the upper left corner }
    X := Infos[I].X;
    Y := Infos[I].Y;
    Width := Infos[I].InlineSize;
    Height := Width;
    if IsHorizontal then
    begin
      Y := Y - Ascent;
      Height := Item.Rect.Size.Height.ToFloat;
    end
    else
    begin
      Width := Item.Rect.Size.Width.ToFloat;
      if IsUpward then
      begin
        X := X - Ascent;
        Y := Y - Infos[I].InlineSize;
      end
      else
        X := X - Descent;
    end;
    Rect := TRectF.Create(ClampToFloat(X), ClampToFloat(Y), ClampToFloat(Width), ClampToFloat(Height));
    Item.SVG := TSVGTextFragment.Create;
    Item.SVG.Rect := Rect;
    Item.SVG.LengthAdjustScale := Infos[I].LengthAdjustScale;
    Item.SVG.Angle := Infos[I].Rotate;
    Item.SVG.BaselineShift := Infos[I].BaselineShift;
    Item.SVG.IsInTextPath := Infos[I].IsInTextPath;
    { the box of the piece is without the scaling of letters }
    Rect.Scale(Single(1 / SVGScalingFactorOf(Item)));
    Item.Rect := TPhysicalRect.EnclosingRect(Rect);
    { letters outside of the path }
    Item.IsHiddenForPaint := Item.IsHiddenForPaint or Infos[I].IsHidden;
  end;
end;

procedure PlaceSVGText(Data: TInlineNodeData; Mode: TWritingMode; const Items: TArray<TFragmentItem>;
  const Offsets: TArray<TLogicalOffset>; Count: LongInt);
var
  Placer: TPlacer;
  Iterator: TSVGCharacterDataIterator;
  Said: TSVGCharacterData;
  Range: TSVGTextContentRange;
  Starts: TArray<LongInt>;
  I: LongInt;
begin
  Placer := Default(TPlacer);
  Placer.Data := Data;
  Placer.Items := Items;
  Placer.IsHorizontal := IsHorizontalWritingMode(Mode);
  Placer.IsUpward := Mode = TWritingMode.kSidewaysLr;
  Placer.SetFlags(Offsets, Count);
  { the text is empty }
  if Placer.Count = 0 then
    Exit;
  Iterator.Init(Data.SVG);
  { what is said for each character, first of all }
  for I := 0 to Placer.Count - 1 do
  begin
    Said := Iterator.AdvanceTo(I);
    Placer.Infos[I].HasRotate := TSVGCharacterValue.kRotate in Said.Has;
    Placer.Infos[I].Rotate := Said.Rotate;
    if Said.IsAnchoredChunk then
      Placer.Infos[I].IsAnchoredChunk := True;
  end;
  { the steps in the order of the specification }
  Placer.AdjustPositionsDxDy;
  Starts := nil;
  { elements within come before those around them }
  for Range in Data.SVG.TextLengthRanges do
    Placer.ResolveTextLength(Range, Starts);
  Placer.AdjustPositionsXY;
  Placer.ApplyAnchoring;
  Placer.PositionOnPath;
  Placer.WriteBack;
end;

end.
