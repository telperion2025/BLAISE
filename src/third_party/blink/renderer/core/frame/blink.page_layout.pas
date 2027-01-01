{ blink.page_layout - the page of a window as scripts see it: styled and laid out again once somebody asks after a
  change, and where everything is. After Chromium 150's third_party/blink/renderer/core/: dom/document.cc
  (UpdateStyleAndLayout), layout/layout_object.cc (quads), paint/paint_layer.cc (hit tests) and
  scroll/scrollable_area.cc. Copyright 1998-2013 Lars Knoll, Dirk Mueller, David Hyatt, Apple Inc., Google Inc. and
  others; The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see
  licences/lgpl-2.txt. What is different here:
  - After a change the styles are worked out again that it can have reached, and all blocks are laid out again that
    something has changed in. The others keep their boxes and their layout: see blink.layout_tree_builder.
  - Where the boxes are is found out once for all of them, not for each that is asked for. }
unit blink.page_layout;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  SysUtils, gfx.geometry, gfx.transform, url.gurl, blink.heap, blink.script_wrappable, blink.hash_map, blink.dom,
  blink.event_loop, blink.fetcher, blink.local_frame, blink.layout_geometry, blink.layout_object, blink.layout_result,
  blink.style_engine, blink.style_check;

type
  { One entry of the big list of all that there is to be seen. Scripts ask where an element is; here is the answer for
    all of them, found in one walk over the fragments. A piece is a box, a part of an inline or some letters. }
  TShownPiece = record
    LayoutObject: TLayoutObject;
    { nil for letters and pieces of inlines without one }
    Fragment: TPhysicalBoxFragment;
    { from the corner of the window }
    Quad: TQuadF;
    { more than a line or a point }
    HasArea: Boolean;
    { it does not count for the box itself: it is something in an inline that is not drawn }
    IsOfContent: Boolean;
    { which of the clips there are around it, or -1 }
    Clip: LongInt;
    { of the same LayoutObject, or -1 }
    Next: LongInt;
    { without transforms and scrolling, from the corner of the page }
    Offset: TPhysicalOffset;
    Size: TPhysicalSize;
    { of what stands in lines: its item. nil for others }
    Items: TFragmentItems;
    ItemIndex: LongInt;
  end;

  { A box that hides what is beyond its edges. Outer is the clip around that, or -1. }
  TClip = record
    Quad: TQuadF;
    Outer: LongInt;
  end;

  { of a box that scrolls, or of the document. It stays when all is laid out again }
  TScrollPosition = class(TScriptWrappable)
  public
    { from where it starts, so less than 0 if it starts at the other end }
    X, Y: Double;
    { The rest is for blink.scroll_anchor: what must not move in the window when something above it grows, an element or
      a text. nil if none has been looked for, or none was found }
    Anchor: TNode;
    { where its corner was, from the inside of what scrolls, in the direction in which blocks follow one another }
    AnchorPlace: Double;
    { the element that had the focus when Anchor was chosen }
    AnchorFocus: TElement;
    { IsWaiting: there has been a layout since, and nobody has looked yet if Anchor has moved. IsOff: a style has
      changed that says that the page moves it on purpose. IsListed: it is in the list Scrolled of its page }
    IsWaiting, IsOff, IsListed: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    { another one will be looked for }
    procedure ForgetAnchor;
  end;

  TPageLayout = class(TScriptWrappable)
  private
    { What it is the layout of, and the result: the styles, the tree of boxes and the fragments. }
    FWindow: TDOMWindow;
    FDocument: TDocument;
    FEngine: TStyleEngine;
    FView: TLayoutView;
    { of FView, which asks it for elements of other files, also while it is painted }
    FBuilder: TObject;
    FResult: TLayoutResult;
    FSize: TSize;
    { pixels of the screen for one of a style sheet, when the engine was made }
    FPixelRatio: Double;
    { What DOMVersion was when the styles and the boxes were made. If it is another one by now, they are out of date.
      The same goes for the style sheets, the scrolling and the pieces. }
    FStyleVersion, FLayoutVersion: QWord;
    { since the boxes were made it is known of each element whether something has changed in it }
    FMayKeepBoxes: Boolean;
    { from KeepVersions to RestoreVersions }
    FKeptVersion, FKeptShared, FKeptOfDocument, FKeptWide: QWord;
    FSheetsVersion: Int64;
    FPiecesVersion: LongInt;
    { Styles and layout ask for things that would lead back here. }
    FIsUpdating: Boolean;
    FPieces: array of TShownPiece;
    FPieceCount: LongInt;
    FClips: array of TClip;
    { first and last piece }
    FFirst: THashMap<TLayoutObject, LongInt>;
    FLast: THashMap<TLayoutObject, LongInt>;
    { in which order the layers are drawn }
    FOrder: THashMap<TLayoutObject, LongInt>;
    { What the style engine asks for when it needs a file. The page is that of FWindow, so the requests are made in its
      name. }
    function LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
    function LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
    { Of the page itself, for what a style names. }
    function RequestOfStyle(const Url: TGURL; const Destination: RawByteString): TFetchRequest;
    { With a real network the page does not wait for these, but is laid out again when they come. }
    function ComesLater(const Url: TGURL; IsFont: Boolean): Boolean;
    function FontComesLater(const Url: TGURL): Boolean;
    function ImageComesLater(const Url: TGURL): Boolean;
    function LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
    { Makes a new engine if the document, its address or the size of the window is another one. }
    procedure EnsureEngine;
    function GetEngine: TStyleEngine;
    { Fills the list of pieces after a layout or after something was scrolled. }
    procedure FindPieces;
    { the same, but only if the list is out of date }
    procedure EnsurePieces; inline;
    function GetPieceCount: LongInt;
    function PlainPiece(Box: TLayoutObject; out P: TShownPiece): Boolean;
    procedure ClampScrolling;
    { what changes between the two does not count as a change }
    procedure KeepVersions;
    procedure RestoreVersions;
    procedure DropBoxes;
    { one line for each piece, for tests }
    function TextOfPieces: TPieceTexts;
  public
    { pictures and fonts of styles that are on their way: tasks }
    Coming: array of TTask;
    { the element that a picture is loaded for now, or nil }
    ImageAsker: TElement;
    { elements that are scrolled, and the document if it is }
    Scrolled: array of TNode;
    { One that was scrolled has left the page, and with it the list. It may come back, and is scrolled then. }
    HasLostScrolled: Boolean;
    constructor Create(AWindow: TDOMWindow);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    { each element has the style that it should have }
    procedure UpdateStyle;
    { and its place }
    procedure UpdateLayout;
    { Throws both away until somebody asks again. False if there was nothing }
    function Forget: Boolean;
    { the index of its first piece, or -1 }
    function FirstPiece(Box: TLayoutObject): LongInt;
    function Piece(Index: LongInt): TShownPiece;
    property PieceCount: LongInt read GetPieceCount;
    { The first piece of Box, without looking for those of all others if that is possible. False if there is none. Clip
      and Next of it say nothing }
    function OnePiece(Box: TLayoutObject; out P: TShownPiece): Boolean;
    { those of the box itself }
    function QuadsOf(Box: TLayoutObject): TArray<TQuadF>;
    function BoundsOf(Box: TLayoutObject): TRectF;
    { as it is in the page, without transforms and scrolling. False if it has no place }
    function PlaceOf(Box: TLayoutObject; out Place: TPhysicalRect): Boolean;
    { all pieces at that point of the window, the uppermost first }
    function PiecesAt(const Point: TPointF): TArray<LongInt>;
    { of the window, without the page that is in it }
    property Size: TSize read FSize;
    { without the styles, if nobody has asked for them }
    property Engine: TStyleEngine read GetEngine;
    property View: TLayoutView read FView;
    property Result_: TLayoutResult read FResult;
    property Document: TDocument read FDocument;
  end;

var
  { before the first page is laid out: finds the fonts }
  PrepareFontManager: procedure;
  { the elements have new styles, and the boxes are still those of before }
  StylesAreNew: procedure(Page: TPageLayout);
  { the page is laid out anew, and all pieces are found }
  LayoutIsNew: procedure(Page: TPageLayout);
  { how long finding styles, laying out and painting have taken all together, until somebody sets it back to 0 }
  WorkMicros: Int64;

{ never nil }
function LayoutOfWindow(Window: TDOMWindow): TPageLayout;
{ up to date. nil if no window shows the document }
function LaidOut(Node: TNode): TPageLayout;
function Styled(Node: TNode): TPageLayout;
{ how large the window of a frame is }
function SizeOfWindow(Window: TDOMWindow): TSize;

{ --- scrolling --- }

{ the box that scrolls when the element does. nil if none does }
function ScrollBoxOf(Element: TElement): TLayoutBox;
{ of Node, an element or a document }
function ScrollPositionOf(Node: TNode): TPointF;
{ how far it can be scrolled. What is within its borders, and all that is in it }
procedure GetScrollRange(Fragment: TPhysicalBoxFragment; out Least, Most: TPointF);
{ brings X and Y to where Node can be scrolled to. False if it has no box }
function LimitScroll(Node: TNode; var X, Y: Double): Boolean;
{ Node must be laid out. False if it was there already. KeepsAnchors: it is not to show something else, but to go on
  showing the same }
function ScrollNodeTo(Node: TNode; X, Y: Double; KeepsAnchors: Boolean = False): Boolean;

implementation

uses
blink.text_painter, blink.style_resolver, blink.style_resolver_state, blink.computed_style_constants,
  blaise.platform, v8.heap, Math, base.containers.span, base.strings.string_view,
    blink.atomic_string,
  blink.block_node, blink.css_style_sheet,
  blink.css_value_keywords, blink.dom_window, blink.layout_style, blink.layout_tree_builder,
  blink.layout_unit, blink.media_controls, blink.media_values, blink.paint_layer, blink.paint_property_builder,
  blink.paint_property_nodes, blink.qualified_name, blink.scrollable_overflow, blink.sticky_position,
  blink.reflection, blink.svg_layout_data, blink.table_types, blink.text_resource_decoder, blink.writing_mode,
    blink.computed_style;

var
  { how many pages are just being laid out. One may be within another }
  UpdatesRunning: LongInt;
  { for tests: are all styles compared after each change? }
  IsChecking: Boolean;
  { a layout that has kept boxes is compared with one that has not: each so many times, 0 never }
  CheckLayoutEach, PartialLayouts: LongInt;

type
  Kw = TCSSValueID;

  { Goes through all that was laid out, from the page inwards, and carries along where it is. }
  TPieceFinder = class
  public
    Page: TPageLayout;
    { of the box that is being gone through: from it to the window, with all transforms }
    Matrix: TTransform;
    { of its corner, as it is counted in the page and without transforms and scrolling }
    Offset, Plain: TPhysicalOffset;
    Clip: LongInt;
    { that of the lines which is being added, or nil }
    Items: TFragmentItems;
    ItemIndex: LongInt;
    procedure Add(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect;
      IsOfContent: Boolean = False);
    procedure AddQuad(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Quad: TQuadF; HasArea, IsOfContent:
      Boolean; const Place: TPhysicalRect);
    function Shown(const Rect: TPhysicalRect): TQuadF;
    procedure GoThrough(Fragment: TPhysicalBoxFragment; const Corner: TPhysicalOffset);
    procedure GoThroughItems(List: TFragmentItems);
    procedure GoThroughColumns(Table: TPhysicalBoxFragment);
    procedure GoThroughSVG(Parent: TLayoutObject; const ToWindow: TTransform);
    procedure AddClip(Fragment: TPhysicalBoxFragment);
  end;

var
  AreFontsReady: Boolean;

{ --- windows --- }

{ Kept with the window under the name layout, so that it lives as long as that does. }
function LayoutOfWindow(Window: TDOMWindow): TPageLayout;
begin
  Result := TPageLayout(Window.Parts['layout']);
  if Result <> nil then Exit;
  Result := TPageLayout.Create(Window);
  Window.Parts['layout'] := Result;
end;

{ The window that has the document of Node on show. One that has another document by now does not count, and neither
  does one that has been closed. }
function WindowShowing(Node: TNode): TDOMWindow;
begin
  Result := WindowOf(Node);
  if (Result <> nil) and (not Result.IsShown and (Result.Frame = nil) or (Result.Document <> Node.GetDocument)) then
    Result := nil;
end;

{ What most of the functions for scripts begin with: brings all up to date and gives back where to look. }
function LaidOut(Node: TNode): TPageLayout;
var
  Window: TDOMWindow;
begin
  Window := WindowShowing(Node);
  if Window = nil then Exit(nil);
  Result := LayoutOfWindow(Window);
  Result.UpdateLayout;
end;

{ The same for those that only want to know the style. That is much cheaper, as nothing is placed. }
function Styled(Node: TNode): TPageLayout;
var
  Window: TDOMWindow;
begin
  Window := WindowShowing(Node);
  if Window = nil then Exit(nil);
  Result := LayoutOfWindow(Window);
  Result.UpdateStyle;
end;

{ Of a pop-up window it is what the script asked for, of a page the size of the browser, and of a frame that of the
  element around it. If that element is in another process, the browser has told the size. }
function SizeOfWindow(Window: TDOMWindow): TSize;
var
  Box: TLayoutObject;
  Size: TPhysicalSize;
begin
  if (Window.Frame <> nil) and (Window.Frame.Root = Window.Frame) and (Window.Frame.Width > 0) then
    Exit(TSize.Create(Window.Frame.Width, Window.Frame.Height));
  if (Window.Frame = nil) or (Window.Frame.Owner = nil) then Exit(TSize.Create(WindowWidth, WindowHeight));
  { So the page around it has to be laid out first. }
  if LaidOut(Window.Frame.Owner) = nil then Exit(TSize.Create(0, 0));
  Box := LayoutObjectOf(Window.Frame.Owner);
  if not (Box is TLayoutBox) then Exit(TSize.Create(0, 0));
  Size := LaidOutContentSizeOf(TLayoutBox(Box));
  Result := TSize.Create(Size.Width.Round, Size.Height.Round);
end;

{ The same for a page and all the frames in it. }
function PixelRatioOf(Window: TDOMWindow): Double;
begin
  if Window.Frame = nil then Result := 1 else Result := Window.Frame.Root.PixelRatio;
end;

{ --- TPageLayout --- }

constructor TPageLayout.Create(AWindow: TDOMWindow);
begin
  inherited Create;
  FWindow := AWindow;
end;

destructor TPageLayout.Destroy;
begin
  FBuilder.Free;
  inherited;
end;

procedure TPageLayout.Trace(Visitor: TVisitor);
var
  Each: TTask;
  Node: TNode;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FWindow);
  Visitor.Trace(FDocument);
  Visitor.Trace(FEngine);
  Visitor.Trace(FView);
  Visitor.Trace(FResult);
  for Each in Coming do Visitor.Trace(Each);
  for Node in Scrolled do Visitor.Trace(Node);
end;

procedure TScrollPosition.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Anchor);
  Visitor.Trace(AnchorFocus);
end;

procedure TScrollPosition.ForgetAnchor;
begin
  Anchor := nil;
end;

type
  { a picture or font that a style names has come }
  TArrivalTask = class(TTask)
  public
    Layout: TPageLayout;
    Window: TDOMWindow;
    Engine: TStyleEngine;
    Url: TGURL;
    IsFont, IsBlocking: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    procedure Abort; override;
  end;

procedure TArrivalTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Layout);
  Visitor.Trace(Window);
  Visitor.Trace(Engine);
end;

{ Takes it out of the list, and lets the window go on. }
procedure TArrivalTask.Abort;
var
  I: SizeInt;
begin
  Cancel;
  for I := High(Layout.Coming) downto 0 do
    if Layout.Coming[I] = Self then Delete(Layout.Coming, I, 1);
  if IsBlocking then Window.RemoveBlocker;
  IsBlocking := False;
end;

{ All is laid out again, now with it. }
procedure TArrivalTask.Run;
var
  I: SizeInt;
begin
  for I := High(Layout.Coming) downto 0 do
    if Layout.Coming[I] = Self then Delete(Layout.Coming, I, 1);
  if Window.IsShown then
  begin
    if IsFont then Engine.FontSelector.Loader.Arrived
    else Engine.Images.Load(Url);
    NoteSharedChange;
    RequestFrame(Window);
  end;
  if IsBlocking then Window.RemoveBlocker;
end;

function TPageLayout.RequestOfStyle(const Url: TGURL; const Destination: RawByteString): TFetchRequest;
begin
  Result := RequestFor(FWindow, Url, Destination);
  { Fonts of another origin have to be allowed. }
  if Destination = 'font' then
  begin
    Result.Mode := TFetchMode.kCors;
    Result.Credentials := TFetchCredentials.kSameOrigin;
  end;
end;

function TPageLayout.ComesLater(const Url: TGURL; IsFont: Boolean): Boolean;
var
  Each: TTask;
  Task: TArrivalTask;
begin
  if not Assigned(OnStartFetch) or (ImageAsker <> nil) then Exit(False);
  for Each in Coming do
    if (TArrivalTask(Each).IsFont = IsFont) and (TArrivalTask(Each).Url.Spec = Url.Spec) then Exit(True);
  Task := TArrivalTask.Create;
  Task.Layout := Self;
  Task.Window := FWindow;
  Task.Engine := FEngine;
  Task.Url := Url;
  Task.IsFont := IsFont;
  if IsFont then Result := FetchLater(RequestOfStyle(Url, 'font'), Task)
  else Result := FetchLater(RequestOfStyle(Url, 'image'), Task);
  if not Result then Exit;
  Insert(TTask(Task), Coming, Length(Coming));
  { The page is only loaded when it has all of these. }
  Task.IsBlocking := FWindow.Stage < TLoadStage.kLoaded;
  if Task.IsBlocking then FWindow.AddBlocker;
  FWindow.NoteLoad(Task);
end;

function TPageLayout.FontComesLater(const Url: TGURL): Boolean;
begin
  Result := ComesLater(Url, True);
end;

function TPageLayout.ImageComesLater(const Url: TGURL): Boolean;
begin
  Result := ComesLater(Url, False);
end;

{ The bytes of an answer. }
function FetchBytes(const Request: TFetchRequest; out Data: TBytes): Boolean;
var
  Answer: TFetched;
begin
  Data := nil;
  Result := Fetch(Request, Answer) and Answer.IsOk;
  if not Result then Exit;
  SetLength(Data, Length(Answer.Body));
  if Answer.Body <> '' then Move(Answer.Body[1], Data[0], Length(Answer.Body));
end;

function TPageLayout.LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
begin
  Result := FetchBytes(RequestOfStyle(Url, 'font'), Data);
end;

{ Waits until it is there. ImageAsker says for which element, as that may have attributes about how it is asked for. }
function TPageLayout.LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
begin
  if ImageAsker <> nil then Result := FetchBytes(RequestOf(ImageAsker, Url), Data)
  else Result := FetchBytes(RequestOfStyle(Url, 'image'), Data);
end;

{ Of a link or an import. The type tells how the text is encoded if nothing else does. }
function TPageLayout.LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
var
  Answer: TFetched;
begin
  Result := Fetch(RequestOfStyle(Url, 'style'), Answer) and Answer.IsOk;
  if Result then Text := Answer.Text(TResourceContentType.kCSS, '');
end;

{ Of all in a tree and the trees within: what was found out the last time. }
procedure ForgetStyles(Root: TNode);
var
  Node: TNode;
begin
  Node := Root;
  while Node <> nil do
  begin
    Node.LayoutObject := nil;
    if Node.IsElementNode then
    begin
      TElement(Node).Style := nil;
      if TElement(Node).ShadowRoot <> nil then ForgetStyles(TElement(Node).ShadowRoot);
    end;
    Node := NextNode(Node, Root);
  end;
end;

{ Only what the layout has left at the nodes. }
procedure ForgetBoxes(Root: TNode);
var
  Node: TNode;
begin
  Node := Root;
  while Node <> nil do
  begin
    Node.LayoutObject := nil;
    if Node.IsElementNode and (TElement(Node).ShadowRoot <> nil) then ForgetBoxes(TElement(Node).ShadowRoot);
    Node := NextNode(Node, Root);
  end;
end;

{ The engine holds what stays from one change to the next: style sheets that have been read, pictures and fonts. }
procedure TPageLayout.EnsureEngine;
var
  NewSize: TSize;
  Data: TMediaValuesData;
  Before: TStyleEngine;
  Url: TGURL;
  IsSameDocument: Boolean;
begin
  NewSize := SizeOfWindow(FWindow);
  { Only once in the program, and only if there is a page to lay out at all. }
  if not AreFontsReady then
  begin
    AreFontsReady := True;
    if Assigned(PrepareFontManager) then PrepareFontManager;
  end;
  Url := BaseUrl(FWindow.Document);
  if (FEngine = nil) or (FDocument <> FWindow.Document) or (NewSize <> FSize) or (Url <> FEngine.GivenUrl) or
    (FPixelRatio <> PixelRatioOf(FWindow)) or
    (FEngine.IsQuirky <> FWindow.Document.InQuirksMode) then
  begin
    IsSameDocument := FDocument = FWindow.Document;
    FDocument := FWindow.Document;
    FSize := NewSize;
    FPixelRatio := PixelRatioOf(FWindow);
    { What media queries ask for. }
    Data := TMediaValuesData.Create(FSize.Width, FSize.Height);
    Data.DevicePixelRatio := FPixelRatio;
    Before := FEngine;
    FEngine := TStyleEngine.Create(FDocument, Url, Data);
    { what has the attribute autofocus gets it with the events that belong to that }
    if FWindow.IsShown then
      FEngine.MayHaveFocus := False;
    if (Before <> nil) and IsSameDocument then
    begin
      { only the size is another one, or what its addresses begin with }
      FEngine.Images := Before.Images;
      FEngine.FontSelector.Loader := Before.FontSelector.Loader;
      FEngine.FontSelector.SetAdded(Before.FontSelector.Added);
    end;
    { From here on it is told how to get files. }
    FEngine.FontSelector.Loader.Owner := FWindow;
    FEngine.TakesSheetsOfNodes := True;
    FEngine.OnLoadStyleSheet := LoadStyleSheet;
    FEngine.FontSelector.Loader.OnLoadFont := LoadFont;
    FEngine.Images.OnLoadImage := LoadImage;
    FEngine.Images.PixelRatio := FPixelRatio;
    FEngine.FontSelector.Loader.OnComesLater := FontComesLater;
    FEngine.Images.OnComesLater := ImageComesLater;
    { So the style sheets are looked at in any case. }
    FSheetsVersion := -1;
  end;
end;

{ For those who need the engine but not the styles, such as a script that adds a font. }
function TPageLayout.GetEngine: TStyleEngine;
begin
  if (FEngine = nil) and (FWindow.Document <> nil) then
    EnsureEngine;
  Result := FEngine;
end;

procedure TPageLayout.KeepVersions;
begin
  FKeptVersion := DOMVersion;
  FKeptShared := SharedVersion;
  FKeptOfDocument := FDocument.Version;
  FKeptWide := FDocument.WideVersion;
end;

procedure TPageLayout.RestoreVersions;
begin
  DOMVersion := FKeptVersion;
  SharedVersion := FKeptShared;
  FDocument.Version := FKeptOfDocument;
  FDocument.WideVersion := FKeptWide;
  FDocument.StyleChangeCount := 0;
end;

{ Finds the style of each element, unless nothing has changed since the last time. }
procedure TPageLayout.UpdateStyle;
var
  Engine: TStyleEngine;
  IsSamePage: Boolean;
  Partial: TStyledElements;
  Changes: UnicodeString;
  NewSize: TSize;
  Began: Int64;
begin
  if FIsUpdating or (FWindow.Document = nil) then Exit;
  NoteAdoptedSheets(FWindow.Document);
  NewSize := SizeOfWindow(FWindow);
  { This is the usual case: a script asks for many things one after the other and changes nothing in between. }
  if (FEngine <> nil) and (FDocument = FWindow.Document) and (FStyleVersion = VersionOf(FDocument)) and
    (FSheetsVersion = StyleSheetsVersion) and (NewSize = FSize) and (FPixelRatio = PixelRatioOf(FWindow)) then
    Exit;
  { are the style sheets, the window and the document still those of the last time? }
  Engine := FEngine;
  IsSamePage := (FEngine <> nil) and (FDocument = FWindow.Document) and (FSheetsVersion = StyleSheetsVersion) and
    (NewSize = FSize) and (FPixelRatio = PixelRatioOf(FWindow));
  if UpdatesRunning = 0 then CollectLayoutIfNeeded;
  FIsUpdating := True;
  Inc(UpdatesRunning);
  Began := PlatformMicros;
  EnsureEngine;
  { the trees within controls are nothing that a script could see }
  KeepVersions;
  if IsSamePage and (FEngine = Engine) and (FStyleVersion <> High(QWord)) and (Max(FDocument.WideVersion,
    FKeptShared) <= FDocument.StyledVersion) then
  begin
    IsSamePage := FEngine.RecalcChanged;
    if IsSamePage and IsChecking then
    begin
      Changes := TextOfChanges(FDocument);
      Partial := AllStyles(FDocument);
      FEngine.KeepOldStyles;
      ForgetStyles(FDocument);
      FEngine.UpdateActiveStyle;
      FEngine.RecalcStyle(True);
      FEngine.DropOldStyles;
      CompareStyles(FDocument, Partial, Changes);
    end;
  end
  else IsSamePage := False;
  if not IsSamePage then
  begin
    FMayKeepBoxes := False;
    { of another document they would not be from here }
    if FEngine = Engine then FEngine.KeepOldStyles;
    ForgetStyles(FDocument);
    FEngine.UpdateActiveStyle;
    FEngine.RecalcStyle(True);
    FEngine.DropOldStyles;
  end;
  { Making those trees counted as changes; they are taken back, or it would never be up to date. }
  RestoreVersions;
  FSheetsVersion := StyleSheetsVersion;
  FStyleVersion := VersionOf(FDocument);
  FDocument.StyledVersion := FStyleVersion;
  { The boxes are of the old styles now. }
  FLayoutVersion := High(QWord);
  FIsUpdating := False;
  if (Scrolled <> nil) and (FView <> nil) and Assigned(StylesAreNew) then StylesAreNew(Self);
  FEngine.PlacedAnew := nil;
  Dec(UpdatesRunning);
  Inc(WorkMicros, PlatformMicros - Began);
end;

{ How much memory a layout may take, 0 if that is not known. A part of the computer is left to the system, to the
  pictures
  that are painted and to what the layout does not count. A page that is laid out while there is hardly any left still
  gets a little, so that one can see what it is. }
function RoomForLayout: Int64;
const
  kLeast = 32 * 1024 * 1024;
begin
  if MemoryOfMachine <= 0 then Exit(0);
  Result := Max(MemoryOfMachine div 10 * 7 - Int64(GetFPCHeapStatus.CurrHeapUsed) - Int64(HeapMapped), kLeast);
end;

{ Builds the tree of boxes and lays it out. This is done again if doing it has shown that something is missing: a font,
  or another row of buttons in a media element. }
procedure TPageLayout.UpdateLayout;
var
  Builder: TLayoutTreeBuilder;
  IsDone, MayDrop: Boolean;
  Began: Int64;
  IsNew, KeepsBoxes: Boolean;
  Partial: TPieceTexts;

  { with the styles that are there }
  procedure Build;
  begin
    Builder := TLayoutTreeBuilder.Create(FEngine);
    { Scripts may ask for what is not drawn, too. }
    Builder.IncludingHiddenContent := True;
    Builder.Scripting := True;
    Builder.MostBytes := RoomForLayout;
    if FMayKeepBoxes then FView := Builder.Build(FDocument, FView) else FView := Builder.Build(FDocument);
    FMayKeepBoxes := False;
    FBuilder.Free;
    FBuilder := Builder;
  end;

begin
  if FIsUpdating then Exit;
  UpdateStyle;
  if FEngine = nil then Exit;
  IsNew := FLayoutVersion <> VersionOf(FDocument);
  if IsNew then
  begin
    if UpdatesRunning = 0 then CollectLayoutIfNeeded;
    FIsUpdating := True;
    Inc(UpdatesRunning);
    Began := PlatformMicros;
    KeepVersions;
    { nobody else is laying something out }
    MayDrop := UpdatesRunning = 1;
    KeepsBoxes := FMayKeepBoxes;
    repeat
      Build;
      { The boxes of the last time are still there, and take as much as the new ones. If that is why there is no room
        for all of the page, they go first. }
      if Builder.IsCut and MayDrop then
      begin
        MayDrop := False;
        DropBoxes;
        CollectLayout;
        Build;
      end;
      FResult := LayoutPage(FView);
      IsDone := not UpdateMediaControls(FDocument);
      { which fonts it takes is known only once there are letters to be drawn }
      if FEngine.FontSelector.Loader.HasWaiting then
      begin
        FEngine.FontSelector.Loader.LoadWaiting;
        FEngine.RecalcStyle(True);
        IsDone := False;
      end;
    until IsDone;
    { For tests: what comes out if nothing is kept from before has to be the same. }
    if KeepsBoxes and (CheckLayoutEach > 0) then
    begin
      Inc(PartialLayouts);
      if PartialLayouts mod CheckLayoutEach = 0 then
      begin
        FindPieces;
        Partial := TextOfPieces;
        Build;
        FResult := LayoutPage(FView);
        FindPieces;
        ComparePieces(Partial, TextOfPieces);
      end;
    end;
    RestoreVersions;
    { if there was no room for all of it, boxes are missing }
    FMayKeepBoxes := not Builder.IsCut;
    FLayoutVersion := VersionOf(FDocument);
    FPiecesVersion := -1;
    { The page may be shorter now. }
    ClampScrolling;
    FIsUpdating := False;
    Dec(UpdatesRunning);
    Inc(WorkMicros, PlatformMicros - Began);
  end;
  { Scrolling moves the pieces, but needs no new layout. They are found only when somebody asks for them. }
  { The page may be scrolled now so that it goes on showing the same. }
  if not IsNew or (Scrolled = nil) or not Assigned(LayoutIsNew) then Exit;
  LayoutIsNew(Self);
end;

procedure TPageLayout.EnsurePieces;
begin
  if (FPiecesVersion <> FWindow.MoveVersion) and (FResult <> nil) then
    FindPieces;
end;

{ Lets go of all boxes. The styles stay. }
procedure TPageLayout.DropBoxes;
begin
  FMayKeepBoxes := False;
  ForgetBoxes(FDocument);
  FView := nil;
  FResult := nil;
  FreeAndNil(FBuilder);
  { these are no objects of the heap, so they would point to where something was }
  FPieces := nil;
  FPieceCount := 0;
  FClips := nil;
  FFirst.Clear;
  FLast.Clear;
  FOrder.Clear;
  FPiecesVersion := -1;
end;

{ Style sheets, pictures and fonts stay, as they would have to be loaded again. }
function TPageLayout.Forget: Boolean;
begin
  Result := (FView <> nil) and not FIsUpdating;
  if not Result then Exit;
  ForgetStyles(FDocument);
  DropBoxes;
  FStyleVersion := High(QWord);
  FLayoutVersion := High(QWord);
  { all styles are asked for anew, and not only what has changed since }
  FDocument.StyledVersion := 0;
end;

function ForgetLayoutOfWindow(Window: TDOMWindow): Boolean;
begin
  Result := (Window.Parts['layout'] <> nil) and TPageLayout(Window.Parts['layout']).Forget;
end;

{ Three steps: the transforms and clips as for drawing, then the order of the layers, then the walk itself. }
procedure TPageLayout.FindPieces;
var
  Trees: TPropertyTrees;
  Layers: TPaintLayerTree;
  Finder: TPieceFinder;
  Count: LongInt;

  { Numbers the layers in the order in which they are drawn: those with a negative z-index, the layer itself, those
    above. }
  procedure Number(Layer: TPaintLayer);
  var
    I, Own: LongInt;

    { Layers that have no place of their own in the order are drawn with the one that they are in. }
    procedure NumberInFlow(Inner: TPaintLayer);
    var
      J: LongInt;
    begin
      FOrder.Set_(Inner.LayoutObject, Own);
      for J := 0 to High(Inner.NormalFlow) do NumberInFlow(Inner.NormalFlow[J]);
    end;

  begin
    for I := 0 to High(Layer.Negative) do Number(Layer.Negative[I]);
    Inc(Count);
    Own := Count;
    NumberInFlow(Layer);
    for I := 0 to High(Layer.Positive) do Number(Layer.Positive[I]);
  end;

begin
  { All from the last time goes. }
  FPieces := nil;
  FPieceCount := 0;
  FClips := nil;
  FFirst.Clear;
  FLast.Clear;
  FOrder.Clear;
  Trees := TPropertyTrees.Create;
  Layers := TPaintLayerTree.Create(FView, FResult.Box);
  Finder := TPieceFinder.Create;
  try
    BuildPaintProperties(FView, FEngine.Images, Trees);
    Count := 0;
    Number(Layers.Root);
    Finder.Page := Self;
    Finder.Clip := -1;
    Finder.GoThrough(FResult.Box, Default(TPhysicalOffset));
  finally
    Finder.Free;
    Layers.Free;
    Trees.Free;
  end;
  { The list was made larger in big steps. }
  SetLength(FPieces, FPieceCount);
  FPiecesVersion := FWindow.MoveVersion;
end;

function TPageLayout.GetPieceCount: LongInt;
begin
  EnsurePieces;
  Result := FPieceCount;
end;

{ How far the inlines around Box, up to the box with its lines, have been moved because they stick to something. }
function StickyOffsetOfInlines(Box: TLayoutObject): TPhysicalOffset;
var
  Scrolled: TPointF;
begin
  Result := Default(TPhysicalOffset);
  if not Box.IsLayoutInline then Box := Box.Parent;
  while (Box <> nil) and Box.IsLayoutInline do
  begin
    if HasStickyPosition(Box.Style) then
    begin
      Scrolled := Default(TPointF);
      if (StickyScroller(Box) <> nil) and (StickyScroller(Box).Node <> nil) then
        Scrolled := ScrollPositionOf(StickyScroller(Box).Node);
      Result := Result + ComputeStickyOffset(Box, TPhysicalOffset.Create(LayoutUnit(Scrolled.X),
        LayoutUnit(Scrolled.Y)));
    end;
    Box := Box.Parent;
  end;
end;

{ Most questions are about one box, and most boxes are only moved by those that they are in: then it is enough to go up
  from the box to the page and add up the ways, where FindPieces goes through all of the page and works out how
  everything is drawn. False if the box may have more than one piece, or if anything around it is not that simple. }
function TPageLayout.PlainPiece(Box: TLayoutObject; out P: TShownPiece): Boolean;

  { Its fragment, and the way from the corner of the page: Offset without what is scrolled, Scrolled with it. }
  function Find(Box: TLayoutObject; out Fragment: TPhysicalBoxFragment; out Offset: TPhysicalOffset;
    out Scrolled: TPointF): Boolean;
  var
    Parent: TLayoutObject;
    Outer: TPhysicalBoxFragment;
    Position: TPointF;
    I: SizeInt;
  begin
    Result := False;
    Fragment := nil;
    if Box = FView then
    begin
      Fragment := FResult.Box;
      Offset := Default(TPhysicalOffset);
      Scrolled := Default(TPointF);
      Exit(not Box.Style.HasTransform);
    end;
    if not Box.IsBox or (Box.SVG <> nil) or Box.IsTableColumn or HasStickyPosition(Box.Style) or
      Box.Style.HasTransform then Exit;
    Parent := Box.ContainingBlock;
    if (Parent = nil) or not Find(Parent, Outer, Offset, Scrolled) then Exit;
    { what the box around it has been scrolled by. Only the page has boxes that stay where they are }
    if (Parent.Node <> nil) and not Parent.IsPseudoElement and
      not ((Parent = FView) and (Box.Style.Position = Kw.kFixed)) then
    begin
      Position := ScrollPositionOf(Parent.Node);
      Scrolled.X := Scrolled.X + Position.X;
      Scrolled.Y := Scrolled.Y + Position.Y;
    end;
    for I := 0 to High(Outer.Children) do
      if Outer.Children[I].Fragment.LayoutObject = Box then
      begin
        if not Outer.Children[I].Fragment.IsBox then Exit;
        Fragment := TPhysicalBoxFragment(Outer.Children[I].Fragment);
        Offset := Offset + Outer.Children[I].Offset;
        Exit(True);
      end;
    { a box that stands in a line }
    if Outer.Items = nil then Exit;
    for I := 0 to High(Outer.Items.Items) do
      if (Outer.Items.Items[I].LayoutObject = Box) and (Outer.Items.Items[I].Box <> nil) then
      begin
        Fragment := Outer.Items.Items[I].Box;
        Offset := Offset + StickyOffsetOfInlines(Box) + Outer.Items.Items[I].Rect.Offset;
        Exit(True);
      end;
  end;

var
  Matrix: TTransform;
  Fragment: TPhysicalBoxFragment;
  Offset: TPhysicalOffset;
  Scrolled: TPointF;
begin
  Result := (FResult <> nil) and Find(Box, Fragment, Offset, Scrolled);
  if not Result then Exit;
  P := Default(TShownPiece);
  P.LayoutObject := Box;
  P.Fragment := Fragment;
  P.Offset := Offset;
  P.Size := Fragment.Size;
  P.HasArea := (Fragment.Size.Width > 0) and (Fragment.Size.Height > 0);
  P.Clip := -1;
  P.Next := -1;
  { the same steps as in TPieceFinder, so that the same numbers come out }
  Matrix := TTransform.Translation(Offset.Left.ToFloat, Offset.Top.ToFloat);
  Matrix.Translate(-Scrolled.X, -Scrolled.Y);
  P.Quad := Matrix.MapQuad(QuadOf(TPhysicalRect.Create(Default(TPhysicalOffset), Fragment.Size).ToRectF));
end;

function TPageLayout.OnePiece(Box: TLayoutObject; out P: TShownPiece): Boolean;
var
  I: LongInt;
  Other: TShownPiece;
begin
  if Box = nil then Exit(False);
  if FPiecesVersion <> FWindow.MoveVersion then
  begin
    Result := PlainPiece(Box, P);
    { for tests: both ways have to lead to the same }
    if Result and (CheckLayoutEach > 0) then
    begin
      I := FirstPiece(Box);
      if I >= 0 then Other := FPieces[I];
      if (I < 0) or (Other.Next >= 0) or (Other.Fragment <> P.Fragment) or (Other.Offset <> P.Offset) or
        (Other.HasArea <> P.HasArea) or (CompareByte(Other.Quad, P.Quad, SizeOf(P.Quad)) <> 0) then
        WriteLn(ErrOutput, 'LAYOUT DIFFERS: one piece of ', Box.ClassName, ' ', I, ' ', P.Quad[0].X:0:3, ',',
          P.Quad[0].Y:0:3, ' ', Other.Quad[0].X:0:3, ',', Other.Quad[0].Y:0:3);
    end;
    if Result then Exit;
  end;
  I := FirstPiece(Box);
  Result := I >= 0;
  if Result then P := FPieces[I];
end;

function TPageLayout.TextOfPieces: TPieceTexts;
var
  I: SizeInt;
  Order: LongInt;
begin
  Result := nil;
  SetLength(Result, FPieceCount);
  for I := 0 to FPieceCount - 1 do
    with FPieces[I] do
    begin
      if LayoutObject.Node <> nil then Result[I] := string(LayoutObject.Node.NodeName) else Result[I] := 'no node';
      if (LayoutObject.Node <> nil) and LayoutObject.Node.IsElementNode then
        Result[I] := Result[I] + '.' + string(UnicodeString(TElement(LayoutObject.Node).GetAttribute(
          TQualifiedName(kClassAttr))));
      if FOrder.Contains(LayoutObject) then Order := FOrder.Find(LayoutObject).Value else Order := -1;
      Result[I] := Result[I] + Format(' pseudo %d at %g %g size %g %g corners %.3f %.3f %.3f %.3f clip %d order %d',
        [Ord(LayoutObject.PseudoId), Offset.Left.ToDouble, Offset.Top.ToDouble, Size.Width.ToDouble,
        Size.Height.ToDouble, Quad[0].X, Quad[0].Y, Quad[2].X, Quad[2].Y, Clip, Order]);
    end;
end;

{ Nothing stays scrolled farther than there is something to see. }
procedure TPageLayout.ClampScrolling;

  { For one box alone. }
  procedure ClampOne(Fragment: TPhysicalBoxFragment);
  var
    Node: TNode;
    Position: TScrollPosition;
    Least, Most: TPointF;
  begin
    Node := Fragment.LayoutObject.Node;
    if (Node <> nil) and not Fragment.LayoutObject.IsPseudoElement and (Node.Parts['scroll'] <> nil) then
    begin
      Position := TScrollPosition(Node.Parts['scroll']);
      GetScrollRange(Fragment, Least, Most);
      Position.X := Max(Least.X, Min(Most.X, Position.X));
      Position.Y := Max(Least.Y, Min(Most.Y, Position.Y));
    end;
  end;

  { For one box and all that is in it, also what is in its lines. }
  procedure Clamp(Fragment: TPhysicalBoxFragment);
  var
    I: SizeInt;
  begin
    ClampOne(Fragment);
    for I := 0 to High(Fragment.Children) do
      if Fragment.Children[I].Fragment.IsBox then Clamp(TPhysicalBoxFragment(Fragment.Children[I].Fragment));
    if Fragment.Items <> nil then
      for I := 0 to High(Fragment.Items.Items) do
        if Fragment.Items.Items[I].Box <> nil then Clamp(Fragment.Items.Items[I].Box);
  end;

var
  Node: TNode;
  IsOnlyPage: Boolean;
begin
  { This is done after each layout, and there may be thousands of boxes. Scrolled knows all that were ever scrolled: most
    pages have nothing there, or just the page itself. }
  IsOnlyPage := not HasLostScrolled;
  for Node in Scrolled do
    if not (Node is TDocument) then IsOnlyPage := False;
  if IsOnlyPage and (Scrolled = nil) then Exit;
  if IsOnlyPage then ClampOne(FResult.Box) else Clamp(FResult.Box);
end;

{ Find gives nothing for boxes that are not shown at all. }
function TPageLayout.FirstPiece(Box: TLayoutObject): LongInt;
var
  Entry: THashMap<TLayoutObject, LongInt>.PEntry;
begin
  if Box = nil then Exit(-1);
  EnsurePieces;
  Entry := FFirst.Find(Box);
  if Entry = nil then Result := -1 else Result := Entry.Value;
end;

{ A copy, as the list may move. }
function TPageLayout.Piece(Index: LongInt): TShownPiece;
begin
  Result := FPieces[Index];
end;

{ What getClientRects is made of. An inline over three lines has three of them. }
function TPageLayout.QuadsOf(Box: TLayoutObject): TArray<TQuadF>;
var
  I, Count: LongInt;
begin
  Result := nil;
  Count := 0;
  I := FirstPiece(Box);
  while I >= 0 do
  begin
    SetLength(Result, Count + 1);
    Result[Count] := FPieces[I].Quad;
    Inc(Count);
    I := FPieces[I].Next;
  end;
  if (Count > 0) or (Box = nil) or not Box.IsLayoutInline then Exit;
  { an empty one is in the corner of what it is in }
  I := FirstPiece(Box.ContainingBlock);
  if I < 0 then Exit;
  SetLength(Result, 1);
  Result[0] := QuadOf(TRectF.Create(FPieces[I].Quad[0].X, FPieces[I].Quad[0].Y, 0, 0));
end;

{ What getBoundingClientRect is made of: the smallest rectangle around all quads. }
function TPageLayout.BoundsOf(Box: TLayoutObject): TRectF;
var
  Quads: TArray<TQuadF>;
  I: SizeInt;
  P: TShownPiece;
begin
  Result := Default(TRectF);
  if OnePiece(Box, P) and (P.Next < 0) then Exit(BoundsOfQuad(P.Quad));
  Quads := QuadsOf(Box);
  if Quads = nil then Exit;
  Result := BoundsOfQuad(Quads[0]);
  for I := 1 to High(Quads) do Result.Union(BoundsOfQuad(Quads[I]));
end;

{ For offsetTop and its like, which do not count transforms. }
function TPageLayout.PlaceOf(Box: TLayoutObject; out Place: TPhysicalRect): Boolean;
var
  I: LongInt;
  P: TShownPiece;
begin
  Result := OnePiece(Box, P);
  if not Result then Exit;
  Place := TPhysicalRect.Create(P.Offset, P.Size);
  I := P.Next;
  while I >= 0 do
  begin
    Place.Unite(TPhysicalRect.Create(FPieces[I].Offset, FPieces[I].Size));
    I := FPieces[I].Next;
  end;
end;

{ Is the point in an area? The left and the upper edge of a rectangle belong to it, and the right and the lower one do
  not, so of two that stand side by side only one is hit. One that is turned has all its edges. }
function IsPointIn(const Quad: TQuadF; const Point: TPointF): Boolean;
var
  Bounds: TRectF;
begin
  Result := QuadContains(Quad, Point);
  if not Result or (Quad[0].Y <> Quad[1].Y) or (Quad[1].X <> Quad[2].X) or (Quad[2].Y <> Quad[3].Y) then Exit;
  Bounds := BoundsOfQuad(Quad);
  Result := (Point.X < Bounds.Right) and (Point.Y < Bounds.Bottom);
end;

{ The hit test: what is at a point, for elementFromPoint and for the mouse. All pieces are looked at, and not only those
  of the layers above, as there are never so many of them that it would matter. }
function TPageLayout.PiecesAt(const Point: TPointF): TArray<LongInt>;
var
  Orders: array of LongInt;
  I, J, Count, Order, Clip: LongInt;
  IsSeen: Boolean;
  Box: TLayoutObject;
  Entry: THashMap<TLayoutObject, LongInt>.PEntry;
begin
  Result := nil;
  Count := 0;
  Orders := nil;
  EnsurePieces;
  for I := 0 to FPieceCount - 1 do
  begin
    Box := FPieces[I].LayoutObject;
    { What has no area cannot be hit, and what is around it does not count here. }
    if FPieces[I].IsOfContent or not FPieces[I].HasArea or not IsPointIn(FPieces[I].Quad, Point) then Continue;
    { Nor can what is hidden or lets clicks through. }
    if (Box.Style.Visibility <> Kw.kVisible) or IsClickedThrough(Box.Style) then Continue;
    IsSeen := True;
    { The point has to be within all the clips around the piece. }
    Clip := FPieces[I].Clip;
    while IsSeen and (Clip >= 0) do
    begin
      IsSeen := IsPointIn(FClips[Clip].Quad, Point);
      Clip := FClips[Clip].Outer;
    end;
    if not IsSeen then Continue;
    { Its place in the order is that of the nearest box around it that has a layer. }
    Order := 0;
    while Box <> nil do
    begin
      Entry := FOrder.Find(Box);
      if Entry <> nil then
      begin
        Order := Entry.Value;
        Break;
      end;
      Box := Box.Parent;
    end;
    { they are few, so they are put in place one by one }
    J := Count;
    Inc(Count);
    SetLength(Result, Count);
    SetLength(Orders, Count);
    while (J > 0) and (Orders[J - 1] <= Order) do
    begin
      Orders[J] := Orders[J - 1];
      Result[J] := Result[J - 1];
      Dec(J);
    end;
    Orders[J] := Order;
    Result[J] := I;
  end;
end;

{ --- TPieceFinder --- }

{ How a box with its corner at PaintOffset is moved from Source to Destination, seen from that corner. What the
  perspective of the box around it does to it is not counted. }
function MatrixBetween(Source, Destination: TTransformNode; const PaintOffset: TPhysicalOffset): TTransform;
var
  Middle: TTransform;
begin
  Result := TTransform.Translation(0, 0);
  if (Source = Destination) or not SourceToDestinationProjection(Source, Destination, Middle) then Exit;
  Result.Translate(-PaintOffset.Left.ToFloat, -PaintOffset.Top.ToFloat);
  Result.PreConcat(Middle);
  Result.Translate(PaintOffset.Left.ToFloat, PaintOffset.Top.ToFloat);
end;

{ From a rectangle in the page to where one sees it in the window. }
function TPieceFinder.Shown(const Rect: TPhysicalRect): TQuadF;
begin
  Result := Matrix.MapQuad(QuadOf(TPhysicalRect.Create(Rect.Offset - Offset, Rect.Size).ToRectF));
end;

{ Puts a piece at the end of the list and at the end of the chain of its box. }
procedure TPieceFinder.AddQuad(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Quad: TQuadF; HasArea,
  IsOfContent: Boolean; const Place: TPhysicalRect);
var
  Index: LongInt;
  Entry: THashMap<TLayoutObject, LongInt>.PEntry;
begin
  Index := Page.FPieceCount;
  { Room for more, so that not every piece makes a new array. }
  if Index = Length(Page.FPieces) then SetLength(Page.FPieces, 32 + Index * 2);
  Inc(Page.FPieceCount);
  with Page.FPieces[Index] do
  begin
    LayoutObject := Box;
    Next := -1;
    Clip := Self.Clip;
    Offset := Place.Offset;
    Size := Place.Size;
  end;
  Page.FPieces[Index].Fragment := Fragment;
  Page.FPieces[Index].Quad := Quad;
  Page.FPieces[Index].HasArea := HasArea;
  Page.FPieces[Index].IsOfContent := IsOfContent;
  Page.FPieces[Index].Items := Items;
  Page.FPieces[Index].ItemIndex := ItemIndex;
  { The box may have pieces already: the last one of them now leads on to this one. }
  Entry := Page.FLast.Find(Box);
  if Entry <> nil then Page.FPieces[Entry.Value].Next := Index
  else Page.FFirst.Set_(Box, Index);
  Page.FLast.Set_(Box, Index);
end;

{ The usual case of a rectangle whose corner is known in the page. }
procedure TPieceFinder.Add(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect;
  IsOfContent: Boolean);
begin
  AddQuad(Box, Fragment, Shown(Rect), (Rect.Width > 0) and (Rect.Height > 0), IsOfContent,
    TPhysicalRect.Create(Rect.Offset - Offset + Plain, Rect.Size));
end;

{ What is beyond the padding box of Fragment, which is the box at Offset, is not seen. }
procedure TPieceFinder.AddClip(Fragment: TPhysicalBoxFragment);
var
  ClipsX, ClipsY: Boolean;
  Rect: TRectF;
  Index: LongInt;
const
  kFar = 1.0e7;
begin
  { The page itself is cut off by the window. }
  if Fragment.LayoutObject is TLayoutView then Exit;
  GetOverflowClipAxes(Fragment.LayoutObject, ClipsX, ClipsY);
  if not ClipsX and not ClipsY then Exit;
  Rect := TRectF.Create(Fragment.Border.Left.ToFloat, Fragment.Border.Top.ToFloat,
    (Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right).ToFloat,
    (Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom).ToFloat);
  { In the direction in which it hides nothing, it reaches as far as one likes. }
  if not ClipsX then Rect := TRectF.Create(-kFar, Rect.Y, 2 * kFar, Rect.Height);
  if not ClipsY then Rect := TRectF.Create(Rect.X, -kFar, Rect.Width, 2 * kFar);
  Index := Length(Page.FClips);
  SetLength(Page.FClips, Index + 1);
  Page.FClips[Index].Quad := Matrix.MapQuad(QuadOf(Rect));
  Page.FClips[Index].Outer := Clip;
  Clip := Index;
end;

{ One box with its corner at Corner, and then all that is in it. What Matrix, Offset and the others are is put back at
  the end, so that the next one beside it starts from the same place. }
procedure TPieceFinder.GoThrough(Fragment: TPhysicalBoxFragment; const Corner: TPhysicalOffset);
var
  I: SizeInt;
  Paint: TObjectPaint;
  Outer, Unscrolled: TTransform;
  OuterOffset, OuterPlain, Moved: TPhysicalOffset;
  OuterClip: LongInt;
  Scrolled: TPointF;
  Box: TLayoutObject;
begin
  { What is put back at the end. }
  Outer := Matrix;
  OuterOffset := Offset;
  OuterPlain := Plain;
  OuterClip := Clip;
  Box := Fragment.LayoutObject;
  { Go to the corner of this box. Matrix is always that of the box that Offset belongs to. }
  Matrix.Translate((Corner.Left - Offset.Left).ToFloat, (Corner.Top - Offset.Top).ToFloat);
  Plain := Plain + (Corner - Offset);
  Offset := Corner;
  Paint := PaintOf(Box);
  { A sticky box moves along as far as the scrolling around it wants it. }
  if (Paint <> nil) and HasStickyPosition(Fragment.Style) then
  begin
    Scrolled := Default(TPointF);
    if (StickyScroller(Box) <> nil) and (StickyScroller(Box).Node <> nil) then
      Scrolled := ScrollPositionOf(StickyScroller(Box).Node);
    Moved := ComputeStickyOffset(Box, TPhysicalOffset.Create(LayoutUnit(Scrolled.X), LayoutUnit(Scrolled.Y)));
    Matrix.Translate(Moved.Left.ToFloat, Moved.Top.ToFloat);
    Plain := Plain + Moved;
  end;
  { If it has a transform of its own: that has been worked out already as for drawing. }
  if Paint <> nil then Matrix.PreConcat(MatrixBetween(Paint.State.Transform, Paint.TransformBefore, Paint.PaintOffset));
  { Now the box itself is where it is seen. }
  Add(Box, Fragment, TPhysicalRect.Create(Offset, Fragment.Size));
  if (Box.SVG <> nil) and (Box.SVG.Kind = TSVGKind.kRoot) then
    GoThroughSVG(Box, Matrix * Box.SVG.ToParent.ToTransform);
  if Fragment.IsTable then GoThroughColumns(Fragment);
  { From here on it is about what is in the box: it is cut off, and scrolled. }
  AddClip(Fragment);
  Unscrolled := Matrix;
  if (Box.Node <> nil) and not Box.IsPseudoElement then
  begin
    Scrolled := ScrollPositionOf(Box.Node);
    if (Scrolled.X <> 0) or (Scrolled.Y <> 0) then Matrix.Translate(-Scrolled.X, -Scrolled.Y);
  end;
  { Boxes in boxes. Those in lines come after them. }
  for I := 0 to High(Fragment.Children) do
    if Fragment.Children[I].Fragment.IsBox then
      if (Box is TLayoutView) and (Fragment.Children[I].Fragment.Style.Position = Kw.kFixed) then
      begin
        { it stays where it is when the page is scrolled }
        Outer := Matrix;
        Matrix := Unscrolled;
        GoThrough(TPhysicalBoxFragment(Fragment.Children[I].Fragment), Offset + Fragment.Children[I].Offset);
        Matrix := Outer;
      end
      else GoThrough(TPhysicalBoxFragment(Fragment.Children[I].Fragment), Offset + Fragment.Children[I].Offset);
  if Fragment.Items <> nil then GoThroughItems(Fragment.Items);
  { And back to how it was. }
  if not (Box is TLayoutView) then Matrix := Outer;
  Offset := OuterOffset;
  Plain := OuterPlain;
  Clip := OuterClip;
end;

{ Of a box with lines: letters, pieces of inlines, and boxes that stand in a line like a letter. }
procedure TPieceFinder.GoThroughItems(List: TFragmentItems);
var
  I: SizeInt;
  Item: TFragmentItem;
  Moved: TPhysicalOffset;
  Box: TLayoutObject;
begin
  for I := 0 to High(List.Items) do
  begin
    Item := List.Items[I];
    { A line belongs to no element. }
    if Item.ItemType = TFragmentItemType.kLine then Continue;
    Moved := Offset + StickyOffsetOfInlines(Item.LayoutObject);
    { A box has more in it; the others are only a rectangle. }
    if (Item.Box <> nil) and Item.LayoutObject.IsBox then GoThrough(Item.Box, Moved + Item.Rect.Offset)
    else
    begin
      Items := List;
      ItemIndex := I;
      Add(Item.LayoutObject, nil, TPhysicalRect.Create(Moved + Item.Rect.Offset, Item.Rect.Size));
      Items := nil;
    end;
    { An inline that is not drawn is where its content is. What floats or has a place of its own is no such content. }
    if Item.LayoutObject.IsFloatingOrOutOfFlow or Item.LayoutObject.IsListMarker then Continue;
    Box := Item.LayoutObject.Parent;
    while (Box <> nil) and Box.IsLayoutInline and not TLayoutInline(Box).ShouldCreateBoxFragment do
    begin
      Add(Box, nil, TPhysicalRect.Create(Moved + Item.Rect.Offset, Item.Rect.Size), True);
      Box := Box.Parent;
    end;
  end;
end;

{ Columns have no fragment: they are as high as all sections. One that there is no room for is in the corner of the
  table or of its group. }
procedure TPieceFinder.GoThroughColumns(Table: TPhysicalBoxFragment);
var
  Mode: TWritingDirectionMode;
  Converter: TWritingModeConverter;
  Data: TTableFragmentData;
  Sections: TLogicalRect;
  Before: TLayoutUnit;
  I: SizeInt;
  Child: TLayoutObject;

  { One column or group, and those within it. }
  procedure AddColumn(Column: TLayoutObject; const Corner: TPhysicalOffset);
  var
    Rect, Tall: TLogicalRect;
    Physical: TPhysicalRect;
    I: SizeInt;
  begin
    Physical := TPhysicalRect.Create(Corner, Default(TPhysicalSize));
    for I := 0 to High(Data.ColumnGeometries) do
      { The layout of the table has written down where each of them is. }
      if Data.ColumnGeometries[I].Column = Column then
      begin
        Rect := TLogicalRect.Create(Before + Data.ColumnGeometries[I].InlineOffset, LayoutUnit(0),
          Data.ColumnGeometries[I].InlineSize, LayoutUnit(0));
        Tall := Sections;
        Tall.Offset.InlineOffset := Rect.Offset.InlineOffset;
        Tall.Size.InlineSize := Rect.Size.InlineSize;
        Rect.Unite(Tall);
        Physical := Converter.ToPhysical(Rect);
        Physical.Offset := Physical.Offset + Offset;
      end;
    Add(Column, nil, Physical, True);
    Column := Column.FirstChild;
    while Column <> nil do
    begin
      AddColumn(Column, Physical.Offset);
      Column := Column.NextSibling;
    end;
  end;

begin
  { All is worked out along the lines and across them, as a table can also be written from top to bottom. }
  Mode := Table.Style.GetWritingDirection;
  Converter := TWritingModeConverter.Create(Mode, Table.Size);
  Data := Table.TableData as TTableFragmentData;
  Sections := Default(TLogicalRect);
  { The sections together: this is how high a column is. }
  for I := 0 to High(Table.Children) do
    if Table.Children[I].Fragment.LayoutObject.IsTableSection then
      Sections.Unite(Converter.ToLogical(TPhysicalRect.Create(Table.Children[I].Offset,
        Table.Children[I].Fragment.Size)));
  { The columns count from behind the border, the padding and the first gap. }
  Before := ToLogicalStrut(Table.Border + Table.Padding, Mode).InlineStart + Table.Style.TableBorderSpacing.InlineSize;
  Child := Table.LayoutObject.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTableColumn then AddColumn(Child, Offset);
    Child := Child.NextSibling;
  end;
end;

{ What is in an svg. Shapes have a rectangle around them in their own coordinates, and a matrix that leads out of these.
  }
procedure TPieceFinder.GoThroughSVG(Parent: TLayoutObject; const ToWindow: TTransform);
var
  Child: TLayoutObject;
  OfChild, Outer: TTransform;
  OuterOffset: TPhysicalOffset;
begin
  Child := Parent.FirstChild;
  while Child <> nil do
  begin
    if (Child.SVG <> nil) and not Child.SVG.IsHidden then
    begin
      OfChild := ToWindow * Child.SVG.ToParent.ToTransform;
      case Child.SVG.Kind of
        { Boxes of HTML in the middle of a picture: from here on it goes on as in the page. }
        TSVGKind.kForeignObject:
          if Child.SVG.Content <> nil then
          begin
            Outer := Matrix;
            OuterOffset := Offset;
            Matrix := OfChild;
            Offset := Default(TPhysicalOffset);
            GoThrough(TPhysicalBoxFragment(Child.SVG.Content), Child.SVG.Location);
            Matrix := Outer;
            Offset := OuterOffset;
          end;
        { Text has its own place in the list, with the box that has the lines. }
        TSVGKind.kInline, TSVGKind.kInlineText: ;
      else
        AddQuad(Child, nil, OfChild.MapQuad(QuadOf(Child.SVG.ObjectBox)), not Child.SVG.ObjectBox.IsEmpty,
          Child.SVG.IsContainer, TPhysicalRect.Create(Plain, Default(TPhysicalSize)));
        if Child.SVG.IsContainer then GoThroughSVG(Child, OfChild);
      end;
    end;
    Child := Child.NextSibling;
  end;
end;

{ --- scrolling --- }

{ Only a box that has overflow set to something else than visible or clip scrolls. }
function ScrollBoxOf(Element: TElement): TLayoutBox;
var
  Box: TLayoutObject;
begin
  Box := LayoutObjectOf(Element);
  if (Box is TLayoutBox) and TLayoutBox(Box).IsScrollContainer then Result := TLayoutBox(Box) else Result := nil;
end;

{ 0, 0 for all that was never scrolled: then nothing is kept for it. }
function ScrollPositionOf(Node: TNode): TPointF;
var
  Position: TScrollPosition;
begin
  Position := TScrollPosition(Node.Parts['scroll']);
  if Position = nil then Result := Default(TPointF) else Result := TPointF.Create(Position.X, Position.Y);
end;

{ How far it goes is how much of what is in it does not fit, in whole pixels. If it is written from right to left it
  starts at the right end, and the numbers are negative. }
procedure GetScrollRange(Fragment: TPhysicalBoxFragment; out Least, Most: TPointF);
var
  Whole: TPhysicalRect;
  Width, Height: LongInt;
  Border: TPhysicalBoxStrut;
begin
  Least := Default(TPointF);
  Most := Default(TPointF);
  Border := Fragment.Border;
  Whole := ScrollableOverflowOf(Fragment);
  Width := SnapSizeToPixel(Whole.Width, Whole.Left) - SnapSizeToPixel(Fragment.Size.Width - Border.Left -
    Border.Right, Border.Left);
  Height := SnapSizeToPixel(Whole.Height, Whole.Top) - SnapSizeToPixel(Fragment.Size.Height - Border.Top -
    Border.Bottom, Border.Top);
  if Width > 0 then
    if HasLeftOverflow(Fragment) then Least.X := -Width else Most.X := Width;
  if Height > 0 then
    if HasTopOverflow(Fragment) then Least.Y := -Height else Most.Y := Height;
end;

{ Puts the numbers between the ends first. False if it was there already, for then there must be no event. }
function LimitScroll(Node: TNode; var X, Y: Double): Boolean;
var
  Page: TPageLayout;
  Fragment: TPhysicalBoxFragment;
  Least, Most: TPointF;
  Index: LongInt;
begin
  Result := False;
  Page := LaidOut(Node);
  if Page = nil then Exit;
  if Node is TDocument then Fragment := Page.Result_.Box
  else
  begin
    Index := Page.FirstPiece(LayoutObjectOf(Node));
    if Index < 0 then Exit;
    Fragment := Page.Piece(Index).Fragment;
    if Fragment = nil then Exit;
  end;
  GetScrollRange(Fragment, Least, Most);
  X := Max(Least.X, Min(Most.X, X));
  Y := Max(Least.Y, Min(Most.Y, Y));
  Result := True;
end;

{ Somebody wants to see something else, in Node and so in all around it: what was held still there no longer is. }
procedure ForgetAnchorsAround(Node: TNode);
var
  Page: TPageLayout;
  Position: TScrollPosition;
  Each: TNode;
begin
  Page := LayoutOfWindow(WindowOf(Node));
  for Each in Page.Scrolled do
  begin
    Position := TScrollPosition(Each.Parts['scroll']);
    if (Position <> nil) and (Position.Anchor <> nil) and ((Each = Node) or (Each is TDocument) or
      Each.Contains(Node)) then Position.ForgetAnchor;
  end;
end;

function ScrollNodeTo(Node: TNode; X, Y: Double; KeepsAnchors: Boolean): Boolean;
var
  Position: TScrollPosition;
  Page: TPageLayout;
begin
  Result := False;
  if not LimitScroll(Node, X, Y) then Exit;
  Position := TScrollPosition(Node.Parts['scroll']);
  if Position = nil then
  begin
    if (X = 0) and (Y = 0) then Exit;
    Position := TScrollPosition.Create;
    Node.Parts['scroll'] := Position;
  end;
  if (Position.X = X) and (Position.Y = Y) then Exit;
  Position.X := X;
  Position.Y := Y;
  if WindowOf(Node) <> nil then
  begin
    Page := LayoutOfWindow(WindowOf(Node));
    if not Position.IsListed then
    begin
      Position.IsListed := True;
      Insert(Node, Page.Scrolled, Length(Page.Scrolled));
    end;
    if not KeepsAnchors then ForgetAnchorsAround(Node);
  end;
  if WindowOf(Node) <> nil then Inc(WindowOf(Node).MoveVersion);
  Result := True;
end;

var
  { the last answer, as a line often has many pieces of one text. A new style of the element is another object }
  LastMarked: record
    ElementStyle, Style: TPersistent<TComputedStyle>;
  end;

{ The nearest element that a rule with ::selection fits decides. In a field that is the input itself, as pages do not
  see what is in it. }
function StyleOfSelection(Text: TLayoutObject): TComputedStyle;
var
  Node: TNode;
  Element: TElement;
  Page: TPageLayout;
  Around: TStyleSurroundings;
  Resolver: TStyleResolver;
begin
  Result := nil;
  while (Text <> nil) and (Text.Node = nil) do
    Text := Text.Parent;
  if Text = nil then
    Exit;
  Node := Text.Node;
  if Node.IsElementNode then
    Element := TElement(Node)
  else
    Element := FlatParentElement(Node);
  Around := Default(TStyleSurroundings);
  { a color that the rule does not name stays that of the text }
  if Element <> nil then
    Around.ParentStyle := StyleOf(Element);
  while (Element <> nil) and ((Element.Style = nil) or
    not (kPseudoIdSelection in StyleOf(Element).PseudoElementStyles)) do
    Element := FlatParentElement(Element);
  if (Element = nil) or (Around.ParentStyle = nil) then
    Exit;
  if (LastMarked.ElementStyle.Obj = Around.ParentStyle) and (LastMarked.Style.Obj <> nil) then
    Exit(LastMarked.Style.Obj);
  Page := LaidOut(Element);
  if (Page = nil) or (Page.Engine = nil) then
    Exit;
  Around.RootStyle := StyleOf(Element.GetDocument.DocumentElement);
  Resolver := Page.Engine.NewResolver;
  try
    Result := Resolver.StyleForPseudoElement(Element, kPseudoIdSelection, Around);
  finally
    Resolver.Free;
  end;
  LastMarked.ElementStyle.Obj := Around.ParentStyle;
  LastMarked.Style.Obj := Result;
end;

initialization
  ForgetLayoutOf := ForgetLayoutOfWindow;
  StyleOfMarked := StyleOfSelection;
  IsChecking := PlatformEnv('BLAISE_CHECK_STYLES') <> nil;
  CheckLayoutEach := StrToIntDef(string(PlatformEnv('BLAISE_CHECK_LAYOUT')), 0);
end.
