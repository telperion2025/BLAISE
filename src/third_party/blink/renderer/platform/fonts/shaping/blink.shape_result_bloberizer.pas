{ blink.shape_result_bloberizer - the letters of shaped text, as they are given to be drawn. After Chromium 150's
  third_party/blink/renderer/platform/fonts/shaping/shape_result_bloberizer.cc and platform/fonts/font.cc.
  Copyright (C) 1999 Lars Knoll; 1999 Antti Koivisto; 2000 Dirk Mueller; 2003, 2006, 2010, 2011 Apple Inc.; the
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is
  different here:
  - Every letter has a place across and down, also in text where all are on one line.
  - Not here: the text that goes with the letters, which only a printer asks for. }
unit blink.shape_result_bloberizer;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  gfx.geometry, blink.shape_result, cc.paint_op_buffer;

type
  { letters that are turned in the same way }
  TTextBlob = record
    Rotation: TCanvasRotationInVertical;
    Runs: TGlyphRuns;
  end;
  TTextBlobs = array of TTextBlob;

  TTextIntercept = record
    Start, End_: Single;
  end;
  TTextIntercepts = array of TTextIntercept;

{ SkipsCJK: without such letters, and others below which a line is not broken off. Text is what was shaped }
function TextBlobsOf(Shape: TShapeResultBase; SkipsCJK: Boolean = False; const Text: UnicodeString = ''): TTextBlobs;
{ X and Y: where the first letter stands }
procedure DrawTextBlobs(Context: TPaintRecorder; const Blobs: TTextBlobs; X, Y: Single; const Flags: TPaintFlags);
{ where letters are in a band from Top to Bottom, which are counted from the baseline downwards }
function InterceptsOf(const Blobs: TTextBlobs; Top, Bottom: Single): TTextIntercepts;

implementation

uses
  blink.character, blink.font_description, blink.font_metrics, blink.simple_font_data, skia.matrix, skia.rect,
  skia.strike;

{ one character may be two units; the place can be that of the second }
function CodePointAt(const Text: UnicodeString; Index: LongInt): LongInt;
begin
  { Index counts from 0 }
  Result := Ord(Text[Index + 1]);
  if (Result and $FC00 = $D800) and (Index + 2 <= System.Length(Text)) and
    (Ord(Text[Index + 2]) and $FC00 = $DC00) then
    Result := (Result - $D800) shl 10 + Ord(Text[Index + 2]) - $DC00 + $10000
  else if (Result and $FC00 = $DC00) and (Index > 0) and (Ord(Text[Index]) and $FC00 = $D800) then
    Result := (Ord(Text[Index]) - $D800) shl 10 + Result - $DC00 + $10000;
end;

{ collects neighbouring glyphs of one font into runs, and runs that are turned alike into blobs }
function TextBlobsOf(Shape: TShapeResultBase; SkipsCJK: Boolean; const Text: UnicodeString): TTextBlobs;
var
  Font: TSimpleFontData;
  Rotation: TCanvasRotationInVertical;
  { of the run that is being made }
  Run: TGlyphRun;
  Count: LongInt;
  BaselineOffset: Single;
  Blobs: TTextBlobs;

  { the run is complete and goes into the last blob, or into a new one }
  procedure EndRun;
  var
    Last: LongInt;
  begin
    if Count = 0 then
      Exit;
    { the lists were made longer than needed }
    SetLength(Run.Glyphs, Count);
    SetLength(Run.Positions, Count);
    Last := High(Blobs);
    if (Last < 0) or (Blobs[Last].Rotation <> Rotation) then
    begin
      Inc(Last);
      SetLength(Blobs, Last + 1);
      Blobs[Last].Rotation := Rotation;
    end;
    Insert(Run, Blobs[Last].Runs, System.Length(Blobs[Last].Runs));
    Run := Default(TGlyphRun);
    Count := 0;
  end;

  { called for each glyph with its place }
  procedure Add(CharacterIndex: LongInt; Glyph: TGlyph; const Offset: TGlyphOffset; TotalAdvance: Single;
    IsHorizontal: Boolean; ARotation: TCanvasRotationInVertical; FontData: TSimpleFontData);
  var
    X, Y: Single;
  begin
    { the line below the text goes through these, so nobody asks where they are }
    if SkipsCJK and not CanTextDecorationSkipInk(CodePointAt(Text, CharacterIndex)) then
      Exit;
    { another font or another turn needs a run of its own }
    if (FontData <> Font) or (ARotation <> Rotation) then
    begin
      EndRun;
      Font := FontData;
      Rotation := ARotation;
      BaselineOffset := 0;
      { upright letters hang from their middle, not from the baseline }
      if IsCanvasRotationInVerticalUpright(Rotation) then
        BaselineOffset := FontData.FontMetrics.FloatAscent - FontData.FontMetrics.FloatAscentTo(kCentralBaseline);
    end;
    if Count = 0 then
      Run.Font := FontData.PlatformData.CreateSkFont;
    if Count = System.Length(Run.Glyphs) then
    begin
      { room for twice as many }
      SetLength(Run.Glyphs, 2 * Count + 16);
      SetLength(Run.Positions, 2 * Count + 16);
    end;
    X := Offset.X;
    Y := Offset.Y;
    { the widths before it go along the line }
    if IsHorizontal then
      X := TotalAdvance + X
    else
      Y := TotalAdvance + Y;
    Run.Glyphs[Count] := Glyph;
    Run.Positions[Count] := TSkPoint.Make(X + BaselineOffset, Y);
    Inc(Count);
  end;

begin
  Blobs := nil;
  Font := nil;
  Rotation := kRegularRotation;
  Run := Default(TGlyphRun);
  Count := 0;
  BaselineOffset := 0;
  { from 0, as the place of the text itself is only known when it is drawn }
  Shape.ForEachGlyph(0, Add);
  EndRun;
  Result := Blobs;
end;

{ leaning by 15 degrees, with X and Y staying where they are }
function SlantAcross(X, Y: Single): TSkMatrix;
const
  kSlant: Single = 0.2679491924311227;
begin
  Result := TSkMatrix.MakeAll(1, kSlant, -kSlant * Y, 0, 1, 0, 0, 0, 1);
end;

function SlantDown(X, Y: Single): TSkMatrix;
const
  kSlant: Single = -0.2679491924311227;
begin
  Result := TSkMatrix.MakeAll(1, 0, 0, kSlant, 1, -kSlant * X, 0, 0, 1);
end;

{ each blob is drawn with the canvas turned as its letters need it }
procedure DrawTextBlobs(Context: TPaintRecorder; const Blobs: TTextBlobs; X, Y: Single; const Flags: TPaintFlags);
var
  I: LongInt;
  M: TSkMatrix;
begin
  for I := 0 to High(Blobs) do
  begin
    if Blobs[I].Rotation <> kRegularRotation then
    begin
      Context.Save;
      if Blobs[I].Rotation = kObliqueRotation then
        M := SlantAcross(X, Y)
      else
        { a quarter turn back, around the beginning of the text }
        M := TSkMatrix.SinCos(-1, 0, TSkPoint.Make(X, Y));
      if Blobs[I].Rotation = kRotateCanvasUprightOblique then
        { the slant is done before the turn }
        M.PreConcat(SlantDown(X, Y));
      Context.Concat(M);
    end;
    Context.DrawText(Blobs[I].Runs, X, Y, Flags);
    if Blobs[I].Rotation <> kRegularRotation then
      Context.Restore;
  end;
end;

function InterceptsOf(const Blobs: TTextBlobs; Top, Bottom: Single): TTextIntercepts;
var
  I, J, K, Count: LongInt;
  Run: ^TGlyphRun;
begin
  Result := nil;
  Count := 0;
  for I := 0 to High(Blobs) do
  begin
    { the line is beside them, not through them }
    if IsCanvasRotationInVerticalUpright(Blobs[I].Rotation) then
      Continue;
    for J := 0 to High(Blobs[I].Runs) do
    begin
      Run := @Blobs[I].Runs[J];
      { at most one for each glyph }
      SetLength(Result, Count + System.Length(Run.Glyphs));
      for K := 0 to High(Run.Glyphs) do
        { only letters that reach into the band give one }
        if SkGlyphIntercept(Run.Font, Run.Glyphs[K], Run.Positions[K], Top, Bottom, Result[Count].Start,
          Result[Count].End_) then
          Inc(Count);
    end;
  end;
  SetLength(Result, Count);
end;

end.
