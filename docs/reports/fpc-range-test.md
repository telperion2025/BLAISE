**Title:** "(A >= 0) and (B >= 0)" is False for some known A and B (is_range_test in nadd.pas)

## Summary

If both values are known when compiling, as after inlining, the compiler may take two separate conditions for one range test, and give the wrong answer. Version 3.2.2 does not do so.

## System information

- Free Pascal 3.3.1, main at 0c256cb2c669ef5d09ac2dd4cba2abaf4b1271ef (25 December 2026). The code in question is unchanged in main today.
- Linux, x86_64 and aarch64

## Steps to reproduce

```pascal
program bounds;
{$mode objfpc}

function Both(A, B, C: SizeInt): Boolean; inline;
begin
  Result := (A >= 0) and (B >= 0) and (B <= C);
end;

var
  C: SizeInt;
begin
  C := 20;
  WriteLn(Both(4, 2, C));
end.
```

Compile it with `-O2` and run it.

## Expected and actual behaviour

It should write `TRUE`, and writes `FALSE`.

## Cause

After inlining, the first part is `(4 >= 0) and (2 >= 0)`. `is_range_test` in `compiler/nadd.pas` takes the 0 for the value and 4 and 2 for its bounds. Both are upper bounds, so it should refuse, but where the constant is on the left of the second comparison it sets `swapl` instead of `swapr`:

```
if noder.left.nodetype=ordconstn then
  begin
    swapl:=true;
```

So it takes the second bound for a lower one, and tests whether 0 is between 2 and 4. With `swapr:=true` the answer is right.
