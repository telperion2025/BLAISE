{ icu.punycode - text of any characters written with letters, digits and
  hyphens, as RFC 3492 has it. Ported from punycode.cpp, ICU 78.3. Copyright
  (c) 2016 and later Unicode, Inc., 2002-2014 International Business Machines
  Corporation and others; Pascal version copyright (c) 2026 Andrew Christison.
  Unicode licence, see THIRD-PARTY.md.

  The flags for capitals are not there, as nobody here uses them. }
unit icu.punycode;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view;

{ False when Src is too long, or has half a pair of surrogates in it }
function ToPunycode(const Src: TStringView16; out Dest: UnicodeString): Boolean;
{ False when it is none }
function FromPunycode(const Src: TStringView16; out Dest: UnicodeString): Boolean;

implementation

uses base.strings.utf_string_conversion_utils;

const
  { the numbers of RFC 3492 for Punycode }
  BASE_ = 36;
  TMIN = 1;
  TMAX = 26;
  SKEW = 38;
  DAMP = 700;
  INITIAL_BIAS = 72;
  INITIAL_N = $80;
  DELIMITER = '-';

  { It takes time that grows with the square of the length }
  ENCODE_MAX_CODE_UNITS = 1000;
  DECODE_MAX_CHARS = 2000;

function DigitToBasic(Digit: LongInt): WideChar;
begin
  { 0 to 25 are letters, 26 to 35 digits }
  if Digit < 26 then Result := WideChar(Ord('a') + Digit) else Result := WideChar(Ord('0') + Digit - 26);
end;

{ or -1 }
function DecodeDigit(C: WideChar): LongInt;
begin
  case C of
    'a'..'z': Result := Ord(C) - Ord('a');
    'A'..'Z': Result := Ord(C) - Ord('A');
    '0'..'9': Result := Ord(C) - Ord('0') + 26;
  else
    Result := -1;
  end;
end;

function AdaptBias(Delta, Length: LongInt; FirstTime: Boolean): LongInt;
begin
  { the first distance is much larger than the ones after it }
  if FirstTime then Delta := Delta div DAMP else Delta := Delta div 2;
  Inc(Delta, Delta div Length);
  { how many digits the next distance will probably have }
  Result := 0;
  while Delta > (BASE_ - TMIN) * TMAX div 2 do
  begin
    Delta := Delta div (BASE_ - TMIN);
    Inc(Result, BASE_);
  end;
  Inc(Result, (BASE_ - TMIN + 1) * Delta div (Delta + SKEW));
end;

function Threshold(K, Bias: LongInt): LongInt;
begin
  { how much a digit is worth here, from 1 to 26 }
  Result := K - Bias;
  if Result < TMIN then Result := TMIN
  else if K >= Bias + TMAX then Result := TMAX;
end;

function ToPunycode(const Src: TStringView16; out Dest: UnicodeString): Boolean;
var
  Points: array of UChar32; I: SizeInt; C: UChar32; Count, Handled, Basic, N, M, Delta, Bias, J, Q, K, T: LongInt;
begin
  Dest := '';
  if Src.Len > ENCODE_MAX_CODE_UNITS then Exit(False);
  Points := nil;
  { all characters, as numbers }
  SetLength(Points, Src.Len);
  Count := 0;
  I := 0;
  { what is ASCII goes first }
  while I < Src.Len do
  begin
    if Src[I] < #$80 then
    begin
      C := 0;
      Dest := Dest + Src[I];
    end
    { half a pair }
    else if (Ord(Src[I]) and $F800 = $D800) and ((I + 1 = Src.Len) or not ReadUnicodeCharacter(Src, I, C)) then
      Exit(False)
    else if Ord(Src[I]) and $F800 <> $D800 then C := Ord(Src[I]);
    Points[Count] := C;
    Inc(Count);
    Inc(I);
  end;
  { the hyphen only if there was anything before it }
  Basic := Length(Dest);
  if Basic > 0 then Dest := Dest + DELIMITER;
  N := INITIAL_N;
  Delta := 0;
  Bias := INITIAL_BIAS;
  Handled := Basic;
  while Handled < Count do
  begin
    { the next larger one }
    M := MaxInt;
    for J := 0 to Count - 1 do
      if (Points[J] >= N) and (Points[J] < M) then M := Points[J];
    { too large a number }
    if M - N > (MaxInt - Handled - Delta) div (Handled + 1) then Exit(False);
    Inc(Delta, (M - N) * (Handled + 1));
    N := M;
    { for each character of that kind, how far it is from the last one }
    for J := 0 to Count - 1 do
      if Points[J] < N then Inc(Delta)
      else if Points[J] = N then
      begin
        Q := Delta;
        K := BASE_;
        { the distance, with digits whose worth changes }
        repeat
          T := Threshold(K, Bias);
          if Q < T then Break;
          Dest := Dest + DigitToBasic(T + (Q - T) mod (BASE_ - T));
          Q := (Q - T) div (BASE_ - T);
          Inc(K, BASE_);
        until False;
        Dest := Dest + DigitToBasic(Q);
        Bias := AdaptBias(Delta, Handled + 1, Handled = Basic);
        Delta := 0;
        Inc(Handled);
      end;
    { on to the next character }
    Inc(Delta);
    Inc(N);
  end;
  Result := True;
end;

function FromPunycode(const Src: TStringView16; out Dest: UnicodeString): Boolean;
var
  Points: array of UChar32; Count, Basic, N, I, OldI, Bias, W, K, Digit, T, J: LongInt; In_: SizeInt;
  Units: array[0..1] of WideChar;
begin
  Dest := '';
  Result := False;
  if Src.Len > DECODE_MAX_CHARS then Exit;
  Basic := Src.Len;
  { the last hyphen: all before it is as it was }
  repeat
    Dec(Basic);
  until (Basic <= 0) or (Src[Basic] = DELIMITER);
  if Basic < 0 then Basic := 0;
  Points := nil;
  SetLength(Points, Src.Len + 1);
  for J := 0 to Basic - 1 do
  begin
    if Src[J] >= #$80 then Exit;
    Points[J] := Ord(Src[J]);
  end;
  Count := Basic;
  { on from the first character that is not ASCII }
  N := INITIAL_N;
  I := 0;
  Bias := INITIAL_BIAS;
  if Basic > 0 then In_ := Basic + 1 else In_ := 0;
  while In_ < Src.Len do
  begin
    { a number of any length, that says how far to go }
    OldI := I;
    W := 1;
    K := BASE_;
    repeat
      if In_ >= Src.Len then Exit;
      Digit := DecodeDigit(Src[In_]);
      Inc(In_);
      { not a digit, or too large }
      if (Digit < 0) or (Digit > (MaxInt - I) div W) then Exit;
      Inc(I, Digit * W);
      T := Threshold(K, Bias);
      if Digit < T then Break;
      if W > MaxInt div (BASE_ - T) then Exit;
      W := W * (BASE_ - T);
      Inc(K, BASE_);
    until False;
    { there is one character more, and the number says which one, and where }
    Inc(Count);
    Bias := AdaptBias(I - OldI, Count, OldI = 0);
    if I div Count > MaxInt - N then Exit;
    Inc(N, I div Count);
    I := I mod Count;
    { there is no such character }
    if (N > $10FFFF) or (N and $FFFFF800 = $D800) then Exit;
    { room for it among the others }
    if I < Count - 1 then Move(Points[I], Points[I + 1], (Count - 1 - I) * SizeOf(UChar32));
    Points[I] := N;
    Inc(I);
  end;
  { back to UTF-16 }
  for J := 0 to Count - 1 do
    for K := 0 to Utf16Write(Points[J], @Units) - 1 do Dest := Dest + Units[K];
  Result := True;
end;

end.
