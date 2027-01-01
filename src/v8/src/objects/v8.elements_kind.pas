{ v8.elements_kind - how an object keeps what it has under numbers. After Chromium 150's
  v8/src/objects/elements-kind.*. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.elements_kind;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  { HOLEY: some may be missing. The order matters, and that an even one is packed }
  TElementsKind = (PACKED_SMI_ELEMENTS, HOLEY_SMI_ELEMENTS, PACKED_ELEMENTS, HOLEY_ELEMENTS, PACKED_DOUBLE_ELEMENTS,
    HOLEY_DOUBLE_ELEMENTS, PACKED_NONEXTENSIBLE_ELEMENTS, HOLEY_NONEXTENSIBLE_ELEMENTS, PACKED_SEALED_ELEMENTS,
    HOLEY_SEALED_ELEMENTS, PACKED_FROZEN_ELEMENTS, HOLEY_FROZEN_ELEMENTS, SHARED_ARRAY_ELEMENTS, DICTIONARY_ELEMENTS,
    FAST_SLOPPY_ARGUMENTS_ELEMENTS, SLOW_SLOPPY_ARGUMENTS_ELEMENTS, FAST_STRING_WRAPPER_ELEMENTS,
    SLOW_STRING_WRAPPER_ELEMENTS,
    UINT8_ELEMENTS, INT8_ELEMENTS, UINT16_ELEMENTS, INT16_ELEMENTS, UINT32_ELEMENTS, INT32_ELEMENTS,
    BIGUINT64_ELEMENTS, BIGINT64_ELEMENTS, UINT8_CLAMPED_ELEMENTS, FLOAT32_ELEMENTS, FLOAT64_ELEMENTS,
    FLOAT16_ELEMENTS, NO_ELEMENTS);

{ the kind that may have holes, for the same kind of values }
function GetHoleyElementsKind(Kind: TElementsKind): TElementsKind; inline;
{ whether they are kept as plain Doubles }
function IsDoubleElementsKind(Kind: TElementsKind): Boolean; inline;
{ whether all of them are small numbers }
function IsSmiElementsKind(Kind: TElementsKind): Boolean; inline;
{ whether they are in an ordinary array that can grow and be changed }
function IsFastElementsKind(Kind: TElementsKind): Boolean; inline;
{ whether some of them may be missing }
function IsHoleyElementsKind(Kind: TElementsKind): Boolean; inline;

implementation

function GetHoleyElementsKind(Kind: TElementsKind): TElementsKind;
begin
  Result := Kind;
  if Kind < TElementsKind.SHARED_ARRAY_ELEMENTS then
    { the holey kind always comes right after the packed one }
    Result := TElementsKind(Ord(Kind) or 1);
end;

function IsDoubleElementsKind(Kind: TElementsKind): Boolean;
begin
  Result := (Kind = TElementsKind.PACKED_DOUBLE_ELEMENTS) or (Kind = TElementsKind.HOLEY_DOUBLE_ELEMENTS);
end;

function IsSmiElementsKind(Kind: TElementsKind): Boolean;
begin
  Result := Kind <= TElementsKind.HOLEY_SMI_ELEMENTS;
end;

function IsFastElementsKind(Kind: TElementsKind): Boolean;
begin
  Result := Kind <= TElementsKind.HOLEY_DOUBLE_ELEMENTS;
end;

function IsHoleyElementsKind(Kind: TElementsKind): Boolean;
begin
  Result := (Kind < TElementsKind.SHARED_ARRAY_ELEMENTS) and Odd(Ord(Kind));
end;

end.
