{ v8.js_list_format - Intl.ListFormat: several strings in a row, as a language writes them. After Chromium 150's
  v8/src/objects/js-list-format.cc and StringListFromIterable of v8/src/builtins/iterator.tq. Copyright 2018 the V8
  project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.js_list_format;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$modeswitch nestedprocvars}

interface

uses
  v8.builtins, v8.objects;

function ListFormatConstructor(const A: TArguments): TTagged;
function ListFormatResolvedOptions(const A: TArguments): TTagged;
function ListFormatFormat(const A: TArguments): TTagged;
function ListFormatFormatToParts(const A: TArguments): TTagged;

implementation

uses
  icu.listformatter, icu.number_format, icu.uloc, v8.contexts, v8.intl_objects, v8.isolate, v8.iterator,
  v8.js_number_format, v8.js_objects, v8.message_template, v8.object_, v8.option_utils, v8.roots, v8.string_;

const
  kName = 'Intl.ListFormat';
  kKinds: array[0..2] of PAnsiChar = ('conjunction', 'disjunction', 'unit');
  kWidths: array[0..2] of PAnsiChar = ('long', 'short', 'narrow');

type
  PListFormatData = ^TListFormatData;
  TListFormatData = record
    Header: TIntlHeader;
    Kind: TListKind;
    Width: TListWidth;
  end;

function ListFormatConstructor(const A: TArguments): TTagged;
var
  Map, Requested, Options: TTagged;
  D: TListFormatData;
  R: TResolvedLocale;
begin
  Map := MapForNew(A, kName, True);
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(A[0]);
  Options := GetOptionsObject(A[1]);
  ReadLocaleMatcher(Options, kName);
  ResolveLocale(Requested, TLocaleData.kLists, [], R);
  SetHeader(D.Header, TIntlKind.kListFormat, R);
  D.Kind := TListKind(GetStringOption(Options, 'type', kName, kKinds, 0));
  D.Width := TListWidth(GetStringOption(Options, 'style', kName, kWidths, 0));
  Result := NewIntlObject(Map, D, SizeOf(D));
end;

function ListFormatResolvedOptions(const A: TArguments): TTagged;
var
  D: PListFormatData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kListFormat, 'Intl.ListFormat.prototype.resolvedOptions');
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Header.Locale);
  AddText(Result, 'type', kKinds[Ord(D.Kind)]);
  AddText(Result, 'style', kWidths[Ord(D.Width)]);
end;

{ the values that V gives, all of which must be strings. A FIXED_ARRAY, or an empty one for undefined }
function StringList(V: TTagged): TTagged;
var
  List: TTagged;
  Count: LongInt;

  { what is thrown here closes the iterator }
  procedure Add(Value: TTagged);
  begin
    if not IsString(Value) then
      ThrowTypeError(TMessageTemplate.kIterableYieldedNonString, Value);
    if Count = FixedArray(List).Length then
      List := CopyFixedArray(List, Count, 2 * Count + 8);
    FixedArray(List).Items[Count] := Value;
    Inc(Count);
  end;

begin
  List := NewFixedArray(0);
  Count := 0;
  if V <> UndefinedValue then
    ForEachIn(V, Add);
  Result := CopyFixedArray(List, Count, Count);
end;

{ does not throw }
function PiecesOf(const D: TListFormatData; List: TTagged): TParts;
var
  F: TListFormatter;
  Items: array of UnicodeString;
  I: LongInt;
begin
  Items := nil;
  SetLength(Items, FixedArray(List).Length);
  for I := 0 to High(Items) do
    Items[I] := ToUnicodeString(FixedArray(List).Items[I]);
  F.Open(D.Header.DataName, D.Kind, D.Width);
  Result := F.Format(Items);
end;

function ListText(const D: TListFormatData; List: TTagged): TTagged;
begin
  Result := StringFromUnicode(JoinParts(PiecesOf(D, List)));
end;

function ListParts(const D: TListFormatData; List: TTagged): TTagged;
var
  Parts: TParts;
  I: LongInt;
begin
  Parts := PiecesOf(D, List);
  Result := NewParts(Length(Parts));
  for I := 0 to High(Parts) do
    SetPart(Result, I, NewPart(NameOfField(Parts[I].Field), Parts[I].Text));
end;

function ListFormatFormat(const A: TArguments): TTagged;
begin
  CheckIntl(A.Receiver, TIntlKind.kListFormat, 'Intl.ListFormat.prototype.format');
  Result := StringList(A[0]);
  Result := ListText(PListFormatData(IntlData(A.Receiver))^, Result);
end;

function ListFormatFormatToParts(const A: TArguments): TTagged;
begin
  CheckIntl(A.Receiver, TIntlKind.kListFormat, 'Intl.ListFormat.prototype.formatToParts');
  Result := StringList(A[0]);
  Result := ListParts(PListFormatData(IntlData(A.Receiver))^, Result);
end;

end.
