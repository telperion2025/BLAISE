{ blink.media_resource - which files a film or a sound may take, and whether it shall be loaded. After Chromium 150's
  third_party/blink/renderer/core/html/media/html_media_element.cc. Copyright (C) 2007-2014 Apple Inc. Pascal version
  copyright (c) 2026 Andrew Christison. See licences/blink-apple.txt.

  What is different here: only MP3 files can be read. }
unit blink.media_resource;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.dom, blink.media_query_evaluator, blink.vector;

type
  TMediaPreload = (kNone, kMetaData, kAuto);

function PreloadOf(Media: TElement): TMediaPreload;
{ in the order in which they are tried. Each is relative to the page }
function AddressesOfMedia(Media: TElement; Evaluator: TMediaQueryEvaluator): TVector<UnicodeString>;

implementation

uses
  blink.atomic_string, blink.embedded_content, blink.media_query_parser, blink.qualified_name, blink.string_functions;

function Attribute(Element: TElement; Attr: THTMLAttr): UnicodeString;
begin
  Result := Element.GetAttribute(TQualifiedName(Attr)).Text;
end;

{ How much to load before anybody presses play. autoplay asks for all. }
function PreloadOf(Media: TElement): TMediaPreload;
var
  Text: UnicodeString;
begin
  Text := Attribute(Media, kPreloadAttr);
  if Media.HasAttribute(kAutoplayAttr) then
    Exit(TMediaPreload.kAuto);
  if EqualIgnoringAsciiCase(Text, 'none') then
    Result := TMediaPreload.kNone
  else if EqualIgnoringAsciiCase(Text, 'auto') or Media.HasAttribute(kPreloadAttr) and (Text = '') then
    Result := TMediaPreload.kAuto
  else
    Result := TMediaPreload.kMetaData;
end;

{ Can this kind be played? If the page does not say what it is, it is tried. }
function IsSupported(const MimeType: UnicodeString): Boolean;
begin
  Result := (MimeType = '') or (MimeType = 'audio/mpeg') or (MimeType = 'audio/mp3') or (MimeType = 'audio/x-mp3');
end;

{ The files to try, in this order: src alone, or else each <source> that fits. }
function AddressesOfMedia(Media: TElement; Evaluator: TMediaQueryEvaluator): TVector<UnicodeString>;
var
  Child: TNode;
  Source: TElement;
begin
  Result.Clear;
  if Media.HasAttribute(kSrcAttr) then
  begin
    if Attribute(Media, kSrcAttr) <> '' then
      Result.PushBack(Attribute(Media, kSrcAttr));
    Exit;
  end;
  Child := Media.FirstChild;
  while Child <> nil do
  begin
    if Child.IsElementNode and (TElement(Child).HTMLTag = kSourceTag) then
    begin
      Source := TElement(Child);
      if (Attribute(Source, kSrcAttr) <> '') and IsSupported(MimeTypeOf(Attribute(Source, kTypeAttr)))
        and (not Source.HasAttribute(kMediaAttr)
        or Evaluator.Eval(TMediaQueryParser.ParseMediaQuerySet(Attribute(Source, kMediaAttr)))) then
        Result.PushBack(Attribute(Source, kSrcAttr));
    end;
    Child := Child.NextSibling;
  end;
end;

end.
