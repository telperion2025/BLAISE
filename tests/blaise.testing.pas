{ blaise.testing - a small stand-in for GoogleTest, so that Chromium's unit
  tests can be ported nearly line by line.

    procedure TestReset;
    begin
      EXPECT_EQ(1, Count);
    end;
    ...
    TEST('RefCountedUnitTest', 'TestReset', @TestReset);
    RUN_ALL_TESTS;

  A program may be given parts of names, and then runs only those tests.

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blaise.testing;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

uses base.strings.string_view;

type
  TTestProc = procedure;
  TNestedProc = procedure is nested;

procedure TEST(const Suite, Name: string; Proc: TTestProc);
{ the next test cannot pass here, and why. It runs all the same, is counted
  apart, and is a failure as soon as it does pass }
procedure KNOWN_FAILURE(const Why: string);
{ ends the program, with 1 if a test has failed }
procedure RUN_ALL_TESTS;

procedure EXPECT_TRUE(Value: Boolean; const What: string = '');
procedure EXPECT_FALSE(Value: Boolean; const What: string = '');
procedure EXPECT_EQ(Wanted, Got: Int64; const What: string = ''); overload;
procedure EXPECT_EQ(Wanted, Got: Boolean; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted, Got: RawByteString; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted, Got: UnicodeString; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted, Got: TStringView; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted, Got: TStringView16; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted: TStringView; const Got: RawByteString; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted: TStringView16; const Got: UnicodeString; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted: RawByteString; const Got: TStringView; const What: string = ''); overload;
{ at most four numbers away }
procedure EXPECT_DOUBLE_EQ(Wanted, Got: Double; const What: string = '');
{ the same object? }
procedure EXPECT_EQ(Wanted, Got: TObject; const What: string = ''); overload;
procedure ADD_FAILURE(const What: string);
{ a CHECK must end it }
procedure EXPECT_CHECK_DEATH(Proc: TNestedProc; const What: string = '');

{ C++'s u"text". What it is given must stay, as with SV }
function u(const Text: UnicodeString): TStringView16; inline;
{ what a const char* is, in tables: nil is NoView }
function Z(Text: PAnsiChar): TStringView; overload;
function Z(Text: PWideChar): TStringView16; overload;

implementation

uses SysUtils, base.bit_cast, blaise.platform;

type
  TTest = record
    Name, Known: string;
    Proc: TTestProc;
  end;

var
  Tests: array of TTest;
  NextKnown: string;
  Checks, Failures: LongInt;     { of the test that is running }

{ the tests are only noted here, and run later in this order }
procedure TEST(const Suite, Name: string; Proc: TTestProc);
begin
  SetLength(Tests, Length(Tests) + 1);
  Tests[High(Tests)].Name := Suite + '.' + Name;
  Tests[High(Tests)].Proc := Proc;
  Tests[High(Tests)].Known := NextKnown;
  { it was meant for this one test only }
  NextKnown := '';
end;

procedure KNOWN_FAILURE(const Why: string);
begin
  NextKnown := Why;
end;

procedure ADD_FAILURE(const What: string);
begin
  Inc(Failures);
  WriteLn('  check ', Checks, ' failed: ', What);
end;

{ every check comes here, so that they can be counted }
procedure Check(Good: Boolean; const What, Detail: string);
begin
  Inc(Checks);
  if Good then Exit;
  if What = '' then ADD_FAILURE(Detail) else ADD_FAILURE(What + ': ' + Detail);
end;

procedure EXPECT_TRUE(Value: Boolean; const What: string);
begin
  Check(Value, What, 'is false');
end;

procedure EXPECT_FALSE(Value: Boolean; const What: string);
begin
  Check(not Value, What, 'is true');
end;

procedure EXPECT_EQ(Wanted, Got: Int64; const What: string);
begin
  { the text is only made if it is needed }
  if Wanted = Got then Check(True, '', '')
  else Check(False, What, 'wanted ' + IntToStr(Wanted) + ', got ' + IntToStr(Got));
end;

function Z(Text: PAnsiChar): TStringView;
begin
  if Text = nil then Result := TStringView.NoView else Result := SV(Text, StrLen(Text));
end;

function Z(Text: PWideChar): TStringView16;
begin
  if Text = nil then Result := TStringView16.NoView else Result := SV(Text, StrLen(Text));
end;

function u(const Text: UnicodeString): TStringView16;
begin
  Result := SV(Text);
end;

{ what can be seen as it is, and everything else as \x and its number }
function Shown(const V: TStringView): string; overload;
var i: SizeInt;
begin
  if not V.HasValue then Exit('nothing');
  Result := '';
  for i := 0 to V.Len - 1 do
    if V[i] in [' '..'~'] then Result := Result + V[i] else Result := Result + '\x' + HexStr(Ord(V[i]), 2);
  Result := '"' + Result + '"';
end;

function Shown(const V: TStringView16): string; overload;
var i: SizeInt;
begin
  if not V.HasValue then Exit('nothing');
  Result := '';
  for i := 0 to V.Len - 1 do
    if (V[i] >= ' ') and (V[i] <= '~') then Result := Result + AnsiChar(Ord(V[i]))
    else Result := Result + '\x' + HexStr(Ord(V[i]), 4);
  Result := 'u"' + Result + '"';
end;

procedure EXPECT_EQ(const Wanted, Got: TStringView; const What: string);
begin
  if (Wanted.HasValue = Got.HasValue) and (Wanted = Got) then Check(True, '', '')
  else Check(False, What, 'wanted ' + Shown(Wanted) + ', got ' + Shown(Got));
end;

procedure EXPECT_EQ(const Wanted, Got: TStringView16; const What: string);
begin
  { nothing at all is not the same as an empty text }
  if (Wanted.HasValue = Got.HasValue) and (Wanted = Got) then Check(True, '', '')
  else Check(False, What, 'wanted ' + Shown(Wanted) + ', got ' + Shown(Got));
end;

procedure EXPECT_EQ(const Wanted, Got: RawByteString; const What: string);
begin
  EXPECT_EQ(SV(Wanted), SV(Got), What);
end;

procedure EXPECT_EQ(const Wanted, Got: UnicodeString; const What: string);
begin
  EXPECT_EQ(SV(Wanted), SV(Got), What);
end;

procedure EXPECT_EQ(const Wanted: TStringView; const Got: RawByteString; const What: string);
begin
  EXPECT_EQ(Wanted, SV(Got), What);
end;

procedure EXPECT_EQ(const Wanted: TStringView16; const Got: UnicodeString; const What: string);
begin
  EXPECT_EQ(Wanted, SV(Got), What);
end;

procedure EXPECT_EQ(const Wanted: RawByteString; const Got: TStringView; const What: string);
begin
  EXPECT_EQ(SV(Wanted), Got, What);
end;

procedure EXPECT_EQ(Wanted, Got: Boolean; const What: string);
begin
  Check(Wanted = Got, What, 'is ' + BoolToStr(Got, True));
end;

procedure EXPECT_DOUBLE_EQ(Wanted, Got: Double; const What: string);

  { so that numbers which are neighbours differ by 1, over 0 too }
  function Place(X: Double): Int64;
  begin
    { the bits of a number, taken as a whole number, are in the same order }
    Result := Int64(DoubleToBits(X));
    if Result < 0 then Result := Low(Int64) - Result;
  end;

begin
  Check((Wanted = Got) or (Abs(Place(Wanted) - Place(Got)) <= 4), What,
    'wanted ' + FloatToStr(Wanted) + ', got ' + FloatToStr(Got));
end;

procedure EXPECT_EQ(Wanted, Got: TObject; const What: string);
begin
  Check(Wanted = Got, What, 'not the same object');
end;

type
  ECheckFailure = class(Exception);

{ for a test, a CHECK that fails becomes an exception, which can be caught }
procedure RaiseCheckFailure;
begin
  raise ECheckFailure.Create('');
end;

procedure EXPECT_CHECK_DEATH(Proc: TNestedProc; const What: string);
var
  Died: Boolean;
begin
  Died := False;
  CheckFailure := RaiseCheckFailure;
  try
    Proc;
  except
    on ECheckFailure do Died := True;
  end;
  { from here on it ends the program again }
  CheckFailure := nil;
  Check(Died, What, 'it goes on');
end;

{ The arguments of the program are parts of the names of the tests to run. And
  --shard=2/3 runs only the second third of them, so that several processes or
  machines can share the work: each test has one that it belongs to. }
function Chosen(const Name: string): Boolean;
var i: LongInt;
begin
  Result := True;
  for i := 1 to ParamCount do
    if Copy(ParamStr(i), 1, 8) <> '--shard=' then
    begin
      if Pos(ParamStr(i), Name) > 0 then Exit(True);
      Result := False;
    end;
end;

procedure ReadShard(out Shard, Shards: LongInt);
var i: LongInt; Value: string;
begin
  Shard := 1;
  Shards := 1;
  for i := 1 to ParamCount do
    if Copy(ParamStr(i), 1, 8) = '--shard=' then
    begin
      Value := Copy(ParamStr(i), 9, 20);
      Shard := StrToInt(Copy(Value, 1, Pos('/', Value) - 1));
      Shards := StrToInt(Copy(Value, Pos('/', Value) + 1, 20));
    end;
end;

procedure RUN_ALL_TESTS;
const
  { how many milliseconds of a test are worth telling }
  kSlow = 1000;
var
  i, Ran, Failed, Known, Shard, Shards, Turn: LongInt;
  Start, Began, Took: Int64;
  Time: string;
begin
  ReadShard(Shard, Shards);
  Turn := 0;
  Ran := 0;
  Failed := 0;
  Known := 0;
  Start := PlatformMicros;
  for i := 0 to High(Tests) do
  begin
    if not Chosen(Tests[i].Name) then Continue;
    Inc(Turn);
    if Turn mod Shards <> Shard mod Shards then Continue;
    Began := PlatformMicros;
    Checks := 0;
    Failures := 0;
    Inc(Ran);
    { an exception ends only this test, and not the others }
    try
      Tests[i].Proc;
    except
      on E: Exception do
        ADD_FAILURE(E.ClassName + ': ' + E.Message + ' at $' + IntToHex(PtrUInt(ExceptAddr), 8));
    end;
    Took := (PlatformMicros - Began) div 1000;
    Time := '';
    if Took >= kSlow then Time := ' (' + IntToStr(Took) + ' ms)';
    { a test that looks at nothing has not shown anything }
    if Checks = 0 then ADD_FAILURE('there was no check');
    if Tests[i].Known <> '' then
      if Failures > 0 then
      begin
        WriteLn('known ', Tests[i].Name, ': ', Tests[i].Known);
        Inc(Known);
        Continue;
      end
      else ADD_FAILURE('passes now, so it is not a known failure any more');
    if Failures = 0 then WriteLn('ok   ', Tests[i].Name, Time)
    else
    begin
      WriteLn('FAIL ', Tests[i].Name, Time);
      Inc(Failed);
    end;
  end;
  { the last line, which the build scripts look for }
  WriteLn(PlatformName, ': ', Ran, ' tests, ', Failed, ' failed, ', Known, ' known to fail, ',
    (PlatformMicros - Start) div 1000, ' ms');
  { no test at all is a failure too }
  if (Failed > 0) or (Ran = 0) then Halt(1);
  Halt(0);
end;

end.
