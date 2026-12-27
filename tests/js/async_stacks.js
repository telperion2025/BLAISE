async function a1(){ await 1; return new Error('a1').stack } async function a2(){ return await a1() } async function a3(){ return await a2() }
a3().then(print);
(async function(){ await Promise.all([1, a3x()]) })().catch(e=>print(e.stack));
async function a3x(){ await 1; throw new Error('in all') }
(async function f(){ await Promise.any([1, 2, (async function g(){ await 1; print(new Error('in any').stack) })()]) })();
(async function f(){ await Promise.allSettled([(async function g(){ await 1; print(new Error('in settled').stack) })()]) })();
async function* ag(){ await 1; yield new Error('ag').stack; yield* ag2() } async function* ag2(){ await 2; yield new Error('ag2').stack }
(async function loop(){ for await (const x of ag()) print(x) })();
Promise.resolve(1).then(function t(){ print(new Error('then').stack) }).then(()=>{ throw new Error('x') }).catch(e=>print(e.stack));
class K { async m(){ await 0; print(new Error('m').stack) } } (async()=>{ await new K().m() })();
(async function(){ await a1().then(x=>{print(new Error('chain').stack)}) })();
(async function(){ await new Promise(r=>r(a1())) })();
