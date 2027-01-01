{ blink.unicode_range_set - for which characters a font is, as unicode-range
  says. After Chromium 150's third_party/blink/renderer/platform/fonts/
  unicode_range_set.cc. Copyright (C) 2008, 2009, 2010, 2011 Apple Inc., 2013
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE. }
unit blink.unicode_range_set;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap;

type
  { both ends belong to it }
  TUnicodeRange = record
    From, To_: LongInt;
    class function Create(AFrom, ATo: LongInt): TUnicodeRange; static;
    function Contains(C: LongInt): Boolean; inline;
  end;

  TUnicodeRangeSet = class(TGarbageCollected)
  private
    { in order and with gaps between them. None: all characters }
    FRanges: TArray<TUnicodeRange>;
    function GetSize: LongInt;
    function GetRange(I: LongInt): TUnicodeRange;
  public
    constructor Create(const Ranges: TArray<TUnicodeRange> = nil);
    function Contains(C: LongInt): Boolean;
    function IntersectsWith(const Text: UnicodeString): Boolean;
    function IsEntireRange: Boolean; inline;
    function IsEqual(Other: TUnicodeRangeSet): Boolean;
    property Size: LongInt read GetSize;
    property RangeAt[I: LongInt]: TUnicodeRange read GetRange;
  end;

implementation

uses blink.string_functions;

class function TUnicodeRange.Create(AFrom, ATo: LongInt): TUnicodeRange;
begin
  Result.From := AFrom;
  Result.To_ := ATo;
end;

function TUnicodeRange.Contains(C: LongInt): Boolean;
begin
  Result := (From <= C) and (C <= To_);
end;

{ puts the ranges in order and joins those that touch }
constructor TUnicodeRangeSet.Create(const Ranges: TArray<TUnicodeRange>);
var I, J, Target: LongInt; R: TUnicodeRange;
begin
  inherited Create;
  if Ranges = nil then Exit;
  FRanges := Copy(Ranges);
  { by insertion, as a page rarely gives more than a handful }
  for I := 1 to High(FRanges) do
  begin
    R := FRanges[I];
    J := I;
    while (J > 0) and (FRanges[J - 1].From > R.From) do
    begin
      FRanges[J] := FRanges[J - 1];
      Dec(J);
    end;
    FRanges[J] := R;
  end;
  { the range that is growing }
  R := FRanges[0];
  Target := 0;
  for I := 1 to High(FRanges) do
    { it overlaps the next one, or ends right before it }
    if R.To_ + 1 >= FRanges[I].From then
    begin
      if FRanges[I].To_ > R.To_ then R.To_ := FRanges[I].To_;
    end
    else
    begin
      { there is a gap, so this one is done }
      FRanges[Target] := R;
      Inc(Target);
      R := FRanges[I];
    end;
  FRanges[Target] := R;
  SetLength(FRanges, Target + 1);
end;

function TUnicodeRangeSet.GetSize: LongInt;
begin
  Result := Length(FRanges);
end;

function TUnicodeRangeSet.GetRange(I: LongInt): TUnicodeRange;
begin
  Result := FRanges[I];
end;

{ halves the list until one range is left that could have it }
function TUnicodeRangeSet.Contains(C: LongInt): Boolean;
var Low_, High_, Middle: LongInt;
begin
  if FRanges = nil then Exit(True);
  Low_ := 0;
  High_ := High(FRanges);
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_) div 2;
    if FRanges[Middle].To_ < C then Low_ := Middle + 1 else High_ := Middle;
  end;
  Result := FRanges[Low_].Contains(C);
end;

{ whether any character of the text needs this font }
function TUnicodeRangeSet.IntersectsWith(const Text: UnicodeString): Boolean;
var I: SizeInt;
begin
  if Text = '' then Exit(False);
  if FRanges = nil then Exit(True);
  I := 1;
  while I <= Length(Text) do
    if Contains(NextCodePoint(Text, I)) then Exit(True);
  Result := False;
end;

function TUnicodeRangeSet.IsEntireRange: Boolean;
begin
  Result := FRanges = nil;
end;

{ the order is always the same, so the lists can be compared one by one }
function TUnicodeRangeSet.IsEqual(Other: TUnicodeRangeSet): Boolean;
var I: LongInt;
begin
  if Length(FRanges) <> Length(Other.FRanges) then Exit(False);
  for I := 0 to High(FRanges) do
    if (FRanges[I].From <> Other.FRanges[I].From) or (FRanges[I].To_ <> Other.FRanges[I].To_) then Exit(False);
  Result := True;
end;

end.
