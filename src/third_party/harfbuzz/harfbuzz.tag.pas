{ harfbuzz.tag - the names that fonts have for scripts and languages. After
  HarfBuzz d639197ed529's src/hb-ot-tag.cc, which Chromium 150 has. Copyright
  2009-2011 Red Hat, Inc., Google, Inc. and others. Pascal version copyright (c)
  2026 Andrew Christison. MIT licence, see licences/harfbuzz.txt.

  What is different here:
  - The rules for more than a language are data, not code. }
unit harfbuzz.tag;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses harfbuzz.unicode;

const
  { what a font has for all scripts and languages that it doesn't name }
  kHbDefaultScriptTag = $44464C54; { DFLT }

{ in the order in which to look for them }
procedure HbTagsFromScriptAndLanguage(Script: THbScript; const Language: RawByteString;
  out Scripts, Languages: TArray<THbTag>);

implementation

type
  TLanguageRuleKind = (
    { it is Start }
    kWhole,
    { it is Start, or begins with that and a hyphen }
    kStarts,
    { it begins with Start and has Subtag later on }
    kStartsAndHasSubtag,
    kHasSubtag);
  TLanguageRule = record
    Kind: TLanguageRuleKind;
    Start, Subtag: AnsiString;
    { up to three; 0: no more }
    Tags: array[0..2] of THbTag;
  end;

{$I harfbuzz.tag_data.inc}

{ as many as a language can have }
const
  kMaxLanguageTags = 3;

{ at the end of the list }
procedure Add(var Tags: TArray<THbTag>; Tag: THbTag); inline;
begin
  Insert(Tag, Tags, Length(Tags));
end;

{ some scripts have a newer tag, for newer rules }
function NewTagFromScript(Script: THbScript): THbTag;
begin
  case Script of
    $42656E67: Result := $626E6732; { Beng: bng2 }
    $44657661: Result := $64657632; { Deva: dev2 }
    $47756A72: Result := $676A7232; { Gujr: gjr2 }
    $47757275: Result := $67757232; { Guru: gur2 }
    $4B6E6461: Result := $6B6E6432; { Knda: knd2 }
    $4D6C796D: Result := $6D6C6D32; { Mlym: mlm2 }
    $4F727961: Result := $6F727932; { Orya: ory2 }
    $54616D6C: Result := $746D6C32; { Taml: tml2 }
    $54656C75: Result := $74656C32; { Telu: tel2 }
    $4D796D72: Result := $6D796D32; { Mymr: mym2 }
  else
    Result := kHbDefaultScriptTag;
  end;
end;

function OldTagFromScript(Script: THbScript): THbTag;
begin
  case Script of
    kHbInvalidScript: Result := kHbDefaultScriptTag;
    $5A6D7468: Result := $6D617468; { Zmth: math }
    $48697261: Result := $6B616E61; { Hira: kana }
    $4C616F6F: Result := $6C616F20; { Laoo: 'lao ' }
    $59696969: Result := $79692020; { Yiii: 'yi  ' }
    $4E6B6F6F: Result := $6E6B6F20; { Nkoo: 'nko ' }
    $56616969: Result := $76616920; { Vaii: 'vai ' }
  else
    { all others are the same with a small first letter }
    Result := Script or $20000000;
  end;
end;

function TagsFromScript(Script: THbScript): TArray<THbTag>;
var Tag: THbTag;
begin
  Result := nil;
  Tag := NewTagFromScript(Script);
  if Tag <> kHbDefaultScriptTag then
  begin
    { there is no mym3 }
    if Tag <> $6D796D32 then Add(Result, Tag or Ord('3'));
    Add(Result, Tag);
  end;
  Tag := OldTagFromScript(Script);
  if Tag <> kHbDefaultScriptTag then Add(Result, Tag);
end;

function IsAlnum(C: AnsiChar): Boolean; inline;
begin
  Result := C in ['a'..'z', 'A'..'Z', '0'..'9'];
end;

{ S has Subtag, and there it ends }
function HasSubtag(const S, Subtag: RawByteString): Boolean;
var P: SizeInt;
begin
  { it can be in it more than once }
  P := Pos(Subtag, S);
  while P > 0 do
  begin
    Inc(P, Length(Subtag));
    { behind it must be the end or a hyphen }
    if (P > Length(S)) or not IsAlnum(S[P]) then Exit(True);
    P := Pos(Subtag, S, P);
  end;
  Result := False;
end;

{ the same beginning }
function StartsWith(const S, Start: RawByteString): Boolean; inline;
begin
  Result := (Length(S) >= Length(Start)) and (CompareByte(Pointer(S)^, Pointer(Start)^, Length(Start)) = 0);
end;

{ Whole: with what comes after an extension }
function Applies(const Rule: TLanguageRule; const Whole, Language: RawByteString): Boolean;
var L, Hyphen: SizeInt;
begin
  L := Length(Rule.Start);
  case Rule.Kind of
    { the language and nothing else }
    kWhole: Result := Whole = Rule.Start;
    kStarts: Result := StartsWith(Language, Rule.Start) and ((Length(Language) = L) or (Language[L + 1] = '-'));
    kStartsAndHasSubtag: Result := StartsWith(Language, Rule.Start) and HasSubtag(Language, Rule.Subtag);
  else
    Hyphen := Pos('-', Language);
    { the shortest that can have one }
    Result := (Hyphen > 0) and (Length(Language) >= 7) and (Length(Language) - Hyphen >= 4) and
      HasSubtag(Copy(Language, Hyphen, MaxInt), Rule.Subtag);
  end;
end;

function TagsFromLanguage(const Whole, Language: RawByteString): TArray<THbTag>;
var I, J, Lo, Hi, M: LongInt; Parts: TArray<RawByteString>; First: RawByteString; Tag: THbTag;
begin
  Result := nil;
  { the rules first, as they know more than the language }
  for I := 0 to High(kLanguageRules) do
    if Applies(kLanguageRules[I], Whole, Language) then
    begin
      for J := 0 to High(kLanguageRules[I].Tags) do
        if kLanguageRules[I].Tags[J] <> 0 then Add(Result, kLanguageRules[I].Tags[J]);
      Exit;
    end;
  { zh-yue is yue }
  First := Language;
  I := Pos('-', First);
  if I > 0 then
  begin
    First := Copy(Language, I + 1, MaxInt);
    J := Pos('-', First);
    if J > 0 then SetLength(First, J - 1);
    { it isn't one of three letters, so the first part is the language }
    if (Length(Language) < 6) or (Length(First) <> 3) or (First[1] in ['0'..'9']) then
      First := Copy(Language, 1, I - 1);
  end;
  if (Length(First) <> 2) and (Length(First) <> 3) then Exit;
  Tag := HbTag(First);
  Lo := 0;
  Hi := Length(kLanguageTags);
  { the first entry with this language, as there may be several }
  while Lo < Hi do
  begin
    M := (Lo + Hi) div 2;
    if kLanguageTags[M, 0] < Tag then Lo := M + 1 else Hi := M;
  end;
  if (Lo > High(kLanguageTags)) or (kLanguageTags[Lo, 0] <> Tag) then
  begin
    { most of those of three letters have the same name in capitals }
    if Length(First) = 3 then Add(Result, Tag and not $20202000);
    Exit;
  end;
  while (Lo <= High(kLanguageTags)) and (kLanguageTags[Lo, 0] = Tag) and (Length(Result) < kMaxLanguageTags) do
  begin
    if kLanguageTags[Lo, 1] <> 0 then Add(Result, kLanguageTags[Lo, 1]);
    Inc(Lo);
  end;
end;

{ x-hbotABCD names the tag ABCD itself, and x-hbot-41424344 as well }
function PrivateTag(const PrivateUse, Prefix: RawByteString; Capitals: Boolean; out Tag: THbTag): Boolean;
var P: SizeInt; I: LongInt; C: AnsiChar;
begin
  Result := False;
  Tag := 0;
  P := Pos(Prefix, PrivateUse);
  if P = 0 then Exit;
  Inc(P, Length(Prefix));
  if (P <= Length(PrivateUse)) and (PrivateUse[P] = '-') then
  begin
    { there must be eight digits }
    if Length(PrivateUse) < P + 8 then Exit;
    for I := P + 1 to P + 8 do
      case PrivateUse[I] of
        '0'..'9': Tag := Tag shl 4 or LongWord(Ord(PrivateUse[I]) - 48);
        'a'..'f': Tag := Tag shl 4 or LongWord(Ord(PrivateUse[I]) - 87);
      else
        Exit;
      end;
  end
  else begin
    { at least one character }
    if (P > Length(PrivateUse)) or not IsAlnum(PrivateUse[P]) then Exit;
    for I := P to P + 3 do
    begin
      C := #32;
      if (I <= Length(PrivateUse)) and IsAlnum(PrivateUse[I]) then C := PrivateUse[I]
      else P := 0;
      { nothing more after the end }
      if P = 0 then C := #32
      else if Capitals and (C in ['a'..'z']) then C := Chr(Ord(C) - 32);
      Tag := Tag shl 8 or Ord(C);
    end;
  end;
  { so that it is never the name for all others }
  if Tag and $DFDFDFDF = kHbDefaultScriptTag then Tag := Tag xor $20202020;
  Result := True;
end;

procedure HbTagsFromScriptAndLanguage(Script: THbScript; const Language: RawByteString;
  out Scripts, Languages: TArray<THbTag>);
var I: LongInt; PrivateUse, Used: RawByteString; Tag: THbTag;
begin
  Scripts := nil;
  Languages := nil;
  if Language <> '' then
  begin
    { what comes after a single letter is an extension, and after x for private use }
    PrivateUse := '';
    Used := Language;
    if StartsWith(Language, 'x-') then PrivateUse := Language
    else
      for I := 2 to Length(Language) - 1 do
        if (Language[I - 1] = '-') and (Language[I + 1] = '-') then
        begin
          { the language itself ends before the first extension }
          if Length(Used) = Length(Language) then SetLength(Used, I - 2);
          if Language[I] = 'x' then
          begin
            PrivateUse := Copy(Language, I, MaxInt);
            Break;
          end;
        end;
    { a page may name the font's script itself }
    if PrivateTag(PrivateUse, '-hbsc', False, Tag) then Add(Scripts, Tag);
    if PrivateTag(PrivateUse, '-hbot', True, Tag) then Add(Languages, Tag)
    else Languages := TagsFromLanguage(Language, Used);
  end;
  { nothing was named, so what the text is written in decides }
  if Scripts = nil then Scripts := TagsFromScript(Script);
end;

end.
