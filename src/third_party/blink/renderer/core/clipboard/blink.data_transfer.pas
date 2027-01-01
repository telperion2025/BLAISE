{ blink.data_transfer - what somebody drags, or copies and pastes, as scripts see it. After Chromium 150's
  core/clipboard/: data_transfer.*, data_transfer_item.*, data_transfer_item_list.*, data_object.*, data_object_item.*
  and clipboard_utilities.*.
  Copyright (C) 2006-2013 Apple Inc., 2008-2013 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE, and licences/blink-apple.txt.

  What is different here: there is no clipboard of a system yet, only what a page drags or a script makes itself. No
  picture of what is dragged is made. }
unit blink.data_transfer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  blink.blob, blink.dom, blink.heap, blink.script_wrappable, blink.v8_binding, v8.objects;

type
  { one thing of what is dragged: a text of some type, or a file }
  TDataItem = class(TGarbageCollected)
  public
    ItemType, Text: UnicodeString;
    { nil if it is a text }
    AsFile: TFile;
    { a page may not see the data of a picture of another origin }
    IsHidden: Boolean;
    { it is a picture of the page, not something that a script has made }
    IsOfPage: Boolean;
    constructor Create(const AType, AText: UnicodeString);
    constructor CreateFile(F: TFile);
    procedure Trace(Visitor: TVisitor); override;
  end;

  { all of it. It counts its changes, so that others see that there were some }
  TDataObject = class(TGarbageCollected)
  public
    Items: array of TDataItem;
    Changes: LongInt;
    { what the page that it comes from allows; '' if it does not say so }
    EffectAllowed: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(Item: TDataItem);
    procedure Remove(Index: LongInt);
    { the place of the text of that type, or -1 }
    function Find(const AType: UnicodeString): LongInt;
    procedure SetData(const AType, Text: UnicodeString);
  end;

  TDragOperation = (kCopy, kLink, kMove);
  TDragOperations = set of TDragOperation;

  { what a script may do. kNumb: nothing any more }
  TDataPolicy = (kNumb, kTypesReadable, kReadable, kWritable);

  TDataTransfer = class(TScriptWrappable)
  private
    { What the page under the mouse wants to do with it, and what the page that it comes from lets others do. }
    FDropEffect, FEffectAllowed: UnicodeString;
    FIsDragged: Boolean;
    { made when somebody asks for them }
    FItems: TScriptWrappable;
    FFiles: TFileList;
    FTypes: TTagged;
    { What Data.Changes was when the list of types and that of the files were made. }
    FTypesOf, FFilesOf: LongInt;
  public
    Data: TDataObject;
    Policy: TDataPolicy;
    constructor Create(AData: TDataObject; APolicy: TDataPolicy; IsDragged: Boolean = True);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function CanReadTypes: Boolean;
    function CanReadData: Boolean;
    function CanWriteData: Boolean;
    { nobody has said what is to happen }
    function HasDropEffect: Boolean;
    procedure SetDropEffect(const Effect: UnicodeString);
    procedure SetEffectAllowed(const Effect: UnicodeString);
    { what is usual with EffectAllowed }
    procedure SetUsualDropEffect;
    procedure ResetDropEffect;
    { [] if it is none }
    function DropOperation: TDragOperations;
    function AllowedOperations: TDragOperations;
    { of the page that it comes from, seen by another }
    procedure SetAllowed(Operations: TDragOperations);
    property DropEffect: UnicodeString read FDropEffect;
    property EffectAllowed: UnicodeString read FEffectAllowed;
  end;

const
  kEveryOperation = [TDragOperation.kCopy, TDragOperation.kLink, TDragOperation.kMove];
  kPlainText = 'text/plain';
  kUriList = 'text/uri-list';
  kHtmlText = 'text/html';

{ none, copy, link or move }
function NameOf(Operations: TDragOperations): UnicodeString;
procedure RegisterDataTransfer;

implementation

uses
  SysUtils, blink.dom_window, blink.event_loop, blink.idl, blink.local_frame, blink.string_functions, url.gurl,
    url.origin,
  base.strings.string_view, v8.js_objects, v8.roots;

type
  { dataTransfer.items }
  TItemList = class(TScriptWrappable)
  public
    Owner: TDataTransfer;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { One of these items, as a script sees it. }
  TTransferItem = class(TScriptWrappable)
  public
    Owner: TDataTransfer;
    Item: TDataItem;
    constructor Create(AOwner: TDataTransfer; AItem: TDataItem);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { gives a text to a function of a script }
  TTextTask = class(TTask)
  public
    Realm: TRealm;
    Function_: TTagged;
    Text: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

{ --- the data --- }

{ A text of this type. }
constructor TDataItem.Create(const AType, AText: UnicodeString);
begin
  inherited Create;
  ItemType := AType;
  Text := AText;
end;

{ A file, whose type is that of the file. }
constructor TDataItem.CreateFile(F: TFile);
begin
  inherited Create;
  ItemType := F.MimeType;
  AsFile := F;
end;

procedure TDataItem.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(AsFile);
end;

procedure TDataObject.Trace(Visitor: TVisitor);
var
  Item: TDataItem;
begin
  inherited Trace(Visitor);
  for Item in Items do
    Visitor.Trace(Item);
end;

{ Each change is counted. }
procedure TDataObject.Add(Item: TDataItem);
begin
  SetLength(Items, Length(Items) + 1);
  Items[High(Items)] := Item;
  Inc(Changes);
end;

procedure TDataObject.Remove(Index: LongInt);
begin
  Delete(Items, Index, 1);
  Inc(Changes);
end;

{ There is at most one text of each type. }
function TDataObject.Find(const AType: UnicodeString): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Items) do
    if (Items[I].AsFile = nil) and (Items[I].ItemType = AType) then
      Exit(I);
  Result := -1;
end;

{ A text of the same type is replaced, but the new one comes at the end. }
procedure TDataObject.SetData(const AType, Text: UnicodeString);
begin
  if Find(AType) >= 0 then
    Remove(Find(AType));
  Add(TDataItem.Create(AType, Text));
end;

{ --- what is to happen with them --- }

{ From a word of effectAllowed or dropEffect. False if there is no such word. }
function OperationsOf(const Effect: UnicodeString; out Operations: TDragOperations): Boolean;
begin
  Result := True;
  Operations := [];
  if (Effect = 'uninitialized') or (Effect = 'all') then
    Operations := kEveryOperation
  else if Effect = 'copy' then
    Operations := [TDragOperation.kCopy]
  else if Effect = 'link' then
    Operations := [TDragOperation.kLink]
  else if Effect = 'move' then
    Operations := [TDragOperation.kMove]
  else if Effect = 'copyLink' then
    Operations := [TDragOperation.kCopy, TDragOperation.kLink]
  else if Effect = 'copyMove' then
    Operations := [TDragOperation.kCopy, TDragOperation.kMove]
  else if Effect = 'linkMove' then
    Operations := [TDragOperation.kLink, TDragOperation.kMove]
  else
    Result := Effect = 'none';
end;

{ And back to the word. }
function NameOf(Operations: TDragOperations): UnicodeString;
begin
  if Operations = kEveryOperation then
    Result := 'all'
  else if Operations = [TDragOperation.kCopy, TDragOperation.kMove] then
    Result := 'copyMove'
  else if Operations = [TDragOperation.kLink, TDragOperation.kMove] then
    Result := 'linkMove'
  else if Operations = [TDragOperation.kCopy, TDragOperation.kLink] then
    Result := 'copyLink'
  else if Operations = [TDragOperation.kMove] then
    Result := 'move'
  else if Operations = [TDragOperation.kCopy] then
    Result := 'copy'
  else if Operations = [TDragOperation.kLink] then
    Result := 'link'
  else
    Result := 'none';
end;

{ Policy says what a script may do with it in this event: only at the start of dragging may it write, and only at the
  end read. IsDragged is false for what a script has made, or for copy and paste. }
constructor TDataTransfer.Create(AData: TDataObject; APolicy: TDataPolicy; IsDragged: Boolean);
begin
  inherited Create;
  Data := AData;
  Policy := APolicy;
  FIsDragged := IsDragged;
  FEffectAllowed := 'uninitialized';
  FTypesOf := -1;
  FFilesOf := -1;
end;

procedure TDataTransfer.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Data);
  Visitor.Trace(FItems);
  Visitor.Trace(FFiles);
  Visitor.TraceValue(FTypes);
end;

function TDataTransfer.IdlInterface: LongInt;
begin
  Result := iDataTransfer;
end;

{ While something is dragged over a page, that may only know of what types it is. }
function TDataTransfer.CanReadTypes: Boolean;
begin
  Result := Policy <> TDataPolicy.kNumb;
end;

{ Not before it is dropped. }
function TDataTransfer.CanReadData: Boolean;
begin
  Result := Policy in [TDataPolicy.kReadable, TDataPolicy.kWritable];
end;

{ Only the page that it comes from. }
function TDataTransfer.CanWriteData: Boolean;
begin
  Result := Policy = TDataPolicy.kWritable;
end;

function TDataTransfer.HasDropEffect: Boolean;
begin
  Result := FDropEffect <> '';
end;

{ Other words are passed over, as is all of this if nothing is dragged. }
procedure TDataTransfer.SetDropEffect(const Effect: UnicodeString);
begin
  if FIsDragged and ((Effect = 'none') or (Effect = 'copy') or (Effect = 'link') or (Effect = 'move')) then
    FDropEffect := Effect;
end;

{ Kept with the data, too, as the page that it is dropped on has another TDataTransfer. }
procedure TDataTransfer.SetEffectAllowed(const Effect: UnicodeString);
var
  Operations: TDragOperations;
begin
  if not FIsDragged or not CanWriteData or not OperationsOf(Effect, Operations) then
    Exit;
  FEffectAllowed := Effect;
  Data.EffectAllowed := Effect;
end;

{ What happens if no script says anything: move if that may be, but copy if all may be. }
procedure TDataTransfer.SetUsualDropEffect;
var
  Operations: TDragOperations;
begin
  Operations := AllowedOperations;
  if Operations = kEveryOperation then
    SetDropEffect('copy')
  else if TDragOperation.kMove in Operations then
    SetDropEffect('move')
  else if TDragOperation.kCopy in Operations then
    SetDropEffect('copy')
  else if TDragOperation.kLink in Operations then
    SetDropEffect('link')
  else
    SetDropEffect('none');
end;

procedure TDataTransfer.ResetDropEffect;
begin
  FDropEffect := '';
end;

{ The word as a set. [] if it is none. }
function TDataTransfer.DropOperation: TDragOperations;
begin
  OperationsOf(FDropEffect, Result);
end;

function TDataTransfer.AllowedOperations: TDragOperations;
begin
  OperationsOf(FEffectAllowed, Result);
end;

{ Of the page that it comes from, seen by another. }
procedure TDataTransfer.SetAllowed(Operations: TDragOperations);
begin
  if Data.EffectAllowed <> '' then
    FEffectAllowed := Data.EffectAllowed
  else
    FEffectAllowed := NameOf(Operations);
end;

{ --- the lists and their items --- }

procedure TItemList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Owner);
end;

function TItemList.IdlInterface: LongInt;
begin
  Result := iDataTransferItemList;
end;

constructor TTransferItem.Create(AOwner: TDataTransfer; AItem: TDataItem);
begin
  inherited Create;
  Owner := AOwner;
  Item := AItem;
end;

procedure TTransferItem.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Owner);
  Visitor.Trace(Item);
end;

function TTransferItem.IdlInterface: LongInt;
begin
  Result := iDataTransferItem;
end;

procedure TTextTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.TraceValue(Function_);
end;

{ The page may have gone meanwhile. }
procedure TTextTask.Run;
begin
  if (WindowOfRealm(Realm) <> nil) and WindowOfRealm(Realm).MayRunScripts then
    CallAndReport(Realm, Function_, UndefinedValue, [NewText(Text)]);
end;

{ --- for scripts --- }

{ The object that the script has called. }
function Transfer(C: TCall): TDataTransfer; inline;
begin
  Result := TDataTransfer(C.This);
end;

{ Text and url are short names of old for two of the types. IsUrl: the script wants the first address and not the list.
  }
function UsualType(const Text: UnicodeString; out IsUrl: Boolean): UnicodeString;
begin
  Result := ToAsciiLowerString(UnicodeString(Trim(Text)));
  IsUrl := Result = 'url';
  if IsUrl then
    Result := kUriList
  else if (Result = 'text') or (Copy(Result, 1, 11) = 'text/plain;') then
    Result := kPlainText;
end;

{ The first one of a list that has a line for each. Lines with a # at their start are comments. }
function FirstUrl(const List: UnicodeString): UnicodeString;
var
  Line: UnicodeString;
  Start, Stop: LongInt;
  Url: TGURL;
begin
  Start := 1;
  while Start <= Length(List) do
  begin
    Stop := Start;
    while (Stop <= Length(List)) and (List[Stop] <> #10) do
      Inc(Stop);
    Line := UnicodeString(Trim(Copy(List, Start, Stop - Start)));
    Start := Stop + 1;
    if (Line = '') or (Line[1] = '#') then
      Continue;
    Url := TGURL.Create(SV(Line));
    if Url.IsValid then
      Exit(UTF8Decode(Url.Spec));
  end;
  Result := '';
end;

{ new DataTransfer(), which a script can fill for events that it makes itself. }
procedure NewTransfer(C: TCall);
var
  T: TDataTransfer;
begin
  T := TDataTransfer.Create(TDataObject.Create, TDataPolicy.kWritable, False);
  T.FDropEffect := 'none';
  T.FEffectAllowed := 'none';
  C.Return(T);
end;

{ dropEffect or effectAllowed }
procedure GetEffect(C: TCall);
begin
  if C.Member.Code = DataTransfer_effectAllowed then
    C.ReturnText(Transfer(C).EffectAllowed)
  else if Transfer(C).HasDropEffect then
    C.ReturnText(Transfer(C).DropEffect)
  else
    C.ReturnText('none');
end;

{ The same two for writing. }
procedure SetEffect(C: TCall);
begin
  if C.Member.Code = DataTransfer_effectAllowed then
    Transfer(C).SetEffectAllowed(C.Text(0))
  else
    Transfer(C).SetDropEffect(C.Text(0));
end;

{ Always the same object. }
procedure GetItems(C: TCall);
begin
  if Transfer(C).FItems = nil then
  begin
    Transfer(C).FItems := TItemList.Create;
    TItemList(Transfer(C).FItems).Owner := Transfer(C);
  end;
  C.Return(Transfer(C).FItems);
end;

{ All types, with the word Files if there are any. The array is made anew only if something has changed. }
procedure GetTypes(C: TCall);
var
  T: TDataTransfer;
  Texts: array of UnicodeString;
  Item: TDataItem;
  HasFiles: Boolean;
begin
  T := Transfer(C);
  if (T.FTypesOf <> T.Data.Changes) or not T.CanReadTypes then
  begin
    HasFiles := False;
    if T.CanReadTypes then
      for Item in T.Data.Items do
        if Item.AsFile <> nil then
          HasFiles := True
        else
        begin
          SetLength(Texts, Length(Texts) + 1);
          Texts[High(Texts)] := Item.ItemType;
        end;
    if HasFiles then
    begin
      SetLength(Texts, Length(Texts) + 1);
      Texts[High(Texts)] := 'Files';
    end;
    T.FTypes := FrozenTexts(C.Realm, Texts);
    T.FTypesOf := T.Data.Changes;
  end;
  C.ReturnValue(T.FTypes);
end;

{ The list stays the same object, but what is in it depends on whether the script may see it now. }
procedure GetFiles(C: TCall);
var
  T: TDataTransfer;
  Item: TDataItem;
begin
  T := Transfer(C);
  if T.FFiles = nil then
    T.FFiles := TFileList.Create;
  if not T.CanReadData then
    T.FFiles.Files := nil
  else if T.FFilesOf <> T.Data.Changes then
  begin
    T.FFiles.Files := nil;
    for Item in T.Data.Items do
      if (Item.AsFile <> nil) and not Item.IsHidden then
        T.FFiles.Add(Item.AsFile);
    T.FFilesOf := T.Data.Changes;
  end;
  C.Return(T.FFiles);
end;

{ Of one type, or of all texts. Files stay. }
procedure ClearData(C: TCall);
var
  T: TDataTransfer;
  I: LongInt;
  IsUrl: Boolean;
begin
  T := Transfer(C);
  if not T.CanWriteData then
    Exit;
  if C.Has(0) then
  begin
    I := T.Data.Find(UsualType(C.Text(0), IsUrl));
    if I >= 0 then
      T.Data.Remove(I);
  end
  else
    for I := High(T.Data.Items) downto 0 do
      if T.Data.Items[I].AsFile = nil then
        T.Data.Remove(I);
end;

{ '' if there is none, or if the script may not see it. }
procedure GetData(C: TCall);
var
  T: TDataTransfer;
  I: LongInt;
  IsUrl: Boolean;
  Text: UnicodeString;
begin
  T := Transfer(C);
  Text := '';
  if T.CanReadData then
  begin
    I := T.Data.Find(UsualType(C.Text(0), IsUrl));
    if I >= 0 then
      Text := T.Data.Items[I].Text;
    if IsUrl then
      Text := FirstUrl(Text);
  end;
  C.ReturnText(Text);
end;

{ Does nothing if it may not write. }
procedure SetData(C: TCall);
var
  IsUrl: Boolean;
begin
  if Transfer(C).CanWriteData then
    Transfer(C).Data.SetData(UsualType(C.Text(0), IsUrl), C.Text(1));
end;

{ There is no picture of what is dragged, so the script may say what it likes. }
procedure SetDragImage(C: TCall);
begin
end;

{ What the list belongs to. }
function ListOwner(C: TCall): TDataTransfer; inline;
begin
  Result := TItemList(C.This).Owner;
end;

{ A script that may not know the types sees an empty list. }
function LengthOfList(Obj: TScriptWrappable): LongWord;
begin
  if TItemList(Obj).Owner.CanReadTypes then
    Result := Length(TItemList(Obj).Owner.Data.Items)
  else
    Result := 0;
end;

procedure GetLength(C: TCall); begin C.ReturnInt(LengthOfList(C.This)); end;

{ items[0] }
procedure GetItem(C: TCall);
begin
  if C.Int(0) < LengthOfList(C.This) then
    C.Return(TTransferItem.Create(ListOwner(C), ListOwner(C).Data.Items[C.Int(0)]))
  else
    C.ReturnNull;
end;

{ items.add(): a file, or a text with its type, but only one of each type. }
procedure AddItem(C: TCall);
var
  T: TDataTransfer;
  Item: TDataItem;
begin
  T := ListOwner(C);
  if not T.CanWriteData then
  begin
    C.ReturnNull;
    Exit;
  end;
  if C.Obj(0) is TFile then
    Item := TDataItem.CreateFile(TFile(C.Obj(0)))
  else
  begin
    if T.Data.Find(C.Text(1)) >= 0 then
    begin
      C.Throw(TDOMExceptionCode.kNotSupportedError, 'An item already exists for type ''' + C.Text(1) +
        '''.');
      Exit;
    end;
    Item := TDataItem.Create(C.Text(1), C.Text(0));
  end;
  T.Data.Add(Item);
  C.Return(TTransferItem.Create(T, Item));
end;

{ items.remove() }
procedure RemoveItem(C: TCall);
begin
  if not ListOwner(C).CanWriteData then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The list is not writable.')
  else if C.Int(0) < Length(ListOwner(C).Data.Items) then
    ListOwner(C).Data.Remove(C.Int(0));
end;

{ items.clear(): the files, too. }
procedure ClearItems(C: TCall);
begin
  if ListOwner(C).CanWriteData and (ListOwner(C).Data.Items <> nil) then
  begin
    ListOwner(C).Data.Items := nil;
    Inc(ListOwner(C).Data.Changes);
  end;
end;

{ item.kind and item.type }
procedure GetKind(C: TCall);
var
  T: TTransferItem;
begin
  T := TTransferItem(C.This);
  if not T.Owner.CanReadTypes then
    C.ReturnText('')
  else if C.Member.Code = DataTransferItem_type then
    C.ReturnText(T.Item.ItemType)
  else if T.Item.AsFile <> nil then
    C.ReturnText('file')
  else
    C.ReturnText('string');
end;

{ item.getAsFile() }
procedure GetAsFile(C: TCall);
var
  T: TTransferItem;
begin
  T := TTransferItem(C.This);
  if T.Owner.CanReadData and not T.Item.IsHidden then
    C.Return(T.Item.AsFile)
  else
    C.ReturnNull;
end;

{ item.getAsString(): calls the function in a task, never at once. }
procedure GetAsString(C: TCall);
var
  T: TTransferItem;
  Task: TTextTask;
begin
  T := TTransferItem(C.This);
  if not T.Owner.CanReadData or C.IsNull(0) or (T.Item.AsFile <> nil) then
    Exit;
  Task := TTextTask.Create;
  Task.Realm := C.Realm;
  Task.Function_ := C.Value(0);
  Task.Text := T.Item.Text;
  PostTask(Task);
end;

procedure RegisterDataTransfer;
begin
  Method(DataTransfer_constructor, NewTransfer);
  Attribute(DataTransfer_dropEffect, GetEffect, SetEffect);
  Attribute(DataTransfer_effectAllowed, GetEffect, SetEffect);
  Getter(DataTransfer_items, GetItems);
  Getter(DataTransfer_types, GetTypes);
  Getter(DataTransfer_files, GetFiles);
  Method(DataTransfer_clearData, ClearData);
  Method(DataTransfer_getData, GetData);
  Method(DataTransfer_setData, SetData);
  Method(DataTransfer_setDragImage, SetDragImage);
  Getter(DataTransferItemList_length, GetLength);
  Method(DataTransferItemList_add, AddItem);
  Method(DataTransferItemList_remove, RemoveItem);
  Method(DataTransferItemList_clear, ClearItems);
  SpecialHandlers(iDataTransferItemList).Length := LengthOfList;
  SpecialHandlers(iDataTransferItemList).Item := GetItem;
  Getter(DataTransferItem_kind, GetKind);
  Getter(DataTransferItem_type, GetKind);
  Method(DataTransferItem_getAsFile, GetAsFile);
  Method(DataTransferItem_getAsString, GetAsString);
end;

end.
