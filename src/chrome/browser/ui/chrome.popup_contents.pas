{ chrome.popup_contents - what stands in the lists and menus that the browser shows on top of a page. In place of
  Chromium 150's third_party/blink/renderer/core/html/forms/internal_popup_menu.cc, color_chooser_popup_ui_controller.*,
  components/renderer_context_menu/ and chrome/browser/file_select_helper.*. Copyright 2012 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit chrome.popup_contents;

{$mode delphi}{$H+}

interface

uses
  blink.dom, blink.form_state, chrome.popup;

type
  { what one can do with the thing under the mouse }
  TMenuTarget = record
    { of a link and of a picture around that place. '' for none }
    Link, Image: UnicodeString;
    { somebody may write there; something is marked }
    IsWritable, HasMarked: Boolean;
    CanGoBack, CanGoForward, CanUndo, CanRedo: Boolean;
  end;

{ The choices of a list. The value of each is its number, counted from 0 }
function ItemsOfList(Select: THTMLSelectElement): TPopupItems;
{ and back from the number to the option }
function OptionOfList(Select: THTMLSelectElement; const Number: UnicodeString): THTMLOptionElement;
{ The menu for the right button. The values are the words back, forward, reload, link, copylink, image, copyimage, undo,
  redo, cut, copy, paste and all }
function ItemsOfMenu(const Target: TMenuTarget): TPopupItems;
{ colours to choose from. Current is as an input of the type color has it }
function ItemsOfColors(const Current: UnicodeString): TPopupItems;
{ The files and folders in a folder. The value of a folder ends with a slash }
{ Chosen: the files that somebody has taken already, with their folders. They have a mark, and there is a line to end
  with, whose value is './' }
function ItemsOfFolder(const Folder: RawByteString; const Chosen: array of RawByteString): TPopupItems;
{ the folder around that one }
{ with a slash between them }
function FileInFolder(const Folder, Name: RawByteString): RawByteString;
function FolderAround(const Folder: RawByteString): RawByteString;
{ what a link and a picture around an element lead to }
procedure LookAround(Element: TElement; out Link, Image: UnicodeString);

implementation

uses
  SysUtils, base.strings.string_view, blaise.platform, blink.atomic_string, blink.html_image_element,
  blink.html_parser_idioms, blink.qualified_name, blink.string_functions, blink.reflection, url.gurl;

procedure Add(var Items: TPopupItems; const Text, Value: UnicodeString; IsThere: Boolean = True);
var
  Item: TPopupItem;
begin
  Item := Default(TPopupItem);
  Item.Kind := kChoice;
  Item.Text := Text;
  Item.Value := Value;
  Item.IsDisabled := not IsThere;
  Insert(Item, Items, Length(Items));
end;

procedure AddLine(var Items: TPopupItems);
var
  Item: TPopupItem;
begin
  if Items = nil then Exit;
  Item := Default(TPopupItem);
  Item.Kind := kSeparator;
  Insert(Item, Items, Length(Items));
end;

{ Spaces in a row are one, as in the list itself. }
function ShownText(Element: TElement): UnicodeString;
var
  Text: UnicodeString;
  I: SizeInt;
begin
  Text := Element.GetAttribute(TQualifiedName(kLabelAttr)).Text;
  if Text = '' then Text := Element.TextContent;
  Result := '';
  for I := 1 to Length(Text) do
    if not (Text[I] in [#9, #10, #12, #13, ' ']) then Result := Result + Text[I]
    else if (Result <> '') and (Result[Length(Result)] <> ' ') then Result := Result + ' ';
  Result := Trim(Result);
end;

function ItemsOfList(Select: THTMLSelectElement): TPopupItems;
var
  Element, Group: TElement;
  Item: TPopupItem;
  Number: LongInt;
begin
  Result := nil;
  Number := 0;
  Element := NextElement(Select, Select);
  while Element <> nil do
  begin
    Item := Default(TPopupItem);
    Item.Text := ShownText(Element);
    case Element.HTMLTag of
      kOptgroupTag:
        begin
          Item.Kind := kHeading;
          Item.Text := Element.GetAttribute(TQualifiedName(kLabelAttr)).Text;
          Insert(Item, Result, Length(Result));
        end;
      kHrTag:
        begin
          Item.Kind := kSeparator;
          Insert(Item, Result, Length(Result));
        end;
      kOptionTag:
        begin
          Item.Kind := kChoice;
          Item.Value := UnicodeString(IntToStr(Number));
          Item.IsDisabled := not IsEnabled(Element);
          Item.IsSelected := IsSelected(Element);
          Group := Element.ParentElement;
          Item.IsIndented := (Group <> nil) and (Group.HTMLTag = kOptgroupTag);
          Inc(Number);
          { those with the attribute hidden count, but nobody sees them }
          if not Element.HasAttribute(TQualifiedName(kHiddenAttr)) then Insert(Item, Result, Length(Result));
        end;
    end;
    Element := NextElement(Element, Select);
  end;
end;

function OptionOfList(Select: THTMLSelectElement; const Number: UnicodeString): THTMLOptionElement;
var
  Element: TElement;
  Left: LongInt;
begin
  Left := StrToIntDef(Number, -1);
  if Left < 0 then Exit(nil);
  Element := NextOption(Select, Select);
  while (Element <> nil) and (Left > 0) do
  begin
    Element := NextOption(Element, Select);
    Dec(Left);
  end;
  Result := Element as THTMLOptionElement;
end;

function ItemsOfMenu(const Target: TMenuTarget): TPopupItems;
begin
  Result := nil;
  if Target.Link <> '' then
  begin
    Add(Result, 'Open link in new tab', 'link');
    Add(Result, 'Copy link address', 'copylink');
  end;
  if Target.Image <> '' then
  begin
    AddLine(Result);
    Add(Result, 'Open picture in new tab', 'image');
    Add(Result, 'Copy picture address', 'copyimage');
  end;
  if Target.IsWritable then
  begin
    AddLine(Result);
    Add(Result, 'Undo', 'undo', Target.CanUndo);
    Add(Result, 'Redo', 'redo', Target.CanRedo);
    AddLine(Result);
    Add(Result, 'Cut', 'cut', Target.HasMarked);
    Add(Result, 'Copy', 'copy', Target.HasMarked);
    Add(Result, 'Paste', 'paste');
    Add(Result, 'Select all', 'all');
  end
  else if Target.HasMarked then
  begin
    AddLine(Result);
    Add(Result, 'Copy', 'copy');
  end;
  if Result <> nil then Exit;
  Add(Result, 'Back', 'back', Target.CanGoBack);
  Add(Result, 'Forward', 'forward', Target.CanGoForward);
  Add(Result, 'Reload', 'reload');
  AddLine(Result);
  Add(Result, 'Select all', 'all');
  AddLine(Result);
  Add(Result, 'Delete cookies and stored data'#$2026, 'forget');
end;

function ItemsOfColors(const Current: UnicodeString): TPopupItems;
const
  { red, green and blue of twelve colours around the circle, between 0 and 255 }
  kHues: array[0..11, 0..2] of LongInt = ((255, 0, 0), (255, 128, 0), (255, 255, 0), (128, 255, 0), (0, 255, 0),
    (0, 255, 128), (0, 255, 255), (0, 128, 255), (0, 0, 255), (128, 0, 255), (255, 0, 255), (255, 0, 128));
  { how much of black (below) or white (above) is mixed in, in percent }
  kShades: array[0..6] of LongInt = (75, 50, 25, 0, -25, -50, -75);

  procedure AddColor(R, G, B: LongInt);
  var
    Item: TPopupItem;
  begin
    Item := Default(TPopupItem);
    Item.Kind := kChoice;
    Item.Value := '#' + UnicodeString(LowerCase(IntToHex(R, 2) + IntToHex(G, 2) + IntToHex(B, 2)));
    Item.Color := Item.Value;
    Item.IsSelected := Item.Value = Current;
    Insert(Item, Result, Length(Result));
  end;

  function Mixed(Value, Shade: LongInt): LongInt;
  begin
    if Shade >= 0 then Result := Value + (255 - Value) * Shade div 100 else Result := Value * (100 + Shade) div 100;
  end;

var
  I, Shade: LongInt;
begin
  Result := nil;
  { from white to black }
  for I := 0 to 11 do AddColor(255 - I * 255 div 11, 255 - I * 255 div 11, 255 - I * 255 div 11);
  for Shade in kShades do
    for I := 0 to 11 do AddColor(Mixed(kHues[I, 0], Shade), Mixed(kHues[I, 1], Shade), Mixed(kHues[I, 2], Shade));
end;

function FolderAround(const Folder: RawByteString): RawByteString;
begin
  Result := Folder;
  while (Result <> '') and (Result[Length(Result)] <> '/') do SetLength(Result, Length(Result) - 1);
  if Length(Result) > 1 then SetLength(Result, Length(Result) - 1);
  if Result = '' then Result := '/';
end;

function FileInFolder(const Folder, Name: RawByteString): RawByteString;
begin
  Result := Folder;
  if Result <> '/' then Result := Result + '/';
  Result := Result + Name;
end;

function ItemsOfFolder(const Folder: RawByteString; const Chosen: array of RawByteString): TPopupItems;
var
  Path, Other: RawByteString;
  Mark: UnicodeString;
  Names: TPlatformNames;
  Taken: TPlatformName;
  I, J: SizeInt;

  { folders come first, and both by name }
  function IsBefore(const A, B: TPlatformName): Boolean;
  begin
    if A.IsFolder <> B.IsFolder then Exit(A.IsFolder);
    Result := LowerCase(A.Name) < LowerCase(B.Name);
  end;

begin
  Result := nil;
  if Length(Chosen) = 1 then Add(Result, 'Take this file', './')
  else if Length(Chosen) > 1 then Add(Result, 'Take these ' + UnicodeString(IntToStr(Length(Chosen))) + ' files', './');
  if Folder <> '/' then Add(Result, '..', '../');
  Names := PlatformFolder(Folder);
  for I := 1 to High(Names) do
  begin
    Taken := Names[I];
    J := I;
    while (J > 0) and IsBefore(Taken, Names[J - 1]) do
    begin
      Names[J] := Names[J - 1];
      Dec(J);
    end;
    Names[J] := Taken;
  end;
  for I := 0 to High(Names) do
  begin
    { hidden }
    if Names[I].Name[1] = '.' then Continue;
    if Names[I].IsFolder then Add(Result, UTF8Decode(Names[I].Name + '/'), UTF8Decode(Names[I].Name + '/'))
    else
    begin
      Path := FileInFolder(Folder, Names[I].Name);
      Mark := '';
      for Other in Chosen do
        if Other = Path then Mark := #$2713' ';
      Add(Result, Mark + UTF8Decode(Names[I].Name), UTF8Decode(Names[I].Name));
    end;
  end;
end;

procedure LookAround(Element: TElement; out Link, Image: UnicodeString);
var
  Address: UnicodeString;
  Url: TGURL;
begin
  Link := '';
  Image := '';
  while Element <> nil do
  begin
    if (Element is THTMLImageElement) and (Image = '') then
    begin
      Address := StripLeadingAndTrailingHTMLSpaces(Element.GetAttribute(TQualifiedName(kSrcAttr)).Text);
      Url := CompleteUrl(Element.GetDocument, Address);
      if (Address <> '') and Url.IsValid then Image := UTF8Decode(Url.Spec);
    end;
    if (Link = '') and Element.IsLink and Element.HasAttribute(TQualifiedName(kHrefAttr)) then
    begin
      Url := CompleteUrl(Element.GetDocument,
        StripLeadingAndTrailingHTMLSpaces(Element.GetAttribute(TQualifiedName(kHrefAttr)).Text));
      if Url.IsValid then Link := UTF8Decode(Url.Spec);
    end;
    Element := FlatParentElement(Element);
  end;
end;

end.
