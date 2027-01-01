{ blink.html_methods - what scripts find in elements of HTML that have no unit of their own: languages and directions,
  editing, links, tables, lists and titles. After Chromium 150's core/html/: html_element.*,
  html_hyperlink_element_utils.*,
  html_anchor_element.*, html_area_element.*, html_table_element.*, html_table_section_element.*,
  html_table_row_element.*, html_table_cell_element.*, html_table_rows_collection.*, html_olist_element.*,
  html_base_element.*, html_title_element.*, html_map_element.*, html_marquee_element.* and core/dom/
  dom_url_utils.*. Copyright (C) 1997 Martin Jones, 1998 Waldo Bastian, 1999 Lars Knoll, 1999 Antti Koivisto, 2000 Simon
  Hausmann, 2003-2011 Apple Inc., 2012 Motorola Mobility and The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here: the address of a link is parsed when somebody asks for it. ping and download do nothing. }
unit blink.html_methods;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$minfpconstprec 64}

interface

uses
  blink.event, blink.dom, blink.v8_binding;

type
  { a and area }
  THTMLAnchorElement = class(THTMLElement)
  public
    function HasActivationBehavior: Boolean; override;
    procedure Activate(Event: TEvent); override;
  end;

var
  { what somebody sees of the text in it. Without this function it is all of the text }
  InnerTextOf: function(Element: TElement): UnicodeString;

{ goes where the link says }
procedure FollowLink(Element: TElement; const Address: UnicodeString; Event: TEvent);
{ can somebody write into it? }
function IsContentEditable(Element: TElement): Boolean;
{ Says what stands behind all the members in this unit. }
procedure RegisterHTMLMethods;

implementation

uses
  SysUtils, Math, url.gurl, base.strings.string_view, blink.heap, blink.atomic_string,
  blink.qualified_name, blink.string_functions, blink.html_elements, blink.html_parser_idioms, blink.node_list,
  blink.idl, blink.dom_url, blink.form_data, blink.form_state, blink.local_frame, blink.reflection, blink.fetcher,
  blink.script_wrappable, blink.event_handler, blink.event_loop;

type
  { the nonce that scripts see, which the page may hide in the attribute }
  TNonce = class(TScriptWrappable)
  public
    Value, OfAttribute: UnicodeString;
  end;

  { fetches a file that a link with the attribute download leads to }
  TSaveTask = class(TTask)
  public
    Frame: TFrame;
    Request: TFetchRequest;
    Name: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

{ The element whose member is called. }
function El(C: TCall): TElement; inline;
begin
  Result := TElement(C.This);
end;

function Attr(E: TElement; Name: THTMLAttr): UnicodeString; inline;
begin
  Result := E.GetAttribute(TQualifiedName(Name));
end;

function HasAttr(E: TElement; Name: THTMLAttr): Boolean; inline;
begin
  Result := E.HasAttribute(TQualifiedName(Name));
end;

{ --- every element --- }

{ The nearest element that says something decides. Without any, pages are translated. }
procedure GetTranslate(C: TCall);
var
  E: TElement;
  S: UnicodeString;
begin
  C.ReturnFlag(True);
  E := El(C);
  while E <> nil do
  begin
    if E.IsHTMLElement and HasAttr(E, kTranslateAttr) then
    begin
      S := Attr(E, kTranslateAttr);
      if (S = '') or EqualIgnoringAsciiCase(S, 'yes') then
        Exit;
      if EqualIgnoringAsciiCase(S, 'no') then
      begin
        C.ReturnFlag(False);
        Exit;
      end;
    end;
    E := E.ParentElement;
  end;
end;

const
  kYesNo: array[Boolean] of UnicodeString = ('no', 'yes');
  kTrueFalse: array[Boolean] of UnicodeString = ('false', 'true');

procedure SetTranslate(C: TCall); begin SetText(El(C), kTranslateAttr, kYesNo[C.Flag(0)]); end;

{ Only the three known words are shown. }
procedure GetDir(C: TCall);
var
  S: UnicodeString;
begin
  S := LowerCase(Attr(El(C), kDirAttr));
  if (S <> 'ltr') and (S <> 'rtl') and (S <> 'auto') then
    S := '';
  C.ReturnText(S);
end;

procedure SetDir(C: TCall); begin SetText(El(C), kDirAttr, C.Text(0)); end;

{ hidden is a flag or the text "until-found", and so the kinds of both have to be told apart. }
procedure GetHidden(C: TCall);
begin
  if HasAttr(El(C), kHiddenAttr) and EqualIgnoringAsciiCase(Attr(El(C), kHiddenAttr), 'until-found') then
    C.ReturnText('until-found')
  else
    C.ReturnFlag(HasAttr(El(C), kHiddenAttr));
end;

{ As the standard says: numbers and texts count as true unless they are 0, NaN or empty. }
procedure SetHidden(C: TCall);
var
  IsHidden: Boolean;
begin
  IsHidden := False;
  if not C.IsNull(0) then
    case C.Args[0].Kind of
      TIdlKind.kDouble, TIdlKind.kUnrestrictedDouble: IsHidden := not IsNan(C.Number(0)) and (C.Number(0) <> 0);
      TIdlKind.kBoolean: IsHidden := C.Flag(0);
    else
      if EqualIgnoringAsciiCase(C.Text(0), 'until-found') then
      begin
        SetText(El(C), kHiddenAttr, 'until-found');
        Exit;
      end;
      IsHidden := C.Text(0) <> '';
    end;
  SetBooleanAttribute(El(C), kHiddenAttr, IsHidden);
end;

{ Pictures and links can be dragged unless they say otherwise. }
procedure GetDraggable(C: TCall);
var
  S: UnicodeString;
begin
  S := Attr(El(C), kDraggableAttr);
  if EqualIgnoringAsciiCase(S, 'true') then
    C.ReturnFlag(True)
  else if EqualIgnoringAsciiCase(S, 'false') then
    C.ReturnFlag(False)
  else
    C.ReturnFlag((El(C).HTMLTag = kImgTag) or (El(C).HTMLTag = kATag) and HasAttr(El(C), kHrefAttr));
end;

procedure SetDraggable(C: TCall); begin SetText(El(C), kDraggableAttr, kTrueFalse[C.Flag(0)]); end;

{ Like translate, this comes from the nearest element that says something. }
procedure GetSpellcheck(C: TCall);
var
  E: TElement;
  S: UnicodeString;
begin
  C.ReturnFlag(True);
  E := El(C);
  while E <> nil do
  begin
    if HasAttr(E, kSpellcheckAttr) then
    begin
      S := Attr(E, kSpellcheckAttr);
      if (S = '') or EqualIgnoringAsciiCase(S, 'true') then
        Exit;
      if EqualIgnoringAsciiCase(S, 'false') then
      begin
        C.ReturnFlag(False);
        Exit;
      end;
    end;
    E := E.ParentElement;
  end;
end;

procedure SetSpellcheck(C: TCall); begin SetText(El(C), kSpellcheckAttr, kTrueFalse[C.Flag(0)]); end;

{ Everything but "false" means yes. }
procedure GetWritingSuggestions(C: TCall);
var
  E: TElement;
begin
  E := El(C);
  while E <> nil do
  begin
    if HasAttr(E, kWritingsuggestionsAttr) then
    begin
      C.ReturnText(kTrueFalse[not EqualIgnoringAsciiCase(Attr(E, kWritingsuggestionsAttr), 'false')]);
      Exit;
    end;
    E := E.ParentElement;
  end;
  C.ReturnText('true');
end;

procedure SetWritingSuggestions(C: TCall); begin SetText(El(C), kWritingsuggestionsAttr, C.Text(0)); end;

{ A control asks its form if it says nothing itself. }
procedure GetAutocapitalize(C: TCall);
var
  E: TElement;
  S: UnicodeString;
begin
  E := El(C);
  if (E is THTMLFormAssociatedElement) and (Attr(E, kAutocapitalizeAttr) = '') and (FormOwner(E) <> nil) and
    not (E.HTMLTag in [kImgTag, kObjectTag]) then
    E := FormOwner(E);
  S := LowerCase(Attr(E, kAutocapitalizeAttr));
  if S = '' then
    C.ReturnText('')
  else if (S = 'off') or (S = 'none') then
    C.ReturnText('none')
  else if (S = 'words') or (S = 'characters') then
    C.ReturnText(S)
  else
    C.ReturnText('sentences');
end;

procedure SetAutocapitalize(C: TCall); begin SetText(El(C), kAutocapitalizeAttr, C.Text(0)); end;

{ '' if it says nothing }
function EditableText(E: TElement): UnicodeString;
begin
  Result := '';
  if not E.IsHTMLElement or not HasAttr(E, kContenteditableAttr) then
    Exit;
  Result := LowerCase(Attr(E, kContenteditableAttr));
  if Result = '' then
    Result := 'true'
  else if (Result <> 'true') and (Result <> 'false') and (Result <> 'plaintext-only') then
    Result := '';
end;

{ The nearest element with contenteditable decides, and at last the document as a whole. }
function IsContentEditable(Element: TElement): Boolean;
var
  S: UnicodeString;
  E: TElement;
begin
  E := Element;
  while E <> nil do
  begin
    S := EditableText(E);
    if S <> '' then
      Exit(S <> 'false');
    E := E.ParentElement;
  end;
  Result := (Element.TreeRoot = Element.GetDocument) and Element.GetDocument.IsDesignMode;
end;

procedure GetContentEditable(C: TCall);
begin
  if EditableText(El(C)) = '' then
    C.ReturnText('inherit')
  else
    C.ReturnText(EditableText(El(C)));
end;

procedure SetContentEditable(C: TCall);
var
  S: UnicodeString;
begin
  S := LowerCase(C.Text(0));
  if S = 'inherit' then
    El(C).RemoveAttribute(TQualifiedName(kContenteditableAttr))
  else if (S = 'true') or (S = 'false') or (S = 'plaintext-only') then
    SetText(El(C), kContenteditableAttr, S)
  else
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The value provided (''' + C.Text(0) +
      ''') is not one of ''true'', ''false'', ''plaintext-only'', or ''inherit''.');
end;

{ Unlike contentEditable this one also knows what the elements around it say. }
procedure GetIsContentEditable(C: TCall); begin C.ReturnFlag(IsContentEditable(El(C))); end;

{ document.designMode = "on" makes the whole page one that can be written into. }
procedure GetDesignMode(C: TCall);
const
  kOnOff: array[Boolean] of UnicodeString = ('off', 'on');
begin
  C.ReturnText(kOnOff[TDocument(C.This).IsDesignMode]);
end;

procedure SetDesignMode(C: TCall);
begin
  if EqualIgnoringAsciiCase(C.Text(0), 'on') then
    TDocument(C.This).IsDesignMode := True
  else if EqualIgnoringAsciiCase(C.Text(0), 'off') then
    TDocument(C.This).IsDesignMode := False;
end;

{ The text as it is seen needs the layout, which is not known in this unit. }
procedure GetInnerText(C: TCall);
begin
  if Assigned(InnerTextOf) then
    C.ReturnText(InnerTextOf(El(C)))
  else
    C.ReturnText(El(C).TextContent);
end;

{ ends of lines become br }
function TextWithBreaks(Document: TDocument; const Text: UnicodeString): TDocumentFragment;
var
  I, Start: LongInt;

  procedure Add(Stop: LongInt);
  begin
    if Stop > Start then
      Result.AppendChild(TText.Create(Document, Copy(Text, Start, Stop - Start)));
  end;

begin
  Result := TDocumentFragment.Create(Document);
  I := 1;
  Start := 1;
  while I <= Length(Text) do
  begin
    if (Text[I] = #10) or (Text[I] = #13) then
    begin
      Add(I);
      if (Text[I] = #13) and (I < Length(Text)) and (Text[I + 1] = #10) then
        Inc(I);
      Result.AppendChild(Document.CreateElement(TQualifiedName(kBrTag)));
      Start := I + 1;
    end;
    Inc(I);
  end;
  Add(Length(Text) + 1);
end;

procedure SetInnerText(C: TCall);
begin
  El(C).ReplaceAll(TextWithBreaks(El(C).GetDocument, C.Text(0)));
end;

{ joins it with the text behind it }
procedure MergeWithNext(T: TText);
var
  Next: TNode;
begin
  Next := T.NextSibling;
  if not (Next is TText) then
    Exit;
  T.SetData(T.Data + TText(Next).Data);
  Next.Remove;
end;

{ Replaces the element itself by text. Texts beside it are joined with the new one. }
procedure SetOuterText(C: TCall);
var
  Parent: TContainerNode;
  Previous, Next: TNode;
  F: TDocumentFragment;
begin
  Parent := El(C).ParentNode;
  if Parent = nil then
  begin
    C.Throw(TDOMExceptionCode.kNoModificationAllowedError, 'The element has no parent.');
    Exit;
  end;
  Previous := El(C).PreviousSibling;
  Next := El(C).NextSibling;
  F := TextWithBreaks(El(C).GetDocument, C.Text(0));
  if F.FirstChild = nil then
    F.AppendChild(TText.Create(El(C).GetDocument, ''));
  Parent.Replace(El(C), F);
  if (Next <> nil) and (Next.PreviousSibling is TText) then
    MergeWithNext(TText(Next.PreviousSibling));
  if Previous is TText then
    MergeWithNext(TText(Previous));
end;

{ The object is made once, and looks at the attributes when it is asked. }
procedure GetDataset(C: TCall);
begin
  if El(C).Parts['dataset'] = nil then
    El(C).Parts['dataset'] := TDOMStringMap.Create(El(C));
  C.Return(El(C).Parts['dataset']);
end;

{ A new value of the attribute also sets what scripts see. But when the page empties the attribute to hide it, that is
  kept elsewhere. }
function NonceOf(E: TElement): TNonce;
begin
  Result := TNonce(E.Parts['nonce']);
  if Result = nil then
  begin
    Result := TNonce.Create;
    E.Parts['nonce'] := Result;
  end;
  if Result.OfAttribute <> Attr(E, kNonceAttr) then
  begin
    Result.OfAttribute := Attr(E, kNonceAttr);
    Result.Value := Result.OfAttribute;
  end;
end;

procedure GetNonce(C: TCall); begin C.ReturnText(NonceOf(El(C)).Value); end;
procedure SetNonce(C: TCall); begin NonceOf(El(C)).Value := C.Text(0); end;

{ --- links --- }

{ Without an address it is not a link. }
function THTMLAnchorElement.HasActivationBehavior: Boolean;
begin
  Result := IsLink;
end;

procedure THTMLAnchorElement.Activate(Event: TEvent);
begin
  if IsLink then
    FollowLink(Self, StripLeadingAndTrailingHTMLSpaces(Attr(Self, kHrefAttr)), Event);
end;

{ tells those who want to know that somebody follows a link }
procedure SendPings(Element: TElement; const Destination: TGURL);
var
  Request: TFetchRequest;
  Answer: TFetched;
  Word_: UnicodeString;
  Url, Page: TGURL;
begin
  if not HasAttr(Element, kPingAttr) or not Destination.SchemeIsHTTPOrHTTPS then
    Exit;
  Page := GURL(Element.GetDocument.Url);
  for Word_ in SplitTokens(Attr(Element, kPingAttr)) do
  begin
    Url := CompleteUrl(Element.GetDocument, Word_);
    if not Url.SchemeIsHTTPOrHTTPS then
      Continue;
    Request := RequestOf(Element, Url);
    Request.Method := 'POST';
    Request.Body := 'PING';
    Request.HasBody := True;
    Request.ReferrerPolicy := 'no-referrer';
    AddHeader(Request.Headers, 'Content-Type', 'text/ping');
    AddHeader(Request.Headers, 'Cache-Control', 'max-age=0');
    AddHeader(Request.Headers, 'Ping-To', Destination.Spec);
    if Page.SchemeIs('http') or (OriginText(Page) = OriginText(Url)) then
      AddHeader(Request.Headers, 'Ping-From', Page.Spec);
    { nobody wants to know what it says }
    Fetch(Request, Answer);
  end;
end;

procedure TSaveTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Frame);
end;

procedure TSaveTask.Run;
var
  Answer: TFetched;
begin
  { it comes back here when all is there }
  if FetchLater(Request, Self) then
    Exit;
  { 204: somebody has taken it already, or there is nothing }
  if Fetch(Request, Answer) and (Answer.Status < 400) and (Answer.Status <> 204) then
    KeepDownload(Frame, Answer, Name);
end;

{ With the middle button, or with Control, somebody wants to keep the page and see the other one later. On a Mac it is
  the key Command. }
function WantsNewTab(Event: TEvent): Boolean;
begin
  Result := (Event <> nil) and Event.IsTrusted and ((Event.Fields.FieldInt('button') = 1) or
    Event.Fields.FieldFlag({$ifdef DARWIN}'metaKey'{$else}'ctrlKey'{$endif}));
end;

{ A target can name another frame or a new window. With the attribute download the answer is saved in a file. }
procedure FollowLink(Element: TElement; const Address: UnicodeString; Event: TEvent);
var
  W: TDOMWindow;
  Frame: TFrame;
  Url: TGURL;
  Task: TSaveTask;
begin
  W := WindowOf(Element);
  if (W = nil) or not W.IsShown then
    Exit;
  Url := CompleteUrl(Element.GetDocument, Address);
  if not Url.IsValid or Url.SchemeIs('mailto') then
    Exit;
  SendPings(Element, Url);
  if HasAttr(Element, kDownloadAttr) then
  begin
    { the page stays as it is, whatever comes }
    if not Assigned(KeepDownload) or (TSandboxFlag.kDownloads in W.Sandbox) then
      Exit;
    Task := TSaveTask.Create;
    Task.Frame := W.Frame;
    Task.Request := RequestOf(Element, Url);
    Task.Name := Attr(Element, kDownloadAttr);
    Task.Request.IsForFile := True;
    Task.Request.FileName := Task.Name;
    PostTask(Task);
    Exit;
  end;
  if WantsNewTab(Event) then
  begin
    Frame := FrameFor(W, '_blank', 'noopener');
    if Frame <> nil then
      Frame.IsInBackground := not Event.Fields.FieldFlag('shiftKey');
  end
  else
    Frame := FrameFor(W, Attr(Element, kTargetAttr), Attr(Element, kRelAttr));
  if Frame <> nil then
    Frame.Navigate(RequestOf(Element, Url), TNavigationKind.kLink, W);
end;

{ The middle button on something within a link. }
procedure ClickInMiddle(Target: TElement; Event: TEvent);
begin
  while (Target <> nil) and not (Target is THTMLAnchorElement) do
    Target := FlatParentElement(Target);
  if Target <> nil then
    THTMLAnchorElement(Target).Activate(Event);
end;

procedure GetHref(C: TCall); begin C.ReturnText(UrlAttribute(El(C), kHrefAttr)); end;
procedure SetHref(C: TCall); begin SetText(El(C), kHrefAttr, C.Text(0)); end;

{ Which part of the address the called member is about. }
function PartOf(C: TCall): TUrlPart;
begin
  case C.Member.Code of
    HTMLHyperlinkElementUtils_origin: Result := TUrlPart.kOrigin;
    HTMLHyperlinkElementUtils_protocol: Result := TUrlPart.kProtocol;
    HTMLHyperlinkElementUtils_username: Result := TUrlPart.kUsername;
    HTMLHyperlinkElementUtils_password: Result := TUrlPart.kPassword;
    HTMLHyperlinkElementUtils_host: Result := TUrlPart.kHost;
    HTMLHyperlinkElementUtils_hostname: Result := TUrlPart.kHostname;
    HTMLHyperlinkElementUtils_port: Result := TUrlPart.kPort;
    HTMLHyperlinkElementUtils_pathname: Result := TUrlPart.kPathname;
    HTMLHyperlinkElementUtils_search: Result := TUrlPart.kSearch;
  else
    Result := TUrlPart.kHash;
  end;
end;

{ False if there is no address or if it makes no sense. }
function LinkUrl(E: TElement; out Url: TGURL): Boolean;
begin
  Url := Default(TGURL);
  Result := HasAttr(E, kHrefAttr);
  if Result then
    Url := CompleteUrl(E.GetDocument, StripLeadingAndTrailingHTMLSpaces(Attr(E, kHrefAttr)));
  Result := Result and Url.IsValid;
end;

{ Without an address protocol is ":", and all others are empty. }
procedure GetLinkPart(C: TCall);
var
  Url: TGURL;
begin
  if LinkUrl(El(C), Url) then
    C.ReturnText(UrlPartText(Url, PartOf(C)))
  else if PartOf(C) = TUrlPart.kProtocol then
    C.ReturnText(':')
  else
    C.ReturnText('');
end;

{ Changes one part and writes the whole address back into the attribute. }
procedure SetLinkPart(C: TCall);
var
  Url, Changed: TGURL;
begin
  if LinkUrl(El(C), Url) and SetUrlPart(Url, PartOf(C), C.Text(0), Changed) then
    SetText(El(C), kHrefAttr, UrlText(Changed));
end;

procedure GetOwnTexts(C: TCall); begin C.ReturnText(El(C).TextContent); end;
procedure SetWholeText(C: TCall); begin El(C).SetTextContent(C.Text(0)); end;
procedure GetTitleText(C: TCall); begin C.ReturnText(El(C).OwnText); end;

{ The words that relList.supports() knows, here for a and form. }
function IsKnownRel(const Token: UnicodeString): Boolean;
begin
  Result := (Token = 'noreferrer') or (Token = 'noopener') or (Token = 'opener');
end;

{ The same for link. }
function IsKnownLinkRel(const Token: UnicodeString): Boolean;
const
  kRels: array[0..14] of UnicodeString = ('stylesheet', 'preload', 'prefetch', 'preconnect', 'dns-prefetch', 'icon',
    'alternate', 'canonical', 'manifest', 'modulepreload', 'apple-touch-icon', 'apple-touch-icon-precomposed', 'next',
    'compression-dictionary', 'expect');
var
  S: UnicodeString;
begin
  for S in kRels do
    if S = Token then
      Exit(True);
  Result := False;
end;

{ And for the attribute sandbox of frames. }
function IsKnownSandbox(const Token: UnicodeString): Boolean;
const
  kTokens: array[0..13] of UnicodeString = ('allow-downloads', 'allow-forms', 'allow-modals', 'allow-orientation-lock',
    'allow-pointer-lock', 'allow-popups', 'allow-popups-to-escape-sandbox', 'allow-presentation', 'allow-same-origin',
    'allow-scripts', 'allow-storage-access-by-user-activation', 'allow-top-navigation',
    'allow-top-navigation-by-user-activation', 'allow-top-navigation-to-custom-protocols');
var
  S: UnicodeString;
begin
  for S in kTokens do
    if S = Token then
      Exit(True);
  Result := False;
end;

function IsKnownBlocking(const Token: UnicodeString): Boolean;
begin
  Result := Token = 'render';
end;

{ relList, sandbox, sizes and blocking: lists of words that change the attribute when they are changed. }
procedure GetTokens(C: TCall);
var
  L: TDOMTokenList;
  Name: UnicodeString;
begin
  Name := UnicodeString(C.Member.Name);
  if Name = 'sandbox' then
  begin
    L := TokenListOf(El(C), kSandboxAttr);
    L.Supported := IsKnownSandbox;
  end
  else if Name = 'blocking' then
  begin
    L := TokenListOf(El(C), kBlockingAttr);
    L.Supported := IsKnownBlocking;
  end
  else if Name = 'sizes' then
    L := TokenListOf(El(C), kSizesAttr)
  else
  begin
    L := TokenListOf(El(C), kRelAttr);
    if El(C).HTMLTag = kLinkTag then
      L.Supported := IsKnownLinkRel
    else
      L.Supported := IsKnownRel;
  end;
  C.Return(L);
end;

{ element.relList = "a b" sets the attribute. }
procedure SetTokens(C: TCall);
begin
  if C.Member.Name = 'sandbox' then
    SetText(El(C), kSandboxAttr, C.Text(0))
  else if C.Member.Name = 'blocking' then
    SetText(El(C), kBlockingAttr, C.Text(0))
  else if C.Member.Name = 'sizes' then
    SetText(El(C), kSizesAttr, C.Text(0))
  else
    SetText(El(C), kRelAttr, C.Text(0));
end;

{ of the address before base has its say }
procedure GetBaseHref(C: TCall);
var
  Url: TGURL;
  Document: TDocument;
begin
  Document := El(C).GetDocument;
  if not HasAttr(El(C), kHrefAttr) then
  begin
    C.ReturnText(Document.Url);
    Exit;
  end;
  Url := GURL(Document.Url).Resolve(SV(StripLeadingAndTrailingHTMLSpaces(Attr(El(C), kHrefAttr))));
  if Url.IsValid then
    C.ReturnText(UrlText(Url))
  else
    C.ReturnText(Attr(El(C), kHrefAttr));
end;

{ addresses that are reflected, but whose attribute has another name or a base of its own }
procedure GetUrlOf(C: TCall);
begin
  if C.Member.Name = 'data' then
    C.ReturnText(UrlAttribute(El(C), kDataAttr))
  else if C.Member.Name = 'codeBase' then
    C.ReturnText(UrlAttribute(El(C), kCodebaseAttr))
  else
    C.ReturnText(UrlAttribute(El(C), kSrcAttr));
end;

procedure SetUrlOf(C: TCall);
begin
  if C.Member.Name = 'data' then
    SetText(El(C), kDataAttr, C.Text(0))
  else if C.Member.Name = 'codeBase' then
    SetText(El(C), kCodebaseAttr, C.Text(0))
  else
    SetText(El(C), kSrcAttr, C.Text(0));
end;

procedure GetType_(C: TCall); begin C.ReturnText(Attr(El(C), kTypeAttr)); end;
procedure SetType_(C: TCall); begin SetText(El(C), kTypeAttr, C.Text(0)); end;

function IsArea(List: TLiveList; Node: TNode): Boolean;
begin
  Result := TElement(Node).HTMLTag = kAreaTag;
end;

{ The areas of a map. }
procedure GetAreas(C: TCall);
begin
  C.Return(LiveListOf(El(C), 'areas', iHTMLCollection, IsArea));
end;

procedure GetTemplateContent(C: TCall); begin C.Return(THTMLTemplateElement(C.This).Content); end;

procedure GetListStart(C: TCall); begin C.ReturnInt(IntAttribute(El(C), kStartAttr, 1)); end;
procedure SetListStart(C: TCall); begin SetInt(El(C), kStartAttr, C.Int(0)); end;

{ --- marquee --- }

{ The numbers are those that Internet Explorer had. }
procedure GetMarquee(C: TCall);
begin
  case C.Member.Code of
    HTMLMarqueeElement_scrollAmount: C.ReturnInt(UnsignedAttribute(El(C), kScrollamountAttr, 6));
    HTMLMarqueeElement_scrollDelay: C.ReturnInt(UnsignedAttribute(El(C), kScrolldelayAttr, 85));
  else
    if IntAttribute(El(C), kLoopAttr, -1) > 0 then
      C.ReturnInt(IntAttribute(El(C), kLoopAttr, -1))
    else
      C.ReturnInt(-1);
  end;
end;

procedure SetMarquee(C: TCall);
begin
  case C.Member.Code of
    HTMLMarqueeElement_scrollAmount: SetUnsigned(El(C), kScrollamountAttr, C.Int(0), 6);
    HTMLMarqueeElement_scrollDelay: SetUnsigned(El(C), kScrolldelayAttr, C.Int(0), 85);
  else
    if (C.Int(0) <= 0) and (C.Int(0) <> -1) then
      C.Throw(TDOMExceptionCode.kIndexSizeError, 'The provided value (' + UnicodeString(IntToStr(C.Int(0))) +
        ') is neither positive nor -1.')
    else
      SetInt(El(C), kLoopAttr, C.Int(0));
  end;
end;

{ start() and stop() of a marquee, which does not move here. }
procedure Nothing(C: TCall); begin end;

{ --- tables --- }

{ The first child with this tag, or nil. }
function ChildWith(Parent: TNode; Tag: THTMLTag): TElement;
var
  N: TNode;
begin
  N := Parent.FirstChild;
  while N <> nil do
  begin
    if (N is TElement) and (TElement(N).HTMLTag = Tag) then
      Exit(TElement(N));
    N := N.NextSibling;
  end;
  Result := nil;
end;

{ caption, tHead and tFoot have the same methods, so the part is taken from the name of the method. }
function TagOfMember(C: TCall): THTMLTag;
var
  S: AnsiString;
begin
  S := LowerCase(C.Member.Name);
  if Pos('caption', S) > 0 then
    Result := kCaptionTag
  else if Pos('head', S) > 0 then
    Result := kTheadTag
  else
    Result := kTfootTag;
end;

{ where a thead goes: behind captions and columns }
function PlaceOfHead(Table: TElement): TNode;
begin
  Result := Table.FirstChild;
  while (Result <> nil) and (not (Result is TElement) or
    (TElement(Result).HTMLTag in [kCaptionTag, kColgroupTag])) do
    Result := Result.NextSibling;
end;

{ Puts a caption, head or foot in its place: the caption first, the foot last. }
procedure PutPart(C: TCall; Table: TElement; Tag: THTMLTag; New: TElement);
var
  Error: TInsertionError;
  Before: TNode;
begin
  case Tag of
    kCaptionTag: Before := Table.FirstChild;
    kTheadTag: Before := PlaceOfHead(Table);
  else
    Before := nil;
  end;
  if not Table.CheckInsertion(New, Before, nil, Error) then
    C.Throw(Error.Code, Error.Message)
  else
    Table.Insert(New, Before);
end;

procedure DeletePart(Table: TElement; Tag: THTMLTag);
var
  E: TElement;
begin
  E := ChildWith(Table, Tag);
  if E <> nil then
    Table.RemoveTold(E);
end;

procedure GetTablePart(C: TCall); begin C.Return(ChildWith(El(C), TagOfMember(C))); end;

{ The old part goes, and the new one comes. An element of another kind is an error. }
procedure SetTablePart(C: TCall);
var
  Tag: THTMLTag;
begin
  Tag := TagOfMember(C);
  if not C.IsNull(0) and (TElement(C.Obj(0)).HTMLTag <> Tag) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'Not a ' + UnicodeString(TQualifiedName(Tag).LocalName) +
      ' element.');
    Exit;
  end;
  DeletePart(El(C), Tag);
  if not C.IsNull(0) then
    PutPart(C, El(C), Tag, TElement(C.Obj(0)));
end;

{ Gives the part that is there already, if there is one. }
procedure CreateTablePart(C: TCall);
var
  Tag: THTMLTag;
begin
  Tag := TagOfMember(C);
  if ChildWith(El(C), Tag) = nil then
    PutPart(C, El(C), Tag, El(C).GetDocument.CreateElement(TQualifiedName(Tag)));
  C.Return(ChildWith(El(C), Tag));
end;

procedure DeleteTablePart(C: TCall); begin DeletePart(El(C), TagOfMember(C)); end;

function LastBody(Table: TElement): TElement;
var
  N: TNode;
begin
  N := Table.LastChild;
  while (N <> nil) and not ((N is TElement) and (TElement(N).HTMLTag = kTbodyTag)) do
    N := N.PreviousSibling;
  Result := TElement(N);
end;

{ A new tbody behind the last one. }
procedure CreateBody(C: TCall);
var
  E, Last: TElement;
  Before: TNode;
begin
  Last := LastBody(El(C));
  Before := nil;
  if Last <> nil then
    Before := Last.NextSibling;
  E := El(C).GetDocument.CreateElement(TQualifiedName(kTbodyTag));
  El(C).Insert(E, Before);
  C.Return(E);
end;

{ Rows that stand directly in the table count as part of the bodies. }
procedure AddRowsIn(Parent: TNode; var Nodes: TNodes; Section: THTMLTag);
var
  N, Row: TNode;

  procedure Add(Node: TNode);
  begin
    Insert(Node, Nodes, Length(Nodes));
  end;

begin
  N := Parent.FirstChild;
  while N <> nil do
  begin
    if N is TElement then
      if (TElement(N).HTMLTag = kTrTag) and (Section = kTbodyTag) then
        Add(N)
      else if TElement(N).HTMLTag = Section then
      begin
        Row := N.FirstChild;
        while Row <> nil do
        begin
          if (Row is TElement) and (TElement(Row).HTMLTag = kTrTag) then
            Add(Row);
          Row := Row.NextSibling;
        end;
      end;
    N := N.NextSibling;
  end;
end;

{ rows of a table: first those of the head, then those of the bodies, then those of the foot, wherever these stand. }
procedure CollectRows(List: TLiveList; var Nodes: TNodes);
begin
  AddRowsIn(List.Root, Nodes, kTheadTag);
  AddRowsIn(List.Root, Nodes, kTbodyTag);
  AddRowsIn(List.Root, Nodes, kTfootTag);
end;

function IsRow(List: TLiveList; Node: TNode): Boolean;
begin
  Result := (Node is TElement) and (TElement(Node).HTMLTag = kTrTag);
end;

function IsBody(List: TLiveList; Node: TNode): Boolean;
begin
  Result := (Node is TElement) and (TElement(Node).HTMLTag = kTbodyTag);
end;

function IsCell(List: TLiveList; Node: TNode): Boolean;
begin
  Result := (Node is TElement) and (TElement(Node).HTMLTag in [kTdTag, kThTag]);
end;

{ A list that is always up to date. }
function RowsOf(E: TElement): TLiveList;
begin
  Result := LiveListOf(E, 'rows', iHTMLCollection, IsRow, True);
  if E.HTMLTag = kTableTag then
    Result.Collector := CollectRows;
end;

function CellsOf(Row: TElement): TLiveList;
begin
  Result := LiveListOf(Row, 'cells', iHTMLCollection, IsCell, True);
end;

procedure GetRows(C: TCall); begin C.Return(RowsOf(El(C))); end;
procedure GetBodies(C: TCall); begin C.Return(LiveListOf(El(C), 'tBodies', iHTMLCollection, IsBody, True)); end;
procedure GetCells(C: TCall); begin C.Return(CellsOf(El(C))); end;

{ Throws if the index is not in the range. }
function FitsIn(C: TCall; Lowest, Highest: LongInt): Boolean;
begin
  Result := (C.Int(0) >= Lowest) and (C.Int(0) <= Highest);
  if not Result then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The index provided (' + UnicodeString(IntToStr(C.Int(0))) +
      ') is outside the range [' + UnicodeString(IntToStr(Lowest)) + ', ' + UnicodeString(IntToStr(Highest)) + '].');
end;

{ insertRow of a table: into the part where its neighbour is }
procedure InsertRow(C: TCall);
var
  L: TLiveList;
  Row, Body: TElement;
  Index: LongInt;
  D: TDocument;
begin
  L := RowsOf(El(C));
  if not FitsIn(C, -1, L.Count) then
    Exit;
  Index := C.Int(0);
  D := El(C).GetDocument;
  Row := D.CreateElement(TQualifiedName(kTrTag));
  if L.Count = 0 then
    if El(C).HTMLTag = kTableTag then
    begin
      Body := LastBody(El(C));
      if Body <> nil then
        Body.Insert(Row, nil)
      else
      begin
        Body := D.CreateElement(TQualifiedName(kTbodyTag));
        Body.AppendChild(Row);
        El(C).Insert(Body, nil);
      end;
    end
    else
      El(C).Insert(Row, nil)
  else if (Index = -1) or (Index = L.Count) then
    if El(C).HTMLTag = kTableTag then
      L[L.Count - 1].ParentNode.Insert(Row, nil)
    else
      El(C).Insert(Row, nil)
  else
    L[Index].ParentNode.Insert(Row, L[Index]);
  C.Return(Row);
end;

{ -1 means the last one. With an empty list that does nothing. }
procedure DeleteFrom(C: TCall; L: TLiveList);
var
  Index: LongInt;
begin
  if not FitsIn(C, -1, L.Count - 1) then
    Exit;
  Index := C.Int(0);
  if Index = -1 then
    Index := L.Count - 1;
  if Index >= 0 then
    L[Index].ParentNode.RemoveTold(L[Index]);
end;

procedure DeleteRow(C: TCall); begin DeleteFrom(C, RowsOf(El(C))); end;
procedure DeleteCell(C: TCall); begin DeleteFrom(C, CellsOf(El(C))); end;

{ -1 or the number of cells means the end. }
procedure InsertCell(C: TCall);
var
  L: TLiveList;
  Cell: TElement;
  Before: TNode;
begin
  L := CellsOf(El(C));
  if not FitsIn(C, -1, L.Count) then
    Exit;
  Cell := El(C).GetDocument.CreateElement(TQualifiedName(kTdTag));
  Before := nil;
  if (C.Int(0) >= 0) and (C.Int(0) < L.Count) then
    Before := L[C.Int(0)];
  El(C).Insert(Cell, Before);
  C.Return(Cell);
end;

function IndexIn(L: TLiveList; Node: TNode): LongInt;
begin
  for Result := 0 to L.Count - 1 do
    if L[Result] = Node then
      Exit;
  Result := -1;
end;

{ rowIndex counts within the table, sectionRowIndex within the part of it. }
procedure GetRowIndex(C: TCall);
var
  P: TElement;
begin
  C.ReturnInt(-1);
  P := El(C).ParentElement;
  if P = nil then
    Exit;
  if (C.Member.Code = HTMLTableRowElement_rowIndex) and (P.HTMLTag in [kTheadTag, kTbodyTag, kTfootTag]) then
    P := P.ParentElement;
  if P = nil then
    Exit;
  if (P.HTMLTag = kTableTag) or (C.Member.Code <> HTMLTableRowElement_rowIndex) and
    (P.HTMLTag in [kTheadTag, kTbodyTag, kTfootTag]) then
    C.ReturnInt(IndexIn(RowsOf(P), El(C)));
end;

procedure GetCellIndex(C: TCall);
begin
  if (El(C).ParentElement <> nil) and (El(C).ParentElement.HTMLTag = kTrTag) then
    C.ReturnInt(IndexIn(CellsOf(El(C).ParentElement), El(C)))
  else
    C.ReturnInt(-1);
end;

{ colSpan, rowSpan and span, which have a lowest and a highest value. }
procedure GetSpan(C: TCall);
var
  N, Lowest, Highest: LongInt;
  Name: THTMLAttr;
  S: UnicodeString;
begin
  Lowest := 1;
  Highest := 1000;
  Name := kColspanAttr;
  if C.Member.Code = HTMLTableColElement_span then
    Name := kSpanAttr
  else if C.Member.Code = HTMLTableCellElement_rowSpan then
  begin
    Name := kRowspanAttr;
    Lowest := 0;
    Highest := 65534;
  end;
  { numbers that do not fit are the highest there may be }
  S := StripLeadingAndTrailingHTMLSpaces(Attr(El(C), Name));
  if (S <> '') and (S[1] = '+') then
    Delete(S, 1, 1);
  N := 0;
  while (N < Length(S)) and (S[N + 1] in ['0'..'9']) do
    Inc(N);
  if N = 0 then
    C.ReturnInt(1)
  else if StrToInt64Def(AnsiString(Copy(S, 1, Min(N, 18))), 0) > Highest then
    C.ReturnInt(Highest)
  else if (StrToInt64Def(AnsiString(Copy(S, 1, Min(N, 18))), 0) < Lowest) then
    C.ReturnInt(1)
  else
    C.ReturnInt(StrToInt64Def(AnsiString(Copy(S, 1, Min(N, 18))), 0));
end;

procedure SetSpan(C: TCall);
begin
  if C.Member.Code = HTMLTableColElement_span then
    SetUnsigned(El(C), kSpanAttr, C.Int(0), 1)
  else if C.Member.Code = HTMLTableCellElement_rowSpan then
    SetUnsigned(El(C), kRowspanAttr, C.Int(0), 1)
  else
    SetUnsigned(El(C), kColspanAttr, C.Int(0), 1);
end;

procedure RegisterHTMLMethods;
const
  kShown: array[0..5] of LongInt = (iHTMLHeadElement, iHTMLPictureElement, iHTMLSelectedContentElement,
    iHTMLSpanElement, iHTMLUnknownElement, iCDATASection);
  kUrlParts: array[0..8] of LongInt = (HTMLHyperlinkElementUtils_protocol, HTMLHyperlinkElementUtils_username,
    HTMLHyperlinkElementUtils_password, HTMLHyperlinkElementUtils_host, HTMLHyperlinkElementUtils_hostname,
    HTMLHyperlinkElementUtils_port, HTMLHyperlinkElementUtils_pathname, HTMLHyperlinkElementUtils_search,
    HTMLHyperlinkElementUtils_hash);
var
  I: LongInt;
begin
  MiddleClicked := ClickInMiddle;
  HTMLElementClasses[kATag] := THTMLAnchorElement;
  HTMLElementClasses[kAreaTag] := THTMLAnchorElement;
  for I in kShown do
    ShowInterface(I);
  for I in kSVGInterfaces do
    ShowInterface(I);

  Attribute(HTMLElement_translate, GetTranslate, SetTranslate);
  Attribute(HTMLElement_dir, GetDir, SetDir);
  Attribute(HTMLElement_hidden, GetHidden, SetHidden);
  Attribute(HTMLElement_draggable, GetDraggable, SetDraggable);
  Attribute(HTMLElement_spellcheck, GetSpellcheck, SetSpellcheck);
  Attribute(HTMLElement_writingSuggestions, GetWritingSuggestions, SetWritingSuggestions);
  Attribute(HTMLElement_autocapitalize, GetAutocapitalize, SetAutocapitalize);
  Attribute(HTMLElement_contentEditable, GetContentEditable, SetContentEditable);
  Getter(HTMLElement_isContentEditable, GetIsContentEditable);
  Attribute(Document_designMode, GetDesignMode, SetDesignMode);
  Attribute(HTMLElement_innerText, GetInnerText, SetInnerText);
  Attribute(HTMLElement_outerText, GetInnerText, SetOuterText);
  Getter(HTMLOrSVGOrMathMLElement_dataset, GetDataset);
  Attribute(HTMLOrSVGOrMathMLElement_nonce, GetNonce, SetNonce);

  Attribute(HTMLHyperlinkElementUtils_href, GetHref, SetHref);
  Getter(HTMLHyperlinkElementUtils_origin, GetLinkPart);
  for I in kUrlParts do
    Attribute(I, GetLinkPart, SetLinkPart);
  Attribute(HTMLAnchorElement_text, GetOwnTexts, SetWholeText);
  Attribute(HTMLAnchorElement_relList, GetTokens, SetTokens);
  Attribute(HTMLAreaElement_relList, GetTokens, SetTokens);
  Attribute(HTMLLinkElement_relList, GetTokens, SetTokens);
  Attribute(HTMLLinkElement_sizes, GetTokens, SetTokens);
  Attribute(HTMLLinkElement_blocking, GetTokens, SetTokens);
  Attribute(HTMLStyleElement_blocking, GetTokens, SetTokens);
  Attribute(HTMLScriptElement_blocking, GetTokens, SetTokens);
  Attribute(HTMLIFrameElement_sandbox, GetTokens, SetTokens);
  Attribute(HTMLTitleElement_text, GetTitleText, SetWholeText);
  Attribute(HTMLBaseElement_href, GetBaseHref, SetHref);
  Attribute(HTMLEmbedElement_src, GetUrlOf, SetUrlOf);
  Attribute(HTMLObjectElement_data, GetUrlOf, SetUrlOf);
  Attribute(HTMLObjectElement_codeBase, GetUrlOf, SetUrlOf);
  Attribute(HTMLSourceElement_type, GetType_, SetType_);
  Getter(HTMLMapElement_areas, GetAreas);
  Getter(HTMLTemplateElement_content, GetTemplateContent);
  Attribute(HTMLOListElement_start, GetListStart, SetListStart);
  Attribute(HTMLMarqueeElement_loop, GetMarquee, SetMarquee);
  Attribute(HTMLMarqueeElement_scrollAmount, GetMarquee, SetMarquee);
  Attribute(HTMLMarqueeElement_scrollDelay, GetMarquee, SetMarquee);
  Method(HTMLMarqueeElement_start, Nothing);
  Method(HTMLMarqueeElement_stop, Nothing);

  Attribute(HTMLTableElement_caption, GetTablePart, SetTablePart);
  Attribute(HTMLTableElement_tHead, GetTablePart, SetTablePart);
  Attribute(HTMLTableElement_tFoot, GetTablePart, SetTablePart);
  Method(HTMLTableElement_createCaption, CreateTablePart);
  Method(HTMLTableElement_createTHead, CreateTablePart);
  Method(HTMLTableElement_createTFoot, CreateTablePart);
  Method(HTMLTableElement_deleteCaption, DeleteTablePart);
  Method(HTMLTableElement_deleteTHead, DeleteTablePart);
  Method(HTMLTableElement_deleteTFoot, DeleteTablePart);
  Method(HTMLTableElement_createTBody, CreateBody);
  Getter(HTMLTableElement_tBodies, GetBodies);
  Getter(HTMLTableElement_rows, GetRows);
  Getter(HTMLTableSectionElement_rows, GetRows);
  Method(HTMLTableElement_insertRow, InsertRow);
  Method(HTMLTableSectionElement_insertRow, InsertRow);
  Method(HTMLTableElement_deleteRow, DeleteRow);
  Method(HTMLTableSectionElement_deleteRow, DeleteRow);
  Getter(HTMLTableRowElement_cells, GetCells);
  Getter(HTMLTableRowElement_rowIndex, GetRowIndex);
  Getter(HTMLTableRowElement_sectionRowIndex, GetRowIndex);
  Method(HTMLTableRowElement_insertCell, InsertCell);
  Method(HTMLTableRowElement_deleteCell, DeleteCell);
  Getter(HTMLTableCellElement_cellIndex, GetCellIndex);
  Attribute(HTMLTableCellElement_colSpan, GetSpan, SetSpan);
  Attribute(HTMLTableCellElement_rowSpan, GetSpan, SetSpan);
  Attribute(HTMLTableColElement_span, GetSpan, SetSpan);
end;

end.
