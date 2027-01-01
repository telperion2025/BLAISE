{ v8.builtins_uri - encodeURI and the like. After Chromium 150's v8/src/strings/uri.cc and
  v8/src/builtins/builtins-global.cc. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.builtins_uri;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallUriFunctions;

implementation

uses
  v8.builtins, v8.char_predicates, v8.contexts, v8.execution, v8.install, v8.isolate, v8.message_template, v8.messages,
  v8.object_, v8.objects, v8.string_;

const
  { signs that stay as they are, by the standard }
  kLetters = ['A'..'Z', 'a'..'z', '0'..'9'];
  kMarks = ['-', '_', '.', '!', '~', '*', '''', '(', ')'];
  kReserved = [';', '/', '?', ':', '@', '&', '=', '+', '$', ',', '#'];
  { those of escape are others }
  kNotEscaped = kLetters + ['@', '*', '_', '+', '-', '.', '/'];
  kHex: array[0..15] of AnsiChar = '0123456789ABCDEF';

type
  { only ASCII can be in such a set }
  TAsciiSet = set of AnsiChar;

{ URIError: URI malformed }
procedure ThrowMalformed;
begin
  ThrowError(TErrorKind.kURIError, TMessageTemplate.kURIMalformed);
end;

{ as % and two digits }
procedure AddByte(var B: TStringBuilder; Value: LongWord); inline;
begin
  B.AddChar(Ord('%'));
  B.AddChar(Ord(kHex[Value shr 4]));
  B.AddChar(Ord(kHex[Value and 15]));
end;

{ all that is not in Unescaped is written as the bytes of UTF-8 }
function Encode(V: TTagged; const Unescaped: TAsciiSet): TTagged;
var
  C: TChars;
  B: TStringBuilder;
  I: LongInt;
  Code: LongWord;
begin
  { anything can be given, and becomes a text }
  V := ToString(V);
  C := Chars(V);
  B.Init(C.Length);
  I := 0;
  while I < C.Length do
  begin
    Code := CodePointAt(C, I);
    { two halves count as one character }
    Inc(I, 1 + Ord(Code > $FFFF));
    { ASCII }
    if Code < 128 then
      if AnsiChar(Code) in Unescaped then
        B.AddChar(Code)
      else
        AddByte(B, Code)
    { two bytes }
    else if Code < $800 then
    begin
      AddByte(B, $C0 or Code shr 6);
      AddByte(B, $80 or Code and 63);
    end
    else if Code <= $FFFF then
    begin
      { half a character has no bytes }
      if Code and $F800 = $D800 then
        ThrowMalformed;
      AddByte(B, $E0 or Code shr 12);
      AddByte(B, $80 or Code shr 6 and 63);
      AddByte(B, $80 or Code and 63);
    end
    { four bytes }
    else
    begin
      AddByte(B, $F0 or Code shr 18);
      AddByte(B, $80 or Code shr 12 and 63);
      AddByte(B, $80 or Code shr 6 and 63);
      AddByte(B, $80 or Code and 63);
    end;
  end;
  Result := B.Finish;
end;

{ those of Reserved stay as they are written }
function Decode(V: TTagged; const Reserved: TAsciiSet): TTagged;
var
  C: TChars;
  B: TStringBuilder;
  I, Start, Count: LongInt;
  Code, Next, Least: LongWord;

  { of % and two digits }
  function ReadByte: LongWord;
  var
    High_, Low_: LongInt;
  begin
    { there must be a % for each byte }
    if (I + 3 > C.Length) or (CharAt(C, I) <> Ord('%')) then
      ThrowMalformed;
    High_ := HexValue(CharAt(C, I + 1));
    Low_ := HexValue(CharAt(C, I + 2));
    { no digits }
    if (High_ < 0) or (Low_ < 0) then
      ThrowMalformed;
    Inc(I, 3);
    Result := High_ shl 4 or Low_;
  end;

begin
  V := ToString(V);
  C := Chars(V);
  B.Init(C.Length);
  I := 0;
  while I < C.Length do
  begin
    { most signs stay as they are }
    if CharAt(C, I) <> Ord('%') then
    begin
      B.AddChar(CharAt(C, I));
      Inc(I);
      Continue;
    end;
    { needed if the sign must stay as it was }
    Start := I;
    Code := ReadByte;
    { one byte alone }
    if Code < 128 then
    begin
      if AnsiChar(Code) in Reserved then
        { decoded it would mean something else in an address }
        B.AddPart(V, Start, I)
      else
        B.AddChar(Code);
      Continue;
    end;
    case Code of
      { the first byte says how many follow }
      $C2..$DF:
        begin
          Count := 1;
          Code := Code and $1F;
          Least := $80;
        end;
      $E0..$EF:
        begin
          Count := 2;
          Code := Code and $F;
          Least := $800;
        end;
      $F0..$F4:
        begin
          Count := 3;
          Code := Code and 7;
          Least := $10000;
        end;
    else
      ThrowMalformed;
    end;
    { the bytes behind the first one }
    while Count > 0 do
    begin
      Next := ReadByte;
      { all further ones begin with 10 in bits }
      if Next and $C0 <> $80 then
        ThrowMalformed;
      Code := Code shl 6 or Next and $3F;
      Dec(Count);
    end;
    { written longer than needed, too large, or half a character }
    if (Code < Least) or (Code > $10FFFF) or (Code and $FFFFF800 = $D800) then
      ThrowMalformed;
    { one or two units }
    B.AddCodePoint(Code);
  end;
  Result := B.Finish;
end;

{ decodeURI(text): leaves what has a meaning in an address }
function DecodeUri(const A: TArguments): TTagged;
begin
  Result := Decode(A[0], kReserved);
end;

{ decodeURIComponent(text): decodes everything }
function DecodeUriComponent(const A: TArguments): TTagged;
begin
  Result := Decode(A[0], []);
end;

{ encodeURI(text): for a whole address }
function EncodeUri(const A: TArguments): TTagged;
begin
  Result := Encode(A[0], kLetters + kMarks + kReserved);
end;

{ encodeURIComponent(text): for one part of an address }
function EncodeUriComponent(const A: TArguments): TTagged;
begin
  Result := Encode(A[0], kLetters + kMarks);
end;

{ the way of old times, which knows no UTF-8 }
function Escape(const A: TArguments): TTagged;
var
  Shift: LongInt;
  V: TTagged;
  C: TChars;
  B: TStringBuilder;
  I: LongInt;
  Code: LongWord;
begin
  V := ToString(A[0]);
  C := Chars(V);
  B.Init(C.Length);
  { one unit after the other, so halves are written alone }
  for I := 0 to C.Length - 1 do
  begin
    Code := CharAt(C, I);
    { letters, digits and a few signs }
    if (Code < 128) and (AnsiChar(Code) in kNotEscaped) then
      B.AddChar(Code)
    { %xx }
    else if Code < 256 then
      AddByte(B, Code)
    else
    begin
      { four digits }
      B.AddAscii('%u');
      for Shift := 3 downto 0 do
        B.AddChar(Ord(kHex[Code shr (Shift * 4) and 15]));
    end;
  end;
  Result := B.Finish;
end;

{ what makes no sense stays as it is, without an error }
function Unescape(const A: TArguments): TTagged;
var
  V: TTagged;
  C: TChars;
  B: TStringBuilder;
  I: LongInt;
  Code: LongWord;

  { of so many digits. False if they are none }
  function ReadDigits(At, Count: LongInt): Boolean;
  var
    J, Digit: LongInt;
  begin
    { the text ends before that }
    if At + Count > C.Length then
      Exit(False);
    Code := 0;
    { the digits as one number }
    for J := At to At + Count - 1 do
    begin
      Digit := HexValue(CharAt(C, J));
      { other signs may stand there, which is no error here }
      if Digit < 0 then
        Exit(False);
      Code := Code shl 4 or LongWord(Digit);
    end;
    Result := True;
  end;

begin
  V := ToString(A[0]);
  C := Chars(V);
  B.Init(C.Length);
  I := 0;
  while I < C.Length do
  begin
    { %uxxxx or %xx, and else the sign itself }
    if CharAt(C, I) = Ord('%') then
      if (I + 1 < C.Length) and (CharAt(C, I + 1) = Ord('u')) and ReadDigits(I + 2, 4) then
      begin
        B.AddChar(Code);
        Inc(I, 6);
        Continue;
      end
      else if ReadDigits(I + 1, 2) then
      begin
        B.AddChar(Code);
        Inc(I, 3);
        Continue;
      end;
    { this one is copied }
    B.AddChar(CharAt(C, I));
    Inc(I);
  end;
  Result := B.Finish;
end;

{ all six are global functions }
procedure InstallUriFunctions;
begin
  InstallFunction(Global, 'decodeURI', DecodeUri, 1);
  InstallFunction(Global, 'decodeURIComponent', DecodeUriComponent, 1);
  InstallFunction(Global, 'encodeURI', EncodeUri, 1);
  InstallFunction(Global, 'encodeURIComponent', EncodeUriComponent, 1);
  InstallFunction(Global, 'escape', Escape, 1);
  InstallFunction(Global, 'unescape', Unescape, 1);
end;

end.
