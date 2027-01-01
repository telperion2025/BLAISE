{ chrome.toolbar - the tabs, the buttons and the line with the address at the top of the window. In place of Chromium
  150's chrome/browser/ui/views/tabs/tab_strip.*, toolbar/toolbar_view.* and location_bar/location_bar_view.*. Copyright
  2012 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: it is a page itself, written in HTML and drawn by the same engine as all others, so it looks
  the same on each system and needs nothing of theirs. It has no scripts. The browser listens to its events and changes
  its elements directly. What somebody wants is told to OnCommand; how all is now comes with Show. }
unit chrome.toolbar;

{$mode delphi}{$H+}

interface

uses
  blink.heap, blink.dom, blink.event, blink.form_state, blink.local_frame, blink.web_frame_widget;

const
  { how high it is }
  kToolbarHeight = 80;

type
  { what somebody wants. Number is that of a tab }
  TToolbarCommand = (kGoBack, kGoForward, kGoReload, kGoStop, kGoTo, kNewTab, kCloseTab, kSelectTab, kLeaveAddress);

  { one tab as it is seen }
  TTabLook = record
    Title: UnicodeString;
    { of its small picture, or '' }
    Icon: UnicodeString;
    IsLoading: Boolean;
  end;

  TToolbarLook = record
    Tabs: array of TTabLook;
    Selected: LongInt;
    { of the page that is seen }
    Address: UnicodeString;
    CanGoBack, CanGoForward: Boolean;
    { what a mouse that is over a link would lead to, and the like. '' for nothing }
    Status: UnicodeString;
  end;

  TToolbar = class(TGarbageCollected)
  private
    FWidget: TWebFrameWidget;
    FAddress: THTMLInputElement;
    { as it was told last, so that only what is new changes }
    FLook: TToolbarLook;
    FHasLook: Boolean;
    { somebody is writing in the line with the address }
    FIsEditing: Boolean;
    procedure ShowTabs(const Look: TToolbarLook);
    procedure HandlePress(Listener: TEventListener; Event: TEvent);
    procedure HandleClick(Listener: TEventListener; Event: TEvent);
    procedure HandleKey(Listener: TEventListener; Event: TEvent);
    procedure HandleInput(Listener: TEventListener; Event: TEvent);
    procedure HandleFocus(Listener: TEventListener; Event: TEvent);
    procedure HandleBlur(Listener: TEventListener; Event: TEvent);
    procedure Tell(Command: TToolbarCommand; Number: LongInt = -1; const Text: UnicodeString = '');
  public
    OnCommand: procedure(Command: TToolbarCommand; Number: LongInt; const Text: UnicodeString) of object;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    procedure Show(const Look: TToolbarLook);
    { puts the keyboard into the line with the address, with all of it marked }
    procedure EditAddress;
    { shows the address of the page again }
    procedure ResetAddress;
    property Widget: TWebFrameWidget read FWidget;
  end;

implementation

uses
  SysUtils, blink.atomic_string, blink.focus_controller,
  blink.html_document_parser, blink.names, blink.qualified_name;

const
  { The pictures are lines on a field of 24 by 24. }
  kPage: UnicodeString =
    '<!DOCTYPE html><html><head><style>' +
    'html,body{margin:0;height:100%;overflow:hidden;cursor:default;user-select:none;font:13px system-ui,sans-serif;' +
    'color:#1f1f1f;background:#fff}' +
    '#tabs{display:flex;height:38px;background:#dfe3ea;padding:0 6px;align-items:flex-end;overflow:hidden}' +
    '.tab{display:flex;align-items:center;flex:0 1 230px;min-width:34px;height:32px;margin-right:2px;' +
    'padding:0 6px 0 10px;border-radius:10px 10px 0 0;box-sizing:border-box;overflow:hidden}' +
    '.tab:hover{background:#eceff4}' +
    '.tab.selected{background:#fff}' +
    '.tab img{width:16px;height:16px;margin-right:8px;flex:none}' +
    '.tab .busy{width:10px;height:10px;margin:0 11px 0 3px;border-radius:50%;background:#7a8aa8;flex:none}' +
    '.tab span{flex:1 1 0;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
    '.close{flex:none;width:20px;height:20px;border-radius:50%;margin-left:4px}' +
    '.close:hover{background:#c9ced8}' +
    'svg{display:block;fill:none;stroke:#474747;stroke-width:2;pointer-events:none}' +
    '#new{flex:none;width:28px;height:28px;margin:0 0 3px 4px;border-radius:50%}' +
    '#new:hover{background:#cbd1dc}' +
    '#bar{display:flex;height:41px;align-items:center;padding:0 8px;border-bottom:1px solid #dadce0}' +
    '.button{flex:none;width:32px;height:32px;margin-right:4px;border-radius:50%}' +
    '.button:hover{background:#e8eaed}' +
    '.button.off{opacity:.3;background:none}' +
    '#address{flex:1 1 0;min-width:0;height:32px;box-sizing:border-box;border:2px solid transparent;' +
    'border-radius:16px;background:#e9eef6;padding:0 14px;font:14px system-ui,sans-serif;color:#1f1f1f;outline:none;' +
    'user-select:text}' +
    '#address:focus{background:#fff;border-color:#0b57d0}' +
    '</style></head><body><div id="tabs"></div><div id="bar">' +
    '<div id="back" class="button off"><svg width="32" height="32"><path d="M22 16H11M16 10.5L10.5 16l5.5 5.5"/></svg>' +
    '</div>' +
    '<div id="forward" class="button off"><svg width="32" height="32"><path d="M10 16h11M16 10.5l5.5 5.5-5.5 5.5"/>' +
    '</svg></div>' +
    '<div id="reload" class="button"><svg width="32" height="32"><path d="M21.5 13A6.5 6.5 0 1 0 22.5 17M22 9.5V13.5H18"/>' +
    '</svg></div>' +
    '<div id="stop" class="button" hidden><svg width="32" height="32"><path d="M11 11l10 10M21 11l-10 10"/></svg></div>' +
    '<input id="address" spellcheck="false" autocomplete="off" placeholder="Type an address or what to search for">' +
    '</div></body></html>';
  kCloseIcon: UnicodeString = '<svg width="20" height="20"><path d="M6.5 6.5l7 7M13.5 6.5l-7 7"/></svg>';
  kNewIcon: UnicodeString = '<svg width="28" height="28"><path d="M14 8.5v11M8.5 14h11"/></svg>';

{ what has a meaning in HTML, written so that it has none }
function Escaped(const Text: UnicodeString): UnicodeString;
begin
  Result := UnicodeStringReplace(Text, '&', '&amp;', [rfReplaceAll]);
  Result := UnicodeStringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := UnicodeStringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

constructor TToolbar.Create;
var
  Frame: TFrame;
  Document: TDocument;
begin
  { it is none of the pages that a script could find }
  Frame := TFrame.Create(nil, nil, '');
  Frame.LeaveGroup;
  FWidget := TWebFrameWidget.Create(Frame);
  { the empty page that each frame begins with goes, and this comes in its place }
  Document := Frame.Window.Document;
  Document.ReplaceAll(nil);
  OpenDocument(Frame.Window);
  Frame.Window.Parser.Append(kPage);
  Frame.Window.Parser.Finish;
  FAddress := Document.GetElementById(TAtomicString.Create('address')) as THTMLInputElement;
  Document.Listen('mousedown', HandlePress);
  Document.Listen('click', HandleClick);
  Document.Listen('auxclick', HandleClick);
  FAddress.Listen('keydown', HandleKey);
  FAddress.Listen('input', HandleInput);
  FAddress.Listen('focus', HandleFocus);
  FAddress.Listen('blur', HandleBlur);
end;

procedure TToolbar.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FWidget);
  Visitor.Trace(FAddress);
end;

procedure TToolbar.Tell(Command: TToolbarCommand; Number: LongInt; const Text: UnicodeString);
begin
  if Assigned(OnCommand) then OnCommand(Command, Number, Text);
end;

{ The nearest element around the one that was hit which has the name Name. nil if there is none. }
function Around(Event: TEvent; const Name: TQualifiedName): TElement;
begin
  if not (Event.Target is TElement) then Exit(nil);
  Result := TElement(Event.Target);
  while (Result <> nil) and not Result.HasAttribute(Name) do Result := FlatParentElement(Result);
end;

{ A tab is chosen as soon as the button goes down, not only with the click. }
procedure TToolbar.HandlePress(Listener: TEventListener; Event: TEvent);
var
  Tab: TElement;
begin
  if Event.Fields.FieldInt('button') <> 0 then Exit;
  Tab := Around(Event, kValueAttr);
  { the cross in a tab closes it, and does not choose it before }
  if (Tab <> nil) and not TElement(Event.Target).HasAttribute(kTitleAttr) and (Tab <> FAddress) then
    Tell(kSelectTab, StrToIntDef(Tab.GetAttribute(kValueAttr).Text, 0));
end;

procedure TToolbar.HandleClick(Listener: TEventListener; Event: TEvent);
var
  Element, Tab: TElement;
  Id: UnicodeString;
begin
  Tab := Around(Event, kValueAttr);
  if Tab = FAddress then Exit;
  if Tab <> nil then
  begin
    { its cross, or anywhere on it with the middle button }
    if (Event.Fields.FieldInt('button') = 1) or
      (Event.Fields.FieldInt('button') = 0) and TElement(Event.Target).HasAttribute(kTitleAttr) then
      Tell(kCloseTab, StrToIntDef(Tab.GetAttribute(kValueAttr).Text, 0));
    Exit;
  end;
  Element := Around(Event, kIdAttr);
  if (Element = nil) or (Event.Fields.FieldInt('button') <> 0) then Exit;
  Id := Element.GetAttribute(kIdAttr).Text;
  if Id = 'back' then Tell(kGoBack)
  else if Id = 'forward' then Tell(kGoForward)
  else if Id = 'reload' then Tell(kGoReload)
  else if Id = 'stop' then Tell(kGoStop)
  else if Id = 'new' then Tell(kNewTab);
end;

procedure TToolbar.HandleKey(Listener: TEventListener; Event: TEvent);
var
  Key: UnicodeString;
begin
  Key := Event.Fields.FieldText('key');
  if Key = 'Enter' then
  begin
    FIsEditing := False;
    Tell(kGoTo, -1, FAddress.Value);
  end
  else if Key = 'Escape' then
  begin
    { the first time it takes back what was written, the second time it leaves }
    if FIsEditing and (FAddress.Value <> FLook.Address) then
    begin
      ResetAddress;
      FAddress.Select(0, Length(FAddress.Value));
    end
    else
      Tell(kLeaveAddress);
  end;
end;

procedure TToolbar.HandleInput(Listener: TEventListener; Event: TEvent);
begin
  FIsEditing := True;
end;

procedure TToolbar.HandleFocus(Listener: TEventListener; Event: TEvent);
begin
  FAddress.Select(0, Length(FAddress.Value));
end;

{ What was written stays there; the mark goes. }
procedure TToolbar.HandleBlur(Listener: TEventListener; Event: TEvent);
begin
  FAddress.Select(0, 0);
end;

procedure TToolbar.EditAddress;
begin
  Focus(FAddress);
  FAddress.Select(0, Length(FAddress.Value));
end;

procedure TToolbar.ResetAddress;
begin
  FIsEditing := False;
  FAddress.SetValue(FLook.Address);
end;

{ Writes all tabs anew. They are few, and this happens only when something about them has changed. }
procedure TToolbar.ShowTabs(const Look: TToolbarLook);
var
  Text: UnicodeString;
  I: SizeInt;
  Tabs: TElement;
  Fragment: TDocumentFragment;
begin
  Text := '';
  for I := 0 to High(Look.Tabs) do
  begin
    Text := Text + '<div class="tab';
    if I = Look.Selected then Text := Text + ' selected';
    Text := Text + '" value="' + UnicodeString(IntToStr(I)) + '">';
    if Look.Tabs[I].IsLoading then Text := Text + '<i class="busy"></i>'
    else if Look.Tabs[I].Icon <> '' then Text := Text + '<img src="' + Escaped(Look.Tabs[I].Icon) + '">';
    Text := Text + '<span>' + Escaped(Look.Tabs[I].Title) + '</span><div class="close" title="Close">' + kCloseIcon +
      '</div></div>';
  end;
  Text := Text + '<div id="new">' + kNewIcon + '</div>';
  Tabs := FWidget.Frame.Window.Document.GetElementById(TAtomicString.Create('tabs'));
  Fragment := TDocumentFragment.Create(Tabs.GetDocument);
  ParseHTMLFragment(Text, Fragment, Tabs, False, False);
  Tabs.ReplaceAll(Fragment);
end;

function SameTabs(const A, B: TToolbarLook): Boolean;
var
  I: SizeInt;
begin
  Result := (Length(A.Tabs) = Length(B.Tabs)) and (A.Selected = B.Selected);
  for I := 0 to High(A.Tabs) do
    Result := Result and (A.Tabs[I].Title = B.Tabs[I].Title) and (A.Tabs[I].Icon = B.Tabs[I].Icon) and
      (A.Tabs[I].IsLoading = B.Tabs[I].IsLoading);
end;

procedure TToolbar.Show(const Look: TToolbarLook);

  procedure Put(const Id: UnicodeString; const Name: TQualifiedName; const Value: UnicodeString; IsThere: Boolean = True);
  var
    Element: TElement;
  begin
    Element := FWidget.Frame.Window.Document.GetElementById(TAtomicString.Create(Id));
    if not IsThere then
    begin
      if Element.HasAttribute(Name) then Element.RemoveAttribute(Name);
    end
    else if not Element.HasAttribute(Name) or (Element.GetAttribute(Name).Text <> Value) then
      Element.SetAttribute(Name, TAtomicString.Create(Value));
  end;

const
  kClasses: array[Boolean] of UnicodeString = ('button off', 'button');
var
  IsNewPage, IsLoading: Boolean;
begin
  if not FHasLook or not SameTabs(Look, FLook) then ShowTabs(Look);
  IsNewPage := not FHasLook or (Look.Address <> FLook.Address) or (Look.Selected <> FLook.Selected);
  IsLoading := (Look.Selected >= 0) and (Look.Selected <= High(Look.Tabs)) and Look.Tabs[Look.Selected].IsLoading;
  Put('back', kClassAttr, kClasses[Look.CanGoBack]);
  Put('forward', kClassAttr, kClasses[Look.CanGoForward]);
  Put('reload', kHiddenAttr, '', IsLoading);
  Put('stop', kHiddenAttr, '', not IsLoading);
  FLook := Look;
  FHasLook := True;
  { what somebody is writing is not taken away }
  if IsNewPage and not FIsEditing then ResetAddress;
end;

end.
