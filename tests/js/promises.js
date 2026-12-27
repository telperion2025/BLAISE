// what setTimeout of a shell does: later than all that waits now
function later(f,n=20){n?Promise.resolve().then(()=>later(f,n-1)):f()}
let log=[];const p=(...a)=>print(...a.map(x=>typeof x=='object'&&!(x instanceof Error)?JSON.stringify(x):String(x)));
Promise.resolve(1).then(v=>p('a',v)).then(()=>p('a2')).then(()=>p('a3'));
new Promise(r=>r(Promise.resolve(2))).then(v=>p('b',v));
new Promise((_,r)=>r('no')).catch(e=>p('c',e)).finally(()=>p('fin'));
async function f(x){p('f0');let y=await x;p('f1',y);try{await Promise.reject('rej')}catch(e){p('f2',e)};return 'r'}
f(5).then(v=>p('f done',v));f({then(r){p('then');r(9)}}).then(v=>p('f done2',v));
Promise.all([1,Promise.resolve(2),new Promise(r=>later(()=>r(3)))]).then(v=>p('all',v));
Promise.allSettled([1,Promise.reject(2)]).then(v=>p('settled',v));
Promise.any([Promise.reject(1),2]).then(v=>p('any',v));
Promise.any([Promise.reject(1)]).catch(v=>p('any',v,v.errors,v.message));
Promise.race([new Promise(()=>{}),2]).then(v=>p('race',v));Promise.any([]).catch(e=>p(e,e.errors));Promise.all([]).then(e=>p(e));
Promise.try((a,b)=>a+b,1,2).then(v=>p('try',v));Promise.try(()=>{throw 'x'}).catch(v=>p('try',v));
let w=Promise.withResolvers();w.promise.then(v=>p('w',v));w.resolve('W');p(Object.keys(w));
for(let g of [()=>Promise(),()=>new Promise,()=>new Promise(3),()=>Promise.resolve.call(1),()=>Promise.all.call(1),()=>Promise.all.call(function(){}),()=>Promise.prototype.then.call(1),()=>new Promise(()=>{throw 1}).catch(()=>p('t'))])try{p(g())}catch(e){p(e)}
Promise.all(3).catch(e=>p(e));Promise.all({}).catch(e=>p(e));
let self;self=new Promise(r=>later(()=>r(self)));self.catch(e=>p(e));
async function* ag(){try{let x=yield 1;p('got',x);yield Promise.resolve(2);yield* [3,Promise.resolve(4)];return 5}finally{p('ag fin')}}
(async()=>{for await(let x of ag())p('ag',x);let i=ag();p(await i.next(),await i.next('q'),await i.return('z'),await i.next());i=ag();try{await i.throw('T')}catch(e){p(e)};
 i=ag();let ps=[i.next(),i.next(),i.next(),i.next(),i.next(),i.next()];p(await Promise.all(ps));
 for await(let x of [1,Promise.resolve(2)])p(x);
 try{for await(let x of [Promise.reject('RR')])p(x)}catch(e){p(e)}
 p(await Array.fromAsync([1,Promise.resolve(2)]),await Array.fromAsync(ag(),x=>x*2),await Array.fromAsync({length:2,0:Promise.resolve('x'),1:'y'}));
 for(let q of [[1,2],[undefined],[{[Symbol.asyncIterator]:1}],[{[Symbol.iterator]:1}],[[1],()=>{throw 'mm'}]])await Array.fromAsync(...q).then(p,p);
 try{ag.prototype.next.call(3).catch(p);Object.getPrototypeOf(ag.prototype).next.call(3).catch(p)}catch(e){p(e)}
})();
(async()=>{let o={async *[Symbol.asyncIterator](){yield 1},async m(){return this===o}};for await(let x of o)p(x);p(await o.m())})();
class S extends Promise{};p(S.resolve(1) instanceof S, S.resolve(1).then(()=>{}) instanceof S);
p('end');
