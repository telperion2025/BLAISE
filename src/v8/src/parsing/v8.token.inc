{ Made by tools/v8.py from Chromium 150.0.7871.323, v8/src/parsing/token.h.
  Do not change it by hand. }
type
  TToken = (
    kTemplateSpan, kTemplateTail, kPeriod, kLeftBracket, kQuestionPeriod, kLeftParen, kRightParen, kRightBracket,
    kLeftBrace, kColon, kEllipsis, kConditional, kSemicolon, kRightBrace, kEos, kArrow, kInit, kAssign,
    kAssignNullish, kAssignOr, kAssignAnd, kAssignBitOr, kAssignBitXor, kAssignBitAnd, kAssignShl, kAssignSar,
    kAssignShr, kAssignMul, kAssignDiv, kAssignMod, kAssignExp, kAssignAdd, kAssignSub, kComma, kNullish, kOr, kAnd,
    kBitOr, kBitXor, kBitAnd, kShl, kSar, kShr, kMul, kDiv, kMod, kExp, kAdd, kSub, kNot, kBitNot, kDelete, kTypeOf,
    kVoid, kInc, kDec, kEq, kEqStrict, kNotEq, kNotEqStrict, kLessThan, kGreaterThan, kLessThanEq, kGreaterThanEq,
    kInstanceOf, kIn, kBreak, kCase, kCatch, kContinue, kDebugger, kDefault, kDo, kElse, kFinally, kFor, kFunction,
    kIf, kNew, kReturn, kSwitch, kThrow, kTry, kVar, kWhile, kWith, kThis, kNullLiteral, kTrueLiteral,
    kFalseLiteral, kNumber, kSmi, kBigInt, kString, kSuper, kIdentifier, kGet, kSet, kUsing, kOf, kAccessor, kAsync,
    kAwait, kYield, kLet, kStatic, kFutureStrictReservedWord, kEscapedStrictReservedWord, kEnum, kClass, kConst,
    kExport, kExtends, kImport, kPrivateName, kIllegal, kEscapedKeyword, kWhitespace, kUninitialized, kRegExpLiteral);

const
  { '' if there is no such one }
  kTokenStrings: array[TToken] of PAnsiChar = (
    '', '', '.', '[', '?.', '(', ')', ']', '{', ':', '...', '?', ';', '}', 'EOS', '=>', '=init', '=', '??=', '||=',
    '&&=', '|=', '^=', '&=', '<<=', '>>=', '>>>=', '*=', '/=', '%=', '**=', '+=', '-=', ',', '??', '||', '&&', '|',
    '^', '&', '<<', '>>', '>>>', '*', '/', '%', '**', '+', '-', '!', '~', 'delete', 'typeof', 'void', '++', '--',
    '==', '===', '!=', '!==', '<', '>', '<=', '>=', 'instanceof', 'in', 'break', 'case', 'catch', 'continue',
    'debugger', 'default', 'do', 'else', 'finally', 'for', 'function', 'if', 'new', 'return', 'switch', 'throw',
    'try', 'var', 'while', 'with', 'this', 'null', 'true', 'false', '', '', '', '', 'super', '', 'get', 'set',
    'using', 'of', 'accessor', 'async', 'await', 'yield', 'let', 'static', '', '', 'enum', 'class', 'const',
    'export', 'extends', 'import', '', 'ILLEGAL', '', '', '', '');
  kTokenPrecedences: array[TToken] of Byte = (
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 3, 4, 5,
    6, 7, 8, 11, 11, 11, 13, 13, 13, 14, 12, 12, 0, 0, 0, 0, 0, 0, 0, 9, 9, 9, 9, 10, 10, 10, 10, 10, 10, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
