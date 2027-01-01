{ blaise.cocoa - the parts of Apple's libraries AppKit, Foundation and Core Graphics that blaise.window calls. They are
  written in Objective-C, for whose classes Free Pascal has words of its own. The names are Apple's, except that the
  compiler wants a _ where Objective-C has a colon within a name. Copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  Free Pascal comes with a translation of all of AppKit, which is so large that it alone would take longer to compile
  than BLAISE. }
unit blaise.cocoa;

{$mode delphi}{$H+}
{$modeswitch objectivec2}
{$packrecords c}

{ the units objc and objcbase, with NSObject, come with the word above }
interface

type
  CGFloat = Double;
  NSPoint = record
    x, y: CGFloat;
  end;
  NSSize = record
    width, height: CGFloat;
  end;
  NSRect = record
    origin: NSPoint;
    size: NSSize;
  end;
  { a part of a text }
  NSRange = record
    location, length: NSUInteger;
  end;
  PNSRange = ^NSRange;

const
  NSTitledWindowMask = 1;
  NSClosableWindowMask = 2;
  NSMiniaturizableWindowMask = 4;
  NSResizableWindowMask = 8;
  NSBackingStoreBuffered = 2;

  NSApplicationDefined = 15;
  NSAnyEventMask = NSUInteger(-1);

  NSShiftKeyMask = 1 shl 17;
  NSControlKeyMask = 1 shl 18;
  NSAlternateKeyMask = 1 shl 19;
  NSCommandKeyMask = 1 shl 20;

  NSTrackingMouseEnteredAndExited = $01;
  NSTrackingMouseMoved = $02;
  NSTrackingActiveInKeyWindow = $20;
  NSTrackingInVisibleRect = $200;

  NSApplicationActivationPolicyRegular = 0;
  NSTerminateCancel = 0;
  NSNotFound = NSUInteger(High(NSInteger));

type
  NSString = objcclass external (NSObject)
  public
    class function stringWithCharacters_length(Chars: PWideChar; Len: NSUInteger): NSString;
      message 'stringWithCharacters:length:';
    function length: NSUInteger; message 'length';
    procedure getCharacters_range(Buffer: PWideChar; Range: NSRange); message 'getCharacters:range:';
  end;

  NSAttributedString = objcclass external (NSObject)
  public
    function string_: NSString; message 'string';
  end;

  NSArray = objcclass external (NSObject)
  public
    class function array_: NSArray; message 'array';
    class function arrayWithObject(Item: id): NSArray; message 'arrayWithObject:';
  end;

  NSDate = objcclass external (NSObject)
  public
    class function distantPast: NSDate; message 'distantPast';
    class function distantFuture: NSDate; message 'distantFuture';
    class function dateWithTimeIntervalSinceNow(Seconds: Double): NSDate; message 'dateWithTimeIntervalSinceNow:';
  end;

  NSNotification = objcclass external (NSObject)
  end;

  NSAutoreleasePool = objcclass external (NSObject)
  public
    procedure drain; message 'drain';
  end;

  NSEvent = objcclass external (NSObject)
  public
    class function otherEventWithType_location_modifierFlags_timestamp_windowNumber_context_subtype_data1_data2(
      Kind: NSUInteger; Location: NSPoint; Flags: NSUInteger; Time: Double; WindowNumber: NSInteger; Context: id;
      SubType: SmallInt; Data1, Data2: NSInteger): NSEvent;
      message 'otherEventWithType:location:modifierFlags:timestamp:windowNumber:context:subtype:data1:data2:';
    function type_: NSUInteger; message 'type';
    function modifierFlags: NSUInteger; message 'modifierFlags';
    function locationInWindow: NSPoint; message 'locationInWindow';
    function buttonNumber: NSInteger; message 'buttonNumber';
    function scrollingDeltaX: CGFloat; message 'scrollingDeltaX';
    function scrollingDeltaY: CGFloat; message 'scrollingDeltaY';
    function hasPreciseScrollingDeltas: ObjCBOOL; message 'hasPreciseScrollingDeltas';
    function characters: NSString; message 'characters';
    function charactersIgnoringModifiers: NSString; message 'charactersIgnoringModifiers';
    function isARepeat: ObjCBOOL; message 'isARepeat';
    function keyCode: Word; message 'keyCode';
  end;

  NSCursor = objcclass external (NSObject)
  public
    class function arrowCursor: NSCursor; message 'arrowCursor';
    class function pointingHandCursor: NSCursor; message 'pointingHandCursor';
    class function IBeamCursor: NSCursor; message 'IBeamCursor';
    class function IBeamCursorForVerticalLayout: NSCursor; message 'IBeamCursorForVerticalLayout';
    class function crosshairCursor: NSCursor; message 'crosshairCursor';
    class function openHandCursor: NSCursor; message 'openHandCursor';
    class function operationNotAllowedCursor: NSCursor; message 'operationNotAllowedCursor';
    class function resizeLeftRightCursor: NSCursor; message 'resizeLeftRightCursor';
    class function resizeUpDownCursor: NSCursor; message 'resizeUpDownCursor';
    { an empty one }
    function initWithImage_hotSpot(Image: id; HotSpot: NSPoint): NSCursor; message 'initWithImage:hotSpot:';
  end;

  NSImage = objcclass external (NSObject)
  public
    function initWithSize(Size: NSSize): NSImage; message 'initWithSize:';
  end;

  NSGraphicsContext = objcclass external (NSObject)
  public
    class function currentContext: NSGraphicsContext; message 'currentContext';
    { a CGContext }
    function graphicsPort: Pointer; message 'graphicsPort';
  end;

  NSTrackingArea = objcclass external (NSObject)
  public
    function initWithRect_options_owner_userInfo(Rect: NSRect; Options: NSUInteger; Owner, Info: id): NSTrackingArea;
      message 'initWithRect:options:owner:userInfo:';
  end;

  NSWindow = objcclass;

  NSResponder = objcclass external (NSObject)
  public
    procedure interpretKeyEvents(Events: NSArray); message 'interpretKeyEvents:';
  end;

  NSView = objcclass external (NSResponder)
  public
    function initWithFrame(Frame: NSRect): NSView; message 'initWithFrame:';
    function bounds: NSRect; message 'bounds';
    function window: NSWindow; message 'window';
    function inLiveResize: ObjCBOOL; message 'inLiveResize';
    procedure setNeedsDisplayInRect(Rect: NSRect); message 'setNeedsDisplayInRect:';
    procedure addTrackingArea(Area: NSTrackingArea); message 'addTrackingArea:';
    procedure addCursorRect_cursor(Rect: NSRect; Cursor: NSCursor); message 'addCursorRect:cursor:';
    function convertRect_toView(Rect: NSRect; View: NSView): NSRect; message 'convertRect:toView:';
    { those that BLAISE has versions of its own of }
    function isFlipped: ObjCBOOL; message 'isFlipped';
    function isOpaque: ObjCBOOL; message 'isOpaque';
    function acceptsFirstResponder: ObjCBOOL; message 'acceptsFirstResponder';
    function acceptsFirstMouse(Event: NSEvent): ObjCBOOL; message 'acceptsFirstMouse:';
    procedure drawRect(Dirty: NSRect); message 'drawRect:';
    procedure resetCursorRects; message 'resetCursorRects';
  end;

  NSWindow = objcclass external (NSResponder)
  public
    function initWithContentRect_styleMask_backing_defer(Rect: NSRect; Style, Backing: NSUInteger;
      IsLater: ObjCBOOL): NSWindow; message 'initWithContentRect:styleMask:backing:defer:';
    procedure setContentView(View: NSView); message 'setContentView:';
    procedure setDelegate(Delegate: id); message 'setDelegate:';
    procedure setTitle(Title: NSString); message 'setTitle:';
    procedure setReleasedWhenClosed(Flag: ObjCBOOL); message 'setReleasedWhenClosed:';
    procedure setContentMinSize(Size: NSSize); message 'setContentMinSize:';
    procedure center; message 'center';
    procedure close; message 'close';
    procedure makeKeyAndOrderFront(Sender: id); message 'makeKeyAndOrderFront:';
    function makeFirstResponder(Responder: NSResponder): ObjCBOOL; message 'makeFirstResponder:';
    function backingScaleFactor: CGFloat; message 'backingScaleFactor';
    procedure invalidateCursorRectsForView(View: NSView); message 'invalidateCursorRectsForView:';
    function convertRectToScreen(Rect: NSRect): NSRect; message 'convertRectToScreen:';
    procedure enableCursorRects; message 'enableCursorRects';
  end;

  NSMenuItem = objcclass;

  NSMenu = objcclass external (NSObject)
  public
    function addItemWithTitle_action_keyEquivalent(Title: NSString; Action: SEL; Key: NSString): NSMenuItem;
      message 'addItemWithTitle:action:keyEquivalent:';
  end;

  NSMenuItem = objcclass external (NSObject)
  public
    procedure setSubmenu(Menu: NSMenu); message 'setSubmenu:';
  end;

  NSApplication = objcclass external (NSResponder)
  public
    class function sharedApplication: NSApplication; message 'sharedApplication';
    function setActivationPolicy(Policy: NSInteger): ObjCBOOL; message 'setActivationPolicy:';
    procedure setDelegate(Delegate: id); message 'setDelegate:';
    procedure setMainMenu(Menu: NSMenu); message 'setMainMenu:';
    procedure finishLaunching; message 'finishLaunching';
    procedure activateIgnoringOtherApps(Flag: ObjCBOOL); message 'activateIgnoringOtherApps:';
    function nextEventMatchingMask_untilDate_inMode_dequeue(Mask: NSUInteger; Time: NSDate; Mode: NSString;
      IsTaken: ObjCBOOL): NSEvent; message 'nextEventMatchingMask:untilDate:inMode:dequeue:';
    procedure sendEvent(Event: NSEvent); message 'sendEvent:';
    procedure postEvent_atStart(Event: NSEvent; AtStart: ObjCBOOL); message 'postEvent:atStart:';
    procedure updateWindows; message 'updateWindows';
  end;

  NSPasteboard = objcclass external (NSObject)
  public
    class function generalPasteboard: NSPasteboard; message 'generalPasteboard';
    function clearContents: NSInteger; message 'clearContents';
    function stringForType(Kind: NSString): NSString; message 'stringForType:';
    function setString_forType(Text, Kind: NSString): ObjCBOOL; message 'setString:forType:';
  end;

  { what a view does that somebody writes in: input methods and dead keys work through it }
  NSTextInputClientProtocol = objcprotocol external name 'NSTextInputClient'
    procedure insertText_replacementRange(Text: id; Replaced: NSRange); message 'insertText:replacementRange:';
    procedure doCommandBySelector(Selector: SEL); message 'doCommandBySelector:';
    procedure setMarkedText_selectedRange_replacementRange(Text: id; Selected, Replaced: NSRange);
      message 'setMarkedText:selectedRange:replacementRange:';
    procedure unmarkText; message 'unmarkText';
    function selectedRange: NSRange; message 'selectedRange';
    function markedRange: NSRange; message 'markedRange';
    function hasMarkedText: ObjCBOOL; message 'hasMarkedText';
    function attributedSubstringForProposedRange_actualRange(Range: NSRange; Actual: PNSRange): NSAttributedString;
      message 'attributedSubstringForProposedRange:actualRange:';
    function validAttributesForMarkedText: NSArray; message 'validAttributesForMarkedText';
    function firstRectForCharacterRange_actualRange(Range: NSRange; Actual: PNSRange): NSRect;
      message 'firstRectForCharacterRange:actualRange:';
    function characterIndexForPoint(Place: NSPoint): NSUInteger; message 'characterIndexForPoint:';
  end;

{ ---- Core Graphics, which draws ---- }

const
  { the bytes are blue, green, red, and one that does not count }
  kBlueGreenRed = 6 or 2 shl 12;
  kCGRenderingIntentDefault = 0;
  kCGInterpolationNone = 1;

function CGDataProviderCreateWithData(Info, Data: Pointer; Size: PtrUInt; Release: Pointer): Pointer; cdecl; external;
procedure CGDataProviderRelease(Provider: Pointer); cdecl; external;
function CGColorSpaceCreateWithName(Name: NSString): Pointer; cdecl; external;
function CGImageCreate(Width, Height, BitsPerPart, BitsPerPixel, BytesPerRow: PtrUInt; Space: Pointer;
  BitmapInfo: LongWord; Provider, Decode: Pointer; IsSmoothed: Boolean; Intent: LongInt): Pointer; cdecl; external;
procedure CGImageRelease(Image: Pointer); cdecl; external;
procedure CGContextSaveGState(Context: Pointer); cdecl; external;
procedure CGContextRestoreGState(Context: Pointer); cdecl; external;
procedure CGContextTranslateCTM(Context: Pointer; X, Y: CGFloat); cdecl; external;
procedure CGContextScaleCTM(Context: Pointer; X, Y: CGFloat); cdecl; external;
procedure CGContextSetInterpolationQuality(Context: Pointer; Quality: LongInt); cdecl; external;
procedure CGContextDrawImage(Context: Pointer; Rect: NSRect; Image: Pointer); cdecl; external;

{ ---- Core Foundation: a file that wakes who waits for the window ---- }

type
  TFileReady = procedure(Descriptor: Pointer; Kinds: PtrUInt; Info: Pointer); cdecl;

const
  kCFFileDescriptorReadCallBack = 1;

function CFFileDescriptorCreate(Allocator: Pointer; Handle: LongInt; ClosesIt: Boolean; Ready: TFileReady;
  Context: Pointer): Pointer; cdecl; external;
procedure CFFileDescriptorEnableCallBacks(Descriptor: Pointer; Kinds: PtrUInt); cdecl; external;
procedure CFFileDescriptorInvalidate(Descriptor: Pointer); cdecl; external;
function CFFileDescriptorCreateRunLoopSource(Allocator, Descriptor: Pointer; Order: PtrInt): Pointer; cdecl; external;
function CFRunLoopGetCurrent: Pointer; cdecl; external;
procedure CFRunLoopAddSource(Loop, Source: Pointer; Mode: NSString); cdecl; external;
procedure CFRunLoopRemoveSource(Loop, Source: Pointer; Mode: NSString); cdecl; external;
procedure CFRelease(P: Pointer); cdecl; external;

{ between the texts of Pascal and those of Apple }
function ToNS(const Text: UnicodeString): NSString;
function FromNS(Text: NSString): UnicodeString;
function MakeRect(X, Y, Width, Height: CGFloat): NSRect;

implementation

function ToNS(const Text: UnicodeString): NSString;
begin
  Result := NSString.stringWithCharacters_length(PWideChar(Text), System.Length(Text));
end;

function FromNS(Text: NSString): UnicodeString;
var
  All: NSRange;
begin
  Result := '';
  if Text = nil then Exit;
  All.location := 0;
  All.length := Text.length;
  if All.length = 0 then Exit;
  SetLength(Result, All.length);
  Text.getCharacters_range(PWideChar(Result), All);
end;

function MakeRect(X, Y, Width, Height: CGFloat): NSRect;
begin
  Result.origin.x := X;
  Result.origin.y := Y;
  Result.size.width := Width;
  Result.size.height := Height;
end;

end.
