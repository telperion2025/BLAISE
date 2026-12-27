{ blink.fetch_body - what a request or an answer is made of, and how a script gets at it. After core/fetch/body.cc,
  fetch_data_loader.cc and multipart_parser.cc of Blink, Chromium 150.0.7871.323. Copyright 2014 The Chromium Authors;
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here: all bytes are there at once, and there are no streams of them yet. }
unit blink.fetch_body;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  v8.objects, blink.fetch_headers, blink.heap, blink.script_wrappable, blink.v8_binding;

type
  { What Request and Response have in common. }
  TFetchBody = class(TScriptWrappable)
  public
    Headers: TFetchHeaders;
    { IsUsed: somebody has read it. That is possible only once. }
    HasBody, IsUsed: Boolean;
    Data: RawByteString;
    procedure Trace(Visitor: TVisitor); override;
  end;

{ the bytes of what a script gives as a body, and what they are. False after an error }
function ExtractBody(C: TCall; V: TTagged; out Data: RawByteString; out MimeType: RawByteString): Boolean;
procedure RegisterBodies;

implementation

uses
  SysUtils, base.containers.span, url.gurl, v8.builtins_json, v8.isolate, v8.js_objects, v8.object_, v8.promise,
    v8.roots, v8.string_,
  blink.blob, blink.dom, blink.dom_url, blink.fetcher, blink.form_data, blink.idl, blink.text_encoding,
  blink.text_resource_decoder;

procedure TFetchBody.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Headers);
end;

{ What the value is says how it becomes bytes. Files and forms know themselves, and everything else is a text. }
function ExtractBody(C: TCall; V: TTagged; out Data: RawByteString; out MimeType: RawByteString): Boolean;
var
  Obj: TScriptWrappable;
  Boundary: RawByteString;
  Text: UnicodeString;
begin
  Data := '';
  MimeType := '';
  Result := True;
  Obj := Unwrap(V);
  if Obj is TBlob then
  begin
    Data := TBlob(Obj).Data;
    MimeType := RawByteString(TBlob(Obj).MimeType);
  end
  else if Obj is TFormData then
  begin
    Data := TFormData(Obj).Multipart(Boundary);
    MimeType := 'multipart/form-data; boundary=' + Boundary;
  end
  else if Obj is TURLSearchParams then
  begin
    Data := FormText(TURLSearchParams(Obj).Items);
    MimeType := 'application/x-www-form-urlencoded;charset=UTF-8';
  end
  else if HasType(V, TInstanceType.JS_ARRAY_BUFFER) or HasType(V, TInstanceType.JS_TYPED_ARRAY) or
    HasType(V, TInstanceType.JS_DATA_VIEW) then
    Data := BytesOf(V)
  else
  begin
    Text := ToUnicodeString(ToString(V));
    { Halves of characters cannot be written in UTF-8. }
    MakeWellFormed(Text);
    Data := UTF8Encode(Text);
    MimeType := 'text/plain;charset=UTF-8';
  end;
end;

{ --- what a script gets --- }

{ False if there is none any more; then the answer is a promise that is rejected already }
function Take(C: TCall): Boolean;
var
  B: TFetchBody;
begin
  B := TFetchBody(C.This);
  if B.IsUsed then
  begin
    C.ThrowType('body stream already read');
    Exit(False);
  end;
  B.IsUsed := B.HasBody;
  Result := True;
end;

{ Everything is there already, so the promise is fulfilled at once. }
procedure Fulfill(C: TCall; Value: TTagged);
var
  Promise: TTagged;
begin
  Promise := NewPromise;
  FulfillPromise(Promise, Value);
  C.ReturnValue(Promise);
end;

{ The bytes as UTF-8, without the mark that may be at the beginning. }
function BodyText(C: TCall): UnicodeString;
begin
  Result := TTextEncoding.Create('UTF-8').Decode(AsByteSpan(TFetchBody(C.This).Data));
  if (Result <> '') and (Result[1] = #$FEFF) then
    System.Delete(Result, 1, 1);
end;

{ What the headers say that it is. }
function TypeOfBody(C: TCall): RawByteString;
begin
  FindHeader(TFetchBody(C.This).Headers.List, 'content-type', Result);
end;

procedure GetUsed(C: TCall); begin C.ReturnFlag(TFetchBody(C.This).IsUsed); end;

{ text(). }
procedure GetText(C: TCall);
begin
  if Take(C) then
    Fulfill(C, NewText(BodyText(C)));
end;

{ json(): it throws if the text is none, and the bindings make a rejected promise of that. }
procedure GetJson(C: TCall);
begin
  if Take(C) then
    Fulfill(C, ParseJSON(NewText(BodyText(C))));
end;

{ arrayBuffer(). }
procedure GetBuffer(C: TCall);
begin
  if Take(C) then
    Fulfill(C, NewBuffer(TFetchBody(C.This).Data));
end;

{ bytes(). }
procedure GetBytes(C: TCall);
begin
  if Take(C) then
    Fulfill(C, NewBytes(TFetchBody(C.This).Data));
end;

{ blob(). }
procedure GetBlob(C: TCall);
begin
  if Take(C) then
    Fulfill(C, C.Realm.Wrap(TBlob.Create(TFetchBody(C.This).Data, BlobType(Widened(TypeOfBody(C))))));
end;

{ Reads the fields of a form as a browser sends them: each has some headers, an empty line and a value, and they are
  separated by a line with Boundary. False if it is not as it should be. }
function ParseMultipart(const Data, Boundary: RawByteString; Form: TFormData): Boolean;
var
  At, Stop, I: SizeInt;
  Head, Line, Disposition, Kind, Name, FileName, Value: RawByteString;
  HasFileName: Boolean;

  { What stands behind a key in the header, in quotation marks. Three characters are written as %22, %0A and %0D there.
    }
  function Part(const S, Key: RawByteString; out Found: RawByteString): Boolean;
  var
    First, Last: SizeInt;
  begin
    First := Pos('; ' + Key + '="', S);
    if First = 0 then
      Exit(False);
    Inc(First, Length(Key) + 4);
    Last := Pos('"', S, First);
    if Last = 0 then
      Exit(False);
    Found := StringReplace(StringReplace(StringReplace(Copy(S, First, Last - First), '%22', '"', [rfReplaceAll]),
      '%0A', #10, [rfReplaceAll]), '%0D', #13, [rfReplaceAll]);
    Result := True;
  end;

begin
  Result := False;
  At := Pos('--' + Boundary, Data);
  if At = 0 then
    Exit;
  Inc(At, Length(Boundary) + 2);
  while True do
  begin
    { Two dashes behind the boundary: this was the last field. }
    if Copy(Data, At, 2) = '--' then
      Exit(True);
    if Copy(Data, At, 2) <> #13#10 then
      Exit;
    Inc(At, 2);
    Stop := Pos(#13#10#13#10, Data, At);
    if Stop = 0 then
      Exit;
    { The headers of the field, and its value up to the next boundary. }
    Head := Copy(Data, At, Stop - At) + #13#10;
    At := Stop + 4;
    Stop := Pos(#13#10'--' + Boundary, Data, At);
    if Stop = 0 then
      Exit;
    Value := Copy(Data, At, Stop - At);
    At := Stop + Length(Boundary) + 4;
    Disposition := '';
    Kind := '';
    { Two headers matter: the one with the names, and the type. }
    while Head <> '' do
    begin
      I := Pos(#13#10, Head);
      Line := Copy(Head, 1, I - 1);
      System.Delete(Head, 1, I + 1);
      I := Pos(':', Line);
      if SameText(Trim(Copy(Line, 1, I - 1)), 'Content-Disposition') then
        Disposition := Trim(Copy(Line, I + 1, MaxInt))
      else if SameText(Trim(Copy(Line, 1, I - 1)), 'Content-Type') then
        Kind := Trim(Copy(Line, I + 1, MaxInt));
    end;
    if not Part(Disposition, 'name', Name) then
      Exit;
    HasFileName := Part(Disposition, 'filename', FileName);
    { With a name of a file it is one, even if it is empty. }
    if HasFileName then
    begin
      if Kind = '' then
        Kind := 'text/plain';
      Form.AppendFile(UTF8Decode(Name), TFile.Create(Value, UTF8Decode(FileName), BlobType(Widened(Kind)),
        CurrentTimeMs));
    end
    else
      Form.Append(UTF8Decode(Name), UTF8Decode(Value));
  end;
end;

{ formData(): the type says in which of two ways the fields are written. }
procedure GetForm(C: TCall);
var
  Kind, MimeType: RawByteString;
  Form: TFormData;
  Pairs: TNameValues;
  I: LongInt;
begin
  if not Take(C) then
    Exit;
  Kind := TypeOfBody(C);
  MimeType := MimeTypeOf(Kind);
  Form := TFormData.Create;
  if (MimeType = 'multipart/form-data') and (MimeParameter(Kind, 'boundary') <> '') then
  begin
    if not ParseMultipart(TFetchBody(C.This).Data, MimeParameter(Kind, 'boundary'), Form) then
    begin
      C.ThrowType('Failed to fetch');
      Exit;
    end;
  end
  else if MimeType = 'application/x-www-form-urlencoded' then
  begin
    Pairs := ParseForm(UTF8Decode(TFetchBody(C.This).Data));
    for I := 0 to High(Pairs) do
      Form.Append(Pairs[I].Name, Pairs[I].Value);
  end
  else
  begin
    C.ThrowType('Failed to fetch');
    Exit;
  end;
  Fulfill(C, C.Realm.Wrap(Form));
end;

procedure RegisterBodies;
begin
  Getter(Body_bodyUsed, GetUsed);
  Method(Body_text, GetText);
  Method(Body_json, GetJson);
  Method(Body_arrayBuffer, GetBuffer);
  Method(Body_bytes, GetBytes);
  Method(Body_blob, GetBlob);
  Method(Body_formData, GetForm);
end;

end.
