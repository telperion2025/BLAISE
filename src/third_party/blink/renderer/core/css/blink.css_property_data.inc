{ Made by tools/css.py from Chromium 150.0.7871.323, css_properties.json5.
  Do not change it by hand. }
const
  kCSSProperties: array[TCSSPropertyID] of TCSSPropertyData = (
    (Name: ''; Flags: []; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: ''; Flags: [TCSSPropertyFlag.kInherited]; Other: TCSSPropertyID.kInvalid;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'color-scheme'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'forced-color-adjust'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'math-depth'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'position'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'position-anchor'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-size-adjust'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other:
      TCSSPropertyID.kColor; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'appearance'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'direction'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-family'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-feature-settings'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-kerning'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-language-override'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-optical-sizing'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-palette'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-size'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-size-adjust'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-stretch'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-style'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-synthesis-small-caps'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-synthesis-style'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-synthesis-weight'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant-alternates'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant-caps'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant-east-asian'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant-emoji'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant-ligatures'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant-numeric'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant-position'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variation-settings'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-weight'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'position-area'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-orientation'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-rendering'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-spacing-trim'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-font-smoothing'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-locale'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-orientation'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kSurrogate]; Other: TCSSPropertyID.kTextOrientation; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-writing-mode'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kSurrogate]; Other:
      TCSSPropertyID.kWritingMode; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'writing-mode'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'zoom'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-forced-visited-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kInternalForcedColor; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-background-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBackgroundColor; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-border-block-end-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderBlockEndColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: '-internal-visited-border-block-start-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderBlockStartColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: '-internal-visited-border-bottom-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderBottomColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: '-internal-visited-border-inline-end-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderInlineEndColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: '-internal-visited-border-inline-start-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderInlineStartColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: '-internal-visited-border-left-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderLeftColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: '-internal-visited-border-right-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderRightColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: '-internal-visited-border-top-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kBorderTopColor; Group:
      TLogicalPropertyGroup.kVisitedBorderColor; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: '-internal-visited-caret-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kCaretColor; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-column-rule-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kColumnRuleColor; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-fill'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kFill; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-outline-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kOutlineColor; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-stroke'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kStroke; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-text-decoration-color'; Flags: [TCSSPropertyFlag.kInternal,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kTextDecorationColor; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-text-emphasis-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kTextEmphasisColor; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-text-fill-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kWebkitTextFillColor; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-visited-text-stroke-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kVisited]; Other: TCSSPropertyID.kWebkitTextStrokeColor; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'accent-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'additive-symbols'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'align-content'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'align-items'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'align-self'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'alignment-baseline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'all'; Flags: [TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'anchor-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'anchor-scope'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'animation-composition'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-delay'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-direction'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-duration'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-fill-mode'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-iteration-count'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-play-state'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-range-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-range-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-timeline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-timing-function'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'animation-trigger'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'app-region'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'ascent-override'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'aspect-ratio'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'backdrop-filter'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'backface-visibility'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-attachment'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-blend-mode'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-clip'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kBackground, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-image'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-position-x'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-position-y'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-repeat'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'base-palette'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'base-url'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'baseline-shift'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'baseline-source'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'block-ellipsis'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'block-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kSize; Side:
      TLogicalPropertySide.kBlock; Separator: #32),
    (Name: 'border-block-end-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kBlockEnd;
      Separator: #32),
    (Name: 'border-block-end-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderStyle; Side: TLogicalPropertySide.kBlockEnd;
      Separator: #32),
    (Name: 'border-block-end-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kBlockEnd;
      Separator: #32),
    (Name: 'border-block-start-color'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: 'border-block-start-style'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderStyle; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: 'border-block-start-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: 'border-bottom-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'border-bottom-left-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kBottomLeft; Separator: #32),
    (Name: 'border-bottom-right-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kBottomRight; Separator: #32),
    (Name: 'border-bottom-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderStyle; Side:
      TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'border-bottom-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'border-collapse'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-end-end-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kEndEnd;
      Separator: #32),
    (Name: 'border-end-start-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kEndStart; Separator: #32),
    (Name: 'border-image-outset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-image-repeat'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-image-slice'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-image-source'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping, TCSSPropertyFlag.kIncludesCurrentColor]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-image-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-inline-end-color'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: 'border-inline-end-style'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderStyle; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: 'border-inline-end-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: 'border-inline-start-color'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: 'border-inline-start-style'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderStyle; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: 'border-inline-start-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: 'border-left-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'border-left-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderStyle; Side:
      TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'border-left-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'border-right-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'border-right-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderStyle; Side:
      TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'border-right-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'border-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-start-end-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kStartEnd; Separator: #32),
    (Name: 'border-start-start-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kStartStart; Separator: #32),
    (Name: 'border-top-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'border-top-left-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kTopLeft; Separator: #32),
    (Name: 'border-top-right-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kTopRight; Separator: #32),
    (Name: 'border-top-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kBorderStyle; Side:
      TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'border-top-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'bottom'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kInset; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'box-decoration-break'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'box-shadow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'box-sizing'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'break-after'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'break-before'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'break-inside'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'buffered-rendering'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'caption-side'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'caret-animation'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'caret-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'caret-shape'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'clear'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'clip'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'clip-path'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'clip-rule'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'color-interpolation'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'color-interpolation-filters'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'color-rendering'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-count'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-fill'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-gap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-height'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-break'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'column-rule-inset-cap-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset-cap-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset-junction-end'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset-junction-start'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-visibility-items'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-span'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-wrap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'contain'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'contain-intrinsic-block-size'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kContainIntrinsicSize; Side: TLogicalPropertySide.kBlock; Separator: #32),
    (Name: 'contain-intrinsic-height'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'contain-intrinsic-inline-size'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kContainIntrinsicSize; Side: TLogicalPropertySide.kInline; Separator: #32),
    (Name: 'contain-intrinsic-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'container-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'container-type'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'content'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'content-visibility'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'continue'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-bottom-left-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kBottomLeft; Separator: #32),
    (Name: 'corner-bottom-right-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kBottomRight; Separator: #32),
    (Name: 'corner-end-end-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kEndEnd;
      Separator: #32),
    (Name: 'corner-end-start-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kEndStart;
      Separator: #32),
    (Name: 'corner-start-end-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kStartEnd;
      Separator: #32),
    (Name: 'corner-start-start-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kStartStart; Separator: #32),
    (Name: 'corner-top-left-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kTopLeft; Separator: #32),
    (Name: 'corner-top-right-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kCornerShape; Side: TLogicalPropertySide.kTopRight; Separator: #32),
    (Name: 'counter-increment'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'counter-reset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'counter-set'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'cursor'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'cx'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'cy'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'd'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'descent-override'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'display'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'dominant-baseline'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'dynamic-range-limit'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'empty-cells'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'fallback'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'field-sizing'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'fill'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'fill-opacity'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kAcceptsNumericLiteral]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'fill-rule'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'filter'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'flex-basis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flex-direction'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flex-grow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flex-line-count'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flex-shrink'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flex-wrap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'float'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flood-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'flood-opacity'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kAcceptsNumericLiteral];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'flow-tolerance'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-display'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'frame-sizing'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-auto-columns'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-auto-flow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-auto-rows'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-column-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-column-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-lanes-direction'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-lanes-pack'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-row-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-row-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-template-areas'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-template-columns'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-template-rows'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'hanging-punctuation'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'hash'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'height'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kSize; Side:
      TLogicalPropertySide.kVertical; Separator: #32),
    (Name: 'hostname'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'hyphenate-character'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'hyphenate-limit-chars'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'hyphens'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'image-animation'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'image-orientation'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'image-rendering'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'inherits'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'initial-letter'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'initial-value'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'inline-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kSize; Side:
      TLogicalPropertySide.kInline; Separator: #32),
    (Name: 'inset-block-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kInset; Side:
      TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: 'inset-block-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kInset; Side: TLogicalPropertySide.kBlockStart; Separator:
      #32),
    (Name: 'inset-inline-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kInset; Side: TLogicalPropertySide.kInlineEnd; Separator:
      #32),
    (Name: 'inset-inline-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kInset; Side: TLogicalPropertySide.kInlineStart;
      Separator: #32),
    (Name: 'interactivity'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'interest-delay-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'interest-delay-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-align-content-block'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-empty-line-height'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-font-size-delta'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-forced-background-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-forced-border-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-forced-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-forced-outline-color'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-overscroll-area'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-internal-overscroll-position'; Flags: [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'interpolate-size'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'isolation'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'justify-content'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'justify-items'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'justify-self'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'left'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kInset; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'letter-spacing'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'lighting-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'line-break'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'line-gap-override'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'line-height'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'list-style-image'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'list-style-position'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'list-style-type'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'margin-block-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kBlockEnd; Separator:
      #32),
    (Name: 'margin-block-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kBlockStart;
      Separator: #32),
    (Name: 'margin-bottom'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'margin-inline-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kInlineEnd; Separator:
      #32),
    (Name: 'margin-inline-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kInlineStart;
      Separator: #32),
    (Name: 'margin-left'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'margin-right'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'margin-top'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'margin-trim'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'marker-end'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'marker-mid'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'marker-start'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-clip'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-image'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-mode'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-repeat'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-type'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'math-shift'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'math-style'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'max-block-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMaxSize; Side: TLogicalPropertySide.kBlock; Separator:
      #32),
    (Name: 'max-height'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMaxSize; Side: TLogicalPropertySide.kVertical; Separator:
      #32),
    (Name: 'max-inline-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMaxSize; Side: TLogicalPropertySide.kInline; Separator:
      #32),
    (Name: 'max-lines'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'max-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMaxSize; Side: TLogicalPropertySide.kHorizontal;
      Separator: #32),
    (Name: 'min-block-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMinSize; Side: TLogicalPropertySide.kBlock; Separator:
      #32),
    (Name: 'min-height'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMinSize; Side: TLogicalPropertySide.kVertical; Separator:
      #32),
    (Name: 'min-inline-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMinSize; Side: TLogicalPropertySide.kInline; Separator:
      #32),
    (Name: 'min-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kMinSize; Side: TLogicalPropertySide.kHorizontal;
      Separator: #32),
    (Name: 'mix-blend-mode'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'navigation'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'negative'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'object-fit'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'object-position'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'object-view-box'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'offset-anchor'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'offset-distance'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'offset-path'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'offset-position'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'offset-rotate'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'opacity'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kAcceptsNumericLiteral];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'order'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'origin-trial-test-property'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'orphans'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'outline-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'outline-offset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'outline-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'outline-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'overflow-anchor'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'overflow-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kOverflow; Side:
      TLogicalPropertySide.kBlock; Separator: #32),
    (Name: 'overflow-clip-margin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'overflow-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kOverflow; Side:
      TLogicalPropertySide.kInline; Separator: #32),
    (Name: 'overflow-wrap'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'overflow-x'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kOverflow; Side: TLogicalPropertySide.kHorizontal;
      Separator: #32),
    (Name: 'overflow-y'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kOverflow; Side: TLogicalPropertySide.kVertical;
      Separator: #32),
    (Name: 'overlay'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'override-colors'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'overscroll-behavior-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kOverscrollBehavior;
      Side: TLogicalPropertySide.kBlock; Separator: #32),
    (Name: 'overscroll-behavior-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kOverscrollBehavior; Side: TLogicalPropertySide.kInline; Separator: #32),
    (Name: 'overscroll-behavior-x'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kOverscrollBehavior;
      Side: TLogicalPropertySide.kHorizontal; Separator: #32),
    (Name: 'overscroll-behavior-y'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kOverscrollBehavior;
      Side: TLogicalPropertySide.kVertical; Separator: #32),
    (Name: 'pad'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'padding-block-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side: TLogicalPropertySide.kBlockEnd; Separator:
      #32),
    (Name: 'padding-block-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side: TLogicalPropertySide.kBlockStart;
      Separator: #32),
    (Name: 'padding-bottom'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side:
      TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'padding-inline-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side: TLogicalPropertySide.kInlineEnd;
      Separator: #32),
    (Name: 'padding-inline-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side: TLogicalPropertySide.kInlineStart;
      Separator: #32),
    (Name: 'padding-left'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side:
      TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'padding-right'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side:
      TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'padding-top'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kPadding; Side:
      TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'page'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'page-margin-safety'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'page-orientation'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'paint-order'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'path-length'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'pathname'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'pattern'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'perspective'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'perspective-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'pointer-events'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'port'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'position-try-fallbacks'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'position-try-order'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'position-visibility'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'prefix'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'print-color-adjust'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'protocol'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'quotes'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'r'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'range'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'reading-flow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'reading-order'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'resize'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'result'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'right'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kInset; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'rotate'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-gap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-break'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'row-rule-inset-cap-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset-cap-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset-junction-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset-junction-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-visibility-items'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'ruby-align'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'ruby-overhang'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'ruby-position'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-overlap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rx'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'ry'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scale'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-axis-lock'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-behavior'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-initial-target'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-margin-block-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kScrollMargin; Side:
      TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: 'scroll-margin-block-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kScrollMargin; Side:
      TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: 'scroll-margin-bottom'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollMargin; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'scroll-margin-inline-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kScrollMargin; Side:
      TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: 'scroll-margin-inline-start'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollMargin; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: 'scroll-margin-left'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollMargin; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'scroll-margin-right'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollMargin; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'scroll-margin-top'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollMargin; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'scroll-marker-group'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-padding-block-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kScrollPadding;
      Side: TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: 'scroll-padding-block-start'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollPadding; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: 'scroll-padding-bottom'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollPadding; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'scroll-padding-inline-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kScrollPadding;
      Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: 'scroll-padding-inline-start'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollPadding; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: 'scroll-padding-left'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollPadding; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'scroll-padding-right'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollPadding; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'scroll-padding-top'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kScrollPadding; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'scroll-snap-align'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-snap-stop'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-snap-type'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-target-group'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-timeline-axis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'scroll-timeline-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'scrollbar-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scrollbar-gutter'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scrollbar-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'search'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'shape-image-threshold'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kAcceptsNumericLiteral];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'shape-margin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'shape-outside'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'shape-rendering'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'size-adjust'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'speak'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'speak-as'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'src'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stop-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'stop-opacity'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kAcceptsNumericLiteral];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'stroke'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stroke-dasharray'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stroke-dashoffset'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stroke-linecap'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stroke-linejoin'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stroke-miterlimit'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stroke-opacity'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kAcceptsNumericLiteral]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'stroke-width'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'suffix'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'symbols'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'syntax'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'system'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'tab-size'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'table-layout'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-align'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-align-last'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-anchor'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-autospace'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-box-edge'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-box-trim'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-combine-upright'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-decoration-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-decoration-line'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-decoration-skip-ink'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-decoration-skip-spaces'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-decoration-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-decoration-thickness'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-emphasis-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'text-emphasis-position'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-emphasis-style'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-fit'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-indent'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-justify'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-overflow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-shadow'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-transform'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-underline-offset'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForHighlight, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-underline-position'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-wrap-mode'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-wrap-style'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'timeline-scope'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'timeline-trigger-activation-range-end'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'timeline-trigger-activation-range-start'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'timeline-trigger-active-range-end'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'timeline-trigger-active-range-start'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'timeline-trigger-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'timeline-trigger-source'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'top'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kInset; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'touch-action'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'transform'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'transform-box'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'transform-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'transform-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'transition-behavior'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'transition-delay'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'transition-duration'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'transition-property'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'transition-timing-function'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'translate'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'trigger-scope'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'types'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'unicode-bidi'; Flags: [TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'unicode-range'; Flags: [TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kDescriptor,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'user-select'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'vector-effect'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'vertical-align'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'view-timeline-axis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'view-timeline-inset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'view-timeline-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: 'view-transition-class'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'view-transition-group'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'view-transition-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'view-transition-scope'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'visibility'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-border-horizontal-spacing'; Flags: [TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-border-image'; Flags: [TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping,
      TCSSPropertyFlag.kLegacyOverlapping]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-border-vertical-spacing'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-align'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-decoration-break'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kSurrogate]; Other:
      TCSSPropertyID.kBoxDecorationBreak; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-box-direction'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-flex'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kAcceptsNumericLiteral]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-ordinal-group'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-orient'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-pack'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-reflect'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-line-break'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kSurrogate]; Other: TCSSPropertyID.kLineBreak; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-line-clamp'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-box-image-outset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-box-image-repeat'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-box-image-slice'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-box-image-source'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-webkit-mask-box-image-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-position-x'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-position-y'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-perspective-origin-x'; Flags: [TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping,
      TCSSPropertyFlag.kLegacyOverlapping]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-perspective-origin-y'; Flags: [TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping,
      TCSSPropertyFlag.kLegacyOverlapping]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-rtl-ordering'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-ruby-position'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kSurrogate]; Other:
      TCSSPropertyID.kRubyPosition; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-webkit-tap-highlight-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-webkit-text-combine'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kSurrogate]; Other:
      TCSSPropertyID.kTextCombineUpright; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-text-decorations-in-effect'; Flags: [TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-fill-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-security'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-stroke-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-stroke-width'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transform-origin-x'; Flags: [TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping, TCSSPropertyFlag.kLegacyOverlapping]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transform-origin-y'; Flags: [TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping, TCSSPropertyFlag.kLegacyOverlapping]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transform-origin-z'; Flags: [TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping, TCSSPropertyFlag.kLegacyOverlapping]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-user-drag'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-user-modify'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'white-space-collapse'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForCue, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'widows'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kSize; Side:
      TLogicalPropertySide.kHorizontal; Separator: #32),
    (Name: 'will-change'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'word-break'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'word-spacing'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'x'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'y'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'z-index'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-composite'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-alternative-webkit-line-clamp'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kWebkitLineClamp;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'animation'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'animation-range'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'background-position'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-block-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-block-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: 'border-block-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: 'border-block-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-block-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-bottom'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kBottom; Separator: #32),
    (Name: 'border-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-image'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-inline-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-inline-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: 'border-inline-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: 'border-inline-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-inline-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-left'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kLeft; Separator: #32),
    (Name: 'border-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-right'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kRight; Separator: #32),
    (Name: 'border-spacing'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'border-top'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kTop; Separator: #32),
    (Name: 'border-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset-cap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset-junction'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'column-rule-inset-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'columns'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'contain-intrinsic-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'container'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-block-end'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-block-end-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-block-start'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-block-start-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-bottom'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-bottom-left'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-bottom-right'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-bottom-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-end-end'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-end-start'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-inline-end'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-inline-end-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-inline-start'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-inline-start-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-left'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-left-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-right'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-right-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-start-end'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-start-start'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-top'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-top-left'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-top-right'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'corner-top-shape'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flex'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'flex-flow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-synthesis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'font-variant'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'gap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-area'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-column'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-lanes'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-row'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-template'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'inset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'inset-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'inset-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'interest-delay'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'line-clamp'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'list-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'margin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'margin-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'margin-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'marker'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'mask-position'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'offset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'outline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'overflow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'overscroll-behavior'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'padding'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'padding-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'padding-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'page-break-after'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'page-break-before'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'page-break-inside'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'place-content'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'place-items'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'place-self'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'position-try'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset-cap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset-junction'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'row-rule-inset-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-break'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-inset'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-inset-cap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-inset-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-inset-junction'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-inset-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-visibility-items'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'rule-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-margin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-margin-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-margin-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-padding'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-padding-block'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-padding-inline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'scroll-timeline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-box'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-decoration'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-emphasis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-spacing'; Flags: [TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'text-wrap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'timeline-trigger'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'timeline-trigger-activation-range'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'timeline-trigger-active-range'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kIdempotent];
      Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'transition'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'view-timeline'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-break-after'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-break-before'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-break-inside'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-box-image'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-stroke'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'white-space'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kInvalid; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-appearance'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAppearance; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-app-region'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAppRegion; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-clip'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaskClip; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-composite'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaskComposite; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-image'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kMaskImage; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaskOrigin; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-repeat'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaskRepeat; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaskSize; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-border-end-color'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderInlineEndColor;
      Group: TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: '-webkit-border-end-style'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderInlineEndStyle;
      Group: TLogicalPropertyGroup.kBorderStyle; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: '-webkit-border-end-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderInlineEndWidth;
      Group: TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: '-webkit-border-start-color'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kBorderInlineStartColor; Group: TLogicalPropertyGroup.kBorderColor; Side:
      TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: '-webkit-border-start-style'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kBorderInlineStartStyle; Group: TLogicalPropertyGroup.kBorderStyle; Side:
      TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: '-webkit-border-start-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kBorderInlineStartWidth; Group: TLogicalPropertyGroup.kBorderWidth; Side:
      TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: '-webkit-border-before-color'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockStartColor;
      Group: TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: '-webkit-border-before-style'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockStartStyle;
      Group: TLogicalPropertyGroup.kBorderStyle; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: '-webkit-border-before-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockStartWidth;
      Group: TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: '-webkit-border-after-color'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockEndColor;
      Group: TLogicalPropertyGroup.kBorderColor; Side: TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: '-webkit-border-after-style'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockEndStyle;
      Group: TLogicalPropertyGroup.kBorderStyle; Side: TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: '-webkit-border-after-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockEndWidth;
      Group: TLogicalPropertyGroup.kBorderWidth; Side: TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: '-webkit-margin-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kMarginInlineEnd; Group: TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kInlineEnd;
      Separator: #32),
    (Name: '-webkit-margin-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kMarginInlineStart; Group: TLogicalPropertyGroup.kMargin; Side:
      TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: '-webkit-margin-before'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kMarginBlockStart; Group: TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kBlockStart;
      Separator: #32),
    (Name: '-webkit-margin-after'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kMarginBlockEnd; Group: TLogicalPropertyGroup.kMargin; Side: TLogicalPropertySide.kBlockEnd;
      Separator: #32),
    (Name: '-webkit-padding-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kPaddingInlineEnd; Group: TLogicalPropertyGroup.kPadding; Side: TLogicalPropertySide.kInlineEnd;
      Separator: #32),
    (Name: '-webkit-padding-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kPaddingInlineStart; Group: TLogicalPropertyGroup.kPadding; Side:
      TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: '-webkit-padding-before'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kPaddingBlockStart; Group: TLogicalPropertyGroup.kPadding; Side:
      TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: '-webkit-padding-after'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kPaddingBlockEnd; Group: TLogicalPropertyGroup.kPadding; Side: TLogicalPropertySide.kBlockEnd;
      Separator: #32),
    (Name: '-webkit-logical-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kInlineSize; Group: TLogicalPropertyGroup.kSize; Side:
      TLogicalPropertySide.kInline; Separator: #32),
    (Name: '-webkit-logical-height'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kBlockSize; Group: TLogicalPropertyGroup.kSize; Side:
      TLogicalPropertySide.kBlock; Separator: #32),
    (Name: '-webkit-min-logical-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMinInlineSize;
      Group: TLogicalPropertyGroup.kMinSize; Side: TLogicalPropertySide.kInline; Separator: #32),
    (Name: '-webkit-min-logical-height'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMinBlockSize;
      Group: TLogicalPropertyGroup.kMinSize; Side: TLogicalPropertySide.kBlock; Separator: #32),
    (Name: '-webkit-max-logical-width'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaxInlineSize;
      Group: TLogicalPropertyGroup.kMaxSize; Side: TLogicalPropertySide.kInline; Separator: #32),
    (Name: '-webkit-max-logical-height'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaxBlockSize;
      Group: TLogicalPropertyGroup.kMaxSize; Side: TLogicalPropertySide.kBlock; Separator: #32),
    (Name: '-webkit-print-color-adjust'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kPrintColorAdjust;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-border-after'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockEnd; Group:
      TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kBlockEnd; Separator: #32),
    (Name: '-webkit-border-before'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBlockStart;
      Group: TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kBlockStart; Separator: #32),
    (Name: '-webkit-border-end'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderInlineEnd;
      Group: TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kInlineEnd; Separator: #32),
    (Name: '-webkit-border-start'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderInlineStart;
      Group: TLogicalPropertyGroup.kBorder; Side: TLogicalPropertySide.kInlineStart; Separator: #32),
    (Name: '-webkit-mask'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMask; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-mask-position'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kMaskPosition; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-epub-caption-side'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kCaptionSide; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-epub-text-combine'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kSurrogate]; Other:
      TCSSPropertyID.kWebkitTextCombine; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-epub-text-emphasis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kTextEmphasis; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-epub-text-emphasis-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kTextEmphasisColor; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-epub-text-emphasis-style'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kTextEmphasisStyle; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-epub-text-orientation'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent,
      TCSSPropertyFlag.kSurrogate]; Other: TCSSPropertyID.kWebkitTextOrientation; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-epub-text-transform'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kTextTransform; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-epub-word-break'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kWordBreak; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-epub-writing-mode'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kSurrogate]; Other:
      TCSSPropertyID.kWebkitWritingMode; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-align-content'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAlignContent; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-align-items'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAlignItems; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-align-self'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kValidForPositionTry, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAlignSelf; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-animation'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kAnimation; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-animation-delay'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAnimationDelay; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-animation-direction'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAnimationDirection; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-animation-duration'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAnimationDuration; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-animation-fill-mode'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAnimationFillMode; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-animation-iteration-count'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAnimationIterationCount;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-animation-name'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAnimationName; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-animation-play-state'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kAnimationPlayState;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-animation-timing-function'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kAnimationTimingFunction; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: ','),
    (Name: '-webkit-backface-visibility'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBackfaceVisibility;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-background-clip'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBackgroundClip; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-background-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBackgroundOrigin; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-background-size'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForPageContext, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBackground,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBackgroundSize; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-border-bottom-left-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBottomLeftRadius;
      Group: TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kBottomLeft; Separator: #32),
    (Name: '-webkit-border-bottom-right-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderBottomRightRadius;
      Group: TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kBottomRight; Separator: #32),
    (Name: '-webkit-border-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderRadius; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-border-top-left-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderTopLeftRadius;
      Group: TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kTopLeft; Separator: #32),
    (Name: '-webkit-border-top-right-radius'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kBorder, TCSSPropertyFlag.kBorderRadius,
      TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBorderTopRightRadius;
      Group: TLogicalPropertyGroup.kBorderRadius; Side: TLogicalPropertySide.kTopRight; Separator: #32),
    (Name: '-webkit-box-shadow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor]; Other: TCSSPropertyID.kBoxShadow; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-box-sizing'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForPageContext,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kBoxSizing; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-clip-path'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kClipPath; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-count'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kColumnCount; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-gap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kColumnGap; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-rule'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kColumnRule; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-rule-color'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kColumnRuleColor; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-column-rule-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kColumnRuleStyle; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-rule-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kColumnRuleWidth; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-column-span'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kColumnSpan; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-column-width'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kColumnWidth; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-webkit-columns'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kColumns; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-filter'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kFilter; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-webkit-flex'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kFlex; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-flex-basis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kFlexBasis; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-flex-direction'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kFlexDirection; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-flex-flow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kFlexFlow; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-flex-grow'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kFlexGrow; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-flex-shrink'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kFlexShrink; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-flex-wrap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kFlexWrap; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-font-feature-settings'; Flags: [TCSSPropertyFlag.kDescriptor, TCSSPropertyFlag.kInherited,
      TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kFontFeatureSettings; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-hyphenate-character'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kHyphenateCharacter;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-justify-content'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kJustifyContent; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-opacity'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForFirstLetter, TCSSPropertyFlag.kValidForFirstLine, TCSSPropertyFlag.kValidForCue,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kAcceptsNumericLiteral];
      Other: TCSSPropertyID.kOpacity; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-webkit-order'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kOrder; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-perspective'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kPerspective; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-perspective-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kPerspectiveOrigin; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-shape-image-threshold'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kAcceptsNumericLiteral];
      Other: TCSSPropertyID.kShapeImageThreshold; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-shape-margin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kShapeMargin; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-shape-outside'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kShapeOutside; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-emphasis'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kTextEmphasis; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-text-emphasis-color'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForHighlight,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kIncludesCurrentColor];
      Other: TCSSPropertyID.kTextEmphasisColor; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-text-emphasis-position'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kTextEmphasisPosition; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-text-emphasis-style'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kTextEmphasisStyle; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: #32),
    (Name: '-webkit-text-size-adjust'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kInterpolable, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kTextSizeAdjust; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: '-webkit-transform'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kLayoutDependent]; Other:
      TCSSPropertyID.kTransform; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transform-origin'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent, TCSSPropertyFlag.kOverlapping,
      TCSSPropertyFlag.kLayoutDependent]; Other: TCSSPropertyID.kTransformOrigin; Group: TLogicalPropertyGroup.kNone;
      Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transform-style'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kTransformStyle; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transition'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kTransition; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transition-delay'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kTransitionDelay;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-transition-duration'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kTransitionDuration;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: ','),
    (Name: '-webkit-transition-property'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForMarker,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kTransitionProperty;
      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: '-webkit-transition-timing-function'; Flags: [TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kTransitionTimingFunction; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone;
      Separator: ','),
    (Name: '-webkit-user-select'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kUserSelect; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'word-wrap'; Flags: [TCSSPropertyFlag.kInherited, TCSSPropertyFlag.kAffectedByAll,
      TCSSPropertyFlag.kValidForMarker, TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kOverflowWrap; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator:
      #32),
    (Name: 'grid-column-gap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kAffectedByZoom, TCSSPropertyFlag.kIdempotent]; Other:
      TCSSPropertyID.kColumnGap; Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-row-gap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInterpolable,
      TCSSPropertyFlag.kValidForKeyframe, TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kRowGap; Group:
      TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32),
    (Name: 'grid-gap'; Flags: [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kValidForKeyframe,
      TCSSPropertyFlag.kIdempotent]; Other: TCSSPropertyID.kGap; Group: TLogicalPropertyGroup.kNone; Side:
      TLogicalPropertySide.kNone; Separator: #32));

  { sorted by name, with those only that are on }
  kCSSPropertiesByName: array[0..770] of TPropertyName = (
    (Name: '-epub-caption-side'; ID: TCSSPropertyID.kAliasEpubCaptionSide),
    (Name: '-epub-text-combine'; ID: TCSSPropertyID.kAliasEpubTextCombine),
    (Name: '-epub-text-emphasis'; ID: TCSSPropertyID.kAliasEpubTextEmphasis),
    (Name: '-epub-text-emphasis-color'; ID: TCSSPropertyID.kAliasEpubTextEmphasisColor),
    (Name: '-epub-text-emphasis-style'; ID: TCSSPropertyID.kAliasEpubTextEmphasisStyle),
    (Name: '-epub-text-orientation'; ID: TCSSPropertyID.kAliasEpubTextOrientation),
    (Name: '-epub-text-transform'; ID: TCSSPropertyID.kAliasEpubTextTransform),
    (Name: '-epub-word-break'; ID: TCSSPropertyID.kAliasEpubWordBreak),
    (Name: '-epub-writing-mode'; ID: TCSSPropertyID.kAliasEpubWritingMode),
    (Name: '-internal-align-content-block'; ID: TCSSPropertyID.kInternalAlignContentBlock),
    (Name: '-internal-empty-line-height'; ID: TCSSPropertyID.kInternalEmptyLineHeight),
    (Name: '-internal-font-size-delta'; ID: TCSSPropertyID.kInternalFontSizeDelta),
    (Name: '-internal-forced-background-color'; ID: TCSSPropertyID.kInternalForcedBackgroundColor),
    (Name: '-internal-forced-border-color'; ID: TCSSPropertyID.kInternalForcedBorderColor),
    (Name: '-internal-forced-color'; ID: TCSSPropertyID.kInternalForcedColor),
    (Name: '-internal-forced-outline-color'; ID: TCSSPropertyID.kInternalForcedOutlineColor),
    (Name: '-internal-forced-visited-color'; ID: TCSSPropertyID.kInternalForcedVisitedColor),
    (Name: '-internal-visited-background-color'; ID: TCSSPropertyID.kInternalVisitedBackgroundColor),
    (Name: '-internal-visited-border-block-end-color'; ID: TCSSPropertyID.kInternalVisitedBorderBlockEndColor),
    (Name: '-internal-visited-border-block-start-color'; ID: TCSSPropertyID.kInternalVisitedBorderBlockStartColor),
    (Name: '-internal-visited-border-bottom-color'; ID: TCSSPropertyID.kInternalVisitedBorderBottomColor),
    (Name: '-internal-visited-border-inline-end-color'; ID: TCSSPropertyID.kInternalVisitedBorderInlineEndColor),
    (Name: '-internal-visited-border-inline-start-color'; ID: TCSSPropertyID.kInternalVisitedBorderInlineStartColor),
    (Name: '-internal-visited-border-left-color'; ID: TCSSPropertyID.kInternalVisitedBorderLeftColor),
    (Name: '-internal-visited-border-right-color'; ID: TCSSPropertyID.kInternalVisitedBorderRightColor),
    (Name: '-internal-visited-border-top-color'; ID: TCSSPropertyID.kInternalVisitedBorderTopColor),
    (Name: '-internal-visited-caret-color'; ID: TCSSPropertyID.kInternalVisitedCaretColor),
    (Name: '-internal-visited-color'; ID: TCSSPropertyID.kInternalVisitedColor),
    (Name: '-internal-visited-column-rule-color'; ID: TCSSPropertyID.kInternalVisitedColumnRuleColor),
    (Name: '-internal-visited-fill'; ID: TCSSPropertyID.kInternalVisitedFill),
    (Name: '-internal-visited-outline-color'; ID: TCSSPropertyID.kInternalVisitedOutlineColor),
    (Name: '-internal-visited-stroke'; ID: TCSSPropertyID.kInternalVisitedStroke),
    (Name: '-internal-visited-text-decoration-color'; ID: TCSSPropertyID.kInternalVisitedTextDecorationColor),
    (Name: '-internal-visited-text-emphasis-color'; ID: TCSSPropertyID.kInternalVisitedTextEmphasisColor),
    (Name: '-internal-visited-text-fill-color'; ID: TCSSPropertyID.kInternalVisitedTextFillColor),
    (Name: '-internal-visited-text-stroke-color'; ID: TCSSPropertyID.kInternalVisitedTextStrokeColor),
    (Name: '-webkit-align-content'; ID: TCSSPropertyID.kAliasWebkitAlignContent),
    (Name: '-webkit-align-items'; ID: TCSSPropertyID.kAliasWebkitAlignItems),
    (Name: '-webkit-align-self'; ID: TCSSPropertyID.kAliasWebkitAlignSelf),
    (Name: '-webkit-animation'; ID: TCSSPropertyID.kAliasWebkitAnimation),
    (Name: '-webkit-animation-delay'; ID: TCSSPropertyID.kAliasWebkitAnimationDelay),
    (Name: '-webkit-animation-direction'; ID: TCSSPropertyID.kAliasWebkitAnimationDirection),
    (Name: '-webkit-animation-duration'; ID: TCSSPropertyID.kAliasWebkitAnimationDuration),
    (Name: '-webkit-animation-fill-mode'; ID: TCSSPropertyID.kAliasWebkitAnimationFillMode),
    (Name: '-webkit-animation-iteration-count'; ID: TCSSPropertyID.kAliasWebkitAnimationIterationCount),
    (Name: '-webkit-animation-name'; ID: TCSSPropertyID.kAliasWebkitAnimationName),
    (Name: '-webkit-animation-play-state'; ID: TCSSPropertyID.kAliasWebkitAnimationPlayState),
    (Name: '-webkit-animation-timing-function'; ID: TCSSPropertyID.kAliasWebkitAnimationTimingFunction),
    (Name: '-webkit-app-region'; ID: TCSSPropertyID.kAliasWebkitAppRegion),
    (Name: '-webkit-appearance'; ID: TCSSPropertyID.kAliasWebkitAppearance),
    (Name: '-webkit-backface-visibility'; ID: TCSSPropertyID.kAliasWebkitBackfaceVisibility),
    (Name: '-webkit-background-clip'; ID: TCSSPropertyID.kAliasWebkitBackgroundClip),
    (Name: '-webkit-background-origin'; ID: TCSSPropertyID.kAliasWebkitBackgroundOrigin),
    (Name: '-webkit-background-size'; ID: TCSSPropertyID.kAliasWebkitBackgroundSize),
    (Name: '-webkit-border-after'; ID: TCSSPropertyID.kAliasWebkitBorderAfter),
    (Name: '-webkit-border-after-color'; ID: TCSSPropertyID.kAliasWebkitBorderAfterColor),
    (Name: '-webkit-border-after-style'; ID: TCSSPropertyID.kAliasWebkitBorderAfterStyle),
    (Name: '-webkit-border-after-width'; ID: TCSSPropertyID.kAliasWebkitBorderAfterWidth),
    (Name: '-webkit-border-before'; ID: TCSSPropertyID.kAliasWebkitBorderBefore),
    (Name: '-webkit-border-before-color'; ID: TCSSPropertyID.kAliasWebkitBorderBeforeColor),
    (Name: '-webkit-border-before-style'; ID: TCSSPropertyID.kAliasWebkitBorderBeforeStyle),
    (Name: '-webkit-border-before-width'; ID: TCSSPropertyID.kAliasWebkitBorderBeforeWidth),
    (Name: '-webkit-border-bottom-left-radius'; ID: TCSSPropertyID.kAliasWebkitBorderBottomLeftRadius),
    (Name: '-webkit-border-bottom-right-radius'; ID: TCSSPropertyID.kAliasWebkitBorderBottomRightRadius),
    (Name: '-webkit-border-end'; ID: TCSSPropertyID.kAliasWebkitBorderEnd),
    (Name: '-webkit-border-end-color'; ID: TCSSPropertyID.kAliasWebkitBorderEndColor),
    (Name: '-webkit-border-end-style'; ID: TCSSPropertyID.kAliasWebkitBorderEndStyle),
    (Name: '-webkit-border-end-width'; ID: TCSSPropertyID.kAliasWebkitBorderEndWidth),
    (Name: '-webkit-border-horizontal-spacing'; ID: TCSSPropertyID.kWebkitBorderHorizontalSpacing),
    (Name: '-webkit-border-image'; ID: TCSSPropertyID.kWebkitBorderImage),
    (Name: '-webkit-border-radius'; ID: TCSSPropertyID.kAliasWebkitBorderRadius),
    (Name: '-webkit-border-start'; ID: TCSSPropertyID.kAliasWebkitBorderStart),
    (Name: '-webkit-border-start-color'; ID: TCSSPropertyID.kAliasWebkitBorderStartColor),
    (Name: '-webkit-border-start-style'; ID: TCSSPropertyID.kAliasWebkitBorderStartStyle),
    (Name: '-webkit-border-start-width'; ID: TCSSPropertyID.kAliasWebkitBorderStartWidth),
    (Name: '-webkit-border-top-left-radius'; ID: TCSSPropertyID.kAliasWebkitBorderTopLeftRadius),
    (Name: '-webkit-border-top-right-radius'; ID: TCSSPropertyID.kAliasWebkitBorderTopRightRadius),
    (Name: '-webkit-border-vertical-spacing'; ID: TCSSPropertyID.kWebkitBorderVerticalSpacing),
    (Name: '-webkit-box-align'; ID: TCSSPropertyID.kWebkitBoxAlign),
    (Name: '-webkit-box-decoration-break'; ID: TCSSPropertyID.kWebkitBoxDecorationBreak),
    (Name: '-webkit-box-direction'; ID: TCSSPropertyID.kWebkitBoxDirection),
    (Name: '-webkit-box-flex'; ID: TCSSPropertyID.kWebkitBoxFlex),
    (Name: '-webkit-box-ordinal-group'; ID: TCSSPropertyID.kWebkitBoxOrdinalGroup),
    (Name: '-webkit-box-orient'; ID: TCSSPropertyID.kWebkitBoxOrient),
    (Name: '-webkit-box-pack'; ID: TCSSPropertyID.kWebkitBoxPack),
    (Name: '-webkit-box-reflect'; ID: TCSSPropertyID.kWebkitBoxReflect),
    (Name: '-webkit-box-shadow'; ID: TCSSPropertyID.kAliasWebkitBoxShadow),
    (Name: '-webkit-box-sizing'; ID: TCSSPropertyID.kAliasWebkitBoxSizing),
    (Name: '-webkit-clip-path'; ID: TCSSPropertyID.kAliasWebkitClipPath),
    (Name: '-webkit-column-break-after'; ID: TCSSPropertyID.kWebkitColumnBreakAfter),
    (Name: '-webkit-column-break-before'; ID: TCSSPropertyID.kWebkitColumnBreakBefore),
    (Name: '-webkit-column-break-inside'; ID: TCSSPropertyID.kWebkitColumnBreakInside),
    (Name: '-webkit-column-count'; ID: TCSSPropertyID.kAliasWebkitColumnCount),
    (Name: '-webkit-column-gap'; ID: TCSSPropertyID.kAliasWebkitColumnGap),
    (Name: '-webkit-column-rule'; ID: TCSSPropertyID.kAliasWebkitColumnRule),
    (Name: '-webkit-column-rule-color'; ID: TCSSPropertyID.kAliasWebkitColumnRuleColor),
    (Name: '-webkit-column-rule-style'; ID: TCSSPropertyID.kAliasWebkitColumnRuleStyle),
    (Name: '-webkit-column-rule-width'; ID: TCSSPropertyID.kAliasWebkitColumnRuleWidth),
    (Name: '-webkit-column-span'; ID: TCSSPropertyID.kAliasWebkitColumnSpan),
    (Name: '-webkit-column-width'; ID: TCSSPropertyID.kAliasWebkitColumnWidth),
    (Name: '-webkit-columns'; ID: TCSSPropertyID.kAliasWebkitColumns),
    (Name: '-webkit-filter'; ID: TCSSPropertyID.kAliasWebkitFilter),
    (Name: '-webkit-flex'; ID: TCSSPropertyID.kAliasWebkitFlex),
    (Name: '-webkit-flex-basis'; ID: TCSSPropertyID.kAliasWebkitFlexBasis),
    (Name: '-webkit-flex-direction'; ID: TCSSPropertyID.kAliasWebkitFlexDirection),
    (Name: '-webkit-flex-flow'; ID: TCSSPropertyID.kAliasWebkitFlexFlow),
    (Name: '-webkit-flex-grow'; ID: TCSSPropertyID.kAliasWebkitFlexGrow),
    (Name: '-webkit-flex-shrink'; ID: TCSSPropertyID.kAliasWebkitFlexShrink),
    (Name: '-webkit-flex-wrap'; ID: TCSSPropertyID.kAliasWebkitFlexWrap),
    (Name: '-webkit-font-feature-settings'; ID: TCSSPropertyID.kAliasWebkitFontFeatureSettings),
    (Name: '-webkit-font-smoothing'; ID: TCSSPropertyID.kWebkitFontSmoothing),
    (Name: '-webkit-hyphenate-character'; ID: TCSSPropertyID.kAliasWebkitHyphenateCharacter),
    (Name: '-webkit-justify-content'; ID: TCSSPropertyID.kAliasWebkitJustifyContent),
    (Name: '-webkit-line-break'; ID: TCSSPropertyID.kWebkitLineBreak),
    (Name: '-webkit-line-clamp'; ID: TCSSPropertyID.kWebkitLineClamp),
    (Name: '-webkit-locale'; ID: TCSSPropertyID.kWebkitLocale),
    (Name: '-webkit-logical-height'; ID: TCSSPropertyID.kAliasWebkitLogicalHeight),
    (Name: '-webkit-logical-width'; ID: TCSSPropertyID.kAliasWebkitLogicalWidth),
    (Name: '-webkit-margin-after'; ID: TCSSPropertyID.kAliasWebkitMarginAfter),
    (Name: '-webkit-margin-before'; ID: TCSSPropertyID.kAliasWebkitMarginBefore),
    (Name: '-webkit-margin-end'; ID: TCSSPropertyID.kAliasWebkitMarginEnd),
    (Name: '-webkit-margin-start'; ID: TCSSPropertyID.kAliasWebkitMarginStart),
    (Name: '-webkit-mask'; ID: TCSSPropertyID.kAliasWebkitMask),
    (Name: '-webkit-mask-box-image'; ID: TCSSPropertyID.kWebkitMaskBoxImage),
    (Name: '-webkit-mask-box-image-outset'; ID: TCSSPropertyID.kWebkitMaskBoxImageOutset),
    (Name: '-webkit-mask-box-image-repeat'; ID: TCSSPropertyID.kWebkitMaskBoxImageRepeat),
    (Name: '-webkit-mask-box-image-slice'; ID: TCSSPropertyID.kWebkitMaskBoxImageSlice),
    (Name: '-webkit-mask-box-image-source'; ID: TCSSPropertyID.kWebkitMaskBoxImageSource),
    (Name: '-webkit-mask-box-image-width'; ID: TCSSPropertyID.kWebkitMaskBoxImageWidth),
    (Name: '-webkit-mask-clip'; ID: TCSSPropertyID.kAliasWebkitMaskClip),
    (Name: '-webkit-mask-composite'; ID: TCSSPropertyID.kAliasWebkitMaskComposite),
    (Name: '-webkit-mask-image'; ID: TCSSPropertyID.kAliasWebkitMaskImage),
    (Name: '-webkit-mask-origin'; ID: TCSSPropertyID.kAliasWebkitMaskOrigin),
    (Name: '-webkit-mask-position'; ID: TCSSPropertyID.kAliasWebkitMaskPosition),
    (Name: '-webkit-mask-position-x'; ID: TCSSPropertyID.kWebkitMaskPositionX),
    (Name: '-webkit-mask-position-y'; ID: TCSSPropertyID.kWebkitMaskPositionY),
    (Name: '-webkit-mask-repeat'; ID: TCSSPropertyID.kAliasWebkitMaskRepeat),
    (Name: '-webkit-mask-size'; ID: TCSSPropertyID.kAliasWebkitMaskSize),
    (Name: '-webkit-max-logical-height'; ID: TCSSPropertyID.kAliasWebkitMaxLogicalHeight),
    (Name: '-webkit-max-logical-width'; ID: TCSSPropertyID.kAliasWebkitMaxLogicalWidth),
    (Name: '-webkit-min-logical-height'; ID: TCSSPropertyID.kAliasWebkitMinLogicalHeight),
    (Name: '-webkit-min-logical-width'; ID: TCSSPropertyID.kAliasWebkitMinLogicalWidth),
    (Name: '-webkit-opacity'; ID: TCSSPropertyID.kAliasWebkitOpacity),
    (Name: '-webkit-order'; ID: TCSSPropertyID.kAliasWebkitOrder),
    (Name: '-webkit-padding-after'; ID: TCSSPropertyID.kAliasWebkitPaddingAfter),
    (Name: '-webkit-padding-before'; ID: TCSSPropertyID.kAliasWebkitPaddingBefore),
    (Name: '-webkit-padding-end'; ID: TCSSPropertyID.kAliasWebkitPaddingEnd),
    (Name: '-webkit-padding-start'; ID: TCSSPropertyID.kAliasWebkitPaddingStart),
    (Name: '-webkit-perspective'; ID: TCSSPropertyID.kAliasWebkitPerspective),
    (Name: '-webkit-perspective-origin'; ID: TCSSPropertyID.kAliasWebkitPerspectiveOrigin),
    (Name: '-webkit-perspective-origin-x'; ID: TCSSPropertyID.kWebkitPerspectiveOriginX),
    (Name: '-webkit-perspective-origin-y'; ID: TCSSPropertyID.kWebkitPerspectiveOriginY),
    (Name: '-webkit-print-color-adjust'; ID: TCSSPropertyID.kAliasWebkitPrintColorAdjust),
    (Name: '-webkit-rtl-ordering'; ID: TCSSPropertyID.kWebkitRtlOrdering),
    (Name: '-webkit-ruby-position'; ID: TCSSPropertyID.kWebkitRubyPosition),
    (Name: '-webkit-shape-image-threshold'; ID: TCSSPropertyID.kAliasWebkitShapeImageThreshold),
    (Name: '-webkit-shape-margin'; ID: TCSSPropertyID.kAliasWebkitShapeMargin),
    (Name: '-webkit-shape-outside'; ID: TCSSPropertyID.kAliasWebkitShapeOutside),
    (Name: '-webkit-tap-highlight-color'; ID: TCSSPropertyID.kWebkitTapHighlightColor),
    (Name: '-webkit-text-combine'; ID: TCSSPropertyID.kWebkitTextCombine),
    (Name: '-webkit-text-decorations-in-effect'; ID: TCSSPropertyID.kWebkitTextDecorationsInEffect),
    (Name: '-webkit-text-emphasis'; ID: TCSSPropertyID.kAliasWebkitTextEmphasis),
    (Name: '-webkit-text-emphasis-color'; ID: TCSSPropertyID.kAliasWebkitTextEmphasisColor),
    (Name: '-webkit-text-emphasis-position'; ID: TCSSPropertyID.kAliasWebkitTextEmphasisPosition),
    (Name: '-webkit-text-emphasis-style'; ID: TCSSPropertyID.kAliasWebkitTextEmphasisStyle),
    (Name: '-webkit-text-fill-color'; ID: TCSSPropertyID.kWebkitTextFillColor),
    (Name: '-webkit-text-orientation'; ID: TCSSPropertyID.kWebkitTextOrientation),
    (Name: '-webkit-text-security'; ID: TCSSPropertyID.kWebkitTextSecurity),
    (Name: '-webkit-text-size-adjust'; ID: TCSSPropertyID.kAliasWebkitTextSizeAdjust),
    (Name: '-webkit-text-stroke'; ID: TCSSPropertyID.kWebkitTextStroke),
    (Name: '-webkit-text-stroke-color'; ID: TCSSPropertyID.kWebkitTextStrokeColor),
    (Name: '-webkit-text-stroke-width'; ID: TCSSPropertyID.kWebkitTextStrokeWidth),
    (Name: '-webkit-transform'; ID: TCSSPropertyID.kAliasWebkitTransform),
    (Name: '-webkit-transform-origin'; ID: TCSSPropertyID.kAliasWebkitTransformOrigin),
    (Name: '-webkit-transform-origin-x'; ID: TCSSPropertyID.kWebkitTransformOriginX),
    (Name: '-webkit-transform-origin-y'; ID: TCSSPropertyID.kWebkitTransformOriginY),
    (Name: '-webkit-transform-origin-z'; ID: TCSSPropertyID.kWebkitTransformOriginZ),
    (Name: '-webkit-transform-style'; ID: TCSSPropertyID.kAliasWebkitTransformStyle),
    (Name: '-webkit-transition'; ID: TCSSPropertyID.kAliasWebkitTransition),
    (Name: '-webkit-transition-delay'; ID: TCSSPropertyID.kAliasWebkitTransitionDelay),
    (Name: '-webkit-transition-duration'; ID: TCSSPropertyID.kAliasWebkitTransitionDuration),
    (Name: '-webkit-transition-property'; ID: TCSSPropertyID.kAliasWebkitTransitionProperty),
    (Name: '-webkit-transition-timing-function'; ID: TCSSPropertyID.kAliasWebkitTransitionTimingFunction),
    (Name: '-webkit-user-drag'; ID: TCSSPropertyID.kWebkitUserDrag),
    (Name: '-webkit-user-modify'; ID: TCSSPropertyID.kWebkitUserModify),
    (Name: '-webkit-user-select'; ID: TCSSPropertyID.kAliasWebkitUserSelect),
    (Name: '-webkit-writing-mode'; ID: TCSSPropertyID.kWebkitWritingMode),
    (Name: 'accent-color'; ID: TCSSPropertyID.kAccentColor),
    (Name: 'additive-symbols'; ID: TCSSPropertyID.kAdditiveSymbols),
    (Name: 'align-content'; ID: TCSSPropertyID.kAlignContent),
    (Name: 'align-items'; ID: TCSSPropertyID.kAlignItems),
    (Name: 'align-self'; ID: TCSSPropertyID.kAlignSelf),
    (Name: 'alignment-baseline'; ID: TCSSPropertyID.kAlignmentBaseline),
    (Name: 'all'; ID: TCSSPropertyID.kAll),
    (Name: 'anchor-name'; ID: TCSSPropertyID.kAnchorName),
    (Name: 'anchor-scope'; ID: TCSSPropertyID.kAnchorScope),
    (Name: 'animation'; ID: TCSSPropertyID.kAnimation),
    (Name: 'animation-composition'; ID: TCSSPropertyID.kAnimationComposition),
    (Name: 'animation-delay'; ID: TCSSPropertyID.kAnimationDelay),
    (Name: 'animation-direction'; ID: TCSSPropertyID.kAnimationDirection),
    (Name: 'animation-duration'; ID: TCSSPropertyID.kAnimationDuration),
    (Name: 'animation-fill-mode'; ID: TCSSPropertyID.kAnimationFillMode),
    (Name: 'animation-iteration-count'; ID: TCSSPropertyID.kAnimationIterationCount),
    (Name: 'animation-name'; ID: TCSSPropertyID.kAnimationName),
    (Name: 'animation-play-state'; ID: TCSSPropertyID.kAnimationPlayState),
    (Name: 'animation-range'; ID: TCSSPropertyID.kAnimationRange),
    (Name: 'animation-range-end'; ID: TCSSPropertyID.kAnimationRangeEnd),
    (Name: 'animation-range-start'; ID: TCSSPropertyID.kAnimationRangeStart),
    (Name: 'animation-timeline'; ID: TCSSPropertyID.kAnimationTimeline),
    (Name: 'animation-timing-function'; ID: TCSSPropertyID.kAnimationTimingFunction),
    (Name: 'animation-trigger'; ID: TCSSPropertyID.kAnimationTrigger),
    (Name: 'app-region'; ID: TCSSPropertyID.kAppRegion),
    (Name: 'appearance'; ID: TCSSPropertyID.kAppearance),
    (Name: 'ascent-override'; ID: TCSSPropertyID.kAscentOverride),
    (Name: 'aspect-ratio'; ID: TCSSPropertyID.kAspectRatio),
    (Name: 'backdrop-filter'; ID: TCSSPropertyID.kBackdropFilter),
    (Name: 'backface-visibility'; ID: TCSSPropertyID.kBackfaceVisibility),
    (Name: 'background'; ID: TCSSPropertyID.kBackground),
    (Name: 'background-attachment'; ID: TCSSPropertyID.kBackgroundAttachment),
    (Name: 'background-blend-mode'; ID: TCSSPropertyID.kBackgroundBlendMode),
    (Name: 'background-clip'; ID: TCSSPropertyID.kBackgroundClip),
    (Name: 'background-color'; ID: TCSSPropertyID.kBackgroundColor),
    (Name: 'background-image'; ID: TCSSPropertyID.kBackgroundImage),
    (Name: 'background-origin'; ID: TCSSPropertyID.kBackgroundOrigin),
    (Name: 'background-position'; ID: TCSSPropertyID.kBackgroundPosition),
    (Name: 'background-position-x'; ID: TCSSPropertyID.kBackgroundPositionX),
    (Name: 'background-position-y'; ID: TCSSPropertyID.kBackgroundPositionY),
    (Name: 'background-repeat'; ID: TCSSPropertyID.kBackgroundRepeat),
    (Name: 'background-size'; ID: TCSSPropertyID.kBackgroundSize),
    (Name: 'base-palette'; ID: TCSSPropertyID.kBasePalette),
    (Name: 'baseline-shift'; ID: TCSSPropertyID.kBaselineShift),
    (Name: 'baseline-source'; ID: TCSSPropertyID.kBaselineSource),
    (Name: 'block-size'; ID: TCSSPropertyID.kBlockSize),
    (Name: 'border'; ID: TCSSPropertyID.kBorder),
    (Name: 'border-block'; ID: TCSSPropertyID.kBorderBlock),
    (Name: 'border-block-color'; ID: TCSSPropertyID.kBorderBlockColor),
    (Name: 'border-block-end'; ID: TCSSPropertyID.kBorderBlockEnd),
    (Name: 'border-block-end-color'; ID: TCSSPropertyID.kBorderBlockEndColor),
    (Name: 'border-block-end-style'; ID: TCSSPropertyID.kBorderBlockEndStyle),
    (Name: 'border-block-end-width'; ID: TCSSPropertyID.kBorderBlockEndWidth),
    (Name: 'border-block-start'; ID: TCSSPropertyID.kBorderBlockStart),
    (Name: 'border-block-start-color'; ID: TCSSPropertyID.kBorderBlockStartColor),
    (Name: 'border-block-start-style'; ID: TCSSPropertyID.kBorderBlockStartStyle),
    (Name: 'border-block-start-width'; ID: TCSSPropertyID.kBorderBlockStartWidth),
    (Name: 'border-block-style'; ID: TCSSPropertyID.kBorderBlockStyle),
    (Name: 'border-block-width'; ID: TCSSPropertyID.kBorderBlockWidth),
    (Name: 'border-bottom'; ID: TCSSPropertyID.kBorderBottom),
    (Name: 'border-bottom-color'; ID: TCSSPropertyID.kBorderBottomColor),
    (Name: 'border-bottom-left-radius'; ID: TCSSPropertyID.kBorderBottomLeftRadius),
    (Name: 'border-bottom-right-radius'; ID: TCSSPropertyID.kBorderBottomRightRadius),
    (Name: 'border-bottom-style'; ID: TCSSPropertyID.kBorderBottomStyle),
    (Name: 'border-bottom-width'; ID: TCSSPropertyID.kBorderBottomWidth),
    (Name: 'border-collapse'; ID: TCSSPropertyID.kBorderCollapse),
    (Name: 'border-color'; ID: TCSSPropertyID.kBorderColor),
    (Name: 'border-end-end-radius'; ID: TCSSPropertyID.kBorderEndEndRadius),
    (Name: 'border-end-start-radius'; ID: TCSSPropertyID.kBorderEndStartRadius),
    (Name: 'border-image'; ID: TCSSPropertyID.kBorderImage),
    (Name: 'border-image-outset'; ID: TCSSPropertyID.kBorderImageOutset),
    (Name: 'border-image-repeat'; ID: TCSSPropertyID.kBorderImageRepeat),
    (Name: 'border-image-slice'; ID: TCSSPropertyID.kBorderImageSlice),
    (Name: 'border-image-source'; ID: TCSSPropertyID.kBorderImageSource),
    (Name: 'border-image-width'; ID: TCSSPropertyID.kBorderImageWidth),
    (Name: 'border-inline'; ID: TCSSPropertyID.kBorderInline),
    (Name: 'border-inline-color'; ID: TCSSPropertyID.kBorderInlineColor),
    (Name: 'border-inline-end'; ID: TCSSPropertyID.kBorderInlineEnd),
    (Name: 'border-inline-end-color'; ID: TCSSPropertyID.kBorderInlineEndColor),
    (Name: 'border-inline-end-style'; ID: TCSSPropertyID.kBorderInlineEndStyle),
    (Name: 'border-inline-end-width'; ID: TCSSPropertyID.kBorderInlineEndWidth),
    (Name: 'border-inline-start'; ID: TCSSPropertyID.kBorderInlineStart),
    (Name: 'border-inline-start-color'; ID: TCSSPropertyID.kBorderInlineStartColor),
    (Name: 'border-inline-start-style'; ID: TCSSPropertyID.kBorderInlineStartStyle),
    (Name: 'border-inline-start-width'; ID: TCSSPropertyID.kBorderInlineStartWidth),
    (Name: 'border-inline-style'; ID: TCSSPropertyID.kBorderInlineStyle),
    (Name: 'border-inline-width'; ID: TCSSPropertyID.kBorderInlineWidth),
    (Name: 'border-left'; ID: TCSSPropertyID.kBorderLeft),
    (Name: 'border-left-color'; ID: TCSSPropertyID.kBorderLeftColor),
    (Name: 'border-left-style'; ID: TCSSPropertyID.kBorderLeftStyle),
    (Name: 'border-left-width'; ID: TCSSPropertyID.kBorderLeftWidth),
    (Name: 'border-radius'; ID: TCSSPropertyID.kBorderRadius),
    (Name: 'border-right'; ID: TCSSPropertyID.kBorderRight),
    (Name: 'border-right-color'; ID: TCSSPropertyID.kBorderRightColor),
    (Name: 'border-right-style'; ID: TCSSPropertyID.kBorderRightStyle),
    (Name: 'border-right-width'; ID: TCSSPropertyID.kBorderRightWidth),
    (Name: 'border-shape'; ID: TCSSPropertyID.kBorderShape),
    (Name: 'border-spacing'; ID: TCSSPropertyID.kBorderSpacing),
    (Name: 'border-start-end-radius'; ID: TCSSPropertyID.kBorderStartEndRadius),
    (Name: 'border-start-start-radius'; ID: TCSSPropertyID.kBorderStartStartRadius),
    (Name: 'border-style'; ID: TCSSPropertyID.kBorderStyle),
    (Name: 'border-top'; ID: TCSSPropertyID.kBorderTop),
    (Name: 'border-top-color'; ID: TCSSPropertyID.kBorderTopColor),
    (Name: 'border-top-left-radius'; ID: TCSSPropertyID.kBorderTopLeftRadius),
    (Name: 'border-top-right-radius'; ID: TCSSPropertyID.kBorderTopRightRadius),
    (Name: 'border-top-style'; ID: TCSSPropertyID.kBorderTopStyle),
    (Name: 'border-top-width'; ID: TCSSPropertyID.kBorderTopWidth),
    (Name: 'border-width'; ID: TCSSPropertyID.kBorderWidth),
    (Name: 'bottom'; ID: TCSSPropertyID.kBottom),
    (Name: 'box-decoration-break'; ID: TCSSPropertyID.kBoxDecorationBreak),
    (Name: 'box-shadow'; ID: TCSSPropertyID.kBoxShadow),
    (Name: 'box-sizing'; ID: TCSSPropertyID.kBoxSizing),
    (Name: 'break-after'; ID: TCSSPropertyID.kBreakAfter),
    (Name: 'break-before'; ID: TCSSPropertyID.kBreakBefore),
    (Name: 'break-inside'; ID: TCSSPropertyID.kBreakInside),
    (Name: 'buffered-rendering'; ID: TCSSPropertyID.kBufferedRendering),
    (Name: 'caption-side'; ID: TCSSPropertyID.kCaptionSide),
    (Name: 'caret-animation'; ID: TCSSPropertyID.kCaretAnimation),
    (Name: 'caret-color'; ID: TCSSPropertyID.kCaretColor),
    (Name: 'caret-shape'; ID: TCSSPropertyID.kCaretShape),
    (Name: 'clear'; ID: TCSSPropertyID.kClear),
    (Name: 'clip'; ID: TCSSPropertyID.kClip),
    (Name: 'clip-path'; ID: TCSSPropertyID.kClipPath),
    (Name: 'clip-rule'; ID: TCSSPropertyID.kClipRule),
    (Name: 'color'; ID: TCSSPropertyID.kColor),
    (Name: 'color-interpolation'; ID: TCSSPropertyID.kColorInterpolation),
    (Name: 'color-interpolation-filters'; ID: TCSSPropertyID.kColorInterpolationFilters),
    (Name: 'color-rendering'; ID: TCSSPropertyID.kColorRendering),
    (Name: 'color-scheme'; ID: TCSSPropertyID.kColorScheme),
    (Name: 'column-count'; ID: TCSSPropertyID.kColumnCount),
    (Name: 'column-fill'; ID: TCSSPropertyID.kColumnFill),
    (Name: 'column-gap'; ID: TCSSPropertyID.kColumnGap),
    (Name: 'column-height'; ID: TCSSPropertyID.kColumnHeight),
    (Name: 'column-rule'; ID: TCSSPropertyID.kColumnRule),
    (Name: 'column-rule-break'; ID: TCSSPropertyID.kColumnRuleBreak),
    (Name: 'column-rule-color'; ID: TCSSPropertyID.kColumnRuleColor),
    (Name: 'column-rule-inset'; ID: TCSSPropertyID.kColumnRuleInset),
    (Name: 'column-rule-inset-cap'; ID: TCSSPropertyID.kColumnRuleInsetCap),
    (Name: 'column-rule-inset-cap-end'; ID: TCSSPropertyID.kColumnRuleInsetCapEnd),
    (Name: 'column-rule-inset-cap-start'; ID: TCSSPropertyID.kColumnRuleInsetCapStart),
    (Name: 'column-rule-inset-end'; ID: TCSSPropertyID.kColumnRuleInsetEnd),
    (Name: 'column-rule-inset-junction'; ID: TCSSPropertyID.kColumnRuleInsetJunction),
    (Name: 'column-rule-inset-junction-end'; ID: TCSSPropertyID.kColumnRuleInsetJunctionEnd),
    (Name: 'column-rule-inset-junction-start'; ID: TCSSPropertyID.kColumnRuleInsetJunctionStart),
    (Name: 'column-rule-inset-start'; ID: TCSSPropertyID.kColumnRuleInsetStart),
    (Name: 'column-rule-style'; ID: TCSSPropertyID.kColumnRuleStyle),
    (Name: 'column-rule-visibility-items'; ID: TCSSPropertyID.kColumnRuleVisibilityItems),
    (Name: 'column-rule-width'; ID: TCSSPropertyID.kColumnRuleWidth),
    (Name: 'column-span'; ID: TCSSPropertyID.kColumnSpan),
    (Name: 'column-width'; ID: TCSSPropertyID.kColumnWidth),
    (Name: 'column-wrap'; ID: TCSSPropertyID.kColumnWrap),
    (Name: 'columns'; ID: TCSSPropertyID.kColumns),
    (Name: 'contain'; ID: TCSSPropertyID.kContain),
    (Name: 'contain-intrinsic-block-size'; ID: TCSSPropertyID.kContainIntrinsicBlockSize),
    (Name: 'contain-intrinsic-height'; ID: TCSSPropertyID.kContainIntrinsicHeight),
    (Name: 'contain-intrinsic-inline-size'; ID: TCSSPropertyID.kContainIntrinsicInlineSize),
    (Name: 'contain-intrinsic-size'; ID: TCSSPropertyID.kContainIntrinsicSize),
    (Name: 'contain-intrinsic-width'; ID: TCSSPropertyID.kContainIntrinsicWidth),
    (Name: 'container'; ID: TCSSPropertyID.kContainer),
    (Name: 'container-name'; ID: TCSSPropertyID.kContainerName),
    (Name: 'container-type'; ID: TCSSPropertyID.kContainerType),
    (Name: 'content'; ID: TCSSPropertyID.kContent),
    (Name: 'content-visibility'; ID: TCSSPropertyID.kContentVisibility),
    (Name: 'corner-block-end-shape'; ID: TCSSPropertyID.kCornerBlockEndShape),
    (Name: 'corner-block-start-shape'; ID: TCSSPropertyID.kCornerBlockStartShape),
    (Name: 'corner-bottom-left-shape'; ID: TCSSPropertyID.kCornerBottomLeftShape),
    (Name: 'corner-bottom-right-shape'; ID: TCSSPropertyID.kCornerBottomRightShape),
    (Name: 'corner-bottom-shape'; ID: TCSSPropertyID.kCornerBottomShape),
    (Name: 'corner-end-end-shape'; ID: TCSSPropertyID.kCornerEndEndShape),
    (Name: 'corner-end-start-shape'; ID: TCSSPropertyID.kCornerEndStartShape),
    (Name: 'corner-inline-end-shape'; ID: TCSSPropertyID.kCornerInlineEndShape),
    (Name: 'corner-inline-start-shape'; ID: TCSSPropertyID.kCornerInlineStartShape),
    (Name: 'corner-left-shape'; ID: TCSSPropertyID.kCornerLeftShape),
    (Name: 'corner-right-shape'; ID: TCSSPropertyID.kCornerRightShape),
    (Name: 'corner-shape'; ID: TCSSPropertyID.kCornerShape),
    (Name: 'corner-start-end-shape'; ID: TCSSPropertyID.kCornerStartEndShape),
    (Name: 'corner-start-start-shape'; ID: TCSSPropertyID.kCornerStartStartShape),
    (Name: 'corner-top-left-shape'; ID: TCSSPropertyID.kCornerTopLeftShape),
    (Name: 'corner-top-right-shape'; ID: TCSSPropertyID.kCornerTopRightShape),
    (Name: 'corner-top-shape'; ID: TCSSPropertyID.kCornerTopShape),
    (Name: 'counter-increment'; ID: TCSSPropertyID.kCounterIncrement),
    (Name: 'counter-reset'; ID: TCSSPropertyID.kCounterReset),
    (Name: 'counter-set'; ID: TCSSPropertyID.kCounterSet),
    (Name: 'cursor'; ID: TCSSPropertyID.kCursor),
    (Name: 'cx'; ID: TCSSPropertyID.kCx),
    (Name: 'cy'; ID: TCSSPropertyID.kCy),
    (Name: 'd'; ID: TCSSPropertyID.kD),
    (Name: 'descent-override'; ID: TCSSPropertyID.kDescentOverride),
    (Name: 'direction'; ID: TCSSPropertyID.kDirection),
    (Name: 'display'; ID: TCSSPropertyID.kDisplay),
    (Name: 'dominant-baseline'; ID: TCSSPropertyID.kDominantBaseline),
    (Name: 'dynamic-range-limit'; ID: TCSSPropertyID.kDynamicRangeLimit),
    (Name: 'empty-cells'; ID: TCSSPropertyID.kEmptyCells),
    (Name: 'fallback'; ID: TCSSPropertyID.kFallback),
    (Name: 'field-sizing'; ID: TCSSPropertyID.kFieldSizing),
    (Name: 'fill'; ID: TCSSPropertyID.kFill),
    (Name: 'fill-opacity'; ID: TCSSPropertyID.kFillOpacity),
    (Name: 'fill-rule'; ID: TCSSPropertyID.kFillRule),
    (Name: 'filter'; ID: TCSSPropertyID.kFilter),
    (Name: 'flex'; ID: TCSSPropertyID.kFlex),
    (Name: 'flex-basis'; ID: TCSSPropertyID.kFlexBasis),
    (Name: 'flex-direction'; ID: TCSSPropertyID.kFlexDirection),
    (Name: 'flex-flow'; ID: TCSSPropertyID.kFlexFlow),
    (Name: 'flex-grow'; ID: TCSSPropertyID.kFlexGrow),
    (Name: 'flex-line-count'; ID: TCSSPropertyID.kFlexLineCount),
    (Name: 'flex-shrink'; ID: TCSSPropertyID.kFlexShrink),
    (Name: 'flex-wrap'; ID: TCSSPropertyID.kFlexWrap),
    (Name: 'float'; ID: TCSSPropertyID.kFloat),
    (Name: 'flood-color'; ID: TCSSPropertyID.kFloodColor),
    (Name: 'flood-opacity'; ID: TCSSPropertyID.kFloodOpacity),
    (Name: 'font'; ID: TCSSPropertyID.kFont),
    (Name: 'font-display'; ID: TCSSPropertyID.kFontDisplay),
    (Name: 'font-family'; ID: TCSSPropertyID.kFontFamily),
    (Name: 'font-feature-settings'; ID: TCSSPropertyID.kFontFeatureSettings),
    (Name: 'font-kerning'; ID: TCSSPropertyID.kFontKerning),
    (Name: 'font-language-override'; ID: TCSSPropertyID.kFontLanguageOverride),
    (Name: 'font-optical-sizing'; ID: TCSSPropertyID.kFontOpticalSizing),
    (Name: 'font-palette'; ID: TCSSPropertyID.kFontPalette),
    (Name: 'font-size'; ID: TCSSPropertyID.kFontSize),
    (Name: 'font-size-adjust'; ID: TCSSPropertyID.kFontSizeAdjust),
    (Name: 'font-stretch'; ID: TCSSPropertyID.kFontStretch),
    (Name: 'font-style'; ID: TCSSPropertyID.kFontStyle),
    (Name: 'font-synthesis'; ID: TCSSPropertyID.kFontSynthesis),
    (Name: 'font-synthesis-small-caps'; ID: TCSSPropertyID.kFontSynthesisSmallCaps),
    (Name: 'font-synthesis-style'; ID: TCSSPropertyID.kFontSynthesisStyle),
    (Name: 'font-synthesis-weight'; ID: TCSSPropertyID.kFontSynthesisWeight),
    (Name: 'font-variant'; ID: TCSSPropertyID.kFontVariant),
    (Name: 'font-variant-alternates'; ID: TCSSPropertyID.kFontVariantAlternates),
    (Name: 'font-variant-caps'; ID: TCSSPropertyID.kFontVariantCaps),
    (Name: 'font-variant-east-asian'; ID: TCSSPropertyID.kFontVariantEastAsian),
    (Name: 'font-variant-emoji'; ID: TCSSPropertyID.kFontVariantEmoji),
    (Name: 'font-variant-ligatures'; ID: TCSSPropertyID.kFontVariantLigatures),
    (Name: 'font-variant-numeric'; ID: TCSSPropertyID.kFontVariantNumeric),
    (Name: 'font-variant-position'; ID: TCSSPropertyID.kFontVariantPosition),
    (Name: 'font-variation-settings'; ID: TCSSPropertyID.kFontVariationSettings),
    (Name: 'font-weight'; ID: TCSSPropertyID.kFontWeight),
    (Name: 'forced-color-adjust'; ID: TCSSPropertyID.kForcedColorAdjust),
    (Name: 'gap'; ID: TCSSPropertyID.kGap),
    (Name: 'grid'; ID: TCSSPropertyID.kGrid),
    (Name: 'grid-area'; ID: TCSSPropertyID.kGridArea),
    (Name: 'grid-auto-columns'; ID: TCSSPropertyID.kGridAutoColumns),
    (Name: 'grid-auto-flow'; ID: TCSSPropertyID.kGridAutoFlow),
    (Name: 'grid-auto-rows'; ID: TCSSPropertyID.kGridAutoRows),
    (Name: 'grid-column'; ID: TCSSPropertyID.kGridColumn),
    (Name: 'grid-column-end'; ID: TCSSPropertyID.kGridColumnEnd),
    (Name: 'grid-column-gap'; ID: TCSSPropertyID.kAliasGridColumnGap),
    (Name: 'grid-column-start'; ID: TCSSPropertyID.kGridColumnStart),
    (Name: 'grid-gap'; ID: TCSSPropertyID.kAliasGridGap),
    (Name: 'grid-row'; ID: TCSSPropertyID.kGridRow),
    (Name: 'grid-row-end'; ID: TCSSPropertyID.kGridRowEnd),
    (Name: 'grid-row-gap'; ID: TCSSPropertyID.kAliasGridRowGap),
    (Name: 'grid-row-start'; ID: TCSSPropertyID.kGridRowStart),
    (Name: 'grid-template'; ID: TCSSPropertyID.kGridTemplate),
    (Name: 'grid-template-areas'; ID: TCSSPropertyID.kGridTemplateAreas),
    (Name: 'grid-template-columns'; ID: TCSSPropertyID.kGridTemplateColumns),
    (Name: 'grid-template-rows'; ID: TCSSPropertyID.kGridTemplateRows),
    (Name: 'height'; ID: TCSSPropertyID.kHeight),
    (Name: 'hyphenate-character'; ID: TCSSPropertyID.kHyphenateCharacter),
    (Name: 'hyphenate-limit-chars'; ID: TCSSPropertyID.kHyphenateLimitChars),
    (Name: 'hyphens'; ID: TCSSPropertyID.kHyphens),
    (Name: 'image-orientation'; ID: TCSSPropertyID.kImageOrientation),
    (Name: 'image-rendering'; ID: TCSSPropertyID.kImageRendering),
    (Name: 'inherits'; ID: TCSSPropertyID.kInherits),
    (Name: 'initial-letter'; ID: TCSSPropertyID.kInitialLetter),
    (Name: 'initial-value'; ID: TCSSPropertyID.kInitialValue),
    (Name: 'inline-size'; ID: TCSSPropertyID.kInlineSize),
    (Name: 'inset'; ID: TCSSPropertyID.kInset),
    (Name: 'inset-block'; ID: TCSSPropertyID.kInsetBlock),
    (Name: 'inset-block-end'; ID: TCSSPropertyID.kInsetBlockEnd),
    (Name: 'inset-block-start'; ID: TCSSPropertyID.kInsetBlockStart),
    (Name: 'inset-inline'; ID: TCSSPropertyID.kInsetInline),
    (Name: 'inset-inline-end'; ID: TCSSPropertyID.kInsetInlineEnd),
    (Name: 'inset-inline-start'; ID: TCSSPropertyID.kInsetInlineStart),
    (Name: 'interactivity'; ID: TCSSPropertyID.kInteractivity),
    (Name: 'interest-delay'; ID: TCSSPropertyID.kInterestDelay),
    (Name: 'interest-delay-end'; ID: TCSSPropertyID.kInterestDelayEnd),
    (Name: 'interest-delay-start'; ID: TCSSPropertyID.kInterestDelayStart),
    (Name: 'interpolate-size'; ID: TCSSPropertyID.kInterpolateSize),
    (Name: 'isolation'; ID: TCSSPropertyID.kIsolation),
    (Name: 'justify-content'; ID: TCSSPropertyID.kJustifyContent),
    (Name: 'justify-items'; ID: TCSSPropertyID.kJustifyItems),
    (Name: 'justify-self'; ID: TCSSPropertyID.kJustifySelf),
    (Name: 'left'; ID: TCSSPropertyID.kLeft),
    (Name: 'letter-spacing'; ID: TCSSPropertyID.kLetterSpacing),
    (Name: 'lighting-color'; ID: TCSSPropertyID.kLightingColor),
    (Name: 'line-break'; ID: TCSSPropertyID.kLineBreak),
    (Name: 'line-gap-override'; ID: TCSSPropertyID.kLineGapOverride),
    (Name: 'line-height'; ID: TCSSPropertyID.kLineHeight),
    (Name: 'list-style'; ID: TCSSPropertyID.kListStyle),
    (Name: 'list-style-image'; ID: TCSSPropertyID.kListStyleImage),
    (Name: 'list-style-position'; ID: TCSSPropertyID.kListStylePosition),
    (Name: 'list-style-type'; ID: TCSSPropertyID.kListStyleType),
    (Name: 'margin'; ID: TCSSPropertyID.kMargin),
    (Name: 'margin-block'; ID: TCSSPropertyID.kMarginBlock),
    (Name: 'margin-block-end'; ID: TCSSPropertyID.kMarginBlockEnd),
    (Name: 'margin-block-start'; ID: TCSSPropertyID.kMarginBlockStart),
    (Name: 'margin-bottom'; ID: TCSSPropertyID.kMarginBottom),
    (Name: 'margin-inline'; ID: TCSSPropertyID.kMarginInline),
    (Name: 'margin-inline-end'; ID: TCSSPropertyID.kMarginInlineEnd),
    (Name: 'margin-inline-start'; ID: TCSSPropertyID.kMarginInlineStart),
    (Name: 'margin-left'; ID: TCSSPropertyID.kMarginLeft),
    (Name: 'margin-right'; ID: TCSSPropertyID.kMarginRight),
    (Name: 'margin-top'; ID: TCSSPropertyID.kMarginTop),
    (Name: 'marker'; ID: TCSSPropertyID.kMarker),
    (Name: 'marker-end'; ID: TCSSPropertyID.kMarkerEnd),
    (Name: 'marker-mid'; ID: TCSSPropertyID.kMarkerMid),
    (Name: 'marker-start'; ID: TCSSPropertyID.kMarkerStart),
    (Name: 'mask'; ID: TCSSPropertyID.kMask),
    (Name: 'mask-clip'; ID: TCSSPropertyID.kMaskClip),
    (Name: 'mask-composite'; ID: TCSSPropertyID.kMaskComposite),
    (Name: 'mask-image'; ID: TCSSPropertyID.kMaskImage),
    (Name: 'mask-mode'; ID: TCSSPropertyID.kMaskMode),
    (Name: 'mask-origin'; ID: TCSSPropertyID.kMaskOrigin),
    (Name: 'mask-position'; ID: TCSSPropertyID.kMaskPosition),
    (Name: 'mask-repeat'; ID: TCSSPropertyID.kMaskRepeat),
    (Name: 'mask-size'; ID: TCSSPropertyID.kMaskSize),
    (Name: 'mask-type'; ID: TCSSPropertyID.kMaskType),
    (Name: 'math-depth'; ID: TCSSPropertyID.kMathDepth),
    (Name: 'math-shift'; ID: TCSSPropertyID.kMathShift),
    (Name: 'math-style'; ID: TCSSPropertyID.kMathStyle),
    (Name: 'max-block-size'; ID: TCSSPropertyID.kMaxBlockSize),
    (Name: 'max-height'; ID: TCSSPropertyID.kMaxHeight),
    (Name: 'max-inline-size'; ID: TCSSPropertyID.kMaxInlineSize),
    (Name: 'max-width'; ID: TCSSPropertyID.kMaxWidth),
    (Name: 'min-block-size'; ID: TCSSPropertyID.kMinBlockSize),
    (Name: 'min-height'; ID: TCSSPropertyID.kMinHeight),
    (Name: 'min-inline-size'; ID: TCSSPropertyID.kMinInlineSize),
    (Name: 'min-width'; ID: TCSSPropertyID.kMinWidth),
    (Name: 'mix-blend-mode'; ID: TCSSPropertyID.kMixBlendMode),
    (Name: 'navigation'; ID: TCSSPropertyID.kNavigation),
    (Name: 'negative'; ID: TCSSPropertyID.kNegative),
    (Name: 'object-fit'; ID: TCSSPropertyID.kObjectFit),
    (Name: 'object-position'; ID: TCSSPropertyID.kObjectPosition),
    (Name: 'object-view-box'; ID: TCSSPropertyID.kObjectViewBox),
    (Name: 'offset'; ID: TCSSPropertyID.kOffset),
    (Name: 'offset-anchor'; ID: TCSSPropertyID.kOffsetAnchor),
    (Name: 'offset-distance'; ID: TCSSPropertyID.kOffsetDistance),
    (Name: 'offset-path'; ID: TCSSPropertyID.kOffsetPath),
    (Name: 'offset-position'; ID: TCSSPropertyID.kOffsetPosition),
    (Name: 'offset-rotate'; ID: TCSSPropertyID.kOffsetRotate),
    (Name: 'opacity'; ID: TCSSPropertyID.kOpacity),
    (Name: 'order'; ID: TCSSPropertyID.kOrder),
    (Name: 'orphans'; ID: TCSSPropertyID.kOrphans),
    (Name: 'outline'; ID: TCSSPropertyID.kOutline),
    (Name: 'outline-color'; ID: TCSSPropertyID.kOutlineColor),
    (Name: 'outline-offset'; ID: TCSSPropertyID.kOutlineOffset),
    (Name: 'outline-style'; ID: TCSSPropertyID.kOutlineStyle),
    (Name: 'outline-width'; ID: TCSSPropertyID.kOutlineWidth),
    (Name: 'overflow'; ID: TCSSPropertyID.kOverflow),
    (Name: 'overflow-anchor'; ID: TCSSPropertyID.kOverflowAnchor),
    (Name: 'overflow-block'; ID: TCSSPropertyID.kOverflowBlock),
    (Name: 'overflow-clip-margin'; ID: TCSSPropertyID.kOverflowClipMargin),
    (Name: 'overflow-inline'; ID: TCSSPropertyID.kOverflowInline),
    (Name: 'overflow-wrap'; ID: TCSSPropertyID.kOverflowWrap),
    (Name: 'overflow-x'; ID: TCSSPropertyID.kOverflowX),
    (Name: 'overflow-y'; ID: TCSSPropertyID.kOverflowY),
    (Name: 'overlay'; ID: TCSSPropertyID.kOverlay),
    (Name: 'override-colors'; ID: TCSSPropertyID.kOverrideColors),
    (Name: 'overscroll-behavior'; ID: TCSSPropertyID.kOverscrollBehavior),
    (Name: 'overscroll-behavior-block'; ID: TCSSPropertyID.kOverscrollBehaviorBlock),
    (Name: 'overscroll-behavior-inline'; ID: TCSSPropertyID.kOverscrollBehaviorInline),
    (Name: 'overscroll-behavior-x'; ID: TCSSPropertyID.kOverscrollBehaviorX),
    (Name: 'overscroll-behavior-y'; ID: TCSSPropertyID.kOverscrollBehaviorY),
    (Name: 'pad'; ID: TCSSPropertyID.kPad),
    (Name: 'padding'; ID: TCSSPropertyID.kPadding),
    (Name: 'padding-block'; ID: TCSSPropertyID.kPaddingBlock),
    (Name: 'padding-block-end'; ID: TCSSPropertyID.kPaddingBlockEnd),
    (Name: 'padding-block-start'; ID: TCSSPropertyID.kPaddingBlockStart),
    (Name: 'padding-bottom'; ID: TCSSPropertyID.kPaddingBottom),
    (Name: 'padding-inline'; ID: TCSSPropertyID.kPaddingInline),
    (Name: 'padding-inline-end'; ID: TCSSPropertyID.kPaddingInlineEnd),
    (Name: 'padding-inline-start'; ID: TCSSPropertyID.kPaddingInlineStart),
    (Name: 'padding-left'; ID: TCSSPropertyID.kPaddingLeft),
    (Name: 'padding-right'; ID: TCSSPropertyID.kPaddingRight),
    (Name: 'padding-top'; ID: TCSSPropertyID.kPaddingTop),
    (Name: 'page'; ID: TCSSPropertyID.kPage),
    (Name: 'page-break-after'; ID: TCSSPropertyID.kPageBreakAfter),
    (Name: 'page-break-before'; ID: TCSSPropertyID.kPageBreakBefore),
    (Name: 'page-break-inside'; ID: TCSSPropertyID.kPageBreakInside),
    (Name: 'page-margin-safety'; ID: TCSSPropertyID.kPageMarginSafety),
    (Name: 'page-orientation'; ID: TCSSPropertyID.kPageOrientation),
    (Name: 'paint-order'; ID: TCSSPropertyID.kPaintOrder),
    (Name: 'perspective'; ID: TCSSPropertyID.kPerspective),
    (Name: 'perspective-origin'; ID: TCSSPropertyID.kPerspectiveOrigin),
    (Name: 'place-content'; ID: TCSSPropertyID.kPlaceContent),
    (Name: 'place-items'; ID: TCSSPropertyID.kPlaceItems),
    (Name: 'place-self'; ID: TCSSPropertyID.kPlaceSelf),
    (Name: 'pointer-events'; ID: TCSSPropertyID.kPointerEvents),
    (Name: 'position'; ID: TCSSPropertyID.kPosition),
    (Name: 'position-anchor'; ID: TCSSPropertyID.kPositionAnchor),
    (Name: 'position-area'; ID: TCSSPropertyID.kPositionArea),
    (Name: 'position-try'; ID: TCSSPropertyID.kPositionTry),
    (Name: 'position-try-fallbacks'; ID: TCSSPropertyID.kPositionTryFallbacks),
    (Name: 'position-try-order'; ID: TCSSPropertyID.kPositionTryOrder),
    (Name: 'position-visibility'; ID: TCSSPropertyID.kPositionVisibility),
    (Name: 'prefix'; ID: TCSSPropertyID.kPrefix),
    (Name: 'print-color-adjust'; ID: TCSSPropertyID.kPrintColorAdjust),
    (Name: 'quotes'; ID: TCSSPropertyID.kQuotes),
    (Name: 'r'; ID: TCSSPropertyID.kR),
    (Name: 'range'; ID: TCSSPropertyID.kRange),
    (Name: 'reading-flow'; ID: TCSSPropertyID.kReadingFlow),
    (Name: 'reading-order'; ID: TCSSPropertyID.kReadingOrder),
    (Name: 'resize'; ID: TCSSPropertyID.kResize),
    (Name: 'result'; ID: TCSSPropertyID.kResult),
    (Name: 'right'; ID: TCSSPropertyID.kRight),
    (Name: 'rotate'; ID: TCSSPropertyID.kRotate),
    (Name: 'row-gap'; ID: TCSSPropertyID.kRowGap),
    (Name: 'row-rule'; ID: TCSSPropertyID.kRowRule),
    (Name: 'row-rule-break'; ID: TCSSPropertyID.kRowRuleBreak),
    (Name: 'row-rule-color'; ID: TCSSPropertyID.kRowRuleColor),
    (Name: 'row-rule-inset'; ID: TCSSPropertyID.kRowRuleInset),
    (Name: 'row-rule-inset-cap'; ID: TCSSPropertyID.kRowRuleInsetCap),
    (Name: 'row-rule-inset-cap-end'; ID: TCSSPropertyID.kRowRuleInsetCapEnd),
    (Name: 'row-rule-inset-cap-start'; ID: TCSSPropertyID.kRowRuleInsetCapStart),
    (Name: 'row-rule-inset-end'; ID: TCSSPropertyID.kRowRuleInsetEnd),
    (Name: 'row-rule-inset-junction'; ID: TCSSPropertyID.kRowRuleInsetJunction),
    (Name: 'row-rule-inset-junction-end'; ID: TCSSPropertyID.kRowRuleInsetJunctionEnd),
    (Name: 'row-rule-inset-junction-start'; ID: TCSSPropertyID.kRowRuleInsetJunctionStart),
    (Name: 'row-rule-inset-start'; ID: TCSSPropertyID.kRowRuleInsetStart),
    (Name: 'row-rule-style'; ID: TCSSPropertyID.kRowRuleStyle),
    (Name: 'row-rule-visibility-items'; ID: TCSSPropertyID.kRowRuleVisibilityItems),
    (Name: 'row-rule-width'; ID: TCSSPropertyID.kRowRuleWidth),
    (Name: 'ruby-align'; ID: TCSSPropertyID.kRubyAlign),
    (Name: 'ruby-position'; ID: TCSSPropertyID.kRubyPosition),
    (Name: 'rule'; ID: TCSSPropertyID.kRule),
    (Name: 'rule-break'; ID: TCSSPropertyID.kRuleBreak),
    (Name: 'rule-color'; ID: TCSSPropertyID.kRuleColor),
    (Name: 'rule-inset'; ID: TCSSPropertyID.kRuleInset),
    (Name: 'rule-inset-cap'; ID: TCSSPropertyID.kRuleInsetCap),
    (Name: 'rule-inset-end'; ID: TCSSPropertyID.kRuleInsetEnd),
    (Name: 'rule-inset-junction'; ID: TCSSPropertyID.kRuleInsetJunction),
    (Name: 'rule-inset-start'; ID: TCSSPropertyID.kRuleInsetStart),
    (Name: 'rule-overlap'; ID: TCSSPropertyID.kRuleOverlap),
    (Name: 'rule-style'; ID: TCSSPropertyID.kRuleStyle),
    (Name: 'rule-visibility-items'; ID: TCSSPropertyID.kRuleVisibilityItems),
    (Name: 'rule-width'; ID: TCSSPropertyID.kRuleWidth),
    (Name: 'rx'; ID: TCSSPropertyID.kRx),
    (Name: 'ry'; ID: TCSSPropertyID.kRy),
    (Name: 'scale'; ID: TCSSPropertyID.kScale),
    (Name: 'scroll-behavior'; ID: TCSSPropertyID.kScrollBehavior),
    (Name: 'scroll-initial-target'; ID: TCSSPropertyID.kScrollInitialTarget),
    (Name: 'scroll-margin'; ID: TCSSPropertyID.kScrollMargin),
    (Name: 'scroll-margin-block'; ID: TCSSPropertyID.kScrollMarginBlock),
    (Name: 'scroll-margin-block-end'; ID: TCSSPropertyID.kScrollMarginBlockEnd),
    (Name: 'scroll-margin-block-start'; ID: TCSSPropertyID.kScrollMarginBlockStart),
    (Name: 'scroll-margin-bottom'; ID: TCSSPropertyID.kScrollMarginBottom),
    (Name: 'scroll-margin-inline'; ID: TCSSPropertyID.kScrollMarginInline),
    (Name: 'scroll-margin-inline-end'; ID: TCSSPropertyID.kScrollMarginInlineEnd),
    (Name: 'scroll-margin-inline-start'; ID: TCSSPropertyID.kScrollMarginInlineStart),
    (Name: 'scroll-margin-left'; ID: TCSSPropertyID.kScrollMarginLeft),
    (Name: 'scroll-margin-right'; ID: TCSSPropertyID.kScrollMarginRight),
    (Name: 'scroll-margin-top'; ID: TCSSPropertyID.kScrollMarginTop),
    (Name: 'scroll-marker-group'; ID: TCSSPropertyID.kScrollMarkerGroup),
    (Name: 'scroll-padding'; ID: TCSSPropertyID.kScrollPadding),
    (Name: 'scroll-padding-block'; ID: TCSSPropertyID.kScrollPaddingBlock),
    (Name: 'scroll-padding-block-end'; ID: TCSSPropertyID.kScrollPaddingBlockEnd),
    (Name: 'scroll-padding-block-start'; ID: TCSSPropertyID.kScrollPaddingBlockStart),
    (Name: 'scroll-padding-bottom'; ID: TCSSPropertyID.kScrollPaddingBottom),
    (Name: 'scroll-padding-inline'; ID: TCSSPropertyID.kScrollPaddingInline),
    (Name: 'scroll-padding-inline-end'; ID: TCSSPropertyID.kScrollPaddingInlineEnd),
    (Name: 'scroll-padding-inline-start'; ID: TCSSPropertyID.kScrollPaddingInlineStart),
    (Name: 'scroll-padding-left'; ID: TCSSPropertyID.kScrollPaddingLeft),
    (Name: 'scroll-padding-right'; ID: TCSSPropertyID.kScrollPaddingRight),
    (Name: 'scroll-padding-top'; ID: TCSSPropertyID.kScrollPaddingTop),
    (Name: 'scroll-snap-align'; ID: TCSSPropertyID.kScrollSnapAlign),
    (Name: 'scroll-snap-stop'; ID: TCSSPropertyID.kScrollSnapStop),
    (Name: 'scroll-snap-type'; ID: TCSSPropertyID.kScrollSnapType),
    (Name: 'scroll-target-group'; ID: TCSSPropertyID.kScrollTargetGroup),
    (Name: 'scroll-timeline'; ID: TCSSPropertyID.kScrollTimeline),
    (Name: 'scroll-timeline-axis'; ID: TCSSPropertyID.kScrollTimelineAxis),
    (Name: 'scroll-timeline-name'; ID: TCSSPropertyID.kScrollTimelineName),
    (Name: 'scrollbar-color'; ID: TCSSPropertyID.kScrollbarColor),
    (Name: 'scrollbar-gutter'; ID: TCSSPropertyID.kScrollbarGutter),
    (Name: 'scrollbar-width'; ID: TCSSPropertyID.kScrollbarWidth),
    (Name: 'shape-image-threshold'; ID: TCSSPropertyID.kShapeImageThreshold),
    (Name: 'shape-margin'; ID: TCSSPropertyID.kShapeMargin),
    (Name: 'shape-outside'; ID: TCSSPropertyID.kShapeOutside),
    (Name: 'shape-rendering'; ID: TCSSPropertyID.kShapeRendering),
    (Name: 'size'; ID: TCSSPropertyID.kSize),
    (Name: 'size-adjust'; ID: TCSSPropertyID.kSizeAdjust),
    (Name: 'speak'; ID: TCSSPropertyID.kSpeak),
    (Name: 'speak-as'; ID: TCSSPropertyID.kSpeakAs),
    (Name: 'src'; ID: TCSSPropertyID.kSrc),
    (Name: 'stop-color'; ID: TCSSPropertyID.kStopColor),
    (Name: 'stop-opacity'; ID: TCSSPropertyID.kStopOpacity),
    (Name: 'stroke'; ID: TCSSPropertyID.kStroke),
    (Name: 'stroke-dasharray'; ID: TCSSPropertyID.kStrokeDasharray),
    (Name: 'stroke-dashoffset'; ID: TCSSPropertyID.kStrokeDashoffset),
    (Name: 'stroke-linecap'; ID: TCSSPropertyID.kStrokeLinecap),
    (Name: 'stroke-linejoin'; ID: TCSSPropertyID.kStrokeLinejoin),
    (Name: 'stroke-miterlimit'; ID: TCSSPropertyID.kStrokeMiterlimit),
    (Name: 'stroke-opacity'; ID: TCSSPropertyID.kStrokeOpacity),
    (Name: 'stroke-width'; ID: TCSSPropertyID.kStrokeWidth),
    (Name: 'suffix'; ID: TCSSPropertyID.kSuffix),
    (Name: 'symbols'; ID: TCSSPropertyID.kSymbols),
    (Name: 'syntax'; ID: TCSSPropertyID.kSyntax),
    (Name: 'system'; ID: TCSSPropertyID.kSystem),
    (Name: 'tab-size'; ID: TCSSPropertyID.kTabSize),
    (Name: 'table-layout'; ID: TCSSPropertyID.kTableLayout),
    (Name: 'text-align'; ID: TCSSPropertyID.kTextAlign),
    (Name: 'text-align-last'; ID: TCSSPropertyID.kTextAlignLast),
    (Name: 'text-anchor'; ID: TCSSPropertyID.kTextAnchor),
    (Name: 'text-autospace'; ID: TCSSPropertyID.kTextAutospace),
    (Name: 'text-box'; ID: TCSSPropertyID.kTextBox),
    (Name: 'text-box-edge'; ID: TCSSPropertyID.kTextBoxEdge),
    (Name: 'text-box-trim'; ID: TCSSPropertyID.kTextBoxTrim),
    (Name: 'text-combine-upright'; ID: TCSSPropertyID.kTextCombineUpright),
    (Name: 'text-decoration'; ID: TCSSPropertyID.kTextDecoration),
    (Name: 'text-decoration-color'; ID: TCSSPropertyID.kTextDecorationColor),
    (Name: 'text-decoration-line'; ID: TCSSPropertyID.kTextDecorationLine),
    (Name: 'text-decoration-skip-ink'; ID: TCSSPropertyID.kTextDecorationSkipInk),
    (Name: 'text-decoration-style'; ID: TCSSPropertyID.kTextDecorationStyle),
    (Name: 'text-decoration-thickness'; ID: TCSSPropertyID.kTextDecorationThickness),
    (Name: 'text-emphasis'; ID: TCSSPropertyID.kTextEmphasis),
    (Name: 'text-emphasis-color'; ID: TCSSPropertyID.kTextEmphasisColor),
    (Name: 'text-emphasis-position'; ID: TCSSPropertyID.kTextEmphasisPosition),
    (Name: 'text-emphasis-style'; ID: TCSSPropertyID.kTextEmphasisStyle),
    (Name: 'text-fit'; ID: TCSSPropertyID.kTextFit),
    (Name: 'text-indent'; ID: TCSSPropertyID.kTextIndent),
    (Name: 'text-justify'; ID: TCSSPropertyID.kTextJustify),
    (Name: 'text-orientation'; ID: TCSSPropertyID.kTextOrientation),
    (Name: 'text-overflow'; ID: TCSSPropertyID.kTextOverflow),
    (Name: 'text-rendering'; ID: TCSSPropertyID.kTextRendering),
    (Name: 'text-shadow'; ID: TCSSPropertyID.kTextShadow),
    (Name: 'text-size-adjust'; ID: TCSSPropertyID.kTextSizeAdjust),
    (Name: 'text-spacing-trim'; ID: TCSSPropertyID.kTextSpacingTrim),
    (Name: 'text-transform'; ID: TCSSPropertyID.kTextTransform),
    (Name: 'text-underline-offset'; ID: TCSSPropertyID.kTextUnderlineOffset),
    (Name: 'text-underline-position'; ID: TCSSPropertyID.kTextUnderlinePosition),
    (Name: 'text-wrap'; ID: TCSSPropertyID.kTextWrap),
    (Name: 'text-wrap-mode'; ID: TCSSPropertyID.kTextWrapMode),
    (Name: 'text-wrap-style'; ID: TCSSPropertyID.kTextWrapStyle),
    (Name: 'timeline-scope'; ID: TCSSPropertyID.kTimelineScope),
    (Name: 'timeline-trigger'; ID: TCSSPropertyID.kTimelineTrigger),
    (Name: 'timeline-trigger-activation-range'; ID: TCSSPropertyID.kTimelineTriggerActivationRange),
    (Name: 'timeline-trigger-activation-range-end'; ID: TCSSPropertyID.kTimelineTriggerActivationRangeEnd),
    (Name: 'timeline-trigger-activation-range-start'; ID: TCSSPropertyID.kTimelineTriggerActivationRangeStart),
    (Name: 'timeline-trigger-active-range'; ID: TCSSPropertyID.kTimelineTriggerActiveRange),
    (Name: 'timeline-trigger-active-range-end'; ID: TCSSPropertyID.kTimelineTriggerActiveRangeEnd),
    (Name: 'timeline-trigger-active-range-start'; ID: TCSSPropertyID.kTimelineTriggerActiveRangeStart),
    (Name: 'timeline-trigger-name'; ID: TCSSPropertyID.kTimelineTriggerName),
    (Name: 'timeline-trigger-source'; ID: TCSSPropertyID.kTimelineTriggerSource),
    (Name: 'top'; ID: TCSSPropertyID.kTop),
    (Name: 'touch-action'; ID: TCSSPropertyID.kTouchAction),
    (Name: 'transform'; ID: TCSSPropertyID.kTransform),
    (Name: 'transform-box'; ID: TCSSPropertyID.kTransformBox),
    (Name: 'transform-origin'; ID: TCSSPropertyID.kTransformOrigin),
    (Name: 'transform-style'; ID: TCSSPropertyID.kTransformStyle),
    (Name: 'transition'; ID: TCSSPropertyID.kTransition),
    (Name: 'transition-behavior'; ID: TCSSPropertyID.kTransitionBehavior),
    (Name: 'transition-delay'; ID: TCSSPropertyID.kTransitionDelay),
    (Name: 'transition-duration'; ID: TCSSPropertyID.kTransitionDuration),
    (Name: 'transition-property'; ID: TCSSPropertyID.kTransitionProperty),
    (Name: 'transition-timing-function'; ID: TCSSPropertyID.kTransitionTimingFunction),
    (Name: 'translate'; ID: TCSSPropertyID.kTranslate),
    (Name: 'trigger-scope'; ID: TCSSPropertyID.kTriggerScope),
    (Name: 'types'; ID: TCSSPropertyID.kTypes),
    (Name: 'unicode-bidi'; ID: TCSSPropertyID.kUnicodeBidi),
    (Name: 'unicode-range'; ID: TCSSPropertyID.kUnicodeRange),
    (Name: 'user-select'; ID: TCSSPropertyID.kUserSelect),
    (Name: 'vector-effect'; ID: TCSSPropertyID.kVectorEffect),
    (Name: 'vertical-align'; ID: TCSSPropertyID.kVerticalAlign),
    (Name: 'view-timeline'; ID: TCSSPropertyID.kViewTimeline),
    (Name: 'view-timeline-axis'; ID: TCSSPropertyID.kViewTimelineAxis),
    (Name: 'view-timeline-inset'; ID: TCSSPropertyID.kViewTimelineInset),
    (Name: 'view-timeline-name'; ID: TCSSPropertyID.kViewTimelineName),
    (Name: 'view-transition-class'; ID: TCSSPropertyID.kViewTransitionClass),
    (Name: 'view-transition-group'; ID: TCSSPropertyID.kViewTransitionGroup),
    (Name: 'view-transition-name'; ID: TCSSPropertyID.kViewTransitionName),
    (Name: 'view-transition-scope'; ID: TCSSPropertyID.kViewTransitionScope),
    (Name: 'visibility'; ID: TCSSPropertyID.kVisibility),
    (Name: 'white-space'; ID: TCSSPropertyID.kWhiteSpace),
    (Name: 'white-space-collapse'; ID: TCSSPropertyID.kWhiteSpaceCollapse),
    (Name: 'widows'; ID: TCSSPropertyID.kWidows),
    (Name: 'width'; ID: TCSSPropertyID.kWidth),
    (Name: 'will-change'; ID: TCSSPropertyID.kWillChange),
    (Name: 'word-break'; ID: TCSSPropertyID.kWordBreak),
    (Name: 'word-spacing'; ID: TCSSPropertyID.kWordSpacing),
    (Name: 'word-wrap'; ID: TCSSPropertyID.kAliasWordWrap),
    (Name: 'writing-mode'; ID: TCSSPropertyID.kWritingMode),
    (Name: 'x'; ID: TCSSPropertyID.kX),
    (Name: 'y'; ID: TCSSPropertyID.kY),
    (Name: 'z-index'; ID: TCSSPropertyID.kZIndex),
    (Name: 'zoom'; ID: TCSSPropertyID.kZoom));

  { what the shorthands stand for, one after the other }
  kLonghands: array[0..454] of TCSSPropertyID = (
    TCSSPropertyID.kMaxLines, TCSSPropertyID.kBlockEllipsis, TCSSPropertyID.kContinue,
    TCSSPropertyID.kAnimationDuration, TCSSPropertyID.kAnimationTimingFunction, TCSSPropertyID.kAnimationDelay,
    TCSSPropertyID.kAnimationIterationCount, TCSSPropertyID.kAnimationDirection, TCSSPropertyID.kAnimationFillMode,
    TCSSPropertyID.kAnimationPlayState, TCSSPropertyID.kAnimationName, TCSSPropertyID.kAnimationTimeline,
    TCSSPropertyID.kAnimationRangeStart, TCSSPropertyID.kAnimationRangeEnd, TCSSPropertyID.kAnimationRangeStart,
    TCSSPropertyID.kAnimationRangeEnd, TCSSPropertyID.kBackgroundImage, TCSSPropertyID.kBackgroundPositionX,
    TCSSPropertyID.kBackgroundPositionY, TCSSPropertyID.kBackgroundSize, TCSSPropertyID.kBackgroundRepeat,
    TCSSPropertyID.kBackgroundAttachment, TCSSPropertyID.kBackgroundOrigin, TCSSPropertyID.kBackgroundClip,
    TCSSPropertyID.kBackgroundColor, TCSSPropertyID.kBackgroundPositionX, TCSSPropertyID.kBackgroundPositionY,
    TCSSPropertyID.kBorderTopColor, TCSSPropertyID.kBorderTopStyle, TCSSPropertyID.kBorderTopWidth,
    TCSSPropertyID.kBorderRightColor, TCSSPropertyID.kBorderRightStyle, TCSSPropertyID.kBorderRightWidth,
    TCSSPropertyID.kBorderBottomColor, TCSSPropertyID.kBorderBottomStyle, TCSSPropertyID.kBorderBottomWidth,
    TCSSPropertyID.kBorderLeftColor, TCSSPropertyID.kBorderLeftStyle, TCSSPropertyID.kBorderLeftWidth,
    TCSSPropertyID.kBorderImageSource, TCSSPropertyID.kBorderImageSlice, TCSSPropertyID.kBorderImageWidth,
    TCSSPropertyID.kBorderImageOutset, TCSSPropertyID.kBorderImageRepeat, TCSSPropertyID.kBorderBlockStartColor,
    TCSSPropertyID.kBorderBlockStartStyle, TCSSPropertyID.kBorderBlockStartWidth,
    TCSSPropertyID.kBorderBlockEndColor, TCSSPropertyID.kBorderBlockEndStyle, TCSSPropertyID.kBorderBlockEndWidth,
    TCSSPropertyID.kBorderBlockStartColor, TCSSPropertyID.kBorderBlockEndColor, TCSSPropertyID.kBorderBlockEndWidth,
    TCSSPropertyID.kBorderBlockEndStyle, TCSSPropertyID.kBorderBlockEndColor, TCSSPropertyID.kBorderBlockStartWidth,
    TCSSPropertyID.kBorderBlockStartStyle, TCSSPropertyID.kBorderBlockStartColor,
    TCSSPropertyID.kBorderBlockStartStyle, TCSSPropertyID.kBorderBlockEndStyle,
    TCSSPropertyID.kBorderBlockStartWidth, TCSSPropertyID.kBorderBlockEndWidth, TCSSPropertyID.kBorderBottomWidth,
    TCSSPropertyID.kBorderBottomStyle, TCSSPropertyID.kBorderBottomColor, TCSSPropertyID.kBorderTopColor,
    TCSSPropertyID.kBorderRightColor, TCSSPropertyID.kBorderBottomColor, TCSSPropertyID.kBorderLeftColor,
    TCSSPropertyID.kBorderImageSource, TCSSPropertyID.kBorderImageSlice, TCSSPropertyID.kBorderImageWidth,
    TCSSPropertyID.kBorderImageOutset, TCSSPropertyID.kBorderImageRepeat, TCSSPropertyID.kBorderInlineStartColor,
    TCSSPropertyID.kBorderInlineStartStyle, TCSSPropertyID.kBorderInlineStartWidth,
    TCSSPropertyID.kBorderInlineEndColor, TCSSPropertyID.kBorderInlineEndStyle,
    TCSSPropertyID.kBorderInlineEndWidth, TCSSPropertyID.kBorderInlineStartColor,
    TCSSPropertyID.kBorderInlineEndColor, TCSSPropertyID.kBorderInlineEndWidth,
    TCSSPropertyID.kBorderInlineEndStyle, TCSSPropertyID.kBorderInlineEndColor,
    TCSSPropertyID.kBorderInlineStartWidth, TCSSPropertyID.kBorderInlineStartStyle,
    TCSSPropertyID.kBorderInlineStartColor, TCSSPropertyID.kBorderInlineStartStyle,
    TCSSPropertyID.kBorderInlineEndStyle, TCSSPropertyID.kBorderInlineStartWidth,
    TCSSPropertyID.kBorderInlineEndWidth, TCSSPropertyID.kBorderLeftWidth, TCSSPropertyID.kBorderLeftStyle,
    TCSSPropertyID.kBorderLeftColor, TCSSPropertyID.kBorderTopLeftRadius, TCSSPropertyID.kBorderTopRightRadius,
    TCSSPropertyID.kBorderBottomRightRadius, TCSSPropertyID.kBorderBottomLeftRadius,
    TCSSPropertyID.kBorderRightWidth, TCSSPropertyID.kBorderRightStyle, TCSSPropertyID.kBorderRightColor,
    TCSSPropertyID.kWebkitBorderHorizontalSpacing, TCSSPropertyID.kWebkitBorderVerticalSpacing,
    TCSSPropertyID.kBorderTopStyle, TCSSPropertyID.kBorderRightStyle, TCSSPropertyID.kBorderBottomStyle,
    TCSSPropertyID.kBorderLeftStyle, TCSSPropertyID.kBorderTopWidth, TCSSPropertyID.kBorderTopStyle,
    TCSSPropertyID.kBorderTopColor, TCSSPropertyID.kBorderTopWidth, TCSSPropertyID.kBorderRightWidth,
    TCSSPropertyID.kBorderBottomWidth, TCSSPropertyID.kBorderLeftWidth, TCSSPropertyID.kColumnRuleWidth,
    TCSSPropertyID.kColumnRuleStyle, TCSSPropertyID.kColumnRuleColor, TCSSPropertyID.kColumnRuleInsetCapStart,
    TCSSPropertyID.kColumnRuleInsetCapEnd, TCSSPropertyID.kColumnRuleInsetJunctionStart,
    TCSSPropertyID.kColumnRuleInsetJunctionEnd, TCSSPropertyID.kColumnRuleInsetCapStart,
    TCSSPropertyID.kColumnRuleInsetCapEnd, TCSSPropertyID.kColumnRuleInsetCapEnd,
    TCSSPropertyID.kColumnRuleInsetJunctionEnd, TCSSPropertyID.kColumnRuleInsetJunctionStart,
    TCSSPropertyID.kColumnRuleInsetJunctionEnd, TCSSPropertyID.kColumnRuleInsetCapStart,
    TCSSPropertyID.kColumnRuleInsetJunctionStart, TCSSPropertyID.kColumnWidth, TCSSPropertyID.kColumnCount,
    TCSSPropertyID.kColumnHeight, TCSSPropertyID.kColumnWrap, TCSSPropertyID.kContainIntrinsicWidth,
    TCSSPropertyID.kContainIntrinsicHeight, TCSSPropertyID.kContainerName, TCSSPropertyID.kContainerType,
    TCSSPropertyID.kBorderTopLeftRadius, TCSSPropertyID.kCornerTopLeftShape, TCSSPropertyID.kBorderTopRightRadius,
    TCSSPropertyID.kCornerTopRightShape, TCSSPropertyID.kBorderBottomRightRadius,
    TCSSPropertyID.kCornerBottomRightShape, TCSSPropertyID.kBorderBottomLeftRadius,
    TCSSPropertyID.kCornerBottomLeftShape, TCSSPropertyID.kBorderEndStartRadius,
    TCSSPropertyID.kCornerEndStartShape, TCSSPropertyID.kBorderEndEndRadius, TCSSPropertyID.kCornerEndEndShape,
    TCSSPropertyID.kCornerEndStartShape, TCSSPropertyID.kCornerEndEndShape, TCSSPropertyID.kBorderStartStartRadius,
    TCSSPropertyID.kCornerStartStartShape, TCSSPropertyID.kBorderStartEndRadius,
    TCSSPropertyID.kCornerStartEndShape, TCSSPropertyID.kCornerStartStartShape, TCSSPropertyID.kCornerStartEndShape,
    TCSSPropertyID.kBorderBottomLeftRadius, TCSSPropertyID.kCornerBottomLeftShape,
    TCSSPropertyID.kBorderBottomRightRadius, TCSSPropertyID.kCornerBottomRightShape,
    TCSSPropertyID.kBorderBottomLeftRadius, TCSSPropertyID.kCornerBottomLeftShape,
    TCSSPropertyID.kBorderBottomRightRadius, TCSSPropertyID.kCornerBottomRightShape,
    TCSSPropertyID.kCornerBottomLeftShape, TCSSPropertyID.kCornerBottomRightShape,
    TCSSPropertyID.kBorderEndEndRadius, TCSSPropertyID.kCornerEndEndShape, TCSSPropertyID.kBorderEndStartRadius,
    TCSSPropertyID.kCornerEndStartShape, TCSSPropertyID.kBorderStartEndRadius, TCSSPropertyID.kCornerStartEndShape,
    TCSSPropertyID.kBorderEndEndRadius, TCSSPropertyID.kCornerEndEndShape, TCSSPropertyID.kCornerStartEndShape,
    TCSSPropertyID.kCornerEndEndShape, TCSSPropertyID.kBorderStartStartRadius,
    TCSSPropertyID.kCornerStartStartShape, TCSSPropertyID.kBorderEndStartRadius,
    TCSSPropertyID.kCornerEndStartShape, TCSSPropertyID.kCornerStartStartShape, TCSSPropertyID.kCornerEndStartShape,
    TCSSPropertyID.kBorderTopLeftRadius, TCSSPropertyID.kCornerTopLeftShape, TCSSPropertyID.kBorderBottomLeftRadius,
    TCSSPropertyID.kCornerBottomLeftShape, TCSSPropertyID.kCornerTopLeftShape,
    TCSSPropertyID.kCornerBottomLeftShape, TCSSPropertyID.kBorderTopRightRadius,
    TCSSPropertyID.kCornerTopRightShape, TCSSPropertyID.kBorderBottomRightRadius,
    TCSSPropertyID.kCornerBottomRightShape, TCSSPropertyID.kCornerTopRightShape,
    TCSSPropertyID.kCornerBottomRightShape, TCSSPropertyID.kCornerTopLeftShape, TCSSPropertyID.kCornerTopRightShape,
    TCSSPropertyID.kCornerBottomRightShape, TCSSPropertyID.kCornerBottomLeftShape,
    TCSSPropertyID.kBorderStartEndRadius, TCSSPropertyID.kCornerStartEndShape,
    TCSSPropertyID.kBorderStartStartRadius, TCSSPropertyID.kCornerStartStartShape,
    TCSSPropertyID.kBorderTopLeftRadius, TCSSPropertyID.kCornerTopLeftShape, TCSSPropertyID.kBorderTopRightRadius,
    TCSSPropertyID.kCornerTopRightShape, TCSSPropertyID.kBorderTopLeftRadius, TCSSPropertyID.kCornerTopLeftShape,
    TCSSPropertyID.kBorderTopRightRadius, TCSSPropertyID.kCornerTopRightShape, TCSSPropertyID.kCornerTopLeftShape,
    TCSSPropertyID.kCornerTopRightShape, TCSSPropertyID.kFlexGrow, TCSSPropertyID.kFlexShrink,
    TCSSPropertyID.kFlexBasis, TCSSPropertyID.kFlexDirection, TCSSPropertyID.kFlexWrap, TCSSPropertyID.kFontStyle,
    TCSSPropertyID.kFontVariantLigatures, TCSSPropertyID.kFontVariantCaps, TCSSPropertyID.kFontVariantNumeric,
    TCSSPropertyID.kFontVariantEastAsian, TCSSPropertyID.kFontVariantAlternates,
    TCSSPropertyID.kFontVariantPosition, TCSSPropertyID.kFontVariantEmoji, TCSSPropertyID.kFontWeight,
    TCSSPropertyID.kFontStretch, TCSSPropertyID.kFontSize, TCSSPropertyID.kLineHeight, TCSSPropertyID.kFontFamily,
    TCSSPropertyID.kFontOpticalSizing, TCSSPropertyID.kFontSizeAdjust, TCSSPropertyID.kFontKerning,
    TCSSPropertyID.kFontFeatureSettings, TCSSPropertyID.kFontVariationSettings,
    TCSSPropertyID.kFontLanguageOverride, TCSSPropertyID.kFontSynthesisWeight, TCSSPropertyID.kFontSynthesisStyle,
    TCSSPropertyID.kFontSynthesisSmallCaps, TCSSPropertyID.kFontVariantLigatures, TCSSPropertyID.kFontVariantCaps,
    TCSSPropertyID.kFontVariantAlternates, TCSSPropertyID.kFontVariantNumeric, TCSSPropertyID.kFontVariantEastAsian,
    TCSSPropertyID.kFontVariantPosition, TCSSPropertyID.kFontVariantEmoji, TCSSPropertyID.kRowGap,
    TCSSPropertyID.kColumnGap, TCSSPropertyID.kGridTemplateRows, TCSSPropertyID.kGridTemplateColumns,
    TCSSPropertyID.kGridTemplateAreas, TCSSPropertyID.kGridAutoFlow, TCSSPropertyID.kGridAutoRows,
    TCSSPropertyID.kGridAutoColumns, TCSSPropertyID.kGridRowStart, TCSSPropertyID.kGridColumnStart,
    TCSSPropertyID.kGridRowEnd, TCSSPropertyID.kGridColumnEnd, TCSSPropertyID.kGridColumnStart,
    TCSSPropertyID.kGridColumnEnd, TCSSPropertyID.kGridTemplateAreas, TCSSPropertyID.kGridTemplateColumns,
    TCSSPropertyID.kGridTemplateRows, TCSSPropertyID.kGridLanesDirection, TCSSPropertyID.kGridRowStart,
    TCSSPropertyID.kGridRowEnd, TCSSPropertyID.kGridTemplateRows, TCSSPropertyID.kGridTemplateColumns,
    TCSSPropertyID.kGridTemplateAreas, TCSSPropertyID.kTop, TCSSPropertyID.kRight, TCSSPropertyID.kBottom,
    TCSSPropertyID.kLeft, TCSSPropertyID.kInsetBlockStart, TCSSPropertyID.kInsetBlockEnd,
    TCSSPropertyID.kInsetInlineStart, TCSSPropertyID.kInsetInlineEnd, TCSSPropertyID.kInterestDelayStart,
    TCSSPropertyID.kInterestDelayEnd, TCSSPropertyID.kMaxLines, TCSSPropertyID.kBlockEllipsis,
    TCSSPropertyID.kContinue, TCSSPropertyID.kListStylePosition, TCSSPropertyID.kListStyleImage,
    TCSSPropertyID.kListStyleType, TCSSPropertyID.kMarginTop, TCSSPropertyID.kMarginRight,
    TCSSPropertyID.kMarginBottom, TCSSPropertyID.kMarginLeft, TCSSPropertyID.kMarginBlockStart,
    TCSSPropertyID.kMarginBlockEnd, TCSSPropertyID.kMarginInlineStart, TCSSPropertyID.kMarginInlineEnd,
    TCSSPropertyID.kMarkerStart, TCSSPropertyID.kMarkerMid, TCSSPropertyID.kMarkerEnd, TCSSPropertyID.kMaskImage,
    TCSSPropertyID.kWebkitMaskPositionX, TCSSPropertyID.kWebkitMaskPositionY, TCSSPropertyID.kMaskSize,
    TCSSPropertyID.kMaskRepeat, TCSSPropertyID.kMaskOrigin, TCSSPropertyID.kMaskClip, TCSSPropertyID.kMaskComposite,
    TCSSPropertyID.kMaskMode, TCSSPropertyID.kWebkitMaskPositionX, TCSSPropertyID.kWebkitMaskPositionY,
    TCSSPropertyID.kOffsetPosition, TCSSPropertyID.kOffsetPath, TCSSPropertyID.kOffsetDistance,
    TCSSPropertyID.kOffsetRotate, TCSSPropertyID.kOffsetAnchor, TCSSPropertyID.kOutlineColor,
    TCSSPropertyID.kOutlineStyle, TCSSPropertyID.kOutlineWidth, TCSSPropertyID.kOverflowX,
    TCSSPropertyID.kOverflowY, TCSSPropertyID.kOverscrollBehaviorX, TCSSPropertyID.kOverscrollBehaviorY,
    TCSSPropertyID.kPaddingTop, TCSSPropertyID.kPaddingRight, TCSSPropertyID.kPaddingBottom,
    TCSSPropertyID.kPaddingLeft, TCSSPropertyID.kPaddingBlockStart, TCSSPropertyID.kPaddingBlockEnd,
    TCSSPropertyID.kPaddingInlineStart, TCSSPropertyID.kPaddingInlineEnd, TCSSPropertyID.kBreakAfter,
    TCSSPropertyID.kBreakBefore, TCSSPropertyID.kBreakInside, TCSSPropertyID.kAlignContent,
    TCSSPropertyID.kJustifyContent, TCSSPropertyID.kAlignItems, TCSSPropertyID.kJustifyItems,
    TCSSPropertyID.kAlignSelf, TCSSPropertyID.kJustifySelf, TCSSPropertyID.kPositionTryOrder,
    TCSSPropertyID.kPositionTryFallbacks, TCSSPropertyID.kRowRuleWidth, TCSSPropertyID.kRowRuleStyle,
    TCSSPropertyID.kRowRuleColor, TCSSPropertyID.kRowRuleInsetCapStart, TCSSPropertyID.kRowRuleInsetCapEnd,
    TCSSPropertyID.kRowRuleInsetJunctionStart, TCSSPropertyID.kRowRuleInsetJunctionEnd,
    TCSSPropertyID.kRowRuleInsetCapStart, TCSSPropertyID.kRowRuleInsetCapEnd, TCSSPropertyID.kRowRuleInsetCapEnd,
    TCSSPropertyID.kRowRuleInsetJunctionEnd, TCSSPropertyID.kRowRuleInsetJunctionStart,
    TCSSPropertyID.kRowRuleInsetJunctionEnd, TCSSPropertyID.kRowRuleInsetCapStart,
    TCSSPropertyID.kRowRuleInsetJunctionStart, TCSSPropertyID.kColumnRuleWidth, TCSSPropertyID.kColumnRuleStyle,
    TCSSPropertyID.kColumnRuleColor, TCSSPropertyID.kRowRuleWidth, TCSSPropertyID.kRowRuleStyle,
    TCSSPropertyID.kRowRuleColor, TCSSPropertyID.kRowRuleBreak, TCSSPropertyID.kColumnRuleBreak,
    TCSSPropertyID.kColumnRuleColor, TCSSPropertyID.kRowRuleColor, TCSSPropertyID.kRowRuleInsetCapStart,
    TCSSPropertyID.kRowRuleInsetCapEnd, TCSSPropertyID.kRowRuleInsetJunctionStart,
    TCSSPropertyID.kRowRuleInsetJunctionEnd, TCSSPropertyID.kColumnRuleInsetCapStart,
    TCSSPropertyID.kColumnRuleInsetCapEnd, TCSSPropertyID.kColumnRuleInsetJunctionStart,
    TCSSPropertyID.kColumnRuleInsetJunctionEnd, TCSSPropertyID.kRowRuleInsetCapStart,
    TCSSPropertyID.kRowRuleInsetCapEnd, TCSSPropertyID.kColumnRuleInsetCapStart,
    TCSSPropertyID.kColumnRuleInsetCapEnd, TCSSPropertyID.kColumnRuleInsetCapEnd,
    TCSSPropertyID.kColumnRuleInsetJunctionEnd, TCSSPropertyID.kRowRuleInsetCapEnd,
    TCSSPropertyID.kRowRuleInsetJunctionEnd, TCSSPropertyID.kRowRuleInsetJunctionStart,
    TCSSPropertyID.kRowRuleInsetJunctionEnd, TCSSPropertyID.kColumnRuleInsetJunctionStart,
    TCSSPropertyID.kColumnRuleInsetJunctionEnd, TCSSPropertyID.kColumnRuleInsetCapStart,
    TCSSPropertyID.kColumnRuleInsetJunctionStart, TCSSPropertyID.kRowRuleInsetCapStart,
    TCSSPropertyID.kRowRuleInsetJunctionStart, TCSSPropertyID.kColumnRuleStyle, TCSSPropertyID.kRowRuleStyle,
    TCSSPropertyID.kColumnRuleVisibilityItems, TCSSPropertyID.kRowRuleVisibilityItems,
    TCSSPropertyID.kColumnRuleWidth, TCSSPropertyID.kRowRuleWidth, TCSSPropertyID.kScrollMarginTop,
    TCSSPropertyID.kScrollMarginRight, TCSSPropertyID.kScrollMarginBottom, TCSSPropertyID.kScrollMarginLeft,
    TCSSPropertyID.kScrollMarginBlockStart, TCSSPropertyID.kScrollMarginBlockEnd,
    TCSSPropertyID.kScrollMarginInlineStart, TCSSPropertyID.kScrollMarginInlineEnd,
    TCSSPropertyID.kScrollPaddingTop, TCSSPropertyID.kScrollPaddingRight, TCSSPropertyID.kScrollPaddingBottom,
    TCSSPropertyID.kScrollPaddingLeft, TCSSPropertyID.kScrollPaddingBlockStart,
    TCSSPropertyID.kScrollPaddingBlockEnd, TCSSPropertyID.kScrollPaddingInlineStart,
    TCSSPropertyID.kScrollPaddingInlineEnd, TCSSPropertyID.kScrollTimelineName, TCSSPropertyID.kScrollTimelineAxis,
    TCSSPropertyID.kTextBoxTrim, TCSSPropertyID.kTextBoxEdge, TCSSPropertyID.kTextDecorationLine,
    TCSSPropertyID.kTextDecorationThickness, TCSSPropertyID.kTextDecorationStyle,
    TCSSPropertyID.kTextDecorationColor, TCSSPropertyID.kTextEmphasisStyle, TCSSPropertyID.kTextEmphasisColor,
    TCSSPropertyID.kTextAutospace, TCSSPropertyID.kTextSpacingTrim, TCSSPropertyID.kTextWrapMode,
    TCSSPropertyID.kTextWrapStyle, TCSSPropertyID.kTimelineTriggerName, TCSSPropertyID.kTimelineTriggerSource,
    TCSSPropertyID.kTimelineTriggerActivationRangeStart, TCSSPropertyID.kTimelineTriggerActivationRangeEnd,
    TCSSPropertyID.kTimelineTriggerActiveRangeStart, TCSSPropertyID.kTimelineTriggerActiveRangeEnd,
    TCSSPropertyID.kTimelineTriggerActivationRangeStart, TCSSPropertyID.kTimelineTriggerActivationRangeEnd,
    TCSSPropertyID.kTimelineTriggerActiveRangeStart, TCSSPropertyID.kTimelineTriggerActiveRangeEnd,
    TCSSPropertyID.kTransitionProperty, TCSSPropertyID.kTransitionDuration,
    TCSSPropertyID.kTransitionTimingFunction, TCSSPropertyID.kTransitionDelay, TCSSPropertyID.kTransitionBehavior,
    TCSSPropertyID.kViewTimelineName, TCSSPropertyID.kViewTimelineAxis, TCSSPropertyID.kViewTimelineInset,
    TCSSPropertyID.kBreakAfter, TCSSPropertyID.kBreakBefore, TCSSPropertyID.kBreakInside,
    TCSSPropertyID.kWebkitMaskBoxImageSource, TCSSPropertyID.kWebkitMaskBoxImageSlice,
    TCSSPropertyID.kWebkitMaskBoxImageWidth, TCSSPropertyID.kWebkitMaskBoxImageOutset,
    TCSSPropertyID.kWebkitMaskBoxImageRepeat, TCSSPropertyID.kWebkitTextStrokeWidth,
    TCSSPropertyID.kWebkitTextStrokeColor, TCSSPropertyID.kWhiteSpaceCollapse, TCSSPropertyID.kTextWrapMode);
  { where those of each begin; the last is the end }
  kLonghandPlaces: array[0..141] of Word = (
    0, 3, 14, 16, 25, 27, 44, 50, 52, 55, 58, 60, 62, 65, 69, 74, 80, 82, 85, 88, 90, 92, 95, 99, 102, 104, 108,
    111, 115, 118, 122, 124, 126, 128, 130, 134, 136, 138, 146, 150, 152, 156, 158, 162, 164, 166, 168, 170, 172,
    176, 178, 182, 184, 188, 190, 194, 196, 200, 202, 204, 208, 210, 212, 214, 217, 219, 238, 241, 248, 250, 256,
    260, 262, 266, 268, 271, 275, 277, 279, 281, 284, 287, 291, 293, 295, 298, 307, 309, 314, 317, 319, 321, 325,
    327, 329, 330, 331, 332, 334, 336, 338, 340, 343, 347, 349, 351, 353, 355, 361, 363, 365, 373, 377, 381, 385,
    389, 391, 393, 395, 399, 401, 403, 407, 409, 411, 413, 415, 419, 421, 423, 425, 431, 433, 435, 440, 443, 444,
    445, 446, 451, 453, 455);
