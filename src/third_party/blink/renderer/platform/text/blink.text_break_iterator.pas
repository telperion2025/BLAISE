{ blink.text_break_iterator - where a line of text may end. After Chromium 150's
  third_party/blink/renderer/platform/text/text_break_iterator.cc and the pool in
  text_break_iterator_icu.cc. Copyright (C) 1999 Lars Knoll, 2004-2011 Apple
  Inc., 2007-2009 Torch Mobile, Inc., 2011 Google Inc.; Pascal version copyright
  (c) 2026 telperion2025. GNU Library General Public License 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - word-break: auto-phrase breaks as normal does, as there is no model of
    Japanese phrases yet.
  - The language and the strictness choose ICU's rules by LineBreakRules,
    instead of becoming one name.
  - Of iterators for lines, one for each set of rules is kept for the next time.
  - Those for words and sentences are taken from icu.brkiter directly. }
unit blink.text_break_iterator;

{$mode delphi}{$H+}{$pointermath on}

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
  kSoftHyphen = #$00AD;
  kHyphen = #$2010;
  kEnDash = #$2013;

type
  TLineBreaks = set of TLineBreak;

var
  Pool: array[TBreakRules] of TBreakIterator;

function IsBreakableSpace(C: WideChar): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10);
end;

function IsOtherSpace(C: WideChar): Boolean; inline;
begin
  Result := (C >= #$80) and IsOtherSpaceSeparator(Ord(C));
end;

{ ---------------------------------------------- word-break: break-all --- }

{ what break-all allows between two characters besides the usual }
function ClassesBreakAllAllows(After: TLineBreak): TLineBreaks;
const
  kLetters = [TLineBreak.AI, TLineBreak.AL, TLineBreak.BA, TLineBreak.HY, TLineBreak.NU, TLineBreak.HL];
begin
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
    Result := [];
  end;
end;

function LineBreakOf(Last, C: WideChar): TLineBreak;
begin
  { break-all takes it for a letter, unlike ICU }
  if C = '+' then
    Exit(TLineBreak.AL);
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
  Result := (u_charType(Ord(C)) in [TCharCategory.UppercaseLetter..TCharCategory.OtherLetter,
    TCharCategory.DecimalDigitNumber..TCharCategory.OtherNumber]) and (u_lineBreak(Ord(C)) <> TLineBreak.SA);
end;

{ Last and Next are the characters around C }
function ShouldKeepAfterKeepAll(Last, C, Next: WideChar): Boolean;
begin
  if u_charType(Ord(C)) in [TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark,
    TCharCategory.CombiningSpacingMark] then
    C := Last;
  Result := IsLetterOrNumber(C) and IsLetterOrNumber(Next);
end;

{ --------------------------------------------- TLazyLineBreakIterator --- }

constructor TLazyLineBreakIterator.Create(const AText: UnicodeString; ALocale: TLayoutLocale;
  ABreakType: TLineBreakType);
begin
  inherited Create;
  FText := AText;
  FLocale := ALocale;
  FBreakType := ABreakType;
end;

constructor TLazyLineBreakIterator.CreateLike(Other: TLazyLineBreakIterator; const AText: UnicodeString);
begin
  Create(AText, Other.FLocale, Other.FBreakType);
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
  if FIterator = nil then
  begin
    Name := '';
    if FLocale <> nil then
      Name := RawByteString(FLocale.LocaleString.Text);
    FRules := LineBreakRules(Name, FStrictness);
    FIterator := Pool[FRules];
    Pool[FRules] := nil;
    if FIterator = nil then
      FIterator := TBreakIterator.Create(FRules);
    FIterator.SetText(SV(PWideChar(FText) + FStartOffset, Length(FText) - FStartOffset));
  end;
  Result := FIterator;
end;

procedure TLazyLineBreakIterator.SetText(const Value: UnicodeString);
begin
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

function TLazyLineBreakIterator.AfterCharacter(Position: LongInt): LongInt;
begin
  if not FHasCharacters then
  begin
    FCharacters := TCharacterBreakIterator.Create(SV(PWideChar(FText) + FStartOffset, Length(FText) - FStartOffset));
    FHasCharacters := True;
  end;
  Dec(Position, FStartOffset);
  if Position > 0 then
    Dec(Position);
  Result := FCharacters.Following(Position);
  if Result = kTextBreakDone then
    Result := Length(FText)
  else
    Inc(Result, FStartOffset);
end;

type
  TFastBreakResult = (kNoBreak, kCanBreak, kUnknown);

{ for most characters of European languages, from a table }
function ShouldBreakFast(BeforeLast, Last, C: WideChar; NoSoftHyphen: Boolean): TFastBreakResult; inline;
begin
  if (Ord(Last) < kFastLineBreakMinChar) or (Ord(C) < kFastLineBreakMinChar) then
    Exit(kNoBreak);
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
  if (Ord(Last) > kFastLineBreakMaxChar) or (Ord(C) > kFastLineBreakMaxChar) then
    Exit(kUnknown);
  if not GetFastLineBreak(Last, C) or (NoSoftHyphen and (Last = kSoftHyphen)) then
    Exit(kNoBreak);
  Result := kCanBreak;
end;

function TLazyLineBreakIterator.NextBreakablePosition(Position, Limit: LongInt): LongInt;
var
  Data: PWideChar;
  BeforeLast, Last, Current: WideChar;
  LastIsSpace, CurrentIsSpace: Boolean;
  LastClass, CurrentClass: TLineBreak;
  I, NextBreak, Following: LongInt;
  Fast: TFastBreakResult;
begin
  if FBreakType = kBreakCharacter then
    Exit(AfterCharacter(Position));
  Assert(Position >= FStartOffset);
  Data := PWideChar(FText);
  Last := #0;
  BeforeLast := #0;
  if Position > FStartOffset then
    Last := Data[Position - 1];
  if Position > FStartOffset + 1 then
    BeforeLast := Data[Position - 2];
  LastIsSpace := IsBreakableSpace(Last);
  NextBreak := 0;
  LastClass := TLineBreak.XX;
  if FBreakType = kBreakAll then
    LastClass := LineBreakOf(BeforeLast, Last);
  for I := Position to Limit - 1 do
  begin
    Current := Data[I];
    CurrentIsSpace := IsBreakableSpace(Current);
    repeat
      if FBreakSpace = kAfterSpaceRun then
      begin
        if CurrentIsSpace then
          Break;
        if LastIsSpace then
          Exit(I);
      end
      else
      begin
        if LastIsSpace or IsOtherSpace(Last) then
          Exit(I);
        if (CurrentIsSpace or IsOtherSpace(Current)) and (I + 1 < Limit) then
          Exit(I + 1);
      end;
      Fast := ShouldBreakFast(BeforeLast, Last, Current, FNoSoftHyphen);
      if Fast = kCanBreak then
        Exit(I);
      if FBreakType = kBreakAll then
      begin
        if not IsLead(Ord(Current)) then
        begin
          if (FStrictness = TLineBreakStrictness.Loose) and ((Current = kHyphen) or (Current = kEnDash))
            and (LastClass in [TLineBreak.NU, TLineBreak.AL, TLineBreak.SA, TLineBreak.ID]) then
            Exit(I);
          CurrentClass := LineBreakOf(Last, Current);
          if ShouldBreakAfterBreakAll(LastClass, CurrentClass, Current, FStrictness) then
            Exit(I - Ord((I > Position) and IsTrail(Ord(Current))));
          if CurrentClass <> TLineBreak.CM then
            LastClass := CurrentClass;
        end;
      end
      else if FBreakType = kKeepAll then
        if ShouldKeepAfterKeepAll(BeforeLast, Last, Current) then
          Break;
      if Fast = kNoBreak then
        Break;
      if (NextBreak < I) or (NextBreak = 0) then
      begin
        { there is no line end before the first character }
        if I <= FStartOffset then
          Break;
        NextBreak := I - 1;
        repeat
          Following := GetIterator.Following(NextBreak - FStartOffset);
          if Following < 0 then
          begin
            NextBreak := Limit;
            Break;
          end;
          NextBreak := Following + FStartOffset;
        until not (FNoSoftHyphen and (NextBreak > 0) and (NextBreak <= Limit) and (Data[NextBreak - 1] = kSoftHyphen));
      end;
      if (I = NextBreak) and not LastIsSpace then
        Exit(I);
    until True;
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
    if (Position > 0) and IsTrail(Ord(FText[Position + 1])) and IsLead(Ord(FText[Position])) then
      Dec(Position);
  end;
  Result := Min;
end;

procedure FreePool;
var Rules: TBreakRules;
begin
  for Rules in TBreakRules do
    Pool[Rules].Free;
end;

finalization
  FreePool;
end.
