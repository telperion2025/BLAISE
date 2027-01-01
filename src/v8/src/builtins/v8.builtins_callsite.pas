{ v8.builtins_callsite - the objects that Error.prepareStackTrace is given. After Chromium 150's
  v8/src/builtins/builtins-callsite.cc. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.builtins_callsite;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallCallSite;

implementation

uses
  v8.objects, v8.builtins, v8.call_site_info, v8.contexts, v8.dictionary, v8.install, v8.isolate, v8.js_objects,
  v8.message_template, v8.messages, v8.roots, v8.sha_256, v8.string_;

{ the place in the stack that the object is about }
procedure GetSite(const A: TArguments; Method: PAnsiChar; out Site: TCallSiteInfo);
var
  P: TOwnProperty;
begin
  { a proxy could have done something when it is asked }
  if not IsReceiver(A.Receiver) or (TypeOf(A.Receiver) = TInstanceType.JS_PROXY) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
  { the key is a symbol that no script has }
  if not GetOwn(A.Receiver, KeyOfName(Sym[yCallSiteInfo]), P) then
    ThrowTypeError(TMessageTemplate.kCallSiteMethod, AsciiString(Method));
  Site.Init(@FixedArray(P.Value).Items[0]);
end;

{ lines and columns begin with 1 }
function PositiveNumberOrNull(Value: LongInt): TTagged;
begin
  if Value > 0 then
    Result := NewNumberFromInt(Value)
  else
    Result := NullValue;
end;

{ each of these functions gets the site from its receiver, and complains with the name of the method if there is
  none }
function GetColumnNumber(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
  Line, Column: LongInt;
begin
  GetSite(A, 'getColumnNumber', Site);
  Site.GetPlace(Line, Column);
  Result := PositiveNumberOrNull(Column);
end;

{ the line of the call }
function GetLineNumber(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
  Line, Column: LongInt;
begin
  GetSite(A, 'getLineNumber', Site);
  Site.GetPlace(Line, Column);
  Result := PositiveNumberOrNull(Line);
end;

{ where the function around that place begins }
function GetEnclosingColumnNumber(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
  Line, Column: LongInt;
begin
  GetSite(A, 'getEnclosingColumnNumber', Site);
  Site.GetEnclosingPlace(Line, Column);
  Result := PositiveNumberOrNull(Column);
end;

{ the line in which the function around it begins }
function GetEnclosingLineNumber(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
  Line, Column: LongInt;
begin
  GetSite(A, 'getEnclosingLineNumber', Site);
  Site.GetEnclosingPlace(Line, Column);
  Result := PositiveNumberOrNull(Line);
end;

{ for code from eval: where the eval was }
function GetEvalOrigin(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getEvalOrigin', Site);
  Result := Site.EvalOrigin;
end;

{ the name of the script }
function GetFileName(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getFileName', Site);
  Result := Site.ScriptName;
end;

{ the function that was running }
function GetFunction(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
{ code in strict mode does not give its function away }
begin
  GetSite(A, 'getFunction', Site);
  if Site.IsStrict or (TSharedFlag.kIsToplevel in Shared(JSFunction(Site.Function_).Shared).Flags) then
    Result := UndefinedValue
  else
    Result := Site.Function_;
end;

{ the name of the function, as a trace shows it }
function GetFunctionName(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getFunctionName', Site);
  Result := Site.FunctionName;
end;

{ the name of the property under which the function was called }
function GetMethodName(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getMethodName', Site);
  Result := Site.MethodName;
end;

{ the place in the source, counted from its beginning }
function GetPosition(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getPosition', Site);
  Result := Smi(Site.SourcePosition);
end;

{ for Promise.all: which of the promises it is }
function GetPromiseIndex(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getPromiseIndex', Site);
  { which one of Promise.all it is, for example }
  if Site.IsCombinator then
    Result := Smi(Site.Offset)
  else
    Result := NullValue;
end;

{ of the source as UTF-8 }
function GetScriptHash(const A: TArguments): TTagged;
const
  kDigits: array[0..15] of AnsiChar = '0123456789abcdef';
var
  { the SHA-256 of the source, as digits }
  Site: TCallSiteInfo;
  Sum: TSha256;
  Digest: TSha256Digest;
  C: TChars;
  I: LongInt;
  Code, Next: LongWord;
  Text: TStringBuilder;
begin
  GetSite(A, 'getScriptHash', Site);
  { there is no source to look at }
  if Site.Script = NullValue then
    Exit(EmptyString);
  { a page may allow scripts by this number, so it has to be the same one that the page counts out }
  C := Chars(PScript(At(Site.Script)).Source);
  Sum.Init;
  I := 0;
  while I < C.Length do
  begin
    Code := CharAt(C, I);
    Inc(I);
    { two halves that make one character }
    if (Code and $FC00 = $D800) and (I < C.Length) then
    begin
      { the second half follows }
      Next := CharAt(C, I);
      if Next and $FC00 = $DC00 then
      begin
        Code := (Code - $D800) shl 10 + (Next - $DC00) + $10000;
        Inc(I);
      end;
    end;
    { the character is written as UTF-8, with one to four bytes }
    if Code < $80 then
      Sum.Update(Code)
    else
    begin
      { half a character cannot be written as UTF-8 }
      if Code and $FFFFF800 = $D800 then
        Code := $FFFD;
      { two bytes }
      if Code < $800 then
        Sum.Update($C0 or Code shr 6)
      else
      begin
        { three bytes, or four }
        if Code < $10000 then
          Sum.Update($E0 or Code shr 12)
        else
        begin
          Sum.Update($F0 or Code shr 18);
          Sum.Update($80 or Code shr 12 and $3F);
        end;
        Sum.Update($80 or Code shr 6 and $3F);
      end;
      Sum.Update($80 or Code and $3F);
    end;
  end;
  Digest := Sum.Finish;
  Text.Init;
  { two digits for each byte }
  for I := 0 to High(Digest) do
  begin
    Text.AddChar(Ord(kDigits[Digest[I] shr 4]));
    Text.AddChar(Ord(kDigits[Digest[I] and 15]));
  end;
  Result := Text.Finish;
end;

{ the name from a comment sourceURL in the script comes first }
function GetScriptNameOrSourceUrl(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getScriptNameOrSourceUrl', Site);
  Result := Site.ScriptNameOrSourceUrl;
end;

{ the object on which the function was called }
function GetThis(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getThis', Site);
  { like the function, it is kept from others in strict mode }
  if Site.IsStrict then
    Result := UndefinedValue
  else
    Result := Site.Receiver;
end;

{ the name of the class of that object }
function GetTypeName(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'getTypeName', Site);
  Result := Site.TypeName;
end;

{ did it wait with await? }
function IsAsync(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'isAsync', Site);
  Result := ToBoolean_(Site.IsAsync);
end;

{ was it called with new? }
function IsConstructor(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'isConstructor', Site);
  Result := ToBoolean_(Site.IsConstructor);
end;

{ does the code come from eval? }
function IsEval(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'isEval', Site);
  Result := ToBoolean_(Site.IsEval);
end;

{ that is about scripts of the engine itself, and there are none }
function IsNative(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'isNative', Site);
  Result := FalseValue;
end;

{ is it a Promise.all that somebody waits for? }
function IsPromiseAll(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'isPromiseAll', Site);
  Result := ToBoolean_(Site.IsAsync and (Site.Function_ = Native(TNativeSlot.sPromiseAll)));
end;

{ does it belong to no object? }
function IsToplevel(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'isToplevel', Site);
  Result := ToBoolean_(Site.IsToplevel);
end;

{ the text of one line in a stack trace }
function CallSiteToString(const A: TArguments): TTagged;
var
  Site: TCallSiteInfo;
begin
  GetSite(A, 'toString', Site);
  Result := Site.AsText;
end;

{ a script cannot make such objects by itself }
function UnsupportedThrower(const A: TArguments): TTagged;
begin
  ThrowError(TErrorKind.kError, TMessageTemplate.kUnsupported);
  Result := 0;
end;

{ the prototype of the objects that Error.prepareStackTrace gets }
procedure InstallCallSite;
const
  kFixed = kDontEnum or kDontDelete or kReadOnly;
var
  P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sCallSiteFunction, InstallConstructor(0, 'CallSite', UnsupportedThrower, 0, P));
  { all of them can neither be changed nor removed }
  InstallFunction(P, 'getColumnNumber', GetColumnNumber, 0, kFixed);
  InstallFunction(P, 'getEnclosingColumnNumber', GetEnclosingColumnNumber, 0, kFixed);
  InstallFunction(P, 'getEnclosingLineNumber', GetEnclosingLineNumber, 0, kFixed);
  InstallFunction(P, 'getEvalOrigin', GetEvalOrigin, 0, kFixed);
  InstallFunction(P, 'getFileName', GetFileName, 0, kFixed);
  InstallFunction(P, 'getFunction', GetFunction, 0, kFixed);
  InstallFunction(P, 'getFunctionName', GetFunctionName, 0, kFixed);
  InstallFunction(P, 'getLineNumber', GetLineNumber, 0, kFixed);
  InstallFunction(P, 'getMethodName', GetMethodName, 0, kFixed);
  InstallFunction(P, 'getPosition', GetPosition, 0, kFixed);
  InstallFunction(P, 'getPromiseIndex', GetPromiseIndex, 0, kFixed);
  InstallFunction(P, 'getScriptNameOrSourceURL', GetScriptNameOrSourceUrl, 0, kFixed);
  InstallFunction(P, 'getScriptHash', GetScriptHash, 0, kFixed);
  InstallFunction(P, 'getThis', GetThis, 0, kFixed);
  InstallFunction(P, 'getTypeName', GetTypeName, 0, kFixed);
  InstallFunction(P, 'isAsync', IsAsync, 0, kFixed);
  InstallFunction(P, 'isConstructor', IsConstructor, 0, kFixed);
  InstallFunction(P, 'isEval', IsEval, 0, kFixed);
  InstallFunction(P, 'isNative', IsNative, 0, kFixed);
  InstallFunction(P, 'isPromiseAll', IsPromiseAll, 0, kFixed);
  InstallFunction(P, 'isToplevel', IsToplevel, 0, kFixed);
  InstallFunction(P, 'toString', CallSiteToString, 0, kFixed);
end;

end.
