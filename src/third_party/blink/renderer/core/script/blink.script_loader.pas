{ blink.script_loader - script elements: which of them run, and when. After Chromium 150's
  third_party/blink/renderer/core/script/script_loader.*, script_runner.*, html_parser_script_runner.*,
  core/html/html_script_element.* and core/svg/svg_script_element.*. Copyright 1999-2009 Lars Knoll, Antti Koivisto,
  Dirk Mueller, Apple Inc., Nikolas Zimmermann, 2010 Google Inc., The Chromium Authors. Pascal version copyright (c)
  2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here: no speculation rules, no integrity, no Content Security Policy. Scripts do not wait for style
  sheets, as those are there at once. }
unit blink.script_loader;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  v8.objects, blink.heap, blink.atomic_string, blink.qualified_name, blink.script_wrappable, blink.dom,
  blink.local_frame, blink.html_document_parser;

type
  TScriptKind = (kNone, kClassic, kModule, kImportMap);

  { what a script element knows of itself }
  TScriptLoader = class(TScriptWrappable)
  public
    Element: TElement;
    { it was made by the parser of this one, and has not been looked at since }
    ParserDocument: TDocument;
    IsParserInserted, AlreadyStarted, ForceAsync, IsExternal, IsReady, IsFailed: Boolean;
    Kind: TScriptKind;
    { where it was when it was looked at }
    Window: TDOMWindow;
    { what is run: the text, or the module }
    Text, Url: UnicodeString;
    Module, Error: TTagged;
    IsBroken: Boolean;
    constructor Create(AElement: TElement);
    procedure Trace(Visitor: TVisitor); override;
    { Parser is nil if it did not come from there }
    procedure Prepare(Parser: THTMLDocumentParser);
    procedure Execute;
  end;

  { those of one page that wait }
  TScriptRunner = class(TScriptWrappable)
  public
    { until the page is read; and those that run in their order, but do not wait for it }
    Deferred, InOrder: array of TScriptLoader;
    { the script that runs, or nil }
    Current: TElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

  THTMLScriptElement = class(THTMLElement)
  protected
    procedure DidInsertSubtree; override;
    procedure ChildrenChanged; override;
    procedure ChildrenInserted; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
    procedure CopyStateTo(Copy: TNode); override;
  public
    Loader: TScriptLoader;
    constructor Create(const Name: TQualifiedName; ADocument: TDocument); override;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TSVGScriptElement = class(TSVGElement)
  protected
    procedure DidInsertSubtree; override;
    procedure ChildrenChanged; override;
    procedure ChildrenInserted; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
    procedure CopyStateTo(Copy: TNode); override;
  public
    Loader: TScriptLoader;
    constructor Create(const Name: TQualifiedName; ADocument: TDocument); override;
    procedure Trace(Visitor: TVisitor); override;
  end;

function RunnerOf(Window: TDOMWindow): TScriptRunner;
{ nil if the element is no script }
function LoaderOf(Element: TElement): TScriptLoader;
{ document.currentScript }
function CurrentScript(Document: TDocument): TElement;
procedure RegisterScriptElements;

implementation

uses
  url.gurl, v8.roots, blink.string_functions, blink.event_loop, blink.fetcher, blink.text_resource_decoder, blink.idl,
  blink.v8_binding, blink.event, blink.reflection, blink.dom_methods, blink.xml_document_parser,
  blink.script_controller, blink.modulator;

type
  { a script that was asked for has come }
  TScriptTask = class(TTask)
  public
    Loader: TScriptLoader;
    { its parser waits for it }
    Parser: THTMLDocumentParser;
    { it runs as soon as it is there }
    RunsNow: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  TErrorTask = class(TTask)
  public
    Element: TElement;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

procedure TScriptTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Loader);
  Visitor.Trace(Parser);
end;

procedure TErrorTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

procedure TErrorTask.Run;
begin
  Element.Fire('error');
end;

procedure TScriptRunner.Trace(Visitor: TVisitor);
var
  L: TScriptLoader;
begin
  inherited Trace(Visitor);
  for L in Deferred do
    Visitor.Trace(L);
  for L in InOrder do
    Visitor.Trace(L);
  Visitor.Trace(Current);
end;

function RunnerOf(Window: TDOMWindow): TScriptRunner;
begin
  Result := TScriptRunner(Window.Parts['scripts']);
  if Result = nil then
  begin
    Result := TScriptRunner.Create;
    Window.Parts['scripts'] := Result;
  end;
end;

function LoaderOf(Element: TElement): TScriptLoader;
begin
  Result := nil;
  if Element is THTMLScriptElement then
    Result := THTMLScriptElement(Element).Loader
  else if Element is TSVGScriptElement then
    Result := TSVGScriptElement(Element).Loader;
end;

function CurrentScript(Document: TDocument): TElement;
begin
  Result := nil;
  if (Document.Window <> nil) and (TDOMWindow(Document.Window).Document = Document) then
    Result := RunnerOf(TDOMWindow(Document.Window)).Current;
end;

{ --- TScriptLoader --- }

constructor TScriptLoader.Create(AElement: TElement);
begin
  Element := AElement;
  ForceAsync := True;
  Error := UndefinedValue;
end;

procedure TScriptLoader.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
  Visitor.Trace(ParserDocument);
  Visitor.Trace(Window);
  Visitor.TraceValue(Module);
  Visitor.TraceValue(Error);
end;

function KindOf(Element: TElement): TScriptKind;
var
  Kind, Language: TAtomicString;
  S: UnicodeString;
begin
  Kind := Element.GetAttribute(kTypeAttr);
  Language := NullAtom;
  if Element.IsHTMLElement then
    Language := Element.GetAttribute(kLanguageAttr);
  if Element.HasAttribute(kTypeAttr) then
  begin
    if Kind.IsEmpty then
      Exit(TScriptKind.kClassic);
    S := ToAsciiLowerString(StripLeadingAndTrailingHTMLSpaces(Kind));
  end
  else if Language.IsEmpty then
    Exit(TScriptKind.kClassic)
  else
    S := 'text/' + ToAsciiLowerString(Language);
  if IsJavaScriptMimeType(UTF8Encode(S)) then
    Exit(TScriptKind.kClassic);
  if S = 'module' then
    Exit(TScriptKind.kModule);
  if S = 'importmap' then
    Exit(TScriptKind.kImportMap);
  Result := TScriptKind.kNone;
end;

{ <script for=window event=onload> is of another time }
function IsForSomethingElse(Element: TElement): Boolean;
var
  S: UnicodeString;
begin
  if not Element.HasAttribute(kForAttr) or not Element.HasAttribute(kEventAttr) then
    Exit(False);
  S := ToAsciiLowerString(StripLeadingAndTrailingHTMLSpaces(Element.GetAttribute(kForAttr)));
  if S <> 'window' then
    Exit(True);
  S := ToAsciiLowerString(StripLeadingAndTrailingHTMLSpaces(Element.GetAttribute(kEventAttr)));
  Result := (S <> 'onload') and (S <> 'onload()');
end;

function SourceOf(Element: TElement; out Source: UnicodeString): Boolean;
begin
  Source := '';
  if Element.IsHTMLElement then
  begin
    Result := Element.HasAttribute(kSrcAttr);
    Source := Element.GetAttribute(kSrcAttr);
    Exit;
  end;
  Result := Element.HasAttribute(kHrefAttr);
  Source := Element.GetAttribute(kHrefAttr);
  if not Result then
  begin
    Result := Element.HasAttribute(kXLinkHrefAttr);
    Source := Element.GetAttribute(kXLinkHrefAttr);
  end;
end;

function RequestOfModules(Element: TElement; const Url: TGURL): TFetchRequest;
begin
  Result := RequestOf(Element, Url);
  Result.Mode := TFetchMode.kCors;
  Result.Credentials := TFetchCredentials.kSameOrigin;
  if ToAsciiLowerString(Element.GetAttribute(kCrossoriginAttr)) = 'use-credentials' then
    Result.Credentials := TFetchCredentials.kInclude;
end;

procedure TScriptLoader.Prepare(Parser: THTMLDocumentParser);
var
  FromParser: TDocument;
  Source, S: UnicodeString;
  IsAsync, IsDefer: Boolean;
  T: TErrorTask;
  U: TGURL;
  Answer: TFetched;
  Runner: TScriptRunner;
  Task: TScriptTask;
  Charset: RawByteString;
  Before: Double;
begin
  if AlreadyStarted then
    Exit;
  FromParser := ParserDocument;
  ParserDocument := nil;
  IsAsync := Element.HasAttribute(kAsyncAttr);
  if (FromParser <> nil) and not IsAsync then
    ForceAsync := True;
  S := Element.OwnText;
  IsExternal := SourceOf(Element, Source);
  if (not IsExternal and (S = '')) or not Element.IsConnected then
    Exit;
  Kind := KindOf(Element);
  if Kind = TScriptKind.kNone then
    Exit;
  if FromParser <> nil then
  begin
    ParserDocument := FromParser;
    IsParserInserted := True;
    ForceAsync := False;
  end;
  AlreadyStarted := True;
  if (FromParser <> nil) and (FromParser <> Element.GetDocument) then
    Exit;
  Window := WindowOf(Element);
  if (Window = nil) or not Window.IsShown or (Window.Document <> Element.GetDocument) or not Window.MayRunScripts then
    Exit;
  if (Kind = TScriptKind.kClassic) and Element.IsHTMLElement and Element.HasAttribute(kNomoduleAttr) then
    Exit;
  if (Kind = TScriptKind.kClassic) and Element.IsHTMLElement and IsForSomethingElse(Element) then
    Exit;
  Url := UrlText(BaseUrl(Element.GetDocument));
  Text := S;
  IsFailed := False;
  Before := SumOfDelays;
  if IsExternal then
  begin
    U := GURL;
    if Kind <> TScriptKind.kImportMap then
      if StripLeadingAndTrailingHTMLSpaces(Source) <> '' then
        U := CompleteUrl(Element.GetDocument, StripLeadingAndTrailingHTMLSpaces(Source));
    if not U.IsValid then
    begin
      T := TErrorTask.Create;
      T.Element := Element;
      PostTask(T);
      Exit;
    end;
    Url := UrlText(U);
    if Kind = TScriptKind.kModule then
    begin
      Module := FetchModuleGraph(Window, RequestOfModules(Element, U), IsBroken, Error);
      IsFailed := (Module = 0) and not IsBroken;
    end
    else
    begin
      Charset := UTF8Encode(UnicodeString(Element.GetAttribute(kCharsetAttr)));
      if Charset = '' then
        Charset := UTF8Encode(Element.GetDocument.CharacterSet);
      IsFailed := not Fetch(RequestOf(Element, U), Answer) or not Answer.IsOk;
      if not IsFailed then
      begin
        S := UnicodeString(Answer.MimeType);
        { what is surely something else does not run }
        IsFailed := (Copy(S, 1, 6) = 'image/') or (Copy(S, 1, 6) = 'audio/') or (Copy(S, 1, 6) = 'video/') or
          (S = 'text/csv');
        Text := Answer.Text(TResourceContentType.kPlainText, Charset);
        { what it imports is looked for from where it came }
        if Answer.IsRedirected and (Answer.Kind <> TAnswerKind.kOpaque) then
          Url := UrlText(Answer.Url);
      end;
    end;
  end
  else if Kind = TScriptKind.kModule then
  begin
    Module := InlineModule(Window, Text, Url, RequestOfModules(Element, GURL(Url)), IsBroken, Error);
    IsFailed := (Module = 0) and not IsBroken;
  end
  else
  begin
    { these run here }
    IsReady := True;
    if Kind = TScriptKind.kImportMap then
      AddImportMap(Window, Text, Url)
    else
    begin
      Url := Window.Document.Url;
      Execute;
    end;
    Exit;
  end;
  IsDefer := Element.HasAttribute(kDeferAttr) or (Kind = TScriptKind.kModule);
  Runner := RunnerOf(Window);
  Task := TScriptTask.Create;
  Task.Loader := Self;
  if IsAsync or ForceAsync then
  begin
    Task.RunsNow := True;
    Window.AddBlocker;
  end
  else if not IsParserInserted then
  begin
    Insert(Self, Runner.InOrder, Length(Runner.InOrder));
    Window.AddBlocker;
  end
  else if IsDefer then
    Insert(Self, Runner.Deferred, Length(Runner.Deferred))
  else if Parser <> nil then
  begin
    Parser.BlockedBy := Element;
    Task.Parser := Parser;
  end
  else
  begin
    { a page of XML waits here }
    Execute;
    Exit;
  end;
  PostTask(Task, SumOfDelays - Before);
end;

procedure TScriptLoader.Execute;
var
  Before: TElement;
  Runner: TScriptRunner;
  Value: TTagged;
  W: TDOMWindow;
  IgnoresWrites: Boolean;
begin
  W := Window;
  if not W.IsShown or (Element.GetDocument <> W.Document) then
    Exit;
  if IsFailed then
  begin
    Element.Fire('error');
    Exit;
  end;
  Runner := RunnerOf(W);
  Before := Runner.Current;
  { while the parser waits, what it writes comes right behind it. What others write would replace the page }
  IgnoresWrites := (Kind = TScriptKind.kModule) or (IsExternal and ((W.Parser = nil) or (W.Parser.Level = 0)));
  Inc(W.IgnoredWrites, Ord(IgnoresWrites));
  if Kind = TScriptKind.kClassic then
  begin
    Runner.Current := nil;
    if not Element.IsInShadow then
      Runner.Current := Element;
    RunClassicScript(W, Text, Url, Value);
  end
  else
  begin
    Runner.Current := nil;
    if IsBroken then
      ReportError(W.Realm, Error)
    else
      RunModule(W, Module);
  end;
  Dec(W.IgnoredWrites, Ord(IgnoresWrites));
  Runner.Current := Before;
  Text := '';
  if IsExternal and W.IsShown then
    Element.Fire('load');
end;

procedure ExecuteBlocking(Parser: THTMLDocumentParser; Script: TElement);
begin
  LoaderOf(Script).Execute;
end;

procedure TScriptTask.Run;
var
  W: TDOMWindow;
  Runner: TScriptRunner;
  L: TScriptLoader;
begin
  W := Loader.Window;
  Loader.IsReady := True;
  if not W.IsShown or (W.Document <> Loader.Element.GetDocument) and (Parser = nil) then
  begin
    if W.IsShown and (RunsNow or (Parser = nil)) then
      W.RemoveBlocker;
    Exit;
  end;
  if Parser <> nil then
  begin
    if not Parser.IsStopped then
      Parser.Resume(ExecuteBlocking);
    Exit;
  end;
  if RunsNow then
  begin
    Loader.Execute;
    if W.IsShown then
      W.RemoveBlocker;
    Exit;
  end;
  Runner := RunnerOf(W);
  while (Runner.InOrder <> nil) and Runner.InOrder[0].IsReady do
  begin
    L := Runner.InOrder[0];
    Delete(Runner.InOrder, 0, 1);
    L.Execute;
    if not W.IsShown then
      Exit;
    W.RemoveBlocker;
  end;
  if W.Stage = TLoadStage.kDeferred then
    W.DeferredDone;
end;

{ one after the other; each of them runs in a task of its own }
procedure RunNextDeferred(Window: TDOMWindow);
var
  Runner: TScriptRunner;
  L: TScriptLoader;
begin
  Runner := RunnerOf(Window);
  if (Runner.Deferred = nil) or not Runner.Deferred[0].IsReady then
    Exit;
  L := Runner.Deferred[0];
  Delete(Runner.Deferred, 0, 1);
  L.Execute;
  if Window.IsShown then
    Window.DeferredDone;
end;

function HasDeferred(Window: TDOMWindow): Boolean;
var
  Runner: TScriptRunner;
begin
  Runner := RunnerOf(Window);
  Result := Runner.Deferred <> nil;
  if Result and Runner.Deferred[0].IsReady then
    Window.Post(RunNextDeferred);
end;

{ --- the elements --- }

procedure ScriptOfParser(Parser: THTMLDocumentParser; Script: TElement);
var
  L: TScriptLoader;
begin
  L := LoaderOf(Script);
  if (L = nil) or (WindowOf(Script) = nil) then
    Exit;
  CheckpointIfIdle;
  L.ParserDocument := Parser.Document;
  L.Prepare(Parser);
end;

procedure ScriptOfXML(Script: TElement);
var
  L: TScriptLoader;
begin
  L := LoaderOf(Script);
  if (L = nil) or (WindowOf(Script) = nil) then
    Exit;
  CheckpointIfIdle;
  L.ParserDocument := Script.GetDocument;
  L.Prepare(nil);
end;

{ the parser will say when all of it is there }
function IsBeingRead(Element: TElement): Boolean;
begin
  Result := Element.GetFlag(kCreatedByParserFlag) and not Element.GetFlag(kIsFinishedParsingChildrenFlag);
end;

procedure MayHaveBecomeReady(Element: TElement);
var
  L: TScriptLoader;
begin
  L := LoaderOf(Element);
  if (L = nil) or L.AlreadyStarted or (L.ParserDocument <> nil) or not Element.IsConnected or
    (Element = JustParsed) or IsBeingRead(Element) then
    Exit;
  L.Prepare(nil);
end;

constructor THTMLScriptElement.Create(const Name: TQualifiedName; ADocument: TDocument);
begin
  inherited;
  Loader := TScriptLoader.Create(Self);
end;

procedure THTMLScriptElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Loader);
end;

procedure THTMLScriptElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  MayHaveBecomeReady(Self);
end;

procedure THTMLScriptElement.ChildrenChanged;
begin
  inherited ChildrenChanged;
  if IsTaking <> Self then
    MayHaveBecomeReady(Self);
end;

procedure THTMLScriptElement.ChildrenInserted;
begin
  inherited ChildrenInserted;
  MayHaveBecomeReady(Self);
end;

procedure THTMLScriptElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (Name = kAsyncAttr) and (Loader <> nil) then
    Loader.ForceAsync := False;
  if (Name = kSrcAttr) and not IsNull then
    MayHaveBecomeReady(Self);
end;

procedure THTMLScriptElement.CopyStateTo(Copy: TNode);
begin
  inherited CopyStateTo(Copy);
  THTMLScriptElement(Copy).Loader.AlreadyStarted := Loader.AlreadyStarted;
end;

constructor TSVGScriptElement.Create(const Name: TQualifiedName; ADocument: TDocument);
begin
  inherited;
  Loader := TScriptLoader.Create(Self);
end;

procedure TSVGScriptElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Loader);
end;

procedure TSVGScriptElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  MayHaveBecomeReady(Self);
end;

procedure TSVGScriptElement.ChildrenChanged;
begin
  inherited ChildrenChanged;
  if IsTaking <> Self then
    MayHaveBecomeReady(Self);
end;

procedure TSVGScriptElement.ChildrenInserted;
begin
  inherited ChildrenInserted;
  MayHaveBecomeReady(Self);
end;

procedure TSVGScriptElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if ((Name = kHrefAttr) or (Name = kXLinkHrefAttr)) and not IsNull then
    MayHaveBecomeReady(Self);
end;

procedure TSVGScriptElement.CopyStateTo(Copy: TNode);
begin
  inherited CopyStateTo(Copy);
  TSVGScriptElement(Copy).Loader.AlreadyStarted := Loader.AlreadyStarted;
end;

{ those of innerHTML never run }
procedure Mark(Fragment: TContainerNode; RunsScripts: Boolean);
var
  E: TElement;
begin
  E := NextElement(Fragment, Fragment);
  while E <> nil do
  begin
    if LoaderOf(E) <> nil then
    begin
      LoaderOf(E).AlreadyStarted := not RunsScripts;
      E.SetFlag(kIsFinishedParsingChildrenFlag);
    end;
    E := NextElement(E, Fragment);
  end;
end;

{ --- for scripts --- }

procedure GetSource(C: TCall); begin C.ReturnText(UrlAttribute(TElement(C.This), kSrcAttr)); end;
procedure GetText(C: TCall); begin C.ReturnText(TElement(C.This).OwnText); end;
procedure GetTextContent(C: TCall); begin C.ReturnText(TElement(C.This).TextContent); end;
procedure SetTextOf(C: TCall); begin TElement(C.This).SetTextContent(TextOf(C.Args[0]^)); end;

procedure SetSource(C: TCall);
begin
  TElement(C.This).SetAttribute(kSrcAttr, TAtomicString.Create(TextOf(C.Args[0]^)));
end;

procedure GetAsync(C: TCall);
begin
  C.ReturnFlag(TElement(C.This).HasAttribute(kAsyncAttr) or LoaderOf(TElement(C.This)).ForceAsync);
end;

procedure SetAsync(C: TCall);
begin
  LoaderOf(TElement(C.This)).ForceAsync := False;
  SetBooleanAttribute(TElement(C.This), kAsyncAttr, C.Flag(0));
end;

procedure Supports(C: TCall);
begin
  C.ReturnFlag((C.Text(0) = 'classic') or (C.Text(0) = 'module') or (C.Text(0) = 'importmap') or
    (C.Text(0) = 'speculationrules'));
end;

procedure RegisterScriptElements;
begin
  HTMLElementClasses[kScriptTag] := THTMLScriptElement;
  SVGElementClasses[TSVGTag.kSVGScriptTag] := TSVGScriptElement;
  ScriptIsRead := ScriptOfParser;
  XMLScriptIsRead := ScriptOfXML;
  RunDeferred := HasDeferred;
  MarkScripts := Mark;
  Attribute(HTMLScriptElement_src, GetSource, SetSource);
  Attribute(HTMLScriptElement_text, GetText, SetTextOf);
  Attribute(HTMLScriptElement_textContent, GetTextContent, SetTextOf);
  Attribute(HTMLScriptElement_innerText, GetTextContent, SetTextOf);
  Attribute(HTMLScriptElement_async, GetAsync, SetAsync);
  Attribute(SVGScriptElement_async, GetAsync, SetAsync);
  Method(HTMLScriptElement_supports, Supports);
end;

end.
