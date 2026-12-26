{ Made by tools/v8.py from Chromium 150.0.7871.323, v8/src/ast/ast-value-factory.h.
  Do not change it by hand. }
type
  TAstString = (
    kAnonymousString, kArgumentsString, kAsString, kAssertString, kAsyncString, kBigintString, kBooleanString,
    kComputedString, kConstructorString, kDefaultString, kDeferString, kDoneString, kDotBrandString,
    kDotCatchString, kDotDefaultString, kDotForString, kDotGeneratorObjectString, kDotHomeObjectString,
    kDotNewTargetString, kDotReplResultString, kDotResultString, kDotStaticHomeObjectString, kDotSwitchTagString,
    kDotThisFunctionString, kEmptyString, kEvalString, kFromString, kFunctionString, kGetSpaceString, kLengthString,
    kLetString, kMetaString, kNativeString, kNextString, kNumberString, kObjectString, kPrivateConstructorString,
    kProtoString, kPrototypeString, kReturnString, kSetSpaceString, kSourceString, kStringString, kSymbolString,
    kTargetString, kThisString, kThrowString, kUndefinedString, kValueString);

const
  kAstStrings: array[TAstString] of PAnsiChar = (
    'anonymous', 'arguments', 'as', 'assert', 'async', 'bigint', 'boolean', '<computed>', 'constructor', 'default',
    'defer', 'done', '.brand', '.catch', '.default', '.for', '.generator_object', '.home_object', '.new.target',
    '.repl_result', '.result', '.static_home_object', '.switch_tag', '.this_function', '', 'eval', 'from',
    'function', 'get ', 'length', 'let', 'meta', 'native', 'next', 'number', 'object', '#constructor', '__proto__',
    'prototype', 'return', 'set ', 'source', 'string', 'symbol', 'target', 'this', 'throw', 'undefined', 'value');
