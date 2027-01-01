{ blink.text_metrics - TextMetrics: how much room a text needs on a canvas. After Chromium 150's
  third_party/blink/renderer/core/html/canvas/text_metrics.*. Copyright (C) 2008 Apple Inc., 2017 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.text_metrics;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.font, blink.script_wrappable, blink.simple_font_data, blink.text_direction;

type
  { in the order of the words that scripts use }
  TCanvasTextAlign = (kAlignStart, kAlignEnd, kAlignLeft, kAlignRight, kAlignCenter);
  TCanvasTextBaseline = (kTopLine, kHangingLine, kMiddleLine, kAlphabeticLine, kIdeographicLine, kBottomLine);

  TTextMetrics = class(TScriptWrappable)
  public
    Width, ActualLeft, ActualRight, FontAscent, FontDescent, ActualAscent, ActualDescent, Hanging, Alphabetic,
      Ideographic: Double;
    constructor Create(Font: TFont; Direction: TTextDirection; Baseline: TCanvasTextBaseline; Align: TCanvasTextAlign;
      const Text: UnicodeString);
    function IdlInterface: LongInt; override;
  end;

const
  kTextAlignNames: array[TCanvasTextAlign] of UnicodeString = ('start', 'end', 'left', 'right', 'center');
  kTextBaselineNames: array[TCanvasTextBaseline] of UnicodeString = ('top', 'hanging', 'middle', 'alphabetic',
    'ideographic', 'bottom');

{ how far it is above the alphabetic one }
function CanvasBaseline(Baseline: TCanvasTextBaseline; Data: TSimpleFontData): Single;
{ start and end become one of the sides }
function ResolvedAlign(Align: TCanvasTextAlign; Direction: TTextDirection): TCanvasTextAlign;

procedure RegisterTextMetrics;

implementation

uses
  blink.font_metrics, blink.idl, blink.plain_text_painter, blink.v8_binding;

const
  kHangingAsPartOfAscent = 0.8;

{ Text on a canvas can hang from, stand on or be centered around different lines. Fonts seldom tell where the hanging
  and the ideographic one are, so they are guessed from the height of the letters as Chromium does. The middle and the
  edges are those of the em square, not of the letters that are written. }
function CanvasBaseline(Baseline: TCanvasTextBaseline; Data: TSimpleFontData): Single;
var
  Metrics: TFontMetrics;
  Typo: TFontHeight;
begin
  Metrics := Data.FontMetrics;
  Typo := Data.NormalizedTypoAscentAndDescent;
  Result := 0;
  case Baseline of
    kTopLine: Result := Typo.Ascent.ToFloat;
    kHangingLine:
      if Metrics.HangingBaseline.HasValue then
        Result := Metrics.HangingBaseline.Value
      else
        Result := Metrics.FloatAscentTo(kAlphabeticBaseline, True) * kHangingAsPartOfAscent;
    kIdeographicLine:
      if Metrics.IdeographicBaseline.HasValue then
        Result := Metrics.IdeographicBaseline.Value
      else
        Result := -Metrics.FloatDescentTo(kAlphabeticBaseline, True);
    kBottomLine: Result := -Typo.Descent.ToFloat;
    kMiddleLine: Result := (Typo.Ascent.ToFloat - Typo.Descent.ToFloat) / 2;
    kAlphabeticLine:
      if Metrics.AlphabeticBaseline.HasValue then
        Result := Metrics.AlphabeticBaseline.Value;
  end;
end;

{ "start" is left for English and right for Arabic. }
function ResolvedAlign(Align: TCanvasTextAlign; Direction: TTextDirection): TCanvasTextAlign;
begin
  Result := Align;
  if (Align = kAlignStart) and (Direction = TTextDirection.kLtr) or (Align = kAlignEnd) and (Direction =
    TTextDirection.kRtl) then
    Result := kAlignLeft
  else if (Align = kAlignStart) or (Align = kAlignEnd) then
    Result := kAlignRight;
end;

{ measureText(). The text is really laid out, with its ligatures and kerning. All numbers are distances from the point
  that would be given to fillText(), and they are positive to the left and upwards for "left" and "ascent", to the right
  and downwards for the others. }
constructor TTextMetrics.Create(Font: TFont; Direction: TTextDirection; Baseline: TCanvasTextBaseline;
  Align: TCanvasTextAlign; const Text: UnicodeString);
var
  Data: TSimpleFontData;
  Metrics: TFontMetrics;
  Shaped: TPlainText;
  Shift, Line, Ascent, Descent: Double;
begin
  inherited Create;
  Data := Font.PrimaryFont;
  if Data = nil then
    Exit;
  Shaped := TPlainText.Create(Font, Text, Direction);
  Width := Shaped.Width;
  case ResolvedAlign(Align, Direction) of
    kAlignCenter: Shift := Width / 2;
    kAlignRight: Shift := Width;
  else
    Shift := 0;
  end;
  { InkBounds is what gets ink, which may well stick out of the width: think of an italic f. }
  ActualLeft := -Shaped.InkBounds.X + Shift;
  ActualRight := Shaped.InkBounds.X + Shaped.InkBounds.Width - Shift;
  Metrics := Data.FontMetrics;
  Ascent := Metrics.FloatAscentTo(kAlphabeticBaseline, True);
  Descent := Metrics.FloatDescentTo(kAlphabeticBaseline, True);
  Line := CanvasBaseline(Baseline, Data);
  FontAscent := Ascent - Line;
  FontDescent := Descent + Line;
  ActualAscent := -Shaped.InkBounds.Y - Line;
  ActualDescent := Shaped.InkBounds.Y + Shaped.InkBounds.Height + Line;
  Alphabetic := CanvasBaseline(kAlphabeticLine, Data) - Line;
  Hanging := CanvasBaseline(kHangingLine, Data) - Line;
  Ideographic := CanvasBaseline(kIdeographicLine, Data) - Line;
end;

function TTextMetrics.IdlInterface: LongInt;
begin
  Result := iTextMetrics;
end;

function This(C: TCall): TTextMetrics; inline;
begin
  Result := TTextMetrics(C.This);
end;

procedure GetWidth(C: TCall); begin C.ReturnNumber(This(C).Width); end;
procedure GetActualLeft(C: TCall); begin C.ReturnNumber(This(C).ActualLeft); end;
procedure GetActualRight(C: TCall); begin C.ReturnNumber(This(C).ActualRight); end;
procedure GetFontAscent(C: TCall); begin C.ReturnNumber(This(C).FontAscent); end;
procedure GetFontDescent(C: TCall); begin C.ReturnNumber(This(C).FontDescent); end;
procedure GetActualAscent(C: TCall); begin C.ReturnNumber(This(C).ActualAscent); end;
procedure GetActualDescent(C: TCall); begin C.ReturnNumber(This(C).ActualDescent); end;
procedure GetHanging(C: TCall); begin C.ReturnNumber(This(C).Hanging); end;
procedure GetAlphabetic(C: TCall); begin C.ReturnNumber(This(C).Alphabetic); end;
procedure GetIdeographic(C: TCall); begin C.ReturnNumber(This(C).Ideographic); end;

procedure RegisterTextMetrics;
begin
  Getter(TextMetrics_width, GetWidth);
  Getter(TextMetrics_actualBoundingBoxLeft, GetActualLeft);
  Getter(TextMetrics_actualBoundingBoxRight, GetActualRight);
  Getter(TextMetrics_fontBoundingBoxAscent, GetFontAscent);
  Getter(TextMetrics_fontBoundingBoxDescent, GetFontDescent);
  Getter(TextMetrics_actualBoundingBoxAscent, GetActualAscent);
  Getter(TextMetrics_actualBoundingBoxDescent, GetActualDescent);
  Getter(TextMetrics_hangingBaseline, GetHanging);
  Getter(TextMetrics_alphabeticBaseline, GetAlphabetic);
  Getter(TextMetrics_ideographicBaseline, GetIdeographic);
end;

end.
