{ the part of base.strings.string_number_conversions that is the same for both
  kinds of character; TView says which. }
{$ifdef INTERFACE_PART}
function StringToInt(const Input: TView; out Output: LongInt): Boolean; overload;
function StringToUint(const Input: TView; out Output: LongWord): Boolean; overload;
function StringToInt64(const Input: TView; out Output: Int64): Boolean; overload;
function StringToUint64(const Input: TView; out Output: QWord): Boolean; overload;
function StringToSizeT(const Input: TView; out Output: SizeUInt): Boolean; overload;
{ an exponent may follow, but neither NaN nor Infinity are known }
function StringToDouble(const Input: TView; out Output: Double): Boolean; overload;
{$else}
{ MaxNegative is the size of the smallest number, 0 when there is no sign }
function StringToNumber(const Input: TView; Base_: LongWord; MaxPositive, MaxNegative: QWord; out Value: QWord): Boolean; overload;
var I, First: SizeInt; D: LongInt; Limit: QWord; Negative: Boolean;
begin
  Value := 0;
  { a space in front makes the result False, but the number is read all the
    same }
  I := 0;
  while (I < Input.Len) and IsAsciiWhitespace(Input.Data[I]) do Inc(I);
  Result := I = 0;
  Negative := False;
  Limit := MaxPositive;
  { a sign may stand in front, but a - only where there are negative numbers }
  if I < Input.Len then
    if Input.Data[I] = '-' then
    begin
      { for a number without a sign: nothing was read, so it is 0 }
      if MaxNegative = 0 then Exit(False);
      Negative := True;
      Limit := MaxNegative;
      Inc(I);
    end
    else if Input.Data[I] = '+' then Inc(I);
  { no digit at all }
  if I >= Input.Len then Exit(False);
  { 0x is skipped, but only if something comes after it }
  if (Base_ = 16) and (Input.Len - I > 2) and (Input.Data[I] = '0') and
    ((Input.Data[I + 1] = 'x') or (Input.Data[I + 1] = 'X')) then Inc(I, 2);
  First := I;
  while I < Input.Len do
  begin
    D := CharToDigit(Ord(Input.Data[I]), Base_);
    if D < 0 then
    begin
      Result := False;
      Break;
    end;
    { would Value * Base_ + D be above the limit? Asked without calculating it.
      A single digit always fits }
    if (I > First) and ((Value > Limit div Base_) or ((Value = Limit div Base_) and (QWord(D) > Limit mod Base_))) then
    begin
      { it stops at the end of the range, and the rest of the text is not looked
        at }
      Value := Limit;
      Result := False;
      Break;
    end;
    Value := Value * Base_ + QWord(D);
    Inc(I);
  end;
  {$push}{$Q-}{$R-}
  if Negative then Value := 0 - Value;
  {$pop}
end;

function StringToInt(const Input: TView; out Output: LongInt): Boolean;
var V: QWord;
begin
  Result := StringToNumber(Input, 10, High(LongInt), QWord(1) shl 31, V);
  { the lowest 32 bits, with their sign }
  Output := LongInt(LongWord(V and $FFFFFFFF));
end;

function StringToUint(const Input: TView; out Output: LongWord): Boolean;
var V: QWord;
begin
  Result := StringToNumber(Input, 10, High(LongWord), 0, V);
  Output := LongWord(V);
end;

function StringToInt64(const Input: TView; out Output: Int64): Boolean;
begin
  Result := StringToNumber(Input, 10, High(Int64), QWord(1) shl 63, QWord(Output));
end;

function StringToUint64(const Input: TView; out Output: QWord): Boolean;
begin
  Result := StringToNumber(Input, 10, High(QWord), 0, Output);
end;

function StringToSizeT(const Input: TView; out Output: SizeUInt): Boolean;
var V: QWord;
begin
  Result := StringToNumber(Input, 10, High(SizeUInt), 0, V);
  Output := V;
end;

function StringToDouble(const Input: TView; out Output: Double): Boolean;
var
  Digits: array[0..MAX_SIGNIFICANT] of Byte;
  I, Junk: SizeInt; Count, Exponent, Shift: LongInt;
  Negative, NegativeExponent, AnyDigit, Point: Boolean; D: LongInt;
begin
  Output := 0;
  I := 0;
  { as in StringToNumber: skipped, but not right }
  while (I < Input.Len) and IsWhitespace(Input.Data[I]) do Inc(I);
  Result := I = 0;
  Negative := False;
  if (I < Input.Len) and ((Input.Data[I] = '-') or (Input.Data[I] = '+')) then
  begin
    Negative := Input.Data[I] = '-';
    Inc(I);
  end;
  { the digits go into Digits as if there were no point, and Exponent counts how
    many of them are behind it }
  Count := 0;
  Exponent := 0;
  AnyDigit := False;
  Point := False;
  while I < Input.Len do
  begin
    D := Ord(Input.Data[I]) - Ord('0');
    if (Input.Data[I] = '.') and not Point then Point := True
    else if (D >= 0) and (D <= 9) then
    begin
      AnyDigit := True;
      { the limit is for texts of an enormous length }
      if Point and (Exponent > -MaxInt div 2) then Dec(Exponent);
      { zeros in front do not count as digits, but they do move the point }
      if (Count > 0) or (D > 0) then
        if Count < MAX_SIGNIFICANT then
        begin
          Digits[Count] := D;
          Inc(Count);
        end
        else
        begin
          { only whether there was anything else }
          if D > 0 then
          begin
            Digits[MAX_SIGNIFICANT] := 1;
            Count := MAX_SIGNIFICANT + 1;
          end;
          { a digit that is not kept stands for a power of 10 }
          if Exponent < MaxInt div 2 then Inc(Exponent);
        end;
    end
    else Break;
    Inc(I);
  end;
  if not AnyDigit then Exit(False);
  { the digit that stands for the rest is one place further down }
  if Count > MAX_SIGNIFICANT then Dec(Exponent);
  if (I < Input.Len) and ((Input.Data[I] = 'e') or (Input.Data[I] = 'E')) then
  begin
    { if no digit comes after the e, the e does not belong to the number }
    Junk := I;
    Inc(I);
    NegativeExponent := False;
    if (I < Input.Len) and ((Input.Data[I] = '-') or (Input.Data[I] = '+')) then
    begin
      NegativeExponent := Input.Data[I] = '-';
      Inc(I);
    end;
    if (I < Input.Len) and IsAsciiDigit(Input.Data[I]) then
    begin
      Shift := 0;
      while (I < Input.Len) and IsAsciiDigit(Input.Data[I]) do
      begin
        { beyond this any exponent gives 0 or infinity }
        if Shift < 100000000 then Shift := Shift * 10 + Ord(Input.Data[I]) - Ord('0');
        Inc(I);
      end;
      if NegativeExponent then Dec(Exponent, Shift) else Inc(Exponent, Shift);
    end
    else I := Junk;
  end;
  Output := DigitsToDouble(Digits, Count, Exponent);
  { too large for a double }
  if DoubleToBits(Output) = INFINITY_BITS then Result := False;
  if Negative then Output := -Output;
  { something stands behind it }
  if I < Input.Len then Result := False;
end;
{$endif}
