{ blink.nine_piece_image_grid - how border-image cuts a picture into nine pieces, and where each of them goes. After
  Chromium 150's third_party/blink/renderer/core/paint/nine_piece_image_grid.h, .cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.nine_piece_image_grid;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.box_border_painter, blink.css_value_keywords, blink.layout_geometry, blink.length;

type
  { times the width of the border, or a length }
  TBorderImageWidth = record
    IsNumber: Boolean;
    Number: Double;
    Length: TLength;
  end;

  TNinePieceValues = record
    { pixels of CSS, or a part of the picture }
    Slices: array[TBoxSide] of TLength;
    Widths: array[TBoxSide] of TBorderImageWidth;
    { kStretch, kRepeat, kRound or kSpace }
    RuleX, RuleY: TCSSValueID;
    { with the middle }
    Fill: Boolean;
  end;

  TNinePiece = record
    { it has something in the picture and a place in the box }
    IsDrawable, IsCorner: Boolean;
    { where it is taken from, and where it goes }
    Source, Dest: TRectF;
    { how much larger it gets, before it is repeated }
    ScaleX, ScaleY: Single;
    RuleX, RuleY: TCSSValueID;
  end;

  TNinePieceGrid = record
  private type
    { one side: how thick it is in the picture and in the box }
    TEdge = record
      Slice: Single;
      Width: LongInt;
      function IsDrawable: Boolean; inline;
      function Scale: Single;
    end;
  private
    FArea: TRect;
    FImageSize: TSizeF;
    FTop, FRight, FBottom, FLeft: TEdge;
    FRuleX, FRuleY: TCSSValueID;
    FZoom: Single;
    FFill: Boolean;
  public
    { SliceScale: pixels of the picture to one of CSS }
    class function Create(const Values: TNinePieceValues; const ImageSize: TSizeF; SliceScaleX, SliceScaleY,
      Zoom: Single; const Area: TRect; const Border: TPhysicalBoxStrut;
      Sides: TBoxSides = kAllSides): TNinePieceGrid; static;
    { both are counted from 0 to 2 }
    function PieceAt(Column, Row: LongInt): TNinePiece;
  end;

implementation

uses
  Math, blink.layout_unit, blink.length_functions;

type
  Kw = TCSSValueID;

function TNinePieceGrid.TEdge.IsDrawable: Boolean;
begin
  { it needs both a part of the picture and room in the box }
  Result := (Slice > 0) and (Width > 0);
end;

{ how the picture has to grow to fill the border }
function TNinePieceGrid.TEdge.Scale: Single;
begin
  if IsDrawable then
    Result := Width / Slice
  else
    Result := 1;
end;

{ negative offsets are from the other side }
function Subrect(const R: TRectF; X, Y, Width, Height: Single): TRectF;
var
  BaseX, BaseY: Single;
begin
  BaseX := R.X;
  if X < 0 then
    BaseX := R.Right;
  BaseY := R.Y;
  if Y < 0 then
    BaseY := R.Bottom;
  Result := TRectF.Create(BaseX + X, BaseY + Y, Width, Height);
end;

class function TNinePieceGrid.Create(const Values: TNinePieceValues; const ImageSize: TSizeF; SliceScaleX,
  SliceScaleY, Zoom: Single; const Area: TRect; const Border: TPhysicalBoxStrut; Sides: TBoxSides): TNinePieceGrid;
var
  Used: TPhysicalBoxStrut;
  AutoX, AutoY: Single;

  { where the picture is cut. Never more than all of it }
  function SliceOf(const Length: TLength; Scale, Most: Single): Single;
  begin
    if Length.IsFixed then
      Result := Length.Pixels * Scale
    else
      Result := FloatValueForLength(Length, Most);
    Result := TLayoutUnit.FromFloatRound(Min(Most, Result)).ToFloat;
  end;

  { how thick the border is that is drawn }
  function WidthOf(Side: TBoxSide; const BorderSide: TLayoutUnit; ImageSide: Single; Extent: LongInt): TLayoutUnit;
  begin
    { a side that is not drawn, at the end of a line }
    if not (Side in Sides) then
      Result := LayoutUnit(0)
    else if Values.Widths[Side].IsNumber then
      Result := LayoutUnit(Values.Widths[Side].Number * BorderSide.ToInt)
    { as thick as the slice of the picture itself }
    else if Values.Widths[Side].Length.IsAuto then
      Result := LayoutUnit(ImageSide)
    else
      Result := ValueForLength(Values.Widths[Side].Length, LayoutUnit(Extent));
  end;

  { they get smaller together if there is no room }
  procedure ShrinkToFit;
  var
    Factor: Single;
    Across, Down: TLayoutUnit;
  begin
    Across := Used.HorizontalSum;
    Down := Used.VerticalSum;
    { the same factor for all four, so they keep their proportions }
    Factor := 1;
    if Across > 0 then
      Factor := Min(Factor, Single(Area.Width / Across.ToFloat));
    if Down > 0 then
      Factor := Min(Factor, Single(Area.Height / Down.ToFloat));
    if Factor >= 1 then
      Exit;
    Used.Top := LayoutUnit(Single(Used.Top.ToFloat * Factor));
    Used.Right := LayoutUnit(Single(Used.Right.ToFloat * Factor));
    Used.Bottom := LayoutUnit(Single(Used.Bottom.ToFloat * Factor));
    Used.Left := LayoutUnit(Single(Used.Left.ToFloat * Factor));
  end;

  { those that touch have nothing between them }
  procedure SnapWidths(const First, Second: TLayoutUnit; Extent: LongInt; out FirstWidth, SecondWidth: LongInt);
  begin
    { rounded so that no gap of one pixel comes in between }
    if (LayoutUnit(Extent) - (First + Second)).ToFloat <= TLayoutUnit.Epsilon then
    begin
      FirstWidth := First.Round;
      SecondWidth := Extent - FirstWidth;
    end
    else
    begin
      { there is room between them, so both may be a little smaller }
      FirstWidth := First.Floor;
      SecondWidth := Second.Floor;
    end;
  end;

begin
  { first the lines in the picture, then the widths in the box }
  Result.FArea := Area;
  Result.FImageSize := ImageSize;
  Result.FRuleX := Values.RuleX;
  Result.FRuleY := Values.RuleY;
  Result.FZoom := Zoom;
  Result.FFill := Values.Fill;
  Result.FTop.Slice := SliceOf(Values.Slices[kTopSide], SliceScaleY, ImageSize.Height);
  Result.FRight.Slice := SliceOf(Values.Slices[kRightSide], SliceScaleX, ImageSize.Width);
  Result.FBottom.Slice := SliceOf(Values.Slices[kBottomSide], SliceScaleY, ImageSize.Height);
  Result.FLeft.Slice := SliceOf(Values.Slices[kLeftSide], SliceScaleX, ImageSize.Width);
  { how large a pixel of the picture is on the screen }
  AutoX := Zoom / SliceScaleX;
  AutoY := Zoom / SliceScaleY;
  Used := TPhysicalBoxStrut.Create(
    WidthOf(kTopSide, Border.Top, Result.FTop.Slice * AutoY, Area.Height),
    WidthOf(kRightSide, Border.Right, Result.FRight.Slice * AutoX, Area.Width),
    WidthOf(kBottomSide, Border.Bottom, Result.FBottom.Slice * AutoY, Area.Height),
    WidthOf(kLeftSide, Border.Left, Result.FLeft.Slice * AutoX, Area.Width));
  ShrinkToFit;
  SnapWidths(Used.Left, Used.Right, Area.Width, Result.FLeft.Width, Result.FRight.Width);
  SnapWidths(Used.Top, Used.Bottom, Area.Height, Result.FTop.Width, Result.FBottom.Width);
end;

{ 0 is the left or the top, 1 the middle, 2 the right or the bottom }
function TNinePieceGrid.PieceAt(Column, Row: LongInt): TNinePiece;
var
  Whole, Within: TRectF;
  SourceX, SourceY, SourceWidth, SourceHeight: Single;
  X, Y, Width, Height: LongInt;
  Across, Down: ^TEdge;

  { what is left between the two sides }
  function Between(All, First, Second: Single): Single;
  begin
    { as a size, which is never negative }
    Result := Max(Single(All - Single(First + Second)), 0);
  end;

begin
  { a corner is never repeated, only stretched }
  Result := Default(TNinePiece);
  Result.ScaleX := 1;
  Result.ScaleY := 1;
  Result.RuleX := Kw.kStretch;
  Result.RuleY := Kw.kStretch;
  { nil means the middle one }
  Across := nil;
  Down := nil;
  case Column of
    0: Across := @FLeft;
    2: Across := @FRight;
  end;
  case Row of
    0: Down := @FTop;
    2: Down := @FBottom;
  end;
  { between the left and the right side }
  if Across = nil then
  begin
    SourceX := FLeft.Slice;
    SourceWidth := Between(FImageSize.Width, FLeft.Slice, FRight.Slice);
    X := FLeft.Width;
    Width := Max(FArea.Width - (FLeft.Width + FRight.Width), 0);
  end
  else
  begin
    SourceWidth := Across^.Slice;
    Width := Across^.Width;
    SourceX := 0;
    X := 0;
    { the right one is counted from the far edge }
    if Column = 2 then
    begin
      SourceX := -SourceWidth;
      X := -Width;
    end;
  end;
  { between the top and the bottom }
  if Down = nil then
  begin
    SourceY := FTop.Slice;
    SourceHeight := Between(FImageSize.Height, FTop.Slice, FBottom.Slice);
    Y := FTop.Width;
    Height := Max(FArea.Height - (FTop.Width + FBottom.Width), 0);
  end
  else
  begin
    SourceHeight := Down^.Slice;
    Height := Down^.Width;
    SourceY := 0;
    Y := 0;
    if Row = 2 then
    begin
      SourceY := -SourceHeight;
      Y := -Height;
    end;
  end;
  Whole := TRectF.Create(0, 0, FImageSize.Width, FImageSize.Height);
  Within := TRectF.Create(FArea);
  Result.Source := Subrect(Whole, SourceX, SourceY, SourceWidth, SourceHeight);
  Result.Dest := Subrect(Within, X, Y, Width, Height);
  Result.IsCorner := (Across <> nil) and (Down <> nil);
  if Result.IsCorner then
    Result.IsDrawable := Across^.IsDrawable and Down^.IsDrawable
  { the left or the right side: repeated downwards }
  else if Across <> nil then
  begin
    Result.IsDrawable := Across^.IsDrawable and (SourceHeight > 0) and (Height > 0);
    Result.ScaleX := Across^.Scale;
    Result.ScaleY := Across^.Scale;
    Result.RuleY := FRuleY;
  end
  { the top or the bottom: repeated across }
  else if Down <> nil then
  begin
    Result.IsDrawable := Down^.IsDrawable and (SourceWidth > 0) and (Width > 0);
    Result.ScaleX := Down^.Scale;
    Result.ScaleY := Down^.Scale;
    Result.RuleX := FRuleX;
  end
  else
  begin
    { the middle, only with the word fill }
    Result.IsDrawable := FFill and not Result.Source.IsEmpty and (Width > 0) and (Height > 0);
    { the divisions below need a size }
    if not Result.IsDrawable then
      Exit;
    Result.ScaleX := FZoom;
    Result.ScaleY := FZoom;
    { it grows as the sides next to it do, so that the pattern fits }
    if FRuleX = Kw.kStretch then
      Result.ScaleX := Width / SourceWidth
    { the top counts more than the bottom }
    else if FTop.IsDrawable then
      Result.ScaleX := FTop.Scale
    else if FBottom.IsDrawable then
      Result.ScaleX := FBottom.Scale;
    if FRuleY = Kw.kStretch then
      Result.ScaleY := Height / SourceHeight
    { and the left more than the right }
    else if FLeft.IsDrawable then
      Result.ScaleY := FLeft.Scale
    else if FRight.IsDrawable then
      Result.ScaleY := FRight.Scale;
    Result.RuleX := FRuleX;
    Result.RuleY := FRuleY;
  end;
end;

end.
