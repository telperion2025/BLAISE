function j(o){return JSON.stringify(o)}
function f(a,b,c){ return arguments }
var a=f(1,2,3); print(Object.keys(a), Object.getOwnPropertyNames(a)); for (var i in a) print(i);
print(j(Object.entries(a)), j(Object.values(a)), j(Object.getOwnPropertyDescriptors(a)));
(function(x){ arguments[10]=0; var r=[]; for (var p in arguments) r.push(p); print(r, Object.keys(arguments), j(arguments)) })(0);
(function(x,y,z){ delete arguments[1]; print(j(arguments), Object.keys(arguments)); y=5; arguments[1]=7; print(y, j(arguments)); x=9; print(arguments[0]); arguments[0]=3; print(x) })(1,2,3);
(function(x){ Object.defineProperty(arguments,'0',{value:10,configurable:false}); print(j(Object.getOwnPropertyDescriptor(arguments,'0')), x); arguments[0]=1; print(x, j(Object.getOwnPropertyDescriptor(arguments,'0'))) })(1);
(function(x){ Object.defineProperty(arguments,'0',{value:10,writable:false}); x=4; print(arguments[0],x, j(Object.getOwnPropertyDescriptor(arguments,'0'))); })(1);
(function(x){ Object.defineProperty(arguments,'0',{enumerable:false}); x=4; print(arguments[0],x, j(Object.getOwnPropertyDescriptor(arguments,'0')), Object.keys(arguments)); })(1);
(function(x){ Object.defineProperty(arguments,'0',{get(){return 7}}); x=4; print(arguments[0],x, Object.keys(arguments)); })(1);
(function(x,y){ Object.freeze(arguments); x=4; print(arguments[0],x, Object.isFrozen(arguments), j(Object.getOwnPropertyDescriptors(arguments))); })(1,2);
(function(x,y){ Object.seal(arguments); x=4; print(arguments[0],x, Object.isSealed(arguments), j(Object.getOwnPropertyDescriptors(arguments))); })(1,2);
(function(x,y){ Object.preventExtensions(arguments); x=4; arguments[5]=1; print(arguments[0],x, Object.isSealed(arguments), j(Object.getOwnPropertyDescriptors(arguments))); })(1,2);
(function(x,y){ arguments.length=1; print([].concat(arguments).length, Array.from(arguments), [...arguments]); arguments[Symbol.isConcatSpreadable]=true; print(j([].concat(arguments))); arguments.length=5; print(j([0].concat(arguments,[1]))); })(1,2,3);
(function(x,y){ print([].slice.call(arguments,1), [].reverse.call(arguments), x, y, [].shift.call(arguments), arguments.length, x, y, [].push.call(arguments, 8), j(arguments), [].splice.call(arguments,0,1), j(arguments),x,y,[].sort.call(arguments)[0], [].indexOf.call(arguments,8),[].includes.call(arguments,undefined)); })(1,2,3);
(function(x){ x=2; print(arguments.length, j(arguments), 0 in arguments, 1 in arguments, arguments.hasOwnProperty(0)) })();
var arr=[]; Object.defineProperty(arr,'length',{value:3,writable:false}); function st(a,i,v){a[i]=v} st(arr,3,1); st(arr,0,1); print(arr.length, j(arr)); st("x",0,0); st(arr,3,1); st(arr,0,2);print(j(arr)); 
(function(){'use strict'; try{ arr[3]=1 }catch(e){print(e)} try{ arr.push(1) }catch(e){print(e)} try{ Array.prototype.push.call(arr)}catch(e){print(e)} })();
var g=Object.getPrototypeOf(function*(){}); print(j(Object.getOwnPropertyDescriptor(g,'constructor'))); print(j(Object.getOwnPropertyDescriptor(Object.getPrototypeOf(async function*(){}),'constructor')),j(Object.getOwnPropertyDescriptor(Object.getPrototypeOf(async function(){}),'constructor')),j(Object.getOwnPropertyDescriptor(g.prototype,'constructor').writable));
var ct=0; "ABC".replace(/(.)/g, function(m){ print(RegExp.lastMatch, RegExp.$1, RegExp.leftContext, ++ct) }); "xyz".replace(/y/, function(m){ /q/.exec('q'); print(RegExp.lastMatch, RegExp.leftContext) }); print(RegExp.lastMatch);
print(['1'].map((x)=>x).length, 'I'.toLocaleLowerCase('tr'), 'i'.toLocaleUpperCase('tr'), 'İ'.toLowerCase().length); try{ 'x'.toLocaleUpperCase('invalid locale') } catch(e){print(e)} try{ 'x'.toLocaleUpperCase(5) } catch(e){print(e)}
try { [].concat.call(1) ; var q=[1],w=[]; q.__defineGetter__(0,function(){ w.length=0xffffffff}); print(q.concat(w).length) }catch(e){print(e)}
try { new DataView(new ArrayBuffer(64),0,{valueOf(){return 3}}); let ab=new ArrayBuffer(64); new DataView(ab,0,{valueOf(){ab.transfer(); return 3}}) }catch(e){print(e)}
var d=Object.getOwnPropertyDescriptor(Function.prototype,"arguments"),c=Object.getOwnPropertyDescriptor(Function.prototype,"caller"); print(d.get===d.set,d.get===c.get,d.get,d.set,d.get.name,d.set.name,d.get.length,d.enumerable,d.configurable,c.get.name);for(let o of [undefined,{},Math.sin,class{},function(){},()=>1,async()=>1,function*(){},{m(){}}.m,f=>1,function(){"use strict"},(function(){}).bind()]) {let r=[];for(let q of [d.get,d.set,c.get,c.set]) try{r.push(q.call(o))}catch(e){r.push(e.message.slice(0,20))} print(r.join())}
