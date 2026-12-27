function show(f){ try { print(f()); } catch(e) { print(e.stack || e); } }
class A { x = new Error('f').stack; static s = new Error('s').stack; m(){ return new Error('m').stack } static sm(){ return new Error('sm').stack } get g(){return new Error('g').stack} }
print(new A().x); print(A.s); print(new A().m()); print(A.sm()); print(new A().g);
var o = { a: function(){ return new Error('a').stack }, b(){ return new Error('b').stack}, ['c d'](){return new Error('cd').stack}, 5(){return new Error('5').stack} };
print(o.a()); print(o.b()); print(o['c d']()); print(o[5]()); o.z=o.b; print(o.z()); print(o.b.call(new A)); print(o.b.apply(o,[])); print(Reflect.apply(o.b,o,[]));
print(o.b.call(5)); print(o.b.call('s')); print(o.b.call(null)); print(o.b.call(undefined)); print(o.b.call(new Proxy({}, {})));print(o.b.call(A));print(o.b.call(Object.create(null)));print(o.b.call(new Map));print(o.b.call([]));
print([1].map(()=>new Error('map').stack)[0]); print([1].map(o.b)[0]);
show(()=>eval('new Error("ev").stack')); show(()=>eval('(function q(){return new Error("ev").stack})()')); show(()=>new Function('return new Error("fn").stack')());
show(()=>(0,eval)('eval("new Error(1).stack")'));
show(()=>eval('new Error("ev").stack\n//# sourceURL=foo.js'));
function F(){ this.s = new Error('F').stack } print(new F().s); print(Reflect.construct(F,[]).s);
class B extends Error { constructor(){ super('B') } } print(new B().stack);
class C extends B {} print(new C().stack);
show(()=>'x'.indexOf.call(null)); show(()=>''.toLowerCase.call(null)); show(()=>DataView.prototype.getInt8.call(1)); show(()=>new DataView(new ArrayBuffer(1)).getInt16(0));
show(()=>[].reduce((a,b)=>a)); show(()=>new Array(-1)); show(()=>JSON.parse('{')); show(()=>JSON.stringify(1n)); show(()=>Symbol()+''); show(()=>null.x); show(()=>undefinedVar); show(()=>new Promise()); show(()=>Promise());
show(()=>[1].forEach(function named(){ throw new Error('n') })); show(()=>[3,1].sort(()=>{throw new Error('s')})); show(()=>'a'.replace(/a/,()=>{throw new Error('r')}));
show(()=>{ var x={toString(){throw new Error('ts')}}; return ''+x }); show(()=>{ var x={valueOf(){throw new Error('vo')}}; return Math.max(x) });
function rec(n){ return n ? rec(n-1) : new Error('rec').stack } print(rec(20)); Error.stackTraceLimit=3; print(rec(20)); Error.stackTraceLimit=0; print(rec(3)); Error.stackTraceLimit=300; print(rec(250).split('\n').length); Error.stackTraceLimit='x'; print(new Error('q').stack); Error.stackTraceLimit=10;
var e = {}; Error.captureStackTrace(e); print(e.stack); function cap(){ Error.captureStackTrace(e, cap); return e.stack } print(cap()); e.stack=5; print(e.stack);
show(()=>Error.captureStackTrace(1)); show(()=>Error.captureStackTrace(Object.freeze({})));
var g=function*(){ yield new Error('gen').stack }; print(g().next().value); print([...g()][0]);
print(new Error('n',{cause:1}).stack); var en=new Error('x'); en.name='Foo'; en.message='changed'; print(en.stack);
