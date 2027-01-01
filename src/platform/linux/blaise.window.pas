{ blaise.window - windows on Linux, with the X Window System. Desktops with Wayland have a server for it too. There is
  one unit of this name for each system, with the same interface: see ui.platform_window. After Chromium 150's
  ui/ozone/platform/x11/x11_window.cc and ui/base/x/x11_clipboard_helper.cc. Copyright 2013 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: the server is spoken to without a library (x11.connection), and the keyboard is read as the
  core of X has it, with two groups of four letters for each key. }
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
  SysUtils, gfx.geometry, blaise.platform, ui.keycode_converter, x11.connection;

const
  { requests }
  kCreateWindow = 1;
  kChangeWindowAttributes = 2;
  kMapWindow = 8;
  kSetSelectionOwner = 22;
  kConvertSelection = 24;
  kSendEvent = 25;
  kOpenFont = 45;
  kCreatePixmap = 53;
  kCreateGC = 55;
  kPutImage = 72;
  kCreateCursor = 93;
  kCreateGlyphCursor = 94;
  kGetKeyboardMapping = 101;
  kGetModifierMapping = 119;
  { events }
  kKeyPress = 2;
  kKeyRelease = 3;
  kButtonPress = 4;
  kButtonRelease = 5;
  kMotionNotify = 6;
  kLeaveNotify = 8;
  kFocusIn = 9;
  kFocusOut = 10;
  kExpose = 12;
  kDestroyNotify = 17;
  kConfigureNotify = 22;
  kPropertyNotify = 28;
  kSelectionClear = 29;
  kSelectionRequest = 30;
  kSelectionNotify = 31;
  kClientMessage = 33;
  kMappingNotify = 34;
  { of the state that comes with keys and the mouse }
  kShiftMask = 1;
  kLockMask = 2;
  kControlMask = 4;
  { how far a page scrolls with one step of the wheel: what Chromium has on Linux }
  kWheelStep = 53;
  { atoms with fixed numbers }
  kAtomAtom = 4;
  kStringAtom = 31;
  kResourceManager = 23;
  { no more of a text is copied between programs }
  kLargestCopy = 64 * 1024 * 1024;

type
  { names that the server has numbers for }
  TNames = record
    Protocols, DeleteWindow, NetName, Utf8, Clipboard, Targets, Ours, Incremental, Pid, Kind, KindNormal: LongWord;
  end;

  TX11Window = class(TPlatformWindow)
  private
    FX: TX11Connection;
    FWindow, FGC: LongWord;
    FNames: TNames;
    { Of the keyboard: the letters of each key from FFirstKey on, FPerKey of them for each. }
    FFirstKey, FPerKey: LongInt;
    FKeySyms: array of LongWord;
    { which bits of the state are Alt, the Windows key, Num Lock, and the key for the third letter }
    FAltMask, FMetaMask, FNumLockMask, FLevel3Mask: Word;
    { keys that are down, to know those that come again }
    FIsDown: array[0..255] of Boolean;
    FCursor: TWindowCursor;
    FCursors: array[TWindowCursor] of LongWord;
    FCursorFont: LongWord;
    { what somebody has copied here. Others ask us for it as long as FOwnsClipboard }
    FCopied: UnicodeString;
    FOwnsClipboard: Boolean;
    { of the last thing that somebody has done, as some requests want it }
    FTime: LongWord;
    procedure ReadKeyboard;
    procedure ReadScale;
    function ModifiersOf(State: Word): TWindowModifiers;
    { which of its letters a key means with that state }
    function KeySymOf(KeyCode: LongInt; State: Word): LongWord;
    procedure TakeKey(const M: TX11Message; var Event: TWindowEvent);
    { False if it is of no interest to anybody }
    function TakeButton(const M: TX11Message; var Event: TWindowEvent): Boolean;
    function Translate(const M: TX11Message; out Event: TWindowEvent): Boolean;
    { some program wants what was copied here }
    procedure AnswerSelection(const M: TX11Message);
    function MakeCursor(Cursor: TWindowCursor): LongWord;
  public
    constructor Create(X: TX11Connection; const Title: UnicodeString; AWidth, AHeight: LongInt);
    destructor Destroy; override;
    function Next(out Event: TWindowEvent): Boolean; override;
    function Socket: TPlatformSocket; override;
    procedure Show(Pixels: Pointer; Stride: LongInt; const Area: TRect); override;
    procedure SetTitle(const Title: UnicodeString); override;
    procedure SetCursor(Cursor: TWindowCursor); override;
    function ClipboardText: UnicodeString; override;
    procedure SetClipboardText(const Text: UnicodeString); override;
  end;

function OpenWindow(const Title: UnicodeString; Width, Height: LongInt; out Why: RawByteString): TPlatformWindow;
var
  X: TX11Connection;
  Display: PAnsiChar;
begin
  Result := nil;
  Why := '';
  Display := PlatformEnv('DISPLAY');
  if Display = nil then
  begin
    Why := 'There is no desktop: DISPLAY is not set.';
    Exit;
  end;
  X := TX11Connection.Create(Display);
  if X.IsLost then
    Why := 'The display ' + RawByteString(Display) + ' does not answer, or does not let this program in.'
  else if not X.Screen.IsOrdinary then
    Why := 'The display ' + RawByteString(Display) + ' does not have 24 bits for each pixel.'
  else
    Exit(TX11Window.Create(X, Title, Width, Height));
  X.Free;
end;

{ 32 bits as the server wants them within a property }
function Packed32(const Values: array of LongWord): RawByteString;
var
  I: LongInt;
begin
  SetLength(Result, Length(Values) * 4);
  for I := 0 to High(Values) do
    PLongWord(@Result[1 + I * 4])^ := NtoLE(Values[I]);
end;

constructor TX11Window.Create(X: TX11Connection; const Title: UnicodeString; AWidth, AHeight: LongInt);
const
  kEventMaskValue = $800;
  kBackPixelValue = 2;
  kGravityValue = $10;
  { keys, buttons, moves, leaving, exposure, size, focus, and changes of properties }
  kWanted = 1 or 2 or 4 or 8 or $20 or $40 or $8000 or $20000 or $200000 or $400000;
  kUseExtension = 0;
  kPerClientFlags = 21;
var
  Xkb: Byte;
  M: TX11Message;
begin
  inherited Create;
  FX := X;
  FNames.Protocols := X.Atom('WM_PROTOCOLS');
  FNames.DeleteWindow := X.Atom('WM_DELETE_WINDOW');
  FNames.NetName := X.Atom('_NET_WM_NAME');
  FNames.Utf8 := X.Atom('UTF8_STRING');
  FNames.Clipboard := X.Atom('CLIPBOARD');
  FNames.Targets := X.Atom('TARGETS');
  FNames.Ours := X.Atom('BLAISE_SELECTION');
  FNames.Incremental := X.Atom('INCR');
  FNames.Kind := X.Atom('_NET_WM_WINDOW_TYPE');
  FNames.KindNormal := X.Atom('_NET_WM_WINDOW_TYPE_NORMAL');
  ReadScale;
  FWidth := Round(AWidth * FScale);
  FHeight := Round(AHeight * FScale);
  { With the extension for keyboards a key that is held only goes down again and again, and does not come up in between.
    And the state then says which group of letters is chosen. }
  Xkb := X.Extension('XKEYBOARD');
  if Xkb <> 0 then
  begin
    X.Start(Xkb, kUseExtension);
    X.Put16(1);
    X.Put16(0);
    X.Finish;
    if X.Answer(M) and (M.GetByte(1) <> 0) then
    begin
      X.Start(Xkb, kPerClientFlags);
      { the keyboard that all use }
      X.Put16($100);
      X.Put16(0);
      { which flags are changed, and to what }
      X.Put32(1);
      X.Put32(1);
      X.Put32(0);
      X.Put32(0);
      X.Put32(0);
      X.Finish;
      X.Answer(M);
    end;
  end;
  ReadKeyboard;

  FWindow := X.NewId;
  X.Start(kCreateWindow, X.Screen.Depth);
  X.Put32(FWindow);
  X.Put32(X.Screen.Root);
  X.Put16(0);
  X.Put16(0);
  X.Put16(FWidth);
  X.Put16(FHeight);
  { no border, and one that can be drawn in }
  X.Put16(0);
  X.Put16(1);
  X.Put32(X.Screen.Visual);
  X.Put32(kBackPixelValue or kGravityValue or kEventMaskValue);
  X.Put32(X.Screen.WhitePixel);
  { what there is stays at the upper left corner when the size changes }
  X.Put32(1);
  X.Put32(kWanted);
  X.Finish;
  SetTitle(Title);
  { how the window manager finds out that this window is the browser's, and that it wants to be asked before it goes }
  X.SetProperty(FWindow, X.Atom('WM_CLASS'), kStringAtom, 8, 'blaise'#0'Blaise'#0);
  X.SetProperty(FWindow, FNames.Protocols, kAtomAtom, 32, Packed32([FNames.DeleteWindow]));
  X.SetProperty(FWindow, FNames.Kind, kAtomAtom, 32, Packed32([FNames.KindNormal]));
  FGC := X.NewId;
  X.Start(kCreateGC, 0);
  X.Put32(FGC);
  X.Put32(FWindow);
  X.Put32(0);
  X.Finish;
  X.Start(kMapWindow, 0);
  X.Put32(FWindow);
  X.Finish;
  X.Flush;
end;

destructor TX11Window.Destroy;
begin
  { the window goes with the connection }
  FX.Free;
  inherited Destroy;
end;

{ The settings of the desktop, as lines of text. One of them says how many dots there are to an inch, which is 96 for
  screens where a pixel is a pixel. }
procedure TX11Window.ReadScale;
const
  kName = 'Xft.dpi:';
var
  Text: RawByteString;
  At, Code: LongInt;
  Dots: Double;
begin
  { the line may be the first one }
  Text := #10 + FX.PropertyOf(FX.Screen.Root, kResourceManager) + #10;
  At := Pos(RawByteString(#10 + kName), Text);
  if At = 0 then
    Exit;
  Text := Copy(Text, At + 1 + Length(kName), 20);
  Val(Trim(Copy(Text, 1, Pos(#10, Text) - 1)), Dots, Code);
  if (Code = 0) and (Dots >= 48) and (Dots <= 960) then
    FScale := Dots / 96;
end;

{ --- the keyboard --- }

procedure TX11Window.ReadKeyboard;
const
  kFirst = 8;
  kLast = 255;
  kNumLock = $FF7F;
  kAltLeft = $FFE9;
  kAltRight = $FFEA;
  kSuperLeft = $FFEB;
  kSuperRight = $FFEC;
  kLevel3Shift = $FE03;
var
  M: TX11Message;
  I, J, PerModifier, KeyCode: LongInt;
  KeySym: LongWord;
begin
  FX.Start(kGetKeyboardMapping, 0);
  FX.Put8(kFirst);
  FX.Put8(kLast - kFirst + 1);
  FX.Put16(0);
  FX.Finish;
  if not FX.Answer(M) then
    Exit;
  FFirstKey := kFirst;
  FPerKey := M.GetByte(1);
  SetLength(FKeySyms, (kLast - kFirst + 1) * FPerKey);
  for I := 0 to High(FKeySyms) do
    FKeySyms[I] := M.Get32(32 + I * 4);
  { There are eight modifiers. The first three are Shift, Lock and Control; what the others are, one sees from the keys
    that belong to them. }
  FX.Start(kGetModifierMapping, 0);
  FX.Finish;
  if not FX.Answer(M) then
    Exit;
  PerModifier := M.GetByte(1);
  FAltMask := 0;
  FMetaMask := 0;
  FNumLockMask := 0;
  FLevel3Mask := 0;
  for I := 3 to 7 do
    for J := 0 to PerModifier - 1 do
    begin
      KeyCode := M.GetByte(32 + I * PerModifier + J);
      if KeyCode < kFirst then
        Continue;
      for KeySym in Copy(FKeySyms, (KeyCode - kFirst) * FPerKey, FPerKey) do
        case KeySym of
          kNumLock: FNumLockMask := 1 shl I;
          kAltLeft, kAltRight: FAltMask := 1 shl I;
          kSuperLeft, kSuperRight: FMetaMask := 1 shl I;
          kLevel3Shift: FLevel3Mask := 1 shl I;
        end;
    end;
end;

function TX11Window.ModifiersOf(State: Word): TWindowModifiers;
begin
  Result := [];
  if State and kShiftMask <> 0 then
    Include(Result, kWithShift);
  if State and kControlMask <> 0 then
    Include(Result, kWithControl);
  if State and FAltMask <> 0 then
    Include(Result, kWithAlt);
  if State and FMetaMask <> 0 then
    Include(Result, kWithMeta);
end;

{ The letters of a key come in this order: of the first group the ones without and with Shift, the same of the second
  group, and then of both those with the key for the third letter, without and with Shift. }
function TX11Window.KeySymOf(KeyCode: LongInt; State: Word): LongWord;
var
  Base: LongInt;

  { Group is 0 or 2, Level 0 to 3 }
  function At(Group, Level: LongInt): LongWord;
  var
    Index: LongInt;
  begin
    if Level < 2 then
      Index := Group + Level
    else
      Index := 4 + Group + Level - 2;
    if Index >= FPerKey then
      Exit(0);
    Result := FKeySyms[Base + Index];
  end;

var
  Group, Level: LongInt;
  Plain, Shifted: LongWord;
  Letter: WideChar;
begin
  Result := 0;
  Base := (KeyCode - FFirstKey) * FPerKey;
  if (KeyCode < FFirstKey) or (Base + FPerKey > Length(FKeySyms)) then
    Exit;
  Group := 0;
  { bits 13 and 14 are the group. Only two of the four can be asked for in this way }
  if (State shr 13) and 1 <> 0 then
    Group := 2;
  if (At(Group, 0) = 0) and (At(Group, 1) = 0) then
    Group := 0;
  Level := 0;
  if State and FLevel3Mask <> 0 then
    Level := 2;
  if (At(Group, Level) = 0) and (At(Group, Level + 1) = 0) then
    Level := 0;
  Plain := At(Group, Level);
  Shifted := At(Group, Level + 1);
  if Shifted = 0 then
    Shifted := Plain;
  { The keys with numbers beside the others mean the numbers with Num Lock. }
  if (State and FNumLockMask <> 0) and (Shifted >= $FF80) and (Shifted <= $FFBD) then
  begin
    if State and kShiftMask <> 0 then
      Exit(Plain);
    Exit(Shifted);
  end;
  if State and kShiftMask <> 0 then
    Result := Shifted
  else
    Result := Plain;
  { Caps Lock is only for what has a large form and a small one. }
  if State and kLockMask <> 0 then
  begin
    Letter := UnicodeFromKeySym(Plain);
    if (Letter <> #0) and (Letter <> UnicodeFromKeySym(Shifted)) and
      (WideUpperCase(Letter) = UnicodeString(UnicodeFromKeySym(Shifted))) then
      if State and kShiftMask <> 0 then
        Result := Plain
      else
        Result := Shifted;
  end;
end;

procedure TX11Window.TakeKey(const M: TX11Message; var Event: TWindowEvent);
var
  KeyCode: LongInt;
  Held: TWindowModifiers;
begin
  KeyCode := M.GetByte(1);
  { The numbers of keys are those of the kernel with 8 added, since X once had its own for the first ones. }
  Event.Code := CodeFromEvdev(KeyCode - 8);
  Event.Key := KeyFromKeySym(KeySymOf(KeyCode, M.Get16(28)), Event.Accent);
  if Event.Kind = kKeyDown then
    Event.IsRepeat := FIsDown[KeyCode];
  FIsDown[KeyCode] := Event.Kind = kKeyDown;
  { The state is that from before the key, but pages want to hear of Shift as held when Shift itself goes down. }
  Held := [];
  if Event.Key = 'Shift' then
    Held := [kWithShift]
  else if Event.Key = 'Control' then
    Held := [kWithControl]
  else if Event.Key = 'Alt' then
    Held := [kWithAlt]
  else if Event.Key = 'Meta' then
    Held := [kWithMeta];
  if Event.Kind = kKeyDown then
    Event.Modifiers := Event.Modifiers + Held
  else
    Event.Modifiers := Event.Modifiers - Held;
end;

{ --- events --- }

{ The wheel is four buttons here: up, down, left and right. }
function TX11Window.TakeButton(const M: TX11Message; var Event: TWindowEvent): Boolean;
begin
  Result := True;
  case M.GetByte(1) of
    1..3: Event.Button := M.GetByte(1) - 1;
    8, 9: Event.Button := M.GetByte(1) - 5;
    4..7:
      begin
        { each step is a press and a release }
        if Event.Kind = kMouseUp then
          Exit(False);
        Event.Kind := kMouseWheel;
        case M.GetByte(1) of
          4: Event.DeltaY := -kWheelStep;
          5: Event.DeltaY := kWheelStep;
          6: Event.DeltaX := -kWheelStep;
          7: Event.DeltaX := kWheelStep;
        end;
      end;
  else
    Result := False;
  end;
end;

{ False if it is nothing for the browser }
function TX11Window.Translate(const M: TX11Message; out Event: TWindowEvent): Boolean;
var
  NewWidth, NewHeight: LongInt;
begin
  Event := Default(TWindowEvent);
  Result := True;
  case M.Kind of
    kKeyPress..kMotionNotify, kLeaveNotify:
      begin
        FTime := M.Get32(4);
        Event.X := M.GetInt16(24);
        Event.Y := M.GetInt16(26);
        Event.Modifiers := ModifiersOf(M.Get16(28));
      end;
  end;
  case M.Kind of
    kKeyPress:
      begin
        Event.Kind := kKeyDown;
        TakeKey(M, Event);
      end;
    kKeyRelease:
      begin
        Event.Kind := kKeyUp;
        TakeKey(M, Event);
      end;
    kButtonPress:
      begin
        Event.Kind := kMouseDown;
        Result := TakeButton(M, Event);
      end;
    kButtonRelease:
      begin
        Event.Kind := kMouseUp;
        Result := TakeButton(M, Event);
      end;
    kMotionNotify:
      Event.Kind := kMouseMove;
    kLeaveNotify:
      { also comes when some program takes hold of the mouse; only the ordinary kind counts }
      if M.GetByte(30) = 0 then
        Event.Kind := kMouseLeave
      else
        Result := False;
    kFocusIn:
      Event.Kind := kWindowFocus;
    kFocusOut:
      begin
        Event.Kind := kWindowBlur;
        { their coming up will not be told }
        FillChar(FIsDown, SizeOf(FIsDown), 0);
      end;
    kExpose:
      begin
        Event.Kind := kWindowExposed;
        Event.Area := TRect.Create(M.Get16(8), M.Get16(10), M.Get16(12), M.Get16(14));
      end;
    kConfigureNotify:
      begin
        NewWidth := M.Get16(20);
        NewHeight := M.Get16(22);
        { it is told of a new place, too }
        Result := (NewWidth <> FWidth) or (NewHeight <> FHeight);
        FWidth := NewWidth;
        FHeight := NewHeight;
        Event.Kind := kWindowSize;
      end;
    kClientMessage:
      begin
        Event.Kind := kWindowClose;
        Result := (M.Get32(8) = FNames.Protocols) and (M.Get32(12) = FNames.DeleteWindow);
      end;
    kDestroyNotify:
      Event.Kind := kWindowClose;
    kSelectionRequest:
      begin
        AnswerSelection(M);
        Result := False;
      end;
    kSelectionClear:
      begin
        { somebody has copied something in another program }
        FOwnsClipboard := False;
        FCopied := '';
        Result := False;
      end;
    kMappingNotify:
      begin
        { another keyboard, or another layout }
        ReadKeyboard;
        Result := False;
      end;
  else
    Result := False;
  end;
end;

function TX11Window.Next(out Event: TWindowEvent): Boolean;
var
  M: TX11Message;
begin
  while FX.NextEvent(M) do
    if Translate(M, Event) then
      Exit(True);
  FX.Flush;
  Result := FX.IsLost;
  { without a server there is nothing to be seen any more }
  if Result then
  begin
    Event := Default(TWindowEvent);
    Event.Kind := kWindowClose;
  end;
end;

function TX11Window.Socket: TPlatformSocket;
begin
  Result := FX.Handle;
end;

{ --- the picture --- }

{ In stripes, as a request can only have so many bytes. }
procedure TX11Window.Show(Pixels: Pointer; Stride: LongInt; const Area: TRect);
const
  kZPixmap = 2;
  kHead = 28;
var
  R: TRect;
  RowBytes, Rows, MostRows, Y, I: LongInt;
begin
  R := Area;
  R.Intersect(TRect.Create(0, 0, FWidth, FHeight));
  if R.IsEmpty then
    Exit;
  RowBytes := R.Width * 4;
  MostRows := (FX.Longest - kHead) div LongWord(RowBytes);
  { a megabyte at a time is enough }
  if MostRows > 1024 * 1024 div RowBytes + 1 then
    MostRows := 1024 * 1024 div RowBytes + 1;
  Y := R.Y;
  while Y < R.Bottom do
  begin
    Rows := R.Bottom - Y;
    if Rows > MostRows then
      Rows := MostRows;
    FX.Start(kPutImage, kZPixmap);
    FX.Put32(FWindow);
    FX.Put32(FGC);
    FX.Put16(R.Width);
    FX.Put16(Rows);
    FX.Put16(R.X);
    FX.Put16(Y);
    { nothing is left out at the left }
    FX.Put8(0);
    FX.Put8(FX.Screen.Depth);
    FX.Put16(0);
    for I := 0 to Rows - 1 do
      FX.PutBytes(PByte(Pixels) + PtrInt(Y + I) * Stride + R.X * 4, RowBytes);
    FX.Finish;
    Inc(Y, Rows);
  end;
  FX.Flush;
end;

procedure TX11Window.SetTitle(const Title: UnicodeString);
const
  kNameAtom = 39;
var
  Text: RawByteString;
begin
  Text := UTF8Encode(Title);
  FX.SetProperty(FWindow, FNames.NetName, FNames.Utf8, 8, Text);
  { for old window managers }
  FX.SetProperty(FWindow, kNameAtom, FNames.Utf8, 8, Text);
  FX.Flush;
end;

{ X brings a font along whose letters are shapes for the mouse. Each has its mask behind it. }
function TX11Window.MakeCursor(Cursor: TWindowCursor): LongWord;
const
  kShapes: array[TWindowCursor] of Word = (
    { left_ptr, hand2, xterm twice, crosshair, watch twice }
    68, 60, 152, 152, 34, 150, 150,
    { question_arrow, fleur, circle }
    92, 52, 24,
    { sb_h_double_arrow and sb_v_double_arrow, twice }
    108, 116, 108, 116,
    { top_right_corner, top_left_corner, and none }
    136, 134, 0);
var
  Pixmap: LongWord;
  I: LongInt;
begin
  Result := FX.NewId;
  if Cursor = kCursorNone then
  begin
    { a picture of one point, which its mask hides }
    Pixmap := FX.NewId;
    FX.Start(kCreatePixmap, 1);
    FX.Put32(Pixmap);
    FX.Put32(FWindow);
    FX.Put16(1);
    FX.Put16(1);
    FX.Finish;
    FX.Start(kCreateCursor, 0);
    FX.Put32(Result);
    FX.Put32(Pixmap);
    FX.Put32(Pixmap);
    for I := 1 to 8 do
      FX.Put16(0);
    FX.Finish;
    Exit;
  end;
  if FCursorFont = 0 then
  begin
    FCursorFont := FX.NewId;
    FX.Start(kOpenFont, 0);
    FX.Put32(FCursorFont);
    FX.Put16(Length('cursor'));
    FX.Put16(0);
    FX.PutText('cursor');
    FX.Finish;
  end;
  FX.Start(kCreateGlyphCursor, 0);
  FX.Put32(Result);
  FX.Put32(FCursorFont);
  FX.Put32(FCursorFont);
  FX.Put16(kShapes[Cursor]);
  FX.Put16(kShapes[Cursor] + 1);
  { black with a white edge }
  for I := 1 to 3 do
    FX.Put16(0);
  for I := 1 to 3 do
    FX.Put16($FFFF);
  FX.Finish;
end;

procedure TX11Window.SetCursor(Cursor: TWindowCursor);
const
  kCursorValue = $4000;
begin
  if Cursor = FCursor then
    Exit;
  FCursor := Cursor;
  if FCursors[Cursor] = 0 then
    FCursors[Cursor] := MakeCursor(Cursor);
  FX.Start(kChangeWindowAttributes, 0);
  FX.Put32(FWindow);
  FX.Put32(kCursorValue);
  FX.Put32(FCursors[Cursor]);
  FX.Finish;
  FX.Flush;
end;

{ --- the clipboard --- }

{ X has no place where copied things are kept. The program they were copied in says that it has them, and all others ask
  it. The answer comes as a property of the window that asks, and if it is long, in parts: each time that we have taken
  one away the next one is put there, and an empty one comes at the end. }
function TX11Window.ClipboardText: UnicodeString;
var
  M: TX11Message;
  Text, Part: RawByteString;
begin
  if FOwnsClipboard then
    Exit(FCopied);
  Result := '';
  FX.Start(kConvertSelection, 0);
  FX.Put32(FWindow);
  FX.Put32(FNames.Clipboard);
  FX.Put32(FNames.Utf8);
  FX.Put32(FNames.Ours);
  FX.Put32(FTime);
  FX.Finish;
  if not FX.WaitForEvent(kSelectionNotify, M) or (M.Get32(20) = 0) then
    Exit;
  Text := FX.PropertyOf(FWindow, FNames.Ours, True);
  if FX.TypeOfProperty = FNames.Incremental then
  begin
    { it comes in parts, and what has come is only how long all will be }
    Text := '';
    while FX.WaitForEvent(kPropertyNotify, M) do
    begin
      { put there, not taken away }
      if (M.Get32(8) <> FNames.Ours) or (M.GetByte(16) <> 0) then
        Continue;
      Part := FX.PropertyOf(FWindow, FNames.Ours, True);
      if (Part = '') or (Length(Text) + Length(Part) > kLargestCopy) then
        Break;
      Text := Text + Part;
    end;
  end;
  Result := UTF8Decode(Text);
end;

procedure TX11Window.SetClipboardText(const Text: UnicodeString);
begin
  FCopied := Text;
  FOwnsClipboard := True;
  FX.Start(kSetSelectionOwner, 0);
  FX.Put32(FWindow);
  FX.Put32(FNames.Clipboard);
  FX.Put32(FTime);
  FX.Finish;
  FX.Flush;
end;

procedure TX11Window.AnswerSelection(const M: TX11Message);
var
  Asker, Target, Place: LongWord;
  Text: RawByteString;
  I: LongInt;
begin
  Asker := M.Get32(12);
  Target := M.Get32(20);
  Place := M.Get32(24);
  { old programs give no name for the place }
  if Place = 0 then
    Place := Target;
  Text := UTF8Encode(FCopied);
  if Target = FNames.Targets then
    { in which ways the text can be had }
    FX.SetProperty(Asker, Place, kAtomAtom, 32, Packed32([FNames.Targets, FNames.Utf8, kStringAtom]))
  else if ((Target = FNames.Utf8) or (Target = kStringAtom)) and FOwnsClipboard and
    (LongWord(Length(Text)) < FX.Longest - 64) then
    FX.SetProperty(Asker, Place, Target, 8, Text)
  else
    Place := 0;
  FX.Start(kSendEvent, 0);
  FX.Put32(Asker);
  FX.Put32(0);
  { the event, which is 32 bytes long }
  FX.Put8(kSelectionNotify);
  FX.Put8(0);
  FX.Put16(0);
  FX.Put32(M.Get32(4));
  FX.Put32(Asker);
  FX.Put32(M.Get32(16));
  FX.Put32(Target);
  FX.Put32(Place);
  for I := 1 to 2 do
    FX.Put32(0);
  FX.Finish;
  FX.Flush;
end;

end.
