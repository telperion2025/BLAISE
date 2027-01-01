{ blink.atomic_string - strings of which there is only one of each kind, so that
  comparing two of them is comparing two pointers. Ported from
  platform/wtf/text/atomic_string.h, .cc and atomic_string_table.h, .cc of
  Blink, Chromium 150.0.7871.323. Copyright (C) 2004, 2005, 2006, 2008 Apple
  Inc. and 2013 Google Inc.; Pascal version copyright (c) 2026 Andrew Christison.
  GNU LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:

  - WTF::String is UnicodeString, everywhere. There are none of 8 bits.
  - TAtomicString is a UnicodeString that the table holds as well. The table
    lets go of those that nobody else has when it would have to grow.
  - The empty string and the null string are the same. What has to tell them
    apart, as the value of an attribute, has another way of saying "none". }
unit blink.atomic_string;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

type
  TAtomicString = record
  private
    FText: UnicodeString;
  public
    constructor Create(const Text: UnicodeString); overload;
    constructor Create(Data: PWideChar; Len: SizeInt); overload;
    function IsEmpty: Boolean; inline;
    function Length: SizeInt; inline;
    { good for as long as the string is there }
    function Hash: PtrUInt; inline;
    { itself, if there is nothing to change }
    function ToAsciiLower: TAtomicString;
    function ToAsciiUpper: TAtomicString;
    class operator Implicit(const S: TAtomicString): UnicodeString; inline;
    class operator Equal(const A, B: TAtomicString): Boolean; inline;
    class operator NotEqual(const A, B: TAtomicString): Boolean; inline;
    property Text: UnicodeString read FText;
  end;

{ how many there are }
function AtomicStringTableSize: SizeInt;

implementation

uses blink.string_functions;

type
  TEntry = record
    Hash: LongWord;
    Text: UnicodeString;
  end;

var
  { a power of two; an empty Text is a free place }
  Table: array of TEntry;
  Used: SizeInt;

{$push}{$R-}{$Q-}
{ Overflow is wanted here. }
function HashOf(Data: PWideChar; Len: SizeInt): LongWord;
var I: SizeInt;
begin
  Result := LongWord(Len);
  for I := 0 to Len - 1 do Result := (Result xor Ord(Data[I])) * LongWord($01000193);
  Result := Result xor (Result shr 15);
end;
{$pop}

{ where it is, or where it would go }
function PlaceOf(Data: PWideChar; Len: SizeInt; Code: LongWord): SizeInt;
begin
  Result := Code and High(Table);
  while True do
    with Table[Result] do
    begin
      if Text = '' then Exit;
      if (Hash = Code) and (System.Length(Text) = Len) and
         (CompareByte(Pointer(Text)^, Data^, Len * 2) = 0) then Exit;
      Result := (Result + 1) and High(Table);
    end;
end;

{ makes room, first by letting go of what only the table has }
procedure Rehash;
var Old: array of TEntry; I, Kept, Size: SizeInt;
begin
  Kept := 0;
  for I := 0 to High(Table) do
    if Table[I].Text <> '' then
      if StringRefCount(Table[I].Text) = 1 then Table[I].Text := '' else Inc(Kept);
  Size := 1024;
  while Size < Kept * 3 do Size := Size * 2;
  Old := Table;
  Table := nil;
  SetLength(Table, Size);
  Used := Kept;
  for I := 0 to High(Old) do
    if Old[I].Text <> '' then
      Table[PlaceOf(Pointer(Old[I].Text), System.Length(Old[I].Text), Old[I].Hash)] := Old[I];
end;

{ Each text is in the table once. So two atomic strings are the same if they are the same pointer, which makes comparing
  the names of elements and attributes quick. }
function Find(Data: PWideChar; Len: SizeInt; const Whole: UnicodeString): UnicodeString;
var Hash: LongWord; I: SizeInt;
begin
  if Len = 0 then Exit('');
  if Used * 2 >= System.Length(Table) then Rehash;
  Hash := HashOf(Data, Len);
  I := PlaceOf(Data, Len, Hash);
  if Table[I].Text = '' then
  begin
    Table[I].Hash := Hash;
    { a constant of the program has no count, so it is copied }
    if (Whole <> '') and (StringRefCount(Whole) > 0) then Table[I].Text := Whole
    else SetString(Table[I].Text, Data, Len);
    Inc(Used);
  end;
  Result := Table[I].Text;
end;

constructor TAtomicString.Create(const Text: UnicodeString);
begin
  FText := Find(Pointer(Text), System.Length(Text), Text);
end;

constructor TAtomicString.Create(Data: PWideChar; Len: SizeInt);
begin
  FText := Find(Data, Len, '');
end;

{ The empty text is never in the table, it is nil. }
function TAtomicString.IsEmpty: Boolean;
begin
  Result := Pointer(FText) = nil;
end;

function TAtomicString.Length: SizeInt;
begin
  Result := System.Length(FText);
end;

function TAtomicString.Hash: PtrUInt;
begin
  Result := PtrUInt(Pointer(FText)) shr 4;
end;

function TAtomicString.ToAsciiLower: TAtomicString;
begin
  if HasAsciiUpper(FText) then Result := TAtomicString.Create(ToAsciiLowerString(FText)) else Result := Self;
end;

function TAtomicString.ToAsciiUpper: TAtomicString;
begin
  Result := TAtomicString.Create(ToAsciiUpperString(FText));
end;

class operator TAtomicString.Implicit(const S: TAtomicString): UnicodeString;
begin
  Result := S.FText;
end;

class operator TAtomicString.Equal(const A, B: TAtomicString): Boolean;
begin
  Result := Pointer(A.FText) = Pointer(B.FText);
end;

class operator TAtomicString.NotEqual(const A, B: TAtomicString): Boolean;
begin
  Result := Pointer(A.FText) <> Pointer(B.FText);
end;

function AtomicStringTableSize: SizeInt;
begin
  Result := Used;
end;

end.
