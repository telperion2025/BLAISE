{ weak_ptr_unittest - tests of base.memory.weak_ptr. Ported from
  base/memory/weak_ptr_unittest.cc, Chromium 150.0.7871.323. Copyright 2012 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is not here:
  - All that needs threads, as nothing here has them yet: MaybeValidOnOther-
    Sequence, SingleThreaded1 and 2, MoveOwnership*, NonOwnerThread*,
    OwnerThread*, BindToCurrentSequence and the death tests.
  - MaybeValidOnSameSequence, as MaybeValid is for other threads.
  - ConversionOffsetsPointer: a class in Pascal has only one parent.
  - ComparisonToNull is the same as BooleanTesting. }
unit weak_ptr_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses base.memory.weak_ptr, blaise.testing;

{ the factory goes with the object, and then all pointers know that it is gone }
type
  TBase = class
    Member: string;
  end;

  TDerived = class(TBase)
    Factory: TWeakPtrFactory;
    function AsWeakPtr: WeakPtr<TDerived>;
  end;

{ a new pointer to this object }
function TDerived.AsWeakPtr: WeakPtr<TDerived>;
begin
  Result := WeakPtr<TDerived>.Create(Factory, Self);
end;

{ it points to the object, and so does a copy }
procedure Basic;
var Data: TDerived; Ptr, Ptr2: WeakPtr<TDerived>;
begin
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  EXPECT_TRUE(Ptr.Get = Data);
  { Comparison }
  Ptr2 := Ptr;
  EXPECT_TRUE(Ptr.Get = Ptr2.Get);
  Data.Free;
end;

{ it becomes nil by itself }
procedure OutOfScope;
var Data: TDerived; Ptr: WeakPtr<TDerived>;
begin
  { it is nil from the start }
  EXPECT_TRUE(Ptr.Get = nil);
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  Data.Free;
  EXPECT_TRUE(Ptr.Get = nil);
end;

{ all of them become nil }
procedure Multiple;
var Data: TDerived; A, B: WeakPtr<TDerived>;
begin
  Data := TDerived.Create;
  A := Data.AsWeakPtr;
  B := Data.AsWeakPtr;
  EXPECT_TRUE(A.Get = Data);
  EXPECT_TRUE(B.Get = Data);
  Data.Free;
  EXPECT_TRUE(A.Get = nil);
  EXPECT_TRUE(B.Get = nil);
end;

{ one goes away before the object does }
procedure MultipleStaged;
var Data: TDerived; A: WeakPtr<TDerived>;

  { this one ends with the procedure }
  procedure Another;
  var B: WeakPtr<TDerived>;
  begin
    B := Data.AsWeakPtr;
    EXPECT_TRUE(B.IsSet);
  end;

begin
  Data := TDerived.Create;
  A := Data.AsWeakPtr;
  Another;
  EXPECT_TRUE(A.Get <> nil);
  Data.Free;
  EXPECT_TRUE(A.Get = nil);
end;

{ what is behind it can be used }
procedure Dereference;
var Data: TDerived; Ptr: WeakPtr<TDerived>;

  { through a pointer whose object is gone }
  procedure Gone;
  begin
    Ptr.Deref.Member := '';
  end;

begin
  Data := TDerived.Create;
  Data.Member := '123456';
  Ptr := Data.AsWeakPtr;
  EXPECT_TRUE(Ptr.Get = Data);
  EXPECT_EQ('123456', Ptr.Deref.Member);
  Data.Free;
  { not in the original's test }
  EXPECT_CHECK_DEATH(Gone);
end;

{ a pointer to the class can be used as one to its parent }
procedure UpCast;
var Data: TDerived; Ptr: WeakPtr<TDerived>; Parent: WeakPtr<TBase>;
begin
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  Parent := WeakPtr<TBase>.UpCast(Ptr.Ref, Ptr.Get);
  EXPECT_TRUE(Parent.Get = Data);
  Data.Free;
  EXPECT_TRUE(Parent.Get = nil);
end;

{ is there something? }
procedure BooleanTesting;
var Data: TDerived; Ptr, NullPtr: WeakPtr<TDerived>;
begin
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  EXPECT_TRUE(Ptr.IsSet);
  EXPECT_FALSE(NullPtr.IsSet);
  EXPECT_TRUE(NullPtr.Get = nil);
  Data.Free;
end;

{ each in a procedure of its own: what the compiler keeps of a pointer in
  between ends with the procedure }
procedure CheckInvalidates(Data: TDerived);
var Ptr: WeakPtr<TDerived>;
begin
  Ptr := Data.AsWeakPtr;
  EXPECT_TRUE(Ptr.Get = Data);
  EXPECT_TRUE(Data.Factory.HasWeakPtrs);
  { as if the object were gone, though it is still there }
  Data.Factory.InvalidateWeakPtrs;
  EXPECT_TRUE(Ptr.Get = nil);
  EXPECT_FALSE(Data.Factory.HasWeakPtrs);
end;

{ after that new ones can be made }
procedure InvalidateWeakPtrs;
var Data: TDerived;
begin
  Data := TDerived.Create;
  CheckInvalidates(Data);
  CheckInvalidates(Data);
  Data.Free;
end;

{ after this one none can be made any more }
procedure InvalidateWeakPtrsAndDoom;
var Data: TDerived; Ptr: WeakPtr<TDerived>;

  { one too late }
  procedure Another;
  begin
    Ptr := Data.AsWeakPtr;
  end;

begin
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  EXPECT_TRUE(Ptr.Get = Data);
  EXPECT_TRUE(Data.Factory.HasWeakPtrs);
  Data.Factory.DoomWeakPtrs;
  EXPECT_TRUE(Ptr.Get = nil);
  EXPECT_FALSE(Data.Factory.HasWeakPtrs);
  EXPECT_CHECK_DEATH(Another);
  Data.Free;
end;

{ was there something once? Nil from the start is something else }
procedure WasInvalidatedByFactoryDestruction;
var Data: TDerived; Ptr: WeakPtr<TDerived>;
begin
  EXPECT_FALSE(Ptr.WasInvalidated);
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  EXPECT_FALSE(Ptr.WasInvalidated);
  Data.Free;
  EXPECT_TRUE(Ptr.WasInvalidated);
  Ptr.Reset;
  EXPECT_FALSE(Ptr.WasInvalidated);
end;

{ the same if the object is still there }
procedure WasInvalidatedByInvalidateWeakPtrs;
var Data: TDerived; Ptr: WeakPtr<TDerived>;
begin
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  EXPECT_FALSE(Ptr.WasInvalidated);
  Data.Factory.InvalidateWeakPtrs;
  EXPECT_TRUE(Ptr.WasInvalidated);
  Ptr.Reset;
  EXPECT_FALSE(Ptr.WasInvalidated);
  Data.Free;
end;

{ it did not point to anything when the others lost theirs }
procedure WasInvalidatedWhilstNull;
var Data: TDerived; Ptr: WeakPtr<TDerived>;
begin
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  EXPECT_FALSE(Ptr.WasInvalidated);
  Ptr.Reset;
  EXPECT_FALSE(Ptr.WasInvalidated);
  Data.Factory.InvalidateWeakPtrs;
  EXPECT_FALSE(Ptr.WasInvalidated);
  Data.Free;
end;

{ does anybody still point to it? }
procedure HasWeakPtrs;
var Data: TDerived;

  { the pointer ends with the procedure }
  procedure Inner;
  var Ptr: WeakPtr<TDerived>;
  begin
    Ptr := Data.AsWeakPtr;
    EXPECT_TRUE(Data.Factory.HasWeakPtrs);
  end;

begin
  Data := TDerived.Create;
  Inner;
  EXPECT_FALSE(Data.Factory.HasWeakPtrs);
  Data.Free;
end;

procedure RegisterTests;
begin
  TEST('WeakPtrFactoryTest', 'Basic', Basic);
  TEST('WeakPtrFactoryTest', 'OutOfScope', OutOfScope);
  TEST('WeakPtrFactoryTest', 'Multiple', Multiple);
  TEST('WeakPtrFactoryTest', 'MultipleStaged', MultipleStaged);
  TEST('WeakPtrFactoryTest', 'Dereference', Dereference);
  TEST('WeakPtrFactoryTest', 'UpCast', UpCast);
  TEST('WeakPtrFactoryTest', 'BooleanTesting', BooleanTesting);
  TEST('WeakPtrTest', 'InvalidateWeakPtrs', InvalidateWeakPtrs);
  TEST('WeakPtrTest', 'InvalidateWeakPtrsAndDoom', InvalidateWeakPtrsAndDoom);
  TEST('WeakPtrTest', 'WasInvalidatedByFactoryDestruction', WasInvalidatedByFactoryDestruction);
  TEST('WeakPtrTest', 'WasInvalidatedByInvalidateWeakPtrs', WasInvalidatedByInvalidateWeakPtrs);
  TEST('WeakPtrTest', 'WasInvalidatedWhilstNull', WasInvalidatedWhilstNull);
  TEST('WeakPtrTest', 'HasWeakPtrs', HasWeakPtrs);
end;

end.
