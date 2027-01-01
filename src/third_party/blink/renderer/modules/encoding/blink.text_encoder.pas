{ blink.text_encoder - TextEncoder and TextDecoder, with which scripts turn texts into bytes and back. After Chromium
  150's third_party/blink/renderer/modules/encoding/: text_encoder.cc and text_decoder.cc. Copyright 2013 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: the decoders of platform/wtf/text know no beginning and no end. So what comes in pieces is
  kept from the last place at which a character surely ended, and read once more with the next piece. }
unit blink.text_encoder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.script_wrappable, blink.text_encoding, blink.v8_binding;

type
  TTextDecoder = class(TScriptWrappable)
  public
    Encoding: TTextEncoding;
    IsFatal, IgnoresBOM: Boolean;
    { Bytes that may still be read in another way when more come, and how many characters of them the script has. }
    Rest: RawByteString;
    Given: SizeInt;
    { the last call has said that more will come }
    IsWithin: Boolean;
    { the mark at the beginning has been looked for }
    BOMSeen: Boolean;
    function IdlInterface: LongInt; override;
    function Decode(const Data: RawByteString; IsLast: Boolean; out Text: UnicodeString): Boolean;
  end;

{ What a script calls an encoding. False, and an error for the script, if there is none with that name. }
function EncodingFor(C: TCall; Index: LongInt; out Encoding: TTextEncoding): Boolean;
procedure RegisterEncoding;

implementation

uses
  SysUtils, base.containers.span, v8.objects, v8.object_, v8.js_objects, v8.js_array_buffer, v8.roots, blink.idl,
  blink.string_functions;

type
  TTextEncoder = class(TScriptWrappable)
  public
    function IdlInterface: LongInt; override;
  end;

function TTextEncoder.IdlInterface: LongInt;
begin
  Result := iTextEncoder;
end;

function TTextDecoder.IdlInterface: LongInt;
begin
  Result := iTextDecoder;
end;

{ How many bytes at the end begin a character that is not complete, but may become one. }
function UnfinishedUtf8(const S: RawByteString): SizeInt;
var
  I, Back, Needed: SizeInt;
  B, Second: Byte;
begin
  Result := 0;
  for Back := 1 to 3 do
  begin
    I := Length(S) - Back + 1;
    if I < 1 then
      Exit;
    B := Ord(S[I]);
    if B and $C0 = $80 then
      Continue;
    case B of
      $C2..$DF: Needed := 2;
      $E0..$EF: Needed := 3;
      $F0..$F4: Needed := 4;
    else
      Exit;
    end;
    if Back >= Needed then
      Exit;
    if Back > 1 then
    begin
      { some second bytes make it wrong at once: too long, halves of characters, or beyond the last one }
      Second := Ord(S[I + 1]);
      if (B = $E0) and (Second < $A0) or (B = $ED) and (Second > $9F) or (B = $F0) and (Second < $90) or
        (B = $F4) and (Second > $8F) then
        Exit;
    end;
    Exit(Back);
  end;
end;

{ The same for UTF-16: an odd byte, or the first half of a pair. }
function UnfinishedUtf16(const S: RawByteString; IsLittleEndian: Boolean): SizeInt;
var
  High_: Byte;
begin
  Result := Length(S) and 1;
  if Length(S) - Result < 2 then
    Exit;
  High_ := Ord(S[Length(S) - Result - Ord(not IsLittleEndian)]);
  if High_ and $FC = $D8 then
    Inc(Result, 2);
end;

{ False if there is something wrong in it and that counts as an error. }
function TTextDecoder.Decode(const Data: RawByteString; IsLast: Boolean; out Text: UnicodeString): Boolean;
var
  All: RawByteString;
  Whole: UnicodeString;
  Held, Safe, Count: SizeInt;
  HasError, IsKnown: Boolean;
begin
  All := Rest + Data;
  Rest := '';
  IsKnown := (Encoding.Name = 'UTF-8') or (Copy(Encoding.Name, 1, 6) = 'UTF-16');
  if IsKnown then
  begin
    Held := 0;
    if not IsLast then
      if Encoding.Name = 'UTF-8' then
        Held := UnfinishedUtf8(All)
      else
        Held := UnfinishedUtf16(All, Encoding.Name = 'UTF-16LE');
    Rest := Copy(All, Length(All) - Held + 1, Held);
    SetLength(All, Length(All) - Held);
    Text := Encoding.Decode(AsByteSpan(All), HasError);
    if HasError and IsFatal then
      Exit(False);
  end
  else
  begin
    Whole := Encoding.Decode(AsByteSpan(All), HasError);
    Count := Length(Whole);
    if not IsLast then
    begin
      { a character that is cut off looks like an error at the very end }
      if HasError and (Count > 0) and (Whole[Count] = #$FFFD) then
      begin
        Dec(Count);
        HasError := Pos(#$FFFD, Copy(Whole, 1, Count)) > 0;
      end;
    end;
    if HasError and IsFatal then
      Exit(False);
    if Count < Given then
      Count := Given;
    Text := Copy(Whole, Given + 1, Count - Given);
    Given := Count;
    if not IsLast then
    begin
      Rest := All;
      { A byte below $30 is never the second one of a character, so all before it is over. Only ISO-2022-JP remembers
        more. }
      Safe := Length(All);
      while (Safe > 0) and (Ord(All[Safe]) >= $30) do
        Dec(Safe);
      if (Encoding.Name <> 'ISO-2022-JP') and (Safe > 0) then
      begin
        Rest := Copy(All, Safe + 1, MaxInt);
        Given := Count - Length(Encoding.Decode(AsByteSpan(Copy(All, 1, Safe))));
        if Given < 0 then
          Given := 0;
      end;
    end;
  end;
  { The mark at the beginning is no part of the text, unless the script wants to see it. }
  if not BOMSeen and (Text <> '') then
  begin
    BOMSeen := True;
    if IsKnown and not IgnoresBOM and (Text[1] = #$FEFF) then
      Delete(Text, 1, 1);
  end;
  if IsLast then
  begin
    BOMSeen := False;
    Given := 0;
  end;
  Result := True;
end;

{ --- for scripts --- }

procedure NewEncoder(C: TCall);
begin
  C.Return(TTextEncoder.Create);
end;

procedure GetEncoderName(C: TCall);
begin
  C.ReturnText('utf-8');
end;

{ The bindings have replaced halves of characters by U+FFFD already. }
procedure Encode(C: TCall);
begin
  C.ReturnValue(NewBytes(UTF8Encode(C.Text(0))));
end;

{ Writes as many whole characters as there is room for, and says how many units it has read and how many bytes it has
  written. }
procedure EncodeInto(C: TCall);
var
  Text: UnicodeString;
  Bytes: RawByteString;
  Room, Read, Size, Width: SizeInt;
  Target, Answer: TTagged;
begin
  Text := C.Text(0);
  Target := C.Value(1);
  Room := 0;
  if not IsOutOfBounds(Target) then
    Room := ViewByteLength(Target);
  Read := 0;
  Size := 0;
  while Read < Length(Text) do
  begin
    Width := 1;
    case Ord(Text[Read + 1]) of
      0..$7F: Inc(Size);
      $80..$7FF: Inc(Size, 2);
      $D800..$DBFF:
        begin
          Inc(Size, 4);
          Width := 2;
        end;
    else
      Inc(Size, 3);
    end;
    if Size > Room then
      Break;
    Inc(Read, Width);
  end;
  Bytes := UTF8Encode(Copy(Text, 1, Read));
  if Bytes <> '' then
    Move(Bytes[1], TypedArrayData(Target)^, Length(Bytes));
  Answer := NewObject;
  C.ReturnValue(Answer);
  SetField(Answer, 'read', NewNumber(Read));
  SetField(Answer, 'written', NewNumber(Length(Bytes)));
end;

function EncodingFor(C: TCall; Index: LongInt; out Encoding: TTextEncoding): Boolean;
var
  Name: UnicodeString;
begin
  Name := C.Text(Index);
  Encoding := TTextEncoding.Create(string(StripLeadingAndTrailingHTMLSpaces(Name)));
  Result := (Pos(#0, Name) = 0) and Encoding.IsValid and (Encoding.Name <> 'replacement');
  if not Result then
    C.ThrowRange('The encoding label provided (''' + Name + ''') is invalid.');
end;

{ new TextDecoder(label, options). }
procedure NewDecoder(C: TCall);
var
  D: TTextDecoder;
  Encoding: TTextEncoding;
begin
  if not EncodingFor(C, 0, Encoding) then
    Exit;
  D := TTextDecoder.Create;
  D.Encoding := Encoding;
  D.IsFatal := C.Args[1].FieldFlag('fatal');
  D.IgnoresBOM := C.Args[1].FieldFlag('ignoreBOM');
  C.Return(D);
end;

procedure GetDecoderName(C: TCall);
begin
  C.ReturnText(UnicodeString(LowerCase(TTextDecoder(C.This).Encoding.Name)));
end;

procedure GetFatal(C: TCall); begin C.ReturnFlag(TTextDecoder(C.This).IsFatal); end;
procedure GetIgnoresBOM(C: TCall); begin C.ReturnFlag(TTextDecoder(C.This).IgnoresBOM); end;

{ decode(bytes, options). With stream more comes later. }
procedure Decode(C: TCall);
var
  D: TTextDecoder;
  Data: RawByteString;
  Text: UnicodeString;
  Follows: Boolean;
begin
  D := TTextDecoder(C.This);
  Data := '';
  if C.Has(0) then
    Data := BytesOf(C.Value(0));
  Follows := C.Args[1].FieldFlag('stream');
  if not D.IsWithin then
  begin
    D.Rest := '';
    D.Given := 0;
    D.BOMSeen := False;
  end;
  D.IsWithin := Follows;
  if D.Decode(Data, not Follows, Text) then
    C.ReturnText(Text)
  else
  begin
    D.IsWithin := False;
    C.ThrowType('The encoded data was not valid.');
  end;
end;

procedure RegisterEncoding;
begin
  Method(TextEncoder_constructor, NewEncoder);
  Getter(TextEncoder_encoding, GetEncoderName);
  Method(TextEncoder_encode, Encode);
  Method(TextEncoder_encodeInto, EncodeInto);
  Method(TextDecoder_constructor, NewDecoder);
  Getter(TextDecoder_encoding, GetDecoderName);
  Getter(TextDecoder_fatal, GetFatal);
  Getter(TextDecoder_ignoreBOM, GetIgnoresBOM);
  Method(TextDecoder_decode, Decode);
end;

end.
