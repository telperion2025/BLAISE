{ base.strings.string_view - what std::string_view and std::u16string_view are
  in C++: a look at text that belongs to somebody else.

  Written for this port; the original uses the standard library. What is
  different here:
  - SV(s) makes a view of a string: it is not done silently, because the
    compiler could not choose between the two kinds then.
  - std::optional<std::string_view> is a view too: HasValue is false for
    NoView, whose length is -1.
  - Reading outside of a view ends the program, as it does in Chromium.

  A view is only good for as long as the string is there, unchanged. The
  result of a function that is given to SV at once stays until the end of the
  procedure (docs/conventions.md, "When things end").

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit base.strings.string_view;

{$mode delphi}{$H+}{$implicitexceptions off}{$macro on}

interface

const
  { size_t(-1): not found, or as far as it goes }
  npos = High(SizeInt);

type
{$define INTERFACE_PART}
{$define TView := TStringView}{$define CHAR := AnsiChar}{$define PCHAR_ := PAnsiChar}{$define TText := RawByteString}
{$I base.strings.string_view.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define PCHAR_ := PWideChar}{$define TText := UnicodeString}
{$I base.strings.string_view.inc}
{$undef INTERFACE_PART}

{ a look at all of a string }
function SV(const S: RawByteString): TStringView; overload; inline;
function SV(const S: UnicodeString): TStringView16; overload; inline;
{ at so many characters from Data on }
function SV(Data: PAnsiChar; Len: SizeInt): TStringView; overload; inline;
function SV(Data: PWideChar; Len: SizeInt): TStringView16; overload; inline;

{ CHECK of the original: it holds in every build }
procedure CHECK(Condition: Boolean); inline;

var
  { for tests, which want to go on after it: called before the program ends }
  CheckFailure: procedure;

const
  { where an empty view points to }
  kNothing: WideChar = #0;

implementation

{ not in CHECK itself, which is small enough to be written in everywhere it is
  used }
procedure CheckFailed;
begin
  if Assigned(CheckFailure) then CheckFailure();
  { the exit code by which the tests know it }
  RunError(227);
end;

procedure CHECK(Condition: Boolean);
begin
  if not Condition then CheckFailed;
end;

{$define TView := TStringView}{$define CHAR := AnsiChar}{$define PCHAR_ := PAnsiChar}{$define TText := RawByteString}
{$I base.strings.string_view.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define PCHAR_ := PWideChar}{$define TText := UnicodeString}
{$I base.strings.string_view.inc}

function SV(const S: RawByteString): TStringView;
begin
  Result.Data := Pointer(S);
  Result.Len := Length(S);
  { never nil, so that an empty text is not taken for none at all. PAnsiChar
    would do the same, but not for a constant in an inline function }
  if Result.Data = nil then Result.Data := @kNothing;
end;

function SV(const S: UnicodeString): TStringView16;
begin
  Result.Data := Pointer(S);
  Result.Len := Length(S);
  if Result.Data = nil then Result.Data := @kNothing;
end;

function SV(Data: PAnsiChar; Len: SizeInt): TStringView;
begin
  Result.Data := Data;
  Result.Len := Len;
end;

function SV(Data: PWideChar; Len: SizeInt): TStringView16;
begin
  Result.Data := Data;
  Result.Len := Len;
end;

end.
