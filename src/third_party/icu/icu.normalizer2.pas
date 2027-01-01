{ icu.normalizer2 - brings texts that look the same into one form: Unicode's
  normalization form C, and that together with the mapping of UTS #46, which
  is for the names of computers. After normalizer2.h of ICU 78.3.

  The tables are made from ICU's data by tools/icutables.pas. The code is
  written for this port, from the description in chapter 3.11 of the Unicode
  Standard; ICU's own is quicker and longer. Copyright (c) 1991 and later
  Unicode, Inc.; Pascal version copyright (c) 2026 Andrew Christison. Unicode
  licence, see THIRD-PARTY.md. }
unit icu.normalizer2;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses base.strings.string_view, base.strings.utf_string_conversion_utils;

type
  TNormalizer2 = (NFC, UTS46, NFD, NFKC, NFKD);

{ With UTS46, what may not be there becomes U+FFFD. Half a pair of surrogates
  stays }
function Normalize(Form: TNormalizer2; const S: TStringView16): UnicodeString;
function IsNormalized(Form: TNormalizer2; const S: TStringView16): Boolean;
{ where a mark goes: marks of different classes may be in any order, and are
  put in that of their classes. 0 is not a mark, or one that stays }
function GetCombiningClass(C: UChar32): Byte;
{ what the two are together in NFC, or -1 }
function ComposePair(A, B: UChar32): UChar32;
{ one step of the canonical decomposition: A and B, or only A and B = 0. False
  if there is none }
function GetRawDecomposition(C: UChar32; out A, B: UChar32): Boolean;

implementation

const
{$I icu.normalizer2_data.inc}

  { Korean syllables are not in the tables, as they can be calculated }
  SBase = $AC00;
  LBase = $1100;
  VBase = $1161;
  TBase = $11A7;
  LCount = 19;
  VCount = 21;
  TCount = 28;
  SCount = LCount * VCount * TCount;

type
  { a character and its class }
  TItem = record
    C: UChar32;
    Ccc: Byte;
  end;
  TItems = record
    A: array of TItem;
    N: SizeInt;
    class operator Initialize(var X: TItems);
    { in its place among the marks }
    procedure Add(C: UChar32);
    procedure AddText(Text: LongInt);
    procedure AddDecomposed(C: UChar32);
    procedure Compose;
  end;

function GetCombiningClass(C: UChar32): Byte;
begin
  { characters above the table are like the last one in it }
  if LongWord(C) >= kCccCount then C := kCccCount - 1;
  Result := kCccBlocks[kCccIndex[C shr kCccShift] shl kCccShift + C and (1 shl kCccShift - 1)];
end;

function Decomposition(C: UChar32): LongInt; inline;
begin
  if LongWord(C) >= kDecompositionCount then C := kDecompositionCount - 1;
  Result := kDecompositionBlocks[kDecompositionIndex[C shr kDecompositionShift] shl kDecompositionShift +
    C and (1 shl kDecompositionShift - 1)];
end;

function CompatibleDecomposition(C: UChar32): LongInt; inline;
begin
  if LongWord(C) >= kCompatibleCount then C := kCompatibleCount - 1;
  Result := kCompatibleBlocks[kCompatibleIndex[C shr kCompatibleShift] shl kCompatibleShift +
    C and (1 shl kCompatibleShift - 1)];
end;

function Uts46Mapping(C: UChar32): LongInt; inline;
begin
  if LongWord(C) >= kUts46Count then C := kUts46Count - 1;
  Result := kUts46Blocks[kUts46Index[C shr kUts46Shift] shl kUts46Shift + C and (1 shl kUts46Shift - 1)];
end;

function ComposePair(A, B: UChar32): UChar32;
var Lo, Hi, M: LongInt;
begin
  { a consonant and a vowel of Korean }
  if (A >= LBase) and (A < LBase + LCount) and (B >= VBase) and (B < VBase + VCount) then
    Exit(SBase + ((A - LBase) * VCount + (B - VBase)) * TCount);
  { a syllable that has no last consonant yet }
  if (A >= SBase) and (A < SBase + SCount) and ((A - SBase) mod TCount = 0) and (B > TBase) and (B < TBase + TCount)
    then
    Exit(A + (B - TBase));
  { the pairs are in order: half of them each time }
  Lo := 0;
  Hi := High(kPairs);
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    if (kPairs[M, 0] < A) or ((kPairs[M, 0] = A) and (kPairs[M, 1] < B)) then Lo := M + 1
    else if (kPairs[M, 0] = A) and (kPairs[M, 1] = B) then Exit(kPairs[M, 2])
    else Hi := M - 1;
  end;
  Result := -1;
end;

function GetRawDecomposition(C: UChar32; out A, B: UChar32): Boolean;
var Lo, Hi, M: LongInt;
begin
  if (C >= SBase) and (C < SBase + SCount) then
  begin
    { a Korean syllable, without its last consonant or taken apart }
    M := C - SBase;
    if M mod TCount = 0 then
    begin
      A := LBase + M div (VCount * TCount);
      B := VBase + M mod (VCount * TCount) div TCount;
    end
    else begin
      A := C - M mod TCount;
      B := TBase + M mod TCount;
    end;
    Exit(True);
  end;
  Lo := 0;
  Hi := High(kSteps);
  { the others are in order: half of them each time }
  while Lo <= Hi do
  begin
    M := (Lo + Hi) shr 1;
    if kSteps[M, 0] < C then Lo := M + 1
    else if kSteps[M, 0] > C then Hi := M - 1
    else begin
      A := kSteps[M, 1];
      B := kSteps[M, 2];
      Exit(True);
    end;
  end;
  { it is not made of anything }
  A := 0;
  B := 0;
  Result := False;
end;

class operator TItems.Initialize(var X: TItems);
begin
  X.N := 0;
end;

procedure TItems.Add(C: UChar32);
var I: SizeInt; Item: TItem;
begin
  Item.C := C;
  Item.Ccc := GetCombiningClass(C);
  { room for more }
  if N = Length(A) then SetLength(A, N * 2 + 16);
  I := N;
  { behind all marks of a lower class, or of the same }
  if Item.Ccc <> 0 then
    while (I > 0) and (A[I - 1].Ccc > Item.Ccc) do
    begin
      A[I] := A[I - 1];
      Dec(I);
    end;
  A[I] := Item;
  Inc(N);
end;

procedure TItems.AddText(Text: LongInt);
var V: TStringView16; I: SizeInt; C: UChar32;
begin
  { the length, and then the text }
  V := SV(PWideChar(@kTexts[Text + 1]), kTexts[Text]);
  I := 0;
  while I < V.Len do
  begin
    ReadUnicodeCharacter(V, I, C);
    Add(C);
    Inc(I);
  end;
end;

procedure TItems.AddDecomposed(C: UChar32);
var D: LongInt;
begin
  if (C >= SBase) and (C < SBase + SCount) then
  begin
    { Korean syllables are calculated }
    Dec(C, SBase);
    Add(LBase + C div (VCount * TCount));
    Add(VBase + C mod (VCount * TCount) div TCount);
    if C mod TCount <> 0 then Add(TBase + C mod TCount);
    Exit;
  end;
  D := Decomposition(C);
  if D = 0 then Add(C) else AddText(D);
end;

{ Each mark goes into the character before it, if there is one that is both,
  and if no mark of the same class or a higher one is between them }
procedure TItems.Compose;
var I, Starter, Out_: SizeInt; LastCcc: LongInt; Both: UChar32;
begin
  Starter := -1;
  LastCcc := 0;
  Out_ := 0;
  for I := 0 to N - 1 do
  begin
    { it can only be joined if nothing blocks it }
    if (Starter >= 0) and ((LastCcc < A[I].Ccc) or (Starter = Out_ - 1)) then
    begin
      Both := ComposePair(A[Starter].C, A[I].C);
      if Both >= 0 then
      begin
        { the two are one now }
        A[Starter].C := Both;
        Continue;
      end;
    end;
    { marks behind it go into this one }
    if A[I].Ccc = 0 then Starter := Out_;
    LastCcc := A[I].Ccc;
    A[Out_] := A[I];
    Inc(Out_);
  end;
  N := Out_;
end;

function Normalize(Form: TNormalizer2; const S: TStringView16): UnicodeString;
var Items: TItems; I, Quick: SizeInt; C: UChar32; M: LongInt; W: array[0..1] of WideChar; Limit: WideChar;
begin
  { nothing below this one is ever changed, but for capitals }
  case Form of
    TNormalizer2.NFC: Limit := #$0300;
    TNormalizer2.NFKC, TNormalizer2.NFKD: Limit := #$00A0;
    TNormalizer2.NFD: Limit := #$00C0;
  else
    Limit := #$0080;
  end;
  Quick := 0;
  while (Quick < S.Len) and (S.Data[Quick] < Limit) do Inc(Quick);
  { nothing to do, but UTS #46 has no capitals }
  if Quick = S.Len then
  begin
    Result := S.ToString;
    if Form = TNormalizer2.UTS46 then
      for I := 1 to Length(Result) do
        if (Result[I] >= 'A') and (Result[I] <= 'Z') then Result[I] := WideChar(Ord(Result[I]) + 32);
    Exit;
  end;
  SetLength(Items.A, S.Len + 8);
  I := 0;
  while I < S.Len do
  begin
    { half a pair is read as itself }
    if not ReadUnicodeCharacter(S, I, C) and (Ord(S[I]) and $F800 = $D800) then C := Ord(S[I]);
    M := 0;
    case Form of
      { what is mapped before it is taken apart }
      TNormalizer2.UTS46: M := Uts46Mapping(C);
      TNormalizer2.NFKC, TNormalizer2.NFKD: M := CompatibleDecomposition(C);
    end;
    case M of
      { it is mapped to nothing special, to nothing at all, or it may not be
        there }
      0: Items.AddDecomposed(C);
      1: ;
      2: Items.Add($FFFD);
    else
      Items.AddText(M);
    end;
    Inc(I);
  end;
  { the last two forms stay apart }
  if not (Form in [TNormalizer2.NFD, TNormalizer2.NFKD]) then Items.Compose;
  Result := '';
  SetLength(Result, Items.N * 2);
  M := 0;
  { back to UTF-16 }
  for I := 0 to Items.N - 1 do
    for Quick := 0 to Utf16Write(Items.A[I].C, @W) - 1 do
    begin
      Inc(M);
      Result[M] := W[Quick];
    end;
  SetLength(Result, M);
end;

function IsNormalized(Form: TNormalizer2; const S: TStringView16): Boolean;
begin
  Result := S = Normalize(Form, S);
end;

end.
