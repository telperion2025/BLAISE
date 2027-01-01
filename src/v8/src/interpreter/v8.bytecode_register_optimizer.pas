{ v8.bytecode_register_optimizer - registers for values that are needed for a while, and leaving out copies between
  registers that nobody would notice. After Chromium 150's v8/src/interpreter/bytecode-register-allocator.h and
  bytecode-register-optimizer.*. Copyright 2015, 2016 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.

  Registers that hold the same value are a set. One is materialized if the value is really in it, and the copy to the
  others is only written when it is needed. }
unit v8.bytecode_register_optimizer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast, v8.bytecodes, v8.zone;

type
  { what may be in a register: bits }
  TTypeHint = type Byte;

const
  { a string that is there only once is a string too, so the bits include each other }
  kBooleanHint: TTypeHint = 1;
  kInternalizedStringHint: TTypeHint = 2;
  kStringHint: TTypeHint = 6;
  kAnyHint: TTypeHint = 7;
  { nothing was found out yet }
  kUnknownHint: TTypeHint = $FF;

{ the two need each other }
type
  TBytecodeRegisterOptimizer = class;

  { gives them out, one above the other }
  TBytecodeRegisterAllocator = class(TZoneObject)
  private
    FNext: LongInt;
    FObserver: TBytecodeRegisterOptimizer;
  public
    constructor Create(AStart: LongInt);
    function NewRegister: TRegister;
    function NewRegisterList(Count: LongInt): TRegisterList;
    { an empty one. Nothing else may be taken while it grows }
    function NewGrowableRegisterList: TRegisterList;
    function GrowRegisterList(var List: TRegisterList): TRegister;
    { all from this one on }
    procedure ReleaseRegisters(First: TRegister);
    { the last one }
    procedure ReleaseRegister(Reg: TRegister);
    function IsLive(Reg: TRegister): Boolean;
    function AllLive: TRegisterList;
    property Next: LongInt read FNext;
  end;

  { writes the copies that are needed }
  TRegisterTransferWriter = class(TZoneObject)
  public
    procedure EmitLdar(Input: TRegister); virtual; abstract;
    procedure EmitStar(Output: TRegister); virtual; abstract;
    procedure EmitMov(Input, Output: TRegister); virtual; abstract;
  end;

  TBytecodeRegisterOptimizer = class(TZoneObject)
  private type
    TRegisterInfo = class(TZoneObject)
      { which one }
      Reg: TRegister;
      { those with the same number have the same value }
      SetId: LongWord;
      { is the value in it, is it in use, and is it in the list for Flush? }
      IsMaterialized, IsAllocated, NeedsFlush: Boolean;
      TypeHint: TTypeHint;
      { the variable whose value this is, or could be }
      Variable: TVariable;
      IsVariableSure: Boolean;
      Next, Previous: TRegisterInfo;
      constructor Create(AReg: TRegister; ASetId: LongWord; AIsAllocated: Boolean);
      procedure Leave;
      procedure JoinSetOf(Info: TRegisterInfo);
      procedure MoveToNewSet(ASetId: LongWord; AIsMaterialized, ResetsVariable: Boolean);
      { nil if there is none }
      function MaterializedEquivalent: TRegisterInfo;
      function MaterializedEquivalentOtherThan(Other: TRegister): TRegisterInfo;
      { the lowest register that needs the value once it is no longer here }
      function EquivalentToMaterialize: TRegisterInfo;
      procedure MarkTemporariesAsUnmaterialized(FirstTemporary: TRegister);
    end;
  private
    { the accumulator is one of them }
    FAccumulator: TRegisterInfo;
    { those from here on cannot be seen by a debugger }
    FFirstTemporary: TRegister;
    FMaximum, FOffset: LongInt;
    { all by number, and those that Flush has to look at }
    FTable, FNeedingFlush: TZoneList<TRegisterInfo>;
    FLastSetId: LongWord;
    FWriter: TRegisterTransferWriter;
    FIsFlushNeeded: Boolean;
    function InfoOf(Reg: TRegister): TRegisterInfo; inline;
    { makes room up to this register }
    procedure GrowTable(Reg: TRegister);
    function NextSetId: LongWord; inline;
    { variables and parameters, as a debugger could look at them }
    function IsObservable(Reg: TRegister): Boolean; inline;
    { notes that both have the same value, and writes as little as possible }
    procedure Transfer(Input, Output: TRegisterInfo);
    { writes the copy }
    procedure WriteTransfer(Input, Output: TRegisterInfo);
    { before the value here is lost: another one of the set must have it }
    procedure CreateMaterializedEquivalent(Info: TRegisterInfo);
    { makes sure that the value is really there }
    procedure Materialize(Info: TRegisterInfo);
    procedure AddToFlush(Info: TRegisterInfo);
    procedure SetAccumulatorHint(Value: TTypeHint); inline;
    function GetAccumulatorHint: TTypeHint; inline;
    { from the allocator }
    procedure OnAllocate(First: TRegister; Count: LongInt);
    procedure OnFree(First: TRegister; Count: LongInt);
  public
    constructor Create(Allocator: TBytecodeRegisterAllocator; FixedCount, ParameterCount: LongInt;
      AWriter: TRegisterTransferWriter);
    procedure DoLdar(Input: TRegister);
    procedure DoStar(Output: TRegister);
    procedure DoMov(Input, Output: TRegister);
    { from here on each register has its own value }
    procedure Flush;
    { before a bytecode }
    procedure PrepareForBytecode(Code: TBytecode);
    { before a register gets something new }
    procedure PrepareOutputRegister(Reg: TRegister);
    procedure PrepareOutputRegisters(First: TRegister; Count: LongInt);
    { another register can be read instead }
    function GetInputRegister(Reg: TRegister): TRegister;
    function GetInputRegisters(First: TRegister; Count: LongInt): TRegister;
    procedure SetVariableInRegister(Variable: TVariable; Reg: TRegister);
    function PotentialVariableInRegister(Reg: TRegister): TVariable;
    function IsVariableInRegister(Variable: TVariable; Reg: TRegister): Boolean;
    function GetTypeHint(Reg: TRegister): TTypeHint;
    property AccumulatorHint: TTypeHint read GetAccumulatorHint write SetAccumulatorHint;
    { the highest one that was used }
    property Maximum: LongInt read FMaximum;
  end;

implementation

{ --- TBytecodeRegisterAllocator --- }

constructor TBytecodeRegisterAllocator.Create(AStart: LongInt);
begin
  FNext := AStart;
end;

function TBytecodeRegisterAllocator.NewRegister: TRegister;
begin
  Result := FNext;
  Inc(FNext);
  FObserver.OnAllocate(Result, 1);
end;

function TBytecodeRegisterAllocator.NewRegisterList(Count: LongInt): TRegisterList;
begin
  Result := TRegisterList.Create(FNext, Count);
  Inc(FNext, Count);
  { the count was added already }
  FObserver.OnAllocate(FNext - Count, Count);
end;

function TBytecodeRegisterAllocator.NewGrowableRegisterList: TRegisterList;
begin
  Result := TRegisterList.Create(FNext, 0);
end;

function TBytecodeRegisterAllocator.GrowRegisterList(var List: TRegisterList): TRegister;
begin
  Result := NewRegister;
  List.IncrementCount;
  { only if nothing else was taken in between }
  Assert(List.Last = Result);
end;

procedure TBytecodeRegisterAllocator.ReleaseRegisters(First: TRegister);
var
  Count: LongInt;
begin
  Count := FNext - First;
  FNext := First;
  FObserver.OnFree(First, Count);
end;

procedure TBytecodeRegisterAllocator.ReleaseRegister(Reg: TRegister);
begin
  Assert(Reg = FNext - 1);
  Dec(FNext);
  FObserver.OnFree(Reg, 1);
end;

function TBytecodeRegisterAllocator.IsLive(Reg: TRegister): Boolean;
begin
  Result := Reg < FNext;
end;

function TBytecodeRegisterAllocator.AllLive: TRegisterList;
begin
  Result := TRegisterList.Create(0, FNext);
end;

{ --- TRegisterInfo --- }

{ alone in its set at first }
constructor TBytecodeRegisterOptimizer.TRegisterInfo.Create(AReg: TRegister; ASetId: LongWord; AIsAllocated: Boolean);
begin
  Reg := AReg;
  SetId := ASetId;
  IsMaterialized := True;
  IsAllocated := AIsAllocated;
  TypeHint := kAnyHint;
  IsVariableSure := True;
  Next := Self;
  Previous := Self;
end;

{ out of the ring of its set }
procedure TBytecodeRegisterOptimizer.TRegisterInfo.Leave;
begin
  Next.Previous := Previous;
  Previous.Next := Next;
end;

{ the same value from now on, though not yet in the register itself }
procedure TBytecodeRegisterOptimizer.TRegisterInfo.JoinSetOf(Info: TRegisterInfo);
begin
  Leave;
  Next := Info.Next;
  Previous := Info;
  Previous.Next := Self;
  Next.Previous := Self;
  SetId := Info.SetId;
  IsMaterialized := False;
  Variable := Info.Variable;
  IsVariableSure := Info.IsVariableSure;
  TypeHint := Info.TypeHint;
end;

{ it gets a value of its own }
procedure TBytecodeRegisterOptimizer.TRegisterInfo.MoveToNewSet(ASetId: LongWord;
  AIsMaterialized, ResetsVariable: Boolean);
begin
  Leave;
  Next := Self;
  Previous := Self;
  SetId := ASetId;
  IsMaterialized := AIsMaterialized;
  if ResetsVariable then
  begin
    Variable := nil;
    IsVariableSure := True;
  end
  { the value may be the one of the variable, but another way may lead here }
  else if Variable <> nil then
    IsVariableSure := False;
  TypeHint := kAnyHint;
end;

function TBytecodeRegisterOptimizer.TRegisterInfo.MaterializedEquivalent: TRegisterInfo;
begin
  Result := MaterializedEquivalentOtherThan(kInvalidRegister);
end;

{ goes once around the ring }
function TBytecodeRegisterOptimizer.TRegisterInfo.MaterializedEquivalentOtherThan(Other: TRegister): TRegisterInfo;
begin
  Result := Self;
  repeat
    if Result.IsMaterialized and (Result.Reg <> Other) then
      Exit;
    Result := Result.Next;
  until Result = Self;
  Result := nil;
end;

function TBytecodeRegisterOptimizer.TRegisterInfo.EquivalentToMaterialize: TRegisterInfo;
var
  Info: TRegisterInfo;
begin
  Result := nil;
  Info := Next;
  while Info <> Self do
  begin
    { one is enough }
    if Info.IsMaterialized then
      Exit(nil);
    if Info.IsAllocated and ((Result = nil) or (Info.Reg < Result.Reg)) then
      Result := Info;
    Info := Info.Next;
  end;
end;

procedure TBytecodeRegisterOptimizer.TRegisterInfo.MarkTemporariesAsUnmaterialized(FirstTemporary: TRegister);
var
  Info: TRegisterInfo;
begin
  Info := Next;
  while Info <> Self do
  begin
    { their value can be read from the other one }
    if Info.Reg >= FirstTemporary then
      Info.IsMaterialized := False;
    Info := Info.Next;
  end;
end;

{ --- TBytecodeRegisterOptimizer --- }

constructor TBytecodeRegisterOptimizer.Create(Allocator: TBytecodeRegisterAllocator; FixedCount,
  ParameterCount: LongInt; AWriter: TRegisterTransferWriter);
var
  I: LongInt;
begin
  Allocator.FObserver := Self;
  FFirstTemporary := FixedCount;
  FMaximum := FixedCount - 1;
  FWriter := AWriter;
  { parameters are below 0, but the table begins at 0 }
  FOffset := -RegisterOfParameter(ParameterCount - 1);
  for I := 0 to FOffset + FixedCount - 1 do
    FTable.Add(TRegisterInfo.Create(I - FOffset, NextSetId, True));
  FAccumulator := InfoOf(kAccumulatorRegister);
end;

{ also for parameters, which are below 0 }
function TBytecodeRegisterOptimizer.InfoOf(Reg: TRegister): TRegisterInfo;
begin
  Result := FTable[Reg + FOffset];
end;

procedure TBytecodeRegisterOptimizer.GrowTable(Reg: TRegister);
begin
  while FTable.Count <= Reg + FOffset do
    FTable.Add(TRegisterInfo.Create(FTable.Count - FOffset, NextSetId, False));
end;

function TBytecodeRegisterOptimizer.NextSetId: LongWord;
begin
  Inc(FLastSetId);
  Result := FLastSetId;
end;

function TBytecodeRegisterOptimizer.IsObservable(Reg: TRegister): Boolean;
begin
  Result := (Reg <> kAccumulatorRegister) and (Reg < FFirstTemporary);
end;

procedure TBytecodeRegisterOptimizer.SetAccumulatorHint(Value: TTypeHint);
begin
  FAccumulator.TypeHint := Value;
end;

function TBytecodeRegisterOptimizer.GetAccumulatorHint: TTypeHint;
begin
  Result := FAccumulator.TypeHint;
end;

procedure TBytecodeRegisterOptimizer.DoLdar(Input: TRegister);
{ nothing is written yet, maybe never }
begin
  Transfer(InfoOf(Input), FAccumulator);
end;

procedure TBytecodeRegisterOptimizer.DoStar(Output: TRegister);
begin
  Transfer(FAccumulator, InfoOf(Output));
end;

procedure TBytecodeRegisterOptimizer.DoMov(Input, Output: TRegister);
begin
  Transfer(InfoOf(Input), InfoOf(Output));
end;

{ those whose sets have changed }
procedure TBytecodeRegisterOptimizer.AddToFlush(Info: TRegisterInfo);
begin
  FIsFlushNeeded := True;
  if not Info.NeedsFlush then
  begin
    Info.NeedsFlush := True;
    FNeedingFlush.Add(Info);
  end;
end;

procedure TBytecodeRegisterOptimizer.Flush;
var
  I: LongInt;
  Info, Materialized, Equivalent: TRegisterInfo;
begin
  if not FIsFlushNeeded then
    Exit;
  for I := 0 to FNeedingFlush.Count - 1 do
  begin
    { it may have been dealt with, as part of the set of another }
    Info := FNeedingFlush[I];
    if not Info.NeedsFlush then
      Continue;
    Info.NeedsFlush := False;
    if Info.Variable <> nil then
      Info.IsVariableSure := False;
    Info.TypeHint := kAnyHint;
    Materialized := Info.MaterializedEquivalent;
    if Materialized = nil then
    begin
      { a temporary register that nobody needs any more }
      Info.MoveToNewSet(NextSetId, False, False);
      Continue;
    end;
    { write what is missing, until each is alone }
    while Materialized.Next <> Materialized do
    begin
      Equivalent := Materialized.Next;
      { what is not in use needs no value }
      if Equivalent.IsAllocated and not Equivalent.IsMaterialized then
        WriteTransfer(Materialized, Equivalent);
      Equivalent.MoveToNewSet(NextSetId, True, False);
      Equivalent.NeedsFlush := False;
    end;
  end;
  FNeedingFlush.Rewind(0);
  FIsFlushNeeded := False;
end;

{ to and from the accumulator there are shorter bytecodes }
procedure TBytecodeRegisterOptimizer.WriteTransfer(Input, Output: TRegisterInfo);
begin
  if Input = FAccumulator then
    FWriter.EmitStar(Output.Reg)
  else if Output = FAccumulator then
    FWriter.EmitLdar(Input.Reg)
  else
    FWriter.EmitMov(Input.Reg, Output.Reg);
  if (Output <> FAccumulator) and (Output.Reg > FMaximum) then
    FMaximum := Output.Reg;
  Output.IsMaterialized := True;
end;

procedure TBytecodeRegisterOptimizer.CreateMaterializedEquivalent(Info: TRegisterInfo);
var
  Other: TRegisterInfo;
begin
  Other := Info.EquivalentToMaterialize;
  if Other <> nil then
    WriteTransfer(Info, Other);
end;

{ there is always one of the set that has it }
procedure TBytecodeRegisterOptimizer.Materialize(Info: TRegisterInfo);
begin
  if not Info.IsMaterialized then
    WriteTransfer(Info.MaterializedEquivalent, Info);
end;

{ the heart of it: a copy only changes what is known, unless it can be seen }
procedure TBytecodeRegisterOptimizer.Transfer(Input, Output: TRegisterInfo);
var
  IsOutputObservable, IsSameSet: Boolean;
begin
  IsOutputObservable := IsObservable(Output.Reg);
  IsSameSet := Input.SetId = Output.SetId;
  { it is there already }
  if IsSameSet and (not IsOutputObservable or Output.IsMaterialized) then
    Exit;
  { the old value may still be needed elsewhere }
  if Output.IsMaterialized then
    CreateMaterializedEquivalent(Output);
  { the register changes its set }
  if not IsSameSet then
  begin
    AddToFlush(Output);
    Output.JoinSetOf(Input);
  end;
  if IsOutputObservable then
  begin
    { a debugger could look at it }
    Output.IsMaterialized := False;
    WriteTransfer(Input.MaterializedEquivalent, Output);
  end;
  { better read from this one than from one that will be used for something else }
  if IsObservable(Input.Reg) then
    Input.MarkTemporariesAsUnmaterialized(FFirstTemporary);
end;

procedure TBytecodeRegisterOptimizer.PrepareForBytecode(Code: TBytecode);
begin
  { where control goes elsewhere, everything must be in its place }
  if IsJump(Code) or IsSwitch(Code) or (Code in [TBytecode.kDebugger, TBytecode.kSuspendGenerator,
    TBytecode.kResumeGenerator, TBytecode.kForOfNext]) then
    Flush;
  { it reads the accumulator }
  if TRegisterUse.kRead in kBytecodes[Code].Use then
    Materialize(FAccumulator);
  { it changes the accumulator }
  if kBytecodes[Code].Use * [TRegisterUse.kWrite, TRegisterUse.kClobber] <> [] then
    PrepareOutputRegister(kAccumulatorRegister);
end;

{ its old value may still be needed by others of the set }
procedure TBytecodeRegisterOptimizer.PrepareOutputRegister(Reg: TRegister);
var
  Info: TRegisterInfo;
begin
  Info := InfoOf(Reg);
  if Info.IsMaterialized then
    CreateMaterializedEquivalent(Info);
  Info.MoveToNewSet(NextSetId, True, True);
  if Reg > FMaximum then
    FMaximum := Reg;
end;

procedure TBytecodeRegisterOptimizer.PrepareOutputRegisters(First: TRegister; Count: LongInt);
var
  I: LongInt;
begin
  for I := First to First + Count - 1 do
    PrepareOutputRegister(I);
end;

{ any register with the same value will do, but not the accumulator }
function TBytecodeRegisterOptimizer.GetInputRegister(Reg: TRegister): TRegister;
var
  Info, Other: TRegisterInfo;
begin
  Result := Reg;
  Info := InfoOf(Reg);
  if Info.IsMaterialized then
    Exit;
  Other := Info.MaterializedEquivalentOtherThan(kAccumulatorRegister);
  if Other <> nil then
    Result := Other.Reg
  else
    Materialize(Info);
end;

{ a list has to be in its own registers, as they are one behind the other }
function TBytecodeRegisterOptimizer.GetInputRegisters(First: TRegister; Count: LongInt): TRegister;
var
  I: LongInt;
begin
  if Count = 1 then
    Exit(GetInputRegister(First));
  for I := First to First + Count - 1 do
    Materialize(InfoOf(I));
  Result := First;
end;

{ all of the set have the value of this variable }
procedure TBytecodeRegisterOptimizer.SetVariableInRegister(Variable: TVariable; Reg: TRegister);
var
  First, Info: TRegisterInfo;
begin
  First := InfoOf(Reg);
  Info := First;
  repeat
    AddToFlush(Info);
    Info.Variable := Variable;
    Info.IsVariableSure := True;
    Info := Info.Next;
  until Info = First;
end;

function TBytecodeRegisterOptimizer.PotentialVariableInRegister(Reg: TRegister): TVariable;
begin
  Result := InfoOf(Reg).Variable;
end;

function TBytecodeRegisterOptimizer.IsVariableInRegister(Variable: TVariable; Reg: TRegister): Boolean;
var
  Info: TRegisterInfo;
begin
  Info := InfoOf(Reg);
  Result := Info.IsVariableSure and (Info.Variable = Variable);
end;

function TBytecodeRegisterOptimizer.GetTypeHint(Reg: TRegister): TTypeHint;
begin
  Result := InfoOf(Reg).TypeHint;
end;

{ a register that is given out has a value of its own }
procedure TBytecodeRegisterOptimizer.OnAllocate(First: TRegister; Count: LongInt);
var
  I: LongInt;
  Info: TRegisterInfo;
begin
  GrowTable(First + Count - 1);
  for I := First to First + Count - 1 do
  begin
    Info := InfoOf(I);
    Info.IsAllocated := True;
    if not Info.IsMaterialized then
      Info.MoveToNewSet(NextSetId, True, True);
  end;
end;

{ it keeps its value, but nobody needs it any more }
procedure TBytecodeRegisterOptimizer.OnFree(First: TRegister; Count: LongInt);
var
  I: LongInt;
begin
  for I := First to First + Count - 1 do
    InfoOf(I).IsAllocated := False;
end;

end.
