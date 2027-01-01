{ blink.drag_controller - what somebody drags with the mouse from one place of a page to another. After Chromium 150's
  core/page/: drag_controller.*, drag_state.*, and what core/input/ has for it in event_handler.cc and
  mouse_event_manager.cc.
  Copyright (C) 2007-2009 Apple Inc., 2008 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE, and licences/blink-apple.txt.

  What is different here: things are dragged within one page and its frames, not from or to other programs. Marked text
  cannot be dragged yet. A text that is dropped into a field is put where the caret is in it, or at its end. }
unit blink.drag_controller;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure RegisterDrag;

implementation

uses
  SysUtils, blink.blob, blink.css_value_keywords, blink.data_transfer, blink.dom, blink.dom_window, blink.event,
  blink.event_handler, blink.event_loop, blink.focus_controller, blink.form_controls, blink.html_dialogs, blink.heap,
  blink.html_image_element,
  blink.names,
    blink.idl,
  blink.form_state, blink.image_decoder, blink.keyboard_event_manager, blink.layout_object, blink.local_frame,
    blink.markup,
  blink.qualified_name, blink.reflection, blink.script_wrappable, blink.style_engine, blink.computed_style,
  blink.html_elements, blink.v8_binding, url.gurl, url.url_util, url.url_canon, base.strings.string_view;

type
  Kw = TCSSValueID;
  { What somebody pulls at: an element that says that it can be dragged, a link, or a picture. }
  TDragKind = (kNone, kElement, kLink, kImage);

  { All that there is to know about what is being dragged. It belongs to the window of the outermost page. }
  TDrag = class(TScriptWrappable)
  public
    { what is dragged, and what its own events have }
    Source: TElement;
    Given: TDataTransfer;
    { what the pages under it see }
    Shown: TDataObject;
    { what it is over now }
    Target: TElement;
    { it has just come over it }
    HasJustEntered: Boolean;
    Allowed, Operation: TDragOperations;
    { the page under it has said that it takes it }
    IsWanted: Boolean;
    { a field that takes a text by itself }
    Field: TElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TDrag.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Source);
  Visitor.Trace(Given);
  Visitor.Trace(Shown);
  Visitor.Trace(Target);
  Visitor.Trace(Field);
end;

{ --- the events --- }

{ Sends one of the events of dragging, with the place of the mouse and the data. }
function SendDrag(const EventType: UnicodeString; Target, Related: TElement; const Input: TPointerInput;
  Data: TDataTransfer): Boolean;
var
  E: TEvent;
  Shown: TPointerInput;
begin
  if (Target = nil) or not Target.IsConnected or (WindowOf(Target) = nil) then
    Exit(False);
  { An event does not show elements of other documents. }
  if (Related <> nil) and (Related.GetDocument <> Target.GetDocument) then
    Related := nil;
  Shown := Input;
  { The button that is held is not what this event is about. }
  Shown.Button := 0;
  E := MakeEvent(iDragEvent, EventType, Target, Shown, Related);
  { These two only tell what has happened. }
  E.Cancelable := (EventType <> 'dragleave') and (EventType <> 'dragend');
  { A script says here what would happen if it was dropped. It begins with what is usual. }
  if (EventType = 'dragenter') or (EventType = 'dragover') then
    Data.SetUsualDropEffect
  else if EventType = 'dragleave' then
    Data.SetDropEffect('none');
  E.Fields.PutObj('dataTransfer', Data);
  Result := not Target.DispatchEvent(E);
  if EventType = 'dragleave' then
    Data.ResetDropEffect;
end;

{ --- the start --- }

{ Is there text directly in the element? }
function HasOwnText(Element: TElement): Boolean;
var
  Child: TNode;
begin
  Child := Element.FirstChild;
  while Child <> nil do
  begin
    if Child is TText then
      Exit(True);
    Child := Child.NextSibling;
  end;
  Result := False;
end;

{ Can somebody write in the element, because it or one around it has contenteditable? }
function IsEditable(Element: TElement): Boolean;
begin
  while Element <> nil do
  begin
    if IsEditingHost(Element) then
      Exit(True);
    Element := FlatParentElement(Element);
  end;
  Result := False;
end;

{ Goes from the innermost element outwards until one can be dragged. }
function DraggableOf(const Place: TPlace; out Element: TElement): TDragKind;
var
  Node: TNode;
begin
  for Node in Place.Chain do
  begin
    { What has no box cannot be pulled at. }
    if not (Node is TElement) or (LayoutObjectOf(Node) = nil) then
      Continue;
    Element := TElement(Node);
    { a text that somebody writes in is marked, not dragged; and a press opens a list }
    if (Node = Place.Target) and (IsWritable(Element) and (TTextControl(Element).Value <> '') or
      IsEditable(Element) and HasOwnText(Element) or (Element.HTMLTag = kSelectTag) and
      not IsActuallyDisabled(Element)) then
      Exit(TDragKind.kNone);
    { The attribute draggable has become a style. }
    case StyleOf(Element).WebkitUserDrag of
      Kw.kNone: Continue;
      Kw.kElement:
        if not (Element is THTMLImageElement) then
          Exit(TDragKind.kElement);
    else
      ;
    end;
    { Pictures and links can be dragged without having to say so. }
    if Element is THTMLImageElement then
      Exit(TDragKind.kImage);
    if (Element.HTMLTag = kATag) and Element.IsLink then
      Exit(TDragKind.kLink);
  end;
  Element := nil;
  Result := TDragKind.kNone;
end;

{ The HTML of what is dragged. The addresses in it are written in full, as it may be put into a page somewhere else. }
function MarkupOf(Element: TElement): UnicodeString;
var
  Copy_: TNode;

  { It works on a copy, so the page does not change. }
  procedure Resolve(Node: TNode);
  const
    kNames: array[0..2] of THTMLAttr = (kSrcAttr, kHrefAttr, kPosterAttr);
  var
    I: LongInt;
    Child: TNode;
    E: TElement;
  begin
    if Node is TElement then
    begin
      E := TElement(Node);
      for I := 0 to High(kNames) do
        if E.HasAttribute(TQualifiedName(kNames[I])) then
          SetText(E, TQualifiedName(kNames[I]), UrlText(CompleteUrl(Element.GetDocument,
            E.GetAttribute(TQualifiedName(kNames[I])).Text)));
    end;
    Child := Node.FirstChild;
    while Child <> nil do
    begin
      Resolve(Child);
      Child := Child.NextSibling;
    end;
  end;

begin
  Copy_ := Element.CloneNode(True);
  Resolve(Copy_);
  Result := HTMLOf(Copy_, False);
end;

{ The name of the kind of a picture, for the file that is made of it. }
function TypeOfPicture(Kind: TImageKind; IsDrawing: Boolean): UnicodeString;
begin
  if IsDrawing then
    Exit('image/svg+xml');
  case Kind of
    TImageKind.kPng: Result := 'image/png';
    TImageKind.kJpeg: Result := 'image/jpeg';
    TImageKind.kGif: Result := 'image/gif';
    TImageKind.kWebp: Result := 'image/webp';
    TImageKind.kBmp: Result := 'image/bmp';
    TImageKind.kIco: Result := 'image/x-icon';
    TImageKind.kAvif: Result := 'image/avif';
  else
    Result := '';
  end;
end;

{ A picture is dragged as an address, as a file and as HTML. If it is in a link, the address is that of the link. }
procedure WriteImage(Data: TDataObject; Image: THTMLImageElement; const Link: UnicodeString);
var
  Item: TDataItem;
  Bytes: RawByteString;
  Name: UnicodeString;
begin
  if Link <> '' then
    Data.SetData(kUriList, Link)
  else
    Data.SetData(kUriList, UrlText(Image.CurrentUrl));
  { The file has the bytes as they came, if the picture is there at all. }
  if (Image.Resource <> nil) and not Image.Resource.IsBroken and (Image.Resource.Data <> nil) then
  begin
    SetLength(Bytes, Length(Image.Resource.Data));
    Move(Image.Resource.Data[0], Bytes[1], Length(Bytes));
    Name := UTF8Decode(DecodeUrlEscapeSequences(SV(Image.CurrentUrl.ExtractFileName),
      TDecodeUrlMode.kUtf8OrIsomorphic));
    Item := TDataItem.CreateFile(TFile.Create(Bytes, Name, TypeOfPicture(Image.Resource.Info.Kind,
      Image.Resource.IsDrawing), LoopTime div 1000));
    Item.IsOfPage := True;
    { A picture of another site may be seen by the person, but not read by a script. }
    Item.IsHidden := not Image.IsClean;
    Data.Add(Item);
  end;
  Data.SetData(kHtmlText, MarkupOf(Image));
end;

{ What the page on which it is dropped gets. }
function ToOthers(Data: TDataObject; const EffectAllowed: UnicodeString): TDataObject;
var
  Item: TDataItem;
begin
  Result := TDataObject.Create;
  Result.EffectAllowed := EffectAllowed;
  for Item in Data.Items do
    if (Item.AsFile <> nil) and not Item.IsOfPage then
      Result.SetData(kPlainText, Item.AsFile.Name)
    else
      Result.Add(Item);
end;

{ A hand is not quite still when it clicks. Links need the most, as clicking them is so frequent. }
function IsFarEnough(Kind: TDragKind; const Down, Input: TPointerInput): Boolean;
var
  Limit: Double;
begin
  case Kind of
    TDragKind.kImage: Limit := 5;
    TDragKind.kLink: Limit := 40;
  else
    Limit := 3;
  end;
  Result := (Abs(Input.X - Down.X) >= Limit) or (Abs(Input.Y - Down.Y) >= Limit);
end;

{ The mouse has moved with its button down. This decides whether something is dragged from now on, and tells the page
  with dragstart, which can fill in the data or cancel it. }
function StartDrag(Page: TFrame; const Down, Input: TPointerInput): TDragStart;
var
  Element, Around: TElement;
  Kind: TDragKind;
  Drag: TDrag;
  Data: TDataObject;
  Link: UnicodeString;
  Place: TPlace;
  Node: TNode;
begin
  { What counts is where the button went down. }
  Place := PlaceAt(Page, Down.X, Down.Y);
  Kind := DraggableOf(Place, Element);
  if Kind = TDragKind.kNone then
    Exit(TDragStart.kNone);
  if not IsFarEnough(Kind, Down, Input) then
    Exit(TDragStart.kNotYet);
  { The innermost link around that place. }
  Link := '';
  for Node in Place.Chain do
    if (Link = '') and (Node is TElement) then
    begin
      Around := TElement(Node);
      if Around.IsLink then
        Link := UrlAttribute(Around, TQualifiedName(kHrefAttr));
    end;
  { What the browser itself puts in. The script finds it there and can change it. }
  Data := TDataObject.Create;
  if (Element.HTMLTag = kATag) and Element.IsLink and (Link <> '') then
  begin
    Data.SetData(kUriList, Link);
    Data.SetData(kPlainText, Link);
    Data.SetData(kHtmlText, MarkupOf(Element));
  end;
  { A picture without an address is nothing that could be dragged. }
  if Kind = TDragKind.kImage then
  begin
    if THTMLImageElement(Element).CurrentUrl.IsEmpty then
      Exit(TDragStart.kRefused);
    WriteImage(Data, THTMLImageElement(Element), Link);
  end;
  { The page may write into the data while dragstart runs, and never again. }
  Drag := TDrag.Create;
  Page.Window.Parts['drag'] := Drag;
  Drag.Source := Element;
  Drag.Given := TDataTransfer.Create(Data, TDataPolicy.kWritable);
  { Canceled, or the element is gone from the page. }
  if SendDrag('dragstart', Element, nil, Down, Drag.Given) or not Element.IsConnected or
    (WindowOf(Element) = nil) then
  begin
    Drag.Given.Policy := TDataPolicy.kNumb;
    Exit(TDragStart.kRefused);
  end;
  { From now on a script may only see which kinds of data there are, not what is in them. }
  Drag.Given.Policy := TDataPolicy.kTypesReadable;
  Drag.Allowed := Drag.Given.AllowedOperations;
  Drag.Shown := ToOthers(Data, Drag.Given.EffectAllowed);
  { nothing may be done with it }
  if Drag.Allowed = [] then
  begin
    SendDrag('dragend', Element, nil, Input, Drag.Given);
    Drag.Given.Policy := TDataPolicy.kNumb;
    Exit(TDragStart.kRefused);
  end;
  Result := TDragStart.kStarted;
end;

{ --- on the way --- }

{ What is being dragged in this page, or nil. }
function DragOf(Page: TFrame): TDrag; inline;
begin
  Result := TDrag(Page.Window.Parts['drag']);
end;

{ what the page under it sees }
function TransferFor(Drag: TDrag; Policy: TDataPolicy): TDataTransfer;
begin
  Result := TDataTransfer.Create(Drag.Shown, Policy);
  Result.SetAllowed(Drag.Allowed);
end;

{ An event for the element that is dragged, as long as it is in the page. }
procedure TellSource(Drag: TDrag; const EventType: UnicodeString; const Input: TPointerInput);
begin
  if Drag.Source.IsConnected then
    SendDrag(EventType, Drag.Source, nil, Input, Drag.Given);
end;

{ The mouse has moved: tells the element under it, asks whether it would take what is dragged, and with what operation.
  }
procedure MoveDrag(Page: TFrame; const Input: TPointerInput);
var
  Drag: TDrag;
  Before, Target: TElement;
  Data: TDataTransfer;
begin
  Drag := DragOf(Page);
  Target := PlaceAt(Page, Input.X, Input.Y).Target;
  { pages of others are not told }
  if (Target <> nil) and (WindowOf(Drag.Source) <> nil) and
    (WindowOf(Target).Origin <> WindowOf(Drag.Source).Origin) then
    Target := nil;
  Before := Drag.Target;
  Drag.IsWanted := False;
  Drag.Field := nil;
  { Each time a new object: what a script keeps of it is of no use later. }
  Data := TransferFor(Drag, TDataPolicy.kTypesReadable);
  { It is over another element: dragenter for the new one comes before dragleave for the old one. }
  if Before <> Target then
  begin
    if Target <> nil then
    begin
      TellSource(Drag, 'drag', Input);
      Drag.IsWanted := SendDrag('dragenter', Target, Before, Input, Data);
    end;
    if Before <> nil then
      SendDrag('dragleave', Before, Target, Input, Data);
    Drag.HasJustEntered := Target <> nil;
  end
  { Still over the same one: dragover again and again. }
  else if Target <> nil then
  begin
    if not Drag.HasJustEntered then
      TellSource(Drag, 'drag', Input);
    Drag.IsWanted := SendDrag('dragover', Target, nil, Input, Data);
    Drag.HasJustEntered := False;
  end;
  { Now what would happen if it was dropped here. }
  Drag.Target := Target;
  { The page wants it. What it says counts only if the source allows it. }
  if Drag.IsWanted then
  begin
    if Data.HasDropEffect then
      Drag.Operation := Data.DropOperation * Drag.Allowed
    else
    begin
      Data.SetUsualDropEffect;
      Drag.Operation := Data.DropOperation;
    end;
  end
  else
  begin
    Drag.Operation := [];
    { The page has not said anything, but a field takes a text by itself. }
    if (Target <> nil) and IsWritable(Target) and (Drag.Shown.Find(kPlainText) >= 0) then
    begin
      Drag.Field := Target;
      Drag.Operation := [TDragOperation.kCopy] * Drag.Allowed;
    end;
  end;
  { The object is of no use any more, even if a script has kept it. }
  Data.Policy := TDataPolicy.kNumb;
end;

{ The button is let go, or somebody gives up: drop or dragleave for what is under the mouse, and dragend for the source.
  }
procedure EndDrag(Page: TFrame; const Input: TPointerInput; WasDropped: Boolean);
var
  Drag: TDrag;
  Data: TDataTransfer;
  Field: TElement;
begin
  Drag := DragOf(Page);
  { What is under the mouse at the very end counts. }
  if WasDropped then
    MoveDrag(Page, Input);
  { It is dropped on something that takes it. }
  if WasDropped and (Drag.Operation <> []) and (Drag.Target <> nil) then
  begin
    NoteUserAction(WindowOf(Drag.Target));
    Field := Drag.Field;
    if Drag.IsWanted then
    begin
      { Only now the page sees what is in it. }
      Data := TransferFor(Drag, TDataPolicy.kReadable);
      Data.SetDropEffect(NameOf(Drag.Operation));
      { The page has not canceled the event, so the browser does what is usual: a field takes the text. }
      if not SendDrag('drop', Drag.Target, nil, Input, Data) and Drag.Target.IsConnected and
        IsWritable(Drag.Target) and (Drag.Shown.Find(kPlainText) >= 0) then
        Field := Drag.Target;
      Data.Policy := TDataPolicy.kNumb;
    end;
    if (Field <> nil) and Field.IsConnected then
      EditField(Field, 'insertFromDrop', Drag.Shown.Items[Drag.Shown.Find(kPlainText)].Text);
  end
  else
  begin
    { Nobody takes it. }
    Drag.Operation := [];
    if Drag.Target <> nil then
    begin
      TellSource(Drag, 'drag', Input);
      Data := TransferFor(Drag, TDataPolicy.kTypesReadable);
      SendDrag('dragleave', Drag.Target, nil, Input, Data);
      Data.Policy := TDataPolicy.kNumb;
    end;
  end;
  { The source gets to know what has become of it. }
  Drag.Target := nil;
  Drag.Given.SetDropEffect(NameOf(Drag.Operation));
  TellSource(Drag, 'dragend', Input);
  Drag.Given.Policy := TDataPolicy.kNumb;
  Page.Window.Parts['drag'] := nil;
end;

{ The unit for the mouse calls these without knowing this one. }
procedure RegisterDrag;
begin
  StartsDrag := StartDrag;
  DragMoves := MoveDrag;
  DragEnds := EndDrag;
end;

end.
