{ blink.property_registration - what @property says about the properties that a
  page makes. After Chromium 150's third_party/blink/renderer/core/css/
  property_registration.*, property_registry.* and style_initial_data.*.
  Copyright 2016-2019 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit blink.property_registration;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.hash_map, blink.atomic_string, blink.css_value, blink.css_unparsed_values,
  blink.css_syntax_definition;

type
  TPropertyRegistration = class(TGarbageCollected)
  private
    FSyntax: TCSSSyntaxDefinition;
    FInherits: Boolean;
    FInitialValue: TCSSValue;
    FInitialData: TCSSVariableData;
  public
    { InitialValue and InitialData may be nil if Syntax is universal }
    constructor Create(const Syntax: TCSSSyntaxDefinition; Inherits_: Boolean; InitialValue: TCSSValue; InitialData:
      TCSSVariableData);
    procedure Trace(Visitor: TVisitor); override;
    property Syntax: TCSSSyntaxDefinition read FSyntax;
    property Inherits_: Boolean read FInherits;
    property InitialValue: TCSSValue read FInitialValue;
    property InitialData: TCSSVariableData read FInitialData;
  end;

  TPropertyRegistry = class(TGarbageCollected)
  public type
    TMap = THashMap<TAtomicString, TPropertyRegistration>;
  private
    FRegistrations: TMap;
  public
    procedure Trace(Visitor: TVisitor); override;
    { the last one for a name counts }
    procedure Declare(const Name: TAtomicString; Registration: TPropertyRegistration);
    { nil if there is none }
    function Find(const Name: TAtomicString): TPropertyRegistration;
    property Registrations: TMap read FRegistrations;
  end;

implementation

{ A custom property that has a type, from @property or CSS.registerProperty(). }
constructor TPropertyRegistration.Create(const Syntax: TCSSSyntaxDefinition; Inherits_: Boolean; InitialValue:
  TCSSValue; InitialData: TCSSVariableData);
begin
  FSyntax := Syntax;
  FInherits := Inherits_;
  FInitialValue := InitialValue;
  FInitialData := InitialData;
end;

procedure TPropertyRegistration.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FInitialValue);
  Visitor.Trace(FInitialData);
end;

procedure TPropertyRegistry.Trace(Visitor: TVisitor);
var Entry: TMap.PEntry;
begin
  for Entry in FRegistrations do Visitor.Trace(Entry.Value);
end;

{ A later rule for the same name takes the place of the one before. }
procedure TPropertyRegistry.Declare(const Name: TAtomicString; Registration: TPropertyRegistration);
begin
  FRegistrations.Set_(Name, Registration);
end;

{ nil if the property has no type. }
function TPropertyRegistry.Find(const Name: TAtomicString): TPropertyRegistration;
begin
  Result := FRegistrations.At(Name);
end;

end.
