for (let n of [100, 5000, 32700,33000]) {
  let l=[]; for(let i=0;i<n;i++) l.push('l'+i+'=0');
  let f=eval(`(function(p0){var x=0,${l}; x=p0|0; switch(x|0){case 0: return 1; case 1: return 2; default: return 3} return 0})`);
  print(n, f(0),f(1),f(7));
}
for (let n of [10, 300, 70000]) {
  let l=[]; for(let i=0;i<n;i++) l.push('l'+i+'=0');
  let f=eval(`(function(p0){var ${l},x=0, r=[], o={a:1,get b(){return 2}}; 
   r.push(p0==1,p0===1,p0<2,p0>2,p0<=1,p0>=1,typeof p0=='number',typeof p0=='object',p0 in [1,2],p0 instanceof Object,[1,...r].length,/a/g.source,(()=>p0)(),new.target===undefined,\`a\${p0}\`);
   for(let k in o) r.push(k); for (let k of [1,2]) { if(k==2) continue; r.push(k) }
   try { null.x } catch(e) { r.push(e.message) } finally { r.push('f') }
   class A{ #x=1; static y=2; z(){return this.#x} ['q'+p0](){return super.toString} }
   r.push(new A().z(),A.y,o.b,delete o.a,o.a,-p0,~p0,!p0,p0**2,p0<<1,p0>>>1);
   let {a,...rest}={a:1,b:2}; r.push(JSON.stringify(rest)); switch(p0){case 0: r.push('z');break; case 1: r.push('o'); break; case 2:case 3:case 4: case 5: r.push('t')}
   (function(){ r.push(arguments.length,this===undefined) })(1,2,3); x+=p0; x++; r.push(x, void 0, eval('p0+1'));
   return r})`);
  print(n, f(1)); print(f(3)); print(f('q'));
  let g=eval(`(function*(p0){var ${l},x=0; while(x<p0){ const q=yield x; x++; if(q===5) return 7 } })`); print([...g(3)]); let h=g(4); h.next(); print(JSON.stringify(h.next(5)));
  let as=eval(`(async function(p0){var ${l},x=0; for await (let v of [1,2]) { x+=v; await 0 } return x+p0})`); as(3).then(v=>print(n,v));
}
