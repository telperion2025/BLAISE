{ blink.outline_painter - outlines around one or several rectangles. After Chromium 150's core/paint/outline_painter.cc
  and core/paint/fragment_painter.cc. Copyright The Chromium Authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE.
  What is different here: several rectangles each get an outline of their own yet, instead of one around all. }
unit blink.outline_painter;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, blink.computed_style, blink.layout_geometry, cc.paint_op_buffer;

type
  TOutlineRects = array of TPhysicalRect;

{ how far it reaches out of the box, if at all }
function OutlineExtent(Style: TComputedStyle): LongInt;
{ nothing is drawn outside of this }
function OutlineVisualRect(const Rects: TOutlineRects; Style: TComputedStyle): TRect;
procedure PaintOutline(Context: TPaintRecorder; const Rects: TOutlineRects; Style: TComputedStyle);

implementation

uses
  Math, blink.box_border_painter, blink.layout_unit;

function WidthOf(Style: TComputedStyle): LongInt;
begin
  Result := Trunc(Style.OutlineWidth);
end;

function OffsetOf(Style: TComputedStyle): LongInt;
begin
  Result := Trunc(Style.OutlineOffset);
end;

{ inwards it goes to the middle at most }
function OutsetsOf(const R: TRect; Offset: LongInt): TPhysicalBoxStrut;
var
  X, Y: LongInt;
begin
  X := Offset;
  if X < -R.Width div 2 then
    X := -R.Width div 2;
  Y := Offset;
  if Y < -R.Height div 2 then
    Y := -R.Height div 2;
  Result := TPhysicalBoxStrut.Create(LayoutUnit(Y), LayoutUnit(X), LayoutUnit(Y), LayoutUnit(X));
end;

function OutlineExtent(Style: TComputedStyle): LongInt;
begin
  Result := Max(0, WidthOf(Style) + OffsetOf(Style));
end;

function OutlineVisualRect(const Rects: TOutlineRects; Style: TComputedStyle): TRect;
var
  I: LongInt;
begin
  Result := ToPixelSnappedRect(Rects[0]);
  for I := 1 to High(Rects) do
    Result.UnionEvenIfEmpty(ToPixelSnappedRect(Rects[I]));
  Result.Outset(OutlineExtent(Style));
end;

procedure PaintOutline(Context: TPaintRecorder; const Rects: TOutlineRects; Style: TComputedStyle);
var
  I: LongInt;
begin
  for I := 0 to High(Rects) do
    PaintBoxOutline(Context, Rects[I], Style, WidthOf(Style),
      OutsetsOf(ToPixelSnappedRect(Rects[I]), OffsetOf(Style)));
end;

end.
