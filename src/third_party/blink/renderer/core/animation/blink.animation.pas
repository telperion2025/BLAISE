{ blink.animation - an animation of an element: its clock, its keyframes, and what it says of the style at a given
  moment. After Chromium 150's third_party/blink/renderer/core/animation/: animation.*, keyframe_effect.*,
  keyframe_effect_model.*, document_timeline.*, element_animations.*, effect_stack.* and css/css_animations.*, there the
  part about events. Copyright (C) 2012-2013 Google Inc. All rights reserved. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/chromium.txt.

  All animations are of this kind, whether a style sheet has started them with @keyframes, a change of the style with
  "transition", or a script with element.animate(). https://drafts.csswg.org/web-animations-1/ has the rules.

  What is different here:
  - There is no compositor that could run an animation by itself. Each frame works out the values anew. If these change
    only how an element is painted, and not where the boxes are, they are written into the style that the boxes have
    already; else the element gets a new style, and the page a new layout.
  - If a page is so long that a frame takes much time, there are fewer of them, so that half of the time is left for
    all else.
  - Timelines that go by scrolling are not there.
  - An animation of a script stays with the page until it is over, also if its element has left the page and nobody
    knows it any more. }
unit blink.animation;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.heap, blink.atomic_string, blink.script_wrappable, blink.css_property_names, blink.css_value,
  blink.css_property_value_set, blink.dom, blink.computed_style, blink.computed_style_constants, blink.style_resolver,
  blink.style_engine, blink.dom_window, blink.local_frame, blink.svg_image, blink.timing;

type
  TAnimation = class;
  TPageAnimations = class;

  { what happens with that which is there without the animation }
  TComposite = (kReplace, kAdd, kAccumulate);

  { one keyframe as it was written }
  TKeyframe = record
    { 0 to 1 }
    Offset: Double;
    { it was given, and not only worked out from those around it }
    HasOffset: Boolean;
    { how it goes on from here to the next one. nil for linear }
    Easing: TCSSValue;
    Properties: TCSSPropertyValueSet;
    { False: as the effect says }
    HasComposite: Boolean;
    Composite: TComposite;
    { What a script has given it, also shorthands, by the names that the script used. Empty for @keyframes }
    Names: array of TAtomicString;
  end;
  TKeyframes = array of TKeyframe;

  { what a keyframe says of a property, as a computed value }
  TFrameValue = record
    Offset: Double;
    { nil: what the element would have without this animation }
    Value: TCSSValue;
    Easing: TCSSValue;
    Composite: TComposite;
    { a script has not said how, so it is told auto }
    IsAuto: Boolean;
  end;

  { one property all the way through }
  TAnimatedProperty = record
    ID: TCSSPropertyID;
    { if ID is kVariable }
    CustomName: TAtomicString;
    Frames: array of TFrameValue;
  end;

  TAnimatedProperties = array of TAnimatedProperty;

  { which element is changed, how, and in what time }
  TKeyframeEffect = class(TScriptWrappable)
  public
    Target: TElement;
    PseudoId: TPseudoId;
    Timing: TTiming;
    Keyframes: TKeyframes;
    { for keyframes that do not say it themselves }
    Composite: TComposite;
    { the pseudo-element as a script has written it }
    PseudoText: UnicodeString;
    { a script has changed them, so @keyframes and the style of the element do not count any more }
    HasOwnTiming, HasOwnKeyframes: Boolean;
    { worked out of the keyframes for the style that the element has }
    Properties: TAnimatedProperties;
    Animation: TAnimation;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { Fills Properties. Base is the style of the target without any animation }
    procedure Resolve(Engine: TStyleEngine; Resolver: TStyleResolver; const Around: TStyleSurroundings;
      Base: TComputedStyle);
    { says so to the target }
    procedure Changed;
    function Has(ID: TCSSPropertyID): Boolean;
    { which ones it changes, also if nobody has asked for the style yet. Without values }
    function Changes: TAnimatedProperties;
  end;

  TAnimationKind = (kCSSAnimation, kCSSTransition, kScript);

  TPlayState = (kIdle, kRunning, kPaused, kFinished);
  { It begins, or stands still, only with the next frame. }
  TPendingTask = (kNone, kPlay, kPause);
  { kRemoved: others that are over as well hide all that it did, so it is let go. kPersisted: a script forbade it }
  TReplaceState = (kActive, kRemoved, kPersisted);

  { What animations go by: the clock of the page, or one that a script has made and that began at another time. }
  TDocumentTimeline = class(TScriptWrappable)
  private
    FPage: TPageAnimations;
    FOrigin: Double;
    function GetCurrentTime: Double;
  public
    constructor Create(APage: TPageAnimations; AOrigin: Double = 0);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { in seconds. NaN if the page is not shown any more }
    property CurrentTime: Double read GetCurrentTime;
  end;

  { a value that the style of an element has from an animation }
  TAppliedValue = record
    ID: TCSSPropertyID;
    CustomName: TAtomicString;
    Value: TCSSValue;
    IsTransition: Boolean;
    { an !important rule is stronger }
    IsOverridden: Boolean;
  end;
  TAppliedValues = array of TAppliedValue;

  { Its times are in seconds, and NaN if there is none. While it runs, it is StartTime that says where it stands, and
    while it does not, a time that is held. }
  TAnimation = class(TWindowPart)
  private
    { that of the timeline when this one was at 0 }
    FStartTime: Double;
    { where it stands while it does not move }
    FHoldTime: Double;
    { where it was when it was last looked at }
    FPreviousTime: Double;
    FPlaybackRate: Double;
    { it becomes the rate with the next frame. NaN if there is none }
    FPendingRate: Double;
    FPending: TPendingTask;
    { how far the events have been told }
    FLastPhase: TPhase;
    FLastIteration: Double;
    FHasToldFinish: Boolean;
    { promises for scripts, 0 until somebody asks }
    FReady, FFinished: TTagged;
    FPage: TPageAnimations;
    procedure Tell(const EventType: UnicodeString; Elapsed: Double);
    procedure TellScript(const EventType: UnicodeString);
    procedure SettleReady;
    procedure SettleFinished;
    function TimelineTime: Double;
    function RunningTime: Double;
    procedure SeekSilently(Time: Double);
    procedure TakePendingRate;
    procedure UpdateFinished(DidSeek, IsNow: Boolean);
    procedure TellFinish;
    procedure Enlist;
    procedure Delist;
    function GetCurrentTime: Double;
    procedure SetCurrentTime(Value: Double);
    procedure SetStartTime(Value: Double);
    procedure SetPlaybackRate(Value: Double);
    function GetIsPending: Boolean;
    function GetIsPaused: Boolean;
  public
    Kind: TAnimationKind;
    Effect: TKeyframeEffect;
    Timeline: TDocumentTimeline;
    ReplaceState: TReplaceState;
    { those that were made later have more to say }
    Sequence: Int64;
    { for scripts }
    Id: UnicodeString;
    { of @keyframes }
    Name: TAtomicString;
    { animation-play-state as it was last }
    IsPausedByStyle: Boolean;
    { of a transition: what it changes, from what to what }
    TransitionProperty: TCSSPropertyID;
    StartValue, EndValue: TCSSValue;
    { where the one came from that this one turned back, and how much of the way that was }
    ReversingStart: TCSSValue;
    ReversingShortening: Double;
    constructor Create(APage: TPageAnimations; AKind: TAnimationKind; AEffect: TKeyframeEffect);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Calculate: TCalculatedTiming;
    function PlayState: TPlayState;
    { when it is over }
    function EffectEnd: Double;
    { with the one that waits for the next frame }
    function EffectiveRate: Double;
    { Starts it, or goes on. IsFromStart: from the beginning, if it is at its end. False if it should go backwards from
      an end that there is not }
    function Play(IsFromStart: Boolean = True): Boolean;
    { False for the same reason }
    function Pause: Boolean;
    { goes the other way. False for the same reason }
    function Turn: Boolean;
    { False if it has no end }
    function Finish: Boolean;
    procedure Cancel;
    procedure UpdatePlaybackRate(Value: Double);
    procedure SetEffect(Value: TKeyframeEffect);
    { What it and those before it come to now, also if it has been let go }
    function ValuesUpToThis(Engine: TStyleEngine): TAppliedValues;
    procedure SetTimeline(Value: TDocumentTimeline);
    { Its effect is about to go to another element }
    procedure EffectLeaves;
    { The timing, the keyframes or the target of its effect are others now }
    procedure EffectChanged;
    { To be called when something of its timing has been changed. Whoever does so for a script calls Effect.Changed too,
      as the script may ask for the style before there is a frame }
    procedure Moved;
    { the clock begins with the first frame, so that nothing is lost while the page is laid out }
    procedure StartIfPending;
    { sends what has happened since the last time }
    procedure TellEvents;
    { it will change by itself }
    function IsMoving: Boolean;
    { it has a say in the style, now or later }
    function IsRelevant: Boolean;
    function ReadyPromise: TTagged;
    function FinishedPromise: TTagged;
    property CurrentTime: Double read GetCurrentTime write SetCurrentTime;
    property StartTime: Double read FStartTime write SetStartTime;
    property PlaybackRate: Double read FPlaybackRate write SetPlaybackRate;
    property IsPending: Boolean read GetIsPending;
    property IsPaused: Boolean read GetIsPaused;
  end;

  TAnimations = array of TAnimation;

  { all of an element, or of one of its pseudo-elements }
  TElementAnimations = class(TGarbageCollected)
  public
    Element: TElement;
    PseudoId: TPseudoId;
    { those of the style sheet first, in its order, and then those of scripts }
    List: TAnimations;
    Transitions: TAnimations;
    { without and with them }
    Base, Style: TComputedStyle;
    Applied: TAppliedValues;
    procedure Trace(Visitor: TVisitor); override;
    function IsEmpty: Boolean;
    { What they come to now. UpTo: only those before this one, and this one }
    function Values(Engine: TStyleEngine; UpTo: TAnimation = nil): TAppliedValues;
    { what of them needs its own place among the layers }
    function Kinds: TAnimatedKinds;
    { ends all but those of scripts }
    procedure CancelThoseOfStyle;
    function RunningTransition(ID: TCSSPropertyID): TAnimation;
  end;

  { those of a page, and its clock }
  TPageAnimations = class(TWindowPart)
  private
    { the time of the frame, in seconds }
    FTime: Double;
    { no frame before this }
    FNextTime: Double;
    FIsMoving: Boolean;
    { something has been changed since the frame has begun, so the next one must be looked at }
    FIsWoken: Boolean;
    { they are at their end, and their promises are kept as soon as the script that runs is done }
    FFinishing: TAnimations;
    { of a picture: a style was changed in place }
    FHasPainted: Boolean;
    function GetTime: Double;
    { some of the list may be hidden by others }
    procedure LetGo(Entry: TElementAnimations);
    procedure Step(Entry: TElementAnimations; out IsMoving: Boolean; var WakeTime: Double);
    procedure Frame;
  public
    List: array of TElementAnimations;
    { document.timeline }
    Timeline: TDocumentTimeline;
    procedure Trace(Visitor: TVisitor); override;
    { nil if there is none }
    function Find(Element: TElement; PseudoId: TPseudoId): TElementAnimations;
    { makes it if there is none }
    function Ensure(Element: TElement; PseudoId: TPseudoId): TElementAnimations;
    procedure Remove(Entry: TElementAnimations);
    { sees to it that there is a next frame }
    procedure Wake;
    procedure TellFinishLater(Animation: TAnimation);
    procedure TellFinishNow;
    { Those of a picture made with SVG have no window, and so no frames of their own: whoever paints the picture says
      what time it is, in seconds. Wait becomes after how many seconds something may look different again, Infinity if
      never }
    function MoveTo(Now: Double; Engine: TStyleEngine; out Wait: Double): TPictureChange;
    property Time: Double read GetTime;
  end;

{ '::before' and the like. Empty for the element itself }
function PseudoName(PseudoId: TPseudoId): UnicodeString;

{ nil if there are none, unless MayCreate }
function AnimationsOf(Window: TDOMWindow; MayCreate: Boolean = False): TPageAnimations;
{ May an animation change this? }
function IsAnimatable(ID: TCSSPropertyID): Boolean;

{ for a picture made with SVG }
function NewPictureAnimations: TPageAnimations;

procedure RegisterAnimations;

var
  { those of the picture whose styles are being worked out. nil if it is a page }
  PictureAnimations: TPageAnimations = nil;

implementation

uses
  Math, v8.builtins, v8.contexts, v8.install, v8.isolate, v8.js_objects, v8.object_, v8.promise, v8.roots,
  blaise.platform, blink.idl, blink.event, blink.v8_binding,
  blink.css_value_keywords, blink.css_values, blink.css_primitive_value, blink.css_unparsed_values,
  blink.css_direction_aware_resolver, blink.computed_style_text, blink.interpolation,
  blink.property_registration, blink.page_layout, blink.layout_object, blink.svg_layout;

type
  P = TCSSPropertyID;

const
  { frames are not further apart than this, in seconds, however long each takes }
  kLongestWait = 1;
  { in a tab that nobody sees only the events matter }
  kWaitWhileHidden = 1;

var
  PreviousBeforeFrame: procedure(Window: TDOMWindow);
  { the function that is called in a microtask, 0 until it is needed }
  FinishId: LongInt = 0;
  LastSequence: Int64 = 0;
  { see CalculateTiming. Only while commitStyles() asks }
  WithEnds: Boolean = False;

function AnimationsOf(Window: TDOMWindow; MayCreate: Boolean): TPageAnimations;
begin
  Result := TPageAnimations(Window.Parts['animations']);
  if (Result <> nil) or not MayCreate then Exit;
  Result := TPageAnimations.Create(Window, iDocumentTimeline);
  Result.Timeline := TDocumentTimeline.Create(Result);
  Window.Parts['animations'] := Result;
end;

function NewPictureAnimations: TPageAnimations;
begin
  Result := TPageAnimations.Create(nil, iDocumentTimeline);
  Result.Timeline := TDocumentTimeline.Create(Result);
end;

function PseudoName(PseudoId: TPseudoId): UnicodeString;
begin
  case PseudoId of
    kPseudoIdBefore: Result := '::before';
    kPseudoIdAfter: Result := '::after';
    kPseudoIdMarker: Result := '::marker';
    else Result := '';
  end;
end;

{ of one that may be settled already }
procedure ResolveIfPending(Promise, Value: TTagged);
begin
  if PromiseState(Promise) = TPromiseState.kPending then FulfillPromise(Promise, Value);
end;

{ --- TKeyframeEffect --- }

procedure TKeyframeEffect.Trace(Visitor: TVisitor);
var
  I, J: SizeInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
  Visitor.Trace(Animation);
  Visitor.Trace(Timing.Easing);
  for I := 0 to High(Keyframes) do
  begin
    Visitor.Trace(Keyframes[I].Easing);
    Visitor.Trace(Keyframes[I].Properties);
  end;
  for I := 0 to High(Properties) do
    for J := 0 to High(Properties[I].Frames) do
    begin
      Visitor.Trace(Properties[I].Frames[J].Value);
      Visitor.Trace(Properties[I].Frames[J].Easing);
    end;
end;

function TKeyframeEffect.IdlInterface: LongInt;
begin
  Result := iKeyframeEffect;
end;

procedure TKeyframeEffect.Changed;
begin
  if Target <> nil then Target.NoteStyleChange(kAnimationChanged);
end;

function TKeyframeEffect.Has(ID: TCSSPropertyID): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(Properties) do
    if Properties[I].ID = ID then Exit(True);
  Result := False;
end;

function TKeyframeEffect.Changes: TAnimatedProperties;
var
  I, J, K: SizeInt;
  Item: TAnimatedProperty;
begin
  if Properties <> nil then Exit(Properties);
  Result := nil;
  Item := Default(TAnimatedProperty);
  for I := 0 to High(Keyframes) do
    for J := 0 to Keyframes[I].Properties.Count - 1 do
    begin
      Item.ID := Keyframes[I].Properties[J].ID;
      Item.CustomName := Keyframes[I].Properties[J].CustomName;
      K := High(Result);
      while (K >= 0) and ((Result[K].ID <> Item.ID) or (Result[K].CustomName <> Item.CustomName)) do Dec(K);
      if K < 0 then Insert(Item, Result, Length(Result));
    end;
end;

{ What a property has in a style, as something that can be put into a style again. A property of the page's own that has
  no type is only a text. }
function ValueIn(Engine: TStyleEngine; Style: TComputedStyle; ID: TCSSPropertyID; const CustomName: TAtomicString):
  TCSSValue;
var
  Variable: TStyleVariable;
  Registration: TPropertyRegistration;
begin
  if ID <> TCSSPropertyID.kVariable then Exit(ComputedStyleValue(Style, ID));
  Result := nil;
  if not Style.FindVariable(CustomName, Variable) then
  begin
    { nobody has said anything of it, so it is what @property gives it at first }
    Registration := nil;
    if Engine.Settings.Registry <> nil then Registration := Engine.Settings.Registry.Find(CustomName);
    if Registration <> nil then Result := Registration.InitialValue;
    Exit;
  end;
  Result := Variable.Value;
  if (Result = nil) and (Variable.Data <> nil) then Result := TCSSUnparsedDeclarationValue.Create(Variable.Data);
end;

{ Not what says how animations go, and not what must be known before the values of others can be. After
  kAnimationAffectingProperties in css_animations.cc }
function IsAnimatable(ID: TCSSPropertyID): Boolean;
begin
  case ID of
    P.kInvalid, P.kAll, P.kAnimation, P.kAnimationName, P.kAnimationDuration, P.kAnimationDelay, P.kAnimationDirection,
    P.kAnimationFillMode, P.kAnimationIterationCount, P.kAnimationPlayState, P.kAnimationTimingFunction,
    P.kAnimationComposition, P.kAnimationTimeline, P.kAnimationRange, P.kAnimationRangeStart, P.kAnimationRangeEnd,
    P.kTransition, P.kTransitionProperty, P.kTransitionDuration, P.kTransitionDelay, P.kTransitionTimingFunction,
    P.kTransitionBehavior, P.kContain, P.kContainerName, P.kContainerType, P.kDirection, P.kTextCombineUpright,
    P.kTextOrientation, P.kUnicodeBidi, P.kWillChange, P.kWritingMode: Result := False;
    else Result := True;
  end;
end;

{ For each keyframe the style is worked out as if it were in effect. So all that a value can depend on is right: em, the
  variables, and the rules of the parent. }
procedure TKeyframeEffect.Resolve(Engine: TStyleEngine; Resolver: TStyleResolver; const Around: TStyleSurroundings;
  Base: TComputedStyle);
var
  Style: TComputedStyle;
  Declared: TCSSPropertyValueSet;
  ID: TCSSPropertyID;
  Frame: TFrameValue;
  I, J, Place, Last: SizeInt;
  Neutral: TFrameValue;
begin
  Properties := nil;
  for I := 0 to High(Keyframes) do
  begin
    Declared := Keyframes[I].Properties;
    if (Declared = nil) or (Declared.Count = 0) then Continue;
    Style := Resolver.StyleWithAnimations(Target, PseudoId, Around, Declared, nil);
    if Style = nil then Exit;
    for J := 0 to Declared.Count - 1 do
    begin
      if not IsAnimatable(Declared[J].ID) then Continue;
      ID := Declared[J].ID;
      if ID <> TCSSPropertyID.kVariable then ID := ResolveSurrogateProperty(ID, Style.WritingMode, Style.Direction);
      Frame.Offset := Keyframes[I].Offset;
      Frame.Easing := Keyframes[I].Easing;
      Frame.IsAuto := not Keyframes[I].HasComposite;
      if Keyframes[I].HasComposite then Frame.Composite := Keyframes[I].Composite else Frame.Composite := Composite;
      Frame.Value := ValueIn(Engine, Style, ID, Declared[J].CustomName);
      if Frame.Value = nil then Continue;
      Place := High(Properties);
      while (Place >= 0) and ((Properties[Place].ID <> ID) or (Properties[Place].CustomName <> Declared[J].CustomName))
        do Dec(Place);
      if Place < 0 then
      begin
        Place := Length(Properties);
        SetLength(Properties, Place + 1);
        Properties[Place].ID := ID;
        Properties[Place].CustomName := Declared[J].CustomName;
        Properties[Place].Frames := nil;
      end;
      Last := High(Properties[Place].Frames);
      { in a style sheet several keyframes at the same place are one }
      if (Last >= 0) and (Animation <> nil) and (Animation.Kind = TAnimationKind.kCSSAnimation) and
        (Properties[Place].Frames[Last].Offset = Frame.Offset) then Properties[Place].Frames[Last] := Frame
      else Insert(Frame, Properties[Place].Frames, Last + 1);
    end;
  end;
  { where a property is not in the first or in the last keyframe, it goes from or to what the element has anyway }
  for I := 0 to High(Properties) do
  begin
    Neutral.Value := nil;
    Neutral.Composite := TComposite.kReplace;
    Neutral.IsAuto := False;
    Neutral.Easing := nil;
    if (Animation <> nil) and (Animation.Kind = TAnimationKind.kCSSAnimation) and (Keyframes <> nil) then
      Neutral.Easing := Keyframes[0].Easing;
    if Properties[I].Frames[0].Offset > 0 then
    begin
      Neutral.Offset := 0;
      Insert(Neutral, Properties[I].Frames, 0);
    end;
    if Properties[I].Frames[High(Properties[I].Frames)].Offset < 1 then
    begin
      Neutral.Offset := 1;
      Insert(Neutral, Properties[I].Frames, Length(Properties[I].Frames));
    end;
  end;
end;

{ Underlying is what there is without this animation. nil if that cannot be said }
function ValueAt(const Animated: TAnimatedProperty; Progress: Double; Underlying: TCSSValue): TCSSValue;

  { together with what is there without it, where it is to be added to that }
  function Full(const Frame: TFrameValue): TFrameValue;
  begin
    Result := Frame;
    if Frame.Value = nil then Result.Value := Underlying
    else if (Frame.Composite <> TComposite.kReplace) and (Underlying <> nil) then
      Result.Value := AddValues(Animated.ID, Underlying, Frame.Value,
        Frame.Composite = TComposite.kAccumulate);
  end;

var
  I: SizeInt;
  A, B: TFrameValue;
begin
  { the last one that has begun; but the last of all has nothing behind it }
  I := 0;
  while (I + 2 < Length(Animated.Frames)) and (Animated.Frames[I + 1].Offset <= Progress) do Inc(I);
  if Length(Animated.Frames) = 1 then Exit(Full(Animated.Frames[0]).Value);
  A := Full(Animated.Frames[I]);
  B := Full(Animated.Frames[I + 1]);
  if A.Offset = B.Offset then
  begin
    if Progress < A.Offset then Exit(A.Value) else Exit(B.Value);
  end;
  if (A.Value = nil) or (B.Value = nil) then Exit(nil);
  Progress := Ease(A.Easing, (Progress - A.Offset) / (B.Offset - A.Offset));
  { "none" becomes a transform that does nothing, as it does in between }
  case Animated.ID of
    TCSSPropertyID.kTransform, TCSSPropertyID.kTranslate, TCSSPropertyID.kRotate, TCSSPropertyID.kScale: ;
    else
      if Progress = 0 then Exit(A.Value);
      if Progress = 1 then Exit(B.Value);
  end;
  Result := InterpolateOrSwap(Animated.ID, A.Value, B.Value, Progress);
end;

{ --- TAnimation --- }

constructor TAnimation.Create(APage: TPageAnimations; AKind: TAnimationKind; AEffect: TKeyframeEffect);
begin
  inherited Create(APage.Window, iAnimation);
  FPage := APage;
  Kind := AKind;
  Effect := AEffect;
  if Effect <> nil then Effect.Animation := Self;
  FStartTime := kNoTime;
  FHoldTime := kNoTime;
  FPreviousTime := kNoTime;
  FPendingRate := kNoTime;
  FPlaybackRate := 1;
  Timeline := APage.Timeline;
  Inc(LastSequence);
  Sequence := LastSequence;
  FLastPhase := TPhase.kNone;
end;

procedure TAnimation.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FPage);
  Visitor.Trace(Effect);
  Visitor.Trace(Timeline);
  Visitor.Trace(StartValue);
  Visitor.Trace(EndValue);
  Visitor.Trace(ReversingStart);
  Visitor.TraceValue(FReady);
  Visitor.TraceValue(FFinished);
end;

function TAnimation.IdlInterface: LongInt;
begin
  case Kind of
    TAnimationKind.kCSSAnimation: Result := iCSSAnimation;
    TAnimationKind.kCSSTransition: Result := iCSSTransition;
    else Result := iAnimation;
  end;
end;

{ --- the clock of one animation: https://drafts.csswg.org/web-animations-1/#animations --- }

{ of the timeline that it goes by. NaN if it has none }
function TAnimation.TimelineTime: Double;
begin
  if Timeline = nil then Result := kNoTime else Result := Timeline.CurrentTime;
end;

function TAnimation.EffectEnd: Double;
begin
  if Effect = nil then Result := 0 else Result := Effect.Timing.EndTime;
end;

{ what the clock would show if nothing had stopped it }
function TAnimation.RunningTime: Double;
begin
  if IsNoTime(FStartTime) or IsNoTime(TimelineTime) then Result := kNoTime
  else Result := (TimelineTime - FStartTime) * FPlaybackRate;
end;

function TAnimation.GetCurrentTime: Double;
begin
  if not IsNoTime(FHoldTime) then Result := FHoldTime else Result := RunningTime;
end;

{ Sets the clock and does nothing else. }
procedure TAnimation.SeekSilently(Time: Double);
begin
  if not IsNoTime(FHoldTime) or IsNoTime(FStartTime) or IsNoTime(TimelineTime) or (FPlaybackRate = 0) then
    FHoldTime := Time
  else FStartTime := TimelineTime - Time / FPlaybackRate;
  if IsNoTime(TimelineTime) then FStartTime := kNoTime;
  FPreviousTime := kNoTime;
end;

procedure TAnimation.SetCurrentTime(Value: Double);
begin
  SeekSilently(Value);
  if FPending = TPendingTask.kPause then
  begin
    FHoldTime := Value;
    TakePendingRate;
    FStartTime := kNoTime;
    FPending := TPendingTask.kNone;
    SettleReady;
  end;
  UpdateFinished(True, False);
  Moved;
end;

procedure TAnimation.SetStartTime(Value: Double);
var
  Before: Double;
begin
  if IsNoTime(TimelineTime) and not IsNoTime(Value) then FHoldTime := kNoTime;
  Before := CurrentTime;
  TakePendingRate;
  FStartTime := Value;
  if IsNoTime(Value) then FHoldTime := Before
  else if FPlaybackRate <> 0 then FHoldTime := kNoTime;
  if FPending <> TPendingTask.kNone then
  begin
    FPending := TPendingTask.kNone;
    SettleReady;
  end;
  UpdateFinished(True, False);
  Moved;
end;

procedure TAnimation.SetPlaybackRate(Value: Double);
var
  Before: Double;
begin
  FPendingRate := kNoTime;
  Before := CurrentTime;
  FPlaybackRate := Value;
  if not IsNoTime(Before) then SetCurrentTime(Before);
  Moved;
end;

{ one that has been set but waits for the next frame counts already }
function TAnimation.EffectiveRate: Double;
begin
  if IsNoTime(FPendingRate) then Result := FPlaybackRate else Result := FPendingRate;
end;

procedure TAnimation.TakePendingRate;
begin
  if IsNoTime(FPendingRate) then Exit;
  FPlaybackRate := FPendingRate;
  FPendingRate := kNoTime;
end;

{ Changes the speed without a jump. }
procedure TAnimation.UpdatePlaybackRate(Value: Double);
var
  Before: TPlayState;
  Time: Double;
begin
  Before := PlayState;
  FPendingRate := Value;
  if FPending <> TPendingTask.kNone then Exit;
  case Before of
    TPlayState.kIdle, TPlayState.kPaused: TakePendingRate;
    TPlayState.kFinished:
      begin
        Time := RunningTime;
        if IsNoTime(Time) then FStartTime := kNoTime
        else if Value = 0 then FStartTime := TimelineTime
        else FStartTime := TimelineTime - Time / Value;
        TakePendingRate;
        UpdateFinished(False, False);
        Moved;
      end;
    else Play(False);
  end;
end;

{ It is stopped at its end, or let go on if it is not there any more. DidSeek: a script has set the time, which may then
  lie beyond the end. IsNow: whoever waits for the end hears of it at once, and not only after the script that runs. }
procedure TAnimation.UpdateFinished(DidSeek, IsNow: Boolean);
var
  Time, Last: Double;
begin
  if DidSeek then Time := CurrentTime else Time := RunningTime;
  if not IsNoTime(Time) and not IsNoTime(FStartTime) and (FPending = TPendingTask.kNone) then
  begin
    Last := EffectEnd;
    if (FPlaybackRate > 0) and (Time >= Last) then
    begin
      if DidSeek then FHoldTime := Time
      else if IsNoTime(FPreviousTime) then FHoldTime := Last
      else FHoldTime := Max(FPreviousTime, Last);
    end
    else if (FPlaybackRate < 0) and (Time <= 0) then
    begin
      if DidSeek then FHoldTime := Time
      else if IsNoTime(FPreviousTime) then FHoldTime := 0
      else FHoldTime := Min(FPreviousTime, 0.0);
    end
    else if (FPlaybackRate <> 0) and not IsNoTime(TimelineTime) then
    begin
      if DidSeek and not IsNoTime(FHoldTime) then FStartTime := TimelineTime - FHoldTime / FPlaybackRate;
      FHoldTime := kNoTime;
    end;
  end;
  FPreviousTime := CurrentTime;
  if PlayState = TPlayState.kFinished then
  begin
    if FHasToldFinish then Exit;
    if IsNow then TellFinish
    else FPage.TellFinishLater(Self);
  end
  else if FHasToldFinish then
  begin
    { there is a new promise for the next end }
    FHasToldFinish := False;
    FFinished := 0;
  end;
end;

procedure TAnimation.TellFinish;
begin
  if FHasToldFinish or (PlayState <> TPlayState.kFinished) then Exit;
  FHasToldFinish := True;
  SettleFinished;
  TellScript('finish');
end;

{ Something but the time that goes by has moved it, so there has to be a frame. }
procedure TAnimation.Moved;
begin
  Enlist;
  FPage.Wake;
end;

{ One of a script has its place with its target as long as it has a say there, or will have by itself. }
procedure TAnimation.Enlist;
var
  Page: TPageAnimations;
  Entry: TElementAnimations;
  Place: SizeInt;
begin
  if (Kind <> TAnimationKind.kScript) or (ReplaceState = TReplaceState.kRemoved) or
    (PlayState = TPlayState.kIdle) then Exit;
  Page := FPage;
  if Effect = nil then Entry := Page.Ensure(nil, kPseudoIdNone)
  else Entry := Page.Ensure(Effect.Target, Effect.PseudoId);
  { the one that was made last is the strongest }
  Place := Length(Entry.List);
  while (Place > 0) and (Entry.List[Place - 1].Kind = TAnimationKind.kScript) and
    (Entry.List[Place - 1].Sequence >= Sequence) do Dec(Place);
  if (Place < Length(Entry.List)) and (Entry.List[Place] = Self) then Exit;
  Insert(Self, Entry.List, Place);
end;

{ takes it away from its target }
procedure TAnimation.Delist;
var
  Page: TPageAnimations;
  Entry: TElementAnimations;
  I: SizeInt;
begin
  Page := FPage;
  for Entry in Page.List do
    for I := High(Entry.List) downto 0 do
      if Entry.List[I] = Self then Delete(Entry.List, I, 1);
end;

procedure TAnimation.SetEffect(Value: TKeyframeEffect);
var
  Other: TAnimation;
begin
  if Value = Effect then Exit;
  { it can only belong to one }
  if (Value <> nil) and (Value.Animation <> nil) then
  begin
    Other := Value.Animation;
    Other.SetEffect(nil);
  end;
  { what waits for the first frame waits for it with the new one }
  Delist;
  if Effect <> nil then
  begin
    Effect.Changed;
    Effect.Animation := nil;
  end;
  Effect := Value;
  if Effect <> nil then Effect.Animation := Self;
  UpdateFinished(False, False);
  Moved;
end;

function TAnimation.ValuesUpToThis(Engine: TStyleEngine): TAppliedValues;
var
  Page: TPageAnimations;
  Entry: TElementAnimations;
  Before: TAnimations;
  State: TReplaceState;
begin
  Result := nil;
  Page := FPage;
  if Effect = nil then Exit;
  Entry := Page.Ensure(Effect.Target, Effect.PseudoId);
  Before := Copy(Entry.List);
  State := ReplaceState;
  ReplaceState := TReplaceState.kActive;
  Enlist;
  { it may be new, or have been let go long ago, so that its keyframes are not worked out for the element as it is now }
  Effect.Changed;
  Styled(Effect.Target);
  WithEnds := True;
  Result := Entry.Values(Engine, Self);
  WithEnds := False;
  ReplaceState := State;
  Entry.List := Before;
  Effect.Changed;
end;

procedure TAnimation.EffectLeaves;
begin
  if Kind = TAnimationKind.kScript then Delist;
end;

procedure TAnimation.EffectChanged;
begin
  UpdateFinished(False, False);
  Moved;
end;

procedure TAnimation.SetTimeline(Value: TDocumentTimeline);
begin
  if Timeline = Value then Exit;
  Timeline := Value;
  if not IsNoTime(FStartTime) then FHoldTime := kNoTime;
  UpdateFinished(False, False);
  Moved;
end;

function TAnimation.Calculate: TCalculatedTiming;
var
  Timing: TTiming;
begin
  Timing := TTiming.Create;
  if Effect <> nil then Timing := Effect.Timing;
  Result := CalculateTiming(Timing, CurrentTime, PlaybackRate, WithEnds);
end;

function TAnimation.PlayState: TPlayState;
var
  Time: Double;
begin
  Time := CurrentTime;
  if IsNoTime(Time) and IsNoTime(FStartTime) and (FPending = TPendingTask.kNone) then Exit(TPlayState.kIdle);
  if (FPending = TPendingTask.kPause) or IsNoTime(FStartTime) and (FPending <> TPendingTask.kPlay) then
    Exit(TPlayState.kPaused);
  if not IsNoTime(Time) and ((EffectiveRate > 0) and (Time >= EffectEnd) or (EffectiveRate < 0) and (Time <= 0)) then
    Exit(TPlayState.kFinished);
  Result := TPlayState.kRunning;
end;

function TAnimation.Play(IsFromStart: Boolean): Boolean;
var
  Time, Seek, Rate: Double;
  WasPausing, WasPending: Boolean;
begin
  Rate := EffectiveRate;
  Time := CurrentTime;
  Seek := kNoTime;
  if (Rate >= 0) and (IsNoTime(Time) or IsFromStart and ((Time < 0) or (Time >= EffectEnd))) then Seek := 0
  else if (Rate < 0) and (IsNoTime(Time) or IsFromStart and ((Time <= 0) or (Time > EffectEnd))) then
  begin
    { backwards from an end that there is not }
    if IsInfinite(EffectEnd) then Exit(False);
    Seek := EffectEnd;
  end;
  Result := True;
  WasPausing := FPending = TPendingTask.kPause;
  WasPending := FPending <> TPendingTask.kNone;
  if not IsNoTime(Seek) then FHoldTime := Seek;
  if not IsNoTime(FHoldTime) then FStartTime := kNoTime;
  FPending := TPendingTask.kNone;
  if IsNoTime(FHoldTime) and not WasPausing and IsNoTime(FPendingRate) then Exit;
  if not WasPending then FReady := 0;
  FPending := TPendingTask.kPlay;
  UpdateFinished(False, False);
  Moved;
end;

function TAnimation.Pause: Boolean;
begin
  Result := True;
  if PlayState = TPlayState.kPaused then Exit;
  if IsNoTime(CurrentTime) then
    if EffectiveRate >= 0 then FHoldTime := 0
    else if IsInfinite(EffectEnd) then Exit(False)
    else FHoldTime := EffectEnd;
  if FPending = TPendingTask.kNone then FReady := 0;
  FPending := TPendingTask.kPause;
  UpdateFinished(False, False);
  Moved;
end;

function TAnimation.Finish: Boolean;
var
  Last: Double;
begin
  if (EffectiveRate = 0) or (EffectiveRate > 0) and IsInfinite(EffectEnd) then Exit(False);
  TakePendingRate;
  Last := 0;
  if FPlaybackRate > 0 then Last := EffectEnd;
  SeekSilently(Last);
  if IsNoTime(FStartTime) and not IsNoTime(TimelineTime) then FStartTime := TimelineTime - Last / FPlaybackRate;
  if (FPending <> TPendingTask.kNone) and not IsNoTime(FStartTime) then
  begin
    if FPending = TPendingTask.kPause then FHoldTime := kNoTime;
    FPending := TPendingTask.kNone;
    SettleReady;
  end;
  UpdateFinished(True, True);
  Moved;
  Result := True;
end;

{ To the other direction, from where it is. }
function TAnimation.Turn: Boolean;
var
  Before: Double;
begin
  Before := FPendingRate;
  FPendingRate := -EffectiveRate;
  Result := Play(True);
  if not Result then FPendingRate := Before;
end;

procedure TAnimation.Cancel;

  { Whoever waits for its end hears that there is none. Nobody has to: it is no mistake of the page. }
  procedure Reject;

    procedure RejectOne(Promise: TTagged);
    begin
      if (Promise = 0) or (PromiseState(Promise) <> TPromiseState.kPending) then Exit;
      MarkAsHandled(Promise);
      RejectPromise(Promise, NewDOMException(TDOMExceptionCode.kAbortError, 'The user aborted a request.'));
    end;

  begin
    RejectOne(FReady);
    RejectOne(FFinished);
  end;

var
  WasIdle: Boolean;
begin
  WasIdle := PlayState = TPlayState.kIdle;
  if not WasIdle then
  begin
    TakePendingRate;
    if ((FReady <> 0) or (FFinished <> 0)) and Window.IsShown then RunInRealm(Window.Realm, Reject);
    FPending := TPendingTask.kNone;
    FReady := 0;
    FFinished := 0;
    FHasToldFinish := False;
  end;
  FHoldTime := kNoTime;
  FStartTime := kNoTime;
  FPreviousTime := kNoTime;
  if WasIdle then Exit;
  if Window.IsShown then
  begin
    TellEvents;
    TellScript('cancel');
  end;
  if Kind = TAnimationKind.kScript then Delist;
end;

procedure TAnimation.StartIfPending;
var
  Now, Time: Double;
begin
  if (FPending = TPendingTask.kNone) or IsNoTime(TimelineTime) then Exit;
  Now := TimelineTime;
  if FPending = TPendingTask.kPause then
  begin
    if IsNoTime(FHoldTime) then FHoldTime := RunningTime;
    TakePendingRate;
    FStartTime := kNoTime;
  end
  else if not IsNoTime(FHoldTime) then
  begin
    TakePendingRate;
    if FPlaybackRate = 0 then FStartTime := Now
    else
    begin
      FStartTime := Now - FHoldTime / FPlaybackRate;
      FHoldTime := kNoTime;
    end;
  end
  else if not IsNoTime(FPendingRate) then
  begin
    { it goes on from the same place at another speed }
    Time := RunningTime;
    TakePendingRate;
    if FPlaybackRate = 0 then
    begin
      FHoldTime := Time;
      FStartTime := Now;
    end
    else FStartTime := Now - Time / FPlaybackRate;
  end;
  FPending := TPendingTask.kNone;
  SettleReady;
end;

function TAnimation.GetIsPending: Boolean;
begin
  Result := FPending <> TPendingTask.kNone;
end;

function TAnimation.GetIsPaused: Boolean;
begin
  Result := PlayState = TPlayState.kPaused;
end;

function TAnimation.IsMoving: Boolean;
begin
  Result := IsPending or (PlayState = TPlayState.kRunning) and (FPlaybackRate <> 0) and not IsNoTime(TimelineTime);
end;

function TAnimation.IsRelevant: Boolean;
var
  Now: TCalculatedTiming;
begin
  if Effect = nil then Exit(False);
  Now := Calculate;
  Result := Now.IsInEffect or Now.IsCurrent;
end;

function TAnimation.ReadyPromise: TTagged;
begin
  if FReady = 0 then
  begin
    FReady := NewPromise;
    if not IsPending then FulfillPromise(FReady, Window.Realm.Wrap(Self));
  end;
  Result := FReady;
end;

function TAnimation.FinishedPromise: TTagged;
begin
  if FFinished = 0 then
  begin
    FFinished := NewPromise;
    if FHasToldFinish then FulfillPromise(FFinished, Window.Realm.Wrap(Self));
  end;
  Result := FFinished;
end;

procedure TAnimation.SettleReady;

  procedure Settle;
  begin
    ResolveIfPending(FReady, Window.Realm.Wrap(Self));
  end;

begin
  if (FReady <> 0) and Window.IsShown then RunInRealm(Window.Realm, Settle);
end;

procedure TAnimation.SettleFinished;

  procedure Settle;
  begin
    ResolveIfPending(FFinished, Window.Realm.Wrap(Self));
  end;

begin
  if (FFinished <> 0) and Window.IsShown then RunInRealm(Window.Realm, Settle);
end;

{ --- events --- }

{ of a script's object, and not of the element }
procedure TAnimation.TellScript(const EventType: UnicodeString);
var
  Event: TEvent;
begin
  if not HasListeners(EventType) then Exit;
  Event := TEvent.CreateOf(iAnimationPlaybackEvent, EventType);
  Event.IsTrusted := True;
  if not IsNoTime(CurrentTime) then Event.Fields.PutNumber('currentTime', CurrentTime * 1000);
  Event.Fields.PutNumber('timelineTime', FPage.Time * 1000);
  FireBeforeFrame(Window, Self, Event);
end;

{ of the element: animationstart, transitionend and the like }
procedure TAnimation.Tell(const EventType: UnicodeString; Elapsed: Double);
var
  Event: TEvent;
begin
  { in a picture there is nobody who could hear it }
  if (Window = nil) or (Effect = nil) or (Effect.Target = nil) then Exit;
  if Kind = TAnimationKind.kCSSAnimation then
  begin
    Event := TEvent.CreateOf(iAnimationEvent, 'animation' + EventType, True);
    Event.Fields.PutText('animationName', Name.Text);
  end
  else
  begin
    Event := TEvent.CreateOf(iTransitionEvent, 'transition' + EventType, True, EventType = 'end');
    Event.Fields.PutText('propertyName', GetCSSPropertyName(TransitionProperty));
  end;
  Event.IsTrusted := True;
  Event.Fields.PutNumber('elapsedTime', Elapsed);
  Event.Fields.PutText('pseudoElement', PseudoName(Effect.PseudoId));
  FireBeforeFrame(Window, Effect.Target, Event);
end;

{ A frame may come late, and then more than one thing has happened since the last one. }
procedure TAnimation.TellEvents;
var
  Now: TCalculatedTiming;
  Before, Phase: TPhase;
  Iteration, StartElapsed, EndElapsed: Double;
begin
  Now := Calculate;
  Before := FLastPhase;
  Phase := Now.Phase;
  Iteration := FLastIteration;
  FLastPhase := Phase;
  FLastIteration := Now.CurrentIteration;
  if (Kind <> TAnimationKind.kScript) and (Effect <> nil) then
  begin
    { a delay less than 0 has it begin in the middle }
    StartElapsed := Max(0.0, Min(-Effect.Timing.StartDelay, Effect.Timing.ActiveDuration));
    EndElapsed := Effect.Timing.ActiveDuration;
    if (Kind = TAnimationKind.kCSSTransition) and (Before = TPhase.kNone) and (Phase <> TPhase.kNone) then
    begin
      Tell('run', StartElapsed);
      Before := TPhase.kBefore;
    end;
    case Phase of
      TPhase.kNone:
        if Before in [TPhase.kBefore, TPhase.kActive] then Tell('cancel', 0);
      TPhase.kBefore:
        case Before of
          TPhase.kActive: Tell('end', StartElapsed);
          TPhase.kAfter:
            begin
              Tell('start', EndElapsed);
              Tell('end', StartElapsed);
            end;
        end;
      TPhase.kActive:
        case Before of
          TPhase.kNone, TPhase.kBefore: Tell('start', StartElapsed);
          TPhase.kAfter: Tell('start', EndElapsed);
          else
            if (Kind = TAnimationKind.kCSSAnimation) and (Now.CurrentIteration <> Iteration) then
              Tell('iteration', Now.CurrentIteration * Effect.Timing.Duration);
        end;
      TPhase.kAfter:
        case Before of
          TPhase.kNone, TPhase.kBefore:
            begin
              Tell('start', StartElapsed);
              Tell('end', EndElapsed);
            end;
          TPhase.kActive: Tell('end', EndElapsed);
        end;
    end;
  end;
end;

{ --- TElementAnimations --- }

procedure TElementAnimations.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  Visitor.Trace(Element);
  Visitor.Trace(Base);
  Visitor.Trace(Style);
  for I := 0 to High(List) do Visitor.Trace(List[I]);
  for I := 0 to High(Transitions) do Visitor.Trace(Transitions[I]);
  for I := 0 to High(Applied) do Visitor.Trace(Applied[I].Value);
end;

function TElementAnimations.IsEmpty: Boolean;
begin
  Result := (List = nil) and (Transitions = nil);
end;

function TElementAnimations.RunningTransition(ID: TCSSPropertyID): TAnimation;
begin
  for Result in Transitions do
    if Result.TransitionProperty = ID then Exit;
  Result := nil;
end;

procedure TElementAnimations.CancelThoseOfStyle;
var
  Animation: TAnimation;
  All, Rest: TAnimations;
begin
  All := nil;
  Rest := nil;
  for Animation in List do
    if Animation.Kind = TAnimationKind.kScript then Insert(Animation, Rest, Length(Rest))
    else Insert(Animation, All, Length(All));
  All := Concat(All, Transitions);
  List := Rest;
  Transitions := nil;
  Applied := nil;
  Style := nil;
  for Animation in All do Animation.Cancel;
end;

function TElementAnimations.Values(Engine: TStyleEngine; UpTo: TAnimation): TAppliedValues;
var
  Animation: TAnimation;
  Now: TCalculatedTiming;
  Underlying, Value: TCSSValue;
  Place, I: SizeInt;
begin
  Result := nil;
  if Base = nil then Exit;
  { one after the other: what the one before has made is what is there for the next }
  for Animation in List do
  begin
    if Animation.Effect = nil then Continue;
    Now := Animation.Calculate;
    if not Now.IsInEffect then Continue;
    for I := 0 to High(Animation.Effect.Properties) do
      with Animation.Effect.Properties[I] do
      begin
        Place := High(Result);
        while (Place >= 0) and ((Result[Place].ID <> ID) or (Result[Place].CustomName <> CustomName)) do Dec(Place);
        if Place >= 0 then Underlying := Result[Place].Value else Underlying := ValueIn(Engine, Base, ID, CustomName);
        Value := ValueAt(Animation.Effect.Properties[I], Now.Progress, Underlying);
        if Value = nil then Continue;
        if Place < 0 then
        begin
          Place := Length(Result);
          SetLength(Result, Place + 1);
          Result[Place].ID := ID;
          Result[Place].CustomName := CustomName;
          Result[Place].IsTransition := False;
          Result[Place].IsOverridden := False;
        end;
        Result[Place].Value := Value;
      end;
    if Animation = UpTo then Exit;
  end;
  for Animation in Transitions do
  begin
    Now := Animation.Calculate;
    if not Now.IsInEffect then Continue;
    Place := Length(Result);
    SetLength(Result, Place + 1);
    Result[Place].ID := Animation.TransitionProperty;
    Result[Place].CustomName := Default(TAtomicString);
    Result[Place].Value := InterpolateOrSwap(Animation.TransitionProperty, Animation.StartValue, Animation.EndValue,
      Now.Progress);
    Result[Place].IsTransition := True;
    Result[Place].IsOverridden := False;
  end;
end;

{ also of those that have not begun yet, so that the layers need not change when they do }
function TElementAnimations.Kinds: TAnimatedKinds;

  procedure Add(ID: TCSSPropertyID);
  begin
    case ID of
      TCSSPropertyID.kOpacity: Include(Result, kAnimatesOpacity);
      TCSSPropertyID.kTransform: Include(Result, kAnimatesTransform);
      TCSSPropertyID.kTranslate: Include(Result, kAnimatesTranslate);
      TCSSPropertyID.kRotate: Include(Result, kAnimatesRotate);
      TCSSPropertyID.kScale: Include(Result, kAnimatesScale);
      TCSSPropertyID.kFilter: Include(Result, kAnimatesFilter);
      TCSSPropertyID.kBackdropFilter: Include(Result, kAnimatesBackdropFilter);
    end;
  end;

var
  Animation: TAnimation;
  I: SizeInt;
begin
  Result := [];
  for Animation in List do
    if (Animation.Effect <> nil) and Animation.IsRelevant then
      for I := 0 to High(Animation.Effect.Properties) do Add(Animation.Effect.Properties[I].ID);
  for Animation in Transitions do Add(Animation.TransitionProperty);
end;

{ --- frames --- }

{ Is the style of anything else made from this one? Then a value that is inherited cannot be changed here alone. }
function IsLeaf(Entry: TElementAnimations): Boolean;
var
  Child: TNode;
begin
  if Entry.PseudoId <> kPseudoIdNone then Exit(True);
  if Entry.Element.ShadowRoot <> nil then Exit(False);
  if Entry.Base.PseudoElementStyles * [kPseudoIdBefore, kPseudoIdAfter, kPseudoIdMarker, kPseudoIdFirstLine,
    kPseudoIdFirstLetter] <> [] then Exit(False);
  Child := Entry.Element.FirstChild;
  while Child <> nil do
  begin
    if Child.IsElementNode then Exit(False);
    Child := Child.NextSibling;
  end;
  Result := True;
end;

{ Does it only change how the element is painted, so that no box moves? }
function IsOnlyPainted(Entry: TElementAnimations; ID: TCSSPropertyID): Boolean;
var
  IsInSvg: Boolean;
begin
  IsInSvg := Entry.Element.IsSVGElement;
  case ID of
    TCSSPropertyID.kOpacity: Result := True;
    { in a drawing the shapes around it have to know }
    TCSSPropertyID.kTransform, TCSSPropertyID.kTranslate, TCSSPropertyID.kRotate, TCSSPropertyID.kScale,
    TCSSPropertyID.kTransformOrigin, TCSSPropertyID.kFilter, TCSSPropertyID.kBackdropFilter,
    TCSSPropertyID.kBackgroundColor, TCSSPropertyID.kBackgroundPositionX, TCSSPropertyID.kBackgroundPositionY,
    TCSSPropertyID.kBackgroundSize, TCSSPropertyID.kBorderTopColor, TCSSPropertyID.kBorderRightColor,
    TCSSPropertyID.kBorderBottomColor, TCSSPropertyID.kBorderLeftColor, TCSSPropertyID.kBorderTopLeftRadius,
    TCSSPropertyID.kBorderTopRightRadius, TCSSPropertyID.kBorderBottomLeftRadius,
    TCSSPropertyID.kBorderBottomRightRadius, TCSSPropertyID.kOutlineColor, TCSSPropertyID.kOutlineWidth,
    TCSSPropertyID.kOutlineOffset, TCSSPropertyID.kBoxShadow, TCSSPropertyID.kClipPath,
    TCSSPropertyID.kPerspectiveOrigin, TCSSPropertyID.kObjectPosition: Result := not IsInSvg;
    { the lines under a text have taken over its colour already }
    TCSSPropertyID.kColor: Result := not IsInSvg and (Entry.Style.TextDecorations = nil) and IsLeaf(Entry);
    TCSSPropertyID.kTextShadow, TCSSPropertyID.kVisibility: Result := not IsInSvg and IsLeaf(Entry);
    TCSSPropertyID.kFill, TCSSPropertyID.kStroke, TCSSPropertyID.kFillOpacity, TCSSPropertyID.kStrokeOpacity,
    TCSSPropertyID.kStrokeDashoffset: Result := IsInSvg and IsLeaf(Entry);
    else Result := False;
  end;
end;

{ Does it only move a shape of a drawing, or change its outline? Then nothing but the boxes around it has to know. }
function IsOfOneShape(Entry: TElementAnimations; ID: TCSSPropertyID): Boolean;
begin
  case ID of
    TCSSPropertyID.kTransform, TCSSPropertyID.kTranslate, TCSSPropertyID.kRotate, TCSSPropertyID.kScale,
    TCSSPropertyID.kTransformOrigin, TCSSPropertyID.kStrokeWidth, TCSSPropertyID.kStrokeDasharray,
    TCSSPropertyID.kCx, TCSSPropertyID.kCy, TCSSPropertyID.kR, TCSSPropertyID.kRx, TCSSPropertyID.kRy,
    TCSSPropertyID.kX, TCSSPropertyID.kY, TCSSPropertyID.kD:
      Result := Entry.Element.IsSVGElement and CanLayoutAlone(LayoutObjectOf(Entry.Element));
    else Result := False;
  end;
end;

{ Brings the style of Entry to the values of this moment. }
procedure ApplyNow(Entry: TElementAnimations; Engine: TStyleEngine);
var
  Next: TAppliedValues;
  I: SizeInt;
  IsSame, IsOnlyPaint, IsShape, IsMoved: Boolean;
begin
  Next := Entry.Values(Engine);
  { the same properties as the last time, and in the same order? }
  IsSame := Length(Next) = Length(Entry.Applied);
  if IsSame then
    for I := 0 to High(Next) do
      IsSame := IsSame and (Next[I].ID = Entry.Applied[I].ID) and (Next[I].CustomName = Entry.Applied[I].CustomName)
        and (Next[I].IsTransition = Entry.Applied[I].IsTransition);
  IsMoved := False;
  IsOnlyPaint := IsSame and (Entry.Style <> nil) and (Entry.Style <> Entry.Base);
  if IsSame then
  begin
    { those of steps() mostly stay }
    IsSame := False;
    for I := 0 to High(Next) do
      if not Entry.Applied[I].IsOverridden and not TCSSValue.Same(Next[I].Value, Entry.Applied[I].Value) then
      begin
        IsSame := True;
        if IsOnlyPaint then
        begin
          IsShape := IsOfOneShape(Entry, Next[I].ID);
          IsMoved := IsMoved or IsShape;
          IsOnlyPaint := IsShape or IsOnlyPainted(Entry, Next[I].ID);
        end;
      end;
    if not IsSame then Exit;
  end;
  if not IsOnlyPaint then
  begin
    Entry.Element.NoteStyleChange(kAnimationChanged);
    Exit;
  end;
  for I := 0 to High(Next) do
    if not Entry.Applied[I].IsOverridden and not TCSSValue.Same(Next[I].Value, Entry.Applied[I].Value) then
    begin
      Engine.ChangeStyle(Entry.Style, Entry.Element, Entry.PseudoId, Next[I].ID, Next[I].Value);
      Entry.Applied[I].Value := Next[I].Value;
    end;
  if IsMoved then LayoutAlone(LayoutObjectOf(Entry.Element));
  { so that it is painted once more }
  if WindowOf(Entry.Element) <> nil then Inc(WindowOf(Entry.Element).MoveVersion)
  else if PictureAnimations <> nil then PictureAnimations.FHasPainted := True;
end;

{ Nothing moves the element any more, and its style does not have any of that in it either. Until it has got a new one,
  that one has to be told from what was only a step on the way. }
function IsLeft(Entry: TElementAnimations): Boolean;
begin
  Result := Entry.IsEmpty and (Entry.PseudoId = kPseudoIdNone) and (Entry.Applied = nil);
end;

procedure TPageAnimations.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(List) do Visitor.Trace(List[I]);
  for I := 0 to High(FFinishing) do Visitor.Trace(FFinishing[I]);
  Visitor.Trace(Timeline);
end;

{ Between two frames the time stands still, so that all of a script sees the same one. If there are no frames now, it is
  that of the clock, and there will be a frame. }
function TPageAnimations.GetTime: Double;
begin
  if (Window <> nil) and not FIsMoving then
  begin
    FTime := Window.Now / 1000;
    FIsMoving := True;
    FNextTime := 0;
    RequestFrame(Window);
  end;
  Result := FTime;
end;

{ --- the end of an animation is told in a microtask --- }

function FinishTask(const A: TArguments): TTagged;
var
  Window: TDOMWindow;
  Animations: TPageAnimations;
begin
  Result := UndefinedValue;
  Window := WindowOfRealm(CurrentRealm);
  if Window = nil then Exit;
  Animations := AnimationsOf(Window);
  if Animations <> nil then Animations.TellFinishNow;
end;

procedure TPageAnimations.TellFinishLater(Animation: TAnimation);
var
  Other: TAnimation;

  procedure Queue;
  begin
    if FinishId = 0 then FinishId := RegisterBuiltin(FinishTask);
    EnqueueMicrotask(NewBuiltinClosure(FinishId, EmptyString, 0, 0));
  end;

begin
  for Other in FFinishing do
    if Other = Animation then Exit;
  if Window = nil then Exit;
  Insert(Animation, FFinishing, Length(FFinishing));
  if (Length(FFinishing) = 1) and Window.IsShown then RunInRealm(Window.Realm, Queue);
end;

procedure TPageAnimations.TellFinishNow;
var
  Animation: TAnimation;
  All: TAnimations;
begin
  All := FFinishing;
  FFinishing := nil;
  for Animation in All do Animation.TellFinish;
end;

{ --- TDocumentTimeline --- }

constructor TDocumentTimeline.Create(APage: TPageAnimations; AOrigin: Double);
begin
  FPage := APage;
  FOrigin := AOrigin;
end;

procedure TDocumentTimeline.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FPage);
end;

function TDocumentTimeline.IdlInterface: LongInt;
begin
  Result := iDocumentTimeline;
end;

function TDocumentTimeline.GetCurrentTime: Double;
begin
  if (FPage = nil) or (FPage.Window <> nil) and not FPage.Window.IsShown then Result := kNoTime else Result :=
    FPage.Time - FOrigin;
end;

function TPageAnimations.Find(Element: TElement; PseudoId: TPseudoId): TElementAnimations;
begin
  for Result in List do
    if (Result.Element = Element) and (Result.PseudoId = PseudoId) then Exit;
  Result := nil;
end;

function TPageAnimations.Ensure(Element: TElement; PseudoId: TPseudoId): TElementAnimations;
begin
  Result := Find(Element, PseudoId);
  if Result = nil then
  begin
    Result := TElementAnimations.Create;
    Result.Element := Element;
    Result.PseudoId := PseudoId;
    Insert(Result, List, Length(List));
  end;
  if Element <> nil then Element.SetFlag(kHasAnimationsFlag);
end;

procedure TPageAnimations.Remove(Entry: TElementAnimations);
var
  I: SizeInt;
  IsLast: Boolean;
begin
  IsLast := True;
  for I := High(List) downto 0 do
    if List[I] = Entry then Delete(List, I, 1)
    else if List[I].Element = Entry.Element then IsLast := False;
  if IsLast and (Entry.Element <> nil) then Entry.Element.SetFlag(kHasAnimationsFlag, False);
end;

procedure TPageAnimations.Wake;
begin
  GetTime;
  FIsMoving := True;
  FIsWoken := True;
  FNextTime := 0;
  if Window <> nil then RequestFrame(Window);
end;

{ WakeTime becomes when the next one that waits for its delay begins, if that is earlier. }
procedure TPageAnimations.Step(Entry: TElementAnimations; out IsMoving: Boolean; var WakeTime: Double);
var
  Animation: TAnimation;
  All: TAnimations;
  Now: TCalculatedTiming;
  I: SizeInt;
begin
  IsMoving := False;
  All := Concat(Entry.List, Entry.Transitions);
  for Animation in All do
  begin
    Animation.StartIfPending;
    Animation.UpdateFinished(False, False);
    Animation.TellEvents;
    if not Animation.IsMoving then Continue;
    Now := Animation.Calculate;
    if (Now.Phase = TPhase.kBefore) and (Animation.PlaybackRate > 0) and (Animation.Effect <> nil) then
      WakeTime := Min(WakeTime, Time + (Animation.Effect.Timing.StartDelay - Animation.CurrentTime) /
        Animation.PlaybackRate)
    { out of the page there is nothing to see, only its end counts }
    else if (Entry.Element <> nil) and Entry.Element.IsConnected then IsMoving := True
    else if Animation.PlaybackRate > 0 then
      WakeTime := Min(WakeTime, Time + (Animation.EffectEnd - Animation.CurrentTime) / Animation.PlaybackRate)
    else WakeTime := Min(WakeTime, Time - Animation.CurrentTime / Animation.PlaybackRate);
  end;
  { A transition is gone once it is over. An animation of a script is too, unless it has left something. }
  for I := High(Entry.Transitions) downto 0 do
    if Entry.Transitions[I].PlayState in [TPlayState.kFinished, TPlayState.kIdle] then
      Delete(Entry.Transitions, I, 1);
  for I := High(Entry.List) downto 0 do
    if (Entry.List[I].Kind = TAnimationKind.kScript) and not Entry.List[I].IsRelevant and
      (Entry.List[I].PlayState in [TPlayState.kFinished, TPlayState.kIdle]) then Delete(Entry.List, I, 1);
end;

{ An animation of a script that has left something behind, as "fill: forwards" says, would stay for ever. If later ones
  that are over too have changed all that it changed, nobody can see it any more:
  https://drafts.csswg.org/web-animations-1/#replacing-animations }
procedure TPageAnimations.LetGo(Entry: TElementAnimations);
var
  Hidden, Own: TAnimatedProperties;
  Kept: TAnimations;
  Animation: TAnimation;
  I, J, K: SizeInt;
  IsHidden: Boolean;
begin
  if Length(Entry.List) < 2 then Exit;
  Hidden := nil;
  for I := High(Entry.List) downto 0 do
  begin
    Animation := Entry.List[I];
    if (Animation.Kind <> TAnimationKind.kScript) or (Animation.ReplaceState = TReplaceState.kRemoved) or
      (Animation.PlayState <> TPlayState.kFinished) or (Animation.Effect = nil) or
      not Animation.Calculate.IsInEffect then Continue;
    Own := Animation.Effect.Changes;
    IsHidden := (Animation.ReplaceState = TReplaceState.kActive) and (Own <> nil);
    for J := 0 to High(Own) do
    begin
      K := High(Hidden);
      while (K >= 0) and ((Hidden[K].ID <> Own[J].ID) or (Hidden[K].CustomName <> Own[J].CustomName)) do Dec(K);
      if K >= 0 then Continue;
      IsHidden := False;
      Insert(Own[J], Hidden, Length(Hidden));
    end;
    if not IsHidden then Continue;
    Animation.ReplaceState := TReplaceState.kRemoved;
  end;
  { the first one hears of it first }
  Kept := nil;
  for Animation in Entry.List do
    if Animation.ReplaceState = TReplaceState.kRemoved then Animation.TellScript('remove')
    else Insert(Animation, Kept, Length(Kept));
  if (Length(Kept) < Length(Entry.List)) and (Entry.Element <> nil) then
    Entry.Element.NoteStyleChange(kAnimationChanged);
  Entry.List := Kept;
end;

function TPageAnimations.MoveTo(Now: Double; Engine: TStyleEngine; out Wait: Double): TPictureChange;
var
  Around: TPageAnimations;
  Entries: array of TElementAnimations;
  Entry: TElementAnimations;
  Version: QWord;
  IsMoving: Boolean;
  WakeTime: Double;
begin
  Wait := Infinity;
  WakeTime := Infinity;
  FTime := Now;
  FHasPainted := False;
  Result := kPictureStays;
  Entries := Copy(List);
  if Entries = nil then Exit;
  Version := VersionOf(Engine.Document);
  { a picture may be shown within another one }
  Around := PictureAnimations;
  PictureAnimations := Self;
  for Entry in Entries do
  begin
    Step(Entry, IsMoving, WakeTime);
    if IsMoving then Wait := 0;
    ApplyNow(Entry, Engine);
    if IsLeft(Entry) then Remove(Entry);
  end;
  PictureAnimations := Around;
  if VersionOf(Engine.Document) <> Version then
  begin
    Result := kPictureRestyles;
    { with the new styles others may begin }
    WakeTime := Now;
  end
  else if FHasPainted then Result := kPicturePaints;
  Wait := Min(Wait, WakeTime - Now);
end;

procedure WakeFrame(Window: TDOMWindow);
begin
  RequestFrame(Window);
end;

procedure TPageAnimations.Frame;
var
  Entries: array of TElementAnimations;
  Entry: TElementAnimations;
  Layout: TPageLayout;
  Engine: TStyleEngine;
  IsMoving, IsAny: Boolean;
  WakeTime, Now, Wait: Double;
begin
  Now := Window.FrameTime / 1000;
  { too early for this page: another frame was asked for by somebody else }
  if FIsMoving and (Now < FNextTime) then
  begin
    Window.Post(WakeFrame, Max(0, Ceil((FNextTime - Now) * 1000) - 16));
    Exit;
  end;
  FTime := Now;
  FIsMoving := True;
  FIsWoken := False;
  Layout := TPageLayout(Window.Parts['layout']);
  Engine := nil;
  if Layout <> nil then Engine := Layout.Engine;
  IsAny := False;
  WakeTime := Infinity;
  { What scripts wait for happens only when all are at the time of this frame. }
  HoldMicrotasks;
  Entries := Copy(List);
  for Entry in Entries do
  begin
    { What has left the page has no style, and so nothing that comes from one. It may come back as something new. }
    if (Entry.Element <> nil) and (not Entry.Element.IsConnected or not Entry.Element.GetFlag(kHasAnimationsFlag)) then
    begin
      Entry.CancelThoseOfStyle;
      if Entry.IsEmpty then
      begin
        Remove(Entry);
        Continue;
      end;
    end;
    Step(Entry, IsMoving, WakeTime);
    LetGo(Entry);
    IsAny := IsAny or IsMoving;
    if (Engine <> nil) and (Entry.Element <> nil) and Entry.Element.IsConnected then ApplyNow(Entry, Engine);
    { the style of a pseudo-element is kept, as nobody else does it }
    if IsLeft(Entry) then Remove(Entry);
  end;
  ReleaseMicrotasks;
  { a script may have sent the page away }
  if not Window.IsShown then Exit;
  if FIsWoken then
  begin
    { a script that has heard of the end of one has begun or changed another }
    RequestFrame(Window);
    Exit;
  end;
  { Painting and laying out have taken so much time since the last frame, and as much is left for all else. }
  Wait := Min(WorkMicros / 1000000, kLongestWait);
  WorkMicros := 0;
  if Window.Frame.Root.IsHidden then Wait := kWaitWhileHidden;
  if not IsAny then
  begin
    FIsMoving := False;
    if IsInfinite(WakeTime) then Exit;
    Wait := Max(Wait, WakeTime - Now);
  end;
  FNextTime := Now + Wait;
  if Wait <= 0.017 then RequestFrame(Window)
  else Window.Post(WakeFrame, Min(1000000, Ceil(Wait * 1000) - 16));
end;

procedure StepAnimations(Window: TDOMWindow);
var
  Animations: TPageAnimations;
begin
  if Assigned(PreviousBeforeFrame) then PreviousBeforeFrame(Window);
  if not Window.IsShown then Exit;
  Animations := AnimationsOf(Window);
  if (Animations <> nil) and (Animations.FIsMoving or (Animations.List <> nil)) then Animations.Frame;
end;

procedure RegisterAnimations;
begin
  PreviousBeforeFrame := BeforeFrame;
  BeforeFrame := StepAnimations;
end;

end.
