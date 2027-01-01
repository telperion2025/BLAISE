{ blink.font_face_cache - the fonts of all @font-face rules, by family, and which
  of them is best for a text. After Chromium 150's third_party/blink/renderer/
  core/css/font_face_cache.*. Copyright (C) 2007, 2008 Apple Inc., 2013 Google
  Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt and LICENSE.

  What is different here:
  - It is filled anew when the style sheets change, so nothing is taken out.
  - Answers are not kept, as each TFontFallbackList asks only once. }
unit blink.font_face_cache;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.hash_map, blink.atomic_string, blink.font_description, blink.css_font_face;

type
  { of one family }
  TFontFaces = class(TGarbageCollected)
  private
    FFaces: TArray<TCSSSegmentedFontFace>;
  public
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(Face: TFontFace);
  end;

  TFontFaceCache = class(TGarbageCollected)
  private
    FFamilies: THashMap<UnicodeString, TFontFaces>;
    function GetCount: LongInt;
  public
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(Face: TFontFace);
    procedure Clear;
    { nil if there is no such family }
    function Get(const Description: TFontDescription; const Family: TAtomicString): TCSSSegmentedFontFace;
    property SegmentedFaceCount: LongInt read GetCount;
  end;

implementation

uses icu.ucase, blink.string_functions, blink.font_selection_types;

{ the names of families are the same in small and large letters }
function KeyOf(const Family: TAtomicString): UnicodeString;
var Text: UnicodeString; I: SizeInt;
begin
  Text := Family.Text;
  Result := '';
  I := 1;
  while I <= Length(Text) do AppendCodePoint(Result, u_foldCase(NextCodePoint(Text, I)));
end;

{ --- TFontFaces --- }

procedure TFontFaces.Trace(Visitor: TVisitor);
var Face: TCSSSegmentedFontFace;
begin
  for Face in FFaces do Visitor.Trace(Face);
  inherited;
end;

{ Faces with the same weight, width and slope belong together: they are usually for different characters. }
procedure TFontFaces.Add(Face: TFontFace);
var Segmented: TCSSSegmentedFontFace;
begin
  for Segmented in FFaces do
    if Segmented.Capabilities = Face.Capabilities then
    begin
      Segmented.AddFontFace(Face);
      Exit;
    end;
  Segmented := TCSSSegmentedFontFace.Create(Face.Capabilities);
  Segmented.AddFontFace(Face);
  Insert(Segmented, FFaces, Length(FFaces));
end;

{ --- TFontFaceCache --- }

procedure TFontFaceCache.Trace(Visitor: TVisitor);
var Entry: THashMap<UnicodeString, TFontFaces>.PEntry;
begin
  for Entry in FFamilies do Visitor.Trace(Entry.Value);
  inherited;
end;

{ One rule @font-face. }
procedure TFontFaceCache.Add(Face: TFontFace);
var Key: UnicodeString;
begin
  Key := KeyOf(Face.Family);
  if not FFamilies.Contains(Key) then FFamilies.Insert(Key, TFontFaces.Create);
  FFamilies.At(Key).Add(Face);
end;

procedure TFontFaceCache.Clear;
begin
  FFamilies.Clear;
end;

function TFontFaceCache.GetCount: LongInt;
var Entry: THashMap<UnicodeString, TFontFaces>.PEntry;
begin
  Result := 0;
  for Entry in FFamilies do Inc(Result, Length(Entry.Value.FFaces));
end;

{ The faces of a family that fit best what is wanted. nil if the page has not defined this family. }
function TFontFaceCache.Get(const Description: TFontDescription; const Family: TAtomicString): TCSSSegmentedFontFace;
var Key: UnicodeString; Faces: TFontFaces; Bounds: TFontSelectionCapabilities; Algorithm: TFontSelectionAlgorithm;
  Face: TCSSSegmentedFontFace;
begin
  if FFamilies.IsEmpty then Exit(nil);
  Key := KeyOf(Family);
  if not FFamilies.Contains(Key) then Exit(nil);
  Faces := FFamilies.At(Key);
  Bounds := Faces.FFaces[0].Capabilities;
  { Which one is best depends also on what there is in the family at all. }
  for Face in Faces.FFaces do Bounds.Expand(Face.Capabilities);
  Algorithm := TFontSelectionAlgorithm.Create(Description.SelectionRequest, Bounds);
  Result := nil;
  for Face in Faces.FFaces do
    if (Result = nil) or Algorithm.IsBetterMatchForRequest(Face.Capabilities, Result.Capabilities) then
      Result := Face;
end;

end.
