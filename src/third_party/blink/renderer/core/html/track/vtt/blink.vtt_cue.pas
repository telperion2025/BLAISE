{ blink.vtt_cue - one text of a WebVTT file, with where it is to be seen. After core/html/track/vtt/vtt_cue.*,
  vtt_scanner.*, vtt_tokenizer.*, vtt_element.* and the tree builder of vtt_parser.cc of Blink, Chromium 150.0.7871.323.
  Copyright (c) 2011, 2013 Google Inc., 2014 Opera Software ASA, 2010, 2011 Apple Inc., 2013 The Chromium Authors.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here: elements of HTML are made at once, without a tree of VTT elements before that. There are no
  regions, as in Chromium 150 itself, where they are switched off. }
unit blink.vtt_cue;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.v8_binding, blink.dom, blink.text_track;

type
  { reads a line }
  TVTTScanner = record
    Text: UnicodeString;
    { of the next character, from 1 }
    At: SizeInt;
    procedure Start(const AText: UnicodeString);
    function IsAtEnd: Boolean;
    procedure SkipSpaces;
    { if that is what comes next }
    function Scan(const S: UnicodeString): Boolean;
    { how many there were }
    function ScanDigits(out Number: LongWord): LongInt;
    function ScanDouble(out Number: Double): Boolean;
    { a number from 0 to 100, with its sign behind it }
    function ScanPercentage(out Number: Double): Boolean;
    function Rest: UnicodeString;
    { up to the next space }
    function Word: UnicodeString;
  end;

  TWritingDirection = (kHorizontal, kVerticalGrowingLeft, kVerticalGrowingRight);
  TCueAlignment = (kStart, kCenter, kEnd, kLeft, kRight);

  TVTTCue = class(TTextTrackCue)
  private
    FDocument: TDocument;
    FText: UnicodeString;
    { not a number: automatic }
    FLine, FPosition: Double;
    FSize: Double;
    FDirection: TWritingDirection;
    FAlignment: TCueAlignment;
    FSnapsToLines: Boolean;
  public
    constructor Create(ADocument: TDocument; AStart, AEnd: Double; const AText: UnicodeString);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    { what follows the times in the file }
    procedure ParseSettings(const Settings: UnicodeString);
    function AsHTML: TDocumentFragment;
    property Text: UnicodeString read FText;
  end;

{ a time such as 01:02:03.456, in seconds }
function CollectTimeStamp(var Input: TVTTScanner; out Time: Double): Boolean;

procedure RegisterVTTCues;

implementation

uses
  Math, SysUtils, v8.objects, v8.roots, v8.string_, blink.atomic_string, blink.html_entity_parser, blink.idl,
  blink.local_frame, blink.names, blink.qualified_name, blink.segmented_string;

const
  kAlignments: array[TCueAlignment] of UnicodeString = ('start', 'center', 'end', 'left', 'right');
  kDirections: array[TWritingDirection] of UnicodeString = ('', 'rl', 'lr');

{ --- TVTTScanner --- }

procedure TVTTScanner.Start(const AText: UnicodeString);
begin
  Text := AText;
  At := 1;
end;

function TVTTScanner.IsAtEnd: Boolean;
begin
  Result := At > Length(Text);
end;

function IsSpace(C: WideChar): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #12) or (C = #13);
end;

procedure TVTTScanner.SkipSpaces;
begin
  while not IsAtEnd and IsSpace(Text[At]) do
    Inc(At);
end;

function TVTTScanner.Scan(const S: UnicodeString): Boolean;
begin
  Result := Copy(Text, At, Length(S)) = S;
  if Result then
    Inc(At, Length(S));
end;

function TVTTScanner.ScanDigits(out Number: LongWord): LongInt;
var
  Value: QWord;
begin
  Value := 0;
  Result := 0;
  while not IsAtEnd and (Text[At] >= '0') and (Text[At] <= '9') do
  begin
    Value := Value * 10 + Ord(Text[At]) - Ord('0');
    if Value > High(LongWord) then
      Value := High(LongWord);
    Inc(Result);
    Inc(At);
  end;
  Number := Value;
end;

function TVTTScanner.ScanDouble(out Number: Double): Boolean;
var
  Start_: SizeInt;
  Count, Code: LongInt;
  Ignored: LongWord;
begin
  Number := 0;
  Start_ := At;
  Count := ScanDigits(Ignored);
  if Scan('.') then
    Inc(Count, ScanDigits(Ignored));
  if Count = 0 then
  begin
    At := Start_;
    Exit(False);
  end;
  Val('0' + string(Copy(Text, Start_, At - Start_)) + '0', Number, Code);
  if Pos('.', string(Copy(Text, Start_, At - Start_))) = 0 then
    Val(string(Copy(Text, Start_, At - Start_)), Number, Code);
  Result := (Code = 0) and not IsInfinite(Number);
end;

function TVTTScanner.ScanPercentage(out Number: Double): Boolean;
var
  Start_: SizeInt;
begin
  Start_ := At;
  Result := ScanDouble(Number) and Scan('%');
  if not Result then
    At := Start_;
end;

function TVTTScanner.Rest: UnicodeString;
begin
  Result := Copy(Text, At, Length(Text));
  At := Length(Text) + 1;
end;

function TVTTScanner.Word: UnicodeString;
var
  Start_: SizeInt;
begin
  Start_ := At;
  while not IsAtEnd and not IsSpace(Text[At]) do
    Inc(At);
  Result := Copy(Text, Start_, At - Start_);
end;

function CollectTimeStamp(var Input: TVTTScanner; out Time: Double): Boolean;
var
  Hours, Minutes, Seconds, Parts: LongWord;
  Digits: LongInt;
  HasHours: Boolean;
begin
  Time := 0;
  Digits := Input.ScanDigits(Hours);
  if Digits = 0 then
    Exit(False);
  HasHours := (Digits <> 2) or (Hours > 59);
  if not Input.Scan(':') or (Input.ScanDigits(Minutes) <> 2) then
    Exit(False);
  if HasHours or (Copy(Input.Text, Input.At, 1) = ':') then
  begin
    if not Input.Scan(':') or (Input.ScanDigits(Seconds) <> 2) then
      Exit(False);
  end
  else
  begin
    Seconds := Minutes;
    Minutes := Hours;
    Hours := 0;
  end;
  if not Input.Scan('.') or (Input.ScanDigits(Parts) <> 3) or (Minutes > 59) or (Seconds > 59) then
    Exit(False);
  Time := (Int64(Hours) * 3600000 + Int64(Minutes) * 60000 + Int64(Seconds) * 1000 + Parts) / 1000;
  Result := True;
end;

{ --- from text to elements --- }

type
  TVTTTokenKind = (kText, kStartTag, kEndTag, kTimestamp);
  TVTTToken = record
    Kind: TVTTTokenKind;
    { the name of a tag, or the text }
    Text: UnicodeString;
    Classes, Annotation: UnicodeString;
  end;

  TVTTNodeKind = (kNone, kClass, kItalic, kLanguage, kBold, kUnderline, kRuby, kRubyText, kVoice);

{ with what comes after &. AllowedCharacter: before that one & means nothing }
procedure ProcessEntity(var Source: TSegmentedString; var Output: UnicodeString; AllowedCharacter: WideChar = #0);
var
  Decoded: TDecodedHTMLEntity;
  NotEnough: Boolean;
  I: LongInt;
begin
  if ConsumeHTMLEntity(Source, Decoded, NotEnough, AllowedCharacter) and not NotEnough then
    for I := 0 to Decoded.Length - 1 do
      Output := Output + Decoded.Data[I]
  else
    Output := Output + '&';
end;

{ False at the end }
function NextToken(var Source: TSegmentedString; out Token: TVTTToken): Boolean;
type
  TState = (kStartTag, kClass, kAnnotation, kEndTag, kTimestamp);
var
  State: TState;
  C: WideChar;
  Name: UnicodeString;

  procedure AddClass;
  begin
    if (Token.Classes <> '') and (Name <> '') then
      Token.Classes := Token.Classes + ' ';
    Token.Classes := Token.Classes + Name;
    Name := '';
  end;

begin
  Token := Default(TVTTToken);
  if Source.IsEmpty then
    Exit(False);
  Result := True;
  if Source.CurrentChar <> '<' then
  begin
    Token.Kind := TVTTTokenKind.kText;
    while not Source.IsEmpty and (Source.CurrentChar <> '<') do
    begin
      C := Source.CurrentChar;
      Source.Advance;
      if C = '&' then
        ProcessEntity(Source, Token.Text)
      else
        Token.Text := Token.Text + C;
    end;
    Exit;
  end;
  Source.Advance;
  C := Source.CurrentChar;
  Token.Kind := TVTTTokenKind.kStartTag;
  State := TState.kStartTag;
  if not Source.IsEmpty then
    if C = '/' then
    begin
      Source.Advance;
      State := TState.kEndTag;
      Token.Kind := TVTTTokenKind.kEndTag;
    end
    else if (C >= '0') and (C <= '9') then
    begin
      State := TState.kTimestamp;
      Token.Kind := TVTTTokenKind.kTimestamp;
    end;
  Name := '';
  while not Source.IsEmpty do
  begin
    C := Source.CurrentChar;
    Source.Advance;
    if C = '>' then
      Break;
    case State of
      TState.kStartTag:
        if IsSpace(C) then
          State := TState.kAnnotation
        else if C = '.' then
          State := TState.kClass
        else
          Token.Text := Token.Text + C;
      TState.kClass:
        if IsSpace(C) then
        begin
          AddClass;
          State := TState.kAnnotation;
        end
        else if C = '.' then
          AddClass
        else
          Name := Name + C;
      TState.kAnnotation:
        if C = '&' then
          ProcessEntity(Source, Token.Annotation, '>')
        else
          Token.Annotation := Token.Annotation + C;
    else
      Token.Text := Token.Text + C;
    end;
  end;
  if State = TState.kClass then
    AddClass;
end;

function KindOfName(const Name: UnicodeString): TVTTNodeKind;
const
  kNames: array[TVTTNodeKind] of UnicodeString = ('', 'c', 'i', 'lang', 'b', 'u', 'ruby', 'rt', 'v');
begin
  for Result := High(TVTTNodeKind) downto TVTTNodeKind.kClass do
    if kNames[Result] = Name then
      Exit;
  Result := TVTTNodeKind.kNone;
end;

function TimeText(Time: Double): UnicodeString;
var
  Value: Int64;
begin
  Value := Trunc(Time * 1000);
  Result := UnicodeString(Format('%.2d:%.2d:%.2d.%.3d', [Value div 3600000, Value div 60000 mod 60, Value div 1000 mod
    60,
    Value mod 1000]));
end;

function TVTTCue.AsHTML: TDocumentFragment;
const
  kTags: array[TVTTNodeKind] of THTMLTag = (kSpanTag, kSpanTag, kITag, kSpanTag, kBTag, kUTag, kRubyTag, kRtTag,
    kSpanTag);
var
  Source: TSegmentedString;
  Token: TVTTToken;
  { those that are open, and what they are }
  Nodes: array of TContainerNode;
  Kinds: array of TVTTNodeKind;
  Depth: SizeInt;
  Kind: TVTTNodeKind;
  Element: TElement;
  Input: TVTTScanner;
  Time: Double;
begin
  Result := TDocumentFragment.Create(FDocument);
  if FText = '' then
  begin
    Result.AppendChild(TText.Create(FDocument, ''));
    Exit;
  end;
  SetLength(Nodes, 1);
  SetLength(Kinds, 1);
  Nodes[0] := Result;
  Kinds[0] := TVTTNodeKind.kNone;
  Depth := 0;
  Source := TSegmentedString.Create(UnicodeStringReplace(UnicodeStringReplace(UnicodeStringReplace(FText, #13#10, #10,
    [rfReplaceAll]), #13, #10, [rfReplaceAll]), #0, #$FFFD, [rfReplaceAll]));
  Source.Close;
  while NextToken(Source, Token) do
    case Token.Kind of
      TVTTTokenKind.kText: Nodes[Depth].AppendChild(TText.Create(FDocument, Token.Text));
      TVTTTokenKind.kStartTag:
      begin
        Kind := KindOfName(Token.Text);
        if (Kind = TVTTNodeKind.kNone)
          or (Kind = TVTTNodeKind.kRubyText) and (Kinds[Depth] <> TVTTNodeKind.kRuby) then
          Continue;
        Element := FDocument.CreateElement(TQualifiedName(kTags[Kind]));
        if Kind = TVTTNodeKind.kVoice then
          Element.SetAttribute(kTitleAttr, TAtomicString.Create(Token.Annotation))
        else if Kind = TVTTNodeKind.kLanguage then
          Element.SetAttribute(kLangAttr, TAtomicString.Create(Token.Annotation));
        if Token.Classes <> '' then
          Element.SetAttribute(kClassAttr, TAtomicString.Create(Token.Classes));
        Nodes[Depth].AppendChild(Element);
        Inc(Depth);
        SetLength(Nodes, Depth + 1);
        SetLength(Kinds, Depth + 1);
        Nodes[Depth] := Element;
        Kinds[Depth] := Kind;
      end;
      TVTTTokenKind.kEndTag:
      begin
        Kind := KindOfName(Token.Text);
        if (Kind = TVTTNodeKind.kNone) or (Depth = 0) then
          Continue;
        if Kind <> Kinds[Depth] then
        begin
          if (Kind <> TVTTNodeKind.kRuby) or (Kinds[Depth] <> TVTTNodeKind.kRubyText) then
            Continue;
          Dec(Depth);
        end;
        if Depth > 0 then
          Dec(Depth);
      end;
      TVTTTokenKind.kTimestamp:
      begin
        Input.Start(Token.Text);
        if CollectTimeStamp(Input, Time) then
          Nodes[Depth].AppendChild(TProcessingInstruction.Create(FDocument, 'timestamp', TimeText(Time)));
      end;
    end;
end;

{ --- TVTTCue --- }

constructor TVTTCue.Create(ADocument: TDocument; AStart, AEnd: Double; const AText: UnicodeString);
begin
  inherited Create(AStart, AEnd);
  FDocument := ADocument;
  FText := AText;
  FLine := NaN;
  FPosition := NaN;
  FSize := 100;
  FAlignment := TCueAlignment.kCenter;
  FSnapsToLines := True;
end;

procedure TVTTCue.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FDocument);
end;

function TVTTCue.IdlInterface: LongInt;
begin
  Result := iVTTCue;
end;

function TVTTCue.EventRealm: TRealm;
begin
  Result := FDocument.EventRealm;
end;

procedure TVTTCue.ParseSettings(const Settings: UnicodeString);
var
  Input, Value: TVTTScanner;
  Name: UnicodeString;
  Number: Double;
  IsPercentage, IsNegative: Boolean;
  Alignment: TCueAlignment;
begin
  Input.Start(Settings);
  while True do
  begin
    Input.SkipSpaces;
    if Input.IsAtEnd then
      Break;
    Name := Input.Word;
    if Pos(':', Name) = 0 then
      Continue;
    Value.Start(Copy(Name, Pos(':', Name) + 1, Length(Name)));
    Name := Copy(Name, 1, Pos(':', Name) - 1);
    if Name = 'vertical' then
    begin
      if Value.Text = 'rl' then
        FDirection := TWritingDirection.kVerticalGrowingLeft
      else if Value.Text = 'lr' then
        FDirection := TWritingDirection.kVerticalGrowingRight;
    end
    else if Name = 'line' then
    begin
      IsPercentage := Value.ScanPercentage(Number);
      if IsPercentage then
      begin
        if Number > 100 then
          Continue;
      end
      else
      begin
        IsNegative := Value.Scan('-');
        if not Value.ScanDouble(Number) then
          Continue;
        if IsNegative and (Number <> 0) then
          Number := -Number;
      end;
      if not Value.IsAtEnd then
        Continue;
      FLine := Number;
      FSnapsToLines := not IsPercentage;
    end
    else if (Name = 'position') or (Name = 'size') then
    begin
      if Value.ScanPercentage(Number) and (Number <= 100) and Value.IsAtEnd then
        if Name = 'size' then
          FSize := Number
        else
          FPosition := Number;
    end
    else if Name = 'align' then
      for Alignment := Low(TCueAlignment) to High(TCueAlignment) do
        if Value.Text = kAlignments[Alignment] then
          FAlignment := Alignment;
  end;
end;

{ --- for scripts --- }

function Cue(C: TCall): TVTTCue; inline;
begin
  Result := TVTTCue(C.This);
end;

procedure NewCue(C: TCall);
begin
  C.Return(TVTTCue.Create(WindowOfRealm(C.Realm).Document, C.Number(0), C.Number(1), C.Text(2)));
end;

procedure GetVertical(C: TCall); begin C.ReturnText(kDirections[Cue(C).FDirection]); end;

procedure PutVertical(C: TCall);
begin
  Cue(C).WillChange;
  Cue(C).FDirection := TWritingDirection(C.Int(0));
  Cue(C).DidChange;
end;

procedure GetSnap(C: TCall); begin C.ReturnFlag(Cue(C).FSnapsToLines); end;

procedure PutSnap(C: TCall);
begin
  Cue(C).WillChange;
  Cue(C).FSnapsToLines := C.Flag(0);
  Cue(C).DidChange;
end;

procedure ReturnPlace(C: TCall; Place: Double);
begin
  if IsNan(Place) then
    C.ReturnText('auto')
  else
    C.ReturnNumber(Place);
end;

{ not a number if it is the word auto }
function PlaceOf(C: TCall): Double;
begin
  if C.Args[0].Kind = TIdlKind.kEnumeration then
    Result := NaN
  else
    Result := C.Number(0);
end;

procedure GetLine(C: TCall); begin ReturnPlace(C, Cue(C).FLine); end;

procedure PutLine(C: TCall);
begin
  Cue(C).WillChange;
  Cue(C).FLine := PlaceOf(C);
  Cue(C).DidChange;
end;

{ throws if it is not one }
function IsPercentage(C: TCall; Value: Double): Boolean;
begin
  Result := IsNan(Value) or (Value >= 0) and (Value <= 100);
  if not Result then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The value provided is outside the range [0, 100].');
end;

procedure GetPosition(C: TCall); begin ReturnPlace(C, Cue(C).FPosition); end;

procedure PutPosition(C: TCall);
begin
  if not IsPercentage(C, PlaceOf(C)) then
    Exit;
  Cue(C).WillChange;
  Cue(C).FPosition := PlaceOf(C);
  Cue(C).DidChange;
end;

procedure GetSize(C: TCall); begin C.ReturnNumber(Cue(C).FSize); end;

procedure PutSize(C: TCall);
begin
  if not IsPercentage(C, C.Number(0)) then
    Exit;
  Cue(C).WillChange;
  Cue(C).FSize := C.Number(0);
  Cue(C).DidChange;
end;

procedure GetAlign(C: TCall); begin C.ReturnText(kAlignments[Cue(C).FAlignment]); end;

procedure PutAlign(C: TCall);
begin
  Cue(C).WillChange;
  Cue(C).FAlignment := TCueAlignment(C.Int(0));
  Cue(C).DidChange;
end;

procedure GetText(C: TCall); begin C.ReturnText(Cue(C).FText); end;

procedure PutText(C: TCall);
begin
  Cue(C).WillChange;
  Cue(C).FText := C.Text(0);
  Cue(C).DidChange;
end;

procedure GetAsHTML(C: TCall); begin C.Return(Cue(C).AsHTML); end;

procedure RegisterVTTCues;
begin
  Method(VTTCue_constructor, NewCue);
  Attribute(VTTCue_vertical, GetVertical, PutVertical);
  Attribute(VTTCue_snapToLines, GetSnap, PutSnap);
  Attribute(VTTCue_line, GetLine, PutLine);
  Attribute(VTTCue_position, GetPosition, PutPosition);
  Attribute(VTTCue_size, GetSize, PutSize);
  Attribute(VTTCue_align, GetAlign, PutAlign);
  Attribute(VTTCue_text, GetText, PutText);
  Method(VTTCue_getCueAsHTML, GetAsHTML);
end;

end.
