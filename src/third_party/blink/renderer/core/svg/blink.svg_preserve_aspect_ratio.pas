{ blink.svg_preserve_aspect_ratio - how a view box is fitted into the place there is for it. After Chromium 150's
  third_party/blink/renderer/core/svg/: svg_preserve_aspect_ratio.* and svg_fit_to_view_box.*. Copyright (C) 2004,
  2005, 2007 Nikolas Zimmermann, 2004-2007, 2010 Rob Buis. Copyright (C) Research In Motion Limited 2010. All rights
  reserved. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - It is a record, and which side of the box is meant is held for each direction by itself. }
unit blink.svg_preserve_aspect_ratio;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}{$pointermath on}

interface

uses
  gfx.geometry, blink.affine_transform, blink.svg_parser_utilities;

type
  TSVGAlign = (kMin, kMid, kMax);

  TSVGPreserveAspectRatio = record
    { stretched to fit in both directions; the others say nothing then }
    IsNone: Boolean;
    X, Y: TSVGAlign;
    { it covers all of the place, and what is too much is cut off }
    IsSlice: Boolean;
    class operator Initialize(var Ratio: TSVGPreserveAspectRatio);
    { what is wrong is xMidYMid meet, as if it had said nothing }
    class function Parse(const Text: UnicodeString): TSVGPreserveAspectRatio; static;
    { moves Cursor on. False if it is wrong }
    class function Take(var Cursor: TSVGCursor; out Ratio: TSVGPreserveAspectRatio): Boolean; static;
    { from the view box to a place at the origin that is as large as Viewport. Neither may be empty }
    function ComputeTransform(const ViewBox: TRectF; const Viewport: TSizeF): TAffineTransform;
    { for a picture: which part of it is to be drawn where }
    procedure TransformRect(var Dest, Source: TRectF);
  end;

{ the same, but nothing is moved if one of them is empty }
function ViewBoxToViewTransform(const ViewBox: TRectF; const Ratio: TSVGPreserveAspectRatio; const Viewport: TSizeF):
  TAffineTransform;

implementation

{ xMidYMid meet is what holds if nothing is said. }
class operator TSVGPreserveAspectRatio.Initialize(var Ratio: TSVGPreserveAspectRatio);
begin
  Ratio.IsNone := False;
  Ratio.X := TSVGAlign.kMid;
  Ratio.Y := TSVGAlign.kMid;
  Ratio.IsSlice := False;
end;

{ Reads Min, Mid or Max. }
function SkipAlign(var Cursor: TSVGCursor; out Align: TSVGAlign): Boolean;
const
  kNames: array[TSVGAlign] of UnicodeString = ('Min', 'Mid', 'Max');
var
  A: TSVGAlign;
begin
  for A := TSVGAlign.kMin to TSVGAlign.kMax do
    if Cursor.SkipToken(kNames[A]) then
    begin
      Align := A;
      Exit(True);
    end;
  Align := TSVGAlign.kMid;
  Result := False;
end;

{ Reads it from the cursor, and more may follow. }
class function TSVGPreserveAspectRatio.Take(var Cursor: TSVGCursor; out Ratio: TSVGPreserveAspectRatio): Boolean;
var
  Usual: TSVGPreserveAspectRatio;
begin
  Ratio := Usual;
  Result := False;
  Cursor.SkipSpaces;
  if Cursor.SkipToken('none') then
    Ratio.IsNone := True
  else if not (Cursor.SkipToken('x') and SkipAlign(Cursor, Ratio.X) and Cursor.SkipToken('Y') and
    SkipAlign(Cursor, Ratio.Y)) then
    Exit;
  Cursor.SkipSpaces;
  if not Cursor.SkipToken('meet') and Cursor.SkipToken('slice') then
    Ratio.IsSlice := not Ratio.IsNone;
  Cursor.SkipSpaces;
  Result := True;
end;

{ Reads a whole attribute. With an error the usual value holds. }
class function TSVGPreserveAspectRatio.Parse(const Text: UnicodeString): TSVGPreserveAspectRatio;
var
  Cursor: TSVGCursor;
  Usual: TSVGPreserveAspectRatio;
begin
  Cursor.Init(Text);
  if not Take(Cursor, Result) or not Cursor.AtEnd then
    Result := Usual;
end;

{ The transform that takes the viewBox into the room there is. }
function TSVGPreserveAspectRatio.ComputeTransform(const ViewBox: TRectF; const Viewport: TSizeF): TAffineTransform;
var
  BoxX, BoxY, BoxWidth, BoxHeight, Width, Height, Left: Double;
begin
  BoxX := ViewBox.X;
  BoxY := ViewBox.Y;
  BoxWidth := ViewBox.Width;
  BoxHeight := ViewBox.Height;
  Width := Viewport.Width;
  Height := Viewport.Height;
  Result := TAffineTransform.Identity;
  { none: it is stretched in each direction as needed. }
  if IsNone then
  begin
    Result.Scale(Width / BoxWidth, Height / BoxHeight);
    Result.Translate(-BoxX, -BoxY);
    Exit;
  end;
  { The height decides about the scale, and something is left over in the width, or is cut off with slice. }
  if (BoxWidth / BoxHeight < Width / Height) <> IsSlice then
  begin
    Result.Scale(Height / BoxHeight);
    Left := BoxWidth - Width * BoxHeight / Height;
    case X of
      TSVGAlign.kMin: Result.Translate(-BoxX, -BoxY);
      TSVGAlign.kMid: Result.Translate(-BoxX - Left / 2, -BoxY);
      TSVGAlign.kMax: Result.Translate(-BoxX - Left, -BoxY);
    end;
    Exit;
  end;
  Result.Scale(Width / BoxWidth);
  Left := BoxHeight - Height * BoxWidth / Width;
  case Y of
    TSVGAlign.kMin: Result.Translate(-BoxX, -BoxY);
    TSVGAlign.kMid: Result.Translate(-BoxX, -BoxY - Left / 2);
    TSVGAlign.kMax: Result.Translate(-BoxX, -BoxY - Left);
  end;
end;

{ where a length begins that is within a larger one }
function Placed(Start, Whole, Part: Single; Align: TSVGAlign): Single;
begin
  case Align of
    TSVGAlign.kMid: Result := Single(Start + Single(Whole / 2)) - Single(Part / 2);
    TSVGAlign.kMax: Result := Single(Start + Whole) - Part;
  else
    Result := Start;
  end;
end;

{ The same for a picture in an <image>. With meet the place that it takes gets smaller, with slice the part of it that
  is seen. }
procedure TSVGPreserveAspectRatio.TransformRect(var Dest, Source: TRectF);
var
  Width, Height, HeightOfWidth: Single;
  Picture: TSizeF;
begin
  if IsNone then
    Exit;
  Picture := Source.Size;
  Width := Dest.Width;
  Height := Dest.Height;
  HeightOfWidth := Source.Height / Source.Width;
  if not IsSlice then
  begin
    if Height > Single(Width * HeightOfWidth) then
    begin
      Dest.Height := Width * HeightOfWidth;
      Dest.Y := Placed(Dest.Y, Height, Dest.Height, Y);
    end;
    if Width > Single(Height / HeightOfWidth) then
    begin
      Dest.Width := Height / HeightOfWidth;
      Dest.X := Placed(Dest.X, Width, Dest.Width, X);
    end;
    Exit;
  end;
  if Height < Single(Width * HeightOfWidth) then
  begin
    Source.Height := Dest.Height * Single(Source.Width / Dest.Width);
    Source.Y := Placed(Source.Y, Picture.Height, Source.Height, Y);
  end;
  if Width < Single(Height / HeightOfWidth) then
  begin
    Source.Width := Dest.Width * Single(Source.Height / Dest.Height);
    Source.X := Placed(Source.X, Picture.Width, Source.Width, X);
  end;
end;

{ An empty box changes nothing. }
function ViewBoxToViewTransform(const ViewBox: TRectF; const Ratio: TSVGPreserveAspectRatio; const Viewport: TSizeF):
  TAffineTransform;
begin
  if ViewBox.IsEmpty or Viewport.IsEmpty then
    Exit(TAffineTransform.Identity);
  Result := Ratio.ComputeTransform(ViewBox, Viewport);
end;

end.
