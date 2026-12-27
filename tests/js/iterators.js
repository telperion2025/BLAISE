function t(...fs){for(let f of fs)try{let r=f();print(String(f).slice(0,90),typeof r=='string'?r:JSON.stringify(r))}catch(e){print(String(f).slice(0,90),e)}}
function* g(n=3){try{for(let i=0;i<n;i++){let x=yield i;if(x)print('got',x)}return 'end'}catch(e){print('caught',e);yield 'c'}finally{print('finally')}}
t(()=>[...g()],()=>{let i=g();return [i.next(),i.next('a'),i.return(7),i.next()]},()=>{let i=g();return [i.next(),i.throw('x'),i.next(),i.next()]},
()=>{let i=g();return [i.return(1),i.next()]},()=>{let i=g();try{i.throw(1)}catch(e){print(e)};return i.next()},()=>{let i=(function*(){i.next()})();i.next()},
()=>g.prototype.next.call({}),()=>{function*h(){let r=yield* g(2);print(r);yield* [7,8]}return [...h()]},()=>{function*h(){yield* {[Symbol.iterator](){return {next(){return {done:false,value:1}},return(v){print('ret',v);return {done:true,value:v}}}}}};let i=h();i.next();return i.return(5)},
()=>g().map(x=>x*2).toArray(),()=>g(9).filter(x=>x%2).take(3).drop(1).toArray(),()=>g(3).flatMap(x=>[x,x]).toArray(),()=>g(3).flatMap(x=>x).toArray(),
()=>g(4).reduce((a,b)=>a+b),()=>g(0).reduce((a,b)=>a+b),()=>g(4).reduce((a,b)=>a+b,'s'),()=>g(3).some(x=>x==1),()=>g(3).every(x=>x<1),()=>g(3).find(x=>x==1),()=>g().forEach((x,i)=>print(x,i)),
()=>g().map(),()=>g().take(-1),()=>g().take(NaN),()=>g().take(0).next(),()=>g().map(x=>{throw 'm'}).next(),
()=>Iterator.from('abc').toArray(),()=>Iterator.from({next(){return {done:true}}}).toArray(),()=>Iterator.from(5),()=>Iterator(),()=>new Iterator,()=>new (class extends Iterator{}) instanceof Iterator,
()=>Iterator.concat([1,2],g(2),'x').toArray(),()=>Iterator.concat([1,2],new String('ab')).toArray(),()=>{let i=g().map(x=>x);i.next();return [i.return(),i.next()]},
()=>{let i=Iterator.concat([1,2]);return [i.return(),i.next()]},()=>{Iterator.prototype.constructor=1},()=>{let o=Object.create(Iterator.prototype);o[Symbol.toStringTag]='q';return String(o)},
()=>Iterator.prototype[Symbol.toStringTag],()=>Reflect.ownKeys(Iterator.prototype).map(String),()=>Reflect.ownKeys(Iterator),()=>Reflect.ownKeys(Object.getPrototypeOf(g.prototype)).map(String),
()=>{let i=g().map(x=>x);return String(i)},()=>g()[Symbol.dispose](),()=>JSON.stringify(Object.getOwnPropertyDescriptor(Iterator.prototype,'constructor')),
()=>{let [a,,b]=g(5);return [a,b]},()=>{for(let x of g(5)){if(x==1)break}},()=>{let i;i=g().map(()=>i.next());i.next()},()=>{let i=g().take(3);return Object.getPrototypeOf(i).next.call(1)});
