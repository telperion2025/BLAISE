{ blink.html_media_element - films and sounds, as scripts find them. After core/html/media/html_media_element.*,
  html_video_element.*, html_audio_element.*, media_error.h, media_fragment_uri_parser.* and core/html/time_ranges.* of
  Blink, Chromium 150.0.7871.323. Copyright (C) 2007-2016 Apple Inc., 2012 Google Inc., 2011 Google Inc. Pascal version
  copyright (c) 2026 telperion2025. See licences/blink-apple.txt.
  What is different here: nothing is heard or seen. A file says how long it is and how large its pictures are, and then
  a clock runs. All of a file is there at once. Playing is always allowed. There are no streams of media, nothing is
  shown on other devices, and nothing is encrypted. }
unit blink.html_media_element;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  url.gurl, media.file_info, blink.heap, blink.atomic_string, blink.qualified_name, blink.script_wrappable,
  blink.v8_binding, blink.dom, blink.html_elements, blink.event, blink.event_loop, blink.local_frame,
  blink.text_track;

type
  { as scripts see them }
  TNetworkState = (kEmpty, kIdle, kLoading, kNoSource);
  TReadyState = (kHaveNothing, kHaveMetadata, kHaveCurrentData, kHaveFutureData, kHaveEnoughData);

  TTimeRange = record
    Start, Stop: Double;
  end;

  TTimeRanges = class(TScriptWrappable)
  public
    { in their order. They do not touch }
    Items: array of TTimeRange;
    function IdlInterface: LongInt; override;
    procedure Add(Start, Stop: Double);
  end;

  TMediaError = class(TScriptWrappable)
  public
    Code: LongInt;
    Message: UnicodeString;
    constructor Create(ACode: LongInt; const AMessage: UnicodeString);
    function IdlInterface: LongInt; override;
  end;

  TValueHolders = array of TValueHolder;

  THTMLMediaElement = class(TMediaHost)
  private
    FNetworkState: TNetworkState;
    FReadyState: TReadyState;
    FError: TMediaError;
    FCurrentSrc: TGURL;
    { a <source> is what is loaded }
    FIsFromSource: Boolean;
    { the one that is loaded, and the node from which on the next is looked for }
    FCurrentSource: TElement;
    FNextNode: TNode;
    { it looks for something to load, or waits for a <source> }
    FIsWaitingForSource: Boolean;
    FIsLoadPosted, FLoadsTracks, FLoadsResource: Boolean;
    { the file is there; nothing else plays }
    FHasPlayer: Boolean;
    FInfo: TMediaFileInfo;
    { nobody may know what is wrong with it }
    FIsOpaque: Boolean;
    { it is loaded only when somebody plays it }
    FIsDeferred, FIgnoresPreloadNone: Boolean;
    { loading=lazy, and it is far away; or it was }
    FIsLazy, FWasLazy: Boolean;
    { count what was begun, so that old tasks and events are known }
    FLoadRun, FEventRun, FEndRun, FTimerRun: LongInt;
    { the window that waits for it }
    FBlocked: TDOMWindow;
    FIsPaused, FIsPlaying, FIsSeeking, FShowsPoster, FHasFiredLoadedData, FCanAutoplay: Boolean;
    FVolume, FRate, FDefaultRate: Double;
    FIsMuted, FKeepsPitch: Boolean;
    FDuration: Double;
    { where it is, and since when it moves on from there. FMovedAt 0: it stands }
    FPosition: Double;
    FMovedAt: Int64;
    { what scripts are told, and in which task }
    FOfficialPosition: Double;
    FOfficialTask: Int64;
    FDefaultStart, FLastSeekTime, FLastTimeUpdate, FFragmentEnd: Double;
    FPlayed: TTimeRanges;
    FPlayPromises, FResolving, FRejecting: TValueHolders;
    FIsNotSupported: Boolean;
    FRejectReason: UnicodeString;
    { they were there when the search for a file began }
    FWaitedTracks: array of TTextTrack;
    FTracksAreReady: Boolean;

    procedure Schedule(const EventType: UnicodeString);
    procedure SetBlocks(Value: Boolean);
    procedure InvokeLoad;
    procedure SelectResource;
    procedure PostLoadTimer;
    procedure LoadTimer;
    procedure LoadInternal;
    procedure NoteTracks;
    function FindNextSource(out Url: TGURL): Boolean;
    procedure LoadNextSource;
    procedure WaitForSource;
    procedure LoadResource(const Url: TGURL; HasType: Boolean);
    procedure DeferredTimer;
    procedure StartPlayer;
    procedure ClearPlayer;
    procedure LoadingFailed(const Message: UnicodeString);
    procedure NoneSupported(const Message: UnicodeString);
    procedure Arrived(HasFailed: Boolean);
    procedure SetReadyState(State: TReadyState);
    procedure LoadingEnds;
    function TextTracksAreReady: Boolean;
    { of the player }
    function Position: Double;
    function IsAtEnd: Boolean;
    procedure UpdateClock;
    { of the element }
    function OfficialPosition: Double;
    procedure SetOfficialPosition(Value: Double);
    procedure Seek(Time: Double);
    procedure FinishSeek;
    procedure TimeChanged;
    function EndedPlayback(IgnoresLoop: Boolean): Boolean;
    function IsPotentiallyPlaying: Boolean;
    procedure UpdatePlayState;
    procedure PostTimeUpdates;
    procedure ScheduleTimeUpdate(IsPeriodic: Boolean);
    procedure PauseBecause(const Reason: UnicodeString);
    procedure PlayInternal;
    procedure ScheduleResolve;
    procedure ScheduleReject(const Reason: UnicodeString; IsNotSupported: Boolean = False);
    procedure ResolvePromises;
    procedure RejectPromises;
    procedure RejectAll(var Promises: TValueHolders; IsNotSupported: Boolean; const Reason: UnicodeString);
    procedure NotifyPlaying;
    procedure CheckRemoved;
    procedure LazyBegins;
  protected
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure DidMoveToNewDocument(OldDocument: TDocument); override;
  public
    constructor Create(const Name: TQualifiedName; ADocument: TDocument); override;
    procedure Trace(Visitor: TVisitor); override;
    procedure CopyStateTo(Copy: TNode); override;
    procedure FinishParsingChildren; override;

    function CurrentTime: Double; override;
    function LastSeekTime: Double; override;
    function PlaybackRate: Double; override;
    function IsPaused: Boolean; override;
    function HasMetadata: Boolean; override;
    function ShowsPoster: Boolean; override;
    procedure Pause; override;
    procedure TrackModeChanged(Track: TTextTrack); override;
    procedure TrackStateChanged(Track: TTextTrack); override;
    procedure ScheduleEvent(const EventType: UnicodeString; Target: TEventTarget = nil); override;

    procedure SourceAdded(Source: TElement);
    procedure SourceRemoved(Source: TElement);
    { False: it cannot be played, and Error says why }
    function Play: Boolean;
    function HasEnded: Boolean;
    function IsMuted: Boolean;
    function IsVideo: Boolean;
    property Info: TMediaFileInfo read FInfo;
    property NetworkState: TNetworkState read FNetworkState;
    property ReadyState: TReadyState read FReadyState;
    property IsSeeking: Boolean read FIsSeeking;
  end;

procedure RegisterMediaElements;

implementation

uses
  Math, SysUtils, base.strings.string_view, url.url_canon, url.url_util, v8.objects, v8.promise, v8.roots,
    media.mime_util, blink.fetcher,
  blink.html_image_element, blink.html_parser_idioms, blink.html_track_element, blink.idl, blink.intersection_observer,
  blink.layout_tree_builder,
  blink.media_controls, blink.media_query_parser, blink.media_resource, blink.names, blink.node_list,
  blink.page_layout, blink.reflection, blink.selector_checker, blink.css_selector, blink.string_functions,
  blink.style_engine;

type
  { an event of an element, or something that happens to it }
  TMediaTask = class(TTask)
  public
    Element: THTMLMediaElement;
    Target: TEventTarget;
    EventType: UnicodeString;
    Run_: LongInt;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  TMediaStep = (
    { the file is there, or it is not }
    kArrived, kFailed,
    { it can be played }
    kReady,
    { nothing more comes }
    kAllLoaded,
    { it has found the place }
    kSought,
    { it has come to its end }
    kAtEnd,
    { a quarter of a second is over }
    kQuarter);

  TStepTask = class(TTask)
  public
    Element: THTMLMediaElement;
    Step: TMediaStep;
    Run_: LongInt;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

const
  kMostRate = 16;
  kLeastRate = 0.0625;
  kQuarterOfASecond = 250;

{ --- what lies between two times --- }

function TTimeRanges.IdlInterface: LongInt;
begin
  Result := iTimeRanges;
end;

procedure TTimeRanges.Add(Start, Stop: Double);
var
  First, Last: LongInt;
  R: TTimeRange;
begin
  First := 0;
  while (First < Length(Items)) and (Items[First].Stop < Start) do
    Inc(First);
  Last := First;
  while (Last < Length(Items)) and (Items[Last].Start <= Stop) do
  begin
    Start := Min(Start, Items[Last].Start);
    Stop := Max(Stop, Items[Last].Stop);
    Inc(Last);
  end;
  Delete(Items, First, Last - First);
  R.Start := Start;
  R.Stop := Stop;
  Insert(R, Items, First);
end;

constructor TMediaError.Create(ACode: LongInt; const AMessage: UnicodeString);
begin
  Code := ACode;
  Message := AMessage;
end;

function TMediaError.IdlInterface: LongInt;
begin
  Result := iMediaError;
end;

{ --- tasks --- }

procedure TMediaTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
  Visitor.Trace(Target);
end;

function IsLive(Element: THTMLMediaElement): Boolean;
var
  W: TDOMWindow;
begin
  W := WindowOf(Element);
  Result := (W <> nil) and W.IsShown;
end;

procedure TMediaTask.Run;
begin
  if (Element.FEventRun <> Run_) or not IsLive(Element) then
    Exit;
  if (Target is TTextTrackCue) and (TTextTrackCue(Target).Track <> nil)
    and (TTextTrackCue(Target).Track.Mode = TTextTrackMode.kDisabled) then
    Exit;
  Target.Fire(EventType, False, not (Target is TTextTrackCue));
end;

procedure TStepTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

procedure TStepTask.Run;
begin
  if not IsLive(Element) then
  begin
    Element.SetBlocks(False);
    Exit;
  end;
  case Step of
    TMediaStep.kAtEnd:
      if Run_ = Element.FEndRun then
      begin
        { this was planned for the very end. Counted in microseconds it can still seem to be a tiny bit before it, and
          then the end would never come }
        Element.FPosition := Element.FInfo.Duration;
        Element.FMovedAt := 0;
        Element.UpdateClock;
        Element.TimeChanged;
      end;
    TMediaStep.kQuarter:
      if (Run_ = Element.FTimerRun) and Element.FIsPlaying then
      begin
        if not IsNan(Element.FFragmentEnd) and (Element.CurrentTime >= Element.FFragmentEnd)
          and (Element.FRate >= 0) then
        begin
          Element.FFragmentEnd := NaN;
          if not Element.FIsPaused then
            Element.PauseBecause(' by end of playback');
        end;
        if not Element.FIsSeeking then
          Element.ScheduleTimeUpdate(True);
        if Element.FIsPlaying and (Run_ = Element.FTimerRun) then
          PostTask(Self, kQuarterOfASecond);
      end;
  else
    if Run_ <> Element.FLoadRun then
      Exit;
    case Step of
      TMediaStep.kArrived: Element.Arrived(False);
      TMediaStep.kFailed: Element.Arrived(True);
      TMediaStep.kReady: Element.SetReadyState(TReadyState.kHaveEnoughData);
      TMediaStep.kAllLoaded: Element.LoadingEnds;
      TMediaStep.kSought:
        { also of an older seek: then the last one is over too }
        if Element.FIsSeeking then
        begin
          Element.SetReadyState(TReadyState.kHaveEnoughData);
          Element.UpdateClock;
        end;
    end;
  end;
end;

procedure PostStep(Element: THTMLMediaElement; Step: TMediaStep; Run: LongInt; Delay: Double = 0);
var
  Task: TStepTask;
begin
  Task := TStepTask.Create;
  Task.Element := Element;
  Task.Step := Step;
  Task.Run_ := Run;
  PostTask(Task, Delay);
end;

{ --- the element --- }

constructor THTMLMediaElement.Create(const Name: TQualifiedName; ADocument: TDocument);
begin
  inherited Create(Name, ADocument);
  FIsPaused := True;
  FShowsPoster := True;
  FVolume := 1;
  FRate := 1;
  FDefaultRate := 1;
  FKeepsPitch := True;
  FDuration := NaN;
  FFragmentEnd := NaN;
  FLastTimeUpdate := NaN;
  FOfficialTask := -1;
  FTracksAreReady := True;
  FCanAutoplay := True;
end;

procedure THTMLMediaElement.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FError);
  Visitor.Trace(FCurrentSource);
  Visitor.Trace(FNextNode);
  Visitor.Trace(FBlocked);
  Visitor.Trace(FPlayed);
  for I := 0 to High(FPlayPromises) do
    Visitor.Trace(FPlayPromises[I]);
  for I := 0 to High(FResolving) do
    Visitor.Trace(FResolving[I]);
  for I := 0 to High(FRejecting) do
    Visitor.Trace(FRejecting[I]);
  for I := 0 to High(FWaitedTracks) do
    Visitor.Trace(FWaitedTracks[I]);
end;

function THTMLMediaElement.IsVideo: Boolean;
begin
  Result := HTMLTag = kVideoTag;
end;

procedure THTMLMediaElement.CopyStateTo(Copy: TNode);
begin
  inherited CopyStateTo(Copy);
  if HasAttribute(kMutedAttr) and (Copy is THTMLMediaElement) then
    THTMLMediaElement(Copy).FIsMuted := True;
end;

procedure THTMLMediaElement.ScheduleEvent(const EventType: UnicodeString; Target: TEventTarget);
var
  Task: TMediaTask;
begin
  Task := TMediaTask.Create;
  Task.Element := Self;
  Task.Target := Target;
  if Target = nil then
    Task.Target := Self;
  Task.EventType := EventType;
  Task.Run_ := FEventRun;
  PostTask(Task);
end;

procedure THTMLMediaElement.Schedule(const EventType: UnicodeString);
begin
  ScheduleEvent(EventType);
end;

procedure THTMLMediaElement.SetBlocks(Value: Boolean);
begin
  if Value = (FBlocked <> nil) then
    Exit;
  if Value then
  begin
    FBlocked := WindowOf(Self);
    if FBlocked <> nil then
      FBlocked.AddBlocker;
  end
  else
  begin
    FBlocked.RemoveBlocker;
    FBlocked := nil;
  end;
end;

{ --- finding a file --- }

procedure THTMLMediaElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Name = kSrcAttr then
  begin
    if not IsNull then
    begin
      FIgnoresPreloadNone := False;
      InvokeLoad;
    end;
  end
  else if (Name = kPreloadAttr) or (Name = kAutoplayAttr) then
  begin
    if FIsDeferred and (PreloadOf(Self) <> TMediaPreload.kNone) then
      StartPlayer;
  end
  else if Name = kMutedAttr then
  begin
    { afterwards only scripts turn it down }
    if GetFlag(kCreatedByParserFlag) and (ParentNode = nil) and not IsNull then
      FIsMuted := True;
  end
  else if Name = kLoadingAttr then
    if FIsLazy and not EqualIgnoringAsciiCase(Value.Text, 'lazy') then
      LazyBegins;
end;

procedure THTMLMediaElement.FinishParsingChildren;
begin
  inherited FinishParsingChildren;
  SelectTextTracks;
  NoteTracks;
  if FHasPlayer and (FWaitedTracks = nil) then
    SetReadyState(FReadyState);
end;

procedure THTMLMediaElement.InsertedInto(InsertionPoint: TContainerNode);
begin
  inherited InsertedInto(InsertionPoint);
  if not InsertionPoint.IsConnected then
    Exit;
  if FIsLazy then
    WatchLazily(Self, LazyBegins)
  else if (GetAttribute(kSrcAttr).Text <> '') and (FNetworkState = TNetworkState.kEmpty) then
  begin
    FIgnoresPreloadNone := False;
    InvokeLoad;
  end;
end;

procedure THTMLMediaElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if InsertionPoint.IsConnected then
    PostMethod(Self, CheckRemoved);
end;

procedure THTMLMediaElement.CheckRemoved;
begin
  if IsConnected then
    Exit;
  FCanAutoplay := False;
  if not FIsPaused then
    PauseBecause(' because the media was removed from the document');
end;

procedure THTMLMediaElement.DidMoveToNewDocument(OldDocument: TDocument);
begin
  inherited DidMoveToNewDocument(OldDocument);
  if FBlocked <> nil then
  begin
    SetBlocks(False);
    SetBlocks(True);
  end;
end;

procedure THTMLMediaElement.InvokeLoad;
var
  OldPosition: Double;
begin
  OldPosition := CurrentTime;
  Inc(FLoadRun);
  FLoadsResource := False;
  FIsDeferred := False;
  FIsLazy := False;
  FWasLazy := False;
  FHasFiredLoadedData := False;
  FIsWaitingForSource := True;
  FIsFromSource := False;
  FCurrentSource := nil;
  ResolvePromises;
  RejectPromises;
  { events that were to come do not come any more }
  Inc(FEventRun);
  if FNetworkState in [TNetworkState.kLoading, TNetworkState.kIdle] then
    Schedule('abort');
  ClearPlayer;
  if FNetworkState <> TNetworkState.kEmpty then
  begin
    Schedule('emptied');
    FNetworkState := TNetworkState.kEmpty;
    FReadyState := TReadyState.kHaveNothing;
    if not FIsPaused then
    begin
      FIsPaused := True;
      UpdatePlayState;
      RejectAll(FPlayPromises, False, ' by a new load request');
    end;
    FIsSeeking := False;
    SetOfficialPosition(0);
    if OldPosition <> 0 then
      ScheduleTimeUpdate(False);
    Timeline.Reset;
  end;
  if FRate <> FDefaultRate then
  begin
    FRate := FDefaultRate;
    Schedule('ratechange');
  end;
  FError := nil;
  FCanAutoplay := True;
  SelectResource;
end;

procedure THTMLMediaElement.SelectResource;
begin
  FNetworkState := TNetworkState.kNoSource;
  FShowsPoster := True;
  FPlayed := TTimeRanges.Create;
  FLastSeekTime := 0;
  FDuration := NaN;
  FWaitedTracks := nil;
  SetBlocks(True);
  FLoadsResource := True;
  PostLoadTimer;
end;

procedure THTMLMediaElement.PostLoadTimer;
begin
  if FIsLoadPosted then
    Exit;
  FIsLoadPosted := True;
  PostMethod(Self, LoadTimer);
end;

procedure THTMLMediaElement.LoadTimer;
var
  LoadsResource, LoadsTracks: Boolean;
begin
  FIsLoadPosted := False;
  LoadsTracks := FLoadsTracks;
  LoadsResource := FLoadsResource;
  FLoadsTracks := False;
  FLoadsResource := False;
  if (WindowOf(Self) <> nil) and not WindowOf(Self).IsShown then
  begin
    SetBlocks(False);
    Exit;
  end;
  if LoadsTracks then
    SelectTextTracks;
  if LoadsResource then
    if FIsFromSource then
      LoadNextSource
    else
      LoadInternal;
end;

procedure THTMLMediaElement.NoteTracks;
var
  Track, Other: TTextTrack;
  IsKnown: Boolean;
begin
  if KnownTextTracks = nil then
    Exit;
  for Track in KnownTextTracks.Items do
  begin
    if (Track.Mode = TTextTrackMode.kDisabled)
      or not (Track.State in [TTextTrackState.kLoading, TTextTrackState.kNotLoaded]) then
      Continue;
    IsKnown := False;
    for Other in FWaitedTracks do
      if Other = Track then
        IsKnown := True;
    if not IsKnown then
    begin
      SetLength(FWaitedTracks, Length(FWaitedTracks) + 1);
      FWaitedTracks[High(FWaitedTracks)] := Track;
    end;
  end;
end;

function IsSource(Node: TNode): Boolean; inline;
begin
  Result := (Node is TElement) and (TElement(Node).HTMLTag = kSourceTag);
end;

procedure THTMLMediaElement.LoadInternal;
var
  Node: TNode;
  Text: UnicodeString;
  Url: TGURL;
begin
  if GetFlag(kIsFinishedParsingChildrenFlag) then
    NoteTracks;
  Node := nil;
  if not HasAttribute(kSrcAttr) then
  begin
    Node := FirstChild;
    while (Node <> nil) and not IsSource(Node) do
      Node := Node.NextSibling;
    if Node = nil then
    begin
      FIsWaitingForSource := True;
      SetBlocks(False);
      FNetworkState := TNetworkState.kEmpty;
      Exit;
    end;
    FNextNode := Node;
    FCurrentSource := nil;
  end;
  if not FWasLazy and EqualIgnoringAsciiCase(GetAttribute(kLoadingAttr).Text, 'lazy') and (WindowOf(Self) <> nil) then
  begin
    FIsLazy := True;
    if IsConnected then
      WatchLazily(Self, LazyBegins);
    FNetworkState := TNetworkState.kIdle;
    SetBlocks(False);
    Exit;
  end;
  FNetworkState := TNetworkState.kLoading;
  Schedule('loadstart');
  if Node <> nil then
  begin
    LoadNextSource;
    Exit;
  end;
  FIsWaitingForSource := False;
  Text := GetAttribute(kSrcAttr).Text;
  if Text = '' then
  begin
    LoadingFailed('MEDIA_ELEMENT_ERROR: Empty src attribute');
    Exit;
  end;
  Url := CompleteUrl(GetDocument, Text);
  if not Url.IsValid then
    LoadingFailed('MEDIA_ELEMENT_ERROR: Media load rejected by URL safety check')
  else
    LoadResource(Url, False);
end;

procedure THTMLMediaElement.LazyBegins;
begin
  if not FIsLazy then
    Exit;
  FIsLazy := False;
  FWasLazy := True;
  FLoadsResource := True;
  PostLoadTimer;
end;

function SupportOfType(const Text: UnicodeString): TMediaSupport;
var
  Raw, Codecs: RawByteString;
begin
  Raw := UTF8Encode(Text);
  Codecs := MimeParameter(Raw, 'codecs');
  Result := MediaSupportOf(MimeTypeOf(Raw), Codecs <> '', Codecs);
end;

{ the next <source> that could be played. Each before it gets an error }
function THTMLMediaElement.FindNextSource(out Url: TGURL): Boolean;
var
  Node: TNode;
  Text: UnicodeString;
  Kind: UnicodeString;
begin
  Url := Default(TGURL);
  Node := FNextNode;
  FCurrentSource := nil;
  FNextNode := nil;
  while Node <> nil do
  begin
    if IsSource(Node) then
    begin
      Text := TElement(Node).GetAttribute(kSrcAttr).Text;
      Kind := TElement(Node).GetAttribute(kTypeAttr).Text;
      if Text <> '' then
        Url := CompleteUrl(GetDocument, Text);
      if (Text <> '') and Url.IsValid and (Kind = '') and Url.SchemeIs('data') then
      begin
        Kind := UnicodeString(Url.Spec);
        Kind := Copy(Kind, 6, Max(Pos(',', Kind) - 6, 0));
        if Pos(';base64', Kind) > 0 then
          Kind := Copy(Kind, 1, Pos(';base64', Kind) - 1);
      end;
      if (Text <> '') and Url.IsValid
        and ((Kind = '') or (SupportOfType(Kind) <> TMediaSupport.kNo))
        and (not TElement(Node).HasAttribute(kMediaAttr) or LayoutOfWindow(WindowOf(Self)).Engine.Medium.Eval(
          TMediaQueryParser.ParseMediaQuerySet(TElement(Node).GetAttribute(kMediaAttr).Text))) then
      begin
        FCurrentSource := TElement(Node);
        FNextNode := Node.NextSibling;
        Exit(True);
      end;
      ScheduleEvent('error', TElement(Node));
    end;
    Node := Node.NextSibling;
  end;
  Result := False;
end;

procedure THTMLMediaElement.LoadNextSource;
var
  Url: TGURL;
begin
  if (WindowOf(Self) = nil) or not FindNextSource(Url) then
  begin
    WaitForSource;
    Exit;
  end;
  ClearPlayer;
  FIsFromSource := True;
  FIsWaitingForSource := False;
  LoadResource(Url, True);
end;

procedure THTMLMediaElement.WaitForSource;
begin
  FIsFromSource := False;
  FIsWaitingForSource := True;
  FNetworkState := TNetworkState.kNoSource;
  FShowsPoster := True;
  SetBlocks(False);
end;

procedure THTMLMediaElement.SourceAdded(Source: TElement);
begin
  if HasAttribute(kSrcAttr) then
    Exit;
  if FNetworkState = TNetworkState.kEmpty then
  begin
    SelectResource;
    FNextNode := Source;
    Exit;
  end;
  if (FCurrentSource <> nil) and (Source = FCurrentSource.NextSibling) then
  begin
    FNextNode := Source;
    Exit;
  end;
  if (FNextNode <> nil) or not FIsWaitingForSource or (FNetworkState <> TNetworkState.kNoSource)
    or FLoadsResource then
    Exit;
  SetBlocks(True);
  FNetworkState := TNetworkState.kLoading;
  FNextNode := Source;
  FIsFromSource := True;
  FLoadsResource := True;
  PostLoadTimer;
end;

procedure THTMLMediaElement.SourceRemoved(Source: TElement);
begin
  if HasAttribute(kSrcAttr) then
    Exit;
  if Source = FNextNode then
  begin
    FNextNode := nil;
    if FCurrentSource <> nil then
      FNextNode := FCurrentSource.NextSibling;
  end
  else if Source = FCurrentSource then
    FCurrentSource := nil;
end;

{ HasType: its <source> says what it is }
procedure THTMLMediaElement.LoadResource(const Url: TGURL; HasType: Boolean);
begin
  if WindowOf(Self) = nil then
  begin
    LoadingFailed('MEDIA_ELEMENT_ERROR: Resource load failure: document has no frame');
    Exit;
  end;
  FNetworkState := TNetworkState.kLoading;
  FCurrentSrc := Url;
  if not Url.SchemeIs('blob') and (PreloadOf(Self) = TMediaPreload.kNone) and not FIgnoresPreloadNone then
  begin
    FIsDeferred := True;
    LoadingEnds;
    PostMethod(Self, DeferredTimer);
  end
  else
    StartPlayer;
end;

procedure THTMLMediaElement.DeferredTimer;
begin
  if FIsDeferred then
    SetBlocks(False);
end;

procedure THTMLMediaElement.StartPlayer;
var
  Answer: TFetched;
  Before: Double;
  Step: TMediaStep;
begin
  if FIsDeferred then
  begin
    FIsDeferred := False;
    SetBlocks(True);
    FNetworkState := TNetworkState.kLoading;
  end;
  Before := SumOfDelays;
  Step := TMediaStep.kFailed;
  FIsOpaque := False;
  if Fetch(RequestOf(Self, FCurrentSrc), Answer) then
  begin
    FIsOpaque := Answer.Kind = TAnswerKind.kOpaque;
    if (Answer.IsOk or (Answer.Status = 0)) and ReadMediaFileInfo(Answer.Body, FInfo) then
      Step := TMediaStep.kArrived;
  end
  else
    { it was not allowed, or nothing is there }
    FIsOpaque := not HasAttribute(kCrossoriginAttr);
  PostStep(Self, Step, FLoadRun, SumOfDelays - Before);
end;

procedure THTMLMediaElement.ClearPlayer;
begin
  FHasPlayer := False;
  FIsDeferred := False;
  FInfo := Default(TMediaFileInfo);
  FPosition := 0;
  FMovedAt := 0;
  Inc(FEndRun);
  Inc(FTimerRun);
  FIsPlaying := False;
end;

procedure THTMLMediaElement.LoadingFailed(const Message: UnicodeString);
begin
  if (FReadyState < TReadyState.kHaveMetadata) and FIsFromSource then
  begin
    if FCurrentSource <> nil then
      ScheduleEvent('error', FCurrentSource);
    if FNextNode <> nil then
    begin
      FLoadsResource := True;
      PostLoadTimer;
    end
    else
      WaitForSource;
    Exit;
  end;
  NoneSupported(Message);
end;

procedure THTMLMediaElement.NoneSupported(const Message: UnicodeString);
begin
  FIsWaitingForSource := True;
  FCurrentSource := nil;
  if FIsOpaque then
    FError := TMediaError.Create(4, '')
  else
    FError := TMediaError.Create(4, Message);
  FNetworkState := TNetworkState.kNoSource;
  FShowsPoster := True;
  Schedule('error');
  ScheduleReject('', True);
  SetBlocks(False);
end;

procedure THTMLMediaElement.Arrived(HasFailed: Boolean);
begin
  if HasFailed then
  begin
    LoadingFailed('MEDIA_ELEMENT_ERROR: Format error');
    Exit;
  end;
  FHasPlayer := True;
  SetReadyState(TReadyState.kHaveMetadata);
  PostStep(Self, TMediaStep.kReady, FLoadRun);
end;

procedure THTMLMediaElement.LoadingEnds;
begin
  if FNetworkState <> TNetworkState.kLoading then
    Exit;
  if FHasPlayer then
    Schedule('progress');
  Schedule('suspend');
  FNetworkState := TNetworkState.kIdle;
end;

function THTMLMediaElement.TextTracksAreReady: Boolean;
var
  Track: TTextTrack;
begin
  for Track in FWaitedTracks do
    if Track.State in [TTextTrackState.kLoading, TTextTrackState.kNotLoaded] then
      Exit(False);
  Result := GetFlag(kIsFinishedParsingChildrenFlag);
end;

{ the times that an address has behind #t= }
{ with the characters that %.. stands for }
function Decoded(const Text: UnicodeString): UnicodeString;
var
  Plain: RawByteString;
  Output: TCanonOutputW;
begin
  Plain := UTF8Encode(Text);
  DecodeUrlEscapeSequences(SV(Plain), TDecodeUrlMode.kUtf8, Output);
  Result := Output.ToString;
end;

procedure TimesOfFragment(const Url: TGURL; out Start, Stop: Double);
var
  Text, Part: UnicodeString;
  I: SizeInt;

  function TimeOf(S: UnicodeString; out Time: Double): Boolean;
  var
    Piece: UnicodeString;
    Value: Double;
    Code, Colons: LongInt;
  begin
    Time := 0;
    Colons := 0;
    repeat
      if Pos(':', S) > 0 then
      begin
        Piece := Copy(S, 1, Pos(':', S) - 1);
        S := Copy(S, Pos(':', S) + 1, Length(S));
        Inc(Colons);
      end
      else
      begin
        Piece := S;
        S := '';
      end;
      if (Piece = '') or not (Piece[1] in ['0'..'9']) then
        Exit(False);
      if (S = '') and (Length(Piece) > 1) and (Piece[Length(Piece)] = 's') and (Colons = 0) then
        SetLength(Piece, Length(Piece) - 1);
      Val(string(Piece), Value, Code);
      if Code <> 0 then
        Exit(False);
      Time := Time * 60 + Value;
    until S = '';
    Result := True;
  end;

begin
  Start := NaN;
  Stop := NaN;
  Text := UnicodeString(Url.Ref) + '&';
  while Text <> '' do
  begin
    I := Pos('&', Text);
    Part := Copy(Text, 1, I - 1);
    Text := Copy(Text, I + 1, Length(Text));
    I := Pos('=', Part);
    if (I = 0) or (Decoded(Copy(Part, 1, I - 1)) <> 't') then
      Continue;
    Part := Decoded(Copy(Part, I + 1, Length(Part)));
    if Copy(Part, 1, 4) = 'npt:' then
      Part := Copy(Part, 5, Length(Part));
    I := Pos(',', Part);
    if I = 0 then
    begin
      if not TimeOf(Part, Start) then
        Start := NaN;
    end
    else
    begin
      if I = 1 then
        Start := 0
      else if not TimeOf(Copy(Part, 1, I - 1), Start) then
        Start := NaN;
      if not TimeOf(Copy(Part, I + 1, Length(Part)), Stop) or (Stop <= Start) then
      begin
        Start := NaN;
        Stop := NaN;
      end;
    end;
  end;
end;

procedure THTMLMediaElement.SetReadyState(State: TReadyState);
var
  WasPlaying, AreReady, HasJumped: Boolean;
  Old: TReadyState;
  First: Double;
begin
  WasPlaying := IsPotentiallyPlaying;
  Old := FReadyState;
  AreReady := TextTracksAreReady;
  if (State = Old) and (FTracksAreReady = AreReady) then
    Exit;
  FTracksAreReady := AreReady;
  if not AreReady and (State > TReadyState.kHaveMetadata) then
    FReadyState := TReadyState.kHaveCurrentData
  else
    FReadyState := State;
  if FNetworkState = TNetworkState.kEmpty then
    Exit;
  if FIsSeeking then
  begin
    if WasPlaying and (FReadyState < TReadyState.kHaveFutureData) then
      Schedule('waiting');
    if FReadyState >= TReadyState.kHaveCurrentData then
      FinishSeek;
  end
  else if WasPlaying and (FReadyState < TReadyState.kHaveFutureData) then
  begin
    SetOfficialPosition(Position);
    ScheduleTimeUpdate(False);
    Schedule('waiting');
  end;
  if (FReadyState >= TReadyState.kHaveMetadata) and (Old < TReadyState.kHaveMetadata) then
  begin
    TimesOfFragment(FCurrentSrc, First, FFragmentEnd);
    SetOfficialPosition(0);
    FDuration := FInfo.Duration;
    Schedule('durationchange');
    if IsVideo then
      Schedule('resize');
    Schedule('loadedmetadata');
    HasJumped := FDefaultStart > 0;
    if HasJumped then
    begin
      First := FDefaultStart;
      FDefaultStart := 0;
      Seek(First);
    end
    else
    begin
      FDefaultStart := 0;
      if First > 0 then
        Seek(First);
    end;
    if IsVideo then
      Inc(DOMVersion);
  end;
  if (FReadyState >= TReadyState.kHaveCurrentData) and (Old < TReadyState.kHaveCurrentData)
    and not FHasFiredLoadedData then
  begin
    SetOfficialPosition(Position);
    FHasFiredLoadedData := True;
    Schedule('loadeddata');
    SetBlocks(False);
    PostStep(Self, TMediaStep.kAllLoaded, FLoadRun);
  end;
  if (FReadyState = TReadyState.kHaveEnoughData) and (Old < TReadyState.kHaveEnoughData) and AreReady then
  begin
    if Old <= TReadyState.kHaveCurrentData then
    begin
      Schedule('canplay');
      if IsPotentiallyPlaying then
        NotifyPlaying;
    end;
    if HasAttribute(kAutoplayAttr) and FIsPaused and FCanAutoplay then
    begin
      FIsPaused := False;
      FShowsPoster := False;
      Timeline.TimeMarchesOn;
      Schedule('play');
      NotifyPlaying;
      FCanAutoplay := False;
    end;
    Schedule('canplaythrough');
  end;
  UpdatePlayState;
end;

{ --- the clock --- }

function THTMLMediaElement.Position: Double;
begin
  Result := FPosition;
  if FMovedAt <> 0 then
    Result := Min(Max(Result + (LoopTime - FMovedAt) / 1000000 * FRate, 0), FInfo.Duration);
end;

function THTMLMediaElement.IsAtEnd: Boolean;
begin
  Result := FHasPlayer and not FIsSeeking and (Position >= FInfo.Duration);
end;

{ after anything that lets it run, stand or run faster }
procedure THTMLMediaElement.UpdateClock;
var
  WasRunning: Boolean;
begin
  { take over how far it has come until now, and make plans for its end anew: those from before count no more }
  WasRunning := FMovedAt <> 0;
  FPosition := Position;
  FMovedAt := 0;
  Inc(FEndRun);
  if FPosition < FInfo.Duration then
  begin
    if FHasPlayer and FIsPlaying and not FIsSeeking and (FReadyState >= TReadyState.kHaveFutureData) and
      (FRate > 0) then
    begin
      FMovedAt := LoopTime;
      { one microsecond more, so that it is over then }
      PostStep(Self, TMediaStep.kAtEnd, FEndRun, (FInfo.Duration - FPosition) / FRate * 1000 + 0.001);
    end;
  end
  else if WasRunning or FHasPlayer and FIsPlaying and not FIsSeeking and (FRate > 0) then
    { it has got to the end just now: a moment before the step that was planned for that, or because somebody has sought
      the end while it was playing. That must still be told, so that it stops or begins again }
    PostStep(Self, TMediaStep.kAtEnd, FEndRun);
end;

function THTMLMediaElement.OfficialPosition: Double;
begin
  { it does not change while a script runs }
  if (FOfficialTask <> CountOfTasks) and not FIsPaused and (FReadyState > TReadyState.kHaveCurrentData) then
    SetOfficialPosition(Position);
  Result := FOfficialPosition;
end;

procedure THTMLMediaElement.SetOfficialPosition(Value: Double);
begin
  if not IsNan(FDuration) then
    Value := Min(Value, FDuration);
  FOfficialPosition := Value;
  FOfficialTask := CountOfTasks;
end;

function THTMLMediaElement.CurrentTime: Double;
begin
  if FDefaultStart <> 0 then
    Result := FDefaultStart
  else if FIsSeeking then
    Result := FLastSeekTime
  else
    Result := OfficialPosition;
end;

function THTMLMediaElement.LastSeekTime: Double; begin Result := FLastSeekTime; end;
function THTMLMediaElement.PlaybackRate: Double; begin Result := FRate; end;
function THTMLMediaElement.IsPaused: Boolean; begin Result := FIsPaused; end;
function THTMLMediaElement.ShowsPoster: Boolean; begin Result := FShowsPoster; end;
function THTMLMediaElement.IsMuted: Boolean; begin Result := FIsMuted; end;

function THTMLMediaElement.HasMetadata: Boolean;
begin
  Result := FHasPlayer and (FReadyState >= TReadyState.kHaveMetadata);
end;

procedure THTMLMediaElement.Seek(Time: Double);
var
  Now_: Double;
begin
  FShowsPoster := False;
  if not HasMetadata then
    Exit;
  FIgnoresPreloadNone := True;
  Now_ := CurrentTime;
  if Time > FDuration then
    Time := FDuration;
  if Time < 0 then
    Time := 0;
  if FIsPlaying and (FLastSeekTime < Now_) then
    FPlayed.Add(FLastSeekTime, Now_);
  FIsSeeking := True;
  FLastSeekTime := Time;
  Schedule('seeking');
  FMovedAt := 0;
  FPosition := Time;
  if FReadyState > TReadyState.kHaveMetadata then
    SetReadyState(TReadyState.kHaveMetadata);
  UpdateClock;
  PostStep(Self, TMediaStep.kSought, FLoadRun);
end;

procedure THTMLMediaElement.FinishSeek;
begin
  FIsSeeking := False;
  SetOfficialPosition(Position);
  Timeline.TimeMarchesOn;
  ScheduleTimeUpdate(False);
  Schedule('seeked');
end;

function THTMLMediaElement.EndedPlayback(IgnoresLoop: Boolean): Boolean;
begin
  if IsNan(FDuration) or IsInfinite(FDuration) or (FReadyState < TReadyState.kHaveMetadata) then
    Exit(False);
  Result := IsAtEnd and (IgnoresLoop or not HasAttribute(kLoopAttr) or (FDuration <= 1E-15));
end;

function THTMLMediaElement.HasEnded: Boolean;
begin
  Result := EndedPlayback(False) and (FRate >= 0);
end;

function THTMLMediaElement.IsPotentiallyPlaying: Boolean;
begin
  Result := (FReadyState >= TReadyState.kHaveMetadata) and not FIsPaused and not EndedPlayback(False);
end;

procedure THTMLMediaElement.UpdatePlayState;
var
  Shall: Boolean;
  Time: Double;
begin
  Shall := FHasPlayer and IsPotentiallyPlaying;
  if Shall then
  begin
    if not FIsPlaying then
    begin
      FIsPlaying := True;
      FShowsPoster := False;
      UpdateClock;
      Timeline.TimeMarchesOn;
      PostTimeUpdates;
    end
    else if FMovedAt = 0 then
      UpdateClock;
  end
  else
  begin
    if FIsPlaying then
    begin
      FIsPlaying := False;
      Inc(FTimerRun);
      UpdateClock;
    end;
    Time := CurrentTime;
    if (FPlayed <> nil) and (Time > FLastSeekTime) then
      FPlayed.Add(FLastSeekTime, Time);
  end;
end;

procedure THTMLMediaElement.PostTimeUpdates;
begin
  Inc(FTimerRun);
  PostStep(Self, TMediaStep.kQuarter, FTimerRun, kQuarterOfASecond);
end;

procedure THTMLMediaElement.ScheduleTimeUpdate(IsPeriodic: Boolean);
var
  Time: Double;
begin
  Time := 0;
  if FReadyState > TReadyState.kHaveNothing then
    Time := Position;
  if IsPeriodic then
    if (IsNan(FLastTimeUpdate) and (Time = 0)) or (not IsNan(FLastTimeUpdate) and (Time = FLastTimeUpdate)) then
      Exit;
  Schedule('timeupdate');
  FLastTimeUpdate := Time;
  if not IsPeriodic and FIsPlaying then
    PostTimeUpdates;
end;

procedure THTMLMediaElement.TimeChanged;
begin
  if EndedPlayback(True) then
    if HasAttribute(kLoopAttr) then
      Seek(0)
    else
    begin
      ScheduleTimeUpdate(False);
      if not FIsPaused then
      begin
        SetOfficialPosition(Position);
        FIsPaused := True;
        Schedule('pause');
        ScheduleReject(' by end of playback');
      end;
      Schedule('ended');
    end;
  UpdatePlayState;
end;

{ --- to play and to stop --- }

function THTMLMediaElement.Play: Boolean;
begin
  if (FError <> nil) and (FError.Code = 4) then
    Exit(False);
  PlayInternal;
  Result := True;
end;

procedure THTMLMediaElement.PlayInternal;
begin
  if FNetworkState = TNetworkState.kEmpty then
    SelectResource;
  if EndedPlayback(True) then
    Seek(0);
  if FIsPaused then
  begin
    FIsPaused := False;
    FShowsPoster := False;
    Timeline.TimeMarchesOn;
    Schedule('play');
    if FReadyState <= TReadyState.kHaveCurrentData then
      Schedule('waiting')
    else
      NotifyPlaying;
  end
  else if FReadyState >= TReadyState.kHaveFutureData then
    ScheduleResolve;
  FCanAutoplay := False;
  FIgnoresPreloadNone := True;
  if FIsLazy then
    LazyBegins;
  if FIsDeferred then
    StartPlayer;
  UpdatePlayState;
end;

procedure THTMLMediaElement.Pause;
begin
  PauseBecause(' by a call to pause()');
end;

procedure THTMLMediaElement.PauseBecause(const Reason: UnicodeString);
begin
  if FNetworkState = TNetworkState.kEmpty then
    SelectResource;
  FCanAutoplay := False;
  if not FIsPaused then
  begin
    FIsPaused := True;
    ScheduleTimeUpdate(False);
    Schedule('pause');
    if FReadyState > TReadyState.kHaveNothing then
      SetOfficialPosition(Position)
    else
      SetOfficialPosition(0);
    ScheduleReject(Reason);
  end;
  UpdatePlayState;
end;

procedure THTMLMediaElement.NotifyPlaying;
begin
  Schedule('playing');
  ScheduleResolve;
end;

procedure THTMLMediaElement.ScheduleResolve;
var
  I: LongInt;
begin
  if FPlayPromises = nil then
    Exit;
  if FResolving = nil then
    PostMethod(Self, ResolvePromises);
  for I := 0 to High(FPlayPromises) do
    System.Insert(FPlayPromises[I], FResolving, Length(FResolving));
  FPlayPromises := nil;
end;

procedure THTMLMediaElement.ScheduleReject(const Reason: UnicodeString; IsNotSupported: Boolean);
var
  I: LongInt;
begin
  if FPlayPromises = nil then
    Exit;
  if FRejecting = nil then
  begin
    FIsNotSupported := IsNotSupported;
    FRejectReason := Reason;
    PostMethod(Self, RejectPromises);
  end;
  for I := 0 to High(FPlayPromises) do
    System.Insert(FPlayPromises[I], FRejecting, Length(FRejecting));
  FPlayPromises := nil;
end;

procedure THTMLMediaElement.ResolvePromises;
var
  I: LongInt;
begin
  for I := 0 to High(FResolving) do
    FulfillPromise(FResolving[I].Value, UndefinedValue);
  FResolving := nil;
end;

procedure THTMLMediaElement.RejectPromises;
begin
  RejectAll(FRejecting, FIsNotSupported, FRejectReason);
end;

procedure THTMLMediaElement.RejectAll(var Promises: TValueHolders; IsNotSupported: Boolean;
  const Reason: UnicodeString);
var
  List: TValueHolders;

  procedure Go;
  var
    I: LongInt;
  begin
    for I := 0 to High(List) do
      if IsNotSupported then
        RejectPromise(List[I].Value, NewDOMException(TDOMExceptionCode.kNotSupportedError,
          'Failed to load because no supported source was found.'))
      else
        RejectPromise(List[I].Value, NewDOMException(TDOMExceptionCode.kAbortError,
          'The play() request was interrupted' + Reason + '. https://goo.gl/LdLk22'));
  end;

begin
  List := Promises;
  if (List <> nil) and (WindowOf(Self) <> nil) then
    RunInRealm(WindowOf(Self).Realm, Go);
  Promises := nil;
end;

{ --- text tracks --- }

procedure THTMLMediaElement.TrackModeChanged(Track: TTextTrack);
begin
  if Track.TrackElement <> nil then
  begin
    Track.HasBeenConfigured := True;
    THTMLTrackElement(Track.TrackElement).ScheduleLoad;
  end;
  TextTracks.PostChange;
end;

procedure THTMLMediaElement.TrackStateChanged(Track: TTextTrack);
var
  Other: TTextTrack;
begin
  if not FHasPlayer or (Track.State = TTextTrackState.kLoading) then
    Exit;
  for Other in FWaitedTracks do
    if Other = Track then
    begin
      SetReadyState(TReadyState.kHaveEnoughData);
      Exit;
    end;
end;

procedure TrackAdded(Media: TMediaHost; Element: THTMLTrackElement);
begin
  Media.TextTracks.Append(Element.Track);
  if (Media is THTMLMediaElement) and Media.GetFlag(kIsFinishedParsingChildrenFlag) then
  begin
    THTMLMediaElement(Media).FLoadsTracks := True;
    THTMLMediaElement(Media).PostLoadTimer;
  end;
end;

procedure TrackRemoved(Media: TMediaHost; Element: THTMLTrackElement);
var
  M: THTMLMediaElement;
  I: LongInt;
begin
  Element.Track.HasBeenConfigured := False;
  Media.TextTracks.Remove(Element.Track);
  M := THTMLMediaElement(Media);
  for I := High(M.FWaitedTracks) downto 0 do
    if M.FWaitedTracks[I] = Element.Track then
      Delete(M.FWaitedTracks, I, 1);
end;

procedure SourceMoved(Parent, Source: TElement; IsAdded: Boolean);
begin
  if Parent is THTMLMediaElement then
    if IsAdded then
      THTMLMediaElement(Parent).SourceAdded(Source)
    else
      THTMLMediaElement(Parent).SourceRemoved(Source);
end;

{ --- for styles and layout --- }

function MatchesState(Element: TElement; Pseudo: TPseudoType): Boolean;
var
  M: THTMLMediaElement;
begin
  if not (Element is THTMLMediaElement) then
    Exit(False);
  M := THTMLMediaElement(Element);
  case Pseudo of
    TPseudoType.kPseudoPaused: Result := M.IsPaused;
    TPseudoType.kPseudoPlaying: Result := not M.IsPaused;
    TPseudoType.kPseudoSeeking: Result := M.IsSeeking;
    TPseudoType.kPseudoMuted: Result := M.IsMuted;
    TPseudoType.kPseudoBuffering: Result := not M.IsPaused and (M.NetworkState = TNetworkState.kLoading)
      and (M.ReadyState <= TReadyState.kHaveCurrentData);
  else
    Result := False;
  end;
end;

function InfoForControls(Element: TElement; out Info: TMediaInfo): Boolean;
var
  M: THTMLMediaElement;
begin
  Result := Element is THTMLMediaElement;
  if not Result then
    Exit;
  M := THTMLMediaElement(Element);
  Info := NoMedia;
  if M.HasMetadata then
  begin
    Info.State := TMediaState.kStopped;
    Info.HasAudio := M.Info.HasAudio;
    Info.HasVideo := M.Info.HasVideo;
    Info.Duration := M.Info.Duration;
  end
  else if M.NetworkState in [TNetworkState.kIdle, TNetworkState.kLoading] then
    Info.State := TMediaState.kNotLoaded;
end;

function SizeForLayout(Element: TElement; out Width, Height: LongInt): Boolean;
begin
  Result := (Element is THTMLMediaElement) and THTMLMediaElement(Element).HasMetadata
    and (THTMLMediaElement(Element).Info.Width > 0);
  if not Result then
    Exit;
  Width := THTMLMediaElement(Element).Info.Width;
  Height := THTMLMediaElement(Element).Info.Height;
end;

{ --- for scripts --- }

function This(C: TCall): THTMLMediaElement; inline;
begin
  Result := THTMLMediaElement(C.This);
end;

procedure GetError(C: TCall); begin C.Return(This(C).FError); end;

procedure GetCurrentSrc(C: TCall);
begin
  if This(C).FCurrentSrc.IsEmpty then
    C.ReturnText('')
  else
    C.ReturnText(UrlText(This(C).FCurrentSrc));
end;

procedure GetNetworkState(C: TCall); begin C.ReturnInt(Ord(This(C).FNetworkState)); end;
procedure GetReadyState(C: TCall); begin C.ReturnInt(Ord(This(C).FReadyState)); end;

procedure GetPreload(C: TCall);
var
  Text: UnicodeString;
begin
  Text := LowerCase(This(C).GetAttribute(kPreloadAttr).Text);
  if (Text = 'none') or (Text = 'metadata') or (Text = 'auto') then
    C.ReturnText(Text)
  else if This(C).HasAttribute(kPreloadAttr) and (Text = '') then
    C.ReturnText('auto')
  else
    C.ReturnText('metadata');
end;

procedure PutPreload(C: TCall); begin SetText(This(C), kPreloadAttr, C.Text(0)); end;

procedure Load(C: TCall);
begin
  This(C).FIgnoresPreloadNone := True;
  This(C).InvokeLoad;
end;

procedure CanPlay(C: TCall);
begin
  case SupportOfType(C.Text(0)) of
    TMediaSupport.kNo: C.ReturnText('');
    TMediaSupport.kMaybe: C.ReturnText('maybe');
    TMediaSupport.kProbably: C.ReturnText('probably');
  end;
end;

procedure GetRanges(C: TCall);
var
  R: TTimeRanges;
begin
  R := TTimeRanges.Create;
  if This(C).FHasPlayer then
    R.Add(0, This(C).FInfo.Duration);
  C.Return(R);
end;

procedure GetPlayed(C: TCall);
var
  R: TTimeRanges;
  M: THTMLMediaElement;
begin
  M := This(C);
  if M.FPlayed = nil then
    M.FPlayed := TTimeRanges.Create;
  if M.FIsPlaying and (M.CurrentTime > M.FLastSeekTime) then
    M.FPlayed.Add(M.FLastSeekTime, M.CurrentTime);
  R := TTimeRanges.Create;
  R.Items := Copy(M.FPlayed.Items);
  C.Return(R);
end;

procedure GetSeeking(C: TCall); begin C.ReturnFlag(This(C).FIsSeeking); end;
procedure GetCurrentTime(C: TCall); begin C.ReturnNumber(This(C).CurrentTime); end;

procedure PutCurrentTime(C: TCall);
begin
  if This(C).FReadyState = TReadyState.kHaveNothing then
    This(C).FDefaultStart := C.Number(0)
  else
    This(C).Seek(C.Number(0));
end;

procedure GetDuration(C: TCall); begin C.ReturnNumber(This(C).FDuration); end;
procedure GetPaused(C: TCall); begin C.ReturnFlag(This(C).FIsPaused); end;
procedure GetEnded(C: TCall); begin C.ReturnFlag(This(C).HasEnded); end;
procedure GetDefaultRate(C: TCall); begin C.ReturnNumber(This(C).FDefaultRate); end;
procedure GetRate(C: TCall); begin C.ReturnNumber(This(C).FRate); end;

function IsPossibleRate(Rate: Double): Boolean;
begin
  Result := (Rate = 0) or (Rate >= kLeastRate) and (Rate <= kMostRate);
end;

procedure PutDefaultRate(C: TCall);
begin
  if (This(C).FDefaultRate = C.Number(0)) or not IsPossibleRate(C.Number(0)) then
    Exit;
  This(C).FDefaultRate := C.Number(0);
  This(C).Schedule('ratechange');
end;

procedure PutRate(C: TCall);
var
  M: THTMLMediaElement;
begin
  M := This(C);
  if not IsPossibleRate(C.Number(0)) then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'The provided playback rate (' + NumberText(C.Number(0)) +
      ') is not in the supported playback range.');
    Exit;
  end;
  if M.FRate = C.Number(0) then
    Exit;
  M.FPosition := M.Position;
  if M.FMovedAt <> 0 then
    M.FMovedAt := LoopTime;
  M.FRate := C.Number(0);
  M.UpdateClock;
  M.Schedule('ratechange');
  if M.IsPotentiallyPlaying then
    M.Timeline.RateChanged;
end;

procedure PlayMedia(C: TCall);
var
  M: THTMLMediaElement;
  P: TTagged;
begin
  M := This(C);
  P := NewPromise;
  C.ReturnValue(P);
  if (M.FError <> nil) and (M.FError.Code = 4) then
  begin
    RejectPromise(P, NewDOMException(TDOMExceptionCode.kNotSupportedError, 'The element has no supported sources.'));
    Exit;
  end;
  SetLength(M.FPlayPromises, Length(M.FPlayPromises) + 1);
  M.FPlayPromises[High(M.FPlayPromises)] := TValueHolder.Create(P);
  M.Play;
end;

procedure PauseMedia(C: TCall); begin This(C).Pause; end;
procedure GetPitch(C: TCall); begin C.ReturnFlag(This(C).FKeepsPitch); end;
procedure PutPitch(C: TCall); begin This(C).FKeepsPitch := C.Flag(0); end;

function IsKnownControl(const Token: UnicodeString): Boolean;
begin
  Result := (Token = 'nodownload') or (Token = 'nofullscreen') or (Token = 'noplaybackrate')
    or (Token = 'noremoteplayback');
end;

procedure GetControlsList(C: TCall);
var
  L: TDOMTokenList;
begin
  L := TokenListOf(This(C), kControlslistAttr);
  L.Supported := IsKnownControl;
  C.Return(L);
end;

procedure PutControlsList(C: TCall); begin SetText(This(C), kControlslistAttr, C.Text(0)); end;
procedure GetVolume(C: TCall); begin C.ReturnNumber(This(C).FVolume); end;

procedure PutVolume(C: TCall);
begin
  if This(C).FVolume = C.Number(0) then
    Exit;
  if (C.Number(0) < 0) or (C.Number(0) > 1) then
  begin
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The volume provided (' + NumberText(C.Number(0)) +
      ') is outside the range [0, 1].');
    Exit;
  end;
  This(C).FVolume := C.Number(0);
  This(C).Schedule('volumechange');
end;

procedure GetMuted(C: TCall); begin C.ReturnFlag(This(C).FIsMuted); end;

procedure PutMuted(C: TCall);
begin
  if This(C).FIsMuted = C.Flag(0) then
    Exit;
  This(C).FIsMuted := C.Flag(0);
  Inc(DOMVersion);
  This(C).Schedule('volumechange');
end;

procedure GetTextTracks(C: TCall); begin C.Return(This(C).TextTracks); end;

procedure AddTextTrack(C: TCall);
var
  Track: TTextTrack;
begin
  Track := TTextTrack.Create(TTextTrackKind(C.Int(0)), C.Text(1), C.Text(2), This(C));
  Track.State := TTextTrackState.kLoaded;
  This(C).TextTracks.Append(Track);
  Track.SetMode(TTextTrackMode.kHidden);
  C.Return(Track);
end;

procedure GetNothing(C: TCall); begin C.ReturnNull; end;
procedure GetZero(C: TCall); begin C.ReturnInt(0); end;
procedure GetEmptyText(C: TCall); begin C.ReturnText(''); end;
procedure PutObject(C: TCall); begin This(C).InvokeLoad; end;

procedure GetVideoSize(C: TCall);
begin
  if This(C).FReadyState = TReadyState.kHaveNothing then
    C.ReturnInt(0)
  else if C.Member.Code = HTMLVideoElement_videoWidth then
    C.ReturnInt(This(C).FInfo.Width)
  else
    C.ReturnInt(This(C).FInfo.Height);
end;

procedure NewAudio(C: TCall);
var
  E: TElement;
begin
  E := WindowOfRealm(C.Realm).Document.CreateElement(TQualifiedName(kAudioTag));
  SetText(E, kPreloadAttr, 'auto');
  if C.Has(0) then
    SetText(E, kSrcAttr, C.Text(0));
  C.Return(E);
end;

procedure GetCode(C: TCall); begin C.ReturnInt(TMediaError(C.This).Code); end;
procedure GetMessage(C: TCall); begin C.ReturnText(TMediaError(C.This).Message); end;
procedure GetRangeCount(C: TCall); begin C.ReturnInt(Length(TTimeRanges(C.This).Items)); end;

procedure GetRangeTime(C: TCall);
begin
  if C.Int(0) >= Length(TTimeRanges(C.This).Items) then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The index provided (' + NumberText(C.Number(0)) +
      ') is greater than the maximum bound (' + NumberText(Length(TTimeRanges(C.This).Items)) + ').')
  else if C.Member.Code = TimeRanges_start then
    C.ReturnNumber(TTimeRanges(C.This).Items[C.Int(0)].Start)
  else
    C.ReturnNumber(TTimeRanges(C.This).Items[C.Int(0)].Stop);
end;

procedure RegisterMediaElements;
begin
  HTMLElementClasses[kAudioTag] := THTMLMediaElement;
  HTMLElementClasses[kVideoTag] := THTMLMediaElement;
  OnTrackAdded := TrackAdded;
  OnTrackRemoved := TrackRemoved;
  OnSourceMoved := SourceMoved;
  MatchesMediaState := MatchesState;
  InfoOfLiveMedia := InfoForControls;
  SizeOfFilm := SizeForLayout;
  Method(HTMLAudioElement_factory, NewAudio);
  Getter(HTMLMediaElement_error, GetError);
  Getter(HTMLMediaElement_currentSrc, GetCurrentSrc);
  Getter(HTMLMediaElement_networkState, GetNetworkState);
  Getter(HTMLMediaElement_readyState, GetReadyState);
  Attribute(HTMLMediaElement_preload, GetPreload, PutPreload);
  Method(HTMLMediaElement_load, Load);
  Method(HTMLMediaElement_canPlayType, CanPlay);
  Getter(HTMLMediaElement_buffered, GetRanges);
  Getter(HTMLMediaElement_seekable, GetRanges);
  Getter(HTMLMediaElement_played, GetPlayed);
  Getter(HTMLMediaElement_seeking, GetSeeking);
  Attribute(HTMLMediaElement_currentTime, GetCurrentTime, PutCurrentTime);
  Getter(HTMLMediaElement_duration, GetDuration);
  Getter(HTMLMediaElement_paused, GetPaused);
  Getter(HTMLMediaElement_ended, GetEnded);
  Attribute(HTMLMediaElement_defaultPlaybackRate, GetDefaultRate, PutDefaultRate);
  Attribute(HTMLMediaElement_playbackRate, GetRate, PutRate);
  Method(HTMLMediaElement_play, PlayMedia);
  Method(HTMLMediaElement_pause, PauseMedia);
  Attribute(HTMLMediaElement_preservesPitch, GetPitch, PutPitch);
  Attribute(HTMLMediaElement_controlsList, GetControlsList, PutControlsList);
  Attribute(HTMLMediaElement_volume, GetVolume, PutVolume);
  Attribute(HTMLMediaElement_muted, GetMuted, PutMuted);
  Getter(HTMLMediaElement_textTracks, GetTextTracks);
  Method(HTMLMediaElement_addTextTrack, AddTextTrack);
  Attribute(HTMLMediaElement_srcObject, GetNothing, PutObject);
  Getter(HTMLMediaElement_mediaKeys, GetNothing);
  Getter(HTMLMediaElement_sinkId, GetEmptyText);
  Getter(HTMLMediaElement_webkitAudioDecodedByteCount, GetZero);
  Getter(HTMLMediaElement_webkitVideoDecodedByteCount, GetZero);
  Getter(HTMLVideoElement_videoWidth, GetVideoSize);
  Getter(HTMLVideoElement_videoHeight, GetVideoSize);
  Getter(HTMLVideoElement_webkitDecodedFrameCount, GetZero);
  Getter(HTMLVideoElement_webkitDroppedFrameCount, GetZero);
  Getter(MediaError_code, GetCode);
  Getter(MediaError_message, GetMessage);
  Getter(TimeRanges_length, GetRangeCount);
  Method(TimeRanges_start, GetRangeTime);
  Method(TimeRanges_end, GetRangeTime);
end;

end.
