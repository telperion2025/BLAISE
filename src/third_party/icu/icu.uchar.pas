{ icu.uchar - what characters are, as Unicode says. After uchar.h and
  ubidi_props.h of ICU 78.3; the tables are made by tools/icutables.pas and
  are not ICU's own. Copyright (c) 1991 and later Unicode, Inc.; Pascal version
  copyright (c) 2026 telperion2025. Unicode licence, see THIRD-PARTY.md. }
unit icu.uchar;

{$mode delphi}{$H+}{$scopedenums on}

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

function u_charType(C: UChar32): TCharCategory;
function u_charDirection(C: UChar32): TCharDirection;
function ubidi_getJoiningType(C: UChar32): TJoiningType;
{ it belongs to the character before it }
function IsMark(C: UChar32): Boolean;

implementation

const
{$I icu.uchar_data.inc}

function Props(C: UChar32): LongWord; inline;
begin
  if LongWord(C) >= kPropsCount then C := kPropsCount - 1;
  Result := kPropsBlocks[kPropsIndex[C shr kPropsShift] shl kPropsShift + C and (1 shl kPropsShift - 1)];
end;

function u_charType(C: UChar32): TCharCategory;
begin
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

function IsMark(C: UChar32): Boolean;
begin
  Result := u_charType(C) in [TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark, TCharCategory.CombiningSpacingMark];
end;

end.
