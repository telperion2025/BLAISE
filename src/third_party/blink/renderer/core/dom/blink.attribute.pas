{ blink.attribute - a name and its value, and a list of them. Ported from
  core/dom/attribute.h and attribute_collection.h of Blink, Chromium
  150.0.7871.323. Copyright (C) 2001 Peter Kelly, 2001 Dirk Mueller, 2003-2012
  Apple Inc. and 2014 Samsung Electronics; Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.attribute;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.vector, blink.atomic_string, blink.qualified_name;

type
  TAttribute = record
    Name: TQualifiedName;
    Value: TAtomicString;
    constructor Create(const AName: TQualifiedName; const AValue: TAtomicString);
    function LocalName: TAtomicString; inline;
    function NamespaceURI: TAtomicString; inline;
    function Prefix: TAtomicString; inline;
    function Matches(const QualifiedName: TQualifiedName): Boolean; inline;
  end;
  PAttribute = ^TAttribute;

  TAttributes = TVector<TAttribute>;
  PAttributes = ^TAttributes;

{ the place of the attribute, or kNotFound }
function FindAttributeIndex(const Attributes: TAttributes; const Name: TQualifiedName): SizeInt;
{ the attribute to look at, or nil; good until the list changes }
function FindAttribute(const Attributes: TAttributes; const Name: TQualifiedName): PAttribute;

implementation

constructor TAttribute.Create(const AName: TQualifiedName; const AValue: TAtomicString);
begin
  Name := AName;
  Value := AValue;
end;

function TAttribute.LocalName: TAtomicString;
begin
  Result := Name.LocalName;
end;

function TAttribute.NamespaceURI: TAtomicString;
begin
  Result := Name.NamespaceURI;
end;

function TAttribute.Prefix: TAtomicString;
begin
  Result := Name.Prefix;
end;

function TAttribute.Matches(const QualifiedName: TQualifiedName): Boolean;
begin
  Result := Name.Matches(QualifiedName);
end;

{ Elements have few attributes, so looking at each is quick enough. }
function FindAttributeIndex(const Attributes: TAttributes; const Name: TQualifiedName): SizeInt;
var I: SizeInt;
begin
  for I := 0 to Attributes.Size - 1 do
    if Attributes.Peek(I)^.Name.Matches(Name) then Exit(I);
  Result := kNotFound;
end;

{ The pointer is good until the list changes. }
function FindAttribute(const Attributes: TAttributes; const Name: TQualifiedName): PAttribute;
var I: SizeInt;
begin
  I := FindAttributeIndex(Attributes, Name);
  if I = kNotFound then Result := nil else Result := Attributes.Peek(I);
end;

end.
