{ blink.segmented_string - text that comes in pieces, as from a network, and is
  read from the front. Ported from platform/text/segmented_string.h and .cc of
  Blink, Chromium 150.0.7871.323. Copyright (C) 2004-2008 Apple Inc.; Pascal
  version copyright (c) 2026 telperion2025. GNU LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:

  - CurrentChar is #0 at the end, as there, but there are no pieces of 8 bits.
  - Lines and columns are counted from 0. }
unit blink.segmented_string;

{$mode delphi}{$H+}{$pointermath on}

interface

uses blink.vector;

type
  TSegmentedSubstring = record
  private
    FText: UnicodeString;
    FStart, FNext, FLast: PWideChar;
    FExcludeLineNumbers: Boolean;
  public
    class operator Initialize(var S: TSegmentedSubstring);
    constructor Create(const Text: UnicodeString);
    procedure Clear;
    function NumberOfCharactersConsumed: SizeInt; inline;
    function Length: SizeInt; inline;
    { the text that is left }
    function Rest: UnicodeString;
    { goes one back, if C is what is there }
    function PushIfPossible(C: WideChar): Boolean;
    { at most to the last character. How far it went }
    function Advance(Delta: SizeInt): SizeInt;
  end;

  TPrependType = (kNewInput, kUnconsume);
  TLookAheadResult = (kDidNotMatch, kDidMatch, kNotEnoughCharacters);

  TSegmentedString = record
  private
    FCurrent: TSegmentedSubstring;
    FConsumedPriorToCurrent: SizeInt;
    FConsumedPriorToLine: SizeInt;
    FCurrentLine: LongInt;
    FSubstrings: TVector<TSegmentedSubstring>;
    FClosed, FEmpty: Boolean;
    FCurrentChar: WideChar;
    procedure AppendPiece(const S: TSegmentedSubstring);
    procedure PrependPiece(const S: TSegmentedSubstring; PrependType: TPrependType);
    function AdvanceSubstring: WideChar;
    procedure UpdateLineNumber; inline;
    function LookAheadIn(const Text: UnicodeString; IgnoreCase: Boolean): TLookAheadResult;
  public
    class operator Initialize(var S: TSegmentedString);
    constructor Create(const Text: UnicodeString);
    procedure Clear;
    procedure Close;
    procedure Append(const S: TSegmentedString);
    procedure Prepend(const S: TSegmentedString; PrependType: TPrependType);
    procedure SetExcludeLineNumbers;
    function ExcludeLineNumbers: Boolean;
    { puts C back at the front }
    procedure Push(C: WideChar);
    function IsEmpty: Boolean; inline;
    function IsClosed: Boolean; inline;
    function Length: SizeInt;
    function LookAhead(const Text: UnicodeString): TLookAheadResult;
    function LookAheadIgnoringCase(const Text: UnicodeString): TLookAheadResult;
    { goes on by so many, of which so many are lines, and is then in that column }
    procedure Advance(NumChars: SizeInt; NumLines: LongInt; CurrentColumn: SizeInt); overload;
    function Advance: WideChar; overload; inline;
    function AdvanceAndUpdateLineNumber: WideChar; inline;
    function AdvancePastNonNewline: WideChar; inline;
    function AdvancePastNewlineAndUpdateLineNumber: WideChar; inline;
    function NumberOfCharactersConsumed: SizeInt; inline;
    function ToString: UnicodeString;
    function CurrentColumn: SizeInt;
    { Column is what the column is once PrologLength characters are read }
    procedure SetCurrentPosition(Line: LongInt; Column, PrologLength: SizeInt);
    property CurrentLine: LongInt read FCurrentLine;
    property CurrentChar: WideChar read FCurrentChar;
  end;
  PSegmentedString = ^TSegmentedString;

implementation

uses blink.string_functions;

{ --- TSegmentedSubstring --- }

class operator TSegmentedSubstring.Initialize(var S: TSegmentedSubstring);
begin
  S.FStart := nil;
  S.FNext := nil;
  S.FLast := nil;
  S.FExcludeLineNumbers := False;
end;

constructor TSegmentedSubstring.Create(const Text: UnicodeString);
begin
  { a text that others may still change must not be shared: strings are not }
  FText := Text;
  FExcludeLineNumbers := False;
  FStart := nil;
  FNext := nil;
  FLast := nil;
  if FText = '' then Exit;
  FStart := PWideChar(Pointer(FText));
  FNext := FStart;
  FLast := FStart + System.Length(FText) - 1;
end;

procedure TSegmentedSubstring.Clear;
begin
  FText := '';
  FStart := nil;
  FNext := nil;
  FLast := nil;
end;

function TSegmentedSubstring.NumberOfCharactersConsumed: SizeInt;
begin
  Result := FNext - FStart;
end;

function TSegmentedSubstring.Length: SizeInt;
begin
  if FLast = nil then Result := 0 else Result := FLast - FNext + 1;
end;

function TSegmentedSubstring.Rest: UnicodeString;
begin
  if FNext = FStart then Result := FText else SetString(Result, FNext, Length);
end;

function TSegmentedSubstring.PushIfPossible(C: WideChar): Boolean;
begin
  Result := (FNext <> FStart) and (FNext[-1] = C);
  if Result then Dec(FNext);
end;

function TSegmentedSubstring.Advance(Delta: SizeInt): SizeInt;
begin
  Result := Length - 1;
  if Result > Delta then Result := Delta;
  Inc(FNext, Result);
end;

{ --- TSegmentedString --- }

class operator TSegmentedString.Initialize(var S: TSegmentedString);
begin
  S.FConsumedPriorToCurrent := 0;
  S.FConsumedPriorToLine := 0;
  S.FCurrentLine := 0;
  S.FClosed := False;
  S.FEmpty := True;
  S.FCurrentChar := #0;
end;

constructor TSegmentedString.Create(const Text: UnicodeString);
begin
  FCurrent := TSegmentedSubstring.Create(Text);
  FConsumedPriorToCurrent := 0;
  FConsumedPriorToLine := 0;
  FCurrentLine := 0;
  FSubstrings.Clear;
  FClosed := False;
  FEmpty := Text = '';
  if FEmpty then FCurrentChar := #0 else FCurrentChar := Text[1];
end;

procedure TSegmentedString.Clear;
begin
  FCurrent.Clear;
  FConsumedPriorToCurrent := 0;
  FConsumedPriorToLine := 0;
  FCurrentLine := 0;
  FSubstrings.Clear;
  FClosed := False;
  FEmpty := True;
end;

procedure TSegmentedString.Close;
begin
  Assert(not FClosed);
  FClosed := True;
end;

function TSegmentedString.IsEmpty: Boolean;
begin
  Result := FEmpty;
end;

function TSegmentedString.IsClosed: Boolean;
begin
  Result := FClosed;
end;

function TSegmentedString.Length: SizeInt;
var I: SizeInt;
begin
  Result := FCurrent.Length;
  for I := 0 to FSubstrings.Size - 1 do Inc(Result, FSubstrings[I].Length);
end;

procedure TSegmentedString.SetExcludeLineNumbers;
var I: SizeInt;
begin
  FCurrent.FExcludeLineNumbers := True;
  for I := 0 to FSubstrings.Size - 1 do FSubstrings.At(I)^.FExcludeLineNumbers := True;
end;

function TSegmentedString.ExcludeLineNumbers: Boolean;
begin
  Result := FCurrent.FExcludeLineNumbers;
end;

procedure TSegmentedString.AppendPiece(const S: TSegmentedSubstring);
begin
  if S.Length = 0 then Exit;
  if FCurrent.Length = 0 then
  begin
    Inc(FConsumedPriorToCurrent, FCurrent.NumberOfCharactersConsumed);
    FCurrent := S;
    FCurrentChar := FCurrent.FNext^;
  end
  else FSubstrings.PushBack(S);
  FEmpty := False;
end;

procedure TSegmentedString.Append(const S: TSegmentedString);
var I: SizeInt;
begin
  Assert(not FClosed);
  AppendPiece(S.FCurrent);
  for I := 0 to S.FSubstrings.Size - 1 do AppendPiece(S.FSubstrings[I]);
end;

procedure TSegmentedString.PrependPiece(const S: TSegmentedSubstring; PrependType: TPrependType);
begin
  if S.Length = 0 then Exit;
  Inc(FConsumedPriorToCurrent, FCurrent.NumberOfCharactersConsumed);
  if PrependType = kUnconsume then Dec(FConsumedPriorToCurrent, S.Length);
  if FCurrent.Length > 0 then FSubstrings.PushFront(FCurrent);
  FCurrent := S;
  FCurrentChar := FCurrent.FNext^;
  FEmpty := False;
end;

procedure TSegmentedString.Prepend(const S: TSegmentedString; PrependType: TPrependType);
var I: SizeInt;
begin
  for I := S.FSubstrings.Size - 1 downto 0 do PrependPiece(S.FSubstrings[I], PrependType);
  PrependPiece(S.FCurrent, PrependType);
end;

procedure TSegmentedString.Push(C: WideChar);
begin
  { it does not work at the start of a piece, or when document.write has put
    something in front }
  if FCurrent.PushIfPossible(C) then FCurrentChar := FCurrent.FNext^
  else PrependPiece(TSegmentedSubstring.Create(C), kUnconsume);
end;

function TSegmentedString.LookAheadIn(const Text: UnicodeString; IgnoreCase: Boolean): TLookAheadResult;
var Prefix: UnicodeString; I, Len: SizeInt; Match: Boolean;
begin
  Len := System.Length(Text);
  if Len <= FCurrent.Length then SetString(Prefix, FCurrent.FNext, Len)
  else
  begin
    if Len > Length then Exit(kNotEnoughCharacters);
    Prefix := FCurrent.Rest;
    I := 0;
    while System.Length(Prefix) < Len do
    begin
      Prefix := Prefix + FSubstrings[I].Rest;
      Inc(I);
    end;
    SetLength(Prefix, Len);
  end;
  if IgnoreCase then Match := EqualIgnoringAsciiCase(Prefix, Text) else Match := Prefix = Text;
  if Match then Result := kDidMatch else Result := kDidNotMatch;
end;

function TSegmentedString.LookAhead(const Text: UnicodeString): TLookAheadResult;
begin
  Result := LookAheadIn(Text, False);
end;

function TSegmentedString.LookAheadIgnoringCase(const Text: UnicodeString): TLookAheadResult;
begin
  Result := LookAheadIn(Text, True);
end;

procedure TSegmentedString.Advance(NumChars: SizeInt; NumLines: LongInt; CurrentColumn: SizeInt);
begin
  Assert(NumChars <= Length);
  Inc(FCurrentLine, NumLines);
  while NumChars > 0 do
  begin
    Dec(NumChars, FCurrent.Advance(NumChars));
    if NumChars > 0 then
    begin
      AdvanceSubstring;
      Dec(NumChars);
    end;
  end;
  FConsumedPriorToLine := NumberOfCharactersConsumed - CurrentColumn;
  if FEmpty then FCurrentChar := #0 else FCurrentChar := FCurrent.FNext^;
end;

function TSegmentedString.Advance: WideChar;
begin
  if FCurrent.FNext < FCurrent.FLast then
  begin
    Inc(FCurrent.FNext);
    FCurrentChar := FCurrent.FNext^;
    Result := FCurrentChar;
  end
  else Result := AdvanceSubstring;
end;

function TSegmentedString.AdvanceSubstring: WideChar;
begin
  Inc(FConsumedPriorToCurrent, FCurrent.NumberOfCharactersConsumed + 1);
  if FSubstrings.IsEmpty then
  begin
    FCurrent.Clear;
    FEmpty := True;
    FCurrentChar := #0;
  end
  else
  begin
    FCurrent := FSubstrings.TakeFront;
    { characters that were read from it before now count as its own }
    Dec(FConsumedPriorToCurrent, FCurrent.NumberOfCharactersConsumed);
    FCurrentChar := FCurrent.FNext^;
  end;
  Result := FCurrentChar;
end;

procedure TSegmentedString.UpdateLineNumber;
begin
  if FCurrent.FExcludeLineNumbers then Exit;
  Inc(FCurrentLine);
  { one more, as the end of the line itself is not counted yet }
  FConsumedPriorToLine := NumberOfCharactersConsumed + 1;
end;

function TSegmentedString.AdvanceAndUpdateLineNumber: WideChar;
begin
  if FCurrentChar = #10 then UpdateLineNumber;
  Result := Advance;
end;

function TSegmentedString.AdvancePastNonNewline: WideChar;
begin
  Result := Advance;
end;

function TSegmentedString.AdvancePastNewlineAndUpdateLineNumber: WideChar;
begin
  UpdateLineNumber;
  Result := Advance;
end;

function TSegmentedString.NumberOfCharactersConsumed: SizeInt;
begin
  Result := FConsumedPriorToCurrent + FCurrent.NumberOfCharactersConsumed;
end;

function TSegmentedString.ToString: UnicodeString;
var I: SizeInt;
begin
  Result := FCurrent.Rest;
  for I := 0 to FSubstrings.Size - 1 do Result := Result + FSubstrings[I].Rest;
end;

function TSegmentedString.CurrentColumn: SizeInt;
begin
  Result := NumberOfCharactersConsumed - FConsumedPriorToLine;
end;

procedure TSegmentedString.SetCurrentPosition(Line: LongInt; Column, PrologLength: SizeInt);
begin
  FCurrentLine := Line;
  FConsumedPriorToLine := NumberOfCharactersConsumed + PrologLength - Column;
end;

end.
