{ blink.html_entity_parser - reads what follows an & in HTML. Ported from
  core/html/parser/html_entity_parser.h, .cc, html_entity_search.h, .cc and
  html_entity_table.h of Blink, Chromium 150.0.7871.323. Copyright (C) 2008
  Apple Inc. and 2009 Torch Mobile, Inc. and 2010 Google, Inc.; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt.

  What is different here: the names of all lengths are in one table, and what is
  after the & was read already, as there. }
unit blink.html_entity_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses blink.segmented_string;

type
  TDecodedHTMLEntity = record
    { one or two characters of Unicode, in at most 4 of UTF-16 }
    Data: array[0..3] of WideChar;
    Length: LongInt;
    procedure Append(C: LongInt);
    function IsEmpty: Boolean; inline;
  end;

{ False if it is no entity: then Source is as it was, and Decoded empty.
  NotEnoughCharacters says that more input is needed to know. In an attribute,
  AdditionalAllowedCharacter is the character that ends it, else #0 }
function ConsumeHTMLEntity(var Source: TSegmentedString; out Decoded: TDecodedHTMLEntity;
  out NotEnoughCharacters: Boolean; AdditionalAllowedCharacter: WideChar = #0): Boolean;

{ the entity with that name, without & and ; }
function DecodeNamedEntity(const Name: UnicodeString; out Decoded: TDecodedHTMLEntity): Boolean;
{ the character with that number, as &#8364; gives it }
procedure AppendLegalEntityFor(C: LongInt; var Decoded: TDecodedHTMLEntity);

implementation

uses blink.string_functions;

type
  { A name such as "amp;" and the one or two characters it stands for. The table is sorted by name. }
  THTMLEntityTableEntry = record
    Name: PAnsiChar;
    FirstValue, SecondValue: LongInt;
  end;
  PHTMLEntityTableEntry = ^THTMLEntityTableEntry;

{$i blink.html_entity_table.inc}

const
  { what Windows has at $80 to $9F }
  kWindowsLatin1Extension: array[$80..$9F] of Word = (
    $20AC, $0081, $201A, $0192, $201E, $2026, $2020, $2021,
    $02C6, $2030, $0160, $2039, $0152, $008D, $017D, $008F,
    $0090, $2018, $2019, $201C, $201D, $2022, $2013, $2014,
    $02DC, $2122, $0161, $203A, $0153, $009D, $017E, $0178);

type
  { a search that narrows with each character }
  THTMLEntitySearch = record
    First, Last, CurrentLength: LongInt;
    MostRecentMatch: PHTMLEntityTableEntry;
    procedure Start;
    procedure Advance(C: WideChar);
    function IsEntityPrefix: Boolean; inline;
  end;

{ Adds a character, as two halves if it is beyond $FFFF. }
procedure TDecodedHTMLEntity.Append(C: LongInt);
begin
  if C >= $10000 then
  begin
    Data[Length] := WideChar($D7C0 + C shr 10);
    Inc(Length);
    C := $DC00 or (C and $3FF);
  end;
  Data[Length] := WideChar(C);
  Inc(Length);
end;

function TDecodedHTMLEntity.IsEmpty: Boolean;
begin
  Result := Length = 0;
end;

{ In the beginning every name is possible. }
procedure THTMLEntitySearch.Start;
begin
  First := 0;
  Last := High(kEntities);
  CurrentLength := 0;
  MostRecentMatch := nil;
end;

{ Does any name begin with what was read so far? }
function THTMLEntitySearch.IsEntityPrefix: Boolean;
begin
  Result := First <= Last;
end;

{ Keeps only those names that have C in the next place. Since the table is sorted, they are all next to each other. }
procedure THTMLEntitySearch.Advance(C: WideChar);
var Lo, Hi, Mid: LongInt;
begin
  { the first that has C or more in this place }
  Lo := First;
  Hi := Last + 1;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if Ord(kEntities[Mid].Name[CurrentLength]) < Ord(C) then Lo := Mid + 1 else Hi := Mid;
  end;
  First := Lo;
  { and the first that has more }
  Hi := Last + 1;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if Ord(kEntities[Mid].Name[CurrentLength]) <= Ord(C) then Lo := Mid + 1 else Hi := Mid;
  end;
  Last := Lo - 1;
  if (C = #0) or (First > Last) then
  begin
    Last := First - 1;
    Exit;
  end;
  Inc(CurrentLength);
  if kEntities[First].Name[CurrentLength] = #0 then MostRecentMatch := @kEntities[First];
end;

procedure AppendMatch(Match: PHTMLEntityTableEntry; var Decoded: TDecodedHTMLEntity);
begin
  Decoded.Append(Match^.FirstValue);
  if Match^.SecondValue <> 0 then Decoded.Append(Match^.SecondValue);
end;

{ Puts back what turned out not to belong to a name. }
procedure UnconsumeCharacters(var Source: TSegmentedString; const Consumed: UnicodeString);
begin
  if Length(Consumed) = 1 then Source.Push(Consumed[1])
  else if Length(Consumed) = 2 then
  begin
    Source.Push(Consumed[2]);
    Source.Push(Consumed[1]);
  end
  else Source.Prepend(TSegmentedString.Create(Consumed), kUnconsume);
end;

{ Reads a name such as &amp; or, for old pages, one without its semicolon. }
function ConsumeNamedEntity(var Source: TSegmentedString; var Decoded: TDecodedHTMLEntity;
  out NotEnoughCharacters: Boolean; AdditionalAllowedCharacter: WideChar): Boolean;
var Consumed: UnicodeString; Search: THTMLEntitySearch; C: WideChar; Name: PAnsiChar; Match: PHTMLEntityTableEntry;
begin
  Consumed := '';
  C := #0;
  Search.Start;
  while not Source.IsEmpty do
  begin
    C := Source.CurrentChar;
    Search.Advance(C);
    if not Search.IsEntityPrefix then Break;
    Consumed := Consumed + C;
    Source.Advance;
  end;
  { a longer name may come, as in &notit; after &not }
  NotEnoughCharacters := Source.IsEmpty and (C <> ';');
  Match := Search.MostRecentMatch;
  if NotEnoughCharacters or (Match = nil) then
  begin
    UnconsumeCharacters(Source, Consumed);
    Exit(False);
  end;
  if StrLen(Match^.Name) <> Search.CurrentLength then
  begin
    { it went too far: back to the last name that was whole }
    UnconsumeCharacters(Source, Consumed);
    Consumed := '';
    Name := Match^.Name;
    while Name^ <> #0 do
    begin
      Consumed := Consumed + Source.CurrentChar;
      Source.Advance;
      Inc(Name);
    end;
    C := Source.CurrentChar;
  end;
  { In an attribute a name without a semicolon counts only if no letter, digit or = follows. Otherwise ?a=1&copy=2 in an
    address would be broken. }
  if (Match^.Name[StrLen(Match^.Name) - 1] = ';') or (AdditionalAllowedCharacter = #0) or
     not (IsAsciiAlphanumeric(C) or (C = '=')) then
  begin
    AppendMatch(Match, Decoded);
    Exit(True);
  end;
  UnconsumeCharacters(Source, Consumed);
  Result := False;
end;

{ For a character given by its number. Numbers that are no character become the sign for that, and old pages mean the
  characters of Windows with $80 to $9F. }
procedure AppendLegalEntityFor(C: LongInt; var Decoded: TDecodedHTMLEntity);
begin
  if (C <= 0) or (C > $10FFFF) or ((C >= $D800) and (C <= $DFFF)) then C := $FFFD
  else if (C >= $80) and (C <= $9F) then C := kWindowsLatin1Extension[C];
  Decoded.Append(C);
end;

{ Reads what follows an ampersand. False if it is no entity, and then nothing was read. If NotEnoughCharacters, more has
  to arrive before it can be told. }
function ConsumeHTMLEntity(var Source: TSegmentedString; out Decoded: TDecodedHTMLEntity;
  out NotEnoughCharacters: Boolean; AdditionalAllowedCharacter: WideChar): Boolean;
type
  TEntityState = (kInitial, kNumber, kMaybeHexLowerCaseX, kMaybeHexUpperCaseX, kHex, kDecimal);
const
  kInvalidUnicode = -1;
var State: TEntityState; Value: LongInt; Consumed: UnicodeString; C: WideChar; Digit: Boolean;
begin
  Decoded.Length := 0;
  NotEnoughCharacters := False;
  State := kInitial;
  Value := 0;
  Consumed := '';
  while not Source.IsEmpty do
  begin
    C := Source.CurrentChar;
    case State of
      kInitial:
        if (AdditionalAllowedCharacter <> #0) and (C = AdditionalAllowedCharacter) then Exit(False)
        else if C = '#' then State := kNumber
        else if IsAsciiAlpha(C) then
          Exit(ConsumeNamedEntity(Source, Decoded, NotEnoughCharacters, AdditionalAllowedCharacter))
        else Exit(False);
      kNumber:
        if C = 'x' then State := kMaybeHexLowerCaseX
        else if C = 'X' then State := kMaybeHexUpperCaseX
        else if IsAsciiDigit(C) then
        begin
          State := kDecimal;
          Continue;
        end
        else
        begin
          Source.Push('#');
          Exit(False);
        end;
      kMaybeHexLowerCaseX, kMaybeHexUpperCaseX:
        begin
          if IsAsciiHexDigit(C) then
          begin
            State := kHex;
            Continue;
          end;
          if State = kMaybeHexLowerCaseX then Source.Push('x') else Source.Push('X');
          Source.Push('#');
          Exit(False);
        end;
      kHex, kDecimal:
        begin
          if State = kHex then Digit := IsAsciiHexDigit(C) else Digit := IsAsciiDigit(C);
          if not Digit then
          begin
            if C = ';' then Source.Advance;
            AppendLegalEntityFor(Value, Decoded);
            Exit(True);
          end;
          if Value <> kInvalidUnicode then
            if State = kHex then Value := Value * 16 + ToAsciiHexValue(C)
            else Value := Value * 10 + Ord(C) - Ord('0');
        end;
    end;
    if Value > $10FFFF then Value := kInvalidUnicode;
    Consumed := Consumed + C;
    Source.Advance;
  end;
  NotEnoughCharacters := True;
  UnconsumeCharacters(Source, Consumed);
  Result := False;
end;

{ Looks up a name given without its semicolon, as XML has them. }
function DecodeNamedEntity(const Name: UnicodeString; out Decoded: TDecodedHTMLEntity): Boolean;
var Search: THTMLEntitySearch; I: SizeInt;
begin
  Decoded.Length := 0;
  Search.Start;
  for I := 1 to Length(Name) do
  begin
    Search.Advance(Name[I]);
    if not Search.IsEntityPrefix then Exit(False);
  end;
  Search.Advance(';');
  Result := Search.IsEntityPrefix;
  if Result then AppendMatch(Search.MostRecentMatch, Decoded);
end;

end.
