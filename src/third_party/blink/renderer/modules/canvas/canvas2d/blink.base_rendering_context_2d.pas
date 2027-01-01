{ blink.base_rendering_context_2d - what scripts draw with on a canvas: getContext('2d') of an element and of an
  OffscreenCanvas. After modules/canvas/canvas2d/canvas_2d_recorder_context.*, base_rendering_context_2d.*,
  canvas_rendering_context_2d.*, modules/canvas/offscreencanvas2d/offscreen_canvas_rendering_context_2d.* and their
  .idl files of Blink, Chromium 150.0.7871.323. Copyright (C) 2006, 2007, 2008, 2009, 2010, 2011, 2012 Apple Inc., 2008,
  2010 Nokia Corporation, 2007 Alp Toker, 2008 Eric Seidel, 2008 Dirk Schulze, 2010 Torch Mobile (Beijing) Co. Ltd.,
  2012, 2013 Intel Corporation, Adobe Systems Incorporated, The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/blink-apple.txt.
  What is different here: all is drawn at once, and not kept in a list. Pixels are always of eight bits and sRGB. There
  is no accessibility, so focus rings are not told to it. }
unit blink.base_rendering_context_2d;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  skia.path, skia.rect, blink.affine_transform, blink.canvas_path, blink.canvas_rendering_context_host,
  blink.canvas_state, blink.dom, blink.font, blink.heap, blink.image_data, blink.script_wrappable, cc.paint_op_buffer;

type
  { draws what it is about, with those flags }
  TDrawProc = procedure(R: TPaintRecorder; const Flags: TPaintFlags) is nested;

  { What getContext('2d') gives. The path that a script builds with moveTo, lineTo and so on is that of TCanvasPath; it
    is kept in the coordinates of the present matrix, and so has to be turned around whenever the matrix changes. }
  TRenderingContext2D = class(TCanvasPath)
  private
    { the last one counts }
    FStates: array of TCanvasState;
    FIsReset: Boolean;
    procedure ForgetAll;
    function ElementOrNil: TElement;
    procedure Play(R: TPaintRecorder);
    procedure DrawOnLayer(Proc: TDrawProc; Kind: TPaintKind; IsNonOpaque: Boolean);
    procedure FillAlpha(Bounds: PSkRect);
    procedure Draw(Proc: TDrawProc; const Bounds: TSkRect; Kind: TPaintKind; IsNonOpaque: Boolean);
    procedure ResolveFilter;
  public
    Host: TCanvasHost;
    { of getContext }
    IsDesynchronized, ReadsOften, IsFloat: Boolean;
    ColorSpace: TPredefinedColorSpace;
    constructor Create(AHost: TCanvasHost);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function IsTransformInvertible: Boolean; override;
    function Matrix: TAffineTransform; override;
    function State: TCanvasState; inline;
    procedure Save;
    procedure Restore;
    procedure Transform(const M: TAffineTransform);
    procedure ResetTransform;
    procedure DrawPath(const Shape: TSkPath; Kind: TPaintKind);
    { The font of the state. It is only looked up when somebody draws or measures a text. }
    function UsedFont: TFont;
    { Reads a font as in "italic 12px serif". False if it is none; then the old one stays. }
    function TakeFont(const Text: UnicodeString): Boolean;
  end;

{ Tells the canvas that there is a kind of context named '2d', and says what stands behind its members. }
procedure RegisterContext2D;

implementation

uses
  Math, gfx.geometry, skia.blend_mode, skia.color, skia.draw, skia.image, skia.image_filter_types, skia.image_filters,
  skia.m44, skia.matrix, skia.paint, skia.pixmap, skia.scan_hair, skia.stroke, v8.object_, v8.objects, v8.js_objects,
  v8.isolate, v8.roots, v8.string_,
  blink.atomic_string, blink.canvas_font_cache, blink.canvas_image_source, blink.canvas_rendering_context,
  blink.canvas_style, blink.color, blink.compositor_filter_operations, blink.computed_style,
  blink.computed_style_constants, blink.css_property_names, blink.css_style_declaration, blink.css_value_keywords,
    blink.css_property_value_set, blink.css_value,
  blink.css_value_text, blink.css_values, blink.dom_geometry, blink.focus_controller, blink.font_description,
  blink.font_selection_types, blink.gradient, blink.html_canvas_element, blink.idl, blink.image_encoder,
  blink.layout_locale, blink.page_layout, blink.path_hit_test, blink.plain_text_painter, blink.reflection,
  blink.simple_font_data, blink.string_functions, blink.style_engine, blink.text_direction, blink.text_metrics,
  blink.v8_binding, cc.paint_image, gfx.transform;

type
  TRectNumbers = array[0..3] of Double;

{ --- what is kept --- }

{ A canvas that gets a new size begins anew, and calls OnReset for that. }
constructor TRenderingContext2D.Create(AHost: TCanvasHost);
begin
  inherited Create;
  Host := AHost;
  Host.OnReset := ForgetAll;
  ForgetAll;
end;

procedure TRenderingContext2D.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Host);
  for I := 0 to High(FStates) do
    Visitor.Trace(FStates[I]);
end;

function TRenderingContext2D.IdlInterface: LongInt;
begin
  if Host.Owner is THTMLCanvasElement then
    Result := iCanvasRenderingContext2D
  else
    Result := iOffscreenCanvasRenderingContext2D;
end;

{ The topmost one of the stack that save() and restore() work on. }
function TRenderingContext2D.State: TCanvasState;
begin
  Result := FStates[High(FStates)];
end;

{ The element canvas; nil for an OffscreenCanvas, which is in no page and has no style. }
function TRenderingContext2D.ElementOrNil: TElement;
begin
  Result := nil;
  if Host.Owner is TElement then
    Result := TElement(Host.Owner);
end;

{ One state with its defaults, and an empty path. }
procedure TRenderingContext2D.ForgetAll;
begin
  FStates := nil;
  SetLength(FStates, 1);
  FStates[0] := TCanvasState.Create;
  Path.Reset;
end;

function TRenderingContext2D.IsTransformInvertible: Boolean;
begin
  Result := State.IsInvertible;
end;

function TRenderingContext2D.Matrix: TAffineTransform;
begin
  Result := State.Matrix;
end;

{ The canvas of Skia has a stack of its own for matrix and clip, which goes along with ours. }
procedure TRenderingContext2D.Save;
begin
  SetLength(FStates, Length(FStates) + 1);
  FStates[High(FStates)] := FStates[High(FStates) - 1].Copy;
  if Host.Canvas <> nil then
    Host.Canvas.Save;
end;

{ The path is not part of the state. So it goes from the old coordinates to those of the canvas and from there into
  those of the state that comes back. }
procedure TRenderingContext2D.Restore;
begin
  if Length(FStates) = 1 then
    Exit;
  if Host.Canvas <> nil then
    Host.Canvas.Restore;
  if State.IsInvertible and not Matrix.IsIdentity then
    Path.Transform(Matrix.ToSkMatrix);
  SetLength(FStates, Length(FStates) - 1);
  State.IsFilterKnown := False;
  if State.IsInvertible and not Matrix.IsIdentity then
    Path.Transform(Matrix.Inverse.ToSkMatrix);
end;

{ Puts M before the matrix. What has been added to the path stays where it is on the canvas. }
procedure TRenderingContext2D.Transform(const M: TAffineTransform);
var
  New: TAffineTransform;
begin
  New := State.Matrix * M;
  if State.Matrix = New then
    Exit;
  State.Matrix := New;
  if Host.Canvas <> nil then
    Host.Canvas.Concat(M.ToSkMatrix);
  if State.IsInvertible then
    Path.Transform(M.Inverse.ToSkMatrix);
end;

{ Back to one unit for one pixel. }
procedure TRenderingContext2D.ResetTransform;
var
  Old: TAffineTransform;
  WasInvertible: Boolean;
begin
  Old := State.Matrix;
  WasInvertible := State.IsInvertible;
  State.Matrix := TAffineTransform.Identity;
  if Host.Canvas <> nil then
    Host.Canvas.SetMatrix(TSkM44.Identity);
  if WasInvertible and not Old.IsIdentity then
    Path.Transform(Old.ToSkMatrix);
end;

{ --- drawing --- }

{ Chromium keeps the list of what is drawn and plays it later. Here it is played at once. }
procedure TRenderingContext2D.Play(R: TPaintRecorder);
begin
  R.Finish.Playback(Host.Canvas);
end;

{ Makes the filter out of its text, when something is drawn for the first time after a change. It depends on the font
  (for em) and on the size of the canvas. }
procedure TRenderingContext2D.ResolveFilter;
var
  Filters: ICompositorFilters;
  Font: PFontDescription;
begin
  if State.IsFilterKnown then
    Exit;
  State.IsFilterKnown := True;
  State.Filter := nil;
  if not State.HasFilter then
    Exit;
  Font := nil;
  if State.Font <> nil then
    Font := State.Font.Description;
  Filters := ResolveCanvasFilter(ElementOrNil, State.FilterText, Font, Host.Width, Host.Height);
  if Filters <> nil then
    State.Filter := Filters.BuildImageFilter;
end;

{ A canvas with alpha: false must stay opaque. After those ways of drawing that can make holes, black is put behind
  everything. }
procedure TRenderingContext2D.FillAlpha(Bounds: PSkRect);
var
  Paint: TSkPaint;
begin
  if not Host.IsOpaque or not (State.Composite in [kSkBlendSrc, kSkBlendSrcIn, kSkBlendDstIn, kSkBlendSrcOut,
    kSkBlendDstOut, kSkBlendSrcATop, kSkBlendDstATop, kSkBlendXor, kSkBlendModulate]) then
    Exit;
  Paint.Color := TColor.FromRGB(0, 0, 0).ToSkColor4f;
  Paint.BlendMode := kSkBlendDstOver;
  if Bounds = nil then
    Host.Canvas.DrawPaint(Paint)
  else
    Host.Canvas.DrawRect(Bounds^, Paint);
end;

{ For what also changes pixels beside the shape, as "source-in" does, and for filters: the shape is drawn on a layer as
  large as the canvas, and that is laid over the canvas in the wanted way. The shadow has a layer of its own below. }
procedure TRenderingContext2D.DrawOnLayer(Proc: TDrawProc; Kind: TPaintKind; IsNonOpaque: Boolean);
var
  R: TPaintRecorder;
  CTM: TSkM44;
  Layer, Front, Shadow: TPaintFlags;
begin
  R := TPaintRecorder.Create;
  CTM := Host.Canvas.CTM;
  { Shadows and filters count in pixels, whatever the matrix is. The matrix comes back within the layer. }
  Host.Canvas.SetMatrix(TSkM44.Identity);
  Front := State.Flags(Kind, kForegroundOnly, IsNonOpaque);
  Front.Paint.BlendMode := kSkBlendSrcOver;
  Layer := TPaintFlags.Make(TColor.FromRGB(0, 0, 0).ToSkColor4f);
  Layer.Paint.BlendMode := State.Composite;
  if State.DrawsShadows then
  begin
    Shadow := State.Flags(Kind, kShadowOnly, IsNonOpaque);
    if (State.Filter <> nil) or IsNonOpaque and (Kind <> kImagePaint) then
    begin
      if State.Filter <> nil then
        Layer.ImageFilter := SkMakeComposeFilter(Shadow.ImageFilter, State.Filter)
      else
        Layer.ImageFilter := Shadow.ImageFilter;
      R.SaveLayer(nil, Layer);
      R.Concat(CTM);
      Proc(R, Front);
    end
    else
    begin
      R.SaveLayer(nil, Layer);
      Shadow.Paint.BlendMode := kSkBlendSrcOver;
      R.Concat(CTM);
      Proc(R, Shadow);
    end;
    R.Restore;
  end;
  Layer.ImageFilter := State.Filter;
  R.SaveLayer(nil, Layer);
  R.Concat(CTM);
  Proc(R, Front);
  R.Restore;
  Play(R);
  R.Free;
  Host.Canvas.SetMatrix(CTM);
end;

{ Everything that a script draws comes through here. Proc draws the shape itself, with the flags that it is given. Kind
  says whether the style for filling, for lines or none is meant. }
procedure TRenderingContext2D.Draw(Proc: TDrawProc; const Bounds: TSkRect; Kind: TPaintKind; IsNonOpaque: Boolean);
var
  R: TPaintRecorder;
  Paint: TSkPaint;
  Mode: TShadowMode;
begin
  if not State.IsInvertible or (Host.Canvas = nil) or Host.Canvas.IsClipEmpty then
    Exit;
  Host.DidDraw;
  ResolveFilter;
  { Here is decided whether the simple way will do. The conditions are those of BaseRenderingContext2D::Draw. }
  if (State.Composite in [kSkBlendSrcIn, kSkBlendSrcOut, kSkBlendDstIn, kSkBlendDstATop]) or (State.Filter <> nil) or
    State.DrawsShadows and (IsNonOpaque and (Kind <> kImagePaint) or
    not (State.Composite in [kSkBlendSrcOver, kSkBlendSrcATop, kSkBlendDstOut, kSkBlendSrc])) then
  begin
    DrawOnLayer(Proc, Kind, IsNonOpaque);
    FillAlpha(nil);
    Exit;
  end;
  Mode := kShadowAndForeground;
  { "copy" first removes everything that is there. }
  if State.Composite = kSkBlendSrc then
  begin
    Mode := kForegroundOnly;
    Paint.BlendMode := kSkBlendSrc;
    Paint.Color := Default(TSkColor4f);
    if Host.IsOpaque then
      Paint.Color.A := 1;
    Host.Canvas.DrawPaint(Paint);
  end;
  R := TPaintRecorder.Create;
  Proc(R, State.Flags(Kind, Mode, IsNonOpaque));
  Play(R);
  R.Free;
  FillAlpha(@Bounds);
end;

{ The bounds of a shape with its line around it. Corners and ends can reach further out than half of the width. }
function Inflated(const R: TSkRect; State: TCanvasState): TSkRect;
var
  By: Single;
begin
  By := State.LineWidth / 2;
  if (State.Join = Ord(kSkMiterJoin)) then
    By := By * State.MiterLimit;
  if State.Cap = Ord(kSkSquareCap) then
    By := Max(By, State.LineWidth * 0.75);
  Result := TSkRect.MakeLTRB(R.Left - By, R.Top - By, R.Right + By, R.Bottom + By);
end;

{ Patterns may have holes, which makes a difference for shadows. }
function HasPattern(State: TCanvasState; Kind: TPaintKind): Boolean;
begin
  Result := (State.Styles[Kind].Pattern <> nil) and (State.Styles[Kind].Gradient = nil);
end;

{ Fills a path or draws its line. A path that is just one line has a way of its own in Skia, and its pixels differ from
  those of the general one. }
procedure TRenderingContext2D.DrawPath(const Shape: TSkPath; Kind: TPaintKind);
var
  A, B: TSkPoint;

  procedure DrawShape(R: TPaintRecorder; const Flags: TPaintFlags);
  begin
    R.DrawPath(Shape, Flags);
  end;

  procedure DrawLine(R: TPaintRecorder; const Flags: TPaintFlags);
  begin
    R.DrawLine(A, B, Flags);
  end;

var
  Bounds: TSkRect;
begin
  if Shape.IsEmpty then
    Exit;
  Bounds := Shape.Bounds;
  if IsNan(Bounds.Left) or IsNan(Bounds.Top) or IsNan(Bounds.Right) or IsNan(Bounds.Bottom) then
    Exit;
  if Kind = kStrokePaint then
    Bounds := Inflated(Bounds, State);
  if Shape.IsLine(A, B) then
  begin
    if Kind = kStrokePaint then
      Draw(DrawLine, Bounds, Kind, HasPattern(State, Kind));
  end
  else
    Draw(DrawShape, Bounds, Kind, HasPattern(State, Kind));
end;

{ --- text --- }

{ The text can say "larger" or "1.5em", which needs the style of the element. }
function TRenderingContext2D.TakeFont(const Text: UnicodeString): Boolean;
var
  Description: TFontDescription;
  Selector: TFontSelector;
begin
  Result := ResolveCanvasFont(ElementOrNil, Text, Description, Selector);
  if not Result then
    Exit;
  if State.Lang <> 'inherit' then
    Description.Locale := TLayoutLocale.Get(TAtomicString.Create(State.Lang));
  State.SetFont(Description, Selector);
  State.IsFilterKnown := False;
end;

function TRenderingContext2D.UsedFont: TFont;
begin
  if State.Font = nil then
    TakeFont(State.FontText);
  Result := State.Font;
end;

{ The context whose member is called. }
function This(C: TCall): TRenderingContext2D; inline;
begin
  Result := TRenderingContext2D(C.This);
end;

{ The style of the element, brought up to date; nil if the canvas is one that has none. }
function ElementStyle(T: TRenderingContext2D): TComputedStyle;
var
  E: TElement;
begin
  Result := nil;
  E := T.ElementOrNil;
  if (E <> nil) and E.IsConnected and (Styled(E) <> nil) then
    Result := StyleOf(E);
end;

{ From left to right, or from right to left. "inherit" asks the element. }
function DirectionOfText(T: TRenderingContext2D): TTextDirection;
var
  Style: TComputedStyle;
begin
  Result := TTextDirection.kLtr;
  case T.State.Direction of
    kRtlText: Result := TTextDirection.kRtl;
    kInheritedText:
      begin
        Style := ElementStyle(T);
        if (Style <> nil) and not Style.IsLeftToRight then
          Result := TTextDirection.kRtl;
      end;
  end;
end;

{ Tabs and ends of lines are drawn as spaces. }
function CleanText(const Text: UnicodeString): UnicodeString;
var
  I: LongInt;
begin
  Result := Text;
  for I := 1 to Length(Result) do
    if (Result[I] >= #9) and (Result[I] <= #13) then
      Result[I] := ' ';
end;

{ fillText and strokeText: text, x, y, and the room that it may take. }
procedure DrawTextOf(C: TCall; Kind: TPaintKind);
var
  T: TRenderingContext2D;
  Shaped: TPlainText;
  X, Y: Single;

  procedure DrawLetters(R: TPaintRecorder; const Flags: TPaintFlags);
  begin
    Shaped.Draw(R, X, Y, Flags);
  end;

var
  Font: TFont;
  Data: TSimpleFontData;
  Direction: TTextDirection;
  Style: TComputedStyle;
  IsOverride, IsNarrow: Boolean;
  Room, Width: Double;
  Bounds: TSkRect;
begin
  T := This(C);
  if IsNan(C.Number(1)) or IsInfinite(C.Number(1)) or IsNan(C.Number(2)) or IsInfinite(C.Number(2)) then
    Exit;
  { A text that is wider than its room is squeezed. }
  Room := Infinity;
  if C.Has(3) then
  begin
    Room := C.Number(3);
    if IsNan(Room) or IsInfinite(Room) or (Room <= 0) then
      Exit;
  end;
  Font := T.UsedFont;
  if Font = nil then
    Exit;
  Data := Font.PrimaryFont;
  if Data = nil then
    Exit;
  Style := ElementStyle(T);
  Direction := DirectionOfText(T);
  IsOverride := (Style <> nil) and ((Style.UnicodeBidi = TCSSValueID.kBidiOverride) or
    (Style.UnicodeBidi = TCSSValueID.kIsolateOverride));
  Shaped := TPlainText.Create(Font, CleanText(C.Text(0)), Direction, IsOverride);
  X := ClampToSingle(C.Number(1));
  Y := ClampToSingle(C.Number(2));
  Width := Shaped.Width;
  IsNarrow := Room < Width;
  if IsNarrow then
    Width := Room;
  { Where x is within the text, and y within the height of the font. }
  case ResolvedAlign(T.State.Align, Direction) of
    kAlignCenter: X := X - Width / 2;
    kAlignRight: X := X - Width;
  end;
  Y := Y + CanvasBaseline(T.State.Baseline, Data);
  if IsNarrow and (T.Host.Canvas <> nil) then
  begin
    T.Host.Canvas.Save;
    T.Host.Canvas.Scale(Width / Shaped.Width, 1);
    X := X / (Width / Shaped.Width);
  end;
  Bounds := TSkRect.MakeXYWH(Shaped.InkBounds.X + X, Shaped.InkBounds.Y + Y, Shaped.InkBounds.Width,
    Shaped.InkBounds.Height);
  if Kind = kStrokePaint then
    Bounds := Inflated(Bounds, T.State);
  T.Draw(DrawLetters, Bounds, Kind, False);
  if IsNarrow and (T.Host.Canvas <> nil) then
    T.Host.Canvas.Restore;
end;

procedure FillText(C: TCall); begin DrawTextOf(C, kFillPaint); end;
procedure StrokeText(C: TCall); begin DrawTextOf(C, kStrokePaint); end;

procedure MeasureText(C: TCall);
begin
  C.Return(TTextMetrics.Create(This(C).UsedFont, DirectionOfText(This(C)), This(C).State.Baseline,
    This(C).State.Align, CleanText(C.Text(0))));
end;

{ with six digits, as Chromium writes numbers of single precision }
function ShortNumber(Value: Single): UnicodeString;
var
  Text: AnsiString;
  Code: Word;
  D: Double;
begin
  System.Str(Value: 0: Max(0, 5 - Trunc(Log10(Max(Abs(Value), 1)))), Text);
  Val(Text, D, Code);
  Result := NumberText(D);
end;

{ The font as a style sheet would write it, not as the script has written it. }
procedure GetFont(C: TCall);
var
  D: PFontDescription;
  S: UnicodeString;
  I: LongInt;
begin
  if This(C).State.Font = nil then
  begin
    C.ReturnText('10px sans-serif');
    Exit;
  end;
  D := This(C).State.Font.Description;
  S := '';
  if D.Style = kItalicSlopeValue then
    S := 'italic ';
  if D.Weight = kBoldWeightValue then
    S := S + 'bold '
  else if D.Weight <> kNormalWeightValue then
    S := S + NumberText(Trunc(D.Weight.ToFloat)) + ' ';
  if D.VariantCaps = kSmallCaps then
    S := S + 'small-caps ';
  S := S + ShortNumber(D.ComputedSize) + 'px ';
  for I := 0 to High(D.Family) do
  begin
    if I > 0 then
      S := S + ', ';
    if D.Family[I].IsGeneric then
      S := S + D.Family[I].Name.Text
    else
      S := S + SerializeFontFamily(D.Family[I].Name.Text);
  end;
  C.ReturnText(S);
end;

{ Nothing to do for the same text again, unless it is relative to the element, whose font may have changed. }
procedure SetFont(C: TCall);
begin
  if (This(C).State.Font <> nil) and (C.Text(0) = This(C).State.FontText) and
    ((This(C).ElementOrNil = nil) or (Pos('em', C.Text(0)) = 0) and (Pos('%', C.Text(0)) = 0)) then
    Exit;
  if This(C).TakeFont(C.Text(0)) then
    This(C).State.FontText := C.Text(0);
end;

procedure GetLang(C: TCall); begin C.ReturnText(This(C).State.Lang); end;

procedure SetLang(C: TCall);
begin
  if This(C).State.Lang = C.Text(0) then
    Exit;
  This(C).State.Lang := C.Text(0);
  if This(C).State.Font <> nil then
    This(C).TakeFont(This(C).State.FontText);
end;

procedure GetAlign(C: TCall); begin C.ReturnText(kTextAlignNames[This(C).State.Align]); end;
procedure SetAlign(C: TCall); begin This(C).State.Align := TCanvasTextAlign(C.Args[0].Int); end;
procedure GetBaseline(C: TCall); begin C.ReturnText(kTextBaselineNames[This(C).State.Baseline]); end;
procedure SetBaseline(C: TCall); begin This(C).State.Baseline := TCanvasTextBaseline(C.Args[0].Int); end;

const
  kDirections: array[TCanvasDirection] of UnicodeString = ('ltr', 'rtl', 'inherit');
  kKernings: array[0..2] of UnicodeString = ('auto', 'normal', 'none');
  kStretchNames: array[0..8] of UnicodeString = ('ultra-condensed', 'extra-condensed', 'condensed', 'semi-condensed',
    'normal', 'semi-expanded', 'expanded', 'extra-expanded', 'ultra-expanded');
  kCapsNames: array[0..6] of UnicodeString = ('normal', 'small-caps', 'all-small-caps', 'petite-caps',
    'all-petite-caps', 'unicase', 'titling-caps');
  kRenderings: array[0..3] of UnicodeString = ('auto', 'optimizeSpeed', 'optimizeLegibility', 'geometricPrecision');

procedure GetDirection(C: TCall); begin C.ReturnText(kDirections[This(C).State.Direction]); end;
procedure SetDirection(C: TCall); begin This(C).State.Direction := TCanvasDirection(C.Args[0].Int); end;
procedure GetKerning(C: TCall); begin C.ReturnText(kKernings[This(C).State.Kerning]); end;
procedure GetStretch(C: TCall); begin C.ReturnText(kStretchNames[This(C).State.Stretch]); end;
procedure GetCaps(C: TCall); begin C.ReturnText(kCapsNames[This(C).State.Caps]); end;
procedure GetRendering(C: TCall); begin C.ReturnText(kRenderings[This(C).State.Rendering]); end;

{ These attributes are kept beside the font and put into it by UpdateFont. }
procedure SetKerning(C: TCall);
begin
  This(C).UsedFont;
  This(C).State.Kerning := C.Args[0].Int;
  This(C).State.UpdateFont;
end;

procedure SetStretch(C: TCall);
begin
  This(C).UsedFont;
  This(C).State.Stretch := C.Args[0].Int;
  This(C).State.UpdateFont;
end;

procedure SetCaps(C: TCall);
begin
  This(C).UsedFont;
  This(C).State.Caps := C.Args[0].Int;
  This(C).State.UpdateFont;
end;

procedure SetRendering(C: TCall);
begin
  This(C).UsedFont;
  This(C).State.Rendering := C.Args[0].Int;
  This(C).State.UpdateFont;
end;

procedure GetLetterSpacing(C: TCall); begin C.ReturnText(This(C).State.LetterSpacing.Text); end;
procedure GetWordSpacing(C: TCall); begin C.ReturnText(This(C).State.WordSpacing.Text); end;

procedure SetLetterSpacing(C: TCall);
var
  Spacing: TSpacing;
begin
  This(C).UsedFont;
  if not ParseSpacing(C.Text(0), Spacing) then
    Exit;
  This(C).State.LetterSpacing := Spacing;
  This(C).State.UpdateFont;
end;

procedure SetWordSpacing(C: TCall);
var
  Spacing: TSpacing;
begin
  This(C).UsedFont;
  if not ParseSpacing(C.Text(0), Spacing) then
    Exit;
  This(C).State.WordSpacing := Spacing;
  This(C).State.UpdateFont;
end;

{ --- states and matrices --- }

procedure SaveState(C: TCall); begin This(C).Save; end;
procedure RestoreState(C: TCall); begin This(C).Restore; end;

{ reset() makes the canvas as it was at the beginning. }
procedure ResetAll(C: TCall);
begin
  This(C).ForgetAll;
  This(C).Host.Clear;
  This(C).Host.IsOriginClean := True;
end;

{ the arguments; those that are too large become the largest there are. False if one is no number }
function TakeNumbers(C: TCall; First, Count: LongInt; out D: array of Double): Boolean;
var
  I: LongInt;
begin
  Result := True;
  for I := 0 to Count - 1 do
  begin
    D[I] := C.Number(First + I);
    if IsNan(D[I]) or IsInfinite(D[I]) then
      Result := False
    else
      D[I] := ClampToSingle(D[I]);
  end;
end;

procedure ScaleBy(C: TCall);
var
  D: array[0..1] of Double;
begin
  if TakeNumbers(C, 0, 2, D) then
    This(C).Transform(TAffineTransform.Scaling(D[0], D[1]));
end;

{ The matrix is made of the full numbers, not of those cut to single precision. }
procedure RotateBy(C: TCall);
var
  D: array[0..0] of Double;
begin
  if TakeNumbers(C, 0, 1, D) then
    This(C).Transform(TAffineTransform.Create(Cos(C.Number(0)), Sin(C.Number(0)), -Sin(C.Number(0)), Cos(C.Number(0)),
      0, 0));
end;

procedure TranslateBy(C: TCall);
var
  D: array[0..1] of Double;
begin
  if TakeNumbers(C, 0, 2, D) then
    This(C).Transform(TAffineTransform.Translation(D[0], D[1]));
end;

procedure TransformBy(C: TCall);
var
  D: array[0..5] of Double;
begin
  if TakeNumbers(C, 0, 6, D) then
    This(C).Transform(TAffineTransform.Create(D[0], D[1], D[2], D[3], D[4], D[5]));
end;

{ Six numbers, or a matrix. Of a matrix only what matters in a plane is taken. }
procedure SetTransformTo(C: TCall);
var
  D: array[0..5] of Double;
  M: TDOMMatrix;
  T: TTransform;
begin
  if C.Overload = 0 then
  begin
    if not TakeNumbers(C, 0, 6, D) then
      Exit;
  end
  else
  begin
    M := MatrixOf(C, C.Args[0]);
    if M = nil then
      Exit;
    T := M.Matrix;
    D[0] := T.RC[0, 0];
    D[1] := T.RC[1, 0];
    D[2] := T.RC[0, 1];
    D[3] := T.RC[1, 1];
    D[4] := T.RC[0, 3];
    D[5] := T.RC[1, 3];
    if IsNan(D[0] + D[1] + D[2] + D[3] + D[4] + D[5]) or IsInfinite(Abs(D[0]) + Abs(D[1]) + Abs(D[2]) + Abs(D[3]) +
      Abs(D[4]) + Abs(D[5])) then
      Exit;
  end;
  This(C).ResetTransform;
  This(C).Transform(TAffineTransform.Create(D[0], D[1], D[2], D[3], D[4], D[5]));
end;

procedure ResetMatrix(C: TCall); begin This(C).ResetTransform; end;

{ The script gets a copy. }
procedure GetTransform(C: TCall);
var
  M: TAffineTransform;
begin
  M := This(C).Matrix;
  C.Return(TDOMMatrix.Create(TTransform.Affine(M.A, M.B, M.C, M.D, M.E, M.F), True));
end;

{ --- what is drawn with --- }

procedure GetAlpha(C: TCall); begin C.ReturnNumber(This(C).State.Alpha); end;

{ Values that make no sense are ignored without an error, here as in all setters of a context. }
procedure SetAlpha(C: TCall);
begin
  if (C.Number(0) >= 0) and (C.Number(0) <= 1) then
    This(C).State.Alpha := C.Number(0);
end;

type
  TBlendName = record
    Name: UnicodeString;
    Mode: TSkBlendMode;
  end;

const
  { The names of the ways of drawing, and what Skia calls them. Two names can stand for one way: then the first of them
    is what a script reads. }
  kBlendNames: array[0..27] of TBlendName = (
    (Name: 'source-over'; Mode: kSkBlendSrcOver), (Name: 'copy'; Mode: kSkBlendSrc),
    (Name: 'source-in'; Mode: kSkBlendSrcIn), (Name: 'source-out'; Mode: kSkBlendSrcOut),
    (Name: 'source-atop'; Mode: kSkBlendSrcATop), (Name: 'destination-over'; Mode: kSkBlendDstOver),
    (Name: 'destination-in'; Mode: kSkBlendDstIn), (Name: 'destination-out'; Mode: kSkBlendDstOut),
    (Name: 'destination-atop'; Mode: kSkBlendDstATop), (Name: 'xor'; Mode: kSkBlendXor),
    (Name: 'lighter'; Mode: kSkBlendPlus), (Name: 'normal'; Mode: kSkBlendSrcOver),
    (Name: 'multiply'; Mode: kSkBlendMultiply), (Name: 'screen'; Mode: kSkBlendScreen),
    (Name: 'overlay'; Mode: kSkBlendOverlay), (Name: 'darken'; Mode: kSkBlendDarken),
    (Name: 'lighten'; Mode: kSkBlendLighten), (Name: 'color-dodge'; Mode: kSkBlendColorDodge),
    (Name: 'color-burn'; Mode: kSkBlendColorBurn), (Name: 'hard-light'; Mode: kSkBlendHardLight),
    (Name: 'soft-light'; Mode: kSkBlendSoftLight), (Name: 'difference'; Mode: kSkBlendDifference),
    (Name: 'exclusion'; Mode: kSkBlendExclusion), (Name: 'hue'; Mode: kSkBlendHue),
    (Name: 'saturation'; Mode: kSkBlendSaturation), (Name: 'color'; Mode: kSkBlendColor),
    (Name: 'luminosity'; Mode: kSkBlendLuminosity), (Name: 'clear'; Mode: kSkBlendClear));

procedure GetComposite(C: TCall);
var
  I: LongInt;
begin
  for I := High(kBlendNames) downto 0 do
    if kBlendNames[I].Mode = This(C).State.Composite then
      C.ReturnText(kBlendNames[I].Name);
end;

procedure SetComposite(C: TCall);
var
  I: LongInt;
begin
  for I := 0 to High(kBlendNames) do
    if kBlendNames[I].Name = C.Text(0) then
      This(C).State.Composite := kBlendNames[I].Mode;
end;

procedure GetFilter(C: TCall); begin C.ReturnText(This(C).State.FilterText); end;

{ A text that is no filter changes nothing. }
procedure SetFilter(C: TCall);
begin
  if C.IsNull(0) or (C.Text(0) = This(C).State.FilterText) or not IsCanvasFilter(C.Text(0)) then
    Exit;
  This(C).State.FilterText := C.Text(0);
  This(C).State.IsFilterKnown := False;
end;

procedure GetSmoothing(C: TCall); begin C.ReturnFlag(This(C).State.IsSmoothing); end;
procedure SetSmoothing(C: TCall); begin This(C).State.IsSmoothing := C.Flag(0); end;

procedure GetSmoothingQuality(C: TCall);
const
  kNames: array[TFilterQuality] of UnicodeString = ('low', 'low', 'medium', 'high');
begin
  C.ReturnText(kNames[This(C).State.Smoothing]);
end;

procedure SetSmoothingQuality(C: TCall);
begin
  This(C).State.Smoothing := TFilterQuality(Ord(kFilterLow) + C.Args[0].Int);
end;

{ What currentcolor means: the attribute style of the element, or black. }
function CurrentColorOf(T: TRenderingContext2D): TColor;
var
  E: TElement;
  Properties: TCSSPropertyValueSet;
begin
  Result := TColor.FromRGB(0, 0, 0);
  E := T.ElementOrNil;
  if (E = nil) or not E.IsConnected then
    Exit;
  Properties := InlineStyleOf(E).Properties;
  if (Properties <> nil) and (Properties.GetPropertyCSSValue(TCSSPropertyID.kColor) <> nil) then
    ParseColorText(Properties.GetPropertyCSSValue(TCSSPropertyID.kColor).CssText, Result, Result);
end;

const
  kColorPlaces = 256;

var
  { The colours that were set last, each at a place that its text gives. A chart sets the same few again for each of its
    thousands of points, and to read one as a style sheet does takes longer than to draw a point. }
  ColorPlaces: array[0..kColorPlaces - 1] of record
    Text: UnicodeString;
    Color: TColor;
  end;

{ Reads a colour as style sheets have it. False for what is none. }
function ParseCanvasColor(T: TRenderingContext2D; const Text: UnicodeString; out Color: TColor): Boolean;
var
  S: UnicodeString;
  Place: LongWord;
  I: SizeInt;
begin
  Place := Length(Text);
  for I := 1 to Length(Text) do
    {$push}{$R-}{$Q-}
    Place := Place * 31 + Ord(Text[I]);
    {$pop}
  Place := (Place xor (Place shr 8)) and (kColorPlaces - 1);
  if (Text <> '') and (ColorPlaces[Place].Text = Text) then
  begin
    Color := ColorPlaces[Place].Color;
    Exit(True);
  end;
  S := StripLeadingAndTrailingHTMLSpaces(Text);
  if S = '' then
    Exit(False);
  if ToAsciiLowerString(S) = 'currentcolor' then
  begin
    Color := CurrentColorOf(T);
    Exit(True);
  end;
  Result := ParseColorText(S, CurrentColorOf(T), Color);
  { one with other colours in it, such as color-mix(), may mean something else the next time }
  if Result and (Pos('current', ToAsciiLowerString(S)) = 0) then
  begin
    ColorPlaces[Place].Text := Text;
    ColorPlaces[Place].Color := Color;
  end;
end;

{ fillStyle and strokeStyle: a text, a gradient or a pattern. }
procedure GetStyle(C: TCall; Kind: TPaintKind);
begin
  with This(C).State.Styles[Kind] do
    if Gradient <> nil then
      C.Return(Gradient)
    else if Pattern <> nil then
      C.Return(Pattern)
    else
      C.ReturnText(Color.SerializeAsCanvasColor);
end;

{ Anything that is neither a gradient nor a pattern is turned into a text, which may run a script (toString) and may
  throw. A pattern with pixels of another origin taints the canvas: nobody can read from it any more. }
procedure SetStyle(C: TCall; Kind: TPaintKind);
var
  Style: TCanvasStyle;
  Obj: TScriptWrappable;
  Text: UnicodeString;

  procedure TakeText;
  begin
    Text := ToUnicodeString(ToString(C.Value(0)));
  end;

begin
  Style := Default(TCanvasStyle);
  Obj := Unwrap(C.Value(0));
  if Obj is TCanvasGradient then
    Style.Gradient := TCanvasGradient(Obj)
  else if Obj is TCanvasPattern then
  begin
    Style.Pattern := TCanvasPattern(Obj);
    if not Style.Pattern.IsClean then
      This(C).Host.IsOriginClean := False;
  end
  else
  begin
    if not RunInRealm(C.Realm, TakeText) then
    begin
      C.ThrowValue(CaughtException);
      Exit;
    end;
    if not ParseCanvasColor(This(C), Text, Style.Color) then
      Exit;
  end;
  This(C).State.Styles[Kind] := Style;
end;

procedure GetFillStyle(C: TCall); begin GetStyle(C, kFillPaint); end;
procedure SetFillStyle(C: TCall); begin SetStyle(C, kFillPaint); end;
procedure GetStrokeStyle(C: TCall); begin GetStyle(C, kStrokePaint); end;
procedure SetStrokeStyle(C: TCall); begin SetStyle(C, kStrokePaint); end;

procedure GetShadowX(C: TCall); begin C.ReturnNumber(This(C).State.ShadowX); end;
procedure GetShadowY(C: TCall); begin C.ReturnNumber(This(C).State.ShadowY); end;
procedure GetShadowBlur(C: TCall); begin C.ReturnNumber(This(C).State.ShadowBlur); end;
procedure GetShadowColor(C: TCall); begin C.ReturnText(This(C).State.ShadowColor.SerializeAsCanvasColor); end;

function IsFiniteNumber(Value: Double): Boolean; inline;
begin
  Result := not IsNan(Value) and not IsInfinite(Value);
end;

procedure SetShadowX(C: TCall);
begin
  if IsFiniteNumber(C.Number(0)) then
    This(C).State.ShadowX := ClampToSingle(C.Number(0));
end;

procedure SetShadowY(C: TCall);
begin
  if IsFiniteNumber(C.Number(0)) then
    This(C).State.ShadowY := ClampToSingle(C.Number(0));
end;

procedure SetShadowBlur(C: TCall);
begin
  if IsFiniteNumber(C.Number(0)) and (C.Number(0) >= 0) then
    This(C).State.ShadowBlur := ClampToSingle(C.Number(0));
end;

procedure SetShadowColor(C: TCall);
var
  Color: TColor;
begin
  if ParseCanvasColor(This(C), C.Text(0), Color) then
    This(C).State.ShadowColor := Color;
end;

const
  kCaps: array[0..2] of UnicodeString = ('butt', 'round', 'square');
  kJoins: array[0..2] of UnicodeString = ('miter', 'round', 'bevel');

procedure GetLineWidth(C: TCall); begin C.ReturnNumber(This(C).State.LineWidth); end;
procedure GetMiterLimit(C: TCall); begin C.ReturnNumber(This(C).State.MiterLimit); end;
procedure GetDashOffset(C: TCall); begin C.ReturnNumber(This(C).State.DashOffset); end;
procedure GetLineCap(C: TCall); begin C.ReturnText(kCaps[This(C).State.Cap]); end;
procedure GetLineJoin(C: TCall); begin C.ReturnText(kJoins[This(C).State.Join]); end;

procedure SetLineWidth(C: TCall);
begin
  if IsFiniteNumber(C.Number(0)) and (C.Number(0) > 0) then
    This(C).State.LineWidth := ClampToSingle(C.Number(0));
end;

procedure SetMiterLimit(C: TCall);
begin
  if IsFiniteNumber(C.Number(0)) and (C.Number(0) > 0) then
    This(C).State.MiterLimit := ClampToSingle(C.Number(0));
end;

procedure SetDashOffset(C: TCall);
begin
  if IsFiniteNumber(C.Number(0)) then
    This(C).State.DashOffset := ClampToSingle(C.Number(0));
end;

procedure SetLineCap(C: TCall);
var
  I: LongInt;
begin
  for I := 0 to High(kCaps) do
    if kCaps[I] = C.Text(0) then
      This(C).State.Cap := I;
end;

procedure SetLineJoin(C: TCall);
var
  I: LongInt;
begin
  for I := 0 to High(kJoins) do
    if kJoins[I] = C.Text(0) then
      This(C).State.Join := I;
end;

{ An odd number of lengths is taken twice, so that lines and gaps alternate. One bad number, and nothing changes. }
procedure SetLineDash(C: TCall);
var
  Dash: array of Double;
  I, Count: LongInt;
begin
  Dash := nil;
  Count := Length(C.Args[0].Items);
  SetLength(Dash, Count);
  for I := 0 to Count - 1 do
  begin
    Dash[I] := C.Args[0].Items[I].Number;
    if not IsFiniteNumber(Dash[I]) or (Dash[I] < 0) then
      Exit;
  end;
  if Odd(Count) then
  begin
    SetLength(Dash, 2 * Count);
    for I := 0 to Count - 1 do
      Dash[Count + I] := Dash[I];
  end;
  This(C).State.Dash := Copy(Dash);
end;

procedure GetLineDash(C: TCall);
var
  A: TTagged;
  I: LongInt;
begin
  A := NewArray([]);
  C.ReturnValue(A);
  for I := 0 to High(This(C).State.Dash) do
    ArrayPush(A, NewNumber(This(C).State.Dash[I]));
end;

{ --- gradients and patterns --- }

function PointOf(X, Y: Double): TPointF;
begin
  Result := TPointF.Create(ClampToSingle(X), ClampToSingle(Y));
end;

procedure NewLinearGradient(C: TCall);
begin
  C.Return(TCanvasGradient.Create(TGradient.CreateLinear(PointOf(C.Number(0), C.Number(1)), PointOf(C.Number(2),
    C.Number(3)))));
end;

{ Between two circles. }
procedure NewRadialGradient(C: TCall);
begin
  if C.Number(2) < 0 then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The r0 provided is less than 0.')
  else if C.Number(5) < 0 then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The r1 provided is less than 0.')
  else
    C.Return(TCanvasGradient.Create(TGradient.CreateRadial(PointOf(C.Number(0), C.Number(1)),
      ClampToSingle(C.Number(2)), PointOf(C.Number(3), C.Number(4)), ClampToSingle(C.Number(5)))));
end;

procedure NewConicGradient(C: TCall);
begin
  { a quarter turn, as angles of a canvas do not begin at the top }
  C.Return(TCanvasGradient.Create(TGradient.CreateConic(PointOf(C.Number(1), C.Number(2)),
    ClampToSingle(RadToDeg(C.Number(0)) + 90), 0, 360)));
end;

{ A picture that repeats itself. null if the picture is not loaded yet, an exception if it is broken. }
procedure NewPattern(C: TCall);
var
  T: TRenderingContext2D;
  Source: TCanvasSource;
  RepeatsX, RepeatsY: Boolean;
begin
  T := This(C);
  C.ReturnNull;
  if not TakeCanvasSource(C, C.Obj(0), T.Host.Width, T.Host.Height, Source) then
    Exit;
  if not ParseRepetition(C.Text(1), RepeatsX, RepeatsY) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The provided type (''' + C.Text(1) +
      ''') is not one of ''repeat'', ''no-repeat'', ''repeat-x'', or ''repeat-y''.');
    Exit;
  end;
  case Source.State of
    kUndecodableSource:
      C.Throw(TDOMExceptionCode.kInvalidStateError, 'Source image is in the ''broken'' state.');
    kNormalSource, kInvalidSource:
      C.Return(TCanvasPattern.Create(Source.Image, RepeatsX, RepeatsY, Source.IsClean));
  end;
end;

{ --- shapes --- }

{ The four numbers of a rectangle. False if there is nothing to draw. Negative sizes go to the other side. }
function TakeRect(C: TCall; out R: TSkRect): Boolean;
var
  D: array[0..3] of Double;
  I: LongInt;
begin
  R := TSkRect.MakeEmpty;
  for I := 0 to 3 do
  begin
    D[I] := C.Number(I);
    if not IsFiniteNumber(D[I]) then
      Exit(False);
  end;
  Result := (D[2] <> 0) or (D[3] <> 0);
  if D[2] < 0 then
  begin
    D[0] := D[0] + D[2];
    D[2] := -D[2];
  end;
  if D[3] < 0 then
  begin
    D[1] := D[1] + D[3];
    D[3] := -D[3];
  end;
  R := TSkRect.MakeXYWH(ClampToSingle(D[0]), ClampToSingle(D[1]), ClampToSingle(D[2]), ClampToSingle(D[3]));
end;

{ Clears to nothing, or to black if the canvas is opaque. }
procedure ClearRect(C: TCall);
var
  T: TRenderingContext2D;
  R: TSkRect;
  Paint: TSkPaint;
begin
  T := This(C);
  if not TakeRect(C, R) or (T.Host.Canvas = nil) or not T.State.IsInvertible then
    Exit;
  Paint.AntiAlias := True;
  Paint.Color := TColor.FromRGB(0, 0, 0).ToSkColor4f;
  Paint.BlendMode := kSkBlendClear;
  if T.Host.IsOpaque then
    Paint.BlendMode := kSkBlendSrcOver;
  T.Host.DidDraw;
  T.Host.Canvas.DrawRect(R, Paint);
end;

procedure FillRect(C: TCall);
var
  R: TSkRect;

  procedure DrawIt(Recorder: TPaintRecorder; const Flags: TPaintFlags);
  begin
    Recorder.DrawRect(R, Flags);
  end;

begin
  if TakeRect(C, R) then
    This(C).Draw(DrawIt, R, kFillPaint, HasPattern(This(C).State, kFillPaint));
end;

procedure StrokeRect(C: TCall);
var
  R: TSkRect;

  procedure DrawIt(Recorder: TPaintRecorder; const Flags: TPaintFlags);
  var
    Line: TSkPathBuilder;
  begin
    if (R.Width > 0) <> (R.Height > 0) then
    begin
      { the sides without a length are left out }
      Line.MoveTo(R.Left, R.Top);
      Line.LineTo(R.Right, R.Bottom);
      Line.Close;
      Recorder.DrawPath(Line.Detach, Flags);
    end
    else
      Recorder.DrawRect(R, Flags);
  end;

begin
  if TakeRect(C, R) then
    This(C).Draw(DrawIt, Inflated(R, This(C).State), kStrokePaint, HasPattern(This(C).State, kStrokePaint));
end;

procedure BeginPath(C: TCall); begin This(C).Path.Reset; end;

{ fill(), stroke() and the like can take a Path2D as their first argument. Next is the number of the argument after it.
  }
function TakePath(C: TCall; out Next: LongInt): TSkPath;
begin
  Next := 0;
  if (C.Count > 0) and (C.Obj(0) is TPath2D) then
  begin
    Next := 1;
    Result := TPath2D(C.Obj(0)).Path.Snapshot;
  end
  else
    Result := This(C).Path.Snapshot;
end;

function IsEvenOdd(C: TCall; Index: LongInt): Boolean;
begin
  Result := C.Has(Index) and (C.Text(Index) = 'evenodd');
end;

{ "nonzero" or "evenodd" says what counts as inside where a path crosses itself. }
procedure FillPath(C: TCall);
var
  P: TSkPath;
  Next: LongInt;
begin
  P := TakePath(C, Next);
  P.FillType := kSkWinding;
  if IsEvenOdd(C, Next) then
    P.FillType := kSkEvenOdd;
  This(C).DrawPath(P, kFillPaint);
end;

procedure StrokePath(C: TCall);
var
  Next: LongInt;
begin
  This(C).DrawPath(TakePath(C, Next), kStrokePaint);
end;

{ From now on only what lies in the path is drawn. The edges are smooth on an element, and hard on an OffscreenCanvas,
  as in Chromium. }
procedure ClipPath(C: TCall);
var
  T: TRenderingContext2D;
  P: TSkPath;
  Next: LongInt;
begin
  T := This(C);
  if (T.Host.Canvas = nil) or not T.State.IsInvertible then
    Exit;
  P := TakePath(C, Next);
  P.FillType := kSkWinding;
  if IsEvenOdd(C, Next) then
    P.FillType := kSkEvenOdd;
  T.Host.Canvas.ClipPath(P, T.ElementOrNil <> nil);
end;

{ A point of the canvas in the coordinates of the path. False if the matrix cannot be turned around or if it is no
  point. }
function TakePoint(C: TCall; Index: LongInt; out P: TSkPoint): Boolean;
var
  Q: TPointF;
begin
  P := TSkPoint.Make(0, 0);
  Result := This(C).State.IsInvertible and IsFiniteNumber(C.Number(Index)) and IsFiniteNumber(C.Number(Index + 1))
    and (This(C).Host.Canvas <> nil);
  if not Result then
    Exit;
  Q := This(C).Matrix.Inverse.MapPoint(PointOf(C.Number(Index), C.Number(Index + 1)));
  P := TSkPoint.Make(Q.X, Q.Y);
end;

procedure IsPointInPath(C: TCall);
var
  Shape: TSkPath;
  Next: LongInt;
  P: TSkPoint;
begin
  Shape := TakePath(C, Next);
  C.ReturnFlag(TakePoint(C, Next, P) and PathContains(Shape, P, IsEvenOdd(C, Next + 2)));
end;

procedure IsPointInStroke(C: TCall);
var
  Shape: TSkPath;
  Next: LongInt;
  P: TSkPoint;
begin
  Shape := TakePath(C, Next);
  C.ReturnFlag(TakePoint(C, Next, P) and StrokeContains(Shape, P, This(C).State.Flags(kStrokePaint, kForegroundOnly,
    False).Paint, This(C).Matrix.ToSkMatrix));
end;

{ --- pictures --- }

{ Pictures have hard edges, except when they are turned or when they would be thinner than a pixel and vanish. }
function ShouldSmoothEdges(const M: TSkM44; const Dst: TSkRect): Boolean;
var
  Flat: TSkMatrix;
  Width, Height: Single;
begin
  Flat := M.AsM33;
  if (Flat.SkewX = 0) and (Flat.SkewY = 0) then
  begin
    Width := Flat.ScaleX;
    Height := Flat.ScaleY;
  end
  else if (Flat.ScaleX = 0) and (Flat.ScaleY = 0) then
  begin
    Width := Flat.SkewY;
    Height := Flat.SkewX;
  end
  else
    Exit(True);
  Result := (Dst.Width * Abs(Width) < 1) or (Dst.Height * Abs(Height) < 1);
end;

{ drawImage(image, x, y), with a size as well, or with a part of the picture and a place for that. }
procedure DrawImage(C: TCall);
var
  T: TRenderingContext2D;
  Source: TCanvasSource;
  Image: TPaintImage;
  Src, Dst: TSkRect;
  CTM: TSkM44;

  { A shadow or a filter for a picture works in pixels, so the matrix is taken back around it. }
  procedure DrawPixels(R: TPaintRecorder; const Flags: TPaintFlags);
  var
    Layer, Plain: TPaintFlags;
    Inverse: TSkM44;
    Bounds: TSkRect;
  begin
    Plain := Flags;
    Plain.Paint.AntiAlias := ShouldSmoothEdges(CTM, Dst);
    Plain.ImageFilter := nil;
    if Flags.ImageFilter <> nil then
    begin
      if not CTM.Invert(Inverse) then
        Exit;
      Bounds := CTM.AsM33.MapRect(Dst);
      if not Bounds.IsFinite then
        Exit;
      R.Save;
      R.Concat(Inverse);
      Layer := TPaintFlags.Make(TColor.FromRGB(0, 0, 0).ToSkColor4f);
      Layer.Paint.BlendMode := Flags.Paint.BlendMode;
      Layer.ImageFilter := Flags.ImageFilter;
      R.SaveLayer(@Bounds, Layer);
      R.Concat(CTM);
      Plain.Paint.BlendMode := kSkBlendSrcOver;
      R.DrawImageRect(Image, Src, Dst, Plain, False);
      R.Restore;
      R.Restore;
    end
    else
      R.DrawImageRect(Image, Src, Dst, Plain, False);
  end;

  { negative sizes go to the other side }
  procedure Straighten(var At, Size: Double);
  begin
    if Size < 0 then
    begin
      At := At + Size;
      Size := -Size;
    end;
  end;

var
  D: array[0..7] of Double;
  I, First, Count: LongInt;
  ScaleX, ScaleY, LeftX, TopY: Single;
begin
  T := This(C);
  if not TakeCanvasSource(C, C.Obj(0), T.Host.Width, T.Host.Height, Source) then
    Exit;
  { D has the part of the picture in 0 to 3, and in 4 to 7 the place where it goes. What the script does not say is
    filled in from the size of the picture. }
  Count := C.Count - 1;
  if Count >= 8 then
    Count := 8
  else if Count >= 4 then
    Count := 4
  else
    Count := 2;
  D[0] := 0;
  D[1] := 0;
  if Source.Image <> nil then
  begin
    D[2] := Source.Image.Pixmap.Width;
    D[3] := Source.Image.Pixmap.Height;
    D[6] := Source.Width;
    D[7] := Source.Height;
  end
  else
  begin
    D[2] := 1;
    D[3] := 1;
    D[6] := 1;
    D[7] := 1;
  end;
  First := 4;
  if Count = 8 then
    First := 0;
  for I := 0 to Count - 1 do
    D[First + I] := C.Number(1 + I);
  for I := 0 to 7 do
    if not IsFiniteNumber(D[I]) then
      Exit;
  if Source.State = kUndecodableSource then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The HTMLImageElement provided is in the ''broken'' state.');
  if (Source.State <> kNormalSource) or (T.Host.Canvas = nil) then
    Exit;
  Straighten(D[0], D[2]);
  Straighten(D[1], D[3]);
  Straighten(D[4], D[6]);
  Straighten(D[5], D[7]);
  if (D[2] = 0) or (D[3] = 0) or (D[6] = 0) or (D[7] = 0) then
    Exit;
  for I := 0 to 7 do
    D[I] := ClampToSingle(D[I]);
  Src := TSkRect.MakeXYWH(D[0], D[1], D[2], D[3]);
  Dst := TSkRect.MakeXYWH(D[4], D[5], D[6], D[7]);
  if (Src.Left < 0) or (Src.Top < 0) or (Src.Right > Source.Image.Pixmap.Width) or
    (Src.Bottom > Source.Image.Pixmap.Height) then
  begin
    { only what there is of it }
    ScaleX := D[6] / D[2];
    ScaleY := D[7] / D[3];
    LeftX := D[4] - D[0] * ScaleX;
    TopY := D[5] - D[1] * ScaleY;
    if not Src.Intersect(TSkRect.MakeWH(Source.Image.Pixmap.Width, Source.Image.Pixmap.Height)) or Src.IsEmpty then
      Exit;
    Dst := TSkRect.MakeXYWH(Src.Left * ScaleX + LeftX, Src.Top * ScaleY + TopY, Src.Width * ScaleX,
      Src.Height * ScaleY);
  end;
  { A picture of another origin: from now on nobody can read the canvas. }
  if not Source.IsClean then
    T.Host.IsOriginClean := False;
  CTM := T.Host.Canvas.CTM;
  Image := TPixelPaintImage.Create(Source.Image);
  T.Draw(DrawPixels, Dst, kImagePaint, not Source.IsOpaque);
  Image.Free;
end;

{ --- pixels --- }

{ createImageData: empty pixels of a size, or of the size of other ones. }
procedure NewPixels(C: TCall);
var
  Other: TImageData;
  Settings: PIdlValue;
begin
  if C.Obj(0) is TImageData then
  begin
    Other := TImageData(C.Obj(0));
    C.Return(NewImageData(C, Other.Width, Other.Height, nil, True));
    Exit;
  end;
  if (C.Int(0) = 0) or (C.Int(1) = 0) then
  begin
    if C.Int(0) = 0 then
      C.Throw(TDOMExceptionCode.kIndexSizeError, 'The source width is 0.')
    else
      C.Throw(TDOMExceptionCode.kIndexSizeError, 'The source height is 0.');
    Exit;
  end;
  Settings := nil;
  if C.Has(2) then
    Settings := C.Args[2];
  C.Return(NewImageData(C, Abs(C.Int(0)), Abs(C.Int(1)), Settings, True));
end;

function FitsInt(Value: Int64): Boolean; inline;
begin
  Result := (Value >= Low(LongInt)) and (Value <= High(LongInt));
end;

{ getImageData(x, y, width, height). Pixels outside of the canvas are transparent. A canvas with something of another
  origin on it cannot be read. }
procedure ReadPixels(C: TCall);
var
  T: TRenderingContext2D;
  X, Y, Width, Height: Int64;
  Settings: PIdlValue;
  Data: TImageData;
  R: TSkIRect;
begin
  T := This(C);
  X := C.Int(0);
  Y := C.Int(1);
  Width := C.Int(2);
  Height := C.Int(3);
  if not FitsInt(Width * Height) then
    C.ThrowRange('Out of memory at ImageData creation')
  else if not T.Host.IsOriginClean then
    C.Throw(TDOMExceptionCode.kSecurityError, 'The canvas has been tainted by cross-origin data.')
  else if Width = 0 then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The source width is 0.')
  else if Height = 0 then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The source height is 0.');
  if C.HasThrown then
    Exit;
  if Width < 0 then
  begin
    X := X + Width;
    Width := -Width;
  end;
  if Height < 0 then
  begin
    Y := Y + Height;
    Height := -Height;
  end;
  if not FitsInt(X) or not FitsInt(Y) or not FitsInt(X + Width) or not FitsInt(Y + Height) then
  begin
    C.ThrowRange('Out of memory at ImageData creation');
    Exit;
  end;
  Settings := nil;
  if C.Has(4) then
    Settings := C.Args[4];
  Data := NewImageData(C, Width, Height, Settings, True);
  if Data = nil then
    Exit;
  C.Return(Data);
  R := TSkIRect.MakeLTRB(X, Y, X + Width, Y + Height);
  if (T.Host.Pixels <> nil) and R.Intersect(TSkIRect.MakeWH(T.Host.Width, T.Host.Height)) then
    Data.ReadFrom(T.Host.Pixels^, R, R.Left - X, R.Top - Y);
end;

{ putImageData(data, x, y), or only a part of data. It writes the pixels as they are, without matrix, clip or alpha. All
  numbers are taken as wide ones, so that sums cannot overflow. }
procedure WritePixels(C: TCall);
var
  T: TRenderingContext2D;
  Data: TImageData;
  X, Y, DirtyX, DirtyY, Width, Height: Int64;
  R: TSkIRect;
  Bitmap: TSkBitmap;
  Row, Column: LongInt;
  Src, Dst: PSkPMColor;

  procedure Straighten(var At, Size: Int64);
  begin
    if Size >= 0 then
      Exit;
    if At < 0 then
    begin
      At := 0;
      Size := 0;
      Exit;
    end;
    At := At + Size;
    Size := -Size;
  end;

begin
  T := This(C);
  Data := TImageData(C.Obj(0));
  X := C.Int(1);
  Y := C.Int(2);
  DirtyX := 0;
  DirtyY := 0;
  Width := Data.Width;
  Height := Data.Height;
  if C.Has(3) then
  begin
    DirtyX := C.Int(3);
    DirtyY := C.Int(4);
    Width := C.Int(5);
    Height := C.Int(6);
  end;
  if not FitsInt(Width * Height) then
    Exit;
  if Data.IsDetached then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The source data has been detached.');
    Exit;
  end;
  if T.Host.Pixels = nil then
    Exit;
  Straighten(DirtyX, Width);
  Straighten(DirtyY, Height);
  { all in places of Data }
  Width := Min(DirtyX + Width, Min(Int64(Data.Width), T.Host.Width - X));
  Height := Min(DirtyY + Height, Min(Int64(Data.Height), T.Host.Height - Y));
  DirtyX := Max(DirtyX, Max(0, -X));
  DirtyY := Max(DirtyY, Max(0, -Y));
  if (Width <= DirtyX) or (Height <= DirtyY) then
    Exit;
  R := TSkIRect.MakeLTRB(DirtyX, DirtyY, Width, Height);
  Bitmap := Data.Premultiplied;
  T.Host.DidDraw;
  for Row := R.Top to R.Bottom - 1 do
  begin
    Src := Bitmap.Pixmap.Addr32(R.Left, Row);
    Dst := T.Host.Pixels.Addr32(R.Left + X, Row + Y);
    if not T.Host.IsOpaque then
      Move(Src^, Dst^, R.Width * SizeOf(TSkPMColor))
    else
      for Column := 0 to R.Width - 1 do
        Dst[Column] := Src[Column] or $FF000000;
  end;
end;

{ --- the rest --- }

{ A context on a graphics card can be lost; this one never is. }
procedure IsLost(C: TCall); begin C.ReturnFlag(False); end;
procedure GetCanvas(C: TCall); begin C.Return(This(C).Host.Owner); end;

{ drawFocusIfNeeded: a ring around a path, if an element within the canvas has the focus. }
procedure DrawFocus(C: TCall);
const
  kWidth = 5;
var
  T: TRenderingContext2D;
  E: TElement;
  P: TSkPath;
  Next: LongInt;
  Paint: TSkPaint;
begin
  T := This(C);
  P := TakePath(C, Next);
  E := TElement(C.Obj(Next));
  if not T.State.IsInvertible or P.IsEmpty or not E.IsDescendantOf(T.ElementOrNil) or (T.Host.Canvas = nil) or
    (E.GetDocument.FocusedElement <> E) then
    Exit;
  Paint.AntiAlias := True;
  Paint.Style := kSkStroke;
  Paint.StrokeWidth := kWidth;
  Paint.StrokeJoin := kSkRoundJoin;
  Paint.Color := TColor.FromRGB(16, 16, 16).ToSkColor4f;
  T.Host.DidDraw;
  T.Host.Canvas.DrawPath(P, Paint);
end;

{ What getContext was told, as an object. }
procedure GetAttributes(C: TCall);
var
  Obj, Tone: TTagged;
begin
  Obj := NewObject;
  C.ReturnValue(Obj);
  SetField(Obj, 'alpha', ToBoolean_(not This(C).Host.IsOpaque));
  SetField(Obj, 'colorSpace', NewText(kColorSpaceNames[This(C).ColorSpace]));
  if This(C).IsFloat then
    SetField(Obj, 'colorType', NewText('float16'))
  else
    SetField(Obj, 'colorType', NewText('unorm8'));
  SetField(Obj, 'desynchronized', ToBoolean_(This(C).IsDesynchronized));
  Tone := NewObject;
  SetField(Tone, 'mode', NewText('standard'));
  SetField(Obj, 'toneMapping', Tone);
  SetField(Obj, 'willReadFrequently', ToBoolean_(This(C).ReadsOften));
end;

{ Settings is the second argument of getContext. }
function NewContext(Host: TCanvasHost; Settings: PIdlValue): TScriptWrappable;
var
  T: TRenderingContext2D;
begin
  Host.IsOpaque := (Settings.Field('alpha') <> nil) and not Settings.FieldFlag('alpha');
  T := TRenderingContext2D.Create(Host);
  T.IsDesynchronized := Settings.FieldFlag('desynchronized');
  T.IsFloat := Settings.FieldText('colorType') = 'float16';
  T.ReadsOften := (Settings.FieldText('willReadFrequently') = 'true') or Settings.FieldFlag('willReadFrequently');
  if Settings.Field('colorSpace') <> nil then
    T.ColorSpace := ColorSpaceOfName(Settings.FieldText('colorSpace'));
  Result := T;
end;

procedure RegisterContext2D;
begin
  RegisterContextKind('2d', NewContext);
  Method(Canvas2DRecorderContext_save, SaveState);
  Method(Canvas2DRecorderContext_restore, RestoreState);
  Method(Canvas2DRecorderContext_reset, ResetAll);
  Method(Canvas2DRecorderContext_scale, ScaleBy);
  Method(Canvas2DRecorderContext_rotate, RotateBy);
  Method(Canvas2DRecorderContext_translate, TranslateBy);
  Method(Canvas2DRecorderContext_transform, TransformBy);
  Method(Canvas2DRecorderContext_setTransform, SetTransformTo);
  Method(Canvas2DRecorderContext_getTransform, GetTransform);
  Method(Canvas2DRecorderContext_resetTransform, ResetMatrix);
  Attribute(Canvas2DRecorderContext_globalAlpha, GetAlpha, SetAlpha);
  Attribute(Canvas2DRecorderContext_globalCompositeOperation, GetComposite, SetComposite);
  Attribute(Canvas2DRecorderContext_filter, GetFilter, SetFilter);
  Attribute(Canvas2DRecorderContext_imageSmoothingEnabled, GetSmoothing, SetSmoothing);
  Attribute(Canvas2DRecorderContext_imageSmoothingQuality, GetSmoothingQuality, SetSmoothingQuality);
  Attribute(Canvas2DRecorderContext_fillStyle, GetFillStyle, SetFillStyle);
  Attribute(Canvas2DRecorderContext_strokeStyle, GetStrokeStyle, SetStrokeStyle);
  Method(Canvas2DRecorderContext_createLinearGradient, NewLinearGradient);
  Method(Canvas2DRecorderContext_createRadialGradient, NewRadialGradient);
  Method(Canvas2DRecorderContext_createConicGradient, NewConicGradient);
  Method(Canvas2DRecorderContext_createPattern, NewPattern);
  Attribute(Canvas2DRecorderContext_shadowOffsetX, GetShadowX, SetShadowX);
  Attribute(Canvas2DRecorderContext_shadowOffsetY, GetShadowY, SetShadowY);
  Attribute(Canvas2DRecorderContext_shadowBlur, GetShadowBlur, SetShadowBlur);
  Attribute(Canvas2DRecorderContext_shadowColor, GetShadowColor, SetShadowColor);
  Method(Canvas2DRecorderContext_clearRect, ClearRect);
  Method(Canvas2DRecorderContext_fillRect, FillRect);
  Method(Canvas2DRecorderContext_strokeRect, StrokeRect);
  Method(Canvas2DRecorderContext_beginPath, BeginPath);
  Method(Canvas2DRecorderContext_fill, FillPath);
  Method(Canvas2DRecorderContext_stroke, StrokePath);
  Method(Canvas2DRecorderContext_clip, ClipPath);
  Method(Canvas2DRecorderContext_isPointInPath, IsPointInPath);
  Method(Canvas2DRecorderContext_isPointInStroke, IsPointInStroke);
  Method(Canvas2DRecorderContext_drawImage, DrawImage);
  Attribute(Canvas2DRecorderContext_lineWidth, GetLineWidth, SetLineWidth);
  Attribute(Canvas2DRecorderContext_lineCap, GetLineCap, SetLineCap);
  Attribute(Canvas2DRecorderContext_lineJoin, GetLineJoin, SetLineJoin);
  Attribute(Canvas2DRecorderContext_miterLimit, GetMiterLimit, SetMiterLimit);
  Attribute(Canvas2DRecorderContext_lineDashOffset, GetDashOffset, SetDashOffset);
  Method(Canvas2DRecorderContext_setLineDash, SetLineDash);
  Method(Canvas2DRecorderContext_getLineDash, GetLineDash);
  Method(BaseRenderingContext2D_isContextLost, IsLost);
  Method(BaseRenderingContext2D_fillText, FillText);
  Method(BaseRenderingContext2D_strokeText, StrokeText);
  Method(BaseRenderingContext2D_measureText, MeasureText);
  Method(BaseRenderingContext2D_createImageData, NewPixels);
  Method(BaseRenderingContext2D_getImageData, ReadPixels);
  Method(BaseRenderingContext2D_putImageData, WritePixels);
  Attribute(BaseRenderingContext2D_lang, GetLang, SetLang);
  Attribute(BaseRenderingContext2D_font, GetFont, SetFont);
  Attribute(BaseRenderingContext2D_textAlign, GetAlign, SetAlign);
  Attribute(BaseRenderingContext2D_textBaseline, GetBaseline, SetBaseline);
  Attribute(BaseRenderingContext2D_direction, GetDirection, SetDirection);
  Attribute(BaseRenderingContext2D_fontKerning, GetKerning, SetKerning);
  Attribute(BaseRenderingContext2D_fontStretch, GetStretch, SetStretch);
  Attribute(BaseRenderingContext2D_fontVariantCaps, GetCaps, SetCaps);
  Attribute(BaseRenderingContext2D_textRendering, GetRendering, SetRendering);
  Attribute(BaseRenderingContext2D_letterSpacing, GetLetterSpacing, SetLetterSpacing);
  Attribute(BaseRenderingContext2D_wordSpacing, GetWordSpacing, SetWordSpacing);
  Getter(CanvasRenderingContext2D_canvas, GetCanvas);
  Method(CanvasRenderingContext2D_drawFocusIfNeeded, DrawFocus);
  Method(CanvasRenderingContext2D_getContextAttributes, GetAttributes);
  Getter(OffscreenCanvasRenderingContext2D_canvas, GetCanvas);
  Method(OffscreenCanvasRenderingContext2D_getContextAttributes, GetAttributes);
end;

end.
