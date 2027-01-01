**Title:** aarch64: InterlockedExchange, InterlockedCompareExchange and InterlockedExchangeAdd do not order memory accesses

## Summary

On aarch64 these use `ldxr` and `stxr` (or `swp`, `cas` and `ldadd` with LSE), which say nothing about the order of the reads and writes around them. A lock that is made of them as on x86 does not protect what it should. Commit 0f6ef22131 (1 January 2027) has corrected the decrements; the exchanges and the addition are still without order.

## System information

- Free Pascal 3.3.1, main at 0c256cb2c669ef5d09ac2dd4cba2abaf4b1271ef (25 December 2026). The code in question is unchanged in main today. The branches for 3.2 in the same file have the same instructions.
- Linux, aarch64, on a real processor with several cores (a virtual machine with Ubuntu 24.04). QEMU on an x86 computer does not show it.

## Steps to reproduce

Four threads each take a lock, add 1 to a common variable, and give the lock back, many times:

```pascal
{ taking it }
if InterlockedCompareExchange(State, 1, 0) <> 0 then
  while InterlockedExchange(State, 2) <> 0 do FutexWait(State, 2);

Sum := Sum + 1;

{ giving it back }
if InterlockedExchange(State, 0) = 2 then FutexWake(State, 1);
```

## Expected and actual behaviour

After 200,000 additions `Sum` should be 200,000. In about one of three runs it was 199,999 or a little less.

With a thread manager whose critical sections are made like that, the memory manager is concerned as well: its lists were damaged now and then, and the program went round in `VarFreeMap.Consume` for ever, called by `FinalizeHeap`.

## Cause

Nothing keeps the processor from reading `Sum` before the lock is taken for the others to see, or from making the new `Sum` visible only after the lock has been given back.

With `ldaxr` and `stlxr` instead of `ldxr` and `stxr`, and `swpal`, `casal` and `ldaddal` with LSE, as in `fpc_atomic_dec_32` now, the sum is right.
