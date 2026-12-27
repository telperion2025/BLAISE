{ blink.canvas_state - all that save keeps of a canvas and restore brings back. After
  modules/canvas/canvas2d/canvas_rendering_context_2d_state.* of Blink, Chromium 150.0.7871.323. Copyright 2015 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here: the clip is kept by the canvas of Skia alone. }
unit blink.canvas_state;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.blend_mode, skia.image_filter_types, blink.affine_transform, blink.canvas_style, blink.color, blink.font,
  blink.font_description, blink.heap, blink.text_metrics, cc.paint_image, cc.paint_op_buffer;

type
  TPaintKind = (kFillPaint, kStrokePaint, kImagePaint);
  TShadowMode = (kShadowAndForeground, kShadowOnly, kForegroundOnly);

  TCanvasDirection = (kLtrText, kRtlText, kInheritedText);

  { a length as a script gives it }
  TSpacing = record
    IsSet: Boolean;
    Text: UnicodeString;
    Number: Double;
    { or how many times the size of the font }
    PixelsPerUnit: Double;
    IsOfFont: Boolean;
  end;

  TCanvasState = class(TGarbageCollected)
  private
    procedure SetMatrix(const M: TAffineTransform);
  public
    Styles: array[kFillPaint..kStrokePaint] of TCanvasStyle;
    ShadowX, ShadowY, ShadowBlur: Double;
    ShadowColor: TColor;
    Alpha: Double;
    Composite: TSkBlendMode;
    LineWidth, MiterLimit, DashOffset: Double;
    { of TSkStrokeCap and TSkStrokeJoin }
    Cap, Join: LongInt;
    Dash: array of Double;
    IsSmoothing: Boolean;
    Smoothing: TFilterQuality;
    { as the script gave it; and nil until it is needed for the first time }
    FontText: UnicodeString;
    Font: TFont;
    LetterSpacing, WordSpacing: TSpacing;
    Kerning, Stretch, Caps, Rendering: LongInt;
    Lang: UnicodeString;
    Align: TCanvasTextAlign;
    Baseline: TCanvasTextBaseline;
    Direction: TCanvasDirection;
    FilterText: UnicodeString;
    { what comes of FilterText, if that is known }
    Filter: ISkImageFilter;
    IsFilterKnown: Boolean;
    IsInvertible: Boolean;
    FMatrix: TAffineTransform;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function Copy: TCanvasState;
    function HasFilter: Boolean;
    function DrawsShadows: Boolean;
    { IsNonOpaque: something may shine through what is drawn, other than by its colour }
    function Flags(Kind: TPaintKind; Mode: TShadowMode; IsNonOpaque: Boolean): TPaintFlags;
    { Description is as the script gave it; the rest comes from this }
    procedure SetFont(const Description: TFontDescription; Selector: TFontSelector);
    { something of it is another now }
    procedure UpdateFont;
    property Matrix: TAffineTransform read FMatrix write SetMatrix;
  end;

const
  { in percent, by the words for fontStretch }
  kStretches: array[0..8] of Single = (50, 62.5, 75, 87.5, 100, 112.5, 125, 150, 200);

{ a number and a unit of lengths. False if Text is something else }
function ParseSpacing(const Text: UnicodeString; out Spacing: TSpacing): Boolean;

implementation

uses
  Math, skia.color, skia.dash, skia.image_filters, skia.paint, skia.rect, skia.scan_hair, skia.stroke,
  blink.font_selection_types, blink.length, blink.reflection, blink.string_functions;

constructor TCanvasState.Create;
begin
  inherited Create;
  Styles[kFillPaint].Color := TColor.FromRGB(0, 0, 0);
  Styles[kStrokePaint].Color := TColor.FromRGB(0, 0, 0);
  ShadowColor := TColor.FromRGBA(0, 0, 0, 0);
  Alpha := 1;
  Composite := kSkBlendSrcOver;
  LineWidth := 1;
  MiterLimit := 10;
  Join := Ord(kSkMiterJoin);
  Cap := Ord(kSkButtCap);
  IsSmoothing := True;
  Smoothing := kFilterLow;
  FontText := '10px sans-serif';
  LetterSpacing.Text := '0px';
  WordSpacing.Text := '0px';
  Stretch := 4;
  Lang := 'inherit';
  Baseline := kAlphabeticLine;
  Direction := kInheritedText;
  FilterText := 'none';
  IsFilterKnown := True;
  IsInvertible := True;
end;

procedure TCanvasState.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Styles[kFillPaint].Trace(Visitor);
  Styles[kStrokePaint].Trace(Visitor);
  Visitor.Trace(Font);
end;

function TCanvasState.Copy: TCanvasState;
begin
  Result := TCanvasState.Create;
  Result.Styles := Styles;
  Result.ShadowX := ShadowX;
  Result.ShadowY := ShadowY;
  Result.ShadowBlur := ShadowBlur;
  Result.ShadowColor := ShadowColor;
  Result.Alpha := Alpha;
  Result.Composite := Composite;
  Result.LineWidth := LineWidth;
  Result.MiterLimit := MiterLimit;
  Result.DashOffset := DashOffset;
  Result.Cap := Cap;
  Result.Join := Join;
  Result.Dash := System.Copy(Dash);
  Result.IsSmoothing := IsSmoothing;
  Result.Smoothing := Smoothing;
  Result.FontText := FontText;
  Result.Font := Font;
  Result.LetterSpacing := LetterSpacing;
  Result.WordSpacing := WordSpacing;
  Result.Kerning := Kerning;
  Result.Stretch := Stretch;
  Result.Caps := Caps;
  Result.Rendering := Rendering;
  Result.Lang := Lang;
  Result.Align := Align;
  Result.Baseline := Baseline;
  Result.Direction := Direction;
  Result.FilterText := FilterText;
  Result.Filter := Filter;
  Result.IsFilterKnown := IsFilterKnown;
  Result.IsInvertible := IsInvertible;
  Result.FMatrix := FMatrix;
end;

procedure TCanvasState.SetMatrix(const M: TAffineTransform);
begin
  FMatrix := M;
  IsInvertible := M.IsInvertible;
end;

function TCanvasState.HasFilter: Boolean;
begin
  Result := FilterText <> 'none';
end;

function TCanvasState.DrawsShadows: Boolean;
begin
  Result := not ShadowColor.IsFullyTransparent and ((ShadowBlur <> 0) or (ShadowX <> 0) or (ShadowY <> 0));
end;

function TCanvasState.Flags(Kind: TPaintKind; Mode: TShadowMode; IsNonOpaque: Boolean): TPaintFlags;
var
  Intervals: array of Single;
  HasDash: Boolean;
  Shadow: TLooperLayer;
  I: LongInt;
begin
  Result := TPaintFlags.Make(TColor.FromRGB(0, 0, 0).ToSkColor4f, True);
  Result.Paint.BlendMode := Composite;
  if IsSmoothing then
    Result.Quality := Smoothing
  else
    Result.Quality := kFilterNone;
  if Kind = kImagePaint then
    Result.Paint.Color.A := Round(Alpha * 255) / Single(255)
  else
    Styles[Kind].Apply(Result, Alpha);
  if Kind = kStrokePaint then
  begin
    Result.Paint.Style := kSkStroke;
    Result.Paint.StrokeWidth := LineWidth;
    Result.Paint.StrokeMiter := MiterLimit;
    Result.Paint.StrokeCap := TSkStrokeCap(Cap);
    Result.Paint.StrokeJoin := TSkStrokeJoin(Join);
    HasDash := False;
    Intervals := nil;
    SetLength(Intervals, Length(Dash));
    for I := 0 to High(Dash) do
    begin
      Intervals[I] := Dash[I];
      if Dash[I] <> 0 then
        HasDash := True;
    end;
    if HasDash then
      Result.Paint.Dash.Init(Intervals, DashOffset);
  end;
  if (Mode = kForegroundOnly) or not DrawsShadows then
    Exit;
  Shadow := Default(TLooperLayer);
  Shadow.BlurSigma := ShadowBlur / 2;
  if IsNonOpaque or (Mode = kShadowOnly) and HasFilter then
  begin
    Result.ImageFilter := SkMakeDropShadowFilter(ShadowX, ShadowY, Shadow.BlurSigma, Shadow.BlurSigma,
      ShadowColor.ToSkColor4f, Mode = kShadowOnly, nil);
    Exit;
  end;
  Shadow.Offset := TSkPoint.Make(ShadowX, ShadowY);
  Shadow.Color := ShadowColor.ToSkColor4f;
  Shadow.IsPostTransform := True;
  SetLength(Result.Looper, 1);
  if Mode = kShadowAndForeground then
  begin
    SetLength(Result.Looper, 2);
    Result.Looper[0] := Default(TLooperLayer);
    Result.Looper[0].IsUnmodified := True;
  end;
  { the last one is drawn first }
  Result.Looper[High(Result.Looper)] := Shadow;
end;

{ in pixels }
function SpacingInPixels(const Spacing: TSpacing; Font: TFont): Single;
begin
  Result := Spacing.Number * Spacing.PixelsPerUnit;
  if Spacing.IsOfFont then
    Result := Result * Font.Description.ComputedSize;
end;

procedure TCanvasState.SetFont(const Description: TFontDescription; Selector: TFontSelector);
var
  I: LongInt;
begin
  Caps := Ord(Description.VariantCaps);
  for I := 0 to High(kStretches) do
    if Abs(Description.Stretch.ToFloat - kStretches[I]) < 1 then
      Stretch := I;
  Font := TFont.Create(Description, Selector);
  UpdateFont;
end;

procedure TCanvasState.UpdateFont;
var
  D: TFontDescription;
begin
  D := Font.Description^;
  D.SubpixelAscentDescent := True;
  if WordSpacing.IsSet then
    D.WordSpacingLength := TLength.FromPixels(SpacingInPixels(WordSpacing, Font));
  if LetterSpacing.IsSet then
    D.LetterSpacingLength := TLength.FromPixels(SpacingInPixels(LetterSpacing, Font));
  D.Kerning := TFontKerning(Kerning);
  D.TextRendering := TTextRenderingMode(Rendering);
  D.VariantCaps := TFontVariantCaps(Caps);
  D.SetStretch(TFontSelectionValue.Create(kStretches[Stretch]));
  Font := TFont.Create(D, Font.Selector);
end;

function ParseSpacing(const Text: UnicodeString; out Spacing: TSpacing): Boolean;
type
  TUnit = record
    Name: UnicodeString;
    Factor: Double;
    IsOfFont: Boolean;
  end;
const
  kUnits: array[0..17] of TUnit = ((Name: 'px'; Factor: 1; IsOfFont: False),
    (Name: 'cm'; Factor: 96 / 2.54; IsOfFont: False), (Name: 'mm'; Factor: 96 / 25.4; IsOfFont: False),
    (Name: 'q'; Factor: 96 / 101.6; IsOfFont: False), (Name: 'in'; Factor: 96; IsOfFont: False),
    (Name: 'pt'; Factor: 96 / 72; IsOfFont: False), (Name: 'pc'; Factor: 16; IsOfFont: False),
    (Name: 'em'; Factor: 1; IsOfFont: True), (Name: 'rem'; Factor: 1; IsOfFont: True),
    (Name: 'ic'; Factor: 1; IsOfFont: True), (Name: 'ric'; Factor: 1; IsOfFont: True),
    (Name: 'ex'; Factor: 0.5; IsOfFont: True), (Name: 'rex'; Factor: 0.5; IsOfFont: True),
    (Name: 'ch'; Factor: 0.5; IsOfFont: True), (Name: 'rch'; Factor: 0.5; IsOfFont: True),
    (Name: 'cap'; Factor: 0.7; IsOfFont: True), (Name: 'rcap'; Factor: 0.7; IsOfFont: True),
    (Name: 'lh'; Factor: 0; IsOfFont: True));
  { of a window or a box, which there is none of }
  kOthers: array[0..25] of UnicodeString = ('rlh', 'vw', 'vh', 'vi', 'vb', 'vmin', 'vmax', 'svw', 'svh', 'svi', 'svb',
    'svmin', 'svmax', 'lvw', 'lvh', 'lvmin', 'lvmax', 'dvw', 'dvh', 'dvmin', 'dvmax', 'cqw', 'cqh', 'cqi', 'cqb',
    'cqmin');
var
  I, Digits, Mark: LongInt;
  S: AnsiString;
  Code: Word;
  Name: UnicodeString;

  function IsDigit(At: LongInt): Boolean;
  begin
    Result := (At <= Length(Text)) and (Text[At] >= '0') and (Text[At] <= '9');
  end;

begin
  Spacing := Default(TSpacing);
  Result := False;
  I := 1;
  if (Text <> '') and ((Text[1] = '+') or (Text[1] = '-')) then
    Inc(I);
  Digits := 0;
  while IsDigit(I) do
  begin
    Inc(I);
    Inc(Digits);
  end;
  if (I <= Length(Text)) and (Text[I] = '.') and IsDigit(I + 1) then
  begin
    Inc(I);
    while IsDigit(I) do
    begin
      Inc(I);
      Inc(Digits);
    end;
  end;
  if Digits = 0 then
    Exit;
  if (I < Length(Text)) and ((Text[I] = 'e') or (Text[I] = 'E')) then
  begin
    Mark := I + 1;
    if (Text[Mark] = '+') or (Text[Mark] = '-') then
      Inc(Mark);
    if IsDigit(Mark) then
    begin
      I := Mark;
      while IsDigit(I) do
        Inc(I);
    end;
  end;
  S := AnsiString(System.Copy(Text, 1, I - 1));
  Val(S, Spacing.Number, Code);
  Name := ToAsciiLowerString(System.Copy(Text, I));
  for Mark := 0 to High(kUnits) do
    if Name = kUnits[Mark].Name then
    begin
      Spacing.PixelsPerUnit := kUnits[Mark].Factor;
      Spacing.IsOfFont := kUnits[Mark].IsOfFont;
      Result := Code = 0;
    end;
  for Mark := 0 to High(kOthers) do
    if Name = kOthers[Mark] then
      Result := Code = 0;
  Spacing.IsSet := True;
  Spacing.Text := NumberText(Spacing.Number) + Name;
end;

end.
