**Title:** AArch64: TST is turned into TBZ although a second jump still needs its flags (aoptcpu.pas)

## Summary

`TstBcTst2TstBc` in `compiler/armgen/aoptarm.pas` removes the second of two equal `tst` instructions, so that the jumps behind both use the flags of the first. Later `PostPeepholeOptTST` in `compiler/aarch64/aoptcpu.pas` makes one `tbz` or `tbnz` of that `tst` and the first jump. These set no flags. The second jump then goes by the flags of whatever instruction set them before.

## System information

- Free Pascal 3.3.1, main at 0c256cb2c669ef5d09ac2dd4cba2abaf4b1271ef (25 December 2026). The two optimisations are not in 3.2.4.
- Linux, aarch64, `-O2`. The switch `nocse` in the example is only there to keep it short; in a larger program it happened without it.

## Steps to reproduce

```pascal
program flags;
{$mode delphi}{$optimization nocse}
type
  TValue = type LongWord;
  PMap = ^TMap;
  TMap = record
    Size, Kind: LongInt;
  end;
var
  Maps: array[0..3] of TMap;
function MapOf(V: TValue): PMap; inline;
begin
  Result := @Maps[V shr 1];
end;
function IsSmall(V: TValue): Boolean; inline;
begin
  Result := V and 1 = 0;
end;
function IsNumber(V: TValue): Boolean; inline;
begin
  Result := (V and 1 = 0) or (MapOf(V).Kind = 11);
end;
function Half(V: TValue): LongInt; noinline;
begin
  Result := V shr 1;
end;
function Describe(V, Last: TValue): LongInt;
begin
  Result := 0;
  if V <> Last then
    Result := Half(Last);
  if IsSmall(V) or IsNumber(V) then
    Exit(Half(V));
  Result := Result + Half(V) + 10;
end;

begin
  Maps[1].Kind := 11;
  Maps[2].Kind := 12;
  WriteLn(Describe(3, 3), ' ', Describe(4, 4), ' ', Describe(5, 5));
end.
```

## Expected and actual result

It should print `1 2 12`. It prints `1 2 2`. The code of `Describe` has

```
	cmp	w19,w0
	b.eq	.Lj18
	...
.Lj18:
	tbz	w19,#0,.Lj19
	b.eq	.Lj19
```

where the second `b.eq` was meant for the flags of `tst w19,#1`.

## Possible fix

Leave the `tst` alone if an instruction after the jump needs its flags. The allocations of `NR_DEFAULTFLAGS` do not say so at this point: with `RegUsedAfterInstruction` the example still failed. So this looks at the instructions:

```diff
--- a/compiler/aarch64/aoptcpu.pas
+++ b/compiler/aarch64/aoptcpu.pas
@@ -1799,6 +1799,29 @@
 
 
   function TCpuAsmOptimizer.PostPeepholeOptTST(var p : tai): boolean;
+
+      { TstBcTst2TstBc removes a second TST behind the jump, so that a second
+        instruction may need the flags of this one. Allocations of the flags
+        don't tell, so look at the instructions }
+      function FlagsUsedAfter(hp: tai): Boolean;
+        begin
+          Result:=false;
+          while GetNextInstruction(hp,hp) and (hp.typ=ait_instruction) do
+            case taicpu(hp).opcode of
+              A_B:
+                { they are not used across jumps that are always taken }
+                exit(taicpu(hp).condition<>C_None);
+              A_TST,A_CMP,A_CMN,A_BL,A_BLR,A_BR,A_RET,A_FCMP,A_FCMPE,A_MSR:
+                exit;
+              A_CSEL,A_CSET,A_CSETM,A_CSINC,A_CSINV,A_CSNEG,A_CINC,A_CINV,A_CNEG,
+              A_CCMP,A_CCMN,A_FCSEL,A_FCCMP,A_FCCMPE,A_ADC,A_SBC,A_NGC,A_MRS:
+                exit(true);
+              else
+                if taicpu(hp).oppostfix=PF_S then
+                  exit;
+            end;
+        end;
+
     var
       hp1: tai;
       hp3: taicpu;
@@ -1818,7 +1841,8 @@
 
             tb(n)z reg0,<index of said power of 2>,label
           }
-          if MatchInstruction(hp1,A_B,[C_EQ,C_NE],[PF_None]) then
+          if MatchInstruction(hp1,A_B,[C_EQ,C_NE],[PF_None]) and
+            not FlagsUsedAfter(hp1) then
             begin
                bitval:=BsfQWord(qword(taicpu(p).oper[1]^.val));
                case taicpu(hp1).condition of
```

With it the example prints `1 2 12`.
