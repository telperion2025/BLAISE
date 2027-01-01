{ v8.builtins_symbol - Symbol. After Chromium 150's v8/src/builtins/builtins-symbol.cc and symbol.tq. Copyright 2016 the
  V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.builtins_symbol;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallSymbol;

implementation

uses
  v8.builtins, v8.builtins_number, v8.contexts, v8.dictionary, v8.heap, v8.install, v8.isolate, v8.js_objects,
  v8.message_template, v8.messages, v8.object_, v8.objects, v8.roots, v8.string_;

var
  { of Symbol.for, from strings to symbols. All pages have the same }
  Registry: TTagged;

function SymbolConstructor(const A: TArguments): TTagged;
var
  Description: TTagged;
begin
  { new Symbol would be an object, and nobody wants that }
  if A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kNotConstructor, InternalizeAscii('Symbol'));
  Description := A[0];
  if Description <> UndefinedValue then
    Description := ToString(Description);
  { each one is new, even with the same text }
  Result := NewSymbol(Description, 0);
end;

{ the same text always gives the same symbol }
function SymbolFor(const A: TArguments): TTagged;
var
  Key: TTagged;
  Entry: LongInt;
begin
  Key := Internalize(ToString(A[0]));
  { made when it is needed first }
  if Registry = 0 then
  begin
    Registry := NewDictionary(TInstanceType.NAME_DICTIONARY, 16);
    { the collector has to know it }
    RegisterRoots(@Registry, 1);
  end;
  { the same text always gives the same symbol }
  Entry := FindName(Registry, Key);
  if Entry >= 0 then
    Exit(FixedArray(Registry).Items[Entry + kEntryValue]);
  { a new one, which knows that it is in the list }
  Result := NewSymbol(Key, kSymbolIsInRegistry);
  Registry := AddName(Registry, Key, Result, 0);
end;

{ Symbol.keyFor(symbol): the text under which it is in the list }
function SymbolKeyFor(const A: TArguments): TTagged;
begin
  if not IsSymbol(A[0]) then
    ThrowTypeError(TMessageTemplate.kSymbolKeyFor, A[0]);
  Result := UndefinedValue;
  { only for those that were made by the function above }
  if PSymbol(At(A[0])).Flags and kSymbolIsInRegistry <> 0 then
    Result := PSymbol(At(A[0])).Description;
end;

{ the symbol itself, or out of its object }
function ThisSymbol(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := Unwrap(A.Receiver);
  if not IsSymbol(Result) then
    ThrowTypeError(TMessageTemplate.kNotGeneric, InternalizeAscii(Method), InternalizeAscii('Symbol'));
end;

{ symbol.toString(): Symbol(...) }
function SymbolToString(const A: TArguments): TTagged;
begin
  Result := NoSideEffectsToString(ThisSymbol(A, 'Symbol.prototype.toString'));
end;

{ symbol.valueOf() }
function SymbolValueOf(const A: TArguments): TTagged;
begin
  Result := ThisSymbol(A, 'Symbol.prototype.valueOf');
end;

{ the symbol itself, so that no other rule for simple values is tried }
function SymbolToPrimitive(const A: TArguments): TTagged;
begin
  Result := ThisSymbol(A, 'Symbol.prototype [ @@toPrimitive ]');
end;

{ symbol.description: the text that it was made with }
function SymbolDescription(const A: TArguments): TTagged;
begin
  { undefined if it has none }
  Result := PSymbol(At(ThisSymbol(A, 'Symbol.prototype.description'))).Description;
end;

{ puts Symbol and its prototype into the page }
procedure InstallSymbol;
var
  F, P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sSymbolPrototype, P);
  F := InstallConstructor(Global, 'Symbol', SymbolConstructor, 0, P, TInstanceType.JS_PRIMITIVE_WRAPPER,
    SizeOf(TJSPrimitiveWrapper));
  SetNative(TNativeSlot.sSymbolFunction, F);
  { functions of Symbol }
  InstallFunction(F, 'for', SymbolFor, 1);
  InstallFunction(F, 'keyFor', SymbolKeyFor, 1);
  { these are the ones that the engine itself asks for }
  InstallConstant(F, 'asyncIterator', Sym[yAsyncIterator]);
  InstallConstant(F, 'hasInstance', Sym[yHasInstance]);
  InstallConstant(F, 'isConcatSpreadable', Sym[yIsConcatSpreadable]);
  InstallConstant(F, 'iterator', Sym[yIterator]);
  InstallConstant(F, 'match', Sym[yMatch]);
  InstallConstant(F, 'matchAll', Sym[yMatchAll]);
  InstallConstant(F, 'replace', Sym[yReplace]);
  InstallConstant(F, 'search', Sym[ySearch]);
  InstallConstant(F, 'species', Sym[ySpecies]);
  InstallConstant(F, 'split', Sym[ySplit]);
  InstallConstant(F, 'toPrimitive', Sym[yToPrimitive]);
  InstallConstant(F, 'toStringTag', Sym[yToStringTag]);
  InstallConstant(F, 'unscopables', Sym[yUnscopables]);
  { these two are for using declarations }
  InstallConstant(F, 'dispose', Sym[yDispose]);
  InstallConstant(F, 'asyncDispose', Sym[yAsyncDispose]);

  { methods of all symbols }
  InstallFunction(P, 'toString', SymbolToString, 0);
  InstallFunction(P, 'valueOf', SymbolValueOf, 0);
  InstallAccessor(P, 'description', SymbolDescription);
  InstallToStringTag(P, 'Symbol');
  InstallFunction(P, Sym[yToPrimitive], '[Symbol.toPrimitive]', SymbolToPrimitive, 1, kDontEnum or kReadOnly);
end;

end.
