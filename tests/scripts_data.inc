{ Made by tools/scripts.py from tests/js and what V8 makes of it; do not edit. }
const
  kScripts: array[0..11] of TScriptCase = (
    (Name: 'array_errors';
      Source: 'for (let n of Object.getOwnPropertyNames(Array.prototype)) { if (n==''length''||n==''constructor'') conti' +
      'nue; try { Array.prototype[n].call(null, 1) } catch(e) { print(n, e.message) } }'#10'for (let n of [''map' +
      ''',''find'',''reduce'',''flatMap'',''findLast'',''sort'',''toSorted'',''filter'',''every'']) { try { [][n' +
      '](3) } catch(e) { print(n, e.message) } }'#10'for (let f of [()=>[].reduce((a,b)=>a), ()=>new Array(-1), ' +
      '()=>[].with(3,1), ()=>[].toSpliced.call({length:2**53-1},0,0,1), ()=>[].push.call({length:2**53-1},1), ()' +
      '=>[].unshift.call({length:2**53-1},1), ()=>[].splice.call({length:2**53-1},0,0,1), ()=>[].concat.call({le' +
      'ngth:2**53-1, [Symbol.isConcatSpreadable]:true},1), ()=>[].toReversed.call({length:2**33}), ()=>Array.fro' +
      'm(null), ()=>Array.from([],3), ()=>Array.from({[Symbol.iterator]:3}), ()=>[].slice.call({length:2**33}), ' +
      '()=>{class A extends Array{static get [Symbol.species](){return 3}}; new A().slice()}, ()=>[].flat.call({' +
      'length:3,0:3,constructor:3}),()=>{let a=[];a.constructor=3;a.map(x=>x)}, ()=>Array.fromAsync().catch(e=>0' +
      '), ()=>[].toLocaleString.call(undefined), ()=>[1].copyWithin.call(Object.freeze([1,2]),0,1),()=>Object.fr' +
      'eeze([1]).pop(),()=>Object.freeze([1]).push(1),()=>Object.freeze([1]).shift(),()=>Object.freeze([1]).unsh' +
      'ift(1),()=>Object.freeze([1]).splice(0),()=>Object.freeze([1]).fill(0),()=>Object.freeze([1,2]).reverse()' +
      ',()=>Object.freeze([2,1]).sort()])'#10' try { print(f()) } catch(e) { print(f, e.name, e.message) }'#10;
      Printed: 'at Cannot convert undefined or null to object'#10'concat Array.prototype.concat called on null or undefin' +
      'ed'#10'copyWithin Cannot convert undefined or null to object'#10'fill Cannot convert undefined or null to' +
      ' object'#10'find Array.prototype.find called on null or undefined'#10'findIndex Array.prototype.findIndex' +
      ' called on null or undefined'#10'findLast Array.prototype.findLast called on null or undefined'#10'findLa' +
      'stIndex Array.prototype.findLastIndex called on null or undefined'#10'lastIndexOf Cannot convert undefine' +
      'd or null to object'#10'pop Cannot convert undefined or null to object'#10'push Cannot convert undefined ' +
      'or null to object'#10'reverse Cannot convert undefined or null to object'#10'shift Cannot convert undefin' +
      'ed or null to object'#10'unshift Cannot convert undefined or null to object'#10'slice Cannot convert unde' +
      'fined or null to object'#10'sort The comparison function must be either a function or undefined: 1'#10'sp' +
      'lice Cannot convert undefined or null to object'#10'includes Cannot convert undefined or null to object'#10 +
      'indexOf Array.prototype.indexOf called on null or undefined'#10'join Cannot convert undefined or null to ' +
      'object'#10'keys Cannot convert undefined or null to object'#10'entries Cannot convert undefined or null t' +
      'o object'#10'values Cannot convert undefined or null to object'#10'forEach Array.prototype.forEach called' +
      ' on null or undefined'#10'filter Array.prototype.filter called on null or undefined'#10'flat Cannot conve' +
      'rt undefined or null to object'#10'flatMap Cannot convert undefined or null to object'#10'map Array.proto' +
      'type.map called on null or undefined'#10'every Array.prototype.every called on null or undefined'#10'some' +
      ' Array.prototype.some called on null or undefined'#10'reduce Array.prototype.reduce called on null or und' +
      'efined'#10'reduceRight Array.prototype.reduceRight called on null or undefined'#10'toReversed Cannot conv' +
      'ert undefined or null to object'#10'toSorted The comparison function must be either a function or undefin' +
      'ed: 1'#10'toSpliced Cannot convert undefined or null to object'#10'with Cannot convert undefined or null ' +
      'to object'#10'toLocaleString Cannot convert undefined or null to object'#10'toString Cannot convert undef' +
      'ined or null to object'#10'map number 3 is not a function'#10'find number 3 is not a function'#10'reduce ' +
      'number 3 is not a function'#10'flatMap number 3 is not a function'#10'findLast number 3 is not a function' +
      #10'sort The comparison function must be either a function or undefined: 3'#10'toSorted The comparison fun' +
      'ction must be either a function or undefined: 3'#10'filter number 3 is not a function'#10'every number 3 ' +
      'is not a function'#10'()=>[].reduce((a,b)=>a) TypeError Reduce of empty array with no initial value'#10'(' +
      ')=>new Array(-1) RangeError Invalid array length'#10'()=>[].with(3,1) RangeError Invalid index : 3'#10'()' +
      '=>[].toSpliced.call({length:2**53-1},0,0,1) TypeError Invalid array length'#10'()=>[].push.call({length:2' +
      '**53-1},1) TypeError Pushing 1 elements on an array-like of length 9007199254740991 is disallowed, as the' +
      ' total surpasses 2**53-1'#10'()=>[].unshift.call({length:2**53-1},1) TypeError Invalid array length'#10'(' +
      ')=>[].splice.call({length:2**53-1},0,0,1) TypeError Invalid array length'#10'1'#10'()=>[].toReversed.call' +
      '({length:2**33}) RangeError Invalid array length'#10'()=>Array.from(null) TypeError object null is not it' +
      'erable (cannot read property Symbol(Symbol.iterator))'#10'()=>Array.from([],3) TypeError number 3 is not ' +
      'a function'#10'()=>Array.from({[Symbol.iterator]:3}) TypeError %Array%.from requires that the property of' +
      ' the first argument, items[Symbol.iterator], when exists, be a function'#10'()=>[].slice.call({length:2**' +
      '33}) RangeError Invalid array length'#10'()=>{class A extends Array{static get [Symbol.species](){return ' +
      '3}}; new A().slice()} TypeError object.constructor[Symbol.species] is not a constructor'#10'3'#10'()=>{le' +
      't a=[];a.constructor=3;a.map(x=>x)} TypeError object.constructor[Symbol.species] is not a constructor'#10 +
      '[object Promise]'#10'()=>[].toLocaleString.call(undefined) TypeError Cannot convert undefined or null to ' +
      'object'#10'()=>[1].copyWithin.call(Object.freeze([1,2]),0,1) TypeError Cannot assign to read only propert' +
      'y ''0'' of object ''[object Array]'''#10'()=>Object.freeze([1]).pop() TypeError Cannot delete property ''' +
      '0'' of [object Array]'#10'()=>Object.freeze([1]).push(1) TypeError Cannot add property 1, object is not e' +
      'xtensible'#10'()=>Object.freeze([1]).shift() TypeError Cannot delete property ''0'' of [object Array]'#10 +
      '()=>Object.freeze([1]).unshift(1) TypeError Cannot add property 1, object is not extensible'#10'()=>Objec' +
      't.freeze([1]).splice(0) TypeError Cannot delete property ''0'' of [object Array]'#10'()=>Object.freeze([1' +
      ']).fill(0) TypeError Cannot assign to read only property ''0'' of object ''[object Array]'''#10'()=>Objec' +
      't.freeze([1,2]).reverse() TypeError Cannot assign to read only property ''0'' of object ''[object Array]''' +
      #10'()=>Object.freeze([2,1]).sort() TypeError Cannot assign to read only property ''0'' of object ''[objec' +
      't Array]'''#10),
    (Name: 'arrays';
      Source: 'let a=[5,3,1,,2]; print(a, a.length); a.sort(); print(a, 4 in a);'#10'print([1,2,3].map(x=>x*2), [1,[2,[3' +
      ',[4]]]].flat(Infinity), [3,1,2].toSorted((a,b)=>b-a));'#10'for (let x of [1,2,3]) print(x); print([...''a' +
      '''.constructor===undefined?[1]:[2], ...[4,5]]);'#10'let c=[]; c[5]=1; print(c); c.length=2; print(c.lengt' +
      'h, c); '#10'let q=[]; for (let i=0;i<100;i++) q.push((i*7919)%101); let n=0; q.sort((x,y)=>{n++; return x' +
      '-y}); print(q, n);'#10'print([1,2,3,4].splice(1,2), [1,2,3].concat(4,[5,[6]]), [1,2,3].reverse(), [1,2,3]' +
      '.fill(7,1), Array.from({length:3},(v,i)=>i*i), Array.of(7,8));'#10'print([1,2,3].shift(), [1,2].unshift(0' +
      '), [1,2,3,4,5].copyWithin(0,3), [1,2,3].indexOf(3), [1,NaN].includes(NaN));'#10'let r=[1]; r.push(r); pri' +
      'nt(r); print(Array(3).join(''-''), new Array(3).length); try { new Array(-1) } catch(e) { print(e) }'#10'p' +
      'rint([1,2,3,4].reduce((a,b)=>a+b), [1,2,3].reduceRight((a,b)=>a+''-''+b), Object.keys(Array.prototype).le' +
      'ngth, [3,2,1].toString());'#10'print(Reflect===undefined)'#10;
      Printed: '5,3,1,,2 5'#10'1,2,3,5, false'#10'2,4,6 1,2,3,4 3,2,1'#10'1'#10'2'#10'3'#10'2,4,5'#10',,,,,1'#10'2 ,'#10'0' +
      ',1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38' +
      ',39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,61,62,63,64,65,66,67,68,69,70,71,72,73,74' +
      ',75,76,77,78,79,80,81,82,83,84,85,86,87,88,89,90,91,92,93,94,95,96,97,98,99,100 530'#10'2,3 1,2,3,4,5,6 3' +
      ',2,1 1,7,7 0,1,4 7,8'#10'1 3 4,5,3,4,5 2 true'#10'1,'#10'-- 3'#10'RangeError: Invalid array length'#10'10' +
      ' 3-2-1 0 3,2,1'#10'false'#10),
    (Name: 'basics';
      Source: 'function fib(n) { return n < 2 ? n : fib(n-1) + fib(n-2); }'#10'print(fib(20));'#10'let o = {a: 1, b: {c:' +
      ' 2}, get x() { return this.a + 1; }};'#10'print(o.x, o.b.c, o["a"]);'#10'o.d = 5; for (var k in o) print(' +
      'k, o[k]);'#10'class A { #p = 3; constructor(x) { this.x = x; } get p() { return this.#p; } static s() { r' +
      'eturn "s"; } m() { return this.x; } }'#10'class B extends A { constructor() { super(7); } m() { return su' +
      'per.m() * 2; } }'#10'let b = new B(); print(b.m(), b.p, B.s(), b instanceof A);'#10'function* g() { try {' +
      ' let x = yield 1; print("got", x); yield* [2,3]; } finally { print("fin"); } }'#10'try { null.x } catch (' +
      'e) { print(e, e.stack); }'#10'try { undefinedVar } catch (e) { print(e); }'#10'var s = 0; for (let i = 0;' +
      ' i < 1e6; i++) s += i; print(s);'#10'print(typeof o, typeof print, typeof null, `t${1+1}`);'#10'print(((a' +
      ', ...r) => r.length)(1,2,3), (function(){return arguments.length})(1,2));'#10'var {a, ...rest} = o; print' +
      '(a, Object.keys(rest).length);'#10'label: for (;;) { for (;;) break label; }'#10'switch (3) { case 1: pri' +
      'nt(1); case 3: print("three"); default: print("d"); }'#10'print(eval("var ev = 4; ev * 2"), ev);'#10'prin' +
      't(new Function("a", "b", "return a*b")(6,7));'#10'print(Object.getOwnPropertyNames(Object.prototype).leng' +
      'th);'#10'print(1/3, 1e21, -0, 123456789012345680000, 0.1+0.2, 5 % 3, 2**10, 7 >>> 1, ~5, 10n**20n);'#10;
      Printed: '6765'#10'2 2 1'#10'a 1'#10'b [object Object]'#10'x 2'#10'd 5'#10'14 3 s true'#10'TypeError: Cannot read p' +
      'roperties of null (reading ''x'') TypeError: Cannot read properties of null (reading ''x'')'#10'    at ba' +
      'sics.js:10:12'#10'ReferenceError: undefinedVar is not defined'#10'499999500000'#10'object function object' +
      ' t2'#10'2 2'#10'1 3'#10'three'#10'd'#10'8 4'#10'42'#10'12'#10'0.3333333333333333 1e+21 0 1234567890123456' +
      '80000 0.30000000000000004 2 1024 3 -6 100000000000000000000'#10),
    (Name: 'collections';
      Source: 'const S=x=>JSON.stringify(x,(k,v)=>v instanceof Map?[''M'',...v]:v instanceof Set?[''S'',...v]:typeof v==' +
      '''bigint''?v+''n'':v===undefined?''U'':v);'#10'function t(...fs){for(let f of fs)try{print(String(f).slic' +
      'e(0,100),S(f()))}catch(e){print(String(f).slice(0,100),String(e))}}'#10't(()=>new Map([[1,2],[''a'',''b''' +
      '],[NaN,3],[-0,4],[0,5],[1.5,6],[10n,7],[10n,8],[2**31,9]]),()=>{let m=new Map([[1,2],[2,3],[3,4]]);let r=' +
      '[];for(let [k,v] of m){r.push(k);if(k==1){m.delete(1);m.delete(2);m.set(9,9);for(let i=20;i<40;i++)m.set(' +
      'i,i)}}return r},'#10'()=>{let m=new Map([[1,2],[2,3]]);let r=[];m.forEach((v,k,mm)=>{r.push([v,k,mm===m])' +
      ';if(k==1){m.clear();m.set(5,6)}});return r},'#10'()=>{let s=new Set([1,2,3,2,1]);return [s.size,s.has(2),' +
      's.delete(2),s.delete(2),s]},()=>new Set(''hello''),()=>Map(),()=>Set(),()=>new Map([1]),()=>new Map(5),()' +
      '=>new Map({}),()=>new Set(5),'#10'()=>Map.prototype.get.call(1),()=>Map.prototype.size,()=>new Map().forE' +
      'ach(3),()=>Map.groupBy([1,2,3,-0,0],x=>x%2),'#10'()=>new Set([1,2,3]).union(new Set([3,4])),()=>new Set([' +
      '1,2,3]).intersection(new Set([4,3,2])),()=>new Set([1,2,3,4]).intersection(new Set([4,3,2])),()=>new Set(' +
      '[1,2,3]).difference(new Map([[1,1]])),()=>new Set([1,2]).symmetricDifference(new Set([2,3])),'#10'()=>new' +
      ' Set([1,2]).isSubsetOf(new Set([1,2,3])),()=>new Set([1,2,3]).isSupersetOf(new Set([1,2])),()=>new Set([1' +
      ',2]).isDisjointFrom(new Set([3])),'#10'()=>new Set([1]).union([1]),()=>new Set([1]).union(1),()=>new Set(' +
      '[1]).union({size:1}),()=>new Set([1]).union({size:-1,has(){},keys(){}}),()=>new Set([1]).union({size:1,ha' +
      's(){},keys(){}}),()=>new Set([1]).union({size:1,has(){},keys(){return {next(){return {done:true}}}}}),'#10 +
      '()=>{let w=new WeakMap,k={};w.set(k,1);return [w.get(k),w.has(k),w.has({}),w.get(1),w.delete(k),w.has(k)]' +
      '},()=>new WeakMap([[1,2]]),()=>new WeakSet([1]),()=>new WeakMap().set(Symbol.for(''x''),1),()=>new WeakMa' +
      'p().set(Symbol(''x''),1).has(1),'#10'()=>new WeakRef({a:1}).deref(),()=>new WeakRef(1),()=>new Finalizati' +
      'onRegistry,()=>{let f=new FinalizationRegistry(()=>{});let o={};f.register(o,1,o);return [f.unregister(o)' +
      ',f.unregister(o)]},()=>new FinalizationRegistry(()=>{}).register(1),'#10'()=>new Map([[1,2]]).getOrInsert' +
      '(1,3),()=>new Map([[1,2]]).getOrInsert(2,3),()=>new Map().getOrInsertComputed(-0,k=>Object.is(k,0)),()=>n' +
      'ew Map().entries().__proto__.next.call({}),()=>String(new Map().entries()),'#10'()=>{let i=new Map([[1,2]' +
      ']).entries();return [i.next(),i.next(),i.next()]},()=>{class M extends Map{set(k,v){print(''set'',k);retu' +
      'rn super.set(k,v)}};return new M([[1,2]])},()=>{let w=Map.prototype.set;delete Map.prototype.set;try{new ' +
      'Map([[1,2]])}finally{Map.prototype.set=w}},'#10'()=>{let m=new Map;for(let i=0;i<100000;i++)m.set(i*3,i);' +
      'for(let i=0;i<100000;i+=2)m.delete(i*3);let s=0;for(let [k,v] of m)s+=v;return [m.size,s]},()=>{let m=new' +
      ' Map;for(let i=0;i<20000;i++)m.set(''k''+i,i);return m.get(''k777'')});'#10'for(let x of [Map,Map.prototy' +
      'pe,Set,Set.prototype,WeakMap,WeakMap.prototype,WeakSet,WeakSet.prototype,WeakRef,WeakRef.prototype,Finali' +
      'zationRegistry,FinalizationRegistry.prototype,new Map().entries().__proto__,new Set().entries().__proto__' +
      '])print(Reflect.ownKeys(x).map(String).join());'#10;
      Printed: '()=>new Map([[1,2],[''a'',''b''],[NaN,3],[-0,4],[0,5],[1.5,6],[10n,7],[10n,8],[2**31,9]]) ["M",[1,2],["a"' +
      ',"b"],[null,3],[0,5],[1.5,6],["10n",8],[2147483648,9]]'#10'()=>{let m=new Map([[1,2],[2,3],[3,4]]);let r=' +
      '[];for(let [k,v] of m){r.push(k);if(k==1){m.delete(1); [1,3,9,20,21,22,23,24,25,26,27,28,29,30,31,32,33,3' +
      '4,35,36,37,38,39]'#10'()=>{let m=new Map([[1,2],[2,3]]);let r=[];m.forEach((v,k,mm)=>{r.push([v,k,mm===m]' +
      ');if(k==1){m.clea [[2,1,true],[6,5,true]]'#10'()=>{let s=new Set([1,2,3,2,1]);return [s.size,s.has(2),s.d' +
      'elete(2),s.delete(2),s]} [3,true,true,false,["S",1,3]]'#10'()=>new Set(''hello'') ["S","h","e","l","o"]'#10 +
      '()=>Map() TypeError: Constructor Map requires ''new'''#10'()=>Set() TypeError: Constructor Set requires ''' +
      'new'''#10'()=>new Map([1]) TypeError: Iterator value 1 is not an entry object'#10'()=>new Map(5) TypeErro' +
      'r: number 5 is not iterable (cannot read property Symbol(Symbol.iterator))'#10'()=>new Map({}) TypeError:' +
      ' object is not iterable (cannot read property Symbol(Symbol.iterator))'#10'()=>new Set(5) TypeError: numb' +
      'er 5 is not iterable (cannot read property Symbol(Symbol.iterator))'#10'()=>Map.prototype.get.call(1) Typ' +
      'eError: Method Map.prototype.get called on incompatible receiver 1'#10'()=>Map.prototype.size TypeError: ' +
      'Method get Map.prototype.size called on incompatible receiver #<Map>'#10'()=>new Map().forEach(3) TypeErr' +
      'or: number 3 is not a function'#10'()=>Map.groupBy([1,2,3,-0,0],x=>x%2) ["M",[1,[1,3]],[0,[2,0,0]]]'#10'(' +
      ')=>new Set([1,2,3]).union(new Set([3,4])) ["S",1,2,3,4]'#10'()=>new Set([1,2,3]).intersection(new Set([4,' +
      '3,2])) ["S",2,3]'#10'()=>new Set([1,2,3,4]).intersection(new Set([4,3,2])) ["S",4,3,2]'#10'()=>new Set([1' +
      ',2,3]).difference(new Map([[1,1]])) ["S",2,3]'#10'()=>new Set([1,2]).symmetricDifference(new Set([2,3])) ' +
      '["S",1,3]'#10'()=>new Set([1,2]).isSubsetOf(new Set([1,2,3])) true'#10'()=>new Set([1,2,3]).isSupersetOf(' +
      'new Set([1,2])) true'#10'()=>new Set([1,2]).isDisjointFrom(new Set([3])) true'#10'()=>new Set([1]).union(' +
      '[1]) TypeError: The .size property is NaN'#10'()=>new Set([1]).union(1) TypeError: Set.prototype.union ar' +
      'gument must be an object'#10'()=>new Set([1]).union({size:1}) TypeError: string "has" is not a function'#10 +
      '()=>new Set([1]).union({size:-1,has(){},keys(){}}) RangeError: ''-1'' is an invalid size'#10'()=>new Set(' +
      '[1]).union({size:1,has(){},keys(){}}) TypeError: Result of the keys method is not an object'#10'()=>new S' +
      'et([1]).union({size:1,has(){},keys(){return {next(){return {done:true}}}}}) ["S",1]'#10'()=>{let w=new We' +
      'akMap,k={};w.set(k,1);return [w.get(k),w.has(k),w.has({}),w.get(1),w.delete(k),w.ha [1,true,false,"U",tru' +
      'e,false]'#10'()=>new WeakMap([[1,2]]) TypeError: Invalid value used as weak map key'#10'()=>new WeakSet([' +
      '1]) TypeError: Invalid value used in weak set'#10'()=>new WeakMap().set(Symbol.for(''x''),1) TypeError: I' +
      'nvalid value used as weak map key'#10'()=>new WeakMap().set(Symbol(''x''),1).has(1) false'#10'()=>new Wea' +
      'kRef({a:1}).deref() {"a":1}'#10'()=>new WeakRef(1) TypeError: WeakRef: invalid target'#10'()=>new Finaliz' +
      'ationRegistry TypeError: FinalizationRegistry: cleanup must be callable'#10'()=>{let f=new FinalizationRe' +
      'gistry(()=>{});let o={};f.register(o,1,o);return [f.unregister(o),f.unr [true,false]'#10'()=>new Finaliza' +
      'tionRegistry(()=>{}).register(1) TypeError: FinalizationRegistry.prototype.register: invalid target'#10'(' +
      ')=>new Map([[1,2]]).getOrInsert(1,3) 2'#10'()=>new Map([[1,2]]).getOrInsert(2,3) 3'#10'()=>new Map().getO' +
      'rInsertComputed(-0,k=>Object.is(k,0)) true'#10'()=>new Map().entries().__proto__.next.call({}) TypeError:' +
      ' Method Map Iterator.prototype.next called on incompatible receiver #<Object>'#10'()=>String(new Map().en' +
      'tries()) "[object Map Iterator]"'#10'()=>{let i=new Map([[1,2]]).entries();return [i.next(),i.next(),i.ne' +
      'xt()]} [{"value":[1,2],"done":false},{"value":"U","done":true},{"value":"U","done":true}]'#10'set 1'#10'(' +
      ')=>{class M extends Map{set(k,v){print(''set'',k);return super.set(k,v)}};return new M([[1,2]])} ["M",[1,' +
      '2]]'#10'()=>{let w=Map.prototype.set;delete Map.prototype.set;try{new Map([[1,2]])}finally{Map.prototype.' +
      'set TypeError: ''undefined'' returned for property ''set'' of object ''#<Map>'' is not a function'#10'()=' +
      '>{let m=new Map;for(let i=0;i<100000;i++)m.set(i*3,i);for(let i=0;i<100000;i+=2)m.delete(i*3);let [50000,' +
      '2500000000]'#10'()=>{let m=new Map;for(let i=0;i<20000;i++)m.set(''k''+i,i);return m.get(''k777'')} 777'#10 +
      'length,name,prototype,groupBy,Symbol(Symbol.species)'#10'constructor,get,has,delete,clear,entries,forEach' +
      ',keys,size,values,getOrInsert,getOrInsertComputed,set,Symbol(Symbol.toStringTag),Symbol(Symbol.iterator)'#10 +
      'length,name,prototype,Symbol(Symbol.species)'#10'constructor,has,add,delete,difference,clear,entries,forE' +
      'ach,intersection,isSubsetOf,isSupersetOf,isDisjointFrom,size,symmetricDifference,union,values,keys,Symbol' +
      '(Symbol.toStringTag),Symbol(Symbol.iterator)'#10'length,name,prototype'#10'constructor,delete,get,set,has' +
      ',getOrInsert,getOrInsertComputed,Symbol(Symbol.toStringTag)'#10'length,name,prototype'#10'constructor,del' +
      'ete,has,add,Symbol(Symbol.toStringTag)'#10'length,name,prototype'#10'constructor,deref,Symbol(Symbol.toSt' +
      'ringTag)'#10'length,name,prototype'#10'constructor,register,unregister,Symbol(Symbol.toStringTag)'#10'nex' +
      't,Symbol(Symbol.toStringTag)'#10'next,Symbol(Symbol.toStringTag)'#10),
    (Name: 'iterators';
      Source: 'function t(...fs){for(let f of fs)try{let r=f();print(String(f).slice(0,90),typeof r==''string''?r:JSON.s' +
      'tringify(r))}catch(e){print(String(f).slice(0,90),e)}}'#10'function* g(n=3){try{for(let i=0;i<n;i++){let ' +
      'x=yield i;if(x)print(''got'',x)}return ''end''}catch(e){print(''caught'',e);yield ''c''}finally{print(''f' +
      'inally'')}}'#10't(()=>[...g()],()=>{let i=g();return [i.next(),i.next(''a''),i.return(7),i.next()]},()=>{' +
      'let i=g();return [i.next(),i.throw(''x''),i.next(),i.next()]},'#10'()=>{let i=g();return [i.return(1),i.n' +
      'ext()]},()=>{let i=g();try{i.throw(1)}catch(e){print(e)};return i.next()},()=>{let i=(function*(){i.next(' +
      ')})();i.next()},'#10'()=>g.prototype.next.call({}),()=>{function*h(){let r=yield* g(2);print(r);yield* [7' +
      ',8]}return [...h()]},()=>{function*h(){yield* {[Symbol.iterator](){return {next(){return {done:false,valu' +
      'e:1}},return(v){print(''ret'',v);return {done:true,value:v}}}}}};let i=h();i.next();return i.return(5)},'#10 +
      '()=>g().map(x=>x*2).toArray(),()=>g(9).filter(x=>x%2).take(3).drop(1).toArray(),()=>g(3).flatMap(x=>[x,x]' +
      ').toArray(),()=>g(3).flatMap(x=>x).toArray(),'#10'()=>g(4).reduce((a,b)=>a+b),()=>g(0).reduce((a,b)=>a+b)' +
      ',()=>g(4).reduce((a,b)=>a+b,''s''),()=>g(3).some(x=>x==1),()=>g(3).every(x=>x<1),()=>g(3).find(x=>x==1),(' +
      ')=>g().forEach((x,i)=>print(x,i)),'#10'()=>g().map(),()=>g().take(-1),()=>g().take(NaN),()=>g().take(0).n' +
      'ext(),()=>g().map(x=>{throw ''m''}).next(),'#10'()=>Iterator.from(''abc'').toArray(),()=>Iterator.from({n' +
      'ext(){return {done:true}}}).toArray(),()=>Iterator.from(5),()=>Iterator(),()=>new Iterator,()=>new (class' +
      ' extends Iterator{}) instanceof Iterator,'#10'()=>Iterator.concat([1,2],g(2),''x'').toArray(),()=>Iterato' +
      'r.concat([1,2],new String(''ab'')).toArray(),()=>{let i=g().map(x=>x);i.next();return [i.return(),i.next(' +
      ')]},'#10'()=>{let i=Iterator.concat([1,2]);return [i.return(),i.next()]},()=>{Iterator.prototype.construc' +
      'tor=1},()=>{let o=Object.create(Iterator.prototype);o[Symbol.toStringTag]=''q'';return String(o)},'#10'()' +
      '=>Iterator.prototype[Symbol.toStringTag],()=>Reflect.ownKeys(Iterator.prototype).map(String),()=>Reflect.' +
      'ownKeys(Iterator),()=>Reflect.ownKeys(Object.getPrototypeOf(g.prototype)).map(String),'#10'()=>{let i=g()' +
      '.map(x=>x);return String(i)},()=>g()[Symbol.dispose](),()=>JSON.stringify(Object.getOwnPropertyDescriptor' +
      '(Iterator.prototype,''constructor'')),'#10'()=>{let [a,,b]=g(5);return [a,b]},()=>{for(let x of g(5)){if(' +
      'x==1)break}},()=>{let i;i=g().map(()=>i.next());i.next()},()=>{let i=g().take(3);return Object.getPrototy' +
      'peOf(i).next.call(1)});'#10;
      Printed: 'finally'#10'()=>[...g()] [0,1,2]'#10'got a'#10'finally'#10'()=>{let i=g();return [i.next(),i.next(''a''),' +
      'i.return(7),i.next()]} [{"value":0,"done":false},{"value":1,"done":false},{"value":7,"done":true},{"done"' +
      ':true}]'#10'caught x'#10'finally'#10'()=>{let i=g();return [i.next(),i.throw(''x''),i.next(),i.next()]} [' +
      '{"value":0,"done":false},{"value":"c","done":false},{"done":true},{"done":true}]'#10'()=>{let i=g();retur' +
      'n [i.return(1),i.next()]} [{"value":1,"done":true},{"done":true}]'#10'1'#10'()=>{let i=g();try{i.throw(1)' +
      '}catch(e){print(e)};return i.next()} {"done":true}'#10'()=>{let i=(function*(){i.next()})();i.next()} Typ' +
      'eError: Generator is already running'#10'()=>g.prototype.next.call({}) TypeError: Method [Generator].prot' +
      'otype.next called on incompatible receiver #<Object>'#10'finally'#10'end'#10'()=>{function*h(){let r=yiel' +
      'd* g(2);print(r);yield* [7,8]}return [...h()]} [0,1,7,8]'#10'ret 5'#10'()=>{function*h(){yield* {[Symbol.' +
      'iterator](){return {next(){return {done:false,value:1}}, {"value":5,"done":true}'#10'finally'#10'()=>g().' +
      'map(x=>x*2).toArray() [0,2,4]'#10'finally'#10'()=>g(9).filter(x=>x%2).take(3).drop(1).toArray() [3,5]'#10 +
      'finally'#10'()=>g(3).flatMap(x=>[x,x]).toArray() [0,0,1,1,2,2]'#10'finally'#10'()=>g(3).flatMap(x=>x).toA' +
      'rray() TypeError: Iterator.prototype.flatMap called on non-object'#10'finally'#10'()=>g(4).reduce((a,b)=>' +
      'a+b) 6'#10'finally'#10'()=>g(0).reduce((a,b)=>a+b) TypeError: Reduce of a done iterator with no initial v' +
      'alue'#10'finally'#10'()=>g(4).reduce((a,b)=>a+b,''s'') s0123'#10'finally'#10'()=>g(3).some(x=>x==1) true'#10 +
      'finally'#10'()=>g(3).every(x=>x<1) false'#10'finally'#10'()=>g(3).find(x=>x==1) 1'#10'0 0'#10'1 1'#10'2 2' +
      #10'finally'#10'()=>g().forEach((x,i)=>print(x,i)) undefined'#10'()=>g().map() TypeError: undefined is not' +
      ' a function'#10'()=>g().take(-1) RangeError: -1 must be positive'#10'()=>g().take(NaN) RangeError: NaN mu' +
      'st be positive'#10'()=>g().take(0).next() {"done":true}'#10'finally'#10'()=>g().map(x=>{throw ''m''}).nex' +
      't() m'#10'()=>Iterator.from(''abc'').toArray() ["a","b","c"]'#10'()=>Iterator.from({next(){return {done:t' +
      'rue}}}).toArray() []'#10'()=>Iterator.from(5) TypeError: Iterator.from called on non-object'#10'()=>Itera' +
      'tor() TypeError: Constructor Iterator requires ''new'''#10'()=>new Iterator TypeError: Abstract class Ite' +
      'rator not directly constructable'#10'()=>new (class extends Iterator{}) instanceof Iterator true'#10'()=>' +
      'Iterator.concat([1,2],g(2),''x'').toArray() TypeError: Iterator.concat called on non-object'#10'()=>Itera' +
      'tor.concat([1,2],new String(''ab'')).toArray() [1,2,"a","b"]'#10'finally'#10'()=>{let i=g().map(x=>x);i.n' +
      'ext();return [i.return(),i.next()]} [{"done":true},{"done":true}]'#10'()=>{let i=Iterator.concat([1,2]);r' +
      'eturn [i.return(),i.next()]} [{"done":true},{"done":true}]'#10'()=>{Iterator.prototype.constructor=1} Typ' +
      'eError: Cannot assign to read only property ''constructor'' of object ''[object Object]'''#10'()=>{let o=' +
      'Object.create(Iterator.prototype);o[Symbol.toStringTag]=''q'';return String(o)} [object q]'#10'()=>Iterat' +
      'or.prototype[Symbol.toStringTag] Iterator'#10'()=>Reflect.ownKeys(Iterator.prototype).map(String) ["const' +
      'ructor","reduce","toArray","forEach","some","every","find","map","filter","take","drop","flatMap","Symbol' +
      '(Symbol.iterator)","Symbol(Symbol.toStringTag)","Symbol(Symbol.dispose)"]'#10'()=>Reflect.ownKeys(Iterato' +
      'r) ["length","name","prototype","from","concat"]'#10'()=>Reflect.ownKeys(Object.getPrototypeOf(g.prototyp' +
      'e)).map(String) ["constructor","next","return","throw","Symbol(Symbol.toStringTag)"]'#10'()=>{let i=g().m' +
      'ap(x=>x);return String(i)} [object Iterator Helper]'#10'()=>g()[Symbol.dispose]() undefined'#10'()=>JSON.' +
      'stringify(Object.getOwnPropertyDescriptor(Iterator.prototype,''constructor'')) {"enumerable":false,"confi' +
      'gurable":true}'#10'finally'#10'()=>{let [a,,b]=g(5);return [a,b]} [0,2]'#10'finally'#10'()=>{for(let x of' +
      ' g(5)){if(x==1)break}} undefined'#10'finally'#10'()=>{let i;i=g().map(()=>i.next());i.next()} TypeError: ' +
      'Generator is already running'#10'()=>{let i=g().take(3);return Object.getPrototypeOf(i).next.call(1)} Typ' +
      'eError: Method Iterator Helper.prototype.next called on incompatible receiver 1'#10),
    (Name: 'json';
      Source: 'function t(f){try{let r=f();print(String(f).slice(0,70),typeof r==''string''?r:JSON.stringify(r))}catch(e' +
      '){print(String(f).slice(0,70),e)}}'#10'for(let s of ['''',''{'',''['',''[1'',''[1,'',''{"a"'',''{"a":'',''' +
      '{"a":1'',''{"a":1,'',''{a:1}'',''tru'',''trux'',''nul'',''01'',''-'',''-x'',''1.'',''1.x'',''1e'',''1e+''' +
      ',''"abc'',''"\\x"'',''"\\u12g4"'',''"\n"'',''undefined'',''NaN'',''[object Object]'',''hello world this i' +
      's long text'',''[1,2,3,4,5,6,7,8,9,10,x,11,12,13,14,15,16]'',''[1,2,3,4,5,6,7,8,9,10,11,12,13x'',''1 2'',' +
      '''{"a":1 "b"}'',''[1 2]'',''\n\n  x'',''"a" "b"'','' "\\'',''[1,"a" "b"]'',''\u1234''])'#10' t(()=>JSON.p' +
      'arse(s));'#10't(()=>JSON.parse('' {"a":[1,2.5,-0,1e3,true,false,null,"x\\u0041\\n"],"__proto__":3,"2":1,"' +
      '1":2,"a":[7]} ''));'#10't(()=>Object.is(JSON.parse(''-0''),-0));'#10't(()=>JSON.parse(''[1,2,{"a":3.0,"b"' +
      ':[]}]'',function(k,v,c){print(k,JSON.stringify(this),JSON.stringify(c));return v}));'#10't(()=>JSON.parse' +
      '(''[1,2,3]'',function(k,v,c){if(k==1)return undefined; if(k==0)this[2]=9;print(k,JSON.stringify(c));retur' +
      'n v}));'#10'let o={a:1,b:''x"\\\n\u0001\ud800'',c:[1,,undefined,()=>1,Symbol()],d:undefined,e:0,f:new Num' +
      'ber(3),g:new String(''s''),h:new Boolean(false),i:NaN,j:-0,k:{},l:[]};'#10't(()=>JSON.stringify(o));'#10't' +
      '(()=>JSON.stringify(o,null,2));'#10't(()=>JSON.stringify(o,null,''--------------''));'#10't(()=>JSON.stri' +
      'ngify(o,[''a'',''c'',''a'',1,new String(''g'')],1));'#10't(()=>JSON.stringify(o,function(k,v){print(k,thi' +
      's===o);return typeof v==''number''?v+1:v}));'#10't(()=>JSON.stringify({toJSON(k){return [k]}}));'#10't(()' +
      '=>JSON.stringify({x:{toJSON(k){return [k]}},y:1n}));'#10't(()=>JSON.stringify(Symbol()));'#10't(()=>JSON.' +
      'stringify());'#10't(()=>JSON.stringify(new Proxy([1,2],{})));'#10't(()=>JSON.stringify(new Proxy({a:1},{}' +
      ')));'#10'class Foo{};'#10't(()=>{let x={};x.x=x;JSON.stringify(x)});'#10't(()=>{let x=new Foo;x.y=[1,{z:x' +
      '}];JSON.stringify(x)});'#10't(()=>{let x=new Foo;x.y=[1,{z:{q:{r:x}}}];JSON.stringify([x])});'#10't(()=>J' +
      'SON.rawJSON(''"a"''));t(()=>JSON.stringify({a:JSON.rawJSON(''123456789012345678901234567890'')}));'#10'fo' +
      'r(let s of ['''',''{}'','' 1'',''1 '',''tru'',''[]'',''1x''])t(()=>JSON.rawJSON(s));'#10't(()=>Object.isF' +
      'rozen(JSON.rawJSON(''1'')));t(()=>JSON.isRawJSON(JSON.rawJSON(''1'')));'#10'print(Object.getOwnPropertyNa' +
      'mes(JSON),JSON[Symbol.toStringTag]);'#10;
      Printed: '()=>JSON.parse(s) SyntaxError: Unexpected end of JSON input'#10'()=>JSON.parse(s) SyntaxError: Expected p' +
      'roperty name or ''}'' in JSON at position 1 (line 1 column 2)'#10'()=>JSON.parse(s) SyntaxError: Unexpect' +
      'ed end of JSON input'#10'()=>JSON.parse(s) SyntaxError: Expected '','' or '']'' after array element in JS' +
      'ON at position 2 (line 1 column 3)'#10'()=>JSON.parse(s) SyntaxError: Unexpected end of JSON input'#10'()' +
      '=>JSON.parse(s) SyntaxError: Expected '':'' after property name in JSON at position 4 (line 1 column 5)'#10 +
      '()=>JSON.parse(s) SyntaxError: Unexpected end of JSON input'#10'()=>JSON.parse(s) SyntaxError: Expected ''' +
      ','' or ''}'' after property value in JSON at position 6 (line 1 column 7)'#10'()=>JSON.parse(s) SyntaxErr' +
      'or: Expected double-quoted property name in JSON at position 7 (line 1 column 8)'#10'()=>JSON.parse(s) Sy' +
      'ntaxError: Expected property name or ''}'' in JSON at position 1 (line 1 column 2)'#10'()=>JSON.parse(s) ' +
      'SyntaxError: Unexpected end of JSON input'#10'()=>JSON.parse(s) SyntaxError: Unexpected token ''x'', "tru' +
      'x" is not valid JSON'#10'()=>JSON.parse(s) SyntaxError: Unexpected end of JSON input'#10'()=>JSON.parse(s' +
      ') SyntaxError: Unexpected number in JSON at position 1 (line 1 column 2)'#10'()=>JSON.parse(s) SyntaxErro' +
      'r: No number after minus sign in JSON at position 1 (line 1 column 2)'#10'()=>JSON.parse(s) SyntaxError: ' +
      'No number after minus sign in JSON at position 1 (line 1 column 2)'#10'()=>JSON.parse(s) SyntaxError: Unt' +
      'erminated fractional number in JSON at position 2 (line 1 column 3)'#10'()=>JSON.parse(s) SyntaxError: Un' +
      'terminated fractional number in JSON at position 2 (line 1 column 3)'#10'()=>JSON.parse(s) SyntaxError: E' +
      'xponent part is missing a number in JSON at position 2 (line 1 column 3)'#10'()=>JSON.parse(s) SyntaxErro' +
      'r: Exponent part is missing a number in JSON at position 3 (line 1 column 4)'#10'()=>JSON.parse(s) Syntax' +
      'Error: Unterminated string in JSON at position 4 (line 1 column 5)'#10'()=>JSON.parse(s) SyntaxError: Bad' +
      ' escaped character in JSON at position 2 (line 1 column 3)'#10'()=>JSON.parse(s) SyntaxError: Bad Unicode' +
      ' escape in JSON at position 5 (line 1 column 6)'#10'()=>JSON.parse(s) SyntaxError: Bad control character ' +
      'in string literal in JSON at position 1 (line 1 column 2)'#10'()=>JSON.parse(s) SyntaxError: "undefined" ' +
      'is not valid JSON'#10'()=>JSON.parse(s) SyntaxError: "NaN" is not valid JSON'#10'()=>JSON.parse(s) Syntax' +
      'Error: "[object Object]" is not valid JSON'#10'()=>JSON.parse(s) SyntaxError: Unexpected token ''h'', "he' +
      'llo worl"... is not valid JSON'#10'()=>JSON.parse(s) SyntaxError: Unexpected token ''x'', ...",7,8,9,10,x' +
      ',11,12,13"... is not valid JSON'#10'()=>JSON.parse(s) SyntaxError: Expected '','' or '']'' after array el' +
      'ement in JSON at position 30 (line 1 column 31)'#10'()=>JSON.parse(s) SyntaxError: Unexpected non-whitesp' +
      'ace character after JSON at position 2 (line 1 column 3)'#10'()=>JSON.parse(s) SyntaxError: Expected '',''' +
      ' or ''}'' after property value in JSON at position 7 (line 1 column 8)'#10'()=>JSON.parse(s) SyntaxError:' +
      ' Expected '','' or '']'' after array element in JSON at position 3 (line 1 column 4)'#10'()=>JSON.parse(s' +
      ') SyntaxError: Unexpected token ''x'', "'#10#10'  x" is not valid JSON'#10'()=>JSON.parse(s) SyntaxError:' +
      ' Unexpected non-whitespace character after JSON at position 4 (line 1 column 5)'#10'()=>JSON.parse(s) Syn' +
      'taxError: Unexpected end of JSON input'#10'()=>JSON.parse(s) SyntaxError: Expected '','' or '']'' after a' +
      'rray element in JSON at position 7 (line 1 column 8)'#10'()=>JSON.parse(s) SyntaxError: Unexpected token ' +
      ''''#225#136#180''', "'#225#136#180'" is not valid JSON'#10'()=>JSON.parse('' {"a":[1,2.5,-0,1e3,true,fals' +
      'e,null,"x\\u0041\\n"],"__ {"1":2,"2":1,"a":[7],"__proto__":3}'#10'()=>Object.is(JSON.parse(''-0''),-0) tr' +
      'ue'#10'0 [1,2,{"a":3,"b":[]}] {"source":"1"}'#10'1 [1,2,{"a":3,"b":[]}] {"source":"2"}'#10'a {"a":3,"b":[' +
      ']} {"source":"3.0"}'#10'b {"a":3,"b":[]} {}'#10'2 [1,2,{"a":3,"b":[]}] {}'#10' {"":[1,2,{"a":3,"b":[]}]} ' +
      '{}'#10'()=>JSON.parse(''[1,2,{"a":3.0,"b":[]}]'',function(k,v,c){print(k,JSON.s [1,2,{"a":3,"b":[]}]'#10'0' +
      ' {"source":"1"}'#10'2 {}'#10' {}'#10'()=>JSON.parse(''[1,2,3]'',function(k,v,c){if(k==1)return undefined;' +
      ' if( [1,null,9]'#10'()=>JSON.stringify(o) {"a":1,"b":"x\"\\\n\u0001\ud800","c":[1,null,null,null,null],"e' +
      '":0,"f":3,"g":"s","h":false,"i":null,"j":0,"k":{},"l":[]}'#10'()=>JSON.stringify(o,null,2) {'#10'  "a": 1' +
      ','#10'  "b": "x\"\\\n\u0001\ud800",'#10'  "c": ['#10'    1,'#10'    null,'#10'    null,'#10'    null,'#10 +
      '    null'#10'  ],'#10'  "e": 0,'#10'  "f": 3,'#10'  "g": "s",'#10'  "h": false,'#10'  "i": null,'#10'  "j' +
      '": 0,'#10'  "k": {},'#10'  "l": []'#10'}'#10'()=>JSON.stringify(o,null,''--------------'') {'#10'--------' +
      '--"a": 1,'#10'----------"b": "x\"\\\n\u0001\ud800",'#10'----------"c": ['#10'--------------------1,'#10'-' +
      '-------------------null,'#10'--------------------null,'#10'--------------------null,'#10'----------------' +
      '----null'#10'----------],'#10'----------"e": 0,'#10'----------"f": 3,'#10'----------"g": "s",'#10'-------' +
      '---"h": false,'#10'----------"i": null,'#10'----------"j": 0,'#10'----------"k": {},'#10'----------"l": [' +
      ']'#10'}'#10'()=>JSON.stringify(o,[''a'',''c'',''a'',1,new String(''g'')],1) {'#10' "a": 1,'#10' "c": ['#10 +
      '  1,'#10'  null,'#10'  null,'#10'  null,'#10'  null'#10' ],'#10' "g": "s"'#10'}'#10' false'#10'a true'#10 +
      'b true'#10'c true'#10'0 false'#10'1 false'#10'2 false'#10'3 false'#10'4 false'#10'd true'#10'e true'#10'f' +
      ' true'#10'g true'#10'h true'#10'i true'#10'j true'#10'k true'#10'l true'#10'()=>JSON.stringify(o,function' +
      '(k,v){print(k,this===o);return typeof v== {"a":2,"b":"x\"\\\n\u0001\ud800","c":[2,null,null,null,null],"e' +
      '":1,"f":3,"g":"s","h":false,"i":null,"j":1,"k":{},"l":[]}'#10'()=>JSON.stringify({toJSON(k){return [k]}})' +
      ' [""]'#10'()=>JSON.stringify({x:{toJSON(k){return [k]}},y:1n}) TypeError: Do not know how to serialize a ' +
      'BigInt'#10'()=>JSON.stringify(Symbol()) undefined'#10'()=>JSON.stringify() undefined'#10'()=>JSON.stringi' +
      'fy(new Proxy([1,2],{})) [1,2]'#10'()=>JSON.stringify(new Proxy({a:1},{})) {"a":1}'#10'()=>{let x={};x.x=x' +
      ';JSON.stringify(x)} TypeError: Converting circular structure to JSON'#10'    --> starting at object with ' +
      'constructor ''Object'''#10'    --- property ''x'' closes the circle'#10'()=>{let x=new Foo;x.y=[1,{z:x}];' +
      'JSON.stringify(x)} TypeError: Converting circular structure to JSON'#10'    --> starting at object with c' +
      'onstructor ''Foo'''#10'    |     property ''y'' -> object with constructor ''Array'''#10'    |     index ' +
      '1 -> object with constructor ''Object'''#10'    --- property ''z'' closes the circle'#10'()=>{let x=new F' +
      'oo;x.y=[1,{z:{q:{r:x}}}];JSON.stringify([x])} TypeError: Converting circular structure to JSON'#10'    --' +
      '> starting at object with constructor ''Foo'''#10'    |     property ''y'' -> object with constructor ''A' +
      'rray'''#10'    |     index 1 -> object with constructor ''Object'''#10'    |     ...'#10'    |     proper' +
      'ty ''q'' -> object with constructor ''Object'''#10'    --- property ''r'' closes the circle'#10'()=>JSON.' +
      'rawJSON(''"a"'') "a"'#10'()=>JSON.stringify({a:JSON.rawJSON(''123456789012345678901234567890'')}) {"a":12' +
      '3456789012345678901234567890}'#10'()=>JSON.rawJSON(s) SyntaxError: Invalid value for JSON.rawJSON'#10'()=' +
      '>JSON.rawJSON(s) SyntaxError: Unexpected token ''{'', "{}" is not valid JSON'#10'()=>JSON.rawJSON(s) Synt' +
      'axError: Unexpected token '' '', " 1" is not valid JSON'#10'()=>JSON.rawJSON(s) SyntaxError: Invalid valu' +
      'e for JSON.rawJSON'#10'()=>JSON.rawJSON(s) SyntaxError: Unexpected end of JSON input'#10'()=>JSON.rawJSON' +
      '(s) SyntaxError: Unexpected token ''['', "[]" is not valid JSON'#10'()=>JSON.rawJSON(s) SyntaxError: Inva' +
      'lid value for JSON.rawJSON'#10'()=>Object.isFrozen(JSON.rawJSON(''1'')) true'#10'()=>JSON.isRawJSON(JSON.' +
      'rawJSON(''1'')) true'#10'parse,stringify,rawJSON,isRawJSON JSON'#10),
    (Name: 'number_texts';
      Source: '// numbers read from strings, and what is no number'#10'for (let s of [''3.0'',''1-5'',''1.5'',''.5'',''5' +
      '.'',''.'',''-.5'',''+.5'',''1e3'',''1e'',''1e+'',''1e-3'',''1.e2'',''.e2'',''00012'',''1,2'',''1/2'',''1:' +
      '2'',''1;'',''0x1F'',''0X1f'',''0xg'',''0x'',''0b101'',''0b2'',''0o17'',''0o8'',''-0x1'',''Infinity'',''-I' +
      'nfinity'',''+Infinity'',''infinity'',''Infinit'',''InfinityX'','' 12 '',''\n12\t'',''\u00a012\ufeff'',''1' +
      ' 2'',''1_000'',''123456789'',''4294967295'',''4294967296'',''-0'',''1e400'',''1e-400'',''0.1'',''12345678' +
      '9012345678901234567890'',''0.000001'',''0.0000001'',''1e21'',''12n'',''--1'',''+-1'','''',''  '',''1e5.5''' +
      ',''9007199254740993'',''2.2250738585072014e-308'',''5e-324'',''2e-324'',''1.7976931348623159e308'',''0.''' +
      '+''0''.repeat(400)+''1'',''9''.repeat(400)])'#10'  print(JSON.stringify(s.slice(0,40)), Number(s), parseF' +
      'loat(s), parseInt(s), Object.is(Number(s),-0), +s==s, isNaN(s), s|0, s>>>0, [10,20][s]);'#10'for (let [s,' +
      'r] of [[''101'',2],[''zz'',36],[''zz'',35],[''12'',1],[''12'',37],[''0x1f'',16],[''0x1f'',0],[''0x1f'',10' +
      '],[''-0x1f'',16],[''z'',10],[''777'',8],[''789'',8],[''1e3'',10],[''9007199254740993'',10],[''10000000000' +
      '0000000000000000000001'',2],[''  -42abc'',10],[''123456789012345678901234567890'',36]]) print(s, r, parse' +
      'Int(s,r));'#10;
      Printed: '"3.0" 3 3 3 false true false 3 3 undefined'#10'"1-5" NaN 1 1 false false true 0 0 undefined'#10'"1.5" 1.5' +
      ' 1.5 1 false true false 1 1 undefined'#10'".5" 0.5 0.5 NaN false true false 0 0 undefined'#10'"5." 5 5 5 ' +
      'false true false 5 5 undefined'#10'"." NaN NaN NaN false false true 0 0 undefined'#10'"-.5" -0.5 -0.5 NaN' +
      ' false true false 0 0 undefined'#10'"+.5" 0.5 0.5 NaN false true false 0 0 undefined'#10'"1e3" 1000 1000 ' +
      '1 false true false 1000 1000 undefined'#10'"1e" NaN 1 1 false false true 0 0 undefined'#10'"1e+" NaN 1 1 ' +
      'false false true 0 0 undefined'#10'"1e-3" 0.001 0.001 1 false true false 0 0 undefined'#10'"1.e2" 100 100' +
      ' 1 false true false 100 100 undefined'#10'".e2" NaN NaN NaN false false true 0 0 undefined'#10'"00012" 12' +
      ' 12 12 false true false 12 12 undefined'#10'"1,2" NaN 1 1 false false true 0 0 undefined'#10'"1/2" NaN 1 ' +
      '1 false false true 0 0 undefined'#10'"1:2" NaN 1 1 false false true 0 0 undefined'#10'"1;" NaN 1 1 false ' +
      'false true 0 0 undefined'#10'"0x1F" 31 0 31 false true false 31 31 undefined'#10'"0X1f" 31 0 31 false tru' +
      'e false 31 31 undefined'#10'"0xg" NaN 0 NaN false false true 0 0 undefined'#10'"0x" NaN 0 NaN false false' +
      ' true 0 0 undefined'#10'"0b101" 5 0 0 false true false 5 5 undefined'#10'"0b2" NaN 0 0 false false true 0' +
      ' 0 undefined'#10'"0o17" 15 0 0 false true false 15 15 undefined'#10'"0o8" NaN 0 0 false false true 0 0 un' +
      'defined'#10'"-0x1" NaN 0 -1 false false true 0 0 undefined'#10'"Infinity" Infinity Infinity NaN false tru' +
      'e false 0 0 undefined'#10'"-Infinity" -Infinity -Infinity NaN false true false 0 0 undefined'#10'"+Infini' +
      'ty" Infinity Infinity NaN false true false 0 0 undefined'#10'"infinity" NaN NaN NaN false false true 0 0 ' +
      'undefined'#10'"Infinit" NaN NaN NaN false false true 0 0 undefined'#10'"InfinityX" NaN Infinity NaN false' +
      ' false true 0 0 undefined'#10'" 12 " 12 12 12 false true false 12 12 undefined'#10'"\n12\t" 12 12 12 fals' +
      'e true false 12 12 undefined'#10'"'#194#160'12'#239#187#191'" 12 12 12 false true false 12 12 undefined'#10 +
      '"1 2" NaN 1 1 false false true 0 0 undefined'#10'"1_000" NaN 1 1 false false true 0 0 undefined'#10'"1234' +
      '56789" 123456789 123456789 123456789 false true false 123456789 123456789 undefined'#10'"4294967295" 4294' +
      '967295 4294967295 4294967295 false true false -1 4294967295 undefined'#10'"4294967296" 4294967296 4294967' +
      '296 4294967296 false true false 0 0 undefined'#10'"-0" 0 0 0 true true false 0 0 undefined'#10'"1e400" In' +
      'finity Infinity 1 false true false 0 0 undefined'#10'"1e-400" 0 0 1 false true false 0 0 undefined'#10'"0' +
      '.1" 0.1 0.1 0 false true false 0 0 undefined'#10'"123456789012345678901234567890" 1.2345678901234568e+29 ' +
      '1.2345678901234568e+29 1.2345678901234568e+29 false true false 0 0 undefined'#10'"0.000001" 0.000001 0.00' +
      '0001 0 false true false 0 0 undefined'#10'"0.0000001" 1e-7 1e-7 0 false true false 0 0 undefined'#10'"1e2' +
      '1" 1e+21 1e+21 1 false true false -559939584 3735027712 undefined'#10'"12n" NaN 12 12 false false true 0 ' +
      '0 undefined'#10'"--1" NaN NaN NaN false false true 0 0 undefined'#10'"+-1" NaN NaN NaN false false true 0' +
      ' 0 undefined'#10'"" 0 NaN NaN false true false 0 0 undefined'#10'"  " 0 NaN NaN false true false 0 0 unde' +
      'fined'#10'"1e5.5" NaN 100000 1 false false true 0 0 undefined'#10'"9007199254740993" 9007199254740992 900' +
      '7199254740992 9007199254740992 false true false 0 0 undefined'#10'"2.2250738585072014e-308" 2.22507385850' +
      '72014e-308 2.2250738585072014e-308 2 false true false 0 0 undefined'#10'"5e-324" 5e-324 5e-324 5 false tr' +
      'ue false 0 0 undefined'#10'"2e-324" 0 0 2 false true false 0 0 undefined'#10'"1.7976931348623159e308" Inf' +
      'inity Infinity 1 false true false 0 0 undefined'#10'"0.00000000000000000000000000000000000000" 0 0 0 fals' +
      'e true false 0 0 undefined'#10'"9999999999999999999999999999999999999999" Infinity Infinity Infinity fals' +
      'e true false 0 0 undefined'#10'101 2 5'#10'zz 36 1295'#10'zz 35 NaN'#10'12 1 NaN'#10'12 37 NaN'#10'0x1f 1' +
      '6 31'#10'0x1f 0 31'#10'0x1f 10 0'#10'-0x1f 16 -31'#10'z 10 NaN'#10'777 8 511'#10'789 8 7'#10'1e3 10 1'#10 +
      '9007199254740993 10 9007199254740992'#10'100000000000000000000000000000001 2 4294967297'#10'  -42abc 10 -' +
      '42'#10'123456789012345678901234567890 36 1.4362876794323633e+45'#10),
    (Name: 'numbers';
      Source: 'function t(...fs){ for (const f of fs) try { print(f, ''='', String(f())) } catch(e) { print(f, e.name, e' +
      '.message) } }'#10't(()=>(1).toString(1),()=>(1).toFixed(101),()=>(1).toFixed(-1),()=>(1).toExponential(10' +
      '1),()=>(1).toPrecision(0),()=>Number.prototype.toString.call(''a''),()=>Number.prototype.valueOf.call(''a' +
      '''),()=>Number.prototype.toFixed.call(''a''),()=>Number.prototype.toExponential.call(3n),()=>Number.proto' +
      'type.toPrecision.call({}),()=>Number.prototype.toLocaleString.call(''''),()=>Boolean.prototype.toString.c' +
      'all(1),()=>Boolean.prototype.valueOf.call(1),'#10'()=>Symbol.prototype.toString.call(1),()=>Symbol.protot' +
      'ype.valueOf.call(1),()=>new Symbol,()=>Symbol.keyFor(3),()=>Object.getOwnPropertyDescriptor(Symbol.protot' +
      'ype,''description'').get.call(1),()=>Symbol.prototype[Symbol.toPrimitive].call(1),'#10'()=>BigInt(1.5),()' +
      '=>new BigInt(1),()=>BigInt(''x''),()=>BigInt(undefined),()=>BigInt.asIntN(-1,1n),()=>BigInt.asUintN(2**53' +
      ',1n),()=>BigInt.asUintN(200,-1n),()=>BigInt.prototype.toString.call(1),()=>BigInt.prototype.valueOf.call(' +
      '1),()=>(1n).toString(99),()=>BigInt.asUintN(2**53-1,-1n),()=>BigInt.prototype.toLocaleString.call(1),'#10 +
      '()=>decodeURI(''%''),()=>encodeURI(''\ud800''),()=>encodeURIComponent('''#195#169#240#159#152#128';/?''),' +
      '()=>decodeURIComponent(''%F0%9F%98%80%2f''),()=>decodeURI(''%2f%41''),()=>decodeURI(''%ff''),()=>escape(''' +
      #195#169#240#159#152#128' +@*_-./''),()=>unescape(''%u0041%41%zz''),()=>isNaN(1n),'#10'()=>Reflect.apply(1' +
      '),()=>Reflect.construct(1),()=>Reflect.construct(function(){},1),()=>Reflect.construct(function(){},[],1)' +
      ',()=>Reflect.get(1),()=>Reflect.defineProperty(1),()=>Reflect.deleteProperty(1),()=>Reflect.has(1),()=>Re' +
      'flect.set(1),()=>Reflect.ownKeys(1),()=>Reflect.isExtensible(1),()=>Reflect.preventExtensions(1),()=>Refl' +
      'ect.getPrototypeOf(1),()=>Reflect.setPrototypeOf(1),()=>Reflect.setPrototypeOf({},1),()=>Reflect.getOwnPr' +
      'opertyDescriptor(1),'#10'()=>Proxy({},{}),()=>new Proxy(1,{}),()=>new Proxy({},1),()=>Proxy.revocable(1,1' +
      '),()=>Object.keys(Proxy.revocable({},{})),()=>new Proxy({},{get:1}).x,()=>{let r=Proxy.revocable({},{});r' +
      '.revoke();r.proxy.x},()=>Proxy.length+Proxy.name+typeof Proxy.prototype,'#10'()=>Math.max(1,''a''),()=>Ma' +
      'th.max(),()=>Math.hypot(3,4,NaN,Infinity),()=>Math.sumPrecise(3),()=>Math.sumPrecise([1,''a'']),()=>Math.' +
      'sumPrecise([1e308,1e308,-1e308,0.1,0.2]),()=>1/Math.sumPrecise([]),()=>Math.f16round(1.1),()=>Math.fround' +
      '(1.1),()=>Math.clz32(0),()=>Math.imul(2**31,3),()=>Math.round(-0.5)+'' ''+Math.round(0.49999999999999994)' +
      '+Math.round(2.5)+Math.round(-2.5),()=>Math.sin(1)+'' ''+Math.cos(1)+'' ''+Math.tan(1)+'' ''+Math.exp(1)+''' +
      ' ''+Math.log(10)+'' ''+Math.cbrt(27)+'' ''+Math.expm1(1e-5)+'' ''+Math.sinh(1)+'' ''+Math.atan2(1,2)+'' ''' +
      '+Math.log10(1000)+'' ''+Math.log2(8));'#10;
      Printed: '()=>(1).toString(1) RangeError toString() radix argument must be between 2 and 36'#10'()=>(1).toFixed(101' +
      ') RangeError toFixed() digits argument must be between 0 and 100'#10'()=>(1).toFixed(-1) RangeError toFix' +
      'ed() digits argument must be between 0 and 100'#10'()=>(1).toExponential(101) RangeError toExponential() ' +
      'argument must be between 0 and 100'#10'()=>(1).toPrecision(0) RangeError toPrecision() argument must be b' +
      'etween 1 and 100'#10'()=>Number.prototype.toString.call(''a'') TypeError Number.prototype.toString requir' +
      'es that ''this'' be a Number'#10'()=>Number.prototype.valueOf.call(''a'') TypeError Number.prototype.valu' +
      'eOf requires that ''this'' be a Number'#10'()=>Number.prototype.toFixed.call(''a'') TypeError Number.prot' +
      'otype.toFixed requires that ''this'' be a Number'#10'()=>Number.prototype.toExponential.call(3n) TypeErro' +
      'r Number.prototype.toExponential requires that ''this'' be a Number'#10'()=>Number.prototype.toPrecision.' +
      'call({}) TypeError Number.prototype.toPrecision requires that ''this'' be a Number'#10'()=>Number.prototy' +
      'pe.toLocaleString.call('''') TypeError Number.prototype.toLocaleString requires that ''this'' be a Number' +
      #10'()=>Boolean.prototype.toString.call(1) TypeError Boolean.prototype.toString requires that ''this'' be ' +
      'a Boolean'#10'()=>Boolean.prototype.valueOf.call(1) TypeError Boolean.prototype.valueOf requires that ''t' +
      'his'' be a Boolean'#10'()=>Symbol.prototype.toString.call(1) TypeError Symbol.prototype.toString requires' +
      ' that ''this'' be a Symbol'#10'()=>Symbol.prototype.valueOf.call(1) TypeError Symbol.prototype.valueOf re' +
      'quires that ''this'' be a Symbol'#10'()=>new Symbol TypeError Symbol is not a constructor'#10'()=>Symbol.' +
      'keyFor(3) TypeError 3 is not a symbol'#10'()=>Object.getOwnPropertyDescriptor(Symbol.prototype,''descript' +
      'ion'').get.call(1) TypeError Symbol.prototype.description requires that ''this'' be a Symbol'#10'()=>Symb' +
      'ol.prototype[Symbol.toPrimitive].call(1) TypeError Symbol.prototype [ @@toPrimitive ] requires that ''thi' +
      's'' be a Symbol'#10'()=>BigInt(1.5) RangeError The number 1.5 cannot be converted to a BigInt because it ' +
      'is not an integer'#10'()=>new BigInt(1) TypeError BigInt is not a constructor'#10'()=>BigInt(''x'') Synta' +
      'xError Cannot convert x to a BigInt'#10'()=>BigInt(undefined) TypeError Cannot convert undefined to a Big' +
      'Int'#10'()=>BigInt.asIntN(-1,1n) RangeError Invalid value: not (convertible to) a safe integer'#10'()=>Bi' +
      'gInt.asUintN(2**53,1n) RangeError Invalid value: not (convertible to) a safe integer'#10'()=>BigInt.asUin' +
      'tN(200,-1n) = 1606938044258990275541962092341162602522202993782792835301375'#10'()=>BigInt.prototype.toSt' +
      'ring.call(1) TypeError BigInt.prototype.toString requires that ''this'' be a BigInt'#10'()=>BigInt.protot' +
      'ype.valueOf.call(1) TypeError BigInt.prototype.valueOf requires that ''this'' be a BigInt'#10'()=>(1n).to' +
      'String(99) RangeError toString() radix argument must be between 2 and 36'#10'()=>BigInt.asUintN(2**53-1,-' +
      '1n) RangeError Maximum BigInt size exceeded'#10'()=>BigInt.prototype.toLocaleString.call(1) TypeError Big' +
      'Int.prototype.toLocaleString requires that ''this'' be a BigInt'#10'()=>decodeURI(''%'') URIError URI mal' +
      'formed'#10'()=>encodeURI(''\ud800'') URIError URI malformed'#10'()=>encodeURIComponent('''#195#169#240#159 +
      #152#128';/?'') = %C3%A9%F0%9F%98%80%3B%2F%3F'#10'()=>decodeURIComponent(''%F0%9F%98%80%2f'') = '#240#159#152 +
      #128'/'#10'()=>decodeURI(''%2f%41'') = %2fA'#10'()=>decodeURI(''%ff'') URIError URI malformed'#10'()=>esca' +
      'pe('''#195#169#240#159#152#128' +@*_-./'') = %E9%uD83D%uDE00%20+@*_-./'#10'()=>unescape(''%u0041%41%zz'')' +
      ' = AA%zz'#10'()=>isNaN(1n) TypeError Cannot convert a BigInt value to a number'#10'()=>Reflect.apply(1) T' +
      'ypeError Function.prototype.apply was called on 1, which is a number and not a function'#10'()=>Reflect.c' +
      'onstruct(1) TypeError 1 is not a constructor'#10'()=>Reflect.construct(function(){},1) TypeError CreateLi' +
      'stFromArrayLike called on non-object'#10'()=>Reflect.construct(function(){},[],1) TypeError 1 is not a co' +
      'nstructor'#10'()=>Reflect.get(1) TypeError Reflect.get called on non-object'#10'()=>Reflect.definePropert' +
      'y(1) TypeError Reflect.defineProperty called on non-object'#10'()=>Reflect.deleteProperty(1) TypeError Re' +
      'flect.deleteProperty called on non-object'#10'()=>Reflect.has(1) TypeError Reflect.has called on non-obje' +
      'ct'#10'()=>Reflect.set(1) TypeError Reflect.set called on non-object'#10'()=>Reflect.ownKeys(1) TypeError' +
      ' Reflect.ownKeys called on non-object'#10'()=>Reflect.isExtensible(1) TypeError Reflect.isExtensible call' +
      'ed on non-object'#10'()=>Reflect.preventExtensions(1) TypeError Reflect.preventExtensions called on non-o' +
      'bject'#10'()=>Reflect.getPrototypeOf(1) TypeError Reflect.getPrototypeOf called on non-object'#10'()=>Ref' +
      'lect.setPrototypeOf(1) TypeError Reflect.setPrototypeOf called on non-object'#10'()=>Reflect.setPrototype' +
      'Of({},1) TypeError Object prototype may only be an Object or null: 1'#10'()=>Reflect.getOwnPropertyDescri' +
      'ptor(1) TypeError Reflect.getOwnPropertyDescriptor called on non-object'#10'()=>Proxy({},{}) TypeError Co' +
      'nstructor Proxy requires ''new'''#10'()=>new Proxy(1,{}) TypeError Cannot create proxy with a non-object ' +
      'as target or handler'#10'()=>new Proxy({},1) TypeError Cannot create proxy with a non-object as target or' +
      ' handler'#10'()=>Proxy.revocable(1,1) TypeError Cannot create proxy with a non-object as target or handle' +
      'r'#10'()=>Object.keys(Proxy.revocable({},{})) = proxy,revoke'#10'()=>new Proxy({},{get:1}).x TypeError ''' +
      '1'' returned for property ''get'' of object ''#<Object>'' is not a function'#10'()=>{let r=Proxy.revocabl' +
      'e({},{});r.revoke();r.proxy.x} TypeError Cannot perform ''get'' on a proxy that has been revoked'#10'()=>' +
      'Proxy.length+Proxy.name+typeof Proxy.prototype = 2Proxyundefined'#10'()=>Math.max(1,''a'') = NaN'#10'()=>' +
      'Math.max() = -Infinity'#10'()=>Math.hypot(3,4,NaN,Infinity) = Infinity'#10'()=>Math.sumPrecise(3) TypeErr' +
      'or [object Number] is not iterable'#10'()=>Math.sumPrecise([1,''a'']) TypeError Type of ''Iterator value''' +
      ' must be ''number'', found ''string'''#10'()=>Math.sumPrecise([1e308,1e308,-1e308,0.1,0.2]) = 1e+308'#10'(' +
      ')=>1/Math.sumPrecise([]) = -Infinity'#10'()=>Math.f16round(1.1) = 1.099609375'#10'()=>Math.fround(1.1) = ' +
      '1.100000023841858'#10'()=>Math.clz32(0) = 32'#10'()=>Math.imul(2**31,3) = -2147483648'#10'()=>Math.round(' +
      '-0.5)+'' ''+Math.round(0.49999999999999994)+Math.round(2.5)+Math.round(-2.5) = 0 03-2'#10'()=>Math.sin(1)' +
      '+'' ''+Math.cos(1)+'' ''+Math.tan(1)+'' ''+Math.exp(1)+'' ''+Math.log(10)+'' ''+Math.cbrt(27)+'' ''+Math.' +
      'expm1(1e-5)+'' ''+Math.sinh(1)+'' ''+Math.atan2(1,2)+'' ''+Math.log10(1000)+'' ''+Math.log2(8) = 0.841470' +
      '9848078965 0.5403023058681398 1.5574077246549023 2.718281828459045 2.302585092994046 3 0.0000100000500001' +
      '66668 1.1752011936438014 0.4636476090008061 3 3'#10),
    (Name: 'promises';
      Source: '// what setTimeout of a shell does: later than all that waits now'#10'function later(f,n=20){n?Promise.re' +
      'solve().then(()=>later(f,n-1)):f()}'#10'let log=[];const p=(...a)=>print(...a.map(x=>typeof x==''object''' +
      '&&!(x instanceof Error)?JSON.stringify(x):String(x)));'#10'Promise.resolve(1).then(v=>p(''a'',v)).then(()' +
      '=>p(''a2'')).then(()=>p(''a3''));'#10'new Promise(r=>r(Promise.resolve(2))).then(v=>p(''b'',v));'#10'new ' +
      'Promise((_,r)=>r(''no'')).catch(e=>p(''c'',e)).finally(()=>p(''fin''));'#10'async function f(x){p(''f0'')' +
      ';let y=await x;p(''f1'',y);try{await Promise.reject(''rej'')}catch(e){p(''f2'',e)};return ''r''}'#10'f(5)' +
      '.then(v=>p(''f done'',v));f({then(r){p(''then'');r(9)}}).then(v=>p(''f done2'',v));'#10'Promise.all([1,Pr' +
      'omise.resolve(2),new Promise(r=>later(()=>r(3)))]).then(v=>p(''all'',v));'#10'Promise.allSettled([1,Promi' +
      'se.reject(2)]).then(v=>p(''settled'',v));'#10'Promise.any([Promise.reject(1),2]).then(v=>p(''any'',v));'#10 +
      'Promise.any([Promise.reject(1)]).catch(v=>p(''any'',v,v.errors,v.message));'#10'Promise.race([new Promise' +
      '(()=>{}),2]).then(v=>p(''race'',v));Promise.any([]).catch(e=>p(e,e.errors));Promise.all([]).then(e=>p(e))' +
      ';'#10'Promise.try((a,b)=>a+b,1,2).then(v=>p(''try'',v));Promise.try(()=>{throw ''x''}).catch(v=>p(''try''' +
      ',v));'#10'let w=Promise.withResolvers();w.promise.then(v=>p(''w'',v));w.resolve(''W'');p(Object.keys(w));' +
      #10'for(let g of [()=>Promise(),()=>new Promise,()=>new Promise(3),()=>Promise.resolve.call(1),()=>Promise' +
      '.all.call(1),()=>Promise.all.call(function(){}),()=>Promise.prototype.then.call(1),()=>new Promise(()=>{t' +
      'hrow 1}).catch(()=>p(''t''))])try{p(g())}catch(e){p(e)}'#10'Promise.all(3).catch(e=>p(e));Promise.all({})' +
      '.catch(e=>p(e));'#10'let self;self=new Promise(r=>later(()=>r(self)));self.catch(e=>p(e));'#10'async func' +
      'tion* ag(){try{let x=yield 1;p(''got'',x);yield Promise.resolve(2);yield* [3,Promise.resolve(4)];return 5' +
      '}finally{p(''ag fin'')}}'#10'(async()=>{for await(let x of ag())p(''ag'',x);let i=ag();p(await i.next(),a' +
      'wait i.next(''q''),await i.return(''z''),await i.next());i=ag();try{await i.throw(''T'')}catch(e){p(e)};'#10 +
      ' i=ag();let ps=[i.next(),i.next(),i.next(),i.next(),i.next(),i.next()];p(await Promise.all(ps));'#10' for' +
      ' await(let x of [1,Promise.resolve(2)])p(x);'#10' try{for await(let x of [Promise.reject(''RR'')])p(x)}ca' +
      'tch(e){p(e)}'#10' p(await Array.fromAsync([1,Promise.resolve(2)]),await Array.fromAsync(ag(),x=>x*2),awai' +
      't Array.fromAsync({length:2,0:Promise.resolve(''x''),1:''y''}));'#10' for(let q of [[1,2],[undefined],[{[' +
      'Symbol.asyncIterator]:1}],[{[Symbol.iterator]:1}],[[1],()=>{throw ''mm''}]])await Array.fromAsync(...q).t' +
      'hen(p,p);'#10' try{ag.prototype.next.call(3).catch(p);Object.getPrototypeOf(ag.prototype).next.call(3).ca' +
      'tch(p)}catch(e){p(e)}'#10'})();'#10'(async()=>{let o={async *[Symbol.asyncIterator](){yield 1},async m(){' +
      'return this===o}};for await(let x of o)p(x);p(await o.m())})();'#10'class S extends Promise{};p(S.resolve' +
      '(1) instanceof S, S.resolve(1).then(()=>{}) instanceof S);'#10'p(''end'');'#10;
      Printed: 'f0'#10'f0'#10'["promise","resolve","reject"]'#10'TypeError: Promise constructor cannot be invoked without' +
      ' ''new'''#10'TypeError: Promise resolver undefined is not a function'#10'TypeError: Promise resolver 3 is' +
      ' not a function'#10'TypeError: PromiseResolve called on non-object'#10'TypeError: Promise.all called on n' +
      'on-object'#10'TypeError: Promise resolve or reject function is not callable'#10'TypeError: Method Promise' +
      '.prototype.then called on incompatible receiver 1'#10'{}'#10'true true'#10'end'#10'a 1'#10'c no'#10'f1 5'#10 +
      'then'#10'AggregateError: All promises were rejected []'#10'[]'#10'try 3'#10'try x'#10'w W'#10't'#10'TypeE' +
      'rror: number 3 is not iterable (cannot read property Symbol(Symbol.iterator))'#10'TypeError: object is no' +
      't iterable (cannot read property Symbol(Symbol.iterator))'#10'a2'#10'fin'#10'f2 rej'#10'f1 9'#10'settled ' +
      '[{"status":"fulfilled","value":1},{"status":"rejected","reason":2}]'#10'any 2'#10'any AggregateError: All' +
      ' promises were rejected [1] All promises were rejected'#10'race 2'#10'ag 1'#10'got undefined'#10'1'#10'a3' +
      #10'b 2'#10'f done r'#10'f2 rej'#10'f done2 r'#10'ag 2'#10'true'#10'ag 3'#10'ag 4'#10'ag fin'#10'got q'#10 +
      'ag fin'#10'TypeError: Chaining cycle detected for promise #<Promise>'#10'{"value":1,"done":false} {"value' +
      '":2,"done":false} {"value":"z","done":true} {"done":true}'#10'all [1,2,3]'#10'T'#10'got undefined'#10'ag ' +
      'fin'#10'[{"value":1,"done":false},{"value":2,"done":false},{"value":3,"done":false},{"value":4,"done":fal' +
      'se},{"value":5,"done":true},{"done":true}]'#10'1'#10'2'#10'RR'#10'got undefined'#10'ag fin'#10'[1,2] [2,4' +
      ',6,8] ["x","y"]'#10'TypeError: 2 is not a function'#10'TypeError: Cannot read properties of undefined (re' +
      'ading ''Symbol(Symbol.asyncIterator)'')'#10'TypeError: Array.fromAsync requires that the property of the ' +
      'first argument, items[Symbol.asyncIterator], when exists, be a function'#10'TypeError: Array.fromAsync re' +
      'quires that the property of the first argument, items[Symbol.iterator], when exists, be a function'#10'mm' +
      #10'TypeError: Method [AsyncGenerator].prototype.next called on incompatible receiver 3'#10'TypeError: Met' +
      'hod [AsyncGenerator].prototype.next called on incompatible receiver 3'#10),
    (Name: 'regexps';
      Source: 'function t(f){try{let r=f();print(typeof r===''string''?JSON.stringify(r):r===undefined?''undefined'':JSO' +
      'N.stringify(r))}catch(e){print(String(e))}}'#10'let m=(r,s)=>t(()=>{let x=r.exec(s);return x&&[x.index,..' +
      '.x,x.groups&&Object.entries(x.groups),x.indices]});'#10'm(/a/,''bab'');m(/(a+)(b*)/,''caabbc'');m(/(?:a|a' +
      'b)(?:c|bcd)(d*)/,''abcd'');m(/(z)((a+)?(b+)?(c))*/,''zaacbbbcac'');'#10'm(/(?=(a+))a*b\1/,''baaabac'');m(' +
      '/(.*?)a(?!(a+)b\2c)\2(.*)/,''baaabaac'');m(/(?<=\$)\d+(\.\d*)?/,''x $10.53'');'#10'm(/(?<!\$)\b\d+/,''$12' +
      ' 34'');m(/(?<=(\d+)(\d+))$/,''1053'');m(/(?<=\1(.))b/,''aab'');'#10'm(/(?<y>\d{4})-(?<m>\d\d)/d,''on 2026' +
      '-12'');m(/(?<a>x)|(?<a>y)/,''y'');m(/(?:(?<a>x)|(?<a>y))\k<a>/,''yy'');'#10'm(/a{2,3}?/,''aaaa'');m(/a{2,' +
      '3}/,''aaaa'');m(/(a{2}){2}/,''aaaaa'');m(/(?:){3}x/,''x'');m(/(a*)*/,''b'');m(/(?:a*?)*?b/,''aab'');m(/(\' +
      '2a)(b)/,''ab'');'#10'm(/^b/m,''a\nb'');m(/a$/m,''a\nb'');m(/a.b/,''a\nb'');m(/a.b/s,''a\nb'');m(/\bfoo\b/' +
      ',''a foo b'');m(/\Boo/,''foo'');'#10'm(/'#197#191'/i,''S'');m(/'#197#191'/iu,''S'');m(/K/iu,''k'');m(/[^x' +
      ']/iu,''X'');m(/\w/iu,'''#197#191''');m(/\W/iu,'''#197#191''');m(/[\W]/iu,''S'');m(/'#195#159'/iu,'''#225#186 +
      #158''');m(/'#206#163'/i,'''#207#130''');'#10'm(/\u{1F600}/u,''x'#240#159#152#128''');m(/./u,'''#240#159#152 +
      #128''');m(/./,'''#240#159#152#128''');m(/['#240#159#152#128'-'#240#159#152#130']/u,'''#240#159#152#129'''' +
      ');m(/^[^x]$/u,'''#240#159#152#128''');m(/\udf00/u,''\ud83c\udf00'');m(/(?<='#240#159#152#128')a/u,'''#240 +
      #159#152#128'a'');'#10'm(/\p{Lu}+/u,''ab'#195#137#195#128''');m(/\p{Script=Greek}/u,''a'#207#137''');m(/\P' +
      '{L}/u,''a'#207#137'1'');m(/\p{Emoji_Presentation}/u,''a'#240#159#152#128''');m(/\p{RGI_Emoji}/v,'''#240#159 +
      #145#168#226#128#141#240#159#145#169#226#128#141#240#159#145#167'!'');'#10'm(/^\p{Emoji_Keycap_Sequence}$/' +
      'v,''1'#239#184#143#226#131#163''');m(/[\p{L}--[a-z]]/v,''abQ'');m(/[\w&&\d]/v,''ab1'');m(/[\q{abc|d|}x]/v' +
      ',''zabc'');m(/[^\p{Lu}]/v,''Aa'');m(/[[a-z]--[aeiou]]+/v,''aebcd'');'#10'm(/(?i:a)b/,''Ab'');m(/(?i:a)b/,' +
      '''AB'');m(/(?-i:a)b/i,''aB'');m(/(?s-m:^.)$/m,''\n'');m(/(?m:^a)/,''b\na'');'#10'm(/[\b]/,''\b'');m(/\cA/' +
      ',''\x01'');m(/\c/,''\\c'');m(/[\c]/,''c'');m(/\0/,''\0'');m(/\07/,''\x07'');m(/\8/,''8'');m(/(a)\2/,''a\x' +
      '02'');m(/a{/,''a{'');m(/a{1/,''a{1'');m(/x{,5}/,''x{,5}'');m(/\k<a>/,''k<a>'');m(/]/,'']'');m(/}/,''}'');' +
      #10'm(/[a-\d]+/,''a-1'');m(/[\s\S]/,''x'');m(/[]/,''x'');m(/[^]/,''x'');m(/\s+/,''a \u00a0\ufeff\u2003b'')' +
      ';m(/(?=a)*b/,''b'');m(/(?=(a))?ab/,''ab'');'#10'for(let s of [''('',''a)'',''['',''a**'',''\\'',''(?<a>x)' +
      '(?<a>y)'',''(?<a'',''(?<1>a)'',''\\k<b>(?<a>x)'',''a{2,1}'',''[b-a]'',''(?<=a)*'',''*'',''+'',''(?'',''(?' +
      'a)'',''(?i-i:a)'',''(?ii:a)'',''(?-:a)'',''(?x:a)'',''{1}''])t(()=>String(new RegExp(s)));'#10'for(let s ' +
      'of [''\\k'',''\\k<a>'',''{'',''}'','']'',''\\-'',''\\u{110000}'',''\\u{1'',''\\1'',''(?=a)*'',''[a-\\d]''' +
      ',''\\p{X}'',''\\p{Script=Foo}'',''\\p'',''\\c'',''\\00'',''[\\c]'',''\\u12'',''\\xg'',''a{1'',''\\_'',''(' +
      'a)\\2'',''[\\1]''])t(()=>String(new RegExp(s,''u'')));'#10'for(let s of [''[a--b&&c]'',''[(]'',''[a-z&&b]' +
      ''',''[||]'',''\\p{RGI_Emoji}'',''\\P{RGI_Emoji}'',''[^\\p{RGI_Emoji}]'',''[^\\q{ab}]'',''[\\q{ab]'',''[a&' +
      '&&b]'',''[&&a]'',''[a||b]'',''[a--]'',''[[a]'',''[a-b--c]'',''[~~]''])t(()=>String(new RegExp(s,''v'')));' +
      #10't(()=>new RegExp(''a'',''gg''));t(()=>new RegExp(''a'',''uv''));t(()=>new RegExp(''a'',''x''));t(()=>e' +
      'val(''/(/''));t(()=>eval(''/a/gg''));t(()=>eval(''1;/[b-a]/u''));t(()=>eval(''if(0){/a**/}''));'#10't(()=' +
      '>[new RegExp(''/'').source,new RegExp(''[/]'').source,new RegExp(''\n'').source,new RegExp(''\\\n'').sour' +
      'ce,new RegExp('''').source,new RegExp(''\\/'').source,String(new RegExp(''a/b\u2028'',''gimsuyd''))]);'#10 +
      't(()=>{let r=/a/y;return[r.exec(''ba''),r.lastIndex,(r.lastIndex=1,r.exec(''ba'')),r.lastIndex]});'#10't(' +
      '()=>{let r=/a/g;r.lastIndex=5;return[r.test(''aaa''),r.lastIndex,r.test(''aaa''),r.lastIndex,r.test(''aaa' +
      '''),r.lastIndex]});'#10't(()=>''aBcaB''.replace(/b/gi,''[$&$`$\''$$$1]''));t(()=>''john smith''.replace(/' +
      '(\w+)\s(\w+)/,''$2, $1 $3 $03 $01''));t(()=>''2020-01''.replace(/(?<y>\d+)-(?<m>\d+)/,''$<m>/$<y>/$<z>/$<' +
      'y''));'#10't(()=>''abc''.replace(/(b)(?<n>x)?/g,(...a)=>JSON.stringify(a)));t(()=>''aaa''.replace(/a/g,(m' +
      ',i)=>i));t(()=>''abc''.replace(/(?:)/g,''-''));t(()=>'''#240#159#152#128'a''.replace(/(?:)/gu,''-''));t((' +
      ')=>'''#240#159#152#128'a''.replace(/(?:)/g,''-'').length);t(()=>''aaba''.replace(/a/y,''x''));t(()=>''aab' +
      'a''.replace(/a/gy,''x''));'#10't(()=>''a1b2c3''.split(/\d/));t(()=>''a1b2c3''.split(/(\d)/));t(()=>''abc''' +
      '.split(/(?:)/));t(()=>''''.split(/a/));t(()=>''''.split(/(?:)/));t(()=>''A<B>bold</B>and''.split(/<(\/)?(' +
      '[^<>]+)>/));t(()=>''abc''.split(/b/,1));t(()=>''aab''.split(/a*?/));t(()=>''aab''.split(/a*/));t(()=>'''#240 +
      #159#152#128#240#159#152#129'''.split(/(?:)/u));'#10't(()=>[...''a1b22''.matchAll(/\d+/g)].map(x=>[x.index' +
      ',x[0]]));t(()=>''ab''.matchAll(/a/));t(()=>''aXbX''.match(/x/gi));t(()=>''ab''.search(/b/));t(()=>''ab''.' +
      'match(/x/g));'#10't(()=>{/(a)(b)?/.exec(''xaby'');return[RegExp.$1,RegExp.$2,RegExp.$3,RegExp[''$&''],Reg' +
      'Exp[''$`''],RegExp["$''"],RegExp[''$+''],RegExp.input,RegExp.lastMatch]});'#10't(()=>RegExp.escape(''foo-' +
      'bar(.*) \u2028\ud800'#240#159#152#128',_^''));t(()=>RegExp.escape(1));t(()=>RegExp.prototype.toString.cal' +
      'l({source:''a'',flags:''q''}));t(()=>RegExp.prototype.source);t(()=>RegExp.prototype.global);t(()=>RegExp' +
      '.prototype.flags);t(()=>Object.getOwnPropertyDescriptor(RegExp.prototype,''global'').get.call(1));t(()=>O' +
      'bject.getOwnPropertyDescriptor(RegExp.prototype,''flags'').get.call(1));'#10't(()=>RegExp.prototype.exec.' +
      'call(1));t(()=>RegExp.prototype.test.call(1));t(()=>RegExp.prototype[Symbol.split].call(1));t(()=>{let r=' +
      '/a/;r.exec=()=>1;return r.test(''a'')});t(()=>{let r=/a/g;r.compile(''b'',''i'');return String(r)});t(()=' +
      '>/a/.compile(/b/,''g''));'#10't(()=>Object.getOwnPropertyDescriptor(/a/,''lastIndex''));t(()=>{let r=Obje' +
      'ct.freeze(/a/g);return r.exec(''a'')});t(()=>RegExp(/a/g)===RegExp);t(()=>{let r=/a/g;return RegExp(r)===' +
      'r});t(()=>String(new RegExp(/a/g,''i'')));t(()=>String(RegExp({[Symbol.match]:1,source:''q'',flags:''m'',' +
      'constructor:RegExp})));'#10'class R extends RegExp{exec(s){let x=super.exec(s);if(x)x[0]+=''!'';return x}' +
      '};t(()=>''aba''.replace(new R(''a'',''g''),''<$&>''));t(()=>''abab''.split(new R(''b'')));t(()=>''aba''.m' +
      'atch(new R(''a'',''g'')));t(()=>[...''aba''.matchAll(new R(''a'',''g''))]);'#10'for(let o of [RegExp,RegE' +
      'xp.prototype,''a''.matchAll(/a/g).__proto__])for(let k of Reflect.ownKeys(o)){let d=Reflect.getOwnPropert' +
      'yDescriptor(o,k);print(String(k),d.writable,d.enumerable,d.configurable,typeof d.get,typeof d.set,(d.valu' +
      'e||d.get||'''').name,(d.value||d.get||'''').length)}'#10;
      Printed: '[1,"a",null,null]'#10'[1,"aabb","aa","bb",null,null]'#10'[0,"abcd","",null,null]'#10'[0,"zaacbbbcac","z",' +
      '"ac","a",null,"c",null,null]'#10'[3,"aba","a",null,null]'#10'[0,"baaabaac","ba",null,"abaac",null,null]'#10 +
      '[3,"10.53",".53",null,null]'#10'[4,"34",null,null]'#10'[4,"","1","053",null,null]'#10'[2,"b","a",null,nul' +
      'l]'#10'[3,"2026-12","2026","12",[["y","2026"],["m","12"]],[[3,10],[3,7],[8,10]]]'#10'[0,"y",null,"y",[["a' +
      '","y"]],null]'#10'[0,"yy",null,"y",[["a","y"]],null]'#10'[0,"aa",null,null]'#10'[0,"aaa",null,null]'#10'[' +
      '0,"aaaa","aa",null,null]'#10'[0,"x",null,null]'#10'[0,"",null,null,null]'#10'[0,"aab",null,null]'#10'[0,"' +
      'ab","a","b",null,null]'#10'[2,"b",null,null]'#10'[0,"a",null,null]'#10'null'#10'[0,"a\nb",null,null]'#10'[' +
      '2,"foo",null,null]'#10'[1,"oo",null,null]'#10'null'#10'[0,"S",null,null]'#10'[0,"k",null,null]'#10'null'#10 +
      '[0,"'#197#191'",null,null]'#10'null'#10'null'#10'[0,"'#225#186#158'",null,null]'#10'[0,"'#207#130'",null,' +
      'null]'#10'[1,"'#240#159#152#128'",null,null]'#10'[0,"'#240#159#152#128'",null,null]'#10'[0,"\ud83d",null,' +
      'null]'#10'[0,"'#240#159#152#129'",null,null]'#10'[0,"'#240#159#152#128'",null,null]'#10'null'#10'[2,"a",n' +
      'ull,null]'#10'[2,"'#195#137#195#128'",null,null]'#10'[1,"'#207#137'",null,null]'#10'[2,"1",null,null]'#10 +
      '[1,"'#240#159#152#128'",null,null]'#10'[0,"'#240#159#145#168#226#128#141#240#159#145#169#226#128#141#240#159 +
      #145#167'",null,null]'#10'[0,"1'#239#184#143#226#131#163'",null,null]'#10'[2,"Q",null,null]'#10'[2,"1",nul' +
      'l,null]'#10'[0,"",null,null]'#10'[1,"a",null,null]'#10'[2,"bcd",null,null]'#10'[0,"Ab",null,null]'#10'nul' +
      'l'#10'[0,"aB",null,null]'#10'[0,"\n",null,null]'#10'[2,"a",null,null]'#10'[0,"\b",null,null]'#10'[0,"\u00' +
      '01",null,null]'#10'[0,"\\c",null,null]'#10'[0,"c",null,null]'#10'[0,"\u0000",null,null]'#10'[0,"\u0007",n' +
      'ull,null]'#10'[0,"8",null,null]'#10'[0,"a\u0002","a",null,null]'#10'[0,"a{",null,null]'#10'[0,"a{1",null,' +
      'null]'#10'[0,"x{,5}",null,null]'#10'[0,"k<a>",null,null]'#10'[0,"]",null,null]'#10'[0,"}",null,null]'#10'[' +
      '0,"a-1",null,null]'#10'[0,"x",null,null]'#10'null'#10'[0,"x",null,null]'#10'[1," '#194#160#239#187#191#226 +
      #128#131'",null,null]'#10'[0,"b",null,null]'#10'[0,"ab",null,null,null]'#10'SyntaxError: Invalid regular e' +
      'xpression: /(/: Unterminated group'#10'SyntaxError: Invalid regular expression: /a)/: Unmatched '')'''#10 +
      'SyntaxError: Invalid regular expression: /[/: Unterminated character class'#10'SyntaxError: Invalid regul' +
      'ar expression: /a**/: Nothing to repeat'#10'SyntaxError: Invalid regular expression: /\/: \ at end of pat' +
      'tern'#10'SyntaxError: Invalid regular expression: /(?<a>x)(?<a>y)/: Duplicate capture group name'#10'Synt' +
      'axError: Invalid regular expression: /(?<a/: Invalid capture group name'#10'SyntaxError: Invalid regular ' +
      'expression: /(?<1>a)/: Invalid capture group name'#10'SyntaxError: Invalid regular expression: /\k<b>(?<a' +
      '>x)/: Invalid named capture referenced'#10'SyntaxError: Invalid regular expression: /a{2,1}/: numbers out' +
      ' of order in {} quantifier'#10'SyntaxError: Invalid regular expression: /[b-a]/: Range out of order in ch' +
      'aracter class'#10'SyntaxError: Invalid regular expression: /(?<=a)*/: Invalid quantifier'#10'SyntaxError:' +
      ' Invalid regular expression: /*/: Nothing to repeat'#10'SyntaxError: Invalid regular expression: /+/: Not' +
      'hing to repeat'#10'SyntaxError: Invalid regular expression: /(?/: Invalid group'#10'SyntaxError: Invalid ' +
      'regular expression: /(?a)/: Invalid group'#10'SyntaxError: Invalid regular expression: /(?i-i:a)/: Repeat' +
      'ed flag in flag group'#10'SyntaxError: Invalid regular expression: /(?ii:a)/: Repeated flag in flag group' +
      #10'SyntaxError: Invalid regular expression: /(?-:a)/: Invalid flag group'#10'SyntaxError: Invalid regular' +
      ' expression: /(?x:a)/: Invalid group'#10'SyntaxError: Invalid regular expression: /{1}/: Nothing to repea' +
      't'#10'SyntaxError: Invalid regular expression: /\k/u: Invalid named reference'#10'SyntaxError: Invalid re' +
      'gular expression: /\k<a>/u: Invalid named capture referenced'#10'SyntaxError: Invalid regular expression:' +
      ' /{/u: Lone quantifier brackets'#10'SyntaxError: Invalid regular expression: /}/u: Lone quantifier bracke' +
      'ts'#10'SyntaxError: Invalid regular expression: /]/u: Lone quantifier brackets'#10'SyntaxError: Invalid r' +
      'egular expression: /\-/u: Invalid escape'#10'SyntaxError: Invalid regular expression: /\u{110000}/u: Inva' +
      'lid Unicode escape'#10'SyntaxError: Invalid regular expression: /\u{1/u: Invalid Unicode escape'#10'Synta' +
      'xError: Invalid regular expression: /\1/u: Invalid escape'#10'SyntaxError: Invalid regular expression: /(' +
      '?=a)*/u: Invalid quantifier'#10'SyntaxError: Invalid regular expression: /[a-\d]/u: Invalid character cla' +
      'ss'#10'SyntaxError: Invalid regular expression: /\p{X}/u: Invalid property name'#10'SyntaxError: Invalid ' +
      'regular expression: /\p{Script=Foo}/u: Invalid property name'#10'SyntaxError: Invalid regular expression:' +
      ' /\p/u: Invalid property name'#10'SyntaxError: Invalid regular expression: /\c/u: Invalid Unicode escape'#10 +
      'SyntaxError: Invalid regular expression: /\00/u: Invalid decimal escape'#10'SyntaxError: Invalid regular ' +
      'expression: /[\c]/u: Invalid Unicode escape'#10'SyntaxError: Invalid regular expression: /\u12/u: Invalid' +
      ' Unicode escape'#10'SyntaxError: Invalid regular expression: /\xg/u: Invalid escape'#10'SyntaxError: Inva' +
      'lid regular expression: /a{1/u: Incomplete quantifier'#10'SyntaxError: Invalid regular expression: /\_/u:' +
      ' Invalid escape'#10'SyntaxError: Invalid regular expression: /(a)\2/u: Invalid escape'#10'SyntaxError: In' +
      'valid regular expression: /[\1]/u: Invalid decimal escape'#10'SyntaxError: Invalid regular expression: /[' +
      'a--b&&c]/v: Invalid set operation in character class'#10'SyntaxError: Invalid regular expression: /[(]/v:' +
      ' Invalid character in character class'#10'SyntaxError: Invalid regular expression: /[a-z&&b]/v: Invalid s' +
      'et operation in character class'#10'SyntaxError: Invalid regular expression: /[||]/v: Invalid character i' +
      'n character class'#10'"/\\p{RGI_Emoji}/v"'#10'SyntaxError: Invalid regular expression: /\P{RGI_Emoji}/v: ' +
      'Invalid property name'#10'SyntaxError: Invalid regular expression: /[^\p{RGI_Emoji}]/v: Negated character' +
      ' class may contain strings'#10'SyntaxError: Invalid regular expression: /[^\q{ab}]/v: Negated character c' +
      'lass may contain strings'#10'SyntaxError: Invalid regular expression: /[\q{ab]/v: Invalid character in ch' +
      'aracter class'#10'SyntaxError: Invalid regular expression: /[a&&&b]/v: Invalid character in character cla' +
      'ss'#10'SyntaxError: Invalid regular expression: /[&&a]/v: Invalid set operation in character class'#10'Sy' +
      'ntaxError: Invalid regular expression: /[a||b]/v: Invalid character in character class'#10'SyntaxError: I' +
      'nvalid regular expression: /[a--]/v: Invalid character in character class'#10'SyntaxError: Invalid regula' +
      'r expression: /[[a]/v: Unterminated character class'#10'SyntaxError: Invalid regular expression: /[a-b--c' +
      ']/v: Invalid set operation in character class'#10'SyntaxError: Invalid regular expression: /[~~]/v: Inval' +
      'id set operation in character class'#10'SyntaxError: Invalid flags supplied to RegExp constructor ''gg'''#10 +
      'SyntaxError: Invalid flags supplied to RegExp constructor ''uv'''#10'SyntaxError: Invalid flags supplied ' +
      'to RegExp constructor ''x'''#10'SyntaxError: Invalid regular expression: /(/: Unterminated group'#10'Synt' +
      'axError: Invalid regular expression flags'#10'SyntaxError: Invalid regular expression: /[b-a]/u: Range ou' +
      't of order in character class'#10'SyntaxError: Invalid regular expression: /a**/: Nothing to repeat'#10'[' +
      '"\\/","[/]","\\n","\\n","(?:)","\\/","/a\\/b\\u2028/dgimsuy"]'#10'[null,0,["a"],2]'#10'[false,0,true,1,tr' +
      'ue,2]'#10'"a[BacaB$$1]ca[BaBca$$1]"'#10'"smith, john $3 $03 john"'#10'"01/2020//$<y"'#10'"a[\"b\",\"b\",n' +
      'ull,1,\"abc\",{}]c"'#10'"012"'#10'"-a-b-c-"'#10'"-'#240#159#152#128'-a-"'#10'7'#10'"xaba"'#10'"xxba"'#10'[' +
      '"a","b","c",""]'#10'["a","1","b","2","c","3",""]'#10'["a","b","c"]'#10'[""]'#10'[]'#10'["A",null,"B","bol' +
      'd","/","B","and"]'#10'["a"]'#10'["a","a","b"]'#10'["","b"]'#10'["'#240#159#152#128'","'#240#159#152#129'"' +
      ']'#10'[[1,"1"],[3,"22"]]'#10'TypeError: String.prototype.matchAll called with a non-global RegExp argumen' +
      't'#10'["X","X"]'#10'1'#10'null'#10'["a","b","","ab","x","y","b","xaby","ab"]'#10'"\\x66oo\\x2dbar\\(\\.\\' +
      '*\\)\\x20\\u2028\\ud800'#240#159#152#128'\\x2c_\\^"'#10'TypeError: input argument must be a string'#10'"/' +
      'a/q"'#10'"(?:)"'#10'undefined'#10'""'#10'TypeError: RegExp.prototype.global getter called on non-RegExp o' +
      'bject'#10'TypeError: RegExp.prototype.flags getter called on non-object 1'#10'TypeError: Method RegExp.pr' +
      'ototype.exec called on incompatible receiver 1'#10'TypeError: Method RegExp.prototype.test called on inco' +
      'mpatible receiver 1'#10'TypeError: Method RegExp.prototype.@@split called on incompatible receiver 1'#10'T' +
      'ypeError: RegExp exec method returned something other than an Object or null'#10'"/b/i"'#10'TypeError: Ca' +
      'nnot supply flags when constructing one RegExp from another'#10'{"value":0,"writable":true,"enumerable":f' +
      'alse,"configurable":false}'#10'TypeError: Cannot assign to read only property ''lastIndex'' of object ''[' +
      'object RegExp]'''#10'false'#10'true'#10'"/a/i"'#10'"[object Object]"'#10'"<a!><a!>"'#10'["a","a",""]'#10'[' +
      '"a!","a!"]'#10'[["a!"],["a!"]]'#10'length false false true undefined undefined undefined undefined'#10'na' +
      'me false false true undefined undefined undefined 6'#10'prototype false false false undefined undefined u' +
      'ndefined undefined'#10'input undefined false true function function get input 0'#10'$_ undefined false tr' +
      'ue function function get $_ 0'#10'lastMatch undefined false true function function get lastMatch 0'#10'$&' +
      ' undefined false true function function get $& 0'#10'lastParen undefined false true function function get' +
      ' lastParen 0'#10'$+ undefined false true function function get $+ 0'#10'leftContext undefined false true ' +
      'function function get leftContext 0'#10'$` undefined false true function function get $` 0'#10'rightConte' +
      'xt undefined false true function function get rightContext 0'#10'$'' undefined false true function functi' +
      'on get $'' 0'#10'$1 undefined false true function function get $1 0'#10'$2 undefined false true function ' +
      'function get $2 0'#10'$3 undefined false true function function get $3 0'#10'$4 undefined false true func' +
      'tion function get $4 0'#10'$5 undefined false true function function get $5 0'#10'$6 undefined false true' +
      ' function function get $6 0'#10'$7 undefined false true function function get $7 0'#10'$8 undefined false' +
      ' true function function get $8 0'#10'$9 undefined false true function function get $9 0'#10'escape true f' +
      'alse true undefined undefined escape 1'#10'Symbol(Symbol.species) undefined false true function undefined' +
      ' get [Symbol.species] 0'#10'constructor true false true undefined undefined RegExp 2'#10'exec true false ' +
      'true undefined undefined exec 1'#10'dotAll undefined false true function undefined get dotAll 0'#10'flags' +
      ' undefined false true function undefined get flags 0'#10'global undefined false true function undefined g' +
      'et global 0'#10'hasIndices undefined false true function undefined get hasIndices 0'#10'ignoreCase undefi' +
      'ned false true function undefined get ignoreCase 0'#10'multiline undefined false true function undefined ' +
      'get multiline 0'#10'source undefined false true function undefined get source 0'#10'sticky undefined fals' +
      'e true function undefined get sticky 0'#10'unicode undefined false true function undefined get unicode 0'#10 +
      'unicodeSets undefined false true function undefined get unicodeSets 0'#10'compile true false true undefin' +
      'ed undefined compile 2'#10'toString true false true undefined undefined toString 0'#10'test true false tr' +
      'ue undefined undefined test 1'#10'Symbol(Symbol.match) true false true undefined undefined [Symbol.match]' +
      ' 1'#10'Symbol(Symbol.matchAll) true false true undefined undefined [Symbol.matchAll] 1'#10'Symbol(Symbol.' +
      'replace) true false true undefined undefined [Symbol.replace] 2'#10'Symbol(Symbol.search) true false true' +
      ' undefined undefined [Symbol.search] 1'#10'Symbol(Symbol.split) true false true undefined undefined [Symb' +
      'ol.split] 2'#10'next true false true undefined undefined next 0'#10'Symbol(Symbol.toStringTag) false fals' +
      'e true undefined undefined undefined 22'#10),
    (Name: 'string_symbols';
      Source: 'for (const [n,s] of [[''split'',''split''],[''replace'',''replace''],[''match'',''match''],[''matchAll'',' +
      '''matchAll''],[''search'',''search''],[''replaceAll'',''replace'']]) { const S=Symbol[s]; Object.definePr' +
      'operty(Number.prototype,S,{configurable:true,get(){print(''got'',n);return ()=>''called''}}); print(n, ''' +
      'a1b''[n](1)); }'#10'print(Object.getOwnPropertyDescriptor(String.prototype,''length'').writable, JSON.str' +
      'ingify(Object.getOwnPropertyDescriptor(new String(''ab''),''length'')), ''I''.toLocaleLowerCase(''tr''), ' +
      '''I''.toLocaleLowerCase([''tr'']));'#10'try { ''I''.toLocaleLowerCase(''xx-invalid-----'') } catch(e) { p' +
      'rint(e) } try { ''I''.toLocaleLowerCase(3) } catch(e) { print(e) }'#10'print([''b'',''a'',''B'',''A'','''#195 +
      #161''','''#195#169''',''e'',''z'',''Z'',''_'',''1'',''-'','' ''].sort((a,b)=>a.localeCompare(b)).join(''|' +
      '''));'#10;
      Printed: 'split a,b'#10'replace aundefinedb'#10'match 1'#10'matchAll [object RegExp String Iterator]'#10'search 1'#10 +
      'replaceAll aundefinedb'#10'false {"value":2,"writable":false,"enumerable":false,"configurable":false} '#196 +
      #177' '#196#177#10'RangeError: Invalid language tag: xx-invalid-----'#10' |_|-|1|a|A|'#195#161'|b|B|e|'#195 +
      #169'|z|Z'#10),
    (Name: 'strings';
      Source: 'function t(...fs){ for (const f of fs) try { print(f, ''='', JSON.stringify(f())) } catch(e) { print(f, e' +
      '.name, e.message) } }'#10'for (let n of Object.getOwnPropertyNames(String.prototype)) { if (n==''length''' +
      '||n==''constructor'') continue; try { String.prototype[n].call(null, 1); print(n,''ok'') } catch(e) { pri' +
      'nt(n, e.message) } }'#10't(()=>String.fromCodePoint(-1),()=>String.fromCodePoint(1.5),()=>String.fromCode' +
      'Point(0x110000),()=>String.raw(),()=>String.raw({raw:[''a'',''b'',''c'']},1,2,3),()=>''a''.repeat(-1),()=' +
      '>''a''.repeat(Infinity),()=>''a''.repeat(2**30),()=>''a''.normalize(''x''),()=>''abc''.includes(/a/),()=>' +
      '''abc''.startsWith(/a/),()=>''abc''.endsWith(/a/),()=>''aba''.replaceAll(/a/,1),()=>''aba''.matchAll(/a/)' +
      ',()=>''aba''.replaceAll(''a'',"[$&$`$''$$$1]"),()=>''abc''.replace(''b'',(...a)=>JSON.stringify(a)),()=>''' +
      'a''.anchor(''"''),()=>''a''.link(''x''),()=>''a''.big(),()=>'''#196#176'''.toLowerCase().length,()=>'''#195 +
      #159#197#137'''.toUpperCase(),()=>'''#206#145#206#163' '#206#145#206#163#206#145'''.toLowerCase(),()=>''\u' +
      'd800a''.toWellFormed(),()=>''\ud800a''.isWellFormed(),()=>''abc''.at(-1),()=>''abc''.substr(-2,1),()=>''a' +
      '-b-c''.split(''-'',2),()=>''abc''.split(''''),()=>''''.split(''''),()=>''''.split(''a''),()=>''abc''.spli' +
      't(),()=>''  a\u00a0\ufeff\u180e''.trim().length,()=>''a''.localeCompare(''b''),()=>''a''.localeCompare(''' +
      'B''),()=>''r'#195#169'sum'#195#169'''.localeCompare(''resume''),()=>''x''.padStart(5,''ab''),()=>''x''.pa' +
      'dEnd(5),()=>''x''.padEnd(2**31),()=>String(Symbol(''q'')),()=>new String(''abc'')[1],()=>Object.getOwnPro' +
      'pertyNames(new String(''ab'')),()=>[...''a'#240#159#152#128'b''].length,()=>''a'#240#159#152#128'''.codeP' +
      'ointAt(1),()=>''\u1E9B\u0323''.normalize(''NFKC''),()=>''abcabc''.lastIndexOf(''c'',4),()=>''abc''.lastIn' +
      'dexOf(''c'',NaN),()=>''abc''.concat(1,null),()=>String.prototype.toString.call(1),()=>String.prototype.va' +
      'lueOf.call({}),()=>''''[Symbol.iterator]().next.call({}),()=>Object.prototype.toString.call(''''[Symbol.i' +
      'terator]()));'#10;
      Printed: 'anchor String.prototype.anchor called on null or undefined'#10'at String.prototype.at called on null or u' +
      'ndefined'#10'big String.prototype.big called on null or undefined'#10'blink String.prototype.blink called' +
      ' on null or undefined'#10'bold String.prototype.bold called on null or undefined'#10'charAt String.protot' +
      'ype.charAt called on null or undefined'#10'charCodeAt String.prototype.charCodeAt called on null or undef' +
      'ined'#10'codePointAt String.prototype.codePointAt called on null or undefined'#10'concat String.prototype' +
      '.concat called on null or undefined'#10'endsWith String.prototype.endsWith called on null or undefined'#10 +
      'fontcolor String.prototype.fontcolor called on null or undefined'#10'fontsize String.prototype.fontsize c' +
      'alled on null or undefined'#10'fixed String.prototype.fixed called on null or undefined'#10'includes Stri' +
      'ng.prototype.includes called on null or undefined'#10'indexOf String.prototype.indexOf called on null or ' +
      'undefined'#10'isWellFormed String.prototype.isWellFormed called on null or undefined'#10'italics String.p' +
      'rototype.italics called on null or undefined'#10'lastIndexOf String.prototype.lastIndexOf called on null ' +
      'or undefined'#10'link String.prototype.link called on null or undefined'#10'localeCompare String.prototyp' +
      'e.localeCompare called on null or undefined'#10'match String.prototype.match called on null or undefined'#10 +
      'matchAll String.prototype.matchAll called on null or undefined'#10'normalize String.prototype.normalize c' +
      'alled on null or undefined'#10'padEnd String.prototype.padEnd called on null or undefined'#10'padStart St' +
      'ring.prototype.padStart called on null or undefined'#10'repeat String.prototype.repeat called on null or ' +
      'undefined'#10'replace String.prototype.replace called on null or undefined'#10'replaceAll String.prototyp' +
      'e.replaceAll called on null or undefined'#10'search String.prototype.search called on null or undefined'#10 +
      'slice String.prototype.slice called on null or undefined'#10'small String.prototype.small called on null ' +
      'or undefined'#10'split String.prototype.split called on null or undefined'#10'strike String.prototype.str' +
      'ike called on null or undefined'#10'sub String.prototype.sub called on null or undefined'#10'substr Strin' +
      'g.prototype.substr called on null or undefined'#10'substring String.prototype.substring called on null or' +
      ' undefined'#10'sup String.prototype.sup called on null or undefined'#10'startsWith String.prototype.start' +
      'sWith called on null or undefined'#10'toString String.prototype.toString requires that ''this'' be a Stri' +
      'ng'#10'toWellFormed String.prototype.toWellFormed called on null or undefined'#10'trim String.prototype.t' +
      'rim called on null or undefined'#10'trimStart String.prototype.trimLeft called on null or undefined'#10't' +
      'rimLeft String.prototype.trimLeft called on null or undefined'#10'trimEnd String.prototype.trimRight call' +
      'ed on null or undefined'#10'trimRight String.prototype.trimRight called on null or undefined'#10'toLocale' +
      'LowerCase String.prototype.toLocaleLowerCase called on null or undefined'#10'toLocaleUpperCase String.pro' +
      'totype.toLocaleUpperCase called on null or undefined'#10'toLowerCase String.prototype.toLowerCase called ' +
      'on null or undefined'#10'toUpperCase String.prototype.toUpperCase called on null or undefined'#10'valueOf' +
      ' String.prototype.valueOf requires that ''this'' be a String'#10'()=>String.fromCodePoint(-1) RangeError ' +
      'Invalid code point -1'#10'()=>String.fromCodePoint(1.5) RangeError Invalid code point 1.5'#10'()=>String.' +
      'fromCodePoint(0x110000) RangeError Invalid code point 1114112'#10'()=>String.raw() TypeError Cannot conve' +
      'rt undefined or null to object'#10'()=>String.raw({raw:[''a'',''b'',''c'']},1,2,3) = "a1b2c"'#10'()=>''a''' +
      '.repeat(-1) RangeError Invalid count value: -1'#10'()=>''a''.repeat(Infinity) RangeError Invalid count va' +
      'lue: Infinity'#10'()=>''a''.repeat(2**30) RangeError Invalid string length'#10'()=>''a''.normalize(''x'')' +
      ' RangeError The normalization form should be one of NFC, NFD, NFKC, NFKD.'#10'()=>''abc''.includes(/a/) T' +
      'ypeError First argument to String.prototype.includes must not be a regular expression'#10'()=>''abc''.sta' +
      'rtsWith(/a/) TypeError First argument to String.prototype.startsWith must not be a regular expression'#10 +
      '()=>''abc''.endsWith(/a/) TypeError First argument to String.prototype.endsWith must not be a regular exp' +
      'ression'#10'()=>''aba''.replaceAll(/a/,1) TypeError String.prototype.replaceAll called with a non-global ' +
      'RegExp argument'#10'()=>''aba''.matchAll(/a/) TypeError String.prototype.matchAll called with a non-globa' +
      'l RegExp argument'#10'()=>''aba''.replaceAll(''a'',"[$&$`$''$$$1]") = "[aba$$1]b[aab$$1]"'#10'()=>''abc''' +
      '.replace(''b'',(...a)=>JSON.stringify(a)) = "a[\"b\",1,\"abc\"]c"'#10'()=>''a''.anchor(''"'') = "<a name=' +
      '\"&quot;\">a</a>"'#10'()=>''a''.link(''x'') = "<a href=\"x\">a</a>"'#10'()=>''a''.big() = "<big>a</big>"'#10 +
      '()=>'''#196#176'''.toLowerCase().length = 2'#10'()=>'''#195#159#197#137'''.toUpperCase() = "SS'#202#188'N' +
      '"'#10'()=>'''#206#145#206#163' '#206#145#206#163#206#145'''.toLowerCase() = "'#206#177#207#130' '#206#177 +
      #207#131#206#177'"'#10'()=>''\ud800a''.toWellFormed() = "'#239#191#189'a"'#10'()=>''\ud800a''.isWellFormed' +
      '() = false'#10'()=>''abc''.at(-1) = "c"'#10'()=>''abc''.substr(-2,1) = "b"'#10'()=>''a-b-c''.split(''-'',' +
      '2) = ["a","b"]'#10'()=>''abc''.split('''') = ["a","b","c"]'#10'()=>''''.split('''') = []'#10'()=>''''.spl' +
      'it(''a'') = [""]'#10'()=>''abc''.split() = ["abc"]'#10'()=>''  a\u00a0\ufeff\u180e''.trim().length = 4'#10 +
      '()=>''a''.localeCompare(''b'') = -1'#10'()=>''a''.localeCompare(''B'') = -1'#10'()=>''r'#195#169'sum'#195 +
      #169'''.localeCompare(''resume'') = 1'#10'()=>''x''.padStart(5,''ab'') = "ababx"'#10'()=>''x''.padEnd(5) =' +
      ' "x    "'#10'()=>''x''.padEnd(2**31) RangeError Invalid string length'#10'()=>String(Symbol(''q'')) = "Sy' +
      'mbol(q)"'#10'()=>new String(''abc'')[1] = "b"'#10'()=>Object.getOwnPropertyNames(new String(''ab'')) = ["' +
      '0","1","length"]'#10'()=>[...''a'#240#159#152#128'b''].length = 3'#10'()=>''a'#240#159#152#128'''.codePoi' +
      'ntAt(1) = 128512'#10'()=>''\u1E9B\u0323''.normalize(''NFKC'') = "'#225#185#169'"'#10'()=>''abcabc''.lastI' +
      'ndexOf(''c'',4) = 2'#10'()=>''abc''.lastIndexOf(''c'',NaN) = 2'#10'()=>''abc''.concat(1,null) = "abc1null' +
      '"'#10'()=>String.prototype.toString.call(1) TypeError String.prototype.toString requires that ''this'' be' +
      ' a String'#10'()=>String.prototype.valueOf.call({}) TypeError String.prototype.valueOf requires that ''th' +
      'is'' be a String'#10'()=>''''[Symbol.iterator]().next.call({}) TypeError Method String Iterator.prototype' +
      '.next called on incompatible receiver #<Object>'#10'()=>Object.prototype.toString.call(''''[Symbol.iterat' +
      'or]()) = "[object String Iterator]"'#10));
