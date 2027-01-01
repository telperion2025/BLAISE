{ icu.ubidi - the order in which text is written when scripts that run from
  right to left are in it: Unicode's bidirectional algorithm, UAX #9. Pascal
  version of ubidi.cpp, ubidiimp.h and ubidiln.cpp of ICU 78.3. Copyright (c)
  1999 and later Unicode, Inc.; Pascal version copyright (c) 2026 Andrew Christison.
  Unicode licence, see THIRD-PARTY.md.

  What is different here: only what Chromium uses is there. There are no
  inverse modes, marks to be put in, controls to be taken out, contexts,
  levels given by the caller, or lines. The text must stay as long as the
  object is used, as in the original.

  How it goes: each half of a surrogate pair has a class; that of the character
  is with the second one, and the first is BN, which counts for nothing. The
  explicit codes (X1 to X8) and the brackets (N0) are done in one go through the
  text; then the weak and neutral types (W1 to W7, N1, N2) and the levels (I1,
  I2) with two tables of states; then what is at the end of paragraphs (L1). If
  a text has one direction only nothing of this is done. }
unit icu.ubidi;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses base.strings.string_view, icu.uchar;

type
  UBiDiLevel = Byte;
  TBiDiDirection = (Ltr, Rtl, Mixed);

const
  { For SetPara: the level is that of the first strong character, or else 0 or 1 }
  UBIDI_DEFAULT_LTR = $FE;
  UBIDI_DEFAULT_RTL = $FF;
  UBIDI_MAX_EXPLICIT_LEVEL = 125;

type
  TBiDiLevels = array of UBiDiLevel;

  TUBiDi = class
  private type
    { classes; as TCharDirection, and with these behind them }
    TDirProp = Byte;
    TPara = record
      Limit: SizeInt;
      Level: UBiDiLevel;
    end;
    TRun = record
      LogicalStart, VisualLimit: SizeInt;
      Odd: Boolean;
    end;
    TOpening = record
      Position: SizeInt;
      { the bracket that closes it, or minus where it is }
      Match: SizeInt;
      { the last strong character before it, and what that is }
      ContextPos: SizeInt;
      ContextDir: Byte;
      { which strong classes are inside }
      Flags: LongWord;
    end;
    { brackets in one isolate }
    TIsoRun = record
      ContextPos: SizeInt;
      { where its openings are }
      Start, Limit: SizeInt;
      Level: UBiDiLevel;
      LastStrong, LastBase: TDirProp;
      ContextDir: Byte;
    end;
    { where things stood when an isolate began }
    TIsolate = record
      StartON, Start1: SizeInt;
      State, StateImp: LongInt;
    end;
    TLevState = record
      StartON, RunStart: SizeInt;
      State: LongInt;
      RunLevel: UBiDiLevel;
    end;
  private
    FText: PWideChar;
    FLength: SizeInt;
    FParaLevel: UBiDiLevel;
    FDefaultParaLevel: Boolean;
    FDirection: TBiDiDirection;
    FFlags: LongWord;
    FDirProps: array of TDirProp;
    FLevels: TBiDiLevels;
    FParas: array of TPara;
    FParaCount: SizeInt;
    FRuns: array of TRun;
    FRunCount: SizeInt;
    { behind this all is at the level of the paragraph }
    FTrailingWSStart: SizeInt;
    FIsolates: array of TIsolate;
    FIsolateCount: SizeInt;
    FOpenings: array of TOpening;
    FIsoRuns: array[0..UBIDI_MAX_EXPLICIT_LEVEL + 1] of TIsoRun;
    FIsoRunLast: SizeInt;
    procedure AddPara;
    procedure GetDirProps;
    function ParaLevelAt(Index: SizeInt): UBiDiLevel;
    procedure BracketProcessB(Level: UBiDiLevel);
    procedure BracketProcessBoundary(LastCcPos: SizeInt; ContextLevel, EmbeddingLevel: UBiDiLevel);
    procedure BracketProcessIsolate(Level: UBiDiLevel);
    procedure BracketProcessPDI;
    procedure BracketAddOpening(Match: WideChar; Position: SizeInt);
    procedure FixN0c(OpeningIndex, NewPropPosition: SizeInt; NewProp: TDirProp);
    function BracketProcessClosing(OpenIdx, Position: SizeInt): TDirProp;
    procedure BracketProcessChar(Position: SizeInt);
    function DirectionFromFlags: TBiDiDirection;
    function ResolveExplicitLevels: TBiDiDirection;
    procedure SetLevelsOutsideIsolates(Start, Limit: SizeInt; Level: UBiDiLevel);
    procedure ProcessPropertySeq(var S: TLevState; Prop: Byte; Start, Limit: SizeInt);
    procedure ResolveImplicitLevels(Start, Limit: SizeInt; Sor, Eor: Byte);
    procedure ResolveRuns;
    procedure AdjustWSLevels;
    procedure ReorderRuns(MinLevel, MaxLevel: UBiDiLevel);
    procedure GetRuns;
  public
    { ParaLevel is that of the paragraphs, or one of the UBIDI_DEFAULT_ ones }
    procedure SetPara(const Text: TStringView16; ParaLevel: UBiDiLevel);
    { that of the first one, if there are several }
    property ParaLevel: UBiDiLevel read FParaLevel;
    property Direction: TBiDiDirection read FDirection;
    property Length: SizeInt read FLength;
    function CountParagraphs: SizeInt;
    function GetLevelAt(Index: SizeInt): UBiDiLevel;
    { the part of one level that Position is in }
    procedure GetLogicalRun(Position: SizeInt; out Limit: SizeInt; out Level: UBiDiLevel);
    function CountRuns: SizeInt;
    { from left to right }
    function GetVisualRun(Index: SizeInt; out Start, Length: SizeInt): TBiDiDirection;
    { where in the text what is written there is, from left to right }
    function GetVisualMap: TArray<SizeInt>;
  end;

{ the order of things that have levels, from left to right }
function ubidi_reorderVisual(const Levels: array of UBiDiLevel): TArray<SizeInt>;
{ the direction of the first strong character; Mixed if there is none }
function ubidi_getBaseDirection(const Text: TStringView16): TBiDiDirection;

implementation

uses base.strings.utf_string_conversion_utils, icu.ucase;

const
  L = Ord(TCharDirection.LeftToRight);
  R = Ord(TCharDirection.RightToLeft);
  EN = Ord(TCharDirection.EuropeanNumber);
  ES = Ord(TCharDirection.EuropeanNumberSeparator);
  ET = Ord(TCharDirection.EuropeanNumberTerminator);
  AN = Ord(TCharDirection.ArabicNumber);
  CS = Ord(TCharDirection.CommonNumberSeparator);
  B = Ord(TCharDirection.BlockSeparator);
  S = Ord(TCharDirection.SegmentSeparator);
  WS = Ord(TCharDirection.WhiteSpaceNeutral);
  ON_ = Ord(TCharDirection.OtherNeutral);
  LRE = Ord(TCharDirection.LeftToRightEmbedding);
  LRO = Ord(TCharDirection.LeftToRightOverride);
  AL = Ord(TCharDirection.RightToLeftArabic);
  RLE = Ord(TCharDirection.RightToLeftEmbedding);
  RLO = Ord(TCharDirection.RightToLeftOverride);
  PDF = Ord(TCharDirection.PopDirectionalFormat);
  NSM = Ord(TCharDirection.DirNonSpacingMark);
  BN = Ord(TCharDirection.BoundaryNeutral);
  FSI = Ord(TCharDirection.FirstStrongIsolate);
  LRI = Ord(TCharDirection.LeftToRightIsolate);
  RLI = Ord(TCharDirection.RightToLeftIsolate);
  PDI = Ord(TCharDirection.PopDirectionalIsolate);
  { a European number behind L (W7), and one behind R }
  ENL = 23;
  ENR = 24;

  { a flag for each class that is in the text }
  FlagMultiRuns = LongWord(1) shl 31;
  MaskIso = 1 shl LRI or 1 shl RLI or 1 shl FSI or 1 shl PDI;
  MaskExplicit = 1 shl LRE or 1 shl LRO or 1 shl RLE or 1 shl RLO or 1 shl PDF;
  MaskLtr = 1 shl L or 1 shl EN or 1 shl ENL or 1 shl ENR or 1 shl AN or 1 shl LRE or 1 shl LRO or 1 shl LRI;
  MaskRtl = 1 shl R or 1 shl AL or 1 shl RLE or 1 shl RLO or 1 shl RLI;
  { what X9 takes out }
  MaskBNExplicit = 1 shl BN or MaskExplicit;
  MaskBS = 1 shl B or 1 shl S;
  MaskWS = MaskBS or 1 shl WS or MaskBNExplicit or MaskIso;
  MaskPossibleN = 1 shl ON_ or 1 shl CS or 1 shl ES or 1 shl ET or MaskWS;
  MaskEmbedding = 1 shl NSM or MaskPossibleN;

  { in a level: the classes of the characters do not matter }
  LevelOverride = $80;
  { on the stack: this began an isolate }
  Isolate = $100;

function Flag(DirProp: Byte): LongWord; inline;
begin
  { one bit for each class }
  Result := LongWord(1) shl DirProp;
end;

{ L or R, for the level }
function FlagLR(Level: LongInt): LongWord; inline;
begin
  Result := LongWord(1) shl (Level and 1);
end;

{ ---------------------------------------- paragraphs and their levels --- }

procedure TUBiDi.AddPara;
begin
  { room for more }
  if FParaCount = System.Length(FParas) then SetLength(FParas, 4 + 2 * FParaCount);
  Inc(FParaCount);
end;

{ The classes of all characters, and the levels of the paragraphs (P2, P3) }
procedure TUBiDi.GetDirProps;
type
  TState = (NotSeekingStrong, SeekingStrongForPara, SeekingStrongForFSI, LookingForPDI);
var
  I, StackLast: SizeInt; C: LongInt; DirProp, DefaultLevel: Byte; IsDefault: Boolean; State: TState;
  { where the open isolates began, and the state before each }
  IsolateStart: array[0..UBIDI_MAX_EXPLICIT_LEVEL] of SizeInt;
  PreviousState: array[0..UBIDI_MAX_EXPLICIT_LEVEL] of TState;

  procedure StartPara;
  begin
    AddPara;
    { the first strong character will say which level it has }
    if IsDefault then
    begin
      FParas[FParaCount - 1].Level := DefaultLevel;
      State := TState.SeekingStrongForPara;
    end
    else
    begin
      { the caller has said it }
      FParas[FParaCount - 1].Level := FParaLevel;
      State := TState.NotSeekingStrong;
    end;
    StackLast := -1;
  end;

  procedure Strong(Level: UBiDiLevel; IsolateClass: Byte);
  begin
    { the first strong character of the paragraph }
    if State = TState.SeekingStrongForPara then
    begin
      FParas[FParaCount - 1].Level := Level;
      State := TState.NotSeekingStrong;
    end
    { the first strong one in an isolate, which is now known to be LRI or RLI }
    else if State = TState.SeekingStrongForFSI then
    begin
      if StackLast <= UBIDI_MAX_EXPLICIT_LEVEL then
      begin
        FDirProps[IsolateStart[StackLast]] := IsolateClass;
        FFlags := FFlags or Flag(IsolateClass);
      end;
      State := TState.LookingForPDI;
    end;
  end;

begin
  IsDefault := FDefaultParaLevel;
  DefaultLevel := FParaLevel and 1;
  FParaCount := 0;
  StartPara;
  { all characters, one after the other }
  FFlags := 0;
  I := 0;
  while I < FLength do
  begin
    C := U16Next(FText, I, FLength);
    DirProp := Ord(u_charDirection(C));
    FFlags := FFlags or Flag(DirProp);
    { the class is with the last unit }
    FDirProps[I - 1] := DirProp;
    if C > $FFFF then
    begin
      FFlags := FFlags or Flag(BN);
      FDirProps[I - 2] := BN;
    end;
    case DirProp of
      L: Strong(0, LRI);
      R, AL: Strong(1, RLI);
      FSI, LRI, RLI:
      begin
        { an isolate begins: nothing in it counts for the paragraph }
        Inc(StackLast);
        if StackLast <= UBIDI_MAX_EXPLICIT_LEVEL then
        begin
          IsolateStart[StackLast] := I - 1;
          PreviousState[StackLast] := State;
        end;
        if DirProp = FSI then
        begin
          { if there is no strong character in it }
          FDirProps[I - 1] := LRI;
          State := TState.SeekingStrongForFSI;
        end
        else
          State := TState.LookingForPDI;
      end;
      PDI:
      begin
        if (State = TState.SeekingStrongForFSI) and (StackLast <= UBIDI_MAX_EXPLICIT_LEVEL) then
          FFlags := FFlags or Flag(LRI);
        { the isolate ends, and all is as it was before }
        if StackLast >= 0 then
        begin
          if StackLast <= UBIDI_MAX_EXPLICIT_LEVEL then State := PreviousState[StackLast];
          Dec(StackLast);
        end;
      end;
      B:
        { CR and LF are one }
        if not ((C = 13) and (I < FLength) and (FText[I] = #10)) then
        begin
          FParas[FParaCount - 1].Limit := I;
          if I < FLength then StartPara;
        end;
    end;
  end;
  { isolates that are still open }
  if StackLast > UBIDI_MAX_EXPLICIT_LEVEL then
  begin
    StackLast := UBIDI_MAX_EXPLICIT_LEVEL;
    State := TState.SeekingStrongForFSI;
  end;
  while StackLast >= 0 do
  begin
    { it had no strong character, so it was LRI }
    if State = TState.SeekingStrongForFSI then
    begin
      FFlags := FFlags or Flag(LRI);
      Break;
    end;
    State := PreviousState[StackLast];
    Dec(StackLast);
  end;
  { the last paragraph ends with the text }
  FParas[FParaCount - 1].Limit := FLength;
  if IsDefault then FParaLevel := FParas[0].Level;
  for I := 0 to FParaCount - 1 do FFlags := FFlags or FlagLR(FParas[I].Level);
end;

function TUBiDi.ParaLevelAt(Index: SizeInt): UBiDiLevel;
var A, Z, M: SizeInt;
begin
  if not FDefaultParaLevel or (Index < FParas[0].Limit) then Exit(FParaLevel);
  { the first whose limit is behind Index }
  A := 0;
  Z := FParaCount - 1;
  while A < Z do
  begin
    M := (A + Z) shr 1;
    if Index < FParas[M].Limit then Z := M else A := M + 1;
  end;
  Result := FParas[A].Level;
end;

function TUBiDi.CountParagraphs: SizeInt;
begin
  Result := FParaCount;
end;

{ ------------------------------------------------------ brackets (N0) --- }

procedure TUBiDi.BracketProcessB(Level: UBiDiLevel);
begin
  { a paragraph begins: no brackets, and nothing open }
  FIsoRunLast := 0;
  FIsoRuns[0].Start := 0;
  FIsoRuns[0].Limit := 0;
  FIsoRuns[0].Level := Level;
  FIsoRuns[0].LastStrong := Level and 1;
  FIsoRuns[0].LastBase := Level and 1;
  FIsoRuns[0].ContextDir := Level and 1;
  FIsoRuns[0].ContextPos := 0;
end;

{ LRE, LRO, RLE, RLO, PDF }
procedure TUBiDi.BracketProcessBoundary(LastCcPos: SizeInt; ContextLevel, EmbeddingLevel: UBiDiLevel);
begin
  { it is in an isolate, so nothing changes here }
  if Flag(FDirProps[LastCcPos]) and MaskIso <> 0 then Exit;
  { not a PDF }
  if EmbeddingLevel and not LevelOverride > ContextLevel and not LevelOverride then ContextLevel := EmbeddingLevel;
  with FIsoRuns[FIsoRunLast] do
  begin
    { the brackets that are open can no longer be closed }
    Limit := Start;
    Level := EmbeddingLevel;
    LastStrong := ContextLevel and 1;
    LastBase := ContextLevel and 1;
    ContextDir := ContextLevel and 1;
    ContextPos := LastCcPos;
  end;
end;

procedure TUBiDi.BracketProcessIsolate(Level: UBiDiLevel);
var Last: SizeInt;
begin
  { for what is around it, the isolate is a neutral character }
  FIsoRuns[FIsoRunLast].LastBase := ON_;
  Last := FIsoRuns[FIsoRunLast].Limit;
  { a list of its own, behind that of the others }
  Inc(FIsoRunLast);
  FIsoRuns[FIsoRunLast].Start := Last;
  FIsoRuns[FIsoRunLast].Limit := Last;
  FIsoRuns[FIsoRunLast].Level := Level;
  FIsoRuns[FIsoRunLast].LastStrong := Level and 1;
  FIsoRuns[FIsoRunLast].LastBase := Level and 1;
  FIsoRuns[FIsoRunLast].ContextDir := Level and 1;
  FIsoRuns[FIsoRunLast].ContextPos := 0;
end;

procedure TUBiDi.BracketProcessPDI;
begin
  { back to the brackets that were open before }
  Dec(FIsoRunLast);
  FIsoRuns[FIsoRunLast].LastBase := ON_;
end;

procedure TUBiDi.BracketAddOpening(Match: WideChar; Position: SizeInt);
var Run: ^TIsoRun; O: ^TOpening;
begin
  Run := @FIsoRuns[FIsoRunLast];
  { room for more }
  if Run.Limit >= System.Length(FOpenings) then SetLength(FOpenings, 20 + 2 * Run.Limit);
  O := @FOpenings[Run.Limit];
  { where it is, what closes it, and what is before it }
  O.Position := Position;
  O.Match := Ord(Match);
  O.ContextDir := Run.ContextDir;
  O.ContextPos := Run.ContextPos;
  O.Flags := 0;
  Inc(Run.Limit);
end;

{ A pair has got the class NewProp, which may be the context of others behind
  it that had no class of their own }
procedure TUBiDi.FixN0c(OpeningIndex, NewPropPosition: SizeInt; NewProp: TDirProp);
var K, OpeningPosition, ClosingPosition: SizeInt;
begin
  { only brackets that are behind it, and closed }
  for K := OpeningIndex + 1 to FIsoRuns[FIsoRunLast].Limit - 1 do
  begin
    { not one of those }
    if FOpenings[K].Match >= 0 then Continue;
    if NewPropPosition < FOpenings[K].ContextPos then Break;
    if NewPropPosition >= FOpenings[K].Position then Continue;
    if NewProp = FOpenings[K].ContextDir then Break;
    { both brackets of the pair get the class }
    OpeningPosition := FOpenings[K].Position;
    FDirProps[OpeningPosition] := NewProp;
    ClosingPosition := -FOpenings[K].Match;
    FDirProps[ClosingPosition] := NewProp;
    { it stays so }
    FOpenings[K].Match := 0;
    FixN0c(K, OpeningPosition, NewProp);
    FixN0c(K, ClosingPosition, NewProp);
  end;
end;

{ L or R, or ON_ if the pair stays neutral. The class of a pair with only the
  other direction inside comes from what is before it (N0c), and that may
  change as long as there is an open bracket before it:  abc[(latin) HEBREW] }
function TUBiDi.BracketProcessClosing(OpenIdx, Position: SizeInt): TDirProp;
var Run: ^TIsoRun; O: TOpening; Direction: Byte; Stable: Boolean; K: SizeInt;
begin
  Run := @FIsoRuns[FIsoRunLast];
  O := FOpenings[OpenIdx];
  { the direction of the level they are in }
  Direction := Run.Level and 1;
  Stable := True;
  { something strong of this direction is inside }
  if O.Flags and Flag(Direction) <> 0 then
    { N0b }
    Result := Direction
  else if O.Flags and (1 shl L or 1 shl R) <> 0 then
  begin
    { N0c }
    Stable := OpenIdx = Run.Start;
    if Direction <> O.ContextDir then Result := O.ContextDir else Result := Direction;
  end
  else
  begin
    { N0d; it and all inside are forgotten }
    Run.Limit := OpenIdx;
    Exit(ON_);
  end;
  { both brackets are of one class }
  FDirProps[O.Position] := Result;
  FDirProps[Position] := Result;
  FixN0c(OpenIdx, O.Position, Result);
  if Stable then
  begin
    Run.Limit := OpenIdx;
    { brackets that mean the same are there twice }
    while (Run.Limit > Run.Start) and (FOpenings[Run.Limit - 1].Position = O.Position) do Dec(Run.Limit);
    Exit;
  end;
  { it may still change: minus says that it is closed, and where }
  FOpenings[OpenIdx].Match := -Position;
  { the same bracket under its other name }
  K := OpenIdx - 1;
  while (K >= Run.Start) and (FOpenings[K].Position = O.Position) do
  begin
    FOpenings[K].Match := 0;
    Dec(K);
  end;
  { those that were not closed inside }
  for K := OpenIdx + 1 to Run.Limit - 1 do
  begin
    if FOpenings[K].Position >= Position then Break;
    if FOpenings[K].Match > 0 then FOpenings[K].Match := 0;
  end;
end;

{ Also W2 and W7, as numbers count here too }
procedure TUBiDi.BracketProcessChar(Position: SizeInt);
var
  Run: ^TIsoRun; DirProp, NewProp: TDirProp; Level: UBiDiLevel; C, Match: WideChar; I, K: SizeInt; Bit: LongWord;

  { what the brackets that follow find before them }
  procedure SetContext(Direction: Byte);
  begin
    Run.ContextDir := Direction;
    Run.ContextPos := Position;
  end;

begin
  Run := @FIsoRuns[FIsoRunLast];
  DirProp := FDirProps[Position];
  { only neutral characters can be brackets }
  if DirProp = ON_ then
  begin
    C := FText[Position];
    { does it close one of those that are open? The last one first }
    for I := Run.Limit - 1 downto Run.Start do
    begin
      if FOpenings[I].Match <> Ord(C) then Continue;
      NewProp := BracketProcessClosing(I, Position);
      if NewProp = ON_ then
      begin
        { it does not open anything }
        C := #0;
        Break;
      end;
      Run.LastBase := ON_;
      SetContext(NewProp);
      Level := FLevels[Position];
      { overridden: the bracket counts as a letter of that direction }
      if Level and LevelOverride <> 0 then
      begin
        Run.LastStrong := Level and 1;
        Bit := Flag(Level and 1);
        for K := Run.Start to I - 1 do FOpenings[K].Flags := FOpenings[K].Flags or Bit;
        FLevels[Position] := Level and not LevelOverride;
      end;
      { pairs are not overridden }
      K := FOpenings[I].Position;
      FLevels[K] := FLevels[K] and not LevelOverride;
      Exit;
    end;
    { does it open something? }
    if C <> #0 then
    begin
      Match := WideChar(u_getBidiPairedBracket(Ord(C)));
      if (Match <> C) and (u_bidiPairedBracketType(Ord(C)) = TBidiPairedBracketType.Open) then
      begin
        { these are the same: one opening for each }
        if Match = #$232A then BracketAddOpening(#$3009, Position)
        else if Match = #$3009 then BracketAddOpening(#$232A, Position);
        BracketAddOpening(Match, Position);
      end;
    end;
  end;
  Level := FLevels[Position];
  if Level and LevelOverride <> 0 then
  begin
    { X4, X5 }
    NewProp := Level and 1;
    if not (DirProp in [S, WS, ON_]) then FDirProps[Position] := NewProp;
    Run.LastBase := NewProp;
    Run.LastStrong := NewProp;
    SetContext(NewProp);
  end
  else
    case DirProp of
      L, R, AL:
      begin
        if DirProp = L then NewProp := L else NewProp := R;
        Run.LastBase := DirProp;
        Run.LastStrong := DirProp;
        SetContext(NewProp);
      end;
      EN:
      begin
        Run.LastBase := EN;
        if Run.LastStrong = L then
        begin
          { W7 }
          NewProp := L;
          FDirProps[Position] := ENL;
        end
        else
        begin
          NewProp := R;
          { W2 }
          if Run.LastStrong = AL then FDirProps[Position] := AN else FDirProps[Position] := ENR;
        end;
        SetContext(NewProp);
      end;
      AN:
      begin
        NewProp := R;
        Run.LastBase := AN;
        SetContext(R);
      end;
      NSM:
      begin
        { behind a bracket, whose class may change, it stays neutral }
        NewProp := Run.LastBase;
        if NewProp = ON_ then FDirProps[Position] := ON_;
      end;
    else
      NewProp := DirProp;
      Run.LastBase := DirProp;
    end;
  { all brackets that are open have a strong character in them now }
  if NewProp in [L, R, AL] then
  begin
    if NewProp = L then Bit := Flag(L) else Bit := Flag(R);
    for I := Run.Start to Run.Limit - 1 do
      if Position > FOpenings[I].Position then FOpenings[I].Flags := FOpenings[I].Flags or Bit;
  end;
end;

{ ------------------------------------------- the explicit levels (Xn) --- }

function TUBiDi.DirectionFromFlags: TBiDiDirection;
begin
  { neutrals next to an Arabic number may become R }
  if (FFlags and MaskRtl = 0) and ((FFlags and (1 shl AN) = 0) or (FFlags and MaskPossibleN = 0)) then
    Result := TBiDiDirection.Ltr
  else if FFlags and MaskLtr = 0 then Result := TBiDiDirection.Rtl
  else Result := TBiDiDirection.Mixed;
end;

function TUBiDi.ResolveExplicitLevels: TBiDiDirection;
var
  I, LastCcPos: SizeInt; DirProp: TDirProp; Level, EmbeddingLevel, PreviousLevel, NewLevel: UBiDiLevel;
  Stack: array[0..UBIDI_MAX_EXPLICIT_LEVEL + 1] of Word;
  StackLast, OverflowIsolates, OverflowEmbeddings, ValidIsolates: SizeInt;

  { the next level that is even, or odd }
  function NextLevel(Odd: Boolean): UBiDiLevel;
  begin
    { the override does not count }
    Result := EmbeddingLevel and not LevelOverride;
    if Odd then Result := (Result + 1) or 1 else Result := (Result + 2) and not 1;
  end;

  procedure Boundary;
  begin
    if (EmbeddingLevel xor PreviousLevel) and not LevelOverride = 0 then Exit;
    BracketProcessBoundary(LastCcPos, PreviousLevel, EmbeddingLevel);
    FFlags := FFlags or FlagMultiRuns;
  end;

  function IsCrLf: Boolean;
  begin
    Result := (FText[I] = #13) and (FText[I + 1] = #10);
  end;

begin
  { no isolate is open }
  FIsolateCount := 0;
  { the usual text goes in one direction only }
  Result := DirectionFromFlags;
  if Result <> TBiDiDirection.Mixed then Exit;
  { all begins at the level of the first paragraph }
  Level := ParaLevelAt(0);
  BracketProcessB(Level);
  if FFlags and (MaskExplicit or MaskIso) = 0 then
  begin
    { only the brackets are left }
    for I := 0 to FLength - 1 do
    begin
      FLevels[I] := Level;
      DirProp := FDirProps[I];
      if DirProp = BN then Continue;
      if DirProp <> B then BracketProcessChar(I)
      else if (I + 1 < FLength) and not IsCrLf then
      begin
        { with the level of the paragraph that ends, as in the original, though
          it is for the one that begins }
        BracketProcessB(Level);
        Level := ParaLevelAt(I + 1);
      end;
    end;
    Exit;
  end;

  { from here on it goes by the rules X1 to X8 }
  EmbeddingLevel := Level;
  PreviousLevel := Level;
  LastCcPos := 0;
  StackLast := 0;
  OverflowIsolates := 0;
  OverflowEmbeddings := 0;
  ValidIsolates := 0;
  Stack[0] := Level;
  FFlags := 0;
  { a stack of levels: each code puts one on it, or takes one off }
  for I := 0 to FLength - 1 do
  begin
    DirProp := FDirProps[I];
    case DirProp of
      LRE, RLE, LRO, RLO:
      begin
        { X2 to X5 }
        FFlags := FFlags or Flag(BN);
        FLevels[I] := PreviousLevel;
        NewLevel := NextLevel(DirProp in [RLE, RLO]);
        { too deep: it is only counted, so that its end is known }
        if (NewLevel <= UBIDI_MAX_EXPLICIT_LEVEL) and (OverflowIsolates = 0) and (OverflowEmbeddings = 0) then
        begin
          LastCcPos := I;
          EmbeddingLevel := NewLevel;
          if DirProp in [LRO, RLO] then EmbeddingLevel := EmbeddingLevel or LevelOverride;
          Inc(StackLast);
          Stack[StackLast] := EmbeddingLevel;
        end
        { those in an isolate that is too deep do not matter }
        else if OverflowIsolates = 0 then Inc(OverflowEmbeddings);
      end;
      PDF:
      begin
        { X7 }
        FFlags := FFlags or Flag(BN);
        FLevels[I] := PreviousLevel;
        { it belongs to an isolate that was too deep }
        if OverflowIsolates > 0 then Continue;
        if OverflowEmbeddings > 0 then
        begin
          Dec(OverflowEmbeddings);
          Continue;
        end;
        { back to the level before, but never out of an isolate }
        if (StackLast > 0) and (Stack[StackLast] < Isolate) then
        begin
          LastCcPos := I;
          Dec(StackLast);
          EmbeddingLevel := Byte(Stack[StackLast]);
        end;
      end;
      LRI, RLI:
      begin
        FFlags := FFlags or Flag(ON_) or FlagLR(EmbeddingLevel);
        FLevels[I] := EmbeddingLevel and not LevelOverride;
        Boundary;
        PreviousLevel := EmbeddingLevel;
        { X5a, X5b }
        NewLevel := NextLevel(DirProp = RLI);
        if (NewLevel <= UBIDI_MAX_EXPLICIT_LEVEL) and (OverflowIsolates = 0) and (OverflowEmbeddings = 0) then
        begin
          FFlags := FFlags or Flag(DirProp);
          LastCcPos := I;
          Inc(ValidIsolates);
          if ValidIsolates > FIsolateCount then FIsolateCount := ValidIsolates;
          EmbeddingLevel := NewLevel;
          Inc(StackLast);
          Stack[StackLast] := EmbeddingLevel + Isolate;
          BracketProcessIsolate(EmbeddingLevel);
        end
        else
        begin
          { as white space, for AdjustWSLevels }
          FDirProps[I] := WS;
          Inc(OverflowIsolates);
        end;
      end;
      PDI:
      begin
        Boundary;
        { X6a }
        if OverflowIsolates > 0 then
        begin
          Dec(OverflowIsolates);
          FDirProps[I] := WS;
        end
        else if ValidIsolates > 0 then
        begin
          FFlags := FFlags or Flag(PDI);
          LastCcPos := I;
          OverflowEmbeddings := 0;
          { the embeddings inside, and the isolate }
          while Stack[StackLast] < Isolate do Dec(StackLast);
          Dec(StackLast);
          Dec(ValidIsolates);
          BracketProcessPDI;
        end
        { it ends nothing }
        else
          FDirProps[I] := WS;
        EmbeddingLevel := Byte(Stack[StackLast]);
        FFlags := FFlags or Flag(ON_) or FlagLR(EmbeddingLevel);
        PreviousLevel := EmbeddingLevel;
        FLevels[I] := EmbeddingLevel and not LevelOverride;
      end;
      B:
      begin
        FFlags := FFlags or Flag(B);
        FLevels[I] := ParaLevelAt(I);
        { the next paragraph begins from nothing }
        if (I + 1 < FLength) and not IsCrLf then
        begin
          OverflowEmbeddings := 0;
          OverflowIsolates := 0;
          ValidIsolates := 0;
          StackLast := 0;
          EmbeddingLevel := ParaLevelAt(I + 1);
          PreviousLevel := EmbeddingLevel;
          Stack[0] := EmbeddingLevel;
          BracketProcessB(EmbeddingLevel);
        end;
      end;
      BN:
      begin
        { its level comes in AdjustWSLevels }
        FLevels[I] := PreviousLevel;
        FFlags := FFlags or Flag(BN);
      end;
    else
      if (EmbeddingLevel xor PreviousLevel) and not LevelOverride <> 0 then
      begin
        Boundary;
        { as if there were an LRO, RLO, LRE or RLE }
        if EmbeddingLevel and LevelOverride <> 0 then
          FFlags := FFlags or (LongWord(1) shl LRO) shl ((EmbeddingLevel and 1) * (RLO - LRO))
        else
          FFlags := FFlags or (LongWord(1) shl LRE) shl ((EmbeddingLevel and 1) * (RLE - LRE));
      end;
      PreviousLevel := EmbeddingLevel;
      FLevels[I] := EmbeddingLevel;
      BracketProcessChar(I);
      FFlags := FFlags or Flag(FDirProps[I]);
    end;
  end;
  { the level of the paragraph, for what is moved to it }
  if FFlags and MaskEmbedding <> 0 then FFlags := FFlags or FlagLR(FParaLevel);
  { the codes may have changed the direction }
  Result := DirectionFromFlags;
end;

{ -------------------------------- weak and neutral types, and levels --- }

const
  { the classes that are left behind ImpTabProps }
  PropR = 1;
  PropON = 4;

  { which column of ImpTabProps }
  GroupProp: array[L..ENR] of Byte = (0, 1, 2, 7, 8, 3, 9, 6, 5, 4, 4, 10, 10, 12, 10, 10, 10, 11, 10, 4, 4, 4, 4, 13,
    14);

  { Each cell is an action and the next state in two digits. 1 processes the
    sequence and begins another; 2 begins a second one; 3 processes both and
    begins another; 4 processes the first, and the second becomes the first.
    The last column is what the sequence is }
  ImpTabProps: array[0..23, 0..15] of Word = (
    {                      L     R    EN    AN    ON     S     B    ES    ET    CS    BN   NSM    AL   ENL   ENR   Res }
    { 0 Init        }  (   1,    2,    4,    5,    7,   $f,  $11,    7,    9,    7,    0,    7,    3,  $12,  $15,    4),
    { 1 L           }  (   1, $102, $104, $105, $107, $10f, $111, $107, $109, $107,    1,    1, $103, $112, $115,    0),
    { 2 R           }  ($101,    2, $104, $105, $107, $10f, $111, $107, $109, $107,    2,    2, $103, $112, $115,    1),
    { 3 AL          }  ($101, $102, $106, $106, $108, $110, $111, $108, $108, $108,    3,    3,    3, $112, $115,    1),
    { 4 EN          }  ($101, $102,    4, $105, $107, $10f, $111, $20a,   $b, $20a,    4,    4, $103,  $12,  $15,    2),
    { 5 AN          }  ($101, $102, $104,    5, $107, $10f, $111, $107, $109, $20c,    5,    5, $103, $112, $115,    3),
    { 6 AL:EN/AN    }  ($101, $102,    6,    6, $108, $110, $111, $108, $108, $20d,    6,    6, $103,  $12,  $15,    3),
    { 7 ON          }  ($101, $102, $104, $105,    7, $10f, $111,    7, $20e,    7,    7,    7, $103, $112, $115,    4),
    { 8 AL:ON       }  ($101, $102, $106, $106,    8, $110, $111,    8,    8,    8,    8,    8, $103, $112, $115,    4),
    { 9 ET          }  ($101, $102,    4, $105,    7, $10f, $111,    7,    9,    7,    9,    9, $103,  $12,  $15,    4),
    { 10 EN+ES/CS   }  ($301, $302,    4, $305, $407, $30f, $311, $407, $40e, $407,   $a, $407, $303,  $12,  $15,    2),
    { 11 EN+ET      }  ($101, $102,    4, $105, $107, $10f, $111, $107,   $b, $107,   $b,   $b, $103,  $12,  $15,    2),
    { 12 AN+CS      }  ($301, $302, $304,    5, $407, $30f, $311, $407, $40e, $407,   $c, $407, $303, $312, $315,    3),
    { 13 AL:EN/AN+CS }  ($301, $302,    6,    6, $408, $310, $311, $408, $408, $408,   $d, $408, $303,  $12,  $15,
      3),
    { 14 ON+ET      }  ($101, $102, $404, $105,    7, $10f, $111,    7,   $e,    7,   $e,   $e, $103, $412, $415,    4),
    { 15 S          }  ($101, $102, $104, $105, $107,   $f, $111, $107, $109, $107,   $f, $107, $103, $112, $115,    5),
    { 16 AL:S       }  ($101, $102, $106, $106, $108,  $10, $111, $108, $108, $108,  $10, $108, $103, $112, $115,    5),
    { 17 B          }  ($101, $102, $104, $105, $107, $10f,  $11, $107, $109, $107,  $11, $107, $103, $112, $115,    6),
    { 18 ENL        }  ($101, $102,  $12, $105, $107, $10f, $111, $213,  $14, $213,  $12,  $12, $103,  $12,  $15,    0),
    { 19 ENL+ES/CS  }  ($301, $302,  $12, $305, $407, $30f, $311, $407, $40e, $407,  $13, $407, $303,  $12,  $15,    0),
    { 20 ENL+ET     }  ($101, $102,  $12, $105, $107, $10f, $111, $107,  $14, $107,  $14,  $14, $103,  $12,  $15,    0),
    { 21 ENR        }  ($101, $102,  $15, $105, $107, $10f, $111, $216,  $17, $216,  $15,  $15, $103,  $12,  $15,    3),
    { 22 ENR+ES/CS  }  ($301, $302,  $15, $305, $407, $30f, $311, $407, $40e, $407,  $16, $407, $303,  $12,  $15,    3),
    { 23 ENR+ET     }  ($101, $102,  $15, $105, $107, $10f, $111, $107,  $17, $107,  $17,  $17, $103,  $12,  $15,
      3));

  { The same in one digit each, for even and odd levels, with what comes to the
    level. Action 1 begins a sequence whose level depends on what follows; 2
    gives it that of the present one, 3 gives it the level + 1 }
  ImpTabLevels: array[0..1, 0..5, 0..7] of Byte = ((
    {               L   R    EN   AN   ON   S    B  Res }
    { 0 init     } (0, 1,   0,   2,   0,   0,   0, 0),
    { 1 R        } (0, 1,   3,   3,   $14, $14, 0, 1),
    { 2 AN       } (0, 1,   0,   2,   $15, $15, 0, 2),
    { 3 R+EN/AN  } (0, 1,   3,   3,   $14, $14, 0, 2),
    { 4 R+ON     } (0, $21, $33, $33, 4,   4,   0, 0),
    { 5 AN+ON    } (0, $21, 0,   $32, 5,   5,   0, 0)), (
    { 0 init     } (1, 0,   2,   2,   0,   0,   0, 0),
    { 1 L        } (1, 0,   1,   3,   $14, $14, 0, 1),
    { 2 EN/AN    } (1, 0,   2,   2,   0,   0,   0, 1),
    { 3 L+AN     } (1, 0,   1,   3,   5,   5,   0, 1),
    { 4 L+ON     } ($21, 0, $21, 3,   4,   4,   0, 0),
    { 5 L+AN+ON  } (1, 0,   1,   3,   5,   5,   0, 0)));

{ what is in an isolate has got its levels already }
procedure TUBiDi.SetLevelsOutsideIsolates(Start, Limit: SizeInt; Level: UBiDiLevel);
var K, Inside: SizeInt;
begin
  Inside := 0;
  for K := Start to Limit - 1 do
  begin
    { the end of an isolate counts as outside, and so does its beginning }
    if FDirProps[K] = PDI then Dec(Inside);
    if Inside = 0 then FLevels[K] := Level;
    if FDirProps[K] in [LRI, RLI] then Inc(Inside);
  end;
end;

procedure TUBiDi.ProcessPropertySeq(var S: TLevState; Prop: Byte; Start, Limit: SizeInt);
var Start0, K: SizeInt; Cell, AddLevel: Byte; Level: UBiDiLevel;
begin
  Start0 := Start;
  { the cell for this state and this class }
  Cell := ImpTabLevels[S.RunLevel and 1, S.State, Prop];
  S.State := Cell and 15;
  AddLevel := ImpTabLevels[S.RunLevel and 1, S.State, 7];
  { what waited gets its level now, or begins to wait }
  case Cell shr 4 of
    1: S.StartON := Start0;
    2: Start := S.StartON;
    3: SetLevelsOutsideIsolates(S.StartON, Start0, S.RunLevel + 1);
  end;
  { the level is right already }
  if (AddLevel = 0) and (Start >= Start0) then Exit;
  Level := S.RunLevel + AddLevel;
  if Start < S.RunStart then SetLevelsOutsideIsolates(Start, Limit, Level)
  else for K := Start to Limit - 1 do FLevels[K] := Level;
end;

{ Sor and Eor are what is before the run and behind it }
procedure TUBiDi.ResolveImplicitLevels(Start, Limit: SizeInt; Sor, Eor: Byte);
var S: TLevState; I, Start1, Start2, Last: SizeInt; State, OldState, Action: LongInt; Cell: Word; Group, Res: Byte;
begin
  { the run, and its level }
  S.RunStart := Start;
  S.RunLevel := FLevels[Start];
  if (FDirProps[Start] = PDI) and (FIsolateCount >= 0) then
  begin
    { go on where the isolate began }
    S.StartON := FIsolates[FIsolateCount].StartON;
    S.State := FIsolates[FIsolateCount].State;
    Start1 := FIsolates[FIsolateCount].Start1;
    State := FIsolates[FIsolateCount].StateImp;
    Dec(FIsolateCount);
  end
  else
  begin
    { nothing waits, and what is before the run counts as the first thing }
    S.StartON := -1;
    S.State := 0;
    Start1 := Start;
    if FDirProps[Start] = NSM then State := 1 + Sor else State := 0;
    ProcessPropertySeq(S, Sor, Start, Start);
  end;
  { where the second sequence begins }
  Start2 := Start;
  { the last one that counts }
  Last := Limit - 1;
  while (Last > Start) and (Flag(FDirProps[Last]) and MaskBNExplicit <> 0) do Dec(Last);

  for I := Start to Limit do
  begin
    if I = Limit then
    begin
      { what is behind it will tell }
      if FDirProps[Last] in [LRI, RLI] then Break;
      Group := Eor;
    end
    else
    begin
      if FDirProps[I] = B then FIsolateCount := -1;
      Group := GroupProp[FDirProps[I]];
    end;
    { from one state to the next, and what is to be done on the way }
    OldState := State;
    Cell := ImpTabProps[OldState, Group];
    State := Cell and 255;
    Action := Cell shr 8;
    { at the end the last sequence is processed in any case }
    if (I = Limit) and (Action = 0) then Action := 1;
    if Action = 0 then Continue;
    { what the sequence is that ends here }
    Res := ImpTabProps[OldState, 15];
    case Action of
      1:
      begin
        ProcessPropertySeq(S, Res, Start1, I);
        Start1 := I;
      end;
      2: Start2 := I;
      3:
      begin
        ProcessPropertySeq(S, Res, Start1, Start2);
        ProcessPropertySeq(S, PropON, Start2, I);
        Start1 := I;
      end;
      4:
      begin
        ProcessPropertySeq(S, Res, Start1, Start2);
        Start1 := Start2;
        Start2 := I;
      end;
    end;
  end;

  { an isolate is open: it goes on from here behind its end }
  if (FDirProps[Last] in [LRI, RLI]) and (Limit < FLength) then
  begin
    Inc(FIsolateCount);
    FIsolates[FIsolateCount].StateImp := State;
    FIsolates[FIsolateCount].State := S.State;
    FIsolates[FIsolateCount].Start1 := Start1;
    FIsolates[FIsolateCount].StartON := S.StartON;
  end
  else
    ProcessPropertySeq(S, Eor, Limit, Limit);
end;

{ Each stretch of one level on its own (X10) }
procedure TUBiDi.ResolveRuns;
var Start, Limit: SizeInt; Level, NextLevel: UBiDiLevel; Sor, Eor: Byte;
begin
  { one level only: all in one go }
  if (FParaCount <= 1) and (FFlags and FlagMultiRuns = 0) then
  begin
    ResolveImplicitLevels(0, FLength, ParaLevelAt(0) and 1, ParaLevelAt(FLength - 1) and 1);
    Exit;
  end;
  Level := ParaLevelAt(0);
  NextLevel := FLevels[0];
  { the higher level of two neighbours says what is between them }
  if Level < NextLevel then Eor := NextLevel and 1 else Eor := Level and 1;
  Limit := 0;
  repeat
    Start := Limit;
    Level := NextLevel;
    if (Start > 0) and (FDirProps[Start - 1] = B) then Sor := ParaLevelAt(Start) and 1 else Sor := Eor;
    { as far as the level is the same }
    repeat
      Inc(Limit);
    until (Limit >= FLength) or
      ((FLevels[Limit] <> Level) and (Flag(FDirProps[Limit]) and MaskBNExplicit = 0));
    if Limit < FLength then NextLevel := FLevels[Limit] else NextLevel := ParaLevelAt(FLength - 1);
    if Level and not LevelOverride < NextLevel and not LevelOverride then Eor := NextLevel and 1
    else Eor := Level and 1;
    { an overridden run has its level already }
    if Level and LevelOverride = 0 then ResolveImplicitLevels(Start, Limit, Sor, Eor)
    else
      for Start := Start to Limit - 1 do FLevels[Start] := FLevels[Start] and not LevelOverride;
  until Limit >= FLength;
end;

{ White space before the end of a paragraph or a tab has the level of the
  paragraph (L1), and what X9 takes out has that of what follows }
procedure TUBiDi.AdjustWSLevels;
var I: SizeInt; F: LongWord;
begin
  { nothing that this is about }
  if FFlags and MaskWS = 0 then Exit;
  I := FTrailingWSStart;
  while I > 0 do
  begin
    { from the end on back, as long as it is white space }
    while I > 0 do
    begin
      Dec(I);
      if Flag(FDirProps[I]) and MaskWS = 0 then Break;
      FLevels[I] := ParaLevelAt(I);
    end;
    { then on to the next tab or the next end of a paragraph }
    while I > 0 do
    begin
      Dec(I);
      F := Flag(FDirProps[I]);
      if F and MaskBNExplicit <> 0 then FLevels[I] := FLevels[I + 1]
      else if F and MaskBS <> 0 then
      begin
        FLevels[I] := ParaLevelAt(I);
        Break;
      end;
    end;
  end;
end;

procedure TUBiDi.SetPara(const Text: TStringView16; ParaLevel: UBiDiLevel);
begin
  { a level, or one of the two that say how to find it }
  CHECK((ParaLevel <= UBIDI_MAX_EXPLICIT_LEVEL) or (ParaLevel >= UBIDI_DEFAULT_LTR));
  FText := Text.Data;
  FLength := Text.Len;
  FParaLevel := ParaLevel;
  FDefaultParaLevel := ParaLevel >= UBIDI_DEFAULT_LTR;
  { the runs are made when somebody asks }
  FRunCount := -1;
  { an empty text has only a direction }
  if FLength = 0 then
  begin
    if FDefaultParaLevel then FParaLevel := FParaLevel and 1;
    FDefaultParaLevel := False;
    FDirection := TBiDiDirection(FParaLevel and 1);
    FParaCount := 0;
    FRunCount := 0;
    FTrailingWSStart := 0;
    Exit;
  end;
  { the arrays only grow, for the next text }
  if System.Length(FDirProps) < FLength then SetLength(FDirProps, FLength);
  if System.Length(FLevels) < FLength then SetLength(FLevels, FLength);
  GetDirProps;
  FTrailingWSStart := FLength;
  FDirection := ResolveExplicitLevels;
  if FDirection <> TBiDiDirection.Mixed then
  begin
    { all is at the level of the paragraph }
    FTrailingWSStart := 0;
    Exit;
  end;
  { as many as were open at the same time }
  if System.Length(FIsolates) <= FIsolateCount then SetLength(FIsolates, FIsolateCount + 1);
  FIsolateCount := -1;
  ResolveRuns;
  AdjustWSLevels;
end;

{ ------------------------------------------------------------ results --- }

function TUBiDi.GetLevelAt(Index: SizeInt): UBiDiLevel;
begin
  if (Index < 0) or (Index >= FLength) then Exit(0);
  { the end of the text is at the level of the paragraph }
  if Index >= FTrailingWSStart then Result := ParaLevelAt(Index) else Result := FLevels[Index];
end;

{ L2, for runs. MaxLevel is not above the levels }
procedure TUBiDi.ReorderRuns(MinLevel, MaxLevel: UBiDiLevel);
var First, Last, Limit: SizeInt; T: TRun;
begin
  MinLevel := MinLevel or 1;
  { from the highest level to the lowest odd one }
  while MaxLevel >= MinLevel do
  begin
    First := 0;
    while True do
    begin
      { a row of runs at this level or above is turned round }
      while (First < FRunCount) and (FLevels[FRuns[First].LogicalStart] < MaxLevel) do Inc(First);
      if First >= FRunCount then Break;
      Limit := First + 1;
      while (Limit < FRunCount) and (FLevels[FRuns[Limit].LogicalStart] >= MaxLevel) do Inc(Limit);
      Last := Limit - 1;
      while First < Last do
      begin
        T := FRuns[First];
        FRuns[First] := FRuns[Last];
        FRuns[Last] := T;
        Inc(First);
        Dec(Last);
      end;
      if Limit = FRunCount then Break;
      First := Limit + 1;
    end;
    Dec(MaxLevel);
  end;
end;

procedure TUBiDi.GetRuns;
var I, Start, Limit: SizeInt; MinLevel, MaxLevel: UBiDiLevel;
begin
  { they were made already }
  if FRunCount >= 0 then Exit;
  FRunCount := 0;
  { all in one run }
  if FDirection <> TBiDiDirection.Mixed then
  begin
    FRunCount := 1;
    if FRuns = nil then SetLength(FRuns, 1);
    FRuns[0].LogicalStart := 0;
    FRuns[0].VisualLimit := FLength;
    FRuns[0].Odd := Odd(FParaLevel);
    Exit;
  end;
  { one run for each stretch of one level }
  MinLevel := UBIDI_MAX_EXPLICIT_LEVEL + 1;
  MaxLevel := 0;
  I := 0;
  while I < FLength do
  begin
    Start := I;
    if FLevels[I] < MinLevel then MinLevel := FLevels[I];
    if FLevels[I] > MaxLevel then MaxLevel := FLevels[I];
    repeat
      Inc(I);
    until (I >= FLength) or (FLevels[I] <> FLevels[Start]);
    if FRunCount = System.Length(FRuns) then SetLength(FRuns, 8 + 2 * FRunCount);
    FRuns[FRunCount].LogicalStart := Start;
    { how long it is, for now }
    FRuns[FRunCount].VisualLimit := I - Start;
    FRuns[FRunCount].Odd := Odd(FLevels[Start]);
    Inc(FRunCount);
  end;
  ReorderRuns(MinLevel, MaxLevel);
  Limit := 0;
  { now the lengths are added up, from left to right }
  for I := 0 to FRunCount - 1 do
  begin
    Inc(Limit, FRuns[I].VisualLimit);
    FRuns[I].VisualLimit := Limit;
  end;
end;

procedure TUBiDi.GetLogicalRun(Position: SizeInt; out Limit: SizeInt; out Level: UBiDiLevel);
begin
  CHECK((Position >= 0) and (Position < FLength));
  Level := GetLevelAt(Position);
  Limit := Position + 1;
  if FDirection <> TBiDiDirection.Mixed then
  begin
    { one run, even if the paragraphs differ }
    Limit := FLength;
    Exit;
  end;
  while (Limit < FLength) and (FLevels[Limit] = Level) do Inc(Limit);
end;

function TUBiDi.CountRuns: SizeInt;
begin
  GetRuns;
  Result := FRunCount;
end;

function TUBiDi.GetVisualRun(Index: SizeInt; out Start, Length: SizeInt): TBiDiDirection;
begin
  GetRuns;
  CHECK((Index >= 0) and (Index < FRunCount));
  Start := FRuns[Index].LogicalStart;
  Length := FRuns[Index].VisualLimit;
  { how long it is: up to its end from the end of the one before }
  if Index > 0 then Dec(Length, FRuns[Index - 1].VisualLimit);
  Result := TBiDiDirection(Ord(FRuns[Index].Odd));
end;

function TUBiDi.GetVisualMap: TArray<SizeInt>;
var I, J, N, Start, Count: SizeInt;
begin
  Result := nil;
  SetLength(Result, FLength);
  N := 0;
  for I := 0 to CountRuns - 1 do
    { from left to right as it is in the text, and the other way backwards }
    if GetVisualRun(I, Start, Count) = TBiDiDirection.Ltr then
      for J := 0 to Count - 1 do
      begin
        Result[N] := Start + J;
        Inc(N);
      end
    else
      for J := Count - 1 downto 0 do
      begin
        Result[N] := Start + J;
        Inc(N);
      end;
end;

function ubidi_reorderVisual(const Levels: array of UBiDiLevel): TArray<SizeInt>;
var MinLevel, MaxLevel: UBiDiLevel; I, Start, Limit, Last, T: SizeInt;
begin
  Result := nil;
  { each at its own place, to begin with }
  SetLength(Result, Length(Levels));
  MinLevel := 255;
  MaxLevel := 0;
  for I := 0 to High(Levels) do
  begin
    Result[I] := I;
    if Levels[I] < MinLevel then MinLevel := Levels[I];
    if Levels[I] > MaxLevel then MaxLevel := Levels[I];
  end;
  { as in ReorderRuns }
  MinLevel := MinLevel or 1;
  while MaxLevel >= MinLevel do
  begin
    Start := 0;
    while True do
    begin
      while (Start < Length(Levels)) and (Levels[Start] < MaxLevel) do Inc(Start);
      if Start >= Length(Levels) then Break;
      Limit := Start + 1;
      while (Limit < Length(Levels)) and (Levels[Limit] >= MaxLevel) do Inc(Limit);
      Last := Limit - 1;
      while Start < Last do
      begin
        T := Result[Start];
        Result[Start] := Result[Last];
        Result[Last] := T;
        Inc(Start);
        Dec(Last);
      end;
      Start := Limit + 1;
    end;
    Dec(MaxLevel);
  end;
end;

function ubidi_getBaseDirection(const Text: TStringView16): TBiDiDirection;
var I: SizeInt;
begin
  I := 0;
  while I < Text.Len do
    { only letters are strong }
    case u_charDirection(U16Next(Text.Data, I, Text.Len)) of
      TCharDirection.LeftToRight: Exit(TBiDiDirection.Ltr);
      TCharDirection.RightToLeft, TCharDirection.RightToLeftArabic: Exit(TBiDiDirection.Rtl);
    else
      Continue;
    end;
  Result := TBiDiDirection.Mixed;
end;

end.
