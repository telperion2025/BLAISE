{ loaded_page - reads a page from a folder with all that it asks for, and lays it out, for the programs that compare
  pages with Chromium. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit loaded_page;

{$mode delphi}{$H+}

interface

uses
  SysUtils, url.gurl, blink.heap, blink.dom, blink.layout_object, blink.layout_result, blink.layout_tree_builder,
  blink.style_engine, blink.text_encoding;

type
  TLoadedPage = class
  private
    FEncoding: TTextEncoding;
    FBuilder: TLayoutTreeBuilder;
    function LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
    function LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
    function LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
  protected
    FEngine: TPersistent<TStyleEngine>;
    FDocument: TPersistent<TDocument>;
    FView: TPersistent<TLayoutView>;
    FResult: TPersistent<TLayoutResult>;
  public
    { Name is within PageRoot }
    constructor Create(const Name: string);
    destructor Destroy; override;
  end;

var
  { of the window. PAGE_SIZE=1200x3000 is another }
  PageWidth: LongInt = 800;
  PageHeight: LongInt = 600;
  { the folder that addresses begin at, and the file of the font Ahem, for pages that ask for one that is not there }
  PageRoot, AhemFile: string;

{ List is tests/fonts.txt, Folder the one with those fonts }
procedure PrepareFonts(const List, Folder: string);

implementation

uses
  Classes, blaise.platform, base.containers.span, base.strings.string_view, blink.atomic_string, blink.block_node,
  blink.font_cache, blink.html_document_parser, blink.media_controls, blink.media_values, blink.text_resource_decoder,
  blink.xml_document_parser, skia.font_manager, url.url_util;

function ReadFile(const Name: RawByteString): TBytes;
var
  Text: RawByteString;
begin
  Result := nil;
  if not PlatformFile(Name, 100 * 1024 * 1024, Text) then
    Exit;
  SetLength(Result, Length(Text));
  if Text <> '' then
    Move(Text[1], Result[0], Length(Text));
end;

{ '' if it is not in that folder }
function FileOf(const Url: TGURL): string;
begin
  Result := '';
  if Url.Host = 'page.test' then
    Result := PageRoot + DecodeUrlEscapeSequences(SV(Url.Path), TDecodeUrlMode.kUtf8OrIsomorphic);
end;

{ TLoadedPage }

constructor TLoadedPage.Create(const Name: string);
var
  Text: RawByteString;
  Suffix: string;
  Decoder: TTextResourceDecoder;
begin
  if not PlatformFile(PageRoot + '/' + Name, 100 * 1024 * 1024, Text) then
    raise Exception.Create('cannot read ' + Name);
  Suffix := LowerCase(ExtractFileExt(Name));
  if (Suffix = '.svg') or (Suffix = '.xht') or (Suffix = '.xhtml') or (Suffix = '.xml') then
  begin
    Decoder := TTextResourceDecoder.Create(TResourceContentType.kXML, UTF8Encoding);
    FDocument.Obj := ParseXMLDocument(Decoder.Decode(AsByteSpan(Text)));
  end
  else
  begin
    Decoder := TTextResourceDecoder.Create(TResourceContentType.kHTML, Latin1Encoding);
    FDocument.Obj := ParseHTMLDocument(Decoder.Decode(AsByteSpan(Text)));
  end;
  FEncoding := Decoder.Encoding;
  FEngine.Obj := TStyleEngine.Create(FDocument.Obj, TGURL.Create(SV('http://page.test/' + Name)),
    TMediaValuesData.Create(PageWidth, PageHeight));
  FEngine.Obj.OnLoadStyleSheet := LoadStyleSheet;
  FEngine.Obj.FontSelector.Loader.OnLoadFont := LoadFont;
  FEngine.Obj.Images.OnLoadImage := LoadImage;
  FEngine.Obj.UpdateActiveStyle;
  FEngine.Obj.RecalcStyle;
  { which fonts it takes is known only once there are letters to be drawn }
  repeat
    if FBuilder <> nil then
    begin
      FEngine.Obj.FontSelector.Loader.LoadWaiting;
      FEngine.Obj.RecalcStyle;
      FBuilder.Free;
    end;
    FBuilder := TLayoutTreeBuilder.Create(FEngine.Obj);
    FBuilder.IncludingHiddenContent := True;
    FView.Obj := FBuilder.Build(FDocument.Obj);
    FResult.Obj := LayoutPage(FView.Obj);
  until not UpdateMediaControls(FDocument.Obj) and not FEngine.Obj.FontSelector.Loader.HasWaiting;
end;

destructor TLoadedPage.Destroy;
begin
  FBuilder.Free;
  inherited;
end;

function TLoadedPage.LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
begin
  Data := ReadFile(FileOf(Url));
  if (Data = nil) and (ExtractFileName(Url.Path) = 'Ahem.ttf') then
    Data := ReadFile(AhemFile);
  Result := Data <> nil;
end;

function TLoadedPage.LoadImage(const Url: TGURL; out Data: TBytes): Boolean;
begin
  Data := ReadFile(FileOf(Url));
  Result := Data <> nil;
end;

function TLoadedPage.LoadStyleSheet(const Url: TGURL; out Text: UnicodeString): Boolean;
var
  Bytes: RawByteString;
  Decoder: TTextResourceDecoder;
begin
  Result := (FileOf(Url) <> '') and PlatformFile(FileOf(Url), 100 * 1024 * 1024, Bytes);
  if not Result then
    Exit;
  { one that does not say in what it is written is written as the page }
  Decoder := TTextResourceDecoder.Create(TResourceContentType.kCSS, FEncoding);
  Text := Decoder.Decode(AsByteSpan(Bytes));
end;

procedure PrepareFonts(const List, Folder: string);
var
  Size: string;
  Manager: TSkFontManager;
  Lines: TStringList;
  Fields: TStringArray;
  I: LongInt;
begin
  Size := GetEnvironmentVariable('PAGE_SIZE');
  if Size <> '' then
  begin
    PageWidth := StrToInt(Copy(Size, 1, Pos('x', Size) - 1));
    PageHeight := StrToInt(Copy(Size, Pos('x', Size) + 1, 9));
  end;
  Manager := TSkFontManager.Create(ReadFile);
  Lines := TStringList.Create;
  Lines.LoadFromFile(List);
  for I := 0 to Lines.Count - 1 do
  begin
    Fields := Lines[I].Split([#9]);
    if Length(Fields) < 3 then
      Continue;
    if Fields[0] = 'font' then
      Manager.AddFile(Folder + '/' + Fields[1])
    else if Fields[0] = 'alias' then
      Manager.AddAlias(UnicodeString(Fields[1]), UnicodeString(Fields[2]));
  end;
  Lines.Free;
  FontCache.FontManager := Manager;
  FontCache.SystemFontFamily := TAtomicString.Create('sans');
end;

end.
