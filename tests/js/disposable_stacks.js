function t(f){try{print(String(f()))}catch(e){print(e.name+': '+e.message, e.error, e.suppressed)}}
var log=[];
function r(n,th){return {[Symbol.dispose](){log.push(n); if(th) throw new Error(n)}}}
function ar(n,th){return {async [Symbol.asyncDispose](){log.push(n); if(th) throw new Error(n)}}}
t(()=>{using a=r(1); using b=r(2); using c=null; log.push('body')}); print(log); log=[];
t(()=>{using a=r(1,1); using b=r(2,1); throw new Error('body')}); print(log); log=[];
t(()=>{using a=5});t(()=>{using a={}});t(()=>{using a={[Symbol.dispose]:5}});
for (const k of ['use','dispose','adopt','defer','move','disposed']) { t(()=>DisposableStack.prototype[k]);t(()=>DisposableStack.prototype.dispose.call({}));}
for (const C of [DisposableStack,AsyncDisposableStack]) {
 t(()=>C());t(()=>C.length+C.name);t(()=>Object.getOwnPropertyNames(C.prototype));t(()=>Object.getOwnPropertySymbols(C.prototype).map(String));
 t(()=>{let s=new C; s.use(5)});t(()=>{let s=new C; s.adopt(5)});t(()=>{let s=new C; s.defer(5)});t(()=>{let s=new C; s.use({})});
 t(()=>{let s=new C; print(s.use(null),s.use(undefined),s.adopt(3,x=>log.push('ad'+x)),s.defer(()=>log.push('d'))); let u=s.move(); print(s.disposed,u.disposed, String(u)); (u.dispose||u.disposeAsync).call(u); print(u.disposed); s.use(null)});
 for(const m of ['use','adopt','defer','move']) t(()=>{let s=new C;(s.dispose||s.disposeAsync).call(s); s[m](null,()=>1)});
 t(()=>C.prototype.use.call({}));
 t(()=>Object.getOwnPropertyDescriptor(C.prototype,'disposed').get.call({}));
 t(()=>{class D extends C{}; let d=new D; return d instanceof C && d.use===C.prototype.use});
}
print(log); log=[];
print(AsyncDisposableStack.prototype.disposeAsync===AsyncDisposableStack.prototype[Symbol.asyncDispose]);
AsyncDisposableStack.prototype.disposeAsync.call(3).catch(e=>print(e));
let n=0; (function tick(){log.push('t'+n); if(n++<14) Promise.resolve().then(tick)})();
(async()=>{
 async function f(){ await using a=ar('a',1); using b=r('b',1); await using c=null; await using d=r('d',1); using e=r('e'); log.push('body'); return 7}
 try { print(await f()) } catch(e){ print(e.name,e.message,e.error,e.suppressed, e.suppressed.error,e.suppressed.suppressed)}
 print(log);log=[];
 {await using x=undefined; log.push('x')} log.push('after');
 for (await using y of [ar('p'),ar('q')]) log.push('loop');
 for (using y of [r('p'),r('q')]) log.push('loop');
 let s=new AsyncDisposableStack; s.use(r('1'));s.use(ar('2',1));s.use(null);s.defer(()=>{throw 5});s.adopt(4,async v=>{log.push(v)});
 try{await s.disposeAsync()}catch(e){print(e,e.error,e.suppressed)}
 print(await s.disposeAsync());
 print(log);
 try{ await using z={}}catch(e){print(e)}
 try{ await using z={[Symbol.asyncDispose]:3}}catch(e){print(e)}
 try{ await using z=3}catch(e){print(e)}
})();
