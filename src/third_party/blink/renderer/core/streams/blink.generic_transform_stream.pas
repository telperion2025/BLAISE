{ blink.generic_transform_stream - what the classes have in common that are a TransformStream inside, with a transformer
  in Pascal: text as bytes and back, and compression. After the IDL files of core/streams/, modules/encoding/ and
  modules/compression/ of Blink, Chromium 150.0.7871.323, where each of these classes has its own two functions.
  Copyright 2018 and 2019 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit blink.generic_transform_stream;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  v8.objects, blink.heap, blink.miscellaneous_operations, blink.script_wrappable, blink.transform_stream,
  blink.v8_binding;

type
  TGenericTransformStream = class(TScriptWrappable)
  public
    Transform: TTransformStream;
    { of which class it is for scripts }
    Interface_: LongInt;
    { whatever such a class has to know besides, or nil }
    Extra: TGarbageCollected;
    constructor Create(C: TCall; Transformer: TStreamTransformer);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

{ The bytes of a chunk. Throws if it has none, or shares them with somebody. }
function BytesOfChunk(Chunk: TTagged): RawByteString;
{ Hands out bytes, unless there are none. }
procedure EnqueueBytes(Controller: TStreamObject; const Data: RawByteString);
{ Says what the two attributes do that such a class has. }
procedure RegisterEnds(Readable, Writable: LongInt);

implementation

uses
  v8.isolate, v8.js_array_buffer, v8.js_objects, v8.object_;

constructor TGenericTransformStream.Create(C: TCall; Transformer: TStreamTransformer);
begin
  inherited Create;
  Interface_ := C.Interface_;
  Transform := TTransformStream.CreateWith(C.Realm, Transformer);
end;

procedure TGenericTransformStream.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Transform);
  Visitor.Trace(Extra);
end;

function TGenericTransformStream.IdlInterface: LongInt;
begin
  Result := Interface_;
end;

function BytesOfChunk(Chunk: TTagged): RawByteString;
var
  IsView: Boolean;
begin
  IsView := HasType(Chunk, TInstanceType.JS_TYPED_ARRAY) or HasType(Chunk, TInstanceType.JS_DATA_VIEW);
  if not IsView and not HasType(Chunk, TInstanceType.JS_ARRAY_BUFFER) then
    Throw(NewTypeError('The provided value is not of type ''(ArrayBuffer or ArrayBufferView)''.'));
  if IsView and IsSharedBuffer(PJSTypedArray(At(Chunk)).Buffer) then
    Throw(NewTypeError('The provided ArrayBufferView value must not be shared.'));
  Result := BytesOf(Chunk);
end;

procedure EnqueueBytes(Controller: TStreamObject; const Data: RawByteString);
begin
  if Data <> '' then
    TTransformStreamDefaultController(Controller).Enqueue(NewBytes(Data));
end;

{ Both ends belong to the page where the stream was made, whichever page the function comes from. }
procedure GetReadable(C: TCall); begin C.ReturnValue(TGenericTransformStream(C.This).Transform.Readable.Carrier); end;
procedure GetWritable(C: TCall); begin C.ReturnValue(TGenericTransformStream(C.This).Transform.Writable.Carrier); end;

procedure RegisterEnds(Readable, Writable: LongInt);
begin
  Getter(Readable, GetReadable);
  Getter(Writable, GetWritable);
end;

end.
