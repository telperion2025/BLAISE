**Title:** Tail recursion optimization passes the address of a local variable to the next round (opttail.pas)

## Summary

At `-O2` a routine that ends with a call of itself is turned into a loop. If one of the arguments is a local variable that is passed by reference, the next round works on the same stack frame, so its parameter refers to its own local variable and changes as soon as that is written. No warning is given; the result is wrong.

## System information

- Free Pascal 3.3.1, main at 0c256cb2c669ef5d09ac2dd4cba2abaf4b1271ef (25 December 2026). Version 3.2.2 gives the right result for the example.
- Linux, x86_64 and aarch64.

## Steps to reproduce

```pascal
program tail;
{$mode delphi}
type
  TPart = record
    First, Last: LongInt;
    Rest: array[0..5] of LongInt;
  end;

procedure Halve(const Part: TPart; Level: LongInt);
var
  Parts: array[0..1] of TPart;
  Middle: LongInt;
begin
  if Level = 0 then
  begin
    WriteLn(Part.First, ' to ', Part.Last);
    Exit;
  end;
  Middle := (Part.First + Part.Last) div 2;
  Parts[1].First := Middle;
  Parts[0].First := Part.First;
  Parts[0].Last := Middle;
  Parts[1].Last := Part.Last;
  Halve(Parts[0], Level - 1);
  Halve(Parts[1], Level - 1);
end;

var
  P: TPart;
begin
  P.First := 0;
  P.Last := 8;
  Halve(P, 3);
end.
```

Compile it with `-O2` and run it.

## Expected and actual behaviour

It should write `0 to 1`, `1 to 2` and so on up to `7 to 8`, and does so with `-O1`. With `-O2` it writes other numbers from the second or fourth line on.

## Cause

`do_opttail` in `compiler/opttail.pas` stores the address of an argument that is passed by reference in the parameter and jumps to the start. Nothing looks at what that address is of. A call should only be replaced if no such argument is, and no argument contains the address of, a local variable, a temporary or a parameter passed by value of the routine itself. Arguments that are global, behind a pointer, or themselves parameters passed by reference are safe.
