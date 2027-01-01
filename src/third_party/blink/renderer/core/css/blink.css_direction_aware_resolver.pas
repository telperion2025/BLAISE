{ blink.css_direction_aware_resolver - margin-inline-start is margin-left or
  another, as the lines go. This says which. After Chromium 150's
  third_party/blink/renderer/core/css/properties/css_direction_aware_resolver.*.
  Copyright 2017 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Chromium has a list for each kind of property. Here the list is made from
    what blink.css_property_names says of each. }
unit blink.css_direction_aware_resolver;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_property_names;

{ is it another property's name, for some direction of the lines? }
function IsSurrogate(ID: TCSSPropertyID): Boolean;
{ the property that is meant; ID itself if it is no surrogate }
function ResolveSurrogateProperty(ID: TCSSPropertyID; WritingMode, Direction: TCSSValueID): TCSSPropertyID;

implementation

type
  Side = TLogicalPropertySide;

var
  { kInvalid if there is none }
  Physical: array[TLogicalPropertyGroup, TLogicalPropertySide] of TCSSPropertyID;

{ Does it name a side of the screen, and not one that depends on the direction of the text? }
function IsPhysical(Value: Side): Boolean;
begin
  Result := Value in [Side.kBottom, Side.kBottomLeft, Side.kBottomRight, Side.kHorizontal, Side.kLeft, Side.kRight,
    Side.kTop, Side.kTopLeft, Side.kTopRight, Side.kVertical];
end;

{ Does the property stand for another one, as margin-inline-start does for margin-left? }
function IsSurrogate(ID: TCSSPropertyID): Boolean;
var Data: PCSSPropertyData;
begin
  Data := PropertyData(ID);
  Result := (TCSSPropertyFlag.kSurrogate in Data.Flags) or
    (Data.Group <> TLogicalPropertyGroup.kNone) and not IsPhysical(Data.Side) and not IsShorthand(ID);
end;

{ where the first line is }
function BlockStart(WritingMode: TCSSValueID): Side;
begin
  case WritingMode of
    TCSSValueID.kVerticalRl, TCSSValueID.kSidewaysRl: Result := Side.kRight;
    TCSSValueID.kVerticalLr, TCSSValueID.kSidewaysLr: Result := Side.kLeft;
    else Result := Side.kTop;
  end;
end;

{ where lines begin }
function InlineStart(WritingMode, Direction: TCSSValueID): Side;
var IsRtl: Boolean;
begin
  IsRtl := Direction = TCSSValueID.kRtl;
  case WritingMode of
    TCSSValueID.kVerticalRl, TCSSValueID.kSidewaysRl, TCSSValueID.kVerticalLr:
      if IsRtl then Result := Side.kBottom else Result := Side.kTop;
    TCSSValueID.kSidewaysLr:
      if IsRtl then Result := Side.kTop else Result := Side.kBottom;
    else
      if IsRtl then Result := Side.kRight else Result := Side.kLeft;
  end;
end;

function Opposite(Value: Side): Side;
begin
  case Value of
    Side.kTop: Result := Side.kBottom;
    Side.kBottom: Result := Side.kTop;
    Side.kLeft: Result := Side.kRight;
    else Result := Side.kLeft;
  end;
end;

{ The one between two sides. }
function Corner(A, B: Side): Side;
begin
  if (A = Side.kTop) or (B = Side.kTop) then
    if (A = Side.kLeft) or (B = Side.kLeft) then Result := Side.kTopLeft else Result := Side.kTopRight
  else if (A = Side.kLeft) or (B = Side.kLeft) then Result := Side.kBottomLeft
  else Result := Side.kBottomRight;
end;

{ Which side of the screen it is with this writing mode and direction. }
function PhysicalSide(Value: Side; WritingMode, Direction: TCSSValueID): Side;
var
  Block, Line: Side;
  IsHorizontal: Boolean;
begin
  Block := BlockStart(WritingMode);
  Line := InlineStart(WritingMode, Direction);
  IsHorizontal := Block = Side.kTop;
  case Value of
    Side.kBlock: if IsHorizontal then Result := Side.kVertical else Result := Side.kHorizontal;
    Side.kInline: if IsHorizontal then Result := Side.kHorizontal else Result := Side.kVertical;
    Side.kBlockStart: Result := Block;
    Side.kBlockEnd: Result := Opposite(Block);
    Side.kInlineStart: Result := Line;
    Side.kInlineEnd: Result := Opposite(Line);
    Side.kStartStart: Result := Corner(Block, Line);
    Side.kStartEnd: Result := Corner(Block, Opposite(Line));
    Side.kEndStart: Result := Corner(Opposite(Block), Line);
    Side.kEndEnd: Result := Corner(Opposite(Block), Opposite(Line));
    else Result := Value;
  end;
end;

{ The property that is really set. }
function ResolveSurrogateProperty(ID: TCSSPropertyID; WritingMode, Direction: TCSSValueID): TCSSPropertyID;
var Data: PCSSPropertyData;
begin
  Data := PropertyData(ID);
  if TCSSPropertyFlag.kSurrogate in Data.Flags then Exit(Data.Other);
  if (Data.Group = TLogicalPropertyGroup.kNone) or IsPhysical(Data.Side) or IsShorthand(ID) then Exit(ID);
  Result := Physical[Data.Group, PhysicalSide(Data.Side, WritingMode, Direction)];
  Assert(Result <> TCSSPropertyID.kInvalid);
end;

{ Done once at the start, from the list of all properties. }
procedure FillTable;
var
  ID: TCSSPropertyID;
  Data: PCSSPropertyData;
begin
  for ID := kFirstCSSProperty to kLastLonghand do
  begin
    Data := PropertyData(ID);
    if (Data.Group <> TLogicalPropertyGroup.kNone) and IsPhysical(Data.Side) and
      not (TCSSPropertyFlag.kVisited in Data.Flags) then
      Physical[Data.Group, Data.Side] := ID;
  end;
  { the list does not say of these to which group they belong }
  Physical[TLogicalPropertyGroup.kContainIntrinsicSize, Side.kHorizontal] := TCSSPropertyID.kContainIntrinsicWidth;
  Physical[TLogicalPropertyGroup.kContainIntrinsicSize, Side.kVertical] := TCSSPropertyID.kContainIntrinsicHeight;
end;

initialization
  FillTable;
end.
