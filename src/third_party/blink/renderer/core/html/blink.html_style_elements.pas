{ blink.html_style_elements - the elements that bring a style sheet: style, also that of SVG, and link, with the other
  things that a link has loaded. After Chromium 150's core/html/html_style_element.*, html_link_element.*,
  link_style.*, link_resource.* and core/css/style_element.*. Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2001
  Dirk Mueller, 2003-2009 Apple Inc., 2006 Nikolas Zimmermann. Pascal version copyright (c) 2026 telperion2025. GNU
  LGPL 2 or later, see LICENSES.

  What is different here:
  - A style sheet that the parser meets is there at once, so that no script has to wait for it. One of a link that a
    script puts in comes a little later.
  - What a link says to load before it is needed is loaded, but not kept. }
unit blink.html_style_elements;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.atomic_string, blink.qualified_name, blink.dom, blink.event_loop, blink.local_frame,
  blink.css_style_sheet;

type
  { tells an element whether it has got its style sheet }
  TSheetTask = class(TTask)
  public
    Element: TElement;
    Window: TDOMWindow;
    IsFailed: Boolean;
    { the element is to look what it has only now }
    IsFirst: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  THTMLStyleElement = class(THTMLElement)
  protected
    procedure DidInsertSubtree; override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure ChildrenChanged; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  end;

  TSVGStyleElement = class(TSVGElement)
  protected
    procedure DidInsertSubtree; override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure ChildrenChanged; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  end;

  THTMLLinkElement = class(THTMLElement)
  private
    { one that a script puts in or changes loads a little later }
    FTask: TSheetTask;
    procedure Process;
    procedure Load(Task: TSheetTask);
  protected
    procedure DidInsertSubtree; override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    { a script has said disabled := False }
    IsEnabledByScript: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure RegisterStyleElements;

implementation

uses
  SysUtils, base.strings.string_view, url.gurl, blink.idl, blink.v8_binding, blink.string_functions, blink.reflection,
  blink.fetcher, blink.dom_window, blink.page_layout,
  blink.text_encoding, blink.text_resource_decoder, blink.style_rule, blink.css_parser, blink.media_query_parser;

{ --- reading --- }

{ loads what the style sheet imports. False if one of them cannot be had }
function LoadImports(Sheet: TStyleSheetContents; Document: TDocument; const Above: TNameArray): Boolean;
var
  I: SizeInt;
  Import: TStyleRuleImport;
  Url: TGURL;
  Each, Text: UnicodeString;
  Charset: RawByteString;
  Below: TNameArray;
  Answer: TFetched;
  IsWithin: Boolean;
begin
  Result := True;
  for I := 0 to Sheet.RuleCount - 1 do
  begin
    if not (Sheet[I] is TStyleRuleImport) then Continue;
    Import := TStyleRuleImport(Sheet[I]);
    if not Import.IsSupported then Continue;
    { this address is always UTF-8 }
    Url := Sheet.Context.BaseUrl.Resolve(SV(Import.Href));
    if not Url.IsValid then Continue;
    IsWithin := False;
    for Each in Above do
      if Each = UrlText(Url) then IsWithin := True;
    if IsWithin then Continue;
    if not Fetch(Url, Answer) or not Answer.IsOk then
    begin
      Result := False;
      Continue;
    end;
    Import.StyleSheet := TStyleSheetContents.Create(NewSheetContext(Document, Answer.Url));
    Text := Answer.Text(TResourceContentType.kCSS, Sheet.Context.Charset, Charset);
    Import.StyleSheet.Context.Charset := Charset;
    ParseStyleSheet(Text, Import.StyleSheet);
    Below := Copy(Above);
    Insert(UrlText(Url), Below, 0);
    if not LoadImports(Import.StyleSheet, Document, Below) then Result := False;
  end;
end;

{ nil for all }
procedure SetMedia(Sheet: TCSSStyleSheet; const Text: UnicodeString);
begin
  if Text = '' then Sheet.MediaQueries := nil
  else Sheet.MediaQueries := TMediaQueryParser.ParseMediaQuerySet(Text);
end;

{ --- TSheetTask --- }

procedure TSheetTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
  Visitor.Trace(Window);
end;

procedure MakeSheet(Element: TElement); forward;

procedure TSheetTask.Run;
var
  Before: Double;
begin
  if IsFirst and Element.IsConnected then
    if Element is THTMLLinkElement then
    begin
      Before := SumOfDelays;
      THTMLLinkElement(Element).Load(Self);
      if SumOfDelays > Before then
      begin
        IsFirst := False;
        PostTask(Self, SumOfDelays - Before);
        Exit;
      end;
    end
    else
    begin
      { it has fired for its text already, or does so when there is a style sheet }
      if SheetOf(Element) = nil then MakeSheet(Element);
      if Window <> nil then Window.RemoveBlocker;
      Exit;
    end;
  if IsFailed then Element.Fire('error') else Element.Fire('load');
  if Window <> nil then Window.RemoveBlocker;
end;

{ Delay: until it has arrived }
procedure PostSheetTask(Task: TSheetTask; Delay: Double = 0);
begin
  Task.Window := WindowOf(Task.Element);
  if Task.Window <> nil then Task.Window.AddBlocker;
  PostTask(Task, Delay);
end;

{ --- pictures that a style names, or an element of an svg --- }

type
  { image, feImage and use }
  TSVGPictureElement = class(TSVGElement)
  private
    procedure Ask;
    procedure LoadPicture;
  protected
    procedure DidInsertSubtree; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  end;

var
  PreviousAfterFrame: procedure(Window: TDOMWindow);

const
  { of a window: it is to be laid out in its next frame, so that what it shows is fetched }
  kPicturesWanted = 'pictures wanted';

procedure WantPictures(Node: TNode);
var
  W: TDOMWindow;
begin
  W := WindowOf(Node);
  if (W = nil) or not W.IsShown or not Node.IsConnected then
    Exit;
  W.Parts[kPicturesWanted] := W.Document;
  RequestFrame(W);
end;

procedure LoadPictures(Window: TDOMWindow);
begin
  if Assigned(PreviousAfterFrame) then
    PreviousAfterFrame(Window);
  if Window.Parts[kPicturesWanted] = nil then
    Exit;
  Window.Parts[kPicturesWanted] := nil;
  LaidOut(Window.Document);
end;

procedure TSVGPictureElement.Ask;
begin
  WantPictures(Self);
  { a filter is only made when something is painted with it }
  if (TagQName.Impl^.SVGTag = kSVGFeImageTag) and IsConnected and (WindowOf(Self) <> nil) then
    PostMethod(Self, LoadPicture);
end;

procedure TSVGPictureElement.LoadPicture;
var
  Address: UnicodeString;
begin
  Address := GetAttribute(TQualifiedName(kHrefAttr)).Text;
  if Address = '' then
    Address := GetAttribute(TQualifiedName(kXLinkHrefAttr)).Text;
  Address := StripLeadingAndTrailingHTMLSpaces(Address);
  if (Address <> '') and (Address[1] <> '#') and WindowOf(Self).IsShown then
    LayoutOfWindow(WindowOf(Self)).Engine.Images.Load(CompleteUrl(GetDocument, Address));
end;

procedure TSVGPictureElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  Ask;
end;

procedure TSVGPictureElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString;
  IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if UnicodeString(Name.LocalName) = 'href' then
    Ask;
end;

{ --- style --- }

{ out of the text in the element }
procedure MakeSheet(Element: TElement);
var
  Before: Double;
  Contents: TStyleSheetContents;
  Sheet: TCSSStyleSheet;
  Url: TGURL;
  Kind: UnicodeString;
  Task: TSheetTask;
begin
  SetSheetOf(Element, nil);
  if not Element.IsConnected then Exit;
  Kind := ToAsciiLowerString(UnicodeString(Element.GetAttribute(TQualifiedName(kTypeAttr))));
  if (Kind <> '') and (Kind <> 'text/css') then Exit;
  if WindowOf(Element) = nil then Exit;
  Url := BaseUrl(Element.GetDocument);
  Contents := TStyleSheetContents.Create(NewSheetContext(Element.GetDocument, Url));
  ParseStyleSheet(Element.OwnText, Contents);
  if Pos(UnicodeString('url('), Element.OwnText) > 0 then
    WantPictures(Element);
  Sheet := TCSSStyleSheet.Create(Contents, Element);
  SetMedia(Sheet, UnicodeString(Element.GetAttribute(TQualifiedName(kMediaAttr))));
  if not Element.IsInShadowTree then
    Sheet.Title := UnicodeString(Element.GetAttribute(TQualifiedName(kTitleAttr)));
  Task := TSheetTask.Create;
  Task.Element := Element;
  Before := SumOfDelays;
  Task.IsFailed := not LoadImports(Contents, Element.GetDocument, [UrlText(Url)]);
  SetSheetOf(Element, Sheet);
  PostSheetTask(Task, SumOfDelays - Before);
end;

procedure StyleInserted(Element: TElement);
var
  Task: TSheetTask;
begin
  if not Element.IsConnected then Exit;
  if JustParsed <> Element then
  begin
    MakeSheet(Element);
    Exit;
  end;
  { its text comes next, if there is any }
  if WindowOf(Element) = nil then Exit;
  Task := TSheetTask.Create;
  Task.Element := Element;
  Task.IsFirst := True;
  PostSheetTask(Task);
end;

procedure StyleAttributeChanged(Element: TElement; const Name: TQualifiedName; const Value: UnicodeString);
begin
  if Name = kMediaAttr then
  begin
    if SheetOf(Element) <> nil then
    begin
      SetMedia(SheetOf(Element), Value);
      Inc(StyleSheetsVersion);
    end;
  end
  else if Name = kTitleAttr then
  begin
    if (SheetOf(Element) <> nil) and not Element.IsInShadowTree then
    begin
      SheetOf(Element).Title := Value;
      Inc(StyleSheetsVersion);
    end;
  end
  else if (Name = kTypeAttr) and Element.IsConnected and (JustParsed <> Element) then MakeSheet(Element);
end;

procedure THTMLStyleElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  StyleInserted(Self);
end;

procedure THTMLStyleElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if not IsConnected then SetSheetOf(Self, nil);
end;

procedure THTMLStyleElement.ChildrenChanged;
begin
  inherited ChildrenChanged;
  if IsConnected then MakeSheet(Self);
end;

procedure THTMLStyleElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  StyleAttributeChanged(Self, Name, UnicodeString(Value));
end;

procedure TSVGStyleElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  StyleInserted(Self);
end;

procedure TSVGStyleElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if not IsConnected then SetSheetOf(Self, nil);
end;

procedure TSVGStyleElement.ChildrenChanged;
begin
  inherited ChildrenChanged;
  if IsConnected then MakeSheet(Self);
end;

procedure TSVGStyleElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  StyleAttributeChanged(Self, Name, UnicodeString(Value));
end;

{ --- link --- }

type
  TLinkKind = (kNone, kStyleSheet, kPreload, kModulePreload, kPrefetch);

function HasWord(Element: TElement; const Wanted: UnicodeString): Boolean;
var
  Text: UnicodeString;
begin
  Text := UnicodeString(Element.GetAttribute(TQualifiedName(kRelAttr)));
  Result := Pos(' ' + Wanted + ' ', ' ' + ToAsciiLowerString(SimplifyWhiteSpace(Text)) + ' ') > 0;
end;

function KindOfLink(Element: TElement): TLinkKind;
const
  { what `as` may be }
  kThings = ' audio document embed fetch font image json object script style track video worker xslt ';
var
  Text: UnicodeString;
begin
  Result := TLinkKind.kNone;
  if not Element.IsConnected or (WindowOf(Element) = nil) or not Element.HasAttribute(TQualifiedName(kHrefAttr)) then
    Exit;
  if StripLeadingAndTrailingHTMLSpaces(Element.GetAttribute(TQualifiedName(kHrefAttr)).Text) = '' then Exit;
  Text := ToAsciiLowerString(UnicodeString(Element.GetAttribute(TQualifiedName(kTypeAttr))));
  if HasWord(Element, 'stylesheet') then
  begin
    if Element.HasAttribute(TQualifiedName(kDisabledAttr)) then Exit;
    if Pos(';', Text) > 0 then Text := Copy(Text, 1, Pos(';', Text) - 1);
    Text := StripLeadingAndTrailingHTMLSpaces(Text);
    if (Text = '') or (Text = 'text/css') then Exit(TLinkKind.kStyleSheet);
    Exit;
  end;
  if HasWord(Element, 'modulepreload') then Exit(TLinkKind.kModulePreload);
  if HasWord(Element, 'prefetch') then Exit(TLinkKind.kPrefetch);
  if HasWord(Element, 'preload') then
  begin
    Text := ToAsciiLowerString(UnicodeString(Element.GetAttribute(TQualifiedName(kAsAttr))));
    if (Text <> '') and (Pos(' ' + Text + ' ', kThings) > 0) and (Text <> 'audio') and (Text <> 'video') then
      Exit(TLinkKind.kPreload);
  end;
end;

procedure THTMLLinkElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTask);
end;

{ something about it has changed }
procedure THTMLLinkElement.Process;
var
  Before: Double;
  Kind: TLinkKind;
  Task: TSheetTask;
begin
  Kind := KindOfLink(Self);
  if Kind <> TLinkKind.kStyleSheet then SetSheetOf(Self, nil);
  if FTask <> nil then
  begin
    { it will see }
    if Kind <> TLinkKind.kNone then Exit;
    FTask.Cancel;
    if FTask.Window <> nil then FTask.Window.RemoveBlocker;
    FTask := nil;
  end;
  if Kind = TLinkKind.kNone then Exit;
  Task := TSheetTask.Create;
  Task.Element := Self;
  Before := SumOfDelays;
  if JustParsed = Self then Load(Task)
  else
  begin
    Task.IsFirst := True;
    FTask := Task;
  end;
  PostSheetTask(Task, SumOfDelays - Before);
end;

procedure THTMLLinkElement.Load(Task: TSheetTask);
var
  Url: TGURL;
  Answer: TFetched;
  Contents: TStyleSheetContents;
  Sheet: TCSSStyleSheet;
  Kind: TLinkKind;
  Charset, Encoding, Allowed: RawByteString;
  Text: UnicodeString;
  IsElsewhere: Boolean;
begin
  FTask := nil;
  Kind := KindOfLink(Self);
  Url := CompleteUrl(GetDocument, StripLeadingAndTrailingHTMLSpaces(GetAttribute(TQualifiedName(kHrefAttr)).Text));
  Task.IsFailed := not Url.IsValid or not Fetch(RequestOf(Self, Url), Answer) or (Answer.Status >= 400) and not
    (Kind = TLinkKind.kPrefetch);
  if Kind <> TLinkKind.kStyleSheet then Exit;
  SetSheetOf(Self, nil);
  if not Task.IsFailed and (Answer.MimeType <> 'text/css') and not (GetDocument.InQuirksMode and
    (OriginText(Answer.Url) = WindowOf(Self).Origin)) then
    Task.IsFailed := True;
  if Task.IsFailed then Exit;
  IsElsewhere := (OriginText(Answer.Url) <> WindowOf(Self).Origin) and not Url.SchemeIs('data') and
    not Url.SchemeIs('blob');
  if IsElsewhere and HasAttribute(TQualifiedName(kCrossoriginAttr)) then
  begin
    Allowed := Answer.Header('Access-Control-Allow-Origin');
    if (Allowed <> '*') and (UnicodeString(Allowed) <> WindowOf(Self).Origin) then
    begin
      Task.IsFailed := True;
      Exit;
    end;
    IsElsewhere := False;
  end;
  Contents := TStyleSheetContents.Create(NewSheetContext(GetDocument, Answer.Url));
  Charset := UTF8Encode(UnicodeString(GetAttribute(TQualifiedName(kCharsetAttr))));
  if Charset = '' then Charset := UTF8Encode(GetDocument.CharacterSet);
  Text := Answer.Text(TResourceContentType.kCSS, Charset, Encoding);
  Contents.Context.Charset := Encoding;
  ParseStyleSheet(Text, Contents);
  if Pos(UnicodeString('url('), Text) > 0 then
    WantPictures(Self);
  Sheet := TCSSStyleSheet.Create(Contents, Self);
  Sheet.Href := UrlText(Url);
  Sheet.IsClosed := IsElsewhere;
  Sheet.IsAlternate := HasWord(Self, 'alternate') and not IsEnabledByScript;
  SetMedia(Sheet, UnicodeString(GetAttribute(TQualifiedName(kMediaAttr))));
  if not IsInShadowTree then Sheet.Title := UnicodeString(GetAttribute(TQualifiedName(kTitleAttr)));
  if not LoadImports(Contents, GetDocument, [UrlText(Url)]) then Task.IsFailed := True;
  SetSheetOf(Self, Sheet);
end;

procedure THTMLLinkElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  if IsConnected then Process;
end;

procedure THTMLLinkElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if not IsConnected then Process;
end;

procedure THTMLLinkElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if not IsConnected then Exit;
  if (Name = kMediaAttr) or (Name = kTitleAttr) then
  begin
    if SheetOf(Self) = nil then Exit;
    if Name = kMediaAttr then SetMedia(SheetOf(Self), UnicodeString(Value))
    else SheetOf(Self).Title := UnicodeString(Value);
    Inc(StyleSheetsVersion);
  end
  else if (Name = kRelAttr) or (Name = kHrefAttr) or (Name = kTypeAttr) or (Name = kDisabledAttr) or
    (Name = kAsAttr) or (Name = kCrossoriginAttr) then
    Process;
end;

{ --- instructions in XML --- }

{ those of XML: numbers and the five names }
function WithoutReferences(const S: UnicodeString): UnicodeString;
const
  kNames: array[0..4] of UnicodeString = ('amp', 'lt', 'gt', 'quot', 'apos');
  kMeant: array[0..4] of WideChar = ('&', '<', '>', '"', '''');
var
  At, Finish: SizeInt;
  Name: UnicodeString;
  Code, I: LongInt;
begin
  Result := '';
  At := 1;
  while At <= Length(S) do
  begin
    Finish := Pos(UnicodeString(';'), S, At);
    if (S[At] <> '&') or (Finish = 0) then
    begin
      Result := Result + S[At];
      Inc(At);
      Continue;
    end;
    Name := Copy(S, At + 1, Finish - At - 1);
    At := Finish + 1;
    if Copy(Name, 1, 2) = '#x' then
      Code := StrToIntDef('$' + string(Copy(Name, 3, MaxInt)), -1)
    else if Copy(Name, 1, 1) = '#' then
      Code := StrToIntDef(string(Copy(Name, 2, MaxInt)), -1)
    else
    begin
      Code := -1;
      for I := 0 to High(kNames) do
        if Name = kNames[I] then
          Code := Ord(kMeant[I]);
    end;
    if (Code < 0) or (Code > $10FFFF) then
      Result := Result + '&' + Name + ';'
    else if Code < $10000 then
      Result := Result + WideChar(Code)
    else
      Result := Result + WideChar($D800 + (Code - $10000) shr 10) + WideChar($DC00 + (Code - $10000) and $3FF);
  end;
end;

{ of what is written in it as in a tag }
function PartOfInstruction(const Data, Name: UnicodeString): UnicodeString;
var
  At, Finish: SizeInt;
  Found: UnicodeString;
begin
  At := 1;
  repeat
    while (At <= Length(Data)) and IsHTMLSpace(Data[At]) do Inc(At);
    Finish := At;
    while (Finish <= Length(Data)) and (Data[Finish] <> '=') and not IsHTMLSpace(Data[Finish]) do Inc(Finish);
    Found := Copy(Data, At, Finish - At);
    At := Finish;
    while (At <= Length(Data)) and (IsHTMLSpace(Data[At]) or (Data[At] = '=')) do Inc(At);
    if (At > Length(Data)) or (Data[At] <> '"') and (Data[At] <> '''') then Exit('');
    Finish := At + 1;
    while (Finish <= Length(Data)) and (Data[Finish] <> Data[At]) do Inc(Finish);
    if Found = Name then
      Exit(WithoutReferences(Copy(Data, At + 1, Finish - At - 1)));
    At := Finish + 1;
  until False;
end;

procedure InstructionMoves(Node: TProcessingInstruction; IsThere: Boolean);
var
  Data, Kind: UnicodeString;
  Url: TGURL;
  Answer: TFetched;
  Contents: TStyleSheetContents;
  Sheet: TCSSStyleSheet;
  Document: TDocument;
begin
  Document := Node.GetDocument;
  if (Document.Window = nil) or (Node.Target <> 'xml-stylesheet') then
    Exit;
  SetSheetOf(Node, nil);
  if not IsThere then
    Exit;
  Data := Node.Data;
  Kind := PartOfInstruction(Data, 'type');
  { this address is always UTF-8 }
  Url := BaseUrl(Document).Resolve(SV(PartOfInstruction(Data, 'href')));
  if ((Kind <> '') and (Kind <> 'text/css')) or not Url.IsValid or not Fetch(Url, Answer) or not Answer.IsOk then
    Exit;
  Contents := TStyleSheetContents.Create(NewSheetContext(Document, Answer.Url));
  ParseStyleSheet(Answer.Text(TResourceContentType.kCSS), Contents);
  Sheet := TCSSStyleSheet.Create(Contents, Node);
  Sheet.Href := UrlText(Url);
  Sheet.Title := PartOfInstruction(Data, 'title');
  Sheet.IsAlternate := PartOfInstruction(Data, 'alternate') = 'yes';
  SetMedia(Sheet, PartOfInstruction(Data, 'media'));
  LoadImports(Contents, Document, [UrlText(Url)]);
  SetSheetOf(Node, Sheet);
end;

{ --- for scripts --- }

procedure GetSheet(C: TCall);
begin
  C.Return(SheetOf(TNode(C.This)));
end;

procedure GetStyleDisabled(C: TCall);
begin
  C.ReturnFlag((SheetOf(TNode(C.This)) <> nil) and SheetOf(TNode(C.This)).IsDisabled);
end;

procedure SetStyleDisabled(C: TCall);
begin
  if SheetOf(TNode(C.This)) = nil then Exit;
  SheetOf(TNode(C.This)).IsDisabled := C.Flag(0);
  Inc(StyleSheetsVersion);
end;

procedure GetLinkDisabled(C: TCall);
begin
  C.ReturnFlag(TElement(C.This).HasAttribute(TQualifiedName(kDisabledAttr)));
end;

procedure SetLinkDisabled(C: TCall);
begin
  THTMLLinkElement(C.This).IsEnabledByScript := not C.Flag(0);
  if (SheetOf(TNode(C.This)) <> nil) and not C.Flag(0) then
  begin
    SheetOf(TNode(C.This)).IsAlternate := False;
    Inc(StyleSheetsVersion);
  end;
  SetBooleanAttribute(TElement(C.This), TQualifiedName(kDisabledAttr), C.Flag(0));
end;

procedure RegisterStyleElements;
begin
  HTMLElementClasses[kStyleTag] := THTMLStyleElement;
  HTMLElementClasses[kLinkTag] := THTMLLinkElement;
  SVGElementClasses[kSVGStyleTag] := TSVGStyleElement;
  SVGElementClasses[kSVGImageTag] := TSVGPictureElement;
  SVGElementClasses[kSVGFeImageTag] := TSVGPictureElement;
  SVGElementClasses[kSVGUseTag] := TSVGPictureElement;
  InstructionMoved := InstructionMoves;
  PreviousAfterFrame := AfterFrame;
  AfterFrame := LoadPictures;
  Getter(HTMLStyleElement_sheet, GetSheet);
  Getter(HTMLLinkElement_sheet, GetSheet);
  Getter(SVGStyleElement_sheet, GetSheet);
  Getter(ProcessingInstruction_sheet, GetSheet);
  Attribute(HTMLStyleElement_disabled, GetStyleDisabled, SetStyleDisabled);
  Attribute(SVGStyleElement_disabled, GetStyleDisabled, SetStyleDisabled);
  Attribute(HTMLLinkElement_disabled, GetLinkDisabled, SetLinkDisabled);
end;

end.
