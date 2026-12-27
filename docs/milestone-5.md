# Milestone 5: the network

Pages, pictures and scripts come over the network: HTTP and TLS, cookies, and a cache. It is reached when 50 chosen public sites load and can be read.

| Part | State |
| --- | --- |
| Hashes, ciphers, curves and signatures, after BoringSSL | done: SHA-1 and SHA-2, HMAC, HKDF, AES-GCM, ChaCha20-Poly1305, X25519, ML-KEM-768, P-256, P-384, P-521, RSA |
| Certificates: reading them, and who may be trusted | done: finding a path to one of Chrome's 104 roots, with all of BoringSSL's and NIST's cases; names of hosts; public suffixes |
| TLS 1.3 and 1.2 | done, as the client: all 500 cases of BoringSSL's test server that are about what is here |
| Connections on Linux and GIOCONDA, names of hosts, proxies | done |
| HTTP/1.1 and HTTP/2, with gzip, brotli and zstd | HTTP/1.1 and HTTP/2 are done; packed content is to come |
| Cookies with public suffixes, and a cache | cookies are done, and 757 of 799 web platform tests for them pass; the cache is to come |
| Loading without holding up the page | to come |
| WebSockets | to come |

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

## Above 2 GB

Objects of JavaScript have addresses of 32 bits. GIOCONDA gives out memory above 2 GB, where such an address is a negative number if it is taken for a signed one, and one place in the compiler did so. The platform for Linux now begins just below 2 GB, so every test there has objects on both sides.
