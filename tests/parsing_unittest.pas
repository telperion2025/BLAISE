{ parsing_unittest - after Chromium 150's v8/test/unittests/parser/parsing-unittest.cc. Copyright 2012 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the tests with tables of scripts are in tests/parsing_data.inc, which
  tools/parsing_tests.py makes. There is one parser, so nothing is compared with a second one. Names of functions are
  those in the syntax tree, as no script runs yet.
  Not here: tests of tokens and of the scanner are in token_unittest and scanner_unittest. Those of the preparser, of
  asm.js, of counts of what is used, of decorators and of the import phases source and defer are left out with what
  they test. ScopeUsesArgumentsSuperThis, MaybeAssignedInsideLoop, MaybeAssignedTopLevel, LexicalLoopVariable and
  NoPessimisticContextAllocation look at what tools/syntax.py compares with V8 itself, over all of its scripts. }
unit parsing_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.strings.utf_string_conversions, blaise.testing, v8.ast, v8.ast_traversal_visitor,
  v8.ast_value_factory, v8.globals, v8.modules, v8.parser, v8.token, v8.zone;

const
  { enough for the deepest script here, and soon used up by the one that goes on without end }
  kStackSize = 128 shl 10;

type
  { with the names that begin with a percent sign, without them, or in both ways }
  TNatives = (kNo, kYes, kBoth);
  { before the script and after it }
  TParsingContext = array[0..1] of RawByteString;

  TParsingTest = record
    Name: RawByteString;
    { the first and how many, in kContexts and in kStatements }
    Context, ContextCount, Statement, StatementCount: LongInt;
    IsRight, IsModule: Boolean;
    Natives: TNatives;
  end;

  { a script around a function: is its variable changed, and does it follow the strict rules? }
  TOuterAssignment = record
    Text: RawByteString;
    Assigned, Strict: Boolean;
  end;

  { the function in it; for some the parser may say yes though it is no }
  TInnerAssignment = record
    Text: RawByteString;
    Assigned, HasWith, MayBeWrong: Boolean;
  end;

  { is the parameter changed anywhere? }
  TParameterTest = record
    Assigned: Boolean;
    Text: RawByteString;
  end;

  { where a block of names begins and ends }
  TScopePosition = record
    Before, Inner, After: RawByteString;
    ScopeType: TScopeType;
    LanguageMode: TLanguageMode;
  end;

  { notes the names that were inferred, each with a comma behind it }
  TNameCollector = class(TAstTraversalVisitor)
  public
    Names: RawByteString;
  protected
    procedure VisitChildren(Node: TAstNode); override;
  end;

{$I parsing_data.inc}

const
  { the variable is always x, and these decide whether it can change after its first value }
  kOuters: array[0..30] of TOuterAssignment = (
    (Text: 'var x; var x = 5;'; Assigned: True; Strict: False),
    (Text: 'var x; { var x = 5; }'; Assigned: True; Strict: False),
    (Text: '''use strict''; let x; x = 6;'; Assigned: True; Strict: True),
    (Text: 'var x = 5; function x() {}'; Assigned: True; Strict: False),
    (Text: 'var x = 4; var x = 5;'; Assigned: True; Strict: False),
    (Text: 'var [x, x] = [4, 5];'; Assigned: True; Strict: False),
    (Text: 'var x; [x, x] = [4, 5];'; Assigned: True; Strict: False),
    (Text: 'var {a: x, b: x} = {a: 4, b: 5};'; Assigned: True; Strict: False),
    (Text: 'var x = {a: 4, b: (x = 5)};'; Assigned: True; Strict: False),
    (Text: 'var {x=1} = {a: 4, b: (x = 5)};'; Assigned: True; Strict: False),
    (Text: 'var {x} = {x: 4, b: (x = 5)};'; Assigned: True; Strict: False),
    (Text: 'var x;'; Assigned: False; Strict: False),
    (Text: 'var x = 5;'; Assigned: False; Strict: False),
    (Text: '''use strict''; let x;'; Assigned: False; Strict: True),
    (Text: '''use strict''; let x = 6;'; Assigned: False; Strict: True),
    (Text: '''use strict''; var x = 0; { let x = 6; }'; Assigned: False; Strict: True),
    (Text: '''use strict''; var x = 0; { let x; x = 6; }'; Assigned: False; Strict: True),
    (Text: '''use strict''; let x = 0; { let x = 6; }'; Assigned: False; Strict: True),
    (Text: '''use strict''; let x = 0; { let x; x = 6; }'; Assigned: False; Strict: True),
    (Text: 'var x; try {} catch (x) { x = 5; }'; Assigned: False; Strict: False),
    (Text: 'function x() {}'; Assigned: False; Strict: False),
    (Text: 'var x; eval('''');'; Assigned: True; Strict: False),
    (Text: 'eval(''''); var x;'; Assigned: True; Strict: False),
    (Text: '''use strict''; let x; eval('''');'; Assigned: True; Strict: True),
    (Text: '''use strict''; eval(''''); let x;'; Assigned: True; Strict: True),
    (Text: 'var x; var x;'; Assigned: True; Strict: False),
    (Text: 'var x = 5; var x;'; Assigned: True; Strict: False),
    (Text: 'var x; { var x; }'; Assigned: True; Strict: False),
    (Text: 'var x; function x() {}'; Assigned: True; Strict: False),
    (Text: 'function x() {}; var x;'; Assigned: True; Strict: False),
    (Text: 'var x; try {} catch (x) { var x = 5; }'; Assigned: True; Strict: False));
  { what the inner function does with it }
  kInners: array[0..47] of TInnerAssignment = (
    (Text: 'x = 1;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'x++;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '++x;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'x--;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '--x;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '{ x = 1; }'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; { let x; }; x = 0;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; { const x = 1; }; x = 0;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; { function x() {} }; x = 0;'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'with ({}) { x = 1; }'; Assigned: True; HasWith: True; MayBeWrong: False),
    (Text: 'eval('''');'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; { let y; eval('''') }'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'function h() { x = 0; }'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '(function() { x = 0; })'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '(function() { x = 0; })'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'with ({}) (function() { x = 0; })'; Assigned: True; HasWith: True; MayBeWrong: False),
    (Text: 'for (x of [1,2,3]) {}'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'for (x in {a: 1}) {}'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'for ([x] of [[1],[2],[3]]) {}'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'for ([x] in {ab: 1}) {}'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'for ([...x] in {ab: 1}) {}'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '[x] = [1]'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: ''; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: 'x;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: 'var x;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: 'var x = 8;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: 'var x; x = 8;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; let x;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; let x = 8;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; let x; x = 8;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; const x = 8;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: 'function x() {}'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: 'function x() { x = 0; }'; Assigned: False; HasWith: False; MayBeWrong: True),
    (Text: 'function h(x) { x = 0; }'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; { let x; x = 0; }'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: '{ var x; }; x = 0;'; Assigned: False; HasWith: False; MayBeWrong: False),
    (Text: 'with ({}) {}'; Assigned: False; HasWith: True; MayBeWrong: False),
    (Text: 'var x; { with ({}) { x = 1; } }'; Assigned: False; HasWith: True; MayBeWrong: False),
    (Text: 'try {} catch(x) { x = 0; }'; Assigned: False; HasWith: False; MayBeWrong: True),
    (Text: 'try {} catch(x) { with ({}) { x = 1; } }'; Assigned: False; HasWith: True; MayBeWrong: True),
    (Text: 'eval('''');'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'function h() { eval(''''); }'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '(function() { eval(''''); })'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'var x; eval('''');'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '''use strict''; let x; eval('''');'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'try {} catch(x) { eval(''''); }'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: 'function x() { eval(''''); }'; Assigned: True; HasWith: False; MayBeWrong: False),
    (Text: '(function(x) { eval(''''); })'; Assigned: True; HasWith: False; MayBeWrong: False));
  { a parameter can also be changed through arguments }
  kParameters: array[0..40] of TParameterTest = (
    (Assigned: False; Text: 'function f(arg) {}'),
    (Assigned: False; Text: 'function f(arg) {g(arg)}'),
    (Assigned: False; Text: 'function f(arg) {function h() { g(arg) }; h()}'),
    (Assigned: False; Text: 'function f(arg) {function h() { g(arg) }; return h}'),
    (Assigned: False; Text: 'function f(arg=1) {}'),
    (Assigned: False; Text: 'function f(arg=1) {g(arg)}'),
    (Assigned: False; Text: 'function f(arg, arguments) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg, ...arguments) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg, arguments=[]) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(...arg) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg) {g(arg); g(function() {arguments[0] = 42}); g(arg)}'),
    (Assigned: False; Text: 'function f(arg, x=1) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg, ...x) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg=1) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg) {''use strict''; g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg) {g(arg); f.arguments[0] = 42; g(arg)}'),
    (Assigned: False; Text: 'function f(arg, args=arguments) {g(arg); args[0] = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); arg = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); eval(''arg = 42''); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); var arg = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg, x=1) {g(arg); arg = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg, ...x) {g(arg); arg = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg=1) {g(arg); arg = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {''use strict''; g(arg); arg = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg, {a=(g(arg), arg=42)}) {g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); g(function() {arg = 42}); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); g(function() {eval(''arg = 42'')}); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); g(() => arg = 42); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); g(() => eval(''arg = 42'')); g(arg)}'),
    (Assigned: True; Text: 'function f(...arg) {g(arg); eval(''arg = 42''); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); arguments[0] = 42; g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); h(arguments); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {((args) => {arguments[0] = 42})(arguments); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); eval(''arguments[0] = 42''); g(arg)}'),
    (Assigned: True; Text: 'function f(arg) {g(arg); g(() => arguments[0] = 42); g(arg)}'),
    (Assigned: False; Text: 'function f({x:arg = 1}) {}'),
    (Assigned: True; Text: 'function f({x:arg = 1}, {y:b=(arg=2)}) {}'),
    (Assigned: True; Text: 'function f({x:arg = (arg = 2)}) {}'),
    (Assigned: False; Text: 'var f = ({x:arg = 1}) => {}'),
    (Assigned: True; Text: 'var f = ({x:arg = 1}, {y:b=(arg=2)}) => {}'),
    (Assigned: True; Text: 'var f = ({x:arg = (arg = 2)}) => {}'));
  { the part in the middle is the block of names; letters beyond ASCII count by their code units }
  kPositions: array[0..35] of TScopePosition = (
    (Before: '  with ({}'; Inner: '){ block; }'; After: ' more;';
      ScopeType: TScopeType.WITH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  with ({}'; Inner: '){ block; }'; After: '; more;';
      ScopeType: TScopeType.WITH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  with ({}'; Inner: '){'#10'    block;'#10'  }'; After: ''#10'  more;';
      ScopeType: TScopeType.WITH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  with ({}'; Inner: ')statement;'; After: ' more;';
      ScopeType: TScopeType.WITH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  with ({}'; Inner: ')statement'; After: ''#10'  more;';
      ScopeType: TScopeType.WITH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  with ({}'; Inner: ')statement;'; After: ''#10'  more;';
      ScopeType: TScopeType.WITH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  try {} catch '; Inner: '(e) { block; }'; After: ' more;';
      ScopeType: TScopeType.CATCH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  try {} catch '; Inner: '(e) { block; }'; After: '; more;';
      ScopeType: TScopeType.CATCH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  try {} catch '; Inner: '(e) {'#10'    block;'#10'  }'; After: ''#10'  more;';
      ScopeType: TScopeType.CATCH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  try {} catch '; Inner: '(e) { block; }'; After: ' finally { block; } more;';
      ScopeType: TScopeType.CATCH_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  start;'#10'  '; Inner: '{ let block; }'; After: ' more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  start;'#10'  '; Inner: '{ let block; }'; After: '; more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  start;'#10'  '; Inner: '{'#10'    let block;'#10'  }'; After: ''#10'  more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  start;'#10'  function fun'; Inner: '(a,b) { infunction; }'; After: ' more;';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  start;'#10'  function fun'; Inner: '(a,b) {'#10'    infunction;'#10'  }'; After: ''#10'  more;';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  start;'#10''; Inner: '(a,b) => a + b'; After: '; more;';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  start;'#10''; Inner: '(a,b) => { return a+b; }'; After: ''#10'more;';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  start;'#10'  (function fun'; Inner: '(a,b) { infunction; }'; After: ')();';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  for ('; Inner: 'let x = 1 ; x < 10; ++ x) { block; }'; After: ' more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for ('; Inner: 'let x = 1 ; x < 10; ++ x) { block; }'; After: '; more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for ('; Inner: 'let x = 1 ; x < 10; ++ x) {'#10'    block;'#10'  }'; After: ''#10'  more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for ('; Inner: 'let x = 1 ; x < 10; ++ x) statement;'; After: ' more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for ('; Inner: 'let x = 1 ; x < 10; ++ x) statement'; After: ''#10'  more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for ('; Inner: 'let x = 1 ; x < 10; ++ x)'#10'    statement;'; After: ''#10'  more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for '; Inner: '(let x in {}) { block; }'; After: ' more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for '; Inner: '(let x in {}) { block; }'; After: '; more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for '; Inner: '(let x in {}) {'#10'    block;'#10'  }'; After: ''#10'  more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for '; Inner: '(let x in {}) statement;'; After: ' more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for '; Inner: '(let x in {}) statement'; After: ''#10'  more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  for '; Inner: '(let x in {})'#10'    statement;'; After: ''#10'  more;';
      ScopeType: TScopeType.BLOCK_SCOPE; LanguageMode: TLanguageMode.kStrict),
    (Before: '  ''foo'#$ED#$A0#$81#$ED#$B0#$89''';'#10'  (function fun'; Inner: '(a,b) { infunction; }'; After: ')();';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  ''foo'#$F0#$90#$90#$8A''';'#10'  (function fun'; Inner: '(a,b) { infunction; }'; After: ')();';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  ''foo'#$E0#$BF#$BF''';'#10'  (function fun'; Inner: '(a,b) { infunction; }'; After: ')();';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  ''foo'#$C3#$BF''';'#10'  (function fun'; Inner: '(a,b) { infunction; }'; After: ')();';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  ''foo'#$FF#$BF#$BF''';'#10'  (function fun'; Inner: '(a,b) { infunction; }'; After: ')();';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy),
    (Before: '  ''foo'';'#10'  (function fun'; Inner: '(a,b) { ''bar'#$F0#$90#$90#$8C'''; }'; After: ')();';
      ScopeType: TScopeType.FUNCTION_SCOPE; LanguageMode: TLanguageMode.kSloppy));

procedure TNameCollector.VisitChildren(Node: TAstNode);
begin
  { goes through all functions of the script }
  if (Node.NodeType = TNodeType.kFunctionLiteral) and (TFunctionLiteral(Node).InferredName <> nil) then
    Names := Names + UTF16ToUTF8(TFunctionLiteral(Node).InferredName.Text) + ',';
  inherited VisitChildren(Node);
end;

{ parsed. Info.Literal is nil if it is wrong }
function Parse(const Text: RawByteString; IsModule: Boolean = False; AllowNatives: Boolean = False;
  LanguageMode: TLanguageMode = TLanguageMode.kSloppy): TParseInfo;
var
  Parser: TParser;
begin
  Result := TParseInfo.Create;
  Result.IsModule := IsModule;
  Result.AllowNativesSyntax := AllowNatives;
  Result.LanguageMode := LanguageMode;
  { so much of the stack may be used from here on }
  Result.StackLimit := PtrUInt(Get_Frame) - kStackSize;
  Parser := TParser.Create(UTF8ToUTF16(Text), Result);
  Parser.ParseProgram;
  Parser.Free;
end;

{ is it right or wrong, as IsRight says? }
procedure CheckScript(const Name, Text: RawByteString; IsRight: Boolean; IsModule: Boolean = False;
  AllowNatives: Boolean = False);
var
  Info: TParseInfo;
begin
  Info := Parse(Text, IsModule, AllowNatives);
  if IsRight then
    EXPECT_TRUE(Info.Literal <> nil, Name + ': ' + UTF16ToUTF8(Info.Errors.Text) + ' in: ' + Text)
  else
    EXPECT_TRUE((Info.Literal = nil) and Info.Errors.HasPendingError, Name + ': nothing wrong in: ' + Text);
  Info.Free;
end;

{ each context with each statement in it }
procedure CheckTable(const Test: TParsingTest);
var
  I, J: LongInt;
  Text: RawByteString;
begin
  for I := Test.Context to Test.Context + Test.ContextCount - 1 do
    for J := Test.Statement to Test.Statement + Test.StatementCount - 1 do
    begin
      Text := kContexts[I][0] + kStatements[J] + kContexts[I][1];
      if Test.Natives <> TNatives.kYes then
        CheckScript(Test.Name, Text, Test.IsRight, Test.IsModule, False);
      if Test.Natives <> TNatives.kNo then
        CheckScript(Test.Name, Text, Test.IsRight, Test.IsModule, True);
    end;
end;

{ all tables from V8's own tests }
procedure Tables;
var
  I: LongInt;
begin
  for I := 0 to High(kTests) do
    CheckTable(kTests[I]);
end;

{ numbers in all ways to write them }
procedure ParseNumbers;
const
  kNumbers: array[0..6] of RawByteString = ('1.', '1.34', '134', '134e44', '134.e44', '134.44e44', '.44');
  kValues: array[0..6] of Double = (1.0, 1.34, 134, 134e44, 134e44, 134.44e44, 0.44);
var
  I: LongInt;
  Info: TParseInfo;
  Expression: TExpression;
begin
  for I := 0 to High(kNumbers) do
  begin
    Info := Parse(kNumbers[I]);
    Expression := TExpressionStatement(Info.Literal.Body[0]).Expression;
    { the value of the script is what it is assigned to }
    if Expression.NodeType = TNodeType.kAssignment then
      Expression := TAssignment(Expression).Value;
    EXPECT_TRUE(Expression.IsNumberLiteral, kNumbers[I]);
    EXPECT_DOUBLE_EQ(kValues[I], TLiteral(Expression).AsNumber);
    Info.Free;
  end;
end;

{ statements at every place where one can stand }
procedure ParserSync;
const
  kSurroundings: array[0..12] of TParsingContext = (('', ''), ('{', '}'), ('if (true) ', ' else {}'),
    ('if (true) {} else ', ''), ('if (true) ', ''), ('do ', ' while (false)'), ('while (false) ', ''),
    ('for (;;) ', ''), ('with ({})', ''), ('switch (12) { case 12: ', '}'), ('switch (12) { default: ', '}'),
    ('switch (12) { ', 'case 12: }'), ('label2: ', ''));
  { right at each of these places }
  kRight: array[0..12] of RawByteString = ('{}', ';', '12', 'if (false) {} else ;', 'if (false) {}', 'for (;;) ;',
    'continue label', 'break', 'with ({}) {}', 'switch ({}) { default: }', 'throw  12', 'try {} finally {}',
    'debugger');
  { wrong everywhere }
  kWrong: array[0..4] of RawByteString = ('const x', 'throw', 'throw'#10'12', 'try {}', 'break label4');
  kEnds: array[0..1] of RawByteString = (';', #10';');
var
  I, J, K: LongInt;
begin
  { 'switch (12) { ' cannot have a statement next; an "else" cannot come after two; those are only checked not to
    stop the program }
  for I := 0 to High(kSurroundings) do
    for K := 0 to High(kEnds) do
    begin
      for J := 0 to High(kWrong) do
        CheckScript('ParserSync', 'label: for (;;) { ' + kSurroundings[I][0] + kWrong[J] + kEnds[K] +
          kSurroundings[I][1] + ' }', False);
      if (I <> 2) and (I <> 5) and (I <> 11) then
        for J := 0 to High(kRight) do
          CheckScript('ParserSync', 'label: for (;;) { ' + kSurroundings[I][0] + kRight[J] + kEnds[K] +
            kSurroundings[I][1] + ' }', True);
    end;
  { newer ways to write numbers }
  CheckScript('ParserSync', '0o1234', True);
  CheckScript('ParserSync', '0b1011', True);
  { only for V8 itself }
  CheckScript('ParserSync', '%DebugPrint(123)', True, False, True);
  CheckScript('ParserSync', '%DebugPrint(123)', False);
end;

{ the text at the beginning that asks for the strict rules }
procedure LanguageModeDirectives;

  procedure Check(const Text: RawByteString; Mode: TLanguageMode);
  var
    Info: TParseInfo;
  begin
    Info := Parse(Text);
    EXPECT_TRUE(Info.Literal.LanguageMode = Mode, Text);
    Info.Free;
  end;

begin
  Check('"use nothing"', TLanguageMode.kSloppy);
  Check('"use strict"', TLanguageMode.kStrict);
  { not at the beginning, so it is only a text }
  Check('var x = 1; "use strict"', TLanguageMode.kSloppy);
  Check('"use some future directive"; "use strict";', TLanguageMode.kStrict);
end;

{ numbers that begin with 0 are octal in old scripts, and wrong in strict ones }
procedure StrictOctal;
var
  Info: TParseInfo;
begin
  Info := Parse('"use strict";       '#10'a = function() {      '#10'  b = function() {    '#10 +
    '    01;               '#10'  };                  '#10'};                    '#10);
  { also deep within functions }
  EXPECT_TRUE(Info.Literal = nil, 'an error');
  EXPECT_EQ('Octal literals are not allowed in strict mode.', UTF16ToUTF8(Info.Errors.Text));
  Info.Free;
end;

{ V8's Code::kMaxArguments }
procedure TooManyArguments;
const
  kMaxArguments = 1 shl 16 - 10;
var
  Text: RawByteString;
  I: LongInt;
begin
  Text := '';
  for I := 1 to kMaxArguments do
    Text := Text + '0,';
  CheckScript('TooManyArguments', 'foo(' + Text + '0)', False);
end;

{ the same limit for the names before the rest }
procedure ObjectRestNegativeTestSlow;
const
  kMaxArguments = 1 shl 16 - 10;
var
  Text: RawByteString;
  I: LongInt;
begin
  Text := '';
  for I := 0 to kMaxArguments - 1 do
    Text := Text + IntToStr(I) + ' : x, ';
  CheckScript('ObjectRestNegativeTestSlow', 'var { ' + Text + '...y } = { a: 1};', False);
end;

{ so many brackets that the stack is not large enough; it must end with an error and not with a crash }
procedure ParseOverflow;
var
  Info: TParseInfo;
begin
  Info := Parse(StringOfChar(AnsiChar('('), 1 shl 20));
  EXPECT_TRUE(Info.Literal = nil, 'no tree');
  EXPECT_TRUE(Info.Errors.HasStackOverflow, 'the stack was used up');
  Info.Free;
end;

{ functions without a name get one from what they are given to }
procedure FuncNameInferrerBasic;

  procedure Check(const Text, Expected: RawByteString);
  var
    Info: TParseInfo;
    Collector: TNameCollector;
  begin
    Info := Parse(Text);
    Collector := TNameCollector.Create(Info.StackLimit);
    Collector.Visit(Info.Literal);
    EXPECT_EQ(Expected, Collector.Names);
    Collector.Free;
    Info.Free;
  end;

begin
  { the first is the script }
  Check('var foo1 = function() {};', ',foo1,');
  { this one has a name of its own }
  Check('var foo2 = function foo3() {};', ',,');
  Check('function not_ctor() { var foo4 = function() {}; }', ',,foo4,');
  Check('function Ctor() { var foo5 = function() {}; }', ',,Ctor.foo5,');
  Check('var obj1 = { foo6: function() {} };', ',obj1.foo6,');
  Check('var obj2 = { ''foo7'': function() {} };', ',obj2.foo7,');
  Check('var obj3 = {}; obj3[1] = function() {};', ',obj3.<computed>,');
  Check('var obj4 = {}; obj4[1] = function foo8() {};', ',,');
  Check('var obj5 = {}; obj5[''foo9''] = function() {};', ',obj5.foo9,');
  Check('var obj6 = { obj7 : { foo10: function() {} } };', ',obj6.obj7.foo10,');
  { FuncNameInferrerTwoByte and FuncNameInferrerEscaped }
  Check('var obj1 = { o'#$C4#$8D'j2 : { foo1: function() {} } };', ',obj1.o'#$C4#$8D'j2.foo1,');
  Check('var obj1 = { o\u010dj2 : { foo1: function() {} } };', ',obj1.o'#$C4#$8D'j2.foo1,');
end;

{ is this variable of the outer function changed anywhere? }
function IsMaybeAssigned(Info: TParseInfo; const Name: UnicodeString): Boolean;
var
  Variable: TVariable;
begin
  Variable := Info.Literal.Scope.InnerScope.LookupLocal(Info.Factory.GetString(Name));
  Result := (Variable <> nil) and (Variable.MaybeAssigned = TMaybeAssignedFlag.kMaybeAssigned);
end;

{ every script around with every function in it }
procedure InnerAssignment;
var
  I, J: LongInt;
  Text: RawByteString;
  Info: TParseInfo;
  Expected, Found: Boolean;
begin
  for I := 0 to High(kOuters) do
    for J := 0 to High(kInners) do
    begin
      { the strict rules do not know with }
      if kOuters[I].Strict and kInners[J].HasWith then
        Continue;
      Text := 'function f() {' + kOuters[I].Text + ' function g() {' + kInners[J].Text + '}}; f';
      Info := Parse(Text);
      Expected := kOuters[I].Assigned or kInners[J].Assigned;
      Found := IsMaybeAssigned(Info, 'x');
      { yes is always safe, as it only costs speed }
      EXPECT_TRUE((Found = Expected) or (Found and kInners[J].MayBeWrong), Text);
      Info.Free;
    end;
end;

{ parameters of a function }
procedure MaybeAssignedParameters;
var
  I: LongInt;
  Info: TParseInfo;
begin
  for I := 0 to High(kParameters) do
  begin
    Info := Parse(kParameters[I].Text + '; f');
    EXPECT_TRUE(IsMaybeAssigned(Info, 'arg') = kParameters[I].Assigned, kParameters[I].Text);
    Info.Free;
  end;
end;

{ where the blocks of names begin and end in the text }
procedure ScopePositions;
var
  I, First: LongInt;
  Info: TParseInfo;
  Scope: TScope;
  Test: TScopePosition;
begin
  for I := 0 to High(kPositions) do
  begin
    Test := kPositions[I];
    Info := Parse(Test.Before + Test.Inner + Test.After, False, False, Test.LanguageMode);
    { in code units, as the scanner counts }
    First := Length(UTF8ToUTF16(Test.Before));
    EXPECT_EQ(0, Info.Literal.Scope.StartPosition);
    EXPECT_EQ(Length(UTF8ToUTF16(Test.Before + Test.Inner + Test.After)), Info.Literal.Scope.EndPosition);
    Scope := Info.Literal.Scope.InnerScope;
    EXPECT_TRUE((Scope <> nil) and (Scope.Sibling = nil), 'one scope in: ' + Test.Before + Test.Inner);
    EXPECT_TRUE(Scope.ScopeType = Test.ScopeType, 'its kind in: ' + Test.Before + Test.Inner);
    EXPECT_EQ(First, Scope.StartPosition);
    EXPECT_EQ(First + Length(UTF8ToUTF16(Test.Inner)), Scope.EndPosition);
    Info.Free;
  end;
end;

{ in a module a name can be there only once }
procedure ModuleTopLevelFunctionDecl;
const
  kWrong: array[0..7] of RawByteString = ('function f() {} function f() {}', 'var f; function f() {}',
    'function f() {} var f;', 'function* f() {} function* f() {}', 'var f; function* f() {}',
    'function* f() {} var f;', 'function f() {} function* f() {}', 'function* f() {} function f() {}');
var
  I: LongInt;
begin
  for I := 0 to High(kWrong) do
    CheckScript('ModuleTopLevelFunctionDecl', kWrong[I], False, True);
end;

{ the name, or a line if there is none }
function NameOf(Name: TAstRawString): RawByteString;
begin
  if Name = nil then
    Result := '-'
  else
    Result := UTF16ToUTF8(Name.Text);
end;

{ all entries: as what it goes out, what it is here, as what it comes in and from where }
function Entries(const List: TZoneList<TModuleEntry>): RawByteString;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to List.Count - 1 do
    Result := Result + NameOf(List[I].ExportName) + ' ' + NameOf(List[I].LocalName) + ' ' +
      NameOf(List[I].ImportName) + ' ' + IntToStr(List[I].ModuleRequest) + ',';
end;

{ those of Expected in any order }
procedure CheckEntries(const List: TZoneList<TModuleEntry>; const Expected: array of RawByteString);
var
  Text, Found: RawByteString;
begin
  Found := ',' + Entries(List);
  EXPECT_EQ(Length(Expected), List.Count);
  for Text in Expected do
    EXPECT_TRUE(Pos(',' + Text + ',', Found) > 0, Text + ' is missing in ' + Found);
end;

{ the modules that are asked for: name, number, place and attributes }
function Requests(const List: TZoneList<TAstModuleRequest>): RawByteString;
var
  I, J: LongInt;
begin
  Result := '';
  for I := 0 to List.Count - 1 do
  begin
    Result := Result + NameOf(List[I].Specifier) + ' ' + IntToStr(List[I].Index) + ' ' + IntToStr(List[I].Position);
    for J := 0 to List[I].Attributes.Items.Count - 1 do
      Result := Result + ' ' + NameOf(List[I].Attributes.Items[J].Key) + '=' +
        NameOf(List[I].Attributes.Items[J].Value);
    Result := Result + ',';
  end;
end;

{ one module with every way to import and to export }
procedure ModuleParsingInternals;
type
  TDeclared = record
    Name: RawByteString;
    Mode: TVariableMode;
    NeedsInit, IsInModule: Boolean;
  end;
const
  { names in the order in which they are declared }
  kDeclared: array[0..12] of TDeclared = (
    (Name: 'x'; Mode: TVariableMode.kLet; NeedsInit: True; IsInModule: True),
    (Name: 'z'; Mode: TVariableMode.kConst; NeedsInit: True; IsInModule: True),
    (Name: 'n'; Mode: TVariableMode.kConst; NeedsInit: True; IsInModule: True),
    (Name: 'foo'; Mode: TVariableMode.kVar; NeedsInit: False; IsInModule: True),
    (Name: 'goo'; Mode: TVariableMode.kLet; NeedsInit: False; IsInModule: True),
    (Name: 'hoo'; Mode: TVariableMode.kLet; NeedsInit: True; IsInModule: True),
    (Name: 'joo'; Mode: TVariableMode.kConst; NeedsInit: True; IsInModule: True),
    (Name: '.default'; Mode: TVariableMode.kConst; NeedsInit: True; IsInModule: True),
    (Name: 'nonexport'; Mode: TVariableMode.kLet; NeedsInit: False; IsInModule: False),
    (Name: 'mm'; Mode: TVariableMode.kConst; NeedsInit: True; IsInModule: True),
    (Name: 'aa'; Mode: TVariableMode.kConst; NeedsInit: True; IsInModule: True),
    (Name: 'loo'; Mode: TVariableMode.kConst; NeedsInit: False; IsInModule: False),
    (Name: 'foob'; Mode: TVariableMode.kConst; NeedsInit: False; IsInModule: False));
var
  Info: TParseInfo;
  Scope: TModuleScope;
  Variable: TVariable;
  I: LongInt;
begin
  Info := Parse('let x = 5;export { x as y };import { q as z } from ''m.js'';import n from ''n.js'';' +
    'export { a as b } from ''m.js'';export * from ''p.js'';export var foo;export function goo() {};' +
    'export let hoo;export const joo = 42;export default (function koo() {});import ''q.js'';' +
    'let nonexport = 42;import {m as mm} from ''m.js'';import {aa} from ''m.js'';export {aa as bb, x};' +
    'import * as loo from ''bar.js'';import * as foob from ''bar.js'';export {foob};', True);
  { a module lies in a scope of its own within that of the scripts }
  Scope := Info.Literal.Scope.AsModuleScope;
  EXPECT_TRUE(Scope.IsModuleScope and Scope.OuterScope.IsScriptScope and (Scope.OuterScope.OuterScope = nil), 'scopes');
  EXPECT_EQ(Length(kDeclared), Scope.Declarations.Count);
  for I := 0 to High(kDeclared) do
  begin
    Variable := Scope.Declarations[I].Variable;
    EXPECT_EQ(kDeclared[I].Name, NameOf(Variable.Name));
    EXPECT_TRUE(Variable.Mode = kDeclared[I].Mode, kDeclared[I].Name + ': the mode');
    EXPECT_TRUE(Variable.BindingNeedsInit = kDeclared[I].NeedsInit, kDeclared[I].Name + ': the first value');
    EXPECT_TRUE((Variable.Location = TVariableLocation.MODULE) = kDeclared[I].IsInModule,
      kDeclared[I].Name + ': the place');
  end;
  { sorted by their names, and each only once }
  EXPECT_EQ('bar.js 4 370,m.js 0 51,n.js 1 72,p.js 2 123,q.js 3 249,', Requests(Scope.Module.ModuleRequests));
  { those that come from other modules }
  EXPECT_EQ('b - a 0,- - - 2,bb - aa 0,foob - - 4,', Entries(Scope.Module.SpecialExports));
  { those that are declared here }
  CheckEntries(Scope.Module.RegularExports, ['foo foo - -1', 'goo goo - -1', 'hoo hoo - -1', 'joo joo - -1',
    'default .default - -1', 'y x - -1', 'x x - -1']);
  CheckEntries(Scope.Module.NamespaceImports, ['- loo - 4', '- foob - 4']);
  CheckEntries(Scope.Module.RegularImports, ['- z q 0', '- n default 1', '- mm m 0', '- aa aa 0']);
  Info.Free;
end;

{ also ModuleParsingInternalsWithImportAttributes and ModuleParsingImportAttributesKeySorting: requests are the same
  only if their attributes are, and they are ordered by the names, then by how many attributes, then by these }
procedure ModuleParsingModuleRequestOrdering;
var
  Info: TParseInfo;
begin
  Info := Parse('import ''foo'' with { };import ''baaaaaar'' with { };import ''aa'' with { };' +
    'import ''a'' with { a: ''b'' };import ''b'' with { };import ''d'' with { a: ''b'' };' +
    'import ''c'' with { };import ''f'' with { };import ''f'' with { a: ''b''};' +
    'import ''g'' with { a: ''b'' };import ''g'' with { };import ''h'' with { a: ''d'' };' +
    'import ''h'' with { b: ''c'' };import ''i'' with { b: ''c'' };import ''i'' with { a: ''d'' };' +
    'import ''j'' with { a: ''b'' };import ''j'' with { a: ''c'' };import ''k'' with { a: ''c'' };' +
    'import ''k'' with { a: ''b'' };import ''l'' with { a: ''b'', e: ''f'' };' +
    'import ''l'' with { a: ''c'', d: ''g'' };import ''m'' with { a: ''c'', d: ''g'' };' +
    'import ''m'' with { a: ''b'', e: ''f'' };import ''n'' with { ''d'': '''' };' +
    'import ''n'' with { ''a'': ''b'' };import ''o'' with { ''a'': ''b'' };import ''o'' with { ''d'': '''' };' +
    'import ''p'' with { ''z'': ''c'' };import ''p'' with { ''a'': ''c'', ''b'': ''c'' };', True);
  EXPECT_TRUE(Info.Literal <> nil, 'right');
  EXPECT_EQ('a 3 77 a=b,aa 2 56,b 4 104,baaaaaar 1 29,c 6 151,d 5 124 a=b,f 7 171,f 8 191 a=b,foo 0 7,g 10 244,' +
    'g 9 217 a=b,h 11 264 a=d,h 12 291 b=c,i 14 345 a=d,i 13 318 b=c,j 15 372 a=b,j 16 399 a=c,k 18 453 a=b,' +
    'k 17 426 a=c,l 19 480 a=b e=f,l 20 515 a=c d=g,m 22 585 a=b e=f,m 21 550 a=c d=g,n 24 648 a=b,' +
    'n 23 620 d=,o 25 677 a=b,o 26 706 d=,p 28 763 a=c b=c,p 27 734 z=c,',
    Requests(Info.Literal.Scope.AsModuleScope.Module.ModuleRequests));
  Info.Free;
end;

procedure RegisterTests;
begin
  TEST('ParsingTest', 'Tables', Tables);
  TEST('ParsingTest', 'ParseNumbers', ParseNumbers);
  TEST('ParsingTest', 'ParserSync', ParserSync);
  TEST('ParsingTest', 'LanguageModeDirectives', LanguageModeDirectives);
  TEST('ParsingTest', 'StrictOctal', StrictOctal);
  TEST('ParsingTest', 'TooManyArguments', TooManyArguments);
  TEST('ParsingTest', 'ObjectRestNegativeTestSlow', ObjectRestNegativeTestSlow);
  TEST('ParsingTest', 'ParseOverflow', ParseOverflow);
  TEST('ParsingTest', 'FuncNameInferrerBasic', FuncNameInferrerBasic);
  TEST('ParsingTest', 'InnerAssignment', InnerAssignment);
  TEST('ParsingTest', 'MaybeAssignedParameters', MaybeAssignedParameters);
  TEST('ParsingTest', 'ScopePositions', ScopePositions);
  TEST('ParsingTest', 'ModuleTopLevelFunctionDecl', ModuleTopLevelFunctionDecl);
  TEST('ParsingTest', 'ModuleParsingInternals', ModuleParsingInternals);
  TEST('ParsingTest', 'ModuleParsingModuleRequestOrdering', ModuleParsingModuleRequestOrdering);
end;

end.
