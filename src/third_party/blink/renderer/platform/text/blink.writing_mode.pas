{ blink.writing_mode - which way lines run and which way they follow each other,
  and what start, end, over and under then are. After Chromium 150's
  third_party/blink/renderer/platform/text/writing_mode.h and
  writing_direction_mode.*, and platform/geometry/physical_direction.h and
  logical_direction.h. Copyright 2013-2024 The Chromium Authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.writing_mode;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses blink.text_direction;

type
  TWritingMode = (kHorizontalTb, kVerticalRl, kVerticalLr, kSidewaysRl, kSidewaysLr);

  TPhysicalDirection = (kUp, kRight, kDown, kLeft);
  TLogicalDirection = (kInlineStart, kInlineEnd, kBlockStart, kBlockEnd);

  TWritingDirectionMode = record
    WritingMode: TWritingMode;
    Direction: TTextDirection;
    class function Create(AWritingMode: TWritingMode; ADirection: TTextDirection): TWritingDirectionMode; static;
      inline;
    function IsLtr: Boolean; inline;
    function IsRtl: Boolean; inline;
    function IsHorizontal: Boolean; inline;
    function IsHorizontalLtr: Boolean; inline;
    { the first block is on the right }
    function IsFlippedBlocks: Boolean; inline;
    { a line begins on the right or at the bottom }
    function IsFlippedInlines: Boolean; inline;
    { the upper side of letters is not where blocks begin }
    function IsFlippedLines: Boolean; inline;
    function IsFlippedX: Boolean;
    function IsFlippedY: Boolean;
    function InlineStart: TPhysicalDirection;
    function InlineEnd: TPhysicalDirection;
    function BlockStart: TPhysicalDirection;
    function BlockEnd: TPhysicalDirection;
    function LineOver: TPhysicalDirection;
    function LineUnder: TPhysicalDirection;
    function Top: TLogicalDirection;
    function Right: TLogicalDirection;
    function Bottom: TLogicalDirection;
    function Left: TLogicalDirection;
    class operator Equal(const A, B: TWritingDirectionMode): Boolean; inline;
    class operator NotEqual(const A, B: TWritingDirectionMode): Boolean; inline;
  end;

function IsHorizontalWritingMode(Mode: TWritingMode): Boolean; inline;
function IsVerticalWritingMode(Mode: TWritingMode): Boolean; inline;
function IsFlippedBlocksWritingMode(Mode: TWritingMode): Boolean; inline;
function IsFlippedLinesWritingMode(Mode: TWritingMode): Boolean; inline;
{ with the upper side of letters where blocks begin }
function ToLineWritingMode(Mode: TWritingMode): TWritingMode; inline;
function IsParallelWritingMode(A, B: TWritingMode): Boolean; inline;
{ letters are not turned against the line }
function IsHorizontalTypographicMode(Mode: TWritingMode): Boolean; inline;

implementation

function IsHorizontalWritingMode(Mode: TWritingMode): Boolean;
begin
  Result := Mode = TWritingMode.kHorizontalTb;
end;

function IsVerticalWritingMode(Mode: TWritingMode): Boolean;
begin
  Result := Mode in [TWritingMode.kVerticalLr, TWritingMode.kVerticalRl];
end;

function IsFlippedBlocksWritingMode(Mode: TWritingMode): Boolean;
begin
  Result := Mode in [TWritingMode.kVerticalRl, TWritingMode.kSidewaysRl];
end;

function IsFlippedLinesWritingMode(Mode: TWritingMode): Boolean;
begin
  Result := Mode = TWritingMode.kVerticalLr;
end;

function ToLineWritingMode(Mode: TWritingMode): TWritingMode;
begin
  if IsFlippedLinesWritingMode(Mode) then Result := TWritingMode.kVerticalRl else Result := Mode;
end;

function IsParallelWritingMode(A, B: TWritingMode): Boolean;
begin
  Result := (A = TWritingMode.kHorizontalTb) = (B = TWritingMode.kHorizontalTb);
end;

function IsHorizontalTypographicMode(Mode: TWritingMode): Boolean;
begin
  Result := Mode in [TWritingMode.kHorizontalTb, TWritingMode.kSidewaysLr, TWritingMode.kSidewaysRl];
end;

{ --- TWritingDirectionMode --- }

type
  TPhysicalDirectionMap = array[TWritingMode] of TPhysicalDirection;
  TLogicalDirectionMap = array[TWritingMode] of TLogicalDirection;

const
  kInlineStartMap: TPhysicalDirectionMap = (TPhysicalDirection.kLeft, TPhysicalDirection.kUp, TPhysicalDirection.kUp,
    TPhysicalDirection.kUp, TPhysicalDirection.kDown);
  kInlineEndMap: TPhysicalDirectionMap = (TPhysicalDirection.kRight, TPhysicalDirection.kDown,
    TPhysicalDirection.kDown, TPhysicalDirection.kDown, TPhysicalDirection.kUp);
  kBlockStartMap: TPhysicalDirectionMap = (TPhysicalDirection.kUp, TPhysicalDirection.kRight,
    TPhysicalDirection.kLeft, TPhysicalDirection.kRight, TPhysicalDirection.kLeft);
  kBlockEndMap: TPhysicalDirectionMap = (TPhysicalDirection.kDown, TPhysicalDirection.kLeft,
    TPhysicalDirection.kRight, TPhysicalDirection.kLeft, TPhysicalDirection.kRight);
  kLineOverMap: TPhysicalDirectionMap = (TPhysicalDirection.kUp, TPhysicalDirection.kRight,
    TPhysicalDirection.kRight, TPhysicalDirection.kRight, TPhysicalDirection.kLeft);
  kLineUnderMap: TPhysicalDirectionMap = (TPhysicalDirection.kDown, TPhysicalDirection.kLeft,
    TPhysicalDirection.kLeft, TPhysicalDirection.kLeft, TPhysicalDirection.kRight);
  kTopMap: TLogicalDirectionMap = (TLogicalDirection.kBlockStart, TLogicalDirection.kInlineStart,
    TLogicalDirection.kInlineStart, TLogicalDirection.kInlineStart, TLogicalDirection.kInlineEnd);
  kRightMap: TLogicalDirectionMap = (TLogicalDirection.kInlineEnd, TLogicalDirection.kBlockStart,
    TLogicalDirection.kBlockEnd, TLogicalDirection.kBlockStart, TLogicalDirection.kBlockEnd);
  kBottomMap: TLogicalDirectionMap = (TLogicalDirection.kBlockEnd, TLogicalDirection.kInlineEnd,
    TLogicalDirection.kInlineEnd, TLogicalDirection.kInlineEnd, TLogicalDirection.kInlineStart);
  kLeftMap: TLogicalDirectionMap = (TLogicalDirection.kInlineStart, TLogicalDirection.kBlockEnd,
    TLogicalDirection.kBlockStart, TLogicalDirection.kBlockEnd, TLogicalDirection.kBlockStart);

class function TWritingDirectionMode.Create(AWritingMode: TWritingMode;
  ADirection: TTextDirection): TWritingDirectionMode;
begin
  Result.WritingMode := AWritingMode;
  Result.Direction := ADirection;
end;

function TWritingDirectionMode.IsLtr: Boolean;
begin
  Result := Direction = TTextDirection.kLtr;
end;

function TWritingDirectionMode.IsRtl: Boolean;
begin
  Result := Direction = TTextDirection.kRtl;
end;

function TWritingDirectionMode.IsHorizontal: Boolean;
begin
  Result := WritingMode = TWritingMode.kHorizontalTb;
end;

function TWritingDirectionMode.IsHorizontalLtr: Boolean;
begin
  Result := IsHorizontal and IsLtr;
end;

function TWritingDirectionMode.IsFlippedBlocks: Boolean;
begin
  Result := IsFlippedBlocksWritingMode(WritingMode);
end;

function TWritingDirectionMode.IsFlippedInlines: Boolean;
begin
  Result := IsRtl xor (WritingMode = TWritingMode.kSidewaysLr);
end;

function TWritingDirectionMode.IsFlippedLines: Boolean;
begin
  Result := IsFlippedLinesWritingMode(WritingMode);
end;

function TWritingDirectionMode.IsFlippedX: Boolean;
begin
  if IsHorizontal then Result := IsRtl else Result := IsFlippedBlocks;
end;

function TWritingDirectionMode.IsFlippedY: Boolean;
begin
  Result := not IsHorizontal and IsFlippedInlines;
end;

function TWritingDirectionMode.InlineStart: TPhysicalDirection;
begin
  if IsLtr then Result := kInlineStartMap[WritingMode] else Result := kInlineEndMap[WritingMode];
end;

function TWritingDirectionMode.InlineEnd: TPhysicalDirection;
begin
  if IsLtr then Result := kInlineEndMap[WritingMode] else Result := kInlineStartMap[WritingMode];
end;

function TWritingDirectionMode.BlockStart: TPhysicalDirection;
begin
  Result := kBlockStartMap[WritingMode];
end;

function TWritingDirectionMode.BlockEnd: TPhysicalDirection;
begin
  Result := kBlockEndMap[WritingMode];
end;

function TWritingDirectionMode.LineOver: TPhysicalDirection;
begin
  Result := kLineOverMap[WritingMode];
end;

function TWritingDirectionMode.LineUnder: TPhysicalDirection;
begin
  Result := kLineUnderMap[WritingMode];
end;

function TWritingDirectionMode.Top: TLogicalDirection;
begin
  if IsLtr or IsHorizontal then Result := kTopMap[WritingMode] else Result := kBottomMap[WritingMode];
end;

function TWritingDirectionMode.Right: TLogicalDirection;
begin
  if IsLtr or not IsHorizontal then Result := kRightMap[WritingMode] else Result := kLeftMap[WritingMode];
end;

function TWritingDirectionMode.Bottom: TLogicalDirection;
begin
  if IsLtr or IsHorizontal then Result := kBottomMap[WritingMode] else Result := kTopMap[WritingMode];
end;

function TWritingDirectionMode.Left: TLogicalDirection;
begin
  if IsLtr or not IsHorizontal then Result := kLeftMap[WritingMode] else Result := kRightMap[WritingMode];
end;

class operator TWritingDirectionMode.Equal(const A, B: TWritingDirectionMode): Boolean;
begin
  Result := (A.WritingMode = B.WritingMode) and (A.Direction = B.Direction);
end;

class operator TWritingDirectionMode.NotEqual(const A, B: TWritingDirectionMode): Boolean;
begin
  Result := not (A = B);
end;

end.
