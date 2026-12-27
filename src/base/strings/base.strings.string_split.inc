{ the text of base.strings.string_split that is the same for both kinds of
  character; TView, TViews, TText and TTexts say which, and kSpaces what is
  trimmed. }
{$ifdef INTERFACE_PART}
{ splits where any of the characters in Separators is }
function SplitString(const Input, Separators: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TTexts; overload;
{ the same, but the parts are looks at Input, which must stay }
function SplitStringPiece(const Input, Separators: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TViews; overload;
{ splits where the whole of Delimiter is }
function SplitStringUsingSubstr(const Input, Delimiter: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TTexts; overload;
function SplitStringPieceUsingSubstr(const Input, Delimiter: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TViews; overload;
{$else}
{ each part as a string of its own }
function Copied(const Pieces: TViews): TTexts; overload;
var I: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(Pieces));
  for I := 0 to High(Pieces) do Result[I] := Pieces[I].ToString;
end;

{ Pieces is longer than Count, so as not to grow it every time }
procedure Append(var Pieces: TViews; var Count: SizeInt; Piece: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult); overload;
begin
  { first trimmed, and then asked whether it is empty }
  if Whitespace = TRIM_WHITESPACE then Piece := TrimString(Piece, SV(kSpaces), TRIM_ALL);
  if (ResultType = SPLIT_WANT_NONEMPTY) and Piece.Empty then Exit;
  if Count = Length(Pieces) then SetLength(Pieces, Count * 2 + 4);
  Pieces[Count] := Piece;
  Inc(Count);
end;

function SplitStringPiece(const Input, Separators: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TViews;
var Pieces: TViews; Count, Start, I: SizeInt;
begin
  { an empty text has no parts, not even with SPLIT_WANT_ALL }
  if Input.Empty then Exit(nil);
  Pieces := nil;
  Count := 0;
  Start := 0;
  for I := 0 to Input.Len - 1 do
    if Separators.Find(Input[I]) <> npos then
    begin
      Append(Pieces, Count, Input.Substr(Start, I - Start), Whitespace, ResultType);
      { behind the separator }
      Start := I + 1;
    end;
  { what comes after the last one; the whole text if there is none }
  Append(Pieces, Count, Input.Substr(Start), Whitespace, ResultType);
  { without the room that was not needed }
  SetLength(Pieces, Count);
  Result := Pieces;
end;

function SplitString(const Input, Separators: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TTexts;
begin
  Result := Copied(SplitStringPiece(Input, Separators, Whitespace, ResultType));
end;

function SplitStringPieceUsingSubstr(const Input, Delimiter: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TViews;
var Pieces: TViews; Count, Start, I: SizeInt;
begin
  { nothing is found by an empty delimiter, so the text stays in one piece }
  if Delimiter.Empty then
  begin
    Result := nil;
    SetLength(Result, 1);
    Result[0] := Input;
    Exit;
  end;
  Pieces := nil;
  Count := 0;
  Start := 0;
  I := 0;
  while I <= Input.Len - Delimiter.Len do
    if Input.Substr(I, Delimiter.Len) = Delimiter then
    begin
      Append(Pieces, Count, Input.Substr(Start, I - Start), Whitespace, ResultType);
      { the search goes on behind it, so that ',,,' has ',,' in it only once }
      Inc(I, Delimiter.Len);
      Start := I;
    end
    else Inc(I);
  Append(Pieces, Count, Input.Substr(Start), Whitespace, ResultType);
  SetLength(Pieces, Count);
  Result := Pieces;
end;

function SplitStringUsingSubstr(const Input, Delimiter: TView; Whitespace: TWhitespaceHandling;
  ResultType: TSplitResult): TTexts;
begin
  Result := Copied(SplitStringPieceUsingSubstr(Input, Delimiter, Whitespace, ResultType));
end;
{$endif}
