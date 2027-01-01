{ blink.undo_stack - remembers what somebody has written into a page, so that it can be undone and done again. After
  Chromium 150's third_party/blink/renderer/core/editing/commands/undo_stack.cc and undo_step.cc.
  Copyright (C) 2006, 2007 Apple Inc. and 2012 Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Each page has one list for all of its fields and all of its editable parts. Letters that are typed one after the other
  are one step, and so is what Backspace deletes in a row. A step ends when the caret goes elsewhere.

  What is different here:
  - Chromium remembers commands that each know their opposite. Here a step has the changes to the tree of the document
    as they were, and goes through them backwards;
  - a step of a field has its whole text before and after. If a script has written another text since, the step is lost;
  - spelling and dictation do not exist. }
unit blink.undo_stack;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.dom, blink.form_state, blink.local_frame, blink.range;

{ A field has another text now, by what InputType says. Before is what was in it, with Start and Stop around what was
  marked. }
procedure NoteFieldEdit(Control: TTextControl; const InputType, Before: UnicodeString; Start, Stop: LongInt);

{ From BeginStep on all changes to the document are remembered. FinishStep makes a step of them: Before and After are
  where the caret was and where it is, and Host is the part of the page that may be written in. }
procedure BeginStep;
procedure FinishStep(Host: TElement; const InputType: UnicodeString; const Before, After: TBoundary);

function CanUndo(Window: TDOMWindow): Boolean;
function CanRedo(Window: TDOMWindow): Boolean;
{ False if there is nothing to undo or to do again }
function Undo(Window: TDOMWindow): Boolean;
function Redo(Window: TDOMWindow): Boolean;

{ to be called after the units that want to hear of changes themselves }
procedure RegisterUndo;

implementation

uses
  blink.focus_controller, blink.heap, blink.html_elements, blink.keyboard_event_manager, blink.script_wrappable,
  blink.selection;

const
  { as many as Chromium remembers }
  kMostSteps = 1000;
  kPartName = 'undo stack';

type
  TChangeKind = (kNodeCame, kNodeWent, kTextChanged);

  { one change to the tree }
  TChange = record
    Kind: TChangeKind;
    Node, Parent, Next: TNode;
    { where a text has changed, and what was there and is there now }
    Offset: LongInt;
    Old, New_: UnicodeString;
  end;

  { one thing that somebody undoes at a time }
  TUndoStep = class(TGarbageCollected)
  public
    InputType: UnicodeString;
    { the field or the part of the page }
    Host: TElement;
    { of a field }
    TextBefore, TextAfter: UnicodeString;
    StartBefore, StopBefore, StopAfter: LongInt;
    { of a part of the page }
    Changes: array of TChange;
    Before, After: TBoundary;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { of one page }
  TUndoStack = class(TScriptWrappable)
  public
    Done, Undone: array of TUndoStep;
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(Step: TUndoStep);
  end;

var
  { what has changed since BeginStep }
  IsRecording: Boolean;
  Recorded: TPersistent<TUndoStep>;
  { those who were told of changes before this unit was }
  NextChildListChanged: procedure(Target: TNode; const Added, Removed: TNodes; Previous, Next: TNode);
  NextDataReplaced: procedure(Node: TCharacterData; Offset, Count, NewCount: LongInt);

procedure TUndoStep.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Host);
  Visitor.Trace(Before.Node);
  Visitor.Trace(After.Node);
  for I := 0 to High(Changes) do
  begin
    Visitor.Trace(Changes[I].Node);
    Visitor.Trace(Changes[I].Parent);
    Visitor.Trace(Changes[I].Next);
  end;
end;

procedure TUndoStack.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Done) do
    Visitor.Trace(Done[I]);
  for I := 0 to High(Undone) do
    Visitor.Trace(Undone[I]);
end;

{ After something new, what was undone cannot be done again. }
procedure TUndoStack.Add(Step: TUndoStep);
begin
  Undone := nil;
  if Length(Done) >= kMostSteps then
    Delete(Done, 0, 1);
  Insert(Step, Done, Length(Done));
end;

function StackOf(Window: TDOMWindow): TUndoStack;
begin
  Result := TUndoStack(Window.Parts[kPartName]);
  if Result <> nil then
    Exit;
  Result := TUndoStack.Create;
  Window.Parts[kPartName] := Result;
end;

{ The step that this one goes on with, or nil. Only letters and deleting are joined, and only if nothing was undone in
  between. }
function StepToJoin(Stack: TUndoStack; Host: TElement; const InputType: UnicodeString): TUndoStep;
begin
  Result := nil;
  if (Stack.Done = nil) or (Stack.Undone <> nil) then
    Exit;
  if (InputType <> 'insertText') and (InputType <> 'deleteContentBackward') and
    (InputType <> 'deleteContentForward') then
    Exit;
  Result := Stack.Done[High(Stack.Done)];
  if (Result.Host <> Host) or (Result.InputType <> InputType) then
    Result := nil;
end;

{ --- fields --- }

procedure NoteFieldEdit(Control: TTextControl; const InputType, Before: UnicodeString; Start, Stop: LongInt);
var
  Stack: TUndoStack;
  Step: TUndoStep;
begin
  if (WindowOf(Control) = nil) or (Control.Value = Before) then
    Exit;
  Stack := StackOf(WindowOf(Control));
  Step := StepToJoin(Stack, Control, InputType);
  { it goes on only where the last letter was, and only if no script has changed the text }
  if (Step <> nil) and ((Step.TextAfter <> Before) or (Start <> Stop) or (Step.StopAfter <> Start)) then
    Step := nil;
  if Step = nil then
  begin
    Step := TUndoStep.Create;
    Step.Host := Control;
    Step.InputType := InputType;
    Step.TextBefore := Before;
    Step.StartBefore := Start;
    Step.StopBefore := Stop;
    Stack.Add(Step);
  end;
  Step.TextAfter := Control.Value;
  Step.StopAfter := Control.SelectionEnd;
  if not Control.HasSelection then
    Step.StopAfter := Length(Step.TextAfter);
end;

{ Gives the field one of the two texts. False if it has got another one meanwhile. }
function ChangeField(Step: TUndoStep; IsUndo: Boolean): Boolean;
var
  Control: TTextControl;
  Old, Text: UnicodeString;
begin
  Control := TTextControl(Step.Host);
  if IsUndo then
  begin
    Old := Step.TextAfter;
    Text := Step.TextBefore;
  end
  else
  begin
    Old := Step.TextBefore;
    Text := Step.TextAfter;
  end;
  if (Control.Value <> Old) or not IsWritable(Control) then
    Exit(False);
  if Control is THTMLInputElement then
    THTMLInputElement(Control).SetTyped(Text)
  else
    Control.SetValue(Text);
  Control.IsTyped := True;
  if IsUndo then
    Control.Select(Step.StartBefore, Step.StopBefore)
  else
    Control.Select(Step.StopAfter, Step.StopAfter);
  if Assigned(CaretHasMoved) and Control.IsConnected then
    CaretHasMoved(Control);
  Result := True;
end;

{ --- parts of a page --- }

{ Adds one change to the step that is being made. }
procedure Note(const Change: TChange);
begin
  Insert(Change, Recorded.Obj.Changes, Length(Recorded.Obj.Changes));
end;

{ Called just before nodes come or go, so what goes still has its neighbours. }
procedure ChildListChanged(Target: TNode; const Added, Removed: TNodes; Previous, Next: TNode);
var
  Change: TChange;
  I: LongInt;
begin
  if Assigned(NextChildListChanged) then
    NextChildListChanged(Target, Added, Removed, Previous, Next);
  if not IsRecording then
    Exit;
  Change := Default(TChange);
  Change.Parent := Target;
  Change.Kind := kNodeWent;
  for I := 0 to High(Removed) do
  begin
    Change.Node := Removed[I];
    if I < High(Removed) then
      Change.Next := Removed[I + 1]
    else
      Change.Next := Next;
    Note(Change);
  end;
  Change.Kind := kNodeCame;
  Change.Next := Next;
  for I := 0 to High(Added) do
  begin
    Change.Node := Added[I];
    Note(Change);
  end;
end;

{ Called before the new text is there, of which only the size is known. FinishText looks at it afterwards. }
procedure DataReplaced(Node: TCharacterData; Offset, Count, NewCount: LongInt);
var
  Change: TChange;
begin
  if Assigned(NextDataReplaced) then
    NextDataReplaced(Node, Offset, Count, NewCount);
  if not IsRecording then
    Exit;
  Change := Default(TChange);
  Change.Kind := kTextChanged;
  Change.Node := Node;
  Change.Offset := Offset;
  Change.Old := Copy(Node.Data, Offset + 1, Count);
  SetLength(Change.New_, NewCount);
  Note(Change);
end;

{ Fills in the new texts. The last change is as it is now; before that, each is found by going back from there. }
procedure FillTexts(Step: TUndoStep);
var
  I, J: LongInt;
  Text: UnicodeString;
begin
  for I := High(Step.Changes) downto 0 do
  begin
    if Step.Changes[I].Kind <> kTextChanged then
      Continue;
    Text := TCharacterData(Step.Changes[I].Node).Data;
    { undoes all later changes to the same text, on a copy }
    for J := High(Step.Changes) downto I + 1 do
      if (Step.Changes[J].Kind = kTextChanged) and (Step.Changes[J].Node = Step.Changes[I].Node) then
        Text := Copy(Text, 1, Step.Changes[J].Offset) + Step.Changes[J].Old +
          Copy(Text, Step.Changes[J].Offset + Length(Step.Changes[J].New_) + 1, MaxInt);
    Step.Changes[I].New_ := Copy(Text, Step.Changes[I].Offset + 1, Length(Step.Changes[I].New_));
  end;
end;

procedure BeginStep;
begin
  Recorded.Obj := TUndoStep.Create;
  IsRecording := True;
end;

procedure FinishStep(Host: TElement; const InputType: UnicodeString; const Before, After: TBoundary);
var
  Stack: TUndoStack;
  Step, Last: TUndoStep;
  I: LongInt;
begin
  IsRecording := False;
  Step := Recorded.Obj;
  Recorded.Obj := nil;
  if (Step = nil) or (Step.Changes = nil) or (WindowOf(Host) = nil) then
    Exit;
  FillTexts(Step);
  Stack := StackOf(WindowOf(Host));
  Last := StepToJoin(Stack, Host, InputType);
  if (Last <> nil) and (Last.After.Node = Before.Node) and (Last.After.Offset = Before.Offset) then
  begin
    for I := 0 to High(Step.Changes) do
      Insert(Step.Changes[I], Last.Changes, Length(Last.Changes));
    Last.After := After;
    Exit;
  end;
  Step.Host := Host;
  Step.InputType := InputType;
  Step.Before := Before;
  Step.After := After;
  Stack.Add(Step);
end;

{ Makes one change, or takes it back. If a script has changed the page so much that it does not fit any more, nothing
  happens. }
procedure Apply(const C: TChange; IsUndo: Boolean);
var
  Old, New_: UnicodeString;
begin
  if C.Kind = kTextChanged then
  begin
    if IsUndo then
    begin
      Old := C.New_;
      New_ := C.Old;
    end
    else
    begin
      Old := C.Old;
      New_ := C.New_;
    end;
    if Copy(TCharacterData(C.Node).Data, C.Offset + 1, Length(Old)) = Old then
      TCharacterData(C.Node).ReplaceData(C.Offset, Length(Old), New_);
    Exit;
  end;
  { it has to go }
  if (C.Kind = kNodeCame) = IsUndo then
  begin
    if C.Node.ParentNode = C.Parent then
      C.Node.Remove;
  end
  { it has to come, and its neighbour must still be there }
  else if ((C.Next = nil) or (C.Next.ParentNode = C.Parent)) and not C.Node.Contains(C.Parent) then
    TContainerNode(C.Parent).Insert(C.Node, C.Next);
end;

function ChangePage(Step: TUndoStep; IsUndo: Boolean): Boolean;
var
  I: LongInt;
  Place: TBoundary;
begin
  Result := Step.Host.IsConnected and (EditingHostOf(Step.Host) <> nil);
  if not Result then
    Exit;
  if IsUndo then
  begin
    for I := High(Step.Changes) downto 0 do
      Apply(Step.Changes[I], True);
    Place := Step.Before;
  end
  else
  begin
    for I := 0 to High(Step.Changes) do
      Apply(Step.Changes[I], False);
    Place := Step.After;
  end;
  { a script may have made the text shorter }
  if (Place.Node <> nil) and Place.Node.IsConnected and (Place.Offset <= NodeLength(Place.Node)) then
    SelectionOf(WindowOf(Step.Host)).SetEnds(Place, Place);
end;

{ --- both --- }

function CanUndo(Window: TDOMWindow): Boolean;
begin
  Result := StackOf(Window).Done <> nil;
end;

function CanRedo(Window: TDOMWindow): Boolean;
begin
  Result := StackOf(Window).Undone <> nil;
end;

{ Takes the last step of one list and puts it into the other. Steps that do not fit any more are thrown away. The page
  hears of it like of any other writing, and can prevent it. }
function Go(Window: TDOMWindow; IsUndo: Boolean): Boolean;
var
  Stack: TUndoStack;
  Step: TUndoStep;
  InputType: UnicodeString;
  Count: LongInt;
begin
  Result := False;
  Stack := StackOf(Window);
  if IsUndo then
    InputType := 'historyUndo'
  else
    InputType := 'historyRedo';
  repeat
    if IsUndo then
      Count := Length(Stack.Done)
    else
      Count := Length(Stack.Undone);
    if Count = 0 then
      Exit;
    if IsUndo then
      Step := Stack.Done[Count - 1]
    else
      Step := Stack.Undone[Count - 1];
    if Step.Host.IsConnected then
    begin
      { the eyes and the keyboard follow }
      if Window.Document.FocusedElement <> Step.Host then
        Focus(Step.Host);
      if not SendInput('beforeinput', Step.Host, InputType, '', False) then
        Exit(True);
    end;
    { a script has written something meanwhile }
    if IsUndo and ((Stack.Done = nil) or (Stack.Done[High(Stack.Done)] <> Step)) or
      not IsUndo and ((Stack.Undone = nil) or (Stack.Undone[High(Stack.Undone)] <> Step)) then
      Exit(True);
    if IsUndo then
      SetLength(Stack.Done, Length(Stack.Done) - 1)
    else
      SetLength(Stack.Undone, Length(Stack.Undone) - 1);
    if Step.Host is TTextControl then
      Result := Step.Host.IsConnected and ChangeField(Step, IsUndo)
    else
      Result := ChangePage(Step, IsUndo);
  until Result;
  if IsUndo then
    Insert(Step, Stack.Undone, Length(Stack.Undone))
  else
    Insert(Step, Stack.Done, Length(Stack.Done));
  SendInput('input', Step.Host, InputType, '', False);
end;

function Undo(Window: TDOMWindow): Boolean;
begin
  Result := Go(Window, True);
end;

function Redo(Window: TDOMWindow): Boolean;
begin
  Result := Go(Window, False);
end;

procedure RegisterUndo;
begin
  NextChildListChanged := DOMHooks.ChildListChanged;
  NextDataReplaced := DOMHooks.DataReplaced;
  DOMHooks.ChildListChanged := ChildListChanged;
  DOMHooks.DataReplaced := DataReplaced;
end;

end.
