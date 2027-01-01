{ blink.layout_geometry - places, sizes, boxes and what is around them: as they
  are on the screen (physical), as text runs (logical), and in the space that
  floats share (bfc). After Chromium 150's third_party/blink/renderer/core/
  layout/geometry/ (box_strut, margin_strut, bfc_offset, bfc_rect,
  logical_offset, logical_size, logical_rect, physical_rect, static_position,
  writing_mode_converter and fragment_geometry), core/layout/min_max_sizes.h,
  and platform/geometry/physical_offset.* and physical_size.*. Copyright
  2017-2024 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit blink.layout_geometry;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$scopedenums on}

interface

uses gfx.geometry, blink.layout_unit, blink.text_direction, blink.writing_mode;

type
  { on the screen. A layout unit is a 64th of a pixel }
  TPhysicalSize = record
    Width, Height: TLayoutUnit;
    class function Create(const AWidth, AHeight: TLayoutUnit): TPhysicalSize; static; inline;
    { no width or no height }
    function IsEmpty: Boolean; inline;
    { neither width nor height }
    function IsZero: Boolean; inline;
    function HasFraction: Boolean;
    { the largest or the smallest with the ratio of Aspect that fits, or covers }
    function FitToAspectRatio(const Aspect: TPhysicalSize; Grows: Boolean): TPhysicalSize;
    class operator Equal(const A, B: TPhysicalSize): Boolean; inline;
    class operator NotEqual(const A, B: TPhysicalSize): Boolean; inline;
  end;

  { from the upper left corner of the box around it }
  TPhysicalOffset = record
    Left, Top: TLayoutUnit;
    class function Create(const ALeft, ATop: TLayoutUnit): TPhysicalOffset; static; inline;
    function IsZero: Boolean; inline;
    class operator Negative(const A: TPhysicalOffset): TPhysicalOffset; inline;
    class operator Add(const A, B: TPhysicalOffset): TPhysicalOffset; inline;
    class operator Add(const A: TPhysicalOffset; const B: TPhysicalSize): TPhysicalOffset; inline;
    class operator Subtract(const A, B: TPhysicalOffset): TPhysicalOffset; inline;
    class operator Equal(const A, B: TPhysicalOffset): Boolean; inline;
    class operator NotEqual(const A, B: TPhysicalOffset): Boolean; inline;
  end;

  { outwards or inwards on the four sides }
  TPhysicalBoxStrut = record
    Top, Right, Bottom, Left: TLayoutUnit;
    class function Create(const ATop, ARight, ABottom, ALeft: TLayoutUnit): TPhysicalBoxStrut; static; inline;
    { how far the upper left corner moves }
    function Offset: TPhysicalOffset; inline;
    function HorizontalSum: TLayoutUnit; inline;
    function VerticalSum: TLayoutUnit; inline;
    function IsZero: Boolean; inline;
    { the larger of both on each side }
    procedure Unite(const Other: TPhysicalBoxStrut);
    class operator Negative(const A: TPhysicalBoxStrut): TPhysicalBoxStrut;
    class operator Add(const A, B: TPhysicalBoxStrut): TPhysicalBoxStrut;
    class operator Subtract(const A, B: TPhysicalBoxStrut): TPhysicalBoxStrut;
    class operator Equal(const A, B: TPhysicalBoxStrut): Boolean;
  end;

  TPhysicalRect = record
  private
    function GetRight: TLayoutUnit; inline;
    function GetBottom: TLayoutUnit; inline;
  public
    Offset: TPhysicalOffset;
    Size: TPhysicalSize;
    class function Create(const AOffset: TPhysicalOffset; const ASize: TPhysicalSize): TPhysicalRect; overload;
      static; inline;
    class function Create(const ALeft, ATop, AWidth, AHeight: TLayoutUnit): TPhysicalRect; overload; static; inline;
    { the least around it }
    class function EnclosingRect(const R: TRectF): TPhysicalRect; static;
    function IsEmpty: Boolean; inline;
    { is all of it within this one? }
    function Contains(const Other: TPhysicalRect): Boolean; overload;
    function Contains(const Point: TPhysicalOffset): Boolean; overload;
    { one that is empty does not }
    function Intersects(const Other: TPhysicalRect): Boolean;
    { nothing changes if Other is empty }
    procedure Unite(const Other: TPhysicalRect);
    { unless Other has neither width nor height }
    procedure UniteIfNonZero(const Other: TPhysicalRect);
    { as if a point were a part of it }
    procedure UniteEvenIfEmpty(const Other: TPhysicalRect);
    { what both have in common }
    procedure Intersect(const Other: TPhysicalRect);
    { False if they do not even touch }
    function InclusiveIntersect(const Other: TPhysicalRect): Boolean;
    { larger by that on each side, or smaller }
    procedure Expand(const Strut: TPhysicalBoxStrut);
    procedure Contract(const Strut: TPhysicalBoxStrut);
    { the same on all sides }
    procedure Inflate(const D: TLayoutUnit);
    function ToRectF: TRectF; inline;
    { around it, all sides on whole pixels }
    function ExpandedToPixels: TPhysicalRect;
    property Left: TLayoutUnit read Offset.Left write Offset.Left;
    property Top: TLayoutUnit read Offset.Top write Offset.Top;
    property Width: TLayoutUnit read Size.Width write Size.Width;
    property Height: TLayoutUnit read Size.Height write Size.Height;
    property Right: TLayoutUnit read GetRight;
    property Bottom: TLayoutUnit read GetBottom;
    class operator Add(const A: TPhysicalRect; const B: TPhysicalOffset): TPhysicalRect; inline;
    class operator Equal(const A, B: TPhysicalRect): Boolean; inline;
  end;

  { the four sides as the text runs: along the lines, and from block to block }
  TBoxStrut = record
    InlineStart, InlineEnd, BlockStart, BlockEnd: TLayoutUnit;
    class function Create(const AInlineStart, AInlineEnd, ABlockStart, ABlockEnd: TLayoutUnit): TBoxStrut; static;
      inline;
    { from the left of the line, whichever way text runs }
    function LineLeft(Direction: TTextDirection): TLayoutUnit; inline;
    function LineRight(Direction: TTextDirection): TLayoutUnit; inline;
    function InlineSum: TLayoutUnit; inline;
    function BlockSum: TLayoutUnit; inline;
    function IsEmpty: Boolean; inline;
    { the lesser of both on each side }
    procedure Intersect(const Other: TBoxStrut);
    { to top, right, bottom and left }
    function ToPhysical(const Mode: TWritingDirectionMode): TPhysicalBoxStrut;
    class operator Add(const A, B: TBoxStrut): TBoxStrut; inline;
    class operator Subtract(const A, B: TBoxStrut): TBoxStrut; inline;
    class operator Equal(const A, B: TBoxStrut): Boolean; inline;
  end;

  { with over and under as the letters stand }
  TLineBoxStrut = record
    InlineStart, InlineEnd, LineOver, LineUnder: TLayoutUnit;
    class function Create(const Strut: TBoxStrut; IsFlippedLines: Boolean): TLineBoxStrut; static;
    function ToBoxStrut(IsFlippedLines: Boolean): TBoxStrut;
    function InlineSum: TLayoutUnit; inline;
    function BlockSum: TLayoutUnit; inline;
    function IsEmpty: Boolean; inline;
  end;

  { along the lines, and across them }
  TLogicalSize = record
    InlineSize, BlockSize: TLayoutUnit;
    class function Create(const AInlineSize, ABlockSize: TLayoutUnit): TLogicalSize; static; inline;
    function IsEmpty: Boolean; inline;
    function ClampNegativeToZero: TLogicalSize; inline;
    { an unknown size is taken as 0 }
    function ClampIndefiniteToZero: TLogicalSize; inline;
    function ToPhysical(Mode: TWritingMode): TPhysicalSize; inline;
    class operator Add(const A: TLogicalSize; const B: TBoxStrut): TLogicalSize; inline;
    class operator Subtract(const A: TLogicalSize; const B: TBoxStrut): TLogicalSize; inline;
    class operator Equal(const A, B: TLogicalSize): Boolean; inline;
    class operator NotEqual(const A, B: TLogicalSize): Boolean; inline;
  end;

  { from where lines and blocks begin }
  TLogicalOffset = record
    InlineOffset, BlockOffset: TLayoutUnit;
    class function Create(const AInlineOffset, ABlockOffset: TLayoutUnit): TLogicalOffset; static; inline;
    class operator Add(const A, B: TLogicalOffset): TLogicalOffset; inline;
    class operator Add(const A: TLogicalOffset; const B: TLogicalSize): TLogicalOffset; inline;
    class operator Subtract(const A, B: TLogicalOffset): TLogicalOffset; inline;
    class operator Equal(const A, B: TLogicalOffset): Boolean; inline;
    class operator NotEqual(const A, B: TLogicalOffset): Boolean; inline;
  end;

  TLogicalRect = record
    Offset: TLogicalOffset;
    Size: TLogicalSize;
    class function Create(const AOffset: TLogicalOffset; const ASize: TLogicalSize): TLogicalRect; overload; static;
      inline;
    class function Create(const AInline, ABlock, AInlineSize, ABlockSize: TLayoutUnit): TLogicalRect; overload;
      static; inline;
    function IsEmpty: Boolean; inline;
    function InlineEndOffset: TLayoutUnit; inline;
    function BlockEndOffset: TLayoutUnit; inline;
    procedure Unite(const Other: TLogicalRect);
    procedure UniteEvenIfEmpty(const Other: TLogicalRect);
    procedure Contract(const Strut: TBoxStrut);
    { moves one side and leaves the other where it is }
    procedure ShiftInlineStartEdgeTo(const Edge: TLayoutUnit);
    procedure ShiftBlockStartEdgeTo(const Edge: TLayoutUnit);
    procedure ShiftInlineEndEdgeTo(const Edge: TLayoutUnit); inline;
    procedure ShiftBlockEndEdgeTo(const Edge: TLayoutUnit); inline;
  end;

  { of margins that touch each other only the largest counts, and below zero the least }
  TMarginStrut = record
    PositiveMargin, NegativeMargin: TLayoutUnit;
    { of p, h1 and so on, which some containers do without }
    QuirkyPositiveMargin: TLayoutUnit;
    IsQuirkyContainerStart: Boolean;
    DiscardMargins: Boolean;
    TrimLeadingMargins: Boolean;
    { IsQuirky: a margin that the browser gave, and not the page }
    procedure Append(const Value: TLayoutUnit; IsQuirky: Boolean);
    { the two together: the margin that is seen }
    function Sum: TLayoutUnit;
    { without those of the browser }
    function QuirkyContainerSum: TLayoutUnit;
    function IsEmpty: Boolean;
    class operator Equal(const A, B: TMarginStrut): Boolean;
  end;

  { floats are placed from the left of the line, whichever way the text runs }
  TBfcOffset = record
    LineOffset, BlockOffset: TLayoutUnit;
    class function Create(const ALineOffset, ABlockOffset: TLayoutUnit): TBfcOffset; static; inline;
    class operator Add(const A, B: TBfcOffset): TBfcOffset; inline;
    class operator Equal(const A, B: TBfcOffset): Boolean; inline;
  end;

  TBfcRect = record
    StartOffset, EndOffset: TBfcOffset;
    class function Create(const AStart, AEnd: TBfcOffset): TBfcRect; static; inline;
    { Max if it has no end }
    function BlockSize: TLayoutUnit;
    function InlineSize: TLayoutUnit;
    class operator Equal(const A, B: TBfcRect): Boolean; inline;
  end;

  { how narrow something can be, and how wide it wants to be. Or two limits }
  TMinMaxSizes = record
    MinSize, MaxSize: TLayoutUnit;
    class function Create(const AMin, AMax: TLayoutUnit): TMinMaxSizes; overload; static; inline;
    class function Create(const Both: TLayoutUnit): TMinMaxSizes; overload; static; inline;
    { no limits }
    function IsEmpty: Boolean; inline;
    { each at least as large as the other one }
    procedure Encompass(const Other: TMinMaxSizes); overload;
    procedure Encompass(const Value: TLayoutUnit); overload;
    { each at most that }
    procedure Constrain(const Value: TLayoutUnit);
    { as wide as is available, but within the two }
    function ShrinkToFit(const Available: TLayoutUnit): TLayoutUnit;
    { if they contradict each other the lesser limit wins }
    function ClampSizeToMinAndMax(const Size: TLayoutUnit): TLayoutUnit;
    class operator Add(const A, B: TMinMaxSizes): TMinMaxSizes; inline;
    class operator Add(const A: TMinMaxSizes; const B: TLayoutUnit): TMinMaxSizes; inline;
    class operator Subtract(const A: TMinMaxSizes; const B: TLayoutUnit): TMinMaxSizes; inline;
    class operator Equal(const A, B: TMinMaxSizes): Boolean; inline;
  end;

  { the same, and what it depends on }
  TMinMaxSizesResult = record
    Sizes: TMinMaxSizes;
    { would be others if the height around it were another }
    DependsOnBlockConstraints: Boolean;
    { a height and a ratio gave the width }
    AppliedAspectRatio: Boolean;
    class function Create(const ASizes: TMinMaxSizes; DependsOnBlock: Boolean = False;
      Applied: Boolean = False): TMinMaxSizesResult; static; inline;
  end;

  { from logical to physical and back, within a box of OuterSize }
  TWritingModeConverter = record
    Mode: TWritingDirectionMode;
    OuterSize: TPhysicalSize;
    class function Create(const AMode: TWritingDirectionMode; const AOuterSize: TPhysicalSize): TWritingModeConverter;
      overload; static; inline;
    class function Create(const AMode: TWritingDirectionMode; const AOuterSize: TLogicalSize): TWritingModeConverter;
      overload; static; inline;
    { InnerSize: of what is at Offset, as the corner that counts may be another
      one }
    function ToLogical(const Offset: TPhysicalOffset; const InnerSize: TPhysicalSize): TLogicalOffset; overload;
    function ToLogical(const Size: TPhysicalSize): TLogicalSize; overload; inline;
    function ToLogical(const Rect: TPhysicalRect): TLogicalRect; overload;
    function ToPhysical(const Offset: TLogicalOffset; const InnerSize: TPhysicalSize): TPhysicalOffset; overload;
    function ToPhysical(const Size: TLogicalSize): TPhysicalSize; overload; inline;
    function ToPhysical(const Rect: TLogicalRect): TPhysicalRect; overload;
  end;

  { which side of a box is at the point }
  TInlineEdge = (kInlineStart, kInlineCenter, kInlineEnd);
  TBlockEdge = (kBlockStart, kBlockCenter, kBlockEnd);
  TLogicalAlignmentDirection = (kBlock, kInline);
  THorizontalEdge = (kLeft, kHorizontalCenter, kRight);
  TVerticalEdge = (kTop, kVerticalCenter, kBottom);

  { as it is on the screen }
  TPhysicalStaticPosition = record
    Offset: TPhysicalOffset;
    HorizontalEdge: THorizontalEdge;
    VerticalEdge: TVerticalEdge;
    AlignSelfIsHorizontal: Boolean;
  end;

  { where a box would be if it were not placed by hand, and which side of it is there }
  TLogicalStaticPosition = record
    Offset: TLogicalOffset;
    InlineEdge: TInlineEdge;
    BlockEdge: TBlockEdge;
    AlignSelfDirection: TLogicalAlignmentDirection;
    class function Create(const AOffset: TLogicalOffset; AInlineEdge: TInlineEdge = TInlineEdge.kInlineStart;
      ABlockEdge: TBlockEdge = TBlockEdge.kBlockStart;
      AAlignSelf: TLogicalAlignmentDirection = TLogicalAlignmentDirection.kBlock): TLogicalStaticPosition; static;
    class function FromPhysical(const Position: TPhysicalStaticPosition;
      const Converter: TWritingModeConverter): TLogicalStaticPosition; static;
    function ToPhysical(const Converter: TWritingModeConverter): TPhysicalStaticPosition;
  end;

  { of a box before its children are laid out }
  TFragmentGeometry = record
    BorderBoxSize: TLogicalSize;
    Border, Scrollbar, Padding: TBoxStrut;
  end;

const
  kIndefiniteLogicalSize: TLogicalSize = (InlineSize: (FValue: -64); BlockSize: (FValue: -64));

{ turns width and height as Mode says }
function ToLogicalSize(const Size: TPhysicalSize; Mode: TWritingMode): TLogicalSize; inline;
function ToLogicalStrut(const Strut: TPhysicalBoxStrut; const Mode: TWritingDirectionMode): TBoxStrut;
{ to whole pixels, as it is drawn: neighbours stay neighbours }
function ToPixelSnappedRect(const R: TPhysicalRect): TRect;
function ToEnclosingRect(const R: TPhysicalRect): TRect;
{ the same ratio, or nearly }
function LayoutRatioFromSizeF(const Ratio: TSizeF): TPhysicalSize;
function MaxUnit(const A, B: TLayoutUnit): TLayoutUnit; inline;
function MinUnit(const A, B: TLayoutUnit): TLayoutUnit; inline;

implementation

uses Math;

function MaxUnit(const A, B: TLayoutUnit): TLayoutUnit;
begin
  if A < B then Result := B else Result := A;
end;

function MinUnit(const A, B: TLayoutUnit): TLayoutUnit;
begin
  if B < A then Result := B else Result := A;
end;

{ swaps the two }
procedure Exchange(var A, B: TLayoutUnit);
var Kept: TLayoutUnit;
begin
  Kept := A;
  A := B;
  B := Kept;
end;

{ --- TPhysicalSize --- }

class function TPhysicalSize.Create(const AWidth, AHeight: TLayoutUnit): TPhysicalSize;
begin
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

function TPhysicalSize.IsEmpty: Boolean;
begin
  Result := Width.IsZero or Height.IsZero;
end;

function TPhysicalSize.IsZero: Boolean;
begin
  Result := Width.IsZero and Height.IsZero;
end;

function TPhysicalSize.HasFraction: Boolean;
begin
  Result := Width.HasFraction or Height.HasFraction;
end;

function TPhysicalSize.FitToAspectRatio(const Aspect: TPhysicalSize; Grows: Boolean): TPhysicalSize;
var ConstrainedHeight: TLayoutUnit;
begin
  { the height that goes with this width }
  ConstrainedHeight := Width.MulDiv(Aspect.Height, Aspect.Width);
  { it does not fit: then the height is what counts }
  if Grows and (ConstrainedHeight < Height) or not Grows and (ConstrainedHeight > Height) then
    Result := TPhysicalSize.Create(Height.MulDiv(Aspect.Width, Aspect.Height), Height)
  else Result := TPhysicalSize.Create(Width, ConstrainedHeight);
end;

class operator TPhysicalSize.Equal(const A, B: TPhysicalSize): Boolean;
begin
  Result := (A.Width = B.Width) and (A.Height = B.Height);
end;

class operator TPhysicalSize.NotEqual(const A, B: TPhysicalSize): Boolean;
begin
  Result := not (A = B);
end;

function LayoutRatioFromSizeF(const Ratio: TSizeF): TPhysicalSize;
var Initial, X: Single; H0, H1, H2, K0, K1, K2, A: Int64; I: LongInt;
begin
  { good enough if both numbers are layout units as they are }
  Result := TPhysicalSize.Create(LayoutUnit(Ratio.Width), LayoutUnit(Ratio.Height));
  if (Result.Width.ToFloat = Ratio.Width) and (Result.Height.ToFloat = Ratio.Height) or Ratio.IsEmpty then Exit;
  if Ratio.Width = Ratio.Height then Exit(TPhysicalSize.Create(LayoutUnit(1), LayoutUnit(1)));
  { by continued fractions }
  Initial := Ratio.AspectRatio;
  X := Initial;
  H0 := 0;
  H1 := 1;
  K0 := 1;
  K1 := 0;
  { each step gives a better fraction. The one before it is kept for the next }
  for I := 1 to 16 do
  begin
    if IsNan(X) or IsInfinite(X) then Break;
    { exact enough }
    if (K1 <> 0) and (Abs(Initial - Single(Single(H1) / K1)) < 0.000001) then Break;
    if X >= High(LongInt) then Break;
    A := Math.Floor(X);
    H2 := H1 * A + H0;
    K2 := K1 * A + K0;
    { the numbers would get too large }
    if (H2 >= High(LongInt)) or (K2 >= High(LongInt)) then Break;
    H0 := H1;
    K0 := K1;
    H1 := H2;
    K1 := K2;
    if X = A then Break;
    X := 1 / Single(X - A);
  end;
  { there is no ratio that could be written }
  if (H1 = 0) or (K1 = 0) then Exit;
  Result := TPhysicalSize.Create(TLayoutUnit.FromRawValue(H1), TLayoutUnit.FromRawValue(K1));
end;

{ --- TPhysicalOffset --- }

class function TPhysicalOffset.Create(const ALeft, ATop: TLayoutUnit): TPhysicalOffset;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
end;

function TPhysicalOffset.IsZero: Boolean;
begin
  Result := Left.IsZero and Top.IsZero;
end;

class operator TPhysicalOffset.Negative(const A: TPhysicalOffset): TPhysicalOffset;
begin
  Result.Left := -A.Left;
  Result.Top := -A.Top;
end;

class operator TPhysicalOffset.Add(const A, B: TPhysicalOffset): TPhysicalOffset;
begin
  Result.Left := A.Left + B.Left;
  Result.Top := A.Top + B.Top;
end;

class operator TPhysicalOffset.Add(const A: TPhysicalOffset; const B: TPhysicalSize): TPhysicalOffset;
begin
  Result.Left := A.Left + B.Width;
  Result.Top := A.Top + B.Height;
end;

class operator TPhysicalOffset.Subtract(const A, B: TPhysicalOffset): TPhysicalOffset;
begin
  Result.Left := A.Left - B.Left;
  Result.Top := A.Top - B.Top;
end;

class operator TPhysicalOffset.Equal(const A, B: TPhysicalOffset): Boolean;
begin
  Result := (A.Left = B.Left) and (A.Top = B.Top);
end;

class operator TPhysicalOffset.NotEqual(const A, B: TPhysicalOffset): Boolean;
begin
  Result := not (A = B);
end;

{ --- TPhysicalBoxStrut --- }

class function TPhysicalBoxStrut.Create(const ATop, ARight, ABottom, ALeft: TLayoutUnit): TPhysicalBoxStrut;
begin
  Result.Top := ATop;
  Result.Right := ARight;
  Result.Bottom := ABottom;
  Result.Left := ALeft;
end;

function TPhysicalBoxStrut.Offset: TPhysicalOffset;
begin
  Result := TPhysicalOffset.Create(Left, Top);
end;

function TPhysicalBoxStrut.HorizontalSum: TLayoutUnit;
begin
  Result := Left + Right;
end;

function TPhysicalBoxStrut.VerticalSum: TLayoutUnit;
begin
  Result := Top + Bottom;
end;

function TPhysicalBoxStrut.IsZero: Boolean;
begin
  Result := Top.IsZero and Right.IsZero and Bottom.IsZero and Left.IsZero;
end;

procedure TPhysicalBoxStrut.Unite(const Other: TPhysicalBoxStrut);
begin
  Top := MaxUnit(Top, Other.Top);
  Right := MaxUnit(Right, Other.Right);
  Bottom := MaxUnit(Bottom, Other.Bottom);
  Left := MaxUnit(Left, Other.Left);
end;

class operator TPhysicalBoxStrut.Negative(const A: TPhysicalBoxStrut): TPhysicalBoxStrut;
begin
  Result := TPhysicalBoxStrut.Create(-A.Top, -A.Right, -A.Bottom, -A.Left);
end;

class operator TPhysicalBoxStrut.Add(const A, B: TPhysicalBoxStrut): TPhysicalBoxStrut;
begin
  Result := TPhysicalBoxStrut.Create(A.Top + B.Top, A.Right + B.Right, A.Bottom + B.Bottom, A.Left + B.Left);
end;

class operator TPhysicalBoxStrut.Subtract(const A, B: TPhysicalBoxStrut): TPhysicalBoxStrut;
begin
  Result := TPhysicalBoxStrut.Create(A.Top - B.Top, A.Right - B.Right, A.Bottom - B.Bottom, A.Left - B.Left);
end;

class operator TPhysicalBoxStrut.Equal(const A, B: TPhysicalBoxStrut): Boolean;
begin
  Result := (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom) and (A.Left = B.Left);
end;

function ToLogicalStrut(const Strut: TPhysicalBoxStrut; const Mode: TWritingDirectionMode): TBoxStrut;
begin
  with Strut do
    { where lines and blocks begin differs from mode to mode }
    case Mode.WritingMode of
      TWritingMode.kHorizontalTb: Result := TBoxStrut.Create(Left, Right, Top, Bottom);
      TWritingMode.kVerticalRl, TWritingMode.kSidewaysRl: Result := TBoxStrut.Create(Top, Bottom, Right, Left);
      TWritingMode.kVerticalLr: Result := TBoxStrut.Create(Top, Bottom, Left, Right);
      TWritingMode.kSidewaysLr: Result := TBoxStrut.Create(Bottom, Top, Left, Right);
    end;
  { only the two ends of the lines change }
  if Mode.IsRtl then Exchange(Result.InlineStart, Result.InlineEnd);
end;

{ --- TPhysicalRect --- }

class function TPhysicalRect.Create(const AOffset: TPhysicalOffset; const ASize: TPhysicalSize): TPhysicalRect;
begin
  Result.Offset := AOffset;
  Result.Size := ASize;
end;

class function TPhysicalRect.Create(const ALeft, ATop, AWidth, AHeight: TLayoutUnit): TPhysicalRect;
begin
  Result.Offset := TPhysicalOffset.Create(ALeft, ATop);
  Result.Size := TPhysicalSize.Create(AWidth, AHeight);
end;

class function TPhysicalRect.EnclosingRect(const R: TRectF): TPhysicalRect;
begin
  { outwards on all sides }
  Result.Offset.Left := TLayoutUnit.FromFloatFloor(R.X);
  Result.Offset.Top := TLayoutUnit.FromFloatFloor(R.Y);
  Result.Size.Width := TLayoutUnit.FromFloatCeil(R.Right) - Result.Offset.Left;
  Result.Size.Height := TLayoutUnit.FromFloatCeil(R.Bottom) - Result.Offset.Top;
end;

function TPhysicalRect.GetRight: TLayoutUnit;
begin
  Result := Offset.Left + Size.Width;
end;

function TPhysicalRect.GetBottom: TLayoutUnit;
begin
  Result := Offset.Top + Size.Height;
end;

function TPhysicalRect.IsEmpty: Boolean;
begin
  Result := Size.IsEmpty;
end;

function TPhysicalRect.Contains(const Other: TPhysicalRect): Boolean;
begin
  Result := (Left <= Other.Left) and (Top <= Other.Top) and (Right >= Other.Right) and (Bottom >= Other.Bottom);
end;

function TPhysicalRect.Contains(const Point: TPhysicalOffset): Boolean;
begin
  Result := (Point.Left >= Left) and (Point.Left < Right) and (Point.Top >= Top) and (Point.Top < Bottom);
end;

function TPhysicalRect.Intersects(const Other: TPhysicalRect): Boolean;
begin
  Result := not IsEmpty and not Other.IsEmpty and (Left < Other.Right) and (Other.Left < Right) and
    (Top < Other.Bottom) and (Other.Top < Bottom);
end;

procedure TPhysicalRect.Unite(const Other: TPhysicalRect);
begin
  { an empty one adds nothing }
  if Other.IsEmpty then Exit;
  if IsEmpty then Self := Other else UniteEvenIfEmpty(Other);
end;

procedure TPhysicalRect.UniteIfNonZero(const Other: TPhysicalRect);
begin
  if Other.Size.IsZero then Exit;
  if Size.IsZero then Self := Other else UniteEvenIfEmpty(Other);
end;

procedure TPhysicalRect.UniteEvenIfEmpty(const Other: TPhysicalRect);
var NewRight, NewBottom: TLayoutUnit;
begin
  { taken from the far sides, so that they stay exact }
  NewRight := MaxUnit(Right, Other.Right);
  NewBottom := MaxUnit(Bottom, Other.Bottom);
  Size := TPhysicalSize.Create(NewRight - MinUnit(Left, Other.Left), NewBottom - MinUnit(Top, Other.Top));
  { the right and lower sides are to be right even if the size was too large }
  Offset := TPhysicalOffset.Create(NewRight - Size.Width, NewBottom - Size.Height);
end;

procedure TPhysicalRect.Intersect(const Other: TPhysicalRect);
begin
  if not InclusiveIntersect(Other) or IsEmpty then Self := Default(TPhysicalRect);
end;

function TPhysicalRect.InclusiveIntersect(const Other: TPhysicalRect): Boolean;
var NewOffset, NewEnd: TPhysicalOffset;
begin
  { the greater of the starts and the lesser of the ends }
  NewOffset := TPhysicalOffset.Create(MaxUnit(Left, Other.Left), MaxUnit(Top, Other.Top));
  NewEnd := TPhysicalOffset.Create(MinUnit(Right, Other.Right), MinUnit(Bottom, Other.Bottom));
  Result := (NewOffset.Left <= NewEnd.Left) and (NewOffset.Top <= NewEnd.Top);
  if not Result then
  begin
    Self := Default(TPhysicalRect);
    Exit;
  end;
  Offset := NewOffset;
  Size := TPhysicalSize.Create(NewEnd.Left - NewOffset.Left, NewEnd.Top - NewOffset.Top);
end;

procedure TPhysicalRect.Expand(const Strut: TPhysicalBoxStrut);
begin
  { outwards, so the corner goes the other way }
  Offset.Top := Offset.Top - Strut.Top;
  Offset.Left := Offset.Left - Strut.Left;
  Size.Width := Size.Width + Strut.HorizontalSum;
  Size.Height := Size.Height + Strut.VerticalSum;
end;

procedure TPhysicalRect.Contract(const Strut: TPhysicalBoxStrut);
begin
  Expand(-Strut);
end;

procedure TPhysicalRect.Inflate(const D: TLayoutUnit);
begin
  Expand(TPhysicalBoxStrut.Create(D, D, D, D));
end;

function TPhysicalRect.ToRectF: TRectF;
begin
  Result := TRectF.Create(Left.ToFloat, Top.ToFloat, Width.ToFloat, Height.ToFloat);
end;

function TPhysicalRect.ExpandedToPixels: TPhysicalRect;
var
  L, T: TLayoutUnit;
begin
  L := LayoutUnit(Left.Floor);
  T := LayoutUnit(Top.Floor);
  Result := TPhysicalRect.Create(L, T, LayoutUnit(Right.Ceil) - L, LayoutUnit(Bottom.Ceil) - T);
end;

class operator TPhysicalRect.Add(const A: TPhysicalRect; const B: TPhysicalOffset): TPhysicalRect;
begin
  Result.Offset := A.Offset + B;
  Result.Size := A.Size;
end;

class operator TPhysicalRect.Equal(const A, B: TPhysicalRect): Boolean;
begin
  Result := (A.Offset = B.Offset) and (A.Size = B.Size);
end;

{ a size goes with its place: a box that ends where the next one begins has no
  gap to it }
function SnapSizeToPixel(const Size, Location: TLayoutUnit): LongInt;
var Fraction: TLayoutUnit;
begin
  Fraction := Location.Fraction;
  Result := (Fraction + Size).Round - Fraction.Round;
  { something thin does not vanish }
  if (Result = 0) and (Size.Abs.RawValue > 4) then
    if Size > 0 then Result := 1 else Result := -1;
end;

function ToPixelSnappedRect(const R: TPhysicalRect): TRect;
begin
  Result := TRect.Create(R.Left.Round, R.Top.Round, SnapSizeToPixel(R.Width, R.Left),
    SnapSizeToPixel(R.Height, R.Top));
end;

function ToEnclosingRect(const R: TPhysicalRect): TRect;
begin
  Result := TRect.Create(R.Left.Floor, R.Top.Floor, R.Right.Ceil - R.Left.Floor, R.Bottom.Ceil - R.Top.Floor);
end;

{ --- TBoxStrut --- }

class function TBoxStrut.Create(const AInlineStart, AInlineEnd, ABlockStart, ABlockEnd: TLayoutUnit): TBoxStrut;
begin
  Result.InlineStart := AInlineStart;
  Result.InlineEnd := AInlineEnd;
  Result.BlockStart := ABlockStart;
  Result.BlockEnd := ABlockEnd;
end;

function TBoxStrut.LineLeft(Direction: TTextDirection): TLayoutUnit;
begin
  if Direction = TTextDirection.kLtr then Result := InlineStart else Result := InlineEnd;
end;

function TBoxStrut.LineRight(Direction: TTextDirection): TLayoutUnit;
begin
  if Direction = TTextDirection.kLtr then Result := InlineEnd else Result := InlineStart;
end;

function TBoxStrut.InlineSum: TLayoutUnit;
begin
  Result := InlineStart + InlineEnd;
end;

function TBoxStrut.BlockSum: TLayoutUnit;
begin
  Result := BlockStart + BlockEnd;
end;

function TBoxStrut.IsEmpty: Boolean;
begin
  Result := InlineStart.IsZero and InlineEnd.IsZero and BlockStart.IsZero and BlockEnd.IsZero;
end;

procedure TBoxStrut.Intersect(const Other: TBoxStrut);
begin
  InlineStart := MinUnit(InlineStart, Other.InlineStart);
  InlineEnd := MinUnit(InlineEnd, Other.InlineEnd);
  BlockStart := MinUnit(BlockStart, Other.BlockStart);
  BlockEnd := MinUnit(BlockEnd, Other.BlockEnd);
end;

function TBoxStrut.ToPhysical(const Mode: TWritingDirectionMode): TPhysicalBoxStrut;
{ the two ends of the line, from left or top }
var First, Last: TLayoutUnit;
begin
  First := InlineStart;
  Last := InlineEnd;
  if Mode.IsRtl then Exchange(First, Last);
  case Mode.WritingMode of
    TWritingMode.kHorizontalTb: Result := TPhysicalBoxStrut.Create(BlockStart, Last, BlockEnd, First);
    TWritingMode.kVerticalRl, TWritingMode.kSidewaysRl:
      Result := TPhysicalBoxStrut.Create(First, BlockStart, Last, BlockEnd);
    TWritingMode.kVerticalLr: Result := TPhysicalBoxStrut.Create(First, BlockEnd, Last, BlockStart);
    TWritingMode.kSidewaysLr: Result := TPhysicalBoxStrut.Create(Last, BlockEnd, First, BlockStart);
  end;
end;

class operator TBoxStrut.Add(const A, B: TBoxStrut): TBoxStrut;
begin
  Result := TBoxStrut.Create(A.InlineStart + B.InlineStart, A.InlineEnd + B.InlineEnd, A.BlockStart + B.BlockStart,
    A.BlockEnd + B.BlockEnd);
end;

class operator TBoxStrut.Subtract(const A, B: TBoxStrut): TBoxStrut;
begin
  Result := TBoxStrut.Create(A.InlineStart - B.InlineStart, A.InlineEnd - B.InlineEnd, A.BlockStart - B.BlockStart,
    A.BlockEnd - B.BlockEnd);
end;

class operator TBoxStrut.Equal(const A, B: TBoxStrut): Boolean;
begin
  Result := (A.InlineStart = B.InlineStart) and (A.InlineEnd = B.InlineEnd) and (A.BlockStart = B.BlockStart) and
    (A.BlockEnd = B.BlockEnd);
end;

{ --- TLineBoxStrut --- }

class function TLineBoxStrut.Create(const Strut: TBoxStrut; IsFlippedLines: Boolean): TLineBoxStrut;
begin
  Result.InlineStart := Strut.InlineStart;
  Result.InlineEnd := Strut.InlineEnd;
  Result.LineOver := Strut.BlockStart;
  Result.LineUnder := Strut.BlockEnd;
  if IsFlippedLines then Exchange(Result.LineOver, Result.LineUnder);
end;

function TLineBoxStrut.ToBoxStrut(IsFlippedLines: Boolean): TBoxStrut;
begin
  Result := TBoxStrut.Create(InlineStart, InlineEnd, LineOver, LineUnder);
  if IsFlippedLines then Exchange(Result.BlockStart, Result.BlockEnd);
end;

function TLineBoxStrut.InlineSum: TLayoutUnit;
begin
  Result := InlineStart + InlineEnd;
end;

function TLineBoxStrut.BlockSum: TLayoutUnit;
begin
  Result := LineOver + LineUnder;
end;

function TLineBoxStrut.IsEmpty: Boolean;
begin
  Result := InlineStart.IsZero and InlineEnd.IsZero and LineOver.IsZero and LineUnder.IsZero;
end;

{ --- TLogicalSize --- }

class function TLogicalSize.Create(const AInlineSize, ABlockSize: TLayoutUnit): TLogicalSize;
begin
  Result.InlineSize := AInlineSize;
  Result.BlockSize := ABlockSize;
end;

function TLogicalSize.IsEmpty: Boolean;
begin
  Result := InlineSize.IsZero or BlockSize.IsZero;
end;

function TLogicalSize.ClampNegativeToZero: TLogicalSize;
begin
  Result := TLogicalSize.Create(InlineSize.ClampNegativeToZero, BlockSize.ClampNegativeToZero);
end;

function TLogicalSize.ClampIndefiniteToZero: TLogicalSize;
begin
  Result := TLogicalSize.Create(InlineSize.ClampIndefiniteToZero, BlockSize.ClampIndefiniteToZero);
end;

function TLogicalSize.ToPhysical(Mode: TWritingMode): TPhysicalSize;
begin
  { lines from left to right: the width is along them }
  if IsHorizontalWritingMode(Mode) then Result := TPhysicalSize.Create(InlineSize, BlockSize)
  else Result := TPhysicalSize.Create(BlockSize, InlineSize);
end;

class operator TLogicalSize.Add(const A: TLogicalSize; const B: TBoxStrut): TLogicalSize;
begin
  Result := TLogicalSize.Create(A.InlineSize + B.InlineSum, A.BlockSize + B.BlockSum);
end;

class operator TLogicalSize.Subtract(const A: TLogicalSize; const B: TBoxStrut): TLogicalSize;
begin
  Result := TLogicalSize.Create(A.InlineSize - B.InlineSum, A.BlockSize - B.BlockSum);
end;

class operator TLogicalSize.Equal(const A, B: TLogicalSize): Boolean;
begin
  Result := (A.InlineSize = B.InlineSize) and (A.BlockSize = B.BlockSize);
end;

class operator TLogicalSize.NotEqual(const A, B: TLogicalSize): Boolean;
begin
  Result := not (A = B);
end;

function ToLogicalSize(const Size: TPhysicalSize; Mode: TWritingMode): TLogicalSize;
begin
  if IsHorizontalWritingMode(Mode) then Result := TLogicalSize.Create(Size.Width, Size.Height)
  else Result := TLogicalSize.Create(Size.Height, Size.Width);
end;

{ --- TLogicalOffset --- }

class function TLogicalOffset.Create(const AInlineOffset, ABlockOffset: TLayoutUnit): TLogicalOffset;
begin
  Result.InlineOffset := AInlineOffset;
  Result.BlockOffset := ABlockOffset;
end;

class operator TLogicalOffset.Add(const A, B: TLogicalOffset): TLogicalOffset;
begin
  Result.InlineOffset := A.InlineOffset + B.InlineOffset;
  Result.BlockOffset := A.BlockOffset + B.BlockOffset;
end;

class operator TLogicalOffset.Add(const A: TLogicalOffset; const B: TLogicalSize): TLogicalOffset;
begin
  Result.InlineOffset := A.InlineOffset + B.InlineSize;
  Result.BlockOffset := A.BlockOffset + B.BlockSize;
end;

class operator TLogicalOffset.Subtract(const A, B: TLogicalOffset): TLogicalOffset;
begin
  Result.InlineOffset := A.InlineOffset - B.InlineOffset;
  Result.BlockOffset := A.BlockOffset - B.BlockOffset;
end;

class operator TLogicalOffset.Equal(const A, B: TLogicalOffset): Boolean;
begin
  Result := (A.InlineOffset = B.InlineOffset) and (A.BlockOffset = B.BlockOffset);
end;

class operator TLogicalOffset.NotEqual(const A, B: TLogicalOffset): Boolean;
begin
  Result := not (A = B);
end;

{ --- TLogicalRect --- }

class function TLogicalRect.Create(const AOffset: TLogicalOffset; const ASize: TLogicalSize): TLogicalRect;
begin
  Result.Offset := AOffset;
  Result.Size := ASize;
end;

class function TLogicalRect.Create(const AInline, ABlock, AInlineSize, ABlockSize: TLayoutUnit): TLogicalRect;
begin
  Result.Offset := TLogicalOffset.Create(AInline, ABlock);
  Result.Size := TLogicalSize.Create(AInlineSize, ABlockSize);
end;

function TLogicalRect.IsEmpty: Boolean;
begin
  Result := Size.IsEmpty;
end;

function TLogicalRect.InlineEndOffset: TLayoutUnit;
begin
  Result := Offset.InlineOffset + Size.InlineSize;
end;

function TLogicalRect.BlockEndOffset: TLayoutUnit;
begin
  Result := Offset.BlockOffset + Size.BlockSize;
end;

procedure TLogicalRect.Unite(const Other: TLogicalRect);
begin
  if Other.IsEmpty then Exit;
  if IsEmpty then Self := Other else UniteEvenIfEmpty(Other);
end;

procedure TLogicalRect.UniteEvenIfEmpty(const Other: TLogicalRect);
var NewEnd: TLogicalOffset;
begin
  { the ends first, as above for the physical one }
  NewEnd := TLogicalOffset.Create(MaxUnit(InlineEndOffset, Other.InlineEndOffset),
    MaxUnit(BlockEndOffset, Other.BlockEndOffset));
  Size := TLogicalSize.Create(NewEnd.InlineOffset - MinUnit(Offset.InlineOffset, Other.Offset.InlineOffset),
    NewEnd.BlockOffset - MinUnit(Offset.BlockOffset, Other.Offset.BlockOffset));
  Offset := TLogicalOffset.Create(NewEnd.InlineOffset - Size.InlineSize, NewEnd.BlockOffset - Size.BlockSize);
end;

procedure TLogicalRect.Contract(const Strut: TBoxStrut);
begin
  Offset.InlineOffset := Offset.InlineOffset + Strut.InlineStart;
  Offset.BlockOffset := Offset.BlockOffset + Strut.BlockStart;
  Size := Size - Strut;
end;

procedure TLogicalRect.ShiftInlineStartEdgeTo(const Edge: TLayoutUnit);
begin
  { the end stays, so the size changes }
  Size.InlineSize := (InlineEndOffset - Edge).ClampNegativeToZero;
  Offset.InlineOffset := Edge;
end;

procedure TLogicalRect.ShiftBlockStartEdgeTo(const Edge: TLayoutUnit);
begin
  Size.BlockSize := (BlockEndOffset - Edge).ClampNegativeToZero;
  Offset.BlockOffset := Edge;
end;

procedure TLogicalRect.ShiftInlineEndEdgeTo(const Edge: TLayoutUnit);
begin
  Size.InlineSize := (Edge - Offset.InlineOffset).ClampNegativeToZero;
end;

procedure TLogicalRect.ShiftBlockEndEdgeTo(const Edge: TLayoutUnit);
begin
  Size.BlockSize := (Edge - Offset.BlockOffset).ClampNegativeToZero;
end;

{ --- TMarginStrut --- }

procedure TMarginStrut.Append(const Value: TLayoutUnit; IsQuirky: Boolean);
begin
  { at the beginning of a body or a cell those of the browser do not count }
  if IsQuirkyContainerStart and IsQuirky or TrimLeadingMargins then Exit;
  { the least negative one is kept apart from the greatest positive one }
  if Value < 0 then NegativeMargin := MinUnit(Value, NegativeMargin)
  else if IsQuirky then QuirkyPositiveMargin := MaxUnit(Value, QuirkyPositiveMargin)
  else PositiveMargin := MaxUnit(Value, PositiveMargin);
end;

function TMarginStrut.Sum: TLayoutUnit;
begin
  if DiscardMargins then Result := LayoutUnit(0)
  { a negative margin takes from the positive one }
  else Result := MaxUnit(QuirkyPositiveMargin, PositiveMargin) + NegativeMargin;
end;

function TMarginStrut.QuirkyContainerSum: TLayoutUnit;
begin
  if DiscardMargins then Result := LayoutUnit(0) else Result := PositiveMargin + NegativeMargin;
end;

function TMarginStrut.IsEmpty: Boolean;
begin
  Result := DiscardMargins or PositiveMargin.IsZero and NegativeMargin.IsZero and QuirkyPositiveMargin.IsZero;
end;

class operator TMarginStrut.Equal(const A, B: TMarginStrut): Boolean;
begin
  Result := (A.PositiveMargin = B.PositiveMargin) and (A.NegativeMargin = B.NegativeMargin) and
    (A.QuirkyPositiveMargin = B.QuirkyPositiveMargin) and (A.DiscardMargins = B.DiscardMargins) and
    (A.TrimLeadingMargins = B.TrimLeadingMargins) and (A.IsQuirkyContainerStart = B.IsQuirkyContainerStart);
end;

{ --- TBfcOffset, TBfcRect --- }

class function TBfcOffset.Create(const ALineOffset, ABlockOffset: TLayoutUnit): TBfcOffset;
begin
  Result.LineOffset := ALineOffset;
  Result.BlockOffset := ABlockOffset;
end;

class operator TBfcOffset.Add(const A, B: TBfcOffset): TBfcOffset;
begin
  Result.LineOffset := A.LineOffset + B.LineOffset;
  Result.BlockOffset := A.BlockOffset + B.BlockOffset;
end;

class operator TBfcOffset.Equal(const A, B: TBfcOffset): Boolean;
begin
  Result := (A.LineOffset = B.LineOffset) and (A.BlockOffset = B.BlockOffset);
end;

class function TBfcRect.Create(const AStart, AEnd: TBfcOffset): TBfcRect;
begin
  { floats need rectangles that are not turned round }
  Assert((AEnd.LineOffset >= AStart.LineOffset) and (AEnd.BlockOffset >= AStart.BlockOffset));
  Result.StartOffset := AStart;
  Result.EndOffset := AEnd;
end;

function TBfcRect.BlockSize: TLayoutUnit;
begin
  { without end minus something is still without end }
  if EndOffset.BlockOffset = TLayoutUnit.Max then Result := TLayoutUnit.Max
  else Result := EndOffset.BlockOffset - StartOffset.BlockOffset;
end;

function TBfcRect.InlineSize: TLayoutUnit;
begin
  if EndOffset.LineOffset <> TLayoutUnit.Max then Result := EndOffset.LineOffset - StartOffset.LineOffset
  else if StartOffset.LineOffset = TLayoutUnit.Max then Result := LayoutUnit(0)
  else Result := TLayoutUnit.Max;
end;

class operator TBfcRect.Equal(const A, B: TBfcRect): Boolean;
begin
  Result := (A.StartOffset = B.StartOffset) and (A.EndOffset = B.EndOffset);
end;

{ --- TMinMaxSizes --- }

class function TMinMaxSizes.Create(const AMin, AMax: TLayoutUnit): TMinMaxSizes;
begin
  Result.MinSize := AMin;
  Result.MaxSize := AMax;
end;

class function TMinMaxSizes.Create(const Both: TLayoutUnit): TMinMaxSizes;
begin
  Result.MinSize := Both;
  Result.MaxSize := Both;
end;

function TMinMaxSizes.IsEmpty: Boolean;
begin
  Result := MinSize.IsZero and (MaxSize = TLayoutUnit.Max);
end;

procedure TMinMaxSizes.Encompass(const Other: TMinMaxSizes);
begin
  MinSize := MaxUnit(MinSize, Other.MinSize);
  MaxSize := MaxUnit(MaxSize, Other.MaxSize);
end;

procedure TMinMaxSizes.Encompass(const Value: TLayoutUnit);
begin
  MinSize := MaxUnit(MinSize, Value);
  MaxSize := MaxUnit(MaxSize, Value);
end;

procedure TMinMaxSizes.Constrain(const Value: TLayoutUnit);
begin
  MinSize := MinUnit(MinSize, Value);
  MaxSize := MinUnit(MaxSize, Value);
end;

function TMinMaxSizes.ShrinkToFit(const Available: TLayoutUnit): TLayoutUnit;
begin
  Assert(MaxSize >= MinSize);
  Result := MinUnit(MaxSize, MaxUnit(MinSize, Available));
end;

function TMinMaxSizes.ClampSizeToMinAndMax(const Size: TLayoutUnit): TLayoutUnit;
begin
  { the lower limit is looked at last }
  Result := MaxUnit(MinSize, MinUnit(Size, MaxSize));
end;

class operator TMinMaxSizes.Add(const A, B: TMinMaxSizes): TMinMaxSizes;
begin
  Result.MinSize := A.MinSize + B.MinSize;
  Result.MaxSize := A.MaxSize + B.MaxSize;
end;

class operator TMinMaxSizes.Add(const A: TMinMaxSizes; const B: TLayoutUnit): TMinMaxSizes;
begin
  Result.MinSize := A.MinSize + B;
  Result.MaxSize := A.MaxSize + B;
end;

class operator TMinMaxSizes.Subtract(const A: TMinMaxSizes; const B: TLayoutUnit): TMinMaxSizes;
begin
  Result.MinSize := A.MinSize - B;
  Result.MaxSize := A.MaxSize - B;
end;

class operator TMinMaxSizes.Equal(const A, B: TMinMaxSizes): Boolean;
begin
  Result := (A.MinSize = B.MinSize) and (A.MaxSize = B.MaxSize);
end;

class function TMinMaxSizesResult.Create(const ASizes: TMinMaxSizes; DependsOnBlock, Applied: Boolean):
  TMinMaxSizesResult;
begin
  Result.Sizes := ASizes;
  Result.DependsOnBlockConstraints := DependsOnBlock;
  Result.AppliedAspectRatio := Applied;
end;

{ --- TWritingModeConverter --- }

class function TWritingModeConverter.Create(const AMode: TWritingDirectionMode;
  const AOuterSize: TPhysicalSize): TWritingModeConverter;
begin
  Result.Mode := AMode;
  Result.OuterSize := AOuterSize;
end;

class function TWritingModeConverter.Create(const AMode: TWritingDirectionMode;
  const AOuterSize: TLogicalSize): TWritingModeConverter;
begin
  Result.Mode := AMode;
  Result.OuterSize := AOuterSize.ToPhysical(AMode.WritingMode);
end;

{ from the other side the size of the thing itself has to come off too }
function TWritingModeConverter.ToLogical(const Offset: TPhysicalOffset; const InnerSize: TPhysicalSize):
  TLogicalOffset;
var X, Y: TLayoutUnit;
begin
  X := Offset.Left;
  Y := Offset.Top;
  if Mode.IsFlippedX then X := OuterSize.Width - X - InnerSize.Width;
  if Mode.IsFlippedY then Y := OuterSize.Height - Y - InnerSize.Height;
  { for lines from above to below the two change places }
  if Mode.IsHorizontal then Result := TLogicalOffset.Create(X, Y) else Result := TLogicalOffset.Create(Y, X);
end;

function TWritingModeConverter.ToLogical(const Size: TPhysicalSize): TLogicalSize;
begin
  Result := ToLogicalSize(Size, Mode.WritingMode);
end;

function TWritingModeConverter.ToLogical(const Rect: TPhysicalRect): TLogicalRect;
begin
  Result.Offset := ToLogical(Rect.Offset, Rect.Size);
  Result.Size := ToLogical(Rect.Size);
end;

function TWritingModeConverter.ToPhysical(const Offset: TLogicalOffset; const InnerSize: TPhysicalSize):
  TPhysicalOffset;
begin
  { the same steps the other way round }
  if Mode.IsHorizontal then Result := TPhysicalOffset.Create(Offset.InlineOffset, Offset.BlockOffset)
  else Result := TPhysicalOffset.Create(Offset.BlockOffset, Offset.InlineOffset);
  if Mode.IsFlippedX then Result.Left := OuterSize.Width - Result.Left - InnerSize.Width;
  if Mode.IsFlippedY then Result.Top := OuterSize.Height - Result.Top - InnerSize.Height;
end;

function TWritingModeConverter.ToPhysical(const Size: TLogicalSize): TPhysicalSize;
begin
  Result := Size.ToPhysical(Mode.WritingMode);
end;

function TWritingModeConverter.ToPhysical(const Rect: TLogicalRect): TPhysicalRect;
begin
  Result.Size := ToPhysical(Rect.Size);
  Result.Offset := ToPhysical(Rect.Offset, Result.Size);
end;

{ --- TLogicalStaticPosition --- }

class function TLogicalStaticPosition.Create(const AOffset: TLogicalOffset; AInlineEdge: TInlineEdge;
  ABlockEdge: TBlockEdge; AAlignSelf: TLogicalAlignmentDirection): TLogicalStaticPosition;
begin
  Result.Offset := AOffset;
  Result.InlineEdge := AInlineEdge;
  Result.BlockEdge := ABlockEdge;
  Result.AlignSelfDirection := AAlignSelf;
end;

{ 0, 1, 2 for start, centre, end; and the same from the other side }
function Turned(Edge: LongInt; IsFlipped: Boolean): LongInt; inline;
begin
  if IsFlipped then Result := 2 - Edge else Result := Edge;
end;

class function TLogicalStaticPosition.FromPhysical(const Position: TPhysicalStaticPosition;
  const Converter: TWritingModeConverter): TLogicalStaticPosition;
var X, Y: LongInt;
begin
  { a point has no size }
  Result.Offset := Converter.ToLogical(Position.Offset, Default(TPhysicalSize));
  X := Turned(Ord(Position.HorizontalEdge), Converter.Mode.IsFlippedX);
  Y := Turned(Ord(Position.VerticalEdge), Converter.Mode.IsFlippedY);
  if Converter.Mode.IsHorizontal then
  begin
    Result.InlineEdge := TInlineEdge(X);
    Result.BlockEdge := TBlockEdge(Y);
  end
  else
  begin
    Result.InlineEdge := TInlineEdge(Y);
    Result.BlockEdge := TBlockEdge(X);
  end;
  { is align-self along the lines of this mode, or across? }
  if Position.AlignSelfIsHorizontal = Converter.Mode.IsHorizontal then
    Result.AlignSelfDirection := TLogicalAlignmentDirection.kInline
  else Result.AlignSelfDirection := TLogicalAlignmentDirection.kBlock;
end;

function TLogicalStaticPosition.ToPhysical(const Converter: TWritingModeConverter): TPhysicalStaticPosition;
var X, Y: LongInt;
begin
  Result.Offset := Converter.ToPhysical(Offset, Default(TPhysicalSize));
  if Converter.Mode.IsHorizontal then
  begin
    X := Ord(InlineEdge);
    Y := Ord(BlockEdge);
  end
  else
  begin
    X := Ord(BlockEdge);
    Y := Ord(InlineEdge);
  end;
  Result.HorizontalEdge := THorizontalEdge(Turned(X, Converter.Mode.IsFlippedX));
  Result.VerticalEdge := TVerticalEdge(Turned(Y, Converter.Mode.IsFlippedY));
  Result.AlignSelfIsHorizontal := (AlignSelfDirection = TLogicalAlignmentDirection.kInline) =
    Converter.Mode.IsHorizontal;
end;

end.
