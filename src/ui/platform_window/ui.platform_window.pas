{ ui.platform_window - a window of the system, as the browser sees it. In place of Chromium 150's
  ui/platform_window/platform_window.h and platform_window_delegate.h. Copyright 2014 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  There is a unit blaise.window for each system, whose OpenWindow makes one. It may be the X Window System behind it,
  the desktop of GIOCONDA, or the windows of macOS or Windows.

  What is different here: nothing calls back,
    except OnHeld. What somebody does with the window is asked for with Next, in
  the order in which it was done. The pixels are the browser's own, and Show copies them to where they are seen. }
unit ui.platform_window;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, blaise.platform;

type
  TWindowEventKind = (
    { it has another size: see Width and Height. All has to be drawn anew }
    kWindowSize,
    { what was shown in Area is gone, and has to be shown once more }
    kWindowExposed,
    { somebody wants to close it }
    kWindowClose,
    { it has the keyboard, or has lost it }
    kWindowFocus, kWindowBlur,
    kMouseMove, kMouseDown, kMouseUp,
    { it is over the window no more }
    kMouseLeave,
    kMouseWheel,
    kKeyDown, kKeyUp);

  { the keys that are held while something else happens }
  TWindowModifier = (kWithShift, kWithControl, kWithAlt, kWithMeta);
  TWindowModifiers = set of TWindowModifier;

  TWindowEvent = record
    Kind: TWindowEventKind;
    { of kWindowExposed }
    Area: TRect;
    { of the mouse, from the corner of the window }
    X, Y: LongInt;
    { as in MouseEvent: 0 left, 1 middle, 2 right, 3 back, 4 forward }
    Button: LongInt;
    { of kMouseWheel, in pixels of a style sheet, whatever Scale is. Down and to the right are more than 0 }
    DeltaX, DeltaY: Double;
    { of such a small part of a step that the movement is smooth without any help }
    IsPrecise: Boolean;
    Modifiers: TWindowModifiers;
    { of a key: what it means and where it is, as in KeyboardEvent }
    Key, Code: UnicodeString;
    { it is held, and comes again by itself }
    IsRepeat: Boolean;
    { of a dead key: what it puts on the letter that comes next }
    Accent: WideChar;
  end;

  { what the mouse looks like }
  TWindowCursor = (kCursorArrow, kCursorHand, kCursorText, kCursorVerticalText, kCursorCross, kCursorWait,
    kCursorProgress, kCursorHelp, kCursorMove, kCursorNotAllowed, kCursorColumnResize, kCursorRowResize,
    kCursorEastWest, kCursorNorthSouth, kCursorNorthEast, kCursorNorthWest, kCursorNone);

  TPlatformWindow = class
  protected
    FWidth, FHeight: LongInt;
    FScale: Double;
  public
    { Some systems keep the program inside a call while somebody holds the edge of the window. This is called again and
      again meanwhile, so that what is in it follows its size. }
    OnHeld: procedure of object;
    constructor Create;
    { The next thing that somebody has done. False if there is nothing now: this never waits. }
    function Next(out Event: TWindowEvent): Boolean; virtual; abstract;
    { PlatformPoll says that this can be read when there may be something for Next. NoSocket if the system has nothing
      like that; then it has to be asked now and then. }
    function Socket: TPlatformSocket; virtual;
    { Part of a picture as large as the window: Pixels is its corner, 4 bytes for each pixel, blue, green, red and one that
      is not looked at, and Stride bytes for each row. }
    procedure Show(Pixels: Pointer; Stride: LongInt; const Area: TRect); virtual; abstract;
    procedure SetTitle(const Title: UnicodeString); virtual; abstract;
    procedure SetCursor(Cursor: TWindowCursor); virtual; abstract;
    { the text that somebody has copied, here or elsewhere. '' if there is none }
    function ClipboardText: UnicodeString; virtual; abstract;
    procedure SetClipboardText(const Text: UnicodeString); virtual; abstract;
    { in pixels, without what the system puts around it }
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
    { how many pixels there are to one of a style sheet, as the settings of the system have it }
    property Scale: Double read FScale;
  end;

implementation

constructor TPlatformWindow.Create;
begin
  inherited Create;
  FScale := 1;
end;

function TPlatformWindow.Socket: TPlatformSocket;
begin
  Result := NoSocket;
end;

end.
