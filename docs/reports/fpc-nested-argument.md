**Title:** aarch64: hidden parameter of a nested function is overwritten by a call in its arguments (stack_tainting_parameter)

## Summary

In `Inner(1, Give(2))`, `Inner` is a nested function in mode Delphi and `Give` a parameter of a type `is nested`. The hidden `$parentfp` of both is passed on the stack. The compiler writes that of `Inner` before it calls `Give`, and that call writes its own in the same place. So `Inner` sees the variables of another procedure. Version 3.2.4 does not do so.

## System information

- Free Pascal 3.3.1, main at 0c256cb2c669ef5d09ac2dd4cba2abaf4b1271ef (25 December 2026). The code in question is unchanged in main today.
- Linux, aarch64. On x86_64 the example works.

## Steps to reproduce

```pascal
program nested;
{$mode delphi}{$modeswitch nestedprocvars}

type
  TFunc = function(A: LongInt): LongInt is nested;

procedure Outer(Give: TFunc);
var
  Base: LongInt;

  function Inner(A, B: LongInt): LongInt;
  begin
    Result := Base + A * 10 + B;
  end;

begin
  Base := 1000;
  WriteLn(Inner(1, Give(2)));
end;

procedure Test;
var
  Plus: LongInt;

  function Give(A: LongInt): LongInt;
  begin
    Result := A + Plus;
  end;

begin
  Plus := 3;
  Outer(Give);
end;

begin
  Test;
end.
```

Compile it with `-O-` or `-O2` and run it.

## Expected and actual behaviour

It should write `1015`, and writes `18`.

## Cause

`tcallnode.order_parameters` evaluates arguments first that contain a call with parameters on the stack. It asks `tabstractprocdef.stack_tainting_parameter` in `compiler/symdef.pas`, which passes over parameters for which `is_used` is false. For `$parentfp` that is so unless the body of the routine has been seen to use it. But a type of procedure has no body, and that of a nested routine may come later. In both cases the caller still passes the parameter, as `can_skip_para_push` in `compiler/ncgcal.pas` tests `can_opt_unused_para`.

With the same test for the side of the caller the answer is right:

```
if (side=callerside) and paramanager.can_opt_unused_para(p) or
   (side<>callerside) and not p.is_used then
  continue;
```
