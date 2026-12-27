{ blink.html_document_parser - reads HTML into a document. Ported from
  core/html/parser/html_document_parser.h, .cc and html_input_stream.h of Blink,
  Chromium 150.0.7871.323. Copyright (C) 2010 Google, Inc.; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/blink-apple.txt.

  What is different here:

  - All that has come is read at once. The original stops for scripts and style
    sheets, reads ahead for what else to load, and lets other work go between.
  - It takes text; bytes have to be decoded before. }
unit blink.html_document_parser;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.dom, blink.segmented_string, blink.html_tokenizer, blink.atomic_html_token,
  blink.html_tree_builder;

type
  THTMLDocumentParser = class;
  TParserScriptProcedure = procedure(Parser: THTMLDocumentParser; Script: TElement);

  THTMLDocumentParser = class(TGarbageCollected)
  private
    FDocument: TDocument;
    FTokenizer: THTMLTokenizer;
    FTreeBuilder: THTMLTreeBuilder;
    FInput: TSegmentedString;
    FFinished, FIsEnded, FIsStopped: Boolean;
    FLevel: LongInt;
    FBlockedBy: TElement;
    procedure PumpTokenizer;
    procedure Close;
  public
    { a script opened it, and writes all that it reads }
    IsOfScript: Boolean;
    { for a whole document }
    constructor Create(Document: TDocument; const Options: THTMLParserOptions);
    { for a piece, such as innerHTML has, that is to go into ContextElement }
    constructor CreateForFragment(FragmentTarget: TDocumentFragment; ContextElement: TElement;
      const Options: THTMLParserOptions);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    procedure Append(const Text: UnicodeString);
    { there is no more }
    procedure Finish;
    { --- scripts --- }
    { of document.write: comes before what is still to be read }
    procedure Write(const Text: UnicodeString);
    { calls P, during which Write may be called, and goes on }
    procedure RunScript(Script: TElement; P: TParserScriptProcedure);
    { the same with the one that blocks it, and then reads the rest }
    procedure Resume(P: TParserScriptProcedure);
    { reads nothing more }
    procedure Stop;
    { it waits until Resume is called }
    property BlockedBy: TElement read FBlockedBy write FBlockedBy;
    { how many scripts run now because they were read }
    property Level: LongInt read FLevel;
    property IsStopped: Boolean read FIsStopped;
    property IsFinished: Boolean read FFinished;
    property Tokenizer: THTMLTokenizer read FTokenizer;
    property Document: TDocument read FDocument;
  end;

var
  { a script has just been read. It may block the parser. nil if there are no scripts }
  ScriptIsRead: TParserScriptProcedure;
  { a whole document has been read }
  ParserIsDone: procedure(Parser: THTMLDocumentParser);

{ reads a document; Scripting says whether scripts are to run in it }
function ParseHTMLDocument(const Text: UnicodeString; Scripting: Boolean = False): TDocument;
{ the same into a document that is there and empty }
procedure ParseHTMLInto(const Text: UnicodeString; Document: TDocument; Scripting: Boolean);
{ puts what the text is into Target, as if it stood in ContextElement }
procedure ParseHTMLFragment(const Text: UnicodeString; Target: TDocumentFragment; ContextElement: TElement;
  Scripting: Boolean = False; ReadsShadowRoots: Boolean = False);

implementation

uses blink.qualified_name;

{ what the tokenizer would be doing within such an element }
function TokenizerStateForContextElement(Element: TElement; const Options: THTMLParserOptions): THTMLTokenizerState;
begin
  if not Element.IsHTMLElement then Exit(kDataState);
  case Element.HTMLTag of
    kTitleTag, kTextareaTag: Result := kRCDATAState;
    { no end tag ends these, as it is not they who are read: so all is text }
    kStyleTag, kXmpTag, kIFrameTag, kNoembedTag, kNoframesTag, kScriptTag, kPlaintextTag:
      Result := kPLAINTEXTState;
    kNoscriptTag: if Options.ScriptingFlag then Result := kPLAINTEXTState else Result := kDataState;
  else
    Result := kDataState;
  end;
end;

constructor THTMLDocumentParser.Create(Document: TDocument; const Options: THTMLParserOptions);
begin
  FDocument := Document;
  FDocument.Parsing := True;
  FTokenizer := THTMLTokenizer.Create(Options);
  FTreeBuilder := THTMLTreeBuilder.Create(FTokenizer, Document, Options, nil, nil);
end;

constructor THTMLDocumentParser.CreateForFragment(FragmentTarget: TDocumentFragment; ContextElement: TElement;
  const Options: THTMLParserOptions);
begin
  FDocument := FragmentTarget.GetDocument;
  FTokenizer := THTMLTokenizer.Create(Options);
  FTreeBuilder := THTMLTreeBuilder.Create(FTokenizer, FDocument, Options, FragmentTarget, ContextElement);
  FTokenizer.State := TokenizerStateForContextElement(ContextElement, Options);
end;

destructor THTMLDocumentParser.Destroy;
begin
  FTokenizer.Free;
  inherited Destroy;
end;

procedure THTMLDocumentParser.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FDocument);
  Visitor.Trace(FTreeBuilder);
  Visitor.Trace(FBlockedBy);
end;

procedure THTMLDocumentParser.PumpTokenizer;
var Token: THTMLToken; Atomic: TAtomicHTMLToken; Script: TElement;
begin
  while not FFinished and not FIsStopped and (FBlockedBy = nil) do
  begin
    Token := FTokenizer.NextToken(FInput);
    if Token = nil then Break;
    Atomic := TAtomicHTMLToken.FromToken(Token);
    { before the tree is built, which may change the state of the tokenizer }
    FTokenizer.ClearToken;
    FTreeBuilder.ConstructTree(@Atomic);
    FFinished := Atomic.TokenType = kEndOfFile;
    Script := FTreeBuilder.TakeScript;
    if (Script <> nil) and Assigned(ScriptIsRead) and not FTreeBuilder.IsParsingFragment then
      RunScript(Script, ScriptIsRead);
  end;
  if not FIsStopped then FTreeBuilder.Flush;
end;

procedure THTMLDocumentParser.RunScript(Script: TElement; P: TParserScriptProcedure);
var Rest: TSegmentedString;
begin
  FTreeBuilder.Flush;
  Rest := FInput;
  FInput := TSegmentedString.Create('');
  Inc(FLevel);
  P(Self, Script);
  Dec(FLevel);
  if FIsStopped then Exit;
  FInput.Append(Rest);
  if Rest.IsClosed then FInput.Close;
end;

procedure THTMLDocumentParser.Write(const Text: UnicodeString);
begin
  if (Text = '') or FIsStopped then Exit;
  FInput.Append(TSegmentedString.Create(Text));
  PumpTokenizer;
end;

procedure THTMLDocumentParser.Stop;
begin
  if FIsStopped or FFinished then Exit;
  FIsStopped := True;
  FTreeBuilder.Flush;
  FBlockedBy := nil;
end;

procedure THTMLDocumentParser.Close;
begin
  if FIsEnded or not FFinished or FIsStopped then Exit;
  FIsEnded := True;
  FTreeBuilder.Finished;
  if Assigned(ParserIsDone) and not FTreeBuilder.IsParsingFragment then ParserIsDone(Self);
end;

procedure THTMLDocumentParser.Resume(P: TParserScriptProcedure);
var Script: TElement;
begin
  Script := FBlockedBy;
  FBlockedBy := nil;
  RunScript(Script, P);
  PumpTokenizer;
  if FLevel = 0 then Close;
end;

procedure THTMLDocumentParser.Append(const Text: UnicodeString);
begin
  if Text = '' then Exit;
  FInput.Append(TSegmentedString.Create(Text));
  PumpTokenizer;
end;

procedure THTMLDocumentParser.Finish;
begin
  { this character, at the very end, is what tells the tokenizer }
  FInput.Append(TSegmentedString.Create(#0));
  FInput.Close;
  PumpTokenizer;
  Close;
end;

procedure ParseHTMLInto(const Text: UnicodeString; Document: TDocument; Scripting: Boolean);
var Parser: THTMLDocumentParser; Options: THTMLParserOptions;
begin
  Options.ScriptingFlag := Scripting;
  Options.ReadsShadowRoots := Document.ReadsShadowRoots;
  Parser := THTMLDocumentParser.Create(Document, Options);
  Parser.Append(Text);
  Parser.Finish;
end;

function ParseHTMLDocument(const Text: UnicodeString; Scripting: Boolean): TDocument;
begin
  Result := TDocument.Create;
  ParseHTMLInto(Text, Result, Scripting);
end;

procedure ParseHTMLFragment(const Text: UnicodeString; Target: TDocumentFragment; ContextElement: TElement;
  Scripting, ReadsShadowRoots: Boolean);
var Parser: THTMLDocumentParser; Options: THTMLParserOptions;
begin
  Options.ScriptingFlag := Scripting;
  Options.ReadsShadowRoots := ReadsShadowRoots;
  Parser := THTMLDocumentParser.CreateForFragment(Target, ContextElement, Options);
  Parser.Append(Text);
  Parser.Finish;
end;

end.
