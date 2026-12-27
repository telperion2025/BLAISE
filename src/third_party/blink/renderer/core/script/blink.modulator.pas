{ blink.modulator - the modules of a page: which text belongs to a name, and what they import from each other. After
  Chromium 150's third_party/blink/renderer/core/script/modulator_impl_base.*, import_map.* and
  core/loader/modulescript. Copyright 2017 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE.

  What is different here: a module and all that it imports are read at once. There is one import map, that of the
  first script that has one before any module; more of them add what the first one does not have. }
unit blink.modulator;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.local_frame;

{ a module with all that it imports. 0 if something of that cannot be had. IsBroken: an error in the text of one of
  them, which Error is, and which is to be told in place of running it }
function FetchModuleGraph(Window: TDOMWindow; const Url: UnicodeString; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
{ the same for the text of an element }
function InlineModule(Window: TDOMWindow; const Text, Url: UnicodeString; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
{ it tells the page what goes wrong }
procedure RunModule(Window: TDOMWindow; Module: TTagged);
procedure AddImportMap(Window: TDOMWindow; const Text, BaseUrl: UnicodeString);
procedure InitializeModulator;

implementation

uses
  url.gurl, base.strings.string_view, v8.contexts, v8.dictionary, v8.isolate, v8.js_objects, v8.messages,
  v8.builtins_json, v8.object_, v8.promise, v8.roots, v8.source_text_module, v8.string_, blink.heap,
  blink.fetcher, blink.text_resource_decoder, blink.script_wrappable, blink.v8_binding, blink.reflection,
  blink.script_controller;

type
  TModuleType = (kJavaScript, kJSON, kText, kInvalid);

  TMapping = record
    Name: UnicodeString;
    { '' if it is to lead nowhere }
    Url: UnicodeString;
  end;
  TMappings = array of TMapping;

  TScope = record
    Prefix: UnicodeString;
    Imports: TMappings;
  end;

  TImportMap = class(TScriptWrappable)
  public
    Imports: TMappings;
    Scopes: array of TScope;
  end;

var
  ImportReaction, SettleReaction, RunReaction: LongInt;

{ --- names --- }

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

{ IsNowhere: the map has it and says that there is nothing }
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
    if M.Name = Name then
    begin
      Url := M.Url;
      IsNowhere := Url = '';
      Exit(True);
    end
    else if (M.Name[Length(M.Name)] = '/') and (Copy(Name, 1, Length(M.Name)) = M.Name) and
      ((AsUrl = '') or GURL(AsUrl).IsStandard) then
    begin
      Result := True;
      IsNowhere := M.Url = '';
      if IsNowhere then
        Exit;
      U := GURL(M.Url).Resolve(SV(Copy(Name, Length(M.Name) + 1, MaxInt)));
      Url := UrlText(U);
      IsNowhere := not U.IsValid or (Copy(Url, 1, Length(M.Url)) <> M.Url);
      Exit;
    end;
end;

{ '' if there is none, and then Why says it }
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
  Result := AsUrl;
  if Result = '' then
    Why := 'Failed to resolve module specifier "' + Name +
      '". Relative references must start with either "/", "./", or "../".';
end;

{ --- the ones that are known --- }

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
    else
      Exit(TModuleType.kInvalid);
    Inc(I, 2);
  end;
end;

function KeyOfModule(const Url: UnicodeString; Kind: TModuleType): TTagged;
begin
  Result := Internalize(NewText(UnicodeString(Chr(48 + Ord(Kind))) + Url));
end;

{ 0 if it is not known, and null if it could not be had }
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

procedure KeepModule(const Url: UnicodeString; Kind: TModuleType; Module: TTagged);
begin
  SetNative(TNativeSlot.sModuleMap, AddName(Native(TNativeSlot.sModuleMap), KeyOfModule(Url, Kind), Module, 0));
end;

type
  { while one is got with all that it needs. In the page to which it belongs }
  TGraph = record
    Window: TDOMWindow;
    IsBroken, IsMissing: Boolean;
    Error: TTagged;
  end;

procedure FetchOthers(var Graph: TGraph; Module: TTagged; const Url: UnicodeString); forward;

procedure Break_(var Graph: TGraph; Error: TTagged);
begin
  if Graph.IsBroken then
    Exit;
  Graph.IsBroken := True;
  Graph.Error := Error;
end;

{ makes one of a text. 0 if that is wrong }
function MakeModule(var Graph: TGraph; const Text, Url: UnicodeString; Kind: TModuleType): TTagged;
var
  Made: TTagged;

  procedure Run;
  begin
    case Kind of
      TModuleType.kJSON: Made := NewSyntheticModule(NewText(Url), ParseJSON(NewText(Text)));
      TModuleType.kText: Made := NewSyntheticModule(NewText(Url), NewText(Text));
    else
      Made := NewSourceTextModule(NewText(Text), NewText(Url));
    end;
  end;

begin
  Made := 0;
  if not TryRun(Run) then
  begin
    Break_(Graph, CaughtException);
    Exit(0);
  end;
  Result := Made;
end;

procedure FetchOne(var Graph: TGraph; const Url: UnicodeString; Kind: TModuleType);
var
  Answer: TFetched;
  Module: TTagged;
  IsRight: Boolean;
begin
  Module := FindModule(Url, Kind);
  if Module = NullValue then
    Graph.IsMissing := True;
  if Module <> 0 then
  begin
    { an error in its text is there once more }
    if (Module <> NullValue) and not (TypeOf(Module) in [TInstanceType.SOURCE_TEXT_MODULE,
      TInstanceType.SYNTHETIC_MODULE]) then
      Break_(Graph, FixedArray(Module).Items[0]);
    Exit;
  end;
  IsRight := Fetch(GURL(Url), Answer) and Answer.IsOk;
  if IsRight then
    case Kind of
      TModuleType.kJavaScript: IsRight := IsJavaScriptMimeType(Answer.MimeType);
      TModuleType.kJSON: IsRight := (Answer.MimeType = 'application/json') or (Answer.MimeType = 'text/json') or
        (Copy(Answer.MimeType, Length(Answer.MimeType) - 4, 5) = '+json');
    end;
  if not IsRight then
  begin
    KeepModule(Url, Kind, NullValue);
    Graph.IsMissing := True;
    Exit;
  end;
  Module := MakeModule(Graph, Answer.Text(TResourceContentType.kPlainText), Url, Kind);
  if Module = 0 then
  begin
    KeepModule(Url, Kind, NewArrayOf([Graph.Error]));
    Exit;
  end;
  KeepModule(Url, Kind, Module);
  if Kind = TModuleType.kJavaScript then
    FetchOthers(Graph, Module, UrlText(Answer.Url));
end;

procedure FetchOthers(var Graph: TGraph; Module: TTagged; const Url: UnicodeString);
var
  I: LongInt;
  Request: TTagged;
  Kind: TModuleType;
  Name, Why: UnicodeString;
begin
  for I := 0 to ModuleRequests(Module).Length - 1 do
  begin
    Request := ModuleRequests(Module).Items[I];
    Kind := TypeFromAttributes(FixedArray(Request).Items[2]);
    Name := ResolveName(Graph.Window, ToUnicodeString(FixedArray(Request).Items[0]), Url, Why);
    if Kind = TModuleType.kInvalid then
      Break_(Graph, NewTypeError('"' + ToUnicodeString(FixedArray(Request).Items[0]) +
        '" is not a valid module type.'))
    else if Name = '' then
      Break_(Graph, NewTypeError(Why))
    else
      FetchOne(Graph, Name, Kind);
  end;
end;

procedure BeginGraph(out Graph: TGraph; Window: TDOMWindow);
begin
  Graph.Window := Window;
  Graph.IsBroken := False;
  Graph.IsMissing := False;
  Graph.Error := UndefinedValue;
end;

function FetchModuleGraph(Window: TDOMWindow; const Url: UnicodeString; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
var
  Graph: TGraph;
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  BeginGraph(Graph, Window);
  FetchOne(Graph, Url, TModuleType.kJavaScript);
  Result := FindModule(Url, TModuleType.kJavaScript);
  CurrentNativeContext := Saved;
  IsBroken := Graph.IsBroken;
  Error := Graph.Error;
  if Graph.IsMissing or (Result = NullValue) then
    Result := 0;
end;

function InlineModule(Window: TDOMWindow; const Text, Url: UnicodeString; out IsBroken: Boolean;
  out Error: TTagged): TTagged;
var
  Graph: TGraph;
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  BeginGraph(Graph, Window);
  Result := MakeModule(Graph, Text, Url, TModuleType.kJavaScript);
  if Result <> 0 then
    FetchOthers(Graph, Result, Url);
  CurrentNativeContext := Saved;
  IsBroken := Graph.IsBroken;
  Error := Graph.Error;
  if Graph.IsMissing then
    Result := 0;
end;

{ --- what V8 asks for --- }

function WindowOfModule: TDOMWindow; inline;
begin
  Result := WindowOfRealm(CurrentRealm);
end;

function Resolve(Module, Specifier, Attributes: TTagged): TTagged;
var
  Name, Why: UnicodeString;
begin
  Name := ResolveName(WindowOfModule, ToUnicodeString(Specifier), ToUnicodeString(ModuleOf(Module).Name), Why);
  Result := FindModule(Name, TypeFromAttributes(Attributes));
end;

procedure AddMeta(Module, Meta: TTagged);
begin
  PutProperty(Meta, KeyOfName(InternalizeAscii('url')), ModuleOf(Module).Name);
end;

procedure RunModule(Window: TDOMWindow; Module: TTagged);

  procedure Run;
  begin
    InstantiateModule(Module);
    Await(EvaluateModule(Module), RunReaction, Window.Realm.Context);
  end;

begin
  if not RunInRealm(Window.Realm, Run) then
    ReportCaught(Window.Realm);
  CheckpointIfIdle;
end;

procedure ModuleHasRun(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    ReportError(RealmOfContext(Target), Value);
end;

{ --- import() --- }

function Import(Referrer, Specifier, Attributes: TTagged): TTagged;
begin
  Result := NewPromise;
  Await(UndefinedValue, ImportReaction, NewArrayOf([Result, Referrer, Specifier, Attributes, CurrentNativeContext]));
end;

procedure StartImport(Target, Value: TTagged; IsRejected: Boolean);
var
  Data: PFixedArray;
  Module, Promise, Saved: TTagged;

  procedure Run;
  var
    Kind: TModuleType;
    Window: TDOMWindow;
    Base, Name, Why: UnicodeString;
    Graph: TGraph;
  begin
    Window := WindowOfModule;
    Kind := TypeFromAttributes(Data.Items[3]);
    if Kind = TModuleType.kInvalid then
      Throw(NewTypeError('The type of the module is not known.'));
    Base := '';
    if IsString(Data.Items[1]) then
      Base := ToUnicodeString(Data.Items[1]);
    if not GURL(Base).IsStandard then
      Base := UrlText(BaseUrl(Window.Document));
    Name := ResolveName(Window, ToUnicodeString(Data.Items[2]), Base, Why);
    if Name = '' then
      Throw(NewTypeError(Why));
    BeginGraph(Graph, Window);
    FetchOne(Graph, Name, Kind);
    if Graph.IsBroken then
      Throw(Graph.Error);
    if Graph.IsMissing then
      Throw(NewTypeError('Failed to fetch dynamically imported module: ' + Name));
    Module := FindModule(Name, Kind);
    InstantiateModule(Module);
    Promise := EvaluateModule(Module);
  end;

begin
  Data := FixedArray(Target);
  Saved := CurrentNativeContext;
  CurrentNativeContext := Data.Items[4];
  if TryRun(Run) then
    Await(Promise, SettleReaction, NewArrayOf([Data.Items[0], Module]))
  else
    RejectPromise(Data.Items[0], CaughtException);
  CurrentNativeContext := Saved;
end;

procedure SettleImport(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    RejectPromise(FixedArray(Target).Items[0], Value)
  else
    ResolvePromise(FixedArray(Target).Items[0], ModuleNamespace(FixedArray(Target).Items[1]));
end;

{ --- import maps --- }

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

procedure AddImportMap(Window: TDOMWindow; const Text, BaseUrl: UnicodeString);
var
  Map: TImportMap;

  procedure Fail(const S: UnicodeString);
  begin
    Throw(NewTypeError('Failed to parse import map: ' + S));
  end;

  function KeysOf(Obj: TTagged): TTagged;
  begin
    Result := EnumerableKeys(Obj);
  end;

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
      if not U.IsValid then
        Continue;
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

procedure InitializeModulator;
begin
  ImportReaction := RegisterReaction(StartImport);
  SettleReaction := RegisterReaction(SettleImport);
  RunReaction := RegisterReaction(ModuleHasRun);
  ResolveModule := Resolve;
  ImportModuleDynamically := Import;
  InitializeImportMeta := AddMeta;
end;

end.
