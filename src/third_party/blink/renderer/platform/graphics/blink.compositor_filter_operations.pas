{ blink.compositor_filter_operations - what a filter does, one after the other. After Chromium 150's
  third_party/blink/renderer/platform/graphics/compositor_filter_operations.*, cc/paint/filter_operation.cc,
  filter_operations.cc and render_surface_filters.cc. Copyright 2012-2014 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The three classes are one, which lasts as long as those who hold it.
  - Only what a page can ask for: nothing is magnified, no pixels are left out for being too faint. }
unit blink.compositor_filter_operations;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.color, skia.color_filter, skia.image_filter_types;

type
  { the filters of CSS, and one for whatever an svg filter does }
  TFilterOperationKind = (kFilterGrayscale, kFilterSepia, kFilterSaturate, kFilterHueRotate, kFilterInvert,
    kFilterOpacity, kFilterBrightness, kFilterContrast, kFilterBlur, kFilterDropShadow, kFilterReference);

  TFilterOperation = record
    Kind: TFilterOperationKind;
    { of a blur or of a shadow, how far; of a turn, how many degrees }
    Amount: Single;
    Offset: TPoint;
    Color: TSkColor4f;
    { nil changes nothing }
    Filter: ISkImageFilter;
  end;

  ICompositorFilters = interface
    ['{4D0C7C5F-6E6E-4B52-9A0B-1D9F6B8E3A27}']
    procedure Append(Kind: TFilterOperationKind; Amount: Single);
    procedure AppendDropShadow(const Offset: TPoint; Amount: Single; const Color: TSkColor4f);
    procedure AppendReference(const Filter: ISkImageFilter);
    function Count: LongInt;
    { how far all of them reach, if they are given R }
    function MapRect(const R: TRect): TRect;
    function MovesPixels: Boolean;
    function HasReferenceFilter: Boolean;
    { nil if there is nothing to do }
    function BuildImageFilter: ISkImageFilter;
  end;

function MakeCompositorFilters: ICompositorFilters;

implementation

uses skia.image_filters, skia.m44, skia.rect, libm.singles;

{ the list behind the interface; it lasts as long as somebody holds it }
type
  TCompositorFilters = class(TInterfacedObject, ICompositorFilters)
  private
    FOperations: array of TFilterOperation;
    function Add(Kind: TFilterOperationKind): LongInt;
  public
    procedure Append(Kind: TFilterOperationKind; Amount: Single);
    procedure AppendDropShadow(const Offset: TPoint; Amount: Single; const Color: TSkColor4f);
    procedure AppendReference(const Filter: ISkImageFilter);
    function Count: LongInt;
    function MapRect(const R: TRect): TRect;
    function MovesPixels: Boolean;
    function HasReferenceFilter: Boolean;
    function BuildImageFilter: ISkImageFilter;
  end;

function MakeCompositorFilters: ICompositorFilters;
begin
  Result := TCompositorFilters.Create;
end;

{ makes room for one more operation and gives its index }
function TCompositorFilters.Add(Kind: TFilterOperationKind): LongInt;
begin
  Result := System.Length(FOperations);
  SetLength(FOperations, Result + 1);
  FOperations[Result].Kind := Kind;
end;

procedure TCompositorFilters.Append(Kind: TFilterOperationKind; Amount: Single);
var
  I: LongInt;
begin
  I := Add(Kind);
  FOperations[I].Amount := Amount;
end;

{ the shadow is moved by Offset and blurred by Amount }
procedure TCompositorFilters.AppendDropShadow(const Offset: TPoint; Amount: Single; const Color: TSkColor4f);
var
  I: LongInt;
begin
  I := Add(kFilterDropShadow);
  FOperations[I].Offset := Offset;
  FOperations[I].Amount := Amount;
  FOperations[I].Color := Color;
end;

procedure TCompositorFilters.AppendReference(const Filter: ISkImageFilter);
var
  I: LongInt;
begin
  I := Add(kFilterReference);
  FOperations[I].Filter := Filter;
end;

function TCompositorFilters.Count: LongInt;
begin
  Result := System.Length(FOperations);
end;

{ how far one of Skia's filters reaches. It is asked in plain pixels, so all three matrices do nothing }
function MapImageFilterRect(const Filter: ISkImageFilter; const R: TRect): TRect;
var
  Mapping: TSkFilterMapping;
  Bounds: TSkMaybeBounds;
begin
  if Filter = nil then
    Exit(R);
  Mapping.LayerToDevice := TSkM44.Identity;
  Mapping.DeviceToLayer := TSkM44.Identity;
  Mapping.ParamToLayer := TSkM44.Identity;
  Bounds := Filter.OutputLayerBounds(Mapping, TSkMaybeBounds.Of_(TSkIRect.MakeLTRB(R.X, R.Y, R.Right, R.Bottom)));
  if not Bounds.IsKnown then
    { as much as fits into the numbers }
    Bounds.Rect := TSkIRect.MakeLTRB(-(MaxInt shr 1), -(MaxInt shr 1), MaxInt shr 1, MaxInt shr 1);
  Result := TRect.Bounds(Bounds.Rect.Left, Bounds.Rect.Top, Bounds.Rect.Right, Bounds.Rect.Bottom);
end;

{ each operation gets the rectangle that the one before it gave }
function TCompositorFilters.MapRect(const R: TRect): TRect;
var
  I: LongInt;
  Spread: Single;
  Moved: TRectF;
begin
  Result := R;
  for I := 0 to High(FOperations) do
    case FOperations[I].Kind of
      kFilterBlur, kFilterDropShadow:
        begin
          { a blur of this size reaches three times as far }
          Spread := Abs(FOperations[I].Amount * 3);
          Moved := TRectF.Create(Result);
          Moved.Outset(TOutsetsF.TLBR(Spread, Spread, Spread, Spread));
          if FOperations[I].Kind = kFilterDropShadow then
          begin
            { the shadow lies elsewhere, but what throws it is still there }
            Moved.Offset(FOperations[I].Offset.X, FOperations[I].Offset.Y);
            Moved.Union(TRectF.Create(Result));
          end;
          Result := ToEnclosingRect(Moved);
        end;
      kFilterReference: Result := MapImageFilterRect(FOperations[I].Filter, Result);
    end;
end;

{ True if a pixel may depend on its neighbours. The other kinds change each colour by itself }
function TCompositorFilters.MovesPixels: Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to High(FOperations) do
    if FOperations[I].Kind in [kFilterBlur, kFilterDropShadow, kFilterReference] then
      Exit(True);
end;

function TCompositorFilters.HasReferenceFilter: Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to High(FOperations) do
    if FOperations[I].Kind = kFilterReference then
      Exit(True);
end;

{ the matrix for a filter that only changes colours: four rows of five numbers for red, green, blue and alpha,
  the fifth is added }
function MatrixOf(Kind: TFilterOperationKind; Amount: Single): TSkColorMatrix;

  { how much red and green count for how light a colour is; blue is what is missing to 1. Amount: how much stays of
    the colour itself }
  procedure Weigh(Red, RedRest, Green, GreenRest: Single);
  var
    Row: LongInt;
  begin
    Result[0] := Red + RedRest * Amount;
    Result[1] := Green - Green * Amount;
    Result[5] := Red - Red * Amount;
    Result[6] := Green + GreenRest * Amount;
    Result[10] := Red - Red * Amount;
    Result[11] := Green - Green * Amount;
    { each row has to give 1 in all, or white would not stay white }
    for Row := 0 to 2 do
      Result[Row * 5 + 2] := 1 - Single(Result[Row * 5] + Result[Row * 5 + 1]);
  end;

var
  C, S, Angle: Single;
  I: LongInt;
begin
  { begins with the matrix that changes nothing }
  Result := Default(TSkColorMatrix);
  Result[18] := 1;
  for I := 0 to 2 do
    Result[I * 6] := 1;
  case Kind of
    kFilterGrayscale:
      begin
        { for the web 1 is fully grey, but the formula counts how much of the colour is left }
        Amount := 1 - Amount;
        Weigh(0.2126, 0.7874, 0.7152, 0.2848);
      end;
    kFilterSaturate: Weigh(0.213, 0.787, 0.715, 0.285);
    kFilterSepia:
      begin
        { the same here: 1 is fully brown }
        Amount := 1 - Amount;
        Result[0] := Single(0.393) + Single(0.607) * Amount;
        Result[1] := Single(0.769) - Single(0.769) * Amount;
        Result[2] := Single(0.189) - Single(0.189) * Amount;
        Result[5] := Single(0.349) - Single(0.349) * Amount;
        Result[6] := Single(0.686) + Single(0.314) * Amount;
        Result[7] := Single(0.168) - Single(0.168) * Amount;
        Result[10] := Single(0.272) - Single(0.272) * Amount;
        Result[11] := Single(0.534) - Single(0.534) * Amount;
        Result[12] := Single(0.131) + Single(0.869) * Amount;
      end;
    { turns the colours around the axis of the greys; the numbers are from the specification }
    kFilterHueRotate:
      begin
        Angle := Amount * (Single(3.14159265358979323846) / 180);
        C := CosF(Angle);
        S := SinF(Angle);
        Result[0] := Single(0.213) + C * Single(0.787) - S * Single(0.213);
        Result[1] := Single(0.715) - C * Single(0.715) - S * Single(0.715);
        Result[2] := Single(0.072) - C * Single(0.072) + S * Single(0.928);
        Result[5] := Single(0.213) - C * Single(0.213) + S * Single(0.143);
        Result[6] := Single(0.715) + C * Single(0.285) + S * Single(0.140);
        Result[7] := Single(0.072) - C * Single(0.072) - S * Single(0.283);
        Result[10] := Single(0.213) - C * Single(0.213) - S * Single(0.787);
        Result[11] := Single(0.715) - C * Single(0.715) + S * Single(0.715);
        Result[12] := Single(0.072) + C * Single(0.928) + S * Single(0.072);
      end;
    { at 1 each value becomes 1 minus itself, at 0.5 all is the same grey }
    kFilterInvert:
      for I := 0 to 2 do
      begin
        Result[I * 6] := 1 - 2 * Amount;
        Result[I * 5 + 4] := Amount;
      end;
    kFilterOpacity: Result[18] := Amount;
    kFilterBrightness, kFilterContrast:
      for I := 0 to 2 do
      begin
        Result[I * 6] := Amount;
        if Kind = kFilterContrast then
          { the middle grey stays where it is }
          Result[I * 5 + 4] := Single(-0.5) * Amount + Single(0.5);
      end;
  end;
end;

{ builds a chain: each filter takes what the one before it gave }
function TCompositorFilters.BuildImageFilter: ISkImageFilter;
var
  I: LongInt;
  Input: ISkImageFilter;
  Colors: ISkColorFilter;
begin
  Result := nil;
  for I := 0 to High(FOperations) do
    case FOperations[I].Kind of
      kFilterBlur: Result := SkMakeBlurFilter(FOperations[I].Amount, FOperations[I].Amount, Result);
      kFilterDropShadow:
        Result := SkMakeDropShadowFilter(FOperations[I].Offset.X, FOperations[I].Offset.Y, FOperations[I].Amount,
          FOperations[I].Amount, FOperations[I].Color, False, Result);
      kFilterReference:
        if FOperations[I].Filter <> nil then
        begin
          { if it only changes colours, it need not go through a filter of its own }
          Input := nil;
          Colors := FOperations[I].Filter.AsColorFilter(Input);
          if (Colors <> nil) and (Input = nil) then
            Result := SkMakeColorFilterFilter(Colors, Result)
          else if Result <> nil then
            Result := SkMakeComposeFilter(FOperations[I].Filter, Result)
          else
            Result := FOperations[I].Filter;
        end;
    { all other kinds are done with a matrix }
    else
      Result := SkMakeColorFilterFilter(SkMakeMatrixColorFilter(MatrixOf(FOperations[I].Kind, FOperations[I].Amount)),
        Result);
    end;
end;

end.
