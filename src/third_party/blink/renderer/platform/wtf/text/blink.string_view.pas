{ Part of a string that someone else keeps, as third_party/blink/renderer/
  platform/wtf/text/string_view.h has it.
  Written for BLAISE. Copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  A TStringView has only a pointer: whoever makes one must see to it that the
  string lives as long. It becomes a UnicodeString, a copy, where one is
  wanted. }
unit blink.string_view;

{$mode delphi}{$H+}{$implicitexceptions off}
{$modeswitch advancedrecords}

interface

type
  PStringView = ^TStringView;
  TStringView = record
    Data: PWideChar;
    Length: LongInt;
    constructor Create(AData: PWideChar; ALength: LongInt); overload;
    { S must stay }
    constructor Create(const S: UnicodeString); overload;
    { from the character at First, counted from 0 }
    function Substring(First: LongInt; Count: LongInt = MaxInt): TStringView;
    function IsEmpty: Boolean; inline;
    function ToString: UnicodeString; inline;
    { the character at I, counted from 0 }
    function CharAt(I: LongInt): WideChar; inline;
    class operator Implicit(const V: TStringView): UnicodeString; inline;
    class operator Equal(const A, B: TStringView): Boolean;
    class operator Equal(const A: TStringView; const B: UnicodeString): Boolean;
    class operator NotEqual(const A, B: TStringView): Boolean; inline;
    class operator NotEqual(const A: TStringView; const B: UnicodeString): Boolean; inline;
    property Chars[I: LongInt]: WideChar read CharAt; default;
  end;

function EqualIgnoringAsciiCase(const A: TStringView; const B: UnicodeString): Boolean; overload;
function StartsWith(const V: TStringView; const Prefix: UnicodeString): Boolean; overload;
{ V against a name that ends with a 0, both in small letters: less than 0 if it
  comes before it, 0 if it is the same but for capitals }
function CompareIgnoringAsciiCase(const V: TStringView; Name: PWideChar): LongInt;

implementation

uses blink.string_functions;

{ A view does not own its text. It is valid as long as that is. }
constructor TStringView.Create(AData: PWideChar; ALength: LongInt);
begin
  Data := AData;
  Length := ALength;
end;

constructor TStringView.Create(const S: UnicodeString);
begin
  Data := PWideChar(S);
  Length := System.Length(S);
end;

{ Never goes beyond the end. }
function TStringView.Substring(First: LongInt; Count: LongInt): TStringView;
begin
  if First > Length then First := Length;
  if Count > Length - First then Count := Length - First;
  Result.Data := Data + First;
  Result.Length := Count;
end;

function TStringView.IsEmpty: Boolean;
begin
  Result := Length = 0;
end;

function TStringView.ToString: UnicodeString;
begin
  SetString(Result, Data, Length);
end;

function TStringView.CharAt(I: LongInt): WideChar;
begin
  Result := Data[I];
end;

class operator TStringView.Implicit(const V: TStringView): UnicodeString;
begin
  SetString(Result, V.Data, V.Length);
end;

class operator TStringView.Equal(const A, B: TStringView): Boolean;
begin
  Result := (A.Length = B.Length) and
    ((A.Data = B.Data) or (CompareWord(A.Data^, B.Data^, A.Length) = 0));
end;

class operator TStringView.Equal(const A: TStringView; const B: UnicodeString): Boolean;
begin
  Result := (A.Length = System.Length(B)) and (CompareWord(A.Data^, PWideChar(B)^, A.Length) = 0);
end;

class operator TStringView.NotEqual(const A, B: TStringView): Boolean;
begin
  Result := not (A = B);
end;

class operator TStringView.NotEqual(const A: TStringView; const B: UnicodeString): Boolean;
begin
  Result := not (A = B);
end;

function EqualIgnoringAsciiCase(const A: TStringView; const B: UnicodeString): Boolean;
begin
  Result := (A.Length = Length(B)) and EqualIgnoringAsciiCase(A.Data, PWideChar(B), A.Length);
end;

function StartsWith(const V: TStringView; const Prefix: UnicodeString): Boolean;
begin
  Result := (V.Length >= Length(Prefix)) and (CompareWord(V.Data^, PWideChar(Prefix)^, Length(Prefix)) = 0);
end;

{ Below 0, 0 or above 0, as if both were in small letters. For searching in sorted tables. }
function CompareIgnoringAsciiCase(const V: TStringView; Name: PWideChar): LongInt;
var
  I: LongInt;
begin
  for I := 0 to V.Length - 1 do
  begin
    { the 0 at the end of Name is less than any character, but V may have one too }
    Result := Ord(ToAsciiLower(V.Data[I])) - Ord(ToAsciiLower(Name[I]));
    if Result <> 0 then Exit;
    if Name[I] = #0 then Exit(1);
  end;
  Result := -Ord(Name[V.Length]);
end;

end.
