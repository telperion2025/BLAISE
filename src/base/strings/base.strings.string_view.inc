{ the text of base.strings.string_view that is the same for both kinds of
  character; TView, CHAR, PCHAR_ and TText say which. }
{$ifdef INTERFACE_PART}
  TView = record
    { the first character, which need not be followed by a zero }
    Data: PCHAR_;
    Len: SizeInt;
  private
    function GetChar(I: SizeInt): CHAR; inline;
  public
    { no text at all, which is not the same as an empty one }
    class function NoView: TView; static; inline;
    { False for NoView only }
    function HasValue: Boolean; inline;
    { nothing in it, or NoView }
    function Empty: Boolean; inline;
    { cut to what there is; starting behind the end ends the program }
    function Substr(Start: SizeInt; Count: SizeInt = npos): TView; inline;
    { the place of the first C from Start on, or npos }
    function Find(C: CHAR; Start: SizeInt = 0): SizeInt;
    { always True for an empty one }
    function StartsWith(const Other: TView): Boolean; overload;
    function EndsWith(const Other: TView): Boolean; overload;
    { the first and the last, of which there must be one }
    function Front: CHAR; inline;
    function Back: CHAR; inline;
    { a string of its own }
    function ToString: TText;
    { the same characters? NoView and an empty one are equal }
    class operator Equal(const A, B: TView): Boolean;
    class operator Equal(const A: TView; const B: TText): Boolean;
    class operator NotEqual(const A, B: TView): Boolean;
    class operator NotEqual(const A: TView; const B: TText): Boolean;
    property Chars[I: SizeInt]: CHAR read GetChar; default;
  end;
{$else}
function TView.GetChar(I: SizeInt): CHAR;
begin
  { compared without a sign, so one comparison finds both what is below 0 and
    what is beyond the end }
  if SizeUInt(I) >= SizeUInt(Len) then RunError(201);
  Result := Data[I];
end;

class function TView.NoView: TView;
begin
  Result.Data := nil;
  Result.Len := -1;
end;

function TView.HasValue: Boolean;
begin
  Result := Len >= 0;
end;

function TView.Empty: Boolean;
begin
  Result := Len <= 0;
end;

function TView.Substr(Start, Count: SizeInt): TView;
begin
  if (Start < 0) or (Start > Len) then RunError(201);
  Result.Data := Data + Start;
  { so written that nothing overflows when Count is npos }
  if Count > Len - Start then Result.Len := Len - Start else Result.Len := Count;
end;

function TView.Find(C: CHAR; Start: SizeInt): SizeInt;
var I: SizeInt;
begin
  for I := Start to Len - 1 do
    if Data[I] = C then Exit(I);
  Result := npos;
end;

function TView.StartsWith(const Other: TView): Boolean;
begin
  { the length is looked at first, so no byte behind the end is read }
  Result := (Len >= Other.Len) and (CompareByte(Data^, Other.Data^, Other.Len * SizeOf(CHAR)) = 0);
end;

function TView.EndsWith(const Other: TView): Boolean;
begin
  Result := (Len >= Other.Len) and
    (CompareByte(Data[Len - Other.Len], Other.Data^, Other.Len * SizeOf(CHAR)) = 0);
end;

function TView.Front: CHAR;
begin
  Result := Chars[0];
end;

function TView.Back: CHAR;
begin
  Result := Chars[Len - 1];
end;

function TView.ToString: TText;
begin
  Result := '';
  if Len <= 0 then Exit;
  SetLength(Result, Len);
  Move(Data^, Result[1], Len * SizeOf(CHAR));
end;

class operator TView.Equal(const A, B: TView): Boolean;
begin
  { there may be no bytes at all, and nil instead of them }
  Result := (A.Len = B.Len) and ((A.Len <= 0) or (CompareByte(A.Data^, B.Data^, A.Len * SizeOf(CHAR)) = 0));
end;

class operator TView.Equal(const A: TView; const B: TText): Boolean;
begin
  Result := A = SV(B);
end;

class operator TView.NotEqual(const A, B: TView): Boolean;
begin
  Result := not (A = B);
end;

class operator TView.NotEqual(const A: TView; const B: TText): Boolean;
begin
  Result := not (A = SV(B));
end;
{$endif}
