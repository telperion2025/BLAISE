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
  TFormEntry = record
    Name, Value: UnicodeString;
    { nil if it is a text }
    File_: TFile;
  end;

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

procedure TFormData.Append(const Name, Value: UnicodeString);
begin
  SetLength(Entries, Length(Entries) + 1);
  Entries[High(Entries)].Name := Name;
  Entries[High(Entries)].Value := Value;
  Entries[High(Entries)].File_ := nil;
end;

procedure TFormData.AppendFile(const Name: UnicodeString; Value: TFile);
begin
  Append(Name, '');
  Entries[High(Entries)].File_ := Value;
end;

{ each end of a line becomes CR LF }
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

function TextOfEntry(const E: TFormEntry): UnicodeString;
begin
  if E.File_ <> nil then
    Result := E.File_.Name
  else
    Result := E.Value;
end;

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

function TFormData.Bytes(const S: UnicodeString): RawByteString;
begin
  Result := TTextEncoding.Create(Charset).Encode(S);
end;

function TFormData.Quoted(const S: UnicodeString): RawByteString;
begin
  Result := StringReplace(StringReplace(StringReplace(Bytes(S), #10, '%0A', [rfReplaceAll]), #13, '%0D',
    [rfReplaceAll]), '"', '%22', [rfReplaceAll]);
end;

function TFormData.Multipart(out Boundary: RawByteString): RawByteString;
const
  kLetters: RawByteString = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789AB';
var
  E: TFormEntry;
  I: LongInt;
  Kind: RawByteString;
begin
  Boundary := '----WebKitFormBoundary';
  for I := 1 to 16 do
    Boundary := Boundary + kLetters[Random(64) + 1];
  Result := '';
  for E in Entries do
  begin
    Result := Result + '--' + Boundary + #13#10'Content-Disposition: form-data; name="' +
      Quoted(WithLineEnds(E.Name)) + '"';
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

function TFormData.Plain: RawByteString;
var
  E: TFormEntry;
begin
  Result := '';
  for E in Entries do
    Result := Result + Bytes(WithLineEnds(E.Name) + '=' + WithLineEnds(TextOfEntry(E))) + #13#10;
end;

{ --- the controls --- }

function IsListed(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag in [kButtonTag, kFieldsetTag, kInputTag, kObjectTag, kOutputTag, kSelectTag,
    kTextareaTag]) or (Assigned(IsCustomControl) and IsCustomControl(Element));
end;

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

{ the first in accept-charset that there is, or that of the page }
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

function CollectEntries(Form, Submitter: TElement): TFormData;
var
  Node: TNode;
  E, Option: TElement;
  Name: UnicodeString;
  Input: THTMLInputElement;
  F: TFile;
  Event: TEvent;

  { also that of a submitter that is asked by a script }
  procedure AddClick(const Prefix: UnicodeString);
  begin
    if Prefix = '' then
      Exit;
    Result.Append(Prefix + 'x', '0');
    Result.Append(Prefix + 'y', '0');
  end;

begin
  if THTMLFormElement(Form).IsCollecting then
    Exit(nil);
  THTMLFormElement(Form).IsCollecting := True;
  Result := TFormData.Create;
  Result.Charset := CharsetOf(Form);
  for Node in ControlsOf(Form) do
  begin
    E := TElement(Node);
    if (E.HTMLTag in [kFieldsetTag, kObjectTag, kOutputTag]) or IsActuallyDisabled(E) then
      Continue;
    Option := E.ParentElement;
    while (Option <> nil) and (Option.HTMLTag <> kDatalistTag) do
      Option := Option.ParentElement;
    if Option <> nil then
      Continue;
    if Assigned(AddCustomEntries) and AddCustomEntries(E, Result) then
      Continue;
    Name := E.GetAttribute(TQualifiedName(kNameAttr));
    if E.HTMLTag = kInputTag then
    begin
      Input := THTMLInputElement(E);
      case Input.Kind of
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
      if Input.Kind = kFile then
      begin
        if (Input.Files = nil) or (Length(TFileList(Input.Files).Files) = 0) then
          Result.AppendFile(Name, TFile.Create('', '', 'application/octet-stream', CurrentTimeMs))
        else
          for F in TFileList(Input.Files).Files do
            Result.AppendFile(Name, F);
        Continue;
      end;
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
  Event := TEvent.CreateOf(iFormDataEvent, 'formdata', True);
  Event.IsTrusted := True;
  Event.Fields.PutObj('formData', Result);
  Form.DispatchEvent(Event);
  THTMLFormElement(Form).IsCollecting := False;
end;

{ --- submission --- }

function EncodingOf(const S: UnicodeString): UnicodeString;
begin
  if EqualIgnoringAsciiCase(S, 'multipart/form-data') then
    Result := 'multipart/form-data'
  else if EqualIgnoringAsciiCase(S, 'text/plain') then
    Result := 'text/plain'
  else
    Result := 'application/x-www-form-urlencoded';
end;

function MethodOf(const S: UnicodeString): UnicodeString;
begin
  if EqualIgnoringAsciiCase(S, 'post') then
    Result := 'post'
  else if EqualIgnoringAsciiCase(S, 'dialog') then
    Result := 'dialog'
  else
    Result := 'get';
end;

function FrameFor(W: TDOMWindow; Target: UnicodeString; const Rel: UnicodeString): TFrame;
var
  Rel_: UnicodeString;
begin
  if (Target = '') and (W.Document.FirstBase <> nil) then
    Target := W.Document.FirstBase.GetAttribute(TQualifiedName(kTargetAttr));
  Result := W.Frame.FindByName(Target);
  if Result <> nil then
    Exit;
  if TSandboxFlag.kPopups in W.Sandbox then
    Exit(nil);
  Rel_ := ' ' + LowerCase(Rel) + ' ';
  if EqualIgnoringAsciiCase(Target, '_blank') and (Pos(' opener ', Rel_) = 0) then
    Rel_ := ' noopener ';
  if (Target <> '') and (Target[1] = '_') then
    Target := '';
  Result := NewPage(Target, W.Frame);
  Result.IsOfScript := True;
  if (Pos(' noopener ', Rel_) > 0) or (Pos(' noreferrer ', Rel_) > 0) then
    Result.LeaveGroup;
end;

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
  function Setting(OfButton, OfForm: THTMLAttr): UnicodeString;
  begin
    if (Submitter <> nil) and Submitter.HasAttribute(TQualifiedName(OfButton)) then
      Result := Submitter.GetAttribute(TQualifiedName(OfButton))
    else
      Result := Form.GetAttribute(TQualifiedName(OfForm));
  end;

  function CannotNavigate: Boolean;
  begin
    W := WindowOf(Form);
    Result := not Form.IsConnected or (W = nil) or not W.IsShown;
  end;

begin
  F := THTMLFormElement(Form);
  if CannotNavigate or F.IsCollecting or (TSandboxFlag.kForms in W.Sandbox) then
    Exit;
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
  Data := CollectEntries(Form, Submitter);
  if (Data = nil) or CannotNavigate then
    Exit;
  Method := MethodOf(Setting(kFormmethodAttr, kMethodAttr));
  if Method = 'dialog' then
  begin
    if Assigned(CloseDialogOf) then
      if (Submitter <> nil) and Submitter.HasAttribute(TQualifiedName(kValueAttr)) then
        CloseDialogOf(Form, True, Submitter.GetAttribute(TQualifiedName(kValueAttr)))
      else
        CloseDialogOf(Form, False, '');
    Exit;
  end;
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
  if Url.SchemeIs('javascript') or Url.SchemeIs('mailto') then
  begin
    if Url.SchemeIs('javascript') then
      Frame.Navigate(Url, TNavigationKind.kPush, W);
    Exit;
  end;
  if Method = 'get' then
  begin
    if SetUrlPart(Url, TUrlPart.kSearch, '?' + UnicodeString(Data.Encoded), Request.Url) then
      if Data.Encoded = '' then
        Request.Url := GURL(UrlText(Request.Url) + '?');
  end
  else
  begin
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
  Frame.Navigate(Request, TNavigationKind.kForm, W);
end;

{ --- FormData for scripts --- }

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

{ of arguments 1 and 2 }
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

procedure DataAppend(C: TCall);
var
  E: TFormEntry;
begin
  E := EntryOf(C);
  TFormData(C.This).Append(E.Name, E.Value);
  TFormData(C.This).Entries[High(TFormData(C.This).Entries)] := E;
end;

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

function ValueOfEntry(const E: TFormEntry): TTagged;
begin
  if E.File_ <> nil then
    Result := WrapObject(E.File_)
  else
    Result := NewText(E.Value);
end;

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

function DataPair(Obj: TScriptWrappable; Index: LongInt; out Key, Value: TTagged): Boolean;
begin
  Result := Index < Length(TFormData(Obj).Entries);
  if not Result then
    Exit;
  Key := NewText(TFormData(Obj).Entries[Index].Name);
  Value := ValueOfEntry(TFormData(Obj).Entries[Index]);
end;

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
