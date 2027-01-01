{ blink.structured_clone_objects - copies and moves pictures, canvases, points and rectangles for
  blink.structured_clone.
  After bindings/core/v8/serialization/v8_script_value_serializer.cc and v8_script_value_deserializer.cc of Blink,
  Chromium 150.0.7871.323. Copyright The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE.
  What is different here: nothing is written as bytes. The objects are made at once in the page that gets them. }
unit blink.structured_clone_objects;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

procedure RegisterCloneOfObjects;

implementation

uses
  v8.isolate, gfx.transform, blink.canvas_rendering_context_host, blink.dom_geometry, blink.idl, blink.image_bitmap,
  blink.image_data, blink.offscreen_canvas, blink.script_wrappable, blink.serialized_value,
  blink.structured_clone, blink.v8_binding;

{ Throws a DOMException and does not come back. }
procedure Refuse(const Why: UnicodeString; Code: TDOMExceptionCode = TDOMExceptionCode.kDataCloneError);
begin
  Throw(NewDOMException(Code, Why));
end;

function ClonePoint(P: TDOMPoint): TDOMPoint;
begin
  Result := TDOMPoint.Create(P.X, P.Y, P.Z, P.W);
  Result.IsReadOnly := P.IsReadOnly;
end;

{ What structuredClone(), postMessage() and history.pushState() do with the objects of a page. nil means that it is none
  of those here, and somebody else may know it. }
function CloneObject(Obj: TScriptWrappable; Target: TRealm): TScriptWrappable;
var
  I: LongInt;
begin
  Result := nil;
  if Obj is TImageBitmap then
  begin
    if TImageBitmap(Obj).Image = nil then
      Refuse('An ImageBitmap is detached and could not be cloned.');
    if not TImageBitmap(Obj).IsClean then
      Refuse('Non-origin-clean ImageBitmap cannot be cloned.');
    { Pixels of a bitmap never change, so both can use the same ones. }
    Result := TImageBitmap.Create(TImageBitmap(Obj).Image, True);
  end
  else if Obj is TImageData then
  begin
    if TImageData(Obj).IsDetached then
      Refuse('An ImageData object is detached and could not be cloned.');
    Result := TImageData(Obj).CopyWith(CloneWithin(TImageData(Obj).Data));
  end
  else if Obj is TDOMPoint then
    Result := ClonePoint(TDOMPoint(Obj))
  else if Obj is TDOMRect then
  begin
    Result := TDOMRect.Create(TDOMRect(Obj).X, TDOMRect(Obj).Y, TDOMRect(Obj).Width, TDOMRect(Obj).Height);
    TDOMRect(Result).IsReadOnly := TDOMRect(Obj).IsReadOnly;
  end
  else if Obj is TDOMQuad then
  begin
    Result := TDOMQuad.Create;
    for I := 0 to 3 do
      TDOMQuad(Result).Points[I] := ClonePoint(TDOMQuad(Obj).Points[I]);
  end
  else if Obj is TDOMMatrix then
  begin
    Result := TDOMMatrix.Create(TDOMMatrix(Obj).Matrix, TDOMMatrix(Obj).Is2D);
    TDOMMatrix(Result).IsReadOnly := TDOMMatrix(Obj).IsReadOnly;
  end
  else if Obj is TOffscreenCanvas then
    Refuse('An OffscreenCanvas could not be cloned because it was not transferred.');
end;

{ Those that may be in the list of "transfer": they are not copied, but change hands, and the old object is empty
  afterwards. }
function CanMove(Obj: TScriptWrappable): Boolean;
begin
  Result := (Obj is TImageBitmap) or (Obj is TOffscreenCanvas);
end;

{ Gives the inside of the object to a new one, in the realm of whoever gets it. }
function MoveObject(Obj: TScriptWrappable; Target: TRealm): TScriptWrappable;
var
  Host: TCanvasHost;
begin
  if Obj is TImageBitmap then
  begin
    if TImageBitmap(Obj).Image = nil then
      Refuse('An ImageBitmap is detached and could not be cloned.');
    if not TImageBitmap(Obj).IsClean then
      Refuse('Non-origin-clean ImageBitmap cannot be transferred.');
    Result := TImageBitmap.Create(TImageBitmap(Obj).Image, True);
    TImageBitmap(Obj).Image := nil;
    Exit;
  end;
  Host := TOffscreenCanvas(Obj).Host;
  if Host = nil then
    Refuse('An OffscreenCanvas could not be cloned because it was detached.');
  if Host.Context <> nil then
    Refuse('An OffscreenCanvas could not be transferred because it had a rendering context.',
      TDOMExceptionCode.kInvalidStateError);
  { the element that it draws for keeps the host }
  Result := TOffscreenCanvas.Create(0, 0);
  TOffscreenCanvas(Result).Host := Host;
  Host.Owner := Result;
  TOffscreenCanvas(Obj).Host := nil;
end;

const
  kGeometry = 'geometry';

type
  { one of the objects that are only numbers, for another process. Which one it is, is Kind }
  TGeometry = packed record
    Kind, Flag: LongInt;
    Numbers: array[0..15] of Double;
  end;

{ Points, rectangles, four points and matrices as bytes. What is missing: ImageData and bitmaps, which cannot be sent to
  a page in another process yet. }
function PackGeometry(Obj: TScriptWrappable; out Name, Bytes: RawByteString): Boolean;
var
  G: TGeometry;
  I: LongInt;

  procedure PutPoint(At_: LongInt; P: TDOMPoint);
  begin
    G.Numbers[At_] := P.X;
    G.Numbers[At_ + 1] := P.Y;
    G.Numbers[At_ + 2] := P.Z;
    G.Numbers[At_ + 3] := P.W;
  end;

begin
  Name := kGeometry;
  Bytes := '';
  G := Default(TGeometry);
  if Obj is TDOMPoint then
  begin
    G.Kind := 1;
    G.Flag := Ord(TDOMPoint(Obj).IsReadOnly);
    PutPoint(0, TDOMPoint(Obj));
  end
  else if Obj is TDOMRect then
  begin
    G.Kind := 2;
    G.Flag := Ord(TDOMRect(Obj).IsReadOnly);
    G.Numbers[0] := TDOMRect(Obj).X;
    G.Numbers[1] := TDOMRect(Obj).Y;
    G.Numbers[2] := TDOMRect(Obj).Width;
    G.Numbers[3] := TDOMRect(Obj).Height;
  end
  else if Obj is TDOMQuad then
  begin
    G.Kind := 3;
    for I := 0 to 3 do
      PutPoint(I * 4, TDOMQuad(Obj).Points[I]);
  end
  else if Obj is TDOMMatrix then
  begin
    G.Kind := 4;
    G.Flag := Ord(TDOMMatrix(Obj).IsReadOnly) + 2 * Ord(TDOMMatrix(Obj).Is2D);
    for I := 0 to 15 do
      G.Numbers[I] := TDOMMatrix(Obj).Matrix.GetRC(I mod 4, I div 4);
  end
  else
    Exit(False);
  SetString(Bytes, PAnsiChar(@G), SizeOf(G));
  Result := True;
end;

function UnpackGeometry(const Bytes: RawByteString): TScriptWrappable;
var
  G: TGeometry;
  M: TTransform;
  I: LongInt;

  function PointAt(At_: LongInt): TDOMPoint;
  begin
    Result := TDOMPoint.Create(G.Numbers[At_], G.Numbers[At_ + 1], G.Numbers[At_ + 2], G.Numbers[At_ + 3]);
  end;

begin
  Result := nil;
  if Length(Bytes) <> SizeOf(G) then
    Exit;
  Move(Pointer(Bytes)^, G, SizeOf(G));
  case G.Kind of
    1:
      begin
        Result := PointAt(0);
        TDOMPoint(Result).IsReadOnly := Odd(G.Flag);
      end;
    2:
      begin
        Result := TDOMRect.Create(G.Numbers[0], G.Numbers[1], G.Numbers[2], G.Numbers[3]);
        TDOMRect(Result).IsReadOnly := Odd(G.Flag);
      end;
    3:
      begin
        Result := TDOMQuad.Create;
        for I := 0 to 3 do
          TDOMQuad(Result).Points[I] := PointAt(I * 4);
      end;
    4:
      begin
        for I := 0 to 15 do
          M.SetRC(I mod 4, I div 4, G.Numbers[I]);
        Result := TDOMMatrix.Create(M, G.Flag and 2 <> 0);
        TDOMMatrix(Result).IsReadOnly := Odd(G.Flag);
      end;
  end;
end;

procedure RegisterCloneOfObjects;
begin
  AddCloner(CloneObject);
  AddPacker(PackGeometry, kGeometry, UnpackGeometry);
  AddMover(CanMove, MoveObject);
end;

end.
