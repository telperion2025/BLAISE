{ Made by tools/scripts.py from tests/js and what V8 makes of it; do not edit. }
const
  kScripts: array[0..27] of TScriptCase = (
    (Name: 'accessors';
      Source: '// A place in a script that reads or writes remembers the getter or the setter of a prototype.'#10'functi' +
      'on read(o){ return o.x }'#10'function write(o, v){ o.x = v }'#10'class A { constructor(){ this.a = 1 } ge' +
      't x(){ return this.a } set x(v){ this.a = v * 2 } }'#10'class B extends A { constructor(){ super(); this.' +
      'b = 2 } }'#10'var a = new A, b = new B;'#10'for (var i = 0; i < 5; i++) { write(a, i); write(b, i + 10); ' +
      'print(read(a), read(b)) }'#10'// other functions'#10'Object.defineProperty(A.prototype, ''x'', { get(){ r' +
      'eturn ''new '' + this.a }, configurable: true });'#10'write(a, 100); print(read(a), read(b));'#10'(functi' +
      'on(){ ''use strict''; function w(o, v){ o.x = v } for (var i = 0; i < 3; i++) try { w(a, 1) } catch (e) {' +
      ' print(e.message) } })();'#10'Object.defineProperty(A.prototype, ''x'', { set(v){ this.a = ''set '' + v }' +
      ', configurable: true });'#10'for (var i = 0; i < 3; i++) print(read(a), read(b));'#10'write(a, 5); print(' +
      'a.a, read(a));'#10'// a value, and nothing at all'#10'Object.defineProperty(A.prototype, ''x'', { value: ' +
      '7, writable: true, configurable: true });'#10'print(read(a), read(b)); write(a, 8); print(read(a), read(b' +
      '), Object.keys(a));'#10'delete a.x; print(read(a)); delete A.prototype.x; print(read(a), read(b)); write(' +
      'b, 3); print(read(b), b.a);'#10'// one in between'#10'var top = { get y(){ return ''top'' }, set y(v){ pr' +
      'int(''top gets'', v) } };'#10'var middle = Object.create(top), low = Object.create(middle);'#10'function ' +
      'ry(o){ return o.y } function wy(o, v){ o.y = v }'#10'for (var i = 0; i < 3; i++) { print(ry(low)); wy(low' +
      ', i) }'#10'Object.defineProperty(middle, ''y'', { get(){ return ''middle'' }, set(v){ print(''middle gets' +
      ''', v) }, configurable: true });'#10'for (var i = 0; i < 3; i++) { print(ry(low)); wy(low, i) }'#10'delet' +
      'e middle.y; print(ry(low)); wy(low, 9);'#10'Object.setPrototypeOf(low, null); print(ry(low)); wy(low, 9);' +
      ' print(ry(low));'#10'// a prototype with a dictionary'#10'var many = {}; for (var i = 0; i < 1500; i++) m' +
      'any[''p'' + i] = i;'#10'Object.defineProperty(many, ''z'', { get(){ return this.q }, set(v){ this.q = v +' +
      ' 1 }, configurable: true });'#10'var m = Object.create(many); function rz(o){ return o.z }'#10'for (var i' +
      ' = 0; i < 4; i++) { m.z = i; print(rz(m)) }'#10'delete many.p3; many.other = 1; m.z = 20; print(rz(m)); d' +
      'elete many.z; print(rz(m)); m.z = 1; print(rz(m), Object.keys(m));'#10'// what a getter changes itself, w' +
      'hat it throws, and numbers and strings as this'#10'var odd = { get w(){ Object.defineProperty(odd, ''w'',' +
      ' { value: ''fixed'', configurable: true }); return ''first'' } };'#10'var o = Object.create(odd); for (va' +
      'r i = 0; i < 3; i++) print(o.w);'#10'class T { get bad(){ throw new TypeError(''no '' + this.n) } } var t' +
      ' = new T; t.n = 0;'#10'for (var i = 0; i < 3; i++) try { t.n = i; t.bad } catch (e) { print(e.message) }'#10 +
      'Object.defineProperty(Number.prototype, ''me'', { get(){ ''use strict''; return typeof this }, configurab' +
      'le: true });'#10'Object.defineProperty(String.prototype, ''me'', { get(){ return typeof this }, configura' +
      'ble: true });'#10'function me(v){ return v.me } for (var i = 0; i < 3; i++) print(me(i), me(''s'' + i), m' +
      'e(1.5));'#10'// a proxy among the prototypes'#10'var p = Object.create(new Proxy({}, { get(t, k, r){ retu' +
      'rn ''proxy '' + String(k) + (r === p) }, set(t, k, v){ print(''proxy set'', k, v); return true } }));'#10 +
      'for (var i = 0; i < 3; i++) { print(ry(p)); wy(p, i) }'#10;
      Printed: '0 20'#10'2 22'#10'4 24'#10'6 26'#10'8 28'#10'new 200 new 28'#10'new 2 new 28'#10'new 2 new 28'#10'new 2 n' +
      'ew 28'#10'set 5 new set 5'#10'7 7'#10'8 7 a,x'#10'7'#10'undefined undefined'#10'3 28'#10'top'#10'top gets' +
      ' 0'#10'top'#10'top gets 1'#10'top'#10'top gets 2'#10'middle'#10'middle gets 0'#10'middle'#10'middle gets ' +
      '1'#10'middle'#10'middle gets 2'#10'top'#10'top gets 9'#10'undefined'#10'9'#10'1'#10'2'#10'3'#10'4'#10'21'#10 +
      'undefined'#10'1 q,z'#10'first'#10'fixed'#10'fixed'#10'no 0'#10'no 1'#10'no 2'#10'number object number'#10 +
      'number object number'#10'number object number'#10'proxy ytrue'#10'proxy set y 0'#10'proxy ytrue'#10'proxy' +
      ' set y 1'#10'proxy ytrue'#10'proxy set y 2'#10),
    (Name: 'arguments';
      Source: 'function j(o){return JSON.stringify(o)}'#10'function f(a,b,c){ return arguments }'#10'var a=f(1,2,3); pri' +
      'nt(Object.keys(a), Object.getOwnPropertyNames(a)); for (var i in a) print(i);'#10'print(j(Object.entries(' +
      'a)), j(Object.values(a)), j(Object.getOwnPropertyDescriptors(a)));'#10'(function(x){ arguments[10]=0; var' +
      ' r=[]; for (var p in arguments) r.push(p); print(r, Object.keys(arguments), j(arguments)) })(0);'#10'(fun' +
      'ction(x,y,z){ delete arguments[1]; print(j(arguments), Object.keys(arguments)); y=5; arguments[1]=7; prin' +
      't(y, j(arguments)); x=9; print(arguments[0]); arguments[0]=3; print(x) })(1,2,3);'#10'(function(x){ Objec' +
      't.defineProperty(arguments,''0'',{value:10,configurable:false}); print(j(Object.getOwnPropertyDescriptor(' +
      'arguments,''0'')), x); arguments[0]=1; print(x, j(Object.getOwnPropertyDescriptor(arguments,''0''))) })(1' +
      ');'#10'(function(x){ Object.defineProperty(arguments,''0'',{value:10,writable:false}); x=4; print(argumen' +
      'ts[0],x, j(Object.getOwnPropertyDescriptor(arguments,''0''))); })(1);'#10'(function(x){ Object.defineProp' +
      'erty(arguments,''0'',{enumerable:false}); x=4; print(arguments[0],x, j(Object.getOwnPropertyDescriptor(ar' +
      'guments,''0'')), Object.keys(arguments)); })(1);'#10'(function(x){ Object.defineProperty(arguments,''0'',' +
      '{get(){return 7}}); x=4; print(arguments[0],x, Object.keys(arguments)); })(1);'#10'(function(x,y){ Object' +
      '.freeze(arguments); x=4; print(arguments[0],x, Object.isFrozen(arguments), j(Object.getOwnPropertyDescrip' +
      'tors(arguments))); })(1,2);'#10'(function(x,y){ Object.seal(arguments); x=4; print(arguments[0],x, Object' +
      '.isSealed(arguments), j(Object.getOwnPropertyDescriptors(arguments))); })(1,2);'#10'(function(x,y){ Objec' +
      't.preventExtensions(arguments); x=4; arguments[5]=1; print(arguments[0],x, Object.isSealed(arguments), j(' +
      'Object.getOwnPropertyDescriptors(arguments))); })(1,2);'#10'(function(x,y){ arguments.length=1; print([].' +
      'concat(arguments).length, Array.from(arguments), [...arguments]); arguments[Symbol.isConcatSpreadable]=tr' +
      'ue; print(j([].concat(arguments))); arguments.length=5; print(j([0].concat(arguments,[1]))); })(1,2,3);'#10 +
      '(function(x,y){ print([].slice.call(arguments,1), [].reverse.call(arguments), x, y, [].shift.call(argumen' +
      'ts), arguments.length, x, y, [].push.call(arguments, 8), j(arguments), [].splice.call(arguments,0,1), j(a' +
      'rguments),x,y,[].sort.call(arguments)[0], [].indexOf.call(arguments,8),[].includes.call(arguments,undefin' +
      'ed)); })(1,2,3);'#10'(function(x){ x=2; print(arguments.length, j(arguments), 0 in arguments, 1 in argume' +
      'nts, arguments.hasOwnProperty(0)) })();'#10'var arr=[]; Object.defineProperty(arr,''length'',{value:3,wri' +
      'table:false}); function st(a,i,v){a[i]=v} st(arr,3,1); st(arr,0,1); print(arr.length, j(arr)); st("x",0,0' +
      '); st(arr,3,1); st(arr,0,2);print(j(arr)); '#10'(function(){''use strict''; try{ arr[3]=1 }catch(e){print' +
      '(e)} try{ arr.push(1) }catch(e){print(e)} try{ Array.prototype.push.call(arr)}catch(e){print(e)} })();'#10 +
      'var g=Object.getPrototypeOf(function*(){}); print(j(Object.getOwnPropertyDescriptor(g,''constructor'')));' +
      ' print(j(Object.getOwnPropertyDescriptor(Object.getPrototypeOf(async function*(){}),''constructor'')),j(O' +
      'bject.getOwnPropertyDescriptor(Object.getPrototypeOf(async function(){}),''constructor'')),j(Object.getOw' +
      'nPropertyDescriptor(g.prototype,''constructor'').writable));'#10'var ct=0; "ABC".replace(/(.)/g, function' +
      '(m){ print(RegExp.lastMatch, RegExp.$1, RegExp.leftContext, ++ct) }); "xyz".replace(/y/, function(m){ /q/' +
      '.exec(''q''); print(RegExp.lastMatch, RegExp.leftContext) }); print(RegExp.lastMatch);'#10'print([''1''].' +
      'map((x)=>x).length, ''I''.toLocaleLowerCase(''tr''), ''i''.toLocaleUpperCase(''tr''), '''#196#176'''.toLo' +
      'werCase().length); try{ ''x''.toLocaleUpperCase(''invalid locale'') } catch(e){print(e)} try{ ''x''.toLoc' +
      'aleUpperCase(5) } catch(e){print(e)}'#10'try { [].concat.call(1) ; var q=[1],w=[]; q.__defineGetter__(0,f' +
      'unction(){ w.length=0xffffffff}); print(q.concat(w).length) }catch(e){print(e)}'#10'try { new DataView(ne' +
      'w ArrayBuffer(64),0,{valueOf(){return 3}}); let ab=new ArrayBuffer(64); new DataView(ab,0,{valueOf(){ab.t' +
      'ransfer(); return 3}}) }catch(e){print(e)}'#10'var d=Object.getOwnPropertyDescriptor(Function.prototype,"' +
      'arguments"),c=Object.getOwnPropertyDescriptor(Function.prototype,"caller"); print(d.get===d.set,d.get===c' +
      '.get,d.get,d.set,d.get.name,d.set.name,d.get.length,d.enumerable,d.configurable,c.get.name);for(let o of ' +
      '[undefined,{},Math.sin,class{},function(){},()=>1,async()=>1,function*(){},{m(){}}.m,f=>1,function(){"use' +
      ' strict"},(function(){}).bind()]) {let r=[];for(let q of [d.get,d.set,c.get,c.set]) try{r.push(q.call(o))' +
      '}catch(e){r.push(e.message.slice(0,20))} print(r.join())}'#10;
      Printed: '0,1,2 0,1,2,length,callee'#10'0'#10'1'#10'2'#10'[["0",1],["1",2],["2",3]] [1,2,3] {"0":{"value":1,"writab' +
      'le":true,"enumerable":true,"configurable":true},"1":{"value":2,"writable":true,"enumerable":true,"configu' +
      'rable":true},"2":{"value":3,"writable":true,"enumerable":true,"configurable":true},"length":{"value":3,"w' +
      'ritable":true,"enumerable":false,"configurable":true},"callee":{"writable":true,"enumerable":false,"confi' +
      'gurable":true}}'#10'0,10 0,10 {"0":0,"10":0}'#10'{"0":1,"2":3} 0,2'#10'5 {"0":1,"1":7,"2":3}'#10'9'#10'3'#10 +
      '{"value":10,"writable":true,"enumerable":true,"configurable":false} 10'#10'1 {"value":1,"writable":true,"' +
      'enumerable":true,"configurable":false}'#10'10 4 {"value":10,"writable":false,"enumerable":true,"configura' +
      'ble":true}'#10'4 4 {"value":4,"writable":true,"enumerable":false,"configurable":true} '#10'7 4 0'#10'1 4 ' +
      'true {"0":{"value":1,"writable":false,"enumerable":true,"configurable":false},"1":{"value":2,"writable":f' +
      'alse,"enumerable":true,"configurable":false},"length":{"value":2,"writable":false,"enumerable":false,"con' +
      'figurable":false},"callee":{"writable":false,"enumerable":false,"configurable":false}}'#10'4 4 true {"0":' +
      '{"value":4,"writable":true,"enumerable":true,"configurable":false},"1":{"value":2,"writable":true,"enumer' +
      'able":true,"configurable":false},"length":{"value":2,"writable":true,"enumerable":false,"configurable":fa' +
      'lse},"callee":{"writable":true,"enumerable":false,"configurable":false}}'#10'4 4 false {"0":{"value":4,"w' +
      'ritable":true,"enumerable":true,"configurable":true},"1":{"value":2,"writable":true,"enumerable":true,"co' +
      'nfigurable":true},"length":{"value":2,"writable":true,"enumerable":false,"configurable":true},"callee":{"' +
      'writable":true,"enumerable":false,"configurable":true}}'#10'1 1 1'#10'[1]'#10'[0,1,2,3,null,null,1]'#10'2' +
      ',3 [object Arguments] 3 2 3 2 2 1 3 {"0":2,"1":1,"2":8} 2 {"0":1,"1":8} 1 8 1 1 false'#10'0 {} false fals' +
      'e false'#10'3 [1,null,null]'#10'[2,null,null]'#10'TypeError: Cannot assign to read only property ''length' +
      ''' of object ''[object Array]'''#10'TypeError: Cannot assign to read only property ''length'' of object ''' +
      '[object Array]'''#10'TypeError: Cannot assign to read only property ''length'' of object ''[object Array]' +
      ''''#10'{"writable":false,"enumerable":false,"configurable":true}'#10'{"writable":false,"enumerable":false' +
      ',"configurable":true} {"writable":false,"enumerable":false,"configurable":true} false'#10'C C AB 1'#10'C ' +
      'C AB 2'#10'C C AB 3'#10'q '#10'q'#10'1 '#196#177' '#196#176' 2'#10'RangeError: Invalid language tag: inva' +
      'lid locale'#10'4294967295'#10'TypeError: Cannot perform DataView constructor on a detached ArrayBuffer'#10 +
      'false false function get arguments() { [native code] } function set arguments() { [native code] } get arg' +
      'uments set arguments 0 false true get caller'#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''call' +
      'er'', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''calle' +
      'r'', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''caller' +
      ''', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''caller''' +
      ', ''callee'', ,''caller'', ''callee'', '#10',,,'#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''c' +
      'aller'', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''ca' +
      'ller'', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''cal' +
      'ler'', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''call' +
      'er'', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''calle' +
      'r'', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''caller' +
      ''', ''callee'', ,''caller'', ''callee'', '#10'''caller'', ''callee'', ,''caller'', ''callee'', ,''caller''' +
      ', ''callee'', ,''caller'', ''callee'', '#10),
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
    (Name: 'async_stacks';
      Source: 'async function a1(){ await 1; return new Error(''a1'').stack } async function a2(){ return await a1() } a' +
      'sync function a3(){ return await a2() }'#10'a3().then(print);'#10'(async function(){ await Promise.all([1' +
      ', a3x()]) })().catch(e=>print(e.stack));'#10'async function a3x(){ await 1; throw new Error(''in all'') }' +
      #10'(async function f(){ await Promise.any([1, 2, (async function g(){ await 1; print(new Error(''in any''' +
      ').stack) })()]) })();'#10'(async function f(){ await Promise.allSettled([(async function g(){ await 1; pr' +
      'int(new Error(''in settled'').stack) })()]) })();'#10'async function* ag(){ await 1; yield new Error(''ag' +
      ''').stack; yield* ag2() } async function* ag2(){ await 2; yield new Error(''ag2'').stack }'#10'(async fun' +
      'ction loop(){ for await (const x of ag()) print(x) })();'#10'Promise.resolve(1).then(function t(){ print(' +
      'new Error(''then'').stack) }).then(()=>{ throw new Error(''x'') }).catch(e=>print(e.stack));'#10'class K ' +
      '{ async m(){ await 0; print(new Error(''m'').stack) } } (async()=>{ await new K().m() })();'#10'(async fu' +
      'nction(){ await a1().then(x=>{print(new Error(''chain'').stack)}) })();'#10'(async function(){ await new ' +
      'Promise(r=>r(a1())) })();'#10;
      Printed: 'Error: in any'#10'    at g (async_stacks.js:5:83)'#10'    at async Promise.any (index 2)'#10'    at async' +
      ' f (async_stacks.js:5:22)'#10'Error: in settled'#10'    at g (async_stacks.js:6:84)'#10'    at async Prom' +
      'ise.allSettled (index 0)'#10'    at async f (async_stacks.js:6:22)'#10'Error: then'#10'    at t (async_st' +
      'acks.js:9:45)'#10'Error: m'#10'    at K.m (async_stacks.js:10:37)'#10'    at async async_stacks.js:10:75'#10 +
      'Error: chain'#10'    at async_stacks.js:11:46'#10'    at async async_stacks.js:11:20'#10'Error: ag'#10'  ' +
      '  at ag (async_stacks.js:7:38)'#10'    at async loop (async_stacks.js:8:42)'#10'Error: x'#10'    at async' +
      '_stacks.js:9:90'#10'Error: a1'#10'    at a1 (async_stacks.js:1:38)'#10'    at async a2 (async_stacks.js:1' +
      ':90)'#10'    at async a3 (async_stacks.js:1:131)'#10'Error: in all'#10'    at a3x (async_stacks.js:4:38)'#10 +
      '    at async Promise.all (index 1)'#10'    at async async_stacks.js:3:20'#10'Error: ag2'#10'    at ag2 (a' +
      'sync_stacks.js:7:114)'#10'    at async ag (async_stacks.js:7:61)'#10'    at async loop (async_stacks.js:8' +
      ':42)'#10),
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
    (Name: 'calendars';
      Source: '// all calendars, with days, additions and differences by chance'#10'let s = 12345n; const R = n => { s =' +
      ' (s * 1103515245n + 12345n) % 2147483648n; return Number((s >> 12n) % BigInt(n)); };'#10'const cals = [''' +
      'iso8601'',''buddhist'',''chinese'',''coptic'',''dangi'',''ethiopic'',''ethioaa'',''gregory'',''hebrew'',''' +
      'indian'',''islamic-civil'',''islamic-tbla'',''islamic-umalqura'',''japanese'',''persian'',''roc''];'#10'c' +
      'onst epoch = Temporal.PlainDate.from(''1970-01-01'');'#10'const day = () => { const k = R(4); return k ==' +
      ' 0 ? R(500000) * 390 - 97500000 : k == 1 ? R(500000) - 250000 : R(60000) - 20000; };'#10'const T = f => {' +
      ' try { return f() } catch (e) { return ''error'' } };'#10'const ds = d => d.withCalendar(''iso8601'').sin' +
      'ce(epoch).days;'#10'const units = [''day'',''week'',''month'',''year''];'#10'for (const c of cals) {'#10' ' +
      'let sum = 0;'#10' for (let i = 0; i < 100; i++) {'#10'  const a = day(), b = a + (R(2) ? R(3000) - 1500 :' +
      ' R(200000) - 100000);'#10'  const d = epoch.add({days: a}).withCalendar(c);'#10'  let o = [c, a, d.year, ' +
      'd.month, d.day, d.monthCode, d.daysInMonth, d.daysInYear, d.dayOfYear, d.monthsInYear, d.inLeapYear, d.er' +
      'a ?? ''-'', d.eraYear ?? 0].join('' '');'#10'  const y = R(41) - 20, m = R(61) - 30, w = R(11) - 5, dd = ' +
      'R(201) - 100, g = R(2);'#10'  const sg = x => g ? Math.abs(x) : -Math.abs(x);'#10'  const f = R(2);'#10' ' +
      ' o += '' | '' + T(() => ds(d.add({years: sg(y), months: sg(m), weeks: sg(w), days: sg(dd)}, {overflow: f ' +
      '? ''reject'' : ''constrain''})));'#10'  const u = R(4);'#10'  o += '' | '' + T(() => { const e = epoch.ad' +
      'd({days: b}).withCalendar(c); const r = d.until(e, {largestUnit: units[u]}); return [r.years, r.months, r' +
      '.weeks, r.days].join('' '') });'#10'  const mc = R(14), l = R(4) == 0, q = 1 + R(31), yy = d.year + R(7) ' +
      '- 3;'#10'  o += '' | '' + T(() => ds(Temporal.PlainDate.from({calendar: c, year: yy, monthCode: ''M'' + S' +
      'tring(mc).padStart(2, ''0'') + (l ? ''L'' : ''''), day: q}, {overflow: f ? ''reject'' : ''constrain''})))' +
      ';'#10'  o += '' | '' + T(() => { const x = Temporal.PlainMonthDay.from({calendar: c, monthCode: ''M'' + S' +
      'tring(mc).padStart(2, ''0'') + (l ? ''L'' : ''''), day: q}, {overflow: f ? ''reject'' : ''constrain''}); ' +
      'return x.toString().slice(0, 10) });'#10'  if (i < 8) print(o);'#10'  for (const x of o) sum = (sum * 31 ' +
      '+ x.charCodeAt(0)) % 1000000007;'#10' }'#10' print(c, sum);'#10'}'#10;
      Printed: 'iso8601 -90190 1723 1 26 M01 31 365 26 12 false - 0 | -86913 | 0 0 0 477 | -89431 | 02-23'#10'iso8601 169' +
      '729 2434 9 14 M09 30 365 257 12 false - 0 | 170060 | 0 0 0 -17410 | error | error'#10'iso8601 1603 1974 5' +
      ' 23 M05 31 365 143 12 false - 0 | 6111 | 0 0 4116 4 | error | error'#10'iso8601 -1357 1966 4 15 M04 30 36' +
      '5 105 12 false - 0 | 3144 | 0 0 9562 6 | error | error'#10'iso8601 -79971840 -216986 7 17 M07 31 365 198 ' +
      '12 false - 0 | -79974583 | 0 0 -4143 -4 | error | error'#10'iso8601 -238943 1315 10 19 M10 31 365 292 12 ' +
      'false - 0 | -246096 | 0 0 -2332 0 | error | error'#10'iso8601 550 1971 7 5 M07 31 365 186 12 false - 0 | ' +
      '3287 | 0 0 0 35150 | 676 | 11-08'#10'iso8601 35830 2068 2 6 M02 29 366 37 12 true - 0 | 33572 | 242 9 0 1' +
      '1 | error | error'#10'iso8601 34203182'#10'buddhist -1827 2507 12 31 M12 31 366 366 12 true be 2507 | -77' +
      '31 | 0 0 0 -96763 | error | error'#10'buddhist 23234 2576 8 12 M08 31 365 224 12 false be 2576 | 19452 | ' +
      '0 0 -7755 -4 | error | error'#10'buddhist 23450 2577 3 16 M03 31 365 75 12 false be 2577 | 19080 | 0 1 0 ' +
      '27 | error | error'#10'buddhist 90631710 250654 3 13 M03 31 365 72 12 false be 250654 | 90625146 | 0 0 -6' +
      '9 0 | 90631296 | 1972-01-23'#10'buddhist -16563 2467 8 27 M08 31 366 240 12 true be 2467 | -23631 | 0 -7 ' +
      '0 -23 | error | error'#10'buddhist -41795130 -111919 10 28 M10 31 365 301 12 false be -111919 | -41798803' +
      ' | 204 0 0 10 | -41794327 | 1972-01-08'#10'buddhist -522 2511 7 28 M07 31 366 210 12 true be 2511 | 3662 ' +
      '| 0 0 0 0 | -1482 | 1972-12-11'#10'buddhist -17124 2466 2 13 M02 28 365 44 12 false be 2466 | -25010 | 0 ' +
      '11 0 24 | -16940 | 1972-08-16'#10'buddhist 910812406'#10'chinese 211268 2548 4 30 M04 30 355 119 12 false' +
      ' - 0 | error | 0 0 0 721 | 210827 | 1972-03-16'#10'chinese 32108 2057 11 3 M11 30 354 298 12 false - 0 | ' +
      '28821 | 0 -2299 0 -5 | 31375 | 1972-11-13'#10'chinese 2267 1976 2 17 M02 30 384 47 13 true - 0 | 4985 | 3' +
      '2 5 0 21 | 1774 | 1972-11-02'#10'chinese 18759 2021 4 1 M04 29 354 90 12 false - 0 | 12353 | 0 0 -1398 -2' +
      ' | 18376 | 1972-05-14'#10'chinese -21240570 -56185 3 9 M03 30 354 68 12 false - 0 | -21235320 | 0 4 0 3 |' +
      ' error | error'#10'chinese -12666 1935 3 27 M03 30 354 85 12 false - 0 | -19046 | 0 16 0 23 | -12097 | 19' +
      '72-11-10'#10'chinese 67204410 185969 4 19 M04 29 355 108 12 false - 0 | 67198956 | 0 0 -585 -2 | 67203868' +
      ' | 1972-12-14'#10'chinese 16492 2015 1 8 M01 29 354 8 12 false - 0 | 20996 | 0 0 13026 0 | 15743 | 1972-0' +
      '2-11'#10'chinese 10906264'#10'coptic 11512 1717 11 2 M11 30 365 302 13 false am 1717 | 5410 | 1 9 0 22 | ' +
      '11121 | 1972-06-13'#10'coptic 159416 2122 10 10 M10 30 365 280 13 false am 2122 | 154705 | 0 787 0 20 | e' +
      'rror | error'#10'coptic -1508 1682 3 6 M03 30 365 66 13 false am 1682 | -3968 | 0 0 19 0 | -321 | 1972-02' +
      '-15'#10'coptic -245087 1015 4 19 M04 30 366 109 13 true am 1015 | -251082 | 0 0 0 13863 | error | error'#10 +
      'coptic 210968 2263 12 2 M12 30 366 332 13 true am 2263 | 205341 | 0 0 159 3 | 211662 | 1972-07-02'#10'cop' +
      'tic 13299 1722 9 23 M09 30 365 263 13 false am 1722 | 14792 | -257 -1 0 -26 | error | error'#10'coptic -1' +
      '84602 1180 11 27 M11 30 365 327 13 false am 1180 | -177447 | 0 0 -4389 -2 | error | error'#10'coptic -196' +
      '023 1149 8 19 M08 30 365 229 13 false am 1149 | -193643 | 0 0 0 -18935 | error | error'#10'coptic 5320549' +
      '43'#10'dangi 215142 2558 12 6 M12 30 355 331 12 false - 0 | 219818 | 0 0 -164 -1 | error | 1963-06-15'#10 +
      'dangi -8902 1945 7 11 M07 29 354 187 12 false - 0 | -16485 | 0 1712 0 22 | error | error'#10'dangi 6608 1' +
      '987 13 17 M12 30 385 372 13 true - 0 | 1121 | 0 978 0 19 | 5386 | 1972-10-12'#10'dangi -7546 1949 4 8 M04' +
      ' 30 384 97 13 true - 0 | -8297 | 0 0 -8595 -4 | -7516 | 1972-06-18'#10'dangi 68586 2157 9 10 M09 29 354 2' +
      '46 12 false - 0 | 73225 | 0 0 0 -28788 | error | error'#10'dangi 20587 2026 3 28 M03 30 355 87 12 false -' +
      ' 0 | 24805 | 0 1118 0 6 | error | 1968-09-04'#10'dangi -7513 1949 5 11 M05 29 384 130 13 true - 0 | -9188' +
      ' | 0 0 0 1244 | error | 1971-07-02'#10'dangi 41458 2083 5 21 M05 30 354 139 12 false - 0 | 35792 | 0 0 10' +
      '4 1 | 41949 | 1972-11-15'#10'dangi 336476230'#10'ethiopic -42093090 -113283 9 19 M09 30 365 259 13 false ' +
      'aa -107783 | -42095162 | 0 0 0 -47215 | error | error'#10'ethiopic -11563 1930 8 28 M08 30 365 238 13 fal' +
      'se am 1930 | -14763 | 0 0 -9573 0 | error | error'#10'ethiopic -18715 1911 1 26 M01 30 366 26 13 true am ' +
      '1911 | -23636 | 0 0 0 130 | -17422 | 1972-04-21'#10'ethiopic 16678 2007 12 25 M12 30 366 355 13 true am 2' +
      '007 | 8839 | 0 0 -12515 -5 | error | error'#10'ethiopic -17893 1913 4 27 M04 30 365 117 13 false am 1913 ' +
      '| -21266 | 0 9 0 19 | -16580 | 1972-08-10'#10'ethiopic 225178 2578 10 27 M10 30 365 297 13 false am 2578 ' +
      '| 229085 | -136 -3 0 -13 | 225764 | 1972-02-10'#10'ethiopic 4541 1974 10 1 M10 30 365 271 13 false am 197' +
      '4 | -1164 | 2 6 0 1 | error | error'#10'ethiopic 189412 2480 11 25 M11 30 365 325 13 false am 2480 | 1812' +
      '78 | 0 0 98 3 | error | error'#10'ethiopic 670246126'#10'ethioaa 108649 7759 10 13 M10 30 366 283 13 true' +
      ' aa 7759 | 100991 | 0 0 0 -365 | 107464 | 1972-03-22'#10'ethioaa 21781 7521 12 14 M12 30 365 344 13 false' +
      ' aa 7521 | 18855 | 0 0 -121 0 | error | error'#10'ethioaa 14357 7501 8 15 M08 30 365 225 13 false aa 7501' +
      ' | 14815 | 0 0 0 85067 | 15199 | 1972-08-13'#10'ethioaa -12549 7427 12 18 M12 30 366 348 13 true aa 7427 ' +
      '| -20325 | 101 10 0 2 | error | error'#10'ethioaa 29021 7541 10 9 M10 30 365 279 13 false aa 7541 | 35556' +
      ' | -1 -7 0 -25 | error | error'#10'ethioaa -3939780 -3325 10 15 M10 30 366 285 13 true aa -3325 | -393460' +
      '2 | -2 0 0 -21 | -3939440 | 1972-05-27'#10'ethioaa -106209 7171 7 12 M07 30 366 192 13 true aa 7171 | -10' +
      '8170 | 0 0 0 151 | -105436 | 1972-05-02'#10'ethioaa -3964 7451 6 17 M06 30 366 167 13 true aa 7451 | erro' +
      'r | -184 -3 0 -3 | -4517 | 1972-08-20'#10'ethioaa 999401807'#10'gregory -11741 1937 11 9 M11 30 365 313 1' +
      '2 false ce 1937 | -17348 | 0 0 25 2 | -11038 | 1972-10-13'#10'gregory 36068 2068 10 1 M10 31 366 275 12 t' +
      'rue ce 2068 | 41589 | 0 0 -156 -1 | error | error'#10'gregory 13591 2007 3 19 M03 31 365 78 12 false ce 2' +
      '007 | 14779 | -2 -11 0 -23 | 13571 | 1972-02-27'#10'gregory 13981 2008 4 12 M04 30 366 103 12 true ce 200' +
      '8 | 20246 | 0 0 0 1163 | error | error'#10'gregory -217349 1374 12 2 M12 31 365 336 12 false ce 1374 | -2' +
      '24191 | 0 0 -8372 -5 | error | error'#10'gregory -3664 1959 12 21 M12 31 365 355 12 false ce 1959 | 3086 ' +
      '| 0 0 5206 4 | error | error'#10'gregory 36751 2070 8 15 M08 31 365 227 12 false ce 2070 | 34010 | 0 -703' +
      ' 0 -13 | 35955 | 1972-06-10'#10'gregory -55706 1817 6 26 M06 30 365 177 12 false ce 1817 | -52166 | 0 0 2' +
      '389 6 | -56134 | 1972-04-24'#10'gregory 304859605'#10'hebrew 205407 6292 9 14 M08 29 385 252 13 true am 6' +
      '292 | 201670 | 0 0 95 4 | 206048 | 1972-02-20'#10'hebrew 143624 6123 7 11 M07 30 354 188 12 false am 6123' +
      ' | 149068 | 0 -97 0 -6 | error | error'#10'hebrew -59220 5568 2 11 M02 30 355 41 12 false am 5568 | -6557' +
      '7 | 2 5 0 2 | -59368 | 1972-05-24'#10'hebrew -9232 5705 1 5 M01 30 355 5 12 false am 5705 | -1228 | 0 0 0' +
      ' 596 | -10169 | 1972-02-26'#10'hebrew 9485 5756 3 28 M03 30 355 88 12 false am 5756 | 11329 | 3 5 0 17 | ' +
      '9585 | 1972-03-25'#10'hebrew -4419 5718 3 3 M03 30 354 62 12 false am 5718 | -6837 | 0 -17 0 -24 | -4259 ' +
      '| 1972-04-29'#10'hebrew 11467 5761 9 3 M09 30 353 238 12 false am 5761 | 8624 | 0 0 189 4 | 11435 | 1972-' +
      '04-14'#10'hebrew -9382 5704 8 2 M08 29 354 209 12 false am 5704 | -4458 | 0 -15 0 -7 | error | error'#10'h' +
      'ebrew 349254588'#10'indian 21142 1949 8 29 M08 30 365 244 12 false shaka 1949 | 15913 | -106 -7 0 -17 | e' +
      'rror | error'#10'indian 74256000 205197 10 19 M10 30 365 294 12 false shaka 205197 | 74249642 | -40 -4 0 ' +
      '-20 | error | error'#10'indian 9523410 27965 12 28 M12 30 365 363 12 false shaka 27965 | 9522781 | 0 0 -7' +
      '344 0 | error | error'#10'indian 12706 1926 7 23 M07 30 366 209 12 true shaka 1926 | 18969 | 0 0 -179 -3 ' +
      '| 13718 | 1972-07-24'#10'indian -141177 1505 4 1 M04 31 365 93 12 false shaka 1505 | -135497 | 0 0 -361 -' +
      '6 | -140003 | 1972-09-08'#10'indian 4735 1904 9 28 M09 30 365 273 12 false shaka 1904 | 9306 | 0 2575 0 1' +
      '1 | 3590 | 1972-10-31'#10'indian 169341 2355 5 31 M05 31 365 154 12 false shaka 2355 | 161476 | 0 0 -1370' +
      '0 -5 | 169940 | 1972-04-12'#10'indian -88148580 -239451 3 1 M03 31 365 62 12 false shaka -239451 | -88147' +
      '929 | 0 0 0 1465 | -88148481 | 1972-08-29'#10'indian 149381454'#10'islamic-civil 19755 1445 7 22 M07 30 3' +
      '55 199 12 true ah 1445 | 23845 | 0 0 0 313 | 19397 | 1972-08-28'#10'islamic-civil 14075 1429 7 11 M07 30 ' +
      '354 188 12 false ah 1429 | 15554 | 0 -1566 0 -15 | error | error'#10'islamic-civil -5561 1374 2 13 M02 29' +
      ' 355 43 12 true ah 1374 | -703 | 0 24 0 13 | -5010 | 1972-10-11'#10'islamic-civil -82094220 -230275 3 9 M' +
      '03 30 355 68 12 true bh 230276 | -82095456 | 0 0 0 1220 | -82094399 | 1972-10-15'#10'islamic-civil -14533' +
      ' 1348 10 18 M10 29 354 284 12 false ah 1348 | -20739 | 2 7 0 19 | -14871 | 1972-12-11'#10'islamic-civil 2' +
      '6783 1465 5 21 M05 30 354 139 12 false ah 1465 | 23176 | 0 0 -12153 -2 | 26935 | 1972-12-02'#10'islamic-c' +
      'ivil -132990 1014 7 9 M07 30 355 186 12 true ah 1014 | -131239 | -102 -5 0 -2 | error | error'#10'islamic' +
      '-civil -215234 782 6 7 M06 29 355 155 12 true ah 782 | -222455 | 0 0 0 -1471 | -215998 | 1972-05-24'#10'i' +
      'slamic-civil 774181568'#10'islamic-tbla 25984 1463 2 20 M02 29 354 50 12 false ah 1463 | 29205 | 0 0 -137' +
      '37 -3 | error | error'#10'islamic-tbla -9838 1362 1 19 M01 30 354 19 12 false ah 1362 | -2770 | 0 1285 0 ' +
      '10 | -9563 | 1972-12-04'#10'islamic-tbla -4259 1377 10 16 M10 29 354 282 12 false ah 1377 | -5987 | 161 1' +
      '0 0 6 | -5542 | 1972-04-17'#10'islamic-tbla 34637070 99133 5 26 M05 30 355 144 12 true ah 99133 | 3463292' +
      '4 | 0 0 0 65383 | 34638107 | 1972-06-11'#10'islamic-tbla 136788 1775 10 26 M10 29 355 292 12 true ah 1775' +
      ' | 135917 | -2 -8 0 -2 | error | error'#10'islamic-tbla -37790 1283 3 3 M03 30 354 62 12 false ah 1283 | ' +
      '-32705 | 0 0 0 -304 | -38414 | 1972-07-10'#10'islamic-tbla -2823 1381 11 6 M11 30 354 301 12 false ah 138' +
      '1 | -6420 | 0 0 0 -284 | -2606 | 1972-07-27'#10'islamic-tbla -4998 1375 9 16 M09 30 354 252 12 false ah 1' +
      '375 | 772 | 0 760 0 2 | -3997 | 1972-08-22'#10'islamic-tbla 333764774'#10'islamic-umalqura 35551 1490 2 1' +
      '9 M02 30 354 48 12 false ah 1490 | 33961 | 190 0 0 19 | error | error'#10'islamic-umalqura -6950 1370 3 1' +
      '2 M03 29 355 71 12 true ah 1370 | -8975 | -2 0 0 -3 | -6880 | 1972-07-05'#10'islamic-umalqura 15128 1432 ' +
      '7 1 M07 29 354 179 12 false ah 1432 | 20271 | 0 -28 0 -27 | 16034 | 1972-03-08'#10'islamic-umalqura 26784' +
      ' 1465 5 22 M05 29 354 140 12 false ah 1465 | 27564 | 0 0 0 -920 | error | error'#10'islamic-umalqura -177' +
      '975 887 7 28 M07 30 354 205 12 false ah 887 | -179710 | 0 0 0 -1415 | error | error'#10'islamic-umalqura ' +
      '17129 1438 2 24 M02 29 354 54 12 false ah 1438 | 21504 | 30 5 0 25 | error | error'#10'islamic-umalqura 1' +
      '6611 1436 9 8 M09 29 354 244 12 false ah 1436 | 13965 | 0 1014 0 9 | error | error'#10'islamic-umalqura 1' +
      '0764 1420 3 8 M03 29 355 67 12 true ah 1420 | 5460 | -3 -3 0 -12 | 11830 | 1972-04-25'#10'islamic-umalqur' +
      'a 818837618'#10'japanese -47473530 -128009 11 22 M11 30 365 326 12 false bce 128010 | -47477345 | 0 0 -55' +
      '69 -2 | -47473374 | 1972-04-26'#10'japanese 18253560 51946 7 21 M07 31 365 202 12 false reiwa 49928 | 182' +
      '56835 | 188 3 0 23 | error | error'#10'japanese 19798 2024 3 16 M03 31 366 76 12 true reiwa 6 | 24068 | 1' +
      ' 1 0 28 | error | error'#10'japanese -93696720 -254563 2 4 M02 28 365 35 12 false bce 254564 | -93692857 ' +
      '| 0 0 -14069 -3 | -93696323 | 1972-03-08'#10'japanese 12321 2003 9 26 M09 30 365 269 12 false heisei 15 |' +
      ' 17951 | -60 -3 0 -8 | 13071 | 1972-10-15'#10'japanese 25840620 72719 3 21 M03 31 365 80 12 false reiwa 7' +
      '0701 | 25848799 | 0 -325 0 -16 | 25841947 | 1972-11-07'#10'japanese 24372 2036 9 23 M09 30 366 267 12 tru' +
      'e reiwa 18 | 22818 | 260 7 0 18 | 25065 | 1972-08-17'#10'japanese -145921 1570 6 26 M06 30 365 177 12 fal' +
      'se ce 1570 | -150924 | 0 18 0 18 | -145558 | 1972-06-24'#10'japanese 719326235'#10'persian -13444 1311 12' +
      ' 21 M12 29 365 357 12 false ap 1311 | -15652 | 0 0 -51 -1 | -13984 | 1972-09-18'#10'persian -13138 1312 1' +
      '0 22 M10 30 365 298 12 false ap 1312 | -10858 | 0 0 0 -1299 | -12372 | 1972-02-16'#10'persian 35880390 99' +
      '585 12 21 M12 29 365 357 12 false ap 99585 | 35883486 | 0 0 0 -93 | 35880743 | 1972-02-28'#10'persian 718' +
      '4 1368 6 11 M06 31 365 166 12 false ap 1368 | 13766 | 0 0 32 2 | 7459 | 1972-06-04'#10'persian -50976510 ' +
      '-138221 10 21 M10 30 365 297 12 false ap -138221 | -50968780 | 0 0 -13787 -2 | error | error'#10'persian ' +
      '5541 1363 12 13 M12 29 365 349 12 false ap 1363 | 3172 | 0 0 -126 -3 | error | error'#10'persian -4285 13' +
      '37 1 20 M01 31 366 20 12 true ap 1337 | -3602 | 0 29 0 16 | error | error'#10'persian 222316 1957 6 15 M0' +
      '6 31 365 170 12 false ap 1957 | 221750 | 0 0 133 6 | 222238 | 1972-06-20'#10'persian 409477966'#10'roc -2' +
      '6215020 -71716 9 18 M09 30 365 261 12 false broc 71717 | -26211282 | 0 0 0 1083 | error | error'#10'roc -' +
      '1119 55 12 9 M12 31 365 343 12 false roc 55 | -6851 | 0 0 0 -25374 | -924 | 1972-06-22'#10'roc -16257 14 ' +
      '6 29 M06 30 365 180 12 false roc 14 | -23323 | 146 9 0 16 | error | error'#10'roc -13249 22 9 23 M09 30 3' +
      '65 266 12 false roc 22 | -19922 | 0 0 0 69648 | error | error'#10'roc 10690 88 4 9 M04 30 365 99 12 false' +
      ' roc 88 | 4713 | 105 8 0 30 | 11872 | 1972-07-04'#10'roc 46198230 126545 6 16 M06 30 366 168 12 true roc ' +
      '126545 | 46199446 | 0 0 -7070 -2 | 46198499 | 1972-03-12'#10'roc 14722 99 4 23 M04 30 365 113 12 false ro' +
      'c 99 | 21832 | 1 1 0 16 | 14878 | 1972-09-26'#10'roc 19412 112 2 24 M02 28 365 55 12 false roc 112 | 2484' +
      '3 | 3 5 0 28 | 19782 | 1972-02-29'#10'roc 393085028'#10),
    (Name: 'call_sites';
      Source: 'Error.prepareStackTrace = function(e, sites){ return [this===Error, String(e), sites] };'#10'function d(s' +
      '){ var r=[]; for (var n of Object.getOwnPropertyNames(Object.getPrototypeOf(s))) if (n!=''constructor'') ' +
      '{ var v; try { v=s[n]() } catch(x){ v=''!''+x } r.push(n+''=''+(typeof v==''object''&&v?''obj'':typeof v=' +
      '=''function''?''fn ''+v.name:v)); } return r.join('' | '') }'#10'function show(st){ print(st[0],st[1],st[' +
      '2].length); for (var s of st[2]) print(''  ''+d(s)) }'#10'class A { constructor(){ this.e=new Error(''c''' +
      ').stack } m(){ return new Error(''m'').stack } static s(){ return new Error(''s'').stack} get g(){ return' +
      ' new Error(''g'').stack } i=new Error(''i'').stack }'#10'show(new A().e); show(new A().m()); show(A.s());' +
      ' show(new A().g); show(new A().i);'#10'var o={f:function(){return new Error(''f'').stack}, k(){ ''use str' +
      'ict''; return new Error(''k'').stack}}; show(o.f()); show(o.k()); show(o.f.call(null));'#10'show(eval(''n' +
      'ew Error("e").stack'')); show([1].map(o.f)[0]); show(new Function(''return new Error("F").stack'')());'#10 +
      'var P=Object.getPrototypeOf(o.f()[2][0]); print(Object.getOwnPropertyNames(P)); print(JSON.stringify(Obje' +
      'ct.getOwnPropertyDescriptor(P,''getThis'')));'#10'try{ P.getThis.call({}) }catch(e){ print(e) } try{ P.ge' +
      'tThis.call(1) }catch(e){ print(e) } try { new P.constructor } catch(e){print(e)} print(P.constructor.name' +
      ', Object.keys(o.f()[2][0]).length);'#10'Error.prepareStackTrace = function(e){ throw 5 }; try { new Error' +
      '(''z'').stack } catch(e){ print(''thrown'', e) }'#10'Error.prepareStackTrace = function(e){ return new Er' +
      'ror(''inner'').stack }; print(new Error(''z'').stack);'#10'Error.prepareStackTrace = 5; print(new Error(''' +
      'z'').stack); Error.prepareStackTrace=(e,s)=>s.length; var c={}; Error.captureStackTrace(c); print(c.stack' +
      ');'#10;
      Printed: 'true Error: c 2'#10'  getColumnNumber=33 | getEnclosingColumnNumber=11 | getEnclosingLineNumber=4 | getEv' +
      'alOrigin=undefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName=A | getLineNumbe' +
      'r=4 | getMethodName=null | getPosition=480 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.j' +
      's | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | ' +
      'getTypeName=null | isAsync=false | isConstructor=true | isEval=false | isNative=false | isPromiseAll=fals' +
      'e | isToplevel=false | toString=new A (call_sites.js:4:33)'#10'  getColumnNumber=6 | getEnclosingColumnNu' +
      'mber=1 | getEnclosingLineNumber=1 | getEvalOrigin=undefined | getFileName=call_sites.js | getFunction=und' +
      'efined | getFunctionName=null | getLineNumber=5 | getMethodName=null | getPosition=648 | getPromiseIndex=' +
      'null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd9' +
      '63aeea16cc4e4d78671fe | getThis=undefined | getTypeName=null | isAsync=false | isConstructor=false | isEv' +
      'al=false | isNative=false | isPromiseAll=false | isToplevel=true | toString=call_sites.js:5:6'#10'true Er' +
      'ror: m 2'#10'  getColumnNumber=68 | getEnclosingColumnNumber=56 | getEnclosingLineNumber=4 | getEvalOrigi' +
      'n=undefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName=m | getLineNumber=4 | g' +
      'etMethodName=m | getPosition=515 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js | getScr' +
      'iptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | getTypeNam' +
      'e=A | isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromiseAll=false | isToplev' +
      'el=false | toString=A.m (call_sites.js:4:68)'#10'  getColumnNumber=31 | getEnclosingColumnNumber=1 | getE' +
      'nclosingLineNumber=1 | getEvalOrigin=undefined | getFileName=call_sites.js | getFunction=undefined | getF' +
      'unctionName=null | getLineNumber=5 | getMethodName=null | getPosition=673 | getPromiseIndex=null | getScr' +
      'iptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4' +
      'd78671fe | getThis=undefined | getTypeName=null | isAsync=false | isConstructor=false | isEval=false | is' +
      'Native=false | isPromiseAll=false | isToplevel=true | toString=call_sites.js:5:31'#10'true Error: s 2'#10 +
      '  getColumnNumber=110 | getEnclosingColumnNumber=98 | getEnclosingLineNumber=4 | getEvalOrigin=undefined ' +
      '| getFileName=call_sites.js | getFunction=undefined | getFunctionName=s | getLineNumber=4 | getMethodName' +
      '=s | getPosition=557 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e' +
      '555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | getTypeName=A | isAsyn' +
      'c=false | isConstructor=false | isEval=false | isNative=false | isPromiseAll=false | isToplevel=false | t' +
      'oString=A.s (call_sites.js:4:110)'#10'  getColumnNumber=44 | getEnclosingColumnNumber=1 | getEnclosingLin' +
      'eNumber=1 | getEvalOrigin=undefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName' +
      '=null | getLineNumber=5 | getMethodName=null | getPosition=686 | getPromiseIndex=null | getScriptNameOrSo' +
      'urceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | ' +
      'getThis=undefined | getTypeName=null | isAsync=false | isConstructor=false | isEval=false | isNative=fals' +
      'e | isPromiseAll=false | isToplevel=true | toString=call_sites.js:5:44'#10'true Error: g 2'#10'  getColum' +
      'nNumber=148 | getEnclosingColumnNumber=132 | getEnclosingLineNumber=4 | getEvalOrigin=undefined | getFile' +
      'Name=call_sites.js | getFunction=undefined | getFunctionName=get g | getLineNumber=4 | getMethodName=g | ' +
      'getPosition=595 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e55588' +
      '0919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | getTypeName=A | isAsync=fal' +
      'se | isConstructor=false | isEval=false | isNative=false | isPromiseAll=false | isToplevel=false | toStri' +
      'ng=get g (call_sites.js:4:148)'#10'  getColumnNumber=63 | getEnclosingColumnNumber=1 | getEnclosingLineNu' +
      'mber=1 | getEvalOrigin=undefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName=nu' +
      'll | getLineNumber=5 | getMethodName=null | getPosition=705 | getPromiseIndex=null | getScriptNameOrSourc' +
      'eURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | get' +
      'This=undefined | getTypeName=null | isAsync=false | isConstructor=false | isEval=false | isNative=false |' +
      ' isPromiseAll=false | isToplevel=true | toString=call_sites.js:5:63'#10'true Error: i 3'#10'  getColumnNu' +
      'mber=173 | getEnclosingColumnNumber=171 | getEnclosingLineNumber=4 | getEvalOrigin=undefined | getFileNam' +
      'e=call_sites.js | getFunction=undefined | getFunctionName=<instance_members_initializer> | getLineNumber=' +
      '4 | getMethodName=null | getPosition=620 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js ' +
      '| getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | ge' +
      'tTypeName=A | isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromiseAll=false | ' +
      'isToplevel=false | toString=<instance_members_initializer> (call_sites.js:4:173)'#10'  getColumnNumber=22' +
      ' | getEnclosingColumnNumber=11 | getEnclosingLineNumber=4 | getEvalOrigin=undefined | getFileName=call_si' +
      'tes.js | getFunction=undefined | getFunctionName=A | getLineNumber=4 | getMethodName=null | getPosition=4' +
      '69 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a' +
      '8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | getTypeName=null | isAsync=false | isCon' +
      'structor=true | isEval=false | isNative=false | isPromiseAll=false | isToplevel=false | toString=new A (c' +
      'all_sites.js:4:22)'#10'  getColumnNumber=72 | getEnclosingColumnNumber=1 | getEnclosingLineNumber=1 | get' +
      'EvalOrigin=undefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName=null | getLine' +
      'Number=5 | getMethodName=null | getPosition=714 | getPromiseIndex=null | getScriptNameOrSourceURL=call_si' +
      'tes.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefin' +
      'ed | getTypeName=null | isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromiseAl' +
      'l=false | isToplevel=true | toString=call_sites.js:5:72'#10'true Error: f 2'#10'  getColumnNumber=28 | ge' +
      'tEnclosingColumnNumber=10 | getEnclosingLineNumber=6 | getEvalOrigin=undefined | getFileName=call_sites.j' +
      's | getFunction=fn f | getFunctionName=f | getLineNumber=6 | getMethodName=f | getPosition=753 | getPromi' +
      'seIndex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e' +
      '31fbfdd963aeea16cc4e4d78671fe | getThis=obj | getTypeName=Object | isAsync=false | isConstructor=false | ' +
      'isEval=false | isNative=false | isPromiseAll=false | isToplevel=false | toString=Object.f (call_sites.js:' +
      '6:28)'#10'  getColumnNumber=108 | getEnclosingColumnNumber=1 | getEnclosingLineNumber=1 | getEvalOrigin=u' +
      'ndefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName=null | getLineNumber=6 | g' +
      'etMethodName=null | getPosition=833 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js | get' +
      'ScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=obj | getTypeName=n' +
      'ull | isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromiseAll=false | isToplev' +
      'el=true | toString=call_sites.js:6:108'#10'true Error: k 2'#10'  getColumnNumber=77 | getEnclosingColumnN' +
      'umber=51 | getEnclosingLineNumber=6 | getEvalOrigin=undefined | getFileName=call_sites.js | getFunction=u' +
      'ndefined | getFunctionName=k | getLineNumber=6 | getMethodName=k | getPosition=802 | getPromiseIndex=null' +
      ' | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963ae' +
      'ea16cc4e4d78671fe | getThis=undefined | getTypeName=Object | isAsync=false | isConstructor=false | isEval' +
      '=false | isNative=false | isPromiseAll=false | isToplevel=false | toString=Object.k (call_sites.js:6:77)'#10 +
      '  getColumnNumber=121 | getEnclosingColumnNumber=1 | getEnclosingLineNumber=1 | getEvalOrigin=undefined |' +
      ' getFileName=call_sites.js | getFunction=undefined | getFunctionName=null | getLineNumber=6 | getMethodNa' +
      'me=null | getPosition=846 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash' +
      '=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | getTypeName=null ' +
      '| isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromiseAll=false | isToplevel=t' +
      'rue | toString=call_sites.js:6:121'#10'true Error: f 2'#10'  getColumnNumber=28 | getEnclosingColumnNumbe' +
      'r=10 | getEnclosingLineNumber=6 | getEvalOrigin=undefined | getFileName=call_sites.js | getFunction=fn f ' +
      '| getFunctionName=f | getLineNumber=6 | getMethodName=null | getPosition=753 | getPromiseIndex=null | get' +
      'ScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc' +
      '4e4d78671fe | getThis=obj | getTypeName=null | isAsync=false | isConstructor=false | isEval=false | isNat' +
      'ive=false | isPromiseAll=false | isToplevel=true | toString=f (call_sites.js:6:28)'#10'  getColumnNumber=' +
      '136 | getEnclosingColumnNumber=1 | getEnclosingLineNumber=1 | getEvalOrigin=undefined | getFileName=call_' +
      'sites.js | getFunction=undefined | getFunctionName=null | getLineNumber=6 | getMethodName=null | getPosit' +
      'ion=861 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636' +
      'b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=obj | getTypeName=null | isAsync=false | isCons' +
      'tructor=false | isEval=false | isNative=false | isPromiseAll=false | isToplevel=true | toString=call_site' +
      's.js:6:136'#10'true Error: e 2'#10'  getColumnNumber=1 | getEnclosingColumnNumber=1 | getEnclosingLineNum' +
      'ber=1 | getEvalOrigin=eval at <anonymous> (call_sites.js:7:6) | getFileName=undefined | getFunction=undef' +
      'ined | getFunctionName=eval | getLineNumber=1 | getMethodName=null | getPosition=0 | getPromiseIndex=null' +
      ' | getScriptNameOrSourceURL=undefined | getScriptHash=34d5f9d83e721f7f74b87230b287ef68549abf2e5f1a3477d10' +
      'c4361a39701a5 | getThis=obj | getTypeName=null | isAsync=false | isConstructor=false | isEval=true | isNa' +
      'tive=false | isPromiseAll=false | isToplevel=true | toString=eval (eval at <anonymous> (call_sites.js:7:6' +
      '), <anonymous>:1:1)'#10'  getColumnNumber=6 | getEnclosingColumnNumber=1 | getEnclosingLineNumber=1 | get' +
      'EvalOrigin=undefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName=null | getLine' +
      'Number=7 | getMethodName=null | getPosition=879 | getPromiseIndex=null | getScriptNameOrSourceURL=call_si' +
      'tes.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=obj | g' +
      'etTypeName=null | isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromiseAll=fals' +
      'e | isToplevel=true | toString=call_sites.js:7:6'#10'true Error: f 3'#10'  getColumnNumber=28 | getEnclos' +
      'ingColumnNumber=10 | getEnclosingLineNumber=6 | getEvalOrigin=undefined | getFileName=call_sites.js | get' +
      'Function=fn f | getFunctionName=f | getLineNumber=6 | getMethodName=null | getPosition=753 | getPromiseIn' +
      'dex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e31fb' +
      'fdd963aeea16cc4e4d78671fe | getThis=obj | getTypeName=null | isAsync=false | isConstructor=false | isEval' +
      '=false | isNative=false | isPromiseAll=false | isToplevel=true | toString=f (call_sites.js:6:28)'#10'  ge' +
      'tColumnNumber=null | getEnclosingColumnNumber=null | getEnclosingLineNumber=null | getEvalOrigin=undefine' +
      'd | getFileName=null | getFunction=undefined | getFunctionName=map | getLineNumber=null | getMethodName=m' +
      'ap | getPosition=0 | getPromiseIndex=null | getScriptNameOrSourceURL=null | getScriptHash= | getThis=unde' +
      'fined | getTypeName=Array | isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromi' +
      'seAll=false | isToplevel=false | toString=Array.map (<anonymous>)'#10'  getColumnNumber=46 | getEnclosing' +
      'ColumnNumber=1 | getEnclosingLineNumber=1 | getEvalOrigin=undefined | getFileName=call_sites.js | getFunc' +
      'tion=undefined | getFunctionName=null | getLineNumber=7 | getMethodName=null | getPosition=919 | getPromi' +
      'seIndex=null | getScriptNameOrSourceURL=call_sites.js | getScriptHash=730e555880919d636b879a8e129e8bf592e' +
      '31fbfdd963aeea16cc4e4d78671fe | getThis=undefined | getTypeName=null | isAsync=false | isConstructor=fals' +
      'e | isEval=false | isNative=false | isPromiseAll=false | isToplevel=true | toString=call_sites.js:7:46'#10 +
      'true Error: F 2'#10'  getColumnNumber=8 | getEnclosingColumnNumber=2 | getEnclosingLineNumber=1 | getEval' +
      'Origin=eval at <anonymous> (call_sites.js:7:65) | getFileName=undefined | getFunction=fn anonymous | getF' +
      'unctionName=eval | getLineNumber=3 | getMethodName=null | getPosition=32 | getPromiseIndex=null | getScri' +
      'ptNameOrSourceURL=undefined | getScriptHash=3419145f1a26b015ab1a6e0c6b9430aedaeba7b1461388ce2651e7f3fbaf0' +
      'ee8 | getThis=obj | getTypeName=null | isAsync=false | isConstructor=false | isEval=true | isNative=false' +
      ' | isPromiseAll=false | isToplevel=true | toString=eval (eval at <anonymous> (call_sites.js:7:65), <anony' +
      'mous>:3:8)'#10'  getColumnNumber=108 | getEnclosingColumnNumber=1 | getEnclosingLineNumber=1 | getEvalOri' +
      'gin=undefined | getFileName=call_sites.js | getFunction=undefined | getFunctionName=null | getLineNumber=' +
      '7 | getMethodName=null | getPosition=981 | getPromiseIndex=null | getScriptNameOrSourceURL=call_sites.js ' +
      '| getScriptHash=730e555880919d636b879a8e129e8bf592e31fbfdd963aeea16cc4e4d78671fe | getThis=obj | getTypeN' +
      'ame=null | isAsync=false | isConstructor=false | isEval=false | isNative=false | isPromiseAll=false | isT' +
      'oplevel=true | toString=call_sites.js:7:108'#10'constructor,getColumnNumber,getEnclosingColumnNumber,getE' +
      'nclosingLineNumber,getEvalOrigin,getFileName,getFunction,getFunctionName,getLineNumber,getMethodName,getP' +
      'osition,getPromiseIndex,getScriptNameOrSourceURL,getScriptHash,getThis,getTypeName,isAsync,isConstructor,' +
      'isEval,isNative,isPromiseAll,isToplevel,toString'#10'{"writable":false,"enumerable":false,"configurable":' +
      'false}'#10'TypeError: CallSite method getThis expects CallSite as receiver'#10'TypeError: Method getThis ' +
      'called on incompatible receiver 1'#10'Error: Not supported'#10'CallSite 0'#10'thrown 5'#10'Error: inner'#10 +
      '    at Error.prepareStackTrace (call_sites.js:11:47)'#10'    at call_sites.js:11:96'#10'Error: z'#10'    ' +
      'at call_sites.js:12:36'#10'1'#10),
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
    (Name: 'dates';
      Source: 'function t(f){try{print(String(f()))}catch(e){print(e)}}'#10'function safe(d){return isNaN(d)?''NaN'':d.t' +
      'oISOString()}'#10'var S=[''1970-01-01'',''1970'',''1970-02'',''2020-02-30'',''2020-13-01'',''+002020-01-0' +
      '1'',''-000000-01-01'',''-000001-01-01'',''2020-01-01T10'',''2020-01-01T10:20'',''2020-01-01T10:20Z'',''20' +
      '20-01-01T10:20:30.1'',''2020-01-01T10:20:30.123456789012Z'',''2020-01-01T24:00'',''2020-01-01T24:01'',''2' +
      '020-01-01T10:20+0130'',''2020-01-01T10:20-01:30'',''2020-01-01T10:20+1:30'',''2020-1-1'',''Jan 1 2020'',''' +
      '1 January 2020'',''2020 Jan 1'',''jan 5'',''5'',''32'',''1/2/3'',''12/31/99'',''12/31/49'',''31/12/2020''' +
      ',''Tue, 01 Jan 2020 10:20:30 GMT'',''Tue, 01 Jan 2020 10:20:30 EST'',''Tue 01 Jan 2020 10:20:30 GMT+0100 ' +
      '(Foo (bar))'',''2020-01-01 10:20'',''2020-01-01 10:20 PM'',''2020-01-01 13:20 PM'',''2020-01-01 12:20 AM''' +
      ',''Jan 1 2020 10::'',''Jan 1 2020 10::20'',''10:20 Jan 1 2020 UTC+3'',''10:20 Jan 1 2020 +12345'',''Jan 1' +
      ' 2020 10:20:30.5'',''Jan 1 2020 10.5'',''foo 1 2020'',''1 foo 2020'',''foo1 2020'',''(comment) Jan 1 2020' +
      ''',''Jan 1 2020)'',''Jan 1 2020 10:20 z'',''Januariiii 2 2021'',''2020-01-01T10:20:30x'','''',''x'',''Jan' +
      ' 1 2020 10:20 -'',''-1'',''2020--1'',''2020-01-'',''0'',''00'',''0000'',''49'',''50'',''99'',''100'',''12' +
      '345'',''123456'',''+123456-01-01'',''+275760-09-13'',''+275760-09-13T00:00:00.001Z'',''-271821-04-20'',''' +
      '-271821-04-19T23:59:59.999Z'',''Sat Jan 1 2000 08:00 UT'',''2000-01-01T08:00:00 foo'',''1 2 3 4'',''1 2 3' +
      ' 04:05:06 07'',''Mon, 25 Dec 1995 13:30:00 +0430'',''Mon, 25 Dec 1995 13:30:00 GMT+04:30'',''2020-06-01T0' +
      '0:00'',''2020-06-01'',''T10:20'',''6 Mar 17 21:22 UT'',''Aug 9, 1995'',''Wed, 09 Aug 1995 00:00:00'',''\u' +
      '00a0 2020-01-01'',''2020-01-01\u2003'',''dec 25 1995 5pm'',''25 dec 1995 5:00pm'',''1995/12/25'',''12-25-' +
      '1995'',''12-25-1995 10:00''];'#10'for(var s of S)t(()=>s+'' => ''+safe(new Date(s))+'' ''+Date.parse(s));' +
      #10'var D=[0,1e12,-1e12,1.5e12,-6e13,8.64e15,-8.64e15,-1,1e15,1577836800000,1590969600000,-62198755200000,' +
      '253402300800000];'#10'for(var v of D){var d=new Date(v);t(()=>d);t(()=>d.toString());t(()=>d.toUTCString(' +
      '));t(()=>d.toISOString());t(()=>d.toLocaleString());t(()=>d.toDateString()+d.toTimeString());'#10' t(()=>' +
      '[d.getDate(),d.getDay(),d.getFullYear(),d.getHours(),d.getMinutes(),d.getMonth(),d.getSeconds(),d.getMill' +
      'iseconds(),d.getTimezoneOffset(),d.getYear(),d.getUTCDate(),d.getUTCDay(),d.getUTCFullYear(),d.getUTCHour' +
      's(),d.getUTCMonth()]);}'#10'var names=Object.getOwnPropertyNames(Date.prototype).filter(n=>/^set/.test(n)' +
      ');'#10'for(var n of names)for(var a of [[],[1],[1,2],[1,2,3],[5,6,7,8],[NaN],[1,NaN],[-1,-2,-3,-4],[1.9,2' +
      '.9],[Infinity],[''3''],[1e9],[99,1],[100,1,1],[{valueOf(){return 7}}]])'#10' for(var v of [1e12,NaN,-3e11' +
      ']){var d=new Date(v);t(()=>n+'' ''+a+'' ''+d[n](...a)+'' ''+d.getTime());}'#10'for(var a of [[2020,0],[20' +
      '20,5],[99,1],[2020,12,32,25,61,61,1001],[2020,1,29.9],[NaN,1],[275760,8,13],[275760,8,14],[-271821,3,20],' +
      '[-271821,3,19],[0,0],[-1,0],[100,0,1],[2020,2,29,2,30],[2020,9,25,2,30],[2020,9,25,1,30],[1970,0,1,0,0,0,' +
      '-0.5]]){t(()=>a+'' ''+new Date(...a).getTime()+'' ''+Date.UTC(...a))}'#10't(()=>Date.UTC());t(()=>Date.UT' +
      'C(2020));t(()=>new Date(undefined));t(()=>new Date(null).getTime());t(()=>new Date(new Date(5)).getTime()' +
      ');t(()=>new Date(true).getTime());t(()=>new Date(8.64e15+1).getTime());'#10't(()=>typeof Date());t(()=>Da' +
      'te.prototype.getTime.call(1));t(()=>Date.prototype.setTime.call({}));t(()=>Date.prototype.toString.call({' +
      '}));t(()=>Date.prototype.valueOf.call(Date.prototype));t(()=>new Date(NaN).toISOString());t(()=>JSON.stri' +
      'ngify([new Date(5),new Date(NaN)]));'#10't(()=>Date.prototype.toJSON.call({toISOString:3}));t(()=>Date.pr' +
      'ototype.toJSON.call({toISOString(){return 4}}));t(()=>new Date(5)[Symbol.toPrimitive](''foo''));t(()=>new' +
      ' Date(5)[Symbol.toPrimitive](''number''));t(()=>new Date(5)+1);t(()=>new Date(5)-1);t(()=>Date.prototype[' +
      'Symbol.toPrimitive].call(5));t(()=>Date.prototype[Symbol.toPrimitive].name);t(()=>Date.prototype.getYear.' +
      'call(1));'#10't(()=>Object.getOwnPropertyNames(Date));t(()=>Object.is(new Date(-0).getTime(),0));t(()=>Ob' +
      'ject.prototype.toString.call(new Date));class X extends Date{};t(()=>new X(5) instanceof X);'#10't(()=>Da' +
      'te.prototype.toGMTString===Date.prototype.toUTCString);t(()=>Date.prototype.toJSON.length+Date.length);t(' +
      '()=>new Date(2020,{valueOf(){throw 1}}));'#10'var seed=1;function r(){seed=(seed*1103515245+12345)&0x7fff' +
      'ffff;return seed/0x7fffffff}'#10'var out=[];'#10'for(var i=0;i<6000;i++){var v=Math.floor((r()-0.45)*(i%4' +
      '==0?17e15:i%4==1?8e12:3e12));var d=new Date(v);out.push(v,isNaN(d)?''n'':d.getTimezoneOffset()+'' ''+d.ge' +
      'tHours()+'' ''+new Date(d.getFullYear(),d.getMonth(),d.getDate(),d.getHours(),d.getMinutes()).getTime());' +
      '}'#10'for(var y=1900;y<2050;y+=1)for(var m=0;m<12;m++)for(var h=0;h<24*31;h+=(y%25==0?1:97))out.push(new ' +
      'Date(y,m,1,h,30).getTime()%1e9);'#10'var text=out.join('',''),hash=0;for(i=0;i<text.length;i++){hash=(has' +
      'h*31+text.charCodeAt(i))|0;if(i%200000==0)print(i,hash)}print(text.length,hash);'#10'print(new Date(0),ne' +
      'w Date(1.59e12),new Date(-1e10));'#10;
      Printed: '1970-01-01 => 1970-01-01T00:00:00.000Z 0'#10'1970 => 1970-01-01T00:00:00.000Z 0'#10'1970-02 => 1970-02-01' +
      'T00:00:00.000Z 2678400000'#10'2020-02-30 => 2020-03-01T00:00:00.000Z 1583020800000'#10'2020-13-01 => NaN ' +
      'NaN'#10'+002020-01-01 => 2020-01-01T00:00:00.000Z 1577836800000'#10'-000000-01-01 => 2001-01-01T05:00:00.' +
      '000Z 978325200000'#10'-000001-01-01 => -000001-01-01T00:00:00.000Z -62198755200000'#10'2020-01-01T10 => N' +
      'aN NaN'#10'2020-01-01T10:20 => 2020-01-01T15:20:00.000Z 1577892000000'#10'2020-01-01T10:20Z => 2020-01-01' +
      'T10:20:00.000Z 1577874000000'#10'2020-01-01T10:20:30.1 => 2020-01-01T15:20:30.100Z 1577892030100'#10'2020' +
      '-01-01T10:20:30.123456789012Z => 2020-01-01T10:20:30.123Z 1577874030123'#10'2020-01-01T24:00 => 2020-01-0' +
      '2T05:00:00.000Z 1577941200000'#10'2020-01-01T24:01 => NaN NaN'#10'2020-01-01T10:20+0130 => 2020-01-01T08:' +
      '50:00.000Z 1577868600000'#10'2020-01-01T10:20-01:30 => 2020-01-01T11:50:00.000Z 1577879400000'#10'2020-01' +
      '-01T10:20+1:30 => NaN NaN'#10'2020-1-1 => 2020-01-01T05:00:00.000Z 1577854800000'#10'Jan 1 2020 => 2020-0' +
      '1-01T05:00:00.000Z 1577854800000'#10'1 January 2020 => 2020-01-01T05:00:00.000Z 1577854800000'#10'2020 Ja' +
      'n 1 => 2020-01-01T05:00:00.000Z 1577854800000'#10'jan 5 => 2001-01-05T05:00:00.000Z 978670800000'#10'5 =>' +
      ' 2001-05-01T04:00:00.000Z 988689600000'#10'32 => 2032-01-01T05:00:00.000Z 1956546000000'#10'1/2/3 => 2003' +
      '-01-02T05:00:00.000Z 1041483600000'#10'12/31/99 => 1999-12-31T05:00:00.000Z 946616400000'#10'12/31/49 => ' +
      '2049-12-31T05:00:00.000Z 2524539600000'#10'31/12/2020 => NaN NaN'#10'Tue, 01 Jan 2020 10:20:30 GMT => 202' +
      '0-01-01T10:20:30.000Z 1577874030000'#10'Tue, 01 Jan 2020 10:20:30 EST => 2020-01-01T15:20:30.000Z 1577892' +
      '030000'#10'Tue 01 Jan 2020 10:20:30 GMT+0100 (Foo (bar)) => 2020-01-01T09:20:30.000Z 1577870430000'#10'20' +
      '20-01-01 10:20 => 2020-01-01T15:20:00.000Z 1577892000000'#10'2020-01-01 10:20 PM => 2020-01-02T03:20:00.0' +
      '00Z 1577935200000'#10'2020-01-01 13:20 PM => NaN NaN'#10'2020-01-01 12:20 AM => 2020-01-01T05:20:00.000Z ' +
      '1577856000000'#10'Jan 1 2020 10:: => 2020-01-01T15:00:00.000Z 1577890800000'#10'Jan 1 2020 10::20 => 2020' +
      '-01-01T15:00:20.000Z 1577890820000'#10'10:20 Jan 1 2020 UTC+3 => 2020-01-01T07:20:00.000Z 1577863200000'#10 +
      '10:20 Jan 1 2020 +12345 => NaN NaN'#10'Jan 1 2020 10:20:30.5 => 2020-01-01T15:20:30.500Z 1577892030500'#10 +
      'Jan 1 2020 10.5 => NaN NaN'#10'foo 1 2020 => NaN NaN'#10'1 foo 2020 => NaN NaN'#10'foo1 2020 => NaN NaN'#10 +
      '(comment) Jan 1 2020 => 2020-01-01T05:00:00.000Z 1577854800000'#10'Jan 1 2020) => NaN NaN'#10'Jan 1 2020 ' +
      '10:20 z => 2020-01-01T10:20:00.000Z 1577874000000'#10'Januariiii 2 2021 => 2021-01-02T05:00:00.000Z 16095' +
      '63600000'#10'2020-01-01T10:20:30x => NaN NaN'#10' => NaN NaN'#10'x => NaN NaN'#10'Jan 1 2020 10:20 - => N' +
      'aN NaN'#10'-1 => 2001-01-01T05:00:00.000Z 978325200000'#10'2020--1 => NaN NaN'#10'2020-01- => 2020-01-01T' +
      '05:00:00.000Z 1577854800000'#10'0 => 2000-01-01T05:00:00.000Z 946702800000'#10'00 => 2000-01-01T05:00:00.' +
      '000Z 946702800000'#10'0000 => 0000-01-01T00:00:00.000Z -62167219200000'#10'49 => 2049-01-01T05:00:00.000Z' +
      ' 2493090000000'#10'50 => 1950-01-01T05:00:00.000Z -631134000000'#10'99 => 1999-01-01T05:00:00.000Z 915166' +
      '800000'#10'100 => 0100-01-01T04:56:02.000Z -59011441438000'#10'12345 => +012345-01-01T05:00:00.000Z 32740' +
      '3400400000'#10'123456 => +123456-01-01T05:00:00.000Z 3833727858000000'#10'+123456-01-01 => +123456-01-01T' +
      '00:00:00.000Z 3833727840000000'#10'+275760-09-13 => +275760-09-13T00:00:00.000Z 8640000000000000'#10'+275' +
      '760-09-13T00:00:00.001Z => NaN NaN'#10'-271821-04-20 => -271821-04-20T00:00:00.000Z -8640000000000000'#10 +
      '-271821-04-19T23:59:59.999Z => NaN NaN'#10'Sat Jan 1 2000 08:00 UT => 2000-01-01T08:00:00.000Z 9467136000' +
      '00'#10'2000-01-01T08:00:00 foo => NaN NaN'#10'1 2 3 4 => NaN NaN'#10'1 2 3 04:05:06 07 => NaN NaN'#10'Mon' +
      ', 25 Dec 1995 13:30:00 +0430 => 1995-12-25T09:00:00.000Z 819882000000'#10'Mon, 25 Dec 1995 13:30:00 GMT+0' +
      '4:30 => 1995-12-25T09:00:00.000Z 819882000000'#10'2020-06-01T00:00 => 2020-06-01T04:00:00.000Z 1590984000' +
      '000'#10'2020-06-01 => 2020-06-01T00:00:00.000Z 1590969600000'#10'T10:20 => NaN NaN'#10'6 Mar 17 21:22 UT ' +
      '=> 2017-03-06T21:22:00.000Z 1488835320000'#10'Aug 9, 1995 => 1995-08-09T04:00:00.000Z 807940800000'#10'We' +
      'd, 09 Aug 1995 00:00:00 => 1995-08-09T04:00:00.000Z 807940800000'#10#194#160' 2020-01-01 => 2020-01-01T05' +
      ':00:00.000Z 1577854800000'#10'2020-01-01'#226#128#131' => 2020-01-01T05:00:00.000Z 1577854800000'#10'dec ' +
      '25 1995 5pm => NaN NaN'#10'25 dec 1995 5:00pm => NaN NaN'#10'1995/12/25 => 1995-12-25T05:00:00.000Z 81986' +
      '7600000'#10'12-25-1995 => 1995-12-25T05:00:00.000Z 819867600000'#10'12-25-1995 10:00 => 1995-12-25T15:00:' +
      '00.000Z 819903600000'#10'Wed Dec 31 1969 19:00:00 GMT-0500 (Eastern Standard Time)'#10'Wed Dec 31 1969 19' +
      ':00:00 GMT-0500 (Eastern Standard Time)'#10'Thu, 01 Jan 1970 00:00:00 GMT'#10'1970-01-01T00:00:00.000Z'#10 +
      '12/31/1969, 7:00:00 PM'#10'Wed Dec 31 196919:00:00 GMT-0500 (Eastern Standard Time)'#10'31,3,1969,19,0,11' +
      ',0,0,300,69,1,4,1970,0,0'#10'Sat Sep 08 2001 21:46:40 GMT-0400 (Eastern Daylight Time)'#10'Sat Sep 08 200' +
      '1 21:46:40 GMT-0400 (Eastern Daylight Time)'#10'Sun, 09 Sep 2001 01:46:40 GMT'#10'2001-09-09T01:46:40.000' +
      'Z'#10'9/8/2001, 9:46:40 PM'#10'Sat Sep 08 200121:46:40 GMT-0400 (Eastern Daylight Time)'#10'8,6,2001,21,4' +
      '6,8,40,0,240,101,9,0,2001,1,8'#10'Sun Apr 24 1938 18:13:20 GMT-0400 (Eastern Daylight Time)'#10'Sun Apr 2' +
      '4 1938 18:13:20 GMT-0400 (Eastern Daylight Time)'#10'Sun, 24 Apr 1938 22:13:20 GMT'#10'1938-04-24T22:13:2' +
      '0.000Z'#10'4/24/1938, 6:13:20 PM'#10'Sun Apr 24 193818:13:20 GMT-0400 (Eastern Daylight Time)'#10'24,0,19' +
      '38,18,13,3,20,0,240,38,24,0,1938,22,3'#10'Thu Jul 13 2017 22:40:00 GMT-0400 (Eastern Daylight Time)'#10'T' +
      'hu Jul 13 2017 22:40:00 GMT-0400 (Eastern Daylight Time)'#10'Fri, 14 Jul 2017 02:40:00 GMT'#10'2017-07-14' +
      'T02:40:00.000Z'#10'7/13/2017, 10:40:00 PM'#10'Thu Jul 13 201722:40:00 GMT-0400 (Eastern Daylight Time)'#10 +
      '13,4,2017,22,40,6,0,0,240,117,14,5,2017,2,6'#10'Mon Sep 03 0068 08:23:58 GMT-0456 (Eastern Daylight Time)' +
      #10'Mon Sep 03 0068 08:23:58 GMT-0456 (Eastern Daylight Time)'#10'Mon, 03 Sep 0068 13:20:00 GMT'#10'0068-0' +
      '9-03T13:20:00.000Z'#10'9/3/68, 8:23:58 AM'#10'Mon Sep 03 006808:23:58 GMT-0456 (Eastern Daylight Time)'#10 +
      '3,1,68,8,23,8,58,0,296,-1832,3,1,68,13,8'#10'Fri Sep 12 275760 20:00:00 GMT-0400 (Eastern Daylight Time)'#10 +
      'Fri Sep 12 275760 20:00:00 GMT-0400 (Eastern Daylight Time)'#10'Sat, 13 Sep 275760 00:00:00 GMT'#10'+2757' +
      '60-09-13T00:00:00.000Z'#10'9/12/275760, 8:00:00 PM'#10'Fri Sep 12 27576020:00:00 GMT-0400 (Eastern Daylig' +
      'ht Time)'#10'12,5,275760,20,0,8,0,0,240,273860,13,6,275760,0,8'#10'Mon Apr 19 -271821 19:03:58 GMT-0456 (' +
      'Eastern Daylight Time)'#10'Mon Apr 19 -271821 19:03:58 GMT-0456 (Eastern Daylight Time)'#10'Tue, 20 Apr -' +
      '271821 00:00:00 GMT'#10'-271821-04-20T00:00:00.000Z'#10'4/19/271822, 7:03:58 PM'#10'Mon Apr 19 -27182119:' +
      '03:58 GMT-0456 (Eastern Daylight Time)'#10'19,1,-271821,19,3,3,58,0,296,-273721,20,2,-271821,0,3'#10'Wed ' +
      'Dec 31 1969 18:59:59 GMT-0500 (Eastern Standard Time)'#10'Wed Dec 31 1969 18:59:59 GMT-0500 (Eastern Stan' +
      'dard Time)'#10'Wed, 31 Dec 1969 23:59:59 GMT'#10'1969-12-31T23:59:59.999Z'#10'12/31/1969, 6:59:59 PM'#10'W' +
      'ed Dec 31 196918:59:59 GMT-0500 (Eastern Standard Time)'#10'31,3,1969,18,59,11,59,999,300,69,31,3,1969,23' +
      ',11'#10'Thu Sep 26 33658 21:46:40 GMT-0400 (Eastern Daylight Time)'#10'Thu Sep 26 33658 21:46:40 GMT-0400' +
      ' (Eastern Daylight Time)'#10'Fri, 27 Sep 33658 01:46:40 GMT'#10'+033658-09-27T01:46:40.000Z'#10'9/26/3365' +
      '8, 9:46:40 PM'#10'Thu Sep 26 3365821:46:40 GMT-0400 (Eastern Daylight Time)'#10'26,4,33658,21,46,8,40,0,2' +
      '40,31758,27,5,33658,1,8'#10'Tue Dec 31 2019 19:00:00 GMT-0500 (Eastern Standard Time)'#10'Tue Dec 31 2019' +
      ' 19:00:00 GMT-0500 (Eastern Standard Time)'#10'Wed, 01 Jan 2020 00:00:00 GMT'#10'2020-01-01T00:00:00.000Z' +
      #10'12/31/2019, 7:00:00 PM'#10'Tue Dec 31 201919:00:00 GMT-0500 (Eastern Standard Time)'#10'31,2,2019,19,0' +
      ',11,0,0,300,119,1,3,2020,0,0'#10'Sun May 31 2020 20:00:00 GMT-0400 (Eastern Daylight Time)'#10'Sun May 31' +
      ' 2020 20:00:00 GMT-0400 (Eastern Daylight Time)'#10'Mon, 01 Jun 2020 00:00:00 GMT'#10'2020-06-01T00:00:00' +
      '.000Z'#10'5/31/2020, 8:00:00 PM'#10'Sun May 31 202020:00:00 GMT-0400 (Eastern Daylight Time)'#10'31,0,202' +
      '0,20,0,4,0,0,240,120,1,1,2020,0,5'#10'Thu Dec 31 -0002 19:03:58 GMT-0456 (Eastern Standard Time)'#10'Thu ' +
      'Dec 31 -0002 19:03:58 GMT-0456 (Eastern Standard Time)'#10'Fri, 01 Jan -0001 00:00:00 GMT'#10'-000001-01-' +
      '01T00:00:00.000Z'#10'12/31/3, 7:03:58 PM'#10'Thu Dec 31 -000219:03:58 GMT-0456 (Eastern Standard Time)'#10 +
      '31,4,-2,19,3,11,58,0,296,-1902,1,5,-1,0,0'#10'Fri Dec 31 9999 19:00:00 GMT-0500 (Eastern Standard Time)'#10 +
      'Fri Dec 31 9999 19:00:00 GMT-0500 (Eastern Standard Time)'#10'Sat, 01 Jan 10000 00:00:00 GMT'#10'+010000-' +
      '01-01T00:00:00.000Z'#10'12/31/9999, 7:00:00 PM'#10'Fri Dec 31 999919:00:00 GMT-0500 (Eastern Standard Tim' +
      'e)'#10'31,5,9999,19,0,11,0,0,300,8099,1,6,10000,0,0'#10'setDate  NaN NaN'#10'setDate  NaN NaN'#10'setDate' +
      '  NaN NaN'#10'setDate 1 999395200000 999395200000'#10'setDate 1 NaN NaN'#10'setDate 1 -302419200000 -3024' +
      '19200000'#10'setDate 1,2 999395200000 999395200000'#10'setDate 1,2 NaN NaN'#10'setDate 1,2 -302419200000 ' +
      '-302419200000'#10'setDate 1,2,3 999395200000 999395200000'#10'setDate 1,2,3 NaN NaN'#10'setDate 1,2,3 -30' +
      '2419200000 -302419200000'#10'setDate 5,6,7,8 999740800000 999740800000'#10'setDate 5,6,7,8 NaN NaN'#10'se' +
      'tDate 5,6,7,8 -302073600000 -302073600000'#10'setDate NaN NaN NaN'#10'setDate NaN NaN NaN'#10'setDate NaN' +
      ' NaN NaN'#10'setDate 1,NaN 999395200000 999395200000'#10'setDate 1,NaN NaN NaN'#10'setDate 1,NaN -3024192' +
      '00000 -302419200000'#10'setDate -1,-2,-3,-4 999222400000 999222400000'#10'setDate -1,-2,-3,-4 NaN NaN'#10 +
      'setDate -1,-2,-3,-4 -302592000000 -302592000000'#10'setDate 1.9,2.9 999395200000 999395200000'#10'setDate' +
      ' 1.9,2.9 NaN NaN'#10'setDate 1.9,2.9 -302419200000 -302419200000'#10'setDate Infinity NaN NaN'#10'setDate' +
      ' Infinity NaN NaN'#10'setDate Infinity NaN NaN'#10'setDate 3 999568000000 999568000000'#10'setDate 3 NaN ' +
      'NaN'#10'setDate 3 -302246400000 -302246400000'#10'setDate 1000000000 NaN NaN'#10'setDate 1000000000 NaN N' +
      'aN'#10'setDate 1000000000 NaN NaN'#10'setDate 99,1 1007866000000 1007866000000'#10'setDate 99,1 NaN NaN'#10 +
      'setDate 99,1 -293952000000 -293952000000'#10'setDate 100,1,1 1007952400000 1007952400000'#10'setDate 100,' +
      '1,1 NaN NaN'#10'setDate 100,1,1 -293865600000 -293865600000'#10'setDate [object Object] 999913600000 9999' +
      '13600000'#10'setDate [object Object] NaN NaN'#10'setDate [object Object] -301900800000 -301900800000'#10's' +
      'etFullYear  NaN NaN'#10'setFullYear  NaN NaN'#10'setFullYear  NaN NaN'#10'setFullYear 1 -62113900638000 -' +
      '62113900638000'#10'setFullYear 1 -62135579038000 -62135579038000'#10'setFullYear 1 -62120060638000 -62120' +
      '060638000'#10'setFullYear 1,2 -62129798238000 -62129798238000'#10'setFullYear 1,2 -62130481438000 -621304' +
      '81438000'#10'setFullYear 1,2 -62128009438000 -62128009438000'#10'setFullYear 1,2,3 -62130230238000 -62130' +
      '230238000'#10'setFullYear 1,2,3 -62130308638000 -62130308638000'#10'setFullYear 1,2,3 -62130255838000 -62' +
      '130255838000'#10'setFullYear 5,6,7,8 -61993113438000 -61993113438000'#10'setFullYear 5,6,7,8 -61993191838' +
      '000 -61993191838000'#10'setFullYear 5,6,7,8 -61993139038000 -61993139038000'#10'setFullYear NaN NaN NaN'#10 +
      'setFullYear NaN NaN NaN'#10'setFullYear NaN NaN NaN'#10'setFullYear 1,NaN NaN NaN'#10'setFullYear 1,NaN N' +
      'aN NaN'#10'setFullYear 1,NaN NaN NaN'#10'setFullYear -1,-2,-3,-4 -62204275038000 -62204275038000'#10'setF' +
      'ullYear -1,-2,-3,-4 -62204353438000 -62204353438000'#10'setFullYear -1,-2,-3,-4 -62204300638000 -62204300' +
      '638000'#10'setFullYear 1.9,2.9 -62129798238000 -62129798238000'#10'setFullYear 1.9,2.9 -62130481438000 -6' +
      '2130481438000'#10'setFullYear 1.9,2.9 -62128009438000 -62128009438000'#10'setFullYear Infinity NaN NaN'#10 +
      'setFullYear Infinity NaN NaN'#10'setFullYear Infinity NaN NaN'#10'setFullYear 3 -62050828638000 -62050828' +
      '638000'#10'setFullYear 3 -62072507038000 -62072507038000'#10'setFullYear 3 -62056988638000 -6205698863800' +
      '0'#10'setFullYear 1000000000 NaN NaN'#10'setFullYear 1000000000 NaN NaN'#10'setFullYear 1000000000 NaN Na' +
      'N'#10'setFullYear 99,1 -59039615838000 -59039615838000'#10'setFullYear 99,1 -59040299038000 -590402990380' +
      '00'#10'setFullYear 99,1 -59037827038000 -59037827038000'#10'setFullYear 100,1,1 -59008684638000 -59008684' +
      '638000'#10'setFullYear 100,1,1 -59008763038000 -59008763038000'#10'setFullYear 100,1,1 -59008710238000 -5' +
      '9008710238000'#10'setFullYear [object Object] -61924598238000 -61924598238000'#10'setFullYear [object Obj' +
      'ect] -61946276638000 -61946276638000'#10'setFullYear [object Object] -61930758238000 -61930758238000'#10's' +
      'etHours  NaN NaN'#10'setHours  NaN NaN'#10'setHours  NaN NaN'#10'setHours 1 999928000000 999928000000'#10 +
      'setHours 1 NaN NaN'#10'setHours 1 -300046800000 -300046800000'#10'setHours 1,2 999925360000 999925360000'#10 +
      'setHours 1,2 NaN NaN'#10'setHours 1,2 -300049080000 -300049080000'#10'setHours 1,2,3 999925323000 9999253' +
      '23000'#10'setHours 1,2,3 NaN NaN'#10'setHours 1,2,3 -300049077000 -300049077000'#10'setHours 5,6,7,8 9999' +
      '39967008 999939967008'#10'setHours 5,6,7,8 NaN NaN'#10'setHours 5,6,7,8 -300034432992 -300034432992'#10's' +
      'etHours NaN NaN NaN'#10'setHours NaN NaN NaN'#10'setHours NaN NaN NaN'#10'setHours 1,NaN NaN NaN'#10'setH' +
      'ours 1,NaN NaN NaN'#10'setHours 1,NaN NaN NaN'#10'setHours -1,-2,-3,-4 999917876996 999917876996'#10'setH' +
      'ours -1,-2,-3,-4 NaN NaN'#10'setHours -1,-2,-3,-4 -300056523004 -300056523004'#10'setHours 1.9,2.9 999925' +
      '360000 999925360000'#10'setHours 1.9,2.9 NaN NaN'#10'setHours 1.9,2.9 -300049080000 -300049080000'#10'set' +
      'Hours Infinity NaN NaN'#10'setHours Infinity NaN NaN'#10'setHours Infinity NaN NaN'#10'setHours 3 9999352' +
      '00000 999935200000'#10'setHours 3 NaN NaN'#10'setHours 3 -300039600000 -300039600000'#10'setHours 1000000' +
      '000 3600999928000000 3600999928000000'#10'setHours 1000000000 NaN NaN'#10'setHours 1000000000 35996999532' +
      '00000 3599699953200000'#10'setHours 99,1 1000278100000 1000278100000'#10'setHours 99,1 NaN NaN'#10'setHou' +
      'rs 99,1 -299696340000 -299696340000'#10'setHours 100,1,1 1000281661000 1000281661000'#10'setHours 100,1,1' +
      ' NaN NaN'#10'setHours 100,1,1 -299692739000 -299692739000'#10'setHours [object Object] 999949600000 99994' +
      '9600000'#10'setHours [object Object] NaN NaN'#10'setHours [object Object] -300025200000 -300025200000'#10 +
      'setMilliseconds  NaN NaN'#10'setMilliseconds  NaN NaN'#10'setMilliseconds  NaN NaN'#10'setMilliseconds 1 ' +
      '1000000000001 1000000000001'#10'setMilliseconds 1 NaN NaN'#10'setMilliseconds 1 -299999999999 -2999999999' +
      '99'#10'setMilliseconds 1,2 1000000000001 1000000000001'#10'setMilliseconds 1,2 NaN NaN'#10'setMillisecond' +
      's 1,2 -299999999999 -299999999999'#10'setMilliseconds 1,2,3 1000000000001 1000000000001'#10'setMillisecon' +
      'ds 1,2,3 NaN NaN'#10'setMilliseconds 1,2,3 -299999999999 -299999999999'#10'setMilliseconds 5,6,7,8 100000' +
      '0000005 1000000000005'#10'setMilliseconds 5,6,7,8 NaN NaN'#10'setMilliseconds 5,6,7,8 -299999999995 -2999' +
      '99999995'#10'setMilliseconds NaN NaN NaN'#10'setMilliseconds NaN NaN NaN'#10'setMilliseconds NaN NaN NaN'#10 +
      'setMilliseconds 1,NaN 1000000000001 1000000000001'#10'setMilliseconds 1,NaN NaN NaN'#10'setMilliseconds 1' +
      ',NaN -299999999999 -299999999999'#10'setMilliseconds -1,-2,-3,-4 999999999999 999999999999'#10'setMillise' +
      'conds -1,-2,-3,-4 NaN NaN'#10'setMilliseconds -1,-2,-3,-4 -300000000001 -300000000001'#10'setMilliseconds' +
      ' 1.9,2.9 1000000000001 1000000000001'#10'setMilliseconds 1.9,2.9 NaN NaN'#10'setMilliseconds 1.9,2.9 -299' +
      '999999999 -299999999999'#10'setMilliseconds Infinity NaN NaN'#10'setMilliseconds Infinity NaN NaN'#10'set' +
      'Milliseconds Infinity NaN NaN'#10'setMilliseconds 3 1000000000003 1000000000003'#10'setMilliseconds 3 NaN' +
      ' NaN'#10'setMilliseconds 3 -299999999997 -299999999997'#10'setMilliseconds 1000000000 1001000000000 10010' +
      '00000000'#10'setMilliseconds 1000000000 NaN NaN'#10'setMilliseconds 1000000000 -299000000000 -29900000000' +
      '0'#10'setMilliseconds 99,1 1000000000099 1000000000099'#10'setMilliseconds 99,1 NaN NaN'#10'setMillisecon' +
      'ds 99,1 -299999999901 -299999999901'#10'setMilliseconds 100,1,1 1000000000100 1000000000100'#10'setMillis' +
      'econds 100,1,1 NaN NaN'#10'setMilliseconds 100,1,1 -299999999900 -299999999900'#10'setMilliseconds [objec' +
      't Object] 1000000000007 1000000000007'#10'setMilliseconds [object Object] NaN NaN'#10'setMilliseconds [ob' +
      'ject Object] -299999999993 -299999999993'#10'setMinutes  NaN NaN'#10'setMinutes  NaN NaN'#10'setMinutes  ' +
      'NaN NaN'#10'setMinutes 1 999997300000 999997300000'#10'setMinutes 1 NaN NaN'#10'setMinutes 1 -30000234000' +
      '0 -300002340000'#10'setMinutes 1,2 999997262000 999997262000'#10'setMinutes 1,2 NaN NaN'#10'setMinutes 1,' +
      '2 -300002338000 -300002338000'#10'setMinutes 1,2,3 999997262003 999997262003'#10'setMinutes 1,2,3 NaN NaN' +
      #10'setMinutes 1,2,3 -300002337997 -300002337997'#10'setMinutes 5,6,7,8 999997506007 999997506007'#10'setM' +
      'inutes 5,6,7,8 NaN NaN'#10'setMinutes 5,6,7,8 -300002093993 -300002093993'#10'setMinutes NaN NaN NaN'#10's' +
      'etMinutes NaN NaN NaN'#10'setMinutes NaN NaN NaN'#10'setMinutes 1,NaN NaN NaN'#10'setMinutes 1,NaN NaN Na' +
      'N'#10'setMinutes 1,NaN NaN NaN'#10'setMinutes -1,-2,-3,-4 999997137997 999997137997'#10'setMinutes -1,-2,' +
      '-3,-4 NaN NaN'#10'setMinutes -1,-2,-3,-4 -300002462003 -300002462003'#10'setMinutes 1.9,2.9 999997262000 ' +
      '999997262000'#10'setMinutes 1.9,2.9 NaN NaN'#10'setMinutes 1.9,2.9 -300002338000 -300002338000'#10'setMin' +
      'utes Infinity NaN NaN'#10'setMinutes Infinity NaN NaN'#10'setMinutes Infinity NaN NaN'#10'setMinutes 3 99' +
      '9997420000 999997420000'#10'setMinutes 3 NaN NaN'#10'setMinutes 3 -300002220000 -300002220000'#10'setMinu' +
      'tes 1000000000 61000000840000 61000000840000'#10'setMinutes 1000000000 NaN NaN'#10'setMinutes 1000000000 ' +
      '59699997600000 59699997600000'#10'setMinutes 99,1 1000003141000 1000003141000'#10'setMinutes 99,1 NaN NaN' +
      #10'setMinutes 99,1 -299996459000 -299996459000'#10'setMinutes 100,1,1 1000003201001 1000003201001'#10'set' +
      'Minutes 100,1,1 NaN NaN'#10'setMinutes 100,1,1 -299996398999 -299996398999'#10'setMinutes [object Object]' +
      ' 999997660000 999997660000'#10'setMinutes [object Object] NaN NaN'#10'setMinutes [object Object] -3000019' +
      '80000 -300001980000'#10'setMonth  NaN NaN'#10'setMonth  NaN NaN'#10'setMonth  NaN NaN'#10'setMonth 1 9816' +
      '86800000 981686800000'#10'setMonth 1 NaN NaN'#10'setMonth 1 -310450800000 -310450800000'#10'setMonth 1,2 ' +
      '981168400000 981168400000'#10'setMonth 1,2 NaN NaN'#10'setMonth 1,2 -312783600000 -312783600000'#10'setMo' +
      'nth 1,2,3 981168400000 981168400000'#10'setMonth 1,2,3 NaN NaN'#10'setMonth 1,2,3 -312783600000 -31278360' +
      '0000'#10'setMonth 5,6,7,8 991878400000 991878400000'#10'setMonth 5,6,7,8 NaN NaN'#10'setMonth 5,6,7,8 -30' +
      '1987200000 -301987200000'#10'setMonth NaN NaN NaN'#10'setMonth NaN NaN NaN'#10'setMonth NaN NaN NaN'#10's' +
      'etMonth 1,NaN NaN NaN'#10'setMonth 1,NaN NaN NaN'#10'setMonth 1,NaN NaN NaN'#10'setMonth -1,-2,-3,-4 9754' +
      '66000000 975466000000'#10'setMonth -1,-2,-3,-4 NaN NaN'#10'setMonth -1,-2,-3,-4 -318486000000 -3184860000' +
      '00'#10'setMonth 1.9,2.9 981168400000 981168400000'#10'setMonth 1.9,2.9 NaN NaN'#10'setMonth 1.9,2.9 -3127' +
      '83600000 -312783600000'#10'setMonth Infinity NaN NaN'#10'setMonth Infinity NaN NaN'#10'setMonth Infinity ' +
      'NaN NaN'#10'setMonth 3 986780800000 986780800000'#10'setMonth 3 NaN NaN'#10'setMonth 3 -305270400000 -305' +
      '270400000'#10'setMonth 1000000000 NaN NaN'#10'setMonth 1000000000 NaN NaN'#10'setMonth 1000000000 NaN NaN' +
      #10'setMonth 99,1 1238636800000 1238636800000'#10'setMonth 99,1 NaN NaN'#10'setMonth 99,1 -55225200000 -55' +
      '225200000'#10'setMonth 100,1,1 1241228800000 1241228800000'#10'setMonth 100,1,1 NaN NaN'#10'setMonth 100,' +
      '1,1 -52636800000 -52636800000'#10'setMonth [object Object] 997321600000 997321600000'#10'setMonth [object' +
      ' Object] NaN NaN'#10'setMonth [object Object] -294729600000 -294729600000'#10'setSeconds  NaN NaN'#10'set' +
      'Seconds  NaN NaN'#10'setSeconds  NaN NaN'#10'setSeconds 1 999999961000 999999961000'#10'setSeconds 1 NaN ' +
      'NaN'#10'setSeconds 1 -299999999000 -299999999000'#10'setSeconds 1,2 999999961002 999999961002'#10'setSeco' +
      'nds 1,2 NaN NaN'#10'setSeconds 1,2 -299999998998 -299999998998'#10'setSeconds 1,2,3 999999961002 99999996' +
      '1002'#10'setSeconds 1,2,3 NaN NaN'#10'setSeconds 1,2,3 -299999998998 -299999998998'#10'setSeconds 5,6,7,8' +
      ' 999999965006 999999965006'#10'setSeconds 5,6,7,8 NaN NaN'#10'setSeconds 5,6,7,8 -299999994994 -299999994' +
      '994'#10'setSeconds NaN NaN NaN'#10'setSeconds NaN NaN NaN'#10'setSeconds NaN NaN NaN'#10'setSeconds 1,NaN' +
      ' NaN NaN'#10'setSeconds 1,NaN NaN NaN'#10'setSeconds 1,NaN NaN NaN'#10'setSeconds -1,-2,-3,-4 99999995899' +
      '8 999999958998'#10'setSeconds -1,-2,-3,-4 NaN NaN'#10'setSeconds -1,-2,-3,-4 -300000001002 -300000001002'#10 +
      'setSeconds 1.9,2.9 999999961002 999999961002'#10'setSeconds 1.9,2.9 NaN NaN'#10'setSeconds 1.9,2.9 -29999' +
      '9998998 -299999998998'#10'setSeconds Infinity NaN NaN'#10'setSeconds Infinity NaN NaN'#10'setSeconds Infi' +
      'nity NaN NaN'#10'setSeconds 3 999999963000 999999963000'#10'setSeconds 3 NaN NaN'#10'setSeconds 3 -299999' +
      '997000 -299999997000'#10'setSeconds 1000000000 1999999960000 1999999960000'#10'setSeconds 1000000000 NaN ' +
      'NaN'#10'setSeconds 1000000000 700003600000 700003600000'#10'setSeconds 99,1 1000000059001 1000000059001'#10 +
      'setSeconds 99,1 NaN NaN'#10'setSeconds 99,1 -299999900999 -299999900999'#10'setSeconds 100,1,1 1000000060' +
      '001 1000000060001'#10'setSeconds 100,1,1 NaN NaN'#10'setSeconds 100,1,1 -299999899999 -299999899999'#10's' +
      'etSeconds [object Object] 999999967000 999999967000'#10'setSeconds [object Object] NaN NaN'#10'setSeconds' +
      ' [object Object] -299999993000 -299999993000'#10'setTime  NaN NaN'#10'setTime  NaN NaN'#10'setTime  NaN N' +
      'aN'#10'setTime 1 1 1'#10'setTime 1 1 1'#10'setTime 1 1 1'#10'setTime 1,2 1 1'#10'setTime 1,2 1 1'#10'setT' +
      'ime 1,2 1 1'#10'setTime 1,2,3 1 1'#10'setTime 1,2,3 1 1'#10'setTime 1,2,3 1 1'#10'setTime 5,6,7,8 5 5'#10 +
      'setTime 5,6,7,8 5 5'#10'setTime 5,6,7,8 5 5'#10'setTime NaN NaN NaN'#10'setTime NaN NaN NaN'#10'setTime N' +
      'aN NaN NaN'#10'setTime 1,NaN 1 1'#10'setTime 1,NaN 1 1'#10'setTime 1,NaN 1 1'#10'setTime -1,-2,-3,-4 -1 -' +
      '1'#10'setTime -1,-2,-3,-4 -1 -1'#10'setTime -1,-2,-3,-4 -1 -1'#10'setTime 1.9,2.9 1 1'#10'setTime 1.9,2.9' +
      ' 1 1'#10'setTime 1.9,2.9 1 1'#10'setTime Infinity NaN NaN'#10'setTime Infinity NaN NaN'#10'setTime Infini' +
      'ty NaN NaN'#10'setTime 3 3 3'#10'setTime 3 3 3'#10'setTime 3 3 3'#10'setTime 1000000000 1000000000 100000' +
      '0000'#10'setTime 1000000000 1000000000 1000000000'#10'setTime 1000000000 1000000000 1000000000'#10'setTim' +
      'e 99,1 99 99'#10'setTime 99,1 99 99'#10'setTime 99,1 99 99'#10'setTime 100,1,1 100 100'#10'setTime 100,1,' +
      '1 100 100'#10'setTime 100,1,1 100 100'#10'setTime [object Object] 7 7'#10'setTime [object Object] 7 7'#10 +
      'setTime [object Object] 7 7'#10'setUTCDate  NaN NaN'#10'setUTCDate  NaN NaN'#10'setUTCDate  NaN NaN'#10's' +
      'etUTCDate 1 999308800000 999308800000'#10'setUTCDate 1 NaN NaN'#10'setUTCDate 1 -302419200000 -3024192000' +
      '00'#10'setUTCDate 1,2 999308800000 999308800000'#10'setUTCDate 1,2 NaN NaN'#10'setUTCDate 1,2 -3024192000' +
      '00 -302419200000'#10'setUTCDate 1,2,3 999308800000 999308800000'#10'setUTCDate 1,2,3 NaN NaN'#10'setUTCDa' +
      'te 1,2,3 -302419200000 -302419200000'#10'setUTCDate 5,6,7,8 999654400000 999654400000'#10'setUTCDate 5,6,' +
      '7,8 NaN NaN'#10'setUTCDate 5,6,7,8 -302073600000 -302073600000'#10'setUTCDate NaN NaN NaN'#10'setUTCDate ' +
      'NaN NaN NaN'#10'setUTCDate NaN NaN NaN'#10'setUTCDate 1,NaN 999308800000 999308800000'#10'setUTCDate 1,Na' +
      'N NaN NaN'#10'setUTCDate 1,NaN -302419200000 -302419200000'#10'setUTCDate -1,-2,-3,-4 999136000000 999136' +
      '000000'#10'setUTCDate -1,-2,-3,-4 NaN NaN'#10'setUTCDate -1,-2,-3,-4 -302592000000 -302592000000'#10'setU' +
      'TCDate 1.9,2.9 999308800000 999308800000'#10'setUTCDate 1.9,2.9 NaN NaN'#10'setUTCDate 1.9,2.9 -302419200' +
      '000 -302419200000'#10'setUTCDate Infinity NaN NaN'#10'setUTCDate Infinity NaN NaN'#10'setUTCDate Infinity' +
      ' NaN NaN'#10'setUTCDate 3 999481600000 999481600000'#10'setUTCDate 3 NaN NaN'#10'setUTCDate 3 -3022464000' +
      '00 -302246400000'#10'setUTCDate 1000000000 NaN NaN'#10'setUTCDate 1000000000 NaN NaN'#10'setUTCDate 10000' +
      '00000 NaN NaN'#10'setUTCDate 99,1 1007776000000 1007776000000'#10'setUTCDate 99,1 NaN NaN'#10'setUTCDate ' +
      '99,1 -293952000000 -293952000000'#10'setUTCDate 100,1,1 1007862400000 1007862400000'#10'setUTCDate 100,1,' +
      '1 NaN NaN'#10'setUTCDate 100,1,1 -293865600000 -293865600000'#10'setUTCDate [object Object] 999827200000 ' +
      '999827200000'#10'setUTCDate [object Object] NaN NaN'#10'setUTCDate [object Object] -301900800000 -3019008' +
      '00000'#10'setUTCFullYear  NaN NaN'#10'setUTCFullYear  NaN NaN'#10'setUTCFullYear  NaN NaN'#10'setUTCFullY' +
      'ear 1 -62113904000000 -62113904000000'#10'setUTCFullYear 1 -62135596800000 -62135596800000'#10'setUTCFull' +
      'Year 1 -62120064000000 -62120064000000'#10'setUTCFullYear 1,2 -62129801600000 -62129801600000'#10'setUTCF' +
      'ullYear 1,2 -62130499200000 -62130499200000'#10'setUTCFullYear 1,2 -62128012800000 -62128012800000'#10'se' +
      'tUTCFullYear 1,2,3 -62130320000000 -62130320000000'#10'setUTCFullYear 1,2,3 -62130326400000 -621303264000' +
      '00'#10'setUTCFullYear 1,2,3 -62130259200000 -62130259200000'#10'setUTCFullYear 5,6,7,8 -61993203200000 -6' +
      '1993203200000'#10'setUTCFullYear 5,6,7,8 -61993209600000 -61993209600000'#10'setUTCFullYear 5,6,7,8 -6199' +
      '3142400000 -61993142400000'#10'setUTCFullYear NaN NaN NaN'#10'setUTCFullYear NaN NaN NaN'#10'setUTCFullYe' +
      'ar NaN NaN NaN'#10'setUTCFullYear 1,NaN NaN NaN'#10'setUTCFullYear 1,NaN NaN NaN'#10'setUTCFullYear 1,NaN' +
      ' NaN NaN'#10'setUTCFullYear -1,-2,-3,-4 -62204364800000 -62204364800000'#10'setUTCFullYear -1,-2,-3,-4 -6' +
      '2204371200000 -62204371200000'#10'setUTCFullYear -1,-2,-3,-4 -62204304000000 -62204304000000'#10'setUTCFu' +
      'llYear 1.9,2.9 -62129801600000 -62129801600000'#10'setUTCFullYear 1.9,2.9 -62130499200000 -62130499200000' +
      #10'setUTCFullYear 1.9,2.9 -62128012800000 -62128012800000'#10'setUTCFullYear Infinity NaN NaN'#10'setUTCF' +
      'ullYear Infinity NaN NaN'#10'setUTCFullYear Infinity NaN NaN'#10'setUTCFullYear 3 -62050832000000 -620508' +
      '32000000'#10'setUTCFullYear 3 -62072524800000 -62072524800000'#10'setUTCFullYear 3 -62056992000000 -62056' +
      '992000000'#10'setUTCFullYear 1000000000 NaN NaN'#10'setUTCFullYear 1000000000 NaN NaN'#10'setUTCFullYear ' +
      '1000000000 NaN NaN'#10'setUTCFullYear 99,1 -59039619200000 -59039619200000'#10'setUTCFullYear 99,1 -59040' +
      '316800000 -59040316800000'#10'setUTCFullYear 99,1 -59037830400000 -59037830400000'#10'setUTCFullYear 100,' +
      '1,1 -59008774400000 -59008774400000'#10'setUTCFullYear 100,1,1 -59008780800000 -59008780800000'#10'setUTC' +
      'FullYear 100,1,1 -59008713600000 -59008713600000'#10'setUTCFullYear [object Object] -61924601600000 -6192' +
      '4601600000'#10'setUTCFullYear [object Object] -61946294400000 -61946294400000'#10'setUTCFullYear [object ' +
      'Object] -61930761600000 -61930761600000'#10'setUTCHours  NaN NaN'#10'setUTCHours  NaN NaN'#10'setUTCHours' +
      '  NaN NaN'#10'setUTCHours 1 1000000000000 1000000000000'#10'setUTCHours 1 NaN NaN'#10'setUTCHours 1 -3000' +
      '61200000 -300061200000'#10'setUTCHours 1,2 999997360000 999997360000'#10'setUTCHours 1,2 NaN NaN'#10'setU' +
      'TCHours 1,2 -300063480000 -300063480000'#10'setUTCHours 1,2,3 999997323000 999997323000'#10'setUTCHours 1' +
      ',2,3 NaN NaN'#10'setUTCHours 1,2,3 -300063477000 -300063477000'#10'setUTCHours 5,6,7,8 1000011967008 1000' +
      '011967008'#10'setUTCHours 5,6,7,8 NaN NaN'#10'setUTCHours 5,6,7,8 -300048832992 -300048832992'#10'setUTCH' +
      'ours NaN NaN NaN'#10'setUTCHours NaN NaN NaN'#10'setUTCHours NaN NaN NaN'#10'setUTCHours 1,NaN NaN NaN'#10 +
      'setUTCHours 1,NaN NaN NaN'#10'setUTCHours 1,NaN NaN NaN'#10'setUTCHours -1,-2,-3,-4 999989876996 99998987' +
      '6996'#10'setUTCHours -1,-2,-3,-4 NaN NaN'#10'setUTCHours -1,-2,-3,-4 -300070923004 -300070923004'#10'setU' +
      'TCHours 1.9,2.9 999997360000 999997360000'#10'setUTCHours 1.9,2.9 NaN NaN'#10'setUTCHours 1.9,2.9 -300063' +
      '480000 -300063480000'#10'setUTCHours Infinity NaN NaN'#10'setUTCHours Infinity NaN NaN'#10'setUTCHours In' +
      'finity NaN NaN'#10'setUTCHours 3 1000007200000 1000007200000'#10'setUTCHours 3 NaN NaN'#10'setUTCHours 3 ' +
      '-300054000000 -300054000000'#10'setUTCHours 1000000000 3600999996400000 3600999996400000'#10'setUTCHours ' +
      '1000000000 NaN NaN'#10'setUTCHours 1000000000 3599699935200000 3599699935200000'#10'setUTCHours 99,1 1000' +
      '350100000 1000350100000'#10'setUTCHours 99,1 NaN NaN'#10'setUTCHours 99,1 -299710740000 -299710740000'#10 +
      'setUTCHours 100,1,1 1000353661000 1000353661000'#10'setUTCHours 100,1,1 NaN NaN'#10'setUTCHours 100,1,1 -' +
      '299707139000 -299707139000'#10'setUTCHours [object Object] 1000021600000 1000021600000'#10'setUTCHours [o' +
      'bject Object] NaN NaN'#10'setUTCHours [object Object] -300039600000 -300039600000'#10'setUTCMilliseconds ' +
      ' NaN NaN'#10'setUTCMilliseconds  NaN NaN'#10'setUTCMilliseconds  NaN NaN'#10'setUTCMilliseconds 1 1000000' +
      '000001 1000000000001'#10'setUTCMilliseconds 1 NaN NaN'#10'setUTCMilliseconds 1 -299999999999 -29999999999' +
      '9'#10'setUTCMilliseconds 1,2 1000000000001 1000000000001'#10'setUTCMilliseconds 1,2 NaN NaN'#10'setUTCMil' +
      'liseconds 1,2 -299999999999 -299999999999'#10'setUTCMilliseconds 1,2,3 1000000000001 1000000000001'#10'se' +
      'tUTCMilliseconds 1,2,3 NaN NaN'#10'setUTCMilliseconds 1,2,3 -299999999999 -299999999999'#10'setUTCMillise' +
      'conds 5,6,7,8 1000000000005 1000000000005'#10'setUTCMilliseconds 5,6,7,8 NaN NaN'#10'setUTCMilliseconds 5' +
      ',6,7,8 -299999999995 -299999999995'#10'setUTCMilliseconds NaN NaN NaN'#10'setUTCMilliseconds NaN NaN NaN'#10 +
      'setUTCMilliseconds NaN NaN NaN'#10'setUTCMilliseconds 1,NaN 1000000000001 1000000000001'#10'setUTCMillise' +
      'conds 1,NaN NaN NaN'#10'setUTCMilliseconds 1,NaN -299999999999 -299999999999'#10'setUTCMilliseconds -1,-2' +
      ',-3,-4 999999999999 999999999999'#10'setUTCMilliseconds -1,-2,-3,-4 NaN NaN'#10'setUTCMilliseconds -1,-2,' +
      '-3,-4 -300000000001 -300000000001'#10'setUTCMilliseconds 1.9,2.9 1000000000001 1000000000001'#10'setUTCMi' +
      'lliseconds 1.9,2.9 NaN NaN'#10'setUTCMilliseconds 1.9,2.9 -299999999999 -299999999999'#10'setUTCMilliseco' +
      'nds Infinity NaN NaN'#10'setUTCMilliseconds Infinity NaN NaN'#10'setUTCMilliseconds Infinity NaN NaN'#10's' +
      'etUTCMilliseconds 3 1000000000003 1000000000003'#10'setUTCMilliseconds 3 NaN NaN'#10'setUTCMilliseconds 3' +
      ' -299999999997 -299999999997'#10'setUTCMilliseconds 1000000000 1001000000000 1001000000000'#10'setUTCMill' +
      'iseconds 1000000000 NaN NaN'#10'setUTCMilliseconds 1000000000 -299000000000 -299000000000'#10'setUTCMilli' +
      'seconds 99,1 1000000000099 1000000000099'#10'setUTCMilliseconds 99,1 NaN NaN'#10'setUTCMilliseconds 99,1 ' +
      '-299999999901 -299999999901'#10'setUTCMilliseconds 100,1,1 1000000000100 1000000000100'#10'setUTCMillisec' +
      'onds 100,1,1 NaN NaN'#10'setUTCMilliseconds 100,1,1 -299999999900 -299999999900'#10'setUTCMilliseconds [o' +
      'bject Object] 1000000000007 1000000000007'#10'setUTCMilliseconds [object Object] NaN NaN'#10'setUTCMillis' +
      'econds [object Object] -299999999993 -299999999993'#10'setUTCMinutes  NaN NaN'#10'setUTCMinutes  NaN NaN'#10 +
      'setUTCMinutes  NaN NaN'#10'setUTCMinutes 1 999997300000 999997300000'#10'setUTCMinutes 1 NaN NaN'#10'setU' +
      'TCMinutes 1 -300002340000 -300002340000'#10'setUTCMinutes 1,2 999997262000 999997262000'#10'setUTCMinutes' +
      ' 1,2 NaN NaN'#10'setUTCMinutes 1,2 -300002338000 -300002338000'#10'setUTCMinutes 1,2,3 999997262003 99999' +
      '7262003'#10'setUTCMinutes 1,2,3 NaN NaN'#10'setUTCMinutes 1,2,3 -300002337997 -300002337997'#10'setUTCMin' +
      'utes 5,6,7,8 999997506007 999997506007'#10'setUTCMinutes 5,6,7,8 NaN NaN'#10'setUTCMinutes 5,6,7,8 -30000' +
      '2093993 -300002093993'#10'setUTCMinutes NaN NaN NaN'#10'setUTCMinutes NaN NaN NaN'#10'setUTCMinutes NaN N' +
      'aN NaN'#10'setUTCMinutes 1,NaN NaN NaN'#10'setUTCMinutes 1,NaN NaN NaN'#10'setUTCMinutes 1,NaN NaN NaN'#10 +
      'setUTCMinutes -1,-2,-3,-4 999997137997 999997137997'#10'setUTCMinutes -1,-2,-3,-4 NaN NaN'#10'setUTCMinut' +
      'es -1,-2,-3,-4 -300002462003 -300002462003'#10'setUTCMinutes 1.9,2.9 999997262000 999997262000'#10'setUTC' +
      'Minutes 1.9,2.9 NaN NaN'#10'setUTCMinutes 1.9,2.9 -300002338000 -300002338000'#10'setUTCMinutes Infinity ' +
      'NaN NaN'#10'setUTCMinutes Infinity NaN NaN'#10'setUTCMinutes Infinity NaN NaN'#10'setUTCMinutes 3 9999974' +
      '20000 999997420000'#10'setUTCMinutes 3 NaN NaN'#10'setUTCMinutes 3 -300002220000 -300002220000'#10'setUTC' +
      'Minutes 1000000000 60999997240000 60999997240000'#10'setUTCMinutes 1000000000 NaN NaN'#10'setUTCMinutes 1' +
      '000000000 59699997600000 59699997600000'#10'setUTCMinutes 99,1 1000003141000 1000003141000'#10'setUTCMinu' +
      'tes 99,1 NaN NaN'#10'setUTCMinutes 99,1 -299996459000 -299996459000'#10'setUTCMinutes 100,1,1 10000032010' +
      '01 1000003201001'#10'setUTCMinutes 100,1,1 NaN NaN'#10'setUTCMinutes 100,1,1 -299996398999 -299996398999'#10 +
      'setUTCMinutes [object Object] 999997660000 999997660000'#10'setUTCMinutes [object Object] NaN NaN'#10'set' +
      'UTCMinutes [object Object] -300001980000 -300001980000'#10'setUTCMonth  NaN NaN'#10'setUTCMonth  NaN NaN'#10 +
      'setUTCMonth  NaN NaN'#10'setUTCMonth 1 981683200000 981683200000'#10'setUTCMonth 1 NaN NaN'#10'setUTCMont' +
      'h 1 -310454400000 -310454400000'#10'setUTCMonth 1,2 981078400000 981078400000'#10'setUTCMonth 1,2 NaN NaN' +
      #10'setUTCMonth 1,2 -312787200000 -312787200000'#10'setUTCMonth 1,2,3 981078400000 981078400000'#10'setUTC' +
      'Month 1,2,3 NaN NaN'#10'setUTCMonth 1,2,3 -312787200000 -312787200000'#10'setUTCMonth 5,6,7,8 99179200000' +
      '0 991792000000'#10'setUTCMonth 5,6,7,8 NaN NaN'#10'setUTCMonth 5,6,7,8 -301987200000 -301987200000'#10'se' +
      'tUTCMonth NaN NaN NaN'#10'setUTCMonth NaN NaN NaN'#10'setUTCMonth NaN NaN NaN'#10'setUTCMonth 1,NaN NaN N' +
      'aN'#10'setUTCMonth 1,NaN NaN NaN'#10'setUTCMonth 1,NaN NaN NaN'#10'setUTCMonth -1,-2,-3,-4 975376000000 9' +
      '75376000000'#10'setUTCMonth -1,-2,-3,-4 NaN NaN'#10'setUTCMonth -1,-2,-3,-4 -318489600000 -318489600000'#10 +
      'setUTCMonth 1.9,2.9 981078400000 981078400000'#10'setUTCMonth 1.9,2.9 NaN NaN'#10'setUTCMonth 1.9,2.9 -31' +
      '2787200000 -312787200000'#10'setUTCMonth Infinity NaN NaN'#10'setUTCMonth Infinity NaN NaN'#10'setUTCMont' +
      'h Infinity NaN NaN'#10'setUTCMonth 3 986780800000 986780800000'#10'setUTCMonth 3 NaN NaN'#10'setUTCMonth ' +
      '3 -305270400000 -305270400000'#10'setUTCMonth 1000000000 NaN NaN'#10'setUTCMonth 1000000000 NaN NaN'#10's' +
      'etUTCMonth 1000000000 NaN NaN'#10'setUTCMonth 99,1 1238550400000 1238550400000'#10'setUTCMonth 99,1 NaN N' +
      'aN'#10'setUTCMonth 99,1 -55228800000 -55228800000'#10'setUTCMonth 100,1,1 1241142400000 1241142400000'#10 +
      'setUTCMonth 100,1,1 NaN NaN'#10'setUTCMonth 100,1,1 -52636800000 -52636800000'#10'setUTCMonth [object Obj' +
      'ect] 997321600000 997321600000'#10'setUTCMonth [object Object] NaN NaN'#10'setUTCMonth [object Object] -2' +
      '94729600000 -294729600000'#10'setUTCSeconds  NaN NaN'#10'setUTCSeconds  NaN NaN'#10'setUTCSeconds  NaN Na' +
      'N'#10'setUTCSeconds 1 999999961000 999999961000'#10'setUTCSeconds 1 NaN NaN'#10'setUTCSeconds 1 -29999999' +
      '9000 -299999999000'#10'setUTCSeconds 1,2 999999961002 999999961002'#10'setUTCSeconds 1,2 NaN NaN'#10'setU' +
      'TCSeconds 1,2 -299999998998 -299999998998'#10'setUTCSeconds 1,2,3 999999961002 999999961002'#10'setUTCSec' +
      'onds 1,2,3 NaN NaN'#10'setUTCSeconds 1,2,3 -299999998998 -299999998998'#10'setUTCSeconds 5,6,7,8 99999996' +
      '5006 999999965006'#10'setUTCSeconds 5,6,7,8 NaN NaN'#10'setUTCSeconds 5,6,7,8 -299999994994 -299999994994' +
      #10'setUTCSeconds NaN NaN NaN'#10'setUTCSeconds NaN NaN NaN'#10'setUTCSeconds NaN NaN NaN'#10'setUTCSecond' +
      's 1,NaN NaN NaN'#10'setUTCSeconds 1,NaN NaN NaN'#10'setUTCSeconds 1,NaN NaN NaN'#10'setUTCSeconds -1,-2,-' +
      '3,-4 999999958998 999999958998'#10'setUTCSeconds -1,-2,-3,-4 NaN NaN'#10'setUTCSeconds -1,-2,-3,-4 -30000' +
      '0001002 -300000001002'#10'setUTCSeconds 1.9,2.9 999999961002 999999961002'#10'setUTCSeconds 1.9,2.9 NaN N' +
      'aN'#10'setUTCSeconds 1.9,2.9 -299999998998 -299999998998'#10'setUTCSeconds Infinity NaN NaN'#10'setUTCSec' +
      'onds Infinity NaN NaN'#10'setUTCSeconds Infinity NaN NaN'#10'setUTCSeconds 3 999999963000 999999963000'#10 +
      'setUTCSeconds 3 NaN NaN'#10'setUTCSeconds 3 -299999997000 -299999997000'#10'setUTCSeconds 1000000000 1999' +
      '999960000 1999999960000'#10'setUTCSeconds 1000000000 NaN NaN'#10'setUTCSeconds 1000000000 700000000000 70' +
      '0000000000'#10'setUTCSeconds 99,1 1000000059001 1000000059001'#10'setUTCSeconds 99,1 NaN NaN'#10'setUTCSe' +
      'conds 99,1 -299999900999 -299999900999'#10'setUTCSeconds 100,1,1 1000000060001 1000000060001'#10'setUTCSe' +
      'conds 100,1,1 NaN NaN'#10'setUTCSeconds 100,1,1 -299999899999 -299999899999'#10'setUTCSeconds [object Obj' +
      'ect] 999999967000 999999967000'#10'setUTCSeconds [object Object] NaN NaN'#10'setUTCSeconds [object Object' +
      '] -299999993000 -299999993000'#10'setYear  NaN NaN'#10'setYear  NaN NaN'#10'setYear  NaN NaN'#10'setYear ' +
      '1 -2155756400000 -2155756400000'#10'setYear 1 -2177434800000 -2177434800000'#10'setYear 1 -2161916400000 ' +
      '-2161916400000'#10'setYear 1,2 -2155756400000 -2155756400000'#10'setYear 1,2 -2177434800000 -217743480000' +
      '0'#10'setYear 1,2 -2161916400000 -2161916400000'#10'setYear 1,2,3 -2155756400000 -2155756400000'#10'setYe' +
      'ar 1,2,3 -2177434800000 -2177434800000'#10'setYear 1,2,3 -2161916400000 -2161916400000'#10'setYear 5,6,7,' +
      '8 -2029526000000 -2029526000000'#10'setYear 5,6,7,8 -2051204400000 -2051204400000'#10'setYear 5,6,7,8 -20' +
      '35686000000 -2035686000000'#10'setYear NaN NaN NaN'#10'setYear NaN NaN NaN'#10'setYear NaN NaN NaN'#10'se' +
      'tYear 1,NaN -2155756400000 -2155756400000'#10'setYear 1,NaN -2177434800000 -2177434800000'#10'setYear 1,N' +
      'aN -2161916400000 -2161916400000'#10'setYear -1,-2,-3,-4 -62177059038000 -62177059038000'#10'setYear -1,-' +
      '2,-3,-4 -62198737438000 -62198737438000'#10'setYear -1,-2,-3,-4 -62183219038000 -62183219038000'#10'setYe' +
      'ar 1.9,2.9 -2155756400000 -2155756400000'#10'setYear 1.9,2.9 -2177434800000 -2177434800000'#10'setYear 1.' +
      '9,2.9 -2161916400000 -2161916400000'#10'setYear Infinity NaN NaN'#10'setYear Infinity NaN NaN'#10'setYear' +
      ' Infinity NaN NaN'#10'setYear 3 -2092684400000 -2092684400000'#10'setYear 3 -2114362800000 -2114362800000' +
      #10'setYear 3 -2098844400000 -2098844400000'#10'setYear 1000000000 NaN NaN'#10'setYear 1000000000 NaN NaN'#10 +
      'setYear 1000000000 NaN NaN'#10'setYear 99,1 936841600000 936841600000'#10'setYear 99,1 915166800000 91516' +
      '6800000'#10'setYear 99,1 930681600000 930681600000'#10'setYear 100,1,1 -58989763038000 -58989763038000'#10 +
      'setYear 100,1,1 -59011441438000 -59011441438000'#10'setYear 100,1,1 -58995923038000 -58995923038000'#10's' +
      'etYear [object Object] -1966454000000 -1966454000000'#10'setYear [object Object] -1988132400000 -19881324' +
      '00000'#10'setYear [object Object] -1972614000000 -1972614000000'#10'2020,0 1577854800000 1577836800000'#10 +
      '2020,5 1590984000000 1590969600000'#10'99,1 917845200000 917827200000'#10'2020,12,32,25,61,61,1001 161224' +
      '9322001 1612231322001'#10'2020,1,29.9 1582952400000 1582934400000'#10'NaN,1 NaN NaN'#10'275760,8,13 NaN 8' +
      '640000000000000'#10'275760,8,14 NaN NaN'#10'-271821,3,20 -8639999982238000 -8640000000000000'#10'-271821,' +
      '3,19 NaN NaN'#10'0,0 -2208970800000 -2208988800000'#10'-1,0 -62198737438000 -62198755200000'#10'100,0,1 -' +
      '59011441438000 -59011459200000'#10'2020,2,29,2,30 1585463400000 1585449000000'#10'2020,9,25,2,30 16036074' +
      '00000 1603593000000'#10'2020,9,25,1,30 1603603800000 1603589400000'#10'1970,0,1,0,0,0,-0.5 18000000 0'#10 +
      'NaN'#10'1577836800000'#10'Invalid Date'#10'0'#10'5'#10'1'#10'NaN'#10'string'#10'TypeError: this is not a ' +
      'Date object.'#10'TypeError: Method Date.prototype.setTime called on incompatible receiver #<Object>'#10'T' +
      'ypeError: Method Date.prototype.toString called on incompatible receiver #<Object>'#10'TypeError: this is' +
      ' not a Date object.'#10'RangeError: Invalid time value'#10'["1970-01-01T00:00:00.005Z",null]'#10'TypeErro' +
      'r: toISOString is not a function'#10'4'#10'TypeError: Invalid hint: foo'#10'5'#10'Wed Dec 31 1969 19:00:0' +
      '0 GMT-0500 (Eastern Standard Time)1'#10'4'#10'TypeError: Method Date.prototype [ @@toPrimitive ] called o' +
      'n incompatible receiver 5'#10'[Symbol.toPrimitive]'#10'TypeError: Method Date.prototype.getYear called on' +
      ' incompatible receiver 1'#10'length,name,prototype,now,parse,UTC'#10'true'#10'[object Date]'#10'true'#10't' +
      'rue'#10'8'#10'1'#10'0 49'#10'200000 1841229111'#10'400000 1323984755'#10'600000 379351071'#10'800000 1509' +
      '211088'#10'914885 204190295'#10'Wed Dec 31 1969 19:00:00 GMT-0500 (Eastern Standard Time) Wed May 20 2020' +
      ' 14:40:00 GMT-0400 (Eastern Daylight Time) Sun Sep 07 1969 02:13:20 GMT-0400 (Eastern Daylight Time)'#10),
    (Name: 'disposable_stacks';
      Source: 'function t(f){try{print(String(f()))}catch(e){print(e.name+'': ''+e.message, e.error, e.suppressed)}}'#10 +
      'var log=[];'#10'function r(n,th){return {[Symbol.dispose](){log.push(n); if(th) throw new Error(n)}}}'#10 +
      'function ar(n,th){return {async [Symbol.asyncDispose](){log.push(n); if(th) throw new Error(n)}}}'#10't((' +
      ')=>{using a=r(1); using b=r(2); using c=null; log.push(''body'')}); print(log); log=[];'#10't(()=>{using ' +
      'a=r(1,1); using b=r(2,1); throw new Error(''body'')}); print(log); log=[];'#10't(()=>{using a=5});t(()=>{' +
      'using a={}});t(()=>{using a={[Symbol.dispose]:5}});'#10'for (const k of [''use'',''dispose'',''adopt'',''' +
      'defer'',''move'',''disposed'']) { t(()=>DisposableStack.prototype[k]);t(()=>DisposableStack.prototype.dis' +
      'pose.call({}));}'#10'for (const C of [DisposableStack,AsyncDisposableStack]) {'#10' t(()=>C());t(()=>C.le' +
      'ngth+C.name);t(()=>Object.getOwnPropertyNames(C.prototype));t(()=>Object.getOwnPropertySymbols(C.prototyp' +
      'e).map(String));'#10' t(()=>{let s=new C; s.use(5)});t(()=>{let s=new C; s.adopt(5)});t(()=>{let s=new C;' +
      ' s.defer(5)});t(()=>{let s=new C; s.use({})});'#10' t(()=>{let s=new C; print(s.use(null),s.use(undefined' +
      '),s.adopt(3,x=>log.push(''ad''+x)),s.defer(()=>log.push(''d''))); let u=s.move(); print(s.disposed,u.disp' +
      'osed, String(u)); (u.dispose||u.disposeAsync).call(u); print(u.disposed); s.use(null)});'#10' for(const m' +
      ' of [''use'',''adopt'',''defer'',''move'']) t(()=>{let s=new C;(s.dispose||s.disposeAsync).call(s); s[m](' +
      'null,()=>1)});'#10' t(()=>C.prototype.use.call({}));'#10' t(()=>Object.getOwnPropertyDescriptor(C.prototy' +
      'pe,''disposed'').get.call({}));'#10' t(()=>{class D extends C{}; let d=new D; return d instanceof C && d.' +
      'use===C.prototype.use});'#10'}'#10'print(log); log=[];'#10'print(AsyncDisposableStack.prototype.disposeAs' +
      'ync===AsyncDisposableStack.prototype[Symbol.asyncDispose]);'#10'AsyncDisposableStack.prototype.disposeAsy' +
      'nc.call(3).catch(e=>print(e));'#10'let n=0; (function tick(){log.push(''t''+n); if(n++<14) Promise.resolv' +
      'e().then(tick)})();'#10'(async()=>{'#10' async function f(){ await using a=ar(''a'',1); using b=r(''b'',1' +
      '); await using c=null; await using d=r(''d'',1); using e=r(''e''); log.push(''body''); return 7}'#10' try' +
      ' { print(await f()) } catch(e){ print(e.name,e.message,e.error,e.suppressed, e.suppressed.error,e.suppres' +
      'sed.suppressed)}'#10' print(log);log=[];'#10' {await using x=undefined; log.push(''x'')} log.push(''after' +
      ''');'#10' for (await using y of [ar(''p''),ar(''q'')]) log.push(''loop'');'#10' for (using y of [r(''p'')' +
      ',r(''q'')]) log.push(''loop'');'#10' let s=new AsyncDisposableStack; s.use(r(''1''));s.use(ar(''2'',1));s' +
      '.use(null);s.defer(()=>{throw 5});s.adopt(4,async v=>{log.push(v)});'#10' try{await s.disposeAsync()}catc' +
      'h(e){print(e,e.error,e.suppressed)}'#10' print(await s.disposeAsync());'#10' print(log);'#10' try{ await ' +
      'using z={}}catch(e){print(e)}'#10' try{ await using z={[Symbol.asyncDispose]:3}}catch(e){print(e)}'#10' t' +
      'ry{ await using z=3}catch(e){print(e)}'#10'})();'#10;
      Printed: 'undefined'#10'body,2,1'#10'SuppressedError: An error was suppressed during disposal Error: 1 SuppressedEr' +
      'ror: An error was suppressed during disposal'#10'2,1'#10'TypeError: An object is expected with `using` de' +
      'clarations undefined undefined'#10'TypeError: Symbol(Symbol.dispose) is not a function undefined undefine' +
      'd'#10'TypeError: Symbol(Symbol.dispose) is not a function undefined undefined'#10'function use() { [nativ' +
      'e code] }'#10'TypeError: Method DisposableStack.prototype.dispose called on incompatible receiver #<Objec' +
      't> undefined undefined'#10'function dispose() { [native code] }'#10'TypeError: Method DisposableStack.pro' +
      'totype.dispose called on incompatible receiver #<Object> undefined undefined'#10'function adopt() { [nati' +
      've code] }'#10'TypeError: Method DisposableStack.prototype.dispose called on incompatible receiver #<Obje' +
      'ct> undefined undefined'#10'function defer() { [native code] }'#10'TypeError: Method DisposableStack.prot' +
      'otype.dispose called on incompatible receiver #<Object> undefined undefined'#10'function move() { [native' +
      ' code] }'#10'TypeError: Method DisposableStack.prototype.dispose called on incompatible receiver #<Object' +
      '> undefined undefined'#10'TypeError: Method get DisposableStack.prototype.disposed called on incompatible' +
      ' receiver #<DisposableStack> undefined undefined'#10'TypeError: Method DisposableStack.prototype.dispose ' +
      'called on incompatible receiver #<Object> undefined undefined'#10'TypeError: Constructor DisposableStack ' +
      'requires ''new'' undefined undefined'#10'0DisposableStack'#10'constructor,use,dispose,adopt,defer,move,di' +
      'sposed'#10'Symbol(Symbol.dispose),Symbol(Symbol.toStringTag)'#10'TypeError: An object is expected with `u' +
      'sing` declarations undefined undefined'#10'TypeError: undefined is not a function undefined undefined'#10 +
      'TypeError: 5 is not a function undefined undefined'#10'TypeError: Symbol(Symbol.dispose) is not a functio' +
      'n undefined undefined'#10'null undefined 3 undefined'#10'true false [object DisposableStack]'#10'true'#10 +
      'ReferenceError: Cannot call DisposableStack.prototype.use on an already-disposed DisposableStack undefine' +
      'd undefined'#10'ReferenceError: Cannot call DisposableStack.prototype.use on an already-disposed Disposab' +
      'leStack undefined undefined'#10'ReferenceError: Cannot call DisposableStack.prototype.adopt on an already' +
      '-disposed DisposableStack undefined undefined'#10'ReferenceError: Cannot call DisposableStack.prototype.d' +
      'efer on an already-disposed DisposableStack undefined undefined'#10'ReferenceError: Cannot call Disposabl' +
      'eStack.prototype.move on an already-disposed DisposableStack undefined undefined'#10'TypeError: Method Di' +
      'sposableStack.prototype.use called on incompatible receiver #<Object> undefined undefined'#10'TypeError: ' +
      'Method get DisposableStack.prototype.disposed called on incompatible receiver #<Object> undefined undefin' +
      'ed'#10'true'#10'TypeError: Constructor AsyncDisposableStack requires ''new'' undefined undefined'#10'0Asy' +
      'ncDisposableStack'#10'constructor,use,disposeAsync,adopt,defer,move,disposed'#10'Symbol(Symbol.asyncDispo' +
      'se),Symbol(Symbol.toStringTag)'#10'TypeError: An object is expected with `using` declarations undefined u' +
      'ndefined'#10'TypeError: undefined is not a function undefined undefined'#10'TypeError: 5 is not a functio' +
      'n undefined undefined'#10'TypeError: Symbol(Symbol.dispose) is not a function undefined undefined'#10'nul' +
      'l undefined 3 undefined'#10'true false [object AsyncDisposableStack]'#10'true'#10'ReferenceError: Cannot ' +
      'call AsyncDisposableStack.prototype.use on an already-disposed DisposableStack undefined undefined'#10'Re' +
      'ferenceError: Cannot call AsyncDisposableStack.prototype.use on an already-disposed DisposableStack undef' +
      'ined undefined'#10'ReferenceError: Cannot call AsyncDisposableStack.prototype.adopt on an already-dispose' +
      'd DisposableStack undefined undefined'#10'ReferenceError: Cannot call AsyncDisposableStack.prototype.defe' +
      'r on an already-disposed DisposableStack undefined undefined'#10'ReferenceError: Cannot call AsyncDisposa' +
      'bleStack.prototype.move on an already-disposed DisposableStack undefined undefined'#10'TypeError: Method ' +
      'AsyncDisposableStack.prototype.use called on incompatible receiver #<Object> undefined undefined'#10'Type' +
      'Error: Method get AsyncDisposableStack.prototype.disposed called on incompatible receiver #<Object> undef' +
      'ined undefined'#10'true'#10'd,ad3,d'#10'true'#10'TypeError: Receiver is not an AsyncDisposableStack'#10'S' +
      'uppressedError An error was suppressed during disposal Error: a SuppressedError: An error was suppressed ' +
      'during disposal Error: b Error: d'#10't0,body,e,d,ad3,t1,b,a,t2,t3'#10'SuppressedError: An error was supp' +
      'ressed during disposal Error: 2 5'#10'undefined'#10'x,t4,after,loop,p,t5,loop,q,t6,loop,p,loop,q,4,t7,2,t' +
      '8,1,t9,t10,t11'#10'TypeError: Symbol(Symbol.dispose) is not a function'#10'TypeError: Symbol(Symbol.async' +
      'Dispose) is not a function'#10'TypeError: An object is expected with `using` declarations'#10),
    (Name: 'error_calls';
      Source: 'function t(f){try{print(f())}catch(e){print(String(e))}}'#10'class B{}'#10'for (let r of [1,"",null,undef' +
      'ined,Symbol(),{},[]]) { t(()=>typeof new (class extends B{constructor(){super();return r}})); t(()=>typeo' +
      'f new (class extends B{constructor(){return r}})); t(()=>typeof new (class {constructor(){return r}}));}'#10 +
      't(()=>class C {[a.b = "foo"]() {}}); var a={}; t(()=>class C {[a.b = "foo"]() {}});'#10't(()=>eval(''var ' +
      'x; let y; ()=>y'')); t(()=>eval(''let foo = 1; function lazy() { foo = 2; } lazy(); foo;''));'#10't(()=>{' +
      'let q=1; eval(''var q=2'')}); t(()=>{let q=1; {eval(''var q=2'')}}); t(()=>{ {let q=1;} eval(''var q=2'')' +
      '; return q});'#10'var x=3; (function(){ eval(''var x=5; let y; ()=>y''); print(x)})();'#10't(()=>{ eval("' +
      'var z1; let z1") });'#10'print(Math.log1p(1.7976931348623157e308), Math.log1p(1e300), Math.log1p(-1), Mat' +
      'h.log1p(1e-300), Math.log1p(Infinity),Math.log1p(2**60));'#10't(()=>new class B extends A(eval) { }); t((' +
      ')=>undefined.prototype);'#10't(()=>[].foo()); t(()=>{let u; u()}); t(()=>{let u={a:{}}; u.a.b()}); t(()=>' +
      '{let u={a:{}}; u.a[''b'']()}); t(()=>{let u={a:{}}; new u.a.b}); t(()=>{let [q]=1}); t(()=>{let u=[]; u[0' +
      ']()}); t(()=>{null.x=3});'#10't(()=>Function("});(function(){")); t(()=>Function("a","b){")); t(()=>Funct' +
      'ion("/*","*/){"));t(()=>Function("a,","return 1")(2));'#10'var u; t(()=>u.foo.bar); t(()=>u[Symbol.iterat' +
      'or]); t(()=>{for (let k of u);}); t(()=>{let {a:{b}}={}}); t(()=>{let {a}=null});'#10't(()=>{ delete null' +
      '.x}); t(()=>{ ''use strict''; delete Object.freeze({x:1}).x}); t(()=>1 in 1); t(()=>({}) instanceof 3); t' +
      '(()=>({}) instanceof (()=>1));'#10;
      Printed: 'TypeError: Derived constructors may only return object or undefined'#10'TypeError: Derived constructors m' +
      'ay only return object or undefined'#10'object'#10'TypeError: Derived constructors may only return object ' +
      'or undefined'#10'TypeError: Derived constructors may only return object or undefined'#10'object'#10'TypeE' +
      'rror: Derived constructors may only return object or undefined'#10'TypeError: Derived constructors may on' +
      'ly return object or undefined'#10'object'#10'object'#10'ReferenceError: Must call super constructor in de' +
      'rived class before accessing ''this'' or returning from derived constructor'#10'object'#10'TypeError: Der' +
      'ived constructors may only return object or undefined'#10'TypeError: Derived constructors may only return' +
      ' object or undefined'#10'object'#10'object'#10'object'#10'object'#10'object'#10'object'#10'object'#10'Typ' +
      'eError: Cannot set properties of undefined (setting ''b'')'#10'class C {[a.b = "foo"]() {}}'#10'()=>y'#10 +
      '2'#10'SyntaxError: Identifier ''q'' has already been declared'#10'SyntaxError: Identifier ''q'' has alrea' +
      'dy been declared'#10'2'#10'5'#10'SyntaxError: Identifier ''z1'' has already been declared'#10'709.7827128' +
      '93384 690.7755278982137 -Infinity 1e-300 Infinity 41.58883083359672'#10'ReferenceError: A is not defined'#10 +
      'TypeError: Cannot read properties of undefined (reading ''prototype'')'#10'TypeError: [].foo is not a fun' +
      'ction'#10'TypeError: u is not a function'#10'TypeError: u.a.b is not a function'#10'TypeError: u.a.b is n' +
      'ot a function'#10'TypeError: u.a.b is not a constructor'#10'TypeError: 1 is not iterable'#10'TypeError: u' +
      '[0] is not a function'#10'TypeError: Cannot set properties of null (setting ''x'')'#10'SyntaxError: Singl' +
      'e function literal required'#10'SyntaxError: Unexpected token '')'''#10'SyntaxError: Unexpected end of ar' +
      'g string'#10'1'#10'TypeError: Cannot read properties of undefined (reading ''foo'')'#10'TypeError: undefi' +
      'ned is not iterable (cannot read property Symbol(Symbol.iterator))'#10'TypeError: u is not iterable'#10'T' +
      'ypeError: Cannot read properties of undefined (reading ''b'')'#10'TypeError: Cannot destructure property ' +
      '''a'' of ''null'' as it is null.'#10'TypeError: Cannot convert undefined or null to object'#10'TypeError:' +
      ' Cannot delete property ''x'' of #<Object>'#10'TypeError: Cannot use ''in'' operator to search for ''1'' ' +
      'in 1'#10'TypeError: Right-hand side of ''instanceof'' is not an object'#10'TypeError: Function has non-ob' +
      'ject prototype ''undefined'' in instanceof check'#10),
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
    (Name: 'operators';
      Source: '// Every operator with values of every kind on both sides, also when one side is a constant and when a ju' +
      'mp follows.'#10'// Machine code has quick ways for some of them, and has to agree with the interpreter on' +
      ' all.'#10'const values = [0, 1, -1, 2, 31, 32, 255, 1073741823, -1073741824, 1073741824, 2147483647, -214' +
      '7483648, 4294967295, 0.5,'#10'  -1.5, -0, NaN, Infinity, -Infinity, 1e300, '''', ''a'', ''12'', ''a longe' +
      'r text that is no name'', true, false, null, undefined,'#10'  3n, -7n, Symbol.iterator, {}, [], [5], { va' +
      'lueOf() { return 9; } }, function f() {}, /x/, new Date(5)];'#10'const show = (v) => {'#10'  if (Object.i' +
      's(v, -0)) return ''-0'';'#10'  if (typeof v === ''object'' && v !== null) return Object.prototype.toStrin' +
      'g.call(v);'#10'  return typeof v + '':'' + (typeof v === ''function'' ? v.name : String(v));'#10'};'#10'/' +
      '/ one number for a list of texts, so that what is expected stays short'#10'const digest = (texts) => {'#10 +
      '  let h = 0;'#10'  for (const t of texts) for (let i = 0; i < t.length; i++) h = (Math.imul(h, 31) + t.ch' +
      'arCodeAt(i)) | 0;'#10'  return h >>> 0;'#10'};'#10'const attempt = (f, a, b) => { try { return show(f(a, ' +
      'b)); } catch (e) { return e.name + '' '' + e.message; } };'#10#10'const binary = [''+'', ''-'', ''*'', ''' +
      '/'', ''%'', ''**'', ''&'', ''|'', ''^'', ''<<'', ''>>'', ''>>>'', ''<'', ''>'', ''<='', ''>='', ''=='', ''' +
      '!='', ''==='','#10'  ''!=='', ''&&'', ''||'', ''??'', ''in'', ''instanceof'', '',''];'#10'for (const op o' +
      'f binary) {'#10'  const plain = new Function(''a'', ''b'', `return a ${op} b`);'#10'  const jump = new Fu' +
      'nction(''a'', ''b'', `if (a ${op} b) return ''yes''; else return ''no''`);'#10'  const not = new Function' +
      '(''a'', ''b'', `return !(a ${op} b)`);'#10'  const loop = new Function(''a'', ''b'', `var n = 0; while (a' +
      ' ${op} b) { if (++n > 2) break; } return n`);'#10'  const texts = [];'#10'  for (const a of values) for (' +
      'const b of values) for (const f of [plain, jump, not, loop]) texts.push(attempt(f, a, b));'#10'  print(op' +
      ', digest(texts));'#10'}'#10#10'// the constants that have bytecodes of their own, and some that do not fi' +
      't into one byte'#10'for (const op of binary) {'#10'  const texts = [];'#10'  for (const c of [''0'', ''1''' +
      ', ''-1'', ''5'', ''31'', ''100'', ''1000'', ''100000'', ''1073741823'', ''null'', ''undefined'', ''true''' +
      ', ''"a"'']) {'#10'    if (op === ''**'' && c[0] === ''-'') continue;'#10'    const right = new Function(''' +
      'a'', `return a ${op} ${c}`);'#10'    const jump = new Function(''a'', `return a ${op} ${c} ? ''yes'' : ''' +
      'no''`);'#10'    for (const a of values) texts.push(attempt(right, a), attempt(jump, a));'#10'  }'#10'  pr' +
      'int(op, digest(texts));'#10'}'#10#10'for (const op of [''-'', ''+'', ''~'', ''!'', ''!!'', ''typeof '', ''' +
      'void '', ''++'', ''--'']) {'#10'  const f = new Function(''a'', `return ${op}a`);'#10'  const texts = val' +
      'ues.map((a) => attempt(f, a));'#10'  print(op, digest(texts), texts.slice(0, 16).join('' ''));'#10'}'#10#10 +
      'for (const type of [''number'', ''string'', ''symbol'', ''boolean'', ''bigint'', ''undefined'', ''functio' +
      'n'', ''object'', ''other''])'#10'  print(type, values.map((a) => +new Function(''a'', `return typeof a ==' +
      '= ''${type}''`)(a)).join(''''));'#10#10'// what is undefined or null, asked in the ways that become a byt' +
      'ecode of their own'#10'const nullish = [(a) => a == null, (a) => a != null, (a) => a === null, (a) => a =' +
      '== undefined, (a) => a?.x, (a) => a ?? 1,'#10'  (a) => !1 === a || null == a, (a, b = 3) => (a === void 0' +
      ' ? b : 4)];'#10'for (const f of nullish) print(digest(values.map((a) => attempt(f, a))));'#10#10'// eleme' +
      'nts: whole numbers, others, names, too far, below 0; of arrays with holes, of numbers, and of texts'#10'c' +
      'onst lists = () => [[1, 2, 3], [1.5, 2.5], [''a'', , ''c''], [], ''text'', new Uint8Array([7, 8]), new Fl' +
      'oat64Array([0.1, 2]),'#10'  { 0: ''zero'', name: ''n'' }, Object.freeze([1, 2])];'#10'const read = (a, i)' +
      ' => a[i];'#10'const write = (a, i, v) => { a[i] = v; return a.length; };'#10'const strictly = (a, i, v) =' +
      '> { ''use strict''; a[i] = v; return a.length; };'#10'for (const i of [0, 1, 2, 3, 5, -1, 1.5, ''0'', ''1' +
      ''', ''name'', ''length'', 4294967295, NaN]) {'#10'  print(String(i), lists().map((l) => attempt(read, l, ' +
      'i)).join('' ''));'#10'  for (const f of [write, strictly])'#10'    print(String(i), lists().map((l) => at' +
      'tempt(() => f(l, i, 2) + ''/'' + Array.from(l).join())).join('' ''));'#10'}'#10;
      Printed: '+ 306001708'#10'- 1543276371'#10'* 4267675254'#10'/ 1932265396'#10'% 516337895'#10'** 3592040230'#10'& 15' +
      '66226163'#10'| 2061369329'#10'^ 335791878'#10'<< 3117801620'#10'>> 1348692030'#10'>>> 2587274458'#10'< 24' +
      '27956136'#10'> 3671294664'#10'<= 2362159909'#10'>= 700646789'#10'== 3146549613'#10'!= 3267182509'#10'=== ' +
      '3797423197'#10'!== 2178255037'#10'&& 3017666170'#10'|| 3574939394'#10'?? 812394104'#10'in 191057856'#10'i' +
      'nstanceof 1055542296'#10', 1597934828'#10'+ 2272309263'#10'- 1324340057'#10'* 1749361249'#10'/ 2647567168' +
      #10'% 3499569212'#10'** 3146543476'#10'& 1974544783'#10'| 102011173'#10'^ 1380071581'#10'<< 3256717200'#10 +
      '>> 41377326'#10'>>> 2278141136'#10'< 1176683367'#10'> 3480117500'#10'<= 2803109077'#10'>= 811575914'#10'=' +
      '= 1653651096'#10'!= 825944522'#10'=== 3985870448'#10'!== 2788692466'#10'&& 2966349094'#10'|| 2872273972'#10 +
      '?? 4166924040'#10'in 3903399090'#10'instanceof 1915260460'#10', 169727860'#10'- 4037686462 -0 number:-1 n' +
      'umber:1 number:-2 number:-31 number:-32 number:-255 number:-1073741823 number:1073741824 number:-10737418' +
      '24 number:-2147483647 number:2147483648 number:-4294967295 number:-0.5 number:1.5 number:0'#10'+ 41392960' +
      '61 number:0 number:1 number:-1 number:2 number:31 number:32 number:255 number:1073741823 number:-10737418' +
      '24 number:1073741824 number:2147483647 number:-2147483648 number:4294967295 number:0.5 number:-1.5 -0'#10 +
      '~ 2465048224 number:-1 number:-2 number:0 number:-3 number:-32 number:-33 number:-256 number:-1073741824 ' +
      'number:1073741823 number:-1073741825 number:-2147483648 number:2147483647 number:0 number:-1 number:0 num' +
      'ber:-1'#10'! 1818330257 boolean:true boolean:false boolean:false boolean:false boolean:false boolean:fals' +
      'e boolean:false boolean:false boolean:false boolean:false boolean:false boolean:false boolean:false boole' +
      'an:false boolean:false boolean:true'#10'!! 3343213905 boolean:false boolean:true boolean:true boolean:tru' +
      'e boolean:true boolean:true boolean:true boolean:true boolean:true boolean:true boolean:true boolean:true' +
      ' boolean:true boolean:true boolean:true boolean:false'#10'typeof  4187754577 string:number string:number ' +
      'string:number string:number string:number string:number string:number string:number string:number string:' +
      'number string:number string:number string:number string:number string:number string:number'#10'void  3589' +
      '241536 undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:undefine' +
      'd undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:undefined und' +
      'efined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefine' +
      'd:undefined'#10'++ 2691983845 number:1 number:2 number:0 number:3 number:32 number:33 number:256 number:1' +
      '073741824 number:-1073741823 number:1073741825 number:2147483648 number:-2147483647 number:4294967296 num' +
      'ber:1.5 number:-0.5 number:1'#10'-- 626340761 number:-1 number:0 number:-2 number:1 number:30 number:31 n' +
      'umber:254 number:1073741822 number:-1073741825 number:1073741823 number:2147483646 number:-2147483649 num' +
      'ber:4294967294 number:-0.5 number:-2.5 number:-1'#10'number 11111111111111111111000000000000000000'#10'st' +
      'ring 00000000000000000000111100000000000000'#10'symbol 00000000000000000000000000000010000000'#10'boolean' +
      ' 00000000000000000000000011000000000000'#10'bigint 00000000000000000000000000001100000000'#10'undefined 0' +
      '0000000000000000000000000010000000000'#10'function 00000000000000000000000000000000000100'#10'object 0000' +
      '0000000000000000000000100001111011'#10'other 00000000000000000000000000000000000000'#10'1854592128'#10'42' +
      '8992032'#10'3311853681'#10'2005419569'#10'3589241536'#10'1921219882'#10'3358342673'#10'294854385'#10'0 nu' +
      'mber:1 number:1.5 string:a undefined:undefined string:t number:7 number:0.1 string:zero number:1'#10'0 st' +
      'ring:3/2,2,3 string:2/2,2.5 string:3/2,,c string:1/2 string:4/t,e,x,t string:2/2,8 string:2/2,2 string:un' +
      'defined/ string:2/1,2'#10'0 string:3/2,2,3 string:2/2,2.5 string:3/2,,c string:1/2 TypeError Cannot assig' +
      'n to read only property ''0'' of string ''text'' string:2/2,8 string:2/2,2 string:undefined/ TypeError Ca' +
      'nnot assign to read only property ''0'' of object ''[object Array]'''#10'1 number:2 number:2.5 undefined:' +
      'undefined undefined:undefined string:e number:8 number:2 undefined:undefined number:2'#10'1 string:3/1,2,' +
      '3 string:2/1.5,2 string:3/a,2,c string:2/,2 string:4/t,e,x,t string:2/7,2 string:2/0.1,2 string:undefined' +
      '/ string:2/1,2'#10'1 string:3/1,2,3 string:2/1.5,2 string:3/a,2,c string:2/,2 TypeError Cannot assign to ' +
      'read only property ''1'' of string ''text'' string:2/7,2 string:2/0.1,2 string:undefined/ TypeError Canno' +
      't assign to read only property ''1'' of object ''[object Array]'''#10'2 number:3 undefined:undefined stri' +
      'ng:c undefined:undefined string:x undefined:undefined undefined:undefined undefined:undefined undefined:u' +
      'ndefined'#10'2 string:3/1,2,2 string:3/1.5,2.5,2 string:3/a,,2 string:3/,,2 string:4/t,e,x,t string:2/7,8' +
      ' string:2/0.1,2 string:undefined/ string:2/1,2'#10'2 string:3/1,2,2 string:3/1.5,2.5,2 string:3/a,,2 stri' +
      'ng:3/,,2 TypeError Cannot assign to read only property ''2'' of string ''text'' string:2/7,8 string:2/0.1' +
      ',2 string:undefined/ TypeError Cannot add property 2, object is not extensible'#10'3 undefined:undefined ' +
      'undefined:undefined undefined:undefined undefined:undefined string:t undefined:undefined undefined:undefi' +
      'ned undefined:undefined undefined:undefined'#10'3 string:4/1,2,3,2 string:4/1.5,2.5,,2 string:4/a,,c,2 st' +
      'ring:4/,,,2 string:4/t,e,x,t string:2/7,8 string:2/0.1,2 string:undefined/ string:2/1,2'#10'3 string:4/1,' +
      '2,3,2 string:4/1.5,2.5,,2 string:4/a,,c,2 string:4/,,,2 TypeError Cannot assign to read only property ''3' +
      ''' of string ''text'' string:2/7,8 string:2/0.1,2 string:undefined/ TypeError Cannot add property 3, obje' +
      'ct is not extensible'#10'5 undefined:undefined undefined:undefined undefined:undefined undefined:undefine' +
      'd undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:undefined'#10 +
      '5 string:6/1,2,3,,,2 string:6/1.5,2.5,,,,2 string:6/a,,c,,,2 string:6/,,,,,2 string:4/t,e,x,t string:2/7,' +
      '8 string:2/0.1,2 string:undefined/ string:2/1,2'#10'5 string:6/1,2,3,,,2 string:6/1.5,2.5,,,,2 string:6/a' +
      ',,c,,,2 string:6/,,,,,2 TypeError Cannot create property ''5'' on string ''text'' string:2/7,8 string:2/0' +
      '.1,2 string:undefined/ TypeError Cannot add property 5, object is not extensible'#10'-1 undefined:undefin' +
      'ed undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:undefined un' +
      'defined:undefined undefined:undefined undefined:undefined'#10'-1 string:3/1,2,3 string:2/1.5,2.5 string:3' +
      '/a,,c string:0/ string:4/t,e,x,t string:2/7,8 string:2/0.1,2 string:undefined/ string:2/1,2'#10'-1 string' +
      ':3/1,2,3 string:2/1.5,2.5 string:3/a,,c string:0/ TypeError Cannot create property ''-1'' on string ''tex' +
      't'' string:2/7,8 string:2/0.1,2 string:undefined/ TypeError Cannot add property -1, object is not extensi' +
      'ble'#10'1.5 undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:und' +
      'efined undefined:undefined undefined:undefined undefined:undefined undefined:undefined'#10'1.5 string:3/1' +
      ',2,3 string:2/1.5,2.5 string:3/a,,c string:0/ string:4/t,e,x,t string:2/7,8 string:2/0.1,2 string:undefin' +
      'ed/ string:2/1,2'#10'1.5 string:3/1,2,3 string:2/1.5,2.5 string:3/a,,c string:0/ TypeError Cannot create ' +
      'property ''1.5'' on string ''text'' string:2/7,8 string:2/0.1,2 string:undefined/ TypeError Cannot add pr' +
      'operty 1.5, object is not extensible'#10'0 number:1 number:1.5 string:a undefined:undefined string:t numb' +
      'er:7 number:0.1 string:zero number:1'#10'0 string:3/2,2,3 string:2/2,2.5 string:3/2,,c string:1/2 string:' +
      '4/t,e,x,t string:2/2,8 string:2/2,2 string:undefined/ string:2/1,2'#10'0 string:3/2,2,3 string:2/2,2.5 st' +
      'ring:3/2,,c string:1/2 TypeError Cannot assign to read only property ''0'' of string ''text'' string:2/2,' +
      '8 string:2/2,2 string:undefined/ TypeError Cannot assign to read only property ''0'' of object ''[object ' +
      'Array]'''#10'1 number:2 number:2.5 undefined:undefined undefined:undefined string:e number:8 number:2 und' +
      'efined:undefined number:2'#10'1 string:3/1,2,3 string:2/1.5,2 string:3/a,2,c string:2/,2 string:4/t,e,x,t' +
      ' string:2/7,2 string:2/0.1,2 string:undefined/ string:2/1,2'#10'1 string:3/1,2,3 string:2/1.5,2 string:3/' +
      'a,2,c string:2/,2 TypeError Cannot assign to read only property ''1'' of string ''text'' string:2/7,2 str' +
      'ing:2/0.1,2 string:undefined/ TypeError Cannot assign to read only property ''1'' of object ''[object Arr' +
      'ay]'''#10'name undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:' +
      'undefined undefined:undefined undefined:undefined string:n undefined:undefined'#10'name string:3/1,2,3 st' +
      'ring:2/1.5,2.5 string:3/a,,c string:0/ string:4/t,e,x,t string:2/7,8 string:2/0.1,2 string:undefined/ str' +
      'ing:2/1,2'#10'name string:3/1,2,3 string:2/1.5,2.5 string:3/a,,c string:0/ TypeError Cannot create proper' +
      'ty ''name'' on string ''text'' string:2/7,8 string:2/0.1,2 string:undefined/ TypeError Cannot add propert' +
      'y name, object is not extensible'#10'length number:3 number:2 number:3 number:0 number:4 number:2 number:' +
      '2 undefined:undefined number:2'#10'length string:2/1,2 string:2/1.5,2.5 string:2/a, string:2/, string:4/t' +
      ',e,x,t string:2/7,8 string:2/0.1,2 string:2/zero, string:2/1,2'#10'length string:2/1,2 string:2/1.5,2.5 s' +
      'tring:2/a, string:2/, TypeError Cannot assign to read only property ''length'' of string ''text'' TypeErr' +
      'or Cannot set property length of [object Object] which has only a getter TypeError Cannot set property le' +
      'ngth of [object Object] which has only a getter string:2/zero, TypeError Cannot assign to read only prope' +
      'rty ''length'' of object ''[object Array]'''#10'4294967295 undefined:undefined undefined:undefined undefi' +
      'ned:undefined undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:u' +
      'ndefined undefined:undefined'#10'4294967295 string:3/1,2,3 string:2/1.5,2.5 string:3/a,,c string:0/ strin' +
      'g:4/t,e,x,t string:2/7,8 string:2/0.1,2 string:undefined/ string:2/1,2'#10'4294967295 string:3/1,2,3 stri' +
      'ng:2/1.5,2.5 string:3/a,,c string:0/ TypeError Cannot create property ''4294967295'' on string ''text'' s' +
      'tring:2/7,8 string:2/0.1,2 string:undefined/ TypeError Cannot add property 4294967295, object is not exte' +
      'nsible'#10'NaN undefined:undefined undefined:undefined undefined:undefined undefined:undefined undefined:' +
      'undefined undefined:undefined undefined:undefined undefined:undefined undefined:undefined'#10'NaN string:' +
      '3/1,2,3 string:2/1.5,2.5 string:3/a,,c string:0/ string:4/t,e,x,t string:2/7,8 string:2/0.1,2 string:unde' +
      'fined/ string:2/1,2'#10'NaN string:3/1,2,3 string:2/1.5,2.5 string:3/a,,c string:0/ TypeError Cannot crea' +
      'te property ''NaN'' on string ''text'' string:2/7,8 string:2/0.1,2 string:undefined/ TypeError Cannot add' +
      ' property NaN, object is not extensible'#10),
    (Name: 'places';
      Source: '// Places that see all kinds of objects and names share a table of what they learned: o[name] = x, Object' +
      '.assign, ...o.'#10'function eq(a, b){ print(JSON.stringify(a)) }'#10'// define does not ask setters, stor' +
      'e does, in both orders, through the shared table'#10'var log=[]; var proto={set x(v){log.push(v)}};'#10'f' +
      'unction mk(i){ var o=Object.create(proto); o[''p''+i]=1; return o; }'#10'for(var i=0;i<20;i++){ var o=mk(' +
      'i%7); var r={...o, x:i}; Object.assign(o,{x:i}); var k=''x''; o[k]=i; if(Object.prototype.hasOwnProperty.' +
      'call(o,''x'')) print(''BAD own''); }'#10'eq(log.length,40);'#10'// class fields: define over a prototype ' +
      'with a setter, then store on the same map'#10'class A { constructor(){ } } A.prototype.__proto__=proto;'#10 +
      'class B extends A { x=5; } log=[]; for(i=0;i<5;i++){ var b=new B; eq(b.x,5); var a=new A; a.x=i; a[''x'']' +
      '=i; } eq(log.length,10);'#10'// not enumerable, stored and then defined'#10'var n={}; Object.defineProper' +
      'ty(n,''q'',{value:1,writable:true,configurable:true,enumerable:false});'#10'for(i=0;i<3;i++){ n[''q'']=i;' +
      ' } eq(Object.keys(n),[]); '#10'// a setter of the target changes the source on the way'#10'var src={a:1,b' +
      ':2,c:3}; var t={set a(v){ delete src.b; src.c=9; src.d=4; }}; Object.assign(t,src); eq([t.b,t.c,t.d],[und' +
      'efined,9,undefined]);'#10'// symbols come last'#10'var S=Symbol(), ord=[]; var so={}; so[S]=1; so.z=2; Ob' +
      'ject.assign({set z(v){ord.push(''z'')}, set [S](v){ord.push(''S'')}},so); eq(ord,[''z'',''S'']);'#10'// f' +
      'rozen target throws'#10'try{ Object.assign(Object.freeze({a:1}),{a:2}); print(''BAD'') }catch(e){ eq(e in' +
      'stanceof TypeError,true) }'#10'try{ Object.assign(Object.freeze({}),{a:2}); print(''BAD'') }catch(e){ eq(' +
      'e instanceof TypeError,true) }'#10'// readonly in the prototype'#10'var ro=Object.create(Object.freeze({a' +
      ':1})); for(i=0;i<3;i++){ try{ Object.assign(ro,{a:2}); print(''BAD'') }catch(e){} eq({...ro,a:3}.a,3); ro' +
      '[''a'']=5; eq(ro.a,1); }'#10'// typed arrays'#10'var u=new Uint8Array(4); for(i=0;i<6;i++) u[i]=250+i*3.7' +
      '; eq(Array.from(u),[250,253,1,5]); var f=new Float64Array(2); f[0]=''3.5''; f[1]={valueOf(){return 7}}; e' +
      'q([f[0],f[1],u[9]],[3.5,7,undefined]);'#10'var bi=new BigInt64Array(1); bi[0]=5n; eq(String(bi[0]),''5'')' +
      '; try{ bi[0]=5; print(''BAD'') }catch(e){ eq(e instanceof TypeError,true) }'#10'// names put together'#10 +
      'var big={}; for(i=0;i<50;i++) big[''n''+i]=i; var sum=0; for(var r=0;r<3;r++) for(i=0;i<50;i++) sum+=big[' +
      '''n''+i]; eq(sum,3675); big[''n1'']=100; eq(big[''n''+1],100); eq(big[''1''+''2''],undefined); big[12]=''' +
      'e''; eq(big[''1''+''2''],''e''); eq(''abc''[''len''+''gth''],3); eq(''abc''[''1''.slice(0)],''b'');'#10'/' +
      '/ length that cannot be written'#10'var ar=[1,2]; Object.defineProperty(ar,''length'',{writable:false}); ' +
      'try{ ar.push(3); print(''BAD'') }catch(e){ eq(ar.length,2) } ar[2]=1; eq(ar.length,2); var ok=[1]; ok[1]=' +
      '2; ok.push(3); eq(ok,[1,2,3]);'#10'var fz=Object.freeze([1]); fz[1]=2; eq(fz,[1]);'#10'// literals'#10'fu' +
      'nction lit(x,y){ return {a:1,b:x,c:{d:y,e:2},[''k''+x]:y,b2:x,set s(v){},a:y}; } for(i=0;i<4;i++) eq(lit(' +
      'i,7), {a:7,b:i,c:{d:7,e:2},[''k''+i]:7,b2:i});'#10'function pr(x){ return {__proto__:proto,x:x}; } for(i=' +
      '0;i<4;i++) eq(pr(i),{x:i});'#10'// names that are numbers, and what lies behind the end'#10'var li=[10,,3' +
      '0]; for(var k in li) eq(li[k]); eq(li[''1'']); eq([li[1], li[3], li[1e9], li[2**32], li[4294967294]]); eq' +
      '(''xyz''[''2'']); eq({7:''seven''}[''7'']);'#10'Array.prototype[3]=''p''; eq([li[3], li[1], li[''3'']]); ' +
      'delete Array.prototype[3]; eq(li[3]); Object.prototype[1]=''o''; eq([li[1], li[5]]); delete Object.protot' +
      'ype[1]; eq(li[1]);'#10'// symbols'#10'var sy=Symbol(''sy''); Array.prototype[sy]=1; for(i=0;i<3;i++) eq([' +
      'li[sy], (5)[sy], [][Symbol.iterator]===Array.prototype.values]); Array.prototype[sy]=2; eq(li[sy]);'#10'/' +
      '/ what built-in functions ask for'#10'eq([1].concat({length:1,0:''a''},[2])); var sp={length:1,0:''a'',[S' +
      'ymbol.isConcatSpreadable]:true}; eq([1].concat(sp)); Array.prototype[Symbol.isConcatSpreadable]=false; eq' +
      '([1].concat([2])); delete Array.prototype[Symbol.isConcatSpreadable]; eq([1].concat([2]));'#10'class My e' +
      'xtends Array {} ; var my=My.from([1,2,3]); eq(my.map(x=>x) instanceof My); eq([1].map(x=>x) instanceof My' +
      '); var pl=[1,2]; pl.constructor={[Symbol.species]:My}; eq(pl.slice() instanceof My);'#10'eq({a:[{b:1}],c:' +
      '''d''}); Object.prototype.toJSON=function(){return ''J''}; eq({a:1}); delete Object.prototype.toJSON; eq(' +
      '{a:1}); eq({get a(){return 5}, 3:4, z:undefined});'#10'// whether an object itself has it: the answer hol' +
      'ds for all of its kind, until one of them gets or loses a name'#10'function has(o, k){ return Object.prot' +
      'otype.hasOwnProperty.call(o, k) }'#10'function kind(i){ var o={a:1}; if(i&1) o.b=2; return o; } for(i=0;i' +
      '<4;i++) eq([has(kind(i),''a''), has(kind(i),''b''), has(kind(i),''toString'')]);'#10'var h=kind(1); eq(ha' +
      's(h,''b'')); delete h.b; eq([has(h,''b''),has(kind(1),''b'')]); h.b=1; eq(has(h,''b'')); class Pr {} ; fo' +
      'r(i=0;i<2;i++) eq(has(Pr.prototype,''m'')); Pr.prototype.m=1; eq(has(Pr.prototype,''m''));'#10'eq([has([1' +
      '],''length''), has([1],''0''), has([1],''1''), has(''abc'',''length''), has(''abc'',1), has(function(a){}' +
      ',''name''), has(5,''x'')]); var la=[1]; eq([has(la,''x'')]); la.x=1; eq([has(la,''x'')]);'#10'try { has(n' +
      'ull,''x'') } catch(e) { print(e.message) } try { has(null,{toString(){ throw ''first'' }}) } catch(e) { p' +
      'rint(e) }'#10;
      Printed: '40'#10'5'#10'5'#10'5'#10'5'#10'5'#10'10'#10'[]'#10'[null,9,null]'#10'["z","S"]'#10'true'#10'true'#10'3'#10 +
      '1'#10'3'#10'1'#10'3'#10'1'#10'[250,253,1,5]'#10'[3.5,7,null]'#10'"5"'#10'true'#10'3675'#10'100'#10'undefi' +
      'ned'#10'"e"'#10'3'#10'"b"'#10'2'#10'2'#10'[1,2,3]'#10'[1]'#10'{"a":7,"b":0,"c":{"d":7,"e":2},"k0":7,"b2":' +
      '0}'#10'{"a":7,"b":1,"c":{"d":7,"e":2},"k1":7,"b2":1}'#10'{"a":7,"b":2,"c":{"d":7,"e":2},"k2":7,"b2":2}'#10 +
      '{"a":7,"b":3,"c":{"d":7,"e":2},"k3":7,"b2":3}'#10'{"x":0}'#10'{"x":1}'#10'{"x":2}'#10'{"x":3}'#10'10'#10'3' +
      '0'#10'undefined'#10'[null,null,null,null,null]'#10'"z"'#10'"seven"'#10'["p",null,"p"]'#10'undefined'#10'[' +
      '"o",null]'#10'undefined'#10'[1,null,true]'#10'[1,null,true]'#10'[1,null,true]'#10'2'#10'[1,{"0":"a","leng' +
      'th":1},2]'#10'[1,"a"]'#10'[[1],[2]]'#10'[1,2]'#10'true'#10'false'#10'true'#10'{"a":[{"b":1}],"c":"d"}'#10 +
      '"J"'#10'{"a":1}'#10'{"3":4,"a":5}'#10'[true,false,false]'#10'[true,true,false]'#10'[true,false,false]'#10 +
      '[true,true,false]'#10'true'#10'[false,true]'#10'true'#10'false'#10'false'#10'true'#10'[true,true,false,tr' +
      'ue,true,true,false]'#10'[false]'#10'[true]'#10'Cannot convert undefined or null to object'#10'first'#10),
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
    (Name: 'small_things';
      Source: '// What test262 found: each of these was wrong once.'#10'function attempt(f) {'#10'  try { print(f()); } ' +
      'catch (e) { print(e.name, e.message); }'#10'}'#10'// A variable used before it has its value, in function' +
      's which are compiled when they are called.'#10'attempt(function() { { let y = f(); function f() { y; } } ' +
      '});'#10'attempt(() => { { let y = f(); function f() { return y; } } });'#10'attempt(function named() { { ' +
      'let y = f(); function f() { return y + 1; } } });'#10'attempt(function() { switch (1) { case 0: let x; ca' +
      'se 1: (function() { x; })(); } });'#10'attempt(function() { switch (1) { case 0: let x; case 1: x; } });'#10 +
      'attempt(arguments => arguments);'#10'attempt(() => (eval => eval)(3));'#10'// Sums are rounded once.'#10'l' +
      'et x = 9007199254740994, y = 1 - 1 / 65536;'#10'print(x + y - x, y + x - x, (x + y) / 1, x * (1 + 2 ** -5' +
      '2), 1e308 * 10 / 10, 5e-324 / 2 * 2, 2 ** -1074 * 0.5);'#10'// The parameters of a generator may change.'#10 +
      'function* count(n) { while (n > 0) { yield n; yield* count(--n); } return ''end '' + n; }'#10'print([...c' +
      'ount(4)].join());'#10'function* swap(a, b) { a = [b, b = a][0]; const c = yield [a, b]; a += c; yield [a,' +
      ' b, arguments[0]]; }'#10'const swapped = swap(''p'', ''q'');'#10'print(swapped.next().value, swapped.next' +
      '(''!'').value);'#10'// Objects without a prototype.'#10'print(Object.getPrototypeOf({__proto__: null}), O' +
      'bject.getPrototypeOf({__proto__: null, a: 1}),'#10'      Object.getPrototypeOf({a: 1, __proto__: null}), ' +
      'Object.getPrototypeOf({a: {__proto__: null}}.a));'#10'// Assigning in a class is always strict, around it' +
      ' is not.'#10'const frozen = Object.freeze({a: 1});'#10'attempt(function() { frozen.a = 2; frozen[''a''] =' +
      ' 3; return frozen.a; });'#10'attempt(function() { class A { static m() { frozen.a = 2; } } A.m(); });'#10 +
      'attempt(function() { class A { static m(k) { frozen[k] = 2; } } A.m(''a''); });'#10'attempt(function() { ' +
      'class A { static x = (frozen.a = 2); } });'#10'attempt(function() { class A { static m() { undeclared_one' +
      ' = 2; } } A.m(); });'#10'attempt(function() { f() = 1; function f() { print(''called''); } });'#10'// Pro' +
      'xies revoked while their trap is looked for.'#10'for (const use of [p => p(), p => new p(), p => p.a, p =' +
      '> ''a'' in p, p => { p.a = 1; }, p => delete p.a, p => Object.keys(p),'#10'                   p => Object' +
      '.getPrototypeOf(p), p => Object.isExtensible(p), p => Object.defineProperty(p, ''a'', {})]) {'#10'  const' +
      ' r = Proxy.revocable(function() { return this === undefined ? ''none'' : ''some''; },'#10'               ' +
      '             new Proxy({}, {get(t, k) { r.revoke(); }}));'#10'  attempt(() => { const v = use(r.proxy); r' +
      'eturn typeof v == ''object'' ? ''object'' : String(v); });'#10'}'#10'// The iterator of a number gets the' +
      ' number itself.'#10'Object.defineProperty(Number.prototype, Symbol.iterator, {configurable: true, get() {' +
      #10'  ''use strict'';'#10'  print(typeof this);'#10'  return function*() { ''use strict''; yield typeof th' +
      'is; };'#10'}});'#10'print(Array.from(5));'#10'delete Number.prototype[Symbol.iterator];'#10'// A long cha' +
      'in in which each key is the value before it.'#10'const chain = new WeakMap(), first = {};'#10'for (let i ' +
      '= 0, k = first; i < 50000; i++) { const next = {i}; chain.set(k, next); k = next; }'#10'let length = 0;'#10 +
      'for (let junk = 0; junk < 200; junk++) new Array(10000).fill(junk);'#10'for (let k = first; k = chain.get' +
      '(k);) length++;'#10'print(length);'#10;
      Printed: 'ReferenceError Cannot access ''y'' before initialization'#10'ReferenceError Cannot access ''y'' before in' +
      'itialization'#10'ReferenceError Cannot access ''y'' before initialization'#10'ReferenceError Cannot acces' +
      's ''x'' before initialization'#10'ReferenceError Cannot access ''x'' before initialization'#10'undefined'#10 +
      '3'#10'0 0 9007199254740994 9007199254740996 Infinity 0 0'#10'4,3,2,1,1,2,1,1,3,2,1,1,2,1,1'#10'q,p q!,p,q' +
      '!'#10'null null null null'#10'1'#10'TypeError Cannot assign to read only property ''a'' of object ''#<Obj' +
      'ect>'''#10'TypeError Cannot assign to read only property ''a'' of object ''#<Object>'''#10'TypeError Cann' +
      'ot assign to read only property ''a'' of object ''#<Object>'''#10'ReferenceError undeclared_one is not de' +
      'fined'#10'called'#10'ReferenceError Invalid left-hand side in assignment'#10'some'#10'TypeError Cannot pe' +
      'rform ''get'' on a proxy that has been revoked'#10'undefined'#10'false'#10'TypeError Cannot perform ''get' +
      'OwnPropertyDescriptor'' on a proxy that has been revoked'#10'true'#10'TypeError Cannot perform ''getOwnPr' +
      'opertyDescriptor'' on a proxy that has been revoked'#10'function () { [native code] }'#10'true'#10'TypeEr' +
      'ror Cannot perform ''get'' on a proxy that has been revoked'#10'number'#10'number'#10'50000'#10),
    (Name: 'stack_traces';
      Source: 'function show(f){ try { print(f()); } catch(e) { print(e.stack || e); } }'#10'class A { x = new Error(''f' +
      ''').stack; static s = new Error(''s'').stack; m(){ return new Error(''m'').stack } static sm(){ return ne' +
      'w Error(''sm'').stack } get g(){return new Error(''g'').stack} }'#10'print(new A().x); print(A.s); print(' +
      'new A().m()); print(A.sm()); print(new A().g);'#10'var o = { a: function(){ return new Error(''a'').stack' +
      ' }, b(){ return new Error(''b'').stack}, [''c d''](){return new Error(''cd'').stack}, 5(){return new Erro' +
      'r(''5'').stack} };'#10'print(o.a()); print(o.b()); print(o[''c d'']()); print(o[5]()); o.z=o.b; print(o.z' +
      '()); print(o.b.call(new A)); print(o.b.apply(o,[])); print(Reflect.apply(o.b,o,[]));'#10'print(o.b.call(5' +
      ')); print(o.b.call(''s'')); print(o.b.call(null)); print(o.b.call(undefined)); print(o.b.call(new Proxy({' +
      '}, {})));print(o.b.call(A));print(o.b.call(Object.create(null)));print(o.b.call(new Map));print(o.b.call(' +
      '[]));'#10'print([1].map(()=>new Error(''map'').stack)[0]); print([1].map(o.b)[0]);'#10'show(()=>eval(''ne' +
      'w Error("ev").stack'')); show(()=>eval(''(function q(){return new Error("ev").stack})()'')); show(()=>new' +
      ' Function(''return new Error("fn").stack'')());'#10'show(()=>(0,eval)(''eval("new Error(1).stack")''));'#10 +
      'show(()=>eval(''new Error("ev").stack\n//# sourceURL=foo.js''));'#10'function F(){ this.s = new Error(''F' +
      ''').stack } print(new F().s); print(Reflect.construct(F,[]).s);'#10'class B extends Error { constructor()' +
      '{ super(''B'') } } print(new B().stack);'#10'class C extends B {} print(new C().stack);'#10'show(()=>''x''' +
      '.indexOf.call(null)); show(()=>''''.toLowerCase.call(null)); show(()=>DataView.prototype.getInt8.call(1))' +
      '; show(()=>new DataView(new ArrayBuffer(1)).getInt16(0));'#10'show(()=>[].reduce((a,b)=>a)); show(()=>new' +
      ' Array(-1)); show(()=>JSON.parse(''{'')); show(()=>JSON.stringify(1n)); show(()=>Symbol()+''''); show(()=' +
      '>null.x); show(()=>undefinedVar); show(()=>new Promise()); show(()=>Promise());'#10'show(()=>[1].forEach(' +
      'function named(){ throw new Error(''n'') })); show(()=>[3,1].sort(()=>{throw new Error(''s'')})); show(()' +
      '=>''a''.replace(/a/,()=>{throw new Error(''r'')}));'#10'show(()=>{ var x={toString(){throw new Error(''ts' +
      ''')}}; return ''''+x }); show(()=>{ var x={valueOf(){throw new Error(''vo'')}}; return Math.max(x) });'#10 +
      'function rec(n){ return n ? rec(n-1) : new Error(''rec'').stack } print(rec(20)); Error.stackTraceLimit=3' +
      '; print(rec(20)); Error.stackTraceLimit=0; print(rec(3)); Error.stackTraceLimit=300; print(rec(250).split' +
      '(''\n'').length); Error.stackTraceLimit=''x''; print(new Error(''q'').stack); Error.stackTraceLimit=10;'#10 +
      'var e = {}; Error.captureStackTrace(e); print(e.stack); function cap(){ Error.captureStackTrace(e, cap); ' +
      'return e.stack } print(cap()); e.stack=5; print(e.stack);'#10'show(()=>Error.captureStackTrace(1)); show(' +
      '()=>Error.captureStackTrace(Object.freeze({})));'#10'var g=function*(){ yield new Error(''gen'').stack };' +
      ' print(g().next().value); print([...g()][0]);'#10'print(new Error(''n'',{cause:1}).stack); var en=new Err' +
      'or(''x''); en.name=''Foo''; en.message=''changed''; print(en.stack);'#10;
      Printed: 'Error: f'#10'    at <instance_members_initializer> (stack_traces.js:2:15)'#10'    at new A (stack_traces.' +
      'js:2:1)'#10'    at stack_traces.js:3:7'#10'Error: s'#10'    at <static_initializer> (stack_traces.js:2:48' +
      ')'#10'    at stack_traces.js:1:1'#10'Error: m'#10'    at A.m (stack_traces.js:2:82)'#10'    at stack_trac' +
      'es.js:3:45'#10'Error: sm'#10'    at A.sm (stack_traces.js:2:125)'#10'    at stack_traces.js:3:59'#10'Erro' +
      'r: g'#10'    at get g (stack_traces.js:2:164)'#10'    at stack_traces.js:3:80'#10'Error: a'#10'    at Obj' +
      'ect.a (stack_traces.js:4:33)'#10'    at stack_traces.js:5:9'#10'Error: b'#10'    at Object.b (stack_trace' +
      's.js:4:69)'#10'    at stack_traces.js:5:23'#10'Error: cd'#10'    at c d (stack_traces.js:4:109)'#10'    a' +
      't stack_traces.js:5:43'#10'Error: 5'#10'    at 5 (stack_traces.js:4:144)'#10'    at stack_traces.js:5:58'#10 +
      'Error: b'#10'    at Object.b (stack_traces.js:4:69)'#10'    at stack_traces.js:5:80'#10'Error: b'#10'    ' +
      'at A.b (stack_traces.js:4:69)'#10'    at stack_traces.js:5:96'#10'Error: b'#10'    at Object.b (stack_tra' +
      'ces.js:4:69)'#10'    at stack_traces.js:5:120'#10'Error: b'#10'    at Object.b (stack_traces.js:4:69)'#10 +
      '    at stack_traces.js:5:148'#10'Error: b'#10'    at Number.b (stack_traces.js:4:69)'#10'    at stack_tra' +
      'ces.js:6:11'#10'Error: b'#10'    at String.b (stack_traces.js:4:69)'#10'    at stack_traces.js:6:31'#10'E' +
      'rror: b'#10'    at b (stack_traces.js:4:69)'#10'    at stack_traces.js:6:53'#10'Error: b'#10'    at b (st' +
      'ack_traces.js:4:69)'#10'    at stack_traces.js:6:76'#10'Error: b'#10'    at Proxy.b (stack_traces.js:4:69' +
      ')'#10'    at stack_traces.js:6:104'#10'Error: b'#10'    at A.b (stack_traces.js:4:69)'#10'    at stack_tr' +
      'aces.js:6:139'#10'Error: b'#10'    at Object.b (stack_traces.js:4:69)'#10'    at stack_traces.js:6:158'#10 +
      'Error: b'#10'    at Map.b (stack_traces.js:4:69)'#10'    at stack_traces.js:6:195'#10'Error: b'#10'    at' +
      ' Array.b (stack_traces.js:4:69)'#10'    at stack_traces.js:6:220'#10'Error: map'#10'    at stack_traces.j' +
      's:7:19'#10'    at Array.map (<anonymous>)'#10'    at stack_traces.js:7:11'#10'Error: b'#10'    at b (stac' +
      'k_traces.js:4:69)'#10'    at Array.map (<anonymous>)'#10'    at stack_traces.js:7:58'#10'Error: ev'#10'  ' +
      '  at eval (eval at <anonymous> (stack_traces.js:8:10), <anonymous>:1:1)'#10'    at stack_traces.js:8:10'#10 +
      '    at show (stack_traces.js:1:31)'#10'    at stack_traces.js:8:1'#10'Error: ev'#10'    at q (eval at <an' +
      'onymous> (stack_traces.js:8:51), <anonymous>:1:22)'#10'    at eval (eval at <anonymous> (stack_traces.js:' +
      '8:51), <anonymous>:1:45)'#10'    at stack_traces.js:8:51'#10'    at show (stack_traces.js:1:31)'#10'    a' +
      't stack_traces.js:8:42'#10'Error: fn'#10'    at eval (eval at <anonymous> (stack_traces.js:8:117), <anony' +
      'mous>:3:8)'#10'    at stack_traces.js:8:161'#10'    at show (stack_traces.js:1:31)'#10'    at stack_trace' +
      's.js:8:108'#10'Error: 1'#10'    at eval (eval at <anonymous> (eval at <anonymous> (stack_traces.js:9:18))' +
      ', <anonymous>:1:1)'#10'    at eval (eval at <anonymous> (stack_traces.js:9:18), <anonymous>:1:1)'#10'    ' +
      'at eval (<anonymous>)'#10'    at stack_traces.js:9:18'#10'    at show (stack_traces.js:1:31)'#10'    at s' +
      'tack_traces.js:9:1'#10'Error: ev'#10'    at eval (foo.js:1:1)'#10'    at stack_traces.js:10:10'#10'    at' +
      ' show (stack_traces.js:1:31)'#10'    at stack_traces.js:10:1'#10'Error: F'#10'    at new F (stack_traces.' +
      'js:11:24)'#10'    at stack_traces.js:11:53'#10'Error: F'#10'    at new F (stack_traces.js:11:24)'#10'    ' +
      'at stack_traces.js:11:79'#10'Error: B'#10'    at stack_traces.js:12:61'#10'Error: B'#10'    at stack_trac' +
      'es.js:13:28'#10'TypeError: String.prototype.indexOf called on null or undefined'#10'    at String.indexOf' +
      ' (<anonymous>)'#10'    at stack_traces.js:14:22'#10'    at show (stack_traces.js:1:31)'#10'    at stack_t' +
      'races.js:14:1'#10'TypeError: String.prototype.toLowerCase called on null or undefined'#10'    at String.t' +
      'oLowerCase (<anonymous>)'#10'    at stack_traces.js:14:59'#10'    at show (stack_traces.js:1:31)'#10'    ' +
      'at stack_traces.js:14:35'#10'TypeError: Method DataView.prototype.getInt8 called on incompatible receiver' +
      ' 1'#10'    at DataView.prototype.getInt8 (<anonymous>)'#10'    at stack_traces.js:14:108'#10'    at show ' +
      '(stack_traces.js:1:31)'#10'    at stack_traces.js:14:72'#10'RangeError: Offset is outside the bounds of t' +
      'he DataView'#10'    at DataView.prototype.getInt16 (<anonymous>)'#10'    at stack_traces.js:14:160'#10'  ' +
      '  at show (stack_traces.js:1:31)'#10'    at stack_traces.js:14:118'#10'TypeError: Reduce of empty array w' +
      'ith no initial value'#10'    at Array.reduce (<anonymous>)'#10'    at stack_traces.js:15:13'#10'    at sh' +
      'ow (stack_traces.js:1:31)'#10'    at stack_traces.js:15:1'#10'RangeError: Invalid array length'#10'    at' +
      ' stack_traces.js:15:41'#10'    at show (stack_traces.js:1:31)'#10'    at stack_traces.js:15:32'#10'Syntax' +
      'Error: Expected property name or ''}'' in JSON at position 1 (line 1 column 2)'#10'    at JSON.parse (<an' +
      'onymous>)'#10'    at stack_traces.js:15:71'#10'    at show (stack_traces.js:1:31)'#10'    at stack_traces' +
      '.js:15:57'#10'TypeError: Do not know how to serialize a BigInt'#10'    at JSON.stringify (<anonymous>)'#10 +
      '    at stack_traces.js:15:98'#10'    at show (stack_traces.js:1:31)'#10'    at stack_traces.js:15:84'#10'T' +
      'ypeError: Cannot convert a Symbol value to a string'#10'    at stack_traces.js:15:131'#10'    at show (st' +
      'ack_traces.js:1:31)'#10'    at stack_traces.js:15:114'#10'TypeError: Cannot read properties of null (read' +
      'ing ''x'')'#10'    at stack_traces.js:15:151'#10'    at show (stack_traces.js:1:31)'#10'    at stack_trac' +
      'es.js:15:137'#10'ReferenceError: undefinedVar is not defined'#10'    at stack_traces.js:15:164'#10'    at' +
      ' show (stack_traces.js:1:31)'#10'    at stack_traces.js:15:155'#10'TypeError: Promise resolver undefined ' +
      'is not a function'#10'    at new Promise (<anonymous>)'#10'    at stack_traces.js:15:188'#10'    at show ' +
      '(stack_traces.js:1:31)'#10'    at stack_traces.js:15:179'#10'TypeError: Promise constructor cannot be inv' +
      'oked without ''new'''#10'    at Promise (<anonymous>)'#10'    at stack_traces.js:15:213'#10'    at show (' +
      'stack_traces.js:1:31)'#10'    at stack_traces.js:15:204'#10'Error: n'#10'    at named (stack_traces.js:16' +
      ':46)'#10'    at Array.forEach (<anonymous>)'#10'    at stack_traces.js:16:14'#10'    at show (stack_trace' +
      's.js:1:31)'#10'    at stack_traces.js:16:1'#10'Error: s'#10'    at stack_traces.js:16:97'#10'    at Array' +
      '.sort (<anonymous>)'#10'    at stack_traces.js:16:81'#10'    at show (stack_traces.js:1:31)'#10'    at st' +
      'ack_traces.js:16:66'#10'Error: r'#10'    at stack_traces.js:16:152'#10'    at String.replace (<anonymous>' +
      ')'#10'    at stack_traces.js:16:129'#10'    at show (stack_traces.js:1:31)'#10'    at stack_traces.js:16:' +
      '116'#10'Error: ts'#10'    at Object.toString (stack_traces.js:17:36)'#10'    at stack_traces.js:17:64'#10 +
      '    at show (stack_traces.js:1:31)'#10'    at stack_traces.js:17:1'#10'Error: vo'#10'    at Object.valueO' +
      'f (stack_traces.js:17:105)'#10'    at Math.max (<anonymous>)'#10'    at stack_traces.js:17:136'#10'    at' +
      ' show (stack_traces.js:1:31)'#10'    at stack_traces.js:17:71'#10'Error: rec'#10'    at rec (stack_traces' +
      '.js:18:40)'#10'    at rec (stack_traces.js:18:29)'#10'    at rec (stack_traces.js:18:29)'#10'    at rec (' +
      'stack_traces.js:18:29)'#10'    at rec (stack_traces.js:18:29)'#10'    at rec (stack_traces.js:18:29)'#10' ' +
      '   at rec (stack_traces.js:18:29)'#10'    at rec (stack_traces.js:18:29)'#10'    at rec (stack_traces.js:' +
      '18:29)'#10'    at rec (stack_traces.js:18:29)'#10'Error: rec'#10'    at rec (stack_traces.js:18:40)'#10' ' +
      '   at rec (stack_traces.js:18:29)'#10'    at rec (stack_traces.js:18:29)'#10'Error: rec'#10'253'#10'undef' +
      'ined'#10'Error'#10'    at stack_traces.js:19:19'#10'Error'#10'    at stack_traces.js:19:129'#10'5'#10'Typ' +
      'eError: invalid_argument'#10'    at Error.captureStackTrace (<anonymous>)'#10'    at stack_traces.js:20:1' +
      '6'#10'    at show (stack_traces.js:1:31)'#10'    at stack_traces.js:20:1'#10'TypeError: Cannot define pro' +
      'perty stack, object is not extensible'#10'    at Error.captureStackTrace (<anonymous>)'#10'    at stack_t' +
      'races.js:20:54'#10'    at show (stack_traces.js:1:31)'#10'    at stack_traces.js:20:39'#10'Error: gen'#10 +
      '    at g (stack_traces.js:21:26)'#10'    at g.next (<anonymous>)'#10'    at stack_traces.js:21:62'#10'Err' +
      'or: gen'#10'    at g (stack_traces.js:21:26)'#10'    at g.next (<anonymous>)'#10'    at stack_traces.js:2' +
      '1:87'#10'Error: n'#10'    at stack_traces.js:22:7'#10'Foo: x'#10'    at stack_traces.js:22:47'#10),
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
      'or]()) = "[object String Iterator]"'#10),
    (Name: 'temporal';
      Source: '// dates, times and durations: texts, sums, differences, rounding and what is not allowed'#10'const T = f' +
      ' => { try { const x = f(); return typeof x == ''object'' && x ? x.toString() : String(x); } catch (e) { r' +
      'eturn String(e); } };'#10'const { PlainDate, PlainTime, PlainDateTime, PlainYearMonth, PlainMonthDay, Zon' +
      'edDateTime, Instant, Duration } = Temporal;'#10'for (const type of [PlainDate, PlainTime, PlainDateTime, ' +
      'PlainYearMonth, PlainMonthDay, ZonedDateTime, Instant, Duration]) {'#10'  for (const text of [''2024-02-2' +
      '9'', ''2023-02-29'', ''20240229'', ''2024-060'', ''2024-02'', ''--02-29'', ''02-29'', ''12:34'', ''T1234''' +
      ', ''12:34:60'','#10'    ''1234'', ''2024-02-29T12:34:56.123456789'', ''2024-02-29 12:34:56,5Z'', ''2024-0' +
      '2-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew]'','#10'    ''2024-02-29[!u-ca=hebrew]'', ''2024-02-29T00:00[U' +
      'TC][!foo=bar]'', ''+002024-02-29'', ''-000000-01-01'', ''-271821-04-19'','#10'    ''-271821-04-20'', ''+2' +
      '75760-09-13'', ''+275760-09-14'', ''P1Y2M3W4DT5H6M7.008009001S'', ''-PT0.5H'', ''PT1.5M'', ''P1Y-2M'', ''' +
      'P'', ''PT'', '''', ''x''])'#10'    print(type.name, text, T(() => type.from(text)));'#10'  print(type.nam' +
      'e, T(() => type()), T(() => type.from()), T(() => type.from(null)), T(() => type.from({})), T(() => type.' +
      'from(5)),'#10'    T(() => +type.prototype), Object.getOwnPropertyNames(type).join(), Object.getOwnPropert' +
      'yNames(type.prototype).join());'#10'}'#10'const modes = [''ceil'', ''floor'', ''expand'', ''trunc'', ''ha' +
      'lfCeil'', ''halfFloor'', ''halfExpand'', ''halfTrunc'', ''halfEven''];'#10'const start = PlainDateTime.fr' +
      'om(''2012-01-31T08:15:30.500600700'');'#10'for (const end of [''2012-02-01'', ''2013-01-31T08:15:30.50060' +
      '07'', ''2011-12-31T23:59'', ''2010-02-28T12:30'', ''2019-07-15T03:00:00.000000001''])'#10'  for (const [l' +
      'argestUnit, smallestUnit, roundingIncrement] of [[''year'', ''month'', 1], [''month'', ''week'', 1], [''w' +
      'eek'', ''day'', 2],'#10'    [''day'', ''hour'', 6], [''hour'', ''minute'', 15], [''second'', ''millisecon' +
      'd'', 250], [''year'', ''nanosecond'', 1], [''year'', ''year'', 3]])'#10'    print(end, largestUnit, small' +
      'estUnit, modes.map(roundingMode =>'#10'      T(() => start.until(end, { largestUnit, smallestUnit, roundi' +
      'ngIncrement, roundingMode }))).join('' ''),'#10'      T(() => start.since(end, { largestUnit, smallestUni' +
      't })));'#10'for (const text of [''P1Y2M3W4DT5H6M7.008009001S'', ''-P400DT30H'', ''PT100000000S'', ''P11M3' +
      '0DT23H59M59.999999999S'', ''-PT0.5S'']) {'#10'  const d = Duration.from(text);'#10'  for (const relativeT' +
      'o of [undefined, ''2020-01-31'', ''2024-03-09T03:00[America/New_York]''])'#10'    for (const unit of [''y' +
      'ear'', ''month'', ''week'', ''day'', ''hour'', ''second'', ''nanosecond''])'#10'      print(text, relativ' +
      'eTo, unit, T(() => d.total({ unit, relativeTo })), T(() => d.round({ largestUnit: unit, relativeTo })),'#10 +
      '        T(() => d.round({ smallestUnit: unit, relativeTo })));'#10'  print(T(() => d.negated()), T(() => ' +
      'd.abs()), d.sign, d.blank, T(() => d.add(''PT1H'')), T(() => d.subtract({ days: 1 })),'#10'    T(() => d.' +
      'toString({ smallestUnit: ''second'' })), T(() => d.toString({ fractionalSecondDigits: 2, roundingMode: ''' +
      'ceil'' })),'#10'    JSON.stringify(d), T(() => Duration.compare(d, ''P1D'', { relativeTo: ''2020-01-01'' ' +
      '})));'#10'}'#10'for (const [unit, increment] of [[''day'', 1], [''hour'', 4], [''hour'', 5], [''minute'',' +
      ' 30], [''second'', 1], [''microsecond'', 500], [''nanosecond'', 7]])'#10'  for (const x of [start, start.' +
      'toPlainTime(), start.toZonedDateTime(''Europe/Paris''), start.toZonedDateTime(''UTC'').toInstant()])'#10' ' +
      '   print(unit, increment, modes.map(roundingMode => T(() => x.round({ smallestUnit: unit, roundingIncreme' +
      'nt: increment, roundingMode }))).join('' ''));'#10'for (const overflow of [''constrain'', ''reject'', ''o' +
      'ther''])'#10'  print(T(() => start.add({ months: 1 }, { overflow })), T(() => start.with({ month: 13 }, {' +
      ' overflow })),'#10'    T(() => PlainTime.from({ hour: 25, minute: 3 }, { overflow })), T(() => PlainYearM' +
      'onth.from({ year: 2020, month: 14 }, { overflow })),'#10'    T(() => PlainMonthDay.from({ monthCode: ''M0' +
      '2'', day: 30 }, { overflow })), T(() => PlainDate.from({ year: 2020, day: 1 }, { overflow })));'#10'const' +
      ' d = PlainDate.from(''2024-12-30'');'#10'print(d.dayOfWeek, d.dayOfYear, d.weekOfYear, d.yearOfWeek, d.da' +
      'ysInWeek, d.daysInMonth, d.daysInYear, d.monthsInYear, d.inLeapYear,'#10'  d.monthCode, d.calendarId, d.e' +
      'ra, d.eraYear, T(() => d.withCalendar(''gregory'').era), T(() => d.withCalendar(''hebrew'')),'#10'  T(() ' +
      '=> d.toPlainDateTime(''12:00'')), T(() => d.toZonedDateTime(''Asia/Tokyo'')), T(() => d.toPlainYearMonth(' +
      ')), T(() => d.toPlainMonthDay()),'#10'  T(() => d < d), T(() => PlainDate.compare(d, ''2025-01-01'')), d.' +
      'equals(''2024-12-30''));'#10'for (const calendarName of [''auto'', ''always'', ''never'', ''critical''])'#10 +
      '  print(d.toString({ calendarName }), d.withCalendar(''hebrew'').toString({ calendarName }));'#10'print(T' +
      '(() => new PlainDate(-271821, 4, 18)), T(() => new PlainDate(2020, 1.9, 1)), T(() => new Duration(1, -1))' +
      ','#10'  T(() => new Duration(2 ** 32)), T(() => new Duration(0.5)), T(() => new Instant(864n * 10n ** 19n' +
      ' + 1n)), T(() => new Instant(5)),'#10'  T(() => Instant.fromEpochMilliseconds(-1)), T(() => Instant.fromE' +
      'pochNanoseconds(-1n)), T(() => new Date(0).toTemporalInstant()),'#10'  T(() => new Date(NaN).toTemporalIn' +
      'stant()), T(() => new Date(NaN).toTemporalInstant.call(1)));'#10;
      Printed: 'PlainDate 2024-02-29 2024-02-29'#10'PlainDate 2023-02-29 RangeError: Temporal error: Parsed day value not' +
      ' in a valid range.'#10'PlainDate 20240229 2024-02-29'#10'PlainDate 2024-060 RangeError: Temporal error: I' +
      'nvalid character while parsing date separator.'#10'PlainDate 2024-02 RangeError: Temporal error: Invalid ' +
      'character while parsing date separator.'#10'PlainDate --02-29 RangeError: Temporal error: Invalid charact' +
      'er while parsing extended year value.'#10'PlainDate 02-29 RangeError: Temporal error: Invalid character w' +
      'hile parsing year value.'#10'PlainDate 12:34 RangeError: Temporal error: Invalid character while parsing ' +
      'year value.'#10'PlainDate T1234 RangeError: Temporal error: Invalid character while parsing year value.'#10 +
      'PlainDate 12:34:60 RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainDate ' +
      '1234 RangeError: Temporal error: Parsing ended abruptly.'#10'PlainDate 2024-02-29T12:34:56.123456789 2024' +
      '-02-29'#10'PlainDate 2024-02-29 12:34:56,5Z RangeError: Temporal error: UTC designator is not valid for D' +
      'ateTime parsing.'#10'PlainDate 2024-02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew] 2024-02-29[u-ca=hebrew]'#10 +
      'PlainDate 2024-02-29[!u-ca=hebrew] 2024-02-29[u-ca=hebrew]'#10'PlainDate 2024-02-29T00:00[UTC][!foo=bar] ' +
      'RangeError: Temporal error: Unrecognized annoation is marked as critical.'#10'PlainDate +002024-02-29 202' +
      '4-02-29'#10'PlainDate -000000-01-01 RangeError: Temporal error: Invalid character while parsing extended ' +
      'year value.'#10'PlainDate -271821-04-19 -271821-04-19'#10'PlainDate -271821-04-20 -271821-04-20'#10'Plain' +
      'Date +275760-09-13 +275760-09-13'#10'PlainDate +275760-09-14 RangeError: Temporal error: Date is not with' +
      'in ISO date time limits.'#10'PlainDate P1Y2M3W4DT5H6M7.008009001S RangeError: Temporal error: Invalid cha' +
      'racter while parsing year value.'#10'PlainDate -PT0.5H RangeError: Temporal error: Invalid character whil' +
      'e parsing extended year value.'#10'PlainDate PT1.5M RangeError: Temporal error: Invalid character while p' +
      'arsing year value.'#10'PlainDate P1Y-2M RangeError: Temporal error: Invalid character while parsing year ' +
      'value.'#10'PlainDate P RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainD' +
      'ate PT RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainDate  RangeError:' +
      ' Temporal error: Parsing ended abruptly.'#10'PlainDate x RangeError: Temporal error: Invalid character wh' +
      'ile parsing year value.'#10'PlainDate TypeError: Method invoked on an object that is not Temporal.PlainDa' +
      'te. TypeError: Temporal error: Date argument must be object or string. TypeError: Temporal error: Date ar' +
      'gument must be object or string. TypeError: Temporal error: Invalid PlainDate fields provided. TypeError:' +
      ' Temporal error: Date argument must be object or string. TypeError: Do not use Temporal.PlainDate.prototy' +
      'pe.valueOf; use Temporal.PlainDate.prototype.compare for comparison. length,name,prototype,from,compare c' +
      'onstructor,era,eraYear,calendarId,year,month,monthCode,day,dayOfWeek,dayOfYear,weekOfYear,yearOfWeek,days' +
      'InWeek,daysInMonth,daysInYear,monthsInYear,inLeapYear,toPlainYearMonth,toPlainMonthDay,add,subtract,with,' +
      'withCalendar,until,since,equals,toPlainDateTime,toZonedDateTime,toString,toLocaleString,toJSON,valueOf'#10 +
      'PlainTime 2024-02-29 RangeError: Temporal error: PlainTime can only be parsed from strings with a time co' +
      'mponent.'#10'PlainTime 2023-02-29 RangeError: Temporal error: Unexpected character found after parsing wa' +
      's completed.'#10'PlainTime 20240229 RangeError: Temporal error: PlainTime can only be parsed from strings' +
      ' with a time component.'#10'PlainTime 2024-060 RangeError: Temporal error: Parsing ended abruptly.'#10'Pl' +
      'ainTime 2024-02 RangeError: Temporal error: Time is ambiguous with YearMonth'#10'PlainTime --02-29 RangeE' +
      'rror: Temporal error: Invalid character while parsing hour value.'#10'PlainTime 02-29 RangeError: Tempora' +
      'l error: Invalid character while parsing hour value.'#10'PlainTime 12:34 12:34:00'#10'PlainTime T1234 12:' +
      '34:00'#10'PlainTime 12:34:60 12:34:59'#10'PlainTime 1234 12:34:00'#10'PlainTime 2024-02-29T12:34:56.12345' +
      '6789 12:34:56.123456789'#10'PlainTime 2024-02-29 12:34:56,5Z RangeError: Temporal error: Unexpected chara' +
      'cter found after parsing was completed.'#10'PlainTime 2024-02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew] 1' +
      '2:34:00'#10'PlainTime 2024-02-29[!u-ca=hebrew] RangeError: Temporal error: PlainTime can only be parsed f' +
      'rom strings with a time component.'#10'PlainTime 2024-02-29T00:00[UTC][!foo=bar] RangeError: Temporal err' +
      'or: Unexpected character found after parsing was completed.'#10'PlainTime +002024-02-29 RangeError: Tempo' +
      'ral error: PlainTime can only be parsed from strings with a time component.'#10'PlainTime -000000-01-01 R' +
      'angeError: Temporal error: Invalid character while parsing hour value.'#10'PlainTime -271821-04-19 RangeE' +
      'rror: Temporal error: PlainTime can only be parsed from strings with a time component.'#10'PlainTime -271' +
      '821-04-20 RangeError: Temporal error: PlainTime can only be parsed from strings with a time component.'#10 +
      'PlainTime +275760-09-13 RangeError: Temporal error: PlainTime can only be parsed from strings with a time' +
      ' component.'#10'PlainTime +275760-09-14 RangeError: Temporal error: PlainTime can only be parsed from str' +
      'ings with a time component.'#10'PlainTime P1Y2M3W4DT5H6M7.008009001S RangeError: Temporal error: Invalid ' +
      'character while parsing hour value.'#10'PlainTime -PT0.5H RangeError: Temporal error: Invalid character w' +
      'hile parsing hour value.'#10'PlainTime PT1.5M RangeError: Temporal error: Invalid character while parsing' +
      ' hour value.'#10'PlainTime P1Y-2M RangeError: Temporal error: Invalid character while parsing hour value.' +
      #10'PlainTime P RangeError: Temporal error: Invalid character while parsing hour value.'#10'PlainTime PT R' +
      'angeError: Temporal error: Invalid character while parsing hour value.'#10'PlainTime  RangeError: Tempora' +
      'l error: Parsing ended abruptly.'#10'PlainTime x RangeError: Temporal error: Invalid character while pars' +
      'ing hour value.'#10'PlainTime TypeError: Method invoked on an object that is not Temporal.PlainTime. Type' +
      'Error: Temporal error: Time-like argument must be object or string TypeError: Temporal error: Time-like a' +
      'rgument must be object or string TypeError: Temporal error: Must specify at least one time field. TypeErr' +
      'or: Temporal error: Time-like argument must be object or string TypeError: Do not use Temporal.PlainTime.' +
      'prototype.valueOf; use Temporal.PlainTime.prototype.compare for comparison. length,name,prototype,from,co' +
      'mpare constructor,hour,minute,second,millisecond,microsecond,nanosecond,add,subtract,with,until,since,rou' +
      'nd,equals,toLocaleString,toString,toJSON,valueOf'#10'PlainDateTime 2024-02-29 2024-02-29T00:00:00'#10'Pla' +
      'inDateTime 2023-02-29 RangeError: Temporal error: Parsed day value not in a valid range.'#10'PlainDateTim' +
      'e 20240229 2024-02-29T00:00:00'#10'PlainDateTime 2024-060 RangeError: Temporal error: Invalid character w' +
      'hile parsing date separator.'#10'PlainDateTime 2024-02 RangeError: Temporal error: Invalid character whil' +
      'e parsing date separator.'#10'PlainDateTime --02-29 RangeError: Temporal error: Invalid character while p' +
      'arsing extended year value.'#10'PlainDateTime 02-29 RangeError: Temporal error: Invalid character while p' +
      'arsing year value.'#10'PlainDateTime 12:34 RangeError: Temporal error: Invalid character while parsing ye' +
      'ar value.'#10'PlainDateTime T1234 RangeError: Temporal error: Invalid character while parsing year value.' +
      #10'PlainDateTime 12:34:60 RangeError: Temporal error: Invalid character while parsing year value.'#10'Pla' +
      'inDateTime 1234 RangeError: Temporal error: Parsing ended abruptly.'#10'PlainDateTime 2024-02-29T12:34:56' +
      '.123456789 2024-02-29T12:34:56.123456789'#10'PlainDateTime 2024-02-29 12:34:56,5Z RangeError: Temporal er' +
      'ror: UTC designator is not valid for DateTime parsing.'#10'PlainDateTime 2024-02-29T12:34+05:30[Asia/Kolk' +
      'ata][u-ca=hebrew] 2024-02-29T12:34:00[u-ca=hebrew]'#10'PlainDateTime 2024-02-29[!u-ca=hebrew] 2024-02-29T' +
      '00:00:00[u-ca=hebrew]'#10'PlainDateTime 2024-02-29T00:00[UTC][!foo=bar] RangeError: Temporal error: Unrec' +
      'ognized annoation is marked as critical.'#10'PlainDateTime +002024-02-29 2024-02-29T00:00:00'#10'PlainDat' +
      'eTime -000000-01-01 RangeError: Temporal error: Invalid character while parsing extended year value.'#10'P' +
      'lainDateTime -271821-04-19 RangeError: Temporal error: IsoDateTime not within a valid range.'#10'PlainDat' +
      'eTime -271821-04-20 -271821-04-20T00:00:00'#10'PlainDateTime +275760-09-13 +275760-09-13T00:00:00'#10'Pla' +
      'inDateTime +275760-09-14 RangeError: Temporal error: Date is not within ISO date time limits.'#10'PlainDa' +
      'teTime P1Y2M3W4DT5H6M7.008009001S RangeError: Temporal error: Invalid character while parsing year value.' +
      #10'PlainDateTime -PT0.5H RangeError: Temporal error: Invalid character while parsing extended year value.' +
      #10'PlainDateTime PT1.5M RangeError: Temporal error: Invalid character while parsing year value.'#10'Plain' +
      'DateTime P1Y-2M RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainDateTime' +
      ' P RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainDateTime PT RangeErro' +
      'r: Temporal error: Invalid character while parsing year value.'#10'PlainDateTime  RangeError: Temporal er' +
      'ror: Parsing ended abruptly.'#10'PlainDateTime x RangeError: Temporal error: Invalid character while pars' +
      'ing year value.'#10'PlainDateTime TypeError: Method invoked on an object that is not Temporal.PlainDateTi' +
      'me. TypeError: Temporal error: DateTime argument must be object or string. TypeError: Temporal error: Dat' +
      'eTime argument must be object or string. TypeError: Temporal error: PartialDateTime cannot be empty. Type' +
      'Error: Temporal error: DateTime argument must be object or string. TypeError: Do not use Temporal.PlainDa' +
      'teTime.prototype.valueOf; use Temporal.PlainDateTime.prototype.compare for comparison. length,name,protot' +
      'ype,from,compare constructor,calendarId,era,eraYear,year,month,monthCode,day,hour,minute,second,milliseco' +
      'nd,microsecond,nanosecond,dayOfWeek,dayOfYear,weekOfYear,yearOfWeek,daysInWeek,daysInMonth,daysInYear,mon' +
      'thsInYear,inLeapYear,with,withCalendar,withPlainTime,add,subtract,until,since,round,equals,toLocaleString' +
      ',toJSON,toString,valueOf,toZonedDateTime,toPlainDate,toPlainTime'#10'PlainYearMonth 2024-02-29 2024-02'#10 +
      'PlainYearMonth 2023-02-29 RangeError: Temporal error: Unexpected character found after parsing was comple' +
      'ted.'#10'PlainYearMonth 20240229 2024-02'#10'PlainYearMonth 2024-060 RangeError: Temporal error: Unexpect' +
      'ed character found after parsing was completed.'#10'PlainYearMonth 2024-02 2024-02'#10'PlainYearMonth --0' +
      '2-29 RangeError: Temporal error: Invalid character while parsing extended year value.'#10'PlainYearMonth ' +
      '02-29 RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainYearMonth 12:34 Ra' +
      'ngeError: Temporal error: Invalid character while parsing year value.'#10'PlainYearMonth T1234 RangeError' +
      ': Temporal error: Invalid character while parsing year value.'#10'PlainYearMonth 12:34:60 RangeError: Tem' +
      'poral error: Invalid character while parsing year value.'#10'PlainYearMonth 1234 RangeError: Temporal err' +
      'or: Parsing ended abruptly.'#10'PlainYearMonth 2024-02-29T12:34:56.123456789 2024-02'#10'PlainYearMonth 2' +
      '024-02-29 12:34:56,5Z RangeError: Temporal error: Unexpected character found after parsing was completed.' +
      #10'PlainYearMonth 2024-02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew] 2024-02-10[u-ca=hebrew]'#10'PlainYear' +
      'Month 2024-02-29[!u-ca=hebrew] 2024-02-10[u-ca=hebrew]'#10'PlainYearMonth 2024-02-29T00:00[UTC][!foo=bar]' +
      ' RangeError: Temporal error: Unexpected character found after parsing was completed.'#10'PlainYearMonth +' +
      '002024-02-29 2024-02'#10'PlainYearMonth -000000-01-01 RangeError: Temporal error: Invalid character while' +
      ' parsing extended year value.'#10'PlainYearMonth -271821-04-19 -271821-04'#10'PlainYearMonth -271821-04-2' +
      '0 -271821-04'#10'PlainYearMonth +275760-09-13 +275760-09'#10'PlainYearMonth +275760-09-14 +275760-09'#10'P' +
      'lainYearMonth P1Y2M3W4DT5H6M7.008009001S RangeError: Temporal error: Invalid character while parsing year' +
      ' value.'#10'PlainYearMonth -PT0.5H RangeError: Temporal error: Invalid character while parsing extended y' +
      'ear value.'#10'PlainYearMonth PT1.5M RangeError: Temporal error: Invalid character while parsing year val' +
      'ue.'#10'PlainYearMonth P1Y-2M RangeError: Temporal error: Invalid character while parsing year value.'#10 +
      'PlainYearMonth P RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainYearMon' +
      'th PT RangeError: Temporal error: Invalid character while parsing year value.'#10'PlainYearMonth  RangeEr' +
      'ror: Temporal error: Parsing ended abruptly.'#10'PlainYearMonth x RangeError: Temporal error: Invalid cha' +
      'racter while parsing year value.'#10'PlainYearMonth TypeError: Method invoked on an object that is not Te' +
      'mporal.PlainYearMonth. TypeError: Temporal error: YearMonth argument must be object or string. TypeError:' +
      ' Temporal error: YearMonth argument must be object or string. TypeError: Temporal error: Required year fi' +
      'eld is empty. TypeError: Temporal error: YearMonth argument must be object or string. TypeError: Do not u' +
      'se Temporal.PlainYearMonth.prototype.valueOf; use Temporal.PlainYearMonth.prototype.compare for compariso' +
      'n. length,name,prototype,from,compare constructor,calendarId,era,eraYear,year,month,monthCode,daysInYear,' +
      'daysInMonth,monthsInYear,inLeapYear,with,add,subtract,until,since,equals,toLocaleString,toString,toJSON,v' +
      'alueOf,toPlainDate'#10'PlainMonthDay 2024-02-29 02-29'#10'PlainMonthDay 2023-02-29 RangeError: Temporal e' +
      'rror: Parsed month value not in a valid range.'#10'PlainMonthDay 20240229 02-29'#10'PlainMonthDay 2024-06' +
      '0 RangeError: Temporal error: Parsed month value not in a valid range.'#10'PlainMonthDay 2024-02 RangeErr' +
      'or: Temporal error: Parsed month value not in a valid range.'#10'PlainMonthDay --02-29 02-29'#10'PlainMon' +
      'thDay 02-29 02-29'#10'PlainMonthDay 12:34 RangeError: Temporal error: Invalid character while parsing day' +
      ' value.'#10'PlainMonthDay T1234 RangeError: Temporal error: Invalid character while parsing month value.'#10 +
      'PlainMonthDay 12:34:60 RangeError: Temporal error: Invalid character while parsing day value.'#10'PlainMo' +
      'nthDay 1234 RangeError: Temporal error: MonthDay was not valid.'#10'PlainMonthDay 2024-02-29T12:34:56.123' +
      '456789 02-29'#10'PlainMonthDay 2024-02-29 12:34:56,5Z RangeError: Temporal error: Parsed month value not ' +
      'in a valid range.'#10'PlainMonthDay 2024-02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew] 1970-02-26[u-ca=heb' +
      'rew]'#10'PlainMonthDay 2024-02-29[!u-ca=hebrew] 1970-02-26[u-ca=hebrew]'#10'PlainMonthDay 2024-02-29T00:0' +
      '0[UTC][!foo=bar] RangeError: Temporal error: Parsed month value not in a valid range.'#10'PlainMonthDay +' +
      '002024-02-29 02-29'#10'PlainMonthDay -000000-01-01 RangeError: Temporal error: MonthDay must begin with a' +
      ' month or ''--'''#10'PlainMonthDay -271821-04-19 04-19'#10'PlainMonthDay -271821-04-20 04-20'#10'PlainMon' +
      'thDay +275760-09-13 09-13'#10'PlainMonthDay +275760-09-14 09-14'#10'PlainMonthDay P1Y2M3W4DT5H6M7.0080090' +
      '01S RangeError: Temporal error: Invalid character while parsing month value.'#10'PlainMonthDay -PT0.5H Ra' +
      'ngeError: Temporal error: MonthDay must begin with a month or ''--'''#10'PlainMonthDay PT1.5M RangeError:' +
      ' Temporal error: Invalid character while parsing month value.'#10'PlainMonthDay P1Y-2M RangeError: Tempor' +
      'al error: Invalid character while parsing month value.'#10'PlainMonthDay P RangeError: Temporal error: In' +
      'valid character while parsing month value.'#10'PlainMonthDay PT RangeError: Temporal error: Invalid chara' +
      'cter while parsing month value.'#10'PlainMonthDay  RangeError: Temporal error: Parsing ended abruptly.'#10 +
      'PlainMonthDay x RangeError: Temporal error: Invalid character while parsing month value.'#10'PlainMonthDa' +
      'y TypeError: Method invoked on an object that is not Temporal.PlainYearMonth. TypeError: Temporal error: ' +
      'MonthDay argument must be object or string. TypeError: Temporal error: MonthDay argument must be object o' +
      'r string. TypeError: Temporal error: Required day field is empty. TypeError: Temporal error: MonthDay arg' +
      'ument must be object or string. TypeError: Do not use Temporal.PlainMonthDay.prototype.valueOf; use Tempo' +
      'ral.PlainMonthDay.prototype.compare for comparison. length,name,prototype,from constructor,calendarId,mon' +
      'thCode,day,with,equals,toLocaleString,toString,toJSON,valueOf,toPlainDate'#10'ZonedDateTime 2024-02-29 Ra' +
      'ngeError: Temporal error: Time zone annotation is required for parsing a zoned date time.'#10'ZonedDateTi' +
      'me 2023-02-29 RangeError: Temporal error: Parsed day value not in a valid range.'#10'ZonedDateTime 202402' +
      '29 RangeError: Temporal error: Time zone annotation is required for parsing a zoned date time.'#10'ZonedD' +
      'ateTime 2024-060 RangeError: Temporal error: Invalid character while parsing date separator.'#10'ZonedDat' +
      'eTime 2024-02 RangeError: Temporal error: Invalid character while parsing date separator.'#10'ZonedDateTi' +
      'me --02-29 RangeError: Temporal error: Invalid character while parsing extended year value.'#10'ZonedDate' +
      'Time 02-29 RangeError: Temporal error: Invalid character while parsing year value.'#10'ZonedDateTime 12:3' +
      '4 RangeError: Temporal error: Invalid character while parsing year value.'#10'ZonedDateTime T1234 RangeEr' +
      'ror: Temporal error: Invalid character while parsing year value.'#10'ZonedDateTime 12:34:60 RangeError: T' +
      'emporal error: Invalid character while parsing year value.'#10'ZonedDateTime 1234 RangeError: Temporal er' +
      'ror: Parsing ended abruptly.'#10'ZonedDateTime 2024-02-29T12:34:56.123456789 RangeError: Temporal error: ' +
      'Time zone annotation is required for parsing a zoned date time.'#10'ZonedDateTime 2024-02-29 12:34:56,5Z ' +
      'RangeError: Temporal error: Time zone annotation is required for parsing a zoned date time.'#10'ZonedDate' +
      'Time 2024-02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew] 2024-02-29T12:34:00+05:30[Asia/Kolkata][u-ca=hebre' +
      'w]'#10'ZonedDateTime 2024-02-29[!u-ca=hebrew] RangeError: Temporal error: Time zone annotation is require' +
      'd for parsing a zoned date time.'#10'ZonedDateTime 2024-02-29T00:00[UTC][!foo=bar] RangeError: Temporal e' +
      'rror: Unrecognized annoation is marked as critical.'#10'ZonedDateTime +002024-02-29 RangeError: Temporal ' +
      'error: Time zone annotation is required for parsing a zoned date time.'#10'ZonedDateTime -000000-01-01 Ra' +
      'ngeError: Temporal error: Invalid character while parsing extended year value.'#10'ZonedDateTime -271821-' +
      '04-19 RangeError: Temporal error: Time zone annotation is required for parsing a zoned date time.'#10'Zon' +
      'edDateTime -271821-04-20 RangeError: Temporal error: Time zone annotation is required for parsing a zoned' +
      ' date time.'#10'ZonedDateTime +275760-09-13 RangeError: Temporal error: Time zone annotation is required ' +
      'for parsing a zoned date time.'#10'ZonedDateTime +275760-09-14 RangeError: Temporal error: Time zone anno' +
      'tation is required for parsing a zoned date time.'#10'ZonedDateTime P1Y2M3W4DT5H6M7.008009001S RangeError' +
      ': Temporal error: Invalid character while parsing year value.'#10'ZonedDateTime -PT0.5H RangeError: Tempo' +
      'ral error: Invalid character while parsing extended year value.'#10'ZonedDateTime PT1.5M RangeError: Temp' +
      'oral error: Invalid character while parsing year value.'#10'ZonedDateTime P1Y-2M RangeError: Temporal err' +
      'or: Invalid character while parsing year value.'#10'ZonedDateTime P RangeError: Temporal error: Invalid c' +
      'haracter while parsing year value.'#10'ZonedDateTime PT RangeError: Temporal error: Invalid character whi' +
      'le parsing year value.'#10'ZonedDateTime  RangeError: Temporal error: Parsing ended abruptly.'#10'ZonedDa' +
      'teTime x RangeError: Temporal error: Invalid character while parsing year value.'#10'ZonedDateTime TypeEr' +
      'ror: Method invoked on an object that is not Temporal.ZonedDateTime. TypeError: Temporal error: ZonedDate' +
      'Time argument must be object or string. TypeError: Temporal error: ZonedDateTime argument must be object ' +
      'or string. TypeError: Temporal error: Must specify time zone. TypeError: Temporal error: ZonedDateTime ar' +
      'gument must be object or string. TypeError: Do not use Temporal.ZonedDateTime.prototype.valueOf; use Temp' +
      'oral.ZonedDateTime.prototype.compare for comparison. length,name,prototype,from,compare constructor,timeZ' +
      'oneId,calendarId,era,eraYear,year,month,monthCode,day,hour,minute,second,millisecond,microsecond,nanoseco' +
      'nd,epochMilliseconds,epochNanoseconds,dayOfWeek,dayOfYear,weekOfYear,yearOfWeek,hoursInDay,daysInWeek,day' +
      'sInMonth,daysInYear,monthsInYear,inLeapYear,offsetNanoseconds,offset,with,withCalendar,withPlainTime,with' +
      'TimeZone,add,subtract,until,since,round,equals,toLocaleString,toString,toJSON,valueOf,startOfDay,getTimeZ' +
      'oneTransition,toInstant,toPlainDate,toPlainTime,toPlainDateTime'#10'Instant 2024-02-29 RangeError: Tempor' +
      'al error: Required fields missing from Instant string.'#10'Instant 2023-02-29 RangeError: Temporal error:' +
      ' Parsed day value not in a valid range.'#10'Instant 20240229 RangeError: Temporal error: Required fields ' +
      'missing from Instant string.'#10'Instant 2024-060 RangeError: Temporal error: Invalid character while par' +
      'sing date separator.'#10'Instant 2024-02 RangeError: Temporal error: Invalid character while parsing date' +
      ' separator.'#10'Instant --02-29 RangeError: Temporal error: Invalid character while parsing extended year' +
      ' value.'#10'Instant 02-29 RangeError: Temporal error: Invalid character while parsing year value.'#10'Ins' +
      'tant 12:34 RangeError: Temporal error: Invalid character while parsing year value.'#10'Instant T1234 Rang' +
      'eError: Temporal error: Invalid character while parsing year value.'#10'Instant 12:34:60 RangeError: Temp' +
      'oral error: Invalid character while parsing year value.'#10'Instant 1234 RangeError: Temporal error: Pars' +
      'ing ended abruptly.'#10'Instant 2024-02-29T12:34:56.123456789 RangeError: Temporal error: Required fields' +
      ' missing from Instant string.'#10'Instant 2024-02-29 12:34:56,5Z 2024-02-29T12:34:56.5Z'#10'Instant 2024-' +
      '02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew] 2024-02-29T07:04:00Z'#10'Instant 2024-02-29[!u-ca=hebrew] Ra' +
      'ngeError: Temporal error: Required fields missing from Instant string.'#10'Instant 2024-02-29T00:00[UTC][' +
      '!foo=bar] RangeError: Temporal error: Unrecognized annoation is marked as critical.'#10'Instant +002024-0' +
      '2-29 RangeError: Temporal error: Required fields missing from Instant string.'#10'Instant -000000-01-01 R' +
      'angeError: Temporal error: Invalid character while parsing extended year value.'#10'Instant -271821-04-19' +
      ' RangeError: Temporal error: Required fields missing from Instant string.'#10'Instant -271821-04-20 Range' +
      'Error: Temporal error: Required fields missing from Instant string.'#10'Instant +275760-09-13 RangeError:' +
      ' Temporal error: Required fields missing from Instant string.'#10'Instant +275760-09-14 RangeError: Tempo' +
      'ral error: Required fields missing from Instant string.'#10'Instant P1Y2M3W4DT5H6M7.008009001S RangeError' +
      ': Temporal error: Invalid character while parsing year value.'#10'Instant -PT0.5H RangeError: Temporal er' +
      'ror: Invalid character while parsing extended year value.'#10'Instant PT1.5M RangeError: Temporal error: ' +
      'Invalid character while parsing year value.'#10'Instant P1Y-2M RangeError: Temporal error: Invalid charac' +
      'ter while parsing year value.'#10'Instant P RangeError: Temporal error: Invalid character while parsing y' +
      'ear value.'#10'Instant PT RangeError: Temporal error: Invalid character while parsing year value.'#10'Ins' +
      'tant  RangeError: Temporal error: Parsing ended abruptly.'#10'Instant x RangeError: Temporal error: Inval' +
      'id character while parsing year value.'#10'Instant TypeError: Method invoked on an object that is not Tem' +
      'poral.Instant. TypeError: Temporal error: Instant argument must be Instant or string. TypeError: Temporal' +
      ' error: Instant argument must be Instant or string. RangeError: Temporal error: Invalid character while p' +
      'arsing year value. TypeError: Temporal error: Instant argument must be Instant or string. TypeError: Do n' +
      'ot use Temporal.Instant.prototype.valueOf; use Temporal.Instant.prototype.compare for comparison. length,' +
      'name,prototype,from,fromEpochMilliseconds,fromEpochNanoseconds,compare constructor,epochMilliseconds,epoc' +
      'hNanoseconds,add,subtract,until,since,round,equals,toLocaleString,toString,toJSON,valueOf,toZonedDateTime' +
      'ISO'#10'Duration 2024-02-29 RangeError: Temporal error: Invalid duration designator.'#10'Duration 2023-02' +
      '-29 RangeError: Temporal error: Invalid duration designator.'#10'Duration 20240229 RangeError: Temporal e' +
      'rror: Invalid duration designator.'#10'Duration 2024-060 RangeError: Temporal error: Invalid duration des' +
      'ignator.'#10'Duration 2024-02 RangeError: Temporal error: Invalid duration designator.'#10'Duration --02-' +
      '29 RangeError: Temporal error: Invalid duration designator.'#10'Duration 02-29 RangeError: Temporal error' +
      ': Invalid duration designator.'#10'Duration 12:34 RangeError: Temporal error: Invalid duration designator' +
      '.'#10'Duration T1234 RangeError: Temporal error: Invalid duration designator.'#10'Duration 12:34:60 Range' +
      'Error: Temporal error: Invalid duration designator.'#10'Duration 1234 RangeError: Temporal error: Invalid' +
      ' duration designator.'#10'Duration 2024-02-29T12:34:56.123456789 RangeError: Temporal error: Invalid dura' +
      'tion designator.'#10'Duration 2024-02-29 12:34:56,5Z RangeError: Temporal error: Invalid duration designa' +
      'tor.'#10'Duration 2024-02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew] RangeError: Temporal error: Invalid d' +
      'uration designator.'#10'Duration 2024-02-29[!u-ca=hebrew] RangeError: Temporal error: Invalid duration de' +
      'signator.'#10'Duration 2024-02-29T00:00[UTC][!foo=bar] RangeError: Temporal error: Invalid duration desig' +
      'nator.'#10'Duration +002024-02-29 RangeError: Temporal error: Invalid duration designator.'#10'Duration -' +
      '000000-01-01 RangeError: Temporal error: Invalid duration designator.'#10'Duration -271821-04-19 RangeErr' +
      'or: Temporal error: Invalid duration designator.'#10'Duration -271821-04-20 RangeError: Temporal error: I' +
      'nvalid duration designator.'#10'Duration +275760-09-13 RangeError: Temporal error: Invalid duration desig' +
      'nator.'#10'Duration +275760-09-14 RangeError: Temporal error: Invalid duration designator.'#10'Duration P' +
      '1Y2M3W4DT5H6M7.008009001S P1Y2M3W4DT5H6M7.008009001S'#10'Duration -PT0.5H -PT30M'#10'Duration PT1.5M PT1M' +
      '30S'#10'Duration P1Y-2M RangeError: Temporal error: Unexpected character found after parsing was complete' +
      'd.'#10'Duration P RangeError: Temporal error: Parsing ended abruptly.'#10'Duration PT RangeError: Tempora' +
      'l error: Invalid time duration designator.'#10'Duration  RangeError: Temporal error: Parsing ended abrupt' +
      'ly.'#10'Duration x RangeError: Temporal error: Invalid duration designator.'#10'Duration TypeError: Metho' +
      'd invoked on an object that is not Temporal.Duration. TypeError: Temporal error: Duration argument must b' +
      'e Duration or string. TypeError: Temporal error: Duration argument must be Duration or string. TypeError:' +
      ' Temporal error: Did not provide any valid Duration fields. TypeError: Temporal error: Duration argument ' +
      'must be Duration or string. TypeError: Do not use Temporal.Duration.prototype.valueOf; use Temporal.Durat' +
      'ion.prototype.compare for comparison. length,name,prototype,from,compare constructor,years,months,weeks,d' +
      'ays,hours,minutes,seconds,milliseconds,microseconds,nanoseconds,sign,blank,with,negated,abs,add,subtract,' +
      'round,total,toLocaleString,toString,toJSON,valueOf'#10'2012-02-01 year month P1M PT0S P1M PT0S PT0S PT0S ' +
      'PT0S PT0S PT0S PT0S'#10'2012-02-01 month week P1W PT0S P1W PT0S PT0S PT0S PT0S PT0S PT0S PT0S'#10'2012-02' +
      '-01 week day P2D PT0S P2D PT0S PT0S PT0S PT0S PT0S PT0S PT0S'#10'2012-02-01 day hour PT18H PT12H PT18H PT' +
      '12H PT18H PT18H PT18H PT18H PT18H -PT15H'#10'2012-02-01 hour minute PT15H45M PT15H30M PT15H45M PT15H30M P' +
      'T15H45M PT15H45M PT15H45M PT15H45M PT15H45M -PT15H44M'#10'2012-02-01 second millisecond PT56669.5S PT5666' +
      '9.25S PT56669.5S PT56669.25S PT56669.5S PT56669.5S PT56669.5S PT56669.5S PT56669.5S -PT56669.499S'#10'201' +
      '2-02-01 year nanosecond PT15H44M29.4993993S PT15H44M29.4993993S PT15H44M29.4993993S PT15H44M29.4993993S P' +
      'T15H44M29.4993993S PT15H44M29.4993993S PT15H44M29.4993993S PT15H44M29.4993993S PT15H44M29.4993993S -PT15H' +
      '44M29.4993993S'#10'2012-02-01 year year P3Y PT0S P3Y PT0S PT0S PT0S PT0S PT0S PT0S PT0S'#10'2013-01-31T08' +
      ':15:30.5006007 year month P1Y P1Y P1Y P1Y P1Y P1Y P1Y P1Y P1Y -P1Y'#10'2013-01-31T08:15:30.5006007 month ' +
      'week P12M P12M P12M P12M P12M P12M P12M P12M P12M -P12M'#10'2013-01-31T08:15:30.5006007 week day P52W2D P' +
      '52W2D P52W2D P52W2D P52W2D P52W2D P52W2D P52W2D P52W2D -P52W2D'#10'2013-01-31T08:15:30.5006007 day hour P' +
      '366D P366D P366D P366D P366D P366D P366D P366D P366D -P366D'#10'2013-01-31T08:15:30.5006007 hour minute P' +
      'T8784H PT8784H PT8784H PT8784H PT8784H PT8784H PT8784H PT8784H PT8784H -PT8784H'#10'2013-01-31T08:15:30.5' +
      '006007 second millisecond PT31622400S PT31622400S PT31622400S PT31622400S PT31622400S PT31622400S PT31622' +
      '400S PT31622400S PT31622400S -PT31622400S'#10'2013-01-31T08:15:30.5006007 year nanosecond P1Y P1Y P1Y P1Y' +
      ' P1Y P1Y P1Y P1Y P1Y -P1Y'#10'2013-01-31T08:15:30.5006007 year year P3Y PT0S P3Y PT0S PT0S PT0S PT0S PT0S' +
      ' PT0S -P1Y'#10'2011-12-31T23:59 year month PT0S -P1M -P1M PT0S -P1M -P1M -P1M -P1M -P1M PT0S'#10'2011-12-' +
      '31T23:59 month week -P4W -P5W -P5W -P4W -P4W -P4W -P4W -P4W -P4W P4W'#10'2011-12-31T23:59 week day -P4W2D' +
      ' -P4W4D -P4W4D -P4W2D -P4W2D -P4W2D -P4W2D -P4W2D -P4W2D P4W2D'#10'2011-12-31T23:59 day hour -P30DT6H -P3' +
      '0DT12H -P30DT12H -P30DT6H -P30DT6H -P30DT6H -P30DT6H -P30DT6H -P30DT6H P30DT8H'#10'2011-12-31T23:59 hour ' +
      'minute -PT728H15M -PT728H30M -PT728H30M -PT728H15M -PT728H15M -PT728H15M -PT728H15M -PT728H15M -PT728H15M' +
      ' PT728H16M'#10'2011-12-31T23:59 second millisecond -PT2621790.5S -PT2621790.75S -PT2621790.75S -PT2621790' +
      '.5S -PT2621790.5S -PT2621790.5S -PT2621790.5S -PT2621790.5S -PT2621790.5S PT2621790.5S'#10'2011-12-31T23:' +
      '59 year nanosecond -P30DT8H16M30.5006007S -P30DT8H16M30.5006007S -P30DT8H16M30.5006007S -P30DT8H16M30.500' +
      '6007S -P30DT8H16M30.5006007S -P30DT8H16M30.5006007S -P30DT8H16M30.5006007S -P30DT8H16M30.5006007S -P30DT8' +
      'H16M30.5006007S P30DT8H16M30.5006007S'#10'2011-12-31T23:59 year year PT0S -P3Y -P3Y PT0S PT0S PT0S PT0S P' +
      'T0S PT0S PT0S'#10'2010-02-28T12:30 year month -P1Y10M -P1Y11M -P1Y11M -P1Y10M -P1Y11M -P1Y11M -P1Y11M -P1' +
      'Y11M -P1Y11M P1Y10M'#10'2010-02-28T12:30 month week -P22M4W -P22M5W -P22M5W -P22M4W -P22M4W -P22M4W -P22M' +
      '4W -P22M4W -P22M4W P22M4W'#10'2010-02-28T12:30 week day -P100W -P100W2D -P100W2D -P100W -P100W2D -P100W2D' +
      ' -P100W2D -P100W2D -P100W2D P100W1D'#10'2010-02-28T12:30 day hour -P701DT18H -P702D -P702D -P701DT18H -P7' +
      '01DT18H -P701DT18H -P701DT18H -P701DT18H -P701DT18H P701DT19H'#10'2010-02-28T12:30 hour minute -PT16843H4' +
      '5M -PT16844H -PT16844H -PT16843H45M -PT16843H45M -PT16843H45M -PT16843H45M -PT16843H45M -PT16843H45M PT16' +
      '843H45M'#10'2010-02-28T12:30 second millisecond -PT60637530.5S -PT60637530.75S -PT60637530.75S -PT6063753' +
      '0.5S -PT60637530.5S -PT60637530.5S -PT60637530.5S -PT60637530.5S -PT60637530.5S PT60637530.5S'#10'2010-02' +
      '-28T12:30 year nanosecond -P1Y10M30DT19H45M30.5006007S -P1Y10M30DT19H45M30.5006007S -P1Y10M30DT19H45M30.5' +
      '006007S -P1Y10M30DT19H45M30.5006007S -P1Y10M30DT19H45M30.5006007S -P1Y10M30DT19H45M30.5006007S -P1Y10M30D' +
      'T19H45M30.5006007S -P1Y10M30DT19H45M30.5006007S -P1Y10M30DT19H45M30.5006007S P1Y10M30DT19H45M30.5006007S'#10 +
      '2010-02-28T12:30 year year PT0S -P3Y -P3Y PT0S -P3Y -P3Y -P3Y -P3Y -P3Y P1Y'#10'2019-07-15T03:00:00.00000' +
      '0001 year month P7Y6M P7Y5M P7Y6M P7Y5M P7Y5M P7Y5M P7Y5M P7Y5M P7Y5M -P7Y5M'#10'2019-07-15T03:00:00.0000' +
      '00001 month week P89M3W P89M2W P89M3W P89M2W P89M2W P89M2W P89M2W P89M2W P89M2W -P89M2W'#10'2019-07-15T03' +
      ':00:00.000000001 week day P388W6D P388W4D P388W6D P388W4D P388W6D P388W6D P388W6D P388W6D P388W6D -P388W5' +
      'D'#10'2019-07-15T03:00:00.000000001 day hour P2722D P2721DT18H P2722D P2721DT18H P2721DT18H P2721DT18H P2' +
      '721DT18H P2721DT18H P2721DT18H -P2721DT18H'#10'2019-07-15T03:00:00.000000001 hour minute PT65322H45M PT65' +
      '322H30M PT65322H45M PT65322H30M PT65322H45M PT65322H45M PT65322H45M PT65322H45M PT65322H45M -PT65322H44M'#10 +
      '2019-07-15T03:00:00.000000001 second millisecond PT235161869.5S PT235161869.25S PT235161869.5S PT23516186' +
      '9.25S PT235161869.5S PT235161869.5S PT235161869.5S PT235161869.5S PT235161869.5S -PT235161869.499S'#10'20' +
      '19-07-15T03:00:00.000000001 year nanosecond P7Y5M14DT18H44M29.499399301S P7Y5M14DT18H44M29.499399301S P7Y' +
      '5M14DT18H44M29.499399301S P7Y5M14DT18H44M29.499399301S P7Y5M14DT18H44M29.499399301S P7Y5M14DT18H44M29.499' +
      '399301S P7Y5M14DT18H44M29.499399301S P7Y5M14DT18H44M29.499399301S P7Y5M14DT18H44M29.499399301S -P7Y5M14DT' +
      '18H44M29.499399301S'#10'2019-07-15T03:00:00.000000001 year year P9Y P6Y P9Y P6Y P6Y P6Y P6Y P6Y P6Y -P7Y'#10 +
      'P1Y2M3W4DT5H6M7.008009001S undefined year RangeError: Temporal error:  RangeError: Temporal error: larges' +
      'tUnit when rounding Duration was not the largest provided unit RangeError: Temporal error: largestUnit wh' +
      'en rounding Duration was not the largest provided unit'#10'P1Y2M3W4DT5H6M7.008009001S undefined month Ran' +
      'geError: Temporal error:  RangeError: Temporal error: largestUnit when rounding Duration was not the larg' +
      'est provided unit RangeError: Temporal error: largestUnit when rounding Duration was not the largest prov' +
      'ided unit'#10'P1Y2M3W4DT5H6M7.008009001S undefined week RangeError: Temporal error:  RangeError: Temporal' +
      ' error: largestUnit when rounding Duration was not the largest provided unit RangeError: Temporal error: ' +
      'largestUnit when rounding Duration was not the largest provided unit'#10'P1Y2M3W4DT5H6M7.008009001S undef' +
      'ined day RangeError: Temporal error:  RangeError: Temporal error: largestUnit when rounding Duration was ' +
      'not the largest provided unit RangeError: Temporal error: largestUnit when rounding Duration was not the ' +
      'largest provided unit'#10'P1Y2M3W4DT5H6M7.008009001S undefined hour RangeError: Temporal error:  RangeErr' +
      'or: Temporal error: largestUnit when rounding Duration was not the largest provided unit RangeError: Temp' +
      'oral error: largestUnit when rounding Duration was not the largest provided unit'#10'P1Y2M3W4DT5H6M7.0080' +
      '09001S undefined second RangeError: Temporal error:  RangeError: Temporal error: largestUnit when roundin' +
      'g Duration was not the largest provided unit RangeError: Temporal error: largestUnit when rounding Durati' +
      'on was not the largest provided unit'#10'P1Y2M3W4DT5H6M7.008009001S undefined nanosecond RangeError: Temp' +
      'oral error:  RangeError: Temporal error: largestUnit when rounding Duration was not the largest provided ' +
      'unit RangeError: Temporal error: largestUnit when rounding Duration was not the largest provided unit'#10 +
      'P1Y2M3W4DT5H6M7.008009001S 2020-01-31 year 1.2307194003046995 P1Y2M25DT5H6M7.008009001S P1Y'#10'P1Y2M3W4D' +
      'T5H6M7.008009001S 2020-01-31 month 14.840419370373843 P14M25DT5H6M7.008009001S P1Y3M'#10'P1Y2M3W4DT5H6M7.' +
      '008009001S 2020-01-31 week 64.3160830158879 P64W2DT5H6M7.008009001S P1Y2M4W'#10'P1Y2M3W4DT5H6M7.008009001' +
      'S 2020-01-31 day 450.2125811112153 P450DT5H6M7.008009001S P1Y2M25D'#10'P1Y2M3W4DT5H6M7.008009001S 2020-01' +
      '-31 hour 10805.101946669167 PT10805H6M7.008009001S P1Y2M25DT5H'#10'P1Y2M3W4DT5H6M7.008009001S 2020-01-31 ' +
      'second 38898367.008009 PT38898367.008009001S P1Y2M25DT5H6M7S'#10'P1Y2M3W4DT5H6M7.008009001S 2020-01-31 na' +
      'nosecond 38898367008009000 PT38898367.008009S P1Y2M25DT5H6M7.008009001S'#10'P1Y2M3W4DT5H6M7.008009001S 20' +
      '24-03-09T03:00[America/New_York] year 1.236198852359494 P1Y2M25DT5H6M7.008009001S P1Y'#10'P1Y2M3W4DT5H6M7' +
      '.008009001S 2024-03-09T03:00[America/New_York] month 14.813309068103719 P14M25DT5H6M7.008009001S P1Y3M'#10 +
      'P1Y2M3W4DT5H6M7.008009001S 2024-03-09T03:00[America/New_York] week 64.45894015874504 P64W3DT5H6M7.0080090' +
      '01S P1Y2M4W'#10'P1Y2M3W4DT5H6M7.008009001S 2024-03-09T03:00[America/New_York] day 451.2125811112153 P451D' +
      'T5H6M7.008009001S P1Y2M25D'#10'P1Y2M3W4DT5H6M7.008009001S 2024-03-09T03:00[America/New_York] hour 10828.1' +
      '01946669167 PT10828H6M7.008009001S P1Y2M25DT5H'#10'P1Y2M3W4DT5H6M7.008009001S 2024-03-09T03:00[America/Ne' +
      'w_York] second 38981167.008009 PT38981167.008009001S P1Y2M25DT5H6M7S'#10'P1Y2M3W4DT5H6M7.008009001S 2024-' +
      '03-09T03:00[America/New_York] nanosecond 38981167008009000 PT38981167.008009S P1Y2M25DT5H6M7.008009001S'#10 +
      '-P1Y2M3W4DT5H6M7.008009001S P1Y2M3W4DT5H6M7.008009001S 1 false RangeError: Temporal error: Largest unit c' +
      'annot be a calendar unit when adding two durations. RangeError: Temporal error: Largest unit cannot be a ' +
      'calendar unit when adding two durations. P1Y2M3W4DT5H6M7S P1Y2M3W4DT5H6M7.01S "P1Y2M3W4DT5H6M7.008009001S' +
      '" 1'#10'-P400DT30H undefined year RangeError: Temporal error:  RangeError: Temporal error: largestUnit wh' +
      'en rounding Duration was not the largest provided unit RangeError: Temporal error: largestUnit when round' +
      'ing Duration was not the largest provided unit'#10'-P400DT30H undefined month RangeError: Temporal error:' +
      '  RangeError: Temporal error: largestUnit when rounding Duration was not the largest provided unit RangeE' +
      'rror: Temporal error: largestUnit when rounding Duration was not the largest provided unit'#10'-P400DT30H' +
      ' undefined week RangeError: Temporal error:  RangeError: Temporal error: largestUnit when rounding Durati' +
      'on was not the largest provided unit RangeError: Temporal error: largestUnit when rounding Duration was n' +
      'ot the largest provided unit'#10'-P400DT30H undefined day -401.25 -P401DT6H -P401D'#10'-P400DT30H undefin' +
      'ed hour -9630 -PT9630H -P401DT6H'#10'-P400DT30H undefined second -34668000 -PT34668000S -P401DT6H'#10'-P4' +
      '00DT30H undefined nanosecond -34668000000000000 -PT34668000S -P401DT6H'#10'-P400DT30H 2020-01-31 year -1.' +
      '0993150684931507 -P1Y1M5DT6H -P1Y'#10'-P400DT30H 2020-01-31 month -13.169354838709678 -P13M5DT6H -P13M'#10 +
      '-P400DT30H 2020-01-31 week -57.32142857142857 -P57W2DT6H -P57W'#10'-P400DT30H 2020-01-31 day -401.25 -P40' +
      '1DT6H -P401D'#10'-P400DT30H 2020-01-31 hour -9630 -PT9630H -P401DT6H'#10'-P400DT30H 2020-01-31 second -34' +
      '668000 -PT34668000S -P401DT6H'#10'-P400DT30H 2020-01-31 nanosecond -34668000000000000 -PT34668000S -P401D' +
      'T6H'#10'-P400DT30H 2024-03-09T03:00[America/New_York] year -1.0965753424657534 -P1Y1M7DT6H -P1Y'#10'-P400' +
      'DT30H 2024-03-09T03:00[America/New_York] month -13.233870967741936 -P13M7DT6H -P13M'#10'-P400DT30H 2024-0' +
      '3-09T03:00[America/New_York] week -57.32142857142857 -P57W2DT6H -P57W'#10'-P400DT30H 2024-03-09T03:00[Ame' +
      'rica/New_York] day -401.25 -P401DT6H -P401D'#10'-P400DT30H 2024-03-09T03:00[America/New_York] hour -9630 ' +
      '-PT9630H -P401DT6H'#10'-P400DT30H 2024-03-09T03:00[America/New_York] second -34668000 -PT34668000S -P401D' +
      'T6H'#10'-P400DT30H 2024-03-09T03:00[America/New_York] nanosecond -34668000000000000 -PT34668000S -P401DT6' +
      'H'#10'P400DT30H P400DT30H -1 false -P401DT5H -P402DT6H -P401DT6H0S -P401DT6H0.00S "-P400DT30H" -1'#10'PT1' +
      '00000000S undefined year RangeError: Temporal error:  RangeError: Temporal error: largestUnit when roundi' +
      'ng Duration was not the largest provided unit RangeError: Temporal error: largestUnit when rounding Durat' +
      'ion was not the largest provided unit'#10'PT100000000S undefined month RangeError: Temporal error:  Range' +
      'Error: Temporal error: largestUnit when rounding Duration was not the largest provided unit RangeError: T' +
      'emporal error: largestUnit when rounding Duration was not the largest provided unit'#10'PT100000000S unde' +
      'fined week RangeError: Temporal error:  RangeError: Temporal error: largestUnit when rounding Duration wa' +
      's not the largest provided unit RangeError: Temporal error: largestUnit when rounding Duration was not th' +
      'e largest provided unit'#10'PT100000000S undefined day 1157.4074074074074 P1157DT9H46M40S P1157D'#10'PT10' +
      '0000000S undefined hour 27777.777777777777 PT27777H46M40S PT27778H'#10'PT100000000S undefined second 1000' +
      '00000 PT100000000S PT100000000S'#10'PT100000000S undefined nanosecond 100000000000000000 PT100000000S PT1' +
      '00000000S'#10'PT100000000S 2020-01-31 year 3.1682394723490614 P3Y2M2DT9H46M40S P3Y'#10'PT100000000S 2020-' +
      '01-31 month 38.08024691358025 P38M2DT9H46M40S P38M'#10'PT100000000S 2020-01-31 week 165.34391534391534 P1' +
      '65W2DT9H46M40S P165W'#10'PT100000000S 2020-01-31 day 1157.4074074074074 P1157DT9H46M40S P1157D'#10'PT1000' +
      '00000S 2020-01-31 hour 27777.777777777777 PT27777H46M40S PT27778H'#10'PT100000000S 2020-01-31 second 1000' +
      '00000 PT100000000S PT100000000S'#10'PT100000000S 2020-01-31 nanosecond 100000000000000000 PT100000000S PT' +
      '100000000S'#10'PT100000000S 2024-03-09T03:00[America/New_York] year 3.1705120420967416 P3Y2M1DT10H46M40S ' +
      'P3Y'#10'PT100000000S 2024-03-09T03:00[America/New_York] month 38.046744324970135 P38M1DT10H46M40S P38M'#10 +
      'PT100000000S 2024-03-09T03:00[America/New_York] week 165.34986772486772 P165W2DT10H46M40S P165W'#10'PT100' +
      '000000S 2024-03-09T03:00[America/New_York] day 1157.4490740740741 P1157DT10H46M40S P1157D'#10'PT100000000' +
      'S 2024-03-09T03:00[America/New_York] hour 27777.777777777777 PT27777H46M40S PT27778H'#10'PT100000000S 202' +
      '4-03-09T03:00[America/New_York] second 100000000 PT100000000S PT100000000S'#10'PT100000000S 2024-03-09T03' +
      ':00[America/New_York] nanosecond 100000000000000000 PT100000000S PT100000000S'#10'-PT100000000S PT1000000' +
      '00S 1 false PT27778H46M40S P1156DT9H46M40S PT100000000S PT100000000.00S "PT100000000S" 1'#10'P11M30DT23H5' +
      '9M59.999999999S undefined year RangeError: Temporal error:  RangeError: Temporal error: largestUnit when ' +
      'rounding Duration was not the largest provided unit RangeError: Temporal error: largestUnit when rounding' +
      ' Duration was not the largest provided unit'#10'P11M30DT23H59M59.999999999S undefined month RangeError: T' +
      'emporal error:  RangeError: Temporal error: largestUnit when rounding Duration was not the largest provid' +
      'ed unit RangeError: Temporal error: largestUnit when rounding Duration was not the largest provided unit'#10 +
      'P11M30DT23H59M59.999999999S undefined week RangeError: Temporal error:  RangeError: Temporal error: large' +
      'stUnit when rounding Duration was not the largest provided unit RangeError: Temporal error: largestUnit w' +
      'hen rounding Duration was not the largest provided unit'#10'P11M30DT23H59M59.999999999S undefined day Ran' +
      'geError: Temporal error:  RangeError: Temporal error: largestUnit when rounding Duration was not the larg' +
      'est provided unit RangeError: Temporal error: largestUnit when rounding Duration was not the largest prov' +
      'ided unit'#10'P11M30DT23H59M59.999999999S undefined hour RangeError: Temporal error:  RangeError: Tempora' +
      'l error: largestUnit when rounding Duration was not the largest provided unit RangeError: Temporal error:' +
      ' largestUnit when rounding Duration was not the largest provided unit'#10'P11M30DT23H59M59.999999999S und' +
      'efined second RangeError: Temporal error:  RangeError: Temporal error: largestUnit when rounding Duration' +
      ' was not the largest provided unit RangeError: Temporal error: largestUnit when rounding Duration was not' +
      ' the largest provided unit'#10'P11M30DT23H59M59.999999999S undefined nanosecond RangeError: Temporal erro' +
      'r:  RangeError: Temporal error: largestUnit when rounding Duration was not the largest provided unit Rang' +
      'eError: Temporal error: largestUnit when rounding Duration was not the largest provided unit'#10'P11M30DT' +
      '23H59M59.999999999S 2020-01-31 year 1 P11M30DT23H59M59.999999999S P1Y'#10'P11M30DT23H59M59.999999999S 202' +
      '0-01-31 month 12 P11M30DT23H59M59.999999999S P12M'#10'P11M30DT23H59M59.999999999S 2020-01-31 week 52.2857' +
      '14285714285 P52W1DT23H59M59.999999999S P11M4W'#10'P11M30DT23H59M59.999999999S 2020-01-31 day 366 P365DT23' +
      'H59M59.999999999S P12M'#10'P11M30DT23H59M59.999999999S 2020-01-31 hour 8784 PT8783H59M59.999999999S P12M'#10 +
      'P11M30DT23H59M59.999999999S 2020-01-31 second 31622400 PT31622399.999999999S P12M'#10'P11M30DT23H59M59.99' +
      '9999999S 2020-01-31 nanosecond 31622400000000000 PT31622400S P11M30DT23H59M59.999999999S'#10'P11M30DT23H5' +
      '9M59.999999999S 2024-03-09T03:00[America/New_York] year 1.0082191780821919 P1Y2DT23H59M59.999999999S P1Y'#10 +
      'P11M30DT23H59M59.999999999S 2024-03-09T03:00[America/New_York] month 12.096774193548386 P12M2DT23H59M59.9' +
      '99999999S P12M'#10'P11M30DT23H59M59.999999999S 2024-03-09T03:00[America/New_York] week 52.5688622754491 P' +
      '52W3DT23H59M59.999999999S P12M'#10'P11M30DT23H59M59.999999999S 2024-03-09T03:00[America/New_York] day 368' +
      ' P367DT23H59M59.999999999S P12M3D'#10'P11M30DT23H59M59.999999999S 2024-03-09T03:00[America/New_York] hour' +
      ' 8831 PT8830H59M59.999999999S P12M3D'#10'P11M30DT23H59M59.999999999S 2024-03-09T03:00[America/New_York] s' +
      'econd 31791600 PT31791599.999999999S P12M3D'#10'P11M30DT23H59M59.999999999S 2024-03-09T03:00[America/New_' +
      'York] nanosecond 31791600000000000 PT31791600S P12M2DT23H59M59.999999999S'#10'-P11M30DT23H59M59.999999999' +
      'S P11M30DT23H59M59.999999999S 1 false RangeError: Temporal error: Largest unit cannot be a calendar unit ' +
      'when adding two durations. RangeError: Temporal error: Largest unit cannot be a calendar unit when adding' +
      ' two durations. P11M30DT23H59M59S P11M31DT0.00S "P11M30DT23H59M59.999999999S" 1'#10'-PT0.5S undefined yea' +
      'r RangeError: Temporal error:  RangeError: Temporal error: largestUnit when rounding Duration was not the' +
      ' largest provided unit RangeError: Temporal error: largestUnit when rounding Duration was not the largest' +
      ' provided unit'#10'-PT0.5S undefined month RangeError: Temporal error:  RangeError: Temporal error: large' +
      'stUnit when rounding Duration was not the largest provided unit RangeError: Temporal error: largestUnit w' +
      'hen rounding Duration was not the largest provided unit'#10'-PT0.5S undefined week RangeError: Temporal e' +
      'rror:  RangeError: Temporal error: largestUnit when rounding Duration was not the largest provided unit R' +
      'angeError: Temporal error: largestUnit when rounding Duration was not the largest provided unit'#10'-PT0.' +
      '5S undefined day -0.000005787037037037037 -PT0.5S PT0S'#10'-PT0.5S undefined hour -0.0001388888888888889 ' +
      '-PT0.5S PT0S'#10'-PT0.5S undefined second -0.5 -PT0.5S -PT1S'#10'-PT0.5S undefined nanosecond -500000000 ' +
      '-PT0.5S -PT0.5S'#10'-PT0.5S 2020-01-31 year -1.5854895991882293e-8 -PT0.5S PT0S'#10'-PT0.5S 2020-01-31 mo' +
      'nth -1.8667861409796895e-7 -PT0.5S PT0S'#10'-PT0.5S 2020-01-31 week -8.267195767195768e-7 -PT0.5S PT0S'#10 +
      '-PT0.5S 2020-01-31 day -0.000005787037037037037 -PT0.5S PT0S'#10'-PT0.5S 2020-01-31 hour -0.0001388888888' +
      '888889 -PT0.5S PT0S'#10'-PT0.5S 2020-01-31 second -0.5 -PT0.5S -PT1S'#10'-PT0.5S 2020-01-31 nanosecond -5' +
      '00000000 -PT0.5S -PT0.5S'#10'-PT0.5S 2024-03-09T03:00[America/New_York] year -1.5811576603926332e-8 -PT0.' +
      '5S PT0S'#10'-PT0.5S 2024-03-09T03:00[America/New_York] month -1.9955300127713922e-7 -PT0.5S PT0S'#10'-PT0' +
      '.5S 2024-03-09T03:00[America/New_York] week -8.267195767195768e-7 -PT0.5S PT0S'#10'-PT0.5S 2024-03-09T03:' +
      '00[America/New_York] day -0.000005787037037037037 -PT0.5S PT0S'#10'-PT0.5S 2024-03-09T03:00[America/New_Y' +
      'ork] hour -0.0001388888888888889 -PT0.5S PT0S'#10'-PT0.5S 2024-03-09T03:00[America/New_York] second -0.5 ' +
      '-PT0.5S -PT1S'#10'-PT0.5S 2024-03-09T03:00[America/New_York] nanosecond -500000000 -PT0.5S -PT0.5S'#10'PT' +
      '0.5S PT0.5S -1 false PT59M59.5S -P1DT0.5S PT0S -PT0.50S "-PT0.5S" -1'#10'day 1 2012-02-01T00:00:00 2012-0' +
      '1-31T00:00:00 2012-02-01T00:00:00 2012-01-31T00:00:00 2012-01-31T00:00:00 2012-01-31T00:00:00 2012-01-31T' +
      '00:00:00 2012-01-31T00:00:00 2012-01-31T00:00:00'#10'day 1 RangeError: Temporal error: Found date unit, e' +
      'xpect time unit RangeError: Temporal error: Found date unit, expect time unit RangeError: Temporal error:' +
      ' Found date unit, expect time unit RangeError: Temporal error: Found date unit, expect time unit RangeErr' +
      'or: Temporal error: Found date unit, expect time unit RangeError: Temporal error: Found date unit, expect' +
      ' time unit RangeError: Temporal error: Found date unit, expect time unit RangeError: Temporal error: Foun' +
      'd date unit, expect time unit RangeError: Temporal error: Found date unit, expect time unit'#10'day 1 201' +
      '2-02-01T00:00:00+01:00[Europe/Paris] 2012-01-31T00:00:00+01:00[Europe/Paris] 2012-02-01T00:00:00+01:00[Eu' +
      'rope/Paris] 2012-01-31T00:00:00+01:00[Europe/Paris] 2012-01-31T00:00:00+01:00[Europe/Paris] 2012-01-31T00' +
      ':00:00+01:00[Europe/Paris] 2012-01-31T00:00:00+01:00[Europe/Paris] 2012-01-31T00:00:00+01:00[Europe/Paris' +
      '] 2012-01-31T00:00:00+01:00[Europe/Paris]'#10'day 1 RangeError: Temporal error: Found date unit, expect t' +
      'ime unit RangeError: Temporal error: Found date unit, expect time unit RangeError: Temporal error: Found ' +
      'date unit, expect time unit RangeError: Temporal error: Found date unit, expect time unit RangeError: Tem' +
      'poral error: Found date unit, expect time unit RangeError: Temporal error: Found date unit, expect time u' +
      'nit RangeError: Temporal error: Found date unit, expect time unit RangeError: Temporal error: Found date ' +
      'unit, expect time unit RangeError: Temporal error: Found date unit, expect time unit'#10'hour 4 2012-01-3' +
      '1T12:00:00 2012-01-31T08:00:00 2012-01-31T12:00:00 2012-01-31T08:00:00 2012-01-31T08:00:00 2012-01-31T08:' +
      '00:00 2012-01-31T08:00:00 2012-01-31T08:00:00 2012-01-31T08:00:00'#10'hour 4 12:00:00 08:00:00 12:00:00 0' +
      '8:00:00 08:00:00 08:00:00 08:00:00 08:00:00 08:00:00'#10'hour 4 2012-01-31T12:00:00+01:00[Europe/Paris] 2' +
      '012-01-31T08:00:00+01:00[Europe/Paris] 2012-01-31T12:00:00+01:00[Europe/Paris] 2012-01-31T08:00:00+01:00[' +
      'Europe/Paris] 2012-01-31T08:00:00+01:00[Europe/Paris] 2012-01-31T08:00:00+01:00[Europe/Paris] 2012-01-31T' +
      '08:00:00+01:00[Europe/Paris] 2012-01-31T08:00:00+01:00[Europe/Paris] 2012-01-31T08:00:00+01:00[Europe/Par' +
      'is]'#10'hour 4 2012-01-31T12:00:00Z 2012-01-31T08:00:00Z 2012-01-31T12:00:00Z 2012-01-31T08:00:00Z 2012-0' +
      '1-31T08:00:00Z 2012-01-31T08:00:00Z 2012-01-31T08:00:00Z 2012-01-31T08:00:00Z 2012-01-31T08:00:00Z'#10'ho' +
      'ur 5 RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal erro' +
      'r: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible b' +
      'y roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError' +
      ': Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is ' +
      'not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncre' +
      'ment RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal erro' +
      'r: dividend is not divisible by roundingIncrement'#10'hour 5 RangeError: Temporal error: dividend is not ' +
      'divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement' +
      ' RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: d' +
      'ividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by ro' +
      'undingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Te' +
      'mporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not ' +
      'divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement' +
      #10'hour 5 RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal' +
      ' error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisi' +
      'ble by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement Range' +
      'Error: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividen' +
      'd is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by rounding' +
      'Increment RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal' +
      ' error: dividend is not divisible by roundingIncrement'#10'hour 5 RangeError: Temporal error: dividend is' +
      ' not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncr' +
      'ement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal err' +
      'or: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible ' +
      'by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeErro' +
      'r: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is' +
      ' not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncr' +
      'ement'#10'minute 30 2012-01-31T08:30:00 2012-01-31T08:00:00 2012-01-31T08:30:00 2012-01-31T08:00:00 2012-' +
      '01-31T08:30:00 2012-01-31T08:30:00 2012-01-31T08:30:00 2012-01-31T08:30:00 2012-01-31T08:30:00'#10'minute' +
      ' 30 08:30:00 08:00:00 08:30:00 08:00:00 08:30:00 08:30:00 08:30:00 08:30:00 08:30:00'#10'minute 30 2012-0' +
      '1-31T08:30:00+01:00[Europe/Paris] 2012-01-31T08:00:00+01:00[Europe/Paris] 2012-01-31T08:30:00+01:00[Europ' +
      'e/Paris] 2012-01-31T08:00:00+01:00[Europe/Paris] 2012-01-31T08:30:00+01:00[Europe/Paris] 2012-01-31T08:30' +
      ':00+01:00[Europe/Paris] 2012-01-31T08:30:00+01:00[Europe/Paris] 2012-01-31T08:30:00+01:00[Europe/Paris] 2' +
      '012-01-31T08:30:00+01:00[Europe/Paris]'#10'minute 30 2012-01-31T08:30:00Z 2012-01-31T08:00:00Z 2012-01-31' +
      'T08:30:00Z 2012-01-31T08:00:00Z 2012-01-31T08:30:00Z 2012-01-31T08:30:00Z 2012-01-31T08:30:00Z 2012-01-31' +
      'T08:30:00Z 2012-01-31T08:30:00Z'#10'second 1 2012-01-31T08:15:31 2012-01-31T08:15:30 2012-01-31T08:15:31 ' +
      '2012-01-31T08:15:30 2012-01-31T08:15:31 2012-01-31T08:15:31 2012-01-31T08:15:31 2012-01-31T08:15:31 2012-' +
      '01-31T08:15:31'#10'second 1 08:15:31 08:15:30 08:15:31 08:15:30 08:15:31 08:15:31 08:15:31 08:15:31 08:15' +
      ':31'#10'second 1 2012-01-31T08:15:31+01:00[Europe/Paris] 2012-01-31T08:15:30+01:00[Europe/Paris] 2012-01-' +
      '31T08:15:31+01:00[Europe/Paris] 2012-01-31T08:15:30+01:00[Europe/Paris] 2012-01-31T08:15:31+01:00[Europe/' +
      'Paris] 2012-01-31T08:15:31+01:00[Europe/Paris] 2012-01-31T08:15:31+01:00[Europe/Paris] 2012-01-31T08:15:3' +
      '1+01:00[Europe/Paris] 2012-01-31T08:15:31+01:00[Europe/Paris]'#10'second 1 2012-01-31T08:15:31Z 2012-01-3' +
      '1T08:15:30Z 2012-01-31T08:15:31Z 2012-01-31T08:15:30Z 2012-01-31T08:15:31Z 2012-01-31T08:15:31Z 2012-01-3' +
      '1T08:15:31Z 2012-01-31T08:15:31Z 2012-01-31T08:15:31Z'#10'microsecond 500 2012-01-31T08:15:30.501 2012-01' +
      '-31T08:15:30.5005 2012-01-31T08:15:30.501 2012-01-31T08:15:30.5005 2012-01-31T08:15:30.5005 2012-01-31T08' +
      ':15:30.5005 2012-01-31T08:15:30.5005 2012-01-31T08:15:30.5005 2012-01-31T08:15:30.5005'#10'microsecond 50' +
      '0 08:15:30.501 08:15:30.5005 08:15:30.501 08:15:30.5005 08:15:30.5005 08:15:30.5005 08:15:30.5005 08:15:3' +
      '0.5005 08:15:30.5005'#10'microsecond 500 2012-01-31T08:15:30.501+01:00[Europe/Paris] 2012-01-31T08:15:30.' +
      '5005+01:00[Europe/Paris] 2012-01-31T08:15:30.501+01:00[Europe/Paris] 2012-01-31T08:15:30.5005+01:00[Europ' +
      'e/Paris] 2012-01-31T08:15:30.5005+01:00[Europe/Paris] 2012-01-31T08:15:30.5005+01:00[Europe/Paris] 2012-0' +
      '1-31T08:15:30.5005+01:00[Europe/Paris] 2012-01-31T08:15:30.5005+01:00[Europe/Paris] 2012-01-31T08:15:30.5' +
      '005+01:00[Europe/Paris]'#10'microsecond 500 2012-01-31T08:15:30.501Z 2012-01-31T08:15:30.5005Z 2012-01-31' +
      'T08:15:30.501Z 2012-01-31T08:15:30.5005Z 2012-01-31T08:15:30.5005Z 2012-01-31T08:15:30.5005Z 2012-01-31T0' +
      '8:15:30.5005Z 2012-01-31T08:15:30.5005Z 2012-01-31T08:15:30.5005Z'#10'nanosecond 7 RangeError: Temporal e' +
      'rror: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisibl' +
      'e by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeEr' +
      'ror: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend ' +
      'is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIn' +
      'crement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal e' +
      'rror: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisibl' +
      'e by roundingIncrement'#10'nanosecond 7 RangeError: Temporal error: dividend is not divisible by rounding' +
      'Increment RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal' +
      ' error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisi' +
      'ble by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement Range' +
      'Error: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividen' +
      'd is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by rounding' +
      'Increment RangeError: Temporal error: dividend is not divisible by roundingIncrement'#10'nanosecond 7 Ran' +
      'geError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: divid' +
      'end is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundi' +
      'ngIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Tempor' +
      'al error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divi' +
      'sible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement Ran' +
      'geError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: divid' +
      'end is not divisible by roundingIncrement'#10'nanosecond 7 RangeError: Temporal error: dividend is not di' +
      'visible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement R' +
      'angeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temporal error: div' +
      'idend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roun' +
      'dingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement RangeError: Temp' +
      'oral error: dividend is not divisible by roundingIncrement RangeError: Temporal error: dividend is not di' +
      'visible by roundingIncrement RangeError: Temporal error: dividend is not divisible by roundingIncrement'#10 +
      '2012-02-29T08:15:30.5006007 2012-12-31T08:15:30.5006007 23:03:00 2020-12 02-29 TypeError: Temporal error:' +
      ' Invalid PlainDate fields provided.'#10'RangeError: Temporal error: not a valid ISO date. RangeError: Tem' +
      'poral error: Month out of range. RangeError: Temporal error: Invalid time provided RangeError: Temporal e' +
      'rror: Month out of range. RangeError: Temporal error: day value is not in a valid range. TypeError: Tempo' +
      'ral error: Invalid PlainDate fields provided.'#10'RangeError: Value other out of range for Temporal.Plain' +
      'DateTime.prototype.add options property overflow RangeError: Value other out of range for Temporal.PlainD' +
      'ateTime.prototype.with options property overflow RangeError: Value other out of range for Temporal.PlainT' +
      'ime.from options property overflow RangeError: Value other out of range for Temporal.PlainYearMonth.from ' +
      'options property overflow RangeError: Value other out of range for Temporal.PlainMonthDay.from options pr' +
      'operty overflow RangeError: Value other out of range for Temporal.PlainDate.from options property overflo' +
      'w'#10'1 365 1 2025 7 31 366 12 true M12 iso8601 undefined undefined ce 2024-12-30[u-ca=hebrew] 2024-12-30' +
      'T12:00:00 2024-12-30T00:00:00+09:00[Asia/Tokyo] 2024-12 12-30 TypeError: Do not use Temporal.PlainDate.pr' +
      'ototype.valueOf; use Temporal.PlainDate.prototype.compare for comparison. -1 true'#10'2024-12-30 2024-12-' +
      '30[u-ca=hebrew]'#10'2024-12-30[u-ca=iso8601] 2024-12-30[u-ca=hebrew]'#10'2024-12-30 2024-12-30'#10'2024-1' +
      '2-30[!u-ca=iso8601] 2024-12-30[!u-ca=hebrew]'#10'RangeError: Temporal error: Date is not within ISO date ' +
      'time limits. 2020-01-01 RangeError: Temporal error: Duration was not valid. RangeError: Temporal error: D' +
      'uration was not valid. RangeError: Temporal error: Expected finite integer. RangeError: Temporal error: N' +
      'anoseconds out of range. TypeError: Cannot convert 5 to a BigInt 1969-12-31T23:59:59.999Z 1969-12-31T23:5' +
      '9:59.999999999Z 1970-01-01T00:00:00Z RangeError: The number NaN cannot be converted to a BigInt because i' +
      't is not an integer TypeError: Method Date.prototype.toTemporalInstant called on incompatible receiver 1'#10),
    (Name: 'time_zones';
      Source: '// names of time zones, which of them are the same, and days on which clocks are set'#10'const names = [''' +
      'UTC'', ''utc'', ''Etc/UTC'', ''Etc/GMT'', ''GMT'', ''GMT0'', ''Etc/GMT+5'', ''Etc/GMT-14'', ''Zulu'', ''E' +
      'urope/London'', ''GB'','#10'  ''Europe/Belfast'', ''Europe/Jersey'', ''Asia/Calcutta'', ''asia/kolkata'',' +
      ' ''America/New_York'', ''US/Eastern'', ''EST5EDT'', ''EST'','#10'  ''America/Panama'', ''Africa/Abidjan''' +
      ', ''Africa/Accra'', ''Pacific/Apia'', ''Antarctica/Troll'', ''Asia/Kathmandu'', ''Asia/Katmandu'','#10'  ' +
      '''Australia/Lord_Howe'', ''+05:30'', ''-0800'', ''+00:00'', ''+01'', ''EAT'', ''PST'', ''SystemV/AST4'', ' +
      '''Factory'', ''Etc/Unknown'','#10'  ''Europe/Atlantis'', '''', ''+24:00'', ''+01:30:15'', ''2020-01-01T00' +
      ':00[Asia/Tokyo]'', ''2020-01-01T00:00Z'', ''2020-01-01T00:00+02:00'','#10'  ''2020-01-01''];'#10'const zo' +
      'nes = [];'#10'for (const name of names)'#10'  try {'#10'    const z = new Temporal.PlainDateTime(2024, 7,' +
      ' 1).toZonedDateTime(name);'#10'    zones.push(z);'#10'    print(name, z.toString(), z.epochMilliseconds);' +
      #10'  } catch (e) { print(name, String(e)); }'#10'for (const a of zones) {'#10'  const same = zones.filter' +
      '(b => b.withTimeZone(''UTC'').equals(a.withTimeZone(''UTC'')) && a.equals(b)).map(b => b.timeZoneId);'#10 +
      '  if (same.length > 1) print(same.join('' ''));'#10'}'#10'for (const name of [''America/New_York'', ''Eur' +
      'ope/Dublin'', ''Australia/Lord_Howe'', ''Asia/Tehran'', ''Africa/Casablanca'', ''Asia/Tokyo'','#10'  ''Pa' +
      'cific/Apia'', ''America/St_Johns'']) {'#10'  for (const direction of [''next'', ''previous'']) {'#10'    ' +
      'let z = Temporal.ZonedDateTime.from({ year: 2011, month: 12, day: 20, timeZone: name });'#10'    const fo' +
      'und = [];'#10'    for (let i = 0; i < 6 && z; i++) { z = z.getTimeZoneTransition(direction); found.push(S' +
      'tring(z)); }'#10'    print(direction, found.join('' ''));'#10'  }'#10'  for (const disambiguation of [''c' +
      'ompatible'', ''earlier'', ''later'', ''reject''])'#10'    for (const time of [''2024-03-10T02:30'', ''202' +
      '4-11-03T01:30'', ''2024-10-06T02:15'', ''2011-12-30T12:00''])'#10'      try {'#10'        const z = Tempo' +
      'ral.PlainDateTime.from(time).toZonedDateTime(name, { disambiguation });'#10'        print(disambiguation,' +
      ' z.toString(), z.hoursInDay, z.startOfDay().toString());'#10'      } catch (e) { print(disambiguation, ti' +
      'me, e.name); }'#10'}'#10'for (const text of [''2010-03-04T23:10:00+11:00[Antarctica/Casey]'', ''2010-03-0' +
      '5T00:45:00+11:00[Antarctica/Casey]'','#10'  ''2010-03-04T23:10:00+08:00[Antarctica/Casey]'', ''2010-03-05' +
      'T00:45:00+08:00[Antarctica/Casey]''])'#10'  for (const roundingMode of [''floor'', ''halfExpand'', ''ceil' +
      ''']) {'#10'    const z = Temporal.ZonedDateTime.from(text);'#10'    print(z.hoursInDay, z.startOfDay().to' +
      'String(), z.round({ smallestUnit: ''day'', roundingMode }).toString());'#10'  }'#10'for (const offset of ' +
      '[''use'', ''ignore'', ''prefer'', ''reject''])'#10'  for (const text of [''2024-07-01T12:00+01:00[America' +
      '/New_York]'', ''2024-11-03T01:30-05:00[America/New_York]'','#10'    ''2024-07-01T12:00Z[America/New_York]' +
      ''', ''2024-07-01T12:00[America/New_York]''])'#10'    try { print(offset, Temporal.ZonedDateTime.from(text' +
      ', { offset }).toString()); } catch (e) { print(offset, text, String(e)); }'#10'print(Temporal.Now.timeZon' +
      'eId());'#10;
      Printed: 'UTC 2024-07-01T00:00:00+00:00[UTC] 1719792000000'#10'utc 2024-07-01T00:00:00+00:00[UTC] 1719792000000'#10 +
      'Etc/UTC 2024-07-01T00:00:00+00:00[Etc/UTC] 1719792000000'#10'Etc/GMT 2024-07-01T00:00:00+00:00[Etc/GMT] 1' +
      '719792000000'#10'GMT 2024-07-01T00:00:00+00:00[GMT] 1719792000000'#10'GMT0 2024-07-01T00:00:00+00:00[GMT0' +
      '] 1719792000000'#10'Etc/GMT+5 2024-07-01T00:00:00-05:00[Etc/GMT+5] 1719810000000'#10'Etc/GMT-14 2024-07-0' +
      '1T00:00:00+14:00[Etc/GMT-14] 1719741600000'#10'Zulu 2024-07-01T00:00:00+00:00[Zulu] 1719792000000'#10'Eur' +
      'ope/London 2024-07-01T00:00:00+01:00[Europe/London] 1719788400000'#10'GB 2024-07-01T00:00:00+01:00[GB] 17' +
      '19788400000'#10'Europe/Belfast 2024-07-01T00:00:00+01:00[Europe/Belfast] 1719788400000'#10'Europe/Jersey ' +
      '2024-07-01T00:00:00+01:00[Europe/Jersey] 1719788400000'#10'Asia/Calcutta 2024-07-01T00:00:00+05:30[Asia/C' +
      'alcutta] 1719772200000'#10'asia/kolkata 2024-07-01T00:00:00+05:30[Asia/Kolkata] 1719772200000'#10'America' +
      '/New_York 2024-07-01T00:00:00-04:00[America/New_York] 1719806400000'#10'US/Eastern 2024-07-01T00:00:00-04' +
      ':00[US/Eastern] 1719806400000'#10'EST5EDT 2024-07-01T00:00:00-04:00[EST5EDT] 1719806400000'#10'EST 2024-0' +
      '7-01T00:00:00-05:00[EST] 1719810000000'#10'America/Panama 2024-07-01T00:00:00-05:00[America/Panama] 17198' +
      '10000000'#10'Africa/Abidjan 2024-07-01T00:00:00+00:00[Africa/Abidjan] 1719792000000'#10'Africa/Accra 2024' +
      '-07-01T00:00:00+00:00[Africa/Accra] 1719792000000'#10'Pacific/Apia 2024-07-01T00:00:00+13:00[Pacific/Apia' +
      '] 1719745200000'#10'Antarctica/Troll 2024-07-01T00:00:00+02:00[Antarctica/Troll] 1719784800000'#10'Asia/K' +
      'athmandu 2024-07-01T00:00:00+05:45[Asia/Kathmandu] 1719771300000'#10'Asia/Katmandu 2024-07-01T00:00:00+05' +
      ':45[Asia/Katmandu] 1719771300000'#10'Australia/Lord_Howe 2024-07-01T00:00:00+10:30[Australia/Lord_Howe] 1' +
      '719754200000'#10'+05:30 2024-07-01T00:00:00+05:30[+05:30] 1719772200000'#10'-0800 2024-07-01T00:00:00-08:' +
      '00[-08:00] 1719820800000'#10'+00:00 2024-07-01T00:00:00+00:00[+00:00] 1719792000000'#10'+01 2024-07-01T00' +
      ':00:00+01:00[+01:00] 1719788400000'#10'EAT RangeError: Temporal error: Not a valid time zone string'#10'P' +
      'ST RangeError: Temporal error: Not a valid time zone string'#10'SystemV/AST4 RangeError: Temporal error: ' +
      'Not a valid time zone string'#10'Factory RangeError: Temporal error: Not a valid time zone string'#10'Etc' +
      '/Unknown RangeError: Temporal error: Not a valid time zone string'#10'Europe/Atlantis RangeError: Tempora' +
      'l error: Not a valid time zone string'#10' RangeError: Temporal error: Not a valid time zone string'#10'+' +
      '24:00 RangeError: Temporal error: Not a valid time zone string'#10'+01:30:15 RangeError: Temporal error: ' +
      'Not a valid time zone string'#10'2020-01-01T00:00[Asia/Tokyo] 2024-07-01T00:00:00+09:00[Asia/Tokyo] 17197' +
      '59600000'#10'2020-01-01T00:00Z 2024-07-01T00:00:00+00:00[UTC] 1719792000000'#10'2020-01-01T00:00+02:00 20' +
      '24-07-01T00:00:00+02:00[+02:00] 1719784800000'#10'2020-01-01 RangeError: Temporal error: Not a valid time' +
      ' zone string'#10'UTC UTC Etc/UTC Etc/GMT GMT GMT0 Zulu UTC'#10'UTC UTC Etc/UTC Etc/GMT GMT GMT0 Zulu UTC'#10 +
      'UTC UTC Etc/UTC Etc/GMT GMT GMT0 Zulu UTC'#10'UTC UTC Etc/UTC Etc/GMT GMT GMT0 Zulu UTC'#10'UTC UTC Etc/U' +
      'TC Etc/GMT GMT GMT0 Zulu UTC'#10'UTC UTC Etc/UTC Etc/GMT GMT GMT0 Zulu UTC'#10'UTC UTC Etc/UTC Etc/GMT GM' +
      'T GMT0 Zulu UTC'#10'Europe/London GB Europe/Belfast'#10'Europe/London GB Europe/Belfast'#10'Europe/London' +
      ' GB Europe/Belfast'#10'Asia/Calcutta Asia/Kolkata'#10'Asia/Calcutta Asia/Kolkata'#10'America/New_York US/' +
      'Eastern EST5EDT'#10'America/New_York US/Eastern EST5EDT'#10'America/New_York US/Eastern EST5EDT'#10'EST A' +
      'merica/Panama'#10'EST America/Panama'#10'Asia/Kathmandu Asia/Katmandu'#10'Asia/Kathmandu Asia/Katmandu'#10 +
      'UTC UTC Etc/UTC Etc/GMT GMT GMT0 Zulu UTC'#10'next 2012-03-11T03:00:00-04:00[America/New_York] 2012-11-04' +
      'T01:00:00-05:00[America/New_York] 2013-03-10T03:00:00-04:00[America/New_York] 2013-11-03T01:00:00-05:00[A' +
      'merica/New_York] 2014-03-09T03:00:00-04:00[America/New_York] 2014-11-02T01:00:00-05:00[America/New_York]'#10 +
      'previous 2011-11-06T01:00:00-05:00[America/New_York] 2011-03-13T03:00:00-04:00[America/New_York] 2010-11-' +
      '07T01:00:00-05:00[America/New_York] 2010-03-14T03:00:00-04:00[America/New_York] 2009-11-01T01:00:00-05:00' +
      '[America/New_York] 2009-03-08T03:00:00-04:00[America/New_York]'#10'compatible 2024-03-10T03:30:00-04:00[A' +
      'merica/New_York] 23 2024-03-10T00:00:00-05:00[America/New_York]'#10'compatible 2024-11-03T01:30:00-04:00[' +
      'America/New_York] 25 2024-11-03T00:00:00-04:00[America/New_York]'#10'compatible 2024-10-06T02:15:00-04:00' +
      '[America/New_York] 24 2024-10-06T00:00:00-04:00[America/New_York]'#10'compatible 2011-12-30T12:00:00-05:0' +
      '0[America/New_York] 24 2011-12-30T00:00:00-05:00[America/New_York]'#10'earlier 2024-03-10T01:30:00-05:00[' +
      'America/New_York] 23 2024-03-10T00:00:00-05:00[America/New_York]'#10'earlier 2024-11-03T01:30:00-04:00[Am' +
      'erica/New_York] 25 2024-11-03T00:00:00-04:00[America/New_York]'#10'earlier 2024-10-06T02:15:00-04:00[Amer' +
      'ica/New_York] 24 2024-10-06T00:00:00-04:00[America/New_York]'#10'earlier 2011-12-30T12:00:00-05:00[Americ' +
      'a/New_York] 24 2011-12-30T00:00:00-05:00[America/New_York]'#10'later 2024-03-10T03:30:00-04:00[America/Ne' +
      'w_York] 23 2024-03-10T00:00:00-05:00[America/New_York]'#10'later 2024-11-03T01:30:00-05:00[America/New_Yo' +
      'rk] 25 2024-11-03T00:00:00-04:00[America/New_York]'#10'later 2024-10-06T02:15:00-04:00[America/New_York] ' +
      '24 2024-10-06T00:00:00-04:00[America/New_York]'#10'later 2011-12-30T12:00:00-05:00[America/New_York] 24 2' +
      '011-12-30T00:00:00-05:00[America/New_York]'#10'reject 2024-03-10T02:30 RangeError'#10'reject 2024-11-03T0' +
      '1:30 RangeError'#10'reject 2024-10-06T02:15:00-04:00[America/New_York] 24 2024-10-06T00:00:00-04:00[Ameri' +
      'ca/New_York]'#10'reject 2011-12-30T12:00:00-05:00[America/New_York] 24 2011-12-30T00:00:00-05:00[America/' +
      'New_York]'#10'next 2012-03-25T02:00:00+01:00[Europe/Dublin] 2012-10-28T01:00:00+00:00[Europe/Dublin] 2013' +
      '-03-31T02:00:00+01:00[Europe/Dublin] 2013-10-27T01:00:00+00:00[Europe/Dublin] 2014-03-30T02:00:00+01:00[E' +
      'urope/Dublin] 2014-10-26T01:00:00+00:00[Europe/Dublin]'#10'previous 2011-10-30T01:00:00+00:00[Europe/Dubl' +
      'in] 2011-03-27T02:00:00+01:00[Europe/Dublin] 2010-10-31T01:00:00+00:00[Europe/Dublin] 2010-03-28T02:00:00' +
      '+01:00[Europe/Dublin] 2009-10-25T01:00:00+00:00[Europe/Dublin] 2009-03-29T02:00:00+01:00[Europe/Dublin]'#10 +
      'compatible 2024-03-10T02:30:00+00:00[Europe/Dublin] 24 2024-03-10T00:00:00+00:00[Europe/Dublin]'#10'compa' +
      'tible 2024-11-03T01:30:00+00:00[Europe/Dublin] 24 2024-11-03T00:00:00+00:00[Europe/Dublin]'#10'compatible' +
      ' 2024-10-06T02:15:00+01:00[Europe/Dublin] 24 2024-10-06T00:00:00+01:00[Europe/Dublin]'#10'compatible 2011' +
      '-12-30T12:00:00+00:00[Europe/Dublin] 24 2011-12-30T00:00:00+00:00[Europe/Dublin]'#10'earlier 2024-03-10T0' +
      '2:30:00+00:00[Europe/Dublin] 24 2024-03-10T00:00:00+00:00[Europe/Dublin]'#10'earlier 2024-11-03T01:30:00+' +
      '00:00[Europe/Dublin] 24 2024-11-03T00:00:00+00:00[Europe/Dublin]'#10'earlier 2024-10-06T02:15:00+01:00[Eu' +
      'rope/Dublin] 24 2024-10-06T00:00:00+01:00[Europe/Dublin]'#10'earlier 2011-12-30T12:00:00+00:00[Europe/Dub' +
      'lin] 24 2011-12-30T00:00:00+00:00[Europe/Dublin]'#10'later 2024-03-10T02:30:00+00:00[Europe/Dublin] 24 20' +
      '24-03-10T00:00:00+00:00[Europe/Dublin]'#10'later 2024-11-03T01:30:00+00:00[Europe/Dublin] 24 2024-11-03T0' +
      '0:00:00+00:00[Europe/Dublin]'#10'later 2024-10-06T02:15:00+01:00[Europe/Dublin] 24 2024-10-06T00:00:00+01' +
      ':00[Europe/Dublin]'#10'later 2011-12-30T12:00:00+00:00[Europe/Dublin] 24 2011-12-30T00:00:00+00:00[Europe' +
      '/Dublin]'#10'reject 2024-03-10T02:30:00+00:00[Europe/Dublin] 24 2024-03-10T00:00:00+00:00[Europe/Dublin]'#10 +
      'reject 2024-11-03T01:30:00+00:00[Europe/Dublin] 24 2024-11-03T00:00:00+00:00[Europe/Dublin]'#10'reject 20' +
      '24-10-06T02:15:00+01:00[Europe/Dublin] 24 2024-10-06T00:00:00+01:00[Europe/Dublin]'#10'reject 2011-12-30T' +
      '12:00:00+00:00[Europe/Dublin] 24 2011-12-30T00:00:00+00:00[Europe/Dublin]'#10'next 2012-04-01T01:30:00+10' +
      ':30[Australia/Lord_Howe] 2012-10-07T02:30:00+11:00[Australia/Lord_Howe] 2013-04-07T01:30:00+10:30[Austral' +
      'ia/Lord_Howe] 2013-10-06T02:30:00+11:00[Australia/Lord_Howe] 2014-04-06T01:30:00+10:30[Australia/Lord_How' +
      'e] 2014-10-05T02:30:00+11:00[Australia/Lord_Howe]'#10'previous 2011-10-02T02:30:00+11:00[Australia/Lord_H' +
      'owe] 2011-04-03T01:30:00+10:30[Australia/Lord_Howe] 2010-10-03T02:30:00+11:00[Australia/Lord_Howe] 2010-0' +
      '4-04T01:30:00+10:30[Australia/Lord_Howe] 2009-10-04T02:30:00+11:00[Australia/Lord_Howe] 2009-04-05T01:30:' +
      '00+10:30[Australia/Lord_Howe]'#10'compatible 2024-03-10T02:30:00+11:00[Australia/Lord_Howe] 24 2024-03-10' +
      'T00:00:00+11:00[Australia/Lord_Howe]'#10'compatible 2024-11-03T01:30:00+11:00[Australia/Lord_Howe] 24 202' +
      '4-11-03T00:00:00+11:00[Australia/Lord_Howe]'#10'compatible 2024-10-06T02:45:00+11:00[Australia/Lord_Howe]' +
      ' 23.5 2024-10-06T00:00:00+10:30[Australia/Lord_Howe]'#10'compatible 2011-12-30T12:00:00+11:00[Australia/L' +
      'ord_Howe] 24 2011-12-30T00:00:00+11:00[Australia/Lord_Howe]'#10'earlier 2024-03-10T02:30:00+11:00[Austral' +
      'ia/Lord_Howe] 24 2024-03-10T00:00:00+11:00[Australia/Lord_Howe]'#10'earlier 2024-11-03T01:30:00+11:00[Aus' +
      'tralia/Lord_Howe] 24 2024-11-03T00:00:00+11:00[Australia/Lord_Howe]'#10'earlier 2024-10-06T01:45:00+10:30' +
      '[Australia/Lord_Howe] 23.5 2024-10-06T00:00:00+10:30[Australia/Lord_Howe]'#10'earlier 2011-12-30T12:00:00' +
      '+11:00[Australia/Lord_Howe] 24 2011-12-30T00:00:00+11:00[Australia/Lord_Howe]'#10'later 2024-03-10T02:30:' +
      '00+11:00[Australia/Lord_Howe] 24 2024-03-10T00:00:00+11:00[Australia/Lord_Howe]'#10'later 2024-11-03T01:3' +
      '0:00+11:00[Australia/Lord_Howe] 24 2024-11-03T00:00:00+11:00[Australia/Lord_Howe]'#10'later 2024-10-06T02' +
      ':45:00+11:00[Australia/Lord_Howe] 23.5 2024-10-06T00:00:00+10:30[Australia/Lord_Howe]'#10'later 2011-12-3' +
      '0T12:00:00+11:00[Australia/Lord_Howe] 24 2011-12-30T00:00:00+11:00[Australia/Lord_Howe]'#10'reject 2024-0' +
      '3-10T02:30:00+11:00[Australia/Lord_Howe] 24 2024-03-10T00:00:00+11:00[Australia/Lord_Howe]'#10'reject 202' +
      '4-11-03T01:30:00+11:00[Australia/Lord_Howe] 24 2024-11-03T00:00:00+11:00[Australia/Lord_Howe]'#10'reject ' +
      '2024-10-06T02:15 RangeError'#10'reject 2011-12-30T12:00:00+11:00[Australia/Lord_Howe] 24 2011-12-30T00:00' +
      ':00+11:00[Australia/Lord_Howe]'#10'next 2012-03-21T01:00:00+04:30[Asia/Tehran] 2012-09-20T23:00:00+03:30[' +
      'Asia/Tehran] 2013-03-22T01:00:00+04:30[Asia/Tehran] 2013-09-21T23:00:00+03:30[Asia/Tehran] 2014-03-22T01:' +
      '00:00+04:30[Asia/Tehran] 2014-09-21T23:00:00+03:30[Asia/Tehran]'#10'previous 2011-09-21T23:00:00+03:30[As' +
      'ia/Tehran] 2011-03-22T01:00:00+04:30[Asia/Tehran] 2010-09-21T23:00:00+03:30[Asia/Tehran] 2010-03-22T01:00' +
      ':00+04:30[Asia/Tehran] 2009-09-21T23:00:00+03:30[Asia/Tehran] 2009-03-22T01:00:00+04:30[Asia/Tehran]'#10'c' +
      'ompatible 2024-03-10T02:30:00+03:30[Asia/Tehran] 24 2024-03-10T00:00:00+03:30[Asia/Tehran]'#10'compatible' +
      ' 2024-11-03T01:30:00+03:30[Asia/Tehran] 24 2024-11-03T00:00:00+03:30[Asia/Tehran]'#10'compatible 2024-10-' +
      '06T02:15:00+03:30[Asia/Tehran] 24 2024-10-06T00:00:00+03:30[Asia/Tehran]'#10'compatible 2011-12-30T12:00:' +
      '00+03:30[Asia/Tehran] 24 2011-12-30T00:00:00+03:30[Asia/Tehran]'#10'earlier 2024-03-10T02:30:00+03:30[Asi' +
      'a/Tehran] 24 2024-03-10T00:00:00+03:30[Asia/Tehran]'#10'earlier 2024-11-03T01:30:00+03:30[Asia/Tehran] 24' +
      ' 2024-11-03T00:00:00+03:30[Asia/Tehran]'#10'earlier 2024-10-06T02:15:00+03:30[Asia/Tehran] 24 2024-10-06T' +
      '00:00:00+03:30[Asia/Tehran]'#10'earlier 2011-12-30T12:00:00+03:30[Asia/Tehran] 24 2011-12-30T00:00:00+03:' +
      '30[Asia/Tehran]'#10'later 2024-03-10T02:30:00+03:30[Asia/Tehran] 24 2024-03-10T00:00:00+03:30[Asia/Tehran' +
      ']'#10'later 2024-11-03T01:30:00+03:30[Asia/Tehran] 24 2024-11-03T00:00:00+03:30[Asia/Tehran]'#10'later 20' +
      '24-10-06T02:15:00+03:30[Asia/Tehran] 24 2024-10-06T00:00:00+03:30[Asia/Tehran]'#10'later 2011-12-30T12:00' +
      ':00+03:30[Asia/Tehran] 24 2011-12-30T00:00:00+03:30[Asia/Tehran]'#10'reject 2024-03-10T02:30:00+03:30[Asi' +
      'a/Tehran] 24 2024-03-10T00:00:00+03:30[Asia/Tehran]'#10'reject 2024-11-03T01:30:00+03:30[Asia/Tehran] 24 ' +
      '2024-11-03T00:00:00+03:30[Asia/Tehran]'#10'reject 2024-10-06T02:15:00+03:30[Asia/Tehran] 24 2024-10-06T00' +
      ':00:00+03:30[Asia/Tehran]'#10'reject 2011-12-30T12:00:00+03:30[Asia/Tehran] 24 2011-12-30T00:00:00+03:30[' +
      'Asia/Tehran]'#10'next 2012-04-29T03:00:00+01:00[Africa/Casablanca] 2012-07-20T02:00:00+00:00[Africa/Casab' +
      'lanca] 2012-08-20T03:00:00+01:00[Africa/Casablanca] 2012-09-30T02:00:00+00:00[Africa/Casablanca] 2013-04-' +
      '28T03:00:00+01:00[Africa/Casablanca] 2013-07-07T02:00:00+00:00[Africa/Casablanca]'#10'previous 2011-07-30' +
      'T23:00:00+00:00[Africa/Casablanca] 2011-04-03T01:00:00+01:00[Africa/Casablanca] 2010-08-07T23:00:00+00:00' +
      '[Africa/Casablanca] 2010-05-02T01:00:00+01:00[Africa/Casablanca] 2009-08-20T23:00:00+00:00[Africa/Casabla' +
      'nca] 2009-06-01T01:00:00+01:00[Africa/Casablanca]'#10'compatible 2024-03-10T02:30:00+01:00[Africa/Casabla' +
      'nca] 25 2024-03-10T00:00:00+01:00[Africa/Casablanca]'#10'compatible 2024-11-03T01:30:00+01:00[Africa/Casa' +
      'blanca] 24 2024-11-03T00:00:00+01:00[Africa/Casablanca]'#10'compatible 2024-10-06T02:15:00+01:00[Africa/C' +
      'asablanca] 24 2024-10-06T00:00:00+01:00[Africa/Casablanca]'#10'compatible 2011-12-30T12:00:00+00:00[Afric' +
      'a/Casablanca] 24 2011-12-30T00:00:00+00:00[Africa/Casablanca]'#10'earlier 2024-03-10T02:30:00+01:00[Afric' +
      'a/Casablanca] 25 2024-03-10T00:00:00+01:00[Africa/Casablanca]'#10'earlier 2024-11-03T01:30:00+01:00[Afric' +
      'a/Casablanca] 24 2024-11-03T00:00:00+01:00[Africa/Casablanca]'#10'earlier 2024-10-06T02:15:00+01:00[Afric' +
      'a/Casablanca] 24 2024-10-06T00:00:00+01:00[Africa/Casablanca]'#10'earlier 2011-12-30T12:00:00+00:00[Afric' +
      'a/Casablanca] 24 2011-12-30T00:00:00+00:00[Africa/Casablanca]'#10'later 2024-03-10T02:30:00+00:00[Africa/' +
      'Casablanca] 25 2024-03-10T00:00:00+01:00[Africa/Casablanca]'#10'later 2024-11-03T01:30:00+01:00[Africa/Ca' +
      'sablanca] 24 2024-11-03T00:00:00+01:00[Africa/Casablanca]'#10'later 2024-10-06T02:15:00+01:00[Africa/Casa' +
      'blanca] 24 2024-10-06T00:00:00+01:00[Africa/Casablanca]'#10'later 2011-12-30T12:00:00+00:00[Africa/Casabl' +
      'anca] 24 2011-12-30T00:00:00+00:00[Africa/Casablanca]'#10'reject 2024-03-10T02:30 RangeError'#10'reject 2' +
      '024-11-03T01:30:00+01:00[Africa/Casablanca] 24 2024-11-03T00:00:00+01:00[Africa/Casablanca]'#10'reject 20' +
      '24-10-06T02:15:00+01:00[Africa/Casablanca] 24 2024-10-06T00:00:00+01:00[Africa/Casablanca]'#10'reject 201' +
      '1-12-30T12:00:00+00:00[Africa/Casablanca] 24 2011-12-30T00:00:00+00:00[Africa/Casablanca]'#10'next null'#10 +
      'previous 1951-09-09T00:00:00+09:00[Asia/Tokyo] 1951-05-06T01:00:00+10:00[Asia/Tokyo] 1950-09-10T00:00:00+' +
      '09:00[Asia/Tokyo] 1950-05-07T01:00:00+10:00[Asia/Tokyo] 1949-09-11T00:00:00+09:00[Asia/Tokyo] 1949-04-03T' +
      '01:00:00+10:00[Asia/Tokyo]'#10'compatible 2024-03-10T02:30:00+09:00[Asia/Tokyo] 24 2024-03-10T00:00:00+09' +
      ':00[Asia/Tokyo]'#10'compatible 2024-11-03T01:30:00+09:00[Asia/Tokyo] 24 2024-11-03T00:00:00+09:00[Asia/To' +
      'kyo]'#10'compatible 2024-10-06T02:15:00+09:00[Asia/Tokyo] 24 2024-10-06T00:00:00+09:00[Asia/Tokyo]'#10'co' +
      'mpatible 2011-12-30T12:00:00+09:00[Asia/Tokyo] 24 2011-12-30T00:00:00+09:00[Asia/Tokyo]'#10'earlier 2024-' +
      '03-10T02:30:00+09:00[Asia/Tokyo] 24 2024-03-10T00:00:00+09:00[Asia/Tokyo]'#10'earlier 2024-11-03T01:30:00' +
      '+09:00[Asia/Tokyo] 24 2024-11-03T00:00:00+09:00[Asia/Tokyo]'#10'earlier 2024-10-06T02:15:00+09:00[Asia/To' +
      'kyo] 24 2024-10-06T00:00:00+09:00[Asia/Tokyo]'#10'earlier 2011-12-30T12:00:00+09:00[Asia/Tokyo] 24 2011-1' +
      '2-30T00:00:00+09:00[Asia/Tokyo]'#10'later 2024-03-10T02:30:00+09:00[Asia/Tokyo] 24 2024-03-10T00:00:00+09' +
      ':00[Asia/Tokyo]'#10'later 2024-11-03T01:30:00+09:00[Asia/Tokyo] 24 2024-11-03T00:00:00+09:00[Asia/Tokyo]'#10 +
      'later 2024-10-06T02:15:00+09:00[Asia/Tokyo] 24 2024-10-06T00:00:00+09:00[Asia/Tokyo]'#10'later 2011-12-30' +
      'T12:00:00+09:00[Asia/Tokyo] 24 2011-12-30T00:00:00+09:00[Asia/Tokyo]'#10'reject 2024-03-10T02:30:00+09:00' +
      '[Asia/Tokyo] 24 2024-03-10T00:00:00+09:00[Asia/Tokyo]'#10'reject 2024-11-03T01:30:00+09:00[Asia/Tokyo] 24' +
      ' 2024-11-03T00:00:00+09:00[Asia/Tokyo]'#10'reject 2024-10-06T02:15:00+09:00[Asia/Tokyo] 24 2024-10-06T00:' +
      '00:00+09:00[Asia/Tokyo]'#10'reject 2011-12-30T12:00:00+09:00[Asia/Tokyo] 24 2011-12-30T00:00:00+09:00[Asi' +
      'a/Tokyo]'#10'next 2011-12-31T00:00:00+14:00[Pacific/Apia] 2012-04-01T03:00:00+13:00[Pacific/Apia] 2012-09' +
      '-30T04:00:00+14:00[Pacific/Apia] 2013-04-07T03:00:00+13:00[Pacific/Apia] 2013-09-29T04:00:00+14:00[Pacifi' +
      'c/Apia] 2014-04-06T03:00:00+13:00[Pacific/Apia]'#10'previous 2011-09-24T04:00:00-10:00[Pacific/Apia] 2011' +
      '-04-02T03:00:00-11:00[Pacific/Apia] 2010-09-26T01:00:00-10:00[Pacific/Apia] 1950-01-01T00:30:00-11:00[Pac' +
      'ific/Apia] 1910-12-31T23:56:56-11:30[Pacific/Apia] 1892-07-04T00:00:00-11:27[Pacific/Apia]'#10'compatible' +
      ' 2024-03-10T02:30:00+13:00[Pacific/Apia] 24 2024-03-10T00:00:00+13:00[Pacific/Apia]'#10'compatible 2024-1' +
      '1-03T01:30:00+13:00[Pacific/Apia] 24 2024-11-03T00:00:00+13:00[Pacific/Apia]'#10'compatible 2024-10-06T02' +
      ':15:00+13:00[Pacific/Apia] 24 2024-10-06T00:00:00+13:00[Pacific/Apia]'#10'compatible 2011-12-31T12:00:00+' +
      '14:00[Pacific/Apia] 24 2011-12-31T00:00:00+14:00[Pacific/Apia]'#10'earlier 2024-03-10T02:30:00+13:00[Paci' +
      'fic/Apia] 24 2024-03-10T00:00:00+13:00[Pacific/Apia]'#10'earlier 2024-11-03T01:30:00+13:00[Pacific/Apia] ' +
      '24 2024-11-03T00:00:00+13:00[Pacific/Apia]'#10'earlier 2024-10-06T02:15:00+13:00[Pacific/Apia] 24 2024-10' +
      '-06T00:00:00+13:00[Pacific/Apia]'#10'earlier 2011-12-29T12:00:00-10:00[Pacific/Apia] 24 2011-12-29T00:00:' +
      '00-10:00[Pacific/Apia]'#10'later 2024-03-10T02:30:00+13:00[Pacific/Apia] 24 2024-03-10T00:00:00+13:00[Pac' +
      'ific/Apia]'#10'later 2024-11-03T01:30:00+13:00[Pacific/Apia] 24 2024-11-03T00:00:00+13:00[Pacific/Apia]'#10 +
      'later 2024-10-06T02:15:00+13:00[Pacific/Apia] 24 2024-10-06T00:00:00+13:00[Pacific/Apia]'#10'later 2011-1' +
      '2-31T12:00:00+14:00[Pacific/Apia] 24 2011-12-31T00:00:00+14:00[Pacific/Apia]'#10'reject 2024-03-10T02:30:' +
      '00+13:00[Pacific/Apia] 24 2024-03-10T00:00:00+13:00[Pacific/Apia]'#10'reject 2024-11-03T01:30:00+13:00[Pa' +
      'cific/Apia] 24 2024-11-03T00:00:00+13:00[Pacific/Apia]'#10'reject 2024-10-06T02:15:00+13:00[Pacific/Apia]' +
      ' 24 2024-10-06T00:00:00+13:00[Pacific/Apia]'#10'reject 2011-12-30T12:00 RangeError'#10'next 2012-03-11T03' +
      ':00:00-02:30[America/St_Johns] 2012-11-04T01:00:00-03:30[America/St_Johns] 2013-03-10T03:00:00-02:30[Amer' +
      'ica/St_Johns] 2013-11-03T01:00:00-03:30[America/St_Johns] 2014-03-09T03:00:00-02:30[America/St_Johns] 201' +
      '4-11-02T01:00:00-03:30[America/St_Johns]'#10'previous 2011-11-06T01:00:00-03:30[America/St_Johns] 2011-03' +
      '-13T01:01:00-02:30[America/St_Johns] 2010-11-06T23:01:00-03:30[America/St_Johns] 2010-03-14T01:01:00-02:3' +
      '0[America/St_Johns] 2009-10-31T23:01:00-03:30[America/St_Johns] 2009-03-08T01:01:00-02:30[America/St_John' +
      's]'#10'compatible 2024-03-10T03:30:00-02:30[America/St_Johns] 23 2024-03-10T00:00:00-03:30[America/St_Joh' +
      'ns]'#10'compatible 2024-11-03T01:30:00-02:30[America/St_Johns] 25 2024-11-03T00:00:00-02:30[America/St_Jo' +
      'hns]'#10'compatible 2024-10-06T02:15:00-02:30[America/St_Johns] 24 2024-10-06T00:00:00-02:30[America/St_J' +
      'ohns]'#10'compatible 2011-12-30T12:00:00-03:30[America/St_Johns] 24 2011-12-30T00:00:00-03:30[America/St_' +
      'Johns]'#10'earlier 2024-03-10T01:30:00-03:30[America/St_Johns] 23 2024-03-10T00:00:00-03:30[America/St_Jo' +
      'hns]'#10'earlier 2024-11-03T01:30:00-02:30[America/St_Johns] 25 2024-11-03T00:00:00-02:30[America/St_John' +
      's]'#10'earlier 2024-10-06T02:15:00-02:30[America/St_Johns] 24 2024-10-06T00:00:00-02:30[America/St_Johns]' +
      #10'earlier 2011-12-30T12:00:00-03:30[America/St_Johns] 24 2011-12-30T00:00:00-03:30[America/St_Johns]'#10 +
      'later 2024-03-10T03:30:00-02:30[America/St_Johns] 23 2024-03-10T00:00:00-03:30[America/St_Johns]'#10'late' +
      'r 2024-11-03T01:30:00-03:30[America/St_Johns] 25 2024-11-03T00:00:00-02:30[America/St_Johns]'#10'later 20' +
      '24-10-06T02:15:00-02:30[America/St_Johns] 24 2024-10-06T00:00:00-02:30[America/St_Johns]'#10'later 2011-1' +
      '2-30T12:00:00-03:30[America/St_Johns] 24 2011-12-30T00:00:00-03:30[America/St_Johns]'#10'reject 2024-03-1' +
      '0T02:30 RangeError'#10'reject 2024-11-03T01:30 RangeError'#10'reject 2024-10-06T02:15:00-02:30[America/St' +
      '_Johns] 24 2024-10-06T00:00:00-02:30[America/St_Johns]'#10'reject 2011-12-30T12:00:00-03:30[America/St_Jo' +
      'hns] 24 2011-12-30T00:00:00-03:30[America/St_Johns]'#10'24 2010-03-04T00:00:00+11:00[Antarctica/Casey] 20' +
      '10-03-04T00:00:00+11:00[Antarctica/Casey]'#10'24 2010-03-04T00:00:00+11:00[Antarctica/Casey] 2010-03-05T0' +
      '0:00:00+11:00[Antarctica/Casey]'#10'24 2010-03-04T00:00:00+11:00[Antarctica/Casey] 2010-03-05T00:00:00+11' +
      ':00[Antarctica/Casey]'#10'27 2010-03-05T00:00:00+11:00[Antarctica/Casey] 2010-03-05T00:00:00+11:00[Antarc' +
      'tica/Casey]'#10'27 2010-03-05T00:00:00+11:00[Antarctica/Casey] 2010-03-05T00:00:00+11:00[Antarctica/Casey' +
      ']'#10'27 2010-03-05T00:00:00+11:00[Antarctica/Casey] 2010-03-06T00:00:00+08:00[Antarctica/Casey]'#10'24 2' +
      '010-03-04T00:00:00+11:00[Antarctica/Casey] 2010-03-04T00:00:00+11:00[Antarctica/Casey]'#10'24 2010-03-04T' +
      '00:00:00+11:00[Antarctica/Casey] 2010-03-05T00:00:00+11:00[Antarctica/Casey]'#10'24 2010-03-04T00:00:00+1' +
      '1:00[Antarctica/Casey] 2010-03-05T00:00:00+11:00[Antarctica/Casey]'#10'27 2010-03-05T00:00:00+11:00[Antar' +
      'ctica/Casey] 2010-03-05T00:00:00+11:00[Antarctica/Casey]'#10'27 2010-03-05T00:00:00+11:00[Antarctica/Case' +
      'y] 2010-03-05T00:00:00+11:00[Antarctica/Casey]'#10'27 2010-03-05T00:00:00+11:00[Antarctica/Casey] 2010-03' +
      '-06T00:00:00+08:00[Antarctica/Casey]'#10'use 2024-07-01T07:00:00-04:00[America/New_York]'#10'use 2024-11-' +
      '03T01:30:00-05:00[America/New_York]'#10'use 2024-07-01T08:00:00-04:00[America/New_York]'#10'use 2024-07-0' +
      '1T12:00:00-04:00[America/New_York]'#10'ignore 2024-07-01T12:00:00-04:00[America/New_York]'#10'ignore 2024' +
      '-11-03T01:30:00-04:00[America/New_York]'#10'ignore 2024-07-01T08:00:00-04:00[America/New_York]'#10'ignore' +
      ' 2024-07-01T12:00:00-04:00[America/New_York]'#10'prefer 2024-07-01T12:00:00-04:00[America/New_York]'#10'p' +
      'refer 2024-11-03T01:30:00-05:00[America/New_York]'#10'prefer 2024-07-01T08:00:00-04:00[America/New_York]'#10 +
      'prefer 2024-07-01T12:00:00-04:00[America/New_York]'#10'reject 2024-07-01T12:00+01:00[America/New_York] Ra' +
      'ngeError: Temporal error: Offsets could not be determined without disambiguation'#10'reject 2024-11-03T01' +
      ':30:00-05:00[America/New_York]'#10'reject 2024-07-01T08:00:00-04:00[America/New_York]'#10'reject 2024-07-' +
      '01T12:00:00-04:00[America/New_York]'#10'America/New_York'#10),
    (Name: 'typed_arrays';
      Source: 'let n=0;'#10'function t(f){n++;try{let r=f();print(n,typeof r==''object''&&r&&r.join?r.constructor.name+''' +
      '[''+r.join()+'']'':String(r))}catch(e){print(n,''!!'',e,''|'',f.toString().slice(4))}}'#10'const TA=Objec' +
      't.getPrototypeOf(Uint8Array);'#10'const kinds=[Uint8Array,Int8Array,Uint16Array,Int16Array,Uint32Array,In' +
      't32Array,Uint8ClampedArray,Float32Array,Float64Array,Float16Array,BigInt64Array,BigUint64Array];'#10'// c' +
      'onstructors'#10'for(const K of kinds){'#10' const big=K.name.startsWith(''Big'');'#10' const v=big?[1n,-1' +
      'n,300n,2n**63n,2n**64n]:[1,-1,1.5,2.5,300,-300,70000,2**31,2**32+5,1e10,NaN,Infinity,-0,0.1,65519,65520,1' +
      'e-8];'#10' t(()=>new K(v)); t(()=>new K(3)); t(()=>new K(new Set(v))); t(()=>new K({length:2,0:v[0],1:v[1' +
      ']}));'#10' t(()=>K(1)); t(()=>new K(-1)); t(()=>new K(2**53)); t(()=>new K(Symbol())); t(()=>new K(''3'')' +
      '); t(()=>new K(null)); t(()=>new K(big?1n:''x''));'#10' t(()=>K.from(v)); t(()=>K.from(v,(x,i)=>big?x+Big' +
      'Int(i):x+i)); t(()=>K.of(...v)); t(()=>K.from({length:2}));'#10' t(()=>K.from(null)); t(()=>K.from([1],3)' +
      '); t(()=>K.from.call(3,[1]));t(()=>K.from({[Symbol.iterator]:3}));t(()=>new K({[Symbol.iterator]:3}));'#10 +
      ' t(()=>new K(new ArrayBuffer(16),1)); t(()=>new K(new ArrayBuffer(16),8)); t(()=>new K(new ArrayBuffer(16' +
      '),8,1)); t(()=>new K(new ArrayBuffer(16),8,100));t(()=>new K(new ArrayBuffer(16),24));t(()=>new K(new Arr' +
      'ayBuffer(16),-8));'#10' t(()=>new K(new ArrayBuffer(13)));t(()=>new K(new ArrayBuffer(13,{maxByteLength:3' +
      '2})));t(()=>new K(new ArrayBuffer(16),0,-1));'#10' for(const L of kinds) t(()=>new K(new L(big==L.name.st' +
      'artsWith(''Big'')?v:0).slice(0,4)));'#10' for(const L of [Uint8Array,Float32Array,BigInt64Array]) t(()=>{' +
      'let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a});'#10' const a=new K(v);'#10' t' +
      '(()=>a.sort()); t(()=>a.toSorted((x,y)=>x<y?1:x>y?-1:0)); t(()=>a.toReversed()); t(()=>a.reverse()); t(()' +
      '=>a.at(-1)); t(()=>a.at(100)); t(()=>a.with(0,big?9n:9)); t(()=>a.with(100,big?1n:1)); t(()=>a.with(0,big' +
      '?1:1n));'#10' t(()=>a.slice(1,3)); t(()=>a.slice(-2)); t(()=>a.subarray(1,3)); t(()=>a.subarray(1,3).byte' +
      'Offset);'#10' t(()=>a.indexOf(v[1])); t(()=>a.lastIndexOf(v[1])); t(()=>a.includes(NaN)); t(()=>a.include' +
      's(undefined)); t(()=>a.indexOf(NaN)); t(()=>a.includes(-0)); t(()=>a.lastIndexOf(v[0],-3));t(()=>a.lastIn' +
      'dexOf(v[0],-300));t(()=>a.indexOf(v[0],-3));'#10' t(()=>a.fill(v[1],1,-1)); t(()=>a.copyWithin(0,3)); t((' +
      ')=>a.copyWithin(2,0,3)); t(()=>a.join(''-'')); t(()=>a.toString()); t(()=>a.toLocaleString());'#10' t(()=' +
      '>a.map(x=>big?x*2n:x*2)); t(()=>a.map(x=>big?1:1n)); t(()=>a.filter((x,i)=>i%2)); t(()=>a.every(x=>x!=77)' +
      '); t(()=>a.some(x=>x==1)); t(()=>a.find(x=>x>1)); t(()=>a.findIndex(x=>x>1)); t(()=>a.findLast(x=>x>1)); ' +
      't(()=>a.findLastIndex(x=>x>1)); t(()=>a.reduce((x,y)=>x+y)); t(()=>a.reduceRight((x,y)=>x+'',''+y)); t(()' +
      '=>new K(0).reduce(x=>x)); t(()=>new K(0).reduceRight(x=>x));'#10' t(()=>[...a.entries()].join('';'')); t(' +
      '()=>[...a.keys()]); t(()=>[...a]); t(()=>a[Symbol.toStringTag]); t(()=>Object.prototype.toString.call(a))' +
      '; t(()=>JSON.stringify(a)); t(()=>[a.length,a.byteLength,a.byteOffset,a.BYTES_PER_ELEMENT]);'#10' t(()=>a' +
      '.map(3)); t(()=>a.forEach()); t(()=>a.find({})); t(()=>a.reduce(''x'')); t(()=>a.sort(3)); t(()=>a.toSort' +
      'ed(null)); t(()=>a.set([1n,2],1)); t(()=>a.set([],-1)); t(()=>a.set([1],100)); t(()=>a.set(null)); t(()=>' +
      'a.set(3)); t(()=>a.set([],Infinity));'#10' t(()=>{class S extends K{};let s=new S(4);return [s.slice(1).c' +
      'onstructor.name,s.map(x=>x).constructor.name,s.filter(x=>1).constructor.name,s.subarray(1).constructor.na' +
      'me,s.toSorted().constructor.name,s.with(0,v[0]).constructor.name]});'#10' t(()=>{class S extends K{static' +
      ' get [Symbol.species](){return Uint8Array}};let s=new S(4);return s.slice(1).constructor.name});'#10' t((' +
      ')=>{class S extends K{constructor(){super(1)}};let s=new S();return s.map(x=>x).constructor.name});'#10' ' +
      't(()=>{class S extends K{constructor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.na' +
      'me});'#10'}'#10'// receivers'#10'for(const k of Reflect.ownKeys(TA.prototype)){const d=Object.getOwnPrope' +
      'rtyDescriptor(TA.prototype,k);const f=d.get||d.value;if(k==''toString''||k==''constructor'')continue;t(()' +
      '=>f.call([],()=>1));t(()=>f.call(undefined));t(()=>f.call(new DataView(new ArrayBuffer(1))));}'#10't(()=>' +
      'TA()); t(()=>new TA()); t(()=>TA.from([1])); t(()=>TA.of(1)); t(()=>TA.of.call(Array,1)); t(()=>TA.from.c' +
      'all(Object,[1]));t(()=>TA.of.call(function(){return new Uint8Array(1)},1,2));'#10'// detached'#10'const d' +
      '=new Uint8Array(8); d.buffer.transfer();'#10'for(const k of Reflect.ownKeys(TA.prototype)){const D=Object' +
      '.getOwnPropertyDescriptor(TA.prototype,k);const f=D.get||D.value;if(k==''constructor'')continue;t(()=>f.c' +
      'all(d,()=>1));}'#10't(()=>d[0]); t(()=>d[0]=1); t(()=>Object.keys(d)); t(()=>new Uint8Array(d)); t(()=>ne' +
      'w Uint8Array(d.buffer)); t(()=>new Uint8Array(2).set(d)); t(()=>[...d]);t(()=>0 in d);'#10'// while runni' +
      'ng'#10't(()=>{let a=new Uint8Array(4);return a.map((x,i)=>{if(i==1)a.buffer.transfer();return i})});'#10't' +
      '(()=>{let a=new Uint8Array(4);let r=[];a.forEach((x,i)=>{if(i==1)a.buffer.transfer();r.push(x)});return r' +
      '});'#10't(()=>{let a=new Uint8Array(4);return a.fill({valueOf(){a.buffer.transfer();return 1}})});'#10't(' +
      '()=>{let a=new Uint8Array(4);return a.copyWithin(1,{valueOf(){a.buffer.transfer();return 0}})});'#10't(()' +
      '=>{let a=new Uint8Array(4);return a.includes(undefined,{valueOf(){a.buffer.transfer();return 0}})});'#10't' +
      '(()=>{let a=new Uint8Array(4);return a.indexOf(undefined,{valueOf(){a.buffer.transfer();return 0}})});'#10 +
      't(()=>{let a=new Uint8Array(4);return a.lastIndexOf(0,{valueOf(){a.buffer.transfer();return 0}})});'#10't' +
      '(()=>{let a=new Uint8Array(4);return a.join({toString(){a.buffer.transfer();return ''-''}})});'#10't(()=>' +
      '{let a=new Uint8Array(4);return a.slice({valueOf(){a.buffer.transfer();return 0}})});'#10't(()=>{let a=ne' +
      'w Uint8Array(4);return a.subarray({valueOf(){a.buffer.transfer();return 0}})});'#10't(()=>{let a=new Uint' +
      '8Array(4);return a.sort((x,y)=>{if(a.length)a.buffer.transfer();return 0})});'#10't(()=>{let a=new Uint8A' +
      'rray(4);return a.with(0,{valueOf(){a.buffer.transfer();return 0}})});'#10't(()=>{let a=new Uint8Array(4);' +
      'return a.set({get length(){a.buffer.transfer();return 2}})});'#10't(()=>{let a=new Uint8Array(4);return a' +
      '.at({valueOf(){a.buffer.transfer();return 0}})});'#10'// resizable'#10'{const b=new ArrayBuffer(8,{maxByt' +
      'eLength:16});const all=new Uint8Array(b),tail=new Uint8Array(b,4),fix=new Uint8Array(b,2,4),w=new Uint16A' +
      'rray(b);'#10' for(let i=0;i<8;i++)all[i]=i+1;'#10' const show=()=>[b.byteLength,b.maxByteLength,b.resizab' +
      'le,''|'',...all,''|'',...(tail.length?tail:[''-'']),''|'',fix.length,fix.byteOffset,fix.byteLength,fix[0]' +
      ',''|'',w.length,w.byteLength];'#10' t(show);b.resize(16);t(show);b.resize(5);t(show);b.resize(3);t(()=>[a' +
      'll.length,tail.length,tail.byteOffset,fix.length,fix.byteLength,fix[0],w.length]);t(()=>[...tail]);t(()=>' +
      'tail.fill(1));t(()=>fix.at(0));t(()=>fix.copyWithin(0,1));'#10' b.resize(9);t(show);t(()=>b.resize(17));t' +
      '(()=>b.resize(-1));t(()=>b.resize());t(show);b.resize(8);'#10' t(()=>all.subarray(2).length);t(()=>all.ma' +
      'p((x,i)=>{if(i==2)b.resize(4);return x}));b.resize(8);'#10' t(()=>all.fill(7,{valueOf(){b.resize(4);retur' +
      'n 1}}));t(()=>all.copyWithin(0,{valueOf(){b.resize(2);return 1}}));b.resize(8);'#10' t(()=>fix.fill(7,{va' +
      'lueOf(){b.resize(4);return 1}}));b.resize(8);t(()=>all.with(6,{valueOf(){b.resize(7);return 1}}));t(()=>a' +
      'll.with(6,{valueOf(){b.resize(6);return 1}}));'#10' t(()=>{''use strict'';Object.freeze(all)});t(()=>Obje' +
      'ct.seal(new Uint8Array(3)));t(()=>Object.isFrozen(new Uint8Array(0)));'#10'}'#10'function go(f){ try{ pri' +
      'nt(f()) }catch(e){print(e)} }'#10'function mk(det){ const ab=new ArrayBuffer(2); const ta1=new Int8Array(' +
      'ab,0,2); const rab=new ArrayBuffer(2,{maxByteLength:2}); const ta2=new Int8Array(rab,0,2); function ctor(' +
      '){return ta2} ctor[Symbol.species]=ctor; ta1.constructor=ctor; return [ta1,rab,ta2] }'#10'go(()=>{ var [a' +
      ',r,t]=mk(); return a.map(_=>{r.resize(0);return 5})===t });'#10'go(()=>{ var [a,r,t]=mk(); return a.map(_' +
      '=>{r.transfer();return 5})===t });'#10'go(()=>{ var [a,r,t]=mk(); return a.map(_=>{r.resize(1);return 5})' +
      '===t });'#10'go(()=>{ var [a,r,t]=mk(); return a.map((_,i)=>{if(i==1) r.resize(0);return 5})===t });'#10'g' +
      'o(()=>{ const rab=new ArrayBuffer(1,{maxByteLength:2}); const ta=new Int8Array(rab,0,1); function ctor(){' +
      'return ta} ctor[Symbol.species]=ctor; ta.constructor=ctor; return ta.map(_=>rab.resize(0)) });'#10'go(()=' +
      '>{ const rab=new ArrayBuffer(1,{maxByteLength:2}); const ta=new Int8Array(rab,0,1); return ta.map(_=>rab.' +
      'resize(0)) });'#10'go(()=>{ const rab=new ArrayBuffer(1,{maxByteLength:2}); const ta=new Int8Array(rab,0,' +
      '1); return ta.map(_=>rab.transfer()) });'#10;
      Printed: '1 Uint8Array[1,255,1,2,44,212,112,0,5,0,0,0,0,0,239,240,0]'#10'2 Uint8Array[0,0,0]'#10'3 Uint8Array[1,255' +
      ',1,2,44,212,112,0,5,0,0,0,0,0,239,240,0]'#10'4 Uint8Array[1,255]'#10'5 !! TypeError: Constructor Uint8Arr' +
      'ay requires ''new'' | K(1)'#10'6 !! RangeError: Invalid typed array length: -1 | new K(-1)'#10'7 !! Range' +
      'Error: Invalid typed array length: 9007199254740992 | new K(2**53)'#10'8 !! TypeError: Cannot convert a S' +
      'ymbol value to a number | new K(Symbol())'#10'9 Uint8Array[0,0,0]'#10'10 Uint8Array[]'#10'11 Uint8Array[]' +
      #10'12 Uint8Array[1,255,1,2,44,212,112,0,5,0,0,0,0,0,239,240,0]'#10'13 Uint8Array[1,0,3,5,48,217,118,7,13,' +
      '9,0,0,12,13,253,255,16]'#10'14 Uint8Array[1,255,1,2,44,212,112,0,5,0,0,0,0,0,239,240,0]'#10'15 Uint8Array' +
      '[0,0]'#10'16 !! TypeError: object null is not iterable (cannot read property Symbol(Symbol.iterator)) | K' +
      '.from(null)'#10'17 !! TypeError: number 3 is not a function | K.from([1],3)'#10'18 !! TypeError: 3 is not' +
      ' a constructor | K.from.call(3,[1])'#10'19 !! TypeError: %TypedArray%.from requires that the property of ' +
      'the first argument, items[Symbol.iterator], when exists, be a function | K.from({[Symbol.iterator]:3})'#10 +
      '20 !! TypeError: TypedArray''s constructor requires that the property of the first argument, items[Symbol' +
      '.iterator], when exists, be a function | new K({[Symbol.iterator]:3})'#10'21 Uint8Array[0,0,0,0,0,0,0,0,0' +
      ',0,0,0,0,0,0]'#10'22 Uint8Array[0,0,0,0,0,0,0,0]'#10'23 Uint8Array[0]'#10'24 !! RangeError: Invalid typed' +
      ' array length: 100 | new K(new ArrayBuffer(16),8,100)'#10'25 !! RangeError: Start offset 24 is outside th' +
      'e bounds of the buffer | new K(new ArrayBuffer(16),24)'#10'26 !! RangeError: Start offset -8 is outside t' +
      'he bounds of the buffer | new K(new ArrayBuffer(16),-8)'#10'27 Uint8Array[0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'2' +
      '8 Uint8Array[0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'29 !! RangeError: Invalid typed array length: -1 | new K(new ' +
      'ArrayBuffer(16),0,-1)'#10'30 Uint8Array[1,255,1,2]'#10'31 Uint8Array[1,255,1,2]'#10'32 Uint8Array[1,255,1' +
      ',2]'#10'33 Uint8Array[1,255,1,2]'#10'34 Uint8Array[1,255,1,2]'#10'35 Uint8Array[1,255,1,2]'#10'36 Uint8Ar' +
      'ray[1,0,2,2]'#10'37 Uint8Array[1,255,1,2]'#10'38 Uint8Array[1,255,1,2]'#10'39 Uint8Array[1,255,1,2]'#10'4' +
      '0 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.sta' +
      'rtsWith(''Big'')?v:0).slice(0,4))'#10'41 !! TypeError: Cannot mix BigInt and other types, use explicit co' +
      'nversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'42 Uint8Array[0,0,0,1,2,0,0,' +
      '0]'#10'43 Uint8Array[0,0,0,1,2,0,0,0]'#10'44 !! TypeError: Cannot mix BigInt and other types, use explici' +
      't conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a}'#10'45 Uint8Ar' +
      'ray[0,0,0,0,0,0,0,1,1,2,5,44,112,212,239,240,255]'#10'46 Uint8Array[255,240,239,212,112,44,5,2,1,1,0,0,0,' +
      '0,0,0,0]'#10'47 Uint8Array[255,240,239,212,112,44,5,2,1,1,0,0,0,0,0,0,0]'#10'48 Uint8Array[255,240,239,21' +
      '2,112,44,5,2,1,1,0,0,0,0,0,0,0]'#10'49 0'#10'50 undefined'#10'51 Uint8Array[9,240,239,212,112,44,5,2,1,1,' +
      '0,0,0,0,0,0,0]'#10'52 !! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'53 !! TypeError' +
      ': Cannot convert a BigInt value to a number | a.with(0,big?1:1n)'#10'54 Uint8Array[240,239]'#10'55 Uint8A' +
      'rray[0,0]'#10'56 Uint8Array[240,239]'#10'57 1'#10'58 -1'#10'59 -1'#10'60 false'#10'61 false'#10'62 -1'#10 +
      '63 true'#10'64 9'#10'65 -1'#10'66 -1'#10'67 Uint8Array[255,255,255,255,255,255,255,255,255,255,255,255,25' +
      '5,255,255,255,0]'#10'68 Uint8Array[255,255,255,255,255,255,255,255,255,255,255,255,255,0,255,255,0]'#10'6' +
      '9 Uint8Array[255,255,255,255,255,255,255,255,255,255,255,255,255,0,255,255,0]'#10'70 255-255-255-255-255-' +
      '255-255-255-255-255-255-255-255-0-255-255-0'#10'71 255,255,255,255,255,255,255,255,255,255,255,255,255,0,' +
      '255,255,0'#10'72 255,255,255,255,255,255,255,255,255,255,255,255,255,0,255,255,0'#10'73 Uint8Array[254,25' +
      '4,254,254,254,254,254,254,254,254,254,254,254,0,254,254,0]'#10'74 !! TypeError: Cannot convert a BigInt v' +
      'alue to a number | a.map(x=>big?1:1n)'#10'75 Uint8Array[255,255,255,255,255,255,0,255]'#10'76 true'#10'77' +
      ' false'#10'78 255'#10'79 0'#10'80 255'#10'81 15'#10'82 3825'#10'83 0,255,255,0,255,255,255,255,255,255,25' +
      '5,255,255,255,255,255,255'#10'84 !! TypeError: Reduce of empty array with no initial value | new K(0).red' +
      'uce(x=>x)'#10'85 !! TypeError: Reduce of empty array with no initial value | new K(0).reduceRight(x=>x)'#10 +
      '86 0,255;1,255;2,255;3,255;4,255;5,255;6,255;7,255;8,255;9,255;10,255;11,255;12,255;13,0;14,255;15,255;16' +
      ',0'#10'87 Array[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]'#10'88 Array[255,255,255,255,255,255,255,255,25' +
      '5,255,255,255,255,0,255,255,0]'#10'89 Uint8Array'#10'90 [object Uint8Array]'#10'91 {"0":255,"1":255,"2":2' +
      '55,"3":255,"4":255,"5":255,"6":255,"7":255,"8":255,"9":255,"10":255,"11":255,"12":255,"13":0,"14":255,"15' +
      '":255,"16":0}'#10'92 Array[17,17,0,1]'#10'93 !! TypeError: 3 is not a function | a.map(3)'#10'94 !! TypeE' +
      'rror: undefined is not a function | a.forEach()'#10'95 !! TypeError: object is not a function | a.find({}' +
      ')'#10'96 !! TypeError: string "x" is not a function | a.reduce(''x'')'#10'97 !! TypeError: The comparison' +
      ' function must be either a function or undefined: 3 | a.sort(3)'#10'98 !! TypeError: The comparison funct' +
      'ion must be either a function or undefined: null | a.toSorted(null)'#10'99 !! TypeError: Cannot convert a' +
      ' BigInt value to a number | a.set([1n,2],1)'#10'100 !! RangeError: offset is out of bounds | a.set([],-1)' +
      #10'101 !! RangeError: offset is out of bounds | a.set([1],100)'#10'102 !! TypeError: Cannot convert undef' +
      'ined or null to object | a.set(null)'#10'103 undefined'#10'104 !! RangeError: offset is out of bounds | a' +
      '.set([],Infinity)'#10'105 Array[S,S,S,S,Uint8Array,Uint8Array]'#10'106 Uint8Array'#10'107 S'#10'108 !! Ty' +
      'peError: Derived TypedArray constructor created an array which was too small | {class S extends K{constru' +
      'ctor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'109 Int8Array[1,-1,1,2,4' +
      '4,-44,112,0,5,0,0,0,0,0,-17,-16,0]'#10'110 Int8Array[0,0,0]'#10'111 Int8Array[1,-1,1,2,44,-44,112,0,5,0,0' +
      ',0,0,0,-17,-16,0]'#10'112 Int8Array[1,-1]'#10'113 !! TypeError: Constructor Int8Array requires ''new'' | ' +
      'K(1)'#10'114 !! RangeError: Invalid typed array length: -1 | new K(-1)'#10'115 !! RangeError: Invalid typ' +
      'ed array length: 9007199254740992 | new K(2**53)'#10'116 !! TypeError: Cannot convert a Symbol value to a' +
      ' number | new K(Symbol())'#10'117 Int8Array[0,0,0]'#10'118 Int8Array[]'#10'119 Int8Array[]'#10'120 Int8Ar' +
      'ray[1,-1,1,2,44,-44,112,0,5,0,0,0,0,0,-17,-16,0]'#10'121 Int8Array[1,0,3,5,48,-39,118,7,13,9,0,0,12,13,-3' +
      ',-1,16]'#10'122 Int8Array[1,-1,1,2,44,-44,112,0,5,0,0,0,0,0,-17,-16,0]'#10'123 Int8Array[0,0]'#10'124 !! ' +
      'TypeError: object null is not iterable (cannot read property Symbol(Symbol.iterator)) | K.from(null)'#10'1' +
      '25 !! TypeError: number 3 is not a function | K.from([1],3)'#10'126 !! TypeError: 3 is not a constructor ' +
      '| K.from.call(3,[1])'#10'127 !! TypeError: %TypedArray%.from requires that the property of the first argu' +
      'ment, items[Symbol.iterator], when exists, be a function | K.from({[Symbol.iterator]:3})'#10'128 !! TypeE' +
      'rror: TypedArray''s constructor requires that the property of the first argument, items[Symbol.iterator],' +
      ' when exists, be a function | new K({[Symbol.iterator]:3})'#10'129 Int8Array[0,0,0,0,0,0,0,0,0,0,0,0,0,0,' +
      '0]'#10'130 Int8Array[0,0,0,0,0,0,0,0]'#10'131 Int8Array[0]'#10'132 !! RangeError: Invalid typed array len' +
      'gth: 100 | new K(new ArrayBuffer(16),8,100)'#10'133 !! RangeError: Start offset 24 is outside the bounds ' +
      'of the buffer | new K(new ArrayBuffer(16),24)'#10'134 !! RangeError: Start offset -8 is outside the bound' +
      's of the buffer | new K(new ArrayBuffer(16),-8)'#10'135 Int8Array[0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'136 Int8' +
      'Array[0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'137 !! RangeError: Invalid typed array length: -1 | new K(new ArrayB' +
      'uffer(16),0,-1)'#10'138 Int8Array[1,-1,1,2]'#10'139 Int8Array[1,-1,1,2]'#10'140 Int8Array[1,-1,1,2]'#10'1' +
      '41 Int8Array[1,-1,1,2]'#10'142 Int8Array[1,-1,1,2]'#10'143 Int8Array[1,-1,1,2]'#10'144 Int8Array[1,0,2,2]' +
      #10'145 Int8Array[1,-1,1,2]'#10'146 Int8Array[1,-1,1,2]'#10'147 Int8Array[1,-1,1,2]'#10'148 !! TypeError: ' +
      'Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')' +
      '?v:0).slice(0,4))'#10'149 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new' +
      ' K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'150 Int8Array[0,0,0,1,2,0,0,0]'#10'151 Int8' +
      'Array[0,0,0,1,2,0,0,0]'#10'152 !! TypeError: Cannot mix BigInt and other types, use explicit conversions ' +
      '| {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a}'#10'153 Int8Array[-44,-17,-1' +
      '6,-1,0,0,0,0,0,0,0,1,1,2,5,44,112]'#10'154 Int8Array[112,44,5,2,1,1,0,0,0,0,0,0,0,-1,-16,-17,-44]'#10'155' +
      ' Int8Array[112,44,5,2,1,1,0,0,0,0,0,0,0,-1,-16,-17,-44]'#10'156 Int8Array[112,44,5,2,1,1,0,0,0,0,0,0,0,-1' +
      ',-16,-17,-44]'#10'157 -44'#10'158 undefined'#10'159 Int8Array[9,44,5,2,1,1,0,0,0,0,0,0,0,-1,-16,-17,-44]'#10 +
      '160 !! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'161 !! TypeError: Cannot convert ' +
      'a BigInt value to a number | a.with(0,big?1:1n)'#10'162 Int8Array[44,5]'#10'163 Int8Array[-17,-44]'#10'16' +
      '4 Int8Array[44,5]'#10'165 1'#10'166 13'#10'167 13'#10'168 false'#10'169 false'#10'170 -1'#10'171 true'#10 +
      '172 5'#10'173 -1'#10'174 -1'#10'175 Int8Array[112,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-44]'#10'1' +
      '76 Int8Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-44,-1,-1,-44]'#10'177 Int8Array[-1,-1,-1,-1,-1,-1,-1' +
      ',-1,-1,-1,-1,-1,-1,-44,-1,-1,-44]'#10'178 -1--1--1--1--1--1--1--1--1--1--1--1--1--44--1--1--44'#10'179 -1' +
      ',-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-44,-1,-1,-44'#10'180 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-44,-1,' +
      '-1,-44'#10'181 Int8Array[-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-88,-2,-2,-88]'#10'182 !! TypeError: Cann' +
      'ot convert a BigInt value to a number | a.map(x=>big?1:1n)'#10'183 Int8Array[-1,-1,-1,-1,-1,-1,-44,-1]'#10 +
      '184 true'#10'185 false'#10'186 undefined'#10'187 -1'#10'188 undefined'#10'189 -1'#10'190 -103'#10'191 -44' +
      ',-1,-1,-44,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1'#10'192 !! TypeError: Reduce of empty array with no ini' +
      'tial value | new K(0).reduce(x=>x)'#10'193 !! TypeError: Reduce of empty array with no initial value | ne' +
      'w K(0).reduceRight(x=>x)'#10'194 0,-1;1,-1;2,-1;3,-1;4,-1;5,-1;6,-1;7,-1;8,-1;9,-1;10,-1;11,-1;12,-1;13,-' +
      '44;14,-1;15,-1;16,-44'#10'195 Array[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]'#10'196 Array[-1,-1,-1,-1,-' +
      '1,-1,-1,-1,-1,-1,-1,-1,-1,-44,-1,-1,-44]'#10'197 Int8Array'#10'198 [object Int8Array]'#10'199 {"0":-1,"1"' +
      ':-1,"2":-1,"3":-1,"4":-1,"5":-1,"6":-1,"7":-1,"8":-1,"9":-1,"10":-1,"11":-1,"12":-1,"13":-44,"14":-1,"15"' +
      ':-1,"16":-44}'#10'200 Array[17,17,0,1]'#10'201 !! TypeError: 3 is not a function | a.map(3)'#10'202 !! Ty' +
      'peError: undefined is not a function | a.forEach()'#10'203 !! TypeError: object is not a function | a.fin' +
      'd({})'#10'204 !! TypeError: string "x" is not a function | a.reduce(''x'')'#10'205 !! TypeError: The comp' +
      'arison function must be either a function or undefined: 3 | a.sort(3)'#10'206 !! TypeError: The compariso' +
      'n function must be either a function or undefined: null | a.toSorted(null)'#10'207 !! TypeError: Cannot c' +
      'onvert a BigInt value to a number | a.set([1n,2],1)'#10'208 !! RangeError: offset is out of bounds | a.se' +
      't([],-1)'#10'209 !! RangeError: offset is out of bounds | a.set([1],100)'#10'210 !! TypeError: Cannot con' +
      'vert undefined or null to object | a.set(null)'#10'211 undefined'#10'212 !! RangeError: offset is out of ' +
      'bounds | a.set([],Infinity)'#10'213 Array[S,S,S,S,Int8Array,Int8Array]'#10'214 Uint8Array'#10'215 S'#10'2' +
      '16 !! TypeError: Derived TypedArray constructor created an array which was too small | {class S extends K' +
      '{constructor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'217 Uint16Array[' +
      '1,65535,1,2,300,65236,4464,0,5,58368,0,0,0,0,65519,65520,0]'#10'218 Uint16Array[0,0,0]'#10'219 Uint16Arra' +
      'y[1,65535,1,2,300,65236,4464,0,5,58368,0,0,0,0,65519,65520,0]'#10'220 Uint16Array[1,65535]'#10'221 !! Typ' +
      'eError: Constructor Uint16Array requires ''new'' | K(1)'#10'222 !! RangeError: Invalid typed array length' +
      ': -1 | new K(-1)'#10'223 !! RangeError: Invalid typed array length: 9007199254740992 | new K(2**53)'#10'2' +
      '24 !! TypeError: Cannot convert a Symbol value to a number | new K(Symbol())'#10'225 Uint16Array[0,0,0]'#10 +
      '226 Uint16Array[]'#10'227 Uint16Array[]'#10'228 Uint16Array[1,65535,1,2,300,65236,4464,0,5,58368,0,0,0,0,' +
      '65519,65520,0]'#10'229 Uint16Array[1,0,3,5,304,65241,4470,7,13,58377,0,0,12,13,65533,65535,16]'#10'230 Ui' +
      'nt16Array[1,65535,1,2,300,65236,4464,0,5,58368,0,0,0,0,65519,65520,0]'#10'231 Uint16Array[0,0]'#10'232 !!' +
      ' TypeError: object null is not iterable (cannot read property Symbol(Symbol.iterator)) | K.from(null)'#10 +
      '233 !! TypeError: number 3 is not a function | K.from([1],3)'#10'234 !! TypeError: 3 is not a constructor' +
      ' | K.from.call(3,[1])'#10'235 !! TypeError: %TypedArray%.from requires that the property of the first arg' +
      'ument, items[Symbol.iterator], when exists, be a function | K.from({[Symbol.iterator]:3})'#10'236 !! Type' +
      'Error: TypedArray''s constructor requires that the property of the first argument, items[Symbol.iterator]' +
      ', when exists, be a function | new K({[Symbol.iterator]:3})'#10'237 !! RangeError: start offset of Uint16' +
      'Array should be a multiple of 2 | new K(new ArrayBuffer(16),1)'#10'238 Uint16Array[0,0,0,0]'#10'239 Uint1' +
      '6Array[0]'#10'240 !! RangeError: Invalid typed array length: 100 | new K(new ArrayBuffer(16),8,100)'#10'2' +
      '41 !! RangeError: Start offset 24 is outside the bounds of the buffer | new K(new ArrayBuffer(16),24)'#10 +
      '242 !! RangeError: Start offset -8 is outside the bounds of the buffer | new K(new ArrayBuffer(16),-8)'#10 +
      '243 !! RangeError: byte length of Uint16Array should be a multiple of 2 | new K(new ArrayBuffer(13))'#10'2' +
      '44 Uint16Array[0,0,0,0,0,0]'#10'245 !! RangeError: Invalid typed array length: -1 | new K(new ArrayBuffer' +
      '(16),0,-1)'#10'246 Uint16Array[1,255,1,2]'#10'247 Uint16Array[1,65535,1,2]'#10'248 Uint16Array[1,65535,1,' +
      '2]'#10'249 Uint16Array[1,65535,1,2]'#10'250 Uint16Array[1,65535,1,2]'#10'251 Uint16Array[1,65535,1,2]'#10 +
      '252 Uint16Array[1,0,2,2]'#10'253 Uint16Array[1,65535,1,2]'#10'254 Uint16Array[1,65535,1,2]'#10'255 Uint16' +
      'Array[1,65535,1,2]'#10'256 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | ne' +
      'w K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'257 !! TypeError: Cannot mix BigInt and ot' +
      'her types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'25' +
      '8 Uint16Array[0,0,0,1,2,0,0,0]'#10'259 Uint16Array[0,0,0,1,2,0,0,0]'#10'260 !! TypeError: Cannot mix BigI' +
      'nt and other types, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.' +
      '5]),3);return a}'#10'261 Uint16Array[0,0,0,0,0,0,1,1,2,5,300,4464,58368,65236,65519,65520,65535]'#10'262 ' +
      'Uint16Array[65535,65520,65519,65236,58368,4464,300,5,2,1,1,0,0,0,0,0,0]'#10'263 Uint16Array[65535,65520,6' +
      '5519,65236,58368,4464,300,5,2,1,1,0,0,0,0,0,0]'#10'264 Uint16Array[65535,65520,65519,65236,58368,4464,300' +
      ',5,2,1,1,0,0,0,0,0,0]'#10'265 0'#10'266 undefined'#10'267 Uint16Array[9,65520,65519,65236,58368,4464,300,' +
      '5,2,1,1,0,0,0,0,0,0]'#10'268 !! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'269 !! T' +
      'ypeError: Cannot convert a BigInt value to a number | a.with(0,big?1:1n)'#10'270 Uint16Array[65520,65519]' +
      #10'271 Uint16Array[0,0]'#10'272 Uint16Array[65520,65519]'#10'273 2'#10'274 -1'#10'275 -1'#10'276 false'#10 +
      '277 false'#10'278 -1'#10'279 true'#10'280 10'#10'281 -1'#10'282 -1'#10'283 Uint16Array[65535,65535,65535,' +
      '65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,0]'#10'284 Uint16Array[6553' +
      '5,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,0,65535,65535,0]'#10'285 Uint16' +
      'Array[65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,0,65535,65535,0]'#10'2' +
      '86 65535-65535-65535-65535-65535-65535-65535-65535-65535-65535-65535-65535-65535-0-65535-65535-0'#10'287 ' +
      '65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,0,65535,65535,0'#10'288 65,' +
      '535,65,535,65,535,65,535,65,535,65,535,65,535,65,535,65,535,65,535,65,535,65,535,65,535,0,65,535,65,535,0' +
      #10'289 Uint16Array[65534,65534,65534,65534,65534,65534,65534,65534,65534,65534,65534,65534,65534,0,65534,' +
      '65534,0]'#10'290 !! TypeError: Cannot convert a BigInt value to a number | a.map(x=>big?1:1n)'#10'291 Uin' +
      't16Array[65535,65535,65535,65535,65535,65535,0,65535]'#10'292 true'#10'293 false'#10'294 65535'#10'295 0'#10 +
      '296 65535'#10'297 15'#10'298 983025'#10'299 0,65535,65535,0,65535,65535,65535,65535,65535,65535,65535,655' +
      '35,65535,65535,65535,65535,65535'#10'300 !! TypeError: Reduce of empty array with no initial value | new ' +
      'K(0).reduce(x=>x)'#10'301 !! TypeError: Reduce of empty array with no initial value | new K(0).reduceRigh' +
      't(x=>x)'#10'302 0,65535;1,65535;2,65535;3,65535;4,65535;5,65535;6,65535;7,65535;8,65535;9,65535;10,65535;' +
      '11,65535;12,65535;13,0;14,65535;15,65535;16,0'#10'303 Array[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]'#10 +
      '304 Array[65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,65535,0,65535,65535,0]'#10 +
      '305 Uint16Array'#10'306 [object Uint16Array]'#10'307 {"0":65535,"1":65535,"2":65535,"3":65535,"4":65535,"' +
      '5":65535,"6":65535,"7":65535,"8":65535,"9":65535,"10":65535,"11":65535,"12":65535,"13":0,"14":65535,"15":' +
      '65535,"16":0}'#10'308 Array[17,34,0,2]'#10'309 !! TypeError: 3 is not a function | a.map(3)'#10'310 !! Ty' +
      'peError: undefined is not a function | a.forEach()'#10'311 !! TypeError: object is not a function | a.fin' +
      'd({})'#10'312 !! TypeError: string "x" is not a function | a.reduce(''x'')'#10'313 !! TypeError: The comp' +
      'arison function must be either a function or undefined: 3 | a.sort(3)'#10'314 !! TypeError: The compariso' +
      'n function must be either a function or undefined: null | a.toSorted(null)'#10'315 !! TypeError: Cannot c' +
      'onvert a BigInt value to a number | a.set([1n,2],1)'#10'316 !! RangeError: offset is out of bounds | a.se' +
      't([],-1)'#10'317 !! RangeError: offset is out of bounds | a.set([1],100)'#10'318 !! TypeError: Cannot con' +
      'vert undefined or null to object | a.set(null)'#10'319 undefined'#10'320 !! RangeError: offset is out of ' +
      'bounds | a.set([],Infinity)'#10'321 Array[S,S,S,S,Uint16Array,Uint16Array]'#10'322 Uint8Array'#10'323 S'#10 +
      '324 !! TypeError: Derived TypedArray constructor created an array which was too small | {class S extends ' +
      'K{constructor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'325 Int16Array[' +
      '1,-1,1,2,300,-300,4464,0,5,-7168,0,0,0,0,-17,-16,0]'#10'326 Int16Array[0,0,0]'#10'327 Int16Array[1,-1,1,2' +
      ',300,-300,4464,0,5,-7168,0,0,0,0,-17,-16,0]'#10'328 Int16Array[1,-1]'#10'329 !! TypeError: Constructor In' +
      't16Array requires ''new'' | K(1)'#10'330 !! RangeError: Invalid typed array length: -1 | new K(-1)'#10'33' +
      '1 !! RangeError: Invalid typed array length: 9007199254740992 | new K(2**53)'#10'332 !! TypeError: Cannot' +
      ' convert a Symbol value to a number | new K(Symbol())'#10'333 Int16Array[0,0,0]'#10'334 Int16Array[]'#10'3' +
      '35 Int16Array[]'#10'336 Int16Array[1,-1,1,2,300,-300,4464,0,5,-7168,0,0,0,0,-17,-16,0]'#10'337 Int16Array' +
      '[1,0,3,5,304,-295,4470,7,13,-7159,0,0,12,13,-3,-1,16]'#10'338 Int16Array[1,-1,1,2,300,-300,4464,0,5,-7168' +
      ',0,0,0,0,-17,-16,0]'#10'339 Int16Array[0,0]'#10'340 !! TypeError: object null is not iterable (cannot rea' +
      'd property Symbol(Symbol.iterator)) | K.from(null)'#10'341 !! TypeError: number 3 is not a function | K.f' +
      'rom([1],3)'#10'342 !! TypeError: 3 is not a constructor | K.from.call(3,[1])'#10'343 !! TypeError: %Typed' +
      'Array%.from requires that the property of the first argument, items[Symbol.iterator], when exists, be a f' +
      'unction | K.from({[Symbol.iterator]:3})'#10'344 !! TypeError: TypedArray''s constructor requires that the' +
      ' property of the first argument, items[Symbol.iterator], when exists, be a function | new K({[Symbol.iter' +
      'ator]:3})'#10'345 !! RangeError: start offset of Int16Array should be a multiple of 2 | new K(new ArrayBu' +
      'ffer(16),1)'#10'346 Int16Array[0,0,0,0]'#10'347 Int16Array[0]'#10'348 !! RangeError: Invalid typed array ' +
      'length: 100 | new K(new ArrayBuffer(16),8,100)'#10'349 !! RangeError: Start offset 24 is outside the boun' +
      'ds of the buffer | new K(new ArrayBuffer(16),24)'#10'350 !! RangeError: Start offset -8 is outside the bo' +
      'unds of the buffer | new K(new ArrayBuffer(16),-8)'#10'351 !! RangeError: byte length of Int16Array shoul' +
      'd be a multiple of 2 | new K(new ArrayBuffer(13))'#10'352 Int16Array[0,0,0,0,0,0]'#10'353 !! RangeError: ' +
      'Invalid typed array length: -1 | new K(new ArrayBuffer(16),0,-1)'#10'354 Int16Array[1,255,1,2]'#10'355 In' +
      't16Array[1,-1,1,2]'#10'356 Int16Array[1,-1,1,2]'#10'357 Int16Array[1,-1,1,2]'#10'358 Int16Array[1,-1,1,2]' +
      #10'359 Int16Array[1,-1,1,2]'#10'360 Int16Array[1,0,2,2]'#10'361 Int16Array[1,-1,1,2]'#10'362 Int16Array[1' +
      ',-1,1,2]'#10'363 Int16Array[1,-1,1,2]'#10'364 !! TypeError: Cannot mix BigInt and other types, use explic' +
      'it conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'365 !! TypeError: Canno' +
      't mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0)' +
      '.slice(0,4))'#10'366 Int16Array[0,0,0,1,2,0,0,0]'#10'367 Int16Array[0,0,0,1,2,0,0,0]'#10'368 !! TypeError' +
      ': Cannot mix BigInt and other types, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Ar' +
      'ray?[1n,2n]:[1,2.5]),3);return a}'#10'369 Int16Array[-7168,-300,-17,-16,-1,0,0,0,0,0,0,1,1,2,5,300,4464]'#10 +
      '370 Int16Array[4464,300,5,2,1,1,0,0,0,0,0,0,-1,-16,-17,-300,-7168]'#10'371 Int16Array[4464,300,5,2,1,1,0,' +
      '0,0,0,0,0,-1,-16,-17,-300,-7168]'#10'372 Int16Array[4464,300,5,2,1,1,0,0,0,0,0,0,-1,-16,-17,-300,-7168]'#10 +
      '373 -7168'#10'374 undefined'#10'375 Int16Array[9,300,5,2,1,1,0,0,0,0,0,0,-1,-16,-17,-300,-7168]'#10'376 !' +
      '! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'377 !! TypeError: Cannot convert a Big' +
      'Int value to a number | a.with(0,big?1:1n)'#10'378 Int16Array[300,5]'#10'379 Int16Array[-300,-7168]'#10'3' +
      '80 Int16Array[300,5]'#10'381 2'#10'382 12'#10'383 12'#10'384 false'#10'385 false'#10'386 -1'#10'387 true'#10 +
      '388 5'#10'389 -1'#10'390 -1'#10'391 Int16Array[4464,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-7168]'#10 +
      '392 Int16Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-7168,-1,-1,-7168]'#10'393 Int16Array[-1,-1,-1,-1,-' +
      '1,-1,-1,-1,-1,-1,-1,-1,-1,-7168,-1,-1,-7168]'#10'394 -1--1--1--1--1--1--1--1--1--1--1--1--1--7168--1--1--' +
      '7168'#10'395 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-7168,-1,-1,-7168'#10'396 -1,-1,-1,-1,-1,-1,-1,-1,-1,' +
      '-1,-1,-1,-1,-7,168,-1,-1,-7,168'#10'397 Int16Array[-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-14336,-2,-2,-1' +
      '4336]'#10'398 !! TypeError: Cannot convert a BigInt value to a number | a.map(x=>big?1:1n)'#10'399 Int16A' +
      'rray[-1,-1,-1,-1,-1,-1,-7168,-1]'#10'400 true'#10'401 false'#10'402 undefined'#10'403 -1'#10'404 undefine' +
      'd'#10'405 -1'#10'406 -14351'#10'407 -7168,-1,-1,-7168,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1'#10'408 !! T' +
      'ypeError: Reduce of empty array with no initial value | new K(0).reduce(x=>x)'#10'409 !! TypeError: Reduc' +
      'e of empty array with no initial value | new K(0).reduceRight(x=>x)'#10'410 0,-1;1,-1;2,-1;3,-1;4,-1;5,-1' +
      ';6,-1;7,-1;8,-1;9,-1;10,-1;11,-1;12,-1;13,-7168;14,-1;15,-1;16,-7168'#10'411 Array[0,1,2,3,4,5,6,7,8,9,10' +
      ',11,12,13,14,15,16]'#10'412 Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-7168,-1,-1,-7168]'#10'413 Int16' +
      'Array'#10'414 [object Int16Array]'#10'415 {"0":-1,"1":-1,"2":-1,"3":-1,"4":-1,"5":-1,"6":-1,"7":-1,"8":-1' +
      ',"9":-1,"10":-1,"11":-1,"12":-1,"13":-7168,"14":-1,"15":-1,"16":-7168}'#10'416 Array[17,34,0,2]'#10'417 !' +
      '! TypeError: 3 is not a function | a.map(3)'#10'418 !! TypeError: undefined is not a function | a.forEach' +
      '()'#10'419 !! TypeError: object is not a function | a.find({})'#10'420 !! TypeError: string "x" is not a ' +
      'function | a.reduce(''x'')'#10'421 !! TypeError: The comparison function must be either a function or und' +
      'efined: 3 | a.sort(3)'#10'422 !! TypeError: The comparison function must be either a function or undefine' +
      'd: null | a.toSorted(null)'#10'423 !! TypeError: Cannot convert a BigInt value to a number | a.set([1n,2]' +
      ',1)'#10'424 !! RangeError: offset is out of bounds | a.set([],-1)'#10'425 !! RangeError: offset is out of' +
      ' bounds | a.set([1],100)'#10'426 !! TypeError: Cannot convert undefined or null to object | a.set(null)'#10 +
      '427 undefined'#10'428 !! RangeError: offset is out of bounds | a.set([],Infinity)'#10'429 Array[S,S,S,S,I' +
      'nt16Array,Int16Array]'#10'430 Uint8Array'#10'431 S'#10'432 !! TypeError: Derived TypedArray constructor c' +
      'reated an array which was too small | {class S extends K{constructor(n){super(n==4?4:1)}};let s=new S(4);' +
      'return s.slice(1).constructor.name}'#10'433 Uint32Array[1,4294967295,1,2,300,4294966996,70000,2147483648,' +
      '5,1410065408,0,0,0,0,65519,65520,0]'#10'434 Uint32Array[0,0,0]'#10'435 Uint32Array[1,4294967295,1,2,300,4' +
      '294966996,70000,2147483648,5,1410065408,0,0,0,0,65519,65520,0]'#10'436 Uint32Array[1,4294967295]'#10'437 ' +
      '!! TypeError: Constructor Uint32Array requires ''new'' | K(1)'#10'438 !! RangeError: Invalid typed array ' +
      'length: -1 | new K(-1)'#10'439 !! RangeError: Invalid typed array length: 9007199254740992 | new K(2**53)' +
      #10'440 !! TypeError: Cannot convert a Symbol value to a number | new K(Symbol())'#10'441 Uint32Array[0,0,' +
      '0]'#10'442 Uint32Array[]'#10'443 Uint32Array[]'#10'444 Uint32Array[1,4294967295,1,2,300,4294966996,70000,' +
      '2147483648,5,1410065408,0,0,0,0,65519,65520,0]'#10'445 Uint32Array[1,0,3,5,304,4294967001,70006,214748365' +
      '5,13,1410065417,0,0,12,13,65533,65535,16]'#10'446 Uint32Array[1,4294967295,1,2,300,4294966996,70000,21474' +
      '83648,5,1410065408,0,0,0,0,65519,65520,0]'#10'447 Uint32Array[0,0]'#10'448 !! TypeError: object null is n' +
      'ot iterable (cannot read property Symbol(Symbol.iterator)) | K.from(null)'#10'449 !! TypeError: number 3 ' +
      'is not a function | K.from([1],3)'#10'450 !! TypeError: 3 is not a constructor | K.from.call(3,[1])'#10'4' +
      '51 !! TypeError: %TypedArray%.from requires that the property of the first argument, items[Symbol.iterato' +
      'r], when exists, be a function | K.from({[Symbol.iterator]:3})'#10'452 !! TypeError: TypedArray''s constr' +
      'uctor requires that the property of the first argument, items[Symbol.iterator], when exists, be a functio' +
      'n | new K({[Symbol.iterator]:3})'#10'453 !! RangeError: start offset of Uint32Array should be a multiple ' +
      'of 4 | new K(new ArrayBuffer(16),1)'#10'454 Uint32Array[0,0]'#10'455 Uint32Array[0]'#10'456 !! RangeError' +
      ': Invalid typed array length: 100 | new K(new ArrayBuffer(16),8,100)'#10'457 !! RangeError: Start offset ' +
      '24 is outside the bounds of the buffer | new K(new ArrayBuffer(16),24)'#10'458 !! RangeError: Start offse' +
      't -8 is outside the bounds of the buffer | new K(new ArrayBuffer(16),-8)'#10'459 !! RangeError: byte leng' +
      'th of Uint32Array should be a multiple of 4 | new K(new ArrayBuffer(13))'#10'460 Uint32Array[0,0,0]'#10'4' +
      '61 !! RangeError: Invalid typed array length: -1 | new K(new ArrayBuffer(16),0,-1)'#10'462 Uint32Array[1,' +
      '255,1,2]'#10'463 Uint32Array[1,4294967295,1,2]'#10'464 Uint32Array[1,65535,1,2]'#10'465 Uint32Array[1,429' +
      '4967295,1,2]'#10'466 Uint32Array[1,4294967295,1,2]'#10'467 Uint32Array[1,4294967295,1,2]'#10'468 Uint32Ar' +
      'ray[1,0,2,2]'#10'469 Uint32Array[1,4294967295,1,2]'#10'470 Uint32Array[1,4294967295,1,2]'#10'471 Uint32Ar' +
      'ray[1,4294967295,1,2]'#10'472 !! TypeError: Cannot mix BigInt and other types, use explicit conversions |' +
      ' new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'473 !! TypeError: Cannot mix BigInt and' +
      ' other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10 +
      '474 Uint32Array[0,0,0,1,2,0,0,0]'#10'475 Uint32Array[0,0,0,1,2,0,0,0]'#10'476 !! TypeError: Cannot mix Bi' +
      'gInt and other types, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,' +
      '2.5]),3);return a}'#10'477 Uint32Array[0,0,0,0,0,1,1,2,5,300,65519,65520,70000,1410065408,2147483648,4294' +
      '966996,4294967295]'#10'478 Uint32Array[4294967295,4294966996,2147483648,1410065408,70000,65520,65519,300,' +
      '5,2,1,1,0,0,0,0,0]'#10'479 Uint32Array[4294967295,4294966996,2147483648,1410065408,70000,65520,65519,300,' +
      '5,2,1,1,0,0,0,0,0]'#10'480 Uint32Array[4294967295,4294966996,2147483648,1410065408,70000,65520,65519,300,' +
      '5,2,1,1,0,0,0,0,0]'#10'481 0'#10'482 undefined'#10'483 Uint32Array[9,4294966996,2147483648,1410065408,700' +
      '00,65520,65519,300,5,2,1,1,0,0,0,0,0]'#10'484 !! RangeError: Invalid typed array index | a.with(100,big?1' +
      'n:1)'#10'485 !! TypeError: Cannot convert a BigInt value to a number | a.with(0,big?1:1n)'#10'486 Uint32A' +
      'rray[4294966996,2147483648]'#10'487 Uint32Array[0,0]'#10'488 Uint32Array[4294966996,2147483648]'#10'489 4' +
      #10'490 -1'#10'491 -1'#10'492 false'#10'493 false'#10'494 -1'#10'495 true'#10'496 11'#10'497 -1'#10'498 -1' +
      #10'499 Uint32Array[4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,429496729' +
      '5,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,0]'#10'500 Uint' +
      '32Array[4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,429496729' +
      '5,4294967295,4294967295,4294967295,4294967295,0,4294967295,4294967295,0]'#10'501 Uint32Array[4294967295,4' +
      '294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967' +
      '295,4294967295,4294967295,0,4294967295,4294967295,0]'#10'502 4294967295-4294967295-4294967295-4294967295-' +
      '4294967295-4294967295-4294967295-4294967295-4294967295-4294967295-4294967295-4294967295-4294967295-0-4294' +
      '967295-4294967295-0'#10'503 4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,' +
      '4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,0,4294967295,4294967295,0'#10'504 4,294' +
      ',967,295,4,294,967,295,4,294,967,295,4,294,967,295,4,294,967,295,4,294,967,295,4,294,967,295,4,294,967,29' +
      '5,4,294,967,295,4,294,967,295,4,294,967,295,4,294,967,295,4,294,967,295,0,4,294,967,295,4,294,967,295,0'#10 +
      '505 Uint32Array[4294967294,4294967294,4294967294,4294967294,4294967294,4294967294,4294967294,4294967294,4' +
      '294967294,4294967294,4294967294,4294967294,4294967294,0,4294967294,4294967294,0]'#10'506 !! TypeError: Ca' +
      'nnot convert a BigInt value to a number | a.map(x=>big?1:1n)'#10'507 Uint32Array[4294967295,4294967295,42' +
      '94967295,4294967295,4294967295,4294967295,0,4294967295]'#10'508 true'#10'509 false'#10'510 4294967295'#10 +
      '511 0'#10'512 4294967295'#10'513 15'#10'514 64424509425'#10'515 0,4294967295,4294967295,0,4294967295,4294' +
      '967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295' +
      ',4294967295,4294967295'#10'516 !! TypeError: Reduce of empty array with no initial value | new K(0).reduc' +
      'e(x=>x)'#10'517 !! TypeError: Reduce of empty array with no initial value | new K(0).reduceRight(x=>x)'#10 +
      '518 0,4294967295;1,4294967295;2,4294967295;3,4294967295;4,4294967295;5,4294967295;6,4294967295;7,42949672' +
      '95;8,4294967295;9,4294967295;10,4294967295;11,4294967295;12,4294967295;13,0;14,4294967295;15,4294967295;1' +
      '6,0'#10'519 Array[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]'#10'520 Array[4294967295,4294967295,429496729' +
      '5,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294967295,4294' +
      '967295,0,4294967295,4294967295,0]'#10'521 Uint32Array'#10'522 [object Uint32Array]'#10'523 {"0":429496729' +
      '5,"1":4294967295,"2":4294967295,"3":4294967295,"4":4294967295,"5":4294967295,"6":4294967295,"7":429496729' +
      '5,"8":4294967295,"9":4294967295,"10":4294967295,"11":4294967295,"12":4294967295,"13":0,"14":4294967295,"1' +
      '5":4294967295,"16":0}'#10'524 Array[17,68,0,4]'#10'525 !! TypeError: 3 is not a function | a.map(3)'#10'5' +
      '26 !! TypeError: undefined is not a function | a.forEach()'#10'527 !! TypeError: object is not a function' +
      ' | a.find({})'#10'528 !! TypeError: string "x" is not a function | a.reduce(''x'')'#10'529 !! TypeError: ' +
      'The comparison function must be either a function or undefined: 3 | a.sort(3)'#10'530 !! TypeError: The c' +
      'omparison function must be either a function or undefined: null | a.toSorted(null)'#10'531 !! TypeError: ' +
      'Cannot convert a BigInt value to a number | a.set([1n,2],1)'#10'532 !! RangeError: offset is out of bound' +
      's | a.set([],-1)'#10'533 !! RangeError: offset is out of bounds | a.set([1],100)'#10'534 !! TypeError: Ca' +
      'nnot convert undefined or null to object | a.set(null)'#10'535 undefined'#10'536 !! RangeError: offset is' +
      ' out of bounds | a.set([],Infinity)'#10'537 Array[S,S,S,S,Uint32Array,Uint32Array]'#10'538 Uint8Array'#10 +
      '539 S'#10'540 !! TypeError: Derived TypedArray constructor created an array which was too small | {class ' +
      'S extends K{constructor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'541 I' +
      'nt32Array[1,-1,1,2,300,-300,70000,-2147483648,5,1410065408,0,0,0,0,65519,65520,0]'#10'542 Int32Array[0,0,' +
      '0]'#10'543 Int32Array[1,-1,1,2,300,-300,70000,-2147483648,5,1410065408,0,0,0,0,65519,65520,0]'#10'544 Int' +
      '32Array[1,-1]'#10'545 !! TypeError: Constructor Int32Array requires ''new'' | K(1)'#10'546 !! RangeError:' +
      ' Invalid typed array length: -1 | new K(-1)'#10'547 !! RangeError: Invalid typed array length: 9007199254' +
      '740992 | new K(2**53)'#10'548 !! TypeError: Cannot convert a Symbol value to a number | new K(Symbol())'#10 +
      '549 Int32Array[0,0,0]'#10'550 Int32Array[]'#10'551 Int32Array[]'#10'552 Int32Array[1,-1,1,2,300,-300,7000' +
      '0,-2147483648,5,1410065408,0,0,0,0,65519,65520,0]'#10'553 Int32Array[1,0,3,5,304,-295,70006,-2147483641,1' +
      '3,1410065417,0,0,12,13,65533,65535,16]'#10'554 Int32Array[1,-1,1,2,300,-300,70000,-2147483648,5,141006540' +
      '8,0,0,0,0,65519,65520,0]'#10'555 Int32Array[0,0]'#10'556 !! TypeError: object null is not iterable (canno' +
      't read property Symbol(Symbol.iterator)) | K.from(null)'#10'557 !! TypeError: number 3 is not a function ' +
      '| K.from([1],3)'#10'558 !! TypeError: 3 is not a constructor | K.from.call(3,[1])'#10'559 !! TypeError: %' +
      'TypedArray%.from requires that the property of the first argument, items[Symbol.iterator], when exists, b' +
      'e a function | K.from({[Symbol.iterator]:3})'#10'560 !! TypeError: TypedArray''s constructor requires tha' +
      't the property of the first argument, items[Symbol.iterator], when exists, be a function | new K({[Symbol' +
      '.iterator]:3})'#10'561 !! RangeError: start offset of Int32Array should be a multiple of 4 | new K(new Ar' +
      'rayBuffer(16),1)'#10'562 Int32Array[0,0]'#10'563 Int32Array[0]'#10'564 !! RangeError: Invalid typed array' +
      ' length: 100 | new K(new ArrayBuffer(16),8,100)'#10'565 !! RangeError: Start offset 24 is outside the bou' +
      'nds of the buffer | new K(new ArrayBuffer(16),24)'#10'566 !! RangeError: Start offset -8 is outside the b' +
      'ounds of the buffer | new K(new ArrayBuffer(16),-8)'#10'567 !! RangeError: byte length of Int32Array shou' +
      'ld be a multiple of 4 | new K(new ArrayBuffer(13))'#10'568 Int32Array[0,0,0]'#10'569 !! RangeError: Inval' +
      'id typed array length: -1 | new K(new ArrayBuffer(16),0,-1)'#10'570 Int32Array[1,255,1,2]'#10'571 Int32Ar' +
      'ray[1,-1,1,2]'#10'572 Int32Array[1,65535,1,2]'#10'573 Int32Array[1,-1,1,2]'#10'574 Int32Array[1,-1,1,2]'#10 +
      '575 Int32Array[1,-1,1,2]'#10'576 Int32Array[1,0,2,2]'#10'577 Int32Array[1,-1,1,2]'#10'578 Int32Array[1,-1' +
      ',1,2]'#10'579 Int32Array[1,-1,1,2]'#10'580 !! TypeError: Cannot mix BigInt and other types, use explicit ' +
      'conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'581 !! TypeError: Cannot m' +
      'ix BigInt and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).sl' +
      'ice(0,4))'#10'582 Int32Array[0,0,0,1,2,0,0,0]'#10'583 Int32Array[0,0,0,1,2,0,0,0]'#10'584 !! TypeError: C' +
      'annot mix BigInt and other types, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array' +
      '?[1n,2n]:[1,2.5]),3);return a}'#10'585 Int32Array[-2147483648,-300,-1,0,0,0,0,0,1,1,2,5,300,65519,65520,7' +
      '0000,1410065408]'#10'586 Int32Array[1410065408,70000,65520,65519,300,5,2,1,1,0,0,0,0,0,-1,-300,-214748364' +
      '8]'#10'587 Int32Array[1410065408,70000,65520,65519,300,5,2,1,1,0,0,0,0,0,-1,-300,-2147483648]'#10'588 Int' +
      '32Array[1410065408,70000,65520,65519,300,5,2,1,1,0,0,0,0,0,-1,-300,-2147483648]'#10'589 -2147483648'#10'5' +
      '90 undefined'#10'591 Int32Array[9,70000,65520,65519,300,5,2,1,1,0,0,0,0,0,-1,-300,-2147483648]'#10'592 !!' +
      ' RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'593 !! TypeError: Cannot convert a BigI' +
      'nt value to a number | a.with(0,big?1:1n)'#10'594 Int32Array[70000,65520]'#10'595 Int32Array[-300,-214748' +
      '3648]'#10'596 Int32Array[70000,65520]'#10'597 4'#10'598 14'#10'599 14'#10'600 false'#10'601 false'#10'602' +
      ' -1'#10'603 true'#10'604 8'#10'605 -1'#10'606 -1'#10'607 Int32Array[1410065408,-1,-1,-1,-1,-1,-1,-1,-1,-1' +
      ',-1,-1,-1,-1,-1,-1,-2147483648]'#10'608 Int32Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-2147483648,-1,' +
      '-1,-2147483648]'#10'609 Int32Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-2147483648,-1,-1,-2147483648]'#10 +
      '610 -1--1--1--1--1--1--1--1--1--1--1--1--1--2147483648--1--1--2147483648'#10'611 -1,-1,-1,-1,-1,-1,-1,-1,' +
      '-1,-1,-1,-1,-1,-2147483648,-1,-1,-2147483648'#10'612 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-2,147,483,64' +
      '8,-1,-1,-2,147,483,648'#10'613 Int32Array[-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,0,-2,-2,0]'#10'614 !! Ty' +
      'peError: Cannot convert a BigInt value to a number | a.map(x=>big?1:1n)'#10'615 Int32Array[-1,-1,-1,-1,-1' +
      ',-1,-2147483648,-1]'#10'616 true'#10'617 false'#10'618 undefined'#10'619 -1'#10'620 undefined'#10'621 -1'#10 +
      '622 -4294967311'#10'623 -2147483648,-1,-1,-2147483648,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1'#10'624 !! T' +
      'ypeError: Reduce of empty array with no initial value | new K(0).reduce(x=>x)'#10'625 !! TypeError: Reduc' +
      'e of empty array with no initial value | new K(0).reduceRight(x=>x)'#10'626 0,-1;1,-1;2,-1;3,-1;4,-1;5,-1' +
      ';6,-1;7,-1;8,-1;9,-1;10,-1;11,-1;12,-1;13,-2147483648;14,-1;15,-1;16,-2147483648'#10'627 Array[0,1,2,3,4,' +
      '5,6,7,8,9,10,11,12,13,14,15,16]'#10'628 Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-2147483648,-1,-1,-2' +
      '147483648]'#10'629 Int32Array'#10'630 [object Int32Array]'#10'631 {"0":-1,"1":-1,"2":-1,"3":-1,"4":-1,"5"' +
      ':-1,"6":-1,"7":-1,"8":-1,"9":-1,"10":-1,"11":-1,"12":-1,"13":-2147483648,"14":-1,"15":-1,"16":-2147483648' +
      '}'#10'632 Array[17,68,0,4]'#10'633 !! TypeError: 3 is not a function | a.map(3)'#10'634 !! TypeError: und' +
      'efined is not a function | a.forEach()'#10'635 !! TypeError: object is not a function | a.find({})'#10'63' +
      '6 !! TypeError: string "x" is not a function | a.reduce(''x'')'#10'637 !! TypeError: The comparison funct' +
      'ion must be either a function or undefined: 3 | a.sort(3)'#10'638 !! TypeError: The comparison function m' +
      'ust be either a function or undefined: null | a.toSorted(null)'#10'639 !! TypeError: Cannot convert a Big' +
      'Int value to a number | a.set([1n,2],1)'#10'640 !! RangeError: offset is out of bounds | a.set([],-1)'#10 +
      '641 !! RangeError: offset is out of bounds | a.set([1],100)'#10'642 !! TypeError: Cannot convert undefine' +
      'd or null to object | a.set(null)'#10'643 undefined'#10'644 !! RangeError: offset is out of bounds | a.se' +
      't([],Infinity)'#10'645 Array[S,S,S,S,Int32Array,Int32Array]'#10'646 Uint8Array'#10'647 S'#10'648 !! TypeE' +
      'rror: Derived TypedArray constructor created an array which was too small | {class S extends K{constructo' +
      'r(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'649 Uint8ClampedArray[1,0,2' +
      ',2,255,0,255,255,255,255,0,255,0,0,255,255,0]'#10'650 Uint8ClampedArray[0,0,0]'#10'651 Uint8ClampedArray[' +
      '1,0,2,2,255,0,255,255,255,255,0,255,0,0,255,255,0]'#10'652 Uint8ClampedArray[1,0]'#10'653 !! TypeError: C' +
      'onstructor Uint8ClampedArray requires ''new'' | K(1)'#10'654 !! RangeError: Invalid typed array length: -' +
      '1 | new K(-1)'#10'655 !! RangeError: Invalid typed array length: 9007199254740992 | new K(2**53)'#10'656 ' +
      '!! TypeError: Cannot convert a Symbol value to a number | new K(Symbol())'#10'657 Uint8ClampedArray[0,0,0' +
      ']'#10'658 Uint8ClampedArray[]'#10'659 Uint8ClampedArray[]'#10'660 Uint8ClampedArray[1,0,2,2,255,0,255,255' +
      ',255,255,0,255,0,0,255,255,0]'#10'661 Uint8ClampedArray[1,0,4,6,255,0,255,255,255,255,0,255,12,13,255,255' +
      ',16]'#10'662 Uint8ClampedArray[1,0,2,2,255,0,255,255,255,255,0,255,0,0,255,255,0]'#10'663 Uint8ClampedArr' +
      'ay[0,0]'#10'664 !! TypeError: object null is not iterable (cannot read property Symbol(Symbol.iterator)) ' +
      '| K.from(null)'#10'665 !! TypeError: number 3 is not a function | K.from([1],3)'#10'666 !! TypeError: 3 i' +
      's not a constructor | K.from.call(3,[1])'#10'667 !! TypeError: %TypedArray%.from requires that the proper' +
      'ty of the first argument, items[Symbol.iterator], when exists, be a function | K.from({[Symbol.iterator]:' +
      '3})'#10'668 !! TypeError: TypedArray''s constructor requires that the property of the first argument, ite' +
      'ms[Symbol.iterator], when exists, be a function | new K({[Symbol.iterator]:3})'#10'669 Uint8ClampedArray[' +
      '0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'670 Uint8ClampedArray[0,0,0,0,0,0,0,0]'#10'671 Uint8ClampedArray[0]'#10 +
      '672 !! RangeError: Invalid typed array length: 100 | new K(new ArrayBuffer(16),8,100)'#10'673 !! RangeErr' +
      'or: Start offset 24 is outside the bounds of the buffer | new K(new ArrayBuffer(16),24)'#10'674 !! RangeE' +
      'rror: Start offset -8 is outside the bounds of the buffer | new K(new ArrayBuffer(16),-8)'#10'675 Uint8Cl' +
      'ampedArray[0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'676 Uint8ClampedArray[0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'677 !! Ran' +
      'geError: Invalid typed array length: -1 | new K(new ArrayBuffer(16),0,-1)'#10'678 Uint8ClampedArray[1,255' +
      ',1,2]'#10'679 Uint8ClampedArray[1,0,1,2]'#10'680 Uint8ClampedArray[1,255,1,2]'#10'681 Uint8ClampedArray[1' +
      ',0,1,2]'#10'682 Uint8ClampedArray[1,255,1,2]'#10'683 Uint8ClampedArray[1,0,1,2]'#10'684 Uint8ClampedArray' +
      '[1,0,2,2]'#10'685 Uint8ClampedArray[1,0,2,2]'#10'686 Uint8ClampedArray[1,0,2,2]'#10'687 Uint8ClampedArray' +
      '[1,0,2,2]'#10'688 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L' +
      '(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'689 !! TypeError: Cannot mix BigInt and other types' +
      ', use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'690 Uint8Cl' +
      'ampedArray[0,0,0,1,2,0,0,0]'#10'691 Uint8ClampedArray[0,0,0,1,2,0,0,0]'#10'692 !! TypeError: Cannot mix B' +
      'igInt and other types, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1' +
      ',2.5]),3);return a}'#10'693 Uint8ClampedArray[0,0,0,0,0,0,1,2,2,255,255,255,255,255,255,255,255]'#10'694 ' +
      'Uint8ClampedArray[255,255,255,255,255,255,255,255,2,2,1,0,0,0,0,0,0]'#10'695 Uint8ClampedArray[255,255,25' +
      '5,255,255,255,255,255,2,2,1,0,0,0,0,0,0]'#10'696 Uint8ClampedArray[255,255,255,255,255,255,255,255,2,2,1,' +
      '0,0,0,0,0,0]'#10'697 0'#10'698 undefined'#10'699 Uint8ClampedArray[9,255,255,255,255,255,255,255,2,2,1,0,' +
      '0,0,0,0,0]'#10'700 !! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'701 !! TypeError: ' +
      'Cannot convert a BigInt value to a number | a.with(0,big?1:1n)'#10'702 Uint8ClampedArray[255,255]'#10'703' +
      ' Uint8ClampedArray[0,0]'#10'704 Uint8ClampedArray[255,255]'#10'705 1'#10'706 -1'#10'707 -1'#10'708 false'#10 +
      '709 false'#10'710 -1'#10'711 true'#10'712 10'#10'713 -1'#10'714 -1'#10'715 Uint8ClampedArray[255,0,0,0,0,' +
      '0,0,0,0,0,0,0,0,0,0,0,0]'#10'716 Uint8ClampedArray[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'717 Uint8Clampe' +
      'dArray[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]'#10'718 0-0-0-0-0-0-0-0-0-0-0-0-0-0-0-0-0'#10'719 0,0,0,0,0,0,0' +
      ',0,0,0,0,0,0,0,0,0,0'#10'720 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0'#10'721 Uint8ClampedArray[0,0,0,0,0,0,0,0,' +
      '0,0,0,0,0,0,0,0,0]'#10'722 !! TypeError: Cannot convert a BigInt value to a number | a.map(x=>big?1:1n)'#10 +
      '723 Uint8ClampedArray[0,0,0,0,0,0,0,0]'#10'724 true'#10'725 false'#10'726 undefined'#10'727 -1'#10'728 un' +
      'defined'#10'729 -1'#10'730 0'#10'731 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0'#10'732 !! TypeError: Reduce of em' +
      'pty array with no initial value | new K(0).reduce(x=>x)'#10'733 !! TypeError: Reduce of empty array with ' +
      'no initial value | new K(0).reduceRight(x=>x)'#10'734 0,0;1,0;2,0;3,0;4,0;5,0;6,0;7,0;8,0;9,0;10,0;11,0;1' +
      '2,0;13,0;14,0;15,0;16,0'#10'735 Array[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]'#10'736 Array[0,0,0,0,0,0' +
      ',0,0,0,0,0,0,0,0,0,0,0]'#10'737 Uint8ClampedArray'#10'738 [object Uint8ClampedArray]'#10'739 {"0":0,"1":0' +
      ',"2":0,"3":0,"4":0,"5":0,"6":0,"7":0,"8":0,"9":0,"10":0,"11":0,"12":0,"13":0,"14":0,"15":0,"16":0}'#10'74' +
      '0 Array[17,17,0,1]'#10'741 !! TypeError: 3 is not a function | a.map(3)'#10'742 !! TypeError: undefined i' +
      's not a function | a.forEach()'#10'743 !! TypeError: object is not a function | a.find({})'#10'744 !! Typ' +
      'eError: string "x" is not a function | a.reduce(''x'')'#10'745 !! TypeError: The comparison function must' +
      ' be either a function or undefined: 3 | a.sort(3)'#10'746 !! TypeError: The comparison function must be e' +
      'ither a function or undefined: null | a.toSorted(null)'#10'747 !! TypeError: Cannot convert a BigInt valu' +
      'e to a number | a.set([1n,2],1)'#10'748 !! RangeError: offset is out of bounds | a.set([],-1)'#10'749 !! ' +
      'RangeError: offset is out of bounds | a.set([1],100)'#10'750 !! TypeError: Cannot convert undefined or nu' +
      'll to object | a.set(null)'#10'751 undefined'#10'752 !! RangeError: offset is out of bounds | a.set([],In' +
      'finity)'#10'753 Array[S,S,S,S,Uint8ClampedArray,Uint8ClampedArray]'#10'754 Uint8Array'#10'755 S'#10'756 !' +
      '! TypeError: Derived TypedArray constructor created an array which was too small | {class S extends K{con' +
      'structor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'757 Float32Array[1,-' +
      '1,1.5,2.5,300,-300,70000,2147483648,4294967296,10000000000,NaN,Infinity,0,0.10000000149011612,65519,65520' +
      ',9.99999993922529e-9]'#10'758 Float32Array[0,0,0]'#10'759 Float32Array[1,-1,1.5,2.5,300,-300,70000,214748' +
      '3648,4294967296,10000000000,NaN,Infinity,0,0.10000000149011612,65519,65520,9.99999993922529e-9]'#10'760 F' +
      'loat32Array[1,-1]'#10'761 !! TypeError: Constructor Float32Array requires ''new'' | K(1)'#10'762 !! Range' +
      'Error: Invalid typed array length: -1 | new K(-1)'#10'763 !! RangeError: Invalid typed array length: 9007' +
      '199254740992 | new K(2**53)'#10'764 !! TypeError: Cannot convert a Symbol value to a number | new K(Symbo' +
      'l())'#10'765 Float32Array[0,0,0]'#10'766 Float32Array[]'#10'767 Float32Array[]'#10'768 Float32Array[1,-1,' +
      '1.5,2.5,300,-300,70000,2147483648,4294967296,10000000000,NaN,Infinity,0,0.10000000149011612,65519,65520,9' +
      '.99999993922529e-9]'#10'769 Float32Array[1,0,3.5,5.5,304,-295,70006,2147483648,4294967296,10000000000,NaN' +
      ',Infinity,12,13.100000381469727,65533,65535,16]'#10'770 Float32Array[1,-1,1.5,2.5,300,-300,70000,21474836' +
      '48,4294967296,10000000000,NaN,Infinity,0,0.10000000149011612,65519,65520,9.99999993922529e-9]'#10'771 Flo' +
      'at32Array[NaN,NaN]'#10'772 !! TypeError: object null is not iterable (cannot read property Symbol(Symbol.' +
      'iterator)) | K.from(null)'#10'773 !! TypeError: number 3 is not a function | K.from([1],3)'#10'774 !! Typ' +
      'eError: 3 is not a constructor | K.from.call(3,[1])'#10'775 !! TypeError: %TypedArray%.from requires that' +
      ' the property of the first argument, items[Symbol.iterator], when exists, be a function | K.from({[Symbol' +
      '.iterator]:3})'#10'776 !! TypeError: TypedArray''s constructor requires that the property of the first ar' +
      'gument, items[Symbol.iterator], when exists, be a function | new K({[Symbol.iterator]:3})'#10'777 !! Rang' +
      'eError: start offset of Float32Array should be a multiple of 4 | new K(new ArrayBuffer(16),1)'#10'778 Flo' +
      'at32Array[0,0]'#10'779 Float32Array[0]'#10'780 !! RangeError: Invalid typed array length: 100 | new K(new' +
      ' ArrayBuffer(16),8,100)'#10'781 !! RangeError: Start offset 24 is outside the bounds of the buffer | new ' +
      'K(new ArrayBuffer(16),24)'#10'782 !! RangeError: Start offset -8 is outside the bounds of the buffer | ne' +
      'w K(new ArrayBuffer(16),-8)'#10'783 !! RangeError: byte length of Float32Array should be a multiple of 4 ' +
      '| new K(new ArrayBuffer(13))'#10'784 Float32Array[0,0,0]'#10'785 !! RangeError: Invalid typed array lengt' +
      'h: -1 | new K(new ArrayBuffer(16),0,-1)'#10'786 Float32Array[1,255,1,2]'#10'787 Float32Array[1,-1,1,2]'#10 +
      '788 Float32Array[1,65535,1,2]'#10'789 Float32Array[1,-1,1,2]'#10'790 Float32Array[1,4294967296,1,2]'#10'7' +
      '91 Float32Array[1,-1,1,2]'#10'792 Float32Array[1,0,2,2]'#10'793 Float32Array[1,-1,1.5,2.5]'#10'794 Float3' +
      '2Array[1,-1,1.5,2.5]'#10'795 Float32Array[1,-1,1.5,2.5]'#10'796 !! TypeError: Cannot mix BigInt and other' +
      ' types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'797 !' +
      '! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.starts' +
      'With(''Big'')?v:0).slice(0,4))'#10'798 Float32Array[0,0,0,1,2,0,0,0]'#10'799 Float32Array[0,0,0,1,2.5,0,0' +
      ',0]'#10'800 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | {let a=new K(8);a' +
      '.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a}'#10'801 Float32Array[-300,-1,0,9.99999993922529' +
      'e-9,0.10000000149011612,1,1.5,2.5,300,65519,65520,70000,2147483648,4294967296,10000000000,Infinity,NaN]'#10 +
      '802 Float32Array[Infinity,10000000000,4294967296,2147483648,70000,65520,65519,300,2.5,1.5,1,0.10000000149' +
      '011612,9.99999993922529e-9,0,-1,-300,NaN]'#10'803 Float32Array[NaN,Infinity,10000000000,4294967296,214748' +
      '3648,70000,65520,65519,300,2.5,1.5,1,0.10000000149011612,9.99999993922529e-9,0,-1,-300]'#10'804 Float32Ar' +
      'ray[NaN,Infinity,10000000000,4294967296,2147483648,70000,65520,65519,300,2.5,1.5,1,0.10000000149011612,9.' +
      '99999993922529e-9,0,-1,-300]'#10'805 -300'#10'806 undefined'#10'807 Float32Array[9,Infinity,10000000000,4' +
      '294967296,2147483648,70000,65520,65519,300,2.5,1.5,1,0.10000000149011612,9.99999993922529e-9,0,-1,-300]'#10 +
      '808 !! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'809 !! TypeError: Cannot convert ' +
      'a BigInt value to a number | a.with(0,big?1:1n)'#10'810 Float32Array[Infinity,10000000000]'#10'811 Float3' +
      '2Array[-1,-300]'#10'812 Float32Array[Infinity,10000000000]'#10'813 4'#10'814 15'#10'815 15'#10'816 true'#10 +
      '817 false'#10'818 -1'#10'819 true'#10'820 11'#10'821 -1'#10'822 -1'#10'823 Float32Array[NaN,-1,-1,-1,-1,-' +
      '1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300]'#10'824 Float32Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1' +
      ',-1,-300]'#10'825 Float32Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-300]'#10'826 -1--1--1--' +
      '1--1--1--1--1--1--1--1--1--1--300--1--1--300'#10'827 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-3' +
      '00'#10'828 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-300'#10'829 Float32Array[-2,-2,-2,-2,-2,-2,' +
      '-2,-2,-2,-2,-2,-2,-2,-600,-2,-2,-600]'#10'830 !! TypeError: Cannot convert a BigInt value to a number | a' +
      '.map(x=>big?1:1n)'#10'831 Float32Array[-1,-1,-1,-1,-1,-1,-300,-1]'#10'832 true'#10'833 false'#10'834 unde' +
      'fined'#10'835 -1'#10'836 undefined'#10'837 -1'#10'838 -615'#10'839 -300,-1,-1,-300,-1,-1,-1,-1,-1,-1,-1,-' +
      '1,-1,-1,-1,-1,-1'#10'840 !! TypeError: Reduce of empty array with no initial value | new K(0).reduce(x=>x' +
      ')'#10'841 !! TypeError: Reduce of empty array with no initial value | new K(0).reduceRight(x=>x)'#10'842 ' +
      '0,-1;1,-1;2,-1;3,-1;4,-1;5,-1;6,-1;7,-1;8,-1;9,-1;10,-1;11,-1;12,-1;13,-300;14,-1;15,-1;16,-300'#10'843 A' +
      'rray[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]'#10'844 Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,' +
      '-1,-1,-300]'#10'845 Float32Array'#10'846 [object Float32Array]'#10'847 {"0":-1,"1":-1,"2":-1,"3":-1,"4":-' +
      '1,"5":-1,"6":-1,"7":-1,"8":-1,"9":-1,"10":-1,"11":-1,"12":-1,"13":-300,"14":-1,"15":-1,"16":-300}'#10'848' +
      ' Array[17,68,0,4]'#10'849 !! TypeError: 3 is not a function | a.map(3)'#10'850 !! TypeError: undefined is' +
      ' not a function | a.forEach()'#10'851 !! TypeError: object is not a function | a.find({})'#10'852 !! Type' +
      'Error: string "x" is not a function | a.reduce(''x'')'#10'853 !! TypeError: The comparison function must ' +
      'be either a function or undefined: 3 | a.sort(3)'#10'854 !! TypeError: The comparison function must be ei' +
      'ther a function or undefined: null | a.toSorted(null)'#10'855 !! TypeError: Cannot convert a BigInt value' +
      ' to a number | a.set([1n,2],1)'#10'856 !! RangeError: offset is out of bounds | a.set([],-1)'#10'857 !! R' +
      'angeError: offset is out of bounds | a.set([1],100)'#10'858 !! TypeError: Cannot convert undefined or nul' +
      'l to object | a.set(null)'#10'859 undefined'#10'860 !! RangeError: offset is out of bounds | a.set([],Inf' +
      'inity)'#10'861 Array[S,S,S,S,Float32Array,Float32Array]'#10'862 Uint8Array'#10'863 S'#10'864 !! TypeError' +
      ': Derived TypedArray constructor created an array which was too small | {class S extends K{constructor(n)' +
      '{super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'865 Float64Array[1,-1,1.5,2.5,3' +
      '00,-300,70000,2147483648,4294967301,10000000000,NaN,Infinity,0,0.1,65519,65520,1e-8]'#10'866 Float64Array' +
      '[0,0,0]'#10'867 Float64Array[1,-1,1.5,2.5,300,-300,70000,2147483648,4294967301,10000000000,NaN,Infinity,0' +
      ',0.1,65519,65520,1e-8]'#10'868 Float64Array[1,-1]'#10'869 !! TypeError: Constructor Float64Array requires' +
      ' ''new'' | K(1)'#10'870 !! RangeError: Invalid typed array length: -1 | new K(-1)'#10'871 !! RangeError: ' +
      'Invalid typed array length: 9007199254740992 | new K(2**53)'#10'872 !! TypeError: Cannot convert a Symbol' +
      ' value to a number | new K(Symbol())'#10'873 Float64Array[0,0,0]'#10'874 Float64Array[]'#10'875 Float64Ar' +
      'ray[]'#10'876 Float64Array[1,-1,1.5,2.5,300,-300,70000,2147483648,4294967301,10000000000,NaN,Infinity,0,0' +
      '.1,65519,65520,1e-8]'#10'877 Float64Array[1,0,3.5,5.5,304,-295,70006,2147483655,4294967309,10000000009,Na' +
      'N,Infinity,12,13.1,65533,65535,16.00000001]'#10'878 Float64Array[1,-1,1.5,2.5,300,-300,70000,2147483648,4' +
      '294967301,10000000000,NaN,Infinity,0,0.1,65519,65520,1e-8]'#10'879 Float64Array[NaN,NaN]'#10'880 !! TypeE' +
      'rror: object null is not iterable (cannot read property Symbol(Symbol.iterator)) | K.from(null)'#10'881 !' +
      '! TypeError: number 3 is not a function | K.from([1],3)'#10'882 !! TypeError: 3 is not a constructor | K.' +
      'from.call(3,[1])'#10'883 !! TypeError: %TypedArray%.from requires that the property of the first argument' +
      ', items[Symbol.iterator], when exists, be a function | K.from({[Symbol.iterator]:3})'#10'884 !! TypeError' +
      ': TypedArray''s constructor requires that the property of the first argument, items[Symbol.iterator], whe' +
      'n exists, be a function | new K({[Symbol.iterator]:3})'#10'885 !! RangeError: start offset of Float64Arra' +
      'y should be a multiple of 8 | new K(new ArrayBuffer(16),1)'#10'886 Float64Array[0]'#10'887 Float64Array[0' +
      ']'#10'888 !! RangeError: Invalid typed array length: 100 | new K(new ArrayBuffer(16),8,100)'#10'889 !! Ra' +
      'ngeError: Start offset 24 is outside the bounds of the buffer | new K(new ArrayBuffer(16),24)'#10'890 !! ' +
      'RangeError: Start offset -8 is outside the bounds of the buffer | new K(new ArrayBuffer(16),-8)'#10'891 !' +
      '! RangeError: byte length of Float64Array should be a multiple of 8 | new K(new ArrayBuffer(13))'#10'892 ' +
      'Float64Array[0]'#10'893 !! RangeError: Invalid typed array length: -1 | new K(new ArrayBuffer(16),0,-1)'#10 +
      '894 Float64Array[1,255,1,2]'#10'895 Float64Array[1,-1,1,2]'#10'896 Float64Array[1,65535,1,2]'#10'897 Floa' +
      't64Array[1,-1,1,2]'#10'898 Float64Array[1,4294967295,1,2]'#10'899 Float64Array[1,-1,1,2]'#10'900 Float64A' +
      'rray[1,0,2,2]'#10'901 Float64Array[1,-1,1.5,2.5]'#10'902 Float64Array[1,-1,1.5,2.5]'#10'903 Float64Array[' +
      '1,-1,1.5,2.5]'#10'904 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(n' +
      'ew L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'905 !! TypeError: Cannot mix BigInt and other t' +
      'ypes, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'906 Flo' +
      'at64Array[0,0,0,1,2,0,0,0]'#10'907 Float64Array[0,0,0,1,2.5,0,0,0]'#10'908 !! TypeError: Cannot mix BigIn' +
      't and other types, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5' +
      ']),3);return a}'#10'909 Float64Array[-300,-1,0,1e-8,0.1,1,1.5,2.5,300,65519,65520,70000,2147483648,429496' +
      '7301,10000000000,Infinity,NaN]'#10'910 Float64Array[Infinity,10000000000,4294967301,2147483648,70000,6552' +
      '0,65519,300,2.5,1.5,1,0.1,1e-8,0,-1,-300,NaN]'#10'911 Float64Array[NaN,Infinity,10000000000,4294967301,21' +
      '47483648,70000,65520,65519,300,2.5,1.5,1,0.1,1e-8,0,-1,-300]'#10'912 Float64Array[NaN,Infinity,1000000000' +
      '0,4294967301,2147483648,70000,65520,65519,300,2.5,1.5,1,0.1,1e-8,0,-1,-300]'#10'913 -300'#10'914 undefine' +
      'd'#10'915 Float64Array[9,Infinity,10000000000,4294967301,2147483648,70000,65520,65519,300,2.5,1.5,1,0.1,1' +
      'e-8,0,-1,-300]'#10'916 !! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'917 !! TypeErr' +
      'or: Cannot convert a BigInt value to a number | a.with(0,big?1:1n)'#10'918 Float64Array[Infinity,10000000' +
      '000]'#10'919 Float64Array[-1,-300]'#10'920 Float64Array[Infinity,10000000000]'#10'921 8'#10'922 15'#10'92' +
      '3 15'#10'924 true'#10'925 false'#10'926 -1'#10'927 true'#10'928 11'#10'929 -1'#10'930 -1'#10'931 Float64A' +
      'rray[NaN,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300]'#10'932 Float64Array[-1,-1,-1,-1,-1,-1,-1,-1,' +
      '-1,-1,-1,-1,-1,-300,-1,-1,-300]'#10'933 Float64Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-3' +
      '00]'#10'934 -1--1--1--1--1--1--1--1--1--1--1--1--1--300--1--1--300'#10'935 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,' +
      '-1,-1,-1,-300,-1,-1,-300'#10'936 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-300'#10'937 Float64Ar' +
      'ray[-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-600,-2,-2,-600]'#10'938 !! TypeError: Cannot convert a BigInt' +
      ' value to a number | a.map(x=>big?1:1n)'#10'939 Float64Array[-1,-1,-1,-1,-1,-1,-300,-1]'#10'940 true'#10'9' +
      '41 false'#10'942 undefined'#10'943 -1'#10'944 undefined'#10'945 -1'#10'946 -615'#10'947 -300,-1,-1,-300,-' +
      '1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1'#10'948 !! TypeError: Reduce of empty array with no initial value |' +
      ' new K(0).reduce(x=>x)'#10'949 !! TypeError: Reduce of empty array with no initial value | new K(0).reduc' +
      'eRight(x=>x)'#10'950 0,-1;1,-1;2,-1;3,-1;4,-1;5,-1;6,-1;7,-1;8,-1;9,-1;10,-1;11,-1;12,-1;13,-300;14,-1;15' +
      ',-1;16,-300'#10'951 Array[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16]'#10'952 Array[-1,-1,-1,-1,-1,-1,-1,-1' +
      ',-1,-1,-1,-1,-1,-300,-1,-1,-300]'#10'953 Float64Array'#10'954 [object Float64Array]'#10'955 {"0":-1,"1":-' +
      '1,"2":-1,"3":-1,"4":-1,"5":-1,"6":-1,"7":-1,"8":-1,"9":-1,"10":-1,"11":-1,"12":-1,"13":-300,"14":-1,"15":' +
      '-1,"16":-300}'#10'956 Array[17,136,0,8]'#10'957 !! TypeError: 3 is not a function | a.map(3)'#10'958 !! T' +
      'ypeError: undefined is not a function | a.forEach()'#10'959 !! TypeError: object is not a function | a.fi' +
      'nd({})'#10'960 !! TypeError: string "x" is not a function | a.reduce(''x'')'#10'961 !! TypeError: The com' +
      'parison function must be either a function or undefined: 3 | a.sort(3)'#10'962 !! TypeError: The comparis' +
      'on function must be either a function or undefined: null | a.toSorted(null)'#10'963 !! TypeError: Cannot ' +
      'convert a BigInt value to a number | a.set([1n,2],1)'#10'964 !! RangeError: offset is out of bounds | a.s' +
      'et([],-1)'#10'965 !! RangeError: offset is out of bounds | a.set([1],100)'#10'966 !! TypeError: Cannot co' +
      'nvert undefined or null to object | a.set(null)'#10'967 undefined'#10'968 !! RangeError: offset is out of' +
      ' bounds | a.set([],Infinity)'#10'969 Array[S,S,S,S,Float64Array,Float64Array]'#10'970 Uint8Array'#10'971 ' +
      'S'#10'972 !! TypeError: Derived TypedArray constructor created an array which was too small | {class S ex' +
      'tends K{constructor(n){super(n==4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'973 Float' +
      '16Array[1,-1,1.5,2.5,300,-300,Infinity,Infinity,Infinity,Infinity,NaN,Infinity,0,0.0999755859375,65504,In' +
      'finity,0]'#10'974 Float16Array[0,0,0]'#10'975 Float16Array[1,-1,1.5,2.5,300,-300,Infinity,Infinity,Infini' +
      'ty,Infinity,NaN,Infinity,0,0.0999755859375,65504,Infinity,0]'#10'976 Float16Array[1,-1]'#10'977 !! TypeEr' +
      'ror: Constructor Float16Array requires ''new'' | K(1)'#10'978 !! RangeError: Invalid typed array length: ' +
      '-1 | new K(-1)'#10'979 !! RangeError: Invalid typed array length: 9007199254740992 | new K(2**53)'#10'980' +
      ' !! TypeError: Cannot convert a Symbol value to a number | new K(Symbol())'#10'981 Float16Array[0,0,0]'#10 +
      '982 Float16Array[]'#10'983 Float16Array[]'#10'984 Float16Array[1,-1,1.5,2.5,300,-300,Infinity,Infinity,In' +
      'finity,Infinity,NaN,Infinity,0,0.0999755859375,65504,Infinity,0]'#10'985 Float16Array[1,0,3.5,5.5,304,-29' +
      '5,Infinity,Infinity,Infinity,Infinity,NaN,Infinity,12,13.1015625,Infinity,Infinity,16]'#10'986 Float16Arr' +
      'ay[1,-1,1.5,2.5,300,-300,Infinity,Infinity,Infinity,Infinity,NaN,Infinity,0,0.0999755859375,65504,Infinit' +
      'y,0]'#10'987 Float16Array[NaN,NaN]'#10'988 !! TypeError: object null is not iterable (cannot read propert' +
      'y Symbol(Symbol.iterator)) | K.from(null)'#10'989 !! TypeError: number 3 is not a function | K.from([1],3' +
      ')'#10'990 !! TypeError: 3 is not a constructor | K.from.call(3,[1])'#10'991 !! TypeError: %TypedArray%.fr' +
      'om requires that the property of the first argument, items[Symbol.iterator], when exists, be a function |' +
      ' K.from({[Symbol.iterator]:3})'#10'992 !! TypeError: TypedArray''s constructor requires that the property' +
      ' of the first argument, items[Symbol.iterator], when exists, be a function | new K({[Symbol.iterator]:3})' +
      #10'993 !! RangeError: start offset of Float16Array should be a multiple of 2 | new K(new ArrayBuffer(16),' +
      '1)'#10'994 Float16Array[0,0,0,0]'#10'995 Float16Array[0]'#10'996 !! RangeError: Invalid typed array lengt' +
      'h: 100 | new K(new ArrayBuffer(16),8,100)'#10'997 !! RangeError: Start offset 24 is outside the bounds of' +
      ' the buffer | new K(new ArrayBuffer(16),24)'#10'998 !! RangeError: Start offset -8 is outside the bounds ' +
      'of the buffer | new K(new ArrayBuffer(16),-8)'#10'999 !! RangeError: byte length of Float16Array should b' +
      'e a multiple of 2 | new K(new ArrayBuffer(13))'#10'1000 Float16Array[0,0,0,0,0,0]'#10'1001 !! RangeError:' +
      ' Invalid typed array length: -1 | new K(new ArrayBuffer(16),0,-1)'#10'1002 Float16Array[1,255,1,2]'#10'10' +
      '03 Float16Array[1,-1,1,2]'#10'1004 Float16Array[1,Infinity,1,2]'#10'1005 Float16Array[1,-1,1,2]'#10'1006 ' +
      'Float16Array[1,Infinity,1,2]'#10'1007 Float16Array[1,-1,1,2]'#10'1008 Float16Array[1,0,2,2]'#10'1009 Floa' +
      't16Array[1,-1,1.5,2.5]'#10'1010 Float16Array[1,-1,1.5,2.5]'#10'1011 Float16Array[1,-1,1.5,2.5]'#10'1012 !' +
      '! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.starts' +
      'With(''Big'')?v:0).slice(0,4))'#10'1013 !! TypeError: Cannot mix BigInt and other types, use explicit con' +
      'versions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1014 Float16Array[0,0,0,1,2,0' +
      ',0,0]'#10'1015 Float16Array[0,0,0,1,2.5,0,0,0]'#10'1016 !! TypeError: Cannot mix BigInt and other types, ' +
      'use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a}'#10 +
      '1017 Float16Array[-300,-1,0,0,0.0999755859375,1,1.5,2.5,300,65504,Infinity,Infinity,Infinity,Infinity,Inf' +
      'inity,Infinity,NaN]'#10'1018 Float16Array[Infinity,Infinity,Infinity,Infinity,Infinity,Infinity,65504,300' +
      ',2.5,1.5,1,0.0999755859375,0,0,-1,-300,NaN]'#10'1019 Float16Array[NaN,Infinity,Infinity,Infinity,Infinity' +
      ',Infinity,Infinity,65504,300,2.5,1.5,1,0.0999755859375,0,0,-1,-300]'#10'1020 Float16Array[NaN,Infinity,In' +
      'finity,Infinity,Infinity,Infinity,Infinity,65504,300,2.5,1.5,1,0.0999755859375,0,0,-1,-300]'#10'1021 -300' +
      #10'1022 undefined'#10'1023 Float16Array[9,Infinity,Infinity,Infinity,Infinity,Infinity,Infinity,65504,300' +
      ',2.5,1.5,1,0.0999755859375,0,0,-1,-300]'#10'1024 !! RangeError: Invalid typed array index | a.with(100,bi' +
      'g?1n:1)'#10'1025 !! TypeError: Cannot convert a BigInt value to a number | a.with(0,big?1:1n)'#10'1026 Fl' +
      'oat16Array[Infinity,Infinity]'#10'1027 Float16Array[-1,-300]'#10'1028 Float16Array[Infinity,Infinity]'#10 +
      '1029 2'#10'1030 15'#10'1031 15'#10'1032 true'#10'1033 false'#10'1034 -1'#10'1035 true'#10'1036 11'#10'103' +
      '7 -1'#10'1038 -1'#10'1039 Float16Array[NaN,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300]'#10'1040 Fl' +
      'oat16Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-300]'#10'1041 Float16Array[-1,-1,-1,-1,-1,-' +
      '1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-300]'#10'1042 -1--1--1--1--1--1--1--1--1--1--1--1--1--300--1--1--300'#10 +
      '1043 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-300'#10'1044 -1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,' +
      '-1,-300,-1,-1,-300'#10'1045 Float16Array[-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-2,-600,-2,-2,-600]'#10'1046' +
      ' !! TypeError: Cannot convert a BigInt value to a number | a.map(x=>big?1:1n)'#10'1047 Float16Array[-1,-1' +
      ',-1,-1,-1,-1,-300,-1]'#10'1048 true'#10'1049 false'#10'1050 undefined'#10'1051 -1'#10'1052 undefined'#10'1' +
      '053 -1'#10'1054 -615'#10'1055 -300,-1,-1,-300,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1'#10'1056 !! TypeErro' +
      'r: Reduce of empty array with no initial value | new K(0).reduce(x=>x)'#10'1057 !! TypeError: Reduce of e' +
      'mpty array with no initial value | new K(0).reduceRight(x=>x)'#10'1058 0,-1;1,-1;2,-1;3,-1;4,-1;5,-1;6,-1' +
      ';7,-1;8,-1;9,-1;10,-1;11,-1;12,-1;13,-300;14,-1;15,-1;16,-300'#10'1059 Array[0,1,2,3,4,5,6,7,8,9,10,11,12' +
      ',13,14,15,16]'#10'1060 Array[-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-300,-1,-1,-300]'#10'1061 Float16Arra' +
      'y'#10'1062 [object Float16Array]'#10'1063 {"0":-1,"1":-1,"2":-1,"3":-1,"4":-1,"5":-1,"6":-1,"7":-1,"8":-1' +
      ',"9":-1,"10":-1,"11":-1,"12":-1,"13":-300,"14":-1,"15":-1,"16":-300}'#10'1064 Array[17,34,0,2]'#10'1065 !' +
      '! TypeError: 3 is not a function | a.map(3)'#10'1066 !! TypeError: undefined is not a function | a.forEac' +
      'h()'#10'1067 !! TypeError: object is not a function | a.find({})'#10'1068 !! TypeError: string "x" is not' +
      ' a function | a.reduce(''x'')'#10'1069 !! TypeError: The comparison function must be either a function or' +
      ' undefined: 3 | a.sort(3)'#10'1070 !! TypeError: The comparison function must be either a function or und' +
      'efined: null | a.toSorted(null)'#10'1071 !! TypeError: Cannot convert a BigInt value to a number | a.set(' +
      '[1n,2],1)'#10'1072 !! RangeError: offset is out of bounds | a.set([],-1)'#10'1073 !! RangeError: offset i' +
      's out of bounds | a.set([1],100)'#10'1074 !! TypeError: Cannot convert undefined or null to object | a.se' +
      't(null)'#10'1075 undefined'#10'1076 !! RangeError: offset is out of bounds | a.set([],Infinity)'#10'1077 ' +
      'Array[S,S,S,S,Float16Array,Float16Array]'#10'1078 Uint8Array'#10'1079 S'#10'1080 !! TypeError: Derived Ty' +
      'pedArray constructor created an array which was too small | {class S extends K{constructor(n){super(n==4?' +
      '4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'1081 BigInt64Array[1,-1,300,-92233720368547' +
      '75808,0]'#10'1082 BigInt64Array[0,0,0]'#10'1083 BigInt64Array[1,-1,300,-9223372036854775808,0]'#10'1084 B' +
      'igInt64Array[1,-1]'#10'1085 !! TypeError: Constructor BigInt64Array requires ''new'' | K(1)'#10'1086 !! R' +
      'angeError: Invalid typed array length: -1 | new K(-1)'#10'1087 !! RangeError: Invalid typed array length:' +
      ' 9007199254740992 | new K(2**53)'#10'1088 !! TypeError: Cannot convert a Symbol value to a number | new K' +
      '(Symbol())'#10'1089 BigInt64Array[0,0,0]'#10'1090 BigInt64Array[]'#10'1091 !! TypeError: Cannot convert a' +
      ' BigInt value to a number | new K(big?1n:''x'')'#10'1092 BigInt64Array[1,-1,300,-9223372036854775808,0]'#10 +
      '1093 BigInt64Array[1,0,302,-9223372036854775805,4]'#10'1094 BigInt64Array[1,-1,300,-9223372036854775808,0' +
      ']'#10'1095 !! TypeError: Cannot convert undefined to a BigInt | K.from({length:2})'#10'1096 !! TypeError:' +
      ' object null is not iterable (cannot read property Symbol(Symbol.iterator)) | K.from(null)'#10'1097 !! Ty' +
      'peError: number 3 is not a function | K.from([1],3)'#10'1098 !! TypeError: 3 is not a constructor | K.fro' +
      'm.call(3,[1])'#10'1099 !! TypeError: %TypedArray%.from requires that the property of the first argument, ' +
      'items[Symbol.iterator], when exists, be a function | K.from({[Symbol.iterator]:3})'#10'1100 !! TypeError:' +
      ' TypedArray''s constructor requires that the property of the first argument, items[Symbol.iterator], when' +
      ' exists, be a function | new K({[Symbol.iterator]:3})'#10'1101 !! RangeError: start offset of BigInt64Arr' +
      'ay should be a multiple of 8 | new K(new ArrayBuffer(16),1)'#10'1102 BigInt64Array[0]'#10'1103 BigInt64Ar' +
      'ray[0]'#10'1104 !! RangeError: Invalid typed array length: 100 | new K(new ArrayBuffer(16),8,100)'#10'110' +
      '5 !! RangeError: Start offset 24 is outside the bounds of the buffer | new K(new ArrayBuffer(16),24)'#10'1' +
      '106 !! RangeError: Start offset -8 is outside the bounds of the buffer | new K(new ArrayBuffer(16),-8)'#10 +
      '1107 !! RangeError: byte length of BigInt64Array should be a multiple of 8 | new K(new ArrayBuffer(13))'#10 +
      '1108 BigInt64Array[0]'#10'1109 !! RangeError: Invalid typed array length: -1 | new K(new ArrayBuffer(16),' +
      '0,-1)'#10'1110 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(bi' +
      'g==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1111 !! TypeError: Cannot mix BigInt and other types, ' +
      'use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1112 !! TypeE' +
      'rror: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''' +
      'Big'')?v:0).slice(0,4))'#10'1113 !! TypeError: Cannot mix BigInt and other types, use explicit conversion' +
      's | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1114 !! TypeError: Cannot mix BigInt' +
      ' and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))' +
      #10'1115 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.na' +
      'me.startsWith(''Big'')?v:0).slice(0,4))'#10'1116 !! TypeError: Cannot mix BigInt and other types, use exp' +
      'licit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1117 !! TypeError: C' +
      'annot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?' +
      'v:0).slice(0,4))'#10'1118 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new' +
      ' K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1119 !! TypeError: Cannot mix BigInt and ot' +
      'her types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'11' +
      '20 BigInt64Array[1,-1,300,-9223372036854775808]'#10'1121 BigInt64Array[1,-1,300,-9223372036854775808]'#10 +
      '1122 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | {let a=new K(8);a.set(ne' +
      'w L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a}'#10'1123 !! TypeError: Cannot mix BigInt and other typ' +
      'es, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a}' +
      #10'1124 BigInt64Array[0,0,0,1,2,0,0,0]'#10'1125 BigInt64Array[-9223372036854775808,-1,0,1,300]'#10'1126 B' +
      'igInt64Array[300,1,0,-1,-9223372036854775808]'#10'1127 BigInt64Array[300,1,0,-1,-9223372036854775808]'#10 +
      '1128 BigInt64Array[300,1,0,-1,-9223372036854775808]'#10'1129 -9223372036854775808'#10'1130 undefined'#10'1' +
      '131 BigInt64Array[9,1,0,-1,-9223372036854775808]'#10'1132 !! RangeError: Invalid typed array index | a.wi' +
      'th(100,big?1n:1)'#10'1133 !! TypeError: Cannot convert 1 to a BigInt | a.with(0,big?1:1n)'#10'1134 BigInt' +
      '64Array[1,0]'#10'1135 BigInt64Array[-1,-9223372036854775808]'#10'1136 BigInt64Array[1,0]'#10'1137 8'#10'1' +
      '138 3'#10'1139 3'#10'1140 false'#10'1141 false'#10'1142 -1'#10'1143 false'#10'1144 1'#10'1145 -1'#10'1146' +
      ' -1'#10'1147 BigInt64Array[300,-1,-1,-1,-9223372036854775808]'#10'1148 BigInt64Array[-1,-9223372036854775' +
      '808,-1,-1,-9223372036854775808]'#10'1149 BigInt64Array[-1,-9223372036854775808,-1,-9223372036854775808,-1' +
      ']'#10'1150 -1--9223372036854775808--1--9223372036854775808--1'#10'1151 -1,-9223372036854775808,-1,-922337' +
      '2036854775808,-1'#10'1152 -1,-9,223,372,036,854,775,808,-1,-9,223,372,036,854,775,808,-1'#10'1153 BigInt6' +
      '4Array[-2,0,-2,0,-2]'#10'1154 !! TypeError: Cannot convert 1 to a BigInt | a.map(x=>big?1:1n)'#10'1155 Bi' +
      'gInt64Array[-9223372036854775808,-9223372036854775808]'#10'1156 true'#10'1157 false'#10'1158 undefined'#10 +
      '1159 -1'#10'1160 undefined'#10'1161 -1'#10'1162 -18446744073709551619'#10'1163 -1,-9223372036854775808,-1' +
      ',-9223372036854775808,-1'#10'1164 !! TypeError: Reduce of empty array with no initial value | new K(0).re' +
      'duce(x=>x)'#10'1165 !! TypeError: Reduce of empty array with no initial value | new K(0).reduceRight(x=>x' +
      ')'#10'1166 0,-1;1,-9223372036854775808;2,-1;3,-9223372036854775808;4,-1'#10'1167 Array[0,1,2,3,4]'#10'116' +
      '8 Array[-1,-9223372036854775808,-1,-9223372036854775808,-1]'#10'1169 BigInt64Array'#10'1170 [object BigIn' +
      't64Array]'#10'1171 !! TypeError: Do not know how to serialize a BigInt | JSON.stringify(a)'#10'1172 Array' +
      '[5,40,0,8]'#10'1173 !! TypeError: 3 is not a function | a.map(3)'#10'1174 !! TypeError: undefined is not ' +
      'a function | a.forEach()'#10'1175 !! TypeError: object is not a function | a.find({})'#10'1176 !! TypeErr' +
      'or: string "x" is not a function | a.reduce(''x'')'#10'1177 !! TypeError: The comparison function must be' +
      ' either a function or undefined: 3 | a.sort(3)'#10'1178 !! TypeError: The comparison function must be eit' +
      'her a function or undefined: null | a.toSorted(null)'#10'1179 !! TypeError: Cannot convert 2 to a BigInt ' +
      '| a.set([1n,2],1)'#10'1180 !! RangeError: offset is out of bounds | a.set([],-1)'#10'1181 !! RangeError: ' +
      'offset is out of bounds | a.set([1],100)'#10'1182 !! TypeError: Cannot convert undefined or null to objec' +
      't | a.set(null)'#10'1183 undefined'#10'1184 !! RangeError: offset is out of bounds | a.set([],Infinity)'#10 +
      '1185 Array[S,S,S,S,BigInt64Array,BigInt64Array]'#10'1186 !! TypeError: Cannot mix BigInt and other types,' +
      ' use explicit conversions | {class S extends K{static get [Symbol.species](){return Uint8Array}};let s=ne' +
      'w S(4);return s.slice(1).constructor.name}'#10'1187 S'#10'1188 !! TypeError: Derived TypedArray construct' +
      'or created an array which was too small | {class S extends K{constructor(n){super(n==4?4:1)}};let s=new S' +
      '(4);return s.slice(1).constructor.name}'#10'1189 BigUint64Array[1,18446744073709551615,300,92233720368547' +
      '75808,0]'#10'1190 BigUint64Array[0,0,0]'#10'1191 BigUint64Array[1,18446744073709551615,300,92233720368547' +
      '75808,0]'#10'1192 BigUint64Array[1,18446744073709551615]'#10'1193 !! TypeError: Constructor BigUint64Arra' +
      'y requires ''new'' | K(1)'#10'1194 !! RangeError: Invalid typed array length: -1 | new K(-1)'#10'1195 !! ' +
      'RangeError: Invalid typed array length: 9007199254740992 | new K(2**53)'#10'1196 !! TypeError: Cannot con' +
      'vert a Symbol value to a number | new K(Symbol())'#10'1197 BigUint64Array[0,0,0]'#10'1198 BigUint64Array[' +
      ']'#10'1199 !! TypeError: Cannot convert a BigInt value to a number | new K(big?1n:''x'')'#10'1200 BigUint' +
      '64Array[1,18446744073709551615,300,9223372036854775808,0]'#10'1201 BigUint64Array[1,0,302,922337203685477' +
      '5811,4]'#10'1202 BigUint64Array[1,18446744073709551615,300,9223372036854775808,0]'#10'1203 !! TypeError: ' +
      'Cannot convert undefined to a BigInt | K.from({length:2})'#10'1204 !! TypeError: object null is not itera' +
      'ble (cannot read property Symbol(Symbol.iterator)) | K.from(null)'#10'1205 !! TypeError: number 3 is not ' +
      'a function | K.from([1],3)'#10'1206 !! TypeError: 3 is not a constructor | K.from.call(3,[1])'#10'1207 !!' +
      ' TypeError: %TypedArray%.from requires that the property of the first argument, items[Symbol.iterator], w' +
      'hen exists, be a function | K.from({[Symbol.iterator]:3})'#10'1208 !! TypeError: TypedArray''s constructo' +
      'r requires that the property of the first argument, items[Symbol.iterator], when exists, be a function | ' +
      'new K({[Symbol.iterator]:3})'#10'1209 !! RangeError: start offset of BigUint64Array should be a multiple ' +
      'of 8 | new K(new ArrayBuffer(16),1)'#10'1210 BigUint64Array[0]'#10'1211 BigUint64Array[0]'#10'1212 !! Ran' +
      'geError: Invalid typed array length: 100 | new K(new ArrayBuffer(16),8,100)'#10'1213 !! RangeError: Start' +
      ' offset 24 is outside the bounds of the buffer | new K(new ArrayBuffer(16),24)'#10'1214 !! RangeError: St' +
      'art offset -8 is outside the bounds of the buffer | new K(new ArrayBuffer(16),-8)'#10'1215 !! RangeError:' +
      ' byte length of BigUint64Array should be a multiple of 8 | new K(new ArrayBuffer(13))'#10'1216 BigUint64A' +
      'rray[0]'#10'1217 !! RangeError: Invalid typed array length: -1 | new K(new ArrayBuffer(16),0,-1)'#10'1218' +
      ' !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.star' +
      'tsWith(''Big'')?v:0).slice(0,4))'#10'1219 !! TypeError: Cannot mix BigInt and other types, use explicit c' +
      'onversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1220 !! TypeError: Cannot m' +
      'ix BigInt and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).sl' +
      'ice(0,4))'#10'1221 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new ' +
      'L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1222 !! TypeError: Cannot mix BigInt and other typ' +
      'es, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1223 !! T' +
      'ypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big==L.name.startsWit' +
      'h(''Big'')?v:0).slice(0,4))'#10'1224 !! TypeError: Cannot mix BigInt and other types, use explicit conver' +
      'sions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1225 !! TypeError: Cannot mix Bi' +
      'gInt and other types, use explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0' +
      ',4))'#10'1226 !! TypeError: Cannot mix BigInt and other types, use explicit conversions | new K(new L(big' +
      '==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1227 !! TypeError: Cannot mix BigInt and other types, u' +
      'se explicit conversions | new K(new L(big==L.name.startsWith(''Big'')?v:0).slice(0,4))'#10'1228 BigUint64' +
      'Array[1,18446744073709551615,300,9223372036854775808]'#10'1229 BigUint64Array[1,18446744073709551615,300,' +
      '9223372036854775808]'#10'1230 !! TypeError: Cannot mix BigInt and other types, use explicit conversions |' +
      ' {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,2n]:[1,2.5]),3);return a}'#10'1231 !! TypeError: Cannot' +
      ' mix BigInt and other types, use explicit conversions | {let a=new K(8);a.set(new L(L==BigInt64Array?[1n,' +
      '2n]:[1,2.5]),3);return a}'#10'1232 BigUint64Array[0,0,0,1,2,0,0,0]'#10'1233 BigUint64Array[0,1,300,922337' +
      '2036854775808,18446744073709551615]'#10'1234 BigUint64Array[18446744073709551615,9223372036854775808,300,' +
      '1,0]'#10'1235 BigUint64Array[18446744073709551615,9223372036854775808,300,1,0]'#10'1236 BigUint64Array[18' +
      '446744073709551615,9223372036854775808,300,1,0]'#10'1237 0'#10'1238 undefined'#10'1239 BigUint64Array[9,9' +
      '223372036854775808,300,1,0]'#10'1240 !! RangeError: Invalid typed array index | a.with(100,big?1n:1)'#10'1' +
      '241 !! TypeError: Cannot convert 1 to a BigInt | a.with(0,big?1:1n)'#10'1242 BigUint64Array[9223372036854' +
      '775808,300]'#10'1243 BigUint64Array[1,0]'#10'1244 BigUint64Array[9223372036854775808,300]'#10'1245 8'#10'1' +
      '246 -1'#10'1247 -1'#10'1248 false'#10'1249 false'#10'1250 -1'#10'1251 false'#10'1252 -1'#10'1253 -1'#10'1' +
      '254 3'#10'1255 BigUint64Array[18446744073709551615,18446744073709551615,18446744073709551615,184467440737' +
      '09551615,0]'#10'1256 BigUint64Array[18446744073709551615,0,18446744073709551615,18446744073709551615,0]'#10 +
      '1257 BigUint64Array[18446744073709551615,0,18446744073709551615,0,18446744073709551615]'#10'1258 18446744' +
      '073709551615-0-18446744073709551615-0-18446744073709551615'#10'1259 18446744073709551615,0,18446744073709' +
      '551615,0,18446744073709551615'#10'1260 18,446,744,073,709,551,615,0,18,446,744,073,709,551,615,0,18,446,7' +
      '44,073,709,551,615'#10'1261 BigUint64Array[18446744073709551614,0,18446744073709551614,0,1844674407370955' +
      '1614]'#10'1262 !! TypeError: Cannot convert 1 to a BigInt | a.map(x=>big?1:1n)'#10'1263 BigUint64Array[0,' +
      '0]'#10'1264 true'#10'1265 false'#10'1266 18446744073709551615'#10'1267 0'#10'1268 18446744073709551615'#10 +
      '1269 4'#10'1270 55340232221128654845'#10'1271 18446744073709551615,0,18446744073709551615,0,1844674407370' +
      '9551615'#10'1272 !! TypeError: Reduce of empty array with no initial value | new K(0).reduce(x=>x)'#10'12' +
      '73 !! TypeError: Reduce of empty array with no initial value | new K(0).reduceRight(x=>x)'#10'1274 0,1844' +
      '6744073709551615;1,0;2,18446744073709551615;3,0;4,18446744073709551615'#10'1275 Array[0,1,2,3,4]'#10'1276' +
      ' Array[18446744073709551615,0,18446744073709551615,0,18446744073709551615]'#10'1277 BigUint64Array'#10'12' +
      '78 [object BigUint64Array]'#10'1279 !! TypeError: Do not know how to serialize a BigInt | JSON.stringify(' +
      'a)'#10'1280 Array[5,40,0,8]'#10'1281 !! TypeError: 3 is not a function | a.map(3)'#10'1282 !! TypeError: ' +
      'undefined is not a function | a.forEach()'#10'1283 !! TypeError: object is not a function | a.find({})'#10 +
      '1284 !! TypeError: string "x" is not a function | a.reduce(''x'')'#10'1285 !! TypeError: The comparison f' +
      'unction must be either a function or undefined: 3 | a.sort(3)'#10'1286 !! TypeError: The comparison funct' +
      'ion must be either a function or undefined: null | a.toSorted(null)'#10'1287 !! TypeError: Cannot convert' +
      ' 2 to a BigInt | a.set([1n,2],1)'#10'1288 !! RangeError: offset is out of bounds | a.set([],-1)'#10'1289 ' +
      '!! RangeError: offset is out of bounds | a.set([1],100)'#10'1290 !! TypeError: Cannot convert undefined o' +
      'r null to object | a.set(null)'#10'1291 undefined'#10'1292 !! RangeError: offset is out of bounds | a.set' +
      '([],Infinity)'#10'1293 Array[S,S,S,S,BigUint64Array,BigUint64Array]'#10'1294 !! TypeError: Cannot mix Big' +
      'Int and other types, use explicit conversions | {class S extends K{static get [Symbol.species](){return U' +
      'int8Array}};let s=new S(4);return s.slice(1).constructor.name}'#10'1295 S'#10'1296 !! TypeError: Derived ' +
      'TypedArray constructor created an array which was too small | {class S extends K{constructor(n){super(n==' +
      '4?4:1)}};let s=new S(4);return s.slice(1).constructor.name}'#10'1297 !! TypeError: Method get %TypedArray' +
      '%.prototype.buffer called on incompatible receiver [object Array] | f.call([],()=>1)'#10'1298 !! TypeErro' +
      'r: Method get %TypedArray%.prototype.buffer called on incompatible receiver undefined | f.call(undefined)' +
      #10'1299 !! TypeError: Method get %TypedArray%.prototype.buffer called on incompatible receiver #<DataView' +
      '> | f.call(new DataView(new ArrayBuffer(1)))'#10'1300 !! TypeError: Method get TypedArray.prototype.byteL' +
      'ength called on incompatible receiver [object Array] | f.call([],()=>1)'#10'1301 !! TypeError: Method get' +
      ' TypedArray.prototype.byteLength called on incompatible receiver undefined | f.call(undefined)'#10'1302 !' +
      '! TypeError: Method get TypedArray.prototype.byteLength called on incompatible receiver #<DataView> | f.c' +
      'all(new DataView(new ArrayBuffer(1)))'#10'1303 !! TypeError: Method get TypedArray.prototype.byteOffset c' +
      'alled on incompatible receiver [object Array] | f.call([],()=>1)'#10'1304 !! TypeError: Method get TypedA' +
      'rray.prototype.byteOffset called on incompatible receiver undefined | f.call(undefined)'#10'1305 !! TypeE' +
      'rror: Method get TypedArray.prototype.byteOffset called on incompatible receiver #<DataView> | f.call(new' +
      ' DataView(new ArrayBuffer(1)))'#10'1306 !! TypeError: Method get TypedArray.prototype.length called on in' +
      'compatible receiver [object Array] | f.call([],()=>1)'#10'1307 !! TypeError: Method get TypedArray.protot' +
      'ype.length called on incompatible receiver undefined | f.call(undefined)'#10'1308 !! TypeError: Method ge' +
      't TypedArray.prototype.length called on incompatible receiver #<DataView> | f.call(new DataView(new Array' +
      'Buffer(1)))'#10'1309 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1310 !! TypeError: t' +
      'his is not a typed array. | f.call(undefined)'#10'1311 !! TypeError: this is not a typed array. | f.call(' +
      'new DataView(new ArrayBuffer(1)))'#10'1312 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10 +
      '1313 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1314 !! TypeError: this is not a ty' +
      'ped array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1315 !! TypeError: this is not a typed array. |' +
      ' f.call([],()=>1)'#10'1316 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1317 !! TypeE' +
      'rror: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1318 !! TypeError: Method' +
      ' %TypedArray%.prototype.at called on incompatible receiver [object Array] | f.call([],()=>1)'#10'1319 !! ' +
      'TypeError: Method %TypedArray%.prototype.at called on incompatible receiver undefined | f.call(undefined)' +
      #10'1320 !! TypeError: Method %TypedArray%.prototype.at called on incompatible receiver #<DataView> | f.ca' +
      'll(new DataView(new ArrayBuffer(1)))'#10'1321 !! TypeError: this is not a typed array. | f.call([],()=>1)' +
      #10'1322 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1323 !! TypeError: this is not a' +
      ' typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1324 !! TypeError: this is not a typed array' +
      '. | f.call([],()=>1)'#10'1325 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1326 !! Ty' +
      'peError: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1327 !! TypeError: thi' +
      's is not a typed array. | f.call([],()=>1)'#10'1328 !! TypeError: this is not a typed array. | f.call(und' +
      'efined)'#10'1329 !! TypeError: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1' +
      '330 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1331 !! TypeError: this is not a type' +
      'd array. | f.call(undefined)'#10'1332 !! TypeError: this is not a typed array. | f.call(new DataView(new ' +
      'ArrayBuffer(1)))'#10'1333 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1334 !! TypeErr' +
      'or: this is not a typed array. | f.call(undefined)'#10'1335 !! TypeError: this is not a typed array. | f.' +
      'call(new DataView(new ArrayBuffer(1)))'#10'1336 !! TypeError: this is not a typed array. | f.call([],()=>' +
      '1)'#10'1337 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1338 !! TypeError: this is n' +
      'ot a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1339 !! TypeError: this is not a typed a' +
      'rray. | f.call([],()=>1)'#10'1340 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1341 !' +
      '! TypeError: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1342 !! TypeError:' +
      ' this is not a typed array. | f.call([],()=>1)'#10'1343 !! TypeError: this is not a typed array. | f.call' +
      '(undefined)'#10'1344 !! TypeError: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10 +
      '1345 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1346 !! TypeError: this is not a typ' +
      'ed array. | f.call(undefined)'#10'1347 !! TypeError: this is not a typed array. | f.call(new DataView(new' +
      ' ArrayBuffer(1)))'#10'1348 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1349 !! TypeEr' +
      'ror: this is not a typed array. | f.call(undefined)'#10'1350 !! TypeError: this is not a typed array. | f' +
      '.call(new DataView(new ArrayBuffer(1)))'#10'1351 !! TypeError: this is not a typed array. | f.call([],()=' +
      '>1)'#10'1352 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1353 !! TypeError: this is ' +
      'not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1354 !! TypeError: Method %TypedArray%.' +
      'prototype.join called on incompatible receiver [object Array] | f.call([],()=>1)'#10'1355 !! TypeError: M' +
      'ethod %TypedArray%.prototype.join called on incompatible receiver undefined | f.call(undefined)'#10'1356 ' +
      '!! TypeError: Method %TypedArray%.prototype.join called on incompatible receiver #<DataView> | f.call(new' +
      ' DataView(new ArrayBuffer(1)))'#10'1357 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1' +
      '358 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1359 !! TypeError: this is not a typ' +
      'ed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1360 !! TypeError: this is not a typed array. | ' +
      'f.call([],()=>1)'#10'1361 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1362 !! TypeEr' +
      'ror: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1363 !! TypeError: this is' +
      ' not a typed array. | f.call([],()=>1)'#10'1364 !! TypeError: this is not a typed array. | f.call(undefin' +
      'ed)'#10'1365 !! TypeError: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1366' +
      ' !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1367 !! TypeError: this is not a typed a' +
      'rray. | f.call(undefined)'#10'1368 !! TypeError: this is not a typed array. | f.call(new DataView(new Arr' +
      'ayBuffer(1)))'#10'1369 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1370 !! TypeError:' +
      ' this is not a typed array. | f.call(undefined)'#10'1371 !! TypeError: this is not a typed array. | f.cal' +
      'l(new DataView(new ArrayBuffer(1)))'#10'1372 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10 +
      '1373 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1374 !! TypeError: this is not a ty' +
      'ped array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1375 !! TypeError: Method %TypedArray%.prototyp' +
      'e.slice called on incompatible receiver [object Array] | f.call([],()=>1)'#10'1376 !! TypeError: Method %' +
      'TypedArray%.prototype.slice called on incompatible receiver undefined | f.call(undefined)'#10'1377 !! Typ' +
      'eError: Method %TypedArray%.prototype.slice called on incompatible receiver #<DataView> | f.call(new Data' +
      'View(new ArrayBuffer(1)))'#10'1378 !! TypeError: this is not a typed array. | f.call([],()=>1)'#10'1379 !' +
      '! TypeError: this is not a typed array. | f.call(undefined)'#10'1380 !! TypeError: this is not a typed ar' +
      'ray. | f.call(new DataView(new ArrayBuffer(1)))'#10'1381 !! TypeError: Method %TypedArray%.prototype.sort' +
      ' called on incompatible receiver [object Array] | f.call([],()=>1)'#10'1382 !! TypeError: Method %TypedAr' +
      'ray%.prototype.sort called on incompatible receiver undefined | f.call(undefined)'#10'1383 !! TypeError: ' +
      'Method %TypedArray%.prototype.sort called on incompatible receiver #<DataView> | f.call(new DataView(new ' +
      'ArrayBuffer(1)))'#10'1384 !! TypeError: Method %TypedArray%.prototype.subarray called on incompatible rec' +
      'eiver [object Array] | f.call([],()=>1)'#10'1385 !! TypeError: Method %TypedArray%.prototype.subarray cal' +
      'led on incompatible receiver undefined | f.call(undefined)'#10'1386 !! TypeError: Method %TypedArray%.pro' +
      'totype.subarray called on incompatible receiver #<DataView> | f.call(new DataView(new ArrayBuffer(1)))'#10 +
      '1387 !! TypeError: Method %TypedArray%.prototype.toReversed called on incompatible receiver [object Array' +
      '] | f.call([],()=>1)'#10'1388 !! TypeError: Method %TypedArray%.prototype.toReversed called on incompatib' +
      'le receiver undefined | f.call(undefined)'#10'1389 !! TypeError: Method %TypedArray%.prototype.toReversed' +
      ' called on incompatible receiver #<DataView> | f.call(new DataView(new ArrayBuffer(1)))'#10'1390 !! TypeE' +
      'rror: Method %TypedArray%.prototype.toSorted called on incompatible receiver [object Array] | f.call([],(' +
      ')=>1)'#10'1391 !! TypeError: Method %TypedArray%.prototype.toSorted called on incompatible receiver undef' +
      'ined | f.call(undefined)'#10'1392 !! TypeError: Method %TypedArray%.prototype.toSorted called on incompat' +
      'ible receiver #<DataView> | f.call(new DataView(new ArrayBuffer(1)))'#10'1393 !! TypeError: this is not a' +
      ' typed array. | f.call([],()=>1)'#10'1394 !! TypeError: this is not a typed array. | f.call(undefined)'#10 +
      '1395 !! TypeError: this is not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1396 !! Type' +
      'Error: Method %TypedArray%.prototype.toLocaleString called on incompatible receiver [object Array] | f.ca' +
      'll([],()=>1)'#10'1397 !! TypeError: Method %TypedArray%.prototype.toLocaleString called on incompatible r' +
      'eceiver undefined | f.call(undefined)'#10'1398 !! TypeError: Method %TypedArray%.prototype.toLocaleString' +
      ' called on incompatible receiver #<DataView> | f.call(new DataView(new ArrayBuffer(1)))'#10'1399 undefine' +
      'd'#10'1400 undefined'#10'1401 undefined'#10'1402 !! TypeError: this is not a typed array. | f.call([],()=' +
      '>1)'#10'1403 !! TypeError: this is not a typed array. | f.call(undefined)'#10'1404 !! TypeError: this is ' +
      'not a typed array. | f.call(new DataView(new ArrayBuffer(1)))'#10'1405 !! TypeError: Abstract class Typed' +
      'Array not directly constructable | TA()'#10'1406 !! TypeError: Abstract class TypedArray not directly con' +
      'structable | new TA()'#10'1407 !! TypeError: Abstract class TypedArray not directly constructable | TA.fr' +
      'om([1])'#10'1408 !! TypeError: Abstract class TypedArray not directly constructable | TA.of(1)'#10'1409 !' +
      '! TypeError: Method %TypedArray%.of called on incompatible receiver [object Array] | TA.of.call(Array,1)'#10 +
      '1410 !! TypeError: Method %TypedArray%.from called on incompatible receiver [object Number] | TA.from.cal' +
      'l(Object,[1])'#10'1411 !! TypeError: Derived TypedArray constructor created an array which was too small ' +
      '| TA.of.call(function(){return new Uint8Array(1)},1,2)'#10'1412 [object ArrayBuffer]'#10'1413 0'#10'1414 ' +
      '0'#10'1415 0'#10'1416 !! TypeError: Cannot perform %TypedArray%.prototype.entries on a detached or out-of' +
      '-bounds ArrayBuffer | f.call(d,()=>1)'#10'1417 !! TypeError: Cannot perform %TypedArray%.prototype.keys o' +
      'n a detached ArrayBuffer | f.call(d,()=>1)'#10'1418 !! TypeError: Cannot perform %TypedArray%.prototype.v' +
      'alues on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1419 !! TypeError: Cannot perform ' +
      '%TypedArray%.prototype.at on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1420 !! TypeEr' +
      'ror: Cannot perform %TypedArray%.prototype.copyWithin on a detached or out-of-bounds ArrayBuffer | f.call' +
      '(d,()=>1)'#10'1421 !! TypeError: Cannot perform %TypedArray%.prototype.every on a detached or out-of-boun' +
      'ds ArrayBuffer | f.call(d,()=>1)'#10'1422 !! TypeError: Cannot perform %TypedArray%.prototype.fill on a d' +
      'etached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1423 !! TypeError: Cannot perform %TypedArray%' +
      '.prototype.filter on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1424 !! TypeError: Can' +
      'not perform %TypedArray%.prototype.find on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1' +
      '425 !! TypeError: Cannot perform %TypedArray%.prototype.findIndex on a detached or out-of-bounds ArrayBuf' +
      'fer | f.call(d,()=>1)'#10'1426 !! TypeError: Cannot perform %TypedArray%.prototype.findLast on a detached' +
      ' or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1427 !! TypeError: Cannot perform %TypedArray%.protot' +
      'ype.findIndexLast on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1428 !! TypeError: Can' +
      'not perform %TypedArray%.prototype.forEach on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10 +
      '1429 !! TypeError: Cannot perform %TypedArray%.prototype.includes on a detached or out-of-bounds ArrayBuf' +
      'fer | f.call(d,()=>1)'#10'1430 !! TypeError: Cannot perform %TypedArray%.prototype.indexOf on a detached ' +
      'or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1431 !! TypeError: Cannot perform %TypedArray%.prototy' +
      'pe.join on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1432 !! TypeError: Cannot perfor' +
      'm %TypedArray%.prototype.lastIndexOf on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'143' +
      '3 !! TypeError: Cannot perform %TypedArray%.prototype.map on a detached or out-of-bounds ArrayBuffer | f.' +
      'call(d,()=>1)'#10'1434 !! TypeError: Cannot perform %TypedArray%.prototype.reverse on a detached or out-o' +
      'f-bounds ArrayBuffer | f.call(d,()=>1)'#10'1435 !! TypeError: Cannot perform %TypedArray%.prototype.reduc' +
      'e on a detached ArrayBuffer | f.call(d,()=>1)'#10'1436 !! TypeError: Cannot perform %TypedArray%.prototyp' +
      'e.reduceRight on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1437 !! TypeError: Cannot ' +
      'perform %TypedArray%.prototype.set on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1438 ' +
      '!! TypeError: Cannot perform %TypedArray%.prototype.slice on a detached or out-of-bounds ArrayBuffer | f.' +
      'call(d,()=>1)'#10'1439 !! TypeError: Cannot perform %TypedArray%.prototype.some on a detached or out-of-b' +
      'ounds ArrayBuffer | f.call(d,()=>1)'#10'1440 !! TypeError: Cannot perform %TypedArray%.prototype.sort on ' +
      'a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1441 !! TypeError: Cannot perform Construct' +
      ' on a detached ArrayBuffer | f.call(d,()=>1)'#10'1442 !! TypeError: Cannot perform %TypedArray%.prototype' +
      '.toReversed on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1443 !! TypeError: Cannot pe' +
      'rform %TypedArray%.prototype.toSorted on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'14' +
      '44 !! TypeError: Cannot perform %TypedArray%.prototype.with on a detached or out-of-bounds ArrayBuffer | ' +
      'f.call(d,()=>1)'#10'1445 !! TypeError: Cannot perform %TypedArray%.prototype.toLocaleString on a detached' +
      ' or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1446 !! TypeError: Cannot perform %TypedArray%.protot' +
      'ype.join on a detached or out-of-bounds ArrayBuffer | f.call(d,()=>1)'#10'1447 Uint8Array'#10'1448 !! Typ' +
      'eError: Cannot perform %TypedArray%.prototype.values on a detached or out-of-bounds ArrayBuffer | f.call(' +
      'd,()=>1)'#10'1449 undefined'#10'1450 1'#10'1451 Array[]'#10'1452 !! TypeError: Cannot perform Construct o' +
      'n a detached or out-of-bounds ArrayBuffer | new Uint8Array(d)'#10'1453 !! TypeError: Cannot perform Const' +
      'ruct on a detached ArrayBuffer | new Uint8Array(d.buffer)'#10'1454 !! TypeError: Cannot perform %TypedArr' +
      'ay%.prototype.set on a detached or out-of-bounds ArrayBuffer | new Uint8Array(2).set(d)'#10'1455 !! TypeE' +
      'rror: Cannot perform %TypedArray%.prototype.values on a detached or out-of-bounds ArrayBuffer | [...d]'#10 +
      '1456 false'#10'1457 Uint8Array[0,1,2,3]'#10'1458 Array[0,0,,]'#10'1459 !! TypeError: Cannot perform %Type' +
      'dArray%.prototype.fill on a detached ArrayBuffer | {let a=new Uint8Array(4);return a.fill({valueOf(){a.bu' +
      'ffer.transfer();return 1}})}'#10'1460 !! TypeError: Cannot perform %TypedArray%.prototype.copyWithin on a' +
      ' detached ArrayBuffer | {let a=new Uint8Array(4);return a.copyWithin(1,{valueOf(){a.buffer.transfer();ret' +
      'urn 0}})}'#10'1461 true'#10'1462 -1'#10'1463 -1'#10'1464 ---'#10'1465 !! TypeError: Cannot perform %Typed' +
      'Array%.prototype.slice on a detached or out-of-bounds ArrayBuffer | {let a=new Uint8Array(4);return a.sli' +
      'ce({valueOf(){a.buffer.transfer();return 0}})}'#10'1466 !! TypeError: Cannot perform Construct on a detac' +
      'hed ArrayBuffer | {let a=new Uint8Array(4);return a.subarray({valueOf(){a.buffer.transfer();return 0}})}'#10 +
      '1467 !! TypeError: Cannot perform %TypedArray%.prototype.join on a detached or out-of-bounds ArrayBuffer ' +
      '| {let a=new Uint8Array(4);return a.sort((x,y)=>{if(a.length)a.buffer.transfer();return 0})}'#10'1468 !! ' +
      'RangeError: Invalid typed array index | {let a=new Uint8Array(4);return a.with(0,{valueOf(){a.buffer.tran' +
      'sfer();return 0}})}'#10'1469 undefined'#10'1470 undefined'#10'1471 Array[8,16,true,|,1,2,3,4,5,6,7,8,|,5,' +
      '6,7,8,|,4,2,4,3,|,4,8]'#10'1472 Array[16,16,true,|,1,2,3,4,5,6,7,8,0,0,0,0,0,0,0,0,|,5,6,7,8,0,0,0,0,0,0,' +
      '0,0,|,4,2,4,3,|,8,16]'#10'1473 Array[5,16,true,|,1,2,3,4,5,|,5,|,0,0,0,,|,2,4]'#10'1474 Array[3,0,0,0,0,,' +
      '1]'#10'1475 !! TypeError: Cannot perform %TypedArray%.prototype.values on a detached or out-of-bounds Arr' +
      'ayBuffer | [...tail]'#10'1476 !! TypeError: Cannot perform %TypedArray%.prototype.fill on a detached or o' +
      'ut-of-bounds ArrayBuffer | tail.fill(1)'#10'1477 !! TypeError: Cannot perform %TypedArray%.prototype.at o' +
      'n a detached or out-of-bounds ArrayBuffer | fix.at(0)'#10'1478 !! TypeError: Cannot perform %TypedArray%.' +
      'prototype.copyWithin on a detached or out-of-bounds ArrayBuffer | fix.copyWithin(0,1)'#10'1479 Array[9,16' +
      ',true,|,1,2,3,0,0,0,0,0,0,|,0,0,0,0,0,|,4,2,4,3,|,4,8]'#10'1480 !! RangeError: ArrayBuffer.prototype.resi' +
      'ze: Invalid length parameter | b.resize(17)'#10'1481 !! RangeError: ArrayBuffer.prototype.resize: Invalid' +
      ' length parameter | b.resize(-1)'#10'1482 undefined'#10'1483 Array[0,16,true,|,|,-,|,0,0,0,,|,0,0]'#10'14' +
      '84 6'#10'1485 Uint8Array[0,0,0,0,0,0,0,0]'#10'1486 Uint8Array[0,7,7,7]'#10'1487 Uint8Array[7,7]'#10'1488 ' +
      '!! TypeError: Cannot perform %TypedArray%.prototype.fill out-of-bounds of the ArrayBuffer | fix.fill(7,{v' +
      'alueOf(){b.resize(4);return 1}})'#10'1489 Uint8Array[7,7,0,0,0,0,1,0]'#10'1490 !! RangeError: Invalid typ' +
      'ed array index | all.with(6,{valueOf(){b.resize(6);return 1}})'#10'1491 !! TypeError: Cannot freeze | {''' +
      'use strict'';Object.freeze(all)}'#10'1492 !! TypeError: Cannot seal array buffer views with elements | Ob' +
      'ject.seal(new Uint8Array(3))'#10'1493 false'#10'true'#10'TypeError: Cannot perform ArrayBuffer.prototype.' +
      'transfer on a detached ArrayBuffer'#10'true'#10'true'#10'TypeError: Cannot perform %TypedArray%.prototype' +
      '.map on a detached or out-of-bounds ArrayBuffer'#10'0'#10'0'#10),
    (Name: 'wide_operands';
      Source: 'for (let n of [100, 5000, 32700,33000]) {'#10'  let l=[]; for(let i=0;i<n;i++) l.push(''l''+i+''=0'');'#10 +
      '  let f=eval(`(function(p0){var x=0,${l}; x=p0|0; switch(x|0){case 0: return 1; case 1: return 2; default' +
      ': return 3} return 0})`);'#10'  print(n, f(0),f(1),f(7));'#10'}'#10'for (let n of [10, 300, 70000]) {'#10 +
      '  let l=[]; for(let i=0;i<n;i++) l.push(''l''+i+''=0'');'#10'  let f=eval(`(function(p0){var ${l},x=0, r=' +
      '[], o={a:1,get b(){return 2}}; '#10'   r.push(p0==1,p0===1,p0<2,p0>2,p0<=1,p0>=1,typeof p0==''number'',ty' +
      'peof p0==''object'',p0 in [1,2],p0 instanceof Object,[1,...r].length,/a/g.source,(()=>p0)(),new.target===' +
      'undefined,\`a\${p0}\`);'#10'   for(let k in o) r.push(k); for (let k of [1,2]) { if(k==2) continue; r.pus' +
      'h(k) }'#10'   try { null.x } catch(e) { r.push(e.message) } finally { r.push(''f'') }'#10'   class A{ #x=' +
      '1; static y=2; z(){return this.#x} [''q''+p0](){return super.toString} }'#10'   r.push(new A().z(),A.y,o.' +
      'b,delete o.a,o.a,-p0,~p0,!p0,p0**2,p0<<1,p0>>>1);'#10'   let {a,...rest}={a:1,b:2}; r.push(JSON.stringify' +
      '(rest)); switch(p0){case 0: r.push(''z'');break; case 1: r.push(''o''); break; case 2:case 3:case 4: case' +
      ' 5: r.push(''t'')}'#10'   (function(){ r.push(arguments.length,this===undefined) })(1,2,3); x+=p0; x++; r' +
      '.push(x, void 0, eval(''p0+1''));'#10'   return r})`);'#10'  print(n, f(1)); print(f(3)); print(f(''q''))' +
      ';'#10'  let g=eval(`(function*(p0){var ${l},x=0; while(x<p0){ const q=yield x; x++; if(q===5) return 7 } ' +
      '})`); print([...g(3)]); let h=g(4); h.next(); print(JSON.stringify(h.next(5)));'#10'  let as=eval(`(async' +
      ' function(p0){var ${l},x=0; for await (let v of [1,2]) { x+=v; await 0 } return x+p0})`); as(3).then(v=>p' +
      'rint(n,v));'#10'}'#10;
      Printed: '100 1 2 3'#10'5000 1 2 3'#10'32700 1 2 3'#10'33000 1 2 3'#10'10 true,true,true,false,true,true,true,false' +
      ',true,false,1,a,1,true,a1,a,b,1,Cannot read properties of null (reading ''x''),f,1,2,2,true,,-1,-2,false,' +
      '1,2,0,{"b":2},o,3,false,2,,2'#10'false,false,false,true,false,true,true,false,false,false,1,a,3,true,a3,a' +
      ',b,1,Cannot read properties of null (reading ''x''),f,1,2,2,true,,-3,-4,false,9,6,1,{"b":2},t,3,false,4,,' +
      '4'#10'false,false,false,false,false,false,false,false,false,false,1,a,q,true,aq,a,b,1,Cannot read propert' +
      'ies of null (reading ''x''),f,1,2,2,true,,NaN,-1,false,NaN,0,0,{"b":2},3,false,NaN,,q1'#10'0,1,2'#10'{"va' +
      'lue":7,"done":true}'#10'300 true,true,true,false,true,true,true,false,true,false,1,a,1,true,a1,a,b,1,Cann' +
      'ot read properties of null (reading ''x''),f,1,2,2,true,,-1,-2,false,1,2,0,{"b":2},o,3,false,2,,2'#10'fal' +
      'se,false,false,true,false,true,true,false,false,false,1,a,3,true,a3,a,b,1,Cannot read properties of null ' +
      '(reading ''x''),f,1,2,2,true,,-3,-4,false,9,6,1,{"b":2},t,3,false,4,,4'#10'false,false,false,false,false,' +
      'false,false,false,false,false,1,a,q,true,aq,a,b,1,Cannot read properties of null (reading ''x''),f,1,2,2,' +
      'true,,NaN,-1,false,NaN,0,0,{"b":2},3,false,NaN,,q1'#10'0,1,2'#10'{"value":7,"done":true}'#10'70000 true,t' +
      'rue,true,false,true,true,true,false,true,false,1,a,1,true,a1,a,b,1,Cannot read properties of null (readin' +
      'g ''x''),f,1,2,2,true,,-1,-2,false,1,2,0,{"b":2},o,3,false,2,,2'#10'false,false,false,true,false,true,tru' +
      'e,false,false,false,1,a,3,true,a3,a,b,1,Cannot read properties of null (reading ''x''),f,1,2,2,true,,-3,-' +
      '4,false,9,6,1,{"b":2},t,3,false,4,,4'#10'false,false,false,false,false,false,false,false,false,false,1,a,' +
      'q,true,aq,a,b,1,Cannot read properties of null (reading ''x''),f,1,2,2,true,,NaN,-1,false,NaN,0,0,{"b":2}' +
      ',3,false,NaN,,q1'#10'0,1,2'#10'{"value":7,"done":true}'#10'10 6'#10'300 6'#10'70000 6'#10));
