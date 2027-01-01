{ media_controls_unittest - after Chromium 150's
  third_party/blink/renderer/modules/media_controls/media_controls_impl_test.cc: TimeIsCorrectlyFormatted,
  MediaControlsDisabledWithNoSource and what it says about sizes. Copyright 2015 The Chromium Authors. The tests of
  MP3 files, of addresses and of what has room are written for BLAISE. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.
  Not here: tests for playing, for the mouse and the keyboard, for menus, and for showing a film elsewhere. }
unit media_controls_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, layout_test_page, blink.atomic_string, blink.block_node, blink.dom, blink.layout_object,
  blink.media_controls, blink.media_query_evaluator, blink.media_resource, blink.media_values, blink.qualified_name,
  blink.vector, media.mpeg_audio, shaping_fonts, url.gurl;

const
  { MPEG 1, layer 3, 128 kbit/s, 44100 Hz, two channels }
  kFrameHead: array[0..3] of Byte = ($FF, $FB, $90, $00);
  kFrameSize = 417;

type
  TPictures = class
    function Load(const Url: TGURL; out Data: TBytes): Boolean;
  end;

var
  Pictures: TPictures;

{ Count frames without a sound in them }
function MadeSound(Count: LongInt): TBytes;
var
  I: LongInt;
begin
  Result := nil;
  { the sound itself stays empty }
  SetLength(Result, Count * kFrameSize);
  for I := 0 to Count - 1 do
    Move(kFrameHead, Result[I * kFrameSize], SizeOf(kFrameHead));
end;

{ 100 frames are 2.6 seconds }
function TPictures.Load(const Url: TGURL; out Data: TBytes): Boolean;
begin
  { whatever is asked for }
  Data := MadeSound(100);
  Result := True;
end;

{ --- addresses and files }

procedure MpegAudioDuration_Frames;
var
  Duration: Double;
begin
  EXPECT_TRUE(MpegAudioDuration(MadeSound(100), Duration), 'it is a sound');
  { each frame has 1152 numbers of the 44100 in a second }
  EXPECT_DOUBLE_EQ(100 * 1152 / Double(44100), Duration);
end;

{ what programs put before the sound must not be counted }
procedure MpegAudioDuration_TagsAndMetadata;
var
  Sound, Data: TBytes;
  Duration: Double;
begin
  Sound := MadeSound(3);
  { the first frame only tells how many there are }
  Sound[36] := Ord('X');
  Sound[37] := Ord('i');
  Sound[38] := Ord('n');
  Sound[39] := Ord('g');
  { a tag of 200 bytes: 1 * 128 + 72 }
  SetLength(Data, 10 + 200);
  FillChar(Data[0], Length(Data), 0);
  Data[0] := Ord('I');
  Data[1] := Ord('D');
  Data[2] := Ord('3');
  Data[3] := 3;
  Data[8] := 1;
  Data[9] := 72;
  { the tag comes before the sound }
  Data := Concat(Data, Sound);
  EXPECT_TRUE(MpegAudioDuration(Data, Duration), 'it is a sound');
  EXPECT_DOUBLE_EQ(2 * 1152 / Double(44100), Duration);
end;

procedure MpegAudioDuration_Others;
var
  Data: TBytes;
  Duration: Double;
begin
  EXPECT_FALSE(MpegAudioDuration(nil, Duration), 'nothing');
  Data := MadeSound(1);
  { a speed that does not exist }
  Data[2] := $F0;
  EXPECT_FALSE(MpegAudioDuration(Data, Duration), 'a wrong head');
  Data := TBytes.Create($FF, $FB);
  EXPECT_FALSE(MpegAudioDuration(Data, Duration), 'half a head');
  EXPECT_DOUBLE_EQ(0, Duration);
end;

{ the addresses that would be tried, one after the other }
function AddressesIn(const Html: UnicodeString): UnicodeString;
var
  Address: UnicodeString;
begin
  LoadPage(Html);
  Result := '';
  for Address in AddressesOfMedia(GetElementById('m'), nil) do
    Result := Result + Address + ';';
end;

procedure MediaResource_Addresses;
begin
  EXPECT_EQ(UnicodeString(''), AddressesIn('<video id=m></video>'));
  { an address at the element itself is the only one }
  EXPECT_EQ(UnicodeString('a.mp4;'), AddressesIn('<video id=m src=a.mp4><source src=b.mp4></video>'));
  EXPECT_EQ(UnicodeString('b.mp4;c.webm;'), AddressesIn('<video id=m><source src=b.mp4><source src=c.webm></video>'));
  { a kind that cannot be played is left out }
  EXPECT_EQ(UnicodeString('b.mp3;'),
    AddressesIn('<audio id=m><source src=a.ogg type=audio/ogg><source src=b.mp3 type=audio/mpeg></audio>'));
end;

{ how much to load before anyone presses play }
procedure MediaResource_Preload;
begin
  LoadPage('<audio id=n preload=none></audio><audio id=o preload=metadata></audio><audio id=p preload=auto></audio>');
  EXPECT_TRUE(PreloadOf(GetElementById('n')) = TMediaPreload.kNone, 'none');
  EXPECT_TRUE(PreloadOf(GetElementById('o')) = TMediaPreload.kMetaData, 'metadata');
  EXPECT_TRUE(PreloadOf(GetElementById('p')) = TMediaPreload.kAuto, 'auto');
end;

{ --- the controls }

{ hours only if there are any }
procedure TimeIsCorrectlyFormatted;

  procedure Check(const Expected: UnicodeString; Time: Double);
  begin
    EXPECT_EQ(Expected, FormatMediaTime(Time));
  end;

begin
  Check('-1:01:01', -3661);
  Check('-0:01', -1);
  Check('0:00', 0);
  Check('0:01', 1);
  Check('0:15', 15);
  Check('2:05', 125);
  Check('10:15', 615);
  Check('1:01:06', 3666);
  Check('20:52:03', 75123);
  Check('100:10:00', 360600);
end;

{ lays out until what has room is known }
procedure Load(const Html: UnicodeString; WithSound: Boolean = False);
var
  Rounds: LongInt;
begin
  LoadPage(Html);
  Rounds := 0;
  if WithSound then
  begin
    { any address gives the made sound }
    StyleEngine.Images.OnLoadImage := Pictures.Load;
    { what could not be loaded is not asked for again }
    GetElementById('m').SetAttribute(TQualifiedName(kSrcAttr), TAtomicString.Create('http://page.test/sound.mp3'));
  end;
  repeat
    { what does not fit is hidden, and then more may fit, so it is laid out again }
    Inc(Rounds);
    Reload;
    LayoutPage(LayoutView);
  until not UpdateMediaControls(GetElementById('m').GetDocument) or (Rounds = 20);
  EXPECT_TRUE(Rounds < 20, 'it comes to an end');
end;

{ the element with that name in the shadow tree }
function Part(const Pseudo: UnicodeString): TElement;
{ the controls are a small tree of their own, which the page cannot see }
var
  Root: TContainerNode;
begin
  Root := GetElementById('m').ShadowRoot;
  Result := NextElement(Root, Root);
  while (Result <> nil) and (Result.ShadowPseudoId.Text <> Pseudo) do
    Result := NextElement(Result, Root);
end;

function IsDisabled(const Pseudo: UnicodeString): Boolean;
begin
  EXPECT_TRUE(Part(Pseudo) <> nil, string(Pseudo));
  Result := (Part(Pseudo) <> nil) and Part(Pseudo).HasAttribute(kDisabledAttr);
end;

{ without a film there is nothing to press }
procedure MediaControlsDisabledWithNoSource;
begin
  Load('<video id=m controls></video>');
  EXPECT_TRUE(IsDisabled('-webkit-media-controls-play-button'), 'play');
  EXPECT_TRUE(IsDisabled('-internal-media-controls-overflow-button'), 'menu');
  EXPECT_TRUE(IsDisabled('-webkit-media-controls-timeline'), 'timeline');
  { nothing is loaded yet, so it could be played, but its length is not known }
  Load('<video id=m controls preload=none src="http://page.test/foo.mp4"></video>');
  EXPECT_FALSE(IsDisabled('-webkit-media-controls-play-button'), 'play');
  EXPECT_FALSE(IsDisabled('-internal-media-controls-overflow-button'), 'menu');
  EXPECT_TRUE(IsDisabled('-webkit-media-controls-timeline'), 'timeline');
  { a sound that is there }
  Load('<audio id=m controls></audio>', True);
  EXPECT_FALSE(IsDisabled('-webkit-media-controls-play-button'), 'play');
  EXPECT_FALSE(IsDisabled('-internal-media-controls-overflow-button'), 'menu');
  EXPECT_FALSE(IsDisabled('-webkit-media-controls-timeline'), 'timeline');
end;

{ only pages that ask for controls get them }
procedure NoControls;
begin
  LoadPage('<audio id=m></audio><video id=v></video>', False, True);
  EXPECT_TRUE(MediaControlsOf(GetElementById('m')) = nil, 'a sound');
  EXPECT_TRUE(BoxOf('m') = nil, 'a sound without controls has no box');
  EXPECT_TRUE(MediaControlsOf(GetElementById('v')) = nil, 'a film');
  { a page without scripts could not make its own }
  LoadPage('<audio id=m></audio>');
  EXPECT_TRUE(MediaControlsOf(GetElementById('m')) <> nil, 'without scripts');
end;

{ is there a box for it that is not empty? }
function IsShown(const Pseudo: UnicodeString): Boolean;
var
  Box: TLayoutObject;
begin
  Result := False;
  if Part(Pseudo) = nil then
    Exit;
  Box := LayoutObjectOf(Part(Pseudo));
  Result := (Box <> nil) and Box.IsBox and (LaidOutSizeOf(TLayoutBox(Box)).Width.ToFloat > 0);
end;

{ p: play, m: mute, c: where it is, d: how long it is, o: the menu }
function ShownAt(const Width: UnicodeString): UnicodeString;
begin
  Load('<audio id=m controls style="width: ' + Width + '"></audio>', True);
  Result := '';
  if IsShown('-webkit-media-controls-play-button') then Result := Result + 'p';
  if IsShown('-webkit-media-controls-mute-button') then Result := Result + 'm';
  if IsShown('-webkit-media-controls-current-time-display') then Result := Result + 'c';
  if IsShown('-webkit-media-controls-time-remaining-display') then Result := Result + 'd';
  if IsShown('-internal-media-controls-overflow-button') then Result := Result + 'o';
end;

{ as Chromium shows a sound of six seconds }
procedure WhatHasRoom;
begin
  UseTestFonts;
  EXPECT_EQ(UnicodeString('o'), ShownAt('60px'));
  EXPECT_EQ(UnicodeString('po'), ShownAt('100px'));
  EXPECT_EQ(UnicodeString('pmo'), ShownAt('130px'));
  EXPECT_EQ(UnicodeString('pmcdo'), ShownAt('400px'));
end;

procedure RegisterTests;
begin
  Pictures := TPictures.Create;
  TEST('MpegAudio', 'Frames', MpegAudioDuration_Frames);
  TEST('MpegAudio', 'TagsAndMetadata', MpegAudioDuration_TagsAndMetadata);
  TEST('MpegAudio', 'Others', MpegAudioDuration_Others);
  TEST('MediaResource', 'Addresses', MediaResource_Addresses);
  TEST('MediaResource', 'Preload', MediaResource_Preload);
  TEST('MediaControlsImplTest', 'TimeIsCorrectlyFormatted', TimeIsCorrectlyFormatted);
  TEST('MediaControlsImplTest', 'MediaControlsDisabledWithNoSource', MediaControlsDisabledWithNoSource);
  TEST('MediaControlsImplTest', 'NoControls', NoControls);
  TEST('MediaControlsImplTest', 'WhatHasRoom', WhatHasRoom);
end;

end.
