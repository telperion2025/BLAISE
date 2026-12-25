**Title:** x86_64: -O2 drops the store in "mov 16(reg),reg; mov reg,16(reg)" (aoptx86.pas)

## Summary

At `-O2` and above the peephole optimiser for x86 removes a store that is needed, so an assignment such as `Root.Previous := Root` is lost without a warning. It happens if the field that is read and the field that is written are at the same offset in their objects.

## System information

- Free Pascal 3.3.1, main at 0c256cb2c669ef5d09ac2dd4cba2abaf4b1271ef (25 December 2026); also 3.2.2. The code in question is unchanged in main at dc4e19f7.
- Linux, x86_64

## Steps to reproduce

```pascal
program lost;
{$mode objfpc}
type
  TNode = class
    Previous, Next: TNode;
  end;
  { Root is at the same offset here as Previous is in TNode }
  TList = class
    Root: TNode;
    constructor Create;
  end;

constructor TList.Create;
begin
  inherited Create;
  Root := TNode.Create;
  Root.Next := Root;
  Root.Previous := Root;
end;

var
  List: TList;
begin
  List := TList.Create;
  WriteLn(List.Root.Previous = List.Root);
end.
```

Compile it with `-O2` and run it.

## Expected and actual behaviour

It should write `TRUE`, and does with `-O1`. With `-O2` and `-O3` it writes `FALSE`.

## Cause

`Root.Previous := Root` should be

```
movq 8(%rsp),%rax
movq 16(%rax),%rax
movq %rax,16(%rax)
```

With `-O2` only the first of the three is left. In `compiler/x86/aoptx86.pas`, the part "Removes the second statement from mov reg1, mem1/reg2; mov mem1/reg2, reg1" compares the two references with `OpsEqual`. They look the same, but the first `mov` has changed the register that is the base of both, so they are two places in memory. Once the second `mov` is gone, the first has no use any more and goes too.

## Possible fix

Not to do it if the register that is loaded is part of the reference:

```diff
--- a/compiler/x86/aoptx86.pas
+++ b/compiler/x86/aoptx86.pas
@@ -4929,7 +4929,11 @@
                 {  mov reg1, mem1     or     mov mem1, reg1
                    mov mem2, reg2            mov reg2, mem2}
               begin
-                if OpsEqual(taicpu(hp1).oper[1]^,taicpu(p).oper[0]^) then
+                if OpsEqual(taicpu(hp1).oper[1]^,taicpu(p).oper[0]^) and
+                  { mov 16(reg1),reg1; mov reg1,16(reg1) are two places in memory }
+                  not((taicpu(p).oper[0]^.typ=top_ref) and
+                    (taicpu(p).oper[1]^.typ=top_reg) and
+                    RegInRef(taicpu(p).oper[1]^.reg,taicpu(p).oper[0]^.ref^)) then
                   { mov reg1, mem1     or     mov mem1, reg1
                     mov mem2, reg1            mov reg2, mem1}
                   begin
```

With this the program writes `TRUE` at every level, and the three instructions above are all there. The error was found, and this text written, with the help of an AI model (Claude).
