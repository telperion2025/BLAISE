{ base.base64 - ported from base/base64.h and .cc, Chromium 150.0.7871.323.
  Copyright 2011 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: there is always modp_b64, and not simdutf, which
  gives the same. So Base64EncodeEarlyStartup is not needed. }
unit base.base64;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses base.strings.string_view, base.containers.span;

type
  { What Base64Decode accepts }
  TBase64DecodePolicy = (
    { what Base64Encode writes }
    kStrict,
    { as https://infra.spec.whatwg.org/#forgiving-base64-decode has it: spaces
      do not count, and the = at the end may be left out }
    kForgiving);

{ The text for some bytes, with = at the end where it is needed }
function Base64Encode(const Input: TByteSpan): RawByteString; overload;
function Base64Encode(const Input: TStringView): RawByteString; overload;
{ the same, behind what Output has already }
procedure Base64EncodeAppend(const Input: TByteSpan; var Output: RawByteString);
{ Output is only changed when it is right. It may be the text itself }
function Base64Decode(const Input: TStringView; var Output: RawByteString;
  Policy: TBase64DecodePolicy = TBase64DecodePolicy.kStrict): Boolean; overload;
{ always kStrict. If it is not right the result is False, and Output is empty }
function Base64Decode(const Input: TStringView; out Output: TByteArray): Boolean; overload;

implementation

uses base.strings.string_util, modp_b64;

procedure Base64EncodeAppend(const Input: TByteSpan; var Output: RawByteString);
var Before, Len, Written: SizeInt;
begin
  { a longer text would have a length that does not fit in its type }
  CHECK(Input.Len <= MODP_B64_MAX_INPUT_LEN);
  Before := Length(Output);
  Len := ModpB64EncodeDataLen(Input.Len);
  { nor may both together be too long for a string }
  CHECK(Len <= High(SizeInt) - Before);
  if Len = 0 then Exit;
  { make room once, and have the characters written straight into it }
  SetLength(Output, Before + Len);
  Written := ModpB64EncodeData(PByte(Pointer(Output)) + Before, Input.Data, Input.Len);
  CHECK(Written = Len);
end;

function Base64Encode(const Input: TByteSpan): RawByteString;
var R: RawByteString;
begin
  { a variable of its own, since what a string function's Result has at first is
    that of the caller's variable }
  R := '';
  Base64EncodeAppend(Input, R);
  Result := R;
end;

function Base64Encode(const Input: TStringView): RawByteString;
begin
  Result := Base64Encode(AsByteSpan(Input));
end;

function Base64Decode(const Input: TStringView; var Output: RawByteString; Policy: TBase64DecodePolicy): Boolean;
const
  kInfraAsciiWhitespace = #9#10#12#13' ';
{ tabulator, line feed, form feed, carriage return, space: what the
  specification counts as space }
var
  Decoded, Bare: RawByteString;
  Written: SizeInt;
begin
  { room for the most that so many characters can stand for; cut to the real
    length below }
  SetLength(Decoded, ModpB64DecodeLen(Input.Len));
  if Policy = TBase64DecodePolicy.kStrict then
    Written := ModpB64Decode(Pointer(Decoded), PByte(Input.Data), Input.Len, TModpDecodePolicy.kStrict)
  else
  begin
    { most have no spaces, so it is tried first without looking for any }
    Written := ModpB64Decode(Pointer(Decoded), PByte(Input.Data), Input.Len, TModpDecodePolicy.kForgiving);
    if Written = MODP_B64_ERROR then
    begin
      { now without the spaces. If it is still wrong, it was not only for them }
      RemoveChars(Input, SV(kInfraAsciiWhitespace), Bare);
      Written := ModpB64Decode(Pointer(Decoded), Pointer(Bare), Length(Bare), TModpDecodePolicy.kForgiving);
    end;
  end;
  if Written = MODP_B64_ERROR then Exit(False);
  CHECK(Written <= Length(Decoded));
  SetLength(Decoded, Written);
  { only here, so that Output keeps its value after an error, and so that it may
    share its characters with Input }
  Output := Decoded;
  Result := True;
end;

function Base64Decode(const Input: TStringView; out Output: TByteArray): Boolean;
var Written: SizeInt;
begin
  SetLength(Output, ModpB64DecodeLen(Input.Len));
  Written := ModpB64Decode(Pointer(Output), PByte(Input.Data), Input.Len, TModpDecodePolicy.kStrict);
  Result := Written <> MODP_B64_ERROR;
  if Result then SetLength(Output, Written) else Output := nil;
end;

end.
