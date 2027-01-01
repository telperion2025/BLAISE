{ blink.blob - pieces of data and files, and who reads them. After Chromium 150's core/fileapi/: blob.*, file.*,
  file_list.*, file_reader.*, public_url_manager.*, and of the File API what these leave to other parts of Chromium.
  Copyright (C) 2010 Google Inc., 2008-2009 Apple Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here: all data are in memory, so that whoever asks for them has them at once. }
unit blink.blob;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.event, v8.objects;

type
  { Data with a type, which never change. }
  TBlob = class(TScriptWrappable)
  public
    Data: RawByteString;
    MimeType: UnicodeString;
    constructor Create(const AData: RawByteString; const AMimeType: UnicodeString);
    function IdlInterface: LongInt; override;
    function IsFile: Boolean; virtual;
  end;

  { A blob with a name. }
  TFile = class(TBlob)
  public
    Name, RelativePath: UnicodeString;
    { milliseconds since 1970 }
    LastModified: Double;
    constructor Create(const AData: RawByteString; const AName, AMimeType: UnicodeString; ALastModified: Double);
    function IdlInterface: LongInt; override;
    function IsFile: Boolean; override;
  end;

  { What an input of the type file has. }
  TFileList = class(TScriptWrappable)
  public
    Files: array of TFile;
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(F: TFile);
    function IdlInterface: LongInt; override;
  end;

  { Reads a blob and tells how far it is with events. This is the old way; the new one are the methods of Blob itself. }
  TFileReader = class(TEventTarget)
  private
    FRealm: TRealm;
    { goes up with each abort, so that what was on its way does not count }
    FRound: LongInt;
    FIsLoading: Boolean;
  public
    State: LongInt;
    Answer: TTagged;
    Error: TScriptWrappable;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

{ the time of this moment, as Date.now has it }
function CurrentTimeMs: Double;
{ small letters, and nothing if there is something in it that may not be }
function BlobType(const S: UnicodeString): UnicodeString;
{ ProgressEvent }
procedure FireProgress(Target: TEventTarget; const EventType: UnicodeString; Loaded, Total: Int64;
  IsKnown: Boolean = True);
procedure RegisterBlobs;

implementation

uses
  base.base64, base.strings.string_view, base.time.time, url.gurl, blink.body_stream_buffer, blink.event_loop,
  blink.fetcher, blink.idl, blink.local_frame, blink.text_resource_decoder, blink.serialized_value,
  blink.structured_clone, v8.promise, v8.roots;

{ In whole milliseconds. }
function CurrentTimeMs: Double;
begin
  Result := (TTime.Now - TTime.UnixEpoch).InMilliseconds;
end;

{ What a script gives as a type. One with characters that cannot be in it is as good as none. }
function BlobType(const S: UnicodeString): UnicodeString;
var
  I: LongInt;
begin
  Result := S;
  for I := 1 to Length(S) do
    if (S[I] < ' ') or (S[I] > '~') then
      Exit('')
    else if (S[I] >= 'A') and (S[I] <= 'Z') then
      Result[I] := WideChar(Ord(S[I]) + 32);
end;

{ --- TBlob --- }

constructor TBlob.Create(const AData: RawByteString; const AMimeType: UnicodeString);
begin
  Data := AData;
  MimeType := AMimeType;
end;

function TBlob.IdlInterface: LongInt;
begin
  Result := iBlob;
end;

function TBlob.IsFile: Boolean;
begin
  Result := False;
end;

{ --- TFile --- }

{ RelativePath is only set if somebody has chosen a whole directory. }
constructor TFile.Create(const AData: RawByteString; const AName, AMimeType: UnicodeString; ALastModified: Double);
begin
  inherited Create(AData, AMimeType);
  Name := AName;
  LastModified := ALastModified;
end;

function TFile.IdlInterface: LongInt;
begin
  Result := iFile;
end;

function TFile.IsFile: Boolean;
begin
  Result := True;
end;

{ --- TFileList --- }

procedure TFileList.Trace(Visitor: TVisitor);
var
  F: TFile;
begin
  inherited Trace(Visitor);
  for F in Files do
    Visitor.Trace(F);
end;

procedure TFileList.Add(F: TFile);
begin
  SetLength(Files, Length(Files) + 1);
  Files[High(Files)] := F;
end;

function TFileList.IdlInterface: LongInt;
begin
  Result := iFileList;
end;

{ --- handlers --- }

{ Of the parts that a script gives: blobs, buffers and texts, one behind the other. Texts are in UTF-8. }
function JoinParts(A: PIdlValue; IsNative: Boolean): RawByteString;
var
  I, J, N: LongInt;
  S: RawByteString;
  T: UnicodeString;
begin
  Result := '';
  for I := 0 to High(A.Items) do
    case A.Items[I].Kind of
      TIdlKind.kInterface: Result := Result + TBlob(A.Items[I].Obj).Data;
      TIdlKind.kArrayBuffer, TIdlKind.kSharedArrayBuffer, TIdlKind.kArrayBufferView, TIdlKind.kTypedArray:
        Result := Result + BytesOf(A.Items[I].Value);
    else
      T := A.Items[I].Text;
      if IsNative then
      begin
        { all ends of lines are those of this system }
        N := 0;
        J := 1;
        while J <= Length(T) do
        begin
          Inc(N);
          if T[J] = #13 then
          begin
            T[N] := #10;
            if (J < Length(T)) and (T[J + 1] = #10) then
              Inc(J);
          end
          else
            T[N] := T[J];
          Inc(J);
        end;
        SetLength(T, N);
      end;
      S := UTF8Encode(T);
      { They are only bytes from here on: no conversion may happen when they are put together. }
      SetCodePage(S, CP_NONE, False);
      Result := Result + S;
    end;
end;

{ new Blob(parts, options) }
procedure NewBlob(C: TCall);
var
  Data: RawByteString;
begin
  Data := '';
  if C.Has(0) then
    Data := JoinParts(C.Args[0], C.Args[1].FieldText('endings') = 'native');
  C.Return(TBlob.Create(Data, BlobType(C.Args[1].FieldText('type'))));
end;

{ new File(parts, name, options) }
procedure NewFile(C: TCall);
var
  Time: Double;
begin
  if C.Args[2].Field('lastModified') <> nil then
    Time := C.Args[2].FieldNumber('lastModified')
  else
    Time := CurrentTimeMs;
  C.Return(TFile.Create(JoinParts(C.Args[0], C.Args[2].FieldText('endings') = 'native'), C.Text(1),
    BlobType(C.Args[2].FieldText('type')), Time));
end;

procedure BlobSize(C: TCall); begin C.ReturnInt(Length(TBlob(C.This).Data)); end;
procedure BlobTypeText(C: TCall); begin C.ReturnText(TBlob(C.This).MimeType); end;
procedure FileName(C: TCall); begin C.ReturnText(TFile(C.This).Name); end;
procedure FilePath(C: TCall); begin C.ReturnText(TFile(C.This).RelativePath); end;
procedure FileTime(C: TCall); begin C.ReturnNumber(TFile(C.This).LastModified); end;

{ blob.slice(): a part of it as a new blob. Negative numbers count from the end. }
procedure SliceBlob(C: TCall);
var
  Size, Start, Stop: Int64;
  S: UnicodeString;

  { An argument as a place within the data. }
  function Place(Index: LongInt; Fallback: Int64): Int64;
  begin
    if not C.Has(Index) then
      Exit(Fallback);
    Result := C.Int(Index);
    if Result < 0 then
      Result := Result + Size;
    if Result < 0 then
      Result := 0;
    if Result > Size then
      Result := Size;
  end;

begin
  Size := Length(TBlob(C.This).Data);
  Start := Place(0, 0);
  Stop := Place(1, Size);
  if Stop < Start then
    Stop := Start;
  S := '';
  if C.Has(2) then
    S := BlobType(C.Text(2));
  C.Return(TBlob.Create(Copy(TBlob(C.This).Data, Start + 1, Stop - Start), S));
end;

{ A mark at the start of the data counts for more than Encoding. }
function DecodedText(const Data: RawByteString; const Encoding: RawByteString = 'UTF-8'): UnicodeString;
var
  A: TFetched;
begin
  A := Default(TFetched);
  A.Body := Data;
  Result := A.Text(TResourceContentType.kPlainText, Encoding);
end;

{ All is there already, so the promise is fulfilled from the start. }
procedure Promised(C: TCall; Value: TTagged);
var
  P: TTagged;
begin
  P := NewPromise;
  FulfillPromise(P, Value);
  C.ReturnValue(P);
end;

{ blob.text(), arrayBuffer() and bytes() }
procedure BlobText(C: TCall); begin Promised(C, NewText(UTF8Decode(TBlob(C.This).Data))); end;
procedure BlobBuffer(C: TCall); begin Promised(C, NewBuffer(TBlob(C.This).Data)); end;
{ stream(): each call gives a new one. }
procedure BlobStream(C: TCall); begin C.Return(StreamOfBytes(C.Realm, TBlob(C.This).Data)); end;
procedure BlobBytes(C: TCall); begin Promised(C, NewBytes(TBlob(C.This).Data)); end;

{ --- lists of files --- }

{ fileList.length }
function ListLength(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TFileList(Obj).Files);
end;

procedure GetLength(C: TCall); begin C.ReturnInt(ListLength(C.This)); end;

procedure GetItem(C: TCall);
begin
  if C.Int(0) < Length(TFileList(C.This).Files) then
    C.Return(TFileList(C.This).Files[C.Int(0)])
  else
    C.ReturnNull;
end;

{ --- FileReader --- }

procedure TFileReader.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FRealm);
  Visitor.Trace(Error);
  Visitor.TraceValue(Answer);
end;

function TFileReader.IdlInterface: LongInt;
begin
  Result := iFileReader;
end;

function TFileReader.EventRealm: TRealm;
begin
  Result := FRealm;
end;

{ The event has how many bytes have come, and how many there will be if that is known. }
procedure FireProgress(Target: TEventTarget; const EventType: UnicodeString; Loaded, Total: Int64; IsKnown: Boolean);
var
  E: TEvent;
begin
  E := TEvent.CreateOf(iProgressEvent, EventType);
  E.IsTrusted := True;
  E.Fields.PutNumber('loaded', Loaded);
  E.Fields.PutNumber('total', Total);
  E.Fields.Place('lengthComputable').Int := Ord(IsKnown);
  Target.DispatchEvent(E);
end;

type
  { Reading goes in three steps, each in a task of its own: the start, the progress, and the end with the result. }
  TReadTask = class(TTask)
  public
    Reader: TFileReader;
    Blob: TBlob;
    Round, Step: LongInt;
    { which method }
    Code: LongInt;
    Encoding: RawByteString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

procedure TReadTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Reader);
  Visitor.Trace(Blob);
end;

{ If the reader has been stopped or started anew since, this one does not count any more. }
procedure TReadTask.Run;
var
  Next: TReadTask;
  Size: Int64;
  I: LongInt;
  S: UnicodeString;
  Data: RawByteString;

  procedure MakeBuffer;
  begin
    Reader.Answer := NewBuffer(Data);
  end;

begin
  if Reader.FRound <> Round then
    Exit;
  Size := Length(Blob.Data);
  if Step < 2 then
  begin
    { Posted before the event is sent, as the event may lead to anything. }
    Next := TReadTask.Create;
    Next.Reader := Reader;
    Next.Blob := Blob;
    Next.Round := Round;
    Next.Code := Code;
    Next.Encoding := Encoding;
    Next.Step := Step + 1;
    PostTask(Next);
    if Step = 0 then
      FireProgress(Reader, 'loadstart', 0, Size)
    else if Size > 0 then
      FireProgress(Reader, 'progress', Size, Size);
    Exit;
  end;
  { The last step: the result is made as the method that was called wants it. }
  Data := Blob.Data;
  if Code = FileReader_readAsArrayBuffer then
    RunInRealm(Reader.FRealm, MakeBuffer)
  else
  begin
    if Code = FileReader_readAsText then
      S := DecodedText(Data, Encoding)
    else if Code = FileReader_readAsDataURL then
    begin
      S := Blob.MimeType;
      if S = '' then
        S := 'application/octet-stream';
      S := 'data:' + S + ';base64,' + UnicodeString(Base64Encode(SV(Data)));
    end
    else
    begin
      { readAsBinaryString: a character for each byte. }
      SetLength(S, Length(Data));
      for I := 1 to Length(Data) do
        S[I] := WideChar(Ord(Data[I]));
    end;
    Reader.Answer := NewText(S);
  end;
  { Done. What hears load may start to read something else, and then there is no loadend for this one. }
  Reader.State := 2;
  Reader.FIsLoading := False;
  FireProgress(Reader, 'load', Size, Size);
  if Reader.State <> 1 then
    FireProgress(Reader, 'loadend', Size, Size);
end;

procedure NewReader(C: TCall);
var
  R: TFileReader;
begin
  R := TFileReader.Create;
  R.FRealm := C.Realm;
  R.Answer := NullValue;
  C.Return(R);
end;

{ The four methods readAs... are all this one. The code of the member says which. }
procedure StartReading(C: TCall);
var
  R: TFileReader;
  T: TReadTask;
begin
  R := TFileReader(C.This);
  if R.State = 1 then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The object is already busy reading Blobs.');
    Exit;
  end;
  Inc(R.FRound);
  R.State := 1;
  R.Answer := NullValue;
  R.Error := nil;
  T := TReadTask.Create;
  T.Reader := R;
  T.Blob := TBlob(C.Obj(0));
  T.Round := R.FRound;
  T.Code := C.Member.Code;
  T.Encoding := 'UTF-8';
  if (C.Count > 1) and C.Has(1) then
    T.Encoding := RawByteString(C.Text(1));
  PostTask(T);
end;

{ reader.abort() }
procedure AbortReading(C: TCall);
var
  R: TFileReader;
begin
  R := TFileReader(C.This);
  R.Answer := NullValue;
  if R.State <> 1 then
    Exit;
  Inc(R.FRound);
  R.State := 2;
  R.Error := TDOMException.Create(TDOMExceptionCode.kAbortError,
    'An ongoing operation was aborted, typically with a call to abort().');
  FireProgress(R, 'abort', 0, 0, False);
  if R.State <> 1 then
    FireProgress(R, 'loadend', 0, 0, False);
end;

procedure ReaderState(C: TCall); begin C.ReturnInt(TFileReader(C.This).State); end;
procedure ReaderResult(C: TCall); begin C.ReturnValue(TFileReader(C.This).Answer); end;
procedure ReaderError(C: TCall); begin C.Return(TFileReader(C.This).Error); end;

{ --- addresses of blobs --- }

type
  { All addresses that URL.createObjectURL has made. They keep the blobs alive until they are taken back. }
  TBlobUrls = class(TGarbageCollected)
  public
    Urls: array of RawByteString;
    Blobs: array of TBlob;
    Windows: array of TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  BlobUrls: TPersistent<TBlobUrls>;
  UrlCount: LongInt;

procedure TBlobUrls.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Blobs) do
  begin
    Visitor.Trace(Blobs[I]);
    Visitor.Trace(Windows[I]);
  end;
end;

{ The number of an address in the list, or -1. }
function FindUrl(const Url: RawByteString): LongInt;
var
  I: LongInt;
begin
  if BlobUrls.Obj <> nil then
    for I := High(BlobUrls.Obj.Urls) downto 0 do
      if BlobUrls.Obj.Urls[I] = Url then
        Exit(I);
  Result := -1;
end;

{ URL.createObjectURL(): an address that nobody else has. It says which origin made it. }
procedure MakeUrl(C: TCall);
const
  kDigits: RawByteString = '0123456789abcdef';
var
  W: TDOMWindow;
  S: RawByteString;
  I, N: LongInt;
begin
  W := WindowOfRealm(C.Realm);
  if not (C.Obj(0) is TBlob) then
  begin
    { a MediaSource: there are none here }
    C.ReturnText('');
    Exit;
  end;
  if BlobUrls.Obj = nil then
    BlobUrls.Obj := TBlobUrls.Create;
  Inc(UrlCount);
  S := '';
  for I := 0 to 7 do
    S := kDigits[(LongWord(UrlCount) shr (4 * I)) and 15 + 1] + S;
  { It looks like the UUID that other browsers use, but only counts up. }
  S := 'blob:' + RawByteString(W.Origin) + '/' + S + '-0000-4000-8000-0b1a15e00000';
  N := Length(BlobUrls.Obj.Urls);
  SetLength(BlobUrls.Obj.Urls, N + 1);
  SetLength(BlobUrls.Obj.Blobs, N + 1);
  SetLength(BlobUrls.Obj.Windows, N + 1);
  BlobUrls.Obj.Urls[N] := S;
  BlobUrls.Obj.Blobs[N] := TBlob(C.Obj(0));
  BlobUrls.Obj.Windows[N] := W;
  C.ReturnText(UnicodeString(S));
end;

{ URL.revokeObjectURL(): an address that is not known is no error. }
procedure RevokeUrl(C: TCall);
var
  I: LongInt;
begin
  I := FindUrl(UTF8Encode(C.Text(0)));
  if I < 0 then
    Exit;
  Delete(BlobUrls.Obj.Urls, I, 1);
  Delete(BlobUrls.Obj.Blobs, I, 1);
  Delete(BlobUrls.Obj.Windows, I, 1);
end;

{ What the fetcher asks for a blob: address. The part behind the # does not matter. }
function FetchBlob(const Url: TGURL; out Answer: TFetched): Boolean;
var
  I: LongInt;
  U: TGURL;
begin
  Answer := Default(TFetched);
  U := Url;
  if U.HasRef then
    U := U.GetWithoutRef;
  I := FindUrl(U.Spec);
  if I < 0 then
    Exit(False);
  Answer.Status := 200;
  Answer.StatusText := 'OK';
  Answer.Url := Url;
  Answer.Body := BlobUrls.Obj.Blobs[I].Data;
  AddHeader(Answer.Headers, 'Content-Type', RawByteString(BlobUrls.Obj.Blobs[I].MimeType));
  Result := True;
end;

{ Of structured clones: a new object with the same data. Data are never changed, so they are shared. }
function CloneFile(Obj: TScriptWrappable): TScriptWrappable;
var
  I: LongInt;
begin
  Result := nil;
  if Obj is TFile then
  begin
    Result := TFile.Create(TFile(Obj).Data, TFile(Obj).Name, TFile(Obj).MimeType, TFile(Obj).LastModified);
    TFile(Result).RelativePath := TFile(Obj).RelativePath;
  end
  else if Obj is TBlob then
    Result := TBlob.Create(TBlob(Obj).Data, TBlob(Obj).MimeType)
  else if Obj is TFileList then
  begin
    Result := TFileList.Create;
    for I := 0 to High(TFileList(Obj).Files) do
      TFileList(Result).Add(TFile(CloneFile(TFileList(Obj).Files[I])));
  end;
end;

{ --- as bytes, for a page in another process --- }

const
  kFiles = 'files';

procedure PutPart(var Bytes: RawByteString; const Part: RawByteString);
var
  Size: Int64;
  Before: SizeInt;
begin
  Size := Length(Part);
  Before := Length(Bytes);
  SetLength(Bytes, Before + SizeOf(Size) + Size);
  Move(Size, Bytes[Before + 1], SizeOf(Size));
  if Size > 0 then
    Move(Part[1], Bytes[Before + 1 + SizeOf(Size)], Size);
end;

{ False if the bytes end before that. They may come from a process that means no good. }
function TakePart(const Bytes: RawByteString; var At_: SizeInt; out Part: RawByteString): Boolean;
var
  Size: Int64;
begin
  Part := '';
  if Length(Bytes) - At_ < SizeOf(Size) then
    Exit(False);
  Move(Bytes[At_ + 1], Size, SizeOf(Size));
  Inc(At_, SizeOf(Size));
  Result := (Size >= 0) and (Size <= Length(Bytes) - At_);
  if not Result then
    Exit;
  Part := Copy(Bytes, At_ + 1, Size);
  Inc(At_, Size);
end;

{ First what it is (a blob, a file, or a list of files), then for each one its texts, its time and its data. }
function PackBlob(Obj: TScriptWrappable; out Name, Bytes: RawByteString): Boolean;
var
  F: TFile;

  procedure PutBlob(B: TBlob);
  var
    Time: RawByteString;
  begin
    PutPart(Bytes, UTF8Encode(B.MimeType));
    PutPart(Bytes, B.Data);
    if not (B is TFile) then
      Exit;
    PutPart(Bytes, UTF8Encode(TFile(B).Name));
    PutPart(Bytes, UTF8Encode(TFile(B).RelativePath));
    SetString(Time, PAnsiChar(@TFile(B).LastModified), SizeOf(Double));
    PutPart(Bytes, Time);
  end;

begin
  Name := kFiles;
  Bytes := '';
  Result := True;
  if Obj is TFileList then
  begin
    PutPart(Bytes, 'list');
    for F in TFileList(Obj).Files do
      PutBlob(F);
  end
  else if Obj is TFile then
  begin
    PutPart(Bytes, 'file');
    PutBlob(TFile(Obj));
  end
  else if Obj is TBlob then
  begin
    PutPart(Bytes, 'blob');
    PutBlob(TBlob(Obj));
  end
  else
    Result := False;
end;

function UnpackBlob(const Bytes: RawByteString): TScriptWrappable;
var
  Kind, MimeType, Data, FileName_, Path, Time: RawByteString;
  At_: SizeInt;
  Stamp: Double;
  F: TFile;
begin
  Result := nil;
  At_ := 0;
  if not TakePart(Bytes, At_, Kind) then
    Exit;
  if Kind = 'list' then
    Result := TFileList.Create;
  while At_ < Length(Bytes) do
  begin
    if not TakePart(Bytes, At_, MimeType) or not TakePart(Bytes, At_, Data) then
      Exit(nil);
    if Kind = 'blob' then
      Exit(TBlob.Create(Data, UTF8Decode(MimeType)));
    if not TakePart(Bytes, At_, FileName_) or not TakePart(Bytes, At_, Path) or not TakePart(Bytes, At_, Time) or
      (Length(Time) <> SizeOf(Stamp)) then
      Exit(nil);
    Move(Time[1], Stamp, SizeOf(Stamp));
    F := TFile.Create(Data, UTF8Decode(FileName_), UTF8Decode(MimeType), Stamp);
    F.RelativePath := UTF8Decode(Path);
    if Result = nil then
      Exit(F);
    TFileList(Result).Add(F);
  end;
end;

function CloneBlob(Obj: TScriptWrappable; Target: TRealm): TScriptWrappable;
begin
  Result := CloneFile(Obj);
end;

procedure RegisterBlobs;
var
  S: PSpecialHandlers;
begin
  Method(Blob_constructor, NewBlob);
  Getter(Blob_size, BlobSize);
  Getter(Blob_type, BlobTypeText);
  Method(Blob_slice, SliceBlob);
  Method(Blob_text, BlobText);
  Method(Blob_stream, BlobStream);
  Method(Blob_arrayBuffer, BlobBuffer);
  Method(Blob_bytes, BlobBytes);
  Method(File_constructor, NewFile);
  Getter(File_name, FileName);
  Getter(File_lastModified, FileTime);
  Getter(File_webkitRelativePath, FilePath);
  Getter(FileList_length, GetLength);
  Method(FileList_item, GetItem);
  S := SpecialHandlers(iFileList);
  S.Length := ListLength;
  S.Item := GetItem;
  Method(FileReader_constructor, NewReader);
  Getter(FileReader_readyState, ReaderState);
  Getter(FileReader_result, ReaderResult);
  Getter(FileReader_error, ReaderError);
  Method(FileReader_abort, AbortReading);
  Method(FileReader_readAsArrayBuffer, StartReading);
  Method(FileReader_readAsBinaryString, StartReading);
  Method(FileReader_readAsDataURL, StartReading);
  Method(FileReader_readAsText, StartReading);
  Method(URL_createObjectURL, MakeUrl);
  Method(URL_revokeObjectURL, RevokeUrl);
  OnFetchBlob := FetchBlob;
  AddCloner(CloneBlob);
  AddPacker(PackBlob, kFiles, UnpackBlob);
end;

end.
