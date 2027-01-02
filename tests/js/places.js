// Places that see all kinds of objects and names share a table of what they learned: o[name] = x, Object.assign, ...o.
function eq(a, b){ print(JSON.stringify(a)) }
// define does not ask setters, store does, in both orders, through the shared table
var log=[]; var proto={set x(v){log.push(v)}};
function mk(i){ var o=Object.create(proto); o['p'+i]=1; return o; }
for(var i=0;i<20;i++){ var o=mk(i%7); var r={...o, x:i}; Object.assign(o,{x:i}); var k='x'; o[k]=i; if(Object.prototype.hasOwnProperty.call(o,'x')) print('BAD own'); }
eq(log.length,40);
// class fields: define over a prototype with a setter, then store on the same map
class A { constructor(){ } } A.prototype.__proto__=proto;
class B extends A { x=5; } log=[]; for(i=0;i<5;i++){ var b=new B; eq(b.x,5); var a=new A; a.x=i; a['x']=i; } eq(log.length,10);
// not enumerable, stored and then defined
var n={}; Object.defineProperty(n,'q',{value:1,writable:true,configurable:true,enumerable:false});
for(i=0;i<3;i++){ n['q']=i; } eq(Object.keys(n),[]); 
// a setter of the target changes the source on the way
var src={a:1,b:2,c:3}; var t={set a(v){ delete src.b; src.c=9; src.d=4; }}; Object.assign(t,src); eq([t.b,t.c,t.d],[undefined,9,undefined]);
// symbols come last
var S=Symbol(), ord=[]; var so={}; so[S]=1; so.z=2; Object.assign({set z(v){ord.push('z')}, set [S](v){ord.push('S')}},so); eq(ord,['z','S']);
// frozen target throws
try{ Object.assign(Object.freeze({a:1}),{a:2}); print('BAD') }catch(e){ eq(e instanceof TypeError,true) }
try{ Object.assign(Object.freeze({}),{a:2}); print('BAD') }catch(e){ eq(e instanceof TypeError,true) }
// readonly in the prototype
var ro=Object.create(Object.freeze({a:1})); for(i=0;i<3;i++){ try{ Object.assign(ro,{a:2}); print('BAD') }catch(e){} eq({...ro,a:3}.a,3); ro['a']=5; eq(ro.a,1); }
// typed arrays
var u=new Uint8Array(4); for(i=0;i<6;i++) u[i]=250+i*3.7; eq(Array.from(u),[250,253,1,5]); var f=new Float64Array(2); f[0]='3.5'; f[1]={valueOf(){return 7}}; eq([f[0],f[1],u[9]],[3.5,7,undefined]);
var bi=new BigInt64Array(1); bi[0]=5n; eq(String(bi[0]),'5'); try{ bi[0]=5; print('BAD') }catch(e){ eq(e instanceof TypeError,true) }
// names put together
var big={}; for(i=0;i<50;i++) big['n'+i]=i; var sum=0; for(var r=0;r<3;r++) for(i=0;i<50;i++) sum+=big['n'+i]; eq(sum,3675); big['n1']=100; eq(big['n'+1],100); eq(big['1'+'2'],undefined); big[12]='e'; eq(big['1'+'2'],'e'); eq('abc'['len'+'gth'],3); eq('abc'['1'.slice(0)],'b');
// length that cannot be written
var ar=[1,2]; Object.defineProperty(ar,'length',{writable:false}); try{ ar.push(3); print('BAD') }catch(e){ eq(ar.length,2) } ar[2]=1; eq(ar.length,2); var ok=[1]; ok[1]=2; ok.push(3); eq(ok,[1,2,3]);
var fz=Object.freeze([1]); fz[1]=2; eq(fz,[1]);
// literals
function lit(x,y){ return {a:1,b:x,c:{d:y,e:2},['k'+x]:y,b2:x,set s(v){},a:y}; } for(i=0;i<4;i++) eq(lit(i,7), {a:7,b:i,c:{d:7,e:2},['k'+i]:7,b2:i});
function pr(x){ return {__proto__:proto,x:x}; } for(i=0;i<4;i++) eq(pr(i),{x:i});
// names that are numbers, and what lies behind the end
var li=[10,,30]; for(var k in li) eq(li[k]); eq(li['1']); eq([li[1], li[3], li[1e9], li[2**32], li[4294967294]]); eq('xyz'['2']); eq({7:'seven'}['7']);
Array.prototype[3]='p'; eq([li[3], li[1], li['3']]); delete Array.prototype[3]; eq(li[3]); Object.prototype[1]='o'; eq([li[1], li[5]]); delete Object.prototype[1]; eq(li[1]);
// symbols
var sy=Symbol('sy'); Array.prototype[sy]=1; for(i=0;i<3;i++) eq([li[sy], (5)[sy], [][Symbol.iterator]===Array.prototype.values]); Array.prototype[sy]=2; eq(li[sy]);
// what built-in functions ask for
eq([1].concat({length:1,0:'a'},[2])); var sp={length:1,0:'a',[Symbol.isConcatSpreadable]:true}; eq([1].concat(sp)); Array.prototype[Symbol.isConcatSpreadable]=false; eq([1].concat([2])); delete Array.prototype[Symbol.isConcatSpreadable]; eq([1].concat([2]));
class My extends Array {} ; var my=My.from([1,2,3]); eq(my.map(x=>x) instanceof My); eq([1].map(x=>x) instanceof My); var pl=[1,2]; pl.constructor={[Symbol.species]:My}; eq(pl.slice() instanceof My);
eq({a:[{b:1}],c:'d'}); Object.prototype.toJSON=function(){return 'J'}; eq({a:1}); delete Object.prototype.toJSON; eq({a:1}); eq({get a(){return 5}, 3:4, z:undefined});
// whether an object itself has it: the answer holds for all of its kind, until one of them gets or loses a name
function has(o, k){ return Object.prototype.hasOwnProperty.call(o, k) }
function kind(i){ var o={a:1}; if(i&1) o.b=2; return o; } for(i=0;i<4;i++) eq([has(kind(i),'a'), has(kind(i),'b'), has(kind(i),'toString')]);
var h=kind(1); eq(has(h,'b')); delete h.b; eq([has(h,'b'),has(kind(1),'b')]); h.b=1; eq(has(h,'b')); class Pr {} ; for(i=0;i<2;i++) eq(has(Pr.prototype,'m')); Pr.prototype.m=1; eq(has(Pr.prototype,'m'));
eq([has([1],'length'), has([1],'0'), has([1],'1'), has('abc','length'), has('abc',1), has(function(a){},'name'), has(5,'x')]); var la=[1]; eq([has(la,'x')]); la.x=1; eq([has(la,'x')]);
try { has(null,'x') } catch(e) { print(e.message) } try { has(null,{toString(){ throw 'first' }}) } catch(e) { print(e) }
