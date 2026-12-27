{ blink.page_layout - the page of a window as scripts see it: styled and laid out again once somebody asks after a
  change, and where everything is. After Chromium 150's third_party/blink/renderer/core/: dom/document.cc
  (UpdateStyleAndLayout), layout/layout_object.cc (quads), paint/paint_layer.cc (hit tests) and
  scroll/scrollable_area.cc. Copyright 1998-2013 Lars Knoll, Dirk Mueller, David Hyatt, Apple Inc., Google Inc. and
  others; The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see
  licences/lgpl-2.txt. What is different here:
  - After any change all is styled and laid out again, not only what the change may have moved.
  - Where the boxes are is found out once for all of them, not for each that is asked for. }
unit blink.page_layout;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  SysUtils, gfx.geometry, gfx.transform, url.gurl, blink.heap, blink.script_wrappable, blink.hash_map, blink.dom,
  blink.local_frame, blink.layout_geometry, blink.layout_object, blink.layout_result, blink.style_engine;

type
  { a box, a piece of an inline or some letters, where it is seen }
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
  end;

  TClip = record
    Quad: TQuadF;
    Outer: LongInt;
  end;

  { of a box that scrolls, or of the document. It stays when all is laid out again }
  TScrollPosition = class(TScriptWrappable)
  public
    { from where it starts, so less than 0 if it starts at the other end }
    X, Y: Double;
  end;

  TPageLayout = class(TScriptWrappable)
  private
    FWindow: TDOMWindow;
    FDocument: TDocument;
    FEngine: TStyleEngine;
    FView: TLayoutView;
    FResult: TLayoutResult;
    FSize: TSize;
    FStyleVersion, FLayoutVersion: QWord;
    FSheetsVersion: Int64;
    FScrollVersion, FPiecesVersion: LongInt;
    FIsUpdating: Boolean;
    FPieces: array of TShownPiece;
    FPieceCount: LongInt;
    FClips: array of TClip;
    { first and last piece }
    FFirst: THashMap<TLayoutObject, LongInt>;
    FLast: THashMap<TLayoutObject, LongInt>;
    { in which order the layers are drawn }
    FOrder: THashMap<TLayoutObject, LongInt>;
    function LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
    function LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
    function LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
    procedure EnsureEngine;
    function GetEngine: TStyleEngine;
    procedure FindPieces;
    procedure ClampScrolling;
  public
    { the element that a picture is loaded for now, or nil }
    ImageAsker: TElement;
    constructor Create(AWindow: TDOMWindow);
    procedure Trace(Visitor: TVisitor); override;
    { each element has the style that it should have }
    procedure UpdateStyle;
    { and its place }
    procedure UpdateLayout;
    { the index of its first piece, or -1 }
    function FirstPiece(Box: TLayoutObject): LongInt;
    function Piece(Index: LongInt): TShownPiece;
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
{ Node must be laid out. False if it was there already }
function ScrollNodeTo(Node: TNode; X, Y: Double): Boolean;

implementation

uses
  Math, base.containers.span, base.strings.string_view, blink.atomic_string, blink.block_node, blink.css_style_sheet,
  blink.css_value_keywords, blink.dom_window, blink.fetcher, blink.layout_style, blink.layout_tree_builder,
  blink.layout_unit, blink.media_controls, blink.media_values, blink.paint_layer, blink.paint_property_builder,
  blink.paint_property_nodes, blink.qualified_name, blink.scrollable_overflow, blink.sticky_position,
  blink.reflection, blink.svg_layout_data, blink.table_types, blink.text_resource_decoder, blink.writing_mode,
    blink.computed_style;

type
  Kw = TCSSValueID;

  { goes through all that was laid out }
  TPieceFinder = class
  public
    Page: TPageLayout;
    { of the box that is being gone through: from it to the window, with all transforms }
    Matrix: TTransform;
    { of its corner, as it is counted in the page and without transforms and scrolling }
    Offset, Plain: TPhysicalOffset;
    Clip: LongInt;
    procedure Add(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect;
      IsOfContent: Boolean = False);
    procedure AddQuad(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Quad: TQuadF; HasArea, IsOfContent:
      Boolean; const Place: TPhysicalRect);
    function Shown(const Rect: TPhysicalRect): TQuadF;
    procedure GoThrough(Fragment: TPhysicalBoxFragment; const Corner: TPhysicalOffset);
    procedure GoThroughItems(Items: TFragmentItems);
    procedure GoThroughColumns(Table: TPhysicalBoxFragment);
    procedure GoThroughSVG(Parent: TLayoutObject; const ToWindow: TTransform);
    procedure AddClip(Fragment: TPhysicalBoxFragment);
  end;

var
  AreFontsReady: Boolean;
  ScrollVersion: LongInt;

{ --- windows --- }

function LayoutOfWindow(Window: TDOMWindow): TPageLayout;
begin
  Result := TPageLayout(Window.Parts['layout']);
  if Result <> nil then Exit;
  Result := TPageLayout.Create(Window);
  Window.Parts['layout'] := Result;
end;

function WindowShowing(Node: TNode): TDOMWindow;
begin
  Result := WindowOf(Node);
  if (Result <> nil) and (not Result.IsShown and (Result.Frame = nil) or (Result.Document <> Node.GetDocument)) then
    Result := nil;
end;

function LaidOut(Node: TNode): TPageLayout;
var
  Window: TDOMWindow;
begin
  Window := WindowShowing(Node);
  if Window = nil then Exit(nil);
  Result := LayoutOfWindow(Window);
  Result.UpdateLayout;
end;

function Styled(Node: TNode): TPageLayout;
var
  Window: TDOMWindow;
begin
  Window := WindowShowing(Node);
  if Window = nil then Exit(nil);
  Result := LayoutOfWindow(Window);
  Result.UpdateStyle;
end;

function SizeOfWindow(Window: TDOMWindow): TSize;
var
  Box: TLayoutObject;
  Size: TPhysicalSize;
begin
  if (Window.Frame <> nil) and (Window.Frame.Parent = nil) and (Window.Frame.Width > 0) then
    Exit(TSize.Create(Window.Frame.Width, Window.Frame.Height));
  if (Window.Frame = nil) or (Window.Frame.Owner = nil) then Exit(TSize.Create(WindowWidth, WindowHeight));
  if LaidOut(Window.Frame.Owner) = nil then Exit(TSize.Create(0, 0));
  Box := LayoutObjectOf(Window.Frame.Owner);
  if not (Box is TLayoutBox) then Exit(TSize.Create(0, 0));
  Size := LaidOutContentSizeOf(TLayoutBox(Box));
  Result := TSize.Create(Size.Width.Round, Size.Height.Round);
end;

{ --- TPageLayout --- }

constructor TPageLayout.Create(AWindow: TDOMWindow);
begin
  inherited Create;
  FWindow := AWindow;
end;

procedure TPageLayout.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FWindow);
  Visitor.Trace(FDocument);
  Visitor.Trace(FEngine);
  Visitor.Trace(FView);
  Visitor.Trace(FResult);
end;

function TPageLayout.LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
begin
  Result := LoadImage(Url, Data);
end;

function TPageLayout.LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
var
  Request: TFetchRequest;
  Answer: TFetched;
begin
  Data := nil;
  if ImageAsker <> nil then Request := RequestOf(ImageAsker, Url)
  else Request := TFetchRequest.Get(Url);
  Result := Fetch(Request, Answer) and Answer.IsOk;
  if not Result then Exit;
  SetLength(Data, Length(Answer.Body));
  if Answer.Body <> '' then Move(Answer.Body[1], Data[0], Length(Answer.Body));
end;

function TPageLayout.LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
var
  Answer: TFetched;
begin
  Result := Fetch(Url, Answer) and Answer.IsOk;
  if Result then Text := Answer.Text(TResourceContentType.kCSS, '');
end;

{ of all in a tree and the trees within: what was found out the last time }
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

procedure TPageLayout.EnsureEngine;
var
  NewSize: TSize;
  Data: TMediaValuesData;
  Before: TStyleEngine;
  Url: TGURL;
  IsSameDocument: Boolean;
begin
  NewSize := SizeOfWindow(FWindow);
  if not AreFontsReady then
  begin
    AreFontsReady := True;
    if Assigned(PrepareFontManager) then PrepareFontManager;
  end;
  Url := BaseUrl(FWindow.Document);
  if (FEngine = nil) or (FDocument <> FWindow.Document) or (NewSize <> FSize) or (Url <> FEngine.GivenUrl) or
    (FEngine.IsQuirky <> FWindow.Document.InQuirksMode) then
  begin
    IsSameDocument := FDocument = FWindow.Document;
    FDocument := FWindow.Document;
    FSize := NewSize;
    Data := TMediaValuesData.Create(FSize.Width, FSize.Height);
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
    FEngine.FontSelector.Loader.Owner := FWindow;
    FEngine.TakesSheetsOfNodes := True;
    FEngine.OnLoadStyleSheet := LoadStyleSheet;
    FEngine.FontSelector.Loader.OnLoadFont := LoadFont;
    FEngine.Images.OnLoadImage := LoadImage;
    FSheetsVersion := -1;
  end;
end;

function TPageLayout.GetEngine: TStyleEngine;
begin
  if (FEngine = nil) and (FWindow.Document <> nil) then
    EnsureEngine;
  Result := FEngine;
end;

procedure TPageLayout.UpdateStyle;
var
  NewSize: TSize;
  Version: QWord;
begin
  if FIsUpdating or (FWindow.Document = nil) then Exit;
  NewSize := SizeOfWindow(FWindow);
  if (FEngine <> nil) and (FDocument = FWindow.Document) and (FStyleVersion = DOMVersion) and
    (FSheetsVersion = StyleSheetsVersion) and (NewSize = FSize) then
    Exit;
  FIsUpdating := True;
  EnsureEngine;
  { the trees within controls are nothing that a script could see }
  Version := DOMVersion;
  ForgetStyles(FDocument);
  FEngine.UpdateActiveStyle;
  FEngine.RecalcStyle(True);
  DOMVersion := Version;
  FSheetsVersion := StyleSheetsVersion;
  FStyleVersion := DOMVersion;
  FLayoutVersion := High(QWord);
  FIsUpdating := False;
end;

procedure TPageLayout.UpdateLayout;
var
  Builder: TLayoutTreeBuilder;
  Version: QWord;
  IsDone: Boolean;
begin
  if FIsUpdating then Exit;
  UpdateStyle;
  if FEngine = nil then Exit;
  if FLayoutVersion <> DOMVersion then
  begin
    FIsUpdating := True;
    Version := DOMVersion;
    repeat
      Builder := TLayoutTreeBuilder.Create(FEngine);
      try
        Builder.IncludingHiddenContent := True;
        Builder.Scripting := True;
        FView := Builder.Build(FDocument);
        FResult := LayoutPage(FView);
      finally
        Builder.Free;
      end;
      IsDone := not UpdateMediaControls(FDocument);
      { which fonts it takes is known only once there are letters to be drawn }
      if FEngine.FontSelector.Loader.HasWaiting then
      begin
        FEngine.FontSelector.Loader.LoadWaiting;
        FEngine.RecalcStyle(True);
        IsDone := False;
      end;
    until IsDone;
    DOMVersion := Version;
    FLayoutVersion := DOMVersion;
    FPiecesVersion := -1;
    ClampScrolling;
    FIsUpdating := False;
  end;
  if FPiecesVersion <> ScrollVersion then
  begin
    FindPieces;
    FPiecesVersion := ScrollVersion;
  end;
end;

procedure TPageLayout.FindPieces;
var
  Trees: TPropertyTrees;
  Layers: TPaintLayerTree;
  Finder: TPieceFinder;
  Count: LongInt;

  procedure Number(Layer: TPaintLayer);
  var
    I, Own: LongInt;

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
  SetLength(FPieces, FPieceCount);
end;

{ nothing stays scrolled farther than there is something to see }
procedure TPageLayout.ClampScrolling;

  procedure Clamp(Fragment: TPhysicalBoxFragment);
  var
    I: SizeInt;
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
    for I := 0 to High(Fragment.Children) do
      if Fragment.Children[I].Fragment.IsBox then Clamp(TPhysicalBoxFragment(Fragment.Children[I].Fragment));
    if Fragment.Items <> nil then
      for I := 0 to High(Fragment.Items.Items) do
        if Fragment.Items.Items[I].Box <> nil then Clamp(Fragment.Items.Items[I].Box);
  end;

begin
  Clamp(FResult.Box);
end;

function TPageLayout.FirstPiece(Box: TLayoutObject): LongInt;
var
  Entry: THashMap<TLayoutObject, LongInt>.PEntry;
begin
  if Box = nil then Exit(-1);
  Entry := FFirst.Find(Box);
  if Entry = nil then Result := -1 else Result := Entry.Value;
end;

function TPageLayout.Piece(Index: LongInt): TShownPiece;
begin
  Result := FPieces[Index];
end;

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

function TPageLayout.BoundsOf(Box: TLayoutObject): TRectF;
var
  Quads: TArray<TQuadF>;
  I: SizeInt;
begin
  Quads := QuadsOf(Box);
  Result := Default(TRectF);
  if Quads = nil then Exit;
  Result := BoundsOfQuad(Quads[0]);
  for I := 1 to High(Quads) do Result.Union(BoundsOfQuad(Quads[I]));
end;

function TPageLayout.PlaceOf(Box: TLayoutObject; out Place: TPhysicalRect): Boolean;
var
  I: LongInt;
begin
  I := FirstPiece(Box);
  Result := I >= 0;
  if not Result then Exit;
  Place := TPhysicalRect.Create(FPieces[I].Offset, FPieces[I].Size);
  I := FPieces[I].Next;
  while I >= 0 do
  begin
    Place.Unite(TPhysicalRect.Create(FPieces[I].Offset, FPieces[I].Size));
    I := FPieces[I].Next;
  end;
end;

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
  for I := 0 to FPieceCount - 1 do
  begin
    Box := FPieces[I].LayoutObject;
    if FPieces[I].IsOfContent or not FPieces[I].HasArea or not QuadContains(FPieces[I].Quad, Point) then Continue;
    if (Box.Style.Visibility <> Kw.kVisible) or IsClickedThrough(Box.Style) then Continue;
    IsSeen := True;
    Clip := FPieces[I].Clip;
    while IsSeen and (Clip >= 0) do
    begin
      IsSeen := QuadContains(FClips[Clip].Quad, Point);
      Clip := FClips[Clip].Outer;
    end;
    if not IsSeen then Continue;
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

{ how a box with its corner at PaintOffset is moved from Source to Destination, seen from that corner. What the
  perspective of the box around it does to it is not counted }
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

function TPieceFinder.Shown(const Rect: TPhysicalRect): TQuadF;
begin
  Result := Matrix.MapQuad(QuadOf(TPhysicalRect.Create(Rect.Offset - Offset, Rect.Size).ToRectF));
end;

procedure TPieceFinder.AddQuad(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Quad: TQuadF; HasArea,
  IsOfContent: Boolean; const Place: TPhysicalRect);
var
  Index: LongInt;
  Entry: THashMap<TLayoutObject, LongInt>.PEntry;
begin
  Index := Page.FPieceCount;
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
  Entry := Page.FLast.Find(Box);
  if Entry <> nil then Page.FPieces[Entry.Value].Next := Index
  else Page.FFirst.Set_(Box, Index);
  Page.FLast.Set_(Box, Index);
end;

procedure TPieceFinder.Add(Box: TLayoutObject; Fragment: TPhysicalBoxFragment; const Rect: TPhysicalRect;
  IsOfContent: Boolean);
begin
  AddQuad(Box, Fragment, Shown(Rect), (Rect.Width > 0) and (Rect.Height > 0), IsOfContent,
    TPhysicalRect.Create(Rect.Offset - Offset + Plain, Rect.Size));
end;

{ what is beyond the padding box of Fragment, which is the box at Offset, is not seen }
procedure TPieceFinder.AddClip(Fragment: TPhysicalBoxFragment);
var
  ClipsX, ClipsY: Boolean;
  Rect: TRectF;
  Index: LongInt;
const
  kFar = 1.0e7;
begin
  if Fragment.LayoutObject is TLayoutView then Exit;
  GetOverflowClipAxes(Fragment.LayoutObject, ClipsX, ClipsY);
  if not ClipsX and not ClipsY then Exit;
  Rect := TRectF.Create(Fragment.Border.Left.ToFloat, Fragment.Border.Top.ToFloat,
    (Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right).ToFloat,
    (Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom).ToFloat);
  if not ClipsX then Rect := TRectF.Create(-kFar, Rect.Y, 2 * kFar, Rect.Height);
  if not ClipsY then Rect := TRectF.Create(Rect.X, -kFar, Rect.Width, 2 * kFar);
  Index := Length(Page.FClips);
  SetLength(Page.FClips, Index + 1);
  Page.FClips[Index].Quad := Matrix.MapQuad(QuadOf(Rect));
  Page.FClips[Index].Outer := Clip;
  Clip := Index;
end;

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
  Outer := Matrix;
  OuterOffset := Offset;
  OuterPlain := Plain;
  OuterClip := Clip;
  Box := Fragment.LayoutObject;
  Matrix.Translate((Corner.Left - Offset.Left).ToFloat, (Corner.Top - Offset.Top).ToFloat);
  Plain := Plain + (Corner - Offset);
  Offset := Corner;
  Paint := PaintOf(Box);
  if (Paint <> nil) and HasStickyPosition(Fragment.Style) then
  begin
    Scrolled := Default(TPointF);
    if (StickyScroller(Box) <> nil) and (StickyScroller(Box).Node <> nil) then
      Scrolled := ScrollPositionOf(StickyScroller(Box).Node);
    Moved := ComputeStickyOffset(Box, TPhysicalOffset.Create(LayoutUnit(Scrolled.X), LayoutUnit(Scrolled.Y)));
    Matrix.Translate(Moved.Left.ToFloat, Moved.Top.ToFloat);
    Plain := Plain + Moved;
  end;
  if Paint <> nil then Matrix.PreConcat(MatrixBetween(Paint.State.Transform, Paint.TransformBefore, Paint.PaintOffset));
  Add(Box, Fragment, TPhysicalRect.Create(Offset, Fragment.Size));
  if (Box.SVG <> nil) and (Box.SVG.Kind = TSVGKind.kRoot) then
    GoThroughSVG(Box, Matrix * Box.SVG.ToParent.ToTransform);
  if Fragment.IsTable then GoThroughColumns(Fragment);
  AddClip(Fragment);
  Unscrolled := Matrix;
  if (Box.Node <> nil) and not Box.IsPseudoElement then
  begin
    Scrolled := ScrollPositionOf(Box.Node);
    if (Scrolled.X <> 0) or (Scrolled.Y <> 0) then Matrix.Translate(-Scrolled.X, -Scrolled.Y);
  end;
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
  if not (Box is TLayoutView) then Matrix := Outer;
  Offset := OuterOffset;
  Plain := OuterPlain;
  Clip := OuterClip;
end;

{ how far the inlines around Box, up to the box with its lines, have been moved because they stick to something }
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

procedure TPieceFinder.GoThroughItems(Items: TFragmentItems);
var
  I: SizeInt;
  Item: TFragmentItem;
  Moved: TPhysicalOffset;
  Box: TLayoutObject;
begin
  for I := 0 to High(Items.Items) do
  begin
    Item := Items.Items[I];
    if Item.ItemType = TFragmentItemType.kLine then Continue;
    Moved := Offset + StickyOffsetOfInlines(Item.LayoutObject);
    if (Item.Box <> nil) and Item.LayoutObject.IsBox then GoThrough(Item.Box, Moved + Item.Rect.Offset)
    else Add(Item.LayoutObject, nil, TPhysicalRect.Create(Moved + Item.Rect.Offset, Item.Rect.Size));
    { an inline that is not drawn is where its content is }
    if Item.LayoutObject.IsFloatingOrOutOfFlow or Item.LayoutObject.IsListMarker then Continue;
    Box := Item.LayoutObject.Parent;
    while (Box <> nil) and Box.IsLayoutInline and not TLayoutInline(Box).ShouldCreateBoxFragment do
    begin
      Add(Box, nil, TPhysicalRect.Create(Moved + Item.Rect.Offset, Item.Rect.Size), True);
      Box := Box.Parent;
    end;
  end;
end;

{ columns have no fragment: they are as high as all sections. One that there is no room for is in the corner of the
  table or of its group }
procedure TPieceFinder.GoThroughColumns(Table: TPhysicalBoxFragment);
var
  Mode: TWritingDirectionMode;
  Converter: TWritingModeConverter;
  Data: TTableFragmentData;
  Sections: TLogicalRect;
  Before: TLayoutUnit;
  I: SizeInt;
  Child: TLayoutObject;

  procedure AddColumn(Column: TLayoutObject; const Corner: TPhysicalOffset);
  var
    Rect, Tall: TLogicalRect;
    Physical: TPhysicalRect;
    I: SizeInt;
  begin
    Physical := TPhysicalRect.Create(Corner, Default(TPhysicalSize));
    for I := 0 to High(Data.ColumnGeometries) do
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
  Mode := Table.Style.GetWritingDirection;
  Converter := TWritingModeConverter.Create(Mode, Table.Size);
  Data := Table.TableData as TTableFragmentData;
  Sections := Default(TLogicalRect);
  for I := 0 to High(Table.Children) do
    if Table.Children[I].Fragment.LayoutObject.IsTableSection then
      Sections.Unite(Converter.ToLogical(TPhysicalRect.Create(Table.Children[I].Offset,
        Table.Children[I].Fragment.Size)));
  Before := ToLogicalStrut(Table.Border + Table.Padding, Mode).InlineStart + Table.Style.TableBorderSpacing.InlineSize;
  Child := Table.LayoutObject.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTableColumn then AddColumn(Child, Offset);
    Child := Child.NextSibling;
  end;
end;

{ what is in an svg }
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

function ScrollBoxOf(Element: TElement): TLayoutBox;
var
  Box: TLayoutObject;
begin
  Box := LayoutObjectOf(Element);
  if (Box is TLayoutBox) and TLayoutBox(Box).IsScrollContainer then Result := TLayoutBox(Box) else Result := nil;
end;

function ScrollPositionOf(Node: TNode): TPointF;
var
  Position: TScrollPosition;
begin
  Position := TScrollPosition(Node.Parts['scroll']);
  if Position = nil then Result := Default(TPointF) else Result := TPointF.Create(Position.X, Position.Y);
end;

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

function ScrollNodeTo(Node: TNode; X, Y: Double): Boolean;
var
  Position: TScrollPosition;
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
  Inc(ScrollVersion);
  Result := True;
end;

end.
