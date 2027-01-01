{ base.rand_util - numbers and bytes of chance. Ported from base/rand_util.h
  and .cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The bytes come from the system, by blaise.platform. The original can also
    ask BoringSSL for them, which asks the system.
  - RandomShuffle and RandomChoice, templates of one line, are left out:
    RandGenerator(Length(A)) is the place of one of A. }
unit base.rand_util;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view, base.containers.span, base.time.time;

{ All of these are good enough for secrets, and may be called by any thread }
procedure RandBytes(const Output: TByteSpan);
{ so many bytes, as an array or as a string }
function RandBytesAsVector(Length_: SizeInt): TByteArray;
function RandBytesAsString(Length_: SizeInt): RawByteString;
{ any of the 2^64 numbers, all equally likely }
function RandUint64: QWord;
{ from Min to Max, both of which can come }
function RandIntInclusive(Min, Max: LongInt): LongInt;
{ from 0 up to, but without, Range }
function RandGenerator(Range: QWord): QWord;
{ from Start up to, but without, Limit; neither may be for ever }
function RandTimeDelta(Start, Limit: TTimeDelta): TTimeDelta;
{ from 0 up to, but without, Limit }
function RandTimeDeltaUpTo(Limit: TTimeDelta): TTimeDelta;
{ from 0 up to, but without, 1 }
function RandDouble: Double;
function RandFloat: Single;
{ True half of the time }
function RandBool: Boolean;
{ Value, and up to so many percent of it more or less }
function RandomizeByPercentage(Value: Double; Percentage: Double): Double; overload;
function RandomizeByPercentage(Value: LongInt; Percentage: Double): LongInt; overload;
function RandomizeByPercentage(Value: Int64; Percentage: Double): Int64; overload;

{ from 0 up to, but without, 1; all that come are equally far apart }
function BitsToOpenEndedUnitInterval(Bits: QWord): Double;
function BitsToOpenEndedUnitIntervalF(Bits: QWord): Single;

type
  { Quick, and easily guessed: never for anything that has to do with safety }
  TInsecureRandomGenerator = record
  private
    { what it goes on from. Both must not be 0, since then only 0 would follow }
    FA, FB: QWord;
  public
    { one that begins somewhere by chance }
    class function Seeded: TInsecureRandomGenerator; static;
    { the same Seed gives the same numbers again }
    procedure ReseedForTesting(Seed: QWord);
    { one number each, as those above without "insecure" }
    function RandUint32: LongWord;
    function RandUint64: QWord;
    function RandDouble: Double;
  end;

  { To count only some of many things that happen }
  TMetricsSubSampler = class
  private
    FGenerator: TInsecureRandomGenerator;
  public
    { begins somewhere by chance }
    constructor Create;
    { True for that part of all calls: always for 1, never for 0 }
    function ShouldSample(Probability: Double): Boolean;
    { begins somewhere else, for a process that was copied from another }
    procedure Reseed;
  end;

  { while there is one, all samplers always say yes, or no }
  TScopedAlwaysSampleForTesting = class
    constructor Create;
    destructor Destroy; override;
  end;
  TScopedNeverSampleForTesting = class
    constructor Create;
    destructor Destroy; override;
  end;

{ with a sampler of the thread's own }
function ShouldRecordSubsampledMetric(Probability: Double): Boolean;
{ the same as Reseed, for the thread's own }
procedure ReseedSharedMetricsSubsampler;

implementation

uses Math, blaise.platform;

procedure RandBytes(const Output: TByteSpan);
begin
  { without random numbers nothing that depends on them would be safe, so it is
    better to end }
  if Output.Len > 0 then CHECK(PlatformRandom(Output.Data, Output.Len));
end;

function RandBytesAsVector(Length_: SizeInt): TByteArray;
begin
  Result := nil;
  SetLength(Result, Length_);
  RandBytes(AsByteSpan(Result));
end;

function RandBytesAsString(Length_: SizeInt): RawByteString;
begin
  Result := '';
  SetLength(Result, Length_);
  RandBytes(AsWritableByteSpan(Result));
end;

function RandUint64: QWord;
begin
  RandBytes(ByteSpan(@Result, SizeOf(Result)));
end;

{ here numbers without a sign are meant to go round }
{$push}{$Q-}{$R-}
function RandIntInclusive(Min, Max: LongInt): LongInt;
begin
  Assert(Min <= Max);
  { calculated with 64 bits, as Max - Min may not fit in 32. The + 1 is for Max
    itself }
  Result := LongInt(Int64(Min) + Int64(RandGenerator(QWord(Int64(Max) - Int64(Min)) + 1)));
  Assert((Result >= Min) and (Result <= Max));
end;

function RandGenerator(Range: QWord): QWord;
var MaxAcceptable: QWord;
begin
  CHECK(Range > 0);
  { what is above the last full Range would make the small ones more likely }
  MaxAcceptable := (High(QWord) div Range) * Range - 1;
  repeat
    Result := RandUint64;
  { most Ranges are small, and then this almost never has to ask twice }
  until Result <= MaxAcceptable;
  Result := Result mod Range;
end;

function RandomizeByPercentage(Value: Int64; Percentage: Double): Int64;
var AbsValue, MaxAdjustment, Adjustment: QWord;
begin
  { a NaN is caught by the second part, as no comparison with it is true }
  CHECK(not IsInfinite(Percentage) and (Percentage >= 0));
  if Value < 0 then AbsValue := QWord(-Value) else AbsValue := QWord(Value);
  { + 0.5 and then Trunc is rounding }
  MaxAdjustment := QWord(Trunc(AbsValue * Percentage / 100.0 + 0.5));
  if MaxAdjustment = 0 then Exit(Value);
  { 0 up to MaxAdjustment - 1 }
  Adjustment := RandGenerator(MaxAdjustment);
  { so from -Max, which can come, to Max, which cannot }
  if RandBool then Result := Value - Int64(MaxAdjustment - Adjustment)
  else Result := Value + Int64(Adjustment);
end;

function TInsecureRandomGenerator.RandUint64: QWord;
var T, S: QWord;
begin
  { XorShift128+, whose output is not as random as it looks: see
    https://vigna.di.unimi.it/ftp/papers/xorshiftplus.pdf }
  T := FA;
  S := FB;
  FA := S;
  T := T xor (T shl 23);
  T := T xor (T shr 17);
  T := T xor (S xor (S shr 26));
  FB := T;
  Result := T + S;
end;
{$pop}

function RandomizeByPercentage(Value: LongInt; Percentage: Double): LongInt;
var R: Int64;
begin
  R := RandomizeByPercentage(Int64(Value), Percentage);
  { with a large percentage the result may leave the 32 bits }
  CHECK((R >= Low(LongInt)) and (R <= High(LongInt)));
  Result := R;
end;

function RandomizeByPercentage(Value: Double; Percentage: Double): Double;
begin
  CHECK(not IsInfinite(Value) and not IsNan(Value) and not IsInfinite(Percentage) and (Percentage >= 0));
  { RandDouble - 0.5, times 2, is from -1 up to 1 }
  Result := Value + Value * (RandDouble - 0.5) * 2 * Percentage / 100;
end;

function RandDouble: Double;
begin
  Result := BitsToOpenEndedUnitInterval(RandUint64);
end;

function RandFloat: Single;
begin
  Result := BitsToOpenEndedUnitIntervalF(RandUint64);
end;

function RandBool: Boolean;
var B: Byte;
begin
  RandBytes(ByteSpan(@B, 1));
  { one bit would do, but there is nothing smaller than a byte to ask for }
  Result := Odd(B);
end;

function RandTimeDelta(Start, Limit: TTimeDelta): TTimeDelta;
begin
  { Limit cannot come, so there has to be something before it }
  CHECK(Start < Limit);
  { the smallest and the largest stand for "for ever", with which nobody can
    calculate }
  CHECK(not Start.is_min);
  CHECK(not Limit.is_max);
  Result := Start + Microseconds(Int64(RandGenerator((Limit - Start).InMicroseconds)));
end;

function RandTimeDeltaUpTo(Limit: TTimeDelta): TTimeDelta;
begin
  Result := RandTimeDelta(Microseconds(0), Limit);
end;

function BitsToOpenEndedUnitInterval(Bits: QWord): Double;
const kBits = 53;
begin
  { exact, for that many a Double has }
  Result := Int64(Bits and ((QWord(1) shl kBits) - 1)) / (Int64(1) shl kBits);
end;

function BitsToOpenEndedUnitIntervalF(Bits: QWord): Single;
const kBits = 24;
begin
  { the same with the 24 bits that a Single has }
  Result := LongInt(Bits and ((1 shl kBits) - 1)) / Single(1 shl kBits);
end;

class function TInsecureRandomGenerator.Seeded: TInsecureRandomGenerator;
begin
  Result.FA := base.rand_util.RandUint64;
  Result.FB := base.rand_util.RandUint64;
end;

procedure TInsecureRandomGenerator.ReseedForTesting(Seed: QWord);
begin
  FA := Seed;
  { two equal halves are enough; only when both are 0 does it stand still }
  FB := Seed;
end;

function TInsecureRandomGenerator.RandUint32: LongWord;
begin
  { the high bits are the better ones }
  Result := RandUint64 shr 32;
end;

function TInsecureRandomGenerator.RandDouble: Double;
begin
  { the highest 53 bits, divided by 2^53 }
  Result := Int64(RandUint64 shr 11) / (Int64(1) shl 53);
end;

var
  { for tests; they apply to every sampler and every thread }
  AlwaysSample, NeverSample: Boolean;

constructor TMetricsSubSampler.Create;
begin
  Reseed;
end;

procedure TMetricsSubSampler.Reseed;
begin
  FGenerator := TInsecureRandomGenerator.Seeded;
end;

function TMetricsSubSampler.ShouldSample(Probability: Double): Boolean;
begin
  if AlwaysSample then Exit(True);
  if NeverSample then Exit(False);
  Assert((Probability >= 0) and (Probability <= 1));
  Result := FGenerator.RandDouble < Probability;
end;

constructor TScopedAlwaysSampleForTesting.Create;
begin
  { there may be only one of these two kinds, and only one of it }
  Assert(not AlwaysSample and not NeverSample);
  AlwaysSample := True;
end;

destructor TScopedAlwaysSampleForTesting.Destroy;
begin
  AlwaysSample := False;
  inherited;
end;

constructor TScopedNeverSampleForTesting.Create;
begin
  Assert(not AlwaysSample and not NeverSample);
  NeverSample := True;
end;

destructor TScopedNeverSampleForTesting.Destroy;
begin
  NeverSample := False;
  inherited;
end;

{ each thread has its own, so that none has to wait for another }
threadvar
  SharedGenerator: TInsecureRandomGenerator;
  SharedIsSeeded: Boolean;

procedure ReseedSharedMetricsSubsampler;
begin
  SharedGenerator := TInsecureRandomGenerator.Seeded;
  SharedIsSeeded := True;
end;

function ShouldRecordSubsampledMetric(Probability: Double): Boolean;
begin
  if AlwaysSample then Exit(True);
  if NeverSample then Exit(False);
  { a new thread's variables are 0, so its generator needs a seed first }
  if not SharedIsSeeded then ReseedSharedMetricsSubsampler;
  Result := SharedGenerator.RandDouble < Probability;
end;

end.
