# Milestone 3: JavaScript

It is reached when at least 95% of the Test262 cases that V8 passes with its compilers switched off pass here.

| Part | State |
| --- | --- |
| Reading scripts: words, syntax trees, variables and scopes | done, but for what is listed below. `tools/syntax.py` compares it with V8 |
| Compiling to V8's bytecode | done. `tools/bytecode.py` compares it with V8 |
| Values, objects and garbage collection | done |
| Running the bytecode, modules and `using` | done, but for the import phases source and defer |
| Built-in objects | Object, Function, Error, Array, Number, Boolean, BigInt, Symbol, String, Math, Reflect, Proxy, JSON, RegExp, Map, Set, the weak ones, Iterator, Promise and all that is asynchronous, ArrayBuffer and typed arrays, Atomics, Date, DisposableStack and Temporal are done. To come: Intl |

## How it is compared

A program of V8, `d8`, with its own checks compiled in prints what it makes of a script: the scopes, the syntax trees and the bytecode. V8's folder `test` has about 11,600 scripts.

- `tools/syntax.py PROGRAM` compares the scopes and the syntax trees of all of them. PROGRAM is `tests/print_ast.pas`, compiled. The d8 is the build of 15.0.245 with V8's checks that Google publishes, and is downloaded.
- `tools/bytecode.py PROGRAM` compares the bytecode of all functions in them, byte for byte, with the constants, the handlers of exceptions and the positions in the script. PROGRAM is `tests/print_bytecode.pas`, compiled. It takes any other scripts too.
- `tools/parsing_tests.py` makes `tests/parsing_data.inc` from the 23,000 scripts in V8's own unit test of its parser.
- `tests/d8.pas` runs scripts as V8's d8 does, and has its `print`, `load`, `read`, `quit`, `setTimeout`, `gc` and `performance.now`.
- `tools/scripts.py` runs the scripts in `tests/js/` in V8's d8 and makes `tests/scripts_data.inc` from what they print. The unit test `tests/scripts_unittest.pas` runs them here, on every system, and wants to see the same.
- `tools/mjsunit.py` runs V8's own tests of scripts, `test/mjsunit`, with `tests/d8.pas`. Of the 7,263 that pass in V8 without its compilers and need no WebAssembly and no threads, 6,615 pass here. Of the rest more than 200 ask about things inside V8 that are not here, such as its protectors, about 45 are for the import phase defer, which is an experiment, and others for shared structures, ShadowRealm and more that needs a flag.

- `tools/test262.py` runs Test262, the tests that the language itself has. V8 passes 100,732 runs without its compilers; most scripts run twice, as strict code and not. 97,836 of them pass here, which is 97%. Of the other 2,896 nearly 2,700 need Intl, and about 220 need threads.

Of the 11,633 scripts all but 9 give exactly the same. What is left:

- four have strings that V8's printing leaves out or cuts;
- five use a function for tests that only exists in d8 with debug checks.

The bytecode of all of these scripts is the same as V8's, but for the five that need d8's debug checks. It was also compared for 2,956 scripts of Test262, and for large programs such as TypeScript, Babel and three.js: all the same.

## What is made differently

- **There is one parser.** V8 has a second one that skips over functions and only looks for errors. Here every function is parsed fully the first time. If it is not called at once it is not compiled, and is parsed once more, alone, when it is first called. With no second parser there is no need for the data that V8 keeps for it.
- `asm.js` is ordinary JavaScript. V8's extensions, counts of what pages use, hints on what to compile early, decorators and the import phases `source` and `defer` are left out.
- V8 chooses among bytecodes by its settings. Ours are what V8 does with its compilers switched off.
- Syntax trees live in a zone, which is freed at once, as in V8. No strings or arrays of Pascal are in them.
- The first variable that conflicts is named in the order of the script. V8 takes the order of its hash table.

- **Objects.** A value is a word of 32 bits, as in V8 in a browser: a small whole number, or where an object is in memory that is set aside for them. Objects never move. What is still used is marked and the rest is free again; the stack is looked through for whatever may be an object, so that Pascal code can keep objects in ordinary variables.
- **Running.** One loop with a `case` over the bytecodes. The stack of scripts is apart from Pascal's.
- **Errors.** What a script throws goes to the innermost `TryRun` with `longjmp`, not with an exception of Pascal. A function that calls something that can throw must therefore have no variables that Pascal frees at its end, such as strings.
- **Built-in functions** are written in Pascal by hand. V8 writes them in Torque and in a kind of assembler. Quick ways for common cases are only there where they matter.
- **Regular expressions.** The parser is V8's. What makes instructions from the tree and runs them is written for BLAISE, and much smaller: V8 makes a graph first, which serves its machine code. Two errors of V8 are not repeated, `src/v8/src/regexp/v8.regexp_parser.pas` says which.
- **Unicode.** The properties of characters come from tables of our own, made from Unicode's data by `tools/icutables.pas`.
- **Temporal** is Pascal made from the Rust that Chromium uses, temporal_rs and ICU4X's calendars. Names of time zones come from its table, all else about them from ICU's.
- **Time zones.** `tools/timezones.py` makes a table of them from the files of ICU that `tools/icu.sh` fetches.
- **No threads**, as GIOCONDA has none: collecting garbage happens on the main thread, and so does all else.
