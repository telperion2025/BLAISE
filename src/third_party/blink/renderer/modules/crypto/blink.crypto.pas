{ blink.crypto - window.crypto: numbers that nobody can guess, and hashes. After Chromium 150's
  third_party/blink/renderer/modules/crypto/: crypto.cc and a part of subtle_crypto.cc. Copyright 2011 Google Inc.,
  2013 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: of crypto.subtle there is only digest so far. Everything with keys is not there at all, so
  that a script can see that. }
unit blink.crypto;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

procedure RegisterCrypto;

implementation

uses
  SysUtils, blaise.platform, boringssl.digest, v8.objects, v8.object_, v8.js_objects, v8.js_array_buffer, v8.string_,
  v8.promise, v8.elements_kind, v8.roots,
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.idl, blink.local_frame;

type
  TSubtleCrypto = class(TScriptWrappable)
  public
    function IdlInterface: LongInt; override;
  end;

  TCrypto = class(TScriptWrappable)
  public
    Subtle: TSubtleCrypto;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

function TSubtleCrypto.IdlInterface: LongInt;
begin
  Result := iSubtleCrypto;
end;

function TCrypto.IdlInterface: LongInt;
begin
  Result := iCrypto;
end;

procedure TCrypto.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Subtle);
end;

{ One for each window. }
procedure GetCrypto(C: TCall);
var
  W: TDOMWindow;
  Obj: TCrypto;
begin
  W := WindowOfRealm(C.Realm);
  Obj := TCrypto(W.Parts['crypto']);
  if Obj = nil then
  begin
    Obj := TCrypto.Create;
    W.Parts['crypto'] := Obj;
    Obj.Subtle := TSubtleCrypto.Create;
  end;
  C.Return(Obj);
end;

procedure GetSubtle(C: TCall);
begin
  C.Return(TCrypto(C.This).Subtle);
end;

{ The system is asked for them, and there is no other source: rather an error than numbers that somebody could guess. }
function Fill(C: TCall; P: Pointer; Size: SizeInt): Boolean;
begin
  Result := (Size = 0) or PlatformRandom(P, Size);
  if not Result then
    C.Throw(TDOMExceptionCode.kOperationError, 'The system has no random numbers.');
end;

{ Of those that have no whole numbers. }
function NameOfView(V: TTagged): UnicodeString;
begin
  if TypeOf(V) = TInstanceType.JS_DATA_VIEW then
    Exit('DataView');
  case KindOf(V) of
    TElementsKind.FLOAT16_ELEMENTS: Result := 'Float16';
    TElementsKind.FLOAT32_ELEMENTS: Result := 'Float32';
  else
    Result := 'Float64';
  end;
end;

{ getRandomValues(array): fills it, and gives it back. }
procedure GetRandomValues(C: TCall);
const
  kMost = 65536;
var
  V: TTagged;
  Size: SizeInt;
begin
  V := C.Value(0);
  if (TypeOf(V) = TInstanceType.JS_DATA_VIEW) or (KindOf(V) in [TElementsKind.FLOAT16_ELEMENTS,
    TElementsKind.FLOAT32_ELEMENTS, TElementsKind.FLOAT64_ELEMENTS]) then
  begin
    C.Throw(TDOMExceptionCode.kTypeMismatchError, 'The provided ArrayBufferView is of type ''' +
      NameOfView(V) + ''', which is not an integer array type.');
    Exit;
  end;
  Size := 0;
  if not IsOutOfBounds(V) then
    Size := ViewByteLength(V);
  if Size > kMost then
  begin
    C.Throw(TDOMExceptionCode.kQuotaExceededError, 'The ArrayBufferView''s byte length (' +
      UnicodeString(IntToStr(Size)) + ') exceeds the number of bytes of entropy available via this API (65536).');
    Exit;
  end;
  if (Size = 0) or Fill(C, TypedArrayData(V), Size) then
    C.ReturnValue(V);
end;

{ A name of 122 random bits, as RFC 9562 has it in its version 4. }
procedure RandomUUID(C: TCall);
var
  Bytes: array[0..15] of Byte;
  I: LongInt;
  S: string;
begin
  if not Fill(C, @Bytes, SizeOf(Bytes)) then
    Exit;
  Bytes[6] := Bytes[6] and $0F or $40;
  Bytes[8] := Bytes[8] and $3F or $80;
  S := '';
  for I := 0 to High(Bytes) do
  begin
    if I in [4, 6, 8, 10] then
      S := S + '-';
    S := S + LowerCase(IntToHex(Bytes[I], 2));
  end;
  C.ReturnText(UnicodeString(S));
end;

{ digest(algorithm, data). The algorithm is a name, or an object with a name. }
procedure Digest(C: TCall);
const
  kNames: array[TEVP_MD] of UnicodeString = ('SHA-1', 'SHA-224', 'SHA-256', 'SHA-384', 'SHA-512');
var
  Name: UnicodeString;
  V, Promise: TTagged;
  Md: TEVP_MD;
  Data: RawByteString;
begin
  V := C.Value(0);
  { read before anything that the script could do in between }
  Data := BytesOf(C.Value(1));
  if IsReceiver(V) then
  begin
    V := GetProperty(V, InternalizeAscii('name'));
    if V = UndefinedValue then
    begin
      C.ThrowType('Algorithm: name: Missing or not a string');
      Exit;
    end;
  end;
  Name := UnicodeString(UpperCase(UTF8Encode(ToUnicodeString(ToString(V)))));
  for Md := Low(TEVP_MD) to High(TEVP_MD) do
    if (kNames[Md] = Name) and (Md <> TEVP_MD.sha224) then
    begin
      Promise := NewPromise;
      FulfillPromise(Promise, NewBuffer(EVP_Digest(Md, Data)));
      C.ReturnValue(Promise);
      Exit;
    end;
  C.Throw(TDOMExceptionCode.kNotSupportedError, 'Algorithm: Unrecognized name');
end;

procedure RegisterCrypto;
begin
  Getter(WindowOrWorkerGlobalScope_crypto, GetCrypto);
  Getter(Crypto_subtle, GetSubtle);
  Method(Crypto_getRandomValues, GetRandomValues);
  Method(Crypto_randomUUID, RandomUUID);
  Method(SubtleCrypto_digest, Digest);
end;

end.
