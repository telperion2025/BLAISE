{ icu.uchar - what characters are, as Unicode says. After uchar.h and
  ubidi_props.h of ICU 78.3; the tables are made by tools/icutables.pas and
  are not ICU's own. Copyright (c) 1991 and later Unicode, Inc.; Pascal version
  copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md. }
unit icu.uchar;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses base.strings.utf_string_conversion_utils;

type
  { in the order of ICU's enumerations }
  TCharCategory = (Unassigned, UppercaseLetter, LowercaseLetter, TitlecaseLetter, ModifierLetter, OtherLetter,
    NonSpacingMark, EnclosingMark, CombiningSpacingMark, DecimalDigitNumber, LetterNumber, OtherNumber, SpaceSeparator,
    LineSeparator, ParagraphSeparator, ControlChar, FormatChar, PrivateUseChar, Surrogate, DashPunctuation,
    StartPunctuation, EndPunctuation, ConnectorPunctuation, OtherPunctuation, MathSymbol, CurrencySymbol,
    ModifierSymbol, OtherSymbol, InitialPunctuation, FinalPunctuation);

  { of writing }
  TCharDirection = (LeftToRight, RightToLeft, EuropeanNumber, EuropeanNumberSeparator, EuropeanNumberTerminator,
    ArabicNumber, CommonNumberSeparator, BlockSeparator, SegmentSeparator, WhiteSpaceNeutral, OtherNeutral,
    LeftToRightEmbedding, LeftToRightOverride, RightToLeftArabic, RightToLeftEmbedding, RightToLeftOverride,
    PopDirectionalFormat, DirNonSpacingMark, BoundaryNeutral, FirstStrongIsolate, LeftToRightIsolate,
    RightToLeftIsolate, PopDirectionalIsolate);
  TCharDirections = set of TCharDirection;

  { with its neighbours, in scripts like the Arabic one }
  TJoiningType = (NonJoining, JoinCausing, DualJoining, LeftJoining, RightJoining, Transparent);

  { of these properties of Unicode the ones that are needed so far; in the
    order in which tools/icutables.pas has them }
  TBinaryProperty = (Alphabetic, WhiteSpace, Lowercase, Uppercase, Cased, CaseIgnorable, SoftDotted,
    ChangesWhenUppercased, Ideographic, UnifiedIdeograph, DefaultIgnorableCodePoint, GraphemeBase, GraphemeExtend,
    ExtendedPictographic, Emoji, EmojiPresentation, EmojiModifier, EmojiModifierBase, EmojiComponent, RegionalIndicator,
    BidiMirrored, BidiControl, JoinControl, VariationSelector, Dash, QuotationMark, Diacritic, NoncharacterCodePoint,
    IDStart, IDContinue);

  { the classes of UAX #14, by their short names }
  TLineBreak = (XX, AI, AL, B2, BA, BB, BK, CB, CL, CM, CR, EX, GL, HY, ID, &IN, &IS, LF, NS, NU, OP, PO, PR, QU, SA,
    SG,
    SP, SY, ZW, NL, WJ, H2, H3, JL, JT, JV, CP, CJ, HL, RI, EB, EM, ZWJ, AK, AP, &AS, VF, VI, HH);

  TDecompositionType = (None, Canonical, Compat, Circle, Final, Font, Fraction, Initial, Isolated, Medial, Narrow,
    NoBreak, Small, Square, Sub, Super, Vertical, Wide);

  TEastAsianWidth = (Neutral, Ambiguous, Halfwidth, Fullwidth, Narrow, Wide);

  TBidiPairedBracketType = (None, Open, Close);

  TVerticalOrientation = (Rotated, TransformedRotated, TransformedUpright, Upright);

const
{$I icu.ublock_codes.inc}

function u_charType(C: UChar32): TCharCategory;
function u_charDirection(C: UChar32): TCharDirection;
function ubidi_getJoiningType(C: UChar32): TJoiningType;
{ These are u_hasBinaryProperty and u_getIntPropertyValue of ICU, each property
  with its own type }
function u_hasBinaryProperty(C: UChar32; Which: TBinaryProperty): Boolean;
function u_lineBreak(C: UChar32): TLineBreak;
function u_decompositionType(C: UChar32): TDecompositionType;
function u_eastAsianWidth(C: UChar32): TEastAsianWidth;
function u_bidiPairedBracketType(C: UChar32): TBidiPairedBracketType;
function u_verticalOrientation(C: UChar32): TVerticalOrientation;
{ one of the UBLOCK_ numbers }
function ublock_getCode(C: UChar32): LongInt;
{ the character whose picture is that of this one in a mirror, or C itself }
function u_charMirror(C: UChar32): UChar32;
{ the other one of two brackets, or C itself }
function u_getBidiPairedBracket(C: UChar32): UChar32;
function u_isalpha(C: UChar32): Boolean;
function u_isalnum(C: UChar32): Boolean;
function u_isupper(C: UChar32): Boolean;
function u_islower(C: UChar32): Boolean;
function u_ispunct(C: UChar32): Boolean;
function u_isprint(C: UChar32): Boolean;
{ it belongs to the character before it }
function IsMark(C: UChar32): Boolean;

implementation

const
{$I icu.uchar_data.inc}

function Props(C: UChar32): LongWord; inline;
begin
  { characters above the table are like the last one in it }
  if LongWord(C) >= kPropsCount then C := kPropsCount - 1;
  Result := kPropsBlocks[kPropsIndex[C shr kPropsShift] shl kPropsShift + C and (1 shl kPropsShift - 1)];
end;

function Shape(C: UChar32): LongWord; inline;
begin
  if LongWord(C) >= kShapeCount then C := kShapeCount - 1;
  Result := kShapeBlocks[kShapeIndex[C shr kShapeShift] shl kShapeShift + C and (1 shl kShapeShift - 1)];
end;

function Flags(C: UChar32): LongWord; inline;
begin
  if LongWord(C) >= kFlagsCount then C := kFlagsCount - 1;
  Result := kFlagsBlocks[kFlagsIndex[C shr kFlagsShift] shl kFlagsShift + C and (1 shl kFlagsShift - 1)];
end;

function u_charType(C: UChar32): TCharCategory;
begin
  { five bits, then five, and the rest }
  Result := TCharCategory(Props(C) and 31);
end;

function u_charDirection(C: UChar32): TCharDirection;
begin
  Result := TCharDirection(Props(C) shr 5 and 31);
end;

function ubidi_getJoiningType(C: UChar32): TJoiningType;
begin
  Result := TJoiningType(Props(C) shr 10);
end;

function u_hasBinaryProperty(C: UChar32; Which: TBinaryProperty): Boolean;
begin
  { the lowest two bits are for something else }
  Result := Flags(C) shr (2 + Ord(Which)) and 1 <> 0;
end;

function u_lineBreak(C: UChar32): TLineBreak;
begin
  { six bits, five, three, and the rest }
  Result := TLineBreak(Shape(C) and 63);
end;

function u_decompositionType(C: UChar32): TDecompositionType;
begin
  Result := TDecompositionType(Shape(C) shr 6 and 31);
end;

function u_eastAsianWidth(C: UChar32): TEastAsianWidth;
begin
  Result := TEastAsianWidth(Shape(C) shr 11 and 7);
end;

function u_bidiPairedBracketType(C: UChar32): TBidiPairedBracketType;
begin
  Result := TBidiPairedBracketType(Shape(C) shr 14);
end;

function u_verticalOrientation(C: UChar32): TVerticalOrientation;
begin
  Result := TVerticalOrientation(Flags(C) and 3);
end;

function ublock_getCode(C: UChar32): LongInt;
var A, B, M: SizeInt;
begin
  { half of them each time }
  A := 0;
  B := Length(kUnicodeBlocks) div 3 - 1;
  while A <= B do
  begin
    M := (A + B) shr 1;
    if LongWord(C) < kUnicodeBlocks[M * 3] then B := M - 1
    else if LongWord(C) > kUnicodeBlocks[M * 3 + 1] then A := M + 1
    else Exit(kUnicodeBlocks[M * 3 + 2]);
  end;
  Result := UBLOCK_NO_BLOCK;
end;

{ Pairs has two each, in the order of the first ones }
function FindPair(const Pairs: array of Word; C: UChar32): UChar32;
var A, B, M: SizeInt;
begin
  A := 0;
  B := Length(Pairs) div 2 - 1;
  while A <= B do
  begin
    M := (A + B) shr 1;
    if C < Pairs[M * 2] then B := M - 1
    else if C > Pairs[M * 2] then A := M + 1
    else Exit(Pairs[M * 2 + 1]);
  end;
  Result := C;
end;

function u_charMirror(C: UChar32): UChar32;
begin
  Result := FindPair(kMirrors, C);
end;

function u_getBidiPairedBracket(C: UChar32): UChar32;
begin
  Result := FindPair(kBrackets, C);
end;

function u_isalpha(C: UChar32): Boolean;
begin
  Result := u_charType(C) in [TCharCategory.UppercaseLetter..TCharCategory.OtherLetter];
end;

function u_isalnum(C: UChar32): Boolean;
begin
  Result := u_charType(C) in [TCharCategory.UppercaseLetter..TCharCategory.OtherLetter,
    TCharCategory.DecimalDigitNumber];
end;

function u_isupper(C: UChar32): Boolean;
begin
  Result := u_charType(C) = TCharCategory.UppercaseLetter;
end;

function u_islower(C: UChar32): Boolean;
begin
  Result := u_charType(C) = TCharCategory.LowercaseLetter;
end;

function u_ispunct(C: UChar32): Boolean;
begin
  Result := u_charType(C) in [TCharCategory.DashPunctuation..TCharCategory.OtherPunctuation,
    TCharCategory.InitialPunctuation, TCharCategory.FinalPunctuation];
end;

function u_isprint(C: UChar32): Boolean;
begin
  Result := not (u_charType(C) in [TCharCategory.Unassigned, TCharCategory.ControlChar..TCharCategory.Surrogate]);
end;

function IsMark(C: UChar32): Boolean;
begin
  Result := u_charType(C) in [TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark,
    TCharCategory.CombiningSpacingMark];
end;

end.
