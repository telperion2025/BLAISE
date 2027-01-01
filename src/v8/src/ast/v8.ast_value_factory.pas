{ v8.ast_value_factory - the strings of a script while it is read. Each is there once, so that two are the same if their
  addresses are. After Chromium 150's v8/src/ast/ast-value-factory.*. Copyright 2012 the V8 project authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here:
  - All characters have 16 bits. IsOneByte says whether 8 would do.
  - Those that every parser needs are made anew for each, not once for all. }
unit v8.ast_value_factory;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.zone;

{$I v8.ast_strings.inc}

type
  { a string of the script: a name or a text in quotation marks }
  TAstRawString = class(TZoneObject)
  private
    { a copy, as the script need not stay }
    FChars: PWideChar;
    FLength: LongInt;
    FHash: LongWord;
    FIsOneByte: Boolean;
    { with the same place in the table, and in the order in which they were made }
    FNextInTable, FNext: TAstRawString;
    FValue: PtrUInt;
  public
    function IsEmpty: Boolean; inline;
    { the number that it is, as the name of an element of an array }
    function AsArrayIndex(out Index: LongWord): Boolean;
    { is it a number that is written as numbers are, of any size? }
    function IsIntegerIndex: Boolean;
    function IsOneByteEqualTo(const Text: RawByteString): Boolean;
    function FirstCharacter: WideChar; inline;
    function IsPrivateName: Boolean; inline;
    function Text: UnicodeString;
    { below 0 if it comes before Other, by the numbers of the characters }
    function Compare(Other: TAstRawString): LongInt;
    property Chars: PWideChar read FChars;
    property Length: LongInt read FLength;
    property Hash: LongWord read FHash;
    property IsOneByte: Boolean read FIsOneByte;
    property Next: TAstRawString read FNext;
    { the string of the heap that it became, or 0 }
    property Value: PtrUInt read FValue write FValue;
  end;

  { several of them, one behind the other }
  TAstConsString = class(TZoneObject)
  private
    FParts: TZoneList<TAstRawString>;
    FValue: PtrUInt;
  public
    function AddString(S: TAstRawString): TAstConsString;
    function IsEmpty: Boolean; inline;
    function Text: UnicodeString;
    property Parts: TZoneList<TAstRawString> read FParts;
    property Value: PtrUInt read FValue write FValue;
  end;

  { finds a string by its characters, or makes it }
  TAstValueFactory = class
  private
    { lists of strings, by their hashes }
    FTable: array of TAstRawString;
    FCount: LongInt;
    FFirst, FLast: TAstRawString;
    { names that the parser asks for, such as eval and constructor }
    FConstants: array[TAstString] of TAstRawString;
    { names of one letter are very common }
    FCharacters: array[0..127] of TAstRawString;
    FEmptyConsString: TAstConsString;
    procedure Grow;
    function GetConstant(Which: TAstString): TAstRawString; inline;
  public
    { all goes into the zone that is active }
    constructor Create;
    function GetString(Chars: PWideChar; Length: LongInt): TAstRawString; overload;
    function GetString(const Text: UnicodeString): TAstRawString; overload;
    function OneCharacterString(C: LongInt): TAstRawString;
    function NewConsString: TAstConsString; overload;
    function NewConsString(First: TAstRawString; Second: TAstRawString = nil): TAstConsString; overload;
    property Constants[Which: TAstString]: TAstRawString read GetConstant; default;
    property EmptyConsString: TAstConsString read FEmptyConsString;
    { all others follow by Next }
    property First: TAstRawString read FFirst;
  end;

implementation

{ --- TAstRawString --- }

function TAstRawString.IsEmpty: Boolean;
begin
  Result := FLength = 0;
end;

function TAstRawString.IsIntegerIndex: Boolean;
var
  I: LongInt;
  Number: QWord;
begin
  { 01 and 1 are not the same name }
  if (FLength = 0) or (FLength > 16) or (FChars[0] = '0') and (FLength > 1) then
    Exit(False);
  Number := 0;
  for I := 0 to FLength - 1 do
  begin
    if (FChars[I] < '0') or (FChars[I] > '9') then
      Exit(False);
    Number := Number * 10 + Ord(FChars[I]) - Ord('0');
  end;
  { the largest whole number up to which a Double has them all }
  Result := Number <= QWord(9007199254740991);
end;

{ up to 4294967294 }
function TAstRawString.AsArrayIndex(out Index: LongWord): Boolean;
var
  I: LongInt;
  Number: QWord;
begin
  Index := 0;
  if (FLength > 10) or not IsIntegerIndex then
    Exit(False);
  Number := 0;
  for I := 0 to FLength - 1 do
    Number := Number * 10 + Ord(FChars[I]) - Ord('0');
  Result := Number < High(LongWord);
  if Result then
    Index := Number;
end;

function TAstRawString.IsOneByteEqualTo(const Text: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := System.Length(Text) = FLength;
  I := 0;
  while Result and (I < FLength) do
  begin
    Result := Ord(FChars[I]) = Ord(Text[I + 1]);
    Inc(I);
  end;
end;

{ there has to be one }
function TAstRawString.FirstCharacter: WideChar;
begin
  Result := FChars[0];
end;

{ only names can begin with # }
function TAstRawString.IsPrivateName: Boolean;
begin
  Result := (FLength > 0) and (FChars[0] = '#');
end;

function TAstRawString.Text: UnicodeString;
begin
  SetString(Result, FChars, FLength);
end;

function TAstRawString.Compare(Other: TAstRawString): LongInt;
var
  I: LongInt;
begin
  if Self = Other then
    Exit(0);
  I := 0;
  while (I < FLength) and (I < Other.FLength) do
  begin
    Result := Ord(FChars[I]) - Ord(Other.FChars[I]);
    if Result <> 0 then
      Exit;
    Inc(I);
  end;
  Result := FLength - Other.FLength;
end;

{ --- TAstConsString --- }

function TAstConsString.AddString(S: TAstRawString): TAstConsString;
begin
  { empty parts would only take room }
  if not S.IsEmpty then
    FParts.Add(S);
  Result := Self;
end;

function TAstConsString.IsEmpty: Boolean;
begin
  Result := FParts.Count = 0;
end;

function TAstConsString.Text: UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to FParts.Count - 1 do
    Result := Result + FParts[I].Text;
end;

{ --- TAstValueFactory --- }

constructor TAstValueFactory.Create;
var
  Which: TAstString;
  C: LongInt;
begin
  inherited Create;
  { enough for the names that are always there }
  SetLength(FTable, 512);
  for C := 0 to 127 do
    FCharacters[C] := GetString(UnicodeString(WideChar(C)));
  for Which := Low(TAstString) to High(TAstString) do
    FConstants[Which] := GetString(UnicodeString(kAstStrings[Which]));
  FEmptyConsString := TAstConsString.Create;
end;

function TAstValueFactory.GetConstant(Which: TAstString): TAstRawString;
begin
  Result := FConstants[Which];
end;

{ twice as many lists, so that they stay short }
procedure TAstValueFactory.Grow;
var
  Entry: TAstRawString;
  Mask: LongWord;
begin
  { a power of two minus one, to take the lowest bits }
  Mask := System.Length(FTable) * 2 - 1;
  FTable := nil;
  SetLength(FTable, Mask + 1);
  Entry := FFirst;
  while Entry <> nil do
  begin
    Entry.FNextInTable := FTable[Entry.FHash and Mask];
    FTable[Entry.FHash and Mask] := Entry;
    Entry := Entry.FNext;
  end;
end;

{$push}{$Q-}{$R-}
{ the same function as for strings in the heap, but without its seed }
function HashOf(Chars: PWideChar; Length: LongInt): LongWord;
var
  I: LongInt;
begin
  Result := Length;
  for I := 0 to Length - 1 do
  begin
    Result := LongWord(Result + Ord(Chars[I]));
    Result := LongWord(Result + Result shl 10);
    Result := Result xor (Result shr 6);
  end;
  Result := LongWord(Result + Result shl 3);
  Result := Result xor (Result shr 11);
  Result := LongWord(Result + Result shl 15);
end;
{$pop}

{ one that is the same is always found again }
function TAstValueFactory.GetString(Chars: PWideChar; Length: LongInt): TAstRawString;
var
  Hash, Bits: LongWord;
  I: LongInt;
begin
  Hash := HashOf(Chars, Length);
  Result := FTable[Hash and LongWord(High(FTable))];
  while Result <> nil do
  begin
    { nearly all others have another hash }
    if (Result.FHash = Hash) and (Result.FLength = Length) and
      ((Length = 0) or (CompareWord(Chars^, Result.FChars^, Length) = 0)) then
      Exit;
    Result := Result.FNextInTable;
  end;
  if FCount = System.Length(FTable) then
    Grow;
  Result := TAstRawString.Create;
  Result.FChars := ActiveZone.Allocate(Length * SizeOf(WideChar));
  Result.FLength := Length;
  Result.FHash := Hash;
  { all bits together tell if one character needs more than 8 }
  Bits := 0;
  for I := 0 to Length - 1 do
  begin
    Result.FChars[I] := Chars[I];
    Bits := Bits or Ord(Chars[I]);
  end;
  Result.FIsOneByte := Bits <= 255;
  Result.FNextInTable := FTable[Hash and LongWord(High(FTable))];
  FTable[Hash and LongWord(High(FTable))] := Result;
  { the list of all, in their order }
  if FLast = nil then
    FFirst := Result
  else
    FLast.FNext := Result;
  FLast := Result;
  Inc(FCount);
end;

function TAstValueFactory.GetString(const Text: UnicodeString): TAstRawString;
begin
  Result := GetString(PWideChar(Text), System.Length(Text));
end;

function TAstValueFactory.OneCharacterString(C: LongInt): TAstRawString;
begin
  Result := FCharacters[C];
end;

function TAstValueFactory.NewConsString: TAstConsString;
begin
  Result := TAstConsString.Create;
end;

function TAstValueFactory.NewConsString(First, Second: TAstRawString): TAstConsString;
begin
  Result := NewConsString.AddString(First);
  if Second <> nil then
    Result.AddString(Second);
end;

end.
