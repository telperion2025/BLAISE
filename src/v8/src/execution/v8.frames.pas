{ v8.frames - the functions that run, and what each of them has on the stack of values. After Chromium 150's
  v8/src/execution/frames.*, frame-constants.h and parts of isolate.cc. Copyright 2012 the V8 project authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: scripts have a stack of their own, which grows upwards. A frame begins with the arguments, the
  last one first, and then has the receiver, the values with the names of registers below, and at Base the registers.
  Functions of scripts that call each other share an activation. A function of Pascal has one to itself. }
unit v8.frames;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { registers, from Base }
  kFrameFeedback = -1;
  { a small number: of the call that has not come back yet }
  kFrameOffset = -2;
  kFrameBytecode = -3;
  { without the receiver }
  kFrameArgumentCount = -4;
  kFrameClosure = -5;
  kFrameContext = -6;
  { how to go back: see below }
  kFrameLink = -7;
  { where the machine code of the function goes on when a call comes back: a small number, 0 if there is none }
  kFrameResume = -8;
  kFrameReceiver = -9;
  { the others are below }
  kFrameFirstArgument = -10;
  { without the arguments and the registers }
  kFrameFixedSize = 9;

  { a link has the frame that called in its lowest bits, as the number of a value of the stack }
  kLinkBaseMask = 1 shl 18 - 1;
  { it was called with new }
  kLinkIsConstruct = 1 shl 18;
  { it is the first one of its activation }
  kLinkIsEntry = 1 shl 19;
  { and how long the bytecode of the call is }
  kLinkLengthShift = 20;

type
  { one run of the interpreter's loop, or one call of a function of Pascal }
  PActivation = ^TActivation;
  TActivation = record
    { the one that called this. They form a list from the innermost outwards }
    Previous: PActivation;
    { of the innermost frame, or nil if it is a function of Pascal }
    Base: PTagged;
    { of what runs in it }
    PC: PByte;
    { scratch for the interpreter }
    Accumulator, List: TTagged;
    Few: array[0..1] of TTagged;
    { of a function of Pascal }
    Callee, Receiver: TTagged;
    IsConstruct: Boolean;
  end;

  { goes from the innermost function outwards }
  TFrameIterator = record
  private
    FActivation: PActivation;
  public
    { nil for functions of Pascal }
    Base: PTagged;
    { of the bytecode }
    Offset: LongInt;
    Function_, Receiver: TTagged;
    IsConstruct: Boolean;
    procedure Init;
    function IsDone: Boolean; inline;
    procedure Advance;
  private
    procedure Load;
  end;

var
  { of promises: goes on from Promise, or begins with what runs if that is 0, to the function that waits for it. False
    if
    nothing is known to wait. Function_ is 0 if it is no function that is worth to be shown }
  NextAsyncSite: function(var Promise: TTagged; out Function_, Receiver: TTagged; out Offset, Flags: LongInt): Boolean;

function FrameBytecode(Base: PTagged): PBytecodeArray; inline;
function FrameArgumentCount(Base: PTagged): LongInt; inline;
function FrameArgument(Base: PTagged; Index: LongInt): TTagged; inline;
{ in order }
function FrameArguments(Base: PTagged; First: LongInt): TTagged;
function IsStrictFrame(Base: PTagged): Boolean; inline;
{ of the function of a script that runs, or called what runs: nil if there is none }
function InnermostScriptFrame: PTagged;
{ whether what it does wrongly throws }
function IsCallerStrict: Boolean;
{ of the function of a script that runs. The page's own if there is none }
function CallerContext: TTagged;

implementation

uses
  v8.call_site_info, v8.isolate, v8.messages, v8.roots;

{ these read a frame by the names above }
function FrameBytecode(Base: PTagged): PBytecodeArray;
begin
  Result := At(Base[kFrameBytecode]);
end;

function FrameArgumentCount(Base: PTagged): LongInt;
begin
  Result := SmiValue(Base[kFrameArgumentCount]);
end;

function FrameArgument(Base: PTagged; Index: LongInt): TTagged;
begin
  { the last argument is the lowest one, so they are counted downwards }
  Result := Base[kFrameFirstArgument - Index];
end;

{ as a list, from First on }
function FrameArguments(Base: PTagged; First: LongInt): TTagged;
var
  I, Count: LongInt;
begin
  { there may be less than the function has parameters }
  Count := FrameArgumentCount(Base) - First;
  if Count <= 0 then
    Exit(EmptyFixedArray);
  Result := NewFixedArray(Count);
  for I := 0 to Count - 1 do
    FixedArray(Result).Items[I] := FrameArgument(Base, First + I);
end;

function IsStrictFrame(Base: PTagged): Boolean;
begin
  Result := TSharedFlag.kIsStrict in Shared(JSFunction(Base[kFrameClosure]).Shared).Flags;
end;

{ a builtin function may be the innermost, but has no frame here }
function InnermostScriptFrame: PTagged;
var
  A: PActivation;
begin
  { activations without Base are functions of Pascal }
  A := CurrentFrame;
  while (A <> nil) and (A.Base = nil) do
    A := A.Previous;
  if A = nil then
    Exit(nil);
  Result := A.Base;
end;

{ assignments of a builtin function follow the script that called it }
function IsCallerStrict: Boolean;
var
  Base: PTagged;
begin
  Base := InnermostScriptFrame;
  { called by the browser alone, it is strict }
  Result := (Base = nil) or IsStrictFrame(Base);
end;

{ where eval and others find the variables of the caller }
function CallerContext: TTagged;
var
  Base: PTagged;
begin
  Base := InnermostScriptFrame;
  if Base = nil then
    Result := CurrentNativeContext
  else
    Result := Base[kFrameContext];
end;

{ --- TFrameIterator --- }

{ takes what is needed from the frame at Base }
procedure TFrameIterator.Load;
begin
  Function_ := Base[kFrameClosure];
  Receiver := Base[kFrameReceiver];
  IsConstruct := SmiValue(Base[kFrameLink]) and kLinkIsConstruct <> 0;
end;

{ begins with the innermost activation }
procedure TFrameIterator.Init;
begin
  FActivation := CurrentFrame;
  Base := nil;
  { nothing runs at all }
  if FActivation = nil then
    Exit;
  Base := FActivation.Base;
  Offset := 0;
  { a function of Pascal says itself what it is }
  if Base = nil then
  begin
    Function_ := FActivation.Callee;
    Receiver := FActivation.Receiver;
    IsConstruct := FActivation.IsConstruct;
    Exit;
  end;
  { where the interpreter is now. All further out remember it in the frame }
  Offset := FActivation.PC - PByte(@FrameBytecode(Base).Bytes[0]);
  Load;
end;

function TFrameIterator.IsDone: Boolean;
begin
  Result := FActivation = nil;
end;

{ one function further out }
procedure TFrameIterator.Advance;
var
  Link: LongInt;
  Saved: Pointer;
begin
  if Base <> nil then
  begin
    Link := SmiValue(Base[kFrameLink]);
    { it was called by a function of the same activation, so that frame is on the stack below }
    if Link and kLinkIsEntry = 0 then
    begin
      Base := ValueStack + Link and kLinkBaseMask;
      Offset := SmiValue(Base[kFrameOffset]);
      Load;
      Exit;
    end;
  end;
  { the next activation begins as if it were the innermost }
  Saved := CurrentFrame;
  { Init reads CurrentFrame, so it is changed for a moment }
  CurrentFrame := FActivation.Previous;
  Init;
  CurrentFrame := Saved;
end;

{ --- for messages --- }

{ others are not shown: they are either the engine's own, or in V8 no function runs for them }
function IsVisible(F: TTagged): Boolean;
var
  S: PSharedFunctionInfo;
begin
  S := Shared(JSFunction(F).Shared);
  Result := (S.Script <> 0) or (TSharedFlag.kIsNative in S.Flags);
end;

{ the list for the property stack of an error. SkipUntil hides all up to that function, for captureStackTrace }
function CaptureSites(SkipUntil: TTagged; Limit: LongInt): TTagged;
var
  F: TFrameIterator;
  Count: LongInt;
  IsStrict, IsHidden: Boolean;

  procedure Add(Function_, Receiver: TTagged; Offset, Flags: LongInt);
  var
    Items: PTagged;
  begin
    { the constructor of the error itself is not shown }
    if IsHidden then
    begin
      IsHidden := Function_ <> SkipUntil;
      Exit;
    end;
    if not IsVisible(Function_) then
      Exit;
    { from a strict function on, scripts may not see functions and receivers }
    if TSharedFlag.kIsStrict in Shared(JSFunction(Function_).Shared).Flags then
      IsStrict := True;
    { it doubles when it is full }
    if FixedArray(Result).Length < (Count + 1) * kSiteSize then
      Result := CopyFixedArray(Result, Count * kSiteSize, Count * 2 * kSiteSize);
    { a constructor that has not called super yet }
    if Receiver = TheHoleValue then
      Receiver := UndefinedValue;
    Items := @FixedArray(Result).Items[Count * kSiteSize];
    Items[kSiteFunction] := Function_;
    Items[kSiteReceiver] := Receiver;
    Items[kSiteOffset] := Smi(Offset);
    Items[kSiteFlags] := Smi(Flags or (Ord(IsStrict) * kSiteIsStrict));
    Inc(Count);
  end;

var
  Promise, Function_, Receiver: TTagged;
  Offset, Flags: LongInt;
begin
  IsStrict := False;
  IsHidden := IsJSFunction(SkipUntil);
  Count := 0;
  { enough for most }
  Result := NewFixedArray(16 * kSiteSize);
  F.Init;
  while (Count < Limit) and not F.IsDone do
  begin
    Add(F.Function_, F.Receiver, F.Offset, Ord(F.IsConstruct) * kSiteIsConstruct);
    F.Advance;
  end;
  { and then those that wait for what runs }
  if Assigned(NextAsyncSite) then
  begin
    Promise := 0;
    while (Count < Limit) and NextAsyncSite(Promise, Function_, Receiver, Offset, Flags) do
      if Function_ <> 0 then
        Add(Function_, Receiver, Offset, Flags or kSiteIsAsync);
  end;
  { only what was used }
  Result := CopyFixedArray(Result, Count * kSiteSize, Count * kSiteSize);
end;

{ the unit for errors calls it through this, as it cannot use this one }
initialization
  CaptureStack := CaptureSites;
end.
