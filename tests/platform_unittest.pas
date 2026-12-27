{ platform_unittest - does the system give what blaise.platform promises, and
  the compiler what it should?
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit platform_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses blaise.platform, blaise.testing;

{ the smallest piece of memory that the system gives }
const
  PAGE = 4096;

{ time never goes backwards }
procedure Clock;
var a, b: Int64; i: LongInt; Back: Boolean;
begin
  a := PlatformMicros;
  EXPECT_TRUE(a >= 0);
  Back := False;
  b := a;
  for i := 1 to 100000 do
  begin
    b := PlatformMicros;
    if b < a then Back := True;
    a := b;
  end;
  EXPECT_FALSE(Back, 'the clock went backwards');
end;

{ 32 bytes, twice; if they are alike, it is no chance }
procedure Chance;
var a, b: array[0..31] of Byte; i, Same: LongInt;
begin
  FillChar(a, SizeOf(a), 0);
  FillChar(b, SizeOf(b), 0);
  EXPECT_TRUE(PlatformRandom(@a, SizeOf(a)));
  EXPECT_TRUE(PlatformRandom(@b, SizeOf(b)));
  Same := 0;
  for i := 0 to High(a) do if a[i] = b[i] then Inc(Same);
  { usually none or one is the same }
  EXPECT_TRUE(Same < 16, 'two lots of chance are nearly the same');
end;

{ memory comes empty, at the beginning of a page, and can be closed for
  writing }
procedure Memory;
const Size = 64 * PAGE;
var p: PByte; i, Sum: LongInt;
begin
  p := PlatformMap(Size);
  EXPECT_TRUE(p <> nil);
  if p = nil then Exit;
  EXPECT_EQ(0, PtrUInt(p) mod PAGE);
  Sum := 0;
  for i := 0 to Size - 1 do Inc(Sum, p[i]);
  EXPECT_EQ(0, Sum);
  for i := 0 to Size - 1 do p[i] := i and 255;
  EXPECT_TRUE(PlatformProtect(p, Size, paRead));
  { what was written is still there }
  EXPECT_EQ(77, p[Size - 256 + 77]);
  EXPECT_TRUE(PlatformUnmap(p, Size));
end;

{ What a JavaScript compiler will do: write a function, run it, and write
  another in the same place, which must not run as the first. }
procedure LowMemory;
var
  P: array[0..2] of PByte;
  I: LongInt;
begin
  for I := 0 to 2 do
  begin
    P[I] := PlatformMapLow(1 shl 20);
    { so that an address fits into 32 bits }
    EXPECT_TRUE((P[I] <> nil) and (QWord(PtrUInt(P[I])) + 1 shl 20 <= QWord(1) shl 32), 'below 4 GB');
    EXPECT_EQ(P[I][0] + P[I][1 shl 20 - 1], 0);
    P[I][0] := I + 1;
    P[I][1 shl 20 - 1] := I + 1;
  end;
  { each piece has its own number, so none lies upon another }
  EXPECT_EQ(P[0][0] * 100 + P[1][0] * 10 + P[2][0], 123);
  for I := 0 to 2 do
    PlatformUnmap(P[I], 1 shl 20);
end;

procedure CodeMadeAtRunTime;
type
  TAdd = function(a, b: LongInt): LongInt;
const
{$ifdef CPUAARCH64}
  Add: array[0..1] of LongWord = ($0B010000, $D65F03C0);      { add w0, w0, w1; ret }
  Sub: array[0..1] of LongWord = ($4B010000, $D65F03C0);      { sub w0, w0, w1; ret }
{$endif}
{$ifdef CPUX86_64}
  Add: array[0..4] of Byte = ($89, $F8, $01, $F0, $C3);       { mov eax, edi; add eax, esi; ret }
  Sub: array[0..4] of Byte = ($89, $F8, $29, $F0, $C3);       { mov eax, edi; sub eax, esi; ret }
{$endif}
var p: Pointer; f: TAdd;
begin
  p := PlatformMap(PAGE);
  EXPECT_TRUE(p <> nil);
  if p = nil then Exit;
  { from now on f calls whatever stands there }
  @f := p;
  Move(Add, p^, SizeOf(Add));
  EXPECT_TRUE(PlatformProtect(p, PAGE, paReadExecute));
  EXPECT_EQ(42, f(40, 2));
  { open for writing again, and no longer for running }
  EXPECT_TRUE(PlatformProtect(p, PAGE, paReadWrite));
  Move(Sub, p^, SizeOf(Sub));
  EXPECT_TRUE(PlatformProtect(p, PAGE, paReadExecute));
  EXPECT_EQ(38, f(40, 2));
  EXPECT_TRUE(PlatformUnmap(p, PAGE));
end;

{ an object that points to itself in two ways }
type
  TOwn = class
    Previous, Next: TOwn;
  end;

  TOwner = class
    Root: TOwn;
    constructor Create;
  end;

constructor TOwner.Create;
begin
  inherited Create;
  Root := TOwn.Create;
  Root.Next := Root;
  { at the same offset as Root itself }
  Root.Previous := Root;
end;

{ An assignment that Free Pascal loses without tools/fpc.patch }
procedure OwnField;
var Owner: TOwner;
begin
  Owner := TOwner.Create;
  EXPECT_TRUE(Owner.Root.Previous = Owner.Root, 'this compiler does not have tools/fpc.patch');
  Owner.Root.Free;
  Owner.Free;
end;

function AllWithin(A, B, C: SizeInt): Boolean; inline;
begin
  Result := (A >= 0) and (B >= 0) and (B <= C);
end;

{ and a condition that it gets wrong without that patch }
procedure TwoKnownBounds;
var C: SizeInt;
begin
  C := 20;
  EXPECT_TRUE(AllWithin(4, 2, C), 'this compiler does not have tools/fpc.patch');
  EXPECT_TRUE(AllWithin(2, 4, C));
  EXPECT_FALSE(AllWithin(4, 21, C));
end;

{ a function that uses the variables of the one around it }
type
  TGive = function(A: LongInt): LongInt is nested;

function WithArgument(Give: TGive): LongInt;
var Base: LongInt;

  function Sum(A, B: LongInt): LongInt;
  begin
    Result := Base + A + B;
  end;

begin
  { both the outer call and the one in its argument need their own
    surroundings }
  Base := 1000;
  Result := Sum(10, Give(2));
end;

{ and a call in the argument of another one, both nested }
procedure NestedArgument;
var More: LongInt;

  function Give(A: LongInt): LongInt;
  begin
    Result := A + More;
  end;

begin
  More := 3;
  EXPECT_EQ(1015, WithArgument(Give));
end;

type
  TPart = record
    First, Last: LongInt;
    { more than goes into registers }
    Rest: array[0..5] of LongInt;
  end;

{ divides a piece in two, down to pieces of length 1, and writes the length of
  each as a digit }
procedure Halve(const Part: TPart; Level: LongInt; var Sum: LongInt);
var
  Parts: array[0..1] of TPart;
  Middle: LongInt;
begin
  if Level = 0 then
  begin
    Sum := Sum * 10 + Part.Last - Part.First;
    Exit;
  end;
  Middle := (Part.First + Part.Last) div 2;
  Parts[1].First := Middle;
  Parts[0].First := Part.First;
  Parts[0].Last := Middle;
  Parts[1].Last := Part.Last;
  Halve(Parts[0], Level - 1, Sum);
  Halve(Parts[1], Level - 1, Sum);
end;

{ and a routine that ends with a call of itself, for something that is its own }
procedure CallAtTheEnd;
var
  Part: TPart;
  Sum: LongInt;
begin
  Part.First := 0;
  Part.Last := 8;
  Sum := 0;
  Halve(Part, 3, Sum);
  { eight pieces of length 1 }
  EXPECT_EQ(11111111, Sum);
end;

{ the common subexpressions would hide it }
{$push}{$optimization nocse}
type
  TValue = type LongWord;

{ which numbers above the smallest kind count as numbers }
var
  Kinds: array[0..3] of LongInt = (0, 11, 12, 0);

function IsSmall(V: TValue): Boolean; inline;
begin
  Result := V and 1 = 0;
end;

function IsNumber(V: TValue): Boolean; inline;
begin
  Result := (V and 1 = 0) or (Kinds[V shr 1] = 11);
end;

function Half(V: TValue): LongInt; noinline;
begin
  Result := V shr 1;
end;

{ the two tests stand one after the other, and the second one was once left
  out }
function Describe(V, Last: TValue): LongInt;
begin
  Result := 0;
  if V <> Last then
    Result := Half(Last);
  if IsSmall(V) or IsNumber(V) then
    Exit(Half(V));
  Result := Result + Half(V) + 10;
end;
{$pop}

{ two jumps after tests of the same bit }
procedure TwoTestsOfABit;
begin
  EXPECT_EQ(1, Describe(3, 3));
  EXPECT_EQ(2, Describe(4, 4));
  EXPECT_EQ(12, Describe(5, 5));
end;

procedure RegisterTests;
begin
  TEST('CompilerTest', 'OwnField', OwnField);
  TEST('CompilerTest', 'TwoKnownBounds', TwoKnownBounds);
  TEST('CompilerTest', 'NestedArgument', NestedArgument);
  TEST('CompilerTest', 'CallAtTheEnd', CallAtTheEnd);
  TEST('CompilerTest', 'TwoTestsOfABit', TwoTestsOfABit);
  TEST('Platform', 'Clock', @Clock);
  TEST('Platform', 'Chance', @Chance);
  TEST('Platform', 'Memory', @Memory);
  TEST('Platform', 'LowMemory', @LowMemory);
  TEST('Platform', 'CodeMadeAtRunTime', @CodeMadeAtRunTime);
end;

end.
