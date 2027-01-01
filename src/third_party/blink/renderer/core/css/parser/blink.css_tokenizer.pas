{ Takes the text of a style sheet apart into names, numbers, signs and so on.
  After Chromium 150's third_party/blink/renderer/core/css/parser/
  css_parser_token.h and .cc, css_tokenizer.h and .cc,
  css_tokenizer_input_stream.h and .cc, css_parser_token_stream.h and .cc,
  css_parser_save_point.h and css_parser_idioms.cc.
  Copyright 2014-2016 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Tokens have pointers to the text, as in the original, and the stream keeps
    the text. So a token may only be used while its stream is there, and Value
    is to be made a UnicodeString before that is over.
  - Peek and Consume give a pointer to the stream's token, where the original
    has a reference: both change with the next Peek.
  - C++ leaves a block at the end of the braces that its guard is in. Here a
    guard is left with Leave, or else at the end of the procedure. The inner
    one of two in one procedure must be left with Leave, and so must one whose
    stream is a variable of the same procedure.
  - What attr() gave is not marked yet, which matters for urls only. }
unit blink.css_tokenizer;

{$mode delphi}{$H+}{$implicitexceptions off}
{$modeswitch advancedrecords}

interface

uses
  base.strings.string_view, base.strings.string_number_conversions, blink.string_view, blink.css_value_keywords,
  blink.css_unit_type, blink.css_property_names, blink.css_parser_mode, blink.at_rule_descriptors;

type
  TCSSParserTokenType = (kIdentToken, kFunctionToken, kAtKeywordToken, kHashToken, kUrlToken, kBadUrlToken,
    kDelimiterToken, kNumberToken, kPercentageToken, kDimensionToken, kIncludeMatchToken, kDashMatchToken,
    kPrefixMatchToken, kSuffixMatchToken, kSubstringMatchToken, kColumnToken, kUnicodeRangeToken, kWhitespaceToken,
    kCDOToken, kCDCToken, kColonToken, kSemicolonToken, kCommaToken, kLeftParenthesisToken, kRightParenthesisToken,
    kLeftBracketToken, kRightBracketToken, kLeftBraceToken, kRightBraceToken, kStringToken, kBadStringToken, kEOFToken,
    kCommentToken);
  TCSSParserTokenTypes = set of TCSSParserTokenType;

  TNumericSign = (kNoSign, kPlusSign, kMinusSign);
  TNumericValueType = (kIntegerValueType, kNumberValueType);
  THashTokenType = (kHashTokenId, kHashTokenUnrestricted);
  TBlockType = (kNotBlock, kBlockStart, kBlockEnd);

  PCSSParserToken = ^TCSSParserToken;
  TCSSParserToken = record
  private
    FType: TCSSParserTokenType;
    FBlockType: TBlockType;
    FNumericValueType: TNumericValueType;
    FNumericSign: TNumericSign;
    FHashTokenType: THashTokenType;
    FUnit: TUnitType;
    FIdIsKnown: Boolean;
    FDelimiter: WideChar;
    FId: TCSSValueID;
    FValue: TStringView;
  public
    NumericValue: Double;
    UnicodeRangeStart, UnicodeRangeEnd: LongInt;
    constructor Create(AType: TCSSParserTokenType; ABlockType: TBlockType = kNotBlock); overload;
    constructor Create(AType: TCSSParserTokenType; const AValue: TStringView;
      ABlockType: TBlockType = kNotBlock); overload;
    constructor CreateDelimiter(C: WideChar);
    constructor CreateNumber(AValue: Double; AValueType: TNumericValueType; ASign: TNumericSign);
    constructor CreateHash(AType: THashTokenType; const AValue: TStringView);
    { makes of a number one with a unit, or per cent }
    procedure ConvertToDimensionWithUnit(const AUnit: TStringView);
    procedure ConvertToPercentage;
    function IsEOF: Boolean; inline;
    { the word that a name is; that of a function }
    function Id: TCSSValueID;
    function FunctionId: TCSSValueID;
    { is it this sign? }
    function IsDelimiter(C: WideChar): Boolean; inline;
    function ParseAsUnresolvedCSSPropertyID(Mode: TCSSParserMode = kHTMLStandardMode): TCSSPropertyID;
    function ParseAsAtRuleDescriptorID: TAtRuleDescriptorID;
    procedure Serialize(var Text: UnicodeString);
    class operator Equal(const A, B: TCSSParserToken): Boolean;
    class operator NotEqual(const A, B: TCSSParserToken): Boolean;
    property GetType: TCSSParserTokenType read FType;
    property GetBlockType: TBlockType read FBlockType;
    property Value: TStringView read FValue;
    property Delimiter: WideChar read FDelimiter;
    property GetNumericSign: TNumericSign read FNumericSign;
    property GetNumericValueType: TNumericValueType read FNumericValueType;
    property GetHashTokenType: THashTokenType read FHashTokenType;
    property GetUnitType: TUnitType read FUnit;
  end;

  TCSSTokenizer = record
  private
    FText: UnicodeString;
    { the character that comes next, counted from 0 }
    FPosition: LongInt;
    FLength: LongInt;
    FPreviousOffset: LongInt;
    FBlocks: array of TCSSParserTokenType;
    FBlockDepth: LongInt;
    { names and strings with escapes, without them }
    FStringPool: array of UnicodeString;
    { after unicode-range: }
    FUnicodeRangesAllowed: Boolean;
    FTokenCount: LongInt;
    function PeekWithoutReplacement(Ahead: LongInt): WideChar; inline;
    function NextInputChar: WideChar; inline;
    procedure Advance(Count: LongInt = 1); inline;
    function Consume: WideChar;
    procedure AdvanceUntilNonWhitespace;
    function SkipDigits(Ahead: LongInt): LongInt;
    procedure PushBlock(AType: TCSSParserTokenType);
    function BlockStart(AType: TCSSParserTokenType): TCSSParserToken;
    function BlockEnd(AType, StartType: TCSSParserTokenType): TCSSParserToken;
    function NextToken(SkipComments: Boolean): TCSSParserToken;
    function ConsumeNumber: TCSSParserToken;
    function ConsumeNumericToken: TCSSParserToken;
    function ConsumeIdentLikeToken: TCSSParserToken;
    function ConsumeStringTokenUntil(Ending: WideChar): TCSSParserToken;
    function ConsumeUnicodeRange: TCSSParserToken;
    function ConsumeUrlToken: TCSSParserToken;
    procedure ConsumeBadUrlRemnants;
    procedure ConsumeSingleWhitespaceIfNext;
    procedure ConsumeUntilCommentEndFound;
    function ConsumeIfNext(C: WideChar): Boolean;
    function ConsumeName: TStringView;
    function ConsumeEscape: LongInt;
    function NextCharsAreNumber: Boolean; overload;
    function NextCharsAreNumber(First: WideChar): Boolean; overload;
    function NextCharsAreIdentifier: Boolean; overload;
    function NextCharsAreIdentifier(First: WideChar): Boolean; overload;
    function RegisterString(const S: UnicodeString): TStringView;
  public
    procedure Init(const Text: UnicodeString; Offset: LongInt = 0);
    function TokenizeSingle: TCSSParserToken;
    function TokenizeSingleWithComments: TCSSParserToken;
    { goes on after Offset, which must be the end of the present block }
    procedure SkipToEndOfBlock(AOffset: LongInt);
    { goes back to AOffset, when Next was the last token }
    function Restore(const Next: TCSSParserToken; AOffset: LongInt): TCSSParserToken;
    property Offset: LongInt read FPosition;
    { where the last token began }
    property PreviousOffset: LongInt read FPreviousOffset;
    property TokenCount: LongInt read FTokenCount;
  end;

  PCSSParserTokenStream = ^TCSSParserTokenStream;

  { Reads tokens, and knows one before it is taken. What comes in a block, that
    is between parentheses, brackets or braces or in a function, is read with a
    guard: from then on the stream ends where the block does. }
  TCSSParserTokenStream = record
  public type
    TState = LongInt;

    { in a block, until Leave: then the stream is after the block }
    TBlockGuard = record
    private
      FStream: PCSSParserTokenStream;
      FBoundaries: TCSSParserTokenTypes;
      FSkippedToEnd: Boolean;
    public
      class operator Initialize(var G: TBlockGuard);
      class operator Finalize(var G: TBlockGuard);
      { the next token must begin a block }
      procedure Enter(var Stream: TCSSParserTokenStream);
      procedure SkipToEndOfBlock;
      procedure Leave;
    end;

    { the same, but unless Release was True, the stream is again before the
      block after Leave }
    TRestoringBlockGuard = record
    private
      FStream: PCSSParserTokenStream;
      FBoundaries: TCSSParserTokenTypes;
      FState: TState;
      FReleased: Boolean;
    public
      class operator Initialize(var G: TRestoringBlockGuard);
      class operator Finalize(var G: TRestoringBlockGuard);
      procedure Enter(var Stream: TCSSParserTokenStream);
      { False if there is something left in the block }
      function Release: Boolean;
      procedure Leave;
    end;

    { until Leave, the stream ends before a token of this type too, but not in
      blocks }
    TBoundary = record
    private
      FStream: PCSSParserTokenStream;
      FBoundaries: TCSSParserTokenTypes;
    public
      class operator Initialize(var B: TBoundary);
      class operator Finalize(var B: TBoundary);
      procedure Enter(var Stream: TCSSParserTokenStream; AType: TCSSParserTokenType);
      procedure Leave;
    end;

    { until Leave, U+0-7F is one token }
    TEnableUnicodeRanges = record
    private
      FStream: PCSSParserTokenStream;
      FOld: Boolean;
    public
      class operator Initialize(var E: TEnableUnicodeRanges);
      class operator Finalize(var E: TEnableUnicodeRanges);
      procedure Enter(var Stream: TCSSParserTokenStream; Allowed: Boolean);
      procedure Leave;
    end;
  private
    FTokenizer: TCSSTokenizer;
    FNext: TCSSParserToken;
    FOffset: LongInt;
    FHasLookAhead: Boolean;
    FBoundaries: TCSSParserTokenTypes;
    procedure LookAhead;
    procedure UncheckedSkipToEndOfBlock;
    procedure RetokenizeLookAhead;
  public
    procedure Init(const Text: UnicodeString; AOffset: LongInt = 0);
    procedure EnsureLookAhead; inline;
    { the next token, which stays the next }
    function Peek: PCSSParserToken; inline;
    { the next token, and goes on. It may not begin or end a block }
    function Consume: PCSSParserToken; inline;
    { the same, but it may }
    function ConsumeRaw: PCSSParserToken; inline;
    procedure ConsumeWhitespace;
    function ConsumeIncludingWhitespace: TCSSParserToken;
    function ConsumeIncludingWhitespaceRaw: TCSSParserToken;
    { True if there was a comment. Not after Peek }
    function ConsumeCommentOrNothing: Boolean;
    function AtEnd: Boolean; inline;
    { up to the first of these that is not in a block, or to the end }
    procedure SkipUntilPeekedTypeIs(Types: TCSSParserTokenTypes = []);
    { Bytes is how long the block is that the next token begins }
    procedure SkipToEndOfBlock(Bytes: LongInt);
    { to come back later. Not across a block or a boundary }
    function Save: TState; inline;
    procedure Restore(State: TState);
    { where the next token begins, after Peek }
    function LookAheadOffset: LongInt; inline;
    function StringRangeAt(Start, Count: LongInt): TStringView;
    { what is not read yet }
    function RemainingText: TStringView;
    function TokenCount: LongInt;
    property HasLookAhead: Boolean read FHasLookAhead;
    { up to where all is read }
    property Offset: LongInt read FOffset;
  end;

type
  { at Leave the stream is where it was at Enter, unless there was a Release }
  TCSSParserSavePoint = record
  private
    FStream: PCSSParserTokenStream;
    FState: TCSSParserTokenStream.TState;
  public
    class operator Initialize(var P: TCSSParserSavePoint);
    class operator Finalize(var P: TCSSParserSavePoint);
    procedure Enter(var Stream: TCSSParserTokenStream);
    procedure Release;
    procedure Leave;
  end;

{ False, and nothing is read, if no comma comes next }
function ConsumeCommaIncludingWhitespace(var Stream: TCSSParserTokenStream): Boolean;
function ClosingTokenType(OpeningType: TCSSParserTokenType): TCSSParserTokenType;
{ would the two be read as something else with nothing between them? }
function NeedsInsertedComment(const A, B: TCSSParserToken): Boolean;

implementation

uses blink.string_functions, blink.css_markup;

const
  HexDigits: array[0..15] of AnsiChar = '0123456789ABCDEF';

{ --- a token }

constructor TCSSParserToken.Create(AType: TCSSParserTokenType; ABlockType: TBlockType);
begin
  Self := Default(TCSSParserToken);
  FType := AType;
  FBlockType := ABlockType;
end;

constructor TCSSParserToken.Create(AType: TCSSParserTokenType; const AValue: TStringView; ABlockType: TBlockType);
begin
  Self := Default(TCSSParserToken);
  FType := AType;
  FBlockType := ABlockType;
  FValue := AValue;
end;

constructor TCSSParserToken.CreateDelimiter(C: WideChar);
begin
  Self := Default(TCSSParserToken);
  FType := kDelimiterToken;
  FDelimiter := C;
end;

constructor TCSSParserToken.CreateNumber(AValue: Double; AValueType: TNumericValueType; ASign: TNumericSign);
const
  { The largest number of 32 bits. Values are kept in this size later. }
  kMax = 3.4028234663852886e38;
begin
  Self := Default(TCSSParserToken);
  FType := kNumberToken;
  if AValue > kMax then
    AValue := kMax
  else if AValue < -kMax then
    AValue := -kMax;
  NumericValue := AValue;
  FNumericValueType := AValueType;
  FNumericSign := ASign;
  FUnit := TUnitType.kNumber;
end;

{ With a name. As the selector of an id it must be a good name; as a colour it may begin with a digit. }
constructor TCSSParserToken.CreateHash(AType: THashTokenType; const AValue: TStringView);
begin
  Self := Default(TCSSParserToken);
  FType := kHashToken;
  FHashTokenType := AType;
  FValue := AValue;
end;

{ A number that turns out to have a unit after it. }
procedure TCSSParserToken.ConvertToDimensionWithUnit(const AUnit: TStringView);
begin
  FType := kDimensionToken;
  FValue := AUnit;
  FUnit := StringToUnitType(AUnit);
end;

procedure TCSSParserToken.ConvertToPercentage;
begin
  FType := kPercentageToken;
  FUnit := TUnitType.kPercentage;
end;

function TCSSParserToken.IsEOF: Boolean;
begin
  Result := FType = kEOFToken;
end;

{ Looking for the keyword takes a while, so it is done only when somebody asks, and only once. }
function TCSSParserToken.Id: TCSSValueID;
begin
  if FType <> kIdentToken then Exit(TCSSValueID.kInvalid);
  if not FIdIsKnown then
  begin
    FId := CssValueKeywordID(FValue);
    FIdIsKnown := True;
  end;
  Result := FId;
end;

function TCSSParserToken.FunctionId: TCSSValueID;
begin
  if FType <> kFunctionToken then Exit(TCSSValueID.kInvalid);
  if not FIdIsKnown then
  begin
    FId := CssValueKeywordID(FValue);
    FIdIsKnown := True;
  end;
  Result := FId;
end;

function TCSSParserToken.IsDelimiter(C: WideChar): Boolean;
begin
  Result := (FType = kDelimiterToken) and (FDelimiter = C);
end;

function TCSSParserToken.ParseAsUnresolvedCSSPropertyID(Mode: TCSSParserMode): TCSSPropertyID;
begin
  Result := UnresolvedCSSPropertyID(FValue, Mode);
end;

function TCSSParserToken.ParseAsAtRuleDescriptorID: TAtRuleDescriptorID;
begin
  Result := AsAtRuleDescriptorID(FValue);
end;

{ Two strings of tokens are the same when this is so for each: it is how a rule sees that nothing has changed. }
class operator TCSSParserToken.Equal(const A, B: TCSSParserToken): Boolean;
begin
  if A.FType <> B.FType then Exit(False);
  case A.FType of
    kDelimiterToken:
      Result := A.FDelimiter = B.FDelimiter;
    kHashToken:
      Result := (A.FHashTokenType = B.FHashTokenType) and (A.FValue = B.FValue);
    kIdentToken, kFunctionToken, kStringToken, kUrlToken:
      Result := A.FValue = B.FValue;
    kDimensionToken, kNumberToken, kPercentageToken:
      Result := ((A.FType <> kDimensionToken) or (A.FValue = B.FValue)) and (A.FNumericSign = B.FNumericSign) and
        (A.NumericValue = B.NumericValue) and (A.FNumericValueType = B.FNumericValueType);
    kUnicodeRangeToken:
      Result := (A.UnicodeRangeStart = B.UnicodeRangeStart) and (A.UnicodeRangeEnd = B.UnicodeRangeEnd);
  else
    Result := True;
  end;
end;

class operator TCSSParserToken.NotEqual(const A, B: TCSSParserToken): Boolean;
begin
  Result := not (A = B);
end;

{ in capitals }
function HexText(Value: LongInt): RawByteString;
begin
  Result := '';
  repeat
    Result := HexDigits[Value and 15] + Result;
    Value := Value shr 4;
  until Value = 0;
end;

{ Writes a token so that reading it gives the same one again. }
procedure TCSSParserToken.Serialize(var Text: UnicodeString);
const
  { For the tokens that always look the same. The two that are errors are written as something that is the same error. }
  kText: array[TCSSParserTokenType] of PWideChar = ('', '', '', '', '', 'url(()', '', '', '', '', '~=', '|=', '^=',
    '$=', '*=', '||', '', ' ', '<!--', '-->', ':', ';', ',', '(', ')', '[', ']', '{', '}', '', ''''#10, '', '');
var
  Number: UnicodeString;
begin
  case FType of
    kIdentToken:
      SerializeIdentifier(FValue, Text);
    kFunctionToken:
      begin
        SerializeIdentifier(FValue, Text);
        Text := Text + '(';
      end;
    kAtKeywordToken:
      begin
        Text := Text + '@';
        SerializeIdentifier(FValue, Text);
      end;
    kHashToken:
      begin
        Text := Text + '#';
        SerializeIdentifier(FValue, Text, FHashTokenType = kHashTokenUnrestricted);
      end;
    kUrlToken:
      begin
        Text := Text + 'url(';
        SerializeIdentifier(FValue, Text);
        Text := Text + ')';
      end;
    kDelimiterToken:
      { A backslash alone is there only before the end of a line. }
      if FDelimiter = '\' then
        Text := Text + '\'#10
      else
        Text := Text + FDelimiter;
    kNumberToken:
      if FNumericValueType = kIntegerValueType then
      begin
        if Abs(NumericValue) < 9e18 then
          Text := Text + NumberToString16(Trunc(NumericValue))
        else if NumericValue > 0 then
          Text := Text + NumberToString16(High(Int64))
        else
          Text := Text + NumberToString16(Low(Int64));
      end
      else
      begin
        Number := UnicodeString(NumberToEcmaString(NumericValue));
        { so that it does not become a whole number when it is read again }
        if (Pos('.', Number) = 0) and (Pos('e', Number) = 0) then Number := Number + '.0';
        Text := Text + Number;
      end;
    kPercentageToken:
      Text := Text + NumberToText(NumericValue) + '%';
    kDimensionToken:
      begin
        Text := Text + UnicodeString(NumberToEcmaString(NumericValue));
        SerializeIdentifier(FValue, Text);
      end;
    kUnicodeRangeToken:
      Text := Text + 'U+' + UnicodeString(HexText(UnicodeRangeStart)) + '-' +
        UnicodeString(HexText(UnicodeRangeEnd));
    kStringToken:
      SerializeString(FValue, Text);
  else
    Text := Text + kText[FType];
  end;
end;

function ConsumeCommaIncludingWhitespace(var Stream: TCSSParserTokenStream): Boolean;
begin
  Result := Stream.Peek^.GetType = kCommaToken;
  if Result then Stream.ConsumeIncludingWhitespace;
end;

{ The kinds are listed so that each closing bracket comes right after its opening one. }
function ClosingTokenType(OpeningType: TCSSParserTokenType): TCSSParserTokenType;
begin
  if OpeningType = kFunctionToken then
    Result := kRightParenthesisToken
  else
    Result := Succ(OpeningType);
end;

{ Would these two become something else if they were written with nothing between them? 1 and px for example. }
function NeedsInsertedComment(const A, B: TCSSParserToken): Boolean;
begin
  { the first seven lines of the table in the specification }
  if (A.FType in [kIdentToken, kAtKeywordToken, kHashToken, kDimensionToken, kNumberToken]) or A.IsDelimiter('#') or
    A.IsDelimiter('-') then
  begin
    if (A.FType = kIdentToken) and (B.FType = kLeftParenthesisToken) then Exit(True);
    if (A.FType = kNumberToken) and (B.FType = kDelimiterToken) then
    begin
      if B.FDelimiter = '-' then Exit(False);
      if B.FDelimiter = '%' then Exit(True);
    end;
    Exit((B.FType in [kIdentToken, kFunctionToken, kUrlToken, kBadUrlToken, kNumberToken, kPercentageToken,
      kDimensionToken, kCDCToken]) or B.IsDelimiter('-'));
  end;
  if A.IsDelimiter('@') then
    Exit((B.FType in [kIdentToken, kFunctionToken, kUrlToken, kBadUrlToken, kCDCToken]) or B.IsDelimiter('-'));
  if A.IsDelimiter('.') or A.IsDelimiter('+') then
    Exit(B.FType in [kNumberToken, kPercentageToken, kDimensionToken]);
  Result := A.IsDelimiter('/') and B.IsDelimiter('*');
end;

{ --- the tokenizer }

procedure TCSSTokenizer.Init(const Text: UnicodeString; Offset: LongInt);
begin
  { not taken apart before: a line may end with any of three characters, and
    what may not be there is replaced when it is read }
  FText := Text;
  FLength := Length(Text);
  FPosition := Offset;
  FPreviousOffset := 0;
  FBlockDepth := 0;
  FStringPool := nil;
  FUnicodeRangesAllowed := False;
  FTokenCount := 0;
end;

{ #0 at the end; but there may be one in the text, too }
function TCSSTokenizer.PeekWithoutReplacement(Ahead: LongInt): WideChar;
begin
  if FPosition + Ahead >= FLength then
    Result := #0
  else
    Result := PWideChar(Pointer(FText))[FPosition + Ahead];
end;

{ #0 only at the end }
function TCSSTokenizer.NextInputChar: WideChar;
begin
  if FPosition >= FLength then Exit(#0);
  Result := PWideChar(Pointer(FText))[FPosition];
  if Result = #0 then Exit(kReplacementCharacter);
  if (Result >= #$D800) and (Result <= #$DFFF) then
  begin
    if Result < #$DC00 then
    begin
      if Ord(PeekWithoutReplacement(1)) and $FC00 <> $DC00 then Result := kReplacementCharacter;
    end
    else if (FPosition = 0) or (Ord(PWideChar(Pointer(FText))[FPosition - 1]) and $FC00 <> $D800) then
      Result := kReplacementCharacter;
  end;
end;

procedure TCSSTokenizer.Advance(Count: LongInt);
begin
  Inc(FPosition, Count);
  if FPosition > FLength then FPosition := FLength;
end;

function TCSSTokenizer.Consume: WideChar;
begin
  Result := NextInputChar;
  Advance;
end;

procedure TCSSTokenizer.AdvanceUntilNonWhitespace;
begin
  while (FPosition < FLength) and IsHTMLSpace(PWideChar(Pointer(FText))[FPosition]) do Inc(FPosition);
end;

{ Where the digits end that begin at Ahead. }
function TCSSTokenizer.SkipDigits(Ahead: LongInt): LongInt;
begin
  Result := Ahead;
  while IsAsciiDigit(PeekWithoutReplacement(Result)) do Inc(Result);
end;

{ The brackets that are open. A closing one counts only if it is of the kind of the last that was opened. }
procedure TCSSTokenizer.PushBlock(AType: TCSSParserTokenType);
begin
  if FBlockDepth = Length(FBlocks) then SetLength(FBlocks, 8 + FBlockDepth * 2);
  FBlocks[FBlockDepth] := AType;
  Inc(FBlockDepth);
end;

function TCSSTokenizer.BlockStart(AType: TCSSParserTokenType): TCSSParserToken;
begin
  PushBlock(AType);
  Result := TCSSParserToken.Create(AType, kBlockStart);
end;

{ A closing bracket for which none was opened is only a token. }
function TCSSTokenizer.BlockEnd(AType, StartType: TCSSParserTokenType): TCSSParserToken;
begin
  if (FBlockDepth > 0) and (FBlocks[FBlockDepth - 1] = StartType) then
  begin
    Dec(FBlockDepth);
    Result := TCSSParserToken.Create(AType, kBlockEnd);
  end
  else
    Result := TCSSParserToken.Create(AType);
end;

function TCSSTokenizer.TokenizeSingle: TCSSParserToken;
begin
  Result := NextToken(True);
end;

function TCSSTokenizer.TokenizeSingleWithComments: TCSSParserToken;
begin
  Result := NextToken(False);
end;

{ The caller has found the end of the block by itself, which is quicker than reading all its tokens. }
procedure TCSSTokenizer.SkipToEndOfBlock(AOffset: LongInt);
begin
  Dec(FBlockDepth);
  FPosition := AOffset;
end;

{ Goes back to a place that was read before. }
function TCSSTokenizer.Restore(const Next: TCSSParserToken; AOffset: LongInt): TCSSParserToken;
begin
  { undo what Next did to the blocks }
  if Next.FBlockType = kBlockStart then
    Dec(FBlockDepth)
  else if Next.FBlockType = kBlockEnd then
    PushBlock(Pred(Next.FType));
  FPosition := AOffset;
  Result := NextToken(True);
end;

{ The first character says almost always what kind of token it is. A comment is no token, so then it goes round again. }
function TCSSTokenizer.NextToken(SkipComments: Boolean): TCSSParserToken;
var
  C: WideChar;
begin
  repeat
    FPreviousOffset := FPosition;
    C := Consume;
    Inc(FTokenCount);
    case C of
      #0:
        Exit(TCSSParserToken.Create(kEOFToken));
      #9, #10, #12, #13, ' ':
        begin
          AdvanceUntilNonWhitespace;
          Exit(TCSSParserToken.Create(kWhitespaceToken));
        end;
      '''', '"':
        Exit(ConsumeStringTokenUntil(C));
      '0'..'9':
        begin
          Dec(FPosition);
          Exit(ConsumeNumericToken);
        end;
      '(':
        Exit(BlockStart(kLeftParenthesisToken));
      ')':
        Exit(BlockEnd(kRightParenthesisToken, kLeftParenthesisToken));
      '[':
        Exit(BlockStart(kLeftBracketToken));
      ']':
        Exit(BlockEnd(kRightBracketToken, kLeftBracketToken));
      '{':
        Exit(BlockStart(kLeftBraceToken));
      '}':
        Exit(BlockEnd(kRightBraceToken, kLeftBraceToken));
      { These two may begin a number. }
      '+', '.':
        begin
          if NextCharsAreNumber(C) then
          begin
            Dec(FPosition);
            Exit(ConsumeNumericToken);
          end;
          Exit(TCSSParserToken.CreateDelimiter(C));
        end;
      { A number, the end of an HTML comment, a name, or a sign alone. }
      '-':
        begin
          if NextCharsAreNumber(C) then
          begin
            Dec(FPosition);
            Exit(ConsumeNumericToken);
          end;
          if (PeekWithoutReplacement(0) = '-') and (PeekWithoutReplacement(1) = '>') then
          begin
            Advance(2);
            Exit(TCSSParserToken.Create(kCDCToken));
          end;
          if NextCharsAreIdentifier(C) then
          begin
            Dec(FPosition);
            Exit(ConsumeIdentLikeToken);
          end;
          Exit(TCSSParserToken.CreateDelimiter(C));
        end;
      '*':
        if ConsumeIfNext('=') then
          Exit(TCSSParserToken.Create(kSubstringMatchToken))
        else
          Exit(TCSSParserToken.CreateDelimiter(C));
      '<':
        begin
          if (PeekWithoutReplacement(0) = '!') and (PeekWithoutReplacement(1) = '-') and
            (PeekWithoutReplacement(2) = '-') then
          begin
            Advance(3);
            Exit(TCSSParserToken.Create(kCDOToken));
          end;
          Exit(TCSSParserToken.CreateDelimiter(C));
        end;
      ',':
        Exit(TCSSParserToken.Create(kCommaToken));
      '/':
        begin
          if not ConsumeIfNext('*') then Exit(TCSSParserToken.CreateDelimiter(C));
          ConsumeUntilCommentEndFound;
          if not SkipComments then Exit(TCSSParserToken.Create(kCommentToken));
        end;
      '\':
        begin
          if TwoCharsAreValidEscape(C, PeekWithoutReplacement(0)) then
          begin
            Dec(FPosition);
            Exit(ConsumeIdentLikeToken);
          end;
          Exit(TCSSParserToken.CreateDelimiter(C));
        end;
      ':':
        Exit(TCSSParserToken.Create(kColonToken));
      ';':
        Exit(TCSSParserToken.Create(kSemicolonToken));
      '#':
        begin
          C := PeekWithoutReplacement(0);
          if IsNameCodePoint(C) or TwoCharsAreValidEscape(C, PeekWithoutReplacement(1)) then
          begin
            if NextCharsAreIdentifier then
              Exit(TCSSParserToken.CreateHash(kHashTokenId, ConsumeName))
            else
              Exit(TCSSParserToken.CreateHash(kHashTokenUnrestricted, ConsumeName));
          end;
          Exit(TCSSParserToken.CreateDelimiter('#'));
        end;
      '^':
        if ConsumeIfNext('=') then
          Exit(TCSSParserToken.Create(kPrefixMatchToken))
        else
          Exit(TCSSParserToken.CreateDelimiter(C));
      '$':
        if ConsumeIfNext('=') then
          Exit(TCSSParserToken.Create(kSuffixMatchToken))
        else
          Exit(TCSSParserToken.CreateDelimiter(C));
      '|':
        if ConsumeIfNext('=') then
          Exit(TCSSParserToken.Create(kDashMatchToken))
        else if ConsumeIfNext('|') then
          Exit(TCSSParserToken.Create(kColumnToken))
        else
          Exit(TCSSParserToken.CreateDelimiter(C));
      '~':
        if ConsumeIfNext('=') then
          Exit(TCSSParserToken.Create(kIncludeMatchToken))
        else
          Exit(TCSSParserToken.CreateDelimiter(C));
      '@':
        if NextCharsAreIdentifier then
          Exit(TCSSParserToken.Create(kAtKeywordToken, ConsumeName))
        else
          Exit(TCSSParserToken.CreateDelimiter(C));
      { U+0-7F is a range of characters, but only in the descriptor for it. Elsewhere it is u plus something, as in the
        selector u+a. }
      'u', 'U':
        begin
          if FUnicodeRangesAllowed and (PeekWithoutReplacement(0) = '+') and
            (IsAsciiHexDigit(PeekWithoutReplacement(1)) or (PeekWithoutReplacement(1) = '?')) then
          begin
            Advance;
            Exit(ConsumeUnicodeRange);
          end;
          Dec(FPosition);
          Exit(ConsumeIdentLikeToken);
        end;
      #1..#8, #11, #14..#31, '!', '%', '&', '=', '>', '?', '`', #127:
        Exit(TCSSParserToken.CreateDelimiter(C));
    else
      Dec(FPosition);
      Exit(ConsumeIdentLikeToken);
    end;
  until False;
end;

{  }
function TCSSTokenizer.ConsumeNumber: TCSSParserToken;
var
  ValueType: TNumericValueType;
  Sign: TNumericSign;
  Next: WideChar;
  Count, First, I: LongInt;
  Whole: Int64;
  Value: Double;
begin
  ValueType := kIntegerValueType;
  Sign := kNoSign;
  Count := 0;
  Next := PeekWithoutReplacement(0);
  if Next = '+' then
    Sign := kPlusSign
  else if Next = '-' then
    Sign := kMinusSign;
  if Sign <> kNoSign then Inc(Count);
  First := Count;
  Count := SkipDigits(Count);
  Next := PeekWithoutReplacement(Count);
  if (Next = '.') and IsAsciiDigit(PeekWithoutReplacement(Count + 1)) then
  begin
    ValueType := kNumberValueType;
    Count := SkipDigits(Count + 2);
    Next := PeekWithoutReplacement(Count);
  end;
  { 1em is a number with a unit and 1e3 is a thousand, so the character after the e decides. }
  if (Next = 'E') or (Next = 'e') then
  begin
    Next := PeekWithoutReplacement(Count + 1);
    if IsAsciiDigit(Next) then
    begin
      ValueType := kNumberValueType;
      Count := SkipDigits(Count + 1);
    end
    else if ((Next = '+') or (Next = '-')) and IsAsciiDigit(PeekWithoutReplacement(Count + 2)) then
    begin
      ValueType := kNumberValueType;
      Count := SkipDigits(Count + 3);
    end;
  end;
  { Most numbers are short and whole, and need no careful conversion. }
  if (ValueType = kIntegerValueType) and (Count - First <= 14) then
  begin
    Whole := 0;
    for I := First to Count - 1 do Whole := Whole * 10 + (Ord(PeekWithoutReplacement(I)) - Ord('0'));
    Value := Whole;
  end
  else if not StringToDouble(SV(PWideChar(Pointer(FText)) + FPosition + First, Count - First), Value) then
    { too large, and then it is the largest one };
  if Sign = kMinusSign then Value := -Value;
  Advance(Count);
  Result := TCSSParserToken.CreateNumber(Value, ValueType, Sign);
end;

{ A number, a percentage, or a number with a unit. }
function TCSSTokenizer.ConsumeNumericToken: TCSSParserToken;
begin
  Result := ConsumeNumber;
  if NextCharsAreIdentifier then
    Result.ConvertToDimensionWithUnit(ConsumeName)
  else if ConsumeIfNext('%') then
    Result.ConvertToPercentage;
end;

{ A word, a function if a parenthesis comes right after it, or a url(). }
function TCSSTokenizer.ConsumeIdentLikeToken: TCSSParserToken;
var
  Name: TStringView;
  Next: WideChar;
begin
  Name := ConsumeName;
  if ConsumeIfNext('(') then
  begin
    if EqualIgnoringAsciiCase(Name, 'url') then
    begin
      { the specification would keep the white space, which nobody needs }
      AdvanceUntilNonWhitespace;
      Next := PeekWithoutReplacement(0);
      if (Next <> '"') and (Next <> '''') then Exit(ConsumeUrlToken);
    end;
    PushBlock(kLeftParenthesisToken);
    Exit(TCSSParserToken.Create(kFunctionToken, Name, kBlockStart));
  end;
  Result := TCSSParserToken.Create(kIdentToken, Name);
end;

{ Ending is the quote that it began with. At the end of the line a string is broken, but at the end of the file it is
  good. }
function TCSSTokenizer.ConsumeStringTokenUntil(Ending: WideChar): TCSSParserToken;
var
  Size, Start: LongInt;
  C: WideChar;
  Text: UnicodeString;
begin
  { without escapes nothing is copied }
  Size := 0;
  repeat
    C := PeekWithoutReplacement(Size);
    if C = Ending then
    begin
      Start := FPosition;
      Advance(Size + 1);
      Exit(TCSSParserToken.Create(kStringToken, TStringView.Create(PWideChar(Pointer(FText)) + Start, Size)));
    end;
    if IsCSSNewLine(C) then
    begin
      Advance(Size);
      Exit(TCSSParserToken.Create(kBadStringToken));
    end;
    Inc(Size);
  until (C = #0) or (C = '\');
  Text := '';
  repeat
    C := Consume;
    if (C = Ending) or (C = kEndOfFileMarker) then
      Exit(TCSSParserToken.Create(kStringToken, RegisterString(Text)));
    if IsCSSNewLine(C) then
    begin
      Dec(FPosition);
      Exit(TCSSParserToken.Create(kBadStringToken));
    end;
    { A backslash at the end of a line continues the string on the next one, and one before anything else is an escape.
      }
    if C = '\' then
    begin
      if NextInputChar = kEndOfFileMarker then Continue;
      if IsCSSNewLine(PeekWithoutReplacement(0)) then
        ConsumeSingleWhitespaceIfNext
      else
        AppendCodePoint(Text, ConsumeEscape);
    end
    else
      Text := Text + C;
  until False;
end;

{ U+4?? is from 400 to 4FF, and U+0-7F names both ends. }
function TCSSTokenizer.ConsumeUnicodeRange: TCSSParserToken;
var
  Remaining, First, Last: LongInt;
begin
  Remaining := 6;
  First := 0;
  while (Remaining > 0) and IsAsciiHexDigit(PeekWithoutReplacement(0)) do
  begin
    First := First * 16 + ToAsciiHexValue(Consume);
    Dec(Remaining);
  end;
  Last := First;
  if (Remaining > 0) and ConsumeIfNext('?') then
    repeat
      First := First * 16;
      Last := Last * 16 + $F;
      Dec(Remaining);
    until (Remaining = 0) or not ConsumeIfNext('?')
  else if (PeekWithoutReplacement(0) = '-') and IsAsciiHexDigit(PeekWithoutReplacement(1)) then
  begin
    Advance;
    Remaining := 6;
    Last := 0;
    repeat
      Last := Last * 16 + ToAsciiHexValue(Consume);
      Dec(Remaining);
    until (Remaining = 0) or not IsAsciiHexDigit(PeekWithoutReplacement(0));
  end;
  Result := TCSSParserToken.Create(kUnicodeRangeToken);
  Result.UnicodeRangeStart := First;
  Result.UnicodeRangeEnd := Last;
end;

function IsNonPrintableCodePoint(C: WideChar): Boolean;
begin
  Result := (C <= #8) or (C = #11) or ((C >= #14) and (C <= #31)) or (C = #127);
end;

{ url(without quotes). With quotes it is an ordinary function. }
function TCSSTokenizer.ConsumeUrlToken: TCSSParserToken;
var
  Size, Start: LongInt;
  C: WideChar;
  Text: UnicodeString;
begin
  AdvanceUntilNonWhitespace;
  { without escapes nothing is copied }
  Size := 0;
  repeat
    C := PeekWithoutReplacement(Size);
    if C = ')' then
    begin
      Start := FPosition;
      Advance(Size + 1);
      Exit(TCSSParserToken.Create(kUrlToken, TStringView.Create(PWideChar(Pointer(FText)) + Start, Size)));
    end;
    Inc(Size);
  until (C <= ' ') or (C = '\') or (C = '"') or (C = '''') or (C = '(') or (C = #127);
  Text := '';
  repeat
    C := Consume;
    if (C = ')') or (C = kEndOfFileMarker) then Exit(TCSSParserToken.Create(kUrlToken, RegisterString(Text)));
    if IsHTMLSpace(C) then
    begin
      AdvanceUntilNonWhitespace;
      if ConsumeIfNext(')') or (NextInputChar = kEndOfFileMarker) then
        Exit(TCSSParserToken.Create(kUrlToken, RegisterString(Text)));
      Break;
    end;
    if (C = '"') or (C = '''') or (C = '(') or IsNonPrintableCodePoint(C) then Break;
    if C = '\' then
    begin
      if not TwoCharsAreValidEscape(C, PeekWithoutReplacement(0)) then Break;
      AppendCodePoint(Text, ConsumeEscape);
      Continue;
    end;
    Text := Text + C;
  until False;
  ConsumeBadUrlRemnants;
  Result := TCSSParserToken.Create(kBadUrlToken);
end;

{ Goes on to the closing parenthesis, so that what follows is read as if this had been good. }
procedure TCSSTokenizer.ConsumeBadUrlRemnants;
var
  C: WideChar;
begin
  repeat
    C := Consume;
    if (C = ')') or (C = kEndOfFileMarker) then Exit;
    if TwoCharsAreValidEscape(C, PeekWithoutReplacement(0)) then ConsumeEscape;
  until False;
end;

{ a carriage return and a line feed are one }
procedure TCSSTokenizer.ConsumeSingleWhitespaceIfNext;
begin
  if (PeekWithoutReplacement(0) = #13) and (PeekWithoutReplacement(1) = #10) then
    Advance(2)
  else if IsHTMLSpace(PeekWithoutReplacement(0)) then
    Advance;
end;

{ A comment that is never closed goes to the end of the file. }
procedure TCSSTokenizer.ConsumeUntilCommentEndFound;
var
  Text: PWideChar;
  I: LongInt;
begin
  Text := PWideChar(Pointer(FText));
  for I := FPosition to FLength - 2 do
    if (Text[I] = '*') and (Text[I + 1] = '/') then
    begin
      FPosition := I + 2;
      Exit;
    end;
  FPosition := FLength;
end;

function TCSSTokenizer.ConsumeIfNext(C: WideChar): Boolean;
begin
  Result := PeekWithoutReplacement(0) = C;
  if Result then Advance;
end;

function TCSSTokenizer.ConsumeName: TStringView;
var
  Text: PWideChar;
  Size: LongInt;
  C: WideChar;
  Name: UnicodeString;
begin
  { without escapes nothing is copied. Half of a surrogate pair is replaced,
    so it is left to the slower way too }
  Text := PWideChar(Pointer(FText)) + FPosition;
  Size := 0;
  while (FPosition + Size < FLength) and IsNameCodePoint(Text[Size]) and (Ord(Text[Size]) and $F800 <> $D800) do
    Inc(Size);
  if (FPosition + Size >= FLength) or
    ((Text[Size] <> '\') and (Text[Size] <> #0) and (Ord(Text[Size]) and $F800 <> $D800)) then
  begin
    Result := TStringView.Create(Text, Size);
    Advance(Size);
    Exit;
  end;
  Name := '';
  repeat
    C := NextInputChar;
    if IsNameCodePoint(C) then
    begin
      Advance;
      Name := Name + C;
    end
    else if TwoCharsAreValidEscape(C, PeekWithoutReplacement(1)) then
    begin
      Advance;
      AppendCodePoint(Name, ConsumeEscape);
    end
    else
      Exit(RegisterString(Name));
  until False;
end;

{ after the backslash }
function TCSSTokenizer.ConsumeEscape: LongInt;
var
  C: WideChar;
  Digits: LongInt;
begin
  C := Consume;
  if IsAsciiHexDigit(C) then
  begin
    Result := ToAsciiHexValue(C);
    Digits := 1;
    { Up to six digits, and one space after them belongs to the escape: it separates it from digits that are meant as
      text. }
    while (Digits < 6) and IsAsciiHexDigit(PeekWithoutReplacement(0)) do
    begin
      Result := Result * 16 + ToAsciiHexValue(Consume);
      Inc(Digits);
    end;
    ConsumeSingleWhitespaceIfNext;
    if (Result = 0) or ((Result >= $D800) and (Result <= $DFFF)) or (Result > $10FFFF) then
      Result := Ord(kReplacementCharacter);
    Exit;
  end;
  if C = kEndOfFileMarker then Exit(Ord(kReplacementCharacter));
  Result := Ord(C);
end;

function TCSSTokenizer.NextCharsAreNumber(First: WideChar): Boolean;
var
  Second: WideChar;
begin
  Second := PeekWithoutReplacement(0);
  if IsAsciiDigit(First) then Exit(True);
  if (First = '+') or (First = '-') then
    Exit(IsAsciiDigit(Second) or ((Second = '.') and IsAsciiDigit(PeekWithoutReplacement(1))));
  Result := (First = '.') and IsAsciiDigit(Second);
end;

function TCSSTokenizer.NextCharsAreNumber: Boolean;
var
  First: WideChar;
begin
  First := Consume;
  Result := NextCharsAreNumber(First);
  Dec(FPosition);
end;

function TCSSTokenizer.NextCharsAreIdentifier(First: WideChar): Boolean;
var
  Second: WideChar;
begin
  Second := PeekWithoutReplacement(0);
  if IsNameStartCodePoint(First) or TwoCharsAreValidEscape(First, Second) then Exit(True);
  Result := (First = '-') and (IsNameStartCodePoint(Second) or (Second = '-') or
    TwoCharsAreValidEscape(Second, PeekWithoutReplacement(1)));
end;

function TCSSTokenizer.NextCharsAreIdentifier: Boolean;
var
  Start: LongInt;
begin
  Start := FPosition;
  Result := NextCharsAreIdentifier(Consume);
  FPosition := Start;
end;

function TCSSTokenizer.RegisterString(const S: UnicodeString): TStringView;
begin
  { the array may move, but not what it points to }
  SetLength(FStringPool, Length(FStringPool) + 1);
  FStringPool[High(FStringPool)] := S;
  Result := TStringView.Create(FStringPool[High(FStringPool)]);
end;

{ --- the stream }

procedure TCSSParserTokenStream.Init(const Text: UnicodeString; AOffset: LongInt);
begin
  FTokenizer.Init(Text, AOffset);
  FNext := TCSSParserToken.Create(kEOFToken);
  FOffset := AOffset;
  FHasLookAhead := False;
  FBoundaries := [kEOFToken];
end;

procedure TCSSParserTokenStream.LookAhead;
begin
  FNext := FTokenizer.TokenizeSingle;
  FHasLookAhead := True;
end;

procedure TCSSParserTokenStream.EnsureLookAhead;
begin
  if not FHasLookAhead then LookAhead;
end;

function TCSSParserTokenStream.Peek: PCSSParserToken;
begin
  if not FHasLookAhead then LookAhead;
  Result := @FNext;
end;

function TCSSParserTokenStream.Consume: PCSSParserToken;
begin
  if not FHasLookAhead then LookAhead;
  CHECK(FNext.FBlockType = kNotBlock);
  FHasLookAhead := False;
  FOffset := FTokenizer.FPosition;
  Result := @FNext;
end;

function TCSSParserTokenStream.ConsumeRaw: PCSSParserToken;
begin
  if not FHasLookAhead then LookAhead;
  FHasLookAhead := False;
  FOffset := FTokenizer.FPosition;
  Result := @FNext;
end;

procedure TCSSParserTokenStream.ConsumeWhitespace;
begin
  while Peek.GetType = kWhitespaceToken do Consume;
end;

function TCSSParserTokenStream.ConsumeIncludingWhitespace: TCSSParserToken;
begin
  Result := Consume^;
  ConsumeWhitespace;
end;

function TCSSParserTokenStream.ConsumeIncludingWhitespaceRaw: TCSSParserToken;
begin
  Result := ConsumeRaw^;
  ConsumeWhitespace;
end;

function TCSSParserTokenStream.ConsumeCommentOrNothing: Boolean;
begin
  CHECK(not FHasLookAhead);
  FNext := FTokenizer.TokenizeSingleWithComments;
  Result := FNext.FType = kCommentToken;
  FHasLookAhead := not Result;
  if Result then FOffset := FTokenizer.FPosition;
end;

function TCSSParserTokenStream.AtEnd: Boolean;
begin
  if not FHasLookAhead then LookAhead;
  Result := (FNext.FType in FBoundaries) or (FNext.FBlockType = kBlockEnd);
end;

procedure TCSSParserTokenStream.SkipUntilPeekedTypeIs(Types: TCSSParserTokenTypes);
var
  Level: LongInt;
begin
  EnsureLookAhead;
  Types := Types + FBoundaries;
  if FNext.IsEOF or (FNext.FType in Types) or (FNext.FBlockType = kBlockEnd) then Exit;
  Level := 0;
  repeat
    if FNext.FBlockType = kBlockStart then
      Inc(Level)
    else if FNext.FBlockType = kBlockEnd then
      Dec(Level);
    FNext := FTokenizer.TokenizeSingle;
  until FNext.IsEOF or ((Level = 0) and ((FNext.FType in Types) or (FNext.FBlockType = kBlockEnd)));
  FOffset := FTokenizer.FPreviousOffset;
end;

procedure TCSSParserTokenStream.SkipToEndOfBlock(Bytes: LongInt);
begin
  FTokenizer.SkipToEndOfBlock(LookAheadOffset + Bytes);
  FOffset := FTokenizer.FPosition;
  FHasLookAhead := False;
end;

function TCSSParserTokenStream.Save: TState;
begin
  CHECK(FHasLookAhead);
  Result := FOffset;
end;

procedure TCSSParserTokenStream.Restore(State: TState);
begin
  EnsureLookAhead;
  if FOffset = State then Exit;
  FOffset := State;
  FNext := FTokenizer.Restore(FNext, FOffset);
end;

function TCSSParserTokenStream.LookAheadOffset: LongInt;
begin
  Result := FTokenizer.FPreviousOffset;
end;

function TCSSParserTokenStream.StringRangeAt(Start, Count: LongInt): TStringView;
begin
  Result := TStringView.Create(PWideChar(FTokenizer.FText) + Start, Count);
end;

function TCSSParserTokenStream.RemainingText: TStringView;
begin
  if FHasLookAhead then
    Result := StringRangeAt(LookAheadOffset, FTokenizer.FLength - LookAheadOffset)
  else
    Result := StringRangeAt(FOffset, FTokenizer.FLength - FOffset);
end;

function TCSSParserTokenStream.TokenCount: LongInt;
begin
  Result := FTokenizer.FTokenCount;
end;

procedure TCSSParserTokenStream.RetokenizeLookAhead;
begin
  if FHasLookAhead then FNext := FTokenizer.Restore(FNext, FTokenizer.FPreviousOffset);
end;

{ from within a block to after it }
procedure TCSSParserTokenStream.UncheckedSkipToEndOfBlock;
var
  Level: LongInt;
begin
  FHasLookAhead := False;
  Level := 1;
  if FNext.FBlockType = kBlockStart then
    Inc(Level)
  else if FNext.FBlockType = kBlockEnd then
    Dec(Level);
  while Level > 0 do
  begin
    FNext := FTokenizer.TokenizeSingle;
    if FNext.IsEOF then Break;
    if FNext.FBlockType = kBlockStart then
      Inc(Level)
    else if FNext.FBlockType = kBlockEnd then
      Dec(Level);
  end;
  FOffset := FTokenizer.FPosition;
end;

{ --- the guards }

class operator TCSSParserTokenStream.TBlockGuard.Initialize(var G: TBlockGuard);
begin
  G.FStream := nil;
end;

class operator TCSSParserTokenStream.TBlockGuard.Finalize(var G: TBlockGuard);
begin
  G.Leave;
end;

procedure TCSSParserTokenStream.TBlockGuard.Enter(var Stream: TCSSParserTokenStream);
begin
  Leave;
  FStream := @Stream;
  FSkippedToEnd := False;
  FBoundaries := Stream.FBoundaries;
  CHECK(Stream.ConsumeRaw.FBlockType = kBlockStart);
  Stream.FBoundaries := [kEOFToken];
end;

procedure TCSSParserTokenStream.TBlockGuard.SkipToEndOfBlock;
begin
  FStream.EnsureLookAhead;
  FStream.UncheckedSkipToEndOfBlock;
  FSkippedToEnd := True;
end;

procedure TCSSParserTokenStream.TBlockGuard.Leave;
begin
  if FStream = nil then Exit;
  if not FSkippedToEnd then SkipToEndOfBlock;
  FStream.FBoundaries := FBoundaries;
  FStream := nil;
end;

class operator TCSSParserTokenStream.TRestoringBlockGuard.Initialize(var G: TRestoringBlockGuard);
begin
  G.FStream := nil;
end;

class operator TCSSParserTokenStream.TRestoringBlockGuard.Finalize(var G: TRestoringBlockGuard);
begin
  G.Leave;
end;

procedure TCSSParserTokenStream.TRestoringBlockGuard.Enter(var Stream: TCSSParserTokenStream);
begin
  Leave;
  FStream := @Stream;
  FReleased := False;
  FBoundaries := Stream.FBoundaries;
  FState := Stream.Save;
  CHECK(Stream.ConsumeRaw.FBlockType = kBlockStart);
  Stream.FBoundaries := [kEOFToken];
end;

function TCSSParserTokenStream.TRestoringBlockGuard.Release: Boolean;
begin
  Result := FStream.Peek.IsEOF or (FStream.FNext.FBlockType = kBlockEnd);
  if not Result then Exit;
  FStream.ConsumeRaw;
  FReleased := True;
end;

procedure TCSSParserTokenStream.TRestoringBlockGuard.Leave;
begin
  if FStream = nil then Exit;
  FStream.EnsureLookAhead;
  if not FReleased then
  begin
    FStream.Restore(FState);
    { Restore undid the last token, but not the one that began the block. Then
      it read that again, so it is there twice }
    Dec(FStream.FTokenizer.FBlockDepth);
  end;
  FStream.FBoundaries := FBoundaries;
  FStream := nil;
end;

class operator TCSSParserTokenStream.TBoundary.Initialize(var B: TBoundary);
begin
  B.FStream := nil;
end;

class operator TCSSParserTokenStream.TBoundary.Finalize(var B: TBoundary);
begin
  B.Leave;
end;

procedure TCSSParserTokenStream.TBoundary.Enter(var Stream: TCSSParserTokenStream; AType: TCSSParserTokenType);
begin
  Leave;
  FStream := @Stream;
  FBoundaries := Stream.FBoundaries;
  Include(Stream.FBoundaries, AType);
end;

procedure TCSSParserTokenStream.TBoundary.Leave;
begin
  if FStream = nil then Exit;
  FStream.FBoundaries := FBoundaries;
  FStream := nil;
end;

class operator TCSSParserTokenStream.TEnableUnicodeRanges.Initialize(var E: TEnableUnicodeRanges);
begin
  E.FStream := nil;
end;

class operator TCSSParserTokenStream.TEnableUnicodeRanges.Finalize(var E: TEnableUnicodeRanges);
begin
  E.Leave;
end;

procedure TCSSParserTokenStream.TEnableUnicodeRanges.Enter(var Stream: TCSSParserTokenStream; Allowed: Boolean);
begin
  Leave;
  FStream := @Stream;
  FOld := Stream.FTokenizer.FUnicodeRangesAllowed;
  Stream.FTokenizer.FUnicodeRangesAllowed := Allowed;
  Stream.RetokenizeLookAhead;
end;

procedure TCSSParserTokenStream.TEnableUnicodeRanges.Leave;
begin
  if FStream = nil then Exit;
  FStream.FTokenizer.FUnicodeRangesAllowed := FOld;
  FStream.RetokenizeLookAhead;
  FStream := nil;
end;

class operator TCSSParserSavePoint.Initialize(var P: TCSSParserSavePoint);
begin
  P.FStream := nil;
end;

class operator TCSSParserSavePoint.Finalize(var P: TCSSParserSavePoint);
begin
  P.Leave;
end;

procedure TCSSParserSavePoint.Enter(var Stream: TCSSParserTokenStream);
begin
  Leave;
  FStream := @Stream;
  FState := Stream.Save;
end;

procedure TCSSParserSavePoint.Release;
begin
  FStream := nil;
end;

procedure TCSSParserSavePoint.Leave;
begin
  if FStream = nil then Exit;
  FStream.Restore(FState);
  FStream := nil;
end;

end.
