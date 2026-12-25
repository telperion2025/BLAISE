{ base.unguessable_token - the name of something that only those know who have
  been told. Ported from base/unguessable_token.h and .cc, Chromium
  150.0.7871.323. Copyright 2016 The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

    Token := TUnguessableToken.Create_;

  Whoever has it may do something. So it must come from Create_, and not from
  numbers that somebody can find out. One that is empty stands for none. }
unit base.unguessable_token;

{$mode delphi}{$H+}

interface

uses base.strings.string_view, base.containers.span, base.token;

type
  TUnguessableToken = record
  private
    FToken: TToken;
  public
    { a new one. The _ is there because Create is a constructor in Pascal }
    class function Create_: TUnguessableToken; static;
    { the empty one }
    class function Null: TUnguessableToken; static;
    { from what another process has sent. False when it is empty: it has to be
      sent in another way that there is none }
    class function Deserialize(High, Low: QWord; out Token: TUnguessableToken): Boolean; static;
    class function DeserializeFromString(const Text: TStringView; out Token: TUnguessableToken): Boolean; static;
    class function CreateForTesting(High, Low: QWord): TUnguessableToken; static;
    { not for the empty one }
    function GetHighForSerialization: QWord;
    function GetLowForSerialization: QWord;
    function IsEmpty: Boolean; inline;
    function ToString: RawByteString;
    function AsBytes: TByteSpan;
    function Hash: SizeUInt;
    { takes as long whether they are nearly the same or not at all }
    class operator Equal(const A, B: TUnguessableToken): Boolean;
    class operator NotEqual(const A, B: TUnguessableToken): Boolean;
    class operator LessThan(const A, B: TUnguessableToken): Boolean;
  end;

implementation

class function TUnguessableToken.Create_: TUnguessableToken;
begin
  Result.FToken := TToken.CreateRandom;
end;

class function TUnguessableToken.Null: TUnguessableToken;
begin
  Result.FToken := TToken.Create(0, 0);
end;

class function TUnguessableToken.Deserialize(High, Low: QWord; out Token: TUnguessableToken): Boolean;
begin
  Token.FToken := TToken.Create(High, Low);
  Result := not Token.IsEmpty;
end;

class function TUnguessableToken.DeserializeFromString(const Text: TStringView; out Token: TUnguessableToken): Boolean;
begin
  Result := TToken.FromString(Text, Token.FToken) and not Token.IsEmpty;
end;

class function TUnguessableToken.CreateForTesting(High, Low: QWord): TUnguessableToken;
begin
  CHECK(Deserialize(High, Low, Result));
end;

function TUnguessableToken.GetHighForSerialization: QWord;
begin
  Assert(not IsEmpty);
  Result := FToken.High;
end;

function TUnguessableToken.GetLowForSerialization: QWord;
begin
  Assert(not IsEmpty);
  Result := FToken.Low;
end;

function TUnguessableToken.IsEmpty: Boolean;
begin
  Result := FToken.IsZero;
end;

function TUnguessableToken.ToString: RawByteString;
begin
  Result := FToken.ToString;
end;

function TUnguessableToken.AsBytes: TByteSpan;
begin
  Result := FToken.AsBytes;
end;

function TUnguessableToken.Hash: SizeUInt;
begin
  Assert(not IsEmpty);
  Result := FToken.Hash;
end;

class operator TUnguessableToken.Equal(const A, B: TUnguessableToken): Boolean;
begin
  Result := ((A.FToken.High xor B.FToken.High) or (A.FToken.Low xor B.FToken.Low)) = 0;
end;

class operator TUnguessableToken.NotEqual(const A, B: TUnguessableToken): Boolean;
begin
  Result := not (A = B);
end;

class operator TUnguessableToken.LessThan(const A, B: TUnguessableToken): Boolean;
begin
  Result := A.FToken < B.FToken;
end;

end.
