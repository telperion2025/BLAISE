{ blink.hyphenation - where a word may be divided. After Chromium 150's
  third_party/blink/renderer/platform/text/hyphenation.cc. Copyright 2015 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Whoever knows the words of a language makes a class of this one. There is none
  yet, and Chromium itself has none unless it has loaded a dictionary. }
unit blink.hyphenation;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view, blink.heap;

type
  THyphenation = class(TGarbageCollected)
  private
    { the values of hyphenate-limit-chars }
    FMinWordLength, FMinPrefixLength, FMinSuffixLength: LongInt;
  public
    { for words with a capital letter at the beginning; else those stay whole }
    HyphenateCapitalizedWord: Boolean;
    constructor Create;
    { these say after how many characters, or 0 if there is no such place }
    function LastHyphenLocation(const Word: TStringView16; BeforeIndex: LongInt): LongInt; virtual; abstract;
    function FirstHyphenLocation(const Word: TStringView16; AfterIndex: LongInt): LongInt; virtual;
    { all, the last one first }
    function HyphenLocations(const Word: TStringView16): TArray<LongInt>; virtual;
    { how many characters are the least, before and after the hyphen and in the whole word. 0 is the usual }
    procedure SetLimits(APrefix, ASuffix, AWord: LongInt);
    function ShouldHyphenateWord(const Word: TStringView16): Boolean;
    property MinWordLength: LongInt read FMinWordLength;
    property MinPrefixLength: LongInt read FMinPrefixLength;
    property MinSuffixLength: LongInt read FMinSuffixLength;
  end;

implementation

uses Math, icu.uchar;

const
  { https://drafts.csswg.org/css-text-4/#propdef-hyphenate-limit-chars }
  kDefaultMinPrefixLength = 2;
  kDefaultMinSuffixLength = 2;
  kDefaultMinWordLength = 5;

constructor THyphenation.Create;
begin
  inherited;
  { the usual ones }
  SetLimits(0, 0, 0);
end;

procedure THyphenation.SetLimits(APrefix, ASuffix, AWord: LongInt);
begin
  { without ASuffix it is the same as APrefix }
  if ASuffix = 0 then ASuffix := APrefix;
  if APrefix = 0 then APrefix := kDefaultMinPrefixLength;
  if ASuffix = 0 then ASuffix := kDefaultMinSuffixLength;
  if AWord = 0 then AWord := kDefaultMinWordLength;
  FMinPrefixLength := APrefix;
  FMinSuffixLength := ASuffix;
  { a shorter word could not have both parts }
  FMinWordLength := Max(AWord, APrefix + ASuffix);
end;

function THyphenation.ShouldHyphenateWord(const Word: TStringView16): Boolean;
begin
  { a name is not divided unless somebody wants it }
  Result := (Word.Len >= FMinWordLength) and (HyphenateCapitalizedWord or not u_isupper(Ord(Word.Data^)));
end;

function THyphenation.FirstHyphenLocation(const Word: TStringView16; AfterIndex: LongInt): LongInt;
var Locations: TArray<LongInt>; I: LongInt;
begin
  { not before the shortest beginning }
  AfterIndex := Max(AfterIndex, FMinPrefixLength - 1);
  Locations := HyphenLocations(Word);
  { from the first place on, as they are sorted the other way round }
  for I := High(Locations) downto 0 do
    if Locations[I] > AfterIndex then
      Exit(Locations[I]);
  Result := 0;
end;

function THyphenation.HyphenLocations(const Word: TStringView16): TArray<LongInt>;
var Location: LongInt;
begin
  Result := nil;
  if Word.Len < FMinWordLength then
    Exit;
  { from the end of the word to its beginning }
  Location := LastHyphenLocation(Word, Word.Len - FMinSuffixLength + 1);
  { 0 also ends it }
  while Location >= FMinPrefixLength do
  begin
    Insert(Location, Result, Length(Result));
    Location := LastHyphenLocation(Word, Location);
  end;
end;

end.
