{ v8.array_sort - puts values in order, and leaves those that are equal as they were. After Chromium 150's
  v8/third_party/v8/builtins/array-sort.tq, which follows Python's listobject.c. Copyright (c) 2001-2026 Python Software
  Foundation; see licences/python.txt. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt.
  It compares the same values in the same order as V8 does, since scripts can see that. }
unit v8.array_sort;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

{ the first Count of a FIXED_ARRAY, among which undefined and holes are not. Comparator may be undefined: then they are
  compared as strings }
procedure SortValues(Values: TTagged; Count: LongInt; Comparator: TTagged);

implementation

uses
  v8.execution, v8.object_, v8.roots, v8.string_;

const
  { up to so many are put in order one after the other }
  kMaxBinaryInsertionSortLength = 16;
  { so often in a row one side must win before whole pieces are moved }
  kMinGallopWins = 7;
  kMaxMergePending = 85;

type
  { the runs, which are pieces that are in order already, are found from left to right and merged in pairs }
  TSorter = record
    Comparator: TTagged;
    { the values, and room for one side of a merge }
    Work, Temp: PTagged;
    TempArray: TTagged;
    TempLength: LongInt;
    { how sure it must be that one side wins for long. It learns this from the data }
    MinGallop: LongInt;
    Pending: LongInt;
    { the runs that are not merged yet: where they begin, how long they are, and how deep their borders lie }
    Bases, Lengths, Powers: array[0..kMaxMergePending - 1] of LongInt;
    function Less(A, B: TTagged): Boolean;
    procedure BinaryInsertionSort(Low_, Start, High_: LongInt);
    function CountAndMakeRun(Low_, High_: LongInt): LongInt;
    procedure NeedTemp(Length: LongInt);
    procedure PushRun(Base, Length: LongInt);
    procedure MergeAt(I: LongInt);
    function GallopLeft(List: PTagged; Key: TTagged; Base, Length, Hint: LongInt): LongInt;
    function GallopRight(List: PTagged; Key: TTagged; Base, Length, Hint: LongInt): LongInt;
    procedure MergeLow(BaseA, LengthA, BaseB, LengthB: LongInt);
    procedure MergeHigh(BaseA, LengthA, BaseB, LengthB: LongInt);
    procedure Sort(Length: LongInt);
  end;

{ may A come only before B? }
function TSorter.Less(A, B: TTagged): Boolean;
begin
  if Comparator = UndefinedValue then
  begin
    A := ToString(A);
    Exit(CompareStrings(A, ToString(B)) < 0);
  end;
  { the script is asked, and may do whatever it likes meanwhile }
  A := Call(Comparator, UndefinedValue, A, B);
  if IsSmi(A) then
    Result := LongInt(A) < 0
  else
    Result := ToNumberValue(A) < 0;
end;

{ up to Start the values are in order. Each further one is put in its place, which is found by halving }
procedure TSorter.BinaryInsertionSort(Low_, Start, High_: LongInt);
var
  Left, Right, Middle: LongInt;
  Pivot: TTagged;
begin
  if Start = Low_ then
    Inc(Start);
  { all in front of Start are in order, and Start grows by one each time }
  while Start < High_ do
  begin
    Left := Low_;
    Right := Start;
    Pivot := Work[Start];
    while Left < Right do
    begin
      Middle := Left + (Right - Left) shr 1;
      { only if it is really smaller, so that equal ones stay as they were }
      if Less(Pivot, Work[Middle]) then
        Right := Middle
      else
        Left := Middle + 1;
    end;
    { makes room for it }
    Move(Work[Left], Work[Left + 1], (Start - Left) * kTaggedSize);
    Work[Left] := Pivot;
    Inc(Start);
  end;
end;

{ how many from Low_ on are in order already. If each is smaller than the one before they are turned around }
function TSorter.CountAndMakeRun(Low_, High_: LongInt): LongInt;
var
  I, J: LongInt;
  IsDescending: Boolean;
  Previous, Current: TTagged;
begin
  if Low_ + 1 = High_ then
    Exit(1);
  Result := 2;
  { the first two say in which direction it goes }
  Current := Work[Low_ + 1];
  IsDescending := Less(Current, Work[Low_]);
  Previous := Current;
  for I := Low_ + 2 to High_ - 1 do
  begin
    Current := Work[I];
    { the row is broken here }
    if Less(Current, Previous) <> IsDescending then
      Break;
    Previous := Current;
    Inc(Result);
  end;
  { only strictly falling ones may be turned around: equal values would change places }
  if IsDescending then
  begin
    I := Low_;
    J := Low_ + Result - 1;
    while I < J do
    begin
      Current := Work[I];
      Work[I] := Work[J];
      Work[J] := Current;
      Inc(I);
      Dec(J);
    end;
  end;
end;

{ makes room for the shorter of two runs. The room is kept for the next merge }
procedure TSorter.NeedTemp(Length: LongInt);
begin
  if TempLength >= Length then
    Exit;
  { not too small, so that it need not grow often }
  if Length < 32 then
    Length := 32;
  TempArray := NewFixedArray(Length);
  Temp := @FixedArray(TempArray).Items;
  TempLength := Length;
end;

{ one more run waits to be merged }
procedure TSorter.PushRun(Base, Length: LongInt);
begin
  Bases[Pending] := Base;
  Lengths[Pending] := Length;
  Inc(Pending);
end;

{ merges run I with the one behind it }
procedure TSorter.MergeAt(I: LongInt);
var
  BaseA, LengthA, BaseB, LengthB, K: LongInt;
begin
  BaseA := Bases[I];
  LengthA := Lengths[I];
  BaseB := Bases[I + 1];
  LengthB := Lengths[I + 1];
  Lengths[I] := LengthA + LengthB;
  { the last one moves up, as one is gone now }
  if I = Pending - 3 then
  begin
    Bases[I + 1] := Bases[I + 2];
    Lengths[I + 1] := Lengths[I + 2];
  end;
  Dec(Pending);
  { those that are where they belong already }
  K := GallopRight(Work, Work[BaseB], BaseA, LengthA, 0);
  Inc(BaseA, K);
  Dec(LengthA, K);
  if LengthA = 0 then
    Exit;
  { what is larger than all of the left run can also stay }
  LengthB := GallopLeft(Work, Work[BaseA + LengthA - 1], BaseB, LengthB, LengthB - 1);
  if LengthB = 0 then
    Exit;
  { only the smaller one is copied away }
  if LengthA <= LengthB then
    MergeLow(BaseA, LengthA, BaseB, LengthB)
  else
    MergeHigh(BaseA, LengthA, BaseB, LengthB);
end;

{ where Key belongs, before those that are equal. It begins to look at Hint }
function TSorter.GallopLeft(List: PTagged; Key: TTagged; Base, Length, Hint: LongInt): LongInt;
var
  Last, Offset, Maximum, T: LongInt;
begin
  Last := 0;
  Offset := 1;
  { to the right in steps of 1, 3, 7 and so on, until it is passed }
  if Less(List[Base + Hint], Key) then
  begin
    Maximum := Length - Hint;
    while (Offset < Maximum) and Less(List[Base + Hint + Offset], Key) do
    begin
      Last := Offset;
      Offset := Offset shl 1 + 1;
    end;
    if Offset > Maximum then
      Offset := Maximum;
    Inc(Last, Hint);
    Inc(Offset, Hint);
  end
  else
  begin
    { or to the left in the same way }
    Maximum := Hint + 1;
    while (Offset < Maximum) and not Less(List[Base + Hint - Offset], Key) do
    begin
      Last := Offset;
      Offset := Offset shl 1 + 1;
    end;
    if Offset > Maximum then
      Offset := Maximum;
    T := Last;
    Last := Hint - Offset;
    Offset := Hint - T;
  end;
  Inc(Last);
  { between the last two steps it is found by halving }
  while Last < Offset do
  begin
    T := Last + (Offset - Last) shr 1;
    if Less(List[Base + T], Key) then
      Last := T + 1
    else
      Offset := T;
  end;
  Result := Offset;
end;

{ the same, behind those that are equal }
function TSorter.GallopRight(List: PTagged; Key: TTagged; Base, Length, Hint: LongInt): LongInt;
var
  Last, Offset, Maximum, T: LongInt;
begin
  Last := 0;
  Offset := 1;
  if Less(Key, List[Base + Hint]) then
  begin
    Maximum := Hint + 1;
    while (Offset < Maximum) and Less(Key, List[Base + Hint - Offset]) do
    begin
      Last := Offset;
      Offset := Offset shl 1 + 1;
    end;
    if Offset > Maximum then
      Offset := Maximum;
    T := Last;
    Last := Hint - Offset;
    Offset := Hint - T;
  end
  else
  begin
    Maximum := Length - Hint;
    while (Offset < Maximum) and not Less(Key, List[Base + Hint + Offset]) do
    begin
      Last := Offset;
      Offset := Offset shl 1 + 1;
    end;
    if Offset > Maximum then
      Offset := Maximum;
    Inc(Last, Hint);
    Inc(Offset, Hint);
  end;
  Inc(Last);
  { now the place is between Last and Offset, and is found by halving }
  while Last < Offset do
  begin
    T := Last + (Offset - Last) shr 1;
    if Less(Key, List[Base + T]) then
      Offset := T
    else
      Last := T + 1;
  end;
  Result := Offset;
end;

{ the left run is the shorter one. It goes from left to right }
procedure TSorter.MergeLow(BaseA, LengthA, BaseB, LengthB: LongInt);
var
  Dest, CursorTemp, CursorB, Gallop, WinsA, WinsB: LongInt;
  IsFirst: Boolean;

  { the next value of the right run goes into the result }
  procedure TakeB; inline;
  begin
    Work[Dest] := Work[CursorB];
    Inc(Dest);
    Inc(CursorB);
    Dec(LengthB);
  end;

  { the next value of the left run, which was copied to Temp }
  procedure TakeA; inline;
  begin
    Work[Dest] := Temp[CursorTemp];
    Inc(Dest);
    Inc(CursorTemp);
    Dec(LengthA);
  end;

  { either nothing is left of B, or one of A, which is the last }
  procedure Finish;
  begin
    if LengthB > 0 then
      Move(Work[CursorB], Work[Dest], LengthB * kTaggedSize);
    if LengthA > 0 then
      Move(Temp[CursorTemp], Work[Dest + LengthB], LengthA * kTaggedSize);
  end;

begin
  { the left run is copied away, as its place will be written over }
  NeedTemp(LengthA);
  Move(Work[BaseA], Temp^, LengthA * kTaggedSize);
  Dest := BaseA;
  CursorTemp := 0;
  CursorB := BaseB;
  { the first of B is known to be smaller than all of A }
  TakeB;
  if (LengthB = 0) or (LengthA = 1) then
  begin
    Finish;
    Exit;
  end;
  Gallop := MinGallop;
  { first one by one, until one side has won often enough }
  repeat
    WinsA := 0;
    WinsB := 0;
    repeat
      if Less(Work[CursorB], Temp[CursorTemp]) then
      begin
        { equal values are taken from the left first, so that their order stays }
        TakeB;
        Inc(WinsB);
        WinsA := 0;
        if LengthB = 0 then
        begin
          Finish;
          Exit;
        end;
        if WinsB >= Gallop then
          Break;
      end
      else
      begin
        TakeA;
        Inc(WinsA);
        WinsB := 0;
        if LengthA = 1 then
        begin
          Finish;
          Exit;
        end;
        if WinsA >= Gallop then
          Break;
      end;
    until False;
    { from here on whole pieces are looked for and moved at once }
    Inc(Gallop);
    IsFirst := True;
    while (WinsA >= kMinGallopWins) or (WinsB >= kMinGallopWins) or IsFirst do
    begin
      IsFirst := False;
      { as long as it is worth it, it gets easier to come back here }
      Dec(Gallop);
      if Gallop < 1 then
        Gallop := 1;
      MinGallop := Gallop;
      { so many of A come before the next of B }
      WinsA := GallopRight(Temp, Work[CursorB], CursorTemp, LengthA, 0);
      if WinsA > 0 then
      begin
        { a whole block is copied at once, without comparing each value }
        Move(Temp[CursorTemp], Work[Dest], WinsA * kTaggedSize);
        Inc(Dest, WinsA);
        Inc(CursorTemp, WinsA);
        Dec(LengthA, WinsA);
        if LengthA <= 1 then
        begin
          Finish;
          Exit;
        end;
      end;
      TakeB;
      if LengthB = 0 then
      begin
        Finish;
        Exit;
      end;
      { and so many of B before the next of A }
      WinsB := GallopLeft(Work, Temp[CursorTemp], CursorB, LengthB, 0);
      if WinsB > 0 then
      begin
        Move(Work[CursorB], Work[Dest], WinsB * kTaggedSize);
        Inc(Dest, WinsB);
        Inc(CursorB, WinsB);
        Dec(LengthB, WinsB);
        if LengthB = 0 then
        begin
          Finish;
          Exit;
        end;
      end;
      TakeA;
      if LengthA = 1 then
      begin
        Finish;
        Exit;
      end;
    end;
    { it was not worth it any more, so the next time it has to be more certain }
    Inc(Gallop);
    MinGallop := Gallop;
  until False;
end;

{ the right run is the shorter one. It goes from right to left }
procedure TSorter.MergeHigh(BaseA, LengthA, BaseB, LengthB: LongInt);
var
  Dest, CursorTemp, CursorA, Gallop, WinsA, WinsB: LongInt;
  IsFirst: Boolean;

  { the next value from the end of the left run }
  procedure TakeA; inline;
  begin
    Work[Dest] := Work[CursorA];
    Dec(Dest);
    Dec(CursorA);
    Dec(LengthA);
  end;

  { the next value from the end of the right run, which was copied to Temp }
  procedure TakeB; inline;
  begin
    Work[Dest] := Temp[CursorTemp];
    Dec(Dest);
    Dec(CursorTemp);
    Dec(LengthB);
  end;

  { either nothing is left of A, or one of B, which is the first }
  procedure Finish;
  begin
    if LengthA > 0 then
      Move(Work[CursorA - LengthA + 1], Work[Dest - LengthA + 1], LengthA * kTaggedSize);
    if LengthB > 0 then
      Move(Temp[CursorTemp - LengthB + 1], Work[Dest - LengthA - LengthB + 1], LengthB * kTaggedSize);
  end;

begin
  { the right run is copied away, and the result grows from the end to the beginning }
  NeedTemp(LengthB);
  Move(Work[BaseB], Temp^, LengthB * kTaggedSize);
  Dest := BaseB + LengthB - 1;
  CursorTemp := LengthB - 1;
  CursorA := BaseA + LengthA - 1;
  { the last of A is known to be larger than all of B }
  TakeA;
  if (LengthA = 0) or (LengthB = 1) then
  begin
    Finish;
    Exit;
  end;
  Gallop := MinGallop;
  { one by one, until one side wins so often in a row that searching is better }
  repeat
    WinsA := 0;
    WinsB := 0;
    repeat
      if Less(Temp[CursorTemp], Work[CursorA]) then
      begin
        TakeA;
        Inc(WinsA);
        WinsB := 0;
        if LengthA = 0 then
        begin
          Finish;
          Exit;
        end;
        if WinsA >= Gallop then
          Break;
      end
      else
      begin
        TakeB;
        Inc(WinsB);
        WinsA := 0;
        if LengthB = 1 then
        begin
          Finish;
          Exit;
        end;
        if WinsB >= Gallop then
          Break;
      end;
    until False;
    { now blocks are searched, as long as they are long enough to be worth it. Each round makes the next one easier to
      get }
    Inc(Gallop);
    IsFirst := True;
    while (WinsA >= kMinGallopWins) or (WinsB >= kMinGallopWins) or IsFirst do
    begin
      { success makes it easier to come back to this mode }
      IsFirst := False;
      Dec(Gallop);
      if Gallop < 1 then
        Gallop := 1;
      MinGallop := Gallop;
      { so many of A come behind the last of B }
      WinsA := LengthA - GallopRight(Work, Temp[CursorTemp], BaseA, LengthA, LengthA - 1);
      { the block moves behind all that is still to be merged }
      if WinsA > 0 then
      begin
        Dec(Dest, WinsA);
        Dec(CursorA, WinsA);
        Move(Work[CursorA + 1], Work[Dest + 1], WinsA * kTaggedSize);
        Dec(LengthA, WinsA);
        if LengthA = 0 then
        begin
          Finish;
          Exit;
        end;
      end;
      TakeB;
      if LengthB = 1 then
      begin
        Finish;
        Exit;
      end;
      { and so many of B behind the last of A }
      WinsB := LengthB - GallopLeft(Temp, Work[CursorA], 0, LengthB, LengthB - 1);
      if WinsB > 0 then
      begin
        Dec(Dest, WinsB);
        Dec(CursorTemp, WinsB);
        Move(Temp[CursorTemp + 1], Work[Dest + 1], WinsB * kTaggedSize);
        Dec(LengthB, WinsB);
        if LengthB <= 1 then
        begin
          Finish;
          Exit;
        end;
      end;
      TakeA;
      if LengthA = 0 then
      begin
        Finish;
        Exit;
      end;
    end;
    { leaving this mode makes it harder to come back }
    Inc(Gallop);
    MinGallop := Gallop;
  until False;
end;

{ how deep in the tree of merges the border between two runs is }
function NodePower(S1, N1, N2, N: Int64): LongInt;
var
  A, B: Int64;
begin
  Result := 0;
  A := 2 * S1 + N1;
  B := A + N1 + N2;
  repeat
    { one digit of both middles after the other, until they differ }
    Inc(Result);
    if A >= N then
    begin
      Dec(A, N);
      Dec(B, N);
    end
    else if B >= N then
      Exit;
    A := A shl 1;
    B := B shl 1;
  until False;
end;

{ finds runs that are in order already, makes short ones longer, and merges them. Length is how many values there
  are }
procedure TSorter.Sort(Length: LongInt);
var
  Step, Mask, Remainder, Sum, Low_, Remaining, MinRun, Run, Power, N: LongInt;
begin
  MinGallop := kMinGallopWins;
  { the shortest run worth having is worked out from the length, so that merging comes out even }
  Remaining := Length;
  Step := Length;
  Mask := 0;
  { the shortest run is chosen so that the number of runs is a power of two, or a little less }
  while Step >= 64 do
  begin
    Step := Step shr 1;
    Mask := Mask shl 1 or 1;
  end;
  Remainder := Length and Mask;
  Sum := 0;
  Low_ := 0;
  { a run at a time }
  while Remaining <> 0 do
  begin
    Inc(Sum, Remainder);
    MinRun := Step;
    if Sum >= Mask + 1 then
    begin
      Dec(Sum, Mask + 1);
      Inc(MinRun);
    end;
    Run := CountAndMakeRun(Low_, Low_ + Remaining);
    { it is too short, so some values are put into it by hand }
    if Run < MinRun then
    begin
      if MinRun > Remaining then
        MinRun := Remaining;
      BinaryInsertionSort(Low_, Low_ + Run, Low_ + MinRun);
      Run := MinRun;
    end;
    { borders that lie deeper are merged first, which keeps the lengths alike }
    if Pending > 0 then
    begin
      Power := NodePower(Bases[Pending - 1], Lengths[Pending - 1], Run, Length);
      while (Pending > 1) and (Powers[Pending - 2] > Power) do
        MergeAt(Pending - 2);
      Powers[Pending - 1] := Power;
    end;
    PushRun(Low_, Run);
    Inc(Low_, Run);
    Dec(Remaining, Run);
  end;
  { all are found. The rest is merged from the end }
  while Pending > 1 do
  begin
    N := Pending - 2;
    { the shorter neighbour is better }
    if (N > 0) and (Lengths[N - 1] < Lengths[N + 1]) then
      Dec(N);
    MergeAt(N);
  end;
end;

{ puts the first Count values of a list in order. Comparator is a function of the script, or undefined for the order
  of texts }
procedure SortValues(Values: TTagged; Count: LongInt; Comparator: TTagged);
var
  S: TSorter;
begin
  if Count < 2 then
    Exit;
  { all pointers have to be empty before the collector may see them }
  FillChar(S, SizeOf(S), 0);
  S.Comparator := Comparator;
  S.Work := @FixedArray(Values).Items;
  { for few values nothing else is worth it }
  if Count < kMaxBinaryInsertionSortLength then
    S.BinaryInsertionSort(0, 0, Count)
  else
    S.Sort(Count);
end;

end.
