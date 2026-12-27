{ blink.intersection_observer - tells scripts when an element comes into sight. Also what waits until it nearly does,
  such as pictures with loading=lazy. After core/intersection_observer of Blink, Chromium 150.0.7871.323, and
  core/html/media/lazy_load_media_observer.cc. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE.
  What is different here: all is measured again in every frame, for as long as something is observed. Whether something
  else covers an element is not looked at. Of what is turned only the box around it counts. }
unit blink.intersection_observer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  v8.objects, gfx.geometry, blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom;

type
  TObserverMargin = record
    Value: Double;
    IsPercent: Boolean;
  end;
  { top, right, bottom, left }
  TObserverMargins = array[0..3] of TObserverMargin;

  TIntersectionObserverEntry = class(TScriptWrappable)
  public
    Time: Double;
    { nil if the page may not know }
    RootBounds: TScriptWrappable;
    Bounds, Intersection: TScriptWrappable;
    IsIntersecting: Boolean;
    Ratio: Double;
    Target: TElement;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TObservedTarget = record
    Element: TElement;
    { which threshold it had reached. -1 before the first time }
    Reached: LongInt;
  end;

  TIntersectionObserver = class(TScriptWrappable)
  private
    FRealm: TRealm;
    FCallback: TTagged;
    FThresholds: array of Double;
    { of a script }
    FThresholdArray: TTagged;
    FTargets: array of TObservedTarget;
    FRecords: array of TIntersectionObserverEntry;
    FIsPosted: Boolean;
    procedure Deliver;
    procedure Step;
  public
    { nil: what can be seen of the page }
    Root: TNode;
    RootMargins, ScrollMargins: TObserverMargins;
    constructor Create(ARealm: TRealm; ACallback: TTagged);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TNearProcedure = procedure of object;

{ calls Method, of Element, once Element is nearly seen: not further away than Margin. Only one at a time }
procedure WatchLazily(Element: TElement; Method: TNearProcedure; Margin: Double = 1250);
procedure StopWatching(Element: TElement);

procedure RegisterIntersectionObservers;

implementation

uses
  Math, v8.js_objects, v8.roots, blink.dom_geometry, blink.dom_window, blink.element_geometry, blink.event_loop,
  blink.idl, blink.layout_object, blink.layout_result, blink.local_frame, blink.page_layout, blink.reflection,
  blink.css_value_keywords, blink.css_tokenizer, blink.css_unit_type;

type
  TWatched = record
    Element: TElement;
    Method: TNearProcedure;
    Margin: Double;
  end;

  { all of a window }
  TObservers = class(TScriptWrappable)
  public
    List: array of TIntersectionObserver;
    Watched: array of TWatched;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  PreviousAfterFrame: procedure(Window: TDOMWindow);

procedure TObservers.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(List) do
    Visitor.Trace(List[I]);
  for I := 0 to High(Watched) do
    Visitor.Trace(Watched[I].Element);
end;

function ObserversOf(Window: TDOMWindow): TObservers;
begin
  Result := TObservers(Window.Parts['intersections']);
  if Result = nil then
  begin
    Result := TObservers.Create;
    Window.Parts['intersections'] := Result;
  end;
end;

procedure TIntersectionObserverEntry.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(RootBounds);
  Visitor.Trace(Bounds);
  Visitor.Trace(Intersection);
  Visitor.Trace(Target);
end;

function TIntersectionObserverEntry.IdlInterface: LongInt;
begin
  Result := iIntersectionObserverEntry;
end;

constructor TIntersectionObserver.Create(ARealm: TRealm; ACallback: TTagged);
begin
  FRealm := ARealm;
  FCallback := ACallback;
  FThresholdArray := NullValue;
end;

procedure TIntersectionObserver.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FRealm);
  Visitor.TraceValue(FCallback);
  Visitor.TraceValue(FThresholdArray);
  Visitor.Trace(Root);
  for I := 0 to High(FTargets) do
    Visitor.Trace(FTargets[I].Element);
  for I := 0 to High(FRecords) do
    Visitor.Trace(FRecords[I]);
end;

function TIntersectionObserver.IdlInterface: LongInt;
begin
  Result := iIntersectionObserver;
end;

{ --- geometry --- }

{ False if they do not even touch }
function ClipTo(var Rect: TRectF; const Clip: TRectF): Boolean;
var
  Left, Top, Right, Bottom: Double;
begin
  Left := Max(Rect.X, Clip.X);
  Top := Max(Rect.Y, Clip.Y);
  Right := Min(Rect.X + Rect.Width, Clip.X + Clip.Width);
  Bottom := Min(Rect.Y + Rect.Height, Clip.Y + Clip.Height);
  Result := (Left <= Right) and (Top <= Bottom);
  if Result then
    Rect := TRectF.Create(Left, Top, Right - Left, Bottom - Top)
  else
    Rect := TRectF.Create(0, 0, 0, 0);
end;

function Widened(const R: TRectF; const Margins: TObserverMargins): TRectF;
var
  Sides: array[0..3] of Double;
  I: LongInt;
begin
  for I := 0 to 3 do
  begin
    Sides[I] := Margins[I].Value;
    if Margins[I].IsPercent then
      if Odd(I) then
        Sides[I] := Sides[I] * R.Width / 100
      else
        Sides[I] := Sides[I] * R.Height / 100;
  end;
  Result := TRectF.Create(R.X - Sides[3], R.Y - Sides[0], Max(R.Width + Sides[1] + Sides[3], 0),
    Max(R.Height + Sides[0] + Sides[2], 0));
end;

{ of a box, without its borders }
function InnerRect(Page: TPageLayout; Box: TLayoutObject; WithoutPadding: Boolean = False): TRectF;
var
  Fragment: TPhysicalBoxFragment;
  Index: LongInt;
begin
  Result := Page.BoundsOf(Box);
  Index := Page.FirstPiece(Box);
  if Index < 0 then
    Exit;
  Fragment := Page.Piece(Index).Fragment;
  if Fragment = nil then
    Exit;
  Result := TRectF.Create(Result.X + Fragment.Border.Left.ToFloat, Result.Y + Fragment.Border.Top.ToFloat,
    Result.Width - (Fragment.Border.Left + Fragment.Border.Right).ToFloat,
    Result.Height - (Fragment.Border.Top + Fragment.Border.Bottom).ToFloat);
  if WithoutPadding then
    Result := TRectF.Create(Result.X + Fragment.Padding.Left.ToFloat, Result.Y + Fragment.Padding.Top.ToFloat,
      Result.Width - (Fragment.Padding.Left + Fragment.Padding.Right).ToFloat,
      Result.Height - (Fragment.Padding.Top + Fragment.Padding.Bottom).ToFloat);
end;

type
  TSight = record
    { of the target, in its own window }
    Target, Intersection: TRectF;
    { in the window of the root }
    Root: TRectF;
    IsTouching: Boolean;
    { it is in a page of the same origin as the root }
    IsSameOrigin: Boolean;
  end;

{ what can be seen of Element }
function LookAt(Element: TElement; Root: TNode; const RootMargins, ScrollMargins: TObserverMargins): TSight;
var
  Page: TPageLayout;
  Box: TLayoutObject;
  Window: TDOMWindow;
  Owner: TElement;
  Rect, Inner: TRectF;
  { from the window that Rect is in to that of the target }
  X, Y: Double;
  IsSeen, IsRootFound: Boolean;

  function RootRect: TRectF;
  begin
    Result := TRectF.Create(0, 0, SizeOfWindow(Window).Width, SizeOfWindow(Window).Height);
  end;

begin
  Result := Default(TSight);
  Result.IsSameOrigin := True;
  if (Root <> nil) and (Root is TElement) then
  begin
    Page := LaidOut(Root);
    if Page <> nil then
      Box := LayoutObjectOf(TElement(Root))
    else
      Box := nil;
    if Box <> nil then
      if (Box is TLayoutBox) and Box.HasNonVisibleOverflow then
        Result.Root := InnerRect(Page, Box)
      else
        Result.Root := Page.BoundsOf(Box);
    Result.Root := Widened(Result.Root, RootMargins);
  end;
  Page := nil;
  if Element.IsConnected then
    Page := LaidOut(Element);
  if Page = nil then
    Exit;
  Window := WindowOf(Element);
  if (Root <> nil) and not (Root is TElement) then
    Result.Root := Widened(TRectF.Create(0, 0, SizeOfWindow(WindowOf(Root)).Width, SizeOfWindow(WindowOf(Root)).Height),
      RootMargins);
  if (Root = nil) and (Window.Frame <> nil) then
  begin
    { the outermost }
    Page := LaidOut(Element);
    while (Window.Frame <> nil) and (Window.Frame.Parent <> nil) do
      Window := Window.Frame.Parent.Window;
    Result.IsSameOrigin := Window.Origin = WindowOf(Element).Origin;
    if Result.IsSameOrigin then
      Result.Root := Widened(RootRect, RootMargins)
    else
      Result.Root := RootRect;
    Window := WindowOf(Element);
    Page := LaidOut(Element);
  end;
  Box := LayoutObjectOf(Element);
  if Box = nil then
    Exit;
  Rect := Page.BoundsOf(Box);
  Result.Target := Rect;
  X := 0;
  Y := 0;
  IsSeen := True;
  IsRootFound := False;
  while IsSeen and not IsRootFound do
  begin
    Box := Box.Container;
    while IsSeen and (Box <> nil) and not (Box is TLayoutView) do
    begin
      if (Root <> nil) and (Box.Node = Root) and not Box.IsPseudoElement then
      begin
        IsRootFound := True;
        IsSeen := ClipTo(Rect, Result.Root);
        Break;
      end;
      if (Box is TLayoutBox) and Box.HasNonVisibleOverflow then
      begin
        Inner := InnerRect(Page, Box);
        if TLayoutBox(Box).IsScrollContainer then
          Inner := Widened(Inner, ScrollMargins);
        IsSeen := ClipTo(Rect, Inner);
      end;
      Box := Box.Container;
    end;
    if not IsSeen or IsRootFound then
      Break;
    if (Root = Window.Document) or (Root = nil) and ((Window.Frame = nil) or (Window.Frame.Parent = nil)) then
    begin
      IsRootFound := True;
      IsSeen := ClipTo(Rect, Result.Root);
      Break;
    end;
    { out of the frame }
    if (Window.Frame = nil) or (Window.Frame.Parent = nil) then
      Break;
    IsSeen := ClipTo(Rect, Widened(RootRect, ScrollMargins));
    Owner := Window.Frame.Owner;
    Window := Window.Frame.Parent.Window;
    if Owner = nil then
      Break;
    Page := LaidOut(Owner);
    if Page = nil then
      Break;
    Box := LayoutObjectOf(Owner);
    if Box = nil then
      Break;
    Inner := InnerRect(Page, Box, True);
    Rect.X := Rect.X + Inner.X;
    Rect.Y := Rect.Y + Inner.Y;
    X := X + Inner.X;
    Y := Y + Inner.Y;
  end;
  Result.IsTouching := IsSeen and IsRootFound;
  if Result.IsTouching then
    Result.Intersection := TRectF.Create(Rect.X - X, Rect.Y - Y, Rect.Width, Rect.Height);
end;

{ --- in every frame --- }

procedure TIntersectionObserver.Step;
var
  I, Reached: LongInt;
  Sight: TSight;
  Ratio: Double;
  E: TIntersectionObserverEntry;
begin
  for I := 0 to High(FTargets) do
  begin
    Sight := LookAt(FTargets[I].Element, Root, RootMargins, ScrollMargins);
    Reached := 0;
    Ratio := 0;
    if Sight.IsTouching then
    begin
      Ratio := 1;
      if (Sight.Target.Width > 0) and (Sight.Target.Height > 0) then
        Ratio := Min(Sight.Intersection.Width * Sight.Intersection.Height / Sight.Target.Width / Sight.Target.Height,
          1);
      while (Reached < Length(FThresholds)) and (FThresholds[Reached] <= Ratio) do
        Inc(Reached);
    end;
    if Reached = FTargets[I].Reached then
      Continue;
    FTargets[I].Reached := Reached;
    E := TIntersectionObserverEntry.Create;
    E.Target := FTargets[I].Element;
    E.Time := WindowOfRealm(FRealm).Now;
    E.Bounds := TDOMRect.Create(Sight.Target);
    E.IsIntersecting := Reached > 0;
    if E.IsIntersecting then
      E.Ratio := Ratio
    else
      Sight.Intersection := TRectF.Create(0, 0, 0, 0);
    E.Intersection := TDOMRect.Create(Sight.Intersection);
    if Sight.IsSameOrigin then
      E.RootBounds := TDOMRect.Create(Sight.Root);
    Insert(E, FRecords, Length(FRecords));
    if not FIsPosted then
    begin
      FIsPosted := True;
      PostMethod(Self, Deliver);
    end;
  end;
end;

function EntriesOf(Observer: TIntersectionObserver): TTagged;
var
  Objects: array of TScriptWrappable;
  I: LongInt;
begin
  SetLength(Objects, Length(Observer.FRecords));
  for I := 0 to High(Objects) do
    Objects[I] := Observer.FRecords[I];
  Result := ArrayOfObjects(Observer.FRealm, Objects);
  Observer.FRecords := nil;
end;

procedure TIntersectionObserver.Deliver;
var
  List, This: TTagged;
begin
  FIsPosted := False;
  if (FRecords = nil) or (WindowOfRealm(FRealm) = nil) or not WindowOfRealm(FRealm).IsShown then
    Exit;
  List := EntriesOf(Self);
  This := FRealm.Wrap(Self);
  CallAndReport(FRealm, FCallback, This, [List, This]);
end;

procedure StepWatched(Observers: TObservers);
var
  I: LongInt;
  Margins: TObserverMargins;
  None: TObserverMargins;
  Sight: TSight;
  Near: array of TWatched;
begin
  Near := nil;
  None := Default(TObserverMargins);
  for I := High(Observers.Watched) downto 0 do
  begin
    Margins := Default(TObserverMargins);
    Margins[0].Value := Observers.Watched[I].Margin;
    Margins[2].Value := Margins[0].Value;
    Margins[1].Value := Margins[0].Value / 2;
    Margins[3].Value := Margins[1].Value;
    Sight := LookAt(Observers.Watched[I].Element, nil, Margins, Margins);
    if not Sight.IsTouching then
      Continue;
    Insert(Observers.Watched[I], Near, 0);
    Delete(Observers.Watched, I, 1);
  end;
  for I := 0 to High(Near) do
    Near[I].Method();
end;

procedure StepObservers(Window: TDOMWindow);
var
  Observers: TObservers;
  Observer: TIntersectionObserver;
begin
  if Assigned(PreviousAfterFrame) then
    PreviousAfterFrame(Window);
  Observers := TObservers(Window.Parts['intersections']);
  if (Observers = nil) or not Window.IsShown then
    Exit;
  for Observer in Observers.List do
    Observer.Step;
  if Observers.Watched <> nil then
    StepWatched(Observers);
  if (Observers.List <> nil) or (Observers.Watched <> nil) then
    RequestFrame(Window);
end;

procedure WatchLazily(Element: TElement; Method: TNearProcedure; Margin: Double);
var
  W: TWatched;
  Window: TDOMWindow;
begin
  Window := WindowOf(Element);
  if Window = nil then
    Exit;
  StopWatching(Element);
  W.Element := Element;
  W.Method := Method;
  W.Margin := Margin;
  Insert(W, ObserversOf(Window).Watched, Length(ObserversOf(Window).Watched));
  RequestFrame(Window);
end;

procedure StopWatching(Element: TElement);
var
  Observers: TObservers;
  I: LongInt;
begin
  if WindowOf(Element) = nil then
    Exit;
  Observers := TObservers(WindowOf(Element).Parts['intersections']);
  if Observers <> nil then
    for I := High(Observers.Watched) downto 0 do
      if Observers.Watched[I].Element = Element then
        Delete(Observers.Watched, I, 1);
end;

{ --- for scripts --- }

{ False if it threw }
function ParseMargins(C: TCall; const Text, Name: UnicodeString; out Margins: TObserverMargins): Boolean;
var
  Stream: TCSSParserTokenStream;
  Token: PCSSParserToken;
  Count: LongInt;
begin
  Result := False;
  Margins := Default(TObserverMargins);
  Count := 0;
  Stream.Init(Text);
  Stream.ConsumeWhitespace;
  while not Stream.AtEnd do
  begin
    if Count = 4 then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'Extra text found at the end of ' + Name + 'Margin.');
      Exit;
    end;
    Token := Stream.Peek;
    if Token.GetType = kPercentageToken then
    begin
      Margins[Count].Value := Token.NumericValue;
      Margins[Count].IsPercent := True;
    end
    else if (Token.GetType = kDimensionToken) and (Token.GetUnitType = TUnitType.kPixels) then
      Margins[Count].Value := Floor(Token.NumericValue)
    else
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, Name + 'Margin must be specified in pixels or percent.');
      Exit;
    end;
    Inc(Count);
    Stream.ConsumeIncludingWhitespace;
  end;
  if Count = 1 then
    Margins[1] := Margins[0];
  if (Count > 0) and (Count < 3) then
    Margins[2] := Margins[0];
  if (Count > 0) and (Count < 4) then
    Margins[3] := Margins[1];
  Result := True;
end;

procedure NewObserver(C: TCall);
var
  O: TIntersectionObserver;
  Options, P: PIdlValue;
  I, J: LongInt;
  Value: Double;
begin
  O := TIntersectionObserver.Create(C.Realm, C.Value(0));
  SetLength(O.FThresholds, 1);
  O.FThresholds[0] := 0;
  if C.Has(1) then
  begin
    Options := C.Args[1];
    O.Root := TNode(Options.FieldObj('root'));
    if not ParseMargins(C, Options.FieldText('rootMargin'), 'root', O.RootMargins)
      or not ParseMargins(C, Options.FieldText('scrollMargin'), 'scroll', O.ScrollMargins) then
      Exit;
    P := Options.Field('threshold');
    if P <> nil then
      if P.Kind = TIdlKind.kSequence then
      begin
        if Length(P.Items) > 0 then
        begin
          SetLength(O.FThresholds, Length(P.Items));
          for I := 0 to High(P.Items) do
            O.FThresholds[I] := P.Items[I].Number;
        end;
      end
      else
        O.FThresholds[0] := P.Number;
    for I := 0 to High(O.FThresholds) do
      if IsNan(O.FThresholds[I]) or (O.FThresholds[I] < 0) or (O.FThresholds[I] > 1) then
      begin
        C.ThrowRange('Threshold values must be numbers between 0 and 1');
        Exit;
      end;
    for I := 1 to High(O.FThresholds) do
    begin
      Value := O.FThresholds[I];
      J := I;
      while (J > 0) and (O.FThresholds[J - 1] > Value) do
      begin
        O.FThresholds[J] := O.FThresholds[J - 1];
        Dec(J);
      end;
      O.FThresholds[J] := Value;
    end;
  end;
  C.Return(O);
end;

function This(C: TCall): TIntersectionObserver; inline;
begin
  Result := TIntersectionObserver(C.This);
end;

procedure Observe(C: TCall);
var
  T: TObservedTarget;
  Observers: TObservers;
  O: TIntersectionObserver;
  Window: TDOMWindow;
begin
  Window := WindowOfRealm(This(C).FRealm);
  if Window = nil then
    Exit;
  for T in This(C).FTargets do
    if T.Element = TElement(C.Obj(0)) then
      Exit;
  T.Element := TElement(C.Obj(0));
  T.Reached := -1;
  Insert(T, This(C).FTargets, Length(This(C).FTargets));
  Observers := ObserversOf(Window);
  RequestFrame(Window);
  for O in Observers.List do
    if O = This(C) then
      Exit;
  Insert(This(C), Observers.List, Length(Observers.List));
end;

procedure Forget(O: TIntersectionObserver);
var
  Observers: TObservers;
  I: LongInt;
begin
  if WindowOfRealm(O.FRealm) = nil then
    Exit;
  Observers := ObserversOf(WindowOfRealm(O.FRealm));
  for I := High(Observers.List) downto 0 do
    if Observers.List[I] = O then
      Delete(Observers.List, I, 1);
end;

procedure Unobserve(C: TCall);
var
  I: LongInt;
begin
  for I := High(This(C).FTargets) downto 0 do
    if This(C).FTargets[I].Element = TElement(C.Obj(0)) then
      Delete(This(C).FTargets, I, 1);
  if This(C).FTargets = nil then
    Forget(This(C));
end;

procedure Disconnect(C: TCall);
begin
  This(C).FTargets := nil;
  This(C).FRecords := nil;
  Forget(This(C));
end;

procedure TakeRecords(C: TCall); begin C.ReturnValue(EntriesOf(This(C))); end;
procedure GetRoot(C: TCall); begin C.Return(This(C).Root); end;

function MarginText(const Margins: TObserverMargins): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to 3 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + NumberText(Margins[I].Value);
    if Margins[I].IsPercent then
      Result := Result + '%'
    else
      Result := Result + 'px';
  end;
end;

procedure GetRootMargin(C: TCall); begin C.ReturnText(MarginText(This(C).RootMargins)); end;
procedure GetScrollMargin(C: TCall); begin C.ReturnText(MarginText(This(C).ScrollMargins)); end;

procedure GetThresholds(C: TCall);
var
  Values: array of TTagged;
  I: LongInt;
begin
  if This(C).FThresholdArray = NullValue then
  begin
    This(C).FThresholdArray := NewArray([]);
    for I := 0 to High(This(C).FThresholds) do
      ArrayPush(This(C).FThresholdArray, NewNumber(This(C).FThresholds[I]));
  end;
  C.ReturnValue(This(C).FThresholdArray);
end;

function Entry(C: TCall): TIntersectionObserverEntry; inline;
begin
  Result := TIntersectionObserverEntry(C.This);
end;

procedure GetTime(C: TCall); begin C.ReturnNumber(Entry(C).Time); end;
procedure GetRootBounds(C: TCall); begin C.Return(Entry(C).RootBounds); end;
procedure GetBounds(C: TCall); begin C.Return(Entry(C).Bounds); end;
procedure GetIntersection(C: TCall); begin C.Return(Entry(C).Intersection); end;
procedure GetIsIntersecting(C: TCall); begin C.ReturnFlag(Entry(C).IsIntersecting); end;
procedure GetIsVisible(C: TCall); begin C.ReturnFlag(False); end;
procedure GetRatio(C: TCall); begin C.ReturnNumber(Entry(C).Ratio); end;
procedure GetTarget(C: TCall); begin C.Return(Entry(C).Target); end;
procedure GetDelay(C: TCall); begin C.ReturnNumber(0); end;

procedure RegisterIntersectionObservers;
begin
  PreviousAfterFrame := AfterFrame;
  AfterFrame := StepObservers;
  Method(IntersectionObserver_constructor, NewObserver);
  Method(IntersectionObserver_observe, Observe);
  Method(IntersectionObserver_unobserve, Unobserve);
  Method(IntersectionObserver_disconnect, Disconnect);
  Method(IntersectionObserver_takeRecords, TakeRecords);
  Getter(IntersectionObserver_root, GetRoot);
  Getter(IntersectionObserver_rootMargin, GetRootMargin);
  Getter(IntersectionObserver_scrollMargin, GetScrollMargin);
  Getter(IntersectionObserver_thresholds, GetThresholds);
  Getter(IntersectionObserver_delay, GetDelay);
  Getter(IntersectionObserver_trackVisibility, GetIsVisible);
  Getter(IntersectionObserverEntry_time, GetTime);
  Getter(IntersectionObserverEntry_rootBounds, GetRootBounds);
  Getter(IntersectionObserverEntry_boundingClientRect, GetBounds);
  Getter(IntersectionObserverEntry_intersectionRect, GetIntersection);
  Getter(IntersectionObserverEntry_isIntersecting, GetIsIntersecting);
  Getter(IntersectionObserverEntry_isVisible, GetIsVisible);
  Getter(IntersectionObserverEntry_intersectionRatio, GetRatio);
  Getter(IntersectionObserverEntry_target, GetTarget);
end;

end.
