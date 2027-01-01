{ icu.uloc - names of languages, as in zh-Hant-TW, and where to look for what is said in them. After locid.cpp,
  uloc_tag.cpp, uloc_keytype.cpp, loclikelysubtags.cpp, localebuilder.cpp and uresbund.cpp of ICU 78.3. Copyright (c)
  1997 and later Unicode, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see
  THIRD-PARTY.md.
  What is different here:
  - A name is kept in its parts, and as the language tags of BCP 47 write them. ICU's own names, with lines and @ in
    them, are made only to find the files of data.
  - Everything that this reads is checked: a tag that is not well-formed is refused.
  - There is no language of the system to fall back to: what no file has is taken from the root. }
unit icu.uloc;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses
  icu.uresbund;

type
  TTexts = array of RawByteString;

  { of the extension u: nu and latn in en-u-nu-latn }
  TKeyword = record
    Key, Value: RawByteString;
  end;

  { any other extension, or what is for private use }
  TExtension = record
    Singleton: AnsiChar;
    { without the singleton }
    Value: RawByteString;
  end;

  TLocale = record
    { '' if it is not known, which is und in a tag }
    Language, Script, Region: RawByteString;
    { in small letters }
    Variants: TTexts;
    Attributes: TTexts;
    { in alphabetical order }
    Keywords: array of TKeyword;
    Extensions: array of TExtension;
    procedure Clear;
    { of the extension u. '' if there is none, or if it says nothing more than its key }
    function Keyword(const Key: RawByteString; out Value: RawByteString): Boolean;
    procedure SetKeyword(const Key, Value: RawByteString);
    procedure RemoveKeyword(const Key: RawByteString);
    { without all extensions }
    function BaseName: RawByteString;
    { the whole tag }
    function Tag: RawByteString;
    { as files are named: zh_Hant_TW }
    function DataName: RawByteString;
    function HasExtensions: Boolean;
  end;

{ False if Tag is not a unicode_locale_id of UTS 35. The letters of the parts become large or small as is usual }
function ParseLocale(const Tag: RawByteString; out L: TLocale): Boolean;
{ replaces what is outdated and puts everything in order }
procedure CanonicalizeLocale(var L: TLocale);
{ fills in what is most likely, so that en becomes en-Latn-US }
procedure AddLikelySubtags(var L: TLocale);
{ takes away what is most likely anyway }
procedure MinimizeSubtags(var L: TLocale);
{ the canonical name of a value of a keyword }
function CanonicalType(const Key, Value: RawByteString): RawByteString;

{ whether these are well-formed parts of a tag }
function IsLanguageSubtag(const S: RawByteString): Boolean;
function IsScriptSubtag(const S: RawByteString): Boolean;
function IsRegionSubtag(const S: RawByteString): Boolean;
function IsVariantSubtag(const S: RawByteString): Boolean;
{ one or more groups of 3 to 8 letters or digits }
function IsTypeSequence(const S: RawByteString): Boolean;

function LowerAscii(const S: RawByteString): RawByteString;
function UpperAscii(const S: RawByteString): RawByteString;
{ S in pieces, as they were between these characters }
function SplitText(const S: RawByteString; Separator: AnsiChar): TTexts;

type
  TBundles = array of PResourceBundle;
  TResources = array of TResource;

{ where to look for something in a language: first in its own bundle, then in what it is a part of, and at last in the
  root. Name is a DataName }
function BundlesFor(const Folder, Name: RawByteString): TBundles;
{ the first that there is in these bundles, following what points elsewhere. Path is as in calendar/gregorian/eras }
function FindResource(const Folder, Name, Path: RawByteString): TResource;
{ the same, as a text }
function FindText(const Folder, Name, Path: RawByteString): UnicodeString;
{ all tables of this path, those of the language itself first: later ones say only what those before do not }
function FindTables(const Folder, Name, Path: RawByteString): TResources;

type
  { what a service needs to know about a language }
  TLocaleData = (kAny, kCalendar, kNumbers, kLists, kOrder, kPlurals);

{ whether there are data for the language with this tag, which has no extensions }
function IsAvailableLocale(const Tag: RawByteString; Kind: TLocaleData): Boolean;
{ the longest beginning of a tag for which there are data, or '' }
function BestAvailableLocale(const Tag: RawByteString; Kind: TLocaleData): RawByteString;
{ the region of a language, or the most likely one }
function RegionOf(const L: TLocale): RawByteString;

implementation

uses
  icu.uscript;

{ --- pieces of text --- }

function LowerAscii(const S: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['A'..'Z'] then
      Result[I] := AnsiChar(Ord(Result[I]) + 32);
end;

function UpperAscii(const S: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['a'..'z'] then
      Result[I] := AnsiChar(Ord(Result[I]) - 32);
end;

function SplitText(const S: RawByteString; Separator: AnsiChar): TTexts;
var
  I, Start, N: SizeInt;
begin
  N := 1;
  for I := 1 to Length(S) do
    if S[I] = Separator then
      Inc(N);
  Result := nil;
  SetLength(Result, N);
  N := 0;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = Separator) then
    begin
      Result[N] := System.Copy(S, Start, I - Start);
      Inc(N);
      Start := I + 1;
    end;
end;

procedure Append(var List: TTexts; const S: RawByteString);
begin
  SetLength(List, Length(List) + 1);
  List[High(List)] := S;
end;

function Contains(const List: TTexts; const S: RawByteString): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(List) do
    if List[I] = S then
      Exit(True);
  Result := False;
end;

{ these lists are short, so each new one is moved to its place }
procedure Sort(var List: TTexts);
var
  I, J: SizeInt;
  S: RawByteString;
begin
  for I := 1 to High(List) do
  begin
    S := List[I];
    J := I;
    while (J > 0) and (List[J - 1] > S) do
    begin
      List[J] := List[J - 1];
      Dec(J);
    end;
    List[J] := S;
  end;
end;

function IsAlpha(const S: RawByteString; Min, Max: SizeInt): Boolean;
var
  I: SizeInt;
begin
  Result := (Length(S) >= Min) and (Length(S) <= Max);
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z']) then
      Exit(False);
end;

function IsAlphaNumeric(const S: RawByteString; Min, Max: SizeInt): Boolean;
var
  I: SizeInt;
begin
  Result := (Length(S) >= Min) and (Length(S) <= Max);
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9']) then
      Exit(False);
end;

function IsLanguageSubtag(const S: RawByteString): Boolean;
begin
  { four letters would be a script }
  Result := IsAlpha(S, 2, 3) or IsAlpha(S, 5, 8);
end;

function IsScriptSubtag(const S: RawByteString): Boolean;
begin
  Result := IsAlpha(S, 4, 4);
end;

function IsRegionSubtag(const S: RawByteString): Boolean;
begin
  Result := IsAlpha(S, 2, 2) or
    (Length(S) = 3) and (S[1] in ['0'..'9']) and (S[2] in ['0'..'9']) and (S[3] in ['0'..'9']);
end;

function IsVariantSubtag(const S: RawByteString): Boolean;
begin
  Result := IsAlphaNumeric(S, 5, 8) or IsAlphaNumeric(S, 4, 4) and (S[1] in ['0'..'9']);
end;

function IsTypeSequence(const S: RawByteString): Boolean;
var
  Part: RawByteString;
begin
  for Part in SplitText(S, '-') do
    if not IsAlphaNumeric(Part, 3, 8) then
      Exit(False);
  Result := True;
end;

{ the first letter large and the others small, as in Latn }
function TitleAscii(const S: RawByteString): RawByteString;
begin
  Result := LowerAscii(S);
  if Result <> '' then
    Result[1] := UpCase(Result[1]);
end;

{ --- TLocale --- }

procedure TLocale.Clear;
begin
  Language := '';
  Script := '';
  Region := '';
  Variants := nil;
  Attributes := nil;
  Keywords := nil;
  Extensions := nil;
end;

function TLocale.Keyword(const Key: RawByteString; out Value: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Value := '';
  for I := 0 to High(Keywords) do
    if Keywords[I].Key = Key then
    begin
      Value := Keywords[I].Value;
      Exit(True);
    end;
  Result := False;
end;

procedure TLocale.SetKeyword(const Key, Value: RawByteString);
var
  I, J: SizeInt;
begin
  I := 0;
  while (I < Length(Keywords)) and (Keywords[I].Key < Key) do
    Inc(I);
  if (I = Length(Keywords)) or (Keywords[I].Key <> Key) then
  begin
    { room for it, where it belongs }
    SetLength(Keywords, Length(Keywords) + 1);
    for J := High(Keywords) downto I + 1 do
      Keywords[J] := Keywords[J - 1];
    Keywords[I].Key := Key;
  end;
  Keywords[I].Value := Value;
end;

procedure TLocale.RemoveKeyword(const Key: RawByteString);
var
  I, J: SizeInt;
begin
  for I := 0 to High(Keywords) do
    if Keywords[I].Key = Key then
    begin
      for J := I to High(Keywords) - 1 do
        Keywords[J] := Keywords[J + 1];
      SetLength(Keywords, Length(Keywords) - 1);
      Exit;
    end;
end;

function TLocale.BaseName: RawByteString;
var
  I: SizeInt;
begin
  Result := Language;
  if Result = '' then
    Result := 'und';
  if Script <> '' then
    Result := Result + '-' + Script;
  if Region <> '' then
    Result := Result + '-' + Region;
  for I := 0 to High(Variants) do
    Result := Result + '-' + Variants[I];
end;

function TLocale.HasExtensions: Boolean;
begin
  Result := (Attributes <> nil) or (Keywords <> nil) or (Extensions <> nil);
end;

function TLocale.Tag: RawByteString;
var
  I: SizeInt;
  IsWritten: Boolean;

  { the extension u }
  procedure WriteKeywords;
  var
    K: SizeInt;
  begin
    IsWritten := True;
    if (Attributes = nil) and (Keywords = nil) then
      Exit;
    Result := Result + '-u';
    for K := 0 to High(Attributes) do
      Result := Result + '-' + Attributes[K];
    for K := 0 to High(Keywords) do
    begin
      Result := Result + '-' + Keywords[K].Key;
      if Keywords[K].Value <> '' then
        Result := Result + '-' + Keywords[K].Value;
    end;
  end;

begin
  Result := BaseName;
  IsWritten := False;
  for I := 0 to High(Extensions) do
  begin
    { u has its place in the alphabet, and x is always the last }
    if not IsWritten and ((Extensions[I].Singleton > 'u') or (Extensions[I].Singleton = 'x')) then
      WriteKeywords;
    Result := Result + '-' + Extensions[I].Singleton + '-' + Extensions[I].Value;
  end;
  if not IsWritten then
    WriteKeywords;
end;

function TLocale.DataName: RawByteString;
var
  I: SizeInt;
begin
  Result := Language;
  if Result = '' then
    Exit('root');
  if Script <> '' then
    Result := Result + '_' + Script;
  if Region <> '' then
    Result := Result + '_' + Region;
  for I := 0 to High(Variants) do
    Result := Result + '_' + UpperAscii(Variants[I]);
end;

{ --- reading a tag --- }

{ the parts of unicode_language_id, from At on, which is then behind them }
function ParseLanguageId(const Parts: TTexts; var At: SizeInt; var L: TLocale): Boolean;
var
  Variant_: RawByteString;
begin
  if (At > High(Parts)) or not IsLanguageSubtag(Parts[At]) then
    Exit(False);
  L.Language := LowerAscii(Parts[At]);
  if L.Language = 'und' then
    L.Language := '';
  Inc(At);
  if (At <= High(Parts)) and IsScriptSubtag(Parts[At]) then
  begin
    L.Script := TitleAscii(Parts[At]);
    Inc(At);
  end;
  if (At <= High(Parts)) and IsRegionSubtag(Parts[At]) then
  begin
    L.Region := UpperAscii(Parts[At]);
    Inc(At);
  end;
  while (At <= High(Parts)) and IsVariantSubtag(Parts[At]) do
  begin
    Variant_ := LowerAscii(Parts[At]);
    { none may be there twice }
    if Contains(L.Variants, Variant_) then
      Exit(False);
    Append(L.Variants, Variant_);
    Inc(At);
  end;
  Result := True;
end;

{ whether this is the key of a field in the extension t: a letter and a digit }
function IsTransformKey(const S: RawByteString): Boolean;
begin
  Result := (Length(S) = 2) and (S[1] in ['a'..'z', 'A'..'Z']) and (S[2] in ['0'..'9']);
end;

{ the extension t says from what language a text was made. What it says must be well-formed too }
function CheckTransform(const Parts: TTexts; First, Last: SizeInt): Boolean;
var
  At, Values: SizeInt;
  Inner: TLocale;
begin
  At := First;
  Inner.Clear;
  if not IsTransformKey(Parts[At]) then
    if not ParseLanguageId(Parts, At, Inner) then
      Exit(False);
  if At > Last + 1 then
    Exit(False);
  while At <= Last do
  begin
    if not IsTransformKey(Parts[At]) then
      Exit(False);
    Inc(At);
    Values := 0;
    while (At <= Last) and IsAlphaNumeric(Parts[At], 3, 8) do
    begin
      Inc(At);
      Inc(Values);
    end;
    if Values = 0 then
      Exit(False);
  end;
  Result := True;
end;

function ParseLocale(const Tag: RawByteString; out L: TLocale): Boolean;
var
  Parts: TTexts;
  At, Start, I: SizeInt;
  Singleton: AnsiChar;
  Seen: set of AnsiChar;
  Key, Value, Old: RawByteString;

  procedure Join(First, Last: SizeInt);
  var
    K: SizeInt;
  begin
    Value := '';
    for K := First to Last do
    begin
      if K > First then
        Value := Value + '-';
      Value := Value + LowerAscii(Parts[K]);
    end;
  end;

begin
  L.Clear;
  Result := False;
  Parts := SplitText(Tag, '-');
  At := 0;
  if not ParseLanguageId(Parts, At, L) then
    Exit;
  Seen := [];
  while At <= High(Parts) do
  begin
    if not IsAlphaNumeric(Parts[At], 1, 1) then
      Exit;
    Singleton := LowerAscii(Parts[At])[1];
    if Singleton in Seen then
      Exit;
    Include(Seen, Singleton);
    Inc(At);
    Start := At;
    if Singleton = 'x' then
    begin
      { all that comes is for private use }
      while (At <= High(Parts)) and IsAlphaNumeric(Parts[At], 1, 8) do
        Inc(At);
      if (At = Start) or (At <= High(Parts)) then
        Exit;
    end
    else
    begin
      while (At <= High(Parts)) and IsAlphaNumeric(Parts[At], 2, 8) do
        Inc(At);
      if At = Start then
        Exit;
    end;
    if Singleton = 'u' then
    begin
      I := Start;
      while (I < At) and (Length(Parts[I]) > 2) do
      begin
        Value := LowerAscii(Parts[I]);
        if not Contains(L.Attributes, Value) then
          Append(L.Attributes, Value);
        Inc(I);
      end;
      while I < At do
      begin
        { a key, and then its value, if there is any }
        Key := LowerAscii(Parts[I]);
        if not (Key[2] in ['a'..'z']) then
          Exit;
        Inc(I);
        Start := I;
        while (I < At) and (Length(Parts[I]) > 2) do
          Inc(I);
        Join(Start, I - 1);
        { the first of two is the one that counts }
        if not L.Keyword(Key, Old) then
          L.SetKeyword(Key, Value);
      end;
      Continue;
    end;
    if (Singleton = 't') and not CheckTransform(Parts, Start, At - 1) then
      Exit;
    Join(Start, At - 1);
    SetLength(L.Extensions, Length(L.Extensions) + 1);
    { in alphabetical order, but private use at the end }
    I := High(L.Extensions);
    while (I > 0) and (Singleton <> 'x') and ((L.Extensions[I - 1].Singleton > Singleton) or
      (L.Extensions[I - 1].Singleton = 'x')) do
    begin
      L.Extensions[I] := L.Extensions[I - 1];
      Dec(I);
    end;
    L.Extensions[I].Singleton := Singleton;
    L.Extensions[I].Value := Value;
  end;
  Result := True;
end;

{ --- likely subtags --- }

type
  { a language, a script and a region }
  TTriple = record
    Language, Script, Region: RawByteString;
  end;

  { reads a tree of bytes, after bytestrie.cpp. It can be copied to come back to the same place }
  TTrie = record
    Pos: PByte;
    { how many bytes of a row without branches are still to come, less 1, or -1 }
    Remaining: LongInt;
    function ReadValue(Lead: LongInt): LongInt;
    procedure SkipValue; overload;
    procedure SkipValue(Lead: LongInt); overload;
    function JumpByDelta: PByte;
    procedure SkipDelta;
    function BranchNext(Length: LongInt; Byte_: Byte): Boolean;
    { goes on with one byte. False if there is no such way }
    function Next(Byte_: Byte): Boolean;
    { whether something is written here, and what }
    function Value(out V: LongInt): Boolean;
  end;

var
  { where the tree of likely subtags starts, and what its numbers mean }
  LikelyTrie: PByte;
  LikelyNumbers: TResource;
  LikelyM49, LikelyLanguages, LikelyRegions: TResource;
  Macroregions: TTexts;

{ the number that begins with this byte }
function TTrie.ReadValue(Lead: LongInt): LongInt;
begin
  { the shorter ones begin with a smaller byte }
  if Lead < $51 then
    Result := Lead - $10
  else if Lead < $6C then
  begin
    Result := ((Lead - $51) shl 8) or Pos[0];
    Inc(Pos, 1);
  end
  else if Lead < $7E then
  begin
    Result := ((Lead - $6C) shl 16) or (Pos[0] shl 8) or Pos[1];
    Inc(Pos, 2);
  end
  else if Lead = $7E then
  begin
    Result := (Pos[0] shl 16) or (Pos[1] shl 8) or Pos[2];
    Inc(Pos, 3);
  end
  else
  begin
    Result := LongInt((LongWord(Pos[0]) shl 24) or (LongWord(Pos[1]) shl 16) or (LongWord(Pos[2]) shl 8) or Pos[3]);
    Inc(Pos, 4);
  end;
end;

procedure TTrie.SkipValue(Lead: LongInt);
begin
  if Lead >= $51 * 2 then
    if Lead < $6C * 2 then
      Inc(Pos)
    else if Lead < $7E * 2 then
      Inc(Pos, 2)
    else
      Inc(Pos, 3 + ((Lead shr 1) and 1));
end;

procedure TTrie.SkipValue;
var
  Lead: LongInt;
begin
  Lead := Pos^;
  Inc(Pos);
  SkipValue(Lead);
end;

{ how far it is to another place in the tree }
function TTrie.JumpByDelta: PByte;
var
  Delta: LongInt;
begin
  Delta := Pos^;
  Inc(Pos);
  if Delta < $C0 then
    { nothing more }
  else if Delta < $F0 then
  begin
    Delta := ((Delta - $C0) shl 8) or Pos[0];
    Inc(Pos);
  end
  else if Delta < $FE then
  begin
    Delta := ((Delta - $F0) shl 16) or (Pos[0] shl 8) or Pos[1];
    Inc(Pos, 2);
  end
  else if Delta = $FE then
  begin
    Delta := (Pos[0] shl 16) or (Pos[1] shl 8) or Pos[2];
    Inc(Pos, 3);
  end
  else
  begin
    Delta := (Pos[0] shl 24) or (Pos[1] shl 16) or (Pos[2] shl 8) or Pos[3];
    Inc(Pos, 4);
  end;
  Result := Pos + Delta;
end;

procedure TTrie.SkipDelta;
var
  Delta: LongInt;
begin
  Delta := Pos^;
  Inc(Pos);
  if Delta >= $C0 then
    if Delta < $F0 then
      Inc(Pos)
    else if Delta < $FE then
      Inc(Pos, 2)
    else
      Inc(Pos, 3 + (Delta and 1));
end;

{ one of several ways: first by halves, and the last few one after the other }
function TTrie.BranchNext(Length: LongInt; Byte_: Byte): Boolean;
var
  Node, Delta: LongInt;
begin
  if Length = 0 then
  begin
    Length := Pos^;
    Inc(Pos);
  end;
  Inc(Length);
  while Length > 5 do
  begin
    Node := Pos^;
    Inc(Pos);
    if Byte_ < Node then
    begin
      Length := Length shr 1;
      Pos := JumpByDelta;
    end
    else
    begin
      Length := Length - (Length shr 1);
      SkipDelta;
    end;
  end;
  repeat
    Node := Pos^;
    Inc(Pos);
    if Byte_ = Node then
    begin
      Node := Pos^;
      { a value that is not the last thing is how far the way goes on from here }
      if Node and 1 = 0 then
      begin
        Inc(Pos);
        Delta := ReadValue(Node shr 1);
        Inc(Pos, Delta);
      end;
      Remaining := -1;
      Exit(True);
    end;
    Dec(Length);
    SkipValue;
  until Length <= 1;
  Node := Pos^;
  Inc(Pos);
  Remaining := -1;
  Result := Byte_ = Node;
end;

function TTrie.Next(Byte_: Byte): Boolean;
var
  Node: LongInt;
begin
  if Pos = nil then
    Exit(False);
  if Remaining >= 0 then
  begin
    Result := Byte_ = Pos^;
    Inc(Pos);
    Dec(Remaining);
    if not Result then
      Pos := nil;
    Exit;
  end;
  Result := False;
  while True do
  begin
    Node := Pos^;
    Inc(Pos);
    if Node < $10 then
    begin
      Result := BranchNext(Node, Byte_);
      Break;
    end
    else if Node < $20 then
    begin
      { a row of bytes }
      Remaining := Node - $10;
      Result := Byte_ = Pos^;
      Inc(Pos);
      Dec(Remaining);
      Break;
    end
    { a value, behind which nothing comes }
    else if Node and 1 <> 0 then
      Break
    else
      SkipValue(Node);
  end;
  if not Result then
    Pos := nil;
end;

function TTrie.Value(out V: LongInt): Boolean;
var
  At: TTrie;
  Node: LongInt;
begin
  V := 0;
  if (Pos = nil) or (Remaining >= 0) or (Pos^ < $20) then
    Exit(False);
  { without going on }
  At := Self;
  Node := At.Pos^;
  Inc(At.Pos);
  V := At.ReadValue(Node shr 1);
  Result := True;
end;

procedure LoadLikely;
var
  Likely, Item: TResource;
  Size, I, First, Last: LongInt;
  Text: RawByteString;
begin
  if LikelyTrie <> nil then
    Exit;
  Likely := RootOf(OpenBundle('', 'langInfo')).Get('likely');
  LikelyTrie := Likely.Get('trie').Bytes(Size);
  LikelyNumbers := Likely.Get('lsrnum');
  LikelyM49 := Likely.Get('m49');
  LikelyLanguages := Likely.Get('languageAliases');
  LikelyRegions := Likely.Get('regionAliases');
  { regions that hold others, some of them written as a row: 001~3 }
  Item := RootOf(OpenBundle('', 'supplementalData')).Get('idValidity').Get('region').Get('macroregion');
  for I := 0 to Item.Count - 1 do
  begin
    Text := Item.Item(I).Ascii;
    First := System.Pos('~', Text);
    if First = 0 then
      Append(Macroregions, Text)
    else
      for Last := Ord(Text[First - 1]) to Ord(Text[First + 1]) do
        Append(Macroregions, System.Copy(Text, 1, First - 2) + AnsiChar(Last));
  end;
end;

{ LSR: a language, a script and a region in one number }
function TripleAt(Index: LongInt): TTriple;
var
  Encoded: LongWord;
  N, Region: LongInt;
begin
  Encoded := LongWord(LikelyNumbers.IntAt(Index));
  Result.Language := '';
  Result.Script := '';
  Result.Region := '';
  { 0 says nothing, and 1 only that the script does not matter }
  if Encoded <= 1 then
    Exit;
  { letters are digits of a number with 27 as its base. Those of the language come first }
  N := (Encoded and $FFFFFF) mod (27 * 27 * 27);
  Result.Language := AnsiChar(Ord('a') - 1 + N mod 27) + RawByteString(AnsiChar(Ord('a') - 1 + N div 27 mod 27));
  if N div (27 * 27) > 0 then
    Result.Language := Result.Language + AnsiChar(Ord('a') - 1 + N div (27 * 27));
  Result.Script := uscript_getShortName(UScriptCode(Encoded shr 24));
  Region := (Encoded and $FFFFFF) div (27 * 27 * 27) mod (27 * 27);
  { small numbers are for regions that have no letters, such as 419 }
  if Region < 27 then
    Result.Region := LikelyM49.Item(Region).Ascii
  else
    Result.Region := AnsiChar(Ord('A') - 1 + Region mod 27) + RawByteString(AnsiChar(Ord('A') - 1 + Region div 27));
end;

{ LikelySubtags::trieNext: goes on with a whole subtag. -1 if there is no such way, 0 if more has to come, or a number
  for TripleAt. 1 means that the script does not matter }
function TrieNext(var T: TTrie; const S: RawByteString): LongInt;
var
  I: SizeInt;
  Bits: Byte;
begin
  Result := -1;
  if S = '' then
  begin
    { a star stands for any other }
    if not T.Next(Ord('*')) then
      Exit;
  end
  else
    for I := 1 to Length(S) do
    begin
      { the last letter has its highest bit set }
      Bits := 0;
      if I = Length(S) then
        Bits := $80;
      if not T.Next(Ord(S[I]) or Bits) then
        Exit;
    end;
  if not T.Value(Result) then
    Result := 0;
end;

{ from a list of pairs }
function Replacement(const Pairs: TResource; const S: RawByteString): RawByteString;
var
  I: LongInt;
begin
  for I := 0 to Pairs.Count div 2 - 1 do
    if Pairs.Item(2 * I).Ascii = S then
      Exit(Pairs.Item(2 * I + 1).Ascii);
  Result := S;
end;

{ LikelySubtags::maximize. False if nothing is known about it }
function Maximize(const Given: TTriple; out Full: TTriple): Boolean;
var
  T, State, AfterStar: TTrie;
  { whether State is a place that was reached }
  HasState: Boolean;
  Value: LongInt;
  KeepsLanguage, KeepsScript, KeepsRegion, MatchesLanguage, MatchesScript, MatchesRegion: Boolean;
  Matched: TTriple;

  { from the start of the tree }
  procedure Restart;
  begin
    T.Pos := LikelyTrie;
    T.Remaining := -1;
  end;

begin
  LoadLikely;
  Full := Given;
  if Full.Script = 'Zzzz' then
    Full.Script := '';
  if Full.Region = 'ZZ' then
    Full.Region := '';
  if (Full.Language <> '') and (Full.Script <> '') and (Full.Region <> '') then
    Exit(True);
  MatchesScript := False;
  MatchesRegion := False;
  Restart;
  Value := TrieNext(T, Full.Language);
  MatchesLanguage := Value >= 0;
  HasState := Value >= 0;
  if HasState then
  begin
    KeepsLanguage := Full.Language <> '';
    State := T;
    MatchesScript := Full.Script <> '';
  end
  else
  begin
    KeepsLanguage := True;
    Restart;
    TrieNext(T, '');
  end;
  if Value > 0 then
  begin
    { decided, or the script does not matter }
    if Value = 1 then
      Value := 0;
    KeepsScript := Full.Script <> '';
  end
  else
  begin
    Value := TrieNext(T, Full.Script);
    if Value >= 0 then
    begin
      KeepsScript := Full.Script <> '';
      State := T;
      HasState := True;
    end
    else
    begin
      KeepsScript := True;
      if not HasState then
      begin
        Restart;
        TrieNext(T, '');
        TrieNext(T, '');
      end
      else
      begin
        T := State;
        Value := TrieNext(T, '');
        State := T;
      end;
    end;
  end;
  if Value > 0 then
    KeepsRegion := Full.Region <> ''
  else
  begin
    KeepsRegion := False;
    Value := TrieNext(T, Full.Region);
    if Value >= 0 then
    begin
      if (Full.Region <> '') and not Contains(Macroregions, Full.Region) then
      begin
        KeepsRegion := True;
        MatchesRegion := True;
      end;
    end
    else
    begin
      KeepsRegion := True;
      if not HasState then
      begin
        { what stands for nothing known at all: und }
        Restart;
        TrieNext(T, '');
        TrieNext(T, '');
        Value := TrieNext(T, '');
      end
      else
      begin
        T := State;
        Value := TrieNext(T, '');
        if Value < 0 then
        begin
          KeepsLanguage := Full.Language <> '';
          KeepsScript := Full.Script <> '';
          KeepsRegion := Full.Region <> '';
          Restart;
          TrieNext(T, '');
          TrieNext(T, '');
          AfterStar := T;
          Value := TrieNext(T, Full.Region);
          if Value < 0 then
          begin
            T := AfterStar;
            Value := TrieNext(T, '');
          end;
        end;
      end;
    end;
  end;
  if not (MatchesLanguage or MatchesScript or MatchesRegion and (Full.Language = '')) then
    Exit(False);
  Matched := TripleAt(Value);
  if not KeepsLanguage then
    Full.Language := Matched.Language;
  if not KeepsScript then
    Full.Script := Matched.Script;
  if not KeepsRegion then
    Full.Region := Matched.Region;
  Result := True;
end;

{ also with old names of languages and regions }
function MaximizeLocale(const L: TLocale; out Full: TTriple): Boolean;
var
  Given: TTriple;
begin
  LoadLikely;
  Given.Language := Replacement(LikelyLanguages, L.Language);
  Given.Script := L.Script;
  Given.Region := Replacement(LikelyRegions, L.Region);
  Result := Maximize(Given, Full);
end;

procedure AddLikelySubtags(var L: TLocale);
var
  Full: TTriple;
begin
  if not MaximizeLocale(L, Full) then
    Exit;
  L.Language := Full.Language;
  L.Script := Full.Script;
  L.Region := Full.Region;
end;

procedure MinimizeSubtags(var L: TLocale);
var
  Full: TTriple;

  { whether this much is enough to come to the same }
  function IsEnough(const Script, Region: RawByteString): Boolean;
  var
    Given, Test: TTriple;
  begin
    Given.Language := Full.Language;
    Given.Script := Script;
    Given.Region := Region;
    Result := Maximize(Given, Test) and (Test.Language = Full.Language) and (Test.Script = Full.Script) and
      (Test.Region = Full.Region);
    if not Result then
      Exit;
    L.Language := Full.Language;
    L.Script := Script;
    L.Region := Region;
  end;

begin
  if not MaximizeLocale(L, Full) then
    Exit;
  if IsEnough('', '') or IsEnough('', Full.Region) or IsEnough(Full.Script, '') then
    Exit;
  L.Language := Full.Language;
  L.Script := Full.Script;
  L.Region := Full.Region;
end;

function RegionOf(const L: TLocale): RawByteString;
var
  Full: TLocale;
begin
  Result := L.Region;
  if Result <> '' then
    Exit;
  Full := L;
  AddLikelySubtags(Full);
  Result := Full.Region;
end;

{ --- the canonical form --- }

{ an entry of the list of aliases, or '' }
function AliasOf(const List, Name: RawByteString): RawByteString;
begin
  Result := RootOf(OpenBundle('', 'metadata')).Get('alias').Get(List).Get(Name).Get('replacement').Ascii;
end;

procedure RemoveAt(var List: TTexts; Index: SizeInt);
var
  I: SizeInt;
begin
  for I := Index to High(List) - 1 do
    List[I] := List[I + 1];
  SetLength(List, Length(List) - 1);
end;

{ AliasReplacer::replaceLanguage: a language, alone or together with its region or one of its variants }
function ReplaceLanguage(var L: TLocale; ChecksLanguage, ChecksRegion, ChecksVariants: Boolean): Boolean;
var
  Index, I, Last: SizeInt;
  Key, Found, Variant_: RawByteString;
  Parts: TTexts;
  New_: TLocale;
begin
  Result := False;
  if ChecksRegion and (L.Region = '') or ChecksVariants and (L.Variants = nil) then
    Exit;
  Last := 0;
  if ChecksVariants then
    Last := High(L.Variants);
  for Index := 0 to Last do
  begin
    Key := 'und';
    if ChecksLanguage and (L.Language <> '') then
      Key := L.Language;
    if ChecksRegion then
      Key := Key + '_' + L.Region;
    Variant_ := '';
    if ChecksVariants then
    begin
      Variant_ := L.Variants[Index];
      Key := Key + '_' + Variant_;
    end;
    Found := AliasOf('language', Key);
    if Found = '' then
      Continue;
    { a language, and maybe a script, a region or a variant behind it }
    New_ := L;
    Parts := SplitText(Found, '_');
    if Parts[0] <> 'und' then
      New_.Language := Parts[0];
    if ChecksRegion then
      New_.Region := '';
    if ChecksVariants then
      RemoveAt(New_.Variants, Index);
    for I := 1 to High(Parts) do
      if IsScriptSubtag(Parts[I]) then
      begin
        { what is written in the tag is stronger }
        if New_.Script = '' then
          New_.Script := Parts[I];
      end
      else if IsRegionSubtag(Parts[I]) then
      begin
        if New_.Region = '' then
          New_.Region := Parts[I];
      end
      else if not Contains(New_.Variants, LowerAscii(Parts[I])) then
        Append(New_.Variants, LowerAscii(Parts[I]));
    if New_.BaseName = L.BaseName then
      Continue;
    L := New_;
    Exit(True);
  end;
end;

{ a country that became several gives the one in which this language is most likely }
function ReplaceRegion(var L: TLocale): Boolean;
var
  Found: RawByteString;
  Choices: TTexts;
  Likely: TLocale;
begin
  Result := False;
  if L.Region = '' then
    Exit;
  Found := AliasOf('territory', L.Region);
  if Found = '' then
    Exit;
  Choices := SplitText(Found, ' ');
  Found := Choices[0];
  if Length(Choices) > 1 then
  begin
    Likely.Clear;
    Likely.Language := L.Language;
    Likely.Script := L.Script;
    AddLikelySubtags(Likely);
    if Contains(Choices, Likely.Region) then
      Found := Likely.Region;
  end;
  Result := Found <> L.Region;
  L.Region := Found;
end;

function ReplaceScript(var L: TLocale): Boolean;
var
  Found: RawByteString;
begin
  Result := False;
  if L.Script = '' then
    Exit;
  Found := AliasOf('script', L.Script);
  if Found = '' then
    Exit;
  L.Script := Found;
  Result := True;
end;

function ReplaceVariant(var L: TLocale): Boolean;
var
  I, J: SizeInt;
  Found, Old: RawByteString;
begin
  for I := 0 to High(L.Variants) do
  begin
    Old := L.Variants[I];
    Found := AliasOf('variant', Old);
    if (Found = '') or (Found = Old) then
      Continue;
    { they may share their memory with another list }
    SetLength(L.Variants, Length(L.Variants));
    L.Variants[I] := Found;
    { the old name was always used together with this one }
    if Old = 'heploc' then
      for J := High(L.Variants) downto 0 do
        if L.Variants[J] = 'hepburn' then
          RemoveAt(L.Variants, J);
    Exit(True);
  end;
  Result := False;
end;

{ all but the extensions }
procedure CanonicalizeLanguageId(var L: TLocale);
var
  I: SizeInt;
begin
  SetLength(L.Variants, Length(L.Variants));
  Sort(L.Variants);
  { one replacement may be what another one waits for }
  while ReplaceLanguage(L, True, True, True) or ReplaceLanguage(L, True, True, False) or
    ReplaceLanguage(L, True, False, True) or ReplaceLanguage(L, True, False, False) or
    ReplaceLanguage(L, False, False, True) or ReplaceRegion(L) or ReplaceScript(L) or ReplaceVariant(L) do
    { again };
  Sort(L.Variants);
  for I := High(L.Variants) downto 1 do
    if L.Variants[I] = L.Variants[I - 1] then
      RemoveAt(L.Variants, I);
end;

{ the extension t in order: its language first, and then its fields by their keys }
function CanonicalTransform(const Value: RawByteString): RawByteString;
var
  Parts, Fields: TTexts;
  At: SizeInt;
  Inner: TLocale;
  Field: RawByteString;
begin
  Parts := SplitText(Value, '-');
  At := 0;
  Result := '';
  if not IsTransformKey(Parts[0]) then
  begin
    Inner.Clear;
    ParseLanguageId(Parts, At, Inner);
    CanonicalizeLanguageId(Inner);
    Result := LowerAscii(Inner.BaseName);
  end;
  Fields := nil;
  while At <= High(Parts) do
  begin
    if IsTransformKey(Parts[At]) then
      Append(Fields, Parts[At])
    else
      Fields[High(Fields)] := Fields[High(Fields)] + '-' + Parts[At];
    Inc(At);
  end;
  Sort(Fields);
  for Field in Fields do
  begin
    if Result <> '' then
      Result := Result + '-';
    { two characters of the key, and then what it is }
    Result := Result + System.Copy(Field, 1, 3) + CanonicalType(System.Copy(Field, 1, 2), System.Copy(Field, 4, 255));
  end;
end;

{ a table with entries, following what points to another file }
function KeyTypes(const Table, Key: RawByteString): TResource;
var
  Parts: TTexts;
begin
  Result := RootOf(OpenBundle('', 'keyTypeData')).Get(Table).Get(Key);
  if Result.Kind <> TResourceKind.kAlias then
    Exit;
  { as in /ICUDATA/timezoneTypes/bcpTypeAlias/tz }
  Parts := SplitText(Result.Ascii, '/');
  Result := RootOf(OpenBundle('', Parts[2])).Get(Parts[3]).Get(Parts[4]);
end;

function CanonicalType(const Key, Value: RawByteString): RawByteString;
var
  Item, Table: TResource;
  I: LongInt;
  Legacy: RawByteString;
begin
  Result := LowerAscii(Value);
  if Result = '' then
    Exit;
  { subdivisions of countries have a list of their own }
  if (Key = 'rg') or (Key = 'sd') then
  begin
    Legacy := AliasOf('subdivision', Result);
    if Legacy <> '' then
    begin
      Result := LowerAscii(SplitText(Legacy, ' ')[0]);
      { a whole country }
      if Length(Result) = 2 then
        Result := Result + 'zzzz';
    end;
    Exit;
  end;
  Item := KeyTypes('bcpTypeAlias', Key).Get(Result);
  if Item.Exists then
    Result := Item.Ascii;
  { names of before BCP 47 may stand there too, such as yes for true }
  Item := RootOf(OpenBundle('', 'keyTypeData')).Get('keyMap');
  Legacy := '';
  for I := 0 to Item.Count - 1 do
    { nothing behind a name means that it is the same in both }
    if (Item.Item(I).Ascii = Key) or (Item.Item(I).Ascii = '') and (Item.Key(I) = Key) then
      Legacy := Item.Key(I);
  if Legacy = '' then
    Exit;
  if Key = 'tz' then
  begin
    { a name of the time zone database that fits into a tag, such as Eire. These names are written with a colon here }
    Table := KeyTypes('typeAlias', Legacy);
    for I := 0 to Table.Count - 1 do
      if LowerAscii(Table.Key(I)) = Result then
      begin
        Legacy := Table.Item(I).Ascii;
        while Pos('/', Legacy) > 0 do
          Legacy[Pos('/', Legacy)] := ':';
        Item := KeyTypes('typeMap', 'timezone').Get(Legacy);
        if Item.Exists then
          Result := Item.Ascii;
        Exit;
      end;
    Exit;
  end;
  Table := KeyTypes('typeMap', Legacy);
  Item := Table.Get(Result);
  if Item.Exists and (Item.Text <> '') then
    Result := Item.Ascii;
end;

procedure CanonicalizeLocale(var L: TLocale);
var
  I: SizeInt;
begin
  CanonicalizeLanguageId(L);
  { what was once a variant is a keyword now }
  for I := High(L.Variants) downto 0 do
    if L.Variants[I] = 'posix' then
    begin
      RemoveAt(L.Variants, I);
      L.SetKeyword('va', 'posix');
    end;
  SetLength(L.Attributes, Length(L.Attributes));
  Sort(L.Attributes);
  SetLength(L.Keywords, Length(L.Keywords));
  for I := 0 to High(L.Keywords) do
  begin
    L.Keywords[I].Value := CanonicalType(L.Keywords[I].Key, L.Keywords[I].Value);
    { true is what a key says without a value }
    if L.Keywords[I].Value = 'true' then
      L.Keywords[I].Value := '';
  end;
  SetLength(L.Extensions, Length(L.Extensions));
  for I := 0 to High(L.Extensions) do
    if L.Extensions[I].Singleton = 't' then
      L.Extensions[I].Value := CanonicalTransform(L.Extensions[I].Value);
end;

{ --- where to look --- }

const
  { what does not simply lose its last part to become more general: after parentLocales of CLDR 48. Behind each parent
    come those that it has }
  kParents: array[0..7] of RawByteString = (
    'root az_Arab az_Cyrl bal_Latn blt_Latn bm_Nkoo bs_Cyrl byn_Latn cu_Glag dje_Arab dyo_Arab en_Dsrt en_Shaw ' +
      'ff_Adlm ff_Arab ha_Arab iu_Latn kaa_Latn kk_Arab kok_Latn ks_Deva ku_Arab kxv_Deva kxv_Orya kxv_Telu ' +
      'ky_Arab ky_Latn ml_Arab mn_Mong mni_Mtei ms_Arab pa_Arab sat_Deva sd_Deva sd_Khoj sd_Sind shi_Latn so_Arab ' +
      'sr_Latn suz_Sunu sw_Arab tg_Arab ug_Cyrl uz_Arab uz_Cyrl vai_Latn wo_Arab yo_Arab yue_Hans zh_Hant ',
    'en_001 en_150 en_AG en_AI en_AU en_BB en_BM en_BS en_BW en_BZ en_CC en_CK en_CM en_CX en_CY en_DG en_DM en_ER ' +
      'en_FJ en_FK en_FM en_GB en_GD en_GG en_GH en_GI en_GM en_GS en_GY en_HK en_ID en_IE en_IL en_IM en_IN en_IO ' +
      'en_JE en_JM en_KE en_KI en_KN en_KY en_LC en_LR en_LS en_MG en_MO en_MS en_MT en_MU en_MV en_MW en_MY en_NA ' +
      'en_NF en_NG en_NR en_NU en_NZ en_PG en_PK en_PN en_PW en_RW en_SB en_SC en_SD en_SG en_SH en_SL en_SS en_SX ' +
      'en_SZ en_TC en_TK en_TO en_TT en_TV en_TZ en_UG en_VC en_VG en_VU en_WS en_ZA en_ZM en_ZW ',
    'en_150 en_AT en_BE en_CH en_CZ en_DE en_DK en_EE en_ES en_FI en_FR en_GE en_HU en_IT en_LT en_LV en_NL en_NO ' +
      'en_PL en_PT en_RO en_SE en_SI en_SK en_UA ',
    'es_419 es_AR es_BO es_BR es_BZ es_CL es_CO es_CR es_CU es_DO es_EC es_GT es_HN es_JP es_MX es_NI es_PA es_PE ' +
      'es_PR es_PY es_SV es_US es_UY es_VE ',
    'en_IN hi_Latn ',
    'no nb nn no_NO ',
    'pt_PT pt_AO pt_CH pt_CV pt_FR pt_GQ pt_GW pt_LU pt_MO pt_MZ pt_ST pt_TL ',
    'zh_Hant_HK zh_Hant_MO ');

{ a name of a file as a tag }
function DashesFor(const Name: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  Result := Name;
  for I := 1 to Length(Result) do
    if Result[I] = '_' then
      Result[I] := '-';
end;

{ getParentLocaleID, for one that has no file: what it could be instead. '' for the root }
function ParentName(const Name, Original: RawByteString): RawByteString;
var
  Row: RawByteString;
  L, First: TLocale;
  I: SizeInt;

  { of a language in a region }
  function LikelyScript(const Language, Region: RawByteString): RawByteString;
  var
    M: TLocale;
  begin
    M.Clear;
    M.Language := Language;
    M.Region := Region;
    AddLikelySubtags(M);
    Result := M.Script;
  end;

begin
  for Row in kParents do
    if (Pos(' ' + Name + ' ', Row) > 0) then
    begin
      Result := System.Copy(Row, 1, Pos(' ', Row) - 1);
      if Result = 'root' then
        Result := '';
      Exit;
    end;
  { what is known about the parts of the name }
  if not ParseLocale(DashesFor(Name), L) then
    Exit('');
  if L.Variants <> nil then
  begin
    { without the last one }
    I := Length(Name);
    while Name[I] <> '_' do
      Dec(I);
    Exit(System.Copy(Name, 1, I - 1));
  end;
  if (L.Script <> '') and (L.Region <> '') then
  begin
    { the script goes if it is the usual one there, and otherwise the region }
    if LikelyScript(L.Language, L.Region) = L.Script then
      Result := L.Language + '_' + L.Region
    else
      Result := L.Language + '_' + L.Script;
  end
  else if L.Region <> '' then
  begin
    ParseLocale(DashesFor(Original), First);
    if First.Script <> '' then
      Result := L.Language + '_' + First.Script
    else
      Result := L.Language + '_' + LikelyScript(L.Language, L.Region);
  end
  else if (L.Script <> '') and (LikelyScript(L.Language, '') = L.Script) then
    Result := L.Language
  else
    Result := '';
end;

type
  TCachedBundles = record
    Key: RawByteString;
    Bundles: TBundles;
  end;

var
  { of the languages that were asked for last }
  Cache: array[0..31] of TCachedBundles;
  NextInCache: LongInt;

function BundlesFor(const Folder, Name: RawByteString): TBundles;
var
  Key, At: RawByteString;
  B: PResourceBundle;
  Parent: TResource;
  I: SizeInt;

  procedure Add;
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := B;
  end;

begin
  Key := Folder + '/' + Name;
  for I := 0 to High(Cache) do
    if Cache[I].Key = Key then
      Exit(Cache[I].Bundles);
  Result := nil;
  { first the nearest one that there is }
  At := Name;
  B := nil;
  while (At <> '') and (At <> 'root') do
  begin
    B := OpenBundle(Folder, At);
    if B <> nil then
      Break;
    At := ParentName(At, Name);
  end;
  { ures_open goes on to the language of the system before it goes on to root. Azerbaijani has no names of units, for
    instance }
  if (B = nil) and (Name <> 'root') and (Name <> '') and (Folder <> '') and (Folder <> 'coll') then
    B := OpenBundle(Folder, 'en');
  while B <> nil do
  begin
    Add;
    { it may have been only another name for this one }
    At := B.Name;
    if Folder <> '' then
      System.Delete(At, 1, Length(Folder) + 1);
    B := nil;
    if RootOf(Result[High(Result)]).Get('%%ParentIsRoot').Exists then
      Break;
    Parent := RootOf(Result[High(Result)]).Get('%%Parent');
    { from here on each part that is taken away makes it more general, unless the file says otherwise }
    repeat
      if Parent.Exists then
        At := Parent.Ascii
      else
      begin
        I := Length(At);
        while (I > 0) and (At[I] <> '_') do
          Dec(I);
        At := System.Copy(At, 1, I - 1);
      end;
      Parent.Bundle := nil;
      if (At = '') or (At = 'root') then
        Break;
      B := OpenBundle(Folder, At);
    until B <> nil;
  end;
  B := OpenBundle(Folder, 'root');
  if B <> nil then
    Add;
  Cache[NextInCache].Key := Key;
  Cache[NextInCache].Bundles := Result;
  NextInCache := (NextInCache + 1) mod Length(Cache);
end;

{ calls itself again where one path stands for another. Depth is so that data with a mistake end too }
procedure Search(const Folder, Name, Path: RawByteString; FindsAll: Boolean; Depth: LongInt; var Found: TResources);
var
  Parts, Target: TTexts;
  Bundles: TBundles;
  I, J, K: SizeInt;
  At: TResource;
  NewFolder, NewName, NewPath: RawByteString;
begin
  if Depth > 16 then
    Exit;
  Parts := SplitText(Path, '/');
  Bundles := BundlesFor(Folder, Name);
  for I := 0 to High(Bundles) do
  begin
    At := RootOf(Bundles[I]);
    J := 0;
    while At.Exists and (At.Kind <> TResourceKind.kAlias) and (J <= High(Parts)) do
    begin
      { a number means a place in a list }
      if (At.Kind = TResourceKind.kArray) and (Parts[J] <> '') and (Parts[J][1] in ['0'..'9']) then
        At := At.Item(Ord(Parts[J][1]) - 48)
      else
        At := At.Get(Parts[J]);
      Inc(J);
    end;
    if not At.Exists then
      Continue;
    if At.Kind = TResourceKind.kAlias then
    begin
      { as in /LOCALE/calendar/generic: the same language, but another place. Or in full: /ICUDATA-unit/de/units }
      Target := SplitText(At.Ascii, '/');
      NewFolder := Folder;
      NewName := Name;
      K := 0;
      if Target[0] = '' then
      begin
        K := 2;
        if System.Copy(Target[1], 1, 7) = 'ICUDATA' then
        begin
          NewFolder := System.Copy(Target[1], 9, 255);
          if (High(Target) >= 2) and (Target[2] <> 'LOCALE') then
            NewName := Target[2];
          K := 3;
        end;
      end
      else
      begin
        NewName := Target[0];
        K := 1;
      end;
      NewPath := '';
      for K := K to High(Target) do
        NewPath := NewPath + '/' + Target[K];
      for K := J to High(Parts) do
        NewPath := NewPath + '/' + Parts[K];
      System.Delete(NewPath, 1, 1);
      Search(NewFolder, NewName, NewPath, FindsAll, Depth + 1, Found);
      Exit;
    end;
    SetLength(Found, Length(Found) + 1);
    Found[High(Found)] := At;
    if not FindsAll then
      Exit;
  end;
end;

function FindResource(const Folder, Name, Path: RawByteString): TResource;
var
  Found: TResources;
begin
  Found := nil;
  Search(Folder, Name, Path, False, 0, Found);
  if Found <> nil then
    Exit(Found[0]);
  Result := RootOf(nil);
end;

function FindText(const Folder, Name, Path: RawByteString): UnicodeString;
begin
  Result := FindResource(Folder, Name, Path).Text;
end;

function FindTables(const Folder, Name, Path: RawByteString): TResources;
begin
  Result := nil;
  Search(Folder, Name, Path, True, 0, Result);
end;

{ --- which languages there are --- }

{ ValidateResource: whether the file of this language, or of what it is a part of, has something }
function HasData(const L: TLocale; const Folder, Key: RawByteString): Boolean;
var
  B: PResourceBundle;
  Wider: TLocale;
begin
  B := OpenBundle(Folder, L.DataName);
  if (B <> nil) and ((Key = '') or RootOf(B).Get(Key).Exists) then
    Exit(True);
  Wider := L;
  if L.Region <> '' then
    Wider.Region := ''
  else if L.Script <> '' then
    Wider.Script := ''
  else
    Exit(False);
  Result := HasData(Wider, Folder, Key);
end;

function IsAvailableLocale(const Tag: RawByteString; Kind: TLocaleData): Boolean;
const
  kFolders: array[TLocaleData] of RawByteString = ('', '', '', '', 'coll', '');
  kKeys: array[TLocaleData] of RawByteString = ('', 'calendar', 'NumberElements', 'listPattern', '', '');
var
  L, Installed: TLocale;
  List: TResource;
  Name: RawByteString;
  I: LongInt;

  function IsGood(const M: TLocale): Boolean;
  begin
    Result := (Kind in [TLocaleData.kAny, TLocaleData.kPlurals]) or HasData(M, kFolders[Kind], kKeys[Kind]);
    { Norwegian Bokmal is written down as Norwegian }
    if not Result and (M.Language = 'nb') and (M.Script + M.Region = '') then
    begin
      Installed := M;
      Installed.Language := 'no';
      Result := HasData(Installed, kFolders[Kind], kKeys[Kind]);
    end;
  end;

begin
  Result := False;
  if not ParseLocale(Tag, L) or L.HasExtensions or (L.Variants <> nil) then
    Exit;
  Name := L.DataName;
  { the languages whose plurals have rules, which hardly ever name a country }
  if Kind = TLocaleData.kPlurals then
    Exit(RootOf(OpenBundle('', 'plurals')).Get('locales').Get(Name).Exists);
  { there is a list for each folder }
  List := RootOf(OpenBundle(kFolders[Kind], 'res_index')).Get('InstalledLocales');
  if List.Get(Name).Exists then
    if IsGood(L) then
      Exit(True);
  if L.Script <> '' then
    Exit;
  { zh-TW is there too, because there is zh-Hant-TW }
  for I := 0 to List.Count - 1 do
  begin
    Name := List.Key(I);
    if (System.Copy(Name, 1, Length(L.Language) + 1) <> L.Language + '_') or
      not ParseLocale(DashesFor(Name), Installed) then
      Continue;
    if (Installed.Script <> '') and (Installed.Region = L.Region) and (Installed.Variants = nil) then
      if IsGood(Installed) then
        Exit(True);
  end;
end;

function BestAvailableLocale(const Tag: RawByteString; Kind: TLocaleData): RawByteString;
var
  I: SizeInt;
begin
  Result := Tag;
  while Result <> '' do
  begin
    if IsAvailableLocale(Result, Kind) then
      Exit;
    { without its last part, and also without the single letter that may then be at the end }
    I := Length(Result);
    while (I > 0) and (Result[I] <> '-') do
      Dec(I);
    if (I > 2) and (Result[I - 2] = '-') then
      Dec(I, 2);
    Result := System.Copy(Result, 1, I - 1);
  end;
end;

end.
