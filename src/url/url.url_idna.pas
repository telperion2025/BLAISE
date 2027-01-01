{ url.url_idna - names of computers in any language, for addresses. Ported from
  url/url_idna_icu.cc, Chromium 150.0.7871.323. Copyright 2013 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit url.url_idna;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses base.strings.string_view, url.url_canon;

{ into the form that the net knows. False when it is not possible: Output has
  nothing then }
function IDNToASCII(const Src: TStringView16; var Output: TCanonOutputW): Boolean;

implementation

uses icu.uts46;

function IDNToASCII(const Src: TStringView16; var Output: TCanonOutputW): Boolean;
var Errors: TIdnaErrors; Name: UnicodeString;
begin
  { the letters of each part are mapped, checked for mixed directions and
    joiners, and written as xn--... }
  Name := NameToASCII(Src, [TIdnaOption.CHECK_BIDI, TIdnaOption.CHECK_CONTEXTJ], Errors);
  { these are allowed in addresses: r3---sn-p5qlsnle.example is one }
  Errors := Errors - [TIdnaError.HYPHEN_3_4, TIdnaError.LEADING_HYPHEN, TIdnaError.TRAILING_HYPHEN, TIdnaError.EMPTY_LABEL,
    TIdnaError.LABEL_TOO_LONG, TIdnaError.DOMAIN_NAME_TOO_LONG];
  if not kUseIDNAContextJRules then Exclude(Errors, TIdnaError.CONTEXTJ);
  Result := (Errors = []) and (Name <> '');
  if Result then Output.Append(SV(Name));
end;

end.
