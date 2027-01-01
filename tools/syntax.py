#!/usr/bin/env python3
"""syntax.py - compares how scripts are read by BLAISE and by V8:  tools/syntax.py PROGRAM [-v] [FILE...]
PROGRAM is tests/print_ast.pas, compiled. For each file the scopes, the tree of each function, or the error must be the
same as V8's own shell gives them. Without files they are those of V8's tests, but for the ones in KNOWN. Files that
differ are listed, with -v with the first line that does.

What is not compared: the order of variables in a scope, which is that of a hash table in V8, functions that V8 does
not compile as they are never reached, the numbers of messages, the sign of NaN, characters above 255, which V8 does
not write as they are, what comes behind a character 0 in a function, where V8 stops, and scripts with asm.js, which
has rules of its own in V8. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import concurrent.futures
import difflib
import os
import re
import subprocess
import sys

import v8_shell

FLAGS = ['--jitless', '--no-lazy', '--allow-natives-syntax', '--compile-only', '--print-ast', '--print-scopes']
# four with strings that V8 does not print whole, and those that use a function which only d8 with V8's checks has
KNOWN = (r'/(function-tostring|regress-regexp-nocase|regress-crbug-613570|regress-372750822|'
         r'generate-random-module(-no-staging)?|regress-(382816108|369652650|388934347-a))\.m?js$')
# addresses, which are others each time
POINTER = re.compile(r'\((0x[0-9a-fA-F]+|nil)\)')


# the same address gets the same number, in the order in which they come
def number_pointers(text):
    seen = {}
    return POINTER.sub(lambda m: '(#%d)' % seen.setdefault(m.group(1), len(seen)), text)


# V8 keeps variables in a table that has no order of its own
def scopes(text):
    """the lines, with variables sorted"""
    result, group = [], []
    for line in re.sub(r'\.0x[0-9a-f]+', '.', POINTER.sub('', text)).split('\n'):
        if re.match(r' *[A-Z_]+ \S*;  //', line):
            group.append(line)
            continue
        result += sorted(group)
        group = []
        # a parameter without a name is written as an address
        result.append(line)
    return result + sorted(group)


# the tree of each function, by the number that V8 gives it
def functions(blocks):
    result = {}
    for block in blocks:
        number = re.search(r'^\. LITERAL ID (-?\d+)$', block, re.M)
        if number:
            # which message an error has is only a number there, and ours are others
            block = re.sub(r'(CALL RUNTIME New\w*Error at -?\d+\n[. ]*LITERAL )\d+', r'\1', block.split('\0')[0])
            block = number_pointers(block.replace('LITERAL -nan', 'LITERAL nan'))
            result[int(number.group(1))] = block.rstrip('\n').split('\n')
    return result


# an error, or scopes and functions; failure says why there is neither
class Result:
    def __init__(self):
        self.error, self.scopes, self.functions, self.failure = None, None, {}, None


def run_theirs(d8, name):
    result = Result()
    try:
        done = subprocess.run([d8, *FLAGS, name], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120,
                              cwd=os.path.dirname(name))
    except subprocess.TimeoutExpired:
        result.failure = 'V8 takes too long'
        return result
    # a module is run all the same: what it imports comes after a second scope, and what it says after an empty line
    text = 'Global scope:\n'.join(done.stdout.decode('latin-1').split('Global scope:\n')[:2])
    # the first part has the scopes, each other one a function
    parts = re.split(r'^\[generating bytecode for function: [^\n]*\]\n--- AST ---\n', text, flags=re.M)
    head = parts[0].split('Global scope:\n')
    if len(head) > 1:
        result.scopes = scopes(head[1].rstrip('\n'))
    is_module = name.endswith('.mjs')
    result.functions = functions(re.split(r'\n\n(?=\S|$)', part)[0] if is_module else part for part in parts[1:])
    # the line of the script, and below it a sign under the wrong place
    error = re.search(r'^[^\n]*?:(\d+): (SyntaxError: [^\n]*|RangeError: Maximum call[^\n]*)\n([^\n]*)\n( *)(\^+)',
                      parts[-1], re.M)
    if error and len(parts) == 1:
        message = error.group(2).replace('SyntaxError: ', '').encode('latin-1').decode('utf-8', 'replace')
        # the sign stands as far in as the place in the line
        result.error = (int(error.group(1)), len(error.group(4)), message)
    elif len(parts) == 1:
        result.failure = 'V8 says: ' + text[-300:]
    return result


def location(source, start):
    """line and column of a position, which counts UTF-16 units"""
    # two bytes for each unit
    before = source.encode('utf-16-le', 'surrogatepass')[:2 * start].decode('utf-16-le', 'replace')
    lines = re.split('\r\n|[\n\r\u2028\u2029]', before)
    return len(lines), len(lines[-1])


def run_ours(program, name):
    result = Result()
    try:
        done = subprocess.run([program, name], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
    except subprocess.TimeoutExpired:
        result.failure = 'takes too long'
        return result
    # the first line says nothing about the script
    text = done.stdout.decode('utf-8', 'replace').split('\n', 1)[1]
    if done.returncode:
        result.failure = 'ends with %d: %s' % (done.returncode, text[-300:])
        return result
    error = re.match(r'error (-?\d+) (-?\d+) (.*)', text)
    if error:
        with open(name, encoding='utf-8', errors='replace', newline='') as f:
            line, column = location(f.read(), int(error.group(1)))
        result.error = (line, column, error.group(3))
        return result
    parts = text.split('--- AST ---\n')
    result.scopes = scopes(parts[0].rstrip('\n'))
    result.functions = functions(parts[1:])
    return result


def same(ours, theirs):
    # V8 writes only half of a character above U+00FF, and stops altogether if that is 0
    last = len(theirs) - 1
    if 0 <= last < len(ours) and ours[last].startswith(theirs[last]):
        rest = ours[last][len(theirs[last]):]
        if rest and ord(rest[0]) > 255 and ord(rest[0]) % 256 == 0:
            ours = ours[:last] + [theirs[last]]
    if ours == theirs:
        return True
    for kind, i, i_end, j, j_end in difflib.SequenceMatcher(None, ours, theirs, False).get_opcodes():
        if kind == 'equal':
            continue
        is_wide = [any(ord(c) > 255 for c in line) for line in ours[i:i_end]]
        # it may also stop at such a character
        if not (any(is_wide) if j_end == len(theirs) else all(is_wide) and is_wide):
            return False
    return True


# None if they are the same
def difference(ours, theirs):
    if ours.failure or theirs.failure:
        return ours.failure or theirs.failure
    if ours.error != theirs.error:
        return 'ours: %s\n    V8: %s' % (ours.error, theirs.error)
    # a wrong script has no trees
    if ours.error or any('scope is an asm module' in line for line in theirs.scopes):
        return None
    for number, tree in sorted(theirs.functions.items()):
        if not same(ours.functions.get(number, []), tree):
            return 'function %d\n' % number + changes(ours.functions.get(number, []), tree)
    if not same(ours.scopes, theirs.scopes):
        return 'scopes\n' + changes(ours.scopes, theirs.scopes)
    return None


# the first lines that differ, with two around them
def changes(ours, theirs):
    lines = difflib.unified_diff(ours, theirs, 'ours', 'V8', lineterm='', n=2)
    return '\n'.join('    ' + line[:200] for line, _ in zip(lines, range(24)))


def main():
    program, *names = sys.argv[1:]
    verbose = '-v' in names
    names = [os.path.abspath(n) for n in names if n != '-v'] or [
        n for n in v8_shell.scripts() if not re.search(KNOWN, n)]
    d8, program = v8_shell.shell(), os.path.abspath(program)

    def compare(name):
        return difference(run_ours(program, name), run_theirs(d8, name))

    different = 0
    # the programs run beside each other, Python only waits for them
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        for name, result in zip(names, pool.map(compare, names)):
            if result:
                different += 1
                print(name + (': ' + result if verbose else ''))
    print('%d of %d are the same' % (len(names) - different, len(names)))
    return different > 0


if __name__ == '__main__':
    sys.exit(main())
