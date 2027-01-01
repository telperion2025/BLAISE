{ v8.dateparser - reads dates as Date.parse does: those of the standard, and many other ones. After Chromium 150's
  v8/src/date/dateparser.cc, dateparser.h and dateparser-inl.h. Copyright 2011 the V8 project authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.dateparser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.string_;

type
  TDateParts = record
    { Month is 0 to 11 }
    Year, Month, Day, Hour, Minute, Second, Millisecond: LongInt;
    { seconds, if it says so }
    HasOffset: Boolean;
    Offset: LongInt;
  end;

(* The standard has [('-'|'+')yy]yyyy[-MM[-DD]][THH:mm[:ss[.sss]][Z|(+|-)hh:mm]]. Else this is a date of the old kind:
   - Words before the first number do not matter, nor does what is in parentheses.
   - A number followed by ':' is a time. If it is followed by '::' there is a 0 behind it. A number followed by '.' is
     one too, and then there are milliseconds.
   - Other numbers belong to the day. Words that begin like a month in English are that month.
   - Zones are some short names, and '(+|-)(hhmm|hh:)'.
   - There may be no other signs and no ')' behind the first number.
   What is both, as 1970-01-01, is of the standard, and so in UTC. *)
function ParseDate(const Chars: TChars; out Parts: TDateParts): Boolean;

implementation

uses
  v8.char_predicates;

{ a part that the text did not have }
const
  kNone = MaxInt;
  { what more digits say is forgotten }
  kMaxSignificantDigits = 9;

type
  { those from kOtherWord on are words }
  TTokenKind = (kInvalid, kUnknown, kWhiteSpace, kNumber, kSymbol, kEnd, kOtherWord, kMonthName, kZoneName,
    kTimeSeparator, kAmPm);

  { a piece of the text }
  TToken = record
    Kind: TTokenKind;
    { for symbols Value is the character, and for names what they stand for }
    Length, Value: LongInt;
    function IsNumber: Boolean; inline;
    function IsNumberOf(Digits: LongInt): Boolean; inline;
    function IsSymbol(C: AnsiChar): Boolean; inline;
    function IsSign: Boolean; inline;
    { 1 or -1 }
    function Sign: LongInt; inline;
    function IsZ: Boolean; inline;
  end;

  { cuts the text into tokens, and looks one ahead }
  TScanner = record
  private
    FChars: TChars;
    { of the character behind Ch }
    FIndex: LongInt;
    { 0 at the end }
    FCh: LongWord;
    procedure Advance;
    function IsDigit: Boolean; inline;
    function IsLetter: Boolean; inline;
    function ReadNumber: LongInt;
    function ReadWord: TToken;
    function Scan: TToken;
  public
    { the token that comes next }
    Peek: TToken;
    procedure Init(const Chars: TChars);
    function Next: TToken;
    function SkipSymbol(C: AnsiChar): Boolean;
  end;

  { these three collect numbers until it is clear what they are }
  TZoneComposer = record
    Sign, Hour, Minute: LongInt;
    procedure Init;
    procedure SetHours(Offset: LongInt);
    procedure SetSign(Value: LongInt); inline;
    function IsExpecting(N: LongInt): Boolean; inline;
    function IsUtc: Boolean; inline;
    function IsEmpty: Boolean; inline;
    function Write(var Parts: TDateParts): Boolean;
  end;

  TTimeComposer = record
    Parts: array[0..3] of LongInt;
    Count, HourOffset: LongInt;
    { the four are hour, minute, second and millisecond }
    procedure Init;
    function IsExpecting(N: LongInt): Boolean;
    function Add(N: LongInt): Boolean;
    { the last one: all behind it are 0 }
    function AddFinal(N: LongInt): Boolean;
    function Write(var Result_: TDateParts): Boolean;
  end;

  TDayComposer = record
    Parts: array[0..2] of LongInt;
    Count, NamedMonth: LongInt;
    IsIsoDate: Boolean;
    procedure Init;
    function Add(N: LongInt): Boolean;
    { false if the numbers can be no date }
    function Write(var Result_: TDateParts): Boolean;
  end;

  TKeyword = record
    { the first three letters }
    Prefix: array[0..2] of AnsiChar;
    Kind: TTokenKind;
    Value: LongInt;
  end;

{ only the first three letters count, in small ones }
const
  kKeywords: array[0..26] of TKeyword = (
    (Prefix: 'jan'; Kind: TTokenKind.kMonthName; Value: 1),
    (Prefix: 'feb'; Kind: TTokenKind.kMonthName; Value: 2),
    (Prefix: 'mar'; Kind: TTokenKind.kMonthName; Value: 3),
    (Prefix: 'apr'; Kind: TTokenKind.kMonthName; Value: 4),
    (Prefix: 'may'; Kind: TTokenKind.kMonthName; Value: 5),
    (Prefix: 'jun'; Kind: TTokenKind.kMonthName; Value: 6),
    (Prefix: 'jul'; Kind: TTokenKind.kMonthName; Value: 7),
    (Prefix: 'aug'; Kind: TTokenKind.kMonthName; Value: 8),
    (Prefix: 'sep'; Kind: TTokenKind.kMonthName; Value: 9),
    (Prefix: 'oct'; Kind: TTokenKind.kMonthName; Value: 10),
    (Prefix: 'nov'; Kind: TTokenKind.kMonthName; Value: 11),
    (Prefix: 'dec'; Kind: TTokenKind.kMonthName; Value: 12),
    (Prefix: 'am'#0; Kind: TTokenKind.kAmPm; Value: 0),
    (Prefix: 'pm'#0; Kind: TTokenKind.kAmPm; Value: 12),
    (Prefix: 'ut'#0; Kind: TTokenKind.kZoneName; Value: 0),
    (Prefix: 'utc'; Kind: TTokenKind.kZoneName; Value: 0),
    (Prefix: 'z'#0#0; Kind: TTokenKind.kZoneName; Value: 0),
    (Prefix: 'gmt'; Kind: TTokenKind.kZoneName; Value: 0),
    (Prefix: 'cdt'; Kind: TTokenKind.kZoneName; Value: -5),
    (Prefix: 'cst'; Kind: TTokenKind.kZoneName; Value: -6),
    (Prefix: 'edt'; Kind: TTokenKind.kZoneName; Value: -4),
    (Prefix: 'est'; Kind: TTokenKind.kZoneName; Value: -5),
    (Prefix: 'mdt'; Kind: TTokenKind.kZoneName; Value: -6),
    (Prefix: 'mst'; Kind: TTokenKind.kZoneName; Value: -7),
    (Prefix: 'pdt'; Kind: TTokenKind.kZoneName; Value: -7),
    (Prefix: 'pst'; Kind: TTokenKind.kZoneName; Value: -8),
    (Prefix: 't'#0#0; Kind: TTokenKind.kTimeSeparator; Value: 0));

function Token(Kind: TTokenKind; Length, Value: LongInt): TToken; inline;
begin
  Result.Kind := Kind;
  Result.Length := Length;
  Result.Value := Value;
end;

function Between(N, Low_, High_: LongInt): Boolean; inline;
begin
  Result := (N >= Low_) and (N <= High_);
end;

{ --- tokens --- }

function TToken.IsNumber: Boolean;
begin
  Result := Kind = TTokenKind.kNumber;
end;

function TToken.IsNumberOf(Digits: LongInt): Boolean;
begin
  Result := (Kind = TTokenKind.kNumber) and (Length = Digits);
end;

function TToken.IsSymbol(C: AnsiChar): Boolean;
begin
  Result := (Kind = TTokenKind.kSymbol) and (Value = Ord(C));
end;

function TToken.IsSign: Boolean;
begin
  Result := IsSymbol('+') or IsSymbol('-');
end;

{ + is 43 and - is 45 }
function TToken.Sign: LongInt;
begin
  Result := 44 - Value;
end;

{ the letter that the standard has for UTC }
function TToken.IsZ: Boolean;
begin
  Result := (Kind = TTokenKind.kZoneName) and (Length = 1) and (Value = 0);
end;

{ loads the first character and the first token }
procedure TScanner.Init(const Chars: TChars);
begin
  FChars := Chars;
  FIndex := 0;
  Advance;
  Peek := Scan;
end;

{ one character on }
procedure TScanner.Advance;
begin
  FCh := 0;
  if FIndex < FChars.Length then
    FCh := CharAt(FChars, FIndex);
  Inc(FIndex);
end;

function TScanner.IsDigit: Boolean;
begin
  Result := (FCh >= Ord('0')) and (FCh <= Ord('9'));
end;

{ all above Z counts, so that words in other languages are skipped as a whole }
function TScanner.IsLetter: Boolean;
begin
  Result := (FCh >= Ord('A')) and not IsWhiteSpace(FCh);
end;

{ numbers may have any length, and must not overflow }
function TScanner.ReadNumber: LongInt;
var
  Count: LongInt;
begin
  Result := 0;
  Count := 0;
  { zeros in front do not count as digits }
  while FCh = Ord('0') do
    Advance;
  { the others are read, but change nothing }
  while IsDigit do
  begin
    if Count < kMaxSignificantDigits then
      Result := Result * 10 + LongInt(FCh) - Ord('0');
    Inc(Count);
    Advance;
  end;
end;

{ a word, and what it means if it is known }
function TScanner.ReadWord: TToken;
var
  Prefix: array[0..2] of LongWord;
  Count, I, J: LongInt;
begin
  Prefix[0] := 0;
  Prefix[1] := 0;
  Prefix[2] := 0;
  Count := 0;
  while IsLetter do
  begin
    if Count < 3 then
    begin
      { only ASCII letters are made small }
      Prefix[Count] := FCh;
      if (FCh >= Ord('A')) and (FCh <= Ord('Z')) then
        Prefix[Count] := FCh or 32;
    end;
    Inc(Count);
    Advance;
  end;
  { a shorter word has zeros behind it, and so have the keywords }
  for I := 0 to High(kKeywords) do
  begin
    J := 0;
    while (J < 3) and (Prefix[J] = Ord(kKeywords[I].Prefix[J])) do
      Inc(J);
    { only the names of months may be longer }
    if (J = 3) and ((Count <= 3) or (kKeywords[I].Kind = TTokenKind.kMonthName)) then
      Exit(Token(kKeywords[I].Kind, Count, kKeywords[I].Value));
  end;
  Result := Token(TTokenKind.kOtherWord, Count, 0);
end;

{ the next token }
function TScanner.Scan: TToken;
var
  Start, Depth: LongInt;
begin
  Start := FIndex;
  if FCh = 0 then
    Exit(Token(TTokenKind.kEnd, 0, -1));
  if IsDigit then
  begin
    Result := Token(TTokenKind.kNumber, 0, ReadNumber);
    Result.Length := FIndex - Start;
    Exit;
  end;
  { the only signs that mean something }
  if (FCh < 128) and (AnsiChar(FCh) in [':', '-', '+', '.', ')']) then
  begin
    Result := Token(TTokenKind.kSymbol, 1, FCh);
    Advance;
    Exit;
  end;
  if IsLetter then
    Exit(ReadWord);
  Result := Token(TTokenKind.kUnknown, 1, -1);
  if IsWhiteSpaceOrLineTerminator(FCh) then
    Result.Kind := TTokenKind.kWhiteSpace
  { all in parentheses is one unknown token, even if there are others in it }
  else if FCh = Ord('(') then
  begin
    Depth := 0;
    repeat
      if FCh = Ord(')') then
        Dec(Depth)
      else if FCh = Ord('(') then
        Inc(Depth);
      Advance;
    until (Depth <= 0) or (FCh = 0);
    Exit;
  end;
  Advance;
end;

{ gives the token, and reads the one behind it }
function TScanner.Next: TToken;
begin
  Result := Peek;
  Peek := Scan;
end;

{ goes on if this symbol comes, and says whether it did }
function TScanner.SkipSymbol(C: AnsiChar): Boolean;
begin
  Result := Peek.IsSymbol(C);
  if Result then
    Peek := Scan;
end;

{ --- zones --- }

procedure TZoneComposer.Init;
begin
  Sign := kNone;
  Hour := kNone;
  Minute := kNone;
end;

{ a zone such as EST }
procedure TZoneComposer.SetHours(Offset: LongInt);
begin
  SetSign(Offset);
  Hour := Offset * Sign;
  Minute := 0;
end;

procedure TZoneComposer.SetSign(Value: LongInt);
begin
  Sign := 1 - 2 * Ord(Value < 0);
end;

{ after the hours and a colon the minutes come }
function TZoneComposer.IsExpecting(N: LongInt): Boolean;
begin
  Result := (Hour <> kNone) and (Minute = kNone) and Between(N, 0, 59);
end;

function TZoneComposer.IsUtc: Boolean;
begin
  Result := (Hour = 0) and (Minute = 0);
end;

function TZoneComposer.IsEmpty: Boolean;
begin
  Result := Hour = kNone;
end;

{ the parts as seconds }
function TZoneComposer.Write(var Parts: TDateParts): Boolean;
var
  Seconds: LongWord;
begin
  { without a sign the text had no zone }
  Parts.HasOffset := Sign <> kNone;
  Parts.Offset := 0;
  if not Parts.HasOffset then
    Exit(True);
  if Hour = kNone then
    Hour := 0;
  if Minute = kNone then
    Minute := 0;
  Seconds := LongWord(LongWord(Hour) * 3600 + LongWord(Minute) * 60);
  { absurd zones are refused here, so that nothing overflows }
  if Seconds > 1 shl 30 - 1 then
    Exit(False);
  Parts.Offset := LongInt(Seconds) * Sign;
  Result := True;
end;

{ --- times --- }

procedure TTimeComposer.Init;
begin
  Count := 0;
  HourOffset := kNone;
end;

{ can this be the next part of the time? }
function TTimeComposer.IsExpecting(N: LongInt): Boolean;
begin
  Result := (Count = 1) and Between(N, 0, 59) or (Count = 2) and Between(N, 0, 59) or (Count = 3) and Between(N, 0,
    999);
end;

function TTimeComposer.Add(N: LongInt): Boolean;
begin
  Result := Count < 4;
  if not Result then
    Exit;
  Parts[Count] := N;
  Inc(Count);
end;

function TTimeComposer.AddFinal(N: LongInt): Boolean;
begin
  Result := Add(N);
  if Result then
    while Add(0) do
      ;
end;

{ what was not there is 0 }
function TTimeComposer.Write(var Result_: TDateParts): Boolean;
begin
  while Add(0) do
    ;
  { AM and PM only fit to hours up to 12 }
  if HourOffset <> kNone then
  begin
    if not Between(Parts[0], 0, 12) then
      Exit(False);
    { 12 AM is 0 }
    Parts[0] := Parts[0] mod 12 + HourOffset;
  end;
  if not Between(Parts[0], 0, 23) or not Between(Parts[1], 0, 59) or not Between(Parts[2], 0, 59) or not
    Between(Parts[3], 0, 999) then
    { the end of a day may be written this way }
    if (Parts[0] <> 24) or (Parts[1] <> 0) or (Parts[2] <> 0) or (Parts[3] <> 0) then
      Exit(False);
  Result_.Hour := Parts[0];
  Result_.Minute := Parts[1];
  Result_.Second := Parts[2];
  Result_.Millisecond := Parts[3];
  Result := True;
end;

{ --- days --- }

function IsMonth(N: LongInt): Boolean; inline;
begin
  Result := Between(N, 1, 12);
end;

function IsDay(N: LongInt): Boolean; inline;
begin
  Result := Between(N, 1, 31);
end;

{ the numbers of a date in the order in which they came }
procedure TDayComposer.Init;
begin
  Count := 0;
  NamedMonth := kNone;
  IsIsoDate := False;
end;

function TDayComposer.Add(N: LongInt): Boolean;
begin
  Result := Count < 3;
  if not Result then
    Exit;
  Parts[Count] := N;
  Inc(Count);
end;

{ decides which of the numbers is the year }
function TDayComposer.Write(var Result_: TDateParts): Boolean;
var
  Year, Month, Day: LongInt;
begin
  if Count < 1 then
    Exit(False);
  { a missing month or day is the first one }
  while Add(1) do
    ;
  { which is 2000 }
  Year := 0;
  { only numbers, as in 1/2/2020. Americans put the month first }
  if NamedMonth = kNone then
  begin
    { what can be no day is a year, as in 2020/1/2 }
    if IsIsoDate or not IsDay(Parts[0]) then
    begin
      Year := Parts[0];
      Month := Parts[1];
      Day := Parts[2];
    end
    else
    begin
      Month := Parts[0];
      Day := Parts[1];
      Year := Parts[2];
    end;
  end
  { the month had a name, so only the day and the year are left }
  else
  begin
    Month := NamedMonth;
    if not IsDay(Parts[0]) then
    begin
      Year := Parts[0];
      Day := Parts[1];
    end
    else
    begin
      Day := Parts[0];
      Year := Parts[1];
    end;
  end;
  { two digits are a year of this century or the last one }
  if not IsIsoDate then
  begin
    if Between(Year, 0, 49) then
      Inc(Year, 2000)
    else if Between(Year, 50, 99) then
      Inc(Year, 1900);
  end;
  if not IsMonth(Month) or not IsDay(Day) then
    Exit(False);
  Result_.Year := Year;
  { scripts count months from 0 }
  Result_.Month := Month - 1;
  Result_.Day := Day;
  Result := True;
end;

{ --- parsing --- }

{ the first three digits }
function ReadMilliseconds(const Number: TToken): LongInt;
var
  Digits: LongInt;
begin
  Result := Number.Value;
  Digits := Number.Length;
  { .5 is 500 milliseconds, and .05 is 50 }
  if Digits = 1 then
    Result := Result * 100
  else if Digits = 2 then
    Result := Result * 10;
  if Digits > kMaxSignificantDigits then
    Digits := kMaxSignificantDigits;
  { more digits are cut, not rounded }
  while Digits > 3 do
  begin
    Result := Result div 10;
    Dec(Digits);
  end;
end;

{ gives the token at which it stopped, with which the old kind goes on. That is the end if everything was read, and
  kInvalid if this cannot be a date at all }
function ParseIsoDate(var S: TScanner; var Day: TDayComposer; var Time: TTimeComposer;
  var Zone: TZoneComposer): TToken;
var
  Sign: TToken;
  Year, Number: LongInt;
  IsMidnight: Boolean;
begin
  { years with six digits must have a sign }
  if S.Peek.IsSign then
  begin
    Sign := S.Next;
    if not S.Peek.IsNumberOf(6) then
      Exit(Sign);
    Year := S.Next.Value;
    { the standard does not allow -000000 }
    if (Sign.Sign < 0) and (Year = 0) then
      Exit(Sign);
    Day.Add(Sign.Sign * Year);
  end
  { the usual year }
  else if S.Peek.IsNumberOf(4) then
    Day.Add(S.Next.Value)
  else
    Exit(S.Next);
  { the month and the day may be missing }
  if S.SkipSymbol('-') then
  begin
    if not S.Peek.IsNumberOf(2) or not IsMonth(S.Peek.Value) then
      Exit(S.Next);
    Day.Add(S.Next.Value);
    if S.SkipSymbol('-') then
    begin
      if not S.Peek.IsNumberOf(2) or not IsDay(S.Peek.Value) then
        Exit(S.Next);
      Day.Add(S.Next.Value);
    end;
  end;
  { only the letter T or the end may follow, or else this is a text of the old kind }
  if S.Peek.Kind <> TTokenKind.kTimeSeparator then
  begin
    if S.Peek.Kind <> TTokenKind.kEnd then
      Exit(S.Next);
  end
  else
  begin
    { from here on it cannot be of the old kind, so all that is wrong ends it }
    Result := Token(TTokenKind.kInvalid, 0, -1);
    S.Next;
    if not S.Peek.IsNumberOf(2) or not Between(S.Peek.Value, 0, 24) then
      Exit;
    { 24:00 is the end of the day, and nothing may be behind it }
    IsMidnight := S.Peek.Value = 24;
    Time.Add(S.Next.Value);
    { hours alone are no time }
    if not S.SkipSymbol(':') then
      Exit;
    if not S.Peek.IsNumberOf(2) or not Between(S.Peek.Value, 0, 59) or IsMidnight and (S.Peek.Value > 0) then
      Exit;
    Time.Add(S.Next.Value);
    if S.SkipSymbol(':') then
    begin
      if not S.Peek.IsNumberOf(2) or not Between(S.Peek.Value, 0, 59) or IsMidnight and (S.Peek.Value > 0) then
        Exit;
      Time.Add(S.Next.Value);
      if S.SkipSymbol('.') then
      begin
        if not S.Peek.IsNumber or IsMidnight and (S.Peek.Value > 0) then
          Exit;
        Time.Add(ReadMilliseconds(S.Next));
      end;
    end;
    { a zone may follow }
    if S.Peek.IsZ then
    begin
      S.Next;
      Zone.SetHours(0);
    end
    else if S.Peek.IsSign then
    begin
      Zone.SetSign(S.Next.Sign);
      { with or without a colon }
      if S.Peek.IsNumberOf(4) then
      begin
        Number := S.Next.Value;
        if not Between(Number div 100, 0, 23) or not Between(Number mod 100, 0, 59) then
          Exit;
        Zone.Hour := Number div 100;
        Zone.Minute := Number mod 100;
      end
      else
      begin
        if not S.Peek.IsNumberOf(2) or not Between(S.Peek.Value, 0, 23) then
          Exit;
        Zone.Hour := S.Next.Value;
        if not S.SkipSymbol(':') then
          Exit;
        if not S.Peek.IsNumberOf(2) or not Between(S.Peek.Value, 0, 59) then
          Exit;
        Zone.Minute := S.Next.Value;
      end;
    end;
    { nothing may be behind it }
    if S.Peek.Kind <> TTokenKind.kEnd then
      Exit;
  end;
  { a day alone is in UTC, and a time is where the clock is }
  if Zone.IsEmpty and (Time.Count = 0) then
    Zone.SetHours(0);
  { the first number is a year in any case }
  Day.IsIsoDate := True;
  Result := Token(TTokenKind.kEnd, 0, -1);
end;

function ParseDate(const Chars: TChars; out Parts: TDateParts): Boolean;
var
  S: TScanner;
  Day: TDayComposer;
  Time: TTimeComposer;
  Zone: TZoneComposer;
  Token_: TToken;
  HasNumber: Boolean;
  N, Digits: LongInt;

  { False if this is no date }
  function DoNumber: Boolean;
  begin
    Result := False;
    HasNumber := True;
    N := Token_.Value;
    if S.SkipSymbol(':') then
    begin
      { as in 10::30, where the minutes are left out }
      if S.SkipSymbol(':') then
      begin
        if Time.Count > 0 then
          Exit;
        Time.Add(N);
        Time.Add(0);
      end
      else
      begin
        { there are too many parts }
        if not Time.Add(N) then
          Exit;
        if S.Peek.IsSymbol('.') then
          S.Next;
      end;
    end
    { the seconds, with a fraction behind them }
    else if S.SkipSymbol('.') and Time.IsExpecting(N) then
    begin
      Time.Add(N);
      if not S.Peek.IsNumber then
        Exit;
      Time.AddFinal(ReadMilliseconds(S.Next));
    end
    { the minutes of the zone, as in +01:30 }
    else if Zone.IsExpecting(N) then
      Zone.Minute := N
    { the last part of the time, as nothing says that there are more }
    else if Time.IsExpecting(N) then
    begin
      Time.AddFinal(N);
      { a time must end here }
      if (S.Peek.Kind <> TTokenKind.kEnd) and (S.Peek.Kind <> TTokenKind.kWhiteSpace) and not S.Peek.IsZ and not
        S.Peek.IsSign then
        Exit;
    end
    else
    begin
      if not Day.Add(N) then
        Exit;
      { as in 1-Jan-2020 }
      S.SkipSymbol('-');
    end;
    Result := True;
  end;

  { + or - behind a time is a zone }
  function DoSign: Boolean;
  begin
    Zone.SetSign(Token_.Sign);
    N := 0;
    Digits := 0;
    if S.Peek.IsNumber then
    begin
      Digits := S.Peek.Length;
      N := S.Next.Value;
    end;
    HasNumber := True;
    Result := True;
    { the minutes come later, behind the colon }
    if S.Peek.IsSymbol(':') then
    begin
      Zone.Hour := N;
      Zone.Minute := kNone;
    end
    else if (Digits = 1) or (Digits = 2) then
    begin
      Zone.Hour := N;
      Zone.Minute := 0;
    end
    else if (Digits = 3) or (Digits = 4) then
    begin
      Zone.Hour := N div 100;
      Zone.Minute := N mod 100;
    end
    else
      Result := False;
  end;

begin
  S.Init(Chars);
  Day.Init;
  Time.Init;
  Zone.Init;
  { what the standard has is tried first, and may read a part of it }
  Token_ := ParseIsoDate(S, Day, Time, Zone);
  Result := False;
  if Token_.Kind = TTokenKind.kInvalid then
    Exit;
  { words before the first number do not matter, but behind it they do }
  HasNumber := Day.Count > 0;
  { the old kind, token by token }
  while Token_.Kind <> TTokenKind.kEnd do
  begin
    if Token_.IsNumber then
    begin
      if not DoNumber then
        Exit;
    end
    { the words }
    else if Token_.Kind >= TTokenKind.kOtherWord then
    begin
      if (Token_.Kind = TTokenKind.kAmPm) and (Time.Count > 0) then
        Time.HourOffset := Token_.Value
      else if Token_.Kind = TTokenKind.kMonthName then
      begin
        Day.NamedMonth := Token_.Value;
        { as in Jan-1-2020 }
        S.SkipSymbol('-');
      end
      else if (Token_.Kind = TTokenKind.kZoneName) and HasNumber then
        Zone.SetHours(Token_.Value)
      { a word that nobody knows }
      else if HasNumber or S.Peek.IsNumber then
        Exit;
    end
    { a sign without a time before it is only a hyphen }
    else if Token_.IsSign and (Zone.IsUtc or (Time.Count > 0)) then
    begin
      if not DoSign then
        Exit;
    end
    else if (Token_.IsSign or Token_.IsSymbol(')')) and HasNumber then
      Exit;
    Token_ := S.Next;
  end;
  { each of the three checks its own numbers }
  Result := Day.Write(Parts) and Time.Write(Parts) and Zone.Write(Parts);
end;

end.
