{ v8.regexp_error - what can be wrong with a regular expression. After Chromium 150's v8/src/regexp/regexp-error.h.
  Copyright 2020 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt. }
unit v8.regexp_error;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  TRegExpError = (kNone, kStackOverflow, kAnalysisStackOverflow, kTooLarge, kUnterminatedGroup, kUnmatchedParen,
    kEscapeAtEndOfPattern, kInvalidPropertyName, kInvalidEscape, kInvalidDecimalEscape, kInvalidUnicodeEscape,
    kNothingToRepeat, kLoneQuantifierBrackets, kRangeOutOfOrder, kIncompleteQuantifier, kInvalidQuantifier,
    kInvalidGroup, kMultipleFlagDashes, kNotLinear, kRepeatedFlag, kInvalidFlagGroup, kTooManyCaptures,
    kInvalidCaptureGroupName, kDuplicateCaptureGroupName, kInvalidNamedReference, kInvalidNamedCaptureReference,
    kInvalidClassPropertyName, kInvalidCharacterClass, kUnterminatedCharacterClass, kOutOfOrderCharacterClass,
    kInvalidClassSetOperation, kInvalidCharacterInClass, kNegatedCharacterClassWithStrings);

const
  kRegExpErrorStrings: array[TRegExpError] of PAnsiChar = ('', 'Maximum call stack size exceeded', 'Stack overflow',
    'Regular expression too large', 'Unterminated group', 'Unmatched '')''', '\ at end of pattern',
    'Invalid property name', 'Invalid escape', 'Invalid decimal escape', 'Invalid Unicode escape', 'Nothing to repeat',
    'Lone quantifier brackets', 'numbers out of order in {} quantifier', 'Incomplete quantifier', 'Invalid quantifier',
    'Invalid group', 'Multiple dashes in flag group', 'Cannot be executed in linear time',
    'Repeated flag in flag group', 'Invalid flag group', 'Too many captures', 'Invalid capture group name',
    'Duplicate capture group name', 'Invalid named reference', 'Invalid named capture referenced',
    'Invalid property name in character class', 'Invalid character class', 'Unterminated character class',
    'Range out of order in character class', 'Invalid set operation in character class',
    'Invalid character in character class', 'Negated character class may contain strings');

implementation

end.
