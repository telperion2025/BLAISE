{ nine_piece_image_grid_unittest - tests of blink.nine_piece_image_grid. After Chromium 150's
  third_party/blink/renderer/core/paint/nine_piece_image_grid_test.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. What is
  different here:
  - What is wanted is written as text: where a piece goes, the part of the picture and, but for a corner, its scale and
    how it is repeated. }
unit nine_piece_image_grid_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, gfx.geometry, blink.box_border_painter, blink.css_value_keywords, blink.layout_geometry,
  blink.layout_unit, blink.length, blink.nine_piece_image_grid;

type
  Kw = TCSSValueID;
  { the corners of the left side first, then that side; the same on the right; the top, the bottom and the middle }
  TPieces = array[0..8] of string;

const
  kNames: TPieces = (
    'top left', 'bottom left', 'left', 'top right', 'bottom right', 'right', 'top', 'bottom', 'middle');
  kColumns: array[0..8] of LongInt = (0, 0, 0, 2, 2, 2, 1, 1, 1);
  kRows: array[0..8] of LongInt = (0, 2, 1, 0, 2, 1, 0, 2, 1);

function Piece(const Grid: TNinePieceGrid; Index: LongInt): TNinePiece;
begin
  Result := Grid.PieceAt(kColumns[Index], kRows[Index]);
end;

function Number(Value: Double): string;
var
  Whole: Int64;
begin
  Whole := Round(Value * 10000);
  Str(Whole div 10000, Result);
  Whole := Whole mod 10000;
  if Whole = 0 then
    Exit;
  Result := Result + '.' + Copy(IntToStr(10000 + Whole), 2, 4);
  while Result[Length(Result)] = '0' do
    SetLength(Result, Length(Result) - 1);
end;

function RectText(const R: TRectF): string;
begin
  Result := Number(R.X) + ' ' + Number(R.Y) + ' ' + Number(R.Width) + ' ' + Number(R.Height);
end;

function RuleText(Rule: TCSSValueID): string;
begin
  case Rule of
    Kw.kStretch: Result := 'stretch';
    Kw.kRepeat: Result := 'repeat';
    Kw.kRound: Result := 'round';
    Kw.kSpace: Result := 'space';
  else
    Result := '?';
  end;
end;

function Describe(const Piece: TNinePiece): string;
begin
  if not Piece.IsDrawable then
    Exit('-');
  Result := RectText(Piece.Dest) + ' < ' + RectText(Piece.Source);
  if not Piece.IsCorner then
    Result := Result + ', ' + Number(Piece.ScaleX) + ' ' + Number(Piece.ScaleY) + ' ' + RuleText(Piece.RuleX) + ' '
      + RuleText(Piece.RuleY);
end;

procedure Check(const Grid: TNinePieceGrid; const Wanted: TPieces);
var
  I: LongInt;
begin
  for I := 0 to 8 do
    EXPECT_EQ(kNames[I] + ': ' + Wanted[I], kNames[I] + ': ' + Describe(Piece(Grid, I)));
end;

function Strut(Top, Right, Bottom, Left: LongInt): TPhysicalBoxStrut;
begin
  Result := TPhysicalBoxStrut.Create(LayoutUnit(Top), LayoutUnit(Right), LayoutUnit(Bottom), LayoutUnit(Left));
end;

function Times(Number: Double): TBorderImageWidth;
begin
  Result.IsNumber := True;
  Result.Number := Number;
end;

function Values(const Slice: TLength; Fill: Boolean = False; RuleX: TCSSValueID = Kw.kStretch;
  RuleY: TCSSValueID = Kw.kStretch): TNinePieceValues;
var
  Side: TBoxSide;
begin
  for Side := Low(TBoxSide) to High(TBoxSide) do
  begin
    Result.Slices[Side] := Slice;
    Result.Widths[Side] := Times(1);
  end;
  Result.Fill := Fill;
  Result.RuleX := RuleX;
  Result.RuleY := RuleY;
end;

{ from a picture of 100 by 100 onto 100 by 100 }
function Hundred(const Values: TNinePieceValues; const Border: TPhysicalBoxStrut): TNinePieceGrid;
begin
  Result := TNinePieceGrid.Create(Values, TSizeF.Create(100, 100), 1, 1, 1, TRect.Create(0, 0, 100, 100), Border);
end;

procedure NoDrawables;
var
  Grid: TNinePieceGrid;
  I: LongInt;
begin
  Grid := Hundred(Values(TLength.FromPercent(100)), Strut(0, 0, 0, 0));
  for I := 0 to 8 do
    EXPECT_FALSE(Piece(Grid, I).IsDrawable);
end;

procedure AllDrawable;
var
  Grid: TNinePieceGrid;
  I: LongInt;
begin
  Grid := Hundred(Values(TLength.FromPixels(10), True), Strut(10, 10, 10, 10));
  for I := 0 to 8 do
    EXPECT_TRUE(Piece(Grid, I).IsDrawable);
end;

procedure NoFillMiddleNotDrawable;
var
  Grid: TNinePieceGrid;
  I: LongInt;
begin
  Grid := Hundred(Values(TLength.FromPixels(10)), Strut(10, 10, 10, 10));
  for I := 0 to 8 do
    EXPECT_EQ(I <> 8, Piece(Grid, I).IsDrawable);
end;

procedure EmptySidesNotDrawable;
var
  Grid: TNinePieceGrid;
  I: LongInt;
begin
  Grid := TNinePieceGrid.Create(Values(TLength.FromPercent(49)), TSizeF.Create(6, 6), 1, 1, 1,
    TRect.Create(0, 0, 6, 6), Strut(3, 3, 3, 3));
  for I := 0 to 8 do
    EXPECT_EQ(Piece(Grid, I).IsCorner, Piece(Grid, I).IsDrawable);
end;

procedure TopLeftDrawable;
var
  Slices: TNinePieceValues;
begin
  Slices := Values(TLength.FromPixels(10));
  EXPECT_FALSE(Piece(Hundred(Slices, Strut(0, 0, 0, 0)), 0).IsDrawable);
  EXPECT_FALSE(Piece(Hundred(Slices, Strut(10, 0, 0, 0)), 0).IsDrawable);
  EXPECT_FALSE(Piece(Hundred(Slices, Strut(0, 0, 0, 10)), 0).IsDrawable);
  EXPECT_TRUE(Piece(Hundred(Slices, Strut(10, 0, 0, 10)), 0).IsDrawable);
end;

procedure ScaleDownBorder;
var
  Slices: TNinePieceValues;
  Side: TBoxSide;

  procedure CheckSizes(const Wanted: array of string; EdgesAreEmpty: Boolean);
  const
    kCorners: array[0..3] of LongInt = (0, 3, 1, 4);
    kEdges: array[0..4] of LongInt = (2, 5, 6, 7, 8);
  var
    Grid: TNinePieceGrid;
    I: LongInt;
    R: TRectF;
  begin
    Grid := Hundred(Slices, Strut(10, 10, 10, 10));
    for I := 0 to 3 do
    begin
      R := Piece(Grid, kCorners[I]).Dest;
      EXPECT_EQ(Wanted[I], Number(R.Width) + 'x' + Number(R.Height));
    end;
    if EdgesAreEmpty then
      for I := 0 to 4 do
        EXPECT_FALSE(Piece(Grid, kEdges[I]).IsDrawable);
  end;

begin
  Slices := Values(TLength.FromPixels(10));
  for Side := Low(TBoxSide) to High(TBoxSide) do
    Slices.Widths[Side] := Times(6);
  CheckSizes(['50x50', '50x50', '50x50', '50x50'], True);
  { a third and two thirds, where one has to be rounded up }
  Slices.Widths[kTopSide] := Times(10);
  Slices.Widths[kRightSide] := Times(20);
  Slices.Widths[kBottomSide] := Times(20);
  Slices.Widths[kLeftSide] := Times(10);
  CheckSizes(['33x33', '67x33', '33x67', '67x67'], False);
  { too much from top to bottom only }
  Slices.Widths[kBottomSide] := Times(10);
  Slices.Widths[kRightSide].IsNumber := False;
  Slices.Widths[kRightSide].Length := TLength.FromPixels(11);
  Slices.Widths[kLeftSide] := Slices.Widths[kRightSide];
  CheckSizes(['5x50', '5x50', '5x50', '5x50'], False);
end;

procedure AbuttingEdges;
var
  Slices: TNinePieceValues;
  Side: TBoxSide;
  Grid: TNinePieceGrid;
begin
  Slices := Values(TLength.FromPercent(56.1));
  Slices.Slices[kRightSide] := TLength.FromPercent(12.5);
  Slices.Slices[kBottomSide] := TLength.FromPercent(43.9);
  Slices.Slices[kLeftSide] := TLength.FromPercent(37.5);
  for Side := Low(TBoxSide) to High(TBoxSide) do
  begin
    Slices.Widths[Side].IsNumber := False;
    Slices.Widths[Side].Length := TLength.Create(TLengthType.kAuto);
  end;
  Grid := TNinePieceGrid.Create(Slices, TSizeF.Create(200, 35), 1, 1, 1, TRect.Create(0, 0, 250, 35),
    Strut(0, 0, 0, 0));
  EXPECT_TRUE(Piece(Grid, 6).IsDrawable);
  EXPECT_EQ('75 0 150 20', RectText(Piece(Grid, 6).Dest));
  EXPECT_FALSE(Piece(Grid, 8).IsDrawable);
  EXPECT_TRUE(Piece(Grid, 7).IsDrawable);
  EXPECT_EQ('75 20 150 15', RectText(Piece(Grid, 7).Dest));
end;

procedure Painting;
const
  kWanted: array[0..4] of TPieces = (
    (
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '0 0 100 100 < 0 0 100 100, 1 1 stretch stretch'),
    (
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '0 90 100 10 < 20 80 60 20, 0.5 0.5 stretch stretch',
      '0 0 100 90 < 20 20 60 60, 1.6667 1.5 stretch stretch'),
    (
      '0 0 10 10 < 0 0 20 20',
      '0 90 10 10 < 0 80 20 20',
      '0 10 10 80 < 0 20 20 60, 0.5 0.5 stretch stretch',
      '90 0 10 10 < 80 0 20 20',
      '90 90 10 10 < 80 80 20 20',
      '90 10 10 80 < 80 20 20 60, 0.5 0.5 stretch stretch',
      '10 0 80 10 < 20 0 60 20, 0.5 0.5 stretch stretch',
      '10 90 80 10 < 20 80 60 20, 0.5 0.5 stretch stretch',
      '-'),
    (
      '-',
      '-',
      '0 0 10 100 < 0 20 20 60, 0.5 0.5 stretch round',
      '-',
      '-',
      '-',
      '-',
      '-',
      '-'),
    (
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '-',
      '10 10 80 80 < 0 0 100 100, 0.8 1 stretch space'));
var
  Fifth, None: TLength;
begin
  Fifth := TLength.FromPercent(20);
  None := TLength.FromPixels(0);
  Check(Hundred(Values(None, True), Strut(0, 0, 0, 0)), kWanted[0]);
  Check(Hundred(Values(Fifth, True), Strut(0, 0, 10, 0)), kWanted[1]);
  Check(Hundred(Values(Fifth), Strut(10, 10, 10, 10)), kWanted[2]);
  Check(Hundred(Values(Fifth, False, Kw.kStretch, Kw.kRound), Strut(0, 0, 0, 10)), kWanted[3]);
  Check(Hundred(Values(None, True, Kw.kStretch, Kw.kSpace), Strut(10, 10, 10, 10)), kWanted[4]);
end;

procedure Zoomed;
const
  kWanted: TPieces = (
    '0 0 20 20 < 0 0 20 20',
    '0 180 20 20 < 0 30 20 20',
    '0 20 20 160 < 0 20 20 10, 1 1 stretch stretch',
    '180 0 20 20 < 30 0 20 20',
    '180 180 20 20 < 30 30 20 20',
    '180 20 20 160 < 30 20 20 10, 1 1 stretch stretch',
    '20 0 160 20 < 20 0 10 20, 1 1 stretch stretch',
    '20 180 160 20 < 20 30 10 20, 1 1 stretch stretch',
    '20 20 160 160 < 20 20 10 10, 16 16 stretch stretch');
begin
  Check(TNinePieceGrid.Create(Values(TLength.FromPixels(10), True), TSizeF.Create(50, 50), 2, 2, 2,
    TRect.Create(0, 0, 200, 200), Strut(20, 20, 20, 20)), kWanted);
end;

procedure ZoomedNarrowSlices;
const
  { 2.2 as near as a layout unit comes to it: 2.203125 }
  kWanted: TPieces = (
    '0 0 33 33 < 0 0 2.2031 2.2031',
    '0 187 33 33 < 0 4.3969 2.2031 2.2031',
    '0 33 33 154 < 0 2.2031 2.2031 2.1938, 14.9787 14.9787 stretch stretch',
    '187 0 33 33 < 4.3969 0 2.2031 2.2031',
    '187 187 33 33 < 4.3969 4.3969 2.2031 2.2031',
    '187 33 33 154 < 4.3969 2.2031 2.2031 2.1938, 14.9787 14.9787 stretch stretch',
    '33 0 154 33 < 2.2031 0 2.1938 2.2031, 14.9787 14.9787 stretch stretch',
    '33 187 154 33 < 2.2031 4.3969 2.1938 2.2031, 14.9787 14.9787 stretch stretch',
    '33 33 154 154 < 2.2031 2.2031 2.1938 2.1938, 70.1994 70.1994 stretch stretch');
  kZoom: Single = 2.2;
begin
  Check(TNinePieceGrid.Create(Values(TLength.FromPixels(1), True), TSizeF.Create(3 * kZoom, 3 * kZoom), kZoom, kZoom,
    kZoom, TRect.Create(0, 0, 220, 220), Strut(33, 33, 33, 33)), kWanted);
end;

procedure ZoomedMiddleNoLeftRightEdge;
var
  Slices: TNinePieceValues;
  Middle: TNinePiece;
begin
  { nothing on the left and on the right, so there is no scale to take over from there }
  Slices := Values(TLength.FromPixels(32), True, Kw.kStretch, Kw.kRepeat);
  Slices.Slices[kRightSide] := TLength.FromPixels(0);
  Slices.Slices[kLeftSide] := TLength.FromPixels(0);
  Slices.Widths[kTopSide] := Times(64);
  Slices.Widths[kRightSide] := Times(0);
  Slices.Widths[kBottomSide] := Times(64);
  Slices.Widths[kLeftSide] := Times(0);
  Middle := Piece(TNinePieceGrid.Create(Slices, TSizeF.Create(32, 96), 1, 1, 2, TRect.Create(24, 8, 128, 464),
    Strut(0, 0, 0, 0)), 8);
  EXPECT_TRUE(Middle.IsDrawable);
  EXPECT_EQ('4 2', Number(Middle.ScaleX) + ' ' + Number(Middle.ScaleY));
end;

procedure RegisterTests;
begin
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_NoDrawables', NoDrawables);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_AllDrawable', AllDrawable);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_NoFillMiddleNotDrawable', NoFillMiddleNotDrawable);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_EmptySidesNotDrawable', EmptySidesNotDrawable);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_TopLeftDrawable', TopLeftDrawable);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_ScaleDownBorder', ScaleDownBorder);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_AbuttingEdges', AbuttingEdges);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting', Painting);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_Zoomed', Zoomed);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_ZoomedNarrowSlices', ZoomedNarrowSlices);
  TEST('NinePieceImageGridTest', 'NinePieceImagePainting_ZoomedMiddleNoLeftRightEdge', ZoomedMiddleNoLeftRightEdge);
end;

end.
