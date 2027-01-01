{ layout_test_page - a page for the tests of layout, and its boxes written as text. The text is as that of Chromium
  150's third_party/blink/renderer/core/testing/core_unit_test_helper.cc. Copyright 2014 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit layout_test_page;

{$mode delphi}{$H+}

interface

uses blink.dom, blink.layout_object, blink.layout_result, blink.style_engine;

{ a page of 800 by 600. It stays until the next one }
procedure LoadPage(const Html: UnicodeString; IsQuirky: Boolean = False; Scripting: Boolean = False);
{ gives new styles and boxes to the same page, after something in it was changed }
procedure Reload;
function GetElementById(const Id: UnicodeString): TElement;
{ nil if there is no such element, or it has none }
function BoxOf(const Id: UnicodeString): TLayoutObject;
function LayoutView: TLayoutView;
function StyleEngine: TStyleEngine;
{ a line for each box and each text }
function ToSimpleLayoutTree(Box: TLayoutObject): UnicodeString;
{ the same with less: Name(children), and texts in quotation marks }
function Tree(Box: TLayoutObject): UnicodeString;
{ width x height(child, child ...), each child with its place before it }
function Dump(Fragment: TPhysicalFragment): string;
{ a box laid out in a space of that size. -1: no height }
function LayoutIn(Width, Height: LongInt; IsStretched: Boolean = True; IsNewFc: Boolean = False;
  const Id: UnicodeString = 'container'): TPhysicalFragment;
{ how wide the content has to be, and would like to be }
function MinMax(const Id: UnicodeString = 'container'): string;

implementation

uses
  SysUtils, blink.layout_unit, blink.layout_geometry, blink.text_direction, blink.writing_mode,
  blink.constraint_space, blink.length_utils, blink.block_node, blink.layout_style, base.strings.string_view,
  url.gurl, blink.heap, blink.atomic_string, blink.computed_style_constants, blink.html_document_parser,
  blink.media_values, blink.layout_tree_builder,
  blink.css_value_keywords;

var
  Engine: TPersistent<TStyleEngine>;
  View: TPersistent<TLayoutView>;
  Document: TPersistent<TDocument>;
  Builder: TLayoutTreeBuilder;
  HasScripting: Boolean;

procedure LoadPage(const Html: UnicodeString; IsQuirky, Scripting: Boolean);
var
  Media: TMediaValuesData;
begin
  { old pages have no doctype }
  if IsQuirky then Document.Obj := ParseHTMLDocument(Html, Scripting)
  else Document.Obj := ParseHTMLDocument('<!DOCTYPE html>' + Html, Scripting);
  Media := TMediaValuesData.Create(800, 600);
  if Scripting then Media.Scripting := TCSSValueID.kEnabled;
  Engine.Obj := TStyleEngine.Create(Document.Obj, TGURL.Create(SV('about:blank')), Media);
  { finds the rules of the page }
  Engine.Obj.UpdateActiveStyle;
  HasScripting := Scripting;
  Reload;
end;

procedure Reload;
begin
  { from the beginning: styles, then boxes }
  Engine.Obj.RecalcStyle;
  Builder.Free;
  Builder := TLayoutTreeBuilder.Create(Engine.Obj);
  Builder.Scripting := HasScripting;
  View.Obj := Builder.Build(Document.Obj);
end;

function GetElementById(const Id: UnicodeString): TElement;
begin
  Result := Document.Obj.GetElementById(TAtomicString.Create(Id));
end;

function BoxOf(const Id: UnicodeString): TLayoutObject;
begin
  { not every element has a box }
  Result := nil;
  if GetElementById(Id) <> nil then Result := LayoutObjectOf(GetElementById(Id));
end;

function LayoutView: TLayoutView;
begin
  Result := View.Obj;
end;

function StyleEngine: TStyleEngine;
begin
  Result := Engine.Obj;
end;

function PseudoName(Id: TPseudoId): UnicodeString;
begin
  case Id of
    kPseudoIdBefore: Result := '::before';
    kPseudoIdAfter: Result := '::after';
    kPseudoIdMarker: Result := '::marker';
    kPseudoIdFirstLetter: Result := '::first-letter';
  else Result := '::?';
  end;
end;

{ the same text as Chromium writes }
function ToSimpleLayoutTree(Box: TLayoutObject): UnicodeString;

  { one box: its kind, and the element that it is for }
  function Describe(Box: TLayoutObject): UnicodeString;
  var Text: TLayoutText;
  begin
    Result := Box.Name;
    if Box.IsAnonymous then Result := Result + ' (anonymous)'
    else if Box.IsPseudoElement then Result := Result + ' ' + PseudoName(Box.PseudoId)
    else if Box.Node.IsTextNode then Result := Result + ' #text "' + Box.Node.NodeValue + '"'
    else
    begin
      Result := Result + ' ' + Box.Node.NodeName;
      if not Box.Element.GetIdAttribute.IsEmpty then
        Result := Result + ' id="' + Box.Element.GetIdAttribute.Text + '"';
    end;
    if not Box.IsText then Exit;
    Text := TLayoutText(Box);
    { only a part of the text, as the first letter has a box of its own }
    if Text is TLayoutTextFragment then Result := Result + ' ("' + Text.Text + '")';
  end;

  procedure Add(Box: TLayoutObject; const Lead: UnicodeString);
  var
    Child: TLayoutObject;
    Next: UnicodeString;
  begin
    Child := Box.FirstChild;
    while Child <> nil do
    begin
      { lines that lead to the brothers below }
      Result := Result + Lead + '+--' + Describe(Child) + #10;
      if Child.NextSibling <> nil then Next := '|  ' else Next := '   ';
      Add(Child, Lead + Next);
      Child := Child.NextSibling;
    end;
  end;

begin
  Result := #10 + Describe(Box) + #10;
  Add(Box, '  ');
end;

function Tree(Box: TLayoutObject): UnicodeString;
var Child: TLayoutObject;
begin
  if Box.IsText and not Box.IsBR then Exit('"' + TLayoutText(Box).Text + '"');
  { without the word Layout }
  Result := Copy(Box.Name, 7, 255);
  if Box.IsPseudoElement then Result := PseudoName(Box.PseudoId)
  else if not Box.IsAnonymous then Result := Box.Node.NodeName + ':' + Result;
  if Box.FirstChild = nil then Exit;
  Result := Result + '(';
  Child := Box.FirstChild;
  while Child <> nil do
  begin
    Result := Result + Tree(Child);
    Child := Child.NextSibling;
    if Child <> nil then Result := Result + ' ';
  end;
  Result := Result + ')';
end;

function Dump(Fragment: TPhysicalFragment): string;
var
  I: SizeInt;
begin
  Result := Fragment.Size.Width.ToInt.ToString + 'x' + Fragment.Size.Height.ToInt.ToString;
  if Fragment.Children = nil then
    Exit;
  Result := Result + '(';
  { the place of each child, and what is in it }
  for I := 0 to High(Fragment.Children) do
  begin
    if I > 0 then
      Result := Result + ', ';
    Result := Result + Fragment.Children[I].Offset.Left.ToInt.ToString + ',' +
      Fragment.Children[I].Offset.Top.ToInt.ToString + ' ' + Dump(Fragment.Children[I].Fragment);
  end;
  Result := Result + ')';
end;

function LayoutIn(Width, Height: LongInt; IsStretched, IsNewFc: Boolean;
  const Id: UnicodeString): TPhysicalFragment;
var
  Space: TConstraintSpace;
  Size: TLogicalSize;
  Box: TLayoutBox;
begin
  { the box is laid out alone, in a space that is made up here }
  Box := TLayoutBox(BoxOf(Id));
  Space := TConstraintSpace.Create(TWritingMode.kHorizontalTb,
    TWritingDirectionMode.Create(TWritingMode.kHorizontalTb, TTextDirection.kLtr), IsNewFc or
    Box.CreatesNewFormattingContext);
  Size.InlineSize := LayoutUnit(Width);
  Size.BlockSize := LayoutUnit(Height);
  if Height < 0 then
    { the content decides }
    Size.BlockSize := kIndefiniteSize;
  Space.SetAvailableSize(Size);
  Space.SetPercentageSize(Size);
  if IsStretched then
    { as wide as there is room }
    Space.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchImplicit);
  Result := LayoutBlockNode(Box, Space).Fragment;
end;

function MinMax(const Id: UnicodeString): string;
var
  Space: TConstraintSpace;
  Sizes: TMinMaxSizes;
begin
  Space := TConstraintSpace.Create(TWritingMode.kHorizontalTb,
    TWritingDirectionMode.Create(TWritingMode.kHorizontalTb, TTextDirection.kLtr), False);
  Sizes := ComputeMinMaxSizes(TLayoutBox(BoxOf(Id)), TWritingMode.kHorizontalTb, TSizeType.kContent,
    Space).Sizes;
  Result := Sizes.MinSize.ToInt.ToString + ' ' + Sizes.MaxSize.ToInt.ToString;
end;

finalization
  Builder.Free;
end.
