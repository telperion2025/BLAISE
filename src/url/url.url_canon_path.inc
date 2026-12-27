{ url_canon_path.cc, for both kinds of character }

{ The path up to PathBeginInOutput stays: .. does not go back over it }
function CanonicalizePartialPathInternal(const Path: TView; PathBeginInOutput: SizeInt; CanonMode: TCanonMode; var Output: TCanonOutput): Boolean;
var
  I, DotLen: SizeInt;

  { a dot that is part of a name }
  procedure AppendDot;
  begin
    { %2e in a name stays as it was, with its own e or E }
    if (DotLen = 3) and kPreservePercentEncodedDotInPath then
    begin
      Output.PushBack('%');
      Output.PushBack('2');
      Output.PushBack(AnsiChar(Ord(Path[I + 2])));
    end
    else Output.PushBack('.');
  end;

  { back over the slash that it ends with, to the one before }
  procedure BackUpToPreviousSlash;
  var K: SizeInt;
  begin
    { the output always ends with a slash when this is called }
    K := Output.Length - 1;
    CHECK((K >= PathBeginInOutput) and (Output.At(K) = '/'));
    if K = PathBeginInOutput then Exit;                       { it is the first }
    repeat
      Dec(K);
    until (Output.At(K) = '/') or (K <= PathBeginInOutput);
    Output.SetLength(K + 1);
  end;

var Ch: CHAR; Next, SecondLen: SizeInt; B: Byte;
begin
  Result := True;
  I := 0;
  { characters are copied one at a time; only dots, \ and % need a closer look }
  while I < Path.Len do
  begin
    Ch := Path.Data[I];
    { in 8 bits these are in PATH_ESCAPE and are escaped byte by byte below }
    {$ifndef EIGHT_BIT}
    if Ord(Ch) >= $80 then Result := AppendUtf8EscapedChar(Path, I, Output) and Result
    else
    {$endif}
    if not (AnsiChar(Ord(Ch)) in PATH_SPECIAL) then Output.PushBack(AnsiChar(Ord(Ch)))
    else
    begin
      DotLen := IsDot(Path.Substr(I));
      if DotLen > 0 then
      begin
        { behind the first dot }
        Next := I + DotLen;
        if (Output.Length > PathBeginInOutput) and (Output.At(Output.Length - 1) = '/') then
        begin
          { behind a slash: a name, . or .. }
          SecondLen := 0;
          { SecondLen: 0 for a single dot, 1 or 3 for a second one, -1 if it is
            all the beginning of a name }
          if (Next < Path.Len) and not IsSlashOrBackslash(Path[Next]) then
          begin
            SecondLen := IsDot(Path.Substr(Next));
            { something else comes behind the dots, as in .a or ..a }
            if (SecondLen = 0) or ((Next + SecondLen < Path.Len) and not IsSlashOrBackslash(Path[Next + SecondLen])) then
              SecondLen := -1;
          end;
          if SecondLen < 0 then AppendDot
          else
          begin
            { .. takes away the last part; . takes away nothing }
            if SecondLen > 0 then BackUpToPreviousSlash;
            { and over the slash behind it }
            Inc(Next, SecondLen);
            if Next < Path.Len then Inc(Next);
          end;
        end
        { not behind a slash: the dot is in the middle of a name }
        else AppendDot;
        { the end of the loop adds one }
        I := Next - 1;
      end
      else if Ch = '\' then
        { for http and files \ is as good as /; elsewhere it is only a
          character }
        if CanonMode = TCanonMode.kNonSpecialURL then Output.PushBack('\') else Output.PushBack('/')
      else if Ch = '%' then
      begin
        { what is escaped stays so, and in the same letters }
        Output.PushBack('%');
        { a % that is not right stays alone: that is no error in a path }
        if DecodeEscaped(Path, I, B) then
        begin
          Output.PushBack(AnsiChar(Ord(Path[I - 1])));
          Output.PushBack(AnsiChar(Ord(Path[I])));
        end;
      end
      else AppendEscapedChar(Ord(Ch), Output);
    end;
    Inc(I);
  end;
end;

function CanonicalizePath(const Path: TView; CanonMode: TCanonMode; var Output: TCanonOutput; out OutPath: TComponent): Boolean;
begin
  OutPath.Start := Output.Length;
  Result := True;
  if not Path.Empty then
  begin
    { a path always begins with a slash, also when nobody wrote it }
    if (Path[0] <> '/') and ((Path[0] <> '\') or
      (kNonSpecialLeadingSlashHandling and (CanonMode = TCanonMode.kNonSpecialURL))) then Output.PushBack('/');
    Result := CanonicalizePartialPathInternal(Path, OutPath.Start, CanonMode, Output);
  end
  { nothing was given: / for http and files, nothing for the others }
  else if CanonMode <> TCanonMode.kNonSpecialURL then Output.PushBack('/');
  OutPath.Len := Output.Length - OutPath.Start;
end;

function CanonicalizePath(const Path: TView; var Output: TCanonOutput; out OutPath: TComponent): Boolean;
begin
  Result := CanonicalizePath(Path, TCanonMode.kSpecialURL, Output, OutPath);
end;

function CanonicalizePartialPath(const Path: TView; var Output: TCanonOutput; out OutPath: TComponent): Boolean;
begin
  OutPath.Start := Output.Length;
  Result := CanonicalizePartialPathInternal(Path, OutPath.Start, TCanonMode.kSpecialURL, Output);
  OutPath.Len := Output.Length - OutPath.Start;
end;

