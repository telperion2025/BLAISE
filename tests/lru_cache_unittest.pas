{ lru_cache_unittest - tests of base.containers.lru_cache. Ported from
  base/containers/lru_cache_unittest.cc, Chromium 150.0.7871.323. Copyright
  2011 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is not here: the tests of the hashing kind and of LRUCacheSet, which are
  not ported (SetTest is, with values that are the keys); Swap, IndexIteration,
  EstimateMemory and TransparentLookup, which test what the unit does not have. }
unit lru_cache_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.containers.lru_cache, blaise.testing;

type
  TIntCache = TLRUCache<LongInt, LongInt>;

  { counts how many there are }
  TCachedItem = class(TInterfacedObject)
    constructor Create;
    destructor Destroy; override;
  end;

  TOwningCache = TLRUCache<LongInt, IInterface>;
  TStringCache = TLRUCache<string, string>;

var
  LiveCount: LongInt = 0;

constructor TCachedItem.Create;
begin
  inherited Create;
  Inc(LiveCount);
end;

destructor TCachedItem.Destroy;
begin
  Dec(LiveCount);
  inherited;
end;

{ in a procedure of its own, which lets go of the item at its end }
procedure PutNew(Cache: TOwningCache; Key: LongInt);
var Item: IInterface;
begin
  Item := TCachedItem.Create;
  Cache.Put(Key, Item);
end;

{ a list that throws away what was not asked for the longest }
procedure Basic;
var Cache: TIntCache;
begin
  Cache := TIntCache.Create(NO_AUTO_EVICT);
  { nothing is in it yet }
  EXPECT_TRUE(Cache.Get(0) = nil);
  EXPECT_TRUE(Cache.Peek(0) = nil);
  EXPECT_EQ(10, Cache.Put(5, 10)^);
  EXPECT_EQ(1, Cache.Size);
  EXPECT_EQ(10, Cache.Get(5)^);
  EXPECT_EQ(10, Cache.Peek(5)^);
  { the one that was put in or asked for last }
  EXPECT_EQ(5, Cache.Newest.Key);
  Cache.Put(7, 12);
  EXPECT_EQ(2, Cache.Size);
  EXPECT_EQ(5, Cache.Oldest.Key);
  EXPECT_EQ(10, Cache.Oldest.Value);
  { after which the other is the oldest }
  EXPECT_EQ(10, Cache.Get(5)^);
  EXPECT_EQ(7, Cache.Oldest.Key);
  EXPECT_EQ(12, Cache.Oldest.Value);
  { the key of what was removed must go too }
  EXPECT_TRUE(Cache.Erase(Cache.Oldest.Key));
  EXPECT_EQ(1, Cache.Size);
  EXPECT_EQ(5, Cache.Oldest.Key);
  EXPECT_TRUE(Cache.Erase(5));
  { only once }
  EXPECT_FALSE(Cache.Erase(5));
  EXPECT_EQ(0, Cache.Size);
  Cache.Put(5, 10);
  Cache.Put(7, 12);
  EXPECT_EQ(2, Cache.Size);
  Cache.Clear;
  EXPECT_EQ(0, Cache.Size);
  EXPECT_TRUE(Cache.Empty);
  Cache.Free;
end;

{ looking without asking does not make it new }
procedure GetVsPeek;
var Cache: TIntCache;
begin
  Cache := TIntCache.Create(NO_AUTO_EVICT);
  Cache.Put(1, 10);
  Cache.Put(2, 20);
  { does nothing }
  Cache.ShrinkToSize(100);
  EXPECT_EQ(1, Cache.Oldest.Key);
  EXPECT_EQ(10, Cache.Oldest.Value);
  EXPECT_TRUE(Cache.Peek(1) <> nil);
  EXPECT_EQ(1, Cache.Oldest.Key);
  Cache.Free;
end;

{ a key that was there already }
procedure KeyReplacement;
var Cache: TIntCache;
begin
  Cache := TIntCache.Create(NO_AUTO_EVICT);
  Cache.Put(1, 10);
  Cache.Put(2, 20);
  Cache.Put(3, 30);
  Cache.Put(4, 40);
  Cache.Put(3, 50);
  EXPECT_EQ(4, Cache.Size);
  { only the newest one is kept }
  Cache.ShrinkToSize(1);
  EXPECT_EQ(3, Cache.Newest.Key);
  EXPECT_EQ(50, Cache.Newest.Value);
  Cache.Free;
end;

{ what is thrown away must be freed }
procedure Owning;
var Cache, Cache2: TOwningCache;
begin
  LiveCount := 0;
  Cache := TOwningCache.Create(NO_AUTO_EVICT);
  PutNew(Cache, 1);
  { takes the place of the first one }
  PutNew(Cache, 1);
  EXPECT_TRUE(Cache.Get(1) <> nil);
  EXPECT_EQ(1, Cache.Size);
  EXPECT_EQ(1, LiveCount);
  Cache.Erase(1);
  EXPECT_EQ(0, LiveCount);
  Cache.Free;
  Cache2 := TOwningCache.Create(NO_AUTO_EVICT);
  PutNew(Cache2, 1);
  PutNew(Cache2, 2);
  EXPECT_EQ(2, LiveCount);
  { the whole list goes, and all that is in it }
  Cache2.Free;
  EXPECT_EQ(0, LiveCount);
  Cache2 := TOwningCache.Create(NO_AUTO_EVICT);
  PutNew(Cache2, 1);
  PutNew(Cache2, 2);
  EXPECT_EQ(2, LiveCount);
  { empty, but the list stays }
  Cache2.Clear;
  EXPECT_EQ(0, LiveCount);
  Cache2.Free;
end;

{ no more than three, so the oldest goes by itself }
procedure AutoEvict;
var Cache: TOwningCache; I: LongInt;
begin
  LiveCount := 0;
  Cache := TOwningCache.Create(3);
  for I := 1 to 4 do PutNew(Cache, I);
  EXPECT_EQ(3, Cache.Size);
  EXPECT_EQ(3, LiveCount);
  Cache.Free;
  EXPECT_EQ(0, LiveCount);
end;

{ the original's HashingLRUCache, which is run for both kinds }
procedure StringKeys;
var Cache: TStringCache;
begin
  Cache := TStringCache.Create(NO_AUTO_EVICT);
  Cache.Put('First', '1');
  Cache.Put('Second', '2');
  EXPECT_EQ('1', Cache.Get('First')^);
  EXPECT_EQ('2', Cache.Get('Second')^);
  Cache.ShrinkToSize(1);
  EXPECT_EQ('2', Cache.Get('Second')^);
  EXPECT_TRUE(Cache.Get('First') = nil);
  Cache.Free;
end;

{ the limit can change }
procedure UpdateMaxSize;
var Cache: TOwningCache; I: LongInt;
begin
  LiveCount := 0;
  Cache := TOwningCache.Create(3);
  for I := 1 to 3 do PutNew(Cache, I);
  EXPECT_EQ(3, Cache.Size);
  EXPECT_EQ(3, Cache.MaxSize);
  Cache.UpdateMaxSize(5);
  EXPECT_EQ(5, Cache.MaxSize);
  EXPECT_EQ(3, Cache.Size);
  PutNew(Cache, 4);
  PutNew(Cache, 5);
  EXPECT_EQ(5, Cache.Size);
  { the oldest ones must go at once }
  Cache.UpdateMaxSize(2);
  EXPECT_EQ(2, Cache.MaxSize);
  EXPECT_EQ(2, Cache.Size);
  for I := 1 to 5 do EXPECT_EQ(I >= 4, Cache.Get(I) <> nil);
  { now nothing is kept at all }
  Cache.UpdateMaxSize(0);
  EXPECT_EQ(0, Cache.MaxSize);
  EXPECT_EQ(0, Cache.Size);
  for I := 1 to 5 do EXPECT_TRUE(Cache.Get(I) = nil);
  PutNew(Cache, 6);
  EXPECT_TRUE(Cache.Get(6) = nil);
  Cache.Free;
  EXPECT_EQ(0, LiveCount);
end;

procedure SetTest;
var Cache: TStringCache; Node: TStringCache.TNode; All: string;
begin
  Cache := TStringCache.Create(NO_AUTO_EVICT);
  Cache.Put('Hello', 'Hello');
  Cache.Put('world', 'world');
  Cache.Put('foo', 'foo');
  Cache.Put('bar', 'bar');
  { is the newest again }
  Cache.Put('foo', 'foo');
  All := '';
  for Node in Cache do All := All + Node.Key + ' ';
  EXPECT_EQ('foo bar world Hello ', All);
  EXPECT_EQ('Hello', Cache.Oldest.Key);
  Cache.Free;
end;

procedure RegisterTests;
begin
  TEST('LRUCacheTest', 'Basic', Basic);
  TEST('LRUCacheTest', 'GetVsPeek', GetVsPeek);
  TEST('LRUCacheTest', 'KeyReplacement', KeyReplacement);
  TEST('LRUCacheTest', 'Owning', Owning);
  TEST('LRUCacheTest', 'AutoEvict', AutoEvict);
  TEST('LRUCacheTest', 'StringKeys', StringKeys);
  TEST('LRUCacheTest', 'UpdateMaxSize', UpdateMaxSize);
  TEST('LRUCacheSetTest', 'SetTest', SetTest);
end;

end.
