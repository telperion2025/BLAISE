{ blink.shape_cache - the glyphs of texts that were shaped not long ago. Chromium keeps them for single words, in
  platform/fonts/shaping/shape_cache.h, and takes over what an earlier layout had of a paragraph. Here one table does
  both: a paragraph that is laid out again because a word next to it has changed finds its glyphs, and so does one that
  becomes bold and plain again. Written for this port. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.shape_cache;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}

interface

uses
  blink.font, blink.harfbuzz_shaper, blink.run_segmenter, blink.shape_result, blink.text_direction;

{ What Shaper.Shape gives for these characters of Text, which is the text of Shaper. The result belongs to the caller, who
  may change it. }
function ShapeOrFind(const Shaper: THarfBuzzShaper; const Text: UnicodeString; Font: TFont; Direction: TTextDirection;
  Start, End_: LongInt; const Ranges: TRunSegmenterRanges; const Options: TShapeOptions): TShapeResult;

implementation

uses
  blink.hash_map, blink.heap;

const
  { how many places there are for texts, a power of 2 }
  kPlaces = 1024;
  { longer ones are seldom the same again, and would take too much memory }
  kLongestText = 4096;

type
  TKnownText = record
    Text: UnicodeString;
    { in which fonts it was found is in the list, also after another style has made a font of the same kind }
    Font: TFont;
    Direction: TTextDirection;
    Segment: TRunSegmenterRange;
    Options: TShapeOptions;
    Shaped: TShapeResult;
  end;

  { All of it is forgotten when memory is cleaned up: what leads from here to fonts must not keep a page that is gone. }
  TShapeCache = class(TGarbageCollected)
  public
    Known: array of TKnownText;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Cache: TPersistent<TShapeCache>;

{ Called once whenever the collector looks for what is used. }
procedure TShapeCache.Trace(Visitor: TVisitor);
begin
  Known := nil;
  inherited;
end;

{ Latin letters, and the quotation marks and dashes that go with them. In other scripts the letters around a text have an
  influence on its form. }
function IsPlain(Text: PWideChar; Count: LongInt): Boolean;
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    if (Text[I] > #$24F) and ((Text[I] < #$2010) or (Text[I] > #$2027)) then
      Exit(False);
  Result := True;
end;

function ShapeOrFind(const Shaper: THarfBuzzShaper; const Text: UnicodeString; Font: TFont; Direction: TTextDirection;
  Start, End_: LongInt; const Ranges: TRunSegmenterRanges; const Options: TShapeOptions): TShapeResult;
var
  First, Last, Place, Count: LongInt;
  Hash: LongWord;
  Known: ^TKnownText;
begin
  Count := End_ - Start;
  { one character more on both sides, such as an accent that goes on the last letter }
  First := Start;
  if First > 0 then
    Dec(First);
  Last := End_;
  if Last < Length(Text) then
    Inc(Last);
  if (Count > kLongestText) or (Length(Ranges) <> 1) or not IsPlain(PWideChar(Text) + First, Last - First) then
    Exit(Shaper.Shape(Font, Direction, Start, End_, Ranges, Options));
  Hash := HashOfBytes(PWideChar(Text) + Start, Count * SizeOf(WideChar));
  { the same text in another font has another place }
  Hash := Hash + LongWord(PtrUInt(Font.FallbackList) shr 4) * $9E3779B1;
  Place := Hash shr 8 and (kPlaces - 1);
  if (Cache.Obj <> nil) and (Cache.Obj.Known <> nil) then
  begin
    Known := @Cache.Obj.Known[Place];
    if (Known.Shaped <> nil) and (Length(Known.Text) = Count) and (Known.Direction = Direction) and
      (Known.Segment.Script = Ranges[0].Script) and (Known.Segment.RenderOrientation = Ranges[0].RenderOrientation) and
      (Known.Segment.Priority = Ranges[0].Priority) and
      (Known.Options.IsLineStart = Options.IsLineStart) and
      (Known.Options.HanKerningStart = Options.HanKerningStart) and
      (Known.Options.HanKerningEnd = Options.HanKerningEnd) and
      (CompareByte(PWideChar(Known.Text)^, PWideChar(Text)[Start], Count * SizeOf(WideChar)) = 0) and
      Font.FallbackList.IsValid and Known.Font.IsEqual(Font) then
      Exit(Known.Shaped.CopyAdjustedOffset(Start));
  end;
  Result := Shaper.Shape(Font, Direction, Start, End_, Ranges, Options);
  if Cache.Obj = nil then
    Cache.Obj := TShapeCache.Create;
  if Cache.Obj.Known = nil then
    SetLength(Cache.Obj.Known, kPlaces);
  Known := @Cache.Obj.Known[Place];
  Known.Text := Copy(Text, Start + 1, Count);
  Known.Font := Font;
  Known.Direction := Direction;
  Known.Segment := Ranges[0];
  Known.Options := Options;
  Known.Shaped := TShapeResult.CreateCopy(Result);
end;

end.
