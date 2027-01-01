{ base.strings.string_split - splits a text into parts. Ported from
  base/strings/string_split.h, .cc and string_split_internal.h, Chromium
  150.0.7871.323. Copyright 2012 and 2020 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:

  - SplitStringOnce and RSplitStringOnce return whether the separator is there,
    and the two halves through variables, not as a std::optional pair.
  - TWhitespaceHandling and TSplitResult have the names of the original's
    values, TRIM_WHITESPACE and the like. }
unit base.strings.string_split;

{$mode delphi}{$H+}{$implicitexceptions off}{$macro on}

interface

uses base.strings.string_view, base.strings.string_util;

type
  { what happens to blanks around each part }
  TWhitespaceHandling = (KEEP_WHITESPACE, TRIM_WHITESPACE);
  { SPLIT_WANT_ALL makes three empty parts of ',,', SPLIT_WANT_NONEMPTY none }
  TSplitResult = (SPLIT_WANT_ALL, SPLIT_WANT_NONEMPTY);

  { looks at the text that was split; they are good for as long as it is }
  TStringViewArray = array of TStringView;
  TStringViewArray16 = array of TStringView16;

  TStringPair = record
    First, Second: RawByteString;
  end;
  TStringPairs = array of TStringPair;

  TStringViewPair = record
    First, Second: TStringView;
  end;
  TStringViewPairs = array of TStringViewPair;

{ at the first Separator, or the first of any of Separators. Neither half has
  it. If there is none, returns False and leaves them alone }
function SplitStringOnce(const Input: TStringView; Separator: AnsiChar;
  var First, Second: TStringView): Boolean; overload;
function SplitStringOnce(const Input, Separators: TStringView; var First, Second: TStringView): Boolean; overload;
{ at the last one }
function RSplitStringOnce(const Input: TStringView; Separator: AnsiChar;
  var First, Second: TStringView): Boolean; overload;
function RSplitStringOnce(const Input, Separators: TStringView; var First, Second: TStringView): Boolean; overload;

{$define INTERFACE_PART}
{$define TView := TStringView}{$define TViews := TStringViewArray}
{$define TText := RawByteString}{$define TTexts := TStringArray}
{$I base.strings.string_split.inc}
{$define TView := TStringView16}{$define TViews := TStringViewArray16}
{$define TText := UnicodeString}{$define TTexts := TStringArray16}
{$I base.strings.string_split.inc}
{$undef INTERFACE_PART}

{ 'a:1,b:2' into its keys and values, without the blanks before a key and after
  a value. True if each has both; a part without KeyValueDelimiter becomes an
  empty pair. The Views are looks at Input, which must stay }
function SplitStringIntoKeyValuePairs(const Input: TStringView; KeyValueDelimiter, PairDelimiter: AnsiChar;
  out Pairs: TStringPairs): Boolean;
function SplitStringIntoKeyValueViewPairs(const Input: TStringView; KeyValueDelimiter, PairDelimiter: AnsiChar;
  out Pairs: TStringViewPairs): Boolean;
{ PairDelimiter may be a text of any length here }
function SplitStringIntoKeyValuePairsUsingSubstr(const Input: TStringView; KeyValueDelimiter: AnsiChar;
  const PairDelimiter: TStringView; out Pairs: TStringPairs): Boolean;
function SplitStringIntoKeyValueViewPairsUsingSubstr(const Input: TStringView; KeyValueDelimiter: AnsiChar;
  const PairDelimiter: TStringView; out Pairs: TStringViewPairs): Boolean;

implementation

{$define TView := TStringView}{$define TViews := TStringViewArray}{$define kSpaces := kWhitespaceASCII}
{$define TText := RawByteString}{$define TTexts := TStringArray}
{$I base.strings.string_split.inc}
{$define TView := TStringView16}{$define TViews := TStringViewArray16}{$define kSpaces := kWhitespaceUTF16}
{$define TText := UnicodeString}{$define TTexts := TStringArray16}
{$I base.strings.string_split.inc}

{ Input may be First or Second itself }
procedure SplitAt(Input: TStringView; Position: SizeInt; var First, Second: TStringView);
begin
  { First may be the same variable as the caller's Input, but Input here is a
    copy }
  First := Input.Substr(0, Position);
  { without the separator, which is one character }
  Second := Input.Substr(Position + 1);
end;

function SplitStringOnce(const Input: TStringView; Separator: AnsiChar; var First, Second: TStringView): Boolean;
begin
  Result := SplitStringOnce(Input, SV(@Separator, 1), First, Second);
end;

function SplitStringOnce(const Input, Separators: TStringView; var First, Second: TStringView): Boolean;
var I: SizeInt;
begin
  { the first that is any of them }
  for I := 0 to Input.Len - 1 do
    if Separators.Find(Input[I]) <> npos then
    begin
      SplitAt(Input, I, First, Second);
      Exit(True);
    end;
  Result := False;
end;

function RSplitStringOnce(const Input: TStringView; Separator: AnsiChar; var First, Second: TStringView): Boolean;
begin
  Result := RSplitStringOnce(Input, SV(@Separator, 1), First, Second);
end;

function RSplitStringOnce(const Input, Separators: TStringView; var First, Second: TStringView): Boolean;
var I: SizeInt;
begin
  { the same from the end }
  for I := Input.Len - 1 downto 0 do
    if Separators.Find(Input[I]) <> npos then
    begin
      SplitAt(Input, I, First, Second);
      Exit(True);
    end;
  Result := False;
end;

{ False if there is no delimiter or no value; Pair has what there is }
function SplitKeyValue(const Input: TStringView; Delimiter: AnsiChar; out Pair: TStringViewPair): Boolean;
var I: SizeInt;
begin
  { so that an empty pair is really empty, whatever Result is }
  Pair.First := SV('');
  Pair.Second := SV('');
  I := Input.Find(Delimiter);
  if I = npos then Exit(False);
  Pair.First := Input.Substr(0, I);
  { several delimiters, as in a::1, count as one }
  while (I < Input.Len) and (Input[I] = Delimiter) do Inc(I);
  Result := I < Input.Len;
  if Result then Pair.Second := Input.Substr(I);
end;

function SplitStringIntoKeyValuePairs(const Input: TStringView; KeyValueDelimiter, PairDelimiter: AnsiChar;
  out Pairs: TStringPairs): Boolean;
begin
  Result := SplitStringIntoKeyValuePairsUsingSubstr(Input, KeyValueDelimiter, SV(@PairDelimiter, 1), Pairs);
end;

function SplitStringIntoKeyValueViewPairs(const Input: TStringView; KeyValueDelimiter, PairDelimiter: AnsiChar;
  out Pairs: TStringViewPairs): Boolean;
begin
  Result := SplitStringIntoKeyValueViewPairsUsingSubstr(Input, KeyValueDelimiter, SV(@PairDelimiter, 1), Pairs);
end;

function SplitStringIntoKeyValuePairsUsingSubstr(const Input: TStringView; KeyValueDelimiter: AnsiChar;
  const PairDelimiter: TStringView; out Pairs: TStringPairs): Boolean;
var Views: TStringViewPairs; I: SizeInt;
begin
  Result := SplitStringIntoKeyValueViewPairsUsingSubstr(Input, KeyValueDelimiter, PairDelimiter, Views);
  { the looks become strings of their own }
  SetLength(Pairs, Length(Views));
  for I := 0 to High(Views) do
  begin
    Pairs[I].First := Views[I].First.ToString;
    Pairs[I].Second := Views[I].Second.ToString;
  end;
end;

function SplitStringIntoKeyValueViewPairsUsingSubstr(const Input: TStringView; KeyValueDelimiter: AnsiChar;
  const PairDelimiter: TStringView; out Pairs: TStringViewPairs): Boolean;
var Pieces: TStringViewArray; I: SizeInt;
begin
  { a pair that is all blanks, or empty, is left out }
  Pieces := SplitStringPieceUsingSubstr(Input, PairDelimiter, TRIM_WHITESPACE, SPLIT_WANT_NONEMPTY);
  SetLength(Pairs, Length(Pieces));
  Result := True;
  { goes on after a bad one, and only remembers it }
  for I := 0 to High(Pieces) do
    if not SplitKeyValue(Pieces[I], KeyValueDelimiter, Pairs[I]) then Result := False;
end;

end.
