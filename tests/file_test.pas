{ file_test - reads the files that BoringSSL keeps its test vectors in. After
  crypto/test/file_test.h and .cc of BoringSSL at the commit in versions.sh.
  Copyright 2015-2016 The OpenSSL Project Authors, Copyright 2015 The BoringSSL
  Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache License 2.0,
  see licences/apache-2.0.txt.

  A test is a block of lines "Name = value" or "Name: value", with an empty line
  after it. A line "[Name = value]" counts for all tests that follow, until the
  next group of such lines. Values are bytes in hexadecimal, or text in quotes.

  What is different here: the text is given as a string, and names that a test
  does not read are not an error. }
unit file_test;

{$mode delphi}{$H+}

interface

type
  TFileTest = class
  private
    FText: RawByteString;
    FPos, FLine: SizeInt;
    { names and values, one after the other }
    FAttributes, FInstructions: array of RawByteString;
    function NextLine(out Line: RawByteString): Boolean;
  public
    constructor Create(const Text: RawByteString);
    { the next test; False at the end }
    function ReadNext: Boolean;
    { of the test, or else of the group that it is in }
    function HasAttribute(const Name: RawByteString): Boolean;
    function GetAttribute(const Name: RawByteString): RawByteString;
    function GetBytes(const Name: RawByteString): RawByteString;
    { to say which test it was }
    function Where: RawByteString;
  end;

function DecodeHex(const S: RawByteString): RawByteString;
function EncodeHex(const S: RawByteString): RawByteString;

implementation

function DecodeHex(const S: RawByteString): RawByteString;

  function Digit(C: AnsiChar): LongInt;
  begin
    case C of
      '0'..'9': Result := Ord(C) - Ord('0');
      'a'..'f': Result := Ord(C) - Ord('a') + 10;
      'A'..'F': Result := Ord(C) - Ord('A') + 10;
    else
      Result := 0;
    end;
  end;

var
  I: SizeInt;
begin
  SetLength(Result, System.Length(S) div 2);
  for I := 1 to System.Length(Result) do Result[I] := AnsiChar(Digit(S[2 * I - 1]) shl 4 or Digit(S[2 * I]));
end;

function EncodeHex(const S: RawByteString): RawByteString;
const
  kDigits: array[0..15] of AnsiChar = '0123456789abcdef';
var
  I: SizeInt;
begin
  SetLength(Result, 2 * System.Length(S));
  for I := 1 to System.Length(S) do
  begin
    Result[2 * I - 1] := kDigits[Ord(S[I]) shr 4];
    Result[2 * I] := kDigits[Ord(S[I]) and 15];
  end;
end;

{ --- TFileTest --- }

constructor TFileTest.Create(const Text: RawByteString);
begin
  inherited Create;
  FText := Text;
  FPos := 1;
end;

function TFileTest.NextLine(out Line: RawByteString): Boolean;
var
  Start: SizeInt;
begin
  Result := FPos <= System.Length(FText);
  Line := '';
  if not Result then Exit;
  Start := FPos;
  while (FPos <= System.Length(FText)) and (FText[FPos] <> #10) do Inc(FPos);
  Line := System.Copy(FText, Start, FPos - Start);
  Inc(FPos);
  Inc(FLine);
end;

{ "Name = value" or "Name: value" in two }
procedure Split(const Line: RawByteString; out Name, Value: RawByteString);
var
  I: SizeInt;
begin
  I := 1;
  while (I <= System.Length(Line)) and not (Line[I] in ['=', ':']) do Inc(I);
  Name := System.Copy(Line, 1, I - 1);
  while (Name <> '') and (Name[System.Length(Name)] = ' ') do SetLength(Name, System.Length(Name) - 1);
  Inc(I);
  while (I <= System.Length(Line)) and (Line[I] = ' ') do Inc(I);
  Value := System.Copy(Line, I, MaxInt);
end;

function TFileTest.ReadNext: Boolean;
var
  Line, Name, Value: RawByteString;
  InGroup: Boolean;
begin
  FAttributes := nil;
  InGroup := False;
  while NextLine(Line) do
  begin
    if Line = '' then
    begin
      { the end of a block; one that was only a group is not a test }
      InGroup := False;
      if FAttributes <> nil then Break;
    end
    else if Line[1] = '[' then
    begin
      if not InGroup then FInstructions := nil;
      InGroup := True;
      Split(System.Copy(Line, 2, System.Length(Line) - 2), Name, Value);
      SetLength(FInstructions, System.Length(FInstructions) + 2);
      FInstructions[High(FInstructions) - 1] := Name;
      FInstructions[High(FInstructions)] := Value;
    end
    else
    begin
      Split(Line, Name, Value);
      SetLength(FAttributes, System.Length(FAttributes) + 2);
      FAttributes[High(FAttributes) - 1] := Name;
      FAttributes[High(FAttributes)] := Value;
    end;
  end;
  Result := FAttributes <> nil;
end;

function TFileTest.HasAttribute(const Name: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := True;
  for I := 0 to System.Length(FAttributes) div 2 - 1 do
    if FAttributes[2 * I] = Name then Exit;
  for I := 0 to System.Length(FInstructions) div 2 - 1 do
    if FInstructions[2 * I] = Name then Exit;
  Result := False;
end;

function TFileTest.GetAttribute(const Name: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  for I := 0 to System.Length(FAttributes) div 2 - 1 do
    if FAttributes[2 * I] = Name then Exit(FAttributes[2 * I + 1]);
  for I := 0 to System.Length(FInstructions) div 2 - 1 do
    if FInstructions[2 * I] = Name then Exit(FInstructions[2 * I + 1]);
  Result := '';
end;

function TFileTest.GetBytes(const Name: RawByteString): RawByteString;
begin
  Result := GetAttribute(Name);
  if (Result <> '') and (Result[1] = '"') then
    Result := System.Copy(Result, 2, System.Length(Result) - 2)
  else
    Result := DecodeHex(Result);
end;

function TFileTest.Where: RawByteString;
var
  Number: string;
begin
  System.Str(FLine, Number);
  Result := 'the test before line ' + Number;
end;

end.
