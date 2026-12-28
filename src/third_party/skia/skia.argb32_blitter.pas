{ skia.argb32_blitter - draws pixels in one colour, or in the colours that something else
  gives for each place, over what is there. All with whole numbers. After
  src/core/SkBlitter_ARGB32.cpp and src/opts/SkBlitMask_opts.h of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project; 2017 Google Inc. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see licences/skia.txt.

  What is different here:
  - no masks with a value for each of red, green and blue: letters are not drawn so;
  - what gives the colours is a class to be derived from, and belongs to the blitter. }
unit skia.argb32_blitter;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses skia.rect, skia.color, skia.pixmap, skia.blitter, skia.shader;

{ colours are kept multiplied with their alpha }
type
  { draws one colour. This is for one that shines through; the others know shorter ways, and
    round in their own way }
  TSkARGB32Blitter = class(TSkBlitter)
  protected
    FDevice: TSkPixmap;
    FColor: TSkColor;
    FPMColor: TSkPMColor;
    { one pixel that is covered by AA of 255 }
    function MaskPixel(Dst: TSkPMColor; AA: LongWord): TSkPMColor; virtual;
  public
    constructor Create(const Device: TSkPixmap; Color: TSkColor);
    { rows, columns, rectangles and masks of one colour }
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
    procedure BlitAntiH2(X, Y: LongInt; A0, A1: Byte); override;
    procedure BlitAntiV2(X, Y: LongInt; A0, A1: Byte); override;
  end;

  { for a colour that hides what is there }
  TSkARGB32OpaqueBlitter = class(TSkARGB32Blitter)
  protected
    function MaskPixel(Dst: TSkPMColor; AA: LongWord): TSkPMColor; override;
  public
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitAntiH2(X, Y: LongInt; A0, A1: Byte); override;
    procedure BlitAntiV2(X, Y: LongInt; A0, A1: Byte); override;
  end;

  { black needs no multiplications for the colour }
  TSkARGB32BlackBlitter = class(TSkARGB32OpaqueBlitter)
  protected
    function MaskPixel(Dst: TSkPMColor; AA: LongWord): TSkPMColor; override;
  public
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitAntiH2(X, Y: LongInt; A0, A1: Byte); override;
    procedure BlitAntiV2(X, Y: LongInt; A0, A1: Byte); override;
  end;

  { the colours come from a shader, such as a picture }
  TSkARGB32ShaderBlitter = class(TSkBlitter)
  private
    FDevice: TSkPixmap;
    FContext: TSkShaderContext;
    FSpan: array of TSkPMColor;
    { how a row of colours is put on another, and the same for one that is covered in
      part }
    FRow, FRowBlend: TSkBlitRowProc;
  public
    { Context is freed with it }
    constructor Create(const Device: TSkPixmap; Context: TSkShaderContext);
    destructor Destroy; override;
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

{ whichever of the three fits }
function SkCreateColorBlitter(const Device: TSkPixmap; Color: TSkColor): TSkBlitter;

implementation

{ the simpler the colour is, the faster it can be drawn }
function SkCreateColorBlitter(const Device: TSkPixmap; Color: TSkColor): TSkBlitter;
begin
  if Color = $FF000000 then
    Result := TSkARGB32BlackBlitter.Create(Device, Color)
  else if Color shr 24 = 255 then
    Result := TSkARGB32OpaqueBlitter.Create(Device, Color)
  else
    Result := TSkARGB32Blitter.Create(Device, Color);
end;

{ rows may be longer than what is seen of them }
function NextRow(P: PSkPMColor; RowBytes: LongInt): PSkPMColor; inline;
begin
  Result := PSkPMColor(PByte(P) + RowBytes);
end;

{ four sums, each in its byte; what goes over is lost }
function AddBytes(A, B: LongWord): LongWord; inline;
begin
  Result := (A and $00FF00FF + B and $00FF00FF) and $00FF00FF
    or (A and $FF00FF00 + B and $FF00FF00) and $FF00FF00;
end;

{ ---- one colour that shines through ------------------------------------------------ }

{ multiplied by alpha once, and not for each pixel }
constructor TSkARGB32Blitter.Create(const Device: TSkPixmap; Color: TSkColor);
begin
  inherited Create;
  FDevice := Device;
  FColor := Color;
  FPMColor := SkPreMultiplyColor(Color);
end;

procedure TSkARGB32Blitter.BlitH(X, Y, Width: LongInt);
begin
  SkBlitRowColor32(FDevice.Addr32(X, Y), Width, FPMColor);
end;

{ each run has its own coverage }
procedure TSkARGB32Blitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Device: PSkPMColor;
  Count: LongInt;
begin
  { a colour that cannot be seen }
  if FColor shr 24 = 0 then
    Exit;
  Device := FDevice.Addr32(X, Y);
  Count := Runs^;
  while Count > 0 do
  begin
    if Alpha^ <> 0 then
      { what is covered in part is drawn with a colour that much weaker }
      SkBlitRowColor32(Device, Count, SkAlphaMulQ(FPMColor, Alpha^ + 1));
    Inc(Runs, Count);
    Inc(Alpha, Count);
    Inc(Device, Count);
    Count := Runs^;
  end;
end;

{ two pixels beside each other, as thin lines need them }
procedure TSkARGB32Blitter.BlitAntiH2(X, Y: LongInt; A0, A1: Byte);
var
  Device: PSkPMColor;
begin
  Device := FDevice.Addr32(X, Y);
  Device[0] := SkBlendARGB32(FPMColor, Device[0], A0);
  Device[1] := SkBlendARGB32(FPMColor, Device[1], A1);
end;

{ two pixels below each other }
procedure TSkARGB32Blitter.BlitAntiV2(X, Y: LongInt; A0, A1: Byte);
var
  Device: PSkPMColor;
begin
  Device := FDevice.Addr32(X, Y);
  Device^ := SkBlendARGB32(FPMColor, Device^, A0);
  Device := NextRow(Device, FDevice.RowBytes);
  Device^ := SkBlendARGB32(FPMColor, Device^, A1);
end;

{ one column with the same coverage everywhere }
procedure TSkARGB32Blitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  Device: PSkPMColor;
  Color: TSkPMColor;
  Scale: LongWord;
  I: LongInt;
begin
  { nothing to be seen }
  if (Alpha = 0) or (FColor shr 24 = 0) then
    Exit;
  Color := FPMColor;
  if Alpha <> 255 then
    Color := SkAlphaMulQ(Color, Alpha + 1);
  { what is left of the colour that was there }
  Scale := 256 - Color shr 24;
  Device := FDevice.Addr32(X, Y);
  for I := 1 to Height do
  begin
    Device^ := Color + SkAlphaMulQ(Device^, Scale);
    Device := NextRow(Device, FDevice.RowBytes);
  end;
end;

{ a rectangle }
procedure TSkARGB32Blitter.BlitRect(X, Y, Width, Height: LongInt);
var
  I: LongInt;
begin
  for I := Y to Y + Height - 1 do
    SkBlitRowColor32(FDevice.Addr32(X, I), Width, FPMColor);
end;

{ for bits and bytes of masks }
function TSkARGB32Blitter.MaskPixel(Dst: TSkPMColor; AA: LongWord): TSkPMColor;
var
  Src: TSkPMColor;
begin
  { (x y + x) / 256: the mask is y, once with the colour as x and once with what is there }
  Src := SkApproxScale(FPMColor, AA);
  Result := AddBytes(Src, SkApproxScale(Dst, 255 - Src shr 24));
end;

{ the shape of a letter, for example }
procedure TSkARGB32Blitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
var
  X, Y, Bit: LongInt;
  Device: PSkPMColor;
  Src: PByte;
begin
  if FColor shr 24 = 0 then
    Exit;
  { line by line }
  for Y := Clip.Top to Clip.Bottom - 1 do
  begin
    Device := FDevice.Addr32(Clip.Left, Y);
    { bytes, bits or colours of its own }
    case Mask.Format of
      kSkMaskA8:
        begin
          Src := Mask.Addr8(Clip.Left, Y);
          for X := 0 to Clip.Width - 1 do
            { most of a letter's picture is empty }
            if Src[X] <> 0 then
              Device[X] := MaskPixel(Device[X], Src[X]);
        end;
      kSkMaskBW:
        begin
          Src := Mask.Row(Y);
          for X := 0 to Clip.Width - 1 do
          begin
            Bit := Clip.Left + X - Mask.Bounds.Left;
            { the first pixel of a byte is its highest bit }
            if Src[Bit shr 3] and ($80 shr (Bit and 7)) <> 0 then
              Device[X] := FPMColor + SkAlphaMulQ(Device[X], 256 - FColor shr 24);
          end;
        end;
      { a picture that has its colours, such as an emoji }
      kSkMaskARGB32:
        SkBlitRowFor(True, FColor shr 24 <> 255)(Device, Mask.Addr32(Clip.Left, Y), Clip.Width,
          FColor shr 24);
    end;
  end;
end;

{ ---- one opaque colour ------------------------------------------------------------- }

procedure TSkARGB32OpaqueBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Device: PSkPMColor;
  Count: LongInt;
begin
  Device := FDevice.Addr32(X, Y);
  Count := Runs^;
  while Count > 0 do
  begin
    { covered completely: only the colour is left }
    if Alpha^ = 255 then
      SkMemSet32(Device, FPMColor, Count)
    else if Alpha^ > 0 then
      SkBlitRowColor32(Device, Count, SkAlphaMulQ(FPMColor, Alpha^ + 1));
    Inc(Runs, Count);
    Inc(Alpha, Count);
    Inc(Device, Count);
    Count := Runs^;
  end;
end;

{ two pixels side by side }
procedure TSkARGB32OpaqueBlitter.BlitAntiH2(X, Y: LongInt; A0, A1: Byte);
var
  Device: PSkPMColor;
begin
  Device := FDevice.Addr32(X, Y);
  Device[0] := SkFastFourByteInterp(FPMColor, Device[0], A0);
  Device[1] := SkFastFourByteInterp(FPMColor, Device[1], A1);
end;

{ two pixels below each other }
procedure TSkARGB32OpaqueBlitter.BlitAntiV2(X, Y: LongInt; A0, A1: Byte);
var
  Device: PSkPMColor;
begin
  Device := FDevice.Addr32(X, Y);
  Device^ := SkFastFourByteInterp(FPMColor, Device^, A0);
  Device := NextRow(Device, FDevice.RowBytes);
  Device^ := SkFastFourByteInterp(FPMColor, Device^, A1);
end;

{ one colour and the rest of the other always give 255 together }
function TSkARGB32OpaqueBlitter.MaskPixel(Dst: TSkPMColor; AA: LongWord): TSkPMColor;
begin
  Result := AddBytes(SkApproxScale(FPMColor, AA), SkApproxScale(Dst, 255 - AA));
end;

{ ---- black ------------------------------------------------------------------------- }

{ only alpha has to be worked out }
procedure TSkARGB32BlackBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Device: PSkPMColor;
  Count, I: LongInt;
  AA: LongWord;
begin
  Device := FDevice.Addr32(X, Y);
  Count := Runs^;
  while Count > 0 do
  begin
    AA := Alpha^;
    if AA = 255 then
      SkMemSet32(Device, $FF000000, Count)
    { what was there gets darker by AA }
    else if AA > 0 then
      for I := 0 to Count - 1 do
        Device[I] := AA shl 24 + SkAlphaMulQ(Device[I], 256 - AA);
    Inc(Runs, Count);
    Inc(Alpha, Count);
    Inc(Device, Count);
    Count := Runs^;
  end;
end;

{ the edges of a smooth line, side by side }
procedure TSkARGB32BlackBlitter.BlitAntiH2(X, Y: LongInt; A0, A1: Byte);
var
  Device: PSkPMColor;
begin
  Device := FDevice.Addr32(X, Y);
  Device[0] := LongWord(A0) shl 24 + SkAlphaMulQ(Device[0], 256 - A0);
  Device[1] := LongWord(A1) shl 24 + SkAlphaMulQ(Device[1], 256 - A1);
end;

{ and one below the other }
procedure TSkARGB32BlackBlitter.BlitAntiV2(X, Y: LongInt; A0, A1: Byte);
var
  Device: PSkPMColor;
begin
  Device := FDevice.Addr32(X, Y);
  Device^ := LongWord(A0) shl 24 + SkAlphaMulQ(Device^, 256 - A0);
  Device := NextRow(Device, FDevice.RowBytes);
  Device^ := LongWord(A1) shl 24 + SkAlphaMulQ(Device^, 256 - A1);
end;

{ the mask itself is the alpha }
function TSkARGB32BlackBlitter.MaskPixel(Dst: TSkPMColor; AA: LongWord): TSkPMColor;
begin
  Result := AA shl 24 + SkApproxScale(Dst, 255 - AA);
end;

{ ---- many colours ------------------------------------------------------------------ }

{ what comes from the shader is put here first, unless it hides all that is there }
constructor TSkARGB32ShaderBlitter.Create(const Device: TSkPixmap; Context: TSkShaderContext);
begin
  inherited Create;
  FDevice := Device;
  FContext := Context;
  SetLength(FSpan, Device.Width);
  FRow := SkBlitRowFor(not Context.IsOpaque, False);
  FRowBlend := SkBlitRowFor(not Context.IsOpaque, True);
end;

destructor TSkARGB32ShaderBlitter.Destroy;
begin
  FContext.Free;
  inherited Destroy;
end;

{ an opaque row can be made right in the picture }
procedure TSkARGB32ShaderBlitter.BlitH(X, Y, Width: LongInt);
begin
  if FContext.IsOpaque then
    FContext.ShadeSpan(X, Y, FDevice.Addr32(X, Y), Width)
  else
  begin
    FContext.ShadeSpan(X, Y, @FSpan[0], Width);
    FRow(FDevice.Addr32(X, Y), @FSpan[0], Width, 255);
  end;
end;

{ each row by itself, as the shader wants it }
procedure TSkARGB32ShaderBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  I: LongInt;
begin
  for I := Y to Y + Height - 1 do
    BlitH(X, I, Width);
end;

{ runs that are covered in part go through the mixing row }
procedure TSkARGB32ShaderBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Count: LongInt;
begin
  Count := Runs^;
  while Count > 0 do
  begin
    if Alpha^ = 255 then
      BlitH(X, Y, Count)
    else if Alpha^ > 0 then
    begin
      { as many colours as are needed, and then mixed }
      FContext.ShadeSpan(X, Y, @FSpan[0], Count);
      FRowBlend(FDevice.Addr32(X, Y), @FSpan[0], Count, Alpha^);
    end;
    Inc(Runs, Count);
    Inc(Alpha, Count);
    Inc(X, Count);
    Count := Runs^;
  end;
end;

{ alpha as from 0 to 256 with one more. It rounds a channel for itself }
function FourByteInterp(Src, Dst: TSkPMColor; Weight: LongWord): TSkPMColor;
var
  Shift, S, D: LongInt;
begin
  Result := 0;
  { one channel after the other }
  Shift := 0;
  repeat
    S := Src shr Shift and 255;
    D := Dst shr Shift and 255;
    Result := Result or LongWord(Byte(D + Asr32((S - D) * LongInt(Weight + 1), 8))) shl Shift;
    Inc(Shift, 8);
  until Shift = 32;
end;

{ one column }
procedure TSkARGB32ShaderBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  I: LongInt;
  Device: PSkPMColor;
  Color: TSkPMColor;
begin
  { one pixel wide, but covered completely }
  if Alpha = 255 then
  begin
    BlitRect(X, Y, 1, Height);
    Exit;
  end;
  for I := Y to Y + Height - 1 do
  begin
    Device := FDevice.Addr32(X, I);
    { the shader is asked for each pixel by itself }
    FContext.ShadeSpan(X, I, @Color, 1);
    if FContext.IsOpaque then
      Device^ := FourByteInterp(Color, Device^, Alpha)
    else
      FRowBlend(Device, @Color, 1, Alpha);
  end;
end;

{ the colours first, and then as much of them as the mask says }
procedure TSkARGB32ShaderBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
var
  X, Y, Shift: LongInt;
  Device: PSkPMColor;
  Src: PByte;
  C, AA, S: LongWord;
begin
  { bits are drawn as rows }
  if Mask.Format <> kSkMaskA8 then
  begin
    inherited BlitMask(Mask, Clip);
    Exit;
  end;
  for Y := Clip.Top to Clip.Bottom - 1 do
  begin
    Device := FDevice.Addr32(Clip.Left, Y);
    Src := Mask.Addr8(Clip.Left, Y);
    { the colours of the whole row at once }
    FContext.ShadeSpan(Clip.Left, Y, @FSpan[0], Clip.Width);
    for X := 0 to Clip.Width - 1 do
    begin
      AA := Src[X];
      if FContext.IsOpaque then
      begin
        { here it is divided by 255 and rounded }
        C := 0;
        Shift := 0;
        repeat
          C := C or ((FSpan[X] shr Shift and 255) * AA + (Device[X] shr Shift and 255) * (255 - AA)
            + 127) div 255 shl Shift;
          Inc(Shift, 8);
        until Shift = 32;
        Device[X] := C;
      end
      else
      begin
        { colours that shine through: the mask first, then over what is there }
        S := SkApproxScale(FSpan[X], AA);
        Device[X] := AddBytes(S, SkApproxScale(Device[X], 255 - S shr 24));
      end;
    end;
  end;
end;

end.
