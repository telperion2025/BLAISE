{ blink.script_wrappable - objects that scripts can have. After platform/bindings/script_wrappable.h and
  dom_data_store.h of Blink, Chromium 150.0.7871.323. Copyright 2014 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.
  Such an object has at most one object of a script that stands for it, its wrapper. That is made when a script first
  sees it, and from then on both are there for as long as something needs one of them.
  What is different here: the wrapper does not have the address of the object, but its number in a table. }
unit blink.script_wrappable;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, v8.objects;

type
  TScriptWrappable = class(TGarbageCollected)
  private
    FWrapper: TTagged;
    FNumber: LongInt;
    procedure SetWrapper(Value: TTagged);
  public
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    { which interface of blink.idl_names.inc scripts see. -1 if none }
    function IdlInterface: LongInt; virtual;
    { it goes on to be the object of a script. 0 if there is none }
    property Wrapper: TTagged read FWrapper write SetWrapper;
    { from 1; it gets one with the wrapper }
    property Number: LongInt read FNumber;
  end;

{ nil if there is none with that number }
function WrappableAt(Number: LongInt): TScriptWrappable; inline;

implementation

var
  Table: array of TScriptWrappable;
  { of places that are free, each with the next one }
  Free_: array of LongInt;
  FreeCount, Used: LongInt;

function WrappableAt(Number: LongInt): TScriptWrappable;
begin
  Result := Table[Number];
end;

{ The place in the table is free for the next object. The wrapper is gone by now, since it would have kept this object.
  }
destructor TScriptWrappable.Destroy;
begin
  if FNumber <> 0 then
  begin
    Table[FNumber] := nil;
    if FreeCount = Length(Free_) then
      SetLength(Free_, FreeCount * 2 + 256);
    Free_[FreeCount] := FNumber;
    Inc(FreeCount);
  end;
  inherited Destroy;
end;

{ As long as somebody holds the object of Blink, its wrapper stays as well, so that "node.x = 1" is still there when a
  script comes to the node again. }
procedure TScriptWrappable.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(FWrapper);
end;

{ Classes with an interface of their own override this. Those that do not cannot be handed to a script. }
function TScriptWrappable.IdlInterface: LongInt;
begin
  Result := -1;
end;

{ A wrapper cannot hold an address of Pascal, as its fields are tagged values of 32 bits. So it holds a number, and this
  table tells which object belongs to it. Most nodes never meet a script and have no number. }
procedure TScriptWrappable.SetWrapper(Value: TTagged);
begin
  FWrapper := Value;
  if FNumber <> 0 then
    Exit;
  if FreeCount > 0 then
  begin
    Dec(FreeCount);
    FNumber := Free_[FreeCount];
  end
  else
  begin
    Inc(Used);
    if Used >= Length(Table) then
      SetLength(Table, Used * 2 + 1024);
    FNumber := Used;
  end;
  Table[FNumber] := Self;
end;

end.
