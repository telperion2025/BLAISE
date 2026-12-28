// A place in a script that reads or writes remembers the getter or the setter of a prototype.
function read(o){ return o.x }
function write(o, v){ o.x = v }
class A { constructor(){ this.a = 1 } get x(){ return this.a } set x(v){ this.a = v * 2 } }
class B extends A { constructor(){ super(); this.b = 2 } }
var a = new A, b = new B;
for (var i = 0; i < 5; i++) { write(a, i); write(b, i + 10); print(read(a), read(b)) }
// other functions
Object.defineProperty(A.prototype, 'x', { get(){ return 'new ' + this.a }, configurable: true });
write(a, 100); print(read(a), read(b));
(function(){ 'use strict'; function w(o, v){ o.x = v } for (var i = 0; i < 3; i++) try { w(a, 1) } catch (e) { print(e.message) } })();
Object.defineProperty(A.prototype, 'x', { set(v){ this.a = 'set ' + v }, configurable: true });
for (var i = 0; i < 3; i++) print(read(a), read(b));
write(a, 5); print(a.a, read(a));
// a value, and nothing at all
Object.defineProperty(A.prototype, 'x', { value: 7, writable: true, configurable: true });
print(read(a), read(b)); write(a, 8); print(read(a), read(b), Object.keys(a));
delete a.x; print(read(a)); delete A.prototype.x; print(read(a), read(b)); write(b, 3); print(read(b), b.a);
// one in between
var top = { get y(){ return 'top' }, set y(v){ print('top gets', v) } };
var middle = Object.create(top), low = Object.create(middle);
function ry(o){ return o.y } function wy(o, v){ o.y = v }
for (var i = 0; i < 3; i++) { print(ry(low)); wy(low, i) }
Object.defineProperty(middle, 'y', { get(){ return 'middle' }, set(v){ print('middle gets', v) }, configurable: true });
for (var i = 0; i < 3; i++) { print(ry(low)); wy(low, i) }
delete middle.y; print(ry(low)); wy(low, 9);
Object.setPrototypeOf(low, null); print(ry(low)); wy(low, 9); print(ry(low));
// a prototype with a dictionary
var many = {}; for (var i = 0; i < 1500; i++) many['p' + i] = i;
Object.defineProperty(many, 'z', { get(){ return this.q }, set(v){ this.q = v + 1 }, configurable: true });
var m = Object.create(many); function rz(o){ return o.z }
for (var i = 0; i < 4; i++) { m.z = i; print(rz(m)) }
delete many.p3; many.other = 1; m.z = 20; print(rz(m)); delete many.z; print(rz(m)); m.z = 1; print(rz(m), Object.keys(m));
// what a getter changes itself, what it throws, and numbers and strings as this
var odd = { get w(){ Object.defineProperty(odd, 'w', { value: 'fixed', configurable: true }); return 'first' } };
var o = Object.create(odd); for (var i = 0; i < 3; i++) print(o.w);
class T { get bad(){ throw new TypeError('no ' + this.n) } } var t = new T; t.n = 0;
for (var i = 0; i < 3; i++) try { t.n = i; t.bad } catch (e) { print(e.message) }
Object.defineProperty(Number.prototype, 'me', { get(){ 'use strict'; return typeof this }, configurable: true });
Object.defineProperty(String.prototype, 'me', { get(){ return typeof this }, configurable: true });
function me(v){ return v.me } for (var i = 0; i < 3; i++) print(me(i), me('s' + i), me(1.5));
// a proxy among the prototypes
var p = Object.create(new Proxy({}, { get(t, k, r){ return 'proxy ' + String(k) + (r === p) }, set(t, k, v){ print('proxy set', k, v); return true } }));
for (var i = 0; i < 3; i++) { print(ry(p)); wy(p, i) }
