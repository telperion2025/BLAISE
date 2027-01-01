{ What rules such as @font-face have in the place of properties. After Chromium
  150's third_party/blink/renderer/build/scripts/core/css/parser/templates/
  at_rule_descriptors.h.tmpl and .cc.tmpl.
  Copyright 2017 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit blink.at_rule_descriptors;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.string_view, blink.css_property_names;

type
{$I blink.at_rule_descriptors.inc}

function AsAtRuleDescriptorID(const Name: TStringView): TAtRuleDescriptorID;
function AtRuleDescriptorIDAsCSSPropertyID(ID: TAtRuleDescriptorID): TCSSPropertyID;
function CSSPropertyIDAsAtRuleDescriptor(ID: TCSSPropertyID): TAtRuleDescriptorID;

implementation

type
  TDescriptorName = record
    Name: PWideChar;
    ID: TAtRuleDescriptorID;
  end;

{$I blink.at_rule_descriptors_sorted.inc}

{ Descriptors are what @font-face and the like have instead of properties. }
function AsAtRuleDescriptorID(const Name: TStringView): TAtRuleDescriptorID;
var
  I: LongInt;
begin
  if (Name.Length >= 3) and (Name[0] = '-') and (Name[1] = '-') then Exit(TAtRuleDescriptorID.kVariable);
  for I := 0 to High(kDescriptorsByName) do
    if CompareIgnoringAsciiCase(Name, kDescriptorsByName[I].Name) = 0 then Exit(kDescriptorsByName[I].ID);
  Result := TAtRuleDescriptorID.kInvalid;
end;

{ They are kept in the same lists as properties, so each has a property that stands for it. }
function AtRuleDescriptorIDAsCSSPropertyID(ID: TAtRuleDescriptorID): TCSSPropertyID;
begin
  Result := kDescriptorProperties[ID];
end;

{ The other way round. }
function CSSPropertyIDAsAtRuleDescriptor(ID: TCSSPropertyID): TAtRuleDescriptorID;
begin
  for Result := TAtRuleDescriptorID.kVariable to High(TAtRuleDescriptorID) do
    if kDescriptorProperties[Result] = ID then Exit;
  Result := TAtRuleDescriptorID.kInvalid;
end;

end.
