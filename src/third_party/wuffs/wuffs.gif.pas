{ wuffs.gif - reads GIF pictures. After std/gif/decode_gif.wuffs and std/lzw/decode_lzw.wuffs of Wuffs 0.3, which is
  in Chromium 150's third_party/wuffs, as Skia's src/codec/SkWuffsCodec.cpp uses it. Copyright 2017-2023 The Wuffs
  Authors. Pascal version copyright (c) 2026 telperion2025. MIT licence, see licences/wuffs.txt.

  What is different here:
  - All of a file is there from the beginning.
  - Of one that moves only the first picture is read. }
unit wuffs.gif;

{$mode delphi}{$H+}{$pointermath on}

interface

uses SysUtils;

type
  TGifDecoder = class
  private type
    { blue, green, red and alpha }
    TPalette = array[Byte] of LongWord;
  private
    FData: TBytes;
    { where to read on }
    FAt: SizeInt;
    FWidth, FHeight: LongInt;
    { where in it the first picture is }
    FLeft, FTop, FRight, FBottom: LongInt;
    FPalette: TPalette;
    FTransparentIndex: LongInt;
    function Has(Count: SizeInt): Boolean; inline;
    function TakeByte: Byte; inline;
    function TakeWord: LongInt; inline;
    function ReadPalette(Flags: Byte): Boolean;
    function SkipBlocks: Boolean;
    function ReadExtension: Boolean;
    function JoinBlocks: TBytes;
  public
    constructor Create(const Data: TBytes);
    { what comes before the first picture. False if there is none }
    function ReadInfo: Boolean;
    { Pixels are all 0, and Stride pixels from one line to the next. False if some of the picture is not there, or
      broken: then only what comes before that is drawn }
    function ReadPixels(Pixels: PLongWord; Stride: SizeInt): Boolean;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
  end;

implementation

uses Math;

const
  { codes have at most 12 bits }
  kLastCode = 4095;

type
  { gets the colours one after the other, and knows where they belong }
  TPlacer = record
    Pixels: PLongWord;
    Stride: SizeInt;
    Left, Top, Right, Bottom, Height: LongInt;
    X, Y: LongInt;
    { 4 to 1: lines are left out, and come later. 0: they do not }
    Interlace: LongInt;
    { while they are not there the one above stands for them }
    Replicates: Boolean;
    procedure EndLine;
    procedure Place(Color: LongWord); inline;
    function IsFull: Boolean; inline;
  end;

  { what a code stands for is what Before does, and then Last }
  TCodeEntry = record
    Before: Word;
    Last, First: Byte;
    Count: LongInt;
  end;

{ TPlacer }

function TPlacer.IsFull: Boolean;
begin
  Result := Y >= Bottom;
end;

procedure TPlacer.EndLine;
const
  { by Interlace: where the lines begin that come next, how far they are from each other, and how many they stand for }
  kStart: array[1..3] of LongInt = (1, 2, 4);
  kDelta: array[0..4] of LongInt = (1, 2, 4, 8, 8);
  kCount: array[0..4] of LongInt = (0, 1, 2, 4, 8);
var
  Line: LongInt;
begin
  { the next line begins on the left }
  X := Left;
  { the lines that come later are filled with this one for now }
  if (Interlace > 1) and Replicates then
    for Line := Y + 1 to Min(Y + kCount[Interlace], Bottom) - 1 do
      Move(Pixels[Y * Stride + Left], Pixels[Line * Stride + Left], (Right - Left) * SizeOf(LongWord));
  Y := Y + kDelta[Interlace];
  { the end of a pass: the next one begins further up, with lines closer together }
  while (Interlace > 0) and (Y >= Bottom) do
  begin
    Dec(Interlace);
    if Interlace > 0 then
      Y := Top + kStart[Interlace];
  end;
end;

procedure TPlacer.Place(Color: LongWord);
begin
  { pixel by pixel, from left to right }
  Pixels[Y * Stride + X] := Color;
  Inc(X);
  if X = Right then
    EndLine;
end;

{ TGifDecoder }

constructor TGifDecoder.Create(const Data: TBytes);
begin
  inherited Create;
  FData := Data;
  { no colour is transparent until one is named }
  FTransparentIndex := -1;
end;

{ are there so many bytes left? }
function TGifDecoder.Has(Count: SizeInt): Boolean;
begin
  Result := FAt + Count <= Length(FData);
end;

function TGifDecoder.TakeByte: Byte;
begin
  Result := FData[FAt];
  Inc(FAt);
end;

{ two bytes, the lower one first }
function TGifDecoder.TakeWord: LongInt;
begin
  Result := FData[FAt] or FData[FAt + 1] shl 8;
  Inc(FAt, 2);
end;

{ colours that are not there are black }
function TGifDecoder.ReadPalette(Flags: Byte): Boolean;
var
  Count, I: LongInt;
begin
  FillDWord(FPalette, Length(FPalette), $FF000000);
  { the flags tell the number of colours: 2 to 256 }
  Count := 2 shl (Flags and 7);
  Result := Has(Count * 3);
  if Result then
    for I := 0 to Count - 1 do
    begin
      FPalette[I] := $FF000000 or LongWord(FData[FAt]) shl 16 or LongWord(FData[FAt + 1]) shl 8 or FData[FAt + 2];
      Inc(FAt, 3);
    end;
end;

{ False if the end does not come }
function TGifDecoder.SkipBlocks: Boolean;
var
  Size: LongInt;
begin
  { each block has its length before it, and an empty one is the last }
  while Has(1) do
  begin
    Size := TakeByte;
    if Size = 0 then
      Exit(True);
    Inc(FAt, Size);
  end;
  Result := False;
end;

{ all but the one that says which index is no colour is passed over }
function TGifDecoder.ReadExtension: Boolean;
const
  kGraphicControl = $F9;
var
  Flags: Byte;
begin
  if not Has(1) then
    Exit(False);
  if TakeByte <> kGraphicControl then
    Exit(SkipBlocks);
  if not Has(6) or (TakeByte <> 4) then
    Exit(False);
  Flags := TakeByte;
  { how long it is shown }
  TakeWord;
  FTransparentIndex := TakeByte;
  { the lowest flag says whether there is one at all }
  if Flags and 1 = 0 then
    FTransparentIndex := -1;
  Result := TakeByte = 0;
end;

function TGifDecoder.ReadInfo: Boolean;
const
  kExtension = $21;
  kImage = $2C;
var
  Flags, Kind: Byte;
begin
  Result := False;
  { GIF87a or GIF89a }
  if (Length(FData) < 13) or (FData[0] <> Ord('G')) or (FData[1] <> Ord('I')) or (FData[2] <> Ord('F')) or
    (FData[3] <> Ord('8')) or not (FData[4] in [Ord('7'), Ord('9')]) or (FData[5] <> Ord('a')) then
    Exit;
  FAt := 6;
  { the size of the whole }
  FWidth := TakeWord;
  FHeight := TakeWord;
  Flags := TakeByte;
  { the colour of the background, which nobody minds, and how high a pixel is }
  TakeWord;
  { without a palette everything is black }
  FillDWord(FPalette, Length(FPalette), $FF000000);
  if (Flags and $80 <> 0) and not ReadPalette(Flags) then
    Exit;
  { what stands before the first picture }
  repeat
    if not Has(1) then
      Exit;
    Kind := TakeByte;
    if (Kind = kExtension) and not ReadExtension then
      Exit;
  until Kind <> kExtension;
  { a picture must follow, with its place and size }
  if (Kind <> kImage) or not Has(8) then
    Exit;
  FLeft := TakeWord;
  FTop := TakeWord;
  FRight := FLeft + TakeWord;
  FBottom := FTop + TakeWord;
  { a picture that is larger than the whole makes that larger }
  FWidth := Max(FWidth, FRight);
  FHeight := Max(FHeight, FBottom);
  Result := (FWidth > 0) and (FHeight > 0);
end;

{ what is in the blocks up to the empty one, or as many of them as there are }
function TGifDecoder.JoinBlocks: TBytes;
var
  Size, Total: LongInt;
begin
  Result := nil;
  { there cannot be more than what is left }
  SetLength(Result, Length(FData) - FAt);
  Total := 0;
  while Has(1) do
  begin
    Size := TakeByte;
    if Size = 0 then
      Break;
    { the last one may break off }
    Size := Min(Size, Length(FData) - FAt);
    if Size > 0 then
      Move(FData[FAt], Result[Total], Size);
    Inc(FAt, Size);
    Inc(Total, Size);
  end;
  SetLength(Result, Total);
end;

function TGifDecoder.ReadPixels(Pixels: PLongWord; Stride: SizeInt): Boolean;
var
  Flags, LiteralWidth, First: Byte;
  Packed_: TBytes;
  Placer: TPlacer;
  Codes: array[0..kLastCode] of TCodeEntry;
  Output: array[0..kLastCode + 1] of Byte;
  I, Count, ClearCode, EndCode, SaveCode, PrevCode, Code, C, Width, Bits, NumBits: LongInt;
begin
  Result := False;
  if not Has(1) then
    Exit;
  { a palette of its own takes the place of the common one }
  Flags := TakeByte;
  if (Flags and $80 <> 0) and not ReadPalette(Flags) or not Has(1) then
    Exit;
  { this colour stays transparent }
  if FTransparentIndex >= 0 then
    FPalette[FTransparentIndex] := 0;
  { how many bits the colours have }
  LiteralWidth := TakeByte;
  if (LiteralWidth > 8) or (FLeft = FRight) or (FTop = FBottom) then
    Exit;
  Packed_ := JoinBlocks;

  { where the pixels go }
  Placer.Pixels := Pixels;
  Placer.Stride := Stride;
  Placer.Left := FLeft;
  Placer.Top := FTop;
  Placer.Right := FRight;
  Placer.Bottom := FBottom;
  Placer.X := FLeft;
  Placer.Y := FTop;
  Placer.Interlace := 0;
  { the lines may come in four passes }
  if Flags and $40 <> 0 then
    Placer.Interlace := 4;
  { with transparent pixels the lines below are left empty }
  Placer.Replicates := FTransparentIndex < 0;

  { two codes stand behind the colours: to begin again, and the end }
  ClearCode := 1 shl LiteralWidth;
  EndCode := ClearCode + 1;
  FillChar(Codes, SizeOf(Codes), 0);
  { the first codes stand for one colour each }
  for I := 0 to ClearCode - 1 do
  begin
    Codes[I].Last := I;
    Codes[I].First := I;
    Codes[I].Count := 1;
  end;
  { what the next new code will be, and which one came last }
  SaveCode := EndCode;
  PrevCode := EndCode;
  Width := LiteralWidth + 1;
  Bits := 0;
  NumBits := 0;
  I := 0;
  { until all lines are there }
  while not Placer.IsFull do
  begin
    { enough bits for one code, the lowest first }
    while (NumBits < Width) and (I < Length(Packed_)) do
    begin
      Bits := Bits or Packed_[I] shl NumBits;
      Inc(NumBits, 8);
      Inc(I);
    end;
    { the data end before the picture does }
    if NumBits < Width then
      Exit;
    Code := Bits and (1 shl Width - 1);
    Bits := Bits shr Width;
    Dec(NumBits, Width);
    { all codes that were made are forgotten }
    if Code = ClearCode then
    begin
      SaveCode := EndCode;
      PrevCode := EndCode;
      Width := LiteralWidth + 1;
      Continue;
    end;
    { the end, or a code that does not exist yet }
    if (Code = EndCode) or (Code > SaveCode) then
      Exit;
    { the one that is made just now: what came before, and its beginning once more }
    C := Code;
    if Code = SaveCode then
      C := PrevCode;
    First := Codes[C].First;
    Count := Codes[C].Count;
    if Code = SaveCode then
    begin
      Output[Count] := First;
      Inc(Count);
    end;
    { from its end to its beginning }
    while Codes[C].Count > 1 do
    begin
      Output[Codes[C].Count - 1] := Codes[C].Last;
      C := Codes[C].Before;
    end;
    Output[0] := First;
    { the colours of the code }
    for C := 0 to Count - 1 do
      if not Placer.IsFull then
        Placer.Place(FPalette[Output[C]]);
    { a new code: what the last one stood for, and the first colour of this one }
    if SaveCode <= kLastCode then
    begin
      if PrevCode <> EndCode then
      begin
        Codes[SaveCode].Before := PrevCode;
        Codes[SaveCode].Last := First;
        Codes[SaveCode].First := Codes[PrevCode].First;
        Codes[SaveCode].Count := Codes[PrevCode].Count + 1;
      end;
      Inc(SaveCode);
      { the codes have grown too large for their bits }
      if (Width < 12) and (SaveCode shr Width <> 0) then
        Inc(Width);
      PrevCode := Code;
    end;
  end;
  Result := True;
end;

end.
