{ blink.text_break_iterator - where a line of text may end. After Chromium 150's
  third_party/blink/renderer/platform/text/text_break_iterator.cc and the pool in
  text_break_iterator_icu.cc. Copyright (C) 1999 Lars Knoll, 2004-2011 Apple
  Inc., 2007-2009 Torch Mobile, Inc., 2011 Google Inc.; Pascal version copyright
  (c) 2026 Andrew Christison. GNU Library General Public License 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - word-break: auto-phrase breaks as normal does, as there is no model of
    Japanese phrases yet.
  - The language and the strictness choose ICU's rules by LineBreakRules,
    instead of becoming one name.
  - Of iterators for lines, one for each set of rules is kept for the next time.
  - Those for words and sentences are taken from icu.brkiter directly. }
unit blink.text_break_iterator;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses base.strings.string_view, icu.brkiter, blink.character_break_iterator, blink.layout_locale;

type
  { from word-break, line-break: anywhere and overflow-wrap }
  TLineBreakType = (kBreakNormal, kBreakAll, kBreakCharacter, kKeepAll, kPhrase);

  { kAfterEverySpace is for white-space: break-spaces }
  TBreakSpaceType = (kAfterSpaceRun, kAfterEverySpace);

  { positions count from the beginning of Text }
  TLazyLineBreakIterator = class
  private
    FText: UnicodeString;
    FLocale: TLayoutLocale;
    { these are made when they are needed }
    FIterator: TBreakIterator;
    FRules: TBreakRules;
    FCharacters: TCharacterBreakIterator;
    FHasCharacters: Boolean;
    { the text before it is no concern, as on a new line }
    FStartOffset: LongInt;
    FBreakType: TLineBreakType;
    FBreakSpace: TBreakSpaceType;
    FStrictness: TLineBreakStrictness;
    FNoSoftHyphen: Boolean;
    procedure ReleaseIterators;
    function GetIterator: TBreakIterator;
    function AfterCharacter(Position: LongInt): LongInt;
    function NextBreakablePosition(Position, Limit: LongInt): LongInt;
    procedure SetText(const Value: UnicodeString);
    procedure SetStartOffset(Value: LongInt);
    procedure SetLocale(Value: TLayoutLocale);
    procedure SetStrictness(Value: TLineBreakStrictness);
    function GetSoftHyphen: Boolean;
    procedure SetSoftHyphen(Value: Boolean);
  public
    constructor Create(const AText: UnicodeString; ALocale: TLayoutLocale = nil;
      ABreakType: TLineBreakType = kBreakNormal);
    { with all the settings of Other }
    constructor CreateLike(Other: TLazyLineBreakIterator; const AText: UnicodeString);
    destructor Destroy; override;
    { may a line end before this character? }
    function IsBreakable(Position: LongInt): Boolean;
    { Offset if a line may end before the character there, or the next place, or the end or Limit }
    function NextBreakOpportunity(Offset: LongInt): LongInt; overload;
    function NextBreakOpportunity(Offset, Limit: LongInt): LongInt; overload;
    { Offset or the last place before it, but not one before Min }
    function PreviousBreakOpportunity(Offset: LongInt; Min: LongInt = 0): LongInt;
    { this begins anew }
    property Text: UnicodeString read FText write SetText;
    { what is before it has no influence }
    property StartOffset: LongInt read FStartOffset write SetStartOffset;
    property Locale: TLayoutLocale read FLocale write SetLocale;
    property BreakType: TLineBreakType read FBreakType write FBreakType;
    property BreakSpace: TBreakSpaceType read FBreakSpace write FBreakSpace;
    property Strictness: TLineBreakStrictness read FStrictness write SetStrictness;
    property IsSoftHyphenEnabled: Boolean read GetSoftHyphen write SetSoftHyphen;
  end;

{ a line may end behind it }
function IsBreakableSpace(C: WideChar): Boolean; inline;

implementation

uses icu.uchar, blink.character, blink.string_functions;

const
  { it is only shown when the line ends there }
  kSoftHyphen = #$00AD;
  kHyphen = #$2010;
  kEnDash = #$2013;

type
  TLineBreaks = set of TLineBreak;

var
  { as making one is slow }
  Pool: array[TBreakRules] of TBreakIterator;

{ the three that break in HTML }
function IsBreakableSpace(C: WideChar): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10);
end;

function IsOtherSpace(C: WideChar): Boolean; inline;
begin
  { no such one is below U+0080 }
  Result := (C >= #$80) and IsOtherSpaceSeparator(Ord(C));
end;

{ ---------------------------------------------- word-break: break-all --- }

{ what break-all allows between two characters besides the usual }
function ClassesBreakAllAllows(After: TLineBreak): TLineBreaks;
const
  kLetters = [TLineBreak.AI, TLineBreak.AL, TLineBreak.BA, TLineBreak.HY, TLineBreak.NU, TLineBreak.HL];
begin
  { the classes are those of Unicode's rule for line breaks, UAX #14 }
  case After of
    TLineBreak.AI, TLineBreak.AL, TLineBreak.BA, TLineBreak.NU, TLineBreak.SA, TLineBreak.SY, TLineBreak.HL:
      Result := kLetters + [TLineBreak.OP, TLineBreak.PR, TLineBreak.SA];
    TLineBreak.CP: Result := kLetters + [TLineBreak.PR, TLineBreak.SA];
    TLineBreak.CL: Result := kLetters + [TLineBreak.PR];
    TLineBreak.EX, TLineBreak.PO: Result := kLetters + [TLineBreak.PO, TLineBreak.PR];
    TLineBreak.&IS: Result := kLetters;
    TLineBreak.HY: Result := [TLineBreak.NU];
    TLineBreak.PR: Result := [TLineBreak.PO];
  else
    { nothing more than usual }
    Result := [];
  end;
end;

function LineBreakOf(Last, C: WideChar): TLineBreak;
begin
  { break-all takes it for a letter, unlike ICU }
  if C = '+' then
    Exit(TLineBreak.AL);
  { the two halves of one character }
  if IsLead(Ord(Last)) and IsTrail(Ord(C)) then
    Result := u_lineBreak(Supplementary(Ord(Last), Ord(C)))
  else
    Result := u_lineBreak(Ord(C));
end;

function ShouldBreakAfterBreakAll(Last, Current: TLineBreak; C: WideChar; Strictness: TLineBreakStrictness): Boolean;
begin
  if not (Current in ClassesBreakAllAllows(Last)) then
    Exit(False);
  { not before one after which a line may end, unless line-break is loose }
  Result := (Current <> TLineBreak.BA) or (C = '|') or (Strictness = TLineBreakStrictness.Loose);
end;

{ ----------------------------------------------- word-break: keep-all --- }

function IsLetterOrNumber(C: WideChar): Boolean;
begin
  { letters and numbers, but not those of Thai and the like, which need a
    dictionary }
  Result := (u_charType(Ord(C)) in [TCharCategory.UppercaseLetter..TCharCategory.OtherLetter,
    TCharCategory.DecimalDigitNumber..TCharCategory.OtherNumber]) and (u_lineBreak(Ord(C)) <> TLineBreak.SA);
end;

{ Last and Next are the characters around C }
function ShouldKeepAfterKeepAll(Last, C, Next: WideChar): Boolean;
begin
  { a mark belongs to the letter before it }
  if u_charType(Ord(C)) in [TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark,
    TCharCategory.CombiningSpacingMark] then
    C := Last;
  { nothing breaks between two of these }
  Result := IsLetterOrNumber(C) and IsLetterOrNumber(Next);
end;

{ --------------------------------------------- TLazyLineBreakIterator --- }

constructor TLazyLineBreakIterator.Create(const AText: UnicodeString; ALocale: TLayoutLocale;
  ABreakType: TLineBreakType);
begin
  { iterators are only made when the first question needs one }
  inherited Create;
  FText := AText;
  FLocale := ALocale;
  FBreakType := ABreakType;
end;

constructor TLazyLineBreakIterator.CreateLike(Other: TLazyLineBreakIterator; const AText: UnicodeString);
begin
  Create(AText, Other.FLocale, Other.FBreakType);
  { its iterators are not shared }
  FBreakSpace := Other.FBreakSpace;
  FStrictness := Other.FStrictness;
end;

destructor TLazyLineBreakIterator.Destroy;
begin
  ReleaseIterators;
  inherited;
end;

procedure TLazyLineBreakIterator.ReleaseIterators;
begin
  { it goes back to the pool, if there is room for it }
  if FIterator <> nil then
    if Pool[FRules] = nil then
      Pool[FRules] := FIterator
    else
      FIterator.Free;
  FIterator := nil;
  if FHasCharacters then
    FCharacters.Done;
  FHasCharacters := False;
end;

function TLazyLineBreakIterator.GetIterator: TBreakIterator;
var Name: RawByteString;
begin
  { found the first time it is needed }
  if FIterator = nil then
  begin
    Name := '';
    { the language matters for Japanese and some others }
    if FLocale <> nil then
      Name := RawByteString(FLocale.LocaleString.Text);
    FRules := LineBreakRules(Name, FStrictness);
    FIterator := Pool[FRules];
    Pool[FRules] := nil;
    if FIterator = nil then
      FIterator := TBreakIterator.Create(FRules);
    { the iterator only sees the text from the start on, so its numbers must be
      moved }
    FIterator.SetText(SV(PWideChar(FText) + FStartOffset, Length(FText) - FStartOffset));
  end;
  Result := FIterator;
end;

procedure TLazyLineBreakIterator.SetText(const Value: UnicodeString);
begin
  { all that changes the answers gives the iterators back }
  ReleaseIterators;
  FText := Value;
  FStartOffset := 0;
end;

procedure TLazyLineBreakIterator.SetStartOffset(Value: LongInt);
begin
  Assert((Value >= 0) and (Value <= Length(FText)));
  ReleaseIterators;
  FStartOffset := Value;
end;

procedure TLazyLineBreakIterator.SetLocale(Value: TLayoutLocale);
begin
  if Value = FLocale then
    { the same, so nothing needs to be made anew }
    Exit;
  ReleaseIterators;
  FLocale := Value;
end;

procedure TLazyLineBreakIterator.SetStrictness(Value: TLineBreakStrictness);
begin
  if Value = FStrictness then
    Exit;
  ReleaseIterators;
  FStrictness := Value;
end;

function TLazyLineBreakIterator.GetSoftHyphen: Boolean;
begin
  Result := not FNoSoftHyphen;
end;

procedure TLazyLineBreakIterator.SetSoftHyphen(Value: Boolean);
begin
  FNoSoftHyphen := not Value;
end;

{ the end of the character that is at the position }
function TLazyLineBreakIterator.AfterCharacter(Position: LongInt): LongInt;
begin
  if not FHasCharacters then
  begin
    FCharacters := TCharacterBreakIterator.Create(SV(PWideChar(FText) + FStartOffset, Length(FText) - FStartOffset));
    FHasCharacters := True;
  end;
  { now as the iterator counts }
  Dec(Position, FStartOffset);
  if Position > 0 then
    { the one before may still go on here }
    Dec(Position);
  Result := FCharacters.Following(Position);
  if Result = kTextBreakDone then
    Result := Length(FText)
  else
    Inc(Result, FStartOffset);
end;

type
  { the third one: the table does not know it }
  TFastBreakResult = (kNoBreak, kCanBreak, kUnknown);

{ for most characters of European languages, from a table }
function ShouldBreakFast(BeforeLast, Last, C: WideChar; NoSoftHyphen: Boolean): TFastBreakResult; inline;
begin
  { control characters and spaces are done by the caller }
  if (Ord(Last) < kFastLineBreakMinChar) or (Ord(C) < kFastLineBreakMinChar) then
    Exit(kNoBreak);
  { a hyphen between numbers is a minus }
  if Last = '-' then
    if C > #$7F then
      Exit(kUnknown)
    else if (C >= '0') and (C <= '9') then
    begin
      { up to here a hyphen before a number is taken for a minus; not so in "ABCD-1234" }
      if ((BeforeLast >= '0') and (BeforeLast <= '9'))
        or ((LongInt(Ord(BeforeLast)) or $20 >= Ord('a')) and (LongInt(Ord(BeforeLast)) or $20 <= Ord('z'))) then
        Exit(kCanBreak);
      Exit(kNoBreak);
    end;
  { only for the first 256 characters }
  if (Ord(Last) > kFastLineBreakMaxChar) or (Ord(C) > kFastLineBreakMaxChar) then
    Exit(kUnknown);
  { the last one is forbidden by hyphens: none }
  if not GetFastLineBreak(Last, C) or (NoSoftHyphen and (Last = kSoftHyphen)) then
    Exit(kNoBreak);
  Result := kCanBreak;
end;

{ one loop with all the rules. In it, repeat is only there so that Break goes to
  the next character }
function TLazyLineBreakIterator.NextBreakablePosition(Position, Limit: LongInt): LongInt;
var
  Data: PWideChar;
  BeforeLast, Last, Current: WideChar;
  LastIsSpace, CurrentIsSpace: Boolean;
  LastClass, CurrentClass: TLineBreak;
  I, NextBreak, Following: LongInt;
  Fast: TFastBreakResult;
begin
  { each character may end a line }
  if FBreakType = kBreakCharacter then
    Exit(AfterCharacter(Position));
  Assert(Position >= FStartOffset);
  Data := PWideChar(FText);
  { what is before the first one does not matter }
  Last := #0;
  BeforeLast := #0;
  if Position > FStartOffset then
    Last := Data[Position - 1];
  if Position > FStartOffset + 1 then
    BeforeLast := Data[Position - 2];
  LastIsSpace := IsBreakableSpace(Last);
  { 0: ICU was not asked yet }
  NextBreak := 0;
  LastClass := TLineBreak.XX;
  if FBreakType = kBreakAll then
    LastClass := LineBreakOf(BeforeLast, Last);
  for I := Position to Limit - 1 do
  begin
    Current := Data[I];
    CurrentIsSpace := IsBreakableSpace(Current);
    repeat
      { the line ends behind all spaces }
      if FBreakSpace = kAfterSpaceRun then
      begin
        if CurrentIsSpace then
          Break;
        { and before the first other character }
        if LastIsSpace then
          Exit(I);
      end
      else
      begin
        { behind each space there is a chance }
        if LastIsSpace or IsOtherSpace(Last) then
          Exit(I);
        if (CurrentIsSpace or IsOtherSpace(Current)) and (I + 1 < Limit) then
          Exit(I + 1);
      end;
      { the table knows nearly all of European text }
      Fast := ShouldBreakFast(BeforeLast, Last, Current, FNoSoftHyphen);
      if Fast = kCanBreak then
        Exit(I);
      if FBreakType = kBreakAll then
      begin
        { a character of two units is looked at when it is whole }
        if not IsLead(Ord(Current)) then
        begin
          { the loose rule of css-text for hyphens }
          if (FStrictness = TLineBreakStrictness.Loose) and ((Current = kHyphen) or (Current = kEnDash))
            and (LastClass in [TLineBreak.NU, TLineBreak.AL, TLineBreak.SA, TLineBreak.ID]) then
            Exit(I);
          CurrentClass := LineBreakOf(Last, Current);
          if ShouldBreakAfterBreakAll(LastClass, CurrentClass, Current, FStrictness) then
            { before the first half of it }
            Exit(I - Ord((I > Position) and IsTrail(Ord(Current))));
          { a mark has the class of its letter }
          if CurrentClass <> TLineBreak.CM then
            LastClass := CurrentClass;
        end;
      end
      { no break within a word }
      else if FBreakType = kKeepAll then
        if ShouldKeepAfterKeepAll(BeforeLast, Last, Current) then
          Break;
      { the table was sure }
      if Fast = kNoBreak then
        Break;
      { ICU's last answer lies behind us }
      if (NextBreak < I) or (NextBreak = 0) then
      begin
        { there is no line end before the first character }
        if I <= FStartOffset then
          Break;
        { one back, so that this position itself may be the answer }
        NextBreak := I - 1;
        repeat
          Following := GetIterator.Following(NextBreak - FStartOffset);
          { no more in this text }
          if Following < 0 then
          begin
            NextBreak := Limit;
            Break;
          end;
          NextBreak := Following + FStartOffset;
        { one after a soft hyphen does not count if those are off }
        until not (FNoSoftHyphen and (NextBreak > 0) and (NextBreak <= Limit) and (Data[NextBreak - 1] = kSoftHyphen));
      end;
      { a space before it was handled above }
      if (I = NextBreak) and not LastIsSpace then
        Exit(I);
    until True;
    { the next step }
    BeforeLast := Last;
    Last := Current;
    LastIsSpace := CurrentIsSpace;
  end;
  Result := Limit;
end;

function TLazyLineBreakIterator.IsBreakable(Position: LongInt): Boolean;
var Limit: LongInt;
begin
  Limit := Position + 1;
  if Limit > Length(FText) then
    Limit := Length(FText);
  { it is one if the search from there ends there }
  Result := NextBreakablePosition(Position, Limit) = Position;
end;

function TLazyLineBreakIterator.NextBreakOpportunity(Offset: LongInt): LongInt;
begin
  Result := NextBreakablePosition(Offset, Length(FText));
end;

function TLazyLineBreakIterator.NextBreakOpportunity(Offset, Limit: LongInt): LongInt;
begin
  Assert((Offset <= Limit) and (Limit <= Length(FText)));
  Result := NextBreakablePosition(Offset, Limit);
end;

function TLazyLineBreakIterator.PreviousBreakOpportunity(Offset, Min: LongInt): LongInt;
var Position, Limit: LongInt;
begin
  Position := Offset;
  if Position > Length(FText) then
    Position := Length(FText);
  { two characters are enough to see whether a line may end between them }
  Limit := Position + 2;
  if Limit > Length(FText) then
    Limit := Length(FText);
  while Position > Min do
  begin
    if NextBreakablePosition(Position, Limit) = Position then
      Exit(Position);
    Limit := Position;
    Dec(Position);
    { never into the middle of a character }
    if (Position > 0) and IsTrail(Ord(FText[Position + 1])) and IsLead(Ord(FText[Position])) then
      Dec(Position);
  end;
  Result := Min;
end;

{ for the end of the program }
procedure FreePool;
var Rules: TBreakRules;
begin
  for Rules in TBreakRules do
    Pool[Rules].Free;
end;

finalization
  FreePool;
end.
