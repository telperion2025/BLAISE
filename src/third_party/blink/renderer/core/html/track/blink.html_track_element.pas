{ blink.html_track_element - <track>, which gets the texts of a film from a file. After core/html/html_track_element.*,
  core/html/track/loadable_text_track.* and core/loader/text_track_loader.* of Blink, Chromium 150.0.7871.323.
  Copyright (C) 2011, 2013 Google Inc., (C) 2011 Apple Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.
  What is different here: all of a file comes at once. }
unit blink.html_track_element;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, blink.heap, blink.atomic_string, blink.qualified_name, blink.dom, blink.html_elements, blink.text_track;

type
  { Its TTextTrack has the texts. The element says where they come from. }
  THTMLTrackElement = class(THTMLElement)
  private
    FTrack: TTextTrack;
    FUrl: TGURL;
    FIsScheduled: Boolean;
    { counts the loads, so that an old one is known }
    FRun: LongInt;
    procedure Load;
    procedure SetState(State: TTextTrackState);
  protected
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
  public
    procedure Trace(Visitor: TVisitor); override;
    { nil if it is in none }
    function Media: TMediaHost;
    function Track: TTextTrack;
    { if somebody wants to see its texts }
    procedure ScheduleLoad;
  end;

var
  { a track has come to Media, or has gone. The element of track is Element }
  OnTrackAdded, OnTrackRemoved: procedure(Media: TMediaHost; Element: THTMLTrackElement);

procedure RegisterTrackElements;

implementation

uses
  blink.event_loop, blink.fetcher, blink.html_parser_idioms, blink.idl, blink.local_frame, blink.names,
  blink.reflection, blink.string_functions, blink.text_resource_decoder, blink.v8_binding, blink.vtt_parser;

type
  { The file has arrived, or it is clear that it does not. }
  TTrackTask = class(TTask)
  public
    Element: THTMLTrackElement;
    Run_: LongInt;
    Text: UnicodeString;
    IsThere: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

procedure TTrackTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

{ Reads it and tells the page. An answer to an older question does not count. }
procedure TTrackTask.Run;
var
  Cues: TCues;
begin
  if (Element.FRun <> Run_) or (WindowOf(Element) = nil) or not WindowOf(Element).IsShown then
    Exit;
  if IsThere and ParseVTT(Element.GetDocument, Text, Cues) then
  begin
    Element.Track.AddCues(Cues);
    Element.SetState(TTextTrackState.kLoaded);
    Element.Fire('load');
  end
  else
  begin
    Element.SetState(TTextTrackState.kFailedToLoad);
    Element.Fire('error');
  end;
end;

procedure THTMLTrackElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTrack);
end;

{ The film or sound around it. }
function THTMLTrackElement.Media: TMediaHost;
begin
  if ParentNode is TMediaHost then
    Result := TMediaHost(ParentNode)
  else
    Result := nil;
end;

{ Made when somebody needs it. }
function THTMLTrackElement.Track: TTextTrack;
begin
  if FTrack = nil then
  begin
    FTrack := TTextTrack.Create(TTextTrackKind.kSubtitles, '', '', Self);
    FTrack.TrackElement := Self;
  end;
  Result := FTrack;
end;

{ The film waits for its tracks before it says that it can be played. }
procedure THTMLTrackElement.SetState(State: TTextTrackState);
begin
  Track.State := State;
  if Media <> nil then
    Media.TrackStateChanged(Track);
end;

{ Only a track that is switched on is loaded, and a moment later, as a script may change more attributes. }
procedure THTMLTrackElement.ScheduleLoad;
begin
  if FIsScheduled or (Track.Mode = TTextTrackMode.kDisabled) or (Media = nil) then
    Exit;
  FIsScheduled := True;
  PostMethod(Self, Load);
end;

{ Gets the file, unless it is the one that is there already. }
procedure THTMLTrackElement.Load;
var
  Task: TTrackTask;
  Request: TFetchRequest;
  Answer: TFetched;
  Before: Double;
  Text: UnicodeString;
  Url: TGURL;
begin
  FIsScheduled := False;
  if (WindowOf(Self) = nil) or not WindowOf(Self).IsShown then
    Exit;
  Text := StripLeadingAndTrailingHTMLSpaces(GetAttribute(kSrcAttr).Text);
  Url := Default(TGURL);
  if Text <> '' then
    Url := CompleteUrl(GetDocument, Text);
  if (Track.State <> TTextTrackState.kNotLoaded) and (Url.Spec = FUrl.Spec) then
    Exit;
  { What was in the track before goes. }
  Track.Reset;
  FUrl := Url;
  Inc(FRun);
  SetState(TTextTrackState.kLoading);
  Task := TTrackTask.Create;
  Task.Element := Self;
  Task.Run_ := FRun;
  Before := SumOfDelays;
  { Without this it fails, but also not at once. }
  if (Media <> nil) and Url.IsValid then
  begin
    { it is the film that says whether another origin may be asked }
    Request := RequestOf(Media, Url);
    if not Media.HasAttribute(kCrossoriginAttr) then
      Request.Mode := TFetchMode.kSameOrigin;
    Task.IsThere := Fetch(Request, Answer) and Answer.IsOk;
    if Task.IsThere then
      Task.Text := Answer.Text(TResourceContentType.kPlainText);
  end;
  PostTask(Task, SumOfDelays - Before);
end;

{ The attributes are properties of the track as well. }
procedure THTMLTrackElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
var
  Kind: TTextTrackKind;
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Name = kSrcAttr then
    ScheduleLoad
  else if Name = kKindAttr then
  begin
    { A word that is not known means that the track is not to be shown. }
    Track.Kind := TTextTrackKind.kMetadata;
    if IsNull then
      Track.Kind := TTextTrackKind.kSubtitles
    else
      for Kind := Low(TTextTrackKind) to High(TTextTrackKind) do
        if EqualIgnoringAsciiCase(Value.Text, kTextTrackKinds[Kind]) then
          Track.Kind := Kind;
  end
  else if Name = kLabelAttr then
    Track.TrackLabel := Value.Text
  else if Name = kSrclangAttr then
    Track.Language := Value.Text
  else if Name = kIdAttr then
    Track.Id := Value.Text;
end;

{ In a film its track is one of those that the film has. }
procedure THTMLTrackElement.InsertedInto(InsertionPoint: TContainerNode);
begin
  ScheduleLoad;
  inherited InsertedInto(InsertionPoint);
  if (InsertionPoint = ParentNode) and (Media <> nil) then
    OnTrackAdded(Media, Self);
end;

{ And here it is not any more. }
procedure THTMLTrackElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  if (ParentNode = nil) and (InsertionPoint is TMediaHost) then
    OnTrackRemoved(TMediaHost(InsertionPoint), Self);
  inherited RemovedFrom(InsertionPoint);
end;

{ --- for scripts --- }

function Element(C: TCall): THTMLTrackElement; inline;
begin
  Result := THTMLTrackElement(C.This);
end;

procedure GetKind(C: TCall); begin C.ReturnText(kTextTrackKinds[Element(C).Track.Kind]); end;
procedure PutKind(C: TCall); begin SetText(Element(C), kKindAttr, C.Text(0)); end;
procedure GetReadyState(C: TCall); begin C.ReturnInt(Ord(Element(C).Track.State)); end;
procedure GetTrack(C: TCall); begin C.Return(Element(C).Track); end;

procedure RegisterTrackElements;
begin
  HTMLElementClasses[kTrackTag] := THTMLTrackElement;
  Attribute(HTMLTrackElement_kind, GetKind, PutKind);
  Getter(HTMLTrackElement_readyState, GetReadyState);
  Getter(HTMLTrackElement_track, GetTrack);
end;

end.
