{ base.token - 128 bits, mostly of chance, as the name of something. Ported
  from base/token.h and .cc, Chromium 150.0.7871.323. Copyright 2018 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE. }
unit base.token;

{$mode delphi}{$H+}

interface

uses base.strings.string_view, base.containers.span, base.pickle;

type
  { zero as long as nobody has given it a value }
  TToken = record
  private
    FHigh, FLow: QWord;
  public
    class operator Initialize(var A: TToken);
    constructor Create(AHigh, ALow: QWord);
    { never zero, and never the same twice }
    class function CreateRandom: TToken; static;
    property High: QWord read FHigh;
    property Low: QWord read FLow;
    function IsZero: Boolean; inline;
    { only for as long as it is there }
    function AsBytes: TByteSpan;
    { 32 hexadecimal digits, with capitals }
    function ToString: RawByteString;
    class function FromString(const Text: TStringView; out Token: TToken): Boolean; static;
    { for a table }
    function Hash: SizeUInt;
    class operator Equal(const A, B: TToken): Boolean;
    class operator NotEqual(const A, B: TToken): Boolean;
    class operator LessThan(const A, B: TToken): Boolean;
  end;
  PToken = ^TToken;

procedure WriteTokenToPickle(Pickle: TPickle; const Token: TToken);
function ReadTokenFromPickle(var Iter: TPickleIterator; out Token: TToken): Boolean;

implementation

uses base.hash.hash, base.rand_util;

class operator TToken.Initialize(var A: TToken);
begin
  A.FHigh := 0;
  A.FLow := 0;
end;

constructor TToken.Create(AHigh, ALow: QWord);
begin
  FHigh := AHigh;
  FLow := ALow;
end;

class function TToken.CreateRandom: TToken;
begin
  RandBytes(ByteSpan(@Result, SizeOf(Result)));
  { that this comes by chance is less likely than anything }
  CHECK(not Result.IsZero);
end;

function TToken.IsZero: Boolean;
begin
  Result := (FHigh or FLow) = 0;
end;

function TToken.AsBytes: TByteSpan;
begin
  Result := ByteSpan(@Self, SizeOf(Self));
end;

function TToken.ToString: RawByteString;
begin
  Result := HexStr(Int64(FHigh), 16) + HexStr(Int64(FLow), 16);
end;

class function TToken.FromString(const Text: TStringView; out Token: TToken): Boolean;

  { small letters are not taken, so that there is only one text for each }
  function Word_(Start: SizeInt; out Value: QWord): Boolean;
  var
    I: SizeInt;
    C: AnsiChar;
  begin
    Value := 0;
    for I := Start to Start + 15 do
    begin
      C := Text[I];
      case C of
        '0'..'9': Value := (Value shl 4) or QWord(Ord(C) - Ord('0'));
        'A'..'F': Value := (Value shl 4) or QWord(Ord(C) - Ord('A') + 10);
      else Exit(False);
      end;
    end;
    Result := True;
  end;

var H, L: QWord;
begin
  Result := (Text.Len = 32) and Word_(0, H) and Word_(16, L);
  if Result then Token := TToken.Create(H, L) else Token := TToken.Create(0, 0);
end;

function TToken.Hash: SizeUInt;
begin
  Result := HashInts64(FHigh, FLow);
end;

class operator TToken.Equal(const A, B: TToken): Boolean;
begin
  Result := (A.FHigh = B.FHigh) and (A.FLow = B.FLow);
end;

class operator TToken.NotEqual(const A, B: TToken): Boolean;
begin
  Result := (A.FHigh <> B.FHigh) or (A.FLow <> B.FLow);
end;

class operator TToken.LessThan(const A, B: TToken): Boolean;
begin
  Result := (A.FHigh < B.FHigh) or ((A.FHigh = B.FHigh) and (A.FLow < B.FLow));
end;

procedure WriteTokenToPickle(Pickle: TPickle; const Token: TToken);
begin
  Pickle.WriteUInt64(Token.High);
  Pickle.WriteUInt64(Token.Low);
end;

function ReadTokenFromPickle(var Iter: TPickleIterator; out Token: TToken): Boolean;
var H, L: QWord;
begin
  Result := Iter.ReadUInt64(H) and Iter.ReadUInt64(L);
  if Result then Token := TToken.Create(H, L);
end;

end.
