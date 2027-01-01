{ blink.html_tokenizer - cuts HTML into tokens. Ported from core/html/parser/
  html_token.h, html_tokenizer.h, .cc and input_stream_preprocessor.h of Blink,
  Chromium 150.0.7871.323. Copyright (C) 2008, 2013 Apple Inc., 2009 Torch
  Mobile, Inc. and 2010 Google, Inc.; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/blink-apple.txt.

  What is different here:

  - The original jumps from one state to the next with goto. Here Step does what
    there is to do in one state, for one character or a few; AdvanceTo and the
    others say what comes next, and NextToken repeats it until there is a token
    or no more input.
  - The states for the end of a text differ only in where they go back to:
    BeginPossibleEndTag and ContinuePossibleEndTag.
  - The places of attributes in the source are not kept, and errors in the
    source are not reported. }
unit blink.html_tokenizer;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses blink.vector, blink.atomic_string, blink.qualified_name, blink.literal_buffer, blink.segmented_string;

type
  THTMLTokenType = (kUninitialized, kDOCTYPE, kStartTag, kEndTag, kComment, kCharacter, kEndOfFile,
    kProcessingInstruction);

  THTMLToken = class
  public type
    TAttribute = record
      Name, Value: TLiteralBuffer;
    end;
    PAttribute = ^TAttribute;
  private
    FType: THTMLTokenType;
    { the name of a tag or document type, or the text }
    FData: TLiteralBuffer;
    { these keep their memory, so there may be more of them than are used }
    FAttributes: array of TAttribute;
    FAttributeCount: LongInt;
    FForceQuirks, FSelfClosing, FHasEntity, FHasPublicIdentifier, FHasSystemIdentifier: Boolean;
    FPublicIdentifier, FSystemIdentifier, FProcessingInstructionTarget: TLiteralBuffer;
    function GetData: PLiteralBuffer; inline;
    function GetAttribute(Index: LongInt): PAttribute; inline;
    function GetTarget: PLiteralBuffer; inline;
    function GetPublicIdentifier: UnicodeString;
    function GetSystemIdentifier: UnicodeString;
  public
    procedure Clear;
    procedure MakeEndOfFile;
    procedure AppendToName(C: WideChar); inline;
    procedure BeginDOCTYPE; overload;
    procedure BeginDOCTYPE(C: WideChar); overload;
    procedure SetForceQuirks;
    procedure SetPublicIdentifierToEmptyString;
    procedure SetSystemIdentifierToEmptyString;
    procedure AppendToPublicIdentifier(C: WideChar);
    procedure AppendToSystemIdentifier(C: WideChar);
    procedure SetSelfClosing;
    procedure BeginStartTag(C: WideChar);
    procedure BeginEndTag(C: WideChar); overload;
    procedure BeginEndTag(const Name: TLiteralBuffer); overload;
    procedure AddNewAttribute(C: WideChar);
    procedure AppendToAttributeName(C: WideChar); inline;
    procedure AppendToAttributeValue(C: WideChar); inline;
    procedure EnsureIsCharacterToken; inline;
    procedure AppendToCharacter(C: WideChar); overload; inline;
    procedure AppendToCharacter(const Text: TLiteralBuffer); overload;
    procedure SetHasEntity;
    procedure BeginComment;
    procedure AppendToComment(C: WideChar); inline;
    procedure BeginProcessingInstruction;
    procedure AppendToProcessingInstructionTarget(C: WideChar);
    procedure AppendToProcessingInstructionData(C: WideChar);
    function ProcessingInstructionTargetIs(const Name: UnicodeString): Boolean;
    property TokenType: THTMLTokenType read FType;
    property Data: PLiteralBuffer read GetData;
    property AttributeCount: LongInt read FAttributeCount;
    property Attributes[Index: LongInt]: PAttribute read GetAttribute;
    property ForceQuirks: Boolean read FForceQuirks;
    { an identifier may be there and empty, which is not the same as not there }
    property HasPublicIdentifier: Boolean read FHasPublicIdentifier;
    property HasSystemIdentifier: Boolean read FHasSystemIdentifier;
    property PublicIdentifier: UnicodeString read GetPublicIdentifier;
    property SystemIdentifier: UnicodeString read GetSystemIdentifier;
    property SelfClosing: Boolean read FSelfClosing;
    property HasEntity: Boolean read FHasEntity;
    property ProcessingInstructionTarget: PLiteralBuffer read GetTarget;
  end;

  THTMLParserOptions = record
    { do scripts run? Then what is in noscript is text }
    ScriptingFlag: Boolean;
    { may templates declare shadow trees? }
    ReadsShadowRoots: Boolean;
  end;

  THTMLTokenizerState = (
    kDataState, kCharacterReferenceInDataState, kRCDATAState, kCharacterReferenceInRCDATAState, kRAWTEXTState,
    kScriptDataState, kPLAINTEXTState, kTagOpenState, kEndTagOpenState, kTagNameState,
    kRCDATALessThanSignState, kRCDATAEndTagOpenState, kRCDATAEndTagNameState, kRAWTEXTLessThanSignState,
    kRAWTEXTEndTagOpenState, kRAWTEXTEndTagNameState, kScriptDataLessThanSignState,
    kScriptDataEndTagOpenState, kScriptDataEndTagNameState, kScriptDataEscapeStartState,
    kScriptDataEscapeStartDashState, kScriptDataEscapedState, kScriptDataEscapedDashState,
    kScriptDataEscapedDashDashState, kScriptDataEscapedLessThanSignState, kScriptDataEscapedEndTagOpenState,
    kScriptDataEscapedEndTagNameState, kScriptDataDoubleEscapeStartState, kScriptDataDoubleEscapedState,
    kScriptDataDoubleEscapedDashState, kScriptDataDoubleEscapedDashDashState,
    kScriptDataDoubleEscapedLessThanSignState, kScriptDataDoubleEscapeEndState, kBeforeAttributeNameState,
    kAttributeNameState, kAfterAttributeNameState, kBeforeAttributeValueState,
    kAttributeValueDoubleQuotedState, kAttributeValueSingleQuotedState, kAttributeValueUnquotedState,
    kCharacterReferenceInAttributeValueState, kAfterAttributeValueQuotedState, kSelfClosingStartTagState,
    kProcessingInstructionOpenState, kProcessingInstructionTargetState,
    kAfterProcessingInstructionTargetState, kProcessingInstructionDataState,
    kProcessingInstructionQuestionableState, kBogusCommentState, kContinueBogusCommentState,
    kMarkupDeclarationOpenState, kCommentStartState, kCommentStartDashState, kCommentState,
    kCommentEndDashState, kCommentEndState, kCommentEndBangState, kDOCTYPEState, kBeforeDOCTYPENameState,
    kDOCTYPENameState, kAfterDOCTYPENameState, kAfterDOCTYPEPublicKeywordState,
    kBeforeDOCTYPEPublicIdentifierState, kDOCTYPEPublicIdentifierDoubleQuotedState,
    kDOCTYPEPublicIdentifierSingleQuotedState, kAfterDOCTYPEPublicIdentifierState,
    kBetweenDOCTYPEPublicAndSystemIdentifiersState, kAfterDOCTYPESystemKeywordState,
    kBeforeDOCTYPESystemIdentifierState, kDOCTYPESystemIdentifierDoubleQuotedState,
    kDOCTYPESystemIdentifierSingleQuotedState, kAfterDOCTYPESystemIdentifierState, kBogusDOCTYPEState,
    kCDATASectionState, kCDATASectionBracketState, kCDATASectionEndState);

  THTMLTokenizer = class
  private
    FToken: THTMLToken;
    FState: THTMLTokenizerState;
    FForceNullCharacterReplacement: Boolean;
    FShouldAllowCDATA: Boolean;
    FAdditionalAllowedCharacter: WideChar;
    FSkipNextNewLine: Boolean;
    FAppropriateEndTagName, FTemporaryBuffer, FBufferedEndTagName: TLiteralBuffer;
    FOptions: THTMLParserOptions;
    { while in NextToken: the input, its next character, and how it ends }
    FSource: PSegmentedString;
    FCc: WideChar;
    FStopped, FHaveToken: Boolean;
    { what InputStreamPreprocessor does in the original: these put the next
      character into FCc, and are False if there is none }
    function ProcessNextInputCharacter: Boolean; inline;
    function ProcessNextInputSpecialCharacter: Boolean;
    function Advance: Boolean; inline;
    function AdvancePastNonNewline: Boolean; inline;
    function AdvancePastCarriageReturn: Boolean;
    function ProcessNullCharacter: Boolean;
    function ShouldTreatNullAsEndOfFileMarker: Boolean;
    function ShouldSkipNullCharacters: Boolean; inline;
    { how a state ends }
    procedure Stop(HaveToken: Boolean); inline;
    procedure AdvanceTo(State: THTMLTokenizerState); inline;
    procedure AdvancePastNonNewlineTo(State: THTMLTokenizerState); inline;
    procedure ReconsumeIn(State: THTMLTokenizerState); inline;
    { the input has gone on already }
    procedure SwitchTo(State: THTMLTokenizerState);
    procedure SkipCharacters(Count: LongInt);
    function SkipWhitespaces: Boolean;
    function ProcessEntity: Boolean;
    procedure BeginPossibleEndTag(NameState, TextState: THTMLTokenizerState);
    procedure ContinuePossibleEndTag(TextState: THTMLTokenizerState);
    procedure FlushBufferedEndTag;
    procedure FlushEndTagTo(State: THTMLTokenizerState);
    procedure BufferCharacter(C: WideChar); inline;
    function TemporaryBufferIs(const Text: UnicodeString): Boolean;
    { these make a token of what there is }
    procedure SaveEndTagNameIfNeeded;
    function EmitAndResumeInDataState: Boolean;
    function EmitAndReconsumeInDataState: Boolean;
    function EmitProcessingInstruction: Boolean;
    function EmitEndOfFile: Boolean;
    function EmitData: Boolean;
    function EmitPLAINTEXT: Boolean;
    function HaveBufferedCharacterToken: Boolean; inline;
    procedure Step;
  public
    constructor Create(const Options: THTMLParserOptions);
    destructor Destroy; override;
    procedure Reset;
    { the next token, or nil if there is not enough input. It is good until
      ClearToken, which must be called before the next one }
    function NextToken(var Source: TSegmentedString): THTMLToken;
    procedure ClearToken;
    { sets the state that follows the start tag of such an element }
    procedure UpdateStateFor(Tag: THTMLTag);
    property State: THTMLTokenizerState read FState write FState;
    property ForceNullCharacterReplacement: Boolean read FForceNullCharacterReplacement
      write FForceNullCharacterReplacement;
    property ShouldAllowCDATA: Boolean read FShouldAllowCDATA write FShouldAllowCDATA;
  end;

implementation

uses blink.string_functions, blink.html_entity_parser;

const
  { Behind the last character of the page stands a zero, which can be told from a zero in the text since nothing follows
    it. }
  kEndOfFileMarker = #0;

type
  { the kinds of characters that stop a loop }
  TScanFlags = set of (kNullCharacter, kNewlineOrCarriageReturn, kWhitespaceNotNewline, kAmpersand, kOpenTag,
    kSlashAndCloseTag, kEqual, kQuotes);

const
  kWhitespace = [kWhitespaceNotNewline, kNewlineOrCarriageReturn];
  kCharacterTokenSpecial = [kNullCharacter, kNewlineOrCarriageReturn, kAmpersand, kOpenTag];
  kNullOrNewline = [kNullCharacter, kNewlineOrCarriageReturn];
  kRCDATASpecial = [kNullCharacter, kAmpersand, kOpenTag];
  kTagNameSpecial = kWhitespace + [kSlashAndCloseTag, kNullCharacter];
  kAttributeNameSpecial = kWhitespace + [kSlashAndCloseTag, kNullCharacter, kEqual, kOpenTag, kQuotes];

var
  { Looking a character up here is faster than comparing it with each of the special ones. }
  CharacterScanFlags: array[#0..#127] of TScanFlags;

procedure MakeCharacterScanFlags;
begin
  CharacterScanFlags[#0] := [kNullCharacter];
  CharacterScanFlags[#10] := [kNewlineOrCarriageReturn];
  CharacterScanFlags[#13] := [kNewlineOrCarriageReturn];
  CharacterScanFlags[' '] := [kWhitespaceNotNewline];
  CharacterScanFlags[#9] := [kWhitespaceNotNewline];
  CharacterScanFlags[#12] := [kWhitespaceNotNewline];
  CharacterScanFlags['&'] := [kAmpersand];
  CharacterScanFlags['<'] := [kOpenTag];
  CharacterScanFlags['/'] := [kSlashAndCloseTag];
  CharacterScanFlags['>'] := [kSlashAndCloseTag];
  CharacterScanFlags['='] := [kEqual];
  CharacterScanFlags['"'] := [kQuotes];
  CharacterScanFlags[''''] := [kQuotes];
end;

{ Is C one of these kinds? }
function CheckScanFlag(C: WideChar; Flags: TScanFlags): Boolean; inline;
begin
  Result := (Ord(C) < 128) and (CharacterScanFlags[AnsiChar(Ord(C))] * Flags <> []);
end;

{ --- THTMLToken --- }

function THTMLToken.GetData: PLiteralBuffer;
begin
  Result := @FData;
end;

function THTMLToken.GetTarget: PLiteralBuffer;
begin
  Result := @FProcessingInstructionTarget;
end;

function THTMLToken.GetAttribute(Index: LongInt): PAttribute;
begin
  Result := @FAttributes[Index];
end;

function THTMLToken.GetPublicIdentifier: UnicodeString;
begin
  Result := FPublicIdentifier.AsString;
end;

function THTMLToken.GetSystemIdentifier: UnicodeString;
begin
  Result := FSystemIdentifier.AsString;
end;

{ Tokens are used again and again, with the memory they already have. }
procedure THTMLToken.Clear;
begin
  FType := kUninitialized;
  FHasEntity := False;
  FSelfClosing := False;
  FData.Clear;
  FProcessingInstructionTarget.Clear;
  FAttributeCount := 0;
end;

procedure THTMLToken.MakeEndOfFile;
begin
  FType := kEndOfFile;
end;

procedure THTMLToken.AppendToName(C: WideChar);
begin
  FData.AddChar(C);
end;

{ A doctype. ForceQuirks is set if it is broken, and then the page is laid out as for old browsers. }
procedure THTMLToken.BeginDOCTYPE;
begin
  FType := kDOCTYPE;
  FForceQuirks := False;
  FHasPublicIdentifier := False;
  FHasSystemIdentifier := False;
  FPublicIdentifier.Clear;
  FSystemIdentifier.Clear;
end;

procedure THTMLToken.BeginDOCTYPE(C: WideChar);
begin
  BeginDOCTYPE;
  FData.AddChar(C);
end;

procedure THTMLToken.SetForceQuirks;
begin
  FForceQuirks := True;
end;

procedure THTMLToken.SetPublicIdentifierToEmptyString;
begin
  FHasPublicIdentifier := True;
  FPublicIdentifier.Clear;
end;

procedure THTMLToken.SetSystemIdentifierToEmptyString;
begin
  FHasSystemIdentifier := True;
  FSystemIdentifier.Clear;
end;

procedure THTMLToken.AppendToPublicIdentifier(C: WideChar);
begin
  FPublicIdentifier.AddChar(C);
end;

procedure THTMLToken.AppendToSystemIdentifier(C: WideChar);
begin
  FSystemIdentifier.AddChar(C);
end;

procedure THTMLToken.SetSelfClosing;
begin
  FSelfClosing := True;
end;

procedure THTMLToken.BeginStartTag(C: WideChar);
begin
  FType := kStartTag;
  FData.AddChar(C);
end;

procedure THTMLToken.BeginEndTag(C: WideChar);
begin
  FType := kEndTag;
  FData.AddChar(C);
end;

procedure THTMLToken.BeginEndTag(const Name: TLiteralBuffer);
begin
  FType := kEndTag;
  FData.Append(Name);
end;

procedure THTMLToken.AddNewAttribute(C: WideChar);
begin
  if FAttributeCount = Length(FAttributes) then SetLength(FAttributes, FAttributeCount * 2 + 8);
  Inc(FAttributeCount);
  with FAttributes[FAttributeCount - 1] do
  begin
    Name.Clear;
    Value.Clear;
    Name.AddChar(C);
  end;
end;

procedure THTMLToken.AppendToAttributeName(C: WideChar);
begin
  FAttributes[FAttributeCount - 1].Name.AddChar(C);
end;

procedure THTMLToken.AppendToAttributeValue(C: WideChar);
begin
  FAttributes[FAttributeCount - 1].Value.AddChar(C);
end;

procedure THTMLToken.EnsureIsCharacterToken;
begin
  FType := kCharacter;
end;

procedure THTMLToken.AppendToCharacter(C: WideChar);
begin
  FData.AddChar(C);
end;

procedure THTMLToken.AppendToCharacter(const Text: TLiteralBuffer);
begin
  FData.Append(Text);
end;

procedure THTMLToken.SetHasEntity;
begin
  FHasEntity := True;
end;

procedure THTMLToken.BeginComment;
begin
  FType := kComment;
end;

procedure THTMLToken.AppendToComment(C: WideChar);
begin
  FData.AddChar(C);
end;

procedure THTMLToken.BeginProcessingInstruction;
begin
  FType := kProcessingInstruction;
  FProcessingInstructionTarget.Clear;
end;

procedure THTMLToken.AppendToProcessingInstructionTarget(C: WideChar);
begin
  FProcessingInstructionTarget.AddChar(C);
end;

procedure THTMLToken.AppendToProcessingInstructionData(C: WideChar);
begin
  FData.AddChar(C);
end;

function THTMLToken.ProcessingInstructionTargetIs(const Name: UnicodeString): Boolean;
begin
  Result := EqualIgnoringAsciiCase(FProcessingInstructionTarget.AsString, Name);
end;

{ --- THTMLTokenizer: the input --- }

{ Is this zero the end of the page? }
function THTMLTokenizer.ShouldTreatNullAsEndOfFileMarker: Boolean;
begin
  Result := FSource^.IsClosed and (FSource^.Length = 1);
end;

{ Zeros in normal text just vanish, anywhere else they become the replacement character. }
function THTMLTokenizer.ShouldSkipNullCharacters: Boolean;
begin
  Result := not FForceNullCharacterReplacement and (FState in [kDataState, kRCDATAState, kRAWTEXTState]);
end;

{ Makes FCc into what the states want to see: every line ends with a line feed only. False if there is no more input for
  now. Characters above 13 need no work, and that is nearly all. }
function THTMLTokenizer.ProcessNextInputCharacter: Boolean;
begin
  if FCc > #13 then
  begin
    FSkipNextNewLine := False;
    Result := True;
  end
  else Result := ProcessNextInputSpecialCharacter;
end;

function THTMLTokenizer.ProcessNextInputSpecialCharacter: Boolean;
begin
  while True do
  begin
    if FSource^.IsEmpty then Exit(False);
    if (FCc = #10) and FSkipNextNewLine then
    begin
      FSkipNextNewLine := False;
      FCc := FSource^.AdvancePastNewlineAndUpdateLineNumber;
      if FSource^.IsEmpty then Exit(False);
    end;
    { A carriage return and a line feed count as one line feed. }
    FSkipNextNewLine := FCc = #13;
    if FCc = #13 then FCc := #10
    else if (FCc = #0) and not ShouldTreatNullAsEndOfFileMarker then
    begin
      if ShouldSkipNullCharacters then
      begin
        FCc := FSource^.AdvancePastNonNewline;
        Continue;
      end;
      FCc := kReplacementCharacter;
    end;
    Exit(True);
  end;
end;

{ Goes on to the next character. }
function THTMLTokenizer.Advance: Boolean;
begin
  FCc := FSource^.AdvanceAndUpdateLineNumber;
  Result := ProcessNextInputCharacter;
end;

{ The same if this one is known not to be a line feed, so that lines need not be counted. }
function THTMLTokenizer.AdvancePastNonNewline: Boolean;
begin
  FCc := FSource^.AdvancePastNonNewline;
  Result := ProcessNextInputCharacter;
end;

{ Reads a carriage return with the line feed that may follow. If the input ends in between, FSkipNextNewLine remembers
  it. }
function THTMLTokenizer.AdvancePastCarriageReturn: Boolean;
begin
  FCc := FSource^.AdvancePastNonNewline;
  if FSource^.IsEmpty then
  begin
    FSkipNextNewLine := True;
    Exit(False);
  end;
  if FCc = #10 then
  begin
    FCc := FSource^.AdvancePastNewlineAndUpdateLineNumber;
    if FSource^.IsEmpty then Exit(False);
  end;
  Result := True;
end;

function THTMLTokenizer.ProcessNullCharacter: Boolean;
begin
  while FCc = #0 do
  begin
    if FSource^.IsEmpty then Exit(False);
    if ShouldTreatNullAsEndOfFileMarker then Exit(True);
    if ShouldSkipNullCharacters then FCc := FSource^.AdvancePastNonNewline
    else FCc := kReplacementCharacter;
  end;
  Result := True;
end;

{ --- THTMLTokenizer: how a state ends --- }

{ Ends NextToken, with a token or without one. }
procedure THTMLTokenizer.Stop(HaveToken: Boolean);
begin
  FStopped := True;
  FHaveToken := HaveToken;
end;

{ Goes to another state with the next character. If there is none, the text so far is handed out. }
procedure THTMLTokenizer.AdvanceTo(State: THTMLTokenizerState);
begin
  FState := State;
  if not Advance then Stop(HaveBufferedCharacterToken);
end;

procedure THTMLTokenizer.AdvancePastNonNewlineTo(State: THTMLTokenizerState);
begin
  FState := State;
  if not AdvancePastNonNewline then Stop(HaveBufferedCharacterToken);
end;

{ Goes to another state with the same character. }
procedure THTMLTokenizer.ReconsumeIn(State: THTMLTokenizerState);
begin
  FState := State;
end;

{ Goes to another state when the input already stands at the next character. }
procedure THTMLTokenizer.SwitchTo(State: THTMLTokenizerState);
begin
  FState := State;
  FCc := FSource^.CurrentChar;
  if FSource^.IsEmpty or not ProcessNextInputCharacter then Stop(HaveBufferedCharacterToken);
end;

procedure THTMLTokenizer.SkipCharacters(Count: LongInt);
var I: LongInt;
begin
  for I := 1 to Count do FSource^.Advance;
end;

function THTMLTokenizer.SkipWhitespaces: Boolean;
begin
  if not CheckScanFlag(FCc, kWhitespace) then Exit(True);
  FCc := FSource^.CurrentChar;
  while True do
  begin
    while CheckScanFlag(FCc, [kWhitespaceNotNewline]) do FCc := FSource^.AdvancePastNonNewline;
    case FCc of
      #10: FCc := FSource^.AdvancePastNewlineAndUpdateLineNumber;
      #13: if not AdvancePastCarriageReturn then Exit(False);
      #0:
        begin
          if not ProcessNullCharacter then Exit(False);
          if FCc = kEndOfFileMarker then Exit(True);
        end;
    else
      Exit(True);
    end;
  end;
end;

{ Reads an entity such as &amp; into the text. What turns out to be none stays an ampersand. False if more has to arrive
  first. }
function THTMLTokenizer.ProcessEntity: Boolean;
var NotEnoughCharacters: Boolean; DecodedEntity: TDecodedHTMLEntity; I: LongInt;
begin
  if ConsumeHTMLEntity(FSource^, DecodedEntity, NotEnoughCharacters) then
  begin
    FToken.SetHasEntity;
    for I := 0 to DecodedEntity.Length - 1 do BufferCharacter(DecodedEntity.Data[I]);
  end
  else
  begin
    if NotEnoughCharacters then Exit(False);
    BufferCharacter('&');
  end;
  Result := True;
end;

{ --- THTMLTokenizer: what may be the end tag of a text --- }

{ After </ in the text of a script or a style sheet. Only the end tag of that very element counts there, so the name is
  collected apart until it is known. }
procedure THTMLTokenizer.BeginPossibleEndTag(NameState, TextState: THTMLTokenizerState);
begin
  if IsAsciiAlpha(FCc) then
  begin
    FTemporaryBuffer.AddChar(FCc);
    FBufferedEndTagName.AddChar(ToAsciiLower(FCc));
    AdvancePastNonNewlineTo(NameState);
  end
  else
  begin
    BufferCharacter('<');
    BufferCharacter('/');
    ReconsumeIn(TextState);
  end;
end;

{ Collects the name. If it is another one, everything read so far was text after all. }
procedure THTMLTokenizer.ContinuePossibleEndTag(TextState: THTMLTokenizerState);
begin
  if IsAsciiAlpha(FCc) then
  begin
    FTemporaryBuffer.AddChar(FCc);
    FBufferedEndTagName.AddChar(ToAsciiLower(FCc));
    AdvancePastNonNewlineTo(FState);
    Exit;
  end;
  if FBufferedEndTagName.Equals(FAppropriateEndTagName) then
  begin
    if IsHTMLSpace(FCc) then
    begin
      FTemporaryBuffer.AddChar(FCc);
      FlushEndTagTo(kBeforeAttributeNameState);
      Exit;
    end;
    if FCc = '/' then
    begin
      FTemporaryBuffer.AddChar(FCc);
      FlushEndTagTo(kSelfClosingStartTagState);
      Exit;
    end;
    if FCc = '>' then
    begin
      FTemporaryBuffer.AddChar(FCc);
      FlushEndTagTo(kDataState);
      Exit;
    end;
  end;
  BufferCharacter('<');
  BufferCharacter('/');
  FToken.AppendToCharacter(FTemporaryBuffer);
  FBufferedEndTagName.Clear;
  FTemporaryBuffer.Clear;
  ReconsumeIn(TextState);
end;

{ Makes the token of the end tag that was collected. }
procedure THTMLTokenizer.FlushBufferedEndTag;
begin
  FToken.BeginEndTag(FBufferedEndTagName);
  FBufferedEndTagName.Clear;
  FAppropriateEndTagName.Clear;
  FTemporaryBuffer.Clear;
end;

{ if there is text it goes first, and the end tag comes with the next call }
procedure THTMLTokenizer.FlushEndTagTo(State: THTMLTokenizerState);
begin
  FState := State;
  FSource^.AdvanceAndUpdateLineNumber;
  if HaveBufferedCharacterToken then
  begin
    Stop(True);
    Exit;
  end;
  FlushBufferedEndTag;
  if State = kDataState then Stop(True) else SwitchTo(State);
end;

{ --- THTMLTokenizer: the tokens --- }

procedure THTMLTokenizer.BufferCharacter(C: WideChar);
begin
  FToken.EnsureIsCharacterToken;
  FToken.AppendToCharacter(C);
end;

function THTMLTokenizer.TemporaryBufferIs(const Text: UnicodeString): Boolean;
begin
  Result := FTemporaryBuffer.AsString = Text;
end;

function THTMLTokenizer.HaveBufferedCharacterToken: Boolean;
begin
  Result := FToken.TokenType = kCharacter;
end;

{ Remembers which start tag was the last. Its name is what ends a script or the like. }
procedure THTMLTokenizer.SaveEndTagNameIfNeeded;
begin
  if FToken.TokenType = kStartTag then FAppropriateEndTagName := FToken.Data^;
end;

{ A tag ends with this character. }
function THTMLTokenizer.EmitAndResumeInDataState: Boolean;
begin
  SaveEndTagNameIfNeeded;
  FState := kDataState;
  FSource^.AdvancePastNonNewline;
  Result := True;
end;

{ A token ends before this character. }
function THTMLTokenizer.EmitAndReconsumeInDataState: Boolean;
begin
  SaveEndTagNameIfNeeded;
  FState := kDataState;
  Result := True;
end;

function THTMLTokenizer.EmitProcessingInstruction: Boolean;
begin
  FTemporaryBuffer.Clear;
  FState := kDataState;
  FSource^.AdvancePastNonNewline;
  Result := True;
end;

{ Text that is left goes first, and the end comes with the next call. }
function THTMLTokenizer.EmitEndOfFile: Boolean;
begin
  if HaveBufferedCharacterToken then Exit(True);
  FState := kDataState;
  FSource^.AdvanceAndUpdateLineNumber;
  FToken.Clear;
  FToken.MakeEndOfFile;
  Result := True;
end;

{ a run of text, quickly }
function THTMLTokenizer.EmitData: Boolean;
begin
  FToken.EnsureIsCharacterToken;
  { FCc may be the line feed that stands for a carriage return }
  if FCc = #10 then FCc := FSource^.CurrentChar;
  while True do
  begin
    while not CheckScanFlag(FCc, kCharacterTokenSpecial) do
    begin
      FToken.AppendToCharacter(FCc);
      FCc := FSource^.AdvancePastNonNewline;
    end;
    case FCc of
      '&':
        begin
          FState := kCharacterReferenceInDataState;
          FSource^.Advance;
          if not ProcessEntity then Exit(True);
          FState := kDataState;
          if FSource^.IsEmpty then Exit(True);
          FCc := FSource^.CurrentChar;
        end;
      #10:
        begin
          FToken.AppendToCharacter(FCc);
          FCc := FSource^.AdvancePastNewlineAndUpdateLineNumber;
        end;
      #13:
        begin
          FToken.AppendToCharacter(#10);
          if not AdvancePastCarriageReturn then Exit(True);
        end;
      '<': Exit(True);
      #0:
        begin
          if not ProcessNullCharacter then Exit(True);
          if FCc = kEndOfFileMarker then Exit(EmitEndOfFile);
        end;
    end;
  end;
end;

{ After <plaintext> nothing is a tag any more, to the end of the page. }
function THTMLTokenizer.EmitPLAINTEXT: Boolean;
begin
  FToken.EnsureIsCharacterToken;
  if FCc = #10 then FCc := FSource^.CurrentChar;
  while True do
  begin
    while not CheckScanFlag(FCc, kNullOrNewline) do
    begin
      FToken.AppendToCharacter(FCc);
      FCc := FSource^.AdvancePastNonNewline;
    end;
    case FCc of
      #10:
        begin
          FToken.AppendToCharacter(FCc);
          FCc := FSource^.AdvancePastNewlineAndUpdateLineNumber;
        end;
      #13:
        begin
          FToken.AppendToCharacter(#10);
          if not AdvancePastCarriageReturn then Exit(True);
        end;
      #0:
        begin
          if not ProcessNullCharacter then Exit(True);
          if FCc = kEndOfFileMarker then Exit(EmitEndOfFile);
        end;
    end;
  end;
end;

{ --- THTMLTokenizer --- }

constructor THTMLTokenizer.Create(const Options: THTMLParserOptions);
begin
  FOptions := Options;
  FToken := THTMLToken.Create;
  Reset;
end;

destructor THTMLTokenizer.Destroy;
begin
  FToken.Free;
  inherited Destroy;
end;

procedure THTMLTokenizer.Reset;
begin
  FToken.Clear;
  FState := kDataState;
  FForceNullCharacterReplacement := False;
  FShouldAllowCDATA := False;
  FAdditionalAllowedCharacter := #0;
end;

procedure THTMLTokenizer.ClearToken;
begin
  FToken.Clear;
end;

{ The next token, or nil if more input has to arrive. The same object is returned each time. }
function THTMLTokenizer.NextToken(var Source: TSegmentedString): THTMLToken;
begin
  if not FBufferedEndTagName.IsEmpty and not (FState in [kRCDATAEndTagOpenState, kRCDATAEndTagNameState,
     kRAWTEXTEndTagOpenState, kRAWTEXTEndTagNameState, kScriptDataEndTagOpenState, kScriptDataEndTagNameState,
     kScriptDataEscapedEndTagOpenState, kScriptDataEscapedEndTagNameState]) then
  begin
    FlushBufferedEndTag;
    if FState = kDataState then Exit(FToken);
  end;
  FSource := @Source;
  FStopped := False;
  SwitchTo(FState);
  while not FStopped do Step;
  if FHaveToken then Result := FToken else Result := nil;
end;

{ In these elements what looks like a tag is text. RCDATA still has entities, RAWTEXT has not even those. }
procedure THTMLTokenizer.UpdateStateFor(Tag: THTMLTag);
begin
  case Tag of
    kTextareaTag, kTitleTag: FState := kRCDATAState;
    kPlaintextTag: FState := kPLAINTEXTState;
    kScriptTag: FState := kScriptDataState;
    kStyleTag, kIFrameTag, kXmpTag, kNoembedTag, kNoframesTag: FState := kRAWTEXTState;
    kNoscriptTag: if FOptions.ScriptingFlag then FState := kRAWTEXTState;
  end;
end;

{ One step of the machine. The states and their names are those of the HTML specification, and so is the order within
  each. }
procedure THTMLTokenizer.Step;
var Success, NotEnoughCharacters: Boolean; DecodedEntity: TDecodedHTMLEntity; I: LongInt; Ahead: TLookAheadResult;
begin
  case FState of
    kDataState:
      if FCc = '&' then AdvancePastNonNewlineTo(kCharacterReferenceInDataState)
      else if FCc = '<' then
      begin
        if HaveBufferedCharacterToken then
        begin
          Stop(True);
          Exit;
        end;
        AdvancePastNonNewlineTo(kTagOpenState);
      end
      else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
      else Stop(EmitData);
    kCharacterReferenceInDataState:
      begin
        if not ProcessEntity then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        SwitchTo(kDataState);
      end;
    kRCDATAState:
      begin
        while not CheckScanFlag(FCc, kRCDATASpecial) do
        begin
          BufferCharacter(FCc);
          if not Advance then
          begin
            Stop(HaveBufferedCharacterToken);
            Exit;
          end;
        end;
        if FCc = '&' then AdvancePastNonNewlineTo(kCharacterReferenceInRCDATAState)
        else if FCc = '<' then AdvancePastNonNewlineTo(kRCDATALessThanSignState)
        else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile);
      end;
    kCharacterReferenceInRCDATAState:
      begin
        if not ProcessEntity then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        SwitchTo(kRCDATAState);
      end;
    kRAWTEXTState:
      if FCc = '<' then AdvancePastNonNewlineTo(kRAWTEXTLessThanSignState)
      else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kRAWTEXTState);
      end;
    kScriptDataState:
      if FCc = '<' then AdvancePastNonNewlineTo(kScriptDataLessThanSignState)
      else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kScriptDataState);
      end;
    kPLAINTEXTState:
      begin
        if FCc = kEndOfFileMarker then Stop(EmitEndOfFile) else Stop(EmitPLAINTEXT);
      end;
    kTagOpenState:
      if IsAsciiAlpha(FCc) then
      begin
        FToken.BeginStartTag(ToAsciiLower(FCc));
        AdvancePastNonNewlineTo(kTagNameState);
      end
      else if FCc = '!' then AdvancePastNonNewlineTo(kMarkupDeclarationOpenState)
      else if FCc = '/' then AdvancePastNonNewlineTo(kEndTagOpenState)
      else if FCc = '?' then AdvancePastNonNewlineTo(kProcessingInstructionOpenState)
      else
      begin
        BufferCharacter('<');
        ReconsumeIn(kDataState);
      end;
    kEndTagOpenState:
      if IsAsciiAlpha(FCc) then
      begin
        FToken.BeginEndTag(ToAsciiLower(FCc));
        FAppropriateEndTagName.Clear;
        AdvancePastNonNewlineTo(kTagNameState);
      end
      else if FCc = '>' then AdvancePastNonNewlineTo(kDataState)
      else if FCc = kEndOfFileMarker then
      begin
        BufferCharacter('<');
        BufferCharacter('/');
        ReconsumeIn(kDataState);
      end
      else ReconsumeIn(kBogusCommentState);
    kTagNameState:
      begin
        while not CheckScanFlag(FCc, kTagNameSpecial) do
        begin
          FToken.AppendToName(ToAsciiLower(FCc));
          if not AdvancePastNonNewline then
          begin
            Stop(HaveBufferedCharacterToken);
            Exit;
          end;
        end;
        if FCc = '/' then AdvancePastNonNewlineTo(kSelfClosingStartTagState)
        else if FCc = '>' then Stop(EmitAndResumeInDataState)
        else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
        else AdvanceTo(kBeforeAttributeNameState);
      end;
    kRCDATALessThanSignState:
      if FCc = '/' then
      begin
        FTemporaryBuffer.Clear;
        AdvancePastNonNewlineTo(kRCDATAEndTagOpenState);
      end
      else
      begin
        BufferCharacter('<');
        ReconsumeIn(kRCDATAState);
      end;
    kRAWTEXTLessThanSignState:
      if FCc = '/' then
      begin
        FTemporaryBuffer.Clear;
        AdvancePastNonNewlineTo(kRAWTEXTEndTagOpenState);
      end
      else
      begin
        BufferCharacter('<');
        ReconsumeIn(kRAWTEXTState);
      end;
    kScriptDataLessThanSignState:
      if FCc = '/' then
      begin
        FTemporaryBuffer.Clear;
        AdvancePastNonNewlineTo(kScriptDataEndTagOpenState);
      end
      else if FCc = '!' then
      begin
        BufferCharacter('<');
        BufferCharacter('!');
        AdvancePastNonNewlineTo(kScriptDataEscapeStartState);
      end
      else
      begin
        BufferCharacter('<');
        ReconsumeIn(kScriptDataState);
      end;
    { Old pages put their scripts into comments, <!-- and -->. In such a comment, a <script> within the script needs its
      own </script>. That is what the escaped and the double escaped states are for. }
    kScriptDataEscapeStartState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataEscapeStartDashState);
      end
      else ReconsumeIn(kScriptDataState);
    kScriptDataEscapeStartDashState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataEscapedDashDashState);
      end
      else ReconsumeIn(kScriptDataState);
    kScriptDataEscapedState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataEscapedDashState);
      end
      else if FCc = '<' then AdvancePastNonNewlineTo(kScriptDataEscapedLessThanSignState)
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kScriptDataEscapedState);
      end;
    kScriptDataEscapedDashState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataEscapedDashDashState);
      end
      else if FCc = '<' then AdvancePastNonNewlineTo(kScriptDataEscapedLessThanSignState)
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kScriptDataEscapedState);
      end;
    kScriptDataEscapedDashDashState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataEscapedDashDashState);
      end
      else if FCc = '<' then AdvancePastNonNewlineTo(kScriptDataEscapedLessThanSignState)
      else if FCc = '>' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataState);
      end
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kScriptDataEscapedState);
      end;
    kScriptDataEscapedLessThanSignState:
      if FCc = '/' then
      begin
        FTemporaryBuffer.Clear;
        AdvancePastNonNewlineTo(kScriptDataEscapedEndTagOpenState);
      end
      else if IsAsciiAlpha(FCc) then
      begin
        BufferCharacter('<');
        BufferCharacter(FCc);
        FTemporaryBuffer.Clear;
        FTemporaryBuffer.AddChar(ToAsciiLower(FCc));
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapeStartState);
      end
      else
      begin
        BufferCharacter('<');
        ReconsumeIn(kScriptDataEscapedState);
      end;
    kScriptDataDoubleEscapeStartState:
      if IsHTMLSpace(FCc) or (FCc = '/') or (FCc = '>') then
      begin
        BufferCharacter(FCc);
        if TemporaryBufferIs('script') then AdvanceTo(kScriptDataDoubleEscapedState)
        else AdvanceTo(kScriptDataEscapedState);
      end
      else if IsAsciiAlpha(FCc) then
      begin
        BufferCharacter(FCc);
        FTemporaryBuffer.AddChar(ToAsciiLower(FCc));
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapeStartState);
      end
      else ReconsumeIn(kScriptDataEscapedState);
    kScriptDataDoubleEscapedState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapedDashState);
      end
      else if FCc = '<' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapedLessThanSignState);
      end
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kScriptDataDoubleEscapedState);
      end;
    kScriptDataDoubleEscapedDashState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapedDashDashState);
      end
      else if FCc = '<' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapedLessThanSignState);
      end
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kScriptDataDoubleEscapedState);
      end;
    kScriptDataDoubleEscapedDashDashState:
      if FCc = '-' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapedDashDashState);
      end
      else if FCc = '<' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapedLessThanSignState);
      end
      else if FCc = '>' then
      begin
        BufferCharacter(FCc);
        AdvancePastNonNewlineTo(kScriptDataState);
      end
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kScriptDataDoubleEscapedState);
      end;
    kScriptDataDoubleEscapedLessThanSignState:
      if FCc = '/' then
      begin
        BufferCharacter(FCc);
        FTemporaryBuffer.Clear;
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapeEndState);
      end
      else ReconsumeIn(kScriptDataDoubleEscapedState);
    kScriptDataDoubleEscapeEndState:
      if IsHTMLSpace(FCc) or (FCc = '/') or (FCc = '>') then
      begin
        BufferCharacter(FCc);
        if TemporaryBufferIs('script') then AdvanceTo(kScriptDataEscapedState)
        else AdvanceTo(kScriptDataDoubleEscapedState);
      end
      else if IsAsciiAlpha(FCc) then
      begin
        BufferCharacter(FCc);
        FTemporaryBuffer.AddChar(ToAsciiLower(FCc));
        AdvancePastNonNewlineTo(kScriptDataDoubleEscapeEndState);
      end
      else ReconsumeIn(kScriptDataDoubleEscapedState);
    kRCDATAEndTagOpenState: BeginPossibleEndTag(kRCDATAEndTagNameState, kRCDATAState);
    kRCDATAEndTagNameState: ContinuePossibleEndTag(kRCDATAState);
    kRAWTEXTEndTagOpenState: BeginPossibleEndTag(kRAWTEXTEndTagNameState, kRAWTEXTState);
    kRAWTEXTEndTagNameState: ContinuePossibleEndTag(kRAWTEXTState);
    kScriptDataEndTagOpenState: BeginPossibleEndTag(kScriptDataEndTagNameState, kScriptDataState);
    kScriptDataEndTagNameState: ContinuePossibleEndTag(kScriptDataState);
    kScriptDataEscapedEndTagOpenState: BeginPossibleEndTag(kScriptDataEscapedEndTagNameState, kScriptDataEscapedState);
    kScriptDataEscapedEndTagNameState: ContinuePossibleEndTag(kScriptDataEscapedState);
    kBeforeAttributeNameState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '/' then
        begin
          AdvancePastNonNewlineTo(kSelfClosingStartTagState);
          Exit;
        end
        else if FCc = '>' then
        begin
          Stop(EmitAndResumeInDataState);
          Exit;
        end
        else if FCc = kEndOfFileMarker then
        begin
          ReconsumeIn(kDataState);
          Exit;
        end;
        FToken.AddNewAttribute(ToAsciiLower(FCc));
        AdvancePastNonNewlineTo(kAttributeNameState);
      end;
    kAttributeNameState:
      begin
        while not CheckScanFlag(FCc, kAttributeNameSpecial) do
        begin
          FToken.AppendToAttributeName(ToAsciiLower(FCc));
          if not AdvancePastNonNewline then
          begin
            Stop(HaveBufferedCharacterToken);
            Exit;
          end;
        end;
        if IsHTMLSpace(FCc) then AdvanceTo(kAfterAttributeNameState)
        else if FCc = '/' then AdvancePastNonNewlineTo(kSelfClosingStartTagState)
        else if FCc = '=' then AdvancePastNonNewlineTo(kBeforeAttributeValueState)
        else if FCc = '>' then Stop(EmitAndResumeInDataState)
        else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
        else
        begin
          FToken.AppendToAttributeName(ToAsciiLower(FCc));
          AdvancePastNonNewlineTo(kAttributeNameState);
        end;
      end;
    kAfterAttributeNameState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '/' then
        begin
          AdvancePastNonNewlineTo(kSelfClosingStartTagState);
          Exit;
        end
        else if FCc = '=' then
        begin
          AdvancePastNonNewlineTo(kBeforeAttributeValueState);
          Exit;
        end
        else if FCc = '>' then
        begin
          Stop(EmitAndResumeInDataState);
          Exit;
        end
        else if FCc = kEndOfFileMarker then
        begin
          ReconsumeIn(kDataState);
          Exit;
        end;
        FToken.AddNewAttribute(ToAsciiLower(FCc));
        AdvancePastNonNewlineTo(kAttributeNameState);
      end;
    kBeforeAttributeValueState:
      if IsHTMLSpace(FCc) then AdvanceTo(kBeforeAttributeValueState)
      else if FCc = '"' then AdvancePastNonNewlineTo(kAttributeValueDoubleQuotedState)
      else if FCc = '&' then ReconsumeIn(kAttributeValueUnquotedState)
      else if FCc = '''' then AdvancePastNonNewlineTo(kAttributeValueSingleQuotedState)
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        FToken.AppendToAttributeValue(FCc);
        AdvancePastNonNewlineTo(kAttributeValueUnquotedState);
      end;
    kAttributeValueDoubleQuotedState:
      if FCc = '"' then AdvancePastNonNewlineTo(kAfterAttributeValueQuotedState)
      else if FCc = '&' then
      begin
        FAdditionalAllowedCharacter := '"';
        AdvancePastNonNewlineTo(kCharacterReferenceInAttributeValueState);
      end
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        FToken.AppendToAttributeValue(FCc);
        AdvanceTo(kAttributeValueDoubleQuotedState);
      end;
    kAttributeValueSingleQuotedState:
      if FCc = '''' then AdvancePastNonNewlineTo(kAfterAttributeValueQuotedState)
      else if FCc = '&' then
      begin
        FAdditionalAllowedCharacter := '''';
        AdvancePastNonNewlineTo(kCharacterReferenceInAttributeValueState);
      end
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        FToken.AppendToAttributeValue(FCc);
        AdvanceTo(kAttributeValueSingleQuotedState);
      end;
    kAttributeValueUnquotedState:
      if IsHTMLSpace(FCc) then AdvanceTo(kBeforeAttributeNameState)
      else if FCc = '&' then
      begin
        FAdditionalAllowedCharacter := '>';
        AdvancePastNonNewlineTo(kCharacterReferenceInAttributeValueState);
      end
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        FToken.AppendToAttributeValue(FCc);
        AdvancePastNonNewlineTo(kAttributeValueUnquotedState);
      end;
    kCharacterReferenceInAttributeValueState:
      begin
        Success := ConsumeHTMLEntity(FSource^, DecodedEntity, NotEnoughCharacters, FAdditionalAllowedCharacter);
        if NotEnoughCharacters then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if not Success then FToken.AppendToAttributeValue('&')
        else
        begin
          FToken.SetHasEntity;
          for I := 0 to DecodedEntity.Length - 1 do FToken.AppendToAttributeValue(DecodedEntity.Data[I]);
        end;
        if FAdditionalAllowedCharacter = '"' then SwitchTo(kAttributeValueDoubleQuotedState)
        else if FAdditionalAllowedCharacter = '''' then SwitchTo(kAttributeValueSingleQuotedState)
        else if FAdditionalAllowedCharacter = '>' then SwitchTo(kAttributeValueUnquotedState);
      end;
    kAfterAttributeValueQuotedState:
      if IsHTMLSpace(FCc) then AdvanceTo(kBeforeAttributeNameState)
      else if FCc = '/' then AdvancePastNonNewlineTo(kSelfClosingStartTagState)
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else ReconsumeIn(kBeforeAttributeNameState);
    kSelfClosingStartTagState:
      if FCc = '>' then
      begin
        FToken.SetSelfClosing;
        Stop(EmitAndResumeInDataState);
      end
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else ReconsumeIn(kBeforeAttributeNameState);
    kProcessingInstructionOpenState:
      if IsAsciiAlpha(FCc) then
      begin
        FToken.BeginProcessingInstruction;
        ReconsumeIn(kProcessingInstructionTargetState);
      end
      else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
      else
      begin
        FToken.BeginComment;
        FToken.AppendToComment('?');
        ReconsumeIn(kContinueBogusCommentState);
      end;
    kProcessingInstructionTargetState:
      begin
        if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
        else if (FCc = '-') or IsAsciiAlphanumeric(FCc) then
        begin
          FToken.AppendToProcessingInstructionTarget(ToAsciiLower(FCc));
          FTemporaryBuffer.AddChar(FCc);
          AdvanceTo(kProcessingInstructionTargetState);
        end
        else
          if not (IsHTMLSpace(FCc) or (FCc = '>') or (FCc = '?')) or
             FToken.ProcessingInstructionTargetIs('xml') or FToken.ProcessingInstructionTargetIs('xml-stylesheet') then
          begin
            Reset;
            FToken.BeginComment;
            FToken.AppendToComment('?');
            for I := 0 to FTemporaryBuffer.Size - 1 do FToken.AppendToComment(FTemporaryBuffer[I]);
            FTemporaryBuffer.Clear;
            ReconsumeIn(kContinueBogusCommentState);
          end
          else ReconsumeIn(kAfterProcessingInstructionTargetState);
      end;
    kAfterProcessingInstructionTargetState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '?' then AdvanceTo(kProcessingInstructionQuestionableState)
        else if FCc = '>' then Stop(EmitProcessingInstruction)
        else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
        else ReconsumeIn(kProcessingInstructionDataState);
      end;
    kProcessingInstructionDataState:
      if FCc = '?' then AdvanceTo(kProcessingInstructionQuestionableState)
      else if FCc = '>' then Stop(EmitProcessingInstruction)
      else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
      else
      begin
        FToken.AppendToProcessingInstructionData(FCc);
        AdvanceTo(kProcessingInstructionDataState);
      end;
    kProcessingInstructionQuestionableState:
      if FCc = '>' then Stop(EmitProcessingInstruction)
      else if FCc = kEndOfFileMarker then Stop(EmitEndOfFile)
      else
      begin
        FToken.AppendToProcessingInstructionData('?');
        ReconsumeIn(kProcessingInstructionDataState);
      end;
    kBogusCommentState:
      begin
        FToken.BeginComment;
        ReconsumeIn(kContinueBogusCommentState);
      end;
    kContinueBogusCommentState:
      if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then Stop(EmitAndReconsumeInDataState)
      else
      begin
        FToken.AppendToComment(FCc);
        AdvanceTo(kContinueBogusCommentState);
      end;
    kMarkupDeclarationOpenState:
      begin
        if FCc = '-' then
        begin
          Ahead := FSource.LookAhead('--');
          if Ahead = kDidMatch then
          begin
            SkipCharacters(2);
            FToken.BeginComment;
            SwitchTo(kCommentStartState);
            Exit;
          end
          else if Ahead = kNotEnoughCharacters then
          begin
            Stop(HaveBufferedCharacterToken);
            Exit;
          end;
        end
        else if (FCc = 'D') or (FCc = 'd') then
        begin
          Ahead := FSource.LookAheadIgnoringCase('doctype');
          if Ahead = kDidMatch then
          begin
            SkipCharacters(7);
            SwitchTo(kDOCTYPEState);
            Exit;
          end
          else if Ahead = kNotEnoughCharacters then
          begin
            Stop(HaveBufferedCharacterToken);
            Exit;
          end;
        end
        else if (FCc = '[') and ShouldAllowCDATA then
        begin
          Ahead := FSource.LookAhead('[CDATA[');
          if Ahead = kDidMatch then
          begin
            SkipCharacters(7);
            SwitchTo(kCDATASectionState);
            Exit;
          end
          else if Ahead = kNotEnoughCharacters then
          begin
            Stop(HaveBufferedCharacterToken);
            Exit;
          end;
        end;
        ReconsumeIn(kBogusCommentState);
      end;
    kCommentStartState:
      if FCc = '-' then AdvancePastNonNewlineTo(kCommentStartDashState)
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then Stop(EmitAndReconsumeInDataState)
      else
      begin
        FToken.AppendToComment(FCc);
        AdvanceTo(kCommentState);
      end;
    kCommentStartDashState:
      if FCc = '-' then AdvancePastNonNewlineTo(kCommentEndState)
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then Stop(EmitAndReconsumeInDataState)
      else
      begin
        FToken.AppendToComment('-');
        FToken.AppendToComment(FCc);
        AdvanceTo(kCommentState);
      end;
    kCommentState:
      if FCc = '-' then AdvancePastNonNewlineTo(kCommentEndDashState)
      else if FCc = kEndOfFileMarker then Stop(EmitAndReconsumeInDataState)
      else
      begin
        FToken.AppendToComment(FCc);
        AdvanceTo(kCommentState);
      end;
    kCommentEndDashState:
      if FCc = '-' then AdvancePastNonNewlineTo(kCommentEndState)
      else if FCc = kEndOfFileMarker then Stop(EmitAndReconsumeInDataState)
      else
      begin
        FToken.AppendToComment('-');
        FToken.AppendToComment(FCc);
        AdvanceTo(kCommentState);
      end;
    kCommentEndState:
      if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = '!' then AdvancePastNonNewlineTo(kCommentEndBangState)
      else if FCc = '-' then
      begin
        FToken.AppendToComment('-');
        AdvancePastNonNewlineTo(kCommentEndState);
      end
      else if FCc = kEndOfFileMarker then Stop(EmitAndReconsumeInDataState)
      else
      begin
        FToken.AppendToComment('-');
        FToken.AppendToComment('-');
        FToken.AppendToComment(FCc);
        AdvanceTo(kCommentState);
      end;
    kCommentEndBangState:
      if FCc = '-' then
      begin
        FToken.AppendToComment('-');
        FToken.AppendToComment('-');
        FToken.AppendToComment('!');
        AdvancePastNonNewlineTo(kCommentEndDashState);
      end
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then Stop(EmitAndReconsumeInDataState)
      else
      begin
        FToken.AppendToComment('-');
        FToken.AppendToComment('-');
        FToken.AppendToComment('!');
        FToken.AppendToComment(FCc);
        AdvanceTo(kCommentState);
      end;
    kDOCTYPEState:
      if IsHTMLSpace(FCc) then AdvanceTo(kBeforeDOCTYPENameState)
      else if FCc = kEndOfFileMarker then
      begin
        FToken.BeginDOCTYPE;
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else ReconsumeIn(kBeforeDOCTYPENameState);
    kBeforeDOCTYPENameState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '>' then
        begin
          FToken.BeginDOCTYPE;
          FToken.SetForceQuirks;
          Stop(EmitAndResumeInDataState);
        end
        else if FCc = kEndOfFileMarker then
        begin
          FToken.BeginDOCTYPE;
          FToken.SetForceQuirks;
          Stop(EmitAndReconsumeInDataState);
        end
        else
        begin
          FToken.BeginDOCTYPE(ToAsciiLower(FCc));
          AdvancePastNonNewlineTo(kDOCTYPENameState);
        end;
      end;
    kDOCTYPENameState:
      if IsHTMLSpace(FCc) then AdvanceTo(kAfterDOCTYPENameState)
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.AppendToName(ToAsciiLower(FCc));
        AdvancePastNonNewlineTo(kDOCTYPENameState);
      end;
    kAfterDOCTYPENameState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '>' then
        begin
          Stop(EmitAndResumeInDataState);
          Exit;
        end
        else if FCc = kEndOfFileMarker then
        begin
          FToken.SetForceQuirks;
          Stop(EmitAndReconsumeInDataState);
          Exit;
        end
        else
        begin
          if (FCc = 'P') or (FCc = 'p') then
          begin
            Ahead := FSource.LookAheadIgnoringCase('public');
            if Ahead = kDidMatch then
            begin
              SkipCharacters(6);
              SwitchTo(kAfterDOCTYPEPublicKeywordState);
              Exit;
            end
            else if Ahead = kNotEnoughCharacters then
            begin
              Stop(HaveBufferedCharacterToken);
              Exit;
            end;
          end
          else if (FCc = 'S') or (FCc = 's') then
          begin
            Ahead := FSource.LookAheadIgnoringCase('system');
            if Ahead = kDidMatch then
            begin
              SkipCharacters(6);
              SwitchTo(kAfterDOCTYPESystemKeywordState);
              Exit;
            end
            else if Ahead = kNotEnoughCharacters then
            begin
              Stop(HaveBufferedCharacterToken);
              Exit;
            end;
          end;
          FToken.SetForceQuirks;
          AdvancePastNonNewlineTo(kBogusDOCTYPEState);
          Exit;
        end;
      end;
    kAfterDOCTYPEPublicKeywordState:
      if IsHTMLSpace(FCc) then AdvanceTo(kBeforeDOCTYPEPublicIdentifierState)
      else if FCc = '"' then
      begin
        FToken.SetPublicIdentifierToEmptyString;
        AdvancePastNonNewlineTo(kDOCTYPEPublicIdentifierDoubleQuotedState);
      end
      else if FCc = '''' then
      begin
        FToken.SetPublicIdentifierToEmptyString;
        AdvancePastNonNewlineTo(kDOCTYPEPublicIdentifierSingleQuotedState);
      end
      else if FCc = '>' then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndResumeInDataState);
      end
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.SetForceQuirks;
        AdvancePastNonNewlineTo(kBogusDOCTYPEState);
      end;
    kBeforeDOCTYPEPublicIdentifierState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '"' then
        begin
          FToken.SetPublicIdentifierToEmptyString;
          AdvancePastNonNewlineTo(kDOCTYPEPublicIdentifierDoubleQuotedState);
        end
        else if FCc = '''' then
        begin
          FToken.SetPublicIdentifierToEmptyString;
          AdvancePastNonNewlineTo(kDOCTYPEPublicIdentifierSingleQuotedState);
        end
        else if FCc = '>' then
        begin
          FToken.SetForceQuirks;
          Stop(EmitAndResumeInDataState);
        end
        else if FCc = kEndOfFileMarker then
        begin
          FToken.SetForceQuirks;
          Stop(EmitAndReconsumeInDataState);
        end
        else
        begin
          FToken.SetForceQuirks;
          AdvancePastNonNewlineTo(kBogusDOCTYPEState);
        end;
      end;
    kDOCTYPEPublicIdentifierDoubleQuotedState:
      if FCc = '"' then AdvancePastNonNewlineTo(kAfterDOCTYPEPublicIdentifierState)
      else if FCc = '>' then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndResumeInDataState);
      end
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.AppendToPublicIdentifier(FCc);
        AdvanceTo(kDOCTYPEPublicIdentifierDoubleQuotedState);
      end;
    kDOCTYPEPublicIdentifierSingleQuotedState:
      if FCc = '''' then AdvancePastNonNewlineTo(kAfterDOCTYPEPublicIdentifierState)
      else if FCc = '>' then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndResumeInDataState);
      end
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.AppendToPublicIdentifier(FCc);
        AdvanceTo(kDOCTYPEPublicIdentifierSingleQuotedState);
      end;
    kAfterDOCTYPEPublicIdentifierState:
      if IsHTMLSpace(FCc) then AdvanceTo(kBetweenDOCTYPEPublicAndSystemIdentifiersState)
      else if FCc = '>' then Stop(EmitAndResumeInDataState)
      else if FCc = '"' then
      begin
        FToken.SetSystemIdentifierToEmptyString;
        AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierDoubleQuotedState);
      end
      else if FCc = '''' then
      begin
        FToken.SetSystemIdentifierToEmptyString;
        AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierSingleQuotedState);
      end
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.SetForceQuirks;
        AdvancePastNonNewlineTo(kBogusDOCTYPEState);
      end;
    kBetweenDOCTYPEPublicAndSystemIdentifiersState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '>' then Stop(EmitAndResumeInDataState)
        else if FCc = '"' then
        begin
          FToken.SetSystemIdentifierToEmptyString;
          AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierDoubleQuotedState);
        end
        else if FCc = '''' then
        begin
          FToken.SetSystemIdentifierToEmptyString;
          AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierSingleQuotedState);
        end
        else if FCc = kEndOfFileMarker then
        begin
          FToken.SetForceQuirks;
          Stop(EmitAndReconsumeInDataState);
        end
        else
        begin
          FToken.SetForceQuirks;
          AdvancePastNonNewlineTo(kBogusDOCTYPEState);
        end;
      end;
    kAfterDOCTYPESystemKeywordState:
      if IsHTMLSpace(FCc) then AdvanceTo(kBeforeDOCTYPESystemIdentifierState)
      else if FCc = '"' then
      begin
        FToken.SetSystemIdentifierToEmptyString;
        AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierDoubleQuotedState);
      end
      else if FCc = '''' then
      begin
        FToken.SetSystemIdentifierToEmptyString;
        AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierSingleQuotedState);
      end
      else if FCc = '>' then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndResumeInDataState);
      end
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.SetForceQuirks;
        AdvancePastNonNewlineTo(kBogusDOCTYPEState);
      end;
    kBeforeDOCTYPESystemIdentifierState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '"' then
        begin
          FToken.SetSystemIdentifierToEmptyString;
          AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierDoubleQuotedState);
        end
        else if FCc = '''' then
        begin
          FToken.SetSystemIdentifierToEmptyString;
          AdvancePastNonNewlineTo(kDOCTYPESystemIdentifierSingleQuotedState);
        end
        else if FCc = '>' then
        begin
          FToken.SetForceQuirks;
          Stop(EmitAndResumeInDataState);
        end
        else if FCc = kEndOfFileMarker then
        begin
          FToken.SetForceQuirks;
          Stop(EmitAndReconsumeInDataState);
        end
        else
        begin
          FToken.SetForceQuirks;
          AdvancePastNonNewlineTo(kBogusDOCTYPEState);
        end;
      end;
    kDOCTYPESystemIdentifierDoubleQuotedState:
      if FCc = '"' then AdvancePastNonNewlineTo(kAfterDOCTYPESystemIdentifierState)
      else if FCc = '>' then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndResumeInDataState);
      end
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.AppendToSystemIdentifier(FCc);
        AdvanceTo(kDOCTYPESystemIdentifierDoubleQuotedState);
      end;
    kDOCTYPESystemIdentifierSingleQuotedState:
      if FCc = '''' then AdvancePastNonNewlineTo(kAfterDOCTYPESystemIdentifierState)
      else if FCc = '>' then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndResumeInDataState);
      end
      else if FCc = kEndOfFileMarker then
      begin
        FToken.SetForceQuirks;
        Stop(EmitAndReconsumeInDataState);
      end
      else
      begin
        FToken.AppendToSystemIdentifier(FCc);
        AdvanceTo(kDOCTYPESystemIdentifierSingleQuotedState);
      end;
    kAfterDOCTYPESystemIdentifierState:
      begin
        if not SkipWhitespaces then
        begin
          Stop(HaveBufferedCharacterToken);
          Exit;
        end;
        if FCc = '>' then Stop(EmitAndResumeInDataState)
        else if FCc = kEndOfFileMarker then
        begin
          FToken.SetForceQuirks;
          Stop(EmitAndReconsumeInDataState);
        end
        else AdvancePastNonNewlineTo(kBogusDOCTYPEState);
      end;
    kBogusDOCTYPEState:
      begin
        if FCc = '>' then
        begin
          Stop(EmitAndResumeInDataState);
          Exit;
        end
        else if FCc = kEndOfFileMarker then
        begin
          Stop(EmitAndReconsumeInDataState);
          Exit;
        end;
        AdvanceTo(kBogusDOCTYPEState);
      end;
    kCDATASectionState:
      if FCc = ']' then AdvancePastNonNewlineTo(kCDATASectionBracketState)
      else if FCc = kEndOfFileMarker then ReconsumeIn(kDataState)
      else
      begin
        BufferCharacter(FCc);
        AdvanceTo(kCDATASectionState);
      end;
    kCDATASectionBracketState:
      if FCc = ']' then AdvancePastNonNewlineTo(kCDATASectionEndState)
      else
      begin
        BufferCharacter(']');
        ReconsumeIn(kCDATASectionState);
      end;
    kCDATASectionEndState:
      if FCc = ']' then
      begin
        BufferCharacter(']');
        AdvancePastNonNewlineTo(kCDATASectionEndState);
      end
      else if FCc = '>' then AdvancePastNonNewlineTo(kDataState)
      else
      begin
        BufferCharacter(']');
        BufferCharacter(']');
        ReconsumeIn(kCDATASectionState);
      end;
  end;
end;

initialization
  MakeCharacterScanFlags;
end.
