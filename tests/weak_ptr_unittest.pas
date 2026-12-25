{ weak_ptr_unittest - tests of base.memory.weak_ptr. Ported from
  base/memory/weak_ptr_unittest.cc, Chromium 150.0.7871.323. Copyright 2012 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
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

type
  TBase = class
    Member: string;
  end;

  TDerived = class(TBase)
    Factory: TWeakPtrFactory;
    function AsWeakPtr: WeakPtr<TDerived>;
  end;

function TDerived.AsWeakPtr: WeakPtr<TDerived>;
begin
  Result := WeakPtr<TDerived>.Create(Factory, Self);
end;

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

procedure OutOfScope;
var Data: TDerived; Ptr: WeakPtr<TDerived>;
begin
  EXPECT_TRUE(Ptr.Get = nil);
  Data := TDerived.Create;
  Ptr := Data.AsWeakPtr;
  Data.Free;
  EXPECT_TRUE(Ptr.Get = nil);
end;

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

procedure MultipleStaged;
var Data: TDerived; A: WeakPtr<TDerived>;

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

procedure Dereference;
var Data: TDerived; Ptr: WeakPtr<TDerived>;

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
  Data.Factory.InvalidateWeakPtrs;
  EXPECT_TRUE(Ptr.Get = nil);
  EXPECT_FALSE(Data.Factory.HasWeakPtrs);
end;

procedure InvalidateWeakPtrs;
var Data: TDerived;
begin
  Data := TDerived.Create;
  CheckInvalidates(Data);
  CheckInvalidates(Data);
  Data.Free;
end;

procedure InvalidateWeakPtrsAndDoom;
var Data: TDerived; Ptr: WeakPtr<TDerived>;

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

procedure HasWeakPtrs;
var Data: TDerived;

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
