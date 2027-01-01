{ blink.font_face - what scripts do with fonts: FontFace, and document.fonts with what waits for it. After
  core/css/font_face.cc, font_face_set.cc, font_face_set_document.cc, font_face_set_load_event.cc and their interface
  files of Blink, Chromium 150.0.7871.323. Copyright 2013 Google Inc. and The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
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
  { FontFace itself is the class TFontFace of blink.css_font_face, which the rules of a style sheet use, too. }
  TFaces = TArray<TFontFace>;

  { Of FontFaceSet.load: waits for all faces that the font needs. Missing is how many have not come yet. }
  TFaceWaiter = class(TGarbageCollected)
  public
    Faces: TFaces;
    Missing: LongInt;
    Promise: TValueHolder;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { What is known of a face only if a script has asked: its promise, its error, and who waits. Kept in Face.Script. }
  TFaceState = class(TGarbageCollected)
  public
    Window: TDOMWindow;
    { nil until it is asked for }
    Loaded, Error: TValueHolder;
    Waiters: array of TFaceWaiter;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { document.fonts. The faces themselves are in the font selector of the page; here is only which of them are on their
    way, and what scripts have to be told about it. }
  TFontFaceSet = class(TEventTarget)
  public
    Window: TDOMWindow;
    { Loading are on their way now, the others have come since the last events. }
    Loading, Loaded, Failed: TFaces;
    { IsLoading: until the events were sent. ShouldTell: the event loading is still to be sent. IsPosted: a task is on
      its way. }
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

{ Events for it are made in the page that it belongs to. }
function TFontFaceSet.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

{ nil if the window has no page. }
function TFontFaceSet.Selector: TCSSFontSelector;
begin
  Result := nil;
  if (Window.Document <> nil) and (LayoutOfWindow(Window) <> nil) then
    Result := LayoutOfWindow(Window).Engine.FontSelector;
end;

{ One for each window, made when it is needed. }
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

{ Goes on in a task, but in only one at a time. }
procedure TFontFaceSet.Post;
begin
  if IsPosted then
    Exit;
  IsPosted := True;
  PostMethod(Self, GoOn);
end;

{ The task: sends the event loading, gets the fonts that are waiting, and finds out whether all is done. }
procedure TFontFaceSet.GoOn;
const
  kPatience = 10;
var
  E: TEvent;
begin
  IsPosted := False;
  if not Window.IsShown then
    Exit;
  { Before the fonts come, though the list in this event is always empty. }
  if ShouldTell then
  begin
    ShouldTell := False;
    E := TEvent.CreateOf(iFontFaceSetLoadEvent, 'loading');
    E.Fields.PutValue('fontfaces', ArrayOfObjects(Window.Realm, []));
    DispatchEvent(E);
  end;
  { This reads them. Each one calls StatusChanged when it has come, and the text has to be laid out anew. }
  if (Selector <> nil) and Selector.Loader.HasWaiting then
  begin
    Selector.Loader.LoadWaiting;
    NoteSharedChange;
  end;
  { Somebody waits for document.fonts.ready, which is only when the page has been laid out and wants no more fonts. }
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

{ Nothing is on its way any more: tells it to whoever listens or waits. }
procedure TFontFaceSet.Done;

  { An event with a list of faces. }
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
    { The lists are emptied first, as what listens may ask for more. }
    Good := Loaded;
    Bad := Failed;
    Loaded := nil;
    Failed := nil;
    Tell('loadingdone', Good);
    if Bad <> nil then
      Tell('loadingerror', Bad);
  end;
  { The events come before the promise. }
  if (Ready <> nil) and not IsReady and (Window.ReadyState <> TReadyState.kLoading) then
  begin
    IsReady := True;
    RunInRealm(Window.Realm, Resolve);
  end;
end;

{ --- one face --- }

{ Made as soon as something about the face has to be kept. }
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

{ The face has come or has failed: settles its own promise and those that wait for several faces. }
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
      { All of them get the same error object. }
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
    { One that fails is enough for a waiter to fail; else it goes on when the last one has come. }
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

{ Takes a face out of a list, wherever it is. }
procedure Drop(var Faces: TFaces; Face: TFontFace);
var
  I: LongInt;
begin
  for I := High(Faces) downto 0 do
    if Faces[I] = Face then
      Delete(Faces, I, 1);
end;

{ Is it in the list? }
function Has(const Faces: TFaces; Face: TFontFace): Boolean;
var
  F: TFontFace;
begin
  for F in Faces do
    if F = Face then
      Exit(True);
  Result := False;
end;

{ The set becomes busy. If ready was settled already, it needs a new promise. }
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

{ The faces call this each time that their state changes, whoever asked for them. }
procedure StatusChanged(Face: TFontFace);
var
  S: TFontFaceSet;
begin
  if (Face.Loader = nil) or not (Face.Loader.Owner is TDOMWindow) then
    Exit;
  S := SetOf(TDOMWindow(Face.Loader.Owner));
  if Face.Status = kLoading then
  begin
    { Only faces that belong to the page count for document.fonts; a script may load others. }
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
  { A property of FontFace: its name in the object that the constructor takes, and the descriptor in a rule that it is.
    }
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

{ Reads a value as it would be in a font-face rule. nil if it is wrong. }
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

{ The descriptors are kept like the properties of a rule. }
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

{ All getters are this one. The code of the member says which descriptor it is. }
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

{ And all setters are this one. After it the faces are sorted anew, as they may fit other fonts now, and the page is out
  of date. }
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
      { Those of a rule are not to be changed, so it gets its own. }
      Face.OwnProperties;
      PutDescriptor(Face, kDescriptors[I].ID, Value);
      Face.ReadDescriptors(LayoutOfWindow(W).Engine.MediaValues);
      SetOf(W).Selector.SetAdded(SetOf(W).Selector.Added);
      NoteSharedChange;
    end;
end;

{ The constructor: a name, a source, and an object with the other descriptors. It never throws: what is wrong makes the
  face one that has failed. }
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

  { Breaks the face, with a reason that is not that of the network. }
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
  { 0 is the name, which has been read above. }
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
  { The source is a text as in src, or the font itself as bytes. }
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

{ face.status }
procedure GetStatus(C: TCall);
const
  kNames: array[TFontFaceStatus] of UnicodeString = ('unloaded', 'loading', 'loaded', 'error');
begin
  C.ReturnText(kNames[TFontFace(C.This).Status]);
end;

{ The promise of a face. If all is over already, it is settled at once. }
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

{ face.loaded }
procedure GetLoaded(C: TCall);
begin
  C.ReturnValue(LoadedOf(TFontFace(C.This), WindowOfRealm(C.Realm)));
end;

{ face.load(). Calling it twice changes nothing. }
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

{ The set that the script has called. }
function This(C: TCall): TFontFaceSet; inline;
begin
  Result := TFontFaceSet(C.This);
end;

{ document.fonts, and fonts in a worker. }
procedure GetFonts(C: TCall);
begin
  { a worker has it itself }
  if C.This is TDOMWindow then
    C.Return(SetOf(TDOMWindow(C.This)))
  else if WindowOf(TNode(C.This)) <> nil then
    C.Return(SetOf(WindowOf(TNode(C.This))));
end;

{ Those of the rules, and then those that scripts have added. The rules are read first. }
function FacesOf(S: TFontFaceSet): TFaces;
begin
  if S.Selector = nil then
    Exit(nil);
  Styled(S.Window.Document);
  Result := Concat(S.Selector.Faces, S.Selector.Added);
end;

{ fonts.ready. The task finds out when it is so. }
procedure SetReady(C: TCall);
begin
  if This(C).Ready = nil then
  begin
    This(C).Ready := TValueHolder.Create(NewPromise);
    This(C).Post;
  end;
  C.ReturnValue(This(C).Ready.Value);
end;

{ fonts.status }
procedure SetStatus(C: TCall);
begin
  if This(C).IsLoading then
    C.ReturnText('loading')
  else
    C.ReturnText('loaded');
end;

{ fonts.size }
procedure SetSize(C: TCall); begin C.ReturnInt(Length(FacesOf(This(C)))); end;

{ fonts.has() }
procedure SetHas(C: TCall);
begin
  C.ReturnFlag(Has(FacesOf(This(C)), TFontFace(C.Obj(0))));
end;

{ fonts.add(), which gives back the set itself. }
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
  { From now on the set waits for it, too. }
  if Face.Status = kLoading then
  begin
    StartLoading(S, Face);
    S.Post;
  end;
  NoteSharedChange;
end;

{ The contrary of SetAdd. }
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
  NoteSharedChange;
end;

{ fonts.delete(). Faces of rules cannot be taken away. }
procedure SetDelete(C: TCall);
begin
  C.ReturnFlag(False);
  if (This(C).Selector = nil) or not Has(This(C).Selector.Added, TFontFace(C.Obj(0))) then
    Exit;
  TakeAway(This(C), TFontFace(C.Obj(0)));
  C.ReturnFlag(True);
end;

{ fonts.clear(): only those that scripts have added. }
procedure SetClear(C: TCall);
var
  Face: TFontFace;
begin
  if This(C).Selector <> nil then
    for Face in This(C).Selector.Added do
      TakeAway(This(C), Face);
end;

{ For loops over the set: key and value are the same, as in any set. }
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

{ Reads a text such as "12px Arial", as a canvas would. False after an error. }
function TakeFont(C: TCall; out Description: TFontDescription): Boolean;
var
  Other: TFontSelector;
begin
  Styled(This(C).Window.Document);
  Result := ResolveCanvasFont(nil, C.Text(0), Description, Other);
  if not Result then
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Could not resolve ''' + C.Text(0) + ''' as a font.');
end;

{ fonts.load(): gets all faces that this font would need for the text, and gives back a promise for the list of them. }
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
  { Found.Match adds those faces that have at least one of the letters. }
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
  { Nothing to get, which is no error. }
  if Waiter.Faces = nil then
  begin
    List := NewArray([]);
    ResolvePromise(Promise, List);
    Exit;
  end;
  { Each of them has to be asked for; those that are there already are settled at once. }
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

{ fonts.check(): could the text be drawn in this font now, without getting anything? False if a face that would be
  needed is not there yet. A font that nobody knows does no harm. }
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

{ Faces tell all changes of their state to StatusChanged. }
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
