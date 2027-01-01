# How C++ becomes Pascal here

## Files and names

- A unit has the folders of the original, and its name with them: `base/memory/scoped_refptr.h` and its `.cc` become the unit `base.memory.scoped_refptr` in `src/base/memory/`.
- Classes, functions and tests keep the original's names, with `T` before the names of classes. Whoever knows Chromium should find their way, and a search in the original should find the same thing.
- The top of a ported file names the original files, their version and copyright, and **what is different here** or not there yet.
- Every unit begins with `{$mode delphi}{$H+}`: generics are written there as in C++.
- A word of Pascal's that the original uses as a name gets another one, or a `_` behind it: `begin` and `end()` of a `Component` are `Start` and `EndPos`.
- Only `blaise.platform`, `blaise.window`, `blaise.threads` and `blaise.processes` call the system.

## Classes

| C++ | Here |
| --- | --- |
| `scoped_refptr<T>` | the same, a record that counts by itself |
| `ptr = object`, `ptr = nullptr`, `std::move` | `Assign`, `Reset`, `MoveFrom` |
| A second base class | an interface, or an object that the class contains |
| A template that only stores or passes on | a generic |
| A template for `char` and `char16_t` | a file `.inc` that the unit includes twice, with macros that say which: `TView`, `CHAR`, `TText` |
| Another template that calculates | written out, or generated |
| `std::string`, `std::u16string` | `RawByteString`, `UnicodeString`. Never `string`: its bytes may be converted |
| `std::string_view`, `std::u16string_view` | `TStringView`, `TStringView16`; `SV(s)` makes one |
| `std::optional<std::string_view>` | the same, where `NoView` is none |
| `DCHECK` | `Assert`, which only counts in a build with `-Sa` |
| a parameter `T*` for a result | `out`, or `var` where the original leaves it alone at times |
| `BUILDFLAG(IS_WIN)` | `{$ifdef WINDOWS}`. What is behind it is ported too |
| a feature that can be switched | a variable with the value it has in this version |
| `BindOnce`, `BindRepeating` | an anonymous procedure, or a method as it is: `TClosure`, `TCallback<A>` |
| `BindOnce(&TFoo::Bar, weak_factory_.GetWeakPtr())` | `BindWeak(FFactory.GetRef, Bar)` |
| `std::move(callback).Run()` | `RunOnce(Callback)` |
| `flat_map`, `flat_set` | `TFlatMap`, `TFlatSet` |
| `EnumSet` | Pascal's own `set of` |
| `base::HeapArray` | a dynamic array |
| `StringPrintf` | `Format`, or `+` |
| `CHECK` | a runtime error, in every build. `EXPECT_CHECK_DEATH` of the tests catches it |
| `x / 0.0` | infinity, as in C++: `blaise.platform` turns the errors off that Pascal would make of it |

Classes that refer to each other in a circle belong in one unit, since the interfaces of Pascal's units cannot. A unit of half a million lines is no trouble to the compiler; `{$I}` divides it into files.

## When things end

This is the difference most likely to cause mistakes. C++ destroys a temporary at the end of the statement. Free Pascal keeps it until the end of the **procedure**:

    Use(MakeThing);      { C++ has freed the thing here. Pascal has not. }
    Rest;

So where it matters when an object is freed, and with weak pointers, locks and `scoped_refptr` it does:

- give a function's result to a variable, and `Reset` it when it is done with;
- or put the statement in a procedure of its own.

A function may be given the variable that its result goes to: `u := u.Resolve(s)`. The original relies on the two being different, so in a port `Result` is written last.

## Blink

Blink has containers, strings and a memory management of its own, and so has the port:

| Blink | Here |
| --- | --- |
| `String`, `StringView` | `UnicodeString`. There is no version with 8 bits, and null is the same as empty |
| `AtomicString` | `TAtomicString`: equal ones are the same, so comparing is quick |
| `StringBuilder`, `UCharLiteralBuffer` | `TLiteralBuffer`, or `+` |
| `Vector`, `HashMap`, `HashSet`, `std::optional` | `TVector`, `THashMap`, `THashSet`, `TOptional`. As values they are copied when changed, not when assigned |
| `html_names::kDivTag`, `kClassAttr`, `svg_names::kPathTag` | `kDivTag`, `kClassAttr`, `kSVGPathTag`: numbers, which become a `TQualifiedName` where one is wanted |
| `GarbageCollected`, `RefCounted`, `std::unique_ptr` | a class from `TGarbageCollected`. Nobody frees it |
| `Member<T>` | a field, named in `Trace` |
| `Persistent<T>` | `TPersistent<T>` |
| `STACK_ALLOCATED`, `DISALLOW_NEW` | a record; a pointer to one is `PThing` |
| `DynamicTo<T>`, `IsA<T>` | `is` and a cast |
| `RuntimeEnabledFeatures` | what is `stable` in this version is on, all else is off, and the question is left out |

Objects are only collected between tasks, when `CollectGarbageIfNeeded` is called. So what a procedure holds in its variables is safe, and a forgotten `Trace` shows as an object that is gone later.

`UseCounter`, console messages, metrics and probes for DevTools are left out.

## Threads

All scripts, styles, layouts and lists of what to paint belong to the main thread. It has one queue of tasks, `TSingleThreadTaskExecutor`, and what Chromium gives to other threads is posted there too. So `Thread`, `WaitableEvent` and Chromium's thread pool are not ported, and whatever takes long must be done in parts.

Other processor cores help in one way only: `ForAll` of `base.threading.worker_pool` does a number of pieces side by side, and the main thread goes on when all are done. The tiles of a page are drawn like that. For whatever is called from a piece:

- It must not touch objects of the collected heap other than to read them, and never make one.
- What it makes for all, such as the pixels of a letter, needs a `TPieceLock`. Mark a thing as made only when it is complete, with `Publish` before the mark is set and `AfterMark` after it was read.
- The result must not depend on which piece is first. Where it would, as with smaller versions of pictures, the piece gives up and the main thread does it afterwards.
- `IsMultiThread` is only set while there are pieces. The counts of texts, arrays, interfaces and `TRefCounted` are safe then, and faster at all other times.

`BLAISE_CORES=1` turns this off, and a picture must be the same to the pixel either way. On Linux threads come from `blaise.threads`, as Free Pascal's own need the C library. On Intel it keeps the variables of a thread behind the register GS. FS belongs to the C library, which is there too when the program went through LLVM (`./build.sh linux-llvm`). On macOS it is `cthreads`, and Windows and GIOCONDA bring theirs.

## Processes

The browser and the pages are in different processes, see [milestone-8.md](milestone-8.md). For whatever goes from one to the other:

- A page process may be in the wrong hands. The browser believes nothing that it says: each number is read with its highest value, each address is compared with the site of the process, and what comes from a page never goes into HTML or a style sheet of the browser as it is.
- The browser never waits for a page process.
- What needs a file, the network or the system goes through a hook that `content.page_process` sets. A unit of Blink that called `blaise.platform` for that would find that it may not.
- A program that shows pages, and also the unit tests, calls `RunIfPageProcess` before anything else.

## Traps

- An anonymous procedure captures variables, not their values. In a loop, let a function make it, whose parameters are its own.
- A new object given straight to a `const` parameter of an interface type is never freed. Give it to a variable first.
- Fields and variables of simple types are not 0 in a record or `object` on the stack. A `class operator Initialize` sets them.
- But `Initialize` is not called for a variable of a unit or program that is an array of such records. It is all zeros, and that must do.
- `Double(x)` of a `QWord` converts the number. For its bits there is `base.bit_cast`.
- `$FFFFFFFFFFFFFFFF` is a signed number, -1. Write `QWord($FFFFFFFFFFFFFFFF)`.
- A comment `{ }` within a comment goes on until both are closed, so no sets like `{h,cc}` in one.
- `Create(...)` called within a constructor of a record makes another record. Write `Self := TThing.Create(...)`.
- Free Pascal works out `Single` expressions with the digits of a `Double`, and C++ does not. A unit that ports `float` code begins with `{$excessprecision off}`.
- `Max(0, X)` and `Min(X, 1)` with a `Double` X pick the version for `Single`, because of the whole number, and lose half of the digits. Write `Max(0.0, X)`.
- `x = 13.1` compares with more digits than a `Double` has. Compare with a variable, or `Double(13.1)`.
- `{$if SizeOf(CHAR) = 1}` does not see a macro. Where the two inclusions differ, there is a `{$define}` around one of them.

## Tests

- Port the original's unit tests with the code, under their names. Say at the top of the file which ones are left out, and why.
- A test that cannot pass on one system for a known reason stays, with `KNOWN_FAILURE` and the reason before it. It counts as failed once it does pass.
- Before a commit, the unit tests pass on Linux for both processors, and on GIOCONDA for both.

## LLVM

`./build.sh linux-llvm` makes a faster program from the same source. Nothing may depend on it: whatever is written has to work with both. LLVM believes more of what the language promises, so three things matter that plain Free Pascal forgives:

- What another thread or process changes in shared memory must be read and written with `Interlocked` functions or barriers. LLVM keeps an ordinary variable in a register for as long as it likes.
- A variable in a test that only has to lie on the stack may be left out altogether. `volatile(X)` and the directive `noinline` keep it there.
- A routine that only assembler calls is not seen, and is left out. `build.sh` names the few that there are.

## Changing a pinned version

Free Pascal: only for a reason, and so with `tools/fpc.patch`, which corrects its compiler. It is done in a commit of its own, with all tests run before and after. Chromium: not at all, except to a later 150 for a fix, and then every ported file that has changed is gone through.
