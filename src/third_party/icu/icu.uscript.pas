{ icu.uscript - in which scripts characters are used. After uscript.h of ICU
  78.3; the tables are made by tools/icutables.pas and are not ICU's own.
  Copyright (c) 1991 and later Unicode, Inc.; Pascal version copyright (c) 2026
  Andrew Christison. Unicode licence, see THIRD-PARTY.md. }
unit icu.uscript;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.utf_string_conversion_utils;

type
  UScriptCode = LongInt;

const
{$I icu.uscript_codes.inc}

{ its script; USCRIPT_COMMON or USCRIPT_INHERITED if it is used in several }
function uscript_getScript(C: UChar32): UScriptCode;
{ all in which it is used, in the order of their numbers. If nothing is known
  that is only its script }
function uscript_getScriptExtensions(C: UChar32): TArray<UScriptCode>;
{ whether it is used in this one }
function uscript_hasScript(C: UChar32; Script: UScriptCode): Boolean;
{ the four letters of ISO 15924, and the name; '' if there is no such script }
function uscript_getShortName(Script: UScriptCode): RawByteString;
function uscript_getName(Script: UScriptCode): RawByteString;

implementation

const
{$I icu.uscript_data.inc}

{ where in kScriptLists it is }
function Where(C: UChar32): LongInt; inline;
begin
  { characters above the table are like the last one in it }
  if LongWord(C) >= kScriptCount then C := kScriptCount - 1;
  Result := kScriptBlocks[kScriptIndex[C shr kScriptShift] shl kScriptShift + C and (1 shl kScriptShift - 1)];
end;

function uscript_getScript(C: UChar32): UScriptCode;
begin
  Result := kScriptLists[Where(C)];
end;

function uscript_getScriptExtensions(C: UChar32): TArray<UScriptCode>;
var W, I: LongInt;
begin
  W := Where(C);
  { only one script: a list would say nothing more }
  if kScriptLists[W + 1] = 0 then Exit([kScriptLists[W]]);
  Result := nil;
  SetLength(Result, kScriptLists[W + 1]);
  for I := 0 to High(Result) do Result[I] := kScriptLists[W + 2 + I];
end;

function uscript_hasScript(C: UChar32; Script: UScriptCode): Boolean;
var W, I: LongInt;
begin
  W := Where(C);
  if kScriptLists[W + 1] = 0 then Exit(kScriptLists[W] = Script);
  for I := 1 to kScriptLists[W + 1] do
    if kScriptLists[W + 1 + I] = Script then Exit(True);
  Result := False;
end;

function uscript_getShortName(Script: UScriptCode): RawByteString;
begin
  if (Script < 0) or (Script > High(kScriptNames)) then Exit('');
  Result := kScriptNames[Script, 0];
end;

function uscript_getName(Script: UScriptCode): RawByteString;
begin
  if (Script < 0) or (Script > High(kScriptNames)) then Exit('');
  Result := kScriptNames[Script, 1];
end;

end.
