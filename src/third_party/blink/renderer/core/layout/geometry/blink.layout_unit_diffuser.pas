{ blink.layout_unit_diffuser - shares a size among a number of places so that nothing is left over. After Chromium
  150's third_party/blink/renderer/core/layout/geometry/layout_unit_diffuser.h. Copyright 2024 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  If a size is divided by some number, up to that many 64ths of a pixel are left. They are spread as evenly as the
  steps of a slanted line, with Bresenham's algorithm. }
unit blink.layout_unit_diffuser;
{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.layout_unit;

type
  { with nothing in it, it gives 0 }
  TLayoutUnitDiffuser = record
  private
    { twice the remainder and twice the number of places }
    FDx, FDy, FX, FY: Int64;
    FCount: LongInt;
  public
    { what each place gets at least }
    BaseSize: TLayoutUnit;
    class function Create(const Size: TLayoutUnit; Buckets: LongInt): TLayoutUnitDiffuser; static;
    { 0 once all places had theirs }
    function Next: TLayoutUnit;
  end;

implementation

class function TLayoutUnitDiffuser.Create(const Size: TLayoutUnit; Buckets: LongInt): TLayoutUnitDiffuser;
begin
  { the whole part, which all get }
  Result.BaseSize := Size / Buckets;
  { what is left, twice, so that halves need no fractions }
  Result.FDx := Int64(Size.RawValue mod Buckets) * 2;
  Result.FDy := Int64(Buckets) * 2;
  Result.FX := 0;
  { begins in the middle of a step }
  Result.FY := Buckets;
  Result.FCount := Buckets;
end;

function TLayoutUnitDiffuser.Next: TLayoutUnit;
begin
  if FCount = 0 then
    Exit(LayoutUnit(0));
  Dec(FCount);
  Result := BaseSize;
  { each time the line rises by its slope }
  FX := FX + FDx;
  { it has passed the next step, so this place gets one 64th more }
  if FX >= FY then
  begin
    FY := FY + FDy;
    Result := Result.AddEpsilon;
  end;
end;

end.
