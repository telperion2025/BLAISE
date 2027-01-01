{ v8.js_modules - what a module gives to others. After Chromium 150's v8/src/objects/module.*. Copyright 2017 the V8
  project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.js_modules;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

{ where the value of an export is, or nil if there is none of that name. Name may be a symbol }
function NamespaceSlot(Namespace, Name: TTagged): PTagged;

implementation

uses
  v8.dictionary, v8.string_;

function NamespaceSlot(Namespace, Name: TTagged): PTagged;
var
  Table: TTagged;
  Entry: LongInt;
begin
  Result := nil;
  if IsString(Name) then
    { the names in the table are internalized }
    Name := Internalize(Name);
  Table := PJSModuleNamespace(At(Namespace)).ExportTable;
  Entry := FindName(Table, Name);
  if Entry >= 0 then
    { the table has cells, so that every module sees the present value of a variable }
    Result := @PFeedbackCell(At(FixedArray(Table).Items[Entry + kEntryValue])).Value;
end;

end.
