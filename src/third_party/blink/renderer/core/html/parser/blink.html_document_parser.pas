{ blink.html_document_parser - reads HTML into a document. Ported from
  core/html/parser/html_document_parser.h, .cc and html_input_stream.h of Blink,
  Chromium 150.0.7871.323. Copyright (C) 2010 Google, Inc.; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt.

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
    { it has read for long enough, and GoOn is going to be called }
    FIsPausing: Boolean;
    procedure PumpTokenizer;
    procedure GoOn;
    procedure Close;
  public
    { It may stop in the middle of a long page, let others have their turn, and go on in a task of its own. Then the
      page is not complete when Finish returns, and ParserIsDone tells when it is. }
    MayPause: Boolean;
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
  { how long a parser that may pause reads without doing so, in microseconds. Chromium begins with 10 milliseconds and
    goes on with 500 }
  ParserPortion: Int64 = 100 * 1000;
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

uses blaise.platform, blink.event_loop, blink.qualified_name, blink.html_document_parser_fastpath;

const
  { asking for the time takes some, too }
  kTokensPerLook = 64;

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

{ A parser consists of two: the tokenizer makes tags and texts from characters, and the tree builder makes elements from
  these. The tree builder may tell the tokenizer to read on in another way, for example after a script tag. }
constructor THTMLDocumentParser.Create(Document: TDocument; const Options: THTMLParserOptions);
begin
  FDocument := Document;
  FDocument.Parsing := True;
  FTokenizer := THTMLTokenizer.Create(Options);
  FTreeBuilder := THTMLTreeBuilder.Create(FTokenizer, Document, Options, nil, nil);
end;

{ The element around it matters: "<td>" means nothing in a div, but a cell in a tr. }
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

{ Reads as far as there is text and no script is waited for. A page may have a million elements. If it may pause, it
  does so again and again, so that the window can be used meanwhile, what has been read can be seen, and somebody can
  look after the memory. Not while a script waits for what it has written to be read. }
procedure THTMLDocumentParser.PumpTokenizer;
var Token: THTMLToken; Atomic: TAtomicHTMLToken; Script: TElement; Start: Int64; Count: LongInt;
begin
  if FIsPausing and (FLevel = 0) then Exit;
  Start := PlatformMicros;
  Count := 0;
  while not FFinished and not FIsStopped and (FBlockedBy = nil) do
  begin
    Inc(Count);
    if MayPause and (FLevel = 0) and (Count mod kTokensPerLook = 0) and (PlatformMicros - Start > ParserPortion) then
    begin
      FIsPausing := True;
      PostMethod(Self, GoOn);
      Break;
    end;
    Token := FTokenizer.NextToken(FInput);
    if Token = nil then Break;
    Atomic.ReadFrom(Token);
    { before the tree is built, which may change the state of the tokenizer }
    FTokenizer.ClearToken;
    FTreeBuilder.ConstructTree(@Atomic);
    FFinished := Atomic.TokenType = kEndOfFile;
    Script := FTreeBuilder.TakeScript;
    { The end tag of a script was read. It has to run before anything after it is read, as it may look at the page so
      far and write into it. Scripts that come by innerHTML never run. }
    if (Script <> nil) and Assigned(ScriptIsRead) and not FTreeBuilder.IsParsingFragment then
      RunScript(Script, ScriptIsRead);
  end;
  if not FIsStopped then FTreeBuilder.Flush;
end;

{ The task after a pause. }
procedure THTMLDocumentParser.GoOn;
begin
  FIsPausing := False;
  PumpTokenizer;
  if FLevel = 0 then Close;
end;

{ While the script runs the rest of the text is put aside. What document.write() brings is then read at once, and so
  ends up between the script and the rest. }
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

{ The caller sees the new elements as soon as this returns. }
procedure THTMLDocumentParser.Write(const Text: UnicodeString);
begin
  if (Text = '') or FIsStopped then Exit;
  FInput.Append(TSegmentedString.Create(Text));
  PumpTokenizer;
end;

{ window.stop(), or the page is left while it is still being read. }
procedure THTMLDocumentParser.Stop;
begin
  if FIsStopped or FFinished then Exit;
  FIsStopped := True;
  FTreeBuilder.Flush;
  FBlockedBy := nil;
end;

{ All has been read, and no script is on the stack any more: the page may get its DOMContentLoaded. }
procedure THTMLDocumentParser.Close;
begin
  if FIsEnded or not FFinished or FIsStopped then Exit;
  FIsEnded := True;
  FTreeBuilder.Finished;
  if Assigned(ParserIsDone) and not FTreeBuilder.IsParsingFragment then ParserIsDone(Self);
end;

{ The script that blocked the parser has come in from the network, or the style sheets that it waits for have. }
procedure THTMLDocumentParser.Resume(P: TParserScriptProcedure);
var Script: TElement;
begin
  Script := FBlockedBy;
  FBlockedBy := nil;
  RunScript(Script, P);
  PumpTokenizer;
  if FLevel = 0 then Close;
end;

{ More text from the network. It is put behind what is there, also while a script holds the parser up. }
procedure THTMLDocumentParser.Append(const Text: UnicodeString);
begin
  if Text = '' then Exit;
  FInput.Append(TSegmentedString.Create(Text));
  PumpTokenizer;
end;

{ The network has given all it had. }
procedure THTMLDocumentParser.Finish;
begin
  { this character, at the very end, is what tells the tokenizer }
  FInput.Append(TSegmentedString.Create(#0));
  FInput.Close;
  PumpTokenizer;
  Close;
end;

{ For what is there as a whole, such as srcdoc and DOMParser. }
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

{ For innerHTML, outerHTML, insertAdjacentHTML() and createContextualFragment(). Most of what is set that way is small
  and simple, and is read by a parser for just that. What it does not know it leaves to the whole one. }
procedure ParseHTMLFragment(const Text: UnicodeString; Target: TDocumentFragment; ContextElement: TElement;
  Scripting, ReadsShadowRoots: Boolean);
var Parser: THTMLDocumentParser; Options: THTMLParserOptions;
begin
  Options.ScriptingFlag := Scripting;
  Options.ReadsShadowRoots := ReadsShadowRoots;
  if not ReadsShadowRoots and TryParsingHTMLFragment(Text, Target, ContextElement) then Exit;
  Parser := THTMLDocumentParser.CreateForFragment(Target, ContextElement, Options);
  Parser.Append(Text);
  Parser.Finish;
end;

end.
