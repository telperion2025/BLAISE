{ blink.performance - window.performance: the clock of a page, the marks and measures of its scripts, the times of its
  loading, and PerformanceObserver, which tells of all these. After core/timing of Blink, Chromium 150.0.7871.323:
  performance.*, performance_user_timing.*, performance_entry.*, performance_mark.*, performance_measure.*,
  performance_observer.*, performance_observer_entry_list.*, performance_timing.* and performance_navigation_timing.*.
  Copyright (C) 2010, 2012 Google Inc., (C) 2012 Intel Inc. and 2015-2026 The Chromium Authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: there are only the entries mark, measure and navigation, and supportedEntryTypes says so. The
  clock of a page starts when its answer is there and not when somebody asks for it, so all times of the network are 0.
  What the page has loaded besides is not recorded. }
unit blink.performance;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

{ Tells the bindings which procedure stands behind each member of these interfaces. }
procedure RegisterPerformance;

implementation

uses
  blaise.platform, base.time.time, v8.isolate, v8.objects, v8.js_objects, v8.object_, v8.roots, blink.dom_window,
    blink.event_loop,
    blink.heap,
  blink.idl, blink.local_frame, blink.script_wrappable, blink.structured_clone, blink.v8_binding;

type
  { What an entry tells about. kNone: a word that this program does not know. }
  TEntryKind = (kNone, kMark, kMeasure, kNavigation);
  TEntryKinds = set of TEntryKind;

  { One thing that has happened, with its time in milliseconds on the clock of the page. }
  TPerformanceEntry = class(TScriptWrappable)
  public
    Kind: TEntryKind;
    Name: UnicodeString;
    StartTime, Duration: Double;
    { of marks and measures: a copy of what the script has added, or null }
    Detail: TTagged;
    { of a navigation: the window whose loading it tells about }
    Window: TDOMWindow;
    constructor Create(AKind: TEntryKind; const AName: UnicodeString; AStart, ADuration: Double);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TEntries = array of TPerformanceEntry;

  { What an observer gets: the entries that have come since the last time. }
  TPerformanceObserverEntryList = class(TScriptWrappable)
  public
    Entries: TEntries;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { An observer hears either of several types that it names together, or of single ones that it adds one after another.
    It cannot change from one way to the other. }
  TObserverType = (kUnknown, kEntryTypes, kType);

  TPerformanceObserver = class(TScriptWrappable)
  public
    Realm: TRealm;
    Callback: TTagged;
    { what it waits for }
    Filter: TEntryKinds;
    ObserverType: TObserverType;
    { what it has not been told yet }
    Entries: TEntries;
    { it is still to hear how many entries were lost before it came }
    IsNew: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { All that a window or a worker keeps of these things. It is one of the parts of the window. }
  TTimeline = class(TScriptWrappable)
  public
    { when the clock of the page was at 0, in milliseconds since 1970 }
    Origin: Double;
    { In the order of their times. Those with the same time are in the order in which they were made. }
    Marks, Measures: TEntries;
    { made when somebody asks for it }
    Navigation: TPerformanceEntry;
    { all that observe something, and those of them that have something to hear }
    Observers, Active: array of TPerformanceObserver;
    procedure Trace(Visitor: TVisitor); override;
  end;

const
  kKindNames: array[TEntryKind] of UnicodeString = ('', 'mark', 'measure', 'navigation');
  kKindInterfaces: array[TEntryKind] of LongInt = (iPerformanceEntry, iPerformanceMark, iPerformanceMeasure,
    iPerformanceNavigationTiming);

type
  { The attributes of performance.timing, in the order of the interface file. }
  TTimingName = (navigationStart, unloadEventStart, unloadEventEnd, redirectStart, redirectEnd, fetchStart,
    domainLookupStart, domainLookupEnd, connectStart, connectEnd, secureConnectionStart, requestStart, responseStart,
    responseEnd, domLoading, domInteractive, domContentLoadedEventStart, domContentLoadedEventEnd, domComplete,
    loadEventStart, loadEventEnd);

const
  kTimingNames: array[TTimingName] of PAnsiChar = ('navigationStart', 'unloadEventStart', 'unloadEventEnd',
    'redirectStart', 'redirectEnd', 'fetchStart', 'domainLookupStart', 'domainLookupEnd', 'connectStart', 'connectEnd',
    'secureConnectionStart', 'requestStart', 'responseStart', 'responseEnd', 'domLoading', 'domInteractive',
    'domContentLoadedEventStart', 'domContentLoadedEventEnd', 'domComplete', 'loadEventStart', 'loadEventEnd');

procedure TraceEntries(const Entries: TEntries; Visitor: TVisitor);
var
  I: LongInt;
begin
  for I := 0 to High(Entries) do
    Visitor.Trace(Entries[I]);
end;

constructor TPerformanceEntry.Create(AKind: TEntryKind; const AName: UnicodeString; AStart, ADuration: Double);
begin
  Kind := AKind;
  Name := AName;
  StartTime := AStart;
  Duration := ADuration;
  Detail := NullValue;
end;

procedure TPerformanceEntry.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Detail);
  Visitor.Trace(Window);
end;

{ One class serves for all kinds of entries; which interface scripts see depends on the kind. }
function TPerformanceEntry.IdlInterface: LongInt;
begin
  Result := kKindInterfaces[Kind];
end;

procedure TPerformanceObserverEntryList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  TraceEntries(Entries, Visitor);
end;

function TPerformanceObserverEntryList.IdlInterface: LongInt;
begin
  Result := iPerformanceObserverEntryList;
end;

procedure TPerformanceObserver.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.TraceValue(Callback);
  TraceEntries(Entries, Visitor);
end;

function TPerformanceObserver.IdlInterface: LongInt;
begin
  Result := iPerformanceObserver;
end;

{ An observer that observes something stays alive in this list, even if the script has forgotten it. }
procedure TTimeline.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  TraceEntries(Marks, Visitor);
  TraceEntries(Measures, Visitor);
  Visitor.Trace(Navigation);
  for I := 0 to High(Observers) do
    Visitor.Trace(Observers[I]);
  for I := 0 to High(Active) do
    Visitor.Trace(Active[I]);
end;

{ --- the times of a page --- }

{ The timeline of a window or a worker. It is made for the first who asks. The time on the wall is read once, so that
  performance.timeOrigin never changes, even if somebody sets the clock of the computer. }
function TimelineOf(W: TDOMWindow): TTimeline;
begin
  Result := TTimeline(W.Parts['timeline']);
  if Result = nil then
  begin
    Result := TTimeline.Create;
    Result.Origin := (TTime.Now - TTime.UnixEpoch).InMicroseconds / Double(1000) - W.Now;
    W.Parts['timeline'] := Result;
  end;
end;

{ The window or worker of the object that a handler was called for: performance, performance.timing or
  performance.navigation. }
function WindowOf(C: TCall): TDOMWindow; inline;
begin
  Result := TWindowPart(C.This).Window;
end;

{ When something of the loading happened, on the clock of the page. 0 if it has not happened yet, or if there is nothing
  to be known about it. IsThere tells the first of these from times that really are 0. }
function TimeOf(W: TDOMWindow; Name: TTimingName; out IsThere: Boolean): Double;

  function Moment(M: TLoadMoment): Double;
  begin
    Result := W.Moments[M];
    IsThere := Result >= 0;
    if not IsThere then
      Result := 0;
  end;

begin
  IsThere := True;
  Result := 0;
  case Name of
    { There was no page before this one that may be told about, no redirect, and no TLS. }
    TTimingName.unloadEventStart, TTimingName.unloadEventEnd, TTimingName.redirectStart, TTimingName.redirectEnd,
      TTimingName.secureConnectionStart: IsThere := False;
    TTimingName.domInteractive: Result := Moment(TLoadMoment.kInteractive);
    TTimingName.domContentLoadedEventStart: Result := Moment(TLoadMoment.kContentLoadedStart);
    TTimingName.domContentLoadedEventEnd: Result := Moment(TLoadMoment.kContentLoadedEnd);
    TTimingName.domComplete: Result := Moment(TLoadMoment.kComplete);
    TTimingName.loadEventStart: Result := Moment(TLoadMoment.kLoadStart);
    TTimingName.loadEventEnd: Result := Moment(TLoadMoment.kLoadEnd);
  end;
end;

{ The same as performance.timing has it: whole milliseconds since 1970. }
function WallTimeOf(W: TDOMWindow; Name: TTimingName): Int64;
var
  T: Double;
  IsThere: Boolean;
begin
  T := TimeOf(W, Name, IsThere);
  if IsThere then
    Result := Trunc(TimelineOf(W).Origin + T)
  else
    Result := 0;
end;

{ Which attribute of performance.timing that is. False if there is none of that name. }
function FindTimingName(const Name: UnicodeString; out Which: TTimingName): Boolean;
var
  N: TTimingName;
begin
  for N := Low(TTimingName) to High(TTimingName) do
    if Name = UnicodeString(kTimingNames[N]) then
    begin
      Which := N;
      Exit(True);
    end;
  Which := TTimingName.navigationStart;
  Result := False;
end;

{ --- lists of entries --- }

{ Puts it behind all that have the same time or an earlier one. Nearly always that is the end. }
procedure InsertSorted(var Entries: TEntries; Entry: TPerformanceEntry);
var
  Index: LongInt;
begin
  Index := Length(Entries);
  while (Index > 0) and (Entries[Index - 1].StartTime > Entry.StartTime) do
    Dec(Index);
  Insert(Entry, Entries, Index);
end;

{ In the order of their times. Those with equal times stay as they are. }
function Sorted(const Entries: TEntries): TEntries;
var
  I: LongInt;
begin
  Result := nil;
  for I := 0 to High(Entries) do
    InsertSorted(Result, Entries[I]);
end;

{ Of two lists that are in order one that is so too. With the same time, those of A come first. }
function Merged(const A, B: TEntries): TEntries;
var
  I, J, K: LongInt;
begin
  Result := nil;
  SetLength(Result, Length(A) + Length(B));
  I := 0;
  J := 0;
  for K := 0 to High(Result) do
    if (J > High(B)) or ((I <= High(A)) and (A[I].StartTime <= B[J].StartTime)) then
    begin
      Result[K] := A[I];
      Inc(I);
    end
    else
    begin
      Result[K] := B[J];
      Inc(J);
    end;
end;

function KindOfName(const Name: UnicodeString): TEntryKind;
var
  Kind: TEntryKind;
begin
  for Kind := Succ(Low(TEntryKind)) to High(TEntryKind) do
    if Name = kKindNames[Kind] then
      Exit(Kind);
  Result := TEntryKind.kNone;
end;

{ What the arguments of getEntriesByName and its like leave of a list. Name = nil or Kind = nil: that does not matter. }
function Filtered(const Entries: TEntries; Name, Kind: PUnicodeString): TEntries;
var
  I, Count: LongInt;
begin
  Result := nil;
  SetLength(Result, Length(Entries));
  Count := 0;
  for I := 0 to High(Entries) do
    if ((Name = nil) or (Entries[I].Name = Name^)) and ((Kind = nil) or (kKindNames[Entries[I].Kind] = Kind^)) then
    begin
      Result[Count] := Entries[I];
      Inc(Count);
    end;
  SetLength(Result, Count);
end;

{ The one entry about the loading of the page. A worker has none. Its duration grows until the event load is over. }
function NavigationOf(W: TDOMWindow): TPerformanceEntry;
var
  Line: TTimeline;
  IsThere: Boolean;
begin
  if W.Document = nil then
    Exit(nil);
  Line := TimelineOf(W);
  if Line.Navigation = nil then
  begin
    Line.Navigation := TPerformanceEntry.Create(TEntryKind.kNavigation, W.Document.Url, 0, 0);
    Line.Navigation.Window := W;
  end;
  Result := Line.Navigation;
  Result.Duration := TimeOf(W, TTimingName.loadEventEnd, IsThere);
end;

{ All entries of a page in the order of their times. }
function AllEntries(W: TDOMWindow): TEntries;
var
  Line: TTimeline;
  Navigation: TPerformanceEntry;
  First: TEntries;
begin
  Line := TimelineOf(W);
  First := nil;
  Navigation := NavigationOf(W);
  if Navigation <> nil then
    First := [Navigation];
  Result := Merged(Merged(First, Line.Marks), Line.Measures);
end;

procedure ReturnEntries(C: TCall; const Entries: TEntries);
var
  Objects: array of TScriptWrappable;
  I: LongInt;
begin
  Objects := nil;
  SetLength(Objects, Length(Entries));
  for I := 0 to High(Entries) do
    Objects[I] := Entries[I];
  C.ReturnObjects(Objects);
end;

{ getEntriesByName(name, type) of both interfaces that have it. The second argument may be left out. }
procedure ReturnByName(C: TCall; const Entries: TEntries);
var
  Name, Kind: UnicodeString;
begin
  Name := C.Text(0);
  if C.Has(1) then
  begin
    Kind := C.Text(1);
    ReturnEntries(C, Filtered(Entries, @Name, @Kind));
  end
  else
    ReturnEntries(C, Filtered(Entries, @Name, nil));
end;

procedure ReturnByType(C: TCall; const Entries: TEntries);
var
  Kind: UnicodeString;
begin
  Kind := C.Text(0);
  ReturnEntries(C, Filtered(Entries, nil, @Kind));
end;

procedure GetEntries(C: TCall); begin ReturnEntries(C, AllEntries(WindowOf(C))); end;
procedure GetEntriesByName(C: TCall); begin ReturnByName(C, AllEntries(WindowOf(C))); end;
procedure GetEntriesByType(C: TCall); begin ReturnByType(C, AllEntries(WindowOf(C))); end;

{ --- observers --- }

{ Brings to all observers what has come for them. An observer that gets something new from the function of another one
  hears of it in the next round. }
procedure DeliverEntries(W: TDOMWindow);
var
  Line: TTimeline;
  List: array of TPerformanceObserver;
  O: TPerformanceObserver;
  Entries: TPerformanceObserverEntryList;
  Options, This: TTagged;
  I: LongInt;
begin
  Line := TimelineOf(W);
  List := Copy(Line.Active);
  Line.Active := nil;
  for I := 0 to High(List) do
  begin
    O := List[I];
    if O.Entries = nil then
      Continue;
    Entries := TPerformanceObserverEntryList.Create;
    Entries.Entries := O.Entries;
    O.Entries := nil;
    Options := NewObject;
    { Nothing is ever lost here, as there is no limit to what is kept. }
    if O.IsNew then
      SetField(Options, 'droppedEntriesCount', NewNumber(0));
    O.IsNew := False;
    This := O.Realm.Wrap(O);
    CallAndReport(O.Realm, O.Callback, This, [O.Realm.Wrap(Entries), This, Options]);
  end;
end;

{ This one has something to hear. All get it together in a task of their own. }
procedure Activate(W: TDOMWindow; O: TPerformanceObserver);
var
  Line: TTimeline;
  I: LongInt;
begin
  Line := TimelineOf(W);
  for I := 0 to High(Line.Active) do
    if Line.Active[I] = O then
      Exit;
  if Line.Active = nil then
    W.Post(DeliverEntries);
  Insert(O, Line.Active, Length(Line.Active));
end;

{ Gives a new entry to all that wait for its kind. }
procedure NotifyObservers(W: TDOMWindow; Entry: TPerformanceEntry);
var
  Line: TTimeline;
  O: TPerformanceObserver;
  I: LongInt;
begin
  Line := TimelineOf(W);
  for I := 0 to High(Line.Observers) do
  begin
    O := Line.Observers[I];
    if Entry.Kind in O.Filter then
    begin
      Insert(Entry, O.Entries, Length(O.Entries));
      Activate(W, O);
    end;
  end;
end;

{ The event load of a page is over, so its entry has all times. If nobody has used performance yet, nobody waits. }
procedure NavigationIsOver(W: TDOMWindow);
begin
  if W.Parts['timeline'] <> nil then
    NotifyObservers(W, NavigationOf(W));
end;

function Observer(C: TCall): TPerformanceObserver; inline;
begin
  Result := TPerformanceObserver(C.This);
end;

procedure NewObserver(C: TCall);
var
  O: TPerformanceObserver;
begin
  O := TPerformanceObserver.Create;
  O.Realm := C.Realm;
  O.Callback := C.Value(0);
  C.Return(O);
end;

{ observe(options): either with entryTypes, which replaces what was asked for before, or with type, which adds to it.
  Types that nobody knows are passed over, so that pages can ask for new ones. }
procedure Observe(C: TCall);
var
  O: TPerformanceObserver;
  Options, Types: PIdlValue;
  W: TDOMWindow;
  Line: TTimeline;
  Kind: TEntryKind;
  Kinds: TEntryKinds;
  Name: UnicodeString;
  I: LongInt;
  IsBuffered: Boolean;
begin
  O := Observer(C);
  W := WindowOfRealm(O.Realm);
  if W = nil then
  begin
    C.ThrowType('Window/worker may be destroyed? Performance target is invalid.');
    Exit;
  end;
  Options := C.Args[0];
  Types := Options.Field('entryTypes');
  IsBuffered := False;
  if Types <> nil then
  begin
    if Options.Field('type') <> nil then
    begin
      C.ThrowType('An observe() call must not include both entryTypes and type arguments.');
      Exit;
    end;
    if O.ObserverType = TObserverType.kType then
    begin
      C.Throw(TDOMExceptionCode.kInvalidModificationError, 'This PerformanceObserver has performed observe('#123 +
        'type:...'#125'), therefore it cannot perform observe('#123'entryTypes:...'#125')');
      Exit;
    end;
    O.ObserverType := TObserverType.kEntryTypes;
    Kinds := [];
    for I := 0 to High(Types.Items) do
      Include(Kinds, KindOfName(Types.Items[I].Text));
    Exclude(Kinds, TEntryKind.kNone);
    if Kinds = [] then
      Exit;
    O.Filter := Kinds;
  end
  else
  begin
    if Options.Field('type') = nil then
    begin
      C.ThrowType('An observe() call must include either entryTypes or type arguments.');
      Exit;
    end;
    if O.ObserverType = TObserverType.kEntryTypes then
    begin
      C.Throw(TDOMExceptionCode.kInvalidModificationError, 'This observer has performed observe('#123 +
        'entryTypes:...'#125', therefore it cannot perform observe('#123'type:...'#125')');
      Exit;
    end;
    O.ObserverType := TObserverType.kType;
    Name := Options.FieldText('type');
    Kind := KindOfName(Name);
    if Kind = TEntryKind.kNone then
      Exit;
    { It also wants what has been before. }
    IsBuffered := Options.FieldFlag('buffered');
    if IsBuffered then
      O.Entries := Sorted(Concat(O.Entries, Filtered(AllEntries(W), nil, @Name)));
    Include(O.Filter, Kind);
  end;
  O.IsNew := True;
  Line := TimelineOf(W);
  for I := 0 to High(Line.Observers) do
    if Line.Observers[I] = O then
      Break
    else if I = High(Line.Observers) then
      Insert(O, Line.Observers, Length(Line.Observers));
  if Line.Observers = nil then
    Line.Observers := [O];
  if IsBuffered then
    Activate(W, O);
end;

procedure Disconnect(C: TCall);
var
  O: TPerformanceObserver;
  W: TDOMWindow;
  Line: TTimeline;
  I: LongInt;
begin
  O := Observer(C);
  O.Entries := nil;
  O.Filter := [];
  W := WindowOfRealm(O.Realm);
  if W = nil then
    Exit;
  Line := TimelineOf(W);
  for I := High(Line.Observers) downto 0 do
    if Line.Observers[I] = O then
      Delete(Line.Observers, I, 1);
end;

{ takeRecords(): what it would hear next. It will not hear that again. }
procedure TakeRecords(C: TCall);
begin
  ReturnEntries(C, Observer(C).Entries);
  Observer(C).Entries := nil;
end;

{ In the order of the alphabet, and the same array each time. A worker does not load a page. }
procedure SupportedTypes(C: TCall);
var
  W: TDOMWindow;
begin
  W := WindowOfRealm(C.Realm);
  if W.Parts['entryTypes'] = nil then
    if W.Document <> nil then
      W.Parts['entryTypes'] := TValueHolder.Create(FrozenTexts(C.Realm, ['mark', 'measure', 'navigation']))
    else
      W.Parts['entryTypes'] := TValueHolder.Create(FrozenTexts(C.Realm, ['mark', 'measure']));
  C.ReturnValue(TValueHolder(W.Parts['entryTypes']).Value);
end;

function EntriesOf(C: TCall): TEntries;
begin
  Result := Sorted(TPerformanceObserverEntryList(C.This).Entries);
end;

procedure ListEntries(C: TCall); begin ReturnEntries(C, EntriesOf(C)); end;
procedure ListByName(C: TCall); begin ReturnByName(C, EntriesOf(C)); end;
procedure ListByType(C: TCall); begin ReturnByType(C, EntriesOf(C)); end;

{ --- marks and measures --- }

{ What a script adds to a mark is copied at once, so that it can change its own object later. False if that threw. }
function CopyDetail(C: TCall; Value: TTagged; out Detail: TTagged): Boolean;
var
  Copied: TTagged;

  { The copying asks getters of the script. }
  procedure Run;
  begin
    Copied := StructuredClone(Value, C.Realm);
  end;

begin
  Copied := NullValue;
  Result := RunInRealm(C.Realm, Run);
  Detail := Copied;
  if not Result then
    C.ThrowValue(CaughtException);
end;

{ Of performance.mark(name, options) and new PerformanceMark(name, options). nil if it threw. }
function MakeMark(C: TCall; W: TDOMWindow): TPerformanceEntry;
var
  Name: UnicodeString;
  Which: TTimingName;
  Start: Double;
  Options: PIdlValue;
  Detail: TTagged;
begin
  Result := nil;
  Name := C.Text(0);
  Options := C.Args[1];
  Start := W.Now;
  if Options.Field('startTime') <> nil then
  begin
    Start := Options.FieldNumber('startTime');
    if Start < 0 then
    begin
      C.ThrowType('''' + Name + ''' cannot have a negative start time.');
      Exit;
    end;
  end;
  { In a page these names mean the times of its loading, when measure uses them. }
  if (W.Document <> nil) and FindTimingName(Name, Which) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + Name + ''' is part of the PerformanceTiming interface, and cannot ' +
      'be used as a mark name.');
    Exit;
  end;
  Detail := NullValue;
  if Options.Field('detail') <> nil then
    if not CopyDetail(C, Options.FieldValue('detail'), Detail) then
      Exit;
  Result := TPerformanceEntry.Create(TEntryKind.kMark, Name, Start, 0);
  Result.Detail := Detail;
end;

{ new PerformanceMark(): such a mark belongs to no list, and no observer hears of it. }
procedure NewMark(C: TCall);
var
  Mark: TPerformanceEntry;
begin
  Mark := MakeMark(C, WindowOfRealm(C.Realm));
  if Mark <> nil then
    C.Return(Mark);
end;

procedure PerformanceMark(C: TCall);
var
  W: TDOMWindow;
  Mark: TPerformanceEntry;
begin
  W := WindowOf(C);
  Mark := MakeMark(C, W);
  if Mark = nil then
    Exit;
  {$ifdef BLAISE_MARKS}
  { For profiles of the browser itself: a tool can then tell the parts of a page's run from each other. The clock is that
    of the system, which the profiler writes down as well }
  WriteLn(ErrOutput, 'mark ', PlatformMicros, ' ', Mark.Name);
  {$endif}
  InsertSorted(TimelineOf(W).Marks, Mark);
  NotifyObservers(W, Mark);
  C.Return(Mark);
end;

{ A place in time as measure() takes it: a number, the name of a mark, or a name of performance.timing. Of several marks
  with the same name the last one counts. False if it threw. }
function TimeOfMark(C: TCall; W: TDOMWindow; const Value: TIdlValue; out Time: Double): Boolean;
var
  Marks: TEntries;
  Which: TTimingName;
  I: LongInt;
  IsThere: Boolean;
begin
  Result := False;
  if Value.Kind <> TIdlKind.kDOMString then
  begin
    Time := Value.Number;
    if Time < 0 then
      C.ThrowType('''' + C.Text(0) + ''' cannot have a negative time stamp.')
    else
      Result := True;
    Exit;
  end;
  Time := 0;
  Marks := TimelineOf(W).Marks;
  for I := High(Marks) downto 0 do
    if Marks[I].Name = Value.Text then
    begin
      Time := Marks[I].StartTime;
      Exit(True);
    end;
  if not FindTimingName(Value.Text, Which) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The mark ''' + Value.Text + ''' does not exist.');
    Exit;
  end;
  if W.Document = nil then
  begin
    C.ThrowType('When converting a mark name (''' + Value.Text +
      ''') to a timestamp given a name that is a read only ' +
      'attribute in the PerformanceTiming interface, the global object has to be a Window object.');
    Exit;
  end;
  { performance.timing has whole milliseconds, and so has what is measured with it. }
  Time := TimeOf(W, Which, IsThere);
  if IsThere then
    Time := WallTimeOf(W, Which) - WallTimeOf(W, TTimingName.navigationStart)
  else
  begin
    C.Throw(TDOMExceptionCode.kInvalidAccessError, '''' + Value.Text + ''' is empty: either the event hasn''t ' +
      'happened yet, or it would provide cross-origin timing information.');
    Exit;
  end;
  Result := True;
end;

{ performance.measure(name, start, end) or performance.measure(name, options). What is left out is the beginning of the
  page for the start, and this moment for the end. }
procedure PerformanceMeasure(C: TCall);
var
  W: TDOMWindow;
  Options, Start, End_, Length_: PIdlValue;
  StartTime, EndTime: Double;
  Detail: TTagged;
  Entry: TPerformanceEntry;
begin
  W := WindowOf(C);
  Start := nil;
  End_ := nil;
  Length_ := nil;
  Detail := NullValue;
  Options := nil;
  if C.Has(1) and (C.Args[1].Kind = TIdlKind.kDictionary) then
  begin
    Options := C.Args[1];
    Start := Options.Field('start');
    End_ := Options.Field('end');
    Length_ := Options.Field('duration');
    if (Start = nil) and (End_ = nil) and (Length_ = nil) and (Options.Field('detail') = nil) then
      { Empty options are as good as none. }
      Options := nil;
  end
  else if C.Has(1) then
    Start := C.Args[1];
  if Options <> nil then
  begin
    if C.Has(2) then
    begin
      C.ThrowType('If a non-empty PerformanceMeasureOptions object was passed, |end_mark| must not be passed.');
      Exit;
    end;
    if (Start = nil) and (End_ = nil) then
    begin
      C.ThrowType('If a non-empty PerformanceMeasureOptions object was passed, at least one of its ''start'' or ' +
        '''end'' properties must be present.');
      Exit;
    end;
    if (Start <> nil) and (End_ <> nil) and (Length_ <> nil) then
    begin
      C.ThrowType('If a non-empty PerformanceMeasureOptions object was passed, it must not have all of its ' +
        '''start'', ''duration'', and ''end'' properties defined');
      Exit;
    end;
  end
  else if C.Has(2) then
    End_ := C.Args[2];
  StartTime := 0;
  if (Start <> nil) and not TimeOfMark(C, W, Start^, StartTime) then
    Exit;
  EndTime := W.Now;
  if (End_ <> nil) and not TimeOfMark(C, W, End_^, EndTime) then
    Exit;
  { With a duration one of the two follows from the other. }
  if Length_ <> nil then
    if Start = nil then
      StartTime := EndTime - Length_.Number
    else
      EndTime := StartTime + Length_.Number;
  if (Options <> nil) and (Options.Field('detail') <> nil) then
    if not CopyDetail(C, Options.FieldValue('detail'), Detail) then
      Exit;
  Entry := TPerformanceEntry.Create(TEntryKind.kMeasure, C.Text(0), StartTime, EndTime - StartTime);
  Entry.Detail := Detail;
  InsertSorted(TimelineOf(W).Measures, Entry);
  NotifyObservers(W, Entry);
  C.Return(Entry);
end;

{ Forgets all entries of a list, or those with the name in the first argument. }
procedure ClearEntries(C: TCall; var Entries: TEntries);
var
  Name: UnicodeString;
  I, Count: LongInt;
begin
  Count := 0;
  if C.Has(0) then
  begin
    Name := C.Text(0);
    for I := 0 to High(Entries) do
      if Entries[I].Name <> Name then
      begin
        Entries[Count] := Entries[I];
        Inc(Count);
      end;
  end;
  SetLength(Entries, Count);
end;

procedure ClearMarks(C: TCall); begin ClearEntries(C, TimelineOf(WindowOf(C)).Marks); end;
procedure ClearMeasures(C: TCall); begin ClearEntries(C, TimelineOf(WindowOf(C)).Measures); end;

{ --- entries, for scripts --- }

function Entry(C: TCall): TPerformanceEntry; inline;
begin
  Result := TPerformanceEntry(C.This);
end;

procedure GetName(C: TCall); begin C.ReturnText(Entry(C).Name); end;
procedure GetEntryType(C: TCall); begin C.ReturnText(kKindNames[Entry(C).Kind]); end;
procedure GetStartTime(C: TCall); begin C.ReturnNumber(Entry(C).StartTime); end;
procedure GetDuration(C: TCall); begin C.ReturnNumber(Entry(C).Duration); end;
procedure GetDetail(C: TCall); begin C.ReturnValue(Entry(C).Detail); end;

{ The four fields that every entry has. }
function EntryToObject(E: TPerformanceEntry): TTagged;
begin
  Result := NewObject;
  SetField(Result, 'name', NewText(E.Name));
  SetField(Result, 'entryType', NewText(kKindNames[E.Kind]));
  SetField(Result, 'startTime', NewNumber(E.StartTime));
  SetField(Result, 'duration', NewNumber(E.Duration));
end;

procedure EntryJSON(C: TCall); begin C.ReturnValue(EntryToObject(Entry(C))); end;

{ --- the loading of the page, for scripts --- }

procedure GetZero(C: TCall); begin C.ReturnInt(0); end;
procedure GetEmpty(C: TCall); begin C.ReturnText(''); end;
procedure GetInitiator(C: TCall); begin C.ReturnText('navigation'); end;

{ One attribute of PerformanceNavigationTiming that is a time. }
procedure ReturnTime(C: TCall; Name: TTimingName);
var
  IsThere: Boolean;
begin
  C.ReturnNumber(TimeOf(Entry(C).Window, Name, IsThere));
end;

procedure EntryInteractive(C: TCall); begin ReturnTime(C, TTimingName.domInteractive); end;
procedure EntryContentStart(C: TCall); begin ReturnTime(C, TTimingName.domContentLoadedEventStart); end;
procedure EntryContentEnd(C: TCall); begin ReturnTime(C, TTimingName.domContentLoadedEventEnd); end;
procedure EntryComplete(C: TCall); begin ReturnTime(C, TTimingName.domComplete); end;
procedure EntryLoadStart(C: TCall); begin ReturnTime(C, TTimingName.loadEventStart); end;
procedure EntryLoadEnd(C: TCall); begin ReturnTime(C, TTimingName.loadEventEnd); end;

{ How somebody came to the page. }
function NavigationType(W: TDOMWindow): UnicodeString;
begin
  if W.IsRestored then
    Result := 'back_forward'
  else
    Result := 'navigate';
end;

procedure EntryNavigationType(C: TCall); begin C.ReturnText(NavigationType(Entry(C).Window)); end;

{ The fields of the interfaces below this one come first, as in Chromium. }
procedure NavigationJSON(C: TCall);
var
  V: TTagged;
  Name: TTimingName;
  IsThere: Boolean;
begin
  V := EntryToObject(Entry(C));
  SetField(V, 'initiatorType', NewText('navigation'));
  for Name := Succ(Low(TTimingName)) to High(TTimingName) do
    if Name <> TTimingName.domLoading then
      SetField(V, kTimingNames[Name], NewNumber(TimeOf(Entry(C).Window, Name, IsThere)));
  SetField(V, 'type', NewText(NavigationType(Entry(C).Window)));
  SetField(V, 'redirectCount', NewNumber(0));
  C.ReturnValue(V);
end;

procedure GetTiming(C: TCall); begin C.Return(PartOf(WindowOf(C), iPerformanceTiming)); end;
procedure GetNavigation(C: TCall); begin C.Return(PartOf(WindowOf(C), iPerformanceNavigation)); end;

procedure NavigationStart(C: TCall); begin C.ReturnInt(WallTimeOf(WindowOf(C), TTimingName.navigationStart)); end;
procedure DomInteractive(C: TCall); begin C.ReturnInt(WallTimeOf(WindowOf(C), TTimingName.domInteractive)); end;
procedure ContentStart(C: TCall);
begin
  C.ReturnInt(WallTimeOf(WindowOf(C), TTimingName.domContentLoadedEventStart));
end;
procedure ContentEnd(C: TCall); begin C.ReturnInt(WallTimeOf(WindowOf(C), TTimingName.domContentLoadedEventEnd)); end;
procedure DomComplete(C: TCall); begin C.ReturnInt(WallTimeOf(WindowOf(C), TTimingName.domComplete)); end;
procedure LoadStart(C: TCall); begin C.ReturnInt(WallTimeOf(WindowOf(C), TTimingName.loadEventStart)); end;
procedure LoadEnd(C: TCall); begin C.ReturnInt(WallTimeOf(WindowOf(C), TTimingName.loadEventEnd)); end;

function TimingToObject(W: TDOMWindow): TTagged;
var
  Name: TTimingName;
begin
  Result := NewObject;
  for Name := Low(TTimingName) to High(TTimingName) do
    SetField(Result, kTimingNames[Name], NewNumber(WallTimeOf(W, Name)));
end;

procedure TimingJSON(C: TCall); begin C.ReturnValue(TimingToObject(WindowOf(C))); end;

{ 0 is an ordinary way to the page, 2 is back or forward in the history. }
function NavigationNumber(W: TDOMWindow): LongInt;
begin
  if W.IsRestored then
    Result := 2
  else
    Result := 0;
end;

procedure NavigationKind(C: TCall); begin C.ReturnInt(NavigationNumber(WindowOf(C))); end;

function NavigationToObject(W: TDOMWindow): TTagged;
begin
  Result := NewObject;
  SetField(Result, 'type', NewNumber(NavigationNumber(W)));
  SetField(Result, 'redirectCount', NewNumber(0));
end;

procedure OldNavigationJSON(C: TCall); begin C.ReturnValue(NavigationToObject(WindowOf(C))); end;

{ --- the clock --- }

{ Milliseconds since the page began, on a clock that never goes back. }
procedure PerformanceNow(C: TCall); begin C.ReturnNumber(WindowOf(C).Now); end;

{ When the page began, in milliseconds since 1970. }
procedure PerformanceOrigin(C: TCall); begin C.ReturnNumber(TimelineOf(WindowOf(C)).Origin); end;

procedure PerformanceJSON(C: TCall);
var
  V: TTagged;
  W: TDOMWindow;
begin
  W := WindowOf(C);
  V := NewObject;
  SetField(V, 'timeOrigin', NewNumber(TimelineOf(W).Origin));
  if W.Document <> nil then
  begin
    SetField(V, 'timing', TimingToObject(W));
    SetField(V, 'navigation', NavigationToObject(W));
  end;
  C.ReturnValue(V);
end;

{ What a page has loaded is not recorded, so there is nothing to forget and no limit to set. }
procedure DoNothing(C: TCall); begin end;

procedure RegisterPerformance;
begin
  LoadIsTimed := NavigationIsOver;

  Method(Performance_now, PerformanceNow);
  Getter(Performance_timeOrigin, PerformanceOrigin);
  Method(Performance_toJSON, PerformanceJSON);
  Method(Performance_getEntries, GetEntries);
  Method(Performance_getEntriesByName, GetEntriesByName);
  Method(Performance_getEntriesByType, GetEntriesByType);
  Method(Performance_mark, PerformanceMark);
  Method(Performance_measure, PerformanceMeasure);
  Method(Performance_clearMarks, ClearMarks);
  Method(Performance_clearMeasures, ClearMeasures);
  Method(Performance_clearResourceTimings, DoNothing);
  Method(Performance_setResourceTimingBufferSize, DoNothing);
  Getter(Performance_timing, GetTiming);
  Getter(Performance_navigation, GetNavigation);

  Getter(PerformanceEntry_name, GetName);
  Getter(PerformanceEntry_entryType, GetEntryType);
  Getter(PerformanceEntry_startTime, GetStartTime);
  Getter(PerformanceEntry_duration, GetDuration);
  Method(PerformanceEntry_toJSON, EntryJSON);
  Method(PerformanceMark_constructor, NewMark);
  Getter(PerformanceMark_detail, GetDetail);
  Getter(PerformanceMeasure_detail, GetDetail);

  Method(PerformanceObserver_constructor, NewObserver);
  Method(PerformanceObserver_observe, Observe);
  Method(PerformanceObserver_disconnect, Disconnect);
  Method(PerformanceObserver_takeRecords, TakeRecords);
  Getter(PerformanceObserver_supportedEntryTypes, SupportedTypes);
  Method(PerformanceObserverEntryList_getEntries, ListEntries);
  Method(PerformanceObserverEntryList_getEntriesByName, ListByName);
  Method(PerformanceObserverEntryList_getEntriesByType, ListByType);

  Getter(PerformanceTiming_navigationStart, NavigationStart);
  Getter(PerformanceTiming_unloadEventStart, GetZero);
  Getter(PerformanceTiming_unloadEventEnd, GetZero);
  Getter(PerformanceTiming_redirectStart, GetZero);
  Getter(PerformanceTiming_redirectEnd, GetZero);
  Getter(PerformanceTiming_fetchStart, NavigationStart);
  Getter(PerformanceTiming_domainLookupStart, NavigationStart);
  Getter(PerformanceTiming_domainLookupEnd, NavigationStart);
  Getter(PerformanceTiming_connectStart, NavigationStart);
  Getter(PerformanceTiming_connectEnd, NavigationStart);
  Getter(PerformanceTiming_secureConnectionStart, GetZero);
  Getter(PerformanceTiming_requestStart, NavigationStart);
  Getter(PerformanceTiming_responseStart, NavigationStart);
  Getter(PerformanceTiming_responseEnd, NavigationStart);
  Getter(PerformanceTiming_domLoading, NavigationStart);
  Getter(PerformanceTiming_domInteractive, DomInteractive);
  Getter(PerformanceTiming_domContentLoadedEventStart, ContentStart);
  Getter(PerformanceTiming_domContentLoadedEventEnd, ContentEnd);
  Getter(PerformanceTiming_domComplete, DomComplete);
  Getter(PerformanceTiming_loadEventStart, LoadStart);
  Getter(PerformanceTiming_loadEventEnd, LoadEnd);
  Method(PerformanceTiming_toJSON, TimingJSON);
  Getter(PerformanceNavigation_type, NavigationKind);
  Getter(PerformanceNavigation_redirectCount, GetZero);
  Method(PerformanceNavigation_toJSON, OldNavigationJSON);

  { Only the entry of the page itself is one of these. }
  Getter(PerformanceResourceTiming_initiatorType, GetInitiator);
  Getter(PerformanceResourceTiming_nextHopProtocol, GetEmpty);
  Getter(PerformanceResourceTiming_deliveryType, GetEmpty);
  Getter(PerformanceResourceTiming_workerStart, GetZero);
  Getter(PerformanceResourceTiming_redirectStart, GetZero);
  Getter(PerformanceResourceTiming_redirectEnd, GetZero);
  Getter(PerformanceResourceTiming_fetchStart, GetZero);
  Getter(PerformanceResourceTiming_domainLookupStart, GetZero);
  Getter(PerformanceResourceTiming_domainLookupEnd, GetZero);
  Getter(PerformanceResourceTiming_connectStart, GetZero);
  Getter(PerformanceResourceTiming_connectEnd, GetZero);
  Getter(PerformanceResourceTiming_secureConnectionStart, GetZero);
  Getter(PerformanceResourceTiming_requestStart, GetZero);
  Getter(PerformanceResourceTiming_responseStart, GetZero);
  Getter(PerformanceResourceTiming_responseEnd, GetZero);
  Getter(PerformanceResourceTiming_transferSize, GetZero);
  Getter(PerformanceResourceTiming_encodedBodySize, GetZero);
  Getter(PerformanceResourceTiming_decodedBodySize, GetZero);
  Method(PerformanceResourceTiming_toJSON, NavigationJSON);
  Getter(PerformanceNavigationTiming_unloadEventStart, GetZero);
  Getter(PerformanceNavigationTiming_unloadEventEnd, GetZero);
  Getter(PerformanceNavigationTiming_domInteractive, EntryInteractive);
  Getter(PerformanceNavigationTiming_domContentLoadedEventStart, EntryContentStart);
  Getter(PerformanceNavigationTiming_domContentLoadedEventEnd, EntryContentEnd);
  Getter(PerformanceNavigationTiming_domComplete, EntryComplete);
  Getter(PerformanceNavigationTiming_loadEventStart, EntryLoadStart);
  Getter(PerformanceNavigationTiming_loadEventEnd, EntryLoadEnd);
  Getter(PerformanceNavigationTiming_type, EntryNavigationType);
  Getter(PerformanceNavigationTiming_redirectCount, GetZero);
  Method(PerformanceNavigationTiming_toJSON, NavigationJSON);
end;

end.
