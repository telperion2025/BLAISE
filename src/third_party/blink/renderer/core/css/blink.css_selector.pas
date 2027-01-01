{ One simple selector, such as .a or :hover, and a list of selectors.
  After Chromium 150's third_party/blink/renderer/core/css/css_selector.h, .cc,
  css_selector_list.h, .cc and parser/css_nesting_type.h. Copyright (C)
  1999-2003 Lars Knoll, 1999 Waldo Bastian, 2001 Andreas Schlapbach, 2001-2003
  Dirk Mueller, 2002, 2004-2013 Apple Inc. All rights reserved. Copyright (C)
  2008 David Smith, 2010 Google Inc. LGPL 2 or later, see licences/lgpl-2.txt.
  Pascal version copyright (c) 2026 Andrew Christison.

  A selector such as div > .a.b is an array of these, one for each part: first
  the compound on the right, and in a compound from left to right, so .a, .b,
  div. Relation says how a part is tied to the next. The last part has a mark,
  and in an array with a whole list the last of all has another.

  What is different here:
  - The parts of a list are in an array of Pascal, which may not grow any more
    once there are pointers into it.
  - What only some have is in an object at all times when it is needed: there is
    no union. An invalid list is an empty one.
  - The type of :-webkit-full-screen is kPseudoWebKitFullScreen, since Pascal
    takes kPseudoWebKitFullScreen and kPseudoFullscreen for the same.
  - :link-to() and :active-navigation() are left out, and so are the names that
    this version of Chromium does not know unless it is told to. }
unit blink.css_selector;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses
  blink.heap, blink.vector, blink.optional, blink.atomic_string, blink.qualified_name, blink.css_parser_mode,
  blink.computed_style_constants;

type
  { what a selector is to be matched against }
  TMatchType = (kUnknown,
    { div; *, perhaps with a namespace; #id; .class }
    kTag, kUniversalTag, kId, kClass,
    { :nth-child(2); ::first-line; @page :right }
    kPseudoClass, kPseudoElement, kPagePseudoClass,
    { [foo="bar"], [foo], |=, ~=, *=, ^= and $= }
    kAttributeExact, kAttributeSet, kAttributeHyphen, kAttributeList, kAttributeContain, kAttributeBegin,
    kAttributeEnd);

  TRelationType = (
    { none: the next is of the same compound }
    kSubSelector,
    { a space, >, + and ~ }
    kDescendant, kChild, kDirectAdjacent, kIndirectAdjacent,
    { before ::before and the like; into the shadow tree of a control; ::slotted();
      ::part() }
    kPseudoChild, kUAShadow, kShadowSlot, kShadowPart,
    { in :has(), before the first compound }
    kRelativeDescendant, kRelativeChild, kRelativeDirectAdjacent, kRelativeIndirectAdjacent);

  TPseudoType = (
    kPseudoActive, kPseudoActiveOption, kPseudoActiveViewTransition, kPseudoActiveViewTransitionType, kPseudoAfter,
    kPseudoAnimatedImage, kPseudoAny, kPseudoAnyLink, kPseudoAutofill, kPseudoAutofillPreviewed,
    kPseudoAutofillSelected, kPseudoBackdrop, kPseudoBefore, kPseudoCheckMark, kPseudoChecked, kPseudoCornerPresent,
    kPseudoCurrent, kPseudoDecrement, kPseudoDefault, kPseudoDetailsContent, kPseudoDialogInTopLayer, kPseudoDisabled,
    kPseudoDoubleButton, kPseudoDrag, kPseudoEmpty, kPseudoEnabled, kPseudoEnd, kPseudoExpandIcon,
    kPseudoFileSelectorButton, kPseudoFiltered, kPseudoFirstChild, kPseudoFirstLetter, kPseudoFirstLine,
    kPseudoFirstOfType, kPseudoFirstPage, kPseudoFocus, kPseudoFocusVisible, kPseudoFocusWithin, kPseudoFullPageMedia,
    kPseudoHasSlotted, kPseudoHorizontal, kPseudoHover, kPseudoIncrement, kPseudoIndeterminate, kPseudoInterestButton,
    kPseudoInterestSource, kPseudoInterestTarget, kPseudoInvalid, kPseudoIs, kPseudoLang, kPseudoLastChild,
    kPseudoLastOfType, kPseudoLeftPage, kPseudoLink, kPseudoMarker, kPseudoModal, kPseudoNoButton, kPseudoNot,
    kPseudoNthChild, kPseudoNthLastChild, kPseudoNthLastOfType, kPseudoNthOfType, kPseudoOnlyChild, kPseudoOnlyOfType,
    kPseudoOptional, kPseudoParent, kPseudoPart, kPseudoPermissionGranted, kPseudoPermissionIcon, kPseudoPlaceholder,
    kPseudoPlaceholderShown, kPseudoReadOnly, kPseudoReadWrite, kPseudoRequired, kPseudoResizer, kPseudoRightPage,
    kPseudoRoot, kPseudoScope, kPseudoScrollbar, kPseudoScrollbarButton, kPseudoScrollbarCorner,
    kPseudoScrollbarThumb, kPseudoScrollbarTrack, kPseudoScrollbarTrackPiece, kPseudoSearchText, kPseudoPickerIcon,
    kPseudoPicker, kPseudoSelectHasSlottedButton, kPseudoSelection, kPseudoSingleButton, kPseudoStart, kPseudoState,
    kPseudoTarget, kPseudoTextField, kPseudoToolFormActive, kPseudoToolSubmitActive, kPseudoUnknown, kPseudoUnparsed,
    kPseudoUserInvalid, kPseudoUserValid, kPseudoValid, kPseudoVertical, kPseudoVisited, kPseudoWebKitAutofill,
    kPseudoWebkitAnyLink, kPseudoWhere, kPseudoWindowInactive,
    kPseudoWebKitFullScreen, kPseudoWebKitFullScreenAncestor,
    kPseudoFullscreen, kPseudoInRange, kPseudoOutOfRange, kPseudoPictureInPicture, kPseudoXrOverlay,
    kPseudoWebKitCustomElement, kPseudoBlinkInternalElement, kPseudoColumn, kPseudoCue, kPseudoDefined, kPseudoDir,
    kPseudoFutureCue, kPseudoGrammarError, kPseudoHas, kPseudoHasDatalist, kPseudoHighlight, kPseudoHost,
    kPseudoHostContext, kPseudoHostHasNonAutoAppearance, kPseudoIsHtml, kPseudoListBox,
    kPseudoMenulistPopoverWithMenubarAnchor, kPseudoMenulistPopoverWithMenulistAnchor, kPseudoMultiSelectFocus,
    kPseudoOpen, kPseudoPastCue, kPseudoPopoverInTopLayer, kPseudoPopoverOpen, kPseudoRelativeAnchor, kPseudoSlotted,
    kPseudoSpatialNavigationFocus, kPseudoSpellingError, kPseudoTargetText, kPseudoUnboundedElementInactive,
    kPseudoVideoPersistent, kPseudoVideoPersistentAncestor, kPseudoTargetAfter, kPseudoTargetBefore,
    kPseudoTargetCurrent, kPseudoViewTransition, kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren,
    kPseudoViewTransitionImagePair, kPseudoViewTransitionNew, kPseudoViewTransitionOld, kPseudoScrollMarker,
    kPseudoScrollMarkerGroup, kPseudoScrollButton, kPseudoOverscrollTarget, kPseudoOverscrollAreaParent,
    kPseudoOverscrollOpen, kPseudoLinkTo, kPseudoActiveNavigation, kPseudoPlaying, kPseudoPaused, kPseudoSeeking,
    kPseudoBuffering, kPseudoStalled, kPseudoMuted, kPseudoVolumeLocked);

  {$scopedenums on}
  { the i or s after the value of an attribute }
  TAttributeMatchType = (kCaseSensitive, kCaseInsensitive, kCaseSensitiveAlways);

  { What a rule is nested in. This is in order: what holds more comes later. }
  TCSSNestingType = (
    { nothing: & is :scope }
    kNone,
    { @scope }
    kScope,
    { another rule }
    kNesting,
    { @function, which is much like kNesting, and @mixin }
    kFunction, kMixin);
  {$scopedenums off}

const
  kIdSpecificity = $010000;
  kClassLikeSpecificity = $000100;
  kTagSpecificity = $000001;

type
  PCSSSelector = ^TCSSSelector;
  TCSSSelectorList = class;
  TAtomicStrings = TVector<TAtomicString>;

  { a rule with rules in it: a StyleRule descends from this }
  TNestingParent = class(TGarbageCollected)
  public
    function FirstSelector: PCSSSelector; virtual; abstract;
  end;

  TCSSSelector = record
  private
    { of a tag: its name; of others their value, if there is no rare data }
    FQName: TQualifiedName;
    FValue: TAtomicString;
    { of & the rule around it; else the rare data, or nil }
    FObject: TGarbageCollected;
    FMatch: TMatchType;
    FRelation: TRelationType;
    FPseudoType: TPseudoType;
    FAttributeMatch: TAttributeMatchType;
    FLegacyCaseInsensitiveMatch: Boolean;
    FIsLastInSelectorList, FIsLastInComplexSelector: Boolean;
    FIsForPage, FIsImplicit, FIsCoveredByBucketing, FIsScopeContaining: Boolean;
    { |div, which is not the same as div }
    FHasEmptyPrefix: Boolean;
    procedure CreateRareData;
    function SpecificityForOneSelector: LongWord;
    function SpecificityForPage: LongWord;
    procedure SerializeSimpleSelector(var Text: UnicodeString; ExpandPseudoReferences: Boolean; ScopeId: PtrUInt);
    function SerializeCompound(var Text: UnicodeString; ExpandPseudoReferences: Boolean;
      ScopeId: PtrUInt): PCSSSelector;
    function SelectorTextInternal(ExpandPseudoReferences: Boolean; ScopeId: PtrUInt): UnicodeString;
  public
    class operator Initialize(var S: TCSSSelector);
    constructor CreateTag(const Name: TQualifiedName; AIsImplicit: Boolean = False;
      AHasEmptyPrefix: Boolean = False);
    constructor CreateAttribute(const Name: TQualifiedName; ACaseSensitivity: TAttributeMatchType); overload;
    constructor CreateAttribute(AMatch: TMatchType; const Name: TQualifiedName;
      ACaseSensitivity: TAttributeMatchType; const AValue: TAtomicString); overload;
    { & }
    constructor CreateParent(AParentRule: TNestingParent; AIsImplicit: Boolean);
    { a pseudo-class without arguments }
    constructor CreatePseudo(const Name: TAtomicString; AIsImplicit: Boolean);

    { the text of it and all that comes after, which is left of it }
    function SelectorText: UnicodeString;
    { the same with :is(...) for &, and a name with the number for :scope }
    function SelectorTextExpandingPseudoReferences(ScopeId: PtrUInt): UnicodeString;
    { of it and all that comes after }
    function Specificity: LongWord;

    { an internal name of Blink counts only in its own style sheet }
    procedure UpdatePseudoType(const Name: TAtomicString; HasArguments: Boolean; Mode: TCSSParserMode);
    procedure UpdatePseudoPage(const Name: TAtomicString);
    { keeps the text of a selector that could not be read }
    procedure SetUnparsedPlaceholder(NestingType: TCSSNestingType; const Text: TAtomicString);
    procedure SetWhere(List: TCSSSelectorList);
    procedure SetValue(const AValue: TAtomicString; MatchLowerCase: Boolean = False);
    procedure SetArgument(const AValue: TAtomicString);
    procedure SetArgumentList(const Arguments: TAtomicStrings);
    procedure SetSelectorList(List: TCSSSelectorList);
    procedure SetIdentList(const Idents: TAtomicStrings);
    procedure SetContainsPseudoInsideHasPseudoClass;
    procedure SetContainsComplexLogicalCombinationsInsideHasPseudoClass;
    procedure SetHasArgumentMatchInShadowTree;
    { :nth-child(An+B of List) }
    procedure SetNth(A, B: LongInt; List: TCSSSelectorList);

    { the next part of the same complex selector, or nil }
    function NextSimpleSelector: PCSSSelector; inline;
    function GetNestingType: TCSSNestingType;
    { the same in another rule, if it or its arguments have & }
    function Renest(NewParent: TNestingParent): TOptional<TCSSSelector>;
    { of a tag; an empty local name is * }
    function TagQName: TQualifiedName; inline;
    function Attribute: TQualifiedName; inline;
    { of an attribute: its name, only to look at it }
    function AttributeImpl: PQualifiedNameImpl; inline;
    { only of & }
    function ParentRule: TNestingParent; inline;
    { to match against, and as it was written }
    function Value: TAtomicString;
    { the same as Value = Text, without a copy of it }
    function HasValue(const Text: TAtomicString): Boolean;
    function SerializingValue: TAtomicString;
    function Argument: TAtomicString;
    function ArgumentList: TAtomicStrings;
    { names; an empty one is * }
    function IdentList: TAtomicStrings;
    { of :is() and the like, or nil }
    function SelectorList: TCSSSelectorList;
    { the same, but of & the selectors of the rule around it }
    function SelectorListOrParent: PCSSSelector;
    function ContainsPseudoInsideHasPseudoClass: Boolean;
    function ContainsComplexLogicalCombinationsInsideHasPseudoClass: Boolean;
    function HasArgumentMatchInShadowTree: Boolean;
    { Count from 1 }
    function MatchNth(Count: LongWord): Boolean;

    class function GetPseudoId(PseudoType: TPseudoType): TPseudoId; overload; static;
    class function IsAdjacentRelation(ARelation: TRelationType): Boolean; static; inline;
    { can it change without a change of the document? }
    class function SupportsPseudoStateChange(PseudoType: TPseudoType): Boolean; static;
    { a pseudo-element that is an element of a shadow tree of Blink's }
    class function IsElementBacked(PseudoType: TPseudoType): Boolean; static;
    function IsElementBackedPseudoElement: Boolean;
    function IsAttributeSelector: Boolean; inline;
    function IsHostPseudoClass: Boolean; inline;
    function IsOrContainsHostPseudoClass: Boolean;
    function IsUserActionPseudoClass: Boolean;
    function IsIdClassOrAttributeSelector: Boolean;
    function IsDeeplyHostPseudoClass: Boolean;
    function IsPseudoParent: Boolean; inline;
    { no combinators, not even in its arguments }
    function IsFullyCompound: Boolean;
    function HasLinkOrVisited: Boolean;
    function HasVisited: Boolean;
    function MatchesPseudoElement: Boolean;
    function IsAllowedInParentPseudo: Boolean;
    function IsTreeAbidingPseudoElement: Boolean;
    function IsAllowedAfterPart: Boolean;
    function CrossesTreeScopes: Boolean;
    { :first-child and the like }
    function IsChildIndexedSelector: Boolean;
    procedure Trace(Visitor: TVisitor);

    property Match: TMatchType read FMatch write FMatch;
    property Relation: TRelationType read FRelation write FRelation;
    property PseudoType: TPseudoType read FPseudoType;
    property AttributeMatch: TAttributeMatchType read FAttributeMatch;
    { HTML has it that the value of this attribute is the same in capitals }
    property LegacyCaseInsensitiveMatch: Boolean read FLegacyCaseInsensitiveMatch;
    property IsLastInSelectorList: Boolean read FIsLastInSelectorList write FIsLastInSelectorList;
    property IsLastInComplexSelector: Boolean read FIsLastInComplexSelector write FIsLastInComplexSelector;
    { it is that of @page }
    property IsForPage: Boolean read FIsForPage write FIsForPage;
    { nobody wrote it }
    property IsImplicit: Boolean read FIsImplicit;
    { a rule set found the rule by this, so it need not be looked at again }
    property IsCoveredByBucketing: Boolean read FIsCoveredByBucketing write FIsCoveredByBucketing;
    { :scope or & is in it }
    property IsScopeContaining: Boolean read FIsScopeContaining write FIsScopeContaining;
  end;

  TCSSSelectors = array of TCSSSelector;

  TCSSSelectorList = class(TGarbageCollected)
  private
    FSelectors: TCSSSelectors;
  public
    { marks the last of them. The list is not valid if there are none }
    constructor Create(const Selectors: TCSSSelectors);
    procedure Trace(Visitor: TVisitor); override;
    function Copy: TCSSSelectorList;
    function IsValid: Boolean; inline;
    { nil if it is not valid }
    function First: PCSSSelector; inline;
    { the first part of the next complex selector, or nil }
    class function Next(Current: PCSSSelector): PCSSSelector; static;
    class function IsSingleComplexSelector(AFirst: PCSSSelector): Boolean; overload; static;
    function IsSingleComplexSelector: Boolean; overload;
    { counts all parts }
    function ComputeLength: SizeInt; inline;
    class function CopyOf(AFirst: PCSSSelector): TCSSSelectors; static;
    function MaximumSpecificity: LongWord;
    class function SelectorsText(AFirst: PCSSSelector): UnicodeString; overload; static;
    function SelectorsText: UnicodeString; overload;
    { True if there was something to change }
    class function Renest(AFirst: PCSSSelector; NewParent: TNestingParent;
      out Selectors: TCSSSelectors): Boolean; overload; static;
    function Renest(NewParent: TNestingParent): TCSSSelectorList; overload;
  end;

var
  { set when the program starts: *, in all namespaces }
  AnyQName: TQualifiedName;

{ the type for the name, which is in small letters; kPseudoUnknown if there is no such one }
function ParsePseudoType(const Name: TAtomicString; HasArguments: Boolean): TPseudoType;
function ConvertRelationToRelative(Relation: TRelationType): TRelationType;

implementation

uses blink.string_view, blink.string_functions, blink.css_markup;

type
  { What most selectors do not have. There are thousands of selectors in a page, so each one only points to this. }
  TRareData = class(TGarbageCollected)
  public
    MatchingValue, SerializingValue: TAtomicString;
    Attribute: TQualifiedName;
    NthA, NthB: LongInt;
    ContainsPseudo, ContainsComplexLogicalCombinations, ArgumentMatchInShadowTree: Boolean;
    UnparsedNestingType: TCSSNestingType;
    Argument: TAtomicString;
    ArgumentList: TAtomicStrings;
    SelectorList: TCSSSelectorList;
    IdentList: TAtomicStrings;
    procedure Trace(Visitor: TVisitor); override;
    function Renest(NewParent: TNestingParent): TRareData;
  end;

type
  TNameToPseudo = record
    Name: UnicodeString;
    PseudoType: TPseudoType;
  end;

const
  { in the order of their letters }
  kPseudoTypesWithoutArguments: array[0..122] of TNameToPseudo = (
    (Name: '-internal-autofill-previewed'; PseudoType: kPseudoAutofillPreviewed),
    (Name: '-internal-autofill-selected'; PseudoType: kPseudoAutofillSelected),
    (Name: '-internal-dialog-in-top-layer'; PseudoType: kPseudoDialogInTopLayer),
    (Name: '-internal-has-datalist'; PseudoType: kPseudoHasDatalist),
    (Name: '-internal-is-html'; PseudoType: kPseudoIsHtml),
    (Name: '-internal-list-box'; PseudoType: kPseudoListBox),
    (Name: '-internal-media-controls-overlay-cast-button'; PseudoType: kPseudoWebKitCustomElement),
    (Name: '-internal-menulist-popover-with-menubar-anchor'; PseudoType: kPseudoMenulistPopoverWithMenubarAnchor),
    (Name: '-internal-menulist-popover-with-menulist-anchor'; PseudoType: kPseudoMenulistPopoverWithMenulistAnchor),
    (Name: '-internal-multi-select-focus'; PseudoType: kPseudoMultiSelectFocus),
    (Name: '-internal-overscroll-target'; PseudoType: kPseudoOverscrollTarget),
    (Name: '-internal-popover-in-top-layer'; PseudoType: kPseudoPopoverInTopLayer),
    (Name: '-internal-relative-anchor'; PseudoType: kPseudoRelativeAnchor),
    (Name: '-internal-select-has-slotted-button'; PseudoType: kPseudoSelectHasSlottedButton),
    (Name: '-internal-shadow-host-has-non-auto-appearance'; PseudoType: kPseudoHostHasNonAutoAppearance),
    (Name: '-internal-spatial-navigation-focus'; PseudoType: kPseudoSpatialNavigationFocus),
    (Name: '-internal-text-field'; PseudoType: kPseudoTextField),
    (Name: '-internal-unbounded-element-inactive'; PseudoType: kPseudoUnboundedElementInactive),
    (Name: '-internal-video-persistent'; PseudoType: kPseudoVideoPersistent),
    (Name: '-internal-video-persistent-ancestor'; PseudoType: kPseudoVideoPersistentAncestor),
    (Name: '-webkit-any-link'; PseudoType: kPseudoWebkitAnyLink),
    (Name: '-webkit-autofill'; PseudoType: kPseudoWebKitAutofill),
    (Name: '-webkit-drag'; PseudoType: kPseudoDrag),
    (Name: '-webkit-full-page-media'; PseudoType: kPseudoFullPageMedia),
    (Name: '-webkit-full-screen'; PseudoType: kPseudoWebKitFullScreen),
    (Name: '-webkit-full-screen-ancestor'; PseudoType: kPseudoWebKitFullScreenAncestor),
    (Name: '-webkit-resizer'; PseudoType: kPseudoResizer),
    (Name: '-webkit-scrollbar'; PseudoType: kPseudoScrollbar),
    (Name: '-webkit-scrollbar-button'; PseudoType: kPseudoScrollbarButton),
    (Name: '-webkit-scrollbar-corner'; PseudoType: kPseudoScrollbarCorner),
    (Name: '-webkit-scrollbar-thumb'; PseudoType: kPseudoScrollbarThumb),
    (Name: '-webkit-scrollbar-track'; PseudoType: kPseudoScrollbarTrack),
    (Name: '-webkit-scrollbar-track-piece'; PseudoType: kPseudoScrollbarTrackPiece),
    (Name: 'active'; PseudoType: kPseudoActive),
    (Name: 'active-view-transition'; PseudoType: kPseudoActiveViewTransition),
    (Name: 'after'; PseudoType: kPseudoAfter),
    (Name: 'any-link'; PseudoType: kPseudoAnyLink),
    (Name: 'autofill'; PseudoType: kPseudoAutofill),
    (Name: 'backdrop'; PseudoType: kPseudoBackdrop),
    (Name: 'before'; PseudoType: kPseudoBefore),
    (Name: 'checked'; PseudoType: kPseudoChecked),
    (Name: 'checkmark'; PseudoType: kPseudoCheckMark),
    (Name: 'column'; PseudoType: kPseudoColumn),
    (Name: 'corner-present'; PseudoType: kPseudoCornerPresent),
    (Name: 'cue'; PseudoType: kPseudoWebKitCustomElement),
    (Name: 'current'; PseudoType: kPseudoCurrent),
    (Name: 'decrement'; PseudoType: kPseudoDecrement),
    (Name: 'default'; PseudoType: kPseudoDefault),
    (Name: 'defined'; PseudoType: kPseudoDefined),
    (Name: 'details-content'; PseudoType: kPseudoDetailsContent),
    (Name: 'disabled'; PseudoType: kPseudoDisabled),
    (Name: 'double-button'; PseudoType: kPseudoDoubleButton),
    (Name: 'empty'; PseudoType: kPseudoEmpty),
    (Name: 'enabled'; PseudoType: kPseudoEnabled),
    (Name: 'end'; PseudoType: kPseudoEnd),
    (Name: 'file-selector-button'; PseudoType: kPseudoFileSelectorButton),
    (Name: 'first'; PseudoType: kPseudoFirstPage),
    (Name: 'first-child'; PseudoType: kPseudoFirstChild),
    (Name: 'first-letter'; PseudoType: kPseudoFirstLetter),
    (Name: 'first-line'; PseudoType: kPseudoFirstLine),
    (Name: 'first-of-type'; PseudoType: kPseudoFirstOfType),
    (Name: 'focus'; PseudoType: kPseudoFocus),
    (Name: 'focus-visible'; PseudoType: kPseudoFocusVisible),
    (Name: 'focus-within'; PseudoType: kPseudoFocusWithin),
    (Name: 'fullscreen'; PseudoType: kPseudoFullscreen),
    (Name: 'future'; PseudoType: kPseudoFutureCue),
    (Name: 'grammar-error'; PseudoType: kPseudoGrammarError),
    (Name: 'granted'; PseudoType: kPseudoPermissionGranted),
    (Name: 'horizontal'; PseudoType: kPseudoHorizontal),
    (Name: 'host'; PseudoType: kPseudoHost),
    (Name: 'hover'; PseudoType: kPseudoHover),
    (Name: 'in-range'; PseudoType: kPseudoInRange),
    (Name: 'increment'; PseudoType: kPseudoIncrement),
    (Name: 'indeterminate'; PseudoType: kPseudoIndeterminate),
    (Name: 'interest-button'; PseudoType: kPseudoInterestButton),
    (Name: 'interest-source'; PseudoType: kPseudoInterestSource),
    (Name: 'interest-target'; PseudoType: kPseudoInterestTarget),
    (Name: 'invalid'; PseudoType: kPseudoInvalid),
    (Name: 'last-child'; PseudoType: kPseudoLastChild),
    (Name: 'last-of-type'; PseudoType: kPseudoLastOfType),
    (Name: 'left'; PseudoType: kPseudoLeftPage),
    (Name: 'link'; PseudoType: kPseudoLink),
    (Name: 'marker'; PseudoType: kPseudoMarker),
    (Name: 'modal'; PseudoType: kPseudoModal),
    (Name: 'no-button'; PseudoType: kPseudoNoButton),
    (Name: 'only-child'; PseudoType: kPseudoOnlyChild),
    (Name: 'only-of-type'; PseudoType: kPseudoOnlyOfType),
    (Name: 'open'; PseudoType: kPseudoOpen),
    (Name: 'optional'; PseudoType: kPseudoOptional),
    (Name: 'out-of-range'; PseudoType: kPseudoOutOfRange),
    (Name: 'past'; PseudoType: kPseudoPastCue),
    (Name: 'permission-icon'; PseudoType: kPseudoPermissionIcon),
    (Name: 'picker-icon'; PseudoType: kPseudoPickerIcon),
    (Name: 'picture-in-picture'; PseudoType: kPseudoPictureInPicture),
    (Name: 'placeholder'; PseudoType: kPseudoPlaceholder),
    (Name: 'placeholder-shown'; PseudoType: kPseudoPlaceholderShown),
    (Name: 'popover-open'; PseudoType: kPseudoPopoverOpen),
    (Name: 'read-only'; PseudoType: kPseudoReadOnly),
    (Name: 'read-write'; PseudoType: kPseudoReadWrite),
    (Name: 'required'; PseudoType: kPseudoRequired),
    (Name: 'right'; PseudoType: kPseudoRightPage),
    (Name: 'root'; PseudoType: kPseudoRoot),
    (Name: 'scope'; PseudoType: kPseudoScope),
    (Name: 'scroll-marker'; PseudoType: kPseudoScrollMarker),
    (Name: 'scroll-marker-group'; PseudoType: kPseudoScrollMarkerGroup),
    (Name: 'search-text'; PseudoType: kPseudoSearchText),
    (Name: 'selection'; PseudoType: kPseudoSelection),
    (Name: 'single-button'; PseudoType: kPseudoSingleButton),
    (Name: 'spelling-error'; PseudoType: kPseudoSpellingError),
    (Name: 'start'; PseudoType: kPseudoStart),
    (Name: 'target'; PseudoType: kPseudoTarget),
    (Name: 'target-after'; PseudoType: kPseudoTargetAfter),
    (Name: 'target-before'; PseudoType: kPseudoTargetBefore),
    (Name: 'target-current'; PseudoType: kPseudoTargetCurrent),
    (Name: 'target-text'; PseudoType: kPseudoTargetText),
    (Name: 'user-invalid'; PseudoType: kPseudoUserInvalid),
    (Name: 'user-valid'; PseudoType: kPseudoUserValid),
    (Name: 'valid'; PseudoType: kPseudoValid),
    (Name: 'vertical'; PseudoType: kPseudoVertical),
    (Name: 'view-transition'; PseudoType: kPseudoViewTransition),
    (Name: 'visited'; PseudoType: kPseudoVisited),
    (Name: 'window-inactive'; PseudoType: kPseudoWindowInactive),
    (Name: 'xr-overlay'; PseudoType: kPseudoXrOverlay));
  kPseudoTypesWithArguments: array[0..27] of TNameToPseudo = (
    (Name: '-webkit-any'; PseudoType: kPseudoAny),
    (Name: 'active-navigation'; PseudoType: kPseudoActiveNavigation),
    (Name: 'active-view-transition-type'; PseudoType: kPseudoActiveViewTransitionType),
    (Name: 'cue'; PseudoType: kPseudoCue),
    (Name: 'dir'; PseudoType: kPseudoDir),
    (Name: 'has'; PseudoType: kPseudoHas),
    (Name: 'highlight'; PseudoType: kPseudoHighlight),
    (Name: 'host'; PseudoType: kPseudoHost),
    (Name: 'host-context'; PseudoType: kPseudoHostContext),
    (Name: 'is'; PseudoType: kPseudoIs),
    (Name: 'lang'; PseudoType: kPseudoLang),
    (Name: 'link-to'; PseudoType: kPseudoLinkTo),
    (Name: 'not'; PseudoType: kPseudoNot),
    (Name: 'nth-child'; PseudoType: kPseudoNthChild),
    (Name: 'nth-last-child'; PseudoType: kPseudoNthLastChild),
    (Name: 'nth-last-of-type'; PseudoType: kPseudoNthLastOfType),
    (Name: 'nth-of-type'; PseudoType: kPseudoNthOfType),
    (Name: 'part'; PseudoType: kPseudoPart),
    (Name: 'picker'; PseudoType: kPseudoPicker),
    (Name: 'scroll-button'; PseudoType: kPseudoScrollButton),
    (Name: 'slotted'; PseudoType: kPseudoSlotted),
    (Name: 'state'; PseudoType: kPseudoState),
    (Name: 'view-transition-group'; PseudoType: kPseudoViewTransitionGroup),
    (Name: 'view-transition-group-children'; PseudoType: kPseudoViewTransitionGroupChildren),
    (Name: 'view-transition-image-pair'; PseudoType: kPseudoViewTransitionImagePair),
    (Name: 'view-transition-new'; PseudoType: kPseudoViewTransitionNew),
    (Name: 'view-transition-old'; PseudoType: kPseudoViewTransitionOld),
    (Name: 'where'; PseudoType: kPseudoWhere));

procedure TRareData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(SelectorList);
end;

{ The same with another rule around it. What has not changed is shared. }
function TRareData.Renest(NewParent: TNestingParent): TRareData;
var NewList: TCSSSelectorList;
begin
  if SelectorList = nil then Exit(Self);
  NewList := SelectorList.Renest(NewParent);
  if NewList = SelectorList then Exit(Self);
  Result := TRareData.Create;
  Result.MatchingValue := MatchingValue;
  Result.SerializingValue := SerializingValue;
  Result.Attribute := Attribute;
  Result.NthA := NthA;
  Result.NthB := NthB;
  Result.ContainsPseudo := ContainsPseudo;
  Result.ContainsComplexLogicalCombinations := ContainsComplexLogicalCombinations;
  Result.ArgumentMatchInShadowTree := ArgumentMatchInShadowTree;
  Result.UnparsedNestingType := UnparsedNestingType;
  Result.Argument := Argument;
  Result.ArgumentList := ArgumentList;
  Result.IdentList := IdentList;
  Result.SelectorList := NewList;
end;

{ Looks in a sorted table. }
function FindPseudoType(const Table: array of TNameToPseudo; const Name: UnicodeString): TPseudoType;
var Low, High, Middle, Order: SizeInt;
begin
  Low := 0;
  High := Length(Table) - 1;
  while Low <= High do
  begin
    Middle := (Low + High) div 2;
    Order := CompareIgnoringAsciiCase(TStringView.Create(Name), PWideChar(Table[Middle].Name));
    if Order = 0 then Exit(Table[Middle].PseudoType);
    if Order > 0 then Low := Middle + 1 else High := Middle - 1;
  end;
  Result := kPseudoUnknown;
end;

{  }
function ParsePseudoType(const Name: TAtomicString; HasArguments: Boolean): TPseudoType;
begin
  if HasArguments then Result := FindPseudoType(kPseudoTypesWithArguments, Name)
  else Result := FindPseudoType(kPseudoTypesWithoutArguments, Name);
  if Result <> kPseudoUnknown then Exit;
  { Old pages use many of these names, so one that is not known is no mistake. }
  if StartsWith(Name.Text, '-webkit-') then Exit(kPseudoWebKitCustomElement);
  if StartsWith(Name.Text, '-internal-') then Exit(kPseudoBlinkInternalElement);
end;

{ For :has(), where the way goes from the element to what is in it. }
function ConvertRelationToRelative(Relation: TRelationType): TRelationType;
begin
  case Relation of
    kSubSelector, kDescendant: Result := kRelativeDescendant;
    kChild: Result := kRelativeChild;
    kDirectAdjacent: Result := kRelativeDirectAdjacent;
    kIndirectAdjacent: Result := kRelativeIndirectAdjacent;
  else
    Result := Relation;
  end;
end;

{ in no namespace; the same for all others is that case counts in their values }
function IsCaseSensitiveAttribute(const Name: TQualifiedName): Boolean;
begin
  if Name.HasPrefix or not Name.NamespaceURI.IsEmpty then Exit(True);
  case Name.Impl.HTMLAttr of
    kAcceptAttr, kAcceptCharsetAttr, kAlignAttr, kAlinkAttr, kAxisAttr, kBgcolorAttr, kCharsetAttr, kCheckedAttr,
    kClearAttr, kCodetypeAttr, kColorAttr, kCompactAttr, kDeclareAttr, kDeferAttr, kDirAttr, kDirectionAttr,
    kDisabledAttr, kEnctypeAttr, kFaceAttr, kFrameAttr, kHreflangAttr, kHttpEquivAttr, kLangAttr, kLanguageAttr,
    kLinkAttr, kMediaAttr, kMethodAttr, kMultipleAttr, kNohrefAttr, kNoresizeAttr, kNoshadeAttr, kNowrapAttr,
    kReadonlyAttr, kRelAttr, kRevAttr, kRulesAttr, kScopeAttr, kScrollingAttr, kSelectedAttr, kShapeAttr, kTargetAttr,
    kTextAttr, kTypeAttr, kValignAttr, kValuetypeAttr, kVlinkAttr:
      Result := False;
  else
    Result := True;
  end;
end;

{ TCSSSelector }

class operator TCSSSelector.Initialize(var S: TCSSSelector);
begin
  S.FQName := Default(TQualifiedName);
  S.FObject := nil;
  S.FMatch := kUnknown;
  S.FRelation := kSubSelector;
  S.FPseudoType := kPseudoUnknown;
  S.FAttributeMatch := TAttributeMatchType.kCaseSensitive;
  S.FLegacyCaseInsensitiveMatch := False;
  S.FIsLastInSelectorList := False;
  S.FIsLastInComplexSelector := False;
  S.FIsForPage := False;
  S.FIsImplicit := False;
  S.FIsCoveredByBucketing := False;
  S.FIsScopeContaining := False;
  S.FHasEmptyPrefix := False;
end;

{ The name of an element, or * for any. }
constructor TCSSSelector.CreateTag(const Name: TQualifiedName; AIsImplicit, AHasEmptyPrefix: Boolean);
begin
  Self := Default(TCSSSelector);
  FPseudoType := kPseudoUnknown;
  if (Name = AnyQName) or Name.LocalName.IsEmpty then FMatch := kUniversalTag else FMatch := kTag;
  FQName := Name;
  FIsImplicit := AIsImplicit;
  FHasEmptyPrefix := AHasEmptyPrefix;
end;

{  }
constructor TCSSSelector.CreateAttribute(const Name: TQualifiedName; ACaseSensitivity: TAttributeMatchType);
begin
  Self := Default(TCSSSelector);
  FPseudoType := kPseudoUnknown;
  FMatch := kAttributeSet;
  FQName := Name;
  FAttributeMatch := ACaseSensitivity;
  { In HTML, type="TEXT" is the same as type="text". }
  FLegacyCaseInsensitiveMatch := not IsCaseSensitiveAttribute(Name) and
    (ACaseSensitivity <> TAttributeMatchType.kCaseSensitiveAlways);
end;

constructor TCSSSelector.CreateAttribute(AMatch: TMatchType; const Name: TQualifiedName;
  ACaseSensitivity: TAttributeMatchType; const AValue: TAtomicString);
begin
  Self := TCSSSelector.CreateAttribute(Name, ACaseSensitivity);
  FMatch := AMatch;
  FValue := AValue;
end;

{ &, which leads to the rule around this one. }
constructor TCSSSelector.CreateParent(AParentRule: TNestingParent; AIsImplicit: Boolean);
begin
  Self := Default(TCSSSelector);
  FMatch := kPseudoClass;
  FPseudoType := kPseudoParent;
  FObject := AParentRule;
  FIsImplicit := AIsImplicit;
end;

{ A pseudo-class without an argument. }
constructor TCSSSelector.CreatePseudo(const Name: TAtomicString; AIsImplicit: Boolean);
begin
  Self := Default(TCSSSelector);
  FMatch := kPseudoClass;
  FPseudoType := FindPseudoType(kPseudoTypesWithoutArguments, Name);
  FValue := Name;
  FIsImplicit := AIsImplicit;
end;

procedure TCSSSelector.CreateRareData;
var Rare: TRareData;
begin
  if FObject <> nil then Exit;
  Rare := TRareData.Create;
  Rare.MatchingValue := FValue;
  Rare.SerializingValue := FValue;
  FObject := Rare;
end;

{ The greatest among the selectors of a list. A pseudo-element does not count for &, which cannot stand for one. }
function MaximumSpecificityOf(First: PCSSSelector; ForParent: Boolean): LongWord;
var Specificity: LongWord;
begin
  Result := 0;
  while First <> nil do
  begin
    if not ForParent or First.IsAllowedInParentPseudo then
    begin
      Specificity := First.Specificity;
      if Specificity > Result then Result := Specificity;
    end;
    First := TCSSSelectorList.Next(First);
  end;
end;

{ How much a selector counts: first the number of ids, then classes, then names of elements. Each has 8 bits here. }
function TCSSSelector.Specificity: LongWord;
const
  kIdMask = $FF0000;
  kClassMask = $00FF00;
  kElementMask = $0000FF;
var
  Selector: PCSSSelector;
  Sum: LongWord;
begin
  if FIsForPage then Exit(SpecificityForPage);
  Result := 0;
  Selector := @Self;
  while Selector <> nil do
  begin
    { none of the three goes over into the next }
    Sum := Result + Selector.SpecificityForOneSelector;
    if Sum and kIdMask < Result and kIdMask then Result := Result or kIdMask
    else if Sum and kClassMask < Result and kClassMask then Result := Result or kClassMask
    else if Sum and kElementMask < Result and kElementMask then Result := Result or kElementMask
    else Result := Sum;
    Selector := Selector.NextSimpleSelector;
  end;
end;

{  }
function TCSSSelector.SpecificityForOneSelector: LongWord;

  function OfList: LongWord;
  begin
    if SelectorList = nil then Result := 0 else Result := SelectorList.MaximumSpecificity;
  end;

begin
  case FMatch of
    kId: Result := kIdSpecificity;
    kPseudoClass:
      case FPseudoType of
        { :where() is there to count for nothing. }
        kPseudoWhere, kPseudoRelativeAnchor: Result := 0;
        kPseudoHost, kPseudoHostContext, kPseudoNthChild, kPseudoNthLastChild:
          Result := kClassLikeSpecificity + OfList;
        kPseudoNot, kPseudoIs, kPseudoHas: Result := OfList;
        kPseudoParent: Result := MaximumSpecificityOf(SelectorListOrParent, True);
        kPseudoScope: if FIsImplicit then Result := 0 else Result := kClassLikeSpecificity;
      else
        Result := kClassLikeSpecificity;
      end;
    kPseudoElement:
      case FPseudoType of
        kPseudoSlotted: Result := kTagSpecificity + OfList;
        kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren, kPseudoViewTransitionImagePair,
        kPseudoViewTransitionOld, kPseudoViewTransitionNew:
          if (IdentList.Size = 1) and IdentList[0].IsEmpty then Result := 0 else Result := kTagSpecificity;
      else
        Result := kTagSpecificity;
      end;
    kTag: Result := kTagSpecificity;
    kUniversalTag, kUnknown, kPagePseudoClass: Result := 0;
  else
    Result := kClassLikeSpecificity;
  end;
end;

function TCSSSelector.SpecificityForPage: LongWord;
var Part: PCSSSelector;
begin
  Result := 0;
  Part := @Self;
  while Part <> nil do
  begin
    if Part.FMatch = kTag then Inc(Result, 4)
    else if Part.FMatch = kPagePseudoClass then
      if Part.FPseudoType = kPseudoFirstPage then Inc(Result, 2) else Inc(Result);
    Part := Part.NextSimpleSelector;
  end;
end;

{ The number under which the style of a pseudo-element is kept. Some have none. }
class function TCSSSelector.GetPseudoId(PseudoType: TPseudoType): TPseudoId;
begin
  case PseudoType of
    kPseudoFirstLine: Exit(kPseudoIdFirstLine);
    kPseudoFirstLetter: Exit(kPseudoIdFirstLetter);
    kPseudoSelection: Exit(kPseudoIdSelection);
    kPseudoCheckMark: Exit(kPseudoIdCheckMark);
    kPseudoBefore: Exit(kPseudoIdBefore);
    kPseudoAfter: Exit(kPseudoIdAfter);
    kPseudoExpandIcon: Exit(kPseudoIdExpandIcon);
    kPseudoPickerIcon: Exit(kPseudoIdPickerIcon);
    kPseudoInterestButton: Exit(kPseudoIdInterestButton);
    kPseudoMarker: Exit(kPseudoIdMarker);
    kPseudoBackdrop: Exit(kPseudoIdBackdrop);
    kPseudoScrollbar: Exit(kPseudoIdScrollbar);
    kPseudoScrollMarker: Exit(kPseudoIdScrollMarker);
    kPseudoScrollMarkerGroup: Exit(kPseudoIdScrollMarkerGroup);
    kPseudoScrollButton: Exit(kPseudoIdScrollButton);
    kPseudoColumn: Exit(kPseudoIdColumn);
    kPseudoScrollbarButton: Exit(kPseudoIdScrollbarButton);
    kPseudoScrollbarCorner: Exit(kPseudoIdScrollbarCorner);
    kPseudoScrollbarThumb: Exit(kPseudoIdScrollbarThumb);
    kPseudoScrollbarTrack: Exit(kPseudoIdScrollbarTrack);
    kPseudoScrollbarTrackPiece: Exit(kPseudoIdScrollbarTrackPiece);
    kPseudoResizer: Exit(kPseudoIdResizer);
    kPseudoSearchText: Exit(kPseudoIdSearchText);
    kPseudoTargetText: Exit(kPseudoIdTargetText);
    kPseudoHighlight: Exit(kPseudoIdHighlight);
    kPseudoSpellingError: Exit(kPseudoIdSpellingError);
    kPseudoGrammarError: Exit(kPseudoIdGrammarError);
    kPseudoPlaceholder: Exit(kPseudoIdPlaceholder);
    kPseudoFileSelectorButton: Exit(kPseudoIdFileSelectorButton);
    kPseudoDetailsContent: Exit(kPseudoIdDetailsContent);
    kPseudoPermissionIcon: Exit(kPseudoIdPermissionIcon);
    kPseudoPicker: Exit(kPseudoIdPickerSelect);
    kPseudoViewTransition: Exit(kPseudoIdViewTransition);
    kPseudoViewTransitionGroup: Exit(kPseudoIdViewTransitionGroup);
    kPseudoViewTransitionGroupChildren: Exit(kPseudoIdViewTransitionGroupChildren);
    kPseudoViewTransitionImagePair: Exit(kPseudoIdViewTransitionImagePair);
    kPseudoViewTransitionOld: Exit(kPseudoIdViewTransitionOld);
    kPseudoViewTransitionNew: Exit(kPseudoIdViewTransitionNew);
    kPseudoOverscrollAreaParent: Exit(kPseudoIdOverscrollAreaParent);
  else
    Exit(kPseudoIdNone);
  end;
end;

{ In @page only three are known. }
procedure TCSSSelector.UpdatePseudoPage(const Name: TAtomicString);
begin
  SetValue(Name);
  FPseudoType := ParsePseudoType(Name, False);
  case FPseudoType of
    kPseudoFirstPage, kPseudoLeftPage, kPseudoRightPage: ;
  else
    FPseudoType := kPseudoUnknown;
  end;
end;

{ Finds out what a name means, and whether it was written with the right number of colons. }
procedure TCSSSelector.UpdatePseudoType(const Name: TAtomicString; HasArguments: Boolean; Mode: TCSSParserMode);
var Valid: Boolean;
begin
  SetValue(Name.ToAsciiLower);
  FPseudoType := ParsePseudoType(Value, HasArguments);
  case FPseudoType of
    { these four are pseudo-elements after one colon too }
    kPseudoAfter, kPseudoBefore, kPseudoFirstLetter, kPseudoFirstLine:
      if FMatch = kPseudoClass then FMatch := kPseudoElement;
  end;
  case FPseudoType of
    kPseudoAfter, kPseudoBefore, kPseudoFirstLetter, kPseudoFirstLine, kPseudoExpandIcon, kPseudoPickerIcon,
    kPseudoInterestButton, kPseudoCheckMark, kPseudoBackdrop, kPseudoCue, kPseudoMarker, kPseudoPart,
    kPseudoPlaceholder, kPseudoFileSelectorButton, kPseudoResizer, kPseudoScrollbar, kPseudoScrollbarCorner,
    kPseudoScrollbarButton, kPseudoScrollbarThumb, kPseudoScrollbarTrack, kPseudoScrollbarTrackPiece,
    kPseudoScrollMarker, kPseudoScrollMarkerGroup, kPseudoScrollButton, kPseudoColumn, kPseudoPicker,
    kPseudoSelection, kPseudoWebKitCustomElement, kPseudoSlotted, kPseudoSearchText, kPseudoTargetText,
    kPseudoHighlight, kPseudoSpellingError, kPseudoGrammarError, kPseudoViewTransition, kPseudoViewTransitionGroup,
    kPseudoViewTransitionGroupChildren, kPseudoViewTransitionImagePair, kPseudoViewTransitionOld,
    kPseudoViewTransitionNew, kPseudoDetailsContent, kPseudoPermissionIcon:
      Valid := FMatch = kPseudoElement;
    kPseudoOverscrollAreaParent, kPseudoBlinkInternalElement:
      Valid := (FMatch = kPseudoElement) and (Mode = kUASheetMode);
    kPseudoHasDatalist, kPseudoHostHasNonAutoAppearance, kPseudoIsHtml, kPseudoListBox, kPseudoMultiSelectFocus,
    kPseudoSpatialNavigationFocus, kPseudoUnboundedElementInactive, kPseudoVideoPersistent,
    kPseudoVideoPersistentAncestor:
      Valid := (FMatch = kPseudoClass) and (Mode = kUASheetMode);
    kPseudoFirstPage, kPseudoLeftPage, kPseudoRightPage: Valid := False;
  else
    Valid := FMatch = kPseudoClass;
  end;
  if not Valid then FPseudoType := kPseudoUnknown;
end;

{ Stands for a selector in :is() that was not understood, so that it can be shown again. }
procedure TCSSSelector.SetUnparsedPlaceholder(NestingType: TCSSNestingType; const Text: TAtomicString);
begin
  FPseudoType := kPseudoUnparsed;
  CreateRareData;
  SetValue(Text);
  TRareData(FObject).UnparsedNestingType := NestingType;
end;

procedure TCSSSelector.SetWhere(List: TCSSSelectorList);
begin
  FMatch := kPseudoClass;
  FPseudoType := kPseudoWhere;
  SetSelectorList(List);
end;

{ With MatchLowerCase there are two texts: the one that is compared, and the one that is shown. }
procedure TCSSSelector.SetValue(const AValue: TAtomicString; MatchLowerCase: Boolean);
begin
  if MatchLowerCase and HasAsciiUpper(AValue) then CreateRareData;
  FValue := AValue;
  if FObject = nil then Exit;
  TRareData(FObject).SerializingValue := AValue;
  if MatchLowerCase then TRareData(FObject).MatchingValue := AValue.ToAsciiLower
  else TRareData(FObject).MatchingValue := AValue;
end;

procedure TCSSSelector.SetArgument(const AValue: TAtomicString);
begin
  CreateRareData;
  TRareData(FObject).Argument := AValue;
end;

procedure TCSSSelector.SetArgumentList(const Arguments: TAtomicStrings);
begin
  CreateRareData;
  TRareData(FObject).ArgumentList := Arguments;
end;

procedure TCSSSelector.SetSelectorList(List: TCSSSelectorList);
begin
  CreateRareData;
  TRareData(FObject).SelectorList := List;
end;

procedure TCSSSelector.SetIdentList(const Idents: TAtomicStrings);
begin
  CreateRareData;
  TRareData(FObject).IdentList := Idents;
end;

procedure TCSSSelector.SetContainsPseudoInsideHasPseudoClass;
begin
  CreateRareData;
  TRareData(FObject).ContainsPseudo := True;
end;

procedure TCSSSelector.SetContainsComplexLogicalCombinationsInsideHasPseudoClass;
begin
  CreateRareData;
  TRareData(FObject).ContainsComplexLogicalCombinations := True;
end;

procedure TCSSSelector.SetHasArgumentMatchInShadowTree;
begin
  CreateRareData;
  TRareData(FObject).ArgumentMatchInShadowTree := True;
end;

{ A * n + B, and what is in "of". }
procedure TCSSSelector.SetNth(A, B: LongInt; List: TCSSSelectorList);
begin
  CreateRareData;
  TRareData(FObject).NthA := A;
  TRareData(FObject).NthB := B;
  TRareData(FObject).SelectorList := List;
end;

{ They stand one after the other in memory. }
function TCSSSelector.NextSimpleSelector: PCSSSelector;
begin
  if FIsLastInComplexSelector then Result := nil else Result := PCSSSelector(@Self) + 1;
end;

function TCSSSelector.GetNestingType: TCSSNestingType;
begin
  case FPseudoType of
    kPseudoParent: Result := TCSSNestingType.kNesting;
    kPseudoUnparsed: Result := TRareData(FObject).UnparsedNestingType;
    kPseudoScope: Result := TCSSNestingType.kScope;
  else
    Result := TCSSNestingType.kNone;
  end;
end;

{ Nothing if the selector does not depend on the rule around it. }
function TCSSSelector.Renest(NewParent: TNestingParent): TOptional<TCSSSelector>;
var
  NewObject: TGarbageCollected;
  Selector: TCSSSelector;
begin
  if FObject = nil then Exit;
  if IsPseudoParent then NewObject := NewParent else NewObject := TRareData(FObject).Renest(NewParent);
  if NewObject = FObject then Exit;
  Selector := Self;
  Selector.FObject := NewObject;
  Result := Selector;
end;

{ The name shares its place with the attribute, as no part has both. }
function TCSSSelector.TagQName: TQualifiedName;
begin
  Result := FQName;
end;

function TCSSSelector.Attribute: TQualifiedName;
begin
  Result := FQName;
end;

function TCSSSelector.ParentRule: TNestingParent;
begin
  Result := TNestingParent(FObject);
end;

function TCSSSelector.AttributeImpl: PQualifiedNameImpl;
begin
  Result := FQName.Impl;
end;

function TCSSSelector.HasValue(const Text: TAtomicString): Boolean;
begin
  if (FObject <> nil) and not IsPseudoParent then Result := TRareData(FObject).MatchingValue = Text
  else Result := FValue = Text;
end;

function TCSSSelector.Value: TAtomicString;
begin
  if (FObject <> nil) and not IsPseudoParent then Result := TRareData(FObject).MatchingValue else Result := FValue;
end;

function TCSSSelector.SerializingValue: TAtomicString;
begin
  Result := FValue;
end;

function TCSSSelector.Argument: TAtomicString;
begin
  if (FObject <> nil) and not IsPseudoParent then Result := TRareData(FObject).Argument else Result := NullAtom;
end;

function TCSSSelector.ArgumentList: TAtomicStrings;
begin
  if (FObject <> nil) and not IsPseudoParent then Result := TRareData(FObject).ArgumentList
  else Result := Default(TAtomicStrings);
end;

function TCSSSelector.IdentList: TAtomicStrings;
begin
  if (FObject <> nil) and not IsPseudoParent then Result := TRareData(FObject).IdentList
  else Result := Default(TAtomicStrings);
end;

function TCSSSelector.SelectorList: TCSSSelectorList;
begin
  if (FObject <> nil) and not IsPseudoParent then Result := TRareData(FObject).SelectorList else Result := nil;
end;

{ For &, these are the selectors of the rule around it. }
function TCSSSelector.SelectorListOrParent: PCSSSelector;
begin
  Result := nil;
  if FObject = nil then Exit;
  if IsPseudoParent then Result := ParentRule.FirstSelector
  else if SelectorList <> nil then Result := SelectorList.First;
end;

function TCSSSelector.ContainsPseudoInsideHasPseudoClass: Boolean;
begin
  Result := (FObject <> nil) and not IsPseudoParent and TRareData(FObject).ContainsPseudo;
end;

function TCSSSelector.ContainsComplexLogicalCombinationsInsideHasPseudoClass: Boolean;
begin
  Result := (FObject <> nil) and not IsPseudoParent and TRareData(FObject).ContainsComplexLogicalCombinations;
end;

function TCSSSelector.HasArgumentMatchInShadowTree: Boolean;
begin
  Result := (FObject <> nil) and not IsPseudoParent and TRareData(FObject).ArgumentMatchInShadowTree;
end;

{ Is there an n from 0 on for which A * n + B is Count? }
function TCSSSelector.MatchNth(Count: LongWord): Boolean;
const
  { more would not fit when it is added or multiplied; no page needs it }
  kMax = High(LongInt) div 2;
  kMin = Low(LongInt) div 2;
var A, B, N: LongInt;
begin
  A := TRareData(FObject).NthA;
  B := TRareData(FObject).NthB;
  if (Count > LongWord(kMax)) or (A > kMax) or (A < kMin) or (B > kMax) or (B < kMin) then Exit(False);
  N := Count;
  if A = 0 then Exit(N = B);
  if A > 0 then Exit((N >= B) and ((N - B) mod A = 0));
  Result := (N <= B) and ((B - N) mod -A = 0);
end;

{ writes }

procedure SerializeNamespacePrefix(const Name: TQualifiedName; HasEmptyPrefix: Boolean; var Text: UnicodeString);
begin
  if not Name.HasPrefix and not HasEmptyPrefix then Exit;
  if Name.Prefix = StarAtom then Text := Text + '*' else SerializeIdentifier(Name.Prefix, Text);
  Text := Text + '|';
end;

{ names with Separator between; an empty one is * }
procedure SerializeNames(const Names: TAtomicStrings; const Separator: UnicodeString; var Text: UnicodeString);
var I: SizeInt;
begin
  Text := Text + '(';
  for I := 0 to Names.Size - 1 do
  begin
    if I > 0 then Text := Text + Separator;
    if Names[I].IsEmpty then Text := Text + '*' else SerializeIdentifier(Names[I], Text);
  end;
  Text := Text + ')';
end;

{ Writes one part. With ExpandPseudoReferences & becomes what it stands for, and :scope gets a number: so two texts are
  the same only if the selectors mean the same. }
procedure TCSSSelector.SerializeSimpleSelector(var Text: UnicodeString; ExpandPseudoReferences: Boolean;
  ScopeId: PtrUInt);

  { The selectors in the parentheses. }
  procedure SerializeList;
  var Selector: PCSSSelector;
  begin
    Selector := SelectorList.First;
    while Selector <> nil do
    begin
      Text := Text + Selector.SelectorTextInternal(ExpandPseudoReferences, ScopeId);
      Selector := TCSSSelectorList.Next(Selector);
      if Selector <> nil then Text := Text + ', ';
    end;
  end;

  { As short as possible: n+1 instead of 1n+1. }
  procedure SerializeNth;
  var
    A, B: LongInt;
    Number: UnicodeString;
  begin
    A := TRareData(FObject).NthA;
    B := TRareData(FObject).NthB;
    Text := Text + '(';
    if A = 1 then Text := Text + 'n'
    else if A = -1 then Text := Text + '-n'
    else if A <> 0 then
    begin
      Str(A, Number);
      Text := Text + Number + 'n';
    end;
    Str(B, Number);
    if (A <> 0) and (B > 0) then Text := Text + '+';
    if (A = 0) or (B <> 0) then Text := Text + Number;
    if SelectorList <> nil then
    begin
      Text := Text + ' of ';
      SerializeList;
    end;
    Text := Text + ')';
  end;

  procedure SerializeArgument;
  begin
    Text := Text + '(';
    SerializeIdentifier(Argument, Text);
    Text := Text + ')';
  end;

var Number: UnicodeString;
begin
  case FMatch of
    kTag, kUniversalTag:
      if not FIsImplicit then
      begin
        SerializeNamespacePrefix(FQName, FHasEmptyPrefix, Text);
        if FQName.LocalName.IsEmpty then Text := Text + '*' else SerializeIdentifier(FQName.LocalName, Text);
      end;
    kId:
      begin
        Text := Text + '#';
        SerializeIdentifier(SerializingValue, Text);
      end;
    kClass:
      begin
        Text := Text + '.';
        SerializeIdentifier(SerializingValue, Text);
      end;
    kPseudoClass, kPagePseudoClass:
      begin
        case FPseudoType of
          kPseudoUnparsed: Text := Text + Value.Text;
          kPseudoParent:
            if ExpandPseudoReferences then
            begin
              Text := Text + ':is';
              if SelectorListOrParent <> nil then
                Text := Text + '(' + SelectorListOrParent.SelectorTextExpandingPseudoReferences(ScopeId) + ')';
            end
            else Text := Text + '&';
          kPseudoScope:
            if ExpandPseudoReferences then
            begin
              Str(ScopeId, Number);
              Text := Text + ':-internal-scope-' + Number;
            end
            else Text := Text + ':' + SerializingValue.Text;
        else
          Text := Text + ':' + SerializingValue.Text;
        end;
        case FPseudoType of
          kPseudoNthChild, kPseudoNthLastChild, kPseudoNthOfType, kPseudoNthLastOfType:
            begin
              SerializeNth;
              Exit;
            end;
          kPseudoDir, kPseudoState: SerializeArgument;
          kPseudoLang: SerializeNames(ArgumentList, ', ', Text);
          kPseudoActiveViewTransitionType: SerializeNames(IdentList, ', ', Text);
        end;
      end;
    kPseudoElement:
      begin
        Text := Text + '::';
        SerializeIdentifier(SerializingValue, Text);
        case FPseudoType of
          kPseudoPart: SerializeNames(IdentList, #32, Text);
          kPseudoHighlight: SerializeArgument;
          kPseudoPicker, kPseudoOverscrollAreaParent, kPseudoScrollButton:
            Text := Text + '(' + Argument.Text + ')';
          kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren, kPseudoViewTransitionImagePair,
          kPseudoViewTransitionNew, kPseudoViewTransitionOld:
            SerializeNames(IdentList, '.', Text);
        end;
      end;
    kUnknown: ;
  else
    Text := Text + '[';
    SerializeNamespacePrefix(FQName, False, Text);
    SerializeIdentifier(FQName.LocalName, Text);
    case FMatch of
      kAttributeExact: Text := Text + '=';
      kAttributeList: Text := Text + '~=';
      kAttributeHyphen: Text := Text + '|=';
      kAttributeBegin: Text := Text + '^=';
      kAttributeEnd: Text := Text + '$=';
      kAttributeContain: Text := Text + '*=';
    end;
    if FMatch <> kAttributeSet then
    begin
      SerializeString(SerializingValue, Text);
      if FAttributeMatch = TAttributeMatchType.kCaseInsensitive then Text := Text + ' i'
      else if FAttributeMatch = TAttributeMatchType.kCaseSensitiveAlways then Text := Text + ' s';
    end;
    Text := Text + ']';
  end;
  if SelectorList <> nil then
  begin
    Text := Text + '(';
    SerializeList;
    Text := Text + ')';
  end;
end;

{ the last part of the compound; nil if that is the last of all }
function TCSSSelector.SerializeCompound(var Text: UnicodeString; ExpandPseudoReferences: Boolean;
  ScopeId: PtrUInt): PCSSSelector;
begin
  Result := @Self;
  while Result <> nil do
  begin
    Result.SerializeSimpleSelector(Text, ExpandPseudoReferences, ScopeId);
    if Result.FRelation <> kSubSelector then Exit;
    Result := Result.NextSimpleSelector;
  end;
end;

{ The last compound comes first in memory, so the text grows to the left. }
function TCSSSelector.SelectorTextInternal(ExpandPseudoReferences: Boolean; ScopeId: PtrUInt): UnicodeString;
var
  Text: UnicodeString;
  Compound, Next: PCSSSelector;
  Relation: TRelationType;
begin
  Result := '';
  Compound := @Self;
  while Compound <> nil do
  begin
    Text := '';
    Compound := Compound.SerializeCompound(Text, ExpandPseudoReferences, ScopeId);
    if Compound = nil then Exit(Text + Result);
    Relation := Compound.FRelation;
    Next := Compound.NextSimpleSelector;
    { a :scope that nobody wrote: the combinator comes first then }
    if (Next = nil) or (Next.FMatch = kPseudoClass) and (Next.FPseudoType = kPseudoScope) and
       Next.FIsImplicit and not ExpandPseudoReferences then
      Relation := ConvertRelationToRelative(Relation);
    case Relation of
      kDescendant: Result := #32 + Text + Result;
      kChild: Result := ' > ' + Text + Result;
      kDirectAdjacent: Result := ' + ' + Text + Result;
      kIndirectAdjacent: Result := ' ~ ' + Text + Result;
      kRelativeDescendant: Exit(Text + Result);
      kRelativeChild: Exit('> ' + Text + Result);
      kRelativeDirectAdjacent: Exit('+ ' + Text + Result);
      kRelativeIndirectAdjacent: Exit('~ ' + Text + Result);
    else
      Result := Text + Result;
    end;
    Compound := Next;
  end;
end;

function TCSSSelector.SelectorText: UnicodeString;
begin
  Result := SelectorTextInternal(False, 0);
end;

function TCSSSelector.SelectorTextExpandingPseudoReferences(ScopeId: PtrUInt): UnicodeString;
begin
  Result := SelectorTextInternal(True, ScopeId);
end;

{ questions }

class function TCSSSelector.IsAdjacentRelation(ARelation: TRelationType): Boolean;
begin
  Result := (ARelation = kDirectAdjacent) or (ARelation = kIndirectAdjacent);
end;

{ All kinds for attributes come at the end of the list of kinds. }
function TCSSSelector.IsAttributeSelector: Boolean;
begin
  Result := FMatch >= kAttributeExact;
end;

function TCSSSelector.IsHostPseudoClass: Boolean;
begin
  Result := (FPseudoType = kPseudoHost) or (FPseudoType = kPseudoHostContext);
end;

{ Such a selector is about the element that a shadow tree belongs to. }
function TCSSSelector.IsOrContainsHostPseudoClass: Boolean;
var Selector: PCSSSelector;
begin
  if IsHostPseudoClass then Exit(True);
  Selector := SelectorListOrParent;
  while Selector <> nil do
  begin
    if Selector.IsOrContainsHostPseudoClass then Exit(True);
    Selector := TCSSSelectorList.Next(Selector);
  end;
  Result := False;
end;

function TCSSSelector.IsUserActionPseudoClass: Boolean;
begin
  case FPseudoType of
    kPseudoHover, kPseudoActive, kPseudoFocus, kPseudoDrag, kPseudoFocusWithin, kPseudoFocusVisible: Result := True;
  else
    Result := False;
  end;
end;

function TCSSSelector.IsIdClassOrAttributeSelector: Boolean;
begin
  Result := IsAttributeSelector or (FMatch = kId) or (FMatch = kClass);
end;

{ :is(:host) and the like, too. }
function TCSSSelector.IsDeeplyHostPseudoClass: Boolean;
begin
  case FPseudoType of
    kPseudoIs, kPseudoWhere, kPseudoParent:
      if (SelectorListOrParent <> nil) and TCSSSelectorList.IsSingleComplexSelector(SelectorListOrParent) then
        Exit(SelectorListOrParent.IsDeeplyHostPseudoClass);
  end;
  Result := IsHostPseudoClass;
end;

function TCSSSelector.IsPseudoParent: Boolean;
begin
  Result := (FMatch = kPseudoClass) and (FPseudoType = kPseudoParent);
end;

{ Is it only about the element itself, without looking at others? }
function IsSubSelectorCompound(Selector: PCSSSelector): Boolean;
var Part: PCSSSelector;
begin
  case Selector.Match of
    kPseudoElement, kUnknown: Exit(False);
    kPagePseudoClass, kPseudoClass:
      if Selector.SelectorList <> nil then
      begin
        Part := Selector.SelectorList.First;
        while Part <> nil do
        begin
          if not Part.IsFullyCompound then Exit(False);
          Part := TCSSSelectorList.Next(Part);
        end;
      end;
  end;
  Result := True;
end;

{ No combinators anywhere, also not in :is(). }
function TCSSSelector.IsFullyCompound: Boolean;
var Part: PCSSSelector;
begin
  Part := @Self;
  repeat
    if not IsSubSelectorCompound(Part) then Exit(False);
    if Part.NextSimpleSelector = nil then Exit(True);
    if Part.FRelation <> kSubSelector then Exit(False);
    Part := Part.NextSimpleSelector;
  until False;
end;

{ Links have two styles, one of them for visited addresses, so such selectors are treated in a special way. }
function HasLinkInSelector(First: PCSSSelector; OnlyVisited: Boolean): Boolean;
var Part, Inner: PCSSSelector;
begin
  Part := First;
  while Part <> nil do
  begin
    if (Part.PseudoType = kPseudoVisited) or (Part.PseudoType = kPseudoLink) and not OnlyVisited then Exit(True);
    Inner := Part.SelectorListOrParent;
    while Inner <> nil do
    begin
      if HasLinkInSelector(Inner, OnlyVisited) then Exit(True);
      Inner := TCSSSelectorList.Next(Inner);
    end;
    Part := Part.NextSimpleSelector;
  end;
  Result := False;
end;

function TCSSSelector.HasLinkOrVisited: Boolean;
begin
  Result := HasLinkInSelector(@Self, False);
end;

function TCSSSelector.HasVisited: Boolean;
begin
  Result := HasLinkInSelector(@Self, True);
end;

{ Is the last compound a pseudo-element? }
function TCSSSelector.MatchesPseudoElement: Boolean;
var Part: PCSSSelector;
begin
  Part := @Self;
  while Part <> nil do
  begin
    if Part.FMatch = kPseudoElement then Exit(True);
    if Part.FRelation <> kSubSelector then Exit(False);
    Part := Part.NextSimpleSelector;
  end;
  Result := False;
end;

function TCSSSelector.IsAllowedInParentPseudo: Boolean;
begin
  Result := not MatchesPseudoElement;
end;

{ Those that take part in the layout like an element. }
function TCSSSelector.IsTreeAbidingPseudoElement: Boolean;
begin
  if FMatch <> kPseudoElement then Exit(False);
  case FPseudoType of
    kPseudoCheckMark, kPseudoBefore, kPseudoAfter, kPseudoExpandIcon, kPseudoPickerIcon, kPseudoInterestButton,
    kPseudoMarker, kPseudoPlaceholder, kPseudoFileSelectorButton, kPseudoBackdrop, kPseudoViewTransition,
    kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren, kPseudoViewTransitionImagePair,
    kPseudoViewTransitionOld, kPseudoViewTransitionNew, kPseudoOverscrollAreaParent: Result := True;
  else
    Result := IsElementBacked(FPseudoType);
  end;
end;

{ There is a real element for these, in a tree that the browser made. }
class function TCSSSelector.IsElementBacked(PseudoType: TPseudoType): Boolean;
begin
  Result := (PseudoType = kPseudoDetailsContent) or (PseudoType = kPseudoPicker) or
    (PseudoType = kPseudoPermissionIcon);
end;

function TCSSSelector.IsElementBackedPseudoElement: Boolean;
begin
  Result := (FMatch = kPseudoElement) and IsElementBacked(FPseudoType);
end;

{ What may come after ::part(). Most may, but nothing that says where in its tree the part is. }
function TCSSSelector.IsAllowedAfterPart: Boolean;
begin
  if (FMatch <> kPseudoElement) and (FMatch <> kPseudoClass) then Exit(False);
  case FPseudoType of
    kPseudoCheckMark, kPseudoBefore, kPseudoAfter, kPseudoExpandIcon, kPseudoPickerIcon, kPseudoInterestButton,
    kPseudoPlaceholder, kPseudoFileSelectorButton, kPseudoFirstLine, kPseudoFirstLetter, kPseudoPicker,
    kPseudoSelection, kPseudoSearchText, kPseudoTargetText, kPseudoHighlight, kPseudoSpellingError,
    kPseudoGrammarError, kPseudoBackdrop, kPseudoCue, kPseudoMarker, kPseudoResizer, kPseudoScrollbar,
    kPseudoScrollbarButton, kPseudoScrollbarCorner, kPseudoScrollbarThumb, kPseudoScrollbarTrack,
    kPseudoScrollbarTrackPiece, kPseudoScrollMarker, kPseudoScrollMarkerGroup, kPseudoScrollButton, kPseudoColumn,
    kPseudoWebKitCustomElement, kPseudoBlinkInternalElement, kPseudoDetailsContent, kPseudoPermissionIcon,
    kPseudoViewTransition, kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren,
    kPseudoViewTransitionImagePair, kPseudoViewTransitionNew, kPseudoViewTransitionOld, kPseudoOverscrollAreaParent:
      Exit(True);
    kPseudoAnimatedImage, kPseudoAutofill, kPseudoAutofillPreviewed, kPseudoAutofillSelected, kPseudoWebKitAutofill,
    kPseudoActive, kPseudoActiveNavigation, kPseudoActiveOption, kPseudoActiveViewTransition,
    kPseudoActiveViewTransitionType, kPseudoAnyLink, kPseudoBuffering, kPseudoChecked, kPseudoDefault,
    kPseudoDialogInTopLayer, kPseudoDisabled, kPseudoDrag, kPseudoEnabled, kPseudoFiltered, kPseudoFocus,
    kPseudoFocusVisible, kPseudoFocusWithin, kPseudoFullPageMedia, kPseudoHasSlotted, kPseudoHover,
    kPseudoIndeterminate, kPseudoInterestSource, kPseudoInterestTarget, kPseudoInvalid, kPseudoLang, kPseudoLink,
    kPseudoLinkTo, kPseudoMenulistPopoverWithMenubarAnchor, kPseudoMenulistPopoverWithMenulistAnchor, kPseudoModal,
    kPseudoMuted, kPseudoOptional, kPseudoOverscrollTarget, kPseudoOverscrollOpen, kPseudoPermissionGranted,
    kPseudoPlaceholderShown, kPseudoReadOnly, kPseudoReadWrite, kPseudoRequired, kPseudoSeeking,
    kPseudoSelectHasSlottedButton, kPseudoStalled, kPseudoState, kPseudoTarget, kPseudoUserInvalid, kPseudoUserValid,
    kPseudoValid, kPseudoVisited, kPseudoVolumeLocked, kPseudoWebkitAnyLink, kPseudoWindowInactive,
    kPseudoWebKitFullScreen,
    kPseudoWebKitFullScreenAncestor, kPseudoFullscreen, kPseudoInRange, kPseudoOutOfRange, kPseudoPaused,
    kPseudoPictureInPicture, kPseudoPlaying, kPseudoXrOverlay, kPseudoDefined, kPseudoDir, kPseudoFutureCue,
    kPseudoIsHtml, kPseudoListBox, kPseudoMultiSelectFocus, kPseudoOpen, kPseudoPastCue, kPseudoPopoverInTopLayer,
    kPseudoPopoverOpen, kPseudoRelativeAnchor, kPseudoSpatialNavigationFocus, kPseudoTargetCurrent,
    kPseudoTargetBefore, kPseudoTargetAfter, kPseudoTextField, kPseudoToolFormActive, kPseudoToolSubmitActive,
    kPseudoUnboundedElementInactive, kPseudoVideoPersistent, kPseudoVideoPersistentAncestor:
      Exit(True);
    kPseudoIs, kPseudoNot, kPseudoWhere:
      Exit(True);
  else
    Exit(False);
  end;
end;

{ Does it go from one tree into another, as with a shadow tree? }
function TCSSSelector.CrossesTreeScopes: Boolean;
var Part: PCSSSelector;
begin
  Part := @Self;
  while Part <> nil do
  begin
    case Part.FRelation of
      kShadowPart, kUAShadow, kShadowSlot:
      Exit(True);
    end;
    Part := Part.NextSimpleSelector;
  end;
  Result := False;
end;

{ Those that depend on the place among the other children: they may change when a child is added. }
function TCSSSelector.IsChildIndexedSelector: Boolean;
begin
  case FPseudoType of
    kPseudoFirstChild, kPseudoFirstOfType, kPseudoLastChild, kPseudoLastOfType, kPseudoNthChild, kPseudoNthLastChild,
    kPseudoNthLastOfType, kPseudoNthOfType, kPseudoOnlyChild, kPseudoOnlyOfType: Result := True;
  else
    Result := False;
  end;
end;

{ Those that can become true or false while the page is shown. }
class function TCSSSelector.SupportsPseudoStateChange(PseudoType: TPseudoType): Boolean;
begin
  case PseudoType of
    kPseudoAnimatedImage, kPseudoActive, kPseudoActiveNavigation, kPseudoActiveOption, kPseudoActiveViewTransition,
    kPseudoActiveViewTransitionType, kPseudoAnyLink, kPseudoAutofill, kPseudoAutofillPreviewed,
    kPseudoAutofillSelected, kPseudoBuffering, kPseudoChecked, kPseudoDefault, kPseudoDefined, kPseudoDir,
    kPseudoDisabled, kPseudoDrag, kPseudoEmpty, kPseudoEnabled, kPseudoFiltered, kPseudoFirstChild,
    kPseudoFirstOfType, kPseudoFocus, kPseudoFocusVisible, kPseudoFocusWithin, kPseudoWebKitFullScreen,
    kPseudoWebKitFullScreenAncestor, kPseudoFullscreen, kPseudoHas, kPseudoHasDatalist, kPseudoHasSlotted, kPseudoHover,
    kPseudoInRange, kPseudoIndeterminate, kPseudoInterestSource, kPseudoInterestTarget, kPseudoInvalid, kPseudoLang,
    kPseudoLastChild, kPseudoLastOfType, kPseudoLink, kPseudoLinkTo, kPseudoListBox, kPseudoModal,
    kPseudoMultiSelectFocus, kPseudoMuted, kPseudoNthChild, kPseudoNthLastChild, kPseudoNthLastOfType,
    kPseudoNthOfType, kPseudoOnlyChild, kPseudoOnlyOfType, kPseudoOpen, kPseudoOptional, kPseudoOutOfRange,
    kPseudoOverscrollTarget, kPseudoPaused, kPseudoPermissionGranted, kPseudoPictureInPicture,
    kPseudoPlaceholderShown, kPseudoPlaying, kPseudoPopoverOpen, kPseudoReadOnly, kPseudoReadWrite, kPseudoRequired,
    kPseudoSeeking, kPseudoSelectHasSlottedButton, kPseudoSelection, kPseudoStalled, kPseudoState, kPseudoTarget,
    kPseudoTargetAfter, kPseudoTargetBefore, kPseudoTargetCurrent, kPseudoTextField, kPseudoToolFormActive,
    kPseudoToolSubmitActive, kPseudoUserInvalid, kPseudoUserValid, kPseudoValid, kPseudoVideoPersistent,
    kPseudoVideoPersistentAncestor, kPseudoVisited, kPseudoWebKitAutofill, kPseudoWebkitAnyLink, kPseudoXrOverlay:
      Exit(True);
  else
    Exit(False);
  end;
end;

procedure TCSSSelector.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FObject);
end;

{ TCSSSelectorList }

constructor TCSSSelectorList.Create(const Selectors: TCSSSelectors);
begin
  FSelectors := Selectors;
  if FSelectors <> nil then FSelectors[High(FSelectors)].IsLastInSelectorList := True;
end;

procedure TCSSSelectorList.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  for I := 0 to High(FSelectors) do FSelectors[I].Trace(Visitor);
end;

function TCSSSelectorList.Copy: TCSSSelectorList;
begin
  Result := TCSSSelectorList.Create(System.Copy(FSelectors));
end;

function TCSSSelectorList.IsValid: Boolean;
begin
  Result := FSelectors <> nil;
end;

function TCSSSelectorList.First: PCSSSelector;
begin
  Result := PCSSSelector(FSelectors);
end;

{ The selector after this one in a list with commas; nil after the last. }
class function TCSSSelectorList.Next(Current: PCSSSelector): PCSSSelector;
begin
  while not Current.IsLastInComplexSelector do Inc(Current);
  if Current.IsLastInSelectorList then Result := nil else Result := Current + 1;
end;

class function TCSSSelectorList.IsSingleComplexSelector(AFirst: PCSSSelector): Boolean;
begin
  Result := (AFirst <> nil) and (Next(AFirst) = nil);
end;

function TCSSSelectorList.IsSingleComplexSelector: Boolean;
begin
  Result := IsSingleComplexSelector(First);
end;

function TCSSSelectorList.ComputeLength: SizeInt;
begin
  Result := Length(FSelectors);
end;

{ All selectors from there to the end of their list. }
class function TCSSSelectorList.CopyOf(AFirst: PCSSSelector): TCSSSelectors;
var
  Last: PCSSSelector;
  I: SizeInt;
begin
  Result := nil;
  if AFirst = nil then Exit;
  Last := AFirst;
  while not Last.IsLastInSelectorList do Inc(Last);
  SetLength(Result, Last - AFirst + 1);
  for I := 0 to High(Result) do Result[I] := AFirst[I];
end;

function TCSSSelectorList.MaximumSpecificity: LongWord;
begin
  Result := MaximumSpecificityOf(First, False);
end;

class function TCSSSelectorList.SelectorsText(AFirst: PCSSSelector): UnicodeString;
begin
  Result := '';
  while AFirst <> nil do
  begin
    Result := Result + AFirst.SelectorText;
    AFirst := Next(AFirst);
    if AFirst <> nil then Result := Result + ', ';
  end;
end;

function TCSSSelectorList.SelectorsText: UnicodeString;
begin
  Result := SelectorsText(First);
end;

{ False if nothing depended on the rule around them. }
class function TCSSSelectorList.Renest(AFirst: PCSSSelector; NewParent: TNestingParent;
  out Selectors: TCSSSelectors): Boolean;
var
  I: SizeInt;
  Renested: TOptional<TCSSSelector>;
begin
  Result := False;
  Selectors := CopyOf(AFirst);
  for I := 0 to High(Selectors) do
  begin
    Renested := Selectors[I].Renest(NewParent);
    if not Renested.HasValue then Continue;
    Selectors[I] := Renested.Value;
    Result := True;
  end;
end;

function TCSSSelectorList.Renest(NewParent: TNestingParent): TCSSSelectorList;
var Selectors: TCSSSelectors;
begin
  if Renest(First, NewParent, Selectors) then Result := TCSSSelectorList.Create(Selectors) else Result := Self;
end;

initialization
  AnyQName := TQualifiedName.Create(NullAtom, NullAtom, StarAtom);
end.
