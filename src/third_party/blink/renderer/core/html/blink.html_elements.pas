{ blink.html_elements - the elements of HTML that do more than others. Ported
  from core/html/html_template_element.h, .cc of Blink, Chromium 150.0.7871.323.
  Copyright (c) 2012, 2013 Google Inc.; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/blink-apple.txt.

  What is different here: only what reading a page needs is here yet. }
unit blink.html_elements;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.atomic_string, blink.qualified_name, blink.dom;

type
  { what is in it belongs to a document of its own, and is not shown }
  THTMLTemplateElement = class(THTMLElement)
  private
    FContent, FParsedInto: TDocumentFragment;
    function GetContent: TDocumentFragment;
  protected
    procedure DidMoveToNewDocument(OldDocument: TDocument); override;
  public
    procedure Trace(Visitor: TVisitor); override;
    procedure CopyContentTo(Copy: TNode); override;
    property Content: TDocumentFragment read GetContent;
    { of one that declares a shadow tree: what the parser reads within it goes there, and not into Content }
    property ParsedInto: TDocumentFragment read FParsedInto write FParsedInto;
    { where that goes }
    function InsertionTarget: TDocumentFragment;
  end;

  { an element that may belong to a form }
  THTMLFormAssociatedElement = class(THTMLElement)
  private
    FForm: TElement;
  protected
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
  public
    { what a script says is wrong with it }
    CustomError: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    function IsFormAssociated: Boolean; override;
    procedure AssociateWithForm(Form: TElement); override;
    property Form: TElement read FForm;
  end;

implementation

{ Most templates are empty while they are made, so the fragment comes only when somebody asks for it. It belongs to a
  document of its own without a window: scripts in a template do not run, and its pictures are not loaded. }
function THTMLTemplateElement.GetContent: TDocumentFragment;
begin
  if FContent = nil then FContent := TDocumentFragment.Create(GetDocument.EnsureTemplateDocument);
  Result := FContent;
end;

{ A copy of a template has a copy of its content too, which no walk through the children would find. }
procedure THTMLTemplateElement.CopyContentTo(Copy: TNode);
var
  Other: TDocumentFragment;
  Child: TNode;
begin
  if FContent = nil then Exit;
  Other := THTMLTemplateElement(Copy).Content;
  Child := FContent.FirstChild;
  while Child <> nil do
  begin
    Other.ParserAppendChild(Child.CloneNode(True, Other.GetDocument));
    Child := Child.NextSibling;
  end;
end;

{ The content follows into the template document of the new one. }
procedure THTMLTemplateElement.DidMoveToNewDocument(OldDocument: TDocument);
begin
  inherited DidMoveToNewDocument(OldDocument);
  if FContent <> nil then GetDocument.EnsureTemplateDocument.AdoptNode(FContent);
end;

{ Where the parser puts what it finds between the tags. That is another place for a template that stands for a shadow
  root. }
function THTMLTemplateElement.InsertionTarget: TDocumentFragment;
begin
  Result := FParsedInto;
  if Result = nil then
    Result := Content;
end;

procedure THTMLTemplateElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FParsedInto);
  Visitor.Trace(FContent);
end;

procedure THTMLFormAssociatedElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FForm);
end;

{ Controls belong to a form, be it the one around them or one that they name. }
function THTMLFormAssociatedElement.IsFormAssociated: Boolean;
begin
  Result := True;
end;

{ If the form was taken out together with the control, they stay together. }
procedure THTMLFormAssociatedElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if (FForm <> nil) and (FForm.TreeRoot <> TreeRoot) then FForm := nil;
end;

{ For the parser, which can connect a control with a form that it is not in: that happens with a form in a table. }
procedure THTMLFormAssociatedElement.AssociateWithForm(Form: TElement);
begin
  FForm := Form;
end;

var
  Tag: THTMLTag;

initialization
  HTMLElementClasses[kTemplateTag] := THTMLTemplateElement;
  HTMLElementClasses[kSlotTag] := TSlotElement;
  for Tag in [kButtonTag, kFieldsetTag, kInputTag, kObjectTag, kOutputTag, kSelectTag, kTextareaTag, kImgTag] do
    HTMLElementClasses[Tag] := THTMLFormAssociatedElement;
end.
