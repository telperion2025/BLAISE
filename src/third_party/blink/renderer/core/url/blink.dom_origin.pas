{ blink.dom_origin - Origin, and whose a page is: windows that have the same object here are of the same origin even if
  that is an opaque one, and document.domain counts for all of them. After Chromium 150's
  third_party/blink/renderer/core/url/dom_origin.*, platform/weborigin/security_origin.* and
  net/base/schemeful_site.cc. Copyright 2007-2008 Apple Inc., 2012-2025 The Chromium Authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE, and licences/blink-apple.txt.

  What is different here: there is no list of public suffixes, so that a site is what has the same last two parts of its
  name. }
unit blink.dom_origin;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, blink.heap, blink.script_wrappable;

type
  TDOMOrigin = class(TScriptWrappable)
  public
    { scheme, host and port, or 'null' }
    Text: UnicodeString;
    { what a script has said is document.domain, or '' }
    Domain: UnicodeString;
    { only pages of just this origin share anything: document.domain does nothing }
    IsKeyed: Boolean;
    constructor Create(const AText: UnicodeString);
    function IdlInterface: LongInt; override;
    function IsOpaque: Boolean;
    function IsSame(Other: TDOMOrigin): Boolean;
    { scripts of one may look into pages of the other }
    function MayAccess(Other: TDOMOrigin): Boolean;
    function IsSameSite(Other: TDOMOrigin): Boolean;
  end;

const
  { the field of a message event that tells whose window has sent it }
  kSenderField = 'origin of the sender';

procedure RegisterOrigins;

implementation

uses
  SysUtils, v8.objects, v8.object_, v8.string_, url.origin, net.registry_controlled_domain, base.strings.string_view,
    blink.idl, blink.v8_binding,
  blink.atomic_string, blink.names, blink.qualified_name, blink.dom, blink.event, blink.dom_url, blink.reflection,
  blink.local_frame;

constructor TDOMOrigin.Create(const AText: UnicodeString);
begin
  inherited Create;
  Text := AText;
end;

function TDOMOrigin.IdlInterface: LongInt;
begin
  Result := iOrigin;
end;

{ An opaque origin is one that is like no other, for example that of a page in a frame with "sandbox" or of a data:
  address. }
function TDOMOrigin.IsOpaque: Boolean;
begin
  Result := Text = 'null';
end;

{ Two opaque origins look the same as text, yet they are never the same. Only the very object is. }
function TDOMOrigin.IsSame(Other: TDOMOrigin): Boolean;
begin
  Result := (Self = Other) or (Text = Other.Text) and not IsOpaque;
end;

function SchemeOf(Origin: TDOMOrigin): RawByteString;
begin
  Result := GURL(Origin.Text).Scheme;
end;

{ The check behind "Blocked a frame with origin ... from accessing a cross-origin frame". Old pages can make it milder
  with document.domain, but only if both of them have set it. }
function TDOMOrigin.MayAccess(Other: TDOMOrigin): Boolean;
begin
  if Self = Other then
    Exit(True);
  { ports do not count when both have said what their domain is }
  if (Domain <> '') and (Other.Domain <> '') then
    Exit((Domain = Other.Domain) and (SchemeOf(Self) = SchemeOf(Other)));
  Result := (Domain = Other.Domain) and IsSame(Other);
end;

{ The part of the host that belongs to one owner: example.co.uk of www.example.co.uk, as the list of public suffixes
  says. All of it if there is no such part, as for an address made of numbers. }
function SiteOf(Origin: TDOMOrigin): RawByteString;
var
  Url: TGURL;
begin
  Url := GURL(Origin.Text);
  Result := GetDomainAndRegistry(Url, INCLUDE_PRIVATE_REGISTRIES);
  if Result = '' then
    Result := Url.Host;
end;

{ A site is larger than an origin: www.example.org and mail.example.org are one site, if the scheme is the same. Ports
  do not matter. }
function TDOMOrigin.IsSameSite(Other: TDOMOrigin): Boolean;
begin
  Result := (Self = Other) or not IsOpaque and not Other.IsOpaque and (SchemeOf(Self) = SchemeOf(Other)) and
    (SiteOf(Self) = SiteOf(Other));
end;

{ --- for scripts --- }

{ The origin of an address, or nil if it is none. }
function OfUrl(const Url: TGURL): TDOMOrigin;
begin
  Result := nil;
  if Url.IsValid then
    Result := TDOMOrigin.Create(UTF8Decode(TOrigin.Create_(Url).Serialize));
end;

{ Where the link of an a or area element leads to. In drawings that may be written as xlink:href. }
function OfLink(E: TElement): TDOMOrigin;
var
  Name: TQualifiedName;
begin
  Name := TQualifiedName(kHrefAttr);
  if not E.HasAttribute(Name) then
    Name := kXLinkHrefAttr;
  if not E.HasAttribute(Name) then
    Exit(nil);
  Result := OfUrl(CompleteUrl(E.GetDocument, E.GetAttribute(Name).Text));
end;

{ new Origin() gives a new opaque one, which is the same as no other. }
procedure MakeOrigin(C: TCall);
begin
  C.Return(TDOMOrigin.Create('null'));
end;

{ Origin.from(): takes out the origin of many kinds of things, so that scripts need not compare texts. A window only
  tells its origin to those of the same origin. }
procedure OriginFrom(C: TCall);
var
  V: TTagged;
  Obj: TScriptWrappable;
  Origin: TDOMOrigin;
  W: TDOMWindow;
begin
  Origin := nil;
  V := C.Value(0);
  Obj := Unwrap(V);
  if IsString(V) then
    Origin := OfUrl(GURL(ToUnicodeString(V)))
  else if Obj is TDOMOrigin then
    Origin := TDOMOrigin(Obj)
  else if Obj is TDOMURL then
    Origin := OfUrl(TDOMURL(Obj).Url)
  else if Obj is TEvent then
  begin
    { The message event does not only have the text of the origin, but the object itself, so that also opaque ones can
      be compared. }
    if TEvent(Obj).IdlInterface = iMessageEvent then
      Origin := TDOMOrigin(TEvent(Obj).Fields.FieldObj(kSenderField));
  end
  else if Obj is TDOMWindow then
  begin
    W := TDOMWindow(Obj);
    if WindowOfRealm(C.Realm).Security.IsSame(W.Security) then
      Origin := W.Security;
  end
  else if (Obj is TElement) and ((TElement(Obj).LocalName.Text = 'a') or (TElement(Obj).LocalName.Text = 'area')) then
    Origin := OfLink(TElement(Obj));
  if Origin = nil then
    C.ThrowType('The value has no origin.')
  else
    { who has it sees nothing of the page but whether it is the same }
    C.Return(Origin);
end;

procedure GetOpaque(C: TCall); begin C.ReturnFlag(TDOMOrigin(C.This).IsOpaque); end;
procedure SameOrigin(C: TCall); begin C.ReturnFlag(TDOMOrigin(C.This).IsSame(TDOMOrigin(C.Obj(0)))); end;
procedure SameSite(C: TCall); begin C.ReturnFlag(TDOMOrigin(C.This).IsSameSite(TDOMOrigin(C.Obj(0)))); end;

procedure RegisterOrigins;
begin
  Method(Origin_constructor, MakeOrigin);
  Method(Origin_from, OriginFrom);
  Getter(Origin_opaque, GetOpaque);
  Method(Origin_isSameOrigin, SameOrigin);
  Method(Origin_isSameSite, SameSite);
end;

end.
