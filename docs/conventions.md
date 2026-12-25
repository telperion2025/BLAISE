# How C++ becomes Pascal here

## Files and names

- A unit has the folders of the original, and its name with them: `base/memory/scoped_refptr.h` and its `.cc` become the unit `base.memory.scoped_refptr` in `src/base/memory/`.
- Classes, functions and tests keep the original's names, with `T` before the names of classes. Whoever knows Chromium should find their way, and a search in the original should find the same thing.
- The top of a ported file names the original files, their version and copyright, and **what is different here** or not there yet.
- Every unit begins with `{$mode delphi}{$H+}`: generics are written there as in C++.
- Only `blaise.platform` calls the system.

## Classes

| C++ | Here |
| --- | --- |
| `scoped_refptr<T>` | the same, a record that counts by itself |
| `ptr = object`, `ptr = nullptr`, `std::move` | `Assign`, `Reset`, `MoveFrom` |
| A second base class | an interface, or an object that the class contains |
| A template that only stores or passes on | a generic |
| A template that calculates | written out, or generated |
| `CHECK` | a runtime error, in every build |

Classes that refer to each other in a circle belong in one unit, since the interfaces of Pascal's units cannot. A unit of half a million lines is no trouble to the compiler; `{$I}` divides it into files.

## When things end

This is the difference most likely to cause mistakes. C++ destroys a temporary at the end of the statement. Free Pascal keeps it until the end of the **procedure**, in every version tried (3.2.2, 3.2.4 and 3.3.1):

    Use(MakeThing);      { C++ has freed the thing here. Pascal has not. }
    Rest;

So where it matters when an object is freed, and with weak pointers, locks and `scoped_refptr` it does:

- give a function's result to a variable, and `Reset` it when it is done with;
- or put the statement in a procedure of its own;
- do not write an operator `:=` that turns an object into a record that counts. Free Pascal before 3.3.1 keeps a hidden copy, which is why `scoped_refptr` has `Assign`.

`p := F(p)`, with a counting record as both result and parameter, leaves a hidden copy before 3.3.1. The test `ResultOverItsOwnParameter` watches that.

## Tests

- Port the original's unit tests with the code, under their names. Say at the top of the file which ones are left out, and why.
- A test that cannot pass on one system for a known reason stays, with `KNOWN_FAILURE` and the reason before it. It counts as failed once it does pass.
- Before a commit, the unit tests pass on Linux for both processors, and on GIOCONDA for both.

## Changing a pinned version

Free Pascal: only for a reason, in a commit of its own, with all tests run before and after. Chromium: not at all, except to a later 150 for a fix, and then every ported file that has changed is gone through.
