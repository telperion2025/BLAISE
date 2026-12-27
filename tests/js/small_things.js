// What test262 found: each of these was wrong once.
function attempt(f) {
  try { print(f()); } catch (e) { print(e.name, e.message); }
}
// A variable used before it has its value, in functions which are compiled when they are called.
attempt(function() { { let y = f(); function f() { y; } } });
attempt(() => { { let y = f(); function f() { return y; } } });
attempt(function named() { { let y = f(); function f() { return y + 1; } } });
attempt(function() { switch (1) { case 0: let x; case 1: (function() { x; })(); } });
attempt(function() { switch (1) { case 0: let x; case 1: x; } });
attempt(arguments => arguments);
attempt(() => (eval => eval)(3));
// Sums are rounded once.
let x = 9007199254740994, y = 1 - 1 / 65536;
print(x + y - x, y + x - x, (x + y) / 1, x * (1 + 2 ** -52), 1e308 * 10 / 10, 5e-324 / 2 * 2, 2 ** -1074 * 0.5);
// The parameters of a generator may change.
function* count(n) { while (n > 0) { yield n; yield* count(--n); } return 'end ' + n; }
print([...count(4)].join());
function* swap(a, b) { a = [b, b = a][0]; const c = yield [a, b]; a += c; yield [a, b, arguments[0]]; }
const swapped = swap('p', 'q');
print(swapped.next().value, swapped.next('!').value);
// Objects without a prototype.
print(Object.getPrototypeOf({__proto__: null}), Object.getPrototypeOf({__proto__: null, a: 1}),
      Object.getPrototypeOf({a: 1, __proto__: null}), Object.getPrototypeOf({a: {__proto__: null}}.a));
// Assigning in a class is always strict, around it is not.
const frozen = Object.freeze({a: 1});
attempt(function() { frozen.a = 2; frozen['a'] = 3; return frozen.a; });
attempt(function() { class A { static m() { frozen.a = 2; } } A.m(); });
attempt(function() { class A { static m(k) { frozen[k] = 2; } } A.m('a'); });
attempt(function() { class A { static x = (frozen.a = 2); } });
attempt(function() { class A { static m() { undeclared_one = 2; } } A.m(); });
attempt(function() { f() = 1; function f() { print('called'); } });
// Proxies revoked while their trap is looked for.
for (const use of [p => p(), p => new p(), p => p.a, p => 'a' in p, p => { p.a = 1; }, p => delete p.a, p => Object.keys(p),
                   p => Object.getPrototypeOf(p), p => Object.isExtensible(p), p => Object.defineProperty(p, 'a', {})]) {
  const r = Proxy.revocable(function() { return this === undefined ? 'none' : 'some'; },
                            new Proxy({}, {get(t, k) { r.revoke(); }}));
  attempt(() => { const v = use(r.proxy); return typeof v == 'object' ? 'object' : String(v); });
}
// The iterator of a number gets the number itself.
Object.defineProperty(Number.prototype, Symbol.iterator, {configurable: true, get() {
  'use strict';
  print(typeof this);
  return function*() { 'use strict'; yield typeof this; };
}});
print(Array.from(5));
delete Number.prototype[Symbol.iterator];
// A long chain in which each key is the value before it.
const chain = new WeakMap(), first = {};
for (let i = 0, k = first; i < 50000; i++) { const next = {i}; chain.set(k, next); k = next; }
let length = 0;
for (let junk = 0; junk < 200; junk++) new Array(10000).fill(junk);
for (let k = first; k = chain.get(k);) length++;
print(length);
