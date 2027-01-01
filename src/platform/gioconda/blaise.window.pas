{ blaise.window - windows on the desktop of GIOCONDA. There is one unit of this name for each system, with the same
  interface: see ui.platform_window. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A program opens /dev/window and asks for a window. It draws in its own memory, and the kernel copies what it shows to
  the desktop. What somebody does comes back as events that are read from the same file.

  The desktop tells less than others do: it knows one button of the mouse, and tells of a key only when it goes down. So
  a key that goes down is said to come up at once. }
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
  cunix, gfx.geometry, blaise.platform, blaise.window_mark, ui.keycode_converter;

const
  { how far a page scrolls with one step of the wheel }
  kWheelStep = 53;
  { no more of a text is copied: what the kernel has room for }
  kLargestCopy = 1024 * 1024;

type
  TGiocondaWindow = class(TPlatformWindow)
  private
    FHandle: LongInt;
    { events that have been read but not yet given to anybody, from FFirst on }
    FEvents: array[0..15] of TWinEvent;
    FFirst, FCount: LongInt;
    { the key that is about to come up }
    FRelease: TWindowEvent;
    FHasRelease: Boolean;
    { when that key came, in microseconds, and whether it was only held }
    FKeyAt: Int64;
    FWasHeld: Boolean;
    FCursor: TWindowCursor;
    FIsLost: Boolean;
    procedure Ask(Kind, A, B, C, D: LongInt; const Text: RawByteString);
    { False if there is none. IsWaited: it stays until there is one }
    function ReadEvent(out E: TWinEvent; IsWaited: Boolean): Boolean;
    { False if it is of no interest to anybody }
    function Translate(const E: TWinEvent; out Event: TWindowEvent): Boolean;
    procedure TakeKey(const E: TWinEvent; var Event: TWindowEvent);
  public
    constructor Create(Handle: LongInt; const Title: UnicodeString; AWidth, AHeight: LongInt);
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
  Handle: LongInt;
begin
  Why := '';
  Handle := fdopen('/dev/window', O_RDWR);
  if Handle < 0 then
  begin
    Why := 'There is no desktop to open a window on.';
    Exit(nil);
  end;
  fcntl(Handle, F_SETFD, FD_CLOEXEC);
  Result := TGiocondaWindow.Create(Handle, Title, Width, Height);
end;

constructor TGiocondaWindow.Create(Handle: LongInt; const Title: UnicodeString; AWidth, AHeight: LongInt);
var
  E: TWinEvent;
begin
  inherited Create;
  FHandle := Handle;
  { 1: its size may be changed }
  Ask(WR_OPEN, AWidth, AHeight, 1, 0, UTF8Encode(Title));
  { The first event says how large it is, which may be less if the screen is small. }
  repeat
    if not ReadEvent(E, True) then
      Break;
  until (E.kind = WE_SIZE) or (E.kind = WE_CLOSE);
  FWidth := E.x;
  FHeight := E.y;
  { so narrow that the browser still can be used }
  Ask(WR_MINSIZE, 300, 200, 0, 0, '');
end;

destructor TGiocondaWindow.Destroy;
begin
  { the desktop then takes the window away }
  fdclose(FHandle);
  inherited Destroy;
end;

procedure TGiocondaWindow.Ask(Kind, A, B, C, D: LongInt; const Text: RawByteString);
var
  R: TWinRequest;
  Count: LongInt;
begin
  FillChar(R, SizeOf(R), 0);
  R.kind := Kind;
  R.a := A;
  R.b := B;
  R.c := C;
  R.d := D;
  { it ends with a zero }
  Count := Length(Text);
  if Count > High(R.text) then
    Count := High(R.text);
  { and not within a character }
  while (Count > 0) and (Count < Length(Text)) and (Ord(Text[Count + 1]) and $C0 = $80) do
    Dec(Count);
  if Count > 0 then
    Move(Text[1], R.text, Count);
  ioctl(FHandle, WIO_ASK, @R);
end;

function TGiocondaWindow.ReadEvent(out E: TWinEvent; IsWaited: Boolean): Boolean;
var
  P: cunix.TPollFd;
  Got: LongInt;
begin
  Result := False;
  FillChar(E, SizeOf(E), 0);
  if FIsLost then
    Exit;
  if FCount = 0 then
  begin
    P.fd := FHandle;
    P.events := POLLIN;
    P.revents := 0;
    if not IsWaited and (poll(@P, 1, 0) <= 0) then
      Exit;
    Got := fdread(FHandle, FEvents, SizeOf(FEvents));
    if Got < 0 then
      Exit;
    if Got = 0 then
    begin
      { the desktop has gone }
      FIsLost := True;
      E.kind := WE_CLOSE;
      Exit(True);
    end;
    FFirst := 0;
    FCount := Got div SizeOf(TWinEvent);
    if FCount = 0 then
      Exit;
  end;
  E := FEvents[FFirst];
  Inc(FFirst);
  Dec(FCount);
  Result := True;
end;

function TGiocondaWindow.Next(out Event: TWindowEvent): Boolean;
var
  E: TWinEvent;
begin
  if FHasRelease then
  begin
    FHasRelease := False;
    Event := FRelease;
    Exit(True);
  end;
  while ReadEvent(E, False) do
    if Translate(E, Event) then
      Exit(True);
  Result := False;
end;

{ The character comes in UTF-8. What has none is known by its number, which is that of USB. }
procedure TGiocondaWindow.TakeKey(const E: TWinEvent; var Event: TWindowEvent);
type
  TNamed = record
    Code: LongInt;
    Name: string[10];
  end;
const
  kNamed: array[0..16] of TNamed = ((Code: 40; Name: 'Enter'), (Code: 41; Name: 'Escape'),
    (Code: 42; Name: 'Backspace'), (Code: 43; Name: 'Tab'), (Code: 73; Name: 'Insert'), (Code: 74; Name: 'Home'),
    (Code: 75; Name: 'PageUp'), (Code: 76; Name: 'Delete'), (Code: 77; Name: 'End'), (Code: 78; Name: 'PageDown'),
    (Code: 79; Name: 'ArrowRight'), (Code: 80; Name: 'ArrowLeft'), (Code: 81; Name: 'ArrowDown'),
    (Code: 82; Name: 'ArrowUp'), (Code: 88; Name: 'Enter'), (Code: 70; Name: 'PrintScreen'), (Code: 72; Name: 'Pause'));
  kF1 = 58;
  { Milliseconds: a key that is held comes again after 400, and then every 50. Nobody presses one again within 70. }
  kFirstRepeatFrom = 380;
  kFirstRepeatTo = 450;
  kNextRepeat = 70;
var
  Now, Since: Int64;
  I: LongInt;
  Text: RawByteString;
begin
  Event.Kind := kKeyDown;
  Event.Code := CodeFromUsb(E.code);
  for I := 0 to High(kNamed) do
    if kNamed[I].Code = E.code then
      Event.Key := UnicodeString(kNamed[I].Name);
  if (E.code >= kF1) and (E.code < kF1 + 12) then
  begin
    Str(E.code - kF1 + 1, Text);
    Event.Key := 'F' + UnicodeString(Text);
  end;
  if Event.Key = '' then
  begin
    Text := PAnsiChar(@E.text);
    { with Control the key gives a control character; the letter is what counts here }
    if (Length(Text) = 1) and (Text[1] < ' ') then
      Text := AnsiChar(Ord(Text[1]) + 96);
    Event.Key := UTF8Decode(Text);
    { and without any character at least the letter that is printed on it, as far as one can know }
    if (Event.Key = '') and (Length(Event.Code) = 4) and (Copy(Event.Code, 1, 3) = 'Key') then
      Event.Key := WideChar(Ord(Event.Code[4]) + 32);
    if Event.Key = '' then
      Event.Key := 'Unidentified';
  end;
  { The desktop does not say that a key is only held, so that is told by the time that has gone by. Somebody who presses
    a key a second time at just that moment loses one press of a shortcut, which does less harm than a second tab that
    closes by itself. }
  Now := PlatformMicros;
  Since := (Now - FKeyAt) div 1000;
  Event.IsRepeat := (Event.Code = FRelease.Code) and (Event.Key = FRelease.Key) and
    (Event.Modifiers = FRelease.Modifiers) and
    ((Since <= kNextRepeat) or (Since >= kFirstRepeatFrom) and (Since <= kFirstRepeatTo) and not FWasHeld);
  FKeyAt := Now;
  FWasHeld := Event.IsRepeat;
  FRelease := Event;
  FRelease.Kind := kKeyUp;
  FHasRelease := True;
end;

function TGiocondaWindow.Translate(const E: TWinEvent; out Event: TWindowEvent): Boolean;
begin
  Event := Default(TWindowEvent);
  Result := True;
  Event.X := E.x;
  Event.Y := E.y;
  if E.mods and MOD_SHIFT <> 0 then
    Include(Event.Modifiers, kWithShift);
  if E.mods and MOD_CTRL <> 0 then
    Include(Event.Modifiers, kWithControl);
  if E.mods and MOD_OPTION <> 0 then
    Include(Event.Modifiers, kWithAlt);
  if E.mods and MOD_APPLE <> 0 then
    Include(Event.Modifiers, kWithMeta);
  case E.kind of
    WE_SIZE:
      begin
        FWidth := E.x;
        FHeight := E.y;
        Event.Kind := kWindowSize;
      end;
    WE_DOWN: Event.Kind := kMouseDown;
    WE_UP: Event.Kind := kMouseUp;
    WE_MOVE: Event.Kind := kMouseMove;
    WE_LEAVE: Event.Kind := kMouseLeave;
    WE_WHEEL:
      begin
        Event.Kind := kMouseWheel;
        { away from oneself is more than 0 there }
        Event.DeltaY := -E.a * kWheelStep;
      end;
    WE_KEY: TakeKey(E, Event);
    WE_CLOSE: Event.Kind := kWindowClose;
    WE_FRONT:
      if E.a <> 0 then
        Event.Kind := kWindowFocus
      else
        Event.Kind := kWindowBlur;
  else
    Result := False;
  end;
end;

function TGiocondaWindow.Socket: TPlatformSocket;
begin
  Result := FHandle;
end;

{ The kernel wants the corner of the whole picture, and counts its rows in pixels. }
procedure TGiocondaWindow.Show(Pixels: Pointer; Stride: LongInt; const Area: TRect);
var
  S: TWinShow;
begin
  S.bits := PtrUInt(Pixels);
  S.stride := Stride div 4;
  S.x0 := Area.X;
  S.y0 := Area.Y;
  S.x1 := Area.Right;
  S.y1 := Area.Bottom;
  ioctl(FHandle, WIO_SHOW, @S);
end;

procedure TGiocondaWindow.SetTitle(const Title: UnicodeString);
begin
  Ask(WR_TITLE, 0, 0, 0, 0, UTF8Encode(Title));
end;

procedure TGiocondaWindow.SetCursor(Cursor: TWindowCursor);
var
  Shape: LongInt;
begin
  if Cursor = FCursor then
    Exit;
  FCursor := Cursor;
  { there are only five }
  case Cursor of
    kCursorHand: Shape := WP_HAND;
    kCursorText, kCursorVerticalText: Shape := WP_TEXT;
    kCursorCross: Shape := WP_CROSS;
    kCursorWait: Shape := WP_BUSY;
  else
    Shape := WP_ARROW;
  end;
  Ask(WR_POINTER, Shape, 0, 0, 0, '');
end;

function TGiocondaWindow.ClipboardText: UnicodeString;
var
  Text: RawByteString;
begin
  if PlatformFile('/dev/clipboard', kLargestCopy, Text) then
    Result := UTF8Decode(Text)
  else
    Result := '';
end;

procedure TGiocondaWindow.SetClipboardText(const Text: UnicodeString);
var
  Handle, Count: LongInt;
  Bytes: RawByteString;
begin
  Handle := fdopen('/dev/clipboard', O_WRONLY);
  if Handle < 0 then
    Exit;
  Bytes := UTF8Encode(Text);
  Count := Length(Bytes);
  if Count > kLargestCopy then
    Count := kLargestCopy;
  if Count > 0 then
    fdwrite(Handle, Bytes[1], Count);
  fdclose(Handle);
end;

end.
