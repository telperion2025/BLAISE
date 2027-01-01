{ blink.web_frame_widget - a page in a window: it takes what somebody does with the mouse and the keys, and draws what
  there is to be seen. In place of Chromium 150's third_party/blink/renderer/core/frame/web_frame_widget_impl.* and
  core/input/cursor handling in event_handler.cc. Copyright (C) 2011 Google Inc. All rights reserved. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: there is no other process that draws, so nothing is sent anywhere. The program with the window
  gives its events to Handle, asks NeedsPaint now and then, and has the page drawn into its own pixels with Paint. }
unit blink.web_frame_widget;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, skia.pixmap, ui.platform_window, blink.heap, blink.dom, blink.layer_drawing, blink.local_frame,
  blink.scrollbar;

type
  TWebFrameWidget = class(TGarbageCollected)
  private
    FFrame: TFrame;
    { which buttons of the mouse are down, as MouseEvent.buttons has it }
    FButtons: LongInt;
    { the same for FHolder }
    FHeldButtons: LongInt;
    { where the mouse is, if it is over the page }
    FMouseX, FMouseY: LongInt;
    FHasMouse: Boolean;
    { the scroll bar that is being pulled at, and where the mouse was when it moved last }
    FBar: TScrollbarHit;
    FBarX, FBarY: LongInt;
    { what there was to be seen when it was drawn last }
    FPaintedWindow: TDOMWindow;
    FPaintedVersion: QWord;
    FPaintedSheets: Int64;
    FPaintedMoves: Int64;
    FPaintedSize: TSize;
    { how much room there is, and how much larger than usual the page is shown in it }
    FRoom: TSize;
    FScreenScale, FZoom: Double;
    FTiles: TTileCache;
    FHoles: TPictureHoles;
    { the frame of another process that the mouse is over, and the one that its button went down in. That one has the
      mouse until all buttons are up }
    FForwarded, FOver, FHolder: TFrame;
    procedure SetScreenScale(Value: Double);
    procedure SetZoom(Value: Double);
    procedure Fit;
    function HandleScrollbars(const Event: TWindowEvent): Boolean;
    procedure HandleMouse(const Event: TWindowEvent; X, Y: LongInt);
    function Forwards(const Event: TWindowEvent): Boolean;
    procedure HandleKey(const Event: TWindowEvent);
  public
    constructor Create(AFrame: TFrame);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    { How much room the page has. This and all places in the window are in the pixels of a style sheet, of which each
      has ScreenScale pixels of the screen. The page itself gets less room than that if it is shown larger. }
    procedure Resize(Width, Height: LongInt);
    { something that somebody did. X and Y are where the corner of the page is in the window }
    procedure Handle(const Event: TWindowEvent; X, Y: LongInt);
    { something has changed since it was drawn }
    function NeedsPaint: Boolean;
    { Draws all of it. Target has the size of Resize times ScreenScale. Or it is only a part of that, whose corner is at
      X and Y, in pixels of the screen. A page within one of another process leaves those pixels transparent where it
      has no background }
    procedure Paint(const Target: TSkPixmap; X: LongInt = 0; Y: LongInt = 0);
    { After Paint: the places in the picture that belong to other processes }
    property Holes: TPictureHoles read FHoles;
    { In which frame something happened that Handle was told last, if another process shows that frame. Then this page
      has not done anything about it. nil: it was for this page }
    property Forwarded: TFrame read FForwarded;
    { the next Paint is needed whatever happens }
    procedure Invalidate;
    { nobody sees it now, and memory is short: what was drawn goes. False if there was nothing }
    function ForgetPictures: Boolean;
    { what the mouse looks like where it is now }
    function Cursor: TWindowCursor;
    { the element that the mouse is over, or nil }
    function ElementUnderMouse: TElement;
    { the button that went down is up again, whatever the window says }
    procedure ReleaseMouse;
    property Frame: TFrame read FFrame;
    property ScreenScale: Double read FScreenScale write SetScreenScale;
    { 1 is the usual size }
    property Zoom: Double read FZoom write SetZoom;
  end;

implementation

uses
  blink.computed_style, blink.css_style_sheet, blink.css_value, blink.css_value_keywords, blink.event_handler,
  blink.form_state,
  blink.fragment_painter,
  blink.keyboard_event_manager, blink.layout_object, blink.layout_style, blink.page_layout,
  Math, SysUtils, blaise.platform, blink.event_loop, blink.image, blink.paint_artifact, blink.style_engine;

type
  Kw = TCSSValueID;

const
  { from the number of a button to its bit in "buttons" }
  kBits: array[0..4] of LongInt = (1, 4, 2, 8, 16);

constructor TWebFrameWidget.Create(AFrame: TFrame);
begin
  FFrame := AFrame;
  FScreenScale := 1;
  FZoom := 1;
  FRoom := TSize.Create(AFrame.Width, AFrame.Height);
  FTiles := TTileCache.Create;
end;

destructor TWebFrameWidget.Destroy;
begin
  FTiles.Free;
  inherited;
end;

procedure TWebFrameWidget.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FFrame);
  Visitor.Trace(FPaintedWindow);
  Visitor.Trace(FBar.Node);
  Visitor.Trace(FForwarded);
  Visitor.Trace(FOver);
  Visitor.Trace(FHolder);
end;

function TWebFrameWidget.ForgetPictures: Boolean;
begin
  Result := FTiles.Count > 0;
  if not Result then Exit;
  FTiles.Free;
  FTiles := TTileCache.Create;
  Invalidate;
end;

procedure TWebFrameWidget.Resize(Width, Height: LongInt);
begin
  FRoom := TSize.Create(Width, Height);
  Fit;
end;

{ Tells the page how large it is, in its own pixels, and how many pixels of the screen each of those has. }
procedure TWebFrameWidget.Fit;
begin
  { a page without any room cannot be laid out }
  FFrame.Width := Max(1, Ceil(FRoom.Width / FZoom));
  FFrame.Height := Max(1, Ceil(FRoom.Height / FZoom));
  FFrame.PixelRatio := FScreenScale * FZoom;
end;

procedure TWebFrameWidget.SetScreenScale(Value: Double);
begin
  if Value = FScreenScale then Exit;
  FScreenScale := Value;
  Fit;
  Invalidate;
end;

procedure TWebFrameWidget.SetZoom(Value: Double);
begin
  if Value = FZoom then Exit;
  FZoom := Value;
  Fit;
  Invalidate;
end;

function ModifiersOf(const Event: TWindowEvent): TModifiers;
begin
  Result := [];
  if kWithShift in Event.Modifiers then Include(Result, TModifier.kShift);
  if kWithControl in Event.Modifiers then Include(Result, TModifier.kControl);
  if kWithAlt in Event.Modifiers then Include(Result, TModifier.kAlt);
  if kWithMeta in Event.Modifiers then Include(Result, TModifier.kMeta);
end;

{ What the mouse does with a scroll bar the page does not hear of. }
function TWebFrameWidget.HandleScrollbars(const Event: TWindowEvent): Boolean;
var
  Hit: TScrollbarHit;
  Distance: LongInt;
begin
  Result := FBar.Node <> nil;
  if Result then
  begin
    if FBar.IsHorizontal then Distance := FMouseX - FBarX else Distance := FMouseY - FBarY;
    if Event.Kind = kMouseMove then
    begin
      ScrollByBar(FBar, Distance * FBar.Ratio);
      FBarX := FMouseX;
      FBarY := FMouseY;
    end;
    if (Event.Kind = kMouseUp) and (Event.Button = 0) then FBar := Default(TScrollbarHit);
    Exit;
  end;
  { while something is held in the page, that has the mouse }
  if (FButtons <> 0) or not (Event.Kind in [kMouseMove, kMouseDown]) then Exit;
  Hit := ScrollbarAt(FFrame, FMouseX, FMouseY);
  if (Hit.Node <> ActiveNode) or (Hit.IsHorizontal <> ActiveIsHorizontal) then
  begin
    ActiveNode := Hit.Node;
    ActiveIsHorizontal := Hit.IsHorizontal;
    Invalidate;
  end;
  if (Event.Kind <> kMouseDown) or (Hit.Node = nil) or (Event.Button <> 0) then Exit;
  Result := True;
  case Hit.Part of
    kThumb:
      begin
        FBar := Hit;
        FBarX := FMouseX;
        FBarY := FMouseY;
      end;
    kBackTrack: ScrollByBar(Hit, -Hit.PageStep);
    kForwardTrack: ScrollByBar(Hit, Hit.PageStep);
  end;
end;

{ Is the mouse in a frame that another process shows? This page hears once that it is over the element of that frame,
  and then nothing more. What is pressed down in one page belongs to that one until it is up again. }
function TWebFrameWidget.Forwards(const Event: TWindowEvent): Boolean;
var
  Inner: TFrame;
  Input: TPointerInput;
begin
  Inner := FHolder;
  if (Inner <> nil) and (Inner.IsClosed or not Inner.IsRemote) then
  begin
    { it was taken out while the button was down }
    FHolder := nil;
    FHeldButtons := 0;
    Inner := nil;
  end;
  if (Inner = nil) and (FButtons = 0) and (FBar.Node = nil) and (FFrame.Window.Document <> nil) then
    Inner := PlaceAt(FFrame, FMouseX, FMouseY).Remote;
  Result := Inner <> nil;
  if not Result then
  begin
    FOver := nil;
    Exit;
  end;
  FForwarded := Inner;
  if FOver <> Inner then
  begin
    FOver := Inner;
    Input := PointerInput(TPointerKind.kMouse, FMouseX, FMouseY);
    Input.Modifiers := ModifiersOf(Event);
    PointerMoves(FFrame, Input);
  end;
  if not (Event.Button in [0..4]) then Exit;
  if Event.Kind = kMouseDown then
  begin
    FHeldButtons := FHeldButtons or kBits[Event.Button];
    FHolder := Inner;
  end;
  if Event.Kind = kMouseUp then FHeldButtons := FHeldButtons and not kBits[Event.Button];
  if FHeldButtons = 0 then FHolder := nil;
end;

procedure TWebFrameWidget.HandleMouse(const Event: TWindowEvent; X, Y: LongInt);
var
  Input: TPointerInput;
begin
  FMouseX := Floor((Event.X - X) / FZoom);
  FMouseY := Floor((Event.Y - Y) / FZoom);
  FHasMouse := True;
  if Forwards(Event) then Exit;
  if HandleScrollbars(Event) then Exit;
  Input := PointerInput(TPointerKind.kMouse, FMouseX, FMouseY);
  Input.Modifiers := ModifiersOf(Event);
  Input.Button := -1;
  if (Event.Kind in [kMouseDown, kMouseUp]) and (Event.Button in [0..4]) then
  begin
    Input.Button := Event.Button;
    if Event.Kind = kMouseDown then FButtons := FButtons or kBits[Event.Button]
    else FButtons := FButtons and not kBits[Event.Button];
  end;
  Input.Buttons := FButtons;
  if FButtons <> 0 then Input.Pressure := 0.5;
  case Event.Kind of
    kMouseMove: PointerMoves(FFrame, Input);
    kMouseDown: PointerGoesDown(FFrame, Input);
    kMouseUp: PointerGoesUp(FFrame, Input);
    kMouseWheel: WheelTurns(FFrame, FMouseX, FMouseY, Event.DeltaX / FZoom, Event.DeltaY / FZoom,
      Input.Modifiers, Event.IsPrecise);
  end;
end;

procedure TWebFrameWidget.HandleKey(const Event: TWindowEvent);
var
  Input: TKeyInput;
begin
  Input := Default(TKeyInput);
  Input.Key := Event.Key;
  Input.Code := Event.Code;
  Input.Modifiers := ModifiersOf(Event);
  Input.IsRepeat := Event.IsRepeat;
  { the keys that are there twice }
  if Copy(Event.Code, 1, 6) = 'Numpad' then Input.Location := 3
  else if (Event.Key = 'Shift') or (Event.Key = 'Control') or (Event.Key = 'Alt') or (Event.Key = 'Meta') then
    if Copy(Event.Code, Length(Event.Code) - 4, 5) = 'Right' then Input.Location := 2 else Input.Location := 1;
  if Event.Kind = kKeyDown then KeyGoesDown(FFrame, Input) else KeyGoesUp(FFrame, Input);
end;

procedure TWebFrameWidget.Handle(const Event: TWindowEvent; X, Y: LongInt);
var
  Input: TPointerInput;
begin
  FForwarded := nil;
  case Event.Kind of
    kMouseMove, kMouseDown, kMouseUp, kMouseWheel: HandleMouse(Event, X, Y);
    kMouseLeave:
      if FHasMouse then
      begin
        ActiveNode := nil;
        { it is somewhere outside of all that there is }
        FHasMouse := False;
        FOver := nil;
        Input := PointerInput(TPointerKind.kMouse, -1, -1);
        Input.Button := -1;
        Input.Buttons := FButtons;
        PointerLeaves(FFrame, Input);
      end;
    kKeyDown, kKeyUp: HandleKey(Event);
  end;
end;

{ Of the page and of those that are in it. It only goes up. }
function VersionOfAll(Frame: TFrame): QWord;
var
  I: SizeInt;
  Inner: QWord;
begin
  Result := VersionOf(Frame.Window.Document);
  for I := 0 to High(Frame.Children) do
  begin
    Inner := VersionOfAll(Frame.Children[I]);
    if Inner > Result then Result := Inner;
  end;
end;

{ How often something was scrolled, moved or marked in all of them. Other tabs and the parts of the browser itself have
  numbers of their own, so they are not drawn again for it. }
function MovesOfAll(Frame: TFrame): Int64;
var
  I: SizeInt;
begin
  Result := Int64(Frame.Window.MoveVersion) + Frame.Window.MarkVersion;
  for I := 0 to High(Frame.Children) do Inc(Result, MovesOfAll(Frame.Children[I]));
end;

function TWebFrameWidget.NeedsPaint: Boolean;
begin
  Result := (FPaintedWindow <> FFrame.Window) or (FPaintedVersion <> VersionOfAll(FFrame)) or
    (FPaintedSheets <> StyleSheetsVersion) or (FPaintedMoves <> MovesOfAll(FFrame)) or
    (FPaintedSize <> TSize.Create(FFrame.Width, FFrame.Height));
end;

procedure TWebFrameWidget.Invalidate;
begin
  FPaintedWindow := nil;
end;

{ One of the pictures that were painted looks different by now. }
procedure MovePictures(Window: TDOMWindow);
begin
  Window.PictureDue := 0;
  Inc(Window.MarkVersion);
end;

procedure TWebFrameWidget.Paint(const Target: TSkPixmap; X, Y: LongInt);
var
  Wait: Double;
  Layout: TPageLayout;
  Artifact: TPaintArtifact;
  T0, T1, T2, T3, T4: Int64;
  I: LongInt;
begin
  T0 := PlatformMicros;
  Styled(FFrame.Window.Document);
  T1 := PlatformMicros;
  Layout := LaidOut(FFrame.Window.Document);
  T2 := PlatformMicros;
  FHoles := nil;
  if FFrame.Parent <> nil then
  begin
    for I := 0 to Target.Height - 1 do FillDWord(Target.Addr32(0, I)^, Target.Width, 0);
    if Layout <> nil then Layout.View.IsTransparent := True;
  end;
  if Layout <> nil then
  begin
    PictureTime := LoopTime / 1000000;
    PictureWait := Infinity;
    Artifact := TPaintArtifact.Create;
    try
      PaintPage(Layout.View, Layout.Result_.Box, Layout.Engine.Images, Artifact, True);
      T3 := PlatformMicros;
      DrawArtifact(Artifact, Target, FTiles, FFrame.PixelRatio, @FHoles, X, Y);
      T4 := PlatformMicros;
      Inc(WorkMicros, T4 - T2);
      if GetEnvironmentVariable('BLAISE_TIMES') = '1' then
        WriteLn(ErrOutput, 'style ', T1 - T0, ' layout ', T2 - T1, ' paint ', T3 - T2, ' draw ', T4 - T3, ' tiles ',
          FTiles.Drawn, ' + ', FTiles.Found);
    finally
      Artifact.Free;
    end;
  end;
  { What has changed by being drawn, such as a picture that was read only now, is on it already. }
  FPaintedWindow := FFrame.Window;
  FPaintedVersion := VersionOfAll(FFrame);
  FPaintedSheets := StyleSheetsVersion;
  FPaintedMoves := MovesOfAll(FFrame);
  FPaintedSize := TSize.Create(FFrame.Width, FFrame.Height);
  if IsInfinite(PictureWait) then Exit;
  { There are at most 60 pictures a second. Painting may take half of the time at most, so that something is left for
    all others. }
  Wait := Max(Max(PictureWait * 1000, 16.0), (PlatformMicros - T0) / 1000);
  if (FFrame.Window.PictureDue > 0) and (FFrame.Window.PictureDue <= FFrame.Window.Now + Wait) then Exit;
  FFrame.Window.PictureDue := FFrame.Window.Now + Wait;
  FFrame.Window.Post(MovePictures, Wait);
end;

function TWebFrameWidget.ElementUnderMouse: TElement;
begin
  if not FHasMouse or (FFrame.Window.Document = nil) then Exit(nil);
  Result := PlaceAt(FFrame, FMouseX, FMouseY).Target;
end;

procedure TWebFrameWidget.ReleaseMouse;
var
  Input: TPointerInput;
begin
  FBar := Default(TScrollbarHit);
  FHolder := nil;
  FHeldButtons := 0;
  if FButtons = 0 then Exit;
  FButtons := 0;
  { outside, so that nothing is clicked by it }
  Input := PointerInput(TPointerKind.kMouse, -1, -1);
  Input.Button := 0;
  PointerGoesUp(FFrame, Input);
end;

{ The last word of the property "cursor". What stands before it are pictures, which are not used here. }
function CursorWord(Value: TCSSValue): TCSSValueID;
begin
  Result := Kw.kAuto;
  if (Value is TCSSValueList) and (TCSSValueList(Value).Count > 0) then
    Value := TCSSValueList(Value)[TCSSValueList(Value).Count - 1];
  if Value is TCSSIdentifierValue then Result := TCSSIdentifierValue(Value).ValueID;
end;

function TWebFrameWidget.Cursor: TWindowCursor;
var
  Place: TPlace;
  Target: TElement;
  Layout: TPageLayout;
  Pieces: TArray<LongInt>;
begin
  Result := kCursorArrow;
  if not FHasMouse or (FFrame.Window.Document = nil) then Exit;
  if (FBar.Node <> nil) or (ScrollbarAt(FFrame, FMouseX, FMouseY).Node <> nil) then Exit;
  Place := PlaceAt(FFrame, FMouseX, FMouseY);
  Target := Place.Target;
  if (Target = nil) or (Target.Style = nil) then Exit;
  case CursorWord(TComputedStyle(Target.Style).Cursor) of
    Kw.kAuto:
      begin
        { a text can be marked, and so the mouse shows it }
        Layout := LaidOut(Target);
        if Layout = nil then Exit;
        Pieces := Layout.PiecesAt(TPointF.Create(Place.X, Place.Y));
        if (Pieces <> nil) and Layout.Piece(Pieces[0]).LayoutObject.IsText and
          (TComputedStyle(Target.Style).UserSelect <> Kw.kNone) then Result := kCursorText;
      end;
    Kw.kPointer: Result := kCursorHand;
    Kw.kText: Result := kCursorText;
    Kw.kVerticalText: Result := kCursorVerticalText;
    Kw.kCrosshair, Kw.kCell: Result := kCursorCross;
    Kw.kWait: Result := kCursorWait;
    Kw.kProgress: Result := kCursorProgress;
    Kw.kHelp: Result := kCursorHelp;
    Kw.kMove, Kw.kAllScroll, Kw.kGrab, Kw.kGrabbing, Kw.kWebkitGrab, Kw.kWebkitGrabbing: Result := kCursorMove;
    Kw.kNotAllowed, Kw.kNoDrop: Result := kCursorNotAllowed;
    Kw.kColResize: Result := kCursorColumnResize;
    Kw.kRowResize: Result := kCursorRowResize;
    Kw.kEResize, Kw.kWResize, Kw.kEwResize: Result := kCursorEastWest;
    Kw.kNResize, Kw.kSResize, Kw.kNsResize: Result := kCursorNorthSouth;
    Kw.kNeResize, Kw.kSwResize, Kw.kNeswResize: Result := kCursorNorthEast;
    Kw.kNwResize, Kw.kSeResize, Kw.kNwseResize: Result := kCursorNorthWest;
    Kw.kNone: Result := kCursorNone;
  end;
end;

end.
