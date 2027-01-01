{ blink.queuing_strategy_common - ByteLengthQueuingStrategy and CountQueuingStrategy: how much may wait in the queue of
  a stream. After core/streams/queuing_strategy_common.cc, byte_length_queuing_strategy.cc and
  count_queuing_strategy.cc of Blink, Chromium 150.0.7871.323. Copyright 2015 and 2020 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.queuing_strategy_common;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

procedure RegisterQueuingStrategies;

implementation

uses
  v8.builtins, v8.install, v8.js_objects, v8.object_, v8.objects, v8.roots, v8.string_, blink.idl,
  blink.script_wrappable, blink.v8_binding;

type
  TQueuingStrategy = class(TScriptWrappable)
  public
    { of which of the two classes }
    Interface_: LongInt;
    HighWaterMark: Double;
    function IdlInterface: LongInt; override;
  end;

var
  ByteLengthId, CountId: LongInt;

function TQueuingStrategy.IdlInterface: LongInt;
begin
  Result := Interface_;
end;

{ The size of a chunk is its property byteLength, whatever it is. }
function SizeInBytes(const A: TArguments): TTagged;
begin
  Result := GetProperty(ToObject(A[0]), InternalizeAscii('byteLength'));
end;

{ Each chunk counts the same. }
function SizeOne(const A: TArguments): TTagged;
begin
  Result := Smi(1);
end;

{ new CountQueuingStrategy(...) and the other one. }
procedure NewStrategy(C: TCall);
var
  S: TQueuingStrategy;
begin
  S := TQueuingStrategy.Create;
  S.Interface_ := C.Interface_;
  S.HighWaterMark := C.Args[0].FieldNumber('highWaterMark');
  C.Return(S);
end;

procedure GetHighWaterMark(C: TCall); begin C.ReturnNumber(TQueuingStrategy(C.This).HighWaterMark); end;

{ All strategies of a page have the same function. }
procedure GetSize(C: TCall);
var
  IsCount: Boolean;
begin
  IsCount := C.This.IdlInterface = iCountQueuingStrategy;
  if C.Realm.SizeFunctions[IsCount] = 0 then
    if IsCount then
      C.Realm.SizeFunctions[IsCount] := NewBuiltinClosure(CountId, InternalizeAscii('size'), 0, 0)
    else
      C.Realm.SizeFunctions[IsCount] := NewBuiltinClosure(ByteLengthId, InternalizeAscii('size'), 1, 0);
  C.ReturnValue(C.Realm.SizeFunctions[IsCount]);
end;

procedure RegisterQueuingStrategies;
begin
  ByteLengthId := RegisterBuiltin(SizeInBytes);
  CountId := RegisterBuiltin(SizeOne);
  Method(ByteLengthQueuingStrategy_constructor, NewStrategy);
  Method(CountQueuingStrategy_constructor, NewStrategy);
  Getter(ByteLengthQueuingStrategy_highWaterMark, GetHighWaterMark);
  Getter(CountQueuingStrategy_highWaterMark, GetHighWaterMark);
  Getter(ByteLengthQueuingStrategy_size, GetSize);
  Getter(CountQueuingStrategy_size, GetSize);
end;

end.
