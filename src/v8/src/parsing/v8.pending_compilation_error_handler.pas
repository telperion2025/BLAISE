{ v8.pending_compilation_error_handler - what is wrong with a script, until it can be thrown. After Chromium 150's
  v8/src/parsing/pending-compilation-error-handler.*. Copyright 2015 the V8 project authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: what is filled in are always strings, and there are no warnings, as those were about asm.js. }
unit v8.pending_compilation_error_handler;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.message_template;

type
  { keeps the first error of a script until somebody asks for it }
  TPendingCompilationErrorHandler = class
  private
    FHasPendingError, FHasStackOverflow: Boolean;
    FStart, FStop: LongInt;
    FMessage: TMessageTemplate;
    FArguments: array[0..2] of UnicodeString;
    function GetArgument(Index: LongInt): UnicodeString;
  public
    { of several errors the first in the script counts }
    procedure ReportMessageAt(Start, Stop: LongInt; Message: TMessageTemplate; const Argument0: UnicodeString = '';
      const Argument1: UnicodeString = ''; const Argument2: UnicodeString = '');
    procedure SetStackOverflow;
    { the message with all filled in }
    function Text: UnicodeString;
    property HasPendingError: Boolean read FHasPendingError;
    property HasStackOverflow: Boolean read FHasStackOverflow;
    property Start: LongInt read FStart;
    property Stop: LongInt read FStop;
    property Message: TMessageTemplate read FMessage;
    property Arguments[Index: LongInt]: UnicodeString read GetArgument;
  end;

implementation

function TPendingCompilationErrorHandler.GetArgument(Index: LongInt): UnicodeString;
begin
  Result := FArguments[Index];
end;

procedure TPendingCompilationErrorHandler.ReportMessageAt(Start, Stop: LongInt; Message: TMessageTemplate;
  const Argument0, Argument1, Argument2: UnicodeString);
begin
  { what comes later is often only a result of the first error }
  if FHasPendingError and (Stop >= FStart) then
    Exit;
  FHasPendingError := True;
  FStart := Start;
  FStop := Stop;
  FMessage := Message;
  FArguments[0] := Argument0;
  FArguments[1] := Argument1;
  FArguments[2] := Argument2;
end;

{ this one is no error of the script, so no place is known }
procedure TPendingCompilationErrorHandler.SetStackOverflow;
begin
  FHasPendingError := True;
  FHasStackOverflow := True;
end;

function TPendingCompilationErrorHandler.Text: UnicodeString;
var
  P: PAnsiChar;
  Index: LongInt;
begin
  Result := '';
  Index := 0;
  P := kMessages[FMessage];
  while P^ <> #0 do
  begin
    { % is where something is filled in, and %% is a % itself }
    if P^ <> '%' then
      Result := Result + WideChar(P^)
    else if P[1] = '%' then
    begin
      Result := Result + '%';
      Inc(P);
    end
    else if Index <= High(FArguments) then
    begin
      Result := Result + FArguments[Index];
      Inc(Index);
    end;
    Inc(P);
  end;
end;

end.
