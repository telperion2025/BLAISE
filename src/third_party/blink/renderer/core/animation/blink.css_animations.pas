{ blink.css_animations - what the style of an element says about animations and transitions, and which ones there are
  because of that. After Chromium 150's third_party/blink/renderer/core/animation/css/css_animations.*,
  css_animation_data.*, css_transition_data.* and css_timing_data.*. Copyright (C) 2013 Google Inc. All rights reserved.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/chromium.txt.

  Each time that an element gets a new style it comes by here. The names in "animation" are compared with the animations
  that run already: new ones begin, those that are gone end. What the style had before is compared with what it has now:
  where the two differ and "transition" says so, the way from one to the other is walked slowly.
  https://drafts.csswg.org/css-animations-1/ and https://drafts.csswg.org/css-transitions-1/

  What is different here:
  - Of @starting-style, animation-timeline, animation-range and the like nothing is known.
  - Properties of the page's own can be in keyframes, but have no transitions. }
unit blink.css_animations;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

procedure RegisterCSSAnimations;

implementation

uses
  Math, blink.atomic_string, blink.css_property_names, blink.css_property_value, blink.css_property_value_set,
  blink.css_parser_mode, blink.css_value, blink.css_value_keywords, blink.css_values, blink.css_primitive_value,
  blink.css_unparsed_values, blink.css_direction_aware_resolver, blink.style_rule, blink.dom, blink.computed_style,
  blink.computed_style_constants, blink.computed_style_text, blink.style_resolver, blink.style_engine,
  blink.interpolation, blink.timing, blink.local_frame, blink.dom_window, blink.heap, blink.svg_image, blink.animation;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

{ --- lists in a style --- }

function IsWord(Value: TCSSValue; ID: TCSSValueID): Boolean; inline;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = ID);
end;

function CountOf(Value: TCSSValue): SizeInt;
begin
  if Value is TCSSValueList then Result := TCSSValueList(Value).Count else Result := 1;
end;

{ A list that is too short begins again. }
function Nth(Value: TCSSValue; Index: SizeInt): TCSSValue;
begin
  if not (Value is TCSSValueList) then Exit(Value);
  if TCSSValueList(Value).Count = 0 then Exit(nil);
  Result := TCSSValueList(Value)[Index mod TCSSValueList(Value).Count];
end;

{ A number without a unit, or a time in seconds. Other is for a word. }
function NumberOf(Value: TCSSValue; Other: Double = 0): Double;
begin
  Result := Other;
  if Value is TCSSNumericLiteralValue then
    Value := TCSSNumericLiteralValue(Value).CreateCanonicalUnitValue;
  if Value is TCSSPrimitiveValue then
    if not TCSSPrimitiveValue(Value).GetValueIfKnown(Result) then Result := Other;
end;

function NameOf(Value: TCSSValue): TAtomicString;
begin
  if Value is TCSSCustomIdentValue then Result := TCSSCustomIdentValue(Value).Value
  else if Value is TCSSStringValue then Result := TAtomicString(TCSSStringValue(Value).Value)
  else Result := Default(TAtomicString);
end;

{ --- animations --- }

function TimingOf(Style: TComputedStyle; Index: SizeInt): TTiming;
var
  Value: TCSSValue;
begin
  Result := TTiming.Create;
  Result.Duration := Max(0.0, NumberOf(Nth(Style.AnimationDuration, Index)));
  Result.StartDelay := NumberOf(Nth(Style.AnimationDelay, Index));
  Value := Nth(Style.AnimationIterationCount, Index);
  if IsWord(Value, Kw.kInfinite) then Result.IterationCount := Infinity
  else Result.IterationCount := NumberOf(Value, 1);
  Value := Nth(Style.AnimationDirection, Index);
  if IsWord(Value, Kw.kReverse) then Result.Direction := TPlaybackDirection.kReverse
  else if IsWord(Value, Kw.kAlternate) then Result.Direction := TPlaybackDirection.kAlternate
  else if IsWord(Value, Kw.kAlternateReverse) then Result.Direction := TPlaybackDirection.kAlternateReverse;
  Value := Nth(Style.AnimationFillMode, Index);
  Result.Fill := TFillMode.kNone;
  if IsWord(Value, Kw.kForwards) then Result.Fill := TFillMode.kForwards
  else if IsWord(Value, Kw.kBackwards) then Result.Fill := TFillMode.kBackwards
  else if IsWord(Value, Kw.kBoth) then Result.Fill := TFillMode.kBoth;
end;

{ what animation-composition says }
function CompositeOf(Value: TCSSValue): TComposite;
begin
  if IsWord(Value, Kw.kAdd) then Result := TComposite.kAdd
  else if IsWord(Value, Kw.kAccumulate) then Result := TComposite.kAccumulate
  else Result := TComposite.kReplace;
end;

{ In their order. One rule may be for more than one place, as in "0%, 50%". Easing is for those that say nothing. }
function KeyframesOf(Rule: TStyleRuleKeyframes; Easing: TCSSValue): TKeyframes;
var
  Item: TStyleRuleBase;
  Frame: TKeyframe;
  Key: TKeyframeOffset;
  Own: TCSSValue;
  Place: SizeInt;
begin
  Result := nil;
  Frame := Default(TKeyframe);
  for Item in Rule.ChildRules do
  begin
    if not (Item is TStyleRuleKeyframe) then Continue;
    Frame.Properties := TStyleRuleKeyframe(Item).Properties;
    Frame.HasOffset := True;
    Frame.Easing := Easing;
    Own := Frame.Properties.GetPropertyCSSValue(P.kAnimationTimingFunction);
    if (Own <> nil) and not (Own is TCSSWideKeywordValue) then Frame.Easing := Nth(Own, 0);
    Own := Frame.Properties.GetPropertyCSSValue(P.kAnimationComposition);
    Frame.HasComposite := (Own <> nil) and not (Own is TCSSWideKeywordValue);
    Frame.Composite := CompositeOf(Nth(Own, 0));
    for Key in TStyleRuleKeyframe(Item).Keys do
    begin
      if Key.RangeName <> Kw.kInvalid then Continue;
      Frame.Offset := Key.Offset;
      Place := Length(Result);
      while (Place > 0) and (Result[Place - 1].Offset > Frame.Offset) do Dec(Place);
      Insert(Frame, Result, Place);
    end;
  end;
end;

{ Compares the names in the style with those that run. Entry becomes one if there is none and one is needed. }
procedure UpdateAnimations(Page: TPageAnimations; var Entry: TElementAnimations; Engine: TStyleEngine;
  Element: TElement; PseudoId: TPseudoId; Base: TComputedStyle);
var
  Before, Next, Rest: TAnimations;
  Animation: TAnimation;
  Rule: TStyleRuleKeyframes;
  Name: TAtomicString;
  I, J: SizeInt;
  IsPaused, IsNew: Boolean;
begin
  if (Entry = nil) and IsWord(Base.AnimationName, Kw.kNone) then Exit;
  Before := nil;
  if Entry <> nil then Before := Copy(Entry.List);
  Next := nil;
  for I := 0 to CountOf(Base.AnimationName) - 1 do
  begin
    Name := NameOf(Nth(Base.AnimationName, I));
    if Name.IsEmpty then Continue;
    Rule := Engine.FindKeyframes(Name, Element);
    if Rule = nil then Continue;
    { is it one that there was already? }
    Animation := nil;
    for J := 0 to High(Before) do
      if (Before[J].Kind = TAnimationKind.kCSSAnimation) and (Before[J].Name = Name) then
      begin
        Animation := Before[J];
        Delete(Before, J, 1);
        Break;
      end;
    IsNew := Animation = nil;
    if IsNew then
    begin
      Animation := TAnimation.Create(Page, TAnimationKind.kCSSAnimation, TKeyframeEffect.Create);
      Animation.Name := Name;
      Animation.Effect.Target := Element;
      Animation.Effect.PseudoId := PseudoId;
    end;
    if Animation.Effect <> nil then
    begin
      Animation.Effect.Composite := CompositeOf(Nth(Base.AnimationComposition, I));
      if not Animation.Effect.HasOwnTiming then Animation.Effect.Timing := TimingOf(Base, I);
      if not Animation.Effect.HasOwnKeyframes then Animation.Effect.Keyframes := KeyframesOf(Rule,
        Nth(Base.AnimationTimingFunction, I));
    end;
    IsPaused := IsWord(Nth(Base.AnimationPlayState, I), Kw.kPaused);
    if IsNew and IsPaused then Animation.Pause
    else if IsNew then Animation.Play
    { what a script has done with it stays as long as the style sheet does not say something else than before }
    else if IsPaused <> Animation.IsPausedByStyle then
      if IsPaused then Animation.Pause
      else if Animation.IsPaused then Animation.Play(False);
    Animation.IsPausedByStyle := IsPaused;
    Insert(Animation, Next, Length(Next));
  end;
  { those of scripts stay, and come last }
  Rest := nil;
  for J := High(Before) downto 0 do
    if Before[J].Kind = TAnimationKind.kCSSAnimation then Before[J].Cancel
    else Insert(Before[J], Rest, 0);
  Next := Concat(Next, Rest);
  if (Entry = nil) and (Next <> nil) then Entry := Page.Ensure(Element, PseudoId);
  if Entry <> nil then Entry.List := Next;
end;

{ --- transitions --- }

{ Is there a transition in the style that takes any time? }
function MayHaveTransitions(Style: TComputedStyle): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to Max(CountOf(Style.TransitionDuration), CountOf(Style.TransitionDelay)) - 1 do
    if Max(0.0, NumberOf(Nth(Style.TransitionDuration, I))) + NumberOf(Nth(Style.TransitionDelay, I)) > 0 then
      Exit(True);
  Result := False;
end;

{ how far it has come, after its curve }
function ProgressOf(Animation: TAnimation): Double;
begin
  Result := Animation.Calculate.Progress;
  if IsNoTime(Result) then Result := 1;
end;

{ as it would stand in a style sheet }
function AsDeclaration(Value: TCSSValue): TCSSValue;
begin
  if Value is TCSSUnparsedDeclarationValue then Result := Value
  else Result := TCSSUnparsedDeclarationValue.Create(TCSSVariableData.Create(Value.CssText, True));
end;

function IsAnimated(Entry: TElementAnimations; ID: TCSSPropertyID): Boolean;
var
  Animation: TAnimation;
begin
  if Entry <> nil then
    for Animation in Entry.List do
      if (Animation.Effect <> nil) and Animation.IsRelevant and Animation.Effect.Has(ID) then Exit(True);
  Result := False;
end;

{ Old may be nil: then nothing new begins. OldBase is the same style without what moves, or nil if nothing did. }
procedure UpdateTransitions(Page: TPageAnimations; var Entry: TElementAnimations; Element: TElement; PseudoId:
  TPseudoId; Old, OldBase, Base: TComputedStyle);
var
  { for each property which of the list is for it, from 1. 0 for none }
  Which: array[TCSSPropertyID] of Word;

  procedure Take(ID: TCSSPropertyID; Index: Word);
  var
    I: LongInt;
  begin
    if IsShorthand(ID) then
      for I := 0 to LonghandCount(ID) - 1 do Take(LonghandOf(ID, I), Index)
    else
      Which[ResolveSurrogateProperty(ID, Base.WritingMode, Base.Direction)] := Index;
  end;

  procedure TakeAll(Index: Word);
  var
    ID: TCSSPropertyID;
  begin
    for ID := kFirstCSSProperty to kLastLonghand do Which[ID] := Index;
  end;

  { Was the last value that was seen given by a transition? If none is running now, it has come to its end since then. }
  function WasInTransition(ID: TCSSPropertyID): Boolean;
  var
    I: SizeInt;
  begin
    if Entry <> nil then
      for I := 0 to High(Entry.Applied) do
        if Entry.Applied[I].IsTransition and (Entry.Applied[I].ID = ID) then Exit(True);
    Result := False;
  end;

  { Starts one from From to the value that the style has now. }
  procedure Start(ID: TCSSPropertyID; From, Target: TCSSValue; Duration, Delay: Double; Easing: TCSSValue;
    ReversingStart: TCSSValue; Shortening: Double);
  var
    Animation: TAnimation;
    Effect: TKeyframeEffect;
  begin
    Effect := TKeyframeEffect.Create;
    Effect.Target := Element;
    Effect.PseudoId := PseudoId;
    Effect.Timing := TTiming.Create;
    Effect.Timing.Duration := Duration;
    Effect.Timing.StartDelay := Delay;
    Effect.Timing.Fill := TFillMode.kBackwards;
    Effect.Timing.Easing := Easing;
    Animation := TAnimation.Create(Page, TAnimationKind.kCSSTransition, Effect);
    Animation.TransitionProperty := ID;
    Animation.StartValue := From;
    Animation.EndValue := Target;
    Animation.ReversingStart := ReversingStart;
    Animation.ReversingShortening := Shortening;
    if Entry = nil then Entry := Page.Ensure(Element, PseudoId);
    Insert(Animation, Entry.Transitions, Length(Entry.Transitions));
    Animation.Play;
  end;

  procedure Stop(Animation: TAnimation);
  var
    I: SizeInt;
  begin
    for I := High(Entry.Transitions) downto 0 do
      if Entry.Transitions[I] = Animation then Delete(Entry.Transitions, I, 1);
    Animation.Cancel;
  end;

  procedure LookAt(ID: TCSSPropertyID);
  var
    Running: TAnimation;
    From, Target, Turned: TCSSValue;
    Index: SizeInt;
    Duration, Delay, Shortening: Double;
    MayBeDiscrete: Boolean;
  begin
    Running := nil;
    if Entry <> nil then Running := Entry.RunningTransition(ID);
    if Running = nil then
      if (Old = nil) or Old.HasSameField(ID, Base) and (ID <> P.kDisplay) then Exit;
    Target := ComputedStyleValue(Base, ID);
    if Running <> nil then
    begin
      { it goes where it should }
      if TCSSValue.Same(Running.EndValue, Target) then Exit;
      From := InterpolateOrSwap(ID, Running.StartValue, Running.EndValue, ProgressOf(Running));
    end
    else
    begin
      { What the last frame showed of a transition that is over now is no value to begin another one from. It would never
        come to an end, but begin again and again from the last step. }
      if (OldBase <> nil) and WasInTransition(ID) then From := ComputedStyleValue(OldBase, ID)
      else From := ComputedStyleValue(Old, ID);
      if TCSSValue.Same(From, Target) or IsAnimated(Entry, ID) then Exit;
    end;
    Index := Which[ID] - 1;
    Duration := Max(0.0, NumberOf(Nth(Base.TransitionDuration, Index)));
    Delay := NumberOf(Nth(Base.TransitionDelay, Index));
    MayBeDiscrete := IsWord(Nth(Base.TransitionBehavior, Index), Kw.kAllowDiscrete);
    if (From = nil) or (Target = nil) or TCSSValue.Same(From, Target) or (Duration + Delay <= 0) or
      not MayBeDiscrete and (InterpolateValues(ID, From, Target, 0.5) = nil) then
    begin
      if Running <> nil then Stop(Running);
      Exit;
    end;
    if Running = nil then
    begin
      Start(ID, From, Target, Duration, Delay, Nth(Base.TransitionTimingFunction, Index), From, 1);
      Exit;
    end;
    Shortening := 1;
    Turned := From;
    { Back to where it came from, as when the mouse leaves a button again: that takes only as long as it has taken to
      come here. }
    if TCSSValue.Same(Running.ReversingStart, Target) then
    begin
      Shortening := Max(0.0, Min(1.0, Abs(ProgressOf(Running) * Running.ReversingShortening + 1 -
        Running.ReversingShortening)));
      Turned := Running.EndValue;
      Duration := Duration * Shortening;
      if Delay < 0 then Delay := Delay * Shortening;
    end;
    Stop(Running);
    Start(ID, From, Target, Duration, Delay, Nth(Base.TransitionTimingFunction, Index), Turned, Shortening);
  end;

var
  ID: TCSSPropertyID;
  Running: TAnimation;
  Item: TCSSValue;
  All: TAnimations;
  I: SizeInt;
begin
  if ((Entry = nil) or (Entry.Transitions = nil)) and ((Old = nil) or not MayHaveTransitions(Base)) then Exit;
  FillChar(Which, SizeOf(Which), 0);
  { if a property is in the list more than once, the last one counts }
  for I := 0 to CountOf(Base.TransitionProperty) - 1 do
  begin
    Item := Nth(Base.TransitionProperty, I);
    if IsWord(Item, Kw.kAll) or (Item is TCSSCustomIdentValue) and (TCSSCustomIdentValue(Item).PropertyID = P.kAll)
      then TakeAll(I + 1)
    else if (Item is TCSSCustomIdentValue) and TCSSCustomIdentValue(Item).IsKnownPropertyID then
      Take(TCSSCustomIdentValue(Item).PropertyID, I + 1);
  end;
  { those that run on although the style says nothing of them any more }
  if Entry <> nil then
  begin
    All := Copy(Entry.Transitions);
    for Running in All do
      if Which[Running.TransitionProperty] = 0 then Stop(Running);
  end;
  for ID := kFirstCSSProperty to kLastLonghand do
  begin
    if Which[ID] = 0 then Continue;
    case ID of
      P.kTransitionProperty, P.kTransitionDuration, P.kTransitionDelay, P.kTransitionTimingFunction,
      P.kTransitionBehavior, P.kAnimationName, P.kAnimationDuration, P.kAnimationDelay, P.kAnimationDirection,
      P.kAnimationFillMode, P.kAnimationIterationCount, P.kAnimationPlayState, P.kAnimationTimingFunction,
      P.kAnimationComposition, P.kWillChange, P.kDirection, P.kWritingMode, P.kTextOrientation: Continue;
    end;
    LookAt(ID);
  end;
end;

{ --- all of it --- }

{ This is TAnimateStyle of blink.style_engine. For nearly all elements it has nothing to do, and must say so fast. }
function Animate(Engine: TStyleEngine; Resolver: TStyleResolver; Element: TElement; PseudoId: TPseudoId;
  Old, Base: TComputedStyle; const Surroundings: TStyleSurroundings): TComputedStyle;
var
  Window: TDOMWindow;
  Page: TPageAnimations;
  Entry: TElementAnimations;
  Animation: TAnimation;
  Sets: array[Boolean] of TCSSPropertyValues;
  Declared: array[Boolean] of TCSSPropertyValueSet;
  IsTransition, MayMove, IsLeaving: Boolean;
  Before, OldBase: TComputedStyle;
  I: SizeInt;
begin
  Result := Base;
  if Base = nil then Exit;
  MayMove := not Base.SharesGroup(TStyleGroupID.kMotion, Engine.Settings.InitialStyle) and
    (not IsWord(Base.AnimationName, Kw.kNone) or MayHaveTransitions(Base));
  if not MayMove and not Element.GetFlag(kHasAnimationsFlag) then Exit;
  Window := WindowOf(Element);
  if Window <> nil then
  begin
    if not Window.IsShown then Exit;
    Page := AnimationsOf(Window, True);
  end
  else
  begin
    { a picture made with SVG is a page of its own, without a window }
    Page := PictureAnimations;
    if Page = nil then Exit;
  end;
  { one without the flag is left over from when the element was in the page before }
  Entry := Page.Find(Element, PseudoId);
  if (Entry <> nil) and not Element.GetFlag(kHasAnimationsFlag) then
  begin
    Entry.CancelThoseOfStyle;
    if Entry.IsEmpty then
    begin
      Page.Remove(Entry);
      Entry := nil;
    end
    else Element.SetFlag(kHasAnimationsFlag);
  end;
  OldBase := nil;
  if Entry <> nil then OldBase := Entry.Base;
  { what is not shown does not move }
  if (Base.Display = TDisplay.kNone) and not Base.IsEnsuredInDisplayNone and MayMove and (Old <> nil) or
    (Entry <> nil) and (Entry.RunningTransition(P.kDisplay) <> nil) then
  begin
    { but with "transition-behavior: allow-discrete" it is shown until the transition is over }
    Before := Old;
    if (Entry <> nil) and (Entry.Style <> nil) then Before := Entry.Style;
    if Before.Display <> TDisplay.kNone then UpdateTransitions(Page, Entry, Element, PseudoId, Before, OldBase, Base);
  end;
  IsLeaving := (Entry <> nil) and (Entry.RunningTransition(P.kDisplay) <> nil);
  if not IsLeaving and (Base.IsEnsuredInDisplayNone or (Base.Display = TDisplay.kNone)) then
  begin
    if Entry <> nil then
    begin
      Entry.CancelThoseOfStyle;
      if Entry.IsEmpty then Page.Remove(Entry);
    end;
    Exit;
  end;
  if (Entry <> nil) and (Entry.Style <> nil) then Old := Entry.Style;
  if (Old <> nil) and (Old.IsEnsuredInDisplayNone or (Old.Display = TDisplay.kNone)) then Old := nil;
  UpdateAnimations(Page, Entry, Engine, Element, PseudoId, Base);
  if Entry <> nil then
  begin
    Entry.Base := Base;
    for Animation in Entry.List do
      if Animation.Effect <> nil then Animation.Effect.Resolve(Engine, Resolver, Surroundings, Base);
  end;
  if not IsLeaving then UpdateTransitions(Page, Entry, Element, PseudoId, Old, OldBase, Base);
  { a pseudo-element has nobody else who remembers its style for the next time }
  if (Entry = nil) and (PseudoId <> kPseudoIdNone) and MayMove then Entry := Page.Ensure(Element, PseudoId);
  if Entry = nil then Exit;
  Entry.Base := Base;
  Entry.Style := Base;
  Entry.Applied := nil;
  if Entry.IsEmpty then
  begin
    if (PseudoId = kPseudoIdNone) or not MayMove then Page.Remove(Entry);
    Exit;
  end;
  Entry.Applied := Entry.Values(Engine);
  if Entry.Applied <> nil then
  begin
    Sets[False].Clear;
    Sets[True].Clear;
    for I := 0 to High(Entry.Applied) do
      with Entry.Applied[I] do
        if ID <> P.kVariable then Sets[IsTransition].Add(ID, Value)
        else Sets[IsTransition].AddCustom(CustomName, AsDeclaration(Value), False);
    for IsTransition := False to True do
    begin
      Declared[IsTransition] := nil;
      if Sets[IsTransition].Count > 0 then
        Declared[IsTransition] := TCSSPropertyValueSet.Create(Sets[IsTransition], kHTMLStandardMode);
    end;
    Result := Resolver.StyleWithAnimations(Element, PseudoId, Surroundings, Declared[False], Declared[True]);
    if Result = nil then Exit(Base);
    Result.SetIsEnsuredInDisplayNone(Base.IsEnsuredInDisplayNone);
    for I := 0 to High(Entry.Applied) do
      if Entry.Applied[I].ID <> P.kVariable then
        Entry.Applied[I].IsOverridden := not Resolver.IsWonByAnimation(Entry.Applied[I].ID);
  end;
  if Entry.Kinds <> [] then Result.SetAnimatedKinds(Entry.Kinds);
  Entry.Style := Result;
end;

{ --- pictures made with SVG --- }

function NewAnimations: TGarbageCollected;
begin
  Result := NewPictureAnimations;
end;

function EnterAnimations(Animations: TGarbageCollected): TGarbageCollected;
begin
  Result := PictureAnimations;
  PictureAnimations := TPageAnimations(Animations);
end;

function MoveAnimations(Animations: TGarbageCollected; Now: Double; Engine: TStyleEngine;
  out Wait: Double): TPictureChange;
begin
  Result := TPageAnimations(Animations).MoveTo(Now, Engine, Wait);
end;

procedure RegisterCSSAnimations;
begin
  AnimateStyle := Animate;
  NewPictureMover := NewAnimations;
  EnterPictureMover := EnterAnimations;
  MovePicture := MoveAnimations;
end;

end.
