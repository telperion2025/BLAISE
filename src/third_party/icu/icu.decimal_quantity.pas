{ icu.decimal_quantity - decimal numbers of any length, and how they are rounded. After number_decimalquantity.cpp and
  number_roundingutils.h of ICU 78.3. Copyright (c) 2017 and later Unicode, Inc. and others. Pascal version copyright
  (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here: a number is a row of digits as text, so nothing is ever lost, and no number is too long. }
unit icu.decimal_quantity;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

type
  { as roundingMode of Intl.NumberFormat }
  TRounding = (kCeil, kFloor, kExpand, kTrunc, kHalfCeil, kHalfFloor, kHalfExpand, kHalfTrunc, kHalfEven);

  TQuantityKind = (kFinite, kInfinity, kNaN);

  TDecimalQuantity = record
  private
    procedure Trim;
    procedure RoundAt(Keep: LongInt; Mode: TRounding);
  public
    Kind: TQuantityKind;
    IsNegative: Boolean;
    { without zeros at the start and at the end. '' for zero }
    Digits: RawByteString;
    { what the last digit has to be multiplied with, as a power of ten }
    Scale: LongInt;
    { zeros are shown to have at least this many digits before and behind the point }
    MinInteger, MinFraction: LongInt;
    { for the plurals of compact numbers: by which power of ten it was divided }
    Exponent: LongInt;
    procedure Clear;
    { as JavaScript writes numbers: -12.5e+21, Infinity or NaN }
    function Parse(const S: RawByteString): Boolean;
    function IsZero: Boolean; inline;
    { the power of ten of the first digit }
    function Magnitude: LongInt;
    { the digit for this power of ten }
    function DigitAt(Position: LongInt): LongInt; inline;
    { the powers of ten of the first and the last digit that are shown }
    function UpperDisplay: LongInt;
    function LowerDisplay: LongInt;
    { multiplies it with this power of ten }
    procedure Adjust(Power: LongInt);
    { nothing stays below this power of ten }
    procedure RoundToMagnitude(Position: LongInt; Mode: TRounding);
    { to a multiple of Increment at this power of ten }
    procedure RoundToIncrement(Increment, Position: LongInt; Mode: TRounding);
    { whether it has nothing behind the point }
    function IsInteger: Boolean;
    { up to 18 digits before the point, and nothing of the others }
    function ToInt64: Int64;
    { the digits behind the point as they are shown: with zeros at the end, or without them }
    function Fraction(WithZeros: Boolean): Int64;
    function FractionLength(WithZeros: Boolean): LongInt;
    function Equals(const Other: TDecimalQuantity): Boolean;
    { -1, 0 or 1. NaN is equal to everything }
    function Compare(const Other: TDecimalQuantity): LongInt;
  end;

implementation

const
  { more than any number has }
  kFar = 1000000;

procedure TDecimalQuantity.Clear;
begin
  Kind := TQuantityKind.kFinite;
  IsNegative := False;
  Digits := '';
  Scale := 0;
  MinInteger := 1;
  MinFraction := 0;
  Exponent := 0;
end;

{ takes the zeros away at both ends }
procedure TDecimalQuantity.Trim;
var
  First, Last: SizeInt;
begin
  First := 1;
  while (First <= Length(Digits)) and (Digits[First] = '0') do
    Inc(First);
  Last := Length(Digits);
  while (Last >= First) and (Digits[Last] = '0') do
    Dec(Last);
  Inc(Scale, Length(Digits) - Last);
  Digits := System.Copy(Digits, First, Last - First + 1);
  if Digits = '' then
    Scale := 0;
end;

function TDecimalQuantity.Parse(const S: RawByteString): Boolean;
var
  I, Power, Behind: LongInt;
  HasPoint, HasDigits, IsDown: Boolean;
begin
  Clear;
  Result := False;
  I := 1;
  if (S <> '') and (S[1] in ['-', '+']) then
  begin
    IsNegative := S[1] = '-';
    Inc(I);
  end;
  if System.Copy(S, I, 8) = 'Infinity' then
  begin
    Kind := TQuantityKind.kInfinity;
    Exit(Length(S) = I + 7);
  end;
  if S = 'NaN' then
  begin
    Kind := TQuantityKind.kNaN;
    Exit(True);
  end;
  SetLength(Digits, Length(S));
  Behind := 0;
  Power := 0;
  HasPoint := False;
  HasDigits := False;
  while I <= Length(S) do
  begin
    case S[I] of
      '0'..'9':
        begin
          Inc(Power);
          Digits[Power] := S[I];
          HasDigits := True;
          if HasPoint then
            Inc(Behind);
        end;
      '.':
        begin
          if HasPoint then
            Break;
          HasPoint := True;
        end;
    else
      Break;
    end;
    Inc(I);
  end;
  SetLength(Digits, Power);
  Scale := -Behind;
  if not HasDigits then
    Exit;
  if (I <= Length(S)) and (S[I] in ['e', 'E']) then
  begin
    Inc(I);
    IsDown := False;
    if (I <= Length(S)) and (S[I] in ['-', '+']) then
    begin
      IsDown := S[I] = '-';
      Inc(I);
    end;
    if I > Length(S) then
      Exit;
    Power := 0;
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do
    begin
      if Power < kFar then
        Power := Power * 10 + Ord(S[I]) - 48;
      Inc(I);
    end;
    if IsDown then
      Power := -Power;
    Inc(Scale, Power);
  end;
  Trim;
  Result := I > Length(S);
end;

function TDecimalQuantity.IsZero: Boolean;
begin
  Result := (Digits = '') and (Kind <> TQuantityKind.kInfinity);
end;

function TDecimalQuantity.Magnitude: LongInt;
begin
  Result := Length(Digits) + Scale - 1;
end;

function TDecimalQuantity.DigitAt(Position: LongInt): LongInt;
var
  Index: LongInt;
begin
  Index := Length(Digits) - (Position - Scale);
  if (Index < 1) or (Index > Length(Digits)) then
    Result := 0
  else
    Result := Ord(Digits[Index]) - 48;
end;

function TDecimalQuantity.UpperDisplay: LongInt;
begin
  Result := MinInteger - 1;
  if (Digits <> '') and (Magnitude > Result) then
    Result := Magnitude;
end;

function TDecimalQuantity.LowerDisplay: LongInt;
begin
  Result := -MinFraction;
  if (Digits <> '') and (Scale < Result) then
    Result := Scale;
end;

procedure TDecimalQuantity.Adjust(Power: LongInt);
begin
  if Digits <> '' then
    Inc(Scale, Power);
end;

{ keeps only the first digits, and makes the last of them one larger if the mode says so. Keep may be 0 or less }
procedure TDecimalQuantity.RoundAt(Keep: LongInt; Mode: TRounding);
var
  I: SizeInt;
  { of what goes: less than a half, exactly a half, or more }
  Half, Last: LongInt;
  GoesUp: Boolean;
begin
  if Keep >= Length(Digits) then
    Exit;
  Half := -1;
  if Keep >= 0 then
  begin
    if Digits[Keep + 1] > '5' then
      Half := 1
    else if Digits[Keep + 1] = '5' then
      { there are no zeros at the end, so any more digits make it larger }
      Half := Ord(Length(Digits) > Keep + 1);
  end;
  Last := 0;
  if Keep > 0 then
    Last := Ord(Digits[Keep]) - 48;
  case Mode of
    TRounding.kCeil: GoesUp := not IsNegative;
    TRounding.kFloor: GoesUp := IsNegative;
    TRounding.kExpand: GoesUp := True;
    TRounding.kTrunc: GoesUp := False;
    TRounding.kHalfCeil: GoesUp := (Half > 0) or (Half = 0) and not IsNegative;
    TRounding.kHalfFloor: GoesUp := (Half > 0) or (Half = 0) and IsNegative;
    TRounding.kHalfExpand: GoesUp := Half >= 0;
    TRounding.kHalfTrunc: GoesUp := Half > 0;
  else
    { to the even one }
    GoesUp := (Half > 0) or (Half = 0) and Odd(Last);
  end;
  if Keep < 0 then
  begin
    { all goes, and what is left is a digit further up }
    Inc(Scale, Length(Digits) - Keep);
    Digits := '';
  end
  else
  begin
    Inc(Scale, Length(Digits) - Keep);
    SetLength(Digits, Keep);
  end;
  if GoesUp then
  begin
    I := Length(Digits);
    while (I > 0) and (Digits[I] = '9') do
    begin
      Digits[I] := '0';
      Dec(I);
    end;
    if I > 0 then
      Inc(Digits[I])
    else
      Digits := '1' + Digits;
  end;
  Trim;
end;

procedure TDecimalQuantity.RoundToMagnitude(Position: LongInt; Mode: TRounding);
begin
  if (Digits = '') or (Position <= Scale) then
    Exit;
  RoundAt(Length(Digits) - (Position - Scale), Mode);
end;

procedure TDecimalQuantity.RoundToIncrement(Increment, Position: LongInt; Mode: TRounding);
var
  Quotient: RawByteString;
  I, Rest: LongInt;
  Carry: Int64;
begin
  if Digits = '' then
    Exit;
  { divide by the increment, digit by digit, to one digit more than is needed. Whether anything is left then is all that
    also has to be known, to see on which side of the half it is }
  Quotient := '0';
  Rest := 0;
  for I := Magnitude downto Position - 1 do
  begin
    Rest := Rest * 10 + DigitAt(I);
    Quotient := Quotient + AnsiChar(48 + Rest div Increment);
    Rest := Rest mod Increment;
  end;
  if (Rest <> 0) or (Scale < Position - 1) then
    Quotient := Quotient + '1'
  else
    Quotient := Quotient + '0';
  Scale := Position - 2;
  Digits := Quotient;
  Trim;
  RoundToMagnitude(Position, Mode);
  { and multiply again }
  Carry := 0;
  for I := Length(Digits) downto 1 do
  begin
    Inc(Carry, Int64(Ord(Digits[I]) - 48) * Increment);
    Digits[I] := AnsiChar(48 + Carry mod 10);
    Carry := Carry div 10;
  end;
  while Carry > 0 do
  begin
    Digits := AnsiChar(48 + Carry mod 10) + Digits;
    Carry := Carry div 10;
  end;
  Trim;
end;

function TDecimalQuantity.IsInteger: Boolean;
begin
  Result := (Kind = TQuantityKind.kFinite) and (Scale >= 0);
end;

function TDecimalQuantity.ToInt64: Int64;
var
  I: LongInt;
begin
  Result := 0;
  I := Magnitude;
  if I > 17 then
    I := 17;
  for I := I downto 0 do
    Result := Result * 10 + DigitAt(I);
end;

function TDecimalQuantity.FractionLength(WithZeros: Boolean): LongInt;
begin
  Result := 0;
  if WithZeros then
    Result := -LowerDisplay
  else if Scale < 0 then
    Result := -Scale;
end;

function TDecimalQuantity.Fraction(WithZeros: Boolean): Int64;
var
  I, Count: LongInt;
begin
  Result := 0;
  Count := FractionLength(WithZeros);
  if Count > 18 then
    Count := 18;
  for I := 1 to Count do
    Result := Result * 10 + DigitAt(-I);
end;

function TDecimalQuantity.Equals(const Other: TDecimalQuantity): Boolean;
begin
  Result := (Kind = Other.Kind) and (IsNegative = Other.IsNegative) and (Digits = Other.Digits) and
    (Scale = Other.Scale) and (LowerDisplay = Other.LowerDisplay) and (UpperDisplay = Other.UpperDisplay);
end;

function TDecimalQuantity.Compare(const Other: TDecimalQuantity): LongInt;

  { without the signs }
  function CompareSizes: LongInt;
  begin
    if (Kind = TQuantityKind.kInfinity) or (Other.Kind = TQuantityKind.kInfinity) then
      Exit(Ord(Kind = TQuantityKind.kInfinity) - Ord(Other.Kind = TQuantityKind.kInfinity));
    if (Digits = '') or (Other.Digits = '') then
      Exit(Ord(Digits <> '') - Ord(Other.Digits <> ''));
    if Magnitude <> Other.Magnitude then
      Exit(Ord(Magnitude > Other.Magnitude) * 2 - 1);
    Result := Ord(Digits > Other.Digits) - Ord(Digits < Other.Digits);
  end;

begin
  if (Kind = TQuantityKind.kNaN) or (Other.Kind = TQuantityKind.kNaN) or IsZero and Other.IsZero then
    Exit(0);
  if IsNegative and not IsZero <> (Other.IsNegative and not Other.IsZero) then
  begin
    if IsNegative and not IsZero then
      Exit(-1);
    Exit(1);
  end;
  Result := CompareSizes;
  if IsNegative and not IsZero then
    Result := -Result;
end;

end.
