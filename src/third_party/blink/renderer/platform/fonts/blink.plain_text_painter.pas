{ blink.plain_text_painter - text on one line, without any element around it, as a canvas draws it. After Chromium 150's
  third_party/blink/renderer/platform/fonts/plain_text_painter.* and plain_text_node.*. Copyright 2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. What is different here:
  - A piece of one direction is shaped whole, not word by word, and nothing is kept for the next time. }
unit blink.plain_text_painter;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.font, blink.heap, blink.shape_result, blink.text_direction, cc.paint_op_buffer;

type
  { a text whose letters have their places }
  TPlainText = class(TGarbageCollected)
  private
    { from left to right }
    FPieces: array of TShapeResult;
    FWidth: Single;
    FInkBounds: TRectF;
  public
    { IsOverride: all of it goes in Direction, whatever its letters are }
    constructor Create(Font: TFont; const Text: UnicodeString; Direction: TTextDirection; IsOverride: Boolean = False);
    procedure Trace(Visitor: TVisitor); override;
    { X and Y are where the baseline begins }
    procedure Draw(Context: TPaintRecorder; X, Y: Single; const Flags: TPaintFlags);
    property Width: Single read FWidth;
    { around all that is drawn, from the beginning of the baseline }
    property InkBounds: TRectF read FInkBounds;
  end;

implementation

uses
  base.strings.string_view, icu.ubidi, blink.harfbuzz_shaper, blink.shape_result_bloberizer,
  blink.shape_result_spacing;

{ all kinds of white space are spaces }
function Normalized(const Text: UnicodeString): UnicodeString;
var
  I: SizeInt;
begin
  Result := Text;
  for I := 1 to Length(Result) do
    case Result[I] of
      #9..#13: Result[I] := ' ';
    end;
end;

{ For text that is not a part of the layout: on a canvas, or in a drawing. The text is cut into pieces that go in one
  direction, as in "abc" with Hebrew behind it; HarfBuzz turns each into glyphs; and they are put next to each other as
  they are seen from left to right. }
constructor TPlainText.Create(Font: TFont; const Text: UnicodeString; Direction: TTextDirection; IsOverride: Boolean);
var
  Shaper: THarfBuzzShaper;
  Spacing: TShapeResultSpacing;
  Plain: UnicodeString;
  Bidi: TUBiDi;
  I, Start, Length_: SizeInt;

  procedure AddPiece(From, Count: SizeInt; PieceDirection: TTextDirection);
  var
    Piece: TShapeResult;
    Ink: TRectF;
  begin
    Piece := Shaper.Shape(Font, PieceDirection, From, From + Count);
    if Spacing.HasSpacing then
      Piece.ApplySpacing(Spacing);
    Ink := Piece.ComputeInkBounds;
    Ink.Offset(FWidth, 0);
    FInkBounds.Union(Ink);
    Insert(Piece, FPieces, Length(FPieces));
    FWidth := FWidth + Piece.Width;
  end;

begin
  inherited Create;
  FInkBounds := TRectF.Create(0, 0, 0, 0);
  if Text = '' then
    Exit;
  Plain := Normalized(Text);
  { Fonts of the page are only loaded once somebody needs a letter of them. }
  Font.WillUseFontData(Plain);
  Shaper := THarfBuzzShaper.Create(Plain);
  Spacing := TShapeResultSpacing.Create(Plain);
  Spacing.SetSpacing(Font.Description^, True);
  if IsOverride then
  begin
    AddPiece(0, Length(Plain), Direction);
    Exit;
  end;
  Bidi := TUBiDi.Create;
  { 0 is the level of text from left to right, 1 that of the other direction. }
  Bidi.SetPara(SV(Plain), Ord(Direction = TTextDirection.kRtl));
  for I := 0 to Bidi.CountRuns - 1 do
    if Bidi.GetVisualRun(I, Start, Length_) = TBiDiDirection.Rtl then
      AddPiece(Start, Length_, TTextDirection.kRtl)
    else
      AddPiece(Start, Length_, TTextDirection.kLtr);
  Bidi.Free;
end;

procedure TPlainText.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(FPieces) do
    Visitor.Trace(FPieces[I]);
end;

{ Each piece begins where the one before it ends. }
procedure TPlainText.Draw(Context: TPaintRecorder; X, Y: Single; const Flags: TPaintFlags);
var
  I: SizeInt;
begin
  for I := 0 to High(FPieces) do
  begin
    DrawTextBlobs(Context, TextBlobsOf(FPieces[I]), X, Y, Flags);
    X := X + FPieces[I].Width;
  end;
end;

end.
