{ skia.aaclip - a clip of any form: for each pixel of a rectangle, how much of it may be drawn
  on. Rows are kept as runs, and equal rows only once. After src/core/SkAAClip.* of the Skia
  that is in Chromium 150. Copyright 2011 Google Inc. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/skia.txt.

  What is different here:
  - copies share what they hold as dynamic arrays do;
  - what builds a clip is at once the blitter that a path is drawn to;
  - there are no regions to make a clip of. }
unit skia.aaclip;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}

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
  Done := ARow = nil;
  if Done then
  begin
    Right := kSkMaxS32;
    Alpha := 0;
  end
  else
  begin
    Right := Left + ARow[0];
    Alpha := ARow[1];
  end;
end;

procedure TRunIter.Next;
begin
  if Done then
    Exit;
  Left := Right;
  if Right = BoundsRight then
  begin
    Done := True;
    Right := kSkMaxS32;
    Alpha := 0;
  end
  else
  begin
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
    Bottom := Top + AClip.FRows[0].Y + 1;
  end;
end;

function TRowIter.Data: PByte;
begin
  if Done then
    Exit(nil);
  Result := @Clip^.FData[Clip^.FRows[Index].Offset];
end;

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
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

constructor TClipBuilder.Create(const Bounds: TSkIRect);
begin
  inherited Create;
  FBounds := Bounds;
  FWidth := Bounds.Width;
  FPrevY := -1;
  FMinY := kSkMaxS32;
  FLastY := kSkMinS32;
end;

procedure TClipBuilder.AppendRun(Alpha: Byte; Count: LongInt);
var
  N: LongInt;
begin
  repeat
    N := SkMin(Count, 255);
    if FSize + 2 > Length(FData) then
      SetLength(FData, Length(FData) * 2 + 256);
    FData[FSize] := N;
    FData[FSize + 1] := Alpha;
    Inc(FSize, 2);
    Dec(Count, N);
  until Count <= 0;
end;

procedure TClipBuilder.FillRow;
begin
  if FRows[FRowCount - 1].Width < FWidth then
  begin
    AppendRun(0, FWidth - FRows[FRowCount - 1].Width);
    FRows[FRowCount - 1].Width := FWidth;
  end;
end;

procedure TClipBuilder.FlushRow;
var
  Prev, Last: ^TBuiltRow;
  Size: LongInt;
begin
  if FRowCount = 0 then
    Exit;
  FillRow;
  if FRowCount = 1 then
    Exit;
  Prev := @FRows[FRowCount - 2];
  Last := @FRows[FRowCount - 1];
  Size := Last^.Start - Prev^.Start;
  if (Size = FSize - Last^.Start)
    and (CompareByte(FData[Prev^.Start], FData[Last^.Start], Size) = 0) then
  begin
    Prev^.Y := Last^.Y;
    FSize := Last^.Start;
    Dec(FRowCount);
  end;
end;

procedure TClipBuilder.AddRun(X, Y: LongInt; Alpha: Byte; Count: LongInt);
var
  Row: ^TBuiltRow;
begin
  Dec(X, FBounds.Left);
  Dec(Y, FBounds.Top);
  if Y <> FPrevY then
  begin
    FPrevY := Y;
    FlushRow;
    if FRowCount = Length(FRows) then
      SetLength(FRows, FRowCount * 2 + 16);
    FRows[FRowCount].Y := Y;
    FRows[FRowCount].Width := 0;
    FRows[FRowCount].Start := FSize;
    Inc(FRowCount);
  end;
  Row := @FRows[FRowCount - 1];
  if X > Row^.Width then
  begin
    AppendRun(0, X - Row^.Width);
    Row^.Width := X;
  end;
  AppendRun(Alpha, Count);
  Inc(Row^.Width, Count);
end;

procedure TClipBuilder.Repeated(Y, Height: LongInt);
begin
  FillRow;
  FRows[FRowCount - 1].Y := Y - FBounds.Top + Height - 1;
end;

procedure TClipBuilder.RecordMinY(Y: LongInt);
begin
  if Y < FMinY then
    FMinY := Y;
end;

procedure TClipBuilder.CheckForYGap(Y: LongInt);
begin
  if (FLastY > kSkMinS32) and (Y - FLastY > 1) then
    AddRun(FBounds.Left, Y - 1, 0, FWidth);
  FLastY := Y;
end;

procedure TClipBuilder.BlitH(X, Y, Width: LongInt);
begin
  RecordMinY(Y);
  CheckForYGap(Y);
  AddRun(X, Y, 255, Width);
end;

procedure TClipBuilder.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Count, Left, Right: LongInt;
begin
  RecordMinY(Y);
  CheckForYGap(Y);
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

procedure TClipBuilder.BlitV(X, Y, Height: LongInt; Alpha: Byte);
begin
  RecordMinY(Y);
  if Height = 1 then
  begin
    CheckForYGap(Y);
    AddRun(X, Y, Alpha, 1);
  end
  else
  begin
    AddRun(X, Y, Alpha, 1);
    Repeated(Y, Height);
    FLastY := Y + Height - 1;
  end;
end;

procedure TClipBuilder.BlitRect(X, Y, Width, Height: LongInt);
begin
  RecordMinY(Y);
  CheckForYGap(Y);
  AddRun(X, Y, 255, Width);
  Repeated(Y, Height);
  FLastY := Y + Height - 1;
end;

procedure TClipBuilder.BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte);
begin
  RecordMinY(Y);
  CheckForYGap(Y);
  if LeftAlpha = 255 then
    Inc(Width)
  else
  begin
    if LeftAlpha > 0 then
      AddRun(X, Y, LeftAlpha, 1);
    Inc(X);
  end;
  if RightAlpha = 255 then
    Inc(Width);
  if Width > 0 then
    AddRun(X, Y, 255, Width);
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
    AlphaA := 0;
    AlphaB := 0;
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
    else
    begin
      Left := LeftA;
      Right := SkMin(RightA, RightB);
      LeftA := Right;
      LeftB := Right;
      AlphaA := A.Alpha;
      AlphaB := B.Alpha;
    end;
    if Left >= FBounds.Right then
      Break;
    if Right > FBounds.Right then
      Right := FBounds.Right;
    if Left >= FBounds.Left then
    begin
      if AOp = kSkClipDifference then
        AlphaB := 255 - AlphaB;
      AddRun(Left, LastY, MulDiv255Round(AlphaA, AlphaB), Right - Left);
      PrevRight := Right;
    end;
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
  if PrevRight < FBounds.Right then
    AddRun(PrevRight, LastY, 0, FBounds.Right - PrevRight);
end;

procedure TClipBuilder.Operate(const A, B: TSkAAClip; AOp: TSkClipOp);
var
  IterA, IterB: TRowIter;
  TopA, BottomA, TopB, BottomB, Top, Bottom: LongInt;
  RowA, RowB: PByte;
  RunsA, RunsB: TRunIter;
begin
  IterA.Init(A);
  IterB.Init(B);
  TopA := IterA.Top;
  BottomA := IterA.Bottom;
  TopB := IterB.Top;
  BottomB := IterB.Bottom;
  repeat
    RowA := nil;
    RowB := nil;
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
    else
    begin
      Top := TopA;
      Bottom := SkMin(BottomA, BottomB);
      TopA := Bottom;
      TopB := Bottom;
      RowA := IterA.Data;
      RowB := IterB.Data;
    end;
    if Top >= FBounds.Bottom then
      Break;
    if Bottom > FBounds.Bottom then
      Bottom := FBounds.Bottom;
    if (RowA = nil) and (RowB = nil) then
      AddRun(FBounds.Left, Bottom - 1, 0, FBounds.Width)
    else if Top >= FBounds.Top then
    begin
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
  FlushRow;
  if FSize = 0 then
    Exit(Target.SetEmpty);
  AdjustY := 0;
  if FMinY < kSkMaxS32 then
  begin
    AdjustY := FMinY - FBounds.Top;
    FBounds.Top := FMinY;
  end;
  Target.FRows := nil;
  Target.FData := nil;
  SetLength(Target.FRows, FRowCount);
  for I := 0 to FRowCount - 1 do
  begin
    Target.FRows[I].Y := FRows[I].Y - AdjustY;
    Target.FRows[I].Offset := FRows[I].Start;
  end;
  SetLength(Target.FData, FSize);
  Move(FData[0], Target.FData[0], FSize);
  FBounds.Bottom := FBounds.Top + Target.FRows[FRowCount - 1].Y + 1;
  Target.Bounds := FBounds;
  Target.TrimTopBottom;
  Target.TrimLeftRight;
  Result := not Target.IsEmpty;
end;

{ ---- TSkAAClip --------------------------------------------------------------------- }

function TSkAAClip.IsEmpty: Boolean;
begin
  Result := FRows = nil;
end;

function TSkAAClip.SetEmpty: Boolean;
begin
  FRows := nil;
  FData := nil;
  Bounds.SetEmpty;
  Result := False;
end;

function TSkAAClip.SetRect(const R: TSkIRect): Boolean;
var
  I, N, Width: LongInt;
begin
  if R.IsEmpty then
    Exit(SetEmpty);
  FRows := nil;
  FData := nil;
  Bounds := R;
  SetLength(FRows, 1);
  FRows[0].Y := R.Height - 1;
  FRows[0].Offset := 0;
  Width := R.Width;
  SetLength(FData, (Width + 254) div 255 * 2);
  for I := 0 to High(FData) div 2 do
  begin
    N := SkMin(Width, 255);
    FData[I * 2] := N;
    FData[I * 2 + 1] := 255;
    Dec(Width, N);
  end;
  Result := True;
end;

function TSkAAClip.IsRect: Boolean;
var
  I: LongInt;
begin
  { Bottom and not the height: so it is in Skia, and it decides how things are drawn }
  if (Length(FRows) <> 1) or (FRows[0].Y <> Bounds.Bottom - 1) then
    Exit(False);
  for I := 0 to High(FData) div 2 do
    if FData[I * 2 + 1] <> 255 then
      Exit(False);
  Result := True;
end;

function TSkAAClip.SetPath(const Path: TSkPath; const Clip: TSkIRect; AntiAlias: Boolean): Boolean;
var
  R: TSkIRect;
  Builder: TClipBuilder;
begin
  if Clip.IsEmpty then
    Exit(SetEmpty);
  if SkIsInverse(Path.FillType) then
    R := Clip
  else
  begin
    R := Path.Bounds.RoundOut;
    if not R.Intersect(Clip) then
      Exit(SetEmpty);
  end;
  Builder := TClipBuilder.Create(R);
  if AntiAlias then
    SkAntiFillPath(Path.Raw(True), R, Builder, True)
  else
    SkFillPath(Path.Raw(True), R, Builder);
  Result := Builder.Finish(Self);
  Builder.Free;
end;

function TSkAAClip.Op(const Other: TSkAAClip; AOp: TSkClipOp): Boolean;
var
  R: TSkIRect;
  Builder: TClipBuilder;
begin
  if IsEmpty then
    Exit(False);
  R := Bounds;
  if AOp = kSkClipDifference then
  begin
    if Other.IsEmpty or not TSkIRect.Intersects(Bounds, Other.Bounds) then
      Exit(True);
  end
  else if Other.IsEmpty or not R.Intersect(Other.Bounds) then
    Exit(SetEmpty);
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
  Pixels := Bounds;
  if not Pixels.Intersect(R) then
  begin
    if AOp = kSkClipDifference then
      Result := not IsEmpty
    else
      Result := SetEmpty;
  end
  else if Pixels = Bounds then
  begin
    if AOp = kSkClipDifference then
      Result := SetEmpty
    else
      Result := not IsEmpty;
  end
  else if (AOp = kSkClipIntersect) and QuickContains(Pixels) then
    Result := SetRect(Pixels)
  else
  begin
    Other.SetRect(R);
    Result := Op(Other, AOp);
  end;
end;

function TSkAAClip.Op(const R: TSkRect; AOp: TSkClipOp; AntiAlias: Boolean): Boolean;
var
  Pixels: TSkIRect;
  Other: TSkAAClip;
begin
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
  else if R.Contains(TSkRect.Make(Bounds)) then
  begin
    if AOp = kSkClipDifference then
      Result := SetEmpty
    else
      Result := not IsEmpty;
  end
  else if (AOp = kSkClipIntersect) and QuickContains(Pixels) then
    Result := SetPath(TSkPath.MakeRect(R), Pixels, True)
  else
  begin
    if AOp = kSkClipDifference then
      Pixels := Bounds;
    Other.SetPath(TSkPath.MakeRect(R), Pixels, True);
    Result := Op(Other, AOp);
  end;
end;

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
  if Width = 0 then
  begin
    Right := Left;
    Exit;
  end;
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

procedure TSkAAClip.TrimLeftRight;
var
  I, Width, Left, Right, L, R: LongInt;
begin
  if IsEmpty then
    Exit;
  Width := Bounds.Width;
  Left := Width;
  Right := Width;
  for I := 0 to High(FRows) do
  begin
    CountZeros(@FData[FRows[I].Offset], Width, L, R);
    Left := SkMin(Left, L);
    Right := SkMin(Right, R);
    if (Left = 0) and (Right = 0) then
      Exit;
  end;
  if Left = Width then
  begin
    SetEmpty;
    Exit;
  end;
  Inc(Bounds.Left, Left);
  Dec(Bounds.Right, Right);
  for I := 0 to High(FRows) do
    Inc(FRows[I].Offset, TrimRow(@FData[FRows[I].Offset], Width, Left, Right));
end;

procedure TSkAAClip.TrimTopBottom;
var
  First, Last, I, DY: LongInt;

  function IsBlank(Index: LongInt): Boolean;
  var
    Left, Right: LongInt;
  begin
    CountZeros(@FData[FRows[Index].Offset], Bounds.Width, Left, Right);
    Result := Left = Bounds.Width;
  end;

begin
  First := 0;
  while (First < Length(FRows)) and IsBlank(First) do
    Inc(First);
  if First = Length(FRows) then
  begin
    SetEmpty;
    Exit;
  end;
  Last := High(FRows);
  while IsBlank(Last) do
    Dec(Last);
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
  SetLength(FRows, Last - First + 1);
  Bounds.Bottom := Bounds.Top + FRows[High(FRows)].Y + 1;
end;

function TSkAAClip.FindRow(Y: LongInt; out LastY: LongInt): PByte;
var
  Low, High, Mid: LongInt;
begin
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

function TSkAAClip.FindX(Row: PByte; X: LongInt; out Count: LongInt): PByte;
begin
  Dec(X, Bounds.Left);
  while X >= Row[0] do
  begin
    Dec(X, Row[0]);
    Inc(Row, 2);
  end;
  Count := Row[0] - X;
  Result := Row;
end;

function TSkAAClip.QuickContains(const R: TSkIRect): Boolean;
var
  LastY, Count, Width: LongInt;
  Row: PByte;
begin
  if IsEmpty or not Bounds.Contains(R) then
    Exit(False);
  Row := FindRow(R.Top, LastY);
  if LastY < R.Bottom then
    Exit(False);
  Row := FindX(Row, R.Left, Count);
  Width := R.Width;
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
  SetLength(FRuns, Clip^.Bounds.Width + 1);
  SetLength(FAlphas, Clip^.Bounds.Width + 1);
end;

procedure TSkAAClipBlitter.BlitH(X, Y, Width: LongInt);
var
  Row: PByte;
  LastY, Count, N, At: LongInt;
begin
  Row := FClip^.FindX(FClip^.FindRow(Y, LastY), X, Count);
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
  FRuns[At] := 0;
  FBlitter.BlitAntiH(X, Y, @FAlphas[0], @FRuns[0]);
end;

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
    N := SkMin(Count, RowCount);
    FRuns[At] := N;
    FAlphas[At] := MulDiv255Round(Alpha[0], Row[1]);
    Inc(At, N);
    Dec(Count, N);
    if Count = 0 then
    begin
      Inc(Alpha, Runs[0]);
      Inc(Runs, Runs[0]);
      Count := Runs[0];
      if Count = 0 then
        Break;
    end;
    Dec(RowCount, N);
    if RowCount = 0 then
    begin
      Inc(Row, 2);
      RowCount := Row[0];
    end;
  end;
  FRuns[At] := 0;
  if At > 0 then
    FBlitter.BlitAntiH(X, Y, @FAlphas[0], @FRuns[0]);
end;

procedure TSkAAClipBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  Row: PByte;
  LastY, Count, N: LongInt;
  NewAlpha: Byte;
begin
  if FClip^.QuickContains(TSkIRect.MakeLTRB(X, Y, X + 1, Y + Height)) then
  begin
    FBlitter.BlitV(X, Y, Height, Alpha);
    Exit;
  end;
  while Height > 0 do
  begin
    Row := FClip^.FindX(FClip^.FindRow(Y, LastY), X, Count);
    N := SkMin(LastY - Y + 1, Height);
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
  if FClip^.QuickContains(TSkIRect.MakeLTRB(X, Y, X + Width, Y + Height)) then
    FBlitter.BlitRect(X, Y, Width, Height)
  else
    for I := Y to Y + Height - 1 do
      BlitH(X, I, Width);
end;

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
    for X := Clip.Left to Clip.Right - 1 do
    begin
      if Src <> nil then
        FGray[X - Clip.Left] := MulDiv255Round(Src[X - Clip.Left], Row[1])
      else if Mask.Row(Y)[(X - Mask.Bounds.Left) shr 3] shr (7 - (X - Mask.Bounds.Left) and 7) and 1 <> 0 then
        FGray[X - Clip.Left] := Row[1]
      else
        FGray[X - Clip.Left] := 0;
      Dec(Count);
      if (Count = 0) and (X < Clip.Right - 1) then
      begin
        Inc(Row, 2);
        Count := Row[0];
      end;
    end;
    RowMask.Bounds := TSkIRect.MakeLTRB(Clip.Left, Y, Clip.Right, Y + 1);
    FBlitter.BlitMask(RowMask, RowMask.Bounds);
  end;
end;

end.
