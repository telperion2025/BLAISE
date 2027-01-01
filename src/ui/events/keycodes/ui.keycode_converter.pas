{ ui.keycode_converter - what the keys of a keyboard are called, from the numbers that systems have for them. After
  Chromium 150's ui/events/keycodes/dom/keycode_converter.cc, keysym_to_unicode.cc and keyboard_code_conversion_xkb.cc.
  Copyright 2014 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Two things are to be told apart. The code says where a key is: KeyQ is the first one above KeyA, whatever is printed
  on it. The key says what it means, with the layout that somebody has chosen: q in Berlin and a in Paris.

  What is different here: the names are texts and not numbers of their own,
    since that is what the page gets in the end. }
unit ui.keycode_converter;

{$mode delphi}{$H+}

interface

type
  TDomCodeEntry = record
    { of a keyboard at USB: the page of the table of usages, and the number there. Those of keyboards are on page 7 }
    Usb: LongWord;
    { numbers of Linux's input devices, of Windows, and of macOS }
    Evdev, Windows, Mac: Word;
    Name: string[23];
  end;

  TKeySymName = record
    { of the X Window System }
    KeySym: LongWord;
    { of a dead key: the accent, as a character that combines with the one before it }
    Dead: Word;
    Name: string[23];
  end;

{ where the key is, as KeyboardEvent.code says it. '' if nobody has named it }
function CodeFromUsb(Number: LongInt): UnicodeString;
function CodeFromEvdev(Number: LongInt): UnicodeString;
{ Number is the scan code, with $E000 added for those that have a second one like them }
function CodeFromWindows(Number: LongInt): UnicodeString;
function CodeFromMac(Number: LongInt): UnicodeString;
{ the letter that a number of X stands for, or #0 if it is none }
function UnicodeFromKeySym(KeySym: LongWord): WideChar;
{ What the key means, as KeyboardEvent.key says it: a letter, a name such as Enter, or Dead. Accent is then what it puts
  on the next letter, and else #0. 'Unidentified' if the number is not known. }
function KeyFromKeySym(KeySym: LongWord; out Accent: WideChar): UnicodeString;
{ What a dead key and the key after it write together. Accent is a character that goes onto the one before it, such as
  $0301, and Key a letter: e gives é. If there is no such letter, both stand beside each other, and
    with a space only the
  accent is left. }
function WithAccent(Accent: WideChar; const Key: UnicodeString): UnicodeString;

implementation

uses
  icu.normalizer2;

{$I ui.key_tables.inc}

type
  { which of the numbers of an entry }
  TSystemOfKeys = (kUsb, kEvdev, kWindows, kMac);

{ There are 200 of them, and nobody types so fast that it would matter how they are searched. }
function FindCode(System_: TSystemOfKeys; Number: LongInt): UnicodeString;
var
  I, There: LongInt;
begin
  for I := 0 to High(kDomCodes) do
  begin
    case System_ of
      kUsb: There := kDomCodes[I].Usb;
      kEvdev: There := kDomCodes[I].Evdev;
      kWindows: There := kDomCodes[I].Windows;
    else
      There := kDomCodes[I].Mac;
    end;
    if There = Number then
      Exit(UnicodeString(kDomCodes[I].Name));
  end;
  Result := '';
end;

{ Number is only that on the page of keyboards. }
function CodeFromUsb(Number: LongInt): UnicodeString;
begin
  Result := FindCode(kUsb, $070000 or Number);
end;

function CodeFromEvdev(Number: LongInt): UnicodeString;
begin
  { in the table 0 is for keys that Linux does not have }
  if Number = 0 then
    Exit('');
  Result := FindCode(kEvdev, Number);
end;

function CodeFromWindows(Number: LongInt): UnicodeString;
begin
  if Number = 0 then
    Exit('');
  Result := FindCode(kWindows, Number);
end;

function CodeFromMac(Number: LongInt): UnicodeString;
begin
  if Number = $FFFF then
    Exit('');
  Result := FindCode(kMac, Number);
end;

function UnicodeFromKeySym(KeySym: LongWord): WideChar;
var
  Low_, High_, Middle: LongInt;
begin
  { those of Latin-1 are what they mean }
  if (KeySym >= $20) and (KeySym <= $7E) or (KeySym >= $A0) and (KeySym <= $FF) then
    Exit(WideChar(KeySym));
  { and so are the newer ones, but for a bit that says so. Characters beyond 16 bits are left out, as in Chromium }
  if KeySym and $FFE00000 = $01000000 then
  begin
    if KeySym and $1F0000 <> 0 then
      Exit(#0);
    Exit(WideChar(KeySym and $FFFF));
  end;
  { the rest is in the table, which is in order }
  Low_ := 0;
  High_ := High(kKeySymToUnicode);
  while Low_ <= High_ do
  begin
    Middle := (Low_ + High_) div 2;
    if kKeySymToUnicode[Middle, 0] = KeySym then
      Exit(WideChar(kKeySymToUnicode[Middle, 1]));
    if kKeySymToUnicode[Middle, 0] < KeySym then
      Low_ := Middle + 1
    else
      High_ := Middle - 1;
  end;
  Result := #0;
end;

function KeyFromKeySym(KeySym: LongWord; out Accent: WideChar): UnicodeString;
var
  I: LongInt;
  Letter: WideChar;
begin
  Accent := #0;
  { Backspace, Enter and others would also give a character, so the names come first. }
  for I := 0 to High(kKeySymNames) do
    if kKeySymNames[I].KeySym = KeySym then
    begin
      Accent := WideChar(kKeySymNames[I].Dead);
      Exit(UnicodeString(kKeySymNames[I].Name));
    end;
  Letter := UnicodeFromKeySym(KeySym);
  if Letter = #0 then
    Result := 'Unidentified'
  else
    Result := Letter;
end;

function WithAccent(Accent: WideChar; const Key: UnicodeString): UnicodeString;
const
  { the ones that go onto a letter, and the same with a place of their own }
  kAlone: array[0..12, 0..1] of Word = (($300, $60), ($301, $B4), ($302, $5E), ($303, $7E), ($304, $AF), ($306, $2D8),
    ($307, $2D9), ($308, $A8), ($30A, $B0), ($30B, $2DD), ($30C, $2C7), ($327, $B8), ($328, $2DB));
var
  Together: LongInt;
  I: LongInt;
begin
  Together := -1;
  if Length(Key) = 1 then Together := ComposePair(Ord(Key[1]), Ord(Accent));
  if (Together > 0) and (Together < $10000) then Exit(WideChar(Together));
  Result := '';
  for I := 0 to High(kAlone) do
    if kAlone[I, 0] = Ord(Accent) then Result := WideChar(kAlone[I, 1]);
  if Key <> ' ' then Result := Result + Key;
end;

end.
