{ blink.shadow_elements - the parts that the browser itself puts inside
  controls, pictures and the like. After Chromium 150's
  third_party/blink/renderer/core/html/shadow/: shadow_element_names.*,
  shadow_element_utils.*, and those classes of core/html/forms/ that are made
  for such a part, as slider_thumb_element.h and
  text_control_inner_elements.h. Copyright (C) 2006-2010 Apple Inc., 2009-2013
  Google Inc., 2012-2025 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. LGPL 2 or later and BSD licence, see licences/lgpl-2.txt
  and LICENSE.

  What is different here: all these parts are of one class, which says what
  they are for. }
unit blink.shadow_elements;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.vector, blink.length, blink.dom;

type
  TShadowPart = (
    { what needs nothing but its rules }
    kPlain,
    { where the text of a text field is }
    kInnerEditor,
    { what keeps it between the things beside it }
    kEditingViewPort,
    { what a list that opens shows }
    kMenuListInner,
    kSliderContainer, kSliderTrack, kSliderThumb,
    kSpinButton, kSearchCancelButton,
    { what holds the fields of a date }
    kDateTimeEdit,
    { one of them, and the picture that opens a calendar }
    kDateField, kPickerIndicator,
    kProgressPart,
    { instead of a picture that cannot be shown }
    kAltTextContainer, kAltTextImage);

  { how the picture would be shown, for what is there instead }
  TFallbackHostData = record
    Width, Height, MaxWidth, MaxHeight: TLength;
    IsReplaced, RepresentsNothing: Boolean;
  end;

  { of a field of a date: all that may stand in it. The widest one counts }
  TFieldTexts = record
    IsField: Boolean;
    Texts: TVector<UnicodeString>;
  end;

  TShadowPartElement = class(THTMLElement)
  public
    Part: TShadowPart;
    { of kDateTimeEdit: from the first to the last }
    Fields: TVector<TFieldTexts>;
    { of kDateField: it has the focus when its input has it }
    IsCurrent: Boolean;
    { of kAltTextContainer and kAltTextImage }
    HostData: TFallbackHostData;
  end;

{ kPlain also for all that is no such part }
function ShadowPartOf(Node: TNode): TShadowPart;
{ is it an input of text or a textarea? }
function IsTextControl(Element: TElement): Boolean;
{ the part of a text control that shows what one should write }
function IsPlaceholderPart(Node: TNode): Boolean;
{ of a text control: what holds the text and the buttons beside it }
function IsTextControlContainer(Node: TNode): Boolean;
{ the part that holds the text of a text control, or nil }
function InnerEditorOf(Control: TElement): TElement;
{ the first part of that kind in the shadow tree of Host, or nil }
function FindShadowPart(Host: TElement; Part: TShadowPart): TShadowPartElement;

implementation

uses blink.atomic_string, blink.qualified_name, blink.form_state;

{ Which part of a control the browser made this for. }
function ShadowPartOf(Node: TNode): TShadowPart;
begin
  if Node is TShadowPartElement then Result := TShadowPartElement(Node).Part else Result := TShadowPart.kPlain;
end;

{ A field for text with one line or several. }
function IsTextControl(Element: TElement): Boolean;
begin
  Result := (Element <> nil) and ((Element.HTMLTag = kTextareaTag) or IsTextField(Element));
end;

function IsPlaceholderPart(Node: TNode): Boolean;
begin
  Result := (Node <> nil) and Node.IsElementNode and Node.IsInShadowTree and IsTextControl(Node.ShadowHost) and
    (TElement(Node).ShadowPseudoId.Text = '-webkit-input-placeholder');
end;

function IsTextControlContainer(Node: TNode): Boolean;
begin
  Result := (Node <> nil) and Node.IsElementNode and Node.IsInShadowTree and IsTextControl(Node.ShadowHost) and
    (TElement(Node).ShadowPseudoId.Text = '-webkit-textfield-decoration-container');
end;

{ The element with this part in the shadow tree of a control, or nil. }
function FindShadowPart(Host: TElement; Part: TShadowPart): TShadowPartElement;
var Element: TElement;
begin
  if (Host = nil) or (Host.ShadowRoot = nil) then Exit(nil);
  Element := NextElement(Host.ShadowRoot, Host.ShadowRoot);
  while Element <> nil do
  begin
    if ShadowPartOf(Element) = Part then Exit(TShadowPartElement(Element));
    Element := NextElement(Element, Host.ShadowRoot);
  end;
  Result := nil;
end;

{ The element that holds the text of the field. }
function InnerEditorOf(Control: TElement): TElement;
begin
  Result := FindShadowPart(Control, TShadowPart.kInnerEditor);
end;

end.
