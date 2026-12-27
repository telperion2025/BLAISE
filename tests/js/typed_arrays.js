let n=0;
function t(f){n++;try{let r=f();print(n,typeof r=='object'&&r&&r.join?r.constructor.name+'['+r.join()+']':String(r))}catch(e){print(n,'!!',e,'|',f.toString().slice(4))}}
const TA=Object.getPrototypeOf(Uint8Array);
const kinds=[Uint8Array,Int8Array,Uint16Array,Int16Array,Uint32Array,Int32Array,Uint8ClampedArray,Float32Array,Float64Array,Float16Array,BigInt64Array,BigUint64Array];
// constructors
for(const K of kinds){
 const big=K.name.startsWith('Big');
 const v=big?[1n,-1n,300n,2n**63n,2n**64n]:[1,-1,1.5,2.5,300,-300,70000,2**31,2**32+5,1e10,NaN,Infinity,-0,0.1,65519,65520,1e-8];
 t(()=>new K(v)); t(()=>new K(3)); t(()=>new K(new Set(v))); t(()=>new K({length:2,0:v[0],1:v[1]}));
 t(()=>K(1)); t(()=>new K(-1)); t(()=>new K(2**53)); t(()=>new K(Symbol())); t(()=>new K('3')); t(()=>new K(null)); t(()=>new K(big?1n:'x'));
 t(()=>K.from(v)); t(()=>K.from(v,(x,i)=>big?x+BigInt(i):x+i)); t(()=>K.of(...v)); t(()=>K.from({length:2}));
 t(()=>K.from(null)); t(()=>K.from([1],3)); t(()=>K.from.call(3,[1]));t(()=>K.from({[Symbol.iterator]:3}));t(()=>new K({[Symbol.iterator]:3}));
 t(()=>new K(new ArrayBuffer(16),1)); t(()=>new K(new ArrayBuffer(16),8)); t(()=>new K(new ArrayBuffer(16),8,1)); t(()=>new K(new ArrayBuffer(16),8,100));t(()=>new K(new ArrayBuffer(16),24));t(()=>new K(new ArrayBuffer(16),-8));
 t(()=>new K(new ArrayBuffer(13)));t(()=>new K(new ArrayBuffer(13,{maxByteLength:32})));t(()=>new K(new ArrayBuffer(16),0,-1));
 for(const L of kinds) t(()=>new K(new L(big==L.name.startsWith('Big')?v:0).slice(0,4)));
 for(const L of [Uint8Array,Float32Array,BigInt64Array]) t(()=>{let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a});
 const a=new K(v);
 t(()=>a.sort()); t(()=>a.toSorted((x,y)=>x<y?1:x>y?-1:0)); t(()=>a.toReversed()); t(()=>a.reverse()); t(()=>a.at(-1)); t(()=>a.at(100)); t(()=>a.with(0,big?9n:9)); t(()=>a.with(100,big?1n:1)); t(()=>a.with(0,big?1:1n));
 t(()=>a.slice(1,3)); t(()=>a.slice(-2)); t(()=>a.subarray(1,3)); t(()=>a.subarray(1,3).byteOffset);
 t(()=>a.indexOf(v[1])); t(()=>a.lastIndexOf(v[1])); t(()=>a.includes(NaN)); t(()=>a.includes(undefined)); t(()=>a.indexOf(NaN)); t(()=>a.includes(-0)); t(()=>a.lastIndexOf(v[0],-3));t(()=>a.lastIndexOf(v[0],-300));t(()=>a.indexOf(v[0],-3));
 t(()=>a.fill(v[1],1,-1)); t(()=>a.copyWithin(0,3)); t(()=>a.copyWithin(2,0,3)); t(()=>a.join('-')); t(()=>a.toString()); t(()=>a.toLocaleString());
 t(()=>a.map(x=>big?x*2n:x*2)); t(()=>a.map(x=>big?1:1n)); t(()=>a.filter((x,i)=>i%2)); t(()=>a.every(x=>x!=77)); t(()=>a.some(x=>x==1)); t(()=>a.find(x=>x>1)); t(()=>a.findIndex(x=>x>1)); t(()=>a.findLast(x=>x>1)); t(()=>a.findLastIndex(x=>x>1)); t(()=>a.reduce((x,y)=>x+y)); t(()=>a.reduceRight((x,y)=>x+','+y)); t(()=>new K(0).reduce(x=>x)); t(()=>new K(0).reduceRight(x=>x));
 t(()=>[...a.entries()].join(';')); t(()=>[...a.keys()]); t(()=>[...a]); t(()=>a[Symbol.toStringTag]); t(()=>Object.prototype.toString.call(a)); t(()=>JSON.stringify(a)); t(()=>[a.length,a.byteLength,a.byteOffset,a.BYTES_PER_ELEMENT]);
 t(()=>a.map(3)); t(()=>a.forEach()); t(()=>a.find({})); t(()=>a.reduce('x')); t(()=>a.sort(3)); t(()=>a.toSorted(null)); t(()=>a.set([1n,2],1)); t(()=>a.set([],-1)); t(()=>a.set([1],100)); t(()=>a.set(null)); t(()=>a.set(3)); t(()=>a.set([],Infinity));
 t(()=>{class S extends K{};let s=new S(4);return [s.slice(1).constructor.name,s.map(x=>x).constructor.name,s.filter(x=>1).constructor.name,s.subarray(1).constructor.name,s.toSorted().constructor.name,s.with(0,v[0]).constructor.name]});
 t(()=>{class S extends K{static get [Symbol.species](){return Uint8Array}};let s=new S(4);return s.slice(1).constructor.name});
 t(()=>{class S extends K{constructor(){super(1)}};let s=new S();return s.map(x=>x).constructor.name});
 t(()=>{class S extends K{constructor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name});
}
// receivers
for(const k of Reflect.ownKeys(TA.prototype)){const d=Object.getOwnPropertyDescriptor(TA.prototype,k);const f=d.get||d.value;if(k=='toString'||k=='constructor')continue;t(()=>f.call([],()=>1));t(()=>f.call(undefined));t(()=>f.call(new DataView(new ArrayBuffer(1))));}
t(()=>TA()); t(()=>new TA()); t(()=>TA.from([1])); t(()=>TA.of(1)); t(()=>TA.of.call(Array,1)); t(()=>TA.from.call(Object,[1]));t(()=>TA.of.call(function(){return new Uint8Array(1)},1,2));
// detached
const d=new Uint8Array(8); d.buffer.transfer();
for(const k of Reflect.ownKeys(TA.prototype)){const D=Object.getOwnPropertyDescriptor(TA.prototype,k);const f=D.get||D.value;if(k=='constructor')continue;t(()=>f.call(d,()=>1));}
t(()=>d[0]); t(()=>d[0]=1); t(()=>Object.keys(d)); t(()=>new Uint8Array(d)); t(()=>new Uint8Array(d.buffer)); t(()=>new Uint8Array(2).set(d)); t(()=>[...d]);t(()=>0 in d);
// while running
t(()=>{let a=new Uint8Array(4);return a.map((x,i)=>{if(i==1)a.buffer.transfer();return i})});
t(()=>{let a=new Uint8Array(4);let r=[];a.forEach((x,i)=>{if(i==1)a.buffer.transfer();r.push(x)});return r});
t(()=>{let a=new Uint8Array(4);return a.fill({valueOf(){a.buffer.transfer();return 1}})});
t(()=>{let a=new Uint8Array(4);return a.copyWithin(1,{valueOf(){a.buffer.transfer();return 0}})});
t(()=>{let a=new Uint8Array(4);return a.includes(undefined,{valueOf(){a.buffer.transfer();return 0}})});
t(()=>{let a=new Uint8Array(4);return a.indexOf(undefined,{valueOf(){a.buffer.transfer();return 0}})});
t(()=>{let a=new Uint8Array(4);return a.lastIndexOf(0,{valueOf(){a.buffer.transfer();return 0}})});
t(()=>{let a=new Uint8Array(4);return a.join({toString(){a.buffer.transfer();return '-'}})});
t(()=>{let a=new Uint8Array(4);return a.slice({valueOf(){a.buffer.transfer();return 0}})});
t(()=>{let a=new Uint8Array(4);return a.subarray({valueOf(){a.buffer.transfer();return 0}})});
t(()=>{let a=new Uint8Array(4);return a.sort((x,y)=>{if(a.length)a.buffer.transfer();return 0})});
t(()=>{let a=new Uint8Array(4);return a.with(0,{valueOf(){a.buffer.transfer();return 0}})});
t(()=>{let a=new Uint8Array(4);return a.set({get length(){a.buffer.transfer();return 2}})});
t(()=>{let a=new Uint8Array(4);return a.at({valueOf(){a.buffer.transfer();return 0}})});
// resizable
{const b=new ArrayBuffer(8,{maxByteLength:16});const all=new Uint8Array(b),tail=new Uint8Array(b,4),fix=new Uint8Array(b,2,4),w=new Uint16Array(b);
 for(let i=0;i<8;i++)all[i]=i+1;
 const show=()=>[b.byteLength,b.maxByteLength,b.resizable,'|',...all,'|',...(tail.length?tail:['-']),'|',fix.length,fix.byteOffset,fix.byteLength,fix[0],'|',w.length,w.byteLength];
 t(show);b.resize(16);t(show);b.resize(5);t(show);b.resize(3);t(()=>[all.length,tail.length,tail.byteOffset,fix.length,fix.byteLength,fix[0],w.length]);t(()=>[...tail]);t(()=>tail.fill(1));t(()=>fix.at(0));t(()=>fix.copyWithin(0,1));
 b.resize(9);t(show);t(()=>b.resize(17));t(()=>b.resize(-1));t(()=>b.resize());t(show);b.resize(8);
 t(()=>all.subarray(2).length);t(()=>all.map((x,i)=>{if(i==2)b.resize(4);return x}));b.resize(8);
 t(()=>all.fill(7,{valueOf(){b.resize(4);return 1}}));t(()=>all.copyWithin(0,{valueOf(){b.resize(2);return 1}}));b.resize(8);
 t(()=>fix.fill(7,{valueOf(){b.resize(4);return 1}}));b.resize(8);t(()=>all.with(6,{valueOf(){b.resize(7);return 1}}));t(()=>all.with(6,{valueOf(){b.resize(6);return 1}}));
 t(()=>{'use strict';Object.freeze(all)});t(()=>Object.seal(new Uint8Array(3)));t(()=>Object.isFrozen(new Uint8Array(0)));
}
function go(f){ try{ print(f()) }catch(e){print(e)} }
function mk(det){ const ab=new ArrayBuffer(2); const ta1=new Int8Array(ab,0,2); const rab=new ArrayBuffer(2,{maxByteLength:2}); const ta2=new Int8Array(rab,0,2); function ctor(){return ta2} ctor[Symbol.species]=ctor; ta1.constructor=ctor; return [ta1,rab,ta2] }
go(()=>{ var [a,r,t]=mk(); return a.map(_=>{r.resize(0);return 5})===t });
go(()=>{ var [a,r,t]=mk(); return a.map(_=>{r.transfer();return 5})===t });
go(()=>{ var [a,r,t]=mk(); return a.map(_=>{r.resize(1);return 5})===t });
go(()=>{ var [a,r,t]=mk(); return a.map((_,i)=>{if(i==1) r.resize(0);return 5})===t });
go(()=>{ const rab=new ArrayBuffer(1,{maxByteLength:2}); const ta=new Int8Array(rab,0,1); function ctor(){return ta} ctor[Symbol.species]=ctor; ta.constructor=ctor; return ta.map(_=>rab.resize(0)) });
go(()=>{ const rab=new ArrayBuffer(1,{maxByteLength:2}); const ta=new Int8Array(rab,0,1); return ta.map(_=>rab.resize(0)) });
go(()=>{ const rab=new ArrayBuffer(1,{maxByteLength:2}); const ta=new Int8Array(rab,0,1); return ta.map(_=>rab.transfer()) });
