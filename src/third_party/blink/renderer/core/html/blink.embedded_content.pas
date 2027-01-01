{ blink.embedded_content - which picture an img or video shows, and what an object or embed is. After Chromium 150's
  third_party/blink/renderer/core/html/: html_image_element.*, html_source_element.*, html_plugin_element.*,
  html_object_element.*, html_embed_element.* and html_video_element.*. Copyright (C) 1999-2001 Lars Knoll, Antti
  Koivisto, Stefan Schimanski, 2000 Simon Hausmann, 2003-2017 Apple Inc. All rights reserved. Copyright (C) 2010-2025
  Google Inc. and The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later and BSD
  licence, see licences/lgpl-2.txt and LICENSE.

  What is different here:
  - There are no plugins, and so none that something is meant for. }
unit blink.embedded_content;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.dom, blink.css_parser_context, blink.media_query_evaluator, blink.html_srcset_parser;

type
  TImageSource = record
    { its Url is as it is written, with the spaces around it }
    Candidate: TImageCandidate;
    { the source element of a picture that it comes from, or nil }
    Element: TElement;
  end;

  TEmbeddedKind = (
    { not drawn at all }
    kNothing,
    { what is written between the tags }
    kFallback,
    kImage,
    { a page, or a box for what cannot be shown }
    kFrame);

{ of an img }
function SourceOfImage(Image: TElement; Context: TCSSParserContext; Evaluator: TMediaQueryEvaluator): TImageSource;
{ of an object or embed. IsThere: could the file be found? }
function KindOfEmbedded(Element: TElement; IsThere: Boolean): TEmbeddedKind;
{ the address of an object, embed or the picture of a video, or empty }
{ href of something in an svg, also with the prefix that it once needed }
function HrefOfSVG(Element: TElement): UnicodeString;
function EmbeddedUrl(Element: TElement): UnicodeString;
{ what a file seems to be, going by the end of its name. Empty if that says nothing }
function MimeTypeOfUrl(const Url: UnicodeString): UnicodeString;
function IsImageMimeType(const MimeType: UnicodeString): Boolean;
{ a page or a text }
function IsFrameMimeType(const MimeType: UnicodeString): Boolean;
{ of an attribute type, without what may follow a semicolon }
function MimeTypeOf(const Text: UnicodeString): UnicodeString;

implementation

uses blink.atomic_string, blink.string_functions, blink.qualified_name, blink.media_query_parser,
  blink.sizes_attribute_parser;

function Attribute(Element: TElement; Attr: THTMLAttr): UnicodeString;
begin
  Result := Element.GetAttribute(TQualifiedName(Attr)).Text;
end;

function HasAttribute(Element: TElement; Attr: THTMLAttr): Boolean;
begin
  Result := Element.HasAttribute(TQualifiedName(Attr));
end;

{ without what comes after a semicolon, and in small letters }
function MimeTypeOf(const Text: UnicodeString): UnicodeString;
var
  At: SizeInt;
begin
  At := Pos(';', Text);
  if At > 0 then
    Result := Copy(Text, 1, At - 1)
  else
    Result := Text;
  Result := ToAsciiLowerString(StripLeadingAndTrailingHTMLSpaces(Result));
end;

function IsImageMimeType(const MimeType: UnicodeString): Boolean;
const
  kTypes: array[0..13] of UnicodeString = ('jpeg', 'pjpeg', 'jpg', 'webp', 'png', 'apng', 'x-png', 'gif', 'bmp',
    'vnd.microsoft.icon', 'x-icon', 'x-xbitmap', 'avif', 'svg+xml');
var
  Known: UnicodeString;
begin
  for Known in kTypes do
    if MimeType = 'image/' + Known then
      Exit(True);
  Result := False;
end;

{ Types that are shown as a page of their own. }
function IsFrameMimeType(const MimeType: UnicodeString): Boolean;
begin
  Result := (Copy(MimeType, 1, 5) = 'text/') or (MimeType = 'application/xhtml+xml') or
    (MimeType = 'application/xml') or (MimeType = 'application/json') or (MimeType = 'application/javascript') or
    (MimeType = 'multipart/related') or (MimeType = 'multipart/x-mixed-replace') or
    (Copy(MimeType, 1, 6) = 'audio/') or (Copy(MimeType, 1, 6) = 'video/');
end;

{ Only a guess from the ending of the name, for embeds and objects that do not name a type. What the server says comes
  later. }
function MimeTypeOfUrl(const Url: UnicodeString): UnicodeString;
const
  kEndings: array[0..22, 0..1] of UnicodeString = (('jpg', 'image/jpeg'), ('jpeg', 'image/jpeg'),
    ('jfif', 'image/jpeg'), ('png', 'image/png'), ('apng', 'image/apng'), ('gif', 'image/gif'), ('webp', 'image/webp'),
    ('avif', 'image/avif'), ('bmp', 'image/bmp'), ('ico', 'image/x-icon'), ('svg', 'image/svg+xml'),
    ('html', 'text/html'), ('htm', 'text/html'), ('xhtml', 'application/xhtml+xml'),
    ('xht', 'application/xhtml+xml'), ('txt', 'text/plain'), ('css', 'text/css'), ('xml', 'text/xml'),
    ('pdf', 'application/pdf'), ('swf', 'application/x-shockwave-flash'), ('mp4', 'video/mp4'),
    ('webm', 'video/webm'), ('mp3', 'audio/mpeg'));
var
  Path, Ending: UnicodeString;
  I, At: SizeInt;
begin
  Result := '';
  { These carry their type with them. }
  if StartsWithIgnoringAsciiCase(Url, 'data:') then
  begin
    At := Pos(',', Url);
    if At = 0 then
      Exit;
    Result := MimeTypeOf(Copy(Url, 6, At - 6));
    if Result = '' then
      Result := 'text/plain';
    Exit;
  end;
  Path := Url;
  for I := 1 to Length(Url) do
    if (Url[I] = '?') or (Url[I] = '#') then
    begin
      Path := Copy(Url, 1, I - 1);
      Break;
    end;
  At := Length(Path);
  while (At > 0) and (Path[At] <> '.') and (Path[At] <> '/') do
    Dec(At);
  if (At = 0) or (Path[At] = '/') then
    Exit;
  Ending := ToAsciiLowerString(Copy(Path, At + 1, MaxInt));
  for I := 0 to High(kEndings) do
    if Ending = kEndings[I, 0] then
      Exit(kEndings[I, 1]);
end;

{ The old name with a prefix still counts, if the new one is missing. }
function HrefOfSVG(Element: TElement): UnicodeString;
begin
  if Element.HasAttribute(TQualifiedName(kSVGHrefAttr)) then
    Result := UnicodeString(Element.GetAttribute(TQualifiedName(kSVGHrefAttr)))
  else
    Result := UnicodeString(Element.GetAttribute(kXLinkHrefAttr));
end;

{ Each element has another name for the same attribute. }
function EmbeddedUrl(Element: TElement): UnicodeString;
var
  Attr: THTMLAttr;
begin
  if Element.IsSVGElement then
    Exit(StripLeadingAndTrailingHTMLSpaces(HrefOfSVG(Element)));
  case Element.HTMLTag of
    kObjectTag: Attr := kDataAttr;
    kVideoTag: Attr := kPosterAttr;
    else Attr := kSrcAttr;
  end;
  Result := StripLeadingAndTrailingHTMLSpaces(Attribute(Element, Attr));
end;

{ What stands between the tags of an <object> is shown if the object cannot be. }
function HasFallbackContent(Element: TElement): Boolean;
var
  Child: TNode;
begin
  Child := Element.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTextNode then
    begin
      if not TText(Child).ContainsOnlyWhitespace then
        Exit(True);
    end
    else if not Child.IsElementNode or (TElement(Child).HTMLTag <> kParamTag) then
      Exit(True);
    Child := Child.NextSibling;
  end;
  Result := False;
end;

{ Decides as Chromium does what an <object> or <embed> shows: a picture, a page, what is in it, or nothing. }
function KindOfEmbedded(Element: TElement; IsThere: Boolean): TEmbeddedKind;
var
  IsObject: Boolean;
  Url, MimeType: UnicodeString;
begin
  IsObject := Element.HTMLTag = kObjectTag;
  if not IsObject and not HasAttribute(Element, kSrcAttr) and not HasAttribute(Element, kTypeAttr) then
    Exit(TEmbeddedKind.kNothing);
  Url := EmbeddedUrl(Element);
  MimeType := MimeTypeOf(Attribute(Element, kTypeAttr));
  if (Url = '') and (MimeType = '') or IsObject and (Attribute(Element, kClassidAttr) <> '') then
    Result := TEmbeddedKind.kFallback
  else
  begin
    if MimeType = '' then
      MimeType := MimeTypeOfUrl(Url);
    if IsImageMimeType(MimeType) then
      Result := TEmbeddedKind.kImage
    else if (MimeType = '') or IsFrameMimeType(MimeType) then
      Result := TEmbeddedKind.kFrame
    else
      Result := TEmbeddedKind.kFallback;
    if (Result <> TEmbeddedKind.kFallback) and (Url <> '') and not IsThere and IsObject then
      Exit(TEmbeddedKind.kFallback);
  end;
  if (Result = TEmbeddedKind.kFallback) and not (IsObject and HasFallbackContent(Element)) then
    Result := TEmbeddedKind.kFrame;
end;

{ Which file is it for an <img>? Goes through the <source> elements before it in a <picture>, and takes the first one
  whose type and media query fit. Without one the attributes of the <img> itself decide. }
function SourceOfImage(Image: TElement; Context: TCSSParserContext; Evaluator: TMediaQueryEvaluator): TImageSource;

  function SourceSize(Element: TElement): Single;
  begin
    Result := SizeOfSizesAttribute(Attribute(Element, kSizesAttr), Context, Evaluator);
  end;

var
  Child: TNode;
  Source: TElement;
  MimeType: UnicodeString;
begin
  Result.Element := nil;
  if (Image.ParentElement <> nil) and (Image.ParentElement.HTMLTag = kPictureTag) then
  begin
    Child := Image.ParentElement.FirstChild;
    while Child <> Image do
    begin
      if Child.IsElementNode and (TElement(Child).HTMLTag = kSourceTag) then
      begin
        Source := TElement(Child);
        MimeType := MimeTypeOf(Attribute(Source, kTypeAttr));
        if (Attribute(Source, kSrcsetAttr) <> '') and ((MimeType = '') or IsImageMimeType(MimeType)) and
          (not HasAttribute(Source, kMediaAttr) or
          Evaluator.Eval(TMediaQueryParser.ParseMediaQuerySet(Attribute(Source, kMediaAttr)))) then
        begin
          Result.Candidate := BestFitSourceForSrcset(Evaluator.MediaValues.Data.DevicePixelRatio, SourceSize(Source),
            Attribute(Source, kSrcsetAttr));
          if Result.Candidate.Url <> '' then
          begin
            Result.Element := Source;
            Exit;
          end;
        end;
      end;
      Child := Child.NextSibling;
    end;
  end;
  Result.Candidate := BestFitSourceForImageAttributes(Evaluator.MediaValues.Data.DevicePixelRatio, SourceSize(Image),
    Attribute(Image, kSrcAttr), Attribute(Image, kSrcsetAttr), HasAttribute(Image, kSrcsetAttr));
end;

end.
