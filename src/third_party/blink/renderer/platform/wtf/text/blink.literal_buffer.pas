{ blink.literal_buffer - text that is put together one character at a time.
  Takes the place of core/html/parser/literal_buffer.h and platform/wtf/text/
  string_builder.h of Blink, Chromium 150.0.7871.323. Written for this port.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.literal_buffer;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses blink.atomic_string;

type
  TLiteralBuffer = record
  private
    FData: array of WideChar;
    FSize: SizeInt;
    procedure Grow(Wanted: SizeInt);
    function GetItem(Index: SizeInt): WideChar; inline;
  public
    class operator Initialize(var B: TLiteralBuffer);
    class operator Copy(constref Source: TLiteralBuffer; var Dest: TLiteralBuffer);
    procedure AddChar(C: WideChar); inline;
    procedure AddChars(Chars: PWideChar; Count: SizeInt);
    procedure Append(const Text: UnicodeString); overload;
    procedure Append(const Other: TLiteralBuffer); overload;
    procedure AppendCodePoint(C: LongInt);
    { keeps the memory for the next text }
    procedure Clear; inline;
    function IsEmpty: Boolean; inline;
    function Chars: PWideChar; inline;
    function AsString: UnicodeString;
    function AsAtomicString: TAtomicString;
    function Equals(const Text: UnicodeString): Boolean; overload;
    function Equals(const Other: TLiteralBuffer): Boolean; overload;
    property Size: SizeInt read FSize;
    property Items[Index: SizeInt]: WideChar read GetItem; default;
  end;
  PLiteralBuffer = ^TLiteralBuffer;

implementation

{ A text that grows character by character, and that keeps its memory when it is emptied. }
class operator TLiteralBuffer.Initialize(var B: TLiteralBuffer);
begin
  B.FSize := 0;
end;

{ two of them must not share an array, as nobody looks before he writes }
class operator TLiteralBuffer.Copy(constref Source: TLiteralBuffer; var Dest: TLiteralBuffer);
begin
  if @Source = @Dest then Exit;
  Dest.FData := System.Copy(Source.FData, 0, Source.FSize);
  Dest.FSize := Source.FSize;
end;

{ Takes more than is needed, so that it seldom has to. }
procedure TLiteralBuffer.Grow(Wanted: SizeInt);
begin
  if Wanted > Length(FData) then SetLength(FData, Wanted + Wanted div 2 + 32);
end;

function TLiteralBuffer.GetItem(Index: SizeInt): WideChar;
begin
  Assert(SizeUInt(Index) < SizeUInt(FSize), 'TLiteralBuffer');
  Result := FData[Index];
end;

procedure TLiteralBuffer.AddChar(C: WideChar);
begin
  if FSize = Length(FData) then Grow(FSize + 1);
  FData[FSize] := C;
  Inc(FSize);
end;

procedure TLiteralBuffer.AddChars(Chars: PWideChar; Count: SizeInt);
begin
  if Count <= 0 then Exit;
  Grow(FSize + Count);
  Move(Chars^, FData[FSize], Count * 2);
  Inc(FSize, Count);
end;

procedure TLiteralBuffer.Append(const Text: UnicodeString);
begin
  AddChars(Pointer(Text), Length(Text));
end;

procedure TLiteralBuffer.Append(const Other: TLiteralBuffer);
begin
  AddChars(Other.Chars, Other.FSize);
end;

procedure TLiteralBuffer.AppendCodePoint(C: LongInt);
begin
  if C < $10000 then AddChar(WideChar(C))
  else
  begin
    AddChar(WideChar($D7C0 + C shr 10));
    AddChar(WideChar($DC00 or (C and $3FF)));
  end;
end;

{ The array stays for the next text. }
procedure TLiteralBuffer.Clear;
begin
  FSize := 0;
end;

function TLiteralBuffer.IsEmpty: Boolean;
begin
  Result := FSize = 0;
end;

function TLiteralBuffer.Chars: PWideChar;
begin
  Result := Pointer(FData);
end;

function TLiteralBuffer.AsString: UnicodeString;
begin
  SetString(Result, Chars, FSize);
end;

function TLiteralBuffer.AsAtomicString: TAtomicString;
begin
  Result := TAtomicString.Create(Chars, FSize);
end;

function TLiteralBuffer.Equals(const Text: UnicodeString): Boolean;
begin
  Result := (Length(Text) = FSize) and (CompareByte(PWideChar(Text)^, Chars^, FSize * 2) = 0);
end;

function TLiteralBuffer.Equals(const Other: TLiteralBuffer): Boolean;
begin
  Result := (Other.FSize = FSize) and (CompareByte(Other.Chars^, Chars^, FSize * 2) = 0);
end;

end.
