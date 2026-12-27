{ blink.form_data - what a form sends: the names and values of its controls, how they are written, and where they go.
  After Chromium 150's core/html/forms/: form_data.*, form_data_event.*, html_form_element.*, form_submission.*,
  submit_event.* and platform/network/form_data_encoder.*, and the HTML standard. Copyright (C) 1999 Lars Knoll, 1999
  Antti Koivisto, 2001 Dirk Mueller, 2004-2010 Apple Inc., 2006 Alexey Proskuryakov, 2010 Google Inc. Pascal version
  copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here: all is sent as UTF-8. }
unit blink.form_data;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom, blink.blob, v8.objects, blink.local_frame;

type
  { A name with a text or a file. The same name may be there many times. }
  TFormEntry = record
    Name, Value: UnicodeString;
    { nil if it is a text }
    File_: TFile;
  end;

  { What new FormData() gives, and also what a form collects before it is sent. }
  TFormData = class(TScriptWrappable)
  public
    Entries: array of TFormEntry;
    { what a server gets it in; '' is UTF-8 }
    Charset: RawByteString;
    function Bytes(const S: UnicodeString): RawByteString;
    function Quoted(const S: UnicodeString): RawByteString;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure Append(const Name, Value: UnicodeString);
    procedure AppendFile(const Name: UnicodeString; Value: TFile);
    { with & and = between, and with the ends of lines that a server wants }
    function Encoded: RawByteString;
    function Multipart(out Boundary: RawByteString): RawByteString;
    function Plain: RawByteString;
  end;

  { The element form itself. The three flags keep a script that is called in the middle of one of these from starting it
    again. }
  THTMLFormElement = class(THTMLElement)
  public
    { it is just being asked for its entries; it fires submit; it is reset }
    IsCollecting, IsFiring, IsResetting: Boolean;
  end;

var
  { what a custom element adds. False if it is none }
  AddCustomEntries: function(Element: TElement; Data: TFormData): Boolean;
  { of the element dialog around a form }
  CloseDialogOf: procedure(Form: TElement; HasAnswer: Boolean; const Answer: UnicodeString);
  { of those that are not filled in right: tells them, and whoever looks at the page. False if there are such }
  CheckControls: function(Form: TElement): Boolean;

{ all that belong to it, in the order of the document }
function ControlsOf(Form: TElement): TNodes;
{ one of those that form.elements has, but for images }
function IsListed(Element: TElement): Boolean;
{ nil if somebody does so already }
function CollectEntries(Form, Submitter: TElement): TFormData;
{ IsAsked: by a button or requestSubmit, so that it is checked and the event submit is fired }
procedure Submit(Form, Submitter: TElement; IsAsked: Boolean);
{ where the answer to a form or a link goes; a new page if there is none of this name, or nil if that may not be }
function FrameFor(W: TDOMWindow; Target: UnicodeString; const Rel: UnicodeString): TFrame;
{ one of the three ways to send it }
function EncodingOf(const S: UnicodeString): UnicodeString;
{ get, post or dialog }
function MethodOf(const S: UnicodeString): UnicodeString;
procedure RegisterFormData;

implementation

uses
  SysUtils, url.gurl, blink.text_encoding, blink.html_parser_idioms, blink.atomic_string, blink.qualified_name,
  blink.html_elements, blink.string_functions,
  blink.event, blink.fetcher, blink.form_state, blink.idl, blink.dom_url, blink.reflection,
  blink.element_language, blink.text_direction, v8.js_objects, v8.roots;

{ --- TFormData --- }

procedure TFormData.Trace(Visitor: TVisitor);
var
  E: TFormEntry;
begin
  inherited Trace(Visitor);
  for E in Entries do
    Visitor.Trace(E.File_);
end;

function TFormData.IdlInterface: LongInt;
begin
  Result := iFormData;
end;

{ At the end, also if the name is there already. }
procedure TFormData.Append(const Name, Value: UnicodeString);
begin
  SetLength(Entries, Length(Entries) + 1);
  Entries[High(Entries)].Name := Name;
  Entries[High(Entries)].Value := Value;
  Entries[High(Entries)].File_ := nil;
end;

{ The text of the entry stays empty. }
procedure TFormData.AppendFile(const Name: UnicodeString; Value: TFile);
begin
  Append(Name, '');
  Entries[High(Entries)].File_ := Value;
end;

{ Each end of a line becomes CR LF, however it was written. }
function WithLineEnds(const S: UnicodeString): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = #13) or (S[I] = #10) then
    begin
      if (S[I] = #13) and (I < Length(S)) and (S[I + 1] = #10) then
        Inc(I);
      Result := Result + #13#10;
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

{ Of a file, where only texts can be sent: its name. }
function TextOfEntry(const E: TFormEntry): UnicodeString;
begin
  if E.File_ <> nil then
    Result := E.File_.Name
  else
    Result := E.Value;
end;

{ name=value&name=value with percent signs, as in an address. }
function TFormData.Encoded: RawByteString;
var
  Items: TNameValues;
  I: LongInt;
begin
  SetLength(Items, Length(Entries));
  for I := 0 to High(Entries) do
  begin
    Items[I].Name := WithLineEnds(Entries[I].Name);
    Items[I].Value := WithLineEnds(TextOfEntry(Entries[I]));
  end;
  Result := FormText(Items, Charset);
end;

{ In the encoding that the form is sent in. }
function TFormData.Bytes(const S: UnicodeString): RawByteString;
begin
  Result := TTextEncoding.Create(Charset).Encode(S);
end;

{ For the header of a part: only these three characters are written in another way, as the standard wants it. }
function TFormData.Quoted(const S: UnicodeString): RawByteString;
begin
  Result := StringReplace(StringReplace(StringReplace(Bytes(S), #10, '%0A', [rfReplaceAll]), #13, '%0D',
    [rfReplaceAll]), '"', '%22', [rfReplaceAll]);
end;

{ Each entry is a part with a header of its own, and between them is a line that is in none of them. Files are sent as
  they are. }
function TFormData.Multipart(out Boundary: RawByteString): RawByteString;
const
  kLetters: RawByteString = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789AB';
var
  E: TFormEntry;
  I: LongInt;
  Kind: RawByteString;
begin
  { Some servers look for this word, so it has stayed since WebKit. }
  Boundary := '----WebKitFormBoundary';
  for I := 1 to 16 do
    Boundary := Boundary + kLetters[Random(64) + 1];
  Result := '';
  for E in Entries do
  begin
    Result := Result + '--' + Boundary + #13#10'Content-Disposition: form-data; name="' +
      Quoted(WithLineEnds(E.Name)) + '"';
    { A file also has a name and a type. }
    if E.File_ <> nil then
    begin
      Kind := Bytes(E.File_.MimeType);
      if Kind = '' then
        Kind := 'application/octet-stream';
      Result := Result + '; filename="' + Quoted(E.File_.Name) + '"'#13#10'Content-Type: ' + Kind + #13#10#13#10 +
        E.File_.Data;
    end
    else
      Result := Result + #13#10#13#10 + Bytes(WithLineEnds(E.Value));
    Result := Result + #13#10;
  end;
  Result := Result + '--' + Boundary + '--'#13#10;
end;

{ A line for each. No server could read this safely, but it is for the eye. }
function TFormData.Plain: RawByteString;
var
  E: TFormEntry;
begin
  Result := '';
  for E in Entries do
    Result := Result + Bytes(WithLineEnds(E.Name) + '=' + WithLineEnds(TextOfEntry(E))) + #13#10;
end;

{ --- the controls --- }

{ One of those that form.elements has, but for images. }
function IsListed(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag in [kButtonTag, kFieldsetTag, kInputTag, kObjectTag, kOutputTag, kSelectTag,
    kTextareaTag]) or (Assigned(IsCustomControl) and IsCustomControl(Element));
end;

{ All of the tree is looked at, as the attribute form can name one from anywhere. }
function ControlsOf(Form: TElement): TNodes;
var
  Root: TNode;
  E: TElement;
  Count: LongInt;
begin
  Result := nil;
  Count := 0;
  Root := Form.TreeRoot;
  E := NextElement(Root, Root);
  while E <> nil do
  begin
    if IsListed(E) and (FormOwner(E) = Form) then
    begin
      if Count = Length(Result) then
        SetLength(Result, 2 * Count + 8);
      Result[Count] := E;
      Inc(Count);
    end;
    E := NextElement(E, Root);
  end;
  SetLength(Result, Count);
end;

{ The first in accept-charset that there is, or that of the page. One that has two bytes for each letter cannot be used
  in an address, so there it is UTF-8. }
function CharsetOf(Form: TElement): RawByteString;
var
  Rest: UnicodeString;
  I: LongInt;
  Encoding: TTextEncoding;
begin
  Rest := Form.GetAttribute(TQualifiedName(kAcceptCharsetAttr)).Text + ' ';
  while Rest <> '' do
  begin
    I := 1;
    while not IsHTMLSpace(Rest[I]) do
      Inc(I);
    Encoding := TTextEncoding.Create(UTF8Encode(Copy(Rest, 1, I - 1)));
    if (I > 1) and Encoding.IsValid then
      Exit(Encoding.ClosestByteBasedEquivalent.Name);
    Delete(Rest, 1, I);
  end;
  Result := TTextEncoding.Create(UTF8Encode(Form.GetDocument.CharacterSet)).ClosestByteBasedEquivalent.Name;
end;

{ Constructs the entry list, as the standard calls it: goes through all controls and puts down what each of them adds. }
function CollectEntries(Form, Submitter: TElement): TFormData;
var
  Node: TNode;
  E, Option: TElement;
  Name: UnicodeString;
  Input: THTMLInputElement;
  F: TFile;
  Event: TEvent;

  { also that of a submitter that is asked by a script }
  { Where on a picture somebody has clicked, which is not known here. }
  procedure AddClick(const Prefix: UnicodeString);
  begin
    if Prefix = '' then
      Exit;
    Result.Append(Prefix + 'x', '0');
    Result.Append(Prefix + 'y', '0');
  end;

begin
  { The event at the end may ask for it once more. }
  if THTMLFormElement(Form).IsCollecting then
    Exit(nil);
  THTMLFormElement(Form).IsCollecting := True;
  Result := TFormData.Create;
  Result.Charset := CharsetOf(Form);
  for Node in ControlsOf(Form) do
  begin
    E := TElement(Node);
    { What is disabled, or only a proposal in a datalist, is not sent. }
    if (E.HTMLTag in [kFieldsetTag, kObjectTag, kOutputTag]) or IsActuallyDisabled(E) then
      Continue;
    Option := E.ParentElement;
    while (Option <> nil) and (Option.HTMLTag <> kDatalistTag) do
      Option := Option.ParentElement;
    if Option <> nil then
      Continue;
    { A custom element says itself what it adds. }
    if Assigned(AddCustomEntries) and AddCustomEntries(E, Result) then
      Continue;
    Name := E.GetAttribute(TQualifiedName(kNameAttr));
    if E.HTMLTag = kInputTag then
    begin
      Input := THTMLInputElement(E);
      case Input.Kind of
        { Buttons only if it was this one, and boxes only if they are checked. }
        kSubmit, kReset, kButton:
          if E <> Submitter then
            Continue;
        kCheckbox, kRadio:
          if not Input.IsChecked then
            Continue;
        kImage:
        begin
          if E <> Submitter then
            Continue;
          if Name = '' then
          begin
            Result.Append('x', '0');
            Result.Append('y', '0');
          end
          else
            AddClick(Name + '.');
          Continue;
        end;
      end;
      if Name = '' then
        Continue;
      { Without a file, an empty one is sent, so that the server knows that there is such a field. }
      if Input.Kind = kFile then
      begin
        if (Input.Files = nil) or (Length(TFileList(Input.Files).Files) = 0) then
          Result.AppendFile(Name, TFile.Create('', '', 'application/octet-stream', CurrentTimeMs))
        else
          for F in TFileList(Input.Files).Files do
            Result.AppendFile(Name, F);
        Continue;
      end;
      { A hidden field with this name tells the server in what encoding the form is. }
      if (Input.Kind = kHidden) and EqualIgnoringAsciiCase(Name, '_charset_') then
        Result.Append(Name, UnicodeString(Result.Charset))
      else
        Result.Append(Name, Input.Value);
    end
    else if E.HTMLTag = kButtonTag then
    begin
      if (E = Submitter) and (Name <> '') then
        Result.Append(Name, E.GetAttribute(TQualifiedName(kValueAttr)));
      Continue;
    end
    else if Name = '' then
      Continue
    { An entry for each option that is selected. }
    else if E.HTMLTag = kSelectTag then
    begin
      Option := NextOption(E, E);
      while Option <> nil do
      begin
        if IsSelected(Option) and not IsDisabled(Option) then
          Result.Append(Name, OptionValue(Option));
        Option := NextOption(Option, E);
      end;
      Continue;
    end
    else
      Result.Append(Name, ControlValue(E));
    { The attribute dirname sends along in which direction the text was written. }
    if (E is TTextControl) and ((E.HTMLTag = kTextareaTag) or (GetInputType(E) in [kText, kSearch, kTel, kUrl, kEmail,
      kHidden, kPassword, kSubmit])) then
    begin
      Name := E.GetAttribute(TQualifiedName(kDirnameAttr));
      if Name <> '' then
        if DirectionalityOf(E) = TTextDirection.kRtl then
          Result.Append(Name, 'rtl')
        else
          Result.Append(Name, 'ltr');
    end;
  end;
  { Scripts may change the list before it is sent. }
  Event := TEvent.CreateOf(iFormDataEvent, 'formdata', True);
  Event.IsTrusted := True;
  Event.Fields.PutObj('formData', Result);
  Form.DispatchEvent(Event);
  THTMLFormElement(Form).IsCollecting := False;
end;

{ --- submission --- }

{ One of the three ways to send it. Any other word means the usual one. }
function EncodingOf(const S: UnicodeString): UnicodeString;
begin
  if EqualIgnoringAsciiCase(S, 'multipart/form-data') then
    Result := 'multipart/form-data'
  else if EqualIgnoringAsciiCase(S, 'text/plain') then
    Result := 'text/plain'
  else
    Result := 'application/x-www-form-urlencoded';
end;

{ get, post or dialog. Any other word means get. }
function MethodOf(const S: UnicodeString): UnicodeString;
begin
  if EqualIgnoringAsciiCase(S, 'post') then
    Result := 'post'
  else if EqualIgnoringAsciiCase(S, 'dialog') then
    Result := 'dialog'
  else
    Result := 'get';
end;

{ Where the answer to a form or a link goes; a new page if there is none of this name, or nil if that may not be. }
function FrameFor(W: TDOMWindow; Target: UnicodeString; const Rel: UnicodeString): TFrame;
var
  Rel_: UnicodeString;
begin
  { The element base can say where all links of a page go. }
  if (Target = '') and (W.Document.FirstBase <> nil) then
    Target := W.Document.FirstBase.GetAttribute(TQualifiedName(kTargetAttr));
  Result := W.Frame.FindByName(Target);
  if Result <> nil then
    Exit;
  { A frame in a sandbox may not open new pages. }
  if TSandboxFlag.kPopups in W.Sandbox then
    Exit(nil);
  Rel_ := ' ' + LowerCase(Rel) + ' ';
  { A page in a new tab does not know who has opened it, unless the link says so. }
  if EqualIgnoringAsciiCase(Target, '_blank') and (Pos(' opener ', Rel_) = 0) then
    Rel_ := ' noopener ';
  if (Target <> '') and (Target[1] = '_') then
    Target := '';
  Result := NewPage(Target, W.Frame);
  Result.IsOfScript := True;
  { It becomes a group of its own, so neither can reach the other. }
  if (Pos(' noopener ', Rel_) > 0) or (Pos(' noreferrer ', Rel_) > 0) then
    Result.LeaveGroup;
end;

{ Sends a form, by the steps of the standard. IsAsked: by a button or requestSubmit, so that it is checked and the event
  submit is fired. form.submit() does neither. }
procedure Submit(Form, Submitter: TElement; IsAsked: Boolean);
var
  W: TDOMWindow;
  F: THTMLFormElement;
  E: TEvent;
  Data: TFormData;
  Method, Encoding, Action, Target, Rel: UnicodeString;
  Url: TGURL;
  Request: TFetchRequest;
  Boundary: RawByteString;
  Frame: TFrame;

  { what the button says goes before what the form says }
  { What the button says goes before what the form says. }
  function Setting(OfButton, OfForm: THTMLAttr): UnicodeString;
  begin
    if (Submitter <> nil) and Submitter.HasAttribute(TQualifiedName(OfButton)) then
      Result := Submitter.GetAttribute(TQualifiedName(OfButton))
    else
      Result := Form.GetAttribute(TQualifiedName(OfForm));
  end;

  { Asked again after each event, as a script may have taken the form out of the page. }
  function CannotNavigate: Boolean;
  begin
    W := WindowOf(Form);
    Result := not Form.IsConnected or (W = nil) or not W.IsShown;
  end;

begin
  F := THTMLFormElement(Form);
  if CannotNavigate or F.IsCollecting or (TSandboxFlag.kForms in W.Sandbox) then
    Exit;
  { First, is all filled in right? Then the script may cancel it. }
  if IsAsked then
  begin
    if F.IsFiring then
      Exit;
    F.IsFiring := True;
    if not Form.HasAttribute(TQualifiedName(kNovalidateAttr)) and not ((Submitter <> nil) and
      Submitter.HasAttribute(TQualifiedName(kFormnovalidateAttr))) and Assigned(CheckControls) and
      not CheckControls(Form) then
    begin
      F.IsFiring := False;
      Exit;
    end;
    E := TEvent.CreateOf(iSubmitEvent, 'submit', True, True);
    E.IsTrusted := True;
    E.Fields.PutObj('submitter', Submitter);
    Form.DispatchEvent(E);
    F.IsFiring := False;
    if E.IsCanceled or CannotNavigate then
      Exit;
  end;
  { What is sent is as it is now, after all the events. }
  Data := CollectEntries(Form, Submitter);
  if (Data = nil) or CannotNavigate then
    Exit;
  Method := MethodOf(Setting(kFormmethodAttr, kMethodAttr));
  { Nothing is sent: the dialog around the form closes, and the value of the button is its answer. }
  if Method = 'dialog' then
  begin
    if Assigned(CloseDialogOf) then
      if (Submitter <> nil) and Submitter.HasAttribute(TQualifiedName(kValueAttr)) then
        CloseDialogOf(Form, True, Submitter.GetAttribute(TQualifiedName(kValueAttr)))
      else
        CloseDialogOf(Form, False, '');
    Exit;
  end;
  { Without an address the form goes to the page that it is in. }
  Action := StripLeadingAndTrailingHTMLSpaces(Setting(kFormactionAttr, kActionAttr));
  if Action = '' then
    Url := GURL(W.Document.Url)
  else
    Url := CompleteUrl(W.Document, Action);
  if not Url.IsValid then
    Exit;
  Encoding := EncodingOf(Setting(kFormenctypeAttr, kEnctypeAttr));
  Target := Setting(kFormtargetAttr, kTargetAttr);
  Rel := Form.GetAttribute(TQualifiedName(kRelAttr));
  Frame := FrameFor(W, Target, Rel);
  if Frame = nil then
    Exit;
  Request := RequestOf(Form, Url);
  { A script as address runs in the frame. Mail cannot be sent from here. }
  if Url.SchemeIs('javascript') or Url.SchemeIs('mailto') then
  begin
    if Url.SchemeIs('javascript') then
      Frame.Navigate(Url, TNavigationKind.kPush, W);
    Exit;
  end;
  { The entries become the part of the address behind the question mark. }
  if Method = 'get' then
  begin
    if SetUrlPart(Url, TUrlPart.kSearch, '?' + UnicodeString(Data.Encoded), Request.Url) then
      if Data.Encoded = '' then
        Request.Url := GURL(UrlText(Request.Url) + '?');
  end
  else
  begin
    { Or they are the body, written in one of three ways. }
    Request.Method := 'POST';
    if Encoding = 'multipart/form-data' then
    begin
      Request.Body := Data.Multipart(Boundary);
      AddHeader(Request.Headers, 'Content-Type', 'multipart/form-data; boundary=' + Boundary);
    end
    else if Encoding = 'text/plain' then
    begin
      Request.Body := Data.Plain;
      AddHeader(Request.Headers, 'Content-Type', 'text/plain');
    end
    else
    begin
      Request.Body := Data.Encoded;
      AddHeader(Request.Headers, 'Content-Type', 'application/x-www-form-urlencoded');
    end;
  end;
  { And the frame goes to the answer. }
  Frame.Navigate(Request, TNavigationKind.kForm, W);
end;

{ --- FormData for scripts --- }

{ new FormData(form, button) }
procedure NewFormData(C: TCall);
var
  Form, Submitter: TElement;
  D: TFormData;
begin
  if not C.Has(0) then
  begin
    C.Return(TFormData.Create);
    Exit;
  end;
  Form := TElement(C.Obj(0));
  Submitter := nil;
  if C.Has(1) and not C.IsNull(1) then
  begin
    Submitter := TElement(C.Obj(1));
    if not IsSubmitButton(Submitter) then
    begin
      C.ThrowType('Failed to construct ''FormData'': The specified element is not a submit button.');
      Exit;
    end;
    if FormOwner(Submitter) <> Form then
    begin
      C.Throw(TDOMExceptionCode.kNotFoundError, 'Failed to construct ''FormData'': The specified element is not ' +
        'owned by this form element.');
      Exit;
    end;
  end;
  D := CollectEntries(Form, Submitter);
  if D = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Failed to construct ''FormData'': The form is constructing entry ' +
      'list.')
  else
    C.Return(D);
end;

{ Of arguments 1 and 2. A blob becomes a file with the name blob, or the one that is given as argument 3. }
function EntryOf(C: TCall): TFormEntry;
var
  B: TBlob;
begin
  Result.Name := C.Text(0);
  Result.Value := '';
  Result.File_ := nil;
  if C.Args[1].Kind <> TIdlKind.kInterface then
  begin
    Result.Value := C.Text(1);
    Exit;
  end;
  B := TBlob(C.Obj(1));
  if (B is TFile) and not C.Has(2) then
    Result.File_ := TFile(B)
  else if C.Has(2) then
    Result.File_ := TFile.Create(B.Data, C.Text(2), B.MimeType, CurrentTimeMs)
  else
    Result.File_ := TFile.Create(B.Data, 'blob', B.MimeType, CurrentTimeMs);
end;

{ formData.append() }
procedure DataAppend(C: TCall);
var
  E: TFormEntry;
begin
  E := EntryOf(C);
  TFormData(C.This).Append(E.Name, E.Value);
  TFormData(C.This).Entries[High(TFormData(C.This).Entries)] := E;
end;

{ formData.set(): the first one of this name gets the new value, and all others of the name go. }
procedure DataSet(C: TCall);
var
  D: TFormData;
  E: TFormEntry;
  I: LongInt;
  IsPlaced: Boolean;
begin
  D := TFormData(C.This);
  E := EntryOf(C);
  IsPlaced := False;
  I := 0;
  while I < Length(D.Entries) do
  begin
    if D.Entries[I].Name <> E.Name then
      Inc(I)
    else if IsPlaced then
      Delete(D.Entries, I, 1)
    else
    begin
      D.Entries[I] := E;
      IsPlaced := True;
      Inc(I);
    end;
  end;
  if not IsPlaced then
  begin
    D.Append('', '');
    D.Entries[High(D.Entries)] := E;
  end;
end;

{ formData.delete() }
procedure DataDelete(C: TCall);
var
  D: TFormData;
  I: LongInt;
begin
  D := TFormData(C.This);
  for I := High(D.Entries) downto 0 do
    if D.Entries[I].Name = C.Text(0) then
      Delete(D.Entries, I, 1);
end;

{ A script gets a text or a File. }
function ValueOfEntry(const E: TFormEntry): TTagged;
begin
  if E.File_ <> nil then
    Result := WrapObject(E.File_)
  else
    Result := NewText(E.Value);
end;

{ formData.get(): the first one, or null. }
procedure DataGet(C: TCall);
var
  E: TFormEntry;
begin
  C.ReturnNull;
  for E in TFormData(C.This).Entries do
    if E.Name = C.Text(0) then
    begin
      C.ReturnValue(ValueOfEntry(E));
      Exit;
    end;
end;

{ formData.getAll(): an array. }
procedure DataGetAll(C: TCall);
var
  E: TFormEntry;
  List: TTagged;
begin
  List := NewArray([]);
  for E in TFormData(C.This).Entries do
    if E.Name = C.Text(0) then
      ArrayPush(List, ValueOfEntry(E));
  C.ReturnValue(List);
end;

procedure DataHas(C: TCall);
var
  E: TFormEntry;
begin
  C.ReturnFlag(False);
  for E in TFormData(C.This).Entries do
    if E.Name = C.Text(0) then
      C.ReturnFlag(True);
end;

{ For loops over all entries. }
function DataPair(Obj: TScriptWrappable; Index: LongInt; out Key, Value: TTagged): Boolean;
begin
  Result := Index < Length(TFormData(Obj).Entries);
  if not Result then
    Exit;
  Key := NewText(TFormData(Obj).Entries[Index].Name);
  Value := ValueOfEntry(TFormData(Obj).Entries[Index]);
end;

{ What a click on a button calls. }
procedure SubmitByButton(Form, Submitter: TElement);
begin
  Submit(Form, Submitter, True);
end;

procedure RegisterFormData;
begin
  HTMLElementClasses[kFormTag] := THTMLFormElement;
  SubmitForm := SubmitByButton;
  Method(FormData_constructor, NewFormData);
  Method(FormData_append, DataAppend);
  Method(FormData_delete, DataDelete);
  Method(FormData_get, DataGet);
  Method(FormData_getAll, DataGetAll);
  Method(FormData_has, DataHas);
  Method(FormData_set, DataSet);
  SpecialHandlers(iFormData).Pair := DataPair;
end;

end.
