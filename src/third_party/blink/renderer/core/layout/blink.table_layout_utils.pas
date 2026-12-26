{ blink.table_layout_utils - what tables and their cells have in common. After Chromium 150's
  third_party/blink/renderer/core/layout/table/table_layout_utils.*. Copyright 2020 The Chromium Authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.table_layout_utils;
{$mode delphi}{$H+}

interface

uses blink.layout_unit, blink.fragment_builder;

{ moves what is in a cell up or down. ContentBlockSize: how high it would be by itself }
procedure FinalizeTableCellLayout(Builder: TBoxFragmentBuilder; const ContentBlockSize: TLayoutUnit);

implementation

uses blink.block_layout_algorithm;

procedure FinalizeTableCellLayout(Builder: TBoxFragmentBuilder; const ContentBlockSize: TLayoutUnit);
var
  Alignment: TBlockContentAlignment;
  Free: TLayoutUnit;
  HasChildren: Boolean;
begin
  HasChildren := Builder.Children <> nil;
  Builder.IsHiddenForPaint := Builder.Space.IsHiddenForPaint or
    (Builder.Space.HideTableCellIfEmpty and not HasChildren);
  Builder.HasCollapsedBorders := Builder.Space.IsTableCellWithCollapsedBorders;
  Builder.IsTablePart := True;
  Builder.TableCellColumnIndex := Builder.Space.TableCellColumnIndex;

  Alignment := ComputeContentAlignment(Builder.Style, True);
  Free := Builder.Size.BlockSize - ContentBlockSize;
  if Alignment in [TBlockContentAlignment.kSafeCenter, TBlockContentAlignment.kSafeEnd] then
    Free := Free.ClampNegativeToZero;
  case Alignment of
    TBlockContentAlignment.kBaseline:
      begin
        if not Builder.FirstBaseline.HasValue or Builder.Box.ShouldApplyLayoutContainment then
          Builder.SetBaselines(ContentBlockSize - Builder.BorderPadding.BlockEnd);
        if HasChildren and Builder.Space.TableCellAlignmentBaseline.HasValue then
          Builder.MoveChildrenInDirection(Builder.Space.TableCellAlignmentBaseline.Value -
            Builder.FirstBaseline.Value, True);
      end;
    TBlockContentAlignment.kSafeCenter, TBlockContentAlignment.kUnsafeCenter:
      Builder.MoveChildrenInDirection(Free / 2, True);
    TBlockContentAlignment.kSafeEnd, TBlockContentAlignment.kUnsafeEnd: Builder.MoveChildrenInDirection(Free, True);
  end;
end;

end.
