function fib(n) { return n < 2 ? n : fib(n-1) + fib(n-2); }
print(fib(20));
let o = {a: 1, b: {c: 2}, get x() { return this.a + 1; }};
print(o.x, o.b.c, o["a"]);
o.d = 5; for (var k in o) print(k, o[k]);
class A { #p = 3; constructor(x) { this.x = x; } get p() { return this.#p; } static s() { return "s"; } m() { return this.x; } }
class B extends A { constructor() { super(7); } m() { return super.m() * 2; } }
let b = new B(); print(b.m(), b.p, B.s(), b instanceof A);
function* g() { try { let x = yield 1; print("got", x); yield* [2,3]; } finally { print("fin"); } }
try { null.x } catch (e) { print(e, e.stack); }
try { undefinedVar } catch (e) { print(e); }
var s = 0; for (let i = 0; i < 1e6; i++) s += i; print(s);
print(typeof o, typeof print, typeof null, `t${1+1}`);
print(((a, ...r) => r.length)(1,2,3), (function(){return arguments.length})(1,2));
var {a, ...rest} = o; print(a, Object.keys(rest).length);
label: for (;;) { for (;;) break label; }
switch (3) { case 1: print(1); case 3: print("three"); default: print("d"); }
print(eval("var ev = 4; ev * 2"), ev);
print(new Function("a", "b", "return a*b")(6,7));
print(Object.getOwnPropertyNames(Object.prototype).length);
print(1/3, 1e21, -0, 123456789012345680000, 0.1+0.2, 5 % 3, 2**10, 7 >>> 1, ~5, 10n**20n);
