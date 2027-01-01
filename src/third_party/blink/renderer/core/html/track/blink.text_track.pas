{ blink.text_track - texts that belong to a film or a sound, each with the time at which it is to be seen. After
  core/html/track/text_track.*, text_track_cue.*, text_track_cue_list.*, text_track_list.*, cue_timeline.* and
  automatic_track_selection.* of Blink, Chromium 150.0.7871.323. Copyright (C) 2011, 2013 Google Inc., (C) 2011, 2012
  Apple Inc., 2015 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE, and
  licences/blink-apple.txt.
  What is different here: the texts are not painted over the film. The cues of a timeline are a list, not a tree. No
  settings of the user are asked for which track to show. }
unit blink.text_track;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.event, blink.dom, blink.html_elements;

type
  { in the order of the interface file }
  TTextTrackKind = (kSubtitles, kCaptions, kDescriptions, kChapters, kMetadata);
  TTextTrackMode = (kDisabled, kHidden, kShowing);
  { as readyState of <track> says it }
  TTextTrackState = (kNotLoaded, kLoading, kLoaded, kFailedToLoad);

  TTextTrack = class;
  TTextTrackList = class;
  TMediaHost = class;

  { One text, with the times between which it is to be seen. What the text looks like is the business of blink.vtt_cue.
    }
  TTextTrackCue = class(TEventTarget)
  private
    FId: UnicodeString;
    FStartTime, FEndTime: Double;
    FPausesOnExit: Boolean;
    FTrack: TTextTrack;
  protected
    { around every change }
    procedure WillChange;
    procedure DidChange(IsOrderChanged: Boolean = False);
  public
    IsActive: Boolean;
    constructor Create(AStart, AEnd: Double);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure SetId(const Value: UnicodeString);
    procedure SetStartTime(Value: Double);
    procedure SetEndTime(Value: Double);
    procedure SetPausesOnExit(Value: Boolean);
    property Id: UnicodeString read FId;
    property StartTime: Double read FStartTime;
    property EndTime: Double read FEndTime;
    property PausesOnExit: Boolean read FPausesOnExit;
    property Track: TTextTrack read FTrack;
  end;
  TCues = array of TTextTrackCue;

  { The cues of a track, always sorted. }
  TTextTrackCueList = class(TScriptWrappable)
  public
    { by when they begin; those that end later first }
    Items: TCues;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure Add(Cue: TTextTrackCue);
    function Remove(Cue: TTextTrackCue): Boolean;
  end;

  { One track: for example the subtitles in one language. It comes from an element <track> or from a script. Its mode
    says whether it is off, followed without being shown (hidden), or shown. }
  TTextTrack = class(TEventTarget)
  private
    FKind: TTextTrackKind;
    FMode: TTextTrackMode;
    FCues, FActiveCues: TTextTrackCueList;
    FList: TTextTrackList;
    function EnsureCues: TTextTrackCueList;
  public
    TrackLabel, Language, Id: UnicodeString;
    State: TTextTrackState;
    { the media element, or the <track> }
    Source: THTMLElement;
    { nil if a script has made it }
    TrackElement: THTMLElement;
    { it is not to be shown or hidden without being asked any more }
    HasBeenConfigured: Boolean;
    constructor Create(AKind: TTextTrackKind; const ALabel, ALanguage: UnicodeString; ASource: THTMLElement);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    { nil if it is in no list }
    function Media: TMediaHost;
    function IsVisualKind: Boolean;
    function IsDefault: Boolean;
    procedure SetMode(Value: TTextTrackMode);
    { nil if it is disabled }
    function Cues: TTextTrackCueList;
    function ActiveCues: TTextTrackCueList;
    { forgets all }
    procedure Reset;
    procedure AddCues(const List: TCues);
    procedure AddCue(Cue: TTextTrackCue);
    { False if it is not one of its own }
    function RemoveCue(Cue: TTextTrackCue): Boolean;
    property Kind: TTextTrackKind read FKind write FKind;
    property Mode: TTextTrackMode read FMode;
  end;

  { All tracks of a media element. }
  TTextTrackList = class(TEventTarget)
  private
    FOwner: TMediaHost;
    { those of <track>, then those of scripts }
    FCountOfElements: LongInt;
    procedure Post(const EventType: UnicodeString; Track: TTextTrack);
  public
    Items: array of TTextTrack;
    constructor Create(AOwner: TMediaHost);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    function IndexOf(Track: TTextTrack): LongInt;
    procedure Append(Track: TTextTrack);
    procedure Remove(Track: TTextTrack);
    procedure PostChange;
  end;

  { says which cues are to be seen, and when that changes }
  TCueTimeline = class(TGarbageCollected)
  private
    FMedia: TMediaHost;
    FCues, FActive, FNew: TCues;
    FLastTime: Double;
    FIgnore: LongInt;
    FIsWanted: Boolean;
    { when Wake is called next, as LoopTime says it. 0 if it is not }
    FNextWake: Int64;
    procedure RemoveIt(Cue: TTextTrackCue);
    procedure SetTimer;
    procedure Wake;
    procedure March;
  public
    constructor Create(AMedia: TMediaHost);
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(const List: TCues);
    procedure Remove(const List: TCues);
    procedure TimeMarchesOn;
    procedure Reset;
    procedure RateChanged;
  end;

  { what tracks have to know of a media element }
  TMediaHost = class(THTMLElement)
  private
    FTracks: TTextTrackList;
    FTimeline: TCueTimeline;
  public
    procedure Trace(Visitor: TVisitor); override;
    function CurrentTime: Double; virtual; abstract;
    function LastSeekTime: Double; virtual; abstract;
    function PlaybackRate: Double; virtual; abstract;
    function IsPaused: Boolean; virtual; abstract;
    { there is something that could be shown }
    function HasMetadata: Boolean; virtual; abstract;
    { nothing has been played yet }
    function ShowsPoster: Boolean; virtual; abstract;
    procedure Pause; virtual; abstract;
    procedure TrackModeChanged(Track: TTextTrack); virtual; abstract;
    procedure TrackStateChanged(Track: TTextTrack); virtual; abstract;
    { an event for Target, in the order of the events of the element }
    procedure ScheduleEvent(const EventType: UnicodeString; Target: TEventTarget = nil); virtual; abstract;
    function TextTracks: TTextTrackList;
    function Timeline: TCueTimeline;
    { shows those that say default }
    procedure SelectTextTracks;
    property KnownTextTracks: TTextTrackList read FTracks;
  end;

const
  kTextTrackKinds: array[TTextTrackKind] of UnicodeString = ('subtitles', 'captions', 'descriptions', 'chapters',
    'metadata');
  kTextTrackModes: array[TTextTrackMode] of UnicodeString = ('disabled', 'hidden', 'showing');

{ Says what stands behind the members of cues, tracks and lists. }
procedure RegisterTextTracks;

implementation

uses
  Math, blink.event_loop, blink.idl, blink.names, blink.qualified_name;

type
  TListTask = class(TTask)
  public
    List: TTextTrackList;
    EventType: UnicodeString;
    Track: TTextTrack;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { something that happens to a cue: when, and what }
  TCueEvent = record
    Time: Double;
    Cue: TTextTrackCue;
  end;

{ The place of a cue, or -1. }
function IndexOfCue(const List: TCues; Cue: TTextTrackCue): SizeInt;
begin
  Result := High(List);
  while (Result >= 0) and (List[Result] <> Cue) do
    Dec(Result);
end;

procedure AppendCue(var List: TCues; Cue: TTextTrackCue);
begin
  SetLength(List, Length(List) + 1);
  List[High(List)] := Cue;
end;

{ --- TTextTrackCue --- }

constructor TTextTrackCue.Create(AStart, AEnd: Double);
begin
  FStartTime := AStart;
  FEndTime := AEnd;
end;

procedure TTextTrackCue.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTrack);
end;

function TTextTrackCue.IdlInterface: LongInt;
begin
  Result := iTextTrackCue;
end;

{ The timeline must not know a cue whose times are changing. It gets it back in DidChange. }
procedure TTextTrackCue.WillChange;
begin
  if (FTrack <> nil) and (FTrack.Media <> nil) then
    FTrack.Media.Timeline.Remove([Self]);
end;

{ With other times the cue may have another place in its track. }
procedure TTextTrackCue.DidChange(IsOrderChanged: Boolean);
begin
  if FTrack = nil then
    Exit;
  if IsOrderChanged and FTrack.FCues.Remove(Self) then
    FTrack.FCues.Add(Self);
  if (FTrack.Mode <> TTextTrackMode.kDisabled) and (FTrack.Media <> nil) then
    FTrack.Media.Timeline.Add([Self]);
end;

procedure TTextTrackCue.SetId(const Value: UnicodeString);
begin
  if FId = Value then
    Exit;
  WillChange;
  FId := Value;
  DidChange;
end;

procedure TTextTrackCue.SetStartTime(Value: Double);
begin
  if FStartTime = Value then
    Exit;
  WillChange;
  FStartTime := Value;
  DidChange(True);
end;

procedure TTextTrackCue.SetEndTime(Value: Double);
begin
  if FEndTime = Value then
    Exit;
  WillChange;
  FEndTime := Value;
  DidChange(True);
end;

procedure TTextTrackCue.SetPausesOnExit(Value: Boolean);
begin
  if FPausesOnExit = Value then
    Exit;
  WillChange;
  FPausesOnExit := Value;
  DidChange;
end;

{ --- TTextTrackCueList --- }

procedure TTextTrackCueList.Trace(Visitor: TVisitor);
var
  Cue: TTextTrackCue;
begin
  inherited Trace(Visitor);
  for Cue in Items do
    Visitor.Trace(Cue);
end;

function TTextTrackCueList.IdlInterface: LongInt;
begin
  Result := iTextTrackCueList;
end;

{ Looks for the place by halving, since a film can have thousands of texts. }
procedure TTextTrackCueList.Add(Cue: TTextTrackCue);
var
  First, Last, Middle: SizeInt;
begin
  First := 0;
  Last := Length(Items);
  { behind all that are not after it }
  while First < Last do
  begin
    Middle := (First + Last) div 2;
    if (Cue.StartTime < Items[Middle].StartTime)
      or ((Cue.StartTime = Items[Middle].StartTime) and (Cue.EndTime > Items[Middle].EndTime)) then
      Last := Middle
    else
      First := Middle + 1;
  end;
  if (First > 0) and (Items[First - 1] = Cue) then
    Exit;
  Insert(Cue, Items, First);
end;

function TTextTrackCueList.Remove(Cue: TTextTrackCue): Boolean;
var
  I: SizeInt;
begin
  I := IndexOfCue(Items, Cue);
  Result := I >= 0;
  if Result then
    Delete(Items, I, 1);
end;

{ --- TTextTrack --- }

constructor TTextTrack.Create(AKind: TTextTrackKind; const ALabel, ALanguage: UnicodeString; ASource: THTMLElement);
begin
  FKind := AKind;
  TrackLabel := ALabel;
  Language := ALanguage;
  Source := ASource;
end;

procedure TTextTrack.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FCues);
  Visitor.Trace(FActiveCues);
  Visitor.Trace(FList);
  Visitor.Trace(Source);
  Visitor.Trace(TrackElement);
end;

function TTextTrack.IdlInterface: LongInt;
begin
  Result := iTextTrack;
end;

function TTextTrack.EventRealm: TRealm;
begin
  Result := Source.EventRealm;
end;

{ The media element that has it now. }
function TTextTrack.Media: TMediaHost;
begin
  Result := nil;
  if FList <> nil then
    Result := FList.FOwner;
end;

function TTextTrack.IsVisualKind: Boolean;
begin
  Result := FKind in [TTextTrackKind.kSubtitles, TTextTrackKind.kCaptions];
end;

{ Only an element <track> can say so. }
function TTextTrack.IsDefault: Boolean;
begin
  Result := (TrackElement <> nil) and TrackElement.HasAttribute(kDefaultAttr);
end;

function TTextTrack.EnsureCues: TTextTrackCueList;
begin
  if FCues = nil then
    FCues := TTextTrackCueList.Create;
  Result := FCues;
end;

{ A disabled track is not followed at all: its cues leave the timeline. }
procedure TTextTrack.SetMode(Value: TTextTrackMode);
begin
  if FMode = Value then
    Exit;
  if (FCues <> nil) and (Media <> nil) and (Value = TTextTrackMode.kDisabled) then
    Media.Timeline.Remove(FCues.Items);
  FMode := Value;
  if (Value <> TTextTrackMode.kDisabled) and (State = TTextTrackState.kLoaded) and (FCues <> nil)
    and (Media <> nil) then
    Media.Timeline.Add(FCues.Items);
  if Media <> nil then
    Media.TrackModeChanged(Self);
end;

function TTextTrack.Cues: TTextTrackCueList;
begin
  if FMode = TTextTrackMode.kDisabled then
    Result := nil
  else
    Result := EnsureCues;
end;

{ Those that are to be seen now, in the same list object each time. }
function TTextTrack.ActiveCues: TTextTrackCueList;
var
  Cue: TTextTrackCue;
begin
  if (FCues = nil) or (FMode = TTextTrackMode.kDisabled) then
    Exit(nil);
  if FActiveCues = nil then
    FActiveCues := TTextTrackCueList.Create;
  FActiveCues.Items := nil;
  for Cue in FCues.Items do
    if Cue.IsActive then
      AppendCue(FActiveCues.Items, Cue);
  Result := FActiveCues;
end;

procedure TTextTrack.Reset;
var
  Cue: TTextTrackCue;
begin
  if FCues = nil then
    Exit;
  if Media <> nil then
    Media.Timeline.Remove(FCues.Items);
  for Cue in FCues.Items do
    Cue.FTrack := nil;
  FCues.Items := nil;
  if FActiveCues <> nil then
    FActiveCues.Items := nil;
end;

{ Many at once, when a file has been read. }
procedure TTextTrack.AddCues(const List: TCues);
var
  Cue: TTextTrackCue;
begin
  for Cue in List do
  begin
    Cue.FTrack := Self;
    EnsureCues.Add(Cue);
  end;
  if (Media <> nil) and (FMode <> TTextTrackMode.kDisabled) then
    Media.Timeline.Add(EnsureCues.Items);
end;

{ For addCue(). A cue that is in another track leaves that one. }
procedure TTextTrack.AddCue(Cue: TTextTrackCue);
begin
  if IsNan(Cue.StartTime) or IsNan(Cue.EndTime) then
    Exit;
  if Cue.FTrack <> nil then
    Cue.FTrack.RemoveCue(Cue);
  Cue.FTrack := Self;
  EnsureCues.Add(Cue);
  if (Media <> nil) and (FMode <> TTextTrackMode.kDisabled) then
    Media.Timeline.Add([Cue]);
end;

function TTextTrack.RemoveCue(Cue: TTextTrackCue): Boolean;
begin
  Result := Cue.FTrack = Self;
  if not Result then
    Exit;
  FCues.Remove(Cue);
  Cue.FTrack := nil;
  if Media <> nil then
    Media.Timeline.Remove([Cue]);
end;

{ --- TTextTrackList --- }

procedure TListTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(List);
  Visitor.Trace(Track);
end;

{ addtrack, removetrack and change come after the script that has caused them. }
procedure TListTask.Run;
var
  E: TEvent;
begin
  if Track = nil then
    E := TEvent.Create(EventType)
  else
  begin
    E := TEvent.CreateOf(iTrackEvent, EventType, False, False);
    E.Fields.PutObj('track', Track);
  end;
  E.IsTrusted := True;
  List.DispatchEvent(E);
end;

constructor TTextTrackList.Create(AOwner: TMediaHost);
begin
  FOwner := AOwner;
end;

procedure TTextTrackList.Trace(Visitor: TVisitor);
var
  Track: TTextTrack;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FOwner);
  for Track in Items do
    Visitor.Trace(Track);
end;

function TTextTrackList.IdlInterface: LongInt;
begin
  Result := iTextTrackList;
end;

function TTextTrackList.EventRealm: TRealm;
begin
  Result := FOwner.EventRealm;
end;

procedure TTextTrackList.Post(const EventType: UnicodeString; Track: TTextTrack);
var
  Task: TListTask;
begin
  Task := TListTask.Create;
  Task.List := Self;
  Task.EventType := EventType;
  Task.Track := Track;
  PostTask(Task);
end;

procedure TTextTrackList.PostChange;
begin
  Post('change', nil);
end;

function TTextTrackList.IndexOf(Track: TTextTrack): LongInt;
begin
  Result := High(Items);
  while (Result >= 0) and (Items[Result] <> Track) do
    Dec(Result);
end;

{ The tracks of elements come first, in the order of these; then those of scripts. }
procedure TTextTrackList.Append(Track: TTextTrack);
var
  Index: LongInt;
  Node: TNode;
begin
  if Track.TrackElement = nil then
    Index := Length(Items)
  else
  begin
    { as many <track> are before it }
    Index := 0;
    Node := Track.TrackElement.PreviousSibling;
    while Node <> nil do
    begin
      if (Node is TElement) and (TElement(Node).HTMLTag = kTrackTag) then
        Inc(Index);
      Node := Node.PreviousSibling;
    end;
    if Index > FCountOfElements then
      Index := FCountOfElements;
    Inc(FCountOfElements);
  end;
  Insert(Track, Items, Index);
  Track.FList := Self;
  Post('addtrack', Track);
end;

procedure TTextTrackList.Remove(Track: TTextTrack);
var
  Index: LongInt;
begin
  Index := IndexOf(Track);
  if Index < 0 then
    Exit;
  if Track.FCues <> nil then
    FOwner.Timeline.Remove(Track.FCues.Items);
  Track.FList := nil;
  Delete(Items, Index, 1);
  if Track.TrackElement <> nil then
    Dec(FCountOfElements);
  Post('removetrack', Track);
end;

{ --- TCueTimeline --- }

constructor TCueTimeline.Create(AMedia: TMediaHost);
begin
  FMedia := AMedia;
  FLastTime := -1;
end;

procedure TCueTimeline.Trace(Visitor: TVisitor);
var
  Cue: TTextTrackCue;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FMedia);
  for Cue in FCues do
    Visitor.Trace(Cue);
  for Cue in FActive do
    Visitor.Trace(Cue);
  for Cue in FNew do
    Visitor.Trace(Cue);
end;

{ New cues are noted in FNew too, so that they do not count as missed if their time is over. }
procedure TCueTimeline.Add(const List: TCues);
var
  Cue: TTextTrackCue;
begin
  for Cue in List do
  begin
    if IndexOfCue(FNew, Cue) < 0 then
      AppendCue(FNew, Cue);
    if IndexOfCue(FCues, Cue) < 0 then
      AppendCue(FCues, Cue);
  end;
  if not FMedia.ShowsPoster then
    TimeMarchesOn;
end;

{ A cue that goes while it is shown is not shown any more, and gets no event for that. }
procedure TCueTimeline.RemoveIt(Cue: TTextTrackCue);
var
  I: SizeInt;
begin
  I := IndexOfCue(FNew, Cue);
  if I >= 0 then
    Delete(FNew, I, 1);
  I := IndexOfCue(FCues, Cue);
  if I >= 0 then
    Delete(FCues, I, 1);
  I := IndexOfCue(FActive, Cue);
  if I >= 0 then
  begin
    Delete(FActive, I, 1);
    Cue.IsActive := False;
  end;
end;

{ Others may have to be told that something changes. }
procedure TCueTimeline.Remove(const List: TCues);
var
  Cue: TTextTrackCue;
begin
  for Cue in List do
    RemoveIt(Cue);
  if not FMedia.ShowsPoster then
    TimeMarchesOn;
end;

{ of a cue that ends before it begins }
function LastMoment(Cue: TTextTrackCue): Double; inline;
begin
  Result := Max(Cue.StartTime, Cue.EndTime);
end;

{ The order of events: by time, then by track, then by the place in the track. }
function IsEventBefore(const A, B: TCueEvent): Boolean;
var
  List: TTextTrackList;
begin
  if A.Time <> B.Time then
    Exit(A.Time < B.Time);
  if A.Cue.Track <> B.Cue.Track then
  begin
    List := A.Cue.Track.FList;
    Exit(List.IndexOf(A.Cue.Track) < List.IndexOf(B.Cue.Track));
  end;
  if A.Cue.Track = nil then
    Exit(False);
  Result := IndexOfCue(A.Cue.Track.FCues.Items, A.Cue) < IndexOfCue(B.Cue.Track.FCues.Items, B.Cue);
end;

{ "Time marches on", as the HTML standard calls it: compares what is to be seen now with what was seen the last time,
  and fires enter, exit and cuechange. The numbers of the steps there are left out here. }
procedure TCueTimeline.March;
var
  Time, SeekTime: Double;
  Current, Previous, Missed: TCues;
  Cue: TTextTrackCue;
  Events: array of TCueEvent;
  Affected: array of TTextTrack;
  Track: TTextTrack;
  IsChanged: Boolean;
  I: SizeInt;

  { Puts an event into the sorted list. }
  procedure AddEvent(ATime: Double; ACue: TTextTrackCue);
  var
    E: TCueEvent;
    Place: SizeInt;
  begin
    E.Time := ATime;
    E.Cue := ACue;
    Place := Length(Events);
    while (Place > 0) and IsEventBefore(E, Events[Place - 1]) do
      Dec(Place);
    Insert(E, Events, Place);
  end;

  { Notes a track once, in the order of the list of tracks. }
  procedure AddTrack(ATrack: TTextTrack);
  var
    Place: SizeInt;
  begin
    for Place := 0 to High(Affected) do
      if Affected[Place] = ATrack then
        Exit;
    Place := Length(Affected);
    while (Place > 0) and (ATrack.FList.IndexOf(ATrack) < ATrack.FList.IndexOf(Affected[Place - 1])) do
      Dec(Place);
    Insert(ATrack, Affected, Place);
  end;

begin
  Current := nil;
  Missed := nil;
  Events := nil;
  Affected := nil;
  Time := FMedia.CurrentTime;
  { Which cues does this moment lie in? }
  if FMedia.HasMetadata then
    for Cue in FCues do
      if (Cue.StartTime <= Time) and (Time <= LastMoment(Cue)) then
        AppendCue(Current, Cue);
  Previous := FActive;
  SeekTime := FMedia.LastSeekTime;
  { Short cues can begin and end between two looks. They get both events. After a jump nothing counts as missed. }
  if (FLastTime >= 0) and (SeekTime < Time) then
    for Cue in FCues do
      if (Cue.StartTime > Max(SeekTime, FLastTime)) and (LastMoment(Cue) < Time) and (IndexOfCue(FNew, Cue) < 0) then
        AppendCue(Missed, Cue);
  FNew := nil;
  FLastTime := Time;

  IsChanged := Missed <> nil;
  for Cue in Previous do
    if Cue.IsActive and (IndexOfCue(Current, Cue) < 0) then
      IsChanged := True;
  for Cue in Current do
    if not Cue.IsActive then
      IsChanged := True;
  { Mostly nothing has happened. }
  if not IsChanged then
    Exit;

  { A cue can ask for the film to stop at its end. }
  for Cue in Previous do
    if Cue.PausesOnExit and Cue.IsActive and (IndexOfCue(Current, Cue) < 0) and not FMedia.IsPaused then
      FMedia.Pause;
  for Cue in Missed do
    if Cue.PausesOnExit and not FMedia.IsPaused then
      FMedia.Pause;

  for Cue in Missed do
  begin
    AddEvent(Cue.StartTime, Cue);
    if Cue.StartTime < Cue.EndTime then
      AddEvent(Cue.EndTime, Cue);
  end;
  for Cue in Previous do
    if IndexOfCue(Current, Cue) < 0 then
      AddEvent(Cue.EndTime, Cue);
  for Cue in Current do
    if IndexOfCue(Previous, Cue) < 0 then
      AddEvent(Cue.StartTime, Cue);

  { Now the events are fired in their order. }
  for I := 0 to High(Events) do
  begin
    Cue := Events[I].Cue;
    if Cue.Track <> nil then
      AddTrack(Cue.Track);
    if Cue.StartTime >= Cue.EndTime then
    begin
      FMedia.ScheduleEvent('enter', Cue);
      FMedia.ScheduleEvent('exit', Cue);
    end
    else if Events[I].Time = Cue.StartTime then
      FMedia.ScheduleEvent('enter', Cue)
    else
      FMedia.ScheduleEvent('exit', Cue);
  end;
  for Track in Affected do
  begin
    FMedia.ScheduleEvent('cuechange', Track);
    if Track.TrackElement <> nil then
      FMedia.ScheduleEvent('cuechange', Track.TrackElement);
  end;

  for Cue in Current do
    Cue.IsActive := True;
  for Cue in Previous do
    if IndexOfCue(Current, Cue) < 0 then
      Cue.IsActive := False;
  FActive := Current;
end;

{ A change that comes while we are at it is not lost: then it is done again. }
procedure TCueTimeline.TimeMarchesOn;
begin
  if FIgnore > 0 then
  begin
    FIsWanted := True;
    Exit;
  end;
  Inc(FIgnore);
  if FMedia.GetDocument <> nil then
    March;
  Dec(FIgnore);
  if FIsWanted then
  begin
    FIsWanted := False;
    if not FMedia.ShowsPoster then
      TimeMarchesOn;
  end;
  SetTimer;
end;

{ Wakes us when the next cue begins or ends. So nothing has to be looked at many times a second. }
procedure TCueTimeline.SetTimer;
var
  Time, Next: Double;
  Cue: TTextTrackCue;
  Wait: Int64;
begin
  if FMedia.IsPaused or (FMedia.PlaybackRate <= 0) then
    Exit;
  Time := FMedia.CurrentTime;
  Next := Infinity;
  for Cue in FCues do
    if Cue.StartTime > Time then
      Next := Min(Next, Cue.StartTime)
    else if LastMoment(Cue) >= Time then
      Next := Min(Next, LastMoment(Cue));
  if IsInfinite(Next) then
    Exit;
  { a little later, so that it is over then }
  Wait := Round(Min((Next - Time) / FMedia.PlaybackRate * 1E6 + 1000, 1E12));
  if (FNextWake <> 0) and (FNextWake <= LoopTime + Wait) then
    Exit;
  FNextWake := LoopTime + Wait;
  PostMethod(Self, Wake, Wait / 1000);
end;

{ Playing may have been stopped in the meantime. }
procedure TCueTimeline.Wake;
begin
  FNextWake := 0;
  if not FMedia.IsPaused and not FMedia.ShowsPoster then
    TimeMarchesOn;
end;

{ Another film comes. }
procedure TCueTimeline.Reset;
var
  Cue: TTextTrackCue;
begin
  for Cue in FActive do
    Cue.IsActive := False;
  FActive := nil;
  FLastTime := -1;
end;

procedure TCueTimeline.RateChanged;
begin
  SetTimer;
end;

{ --- TMediaHost --- }

procedure TMediaHost.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTracks);
  Visitor.Trace(FTimeline);
end;

function TMediaHost.TextTracks: TTextTrackList;
begin
  if FTracks = nil then
    FTracks := TTextTrackList.Create(Self);
  Result := FTracks;
end;

function TMediaHost.Timeline: TCueTimeline;
begin
  if FTimeline = nil then
    FTimeline := TCueTimeline.Create(Self);
  Result := FTimeline;
end;

{ Shows the first track with default of each group, unless one of that group is shown already. Tracks with data for
  scripts are only followed. }
procedure TMediaHost.SelectTextTracks;
type
  TGroup = (kTexts, kDescriptions, kChapters, kMetadata);
const
  kGroups: array[TTextTrackKind] of TGroup = (TGroup.kTexts, TGroup.kTexts, TGroup.kDescriptions, TGroup.kChapters,
    TGroup.kMetadata);
var
  HasVisible: array[TGroup] of Boolean;
  Chosen: array[TGroup] of TTextTrack;
  Group: TGroup;
  Track: TTextTrack;
begin
  if FTracks = nil then
    Exit;
  for Group := Low(TGroup) to High(TGroup) do
  begin
    HasVisible[Group] := False;
    Chosen[Group] := nil;
  end;
  for Track in FTracks.Items do
    if Track.Mode = TTextTrackMode.kShowing then
      HasVisible[kGroups[Track.Kind]] := True;
  for Track in FTracks.Items do
    if not Track.HasBeenConfigured and Track.IsDefault then
    begin
      Group := kGroups[Track.Kind];
      if Group = TGroup.kMetadata then
      begin
        if Track.Mode = TTextTrackMode.kDisabled then
          Track.SetMode(TTextTrackMode.kHidden);
      end
      else if (Chosen[Group] = nil) and not HasVisible[Group] then
        Chosen[Group] := Track;
    end;
  for Group := Low(TGroup) to High(TGroup) do
    if Chosen[Group] <> nil then
      Chosen[Group].SetMode(TTextTrackMode.kShowing);
end;

{ --- for scripts --- }

function Cue(C: TCall): TTextTrackCue; inline;
begin
  Result := TTextTrackCue(C.This);
end;

procedure GetTrack(C: TCall); begin C.Return(Cue(C).Track); end;
procedure GetId(C: TCall); begin C.ReturnText(Cue(C).Id); end;
procedure PutId(C: TCall); begin Cue(C).SetId(C.Text(0)); end;
procedure GetStart(C: TCall); begin C.ReturnNumber(Cue(C).StartTime); end;
procedure PutStart(C: TCall); begin Cue(C).SetStartTime(C.Number(0)); end;
procedure GetEnd(C: TCall); begin C.ReturnNumber(Cue(C).EndTime); end;
procedure PutEnd(C: TCall); begin Cue(C).SetEndTime(C.Number(0)); end;
procedure GetPause(C: TCall); begin C.ReturnFlag(Cue(C).PausesOnExit); end;
procedure PutPause(C: TCall); begin Cue(C).SetPausesOnExit(C.Flag(0)); end;

function CountOfCues(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TTextTrackCueList(Obj).Items);
end;

procedure GetCueCount(C: TCall); begin C.ReturnInt(CountOfCues(C.This)); end;

procedure GetCueAt(C: TCall);
begin
  if C.Int(0) < Length(TTextTrackCueList(C.This).Items) then
    C.Return(TTextTrackCueList(C.This).Items[C.Int(0)])
  else
    C.ReturnNull;
end;

{ null if there is none, or if the id is empty. }
procedure GetCueById(C: TCall);
var
  One: TTextTrackCue;
begin
  for One in TTextTrackCueList(C.This).Items do
    if (One.Id <> '') and (One.Id = C.Text(0)) then
    begin
      C.Return(One);
      Exit;
    end;
  C.ReturnNull;
end;

function Track(C: TCall): TTextTrack; inline;
begin
  Result := TTextTrack(C.This);
end;

procedure GetKind(C: TCall); begin C.ReturnText(kTextTrackKinds[Track(C).Kind]); end;
procedure GetLabel(C: TCall); begin C.ReturnText(Track(C).TrackLabel); end;
procedure GetLanguage(C: TCall); begin C.ReturnText(Track(C).Language); end;
procedure GetTrackId(C: TCall); begin C.ReturnText(Track(C).Id); end;
procedure GetMode(C: TCall); begin C.ReturnText(kTextTrackModes[Track(C).Mode]); end;
procedure PutMode(C: TCall); begin Track(C).SetMode(TTextTrackMode(C.Int(0))); end;
procedure GetCues(C: TCall); begin C.Return(Track(C).Cues); end;
procedure GetActiveCues(C: TCall); begin C.Return(Track(C).ActiveCues); end;
procedure AddCue(C: TCall); begin Track(C).AddCue(TTextTrackCue(C.Obj(0))); end;

procedure RemoveCue(C: TCall);
begin
  if not Track(C).RemoveCue(TTextTrackCue(C.Obj(0))) then
    C.Throw(TDOMExceptionCode.kNotFoundError, 'The specified cue is not listed in the TextTrack''s list of cues.');
end;

function CountOfTracks(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TTextTrackList(Obj).Items);
end;

procedure GetTrackCount(C: TCall); begin C.ReturnInt(CountOfTracks(C.This)); end;

procedure GetTrackAt(C: TCall);
begin
  if C.Int(0) < Length(TTextTrackList(C.This).Items) then
    C.Return(TTextTrackList(C.This).Items[C.Int(0)])
  else
    C.ReturnNull;
end;

procedure GetTrackById(C: TCall);
var
  One: TTextTrack;
begin
  for One in TTextTrackList(C.This).Items do
    if (One.Id <> '') and (One.Id = C.Text(0)) then
    begin
      C.Return(One);
      Exit;
    end;
  C.ReturnNull;
end;

procedure RegisterTextTracks;
begin
  Getter(TextTrackCue_track, GetTrack);
  Attribute(TextTrackCue_id, GetId, PutId);
  Attribute(TextTrackCue_startTime, GetStart, PutStart);
  Attribute(TextTrackCue_endTime, GetEnd, PutEnd);
  Attribute(TextTrackCue_pauseOnExit, GetPause, PutPause);
  Getter(TextTrackCueList_length, GetCueCount);
  Method(TextTrackCueList_getCueById, GetCueById);
  SpecialHandlers(iTextTrackCueList).Length := CountOfCues;
  SpecialHandlers(iTextTrackCueList).Item := GetCueAt;
  Getter(TextTrack_kind, GetKind);
  Getter(TextTrack_label, GetLabel);
  Getter(TextTrack_language, GetLanguage);
  Getter(TextTrack_id, GetTrackId);
  Attribute(TextTrack_mode, GetMode, PutMode);
  Getter(TextTrack_cues, GetCues);
  Getter(TextTrack_activeCues, GetActiveCues);
  Method(TextTrack_addCue, AddCue);
  Method(TextTrack_removeCue, RemoveCue);
  Getter(TextTrackList_length, GetTrackCount);
  Method(TextTrackList_getTrackById, GetTrackById);
  SpecialHandlers(iTextTrackList).Length := CountOfTracks;
  SpecialHandlers(iTextTrackList).Item := GetTrackAt;
end;

end.
