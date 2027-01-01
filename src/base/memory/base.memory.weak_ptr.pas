{ base.memory.weak_ptr - pointers that become nil when the object is gone. Ported
  from base/memory/weak_ptr.h and .cc, Chromium 150.0.7871.323. Copyright 2012
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  An object that others may point to has a field of kind TWeakPtrFactory, and a
  function that returns WeakPtr<TThing>.Create(FFactory, Self).

  What is different here:
  - The factory does not know what kind of object it is for, since a class
    cannot have a field that depends on the class itself.
  - Fields end after the destructor, so the pointers still work in it, as they
    do in C++. Whoever does not want that calls InvalidateWeakPtrs first.
  - A pointer to a parent class is UpCast. DoomWeakPtrs is
    InvalidateWeakPtrsAndDoom.
  - Nobody checks yet that it is used in one thread only. SafeRef is not here. }
unit base.memory.weak_ptr;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  { whether the object is still there; all pointers of one factory have the same.
    It is freed with the last of them }
  IWeakFlag = interface
    { the object is gone, for all who ask }
    procedure Invalidate;
    { is the object still there? }
    function IsValid: Boolean;
    { True if only the factory has it }
    function HasOneRef: Boolean;
  end;

  { Whether the object is there, without knowing which one }
  TWeakReference = record
  private
    { nil if it never was given one, or after Reset }
    FFlag: IWeakFlag;
  public
    function IsValid: Boolean; inline;
    { forgets it, which changes nothing for the others }
    procedure Reset; inline;
  end;

  { What an object has that others may point to. Its end is the end of the
    object }
  TWeakPtrFactory = record
  private
    { nil as long as nobody has asked for one, and after InvalidateWeakPtrs }
    FFlag: IWeakFlag;
    { are new pointers forbidden? }
    FDoomed: Boolean;
    class operator Initialize(var X: TWeakPtrFactory);
    class operator Finalize(var X: TWeakPtrFactory);
    class operator Copy(constref Source: TWeakPtrFactory; var Dest: TWeakPtrFactory);
  public
    { one more, for the object that has the factory }
    function GetRef: TWeakReference;
    { all that there are so far }
    procedure InvalidateWeakPtrs;
    { and there will be no others }
    procedure DoomWeakPtrs;
    { does anybody still have one of those that are not invalidated? }
    function HasWeakPtrs: Boolean;
  end;

  { A pointer that does not keep the object alive, but notices when it is gone }
  WeakPtr<T: class> = record
  private
    FRef: TWeakReference;
    { may still have the address when the object is gone, so nobody gets to see
      it without asking FRef }
    FPtr: T;
  public
    { of the object itself, which gives its own factory }
    constructor Create(var Factory: TWeakPtrFactory; Ptr: T); overload;
    { of an object that another WeakPtr has, as one of its parents }
    constructor UpCast(const Ref: TWeakReference; Ptr: T);
    { nil if it is gone }
    function Get: T; inline;
    { ends the program if it is gone }
    function Deref: T; inline;
    { is the object there? }
    function IsSet: Boolean; inline;
    procedure Reset;
    { was there an object, which is gone? }
    function WasInvalidated: Boolean;
    property Ref: TWeakReference read FRef;
  end;

implementation

uses base.strings.string_view;

type
  TWeakFlag = class(TInterfacedObject, IWeakFlag)
  private
    { False at first, and once it is True it stays so }
    FInvalid: Boolean;
  public
    procedure Invalidate;
    function IsValid: Boolean;
    function HasOneRef: Boolean;
  end;

procedure TWeakFlag.Invalidate;
begin
  { all that was written before is seen by whoever sees this }
  WriteBarrier;
  FInvalid := True;
end;

function TWeakFlag.IsValid: Boolean;
begin
  Result := not FInvalid;
end;

function TWeakFlag.HasOneRef: Boolean;
begin
  Result := RefCount = 1;
end;

{ --------------------------------------------------- TWeakReference --- }

function TWeakReference.IsValid: Boolean;
begin
  Result := (FFlag <> nil) and FFlag.IsValid;
end;

procedure TWeakReference.Reset;
begin
  FFlag := nil;
end;

{ -------------------------------------------------- TWeakPtrFactory --- }

class operator TWeakPtrFactory.Initialize(var X: TWeakPtrFactory);
begin
  X.FDoomed := False;
end;

class operator TWeakPtrFactory.Finalize(var X: TWeakPtrFactory);
begin
  { the object goes away, and its pointers are to know }
  if X.FFlag <> nil then X.FFlag.Invalidate;
end;

class operator TWeakPtrFactory.Copy(constref Source: TWeakPtrFactory; var Dest: TWeakPtrFactory);
begin
  { each belongs to one object }
  RunError(204);
end;

function TWeakPtrFactory.GetRef: TWeakReference;
begin
  CHECK(not FDoomed);
  { most objects never need one }
  if FFlag = nil then FFlag := TWeakFlag.Create;
  Result.FFlag := FFlag;
end;

procedure TWeakPtrFactory.InvalidateWeakPtrs;
begin
  if FFlag <> nil then FFlag.Invalidate;
  { new pointers will get a new flag, so that they are good }
  FFlag := nil;
end;

procedure TWeakPtrFactory.DoomWeakPtrs;
begin
  InvalidateWeakPtrs;
  FDoomed := True;
end;

function TWeakPtrFactory.HasWeakPtrs: Boolean;
begin
  Result := (FFlag <> nil) and not FFlag.HasOneRef;
end;

{ ---------------------------------------------------------- WeakPtr --- }

constructor WeakPtr<T>.Create(var Factory: TWeakPtrFactory; Ptr: T);
begin
  FRef := Factory.GetRef;
  FPtr := Ptr;
end;

constructor WeakPtr<T>.UpCast(const Ref: TWeakReference; Ptr: T);
begin
  FRef := Ref;
  FPtr := Ptr;
end;

function WeakPtr<T>.Get: T;
begin
  if FRef.IsValid then Result := FPtr else Result := nil;
end;

function WeakPtr<T>.Deref: T;
begin
  CHECK(FRef.IsValid);
  Result := FPtr;
end;

function WeakPtr<T>.IsSet: Boolean;
begin
  Result := FRef.IsValid;
end;

procedure WeakPtr<T>.Reset;
begin
  FRef.Reset;
  FPtr := nil;
end;

function WeakPtr<T>.WasInvalidated: Boolean;
begin
  { without a flag, FPtr may never have been set }
  Result := (FRef.FFlag <> nil) and (Pointer(FPtr) <> nil) and not FRef.IsValid;
end;

end.
