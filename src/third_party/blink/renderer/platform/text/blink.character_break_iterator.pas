{ blink.character_break_iterator - what a reader takes for one character. After
  Chromium 150's third_party/blink/renderer/platform/text/
  character_break_iterator.cc. Copyright (C) 1999 Lars Knoll, 2004-2010 Apple
  Inc., 2007-2009 Torch Mobile, Inc., 2011 Google Inc.; Pascal version
  copyright (c) 2026 Andrew Christison. GNU Library General Public License 2 or
  later, see licences/lgpl-2.txt.

  What is different here:
  - Text without a character that could join another one is recognised, and not
    given to ICU; the original does it for strings of 8 bits.
  - One iterator is kept for the next time, not several. }
unit blink.character_break_iterator;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses base.strings.string_view, icu.brkiter;

const
  kTextBreakDone = -1;

type
  { the text must stay as long as it is used here }
  TCharacterBreakIterator = record
  private
    { nil: all are characters of their own }
    FIterator: TBreakIterator;
    { these are only used without FIterator }
    FLength, FOffset: LongInt;
  public
    class function Create(const Text: TStringView16): TCharacterBreakIterator; static;
    { gives the iterator back; it must be the last call }
    procedure Done;
    function Next: LongInt;
    function Current: LongInt;
    function IsBreak(Offset: LongInt): Boolean;
    function Preceding(Offset: LongInt): LongInt;
    function Following(Offset: LongInt): LongInt;
  end;

{ for the length limits of forms, and to count letters }
function NumGraphemeClusters(const Text: TStringView16): LongInt;
function LengthOfGraphemeCluster(const Text: TStringView16; Offset: LongInt = 0): LongInt;
{ for each UTF-16 unit the number of the character that it is in }
function GraphemesClusterList(const Text: TStringView16): TArray<LongInt>;

implementation

{ the one that is kept, since making one is slow }
var
  Pool: TBreakIterator;

{ All below U+0300 are by themselves, but for a carriage return with a line feed }
function IsSimple(const Text: TStringView16): Boolean;
var I: SizeInt;
begin
  for I := 0 to Text.Len - 1 do
    { the first one that can join another is U+0300 }
    if (Text.Data[I] >= #$0300) or (Text.Data[I] = #13) then
      Exit(False);
  Result := True;
end;

class function TCharacterBreakIterator.Create(const Text: TStringView16): TCharacterBreakIterator;
begin
  Result.FLength := Text.Len;
  Result.FOffset := 0;
  Result.FIterator := nil;
  { nothing more is needed for simple text }
  if IsSimple(Text) then
    Exit;
  { nobody uses it now }
  if Pool <> nil then
  begin
    Result.FIterator := Pool;
    Pool := nil;
  end
  else
    Result.FIterator := TBreakIterator.Create(TBreakRules.Character);
  Result.FIterator.SetText(Text);
end;

procedure TCharacterBreakIterator.Done;
begin
  if FIterator = nil then
    Exit;
  { there is room for one. A second one is freed }
  if Pool = nil then
    Pool := FIterator
  else
    FIterator.Free;
  FIterator := nil;
end;

function TCharacterBreakIterator.Next: LongInt;
begin
  if FIterator <> nil then
    Exit(FIterator.Next);
  { simple text: each step is one character }
  if FOffset >= FLength then
    Exit(kTextBreakDone);
  Inc(FOffset);
  Result := FOffset;
end;

function TCharacterBreakIterator.Current: LongInt;
begin
  if FIterator <> nil then
    Result := FIterator.Current
  else
    Result := FOffset;
end;

function TCharacterBreakIterator.IsBreak(Offset: LongInt): Boolean;
begin
  { between two characters of simple text there is always one }
  Result := (FIterator = nil) or FIterator.IsBoundary(Offset);
end;

function TCharacterBreakIterator.Preceding(Offset: LongInt): LongInt;
begin
  if FIterator <> nil then
    Exit(FIterator.Preceding(Offset));
  if Offset <= 0 then
    Exit(kTextBreakDone);
  Result := Offset - 1;
end;

function TCharacterBreakIterator.Following(Offset: LongInt): LongInt;
begin
  if FIterator <> nil then
    Exit(FIterator.Following(Offset));
  if Offset >= FLength then
    Exit(kTextBreakDone);
  Result := Offset + 1;
end;

function NumGraphemeClusters(const Text: TStringView16): LongInt;
var It: TCharacterBreakIterator;
begin
  { the answer is known without an iterator }
  if IsSimple(Text) then
    Exit(Text.Len);
  It := TCharacterBreakIterator.Create(Text);
  Result := 0;
  while It.Next <> kTextBreakDone do
    Inc(Result);
  It.Done;
end;

function LengthOfGraphemeCluster(const Text: TStringView16; Offset: LongInt): LongInt;
var
  It: TCharacterBreakIterator;
  Ending: LongInt;
begin
  { the end of the character at Offset }
  Assert(Offset <= Text.Len);
  { the last one goes to the end }
  Result := Text.Len - Offset;
  if Result <= 1 then
    Exit;
  It := TCharacterBreakIterator.Create(Text);
  Ending := It.Following(Offset);
  if Ending <> kTextBreakDone then
    Result := Ending - Offset;
  It.Done;
end;

function GraphemesClusterList(const Text: TStringView16): TArray<LongInt>;
var
  It: TCharacterBreakIterator;
  Ending, Count, Position: LongInt;
begin
  Result := nil;
  SetLength(Result, Text.Len);
  It := TCharacterBreakIterator.Create(Text);
  Count := 0;
  Position := 0;
  Ending := It.Next;
  { all units up to the next break have the same number }
  while Ending >= 0 do
  begin
    while Position < Ending do
    begin
      Result[Position] := Count;
      Inc(Position);
    end;
    Ending := It.Next;
    Inc(Count);
  end;
  It.Done;
end;

{ the program ends }
finalization
  Pool.Free;
end.
