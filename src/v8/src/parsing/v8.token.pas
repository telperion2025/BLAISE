{ v8.token - what a script is made of. After Chromium 150's v8/src/parsing/token.h and keywords-gen.h.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here: words are looked up by halving the sorted list. The original has a perfect hash function. }
unit v8.token;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

{$I v8.token.inc}

{ kStrict: with "use strict", in modules and in classes }
type
  TLanguageMode = (kSloppy, kStrict);

{ the tokens are in such an order that nearly every question is about a range of them }
function IsPropertyName(Token: TToken): Boolean; inline;
function IsValidIdentifier(Token: TToken; Mode: TLanguageMode; IsGenerator, DisallowAwait: Boolean): Boolean; inline;
function IsCallable(Token: TToken): Boolean; inline;
function IsAutoSemicolon(Token: TToken): Boolean; inline;
function IsAnyIdentifier(Token: TToken): Boolean; inline;
function IsStrictReservedWord(Token: TToken): Boolean; inline;
function IsLiteral(Token: TToken): Boolean; inline;
function IsTemplate(Token: TToken): Boolean; inline;
function IsMember(Token: TToken): Boolean; inline;
function IsProperty(Token: TToken): Boolean; inline;
function IsPropertyOrCall(Token: TToken): Boolean; inline;
function IsArrowOrAssignmentOp(Token: TToken): Boolean; inline;
function IsAssignmentOp(Token: TToken): Boolean; inline;
function IsLogicalAssignmentOp(Token: TToken): Boolean; inline;
function IsBinaryOp(Op: TToken): Boolean; inline;
function IsCompareOp(Op: TToken): Boolean; inline;
function IsEqualityOp(Op: TToken): Boolean; inline;
{ += is made of + }
function BinaryOpForAssignment(Op: TToken): TToken; inline;
function IsUnaryOp(Op: TToken): Boolean; inline;
function IsCountOp(Op: TToken): Boolean; inline;
function IsUnaryOrCountOp(Op: TToken): Boolean; inline;
function IsShiftOp(Op: TToken): Boolean; inline;
{ in is no operator where AcceptIn is False }
function TokenPrecedence(Token: TToken; AcceptIn: Boolean): LongInt; inline;
{ kIdentifier if it is no keyword. All of its characters are of ASCII }
function KeywordOrIdentifierToken(Text: PWideChar; Length: LongInt): TToken;

implementation

type
  { one of the reserved words, sorted by its text }
  TKeyword = record
    Text: string[10];
    Token: TToken;
  end;

{$I v8.keywords.inc}

{ all words, reserved or not, may stand behind a dot }
function IsPropertyName(Token: TToken): Boolean;
begin
  Result := Token in [TToken.kDelete..TToken.kVoid, TToken.kInstanceOf..TToken.kFalseLiteral,
    TToken.kSuper..TToken.kImport, TToken.kEscapedKeyword];
end;

function IsValidIdentifier(Token: TToken; Mode: TLanguageMode; IsGenerator, DisallowAwait: Boolean): Boolean;
begin
  if (Token >= TToken.kIdentifier) and (Token <= TToken.kAsync) then
    Result := True
  { a name, except in async functions and modules }
  else if Token = TToken.kAwait then
    Result := not DisallowAwait
  { a name in old code, except in generators }
  else if Token = TToken.kYield then
    Result := not IsGenerator and (Mode = TLanguageMode.kSloppy)
  else
    Result := IsStrictReservedWord(Token) and (Mode = TLanguageMode.kSloppy);
end;

function IsCallable(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kSuper) and (Token <= TToken.kEscapedStrictReservedWord);
end;

{ a ; may be left out before these }
function IsAutoSemicolon(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kSemicolon) and (Token <= TToken.kEos);
end;

function IsAnyIdentifier(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kIdentifier) and (Token <= TToken.kEscapedStrictReservedWord);
end;

function IsStrictReservedWord(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kYield) and (Token <= TToken.kEscapedStrictReservedWord);
end;

function IsLiteral(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kNullLiteral) and (Token <= TToken.kString);
end;

function IsTemplate(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kTemplateSpan) and (Token <= TToken.kTemplateTail);
end;

function IsMember(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kTemplateSpan) and (Token <= TToken.kLeftBracket);
end;

function IsProperty(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kPeriod) and (Token <= TToken.kLeftBracket);
end;

function IsPropertyOrCall(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kTemplateSpan) and (Token <= TToken.kLeftParen);
end;

function IsArrowOrAssignmentOp(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kArrow) and (Token <= TToken.kAssignSub);
end;

function IsAssignmentOp(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kInit) and (Token <= TToken.kAssignSub);
end;

function IsLogicalAssignmentOp(Token: TToken): Boolean;
begin
  Result := (Token >= TToken.kAssignNullish) and (Token <= TToken.kAssignAnd);
end;

function IsBinaryOp(Op: TToken): Boolean;
begin
  Result := (Op >= TToken.kComma) and (Op <= TToken.kSub);
end;

function IsCompareOp(Op: TToken): Boolean;
begin
  Result := (Op >= TToken.kEq) and (Op <= TToken.kIn);
end;

function IsEqualityOp(Op: TToken): Boolean;
begin
  Result := (Op >= TToken.kEq) and (Op <= TToken.kEqStrict);
end;

function BinaryOpForAssignment(Op: TToken): TToken;
begin
  { both lists have the same order }
  Result := TToken(Ord(Op) - Ord(TToken.kAssignNullish) + Ord(TToken.kNullish));
end;

function IsUnaryOp(Op: TToken): Boolean;
begin
  Result := (Op >= TToken.kAdd) and (Op <= TToken.kVoid);
end;

function IsCountOp(Op: TToken): Boolean;
begin
  Result := (Op >= TToken.kInc) and (Op <= TToken.kDec);
end;

function IsUnaryOrCountOp(Op: TToken): Boolean;
begin
  Result := (Op >= TToken.kAdd) and (Op <= TToken.kDec);
end;

function IsShiftOp(Op: TToken): Boolean;
begin
  Result := (Op >= TToken.kShl) and (Op <= TToken.kShr);
end;

function TokenPrecedence(Token: TToken; AcceptIn: Boolean): LongInt;
begin
  if (Token = TToken.kIn) and not AcceptIn then
    Result := 0
  else
    Result := kTokenPrecedences[Token];
end;

function KeywordOrIdentifierToken(Text: PWideChar; Length: LongInt): TToken;
var
  Low, High, Middle, I, Difference: LongInt;
begin
  Low := 0;
  High := System.High(kKeywords);
  while Low <= High do
  begin
    Middle := (Low + High) div 2;
    I := 0;
    while (I < Length) and (I < Ord(kKeywords[Middle].Text[0])) and
      (Ord(Text[I]) = Ord(kKeywords[Middle].Text[I + 1])) do
      Inc(I);
    { the first difference decides, or else the length }
    if (I < Length) and (I < Ord(kKeywords[Middle].Text[0])) then
      Difference := Ord(Text[I]) - Ord(kKeywords[Middle].Text[I + 1])
    else
      Difference := Length - Ord(kKeywords[Middle].Text[0]);
    if Difference = 0 then
      Exit(kKeywords[Middle].Token);
    if Difference < 0 then
      High := Middle - 1
    else
      Low := Middle + 1;
  end;
  Result := TToken.kIdentifier;
end;

end.
