// Every operator with values of every kind on both sides, also when one side is a constant and when a jump follows.
// Machine code has quick ways for some of them, and has to agree with the interpreter on all.
const values = [0, 1, -1, 2, 31, 32, 255, 1073741823, -1073741824, 1073741824, 2147483647, -2147483648, 4294967295, 0.5,
  -1.5, -0, NaN, Infinity, -Infinity, 1e300, '', 'a', '12', 'a longer text that is no name', true, false, null, undefined,
  3n, -7n, Symbol.iterator, {}, [], [5], { valueOf() { return 9; } }, function f() {}, /x/, new Date(5)];
const show = (v) => {
  if (Object.is(v, -0)) return '-0';
  if (typeof v === 'object' && v !== null) return Object.prototype.toString.call(v);
  return typeof v + ':' + (typeof v === 'function' ? v.name : String(v));
};
// one number for a list of texts, so that what is expected stays short
const digest = (texts) => {
  let h = 0;
  for (const t of texts) for (let i = 0; i < t.length; i++) h = (Math.imul(h, 31) + t.charCodeAt(i)) | 0;
  return h >>> 0;
};
const attempt = (f, a, b) => { try { return show(f(a, b)); } catch (e) { return e.name + ' ' + e.message; } };

const binary = ['+', '-', '*', '/', '%', '**', '&', '|', '^', '<<', '>>', '>>>', '<', '>', '<=', '>=', '==', '!=', '===',
  '!==', '&&', '||', '??', 'in', 'instanceof', ','];
for (const op of binary) {
  const plain = new Function('a', 'b', `return a ${op} b`);
  const jump = new Function('a', 'b', `if (a ${op} b) return 'yes'; else return 'no'`);
  const not = new Function('a', 'b', `return !(a ${op} b)`);
  const loop = new Function('a', 'b', `var n = 0; while (a ${op} b) { if (++n > 2) break; } return n`);
  const texts = [];
  for (const a of values) for (const b of values) for (const f of [plain, jump, not, loop]) texts.push(attempt(f, a, b));
  print(op, digest(texts));
}

// the constants that have bytecodes of their own, and some that do not fit into one byte
for (const op of binary) {
  const texts = [];
  for (const c of ['0', '1', '-1', '5', '31', '100', '1000', '100000', '1073741823', 'null', 'undefined', 'true', '"a"']) {
    if (op === '**' && c[0] === '-') continue;
    const right = new Function('a', `return a ${op} ${c}`);
    const jump = new Function('a', `return a ${op} ${c} ? 'yes' : 'no'`);
    for (const a of values) texts.push(attempt(right, a), attempt(jump, a));
  }
  print(op, digest(texts));
}

for (const op of ['-', '+', '~', '!', '!!', 'typeof ', 'void ', '++', '--']) {
  const f = new Function('a', `return ${op}a`);
  const texts = values.map((a) => attempt(f, a));
  print(op, digest(texts), texts.slice(0, 16).join(' '));
}

for (const type of ['number', 'string', 'symbol', 'boolean', 'bigint', 'undefined', 'function', 'object', 'other'])
  print(type, values.map((a) => +new Function('a', `return typeof a === '${type}'`)(a)).join(''));

// what is undefined or null, asked in the ways that become a bytecode of their own
const nullish = [(a) => a == null, (a) => a != null, (a) => a === null, (a) => a === undefined, (a) => a?.x, (a) => a ?? 1,
  (a) => !1 === a || null == a, (a, b = 3) => (a === void 0 ? b : 4)];
for (const f of nullish) print(digest(values.map((a) => attempt(f, a))));

// elements: whole numbers, others, names, too far, below 0; of arrays with holes, of numbers, and of texts
const lists = () => [[1, 2, 3], [1.5, 2.5], ['a', , 'c'], [], 'text', new Uint8Array([7, 8]), new Float64Array([0.1, 2]),
  { 0: 'zero', name: 'n' }, Object.freeze([1, 2])];
const read = (a, i) => a[i];
const write = (a, i, v) => { a[i] = v; return a.length; };
const strictly = (a, i, v) => { 'use strict'; a[i] = v; return a.length; };
for (const i of [0, 1, 2, 3, 5, -1, 1.5, '0', '1', 'name', 'length', 4294967295, NaN]) {
  print(String(i), lists().map((l) => attempt(read, l, i)).join(' '));
  for (const f of [write, strictly])
    print(String(i), lists().map((l) => attempt(() => f(l, i, 2) + '/' + Array.from(l).join())).join(' '));
}
