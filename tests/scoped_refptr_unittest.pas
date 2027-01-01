{ scoped_refptr_unittest - ported from base/memory/ref_counted_unittest.cc,
  Chromium 150.0.7871.323. The names are the original's.
  Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  Not ported: what C++ checks while it compiles (ScopedRefPtrMemberAccess),
  overloading on moved values, the order of pointers, pointers of different
  classes, and what scoped_refptr itself does not have yet. }
unit scoped_refptr_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.memory.scoped_refptr, blaise.testing;

{ a pointer that counts its users, so that the object is freed with the last
  one }
type
  TSelfAssign = class(TRefCounted);

  { an object that keeps itself alive }
  TScopedRefPtrToSelf = class(TRefCounted)
    SelfPtr: scoped_refptr<TScopedRefPtrToSelf>;
    constructor Create;
    destructor Destroy; override;
  end;

  { counts how many were made and how many freed }
  TCountBase = class(TRefCounted)
    constructor Create;
    destructor Destroy; override;
  end;

  { looks at the pointer to it while it is being freed }
  TCheckRefptrNull = class(TRefCounted)
  type
    PRef = ^scoped_refptr<TCheckRefptrNull>;
  var
    Ptr: PRef;
    destructor Destroy; override;
  end;

  TSelfAssignRef = scoped_refptr<TSelfAssign>;
  TCountRef = scoped_refptr<TCountBase>;
  TNullRef = scoped_refptr<TCheckRefptrNull>;

var
  WasDestroyed: Boolean;
  Constructed, Destructed: LongInt;

constructor TScopedRefPtrToSelf.Create;
begin
  { nobody else holds it }
  SelfPtr.Assign(Self);
end;

destructor TScopedRefPtrToSelf.Destroy;
begin
  WasDestroyed := True;
  inherited;
end;

constructor TCountBase.Create;
begin
  Inc(Constructed);
end;

destructor TCountBase.Destroy;
begin
  Inc(Destructed);
  inherited;
end;

destructor TCheckRefptrNull.Destroy;
begin
  EXPECT_TRUE(Ptr <> nil);
  { the pointer must be empty before, or somebody could still use the object }
  EXPECT_FALSE(Ptr^.IsSet, 'the pointer still shows the object');
  inherited;
end;

procedure Counts(WantedConstructed, WantedDestructed: LongInt);
begin
  EXPECT_EQ(WantedConstructed, Constructed, 'constructed');
  EXPECT_EQ(WantedDestructed, Destructed, 'destructed');
end;

procedure ResetCount;
begin
  Constructed := 0;
  Destructed := 0;
end;

{ giving a pointer to itself must not free the object }
procedure TestSelfAssignment;
var p: TSelfAssign; v: TSelfAssignRef;
begin
  p := TSelfAssign.Create;
  v.Assign(p);
  v := v;
  EXPECT_EQ(p, v.Get);
  v.MoveFrom(v);
  EXPECT_EQ(p, v.Get);
  v.Swap(v);
  EXPECT_EQ(p, v.Get);
  EXPECT_TRUE(p.HasOneRef);
end;

procedure ScopedRefPtrToSelfPointerAssignment;
var c: TScopedRefPtrToSelf;
begin
  WasDestroyed := False;
  c := TScopedRefPtrToSelf.Create;
  EXPECT_FALSE(WasDestroyed);
  { the last user lets go, and that is the object itself }
  c.SelfPtr.Reset;
  EXPECT_TRUE(WasDestroyed);
end;

procedure ScopedRefPtrToSelfMoveAssignment;
var c: TScopedRefPtrToSelf; Empty: scoped_refptr<TScopedRefPtrToSelf>;
begin
  WasDestroyed := False;
  c := TScopedRefPtrToSelf.Create;
  EXPECT_FALSE(WasDestroyed);
  { the same by moving something empty into it }
  c.SelfPtr.MoveFrom(Empty);
  EXPECT_TRUE(WasDestroyed);
end;

procedure BooleanTesting;
var p, None: TSelfAssignRef;
begin
  p.Assign(TSelfAssign.Create);
  EXPECT_TRUE(p.IsSet);
  EXPECT_FALSE(None.IsSet);
end;

{ the same object, and not just an equal one }
procedure Equality;
var p1, p2: TSelfAssignRef;
begin
  p1.Assign(TSelfAssign.Create);
  p2.Assign(TSelfAssign.Create);
  EXPECT_TRUE(p1 = p1);
  EXPECT_TRUE(p2 = p2);
  EXPECT_TRUE(p1 <> p2);
  EXPECT_FALSE(p1 = p2);
  p2 := p1;
  EXPECT_TRUE(p1 = p2);
end;

{ moving hands the object on without counting }
procedure MoveAssignment1;
var p1: TCountRef; Raw: TCountBase;

  procedure Inner;
  var p2: TCountRef;
  begin
    p2.MoveFrom(p1);
    Counts(1, 0);
    EXPECT_FALSE(p1.IsSet);
    EXPECT_EQ(Raw, p2.Get);
  end;

begin
  ResetCount;
  Raw := TCountBase.Create;
  p1.Assign(Raw);
  Counts(1, 0);
  Inner;
  { freed at the end of the inner procedure }
  Counts(1, 1);
end;

{ from one pointer into another that holds the same }
procedure MoveAssignmentSameInstance1;
var Raw: TCountBase;

  procedure Outer;
  var p1: TCountRef;

    procedure Inner;
    var p2: TCountRef;
    begin
      p2 := p1;
      Counts(1, 0);
      p1.MoveFrom(p2);
      { it had two users, and now one }
      Counts(1, 0);
      EXPECT_EQ(Raw, p1.Get);
      EXPECT_FALSE(p2.IsSet);
    end;

  begin
    p1.Assign(Raw);
    Inner;
    Counts(1, 0);
  end;

begin
  ResetCount;
  Raw := TCountBase.Create;
  Outer;
  Counts(1, 1);
end;

{ the object that was there before is freed }
procedure MoveAssignmentDifferentInstances;
var Raw1, Raw2: TCountBase;

  procedure Outer;
  var p1: TCountRef;

    procedure Inner;
    var p2: TCountRef;
    begin
      p2.Assign(Raw2);
      Counts(2, 0);
      p1.MoveFrom(p2);
      { the first one is gone }
      Counts(2, 1);
      EXPECT_EQ(Raw2, p1.Get);
      EXPECT_FALSE(p2.IsSet);
    end;

  begin
    p1.Assign(Raw1);
    Inner;
    Counts(2, 1);
  end;

begin
  ResetCount;
  Raw1 := TCountBase.Create;
  Raw2 := TCountBase.Create;
  Outer;
  Counts(2, 2);
end;

{ letting go by hand }
procedure TestReset;
var p: TCountRef;
begin
  ResetCount;
  p.Assign(TCountBase.Create);
  Counts(1, 0);
  p.Reset;
  Counts(1, 1);
  EXPECT_FALSE(p.IsSet);
end;

{ letting go of nothing }
procedure TestResetAlreadyNull;
var p: TSelfAssignRef;
begin
  p.Reset;
  EXPECT_FALSE(p.IsSet);
end;

{ the object looks at the pointer in its destructor }
procedure CheckScopedRefptrNullBeforeObjectDestruction;
var p: TNullRef;
begin
  p.Assign(TCheckRefptrNull.Create);
  p.Get.Ptr := @p;
  p.Reset;
  EXPECT_FALSE(p.IsSet);
end;

{ ours: what Pascal does behind one's back with records }

function Give(const p: TCountRef): TCountRef;
begin
  Result := p;
end;

function CountOf(p: TCountRef): Boolean;
begin
  Result := p.Get.HasOneRef;
end;

procedure ParametersAndArrays;

  procedure Inner;
  var p: TCountRef; a, b: array of TCountRef; i: LongInt;
  begin
    p.Assign(TCountBase.Create);
    { while it runs there are two users }
    EXPECT_FALSE(CountOf(p), 'a parameter by value is a user of its own');
    EXPECT_TRUE(p.Get.HasOneRef);
    SetLength(a, 100);
    for i := 0 to High(a) do a[i] := p;
    b := Copy(a, 10, 50);
    SetLength(a, 1);
    p.Reset;
    { the last 50 are still in b }
    a := nil;
    Counts(1, 0);
    b := nil;
    Counts(1, 1);
  end;

begin
  ResetCount;
  Inner;
  Counts(1, 1);
end;

{ the result goes straight into the variable, with no copy that lives on }
procedure ResultOfAFunction;
var p, q: TCountRef;
begin
  ResetCount;
  p.Assign(TCountBase.Create);
  q := Give(p);
  p.Reset;
  EXPECT_TRUE(q.Get.HasOneRef, 'a hidden copy is still there');
  q.Reset;
  Counts(1, 1);
end;

{ the same when the variable is a parameter too }
procedure ResultOverItsOwnParameter;
var p: TCountRef;
begin
  ResetCount;
  p.Assign(TCountBase.Create);
  p := Give(p);
  EXPECT_TRUE(p.Get.HasOneRef, 'a hidden copy is still there');
  p.Reset;
  Counts(1, 1);
end;

procedure RegisterTests;
const S = 'RefCountedUnitTest';
begin
  TEST(S, 'TestSelfAssignment', @TestSelfAssignment);
  TEST(S, 'ScopedRefPtrToSelfPointerAssignment', @ScopedRefPtrToSelfPointerAssignment);
  TEST(S, 'ScopedRefPtrToSelfMoveAssignment', @ScopedRefPtrToSelfMoveAssignment);
  TEST(S, 'BooleanTesting', @BooleanTesting);
  TEST(S, 'Equality', @Equality);
  TEST(S, 'MoveAssignment1', @MoveAssignment1);
  TEST(S, 'MoveAssignmentSameInstance1', @MoveAssignmentSameInstance1);
  TEST(S, 'MoveAssignmentDifferentInstances', @MoveAssignmentDifferentInstances);
  TEST(S, 'TestReset', @TestReset);
  TEST(S, 'TestResetAlreadyNull', @TestResetAlreadyNull);
  TEST(S, 'CheckScopedRefptrNullBeforeObjectDestruction', @CheckScopedRefptrNullBeforeObjectDestruction);
  TEST(S, 'ParametersAndArrays', @ParametersAndArrays);
  TEST(S, 'ResultOfAFunction', @ResultOfAFunction);
  TEST(S, 'ResultOverItsOwnParameter', @ResultOverItsOwnParameter);
end;

end.
