{ blink.fetch_body - what a request or an answer is made of, and how a script gets at it. After core/fetch/body.cc,
  fetch_data_loader.cc and multipart_parser.cc of Blink, Chromium 150.0.7871.323. Copyright 2014 The Chromium Authors;
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: all bytes that come over the network are there at once. A stream of them is made only when a
  script asks for one. }
unit blink.fetch_body;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}{$scopedenums on}

interface

uses
  v8.objects, blink.fetch_headers, blink.heap, blink.readable_stream, blink.script_wrappable, blink.v8_binding;

type
  { What Request and Response have in common. }
  TFetchBody = class(TScriptWrappable)
  private
    { the bytes were taken }
    FIsTaken: Boolean;
  public
    Headers: TFetchHeaders;
    HasBody: Boolean;
    { the bytes, unless they come from a stream of a script }
    Data: RawByteString;
    { what a script reads or has given. nil if it has not asked for it }
    Stream: TReadableStream;
    { the bytes are not in Data but have to be read from Stream }
    IsFromStream: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    { Somebody has read it. That is possible only once. }
    function IsUsed: Boolean;
    { Somebody else reads it just now. }
    function IsLocked: Boolean;
    { Nobody can read it any more. }
    procedure Take;
    { nil without a body }
    function StreamFor(Realm: TRealm): TReadableStream;
    { Gives the body of Other to this one as well, so that both can be read. }
    procedure CopyFrom(Other: TFetchBody);
  end;

{ The bytes of what a script gives as a body, and what they are. False after an error. A stream comes back in Stream,
  and there are no bytes then; without that argument a stream is a text like any other object. }
function ExtractBody(C: TCall; V: TTagged; out Data: RawByteString; out MimeType: RawByteString): Boolean; overload;
function ExtractBody(C: TCall; V: TTagged; out Data: RawByteString; out MimeType: RawByteString;
  out Stream: TReadableStream): Boolean; overload;
procedure RegisterBodies;

implementation

uses
  SysUtils, base.containers.span, url.gurl, v8.builtins_json, v8.isolate, v8.js_objects, v8.object_, v8.promise,
    v8.roots, v8.string_,
  blink.blob, blink.body_stream_buffer, blink.dom, blink.dom_url, blink.fetcher, blink.form_data, blink.idl,
  blink.tee_engine, blink.text_encoding, blink.text_resource_decoder;

procedure TFetchBody.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Headers);
  Visitor.Trace(Stream);
end;

function TFetchBody.IsUsed: Boolean;
begin
  Result := FIsTaken or (Stream <> nil) and Stream.IsDisturbed;
end;

function TFetchBody.IsLocked: Boolean;
begin
  Result := (Stream <> nil) and Stream.IsLocked;
end;

procedure TFetchBody.Take;
begin
  FIsTaken := HasBody;
  if (Stream <> nil) and not IsFromStream then
    CloseAndLock(Stream);
end;

function TFetchBody.StreamFor(Realm: TRealm): TReadableStream;
begin
  if HasBody and (Stream = nil) then
  begin
    Stream := StreamOfBytes(Realm, Data);
    if FIsTaken then
      CloseAndLock(Stream);
  end;
  Result := Stream;
end;

procedure TFetchBody.CopyFrom(Other: TFetchBody);
begin
  HasBody := Other.HasBody;
  Data := Other.Data;
  IsFromStream := Other.IsFromStream;
  if IsFromStream then
    Tee(Other.Stream, True, Other.Stream, Stream);
end;

function ExtractBody(C: TCall; V: TTagged; out Data: RawByteString; out MimeType: RawByteString;
  out Stream: TReadableStream): Boolean;
begin
  Stream := nil;
  if not (Unwrap(V) is TReadableStream) then
    Exit(ExtractBody(C, V, Data, MimeType));
  Data := '';
  MimeType := '';
  Stream := TReadableStream(Unwrap(V));
  Result := not Stream.IsDisturbed and not Stream.IsLocked;
  if not Result then
    C.ThrowType('Response body object should not be disturbed or locked');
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

type
  { as what the script wants the body }
  TBodyKind = (kText, kJson, kBuffer, kBytes, kBlob, kForm);

function FormOf(const Data, Kind: RawByteString): TFormData; forward;

{ The bytes as what is wanted. Throws if they cannot be that. }
function ValueOfBody(Realm: TRealm; Wanted: TBodyKind; const Data, MimeType: RawByteString): TTagged;

  { The bytes as UTF-8, without the mark that may be at the beginning. }
  function Text: TTagged;
  var
    S: UnicodeString;
  begin
    S := TTextEncoding.Create('UTF-8').Decode(AsByteSpan(Data));
    if (S <> '') and (S[1] = #$FEFF) then
      System.Delete(S, 1, 1);
    Result := NewText(S);
  end;

begin
  case Wanted of
    TBodyKind.kText: Result := Text;
    TBodyKind.kJson: Result := ParseJSON(Text);
    TBodyKind.kBuffer: Result := NewBuffer(Data);
    TBodyKind.kBytes: Result := NewBytes(Data);
    TBodyKind.kBlob: Result := Realm.Wrap(TBlob.Create(Data, BlobType(Widened(MimeType))));
    TBodyKind.kForm: Result := Realm.Wrap(FormOf(Data, MimeType));
  end;
end;

type
  { Reads the stream of a script, and settles the promise that text() or another method has given. }
  TBodyCollector = class(TStreamCollector)
  protected
    procedure Finished(const Data: RawByteString); override;
    procedure Failed(Reason: TTagged); override;
  public
    Promise: TTagged;
    Wanted: TBodyKind;
    MimeType: RawByteString;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TBodyCollector.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Promise);
end;

procedure TBodyCollector.Finished(const Data: RawByteString);

  procedure Settle;
  begin
    FulfillPromise(Promise, ValueOfBody(Realm, Wanted, Data, MimeType));
  end;

begin
  if not RunInRealm(Realm, Settle) then
    RejectPromise(Promise, CaughtException);
end;

procedure TBodyCollector.Failed(Reason: TTagged);
begin
  RejectPromise(Promise, Reason);
end;

{ What all methods do that read. The bindings make a rejected promise of whatever is thrown here. }
procedure ReadBody(C: TCall; Wanted: TBodyKind);
var
  B: TFetchBody;
  Collector: TBodyCollector;
  MimeType: RawByteString;
  Realm: TRealm;
  Promise: TTagged;

  { What comes belongs to the page of the request or answer, whichever page the function is from. }
  procedure Settle;
  begin
    FulfillPromise(Promise, ValueOfBody(Realm, Wanted, B.Data, MimeType));
  end;

begin
  B := TFetchBody(C.This);
  Realm := RealmOfValue(WrapObject(B));
  if B.IsUsed then
  begin
    C.ThrowType('body stream already read');
    Exit;
  end;
  if B.IsLocked then
  begin
    C.ThrowType('body stream is locked');
    Exit;
  end;
  { What the headers say that it is. }
  FindHeader(B.Headers.List, 'content-type', MimeType);
  if B.IsFromStream then
  begin
    Collector := TBodyCollector.Create(Realm);
    Collector.Promise := NewPromise;
    Collector.Wanted := Wanted;
    Collector.MimeType := MimeType;
    B.Take;
    Collector.Collect(B.Stream);
    C.ReturnValue(Collector.Promise);
    Exit;
  end;
  { Everything is there already, so the promise is fulfilled at once. }
  B.Take;
  Promise := NewPromise;
  if not RunInRealm(Realm, Settle) then
    RejectPromise(Promise, CaughtException);
  C.ReturnValue(Promise);
end;

procedure GetUsed(C: TCall); begin C.ReturnFlag(TFetchBody(C.This).IsUsed); end;
procedure GetText(C: TCall); begin ReadBody(C, TBodyKind.kText); end;
procedure GetJson(C: TCall); begin ReadBody(C, TBodyKind.kJson); end;
procedure GetBuffer(C: TCall); begin ReadBody(C, TBodyKind.kBuffer); end;
procedure GetBytes(C: TCall); begin ReadBody(C, TBodyKind.kBytes); end;
procedure GetBlob(C: TCall); begin ReadBody(C, TBodyKind.kBlob); end;
procedure GetForm(C: TCall); begin ReadBody(C, TBodyKind.kForm); end;

{ body: the bytes as a stream, or null. }
procedure GetBody(C: TCall);
begin
  if TFetchBody(C.This).HasBody then
    C.Return(TFetchBody(C.This).StreamFor(C.Realm))
  else
    C.ReturnNull;
end;

{ Reads the fields of a form as a browser sends them: each has some headers, an empty line and a value, and they are
  separated by a line with Boundary. False if it is not as it should be. }
function ParseMultipart(const Data, Boundary: RawByteString; Form: TFormData): Boolean;
var
  At, Stop, I: SizeInt;
  Head, Line, Disposition, Kind, Name, FileName, Value: RawByteString;
  HasFileName: Boolean;

  { What stands behind a key in the header, usually in quotation marks. Three characters are written as %22, %0A and
    %0D there. }
  function Part(const S, Key: RawByteString; out Found: RawByteString): Boolean;
  var
    First, Last: SizeInt;
  begin
    { After a semicolon, with or without spaces. filename also ends with name, so what stands before matters. }
    First := 0;
    repeat
      First := Pos(Key + '=', S, First + 1);
      if First = 0 then
        Exit(False);
    until (First > 1) and (S[First - 1] in [';', ' ', #9]);
    Inc(First, Length(Key) + 1);
    { Without quotation marks it ends with the next semicolon. }
    if Copy(S, First, 1) <> '"' then
    begin
      Last := Pos(';', S + ';', First);
      Found := Trim(Copy(S, First, Last - First));
      Exit(True);
    end;
    Inc(First);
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
    { Spaces may stand behind it. }
    while (At <= Length(Data)) and (Data[At] in [' ', #9]) do
      Inc(At);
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

{ For formData(): the type says in which of two ways the fields are written. Throws if it is neither. }
function FormOf(const Data, Kind: RawByteString): TFormData;
var
  MimeType: RawByteString;
  Pairs: TNameValues;
  I: LongInt;
begin
  Result := TFormData.Create;
  MimeType := MimeTypeOf(Kind);
  if (MimeType = 'multipart/form-data') and (MimeParameter(Kind, 'boundary') <> '') then
  begin
    if ParseMultipart(Data, MimeParameter(Kind, 'boundary'), Result) then
      Exit;
  end
  else if MimeType = 'application/x-www-form-urlencoded' then
  begin
    Pairs := ParseForm(UTF8Decode(Data));
    for I := 0 to High(Pairs) do
      Result.Append(Pairs[I].Name, Pairs[I].Value);
    Exit;
  end;
  Throw(NewTypeError('Failed to fetch'));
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
  Getter(Request_body, GetBody);
  Getter(Response_body, GetBody);
end;

end.
