{ chrome.popup - what the browser shows on top of a page for a while: the choices of a list, a menu, a question, or a
  line of text at the edge. In place of Chromium 150's third_party/blink/renderer/core/page/web_page_popup_impl.*,
  html/forms/internal_popup_menu.*, components/javascript_dialogs/ and chrome/browser/ui/views/status_bubble_views.*.
  Copyright 2012 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  As the toolbar, each of them is a small page of its own without scripts, drawn by the same engine. It stays within the
  window of the browser, since GIOCONDA gives a program only one window.

  A popup knows nothing of what it is for. Whoever opens it looks at Choice once IsDone is set. }
unit chrome.popup;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, ui.platform_window, blink.heap, blink.dom, blink.event, blink.form_state, blink.web_frame_widget;

type
  TPopupItemKind = (kChoice, kHeading, kSeparator);

  { one line of a list or a menu }
  TPopupItem = record
    Kind: TPopupItemKind;
    Text: UnicodeString;
    { what Choice will be }
    Value: UnicodeString;
    IsDisabled, IsSelected, IsIndented: Boolean;
    { of a colour to choose, as styles have it. '' for a text }
    Color: UnicodeString;
  end;
  TPopupItems = array of TPopupItem;

  { which buttons there are }
  TQuestionKind = (kTelling, kAsking, kWriting);

  TPopup = class(TGarbageCollected)
  private
    FWidget: TWebFrameWidget;
    { what can be chosen, and the one that is marked now }
    FChoices: array of TElement;
    FMarked: LongInt;
    FInput: THTMLInputElement;
    FArea: TRect;
    FHasButtons: Boolean;
    constructor Make(const Style, Body: UnicodeString);
    procedure HandleMouse(Listener: TEventListener; Event: TEvent);
    procedure Mark(Index: LongInt; MayScroll: Boolean);
    { from the marked one to the next that can be chosen }
    procedure MarkNext(By: LongInt);
    function IndexOf(Element: TElement): LongInt;
    procedure MeasureIn(Width, Height: LongInt; out Size: TSize);
  public
    { what was chosen, and what was written. '' if it was closed otherwise }
    Choice, Written: UnicodeString;
    IsDone: Boolean;
    { all else has to wait until it is answered }
    IsModal: Boolean;
    { A list or a menu. IsGrid: colours beside each other }
    constructor CreateList(const Items: TPopupItems; const Title: UnicodeString = ''; IsGrid: Boolean = False);
    { a text with buttons under it. Choice is 'yes' for the first }
    constructor CreateQuestion(Kind: TQuestionKind; const Title, Text, Fallback, Yes, No: UnicodeString);
    { a line of text that nobody can press }
    constructor CreateNote(const Text: UnicodeString);
    { a text in place of a page. See PlaceOver }
    constructor CreateNotice(const Title, Text: UnicodeString);
    { a month, whose days can be chosen. Chosen is the day with a mark, or 0 }
    constructor CreateMonth(Year, Month, Chosen: LongInt);
    { a line for what is looked for in the page }
    constructor CreateFind(const Text: UnicodeString);
    procedure Trace(Visitor: TVisitor); override;
    { beside that place, where there is more room: under Anchor or above it, and at least as wide if IsWide }
    procedure PlaceBeside(const Anchor, Bounds: TRect; IsWide: Boolean);
    { in the middle, near the upper edge }
    procedure PlaceAtTop(const Bounds: TRect);
    { in the lower left corner }
    procedure PlaceAtBottom(const Bounds: TRect);
    { all of it }
    procedure PlaceOver(const Bounds: TRect);
    { in the upper right corner }
    procedure PlaceInCorner(const Bounds: TRect);
    { of CreateFind: how many there are, and which one is marked. Nothing is said if nothing was looked for }
    procedure ShowCount(Index, Count: LongInt);
    { what is written in its field now }
    function Text: UnicodeString;
    procedure Handle(const Event: TWindowEvent);
    { marks the choice with that value }
    procedure MarkValue(const Value: UnicodeString);
    { puts the keyboard into its field, if it has one }
    procedure Enter;
    { there is something in it to write in }
    function HasField: Boolean;
    property Area: TRect read FArea;
    property Widget: TWebFrameWidget read FWidget;
  end;

{ what has a meaning in HTML, written so that it has none }
function EscapedForHTML(const Text: UnicodeString): UnicodeString;

implementation

uses
  SysUtils, blink.atomic_string, blink.element_geometry, blink.focus_controller, blink.html_document_parser,
  blink.local_frame, blink.names, blink.qualified_name;

const
  kStyle: UnicodeString =
    'html,body{margin:0;cursor:default;user-select:none;font:13px system-ui,sans-serif;color:#1f1f1f}' +
    'html{overflow:auto}' +
    '#all{display:inline-block;box-sizing:border-box;min-width:100%;border:1px solid #9aa0a6;background:#fff}';
  kListStyle: UnicodeString =
    '.item{padding:4px 12px;white-space:pre}.in{padding-left:28px}.head{padding:4px 12px;font-weight:bold}' +
    '.line{border-top:1px solid #dadce0;margin:4px 0}.off{color:#9aa0a6}.on{background:#1967d2;color:#fff}' +
    '#title{padding:6px 12px;border-bottom:1px solid #dadce0;color:#5f6368}';
  kGridStyle: UnicodeString =
    '#items{display:grid;grid-template-columns:repeat(12,20px);gap:3px;padding:6px}' +
    '.item{width:20px;height:20px;box-sizing:border-box;border:1px solid #9aa0a6}.on{border:2px solid #1967d2}';
  kQuestionStyle: UnicodeString =
    '#all{width:448px;max-width:100%;min-width:0;padding:16px 20px;border-radius:0 0 10px 10px;border-top:none}' +
    'h1{font-size:15px;font-weight:500;margin:0 0 12px;overflow-wrap:anywhere}' +
    'p{margin:0 0 16px;white-space:pre-wrap;overflow-wrap:anywhere;user-select:text;max-height:260px;overflow:auto}' +
    'input{display:block;width:100%;box-sizing:border-box;margin:0 0 16px;padding:6px 8px;border:1px solid #747775;' +
    'border-radius:4px;font:13px system-ui,sans-serif}' +
    '#buttons{display:flex;justify-content:flex-end;gap:8px}' +
    '.item{padding:7px 18px;border-radius:16px;background:#d3e3fd}.on{background:#0b57d0;color:#fff}';
  kNoteStyle: UnicodeString =
    'html,body{overflow:hidden}#all{padding:3px 8px;background:#f1f3f4;border-color:#dadce0;color:#3c4043;font-size:12px;' +
    'white-space:nowrap;min-width:0;max-width:100%;overflow:hidden;text-overflow:ellipsis;vertical-align:top}';
  kNoticeStyle: UnicodeString =
    'body{background:#fff}#all{border:none;padding:18vh 24px 0;text-align:center;color:#3c4043}' +
    'h1{font-size:22px;font-weight:500;margin:0 0 12px}p{font-size:14px;margin:0 auto;max-width:460px;line-height:1.5}';
  kFindStyle: UnicodeString =
    'html,body{overflow:hidden}#all{display:inline-flex;align-items:center;gap:4px;padding:8px;min-width:0;' +
    'border-top:none;border-radius:0 0 8px 8px}input{width:200px;border:none;outline:none;font:14px system-ui,sans-serif}' +
    '#count{min-width:64px;text-align:right;color:#5f6368;padding-right:8px;border-right:1px solid #dadce0}' +
    '.item{width:26px;height:26px;border-radius:13px;text-align:center;line-height:26px;color:#5f6368}' +
    '.on{background:#e8eaed}svg{vertical-align:middle;fill:none;stroke:currentColor;stroke-width:2}';
  kMonthStyle: UnicodeString =
    '#top{display:flex;padding:6px;align-items:center;justify-content:space-between}#top b{padding:0 12px}' +
    '#days{display:grid;grid-template-columns:repeat(7,30px);padding:0 6px 6px;text-align:center;line-height:26px}' +
    '#days i{font-style:normal;color:#5f6368}.item{border-radius:4px;padding:0 6px}#days .item{padding:0}' +
    '.today{font-weight:bold;outline:1px solid #1967d2}.on{background:#1967d2;color:#fff}';

function EscapedForHTML(const Text: UnicodeString): UnicodeString;
begin
  Result := UnicodeStringReplace(Text, '&', '&amp;', [rfReplaceAll]);
  Result := UnicodeStringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := UnicodeStringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

{ Style is added to the rules for all of them, and Body goes into the box with the border. }
constructor TPopup.Make(const Style, Body: UnicodeString);
var
  Frame: TFrame;
  Document: TDocument;
  Element: TElement;
begin
  { it is none of the pages that a script could find }
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  FWidget := TWebFrameWidget.Create(Frame);
  FMarked := -1;
  Document := Frame.Window.Document;
  Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append('<!DOCTYPE html><html><head><style>' + kStyle + Style +
    '</style></head><body><div id="all">' + Body + '</div></body></html>');
  Frame.Window.Parser.Finish;
  { all that can be chosen has a value }
  Element := NextElement(Document, Document);
  while Element <> nil do
  begin
    if Element is THTMLInputElement then FInput := THTMLInputElement(Element)
    else if Element.HasAttribute(kValueAttr) then Insert(Element, FChoices, Length(FChoices));
    Element := NextElement(Element, Document);
  end;
  Document.Listen('mousemove', HandleMouse);
  Document.Listen('click', HandleMouse);
end;

constructor TPopup.CreateList(const Items: TPopupItems; const Title: UnicodeString; IsGrid: Boolean);
var
  Body, Classes: UnicodeString;
  I: SizeInt;
begin
  Body := '';
  if Title <> '' then Body := '<div id="title">' + EscapedForHTML(Title) + '</div>';
  Body := Body + '<div id="items">';
  for I := 0 to High(Items) do
    case Items[I].Kind of
      kSeparator: Body := Body + '<div class="line"></div>';
      kHeading: Body := Body + '<div class="head">' + EscapedForHTML(Items[I].Text) + '</div>';
      kChoice:
        begin
          Classes := 'item';
          if Items[I].IsIndented then Classes := Classes + ' in';
          if Items[I].IsDisabled then Classes := Classes + ' off';
          Body := Body + '<div class="' + Classes + '"';
          if not Items[I].IsDisabled then Body := Body + ' value="' + EscapedForHTML(Items[I].Value) + '"';
          if Items[I].Color <> '' then Body := Body + ' style="background:' + Items[I].Color + '"';
          { an empty line is as high as the others }
          if (Items[I].Text = '') and not IsGrid then Body := Body + '>&nbsp;</div>'
          else Body := Body + '>' + EscapedForHTML(Items[I].Text) + '</div>';
        end;
    end;
  Body := Body + '</div>';
  if IsGrid then Make(kGridStyle, Body) else Make(kListStyle, Body);
  for I := 0 to High(Items) do
    if Items[I].IsSelected then MarkValue(Items[I].Value);
end;

constructor TPopup.CreateQuestion(Kind: TQuestionKind; const Title, Text, Fallback, Yes, No: UnicodeString);
var
  Body: UnicodeString;
begin
  Body := '<h1>' + EscapedForHTML(Title) + '</h1>';
  if Text <> '' then Body := Body + '<p>' + EscapedForHTML(Text) + '</p>';
  if Kind = kWriting then Body := Body + '<input spellcheck="false" autocomplete="off">';
  Body := Body + '<div id="buttons"><div class="item" value="yes">' + EscapedForHTML(Yes) + '</div>';
  if Kind <> kTelling then Body := Body + '<div class="item" value="">' + EscapedForHTML(No) + '</div>';
  Make(kQuestionStyle, Body + '</div>');
  if FInput <> nil then FInput.SetValue(Fallback);
  FHasButtons := True;
  IsModal := True;
  Mark(0, False);
end;

constructor TPopup.CreateNote(const Text: UnicodeString);
begin
  Make(kNoteStyle, EscapedForHTML(Text));
end;

constructor TPopup.CreateNotice(const Title, Text: UnicodeString);
begin
  Make(kNoticeStyle, '<h1>' + EscapedForHTML(Title) + '</h1><p>' + EscapedForHTML(Text) + '</p>');
end;

constructor TPopup.CreateMonth(Year, Month, Chosen: LongInt);
const
  kDays: array[1..7] of UnicodeString = ('Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa');
var
  Body, Day: UnicodeString;
  Name: UnicodeString;
  I: LongInt;
begin
  Name := UnicodeString(DefaultFormatSettings.LongMonthNames[Month]) + ' ' + UnicodeString(IntToStr(Year));
  Body := '<div id="top"><span class="item" value="back">&lt;</span><b>' + EscapedForHTML(Name) +
    '</b><span class="item" value="on">&gt;</span></div><div id="days">';
  for I := 1 to 7 do Body := Body + '<i>' + kDays[I] + '</i>';
  { the first week begins with the days of the month before, which stay empty }
  for I := 2 to DayOfWeek(EncodeDate(Year, Month, 1)) do Body := Body + '<i></i>';
  for I := 1 to MonthDays[IsLeapYear(Year), Month] do
  begin
    Day := UnicodeString(IntToStr(I));
    Body := Body + '<div class="item" value="' + Day + '">' + Day + '</div>';
  end;
  Make(kMonthStyle, Body + '</div>');
  if Chosen > 0 then MarkValue(UnicodeString(IntToStr(Chosen)));
end;

constructor TPopup.CreateFind(const Text: UnicodeString);

  function Button(const Value, Path: UnicodeString): UnicodeString;
  begin
    Result := '<div class="item" value="' + Value + '"><svg width="16" height="16"><path d="' + Path +
      '"/></svg></div>';
  end;

begin
  Make(kFindStyle, '<input spellcheck="false" autocomplete="off"><span id="count"></span>' +
    Button('previous', 'M3 11l5-5 5 5') + Button('next', 'M3 5l5 5 5-5') + Button('close', 'M4 4l8 8M12 4l-8 8'));
  FInput.SetValue(Text);
end;

procedure TPopup.Trace(Visitor: TVisitor);
var
  Element: TElement;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FWidget);
  Visitor.Trace(FInput);
  for Element in FChoices do Visitor.Trace(Element);
end;

{ which of the choices it is in, or -1 }
function TPopup.IndexOf(Element: TElement): LongInt;
begin
  while (Element <> nil) and not Element.HasAttribute(kValueAttr) do Element := FlatParentElement(Element);
  for Result := 0 to High(FChoices) do
    if FChoices[Result] = Element then Exit;
  Result := -1;
end;

procedure TPopup.Mark(Index: LongInt; MayScroll: Boolean);
var
  Old: UnicodeString;
begin
  if Index = FMarked then Exit;
  if FMarked >= 0 then
  begin
    Old := FChoices[FMarked].GetAttribute(kClassAttr).Text;
    FChoices[FMarked].SetAttribute(kClassAttr, TAtomicString.Create(Copy(Old, 1, Length(Old) - 3)));
  end;
  FMarked := Index;
  if Index < 0 then Exit;
  FChoices[Index].SetAttribute(kClassAttr, TAtomicString.Create(FChoices[Index].GetAttribute(kClassAttr).Text + ' on'));
  if MayScroll then ScrollIntoView(FChoices[Index], 'nearest', 'nearest');
end;

procedure TPopup.MarkNext(By: LongInt);
var
  Index: LongInt;
begin
  if FChoices = nil then Exit;
  Index := FMarked + By;
  if (FMarked < 0) and (By < 0) then Index := High(FChoices);
  { buttons go round, and lists end }
  if FHasButtons then Index := (Index + Length(FChoices)) mod Length(FChoices)
  else if Index > High(FChoices) then Index := High(FChoices)
  else if Index < 0 then Index := 0;
  Mark(Index, True);
end;

procedure TPopup.MarkValue(const Value: UnicodeString);
var
  I: LongInt;
begin
  for I := 0 to High(FChoices) do
    if FChoices[I].GetAttribute(kValueAttr).Text = Value then
    begin
      Mark(I, True);
      Exit;
    end;
end;

procedure TPopup.HandleMouse(Listener: TEventListener; Event: TEvent);
var
  Index: LongInt;
begin
  if not (Event.Target is TElement) then Exit;
  Index := IndexOf(TElement(Event.Target));
  if Index < 0 then Exit;
  Mark(Index, False);
  if (Event.EventType <> 'click') or (Event.Fields.FieldInt('button') <> 0) then Exit;
  Choice := FChoices[Index].GetAttribute(kValueAttr).Text;
  if FInput <> nil then Written := FInput.Value;
  IsDone := True;
end;

procedure TPopup.Handle(const Event: TWindowEvent);
const
  kPage = 10;
begin
  if Event.Kind <> kKeyDown then
  begin
    FWidget.Handle(Event, FArea.X, FArea.Y);
    Exit;
  end;
  if Event.Key = 'Escape' then IsDone := True
  else if Event.Key = 'Enter' then
  begin
    if FMarked >= 0 then Choice := FChoices[FMarked].GetAttribute(kValueAttr).Text;
    if FInput <> nil then Written := FInput.Value;
    IsDone := True;
  end
  else if Event.Key = 'Tab' then
  begin
    if FHasButtons then
      if kWithShift in Event.Modifiers then MarkNext(-1) else MarkNext(1);
  end
  { somebody is writing }
  else if FInput <> nil then FWidget.Handle(Event, FArea.X, FArea.Y)
  else if (Event.Key = 'ArrowUp') or (Event.Key = 'ArrowLeft') then MarkNext(-1)
  else if (Event.Key = 'ArrowDown') or (Event.Key = 'ArrowRight') then MarkNext(1)
  else if Event.Key = 'PageUp' then MarkNext(-kPage)
  else if Event.Key = 'PageDown' then MarkNext(kPage)
  else if Event.Key = 'Home' then MarkNext(-Length(FChoices))
  else if Event.Key = 'End' then MarkNext(Length(FChoices))
  { space presses what is marked }
  else if (Event.Key = ' ') and (FMarked >= 0) then
  begin
    Choice := FChoices[FMarked].GetAttribute(kValueAttr).Text;
    IsDone := True;
  end;
end;

procedure TPopup.Enter;
begin
  if FInput = nil then Exit;
  Focus(FInput);
  FInput.Select(0, Length(FInput.Value));
end;

function TPopup.HasField: Boolean;
begin
  Result := FInput <> nil;
end;

{ how large it wants to be, if there is so much room }
procedure TPopup.MeasureIn(Width, Height: LongInt; out Size: TSize);
var
  All: TElement;
  Box: TRectF;
begin
  { nearly nothing at first, so that nothing is as wide as the page only because the page is }
  FWidget.Resize(Width, Height);
  All := FWidget.Frame.Window.Document.GetElementById(TAtomicString.Create('all'));
  All.SetAttribute(kStyleAttr, TAtomicString.Create('min-width:0'));
  Box := BoundingClientRect(All);
  All.RemoveAttribute(kStyleAttr);
  Size := TSize.Create(Trunc(Box.Width + 0.99), Trunc(Box.Height + 0.99));
end;

procedure TPopup.PlaceBeside(const Anchor, Bounds: TRect; IsWide: Boolean);
const
  { how wide a scroll bar is, which lies over the text }
  kBar = 15;
var
  Size: TSize;
  Below, Above, X, Y, Width, Height: LongInt;
begin
  MeasureIn(Bounds.Width, Bounds.Height, Size);
  Below := Bounds.Bottom - Anchor.Bottom;
  Above := Anchor.Y - Bounds.Y;
  Width := Size.Width;
  Height := Size.Height;
  if (Height > Below) and (Above > Below) then
  begin
    if Height > Above then Height := Above;
    Y := Anchor.Y - Height;
  end
  else
  begin
    if Height > Below then Height := Below;
    Y := Anchor.Bottom;
  end;
  if Height < Size.Height then Inc(Width, kBar);
  if IsWide and (Width < Anchor.Width) then Width := Anchor.Width;
  if Width > Bounds.Width then Width := Bounds.Width;
  X := Anchor.X;
  if X + Width > Bounds.Right then X := Bounds.Right - Width;
  if X < Bounds.X then X := Bounds.X;
  FArea := TRect.Create(X, Y, Width, Height);
  FWidget.Resize(Width, Height);
  if FMarked >= 0 then ScrollIntoView(FChoices[FMarked], 'nearest', 'nearest');
end;

procedure TPopup.PlaceAtTop(const Bounds: TRect);
var
  Size: TSize;
begin
  MeasureIn(Bounds.Width, Bounds.Height, Size);
  if Size.Height > Bounds.Height then Size.Height := Bounds.Height;
  FArea := TRect.Create(Bounds.X + (Bounds.Width - Size.Width) div 2, Bounds.Y, Size.Width, Size.Height);
  FWidget.Resize(Size.Width, Size.Height);
end;

procedure TPopup.PlaceInCorner(const Bounds: TRect);
var
  Size: TSize;
  X: LongInt;
begin
  MeasureIn(Bounds.Width, Bounds.Height, Size);
  { beside the scroll bar of the page }
  X := Bounds.Right - Size.Width - 24;
  if X < Bounds.X then X := Bounds.X;
  FArea := TRect.Create(X, Bounds.Y, Size.Width, Size.Height);
  FWidget.Resize(Size.Width, Size.Height);
end;

procedure TPopup.ShowCount(Index, Count: LongInt);
var
  Said: UnicodeString;
begin
  Said := '';
  if Text <> '' then Said := UnicodeString(IntToStr(Index)) + '/' + UnicodeString(IntToStr(Count));
  FWidget.Frame.Window.Document.GetElementById(TAtomicString.Create('count')).SetTextContent(Said);
end;

function TPopup.Text: UnicodeString;
begin
  if FInput = nil then Result := '' else Result := FInput.Value;
end;

procedure TPopup.PlaceOver(const Bounds: TRect);
begin
  FArea := Bounds;
  FWidget.Resize(Bounds.Width, Bounds.Height);
end;

procedure TPopup.PlaceAtBottom(const Bounds: TRect);
var
  Size: TSize;
begin
  MeasureIn(Bounds.Width * 2 div 3, Bounds.Height, Size);
  FArea := TRect.Create(Bounds.X, Bounds.Bottom - Size.Height, Size.Width, Size.Height);
  FWidget.Resize(Size.Width, Size.Height);
end;

end.
