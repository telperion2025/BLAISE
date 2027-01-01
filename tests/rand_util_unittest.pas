{ rand_util_unittest - ported from base/rand_util_unittest.cc, Chromium 150.0.7871.323.
  The names are the original's. Copyright 2011 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: RandomChoice, as the function is; and RandBytesPerf, which is not run
  in the original either. }
unit rand_util_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.containers.span, base.time.time, base.rand_util, blaise.testing;

{ both ends can come, also when they are the same }
procedure TestRandIntInclusive;
var
  I: LongInt;
  Min, Max: LongInt;
begin
  Min := Low(LongInt);
  Max := High(LongInt);
  EXPECT_EQ(0, RandIntInclusive(0, 0));
  EXPECT_EQ(Min, RandIntInclusive(Min, Min));
  EXPECT_EQ(Max, RandIntInclusive(Max, Max));
  { its own assertions look at the result }
  for I := 1 to 40 do RandIntInclusive(Min, Max);
end;

{ below 0, around it, and above }
procedure TestRandTimeDelta;
var
  Delta: TTimeDelta;
begin
  Delta := RandTimeDelta(-Seconds(2), -Seconds(1));
  EXPECT_TRUE(Delta >= -Seconds(2));
  EXPECT_TRUE(Delta < -Seconds(1));
  Delta := RandTimeDelta(-Seconds(2), Seconds(2));
  EXPECT_TRUE(Delta >= -Seconds(2));
  EXPECT_TRUE(Delta < Seconds(2));
  Delta := RandTimeDelta(Seconds(1), Seconds(2));
  EXPECT_TRUE(Delta >= Seconds(1));
  EXPECT_TRUE(Delta < Seconds(2));
end;

{ from 0 up to the limit, which never comes itself }
procedure TestRandTimeDeltaUpTo;
var
  Delta: TTimeDelta;
begin
  Delta := RandTimeDeltaUpTo(Seconds(2));
  EXPECT_FALSE(Delta.is_negative);
  EXPECT_TRUE(Delta < Seconds(2));
end;

{ from 0 to 1, but never 1 itself }
procedure TestRandDouble;
var Number: Double;
begin
  Number := RandDouble;
  EXPECT_TRUE(Number < 1.0);
  EXPECT_TRUE(Number >= 0.0);
end;

{ the same with fewer digits }
procedure TestRandFloat;
var Number: Single;
begin
  Number := RandFloat;
  EXPECT_TRUE(Number < 1.0);
  EXPECT_TRUE(Number >= 0.0);
end;

procedure TestRandBool;
var Seen: array[Boolean] of Boolean;
begin
  { it does not end if one never comes }
  Seen[False] := False;
  Seen[True] := False;
  repeat
    Seen[RandBool] := True;
  until Seen[False] and Seen[True];
  EXPECT_TRUE(True, 'both have come');
end;

procedure TestRandomizeByPercentage;
var
  A, B, C, D: Boolean;
  R: LongInt;
begin
  { 0 percent more or less changes nothing, and neither does any percentage of 0 }
  EXPECT_EQ(0, RandomizeByPercentage(0, 100));
  EXPECT_EQ(100, RandomizeByPercentage(100, 0));
  { 10 and 200% give -10 to 30; all four quarters must come }
  A := False; B := False; C := False; D := False;
  repeat
    R := RandomizeByPercentage(10, 200);
    EXPECT_TRUE(R >= -10);
    EXPECT_TRUE(R < 30);
    if R < 0 then A := True
    else if R < 10 then B := True
    else if R < 20 then C := True
    else D := True;
  until A and B and C and D;
end;

{ bits become a number from 0 to 1, in equal steps }
procedure TestBitsToOpenEndedUnitInterval;
var
  SmallestNonzero, AllOnes: Double;
  I: LongInt;
begin
  EXPECT_TRUE(BitsToOpenEndedUnitInterval(0) = 0.0);
  SmallestNonzero := BitsToOpenEndedUnitInterval(1);
  EXPECT_TRUE(0.0 < SmallestNonzero);
  for I := 2 to 15 do EXPECT_TRUE(I * SmallestNonzero = BitsToOpenEndedUnitInterval(I));
  { even with all bits set it stays below 1 }
  AllOnes := BitsToOpenEndedUnitInterval(High(QWord));
  EXPECT_TRUE(1.0 > AllOnes);
end;

{ the same with fewer digits }
procedure TestBitsToOpenEndedUnitIntervalF;
var
  SmallestNonzero, Number, AllOnes: Single;
  I: LongInt;
begin
  EXPECT_TRUE(BitsToOpenEndedUnitIntervalF(0) = 0.0);
  SmallestNonzero := BitsToOpenEndedUnitIntervalF(1);
  EXPECT_TRUE(0.0 < SmallestNonzero);
  for I := 2 to 15 do
  begin
    Number := BitsToOpenEndedUnitIntervalF(I);
    EXPECT_TRUE(I * SmallestNonzero = Number);
  end;
  AllOnes := BitsToOpenEndedUnitIntervalF(High(QWord));
  EXPECT_TRUE(1.0 > AllOnes);
end;

{ 50 bytes should have many different values }
procedure TestRandBytes;
var
  Buffer: array[0..49] of Byte;
  Seen: set of Byte;
  I, UniqueCount: LongInt;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  RandBytes(ByteSpan(@Buffer, SizeOf(Buffer)));
  Seen := [];
  UniqueCount := 0;
  for I := 0 to High(Buffer) do
    if not (Buffer[I] in Seen) then
    begin
      Include(Seen, Buffer[I]);
      Inc(UniqueCount);
    end;
  { fewer are so unlikely that it is not worth to think about }
  EXPECT_TRUE(UniqueCount > 25);
end;

procedure TestRandBytes0;
begin
  RandBytes(ByteSpan(nil, 0));
  EXPECT_TRUE(True, 'it has come back');
end;

{ as a list of bytes }
procedure TestRandBytesAsVector;
var
  Bytes: TByteArray;
  B, Accumulator: Byte;
begin
  EXPECT_EQ(0, Length(RandBytesAsVector(0)));
  EXPECT_EQ(1, Length(RandBytesAsVector(1)));
  Bytes := RandBytesAsVector(145);
  EXPECT_EQ(145, Length(Bytes));
  Accumulator := 0;
  { at least one of them must not be 0 }
  for B in Bytes do Accumulator := Accumulator or B;
  EXPECT_TRUE(Accumulator <> 0);
end;

{ as a text }
procedure TestRandBytesAsString;
var
  Bytes: RawByteString;
  C: AnsiChar;
  Accumulator: Byte;
begin
  EXPECT_EQ(1, Length(RandBytesAsString(1)));
  Bytes := RandBytesAsString(145);
  EXPECT_EQ(145, Length(Bytes));
  Accumulator := 0;
  for C in Bytes do Accumulator := Accumulator or Ord(C);
  EXPECT_TRUE(Accumulator <> 0);
end;

{ below 1 there is only 0 }
procedure TestRandGeneratorForRandomShuffle;
begin
  EXPECT_TRUE(RandGenerator(1) = 0);
  EXPECT_TRUE(High(SizeInt) <= High(Int64));
end;

{ all numbers must be equally likely, also when the range is not a power of 2 }
procedure TestRandGeneratorIsUniform;
const
  { With RandUint64 mod Range, and nothing else, the lower third would come
    twice as often, and the average be 5/12 of all there is, not 3/8 }
  kTopOfRange = High(QWord) div 4 * 3;
  kMinAttempts = 1000;
  kMaxAttempts = 1000000;
var
  ExpectedAverage, AllowedVariance, CumulativeAverage, Value: Double;
  Count: LongInt;
begin
  ExpectedAverage := Int64(kTopOfRange div 2);
  { 2 percent off is good enough }
  AllowedVariance := ExpectedAverage / 50.0;
  CumulativeAverage := 0;
  Count := 0;
  while Count < kMaxAttempts do
  begin
    { half of it fits into an Int64 }
    Value := Int64(RandGenerator(kTopOfRange) shr 1) * 2.0;
    CumulativeAverage := (Count * CumulativeAverage + Value) / (Count + 1);
    { sooner than the end, as soon as it is close enough }
    if (Count > kMinAttempts) and (ExpectedAverage - AllowedVariance < CumulativeAverage) and
      (CumulativeAverage < ExpectedAverage + AllowedVariance) then Break;
    Inc(Count);
  end;
  EXPECT_TRUE(Count < kMaxAttempts);
end;

{ each bit must be 1 at some time, and 0 at some other }
procedure TestRandUint64ProducesBothValuesOfAllBits;
var
  Value, FoundOnes, FoundZeros: QWord;
  I: LongInt;
begin
  FoundOnes := 0;
  FoundZeros := High(QWord);
  for I := 1 to 1000 do
  begin
    Value := RandUint64;
    FoundOnes := FoundOnes or Value;
    FoundZeros := FoundZeros and Value;
  end;
  EXPECT_TRUE(FoundZeros = 0);
  EXPECT_TRUE(FoundOnes = High(QWord));
end;

{ longer than what the system gives at once }
procedure TestRandBytesLonger;
begin
  EXPECT_EQ(255, Length(RandBytesAsString(255)));
  EXPECT_EQ(1023, Length(RandBytesAsString(1023)));
  EXPECT_EQ(4097, Length(RandBytesAsString(4097)));
end;

{ the fast one, which is not for secrets }
procedure TestInsecureRandomGeneratorProducesBothValuesOfAllBits;
var
  Generator: TInsecureRandomGenerator;
  Value, FoundOnes, FoundZeros: QWord;
  I: LongInt;
begin
  Generator := TInsecureRandomGenerator.Seeded;
  FoundOnes := 0;
  FoundZeros := High(QWord);
  for I := 1 to 1000 do
  begin
    Value := Generator.RandUint64;
    FoundOnes := FoundOnes or Value;
    FoundZeros := FoundZeros and Value;
  end;
  EXPECT_TRUE(FoundZeros = 0);
  EXPECT_TRUE(FoundOnes = High(QWord));
end;

{ Are all numbers of NumBits bits about as often? }
function ChiSquaredTest(var Gen: TInsecureRandomGenerator; N, FromBit, NumBits: LongInt): Boolean;
const
  { how far off 1% and 99% of all samples are }
  kXp1Percent = -2.33;
  kXp99Percent = 2.33;

  { Abramowitz and Stegun, 26.4.14, for so many degrees of freedom }
  function CriticalValue(Nu, Xp: Double): Double;
  begin
    Result := Nu + Sqrt(2.0 * Nu) * Xp + 2.0 / 3.0 * (Xp * Xp) - 2.0 / 3.0;
  end;

var
  Samples: array of LongInt;
  Range, I, Sample: LongInt;
  ChiSquared, ExpectedCount, Deviation: Double;
begin
  Range := 1 shl NumBits;
  { how often each number came }
  SetLength(Samples, Range);
  for I := 1 to N do
  begin
    Sample := (Gen.RandUint64 shr FromBit) and (Range - 1);
    Inc(Samples[Sample]);
  end;
  ChiSquared := 0;
  ExpectedCount := N div Range;
  for I := 0 to Range - 1 do
  begin
    Deviation := Samples[I] - ExpectedCount;
    ChiSquared := ChiSquared + Deviation * Deviation / ExpectedCount;
  end;
  { below the first it is too even, above the second too uneven }
  Result := (ChiSquared > CriticalValue(Range - 1, kXp1Percent)) and
    (ChiSquared < CriticalValue(Range - 1, kXp99Percent));
end;

{ each group of 8 bits must look like chance }
procedure TestInsecureRandomGeneratorChiSquared;
const
  kIterations = 50;
  kStartBits: array[0..8] of LongInt = (1, 2, 3, 8, 12, 20, 32, 48, 54);
var
  Gen: TInsecureRandomGenerator;
  StartBit, I, PassCount, ExpectedPassCount: LongInt;
begin
  { not the lowest bit, which is weaker }
  for StartBit in kStartBits do
  begin
    PassCount := 0;
    for I := 1 to kIterations do
    begin
      Gen := TInsecureRandomGenerator.Seeded;
      { so that it is the same every time }
      Gen.ReseedForTesting(kIterations + 1);
      if ChiSquaredTest(Gen, 1 shl 16, StartBit, 8) then Inc(PassCount);
    end;
    { of 100 samples two may fail, and some more are allowed here }
    ExpectedPassCount := kIterations * 98 div 100;
    EXPECT_TRUE(PassCount >= ExpectedPassCount - kIterations * 2 div 100);
  end;
end;

{ the fast one from 0 to 1 }
procedure TestInsecureRandomGeneratorRandDouble;
var
  Gen: TInsecureRandomGenerator;
  X: Double;
  I: LongInt;
begin
  Gen := TInsecureRandomGenerator.Seeded;
  for I := 1 to 1000 do
  begin
    X := Gen.RandDouble;
    EXPECT_TRUE(X >= 0.0);
    EXPECT_TRUE(X < 1.0);
  end;
end;

{ only a part of the measurements is kept, chosen by chance }
procedure TestMetricsSubSampler_;
var
  SubSampler: TMetricsSubSampler;
  I, TrueCount: LongInt;
begin
  SubSampler := TMetricsSubSampler.Create;
  TrueCount := 0;
  for I := 1 to 1000 do
    if SubSampler.ShouldSample(0.5) then Inc(TrueCount);
  EXPECT_TRUE(TrueCount > 0);
  EXPECT_TRUE(TrueCount < 1000);
  SubSampler.Free;
end;

{ in tests it can be made to keep all of them, or none }
procedure TestMetricsSubSamplerTestingSupport;
var
  SubSampler: TMetricsSubSampler;
  Scoped: TObject;
  Wanted: Boolean;
  I: LongInt;
begin
  SubSampler := TMetricsSubSampler.Create;
  for Wanted in Boolean do
  begin
    if Wanted then Scoped := TScopedAlwaysSampleForTesting.Create else Scoped := TScopedNeverSampleForTesting.Create;
    for I := 1 to 100 do
    begin
      EXPECT_EQ(Wanted, SubSampler.ShouldSample(0));
      EXPECT_EQ(Wanted, SubSampler.ShouldSample(0.5));
      EXPECT_EQ(Wanted, SubSampler.ShouldSample(1));
    end;
    Scoped.Free;
  end;
  SubSampler.Free;
end;

procedure RegisterTests;
begin
  TEST('RandUtilTest', 'RandIntInclusive', @TestRandIntInclusive);
  TEST('RandUtilTest', 'RandTimeDelta', @TestRandTimeDelta);
  TEST('RandUtilTest', 'RandTimeDeltaUpTo', @TestRandTimeDeltaUpTo);
  TEST('RandUtilTest', 'RandDouble', @TestRandDouble);
  TEST('RandUtilTest', 'RandFloat', @TestRandFloat);
  TEST('RandUtilTest', 'RandBool', @TestRandBool);
  TEST('RandUtilTest', 'RandomizeByPercentage', @TestRandomizeByPercentage);
  TEST('RandUtilTest', 'BitsToOpenEndedUnitInterval', @TestBitsToOpenEndedUnitInterval);
  TEST('RandUtilTest', 'BitsToOpenEndedUnitIntervalF', @TestBitsToOpenEndedUnitIntervalF);
  TEST('RandUtilTest', 'RandBytes', @TestRandBytes);
  TEST('RandUtilTest', 'RandBytes0', @TestRandBytes0);
  TEST('RandUtilTest', 'RandBytesAsVector', @TestRandBytesAsVector);
  TEST('RandUtilTest', 'RandBytesAsString', @TestRandBytesAsString);
  TEST('RandUtilTest', 'RandGeneratorForRandomShuffle', @TestRandGeneratorForRandomShuffle);
  TEST('RandUtilTest', 'RandGeneratorIsUniform', @TestRandGeneratorIsUniform);
  TEST('RandUtilTest', 'RandUint64ProducesBothValuesOfAllBits', @TestRandUint64ProducesBothValuesOfAllBits);
  TEST('RandUtilTest', 'RandBytesLonger', @TestRandBytesLonger);
  TEST('RandUtilTest', 'InsecureRandomGeneratorProducesBothValuesOfAllBits',
    @TestInsecureRandomGeneratorProducesBothValuesOfAllBits);
  TEST('RandUtilTest', 'InsecureRandomGeneratorChiSquared', @TestInsecureRandomGeneratorChiSquared);
  TEST('RandUtilTest', 'InsecureRandomGeneratorRandDouble', @TestInsecureRandomGeneratorRandDouble);
  TEST('RandUtilTest', 'MetricsSubSampler', @TestMetricsSubSampler_);
  TEST('RandUtilTest', 'MetricsSubSamplerTestingSupport', @TestMetricsSubSamplerTestingSupport);
end;

end.
