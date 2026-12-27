function t(f){try{print(f())}catch(e){print(String(e))}}
class B{}
for (let r of [1,"",null,undefined,Symbol(),{},[]]) { t(()=>typeof new (class extends B{constructor(){super();return r}})); t(()=>typeof new (class extends B{constructor(){return r}})); t(()=>typeof new (class {constructor(){return r}}));}
t(()=>class C {[a.b = "foo"]() {}}); var a={}; t(()=>class C {[a.b = "foo"]() {}});
t(()=>eval('var x; let y; ()=>y')); t(()=>eval('let foo = 1; function lazy() { foo = 2; } lazy(); foo;'));
t(()=>{let q=1; eval('var q=2')}); t(()=>{let q=1; {eval('var q=2')}}); t(()=>{ {let q=1;} eval('var q=2'); return q});
var x=3; (function(){ eval('var x=5; let y; ()=>y'); print(x)})();
t(()=>{ eval("var z1; let z1") });
print(Math.log1p(1.7976931348623157e308), Math.log1p(1e300), Math.log1p(-1), Math.log1p(1e-300), Math.log1p(Infinity),Math.log1p(2**60));
t(()=>new class B extends A(eval) { }); t(()=>undefined.prototype);
t(()=>[].foo()); t(()=>{let u; u()}); t(()=>{let u={a:{}}; u.a.b()}); t(()=>{let u={a:{}}; u.a['b']()}); t(()=>{let u={a:{}}; new u.a.b}); t(()=>{let [q]=1}); t(()=>{let u=[]; u[0]()}); t(()=>{null.x=3});
t(()=>Function("});(function(){")); t(()=>Function("a","b){")); t(()=>Function("/*","*/){"));t(()=>Function("a,","return 1")(2));
var u; t(()=>u.foo.bar); t(()=>u[Symbol.iterator]); t(()=>{for (let k of u);}); t(()=>{let {a:{b}}={}}); t(()=>{let {a}=null});
t(()=>{ delete null.x}); t(()=>{ 'use strict'; delete Object.freeze({x:1}).x}); t(()=>1 in 1); t(()=>({}) instanceof 3); t(()=>({}) instanceof (()=>1));
