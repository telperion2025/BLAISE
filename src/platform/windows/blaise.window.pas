{ blaise.window - windows of Windows. There is one unit of this name for each system, with the same interface: see
  ui.platform_window. Parts are after Chromium 150's ui/views/win/hwnd_message_handler.cc and
  ui/events/keycodes/platform_key_map_win.cc. Copyright 2012 and 2016 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  Windows calls a procedure of the program for all that happens to a window. Here it only writes down what it was, and
  Next gives it to whoever asks. There is one exception: while somebody changes the size of the window, Windows keeps
  the program inside one call until the mouse is let go. A clock rings meanwhile, and
    at each ring the browser may draw. }
unit blaise.window;

{$mode delphi}{$H+}

interface

uses
  ui.platform_window;

{ A window of that size in pixels of a style sheet, at a place that the system chooses. nil if there is no desktop to
  have it on, and Why says what is wrong. }
function OpenWindow(const Title: UnicodeString; Width, Height: LongInt; out Why: RawByteString): TPlatformWindow;

implementation

uses
  Windows, Messages, gfx.geometry, blaise.platform, ui.keycode_converter;

const
  { how far a page scrolls with one step of the wheel, as in Chromium there }
  kWheelStep = 100;
  kHeldClock = 1;
  { not in the compiler's own units }
  WM_MOUSEHWHEEL = $20E;
  WM_DPICHANGED = $2E0;
  VK_PACKET_ = $E7;
  { ToUnicodeEx leaves alone what it knows of dead keys }
  kLeaveState = 4;
  { each monitor has its own size of points, and the frame around the window follows it }
  kPerMonitor = -4;

type
  TWin32Window = class(TPlatformWindow)
  private
    FHandle: HWND;
    { what has happened and has not yet been given to anybody, from FFirst on }
    FEvents: array of TWindowEvent;
    FFirst: SizeInt;
    FCursor: TWindowCursor;
    { the buttons that are down, one bit for each }
    FButtons: LongInt;
    { Windows has been asked to tell when the mouse leaves the window }
    FIsWatched: Boolean;
    { somebody holds the edge of the window }
    FIsHeld: Boolean;
    procedure Add(const Event: TWindowEvent);
    procedure AddKind(Kind: TWindowEventKind);
    procedure TakeSize;
    procedure TakeMouse(Kind: TWindowEventKind; Button: LongInt; LParam_: LPARAM);
    procedure TakeWheel(Steps: LongInt; IsAcross: Boolean; LParam_: LPARAM);
    procedure TakeKey(Kind: TWindowEventKind; Key: WPARAM; LParam_: LPARAM);
    procedure TakeCharacter(Key: WideChar);
    { False if Windows shall do what it does by itself }
    function Take(Message: UINT; WParam_: WPARAM; LParam_: LPARAM; out Answer: LRESULT): Boolean;
  public
    constructor Create(Handle: HWND);
    destructor Destroy; override;
    function Next(out Event: TWindowEvent): Boolean; override;
    function Socket: TPlatformSocket; override;
    procedure Show(Pixels: Pointer; Stride: LongInt; const Area: TRect); override;
    procedure SetTitle(const Title: UnicodeString); override;
    procedure SetCursor(Cursor: TWindowCursor); override;
    function ClipboardText: UnicodeString; override;
    procedure SetClipboardText(const Text: UnicodeString); override;
  end;

{ These came with Windows 10 of 2016 and 2017. }
function SetProcessDpiAwarenessContext(Context: PtrInt): BOOL; stdcall; external 'user32.dll';
function GetDpiForWindow(Handle: HWND): UINT; stdcall; external 'user32.dll';
function AdjustWindowRectExForDpi(var Area: Windows.TRect; Style: DWORD; HasMenu: BOOL; ExStyle: DWORD;
  Dpi: UINT): BOOL; stdcall; external 'user32.dll';
{ the compiler's own unit has them for characters of one byte only, or not in this way }
function ToUnicodeEx(Key, ScanCode: UINT; State: PByte; Text: PWideChar; Size: LongInt; Flags: UINT;
  Layout: HKL): LongInt; stdcall; external 'user32.dll';

var
  { The one that is being made: Windows calls the procedure before it says which window it is. There is only one window,
    so it is also the one that all is meant for. }
  TheWindow: TWin32Window;

function WindowProcedure(Handle: HWND; Message: UINT; WParam_: WPARAM; LParam_: LPARAM): LRESULT; stdcall;
begin
  if (TheWindow <> nil) and (TheWindow.FHandle = Handle) then
    if TheWindow.Take(Message, WParam_, LParam_, Result) then Exit;
  Result := DefWindowProcW(Handle, Message, WParam_, LParam_);
end;

function OpenWindow(const Title: UnicodeString; Width, Height: LongInt; out Why: RawByteString): TPlatformWindow;
const
  kClass: PWideChar = 'BLAISE';
var
  Kind: WNDCLASSEXW;
  Handle: HWND;
  Area: Windows.TRect;
  Dpi: UINT;
begin
  Why := '';
  { else Windows would enlarge the finished picture, and all would be blurred }
  SetProcessDpiAwarenessContext(kPerMonitor);
  FillChar(Kind, SizeOf(Kind), 0);
  Kind.cbSize := SizeOf(Kind);
  Kind.lpfnWndProc := WndProc(@WindowProcedure);
  Kind.hInstance := HInstance;
  Kind.hIcon := LoadIcon(0, IDI_APPLICATION);
  Kind.hbrBackground := GetStockObject(WHITE_BRUSH);
  Kind.lpszClassName := kClass;
  RegisterClassExW(Kind);
  Handle := CreateWindowExW(0, kClass, PWideChar(Title), WS_OVERLAPPEDWINDOW, LongInt(CW_USEDEFAULT),
    LongInt(CW_USEDEFAULT), Width, Height, 0, 0, HInstance, nil);
  if Handle = 0 then
  begin
    Why := 'Windows does not give a window.';
    Exit(nil);
  end;
  { Only now is it known on which monitor it is. The size is without the frame. }
  Dpi := GetDpiForWindow(Handle);
  Area.Left := 0;
  Area.Top := 0;
  Area.Right := MulDiv(Width, Dpi, 96);
  Area.Bottom := MulDiv(Height, Dpi, 96);
  AdjustWindowRectExForDpi(Area, WS_OVERLAPPEDWINDOW, False, 0, Dpi);
  SetWindowPos(Handle, 0, 0, 0, Area.Right - Area.Left, Area.Bottom - Area.Top, SWP_NOMOVE or SWP_NOZORDER);
  TheWindow := TWin32Window.Create(Handle);
  ShowWindow(Handle, SW_SHOWNORMAL);
  Result := TheWindow;
end;

constructor TWin32Window.Create(Handle: HWND);
begin
  inherited Create;
  FHandle := Handle;
  TakeSize;
  FEvents := nil;
end;

destructor TWin32Window.Destroy;
begin
  TheWindow := nil;
  DestroyWindow(FHandle);
  inherited Destroy;
end;

{ --- what happens --- }

procedure TWin32Window.Add(const Event: TWindowEvent);
begin
  SetLength(FEvents, Length(FEvents) + 1);
  FEvents[High(FEvents)] := Event;
end;

procedure TWin32Window.AddKind(Kind: TWindowEventKind);
var
  Event: TWindowEvent;
begin
  Event := Default(TWindowEvent);
  Event.Kind := Kind;
  Add(Event);
end;

procedure TWin32Window.TakeSize;
var
  Area: Windows.TRect;
  NewScale: Double;
begin
  { one that lies at the lower edge of the screen has no size, but keeps it for later }
  if IsIconic(FHandle) then Exit;
  GetClientRect(FHandle, Area);
  NewScale := GetDpiForWindow(FHandle) / 96;
  if (Area.Right = FWidth) and (Area.Bottom = FHeight) and (NewScale = FScale) then Exit;
  FWidth := Area.Right;
  FHeight := Area.Bottom;
  FScale := NewScale;
  AddKind(kWindowSize);
end;

function IsDown(Key: LongInt): Boolean;
begin
  { of the time when the message was made, not of now }
  Result := GetKeyState(Key) < 0;
end;

function HeldKeys: TWindowModifiers;
begin
  Result := [];
  if IsDown(VK_SHIFT) then Include(Result, kWithShift);
  if IsDown(VK_CONTROL) then Include(Result, kWithControl);
  if IsDown(VK_MENU) then Include(Result, kWithAlt);
  if IsDown(VK_LWIN) or IsDown(VK_RWIN) then Include(Result, kWithMeta);
end;

{ Windows packs two numbers with a sign into one. }
function LowPart(Value: LPARAM): LongInt;
begin
  Result := SmallInt(Value and $FFFF);
end;

function HighPart(Value: LPARAM): LongInt;
begin
  Result := SmallInt(Value shr 16 and $FFFF);
end;

procedure TWin32Window.TakeMouse(Kind: TWindowEventKind; Button: LongInt; LParam_: LPARAM);
var
  Event: TWindowEvent;
  Watch: TTrackMouseEvent;
begin
  Event := Default(TWindowEvent);
  Event.Kind := Kind;
  Event.X := LowPart(LParam_);
  Event.Y := HighPart(LParam_);
  Event.Button := Button;
  Event.Modifiers := HeldKeys;
  { while a button is down all comes here, even from beside the window }
  if Kind = kMouseDown then
  begin
    if FButtons = 0 then SetCapture(FHandle);
    FButtons := FButtons or 1 shl Button;
  end
  else if Kind = kMouseUp then
  begin
    FButtons := FButtons and not (1 shl Button);
    if FButtons = 0 then ReleaseCapture;
  end;
  if not FIsWatched then
  begin
    { it is told once, so it has to be asked for each time }
    FIsWatched := True;
    FillChar(Watch, SizeOf(Watch), 0);
    Watch.cbSize := SizeOf(Watch);
    Watch.dwFlags := TME_LEAVE;
    Watch.hwndTrack := FHandle;
    TrackMouseEvent(Watch);
  end;
  Add(Event);
end;

{ 120 is one step. Some mice, and touch pads, give fewer at a time. }
procedure TWin32Window.TakeWheel(Steps: LongInt; IsAcross: Boolean; LParam_: LPARAM);
var
  Event: TWindowEvent;
  Place: Windows.TPoint;
begin
  Event := Default(TWindowEvent);
  Event.Kind := kMouseWheel;
  Place.X := LowPart(LParam_);
  Place.Y := HighPart(LParam_);
  { here the place is that on the screen }
  ScreenToClient(FHandle, Place);
  Event.X := Place.X;
  Event.Y := Place.Y;
  Event.Modifiers := HeldKeys;
  { away from oneself is more than 0 there, and so is to the right }
  { a wheel with steps tells of them in 120ths, and always of whole ones }
  Event.IsPrecise := Steps mod 120 <> 0;
  if IsAcross then Event.DeltaX := Steps * kWheelStep / 120 else Event.DeltaY := -Steps * kWheelStep / 120;
  Add(Event);
end;

{ --- keys --- }

type
  TNamedKey = record
    Key: Byte;
    Name: string[18];
  end;

const
  { what the keys without a letter mean. After kNonPrintableKeyMap in platform_key_map_win.cc }
  kNamedKeys: array[0..43] of TNamedKey = ((Key: VK_CANCEL; Name: 'Cancel'), (Key: VK_BACK; Name: 'Backspace'),
    (Key: VK_TAB; Name: 'Tab'), (Key: VK_CLEAR; Name: 'Clear'), (Key: VK_RETURN; Name: 'Enter'),
    (Key: VK_SHIFT; Name: 'Shift'), (Key: VK_CONTROL; Name: 'Control'), (Key: VK_MENU; Name: 'Alt'),
    (Key: VK_PAUSE; Name: 'Pause'), (Key: VK_CAPITAL; Name: 'CapsLock'), (Key: VK_ESCAPE; Name: 'Escape'),
    (Key: VK_CONVERT; Name: 'Convert'), (Key: VK_NONCONVERT; Name: 'NonConvert'), (Key: VK_ACCEPT; Name: 'Accept'),
    (Key: VK_MODECHANGE; Name: 'ModeChange'), (Key: VK_PRIOR; Name: 'PageUp'), (Key: VK_NEXT; Name: 'PageDown'),
    (Key: VK_END; Name: 'End'), (Key: VK_HOME; Name: 'Home'), (Key: VK_LEFT; Name: 'ArrowLeft'),
    (Key: VK_UP; Name: 'ArrowUp'), (Key: VK_RIGHT; Name: 'ArrowRight'), (Key: VK_DOWN; Name: 'ArrowDown'),
    (Key: VK_SELECT; Name: 'Select'), (Key: VK_PRINT; Name: 'Print'), (Key: VK_EXECUTE; Name: 'Execute'),
    (Key: VK_SNAPSHOT; Name: 'PrintScreen'), (Key: VK_INSERT; Name: 'Insert'), (Key: VK_DELETE; Name: 'Delete'),
    (Key: VK_HELP; Name: 'Help'), (Key: VK_LWIN; Name: 'Meta'), (Key: VK_RWIN; Name: 'Meta'),
    (Key: VK_APPS; Name: 'ContextMenu'), (Key: $5F; Name: 'Standby'), (Key: VK_NUMLOCK; Name: 'NumLock'),
    (Key: VK_SCROLL; Name: 'ScrollLock'), (Key: $A6; Name: 'BrowserBack'), (Key: $A7; Name: 'BrowserForward'),
    (Key: $A8; Name: 'BrowserRefresh'), (Key: $A9; Name: 'BrowserStop'), (Key: $AA; Name: 'BrowserSearch'),
    (Key: $AB; Name: 'BrowserFavorites'), (Key: $AC; Name: 'BrowserHome'), (Key: $E5; Name: 'Process'));

{ A dead key gives its accent as a character of its own. This is the one that goes onto the letter before it. }
function Combining(Accent: WideChar): WideChar;
const
  kAccents: array[0..15, 0..1] of Word = (($60, $300), ($B4, $301), ($27, $301), ($5E, $302), ($2C6, $302), ($7E, $303),
    ($AF, $304), ($2D8, $306), ($2D9, $307), ($A8, $308), ($22, $308), ($B0, $30A), ($2DD, $30B), ($2C7, $30C),
    ($B8, $327), ($2DB, $328));
var
  I: LongInt;
begin
  for I := 0 to High(kAccents) do
    if kAccents[I, 0] = Ord(Accent) then Exit(WideChar(kAccents[I, 1]));
  Result := #0;
end;

{ What the layout of the keyboard gives. Count is -1 for a dead key, and 0 if there is nothing. }
function TextOf(Key, ScanCode: UINT; IsWithoutControl: Boolean; out Count: LongInt): UnicodeString;
var
  State: array[0..255] of Byte;
  Text: array[0..15] of WideChar;
begin
  GetKeyboardState(@State);
  if IsWithoutControl then
  begin
    State[VK_CONTROL] := 0;
    State[VK_LCONTROL] := 0;
    State[VK_RCONTROL] := 0;
    State[VK_MENU] := 0;
    State[VK_LMENU] := 0;
    State[VK_RMENU] := 0;
  end;
  Count := ToUnicodeEx(Key, ScanCode, @State, @Text, Length(Text), kLeaveState, GetKeyboardLayout(0));
  Result := '';
  if Count <> 0 then SetString(Result, PWideChar(@Text), Abs(Count));
end;

procedure TWin32Window.TakeKey(Kind: TWindowEventKind; Key: WPARAM; LParam_: LPARAM);
var
  Event: TWindowEvent;
  ScanCode: UINT;
  I, Count: LongInt;
  Text: UnicodeString;
  Digits: RawByteString;
begin
  Event := Default(TWindowEvent);
  Event.Kind := Kind;
  Event.Modifiers := HeldKeys;
  ScanCode := LParam_ shr 16 and $FF;
  { bit 24 is for the keys that came with later keyboards and have the numbers of older ones }
  if LParam_ and (1 shl 24) <> 0 then Event.Code := CodeFromWindows($E000 or ScanCode)
  else Event.Code := CodeFromWindows(ScanCode);
  { it was down before }
  Event.IsRepeat := (Kind = kKeyDown) and (LParam_ and (1 shl 30) <> 0);
  for I := 0 to High(kNamedKeys) do
    if kNamedKeys[I].Key = Key then Event.Key := UnicodeString(kNamedKeys[I].Name);
  if (Key >= VK_F1) and (Key <= VK_F24) then
  begin
    Str(Key - VK_F1 + 1, Digits);
    Event.Key := 'F' + UnicodeString(Digits);
  end;
  if Event.Key = '' then
  begin
    { AltGr is Control and Alt for Windows. If that gives a letter, then the letter is all that was meant. }
    Text := TextOf(Key, ScanCode, False, Count);
    if [kWithControl, kWithAlt] <= Event.Modifiers then
    begin
      if (Count <> 0) and (Text[1] >= ' ') then Event.Modifiers := Event.Modifiers - [kWithControl, kWithAlt]
      else Text := TextOf(Key, ScanCode, True, Count);
    end
    { with Control alone it would be a control character }
    else if kWithControl in Event.Modifiers then Text := TextOf(Key, ScanCode, True, Count);
    if Count < 0 then
    begin
      Event.Key := 'Dead';
      Event.Accent := Combining(Text[1]);
    end
    else if (Count > 0) and (Text[1] >= ' ') then Event.Key := Text
    else Event.Key := 'Unidentified';
  end;
  Add(Event);
end;

{ From an input method, as those for Chinese and Japanese, or from a program that types. It has no key of its own. }
procedure TWin32Window.TakeCharacter(Key: WideChar);
var
  Event: TWindowEvent;
begin
  Event := Default(TWindowEvent);
  Event.Key := Key;
  Event.Kind := kKeyDown;
  { both halves of a character that takes two are one key }
  if (Key >= #$DC00) and (Key <= #$DFFF) and (FEvents <> nil) and (Length(FEvents[High(FEvents)].Key) = 1) and
    (FEvents[High(FEvents)].Key[1] >= #$D800) and (FEvents[High(FEvents)].Key[1] <= #$DBFF) then
  begin
    FEvents[High(FEvents)].Key := FEvents[High(FEvents)].Key + Key;
    Exit;
  end;
  Add(Event);
end;

{ --- the messages --- }

const
  kCursorNames: array[TWindowCursor] of PWideChar = (PWideChar(32512), PWideChar(32649), PWideChar(32513),
    PWideChar(32513), PWideChar(32515), PWideChar(32514), PWideChar(32650), PWideChar(32651), PWideChar(32646),
    PWideChar(32648), PWideChar(32644), PWideChar(32645), PWideChar(32644), PWideChar(32645), PWideChar(32643),
    PWideChar(32642), nil);

function TWin32Window.Take(Message: UINT; WParam_: WPARAM; LParam_: LPARAM; out Answer: LRESULT): Boolean;
var
  Paint_: TPaintStruct;
  Event: TWindowEvent;
  Limits: PMinMaxInfo;
  Place: Windows.PRect;
begin
  Answer := 0;
  Result := True;
  case Message of
    WM_CLOSE:
      { it is the browser that closes it }
      AddKind(kWindowClose);
    WM_SIZE: TakeSize;
    WM_DPICHANGED:
    begin
      { Windows says how large it should be on the other monitor }
      Place := Windows.PRect(LParam_);
      SetWindowPos(FHandle, 0, Place^.Left, Place^.Top, Place^.Right - Place^.Left, Place^.Bottom - Place^.Top,
        SWP_NOZORDER or SWP_NOACTIVATE);
      TakeSize;
    end;
    WM_GETMINMAXINFO:
    begin
      { so narrow that the browser still can be used }
      Limits := PMinMaxInfo(LParam_);
      Limits^.ptMinTrackSize.X := Round(320 * FScale);
      Limits^.ptMinTrackSize.Y := Round(240 * FScale);
    end;
    WM_ENTERSIZEMOVE:
    begin
      FIsHeld := True;
      SetTimer(FHandle, kHeldClock, 15, nil);
    end;
    WM_EXITSIZEMOVE:
    begin
      FIsHeld := False;
      KillTimer(FHandle, kHeldClock);
    end;
    WM_TIMER:
      if (WParam_ = kHeldClock) and FIsHeld and Assigned(OnHeld) then OnHeld;
    WM_ERASEBKGND:
      { all is drawn over anyway, and white in between would flicker }
      Answer := 1;
    WM_PAINT:
    begin
      BeginPaint(FHandle, Paint_);
      Event := Default(TWindowEvent);
      Event.Kind := kWindowExposed;
      Event.Area := TRect.Create(Paint_.rcPaint.Left, Paint_.rcPaint.Top, Paint_.rcPaint.Right - Paint_.rcPaint.Left,
        Paint_.rcPaint.Bottom - Paint_.rcPaint.Top);
      EndPaint(FHandle, Paint_);
      Add(Event);
    end;
    WM_SETFOCUS: AddKind(kWindowFocus);
    WM_KILLFOCUS: AddKind(kWindowBlur);
    WM_MOUSEMOVE: TakeMouse(kMouseMove, 0, LParam_);
    WM_LBUTTONDOWN: TakeMouse(kMouseDown, 0, LParam_);
    WM_LBUTTONUP: TakeMouse(kMouseUp, 0, LParam_);
    WM_MBUTTONDOWN: TakeMouse(kMouseDown, 1, LParam_);
    WM_MBUTTONUP: TakeMouse(kMouseUp, 1, LParam_);
    WM_RBUTTONDOWN: TakeMouse(kMouseDown, 2, LParam_);
    WM_RBUTTONUP: TakeMouse(kMouseUp, 2, LParam_);
    { which of the two at the side is in the upper half }
    WM_XBUTTONDOWN: TakeMouse(kMouseDown, 2 + WParam_ shr 16 and 3, LParam_);
    WM_XBUTTONUP: TakeMouse(kMouseUp, 2 + WParam_ shr 16 and 3, LParam_);
    WM_MOUSELEAVE:
    begin
      FIsWatched := False;
      AddKind(kMouseLeave);
    end;
    WM_CAPTURECHANGED:
      { Windows has taken the mouse away, as for another window that came in front }
      if LParam_ <> LPARAM(FHandle) then FButtons := 0;
    WM_MOUSEWHEEL: TakeWheel(HighPart(WParam_), False, LParam_);
    WM_MOUSEHWHEEL: TakeWheel(HighPart(WParam_), True, LParam_);
    WM_KEYDOWN, WM_KEYUP, WM_SYSKEYDOWN, WM_SYSKEYUP:
    begin
      { what a program types has no key, and comes as WM_CHAR }
      if (WParam_ and $FFFF <> VK_PACKET_) and (WParam_ <> VK_PROCESSKEY) then
        if (Message = WM_KEYDOWN) or (Message = WM_SYSKEYDOWN) then TakeKey(kKeyDown, WParam_, LParam_)
        else TakeKey(kKeyUp, WParam_, LParam_);
      { with Alt, F4 closes the window and the space bar opens its menu: that is for Windows to do }
      Result := (Message = WM_KEYDOWN) or (Message = WM_KEYUP) or (WParam_ <> VK_F4) and (WParam_ <> VK_SPACE);
    end;
    WM_CHAR: TakeCharacter(WideChar(WParam_));
    { with Alt: it would only make a sound }
    WM_SYSCHAR: Result := WParam_ <> VK_SPACE;
    WM_SETCURSOR:
      { the frame has cursors of its own }
      if LParam_ and $FFFF = HTCLIENT then
      begin
        if FCursor = kCursorNone then Windows.SetCursor(0)
        else Windows.SetCursor(LoadCursorW(0, kCursorNames[FCursor]));
        Answer := 1;
      end
      else Result := False;
  else
    Result := False;
  end;
end;

function TWin32Window.Next(out Event: TWindowEvent): Boolean;
var
  Message: TMsg;
begin
  { While the window is held Windows sees to the messages itself. }
  if not FIsHeld then
    while (FFirst > High(FEvents)) and PeekMessageW(Message, 0, 0, 0, PM_REMOVE) do
    begin
      { The letters of real keys are looked up above. WM_CHAR is only wanted for what an input method or a program types. }
      if (Message.message = WM_KEYDOWN) and (Message.wParam and $FFFF = VK_PACKET_) or
        (Message.message <> WM_KEYDOWN) and (Message.message <> WM_SYSKEYDOWN) or
        (Message.wParam = VK_PROCESSKEY) then TranslateMessage(Message);
      DispatchMessageW(Message);
    end;
  Result := FFirst <= High(FEvents);
  if not Result then
  begin
    FEvents := nil;
    FFirst := 0;
    Event := Default(TWindowEvent);
    Exit;
  end;
  Event := FEvents[FFirst];
  Inc(FFirst);
end;

function TWin32Window.Socket: TPlatformSocket;
begin
  Result := WindowMessages;
end;

{ --- the picture --- }

{ Windows counts the rows of a picture from below, unless its height is less than 0. }
procedure TWin32Window.Show(Pixels: Pointer; Stride: LongInt; const Area: TRect);
var
  R: TRect;
  Info: TBitmapInfo;
  Context: HDC;
begin
  R := Area;
  R.Intersect(TRect.Create(0, 0, FWidth, FHeight));
  if R.IsEmpty then Exit;
  FillChar(Info, SizeOf(Info), 0);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := Stride div 4;
  Info.bmiHeader.biHeight := -R.Height;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;
  Context := GetDC(FHandle);
  StretchDIBits(Context, R.X, R.Y, R.Width, R.Height, R.X, 0, R.Width, R.Height, PByte(Pixels) + PtrInt(R.Y) * Stride,
    Info, DIB_RGB_COLORS, SRCCOPY);
  ReleaseDC(FHandle, Context);
end;

procedure TWin32Window.SetTitle(const Title: UnicodeString);
begin
  SetWindowTextW(FHandle, PWideChar(Title));
end;

procedure TWin32Window.SetCursor(Cursor: TWindowCursor);
var
  Place: Windows.TPoint;
begin
  if Cursor = FCursor then Exit;
  FCursor := Cursor;
  { Windows asks for it when the mouse moves. It is told at once here, if the mouse is over the window }
  GetCursorPos(Place);
  if WindowFromPoint(Place) = FHandle then SendMessageW(FHandle, WM_SETCURSOR, FHandle, HTCLIENT);
end;

{ --- the clipboard --- }

{ Lines end with two characters there. }
function TWin32Window.ClipboardText: UnicodeString;
var
  Memory: THandle;
  Text: PWideChar;
begin
  Result := '';
  if not OpenClipboard(FHandle) then Exit;
  Memory := GetClipboardData(CF_UNICODETEXT);
  if Memory <> 0 then
  begin
    Text := GlobalLock(Memory);
    while (Text <> nil) and (Text^ <> #0) do
    begin
      if (Text^ <> #13) or (Text[1] <> #10) then Result := Result + Text^;
      Inc(Text);
    end;
    GlobalUnlock(Memory);
  end;
  CloseClipboard;
end;

procedure TWin32Window.SetClipboardText(const Text: UnicodeString);
var
  Memory: THandle;
  Lines: UnicodeString;
  I: SizeInt;
begin
  Lines := '';
  for I := 1 to Length(Text) do
  begin
    if (Text[I] = #10) and ((I = 1) or (Text[I - 1] <> #13)) then Lines := Lines + #13;
    Lines := Lines + Text[I];
  end;
  if not OpenClipboard(FHandle) then Exit;
  EmptyClipboard;
  { with the zero at the end. It belongs to Windows from then on }
  Memory := GlobalAlloc(GMEM_MOVEABLE, (Length(Lines) + 1) * 2);
  if Memory <> 0 then
  begin
    Move(PWideChar(Lines)^, GlobalLock(Memory)^, (Length(Lines) + 1) * 2);
    GlobalUnlock(Memory);
    if SetClipboardData(CF_UNICODETEXT, Memory) = 0 then GlobalFree(Memory);
  end;
  CloseClipboard;
end;

end.
