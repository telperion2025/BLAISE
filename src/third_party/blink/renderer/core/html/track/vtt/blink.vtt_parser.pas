{ blink.vtt_parser - reads a WebVTT file. After core/html/track/vtt/vtt_parser.* and buffered_line_reader.* of Blink,
  Chromium 150.0.7871.323. Copyright (C) 2011, 2013 Google Inc., (C) 2013 Cable Television Labs, Inc., 2013 The Chromium
  Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here: all of the file is there at once. Style sheets in it are passed over. }
unit blink.vtt_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.dom, blink.text_track;

{ False if it is no such file }
function ParseVTT(Document: TDocument; const Text: UnicodeString; out Cues: TCues): Boolean;

implementation

uses
  blink.vtt_cue;

type
  TParseState = (kHeader, kStyle, kId, kTimings, kCueText, kBadCue);

  TVTTParser = record
    Document: TDocument;
    Cues: TCues;
    State: TParseState;
    { of the cue that is being read }
    Id, Settings, Content: UnicodeString;
    StartTime, EndTime: Double;
    PreviousLine: UnicodeString;
    procedure Reset;
    procedure CreateCue;
    function ReadTimings(const Line: UnicodeString): TParseState;
    function Recover(const Line: UnicodeString): TParseState;
    { of a line that may begin a cue }
    function CheckAndRecover(const Line: UnicodeString): TParseState;
    function ReadHeader(const Line: UnicodeString): TParseState;
    procedure Take(const Line: UnicodeString);
  end;

function HasArrow(const Line: UnicodeString): Boolean; inline;
begin
  Result := Pos(UnicodeString('-->'), Line) > 0;
end;

procedure TVTTParser.Reset;
begin
  Id := '';
  Settings := '';
  Content := '';
  StartTime := 0;
  EndTime := 0;
end;

procedure TVTTParser.CreateCue;
var
  Cue: TVTTCue;
begin
  Cue := TVTTCue.Create(Document, StartTime, EndTime, Content);
  Cue.SetId(Id);
  Cue.ParseSettings(Settings);
  SetLength(Cues, Length(Cues) + 1);
  Cues[High(Cues)] := Cue;
end;

function TVTTParser.ReadTimings(const Line: UnicodeString): TParseState;
var
  Input: TVTTScanner;
begin
  Result := TParseState.kBadCue;
  Input.Start(Line);
  Input.SkipSpaces;
  if not CollectTimeStamp(Input, StartTime) then
    Exit;
  Input.SkipSpaces;
  if not Input.Scan('-->') then
    Exit;
  Input.SkipSpaces;
  if not CollectTimeStamp(Input, EndTime) then
    Exit;
  Input.SkipSpaces;
  Settings := Input.Rest;
  Result := TParseState.kCueText;
end;

function TVTTParser.Recover(const Line: UnicodeString): TParseState;
begin
  Reset;
  Result := ReadTimings(Line);
end;

function TVTTParser.CheckAndRecover(const Line: UnicodeString): TParseState;
begin
  if HasArrow(Line) then
  begin
    Result := Recover(Line);
    if Result <> TParseState.kBadCue then
      Exit;
  end;
  Result := TParseState.kHeader;
end;

function TVTTParser.ReadHeader(const Line: UnicodeString): TParseState;
var
  Input: TVTTScanner;
begin
  if not HasArrow(PreviousLine) and (Copy(Line, 1, 5) = 'STYLE') then
  begin
    Input.Start(Copy(Line, 6, Length(Line)));
    Input.SkipSpaces;
    if Input.IsAtEnd then
      Exit(TParseState.kStyle);
  end;
  Result := CheckAndRecover(Line);
  if Result <> TParseState.kHeader then
  begin
    if (PreviousLine <> '') and not HasArrow(PreviousLine) then
      Id := PreviousLine;
    Exit;
  end;
  if PreviousLine = '' then
    PreviousLine := Line
  else
    PreviousLine := '';
end;

procedure TVTTParser.Take(const Line: UnicodeString);
begin
  case State of
    TParseState.kHeader: State := ReadHeader(Line);
    TParseState.kStyle:
      if (Line = '') or HasArrow(Line) then
        State := CheckAndRecover(Line);
    TParseState.kId:
      if Line <> '' then
      begin
        Reset;
        if HasArrow(Line) then
          State := ReadTimings(Line)
        else
        begin
          Id := Line;
          State := TParseState.kTimings;
        end;
      end;
    TParseState.kTimings:
      if Line = '' then
        State := TParseState.kId
      else
        State := ReadTimings(Line);
    TParseState.kCueText:
      if Line = '' then
      begin
        CreateCue;
        State := TParseState.kId;
      end
      else if HasArrow(Line) then
      begin
        CreateCue;
        State := Recover(Line);
      end
      else
      begin
        if Content <> '' then
          Content := Content + #10;
        Content := Content + Line;
      end;
    TParseState.kBadCue:
      if Line = '' then
        State := TParseState.kId
      else if HasArrow(Line) then
        State := Recover(Line);
  end;
end;

function ParseVTT(Document: TDocument; const Text: UnicodeString; out Cues: TCues): Boolean;
var
  Parser: TVTTParser;
  At, Start: SizeInt;
  Line: UnicodeString;
  IsFirst: Boolean;

  function ReadLine: Boolean;
  var
    I: SizeInt;
  begin
    Result := At <= Length(Text);
    if not Result then
      Exit;
    Start := At;
    while (At <= Length(Text)) and (Text[At] <> #10) and (Text[At] <> #13) do
      Inc(At);
    Line := Copy(Text, Start, At - Start);
    if Copy(Text, At, 2) = #13#10 then
      Inc(At);
    Inc(At);
    for I := 1 to Length(Line) do
      if Line[I] = #0 then
        Line[I] := #$FFFD;
  end;

begin
  Cues := nil;
  Parser := Default(TVTTParser);
  Parser.Document := Document;
  At := 1;
  IsFirst := True;
  while ReadLine do
    if IsFirst then
    begin
      if (Copy(Line, 1, 6) <> 'WEBVTT') or (Length(Line) > 6) and (Line[7] <> ' ') and (Line[7] <> #9) then
        Exit(False);
      IsFirst := False;
    end
    else
      Parser.Take(Line);
  if Parser.State = TParseState.kCueText then
    Parser.CreateCue;
  Cues := Parser.Cues;
  Result := True;
end;

end.
