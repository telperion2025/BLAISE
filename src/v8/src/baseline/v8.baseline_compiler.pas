{ v8.baseline_compiler - makes machine code from the bytecode of a function, one bytecode after the other. After Chromium
  150's v8/src/baseline/baseline-compiler.*, baseline-batch-compiler.*, bytecode-offset-iterator.*,
  v8/src/execution/tiering-manager.* and v8/src/builtins/<processor>/builtins-<processor>.cc. Copyright 2021 the V8
  project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: the code works on the frames of the interpreter, which are on a stack of their own, and not on
  the stack of the processor. So a function can change from the interpreter to its code and back at any bytecode, and a
  call from code to code is a jump. What takes more than a few instructions is done by functions of v8.interpreter. }
unit v8.baseline_compiler;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

uses
  v8.frames, v8.macro_assembler, v8.objects;

type
  { What the code calls. All of them are function(var S: TActivation; PC: PByte; Acc: TTagged), and PC is the bytecode,
    from which they read the operands themselves. Those before hCall give a value back. }
  TBaselineHelper = (
    { any bytecode that is no call and no jump }
    hStep,
    hLoadGlobal, hLoadNamed, hLoadKeyed, hStoreNamed, hStoreKeyed,
    hAdd, hSub, hMul, hAddSmi, hSubSmi, hDiv, hNegate, hBitwise,
    hInstanceOf, hStoreGlobal, hDefineNamed,
    hEqual, hEqualStrict, hLess, hGreater, hLessOrEqual, hGreaterOrEqual,
    { 0 or 1. The accumulator stays as it is }
    hToBoolean,
    { From here on they give back where to go on, or nil if that is behind the call. Then the result is in S.Accumulator.
      The first two are for any call and for any jump. }
    hCall, hJump, hConstruct,
    hCallProperty, hCallProperty0, hCallProperty1, hCallProperty2,
    hCallUndefined0, hCallUndefined1, hCallUndefined2,
    { a function is ready }
    hReturn,
    { These are pieces of machine code, which call one of the helpers above if they do not know what to do. They get
      something in registers too. }
    hLoadHandler, hLoadOther, hLoadElement, hStoreElement,
    { as hLoadHandler, for a[name]; and for writing a property that is new, or beside the object }
    hLoadKeyedHandler, hStoreHandler, hDefineHandler,
    { a === b and "if" for values that are no small numbers, and which word typeof gives, as a TTypeOfFlag in rT0 }
    hQuickStrict, hQuickBoolean, hTypeIndex,
    { Calls with so many arguments. The last two take any number of them. }
    hEnterProperty0, hEnterProperty1, hEnterProperty2, hEnterUndefined0, hEnterUndefined1, hEnterUndefined2,
    hEnterProperty, hEnterUndefined);
  TBaselineHelpers = array[TBaselineHelper] of Pointer;

const
  kHasBaseline = kHasMacroAssembler;

  { what the heat of a function has to reach. Each call and each turn of a loop makes it hotter }
  kHotEnough = 400;
  kHeatOfCall = 20;

var
  { who has them sets them before any code is made }
  BaselineHelpers: TBaselineHelpers;
  { False: everything stays in the interpreter }
  IsBaselineOn: Boolean = True;
  { for tests: each function gets code before it runs for the first time }
  IsBaselineAlways: Boolean;

{ Where in the machine code the innermost frame of S goes on, or nil if there is none. A function that has become hot gets
  its code here. }
function CodeToRun(var S: TActivation): Pointer;
{ the function whose frame is at Base has done another turn of a loop: whether it should go on in machine code }
function IsHotNow(Base: PTagged): Boolean; inline;
{ the same without making any code }
function FindCode(Code: PBytecodeArray; Offset: LongInt): Pointer;
{ Runs it until it cannot go on. True if the first function of S has returned; else the interpreter goes on with what S
  says }
function RunCode(var S: TActivation; Address: Pointer): Boolean;
{ for helpers: back to the interpreter, and that the first function of S has returned }
function LeaveAddress: Pointer; inline;
function DoneAddress: Pointer; inline;
{ Where the code of the frame at Base goes on when a call returns, or nil: from the number that the code left there. }
function ResumeAddress(Base: PTagged): Pointer; inline;
{ To be called when no script is running: forgets all code if there was no more room for new one. }
procedure RenewCodeSpace;

implementation

uses
  blaise.platform, v8.bytecodes, v8.contexts, v8.dictionary, v8.globals, v8.heap, v8.ic, v8.isolate, v8.map,
  v8.roots;

type
  { What the code finds through rRoot. }
  TRoot = record
    Helpers: TBaselineHelpers;
    CodeBase, CageBase: PByte;
    { these are where the variables are }
    ValueTop, NativeContext, Terminating, Epoch: Pointer;
    ValueStack, ValueLimit: PTagged;
    { a TManyEntry }
    Many: Pointer;
    Round: LongInt;
  end;

  { at the beginning of the code of a function }
  PCodeHeader = ^TCodeHeader;
  TCodeHeader = record
    { places where it can be entered: how many, and where the list is, from here on }
    Count, List: LongInt;
    Size: LongInt;
    Reserved: LongInt;
  end;

  { in the order of the bytecode }
  PEntryPlace = ^TEntryPlace;
  TEntryPlace = record
    { of the bytecode, and of the machine code from the header on }
    Offset, Position: LongInt;
  end;

  { what a call from code to code has to see to }
  TQuickCall = (
    { nothing }
    kPlain,
    { the function is not strict, so its receiver has to be an object }
    kSloppy,
    { it is a class, or something else that needs the helper }
    kNever);

  TEnterFunction = function(S, Address, Root: Pointer): PtrInt;

const
  { the largest address that any instruction can hold more than makes up for this limit }
  kMostCode = 32 shl 20;
  { how much is made writable at once: at least one page of any system }
  kProtectUnit = 64 * 1024;
  { of bytecode. Longer functions stay in the interpreter }
  kLongestFunction = 24 * 1024;
  { for each byte of bytecode, more than is ever used }
  kRoomPerByte = 48;

  { this one never gets hot }
  kNeverHot = Low(LongInt);

var
  Root: TRoot;
  CodeSize, CodeUsed, EndOfStubs: PtrUInt;
  IsFull, IsReady, HasFailed: Boolean;
  EnterStub: TEnterFunction;
  LeaveStub, DoneStub, ReturnStub: PByte;
  { a piece of code for each helper, which calls it }
  HelperStubs: array[TBaselineHelper] of PByte;
  { used by one compilation after the other }
  M: TMacroAssembler;

{ --- offsets --- }

{ In a value that is the address of an object the address is one too large, which is made up for here. }
function OfItem(Index: LongInt): LongInt; inline;
begin
  Result := LongInt(PtrUInt(@PFixedArray(nil).Items[0])) + Index * kTaggedSize - 1;
end;

{ --- the pieces that exist once --- }

{ From a value to something that can be read from. }
procedure ToPointer(R: TMachineRegister); inline;
begin
  {$ifdef V8_CAGE_BASE}
  { rT5 is not used for values }
  M.Load64(TMachineRegister.rT5, TMachineRegister.rRoot, PtrUInt(@Root.CageBase) - PtrUInt(@Root));
  M.Add64(R, TMachineRegister.rT5);
  {$endif}
end;

{ After the frame has changed: S knows the new one. }
procedure LoadFrame;
begin
  M.Load64(TMachineRegister.rBase, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Base));
  M.Load(TMachineRegister.rFeedback, TMachineRegister.rBase, kFrameFeedback * kTaggedSize);
  ToPointer(TMachineRegister.rFeedback);
end;

{ of a struct }
function OfField(Index: LongInt): LongInt; inline;
begin
  Result := LongInt(PtrUInt(@PStruct(nil).Fields[0])) + Index * kTaggedSize - 1;
end;

{ Map is an address. }
procedure LoadInstanceType(D, Map: TMachineRegister);
begin
  if SizeOf(TInstanceType) = 1 then
    M.LoadByte(D, Map, PtrInt(PtrUInt(@PMap(nil).InstanceType)) - 1)
  else
    M.LoadWord(D, Map, PtrInt(PtrUInt(@PMap(nil).InstanceType)) - 1);
end;

function Here: PByte; inline;
begin
  Result := Root.CodeBase + CodeUsed + M.Position;
end;

{ Reached with a call from the code of a function, with the address of the bytecode in rT0. }
procedure MakeHelperStub(Helper: TBaselineHelper);
var
  Behind: TLabel;
begin
  {$ifdef V8_CAGE_BASE}
  { the code has only the lower half }
  M.Load64(TMachineRegister.rT1, TMachineRegister.rRoot, PtrUInt(@Root.CageBase) - PtrUInt(@Root));
  M.Add64(TMachineRegister.rT0, TMachineRegister.rT1);
  {$endif}
  M.Store64(TMachineRegister.rT0, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).PC));
  M.CallPascal(Ord(Helper) * SizeOf(Pointer));
  if Helper < TBaselineHelper.hCall then
  begin
    if Helper <> TBaselineHelper.hToBoolean then
      M.Move(TMachineRegister.rAcc, TMachineRegister.rT0);
    M.ReturnFromCode;
    Exit;
  end;
  { Either it is done, or another frame goes on. Then the one that called has to know where it goes on itself: as a small
    number, since it stands among values. }
  Behind := M.NewLabel;
  M.TestZero64(TMachineRegister.rT0);
  M.JumpIf(TCondition.cEqual, Behind);
  M.TakeReturnAddress(TMachineRegister.rT1);
  M.Load64(TMachineRegister.rT2, TMachineRegister.rRoot, PtrUInt(@Root.CodeBase) - PtrUInt(@Root));
  M.Sub64(TMachineRegister.rT1, TMachineRegister.rT2);
  M.ShiftLeft(TMachineRegister.rT1, 1);
  M.Store(TMachineRegister.rT1, TMachineRegister.rBase, kFrameResume * kTaggedSize);
  M.DropReturnAddress;
  LoadFrame;
  M.JumpTo(TMachineRegister.rT0);
  M.Bind(Behind);
  M.Load(TMachineRegister.rAcc, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Accumulator));
  M.ReturnFromCode;
end;

{ A function returns what is in the accumulator. The quick way is for a function that was called by the code of another
  one, and not with new. All else is done by the helper. }
procedure MakeReturnStub;
const
  kSpecial = LongWord((kLinkIsConstruct or kLinkIsEntry) shl 1);
var
  Slow: TLabel;
begin
  Slow := M.NewLabel;
  M.Load(TMachineRegister.rT1, TMachineRegister.rBase, kFrameLink * kTaggedSize);
  M.TestImm(TMachineRegister.rT1, kSpecial);
  M.JumpIf(TCondition.cNotEqual, Slow);
  { the frame of the caller }
  M.ShiftRight(TMachineRegister.rT1, 1);
  M.AndImm(TMachineRegister.rT1, kLinkBaseMask);
  M.Load64(TMachineRegister.rT2, TMachineRegister.rRoot, PtrUInt(@Root.ValueStack) - PtrUInt(@Root));
  M.AddressOf(TMachineRegister.rT1, TMachineRegister.rT2, TMachineRegister.rT1);
  M.Load(TMachineRegister.rT0, TMachineRegister.rT1, kFrameResume * kTaggedSize);
  M.CompareImm(TMachineRegister.rT0, 0);
  M.JumpIf(TCondition.cEqual, Slow);
  M.Move64(TMachineRegister.rBase, TMachineRegister.rT1);
  M.Store64(TMachineRegister.rBase, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Base));
  { all behind its registers is free }
  M.Load(TMachineRegister.rT1, TMachineRegister.rBase, kFrameBytecode * kTaggedSize);
  ToPointer(TMachineRegister.rT1);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, PtrInt(PtrUInt(@PBytecodeArray(nil).RegisterCount)) - 1);
  M.AddressOf(TMachineRegister.rT1, TMachineRegister.rBase, TMachineRegister.rT1);
  M.Load64(TMachineRegister.rT2, TMachineRegister.rRoot, PtrUInt(@Root.ValueTop) - PtrUInt(@Root));
  M.Store64(TMachineRegister.rT1, TMachineRegister.rT2, 0);
  { it may be from another page }
  M.Load(TMachineRegister.rT1, TMachineRegister.rBase, kFrameClosure * kTaggedSize);
  ToPointer(TMachineRegister.rT1);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, -1);
  ToPointer(TMachineRegister.rT1);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, PtrInt(PtrUInt(@PMap(nil).NativeContext)) - 1);
  M.Load64(TMachineRegister.rT2, TMachineRegister.rRoot, PtrUInt(@Root.NativeContext) - PtrUInt(@Root));
  M.Store(TMachineRegister.rT1, TMachineRegister.rT2, 0);
  M.Load(TMachineRegister.rFeedback, TMachineRegister.rBase, kFrameFeedback * kTaggedSize);
  ToPointer(TMachineRegister.rFeedback);
  M.ShiftRight(TMachineRegister.rT0, 1);
  M.Load64(TMachineRegister.rT1, TMachineRegister.rRoot, PtrUInt(@Root.CodeBase) - PtrUInt(@Root));
  M.Add64(TMachineRegister.rT0, TMachineRegister.rT1);
  M.JumpTo(TMachineRegister.rT0);

  M.Bind(Slow);
  M.CallCode(HelperStubs[TBaselineHelper.hReturn]);
  LoadFrame;
  M.Load(TMachineRegister.rAcc, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Accumulator));
  M.JumpTo(TMachineRegister.rT0);
end;

{ A property that is not in the object itself. The map was the right one, the object is in rT1, and what the feedback has
  for that map is in rT3: see LoadNamed of v8.ic. }
procedure MakeLoadHandlerStub(Helper: TBaselineHelper);
var
  Slow, IsObject, InObject, Beside, IsNowhere: TLabel;
begin
  Beside := M.NewLabel;
  IsNowhere := M.NewLabel;
  Slow := M.NewLabel;
  IsObject := M.NewLabel;
  InObject := M.NewLabel;
  M.TestImm(TMachineRegister.rT3, 1);
  M.JumpIf(TCondition.cNotEqual, IsObject);
  { a small number: the array beside the object, or the length of an array or a string }
  M.Move(TMachineRegister.rT2, TMachineRegister.rT3);
  M.AndImm(TMachineRegister.rT2, 15);
  M.CompareImm(TMachineRegister.rT2, kOutOfObject shl 1);
  M.JumpIf(TCondition.cEqual, Beside);
  M.CompareImm(TMachineRegister.rT2, kStringLength shl 1);
  M.JumpIf(TCondition.cAbove, Slow);
  M.JumpIf(TCondition.cEqual, IsNowhere);
  M.CompareImm(TMachineRegister.rT2, kArrayLength shl 1);
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.Load(TMachineRegister.rAcc, TMachineRegister.rT1, PtrInt(PtrUInt(@PJSArray(nil).Length)) - 1);
  M.ReturnFromCode;
  { of a string it is a plain number }
  M.Bind(IsNowhere);
  M.Load(TMachineRegister.rAcc, TMachineRegister.rT1, PtrInt(PtrUInt(@PString(nil).Length)) - 1);
  M.ShiftLeft(TMachineRegister.rAcc, 1);
  M.ReturnFromCode;
  IsNowhere := M.NewLabel;
  M.Bind(Beside);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, PtrInt(PtrUInt(@PJSObject(nil).Properties)) - 1);
  ToPointer(TMachineRegister.rT1);
  M.ShiftRight(TMachineRegister.rT3, 4);
  M.LoadIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT3, OfItem(0));
  M.ReturnFromCode;

  { it is in a prototype, and that has not changed if no prototype has }
  M.Bind(IsObject);
  ToPointer(TMachineRegister.rT3);
  M.Load64(TMachineRegister.rT2, TMachineRegister.rRoot, PtrUInt(@Root.Epoch) - PtrUInt(@Root));
  M.Load(TMachineRegister.rT2, TMachineRegister.rT2, 0);
  M.ShiftLeft(TMachineRegister.rT2, 1);
  M.CompareAt(TMachineRegister.rT2, TMachineRegister.rT3, OfField(kHandlerEpoch));
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.Load(TMachineRegister.rT4, TMachineRegister.rT3, OfField(kHandlerPlace));
  M.Load(TMachineRegister.rT1, TMachineRegister.rT3, OfField(kHandlerHolder));
  ToPointer(TMachineRegister.rT1);
  M.Move(TMachineRegister.rT2, TMachineRegister.rT4);
  M.ShiftRight(TMachineRegister.rT4, 4);
  M.AndImm(TMachineRegister.rT2, 15);
  M.JumpIfZero(TMachineRegister.rT2, InObject);
  { the two others that it can be have the same place for the value }
  M.CompareImm(TMachineRegister.rT2, kInDictionary shl 1);
  M.JumpIf(TCondition.cAbove, IsNowhere);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, PtrInt(PtrUInt(@PJSObject(nil).Properties)) - 1);
  ToPointer(TMachineRegister.rT1);
  M.LoadIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT4, OfItem(0));
  M.ReturnFromCode;
  M.Bind(InObject);
  M.LoadIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT4, -1);
  M.ReturnFromCode;
  { it is known that nobody has it }
  M.Bind(IsNowhere);
  M.CompareImm(TMachineRegister.rT2, kNowhere shl 1);
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.MoveImm(TMachineRegister.rAcc, UndefinedValue);
  M.ReturnFromCode;

  M.Bind(Slow);
  M.JumpToCode(HelperStubs[Helper]);
end;

{ Looks for a name in the table that all places with many kinds of objects share: see PlaceInMany of v8.ic. The map is in
  rT2, the name in rT4, and the object, as an address, in rT1. What is known comes into rT3. }
procedure FindInTable(Slow: TLabel);
begin
  M.Move(TMachineRegister.rT3, TMachineRegister.rT2);
  M.ShiftRight(TMachineRegister.rT3, 10);
  M.Xor_(TMachineRegister.rT3, TMachineRegister.rT2);
  M.Xor_(TMachineRegister.rT3, TMachineRegister.rT4);
  M.ShiftRight(TMachineRegister.rT3, 3);
  M.AndImm(TMachineRegister.rT3, kManyCount - 1);
  M.ShiftLeft(TMachineRegister.rT3, 2);
  M.Load64(TMachineRegister.rT6, TMachineRegister.rRoot, PtrUInt(@Root.Many) - PtrUInt(@Root));
  M.AddressOf(TMachineRegister.rT6, TMachineRegister.rT6, TMachineRegister.rT3);
  M.CompareAt(TMachineRegister.rT2, TMachineRegister.rT6, PtrUInt(@TManyEntry(nil^).Map));
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.CompareAt(TMachineRegister.rT4, TMachineRegister.rT6, PtrUInt(@TManyEntry(nil^).Name));
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.Load(TMachineRegister.rT3, TMachineRegister.rT6, PtrUInt(@TManyEntry(nil^).Handler));
end;

{ A property is written. The map was the right one, the object is in rT1, and what the feedback has for that map in rT3:
  see StoreNamed of v8.ic. Either it has a place beside the object, or the object does not have it yet and gets another
  map. Helper does what is not done here. }
procedure MakeStoreHandlerStub(Helper: TBaselineHelper);
var
  Slow, IsObject, InObject: TLabel;
begin
  Slow := M.NewLabel;
  IsObject := M.NewLabel;
  InObject := M.NewLabel;
  M.TestImm(TMachineRegister.rT3, 1);
  M.JumpIf(TCondition.cNotEqual, IsObject);
  M.Move(TMachineRegister.rT2, TMachineRegister.rT3);
  M.AndImm(TMachineRegister.rT2, 15);
  M.CompareImm(TMachineRegister.rT2, kOutOfObject shl 1);
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, PtrInt(PtrUInt(@PJSObject(nil).Properties)) - 1);
  ToPointer(TMachineRegister.rT1);
  M.ShiftRight(TMachineRegister.rT3, 4);
  M.StoreIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT3, OfItem(0));
  M.ReturnFromCode;

  { a new property. That holds as long as no prototype has changed }
  M.Bind(IsObject);
  ToPointer(TMachineRegister.rT3);
  M.Load64(TMachineRegister.rT2, TMachineRegister.rRoot, PtrUInt(@Root.Epoch) - PtrUInt(@Root));
  M.Load(TMachineRegister.rT2, TMachineRegister.rT2, 0);
  M.ShiftLeft(TMachineRegister.rT2, 1);
  M.CompareAt(TMachineRegister.rT2, TMachineRegister.rT3, OfField(kHandlerEpoch));
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.Load(TMachineRegister.rT4, TMachineRegister.rT3, OfField(kHandlerPlace));
  { the new map }
  M.Load(TMachineRegister.rT3, TMachineRegister.rT3, OfField(kHandlerHolder));
  M.Move(TMachineRegister.rT2, TMachineRegister.rT4);
  M.ShiftRight(TMachineRegister.rT4, 4);
  M.AndImm(TMachineRegister.rT2, 15);
  M.JumpIfZero(TMachineRegister.rT2, InObject);
  { setters are for the helper }
  M.CompareImm(TMachineRegister.rT2, kOutOfObject shl 1);
  M.JumpIf(TCondition.cNotEqual, Slow);
  { the array beside it may have to grow }
  M.Load(TMachineRegister.rT2, TMachineRegister.rT1, PtrInt(PtrUInt(@PJSObject(nil).Properties)) - 1);
  ToPointer(TMachineRegister.rT2);
  M.CompareAt(TMachineRegister.rT4, TMachineRegister.rT2, PtrInt(PtrUInt(@PFixedArray(nil).Length)) - 1);
  M.JumpIf(TCondition.cAboveEqual, Slow);
  M.Store(TMachineRegister.rT3, TMachineRegister.rT1, -1);
  M.StoreIndexed(TMachineRegister.rAcc, TMachineRegister.rT2, TMachineRegister.rT4, OfItem(0));
  M.ReturnFromCode;
  M.Bind(InObject);
  M.Store(TMachineRegister.rT3, TMachineRegister.rT1, -1);
  M.StoreIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT4, -1);
  M.ReturnFromCode;

  M.Bind(Slow);
  M.JumpToCode(HelperStubs[Helper]);
end;

{ The type of the object in S comes into D, which may be the same register. }
procedure LoadTypeOf(D, S: TMachineRegister);
begin
  if D <> S then
    M.Move(D, S);
  ToPointer(D);
  M.Load(D, D, -1);
  ToPointer(D);
  LoadInstanceType(D, D);
end;

{ a === b, where a is in rT1 and b in the accumulator, and not both are small numbers. The result is true or false in the
  accumulator. What is left for the helper: numbers with a fraction, BigInts, and strings with the same length of which
  not each is there only once. }
procedure MakeStrictStub;
var
  Slow, IsSame, IsFalse, LeftIsSmi, LeftIsString: TLabel;
begin
  Slow := M.NewLabel;
  IsSame := M.NewLabel;
  IsFalse := M.NewLabel;
  LeftIsSmi := M.NewLabel;
  LeftIsString := M.NewLabel;
  M.Compare(TMachineRegister.rT1, TMachineRegister.rAcc);
  M.JumpIf(TCondition.cEqual, IsSame);
  M.TestImm(TMachineRegister.rT1, 1);
  M.JumpIf(TCondition.cEqual, LeftIsSmi);
  LoadTypeOf(TMachineRegister.rT2, TMachineRegister.rT1);
  M.CompareImm(TMachineRegister.rT2, Ord(FIRST_NONSTRING));
  M.JumpIf(TCondition.cBelow, LeftIsString);
  M.CompareImm(TMachineRegister.rT2, Ord(TInstanceType.HEAP_NUMBER));
  M.JumpIf(TCondition.cEqual, Slow);
  M.CompareImm(TMachineRegister.rT2, Ord(TInstanceType.BIGINT));
  M.JumpIf(TCondition.cEqual, Slow);
  { an object, undefined and so on are the same as nothing else }
  M.Bind(IsFalse);
  M.MoveImm(TMachineRegister.rAcc, FalseValue);
  M.ReturnFromCode;

  { the other one is no small number, so only one with a fraction could be the same: 1.0 is written in either way }
  M.Bind(LeftIsSmi);
  LoadTypeOf(TMachineRegister.rT2, TMachineRegister.rAcc);
  M.CompareImm(TMachineRegister.rT2, Ord(TInstanceType.HEAP_NUMBER));
  M.JumpIf(TCondition.cEqual, Slow);
  M.Jump(IsFalse);

  M.Bind(LeftIsString);
  M.TestImm(TMachineRegister.rAcc, 1);
  M.JumpIf(TCondition.cEqual, IsFalse);
  LoadTypeOf(TMachineRegister.rT3, TMachineRegister.rAcc);
  M.CompareImm(TMachineRegister.rT3, Ord(FIRST_NONSTRING));
  M.JumpIf(TCondition.cAboveEqual, IsFalse);
  { Two that are both there only once are different, as they are not the same. These two types are 0 and 1. }
  M.Or_(TMachineRegister.rT3, TMachineRegister.rT2);
  M.CompareImm(TMachineRegister.rT3, Ord(TInstanceType.INTERNALIZED_TWO_BYTE_STRING));
  M.JumpIf(TCondition.cBelowEqual, IsFalse);
  M.Move(TMachineRegister.rT3, TMachineRegister.rAcc);
  ToPointer(TMachineRegister.rT3);
  ToPointer(TMachineRegister.rT1);
  M.Load(TMachineRegister.rT3, TMachineRegister.rT3, PtrInt(PtrUInt(@PString(nil).Length)) - 1);
  M.CompareAt(TMachineRegister.rT3, TMachineRegister.rT1, PtrInt(PtrUInt(@PString(nil).Length)) - 1);
  M.JumpIf(TCondition.cNotEqual, IsFalse);
  M.Jump(Slow);

  { NaN is not the same as itself }
  M.Bind(IsSame);
  LoadTypeOf(TMachineRegister.rT1, TMachineRegister.rT1);
  M.CompareImm(TMachineRegister.rT1, Ord(TInstanceType.HEAP_NUMBER));
  M.JumpIf(TCondition.cEqual, Slow);
  M.MoveImm(TMachineRegister.rAcc, TrueValue);
  M.ReturnFromCode;

  M.Bind(Slow);
  M.JumpToCode(HelperStubs[TBaselineHelper.hEqualStrict]);
end;

{ What "if" makes of the accumulator, which stays: 0 or 1 in rT0. Numbers that are not small are for the helper. }
procedure MakeBooleanStub;
var
  Slow, IsTrue, IsFalse, IsSmi, IsString: TLabel;
begin
  Slow := M.NewLabel;
  IsTrue := M.NewLabel;
  IsFalse := M.NewLabel;
  IsSmi := M.NewLabel;
  IsString := M.NewLabel;
  M.TestImm(TMachineRegister.rAcc, 1);
  M.JumpIf(TCondition.cEqual, IsSmi);
  M.CompareImm(TMachineRegister.rAcc, NullValue);
  M.JumpIf(TCondition.cEqual, IsFalse);
  M.Move(TMachineRegister.rT1, TMachineRegister.rAcc);
  ToPointer(TMachineRegister.rT1);
  M.Load(TMachineRegister.rT2, TMachineRegister.rT1, -1);
  ToPointer(TMachineRegister.rT2);
  LoadInstanceType(TMachineRegister.rT3, TMachineRegister.rT2);
  M.CompareImm(TMachineRegister.rT3, Ord(FIRST_NONSTRING));
  M.JumpIf(TCondition.cBelow, IsString);
  M.CompareImm(TMachineRegister.rT3, Ord(FIRST_JS_RECEIVER));
  M.JumpIf(TCondition.cBelow, Slow);
  { an object, unless it acts as if it were undefined }
  M.LoadByte(TMachineRegister.rT2, TMachineRegister.rT2, PtrInt(PtrUInt(@PMap(nil).Flags)) - 1);
  M.TestImm(TMachineRegister.rT2, 1 shl Ord(TMapFlag.kIsUndetectable));
  M.JumpIf(TCondition.cNotEqual, IsFalse);
  M.Bind(IsTrue);
  M.MoveImm(TMachineRegister.rT0, 1);
  M.ReturnFromCode;
  M.Bind(IsSmi);
  M.CompareImm(TMachineRegister.rAcc, 0);
  M.JumpIf(TCondition.cNotEqual, IsTrue);
  M.Bind(IsFalse);
  M.MoveImm(TMachineRegister.rT0, 0);
  M.ReturnFromCode;
  M.Bind(IsString);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, PtrInt(PtrUInt(@PString(nil).Length)) - 1);
  M.JumpIfZero(TMachineRegister.rT1, IsFalse);
  M.Jump(IsTrue);
  M.Bind(Slow);
  M.JumpToCode(HelperStubs[TBaselineHelper.hToBoolean]);
end;

{ Which word typeof has for the accumulator, which stays: see HasTypeOf of v8.runtime_object. }
procedure MakeTypeStub;
var
  Labels: array[TTypeOfFlag] of TLabel;
  Flag: TTypeOfFlag;
begin
  for Flag := Low(Flag) to High(Flag) do
    Labels[Flag] := M.NewLabel;
  M.TestImm(TMachineRegister.rAcc, 1);
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kNumber]);
  M.CompareImm(TMachineRegister.rAcc, UndefinedValue);
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kUndefined]);
  { the word for null is object }
  M.CompareImm(TMachineRegister.rAcc, NullValue);
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kObject]);
  M.CompareImm(TMachineRegister.rAcc, TrueValue);
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kBoolean]);
  M.CompareImm(TMachineRegister.rAcc, FalseValue);
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kBoolean]);
  M.Move(TMachineRegister.rT2, TMachineRegister.rAcc);
  ToPointer(TMachineRegister.rT2);
  M.Load(TMachineRegister.rT2, TMachineRegister.rT2, -1);
  ToPointer(TMachineRegister.rT2);
  LoadInstanceType(TMachineRegister.rT1, TMachineRegister.rT2);
  M.CompareImm(TMachineRegister.rT1, Ord(FIRST_NONSTRING));
  M.JumpIf(TCondition.cBelow, Labels[TTypeOfFlag.kString]);
  M.CompareImm(TMachineRegister.rT1, Ord(TInstanceType.SYMBOL));
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kSymbol]);
  M.CompareImm(TMachineRegister.rT1, Ord(TInstanceType.HEAP_NUMBER));
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kNumber]);
  M.CompareImm(TMachineRegister.rT1, Ord(TInstanceType.BIGINT));
  M.JumpIf(TCondition.cEqual, Labels[TTypeOfFlag.kBigInt]);
  M.CompareImm(TMachineRegister.rT1, Ord(FIRST_JS_RECEIVER));
  M.JumpIf(TCondition.cBelow, Labels[TTypeOfFlag.kOther]);
  M.LoadByte(TMachineRegister.rT2, TMachineRegister.rT2, PtrInt(PtrUInt(@PMap(nil).Flags)) - 1);
  M.TestImm(TMachineRegister.rT2, 1 shl Ord(TMapFlag.kIsUndetectable));
  M.JumpIf(TCondition.cNotEqual, Labels[TTypeOfFlag.kUndefined]);
  M.TestImm(TMachineRegister.rT2, 1 shl Ord(TMapFlag.kIsCallable));
  M.JumpIf(TCondition.cNotEqual, Labels[TTypeOfFlag.kFunction]);
  M.Jump(Labels[TTypeOfFlag.kObject]);
  for Flag := Low(Flag) to High(Flag) do
  begin
    M.Bind(Labels[Flag]);
    M.MoveImm(TMachineRegister.rT0, Ord(Flag));
    M.ReturnFromCode;
  end;
end;

{ The map, in rT2, is not the one that the feedback has. rT1 has the object, rT3 where the feedback is, in bytes from
  rFeedback on, and rT4 the name. Perhaps there is a list of up to four maps, or
    the table for all the others knows it. }
procedure MakeLoadOtherStub;
var
  Slow, InTable, Again, Found, Simple, Other: TLabel;
begin
  Slow := M.NewLabel;
  InTable := M.NewLabel;
  Again := M.NewLabel;
  Found := M.NewLabel;
  Simple := M.NewLabel;
  Other := M.NewLabel;
  M.Add64(TMachineRegister.rT3, TMachineRegister.rFeedback);
  M.Load(TMachineRegister.rT3, TMachineRegister.rT3, 0);
  M.CompareImm(TMachineRegister.rT3, TheHoleValue);
  M.JumpIf(TCondition.cEqual, InTable);
  M.JumpIfZero(TMachineRegister.rT3, Slow);
  ToPointer(TMachineRegister.rT3);
  M.Load(TMachineRegister.rT6, TMachineRegister.rT3, -1);
  M.CompareImm(TMachineRegister.rT6, Maps[TInstanceType.FIXED_ARRAY]);
  M.JumpIf(TCondition.cNotEqual, Slow);
  { pairs of a map and what is known for it }
  M.Load(TMachineRegister.rT6, TMachineRegister.rT3, PtrInt(PtrUInt(@PFixedArray(nil).Length)) - 1);
  M.Bind(Again);
  M.CompareAt(TMachineRegister.rT2, TMachineRegister.rT3, OfItem(0));
  M.JumpIf(TCondition.cEqual, Found);
  M.AddImm64(TMachineRegister.rT3, 2 * kTaggedSize);
  M.AddImm(TMachineRegister.rT6, -2);
  M.JumpIf(TCondition.cGreater, Again);
  M.Jump(Slow);
  M.Bind(Found);
  M.Load(TMachineRegister.rT3, TMachineRegister.rT3, OfItem(1));
  M.Bind(Simple);
  { the usual case once more: a field of the object itself }
  M.TestImm(TMachineRegister.rT3, 15);
  M.JumpIf(TCondition.cNotEqual, Other);
  M.ShiftRight(TMachineRegister.rT3, 4);
  M.LoadIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT3, -1);
  M.ReturnFromCode;
  M.Bind(Other);
  M.JumpToCode(HelperStubs[TBaselineHelper.hLoadHandler]);

  { see PlaceInMany }
  M.Bind(InTable);
  FindInTable(Slow);
  M.Jump(Simple);
  M.Bind(Slow);
  M.JumpToCode(HelperStubs[TBaselineHelper.hLoadNamed]);
end;

{ A call from code to code. rT1 has the function, rT2 the receiver, and rT3 and rT4 the arguments. This does what
  PrepareCall, Enter and PushFrame of v8.interpreter do, if the function has machine code; if not, they do it. }
procedure MakeEnterStub(Helper: TBaselineHelper);
const
  rClosure = TMachineRegister.rT1;
  rReceiver = TMachineRegister.rT2;
  rCode = TMachineRegister.rT6;
  rNew = TMachineRegister.rT7;
  rFree = TMachineRegister.rT8;
var
  Count, Size: LongInt;
  IsUndefined, IsAny: Boolean;
  Slow, IsPlain, IsSloppy, Enough, Again, Done: TLabel;
begin
  { any number of arguments. Then rT3 has how many, and rT4 where the first one is }
  IsAny := Helper >= TBaselineHelper.hEnterProperty;
  IsUndefined := (Helper >= TBaselineHelper.hEnterUndefined0) and (Helper <> TBaselineHelper.hEnterProperty);
  if IsAny then
    Count := 0
  else if IsUndefined then
    Count := Ord(Helper) - Ord(TBaselineHelper.hEnterUndefined0)
  else
    Count := Ord(Helper) - Ord(TBaselineHelper.hEnterProperty0);
  { of the bytecode }
  if IsAny then
    Size := 5
  else
    Size := Count + 4 - Ord(IsUndefined);
  Slow := M.NewLabel;
  IsPlain := M.NewLabel;
  IsSloppy := M.NewLabel;
  Enough := M.NewLabel;

  { --- can it be done here? Nothing is changed yet --- }
  M.TestImm(rClosure, 1);
  M.JumpIf(TCondition.cEqual, Slow);
  M.Move64(rNew, rClosure);
  ToPointer(rNew);
  M.Load(rFree, rNew, -1);
  ToPointer(rFree);
  LoadInstanceType(rFree, rFree);
  M.CompareImm(rFree, Ord(TInstanceType.JS_FUNCTION));
  M.JumpIf(TCondition.cNotEqual, Slow);
  { it has run before }
  M.Load(rFree, rNew, PtrInt(PtrUInt(@PJSFunction(nil).FeedbackCell)) - 1);
  M.JumpIfZero(rFree, Slow);
  ToPointer(rFree);
  M.Load(rFree, rFree, PtrInt(PtrUInt(@PFeedbackCell(nil).Value)) - 1);
  M.JumpIfZero(rFree, Slow);
  M.Load(rNew, rNew, PtrInt(PtrUInt(@PJSFunction(nil).Shared)) - 1);
  ToPointer(rNew);
  M.Load(rCode, rNew, PtrInt(PtrUInt(@PSharedFunctionInfo(nil).FunctionData)) - 1);
  { a small number is a function of Pascal, or it is not compiled yet }
  M.TestImm(rCode, 1);
  M.JumpIf(TCondition.cEqual, Slow);
  ToPointer(rCode);
  M.Load(rFree, TMachineRegister.rRoot, PtrUInt(@Root.Round) - PtrUInt(@Root));
  M.CompareAt(rFree, rCode, PtrInt(PtrUInt(@PBytecodeArray(nil).Round)) - 1);
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.Load(rFree, rCode, PtrInt(PtrUInt(@PBytecodeArray(nil).QuickCall)) - 1);
  M.CompareImm(rFree, Ord(TQuickCall.kSloppy));
  M.JumpIf(TCondition.cAbove, Slow);
  M.JumpIf(TCondition.cEqual, IsSloppy);
  if IsUndefined then
    M.MoveImm(rReceiver, UndefinedValue);
  M.Bind(IsPlain);

  { --- the arguments that were not given are undefined --- }
  M.LoadWord(rFree, rNew, PtrInt(PtrUInt(@PSharedFunctionInfo(nil).FormalParameterCount)) - 1);
  M.Load64(rNew, TMachineRegister.rRoot, PtrUInt(@Root.ValueTop) - PtrUInt(@Root));
  M.Load64(rNew, rNew, 0);
  if IsAny then
    M.Sub(rFree, TMachineRegister.rT3)
  else
    M.AddImm(rFree, -Count);
  M.JumpIf(TCondition.cLessEqual, Enough);
  Again := M.NewLabel;
  M.Bind(Again);
  M.StoreImm(UndefinedValue, rNew, 0);
  M.AddImm64(rNew, kTaggedSize);
  M.AddImm(rFree, -1);
  M.JumpIf(TCondition.cGreater, Again);
  M.Bind(Enough);
  if IsAny then
  begin
    { the others, the last one first. rT4 is behind it then }
    Again := M.NewLabel;
    Done := M.NewLabel;
    M.AddressOf(TMachineRegister.rT4, TMachineRegister.rT4, TMachineRegister.rT3);
    M.Move(rFree, TMachineRegister.rT3);
    M.JumpIfZero(rFree, Done);
    M.Bind(Again);
    M.AddImm64(TMachineRegister.rT4, -kTaggedSize);
    M.Load(TMachineRegister.rT5, TMachineRegister.rT4, 0);
    M.Store(TMachineRegister.rT5, rNew, 0);
    M.AddImm64(rNew, kTaggedSize);
    M.AddImm(rFree, -1);
    M.JumpIf(TCondition.cGreater, Again);
    M.Bind(Done);
  end;
  { where the registers of the new frame begin }
  M.AddImm64(rNew, (Count + kFrameFixedSize) * kTaggedSize);
  M.Load(rFree, rCode, PtrInt(PtrUInt(@PBytecodeArray(nil).RegisterCount)) - 1);
  M.AddressOf(rFree, rNew, rFree);
  M.Load64(TMachineRegister.rT5, TMachineRegister.rRoot, PtrUInt(@Root.ValueLimit) - PtrUInt(@Root));
  M.Compare64(rFree, TMachineRegister.rT5);
  M.JumpIf(TCondition.cAbove, Slow);

  { --- from here on nothing can go wrong. The new frame --- }
  M.Load64(TMachineRegister.rT5, TMachineRegister.rRoot, PtrUInt(@Root.ValueTop) - PtrUInt(@Root));
  M.Store64(rFree, TMachineRegister.rT5, 0);
  if Count > 0 then
    M.Store(TMachineRegister.rT3, rNew, kFrameFirstArgument * kTaggedSize);
  if Count > 1 then
    M.Store(TMachineRegister.rT4, rNew, (kFrameFirstArgument - 1) * kTaggedSize);
  M.Store(rReceiver, rNew, kFrameReceiver * kTaggedSize);
  M.StoreImm(0, rNew, kFrameResume * kTaggedSize);
  { the link: how long the bytecode is, and which value of the stack the old frame begins with. The distance is in
    bytes, so one shift makes a small number of it }
  M.Move64(rFree, TMachineRegister.rBase);
  M.Load64(TMachineRegister.rT5, TMachineRegister.rRoot, PtrUInt(@Root.ValueStack) - PtrUInt(@Root));
  M.Sub64(rFree, TMachineRegister.rT5);
  M.ShiftRight(rFree, 1);
  M.AddImm(rFree, Size shl (kLinkLengthShift + 1));
  M.Store(rFree, rNew, kFrameLink * kTaggedSize);
  M.Store(rClosure, rNew, kFrameClosure * kTaggedSize);
  if IsAny then
  begin
    M.ShiftLeft(TMachineRegister.rT3, 1);
    M.Store(TMachineRegister.rT3, rNew, kFrameArgumentCount * kTaggedSize);
  end
  else
    M.StoreImm(Smi(Count), rNew, kFrameArgumentCount * kTaggedSize);
  M.StoreImm(0, rNew, kFrameOffset * kTaggedSize);
  { rCode is an address, whose lower half is the value }
  {$ifdef V8_CAGE_BASE}
  M.Load64(TMachineRegister.rT5, TMachineRegister.rRoot, PtrUInt(@Root.CageBase) - PtrUInt(@Root));
  M.Move64(rFree, rCode);
  M.Sub64(rFree, TMachineRegister.rT5);
  M.Store(rFree, rNew, kFrameBytecode * kTaggedSize);
  {$else}
  M.Store(rCode, rNew, kFrameBytecode * kTaggedSize);
  {$endif}
  ToPointer(rClosure);
  M.Load(rFree, rClosure, PtrInt(PtrUInt(@PJSFunction(nil).Context)) - 1);
  M.Store(rFree, rNew, kFrameContext * kTaggedSize);

  { --- the old one: where it is, for messages of errors, and where it goes on --- }
  M.Load(rFree, TMachineRegister.rBase, kFrameBytecode * kTaggedSize);
  M.Sub(TMachineRegister.rT0, rFree);
  M.AddImm(TMachineRegister.rT0, 1 - LongInt(PtrUInt(@PBytecodeArray(nil).Bytes)));
  M.ShiftLeft(TMachineRegister.rT0, 1);
  M.Store(TMachineRegister.rT0, TMachineRegister.rBase, kFrameOffset * kTaggedSize);
  M.TakeReturnAddress(TMachineRegister.rT0);
  M.Load64(TMachineRegister.rT4, TMachineRegister.rRoot, PtrUInt(@Root.CodeBase) - PtrUInt(@Root));
  M.Sub64(TMachineRegister.rT0, TMachineRegister.rT4);
  M.ShiftLeft(TMachineRegister.rT0, 1);
  M.Store(TMachineRegister.rT0, TMachineRegister.rBase, kFrameResume * kTaggedSize);
  M.DropReturnAddress;

  { --- and over to it --- }
  M.Move64(TMachineRegister.rBase, rNew);
  M.Store64(rNew, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Base));
  M.Load(rFree, rClosure, PtrInt(PtrUInt(@PJSFunction(nil).FeedbackCell)) - 1);
  ToPointer(rFree);
  M.Load(TMachineRegister.rFeedback, rFree, PtrInt(PtrUInt(@PFeedbackCell(nil).Value)) - 1);
  M.Store(TMachineRegister.rFeedback, rNew, kFrameFeedback * kTaggedSize);
  ToPointer(TMachineRegister.rFeedback);
  M.Load(rFree, rClosure, -1);
  ToPointer(rFree);
  M.Load(rFree, rFree, PtrInt(PtrUInt(@PMap(nil).NativeContext)) - 1);
  M.Load64(TMachineRegister.rT0, TMachineRegister.rRoot, PtrUInt(@Root.NativeContext) - PtrUInt(@Root));
  M.Store(rFree, TMachineRegister.rT0, 0);
  { its registers are undefined }
  M.Load(rFree, rCode, PtrInt(PtrUInt(@PBytecodeArray(nil).RegisterCount)) - 1);
  Again := M.NewLabel;
  Done := M.NewLabel;
  M.MoveImm(TMachineRegister.rT0, UndefinedValue);
  M.JumpIfZero(rFree, Done);
  M.Bind(Again);
  M.Store(TMachineRegister.rT0, rNew, 0);
  M.AddImm64(rNew, kTaggedSize);
  M.AddImm(rFree, -1);
  M.JumpIf(TCondition.cNotEqual, Again);
  M.Bind(Done);
  M.Load(TMachineRegister.rT0, rCode, PtrInt(PtrUInt(@PBytecodeArray(nil).Machine)) - 1);
  M.Add64(TMachineRegister.rT0, TMachineRegister.rT4);
  M.AddImm64(TMachineRegister.rT0, SizeOf(TCodeHeader));
  M.JumpTo(TMachineRegister.rT0);

  { --- "this" of a function that is not strict --- }
  M.Bind(IsSloppy);
  if IsUndefined then
  begin
    { the window of the function }
    M.Move64(rReceiver, rClosure);
    ToPointer(rReceiver);
    M.Load(rReceiver, rReceiver, -1);
    ToPointer(rReceiver);
    M.Load(rReceiver, rReceiver, PtrInt(PtrUInt(@PMap(nil).NativeContext)) - 1);
    ToPointer(rReceiver);
    M.Load(rReceiver, rReceiver, OfItem(Ord(TNativeSlot.sGlobalProxy)));
  end
  else
  begin
    M.TestImm(rReceiver, 1);
    M.JumpIf(TCondition.cEqual, Slow);
    M.Move64(rFree, rReceiver);
    ToPointer(rFree);
    M.Load(rFree, rFree, -1);
    ToPointer(rFree);
    LoadInstanceType(rFree, rFree);
    M.CompareImm(rFree, Ord(FIRST_JS_RECEIVER));
    M.JumpIf(TCondition.cBelow, Slow);
  end;
  M.Jump(IsPlain);
  M.Bind(Slow);
  if IsAny then
    if IsUndefined then
      M.JumpToCode(HelperStubs[TBaselineHelper.hCall])
    else
      M.JumpToCode(HelperStubs[TBaselineHelper.hCallProperty])
  else
    M.JumpToCode(HelperStubs[TBaselineHelper(Ord(TBaselineHelper.hCallProperty0) + Ord(Helper) -
      Ord(TBaselineHelper.hEnterProperty0))]);
end;

{ a[i], where a is in rT1. For reading, i is in the accumulator; for writing it is in rT2, and the value in the
  accumulator. Only for elements that are there already. }
procedure MakeElementStub(IsStore: Boolean);
const
  kHelperOf: array[Boolean] of TBaselineHelper = (TBaselineHelper.hLoadKeyed, TBaselineHelper.hStoreKeyed);
var
  Slow, IsIndex, Other: TLabel;
begin
  Slow := M.NewLabel;
  if not IsStore then
  begin
    { o[name]. If the string is there only once, and is known not to be the number of an element, the table for all
      kinds of objects may have it. }
    IsIndex := M.NewLabel;
    Other := M.NewLabel;
    M.TestImm(TMachineRegister.rAcc, 1);
    M.JumpIf(TCondition.cEqual, IsIndex);
    M.TestImm(TMachineRegister.rT1, 1);
    M.JumpIf(TCondition.cEqual, Slow);
    M.Move(TMachineRegister.rT4, TMachineRegister.rAcc);
    M.Move(TMachineRegister.rT2, TMachineRegister.rAcc);
    ToPointer(TMachineRegister.rT2);
    M.Load(TMachineRegister.rT3, TMachineRegister.rT2, PtrInt(PtrUInt(@PName(nil).Hash)) - 1);
    M.AndImm(TMachineRegister.rT3, kHashIsKnown or kHashIsIndex);
    M.CompareImm(TMachineRegister.rT3, kHashIsKnown);
    M.JumpIf(TCondition.cNotEqual, Slow);
    M.Load(TMachineRegister.rT2, TMachineRegister.rT2, -1);
    ToPointer(TMachineRegister.rT2);
    LoadInstanceType(TMachineRegister.rT2, TMachineRegister.rT2);
    M.CompareImm(TMachineRegister.rT2, Ord(TInstanceType.INTERNALIZED_TWO_BYTE_STRING));
    M.JumpIf(TCondition.cAbove, Slow);
    ToPointer(TMachineRegister.rT1);
    M.Load(TMachineRegister.rT2, TMachineRegister.rT1, -1);
    FindInTable(Slow);
    M.TestImm(TMachineRegister.rT3, 15);
    M.JumpIf(TCondition.cNotEqual, Other);
    M.ShiftRight(TMachineRegister.rT3, 4);
    M.LoadIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT3, -1);
    M.ReturnFromCode;
    M.Bind(Other);
    M.JumpToCode(HelperStubs[TBaselineHelper.hLoadKeyedHandler]);
    M.Bind(IsIndex);
    M.Move(TMachineRegister.rT2, TMachineRegister.rAcc);
  end;
  { below 0 the highest bit is 1 }
  M.TestImm(TMachineRegister.rT2, LongWord($80000001));
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.TestImm(TMachineRegister.rT1, 1);
  M.JumpIf(TCondition.cEqual, Slow);
  ToPointer(TMachineRegister.rT1);
  M.Load(TMachineRegister.rT3, TMachineRegister.rT1, -1);
  ToPointer(TMachineRegister.rT3);
  LoadInstanceType(TMachineRegister.rT3, TMachineRegister.rT3);
  M.CompareImm(TMachineRegister.rT3, Ord(TInstanceType.JS_GLOBAL_OBJECT));
  M.JumpIf(TCondition.cBelow, Slow);
  M.Load(TMachineRegister.rT1, TMachineRegister.rT1, PtrInt(PtrUInt(@PJSObject(nil).Elements)) - 1);
  ToPointer(TMachineRegister.rT1);
  M.Load(TMachineRegister.rT3, TMachineRegister.rT1, -1);
  M.CompareImm(TMachineRegister.rT3, Maps[TInstanceType.FIXED_ARRAY]);
  M.JumpIf(TCondition.cNotEqual, Slow);
  M.ShiftRight(TMachineRegister.rT2, 1);
  M.CompareAt(TMachineRegister.rT2, TMachineRegister.rT1, PtrInt(PtrUInt(@PFixedArray(nil).Length)) - 1);
  M.JumpIf(TCondition.cAboveEqual, Slow);
  M.LoadIndexed(TMachineRegister.rT3, TMachineRegister.rT1, TMachineRegister.rT2, OfItem(0));
  M.CompareImm(TMachineRegister.rT3, TheHoleValue);
  M.JumpIf(TCondition.cEqual, Slow);
  if IsStore then
    M.StoreIndexed(TMachineRegister.rAcc, TMachineRegister.rT1, TMachineRegister.rT2, OfItem(0))
  else
    M.Move(TMachineRegister.rAcc, TMachineRegister.rT3);
  M.ReturnFromCode;
  M.Bind(Slow);
  M.JumpToCode(HelperStubs[kHelperOf[IsStore]]);
end;

{ How Pascal gets into the code and out again. }
procedure MakeStubs;
var
  Helper: TBaselineHelper;
  Address: PByte;
begin
  Address := Here;
  @EnterStub := Address;
  M.EnterFromPascal;
  LoadFrame;
  M.Load(TMachineRegister.rAcc, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Accumulator));
  M.JumpTo(TMachineRegister.rT0);
  LeaveStub := Here;
  M.Store(TMachineRegister.rAcc, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Accumulator));
  M.MoveImm(TMachineRegister.rT0, 0);
  M.LeaveToPascal;
  DoneStub := Here;
  M.Store(TMachineRegister.rAcc, TMachineRegister.rActivation, PtrUInt(@PActivation(nil).Accumulator));
  M.MoveImm(TMachineRegister.rT0, 1);
  M.LeaveToPascal;
  { a call of Pascal has to come from something that was called itself }
  HelperStubs[TBaselineHelper.hReturn] := Here;
  M.CallPascal(Ord(TBaselineHelper.hReturn) * SizeOf(Pointer));
  M.ReturnFromCode;
  ReturnStub := Here;
  MakeReturnStub;
  for Helper := Low(Helper) to Pred(TBaselineHelper.hReturn) do
  begin
    HelperStubs[Helper] := Here;
    MakeHelperStub(Helper);
  end;
  HelperStubs[TBaselineHelper.hLoadHandler] := Here;
  MakeLoadHandlerStub(TBaselineHelper.hLoadNamed);
  HelperStubs[TBaselineHelper.hLoadKeyedHandler] := Here;
  MakeLoadHandlerStub(TBaselineHelper.hLoadKeyed);
  HelperStubs[TBaselineHelper.hStoreHandler] := Here;
  MakeStoreHandlerStub(TBaselineHelper.hStoreNamed);
  HelperStubs[TBaselineHelper.hDefineHandler] := Here;
  MakeStoreHandlerStub(TBaselineHelper.hDefineNamed);
  HelperStubs[TBaselineHelper.hQuickStrict] := Here;
  MakeStrictStub;
  HelperStubs[TBaselineHelper.hQuickBoolean] := Here;
  MakeBooleanStub;
  HelperStubs[TBaselineHelper.hTypeIndex] := Here;
  MakeTypeStub;
  HelperStubs[TBaselineHelper.hLoadOther] := Here;
  MakeLoadOtherStub;
  HelperStubs[TBaselineHelper.hLoadElement] := Here;
  MakeElementStub(False);
  HelperStubs[TBaselineHelper.hStoreElement] := Here;
  MakeElementStub(True);
  for Helper := TBaselineHelper.hEnterProperty0 to TBaselineHelper.hEnterUndefined do
  begin
    HelperStubs[Helper] := Here;
    MakeEnterStub(Helper);
  end;
end;

{ --- the room for code --- }

{ Memory can either be written or be run, never both at the same time. }
function MakeWritable(From, Size: PtrUInt; IsWritable: Boolean): Boolean;
const
  kAccess: array[Boolean] of TPlatformAccess = (paReadExecute, paReadWrite);
var
  First, Last: PtrUInt;
begin
  First := From and not PtrUInt(kProtectUnit - 1);
  Last := (From + Size + kProtectUnit - 1) and not PtrUInt(kProtectUnit - 1);
  if Last > CodeSize then
    Last := CodeSize;
  Result := PlatformProtect(Root.CodeBase + First, Last - First, kAccess[IsWritable]);
end;

{ The first time. If the system does not allow it, all stays in the interpreter. }
function Prepare: Boolean;
const
  kStubRoom = 32 * 1024;
var
  Memory: Int64;
begin
  if IsReady or HasFailed then
    Exit(IsReady);
  HasFailed := True;
  { a small computer gets less }
  CodeSize := kMostCode;
  Memory := PlatformMemory;
  if (Memory > 0) and (Memory div 64 < CodeSize) then
    CodeSize := (Memory div 64 + kProtectUnit) and not PtrUInt(kProtectUnit - 1);
  Root.CodeBase := PlatformMap(CodeSize);
  if Root.CodeBase = nil then
    Exit(False);
  Move(BaselineHelpers, Root.Helpers, SizeOf(BaselineHelpers));
  {$ifdef V8_CAGE_BASE}
  Root.CageBase := CageBase;
  {$endif}
  Root.ValueTop := @ValueTop;
  Root.NativeContext := @CurrentNativeContext;
  Root.Terminating := @IsTerminating;
  Root.Epoch := @PrototypeEpoch;
  Root.ValueStack := ValueStack;
  Root.ValueLimit := ValueLimit;
  Root.Many := @Many[TAccessMode.kRead, 0];
  { goes up when all code is forgotten. 0 means none }
  Root.Round := 1;
  { an address of 0 means that there is none, so nothing begins at 0 }
  CodeUsed := 64;
  M.Init(Root.CodeBase + CodeUsed, kStubRoom);
  MakeStubs;
  if not M.Finish or not MakeWritable(0, kStubRoom, False) then
    Exit(False);
  CodeUsed := (CodeUsed + M.Position + 63) and not PtrUInt(63);
  EndOfStubs := CodeUsed;
  HasFailed := False;
  IsReady := True;
  Result := True;
end;

procedure RenewCodeSpace;
begin
  if not IsFull then
    Exit;
  { The stubs stay. All functions have to get hot anew, as nobody knows which of them are still of use. }
  IsFull := False;
  Inc(Root.Round);
  CodeUsed := EndOfStubs;
end;

{ --- one function --- }

type
  { a helper that is called at the end of the code, so that the usual way has no jumps }
  TSlowCall = record
    Start, Back: TLabel;
    Helper: TBaselineHelper;
    { of the bytecode }
    Offset: LongInt;
    { the jump behind a comparison is done here once more, for the result of the helper. 0: there is none }
    WhenTrue, WhenFalse: TLabel;
  end;

var
  { the function that is being compiled }
  Source: PBytecodeArray;
  Constants: PTagged;
  { for each byte of the bytecode: the label of what jumps there, or 0, and whether the code can be entered there }
  Targets: array of TLabel;
  IsEntry: array of Boolean;
  Slow: array of TSlowCall;
  SlowCount: LongInt;
  { the bytecode that is being compiled: where it begins, with its prefix, and where its operands are and their size }
  Current, Operands, Scale: LongInt;
  Code_: TBytecode;

{ --- operands --- }

function ReadUnsigned(At_, Size: LongInt): LongWord; inline;
begin
  case Size of
    1: Result := Source.Bytes[At_];
    2: Result := unaligned(PWord(@Source.Bytes[At_])^);
  else
    Result := unaligned(PLongWord(@Source.Bytes[At_])^);
  end;
end;

{ All operands in front of these have the same size. That holds for every bytecode that is not left to a helper. }
function Unsigned(Index: LongInt): LongWord; inline;
begin
  Result := ReadUnsigned(Operands + Index * Scale, Scale);
end;

function Signed(Index: LongInt): LongInt; inline;
begin
  case Scale of
    1: Result := ShortInt(Source.Bytes[Operands + Index]);
    2: Result := SmallInt(ReadUnsigned(Operands + Index * 2, 2));
  else
    Result := LongInt(ReadUnsigned(Operands + Index * 4, 4));
  end;
end;

{ the place of a register in the frame, in bytes }
function RegisterAt(Index: LongInt): LongInt; inline;
begin
  Result := (kRegisterFileStart - Signed(Index)) * kTaggedSize;
end;

function ConstantAt(Index: LongInt): TTagged; inline;
begin
  Result := Constants[Unsigned(Index)];
end;

{ of the feedback. Item 0 has something else in it }
function SlotAt(Index: LongInt): LongInt; inline;
begin
  Result := OfItem(LongInt(Unsigned(Index)) + 1);
end;

{ --- labels --- }

function LabelAt(Offset: LongInt): TLabel;
begin
  if Targets[Offset] = 0 then
    Targets[Offset] := M.NewLabel;
  Result := Targets[Offset];
end;

{ Where the jump at Current goes. }
function JumpTarget: LongInt;
begin
  if IsJumpImmediate(Code_) then
    Result := LongInt(Unsigned(0))
  else
    Result := SmiValue(ConstantAt(0));
  { counted from the bytecode itself, behind its prefix }
  if Code_ = TBytecode.kJumpLoop then
    Result := -Result;
  Inc(Result, Operands - 1);
end;

{ --- calls of helpers --- }

procedure CallHelper(Helper: TBaselineHelper);
var
  Place: LongWord;
begin
  { this piece of code knows how long the bytecode is }
  if (Scale > 1) and (Helper = TBaselineHelper.hEnterProperty) then
    Helper := TBaselineHelper.hCallProperty
  else if (Scale > 1) and (Helper = TBaselineHelper.hEnterUndefined) then
    Helper := TBaselineHelper.hCall
  else if (Scale > 1) and (Helper >= TBaselineHelper.hEnterProperty0) then
    Helper := TBaselineHelper(Ord(Helper) - Ord(TBaselineHelper.hEnterProperty0) + Ord(TBaselineHelper.hCallProperty0));
  { only the lower half of the address, which is all there is: see MakeHelperStub }
  Place := LongWord(PtrUInt(@Source.Bytes[Current]));
  {$ifdef V8_CAGE_BASE}
  Dec(Place, LongWord(PtrUInt(CageBase)));
  {$endif}
  M.MoveImm(TMachineRegister.rT0, Place);
  M.CallCode(HelperStubs[Helper]);
end;

{ A place where the current bytecode is done by a helper instead. It goes on behind it, which is Back. }
function SlowWay(Helper: TBaselineHelper; Back: TLabel): TLabel;
begin
  if SlowCount >= Length(Slow) then
    SetLength(Slow, SlowCount * 2 + 64);
  Result := M.NewLabel;
  Slow[SlowCount].Start := Result;
  Slow[SlowCount].Back := Back;
  Slow[SlowCount].Helper := Helper;
  Slow[SlowCount].Offset := Current;
  Slow[SlowCount].WhenTrue := 0;
  Slow[SlowCount].WhenFalse := 0;
  Inc(SlowCount);
end;

procedure SetCurrent(Offset: LongInt); forward;

procedure MakeSlowWays;
var
  I: LongInt;
begin
  for I := 0 to SlowCount - 1 do
  begin
    M.Bind(Slow[I].Start);
    SetCurrent(Slow[I].Offset);
    if Slow[I].Helper = TBaselineHelper.hLoadOther then
    begin
      M.MoveImm(TMachineRegister.rT3, SlotAt(2));
      M.MoveImm(TMachineRegister.rT4, ConstantAt(1));
    end;
    CallHelper(Slow[I].Helper);
    if Slow[I].Helper = TBaselineHelper.hQuickBoolean then
    begin
      M.TestImm(TMachineRegister.rT0, 1);
      M.JumpIf(TCondition.cNotEqual, Slow[I].WhenTrue);
      M.Jump(Slow[I].WhenFalse);
    end
    else if Slow[I].WhenTrue <> 0 then
    begin
      M.CompareImm(TMachineRegister.rAcc, TrueValue);
      M.JumpIf(TCondition.cEqual, Slow[I].WhenTrue);
      M.Jump(Slow[I].WhenFalse);
    end
    else
      M.Jump(Slow[I].Back);
  end;
end;

{ --- groups of bytecodes --- }

const
  rAcc = TMachineRegister.rAcc;
  rBase = TMachineRegister.rBase;
  rFeedback = TMachineRegister.rFeedback;
  rRoot = TMachineRegister.rRoot;
  rT0 = TMachineRegister.rT0;
  rT1 = TMachineRegister.rT1;
  rT2 = TMachineRegister.rT2;
  rT3 = TMachineRegister.rT3;

{ The context that the first and the third operand name, in rT1. }
procedure FindContext;
var
  I: LongInt;
begin
  M.Load(rT1, rBase, RegisterAt(0));
  ToPointer(rT1);
  for I := 1 to Unsigned(2) do
  begin
    M.Load(rT1, rT1, OfItem(kContextPrevious));
    ToPointer(rT1);
  end;
end;

{ Object.name, for objects that look like the last one: the feedback has their map, and where the value is. In rT1 is
  then the object and in rT3 the number of the value in it. }
procedure FindField(SlowLabel, MapLabel, OtherLabel: TLabel);
begin
  M.Load(rT1, rBase, RegisterAt(0));
  M.TestImm(rT1, 1);
  M.JumpIf(TCondition.cEqual, SlowLabel);
  ToPointer(rT1);
  M.Load(rT2, rT1, -1);
  M.CompareAt(rT2, rFeedback, SlotAt(2));
  M.JumpIf(TCondition.cNotEqual, MapLabel);
  M.Load(rT3, rFeedback, SlotAt(2) + kTaggedSize);
  { the lowest bits say that it is a field in the object itself: see v8.ic }
  M.TestImm(rT3, 15);
  M.JumpIf(TCondition.cNotEqual, OtherLabel);
  M.ShiftRight(rT3, 4);
end;

{ let, const and var outside of all functions. The usual case is a cell that has the value of a property of the global
  object. }
procedure LoadGlobalQuickly(SlowLabel: TLabel);
begin
  M.Load(rT1, rFeedback, SlotAt(1));
  { 0 at first }
  M.TestImm(rT1, 1);
  M.JumpIf(TCondition.cEqual, SlowLabel);
  ToPointer(rT1);
  M.Load(rT2, rT1, -1);
  M.CompareImm(rT2, Maps[TInstanceType.PROPERTY_CELL]);
  M.JumpIf(TCondition.cNotEqual, SlowLabel);
  M.Load(rT2, rT1, PtrInt(PtrUInt(@PPropertyCell(nil).Details)) - 1);
  M.TestImm(rT2, kAccessorBit shl 1);
  M.JumpIf(TCondition.cNotEqual, SlowLabel);
  M.Load(rT2, rT1, PtrInt(PtrUInt(@PPropertyCell(nil).Value)) - 1);
  M.CompareImm(rT2, TheHoleValue);
  M.JumpIf(TCondition.cEqual, SlowLabel);
  M.Move(rAcc, rT2);
end;

{ The first operand in rT1. Goes to SlowLabel unless it and the accumulator are both small numbers. }
procedure LoadSmis(SlowLabel: TLabel);
begin
  M.Load(rT1, rBase, RegisterAt(0));
  M.Move(rT2, rT1);
  M.Or_(rT2, rAcc);
  M.TestImm(rT2, 1);
  M.JumpIf(TCondition.cNotEqual, SlowLabel);
end;

procedure CheckSmi(SlowLabel: TLabel);
begin
  M.TestImm(rAcc, 1);
  M.JumpIf(TCondition.cNotEqual, SlowLabel);
end;

{ The last comparison becomes true or false. If a jump comes next that asks for it, and nobody jumps to that, both are
  one. Then the result is where that jump is compiled, and Next moves behind it. SlowIndex: the slow way of the
  comparison, or -1. }
procedure MakeBoolean(Condition: TCondition; var Next: LongInt; SlowIndex: LongInt);
const
  kOpposite: array[TCondition] of TCondition = (TCondition.cNotEqual, TCondition.cEqual, TCondition.cGreaterEqual,
    TCondition.cLess, TCondition.cLessEqual, TCondition.cGreater, TCondition.cAboveEqual, TCondition.cBelow,
    TCondition.cBelowEqual, TCondition.cAbove, TCondition.cNoOverflow, TCondition.cOverflow);
var
  Jump_, Behind: TLabel;
  IsIfTrue: Boolean;
begin
  if (Next < Source.Length) and (Targets[Next] = 0) and
    (TBytecode(Source.Bytes[Next]) in [TBytecode.kJumpIfTrue, TBytecode.kJumpIfFalse]) then
  begin
    SetCurrent(Next);
    IsIfTrue := Code_ = TBytecode.kJumpIfTrue;
    Jump_ := LabelAt(JumpTarget);
    Inc(Next, 2);
    Behind := M.NewLabel;
    { the accumulator still gets the value, as in a && b }
    if not IsIfTrue then
      Condition := kOpposite[Condition];
    M.MoveImm(rAcc, ToBoolean_(IsIfTrue));
    M.JumpIf(Condition, Jump_);
    M.MoveImm(rAcc, ToBoolean_(not IsIfTrue));
    M.Bind(Behind);
    if SlowIndex >= 0 then
    begin
      Slow[SlowIndex].WhenTrue := Behind;
      Slow[SlowIndex].WhenFalse := Behind;
      if IsIfTrue then
        Slow[SlowIndex].WhenTrue := Jump_
      else
        Slow[SlowIndex].WhenFalse := Jump_;
    end;
    Exit;
  end;
  Behind := M.NewLabel;
  M.MoveImm(rAcc, TrueValue);
  M.JumpIf(Condition, Behind);
  M.MoveImm(rAcc, FalseValue);
  M.Bind(Behind);
  if SlowIndex >= 0 then
    Slow[SlowIndex].Back := Behind;
end;

{ Small numbers can be compared as they are. }
procedure CompareQuickly(Condition: TCondition; Helper: TBaselineHelper; var Next: LongInt);
var
  Index: LongInt;
begin
  Index := SlowCount;
  LoadSmis(SlowWay(Helper, 0));
  M.Compare(rT1, rAcc);
  MakeBoolean(Condition, Next, Index);
end;

{ Jumps to one of the two labels, by what "if" makes of the accumulator. Both are labels of their own, as the helper
  jumps there too. }
procedure BranchOnBoolean(WhenTrue, WhenFalse: TLabel);
var
  Index: LongInt;
begin
  M.CompareImm(rAcc, TrueValue);
  M.JumpIf(TCondition.cEqual, WhenTrue);
  M.CompareImm(rAcc, FalseValue);
  M.JumpIf(TCondition.cEqual, WhenFalse);
  M.CompareImm(rAcc, UndefinedValue);
  M.JumpIf(TCondition.cEqual, WhenFalse);
  Index := SlowCount;
  M.Jump(SlowWay(TBaselineHelper.hQuickBoolean, 0));
  Slow[Index].WhenTrue := WhenTrue;
  Slow[Index].WhenFalse := WhenFalse;
end;

{ --- the bytecodes --- }

{ Reads what is at Offset. Afterwards Operands is behind the bytecode itself. }
procedure SetCurrent(Offset: LongInt);
begin
  Current := Offset;
  Code_ := TBytecode(Source.Bytes[Offset]);
  Scale := 1;
  if Code_ in [TBytecode.kWide, TBytecode.kExtraWide] then
  begin
    Scale := 2;
    if Code_ = TBytecode.kExtraWide then
      Scale := 4;
    Inc(Offset);
    Code_ := TBytecode(Source.Bytes[Offset]);
  end;
  Operands := Offset + 1;
end;

{ of the current one with its operands }
function EndOfCurrent: LongInt; inline;
const
  kScales: array[1..4] of TOperandScale = (TOperandScale.kSingle, TOperandScale.kDouble, TOperandScale.kDouble,
    TOperandScale.kQuadruple);
begin
  Result := Operands - 1 + BytecodeSize(Code_, kScales[Scale]);
end;

{ First of all, once through everything: where jumps go, and where the interpreter may want to go on in the code. }
procedure FindTargets;
var
  At_, I, J: LongInt;
  H: PHandlerEntry;
  V: TTagged;
begin
  if Length(Targets) < Source.Length + 1 then
  begin
    SetLength(Targets, Source.Length + 256);
    SetLength(IsEntry, Source.Length + 256);
  end;
  FillChar(Targets[0], (Source.Length + 1) * SizeOf(TLabel), 0);
  FillChar(IsEntry[0], Source.Length + 1, 0);
  At_ := 0;
  while At_ < Source.Length do
  begin
    SetCurrent(At_);
    if IsJump(Code_) then
    begin
      I := JumpTarget;
      LabelAt(I);
      { a function that runs for long gets its code in the middle of a loop }
      if Code_ = TBytecode.kJumpLoop then
        IsEntry[I] := True;
    end
    else if IsSwitch(Code_) then
    begin
      LabelAt(EndOfCurrent);
      IsEntry[EndOfCurrent] := True;
      { where the cases are. The numbers stand in the constants; the hole is where there is none }
      if Code_ = TBytecode.kSwitchOnSmiNoFeedback then
        for J := 0 to LongInt(Unsigned(1)) - 1 do
        begin
          V := Constants[LongInt(Unsigned(0)) + J];
          if V <> TheHoleValue then
          begin
            LabelAt(Operands - 1 + SmiValue(V));
            IsEntry[Operands - 1 + SmiValue(V)] := True;
          end;
        end
      else
        for J := 0 to LongInt(Unsigned(2)) - 1 do
        begin
          V := Constants[LongInt(Unsigned(1)) + J];
          LabelAt(Operands - 1 + SmiValue(V));
          IsEntry[Operands - 1 + SmiValue(V)] := True;
        end;
    end;
    At_ := EndOfCurrent;
  end;
  { what is thrown goes to one of these }
  H := @PByteArray(At(Source.Handlers)).Bytes[0];
  for I := 1 to PByteArray(At(Source.Handlers)).Length div SizeOf(THandlerEntry) do
  begin
    LabelAt(H.Target);
    IsEntry[H.Target] := True;
    Inc(H);
  end;
end;

{ Next: where the bytecode after it is }
procedure CompileOne(var Next: LongInt);
var
  Back, L, Other: TLabel;
  Value: LongInt;
begin
  case Code_ of
    { --- values --- }
    TBytecode.kLdar: M.Load(rAcc, rBase, RegisterAt(0));
    TBytecode.kLdaZero: M.MoveImm(rAcc, 0);
    TBytecode.kLdaSmi:
      if IsValidSmi(Signed(0)) then
        M.MoveImm(rAcc, Smi(Signed(0)))
      else
        CallHelper(TBaselineHelper.hStep);
    TBytecode.kLdaUndefined: M.MoveImm(rAcc, UndefinedValue);
    TBytecode.kLdaNull: M.MoveImm(rAcc, NullValue);
    TBytecode.kLdaTheHole: M.MoveImm(rAcc, TheHoleValue);
    TBytecode.kLdaTrue: M.MoveImm(rAcc, TrueValue);
    TBytecode.kLdaFalse: M.MoveImm(rAcc, FalseValue);
    { objects never move, so their addresses can stand in the code. The bytecode keeps them }
    TBytecode.kLdaConstant: M.MoveImm(rAcc, ConstantAt(0));
    TBytecode.kStar: M.Store(rAcc, rBase, RegisterAt(0));
    TBytecode.kStar15..TBytecode.kStar0:
      M.Store(rAcc, rBase, (Ord(TBytecode.kStar0) - Ord(Code_)) * kTaggedSize);
    TBytecode.kMov:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        M.Store(rT1, rBase, RegisterAt(1));
      end;

    { --- variables --- }
    TBytecode.kLdaContextSlotNoCell, TBytecode.kLdaContextSlot, TBytecode.kLdaImmutableContextSlot:
      begin
        FindContext;
        M.Load(rAcc, rT1, OfItem(Unsigned(1)));
      end;
    TBytecode.kStaContextSlotNoCell, TBytecode.kStaContextSlot:
      begin
        FindContext;
        M.Store(rAcc, rT1, OfItem(Unsigned(1)));
      end;
    TBytecode.kLdaCurrentContextSlotNoCell, TBytecode.kLdaCurrentContextSlot,
    TBytecode.kLdaImmutableCurrentContextSlot:
      begin
        M.Load(rT1, rBase, kFrameContext * kTaggedSize);
        ToPointer(rT1);
        M.Load(rAcc, rT1, OfItem(Unsigned(0)));
      end;
    TBytecode.kStaCurrentContextSlotNoCell, TBytecode.kStaCurrentContextSlot:
      begin
        M.Load(rT1, rBase, kFrameContext * kTaggedSize);
        ToPointer(rT1);
        M.Store(rAcc, rT1, OfItem(Unsigned(0)));
      end;
    TBytecode.kPushContext:
      begin
        M.Load(rT1, rBase, kFrameContext * kTaggedSize);
        M.Store(rT1, rBase, RegisterAt(0));
        M.Store(rAcc, rBase, kFrameContext * kTaggedSize);
      end;
    TBytecode.kPopContext:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        M.Store(rT1, rBase, kFrameContext * kTaggedSize);
      end;
    TBytecode.kLdaGlobal:
      begin
        Back := M.NewLabel;
        LoadGlobalQuickly(SlowWay(TBaselineHelper.hLoadGlobal, Back));
        M.Bind(Back);
      end;
    TBytecode.kThrowReferenceErrorIfHole, TBytecode.kThrowSuperNotCalledIfHole:
      begin
        Back := M.NewLabel;
        M.CompareImm(rAcc, TheHoleValue);
        M.JumpIf(TCondition.cEqual, SlowWay(TBaselineHelper.hStep, Back));
        M.Bind(Back);
      end;

    { --- properties --- }
    TBytecode.kGetNamedProperty:
      begin
        Back := M.NewLabel;
        FindField(SlowWay(TBaselineHelper.hLoadNamed, Back), SlowWay(TBaselineHelper.hLoadOther, Back),
          SlowWay(TBaselineHelper.hLoadHandler, Back));
        M.LoadIndexed(rAcc, rT1, rT3, -1);
        M.Bind(Back);
      end;
    TBytecode.kSetNamedProperty:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hStoreNamed, Back);
        FindField(L, L, SlowWay(TBaselineHelper.hStoreHandler, Back));
        M.StoreIndexed(rAcc, rT1, rT3, -1);
        M.Bind(Back);
      end;
    TBytecode.kGetKeyedProperty:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        CallHelper(TBaselineHelper.hLoadElement);
      end;
    TBytecode.kSetKeyedProperty:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        M.Load(rT2, rBase, RegisterAt(1));
        CallHelper(TBaselineHelper.hStoreElement);
      end;

    { In a literal. Its model has the property already, so this only writes the value. Otherwise the next object takes the
      same way from map to map }
    TBytecode.kDefineNamedOwnProperty:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hDefineNamed, Back);
        FindField(L, L, SlowWay(TBaselineHelper.hDefineHandler, Back));
        M.StoreIndexed(rAcc, rT1, rT3, -1);
        M.Bind(Back);
      end;
    TBytecode.kStaGlobal: CallHelper(TBaselineHelper.hStoreGlobal);

    { --- operators --- }
    { small numbers have a 0 as their lowest bit, so they can be added as they are }
    TBytecode.kAdd:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hAdd, Back);
        LoadSmis(L);
        M.Add(rT1, rAcc);
        M.JumpIf(TCondition.cOverflow, L);
        M.Move(rAcc, rT1);
        M.Bind(Back);
      end;
    TBytecode.kSub:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hSub, Back);
        LoadSmis(L);
        M.Sub(rT1, rAcc);
        M.JumpIf(TCondition.cOverflow, L);
        M.Move(rAcc, rT1);
        M.Bind(Back);
      end;
    { one of the two has to lose its shift. 0 is left to the helper, as it may be -0 }
    TBytecode.kMul:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hMul, Back);
        LoadSmis(L);
        M.Move(rT2, rAcc);
        M.ShiftRightSigned(rT2, 1);
        M.Multiply(rT1, rT2, L);
        M.JumpIfZero(rT1, L);
        M.Move(rAcc, rT1);
        M.Bind(Back);
      end;
    TBytecode.kAddSmi, TBytecode.kSubSmi, TBytecode.kInc, TBytecode.kDec:
      begin
        Back := M.NewLabel;
        case Code_ of
          TBytecode.kAddSmi, TBytecode.kSubSmi: Value := Signed(0);
        else
          Value := 1;
        end;
        if Code_ in [TBytecode.kSubSmi, TBytecode.kDec] then
          Value := -Value;
        case Code_ of
          TBytecode.kAddSmi: L := SlowWay(TBaselineHelper.hAddSmi, Back);
          TBytecode.kSubSmi: L := SlowWay(TBaselineHelper.hSubSmi, Back);
        else
          L := SlowWay(TBaselineHelper.hStep, Back);
        end;
        if Abs(Int64(Value)) < 1 shl 29 then
        begin
          CheckSmi(L);
          M.Move(rT1, rAcc);
          M.AddImm(rT1, Value * 2);
          M.JumpIf(TCondition.cOverflow, L);
          M.Move(rAcc, rT1);
        end
        else
          M.Jump(L);
        M.Bind(Back);
      end;
    TBytecode.kBitwiseOr:
      begin
        Back := M.NewLabel;
        LoadSmis(SlowWay(TBaselineHelper.hBitwise, Back));
        M.Move(rAcc, rT2);
        M.Bind(Back);
      end;
    TBytecode.kBitwiseAnd, TBytecode.kBitwiseXor:
      begin
        Back := M.NewLabel;
        LoadSmis(SlowWay(TBaselineHelper.hBitwise, Back));
        if Code_ = TBytecode.kBitwiseAnd then
          M.And_(rAcc, rT1)
        else
          M.Xor_(rAcc, rT1);
        M.Bind(Back);
      end;
    TBytecode.kBitwiseOrSmi, TBytecode.kBitwiseAndSmi, TBytecode.kBitwiseXorSmi:
      if IsValidSmi(Signed(0)) then
      begin
        Back := M.NewLabel;
        CheckSmi(SlowWay(TBaselineHelper.hBitwise, Back));
        M.MoveImm(rT1, Smi(Signed(0)));
        case Code_ of
          TBytecode.kBitwiseOrSmi: M.Or_(rAcc, rT1);
          TBytecode.kBitwiseAndSmi: M.And_(rAcc, rT1);
        else
          M.Xor_(rAcc, rT1);
        end;
        M.Bind(Back);
      end
      else
        CallHelper(TBaselineHelper.hBitwise);
    { what is shifted out on the right includes the bit that is always 0 }
    TBytecode.kShiftRightSmi:
      begin
        Back := M.NewLabel;
        CheckSmi(SlowWay(TBaselineHelper.hStep, Back));
        Value := Signed(0) and 31;
        if Value > 0 then
        begin
          M.ShiftRightSigned(rAcc, Value);
          M.AndImm(rAcc, LongWord(-2));
        end;
        M.Bind(Back);
      end;
    { only if nothing is lost on the left }
    TBytecode.kShiftLeftSmi:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hStep, Back);
        CheckSmi(L);
        Value := Signed(0) and 31;
        if Value > 0 then
        begin
          M.Move(rT1, rAcc);
          M.ShiftLeft(rT1, Value);
          M.Move(rT2, rT1);
          M.ShiftRightSigned(rT2, Value);
          M.Compare(rT2, rAcc);
          M.JumpIf(TCondition.cNotEqual, L);
          M.Move(rAcc, rT1);
        end;
        M.Bind(Back);
      end;
    { from two bits on it is always a small number }
    TBytecode.kShiftRightLogicalSmi:
      begin
        Value := Signed(0) and 31;
        if Value < 2 then
          CallHelper(TBaselineHelper.hStep)
        else
        begin
          Back := M.NewLabel;
          CheckSmi(SlowWay(TBaselineHelper.hStep, Back));
          M.ShiftRightSigned(rAcc, 1);
          M.ShiftRight(rAcc, Value);
          M.ShiftLeft(rAcc, 1);
          M.Bind(Back);
        end;
      end;
    { the number to be shifted in rT2, and by how much in rT1 }
    TBytecode.kShiftLeft, TBytecode.kShiftRight, TBytecode.kShiftRightLogical:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hStep, Back);
        LoadSmis(L);
        M.Move(rT2, rT1);
        M.Move(rT1, rAcc);
        M.ShiftRight(rT1, 1);
        case Code_ of
          TBytecode.kShiftRight:
            begin
              M.ShiftRightSignedByT1(rT2);
              M.AndImm(rT2, LongWord(-2));
            end;
          TBytecode.kShiftLeft:
            begin
              M.ShiftRightSigned(rT2, 1);
              M.ShiftLeftByT1(rT2);
              { twice that is the small number, if it fits }
              M.Move(rT3, rT2);
              M.Add(rT2, rT3);
              M.JumpIf(TCondition.cOverflow, L);
            end;
        else
          M.ShiftRightSigned(rT2, 1);
          M.ShiftRightByT1(rT2);
          M.TestImm(rT2, LongWord($C0000000));
          M.JumpIf(TCondition.cNotEqual, L);
          M.ShiftLeft(rT2, 1);
        end;
        M.Move(rAcc, rT2);
        M.Bind(Back);
      end;
    { 0 would be -0, and the smallest one has no opposite }
    TBytecode.kNegate:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hNegate, Back);
        CheckSmi(L);
        M.JumpIfZero(rAcc, L);
        M.MoveImm(rT1, 0);
        M.Sub(rT1, rAcc);
        M.JumpIf(TCondition.cOverflow, L);
        M.Move(rAcc, rT1);
        M.Bind(Back);
      end;
    TBytecode.kDiv: CallHelper(TBaselineHelper.hDiv);
    TBytecode.kMulSmi:
      begin
        Back := M.NewLabel;
        L := SlowWay(TBaselineHelper.hStep, Back);
        CheckSmi(L);
        M.MoveImm(rT2, LongWord(Signed(0)));
        M.Move(rT1, rAcc);
        M.Multiply(rT1, rT2, L);
        M.JumpIfZero(rT1, L);
        M.Move(rAcc, rT1);
        M.Bind(Back);
      end;
    TBytecode.kToBooleanLogicalNot:
      begin
        Back := M.NewLabel;
        L := M.NewLabel;
        Other := M.NewLabel;
        BranchOnBoolean(Other, L);
        M.Bind(L);
        M.MoveImm(rAcc, TrueValue);
        M.Jump(Back);
        M.Bind(Other);
        M.MoveImm(rAcc, FalseValue);
        M.Bind(Back);
      end;
    TBytecode.kBitwiseNot:
      begin
        Back := M.NewLabel;
        CheckSmi(SlowWay(TBaselineHelper.hStep, Back));
        M.MoveImm(rT1, LongWord(-2));
        M.Xor_(rAcc, rT1);
        M.Bind(Back);
      end;
    TBytecode.kToNumber, TBytecode.kToNumeric:
      begin
        Back := M.NewLabel;
        CheckSmi(SlowWay(TBaselineHelper.hStep, Back));
        M.Bind(Back);
      end;
    TBytecode.kLogicalNot:
      begin
        M.CompareImm(rAcc, TrueValue);
        MakeBoolean(TCondition.cNotEqual, Next, -1);
      end;

    { --- comparisons --- }
    TBytecode.kTestReferenceEqual:
      begin
        M.CompareAt(rAcc, rBase, RegisterAt(0));
        MakeBoolean(TCondition.cEqual, Next, -1);
      end;
    TBytecode.kTestNull:
      begin
        M.CompareImm(rAcc, NullValue);
        MakeBoolean(TCondition.cEqual, Next, -1);
      end;
    TBytecode.kTestUndefined:
      begin
        M.CompareImm(rAcc, UndefinedValue);
        MakeBoolean(TCondition.cEqual, Next, -1);
      end;
    { undefined and null. All else is not, but for an object of the browser that says so in its map }
    TBytecode.kTestUndetectable:
      begin
        Back := M.NewLabel;
        L := M.NewLabel;
        M.Move(rT1, rAcc);
        M.MoveImm(rAcc, TrueValue);
        M.CompareImm(rT1, UndefinedValue);
        M.JumpIf(TCondition.cEqual, Back);
        M.CompareImm(rT1, NullValue);
        M.JumpIf(TCondition.cEqual, Back);
        { true and false share their map with those two }
        M.CompareImm(rT1, TrueValue);
        M.JumpIf(TCondition.cEqual, L);
        M.CompareImm(rT1, FalseValue);
        M.JumpIf(TCondition.cEqual, L);
        M.TestImm(rT1, 1);
        M.JumpIf(TCondition.cEqual, L);
        ToPointer(rT1);
        M.Load(rT1, rT1, -1);
        ToPointer(rT1);
        M.LoadByte(rT1, rT1, PtrInt(PtrUInt(@PMap(nil).Flags)) - 1);
        M.TestImm(rT1, 1 shl Ord(TMapFlag.kIsUndetectable));
        M.JumpIf(TCondition.cNotEqual, Back);
        M.Bind(L);
        M.MoveImm(rAcc, FalseValue);
        M.Bind(Back);
      end;
    TBytecode.kTestEqual: CompareQuickly(TCondition.cEqual, TBaselineHelper.hEqual, Next);
    TBytecode.kTestEqualStrict: CompareQuickly(TCondition.cEqual, TBaselineHelper.hQuickStrict, Next);
    TBytecode.kTestLessThan: CompareQuickly(TCondition.cLess, TBaselineHelper.hLess, Next);
    TBytecode.kTestGreaterThan: CompareQuickly(TCondition.cGreater, TBaselineHelper.hGreater, Next);
    TBytecode.kTestLessThanOrEqual: CompareQuickly(TCondition.cLessEqual, TBaselineHelper.hLessOrEqual, Next);
    TBytecode.kTestGreaterThanOrEqual:
      CompareQuickly(TCondition.cGreaterEqual, TBaselineHelper.hGreaterOrEqual, Next);

    TBytecode.kTestTypeOf:
      begin
        Value := Source.Bytes[Current + 1];
        CallHelper(TBaselineHelper.hTypeIndex);
        M.CompareImm(rT0, Value);
        MakeBoolean(TCondition.cEqual, Next, -1);
      end;
    TBytecode.kTestInstanceOf: CallHelper(TBaselineHelper.hInstanceOf);

    { --- jumps --- }
    TBytecode.kJump, TBytecode.kJumpConstant: M.Jump(LabelAt(JumpTarget));
    { the only way back, so here a script that runs for too long can be stopped }
    TBytecode.kJumpLoop:
      begin
        M.Load64(rT1, rRoot, PtrUInt(@Root.Terminating) - PtrUInt(@Root));
        M.LoadByte(rT1, rT1, 0);
        M.TestImm(rT1, 1);
        M.JumpIf(TCondition.cEqual, LabelAt(JumpTarget));
        CallHelper(TBaselineHelper.hStep);
      end;
    TBytecode.kJumpIfTrue, TBytecode.kJumpIfTrueConstant, TBytecode.kJumpIfFalse, TBytecode.kJumpIfFalseConstant,
    TBytecode.kJumpIfNull, TBytecode.kJumpIfNullConstant, TBytecode.kJumpIfUndefined,
    TBytecode.kJumpIfUndefinedConstant:
      begin
        case Code_ of
          TBytecode.kJumpIfTrue, TBytecode.kJumpIfTrueConstant: M.CompareImm(rAcc, TrueValue);
          TBytecode.kJumpIfFalse, TBytecode.kJumpIfFalseConstant: M.CompareImm(rAcc, FalseValue);
          TBytecode.kJumpIfNull, TBytecode.kJumpIfNullConstant: M.CompareImm(rAcc, NullValue);
        else
          M.CompareImm(rAcc, UndefinedValue);
        end;
        M.JumpIf(TCondition.cEqual, LabelAt(JumpTarget));
      end;
    TBytecode.kJumpIfNotNull, TBytecode.kJumpIfNotNullConstant:
      begin
        M.CompareImm(rAcc, NullValue);
        M.JumpIf(TCondition.cNotEqual, LabelAt(JumpTarget));
      end;
    TBytecode.kJumpIfNotUndefined, TBytecode.kJumpIfNotUndefinedConstant:
      begin
        M.CompareImm(rAcc, UndefinedValue);
        M.JumpIf(TCondition.cNotEqual, LabelAt(JumpTarget));
      end;
    TBytecode.kJumpIfUndefinedOrNull, TBytecode.kJumpIfUndefinedOrNullConstant:
      begin
        M.CompareImm(rAcc, UndefinedValue);
        M.JumpIf(TCondition.cEqual, LabelAt(JumpTarget));
        M.CompareImm(rAcc, NullValue);
        M.JumpIf(TCondition.cEqual, LabelAt(JumpTarget));
      end;
    TBytecode.kJumpIfToBooleanTrue, TBytecode.kJumpIfToBooleanTrueConstant:
      begin
        L := M.NewLabel;
        BranchOnBoolean(LabelAt(JumpTarget), L);
        M.Bind(L);
      end;
    TBytecode.kJumpIfToBooleanFalse, TBytecode.kJumpIfToBooleanFalseConstant:
      begin
        L := M.NewLabel;
        BranchOnBoolean(L, LabelAt(JumpTarget));
        M.Bind(L);
      end;
    TBytecode.kJumpIfForInDone, TBytecode.kJumpIfForInDoneConstant:
      begin
        M.Load(rT1, rBase, RegisterAt(1));
        M.CompareAt(rT1, rBase, RegisterAt(2));
        M.JumpIf(TCondition.cEqual, LabelAt(JumpTarget));
      end;
    TBytecode.kForInStep:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        M.AddImm(rT1, 2);
        M.Store(rT1, rBase, RegisterAt(0));
      end;
    { all objects have a type from this one on }
    TBytecode.kJumpIfJSReceiver, TBytecode.kJumpIfJSReceiverConstant:
      begin
        L := M.NewLabel;
        M.TestImm(rAcc, 1);
        M.JumpIf(TCondition.cEqual, L);
        M.Move(rT1, rAcc);
        ToPointer(rT1);
        M.Load(rT1, rT1, -1);
        ToPointer(rT1);
        LoadInstanceType(rT1, rT1);
        M.CompareImm(rT1, Ord(FIRST_JS_RECEIVER));
        M.JumpIf(TCondition.cAboveEqual, LabelAt(JumpTarget));
        M.Bind(L);
      end;
    { the helper says where it goes on }
    TBytecode.kSwitchOnSmiNoFeedback, TBytecode.kSwitchOnGeneratorState: CallHelper(TBaselineHelper.hJump);

    { --- calls --- }
    { what is before the dot is the first one of the list }
    TBytecode.kCallProperty, TBytecode.kCallAnyReceiver:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        M.Load(rT2, rBase, RegisterAt(1));
        M.MoveImm(rT3, Unsigned(2) - 1);
        M.Move64(TMachineRegister.rT4, rBase);
        M.AddImm64(TMachineRegister.rT4, RegisterAt(1) + kTaggedSize);
        CallHelper(TBaselineHelper.hEnterProperty);
      end;
    TBytecode.kCallUndefinedReceiver:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        M.MoveImm(rT3, Unsigned(2));
        M.Move64(TMachineRegister.rT4, rBase);
        M.AddImm64(TMachineRegister.rT4, RegisterAt(1));
        CallHelper(TBaselineHelper.hEnterUndefined);
      end;
    TBytecode.kCallProperty0, TBytecode.kCallProperty1, TBytecode.kCallProperty2:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        M.Load(rT2, rBase, RegisterAt(1));
        Value := Ord(Code_) - Ord(TBytecode.kCallProperty0);
        if Value > 0 then
          M.Load(rT3, rBase, RegisterAt(2));
        if Value > 1 then
          M.Load(TMachineRegister.rT4, rBase, RegisterAt(3));
        CallHelper(TBaselineHelper(Ord(TBaselineHelper.hEnterProperty0) + Value));
      end;
    TBytecode.kCallUndefinedReceiver0, TBytecode.kCallUndefinedReceiver1, TBytecode.kCallUndefinedReceiver2:
      begin
        M.Load(rT1, rBase, RegisterAt(0));
        Value := Ord(Code_) - Ord(TBytecode.kCallUndefinedReceiver0);
        if Value > 0 then
          M.Load(rT3, rBase, RegisterAt(1));
        if Value > 1 then
          M.Load(TMachineRegister.rT4, rBase, RegisterAt(2));
        CallHelper(TBaselineHelper(Ord(TBaselineHelper.hEnterUndefined0) + Value));
      end;
    TBytecode.kCallWithSpread, TBytecode.kCallJSRuntime,
    TBytecode.kConstructWithSpread, TBytecode.kConstructForwardAllArgs:
      CallHelper(TBaselineHelper.hCall);
    TBytecode.kConstruct: CallHelper(TBaselineHelper.hConstruct);
    TBytecode.kReturn: M.JumpToCode(ReturnStub);
    { the helper puts the registers away, and then it is like a return }
    TBytecode.kSuspendGenerator:
      begin
        CallHelper(TBaselineHelper.hStep);
        M.JumpToCode(ReturnStub);
      end;
    TBytecode.kDebugger, TBytecode.kIncBlockCounter: ;
  else
    CallHelper(TBaselineHelper.hStep);
  end;
end;

{ False if it is too long, or if there is no room. }
function Compile(Code: PBytecodeArray; Info: PSharedFunctionInfo): Boolean;
var
  Header: PCodeHeader;
  Entry: PEntryPlace;
  I, Next, Room: LongInt;
begin
  if not kHasMacroAssembler or IsFull or (Code.Length > kLongestFunction) or not Prepare then
    Exit(False);
  Room := Code.Length * kRoomPerByte + 1024;
  if CodeUsed + Room > CodeSize then
  begin
    IsFull := True;
    Exit(False);
  end;
  if not MakeWritable(CodeUsed, Room, True) then
    Exit(False);
  Source := Code;
  Constants := @FixedArray(Code.Constants).Items[0];
  SlowCount := 0;
  Header := PCodeHeader(Root.CodeBase + CodeUsed);
  { the places are counted from the header on, so the code begins behind it }
  M.Init(PByte(Header), Room);
  M.Skip(SizeOf(TCodeHeader));
  FindTargets;
  Next := 0;
  while Next < Source.Length do
  begin
    SetCurrent(Next);
    if Targets[Next] <> 0 then
      M.Bind(Targets[Next]);
    Next := EndOfCurrent;
    CompileOne(Next);
  end;
  MakeSlowWays;
  M.Align(8);
  Result := M.Finish;
  if Result then
  begin
    { the list of places where it can be entered }
    Header.List := M.Position;
    Header.Count := 0;
    Entry := PEntryPlace(PByte(Header) + Header.List);
    for I := 1 to Source.Length - 1 do
      if IsEntry[I] and (PByte(Entry) + SizeOf(TEntryPlace) <= PByte(Header) + Room) then
      begin
        Entry.Offset := I;
        Entry.Position := M.PositionOf(Targets[I]);
        Inc(Entry);
        Inc(Header.Count);
      end;
    Header.Size := PByte(Entry) - PByte(Header);
    { how other code may call it }
    if IsClassConstructor(TFunctionKind(Info.Kind)) or (Code.NewTargetOrGenerator <> kNoNewTargetRegister) or
      (Info.FormalParameterCount > 255) then
      Code.QuickCall := Ord(TQuickCall.kNever)
    else if TSharedFlag.kIsStrict in Info.Flags then
      Code.QuickCall := Ord(TQuickCall.kPlain)
    else
      Code.QuickCall := Ord(TQuickCall.kSloppy);
    Code.Machine := CodeUsed;
    Code.Round := Root.Round;
    CodeUsed := (CodeUsed + Header.Size + 63) and not PtrUInt(63);
  end;
  if not MakeWritable(PByte(Header) - Root.CodeBase, Room, False) then
    { nothing can be run any more }
    RunError(216);
end;


{ --- running it --- }

function FindCode(Code: PBytecodeArray; Offset: LongInt): Pointer;
var
  H: PCodeHeader;
  List: PEntryPlace;
  First, Last, Middle: LongInt;
begin
  if (Code.Machine = 0) or (Code.Round <> Root.Round) then
    Exit(nil);
  H := PCodeHeader(Root.CodeBase + Code.Machine);
  if Offset = 0 then
    Exit(PByte(H) + SizeOf(TCodeHeader));
  List := PEntryPlace(PByte(H) + H.List);
  First := 0;
  Last := H.Count - 1;
  while First <= Last do
  begin
    Middle := (First + Last) div 2;
    if List[Middle].Offset = Offset then
      Exit(PByte(H) + List[Middle].Position);
    if List[Middle].Offset < Offset then
      First := Middle + 1
    else
      Last := Middle - 1;
  end;
  Result := nil;
end;

function CodeToRun(var S: TActivation): Pointer;
var
  Code: PBytecodeArray;
  Offset: LongInt;
begin
  Code := FrameBytecode(S.Base);
  Offset := S.PC - PByte(@Code.Bytes[0]);
  if (Code.Machine = 0) or (Code.Round <> Root.Round) then
  begin
    if not IsBaselineOn then
      Exit(nil);
    if Offset = 0 then
      Inc(Code.Heat, kHeatOfCall);
    if (Code.Heat < kHotEnough) and not IsBaselineAlways or (Code.Heat < 0) then
      Exit(nil);
    if not Compile(Code, Shared(JSFunction(S.Base[kFrameClosure]).Shared)) then
    begin
      Code.Heat := kNeverHot;
      Exit(nil);
    end;
  end;
  Result := FindCode(Code, Offset);
end;

{ It is asked at each turn, also after it was said that the code cannot be made. }
function IsHotNow(Base: PTagged): Boolean;
var
  Code: PBytecodeArray;
begin
  Code := FrameBytecode(Base);
  Inc(Code.Heat);
  Result := (Code.Heat >= kHotEnough) and IsBaselineOn;
end;

function RunCode(var S: TActivation; Address: Pointer): Boolean;
begin
  Result := EnterStub(@S, Address, @Root) <> 0;
end;

function LeaveAddress: Pointer;
begin
  Result := LeaveStub;
end;

function DoneAddress: Pointer;
begin
  Result := DoneStub;
end;

function ResumeAddress(Base: PTagged): Pointer;
begin
  Result := nil;
  if Base[kFrameResume] <> 0 then
    Result := Root.CodeBase + LongWord(SmiValue(Base[kFrameResume]));
end;

{ for tests: BLAISE_JIT=0 leaves everything to the interpreter, and BLAISE_JIT=2 compiles every function at once }
procedure ReadEnvironment;
var
  Value: PAnsiChar;
begin
  Value := PlatformEnv('BLAISE_JIT');
  if Value = nil then
    Exit;
  IsBaselineOn := Value^ <> '0';
  IsBaselineAlways := Value^ = '2';
end;

initialization
  ReadEnvironment;
end.
