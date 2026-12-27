# Milestone 3: JavaScript

It is reached when at least 95% of the Test262 cases that V8 passes with its compilers switched off pass here.

| Part | State |
| --- | --- |
| Reading scripts: words, syntax trees, variables and scopes | done, but for what is listed below. `tools/syntax.py` compares it with V8 |
| Compiling to V8's bytecode | done. `tools/bytecode.py` compares it with V8 |
| Values, objects and garbage collection | to come |
| Running the bytecode | to come |
| Built-in objects | to come |

## How it is compared

A program of V8, `d8`, with its own checks compiled in prints what it makes of a script: the scopes, the syntax trees and the bytecode. V8's folder `test` has about 11,600 scripts.

- `tools/syntax.py PROGRAM` compares the scopes and the syntax trees of all of them. PROGRAM is `tests/print_ast.pas`, compiled. The d8 is the build of 15.0.245 with V8's checks that Google publishes, and is downloaded.
- `tools/bytecode.py PROGRAM` compares the bytecode of all functions in them, byte for byte, with the constants, the handlers of exceptions and the positions in the script. PROGRAM is `tests/print_bytecode.pas`, compiled. It takes any other scripts too.
- `tools/parsing_tests.py` makes `tests/parsing_data.inc` from the 23,000 scripts in V8's own unit test of its parser.

Of the 11,633 scripts all but 10 give exactly the same. What is left:

- four have strings that V8's printing leaves out or cuts;
- five use a function for tests that only exists in d8 with debug checks;
- one has an error in a regular expression, which V8 finds while it reads the script. This comes with regular expressions.

The bytecode of all of these scripts is the same as V8's, but for the five that need d8's debug checks. It was also compared for 2,956 scripts of Test262, and for large programs such as TypeScript, Babel and three.js: all the same.

## What is made differently

- **There is one parser.** V8 has a second one that skips over functions and only looks for errors. Here every function is parsed fully the first time. If it is not called at once it is not compiled, and is parsed once more, alone, when it is first called. With no second parser there is no need for the data that V8 keeps for it.
- `asm.js` is ordinary JavaScript. V8's extensions, counts of what pages use, hints on what to compile early, decorators and the import phases `source` and `defer` are left out.
- V8 chooses among bytecodes by its settings. Ours are what V8 does with its compilers switched off.
- Syntax trees live in a zone, which is freed at once, as in V8. No strings or arrays of Pascal are in them.
- The first variable that conflicts is named in the order of the script. V8 takes the order of its hash table.

## What is planned

- **Objects.** A value is a word of 32 bits, as in V8 in a browser: a small whole number, or where an object is in memory that is set aside for them. Objects do not move. What is still used is marked and the rest is free again; the stack is looked through for whatever may be an object, so that Pascal code can keep objects in ordinary variables.
- **Running.** One loop with a `case` over the bytecodes. An error is a value that a function returns, not an exception of Pascal.
- **Built-in functions** are written in Pascal by hand. V8 writes them in Torque and in a kind of assembler.
- **Regular expressions.** V8's compiler to its bytecode for them, and what runs it. It can do all that the machine code can.
- **No threads**, as GIOCONDA has none: collecting garbage happens on the main thread, and so does all else.
