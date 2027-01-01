{ blink.event_source - EventSource: events that a server sends, one after another. After Chromium 150's
  third_party/blink/renderer/modules/eventsource/event_source.*, event_source.idl and event_source_parser.*. Copyright
  2009, 2012 Ericsson AB, 2010 Apple Inc., 2011 Code Aurora Forum (BSD licence, see licences/ericsson.txt), 2016 The
  Chromium Authors (BSD licence, see LICENSE). Pascal version copyright (c) 2026 Andrew Christison. Same licences.

  What is different here: an answer comes as a whole. So a stream that never ends brings nothing, and each other one is
  asked for again once its events are out, as Chromium does when the server hangs up. An answer that another origin
  does not let the page see cannot be told from none at all: another origin is not asked again. }
unit blink.event_source;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

procedure RegisterEventSources;

implementation

uses
  SysUtils, url.gurl, blink.heap, blink.event, blink.event_loop, blink.fetcher, blink.idl, blink.local_frame,
  blink.reflection, blink.v8_binding;

const
  { What readyState says. }
  kConnecting = 0;
  kOpen = 1;
  kClosed = 2;

  { milliseconds }
  kDefaultReconnectDelay = 3000;

type
  { One connection as a script sees it. It goes from connecting to open and back again, until somebody closes it or an
    answer says that there is nothing to be had. }
  TEventSource = class(TEventTarget)
  private
    { reads one line without its end }
    procedure ReadLine(const Line: RawByteString);
    procedure Read(const Text: RawByteString);
    procedure Reconnect;
    procedure Fail;
  public
    Window: TDOMWindow;
    Url, CurrentUrl: TGURL;
    WithCredentials: Boolean;
    State: LongInt;
    ReconnectDelay: Double;
    { what is on its way: the time until the next try, or an answer }
    Task: TTask;
    { of the event that is being read, and Id also of those after it }
    EventType, Data, Id: RawByteString;
    HasData: Boolean;
    LastEventId: RawByteString;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    procedure Close;
    procedure Connect;
  end;

  { The next try, once the time for it has come. }
  TConnectTask = class(TTask)
  public
    Source: TEventSource;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    procedure Abort; override;
  end;

  { An answer that has arrived. The time until then is over when it runs. }
  TStreamTask = class(TConnectTask)
  public
    IsThere: Boolean;
    Answer: TFetched;
    procedure Run; override;
  end;

{ --- the text --- }

{ A line is a name, a colon and a value. An empty line ends an event and sends it to the page. }
procedure TEventSource.ReadLine(const Line: RawByteString);
var
  Name, Value: RawByteString;
  I: SizeInt;
  Time: Int64;
  E: TEvent;
begin
  if Line = '' then
  begin
    { This is what the server is told with the next try, so that it can go on from there. }
    LastEventId := Id;
    if HasData then
    begin
      if EventType = '' then
        EventType := 'message';
      E := TEvent.CreateOf(iMessageEvent, UTF8Decode(EventType));
      E.Fields.PutValue('data', NewText(UTF8Decode(Data)));
      E.Fields.PutText('origin', OriginText(CurrentUrl));
      E.Fields.PutText('lastEventId', UTF8Decode(LastEventId));
      Data := '';
      HasData := False;
      EventType := '';
      DispatchEvent(E);
    end;
    EventType := '';
    Exit;
  end;
  { Without a colon the whole line is the name. One space behind the colon does not count. A line that begins with a
    colon is a comment, as it has no name. }
  I := Pos(':', Line);
  if I = 0 then
    I := Length(Line) + 1;
  Name := Copy(Line, 1, I - 1);
  Inc(I);
  if (I <= Length(Line)) and (Line[I] = ' ') then
    Inc(I);
  Value := Copy(Line, I, MaxInt);
  if Name = 'event' then
    EventType := Value
  { Each line of this kind is one line of the text. }
  else if Name = 'data' then
  begin
    if HasData then
      Data := Data + #10;
    Data := Data + Value;
    HasData := True;
  end
  else if Name = 'id' then
  begin
    if Pos(#0, Value) = 0 then
      Id := Value;
  end
  { The server says how long to wait before the next try. Only digits count. }
  else if Name = 'retry' then
  begin
    for I := 1 to Length(Value) do
      if not (Value[I] in ['0'..'9']) then
        Exit;
    if Value = '' then
      ReconnectDelay := kDefaultReconnectDelay
    else if TryStrToInt64(Value, Time) then
      ReconnectDelay := Time;
  end;
end;

{ Takes the text apart into lines. Any of the three ways to end a line will do. A line without an end does not count. }
procedure TEventSource.Read(const Text: RawByteString);
var
  Start, I: SizeInt;
begin
  Id := LastEventId;
  EventType := '';
  Data := '';
  HasData := False;
  Start := 1;
  if Copy(Text, 1, 3) = #$EF#$BB#$BF then
    Start := 4;
  I := Start;
  while I <= Length(Text) do
  begin
    if Text[I] in [#10, #13] then
    begin
      ReadLine(Copy(Text, Start, I - Start));
      { A listener may have closed it. }
      if State = kClosed then
        Exit;
      if (Text[I] = #13) and (I < Length(Text)) and (Text[I + 1] = #10) then
        Inc(I);
      Start := I + 1;
    end;
    Inc(I);
  end;
end;

{ --- the way it goes --- }

procedure TEventSource.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Task);
end;

function TEventSource.IdlInterface: LongInt;
begin
  Result := iEventSource;
end;

function TEventSource.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

{ Nothing more comes. }
procedure TEventSource.Close;
begin
  State := kClosed;
  if Task <> nil then
    Task.Cancel;
  Task := nil;
end;

{ It ends for good, and the page is told. }
procedure TEventSource.Fail;
begin
  Close;
  Fire('error');
end;

{ The connection is over, but it is tried again after a while. The page is told that with an error, too. }
procedure TEventSource.Reconnect;
begin
  if State = kClosed then
    Exit;
  State := kConnecting;
  Task := TConnectTask.Create;
  TConnectTask(Task).Source := Self;
  PostTask(Task, ReconnectDelay);
  Fire('error');
end;

{ Asks the server. Whatever the answer is, it is looked at once its time has come. }
procedure TEventSource.Connect;
var
  Request: TFetchRequest;
  T: TStreamTask;
begin
  Request := TFetchRequest.Get(CurrentUrl);
  AddHeader(Request.Headers, 'Accept', 'text/event-stream');
  AddHeader(Request.Headers, 'Cache-Control', 'no-cache');
  if LastEventId <> '' then
    AddHeader(Request.Headers, 'Last-Event-ID', LastEventId);
  Request.Origin := RawByteString(Window.Origin);
  Request.Referrer := PageThatAsks(Window);
  Request.Asker := CookieAskerOf(Window);
  Request.ReferrerPolicy := Window.ReferrerPolicy;
  Request.Mode := TFetchMode.kCors;
  Request.Credentials := TFetchCredentials.kSameOrigin;
  if WithCredentials then
    Request.Credentials := TFetchCredentials.kInclude;
  T := TStreamTask.Create;
  T.Source := Self;
  T.IsThere := Fetch(Request, T.Answer);
  Task := T;
  Window.NoteLoad(T);
  PostTask(T, T.Answer.Delay);
end;

procedure TConnectTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Source);
end;

{ Only if this is still what the source is waiting for. A page that is about to be left holds everything back. }
procedure TConnectTask.Run;
begin
  if (Source.Task = Self) and not Source.Window.Holds(Self) then
    Source.Connect;
end;

{ The page is stopped. }
procedure TConnectTask.Abort;
begin
  Cancel;
  if Source.Task = Self then
    Source.Fail;
end;

{ Is the answer a stream of events? }
procedure TStreamTask.Run;
begin
  if (Source.Task <> Self) or Source.Window.Holds(Self) then
    Exit;
  { No answer. Within the own origin this is worth another try. }
  if not IsThere then
  begin
    if OriginText(Source.CurrentUrl) = Source.Window.Origin then
      Source.Reconnect
    else
      Source.Fail;
    Exit;
  end;
  { Anything else than such a stream means that there is no use in asking again. }
  if (Answer.Status <> 200) or (Answer.MimeType <> 'text/event-stream') or (Answer.Charset <> '') and
    not SameText(Answer.Charset, 'UTF-8') then
  begin
    Source.Fail;
    Exit;
  end;
  { It may have been sent on to somewhere else, and stays there. }
  Source.CurrentUrl := Answer.Url;
  Source.State := kOpen;
  Source.Fire('open');
  if Source.State = kOpen then
    Source.Read(Answer.Body);
  Source.Reconnect;
end;

{ --- for scripts --- }

function This(C: TCall): TEventSource; inline;
begin
  Result := TEventSource(C.This);
end;

{ new EventSource(address, settings). It begins a moment later, so that the script can set its listeners. }
procedure NewEventSource(C: TCall);
var
  S: TEventSource;
  W: TDOMWindow;
  Url: TGURL;
begin
  W := WindowOfRealm(C.Realm);
  Url := CompleteUrl(W.Document, C.Text(0));
  if not Url.IsValid then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Cannot open an EventSource to ''' + C.Text(0) + '''. The URL is invalid.');
    Exit;
  end;
  S := TEventSource.Create;
  S.Window := W;
  S.Url := Url;
  S.CurrentUrl := Url;
  S.WithCredentials := C.Args[1].FieldFlag('withCredentials');
  S.ReconnectDelay := kDefaultReconnectDelay;
  S.Task := TConnectTask.Create;
  TConnectTask(S.Task).Source := S;
  PostTask(S.Task);
  C.Return(S);
end;

procedure GetUrl(C: TCall); begin C.ReturnText(UrlText(This(C).Url)); end;
procedure GetCredentials(C: TCall); begin C.ReturnFlag(This(C).WithCredentials); end;
procedure GetState(C: TCall); begin C.ReturnInt(This(C).State); end;
procedure Close(C: TCall); begin This(C).Close; end;

procedure RegisterEventSources;
begin
  Method(EventSource_constructor, NewEventSource);
  Getter(EventSource_url, GetUrl);
  Getter(EventSource_withCredentials, GetCredentials);
  Getter(EventSource_readyState, GetState);
  Method(EventSource_close, Close);
end;

end.
