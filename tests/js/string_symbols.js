for (const [n,s] of [['split','split'],['replace','replace'],['match','match'],['matchAll','matchAll'],['search','search'],['replaceAll','replace']]) { const S=Symbol[s]; Object.defineProperty(Number.prototype,S,{configurable:true,get(){print('got',n);return ()=>'called'}}); print(n, 'a1b'[n](1)); }
print(Object.getOwnPropertyDescriptor(String.prototype,'length').writable, JSON.stringify(Object.getOwnPropertyDescriptor(new String('ab'),'length')), 'I'.toLocaleLowerCase('tr'), 'I'.toLocaleLowerCase(['tr']));
try { 'I'.toLocaleLowerCase('xx-invalid-----') } catch(e) { print(e) } try { 'I'.toLocaleLowerCase(3) } catch(e) { print(e) }
print(['b','a','B','A','á','é','e','z','Z','_','1','-',' '].sort((a,b)=>a.localeCompare(b)).join('|'));
