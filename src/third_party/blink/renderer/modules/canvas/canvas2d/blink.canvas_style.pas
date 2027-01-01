{ blink.canvas_style - what lines and areas of a canvas are drawn with: a colour, a gradient or a pattern. After
  modules/canvas/canvas2d/canvas_style.*, canvas_gradient.*, canvas_pattern.*, their .idl files and
  v8_canvas_style.* of Blink, Chromium 150.0.7871.323. Copyright (C) 2006, 2007, 2008 Apple Inc. and others, see
  licences/blink-apple.txt. Pascal version copyright (c) 2026 Andrew Christison.
  What is different here: nothing that matters. }
unit blink.canvas_style;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.image, skia.matrix, blink.color, blink.gradient, blink.heap, blink.script_wrappable, cc.paint_image,
  cc.paint_op_buffer;

type
  TCanvasGradient = class(TScriptWrappable)
  public
    Gradient: TGradient;
    { it is freed with this }
    constructor Create(AGradient: TGradient);
    destructor Destroy; override;
    function IdlInterface: LongInt; override;
  end;

  TCanvasPattern = class(TScriptWrappable)
  private
    FImage: TPaintImage;
  public
    RepeatsX, RepeatsY, IsClean: Boolean;
    Matrix: TSkMatrix;
    constructor Create(const Image: ISkImage; ARepeatsX, ARepeatsY, AIsClean: Boolean);
    destructor Destroy; override;
    function IdlInterface: LongInt; override;
  end;

  TCanvasStyle = record
    Color: TColor;
    { if one is there it counts }
    Gradient: TCanvasGradient;
    Pattern: TCanvasPattern;
    procedure Trace(Visitor: TVisitor);
    { Alpha is that of the canvas }
    procedure Apply(var Flags: TPaintFlags; Alpha: Single);
  end;

{ False if Text is none }
function ParseRepetition(const Text: UnicodeString; out RepeatsX, RepeatsY: Boolean): Boolean;

procedure RegisterCanvasStyles;

implementation

uses
  skia.color, skia.shader, blink.css_value_text, blink.dom_geometry, blink.idl, blink.string_functions,
  blink.reflection, blink.v8_binding;

{ Gradients of a canvas follow another rule than those of CSS: one without any length is not drawn at all. }
constructor TCanvasGradient.Create(AGradient: TGradient);
begin
  inherited Create;
  Gradient := AGradient;
  Gradient.DisallowsDegenerate := True;
end;

destructor TCanvasGradient.Destroy;
begin
  Gradient.Free;
  inherited Destroy;
end;

function TCanvasGradient.IdlInterface: LongInt;
begin
  Result := iCanvasGradient;
end;

{ Image is nil if the picture was empty; then nothing is drawn with the pattern. IsClean tells whether it is from this
  site, since whoever draws with it makes the canvas unclean as well. }
constructor TCanvasPattern.Create(const Image: ISkImage; ARepeatsX, ARepeatsY, AIsClean: Boolean);
begin
  inherited Create;
  if Image <> nil then
    FImage := TPixelPaintImage.Create(Image);
  RepeatsX := ARepeatsX;
  RepeatsY := ARepeatsY;
  IsClean := AIsClean;
  Matrix := TSkMatrix.Identity;
end;

destructor TCanvasPattern.Destroy;
begin
  FImage.Free;
  inherited Destroy;
end;

function TCanvasPattern.IdlInterface: LongInt;
begin
  Result := iCanvasPattern;
end;

{ Gradient and pattern are objects of the heap. A record is not traced by itself, so whoever holds one calls this. }
procedure TCanvasStyle.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Gradient);
  Visitor.Trace(Pattern);
end;

{ Puts fillStyle or strokeStyle, together with globalAlpha, into what the painter wants to know. }
procedure TCanvasStyle.Apply(var Flags: TPaintFlags; Alpha: Single);
const
  { Where a pattern does not repeat, there is nothing around it (decal), rather than its edge drawn on and on. }
  kTiles: array[Boolean] of TSkTileMode = (kSkTileDecal, kSkTileRepeat);
var
  C: TSkColor4f;
  Shader: ISkShader;
begin
  Flags.Shader := nil;
  Flags.Paint.Dither := False;
  { With a shader only the alpha of the color counts, so black with this alpha is right for gradients and patterns. }
  C := Default(TSkColor4f);
  C.A := Alpha;
  if Gradient <> nil then
  begin
    Shader := Gradient.Gradient.CreateShader(TSkMatrix.Identity);
    { nothing is drawn with one that has no room }
    if Shader = nil then
      C.A := 0
    else
    begin
      Flags.Shader := MakePaintShader(Shader);
      Flags.Paint.Dither := True;
    end;
  end
  else if Pattern <> nil then
  begin
    if (Pattern.FImage = nil) or not Pattern.Matrix.IsFinite then
      C.A := 0
    else
      Flags.Shader := MakeImagePaintShader(Pattern.FImage, kTiles[Pattern.RepeatsX], kTiles[Pattern.RepeatsY],
        Pattern.Matrix);
  end
  else
  begin
    C := Color.ToSkColor4f;
    C.A := C.A * Alpha;
  end;
  Flags.Paint.Color := C;
end;

{ The second argument of createPattern(). An empty text means "repeat". }
function ParseRepetition(const Text: UnicodeString; out RepeatsX, RepeatsY: Boolean): Boolean;
begin
  RepeatsX := (Text = '') or (Text = 'repeat') or (Text = 'repeat-x');
  RepeatsY := (Text = '') or (Text = 'repeat') or (Text = 'repeat-y');
  Result := RepeatsX or RepeatsY or (Text = 'no-repeat');
end;

{ addColorStop(place, color). The words of the errors are those of Chromium, since pages show them to their developers.
  }
procedure AddColorStop(C: TCall);
var
  Color: TColor;
begin
  if not ((C.Number(0) >= 0) and (C.Number(0) <= 1)) then
  begin
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The provided value (' + NumberText(C.Number(0)) +
      ') is outside the range (0.0, 1.0).');
    Exit;
  end;
  { "currentcolor" is black here, as the canvas is not asked for its color. }
  if ParseColorText(StripLeadingAndTrailingHTMLSpaces(C.Text(1)), TColor.FromRGB(0, 0, 0), Color) then
    TCanvasGradient(C.This).Gradient.AddColorStop(C.Number(0), Color)
  else
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The value provided (''' + C.Text(1) +
      ''') could not be parsed as a color.');
end;

{ setTransform() of a pattern: of the matrix of 4 by 4 numbers only the 6 that matter in the plane are taken. }
procedure SetPatternMatrix(C: TCall);
var
  M: TDOMMatrix;
begin
  M := MatrixOf(C, C.Args[0]);
  if M <> nil then
    TCanvasPattern(C.This).Matrix := TSkMatrix.MakeAll(M.Matrix.RC[0, 0], M.Matrix.RC[0, 1], M.Matrix.RC[0, 3],
      M.Matrix.RC[1, 0], M.Matrix.RC[1, 1], M.Matrix.RC[1, 3], 0, 0, 1);
end;

procedure RegisterCanvasStyles;
begin
  Method(CanvasGradient_addColorStop, AddColorStop);
  Method(CanvasPattern_setTransform, SetPatternMatrix);
end;

end.
