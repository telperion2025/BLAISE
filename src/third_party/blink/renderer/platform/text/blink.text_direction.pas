{ blink.text_direction - which way text runs, and which way a text says that it
  runs. After Chromium 150's third_party/blink/renderer/platform/text/
  text_direction.h and bidi_paragraph.*. Copyright 2013-2024 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit blink.text_direction;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

type
  TTextDirection = (kLtr, kRtl);

{ of the first character that has one. False if there is none }
function BaseDirectionForString(const Text: UnicodeString; out Direction: TTextDirection): Boolean;

implementation

uses icu.uchar, blink.string_functions;

{ for dir=auto and for titles: the first strong character decides }
function BaseDirectionForString(const Text: UnicodeString; out Direction: TTextDirection): Boolean;
var I: SizeInt;
begin
  Direction := TTextDirection.kLtr;
  I := 1;
  { numbers and punctuation have no direction of their own }
  while I <= Length(Text) do
    case u_charDirection(NextCodePoint(Text, I)) of
      TCharDirection.LeftToRight: Exit(True);
      TCharDirection.RightToLeft, TCharDirection.RightToLeftArabic:
      begin
        Direction := TTextDirection.kRtl;
        Exit(True);
      end;
    end;
  Result := False;
end;

end.
