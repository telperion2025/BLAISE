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
| 50 public sites | done: all load and can be read, on Linux and on GIOCONDA |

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

`net.cookie_monster` keeps them, with Chromium's rules: which hosts may set them for whom (public suffixes), `SameSite` with `Lax` as the rule for those that say nothing, `Secure`, `HttpOnly`, the prefixes `__Secure-` and `__Host-`, partitions, 180 for a host and 3,300 in all, and 400 days at most. Since milestone 6 the browser keeps those that are meant to last, see [there](milestone-6.md).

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

## 50 public sites

These were opened with `tests/visit.pas`, on Linux and on GIOCONDA for x86-64 in QEMU, and with Chromium 150 on the same day, December 27, 2026. The list was chosen from the hosts that the computer for the tests may reach, which are mostly those of open projects, so it says less about shops and newspapers. All 50 load and can be read on both systems.

The seconds are until the event `load`. QEMU imitates the processor there and takes about ten times as long. It has 256 MB of memory, which is enough for 48 of them. The other two were opened with 1 GB, as a Raspberry Pi 3 has. On 64-bit ARM five of the sites were tried, and they gave the same text. The characters are those of `innerText`, on Linux and in Chromium. The last column says how much of the first window, 800 by 600, differs in color.

| Site | Linux, s | GIOCONDA, s | Characters | in Chromium | Pixels that differ |
| --- | --- | --- | --- | --- | --- |
| pypi.org | 0.5 | 13 | 1,708 | 1,708 | 0.1 % |
| nodejs.org/en | 1.0 | 19 | 1,557 | 1,557 | 0.2 % |
| hackage.haskell.org | 0.4 | 12 | 2,845 | 2,845 | 0.0 % |
| commons.wikimedia.org/wiki/Main_Page | 3.1 | 76 | 4,698 | 4,698 | 0.0 % |
| riscosopen.org/content | 1.6 | 5 | 2,389 | 2,389 | 0.0 % |
| tuhs.org | 0.9 | 3 | 627 | 627 | 0.0 % |
| jupiter-ace.co.uk | 3.2 | 7 | 789 | 789 | 19.1 % |
| bitsavers.org | 0.7 | 3 | 7,560 | 7,560 | 0.0 % |
| bitbucket.org/product | 6.6 | 29 | 5,325 | 5,325 | 10.5 % |
| packagist.org | 0.6 | 24 | 3,835 | 3,835 | 0.1 % |
| hex.pm | 0.5 | 18 | 4,127 | 4,126 | 0.0 % |
| cpan.org | 0.3 | 3 | 1,023 | 1,023 | 5.9 % |
| pub.dev | 0.6 | 18 | 3,679 | 3,954 | 0.0 % |
| rubygems.org | 0.5 | 11 | 1,000 | 1,000 | 0.2 % |
| crates.io | 1.2 | 25 | 7,008 | 5,563 | 1.0 % |
| ubuntu.com | 10.3 | 91 | 7,833 | 7,786 | 1.6 % |
| wiki.ubuntu.com | 2.6 | 20 | 2,394 | 2,394 | 0.0 % |
| manpages.ubuntu.com | 16.1 | 13 | 1,472 | 1,472 | 9.1 % |
| packages.ubuntu.com | 15.1 | 75 | 11,658 | 11,674 | 21.8 % |
| releases.ubuntu.com | 1.6 | 6 | 1,254 | 1,254 | 0.0 % |
| documentation.ubuntu.com | 2.0 | 14 | 4,371 | 4,371 | 7.6 % |
| discourse.ubuntu.com | 7.6 | 108 (1 GB) | 5,901 | 5,901 | 0.0 % |
| cloud-images.ubuntu.com | 1.8 | 8 | 3,896 | 2,754 | 5.1 % |
| planet.ubuntu.com | 1.5 | 5 | 7,205 | 7,205 | 4.0 % |
| design.ubuntu.com | 1.8 | 9 | 2,167 | 2,167 | 6.2 % |
| search.nixos.org/packages | 0.8 | 7 | 330 | 330 | 3.7 % |
| wiki.nixos.org/wiki/NixOS_Wiki | 0.8 | 18 | 3,652 | 3,652 | 0.6 % |
| discourse.nixos.org | 4.1 | 56 | 2,272 | 2,270 | 0.2 % |
| releases.hashicorp.com | 0.5 | 1 | 6,928 | 6,928 | 2.4 % |
| plugins.gradle.org | 0.5 | 6 | 3,295 | 3,295 | 0.0 % |
| archive.apache.org/dist | 4.0 | 5 | 15,878 | 15,878 | 5.1 % |
| packages.microsoft.com | 0.4 | 1 | 2,133 | 2,133 | 7.5 % |
| dl.k8s.io | 0.3 | 3 | 33,008 | 33,008 | 17.7 % |
| repo.anaconda.com | 0.5 | 4 | 726 | 726 | 0.1 % |
| services.gradle.org/distributions | 10.5 | 91 (1 GB) | 409,129 | 409,129 | 0.0 % |
| proxy.golang.org | 0.0 | 1 | 7,071 | 7,071 | 1.2 % |
| gitlab.com/explore | 4.2 | 94 | 2,585 | 2,861 | 5.0 % |
| archive.org | 5.5 | 72 | 0 | 0 | 56.9 % |
| iso.qa.ubuntu.com | 1.9 | 17 | 1,821 | 1,821 | 0.0 % |
| keyserver.ubuntu.com | 0.5 | 4 | 89 | 89 | 2.6 % |
| autopkgtest.ubuntu.com | 1.9 | 6 | 1,356 | 1,413 | 10.0 % |
| lists.ubuntu.com | 2.0 | 10 | 21,549 | 21,549 | 0.0 % |
| kernel.ubuntu.com | 2.4 | 7 | 1,342 | 1,342 | 7.7 % |
| survey.nixos.org | 1.8 | 21 | 178 | 178 | 2.5 % |
| reproducible.nixos.org | 0.5 | 6 | 2,617 | 2,617 | 0.0 % |
| status.nixos.org | 0.6 | 4 | 1,218 | 1,218 | 16.7 % |
| cdimage.ubuntu.com | 1.4 | 6 | 1,197 | 1,197 | 0.0 % |
| irclogs.ubuntu.com | 1.7 | 6 | 1,026 | 1,026 | 0.0 % |
| changelogs.ubuntu.com | 0.8 | 2 | 679 | 679 | 0.0 % |
| releases.nixos.org | 0.4 | 3 | 497 | 497 | 0.9 % |

Where more than a few pixels differ it is mostly for one of these reasons: the page had changed between the two visits, Chromium found fonts of the system that BLAISE does not look for, or a banner came at another time. The text of archive.org is in shadow trees, which `innerText` does not enter, in Chromium neither. Many sites name hosts for counting visitors, and some for pictures, that could not be reached in either browser.

GIOCONDA's Pascal library asks the system for every piece of 32 KB or more by itself, and those of less than about 64 KB are never given back. A page like dl.k8s.io lost 330 MB that way. The platform for GIOCONDA sets `GrowHeapSize2` to 1 MB, and the same page now stays far below 256 MB.

## Above 2 GB

Objects of JavaScript have addresses of 32 bits. GIOCONDA gives out memory above 2 GB, where such an address is a negative number if it is taken for a signed one, and one place in the compiler did so. The platform for Linux now begins just below 2 GB, so every test there has objects on both sides.
