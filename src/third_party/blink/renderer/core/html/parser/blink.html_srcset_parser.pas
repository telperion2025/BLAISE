{ blink.html_srcset_parser - which of several files of a picture fits best. After Chromium 150's
  third_party/blink/renderer/core/html/parser/html_srcset_parser.*. Copyright (C) 2013 Apple Inc. All rights
  reserved. Copyright (C) 2013-2025 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/blink-apple.txt and LICENSE.

  What is different here: a file is not taken only because it has been loaded already. }
unit blink.html_srcset_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

type
  TImageCandidate = record
    { as it is written. Empty if there is none }
    Url: UnicodeString;
    { how many of its pixels are one of CSS }
    Density: Single;
    { in pixels, if srcset says so, or -1 }
    ResourceWidth: LongInt;
    { does it come from src? }
    IsSrc: Boolean;
    class function None: TImageCandidate; static;
  end;

{ of srcset="...". SourceSize: how wide the picture will be. DevicePixelRatio: pixels of the screen for one of CSS }
function BestFitSourceForSrcset(const DevicePixelRatio, SourceSize: Single; const Srcset: UnicodeString):
  TImageCandidate;
{ of src="..." and srcset="...". HasSrcset: is there such an attribute at all? }
function BestFitSourceForImageAttributes(const DevicePixelRatio, SourceSize: Single; const Src, Srcset: UnicodeString;
  HasSrcset: Boolean): TImageCandidate;

implementation

uses Math, blink.string_functions, blink.html_parser_idioms;

type
  TImageCandidates = array of TImageCandidate;

const
  kNotGiven = -1;

class function TImageCandidate.None: TImageCandidate;
begin
  Result.Url := '';
  Result.Density := 1;
  Result.ResourceWidth := kNotGiven;
  Result.IsSrc := False;
end;

{ the whole text is the number, which has no + and no dot at an end }
function ReadDensity(const Text: UnicodeString; out Value: Single): Boolean;
const
  kNone = -1e300;
var
  I: SizeInt;
  Number: Double;
begin
  Value := kNotGiven;
  if (Text = '') or not (IsAsciiDigit(Text[1]) or (Text[1] = '-') or (Text[1] = '.')) then
    Exit(False);
  for I := 1 to Length(Text) do
    if not (IsAsciiDigit(Text[I]) or (Text[I] = '-') or (Text[I] = '+') or (Text[I] = '.') or (Text[I] = 'e') or
      (Text[I] = 'E')) or (Text[I] = '.') and ((I = Length(Text)) or not IsAsciiDigit(Text[I + 1])) then
      Exit(False);
  if not IsAsciiDigit(Text[Length(Text)]) then
    Exit(False);
  Number := ParseHTMLFloatingPointNumber(Text, kNone);
  Result := Number <> kNone;
  if Result then
    Value := EnsureRange(Number, -MaxSingle, MaxSingle);
end;

{ whole, and more than 0 }
function ReadSize(const Text: UnicodeString; out Value: LongInt): Boolean;
var
  I: SizeInt;
begin
  Value := kNotGiven;
  for I := 1 to Length(Text) do
    if not IsAsciiDigit(Text[I]) then
      Exit(False);
  Result := ParseHTMLInteger(Text, Value) and (Value > 0);
end;

{ of srcset }
procedure ReadCandidates(const Text: UnicodeString; var Candidates: TImageCandidates);
var
  At: SizeInt;
  Descriptors: array of UnicodeString;

  { up to the comma, but one in parentheses does not count }
  procedure ReadDescriptors;
  var
    Descriptor: UnicodeString;
    IsInside: Boolean;

    procedure Take;
    begin
      if Descriptor <> '' then
        Insert(Descriptor, Descriptors, Length(Descriptors));
      Descriptor := '';
    end;

  begin
    Descriptors := nil;
    Descriptor := '';
    IsInside := False;
    while At <= Length(Text) do
    begin
      if IsInside then
      begin
        Descriptor := Descriptor + Text[At];
        IsInside := Text[At] <> ')';
      end
      else if Text[At] = ',' then
      begin
        Take;
        Inc(At);
        Exit;
      end
      else if IsHTMLSpace(Text[At]) then
        Take
      else
      begin
        IsInside := Text[At] = '(';
        Descriptor := Descriptor + Text[At];
      end;
      Inc(At);
    end;
    Take;
  end;

  function ApplyDescriptors(var Candidate: TImageCandidate): Boolean;
  var
    I: SizeInt;
    Height: LongInt;
    Value: UnicodeString;
  begin
    Result := False;
    Height := kNotGiven;
    for I := 0 to High(Descriptors) do
    begin
      Value := Copy(Descriptors[I], 1, Length(Descriptors[I]) - 1);
      { and not two that say the same }
      case Descriptors[I][Length(Descriptors[I])] of
        { The picture is so many pixels wide, as in 640w. }
        'w':
          if (Candidate.Density >= 0) or (Candidate.ResourceWidth >= 0) or
            not ReadSize(Value, Candidate.ResourceWidth) then
            Exit;
        { So many high. This is allowed only together with a width, and does nothing. }
        'h':
          if (Candidate.Density >= 0) or (Height >= 0) or not ReadSize(Value, Height) then
            Exit;
        { For a screen with so many pixels to one of CSS, as in 2x. }
        'x':
          if (Candidate.Density >= 0) or (Height >= 0) or (Candidate.ResourceWidth >= 0) or
            not ReadDensity(Value, Candidate.Density) or (Candidate.Density < 0) then
            Exit;
        else
          Exit;
      end;
    end;
    Result := (Height < 0) or (Candidate.ResourceWidth >= 0);
  end;

var
  First, Last: SizeInt;
  Candidate: TImageCandidate;
begin
  At := 1;
  while True do
  begin
    while (At <= Length(Text)) and (IsHTMLSpace(Text[At]) or (Text[At] = ',')) do
      Inc(At);
    if At > Length(Text) then
      Exit;
    { First comes an address, up to a space, and then what is said about it. }
    First := At;
    while (At <= Length(Text)) and not IsHTMLSpace(Text[At]) do
      Inc(At);
    Last := At - 1;
    Candidate := TImageCandidate.None;
    Candidate.Density := kNotGiven;
    if Text[Last] = ',' then
      while Text[Last] = ',' do
        Dec(Last)
    else
    begin
      ReadDescriptors;
      if not ApplyDescriptors(Candidate) then
        Continue;
    end;
    Candidate.Url := Copy(Text, First, Last - First + 1);
    Insert(Candidate, Candidates, Length(Candidates));
  end;
end;

{ The first one that is dense enough for the screen, or else the densest there is. A width divided by the size that the
  picture will have on the page is a density too. }
function PickBest(const DevicePixelRatio, SourceSize: Single; Candidates: TImageCandidates): TImageCandidate;
var
  HasWidths: Boolean;
  Chosen: TImageCandidates;
  I, J: SizeInt;
  Before: Single;
begin
  if Candidates = nil then
    Exit(TImageCandidate.None);
  HasWidths := False;
  for I := 0 to High(Candidates) do
    if Candidates[I].ResourceWidth > 0 then
    begin
      if SourceSize = 0 then
        Candidates[I].Density := Infinity
      else
        Candidates[I].Density := Candidates[I].ResourceWidth / SourceSize;
      HasWidths := True;
    end
    else if Candidates[I].Density < 0 then
      Candidates[I].Density := 1;
  { those that are as dense stay in their order }
  for I := 1 to High(Candidates) do
  begin
    Result := Candidates[I];
    J := I;
    while (J > 0) and (Result.Density < Candidates[J - 1].Density) do
    begin
      Candidates[J] := Candidates[J - 1];
      Dec(J);
    end;
    Candidates[J] := Result;
  end;
  Chosen := nil;
  Before := -1;
  for I := 0 to High(Candidates) do
  begin
    { with widths src is only for those that know nothing of srcset }
    if (Candidates[I].Density <> Before) and not (HasWidths and Candidates[I].IsSrc) then
      Insert(Candidates[I], Chosen, Length(Chosen));
    Before := Candidates[I].Density;
  end;
  I := 0;
  while (I < High(Chosen)) and (Chosen[I].Density < DevicePixelRatio) do
    Inc(I);
  Result := Chosen[I];
end;

{ For a <source> in a <picture>. }
function BestFitSourceForSrcset(const DevicePixelRatio, SourceSize: Single; const Srcset: UnicodeString):
  TImageCandidate;
var
  Candidates: TImageCandidates;
begin
  Candidates := nil;
  ReadCandidates(Srcset, Candidates);
  Result := PickBest(DevicePixelRatio, SourceSize, Candidates);
end;

{ For an <img>, whose src counts as one with 1x. }
function BestFitSourceForImageAttributes(const DevicePixelRatio, SourceSize: Single; const Src, Srcset: UnicodeString;
  HasSrcset: Boolean): TImageCandidate;
var
  Candidates: TImageCandidates;
  OfSrc: TImageCandidate;
begin
  OfSrc := TImageCandidate.None;
  OfSrc.Url := Src;
  OfSrc.IsSrc := True;
  if not HasSrcset then
    Exit(OfSrc);
  Candidates := nil;
  ReadCandidates(Srcset, Candidates);
  if Src <> '' then
    Insert(OfSrc, Candidates, Length(Candidates));
  Result := PickBest(DevicePixelRatio, SourceSize, Candidates);
end;

end.
