{ v8.regexp_bytecodes - what a compiled regular expression consists of. In place of Chromium 150's
  v8/src/regexp/regexp-bytecodes.h. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt.

  These are not V8's bytecodes. V8 first makes a graph and from it bytecode that is near to machine code, which is of
  use if there will be machine code. Here each instruction does as much as it can, as one instruction takes about as
  long to read as another. What matches is the same. }
unit v8.regexp_bytecodes;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  { An instruction is a word with one of these in its lowest byte and often a number above, and more words behind it.
    Places are given in words from the beginning. Classes and filters are behind the instructions, and their places are
    counted from DataStart.

    A class is a set of characters: kFilterWords words as in a filter, then how many ranges above 255 there are, then
    the first and last character of each. A filter has a bit for each character below 256, and one more for all others:
    these are units of UTF-16. }
  TRegExpBytecode = (
    { --- one character. The number is the character, or where the class is. The second in kChar2 is in the next
      word. Those with Back are for lookbehind, and those with U take whole characters --- }
    kChar, kChar2, kAny, kClass, kAnyU, kClassU,
    kCharBack, kChar2Back, kAnyBack, kClassBack, kAnyUBack, kClassUBack,

    kFail, kAccept,
    kStartOfInput, kStartOfLine, kEndOfInput, kEndOfLine,
    { behind it: where the class of the characters of words is }
    kBoundary, kNonBoundary,

    { the register gets the position }
    kSave,
    { register, value behind it }
    kSet, kIncrement,
    { register, how many of them: they have no position any more }
    kClear,

    kJump,
    { goes on, and tries the place if that fails }
    kSplit,
    { goes to the place, and tries what is behind it if that fails }
    kSplitBack,
    { behind it: a filter. Goes to the place if the next character is not in it }
    kPeek,
    { register; behind it a number and a place, where it goes if the register is less }
    kJumpIfLess,
    { register of a position; behind it that of a counter or -1, and a number. Fails if nothing was read since, and the
      counter is not less }
    kEmptyCheck,

    { Behind it: how often at least, how often at most, where to go on, and the filter for what follows or -1. Then an
      instruction for one character. kPossessive never gives one back }
    kGreedy, kLazy, kPossessive,
    { is only on the stack: gives one character back, or takes one more }
    kGreedyRetry, kLazyRetry,

    { register, and the next one }
    kLookaroundStart,
    { register; behind it the first register of the captures inside, and how many }
    kLookaroundSucceed, kLookaroundFail,

    { the number is of flags; behind it how many captures, and their registers }
    kBackReference
  );

const
  { 256 bits for single characters, and one word for all others }
  kFilterWords = 9;
  { of kBackReference }
  kReferenceIgnoreCase = 1;
  kReferenceUnicode = 2;
  kReferenceBack = 4;

type
  { what is before the instructions }
  PRegExpHeader = ^TRegExpHeader;
  TRegExpHeader = record
    { how many numbers the interpreter has to keep: two for each group, and more for loops }
    RegisterCount: LongInt;
    CaptureCount: LongInt;
    { where classes and filters are }
    DataStart: LongInt;
    { a filter for the first character, or -1 }
    FirstFilter: LongInt;
    { it can only match at the start }
    IsAnchored: LongInt;
    IsUnicode: LongInt;
    { at least }
    MinLength: LongInt;
  end;

const
  kRegExpHeaderWords = SizeOf(TRegExpHeader) div 4;

implementation

end.
