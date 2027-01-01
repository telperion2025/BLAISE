{ v8.bytecode_array_writer - puts bytecodes one behind the other, with the constants, the places in the script and the
  handlers of exceptions that belong to them. After Chromium 150's v8/src/interpreter/bytecode-array-writer.*,
  constant-array-builder.*, handler-table-builder.*, bytecode-node.*, bytecode-label.*, bytecode-jump-table.h,
  bytecode-source-info.* and v8/src/codegen/source-position-table.*. Copyright 2015 the V8 project authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: constants stay what they are in the syntax tree. Whoever runs the bytecode makes objects of
  them. }
unit v8.bytecode_array_writer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.bytecodes, v8.globals, v8.zone;

type
  TConstantKind = (
    { a number, in Value }
    kSmi, kJumpTableSmi,
    { a place whose number comes later }
    kEmptyJumpTableSmi,
    { in Number }
    kHeapNumber,
    { an object of the syntax tree, in Node }
    kRawString, kConsString, kBigInt, kScope, kFunction, kObjectBoilerplate, kArrayBoilerplate, kClassBoilerplate,
    kTemplateObject, kDeclarations, kPrototypeAssignments,
    { these are the same everywhere }
    kAsyncIteratorSymbol, kClassFieldsSymbol, kEmptyObjectBoilerplate, kEmptyArrayBoilerplate, kEmptyFixedArray,
    kIteratorSymbol, kInterpreterTrampolineSymbol, kNaN,
    { none, between the constants whose places can be written in one byte and those that need two }
    kHole);

  TConstant = record
    Kind: TConstantKind;
    case LongInt of
      0: (Value: LongInt);
      1: (Number: Double);
      2: (Node: Pointer);
  end;

  { from numbers to places }
  { Any number but -1 can be a place. Those below that are possible too: the compiler keeps scope infos here, and
    what lies above 2 GB is a negative number as a LongInt }
  TPlaceMap = record
  private type
    TEntry = record
      Key: QWord;
      Place: LongInt;
    end;
    PEntry = ^TEntry;
  private
    { a table with open addressing, always with room; Place is -1 where nothing is }
    FEntries: PEntry;
    FCount, FMask: LongInt;
    { where the key is, or the free place where it would go }
    function Slot(Key: QWord): PEntry;
    procedure Grow;
  public
    { -1 if there is none }
    function Find(Key: QWord): LongInt;
    procedure Add(Key: QWord; Place: LongInt);
    { also when the key is there already }
    procedure Replace(Key: QWord; Place: LongInt);
  end;

  { Places are in three parts, for operands of 1, 2 and 4 bytes. A jump forward keeps a place free for its distance,
    in case the operand is too small for it }
  TConstantArrayBuilder = class(TZoneObject)
  private type
    TSlice = record
      { the first place and how many there are, how many are kept for jumps, and what is in it already }
      Start, Capacity: Int64;
      Reserved: LongInt;
      Items: TZoneList<TConstant>;
      function Available: Int64; inline;
    end;
  private
    { one part for each size of the operand }
    FSlices: array[TOperandScale] of TSlice;
    { what is there already: nodes by address, small numbers, and the bits of a Double }
    FNodes, FSmis, FNumbers: TPlaceMap;
    { the place of each, or -1 }
    FSingletons: array[TConstantKind.kAsyncIteratorSymbol..TConstantKind.kNaN] of LongInt;
    function Allocate(const Constant: TConstant; Count: LongInt = 1): LongInt;
    function AllocateSmi(Value: LongInt): LongInt;
    function At(Place: LongInt): TZoneList<TConstant>.P;
  public
    constructor Create;
    function InsertSmi(Value: LongInt): LongInt;
    function InsertNumber(Value: Double): LongInt;
    { the same node is there only once }
    function InsertNode(Kind: TConstantKind; Node: Pointer): LongInt;
    { and here it gets a new place each time }
    function InsertNewNode(Kind: TConstantKind; Node: Pointer): LongInt;
    function InsertSingleton(Kind: TConstantKind): LongInt;
    function InsertJumpTable(Size: LongInt): LongInt;
    procedure SetJumpTableSmi(Place, Value: LongInt);
    { how large the operand must be }
    function CreateReservedEntry(Minimum: TOperandScale): TOperandScale;
    { the jump turned out to be too long: Value, and its place in the constants }
    function CommitReservedEntry(Scale: TOperandScale; Value: LongInt): LongInt;
    { it was short enough }
    procedure DiscardReservedEntry(Scale: TOperandScale);
    function Count: LongInt;
    { all, with kHole in between }
    procedure CopyTo(out List: TZoneList<TConstant>);
  end;

  THandler = record
    { offsets of bytecodes, the second one behind the last }
    Start, Stop, Target: LongInt;
    { the register in which the context is }
    Context: TRegister;
    Prediction: TCatchPrediction;
    IsDropped: Boolean;
  end;
  PHandler = ^THandler;

  { where in the script a bytecode comes from }
  TBytecodeSourceInfo = record
  private type
    TPositionType = (kNone, kExpression, kStatement);
  private
    FType: TPositionType;
    FIsNotBreakable: Boolean;
    FPosition: LongInt;
  public
    procedure MakeStatement(APosition: LongInt; IsBreakable: Boolean = True);
    procedure MakeExpression(APosition: LongInt);
    { leaves it as it is whether one can stop there }
    procedure ForceExpression(APosition: LongInt);
    procedure Invalidate; inline;
    function IsValid: Boolean; inline;
    function IsStatement: Boolean; inline;
    function IsExpression: Boolean; inline;
    property Position: LongInt read FPosition;
  end;

  TBytecodeNode = record
    Code: TBytecode;
    { the smallest size in which all of its operands have room }
    Scale: TOperandScale;
    Operands: array[0..kMaxOperands - 1] of LongInt;
    SourceInfo: TBytecodeSourceInfo;
    { the size of its operands is known from their values }
    procedure Init(ACode: TBytecode);
    procedure SetOperand(Index, Value: LongInt); inline;
  end;

  { where a loop begins }
  TBytecodeLoopHeader = record
    Offset: LongInt;
  end;

  { where one jump goes to, which is before it }
  TBytecodeLabel = class(TZoneObject)
  private
    FIsBound: Boolean;
    { of the jump, + 1 }
    FJumpOffset: LongInt;
  public
    function HasJump: Boolean; inline;
    property IsBound: Boolean read FIsBound;
  end;

  TBytecodeJumpTable = class(TZoneObject)
  private
    { the first constant, where the switch is in the bytes, how many cases there are, and the first number }
    FConstant, FOffset, FSize, FBase: LongInt;
    FScale: TOperandScale;
  public
    { the values are from ABase on, and their constants from AConstant on }
    constructor Create(AConstant, ASize, ABase: LongInt);
    property Constant: LongInt read FConstant;
    property Size: LongInt read FSize;
    property Base: LongInt read FBase;
  end;

  TBytecodeArrayWriter = class(TZoneObject)
  private
    { the code itself, and where in the script it comes from, both in bytes }
    FBytes, FPositions: TZoneList<Byte>;
    FConstants: TConstantArrayBuilder;
    FHandlers: TZoneList<THandler>;
    { only the differences are written, so the last ones have to be known }
    FLastPositionOffset, FLastPosition: LongInt;
    { the last bytecode, which the next one may make useless }
    FLastCode: TBytecode;
    FLastOffset: LongInt;
    { what follows a return, a throw or a jump cannot be reached }
    FLastHadSourceInfo, FIsBlockLeft: Boolean;
    procedure AddPosition(Offset, Position: LongInt; IsStatement, IsBreakable: Boolean);
    { what each of them does first. False if it is never reached }
    function Prepare(const Node: TBytecodeNode): Boolean;
    { somebody jumps here: nothing before it may be taken back, and it can be reached }
    procedure StartBasicBlock;
    procedure Emit(const Node: TBytecodeNode);
    { writes over an operand that is there already }
    procedure PutOperand(Offset: LongInt; Scale: TOperandScale; Value: LongWord);
  public
    constructor Create(AConstants: TConstantArrayBuilder);
    procedure Write(const Node: TBytecodeNode);
    { the first operand is set here }
    procedure WriteJump(var Node: TBytecodeNode; ALabel: TBytecodeLabel);
    procedure WriteJumpLoop(var Node: TBytecodeNode; const LoopHeader: TBytecodeLoopHeader);
    procedure WriteSwitch(const Node: TBytecodeNode; JumpTable: TBytecodeJumpTable);
    procedure BindLabel(ALabel: TBytecodeLabel);
    procedure BindLoopHeader(out LoopHeader: TBytecodeLoopHeader);
    procedure BindJumpTableEntry(JumpTable: TBytecodeJumpTable; CaseValue: LongInt);
    procedure PatchJumpTableSize(JumpTable: TBytecodeJumpTable; Size: LongInt);
    function NewHandler: LongInt;
    procedure BindHandlerTarget(Handler: LongInt; Prediction: TCatchPrediction);
    procedure BindTryRegionStart(Handler: LongInt; Context: TRegister);
    procedure BindTryRegionEnd(Handler: LongInt);
    procedure DropHandler(Handler: LongInt);
    procedure SetFunctionEntryPosition(Position: LongInt);
    property Constants: TConstantArrayBuilder read FConstants;
    { what comes now can never be reached, up to the next label }
    property RemainderOfBlockIsDead: Boolean read FIsBlockLeft;
    property Bytes: TZoneList<Byte> read FBytes;
    { as V8 packs them }
    property Positions: TZoneList<Byte> read FPositions;
    property Handlers: TZoneList<THandler> read FHandlers;
  end;

  { reads what Positions has }
  TSourcePositionIterator = record
  private
    FBytes: PByte;
    FIndex, FLength: LongInt;
    FCodeOffset, FPosition: LongInt;
    FIsStatement, FIsBreakable, FIsDone: Boolean;
    function ReadUnsigned: LongWord;
  public
    procedure Init(ABytes: PByte; ALength: LongInt);
    procedure Advance;
    property CodeOffset: LongInt read FCodeOffset;
    property Position: LongInt read FPosition;
    property IsStatement: Boolean read FIsStatement;
    property IsBreakable: Boolean read FIsBreakable;
    property IsDone: Boolean read FIsDone;
  end;

const
  { that of the function itself }
  kFunctionEntryOffset = -1;

implementation

function MadeConstant(Kind: TConstantKind; Value: LongInt = 0): TConstant;
begin
  { the largest one first, so that all bytes of the union are 0 }
  Result.Number := 0;
  Result.Kind := Kind;
  Result.Value := Value;
end;

{ --- TPlaceMap --- }

function TPlaceMap.Slot(Key: QWord): PEntry;
var
  Hash: LongWord;
begin
  { multiplied by a large odd number and taken from the middle, so that similar keys are far apart }
  Hash := LongWord((Key * QWord($9E3779B97F4A7C15)) shr 32);
  repeat
    { the next place, if this one belongs to another key; behind the last comes the first again }
    Hash := Hash and LongWord(FMask);
    Result := @FEntries[Hash];
    Inc(Hash);
  until (Result.Place = -1) or (Result.Key = Key);
end;

procedure TPlaceMap.Grow;
var
  Old: PEntry;
  OldSize, I: LongInt;
begin
  Old := FEntries;
  OldSize := 0;
  if Old <> nil then
    OldSize := FMask + 1;
  FMask := 15;
  if OldSize > 0 then
    FMask := OldSize * 2 - 1;
  { the old one stays in the zone, which is given back as a whole }
  FEntries := ActiveZone.Allocate((FMask + 1) * SizeOf(TEntry));
  for I := 0 to FMask do
    FEntries[I].Place := -1;
  for I := 0 to OldSize - 1 do
    { each has a new place, as that depends on the size }
    if Old[I].Place <> -1 then
      Slot(Old[I].Key)^ := Old[I];
end;

function TPlaceMap.Find(Key: QWord): LongInt;
begin
  if FEntries = nil then
    Exit(-1);
  Result := Slot(Key).Place;
end;

procedure TPlaceMap.Replace(Key: QWord; Place: LongInt);
var
  Entry: PEntry;
begin
  { at most half full, so that there is always a free place near }
  if (FEntries = nil) or (FCount * 2 > FMask) then
    Grow;
  Entry := Slot(Key);
  if Entry.Place = -1 then
    Inc(FCount);
  Entry.Key := Key;
  Entry.Place := Place;
end;

procedure TPlaceMap.Add(Key: QWord; Place: LongInt);
begin
  if Find(Key) = -1 then
    Replace(Key, Place);
end;

{ --- TConstantArrayBuilder --- }

function TConstantArrayBuilder.TSlice.Available: Int64;
begin
  Result := Capacity - Reserved - Items.Count;
end;

constructor TConstantArrayBuilder.Create;
var
  Kind: TConstantKind;
begin
  { what one byte can say, then two, then four }
  FSlices[TOperandScale.kSingle].Capacity := 256;
  FSlices[TOperandScale.kDouble].Start := 256;
  FSlices[TOperandScale.kDouble].Capacity := 65536 - 256;
  FSlices[TOperandScale.kQuadruple].Start := 65536;
  FSlices[TOperandScale.kQuadruple].Capacity := Int64(High(LongInt)) - 65536;
  for Kind := Low(FSingletons) to High(FSingletons) do
    FSingletons[Kind] := -1;
end;

function TConstantArrayBuilder.Allocate(const Constant: TConstant; Count: LongInt): LongInt;
var
  Scale: TOperandScale;
  I: LongInt;
begin
  Scale := TOperandScale.kSingle;
  { the first part with room for all of them; they must be beside each other }
  while FSlices[Scale].Available < Count do
    Scale := Succ(Scale);
  Result := FSlices[Scale].Start + FSlices[Scale].Items.Count;
  for I := 1 to Count do
    FSlices[Scale].Items.Add(Constant);
end;

function TConstantArrayBuilder.At(Place: LongInt): TZoneList<TConstant>.P;
var
  Scale: TOperandScale;
begin
  Scale := ScaleForUnsigned(Place);
  Result := FSlices[Scale].Items.At(Place - FSlices[Scale].Start);
end;

function TConstantArrayBuilder.AllocateSmi(Value: LongInt): LongInt;
begin
  Result := Allocate(MadeConstant(TConstantKind.kSmi, Value));
  { the newest place counts, as it may be the one that a small operand can reach }
  FSmis.Replace(LongWord(Value), Result);
end;

function TConstantArrayBuilder.InsertSmi(Value: LongInt): LongInt;
begin
  Result := FSmis.Find(LongWord(Value));
  if Result < 0 then
    Result := AllocateSmi(Value);
end;

function TConstantArrayBuilder.InsertNumber(Value: Double): LongInt;
var
  Constant: TConstant;
begin
  { all numbers that are none are the same here }
  if Value <> Value then
    Exit(InsertSingleton(TConstantKind.kNaN));
  { the bits, as 0 and -0 are not the same }
  Result := FNumbers.Find(PQWord(@Value)^);
  if Result >= 0 then
    Exit;
  Constant.Kind := TConstantKind.kHeapNumber;
  Constant.Number := Value;
  Result := Allocate(Constant);
  FNumbers.Replace(PQWord(@Value)^, Result);
end;

function TConstantArrayBuilder.InsertNewNode(Kind: TConstantKind; Node: Pointer): LongInt;
var
  Constant: TConstant;
begin
  Constant := MadeConstant(Kind);
  Constant.Node := Node;
  Result := Allocate(Constant);
end;

function TConstantArrayBuilder.InsertNode(Kind: TConstantKind; Node: Pointer): LongInt;
begin
  Result := FNodes.Find(PtrUInt(Node));
  if Result >= 0 then
    Exit;
  Result := InsertNewNode(Kind, Node);
  FNodes.Replace(PtrUInt(Node), Result);
end;

function TConstantArrayBuilder.InsertSingleton(Kind: TConstantKind): LongInt;
begin
  Result := FSingletons[Kind];
  if Result >= 0 then
    Exit;
  Result := Allocate(MadeConstant(Kind));
  FSingletons[Kind] := Result;
end;

function TConstantArrayBuilder.InsertJumpTable(Size: LongInt): LongInt;
begin
  { the places are only reserved: BindJumpTableEntry fills them }
  Result := Allocate(MadeConstant(TConstantKind.kEmptyJumpTableSmi), Size);
end;

procedure TConstantArrayBuilder.SetJumpTableSmi(Place, Value: LongInt);
begin
  { others can use the same place }
  FSmis.Add(LongWord(Value), Place);
  At(Place)^ := MadeConstant(TConstantKind.kJumpTableSmi, Value);
end;

function TConstantArrayBuilder.CreateReservedEntry(Minimum: TOperandScale): TOperandScale;
begin
  Result := Minimum;
  while FSlices[Result].Available <= 0 do
    Result := Succ(Result);
  Inc(FSlices[Result].Reserved);
end;

procedure TConstantArrayBuilder.DiscardReservedEntry(Scale: TOperandScale);
begin
  Dec(FSlices[Scale].Reserved);
end;

function TConstantArrayBuilder.CommitReservedEntry(Scale: TOperandScale; Value: LongInt): LongInt;
begin
  DiscardReservedEntry(Scale);
  Result := FSmis.Find(LongWord(Value));
  { the place must fit in the operand }
  if (Result < 0) or (Result >= FSlices[Scale].Start + FSlices[Scale].Capacity) then
    Result := AllocateSmi(Value);
end;

function TConstantArrayBuilder.Count: LongInt;
var
  Scale: TOperandScale;
begin
  Result := 0;
  for Scale := Low(TOperandScale) to High(TOperandScale) do
    if FSlices[Scale].Items.Count > 0 then
      { the last part with something in it says how many there are, with the gaps }
      Result := FSlices[Scale].Start + FSlices[Scale].Items.Count;
end;

procedure TConstantArrayBuilder.CopyTo(out List: TZoneList<TConstant>);
var
  Scale: TOperandScale;
begin
  List.Clear;
  for Scale := Low(TOperandScale) to High(TOperandScale) do
    if FSlices[Scale].Items.Count > 0 then
    begin
      { the gap up to the next part }
      while List.Count < FSlices[Scale].Start do
        List.Add(MadeConstant(TConstantKind.kHole));
      List.AddAll(FSlices[Scale].Items);
    end;
end;

{ --- places in the script, labels --- }

procedure TBytecodeSourceInfo.MakeStatement(APosition: LongInt; IsBreakable: Boolean);
begin
  FType := TPositionType.kStatement;
  FPosition := APosition;
  FIsNotBreakable := not IsBreakable;
end;

procedure TBytecodeSourceInfo.MakeExpression(APosition: LongInt);
begin
  FType := TPositionType.kExpression;
  FPosition := APosition;
  FIsNotBreakable := False;
end;

procedure TBytecodeSourceInfo.ForceExpression(APosition: LongInt);
begin
  FType := TPositionType.kExpression;
  FPosition := APosition;
end;

procedure TBytecodeSourceInfo.Invalidate;
begin
  FType := TPositionType.kNone;
  FPosition := -1;
end;

function TBytecodeSourceInfo.IsValid: Boolean;
begin
  Result := FType <> TPositionType.kNone;
end;

function TBytecodeSourceInfo.IsStatement: Boolean;
begin
  Result := FType = TPositionType.kStatement;
end;

function TBytecodeSourceInfo.IsExpression: Boolean;
begin
  Result := FType = TPositionType.kExpression;
end;

procedure TBytecodeNode.Init(ACode: TBytecode);
begin
  { grows with SetOperand }
  Code := ACode;
  Scale := TOperandScale.kSingle;
  SourceInfo.FIsNotBreakable := False;
  SourceInfo.Invalidate;
end;

procedure TBytecodeNode.SetOperand(Index, Value: LongInt);
var
  Wanted: TOperandScale;
begin
  Operands[Index] := Value;
  { flags and fixed bytes have only one size }
  if IsScalableUnsigned(kBytecodes[Code].Operands[Index]) then
    Wanted := ScaleForUnsigned(LongWord(Value))
  else if IsScalableSigned(kBytecodes[Code].Operands[Index]) then
    Wanted := ScaleForSigned(Value)
  else
    Exit;
  if Wanted > Scale then
    Scale := Wanted;
end;

function TBytecodeLabel.HasJump: Boolean;
begin
  Result := FJumpOffset > 0;
end;

constructor TBytecodeJumpTable.Create(AConstant, ASize, ABase: LongInt);
begin
  FConstant := AConstant;
  FSize := ASize;
  FBase := ABase;
  FOffset := -1;
end;

{ --- TBytecodeArrayWriter --- }

constructor TBytecodeArrayWriter.Create(AConstants: TConstantArrayBuilder);
begin
  FConstants := AConstants;
  FLastCode := TBytecode.kIllegal;
  FLastPosition := -1;
  FLastPositionOffset := kFunctionEntryOffset;
end;

procedure TBytecodeArrayWriter.AddPosition(Offset, Position: LongInt; IsStatement, IsBreakable: Boolean);

  procedure AddUnsigned(Value: QWord);
  begin
    { seven bits in each byte, and the eighth says that there are more }
    while Value > 127 do
    begin
      FPositions.Add(Byte(Value) or 128);
      Value := Value shr 7;
    end;
    FPositions.Add(Value);
  end;

var
  Difference: Int64;
begin
  { two bits for the kind, and above them how many bytes further on in the code }
  AddUnsigned(LongWord((Offset - FLastPositionOffset) shl 3) or LongWord(Ord(IsBreakable) shl 1) or
    LongWord(Ord(IsStatement)));
  { V8 has two more things in a word of 64 bits beside the position, which is above the lowest of these }
  Difference := Int64(Position - FLastPosition) * 2;
  { the sign goes into the lowest bit, so that small numbers stay short in both directions }
  if Difference < 0 then
    AddUnsigned(QWord(-Difference) * 2 - 1)
  else
    AddUnsigned(QWord(Difference) * 2);
  FLastPositionOffset := Offset;
  FLastPosition := Position;
end;

function TBytecodeArrayWriter.Prepare(const Node: TBytecodeNode): Boolean;
var
  HasSourceInfo: Boolean;
begin
  if FIsBlockLeft then
    Exit(False);
  FIsBlockLeft := Node.Code in [TBytecode.kReturn, TBytecode.kThrow, TBytecode.kReThrow, TBytecode.kAbort,
    TBytecode.kJump, TBytecode.kJumpLoop, TBytecode.kJumpConstant, TBytecode.kSuspendGenerator];
  { a load into the accumulator is not needed if this writes something else there }
  HasSourceInfo := Node.SourceInfo.IsValid;
  { each of the two may have a place in the script, but only one can be kept }
  if IsAccumulatorLoadWithoutEffects(FLastCode) and (kBytecodes[Node.Code].Use = [TRegisterUse.kWrite]) and
    not (FLastHadSourceInfo and HasSourceInfo) then
  begin
    { the load is taken back, and its place in the script goes to this one }
    FBytes.Rewind(FLastOffset);
    HasSourceInfo := HasSourceInfo or FLastHadSourceInfo;
  end;
  FLastCode := Node.Code;
  FLastHadSourceInfo := HasSourceInfo;
  FLastOffset := FBytes.Count;
  if Node.SourceInfo.IsValid then
    AddPosition(FBytes.Count, Node.SourceInfo.Position, Node.SourceInfo.IsStatement,
      not Node.SourceInfo.FIsNotBreakable);
  Result := True;
end;

procedure TBytecodeArrayWriter.StartBasicBlock;
begin
  { whatever was before it, it must stay }
  FLastCode := TBytecode.kIllegal;
  FIsBlockLeft := False;
end;

procedure TBytecodeArrayWriter.Emit(const Node: TBytecodeNode);
var
  I, J: LongInt;
begin
  { larger operands need a bytecode in front that says so }
  if Node.Scale = TOperandScale.kDouble then
    FBytes.Add(Ord(TBytecode.kWide))
  else if Node.Scale = TOperandScale.kQuadruple then
    FBytes.Add(Ord(TBytecode.kExtraWide));
  FBytes.Add(Ord(Node.Code));
  for I := 0 to OperandCount(Node.Code) - 1 do
    for J := 0 to OperandSize(kBytecodes[Node.Code].Operands[I], Node.Scale) - 1 do
      { the lowest byte first }
      FBytes.Add(Byte(LongWord(Node.Operands[I]) shr (8 * J)));
end;

procedure TBytecodeArrayWriter.PutOperand(Offset: LongInt; Scale: TOperandScale; Value: LongWord);
var
  I: LongInt;
begin
  for I := 0 to 1 shl Ord(Scale) - 1 do
    FBytes[Offset + I] := Byte(Value shr (8 * I));
end;

procedure TBytecodeArrayWriter.Write(const Node: TBytecodeNode);
begin
  if Prepare(Node) then
    Emit(Node);
end;

procedure TBytecodeArrayWriter.WriteJump(var Node: TBytecodeNode; ALabel: TBytecodeLabel);
begin
  if not Prepare(Node) then
    Exit;
  { the label will be bound later, and then the distance is written here }
  ALabel.FJumpOffset := FBytes.Count + 1;
  { the operand gets the size of the place kept for it. The numbers only have that size }
  case FConstants.CreateReservedEntry(Node.Scale) of
    TOperandScale.kSingle: Node.SetOperand(0, $7F);
    TOperandScale.kDouble: Node.SetOperand(0, $7F7F);
    TOperandScale.kQuadruple: Node.SetOperand(0, $7F7F7F7F);
  end;
  Emit(Node);
end;

procedure TBytecodeArrayWriter.WriteJumpLoop(var Node: TBytecodeNode; const LoopHeader: TBytecodeLoopHeader);
var
  Distance: LongWord;
begin
  if not Prepare(Node) then
    Exit;
  { backwards, but the distance is written as a positive number }
  Distance := FBytes.Count - LoopHeader.Offset;
  { the distance is from the bytecode itself, behind its prefix }
  if (Node.Scale > TOperandScale.kSingle) or (ScaleForUnsigned(Distance) > TOperandScale.kSingle) then
    Inc(Distance);
  Node.SetOperand(0, Distance);
  Emit(Node);
end;

procedure TBytecodeArrayWriter.WriteSwitch(const Node: TBytecodeNode; JumpTable: TBytecodeJumpTable);
begin
  if not Prepare(Node) then
    Exit;
  { the jump is counted from the switch itself, not from its prefix }
  JumpTable.FOffset := FBytes.Count + Ord(Node.Scale > TOperandScale.kSingle);
  JumpTable.FScale := Node.Scale;
  Emit(Node);
end;

procedure TBytecodeArrayWriter.BindLabel(ALabel: TBytecodeLabel);
var
  Offset, Distance: LongInt;
  Code: TBytecode;
  Scale: TOperandScale;
begin
  Offset := ALabel.FJumpOffset - 1;
  Distance := FBytes.Count - Offset;
  { the jump as it was written: its prefix says how much room there is }
  Code := TBytecode(FBytes[Offset]);
  Scale := TOperandScale.kSingle;
  if Code <= TBytecode.kExtraWide then
  begin
    if Code = TBytecode.kWide then
      Scale := TOperandScale.kDouble
    else
      Scale := TOperandScale.kQuadruple;
    Inc(Offset);
    Dec(Distance);
    Code := TBytecode(FBytes[Offset]);
  end;
  if ScaleForUnsigned(Distance) <= Scale then
    FConstants.DiscardReservedEntry(Scale)
  else
  begin
    { too far: it comes from the constants }
    Distance := FConstants.CommitReservedEntry(Scale, Distance);
    FBytes[Offset] := Ord(JumpWithConstant(Code));
  end;
  PutOperand(Offset + 1, Scale, Distance);
  ALabel.FIsBound := True;
  StartBasicBlock;
end;

procedure TBytecodeArrayWriter.BindLoopHeader(out LoopHeader: TBytecodeLoopHeader);
begin
  LoopHeader.Offset := FBytes.Count;
  { a loop that is never reached begins no block }
  if not FIsBlockLeft then
    StartBasicBlock;
end;

procedure TBytecodeArrayWriter.BindJumpTableEntry(JumpTable: TBytecodeJumpTable; CaseValue: LongInt);
begin
  { the distance from the switch, which is what the interpreter adds }
  FConstants.SetJumpTableSmi(JumpTable.FConstant + CaseValue - JumpTable.FBase, FBytes.Count - JumpTable.FOffset);
  StartBasicBlock;
end;

procedure TBytecodeArrayWriter.PatchJumpTableSize(JumpTable: TBytecodeJumpTable; Size: LongInt);
var
  I: LongInt;
begin
  { only this kind of switch is ever made smaller }
  PutOperand(JumpTable.FOffset + OperandOffset(TBytecode.kSwitchOnGeneratorState, 2, JumpTable.FScale),
    JumpTable.FScale, Size);
  for I := Size to JumpTable.FSize - 1 do
    FConstants.SetJumpTableSmi(JumpTable.FConstant + I, 0);
  JumpTable.FSize := Size;
end;

function TBytecodeArrayWriter.NewHandler: LongInt;
var
  Handler: THandler;
begin
  FillChar(Handler, SizeOf(Handler), 0);
  Handler.Context := kInvalidRegister;
  Result := FHandlers.Count;
  FHandlers.Add(Handler);
end;

procedure TBytecodeArrayWriter.BindHandlerTarget(Handler: LongInt; Prediction: TCatchPrediction);
begin
  { the handler is reached by an exception, so everything before it must be as if somebody jumped }
  StartBasicBlock;
  FHandlers.At(Handler).Target := FBytes.Count;
  FHandlers.At(Handler).Prediction := Prediction;
end;

procedure TBytecodeArrayWriter.BindTryRegionStart(Handler: LongInt; Context: TRegister);
begin
  { what is before it stays before it }
  FLastCode := TBytecode.kIllegal;
  FHandlers.At(Handler).Start := FBytes.Count;
  FHandlers.At(Handler).Context := Context;
end;

procedure TBytecodeArrayWriter.BindTryRegionEnd(Handler: LongInt);
begin
  { what is behind it stays behind it }
  FLastCode := TBytecode.kIllegal;
  FHandlers.At(Handler).Stop := FBytes.Count;
end;

procedure TBytecodeArrayWriter.DropHandler(Handler: LongInt);
begin
  FHandlers.At(Handler).IsDropped := True;
end;

procedure TBytecodeArrayWriter.SetFunctionEntryPosition(Position: LongInt);
begin
  { before the first bytecode }
  AddPosition(kFunctionEntryOffset, Position, False, True);
end;

{ --- TSourcePositionIterator --- }

procedure TSourcePositionIterator.Init(ABytes: PByte; ALength: LongInt);
begin
  FBytes := ABytes;
  FLength := ALength;
  FIndex := 0;
  FCodeOffset := kFunctionEntryOffset;
  FPosition := -1;
  FIsDone := False;
  Advance;
end;

function TSourcePositionIterator.ReadUnsigned: LongWord;
var
  Shift: LongInt;
begin
  Result := 0;
  Shift := 0;
  repeat
    Result := Result or LongWord(FBytes[FIndex] and 127) shl Shift;
    Inc(Shift, 7);
    Inc(FIndex);
  { a byte without its eighth bit is the last }
  until FBytes[FIndex - 1] < 128;
end;

procedure TSourcePositionIterator.Advance;
var
  Entry: LongWord;
begin
  if FIndex >= FLength then
  begin
    FIsDone := True;
    Exit;
  end;
  Entry := ReadUnsigned;
  FIsStatement := Odd(Entry);
  FIsBreakable := Entry and 2 <> 0;
  { the function itself stands at -1, where the counting begins }
  Inc(FCodeOffset, SarLongint(LongInt(Entry), 3));
  Entry := ReadUnsigned;
  { its lowest bit is the sign. All positions are doubled }
  if Odd(Entry) then
    Dec(FPosition, (Entry + 1) shr 2)
  else
    Inc(FPosition, Entry shr 2);
end;

end.
