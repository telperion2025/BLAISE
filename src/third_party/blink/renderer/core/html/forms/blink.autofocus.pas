{ blink.autofocus - which element has the focus as soon as a page is there. After Chromium 150's
  third_party/blink/renderer/core/dom/document.cc (FlushAutofocusCandidates), dom/element.cc and
  html/forms/html_form_control_element.cc. Copyright (C) 1999 Lars Knoll, 2006-2011 Google Inc., 2004-2010 Apple Inc.
  and others. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.
  What is different here: boxes that scroll and shadow trees of the page do not take the focus. }
unit blink.autofocus;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.dom;

{ the first one with the attribute that can have it, or nil. All elements must have their styles }
function FindAutofocus(Document: TDocument): TElement;
{ is it an element into which one writes, and has it the focus? }
function ShowsCaret(Element: TElement): Boolean;

implementation

uses
  blink.computed_style, blink.css_value_keywords, blink.form_state, blink.html_parser_idioms, blink.qualified_name;

{ Can it have the focus at all, whether it can be seen or not? }
function SupportsFocus(Element: TElement): Boolean;
var
  Index: LongInt;
begin
  if Element.HasAttribute(kTabindexAttr) and ParseHTMLInteger(Element.GetAttribute(kTabindexAttr).Text, Index) then
    Exit(not IsFormControl(Element) or not IsDisabled(Element));
  case Element.HTMLTag of
    kButtonTag, kInputTag, kSelectTag, kTextareaTag: Result := not IsDisabled(Element);
    kATag, kAreaTag: Result := Element.IsLink;
    kIframeTag, kEmbedTag: Result := True;
    kSummaryTag: Result := (Element.ParentElement <> nil) and (Element.ParentElement.HTMLTag = kDetailsTag);
  else
    Result := Element.IsHTMLElement and Element.HasAttribute(kContenteditableAttr) and IsReadWrite(Element);
  end;
end;

{ The first element with autofocus that can be seen. }
function FindAutofocus(Document: TDocument): TElement;
var
  Style: TComputedStyle;
begin
  Result := NextElement(Document);
  while Result <> nil do
  begin
    if Result.HasAttribute(kAutofocusAttr) and SupportsFocus(Result) then
    begin
      Style := TComputedStyle(Result.Style);
      if (Style <> nil) and not Style.IsEnsuredInDisplayNone and (Style.Display <> TDisplay.kNone)
        and (Style.Display <> TDisplay.kContents) and (Style.Visibility = TCSSValueID.kVisible) then
        Exit;
    end;
    Result := NextElement(Result);
  end;
end;

{ Whether a text cursor is drawn in it. }
function ShowsCaret(Element: TElement): Boolean;
begin
  Result := (Element.GetDocument.FocusedElement = Element) and IsReadWrite(Element)
    and (IsTextField(Element) or not (Element.HTMLTag in [kInputTag, kSelectTag, kButtonTag]));
end;

end.
