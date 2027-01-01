{ blink.media_controls - the buttons, times and sliders that the browser puts into a film or a sound. After Chromium
  150's third_party/blink/renderer/modules/media_controls/: media_controls_impl.*, media_controls_shared_helper.* and
  elements/, and core/html/media/media_controls.*. Copyright 2016-2025 The Chromium Authors; (C) 2011-2015 Apple Inc.
  and Google Inc. for parts of media_controls_impl. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  LICENSE.

  What is different here:
  - They are made anew each time, as all shadow trees. What has to stay is in TMediaControlsState.
  - Nothing plays yet, so there is only what is seen before that. Menus, which are closed, are left out, and so are
    messages that nobody sees and the button for other screens.
  - A page is laid out more than once if it has such controls: once to know how large the film is, and then with what
    has room.
  - A film that is not high enough for both rows shows as much of them as there is room for. Chromium asks more than
    once, hides them the first time, and shows them the next time, since what is hidden needs no room. Mostly it asks
    twice before it draws. }
unit blink.media_controls;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.dom, blink.shadow_elements;

type
  { how much of a film or a sound is there }
  TMediaState = (
    { nothing: it has no address, or what is there is no film }
    kNoSource,
    { the page says that it shall not be loaded yet }
    kNotLoaded,
    { it is loaded and stands still }
    kStopped);

  TMediaInfo = record
    State: TMediaState;
    HasAudio, HasVideo: Boolean;
    { in seconds }
    Duration: Double;
  end;

  { what may have no room }
  TMediaControl = (kPlayButton, kMuteButton, kFullscreenButton, kCurrentTime, kDuration, kPlaybackSpeedButton,
    kOverflowButton, kTimeline);
  TMediaControlSet = set of TMediaControl;

  TMediaControlsState = record
    { of the content of the film. 0 as long as it is not known }
    Width: LongInt;
    { how often it still has to be asked what has room in this size. What is shown is then measured. While something
      is loaded Chromium asks again and again }
    Rounds: LongInt;
    { what has none, or is not wanted }
    Hidden: TMediaControlSet;
    { of the timeline }
    TrackWidth: LongInt;
    class operator Initialize(var A: TMediaControlsState);
  end;

  { the box around all of them }
  TMediaControls = class(TShadowPartElement)
  private
    FInfo: TMediaInfo;
    FState: TMediaControlsState;
    FParts: array[TMediaControl] of TElement;
    FTrack: TElement;
    function Add(Parent: TContainerNode; const Pseudo: UnicodeString; const Classes: UnicodeString = ''): TElement;
    function AddInput(Parent: TContainerNode; const Kind, Pseudo: UnicodeString; const Classes: UnicodeString = '';
      IsDisabled: Boolean = False): TElement;
    function AddButton(Parent: TContainerNode; Control: TMediaControl; const Pseudo: UnicodeString;
      IsDisabled: Boolean; const Classes: UnicodeString = ''): TElement;
    procedure AddTime(Parent: TContainerNode; Control: TMediaControl; const Pseudo, Text: UnicodeString);
    function AddSlider(Parent: TContainerNode; const Pseudo: UnicodeString; const Classes: UnicodeString;
      IsDisabled: Boolean; Before, After: LongInt): TElement;
    procedure HideIfNeeded(Control: TMediaControl);
    procedure Build;
    function IsVideo: Boolean;
    { are there two rows, as over a film? }
    function HasVideoControls: Boolean;
    function IsWanted(Control: TMediaControl): Boolean;
    function IsDisabled(Control: TMediaControl): Boolean;
    function DurationText: UnicodeString;
    function WidthOf(Control: TMediaControl): LongInt;
    function Fit: TMediaControlSet;
  public
    procedure Trace(Visitor: TVisitor); override;
    { looks at how large all is. False if nothing changes by that }
    function Update: Boolean;
    property State: TMediaControlsState read FState;
  end;

{ minutes and seconds, and hours if there are any }
function FormatMediaTime(Time: Double): UnicodeString;
function NoMedia: TMediaInfo;
{ puts them into the shadow tree of Media, which is empty }
procedure BuildMediaControls(Media: TElement; const Info: TMediaInfo; const State: TMediaControlsState);
{ nil if Media has none }
function MediaControlsOf(Media: TElement): TMediaControls;
{ to be called once the page is laid out. If it returns True then styles and layout have to be done again }
function UpdateMediaControls(Document: TDocument): Boolean;

implementation

uses
  Math, SysUtils, blink.atomic_string, blink.qualified_name, blink.block_node,
  blink.computed_style, blink.layout_unit,
  blink.layout_object, blink.shadow_trees;

const
  kAudioButtonPadding = 20;
  kVideoButtonPadding = 26;
  { of what is not shown }
  kDefaultButtonSize = 48;
  kDefaultTimeDisplayDigitWidth = 8;
  kDefaultTimeDisplayColonWidth = 3;
  kTimeDisplayExtraCharacterWidth = 9;
  { of one that would be shown and hidden in turn }
  kMostRounds = 4;
  { from this width on a film has large controls }
  kSizingLargeThreshold = 1441;
  kStateClasses: array[TMediaState] of UnicodeString = ('phase-pre-ready state-no-source',
    'phase-pre-ready state-no-metadata', 'phase-ready state-stopped');

{ Nothing is known about it yet. }
function NoMedia: TMediaInfo;
begin
  Result := Default(TMediaInfo);
  Result.Duration := NaN;
end;

{ Such as 0:05 or 1:02:03. }
function FormatMediaTime(Time: Double): UnicodeString;
var
  Sign: string;
  Seconds, Minutes, Hours: LongInt;
begin
  if IsNan(Time) or IsInfinite(Time) then
    Time := 0;
  if Time < 0 then
    Sign := '-'
  else
    Sign := '';
  Seconds := Trunc(Min(Abs(Time), MaxInt));
  Minutes := Seconds div 60;
  Hours := Minutes div 60;
  Seconds := Seconds mod 60;
  Minutes := Minutes mod 60;
  if Hours > 0 then
    Result := UnicodeString(Format('%s%d:%.2d:%.2d', [Sign, Hours, Minutes, Seconds]))
  else
    Result := UnicodeString(Format('%s%d:%.2d', [Sign, Minutes, Seconds]));
end;

{ At first all of them are hidden: what has room is known only after a layout. }
class operator TMediaControlsState.Initialize(var A: TMediaControlsState);
begin
  A.Width := 0;
  A.Rounds := 1;
  A.Hidden := [TMediaControl.kPlayButton..TMediaControl.kPlaybackSpeedButton];
  A.TrackWidth := 0;
end;

{ --- what they are made of }

procedure TMediaControls.Trace(Visitor: TVisitor);
var
  Control: TMediaControl;
begin
  inherited;
  for Control in TMediaControl do
    Visitor.Trace(FParts[Control]);
  Visitor.Trace(FTrack);
end;

procedure SetPart(Element: TElement; const Pseudo, Classes: UnicodeString);
begin
  Element.ShadowPseudoId := TAtomicString.Create(Pseudo);
  { the rules for them name each other by this attribute, too }
  Element.SetAttribute(TQualifiedName(kPseudoAttr), TAtomicString.Create(Pseudo));
  if Classes <> '' then
    Element.SetAttribute(TQualifiedName(kClassAttr), TAtomicString.Create(Classes));
end;

function TMediaControls.Add(Parent: TContainerNode; const Pseudo, Classes: UnicodeString): TElement;
begin
  Result := TShadowPartElement.Create(TQualifiedName(kDivTag), GetDocument);
  SetPart(Result, Pseudo, Classes);
  Parent.AppendChild(Result);
end;

function TMediaControls.AddInput(Parent: TContainerNode; const Kind, Pseudo, Classes: UnicodeString;
  IsDisabled: Boolean): TElement;
begin
  Result := TShadowPartElement.Create(TQualifiedName(kInputTag), GetDocument);
  Result.SetAttribute(TQualifiedName(kTypeAttr), TAtomicString.Create(Kind));
  SetPart(Result, Pseudo, Classes);
  if IsDisabled then
    Result.SetAttribute(TQualifiedName(kDisabledAttr), TAtomicString.Create(''));
  Parent.AppendChild(Result);
end;

procedure TMediaControls.HideIfNeeded(Control: TMediaControl);
begin
  if Control in FState.Hidden then
    FParts[Control].SetAttribute(TQualifiedName(kStyleAttr), TAtomicString.Create('display: none;'));
end;

function TMediaControls.AddButton(Parent: TContainerNode; Control: TMediaControl; const Pseudo: UnicodeString;
  IsDisabled: Boolean; const Classes: UnicodeString): TElement;
begin
  Result := AddInput(Parent, 'button', Pseudo, Classes, IsDisabled);
  FParts[Control] := Result;
  { Every button but this one has a grey circle that appears under the mouse. The mute button shares that of the volume.
    }
  HideIfNeeded(Control);
  if Control <> TMediaControl.kMuteButton then
    Add(Result.AttachShadow, '-internal-media-controls-button-hover-background');
end;

procedure TMediaControls.AddTime(Parent: TContainerNode; Control: TMediaControl; const Pseudo, Text: UnicodeString);
begin
  FParts[Control] := Add(Parent, Pseudo);
  FParts[Control].AppendChild(TText.Create(GetDocument, Text));
  HideIfNeeded(Control);
end;

function SegmentStyle(Width: LongInt): UnicodeString;
begin
  Result := UnicodeString('width: ' + IntToStr(Width) + 'px; left: 0px;');
end;

{ A slider is an <input type=range> with bars drawn into its track. }
function TMediaControls.AddSlider(Parent: TContainerNode; const Pseudo, Classes: UnicodeString; IsDisabled: Boolean;
  Before, After: LongInt): TElement;
var
  Background: TElement;
  Track: TShadowPartElement;
begin
  Result := AddInput(Parent, 'range', Pseudo, Classes, IsDisabled);
  Result.SetAttribute(TQualifiedName(kStepAttr), TAtomicString.Create('any'));
  Result.SetAttribute(TQualifiedName(kValueAttr), TAtomicString.Create('0'));
  BuildSliderParts(Result);
  Track := FindShadowPart(Result, TShadowPart.kSliderTrack);
  Track.ShadowPseudoId := TAtomicString.Create('-internal-media-controls-segmented-track');
  Background := Add(Track, '-internal-track-segment-background');
  Add(Background, '-internal-track-segment-highlight-before').SetAttribute(TQualifiedName(kStyleAttr),
    TAtomicString.Create(SegmentStyle(Before)));
  Add(Background, '-internal-track-segment-highlight-after').SetAttribute(TQualifiedName(kStyleAttr),
    TAtomicString.Create(SegmentStyle(After)));
end;

function TMediaControls.IsVideo: Boolean;
begin
  Result := ShadowHost.HTMLTag = kVideoTag;
end;

{ A <video> with a file that has sound only looks like an <audio>. }
function TMediaControls.HasVideoControls: Boolean;
begin
  Result := IsVideo and not (FInfo.HasAudio and not FInfo.HasVideo);
end;

{ Would it be shown if there were room for it? }
function TMediaControls.IsWanted(Control: TMediaControl): Boolean;
begin
  case Control of
    TMediaControl.kFullscreenButton:
      Result := IsVideo and (HasVideoControls or FInfo.HasVideo);
    TMediaControl.kDuration:
      { of a sound it is there before anything is known about it, and stays }
      Result := not IsInfinite(FInfo.Duration) and (not IsNan(FInfo.Duration) or not HasVideoControls);
  else
    Result := True;
  end;
end;

{ It is shown, but does nothing. }
function TMediaControls.IsDisabled(Control: TMediaControl): Boolean;
begin
  case Control of
    TMediaControl.kPlayButton: Result := FInfo.State = TMediaState.kNoSource;
    TMediaControl.kOverflowButton: Result := HasVideoControls and (FInfo.State = TMediaState.kNoSource);
    TMediaControl.kTimeline: Result := FInfo.State in [TMediaState.kNoSource, TMediaState.kNotLoaded];
    TMediaControl.kMuteButton: Result := not FInfo.HasAudio;
    TMediaControl.kFullscreenButton: Result := HasVideoControls and not FInfo.HasVideo;
  else
    Result := False;
  end;
end;

function TMediaControls.DurationText: UnicodeString;
begin
  Result := '/ ' + FormatMediaTime(FInfo.Duration);
end;

{ Makes all elements of the controls in the shadow tree. Their names are those of Chromium, as its style sheet goes by
  them. }
procedure TMediaControls.Build;
var
  Classes: UnicodeString;
  Enclosure, Panel, Buttons, Volume: TElement;
  Timeline: TMediaControl;
  Loaded: LongInt;
begin
  Classes := kStateClasses[FInfo.State];
  if HasVideoControls then
  begin
    { a film that has a picture of its own, or any, needs no background }
    if not FInfo.HasVideo and (ShadowHost.GetAttribute(TQualifiedName(kPosterAttr)).Text = '')
      and (FInfo.State <> TMediaState.kStopped) then
      Classes := Classes + ' use-default-poster';
    if FState.Width >= kSizingLargeThreshold then
      Classes := Classes + ' sizing-large'
    else
      Classes := Classes + ' sizing-small';
  end
  else if IsVideo then
    Classes := Classes + ' audio-only';
  SetPart(Self, '-webkit-media-controls', Classes);
  Add(Self, '-webkit-media-controls-overlay-enclosure');
  Enclosure := Add(Self, '-webkit-media-controls-enclosure');
  Panel := Add(Enclosure, '-webkit-media-controls-panel');
  Buttons := Panel;
  if HasVideoControls then
    Buttons := Add(Panel, '-internal-media-controls-button-panel');
  AddButton(Buttons, TMediaControl.kPlayButton, '-webkit-media-controls-play-button',
    IsDisabled(TMediaControl.kPlayButton), 'pause');
  AddTime(Buttons, TMediaControl.kCurrentTime, '-webkit-media-controls-current-time-display', FormatMediaTime(0));
  AddTime(Buttons, TMediaControl.kDuration, '-webkit-media-controls-time-remaining-display', DurationText);
  if HasVideoControls then
    Add(Buttons, '-internal-media-controls-button-spacer');
  Timeline := TMediaControl.kTimeline;
  { all of it is loaded as soon as anything is }
  Loaded := 0;
  if FInfo.State = TMediaState.kStopped then
    Loaded := FState.TrackWidth;
  FParts[Timeline] := AddSlider(Panel, '-webkit-media-controls-timeline', '', IsDisabled(Timeline), 0, Loaded);
  FTrack := FindShadowPart(FParts[Timeline], TShadowPart.kSliderTrack);
  Volume := Add(Buttons, '-webkit-media-controls-volume-control-container', 'closed');
  if TMediaControl.kMuteButton in FState.Hidden then
    Volume.SetAttribute(TQualifiedName(kStyleAttr), TAtomicString.Create('display: none;'));
  Add(Volume, '-webkit-media-controls-volume-control-hover-background');
  if FInfo.HasAudio then
    AddSlider(Volume, '-webkit-media-controls-volume-slider', 'closed', False, 0, 0);
  Classes := '';
  if ShadowHost.HasAttribute(TQualifiedName(kMutedAttr)) then
    Classes := 'muted';
  AddButton(Volume, TMediaControl.kMuteButton, '-webkit-media-controls-mute-button',
    IsDisabled(TMediaControl.kMuteButton), Classes);
  AddButton(Buttons, TMediaControl.kFullscreenButton, '-webkit-media-controls-fullscreen-button',
    IsDisabled(TMediaControl.kFullscreenButton));
  AddButton(Buttons, TMediaControl.kOverflowButton, '-internal-media-controls-overflow-button',
    IsDisabled(TMediaControl.kOverflowButton));
end;

{ --- what has room }

{ of one that is not shown it is only a guess }
function TMediaControls.WidthOf(Control: TMediaControl): LongInt;
var
  Box: TLayoutObject;
  Text: UnicodeString;
  Colons: LongInt;
begin
  Box := nil;
  if FParts[Control] <> nil then
    Box := LayoutObjectOf(FParts[Control]);
  { What was laid out tells it exactly. }
  if (Box <> nil) and Box.IsBox then
    Exit(LaidOutSizeOf(TLayoutBox(Box)).Width.Round);
  Result := kDefaultButtonSize;
  case Control of
    TMediaControl.kCurrentTime, TMediaControl.kDuration:
      begin
        if Control = TMediaControl.kDuration then
        begin
          Text := FormatMediaTime(FInfo.Duration);
          Result := kTimeDisplayExtraCharacterWidth;
        end
        else
        begin
          Text := FormatMediaTime(0);
          Result := 0;
        end;
        Colons := 1;
        if Length(Text) > 5 then
          Colons := 2;
        Inc(Result, kDefaultTimeDisplayColonWidth * Colons + kDefaultTimeDisplayDigitWidth * (Length(Text) - Colons));
      end;
  end;
end;

{ what has to be hidden }
function TMediaControls.Fit: TMediaControlSet;
var
  Room, Width: LongInt;
  Control, Last: TMediaControl;
  HasLast, HasRoom, WantsMenu: Boolean;
begin
  Result := [];
  Room := FState.Width;
  if HasVideoControls then
    Dec(Room, kVideoButtonPadding)
  else
    Dec(Room, kAudioButtonPadding);
  HasRoom := True;
  HasLast := False;
  WantsMenu := False;
  Last := TMediaControl.kPlayButton;
  for Control := TMediaControl.kPlayButton to TMediaControl.kPlaybackSpeedButton do
  begin
    if not IsWanted(Control) then
    begin
      Include(Result, Control);
      Continue;
    end;
    Width := WidthOf(Control);
    { how fast it plays is always in the menu }
    if HasRoom and (Control <> TMediaControl.kPlaybackSpeedButton) and (Room >= Width) then
    begin
      Dec(Room, Width);
      Last := Control;
      HasLast := True;
    end
    else
    begin
      Include(Result, Control);
      HasRoom := False;
      if not (Control in [TMediaControl.kCurrentTime, TMediaControl.kDuration]) and not IsDisabled(Control) then
        WantsMenu := True;
    end;
  end;
  if not (WantsMenu or IsDisabled(TMediaControl.kOverflowButton)) then
  begin
    Include(Result, TMediaControl.kOverflowButton);
    Exit;
  end;
  { the menu takes the place of the last one }
  if HasLast and (Room < WidthOf(TMediaControl.kOverflowButton)) then
    Include(Result, Last);
end;

{ Looks after a layout whether the size asks for other controls. True if so: then styles and layout have to be done
  again. }
function TMediaControls.Update: Boolean;
var
  Box: TLayoutBox;
  Fitting: TMediaControlSet;
  Width: LongInt;
begin
  Result := False;
  if (LayoutObjectOf(ShadowHost) = nil) or not (LayoutObjectOf(ShadowHost) is TLayoutMedia) then
    Exit;
  Box := TLayoutBox(LayoutObjectOf(ShadowHost));
  Width := Trunc(LaidOutContentSizeOf(Box).Width.ToFloat / Box.Style.EffectiveZoom);
  if Width <> FState.Width then
  begin
    FState.Width := Width;
    FState.Rounds := 1;
    { Hiding one control can change the room for the others, which could go back and forth for ever. }
    if FInfo.State = TMediaState.kStopped then
      FState.Rounds := kMostRounds;
    Exit(True);
  end;
  if FState.Rounds > 0 then
  begin
    Dec(FState.Rounds);
    Fitting := Fit;
    Result := Fitting <> FState.Hidden;
    if not Result then
      FState.Rounds := 0;
    FState.Hidden := Fitting;
  end;
  if (FInfo.State = TMediaState.kStopped) and (FTrack <> nil) and (LayoutObjectOf(FTrack) <> nil)
    and LayoutObjectOf(FTrack).IsBox then
  begin
    Width := LaidOutSizeOf(TLayoutBox(LayoutObjectOf(FTrack))).Width.Round;
    Result := Result or (Width <> FState.TrackWidth);
    FState.TrackWidth := Width;
  end;
end;

{ Puts the controls into the shadow tree of an <audio> or <video>. }
procedure BuildMediaControls(Media: TElement; const Info: TMediaInfo; const State: TMediaControlsState);
var
  Controls: TMediaControls;
begin
  Controls := TMediaControls.Create(TQualifiedName(kDivTag), Media.GetDocument);
  Media.ShadowRoot.AppendChild(Controls);
  Controls.FInfo := Info;
  Controls.FState := State;
  Controls.Build;
end;

{ Or nil if it has none. }
function MediaControlsOf(Media: TElement): TMediaControls;
begin
  if (Media.ShadowRoot <> nil) and (Media.ShadowRoot.FirstChild is TMediaControls) then
    Result := TMediaControls(Media.ShadowRoot.FirstChild)
  else
    Result := nil;
end;

{ Does this for all of a page. True if any has changed. }
function UpdateMediaControls(Document: TDocument): Boolean;
var
  Element: TElement;
begin
  Result := False;
  { most pages have none, and looking for them takes as long as the page is }
  if not HasSeenMedia then Exit;
  Element := NextElement(Document);
  while Element <> nil do
  begin
    if (Element.HTMLTag in [kAudioTag, kVideoTag]) and (MediaControlsOf(Element) <> nil) then
      Result := MediaControlsOf(Element).Update or Result;
    Element := NextElement(Element);
  end;
end;

end.
