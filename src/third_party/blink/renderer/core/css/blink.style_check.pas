{ blink.style_check - compares the styles that were worked out only for a part of a page with those that all rules give,
  and the layout for which boxes were kept from before with one that is made of new boxes.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Only for tests: with BLAISE_CHECK_STYLES set, blink.page_layout does both after each change and writes down where they
  differ. If blink.style_engine is right about what a change can reach, nothing is ever written.

  BLAISE_CHECK_LAYOUT is the same for boxes. It is a number: 1 looks at each layout that has kept any, 5 at every fifth.
  With 1 all boxes that are kept come from a layout of new ones, so that 5 finds things that 1 cannot. }
unit blink.style_check;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.dom, blink.computed_style;

type
  TStyled = record
    Element: TElement;
    Style: TComputedStyle;
  end;
  TStyledElements = array of TStyled;
  { of each piece of a page that is shown, what and where it is }
  TPieceTexts = array of string;

function AllStyles(Document: TDocument): TStyledElements;
procedure CompareStyles(Document: TDocument; const Before: TStyledElements; const Changes: UnicodeString);
function TextOfChanges(Document: TDocument): UnicodeString;
procedure ComparePieces(const Partial, Whole: TPieceTexts);

implementation

uses blink.atomic_string, blink.qualified_name, blink.computed_style_text, blink.css_property_names;

{ all elements that are shown, from the first to the last, also those that controls consist of }
function AllStyles(Document: TDocument): TStyledElements;
var
  Count: SizeInt;

  procedure Add(Element: TElement);
  var
    Child: TNode;
  begin
    if Count = Length(Result) then SetLength(Result, Count * 2 + 64);
    Result[Count].Element := Element;
    Result[Count].Style := TComputedStyle(Element.Style);
    Inc(Count);
    Child := FlatFirstChild(Element);
    while Child <> nil do
    begin
      if Child.IsElementNode then Add(TElement(Child));
      Child := FlatNextSibling(Child);
    end;
  end;

begin
  Result := nil;
  Count := 0;
  if Document.DocumentElement <> nil then Add(Document.DocumentElement);
  SetLength(Result, Count);
end;

{ With BLAISE_CHECK_STYLES the styles that were worked out only in part are compared with those that all rules together
  give. Before is what was found first. The first difference of each element is written down. }
procedure CompareStyles(Document: TDocument; const Before: TStyledElements; const Changes: UnicodeString);
var
  After: TStyledElements;
  I: SizeInt;
  ID: TCSSPropertyID;
  Old, New: UnicodeString;
begin
  After := AllStyles(Document);
  if Length(After) <> Length(Before) then
    WriteLn(ErrOutput, 'STYLES DIFFER: ', Length(Before), ' elements, not ', Length(After), ' after ', Changes)
  else
    for I := 0 to High(After) do
    begin
      if (Before[I].Style = nil) and (After[I].Style = nil) then Continue;
      if (Before[I].Style = nil) or (After[I].Style = nil) then
      begin
        WriteLn(ErrOutput, 'STYLES DIFFER: only one for ', After[I].Element.NodeName, ' after ', Changes);
        Continue;
      end;
      for ID := kFirstCSSProperty to kLastCSSProperty do
      begin
        Old := ComputedStyleText(Before[I].Style, ID);
        New := ComputedStyleText(After[I].Style, ID);
        if Old = New then Continue;
        WriteLn(ErrOutput, 'STYLES DIFFER: ', After[I].Element.NodeName, ' class="',
          UnicodeString(After[I].Element.GetAttribute(TQualifiedName(kClassAttr))), '" ', GetCSSPropertyName(ID), ': ',
          Old, ' instead of ', New, ' after ', Changes);
        Break;
      end;
    end;
  Flush(ErrOutput);
end;

{ Only the first difference, as most of what comes after it follows from that. }
procedure ComparePieces(const Partial, Whole: TPieceTexts);
var
  I: SizeInt;
begin
  I := 0;
  while (I < Length(Partial)) and (I < Length(Whole)) and (Partial[I] = Whole[I]) do Inc(I);
  if (I = Length(Partial)) and (I = Length(Whole)) then Exit;
  WriteLn(ErrOutput, 'LAYOUT DIFFERS: ', Length(Partial), ' pieces, and ', Length(Whole), ' without kept boxes');
  if I < Length(Partial) then WriteLn(ErrOutput, '  ', I, ': ', Partial[I]);
  if I < Length(Whole) then WriteLn(ErrOutput, '  not ', Whole[I]);
  Flush(ErrOutput);
end;

{ what has happened, in one line }
function TextOfChanges(Document: TDocument): UnicodeString;
var
  I: SizeInt;
  KindName: string;
begin
  Result := '';
  for I := 0 to Document.StyleChangeCount - 1 do
    with Document.StyleChanges[I] do
    begin
      if Length(Result) > 500 then Exit(Result + ' ...');
      WriteStr(KindName, Kind);
      Result := Result + ' ' + UnicodeString(KindName) + ' ' + Node.NodeName;
      if Other <> nil then Result := Result + '/' + Other.NodeName;
      if Kind = kAttributeChanged then Result := Result + '[' + Document.StyleChanges[I].Name.LocalName.Text + ': ' +
        Copy(UnicodeString(Old), 1, 60) + ' > ' + Copy(UnicodeString(New), 1, 60) + ']';
    end;
end;

end.
