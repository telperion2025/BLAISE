{ base.memory.scoped_refptr - objects that count who uses them, and pointers
  that do the counting.

  Ported from base/memory/ref_counted.h and base/memory/scoped_refptr.h,
  Chromium 150.0.7871.323.
  Copyright 2012 and 2017 The Chromium Authors; Pascal version copyright (c)
  2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - TRefCounted is an ordinary base class, not a template over its own heir.
    Where C++ deletes through T, Destroy is virtual.
  - Assigning a scoped_refptr always copies. MoveFrom is std::move.
  - "ptr = object" is Assign, "ptr = nullptr" is Reset. An operator for := would
    be nicer to read, but some versions of the compiler keep its result, and
    with it the object, until the end of the procedure.
  - The same holds for every result of a function that is used without being
    assigned to a variable: C++ gives it up at the end of the statement, Pascal
    at the end of the procedure. See docs/conventions.md.
  - Not here yet: RefCountedThreadSafe, and counts that start from one
    (AdoptRef, REQUIRE_ADOPTION_FOR_REFCOUNTED_TYPE). }
unit base.memory.scoped_refptr;

{$mode delphi}{$H+}

interface

type
  TRefCounted = class
  private
    FRefCount: LongWord;
  public
    procedure AddRef; inline;
    { the last one frees the object }
    procedure Release;
    function HasOneRef: Boolean; inline;
    function HasAtLeastOneRef: Boolean; inline;
  end;

  scoped_refptr<T: TRefCounted> = record
  private
    FPtr: T;
    class operator Initialize(var a: scoped_refptr<T>);
    class operator Finalize(var a: scoped_refptr<T>);
    class operator AddRef(var a: scoped_refptr<T>);
    class operator Copy(constref Source: scoped_refptr<T>; var Dest: scoped_refptr<T>);
  public
    class operator Equal(const a, b: scoped_refptr<T>): Boolean;
    class operator NotEqual(const a, b: scoped_refptr<T>): Boolean;
    { the object, which may be nil }
    function Get: T; inline;
    { is there one? }
    function IsSet: Boolean; inline;
    procedure Assign(p: T);
    procedure Reset;
    { hands over the object with its count: the caller has to Release it }
    function ReleasePtr: T;
    procedure Swap(var Other: scoped_refptr<T>);
    { std::move: afterwards Other is nil, unless it is this one }
    procedure MoveFrom(var Other: scoped_refptr<T>);
  end;

implementation

procedure TRefCounted.AddRef;
begin
  Inc(FRefCount);
  { a count that has gone round would free an object in use }
  if FRefCount = 0 then RunError(204);
end;

procedure TRefCounted.Release;
begin
  if FRefCount = 0 then RunError(204);
  Dec(FRefCount);
  if FRefCount = 0 then Destroy;
end;

function TRefCounted.HasOneRef: Boolean;
begin
  Result := FRefCount = 1;
end;

function TRefCounted.HasAtLeastOneRef: Boolean;
begin
  Result := FRefCount >= 1;
end;

{ In all of these the pointer changes before the old object is released:
  that may free the object that this pointer itself is in. }

class operator scoped_refptr<T>.Initialize(var a: scoped_refptr<T>);
begin
  a.FPtr := nil;
end;

class operator scoped_refptr<T>.Finalize(var a: scoped_refptr<T>);
begin
  a.Reset;
end;

class operator scoped_refptr<T>.AddRef(var a: scoped_refptr<T>);
begin
  if a.FPtr <> nil then a.FPtr.AddRef;
end;

class operator scoped_refptr<T>.Copy(constref Source: scoped_refptr<T>; var Dest: scoped_refptr<T>);
var Old: T;
begin
  if Source.FPtr <> nil then Source.FPtr.AddRef;
  Old := Dest.FPtr;
  Dest.FPtr := Source.FPtr;
  if Old <> nil then Old.Release;
end;

class operator scoped_refptr<T>.Equal(const a, b: scoped_refptr<T>): Boolean;
begin
  Result := a.FPtr = b.FPtr;
end;

class operator scoped_refptr<T>.NotEqual(const a, b: scoped_refptr<T>): Boolean;
begin
  Result := a.FPtr <> b.FPtr;
end;

function scoped_refptr<T>.Get: T;
begin
  Result := FPtr;
end;

function scoped_refptr<T>.IsSet: Boolean;
begin
  Result := FPtr <> nil;
end;

procedure scoped_refptr<T>.Assign(p: T);
var Old: T;
begin
  if p <> nil then p.AddRef;
  Old := FPtr;
  FPtr := p;
  if Old <> nil then Old.Release;
end;

procedure scoped_refptr<T>.Reset;
var Old: T;
begin
  Old := FPtr;
  FPtr := nil;
  if Old <> nil then Old.Release;
end;

function scoped_refptr<T>.ReleasePtr: T;
begin
  Result := FPtr;
  FPtr := nil;
end;

procedure scoped_refptr<T>.Swap(var Other: scoped_refptr<T>);
var t1: T;
begin
  t1 := FPtr;
  FPtr := Other.FPtr;
  Other.FPtr := t1;
end;

procedure scoped_refptr<T>.MoveFrom(var Other: scoped_refptr<T>);
var Taken, Old: T;
begin
  Taken := Other.FPtr;
  Other.FPtr := nil;
  Old := FPtr;
  FPtr := Taken;
  if Old <> nil then Old.Release;
end;

end.
