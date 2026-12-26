{ Made by tools/css.py from Chromium 150.0.7871.323, css_properties.json5.
  Do not change it by hand. }
const
  kGroupSizes: array[TStyleGroupID] of LongInt = (
    SizeOf(TStyleBaseData), SizeOf(TStyleBoxData), SizeOf(TStyleSurroundData), SizeOf(TStyleBackgroundData),
    SizeOf(TStyleItemsData), SizeOf(TStyleRareData), SizeOf(TStyleMotionData), SizeOf(TStyleSvgData),
    SizeOf(TStyleInheritedData), SizeOf(TStyleFontData), SizeOf(TStyleTextData), SizeOf(TStyleSvgTextData));

  { how many of these there are in each: they come first }
  kGroupLengths: array[TStyleGroupID] of LongInt = (
    0, 14, 4, 0, 11, 1, 5, 7, 3, 0, 1, 0);

  kGroupPointers: array[TStyleGroupID] of LongInt = (
    4, 1, 15, 29, 27, 37, 42, 5, 5, 11, 24, 9);

  { by property; those before the first and those without a field are kNoField }
  kStyleFields: array[TCSSPropertyID.kInvalid..kLastLonghand] of TStyleField = (
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).ColorScheme)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).ForcedColorAdjust)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).MathDepth)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).Position)); Initial: 'static'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PositionAnchor)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextSizeAdjust)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Appearance)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).Color)); Initial: 'black'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).Direction)); Initial: 'ltr'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontFamily)); Initial: 'initial'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontFeatureSettings)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontKerning)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontLanguageOverride)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontOpticalSizing)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontPalette)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontSize)); Initial: '16px'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontSizeAdjust)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontStretch)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontStyle)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontSynthesisSmallCaps)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontSynthesisStyle)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontSynthesisWeight)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariantAlternates)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariantCaps)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariantEastAsian)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariantEmoji)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariantLigatures)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariantNumeric)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariantPosition)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontVariationSettings)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).FontWeight)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PositionArea)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextOrientation)); Initial: 'mixed'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).TextRendering)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).TextSpacingTrim)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kFont;
      Offset: LongInt(PtrUInt(@TStyleFontData(nil^).WebkitFontSmoothing)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).WebkitLocale)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).WritingMode)); Initial: 'horizontal-tb'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Zoom)); Initial: '1'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).AccentColor)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).AlignContent)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).AlignItems)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).AlignSelf)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).AlignmentBaseline)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).AnchorName)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).AnchorScope)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationComposition)); Initial: 'replace'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationDelay)); Initial: '0s'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationDirection)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationDuration)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationFillMode)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationIterationCount)); Initial: '1'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationName)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationPlayState)); Initial: 'running'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationRangeEnd)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationRangeStart)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationTimeline)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationTimingFunction)); Initial: 'ease'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).AnimationTrigger)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).AppRegion)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).AspectRatio)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).BackdropFilter)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).BackfaceVisibility)); Initial: 'visible'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundAttachment)); Initial: 'scroll'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundBlendMode)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundClip)); Initial: 'border-box'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundColor)); Initial: 'transparent'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundImage)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundOrigin)); Initial: 'padding-box'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundPositionX)); Initial: '0%'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundPositionY)); Initial: '0%'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundRepeat)); Initial: 'repeat'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BackgroundSize)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).BaselineShift)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BaselineSource)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderBottomColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderBottomLeftRadius)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderBottomRightRadius)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderBottomStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderBottomWidth)); Initial: 'medium'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).BorderCollapse)); Initial: 'separate'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BorderImageOutset)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BorderImageRepeat)); Initial: 'stretch'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BorderImageSlice)); Initial: '100%'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BorderImageSource)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).BorderImageWidth)); Initial: '1'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderLeftColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderLeftStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderLeftWidth)); Initial: 'medium'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderRightColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderRightStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderRightWidth)); Initial: 'medium'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).BorderShape)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderTopColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderTopLeftRadius)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).BorderTopRightRadius)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderTopStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BorderTopWidth)); Initial: 'medium'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).Bottom)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).BoxDecorationBreak)); Initial: 'slice'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).BoxShadow)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).BoxSizing)); Initial: 'content-box'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).BreakAfter)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).BreakBefore)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).BreakInside)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).BufferedRendering)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).CaptionSide)); Initial: 'top'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).CaretAnimation)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).CaretColor)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).CaretShape)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).Clear)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Clip)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ClipPath)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).ClipRule)); Initial: 'nonzero'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).ColorInterpolation)); Initial: 'srgb'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).ColorInterpolationFilters)); Initial: 'linearrgb'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).ColorRendering)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnCount)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnFill)); Initial: 'balance'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnGap)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnHeight)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleBreak)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleInsetCapEnd)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleInsetCapStart)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleInsetJunctionEnd)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleInsetJunctionStart)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleVisibilityItems)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnRuleWidth)); Initial: 'medium'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnSpan)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnWidth)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).ColumnWrap)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Contain)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).ContainIntrinsicHeight)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).ContainIntrinsicWidth)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ContainerName)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ContainerType)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Content)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).ContentVisibility)); Initial: 'visible'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).CornerBottomLeftShape)); Initial: 'round'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).CornerBottomRightShape)); Initial: 'round'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).CornerTopLeftShape)); Initial: 'round'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).CornerTopRightShape)); Initial: 'round'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).CounterIncrement)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).CounterReset)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).CounterSet)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).Cursor)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).Cx)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).Cy)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).D)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).DominantBaseline)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).DynamicRangeLimit)); Initial: 'no-limit'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).EmptyCells)); Initial: 'show'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).FieldSizing)); Initial: 'fixed'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).Fill)); Initial: 'black'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).FillOpacity)); Initial: '1'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).FillRule)); Initial: 'nonzero'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Filter)); Initial: 'none'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).FlexBasis)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).FlexDirection)); Initial: 'row'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).FlexGrow)); Initial: '0.0'),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).FlexLineCount)); Initial: '1'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).FlexShrink)); Initial: '1'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).FlexWrap)); Initial: 'nowrap'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).Floating)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).FloodColor)); Initial: 'black'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).FloodOpacity)); Initial: '1'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridAutoColumns)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridAutoFlow)); Initial: 'row'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridAutoRows)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridColumnEnd)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridColumnStart)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridRowEnd)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridRowStart)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridTemplateAreas)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridTemplateColumns)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).GridTemplateRows)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).Height)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).HyphenateCharacter)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).HyphenateLimitChars)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).Hyphens)); Initial: 'manual'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).ImageOrientation)); Initial: 'from-image'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).ImageRendering)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).InitialLetter)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).Interactivity)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).InterestDelayEnd)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).InterestDelayStart)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).InternalAlignContentBlock)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).InternalEmptyLineHeight)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).InterpolateSize)); Initial: 'numeric-only'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Isolation)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).JustifyContent)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).JustifyItems)); Initial: 'legacy'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).JustifySelf)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).Left)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).LetterSpacing)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).LightingColor)); Initial: 'white'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).LineBreak)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).LineHeight)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).ListStyleImage)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).ListStylePosition)); Initial: 'outside'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).ListStyleType)); Initial: 'disc'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MarginBottom)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MarginLeft)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MarginRight)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MarginTop)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).MarkerEnd)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).MarkerMid)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).MarkerStart)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).MaskClip)); Initial: 'border-box'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).MaskImage)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).MaskMode)); Initial: 'match-source'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).MaskOrigin)); Initial: 'border-box'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).MaskRepeat)); Initial: 'repeat'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).MaskSize)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).MaskType)); Initial: 'luminance'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).MathShift)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).MathStyle)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MaxHeight)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MaxWidth)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MinHeight)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).MinWidth)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).MixBlendMode)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ObjectFit)); Initial: 'fill'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ObjectPosition)); Initial: '50% 50%'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ObjectViewBox)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).OffsetAnchor)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).OffsetDistance)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).OffsetPath)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).OffsetPosition)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).OffsetRotate)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Opacity)); Initial: '1'),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).Order)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).Orphans)); Initial: '2'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).OutlineColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).OutlineOffset)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).OutlineStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).OutlineWidth)); Initial: 'medium'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).OverflowAnchor)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).OverflowClipMargin)); Initial: '0px'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).OverflowWrap)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).OverflowX)); Initial: 'visible'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).OverflowY)); Initial: 'visible'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Overlay)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).OverscrollBehaviorX)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).OverscrollBehaviorY)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).PaddingBottom)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).PaddingLeft)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).PaddingRight)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).PaddingTop)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Page)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PageMarginSafety)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PageOrientation)); Initial: 'upright'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).PaintOrder)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Perspective)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PerspectiveOrigin)); Initial: '50% 50%'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).PointerEvents)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PositionTryFallbacks)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PositionTryOrder)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).PositionVisibility)); Initial: 'anchors-visible'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).PrintColorAdjust)); Initial: 'economy'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).Quotes)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).R)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ReadingFlow)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ReadingOrder)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Resize)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).Right)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Rotate)); Initial: 'none'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowGap)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleBreak)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleInsetCapEnd)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleInsetCapStart)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleInsetJunctionEnd)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleInsetJunctionStart)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleVisibilityItems)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).RowRuleWidth)); Initial: 'medium'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).RubyAlign)); Initial: 'space-around'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).RubyPosition)); Initial: 'over'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).RuleOverlap)); Initial: 'row-over-column'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).Rx)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).Ry)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Scale)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollBehavior)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollInitialTarget)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollMarginBottom)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollMarginLeft)); Initial: '0'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollMarginRight)); Initial: '0'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollMarginTop)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollMarkerGroup)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollPaddingBottom)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollPaddingLeft)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollPaddingRight)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollPaddingTop)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollSnapAlign)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollSnapStop)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollSnapType)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollTargetGroup)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollTimelineAxis)); Initial: 'block'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ScrollTimelineName)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).ScrollbarColor)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ScrollbarGutter)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ScrollbarWidth)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ShapeImageThreshold)); Initial: '0.0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ShapeMargin)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).ShapeOutside)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).ShapeRendering)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).Speak)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).StopColor)); Initial: 'black'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).StopOpacity)); Initial: '1'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).Stroke)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).StrokeDasharray)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).StrokeDashoffset)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).StrokeLinecap)); Initial: 'butt'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).StrokeLinejoin)); Initial: 'miter'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).StrokeMiterlimit)); Initial: '4'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).StrokeOpacity)); Initial: '1'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).StrokeWidth)); Initial: '1'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TabSize)); Initial: '8'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).TableLayout)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).TextAlign)); Initial: 'start'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextAlignLast)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvgText;
      Offset: LongInt(PtrUInt(@TStyleSvgTextData(nil^).TextAnchor)); Initial: 'start'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextAutospace)); Initial: 'no-autospace'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextBoxEdge)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).TextBoxTrim)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextCombineUpright)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TextDecorationColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TextDecorationLine)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextDecorationSkipInk)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TextDecorationStyle)); Initial: 'solid'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TextDecorationThickness)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextEmphasisColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextEmphasisPosition)); Initial: 'over'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).TextEmphasisStyle)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextFit)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextIndent)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextJustify)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TextOverflow)); Initial: 'clip'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextShadow)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).TextTransform)); Initial: 'none'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextUnderlineOffset)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).TextUnderlinePosition)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).TextWrapMode)); Initial: 'wrap'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).TextWrapStyle)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TimelineScope)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TimelineTriggerActivationRangeEnd)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TimelineTriggerActivationRangeStart)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TimelineTriggerActiveRangeEnd)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TimelineTriggerActiveRangeStart)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TimelineTriggerName)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TimelineTriggerSource)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSurround;
      Offset: LongInt(PtrUInt(@TStyleSurroundData(nil^).Top)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TouchAction)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Transform)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).TransformBox)); Initial: 'view-box'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TransformOrigin)); Initial: '50% 50%'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TransformStyle)); Initial: 'flat'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TransitionBehavior)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TransitionDelay)); Initial: '0s'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TransitionDuration)); Initial: '0s'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TransitionProperty)); Initial: 'all'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).TransitionTimingFunction)); Initial: 'ease'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).Translate)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).TriggerScope)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).UnicodeBidi)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).UserSelect)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).VectorEffect)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBase;
      Offset: LongInt(PtrUInt(@TStyleBaseData(nil^).VerticalAlign)); Initial: 'baseline'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ViewTimelineAxis)); Initial: 'block'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ViewTimelineInset)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ViewTimelineName)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ViewTransitionClass)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ViewTransitionGroup)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ViewTransitionName)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kMotion;
      Offset: LongInt(PtrUInt(@TStyleMotionData(nil^).ViewTransitionScope)); Initial: 'none'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).Visibility)); Initial: 'visible'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).WebkitBorderHorizontalSpacing)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).WebkitBorderVerticalSpacing)); Initial: '0'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).WebkitBoxAlign)); Initial: 'stretch'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).WebkitBoxDirection)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).WebkitBoxFlex)); Initial: '0.0'),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).WebkitBoxOrdinalGroup)); Initial: '1'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).WebkitBoxOrient)); Initial: 'horizontal'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).WebkitBoxPack)); Initial: 'start'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kItems;
      Offset: LongInt(PtrUInt(@TStyleItemsData(nil^).WebkitBoxReflect)); Initial: 'none'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).WebkitLineClamp)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).WebkitMaskBoxImageOutset)); Initial: '0'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).WebkitMaskBoxImageRepeat)); Initial: 'stretch'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).WebkitMaskBoxImageSlice)); Initial: '0 fill'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).WebkitMaskBoxImageSource)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).WebkitMaskBoxImageWidth)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).WebkitMaskPositionX)); Initial: '0%'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).WebkitMaskPositionY)); Initial: '0%'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).WebkitRtlOrdering)); Initial: 'logical'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).WebkitTapHighlightColor)); Initial: 'rgba(0, 0, 0, 0.18)'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).WebkitTextFillColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).WebkitTextSecurity)); Initial: 'none'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).WebkitTextStrokeColor)); Initial: 'currentcolor'),
    (Kind: TStyleFieldKind.kNumber; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).WebkitTextStrokeWidth)); Initial: '0'),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).WebkitUserDrag)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).WebkitUserModify)); Initial: 'read-only'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).WhiteSpaceCollapse)); Initial: 'collapse'),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).Widows)); Initial: '2'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).Width)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kRare;
      Offset: LongInt(PtrUInt(@TStyleRareData(nil^).WillChange)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kKeyword; Group: TStyleGroupID.kText;
      Offset: LongInt(PtrUInt(@TStyleTextData(nil^).WordBreak)); Initial: 'normal'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kInherited;
      Offset: LongInt(PtrUInt(@TStyleInheritedData(nil^).WordSpacing)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).X)); Initial: '0'),
    (Kind: TStyleFieldKind.kLength; Group: TStyleGroupID.kSvg;
      Offset: LongInt(PtrUInt(@TStyleSvgData(nil^).Y)); Initial: '0'),
    (Kind: TStyleFieldKind.kInteger; Group: TStyleGroupID.kBox;
      Offset: LongInt(PtrUInt(@TStyleBoxData(nil^).ZIndex)); Initial: 'auto'),
    (Kind: TStyleFieldKind.kValue; Group: TStyleGroupID.kBackground;
      Offset: LongInt(PtrUInt(@TStyleBackgroundData(nil^).MaskComposite)); Initial: 'add'));
