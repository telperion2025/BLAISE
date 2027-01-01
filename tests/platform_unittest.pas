{ platform_unittest - does the system give what blaise.platform promises, and
  the compiler what it should?
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit platform_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.platform, blaise.testing;

{ the smallest piece of memory that the system gives }
const
  PAGE = 4096;

{ time never goes backwards }
procedure Clock;
var a, b: Int64; i: LongInt; Back: Boolean;
begin
  a := PlatformMicros;
  EXPECT_TRUE(a >= 0);
  Back := False;
  b := a;
  for i := 1 to 100000 do
  begin
    b := PlatformMicros;
    if b < a then Back := True;
    a := b;
  end;
  EXPECT_FALSE(Back, 'the clock went backwards');
end;

{ 32 bytes, twice; if they are alike, it is no chance }
procedure Chance;
var a, b: array[0..31] of Byte; i, Same: LongInt;
begin
  FillChar(a, SizeOf(a), 0);
  FillChar(b, SizeOf(b), 0);
  EXPECT_TRUE(PlatformRandom(@a, SizeOf(a)));
  EXPECT_TRUE(PlatformRandom(@b, SizeOf(b)));
  Same := 0;
  for i := 0 to High(a) do if a[i] = b[i] then Inc(Same);
  { usually none or one is the same }
  EXPECT_TRUE(Same < 16, 'two lots of chance are nearly the same');
end;

{ memory comes empty, at the beginning of a page, and can be closed for
  writing }
procedure Memory;
const Size = 64 * PAGE;
var p: PByte; i, Sum: LongInt;
begin
  p := PlatformMap(Size);
  EXPECT_TRUE(p <> nil);
  if p = nil then Exit;
  EXPECT_EQ(0, PtrUInt(p) mod PAGE);
  Sum := 0;
  for i := 0 to Size - 1 do Inc(Sum, p[i]);
  EXPECT_EQ(0, Sum);
  for i := 0 to Size - 1 do p[i] := i and 255;
  EXPECT_TRUE(PlatformProtect(p, Size, paRead));
  { what was written is still there }
  EXPECT_EQ(77, p[Size - 256 + 77]);
  EXPECT_TRUE(PlatformUnmap(p, Size));
end;

{ What a JavaScript compiler will do: write a function, run it, and write
  another in the same place, which must not run as the first. }
procedure LowMemory;
var
  P: array[0..2] of PByte;
  I: LongInt;
begin
  for I := 0 to 2 do
  begin
    P[I] := PlatformMapLow(1 shl 20);
    { so that an address fits into 32 bits }
    EXPECT_TRUE((P[I] <> nil) and (QWord(P[I] - PlatformLowBase) + 1 shl 20 <= QWord(1) shl 32), 'below 4 GB');
    { the heap for scripts counts on that }
    EXPECT_EQ(PtrUInt(P[I]) and $FFFF, 0);
    EXPECT_EQ(P[I][0] + P[I][1 shl 20 - 1], 0);
    P[I][0] := I + 1;
    P[I][1 shl 20 - 1] := I + 1;
  end;
  { each piece has its own number, so none lies upon another }
  EXPECT_EQ(P[0][0] * 100 + P[1][0] * 10 + P[2][0], 123);
  for I := 0 to 2 do
    PlatformUnmap(P[I], 1 shl 20);
end;

procedure CodeMadeAtRunTime;
type
  TAdd = function(a, b: LongInt): LongInt;
const
{$ifdef CPUAARCH64}
  Add: array[0..1] of LongWord = ($0B010000, $D65F03C0);      { add w0, w0, w1; ret }
  Sub: array[0..1] of LongWord = ($4B010000, $D65F03C0);      { sub w0, w0, w1; ret }
{$endif}
{$if defined(CPUX86_64) and defined(WINDOWS)}
  { it hands over the numbers in other registers }
  Add: array[0..4] of Byte = ($89, $C8, $01, $D0, $C3);       { mov eax, ecx; add eax, edx; ret }
  Sub: array[0..4] of Byte = ($89, $C8, $29, $D0, $C3);       { mov eax, ecx; sub eax, edx; ret }
{$elseif defined(CPUX86_64)}
  Add: array[0..4] of Byte = ($89, $F8, $01, $F0, $C3);       { mov eax, edi; add eax, esi; ret }
  Sub: array[0..4] of Byte = ($89, $F8, $29, $F0, $C3);       { mov eax, edi; sub eax, esi; ret }
{$ifend}
var p: Pointer; f: TAdd;
begin
  p := PlatformMap(PAGE);
  EXPECT_TRUE(p <> nil);
  if p = nil then Exit;
  { from now on f calls whatever stands there }
  @f := p;
  Move(Add, p^, SizeOf(Add));
  EXPECT_TRUE(PlatformProtect(p, PAGE, paReadExecute));
  EXPECT_EQ(42, f(40, 2));
  { open for writing again, and no longer for running }
  EXPECT_TRUE(PlatformProtect(p, PAGE, paReadWrite));
  Move(Sub, p^, SizeOf(Sub));
  EXPECT_TRUE(PlatformProtect(p, PAGE, paReadExecute));
  EXPECT_EQ(38, f(40, 2));
  EXPECT_TRUE(PlatformUnmap(p, PAGE));
end;

{ an object that points to itself in two ways }
type
  TOwn = class
    Previous, Next: TOwn;
  end;

  TOwner = class
    Root: TOwn;
    constructor Create;
  end;

constructor TOwner.Create;
begin
  inherited Create;
  Root := TOwn.Create;
  Root.Next := Root;
  { at the same offset as Root itself }
  Root.Previous := Root;
end;

{ An assignment that Free Pascal loses without tools/fpc.patch }
procedure OwnField;
var Owner: TOwner;
begin
  Owner := TOwner.Create;
  EXPECT_TRUE(Owner.Root.Previous = Owner.Root, 'this compiler does not have tools/fpc.patch');
  Owner.Root.Free;
  Owner.Free;
end;

function AllWithin(A, B, C: SizeInt): Boolean; inline;
begin
  Result := (A >= 0) and (B >= 0) and (B <= C);
end;

{ and a condition that it gets wrong without that patch }
procedure TwoKnownBounds;
var C: SizeInt;
begin
  C := 20;
  EXPECT_TRUE(AllWithin(4, 2, C), 'this compiler does not have tools/fpc.patch');
  EXPECT_TRUE(AllWithin(2, 4, C));
  EXPECT_FALSE(AllWithin(4, 21, C));
end;

{ a function that uses the variables of the one around it }
type
  TGive = function(A: LongInt): LongInt is nested;

function WithArgument(Give: TGive): LongInt;
var Base: LongInt;

  function Sum(A, B: LongInt): LongInt;
  begin
    Result := Base + A + B;
  end;

begin
  { both the outer call and the one in its argument need their own
    surroundings }
  Base := 1000;
  Result := Sum(10, Give(2));
end;

{ and a call in the argument of another one, both nested }
procedure NestedArgument;
var More: LongInt;

  function Give(A: LongInt): LongInt;
  begin
    Result := A + More;
  end;

begin
  More := 3;
  EXPECT_EQ(1015, WithArgument(Give));
end;

type
  TPart = record
    First, Last: LongInt;
    { more than goes into registers }
    Rest: array[0..5] of LongInt;
  end;

{ divides a piece in two, down to pieces of length 1, and writes the length of
  each as a digit }
procedure Halve(const Part: TPart; Level: LongInt; var Sum: LongInt);
var
  Parts: array[0..1] of TPart;
  Middle: LongInt;
begin
  if Level = 0 then
  begin
    Sum := Sum * 10 + Part.Last - Part.First;
    Exit;
  end;
  Middle := (Part.First + Part.Last) div 2;
  Parts[1].First := Middle;
  Parts[0].First := Part.First;
  Parts[0].Last := Middle;
  Parts[1].Last := Part.Last;
  Halve(Parts[0], Level - 1, Sum);
  Halve(Parts[1], Level - 1, Sum);
end;

{ and a routine that ends with a call of itself, for something that is its own }
procedure CallAtTheEnd;
var
  Part: TPart;
  Sum: LongInt;
begin
  Part.First := 0;
  Part.Last := 8;
  Sum := 0;
  Halve(Part, 3, Sum);
  { eight pieces of length 1 }
  EXPECT_EQ(11111111, Sum);
end;

{ the common subexpressions would hide it }
{$push}{$optimization nocse}
type
  TValue = type LongWord;

{ which numbers above the smallest kind count as numbers }
var
  Kinds: array[0..3] of LongInt = (0, 11, 12, 0);

function IsSmall(V: TValue): Boolean; inline;
begin
  Result := V and 1 = 0;
end;

function IsNumber(V: TValue): Boolean; inline;
begin
  Result := (V and 1 = 0) or (Kinds[V shr 1] = 11);
end;

function Half(V: TValue): LongInt; noinline;
begin
  Result := V shr 1;
end;

{ the two tests stand one after the other, and the second one was once left
  out }
function Describe(V, Last: TValue): LongInt;
begin
  Result := 0;
  if V <> Last then
    Result := Half(Last);
  if IsSmall(V) or IsNumber(V) then
    Exit(Half(V));
  Result := Result + Half(V) + 10;
end;
{$pop}

{ two jumps after tests of the same bit }
procedure TwoTestsOfABit;
begin
  EXPECT_EQ(1, Describe(3, 3));
  EXPECT_EQ(2, Describe(4, 4));
  EXPECT_EQ(12, Describe(5, 5));
end;

{ a server and a client on this computer, both in this program }
procedure Sockets;
var
  Port: Word;
  Listener, Server, Client: TPlatformSocket;
  Poll: array[0..1] of TPlatformPoll;
  Error: TPlatformSocketError;
  Big, Come: RawByteString;
  Buf: array[0..9999] of Byte;
  Done, Sent: SizeInt;
  Rounds: LongInt;

  procedure Want(Index: LongInt; Socket: TPlatformSocket; ToRead, ToWrite: Boolean);
  begin
    Poll[Index].Socket := Socket;
    Poll[Index].WantRead := ToRead;
    Poll[Index].WantWrite := ToWrite;
  end;

begin
  Port := 0;
  EXPECT_TRUE(PlatformListen(Port, Listener));
  EXPECT_TRUE(Port <> 0);
  if Listener = NoSocket then Exit;
  EXPECT_TRUE(PlatformAccept(Listener) = NoSocket, 'nobody has come yet');

  Error := PlatformConnect(#127#0#0#1, Port, False, Client);
  EXPECT_TRUE(Error in [pseOk, pseWouldBlock]);
  Want(0, Client, False, True);
  Want(1, Listener, True, False);
  EXPECT_TRUE(PlatformPoll(Poll, 5000000));
  if not Poll[0].CanWrite then
  begin
    Want(1, NoSocket, False, False);
    EXPECT_TRUE(PlatformPoll(Poll, 5000000));
  end;
  EXPECT_TRUE(PlatformConnected(Client) = pseOk);
  Want(0, Listener, True, False);
  Want(1, NoSocket, False, False);
  EXPECT_TRUE(PlatformPoll(Poll, 5000000));
  Server := PlatformAccept(Listener);
  EXPECT_TRUE(Server <> NoSocket);

  { nothing to read, and it says so at once and after a while }
  EXPECT_TRUE(PlatformReceive(Client, @Buf, SizeOf(Buf), Done) = pseWouldBlock);
  Want(0, Client, True, False);
  EXPECT_FALSE(PlatformPoll(Poll, 20000));
  EXPECT_FALSE(Poll[0].CanRead);

  { more than fits in between, so that both sides have to wait }
  SetLength(Big, 3000000);
  for Done := 1 to Length(Big) do Big[Done] := AnsiChar(Done * 7 shr 3 and 255);
  Come := '';
  Sent := 0;
  Rounds := 0;
  while (Length(Come) < Length(Big)) and (Rounds < 100000) do
  begin
    Inc(Rounds);
    Want(0, Server, False, Sent < Length(Big));
    Want(1, Client, True, False);
    if not PlatformPoll(Poll, 5000000) then Break;
    if Poll[0].CanWrite then
    begin
      Error := PlatformSend(Server, @Big[Sent + 1], Length(Big) - Sent, Done);
      if not (Error in [pseOk, pseWouldBlock]) then Break;
      Inc(Sent, Done);
      if Sent = Length(Big) then PlatformShutdown(Server);
    end;
    if Poll[1].CanRead then
    begin
      Error := PlatformReceive(Client, @Buf, SizeOf(Buf), Done);
      if not (Error in [pseOk, pseWouldBlock]) then Break;
      SetLength(Come, Length(Come) + Done);
      if Done > 0 then Move(Buf, Come[Length(Come) - Done + 1], Done);
    end;
  end;
  EXPECT_TRUE(Come = Big, 'what was sent has come');

  { the end; the other direction still works }
  Want(0, Client, True, False);
  Want(1, NoSocket, False, False);
  EXPECT_TRUE(PlatformPoll(Poll, 5000000));
  EXPECT_TRUE(PlatformReceive(Client, @Buf, SizeOf(Buf), Done) = pseOk);
  EXPECT_EQ(0, Done);
  EXPECT_TRUE(PlatformSend(Client, PAnsiChar('back'), 4, Done) = pseOk);
  EXPECT_EQ(4, Done);
  Want(0, Server, True, False);
  EXPECT_TRUE(PlatformPoll(Poll, 5000000));
  EXPECT_TRUE(PlatformReceive(Server, @Buf, SizeOf(Buf), Done) = pseOk);
  EXPECT_EQ(4, Done);
  PlatformCloseSocket(Server);
  EXPECT_TRUE(Server = NoSocket);
  PlatformCloseSocket(Client);
  PlatformCloseSocket(Listener);

  { nobody listens there any more }
  Error := PlatformConnect(#127#0#0#1, Port, False, Client);
  if Error = pseWouldBlock then
  begin
    Want(0, Client, False, True);
    EXPECT_TRUE(PlatformPoll(Poll, 5000000));
    Error := PlatformConnected(Client);
  end;
  EXPECT_TRUE(Error = pseRefused);
  PlatformCloseSocket(Client);
  EXPECT_TRUE(PlatformConnect('abc', 80, False, Client) = pseAddressInvalid);
end;

{ a file that is written, listed, read in parts and written again }
procedure Files;
const
  kFolder = '/tmp/blaise-test/within';
var
  Bytes: RawByteString;
  Names: TPlatformNames;
begin
  EXPECT_TRUE(PlatformMakeFolder(kFolder));
  { making it once more does no harm }
  EXPECT_TRUE(PlatformMakeFolder(kFolder));
  EXPECT_TRUE(PlatformWriteFile(kFolder + '/some file', '0123456789'));
  EXPECT_TRUE(PlatformFilePart(kFolder + '/some file', 3, 4, Bytes));
  EXPECT_EQ('3456', Bytes);
  { less than was asked for }
  EXPECT_TRUE(PlatformFilePart(kFolder + '/some file', 8, 100, Bytes));
  EXPECT_EQ('89', Bytes);
  EXPECT_FALSE(PlatformFilePart(kFolder + '/no file', 0, 1, Bytes));
  { the new text is shorter, and nothing of the old one stays }
  EXPECT_TRUE(PlatformWriteFile(kFolder + '/some file', 'abc'));
  EXPECT_TRUE(PlatformFile(kFolder + '/some file', 100, Bytes));
  EXPECT_EQ('abc', Bytes);
  { behind what is there, and into a file that is new }
  EXPECT_TRUE(PlatformAppendFile(kFolder + '/some file', 'def'));
  EXPECT_TRUE(PlatformFile(kFolder + '/some file', 100, Bytes));
  EXPECT_EQ('abcdef', Bytes);
  EXPECT_TRUE(PlatformAppendFile(kFolder + '/part', ''));
  EXPECT_TRUE(PlatformAppendFile(kFolder + '/part', 'x'));
  EXPECT_TRUE(PlatformRenameFile(kFolder + '/part', kFolder + '/whole'));
  EXPECT_FALSE(PlatformFile(kFolder + '/part', 100, Bytes));
  EXPECT_TRUE(PlatformFile(kFolder + '/whole', 100, Bytes));
  EXPECT_EQ('x', Bytes);
  EXPECT_TRUE(PlatformDeleteFile(kFolder + '/whole'));
  EXPECT_FALSE(PlatformDeleteFile(kFolder + '/whole'));
  EXPECT_FALSE(PlatformAppendFile(kFolder + '/none/file', 'abc'));
  { a folder that is not there }
  EXPECT_FALSE(PlatformWriteFile(kFolder + '/none/file', 'abc'));
  Names := PlatformFolder(kFolder);
  EXPECT_EQ(1, Length(Names));
  if Length(Names) = 1 then
  begin
    EXPECT_EQ('some file', Names[0].Name);
    EXPECT_FALSE(Names[0].IsFolder);
    EXPECT_EQ(6, Names[0].Size);
    { just now, but the clock of a disk may be coarse }
    EXPECT_TRUE(Abs(Names[0].Modified - PlatformTimeOfDay div 1000000) < 10, 'the time of the file');
  end;
  Names := PlatformFolder('/tmp/blaise-test');
  EXPECT_EQ(1, Length(Names));
  if Length(Names) = 1 then EXPECT_TRUE(Names[0].IsFolder);
  EXPECT_EQ(0, Length(PlatformFolder('/no/such/folder')));
  { on Windows the drive comes in front }
  EXPECT_EQ(Pos(kFolder + '/some file', PlatformFullName(kFolder + '/some file')) - 1,
    Length(PlatformFullName(kFolder)) - Length(kFolder));
  EXPECT_TRUE(PlatformFullName(kFolder) <> '');
  EXPECT_EQ('', PlatformFullName('/no/such/folder'));
  EXPECT_EQ('', PlatformFullName(''));
  { the folder in which the test runs }
  EXPECT_TRUE(PlatformFullName('.') <> '');
  EXPECT_TRUE(PlatformFullName('.') <> '.');
end;

type
  { counts how many of its kind there are }
  TCounted = class(TInterfacedObject)
    destructor Destroy; override;
  end;

  TText = record
    S: UnicodeString;
  end;

  { fields of all the kinds that are counted, with others between them and a record within }
  TMixed = record
    Small: Byte;
    Text: TText;
    Counted: IInterface;
    List: array of LongInt;
    Places: array[0..2] of Word;
    Name: RawByteString;
    Number: Double;
  end;

  TPackedText = packed record
    Small: Byte;
    S: UnicodeString;
  end;

var
  Alive: LongInt;

destructor TCounted.Destroy;
begin
  Dec(Alive);
  inherited Destroy;
end;

function MakeMixed(I: LongInt): TMixed;
begin
  Result.Small := I;
  Result.Text.S := UnicodeString(IntToStr(I));
  Inc(Alive);
  Result.Counted := TCounted.Create;
  Result.List := nil;
  SetLength(Result.List, I);
  Result.Places[2] := I * 3;
  Result.Name := 'n' + RawByteString(IntToStr(I));
  Result.Number := I / 2;
end;

function MakePacked(I: LongInt): TPackedText;
begin
  Result.Small := I;
  Result.S := UnicodeString(IntToStr(I * 10));
end;

{ a parameter by value is a copy, which may be changed }
function TextOf(V: TMixed): string;
begin
  Result := Format('%d %s %d %d %s %.1f %d', [V.Small, string(V.Text.S), Length(V.List), V.Places[2], string(V.Name),
    V.Number, Ord(V.Counted <> nil)]);
  V.Text.S := 'gone';
  V.Counted := nil;
  SetLength(V.List, 0);
end;

procedure ThrowWith(I: LongInt);
var
  M: TMixed;
  P: TPackedText;
begin
  M := MakeMixed(I);
  P := MakePacked(I);
  if P.Small = I then
    raise Exception.Create(TextOf(M));
end;

{ How the compiler clears, copies and finishes records with fields that are counted: see tools/fpc.patch. Nothing may
  be lost, and nothing may stay. }
procedure RecordsWithStrings;

  procedure Use;
  var
    Items: array[0..3] of TMixed;
    Other, Empty: TMixed;
    A, B: TPackedText;
    I: LongInt;
  begin
    EXPECT_EQ('', string(Empty.Text.S));
    EXPECT_TRUE(Empty.List = nil);
    for I := 0 to 3 do
      Items[I] := MakeMixed(I + 1);
    EXPECT_EQ(4, Alive);
    { onto itself, and round }
    Items[2] := Items[2];
    Other := Items[0];
    Items[0] := Items[1];
    Items[1] := Other;
    EXPECT_EQ('2 2 2 6 n2 1.0 1', TextOf(Items[0]));
    EXPECT_EQ('1 1 1 3 n1 0.5 1', TextOf(Items[1]));
    EXPECT_EQ('3 3 3 9 n3 1.5 1', TextOf(Items[2]));
    EXPECT_EQ(4, Alive);
    { the third and the last one lose their only user }
    Items[2] := Items[1];
    Items[3] := Default(TMixed);
    EXPECT_EQ(2, Alive);
    { a copy of the text goes its own way }
    Other.Text.S := Other.Text.S + '!';
    EXPECT_EQ('1', string(Items[1].Text.S));
    A := MakePacked(7);
    B := A;
    A := MakePacked(8);
    EXPECT_EQ('70 80', string(B.S + ' ' + A.S));
    try
      ThrowWith(5);
    except
      on E: Exception do
        EXPECT_EQ('5 5 5 15 n5 2.5 1', E.Message);
    end;
    EXPECT_EQ(2, Alive);
  end;

begin
  Alive := 0;
  Use;
  EXPECT_EQ(0, Alive);
end;

procedure RegisterTests;
begin
  TEST('Platform', 'Files', @Files);
  TEST('CompilerTest', 'OwnField', OwnField);
  TEST('CompilerTest', 'TwoKnownBounds', TwoKnownBounds);
  TEST('CompilerTest', 'NestedArgument', NestedArgument);
  TEST('CompilerTest', 'CallAtTheEnd', CallAtTheEnd);
  TEST('CompilerTest', 'TwoTestsOfABit', TwoTestsOfABit);
  TEST('CompilerTest', 'RecordsWithStrings', RecordsWithStrings);
  TEST('Platform', 'Clock', @Clock);
  TEST('Platform', 'Chance', @Chance);
  TEST('Platform', 'Memory', @Memory);
  TEST('Platform', 'LowMemory', @LowMemory);
  TEST('Platform', 'Sockets', @Sockets);
  TEST('Platform', 'CodeMadeAtRunTime', @CodeMadeAtRunTime);
end;

end.
