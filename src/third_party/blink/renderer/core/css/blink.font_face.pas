{ blink.font_face - what scripts do with fonts: FontFace, and document.fonts with what waits for it. After
  core/css/font_face.cc, font_face_set.cc, font_face_set_document.cc, font_face_set_load_event.cc and their interface
  files of Blink, Chromium 150.0.7871.323. Copyright 2013 Google Inc. and The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here:
  - Fonts are asked for one after the other in a task, and are there when it is done.
  - A face that a script has is still that of its rule after the style sheets were read again, unless the rule has
    changed. }
unit blink.font_face;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

procedure RegisterFontFaces;

implementation

uses
  SysUtils, url.gurl, v8.js_objects, v8.objects, v8.promise, v8.roots, blink.at_rule_descriptor_parser,
  blink.at_rule_descriptors, blink.atomic_string, blink.canvas_font_cache, blink.css_font_face,
  blink.css_font_selector, blink.css_parser_context, blink.css_parser_mode, blink.css_property_names,
  blink.css_property_value_set, blink.css_tokenizer, blink.css_markup, blink.css_property_value, blink.css_value,
    blink.dom,
  blink.event, blink.event_loop, blink.font, blink.font_cache, blink.font_description, blink.heap, blink.idl,
  blink.local_frame, blink.page_layout, blink.reflection, blink.script_wrappable, blink.string_functions,
  blink.v8_binding;

type
  TFaces = TArray<TFontFace>;

  { of FontFaceSet.load: the faces that are still missing }
  TFaceWaiter = class(TGarbageCollected)
  public
    Faces: TFaces;
    Missing: LongInt;
    Promise: TValueHolder;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { what is known of a face only if a script has asked }
  TFaceState = class(TGarbageCollected)
  public
    Window: TDOMWindow;
    { nil until it is asked for }
    Loaded, Error: TValueHolder;
    Waiters: array of TFaceWaiter;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TFontFaceSet = class(TEventTarget)
  public
    Window: TDOMWindow;
    Loading, Loaded, Failed: TFaces;
    { IsLoading: until the events were sent }
    IsLoading, ShouldTell, IsPosted: Boolean;
    { nil until it is asked for }
    Ready: TValueHolder;
    IsReady: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    function Selector: TCSSFontSelector;
    procedure Post;
    { a task }
    procedure GoOn;
    procedure Done;
  end;

procedure TFaceWaiter.Trace(Visitor: TVisitor);
var
  Face: TFontFace;
begin
  inherited Trace(Visitor);
  for Face in Faces do
    Visitor.Trace(Face);
  Visitor.Trace(Promise);
end;

procedure TFaceState.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Loaded);
  Visitor.Trace(Error);
  for I := 0 to High(Waiters) do
    Visitor.Trace(Waiters[I]);
end;

{ --- the set --- }

procedure TFontFaceSet.Trace(Visitor: TVisitor);
var
  Face: TFontFace;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Ready);
  for Face in Loading do
    Visitor.Trace(Face);
  for Face in Loaded do
    Visitor.Trace(Face);
  for Face in Failed do
    Visitor.Trace(Face);
end;

function TFontFaceSet.IdlInterface: LongInt;
begin
  Result := iFontFaceSet;
end;

function TFontFaceSet.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

{ nil if the window has no page }
function TFontFaceSet.Selector: TCSSFontSelector;
begin
  Result := nil;
  if (Window.Document <> nil) and (LayoutOfWindow(Window) <> nil) then
    Result := LayoutOfWindow(Window).Engine.FontSelector;
end;

function SetOf(W: TDOMWindow): TFontFaceSet;
begin
  Result := TFontFaceSet(W.Parts['fonts']);
  if Result = nil then
  begin
    Result := TFontFaceSet.Create;
    Result.Window := W;
    W.Parts['fonts'] := Result;
  end;
end;

procedure TFontFaceSet.Post;
begin
  if IsPosted then
    Exit;
  IsPosted := True;
  PostMethod(Self, GoOn);
end;

procedure TFontFaceSet.GoOn;
const
  kPatience = 10;
var
  E: TEvent;
begin
  IsPosted := False;
  if not Window.IsShown then
    Exit;
  if ShouldTell then
  begin
    ShouldTell := False;
    E := TEvent.CreateOf(iFontFaceSetLoadEvent, 'loading');
    E.Fields.PutValue('fontfaces', ArrayOfObjects(Window.Realm, []));
    DispatchEvent(E);
  end;
  if (Selector <> nil) and Selector.Loader.HasWaiting then
  begin
    Selector.Loader.LoadWaiting;
    Inc(DOMVersion);
  end;
  if (Ready <> nil) and not IsReady then
  begin
    if Window.ReadyState = TReadyState.kLoading then
    begin
      { what will be needed is not known yet }
      IsPosted := True;
      PostMethod(Self, GoOn, kPatience);
      if not IsLoading then
        Exit;
    end
    else
      LaidOut(Window.Document);
  end;
  if Loading = nil then
    Done;
end;

procedure TFontFaceSet.Done;

  procedure Tell(const Name: UnicodeString; const Faces: TFaces);
  var
    E: TEvent;
    Objects: array of TScriptWrappable;
    I: LongInt;
  begin
    SetLength(Objects, Length(Faces));
    for I := 0 to High(Faces) do
      Objects[I] := Faces[I];
    E := TEvent.CreateOf(iFontFaceSetLoadEvent, Name);
    E.Fields.PutValue('fontfaces', ArrayOfObjects(Window.Realm, Objects));
    DispatchEvent(E);
  end;

  procedure Resolve;
  begin
    ResolvePromise(Ready.Value, Window.Realm.Wrap(Self));
  end;

var
  Good, Bad: TFaces;
begin
  if IsLoading then
  begin
    IsLoading := False;
    Good := Loaded;
    Bad := Failed;
    Loaded := nil;
    Failed := nil;
    Tell('loadingdone', Good);
    if Bad <> nil then
      Tell('loadingerror', Bad);
  end;
  if (Ready <> nil) and not IsReady and (Window.ReadyState <> TReadyState.kLoading) then
  begin
    IsReady := True;
    RunInRealm(Window.Realm, Resolve);
  end;
end;

{ --- one face --- }

function StateOf(Face: TFontFace; W: TDOMWindow): TFaceState;
begin
  Result := TFaceState(Face.Script);
  if Result = nil then
  begin
    Result := TFaceState.Create;
    Result.Window := W;
    Face.Script := Result;
  end;
end;

procedure SettleFace(Face: TFontFace; State: TFaceState);

  procedure Run;
  var
    I: LongInt;
    Reason, List: TTagged;
    Waiters: array of TFaceWaiter;
    F: TFontFace;
  begin
    if Face.Status = kError then
    begin
      if State.Error = nil then
        State.Error := TValueHolder.Create(NewDOMException(TDOMExceptionCode.kNetworkError,
          'A network error occurred.'));
      Reason := State.Error.Value;
    end;
    if State.Loaded <> nil then
      if Face.Status = kLoaded then
        ResolvePromise(State.Loaded.Value, State.Window.Realm.Wrap(Face))
      else
        RejectPromise(State.Loaded.Value, Reason);
    Waiters := State.Waiters;
    State.Waiters := nil;
    for I := 0 to High(Waiters) do
    begin
      Dec(Waiters[I].Missing);
      if Waiters[I].Promise = nil then
        Continue;
      if Face.Status = kError then
      begin
        RejectPromise(Waiters[I].Promise.Value, Reason);
        Waiters[I].Promise := nil;
      end
      else if Waiters[I].Missing = 0 then
      begin
        List := NewArray([]);
        for F in Waiters[I].Faces do
          ArrayPush(List, State.Window.Realm.Wrap(F));
        ResolvePromise(Waiters[I].Promise.Value, List);
        Waiters[I].Promise := nil;
      end;
    end;
  end;

begin
  RunInRealm(State.Window.Realm, Run);
end;

procedure Drop(var Faces: TFaces; Face: TFontFace);
var
  I: LongInt;
begin
  for I := High(Faces) downto 0 do
    if Faces[I] = Face then
      Delete(Faces, I, 1);
end;

function Has(const Faces: TFaces; Face: TFontFace): Boolean;
var
  F: TFontFace;
begin
  for F in Faces do
    if F = Face then
      Exit(True);
  Result := False;
end;

procedure StartLoading(S: TFontFaceSet; Face: TFontFace);
begin
  if not S.IsLoading then
  begin
    S.IsLoading := True;
    S.ShouldTell := True;
    if S.IsReady then
    begin
      S.Ready := nil;
      S.IsReady := False;
    end;
  end;
  if not Has(S.Loading, Face) then
    Insert(Face, S.Loading, Length(S.Loading));
end;

procedure StatusChanged(Face: TFontFace);
var
  S: TFontFaceSet;
begin
  if (Face.Loader = nil) or not (Face.Loader.Owner is TDOMWindow) then
    Exit;
  S := SetOf(TDOMWindow(Face.Loader.Owner));
  if Face.Status = kLoading then
  begin
    if (S.Selector <> nil) and (Has(S.Selector.Faces, Face) or Has(S.Selector.Added, Face)) then
      StartLoading(S, Face);
    S.Post;
  end
  else if Face.Status in [kLoaded, kError] then
  begin
    if Has(S.Loading, Face) then
    begin
      Drop(S.Loading, Face);
      if Face.Status = kLoaded then
        Insert(Face, S.Loaded, Length(S.Loaded))
      else
        Insert(Face, S.Failed, Length(S.Failed));
      S.Post;
    end;
    if Face.Script <> nil then
      SettleFace(Face, TFaceState(Face.Script));
  end;
end;

{ --- FontFace --- }

type
  TDescriptor = record
    Code: LongInt;
    Field: PAnsiChar;
    ID: TAtRuleDescriptorID;
    { what it says if nobody has set it }
    Usual: PAnsiChar;
  end;

const
  kDescriptors: array[0..12] of TDescriptor = (
    (Code: FontFace_family; Field: ''; ID: TAtRuleDescriptorID.kFontFamily; Usual: ''),
    (Code: FontFace_style; Field: 'style'; ID: TAtRuleDescriptorID.kFontStyle; Usual: 'normal'),
    (Code: FontFace_weight; Field: 'weight'; ID: TAtRuleDescriptorID.kFontWeight; Usual: 'normal'),
    (Code: FontFace_stretch; Field: 'stretch'; ID: TAtRuleDescriptorID.kFontStretch; Usual: 'normal'),
    (Code: FontFace_unicodeRange; Field: 'unicodeRange'; ID: TAtRuleDescriptorID.kUnicodeRange;
      Usual: 'U+0-10FFFF'),
    (Code: FontFace_variant; Field: 'variant'; ID: TAtRuleDescriptorID.kFontVariant; Usual: 'normal'),
    (Code: FontFace_featureSettings; Field: 'featureSettings'; ID: TAtRuleDescriptorID.kFontFeatureSettings;
      Usual: 'normal'),
    (Code: FontFace_variationSettings; Field: 'variationSettings'; ID: TAtRuleDescriptorID.kFontVariationSettings;
      Usual: 'normal'),
    (Code: FontFace_display; Field: 'display'; ID: TAtRuleDescriptorID.kFontDisplay; Usual: 'auto'),
    (Code: FontFace_ascentOverride; Field: 'ascentOverride'; ID: TAtRuleDescriptorID.kAscentOverride;
      Usual: 'normal'),
    (Code: FontFace_descentOverride; Field: 'descentOverride'; ID: TAtRuleDescriptorID.kDescentOverride;
      Usual: 'normal'),
    (Code: FontFace_lineGapOverride; Field: 'lineGapOverride'; ID: TAtRuleDescriptorID.kLineGapOverride;
      Usual: 'normal'),
    (Code: FontFace_sizeAdjust; Field: 'sizeAdjust'; ID: TAtRuleDescriptorID.kSizeAdjust; Usual: '100%'));

function ParseDescriptor(ID: TAtRuleDescriptorID; const Text: UnicodeString; W: TDOMWindow): TCSSValue;
var
  Stream: TCSSParserTokenStream;
  Base: TGURL;
begin
  if W.Document <> nil then
    Base := BaseUrl(W.Document)
  else
    Base := GURL('about:blank');
  Stream.Init(Text);
  Result := ParseFontFaceDescriptor(ID, Stream, TCSSParserContext.Create(kHTMLStandardMode, True, Base));
end;

procedure PutDescriptor(Face: TFontFace; ID: TAtRuleDescriptorID; Value: TCSSValue);
var
  P: TCSSPropertyValue;
begin
  P := Default(TCSSPropertyValue);
  P.ID := AtRuleDescriptorIDAsCSSPropertyID(ID);
  P.Shorthand := TCSSPropertyID.kInvalid;
  P.Value := Value;
  Face.Properties.SetLonghand(P);
end;

procedure GetDescriptor(C: TCall);
var
  I: LongInt;
  Value: TCSSValue;
begin
  for I := 0 to High(kDescriptors) do
    if kDescriptors[I].Code = C.Member.Code then
    begin
      Value := TFontFace(C.This).Properties.GetPropertyCSSValue(AtRuleDescriptorIDAsCSSPropertyID(kDescriptors[I].ID));
      if Value <> nil then
        C.ReturnText(Value.CssText)
      else
        C.ReturnText(UnicodeString(kDescriptors[I].Usual));
    end;
end;

procedure SetDescriptor(C: TCall);
var
  I: LongInt;
  Value: TCSSValue;
  Face: TFontFace;
  W: TDOMWindow;
begin
  Face := TFontFace(C.This);
  W := WindowOfRealm(C.Realm);
  for I := 0 to High(kDescriptors) do
    if kDescriptors[I].Code = C.Member.Code then
    begin
      Value := ParseDescriptor(kDescriptors[I].ID, C.Text(0), W);
      if Value = nil then
      begin
        C.Throw(TDOMExceptionCode.kSyntaxError, 'Failed to set ''' + C.Text(0) + ''' as a property value.');
        Exit;
      end;
      Face.OwnProperties;
      PutDescriptor(Face, kDescriptors[I].ID, Value);
      Face.ReadDescriptors(LayoutOfWindow(W).Engine.MediaValues);
      SetOf(W).Selector.SetAdded(SetOf(W).Selector.Added);
      Inc(DOMVersion);
    end;
end;

procedure NewFontFace(C: TCall);
var
  W: TDOMWindow;
  Face: TFontFace;
  Value: TCSSValue;
  Bytes: TBytes;
  Data: RawByteString;
  I: LongInt;
  Wrong: UnicodeString;
  F: PIdlValue;

  procedure Fail(const Message: UnicodeString);
  var
    State: TFaceState;
  begin
    State := StateOf(Face, W);
    if State.Error = nil then
      State.Error := TValueHolder.Create(NewDOMException(TDOMExceptionCode.kSyntaxError, Message));
    Face.Break_;
  end;

begin
  W := WindowOfRealm(C.Realm);
  if SetOf(W).Selector = nil then
    Exit;
  Face := TFontFace.Create(SetOf(W).Selector.Loader, TCSSPropertyValueSet.Create(Default(TCSSPropertyValues),
    kCSSFontFaceRuleMode));
  Value := ParseDescriptor(TAtRuleDescriptorID.kFontFamily, C.Text(0), W);
  if Value = nil then
    { a name that is not written as CSS wants it }
    Value := ParseDescriptor(TAtRuleDescriptorID.kFontFamily, SerializeString(C.Text(0)), W);
  if Value <> nil then
    PutDescriptor(Face, TAtRuleDescriptorID.kFontFamily, Value);
  Wrong := '';
  for I := 1 to High(kDescriptors) do
  begin
    F := C.Args[2].Field(kDescriptors[I].Field);
    if (F = nil) or not F.IsThere then
      Continue;
    Value := ParseDescriptor(kDescriptors[I].ID, F.Text, W);
    if Value <> nil then
      PutDescriptor(Face, kDescriptors[I].ID, Value)
    else if Wrong = '' then
      Wrong := 'Failed to set ''' + F.Text + ''' as a property value.';
  end;
  Face.ReadDescriptors(LayoutOfWindow(W).Engine.MediaValues);
  if Wrong <> '' then
    Fail(Wrong)
  else if C.Args[1].Kind in [TIdlKind.kDOMString, TIdlKind.kUSVString] then
  begin
    Value := ParseDescriptor(TAtRuleDescriptorID.kSrc, C.Text(1), W);
    if Value = nil then
      Fail('The source provided (''' + C.Text(1) + ''') could not be parsed as a value list.')
    else
    begin
      PutDescriptor(Face, TAtRuleDescriptorID.kSrc, Value);
      Face.AddSources;
    end;
  end
  else
  begin
    Data := BytesOf(C.Value(1));
    SetLength(Bytes, Length(Data));
    if Data <> '' then
      Move(Data[1], Bytes[0], Length(Data));
    if not Face.AddData(Bytes) then
      Fail('Invalid font data in ArrayBuffer.');
  end;
  C.Return(Face);
end;

procedure GetStatus(C: TCall);
const
  kNames: array[TFontFaceStatus] of UnicodeString = ('unloaded', 'loading', 'loaded', 'error');
begin
  C.ReturnText(kNames[TFontFace(C.This).Status]);
end;

function LoadedOf(Face: TFontFace; W: TDOMWindow): TTagged;
var
  State: TFaceState;
begin
  State := StateOf(Face, W);
  if State.Loaded = nil then
  begin
    State.Loaded := TValueHolder.Create(NewPromise);
    if Face.Status in [kLoaded, kError] then
      SettleFace(Face, State);
  end;
  Result := State.Loaded.Value;
end;

procedure GetLoaded(C: TCall);
begin
  C.ReturnValue(LoadedOf(TFontFace(C.This), WindowOfRealm(C.Realm)));
end;

procedure LoadFace(C: TCall);
var
  Face: TFontFace;
begin
  Face := TFontFace(C.This);
  if Face.Status = kUnloaded then
    Face.Load;
  C.ReturnValue(LoadedOf(Face, WindowOfRealm(C.Realm)));
end;

{ --- FontFaceSet --- }

function This(C: TCall): TFontFaceSet; inline;
begin
  Result := TFontFaceSet(C.This);
end;

procedure GetFonts(C: TCall);
begin
  { a worker has it itself }
  if C.This is TDOMWindow then
    C.Return(SetOf(TDOMWindow(C.This)))
  else if WindowOf(TNode(C.This)) <> nil then
    C.Return(SetOf(WindowOf(TNode(C.This))));
end;

{ the rules are read first }
function FacesOf(S: TFontFaceSet): TFaces;
begin
  if S.Selector = nil then
    Exit(nil);
  Styled(S.Window.Document);
  Result := Concat(S.Selector.Faces, S.Selector.Added);
end;

procedure SetReady(C: TCall);
begin
  if This(C).Ready = nil then
  begin
    This(C).Ready := TValueHolder.Create(NewPromise);
    This(C).Post;
  end;
  C.ReturnValue(This(C).Ready.Value);
end;

procedure SetStatus(C: TCall);
begin
  if This(C).IsLoading then
    C.ReturnText('loading')
  else
    C.ReturnText('loaded');
end;

procedure SetSize(C: TCall); begin C.ReturnInt(Length(FacesOf(This(C)))); end;

procedure SetHas(C: TCall);
begin
  C.ReturnFlag(Has(FacesOf(This(C)), TFontFace(C.Obj(0))));
end;

procedure SetAdd(C: TCall);
var
  Face: TFontFace;
  S: TFontFaceSet;
begin
  S := This(C);
  Face := TFontFace(C.Obj(0));
  C.ReturnValue(C.ThisValue);
  if (S.Selector = nil) or Has(FacesOf(S), Face) then
    Exit;
  S.Selector.SetAdded(Concat(S.Selector.Added, [Face]));
  if Face.Status = kLoading then
  begin
    StartLoading(S, Face);
    S.Post;
  end;
  Inc(DOMVersion);
end;

procedure TakeAway(S: TFontFaceSet; Face: TFontFace);
var
  Rest: TFaces;
begin
  Rest := Copy(S.Selector.Added);
  Drop(Rest, Face);
  S.Selector.SetAdded(Rest);
  if Has(S.Loading, Face) then
  begin
    Drop(S.Loading, Face);
    S.Post;
  end;
  Inc(DOMVersion);
end;

procedure SetDelete(C: TCall);
begin
  C.ReturnFlag(False);
  if (This(C).Selector = nil) or not Has(This(C).Selector.Added, TFontFace(C.Obj(0))) then
    Exit;
  TakeAway(This(C), TFontFace(C.Obj(0)));
  C.ReturnFlag(True);
end;

procedure SetClear(C: TCall);
var
  Face: TFontFace;
begin
  if This(C).Selector <> nil then
    for Face in This(C).Selector.Added do
      TakeAway(This(C), Face);
end;

function SetPair(Obj: TScriptWrappable; Index: LongInt; out Key, Value: TTagged): Boolean;
var
  Faces: TFaces;
begin
  Faces := FacesOf(TFontFaceSet(Obj));
  Result := Index < Length(Faces);
  if not Result then
    Exit;
  Key := TFontFaceSet(Obj).Window.Realm.Wrap(Faces[Index]);
  Value := Key;
end;

{ False after an error }
function TakeFont(C: TCall; out Description: TFontDescription): Boolean;
var
  Other: TFontSelector;
begin
  Styled(This(C).Window.Document);
  Result := ResolveCanvasFont(nil, C.Text(0), Description, Other);
  if not Result then
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Could not resolve ''' + C.Text(0) + ''' as a font.');
end;

procedure SetLoad(C: TCall);
var
  Description: TFontDescription;
  Waiter: TFaceWaiter;
  Found: TCSSSegmentedFontFace;
  Families: TFontFamilyList;
  I: LongInt;
  Face: TFontFace;
  State: TFaceState;
  List, Promise: TTagged;
begin
  if (This(C).Selector = nil) or not TakeFont(C, Description) then
    Exit;
  Waiter := TFaceWaiter.Create;
  Families := Description.Family;
  for I := 0 to High(Families) do
    if not Families[I].IsGeneric then
    begin
      Found := This(C).Selector.Cache.Get(Description, Families[I].Name);
      if Found <> nil then
        Found.Match(C.Text(1), Waiter.Faces);
    end;
  Promise := NewPromise;
  C.ReturnValue(Promise);
  Waiter.Promise := TValueHolder.Create(Promise);
  Waiter.Missing := Length(Waiter.Faces);
  if Waiter.Faces = nil then
  begin
    List := NewArray([]);
    ResolvePromise(Promise, List);
    Exit;
  end;
  for Face in Waiter.Faces do
  begin
    State := StateOf(Face, This(C).Window);
    Insert(Waiter, State.Waiters, Length(State.Waiters));
    if Face.Status = kUnloaded then
      Face.Load
    else if Face.Status in [kLoaded, kError] then
      SettleFace(Face, State);
  end;
end;

procedure SetCheck(C: TCall);
var
  Description: TFontDescription;
  Families: TFontFamilyList;
  Found: TCSSSegmentedFontFace;
  Text: UnicodeString;
  I: SizeInt;
  J: LongInt;
  CodePoint: LongWord;
begin
  C.ReturnFlag(False);
  if (This(C).Selector = nil) or not TakeFont(C, Description) then
    Exit;
  Families := Description.Family;
  Text := C.Text(1);
  I := 1;
  while I <= Length(Text) do
  begin
    CodePoint := NextCodePoint(Text, I);
    for J := 0 to High(Families) do
    begin
      if Families[J].IsGeneric or FontCache.IsPlatformFamilyMatchAvailable(Description, Families[J].Name) then
        Continue;
      Found := This(C).Selector.Cache.Get(Description, Families[J].Name);
      if (Found <> nil) and not Found.CheckFont(CodePoint) then
        Exit;
    end;
  end;
  C.ReturnFlag(True);
end;

procedure RegisterFontFaces;
var
  I: LongInt;
begin
  FontFaceStatusChanged := StatusChanged;
  Method(FontFace_constructor, NewFontFace);
  for I := 0 to High(kDescriptors) do
    Attribute(kDescriptors[I].Code, GetDescriptor, SetDescriptor);
  Getter(FontFace_status, GetStatus);
  Getter(FontFace_loaded, GetLoaded);
  Method(FontFace_load, LoadFace);
  Getter(FontFaceSource_fonts, GetFonts);
  Getter(FontFaceSet_ready, SetReady);
  Getter(FontFaceSet_status, SetStatus);
  Getter(FontFaceSet_size, SetSize);
  Method(FontFaceSet_check, SetCheck);
  Method(FontFaceSet_load, SetLoad);
  Method(FontFaceSet_add, SetAdd);
  Method(FontFaceSet_clear, SetClear);
  Method(FontFaceSet_delete, SetDelete);
  Method(FontFaceSet_has, SetHas);
  SpecialHandlers(iFontFaceSet).Pair := SetPair;
end;

end.
