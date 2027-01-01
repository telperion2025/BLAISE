{ v8.scanner - takes a script apart into words, numbers, strings and signs. After Chromium 150's
  v8/src/parsing/scanner.h, scanner-inl.h, scanner.cc, literal-buffer.* and scanner-character-streams.*.
  Copyright 2011 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt.

  What is different here:
  - The script is there as a whole, with 16 bits for each character. The original reads it bit by bit from several
    kinds of sources.
  - Text that was collected has 16 bits for each character, too, and knows if 8 would do.
  - Comments that say which functions to compile at once are not looked at. }
unit v8.scanner;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.token, v8.message_template, v8.ast_value_factory, v8.regexp_flags;

const
  { what C0 is at the end }
  kEndOfInput = High(LongWord);
  { a number of so many bits is an error already }
  kBigIntMaxBits = 1 shl 30;

type
  { a part of the script, in characters from its beginning }
  TScriptLocation = record
    Start, Stop: LongInt;
    class function Create(AStart, AStop: LongInt): TScriptLocation; static; inline;
    { none }
    class function Invalid: TScriptLocation; static; inline;
    function Length: LongInt; inline;
    function IsValid: Boolean; inline;
  end;

  { text that grows. It keeps its memory for the next token }
  TLiteralBuffer = record
  private
    FChars: array of WideChar;
    FLength: LongInt;
    { all characters together with or, to know if one needs more than 8 bits }
    FBits: LongWord;
    procedure AddUnit(C: LongWord); inline;
  public
    procedure Start; inline;
    procedure AddChar(C: LongWord); inline;
    function Chars: PWideChar; inline;
    function IsOneByte: Boolean; inline;
    function Text: UnicodeString;
    property Length: LongInt read FLength;
  end;

  { how a number is written. Those with a fraction or exponent are decimal, and the order matters }
  TNumberKind = (kImplicitOctal, kBinary, kOctal, kHex, kDecimal, kDecimalWithLeadingZero);

  PTokenDesc = ^TTokenDesc;
  { one token: where it is, what it is, and its text }
  TTokenDesc = record
    Location, InvalidTemplateEscapeLocation: TScriptLocation;
    { the text with escape sequences replaced, and for templates also as it stands there }
    Literal, RawLiteral: TLiteralBuffer;
    Token: TToken;
    NumberKind: TNumberKind;
    InvalidTemplateEscapeMessage: TMessageTemplate;
    SmiValue: LongWord;
    { there is an end of a line between the one before and this }
    AfterLineTerminator: Boolean;
    { a word or string that was written with \ }
    function ContainsEscapes: Boolean;
  end;

  { always knows the current token and the next one, and up to two more if they are asked for }
  TScanner = class
  private
    FText: UnicodeString;
    { FCursor is behind the character that is in C0 }
    FStart, FCursor, FEnd: PWideChar;
    { it did not end by itself }
    FHasParserError: Boolean;
    FIsModule: Boolean;
    { the four take turns, so that none has to be copied }
    FStorage: array[0..3] of TTokenDesc;
    FCurrent, FNext, FNextNext, FNextNextNext: PTokenDesc;
    { the next character that was not used yet }
    C0: LongWord;
    { there was a <!-- or --> }
    FFoundHtmlComment: Boolean;
    { what special comments say, for the developer tools }
    FSourceUrl, FSourceMappingUrl, FDebugId: TLiteralBuffer;
    FOctalPos, FErrorLocation: TScriptLocation;
    FOctalMessage, FError: TMessageTemplate;

    function SourcePos: LongInt; inline;
    procedure Advance; overload; inline;
    procedure Advance(CapturesRaw: Boolean); overload; inline;
    procedure PushBack(C: LongWord); inline;
    function Peek: LongWord; inline;
    function CombinePair: Boolean;
    procedure AddLiteralChar(C: LongWord); inline;
    procedure AddLiteralCharAdvance; inline;
    function Select(Token: TToken): TToken; overload; inline;
    function Select(Next: WideChar; IfThere, IfNot: TToken): TToken; overload; inline;
    procedure ReportError(Start, Stop: LongInt; Message: TMessageTemplate);
    procedure SetOctal(Start, Stop: LongInt; Message: TMessageTemplate); inline;
    function ScanHexNumber(ExpectedLength: LongInt; IsUnicode, CapturesRaw: Boolean): LongWord;
    function ScanUnlimitedLengthHexNumber(Max: LongWord; Start: LongInt; CapturesRaw: Boolean): LongWord;
    function ScanOctalEscape(C: LongWord; Length: LongInt; CapturesRaw: Boolean): LongWord;
    procedure Scan; inline;
    function ScanSingleToken: TToken;
    function SkipWhiteSpace: TToken;
    function SkipSingleHtmlComment: TToken;
    function SkipSingleLineComment: TToken;
    function SkipMagicComment(HashOrAtSign: LongWord): TToken;
    procedure TryToParseMagicComment(HashOrAtSign: LongWord);
    function SkipMultiLineComment: TToken;
    function ScanHtmlComment: TToken;
    { of the base 2, 8, 10 or 16 }
    function ScanDigits(Radix: LongInt; ChecksFirst: Boolean): Boolean;
    function ScanDecimalDigits(AllowsSeparators: Boolean): Boolean;
    function ScanDecimalAsSmi(var Value: QWord; AllowsSeparators: Boolean): Boolean;
    function ScanSignedInteger: Boolean;
    procedure ScanImplicitOctalDigits(Start: LongInt; var Kind: TNumberKind);
    function ScanNumber(SeenPeriod: Boolean): TToken;
    function ScanIdentifierOrKeyword: TToken;
    function ScanIdentifierOrKeywordInner: TToken;
    function ScanIdentifierOrKeywordInnerSlow(IsEscaped, CanBeKeyword: Boolean): TToken;
    function ScanString: TToken;
    function ScanPrivateName: TToken;
    function ScanEscape(CapturesRaw: Boolean): Boolean;
    function ScanIdentifierUnicodeEscape: LongWord;
    function ScanUnicodeEscape(CapturesRaw: Boolean): LongWord;
    function ScanTemplateSpan: TToken;
  public
    constructor Create(const Text: UnicodeString; IsModule: Boolean = False);
    procedure Initialize;
    { only for the part from Start to Stop, as if a new line began there }
    procedure InitializeRange(Start, Stop: LongInt);
    { the next token becomes the current one }
    function Next: TToken;
    function PeekAhead: TToken;
    function PeekAheadAhead: TToken;
    { goes on at Position, which was the start of a token }
    procedure SeekNext(Position: LongInt);
    procedure SeekForward(Position: LongInt);
    { all that comes is illegal from then on }
    procedure SetParserError;
    procedure ResetParserErrorFlag; inline;
    { the next token is / or /=. False if there is no end }
    function ScanRegExpPattern: Boolean;
    function ScanRegExpFlags(out Flags: TRegExpFlags): Boolean;
    { the next token is the right brace that ends what is within }
    function ScanTemplateContinuation: TToken;

    function CurrentSymbol(Factory: TAstValueFactory): TAstRawString;
    function NextSymbol(Factory: TAstValueFactory): TAstRawString;
    function CurrentRawSymbol(Factory: TAstValueFactory): TAstRawString;
    function DoubleValue: Double;
    function BigIntLiteral: UnicodeString;
    { the word as it stands there, without escape sequences }
    function NextLiteralExactlyEquals(const Text: RawByteString): Boolean;
    function CurrentLiteralEquals(const Text: RawByteString): Boolean;
    procedure ClearOctalPosition;
    procedure ClearInvalidTemplateEscapeMessage;
    function HasLineTerminatorBeforeNext: Boolean; inline;
    function HasLineTerminatorAfterNext: Boolean;
    function HasLineTerminatorAfterNextNext: Boolean;

    property Text: UnicodeString read FText;
    property Current: PTokenDesc read FCurrent;
    { the one after it }
    property Following: PTokenDesc read FNext;
    property HasParserError: Boolean read FHasParserError;
    { kNone if there is none }
    property Error: TMessageTemplate read FError;
    property ErrorLocation: TScriptLocation read FErrorLocation;
    { of the last octal number or escape sequence }
    property OctalPosition: TScriptLocation read FOctalPos;
    property OctalMessage: TMessageTemplate read FOctalMessage;
    property FoundHtmlComment: Boolean read FFoundHtmlComment;
    property SourceUrl: TLiteralBuffer read FSourceUrl;
    property SourceMappingUrl: TLiteralBuffer read FSourceMappingUrl;
    property DebugId: TLiteralBuffer read FDebugId;
  end;

implementation

uses
  v8.char_predicates, v8.conversions, v8.globals;

const
  { a wrong escape sequence }
  kInvalidSequence = High(LongWord);
  kMaxCodePoint = $10FFFF;

{ --- TScriptLocation --- }

class function TScriptLocation.Create(AStart, AStop: LongInt): TScriptLocation;
begin
  Result.Start := AStart;
  Result.Stop := AStop;
end;

class function TScriptLocation.Invalid: TScriptLocation;
begin
  Result := Create(-1, -1);
end;

function TScriptLocation.Length: LongInt;
begin
  Result := Stop - Start;
end;

function TScriptLocation.IsValid: Boolean;
begin
  Result := (Start >= 0) and (Start <= Stop);
end;

{ --- TLiteralBuffer --- }

procedure TLiteralBuffer.Start;
begin
  FLength := 0;
  FBits := 0;
end;

procedure TLiteralBuffer.AddUnit(C: LongWord);
begin
  if FLength >= System.Length(FChars) then
    SetLength(FChars, FLength * 2 + 16);
  FChars[FLength] := WideChar(C);
  Inc(FLength);
end;

{ C may need two units }
procedure TLiteralBuffer.AddChar(C: LongWord);
begin
  FBits := FBits or C;
  if C <= $FFFF then
    AddUnit(C)
  else
  begin
    AddUnit($D7C0 + C shr 10);
    AddUnit($DC00 + C and $3FF);
  end;
end;

function TLiteralBuffer.Chars: PWideChar;
begin
  Result := Pointer(FChars);
end;

function TLiteralBuffer.IsOneByte: Boolean;
begin
  Result := FBits <= 255;
end;

function TLiteralBuffer.Text: UnicodeString;
begin
  SetString(Result, Chars, FLength);
end;

{ the token is then longer than its text }
function TTokenDesc.ContainsEscapes: Boolean;
var
  SourceLength: LongInt;
begin
  SourceLength := Location.Length;
  if Token = TToken.kString then
    { without the quotation marks }
    Dec(SourceLength, 2);
  Result := Literal.Length <> SourceLength;
end;

{ --- TScanner: the characters --- }

constructor TScanner.Create(const Text: UnicodeString; IsModule: Boolean);
begin
  inherited Create;
  FText := Text;
  FStart := PWideChar(FText);
  FCursor := FStart;
  FEnd := FStart + Length(FText);
  FIsModule := IsModule;
  FOctalPos := TScriptLocation.Invalid;
end;

procedure TScanner.Initialize;
var
  I: LongInt;
begin
  { kUninitialized: this place is free }
  for I := 0 to High(FStorage) do
    FStorage[I].Token := TToken.kUninitialized;
  FCurrent := @FStorage[0];
  FNext := @FStorage[1];
  FNextNext := @FStorage[2];
  FNextNextNext := @FStorage[3];
  FFoundHtmlComment := False;
  FError := TMessageTemplate.kNone;
  Advance;
  FNext.AfterLineTerminator := True;
  Scan;
end;

{ without a new text, as the positions are those of the whole script }
procedure TScanner.InitializeRange(Start, Stop: LongInt);
begin
  FCursor := FStart + Start;
  FEnd := FStart + Stop;
  Initialize;
end;

{ where C0 is }
function TScanner.SourcePos: LongInt;
begin
  Result := FCursor - FStart - 1;
end;

function TScanner.Peek: LongWord;
begin
  if FCursor < FEnd then
    Result := Ord(FCursor^)
  else
    Result := kEndOfInput;
end;

procedure TScanner.Advance;
begin
  C0 := Peek;
  Inc(FCursor);
end;

{ for templates, which also keep the text as it stands }
procedure TScanner.Advance(CapturesRaw: Boolean);
begin
  if CapturesRaw then
    FNext.RawLiteral.AddChar(C0);
  Advance;
end;

procedure TScanner.PushBack(C: LongWord);
begin
  Dec(FCursor);
  C0 := C;
end;

{ C0 becomes the whole character if there are two units of it }
function TScanner.CombinePair: Boolean;
begin
  Result := IsLeadSurrogate(C0) and IsTrailSurrogate(Peek);
  if Result then
  begin
    C0 := CombineSurrogatePair(C0, Peek);
    Inc(FCursor);
  end;
end;

procedure TScanner.AddLiteralChar(C: LongWord);
begin
  FNext.Literal.AddChar(C);
end;

procedure TScanner.AddLiteralCharAdvance;
begin
  AddLiteralChar(C0);
  Advance;
end;

{ a token of one character }
function TScanner.Select(Token: TToken): TToken;
begin
  Advance;
  Result := Token;
end;

{ one character more, or not }
function TScanner.Select(Next: WideChar; IfThere, IfNot: TToken): TToken;
begin
  Advance;
  if C0 = Ord(Next) then
  begin
    Advance;
    Result := IfThere;
  end
  else
    Result := IfNot;
end;

{ --- errors --- }

procedure TScanner.SetParserError;
var
  I: LongInt;
begin
  if FHasParserError then
    Exit;
  { as if the script ended here }
  C0 := kEndOfInput;
  FCursor := FEnd + 1;
  FHasParserError := True;
  for I := 0 to High(FStorage) do
    if FStorage[I].Token <> TToken.kUninitialized then
      FStorage[I].Token := TToken.kIllegal;
end;

procedure TScanner.ResetParserErrorFlag;
begin
  FHasParserError := False;
end;

{ only the first one is kept }
procedure TScanner.ReportError(Start, Stop: LongInt; Message: TMessageTemplate);
begin
  if FError <> TMessageTemplate.kNone then
    Exit;
  FError := Message;
  FErrorLocation := TScriptLocation.Create(Start, Stop);
end;

procedure TScanner.SetOctal(Start, Stop: LongInt; Message: TMessageTemplate);
begin
  FOctalPos := TScriptLocation.Create(Start, Stop);
  FOctalMessage := Message;
end;

procedure TScanner.ClearOctalPosition;
begin
  FOctalPos := TScriptLocation.Invalid;
  FOctalMessage := TMessageTemplate.kNone;
end;

procedure TScanner.ClearInvalidTemplateEscapeMessage;
begin
  FCurrent.InvalidTemplateEscapeMessage := TMessageTemplate.kNone;
end;

{ --- going on --- }

{ one more token into FNext }
procedure TScanner.Scan;
begin
  FNext.Token := ScanSingleToken;
  FNext.Location.Stop := SourcePos;
end;

function TScanner.Next: TToken;
var
  Previous: PTokenDesc;
begin
  Previous := FCurrent;
  { it becomes the current one, and the place of the old one can be used again }
  FCurrent := FNext;
  { nobody has looked further }
  if FNextNext.Token = TToken.kUninitialized then
  begin
    FNext := Previous;
    FNext.AfterLineTerminator := False;
    Scan;
  end
  else
  begin
    FNext := FNextNext;
    if FNextNextNext.Token = TToken.kUninitialized then
      FNextNext := Previous
    else
    begin
      FNextNext := FNextNextNext;
      FNextNextNext := Previous;
    end;
    Previous.Token := TToken.kUninitialized;
  end;
  Result := FCurrent.Token;
end;

{ the one after the next. FNext is changed for a moment, as all goes there }
function TScanner.PeekAhead: TToken;
var
  Saved: PTokenDesc;
begin
  if FNextNext.Token = TToken.kUninitialized then
  begin
    Saved := FNext;
    FNext := FNextNext;
    FNext.AfterLineTerminator := False;
    Scan;
    FNext := Saved;
  end;
  Result := FNextNext.Token;
end;

function TScanner.PeekAheadAhead: TToken;
var
  Saved: PTokenDesc;
begin
  if FNextNextNext.Token = TToken.kUninitialized then
  begin
    Saved := FNext;
    FNext := FNextNextNext;
    FNext.AfterLineTerminator := False;
    Scan;
    FNext := Saved;
  end;
  Result := FNextNextNext.Token;
end;

{ over a part that need not be read, such as a function that is only compiled later }
procedure TScanner.SeekForward(Position: LongInt);
begin
  { the original does so if the token was looked at already }
  if Position = FNext.Location.Start then
    Exit;
  if Position <> SourcePos then
  begin
    FCursor := FStart + Position;
    Advance;
    FNext.AfterLineTerminator := False;
  end;
  Scan;
end;

{ all that was looked at ahead is forgotten }
procedure TScanner.SeekNext(Position: LongInt);
var
  I: LongInt;
begin
  for I := 0 to High(FStorage) do
  begin
    FStorage[I].Token := TToken.kUninitialized;
    FStorage[I].InvalidTemplateEscapeMessage := TMessageTemplate.kNone;
  end;
  FCursor := FStart + Position;
  Advance;
  FNext.AfterLineTerminator := False;
  Scan;
end;

function TScanner.HasLineTerminatorBeforeNext: Boolean;
begin
  Result := FNext.AfterLineTerminator;
end;

function TScanner.HasLineTerminatorAfterNext: Boolean;
begin
  PeekAhead;
  Result := FNextNext.AfterLineTerminator;
end;

function TScanner.HasLineTerminatorAfterNextNext: Boolean;
begin
  PeekAheadAhead;
  Result := FNextNextNext.AfterLineTerminator;
end;

{ --- white space and comments --- }

function TScanner.SkipWhiteSpace: TToken;
begin
  { what is neither space nor letter }
  if not IsWhiteSpaceOrLineTerminator(C0) then
    Exit(TToken.kIllegal);
  repeat
    if IsLineTerminator(C0) then
      FNext.AfterLineTerminator := True;
    Advance;
  until not IsWhiteSpaceOrLineTerminator(C0);
  Result := TToken.kWhitespace;
end;

{ from <!-- to the end of the line, as in old pages }
function TScanner.SkipSingleHtmlComment: TToken;
begin
  if FIsModule then
  begin
    ReportError(SourcePos, SourcePos + 1, TMessageTemplate.kHtmlCommentInModule);
    Exit(TToken.kIllegal);
  end;
  Result := SkipSingleLineComment;
end;

function TScanner.SkipSingleLineComment: TToken;
begin
  { the end of the line is not part of it, as it may matter }
  repeat
    Advance;
  until IsLineTerminator(C0) or (C0 = kEndOfInput);
  Result := TToken.kWhitespace;
end;

{ //# or //@ and a space }
function TScanner.SkipMagicComment(HashOrAtSign: LongWord): TToken;
begin
  TryToParseMagicComment(HashOrAtSign);
  if IsLineTerminator(C0) or (C0 = kEndOfInput) then
    Exit(TToken.kWhitespace);
  Result := SkipSingleLineComment;
end;

{ //# name=value. The value may have no spaces in it }
procedure TScanner.TryToParseMagicComment(HashOrAtSign: LongWord);
var
  Name: UnicodeString;
  Value: ^TLiteralBuffer;
begin
  if not IsWhiteSpace(C0) then
    Exit;
  Advance;
  Name := '';
  while (C0 <> kEndOfInput) and not IsWhiteSpaceOrLineTerminator(C0) and (C0 <> Ord('=')) do
  begin
    Name := Name + WideChar(C0);
    Advance;
  end;
  if Name = 'sourceURL' then
    Value := @FSourceUrl
  else if Name = 'sourceMappingURL' then
    Value := @FSourceMappingUrl
  { this one was never known with @ }
  else if (Name = 'debugId') and (HashOrAtSign = Ord('#')) then
    Value := @FDebugId
  else
    Exit;
  if C0 <> Ord('=') then
    Exit;
  Value.Start;
  Advance;
  while IsWhiteSpace(C0) do
    Advance;
  while (C0 <> kEndOfInput) and not IsWhiteSpaceOrLineTerminator(C0) do
  begin
    Value.AddChar(C0);
    Advance;
  end;
  { with something behind the value it is none }
  while (C0 <> kEndOfInput) and not IsLineTerminator(C0) do
  begin
    if not IsWhiteSpace(C0) then
    begin
      Value.Start;
      Break;
    end;
    Advance;
  end;
end;

function TScanner.SkipMultiLineComment: TToken;
begin
  { C0 is the * at its beginning, which cannot be the one at its end }
  Advance;
  while C0 <> kEndOfInput do
  begin
    if IsLineTerminator(C0) then
      { a comment of several lines counts as the end of one }
      FNext.AfterLineTerminator := True
    else if (C0 = Ord('*')) and (Peek = Ord('/')) then
    begin
      Advance;
      Advance;
      Exit(TToken.kWhitespace);
    end;
    Advance;
  end;
  Result := TToken.kIllegal;
end;

{ a < as such, if it does not go on as a comment }
function TScanner.ScanHtmlComment: TToken;
begin
  { C0 is the ! of <!-- }
  Advance;
  if (C0 <> Ord('-')) or (Peek <> Ord('-')) then
  begin
    PushBack(Ord('!'));
    Exit(TToken.kLessThan);
  end;
  Advance;
  FFoundHtmlComment := True;
  Result := SkipSingleHtmlComment;
end;

{ --- escape sequences --- }

{ \x41 and \u0041 }
function TScanner.ScanHexNumber(ExpectedLength: LongInt; IsUnicode, CapturesRaw: Boolean): LongWord;
var
  Start, I, Digit: LongInt;
begin
  Start := SourcePos - 2;
  Result := 0;
  for I := 1 to ExpectedLength do
  begin
    Digit := HexValue(C0);
    if Digit < 0 then
    begin
      if IsUnicode then
        ReportError(Start, Start + ExpectedLength + 2, TMessageTemplate.kInvalidUnicodeEscapeSequence)
      else
        ReportError(Start, Start + ExpectedLength + 2, TMessageTemplate.kInvalidHexEscapeSequence);
      Exit(kInvalidSequence);
    end;
    Result := Result * 16 + LongWord(Digit);
    Advance(CapturesRaw);
  end;
end;

{ the digits in \u and braces, as many as there are }
function TScanner.ScanUnlimitedLengthHexNumber(Max: LongWord; Start: LongInt; CapturesRaw: Boolean): LongWord;
var
  Digit: LongInt;
begin
  Digit := HexValue(C0);
  if Digit < 0 then
    Exit(kInvalidSequence);
  Result := 0;
  while Digit >= 0 do
  begin
    Result := Result * 16 + LongWord(Digit);
    { there is no such character }
    if Result > Max then
    begin
      ReportError(Start, SourcePos + 1, TMessageTemplate.kUndefinedUnicodeCodePoint);
      Exit(kInvalidSequence);
    end;
    Advance(CapturesRaw);
    Digit := HexValue(C0);
  end;
end;

{ in a template all that is there is kept, too, as it stands }
function TScanner.ScanEscape(CapturesRaw: Boolean): Boolean;
var
  C: LongWord;
begin
  C := C0;
  Advance(CapturesRaw);
  { a line that goes on in the next one }
  if not CapturesRaw and IsLineTerminator(C) then
  begin
    if (C = 13) and (C0 = 10) then
      Advance;
    Exit(True);
  end;
  case C of
    Ord('b'): C := 8;
    Ord('f'): C := 12;
    Ord('n'): C := 10;
    Ord('r'): C := 13;
    Ord('t'): C := 9;
    Ord('v'): C := 11;
    Ord('u'):
      begin
        C := ScanUnicodeEscape(CapturesRaw);
        if C = kInvalidSequence then
          Exit(False);
      end;
    Ord('x'):
      begin
        C := ScanHexNumber(2, False, CapturesRaw);
        if C = kInvalidSequence then
          Exit(False);
      end;
    { up to three digits, but not above 255 }
    Ord('0')..Ord('7'): C := ScanOctalEscape(C, 2, CapturesRaw);
    Ord('8'), Ord('9'):
      if CapturesRaw then
        SetOctal(SourcePos - 2, SourcePos - 1, TMessageTemplate.kTemplate8Or9Escape)
      else
        SetOctal(SourcePos - 2, SourcePos - 1, TMessageTemplate.kStrict8Or9Escape);
  end;
  AddLiteralChar(C);
  Result := True;
end;

function TScanner.ScanOctalEscape(C: LongWord; Length: LongInt; CapturesRaw: Boolean): LongWord;
var
  I: LongInt;
  Longer: LongWord;
begin
  Result := C - Ord('0');
  I := 0;
  while (I < Length) and IsOctalDigit(C0) do
  begin
    Longer := Result * 8 + C0 - Ord('0');
    if Longer >= 256 then
      Break;
    Result := Longer;
    Advance(CapturesRaw);
    Inc(I);
  end;
  { \0 alone may stand everywhere }
  if (C <> Ord('0')) or (I > 0) or IsNonOctalDecimalDigit(C0) then
    if CapturesRaw then
      SetOctal(SourcePos - I - 1, SourcePos - 1, TMessageTemplate.kTemplateOctalLiteral)
    else
      SetOctal(SourcePos - I - 1, SourcePos - 1, TMessageTemplate.kStrictOctalEscape);
end;

{ the four digits, or braces with any number of digits }
function TScanner.ScanUnicodeEscape(CapturesRaw: Boolean): LongWord;
var
  Start: LongInt;
begin
  if C0 <> Ord('{') then
    Exit(ScanHexNumber(4, True, CapturesRaw));
  Start := SourcePos - 2;
  Advance(CapturesRaw);
  Result := ScanUnlimitedLengthHexNumber(kMaxCodePoint, Start, CapturesRaw);
  if (Result = kInvalidSequence) or (C0 <> Ord('}')) then
  begin
    ReportError(SourcePos, SourcePos + 1, TMessageTemplate.kInvalidUnicodeEscapeSequence);
    Exit(kInvalidSequence);
  end;
  Advance(CapturesRaw);
end;

{ \u in the name of a variable }
function TScanner.ScanIdentifierUnicodeEscape: LongWord;
begin
  Advance;
  if C0 <> Ord('u') then
    Exit(kInvalidSequence);
  Advance;
  Result := ScanUnicodeEscape(False);
end;

{ --- strings and templates --- }

{ up to the same quotation mark }
function TScanner.ScanString: TToken;
var
  Quote: LongWord;
begin
  Quote := C0;
  FNext.Literal.Start;
  Advance;
  while True do
  begin
    while C0 = Ord('\') do
    begin
      Advance;
      if (C0 = kEndOfInput) or not ScanEscape(False) then
        Exit(TToken.kIllegal);
    end;
    if C0 = Quote then
    begin
      Advance;
      Exit(TToken.kString);
    end;
    if (C0 = kEndOfInput) or IsStringLiteralLineTerminator(C0) then
      Exit(TToken.kIllegal);
    AddLiteralCharAdvance;
  end;
end;

{ up to the next value, or to the end of the template }
function TScanner.ScanTemplateSpan: TToken;
var
  OldError, OldOctal: TMessageTemplate;
  OldErrorLocation, OldOctalPos: TScriptLocation;
  C: LongWord;

  { a wrong escape sequence is only wrong if no function gets the template }
  procedure Move(var Message: TMessageTemplate; var Location: TScriptLocation);
  begin
    if Message = TMessageTemplate.kNone then
      Exit;
    if FNext.InvalidTemplateEscapeMessage = TMessageTemplate.kNone then
    begin
      FNext.InvalidTemplateEscapeMessage := Message;
      FNext.InvalidTemplateEscapeLocation := Location;
    end;
    Message := TMessageTemplate.kNone;
    Location := TScriptLocation.Invalid;
  end;

begin
  { errors from before must stay as they are }
  OldError := FError;
  OldErrorLocation := FErrorLocation;
  OldOctal := FOctalMessage;
  OldOctalPos := FOctalPos;
  FError := TMessageTemplate.kNone;
  FErrorLocation := TScriptLocation.Invalid;
  ClearOctalPosition;

  Result := TToken.kTemplateSpan;
  FNext.Literal.Start;
  FNext.RawLiteral.Start;
  while True do
  begin
    C := C0;
    if C = Ord('`') then
    begin
      Advance;
      Result := TToken.kTemplateTail;
      Break;
    end
    else if (C = Ord('$')) and (Peek = Ord('{')) then
    begin
      Advance;
      Advance;
      Break;
    end
    else if C = kEndOfInput then
      { the parser will find that there is no end }
      Break
    else if C = Ord('\') then
    begin
      Advance;
      FNext.RawLiteral.AddChar(Ord('\'));
      if IsLineTerminator(C0) then
      begin
        { it goes on in the next line. Each end of a line is the same }
        C := C0;
        Advance;
        if C = 13 then
        begin
          if C0 = 10 then
            Advance;
          C := 10;
        end;
        FNext.RawLiteral.AddChar(C);
      end
      else
      begin
        ScanEscape(True);
        Move(FError, FErrorLocation);
        Move(FOctalMessage, FOctalPos);
      end;
    end
    else
    begin
      Advance;
      { 13, 10 and both together are the same }
      if C = 13 then
      begin
        if C0 = 10 then
          Advance;
        C := 10;
      end;
      FNext.RawLiteral.AddChar(C);
      AddLiteralChar(C);
    end;
  end;
  FNext.Location.Stop := SourcePos;
  FNext.Token := Result;
  FError := OldError;
  FErrorLocation := OldErrorLocation;
  FOctalMessage := OldOctal;
  FOctalPos := OldOctalPos;
end;

function TScanner.ScanTemplateContinuation: TToken;
begin
  Result := ScanTemplateSpan;
end;

{ --- numbers --- }

{ _ may stand between two digits, but not at the end }
function TScanner.ScanDigits(Radix: LongInt; ChecksFirst: Boolean): Boolean;
var
  EndsWithSeparator: Boolean;

  function IsDigit: Boolean;
  var
    Value: LongInt;
  begin
    Value := HexValue(C0);
    Result := (Value >= 0) and (Value < Radix);
  end;

begin
  if ChecksFirst and not IsDigit then
    Exit(False);
  EndsWithSeparator := False;
  while (C0 = Ord('_')) or IsDigit do
  begin
    if C0 = Ord('_') then
    begin
      Advance;
      { two of them are an error }
      if C0 = Ord('_') then
      begin
        ReportError(SourcePos, SourcePos + 1, TMessageTemplate.kContinuousNumericSeparator);
        Exit(False);
      end;
      EndsWithSeparator := True;
      Continue;
    end;
    EndsWithSeparator := False;
    AddLiteralCharAdvance;
  end;
  if EndsWithSeparator then
    ReportError(SourcePos, SourcePos + 1, TMessageTemplate.kTrailingNumericSeparator);
  Result := not EndsWithSeparator;
end;

{ in numbers such as 08 there can be no _ }
function TScanner.ScanDecimalDigits(AllowsSeparators: Boolean): Boolean;
begin
  if AllowsSeparators then
    Exit(ScanDigits(10, False));
  while IsDecimalDigit(C0) do
    AddLiteralCharAdvance;
  Result := C0 <> Ord('_');
  if not Result then
    ReportError(SourcePos, SourcePos + 1, TMessageTemplate.kInvalidOrUnexpectedToken);
end;

{ Value is right only if there are not many digits }
function TScanner.ScanDecimalAsSmi(var Value: QWord; AllowsSeparators: Boolean): Boolean;
var
  I: LongInt;
begin
  if AllowsSeparators then
  begin
    Result := ScanDigits(10, False);
    if not Result then
      Exit;
  end
  else
    while IsDecimalDigit(C0) do
      AddLiteralCharAdvance;
  { more digits than this do not fit in any case }
  if FNext.Literal.Length <= 10 then
    for I := 0 to FNext.Literal.Length - 1 do
      Value := Value * 10 + Ord(FNext.Literal.Chars[I]) - Ord('0');
  Result := True;
end;

{ behind the e }
function TScanner.ScanSignedInteger: Boolean;
begin
  if (C0 = Ord('+')) or (C0 = Ord('-')) then
    AddLiteralCharAdvance;
  Result := IsDecimalDigit(C0) and ScanDecimalDigits(True);
end;

{ 010 is octal in old code }
procedure TScanner.ScanImplicitOctalDigits(Start: LongInt; var Kind: TNumberKind);
begin
  { an 8 or a 9 makes a decimal number of it }
  while IsOctalDigit(C0) do
    AddLiteralCharAdvance;
  if IsNonOctalDecimalDigit(C0) then
    Kind := TNumberKind.kDecimalWithLeadingZero
  else
    SetOctal(Start, SourcePos, TMessageTemplate.kStrictOctalLiteral);
end;

function TScanner.ScanNumber(SeenPeriod: Boolean): TToken;
var
  Kind: TNumberKind;
  AtStart, AllowsSeparators: Boolean;
  Start, Length: LongInt;
  Value: QWord;

  { 0x, 0o and 0b }
  function Digits(AKind: TNumberKind; Radix: LongInt): Boolean;
  begin
    AddLiteralCharAdvance;
    Kind := AKind;
    Result := ScanDigits(Radix, True);
  end;

begin
  Kind := TNumberKind.kDecimal;
  FNext.Literal.Start;
  AtStart := not SeenPeriod;
  Start := SourcePos;
  if SeenPeriod then
  begin
    AddLiteralChar(Ord('.'));
    if not ScanDecimalDigits(True) then
      Exit(TToken.kIllegal);
  end
  else
  begin
    if C0 = Ord('0') then
    begin
      AddLiteralCharAdvance;
      case AsciiAlphaToLower(C0) of
        Ord('x'):
          if not Digits(TNumberKind.kHex, 16) then
            Exit(TToken.kIllegal);
        Ord('o'):
          if not Digits(TNumberKind.kOctal, 8) then
            Exit(TToken.kIllegal);
        Ord('b'):
          if not Digits(TNumberKind.kBinary, 2) then
            Exit(TToken.kIllegal);
      else
        if IsOctalDigit(C0) then
        begin
          Kind := TNumberKind.kImplicitOctal;
          ScanImplicitOctalDigits(Start, Kind);
          if Kind = TNumberKind.kDecimalWithLeadingZero then
            AtStart := False;
        end
        else if IsNonOctalDecimalDigit(C0) then
          Kind := TNumberKind.kDecimalWithLeadingZero
        else if C0 = Ord('_') then
        begin
          ReportError(SourcePos, SourcePos + 1, TMessageTemplate.kZeroDigitNumericSeparator);
          Exit(TToken.kIllegal);
        end;
      end;
    end;
    { decimal, with or without a 0 in front }
    if Kind >= TNumberKind.kDecimal then
    begin
      AllowsSeparators := Kind <> TNumberKind.kDecimalWithLeadingZero;
      { most numbers are small and whole }
      if AtStart then
      begin
        Value := 0;
        if not ScanDecimalAsSmi(Value, AllowsSeparators) then
          Exit(TToken.kIllegal);
        if (FNext.Literal.Length <= 10) and (Value <= kSmiMaxValue) and (C0 <> Ord('.')) and
          not IsIdentifierStart(C0) then
        begin
          FNext.SmiValue := Value;
          if Kind = TNumberKind.kDecimalWithLeadingZero then
            SetOctal(Start, SourcePos, TMessageTemplate.kStrictDecimalWithLeadingZero);
          Exit(TToken.kSmi);
        end;
      end;
      if not ScanDecimalDigits(AllowsSeparators) then
        Exit(TToken.kIllegal);
      { the fraction }
      if C0 = Ord('.') then
      begin
        SeenPeriod := True;
        AddLiteralCharAdvance;
        if (C0 = Ord('_')) or not ScanDecimalDigits(True) then
          Exit(TToken.kIllegal);
      end;
    end;
  end;

  Result := TToken.kNumber;
  { n is for whole numbers of any size }
  if (C0 = Ord('n')) and not SeenPeriod and (Kind in [TNumberKind.kBinary..TNumberKind.kDecimal]) then
  begin
    Length := SourcePos - Start;
    { 0x and the like are no digits }
    if Kind <> TNumberKind.kDecimal then
      Dec(Length, 2);
    if Length > kBigIntMaxBits div 4 then
    begin
      ReportError(Start, SourcePos, TMessageTemplate.kBigIntTooBig);
      Exit(TToken.kIllegal);
    end;
    Result := TToken.kBigInt;
    Advance;
  end
  { the exponent }
  else if AsciiAlphaToLower(C0) = Ord('e') then
  begin
    if Kind < TNumberKind.kDecimal then
      Exit(TToken.kIllegal);
    AddLiteralCharAdvance;
    if not ScanSignedInteger then
      Exit(TToken.kIllegal);
  end;
  { 3in would be a number and a word otherwise }
  if IsDecimalDigit(C0) or IsIdentifierStart(C0) then
    Exit(TToken.kIllegal);
  if Kind = TNumberKind.kDecimalWithLeadingZero then
    SetOctal(Start, SourcePos, TMessageTemplate.kStrictDecimalWithLeadingZero);
  FNext.NumberKind := Kind;
end;

{ the value of the current token }
function TScanner.DoubleValue: Double;
var
  Chars: PWideChar;
  Length: LongInt;
begin
  Chars := FCurrent.Literal.Chars;
  Length := FCurrent.Literal.Length;
  case FCurrent.NumberKind of
    TNumberKind.kImplicitOctal: Result := PowerOfTwoStringToDouble(Chars, Length, 3);
    TNumberKind.kBinary: Result := PowerOfTwoStringToDouble(Chars + 2, Length - 2, 1);
    TNumberKind.kOctal: Result := PowerOfTwoStringToDouble(Chars + 2, Length - 2, 3);
    TNumberKind.kHex: Result := PowerOfTwoStringToDouble(Chars + 2, Length - 2, 4);
  else
    Result := DecimalStringToDouble(Chars, Length);
  end;
end;

function TScanner.BigIntLiteral: UnicodeString;
begin
  Result := FCurrent.Literal.Text;
end;

{ --- words --- }

function TScanner.ScanIdentifierOrKeyword: TToken;
begin
  FNext.Literal.Start;
  Result := ScanIdentifierOrKeywordInner;
end;

{ most words go this way }
function TScanner.ScanIdentifierOrKeywordInner: TToken;
var
  C: LongWord;
begin
  if C0 = Ord('\') then
  begin
    C := ScanIdentifierUnicodeEscape;
    { only a letter may be written so, and no \ }
    if (C = Ord('\')) or not IsIdentifierStart(C) then
      Exit(TToken.kIllegal);
    AddLiteralChar(C);
    Exit(ScanIdentifierOrKeywordInnerSlow(True, C <= 127));
  end;
  { nearly all are of ASCII }
  while (C0 <= 127) and (C0 <> Ord('\')) and IsIdentifierPart(C0) do
    AddLiteralCharAdvance;
  if (C0 > 127) and (C0 <> kEndOfInput) or (C0 = Ord('\')) then
    Exit(ScanIdentifierOrKeywordInnerSlow(False, True));
  Result := KeywordOrIdentifierToken(FNext.Literal.Chars, FNext.Literal.Length);
end;

{ a word with letters of other languages or \u }
function TScanner.ScanIdentifierOrKeywordInnerSlow(IsEscaped, CanBeKeyword: Boolean): TToken;
var
  C: LongWord;
begin
  while True do
    if C0 = Ord('\') then
    begin
      IsEscaped := True;
      C := ScanIdentifierUnicodeEscape;
      if (C = Ord('\')) or not IsIdentifierPart(C) then
        Exit(TToken.kIllegal);
      CanBeKeyword := CanBeKeyword and (C <= 127);
      AddLiteralChar(C);
    end
    else if IsIdentifierPart(C0) or CombinePair and IsIdentifierPart(C0) then
    begin
      CanBeKeyword := CanBeKeyword and (C0 <= 127);
      AddLiteralCharAdvance;
    end
    else
      Break;
  { no keyword has such letters, and none is empty }
  if not CanBeKeyword or (FNext.Literal.Length = 0) then
    Exit(TToken.kIdentifier);
  Result := KeywordOrIdentifierToken(FNext.Literal.Chars, FNext.Literal.Length);
  { these are allowed with \u as well }
  if not IsEscaped or (Result >= TToken.kIdentifier) and (Result <= TToken.kYield) then
    Exit;
  { names in old code, but not in strict code }
  if Result in [TToken.kFutureStrictReservedWord, TToken.kLet, TToken.kStatic] then
    Result := TToken.kEscapedStrictReservedWord
  else
    Result := TToken.kEscapedKeyword;
end;

{ #a }
function TScanner.ScanPrivateName: TToken;
var
  Start: LongInt;
begin
  FNext.Literal.Start;
  Start := SourcePos;
  Advance;
  if IsIdentifierStart(C0) or CombinePair and IsIdentifierStart(C0) then
  begin
    AddLiteralChar(Ord('#'));
    { with the # it is no keyword }
    if ScanIdentifierOrKeywordInner = TToken.kIllegal then
      Exit(TToken.kIllegal);
    Exit(TToken.kPrivateName);
  end;
  ReportError(Start, Start + 1, TMessageTemplate.kInvalidOrUnexpectedToken);
  Result := TToken.kIllegal;
end;

{ --- regular expressions --- }

{ the parser knows that a / begins one here, the scanner does not }
function TScanner.ScanRegExpPattern: Boolean;
var
  IsInClass: Boolean;
begin
  { [ ] may have a / between them that does not end it. All else is looked at later }
  IsInClass := False;
  FNext.Literal.Start;
  if FNext.Token = TToken.kAssignDiv then
    AddLiteralChar(Ord('='));
  while (C0 <> Ord('/')) or IsInClass do
  begin
    if (C0 = kEndOfInput) or IsLineTerminator(C0) then
      Exit(False);
    if C0 = Ord('\') then
    begin
      AddLiteralCharAdvance;
      if (C0 = kEndOfInput) or IsLineTerminator(C0) then
        Exit(False);
    end
    else if C0 = Ord('[') then
      IsInClass := True
    else if C0 = Ord(']') then
      IsInClass := False;
    AddLiteralCharAdvance;
  end;
  Advance;
  { the token is another one now }
  FNext.Token := TToken.kRegExpLiteral;
  Result := True;
end;

function TScanner.ScanRegExpFlags(out Flags: TRegExpFlags): Boolean;
var
  Flag: TRegExpFlag;
begin
  Flags := [];
  FNext.Literal.Start;
  { a letter that is unknown or there twice is an error }
  while IsIdentifierPart(C0) do
  begin
    if not RegExpFlagFromChar(C0, Flag) or (Flag in Flags) then
      Exit(False);
    AddLiteralCharAdvance;
    Include(Flags, Flag);
  end;
  FNext.Location.Stop := SourcePos;
  Result := True;
end;

{ --- all together --- }

{ the next token that is no comment and no space }
function TScanner.ScanSingleToken: TToken;
begin
  while True do
  begin
    FNext.Location.Start := SourcePos;
    case C0 of
      Ord('('): Exit(Select(TToken.kLeftParen));
      Ord(')'): Exit(Select(TToken.kRightParen));
      Ord('{'): Exit(Select(TToken.kLeftBrace));
      Ord('}'): Exit(Select(TToken.kRightBrace));
      Ord('['): Exit(Select(TToken.kLeftBracket));
      Ord(']'): Exit(Select(TToken.kRightBracket));
      Ord(':'): Exit(Select(TToken.kColon));
      Ord(';'): Exit(Select(TToken.kSemicolon));
      Ord(','): Exit(Select(TToken.kComma));
      Ord('~'): Exit(Select(TToken.kBitNot));
      Ord('?'):
        begin
          Advance;
          { a?.5:b is something else }
          if (C0 = Ord('.')) and not IsDecimalDigit(Peek) then
            Exit(Select(TToken.kQuestionPeriod));
          if C0 = Ord('?') then
            Exit(Select('=', TToken.kAssignNullish, TToken.kNullish));
          Exit(TToken.kConditional);
        end;
      Ord('"'), Ord(''''): Exit(ScanString);
      Ord('<'):
        begin
          Advance;
          if C0 = Ord('=') then
            Exit(Select(TToken.kLessThanEq));
          if C0 = Ord('<') then
            Exit(Select('=', TToken.kAssignShl, TToken.kShl));
          if C0 <> Ord('!') then
            Exit(TToken.kLessThan);
          Result := ScanHtmlComment;
        end;
      Ord('>'):
        begin
          Advance;
          if C0 = Ord('=') then
            Exit(Select(TToken.kGreaterThanEq));
          if C0 <> Ord('>') then
            Exit(TToken.kGreaterThan);
          Advance;
          if C0 = Ord('=') then
            Exit(Select(TToken.kAssignSar));
          if C0 = Ord('>') then
            Exit(Select('=', TToken.kAssignShr, TToken.kShr));
          Exit(TToken.kSar);
        end;
      Ord('='):
        begin
          Advance;
          if C0 = Ord('=') then
            Exit(Select('=', TToken.kEqStrict, TToken.kEq));
          if C0 = Ord('>') then
            Exit(Select(TToken.kArrow));
          Exit(TToken.kAssign);
        end;
      Ord('!'):
        begin
          Advance;
          if C0 = Ord('=') then
            Exit(Select('=', TToken.kNotEqStrict, TToken.kNotEq));
          Exit(TToken.kNot);
        end;
      Ord('+'):
        begin
          Advance;
          if C0 = Ord('+') then
            Exit(Select(TToken.kInc));
          if C0 = Ord('=') then
            Exit(Select(TToken.kAssignAdd));
          Exit(TToken.kAdd);
        end;
      Ord('-'):
        begin
          Advance;
          if C0 = Ord('=') then
            Exit(Select(TToken.kAssignSub));
          if C0 <> Ord('-') then
            Exit(TToken.kSub);
          Advance;
          { --> at the beginning of a line ends a comment of HTML, and begins one here }
          if (C0 <> Ord('>')) or not FNext.AfterLineTerminator then
            Exit(TToken.kDec);
          Result := SkipSingleHtmlComment;
        end;
      Ord('*'):
        begin
          Advance;
          if C0 = Ord('*') then
            Exit(Select('=', TToken.kAssignExp, TToken.kExp));
          if C0 = Ord('=') then
            Exit(Select(TToken.kAssignMul));
          Exit(TToken.kMul);
        end;
      Ord('%'): Exit(Select('=', TToken.kAssignMod, TToken.kMod));
      Ord('/'):
        begin
          Advance;
          if C0 = Ord('/') then
          begin
            if (Peek = Ord('#')) or (Peek = Ord('@')) then
            begin
              Advance;
              Advance;
              Result := SkipMagicComment(Ord(FCursor[-2]));
            end
            else
              Result := SkipSingleLineComment;
          end
          else if C0 = Ord('*') then
            Result := SkipMultiLineComment
          else if C0 = Ord('=') then
            Exit(Select(TToken.kAssignDiv))
          else
            Exit(TToken.kDiv);
        end;
      Ord('&'):
        begin
          Advance;
          if C0 = Ord('&') then
            Exit(Select('=', TToken.kAssignAnd, TToken.kAnd));
          if C0 = Ord('=') then
            Exit(Select(TToken.kAssignBitAnd));
          Exit(TToken.kBitAnd);
        end;
      Ord('|'):
        begin
          Advance;
          if C0 = Ord('|') then
            Exit(Select('=', TToken.kAssignOr, TToken.kOr));
          if C0 = Ord('=') then
            Exit(Select(TToken.kAssignBitOr));
          Exit(TToken.kBitOr);
        end;
      Ord('^'): Exit(Select('=', TToken.kAssignBitXor, TToken.kBitXor));
      Ord('.'):
        begin
          Advance;
          { .5 }
          if IsDecimalDigit(C0) then
            Exit(ScanNumber(True));
          if (C0 = Ord('.')) and (Peek = Ord('.')) then
          begin
            Advance;
            Advance;
            Exit(TToken.kEllipsis);
          end;
          Exit(TToken.kPeriod);
        end;
      Ord('`'):
        begin
          Advance;
          Exit(ScanTemplateSpan);
        end;
      Ord('#'):
        { #! in the first line names the program that is to run the script }
        if (SourcePos = 0) and (Peek = Ord('!')) then
          Result := SkipSingleLineComment
        else
          Exit(ScanPrivateName);
      9..13, 32: Result := SkipWhiteSpace;
      Ord('0')..Ord('9'): Exit(ScanNumber(False));
      Ord('a')..Ord('z'), Ord('A')..Ord('Z'), Ord('$'), Ord('_'), Ord('\'): Exit(ScanIdentifierOrKeyword);
      0..8, 14..31, Ord('@'), 127: Exit(Select(TToken.kIllegal));
    else
      { letters of other languages }
      if IsIdentifierStart(C0) or CombinePair and IsIdentifierStart(C0) then
        Exit(ScanIdentifierOrKeyword);
      if C0 = kEndOfInput then
      begin
        if FHasParserError then
          Exit(TToken.kIllegal);
        Exit(TToken.kEos);
      end;
      { there are also spaces that are not in ASCII }
      Result := SkipWhiteSpace;
    end;
    { it went over a comment or spaces }
    if Result <> TToken.kWhitespace then
      Exit;
  end;
end;

{ --- what was found --- }

function TScanner.CurrentSymbol(Factory: TAstValueFactory): TAstRawString;
begin
  Result := Factory.GetString(FCurrent.Literal.Chars, FCurrent.Literal.Length);
end;

{ from here on the text is one of the strings that are only there once }
function TScanner.NextSymbol(Factory: TAstValueFactory): TAstRawString;
begin
  Result := Factory.GetString(FNext.Literal.Chars, FNext.Literal.Length);
end;

function TScanner.CurrentRawSymbol(Factory: TAstValueFactory): TAstRawString;
begin
  Result := Factory.GetString(FCurrent.RawLiteral.Chars, FCurrent.RawLiteral.Length);
end;

function LiteralIs(const Literal: TLiteralBuffer; const Text: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := Literal.Length = Length(Text);
  I := 0;
  while Result and (I < Literal.Length) do
  begin
    Result := Ord(Literal.Chars[I]) = Ord(Text[I + 1]);
    Inc(I);
  end;
end;

function TScanner.NextLiteralExactlyEquals(const Text: RawByteString): Boolean;
begin
  { with the quotation marks }
  Result := (FNext.Location.Length = Length(Text) + 2) and LiteralIs(FNext.Literal, Text);
end;

function TScanner.CurrentLiteralEquals(const Text: RawByteString): Boolean;
begin
  Result := LiteralIs(FCurrent.Literal, Text);
end;

end.
