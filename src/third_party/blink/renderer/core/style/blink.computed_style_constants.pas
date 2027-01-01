{ The numbers of pseudo-elements, and sets of them.
  After Chromium 150's third_party/blink/renderer/core/style/
  computed_style_constants.h. Copyright (C) 2000 Lars Knoll, 2003-2009 Apple
  Inc. All rights reserved. Copyright (C) 2006 Graham Dennis, 2009 Torch Mobile
  Inc. LGPL 2 or later, see licences/lgpl-2.txt. Pascal version copyright (c)
  2026 Andrew Christison. }
unit blink.computed_style_constants;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  { first those that a page can have, up to the grammar errors marked in the
    style of an element; then those only Blink itself uses }
  TPseudoId = (
    kPseudoIdNone, kPseudoIdFirstLine, kPseudoIdFirstLetter, kPseudoIdCheckMark, kPseudoIdBefore, kPseudoIdAfter,
    kPseudoIdExpandIcon, kPseudoIdPickerIcon, kPseudoIdInterestButton, kPseudoIdMarker, kPseudoIdBackdrop,
    kPseudoIdSelection, kPseudoIdScrollbar, kPseudoIdScrollMarker, kPseudoIdScrollMarkerGroup, kPseudoIdScrollButton,
    kPseudoIdScrollButtonBlockStart, kPseudoIdScrollButtonInlineStart, kPseudoIdScrollButtonInlineEnd,
    kPseudoIdScrollButtonBlockEnd, kPseudoIdColumn, kPseudoIdSearchText, kPseudoIdTargetText, kPseudoIdHighlight,
    kPseudoIdSpellingError, kPseudoIdGrammarError, kPseudoIdViewTransition, kPseudoIdViewTransitionGroup,
    kPseudoIdViewTransitionGroupChildren, kPseudoIdViewTransitionImagePair, kPseudoIdViewTransitionOld,
    kPseudoIdViewTransitionNew, kPseudoIdOverscrollAreaParent, kPseudoIdFirstLineInherited, kPseudoIdScrollbarThumb,
    kPseudoIdScrollbarButton, kPseudoIdScrollbarTrack, kPseudoIdScrollbarTrackPiece, kPseudoIdScrollbarCorner,
    kPseudoIdScrollMarkerGroupAfter, kPseudoIdScrollMarkerGroupBefore, kPseudoIdResizer, kPseudoIdInputListButton,
    kPseudoIdPlaceholder, kPseudoIdFileSelectorButton, kPseudoIdDetailsContent, kPseudoIdPickerSelect,
    kPseudoIdPermissionIcon, kAfterLastInternalPseudoId, kPseudoIdInvalid);

const
  kFirstPublicPseudoId = kPseudoIdFirstLine;
  kLastTrackedPublicPseudoId = kPseudoIdGrammarError;
  kLastPublicPseudoId = kPseudoIdOverscrollAreaParent;
  kFirstInternalPseudoId = kPseudoIdFirstLineInherited;

type
  TPseudoIdFlags = set of kFirstPublicPseudoId..kLastTrackedPublicPseudoId;

  { What an animation changes while the boxes stay as they are. The layout and the order of the layers must be as if the
    element had such a property all the time, also while its value is none. }
  TAnimatedKind = (kAnimatesOpacity, kAnimatesTransform, kAnimatesTranslate, kAnimatesRotate, kAnimatesScale,
    kAnimatesFilter, kAnimatesBackdropFilter);
  TAnimatedKinds = set of TAnimatedKind;

implementation

end.
