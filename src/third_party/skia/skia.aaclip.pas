{ skia.aaclip - a clip of any form: for each pixel of a rectangle, how much of it may be drawn
  on. Rows are kept as runs, and equal rows only once. After src/core/SkAAClip.* of the Skia
  that is in Chromium 150. Copyright 2011 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - copies share what they hold as dynamic arrays do;
  - what builds a clip is at once the blitter that a path is drawn to;
  - there are no regions to make a clip of. }
unit skia.aaclip;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses skia.rect, skia.path, skia.blitter;

type
  TSkClipOp = (kSkClipDifference, kSkClipIntersect);

  PSkAAClip = ^TSkAAClip;
  TSkAAClip = record
  private type
    { a row goes on down to Y, counted from the top of the clip. Its runs begin at Offset: how
      many pixels, and how much of each }
    TRow = record
      Y, Offset: LongInt;
    end;
  private
    FRows: array of TRow;
    FData: array of Byte;
    procedure TrimLeftRight;
    procedure TrimTopBottom;
    { the runs that Y is in, and the last row they stand for }
    function FindRow(Y: LongInt; out LastY: LongInt): PByte;
    { the run that X is in, and how many pixels of it are left }
    function FindX(Row: PByte; X: LongInt; out Count: LongInt): PByte;
  public
    Bounds: TSkIRect;
    { a new one is empty }
    class operator Initialize(var Clip: TSkAAClip);
    function IsEmpty: Boolean; inline;
    { only for a clip that begins at 0 }
    function IsRect: Boolean;
    { all of these: False when nothing is left }
    function SetEmpty: Boolean;
    function SetRect(const R: TSkIRect): Boolean;
    function SetPath(const Path: TSkPath; const Clip: TSkIRect; AntiAlias: Boolean): Boolean;
    function Op(const Other: TSkAAClip; AOp: TSkClipOp): Boolean; overload;
    function Op(const R: TSkIRect; AOp: TSkClipOp): Boolean; overload;
    function Op(const R: TSkRect; AOp: TSkClipOp; AntiAlias: Boolean): Boolean; overload;
    procedure Translate(DX, DY: LongInt);
    { True: all of R is certainly within. False says nothing }
    function QuickContains(const R: TSkIRect): Boolean;
    function AlphaAt(X, Y: LongInt): Byte;
  end;

  { hands on only as much as the clip lets through }
  TSkAAClipBlitter = class(TSkBlitter)
  private
    FBlitter: TSkBlitter;
    FClip: PSkAAClip;
    FRuns: array of SmallInt;
    FAlphas: array of Byte;
    FGray: array of Byte;
  public
    { Clip has to stay where it is }
    constructor Create(Blitter: TSkBlitter; Clip: PSkAAClip);
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

implementation

uses skia.scan;

{ A * B / 255, rounded, without a division }
function MulDiv255Round(A, B: LongInt): Byte; inline;
var
  P: LongInt;
begin
  P := A * B + 128;
  Result := (P + P shr 8) shr 8;
end;

{ ---- going over a clip ------------------------------------------------------------- }

type
  { along a row }
  TRunIter = record
    Row: PByte;
    Left, Right, BoundsRight: LongInt;
    Done: Boolean;
    Alpha: Byte;
    { ARow may be nil: nothing there }
    procedure Init(ARow: PByte; const Bounds: TSkIRect);
    procedure Next;
  end;

procedure TRunIter.Init(ARow: PByte; const Bounds: TSkIRect);
begin
  Row := ARow;
  Left := Bounds.Left;
  BoundsRight := Bounds.Right;
  { nothing there reads as one long empty run after the clip }
  Done := ARow = nil;
  if Done then
  begin
    Right := kSkMaxS32;
    Alpha := 0;
  end
  else
  begin
    { a run is two bytes: how many pixels, and how much of them is covered }
    Right := Left + ARow[0];
    Alpha := ARow[1];
  end;
end;

{ the next run of the row }
procedure TRunIter.Next;
begin
  if Done then
    Exit;
  { the next run begins where this one ended }
  Left := Right;
  if Right = BoundsRight then
  begin
    Done := True;
    Right := kSkMaxS32;
    Alpha := 0;
  end
  else
  begin
    { two bytes for each run: how many pixels, and how much they are covered }
    Inc(Row, 2);
    Inc(Right, Row[0]);
    Alpha := Row[1];
  end;
end;

type
  { down the rows }
  TRowIter = record
    Clip: PSkAAClip;
    Index, Top, Bottom: LongInt;
    Done: Boolean;
    procedure Init(const AClip: TSkAAClip);
    function Data: PByte; inline;
    procedure Next;
  end;

{ begins at the first row }
procedure TRowIter.Init(const AClip: TSkAAClip);
begin
  Clip := @AClip;
  Index := 0;
  Done := AClip.IsEmpty;
  if Done then
  begin
    Top := kSkMaxS32;
    Bottom := kSkMaxS32;
  end
  else
  begin
    Top := AClip.Bounds.Top;
    { Y of a row is its last line, so the next row begins one below }
    Bottom := Top + AClip.FRows[0].Y + 1;
  end;
end;

{ the runs of this row, or nil after the last one }
function TRowIter.Data: PByte;
begin
  if Done then
    Exit(nil);
  Result := @Clip^.FData[Clip^.FRows[Index].Offset];
end;

{ a row can stand for several lines, so it knows its last one }
procedure TRowIter.Next;
begin
  if Done then
    Exit;
  Top := Bottom;
  Inc(Index);
  if Index >= Length(Clip^.FRows) then
  begin
    Done := True;
    Bottom := kSkMaxS32;
  end
  else
    Bottom := Clip^.Bounds.Top + Clip^.FRows[Index].Y + 1;
end;

{ ---- making a clip ----------------------------------------------------------------- }

type
  TClipBuilder = class(TSkBlitter)
  private type
    TBuiltRow = record
      Y, Width, Start: LongInt;
    end;
  private
    FBounds: TSkIRect;
    FWidth, FPrevY, FMinY, FLastY: LongInt;
    FRows: array of TBuiltRow;
    FRowCount: LongInt;
    { the runs of all rows; the last row is still growing }
    FData: array of Byte;
    FSize: LongInt;
    procedure AppendRun(Alpha: Byte; Count: LongInt);
    { the rest of the last row is empty }
    procedure FillRow;
    { ends the last row. If it is as the one before, that one goes on instead }
    procedure FlushRow;
    procedure AddRun(X, Y: LongInt; Alpha: Byte; Count: LongInt);
    { the row just added is for so many of them }
    procedure Repeated(Y, Height: LongInt);
    procedure RecordMinY(Y: LongInt); inline;
    procedure CheckForYGap(Y: LongInt);
    procedure OperateX(LastY: LongInt; var A, B: TRunIter; AOp: TSkClipOp);
  public
    constructor Create(const Bounds: TSkIRect);
    procedure Operate(const A, B: TSkAAClip; AOp: TSkClipOp);
    function Finish(var Target: TSkAAClip): Boolean;
    { as a blitter it gets what is drawn, and keeps it as a clip }
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

{ nothing is in it yet }
constructor TClipBuilder.Create(const Bounds: TSkIRect);
begin
  inherited Create;
  FBounds := Bounds;
  FWidth := Bounds.Width;
  { so that the first row is always a new one }
  FPrevY := -1;
  FMinY := kSkMaxS32;
  FLastY := kSkMinS32;
end;

{ a run has only a byte for its length, so a long one is cut into several }
procedure TClipBuilder.AppendRun(Alpha: Byte; Count: LongInt);
var
  N: LongInt;
begin
  repeat
    N := SkMin(Count, 255);
    { twice the space each time, so that it is seldom copied }
    if FSize + 2 > Length(FData) then
      SetLength(FData, Length(FData) * 2 + 256);
    { a run is at most 255 long }
    FData[FSize] := N;
    FData[FSize + 1] := Alpha;
    Inc(FSize, 2);
    Dec(Count, N);
  until Count <= 0;
end;

{ what is missing at the right side is empty }
procedure TClipBuilder.FillRow;
begin
  if FRows[FRowCount - 1].Width < FWidth then
  begin
    AppendRun(0, FWidth - FRows[FRowCount - 1].Width);
    FRows[FRowCount - 1].Width := FWidth;
  end;
end;

{ a row like the one before it is not kept twice }
procedure TClipBuilder.FlushRow;
var
  Prev, Last: ^TBuiltRow;
  Size: LongInt;
begin
  { there is none yet }
  if FRowCount = 0 then
    Exit;
  { each row reaches from the left to the right side }
  FillRow;
  if FRowCount = 1 then
    Exit;
  Prev := @FRows[FRowCount - 2];
  Last := @FRows[FRowCount - 1];
  { equal rows are kept once, which makes most clips small }
  Size := Last^.Start - Prev^.Start;
  { the same length first, then the same bytes }
  if (Size = FSize - Last^.Start)
    and (CompareByte(FData[Prev^.Start], FData[Last^.Start], Size) = 0) then
  begin
    Prev^.Y := Last^.Y;
    { the space of the last row is used again }
    FSize := Last^.Start;
    Dec(FRowCount);
  end;
end;

procedure TClipBuilder.AddRun(X, Y: LongInt; Alpha: Byte; Count: LongInt);
var
  Row: ^TBuiltRow;
begin
  { inside of here all is counted from the corner of the clip }
  Dec(X, FBounds.Left);
  Dec(Y, FBounds.Top);
  { a new line has begun }
  if Y <> FPrevY then
  begin
    FPrevY := Y;
    { the row before is complete now }
    FlushRow;
    if FRowCount = Length(FRows) then
      SetLength(FRows, FRowCount * 2 + 16);
    FRows[FRowCount].Y := Y;
    FRows[FRowCount].Width := 0;
    FRows[FRowCount].Start := FSize;
    Inc(FRowCount);
  end;
  Row := @FRows[FRowCount - 1];
  { what was skipped is empty }
  if X > Row^.Width then
  begin
    AppendRun(0, X - Row^.Width);
    Row^.Width := X;
  end;
  AppendRun(Alpha, Count);
  Inc(Row^.Width, Count);
end;

{ the row stands for several lines }
procedure TClipBuilder.Repeated(Y, Height: LongInt);
begin
  FillRow;
  { the last line of it }
  FRows[FRowCount - 1].Y := Y - FBounds.Top + Height - 1;
end;

procedure TClipBuilder.RecordMinY(Y: LongInt);
begin
  if Y < FMinY then
    FMinY := Y;
end;

{ lines that were left out are an empty row }
procedure TClipBuilder.CheckForYGap(Y: LongInt);
begin
  if (FLastY > kSkMinS32) and (Y - FLastY > 1) then
    { one row is enough for all lines in between }
    AddRun(FBounds.Left, Y - 1, 0, FWidth);
  FLastY := Y;
end;

{ all of these pixels are covered }
procedure TClipBuilder.BlitH(X, Y, Width: LongInt);
begin
  RecordMinY(Y);
  CheckForYGap(Y);
  AddRun(X, Y, 255, Width);
end;

{ pixels with smooth sides }
procedure TClipBuilder.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Count, Left, Right: LongInt;
begin
  RecordMinY(Y);
  CheckForYGap(Y);
  { one run after the other until one is 0 }
  repeat
    Count := Runs^;
    if Count <= 0 then
      Exit;
    { sides may reach a pixel too far, with next to nothing in it }
    Left := SkMax(X, FBounds.Left);
    Right := SkMin(X + Count, FBounds.Right);
    if Right > Left then
      AddRun(Left, Y, Alpha^, Right - Left);
    Inc(Runs, Count);
    Inc(Alpha, Count);
    Inc(X, Count);
  until False;
end;

{ one column }
procedure TClipBuilder.BlitV(X, Y, Height: LongInt; Alpha: Byte);
begin
  RecordMinY(Y);
  if Height = 1 then
  begin
    { lines that were left out become empty rows }
    CheckForYGap(Y);
    AddRun(X, Y, Alpha, 1);
  end
  else
  begin
    { a column over several lines is one row that is repeated }
    AddRun(X, Y, Alpha, 1);
    Repeated(Y, Height);
    FLastY := Y + Height - 1;
  end;
end;

{ all lines are alike }
procedure TClipBuilder.BlitRect(X, Y, Width, Height: LongInt);
begin
  RecordMinY(Y);
  CheckForYGap(Y);
  AddRun(X, Y, 255, Width);
  Repeated(Y, Height);
  FLastY := Y + Height - 1;
end;

{ the two sides are covered in part, all between them completely }
procedure TClipBuilder.BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte);
begin
  RecordMinY(Y);
  CheckForYGap(Y);
  { a side that is covered completely belongs to the middle }
  if LeftAlpha = 255 then
    Inc(Width)
  else
  begin
    { only a part of the left column is covered }
    if LeftAlpha > 0 then
      AddRun(X, Y, LeftAlpha, 1);
    Inc(X);
  end;
  if RightAlpha = 255 then
    Inc(Width);
  if Width > 0 then
    AddRun(X, Y, 255, Width);
  { and of the right one }
  if (RightAlpha > 0) and (RightAlpha < 255) then
    AddRun(X + Width, Y, RightAlpha, 1);
  if FRowCount > 0 then
    Repeated(Y, Height);
  FLastY := Y + Height - 1;
end;

procedure TClipBuilder.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
begin
  Assert(False, 'a clip is made of rows');
end;

{ one row of the result: both clips side by side, cut wherever one of them changes }
procedure TClipBuilder.OperateX(LastY: LongInt; var A, B: TRunIter; AOp: TSkClipOp);
var
  LeftA, RightA, LeftB, RightB, Left, Right, PrevRight: LongInt;
  AlphaA, AlphaB: Byte;
begin
  LeftA := A.Left;
  RightA := A.Right;
  LeftB := B.Left;
  RightB := B.Right;
  PrevRight := FBounds.Left;
  repeat
    { where only one of them is, the other one lets nothing through }
    AlphaA := 0;
    AlphaB := 0;
    { A begins first: up to its end, or to where B begins }
    if LeftA < LeftB then
    begin
      Left := LeftA;
      AlphaA := A.Alpha;
      if RightA <= LeftB then
        Right := RightA
      else
      begin
        LeftA := LeftB;
        Right := LeftB;
      end;
    end
    { the same with B first }
    else if LeftB < LeftA then
    begin
      Left := LeftB;
      AlphaB := B.Alpha;
      if RightB <= LeftA then
        Right := RightB
      else
      begin
        LeftB := LeftA;
        Right := LeftA;
      end;
    end
    { both begin at the same place: up to the end of the shorter one }
    else
    begin
      Left := LeftA;
      Right := SkMin(RightA, RightB);
      LeftA := Right;
      LeftB := Right;
      AlphaA := A.Alpha;
      AlphaB := B.Alpha;
    end;
    { all beyond the right side is not wanted }
    if Left >= FBounds.Right then
      Break;
    if Right > FBounds.Right then
      Right := FBounds.Right;
    if Left >= FBounds.Left then
    begin
      { taking away is letting through what the other does not }
      if AOp = kSkClipDifference then
        AlphaB := 255 - AlphaB;
      AddRun(Left, LastY, MulDiv255Round(AlphaA, AlphaB), Right - Left);
      PrevRight := Right;
    end;
    { the one that ended goes on with its next run }
    if Right = RightA then
    begin
      A.Next;
      LeftA := A.Left;
      RightA := A.Right;
    end;
    if Right = RightB then
    begin
      B.Next;
      LeftB := B.Left;
      RightB := B.Right;
    end;
  until A.Done and B.Done;
  { the rest of the row is empty }
  if PrevRight < FBounds.Right then
    AddRun(PrevRight, LastY, 0, FBounds.Right - PrevRight);
end;

{ the same as OperateX, but down the rows }
procedure TClipBuilder.Operate(const A, B: TSkAAClip; AOp: TSkClipOp);
var
  IterA, IterB: TRowIter;
  TopA, BottomA, TopB, BottomB, Top, Bottom: LongInt;
  RowA, RowB: PByte;
  RunsA, RunsB: TRunIter;
begin
  { both go down together }
  IterA.Init(A);
  IterB.Init(B);
  TopA := IterA.Top;
  BottomA := IterA.Bottom;
  TopB := IterB.Top;
  BottomB := IterB.Bottom;
  repeat
    RowA := nil;
    RowB := nil;
    { again the piece in which neither changes }
    if TopA < TopB then
    begin
      Top := TopA;
      RowA := IterA.Data;
      if BottomA <= TopB then
        Bottom := BottomA
      else
      begin
        TopA := TopB;
        Bottom := TopB;
      end;
    end
    else if TopB < TopA then
    begin
      Top := TopB;
      RowB := IterB.Data;
      if BottomB <= TopA then
        Bottom := BottomB
      else
      begin
        TopB := TopA;
        Bottom := TopA;
      end;
    end
    { both begin here }
    else
    begin
      Top := TopA;
      Bottom := SkMin(BottomA, BottomB);
      TopA := Bottom;
      TopB := Bottom;
      RowA := IterA.Data;
      RowB := IterB.Data;
    end;
    { below the bounds nothing counts }
    if Top >= FBounds.Bottom then
      Break;
    if Bottom > FBounds.Bottom then
      Bottom := FBounds.Bottom;
    { in a gap between the two there is nothing }
    if (RowA = nil) and (RowB = nil) then
      AddRun(FBounds.Left, Bottom - 1, 0, FBounds.Width)
    else if Top >= FBounds.Top then
    begin
      { one row stands for all lines from Top to Bottom }
      if RowA <> nil then
        RunsA.Init(RowA, A.Bounds)
      else
        RunsA.Init(nil, FBounds);
      if RowB <> nil then
        RunsB.Init(RowB, B.Bounds)
      else
        RunsB.Init(nil, FBounds);
      OperateX(Bottom - 1, RunsA, RunsB, AOp);
    end;
    { the ones that ended here go on }
    if Bottom = BottomA then
    begin
      IterA.Next;
      TopA := BottomA;
      BottomA := IterA.Bottom;
    end;
    if Bottom = BottomB then
    begin
      IterB.Next;
      TopB := BottomB;
      BottomB := IterB.Bottom;
    end;
  until IterA.Done and IterB.Done;
end;

function TClipBuilder.Finish(var Target: TSkAAClip): Boolean;
var
  I, AdjustY: LongInt;
begin
  { the last row is still open }
  FlushRow;
  { nothing was drawn }
  if FSize = 0 then
    Exit(Target.SetEmpty);
  AdjustY := 0;
  { the shape may start further down than expected, and then the clip does as well }
  if FMinY < kSkMaxS32 then
  begin
    AdjustY := FMinY - FBounds.Top;
    FBounds.Top := FMinY;
  end;
  Target.FRows := nil;
  Target.FData := nil;
  { the arrays are cut to what is used }
  SetLength(Target.FRows, FRowCount);
  for I := 0 to FRowCount - 1 do
  begin
    Target.FRows[I].Y := FRows[I].Y - AdjustY;
    Target.FRows[I].Offset := FRows[I].Start;
  end;
  { all bytes of all rows }
  SetLength(Target.FData, FSize);
  Move(FData[0], Target.FData[0], FSize);
  FBounds.Bottom := FBounds.Top + Target.FRows[FRowCount - 1].Y + 1;
  Target.Bounds := FBounds;
  { empty edges are taken away, so that the bounds are as small as they can be }
  Target.TrimTopBottom;
  Target.TrimLeftRight;
  Result := not Target.IsEmpty;
end;

{ ---- TSkAAClip --------------------------------------------------------------------- }

{ a clip without rows }
class operator TSkAAClip.Initialize(var Clip: TSkAAClip);
begin
  Clip.Bounds.SetEmpty;
end;

function TSkAAClip.IsEmpty: Boolean;
begin
  Result := FRows = nil;
end;

{ False, as nothing is left }
function TSkAAClip.SetEmpty: Boolean;
begin
  FRows := nil;
  FData := nil;
  Bounds.SetEmpty;
  Result := False;
end;

{ a clip that is a single rectangle }
function TSkAAClip.SetRect(const R: TSkIRect): Boolean;
var
  I, N, Width: LongInt;
begin
  if R.IsEmpty then
    Exit(SetEmpty);
  FRows := nil;
  FData := nil;
  Bounds := R;
  { one row, repeated down to the bottom }
  SetLength(FRows, 1);
  FRows[0].Y := R.Height - 1;
  FRows[0].Offset := 0;
  Width := R.Width;
  { a rectangle wider than 255 needs several runs }
  SetLength(FData, (Width + 254) div 255 * 2);
  for I := 0 to High(FData) div 2 do
  begin
    { a run can't be longer than a byte says }
    N := SkMin(Width, 255);
    FData[I * 2] := N;
    FData[I * 2 + 1] := 255;
    Dec(Width, N);
  end;
  Result := True;
end;

{ True if it could be kept as four numbers }
function TSkAAClip.IsRect: Boolean;
var
  I: LongInt;
begin
  { Bottom and not the height: so it is in Skia, and it decides how things are drawn }
  if (Length(FRows) <> 1) or (FRows[0].Y <> Bounds.Bottom - 1) then
    Exit(False);
  { all of it has to be let through }
  for I := 0 to High(FData) div 2 do
    if FData[I * 2 + 1] <> 255 then
      Exit(False);
  Result := True;
end;

{ the path is drawn, but into a clip instead of a picture }
function TSkAAClip.SetPath(const Path: TSkPath; const Clip: TSkIRect; AntiAlias: Boolean): Boolean;
var
  R: TSkIRect;
  Builder: TClipBuilder;
begin
  if Clip.IsEmpty then
    Exit(SetEmpty);
  { an inverse path is what lies outside of it }
  if SkIsInverse(Path.FillType) then
    R := Clip
  else
  begin
    R := Path.Bounds.RoundOut;
    if not R.Intersect(Clip) then
      Exit(SetEmpty);
  end;
  Builder := TClipBuilder.Create(R);
  { with smooth edges, or each pixel either in or out }
  if AntiAlias then
    SkAntiFillPath(Path.Raw(True), R, Builder, True)
  else
    SkFillPath(Path.Raw(True), R, Builder);
  Result := Builder.Finish(Self);
  Builder.Free;
end;

{ this clip and another one become one }
function TSkAAClip.Op(const Other: TSkAAClip; AOp: TSkClipOp): Boolean;
var
  R: TSkIRect;
  Builder: TClipBuilder;
begin
  if IsEmpty then
    Exit(False);
  { taking away can make it only smaller, so the bounds stay }
  R := Bounds;
  if AOp = kSkClipDifference then
  begin
    { they do not touch, so nothing is taken away }
    if Other.IsEmpty or not TSkIRect.Intersects(Bounds, Other.Bounds) then
      Exit(True);
  end
  else if Other.IsEmpty or not R.Intersect(Other.Bounds) then
    Exit(SetEmpty);
  { a new clip from both of them }
  Builder := TClipBuilder.Create(R);
  Builder.Operate(Self, Other, AOp);
  Result := Builder.Finish(Self);
  Builder.Free;
end;

function TSkAAClip.Op(const R: TSkIRect; AOp: TSkClipOp): Boolean;
var
  Pixels: TSkIRect;
  Other: TSkAAClip;
begin
  { simple cases first: most clips are rectangles }
  Pixels := Bounds;
  if not Pixels.Intersect(R) then
  begin
    { they do not touch }
    if AOp = kSkClipDifference then
      Result := not IsEmpty
    else
      Result := SetEmpty;
  end
  { all of it is within the rectangle }
  else if Pixels = Bounds then
  begin
    if AOp = kSkClipDifference then
      Result := SetEmpty
    else
      Result := not IsEmpty;
  end
  { the rectangle is all within the clip, so it is the clip now }
  else if (AOp = kSkClipIntersect) and QuickContains(Pixels) then
    Result := SetRect(Pixels)
  else
  begin
    Other.SetRect(R);
    Result := Op(Other, AOp);
  end;
end;

{ a rectangle with fractions, which has smooth edges }
function TSkAAClip.Op(const R: TSkRect; AOp: TSkClipOp; AntiAlias: Boolean): Boolean;
var
  Pixels: TSkIRect;
  Other: TSkAAClip;
begin
  { without smooth edges it is rounded to whole pixels }
  if not AntiAlias then
    Exit(Op(R.Round, AOp));
  Pixels := Bounds;
  if not Pixels.Intersect(R.RoundOut) then
  begin
    if AOp = kSkClipDifference then
      Result := not IsEmpty
    else
      Result := SetEmpty;
  end
  { the rectangle covers all of the clip }
  else if R.Contains(TSkRect.Make(Bounds)) then
  begin
    if AOp = kSkClipDifference then
      Result := SetEmpty
    else
      Result := not IsEmpty;
  end
  { only the edges of the rectangle are left }
  else if (AOp = kSkClipIntersect) and QuickContains(Pixels) then
    Result := SetPath(TSkPath.MakeRect(R), Pixels, True)
  else
  begin
    { what is taken away must be known everywhere in the clip }
    if AOp = kSkClipDifference then
      Pixels := Bounds;
    Other.SetPath(TSkPath.MakeRect(R), Pixels, True);
    Result := Op(Other, AOp);
  end;
end;

{ rows and runs are counted from the corner, so only that moves }
procedure TSkAAClip.Translate(DX, DY: LongInt);
begin
  if not IsEmpty then
    Bounds.Offset(DX, DY);
end;

{ how many pixels at both ends of a row are empty }
procedure CountZeros(Row: PByte; Width: LongInt; out Left, Right: LongInt);
var
  N: LongInt;
begin
  Left := 0;
  Right := 0;
  while (Width > 0) and (Row[1] = 0) do
  begin
    Inc(Left, Row[0]);
    Dec(Width, Row[0]);
    Inc(Row, 2);
  end;
  { all of the row is empty }
  if Width = 0 then
  begin
    Right := Left;
    Exit;
  end;
  { the last empty run counts, so a run that is not empty starts again }
  while Width > 0 do
  begin
    N := Row[0];
    if Row[1] = 0 then
      Inc(Right, N)
    else
      Right := 0;
    Dec(Width, N);
    Inc(Row, 2);
  end;
end;

{ takes them away. The result is by how much the row begins later }
function TrimRow(Row: PByte; Width, Left, Right: LongInt): LongInt;
var
  N: LongInt;
begin
  Result := 0;
  { whole runs at the start are skipped, and the last one gets shorter }
  while Left > 0 do
  begin
    N := Row[0];
    Dec(Width, N);
    if N > Left then
    begin
      Row[0] := N - Left;
      Inc(Row, 2);
      Break;
    end;
    Inc(Row, 2);
    Inc(Result, 2);
    Dec(Left, N);
  end;
  if Right = 0 then
    Exit;
  { to the end of the row and then back from there }
  while Width > 0 do
  begin
    Dec(Width, Row[0]);
    Inc(Row, 2);
  end;
  repeat
    Dec(Row, 2);
    N := Row[0];
    if N > Right then
    begin
      Row[0] := N - Right;
      Break;
    end;
    Dec(Right, N);
  until Right <= 0;
end;

{ the emptiest column at both ends is what all rows can lose }
procedure TSkAAClip.TrimLeftRight;
var
  I, Width, Left, Right, L, R: LongInt;
begin
  if IsEmpty then
    Exit;
  Width := Bounds.Width;
  Left := Width;
  Right := Width;
  { every row is looked at }
  for I := 0 to High(FRows) do
  begin
    CountZeros(@FData[FRows[I].Offset], Width, L, R);
    Left := SkMin(Left, L);
    Right := SkMin(Right, R);
    { one row that reaches to both sides is enough to stop }
    if (Left = 0) and (Right = 0) then
      Exit;
  end;
  { there is nothing in it at all }
  if Left = Width then
  begin
    SetEmpty;
    Exit;
  end;
  { all rows lose the same at both ends }
  Inc(Bounds.Left, Left);
  Dec(Bounds.Right, Right);
  for I := 0 to High(FRows) do
    Inc(FRows[I].Offset, TrimRow(@FData[FRows[I].Offset], Width, Left, Right));
end;

{ the same for whole rows }
procedure TSkAAClip.TrimTopBottom;
var
  First, Last, I, DY: LongInt;

  function IsBlank(Index: LongInt): Boolean;
  var
    Left, Right: LongInt;
  begin
    { is all of the row empty? }
    CountZeros(@FData[FRows[Index].Offset], Bounds.Width, Left, Right);
    Result := Left = Bounds.Width;
  end;

begin
  { empty rows at the top }
  First := 0;
  while (First < Length(FRows)) and IsBlank(First) do
    Inc(First);
  if First = Length(FRows) then
  begin
    SetEmpty;
    Exit;
  end;
  { and at the bottom }
  Last := High(FRows);
  while IsBlank(Last) do
    Dec(Last);
  { the rows move up in the array, and count from the new top }
  if First > 0 then
  begin
    DY := FRows[First - 1].Y + 1;
    for I := First to Last do
    begin
      FRows[I - First] := FRows[I];
      Dec(FRows[I - First].Y, DY);
    end;
    Inc(Bounds.Top, DY);
  end;
  { those that are left }
  SetLength(FRows, Last - First + 1);
  Bounds.Bottom := Bounds.Top + FRows[High(FRows)].Y + 1;
end;

{ a search by halves, since rows are sorted }
function TSkAAClip.FindRow(Y: LongInt; out LastY: LongInt): PByte;
var
  Low, High, Mid: LongInt;
begin
  { rows count from the top of the clip }
  Dec(Y, Bounds.Top);
  Low := 0;
  High := Length(FRows) - 1;
  while Low < High do
  begin
    Mid := (Low + High) shr 1;
    if FRows[Mid].Y < Y then
      Low := Mid + 1
    else
      High := Mid;
  end;
  LastY := Bounds.Top + FRows[Low].Y;
  Result := @FData[FRows[Low].Offset];
end;

{ the run that X is in, and how much of it is left }
function TSkAAClip.FindX(Row: PByte; X: LongInt; out Count: LongInt): PByte;
begin
  { along the runs until the one with X in it }
  Dec(X, Bounds.Left);
  while X >= Row[0] do
  begin
    Dec(X, Row[0]);
    Inc(Row, 2);
  end;
  Count := Row[0] - X;
  Result := Row;
end;

{ only looks at one row, which is all that rectangles need }
function TSkAAClip.QuickContains(const R: TSkIRect): Boolean;
var
  LastY, Count, Width: LongInt;
  Row: PByte;
begin
  if IsEmpty or not Bounds.Contains(R) then
    Exit(False);
  Row := FindRow(R.Top, LastY);
  { it goes on in the next row: not certain, so no }
  if LastY < R.Bottom then
    Exit(False);
  Row := FindX(Row, R.Left, Count);
  Width := R.Width;
  { to the end of R, all runs have to be full }
  while Row[1] = 255 do
  begin
    if Count >= Width then
      Exit(True);
    Dec(Width, Count);
    Inc(Row, 2);
    Count := Row[0];
  end;
  Result := False;
end;

{ how much is let through at one place }
function TSkAAClip.AlphaAt(X, Y: LongInt): Byte;
var
  LastY, Count: LongInt;
begin
  if IsEmpty or not Bounds.Contains(X, Y) then
    Exit(0);
  Result := FindX(FindRow(Y, LastY), X, Count)[1];
end;

{ ---- TSkAAClipBlitter -------------------------------------------------------------- }

constructor TSkAAClipBlitter.Create(Blitter: TSkBlitter; Clip: PSkAAClip);
begin
  inherited Create;
  FBlitter := Blitter;
  FClip := Clip;
  { one place more for the 0 at the end }
  SetLength(FRuns, Clip^.Bounds.Width + 1);
  SetLength(FAlphas, Clip^.Bounds.Width + 1);
end;

procedure TSkAAClipBlitter.BlitH(X, Y, Width: LongInt);
var
  Row: PByte;
  LastY, Count, N, At: LongInt;
begin
  Row := FClip^.FindX(FClip^.FindRow(Y, LastY), X, Count);
  { one run is enough for all of it }
  if Count >= Width then
  begin
    if Row[1] = 0 then
      Exit;
    if Row[1] = 255 then
    begin
      FBlitter.BlitH(X, Y, Width);
      Exit;
    end;
  end;
  At := 0;
  { or else it is cut where the clip changes }
  repeat
    N := SkMin(Count, Width - At);
    FRuns[At] := N;
    FAlphas[At] := Row[1];
    Inc(At, N);
    if At = Width then
      Break;
    Inc(Row, 2);
    Count := Row[0];
  until False;
  { the end of the row }
  FRuns[At] := 0;
  FBlitter.BlitAntiH(X, Y, @FAlphas[0], @FRuns[0]);
end;

{ both have runs, and the result changes where one of them does }
procedure TSkAAClipBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Row: PByte;
  LastY, RowCount, Count, N, At: LongInt;
begin
  Row := FClip^.FindX(FClip^.FindRow(Y, LastY), X, RowCount);
  At := 0;
  Count := Runs[0];
  while Count > 0 do
  begin
    { as long as neither changes }
    N := SkMin(Count, RowCount);
    FRuns[At] := N;
    { what the shape covers, of what the clip lets through }
    FAlphas[At] := MulDiv255Round(Alpha[0], Row[1]);
    Inc(At, N);
    Dec(Count, N);
    { the next run of the shape }
    if Count = 0 then
    begin
      Inc(Alpha, Runs[0]);
      Inc(Runs, Runs[0]);
      Count := Runs[0];
      if Count = 0 then
        Break;
    end;
    Dec(RowCount, N);
    { the next run of the clip }
    if RowCount = 0 then
    begin
      Inc(Row, 2);
      RowCount := Row[0];
    end;
  end;
  FRuns[At] := 0;
  { only if something of the row is left }
  if At > 0 then
    FBlitter.BlitAntiH(X, Y, @FAlphas[0], @FRuns[0]);
end;

{ both alphas count, so they are multiplied }
procedure TSkAAClipBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  Row: PByte;
  LastY, Count, N: LongInt;
  NewAlpha: Byte;
begin
  { nothing of it is cut off }
  if FClip^.QuickContains(TSkIRect.MakeLTRB(X, Y, X + 1, Y + Height)) then
  begin
    FBlitter.BlitV(X, Y, Height, Alpha);
    Exit;
  end;
  while Height > 0 do
  begin
    { down the rows of the clip, one after the other }
    Row := FClip^.FindX(FClip^.FindRow(Y, LastY), X, Count);
    N := SkMin(LastY - Y + 1, Height);
    { less than nothing need not be drawn }
    NewAlpha := MulDiv255Round(Alpha, Row[1]);
    if NewAlpha <> 0 then
      FBlitter.BlitV(X, Y, N, NewAlpha);
    Dec(Height, N);
    Y := LastY + 1;
  end;
end;

procedure TSkAAClipBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  I: LongInt;
begin
  { as a whole if nothing is cut off }
  if FClip^.QuickContains(TSkIRect.MakeLTRB(X, Y, X + Width, Y + Height)) then
    FBlitter.BlitRect(X, Y, Width, Height)
  else
    for I := Y to Y + Height - 1 do
      BlitH(X, I, Width);
end;

{ a mask is cut by the clip line by line }
procedure TSkAAClipBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
var
  RowMask: TSkMask;
  Y, X, LastY, Count: LongInt;
  Row, Src: PByte;
begin
  if FClip^.QuickContains(Clip) then
  begin
    FBlitter.BlitMask(Mask, Clip);
    Exit;
  end;
  { a row at a time, as smooth as the clip }
  if FGray = nil then
    { one line is made here and then handed on }
    SetLength(FGray, FClip^.Bounds.Width);
  RowMask.Image := @FGray[0];
  RowMask.RowBytes := Clip.Width;
  RowMask.Format := kSkMaskA8;
  for Y := Clip.Top to Clip.Bottom - 1 do
  begin
    Row := FClip^.FindX(FClip^.FindRow(Y, LastY), Clip.Left, Count);
    if Mask.Format = kSkMaskA8 then
      Src := Mask.Addr8(Clip.Left, Y)
    else
      Src := nil;
    { each pixel of the mask with the run that it is in }
    for X := Clip.Left to Clip.Right - 1 do
    begin
      { bytes are multiplied with the clip }
      if Src <> nil then
        FGray[X - Clip.Left] := MulDiv255Round(Src[X - Clip.Left], Row[1])
      { bits are either in or out }
      else if Mask.Row(Y)[(X - Mask.Bounds.Left) shr 3] shr (7 - (X - Mask.Bounds.Left) and 7) and 1 <> 0 then
        FGray[X - Clip.Left] := Row[1]
      else
        FGray[X - Clip.Left] := 0;
      { this run may end here }
      Dec(Count);
      if (Count = 0) and (X < Clip.Right - 1) then
      begin
        Inc(Row, 2);
        Count := Row[0];
      end;
    end;
    { a mask of one line }
    RowMask.Bounds := TSkIRect.MakeLTRB(Clip.Left, Y, Clip.Right, Y + 1);
    FBlitter.BlitMask(RowMask, RowMask.Bounds);
  end;
end;

end.
