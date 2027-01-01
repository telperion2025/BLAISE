{ What the parser of CSS must know of the document that the text belongs to.
  After Chromium 150's third_party/blink/renderer/core/css/parser/
  css_parser_context.h and .cc, and the namespaces of core/css/
  style_sheet_contents.h and .cc. Copyright 2013-2014 The Chromium Authors.
  Copyright (C) 2004-2010, 2012 Apple Inc. All rights reserved. LGPL 2 or later,
  see licences/lgpl-2.txt. Pascal version copyright (c) 2026 Andrew Christison.

  What is different here: it does not count which features pages use, and what
  it says for fetching what a style sheet names comes with that. }
unit blink.css_parser_context;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view, url.gurl, blink.heap, blink.atomic_string, blink.hash_map, blink.css_parser_mode;

type
  { does not change once a style sheet is read with it }
  TCSSParserContext = class(TGarbageCollected)
  private
    FMode: TCSSParserMode;
    FIsHTMLDocument: Boolean;
    FBaseUrl: TGURL;
    FCharset: RawByteString;
  public
    constructor Create(AMode: TCSSParserMode; AIsHTMLDocument: Boolean = False); overload;
    { ABaseUrl: that of the style sheet }
    constructor Create(AMode: TCSSParserMode; AIsHTMLDocument: Boolean; const ABaseUrl: TGURL); overload;
    { the same with another mode }
    function WithMode(AMode: TCSSParserMode): TCSSParserContext;
    { is it for elements, so that they can have a part in values? }
    function InElementContext: Boolean;
    { an empty address stays empty }
    function CompleteNonEmptyUrl(const Url: UnicodeString): UnicodeString;
    property BaseUrl: TGURL read FBaseUrl;
    { of the style sheet: the queries of its addresses are in it }
    property Charset: RawByteString read FCharset write FCharset;
    property Mode: TCSSParserMode read FMode;
    { then names of elements and attributes are the same in capitals }
    property IsHTMLDocument: Boolean read FIsHTMLDocument;
  end;

  { what a style sheet has with @namespace }
  TCSSNamespaces = class(TGarbageCollected)
  private
    FDefault: TAtomicString;
    FByPrefix: THashMap<TAtomicString, TAtomicString>;
  public
    constructor Create;
    { an empty prefix is that of all names without one }
    procedure Add(const Prefix, URI: TAtomicString);
    { False if there is none }
    function Find(const Prefix: TAtomicString; out URI: TAtomicString): Boolean;
    { * if nothing says what it is }
    property Default: TAtomicString read FDefault;
  end;

implementation

uses blink.qualified_name, blink.text_encoding;

{ What the parser has to know besides the text: how strict it is, which address the sheet has, and which character set.
  }
constructor TCSSParserContext.Create(AMode: TCSSParserMode; AIsHTMLDocument: Boolean);
begin
  FMode := AMode;
  FIsHTMLDocument := AIsHTMLDocument;
end;

constructor TCSSParserContext.Create(AMode: TCSSParserMode; AIsHTMLDocument: Boolean; const ABaseUrl: TGURL);
begin
  Create(AMode, AIsHTMLDocument);
  FBaseUrl := ABaseUrl;
end;

{ Descriptors, as those of @font-face, belong to no element, so there is no font size for "em" in there. }
function TCSSParserContext.InElementContext: Boolean;
begin
  Result := not (FMode in [kCSSFontFaceRuleMode, kCSSPropertyRuleMode, kCSSFontPaletteValuesRuleMode,
    kCSSCounterStyleRuleMode]);
end;

{ Addresses in a style sheet are relative to the sheet, not to the page. }
function TCSSParserContext.CompleteNonEmptyUrl(const Url: UnicodeString): UnicodeString;
begin
  if Url = '' then Result := ''
  else if FBaseUrl.IsValid then Result := ResolveIn(FBaseUrl, Url, FCharset).PossiblyInvalidSpec
  else Result := TGURL.Create(SV(Url)).PossiblyInvalidSpec;
end;

{ Contexts are never changed once they are in use, since rules keep them. }
function TCSSParserContext.WithMode(AMode: TCSSParserMode): TCSSParserContext;
begin
  if AMode = FMode then Exit(Self);
  Result := TCSSParserContext.Create(AMode, FIsHTMLDocument, FBaseUrl);
  Result.Charset := FCharset;
end;

{ Without @namespace a selector is for elements of any namespace. }
constructor TCSSNamespaces.Create;
begin
  FDefault := StarAtom;
end;

{ @namespace without a prefix is the one for all selectors that have none. }
procedure TCSSNamespaces.Add(const Prefix, URI: TAtomicString);
begin
  if Prefix.IsEmpty then FDefault := URI else FByPrefix.Set_(Prefix, URI);
end;

function TCSSNamespaces.Find(const Prefix: TAtomicString; out URI: TAtomicString): Boolean;
begin
  Result := FByPrefix.Contains(Prefix);
  URI := FByPrefix.At(Prefix);
end;

end.
