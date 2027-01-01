#!/usr/bin/env python3
"""v8.py - make the lists that V8 has as macros, from the pinned V8: its tokens,
messages, functions and bytecodes:  tools/v8.py [--check]
With --check it only says whether they are still the same.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import re
import textwrap

import generate
from generate import HEAD, finish, listing

V8 = 'v8/src/'


def fetch(path):
    return generate.fetch(path, V8)


def write(name, text):
    generate.write(name, text, V8)


def macro(text, name):
    """what stands behind #define NAME(...), without comments"""
    start = re.search(r'#define %s\([^)]*\)' % name, text).end()
    lines = []
    # a macro goes on as long as there is a backslash at the end of the line
    for line in text[start:].split('\n'):
        lines.append(line.rstrip('\\ '))
        if not line.endswith('\\'):
            break
    return re.sub(r'/\*.*?\*/', '', '\n'.join(lines), flags=re.S)


def unquoted(strings):
    """the C++ strings that stand one behind the other"""
    # what stands behind backslashes is what C++ makes of it
    return ''.join(re.findall(r'"((?:[^"\\]|\\.)*)"', strings)).encode().decode('unicode_escape')


def quoted(text):
    return "'" + text.replace("'", "''") + "'"


# --- tokens

text = fetch('parsing/token.h')
# the operators that can also stand in front of =
binary = re.findall(r'E\(T, (\w+), ("[^"]*"), (\d+)\)', macro(text, 'BINARY_OP_TOKEN_LIST'))
tokens = []
# the list names a second one in two places, once for each use
for entry in re.finditer(r'\b([TK])\((k\w+), (nullptr|"[^"]*"), (\d+)\)|BINARY_OP_TOKEN_LIST\(T, (\w+)\)',
                         macro(text, 'TOKEN_LIST')):
    kind, name, string, precedence, use = entry.groups()
    if use == 'EXPAND_BINOP_ASSIGN_TOKEN':
        # += and its like, all of the same weight
        tokens += [('T', 'kAssign' + n, unquoted(s) + '=', 2) for n, s, _ in binary]
    elif use:
        tokens += [('T', 'k' + n, unquoted(s), p) for n, s, p in binary]
    else:
        tokens.append((kind, name, '' if string == 'nullptr' else unquoted(string), precedence))
out = HEAD % 'v8/src/parsing/token.h'
out += 'type\n  TToken = (\n' + listing([t[1] for t in tokens]) + ');\n\n'
out += 'const\n  { \'\' if there is no such one }\n  kTokenStrings: array[TToken] of PAnsiChar = (\n'
out += listing([quoted(t[2]) for t in tokens]) + ');\n'
out += '  kTokenPrecedences: array[TToken] of Byte = (\n' + listing([str(t[3]) for t in tokens]) + ');\n'
write('parsing/v8.token.inc', out)

# --- keywords, by their first letter

# the word and its token
words = sorted(re.findall(r'\{"(\w+)",\s*Token::(\w+)\}', fetch('parsing/keywords-gen.h')))
out = HEAD % 'v8/src/parsing/keywords-gen.h'
out += 'const\n  { sorted }\n  kKeywords: array[0..%d] of TKeyword = (\n' % (len(words) - 1)
out += ',\n'.join('    (Text: %s; Token: TToken.%s)' % (quoted(w), t) for w, t in words) + ');\n'
write('parsing/v8.keywords.inc', out)

# --- messages

messages = [(n, unquoted(s)) for n, s in
            re.findall(r'\bT\((\w+),\s*((?:"(?:[^"\\]|\\.)*"\s*)+)\)',
                       macro(fetch('common/message-template.h'), 'MESSAGE_TEMPLATES'))]
# Pascal does not tell large letters from small ones
assert len({n.lower() for n, _ in messages}) == len(messages)
out = HEAD % 'v8/src/common/message-template.h'
out += 'type\n  TMessageTemplate = (\n' + listing(['k' + n for n, _ in messages]) + ');\n\n'
out += 'const\n  { each % is something to be filled in }\n  kMessages: array[TMessageTemplate] of PAnsiChar = (\n'


def pieces(text):
    """no line longer than others"""
    parts = [quoted(text[i:i + 100]) for i in range(0, len(text), 100)] or ["''"]
    return ' +\n      '.join(parts)


out += ',\n'.join('    ' + pieces(s) for _, s in messages) + ');\n'
write('common/v8.message_template.inc', out)

# --- strings that every parser needs

text = fetch('ast/ast-value-factory.h')
strings = re.findall(r'\bF\((\w+), "([^"]*)"\)', macro(text, 'AST_STRING_CONSTANTS'))


def constant(name):
    """dot_for_string is kDotForString"""
    return 'k' + ''.join(p[0].upper() + p[1:] for p in name.split('_'))


out = HEAD % 'v8/src/ast/ast-value-factory.h'
out += 'type\n  TAstString = (\n' + listing([constant(n) for n, _ in strings]) + ');\n\n'
out += 'const\n  kAstStrings: array[TAstString] of PAnsiChar = (\n' + listing([quoted(s) for _, s in strings]) + ');\n'
write('ast/v8.ast_strings.inc', out)

# --- runtime functions

text = fetch('runtime/runtime.h')
# which kind, the name, the number of arguments and of results
functions = re.findall(r'^ +([FI])\((\w+),\s*(-?\d+)(?: */\*.*?\*/)?,\s*(\d)', text, flags=re.M | re.S)
# a small number would mean that the pattern does not fit any more
assert len({f[1] for f in functions}) == len(functions) > 500
# those of kind I can also be called in a way that needs no call
functions = [('k' + n, n, a, r) for _, n, a, r in functions] + \
    [('kInline' + n, '_' + n, a, r) for k, n, a, r in functions if k == 'I']
out = HEAD % 'v8/src/runtime/runtime.h'
out += 'type\n  TRuntimeFunctionId = (\n' + listing([f[0] for f in functions]) + ');\n\n'
out += 'const\n  { how it is called in a script, behind %. Then how many arguments it has, or -1; and how many results }'
out += '\n'
out += '  kRuntimeFunctions: array[TRuntimeFunctionId] of TRuntimeFunction = (\n'
out += listing(['(Name: %s; ArgumentCount: %s; ResultSize: %s)' % (quoted(n), a, r) for _, n, a, r in functions])
out += ');\n'
write('runtime/v8.runtime.inc', out)

# --- bytecodes

text = fetch('interpreter/bytecodes.h')
uses = {'None': '[]', 'ReadAccumulator': '[TRegisterUse.kRead]', 'WriteAccumulator': '[TRegisterUse.kWrite]',
        'ClobberAccumulator': '[TRegisterUse.kClobber]',
        'ReadWriteAccumulator': '[TRegisterUse.kRead, TRegisterUse.kWrite]',
        'ReadAndClobberAccumulator': '[TRegisterUse.kRead, TRegisterUse.kClobber]',
        'ReadAccumulatorWriteShortStar': '[TRegisterUse.kRead, TRegisterUse.kWriteShortStar]'}


def bytecodes(name):
    """V(name, use, operands...), and other lists within"""
    result = []
    # a bytecode, or the name of another list
    for entry in re.finditer(r'\bV(?:_TSA)?\((\w+),\s*ImplicitRegisterUse::k(\w+)([^)]*)\)|\b(\w+_BYTECODES|'
                             r'\w+_BYTECODE_LIST\w*)\(', macro(text, name)):
        code, use, operands, other = entry.groups()
        result += bytecodes(other) if other else [(code, use, re.findall(r'OperandType::k(\w+)', operands))]
    return result


# the ones that need no operand and the ordinary ones, in V8's order
codes = bytecodes('BYTECODE_LIST_WITH_UNIQUE_HANDLERS_IMPL') + bytecodes('SHORT_STAR_BYTECODE_LIST') + \
    bytecodes('BYTECODE_LIST')[-1:]
assert len({c[0] for c in codes}) == len(codes) > 200
out = HEAD % 'v8/src/interpreter/bytecodes.h'
out += 'type\n  TBytecode = (\n' + listing(['k' + c[0] for c in codes]) + ');\n\n'
out += 'const\n  kBytecodes: array[TBytecode] of TBytecodeInfo = (\n'
out += ',\n'.join('    ' + '\n      '.join(textwrap.wrap(
    "(Name: '%s'; Use: %s; Operands: (%s))" % (n, uses[u], ', '.join('TOperandType.k' + o for o in (
        # five operands for each, as Pascal wants all to be of one size
        operands + ['None'] * 5)[:5])), 112)) for n, u, operands in codes) + ');\n'
write('interpreter/v8.bytecodes.inc', out)

finish("V8's lists are those of the pinned version.")
