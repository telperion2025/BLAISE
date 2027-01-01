{ harfbuzz.kern - the older table of a font that says how much closer two letters
  are than others. After HarfBuzz d639197ed529's src/hb-kern.hh,
  hb-ot-kern-table.hh and a part of hb-aat-layout-kerx-table.hh, which Chromium
  150 has. Copyright 2017-2018 Google, Inc. and others. Pascal version copyright
  (c) 2026 Andrew Christison. MIT licence, see licences/harfbuzz.txt.

  What is different here:
  - Subtables of format 1, with a state machine, are left out: they are only in
    old fonts of Apple's. }
unit harfbuzz.kern;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses skrifa.font_data, harfbuzz.layout, harfbuzz.buffer;

type
  THbKern = class
  private type
    TSubtable = record
      { from its header on }
      Data: TFontData;
      HeaderSize: LongInt;
      Format: Byte;
      Horizontal, CrossStream, Variation: Boolean;
    end;
  private
    FFace: THbFace;
    FSubtables: array of TSubtable;
    { False if there is no table, or nothing in it that can be used }
    FHasData: Boolean;
    { how much closer this pair is }
    function KerningOf(const S: TSubtable; Left, Right: LongWord): LongInt;
    procedure ApplySubtable(const S: TSubtable; Font: THbFont; Buffer: THarfBuzzBuffer; Mask: LongWord);
  public
    constructor Create(Face: THbFace);
    { True for tables of Apple that do more than kerning }
    function HasStateMachine: Boolean;
    { kerning that moves letters up or down }
    function HasCrossStream: Boolean;
    procedure Apply(Font: THbFont; Buffer: THarfBuzzBuffer; Mask: LongWord);
    property HasData: Boolean read FHasData;
  end;

implementation

uses skrifa.font, harfbuzz.unicode, harfbuzz.apply;

const
  { of THbGlyphPosition.AttachType }
  kAttachCursive = 2;

constructor THbKern.Create(Face: THbFace);
var Table, Rest: TFontData; IsApple: Boolean; I, Count, At_, Size, Coverage: LongInt; S: TSubtable;
begin
  FFace := Face;
  Table := Face.Font.Table('kern');
  FHasData := Table.U32(0) <> 0;
  { the version is 0 in two bytes, or 1.0 in four }
  if not FHasData or (Table.U16(0) > 1) then Exit;
  IsApple := Table.U16(0) = 1;
  { Apple's and Microsoft's differ in all their headers }
  if IsApple then
  begin
    { a list of tables, each with a header of its own }
    Count := Table.U32(4);
    At_ := 8;
    S.HeaderSize := 8;
  end
  else begin
    Count := Table.U16(2);
    At_ := 4;
    S.HeaderSize := 6;
  end;
  { all tables one after the other }
  for I := 1 to Count do
  begin
    if not Table.Has(At_, S.HeaderSize) then Break;
    Rest := Table.From(At_);
    if IsApple then
    begin
      { how large it is, and what it is for }
      Size := Rest.U32(0);
      Coverage := Rest.U8(4);
      S.Format := Rest.U8(5);
      { there the bit says that it is for vertical text }
      S.Horizontal := Coverage and $80 = 0;
      S.CrossStream := Coverage and $40 <> 0;
      S.Variation := Coverage and $20 <> 0;
    end
    else begin
      { Microsoft's has only two bytes for the length }
      Size := Rest.U16(2);
      S.Format := Rest.U8(4);
      Coverage := Rest.U8(5);
      S.Horizontal := Coverage and 1 <> 0;
      S.CrossStream := Coverage and 4 <> 0;
      S.Variation := False;
    end;
    { The last one may be longer than its size, which has only two bytes, can say }
    S.Data := Rest;
    { all others end where the next one begins }
    if I < Count then
    begin
      if (Size < S.HeaderSize) or not Rest.Has(0, Size) then Break;
      S.Data := TFontData.Create(Rest.Data, Size);
    end;
    { only those that are whole }
    Insert(S, FSubtables, Length(FSubtables));
    Inc(At_, Size);
  end;
end;

{ such a table goes with other rules for spaces between marks }
function THbKern.HasStateMachine: Boolean;
var I: LongInt;
begin
  for I := 0 to High(FSubtables) do
    if FSubtables[I].Format = 1 then Exit(True);
  Result := False;
end;

{ moves glyphs up or down }
function THbKern.HasCrossStream: Boolean;
var I: LongInt;
begin
  for I := 0 to High(FSubtables) do
    if FSubtables[I].CrossStream then Exit(True);
  Result := False;
end;

{ the pairs are sorted, or in a table of classes }
function THbKern.KerningOf(const S: TSubtable; Left, Right: LongWord): LongInt;

  { of format 2: a number to add for the glyph, from a table at Offset }
  function ClassOf(Offset: LongInt; Glyph: LongWord): LongInt;
  var Table: TFontData; First: LongWord;
  begin
    Table := S.Data.From(Offset);
    First := Table.U16(0);
    { it isn't in the list, so it has no class }
    if (Glyph < First) or (Glyph - First >= Table.U16(2)) then Exit(0);
    Result := Table.U16(4 + LongInt(Glyph - First) * 2);
  end;

var
  Lo, Hi, M, Base, Glyphs, Values, Lefts, Rights: LongInt; Key, K: QWord; LeftClass, RightClass: LongInt;
begin
  Base := S.HeaderSize;
  Result := 0;
  case S.Format of
    0:
    begin
      { both glyphs as one number, as the list is in that order }
      Key := QWord(Left) shl 16 or Right;
      Lo := 0;
      Hi := LongInt(S.Data.U16(Base)) - 1;
      Inc(Base, 8);
      while Lo <= Hi do
      begin
        M := (Lo + Hi) shr 1;
        K := S.Data.U32(Base + M * 6);
        if K = Key then Exit(S.Data.I16(Base + M * 6 + 4));
        { it is halved again and again }
        if K < Key then Lo := M + 1 else Hi := M - 1;
      end;
    end;
    2:
    begin
      { the two classes together are where the number is, from the start of the subtable }
      M := ClassOf(S.Data.U16(Base + 2), Left) + ClassOf(S.Data.U16(Base + 4), Right);
      { it can't be in what stands before the numbers }
      if M >= S.Data.U16(Base + 6) then Result := S.Data.I16(M);
    end;
    3:
    begin
      Glyphs := S.Data.U16(Base);
      Values := S.Data.U8(Base + 2);
      Lefts := S.Data.U8(Base + 3);
      Rights := S.Data.U8(Base + 4);
      if (Left >= LongWord(Glyphs)) or (Right >= LongWord(Glyphs)) then Exit;
      { past the numbers themselves }
      Inc(Base, 6 + Values * 2);
      LeftClass := S.Data.U8(Base + LongInt(Left));
      RightClass := S.Data.U8(Base + Glyphs + LongInt(Right));
      if (LeftClass >= Lefts) or (RightClass >= Rights) then Exit;
      { the number for the two classes says which of the values it is }
      M := S.Data.U8(Base + Glyphs * 2 + LeftClass * Rights + RightClass);
      if M < Values then Result := S.Data.I16(S.HeaderSize + 6 + M * 2);
    end;
  end;
end;

procedure THbKern.ApplySubtable(const S: TSubtable; Font: THbFont; Buffer: THarfBuzzBuffer; Mask: LongWord);
var
  Context: THbApplyContext; I, J, Kern, Half: LongInt; Horizontal: Boolean; P: PHbGlyphPosition;
begin
  { the pair before may be another one in another text }
  Buffer.UnsafeToConcat;
  Context := THbApplyContext.Create(kHbGpos, Font, Buffer);
  try
    Context.LookupMask := Mask;
    Horizontal := HbIsHorizontal(Buffer.Direction);
    P := Buffer.Pos;
    I := 0;
    while I < Buffer.Len do
    begin
      { the feature is off, or no letter follows }
      if (Buffer.Info[I].Mask and Mask = 0) or not Context.NextBase(I, J) then
      begin
        Inc(I);
        Continue;
      end;
      Kern := KerningOf(S, Buffer.Info[I].Codepoint, Buffer.Info[J].Codepoint);
      if Kern <> 0 then
      begin
        if Horizontal then Kern := Font.EmScaleX(Kern) else Kern := Font.EmScaleY(Kern);
        { across the line }
        if S.CrossStream then
        begin
          { the second one is moved, and all that hang on it }
          if Horizontal then P[J].YOffset := Kern else P[J].XOffset := Kern;
          Include(Buffer.Scratch, kHbHasGposAttachment);
        end
        else begin
          { half of it before the second letter, and half after the first }
          Half := SarLongint(Kern, 1);
          Dec(Kern, Half);
          { along the line, or down }
          if Horizontal then
          begin
            Inc(P[I].XAdvance, Half);
            Inc(P[J].XAdvance, Kern);
            Inc(P[J].XOffset, Kern);
          end
          else begin
            Inc(P[I].YAdvance, Half);
            Inc(P[J].YAdvance, Kern);
            Inc(P[J].YOffset, Kern);
          end;
        end;
        { with a line between them there would be no kerning }
        Buffer.UnsafeToBreak(I, J + 1);
      end;
      { the second one is the first of the next pair }
      I := J;
    end;
  finally
    Context.Free;
  end;
end;

{ all tables one after the other }
procedure THbKern.Apply(Font: THbFont; Buffer: THarfBuzzBuffer; Mask: LongWord);
var I, J: LongInt; SeenCrossStream, IsReversed: Boolean;
begin
  Buffer.UnsafeToConcat;
  if Mask = 0 then Exit;
  { text from right to left is turned round for this, as the pairs are in the
    order of reading }
  SeenCrossStream := False;
  { the pairs are in the order of reading }
  IsReversed := HbIsBackward(Buffer.Direction);
  if IsReversed then Buffer.Reverse;
  for I := 0 to High(FSubtables) do
  begin
    { it is for text in the other direction }
    if FSubtables[I].Variation or (FSubtables[I].Horizontal <> HbIsHorizontal(Buffer.Direction)) then Continue;
    if FSubtables[I].CrossStream and not SeenCrossStream then
    begin
      { each hangs on the one before it }
      SeenCrossStream := True;
      for J := 0 to Buffer.Len - 1 do
      begin
        Buffer.Pos[J].AttachType := kAttachCursive;
        if HbIsForward(Buffer.Direction) then Buffer.Pos[J].AttachChain := -1 else Buffer.Pos[J].AttachChain := 1;
      end;
    end;
    ApplySubtable(FSubtables[I], Font, Buffer, Mask);
  end;
  { as it was }
  if IsReversed then Buffer.Reverse;
end;

end.
