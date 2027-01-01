{ base.memory.scoped_refptr - objects that count who uses them, and pointers
  that do the counting.

  Ported from base/memory/ref_counted.h and base/memory/scoped_refptr.h,
  Chromium 150.0.7871.323.
  Copyright 2012 and 2017 The Chromium Authors; Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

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
  - There is no RefCountedThreadSafe: the counts of all objects are safe while several threads are at work, which is
    what IsMultiThread says (see base.threading.worker_pool). At all other times they are the ordinary, faster ones.
  - Not here yet: counts that start from one
    (AdoptRef, REQUIRE_ADOPTION_FOR_REFCOUNTED_TYPE). }
unit base.memory.scoped_refptr;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  { An object that several share. It starts with nobody, and is freed when the
    last one gives it up }
  TRefCounted = class
  private
    { how many have it }
    FRefCount: LongWord;
  public
    { one more has it. Usually only scoped_refptr calls these two }
    procedure AddRef; inline;
    { the last one frees the object }
    procedure Release;
    { True if nobody but the caller has it, so that it may be changed without
      anyone noticing }
    function HasOneRef: Boolean; inline;
    function HasAtLeastOneRef: Boolean; inline;
  end;

  { One of those that have the object. It counts itself for as long as it points
    to it }
  scoped_refptr<T: TRefCounted> = record
  private
    { the object, or nil }
    FPtr: T;
    { the compiler calls these four by itself: at the beginning, at the end,
      when a copy was made as bytes, and at := }
    class operator Initialize(var a: scoped_refptr<T>);
    class operator Finalize(var a: scoped_refptr<T>);
    class operator AddRef(var a: scoped_refptr<T>);
    class operator Copy(constref Source: scoped_refptr<T>; var Dest: scoped_refptr<T>);
  public
    { the same object? Not whether two objects are alike }
    class operator Equal(const a, b: scoped_refptr<T>): Boolean;
    class operator NotEqual(const a, b: scoped_refptr<T>): Boolean;
    { the object, which may be nil }
    function Get: T; inline;
    { is there one? }
    function IsSet: Boolean; inline;
    { points to p from now on, and counts for it }
    procedure Assign(p: T);
    { points to nothing }
    procedure Reset;
    { hands over the object with its count: the caller has to Release it }
    function ReleasePtr: T;
    { neither count changes }
    procedure Swap(var Other: scoped_refptr<T>);
    { std::move: afterwards Other is nil, unless it is this one }
    procedure MoveFrom(var Other: scoped_refptr<T>);
  end;

implementation

procedure TRefCounted.AddRef;
begin
  if IsMultiThread then
  begin
    InterlockedIncrement(FRefCount);
    Exit;
  end;
  Inc(FRefCount);
  { a count that has gone round would free an object in use }
  if FRefCount = 0 then RunError(204);
end;

procedure TRefCounted.Release;
begin
  { more was given up than was taken }
  if FRefCount = 0 then RunError(204);
  if IsMultiThread then
  begin
    { only one of them gets the 0 }
    if InterlockedDecrement(FRefCount) = 0 then Destroy;
    Exit;
  end;
  Dec(FRefCount);
  { Destroy is virtual, so the object is freed as what it really is }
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
  { the bytes were copied, so there is one pointer more to the same object }
  if a.FPtr <> nil then a.FPtr.AddRef;
end;

class operator scoped_refptr<T>.Copy(constref Source: scoped_refptr<T>; var Dest: scoped_refptr<T>);
var Old: T;
begin
  { the new one first: if both are the same object, it must not reach 0 in
    between }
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
  { as in Copy, p may be what is there already }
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
  { without counting: what this one had now belongs to the caller }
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
  { Other is nil before anything is given up, which makes it right also if Other
    is this one }
  Taken := Other.FPtr;
  Other.FPtr := nil;
  Old := FPtr;
  FPtr := Taken;
  if Old <> nil then Old.Release;
end;

end.
