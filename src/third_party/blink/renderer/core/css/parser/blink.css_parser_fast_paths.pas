{ blink.css_parser_fast_paths - which words the properties take that take
  nothing else. After Chromium 150's
  third_party/blink/renderer/core/css/parser/css_parser_fast_paths.h and .cc.
  Copyright 2014 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Only what must be right is here. Nothing yet reads simple values faster
    than others.
  - The words of experiments are left out. }
unit blink.css_parser_fast_paths;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_property_names, blink.css_parser_mode;

{ does it take one word, and is that all? }
function IsHandledByKeywordFastPath(Prop: TCSSPropertyID): Boolean;
{ for those, and for some others with words of their own }
function IsValidKeywordPropertyAndValue(Prop: TCSSPropertyID; Value: TCSSValueID; Mode: TCSSParserMode): Boolean;
function IsBorderStyleValue(ID: TCSSValueID): Boolean;
function IsValidSystemFont(ID: TCSSValueID): Boolean;

implementation

function IsBorderStyleValue(ID: TCSSValueID): Boolean;
begin
  Result := (ID >= TCSSValueID.kNone) and (ID <= TCSSValueID.kDouble);
end;

function IsValidSystemFont(ID: TCSSValueID): Boolean;
begin
  Result := (ID >= TCSSValueID.kCaption) and (ID <= TCSSValueID.kStatusBar);
end;

{ The properties whose value is always one word out of a list. They need no routine of their own: the list below is all.
  }
function IsHandledByKeywordFastPath(Prop: TCSSPropertyID): Boolean;
begin
  case Prop of
    TCSSPropertyID.kDirection, TCSSPropertyID.kFontKerning, TCSSPropertyID.kFontOpticalSizing,
    TCSSPropertyID.kFontSynthesisWeight, TCSSPropertyID.kFontSynthesisStyle, TCSSPropertyID.kFontSynthesisSmallCaps,
    TCSSPropertyID.kFontVariantEmoji, TCSSPropertyID.kFontVariantPosition, TCSSPropertyID.kWebkitFontSmoothing,
    TCSSPropertyID.kForcedColorAdjust, TCSSPropertyID.kFieldSizing, TCSSPropertyID.kTextOrientation,
    TCSSPropertyID.kWritingMode, TCSSPropertyID.kTextRendering, TCSSPropertyID.kAlignmentBaseline,
    TCSSPropertyID.kBackfaceVisibility, TCSSPropertyID.kBaselineSource, TCSSPropertyID.kBorderBottomStyle,
    TCSSPropertyID.kBorderCollapse, TCSSPropertyID.kBorderLeftStyle, TCSSPropertyID.kBorderRightStyle,
    TCSSPropertyID.kBorderTopStyle, TCSSPropertyID.kBoxDecorationBreak, TCSSPropertyID.kBoxSizing,
    TCSSPropertyID.kBreakAfter, TCSSPropertyID.kBreakBefore, TCSSPropertyID.kBreakInside,
    TCSSPropertyID.kBufferedRendering, TCSSPropertyID.kCaptionSide, TCSSPropertyID.kCaretAnimation,
    TCSSPropertyID.kCaretShape, TCSSPropertyID.kClear, TCSSPropertyID.kClipRule, TCSSPropertyID.kColorInterpolation,
    TCSSPropertyID.kColorInterpolationFilters, TCSSPropertyID.kColorRendering, TCSSPropertyID.kColumnFill,
    TCSSPropertyID.kDominantBaseline, TCSSPropertyID.kEmptyCells, TCSSPropertyID.kFillRule,
    TCSSPropertyID.kFlexDirection, TCSSPropertyID.kFloat, TCSSPropertyID.kFrameSizing, TCSSPropertyID.kGridLanesPack,
    TCSSPropertyID.kHyphens, TCSSPropertyID.kImageAnimation, TCSSPropertyID.kImageRendering,
    TCSSPropertyID.kInteractivity, TCSSPropertyID.kInterpolateSize, TCSSPropertyID.kIsolation,
    TCSSPropertyID.kListStylePosition, TCSSPropertyID.kMaskType, TCSSPropertyID.kMathShift, TCSSPropertyID.kMathStyle,
    TCSSPropertyID.kMixBlendMode, TCSSPropertyID.kObjectFit, TCSSPropertyID.kOriginTrialTestProperty,
    TCSSPropertyID.kOutlineStyle, TCSSPropertyID.kOverflowAnchor, TCSSPropertyID.kOverflowWrap,
    TCSSPropertyID.kOverflowInline, TCSSPropertyID.kOverflowBlock, TCSSPropertyID.kOverflowX,
    TCSSPropertyID.kOverflowY, TCSSPropertyID.kInternalOverscrollArea, TCSSPropertyID.kOverscrollBehaviorInline,
    TCSSPropertyID.kOverscrollBehaviorBlock, TCSSPropertyID.kOverscrollBehaviorX, TCSSPropertyID.kOverscrollBehaviorY,
    TCSSPropertyID.kInternalOverscrollPosition, TCSSPropertyID.kPageMarginSafety, TCSSPropertyID.kPageOrientation,
    TCSSPropertyID.kPointerEvents, TCSSPropertyID.kPosition, TCSSPropertyID.kPositionTryOrder,
    TCSSPropertyID.kPrintColorAdjust, TCSSPropertyID.kContentVisibility, TCSSPropertyID.kReadingFlow,
    TCSSPropertyID.kResize, TCSSPropertyID.kScrollAxisLock, TCSSPropertyID.kScrollTargetGroup,
    TCSSPropertyID.kScrollbarWidth, TCSSPropertyID.kScrollBehavior, TCSSPropertyID.kScrollInitialTarget,
    TCSSPropertyID.kScrollSnapStop, TCSSPropertyID.kShapeRendering, TCSSPropertyID.kSpeak,
    TCSSPropertyID.kStrokeLinecap, TCSSPropertyID.kStrokeLinejoin, TCSSPropertyID.kTableLayout,
    TCSSPropertyID.kTextAlign, TCSSPropertyID.kTextAlignLast, TCSSPropertyID.kTextAnchor,
    TCSSPropertyID.kTextAutospace, TCSSPropertyID.kTextBoxTrim, TCSSPropertyID.kTextCombineUpright,
    TCSSPropertyID.kTextDecorationSkipInk, TCSSPropertyID.kTextDecorationStyle, TCSSPropertyID.kTextSpacingTrim,
    TCSSPropertyID.kOverlay, TCSSPropertyID.kTransformBox, TCSSPropertyID.kTransformStyle,
    TCSSPropertyID.kUnicodeBidi, TCSSPropertyID.kVectorEffect, TCSSPropertyID.kViewTransitionScope,
    TCSSPropertyID.kVisibility, TCSSPropertyID.kAppRegion, TCSSPropertyID.kWebkitBoxAlign,
    TCSSPropertyID.kWebkitBoxDirection, TCSSPropertyID.kWebkitBoxOrient, TCSSPropertyID.kWebkitBoxPack,
    TCSSPropertyID.kRuleOverlap, TCSSPropertyID.kColumnRuleBreak, TCSSPropertyID.kRowRuleBreak,
    TCSSPropertyID.kColumnRuleVisibilityItems, TCSSPropertyID.kRowRuleVisibilityItems, TCSSPropertyID.kColumnSpan,
    TCSSPropertyID.kColumnWrap, TCSSPropertyID.kLineBreak, TCSSPropertyID.kContinue, TCSSPropertyID.kBlockEllipsis,
    TCSSPropertyID.kWebkitRtlOrdering, TCSSPropertyID.kRubyAlign, TCSSPropertyID.kWebkitTextSecurity,
    TCSSPropertyID.kWebkitUserDrag, TCSSPropertyID.kWebkitUserModify, TCSSPropertyID.kUserSelect,
    TCSSPropertyID.kWhiteSpaceCollapse, TCSSPropertyID.kTextWrapMode, TCSSPropertyID.kTextWrapStyle,
    TCSSPropertyID.kWordBreak, TCSSPropertyID.kBorderInlineStartStyle, TCSSPropertyID.kBorderInlineEndStyle,
    TCSSPropertyID.kBorderBlockStartStyle, TCSSPropertyID.kBorderBlockEndStyle,
    { old names that know other words }
    TCSSPropertyID.kWebkitTextOrientation, TCSSPropertyID.kWebkitBoxDecorationBreak, TCSSPropertyID.kWebkitLineBreak,
    TCSSPropertyID.kWebkitRubyPosition, TCSSPropertyID.kWebkitTextCombine, TCSSPropertyID.kWebkitWritingMode:
      Result := True;
    else Result := False;
  end;
end;

{ May this property have this word as its value? }
function IsValidKeywordPropertyAndValue(Prop: TCSSPropertyID; Value: TCSSValueID; Mode: TCSSParserMode): Boolean;
begin
  Result := False;
  if (Value = TCSSValueID.kInvalid) or not IsValueAllowedInMode(Value, Mode) then Exit;
  case Prop of
    TCSSPropertyID.kAlignmentBaseline:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kBaseline, TCSSValueID.kMiddle, TCSSValueID.kAlphabetic,
        TCSSValueID.kBeforeEdge..TCSSValueID.kMathematical: Exit(True);
      end;
    TCSSPropertyID.kBaselineSource:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kFirst, TCSSValueID.kLast: Exit(True);
      end;
    TCSSPropertyID.kBorderCollapse:
      case Value of
        TCSSValueID.kCollapse, TCSSValueID.kSeparate: Exit(True);
      end;
    TCSSPropertyID.kBorderTopStyle, TCSSPropertyID.kBorderRightStyle, TCSSPropertyID.kBorderBottomStyle,
    TCSSPropertyID.kBorderLeftStyle, TCSSPropertyID.kBorderBlockEndStyle, TCSSPropertyID.kBorderBlockStartStyle,
    TCSSPropertyID.kBorderInlineEndStyle, TCSSPropertyID.kBorderInlineStartStyle, TCSSPropertyID.kColumnRuleStyle,
    TCSSPropertyID.kRowRuleStyle:
      case Value of
        TCSSValueID.kNone..TCSSValueID.kDouble: Exit(True);
      end;
    TCSSPropertyID.kBoxSizing:
      case Value of
        TCSSValueID.kBorderBox, TCSSValueID.kContentBox: Exit(True);
      end;
    TCSSPropertyID.kBufferedRendering:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kDynamic, TCSSValueID.kStatic: Exit(True);
      end;
    TCSSPropertyID.kCaptionSide:
      case Value of
        TCSSValueID.kTop, TCSSValueID.kBottom: Exit(True);
      end;
    TCSSPropertyID.kCaretAnimation:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kManual: Exit(True);
      end;
    TCSSPropertyID.kCaretShape:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kBlock, TCSSValueID.kBar, TCSSValueID.kUnderscore: Exit(True);
      end;
    TCSSPropertyID.kClear:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kLeft, TCSSValueID.kRight, TCSSValueID.kBoth, TCSSValueID.kInlineStart,
        TCSSValueID.kInlineEnd: Exit(True);
      end;
    TCSSPropertyID.kClipRule, TCSSPropertyID.kFillRule:
      case Value of
        TCSSValueID.kNonzero, TCSSValueID.kEvenodd: Exit(True);
      end;
    TCSSPropertyID.kColorInterpolation, TCSSPropertyID.kColorInterpolationFilters:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kSRGB, TCSSValueID.kLinearrgb: Exit(True);
      end;
    TCSSPropertyID.kColorRendering:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kOptimizespeed, TCSSValueID.kOptimizequality: Exit(True);
      end;
    TCSSPropertyID.kColumnRuleBreak, TCSSPropertyID.kRowRuleBreak:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kNormal, TCSSValueID.kIntersection: Exit(True);
      end;
    TCSSPropertyID.kColumnRuleVisibilityItems, TCSSPropertyID.kRowRuleVisibilityItems:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kAll, TCSSValueID.kAround, TCSSValueID.kBetween: Exit(True);
      end;
    TCSSPropertyID.kColumnSpan:
      case Value of
        TCSSValueID.kAll, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kContentVisibility:
      case Value of
        TCSSValueID.kVisible, TCSSValueID.kAuto, TCSSValueID.kHidden: Exit(True);
      end;
    TCSSPropertyID.kDirection:
      case Value of
        TCSSValueID.kLtr, TCSSValueID.kRtl: Exit(True);
      end;
    TCSSPropertyID.kDominantBaseline:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kMiddle, TCSSValueID.kAlphabetic, TCSSValueID.kUseScript..TCSSValueID.kResetSize,
        TCSSValueID.kCentral..TCSSValueID.kMathematical: Exit(True);
      end;
    TCSSPropertyID.kEmptyCells:
      case Value of
        TCSSValueID.kShow, TCSSValueID.kHide: Exit(True);
      end;
    TCSSPropertyID.kFloat:
      case Value of
        TCSSValueID.kLeft, TCSSValueID.kRight, TCSSValueID.kInlineStart, TCSSValueID.kInlineEnd, TCSSValueID.kNone:
        Exit(True);
      end;
    TCSSPropertyID.kForcedColorAdjust:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kAuto, TCSSValueID.kPreserveParentColor: Exit(True);
      end;
    TCSSPropertyID.kRuleOverlap:
      case Value of
        TCSSValueID.kRowOverColumn, TCSSValueID.kColumnOverRow: Exit(True);
      end;
    TCSSPropertyID.kGridLanesPack:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kDense: Exit(True);
      end;
    TCSSPropertyID.kImageAnimation:
      case Value of
        TCSSValueID.kRunning, TCSSValueID.kPaused, TCSSValueID.kNormal, TCSSValueID.kStopped: Exit(True);
      end;
    TCSSPropertyID.kImageRendering:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kWebkitOptimizeContrast, TCSSValueID.kPixelated, TCSSValueID.kCrispEdges:
        Exit(True);
      end;
    TCSSPropertyID.kInterpolateSize:
      case Value of
        TCSSValueID.kNumericOnly, TCSSValueID.kAllowKeywords: Exit(True);
      end;
    TCSSPropertyID.kIsolation:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kIsolate: Exit(True);
      end;
    TCSSPropertyID.kListStylePosition:
      case Value of
        TCSSValueID.kInside, TCSSValueID.kOutside: Exit(True);
      end;
    TCSSPropertyID.kMaskType:
      case Value of
        TCSSValueID.kLuminance, TCSSValueID.kAlpha: Exit(True);
      end;
    TCSSPropertyID.kMathShift:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kCompact: Exit(True);
      end;
    TCSSPropertyID.kMathStyle:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kCompact: Exit(True);
      end;
    TCSSPropertyID.kObjectFit:
      case Value of
        TCSSValueID.kFill, TCSSValueID.kContain, TCSSValueID.kCover, TCSSValueID.kNone, TCSSValueID.kScaleDown:
        Exit(True);
      end;
    TCSSPropertyID.kOutlineStyle:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone, TCSSValueID.kInset..TCSSValueID.kDouble: Exit(True);
      end;
    TCSSPropertyID.kOverflowAnchor:
      case Value of
        TCSSValueID.kVisible, TCSSValueID.kNone, TCSSValueID.kAuto: Exit(True);
      end;
    TCSSPropertyID.kOverflowWrap:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kBreakWord, TCSSValueID.kAnywhere: Exit(True);
      end;
    TCSSPropertyID.kOverflowBlock, TCSSPropertyID.kOverflowInline, TCSSPropertyID.kOverflowX,
    TCSSPropertyID.kOverflowY:
      case Value of
        TCSSValueID.kVisible, TCSSValueID.kHidden, TCSSValueID.kScroll, TCSSValueID.kAuto, TCSSValueID.kOverlay,
        TCSSValueID.kClip: Exit(True);
      end;
    TCSSPropertyID.kBreakAfter, TCSSPropertyID.kBreakBefore:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kAvoid, TCSSValueID.kAvoidPage, TCSSValueID.kPage, TCSSValueID.kLeft,
        TCSSValueID.kRight, TCSSValueID.kRecto, TCSSValueID.kVerso, TCSSValueID.kAvoidColumn, TCSSValueID.kColumn:
        Exit(True);
      end;
    TCSSPropertyID.kBreakInside:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kAvoid, TCSSValueID.kAvoidPage, TCSSValueID.kAvoidColumn: Exit(True);
      end;
    TCSSPropertyID.kPageMarginSafety:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kClamp, TCSSValueID.kAdd: Exit(True);
      end;
    TCSSPropertyID.kPageOrientation:
      case Value of
        TCSSValueID.kUpright, TCSSValueID.kRotateLeft, TCSSValueID.kRotateRight: Exit(True);
      end;
    TCSSPropertyID.kPointerEvents:
      case Value of
        TCSSValueID.kVisible, TCSSValueID.kNone, TCSSValueID.kAll, TCSSValueID.kAuto,
        TCSSValueID.kVisiblepainted..TCSSValueID.kBoundingBox: Exit(True);
      end;
    TCSSPropertyID.kPosition:
      case Value of
        TCSSValueID.kStatic, TCSSValueID.kRelative, TCSSValueID.kAbsolute, TCSSValueID.kFixed, TCSSValueID.kSticky:
        Exit(True);
      end;
    TCSSPropertyID.kPositionTryOrder:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kMostWidth, TCSSValueID.kMostHeight, TCSSValueID.kMostBlockSize,
        TCSSValueID.kMostInlineSize: Exit(True);
      end;
    TCSSPropertyID.kReadingFlow:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kFlexVisual, TCSSValueID.kFlexFlow, TCSSValueID.kGridRows,
        TCSSValueID.kGridColumns, TCSSValueID.kGridOrder, TCSSValueID.kSourceOrder: Exit(True);
      end;
    TCSSPropertyID.kResize:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kBoth, TCSSValueID.kHorizontal, TCSSValueID.kVertical, TCSSValueID.kBlock,
        TCSSValueID.kInline, TCSSValueID.kInternalTextareaAuto, TCSSValueID.kAuto: Exit(True);
      end;
    TCSSPropertyID.kScrollAxisLock:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kScrollTargetGroup:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kAuto: Exit(True);
      end;
    TCSSPropertyID.kScrollBehavior:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kSmooth: Exit(True);
      end;
    TCSSPropertyID.kScrollInitialTarget:
      case Value of
        TCSSValueID.kNearest, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kShapeRendering:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kOptimizespeed, TCSSValueID.kCrispEdgesSVG, TCSSValueID.kGeometricprecision:
        Exit(True);
      end;
    TCSSPropertyID.kSpeak:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kNormal, TCSSValueID.kSpellOut, TCSSValueID.kDigits,
        TCSSValueID.kLiteralPunctuation, TCSSValueID.kNoPunctuation: Exit(True);
      end;
    TCSSPropertyID.kStrokeLinejoin:
      case Value of
        TCSSValueID.kMiter, TCSSValueID.kRound, TCSSValueID.kBevel: Exit(True);
      end;
    TCSSPropertyID.kStrokeLinecap:
      case Value of
        TCSSValueID.kButt, TCSSValueID.kRound, TCSSValueID.kSquare: Exit(True);
      end;
    TCSSPropertyID.kTableLayout:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kFixed: Exit(True);
      end;
    TCSSPropertyID.kTextAlign:
      Result := (Value >= TCSSValueID.kWebkitAuto) and (Value <= TCSSValueID.kInternalCenter) and
        (Value <> TCSSValueID.kMatchParent) or (Value = TCSSValueID.kStart) or (Value = TCSSValueID.kEnd);
    TCSSPropertyID.kTextAlignLast:
      case Value of
        TCSSValueID.kLeft..TCSSValueID.kJustify, TCSSValueID.kStart, TCSSValueID.kEnd, TCSSValueID.kAuto: Exit(True);
      end;
    TCSSPropertyID.kTextAnchor:
      case Value of
        TCSSValueID.kStart, TCSSValueID.kMiddle, TCSSValueID.kEnd: Exit(True);
      end;
    TCSSPropertyID.kTextCombineUpright:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kAll: Exit(True);
      end;
    TCSSPropertyID.kTextDecorationStyle:
      case Value of
        TCSSValueID.kSolid, TCSSValueID.kDouble, TCSSValueID.kDotted, TCSSValueID.kDashed, TCSSValueID.kWavy:
        Exit(True);
      end;
    TCSSPropertyID.kTextDecorationSkipInk:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone, TCSSValueID.kAll: Exit(True);
      end;
    TCSSPropertyID.kTextOrientation:
      case Value of
        TCSSValueID.kMixed, TCSSValueID.kUpright, TCSSValueID.kSideways, TCSSValueID.kSidewaysRight: Exit(True);
      end;
    TCSSPropertyID.kWebkitTextOrientation:
      case Value of
        TCSSValueID.kSideways, TCSSValueID.kSidewaysRight, TCSSValueID.kVerticalRight, TCSSValueID.kUpright:
        Exit(True);
      end;
    TCSSPropertyID.kTextOverflow:
      case Value of
        TCSSValueID.kClip, TCSSValueID.kEllipsis: Exit(True);
      end;
    TCSSPropertyID.kOverlay:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kAuto: Exit(True);
      end;
    TCSSPropertyID.kTextRendering:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kOptimizespeed, TCSSValueID.kOptimizelegibility,
        TCSSValueID.kGeometricprecision: Exit(True);
      end;
    TCSSPropertyID.kUnicodeBidi:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kEmbed, TCSSValueID.kBidiOverride, TCSSValueID.kWebkitIsolate,
        TCSSValueID.kWebkitIsolateOverride, TCSSValueID.kWebkitPlaintext, TCSSValueID.kIsolate,
        TCSSValueID.kIsolateOverride, TCSSValueID.kPlaintext: Exit(True);
      end;
    TCSSPropertyID.kVectorEffect:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kNonScalingStroke: Exit(True);
      end;
    TCSSPropertyID.kViewTransitionScope:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kAll: Exit(True);
      end;
    TCSSPropertyID.kVisibility:
      case Value of
        TCSSValueID.kVisible, TCSSValueID.kHidden, TCSSValueID.kCollapse: Exit(True);
      end;
    TCSSPropertyID.kAppRegion:
      case Value of
        TCSSValueID.kDrag..TCSSValueID.kNoDrag, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kAppearance:
      case Value of
        TCSSValueID.kCheckbox, TCSSValueID.kRadio, TCSSValueID.kButton, TCSSValueID.kListbox,
        TCSSValueID.kInternalMediaControl, TCSSValueID.kMenulist, TCSSValueID.kMenulistButton, TCSSValueID.kMeter,
        TCSSValueID.kProgressBar, TCSSValueID.kSearchfield, TCSSValueID.kTextfield, TCSSValueID.kTextarea,
        TCSSValueID.kBaseSelect, TCSSValueID.kSliderVertical, TCSSValueID.kNone, TCSSValueID.kAuto: Exit(True);
      end;
    TCSSPropertyID.kBackfaceVisibility:
      case Value of
        TCSSValueID.kVisible, TCSSValueID.kHidden: Exit(True);
      end;
    TCSSPropertyID.kMixBlendMode:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kMultiply, TCSSValueID.kScreen, TCSSValueID.kOverlay, TCSSValueID.kDarken,
        TCSSValueID.kLighten, TCSSValueID.kColorDodge, TCSSValueID.kColorBurn, TCSSValueID.kHardLight,
        TCSSValueID.kSoftLight, TCSSValueID.kDifference, TCSSValueID.kExclusion, TCSSValueID.kHue,
        TCSSValueID.kSaturation, TCSSValueID.kColor, TCSSValueID.kLuminosity, TCSSValueID.kPlusLighter: Exit(True);
      end;
    TCSSPropertyID.kWebkitBoxAlign:
      case Value of
        TCSSValueID.kStretch, TCSSValueID.kStart, TCSSValueID.kEnd, TCSSValueID.kCenter, TCSSValueID.kBaseline:
        Exit(True);
      end;
    TCSSPropertyID.kBoxDecorationBreak, TCSSPropertyID.kWebkitBoxDecorationBreak:
      case Value of
        TCSSValueID.kClone, TCSSValueID.kSlice: Exit(True);
      end;
    TCSSPropertyID.kWebkitBoxDirection:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kReverse: Exit(True);
      end;
    TCSSPropertyID.kWebkitBoxOrient:
      case Value of
        TCSSValueID.kHorizontal, TCSSValueID.kVertical, TCSSValueID.kInlineAxis, TCSSValueID.kBlockAxis: Exit(True);
      end;
    TCSSPropertyID.kWebkitBoxPack:
      case Value of
        TCSSValueID.kStart, TCSSValueID.kEnd, TCSSValueID.kCenter, TCSSValueID.kJustify: Exit(True);
      end;
    TCSSPropertyID.kColumnFill:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kBalance: Exit(True);
      end;
    TCSSPropertyID.kColumnWrap:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kWrap, TCSSValueID.kNowrap: Exit(True);
      end;
    TCSSPropertyID.kAlignContent:
      case Value of
        TCSSValueID.kFlexStart, TCSSValueID.kFlexEnd, TCSSValueID.kCenter, TCSSValueID.kSpaceBetween,
        TCSSValueID.kSpaceAround, TCSSValueID.kStretch: Exit(True);
      end;
    TCSSPropertyID.kAlignItems:
      case Value of
        TCSSValueID.kFlexStart, TCSSValueID.kFlexEnd, TCSSValueID.kCenter, TCSSValueID.kBaseline,
        TCSSValueID.kStretch: Exit(True);
      end;
    TCSSPropertyID.kAlignSelf:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kFlexStart, TCSSValueID.kFlexEnd, TCSSValueID.kCenter, TCSSValueID.kBaseline,
        TCSSValueID.kStretch: Exit(True);
      end;
    TCSSPropertyID.kFlexDirection:
      case Value of
        TCSSValueID.kRow, TCSSValueID.kRowReverse, TCSSValueID.kColumn, TCSSValueID.kColumnReverse: Exit(True);
      end;
    TCSSPropertyID.kFieldSizing:
      case Value of
        TCSSValueID.kFixed, TCSSValueID.kContent: Exit(True);
      end;
    TCSSPropertyID.kFrameSizing:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kContentWidth, TCSSValueID.kContentHeight, TCSSValueID.kContentInlineSize,
        TCSSValueID.kContentBlockSize: Exit(True);
      end;
    TCSSPropertyID.kHyphens:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone, TCSSValueID.kManual: Exit(True);
      end;
    TCSSPropertyID.kJustifyContent:
      case Value of
        TCSSValueID.kFlexStart, TCSSValueID.kFlexEnd, TCSSValueID.kCenter, TCSSValueID.kSpaceBetween,
        TCSSValueID.kSpaceAround: Exit(True);
      end;
    TCSSPropertyID.kFontKerning:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNormal, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kFontOpticalSizing:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kFontSynthesisWeight:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kFontSynthesisStyle:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kFontSynthesisSmallCaps:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kWebkitFontSmoothing:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone, TCSSValueID.kAntialiased, TCSSValueID.kSubpixelAntialiased: Exit(True);
      end;
    TCSSPropertyID.kFontVariantPosition:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kSub, TCSSValueID.kSuper: Exit(True);
      end;
    TCSSPropertyID.kFontVariantEmoji:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kText, TCSSValueID.kEmoji, TCSSValueID.kUnicode: Exit(True);
      end;
    TCSSPropertyID.kLineBreak:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kLoose, TCSSValueID.kNormal, TCSSValueID.kStrict, TCSSValueID.kAnywhere:
        Exit(True);
      end;
    TCSSPropertyID.kWebkitLineBreak:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kLoose, TCSSValueID.kNormal, TCSSValueID.kStrict, TCSSValueID.kAfterWhiteSpace:
        Exit(True);
      end;
    TCSSPropertyID.kPrintColorAdjust:
      case Value of
        TCSSValueID.kExact, TCSSValueID.kEconomy: Exit(True);
      end;
    TCSSPropertyID.kWebkitRtlOrdering:
      case Value of
        TCSSValueID.kLogical, TCSSValueID.kVisual: Exit(True);
      end;
    TCSSPropertyID.kRubyAlign:
      case Value of
        TCSSValueID.kSpaceAround, TCSSValueID.kStart, TCSSValueID.kCenter, TCSSValueID.kSpaceBetween: Exit(True);
      end;
    TCSSPropertyID.kWebkitRubyPosition:
      case Value of
        TCSSValueID.kBefore, TCSSValueID.kAfter: Exit(True);
      end;
    TCSSPropertyID.kRubyPosition:
      case Value of
        TCSSValueID.kOver, TCSSValueID.kUnder: Exit(True);
      end;
    TCSSPropertyID.kTextAutospace:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kNoAutospace: Exit(True);
      end;
    TCSSPropertyID.kTextSpacingTrim:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kTrimStart, TCSSValueID.kSpaceAll, TCSSValueID.kSpaceFirst: Exit(True);
      end;
    TCSSPropertyID.kWebkitTextCombine:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kHorizontal: Exit(True);
      end;
    TCSSPropertyID.kWebkitTextSecurity:
      case Value of
        TCSSValueID.kDisc, TCSSValueID.kCircle, TCSSValueID.kSquare, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kTextWrapMode:
      case Value of
        TCSSValueID.kWrap, TCSSValueID.kNowrap: Exit(True);
      end;
    TCSSPropertyID.kTextWrapStyle:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kBalance, TCSSValueID.kPretty, TCSSValueID.kStable: Exit(True);
      end;
    TCSSPropertyID.kTransformBox:
      case Value of
        TCSSValueID.kContentBox, TCSSValueID.kBorderBox, TCSSValueID.kStrokeBox, TCSSValueID.kFillBox,
        TCSSValueID.kViewBox: Exit(True);
      end;
    TCSSPropertyID.kTransformStyle:
      case Value of
        TCSSValueID.kFlat, TCSSValueID.kPreserve3d: Exit(True);
      end;
    TCSSPropertyID.kWebkitUserDrag:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone, TCSSValueID.kElement: Exit(True);
      end;
    TCSSPropertyID.kWebkitUserModify:
      case Value of
        TCSSValueID.kReadOnly, TCSSValueID.kReadWrite, TCSSValueID.kReadWritePlaintextOnly: Exit(True);
      end;
    TCSSPropertyID.kUserSelect:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kNone, TCSSValueID.kText, TCSSValueID.kAll: Exit(True);
      end;
    TCSSPropertyID.kWebkitWritingMode:
      case Value of
        TCSSValueID.kHorizontalTb..TCSSValueID.kVerticalLr: Exit(True);
      end;
    TCSSPropertyID.kWritingMode:
      case Value of
        TCSSValueID.kHorizontalTb, TCSSValueID.kVerticalRl, TCSSValueID.kVerticalLr, TCSSValueID.kSidewaysRl,
        TCSSValueID.kSidewaysLr, TCSSValueID.kLrTb, TCSSValueID.kRlTb, TCSSValueID.kTbRl, TCSSValueID.kLr,
        TCSSValueID.kRl, TCSSValueID.kTb: Exit(True);
      end;
    TCSSPropertyID.kWhiteSpaceCollapse:
      case Value of
        TCSSValueID.kCollapse, TCSSValueID.kPreserve, TCSSValueID.kPreserveBreaks, TCSSValueID.kBreakSpaces:
        Exit(True);
      end;
    TCSSPropertyID.kWordBreak:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kBreakAll, TCSSValueID.kKeepAll, TCSSValueID.kBreakWord,
        TCSSValueID.kAutoPhrase: Exit(True);
      end;
    TCSSPropertyID.kScrollbarWidth:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kThin, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kScrollSnapStop:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kAlways: Exit(True);
      end;
    TCSSPropertyID.kOverscrollBehaviorInline, TCSSPropertyID.kOverscrollBehaviorBlock,
    TCSSPropertyID.kOverscrollBehaviorX, TCSSPropertyID.kOverscrollBehaviorY:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kContain, TCSSValueID.kNone, TCSSValueID.kChain: Exit(True);
      end;
    TCSSPropertyID.kOriginTrialTestProperty:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kNone: Exit(True);
      end;
    TCSSPropertyID.kTextBoxTrim:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kTrimStart, TCSSValueID.kTrimEnd, TCSSValueID.kTrimBoth: Exit(True);
      end;
    TCSSPropertyID.kInteractivity:
      case Value of
        TCSSValueID.kAuto, TCSSValueID.kInert: Exit(True);
      end;
    TCSSPropertyID.kContinue:
      case Value of
        TCSSValueID.kNormal, TCSSValueID.kCollapse, TCSSValueID.kWebkitLegacy: Exit(True);
      end;
    TCSSPropertyID.kBlockEllipsis:
      case Value of
        TCSSValueID.kEllipsis, TCSSValueID.kNoEllipsis: Exit(True);
      end;
    TCSSPropertyID.kInternalOverscrollArea:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kAuto, TCSSValueID.kOverlay: Exit(True);
      end;
    TCSSPropertyID.kInternalOverscrollPosition:
      case Value of
        TCSSValueID.kNone, TCSSValueID.kAuto: Exit(True);
      end;
  end;
end;

end.
