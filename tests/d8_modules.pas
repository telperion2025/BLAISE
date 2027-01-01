{ d8_modules - how V8's shell finds modules: in files, or in data: URLs. After Chromium 150's v8/src/d8/d8.cc. Copyright
  2012 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit d8_modules;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects;

var
  { the text of a file, or 0. The shell has it }
  ReadText: function(const FileName: RawByteString): TTagged;
  (* whether { type: "text" } is a kind of module *)
  AllowsText: Boolean;

procedure InitializeModuleLoader;
{ A promise. It throws if the module cannot be read or does not fit together }
function RunModule(const FileName: RawByteString; out Module: TTagged): TTagged;

implementation

uses
  v8.contexts, v8.dictionary, v8.isolate, v8.js_objects, v8.message_template, v8.messages, v8.builtins_json, v8.object_,
  v8.promise, v8.roots, v8.source_text_module, v8.string_;

const
  kDataUrl = 'data:text/javascript,';

type
  { what a module can be, as the type behind an import says it }
  TModuleType = (kJavaScript, kJSON, kText, kInvalid);

var
  { numbers of TReactionCode }
  ImportReaction, SettleReaction: LongInt;

{ --- names. These are apart as what throws may have no strings of Pascal --- }

{ of a name that is not complete it is the folder we are in }
function DirectoryOf(const Path: RawByteString): RawByteString;
var
  I: LongInt;
begin
  if (Path = '') or (Path[1] <> '/') then
  begin
    GetDir(0, Result);
    Exit;
  end;
  I := Length(Path);
  while Path[I] <> '/' do
    Dec(I);
  Result := Copy(Path, 1, I - 1);
end;

{ without . and .. and with all folders }
function NormalizeName(const Name, Directory: RawByteString): RawByteString;
var
  Rest, Part: RawByteString;
  I: LongInt;
begin
  { an address stays as it is }
  if (Copy(Name, 1, Length(kDataUrl)) = kDataUrl) or (Copy(Name, 1, 7) = 'http://') or
    (Copy(Name, 1, 8) = 'https://') then
    Exit(Name);
  Rest := Name;
  if (Rest = '') or (Rest[1] <> '/') then
    Rest := Directory + '/' + Rest;
  { as Windows writes it }
  for I := 1 to Length(Rest) do
    if Rest[I] = '\' then
      Rest[I] := '/';
  Result := '';
  Rest := Rest + '/';
  { one part of the path after the other }
  while Rest <> '' do
  begin
    I := Pos('/', Rest);
    Part := Copy(Rest, 1, I - 1);
    Delete(Rest, 1, I);
    { one folder back }
    if Part = '..' then
    begin
      I := Length(Result);
      while (I > 0) and (Result[I] <> '/') do
        Dec(I);
      if I > 0 then
        SetLength(Result, I - 1);
    end
    else if (Part <> '') and (Part <> '.') then
      Result := Result + '/' + Part;
  end;
  if Result = '' then
    Result := '/';
end;

{ Specifier as the module or script Referrer means it. null is the first one }
function FullName(Specifier, Referrer: TTagged): TTagged;
var
  Name: RawByteString;
begin
  Name := '';
  if IsString(Referrer) then
    Name := ToUtf8(Referrer);
  Result := StringFromUtf8(NormalizeName(ToUtf8(Specifier), DirectoryOf(NormalizeName(Name, DirectoryOf('')))));
end;

{ of a name that is complete. The text, or 0. IsKnown says whether it is of a kind that can be read }
function TextOfModule(FullName_: TTagged; out IsKnown: Boolean): TTagged;
var
  Name: RawByteString;
begin
  Name := ToUtf8(FullName_);
  IsKnown := True;
  { the text is in the address itself }
  if Copy(Name, 1, Length(kDataUrl)) = kDataUrl then
    Exit(StringFromUtf8(Copy(Name, Length(kDataUrl) + 1, Length(Name))));
  { only files can be read, and nothing from the network }
  IsKnown := Name[1] = '/';
  Result := 0;
  if IsKnown then
    Result := ReadText(Name);
end;

{ --- modules that are known --- }

{ the attributes are pairs of a name and a value }
function TypeFromAttributes(Attributes: TTagged): TModuleType;
var
  I: LongInt;
begin
  I := 0;
  while I < FixedArray(Attributes).Length do
  begin
    if StringEquals(FixedArray(Attributes).Items[I], Str[sType]) then
    begin
      if StringEquals(FixedArray(Attributes).Items[I + 1], AsciiString('json')) then
        Exit(TModuleType.kJSON);
      if AllowsText and StringEquals(FixedArray(Attributes).Items[I + 1], AsciiString('text')) then
        Exit(TModuleType.kText);
      Exit(TModuleType.kInvalid);
    end;
    Inc(I, 2);
  end;
  { without one it is a script }
  Result := TModuleType.kJavaScript;
end;

{ the list of modules of a page is in its context: by kind and name }
function KeyOfModule(Name: TTagged; ModuleType: TModuleType): TTagged;
begin
  Result := Internalize(Concat(ToString(Smi(Ord(ModuleType))), Name));
end;

{ or 0 }
function FindModule(Name: TTagged; ModuleType: TModuleType): TTagged;
var
  Entry: LongInt;
begin
  { the first module of this page }
  if Native(TNativeSlot.sModuleMap) = UndefinedValue then
    SetNative(TNativeSlot.sModuleMap, NewDictionary(TInstanceType.NAME_DICTIONARY, 8));
  Entry := FindName(Native(TNativeSlot.sModuleMap), KeyOfModule(Name, ModuleType));
  if Entry < 0 then
    Exit(0);
  Result := FixedArray(Native(TNativeSlot.sModuleMap)).Items[Entry + kEntryValue];
end;

{ the message says who wanted it }
procedure ThrowText(A: PAnsiChar; Name: TTagged = 0; Referrer: TTagged = 0; IsUnsupported: Boolean = False);
var
  Text: TTagged;
begin
  Text := AsciiString(A);
  if Name <> 0 then
    Text := Concat(Text, Name);
  if IsUnsupported then
    Text := Concat(Text, AsciiString(' is not supported.'));
  if Referrer <> 0 then
    Text := Concat(Concat(Text, AsciiString(#10'    imported by ')), Referrer);
  Throw(ConstructError(ErrorFunction(TErrorKind.kError), UndefinedValue, Text, UndefinedValue));
end;

{ reads one and all that it imports. Referrer is a name or 0 }
function FetchModule(Name: TTagged; ModuleType: TModuleType; Referrer: TTagged): TTagged;
var
  Source, Module, Request, Other: TTagged;
  IsKnown: Boolean;
  OtherType: TModuleType;

  { all that it imports, which may import more }
  procedure FetchOthers;
  var
    I: LongInt;
  begin
    for I := 0 to ModuleRequests(Module).Length - 1 do
    begin
      Request := ModuleRequests(Module).Items[I];
      OtherType := TypeFromAttributes(FixedArray(Request).Items[2]);
      if OtherType = TModuleType.kInvalid then
        ThrowText('Invalid module type was asserted');
      Other := FullName(FixedArray(Request).Items[0], Name);
      { only if it is not there yet: modules can import each other }
      if FindModule(Other, OtherType) = 0 then
        FetchModule(Other, OtherType, Name);
    end;
  end;

begin
  { a long chain could use up the stack }
  CheckStack;
  Source := TextOfModule(Name, IsKnown);
  if not IsKnown then
    ThrowText('d8: Reading module from ', Name, Referrer, True);
  if Source = 0 then
    ThrowText('d8: Error reading module from ', Name, Referrer);
  case ModuleType of
    TModuleType.kJSON: Module := NewSyntheticModule(Name, ParseJSON(Source));
    TModuleType.kText: Module := NewSyntheticModule(Name, Source);
  else
    Module := NewSourceTextModule(Source, Name);
  end;
  { only makes the list if there is none }
  FindModule(Name, ModuleType);
  { it must be in the list before what it imports is read }
  SetNative(TNativeSlot.sModuleMap, AddName(Native(TNativeSlot.sModuleMap), KeyOfModule(Name, ModuleType), Module, 0));
  Result := Module;
  if TryRun(FetchOthers) then
    Exit;
  { one that is not complete must not stay in the list }
  DeleteEntry(Native(TNativeSlot.sModuleMap), FindName(Native(TNativeSlot.sModuleMap), KeyOfModule(Name, ModuleType)));
  Rethrow;
end;

{ V8 asks for a module that is there already }
function Resolve(Module, Specifier, Attributes: TTagged): TTagged;
begin
  Result := FindModule(FullName(Specifier, ModuleOf(Module).Name), TypeFromAttributes(Attributes));
end;

{ import.meta.url }
procedure AddMeta(Module, Meta: TTagged);
begin
  PutProperty(Meta, KeyOfName(InternalizeAscii('url')), ModuleOf(Module).Name);
end;

{ finds it or reads it, and runs it }
function StartModule(Name: TTagged; ModuleType: TModuleType; out Module: TTagged): TTagged;
begin
  Module := FindModule(Name, ModuleType);
  if Module = 0 then
    Module := FetchModule(Name, ModuleType, 0);
  InstantiateModule(Module);
  Result := EvaluateModule(Module);
end;

{ --- import() --- }

{ it only starts after the script has gone on, as the language wants it }
function Import(Referrer, Specifier, Attributes: TTagged): TTagged;
begin
  Result := NewPromise;
  Await(UndefinedValue, ImportReaction, NewArrayOf([Result, Referrer, Specifier, Attributes, CurrentNativeContext]));
end;

procedure StartImport(Target, Value: TTagged; IsRejected: Boolean);
var
  Data: PFixedArray;
  Module, Promise, Saved: TTagged;

  { what throws here must reject the promise }
  procedure Run;
  var
    ModuleType: TModuleType;
  begin
    ModuleType := TypeFromAttributes(Data.Items[3]);
    if ModuleType = TModuleType.kInvalid then
      ThrowText('Invalid module type was asserted');
    Promise := StartModule(FullName(Data.Items[2], Data.Items[1]), ModuleType, Module);
  end;

begin
  Data := FixedArray(Target);
  Saved := CurrentNativeContext;
  { it belongs to the page that asked }
  CurrentNativeContext := Data.Items[4];
  if TryRun(Run) then
    Await(Promise, SettleReaction, NewArrayOf([Data.Items[0], Module]))
  else
    RejectPromise(Data.Items[0], CaughtException);
  CurrentNativeContext := Saved;
end;

{ done, so the script gets what the module exports }
procedure SettleImport(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    RejectPromise(FixedArray(Target).Items[0], Value)
  else
    ResolvePromise(FixedArray(Target).Items[0], ModuleNamespace(FixedArray(Target).Items[1]));
end;

function NameOfFile(const FileName: RawByteString): TTagged;
begin
  Result := StringFromUtf8(NormalizeName(FileName, DirectoryOf('')));
end;

function RunModule(const FileName: RawByteString; out Module: TTagged): TTagged;
begin
  Result := StartModule(NameOfFile(FileName), TModuleType.kJavaScript, Module);
end;

{ from now on V8 comes here for modules }
procedure InitializeModuleLoader;
begin
  ImportReaction := RegisterReaction(StartImport);
  SettleReaction := RegisterReaction(SettleImport);
  ResolveModule := Resolve;
  ImportModuleDynamically := Import;
  InitializeImportMeta := AddMeta;
end;

end.
