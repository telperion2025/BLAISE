let a=[5,3,1,,2]; print(a, a.length); a.sort(); print(a, 4 in a);
print([1,2,3].map(x=>x*2), [1,[2,[3,[4]]]].flat(Infinity), [3,1,2].toSorted((a,b)=>b-a));
for (let x of [1,2,3]) print(x); print([...'a'.constructor===undefined?[1]:[2], ...[4,5]]);
let c=[]; c[5]=1; print(c); c.length=2; print(c.length, c); 
let q=[]; for (let i=0;i<100;i++) q.push((i*7919)%101); let n=0; q.sort((x,y)=>{n++; return x-y}); print(q, n);
print([1,2,3,4].splice(1,2), [1,2,3].concat(4,[5,[6]]), [1,2,3].reverse(), [1,2,3].fill(7,1), Array.from({length:3},(v,i)=>i*i), Array.of(7,8));
print([1,2,3].shift(), [1,2].unshift(0), [1,2,3,4,5].copyWithin(0,3), [1,2,3].indexOf(3), [1,NaN].includes(NaN));
let r=[1]; r.push(r); print(r); print(Array(3).join('-'), new Array(3).length); try { new Array(-1) } catch(e) { print(e) }
print([1,2,3,4].reduce((a,b)=>a+b), [1,2,3].reduceRight((a,b)=>a+'-'+b), Object.keys(Array.prototype).length, [3,2,1].toString());
print(Reflect===undefined)
