# Milestone 5: the network

Pages, pictures and scripts come over the network: HTTP and TLS, cookies, and a cache. It is reached when 50 chosen public sites load and can be read.

| Part | State |
| --- | --- |
| Hashes, ciphers, curves and signatures, after BoringSSL | done: SHA-1 and SHA-2, HMAC, HKDF, AES-GCM, ChaCha20-Poly1305, X25519, ML-KEM-768, P-256, P-384, P-521, RSA |
| Certificates: reading them, and who may be trusted | done: finding a path to one of Chrome's 104 roots, with all of BoringSSL's and NIST's cases; names of hosts; public suffixes |
| TLS 1.3 and 1.2 | done, as the client: all 500 cases of BoringSSL's test server that are about what is here |
| Connections on Linux and GIOCONDA, names of hosts, proxies | done |
| HTTP/1.1 and HTTP/2, with gzip, brotli and zstd | done |
| Cookies with public suffixes, and a cache | done; 757 of 799 web platform tests for cookies pass |
| Loading without holding up the page | done, but for modules, imported style sheets and media, which are waited for |
| What real sites need besides | text encoders, random numbers, hashes, streams, compression and `Intl` are there |
| WebSockets | done, over HTTP/1.1 |

## Secrets

Everything is Pascal, without assembly, and works on every processor. What handles a secret never branches on it and never uses it to look something up in a table: `boringssl.internal` explains why. Each part is checked with BoringSSL's own test vectors, many of which come from Wycheproof, a collection of the mistakes that such programs have made: `tests/boringssl_unittest.pas`.

Nobody has examined this code from outside. BoringSSL's arithmetic is proved to be right in part, and this one is not. Until it has been examined, it should not guard anything that matters.

How fast it is, on one core of the computer that tests it, a server of 2.1 GHz or so:

| | |
| --- | --- |
| AES-128-GCM, AES-256-GCM | 62 and 55 MB a second |
| ChaCha20-Poly1305 | 212 MB a second |
| SHA-256 | 189 MB a second |
| A key pair of X25519, ML-KEM-768 | 0.17 and 0.13 ms |
| A key pair of P-256, P-384, P-521 | 0.4, 1.2 and 2.7 ms |

So ChaCha20 is offered first, as Chrome does on processors without instructions for AES.

## Whom to trust

A server shows a certificate, which somebody has signed, whose own certificate somebody else has signed, and so on up to one of the 104 that Chrome trusts. `boringssl.pki.verify` finds such a path and checks every step of it, and `net.cert_verify_proc` adds what Chrome wants besides: the name of the host, how long a certificate may be valid, and which hashes are too weak.

What Chrome does and this does not:

- It does not look at lists of certificates that have been called back. A stolen one is good until its date.
- It does not check that a certificate is in the public logs (Certificate Transparency). Roots that Chrome trusts only for certificates logged before some day are judged by the day the certificate begins.
- It knows neither Extended Validation nor the European QWAC certificates, which only change what is shown.

## TLS

`boringssl.ssl` is the client's side of TLS 1.3 and 1.2, after BoringSSL. It neither reads nor writes any connection: it is given what has come, and gives what must be sent. So it works the same on every system.

BoringSSL has a test server, BoGo, that can make every mistake there is: `tools/bogo.sh` runs it against `tests/bogo_shim.pas`. `tests/bogo.json` lists the cases that are left out, with the reason. These are about what is not here:

- TLS 1.0 and 1.1, and the parts of 1.2 that are known to be weak: CBC, and keys exchanged with RSA. Chrome still speaks the latter two with servers that know nothing better.
- Resuming a connection. Every one agrees anew, which costs one more round trip in TLS 1.2, and a few milliseconds for the signatures.
- Certificates of the client, Encrypted Client Hello, and signatures with Ed25519 and ML-DSA, which Chrome does not accept either.

## Connections

Nothing in `net/` waits, and nothing calls back. What cannot be done yet gives `ERR_IO_PENDING`, and is asked again when something has come. `THttpNetworkSession.Poll` waits for all connections at once, for as long as the caller likes, and then moves everything as far as it goes. So one thread is enough, which suits GIOCONDA, and a page can go on being drawn between two calls. Only `blaise.platform` knows how a system makes connections.

A question gets a connection as in Chromium: one that is there already, or a new one, at most six to one host. A server that speaks HTTP/2 needs only one for all questions. When a server closes a connection that has been lying about, the question is asked again over another; when it closes a new one, that is an error.

Names are looked up in the list of hosts and then by asking the servers for names, for addresses of IPv4 and IPv6 at the same time. If IPv6 doesn't answer within a quarter of a second, IPv4 is tried beside it.

A proxy is taken from `http_proxy`, `https_proxy`, `all_proxy` and `no_proxy`, on every system.

What is not here: HTTP/3, proxies that speak SOCKS or TLS, scripts that choose a proxy, and passwords that a server asks for.

## Cookies

`net.cookie_monster` keeps them, with Chromium's rules: which hosts may set them for whom (public suffixes), `SameSite` with `Lax` as the rule for those that say nothing, `Secure`, `HttpOnly`, the prefixes `__Secure-` and `__Host-`, partitions, 180 for a host and 3,300 in all, and 400 days at most. They are in memory only, and gone when the program ends.

## Packed content

`net.filter_source_stream` unpacks what a server has packed: gzip and deflate, brotli, and zstd, also several of them one within the other. It takes the bytes as they come. Each unpacks about 200 MB a second on the computer that tests it. zstd is written after RFC 8878 and Zstandard's own decoders, and was given 60,000 damaged files, none of which did more than give an error.

## What is kept

`net.http_cache` keeps answers in memory, 64 MB at most, and lets those go first that nobody has used for longest. How long one is good, and when the server has to be asked whether it still is, follows Chromium. What the page of one site has loaded is not used for another, as the time that it takes would tell where somebody has been.

A host that has said over TLS that it wants nothing else (HSTS) is not asked without it again until the program ends. Chromium also has a long list of such hosts from the start, which is not here.

## Pages

`network.url_loader` brings pages and network together. There is one thread, so everything takes turns: when the loop of tasks has nothing to do it waits for the network, and what has come makes new tasks. A task that needs an answer says so with `FetchLater`, and runs again when it is there. In the tests there is no network, and every answer is there at once, as before.

When the text of a page comes, `blink.html_preload_scanner` looks through it and asks for all style sheets, scripts and pictures in it at once. Pictures and fonts that a style names are asked for when the page is first laid out; it is laid out again when they come.

Modules come the same way. For a script of the type `module`, and for `import()`, `blink.modulator` walks through all that is imported, asks for what is missing, and walks again when some of it has come. Only when nothing is missing does the module run. Workers still wait for theirs. What a page names with `<link rel=modulepreload>` is asked for ahead of time.

The page in an `<iframe>` is drawn as its own scripts have left it.

`performance` has marks, measures and the times of the loading of a page, and `PerformanceObserver` tells of them. What a page loads besides itself is not recorded there.

Large sites have thousands of rules in their styles, nearly all of which want something around an element that isn't there. `blink.selector_filter` finds that out without looking at the document: it keeps the names of all elements around the current one in a Bloom filter, as Chromium does. The compiler for JavaScript keeps the texts of the last eight scripts. Together these brought the time until discourse.ubuntu.com was loaded from 16 seconds down to 9.

`tests/visit.pas` opens addresses over the real network, runs their scripts, and writes what the window shows and its text into files.

## Streams

`core/streams/` has `ReadableStream`, `WritableStream` and `TransformStream` with their controllers and readers, pipes and tees, after Blink's own. Whatever waits for a promise there is a `TStreamObject`, whose method `Settled` is called with a number that says which step comes next. So sources and transformers can be written in Pascal as well: `TextDecoderStream`, `TextEncoderStream`, `CompressionStream` and `DecompressionStream` are such ones, and so are `Blob.stream()` and the `body` of requests and answers.

What passes and what does not in the web platform tests for streams, compression and encoding/streams is as in Chromium 150, but for streams that are sent with `postMessage` and tests that need WebAssembly.

What is not here: the body of an answer comes in one go when all of it is there, and a body that a script sends as a stream is read to its end first.

`tests/page_scripts_unittest.pas` runs scripts in pages, on all systems.

## Languages

`Intl` knows how people write in 260 languages. What there is to know about them is in ICU's data, and BLAISE has the very file that comes with Chromium: `tools/locales.py` takes it apart and packs it by language, 3 MB in all, and `icu.uresbund` unpacks a language when it is first needed. How a language is found, and what counts when it says nothing about something, is in `icu.uloc`.

An object of `Intl` keeps the options that it was made with, as bytes. The Pascal object that does the work is made from them when it is needed, and a few of these are remembered. So nothing has to be freed when the script forgets its object.

Numbers were compared with Chromium in 62,500 cases with many languages and options. 47 are different, and all of them on purpose: Chromium has mistakes there.

Dates are written in the 18 calendars and with the 60 or so numbering systems of ICU, alone, in parts and as ranges. `toLocaleString` of dates, numbers, arrays and `Temporal` goes the same way. 21,900 cases were compared with Chromium, chosen at random from languages, calendars, options and points in time, and all are the same. One thing was left out of the comparison: the letters that Hebrew uses as numbers are written without a mistake that Chromium makes there.

Lists, relative times ("3 days ago"), lengths of time, the names of languages, countries and currencies, and the cutting of texts into words and sentences give what Chromium gives in all of 7,150 compared lines. Chinese and Japanese are written without spaces, and the dictionary for them is not in BLAISE yet, so there the words are not the same.

Every language sorts words in its own way, and `Intl.Collator` and `localeCompare` do it with ICU's own tables: German puts ä behind a and Swedish behind z, Czech takes ch for one letter, and Chinese goes by sound or by strokes. 53,000 pairs of words in 130 languages were compared as Chromium compares them, with all options, and none came out in another way. Only the comparing is there. There are no sort keys, and no rules are read, as a page cannot ask for either.

## WebSockets

`src/net/websockets/` has the frames, the compression of messages and the talk with the server: the question in HTTP and the answer to it, messages in parts, pings, and the goodbye of both sides with its times of waiting. A connection never holds up the page. It gets its turn whenever the event loop looks after the network, and what it has heard comes to the page as tasks. A page with an open connection is not kept when the user leaves it, as in Chromium.

`tools/wpt_sockets.py` starts the server that the web platform tests bring for this. 810 of the 947 parts of `websockets/` pass with it, in pages and in workers, over plain connections and over TLS. Most of the rest asks for `WebSocketStream`, which Chromium 150 does not ship either, or for names and passwords in HTTP, which are left out.

What is not here: WebSockets over HTTP/2.

## Above 2 GB

Objects of JavaScript have addresses of 32 bits. GIOCONDA gives out memory above 2 GB, where such an address is a negative number if it is taken for a signed one, and one place in the compiler did so. The platform for Linux now begins just below 2 GB, so every test there has objects on both sides.
