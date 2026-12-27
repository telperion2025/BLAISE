Error.prepareStackTrace = function(e, sites){ return [this===Error, String(e), sites] };
function d(s){ var r=[]; for (var n of Object.getOwnPropertyNames(Object.getPrototypeOf(s))) if (n!='constructor') { var v; try { v=s[n]() } catch(x){ v='!'+x } r.push(n+'='+(typeof v=='object'&&v?'obj':typeof v=='function'?'fn '+v.name:v)); } return r.join(' | ') }
function show(st){ print(st[0],st[1],st[2].length); for (var s of st[2]) print('  '+d(s)) }
class A { constructor(){ this.e=new Error('c').stack } m(){ return new Error('m').stack } static s(){ return new Error('s').stack} get g(){ return new Error('g').stack } i=new Error('i').stack }
show(new A().e); show(new A().m()); show(A.s()); show(new A().g); show(new A().i);
var o={f:function(){return new Error('f').stack}, k(){ 'use strict'; return new Error('k').stack}}; show(o.f()); show(o.k()); show(o.f.call(null));
show(eval('new Error("e").stack')); show([1].map(o.f)[0]); show(new Function('return new Error("F").stack')());
var P=Object.getPrototypeOf(o.f()[2][0]); print(Object.getOwnPropertyNames(P)); print(JSON.stringify(Object.getOwnPropertyDescriptor(P,'getThis')));
try{ P.getThis.call({}) }catch(e){ print(e) } try{ P.getThis.call(1) }catch(e){ print(e) } try { new P.constructor } catch(e){print(e)} print(P.constructor.name, Object.keys(o.f()[2][0]).length);
Error.prepareStackTrace = function(e){ throw 5 }; try { new Error('z').stack } catch(e){ print('thrown', e) }
Error.prepareStackTrace = function(e){ return new Error('inner').stack }; print(new Error('z').stack);
Error.prepareStackTrace = 5; print(new Error('z').stack); Error.prepareStackTrace=(e,s)=>s.length; var c={}; Error.captureStackTrace(c); print(c.stack);
