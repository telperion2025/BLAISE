{ blink.text_decoder_stream - TextDecoderStream and TextEncoderStream: bytes that become text, and text that becomes
  bytes, piece by piece. After modules/encoding/text_decoder_stream.cc and text_encoder_stream.cc and
  core/streams/text_decoder_transformer.cc of Blink, Chromium 150.0.7871.323. Copyright 2018 The Chromium Authors;
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.text_decoder_stream;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

procedure RegisterEncodingStreams;

implementation

uses
  SysUtils, v8.js_array_buffer, v8.js_objects, v8.isolate, v8.object_, v8.objects, v8.roots, v8.string_,
  blink.generic_transform_stream, blink.heap, blink.idl, blink.miscellaneous_operations, blink.text_encoder,
  blink.text_encoding, blink.transform_stream, blink.v8_binding;

{ --- bytes that become text --- }

type
  TDecodeTransformer = class(TStreamTransformer)
  private
    procedure Give(Controller: TStreamObject; const Data: RawByteString; IsLast: Boolean);
  public
    Decoder: TTextDecoder;
    procedure Trace(Visitor: TVisitor); override;
    function Transform(Controller: TStreamObject; Chunk: TTagged): TTagged; override;
    function Flush(Controller: TStreamObject): TTagged; override;
  end;

procedure TDecodeTransformer.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Decoder);
end;

procedure TDecodeTransformer.Give(Controller: TStreamObject; const Data: RawByteString; IsLast: Boolean);
var
  Text: UnicodeString;
begin
  if not Decoder.Decode(Data, IsLast, Text) then
    Throw(NewTypeError('The encoded data was not valid.'));
  if Text <> '' then
    TTransformStreamDefaultController(Controller).Enqueue(NewText(Text));
end;

{ Memory that is shared with other threads is allowed here, unlike elsewhere. }
function TDecodeTransformer.Transform(Controller: TStreamObject; Chunk: TTagged): TTagged;
begin
  if HasType(Chunk, TInstanceType.JS_TYPED_ARRAY) or HasType(Chunk, TInstanceType.JS_DATA_VIEW) or
    HasType(Chunk, TInstanceType.JS_SHARED_ARRAY_BUFFER) then
    Give(Controller, BytesOf(Chunk), False)
  else
    Give(Controller, BytesOfChunk(Chunk), False);
  Result := ResolvedPromise;
end;

function TDecodeTransformer.Flush(Controller: TStreamObject): TTagged;
begin
  Give(Controller, '', True);
  Result := ResolvedPromise;
end;

{ new TextDecoderStream(label, options). }
procedure NewDecoderStream(C: TCall);
var
  T: TDecodeTransformer;
  S: TGenericTransformStream;
  Encoding: TTextEncoding;
begin
  if not EncodingFor(C, 0, Encoding) then
    Exit;
  T := TDecodeTransformer.Create;
  T.Decoder := TTextDecoder.Create;
  T.Decoder.Encoding := Encoding;
  T.Decoder.IsFatal := C.Args[1].FieldFlag('fatal');
  T.Decoder.IgnoresBOM := C.Args[1].FieldFlag('ignoreBOM');
  S := TGenericTransformStream.Create(C, T);
  S.Extra := T.Decoder;
  C.Return(S);
end;

function DecoderOf(C: TCall): TTextDecoder;
begin
  { The transformer is gone when the stream is at its end; so the object that the script sees knows the decoder, too. }
  Result := TTextDecoder(TGenericTransformStream(C.This).Extra);
end;

procedure GetDecoderName(C: TCall); begin C.ReturnText(UnicodeString(LowerCase(DecoderOf(C).Encoding.Name))); end;
procedure GetFatal(C: TCall); begin C.ReturnFlag(DecoderOf(C).IsFatal); end;
procedure GetIgnoresBOM(C: TCall); begin C.ReturnFlag(DecoderOf(C).IgnoresBOM); end;

{ --- text that becomes bytes --- }

type
  TEncodeTransformer = class(TStreamTransformer)
  public
    { The first half of a character with which the last chunk has ended, or #0. The second half may come yet. }
    Half: WideChar;
    function Transform(Controller: TStreamObject; Chunk: TTagged): TTagged; override;
    function Flush(Controller: TStreamObject): TTagged; override;
  end;

function TEncodeTransformer.Transform(Controller: TStreamObject; Chunk: TTagged): TTagged;
var
  Text: UnicodeString;
begin
  Text := ToUnicodeString(v8.object_.ToString(Chunk));
  Result := ResolvedPromise;
  if Text = '' then
    Exit;
  if Half <> #0 then
    Text := Half + Text;
  Half := #0;
  if (Text[Length(Text)] >= #$D800) and (Text[Length(Text)] <= #$DBFF) then
  begin
    Half := Text[Length(Text)];
    SetLength(Text, Length(Text) - 1);
  end;
  { Halves that stay alone become U+FFFD. }
  MakeWellFormed(Text);
  EnqueueBytes(Controller, UTF8Encode(Text));
end;

{ The second half has not come. }
function TEncodeTransformer.Flush(Controller: TStreamObject): TTagged;
begin
  if Half <> #0 then
    EnqueueBytes(Controller, #$EF#$BF#$BD);
  Result := ResolvedPromise;
end;

procedure NewEncoderStream(C: TCall); begin C.Return(TGenericTransformStream.Create(C, TEncodeTransformer.Create)); end;
procedure GetEncoderName(C: TCall); begin C.ReturnText('utf-8'); end;

procedure RegisterEncodingStreams;
begin
  Method(TextDecoderStream_constructor, NewDecoderStream);
  RegisterEnds(TextDecoderStream_readable, TextDecoderStream_writable);
  Getter(TextDecoderStream_encoding, GetDecoderName);
  Getter(TextDecoderStream_fatal, GetFatal);
  Getter(TextDecoderStream_ignoreBOM, GetIgnoresBOM);
  Method(TextEncoderStream_constructor, NewEncoderStream);
  RegisterEnds(TextEncoderStream_readable, TextEncoderStream_writable);
  Getter(TextEncoderStream_encoding, GetEncoderName);
end;

end.
