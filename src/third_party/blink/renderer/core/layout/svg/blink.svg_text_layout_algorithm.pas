{ blink.svg_text_layout_algorithm - gives the letters of a text in an svg their places, after they were laid out as one
  line. After Chromium 150's third_party/blink/renderer/core/layout/svg/svg_text_layout_algorithm.* and
  layout_svg_text_path.*, and those parts of core/layout/inline/fragment_item.cc that turn and stretch letters.
  Copyright 2020-2021 The Chromium Authors, 2006 Apple Inc., Nikolas Zimmermann, Research In Motion Limited.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE; what is of textPath LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - The size that all of it takes is not given back, since nobody asks for it. }
unit blink.svg_text_layout_algorithm;

{$mode delphi}{$H+}{$excessprecision off}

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
    Rotate: Single;
    { it does not begin a piece }
    IsMiddle: Boolean;
    IsHidden: Boolean;
    IsAnchoredChunk: Boolean;
    IsTextLengthResolved: Boolean;
    IsInTextPath: Boolean;
    TextLengthShiftX, TextLengthShiftY: Single;
    BaselineShift: Single;
    InlineSize: Single;
    LengthAdjustScale: Single;
    ItemIndex: LongInt;
  end;

  { along the path of a textPath }
  TPathPositionMapper = record
    Path: TSkPath;
    PathLength, StartOffset: Single;
    function PointAt(Length: Single; out Point: TPointF; out Degrees: Single): Boolean;
  end;

  TPlacer = record
    Data: TInlineNodeData;
    Items: TArray<TFragmentItem>;
    IsHorizontal, IsUpward: Boolean;
    Infos: TArray<TCharacterInfo>;
    { where the characters are in the line }
    CSSPositions: TArray<TPointF>;
    Count: LongInt;
    procedure SetFlags(const Offsets: TArray<TLogicalOffset>; ItemCount: LongInt);
    procedure AdjustPositionsDxDy;
    procedure ResolveTextLength(const Range: TSVGTextContentRange; var Starts: TArray<LongInt>);
    procedure AdjustPositionsXY;
    procedure ApplyAnchoring;
    procedure PositionOnPath;
    procedure WriteBack;
    function ScalingFactorAt(Index: LongInt): Single;
    function IsFirstInTextPath(Index: LongInt): Boolean;
    { along the line, from its beginning }
    function PositionOf(const Info: TCharacterInfo): Single;
    procedure MoveAlong(var Info: TCharacterInfo; By: Single);
  end;

{ --- pieces that have their place --- }

function SVGScalingFactorOf(Item: TFragmentItem): Single;
begin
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
  Scale := Item.SVG.LengthAdjustScale;
  if Scale = 1 then
    Exit;
  { without moving where it begins }
  IsOnPath := Item.SVG.IsInTextPath and (Item.SVG.Angle <> 0);
  if Item.Style.IsHorizontalWritingMode then
  begin
    Result := TAffineTransform.Create(Scale, 0, 0, 1, 0, 0);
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
  Font := Item.Font.PrimaryFont;
  Baseline := Item.Style.GetFontBaseline;
  Rect := Item.SVG.Rect;
  X := Rect.X;
  Y := Rect.Y;
  case Item.Style.GetWritingMode of
    TWritingMode.kHorizontalTb:
      begin
        if Font <> nil then
          Y := Y + Font.FontMetrics.FixedAscent(Baseline).ToFloat;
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
  Result.PreConcat(LengthAdjust);
  Result.E := Result.E + X;
  Result.F := Result.F + Y;
  Result.Translate(-X, -Y);
end;

function SVGTransformForBoundingBox(Item: TFragmentItem): TAffineTransform;
var
  X, Y: Single;
begin
  Result := TAffineTransform.Identity;
  if Item.SVG.Angle = 0 then
    Exit;
  if Item.SVG.IsInTextPath then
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
  Result := SVGTransformForBoundingBox(Item);
  if Item.SVG.LengthAdjustScale <> 1 then
    Result.PostConcat(TransformForLengthAdjust(Item));
end;

function ObjectBoxOfSVGText(Item: TFragmentItem): TRectF;
var
  Rect: TRectF;
begin
  Result := TRectF.Create(0, 0, 0, 0);
  if not Item.Font.ShouldSkipDrawing then
    Result := Item.ShapeResult.ComputeInkBounds;
  if Item.Font.PrimaryFont <> nil then
    Result.Offset(0, Item.Font.PrimaryFont.FontMetrics.FloatAscent);
  Result.Scale(Item.SVG.LengthAdjustScale, 1);
  Rect := Item.SVG.Rect;
  case Item.Style.GetWritingMode of
    TWritingMode.kHorizontalTb: ;
    TWritingMode.kSidewaysLr:
      Result := TRectF.Create(Result.Y, Rect.Height - Result.Right, Result.Height, Result.Width);
  else
    Result := TRectF.Create(Rect.Width - Result.Bottom, Result.X, Result.Height, Result.Width);
  end;
  Result.Offset(Rect.X, Rect.Y);
  Result.Union(Rect);
  if Item.SVG.Angle <> 0 then
    Result := SVGTransformForBoundingBox(Item).MapRect(Result);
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
  if (Length < 0) or (Length > PathLength) then
    Exit(False);
  Result := True;
  if IsNan(Length) then
    Length := 0;
  Measure.Init(Path, False);
  Start := 0;
  repeat
    Finish := Start + Measure.Length;
    if (Length <= Finish) and Measure.PosTan(Length - Start, Position, Tangent) then
    begin
      Point := TPointF.Create(Position.X, Position.Y);
      Degrees := Rad2deg(Atan2F(Tangent.Y, Tangent.X));
      Exit;
    end;
    Start := Finish;
  until not Measure.NextContour;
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
  ParseSVGPath(SVGAttribute(Element, kSVGPathAttr), Segments);
  if Segments <> nil then
    Mapper.Path := BuildPath(Segments);
  if (Segments = nil) or Mapper.Path.IsEmpty then
  begin
    Element := ElementOfHref(TextPath.View, HrefOfSVG(Element), View);
    if (Element = nil) or not Element.IsSVGElement or (Element.TagQName.Impl.SVGTag <> kSVGPathTag) then
      Exit(False);
    Segments := SegmentsOf(Element);
    if Segments = nil then
      Exit(False);
    Mapper.Path := BuildPath(Segments);
    if Mapper.Path.IsEmpty then
      Exit(False);
    if Element.LayoutObject <> nil then
      Mapper.Path := Mapper.Path.Transform(TransformOfStyle(LayoutObjectOf(Element)).ToSkMatrix);
    Text := SVGAttribute(Element, kSVGPathLengthAttr);
  end;
  Measure.Init(Mapper.Path, False);
  repeat
    Mapper.PathLength := Mapper.PathLength + Measure.Length;
  until not Measure.NextContour;

  Scale := 1;
  AuthorLength := -1;
  if Text <> '' then
  begin
    Cursor.Init(Text);
    if not Cursor.ParseNumber(AuthorLength) or not Cursor.AtEnd then
      AuthorLength := 0;
  end;
  if AuthorLength < 0 then
    AuthorLength := Mapper.PathLength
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
  if Infos[Index].IsAnchoredChunk then
    for Range in Data.SVG.TextPathRanges do
      if Range.First = Index then
        Exit(True);
end;

function TPlacer.PositionOf(const Info: TCharacterInfo): Single;
begin
  if IsHorizontal then
    Result := Info.X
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
  SetLength(Sorted, ItemCount);
  J := 0;
  for I := 0 to ItemCount - 1 do
    if (Items[I].ItemType = TFragmentItemType.kText) and (Items[I].EndOffset > Items[I].StartOffset) then
    begin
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
    Info := Default(TCharacterInfo);
    Info.LengthAdjustScale := 1;
    Info.ItemIndex := Sorted[I];
    Info.IsAnchoredChunk := Count = 0;
    Ascent := LayoutUnit(0);
    if Item.Font.PrimaryFont <> nil then
      Ascent := Item.Font.PrimaryFont.FontMetrics.FixedAscent(Item.Style.GetFontBaseline);
    Ascent := Offsets[Sorted[I]].BlockOffset + Ascent;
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
    Add;
    Info := Default(TCharacterInfo);
    Info.LengthAdjustScale := 1;
    Info.ItemIndex := Sorted[I];
    Info.IsMiddle := True;
    { characters, not halves of them }
    Offset := Item.StartOffset;
    while Offset < Item.EndOffset do
    begin
      if Offset > Item.StartOffset then
        Add;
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
  Shift := TPointF.Create(0, 0);
  Iterator.Init(Data.SVG);
  for I := 0 to Count - 1 do
  begin
    Said := Iterator.AdvanceTo(I);
    if (TSVGCharacterValue.kX in Said.Has) or IsFirstInTextPath(I) then
      Shift.X := 0;
    if (TSVGCharacterValue.kY in Said.Has) or IsFirstInTextPath(I) then
      Shift.Y := 0;
    Shift.X := Shift.X + Said.DX;
    Shift.Y := Shift.Y + Said.DY;
    Factor := ScalingFactorAt(I);
    Infos[I].X := ClampToFloat(CSSPositions[I].X + Single(Shift.X * Factor));
    Infos[I].Y := ClampToFloat(CSSPositions[I].Y + Single(Shift.Y * Factor));
  end;
end;

{ Starts: where the parts begin that have a textLength of their own and are done already }
procedure TPlacer.ResolveTextLength(const Range: TSVGTextContentRange; var Starts: TArray<LongInt>);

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
  Wanted := ClampToFloat(TextLengthOf(TLayoutObject(Range.LayoutObject)) * ScalingFactorAt(Range.First));
  Least := Infinity;
  Most := NegInfinity;
  for K := Range.First to Range.Last do
  begin
    X := PositionOf(Infos[K]);
    Least := Min(Least, X);
    Most := Max(Most, Single(X + Infos[K].InlineSize));
  end;
  if Least = Infinity then
    Exit;
  Delta := Wanted - Single(Most - Least);
  if AdjustsGlyphs(TLayoutObject(Range.LayoutObject)) then
  begin
    if Least >= Most then
      Exit;
    Scale := Wanted / Single(Most - Least);
    for K := Range.First to Range.Last do
    begin
      X := Infos[K].X;
      Y := Infos[K].Y;
      if IsHorizontal then
        Infos[K].X := Least + Single(Single(X - Least) * Scale)
      else if IsUpward then
        Infos[K].Y := -Least + Single(Single(Y + Least) * Scale)
      else
        Infos[K].Y := Least + Single(Single(Y - Least) * Scale);
      Infos[K].TextLengthShiftX := Infos[K].TextLengthShiftX + Single(Infos[K].X - X);
      Infos[K].TextLengthShiftY := Infos[K].TextLengthShiftY + Single(Infos[K].Y - Y);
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
    N := -1;
    for K := Range.First to Range.Last do
      if not Infos[K].IsMiddle and not Infos[K].IsTextLengthResolved then
        Inc(N);
    for K := 0 to High(Starts) do
      if IsWithin(Starts[K]) then
        Inc(N);
    PerCharacter := 0;
    if N <> 0 then
      PerCharacter := Delta / N;
    Shift := 0;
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
    for K in Visual do
    begin
      MoveAlong(Infos[K], Shift);
      if IsHorizontal then
        Infos[K].TextLengthShiftX := Infos[K].TextLengthShiftX + Shift
      else if IsUpward then
        Infos[K].TextLengthShiftY := Infos[K].TextLengthShiftY - Shift
      else
        Infos[K].TextLengthShiftY := Infos[K].TextLengthShiftY + Shift;
      if not Infos[K].IsMiddle and (IsStart(K) or not Infos[K].IsTextLengthResolved) then
        Shift := Shift + PerCharacter;
      Infos[K].IsTextLengthResolved := True;
    end;
  end;
  { what follows }
  for K := Range.Last + 1 to Count - 1 do
  begin
    if Infos[K].IsAnchoredChunk then
      Break;
    MoveAlong(Infos[K], Shift);
  end;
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
  Shift := TPointF.Create(0, 0);
  Iterator.Init(Data.SVG);
  for I := 0 to Count - 1 do
  begin
    Factor := ScalingFactorAt(I);
    Said := Iterator.AdvanceTo(I);
    if TSVGCharacterValue.kX in Said.Has then
    begin
      Shift.X := Single(Single(Said.X * Factor) - CSSPositions[I].X) - Infos[I].TextLengthShiftX;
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
    if IsFirstInTextPath(I) then
      if IsHorizontal then
        Shift.Y := 0
      else
        Shift.X := 0;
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
      Shift := PositionOf(Infos[I]);
      Item := Items[Infos[I].ItemIndex];
      IsLtr := Item.Style.GetDirection = TTextDirection.kLtr;
      if Item.Style.TextAnchor = Kw.kMiddle then
        Shift := Shift - Single(Single(Least + Most) / 2)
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
      if not IsInPath or (InPathIndex <> RangeIndex) then
        HasPath := PathOf(TLayoutObject(Ranges[RangeIndex].LayoutObject), Mapper);
      IsInPath := True;
      InPathIndex := RangeIndex;
      Info.IsInTextPath := True;
      if Info.IsMiddle then
      begin
        Info.X := Infos[I - 1].X;
        Info.Y := Infos[I - 1].Y;
        Info.Rotate := Infos[I - 1].Rotate;
        Info.HasRotate := Infos[I - 1].HasRotate;
      end
      else if not HasPath then
        Info.IsHidden := True
      else
      begin
        { the middle of the letter is on the path }
        Middle := Single(Single(PositionOf(Info^) + Single(Info.InlineSize / 2)) / Factor) + Mapper.StartOffset;
        if not Mapper.PointAt(Middle, Point, Degrees) then
          Info.IsHidden := True;
        if Info.HasRotate then
          Degrees := Degrees + Info.Rotate;
        if IsUpward then
          Degrees := Degrees + 90
        else if not IsHorizontal then
          Degrees := Degrees - 90;
        Info.HasRotate := True;
        Info.Rotate := Degrees;
        Point := TPointF.Create(Point.X * Factor, Point.Y * Factor);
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
      if Info.IsAnchoredChunk then
        IsAfterPath := False;
      if IsAfterPath then
      begin
        Info.X := Info.X + End_.X;
        Info.Y := Info.Y + End_.Y;
      end;
    end;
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
    Rect.Scale(Single(1 / SVGScalingFactorOf(Item)));
    Item.Rect := TPhysicalRect.EnclosingRect(Rect);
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
  if Placer.Count = 0 then
    Exit;
  Iterator.Init(Data.SVG);
  for I := 0 to Placer.Count - 1 do
  begin
    Said := Iterator.AdvanceTo(I);
    Placer.Infos[I].HasRotate := TSVGCharacterValue.kRotate in Said.Has;
    Placer.Infos[I].Rotate := Said.Rotate;
    if Said.IsAnchoredChunk then
      Placer.Infos[I].IsAnchoredChunk := True;
  end;
  Placer.AdjustPositionsDxDy;
  Starts := nil;
  for Range in Data.SVG.TextLengthRanges do
    Placer.ResolveTextLength(Range, Starts);
  Placer.AdjustPositionsXY;
  Placer.ApplyAnchoring;
  Placer.PositionOnPath;
  Placer.WriteBack;
end;

end.
