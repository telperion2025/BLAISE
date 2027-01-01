{ blink.html_preload_scanner - looks through the text of a page for what it will need, and asks for all of it at once.
  Otherwise the parser would find one script, wait for it, and only then see the next one. After Chromium 150's
  third_party/blink/renderer/core/html/parser/html_preload_scanner.cc. Copyright 2008 Apple Inc., 2009 Torch Mobile
  Inc., 2010 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The whole text is there before the parser begins, so it is looked through once.
  - Of pictures only those with src and nothing else are asked for: which one srcset means depends on the layout. }
unit blink.html_preload_scanner;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

procedure RegisterPreloadScanner;

implementation

uses
  base.strings.string_view, url.gurl, blink.atomic_string, blink.qualified_name, blink.segmented_string,
  blink.html_tokenizer, blink.html_parser_idioms, blink.string_functions, blink.fetcher, blink.local_frame,
    blink.reflection;

type
  { one start tag }
  TTagScanner = record
    Token: THTMLToken;
    function Has(const Name: UnicodeString): Boolean;
    { without blanks around it. '' if it is not there }
    function Value(const Name: UnicodeString): UnicodeString;
    function LowValue(const Name: UnicodeString): UnicodeString;
    { one of the words in rel }
    function HasRel(const Word_: UnicodeString): Boolean;
  end;

function TTagScanner.Has(const Name: UnicodeString): Boolean;
var
  I: LongInt;
begin
  for I := 0 to Token.AttributeCount - 1 do
    if Token.Attributes[I].Name.Equals(Name) then
      Exit(True);
  Result := False;
end;

function TTagScanner.Value(const Name: UnicodeString): UnicodeString;
var
  I: LongInt;
begin
  for I := 0 to Token.AttributeCount - 1 do
    if Token.Attributes[I].Name.Equals(Name) then
      { the first of them counts }
      Exit(StripLeadingAndTrailingHTMLSpaces(Token.Attributes[I].Value.AsString));
  Result := '';
end;

function TTagScanner.LowValue(const Name: UnicodeString): UnicodeString;
begin
  Result := ToAsciiLowerString(Value(Name));
end;

function TTagScanner.HasRel(const Word_: UnicodeString): Boolean;
begin
  Result := Pos(' ' + Word_ + ' ', ' ' + SimplifyWhiteSpace(LowValue('rel')) + ' ') > 0;
end;

{ What RequestOf and RequestOfModules would make of the element. Any difference would mean that the answer is not taken,
  and asked for once more. }
function RequestOfTag(W: TDOMWindow; const Tag: TTagScanner; const Url: TGURL; const Destination: RawByteString;
  IsModule: Boolean): TFetchRequest;
var
  Policy: RawByteString;
begin
  Result := RequestFor(W, Url, Destination);
  Policy := TakePolicy(UTF8Encode(Tag.Value('referrerpolicy')));
  if (Policy = '') and Tag.HasRel('noreferrer') then
    Policy := 'no-referrer';
  if Policy <> '' then
    Result.ReferrerPolicy := Policy;
  if not IsModule and not Tag.Has('crossorigin') then
    Exit;
  Result.Mode := TFetchMode.kCors;
  if Tag.LowValue('crossorigin') <> 'use-credentials' then
    Result.Credentials := TFetchCredentials.kSameOrigin;
end;

{ Whether a script would run at all. }
function IsWantedScript(const Tag: TTagScanner; out IsModule: Boolean): Boolean;
var
  Kind: UnicodeString;
begin
  Kind := Tag.LowValue('type');
  IsModule := Kind = 'module';
  Result := IsModule or not Tag.Has('nomodule') and ((Kind = '') or IsJavaScriptMimeType(UTF8Encode(Kind)));
end;

procedure PreloadPage(W: TDOMWindow; const Text: UnicodeString);
var
  Tokenizer: THTMLTokenizer;
  Options: THTMLParserOptions;
  Input: TSegmentedString;
  Tag: TTagScanner;
  Name: TAtomicString;
  Word_: UnicodeString;
  Base: TGURL;
  { how deep within these it is }
  Templates, Pictures: LongInt;
  HasBase, IsModule: Boolean;

  procedure Ask(const Address: UnicodeString; const Destination: RawByteString; IsOfModule: Boolean = False);
  var
    Url: TGURL;
  begin
    if Address = '' then
      Exit;
    Url := Base.Resolve(SV(Address));
    if Url.IsValid and Url.SchemeIsHTTPOrHTTPS then
      StartFetch(RequestOfTag(W, Tag, Url, Destination, IsOfModule));
  end;

  procedure ScanLink;
  begin
    if Tag.HasRel('stylesheet') then
    begin
      Word_ := Tag.LowValue('type');
      { One for paper, or one that is there to be chosen, is not waited for. }
      if ((Word_ = '') or (Copy(Word_, 1, 8) = 'text/css')) and not Tag.HasRel('alternate') and
        not Tag.Has('disabled') then
        Ask(Tag.Value('href'), 'style');
    end
    else if Tag.HasRel('modulepreload') then
      Ask(Tag.Value('href'), 'script', True);
  end;

  procedure ScanStartTag;
  begin
    case LookupHTMLTag(Name) of
      kBaseTag:
        if not HasBase and Tag.Has('href') then
        begin
          HasBase := True;
          Base := Base.Resolve(SV(Tag.Value('href')));
        end;
      kTemplateTag:
        Inc(Templates);
      kPictureTag:
        Inc(Pictures);
      kLinkTag:
        if Templates = 0 then
          ScanLink;
      kScriptTag:
        if (Templates = 0) and W.MayRunScripts and IsWantedScript(Tag, IsModule) then
          Ask(Tag.Value('src'), 'script', IsModule);
      kImgTag:
        if (Templates = 0) and (Pictures = 0) and not Tag.Has('srcset') and (Tag.LowValue('loading') <> 'lazy') then
          Ask(Tag.Value('src'), 'image');
    end;
  end;

begin
  { without a real network nothing is gained }
  if not Assigned(OnStartFetch) then
    Exit;
  Options.ScriptingFlag := W.MayRunScripts;
  Options.ReadsShadowRoots := False;
  Tokenizer := THTMLTokenizer.Create(Options);
  Input := TSegmentedString.Create(Text);
  Base := BaseUrl(W.Document);
  HasBase := False;
  Templates := 0;
  Pictures := 0;
  repeat
    Tag.Token := Tokenizer.NextToken(Input);
    if Tag.Token = nil then
      Break;
    case Tag.Token.TokenType of
      kStartTag:
        begin
          Name := Tag.Token.Data.AsAtomicString;
          ScanStartTag;
          { what follows a script or a style is no HTML }
          Tokenizer.UpdateStateFor(LookupHTMLTag(Name));
        end;
      kEndTag:
        case LookupHTMLTag(Tag.Token.Data.AsAtomicString) of
          kTemplateTag:
            if Templates > 0 then
              Dec(Templates);
          kPictureTag:
            if Pictures > 0 then
              Dec(Pictures);
        end;
    end;
    Tokenizer.ClearToken;
  until False;
  Tokenizer.Free;
end;

procedure RegisterPreloadScanner;
begin
  PageArrived := PreloadPage;
end;

end.
