{ Made by tools/css.py from Chromium 150.0.7871.323, css_properties.json5.
  Do not change it by hand. }
type
  TStyleGroupID = (
    kBase, kBox, kSurround, kBackground, kItems, kRare, kMotion, kSvg, kInherited, kFont, kText, kSvgText);

  TStyleBaseData = record
    CounterIncrement, CounterReset, CounterSet, VerticalAlign: TCSSValue;
    PseudoElementStyles: TPseudoIdFlags;
    Position, BoxSizing, Clear, ContentVisibility, Floating, OverflowAnchor, OverflowX, OverflowY, TableLayout,
    TransformBox, UnicodeBidi: TCSSValueID;
    Display, OriginalDisplay: TDisplay;
    StyleType: TPseudoId;
    EffectiveAppearance: TAppearance;
    BaselineEdge: TBaselineEdge;
    AnimatedKinds: TAnimatedKinds;
    IsLink, IsInBlockifyingDisplay, IsInInlinifyingDisplay, IsFlexOrGridItem, IsEnsuredInDisplayNone,
    ForcesStackingContext, HasAuthorBackground, HasAuthorBorder, HasAuthorBorderRadius, AllowsZIndex,
    IgnoresOverflowForBaseline: Boolean;
  end;
  PStyleBaseData = ^TStyleBaseData;

  TStyleBoxData = record
    Height, MarginBottom, MarginLeft, MarginRight, MarginTop, MaxHeight, MaxWidth, MinHeight, MinWidth,
    PaddingBottom, PaddingLeft, PaddingRight, PaddingTop, Width: TLength;
    OverflowClipMargin: TCSSValue;
    BorderBottomWidth, BorderLeftWidth, BorderRightWidth, BorderTopWidth: Single;
    ZIndex: LongInt;
    BaselineSource, BorderBottomStyle, BorderLeftStyle, BorderRightStyle, BorderTopStyle, BoxDecorationBreak,
    TextBoxTrim: TCSSValueID;
    HasAutoZIndex: Boolean;
  end;
  PStyleBoxData = ^TStyleBoxData;

  TStyleSurroundData = record
    Bottom, Left, Right, Top: TLength;
    AspectRatio, BorderBottomColor, BorderBottomLeftRadius, BorderBottomRightRadius, BorderLeftColor,
    BorderRightColor, BorderTopColor, BorderTopLeftRadius, BorderTopRightRadius, ContainIntrinsicHeight,
    ContainIntrinsicWidth, CornerBottomLeftShape, CornerBottomRightShape, CornerTopLeftShape,
    CornerTopRightShape: TCSSValue;
  end;
  PStyleSurroundData = ^TStyleSurroundData;

  TStyleBackgroundData = record
    BackgroundAttachment, BackgroundBlendMode, BackgroundClip, BackgroundColor, BackgroundImage, BackgroundOrigin,
    BackgroundPositionX, BackgroundPositionY, BackgroundRepeat, BackgroundSize, BorderImageOutset,
    BorderImageRepeat, BorderImageSlice, BorderImageSource, BorderImageWidth, MaskClip, MaskImage, MaskMode,
    MaskOrigin, MaskRepeat, MaskSize, WebkitMaskBoxImageOutset, WebkitMaskBoxImageRepeat, WebkitMaskBoxImageSlice,
    WebkitMaskBoxImageSource, WebkitMaskBoxImageWidth, WebkitMaskPositionX, WebkitMaskPositionY,
    MaskComposite: TCSSValue;
  end;
  PStyleBackgroundData = ^TStyleBackgroundData;

  TStyleItemsData = record
    ColumnGap, ColumnRuleInsetCapEnd, ColumnRuleInsetCapStart, ColumnRuleInsetJunctionEnd,
    ColumnRuleInsetJunctionStart, FlexBasis, RowGap, RowRuleInsetCapEnd, RowRuleInsetCapStart,
    RowRuleInsetJunctionEnd, RowRuleInsetJunctionStart: TLength;
    AlignContent, AlignItems, AlignSelf, ColumnCount, ColumnHeight, ColumnRuleColor, ColumnRuleStyle,
    ColumnRuleWidth, ColumnWidth, FlexWrap, GridAutoColumns, GridAutoFlow, GridAutoRows, GridColumnEnd,
    GridColumnStart, GridRowEnd, GridRowStart, GridTemplateAreas, GridTemplateColumns, GridTemplateRows,
    JustifyContent, JustifyItems, JustifySelf, RowRuleColor, RowRuleStyle, RowRuleWidth,
    WebkitBoxReflect: TCSSValue;
    FlexGrow, FlexShrink, WebkitBoxFlex: Single;
    FlexLineCount, Order, WebkitBoxOrdinalGroup: LongInt;
    ColumnFill, ColumnRuleBreak, ColumnRuleVisibilityItems, ColumnSpan, ColumnWrap, FlexDirection, RowRuleBreak,
    RowRuleVisibilityItems, WebkitBoxAlign, WebkitBoxDirection, WebkitBoxOrient, WebkitBoxPack: TCSSValueID;
  end;
  PStyleItemsData = ^TStyleItemsData;

  TStyleRareData = record
    ShapeMargin: TLength;
    PositionAnchor, PositionArea, AnchorName, AnchorScope, BackdropFilter, BorderShape, BoxShadow, Clip, ClipPath,
    Contain, ContainerName, ContainerType, Content, Filter, InitialLetter, ObjectPosition, ObjectViewBox,
    OutlineColor, Page, Perspective, PerspectiveOrigin, PositionTryFallbacks, PositionVisibility, Rotate, Scale,
    ScrollbarGutter, ShapeOutside, TextDecorationColor, TextDecorationLine, TextDecorationThickness, TextOverflow,
    TouchAction, Transform, TransformOrigin, Translate, TriggerScope, WillChange: TCSSValue;
    Zoom, Opacity, OutlineOffset, OutlineWidth, ShapeImageThreshold: Single;
    ReadingOrder, WebkitLineClamp: LongInt;
    Appearance, AppRegion, BackfaceVisibility, BreakAfter, BreakBefore, BreakInside, FieldSizing,
    InternalAlignContentBlock, Isolation, MixBlendMode, ObjectFit, OutlineStyle, Overlay, OverscrollBehaviorX,
    OverscrollBehaviorY, PageMarginSafety, PageOrientation, PositionTryOrder, ReadingFlow, Resize, RuleOverlap,
    ScrollbarWidth, TextDecorationStyle, TransformStyle, WebkitUserDrag: TCSSValueID;
    OutlineStyleIsAuto: Boolean;
  end;
  PStyleRareData = ^TStyleRareData;

  TStyleMotionData = record
    OffsetDistance, ScrollPaddingBottom, ScrollPaddingLeft, ScrollPaddingRight, ScrollPaddingTop: TLength;
    AnimationComposition, AnimationDelay, AnimationDirection, AnimationDuration, AnimationFillMode,
    AnimationIterationCount, AnimationName, AnimationPlayState, AnimationRangeEnd, AnimationRangeStart,
    AnimationTimeline, AnimationTimingFunction, AnimationTrigger, InterestDelayEnd, InterestDelayStart,
    OffsetAnchor, OffsetPath, OffsetPosition, OffsetRotate, ScrollMarkerGroup, ScrollSnapAlign, ScrollSnapType,
    ScrollTimelineAxis, ScrollTimelineName, TimelineScope, TimelineTriggerActivationRangeEnd,
    TimelineTriggerActivationRangeStart, TimelineTriggerActiveRangeEnd, TimelineTriggerActiveRangeStart,
    TimelineTriggerName, TimelineTriggerSource, TransitionBehavior, TransitionDelay, TransitionDuration,
    TransitionProperty, TransitionTimingFunction, ViewTimelineAxis, ViewTimelineInset, ViewTimelineName,
    ViewTransitionClass, ViewTransitionGroup, ViewTransitionName: TCSSValue;
    ScrollMarginBottom, ScrollMarginLeft, ScrollMarginRight, ScrollMarginTop: Single;
    ScrollBehavior, ScrollInitialTarget, ScrollSnapStop, ScrollTargetGroup, ViewTransitionScope: TCSSValueID;
  end;
  PStyleMotionData = ^TStyleMotionData;

  TStyleSvgData = record
    Cx, Cy, R, Rx, Ry, X, Y: TLength;
    BaselineShift, D, FloodColor, LightingColor, StopColor: TCSSValue;
    FloodOpacity, StopOpacity: Single;
    AlignmentBaseline, BufferedRendering, MaskType, VectorEffect, CssDominantBaseline: TCSSValueID;
  end;
  PStyleSvgData = ^TStyleSvgData;

  TStyleInheritedData = record
    LetterSpacing, LineHeight, WordSpacing: TLength;
    Color, WebkitLocale, Cursor, TextEmphasisStyle, TextTransform: TCSSValue;
    CurrentColor: TColor;
    WebkitBorderHorizontalSpacing, WebkitBorderVerticalSpacing, EffectiveZoom: Single;
    Direction, WritingMode, BorderCollapse, CaptionSide, CaretAnimation, CaretShape, ListStylePosition,
    PointerEvents, PrintColorAdjust, TextAlign, TextWrapMode, TextWrapStyle, Visibility, WebkitRtlOrdering,
    WhiteSpaceCollapse: TCSSValueID;
    IsInsideLink, InBaseAppearance, DarkColorScheme: Boolean;
  end;
  PStyleInheritedData = ^TStyleInheritedData;

  TStyleFontData = record
    FontFamily, FontFeatureSettings, FontLanguageOverride, FontPalette, FontSizeAdjust, FontStyle,
    FontVariantAlternates, FontVariantEastAsian, FontVariantLigatures, FontVariantNumeric,
    FontVariationSettings: TCSSValue;
    FontSize, FontStretch, FontWeight, FontSpecifiedSize: Single;
    FontKeywordSize: LongInt;
    FontKerning, FontOpticalSizing, FontSynthesisSmallCaps, FontSynthesisStyle, FontSynthesisWeight,
    FontVariantCaps, FontVariantEmoji, FontVariantPosition, TextRendering, TextSpacingTrim,
    WebkitFontSmoothing: TCSSValueID;
    FontIsAbsoluteSize: Boolean;
  end;
  PStyleFontData = ^TStyleFontData;

  TStyleTextData = record
    TextUnderlineOffset: TLength;
    ColorScheme, TextSizeAdjust, AccentColor, CaretColor, DynamicRangeLimit, HyphenateCharacter,
    HyphenateLimitChars, ImageOrientation, ListStyleImage, ListStyleType, Quotes, ScrollbarColor, TabSize,
    TextBoxEdge, TextEmphasisColor, TextEmphasisPosition, TextFit, TextIndent, TextShadow, TextUnderlinePosition,
    WebkitTapHighlightColor, WebkitTextFillColor, WebkitTextStrokeColor: TCSSValue;
    TextDecorations: TAppliedTextDecorations;
    WebkitTextStrokeWidth: Single;
    MathDepth, Orphans, Widows: LongInt;
    ForcedColorAdjust, TextOrientation, EmptyCells, Hyphens, ImageRendering, Interactivity, InternalEmptyLineHeight,
    InterpolateSize, LineBreak, MathShift, MathStyle, OverflowWrap, RubyAlign, RubyPosition, Speak, TextAlignLast,
    TextAutospace, TextCombineUpright, TextDecorationSkipInk, TextJustify, UserSelect, WebkitTextSecurity,
    WebkitUserModify, WordBreak: TCSSValueID;
  end;
  PStyleTextData = ^TStyleTextData;

  TStyleSvgTextData = record
    Fill, MarkerEnd, MarkerMid, MarkerStart, PaintOrder, Stroke, StrokeDasharray, StrokeDashoffset,
    StrokeWidth: TCSSValue;
    FillOpacity, StrokeMiterlimit, StrokeOpacity: Single;
    ClipRule, ColorInterpolation, ColorInterpolationFilters, ColorRendering, DominantBaseline, FillRule,
    ShapeRendering, StrokeLinecap, StrokeLinejoin, TextAnchor: TCSSValueID;
  end;
  PStyleSvgTextData = ^TStyleSvgTextData;
