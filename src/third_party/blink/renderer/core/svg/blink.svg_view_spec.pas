{ blink.svg_view_spec - which part of a file of SVG an address asks for: with #svgView(...), or with the name of a view.
  After Chromium 150's third_party/blink/renderer/core/svg/: svg_view_spec.cc, and part of svg_svg_element.cc.
  Copyright (C) 2007 Rob Buis, Copyright (C) 2004, 2005, 2006, 2007, 2008 Nikolas Zimmermann and others; Pascal version
  copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - #xywh= is not read: Chromium has that turned off.
  - zoomAndPan is only checked. }
unit blink.svg_view_spec;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$pointermath on}

interface

uses
  gfx.geometry, blink.heap, blink.css_value, blink.dom, blink.svg_preserve_aspect_ratio;

type
  { what it does not say is as the svg has it }
  TSVGViewSpec = class(TGarbageCollected)
  public
    HasViewBox, HasRatio: Boolean;
    ViewBox: TRectF;
    Ratio: TSVGPreserveAspectRatio;
    { nil without one }
    Transform: TCSSValue;
    procedure Trace(Visitor: TVisitor); override;
  end;

{ Fragment is what is after the #, and Anchor the element with that name, or nil. nil if it asks for nothing }
function ParseSVGViewSpec(const Fragment: UnicodeString; Anchor: TElement): TSVGViewSpec;

implementation

uses
  blink.qualified_name, blink.svg_length, blink.svg_parser_utilities, blink.svg_transform_list;

procedure TSVGViewSpec.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Transform);
end;

{ up to Stop }
function TakeUntil(var Cursor: TSVGCursor; Stop: WideChar): UnicodeString;
var
  Start: PWideChar;
begin
  Start := Cursor.Current;
  while not Cursor.AtEnd and (Cursor.Current^ <> Stop) do
    Inc(Cursor.Current);
  SetString(Result, Start, Cursor.Current - Start);
end;

{ the transforms have brackets of their own }
function TakeTransforms(var Cursor: TSVGCursor): UnicodeString;
var
  Start: PWideChar;
  Depth: LongInt;
begin
  Start := Cursor.Current;
  Depth := 0;
  while not Cursor.AtEnd do
  begin
    if Cursor.Current^ = '(' then
      Inc(Depth)
    else if Cursor.Current^ = ')' then
    begin
      if Depth = 0 then
        Break;
      Dec(Depth);
    end;
    Inc(Cursor.Current);
  end;
  SetString(Result, Start, Cursor.Current - Start);
end;

{ Reads svgView(...), which can replace the viewBox, preserveAspectRatio and transform of the outermost <svg>.
  viewTarget and zoomAndPan are read, but do nothing. }
function ParseFunction(const Text: UnicodeString; Spec: TSVGViewSpec): Boolean;
var
  Cursor: TSVGCursor;
begin
  Result := False;
  Cursor.Init(Text);
  if not Cursor.SkipToken('svgView(') then
    Exit;
  while not Cursor.AtEnd and (Cursor.Current^ <> ')') do
  begin
    if Cursor.SkipToken('viewBox(') then
    begin
      if not ParseViewBox(TakeUntil(Cursor, ')'), Spec.ViewBox) then
        Exit;
      Spec.HasViewBox := True;
    end
    else if Cursor.SkipToken('viewTarget(') then
      TakeUntil(Cursor, ')')
    else if Cursor.SkipToken('zoomAndPan(') then
    begin
      if not (Cursor.SkipToken('disable') or Cursor.SkipToken('magnify')) then
        Exit;
    end
    else if Cursor.SkipToken('preserveAspectRatio(') then
    begin
      if not TSVGPreserveAspectRatio.Take(Cursor, Spec.Ratio) then
        Exit;
      Spec.HasRatio := True;
    end
    else if Cursor.SkipToken('transform(') then
      Spec.Transform := ParseSVGTransformList(TakeTransforms(Cursor))
    else
      Exit;
    if not Cursor.SkipToken(')') then
      Exit;
    Cursor.SkipToken(';');
  end;
  Result := Cursor.SkipToken(')');
end;

{ Which part a fragment asks for: svgView(...) or the name of a <view>. Nil if it is neither. }
function ParseSVGViewSpec(const Fragment: UnicodeString; Anchor: TElement): TSVGViewSpec;
begin
  if Copy(Fragment, 1, 8) = 'svgView(' then
  begin
    Result := TSVGViewSpec.Create;
    if ParseFunction(Fragment, Result) then
      Exit;
  end;
  Result := nil;
  if (Anchor = nil) or not Anchor.IsSVGElement or (Anchor.TagQName.Impl.SVGTag <> kSVGViewTag) then
    Exit;
  Result := TSVGViewSpec.Create;
  Result.HasViewBox := ParseViewBox(UnicodeString(Anchor.GetAttribute(TQualifiedName(kSVGViewBoxAttr))),
    Result.ViewBox);
  Result.HasRatio := Anchor.HasAttribute(TQualifiedName(kSVGPreserveAspectRatioAttr));
  if Result.HasRatio then
    Result.Ratio := TSVGPreserveAspectRatio.Parse(
      UnicodeString(Anchor.GetAttribute(TQualifiedName(kSVGPreserveAspectRatioAttr))));
end;

end.
