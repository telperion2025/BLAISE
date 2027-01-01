{ blink.clipboard_commands - copying, cutting and pasting: by the keys, by document.execCommand() and by
  navigator.clipboard. After Chromium 150's third_party/blink/renderer/core/editing/commands/clipboard_commands.cc,
  editor_command.cc and modules/clipboard/clipboard.cc. Copyright (C) 2006-2017 Apple Inc., Google Inc. and others.
  Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  A page hears of each of them by an event and can put something else on the clipboard, or do the pasting itself.

  What is different here: only plain text goes to the clipboard and comes from it, and a page cannot read the clipboard
  by itself, as there is nobody yet who asks whether it may. }
unit blink.clipboard_commands;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.dom, blink.local_frame;

type
  TClipboardCommand = (kCopyCommand, kCutCommand, kPasteCommand);

var
  { of the system. The program with the window sets them }
  ReadClipboard: function: UnicodeString;
  WriteClipboard: procedure(const Text: UnicodeString);

{ carries it out in the page that has the focus. False if there was nothing to do }
function DoClipboardCommand(Window: TDOMWindow; Command: TClipboardCommand): Boolean;

procedure RegisterClipboard;

implementation

uses
  SysUtils, v8.objects, v8.promise, v8.roots, blink.qualified_name, blink.data_transfer, blink.event,
    blink.form_state, blink.heap, blink.idl, blink.keyboard_event_manager,
  blink.script_wrappable, blink.selection, blink.v8_binding, blink.string_functions, blink.undo_stack;

type
  { navigator.clipboard }
  TClipboard = class(TEventTarget)
  public
    Window: TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

procedure TClipboard.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

function TClipboard.IdlInterface: LongInt;
begin
  Result := iClipboard;
end;

function TClipboard.EventRealm: TRealm;
begin
  Result := Window.EventRealm;
end;

{ the element that hears of it: the one with the focus, or where the marked text begins }
function CommandTarget(Window: TDOMWindow): TNode;
begin
  Result := Window.Document.FocusedElement;
  if Result = nil then Result := SelectionOf(Window).Focus.Node;
  if (Result <> nil) and not Result.IsElementNode then Result := Result.ParentNode;
  if Result = nil then Result := Window.Document.Body;
end;

{ Fires copy, cut or paste. False if a script has done it all by itself. }
function Tell(Target: TNode; const EventType: UnicodeString; Data: TDataObject; Policy: TDataPolicy): Boolean;
var
  E: TEvent;
  Transfer: TDataTransfer;
begin
  Transfer := TDataTransfer.Create(Data, Policy, False);
  E := TEvent.CreateOf(iClipboardEvent, EventType, True, True, True);
  E.IsTrusted := True;
  E.Fields.PutObj('clipboardData', Transfer);
  Result := Target.DispatchEvent(E);
  { a script may still have it, but can do nothing with it any more }
  Transfer.Policy := TDataPolicy.kNumb;
end;

{ Writes into the field with the focus, or into a part of the page that can be written in. }
function WriteAt(Target: TNode; const InputType, What: UnicodeString): Boolean;
begin
  if (Target is TElement) and IsWritable(TElement(Target)) then
  begin
    if (InputType = 'insertParagraph') or (InputType = 'insertLineBreak') then
      { a field with one line has no room for another }
      Exit((TElement(Target).HTMLTag = kTextareaTag) and EditField(TElement(Target), 'insertLineBreak', #10));
    Exit(EditField(TElement(Target), InputType, What));
  end;
  Result := (Target <> nil) and Assigned(EditsPage) and EditsPage(Target, InputType, What);
end;

function DoClipboardCommand(Window: TDOMWindow; Command: TClipboardCommand): Boolean;
var
  Target: TNode;
  Data: TDataObject;
  Text: UnicodeString;

begin
  Result := False;
  Target := CommandTarget(Window);
  if Target = nil then Exit;
  Data := TDataObject.Create;
  if Command = kPasteCommand then
  begin
    if not Assigned(ReadClipboard) then Exit;
    Text := ReadClipboard();
    { line ends are one character, as everywhere in a page }
    Text := UnicodeStringReplace(Text, #13#10, #10, [rfReplaceAll]);
    if Text <> '' then Data.SetData(kPlainText, Text);
    if not Tell(Target, 'paste', Data, TDataPolicy.kReadable) then Exit(True);
    if Text = '' then Exit;
    { a field with one line has no room for others }
    if (Target is TTextControl) and (TElement(Target).HTMLTag = kInputTag) then
      Text := UnicodeStringReplace(Text, #10, ' ', [rfReplaceAll]);
    Exit(WriteAt(Target, 'insertFromPaste', Text));
  end;
  if Command = kCopyCommand then Text := 'copy' else Text := 'cut';
  if not Tell(Target, Text, Data, TDataPolicy.kWritable) then
  begin
    { what the script has put there }
    if (Data.Find(kPlainText) >= 0) and Assigned(WriteClipboard) then
      WriteClipboard(Data.Items[Data.Find(kPlainText)].Text);
    Exit(True);
  end;
  Text := MarkedText(Window);
  if (Text = '') or not Assigned(WriteClipboard) then Exit;
  if (Command = kCutCommand) and not WriteAt(Target, 'deleteByCut', '') then Exit;
  WriteClipboard(Text);
  Result := True;
end;

{ --- the keys --- }

function DoKey(Target: TNode; const Key: UnicodeString): Boolean;
var
  Window: TDOMWindow;
begin
  Window := WindowOf(Target);
  Result := (Window <> nil) and (Length(Key) = 1);
  if not Result then Exit;
  case Key[1] of
    'a', 'A': SelectAll(Window);
    'c', 'C': DoClipboardCommand(Window, kCopyCommand);
    'x', 'X': DoClipboardCommand(Window, kCutCommand);
    'v', 'V': DoClipboardCommand(Window, kPasteCommand);
    { with shift it is a capital letter }
    'z': Undo(Window);
    'Z', 'y', 'Y': Redo(Window);
  else
    Result := False;
  end;
end;

{ --- for scripts --- }

{ Those commands that do what a key does. '' for all others. }
function TypeOfCommand(const Name: UnicodeString): UnicodeString;
begin
  if Name = 'delete' then Result := 'deleteContentBackward'
  else if Name = 'forwarddelete' then Result := 'deleteContentForward'
  else if Name = 'insertparagraph' then Result := 'insertParagraph'
  else if Name = 'insertlinebreak' then Result := 'insertLineBreak'
  else Result := '';
end;

{ Copying and cutting need something that the user has just done. }
procedure ExecCommand(C: TCall);
var
  Window: TDOMWindow;
  Name: UnicodeString;
begin
  Window := WindowOf(TNode(C.This));
  Name := ToAsciiLowerString(C.Text(0));
  C.ReturnFlag(False);
  if Window = nil then Exit;
  if (Name = 'copy') and IsActive(Window) then C.ReturnFlag(DoClipboardCommand(Window, kCopyCommand))
  else if (Name = 'cut') and IsActive(Window) then C.ReturnFlag(DoClipboardCommand(Window, kCutCommand))
  else if Name = 'selectall' then
  begin
    SelectAll(Window);
    C.ReturnFlag(True);
  end
  else if Name = 'undo' then C.ReturnFlag(Undo(Window))
  else if Name = 'redo' then C.ReturnFlag(Redo(Window))
  else if Name = 'inserttext' then C.ReturnFlag(WriteAt(CommandTarget(Window), 'insertText', C.Text(2)))
  else if TypeOfCommand(Name) <> '' then
    C.ReturnFlag(WriteAt(CommandTarget(Window), TypeOfCommand(Name), ''));
end;

procedure IsCommandThere(C: TCall);
var
  Name: UnicodeString;
begin
  Name := ToAsciiLowerString(C.Text(0));
  C.ReturnFlag((Name = 'copy') or (Name = 'cut') or (Name = 'selectall') or (Name = 'inserttext') or
    (Name = 'undo') or (Name = 'redo') or (TypeOfCommand(Name) <> ''));
end;

procedure GetClipboard(C: TCall);
var
  Window: TDOMWindow;
  Clipboard: TClipboard;
begin
  Window := WindowOfRealm(C.Realm);
  Clipboard := TClipboard(Window.Parts['clipboard']);
  if Clipboard = nil then
  begin
    Clipboard := TClipboard.Create;
    Clipboard.Window := Window;
    Window.Parts['clipboard'] := Clipboard;
  end;
  C.Return(Clipboard);
end;

procedure WriteText(C: TCall);
var
  P: TTagged;
begin
  P := NewPromise;
  C.ReturnValue(P);
  if not Assigned(WriteClipboard) or not IsActive(TClipboard(C.This).Window) then
    RejectPromise(P, NewDOMException(TDOMExceptionCode.kNotAllowedError, 'Write permission denied.'))
  else
  begin
    WriteClipboard(C.Text(0));
    ResolvePromise(P, UndefinedValue);
  end;
end;

procedure ReadText(C: TCall);
var
  P: TTagged;
begin
  P := NewPromise;
  C.ReturnValue(P);
  RejectPromise(P, NewDOMException(TDOMExceptionCode.kNotAllowedError, 'Read permission denied.'));
end;

procedure RegisterClipboard;
begin
  EditsByCommand := DoKey;
  Method(Document_execCommand, ExecCommand);
  Method(Document_queryCommandSupported, IsCommandThere);
  Method(Document_queryCommandEnabled, IsCommandThere);
  Getter(Navigator_clipboard, GetClipboard);
  Method(Clipboard_writeText, WriteText);
  Method(Clipboard_readText, ReadText);
end;

end.
