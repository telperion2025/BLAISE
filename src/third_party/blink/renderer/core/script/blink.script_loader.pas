{ blink.script_loader - script elements: which of them run, and when. After Chromium 150's
  third_party/blink/renderer/core/script/script_loader.*, script_runner.*, html_parser_script_runner.*,
  core/html/html_script_element.* and core/svg/svg_script_element.*. Copyright 1999-2009 Lars Knoll, Antti Koivisto,
  Dirk Mueller, Apple Inc., Nikolas Zimmermann, 2010 Google Inc., The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here: no speculation rules, no integrity, no Content Security Policy. Scripts do not wait for style
  sheets, as those are there at once. }
unit blink.script_loader;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  v8.objects, blink.heap, blink.atomic_string, blink.qualified_name, blink.script_wrappable, blink.dom,
  blink.local_frame, blink.html_document_parser, blink.fetcher;

type
  { By the attribute type. kNone is data that only looks like a script: it never runs. }
  TScriptKind = (kNone, kClassic, kModule, kImportMap);

  { what a script element knows of itself }
  TScriptLoader = class(TScriptWrappable)
  public
    Element: TElement;
    { it was made by the parser of this one, and has not been looked at since }
    ParserDocument: TDocument;
    { The flags of the standard. AlreadyStarted: it has run or will run, so it never does so again. ForceAsync: a script
      made by another script runs as soon as it is there, unless the async property was set. IsReady: what it needs has
      come. }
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
    { looks at the answer, if there is one }
    procedure TakeAnswer(IsThere: Boolean; const Answer: TFetched);
    procedure FinishModule(const Asked: TFetchRequest);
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
  url.gurl, v8.roots, blink.string_functions, blink.event_loop, blink.text_resource_decoder, blink.idl,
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
    { of one that is still on its way when this is posted }
    Asked: TFetchRequest;
    IsComing: Boolean;
    { what it was for is done }
    IsDone: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { Sends the event error for a script with a wrong address. }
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

{ Kept with the window under the name scripts. }
function RunnerOf(Window: TDOMWindow): TScriptRunner;
begin
  Result := TScriptRunner(Window.Parts['scripts']);
  if Result = nil then
  begin
    Result := TScriptRunner.Create;
    Window.Parts['scripts'] := Result;
  end;
end;

{ Two classes have one: script in HTML and script in SVG. }
function LoaderOf(Element: TElement): TScriptLoader;
begin
  Result := nil;
  if Element is THTMLScriptElement then
    Result := THTMLScriptElement(Element).Loader
  else if Element is TSVGScriptElement then
    Result := TSVGScriptElement(Element).Loader;
end;

{ Only of a document that is shown. }
function CurrentScript(Document: TDocument): TElement;
begin
  Result := nil;
  if (Document.Window <> nil) and (TDOMWindow(Document.Window).Document = Document) then
    Result := RunnerOf(TDOMWindow(Document.Window)).Current;
end;

{ --- TScriptLoader --- }

{ ForceAsync goes away when the parser has made the element. }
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

{ What the attribute type means, or, if there is none, the attribute language of old. No type at all is a classic
  script. }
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

{ script for=window event=onload is of another time. All other values of these two mean that it does not run. }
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

{ In HTML it is src, in SVG href, with or without xlink. False if there is no such attribute. }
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

{ Modules are always asked for with CORS. }
function RequestOfModules(Element: TElement; const Url: TGURL): TFetchRequest;
begin
  Result := RequestOf(Element, Url);
  Result.Mode := TFetchMode.kCors;
  Result.Credentials := TFetchCredentials.kSameOrigin;
  if ToAsciiLowerString(Element.GetAttribute(kCrossoriginAttr)) = 'use-credentials' then
    Result.Credentials := TFetchCredentials.kInclude;
end;

procedure TScriptLoader.TakeAnswer(IsThere: Boolean; const Answer: TFetched);
var
  Charset: RawByteString;
  S: UnicodeString;
begin
  IsFailed := not IsThere or not Answer.IsOk;
  if IsFailed then
    Exit;
  { The attribute charset, or else the encoding of the page, if the server says nothing. }
  Charset := UTF8Encode(UnicodeString(Element.GetAttribute(kCharsetAttr)));
  if Charset = '' then
    Charset := UTF8Encode(Element.GetDocument.CharacterSet);
  S := UnicodeString(Answer.MimeType);
  { what is surely something else does not run }
  IsFailed := (Copy(S, 1, 6) = 'image/') or (Copy(S, 1, 6) = 'audio/') or (Copy(S, 1, 6) = 'video/') or
    (S = 'text/csv');
  Text := Answer.Text(TResourceContentType.kPlainText, Charset);
  { what it imports is looked for from where it came }
  if Answer.IsRedirected and (Answer.Kind <> TAnswerKind.kOpaque) then
    Url := UrlText(Answer.Url);
end;

{ The module and all that it imports are there. Inline modules have been made before. }
procedure TScriptLoader.FinishModule(const Asked: TFetchRequest);
begin
  if Module <> 0 then
    Module := FinishInlineModule(Window, Module, Asked, IsBroken, Error)
  else
    Module := FetchModuleGraph(Window, Asked, IsBroken, Error);
  IsFailed := (Module = 0) and not IsBroken;
end;

{ Prepare the script element, as the standard calls it: finds out whether it runs, gets its text, and puts it into the
  line in which it belongs. Many conditions end this; before AlreadyStarted is set, another try may follow later. }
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
  IsThere: Boolean;
  Before: Double;
begin
  if AlreadyStarted then
    Exit;
  { Put away for now: if it does not run this time, it counts as one that no parser has made. }
  FromParser := ParserDocument;
  ParserDocument := nil;
  IsAsync := Element.HasAttribute(kAsyncAttr);
  if (FromParser <> nil) and not IsAsync then
    ForceAsync := True;
  S := Element.OwnText;
  IsExternal := SourceOf(Element, Source);
  { Nothing to run yet. It may get a text later. }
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
  { From here on there is only this one chance. }
  AlreadyStarted := True;
  { A script has moved it to another document while it was being read. }
  if (FromParser <> nil) and (FromParser <> Element.GetDocument) then
    Exit;
  Window := WindowOf(Element);
  if (Window = nil) or not Window.IsShown or (Window.Document <> Element.GetDocument) or not Window.MayRunScripts then
    Exit;
  { For browsers that know no modules. }
  if (Kind = TScriptKind.kClassic) and Element.IsHTMLElement and Element.HasAttribute(kNomoduleAttr) then
    Exit;
  if (Kind = TScriptKind.kClassic) and Element.IsHTMLElement and IsForSomethingElse(Element) then
    Exit;
  Url := UrlText(BaseUrl(Element.GetDocument));
  Text := S;
  IsFailed := False;
  Before := SumOfDelays;
  Task := TScriptTask.Create;
  Task.Loader := Self;
  { First the way of a script with an address. Import maps cannot have one. }
  if IsExternal then
  begin
    U := GURL;
    if Kind <> TScriptKind.kImportMap then
      if StripLeadingAndTrailingHTMLSpaces(Source) <> '' then
        U := CompleteUrl(Element.GetDocument, StripLeadingAndTrailingHTMLSpaces(Source));
    { The event comes in a task, so that a script can still put a listener there. }
    if not U.IsValid then
    begin
      T := TErrorTask.Create;
      T.Element := Element;
      PostTask(T);
      Exit;
    end;
    Url := UrlText(U);
    { Module 0 without IsBroken: something could not be got. }
    if Kind = TScriptKind.kModule then
    begin
      Task.Asked := RequestOfModules(Element, U);
      Task.IsComing := GraphComesLater(Window, 0, Task.Asked, TModuleType.kJavaScript, Task);
      if not Task.IsComing then
        FinishModule(Task.Asked);
    end
    else
    begin
      Task.Asked := RequestOf(Element, U);
      Task.IsComing := FetchLater(Task.Asked, Task);
      if not Task.IsComing then
      begin
        IsThere := Fetch(Task.Asked, Answer);
        TakeAnswer(IsThere, Answer);
      end;
    end;
  end
  { A module in the page. What it imports has to be got, so it does not run here. }
  else if Kind = TScriptKind.kModule then
  begin
    Task.Asked := RequestOfModules(Element, GURL(Url));
    Module := MakeInlineModule(Window, Text, Url, Task.Asked, IsBroken, Error);
    if not IsBroken then
      Task.IsComing := GraphComesLater(Window, Module, Task.Asked, TModuleType.kJavaScript, Task);
    if not IsBroken and not Task.IsComing then
      FinishModule(Task.Asked);
  end
  else
  begin
    { these run here }
    { Classic scripts and import maps with their text in the page. }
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
  { Now into which line it goes. Modules wait for the whole page by themselves. }
  IsDefer := Element.HasAttribute(kDeferAttr) or (Kind = TScriptKind.kModule);
  Runner := RunnerOf(Window);
  { As soon as it is there. The window waits for it before it says that it has loaded. }
  if IsAsync or ForceAsync then
  begin
    Task.RunsNow := True;
    Window.AddBlocker;
  end
  { Made by a script that has said async = false: in their order. }
  else if not IsParserInserted then
  begin
    Insert(Self, Runner.InOrder, Length(Runner.InOrder));
    Window.AddBlocker;
  end
  { When the page has been read. }
  else if IsDefer then
    Insert(Self, Runner.Deferred, Length(Runner.Deferred))
  { The usual script with src: the parser stops until it has run. }
  else if Parser <> nil then
  begin
    Parser.BlockedBy := Element;
    Task.Parser := Parser;
  end
  else
  begin
    { a page of XML waits here }
    if Task.IsComing then
    begin
      Task.Cancel;
      IsThere := Fetch(Task.Asked, Answer);
      TakeAnswer(IsThere, Answer);
    end;
    Execute;
    Exit;
  end;
  { otherwise it is posted when the script is there }
  if not Task.IsComing then
    PostTask(Task, SumOfDelays - Before);
end;

{ Runs what Prepare has got ready. }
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
  { It has not come: only the event. }
  if IsFailed then
  begin
    Element.Fire('error');
    Exit;
  end;
  Runner := RunnerOf(W);
  { Scripts can run in scripts, so what was there before is put back. }
  Before := Runner.Current;
  { while the parser waits, what it writes comes right behind it. What others write would replace the page }
  IgnoresWrites := (Kind = TScriptKind.kModule) or (IsExternal and ((W.Parser = nil) or (W.Parser.Level = 0)));
  Inc(W.IgnoredWrites, Ord(IgnoresWrites));
  if Kind = TScriptKind.kClassic then
  begin
    Runner.Current := nil;
    { document.currentScript does not tell about shadow trees, nor about modules. }
    if not Element.IsInShadow then
      Runner.Current := Element;
    RunClassicScript(W, Text, Url, Value);
  end
  else
  begin
    Runner.Current := nil;
    { A mistake in the text of a module is told like an error while it runs. }
    if IsBroken then
      ReportError(W.Realm, Error)
    else
      RunModule(W, Module);
  end;
  Dec(W.IgnoredWrites, Ord(IgnoresWrites));
  Runner.Current := Before;
  { It is not needed again. Only a script with an address has the event load. }
  Text := '';
  if IsExternal and W.IsShown then
    Element.Fire('load');
end;

{ The parser calls this for the script that it has waited for. }
procedure ExecuteBlocking(Parser: THTMLDocumentParser; Script: TElement);
begin
  LoaderOf(Script).Execute;
end;

{ What was asked for has come. Depending on its line, the parser goes on, the script runs, or all those run that are
  ready in their order. }
procedure TScriptTask.Run;
var
  W: TDOMWindow;
  Runner: TScriptRunner;
  L: TScriptLoader;
  Answer: TFetched;
  IsThere: Boolean;
begin
  { It is called once more for a file that a module needs, although another module has brought the same one before and
    all has been done since. }
  if IsDone then
    Exit;
  W := Loader.Window;
  if IsComing and W.IsShown and (Loader.Kind = TScriptKind.kModule) then
  begin
    if GraphComesLater(W, Loader.Module, Asked, TModuleType.kJavaScript, Self) then
      Exit;
    Loader.FinishModule(Asked);
  end
  else if IsComing and W.IsShown then
  begin
    { somebody else may have taken the answer }
    if FetchLater(Asked, Self) then
      Exit;
    IsThere := Fetch(Asked, Answer);
    Loader.TakeAnswer(IsThere, Answer);
  end;
  IsDone := True;
  Loader.IsReady := True;
  { The page is another one by now: nothing runs, but the window must not wait for it. }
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
  { The first one may have been what the others behind it have waited for. }
  while (Runner.InOrder <> nil) and Runner.InOrder[0].IsReady do
  begin
    L := Runner.InOrder[0];
    Delete(Runner.InOrder, 0, 1);
    L.Execute;
    if not W.IsShown then
      Exit;
    W.RemoveBlocker;
  end;
  { The page has been read, and may have waited for this one. }
  if W.Stage = TLoadStage.kDeferred then
    W.DeferredDone;
end;

{ One after the other; each of them runs in a task of its own. }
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

{ The window asks this when the page has been read: are there any scripts left before DOMContentLoaded? }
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

{ The parser of HTML has read an end tag of a script. }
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

{ The same of that for XML, which does not wait for scripts. }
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

{ The parser will say when all of it is there. }
function IsBeingRead(Element: TElement): Boolean;
begin
  Result := Element.GetFlag(kCreatedByParserFlag) and not Element.GetFlag(kIsFinishedParsingChildrenFlag);
end;

{ It was put into the page, or got a text or an address: maybe it can run now. }
procedure MayHaveBecomeReady(Element: TElement);
var
  L: TScriptLoader;
begin
  L := LoaderOf(Element);
  { Not if the parser still has it, as that will say so itself. }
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

{ After all that was inserted together is in its place, so that a script finds the elements beside it. }
procedure THTMLScriptElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  MayHaveBecomeReady(Self);
end;

{ Taking children away does not make it run. }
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

{ Setting the attribute async, or taking it away, ends that it is async by itself. }
procedure THTMLScriptElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (Name = kAsyncAttr) and (Loader <> nil) then
    Loader.ForceAsync := False;
  if (Name = kSrcAttr) and not IsNull then
    MayHaveBecomeReady(Self);
end;

{ A copy of a script that has run does not run again. }
procedure THTMLScriptElement.CopyStateTo(Copy: TNode);
begin
  inherited CopyStateTo(Copy);
  THTMLScriptElement(Copy).Loader.AlreadyStarted := Loader.AlreadyStarted;
end;

{ The same as above for the element of SVG, which has another ancestor. }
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

{ Those of innerHTML never run; those of a fragment made by a Range do when they come into a page. }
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

{ script.src as a whole address. }
procedure GetSource(C: TCall); begin C.ReturnText(UrlAttribute(TElement(C.This), kSrcAttr)); end;
{ script.text: only what is in its own text nodes. }
procedure GetText(C: TCall); begin C.ReturnText(TElement(C.This).OwnText); end;
procedure GetTextContent(C: TCall); begin C.ReturnText(TElement(C.This).TextContent); end;
{ The value may be an object of Trusted Types, whose text counts. }
procedure SetTextOf(C: TCall); begin TElement(C.This).SetTextContent(TextOf(C.Args[0]^)); end;

procedure SetSource(C: TCall);
begin
  TElement(C.This).SetAttribute(kSrcAttr, TAtomicString.Create(TextOf(C.Args[0]^)));
end;

{ script.async is also true if it is only so by itself. }
procedure GetAsync(C: TCall);
begin
  C.ReturnFlag(TElement(C.This).HasAttribute(kAsyncAttr) or LoaderOf(TElement(C.This)).ForceAsync);
end;

procedure SetAsync(C: TCall);
begin
  LoaderOf(TElement(C.This)).ForceAsync := False;
  SetBooleanAttribute(TElement(C.This), kAsyncAttr, C.Flag(0));
end;

{ HTMLScriptElement.supports() }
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
