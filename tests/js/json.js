function t(f){try{let r=f();print(String(f).slice(0,70),typeof r=='string'?r:JSON.stringify(r))}catch(e){print(String(f).slice(0,70),e)}}
for(let s of ['','{','[','[1','[1,','{"a"','{"a":','{"a":1','{"a":1,','{a:1}','tru','trux','nul','01','-','-x','1.','1.x','1e','1e+','"abc','"\\x"','"\\u12g4"','"\n"','undefined','NaN','[object Object]','hello world this is long text','[1,2,3,4,5,6,7,8,9,10,x,11,12,13,14,15,16]','[1,2,3,4,5,6,7,8,9,10,11,12,13x','1 2','{"a":1 "b"}','[1 2]','\n\n  x','"a" "b"',' "\\','[1,"a" "b"]','\u1234'])
 t(()=>JSON.parse(s));
t(()=>JSON.parse(' {"a":[1,2.5,-0,1e3,true,false,null,"x\\u0041\\n"],"__proto__":3,"2":1,"1":2,"a":[7]} '));
t(()=>Object.is(JSON.parse('-0'),-0));
t(()=>JSON.parse('[1,2,{"a":3.0,"b":[]}]',function(k,v,c){print(k,JSON.stringify(this),JSON.stringify(c));return v}));
t(()=>JSON.parse('[1,2,3]',function(k,v,c){if(k==1)return undefined; if(k==0)this[2]=9;print(k,JSON.stringify(c));return v}));
let o={a:1,b:'x"\\\n\u0001\ud800',c:[1,,undefined,()=>1,Symbol()],d:undefined,e:0,f:new Number(3),g:new String('s'),h:new Boolean(false),i:NaN,j:-0,k:{},l:[]};
t(()=>JSON.stringify(o));
t(()=>JSON.stringify(o,null,2));
t(()=>JSON.stringify(o,null,'--------------'));
t(()=>JSON.stringify(o,['a','c','a',1,new String('g')],1));
t(()=>JSON.stringify(o,function(k,v){print(k,this===o);return typeof v=='number'?v+1:v}));
t(()=>JSON.stringify({toJSON(k){return [k]}}));
t(()=>JSON.stringify({x:{toJSON(k){return [k]}},y:1n}));
t(()=>JSON.stringify(Symbol()));
t(()=>JSON.stringify());
t(()=>JSON.stringify(new Proxy([1,2],{})));
t(()=>JSON.stringify(new Proxy({a:1},{})));
class Foo{};
t(()=>{let x={};x.x=x;JSON.stringify(x)});
t(()=>{let x=new Foo;x.y=[1,{z:x}];JSON.stringify(x)});
t(()=>{let x=new Foo;x.y=[1,{z:{q:{r:x}}}];JSON.stringify([x])});
t(()=>JSON.rawJSON('"a"'));t(()=>JSON.stringify({a:JSON.rawJSON('123456789012345678901234567890')}));
for(let s of ['','{}',' 1','1 ','tru','[]','1x'])t(()=>JSON.rawJSON(s));
t(()=>Object.isFrozen(JSON.rawJSON('1')));t(()=>JSON.isRawJSON(JSON.rawJSON('1')));
print(Object.getOwnPropertyNames(JSON),JSON[Symbol.toStringTag]);
