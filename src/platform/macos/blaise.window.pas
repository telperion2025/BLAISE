{ blaise.window - windows of macOS. There is one unit of this name for each system, with the same interface: see
  ui.platform_window. Parts are after Chromium 150's components/remote_cocoa/app_shim/bridged_content_view.mm and
  ui/events/keycodes/keyboard_code_conversion_mac.mm. Copyright 2012 and 2018 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  macOS calls methods of a view for all that happens to a window. Here they only write down what it was, and Next gives
  it to whoever asks. There is one exception: while somebody changes the size of the window,
    macOS keeps the program inside
  one call until the mouse is let go, and the browser draws from there.

  The view keeps a copy of the picture, as macOS asks for it when it wants to have it.

  Everything else that is made on the way belongs to a pool, which is emptied each time. }
unit blaise.window;

{$mode delphi}{$H+}
{$modeswitch objectivec2}

interface

uses
  ui.platform_window;

{ A window of that size in pixels of a style sheet, at a place that the system chooses. nil if there is no desktop to
  have it on, and Why says what is wrong. }
function OpenWindow(const Title: UnicodeString; Width, Height: LongInt; out Why: RawByteString): TPlatformWindow;

implementation

uses
  gfx.geometry, blaise.cocoa, blaise.platform, ui.keycode_converter;

{$linkframework Cocoa}

const
  { how far a page scrolls with one step of a wheel that has steps, as in Chromium there }
  kWheelStep = 40;
  kTextKind = 'public.utf8-plain-text';
  kWaitMode = 'kCFRunLoopDefaultMode';

type
  TCocoaWindow = class;

  TBlaiseView = objcclass(NSView, NSTextInputClientProtocol)
  public
    Owner: TCocoaWindow;
    function isFlipped: ObjCBOOL; override;
    function isOpaque: ObjCBOOL; override;
    function acceptsFirstResponder: ObjCBOOL; override;
    function acceptsFirstMouse(Event: NSEvent): ObjCBOOL; override;
    procedure drawRect(Dirty: NSRect); override;
    procedure resetCursorRects; override;
    procedure mouseDown(Event: NSEvent); message 'mouseDown:';
    procedure mouseUp(Event: NSEvent); message 'mouseUp:';
    procedure mouseMoved(Event: NSEvent); message 'mouseMoved:';
    procedure mouseDragged(Event: NSEvent); message 'mouseDragged:';
    procedure rightMouseDown(Event: NSEvent); message 'rightMouseDown:';
    procedure rightMouseUp(Event: NSEvent); message 'rightMouseUp:';
    procedure rightMouseDragged(Event: NSEvent); message 'rightMouseDragged:';
    procedure otherMouseDown(Event: NSEvent); message 'otherMouseDown:';
    procedure otherMouseUp(Event: NSEvent); message 'otherMouseUp:';
    procedure otherMouseDragged(Event: NSEvent); message 'otherMouseDragged:';
    procedure mouseExited(Event: NSEvent); message 'mouseExited:';
    procedure scrollWheel(Event: NSEvent); message 'scrollWheel:';
    procedure keyDown(Event: NSEvent); message 'keyDown:';
    procedure keyUp(Event: NSEvent); message 'keyUp:';
    procedure flagsChanged(Event: NSEvent); message 'flagsChanged:';
    function performKeyEquivalent(Event: NSEvent): ObjCBOOL; message 'performKeyEquivalent:';
    { of NSTextInputClient }
    procedure insertText_replacementRange(Text: id; Replaced: NSRange);
    procedure doCommandBySelector(Selector: SEL);
    procedure setMarkedText_selectedRange_replacementRange(Text: id; Selected, Replaced: NSRange);
    procedure unmarkText;
    function selectedRange: NSRange;
    function markedRange: NSRange;
    function hasMarkedText: ObjCBOOL;
    function attributedSubstringForProposedRange_actualRange(Range: NSRange; Actual: PNSRange): NSAttributedString;
    function validAttributesForMarkedText: NSArray;
    function firstRectForCharacterRange_actualRange(Range: NSRange; Actual: PNSRange): NSRect;
    function characterIndexForPoint(Place: NSPoint): NSUInteger;
  end;

  { It hears of what happens to the window as a whole. }
  TBlaiseDelegate = objcclass(NSObject)
  public
    Owner: TCocoaWindow;
    function windowShouldClose(Sender: id): ObjCBOOL; message 'windowShouldClose:';
    procedure windowDidResize(Note: NSNotification); message 'windowDidResize:';
    procedure windowDidChangeBackingProperties(Note: NSNotification); message 'windowDidChangeBackingProperties:';
    procedure windowDidBecomeKey(Note: NSNotification); message 'windowDidBecomeKey:';
    procedure windowDidResignKey(Note: NSNotification); message 'windowDidResignKey:';
    function applicationShouldTerminate(Sender: id): NSUInteger; message 'applicationShouldTerminate:';
  end;

  TCocoaWindow = class(TPlatformWindow)
  private
    FApplication: NSApplication;
    FWindow: NSWindow;
    FView: TBlaiseView;
    FDelegate: TBlaiseDelegate;
    { what has happened and has not yet been given to anybody, from FFirst on }
    FEvents: array of TWindowEvent;
    FFirst: SizeInt;
    { the picture, as large as the window }
    FPicture: array of LongWord;
    FSpace: Pointer;
    FCursor: TWindowCursor;
    { with Control the left button counts as the right one, also when it comes up }
    FIsRightButton: Boolean;
    { somebody holds the edge of the window }
    FIsHeld: Boolean;
    { what the key gives that goes down just now, and whether an input method has kept it for itself }
    FTyped: UnicodeString;
    FIsComposing: Boolean;
    procedure Add(const Event: TWindowEvent);
    procedure AddKind(Kind: TWindowEventKind);
    procedure TakeSize;
    procedure TakeMouse(Kind: TWindowEventKind; Button: LongInt; Source: NSEvent);
    procedure TakeWheel(Source: NSEvent);
    procedure TakeKey(Kind: TWindowEventKind; Source: NSEvent);
    procedure TakeModifier(Source: NSEvent);
    procedure MakeMenu;
    procedure Draw;
  public
    constructor Create(const Title: UnicodeString; AWidth, AHeight: LongInt);
    destructor Destroy; override;
    function Next(out Event: TWindowEvent): Boolean; override;
    function Socket: TPlatformSocket; override;
    procedure Show(Pixels: Pointer; Stride: LongInt; const Area: TRect); override;
    procedure SetTitle(const Title: UnicodeString); override;
    procedure SetCursor(Cursor: TWindowCursor); override;
    function ClipboardText: UnicodeString; override;
    procedure SetClipboardText(const Text: UnicodeString); override;
  end;

function HeldKeys(Flags: NSUInteger): TWindowModifiers;
begin
  Result := [];
  if Flags and NSShiftKeyMask <> 0 then Include(Result, kWithShift);
  if Flags and NSControlKeyMask <> 0 then Include(Result, kWithControl);
  if Flags and NSAlternateKeyMask <> 0 then Include(Result, kWithAlt);
  if Flags and NSCommandKeyMask <> 0 then Include(Result, kWithMeta);
end;

{ --- the view --- }

function TBlaiseView.isFlipped: ObjCBOOL;
begin
  { rows are counted from above }
  Result := True;
end;

function TBlaiseView.isOpaque: ObjCBOOL;
begin
  Result := True;
end;

function TBlaiseView.acceptsFirstResponder: ObjCBOOL;
begin
  { it gets the keys }
  Result := True;
end;

function TBlaiseView.acceptsFirstMouse(Event: NSEvent): ObjCBOOL;
begin
  { a click that brings the window to the front does nothing else }
  Result := False;
end;

procedure TBlaiseView.drawRect(Dirty: NSRect);
begin
  Owner.Draw;
end;

procedure TBlaiseView.resetCursorRects;
var
  Shape: NSCursor;
  Nowhere: NSPoint;
  One: NSSize;
begin
  case Owner.FCursor of
    kCursorHand: Shape := NSCursor.pointingHandCursor;
    kCursorText: Shape := NSCursor.IBeamCursor;
    kCursorVerticalText: Shape := NSCursor.IBeamCursorForVerticalLayout;
    kCursorCross: Shape := NSCursor.crosshairCursor;
    kCursorMove: Shape := NSCursor.openHandCursor;
    kCursorNotAllowed: Shape := NSCursor.operationNotAllowedCursor;
    kCursorColumnResize, kCursorEastWest: Shape := NSCursor.resizeLeftRightCursor;
    kCursorRowResize, kCursorNorthSouth: Shape := NSCursor.resizeUpDownCursor;
    kCursorNone:
    begin
      One.width := 1;
      One.height := 1;
      Nowhere.x := 0;
      Nowhere.y := 0;
      Shape := NSCursor(NSCursor.alloc).initWithImage_hotSpot(NSImage(NSImage.alloc).initWithSize(One), Nowhere);
    end;
  else
    { macOS shows by itself when a program is busy, and has none for the slanting edges }
    Shape := NSCursor.arrowCursor;
  end;
  addCursorRect_cursor(bounds, Shape);
end;

procedure TBlaiseView.mouseDown(Event: NSEvent);
begin
  Owner.FIsRightButton := Event.modifierFlags and NSControlKeyMask <> 0;
  Owner.TakeMouse(kMouseDown, Ord(Owner.FIsRightButton) * 2, Event);
end;

procedure TBlaiseView.mouseUp(Event: NSEvent);
begin
  Owner.TakeMouse(kMouseUp, Ord(Owner.FIsRightButton) * 2, Event);
end;

procedure TBlaiseView.mouseMoved(Event: NSEvent);
begin
  Owner.TakeMouse(kMouseMove, 0, Event);
end;

procedure TBlaiseView.mouseDragged(Event: NSEvent);
begin
  Owner.TakeMouse(kMouseMove, 0, Event);
end;

procedure TBlaiseView.rightMouseDown(Event: NSEvent);
begin
  Owner.TakeMouse(kMouseDown, 2, Event);
end;

procedure TBlaiseView.rightMouseUp(Event: NSEvent);
begin
  Owner.TakeMouse(kMouseUp, 2, Event);
end;

procedure TBlaiseView.rightMouseDragged(Event: NSEvent);
begin
  Owner.TakeMouse(kMouseMove, 0, Event);
end;

{ the middle one is 2 there, and those at the side 3 and 4 as everywhere }
procedure TBlaiseView.otherMouseDown(Event: NSEvent);
begin
  if Event.buttonNumber = 2 then Owner.TakeMouse(kMouseDown, 1, Event)
  else if Event.buttonNumber <= 4 then Owner.TakeMouse(kMouseDown, Event.buttonNumber, Event);
end;

procedure TBlaiseView.otherMouseUp(Event: NSEvent);
begin
  if Event.buttonNumber = 2 then Owner.TakeMouse(kMouseUp, 1, Event)
  else if Event.buttonNumber <= 4 then Owner.TakeMouse(kMouseUp, Event.buttonNumber, Event);
end;

procedure TBlaiseView.otherMouseDragged(Event: NSEvent);
begin
  Owner.TakeMouse(kMouseMove, 0, Event);
end;

procedure TBlaiseView.mouseExited(Event: NSEvent);
begin
  Owner.AddKind(kMouseLeave);
end;

procedure TBlaiseView.scrollWheel(Event: NSEvent);
begin
  Owner.TakeWheel(Event);
end;

procedure TBlaiseView.keyDown(Event: NSEvent);
begin
  Owner.TakeKey(kKeyDown, Event);
end;

procedure TBlaiseView.keyUp(Event: NSEvent);
begin
  Owner.TakeKey(kKeyUp, Event);
end;

procedure TBlaiseView.flagsChanged(Event: NSEvent);
begin
  Owner.TakeModifier(Event);
end;

{ Those with Command come here first. The menu has only one, to end the program, and all others are for the browser. }
function TBlaiseView.performKeyEquivalent(Event: NSEvent): ObjCBOOL;
begin
  Result := (Event.modifierFlags and NSCommandKeyMask <> 0) and (FromNS(Event.charactersIgnoringModifiers) <> 'q');
  if Result then Owner.TakeKey(kKeyDown, Event);
end;

{ --- writing --- }

function TextOf(Text: id): UnicodeString;
begin
  { it may come with colours and underlines }
  if NSObject(Text).isKindOfClass(NSAttributedString.classClass) then
    Text := NSAttributedString(Text).string_;
  Result := FromNS(NSString(Text));
end;

procedure TBlaiseView.insertText_replacementRange(Text: id; Replaced: NSRange);
begin
  Owner.FIsComposing := False;
  Owner.FTyped := Owner.FTyped + TextOf(Text);
end;

procedure TBlaiseView.doCommandBySelector(Selector: SEL);
begin
  { a key that writes nothing, such as an arrow: its number says it }
end;

{ What is not finished yet, such as an accent that waits for its letter }
procedure TBlaiseView.setMarkedText_selectedRange_replacementRange(Text: id; Selected, Replaced: NSRange);
begin
  Owner.FIsComposing := TextOf(Text) <> '';
end;

procedure TBlaiseView.unmarkText;
begin
  Owner.FIsComposing := False;
end;

function TBlaiseView.selectedRange: NSRange;
begin
  Result.location := 0;
  Result.length := 0;
end;

function TBlaiseView.markedRange: NSRange;
begin
  Result.location := NSNotFound;
  Result.length := 0;
  if not Owner.FIsComposing then Exit;
  Result.location := 0;
  Result.length := 1;
end;

function TBlaiseView.hasMarkedText: ObjCBOOL;
begin
  Result := Owner.FIsComposing;
end;

function TBlaiseView.attributedSubstringForProposedRange_actualRange(Range: NSRange;
  Actual: PNSRange): NSAttributedString;
begin
  Result := nil;
end;

function TBlaiseView.validAttributesForMarkedText: NSArray;
begin
  Result := NSArray.array_;
end;

{ Where the input method shows its suggestions: at the lower edge, as the place of the writing mark is not known here. }
function TBlaiseView.firstRectForCharacterRange_actualRange(Range: NSRange; Actual: PNSRange): NSRect;
var
  Inside: NSRect;
begin
  Inside := bounds;
  Result := MakeRect(8, Inside.size.height - 40, 1, 20);
  Result := window.convertRectToScreen(convertRect_toView(Result, nil));
end;

function TBlaiseView.characterIndexForPoint(Place: NSPoint): NSUInteger;
begin
  Result := NSNotFound;
end;

{ --- the window as a whole --- }

function TBlaiseDelegate.windowShouldClose(Sender: id): ObjCBOOL;
begin
  { it is the browser that closes it }
  Owner.AddKind(kWindowClose);
  Result := False;
end;

procedure TBlaiseDelegate.windowDidResize(Note: NSNotification);
begin
  Owner.TakeSize;
  if not Owner.FView.inLiveResize or not Assigned(Owner.OnHeld) then Exit;
  Owner.FIsHeld := True;
  Owner.OnHeld;
  Owner.FIsHeld := False;
end;

procedure TBlaiseDelegate.windowDidChangeBackingProperties(Note: NSNotification);
begin
  { it is on another screen now, which may have smaller points }
  Owner.TakeSize;
end;

procedure TBlaiseDelegate.windowDidBecomeKey(Note: NSNotification);
begin
  Owner.AddKind(kWindowFocus);
end;

procedure TBlaiseDelegate.windowDidResignKey(Note: NSNotification);
begin
  Owner.AddKind(kWindowBlur);
end;

function TBlaiseDelegate.applicationShouldTerminate(Sender: id): NSUInteger;
begin
  Owner.AddKind(kWindowClose);
  Result := NSTerminateCancel;
end;

{ --- waiting --- }

var
  TheWindow: TCocoaWindow;

{ An event of our own, so that waiting for one ends. }
procedure Wake;
var
  Nowhere: NSPoint;
begin
  Nowhere.x := 0;
  Nowhere.y := 0;
  TheWindow.FApplication.postEvent_atStart(
    NSEvent.otherEventWithType_location_modifierFlags_timestamp_windowNumber_context_subtype_data1_data2(
    NSApplicationDefined, Nowhere, 0, 0, 0, nil, 0, 0, 0), True);
end;

procedure QueueIsReady(Descriptor: Pointer; Kinds: PtrUInt; Info: Pointer); cdecl;
begin
  Wake;
end;

{ What blaise.platform calls when there is a window. }
function WaitForEvent(Queue: LongInt; Micros: Int64): Boolean;
var
  Pool: NSAutoreleasePool;
  Descriptor, Source: Pointer;
  Time: NSDate;
begin
  { something is there already }
  if TheWindow.FFirst <= High(TheWindow.FEvents) then
  begin
    if Queue >= 0 then CloseQueue(Queue);
    Exit(True);
  end;
  Pool := NSAutoreleasePool(NSAutoreleasePool.alloc).init;
  Source := nil;
  Descriptor := nil;
  if Queue >= 0 then
  begin
    Descriptor := CFFileDescriptorCreate(nil, Queue, True, QueueIsReady, nil);
    CFFileDescriptorEnableCallBacks(Descriptor, kCFFileDescriptorReadCallBack);
    Source := CFFileDescriptorCreateRunLoopSource(nil, Descriptor, 0);
    CFRunLoopAddSource(CFRunLoopGetCurrent, Source, ToNS(kWaitMode));
  end;
  if Micros < 0 then Time := NSDate.distantFuture
  else if Micros = 0 then Time := NSDate.distantPast
  else Time := NSDate.dateWithTimeIntervalSinceNow(Micros / 1000000);
  { it stays there, for Next }
  Result := TheWindow.FApplication.nextEventMatchingMask_untilDate_inMode_dequeue(NSAnyEventMask, Time, ToNS(kWaitMode),
    False) <> nil;
  if Descriptor <> nil then
  begin
    CFRunLoopRemoveSource(CFRunLoopGetCurrent, Source, ToNS(kWaitMode));
    { this closes the queue }
    CFFileDescriptorInvalidate(Descriptor);
    CFRelease(Source);
    CFRelease(Descriptor);
  end;
  Pool.drain;
end;

function OpenWindow(const Title: UnicodeString; Width, Height: LongInt; out Why: RawByteString): TPlatformWindow;
begin
  Why := '';
  if NSApplication.sharedApplication = nil then
  begin
    Why := 'There is no desktop to open a window on.';
    Exit(nil);
  end;
  TheWindow := TCocoaWindow.Create(Title, Width, Height);
  WaitForWindow := WaitForEvent;
  Result := TheWindow;
end;

constructor TCocoaWindow.Create(const Title: UnicodeString; AWidth, AHeight: LongInt);
var
  Pool: NSAutoreleasePool;
  Smallest: NSSize;
begin
  inherited Create;
  Pool := NSAutoreleasePool(NSAutoreleasePool.alloc).init;
  FApplication := NSApplication.sharedApplication;
  { a program with a place in the Dock and a menu, even if it was not started from a package }
  FApplication.setActivationPolicy(NSApplicationActivationPolicyRegular);
  FDelegate := TBlaiseDelegate(TBlaiseDelegate.alloc).init;
  FDelegate.Owner := Self;
  FApplication.setDelegate(FDelegate);
  MakeMenu;
  FApplication.finishLaunching;
  FWindow := NSWindow(NSWindow.alloc).initWithContentRect_styleMask_backing_defer(MakeRect(0, 0, AWidth, AHeight),
    NSTitledWindowMask or NSClosableWindowMask or NSMiniaturizableWindowMask or NSResizableWindowMask,
    NSBackingStoreBuffered, False);
  FWindow.setReleasedWhenClosed(False);
  FView := TBlaiseView(TBlaiseView(TBlaiseView.alloc).initWithFrame(MakeRect(0, 0, AWidth, AHeight)));
  FView.Owner := Self;
  FWindow.setContentView(FView);
  FWindow.setDelegate(FDelegate);
  FWindow.setTitle(ToNS(Title));
  { so narrow that the browser still can be used }
  Smallest.width := 320;
  Smallest.height := 240;
  FWindow.setContentMinSize(Smallest);
  { it tells of the mouse as long as the window is in front }
  FView.addTrackingArea(NSTrackingArea(NSTrackingArea.alloc).initWithRect_options_owner_userInfo(MakeRect(0, 0, 0, 0),
    NSTrackingMouseEnteredAndExited or NSTrackingMouseMoved or NSTrackingActiveInKeyWindow or NSTrackingInVisibleRect,
    FView, nil));
  FSpace := CGColorSpaceCreateWithName(ToNS('kCGColorSpaceSRGB'));
  TakeSize;
  FEvents := nil;
  FWindow.makeFirstResponder(FView);
  FWindow.center;
  FWindow.makeKeyAndOrderFront(nil);
  FApplication.activateIgnoringOtherApps(True);
  Pool.drain;
end;

destructor TCocoaWindow.Destroy;
begin
  WaitForWindow := nil;
  FWindow.setDelegate(nil);
  FApplication.setDelegate(nil);
  FWindow.close;
  FWindow.release;
  inherited Destroy;
end;

{ With nothing but the way to end the program, since all else is in the browser itself. The first menu is always that of
  the program, and has its name. }
procedure TCocoaWindow.MakeMenu;
var
  Bar, Menu: NSMenu;
begin
  Bar := NSMenu(NSMenu.alloc).init;
  Menu := NSMenu(NSMenu.alloc).init;
  Menu.addItemWithTitle_action_keyEquivalent(ToNS('Hide BLAISE'), objcselector('hide:'), ToNS('h'));
  Menu.addItemWithTitle_action_keyEquivalent(ToNS('Quit BLAISE'), objcselector('terminate:'), ToNS('q'));
  Bar.addItemWithTitle_action_keyEquivalent(ToNS(''), nil, ToNS('')).setSubmenu(Menu);
  FApplication.setMainMenu(Bar);
end;

{ --- what happens --- }

procedure TCocoaWindow.Add(const Event: TWindowEvent);
begin
  SetLength(FEvents, Length(FEvents) + 1);
  FEvents[High(FEvents)] := Event;
end;

procedure TCocoaWindow.AddKind(Kind: TWindowEventKind);
var
  Event: TWindowEvent;
begin
  Event := Default(TWindowEvent);
  Event.Kind := Kind;
  Add(Event);
end;

{ macOS counts in points, of which each may be 2 x 2 pixels. }
procedure TCocoaWindow.TakeSize;
var
  Inside: NSRect;
  NewWidth, NewHeight: LongInt;
  NewScale: Double;
begin
  Inside := FView.bounds;
  NewScale := FWindow.backingScaleFactor;
  NewWidth := Round(Inside.size.width * NewScale);
  NewHeight := Round(Inside.size.height * NewScale);
  if (NewWidth = FWidth) and (NewHeight = FHeight) and (NewScale = FScale) then Exit;
  FWidth := NewWidth;
  FHeight := NewHeight;
  FScale := NewScale;
  FPicture := nil;
  SetLength(FPicture, FWidth * FHeight);
  FillChar(FPicture[0], Length(FPicture) * 4, $FF);
  AddKind(kWindowSize);
end;

procedure TCocoaWindow.TakeMouse(Kind: TWindowEventKind; Button: LongInt; Source: NSEvent);
var
  Event: TWindowEvent;
  Place: NSPoint;
begin
  Event := Default(TWindowEvent);
  Event.Kind := Kind;
  { it is counted from the lower edge there }
  Place := Source.locationInWindow;
  Event.X := Trunc(Place.x * FScale);
  Event.Y := FHeight - 1 - Trunc(Place.y * FScale);
  Event.Button := Button;
  Event.Modifiers := HeldKeys(Source.modifierFlags);
  Add(Event);
end;

procedure TCocoaWindow.TakeWheel(Source: NSEvent);
var
  Event: TWindowEvent;
  Place: NSPoint;
  Step: Double;
begin
  Event := Default(TWindowEvent);
  Event.Kind := kMouseWheel;
  Place := Source.locationInWindow;
  Event.X := Trunc(Place.x * FScale);
  Event.Y := FHeight - 1 - Trunc(Place.y * FScale);
  Event.Modifiers := HeldKeys(Source.modifierFlags);
  { a touch pad says how many points the fingers went, and a wheel how many steps it was turned }
  Event.IsPrecise := Source.hasPreciseScrollingDeltas;
  if Event.IsPrecise then Step := 1 else Step := kWheelStep;
  { it says how far what is seen moves, and not how far the page is scrolled }
  Event.DeltaX := -Source.scrollingDeltaX * Step;
  Event.DeltaY := -Source.scrollingDeltaY * Step;
  if (Event.DeltaX <> 0) or (Event.DeltaY <> 0) then Add(Event);
end;

type
  TNamedKey = record
    Code: Word;
    Name: string[10];
  end;

const
  { what the keys without a letter mean, by their numbers. After DomKeyFromKeyCode in keyboard_code_conversion_mac.mm }
  kNamedKeys: array[0..35] of TNamedKey = ((Code: 36; Name: 'Enter'), (Code: 76; Name: 'Enter'), (Code: 48;
    Name: 'Tab'), (Code: 51; Name: 'Backspace'), (Code: 53; Name: 'Escape'), (Code: 71; Name: 'Clear'), (Code: 114;
    Name: 'Help'), (Code: 115; Name: 'Home'), (Code: 116; Name: 'PageUp'), (Code: 117; Name: 'Delete'), (Code: 119;
    Name: 'End'), (Code: 121; Name: 'PageDown'), (Code: 123; Name: 'ArrowLeft'), (Code: 124; Name: 'ArrowRight'),
    (Code: 125; Name: 'ArrowDown'), (Code: 126; Name: 'ArrowUp'), (Code: 122; Name: 'F1'), (Code: 120; Name: 'F2'),
    (Code: 99; Name: 'F3'), (Code: 118; Name: 'F4'), (Code: 96; Name: 'F5'), (Code: 97; Name: 'F6'), (Code: 98;
    Name: 'F7'), (Code: 100; Name: 'F8'), (Code: 101; Name: 'F9'), (Code: 109; Name: 'F10'), (Code: 103; Name: 'F11'),
    (Code: 111; Name: 'F12'), (Code: 105; Name: 'F13'), (Code: 107; Name: 'F14'), (Code: 113; Name: 'F15'), (Code: 106;
    Name: 'F16'), (Code: 64; Name: 'F17'), (Code: 79; Name: 'F18'), (Code: 80; Name: 'F19'), (Code: 90; Name: 'F20'));

procedure TCocoaWindow.TakeKey(Kind: TWindowEventKind; Source: NSEvent);
var
  Event: TWindowEvent;
  I: LongInt;
  WasComposing: Boolean;
begin
  Event := Default(TWindowEvent);
  Event.Kind := Kind;
  Event.Modifiers := HeldKeys(Source.modifierFlags);
  Event.Code := CodeFromMac(Source.keyCode);
  Event.IsRepeat := (Kind = kKeyDown) and Source.isARepeat;
  for I := 0 to High(kNamedKeys) do
    if kNamedKeys[I].Code = Source.keyCode then Event.Key := UnicodeString(kNamedKeys[I].Name);
  WasComposing := FIsComposing;
  if (Kind = kKeyDown) and (Event.Modifiers * [kWithControl, kWithMeta] = []) and (WasComposing or
    (Event.Key = '')) then
  begin
    { macOS puts letters and accents together, and asks the input method }
    FTyped := '';
    FView.interpretKeyEvents(NSArray.arrayWithObject(Source));
    if FTyped <> '' then Event.Key := FTyped
    else if FIsComposing or WasComposing then Event.Key := 'Dead';
  end;
  if Event.Key = '' then
    if kWithMeta in Event.Modifiers then Event.Key := FromNS(Source.charactersIgnoringModifiers)
    else Event.Key := FromNS(Source.characters);
  { with Control the key gives a control character; the letter is what counts here }
  if (Length(Event.Key) = 1) and (Event.Key[1] < ' ') then Event.Key := FromNS(Source.charactersIgnoringModifiers);
  if Event.Key = '' then Event.Key := 'Unidentified';
  Add(Event);
  { macOS does not tell when a key comes up while Command is held }
  if (Kind = kKeyDown) and (kWithMeta in Event.Modifiers) then
  begin
    Event.Kind := kKeyUp;
    Add(Event);
  end;
end;

{ Shift and the like only say that something has changed. }
procedure TCocoaWindow.TakeModifier(Source: NSEvent);
var
  Event: TWindowEvent;
  Mask: NSUInteger;
begin
  Event := Default(TWindowEvent);
  case Source.keyCode of
    56, 60:
    begin
      Event.Key := 'Shift';
      Mask := NSShiftKeyMask;
    end;
    59, 62:
    begin
      Event.Key := 'Control';
      Mask := NSControlKeyMask;
    end;
    58, 61:
    begin
      Event.Key := 'Alt';
      Mask := NSAlternateKeyMask;
    end;
    54, 55:
    begin
      Event.Key := 'Meta';
      Mask := NSCommandKeyMask;
    end;
  else
    Exit;
  end;
  if Source.modifierFlags and Mask <> 0 then Event.Kind := kKeyDown else Event.Kind := kKeyUp;
  Event.Code := CodeFromMac(Source.keyCode);
  Event.Modifiers := HeldKeys(Source.modifierFlags);
  Add(Event);
end;

function TCocoaWindow.Next(out Event: TWindowEvent): Boolean;
var
  Pool: NSAutoreleasePool;
  Found: NSEvent;
begin
  { While the window is held macOS sees to the events itself. }
  if not FIsHeld and (FFirst > High(FEvents)) then
  begin
    FEvents := nil;
    FFirst := 0;
    Pool := NSAutoreleasePool(NSAutoreleasePool.alloc).init;
    repeat
      Found := FApplication.nextEventMatchingMask_untilDate_inMode_dequeue(NSAnyEventMask, NSDate.distantPast,
        ToNS(kWaitMode), True);
      if Found = nil then Break;
      FApplication.sendEvent(Found);
    until FEvents <> nil;
    Pool.drain;
  end;
  Result := FFirst <= High(FEvents);
  Event := Default(TWindowEvent);
  if not Result then Exit;
  Event := FEvents[FFirst];
  Inc(FFirst);
end;

function TCocoaWindow.Socket: TPlatformSocket;
begin
  Result := WindowMessages;
end;

{ --- the picture --- }

procedure TCocoaWindow.Show(Pixels: Pointer; Stride: LongInt; const Area: TRect);
var
  R: TRect;
  Y: LongInt;
begin
  R := Area;
  R.Intersect(TRect.Create(0, 0, FWidth, FHeight));
  if R.IsEmpty then Exit;
  for Y := R.Y to R.Bottom - 1 do
    Move((PByte(Pixels) + PtrInt(Y) * Stride + R.X * 4)^, FPicture[Y * FWidth + R.X], R.Width * 4);
  { macOS calls drawRect when it is time }
  FView.setNeedsDisplayInRect(MakeRect(R.X / FScale, R.Y / FScale, R.Width / FScale, R.Height / FScale));
end;

{ macOS lets nothing be drawn but what it has asked for, so this may give all of it. }
procedure TCocoaWindow.Draw;
var
  Context, Provider, Image: Pointer;
  Inside: NSRect;
begin
  if FPicture = nil then Exit;
  Context := NSGraphicsContext.currentContext.graphicsPort;
  Provider := CGDataProviderCreateWithData(nil, @FPicture[0], Length(FPicture) * 4, nil);
  Image := CGImageCreate(FWidth, FHeight, 8, 32, FWidth * 4, FSpace, kBlueGreenRed, Provider, nil, False,
    kCGRenderingIntentDefault);
  CGContextSaveGState(Context);
  { pictures always begin below, also in a view that counts from above }
  Inside := FView.bounds;
  CGContextTranslateCTM(Context, 0, Inside.size.height);
  CGContextScaleCTM(Context, 1, -1);
  CGContextSetInterpolationQuality(Context, kCGInterpolationNone);
  CGContextDrawImage(Context, MakeRect(0, 0, FWidth / FScale, FHeight / FScale), Image);
  CGContextRestoreGState(Context);
  CGImageRelease(Image);
  CGDataProviderRelease(Provider);
end;

procedure TCocoaWindow.SetTitle(const Title: UnicodeString);
var
  Pool: NSAutoreleasePool;
begin
  Pool := NSAutoreleasePool(NSAutoreleasePool.alloc).init;
  FWindow.setTitle(ToNS(Title));
  Pool.drain;
end;

procedure TCocoaWindow.SetCursor(Cursor: TWindowCursor);
begin
  if Cursor = FCursor then Exit;
  FCursor := Cursor;
  { macOS then asks for it with resetCursorRects }
  FWindow.invalidateCursorRectsForView(FView);
end;

{ --- the clipboard --- }

function TCocoaWindow.ClipboardText: UnicodeString;
var
  Pool: NSAutoreleasePool;
begin
  Pool := NSAutoreleasePool(NSAutoreleasePool.alloc).init;
  Result := FromNS(NSPasteboard.generalPasteboard.stringForType(ToNS(kTextKind)));
  Pool.drain;
end;

procedure TCocoaWindow.SetClipboardText(const Text: UnicodeString);
var
  Pool: NSAutoreleasePool;
begin
  Pool := NSAutoreleasePool(NSAutoreleasePool.alloc).init;
  NSPasteboard.generalPasteboard.clearContents;
  NSPasteboard.generalPasteboard.setString_forType(ToNS(Text), ToNS(kTextKind));
  Pool.drain;
end;

end.
