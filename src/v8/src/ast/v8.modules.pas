{ v8.modules - what a module takes from others and gives to them. After Chromium 150's v8/src/ast/modules.* and
  v8/src/parsing/import-attributes.*. Copyright 2015 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the maps are lists that are kept in order. }
unit v8.modules;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast_value_factory, v8.globals, v8.message_template, v8.pending_compilation_error_handler, v8.scanner, v8.zone;

type
  { import ... with (Key: 'Value') }
  TImportAttribute = record
    Key, Value: TAstRawString;
    Location: TScriptLocation;
  end;

  { all of one import }
  TImportAttributes = class(TZoneObject)
  public
    { ordered by their keys, each of which is there once }
    Items: TZoneList<TImportAttribute>;
    { False if the key is there already }
    function Add(Key, Value: TAstRawString; const Location: TScriptLocation): Boolean;
  end;

  { another module that is needed, and how }
  TAstModuleRequest = class(TZoneObject)
  public
    Specifier: TAstRawString;
    Phase: TModuleImportPhase;
    Attributes: TImportAttributes;
    { its place in the order of the script, which is the order in which modules are loaded }
    Position, Index: LongInt;
    { the same module with other attributes is another request }
    function Compare(Other: TAstModuleRequest): LongInt;
  end;

  { These are the forms, with the names that they have. module_request, which is an index, is -1 where there is none.
      import v from "x"           local v, import default
      import (a as b) from "x"    local b, import a
      import * as b from "x"      local b
      export (a as b)             local a, export b
      export (a as b) from "x"    import a, export b
      export * from "x"           no names }
  TModuleEntry = class(TZoneObject)
  public
    Location: TScriptLocation;
    ExportName, LocalName, ImportName: TAstRawString;
    ModuleRequest: LongInt;
    { above 0 of what goes out, below 0 of what comes in }
    CellIndex: LongInt;
    constructor Create(const ALocation: TScriptLocation);
  end;

  { of a name in the module: is there such a variable? It is used from now on }
  TUseVariable = function(Name: TAstRawString): Boolean of object;

  { all of a module that others need to know }
  TSourceTextModuleDescriptor = class(TZoneObject)
  private
    { in the order that Compare gives }
    FModuleRequests: TZoneList<TAstModuleRequest>;
    { what is not a variable of this module, and * from others }
    FSpecialExports: TZoneList<TModuleEntry>;
    { these are ordered by their local names }
    FNamespaceImports, FRegularExports, FRegularImports: TZoneList<TModuleEntry>;
    function AddModuleRequest(Specifier: TAstRawString; Phase: TModuleImportPhase; Attributes: TImportAttributes;
      const Location: TScriptLocation): LongInt;
    function FindDuplicateExport: TModuleEntry;
    procedure MakeIndirectExportsExplicit;
    procedure AssignCellIndices;
  public
    procedure AddImport(ImportName, LocalName, Specifier: TAstRawString; Phase: TModuleImportPhase;
      Attributes: TImportAttributes; const Location, SpecifierLocation: TScriptLocation);
    procedure AddStarImport(LocalName, Specifier: TAstRawString; Phase: TModuleImportPhase;
      Attributes: TImportAttributes; const Location, SpecifierLocation: TScriptLocation);
    procedure AddEmptyImport(Specifier: TAstRawString; Attributes: TImportAttributes;
      const SpecifierLocation: TScriptLocation);
    procedure AddExport(LocalName, ExportName: TAstRawString; const Location: TScriptLocation); overload;
    procedure AddExport(ImportName, ExportName, Specifier: TAstRawString; Attributes: TImportAttributes;
      const Location, SpecifierLocation: TScriptLocation); overload;
    procedure AddStarExport(Specifier: TAstRawString; Attributes: TImportAttributes;
      const Location, SpecifierLocation: TScriptLocation);
    { once all is there }
    function Validate(UseVariable: TUseVariable; Errors: TPendingCompilationErrorHandler): Boolean;
    property ModuleRequests: TZoneList<TAstModuleRequest> read FModuleRequests;
    property SpecialExports: TZoneList<TModuleEntry> read FSpecialExports;
    property NamespaceImports: TZoneList<TModuleEntry> read FNamespaceImports;
    property RegularExports: TZoneList<TModuleEntry> read FRegularExports;
    property RegularImports: TZoneList<TModuleEntry> read FRegularImports;
  end;

implementation

{ --- TImportAttributes --- }

function TImportAttributes.Add(Key, Value: TAstRawString; const Location: TScriptLocation): Boolean;
var
  I, Order: LongInt;
  Attribute: TImportAttribute;
begin
  { to its place in the order }
  I := 0;
  while I < Items.Count do
  begin
    Order := Key.Compare(Items[I].Key);
    if Order = 0 then
      Exit(False);
    if Order < 0 then
      Break;
    Inc(I);
  end;
  Attribute.Key := Key;
  Attribute.Value := Value;
  Attribute.Location := Location;
  Items.InsertAt(I, Attribute);
  Result := True;
end;

{ --- TAstModuleRequest --- }

{ by the name of the module first }
function TAstModuleRequest.Compare(Other: TAstModuleRequest): LongInt;
var
  I: LongInt;
begin
  Result := Specifier.Compare(Other.Specifier);
  I := 0;
  while (Result = 0) and (I < Attributes.Items.Count) and (I < Other.Attributes.Items.Count) do
  begin
    Result := Attributes.Items[I].Key.Compare(Other.Attributes.Items[I].Key);
    if Result = 0 then
      Result := Attributes.Items[I].Value.Compare(Other.Attributes.Items[I].Value);
    Inc(I);
  end;
  if Result = 0 then
    Result := Attributes.Items.Count - Other.Attributes.Items.Count;
  if Result = 0 then
    Result := Ord(Phase) - Ord(Other.Phase);
end;

{ --- TModuleEntry --- }

constructor TModuleEntry.Create(const ALocation: TScriptLocation);
begin
  Location := ALocation;
  ModuleRequest := -1;
end;

{ behind those with the same name }
procedure AddByLocalName(var List: TZoneList<TModuleEntry>; Entry: TModuleEntry);
var
  I: LongInt;
begin
  I := List.Count;
  while (I > 0) and (List[I - 1].LocalName.Compare(Entry.LocalName) > 0) do
    Dec(I);
  List.InsertAt(I, Entry);
end;

{ the names are few, so all are looked at }
function FindByLocalName(const List: TZoneList<TModuleEntry>; Name: TAstRawString): TModuleEntry;
var
  I: LongInt;
begin
  for I := 0 to List.Count - 1 do
    if List[I].LocalName = Name then
      Exit(List[I]);
  Result := nil;
end;

{ --- TSourceTextModuleDescriptor --- }

function TSourceTextModuleDescriptor.AddModuleRequest(Specifier: TAstRawString; Phase: TModuleImportPhase;
  Attributes: TImportAttributes; const Location: TScriptLocation): LongInt;
var
  Request: TAstModuleRequest;
  I, Order: LongInt;
begin
  { it is only kept if there is none like it }
  Request := TAstModuleRequest.Create;
  Request.Specifier := Specifier;
  Request.Phase := Phase;
  Request.Attributes := Attributes;
  Request.Position := Location.Start;
  Request.Index := FModuleRequests.Count;
  I := 0;
  while I < FModuleRequests.Count do
  begin
    Order := Request.Compare(FModuleRequests[I]);
    if Order = 0 then
      { the module is asked for once, however often it is mentioned }
      Exit(FModuleRequests[I].Index);
    if Order < 0 then
      Break;
    Inc(I);
  end;
  FModuleRequests.InsertAt(I, Request);
  Result := Request.Index;
end;

procedure TSourceTextModuleDescriptor.AddImport(ImportName, LocalName, Specifier: TAstRawString;
  Phase: TModuleImportPhase; Attributes: TImportAttributes; const Location, SpecifierLocation: TScriptLocation);
var
  Entry: TModuleEntry;
begin
  Entry := TModuleEntry.Create(Location);
  Entry.LocalName := LocalName;
  Entry.ImportName := ImportName;
  Entry.ModuleRequest := AddModuleRequest(Specifier, Phase, Attributes, SpecifierLocation);
  { of two with the same name, which is an error, the first counts }
  if FindByLocalName(FRegularImports, LocalName) = nil then
    AddByLocalName(FRegularImports, Entry);
end;

procedure TSourceTextModuleDescriptor.AddStarImport(LocalName, Specifier: TAstRawString; Phase: TModuleImportPhase;
  Attributes: TImportAttributes; const Location, SpecifierLocation: TScriptLocation);
var
  Entry: TModuleEntry;
begin
  Entry := TModuleEntry.Create(Location);
  Entry.LocalName := LocalName;
  Entry.ModuleRequest := AddModuleRequest(Specifier, Phase, Attributes, SpecifierLocation);
  if FindByLocalName(FNamespaceImports, LocalName) = nil then
    AddByLocalName(FNamespaceImports, Entry);
end;

procedure TSourceTextModuleDescriptor.AddEmptyImport(Specifier: TAstRawString; Attributes: TImportAttributes;
  const SpecifierLocation: TScriptLocation);
begin
  AddModuleRequest(Specifier, TModuleImportPhase.kEvaluation, Attributes, SpecifierLocation);
end;

procedure TSourceTextModuleDescriptor.AddExport(LocalName, ExportName: TAstRawString; const Location: TScriptLocation);
var
  Entry: TModuleEntry;
begin
  Entry := TModuleEntry.Create(Location);
  Entry.ExportName := ExportName;
  Entry.LocalName := LocalName;
  AddByLocalName(FRegularExports, Entry);
end;

procedure TSourceTextModuleDescriptor.AddExport(ImportName, ExportName, Specifier: TAstRawString;
  Attributes: TImportAttributes; const Location, SpecifierLocation: TScriptLocation);
var
  Entry: TModuleEntry;
begin
  Entry := TModuleEntry.Create(Location);
  Entry.ExportName := ExportName;
  Entry.ImportName := ImportName;
  Entry.ModuleRequest := AddModuleRequest(Specifier, TModuleImportPhase.kEvaluation, Attributes, SpecifierLocation);
  FSpecialExports.Add(Entry);
end;

{ has no names, as it is not known which there are }
procedure TSourceTextModuleDescriptor.AddStarExport(Specifier: TAstRawString; Attributes: TImportAttributes;
  const Location, SpecifierLocation: TScriptLocation);
var
  Entry: TModuleEntry;
begin
  Entry := TModuleEntry.Create(Location);
  Entry.ModuleRequest := AddModuleRequest(Specifier, TModuleImportPhase.kEvaluation, Attributes, SpecifierLocation);
  FSpecialExports.Add(Entry);
end;

{ of all that are twice, the last one in the script is reported }
function TSourceTextModuleDescriptor.FindDuplicateExport: TModuleEntry;
var
  { ordered by the places of the names in memory }
  Names: TZoneList<TModuleEntry>;
  Duplicate: TModuleEntry;

  procedure Check(Entry: TModuleEntry);
  var
    Low, High, Middle: LongInt;
  begin
    Low := 0;
    High := Names.Count;
    { halves the list until the place is found }
    while Low < High do
    begin
      Middle := (Low + High) div 2;
      if PtrUInt(Names[Middle].ExportName) < PtrUInt(Entry.ExportName) then
        Low := Middle + 1
      else
        High := Middle;
    end;
    if (Low = Names.Count) or (Names[Low].ExportName <> Entry.ExportName) then
    begin
      Names.InsertAt(Low, Entry);
      Exit;
    end;
    if Duplicate = nil then
      Duplicate := Names[Low];
    if Entry.Location.Start > Duplicate.Location.Start then
      Duplicate := Entry;
  end;

var
  I: LongInt;
begin
  Names.Clear;
  Duplicate := nil;
  for I := 0 to FRegularExports.Count - 1 do
    Check(FRegularExports[I]);
  for I := 0 to FSpecialExports.Count - 1 do
    if FSpecialExports[I].ExportName <> nil then
      Check(FSpecialExports[I]);
  Result := Duplicate;
end;

{ what is imported, and exported under its name here, is an export of the other module }
procedure TSourceTextModuleDescriptor.MakeIndirectExportsExplicit;
var
  I: LongInt;
  Entry, Import: TModuleEntry;
  Remaining: TZoneList<TModuleEntry>;
begin
  Remaining.Clear;
  for I := 0 to FRegularExports.Count - 1 do
  begin
    Entry := FRegularExports[I];
    Import := FindByLocalName(FRegularImports, Entry.LocalName);
    if Import = nil then
      Import := FindByLocalName(FNamespaceImports, Entry.LocalName);
    if Import = nil then
    begin
      Remaining.Add(Entry);
      Continue;
    end;
    Entry.ImportName := Import.ImportName;
    Entry.ModuleRequest := Import.ModuleRequest;
    { where the import is, as that is what can go wrong }
    Entry.Location := Import.Location;
    Entry.LocalName := nil;
    FSpecialExports.Add(Entry);
  end;
  FRegularExports := Remaining;
end;

{ a variable that goes out under two names has one place for its value }
procedure TSourceTextModuleDescriptor.AssignCellIndices;
var
  I, Index: LongInt;
begin
  Index := 0;
  for I := 0 to FRegularExports.Count - 1 do
  begin
    if (I = 0) or (FRegularExports[I].LocalName <> FRegularExports[I - 1].LocalName) then
      Inc(Index);
    FRegularExports[I].CellIndex := Index;
  end;
  for I := 0 to FRegularImports.Count - 1 do
    { below 0, so that the number says which of the two it is }
    FRegularImports[I].CellIndex := -1 - I;
end;

{ what can only be found out at the end of a module }
function TSourceTextModuleDescriptor.Validate(UseVariable: TUseVariable;
  Errors: TPendingCompilationErrorHandler): Boolean;
var
  Entry: TModuleEntry;
  I: LongInt;
begin
  Entry := FindDuplicateExport;
  if Entry <> nil then
  begin
    Errors.ReportMessageAt(Entry.Location.Start, Entry.Location.Stop, TMessageTemplate.kDuplicateExport,
      Entry.ExportName.Text);
    Exit(False);
  end;
  for I := 0 to FRegularExports.Count - 1 do
  begin
    Entry := FRegularExports[I];
    if not UseVariable(Entry.LocalName) then
    begin
      Errors.ReportMessageAt(Entry.Location.Start, Entry.Location.Stop, TMessageTemplate.kModuleExportUndefined,
        Entry.LocalName.Text);
      Exit(False);
    end;
  end;
  MakeIndirectExportsExplicit;
  AssignCellIndices;
  Result := True;
end;

end.
