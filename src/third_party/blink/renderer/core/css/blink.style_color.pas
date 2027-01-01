{ blink.style_color - what the colours of a style sheet come to for one element.
  After Chromium 150's third_party/blink/renderer/core/css/style_color.*,
  core/dom/text_link_colors.*, the colours of core/layout/layout_theme.cc and of
  core/css/resolver/style_builder_converter.cc. Copyright 2013, 2014 The
  Chromium Authors, (C) 2005, 2006, 2007, 2008 Apple Inc. Pascal version
  copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - A colour that is not known yet, because currentcolor is somewhere in it,
    stays a TCSSValue: currentcolor itself, or a function in which all else is
    worked out. Blink has the class StyleColor for that.
  - The colours of the system are those that Chromium has on Linux. }
unit blink.style_color;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.optional, blink.color, blink.css_value_keywords, blink.css_length_resolver, blink.css_value;

type
  { of a page: <body text=... link=...> changes them }
  TTextLinkColors = record
    Text, Link, VisitedLink, ActiveLink: TOptional<TColor>;
  end;
  PTextLinkColors = ^TTextLinkColors;

  TColorContext = record
    Resolver: TCSSLengthResolver;
    { nil for those that a page begins with }
    LinkColors: PTextLinkColors;
    { is it for a dark page? }
    IsDark: Boolean;
  end;

{ a word such as red or canvas. Not currentcolor }
function ColorFromKeyword(Word: TCSSValueID; IsDark: Boolean): TColor;
function IsColorKeyword(Word: TCSSValueID): Boolean;
{ a TCSSColor if it is known, or else one that ResolveColor takes }
function ComputeColor(Value: TCSSValue; const Context: TColorContext): TCSSValue;
{ of what ComputeColor gives }
function ResolveColor(Value: TCSSValue; const CurrentColor: TColor): TColor;
function IsCurrentColor(Value: TCSSValue): Boolean;
{ or is it made from that }
function DependsOnCurrentColor(Value: TCSSValue): Boolean;

implementation

uses
  Math, blink.math_functions, blink.string_view, blink.length, blink.css_unit_type, blink.css_primitive_value,
  blink.css_color_value;

type Kw = TCSSValueID;

{ The words for colours stand in three places of the list of words. }
function IsColorKeyword(Word: TCSSValueID): Boolean;
begin
  Result := ((Word >= Kw.kAqua) and (Word <= Kw.kInternalCurrentSearchTextColor)) or
    ((Word >= Kw.kAliceblue) and (Word <= Kw.kYellowgreen)) or (Word = Kw.kMenu);
end;

function IsCurrentColor(Value: TCSSValue): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = Kw.kCurrentcolor);
end;

{ Such a colour is kept as an expression, because currentcolor is the one of the element that uses it. For inherited
  values that may be another one than the element where it was set. }
function DependsOnCurrentColor(Value: TCSSValue): Boolean;
begin
  if Value is TCSSColorMixValue then
    Result := DependsOnCurrentColor(TCSSColorMixValue(Value).Color1) or
      DependsOnCurrentColor(TCSSColorMixValue(Value).Color2)
  else if Value is TCSSRelativeColorValue then
    Result := DependsOnCurrentColor(TCSSRelativeColorValue(Value).OriginColor)
  else if Value is TCSSContrastColorValue then
    Result := DependsOnCurrentColor(TCSSContrastColorValue(Value).Color)
  else
    Result := IsCurrentColor(Value);
end;

{ The colours of the system. They are the same everywhere here, so that a page does not learn how the user has set
  theirs. }
function SystemColor(Word: TCSSValueID; IsDark: Boolean): TRGBA32;

  function Either(Light, Dark: TRGBA32): TRGBA32;
  begin
    if IsDark then Result := Dark else Result := Light;
  end;

begin
  case Word of
    Kw.kAccentcolor: Result := $FF0075FF;
    Kw.kAccentcolortext, Kw.kHighlighttext: Result := $FFFFFFFF;
    Kw.kActivetext: Result := $FFFF0000;
    Kw.kButtonface, Kw.kButtonhighlight, Kw.kButtonshadow, Kw.kThreedface: Result := Either($FFEFEFEF, $FF6B6B6B);
    Kw.kCanvas, Kw.kActivecaption, Kw.kAppworkspace, Kw.kBackground, Kw.kInactivecaption, Kw.kInfobackground,
    Kw.kMenu, Kw.kScrollbar, Kw.kWindow: Result := Either($FFFFFFFF, $FF121212);
    Kw.kField: Result := Either($FFFFFFFF, $FF3B3B3B);
    Kw.kGraytext, Kw.kInactivecaptiontext: Result := $FF808080;
    Kw.kHighlight: Result := $CC0041C6;
    Kw.kLinktext: Result := Either($FF0000EE, $FF9E9EFF);
    Kw.kMark, Kw.kInternalSearchColor: Result := $FFFFFF00;
    Kw.kMarktext, Kw.kInternalSearchTextColor, Kw.kInternalCurrentSearchTextColor: Result := $FF000000;
    Kw.kInternalCurrentSearchColor: Result := $FFFF9632;
    Kw.kVisitedtext: Result := Either($FF551A8B, $FFD0ADF0);
    Kw.kSelecteditem, Kw.kInternalActiveListBoxSelection: Result := Either($FF1967D2, $FF99C8FF);
    Kw.kSelecteditemtext, Kw.kInternalActiveListBoxSelectionText: Result := Either($FFFFFFFF, $FF3B3B3B);
    Kw.kInternalInactiveListBoxSelection: Result := $FFC8C8C8;
    Kw.kInternalInactiveListBoxSelectionText: Result := $FF323232;
    Kw.kInternalSpellingErrorColor: Result := $FFFF0000;
    Kw.kInternalGrammarErrorColor: Result := $FFC0C0C0;
  { the text of the page, and every kind of edge }
  else Result := Either($FF000000, $FFFFFFFF);
  end;
end;

{ A colour with a name, or one of the system. }
function ColorFromKeyword(Word: TCSSValueID; IsDark: Boolean): TColor;
begin
  if not Result.SetNamedColor(TStringView.Create(GetCSSValueName(Word))) then
    Result := TColor.FromRGBA32(SystemColor(Word, IsDark));
end;

{ Those that a page can set with attributes of its body, such as link and text. }
function ColorOfPage(Word: TCSSValueID; const Context: TColorContext): TColor;

  function Choose(const Own: TOptional<TColor>; Light, Dark: TRGBA32): TColor;
  begin
    if Own.HasValue then Result := Own.Value
    else if Context.IsDark then Result := TColor.FromRGBA32(Dark)
    else Result := TColor.FromRGBA32(Light);
  end;

var Colors: TTextLinkColors;
begin
  if Context.LinkColors <> nil then Colors := Context.LinkColors^;
  case Word of
    Kw.kInternalQuirkInherit: Result := Choose(Colors.Text, $FF000000, $FFFFFFFF);
    Kw.kWebkitLink: Result := Choose(Colors.Link, $FF0000EE, $FF9E9EFF);
    Kw.kWebkitActivelink: Result := Choose(Colors.ActiveLink, $FFFF0000, $FFFF9E9E);
  { the ring around what has the focus }
  else Result := TColor.FromRGBA32($FF101010);
  end;
end;

{ --- with currentcolor in it --- }

{ of a function that takes a colour apart. nil stays }
function ComputeChannel(Value: TCSSValue; Resolver: TCSSLengthResolver): TCSSValue;
var
  Zoom: Single;
  Calculation: TCalculationValue;
begin
  if Value is TCSSNumericLiteralValue then
  begin
    if not TCSSPrimitiveValue(Value).IsAngle then Exit(Value);
    Exit(TCSSNumericLiteralValue.Create(TCSSPrimitiveValue(Value).ComputeDegrees(Resolver), TUnitType.kNumber));
  end;
  if not (Value is TCSSMathFunctionValue) then Exit(Value);
  Zoom := Resolver.Zoom;
  Resolver.Zoom := 1;
  Calculation := TCSSMathFunctionValue(Value).ToCalcValue(Resolver);
  Resolver.Zoom := Zoom;
  if not Calculation.IsExpression then
    if Calculation.GetPixelsAndPercent.HasExplicitPercent then
      Exit(TCSSNumericLiteralValue.Create(Calculation.GetPixelsAndPercent.Percent, TUnitType.kPercentage))
    else Exit(TCSSNumericLiteralValue.Create(Calculation.GetPixelsAndPercent.Pixels, TUnitType.kNumber));
  Result := TCSSMathFunctionValue.Create(TCSSMathExpressionNode.Create(Calculation), TCSSValueRange.kAll);
end;

{ What currentcolor is taken for where there is none in the value. }
function Black: TColor;
begin
  Result := TColor.FromRGBA32($FF000000);
end;

{ a function of colours with all parts computed; if they are known, so is it }
function Finish(Value: TCSSValue; IsKnown: Boolean): TCSSValue;
begin
  Result := Value;
  if IsKnown then Result := TCSSColor.Create(ResolveColor(Value, Black));
end;

{ Works out everything but currentcolor. light-dark() is decided here, too. }
function ComputeParts(Value: TCSSValue; const Context: TColorContext): TCSSValue;
var
  First, Second: TCSSValue;
  Word: TCSSValueID;
  Color: TColor;
  Mix: TCSSColorMixValue;
  Relative: TCSSRelativeColorValue;
  Amount, Alpha: Double;

  function Channel(Part: TCSSValue): TCSSValue;
  begin
    Result := ComputeChannel(Part, Context.Resolver);
  end;

begin
  if Value is TCSSColor then
  begin
    Color := TCSSColor(Value).Value;
    Color.ResolveNonFiniteValues;
    if Color = TCSSColor(Value).Value then Exit(Value);
    Exit(TCSSColor.Create(Color));
  end;
  if Value is TCSSIdentifierValue then
  begin
    Word := TCSSIdentifierValue(Value).ValueID;
    case Word of
      Kw.kCurrentcolor: Exit(Value);
      Kw.kInternalQuirkInherit, Kw.kWebkitLink, Kw.kWebkitActivelink, Kw.kWebkitFocusRingColor:
        Exit(TCSSColor.Create(ColorOfPage(Word, Context)));
    end;
    Exit(TCSSColor.Create(ColorFromKeyword(Word, Context.IsDark)));
  end;
  if Value is TCSSColorMixValue then
  begin
    Mix := TCSSColorMixValue(Value);
    First := ComputeParts(Mix.Color1, Context);
    Second := ComputeParts(Mix.Color2, Context);
    { Percentages that do not add up to 100 are made to; what is missing makes the colour transparent. }
    TCSSColorMixValue.NormalizePercentages(Mix.Percentage1, Mix.Percentage2, Amount, Alpha, Context.Resolver);
    Exit(Finish(TCSSColorMixValue.Create(First, Second,
      TCSSNumericLiteralValue.Create(100 * (1 - Amount) * Alpha, TUnitType.kPercentage),
      TCSSNumericLiteralValue.Create(100 * Amount * Alpha, TUnitType.kPercentage), Mix.ColorInterpolationSpace,
      Mix.HueInterpolationMethod), (First is TCSSColor) and (Second is TCSSColor)));
  end;
  if Value is TCSSRelativeColorValue then
  begin
    Relative := TCSSRelativeColorValue(Value);
    First := ComputeParts(Relative.OriginColor, Context);
    Exit(Finish(TCSSRelativeColorValue.Create(First, Relative.ColorInterpolationSpace, Channel(Relative.Channel0),
      Channel(Relative.Channel1), Channel(Relative.Channel2), Channel(Relative.Alpha)), First is TCSSColor));
  end;
  if Value is TCSSContrastColorValue then
  begin
    First := ComputeParts(TCSSContrastColorValue(Value).Color, Context);
    Exit(Finish(TCSSContrastColorValue.Create(First), First is TCSSColor));
  end;
  if Value is TCSSUnresolvedColorValue then
    Exit(TCSSColor.Create(TCSSUnresolvedColorValue(Value).Resolve(Context.Resolver)));
  Assert(Value is TCSSLightDarkValuePair);
  if Context.IsDark then Result := TCSSValuePair(Value).Second else Result := TCSSValuePair(Value).First;
  Result := ComputeParts(Result, Context);
end;

{ rgb() may only have whole numbers, which is not enough for what was worked out }
function WithoutLegacySpace(const Color: TColor): TColor;
begin
  Result := Color;
  if Result.ColorSpace in [TColorSpace.kSRGBLegacy, TColorSpace.kHSL, TColorSpace.kHWB] then
    Result.ConvertToColorSpace(TColorSpace.kSRGB, Result.ColorSpace <> TColorSpace.kSRGBLegacy);
end;

{ The computed value: a colour if it is known, and otherwise an expression with currentcolor in it. }
function ComputeColor(Value: TCSSValue; const Context: TColorContext): TCSSValue;
begin
  while Value is TCSSLightDarkValuePair do
    if Context.IsDark then Value := TCSSValuePair(Value).Second else Value := TCSSValuePair(Value).First;
  Result := ComputeParts(Value, Context);
  if (Result is TCSSColor) and ((Value is TCSSColorMixValue) or (Value is TCSSRelativeColorValue)) then
    Result := TCSSColor.Create(WithoutLegacySpace(TCSSColor(Result).Value));
end;

{ --- Resolve --- }

{ WCAG's: https://www.w3.org/TR/WCAG20/#relativeluminancedef }
function RelativeLuminance(const Color: TColor): Single;

  { A part of the colour as an amount of light. }
  function Linear(Shift: LongInt): Single;
  begin
    Result := ((Color.Rgb shr Shift) and $FF) / 255;
    if Result <= 0.04045 then Result := Result / 12.92 else Result := Power((Result + 0.055) / 1.055, 2.4);
  end;

begin
  Result := 0.2126 * Linear(16) + 0.7152 * Linear(8) + 0.0722 * Linear(0);
end;

{ rgb(from red r g calc(b + 1)): the parts of the first colour have names, with which the new one is worked out. }
function ResolveRelative(Value: TCSSRelativeColorValue; Origin: TColor): TColor;
var
  Space: TColorSpace;
  Names: TColorFunctionMetadata;
  Input: TEvaluationInput;
  Channels: TColorChannels;
  Alpha: TOptional<Double>;
  Word: TColorChannelKeyword;
  I: LongInt;

  { One part of the new colour. WholeIs is what 100% stands for, which is not a number where percentages are not
    allowed. }
  function Evaluate(Channel: TCSSValue; WholeIs: Double): TOptional<Double>;
  var
    ID: TCSSValueID;
    Which: TColorChannelKeyword;
    Largest: Single;
  begin
    { nil only for an alpha that is that of the origin }
    if Channel = nil then ID := Kw.kAlpha
    else if Channel is TCSSIdentifierValue then ID := TCSSIdentifierValue(Channel).ValueID
    else
    begin
      if IsNan(WholeIs) then Largest := kMaxFloat else Largest := WholeIs;
      if Channel is TCSSMathFunctionValue then
        Result := TCSSMathFunctionValue(Channel).ToCalcValue(nil).Evaluate(Largest, Input)
      else if TCSSPrimitiveValue(Channel).IsPercentage then
        Result := Single(Single(TCSSNumericLiteralValue(Channel).DoubleValue) / 100 * Largest)
      else Result := Single(TCSSNumericLiteralValue(Channel).DoubleValue);
      Exit;
    end;
    if ID = Kw.kNone then Exit(TOptional<Double>.None);
    Result := 0.0;
    for Which := Low(Which) to High(Which) do
      if ColorChannelKeywordToCSSValueID(Which) = ID then Result := Input.ColorChannels[Which];
  end;

begin
  Space := Value.ColorInterpolationSpace;
  Origin.ConvertToColorSpace(Space);
  Names := MetadataForColorSpace(Space);
  Input := NoEvaluationInput;
  Input.HasColorChannels := True;
  for Word := Low(Word) to High(Word) do
  begin
    { The names of the parts depend on the space: r, g and b, or l, c and h. }
    for I := 0 to 2 do
      if ColorChannelKeywordToCSSValueID(Word) = Names.ChannelName[I] then
      begin
        case I of
          0: Input.ColorChannels[Word] := Origin.Param0;
          1: Input.ColorChannels[Word] := Origin.Param1;
          2: Input.ColorChannels[Word] := Origin.Param2;
        end;
        { Within TColor these go up to 1, and in CSS up to 100. }
        if (I > 0) and (Space in [TColorSpace.kHSL, TColorSpace.kHWB]) then
          Input.ColorChannels[Word] := Input.ColorChannels[Word] * 100;
      end;
    if Word = TColorChannelKeyword.kAlpha then Input.ColorChannels[Word] := Origin.Alpha;
  end;
  Channels[0] := Evaluate(Value.Channel0, Names.ChannelPercentage[0]);
  Channels[1] := Evaluate(Value.Channel1, Names.ChannelPercentage[1]);
  Channels[2] := Evaluate(Value.Channel2, Names.ChannelPercentage[2]);
  Alpha := Evaluate(Value.Alpha, 1);
  MakePerColorSpaceAdjustments(True, False, Space, Channels, Alpha);
  Result := ColorFromChannels(Space, Channels, Alpha);
end;

{ A colour for what ComputeColor left over, now that currentcolor is known. }
function ResolveParts(Value: TCSSValue; const CurrentColor: TColor): TColor;
var Luminance: Single;
begin
  if Value is TCSSColor then Exit(TCSSColor(Value).Value);
  if Value is TCSSColorMixValue then
    Exit(TCSSColorMixValue(Value).Mix(ResolveParts(TCSSColorMixValue(Value).Color1, CurrentColor),
      ResolveParts(TCSSColorMixValue(Value).Color2, CurrentColor), nil));
  if Value is TCSSRelativeColorValue then
    Exit(ResolveRelative(TCSSRelativeColorValue(Value),
      ResolveParts(TCSSRelativeColorValue(Value).OriginColor, CurrentColor)));
  if Value is TCSSContrastColorValue then
  begin
    { Black or white, whichever can be read better on it. }
    Luminance := RelativeLuminance(ResolveParts(TCSSContrastColorValue(Value).Color, CurrentColor)) + 0.05;
    if Luminance / 0.05 > 1.05 / Luminance then Exit(Black);
    Exit(TColor.FromRGBA32($FFFFFFFF));
  end;
  Assert(IsCurrentColor(Value));
  Result := CurrentColor;
end;

function ResolveColor(Value: TCSSValue; const CurrentColor: TColor): TColor;
begin
  Result := ResolveParts(Value, CurrentColor);
  if (Value is TCSSColorMixValue) or (Value is TCSSRelativeColorValue) then Result := WithoutLegacySpace(Result);
end;

end.
