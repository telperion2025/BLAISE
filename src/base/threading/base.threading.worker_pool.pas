{ base.threading.worker_pool - work that can be cut into pieces, done by all cores of the computer. Chromium has a
  scheduler for this, base/task/thread_pool, with queues, priorities and tasks that wait for each other. Here there is
  one way to use several cores: the main thread has a number of pieces, all of them are done side by side, and then it
  goes on. Written for this port. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  So everything outside of ForAll still has only one thread, and needs no thought about others. What is called from a
  piece must not change anything that another piece uses, or it must have a lock around it. A piece must not:
  - touch objects of the collected heap other than to read them, and never make one;
  - let an exception out.

  Free Pascal counts the references to texts, arrays and interfaces with instructions that several cores can use at the
  same time, but only while IsMultiThread is set, as they are slower. It is therefore set only as long as others are at
  work.

  BLAISE_CORES says how many cores are to be used, 1 for none but the main thread. }
unit base.threading.worker_pool;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}

interface

type
  { Index: which piece, from 0 on }
  TPieceProc = procedure(Data: Pointer; Index: LongInt);

  { For what several pieces may want to make or change at the same time: only one gets in, and the others wait. The same
    thread may enter again. It costs next to nothing while there are no pieces. }
  TPieceLock = record
  private
    FSection: TRTLCriticalSection;
  public
    procedure Init;
    procedure Done;
    procedure Enter; inline;
    procedure Leave; inline;
  end;

{ Calls Proc for each number below Count, on several cores, in no certain order. It returns when all are done. }
procedure ForAll(Proc: TPieceProc; Data: Pointer; Count: LongInt);
{ how many can be at work at the same time }
function CoresToUse: LongInt;
{ For tests: how many are to be used from now on. Once there are workers, no further ones are started. }
procedure UseCores(Count: LongInt);
{ is this called from a piece, on any thread, while there may be others beside it? }
function IsInPiece: Boolean; inline;
{ Two halves that belong together. One thread makes something, calls Publish, and then sets the mark that says that it is
  there. Another sees the mark, calls AfterMark, and only then looks at the thing itself. Without them a processor may
  do these steps in another order, and ARM really does. }
procedure Publish; inline;
procedure AfterMark; inline;

threadvar
  { set while this thread does pieces beside others }
  DoesPieces: Boolean;

implementation

uses
  Math, blaise.platform;

const
  { more would mostly wait for the memory }
  kMostCores = 8;
  kStack = 4 * 1024 * 1024;

var
  Cores: LongInt = 0;
  WorkerCount: LongInt = 0;
  { one for each worker: there is work }
  Starts: array[0..kMostCores - 1] of PRTLEvent;
  { the last worker is done }
  Finished: PRTLEvent;
  { the present work }
  TheProc: TPieceProc;
  TheData: Pointer;
  TheCount: LongInt;
  { the piece that is taken next }
  Next: LongInt;
  { how many workers are still at it }
  AtWork: LongInt;
  { which mistakes in calculations end the program. A new thread begins with all of them, and the browser wants none }
  Mask: TFPUExceptionMask;

{ ---- order and locks --------------------------------------------------------------- }

procedure Publish;
begin
  WriteBarrier;
end;

procedure AfterMark;
begin
  { PC processors keep the order of reading by themselves }
{$ifdef CPUAARCH64}
  if IsMultiThread then ReadBarrier;
{$endif}
end;

procedure TPieceLock.Init;
begin
  InitCriticalSection(FSection);
end;

procedure TPieceLock.Done;
begin
  DoneCriticalSection(FSection);
end;

{ IsMultiThread changes only while no piece is being done, so what was entered is left as well }
procedure TPieceLock.Enter;
begin
  if IsMultiThread then EnterCriticalSection(FSection);
end;

procedure TPieceLock.Leave;
begin
  if IsMultiThread then LeaveCriticalSection(FSection);
end;

{ ---- the workers ------------------------------------------------------------------- }

function IsInPiece: Boolean;
begin
  Result := DoesPieces;
end;

function CoresToUse: LongInt;
var
  Said: PAnsiChar;
  Code: Integer;
begin
  if Cores = 0 then
  begin
    Cores := PlatformCores;
    Said := PlatformEnv('BLAISE_CORES');
    if Said <> nil then
    begin
      Val(string(Said), Cores, Code);
      if Code <> 0 then Cores := 1;
    end;
    if Cores < 1 then Cores := 1;
    if Cores > kMostCores then Cores := kMostCores;
  end;
  Result := Cores;
end;

procedure UseCores(Count: LongInt);
begin
  Cores := Max(1, Min(Count, kMostCores));
  if WorkerCount > 0 then Cores := Min(Cores, WorkerCount + 1);
end;

{ takes pieces until there are none left }
procedure DoPieces;
var
  I: LongInt;
begin
  DoesPieces := True;
  repeat
    I := InterlockedIncrement(Next) - 1;
    if I >= TheCount then Break;
    TheProc(TheData, I);
  until False;
  DoesPieces := False;
end;

{ a worker lives as long as the program }
function Work(Number: Pointer): PtrInt;
begin
  SetExceptionMask(Mask);
  repeat
    RTLEventWaitFor(Starts[PtrUInt(Number)]);
    DoPieces;
    if InterlockedDecrement(AtWork) = 0 then RTLEventSetEvent(Finished);
  until False;
  Result := 0;
end;

procedure StartWorkers;
var
  I: LongInt;
  ID: TThreadID;
begin
  Finished := RTLEventCreate;
  Mask := GetExceptionMask;
  for I := 0 to CoresToUse - 2 do
  begin
    Starts[I] := RTLEventCreate;
    if BeginThread(nil, kStack, Work, Pointer(PtrUInt(I)), 0, ID) = TThreadHandle(0) then
    begin
      { the system gives no more. It goes on with those that are there }
      RTLEventDestroy(Starts[I]);
      Break;
    end;
    Inc(WorkerCount);
  end;
  { nobody is tried again }
  Cores := WorkerCount + 1;
end;

procedure ForAll(Proc: TPieceProc; Data: Pointer; Count: LongInt);
var
  I, Helpers: LongInt;
begin
  { a piece that has pieces itself does them alone }
  if (Count < 2) or DoesPieces or (CoresToUse < 2) then
  begin
    for I := 0 to Count - 1 do Proc(Data, I);
    Exit;
  end;
  if WorkerCount = 0 then StartWorkers;
  TheProc := Proc;
  TheData := Data;
  TheCount := Count;
  Next := 0;
  Helpers := Min(Cores - 1, Count - 1);
  AtWork := Helpers;
  IsMultiThread := True;
  { waking somebody up is also what makes the lines above visible to the other cores }
  for I := 0 to Helpers - 1 do RTLEventSetEvent(Starts[I]);
  DoPieces;
  if Helpers > 0 then RTLEventWaitFor(Finished);
  { all others sleep now }
  IsMultiThread := False;
end;

end.
