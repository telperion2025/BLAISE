{ blink.html_document_parser - reads HTML into a document. Ported from
  core/html/parser/html_document_parser.h, .cc and html_input_stream.h of Blink,
  Chromium 150.0.7871.323. Copyright (C) 2010 Google, Inc.; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/blink-apple.txt.

  What is different here:

  - All that has come is read at once. The original stops for scripts and style
    sheets, reads ahead for what else to load, and lets other work go between.
  - It takes text; bytes have to be decoded before. }
unit blink.html_document_parser;

{$mode delphi}{$H+}

interface

uses blink.heap, blink.dom, blink.segmented_string, blink.html_tokenizer, blink.atomic_html_token,
  blink.html_tree_builder;

type
  THTMLDocumentParser = class(TGarbageCollected)
  private
    FDocument: TDocument;
    FTokenizer: THTMLTokenizer;
    FTreeBuilder: THTMLTreeBuilder;
    FInput: TSegmentedString;
    FFinished: Boolean;
    procedure PumpTokenizer;
  public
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
    property Tokenizer: THTMLTokenizer read FTokenizer;
  end;

{ reads a document; Scripting says whether scripts are to run in it }
function ParseHTMLDocument(const Text: UnicodeString; Scripting: Boolean = False): TDocument;
{ puts what the text is into Target, as if it stood in ContextElement }
procedure ParseHTMLFragment(const Text: UnicodeString; Target: TDocumentFragment; ContextElement: TElement;
  Scripting: Boolean = False);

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
end;

procedure THTMLDocumentParser.PumpTokenizer;
var Token: THTMLToken; Atomic: TAtomicHTMLToken;
begin
  while not FFinished do
  begin
    Token := FTokenizer.NextToken(FInput);
    if Token = nil then Break;
    Atomic := TAtomicHTMLToken.FromToken(Token);
    { before the tree is built, which may change the state of the tokenizer }
    FTokenizer.ClearToken;
    FTreeBuilder.ConstructTree(@Atomic);
    FFinished := Atomic.TokenType = kEndOfFile;
  end;
  FTreeBuilder.Flush;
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
  FTreeBuilder.Finished;
end;

function ParseHTMLDocument(const Text: UnicodeString; Scripting: Boolean): TDocument;
var Parser: THTMLDocumentParser; Options: THTMLParserOptions;
begin
  Options.ScriptingFlag := Scripting;
  Result := TDocument.Create;
  Parser := THTMLDocumentParser.Create(Result, Options);
  Parser.Append(Text);
  Parser.Finish;
end;

procedure ParseHTMLFragment(const Text: UnicodeString; Target: TDocumentFragment; ContextElement: TElement;
  Scripting: Boolean);
var Parser: THTMLDocumentParser; Options: THTMLParserOptions;
begin
  Options.ScriptingFlag := Scripting;
  Parser := THTMLDocumentParser.CreateForFragment(Target, ContextElement, Options);
  Parser.Append(Text);
  Parser.Finish;
end;

end.
