{ blink.names - what can be the name of an element, of an attribute or of a document type. After core/dom/document.cc
  and core/html/custom/custom_element.* of Blink, Chromium 150.0.7871.323. Copyright (C) 1999-2001 Lars Knoll, Antti
  Koivisto and Dirk Mueller, 2004-2012 Apple Inc., 2016 The Chromium Authors and others. Pascal version copyright (c)
  2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.names;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.qualified_name, blink.v8_binding;

function IsValidElementLocalName(const Name: UnicodeString): Boolean;
function IsValidAttributeLocalName(const Name: UnicodeString): Boolean;
function IsValidDoctypeName(const Name: UnicodeString): Boolean;
function IsValidCustomElementName(const Name: UnicodeString): Boolean;
{ Name of XML, as targets of processing instructions are }
function IsValidXMLName(const Name: UnicodeString): Boolean;
{ for createElementNS and the like. False if it threw }
function ParseQualifiedName(C: TCall; const NamespaceURI, Name: UnicodeString; IsAttribute: Boolean;
  out Q: TQualifiedName): Boolean;

implementation

uses
  blink.atomic_string, blink.string_functions;

type
  TPart = (kPrefixPart, kElementPart, kAttributePart);

{ The rules of the DOM standard for names, as they are since 2025: they allow nearly everything that the parser of HTML
  can produce. A name that begins with a letter may go on with almost any character; other beginnings (:, _ and
  everything beyond ASCII) are followed by a smaller choice, for the sake of old XML. }
function BadCharacter(const Name: UnicodeString; Part: TPart; out Bad: WideChar): Boolean;
var
  I: LongInt;
  C: WideChar;
begin
  Result := True;
  for I := 1 to Length(Name) do
  begin
    C := Name[I];
    Bad := C;
    if (Part = TPart.kElementPart) and not IsAsciiAlpha(Name[1]) then
    begin
      if (C < #$80) and (C <> ':') and (C <> '_') and ((I = 1) or not (IsAsciiAlphanumeric(C) or (C = '-') or
        (C = '.'))) then
        Exit;
    end
    else if (C = #0) or IsHTMLSpace(C) or (C = '/') or (C = '>') or ((Part = TPart.kAttributePart) and (C = '=')) then
      Exit;
  end;
  Result := False;
end;

function IsValidElementLocalName(const Name: UnicodeString): Boolean;
var
  Bad: WideChar;
begin
  Result := (Name <> '') and not BadCharacter(Name, TPart.kElementPart, Bad);
end;

function IsValidAttributeLocalName(const Name: UnicodeString): Boolean;
var
  Bad: WideChar;
begin
  Result := (Name <> '') and not BadCharacter(Name, TPart.kAttributePart, Bad);
end;

{ For createDocumentType(): what would end the doctype too early when it is written as HTML may not be in it. }
function IsValidDoctypeName(const Name: UnicodeString): Boolean;
var
  C: WideChar;
begin
  for C in Name do
    if (C = #0) or (C = '>') or IsHTMLSpace(C) then
      Exit(False);
  Result := True;
end;

{ The name of an element that a script defines has a - in it, so that it never gets into the way of names that HTML may
  have one day. }
function IsValidCustomElementName(const Name: UnicodeString): Boolean;
const
  { SVG and MathML had these names with a - before custom elements were thought of. }
  kTaken: array[0..7] of UnicodeString = ('annotation-xml', 'color-profile', 'font-face', 'font-face-src',
    'font-face-uri', 'font-face-format', 'font-face-name', 'missing-glyph');
var
  Other: UnicodeString;
begin
  Result := (Pos('-', Name) > 1) and IsAsciiLower(Name[1]) and IsValidElementLocalName(Name) and not
    HasAsciiUpper(Name);
  for Other in kTaken do
    if Other = Name then
      Result := False;
end;

{ The productions NameStartChar and NameChar of XML 1.0. The numbers are the ranges that are written there. }
function IsValidXMLName(const Name: UnicodeString): Boolean;
var
  I: SizeInt;
  C: LongInt;
begin
  I := 1;
  while I <= Length(Name) do
  begin
    { Here Result means "this is the first character", where digits, - and a few others may not be. }
    Result := I = 1;
    C := NextCodePoint(Name, I);
    case C of
      Ord(':'), Ord('_'), Ord('A')..Ord('Z'), Ord('a')..Ord('z'), $C0..$D6, $D8..$F6, $F8..$2FF, $370..$37D,
        $37F..$1FFF, $200C, $200D, $2070..$218F, $2C00..$2FEF, $3001..$D7FF, $F900..$FDCF, $FDF0..$FFFD,
        $10000..$EFFFF:
        ;
      Ord('-'), Ord('.'), Ord('0')..Ord('9'), $B7, $300..$36F, $203F, $2040:
        if Result then
          Exit(False);
    else
      Exit(False);
    end;
  end;
  Result := Name <> '';
end;

{ Splits "prefix:name" and checks it together with its namespace. This is "validate and extract" of the DOM standard,
  with the errors in the words of Chromium. }
function ParseQualifiedName(C: TCall; const NamespaceURI, Name: UnicodeString; IsAttribute: Boolean;
  out Q: TQualifiedName): Boolean;
var
  Colon, Second: LongInt;
  Prefix, Local, Why: UnicodeString;
  Bad: WideChar;
  Part: TPart;
begin
  Result := False;
  if Name = '' then
  begin
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The qualified name provided is empty.');
    Exit;
  end;
  Colon := Pos(':', Name);
  Prefix := '';
  Local := Name;
  Why := '';
  if IsAttribute then
    Part := TPart.kAttributePart
  else
    Part := TPart.kElementPart;
  if Colon > 0 then
  begin
    Prefix := Copy(Name, 1, Colon - 1);
    Local := Copy(Name, Colon + 1, MaxInt);
    { Whatever comes after a second colon is dropped. The standard wants it that way, for old pages. }
    Second := Pos(':', Local);
    if Second > 0 then
      Local := Copy(Local, 1, Second - 1);
    if Prefix = '' then
      Why := 'has an empty namespace prefix.'
    else if BadCharacter(Prefix, TPart.kPrefixPart, Bad) then
      Why := 'contains the invalid character ''' + Bad + '''.';
  end;
  if Why = '' then
    if Local = '' then
      Why := 'has an empty local name.'
    else if BadCharacter(Local, Part, Bad) then
      Why := 'contains the invalid character ''' + Bad + '''.';
  if Why <> '' then
  begin
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The qualified name provided (''' + Name + ''') ' + Why);
    Exit;
  end;
  { A prefix needs a namespace, "xml" always belongs to its own, and "xmlns" and the namespace of xmlns only go
    together. }
  if ((Prefix <> '') and (NamespaceURI = '')) or ((Prefix = 'xml') and (NamespaceURI <> kXMLNamespaceURI.Text)) or
    (((Prefix = 'xmlns') or (Name = 'xmlns')) <> (NamespaceURI = kXMLNSNamespaceURI.Text)) then
  begin
    C.Throw(TDOMExceptionCode.kNamespaceError, 'The namespace URI provided (''' + NamespaceURI + ''') is not valid ' +
      'for the qualified name provided (''' + Name + ''').');
    Exit;
  end;
  Q := TQualifiedName.Create(TAtomicString.Create(Prefix), TAtomicString.Create(Local),
    TAtomicString.Create(NamespaceURI));
  Result := True;
end;

end.
