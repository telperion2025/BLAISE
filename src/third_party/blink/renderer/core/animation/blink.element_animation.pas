{ blink.element_animation - animations as scripts see them: element.animate(), getAnimations(), document.timeline,
  and the objects Animation, KeyframeEffect, CSSAnimation and CSSTransition. After Chromium 150's
  third_party/blink/renderer/core/animation/: animatable.*, animation.*, animation_effect.*, keyframe_effect.*,
  effect_input.*, timing_input.*, animation_input_helpers.*, document_animations.* and the .idl files beside them.
  Copyright (C) 2013-2016 Google Inc. All rights reserved. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/chromium.txt.

  What such an animation does is in blink.animation. Here is only what turns the objects of a script into it and back.
  Scripts count in milliseconds, and all within in seconds.

  What is different here:
  - Only the timeline of a document is there, and none that goes by scrolling. So a delay in per cent is an error.
  - The keyframes of a style sheet are told with all that is said of one place in one object. }
unit blink.element_animation;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

{ Tells the bindings which procedure stands behind each member. }
procedure RegisterElementAnimations;

implementation

uses
  Math, v8.objects, v8.roots, v8.isolate, v8.iterator, v8.js_objects, v8.object_, v8.string_, blink.atomic_string,
  blink.idl, blink.v8_binding, blink.script_wrappable, blink.dom, blink.dom_window, blink.local_frame,
  blink.page_layout,
  blink.reflection, blink.string_view, blink.computed_style, blink.computed_style_constants, blink.computed_style_text,
  blink.css_property_names, blink.css_property_value, blink.css_property_value_set, blink.css_value,
  blink.css_value_keywords,
  blink.css_primitive_value, blink.css_unparsed_values, blink.css_parser_context, blink.css_parser_mode,
  blink.css_tokenizer, blink.css_property_parser, blink.css_parsing_utils, blink.css_parsing_utils_effects,
  blink.css_selector_parser, blink.css_style_declaration, blink.css_unit_type, blink.css_variable_parser,
  blink.css_value_text, blink.style_property_serializer, blink.style_engine, blink.timing, blink.animation;

type
  P = TCSSPropertyID;

const
  kFillWords: array[TFillMode] of UnicodeString = ('auto', 'none', 'forwards', 'backwards', 'both');
  kDirectionWords: array[TPlaybackDirection] of UnicodeString = ('normal', 'reverse', 'alternate',
    'alternate-reverse');
  kCompositeWords: array[TComposite] of UnicodeString = ('replace', 'add', 'accumulate');
  kStateWords: array[TPlayState] of UnicodeString = ('idle', 'running', 'paused', 'finished');
  kReplaceWords: array[TReplaceState] of UnicodeString = ('active', 'removed', 'persisted');

{ --- times --- }

{ In milliseconds, without the noise that comes from counting in seconds.

  The factor is a constant with the type Double. Written as 1E6 in the division it would be a Single, because it fits
  into one, and Free Pascal divides a whole number by a Single with the 24 bits of a Single: a page that has been open
  for some minutes would then get times that are wrong by a hundredth of a millisecond. }
function Milliseconds(Seconds: Double): Double;
const
  kParts: Double = 1E6;
begin
  Result := Seconds * 1000;
  if Abs(Result) < 1E9 then Result := Round(Result * kParts) / kParts;
end;

function TimeValue(Seconds: Double): TTagged;
begin
  if IsNoTime(Seconds) then Result := NullValue else Result := NewNumber(Milliseconds(Seconds));
end;

procedure ReturnTime(C: TCall; Seconds: Double);
begin
  C.ReturnValue(TimeValue(Seconds));
end;

{ A time that a script gives, a number or null. Objects such as CSS.percent(50) are for timelines that are not here. }
function TakeTime(C: TCall; out Seconds: Double): Boolean;
begin
  Seconds := kNoTime;
  if C.IsNull(0) then Exit(True);
  Result := C.Args[0].Obj = nil;
  if Result then Seconds := C.Number(0) / 1000
  else C.ThrowType('CSSNumericValue must be a time value for time based animations.');
end;

{ --- keyframes --- }

function ContextOf(Document: TDocument): TCSSParserContext;
begin
  Result := TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode, not Document.IsXML, BaseUrl(Document));
end;

{ A timing function. It throws if the text is none. nil is linear. }
function EasingOf(C: TCall; Document: TDocument; const Text: UnicodeString): TCSSValue;
var
  Stream: TCSSParserTokenStream;
begin
  if Text = 'linear' then Exit(nil);
  Stream.Init(Text);
  Stream.ConsumeWhitespace;
  Result := ConsumeAnimationTimingFunction(Stream, ContextOf(Document));
  Stream.ConsumeWhitespace;
  if (Result <> nil) and Stream.AtEnd then Exit;
  Result := nil;
  if Text = '' then C.ThrowType('Easing may not be the empty string')
  else C.ThrowType('''' + Text + ''' is not a valid value for easing');
end;

function EasingText(Easing: TCSSValue): UnicodeString;
begin
  if (Easing = nil) or (Easing is TCSSUnparsedDeclarationValue) then Result := 'linear'
  { Chromium writes these out }
  else if (Easing is TCSSIdentifierValue) and (TCSSIdentifierValue(Easing).ValueID = TCSSValueID.kStepEnd) then
    Result := 'steps(1)'
  else if (Easing is TCSSIdentifierValue) and (TCSSIdentifierValue(Easing).ValueID = TCSSValueID.kStepStart) then
    Result := 'steps(1, start)'
  else Result := Easing.CssText;
end;

{ The property for a name in a keyframe: marginLeft, cssFloat, cssOffset or --mine. kInvalid if it cannot be animated }
function KeyframeProperty(const Name: UnicodeString): TCSSPropertyID;
begin
  Result := P.kInvalid;
  if Copy(Name, 1, 2) = '--' then
  begin
    if Length(Name) > 2 then Result := P.kVariable;
    Exit;
  end;
  if (Name = 'offset') or (Name = 'float') or (Name = 'composite') or (Name = 'easing') then Exit;
  if Name = 'cssFloat' then Exit(P.kFloat);
  if Name = 'cssOffset' then Exit(P.kOffset);
  { a dash is only for one's own }
  if Pos('-', Name) > 0 then Exit;
  Result := PropertyOfName(Name);
  if Result = P.kInvalid then Exit;
  Result := ResolveCSSPropertyID(Result);
  if not IsAnimatable(Result) then Result := P.kInvalid;
end;

{ the name of a property as a keyframe has it }
function KeyframeName(ID: TCSSPropertyID; const CustomName: TAtomicString): UnicodeString;
begin
  case ID of
    P.kVariable: Result := CustomName.Text;
    P.kFloat: Result := 'cssFloat';
    P.kOffset: Result := 'cssOffset';
    else Result := ScriptName(ID);
  end;
end;

type
  { what a script has written for one keyframe }
  TGivenKeyframe = record
    Offset: Double;
    HasOffset: Boolean;
    Easing: UnicodeString;
    Composite: UnicodeString;
    Names, Texts: array of UnicodeString;
  end;
  TGivenKeyframes = array of TGivenKeyframe;

procedure ClearGiven(out Given: TGivenKeyframe);
begin
  Given.Offset := kNoTime;
  Given.HasOffset := False;
  Given.Easing := 'linear';
  Given.Composite := 'auto';
  Given.Names := nil;
  Given.Texts := nil;
end;

{ The place of a keyframe: a number, or a text with a number or per cent. False if it has thrown. }
function TakeOffset(C: TCall; Document: TDocument; V: TTagged; var Given: TGivenKeyframe): Boolean;
var
  Stream: TCSSParserTokenStream;
  Value: TCSSPrimitiveValue;
begin
  Result := True;
  if IsNullOrUndefined(V) then Exit;
  if not IsString(V) then
  begin
    V := ToNumber(V);
    Given.Offset := NumberValue(V);
    if IsNan(Given.Offset) or IsInfinite(Given.Offset) then
    begin
      C.ThrowType('The provided double value is non-finite.');
      Exit(False);
    end;
    Given.HasOffset := True;
    Exit;
  end;
  Stream.Init(ToUnicodeString(V));
  Stream.ConsumeWhitespace;
  Value := ConsumeNumberOrPercent(Stream, ContextOf(Document), TCSSValueRange.kAll);
  if (Value <> nil) and Stream.AtEnd and Value.GetValueIfKnown(Given.Offset) then
  begin
    { per cent have become a part of 1 already }
    Given.HasOffset := True;
    Exit;
  end;
  C.ThrowType('timeline offset must be of the form [timeline-range-name] <percentage>');
  Result := False;
end;

{ All must be between 0 and 1, and none less than the one before. }
function AreOffsetsGood(C: TCall; const All: TGivenKeyframes): Boolean;
var
  I: SizeInt;
  Before: Double;
begin
  Before := NegInfinity;
  Result := False;
  for I := 0 to High(All) do
    if All[I].HasOffset then
    begin
      if All[I].Offset < Before then
      begin
        C.ThrowType('Offsets must be monotonically non-decreasing.');
        Exit;
      end;
      Before := All[I].Offset;
    end;
  for I := 0 to High(All) do
    if All[I].HasOffset and ((All[I].Offset < 0) or (All[I].Offset > 1)) then
    begin
      C.ThrowType('Offsets must be null or in the range [0,1].');
      Exit;
    end;
  Result := True;
end;

function IsCompositeWord(C: TCall; const Text: UnicodeString): Boolean;
var
  Kind: TComposite;
begin
  if Text = 'auto' then Exit(True);
  for Kind in TComposite do
    if kCompositeWords[Kind] = Text then Exit(True);
  C.ThrowType('The provided value ''' + Text + ''' is not a valid enum value of type CompositeOperationOrAuto.');
  Result := False;
end;

function FieldOf(Obj: TTagged; Name: PAnsiChar): TTagged; inline;
begin
  Result := GetProperty(Obj, InternalizeAscii(Name));
end;

{ undefined if the object is no list of any kind }
function IteratorMethodOf(V: TTagged): TTagged; inline;
begin
  Result := GetMethod(V, KeyOfName(Sym[yIterator]));
end;

{ the names of the object's own properties that can be animated, in their order }
function AnimatableNames(Obj: TTagged): TNameArray;
var
  Keys: TTagged;
  Name: UnicodeString;
  Descriptor: TPropertyDescriptor;
  I, Place: SizeInt;
begin
  Result := nil;
  Keys := OwnPropertyKeys(Obj, [TKeyFilter.kStrings]);
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    if not GetOwnPropertyDescriptor(Obj, ToPropertyKey(FixedArray(Keys).Items[I]), Descriptor) or
      (Descriptor.IsEnumerable <> 1) then Continue;
    Name := ToUnicodeString(ToString(FixedArray(Keys).Items[I]));
    if KeyframeProperty(Name) = P.kInvalid then Continue;
    Place := Length(Result);
    while (Place > 0) and (Result[Place - 1] > Name) do Dec(Place);
    Insert(Name, Result, Place);
  end;
end;

{ Several texts from an array, or one that is anything else. }
function TextsOf(V: TTagged): TNameArray;
var
  Items: TTagged;
  I: SizeInt;
begin
  if IsReceiver(V) and not IsNullOrUndefined(IteratorMethodOf(V)) then
  begin
    Items := IterableToList(V);
    Result := nil;
    SetLength(Result, FixedArray(Items).Length);
    for I := 0 to High(Result) do Result[I] := ToUnicodeString(ToString(FixedArray(Items).Items[I]));
  end
  else Result := [ToUnicodeString(ToString(V))];
end;

// [ { opacity: 0 }, { opacity: 1, offset: 0.7 } ]
function TakeArray(C: TCall; Document: TDocument; List, Method_: TTagged; out All: TGivenKeyframes): Boolean;
var
  Iterator: TIteratorRecord;
  Item, V: TTagged;
  Given: TGivenKeyframe;
  Name: UnicodeString;
begin
  Result := False;
  All := nil;
  Iterator := GetIteratorRecord(List, Method_);
  while IteratorStep(Iterator, Item) do
  begin
    ClearGiven(Given);
    if IsReceiver(Item) then
    begin
      V := FieldOf(Item, 'composite');
      if V <> UndefinedValue then
      begin
        Given.Composite := ToUnicodeString(ToString(V));
        if not IsCompositeWord(C, Given.Composite) then Exit;
      end;
      V := FieldOf(Item, 'easing');
      if V <> UndefinedValue then Given.Easing := ToUnicodeString(ToString(V));
      if not TakeOffset(C, Document, FieldOf(Item, 'offset'), Given) then Exit;
      for Name in AnimatableNames(Item) do
      begin
        V := GetProperty(Item, ToPropertyKey(NewText(Name)), Item);
        { several values are for the other form }
        if IsJSArray(V) then Continue;
        Insert(Name, Given.Names, Length(Given.Names));
        Insert(ToUnicodeString(ToString(V)), Given.Texts, Length(Given.Texts));
      end;
    end
    else if not IsNullOrUndefined(Item) then
    begin
      C.ThrowType('Keyframes must be objects, or null or undefined');
      Exit;
    end;
    Insert(Given, All, Length(All));
  end;
  Result := AreOffsetsGood(C, All);
end;

// { opacity: [0, 1], offset: [0, 0.7] }
function TakeObject(C: TCall; Document: TDocument; Obj: TTagged; out All: TGivenKeyframes): Boolean;
var
  Easings, Composites, Values: TNameArray;
  Offsets: array of TGivenKeyframe;
  { where the values of the list are, before "offset" has its say }
  Places: array of Double;
  Items, V: TTagged;
  Given: TGivenKeyframe;
  Name, Text: UnicodeString;
  I, At: SizeInt;
  Place: Double;
begin
  Result := False;
  All := nil;
  Composites := ['auto'];
  V := FieldOf(Obj, 'composite');
  if V <> UndefinedValue then Composites := TextsOf(V);
  for Text in Composites do
    if not IsCompositeWord(C, Text) then Exit;
  Easings := ['linear'];
  V := FieldOf(Obj, 'easing');
  if V <> UndefinedValue then Easings := TextsOf(V);
  Offsets := nil;
  V := FieldOf(Obj, 'offset');
  if IsReceiver(V) and not IsNullOrUndefined(IteratorMethodOf(V)) then
  begin
    Items := IterableToList(V);
    SetLength(Offsets, FixedArray(Items).Length);
    for I := 0 to High(Offsets) do
    begin
      ClearGiven(Offsets[I]);
      if not TakeOffset(C, Document, FixedArray(Items).Items[I], Offsets[I]) then Exit;
    end;
  end
  else if not IsNullOrUndefined(V) then
  begin
    SetLength(Offsets, 1);
    ClearGiven(Offsets[0]);
    if not TakeOffset(C, Document, V, Offsets[0]) then Exit;
  end;
  Places := nil;
  for Name in AnimatableNames(Obj) do
  begin
    Values := TextsOf(GetProperty(Obj, ToPropertyKey(NewText(Name)), Obj));
    for I := 0 to High(Values) do
    begin
      { one value alone is where it goes to }
      if Length(Values) = 1 then Place := 1 else Place := I / High(Values);
      At := 0;
      while (At < Length(Places)) and (Places[At] < Place) do Inc(At);
      if (At = Length(Places)) or (Places[At] <> Place) then
      begin
        ClearGiven(Given);
        Insert(Given, All, At);
        Insert(Place, Places, At);
      end;
      Insert(Name, All[At].Names, Length(All[At].Names));
      Insert(Values[I], All[At].Texts, Length(All[At].Texts));
    end;
  end;
  for I := 0 to High(All) do
  begin
    if I < Length(Offsets) then
    begin
      All[I].Offset := Offsets[I].Offset;
      All[I].HasOffset := Offsets[I].HasOffset;
    end;
    { these begin again if there are too few }
    if Easings <> nil then All[I].Easing := Easings[I mod Length(Easings)];
    if Composites <> nil then All[I].Composite := Composites[I mod Length(Composites)];
  end;
  Result := AreOffsetsGood(C, All);
  { also those that nobody needs have to be right }
  if Result then
    for I := Length(All) to High(Easings) do
    begin
      EasingOf(C, Document, Easings[I]);
      if C.HasThrown then Exit(False);
    end;
end;

{ What is not said lies evenly between those around it. }
procedure FillOffsets(var Keyframes: TKeyframes);
var
  I, J, Before: SizeInt;
begin
  if Keyframes = nil then Exit;
  if not Keyframes[High(Keyframes)].HasOffset then Keyframes[High(Keyframes)].Offset := 1;
  if (Length(Keyframes) > 1) and not Keyframes[0].HasOffset then Keyframes[0].Offset := 0;
  Before := 0;
  for I := 1 to High(Keyframes) do
    if Keyframes[I].HasOffset or (I = High(Keyframes)) then
    begin
      for J := Before + 1 to I - 1 do
        Keyframes[J].Offset := Keyframes[Before].Offset + (Keyframes[I].Offset - Keyframes[Before].Offset) *
          (J - Before) / (I - Before);
      Before := I;
    end;
end;

{ Reads one value. A text that is no value for the property says nothing. }
procedure ReadValue(Context: TCSSParserContext; ID: TCSSPropertyID; const Name, Text: UnicodeString;
  var Properties: TCSSPropertyValues);
var
  Stream: TCSSParserTokenStream;
  Value: TCSSValue;
  Ignored: Boolean;
begin
  Stream.Init(Text);
  if ID <> P.kVariable then
  begin
    ParsePropertyValue(ID, False, Stream, Context, Properties);
    Exit;
  end;
  Stream.EnsureLookAhead;
  Value := ConsumeCSSWideKeywordOnly(Stream, False, Ignored);
  if Value = nil then Value := ParseDeclarationValue(Text, False, Context);
  if Value <> nil then Properties.AddCustom(TAtomicString.Create(Name), Value, False);
end;

{ The keyframes that a script gives, in either form. False if it has thrown. }
function TakeKeyframes(C: TCall; Document: TDocument; Index: LongInt; out Keyframes: TKeyframes): Boolean;
var
  V, Method_: TTagged;
  All: TGivenKeyframes;
  Context: TCSSParserContext;
  I, J, Place: SizeInt;
  Order: array of SizeInt;
  Values, One: TCSSPropertyValues;

  { A shorthand comes first, the one for the most properties before all others: border, borderTop, borderTopColor. }
  function Weight(const Name: UnicodeString): LongInt;
  var
    ID: TCSSPropertyID;
  begin
    ID := KeyframeProperty(Name);
    if (ID <> P.kVariable) and IsShorthand(ID) then Result := LonghandCount(ID) else Result := 0;
  end;

begin
  Result := True;
  Keyframes := nil;
  V := C.Value(Index);
  if IsNullOrUndefined(V) then Exit;
  if not IsReceiver(V) then
  begin
    C.ThrowType('Keyframes must be objects, or null or undefined');
    Exit(False);
  end;
  Method_ := IteratorMethodOf(V);
  if IsNullOrUndefined(Method_) then Result := TakeObject(C, Document, V, All)
  else Result := TakeArray(C, Document, V, Method_, All);
  if not Result then Exit;
  Context := ContextOf(Document);
  SetLength(Keyframes, Length(All));
  for I := 0 to High(All) do
  begin
    Keyframes[I].Offset := All[I].Offset;
    Keyframes[I].HasOffset := All[I].HasOffset;
    Keyframes[I].Easing := EasingOf(C, Document, All[I].Easing);
    if C.HasThrown then Exit(False);
    Keyframes[I].HasComposite := All[I].Composite <> 'auto';
    Keyframes[I].Composite := TComposite.kReplace;
    if All[I].Composite = 'add' then Keyframes[I].Composite := TComposite.kAdd
    else if All[I].Composite = 'accumulate' then Keyframes[I].Composite := TComposite.kAccumulate;
    Order := nil;
    for J := 0 to High(All[I].Names) do
    begin
      Place := Length(Order);
      while (Place > 0) and (Weight(All[I].Names[Order[Place - 1]]) < Weight(All[I].Names[J])) do Dec(Place);
      Insert(J, Order, Place);
    end;
    Values.Clear;
    Keyframes[I].Names := nil;
    for J in Order do
      ReadValue(Context, KeyframeProperty(All[I].Names[J]), All[I].Names[J], All[I].Texts[J], Values);
    { those that were right are told again by getKeyframes() }
    for J := 0 to High(All[I].Names) do
    begin
      One.Clear;
      ReadValue(Context, KeyframeProperty(All[I].Names[J]), All[I].Names[J], All[I].Texts[J], One);
      if One.Count > 0 then
        Insert(TAtomicString.Create(All[I].Names[J]), Keyframes[I].Names, Length(Keyframes[I].Names));
    end;
    Keyframes[I].Properties := TCSSPropertyValueSet.Create(Values, TCSSParserMode.kHTMLStandardMode);
  end;
  FillOffsets(Keyframes);
end;

{ --- timing --- }

{ Takes over those fields that are there. False if it has thrown, and then nothing has changed. }
function TakeTiming(C: TCall; Document: TDocument; const Fields: TIdlValue; var Timing: TTiming): Boolean;
var
  Next: TTiming;
  Field: PIdlValue;
  Fill: TFillMode;
  Direction: TPlaybackDirection;

  function Delay(Name: PAnsiChar; var Seconds: Double): Boolean;
  begin
    Field := Fields.Field(Name);
    Result := (Field = nil) or (Field.Obj = nil);
    if not Result then C.ThrowType('Delay must be a finite double or percentage for animation delay.')
    else if Field <> nil then Seconds := Field.Number / 1000;
  end;

begin
  Result := False;
  Next := Timing;
  Field := Fields.Field('iterationStart');
  if Field <> nil then
  begin
    if Field.Number < 0 then
    begin
      C.ThrowType('iterationStart must be non-negative');
      Exit;
    end;
    Next.IterationStart := Field.Number;
  end;
  Field := Fields.Field('iterations');
  if Field <> nil then
  begin
    if IsNan(Field.Number) or (Field.Number < 0) then
    begin
      C.ThrowType('iterationCount must be non-negative');
      Exit;
    end;
    Next.IterationCount := Field.Number;
  end;
  Field := Fields.Field('duration');
  if Field <> nil then
  begin
    if Field.Obj <> nil then
    begin
      C.ThrowType('Setting duration using CSSNumericValue is not supported.');
      Exit;
    end;
    if (Field.Kind = TIdlKind.kDOMString) and (Field.Text = 'auto') then Next.Duration := kNoTime
    else if (Field.Kind = TIdlKind.kDOMString) or IsNan(Field.Number) or (Field.Number < 0) then
    begin
      C.ThrowType('duration must be non-negative or auto');
      Exit;
    end
    else Next.Duration := Field.Number / 1000;
  end;
  Field := Fields.Field('easing');
  if Field <> nil then
  begin
    Next.Easing := EasingOf(C, Document, Field.Text);
    if C.HasThrown then Exit;
  end;
  if not Delay('delay', Next.StartDelay) or not Delay('endDelay', Next.EndDelay) then Exit;
  Field := Fields.Field('fill');
  if Field <> nil then
    for Fill in TFillMode do
      if kFillWords[Fill] = Field.Text then Next.Fill := Fill;
  Field := Fields.Field('direction');
  if Field <> nil then
    for Direction in TPlaybackDirection do
      if kDirectionWords[Direction] = Field.Text then Next.Direction := Direction;
  Timing := Next;
  Result := True;
end;

{ --- effects --- }

function Effect(C: TCall): TKeyframeEffect; inline;
begin
  Result := TKeyframeEffect(C.This);
end;

{ of the document that the script belongs to }
function DocumentOf(C: TCall; Target: TElement): TDocument;
begin
  if Target <> nil then Result := Target.GetDocument
  else Result := WindowOfRealm(C.Realm).Document;
end;

{ So that a script that asks for the style at once gets the new one, and that there is a frame. }
procedure EffectChanged(Effect: TKeyframeEffect);
begin
  Effect.Changed;
  if Effect.Animation <> nil then Effect.Animation.EffectChanged;
end;

{ "::before". False if it has thrown }
function TakePseudo(C: TCall; Effect: TKeyframeEffect; const Text: UnicodeString): Boolean;
var
  Argument: TAtomicString;
  ID: TPseudoId;
begin
  ID := kPseudoIdInvalid;
  if (Text <> '') and (Text[1] = ':') then ID := ParsePseudoElement(Text, Argument);
  Result := not (ID in [kPseudoIdInvalid, kPseudoIdNone]);
  if not Result then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + Text + ''' is not a valid pseudo-element.');
    Exit;
  end;
  Effect.PseudoId := ID;
  Effect.PseudoText := Text;
  { the old way of writing it }
  if Copy(Text, 1, 2) <> '::' then Effect.PseudoText := ':' + Text;
end;

{ From the arguments keyframes and options, which begin at Index. nil if it has thrown }
function MakeEffect(C: TCall; Target: TElement; Index: LongInt): TKeyframeEffect;
var
  Options: PIdlValue;
  Document: TDocument;
  Kind: TComposite;
begin
  Result := TKeyframeEffect.Create;
  Result.Target := Target;
  Result.Timing := TTiming.Create;
  Document := DocumentOf(C, Target);
  if not TakeKeyframes(C, Document, Index, Result.Keyframes) then Exit(nil);
  if not C.Has(Index + 1) then Exit;
  Options := C.Args[Index + 1];
  if Options.Kind <> TIdlKind.kDictionary then
  begin
    if IsNan(Options.Number) or (Options.Number < 0) then
    begin
      C.ThrowType('duration must be non-negative or auto');
      Exit(nil);
    end;
    Result.Timing.Duration := Options.Number / 1000;
    Exit;
  end;
  if not TakeTiming(C, Document, Options^, Result.Timing) then Exit(nil);
  for Kind in TComposite do
    if kCompositeWords[Kind] = Options.FieldText('composite') then Result.Composite := Kind;
  if (Options.Field('pseudoElement') <> nil) and not Options.Field('pseudoElement').IsNull then
    if not TakePseudo(C, Result, Options.FieldText('pseudoElement')) then Exit(nil);
end;

procedure NewEffect(C: TCall);
var
  Other, Made: TKeyframeEffect;
begin
  if (C.Count = 1) and (C.Obj(0) is TKeyframeEffect) then
  begin
    { a copy, but of no animation }
    Other := TKeyframeEffect(C.Obj(0));
    Made := TKeyframeEffect.Create;
    Made.Target := Other.Target;
    Made.PseudoId := Other.PseudoId;
    Made.PseudoText := Other.PseudoText;
    Made.Timing := Other.Timing;
    Made.Composite := Other.Composite;
    Made.Keyframes := Copy(Other.Keyframes);
    C.Return(Made);
    Exit;
  end;
  Made := MakeEffect(C, TElement(C.Obj(0)), 1);
  if Made <> nil then C.Return(Made);
end;

procedure GetTarget(C: TCall); begin C.Return(Effect(C).Target); end;

{ The one that it leaves has to look as before. }
procedure SetTarget(C: TCall);
begin
  Effect(C).Changed;
  if Effect(C).Animation <> nil then Effect(C).Animation.EffectLeaves;
  Effect(C).Target := TElement(C.Obj(0));
  Effect(C).Properties := nil;
  EffectChanged(Effect(C));
end;

procedure GetPseudo(C: TCall);
begin
  if (Effect(C).PseudoText = '') and (Effect(C).PseudoId <> kPseudoIdNone) then
    C.ReturnText(PseudoName(Effect(C).PseudoId))
  else C.ReturnTextOrNull(Effect(C).PseudoText, Effect(C).PseudoText = '');
end;

procedure SetPseudo(C: TCall);
begin
  if C.IsNull(0) then
  begin
    Effect(C).Changed;
    if Effect(C).Animation <> nil then Effect(C).Animation.EffectLeaves;
    Effect(C).PseudoId := kPseudoIdNone;
    Effect(C).PseudoText := '';
  end
  else
  begin
    if Effect(C).Animation <> nil then Effect(C).Animation.EffectLeaves;
    TakePseudo(C, Effect(C), C.Text(0));
  end;
  EffectChanged(Effect(C));
end;

procedure GetComposite(C: TCall); begin C.ReturnText(kCompositeWords[Effect(C).Composite]); end;

procedure SetComposite(C: TCall);
var
  Kind: TComposite;
begin
  for Kind in TComposite do
    if kCompositeWords[Kind] = C.Text(0) then Effect(C).Composite := Kind;
  EffectChanged(Effect(C));
end;

{ the fields that getTiming() and getComputedTiming() have in common }
function TimingObject(const Timing: TTiming; IsComputed: Boolean): TTagged;
begin
  Result := NewObject;
  SetField(Result, 'delay', TimeValue(Timing.StartDelay));
  SetField(Result, 'direction', NewText(kDirectionWords[Timing.Direction]));
  if not IsNoTime(Timing.Duration) then SetField(Result, 'duration', TimeValue(Timing.Duration))
  else if IsComputed then SetField(Result, 'duration', NewNumber(0))
  else SetField(Result, 'duration', NewText('auto'));
  SetField(Result, 'easing', NewText(EasingText(Timing.Easing)));
  SetField(Result, 'endDelay', TimeValue(Timing.EndDelay));
  if IsComputed and (Timing.Fill = TFillMode.kAuto) then SetField(Result, 'fill', NewText('none'))
  else SetField(Result, 'fill', NewText(kFillWords[Timing.Fill]));
  SetField(Result, 'iterationStart', NewNumber(Timing.IterationStart));
  SetField(Result, 'iterations', NewNumber(Timing.IterationCount));
end;

{ An animation of a style sheet may have changed with its element. }
procedure Refresh(Effect: TKeyframeEffect);
begin
  if (Effect <> nil) and (Effect.Animation <> nil) and (Effect.Animation.Kind <> TAnimationKind.kScript) and
    (Effect.Target <> nil) and Effect.Target.IsConnected then Styled(Effect.Target);
end;

procedure GetTiming(C: TCall);
begin
  Refresh(Effect(C));
  C.ReturnValue(TimingObject(Effect(C).Timing, False));
end;

procedure GetComputedTiming(C: TCall);
var
  Obj: TTagged;
  Now: TCalculatedTiming;
  Local: Double;

  function OrNull(Value: Double; IsNull: Boolean): TTagged;
  begin
    if IsNull then Result := NullValue else Result := NewNumber(Value);
  end;

begin
  Refresh(Effect(C));
  Obj := TimingObject(Effect(C).Timing, True);
  Local := kNoTime;
  if Effect(C).Animation <> nil then
  begin
    Local := Effect(C).Animation.CurrentTime;
    Now := Effect(C).Animation.Calculate;
  end
  else Now := CalculateTiming(Effect(C).Timing, kNoTime, 1);
  SetField(Obj, 'activeDuration', TimeValue(Effect(C).Timing.ActiveDuration));
  SetField(Obj, 'currentIteration', OrNull(Now.CurrentIteration, not Now.IsInEffect));
  SetField(Obj, 'endTime', TimeValue(Effect(C).Timing.EndTime));
  SetField(Obj, 'localTime', TimeValue(Local));
  SetField(Obj, 'progress', OrNull(Now.Progress, not Now.IsInEffect));
  C.ReturnValue(Obj);
end;

procedure UpdateTiming(C: TCall);
begin
  if not C.Has(0) then Exit;
  if not TakeTiming(C, DocumentOf(C, Effect(C).Target), C.Args[0]^, Effect(C).Timing) then Exit;
  Effect(C).HasOwnTiming := True;
  EffectChanged(Effect(C));
end;

{ Those of a script come back as it has written them. Those of a style sheet have the values that count for the element,
  and also the two ends if they were left out. }
procedure GetKeyframes(C: TCall);
var
  E: TKeyframeEffect;
  Items: array of TTagged;
  Obj: TTagged;
  Keyframe: TKeyframe;
  Name: TAtomicString;
  ID: TCSSPropertyID;

  procedure Put(const PropertyName, Text: UnicodeString);
  begin
    CreateDataProperty(Obj, ToPropertyKey(NewText(PropertyName)), NewText(Text), TShouldThrow.kDontThrow);
  end;

  procedure Start(Offset: Double; HasOffset: Boolean; Easing: TCSSValue; const Composite: UnicodeString);
  begin
    Obj := NewObject;
    if HasOffset then SetField(Obj, 'offset', NewNumber(Offset)) else SetField(Obj, 'offset', NullValue);
    SetField(Obj, 'computedOffset', NewNumber(Offset));
    SetField(Obj, 'easing', NewText(EasingText(Easing)));
    SetField(Obj, 'composite', NewText(Composite));
    Insert(Obj, Items, Length(Items));
  end;

  { What is at the same place and has the same easing and composite is one keyframe. }
  procedure OfStyle;
  type
    TPlace = record
      Offset: Double;
      Easing: TCSSValue;
      Composite: UnicodeString;
    end;
  var
    Places: array of TPlace;
    Place: TPlace;
    Entry: TElementAnimations;
    I, J, K: SizeInt;
    Text: UnicodeString;

    { 0 if they are the same }
    function Difference(const A, B: TPlace): LongInt;
    begin
      if A.Offset <> B.Offset then Exit(1 - 2 * Ord(A.Offset < B.Offset));
      if TCSSValue.Same(A.Easing, B.Easing) or (EasingText(A.Easing) = EasingText(B.Easing)) then
        Result := Ord(A.Composite <> B.Composite)
      else Result := 1;
    end;

    function PlaceOf(const Frame: TFrameValue): TPlace;
    begin
      Result.Offset := Frame.Offset;
      Result.Easing := Frame.Easing;
      if Frame.IsAuto then Result.Composite := 'auto' else Result.Composite := kCompositeWords[Frame.Composite];
    end;

  begin
    Entry := AnimationsOf(E.Animation.Window, True).Find(E.Target, E.PseudoId);
    Places := nil;
    for I := 0 to High(E.Properties) do
      for J := 0 to High(E.Properties[I].Frames) do
      begin
        Place := PlaceOf(E.Properties[I].Frames[J]);
        { in the order of the offsets, and of those at the same offset the first one first }
        K := 0;
        while (K < Length(Places)) and (Places[K].Offset <= Place.Offset) and (Difference(Places[K], Place) <> 0) do
          Inc(K);
        if (K = Length(Places)) or (Difference(Places[K], Place) <> 0) then Insert(Place, Places, K);
      end;
    for K := 0 to High(Places) do
    begin
      Start(Places[K].Offset, True, Places[K].Easing, Places[K].Composite);
      for I := 0 to High(E.Properties) do
        for J := 0 to High(E.Properties[I].Frames) do
        begin
          if Difference(PlaceOf(E.Properties[I].Frames[J]), Places[K]) <> 0 then Continue;
          if E.Properties[I].Frames[J].Value <> nil then Text := E.Properties[I].Frames[J].Value.CssText
          else if (Entry <> nil) and (Entry.Base <> nil) and (E.Properties[I].ID <> P.kVariable) then
            Text := ComputedStyleText(Entry.Base, E.Properties[I].ID)
          else Continue;
          Put(KeyframeName(E.Properties[I].ID, E.Properties[I].CustomName), Text);
        end;
    end;
  end;

begin
  E := Effect(C);
  Refresh(E);
  Items := nil;
  if (E.Animation <> nil) and (E.Animation.Kind = TAnimationKind.kCSSTransition) and not E.HasOwnKeyframes then
  begin
    Name := Default(TAtomicString);
    ID := E.Animation.TransitionProperty;
    Start(0, True, nil, 'auto');
    Put(KeyframeName(ID, Name), E.Animation.StartValue.CssText);
    Start(1, True, nil, 'auto');
    Put(KeyframeName(ID, Name), E.Animation.EndValue.CssText);
  end
  else if (E.Animation <> nil) and (E.Animation.Kind = TAnimationKind.kCSSAnimation) and not E.HasOwnKeyframes then
    OfStyle
  else
    for Keyframe in E.Keyframes do
    begin
      if Keyframe.HasComposite then
        Start(Keyframe.Offset, Keyframe.HasOffset, Keyframe.Easing, kCompositeWords[Keyframe.Composite])
      else Start(Keyframe.Offset, Keyframe.HasOffset, Keyframe.Easing, 'auto');
      for Name in Keyframe.Names do
      begin
        ID := KeyframeProperty(Name.Text);
        if ID = P.kVariable then Put(Name.Text, PropertyValueText(Keyframe.Properties, Name))
        else Put(Name.Text, PropertyValueText(Keyframe.Properties, ID));
      end;
    end;
  C.ReturnValue(ArrayOfValues(C.Realm, Items));
end;

procedure SetKeyframes(C: TCall);
var
  Keyframes: TKeyframes;
begin
  if not TakeKeyframes(C, DocumentOf(C, Effect(C).Target), 0, Keyframes) then Exit;
  Effect(C).Keyframes := Keyframes;
  Effect(C).HasOwnKeyframes := True;
  EffectChanged(Effect(C));
end;

{ --- animations --- }

function This(C: TCall): TAnimation; inline;
begin
  Result := TAnimation(C.This);
end;

{ after everything that a script may do to one }
procedure Touched(Animation: TAnimation);
begin
  if Animation.Effect <> nil then Animation.Effect.Changed;
end;

procedure NewAnimation(C: TCall);
var
  Made: TAnimation;
  Given: TKeyframeEffect;
begin
  Given := nil;
  if C.Has(0) then Given := TKeyframeEffect(C.Obj(0));
  Made := TAnimation.Create(AnimationsOf(WindowOfRealm(C.Realm), True), TAnimationKind.kScript, nil);
  if C.Has(1) then Made.SetTimeline(TDocumentTimeline(C.Obj(1)));
  if Given <> nil then Made.SetEffect(Given);
  C.Return(Made);
end;

{ element.animate(). It starts with the next frame. }
procedure Animate(C: TCall);
var
  Target: TElement;
  Made: TKeyframeEffect;
  Animation: TAnimation;
  Window: TDOMWindow;
  Timeline: PIdlValue;
begin
  Target := TElement(C.This);
  Made := MakeEffect(C, Target, 0);
  if Made = nil then Exit;
  Window := WindowOf(Target);
  if Window = nil then Window := WindowOfRealm(C.Realm);
  Animation := TAnimation.Create(AnimationsOf(Window, True), TAnimationKind.kScript, Made);
  if C.Has(1) and (C.Args[1].Kind = TIdlKind.kDictionary) then
  begin
    Animation.Id := C.Args[1].FieldText('id');
    Timeline := C.Args[1].Field('timeline');
    if Timeline <> nil then Animation.SetTimeline(TDocumentTimeline(Timeline.Obj));
  end;
  Animation.Play;
  Touched(Animation);
  C.Return(Animation);
end;

procedure GetEffect(C: TCall); begin C.Return(This(C).Effect); end;

procedure SetEffect(C: TCall);
begin
  This(C).SetEffect(TKeyframeEffect(C.Obj(0)));
  Touched(This(C));
end;

procedure GetTimeline(C: TCall); begin C.Return(This(C).Timeline); end;

procedure SetTimeline(C: TCall);
begin
  This(C).SetTimeline(TDocumentTimeline(C.Obj(0)));
  Touched(This(C));
end;

procedure GetStartTime(C: TCall); begin Refresh(This(C).Effect); ReturnTime(C, This(C).StartTime); end;

procedure SetStartTime(C: TCall);
var
  Time: Double;
begin
  if not TakeTime(C, Time) then Exit;
  This(C).StartTime := Time;
  Touched(This(C));
end;

procedure GetCurrentTime(C: TCall); begin Refresh(This(C).Effect); ReturnTime(C, This(C).CurrentTime); end;

procedure SetCurrentTime(C: TCall);
var
  Time: Double;
begin
  if not TakeTime(C, Time) then Exit;
  if IsNoTime(Time) then
  begin
    if not IsNoTime(This(C).CurrentTime) then
      C.ThrowType('currentTime may not be changed from resolved to unresolved');
    Exit;
  end;
  This(C).CurrentTime := Time;
  Touched(This(C));
end;

{ how much of all of it is over, from 0 to 1 }
procedure GetOverallProgress(C: TCall);
var
  Time, Last: Double;
begin
  Time := This(C).CurrentTime;
  Last := This(C).EffectEnd;
  if (This(C).Effect = nil) or IsNoTime(Time) then C.ReturnNull
  else if Last = 0 then C.ReturnNumber(Ord(Time >= 0))
  else if IsInfinite(Last) then C.ReturnNumber(0)
  else C.ReturnNumber(Max(0.0, Min(1.0, Time / Last)));
end;

procedure GetPlaybackRate(C: TCall); begin C.ReturnNumber(This(C).PlaybackRate); end;

procedure SetPlaybackRate(C: TCall);
begin
  This(C).PlaybackRate := C.Number(0);
  Touched(This(C));
end;

procedure UpdatePlaybackRate(C: TCall);
begin
  This(C).UpdatePlaybackRate(C.Number(0));
  Touched(This(C));
end;

procedure GetPlayState(C: TCall); begin Refresh(This(C).Effect); C.ReturnText(kStateWords[This(C).PlayState]); end;
procedure GetReplaceState(C: TCall); begin C.ReturnText(kReplaceWords[This(C).ReplaceState]); end;
procedure GetPending(C: TCall); begin Refresh(This(C).Effect); C.ReturnFlag(This(C).IsPending); end;
procedure GetId(C: TCall); begin C.ReturnText(This(C).Id); end;
procedure SetId(C: TCall); begin This(C).Id := C.Text(0); end;
procedure GetFinished(C: TCall); begin Refresh(This(C).Effect); C.ReturnValue(This(C).FinishedPromise); end;
procedure GetReady(C: TCall); begin Refresh(This(C).Effect); C.ReturnValue(This(C).ReadyPromise); end;

{ Backwards from the end of something that goes on for ever: that cannot be. }
procedure NeedsAnEnd(C: TCall; HasWorked: Boolean);
begin
  if not HasWorked then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Cannot play reversed Animation with infinite target effect end.');
  Touched(This(C));
end;

procedure Play(C: TCall); begin Refresh(This(C).Effect); NeedsAnEnd(C, This(C).Play); end;
procedure Pause(C: TCall); begin Refresh(This(C).Effect); NeedsAnEnd(C, This(C).Pause); end;

procedure Reverse(C: TCall);
begin
  if This(C).Timeline = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Cannot reverse an animation with no active timeline')
  else NeedsAnEnd(C, This(C).Turn);
end;

procedure Finish(C: TCall);
begin
  Refresh(This(C).Effect);
  if This(C).EffectiveRate = 0 then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Cannot finish Animation with a playbackRate of 0.')
  else if not This(C).Finish then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Cannot finish Animation with an infinite target effect end.')
  else Touched(This(C));
end;

procedure Cancel(C: TCall);
begin
  Refresh(This(C).Effect);
  This(C).Cancel;
  Touched(This(C));
end;

{ It stays, also if others hide it. }
procedure Persist(C: TCall);
begin
  if This(C).ReplaceState = TReplaceState.kPersisted then Exit;
  This(C).ReplaceState := TReplaceState.kPersisted;
  This(C).Moved;
  Touched(This(C));
end;

{ Writes what the element looks like now into its style attribute, so that the animation can go. }
procedure CommitStyles(C: TCall);
var
  Target: TElement;
  Page: TPageLayout;
  Style: TInlineStyle;
  Applied: TAppliedValue;
  Values: TCSSPropertyValues;
  I: SizeInt;
  HasChanged: Boolean;
  Old: TCSSValue;
begin
  if (This(C).Effect = nil) or (This(C).Effect.Target = nil) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Animation has no target element.');
    Exit;
  end;
  Target := This(C).Effect.Target;
  if (This(C).Effect.PseudoId <> kPseudoIdNone) or not (Target.IsHTMLElement or Target.IsSVGElement) then
  begin
    C.Throw(TDOMExceptionCode.kNoModificationAllowedError, 'The target has no style attribute.');
    Exit;
  end;
  Page := nil;
  if Target.IsConnected then Page := Styled(Target);
  if (Page = nil) or (StyleOf(Target) = nil) or StyleOf(Target).IsEnsuredInDisplayNone or
    (StyleOf(Target).Display = TDisplay.kNone) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Target element is not rendered.');
    Exit;
  end;
  Values.Clear;
  for Applied in This(C).ValuesUpToThis(Page.Engine) do
  begin
    if (Applied.ID <> P.kVariable) and not This(C).Effect.Has(Applied.ID) then Continue;
    if Applied.ID = P.kVariable then
      Values.AddCustom(Applied.CustomName, TCSSUnparsedDeclarationValue.Create(TCSSVariableData.Create(
        Applied.Value.CssText, True)), False)
    else Values.Add(Applied.ID, Applied.Value);
  end;
  Style := InlineStyleOf(Target);
  HasChanged := False;
  for I := 0 to Values.Count - 1 do
  begin
    { nobody hears of it if it was there like that already }
    if Values[I].ID <> P.kVariable then
    begin
      Old := Style.Properties.GetPropertyCSSValue(Values[I].ID);
      if (Old <> nil) and (Old.CssText = Values[I].Value.CssText) then Continue;
    end;
    if Style.Properties.SetLonghand(Values[I]) then HasChanged := True;
  end;
  if HasChanged then Style.Changed;
end;

procedure GetAnimationName(C: TCall); begin C.ReturnText(This(C).Name.Text); end;

procedure GetTransitionProperty(C: TCall);
begin
  C.ReturnText(GetCSSPropertyName(This(C).TransitionProperty));
end;

{ --- timelines --- }

procedure GetTimelineTime(C: TCall); begin ReturnTime(C, TDocumentTimeline(C.This).CurrentTime); end;
{ only one that goes by scrolling has a length }
procedure GetTimelineDuration(C: TCall); begin C.ReturnNull; end;

procedure NewTimeline(C: TCall);
var
  Origin: Double;
begin
  Origin := 0;
  if C.Has(0) then Origin := C.Args[0].FieldNumber('originTime') / 1000;
  C.Return(TDocumentTimeline.Create(AnimationsOf(WindowOfRealm(C.Realm), True), Origin));
end;

procedure GetDocumentTimeline(C: TCall);
var
  Window: TDOMWindow;
begin
  Window := WindowOf(TNode(C.This));
  { one that is not shown has a timeline without a time }
  if Window = nil then C.Return(TDocumentTimeline.Create(nil))
  else C.Return(AnimationsOf(Window, True).Timeline);
end;

{ --- getAnimations() --- }

{ Which of two comes first: transitions, then those of style sheets in the order of their elements, and then those of
  scripts in the order in which they were made. }
function IsBefore(A, B: TAnimation; const PlaceOfA, PlaceOfB: SizeInt): Boolean;

  function Rank(Animation: TAnimation): LongInt;
  begin
    case Animation.Kind of
      TAnimationKind.kCSSTransition: Result := 0;
      TAnimationKind.kCSSAnimation: Result := 1;
      else Result := 2;
    end;
  end;

  function PseudoRank(ID: TPseudoId): LongInt;
  begin
    case ID of
      kPseudoIdNone: Result := 0;
      kPseudoIdMarker: Result := 1;
      kPseudoIdBefore: Result := 2;
      kPseudoIdAfter: Result := 4;
      else Result := 3;
    end;
  end;

begin
  if Rank(A) <> Rank(B) then Exit(Rank(A) < Rank(B));
  if A.Kind = TAnimationKind.kScript then Exit(A.Sequence < B.Sequence);
  { 4: the other one follows }
  if A.Effect.Target <> B.Effect.Target then
    Exit(A.Effect.Target.ComparePosition(B.Effect.Target) and 4 <> 0);
  if A.Effect.PseudoId <> B.Effect.PseudoId then
    Exit(PseudoRank(A.Effect.PseudoId) < PseudoRank(B.Effect.PseudoId));
  if A.Kind = TAnimationKind.kCSSTransition then
    Exit(GetCSSPropertyName(A.TransitionProperty) < GetCSSPropertyName(B.TransitionProperty));
  Result := PlaceOfA < PlaceOfB;
end;

{ Of a document or shadow tree, or of an element. }
procedure GetAnimations(C: TCall);
var
  Root: TNode;
  IsOfElement, WithSubtree: Boolean;
  Page: TPageAnimations;
  Entry: TElementAnimations;
  Animation: TAnimation;
  Found: array of TScriptWrappable;
  Places: array of SizeInt;
  Window: TDOMWindow;
  I, At: SizeInt;
  All: TAnimations;
begin
  Found := nil;
  Places := nil;
  Root := TNode(C.This);
  IsOfElement := Root.IsElementNode;
  WithSubtree := not IsOfElement or C.Has(0) and C.Args[0].FieldFlag('subtree');
  Window := WindowOf(Root);
  if Window <> nil then
  begin
    { those that a change of the style has started count already }
    if Root.IsConnected then Styled(Root);
    Page := AnimationsOf(Window, True);
    for Entry in Page.List do
    begin
      if Entry.Element = nil then Continue;
      if not WithSubtree and ((Entry.Element <> Root) or (Entry.PseudoId <> kPseudoIdNone)) then Continue;
      if WithSubtree and IsOfElement and (Entry.Element <> Root) and not Entry.Element.IsDescendantOf(Root) then
        Continue;
      if not IsOfElement and (Entry.Element.TreeRoot <> Root) then Continue;
      All := System.Concat(Entry.Transitions, Entry.List);
      for I := 0 to High(All) do
      begin
        Animation := All[I];
        if not Animation.IsRelevant then Continue;
        At := Length(Found);
        while (At > 0) and IsBefore(Animation, TAnimation(Found[At - 1]), I, Places[At - 1]) do Dec(At);
        Insert(TScriptWrappable(Animation), Found, At);
        Insert(I, Places, At);
      end;
    end;
  end;
  C.ReturnObjects(Found);
end;

procedure RegisterElementAnimations;
begin
  Method(Animatable_animate, Animate);
  Method(Animatable_getAnimations, GetAnimations);
  Method(DocumentOrShadowRoot_getAnimations, GetAnimations);
  Getter(Document_timeline, GetDocumentTimeline);
  Method(DocumentTimeline_constructor, NewTimeline);
  Getter(AnimationTimeline_currentTime, GetTimelineTime);
  Getter(AnimationTimeline_duration, GetTimelineDuration);
  Method(KeyframeEffect_constructor, NewEffect);
  Attribute(KeyframeEffect_target, GetTarget, SetTarget);
  Attribute(KeyframeEffect_pseudoElement, GetPseudo, SetPseudo);
  Attribute(KeyframeEffect_composite, GetComposite, SetComposite);
  Method(KeyframeEffect_getKeyframes, GetKeyframes);
  Method(KeyframeEffect_setKeyframes, SetKeyframes);
  Method(AnimationEffect_getTiming, GetTiming);
  Method(AnimationEffect_getComputedTiming, GetComputedTiming);
  Method(AnimationEffect_updateTiming, UpdateTiming);
  Method(Animation_constructor, NewAnimation);
  Attribute(Animation_effect, GetEffect, SetEffect);
  Attribute(Animation_timeline, GetTimeline, SetTimeline);
  Attribute(Animation_startTime, GetStartTime, SetStartTime);
  Attribute(Animation_currentTime, GetCurrentTime, SetCurrentTime);
  Getter(Animation_overallProgress, GetOverallProgress);
  Attribute(Animation_playbackRate, GetPlaybackRate, SetPlaybackRate);
  Getter(Animation_playState, GetPlayState);
  Getter(Animation_replaceState, GetReplaceState);
  Getter(Animation_pending, GetPending);
  Attribute(Animation_id, GetId, SetId);
  Getter(Animation_finished, GetFinished);
  Getter(Animation_ready, GetReady);
  Method(Animation_cancel, Cancel);
  Method(Animation_commitStyles, CommitStyles);
  Method(Animation_finish, Finish);
  Method(Animation_pause, Pause);
  Method(Animation_persist, Persist);
  Method(Animation_play, Play);
  Method(Animation_reverse, Reverse);
  Method(Animation_updatePlaybackRate, UpdatePlaybackRate);
  Getter(CSSAnimation_animationName, GetAnimationName);
  Getter(CSSTransition_transitionProperty, GetTransitionProperty);
end;

end.
