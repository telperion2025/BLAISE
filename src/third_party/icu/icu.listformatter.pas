{ icu.listformatter - several things in a row, as each language writes them: A, B, and C or A, B und C. After
  listformatter.cpp and formattedval_sbimpl.cpp of ICU 78.3. Copyright (c) 2013 and later Unicode, Inc. and others.
  Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here: the result is the list of its pieces and not a text with positions in it. }
unit icu.listformatter;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.number_format;

type
  { all of them, one of them, or a quantity in several units, as in 5 feet, 3 inches }
  TListKind = (kAnd, kOr, kUnits);
  TListWidth = (kWide, kShort, kNarrow);

  TListFormatter = record
  private
    { how two things, the first two, two in the middle and the last two are joined }
    Two, First, Middle, Last: UnicodeString;
    { the same for some words that would sound bad, as in Spanish padres e hijos }
    TwoInstead, LastInstead: UnicodeString;
    Language: RawByteString;
    function NeedsInstead(const Text: UnicodeString): Boolean;
  public
    { Locale is the name of the language in the data }
    procedure Open(const Locale: RawByteString; Kind: TListKind; Width: TListWidth);
    { Pieces that are kElement or kLiteral. Empty things have none, and literals never stand next to each other }
    function Format(const Items: array of UnicodeString): TParts;
  end;

{ the text of all pieces }
function JoinParts(const Parts: TParts): UnicodeString;

implementation

uses
  icu.uloc, icu.uscript;

const
  kKindNames: array[TListKind] of RawByteString = ('standard', 'or', 'unit');
  kWidthNames: array[TListWidth] of RawByteString = ('', '-short', '-narrow');
  { these stand for the things while a pattern is taken apart. No pattern has characters for private use }
  kFirstMark = WideChar($E000);
  kSecondMark = WideChar($E001);

{ --- words that change what stands before them --- }

function IsLetter(C: WideChar; const Small: AnsiChar): Boolean; inline;
begin
  Result := (Ord(C) or $20) = Ord(Small);
end;

{ shouldChangeToE: y becomes e before an i that is heard, so not before hielo }
function ChangesToE(const Text: UnicodeString): Boolean;
begin
  if Text = '' then
    Exit(False);
  if IsLetter(Text[1], 'h') and (Length(Text) > 1) and IsLetter(Text[2], 'i') and ((Length(Text) = 2) or
    not (IsLetter(Text[3], 'a') or IsLetter(Text[3], 'e'))) then
    Exit(True);
  Result := IsLetter(Text[1], 'i');
end;

{ shouldChangeToU: o becomes u before an o, also in ocho, which is 8, and in once, which is 11 }
function ChangesToU(const Text: UnicodeString): Boolean;
begin
  if Text = '' then
    Exit(False);
  if IsLetter(Text[1], 'o') or (Text[1] = '8') then
    Exit(True);
  if IsLetter(Text[1], 'h') and (Length(Text) > 1) and IsLetter(Text[2], 'o') then
    Exit(True);
  Result := (Length(Text) >= 2) and (Text[1] = '1') and (Text[2] = '1') and ((Length(Text) = 2) or (Text[3] = ' '));
end;

{ shouldChangeToVavDash: in Hebrew a hyphen stands before a word in other letters }
function ChangesToVavDash(const Text: UnicodeString): Boolean;
var
  C: LongWord;
begin
  if Text = '' then
    Exit(False);
  C := Ord(Text[1]);
  if (C and $FC00 = $D800) and (Length(Text) > 1) and (Ord(Text[2]) and $FC00 = $DC00) then
    C := (C - $D800) shl 10 + (Ord(Text[2]) - $DC00) + $10000;
  Result := uscript_getScript(C) <> USCRIPT_HEBREW;
end;

function TListFormatter.NeedsInstead(const Text: UnicodeString): Boolean;
begin
  if (TwoInstead = Two) and (LastInstead = Last) then
    Result := False
  else if Language = 'he' then
    Result := ChangesToVavDash(Text)
  else if (Pos(' u ', TwoInstead) > 0) or (Pos(' u ', LastInstead) > 0) then
    Result := ChangesToU(Text)
  else
    Result := ChangesToE(Text);
end;

procedure TListFormatter.Open(const Locale: RawByteString; Kind: TListKind; Width: TListWidth);
var
  Path: RawByteString;

  { createPatternHandler: if a pattern is just this one, the other takes its place where it is needed }
  function Replace(const Pattern, Replacement: UnicodeString): Boolean;
  begin
    Result := (Two = Pattern) or (Last = Pattern);
    if Two = Pattern then
      TwoInstead := Replacement;
    if Last = Pattern then
      LastInstead := Replacement;
  end;

begin
  Path := 'listPattern/' + kKindNames[Kind] + kWidthNames[Width] + '/';
  Two := FindText('', Locale, Path + '2');
  First := FindText('', Locale, Path + 'start');
  Middle := FindText('', Locale, Path + 'middle');
  Last := FindText('', Locale, Path + 'end');
  Language := SplitText(Locale, '_')[0];
  TwoInstead := Two;
  LastInstead := Last;
  if Language = 'es' then
  begin
    if not Replace('{0} y {1}', '{0} e {1}') then
      Replace('{0} o {1}', '{0} u {1}');
  end
  else if Language = 'he' then
    Replace('{0} '#$05D5'{1}', '{0} '#$05D5'-{1}');
end;

{ --- putting the pieces together --- }

type
  { The pieces are kept in the order in which they are read. Most patterns only add something at the end }
  TPieces = record
    Parts: TParts;
    Count: LongInt;
    procedure Append(Field: TField; const Text: UnicodeString);
    procedure Insert(Field: TField; const Text: UnicodeString);
    { FormattedListBuilder::append: puts the pattern around what there is and what is next }
    procedure Join(const Pattern, Next: UnicodeString);
  end;

procedure TPieces.Append(Field: TField; const Text: UnicodeString);
begin
  if Text = '' then
    Exit;
  if (Field = TField.kLiteral) and (Count > 0) and (Parts[Count - 1].Field = Field) then
  begin
    Parts[Count - 1].Text := Parts[Count - 1].Text + Text;
    Exit;
  end;
  if Count = Length(Parts) then
    SetLength(Parts, 2 * Count + 8);
  Parts[Count].Field := Field;
  Parts[Count].Text := Text;
  Inc(Count);
end;

procedure TPieces.Insert(Field: TField; const Text: UnicodeString);
var
  I: LongInt;
begin
  if Text = '' then
    Exit;
  if (Field = TField.kLiteral) and (Count > 0) and (Parts[0].Field = Field) then
  begin
    Parts[0].Text := Text + Parts[0].Text;
    Exit;
  end;
  if Count = Length(Parts) then
    SetLength(Parts, 2 * Count + 8);
  for I := Count downto 1 do
    Parts[I] := Parts[I - 1];
  Parts[0].Field := Field;
  Parts[0].Text := Text;
  Inc(Count);
end;

procedure TPieces.Join(const Pattern, Next: UnicodeString);
var
  Marked: UnicodeString;
  Old, New_: LongInt;
begin
  Marked := FillPattern(Pattern, [kFirstMark, kSecondMark]);
  Old := Pos(kFirstMark, Marked);
  New_ := Pos(kSecondMark, Marked);
  if Old < New_ then
  begin
    Insert(TField.kLiteral, System.Copy(Marked, 1, Old - 1));
    Append(TField.kLiteral, System.Copy(Marked, Old + 1, New_ - Old - 1));
    Append(TField.kElement, Next);
    Append(TField.kLiteral, System.Copy(Marked, New_ + 1, Length(Marked)));
  end
  else
  begin
    { the later one is written first }
    Insert(TField.kLiteral, System.Copy(Marked, New_ + 1, Old - New_ - 1));
    Insert(TField.kElement, Next);
    Insert(TField.kLiteral, System.Copy(Marked, 1, New_ - 1));
    Append(TField.kLiteral, System.Copy(Marked, Old + 1, Length(Marked)));
  end;
end;

function TListFormatter.Format(const Items: array of UnicodeString): TParts;
var
  P: TPieces;
  I, N: LongInt;
begin
  P.Parts := nil;
  P.Count := 0;
  N := Length(Items);
  if N > 0 then
    P.Append(TField.kElement, Items[0]);
  if N = 2 then
  begin
    if NeedsInstead(Items[1]) then
      P.Join(TwoInstead, Items[1])
    else
      P.Join(Two, Items[1]);
  end
  else if N > 2 then
  begin
    P.Join(First, Items[1]);
    for I := 2 to N - 2 do
      P.Join(Middle, Items[I]);
    if NeedsInstead(Items[N - 1]) then
      P.Join(LastInstead, Items[N - 1])
    else
      P.Join(Last, Items[N - 1]);
  end;
  SetLength(P.Parts, P.Count);
  Result := P.Parts;
end;

function JoinParts(const Parts: TParts): UnicodeString;
var
  I, N: LongInt;
begin
  N := 0;
  for I := 0 to High(Parts) do
    Inc(N, Length(Parts[I].Text));
  Result := '';
  SetLength(Result, N);
  N := 1;
  for I := 0 to High(Parts) do
  begin
    Move(PWideChar(Parts[I].Text)^, Result[N], 2 * Length(Parts[I].Text));
    Inc(N, Length(Parts[I].Text));
  end;
end;

end.
