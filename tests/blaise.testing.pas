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

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blaise.testing;

{$mode delphi}{$H+}

interface

type
  TTestProc = procedure;

procedure TEST(const Suite, Name: string; Proc: TTestProc);
{ the next test cannot pass here, and why. It runs all the same, is counted
  apart, and is a failure as soon as it does pass }
procedure KNOWN_FAILURE(const Why: string);
{ ends the program, with 1 if a test has failed }
procedure RUN_ALL_TESTS;

procedure EXPECT_TRUE(Value: Boolean; const What: string = '');
procedure EXPECT_FALSE(Value: Boolean; const What: string = '');
procedure EXPECT_EQ(Wanted, Got: Int64; const What: string = ''); overload;
procedure EXPECT_EQ(const Wanted, Got: string; const What: string = ''); overload;
{ the same object? }
procedure EXPECT_EQ(Wanted, Got: TObject; const What: string = ''); overload;
procedure ADD_FAILURE(const What: string);

implementation

uses SysUtils, blaise.platform;

type
  TTest = record
    Name, Known: string;
    Proc: TTestProc;
  end;

var
  Tests: array of TTest;
  NextKnown: string;
  Checks, Failures: LongInt;     { of the test that is running }

procedure TEST(const Suite, Name: string; Proc: TTestProc);
begin
  SetLength(Tests, Length(Tests) + 1);
  Tests[High(Tests)].Name := Suite + '.' + Name;
  Tests[High(Tests)].Proc := Proc;
  Tests[High(Tests)].Known := NextKnown;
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
  Check(Wanted = Got, What, 'wanted ' + IntToStr(Wanted) + ', got ' + IntToStr(Got));
end;

procedure EXPECT_EQ(const Wanted, Got: string; const What: string);
begin
  Check(Wanted = Got, What, 'wanted "' + Wanted + '", got "' + Got + '"');
end;

procedure EXPECT_EQ(Wanted, Got: TObject; const What: string);
begin
  Check(Wanted = Got, What, 'not the same object');
end;

function Chosen(const Name: string): Boolean;
var i: LongInt;
begin
  Result := ParamCount = 0;
  for i := 1 to ParamCount do if Pos(ParamStr(i), Name) > 0 then Result := True;
end;

procedure RUN_ALL_TESTS;
var i, Ran, Failed, Known: LongInt; Start: Int64;
begin
  Ran := 0;
  Failed := 0;
  Known := 0;
  Start := PlatformMillis;
  for i := 0 to High(Tests) do
  begin
    if not Chosen(Tests[i].Name) then Continue;
    Checks := 0;
    Failures := 0;
    Inc(Ran);
    try
      Tests[i].Proc;
    except
      on E: Exception do ADD_FAILURE(E.ClassName + ': ' + E.Message);
    end;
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
    if Failures = 0 then WriteLn('ok   ', Tests[i].Name)
    else
    begin
      WriteLn('FAIL ', Tests[i].Name);
      Inc(Failed);
    end;
  end;
  WriteLn(PlatformName, ': ', Ran, ' tests, ', Failed, ' failed, ', Known, ' known to fail, ', PlatformMillis - Start, ' ms');
  if (Failed > 0) or (Ran = 0) then Halt(1);
  Halt(0);
end;

end.
