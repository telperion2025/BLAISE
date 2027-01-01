{ blink.modulator - the modules of a page: which text belongs to a name, and what they import from each other. After
  Chromium 150's third_party/blink/renderer/core/script/modulator_impl_base.*, import_map.* and
  core/loader/modulescript. Copyright 2017 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here: each time that a module comes, all that is there of its graph is walked through once more, to
  see what else is needed. A worker waits for its modules. There is one import map, that of the
  first script that has one before any module; more of them add what the first one does not have. }
unit blink.modulator;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.event_loop, blink.fetcher, blink.local_frame;

type
  { What the attribute type of an import says: import x from "y" with type "json". }
  TModuleType = (kJavaScript, kJSON, kText, kCSS, kInvalid);

{ A module with all that it imports. 0 if something of that cannot be had. IsBroken: there is an error in the text of
  one of them, which Error is, and which is to be told in place of running it. }
function FetchModuleGraph(Window: TDOMWindow; const Request: TFetchRequest; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
{ Makes a module of the text of an element. Nothing that it imports is there yet. Request: how it asks for that }
function MakeInlineModule(Window: TDOMWindow; const Text, Url: UnicodeString; const Request: TFetchRequest;
  out IsBroken: Boolean; out Error: TTagged): TTagged;
{ Gets all that this module imports, with an answer like that of FetchModuleGraph. }
function FinishInlineModule(Window: TDOMWindow; Module: TTagged; const Request: TFetchRequest; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
{ For a task that needs a module with all that it imports: that of Request, or Module if it is not 0. False if the
  functions above can give it at once. True if something is still on its way: then the task has to end. It runs again
  each time that something has come, and asks this once more. }
function GraphComesLater(Window: TDOMWindow; Module: TTagged; const Request: TFetchRequest; Kind: TModuleType;
  Task: TTask): Boolean;
{ it tells the page what goes wrong }
procedure RunModule(Window: TDOMWindow; Module: TTagged);
procedure AddImportMap(Window: TDOMWindow; const Text, BaseUrl: UnicodeString);
procedure InitializeModulator;

implementation

uses
  url.gurl, base.containers.span, base.strings.string_view, v8.contexts, v8.dictionary, v8.isolate, v8.js_objects,
  v8.messages, v8.builtins, v8.builtins_json, v8.install, v8.object_, v8.promise, v8.roots, v8.source_text_module,
  v8.string_, blink.css_style_sheet, blink.heap, blink.idl,
  blink.script_wrappable, blink.style_rule, blink.text_encoding, blink.v8_binding, blink.reflection,
  blink.script_controller;

type
  TMapping = record
    Name: UnicodeString;
    { '' if it is to lead nowhere }
    Url: UnicodeString;
  end;
  { Sorted, with the longest names first, as the longest one that fits wins. }
  TMappings = array of TMapping;

  { Names that lead somewhere else only for modules whose address begins with Prefix. }
  TScope = record
    Prefix: UnicodeString;
    Imports: TMappings;
  end;

  { Of the page, kept with the window under the name importmap. }
  TImportMap = class(TScriptWrappable)
  public
    Imports: TMappings;
    Scopes: array of TScope;
  end;

var
  ImportReaction, SettleReaction, RunReaction, ResolveId: LongInt;

{ --- names --- }

{ Is it an address, whole or relative? A bare name such as "vue" is neither, and only an import map can say what it
  means. }
function IsUrlLike(const S: UnicodeString; const Base: UnicodeString; out Url: UnicodeString): Boolean;
var
  U: TGURL;
begin
  if (Copy(S, 1, 1) = '/') or (Copy(S, 1, 2) = './') or (Copy(S, 1, 3) = '../') then
    U := GURL(Base).Resolve(SV(S))
  else
    U := GURL(S);
  Result := U.IsValid;
  Url := '';
  if Result then
    Url := UrlText(U);
end;

{ Looks for Name in one list of the map. IsNowhere: the map has it and says that there is nothing. }
function FindMapped(const Map: TMappings; const Name, AsUrl: UnicodeString; out Url: UnicodeString;
  out IsNowhere: Boolean): Boolean;
var
  M: TMapping;
  U: TGURL;
begin
  Result := False;
  IsNowhere := False;
  Url := '';
  { the longest ones come first }
  for M in Map do
    { The very name. }
    if M.Name = Name then
    begin
      Url := M.Url;
      IsNowhere := Url = '';
      Exit(True);
    end
    { Or the beginning of it, if that ends with a slash: then the rest is put behind the address. For names that are
      addresses this is only allowed if these have paths. }
    else if (M.Name[Length(M.Name)] = '/') and (Copy(Name, 1, Length(M.Name)) = M.Name) and
      ((AsUrl = '') or GURL(AsUrl).IsStandard) then
    begin
      Result := True;
      IsNowhere := M.Url = '';
      if IsNowhere then
        Exit;
      U := GURL(M.Url).Resolve(SV(Copy(Name, Length(M.Name) + 1, MaxInt)));
      Url := UrlText(U);
      { With .. the rest could lead out of the directory that the map has given. }
      IsNowhere := not U.IsValid or (Copy(Url, 1, Length(M.Url)) <> M.Url);
      Exit;
    end;
end;

{ The address that a name in an import leads to, seen from the module Base. '' if there is none, and then Why says it. }
function ResolveName(Window: TDOMWindow; const Name, Base: UnicodeString; out Why: UnicodeString): UnicodeString;
var
  Map: TImportMap;
  AsUrl, Normal: UnicodeString;
  I: LongInt;
  IsNowhere: Boolean;
begin
  Why := '';
  Normal := Name;
  if IsUrlLike(Name, Base, AsUrl) then
    Normal := AsUrl;
  Map := TImportMap(Window.Parts['importmap']);
  { First the scopes that Base is in, from the longest prefix to the shortest, and then the names for all. }
  if Map <> nil then
  begin
    for I := 0 to High(Map.Scopes) do
      if (Map.Scopes[I].Prefix = Base) or ((Map.Scopes[I].Prefix[Length(Map.Scopes[I].Prefix)] = '/') and
        (Copy(Base, 1, Length(Map.Scopes[I].Prefix)) = Map.Scopes[I].Prefix)) then
        if FindMapped(Map.Scopes[I].Imports, Normal, AsUrl, Result, IsNowhere) then
        begin
          if IsNowhere then
            Why := 'Failed to resolve module specifier "' + Name + '": the import map leads nowhere.';
          Exit;
        end;
    if FindMapped(Map.Imports, Normal, AsUrl, Result, IsNowhere) then
    begin
      if IsNowhere then
      begin
        Why := 'Failed to resolve module specifier "' + Name + '": the import map leads nowhere.';
        Result := '';
      end;
      Exit;
    end;
  end;
  { The map has nothing, or there is none: then it has to be an address itself. }
  Result := AsUrl;
  if Result = '' then
    Why := 'Failed to resolve module specifier "' + Name +
      '". Relative references must start with either "/", "./", or "../".';
end;

{ --- the ones that are known --- }

{ V8 gives the attributes as pairs of a name and a value in one array. }
function TypeFromAttributes(Attributes: TTagged): TModuleType;
var
  I: LongInt;
begin
  I := 0;
  Result := TModuleType.kJavaScript;
  while I < FixedArray(Attributes).Length do
  begin
    if not StringEquals(FixedArray(Attributes).Items[I], Str[sType]) then
      Exit(TModuleType.kInvalid);
    if StringEquals(FixedArray(Attributes).Items[I + 1], AsciiString('json')) then
      Result := TModuleType.kJSON
    else if StringEquals(FixedArray(Attributes).Items[I + 1], AsciiString('text')) then
      Result := TModuleType.kText
    else if StringEquals(FixedArray(Attributes).Items[I + 1], AsciiString('css')) then
      Result := TModuleType.kCSS
    else
      Exit(TModuleType.kInvalid);
    Inc(I, 2);
  end;
end;

{ The same address can be a module twice, as script and as JSON, so the type is part of the key. }
function KeyOfModule(const Url: UnicodeString; Kind: TModuleType): TTagged;
begin
  Result := Internalize(NewText(UnicodeString(Chr(48 + Ord(Kind))) + Url));
end;

{ The module map of the standard. 0 if it is not known, and null if it could not be had. }
function FindModule(const Url: UnicodeString; Kind: TModuleType): TTagged;
var
  Entry: LongInt;
begin
  if Native(TNativeSlot.sModuleMap) = UndefinedValue then
    SetNative(TNativeSlot.sModuleMap, NewDictionary(TInstanceType.NAME_DICTIONARY, 8));
  Entry := FindName(Native(TNativeSlot.sModuleMap), KeyOfModule(Url, Kind));
  if Entry < 0 then
    Exit(0);
  Result := FixedArray(Native(TNativeSlot.sModuleMap)).Items[Entry + kEntryValue];
end;

{ Module may also be null, or an array with the error that its text has. }
procedure KeepModule(const Url: UnicodeString; Kind: TModuleType; Module: TTagged);
begin
  SetNative(TNativeSlot.sModuleMap, AddName(Native(TNativeSlot.sModuleMap), KeyOfModule(Url, Kind), Module, 0));
end;

type
  { while one is got with all that it needs. In the page to which it belongs }
  TGraph = record
    Window: TDOMWindow;
    IsBroken, IsMissing: Boolean;
    { the first one }
    Error: TTagged;
    { how they are asked for }
    Request: TFetchRequest;
    { those that were there before and that it went through }
    Seen: array of TTagged;
    { who wants to run again when something comes, or nil if everything is to be waited for }
    Task: TTask;
    { something is still on its way }
    IsComing: Boolean;
  end;

  { One module that is on its way for a graph. }
  TArrival = class(TTask)
  public
    Target: TTask;
    Key: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { All of them, for all graphs. }
  TArrivals = class(TGarbageCollected)
  public
    List: array of TArrival;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Arrivals: TPersistent<TArrivals>;

procedure TArrival.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
end;

{ Several that come at the same time make the task run once. }
procedure TArrival.Run;
var
  I: LongInt;
begin
  for I := High(Arrivals.Obj.List) downto 0 do
    if Arrivals.Obj.List[I] = Self then
      Delete(Arrivals.Obj.List, I, 1);
  if not Target.IsCanceled and not Target.IsPosted then
    PostTask(Target);
end;

procedure TArrivals.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(List) do
    Visitor.Trace(List[I]);
end;

{ Asks for a module, or finds that the graph has asked for it before. False if the answer is there. }
function IsOnItsWay(Task: TTask; const Request: TFetchRequest; Kind: TModuleType): Boolean;
var
  A: TArrival;
  Key: UnicodeString;
  I: LongInt;
begin
  if not Assigned(OnStartFetch) then
    Exit(False);
  if Arrivals.Obj = nil then
    Arrivals.Obj := TArrivals.Create;
  Key := UnicodeString(Chr(48 + Ord(Kind))) + UrlText(Request.Url);
  for I := 0 to High(Arrivals.Obj.List) do
    if (Arrivals.Obj.List[I].Target = Task) and (Arrivals.Obj.List[I].Key = Key) then
      Exit(True);
  A := TArrival.Create;
  A.Target := Task;
  A.Key := Key;
  Result := FetchLater(Request, A);
  if Result then
    Insert(A, Arrivals.Obj.List, Length(Arrivals.Obj.List));
end;

{ Url and Policy are those of the module }
procedure FetchOthers(var Graph: TGraph; Module: TTagged; const Url: UnicodeString; const Policy: RawByteString);
  forward;

{ Keeps the first error only. }
procedure Break_(var Graph: TGraph; Error: TTagged);
begin
  if Graph.IsBroken then
    Exit;
  Graph.IsBroken := True;
  Graph.Error := Error;
end;

{ All of them have to be of a type: there are no other attributes. This is an error in the text of the module. }
procedure CheckAttributes(Module: TTagged);
var
  I, J: LongInt;
  Attributes: PFixedArray;
begin
  for I := 0 to ModuleRequests(Module).Length - 1 do
  begin
    Attributes := FixedArray(FixedArray(ModuleRequests(Module).Items[I]).Items[2]);
    for J := 0 to Attributes.Length div 2 - 1 do
      if not StringEquals(Attributes.Items[2 * J], Str[sType]) then
        Throw(NewSyntaxError('Invalid attribute key "' + ToUnicodeString(Attributes.Items[2 * J]) + '".'));
  end;
end;

{ The address of import number Index. '' if it has none: Error is then why. V8 keeps name, place and attributes of each.
  }
function RequestOfModule(const Graph: TGraph; Module: TTagged; Index: LongInt; const Url: UnicodeString;
  out Kind: TModuleType; out Error: UnicodeString): UnicodeString;
var
  Request: PFixedArray;
begin
  Request := FixedArray(ModuleRequests(Module).Items[Index]);
  Kind := TypeFromAttributes(Request.Items[2]);
  Result := ResolveName(Graph.Window, ToUnicodeString(Request.Items[0]), Url, Error);
  if Kind = TModuleType.kInvalid then
  begin
    Result := '';
    Error := '"' + ToUnicodeString(Request.Items[0]) + '" is not a valid module type.';
  end;
end;

{ Makes a module of a text. False if that is wrong, or if one of those that it names has no address or no type. }
function MakeModule(var Graph: TGraph; const Text, Url: UnicodeString; Kind: TModuleType; out Module: TTagged): Boolean;
var
  Made: TTagged;

  { The usual kind. All names are looked at now, so that a wrong one is an error before anything runs. }
  procedure MakeScript;
  var
    I: LongInt;
    Other: TModuleType;
    Why: UnicodeString;
  begin
    Made := NewSourceTextModule(NewText(Text), NewText(Url));
    CheckAttributes(Made);
    for I := 0 to ModuleRequests(Made).Length - 1 do
      if RequestOfModule(Graph, Made, I, Url, Other, Why) = '' then
        Throw(NewTypeError(Why));
  end;

  { A style sheet as an object, which scripts can then put into adoptedStyleSheets. }
  procedure MakeStyleSheet;
  var
    Sheet: TCSSStyleSheet;
  begin
    Sheet := TCSSStyleSheet.Create(TStyleSheetContents.Create(NewSheetContext(Graph.Window.Document, GURL(Url))), nil);
    Sheet.ConstructorDocument := Graph.Window.Document;
    Sheet.ReplaceText(Text);
    Made := NewSyntheticModule(NewText(Url), Graph.Window.Realm.Wrap(Sheet));
  end;

  { JSON, text and style sheets have only one export, the default one. }
  procedure Run;
  begin
    case Kind of
      TModuleType.kJSON: Made := NewSyntheticModule(NewText(Url), ParseJSON(NewText(Text)));
      TModuleType.kText: Made := NewSyntheticModule(NewText(Url), NewText(Text));
      TModuleType.kCSS: MakeStyleSheet;
    else
      MakeScript;
    end;
  end;

begin
  { What V8 throws is caught here and stays as the exception that was caught. }
  Made := 0;
  Result := TryRun(Run);
  Module := Made;
end;

{ One that was got before may need others that were not there then. Those that have been linked already had all. }
procedure FetchAgain(var Graph: TGraph; Module: TTagged);
var
  Other: TTagged;
begin
  if not (ModuleOf(Module).Status in [TModuleStatus.kUnlinked]) then
    Exit;
  for Other in Graph.Seen do
    if Other = Module then
      Exit;
  Insert(Module, Graph.Seen, Length(Graph.Seen));
  FetchOthers(Graph, Module, ToUnicodeString(ModuleOf(Module).Name), Graph.Request.ReferrerPolicy);
end;

{ application/json, text/json and all that ends in +json. }
function IsJSONMimeType(const S: RawByteString): Boolean;
var
  I, Slash: LongInt;
begin
  if (S = 'application/json') or (S = 'text/json') then
    Exit(True);
  Slash := Pos('/', S);
  Result := (Slash > 1) and (Length(S) >= Slash + 5) and (Copy(S, Length(S) - 4, 5) = '+json');
  for I := 1 to Length(S) do
    Result := Result and ((I = Slash) or (S[I] in ['0'..'9', 'A'..'Z', 'a'..'z', '!', '#', '$', '%', '&', '''', '*',
      '+', '-', '.', '^', '_', '`', '|', '~']));
end;

{ They are always in UTF-8, whatever the server says. A mark at the beginning that says so is not part of the text. }
function TextOfModule(const Answer: TFetched): UnicodeString;
begin
  Result := Utf8Encoding.Decode(AsByteSpan(Answer.Body));
  if (Result <> '') and (Result[1] = #$FEFF) then
    Delete(Result, 1, 1);
end;

{ One module and all that it needs. Request has the address and who asks. What has been got before is not asked for
  again, which is also what ends circles of imports. }
procedure FetchOne(var Graph: TGraph; Request: TFetchRequest; Kind: TModuleType);
var
  Answer: TFetched;
  Module, Error: TTagged;
  Url: UnicodeString;
  Policy: RawByteString;
  IsRight: Boolean;
begin
  Url := UrlText(Request.Url);
  Module := FindModule(Url, Kind);
  { workers have no style sheets }
  if (Kind = TModuleType.kCSS) and (Graph.Window.IdlInterface <> iWindow) then
    Module := NullValue;
  { It could not be had before, and is not tried again. }
  if Module = NullValue then
    Graph.IsMissing := True;
  if Module <> 0 then
  begin
    { an error in its text is there once more }
    if (Module <> NullValue) and not (TypeOf(Module) in [TInstanceType.SOURCE_TEXT_MODULE,
      TInstanceType.SYNTHETIC_MODULE]) then
      Break_(Graph, FixedArray(Module).Items[0])
    else if (Module <> NullValue) and (Kind = TModuleType.kJavaScript) then
      FetchAgain(Graph, Module);
    Exit;
  end;
  { What it would like to get. Servers may look at that. }
  case Kind of
    TModuleType.kJSON: AddHeader(Request.Headers, 'Accept', 'application/json,*/*;q=0.5');
    TModuleType.kCSS: AddHeader(Request.Headers, 'Accept', 'text/css,*/*;q=0.1');
  end;
  if (Graph.Task <> nil) and IsOnItsWay(Graph.Task, Request, Kind) then
  begin
    Graph.IsComing := True;
    Exit;
  end;
  { It has to come, and as the type that was asked for: a server that sends HTML with status 200 must not run as a
    script. }
  IsRight := Fetch(Request, Answer) and Answer.IsOk;
  if IsRight then
    case Kind of
      TModuleType.kJavaScript: IsRight := IsJavaScriptMimeType(Answer.MimeType);
      TModuleType.kJSON: IsRight := IsJSONMimeType(Answer.MimeType);
      TModuleType.kCSS: IsRight := Answer.MimeType = 'text/css';
    end;
  if not IsRight then
  begin
    KeepModule(Url, Kind, NullValue);
    Graph.IsMissing := True;
    Exit;
  end;
  { Its text is wrong. The error is kept in place of the module, so that it is the same object each time. }
  if not MakeModule(Graph, TextOfModule(Answer), UrlText(Answer.Url), Kind, Module) then
  begin
    Error := CaughtException;
    Break_(Graph, Error);
    KeepModule(Url, Kind, NewArrayOf([Error]));
    Exit;
  end;
  { In the map before its own imports are looked at, as these may lead back to it. }
  KeepModule(Url, Kind, Module);
  if Kind <> TModuleType.kJavaScript then
    Exit;
  { What it says itself about how it is named to others counts for its imports. }
  if FindHeader(Answer.Headers, 'Referrer-Policy', Policy) then
    Policy := TakePolicy(Policy);
  if Policy = '' then
    Policy := Request.ReferrerPolicy;
  FetchOthers(Graph, Module, UrlText(Answer.Url), Policy);
end;

{ All that Module imports, one after the other. For these the module is the one that asks. }
procedure FetchOthers(var Graph: TGraph; Module: TTagged; const Url: UnicodeString; const Policy: RawByteString);
var
  I: LongInt;
  Kind: TModuleType;
  Name, Why: UnicodeString;
  Request: TFetchRequest;

  { False if number I has no address. }
  function Next: Boolean;
  begin
    Name := RequestOfModule(Graph, Module, I, Url, Kind, Why);
    if Name = '' then
      Exit(False);
    Request := Graph.Request;
    Request.Url := GURL(Name);
    Request.Mode := TFetchMode.kCors;
    Request.ReferrerPolicy := Policy;
    if GURL(Url).IsStandard then
      Request.Referrer := GURL(Url);
    Result := True;
  end;

begin
  { first all of them are asked for, so that they come at the same time }
  if Assigned(OnStartFetch) then
    for I := 0 to ModuleRequests(Module).Length - 1 do
      if Next and (Kind = TModuleType.kJavaScript) and (FindModule(Name, Kind) = 0) then
        StartFetch(Request);
  for I := 0 to ModuleRequests(Module).Length - 1 do
  begin
    if not Next then
    begin
      Break_(Graph, NewTypeError(Why));
      Continue;
    end;
    FetchOne(Graph, Request, Kind);
  end;
end;

{ A graph with nothing found and nothing wrong yet. }
procedure BeginGraph(out Graph: TGraph; Window: TDOMWindow; const Request: TFetchRequest);
begin
  Graph.Window := Window;
  Graph.IsBroken := False;
  Graph.IsMissing := False;
  Graph.Error := UndefinedValue;
  Graph.Seen := nil;
  Graph.Request := Request;
  Graph.Task := nil;
  Graph.IsComing := False;
end;

{ One walk through all that is there. What has come since the last one goes into the map of modules, and what that
  imports is asked for. }
function GraphComesLater(Window: TDOMWindow; Module: TTagged; const Request: TFetchRequest; Kind: TModuleType;
  Task: TTask): Boolean;
var
  Graph: TGraph;
  Saved: TTagged;
begin
  if not Assigned(OnStartFetch) then
    Exit(False);
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  BeginGraph(Graph, Window, Request);
  Graph.Task := Task;
  if Module = 0 then
    FetchOne(Graph, Request, Kind)
  else
    FetchAgain(Graph, Module);
  CurrentNativeContext := Saved;
  Result := Graph.IsComing;
end;

{ Of a script with src. It runs in the page of Window, which need not be the one that is running now. }
function FetchModuleGraph(Window: TDOMWindow; const Request: TFetchRequest; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
var
  Graph: TGraph;
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  BeginGraph(Graph, Window, Request);
  FetchOne(Graph, Request, TModuleType.kJavaScript);
  Result := FindModule(UrlText(Request.Url), TModuleType.kJavaScript);
  CurrentNativeContext := Saved;
  { what is not there counts for more than what is wrong }
  IsBroken := Graph.IsBroken and not Graph.IsMissing;
  Error := Graph.Error;
  if Graph.IsMissing or (Result = NullValue) then
    Result := 0;
end;

{ Of a script with its text in the page. This module is in no map, so none can import it. }
function MakeInlineModule(Window: TDOMWindow; const Text, Url: UnicodeString; const Request: TFetchRequest;
  out IsBroken: Boolean; out Error: TTagged): TTagged;
var
  Graph: TGraph;
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  BeginGraph(Graph, Window, Request);
  if not MakeModule(Graph, Text, Url, TModuleType.kJavaScript, Result) then
    Break_(Graph, CaughtException);
  CurrentNativeContext := Saved;
  IsBroken := Graph.IsBroken;
  Error := Graph.Error;
end;

function FinishInlineModule(Window: TDOMWindow; Module: TTagged; const Request: TFetchRequest; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
var
  Graph: TGraph;
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  BeginGraph(Graph, Window, Request);
  FetchAgain(Graph, Module);
  CurrentNativeContext := Saved;
  IsBroken := Graph.IsBroken and not Graph.IsMissing;
  Error := Graph.Error;
  Result := Module;
  if Graph.IsMissing then
    Result := 0;
end;

{ --- what V8 asks for --- }

{ The page whose script is running. }
function WindowOfModule: TDOMWindow; inline;
begin
  Result := WindowOfRealm(CurrentRealm);
end;

{ V8 asks for a module when it links. All have been got before, so this only looks into the map. }
function Resolve(Module, Specifier, Attributes: TTagged): TTagged;
var
  Name, Why: UnicodeString;
begin
  Name := ResolveName(WindowOfModule, ToUnicodeString(Specifier), ToUnicodeString(ModuleOf(Module).Name), Why);
  Result := FindModule(Name, TypeFromAttributes(Attributes));
end;

{ import.meta.resolve. The address of the module is in the first slot of the function. }
function ResolveForScript(const A: TArguments): TTagged;
var
  Url, Why: UnicodeString;
begin
  Url := ResolveName(WindowOfModule, ToUnicodeString(ToString(A[0])), ToUnicodeString(ClosureSlot(A.Callee, 0)^), Why);
  if Url = '' then
    Throw(NewTypeError(Why));
  Result := NewText(Url);
end;

{ What import.meta has in it: url and resolve. }
procedure AddMeta(Module, Meta: TTagged);
var
  F: TTagged;
begin
  PutProperty(Meta, KeyOfName(InternalizeAscii('url')), ModuleOf(Module).Name);
  F := NewBuiltinClosure(ResolveId, InternalizeAscii('resolve'), 1, 1);
  ClosureSlot(F, 0)^ := ModuleOf(Module).Name;
  PutProperty(Meta, KeyOfName(InternalizeAscii('resolve')), F);
end;

{ Links and runs it. It may wait for something at its top level, so what becomes of it is known only later: RunReaction
  tells the page. }
procedure RunModule(Window: TDOMWindow; Module: TTagged);

  procedure Run;
  begin
    InstantiateModule(Module);
    Await(EvaluateModule(Module), RunReaction, Window.Realm.Context);
  end;

begin
  HoldMicrotasks;
  if not RunInRealm(Window.Realm, Run) then
    ReportCaught(Window.Realm);
  ReleaseMicrotasks;
end;

{ An error at the end is told like one of any other script. }
procedure ModuleHasRun(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    ReportError(RealmOfContext(Target), Value);
end;

{ --- import() --- }

type
  { What import() has asked for. It gets the module and all that this needs, and then the script goes on. }
  TImportTask = class(TTask)
  public
    Window: TDOMWindow;
    { the promise and the module, or, if IsBroken, an error }
    Promise, Module: TTagged;
    IsBroken: Boolean;
    { it is not all there yet. What is asked for, and as what }
    IsLoading: Boolean;
    { the promise is settled, or soon will be }
    IsDone: Boolean;
    Request: TFetchRequest;
    Kind: TModuleType;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    { Takes what has come. If something is missing, it waits for that. }
    procedure Load;
  end;

{ Links and runs the module of an import(), and then settles the promise. }
procedure RunImported(Promise, Module: TTagged);
var
  Answer: TTagged;

  procedure Run;
  begin
    InstantiateModule(Module);
    Answer := EvaluateModule(Module);
  end;

begin
  if TryRun(Run) then
    Await(Answer, SettleReaction, NewArrayOf([Promise, Module]))
  else
    RejectPromise(Promise, CaughtException);
end;

{ Promise and Module are values of V8. }
procedure TImportTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.TraceValue(Promise);
  Visitor.TraceValue(Module);
end;

procedure TImportTask.Load;
var
  Graph: TGraph;
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  BeginGraph(Graph, Window, Request);
  FetchOne(Graph, Request, Kind);
  IsBroken := Graph.IsBroken or Graph.IsMissing;
  if Graph.IsMissing then
    Module := NewTypeError('Failed to fetch dynamically imported module: ' + UrlText(Request.Url))
  else if Graph.IsBroken then
    Module := Graph.Error
  else
    Module := FindModule(UrlText(Request.Url), Kind);
  CurrentNativeContext := Saved;
end;

{ The page may have gone meanwhile. }
procedure TImportTask.Run;

  procedure Go;
  begin
    if IsBroken then
      RejectPromise(Promise, Module)
    else
      RunImported(Promise, Module);
  end;

begin
  { It is called once more for a file that it asked for, although another import has brought the same one before and all
    has been done since. }
  if IsDone or not Window.IsShown then
    Exit;
  if IsLoading then
  begin
    if GraphComesLater(Window, 0, Request, Kind, Self) then
      Exit;
    IsLoading := False;
    Load;
  end;
  IsDone := True;
  RunInRealm(Window.Realm, Go);
  CheckpointIfIdle;
end;

{ All is there already, so no task is needed: it goes on as soon as the script that called is done. }
procedure StartImport(Target, Value: TTagged; IsRejected: Boolean);
var
  Data: PFixedArray;
  Saved: TTagged;
begin
  Data := FixedArray(Target);
  Saved := CurrentNativeContext;
  CurrentNativeContext := Data.Items[2];
  RunImported(Data.Items[0], Data.Items[1]);
  CurrentNativeContext := Saved;
end;

{ import(). Gives back a promise in any case: whatever goes wrong rejects it. }
function Import(Referrer, Specifier, Attributes: TTagged): TTagged;
var
  Promise: TTagged;

  procedure Run;
  var
    Kind: TModuleType;
    Window: TDOMWindow;
    Base, Name, Why: UnicodeString;
    Request: TFetchRequest;
    IsKnown: Boolean;
    Before: Double;
    Task: TImportTask;
  begin
    Window := WindowOfModule;
    Kind := TypeFromAttributes(Attributes);
    if (Kind = TModuleType.kInvalid) or (Kind = TModuleType.kCSS) and (Window.IdlInterface <> iWindow) then
      Throw(NewTypeError('The type of the module is not known.'));
    Base := '';
    if IsString(Referrer) then
      Base := ToUnicodeString(Referrer);
    { Of a script in the page itself, or one without an address: that of the page. }
    if not GURL(Base).IsStandard then
      Base := UrlText(BaseUrl(Window.Document));
    Name := ResolveName(Window, ToUnicodeString(Specifier), Base, Why);
    if Name = '' then
      Throw(NewTypeError(Why));
    { Asked for by the module, or by the page if that has no address. }
    Request := TFetchRequest.Get(GURL(Name));
    Request.Origin := RawByteString(Window.Origin);
    Request.Referrer := PageThatAsks(Window);
    Request.Asker := CookieAskerOf(Window);
    if GURL(Base).IsStandard then
      Request.Referrer := GURL(Base);
    Request.ReferrerPolicy := Window.ReferrerPolicy;
    Request.Mode := TFetchMode.kCors;
    Request.Credentials := TFetchCredentials.kSameOrigin;
    Request.Destination := 'script';
    Task := TImportTask.Create;
    Task.Window := Window;
    Task.Promise := Promise;
    Task.Request := Request;
    Task.Kind := Kind;
    { If it was there before, the answer must not come later than that of anything else that is there already. }
    IsKnown := FindModule(Name, Kind) <> 0;
    Task.IsLoading := GraphComesLater(Window, 0, Request, Kind, Task);
    if Task.IsLoading then
      Exit;
    { All is read here and now, but the promise is settled only after as long as this would have taken. }
    Before := SumOfDelays;
    Task.Load;
    if not IsKnown then
      PostTask(Task, SumOfDelays - Before)
    else if Task.IsBroken then
      RejectPromise(Promise, Task.Module)
    else
      Await(UndefinedValue, ImportReaction, NewArrayOf([Promise, Task.Module, CurrentNativeContext]));
  end;

begin
  Promise := NewPromise;
  if not TryRun(Run) then
    RejectPromise(Promise, CaughtException);
  Result := Promise;
end;

{ The module has run: the promise is the object with its exports. }
procedure SettleImport(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    RejectPromise(FixedArray(Target).Items[0], Value)
  else
    ResolvePromise(FixedArray(Target).Items[0], ModuleNamespace(FixedArray(Target).Items[1]));
end;

{ --- import maps --- }

{ Puts a name at its place, the longest first. One that is there already stays, as the first map counts. }
procedure Put(var Map: TMappings; const Name, Url: UnicodeString);
var
  I: LongInt;
  M: TMapping;
begin
  I := 0;
  while (I < Length(Map)) and (Map[I].Name > Name) do
    Inc(I);
  if (I < Length(Map)) and (Map[I].Name = Name) then
    Exit;
  M.Name := Name;
  M.Url := Url;
  Insert(M, Map, I);
end;

{ Reads the text of a script of the type importmap. Errors are told to the page. }
procedure AddImportMap(Window: TDOMWindow; const Text, BaseUrl: UnicodeString);
var
  Map: TImportMap;

  procedure Fail(const S: UnicodeString);
  begin
    Throw(NewTypeError('Failed to parse import map: ' + S));
  end;

  { In the order in which they were written. }
  function KeysOf(Obj: TTagged): TTagged;
  begin
    Result := EnumerableKeys(Obj);
  end;

  { One list of names. A name or a value that makes no sense leads nowhere, but does no harm to the others. }
  procedure Read(Obj: TTagged; var Into: TMappings);
  var
    Keys, V: TTagged;
    I: LongInt;
    Name, Url, Target: UnicodeString;
  begin
    Keys := KeysOf(Obj);
    for I := 0 to FixedArray(Keys).Length - 1 do
    begin
      Name := ToUnicodeString(ToString(FixedArray(Keys).Items[I]));
      if Name = '' then
        Continue;
      V := GetProperty(Obj, ToString(FixedArray(Keys).Items[I]));
      if IsUrlLike(Name, BaseUrl, Url) then
        Name := Url;
      Target := '';
      if IsString(V) and IsUrlLike(ToUnicodeString(V), BaseUrl, Url) then
        Target := Url;
      { Whoever maps a directory has to give one. }
      if (Name[Length(Name)] = '/') and (Target <> '') and (Target[Length(Target)] <> '/') then
        Target := '';
      Put(Into, Name, Target);
    end;
  end;

  procedure Run;
  var
    Top, V, Keys, One: TTagged;
    I, J: LongInt;
    U: TGURL;
    Name: UnicodeString;
  begin
    { The map as a whole has to be an object with objects in it. }
    Top := ParseJSON(NewText(Text));
    if not IsReceiver(Top) or IsArray(Top) then
      Fail('top-level value needs to be a JSON object.');
    V := GetProperty(Top, InternalizeAscii('imports'));
    if V <> UndefinedValue then
    begin
      if not IsReceiver(V) or IsArray(V) then
        Fail('"imports" top-level key must be a JSON object.');
      Read(V, Map.Imports);
    end;
    V := GetProperty(Top, InternalizeAscii('scopes'));
    if V = UndefinedValue then
      Exit;
    if not IsReceiver(V) or IsArray(V) then
      Fail('"scopes" top-level key must be a JSON object.');
    Keys := KeysOf(V);
    for I := 0 to FixedArray(Keys).Length - 1 do
    begin
      One := GetProperty(V, ToString(FixedArray(Keys).Items[I]));
      if not IsReceiver(One) or IsArray(One) then
        Fail('the value of the scope is not a JSON object.');
      U := GURL(BaseUrl).Resolve(SV(ToUnicodeString(ToString(FixedArray(Keys).Items[I]))));
      { A scope that is no address is left out. }
      if not U.IsValid then
        Continue;
      { Scopes are sorted like the names. An older map may have it already, and then the names are added to that. }
      Name := UrlText(U);
      J := 0;
      while (J < Length(Map.Scopes)) and (Map.Scopes[J].Prefix > Name) do
        Inc(J);
      if (J = Length(Map.Scopes)) or (Map.Scopes[J].Prefix <> Name) then
      begin
        Insert(Default(TScope), Map.Scopes, J);
        Map.Scopes[J].Prefix := Name;
      end;
      Read(One, Map.Scopes[J].Imports);
    end;
  end;

begin
  Map := TImportMap(Window.Parts['importmap']);
  if Map = nil then
  begin
    Map := TImportMap.Create;
    Window.Parts['importmap'] := Map;
  end;
  if not RunInRealm(Window.Realm, Run) then
    ReportCaught(Window.Realm);
end;

{ Tells V8 whom to ask. }
procedure InitializeModulator;
begin
  ImportReaction := RegisterReaction(StartImport);
  SettleReaction := RegisterReaction(SettleImport);
  RunReaction := RegisterReaction(ModuleHasRun);
  ResolveId := RegisterBuiltin(ResolveForScript);
  ResolveModule := Resolve;
  ImportModuleDynamically := Import;
  InitializeImportMeta := AddMeta;
end;

end.
