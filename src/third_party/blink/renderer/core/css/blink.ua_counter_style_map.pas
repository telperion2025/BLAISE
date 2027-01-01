{ blink.ua_counter_style_map - the kinds of numbering that the browser knows by
  itself. After Chromium 150's
  third_party/blink/renderer/core/css/ua_counter_style_map.cc. Copyright 2020
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE. }
unit blink.ua_counter_style_map;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

{ Name is in small letters }
function IsUACounterStyleName(const Name: UnicodeString): Boolean;

{ the descriptors, as in a rule @counter-style. Empty if there is no such name }
function UACounterStyleText(const Name: UnicodeString): UnicodeString;

implementation

type
  TUACounterStyle = record
    Name: PWideChar;
    Text: AnsiString;
  end;

{$I blink.ua_counter_styles.inc}

{ -1 if there is none. The names are looked for only once each, so a plain search is enough. }
function IndexOf(const Name: UnicodeString): LongInt;
begin
  for Result := 0 to High(kUACounterStyles) do
    if kUACounterStyles[Result].Name = Name then Exit;
  Result := -1;
end;

function IsUACounterStyleName(const Name: UnicodeString): Boolean;
begin
  Result := IndexOf(Name) >= 0;
end;

{ The rule @counter-style for one of the many ways to count that CSS knows, as text. It is read when a page needs it. }
function UACounterStyleText(const Name: UnicodeString): UnicodeString;
var Index: LongInt;
begin
  Index := IndexOf(Name);
  if Index < 0 then Result := '' else Result := UnicodeString(kUACounterStyles[Index].Text);
end;

end.
