# Milestone 5: the network

Pages, pictures and scripts come over the network: HTTP and TLS, cookies, and a cache. It is reached when 50 chosen public sites load and can be read.

| Part | State |
| --- | --- |
| Hashes, ciphers, curves and signatures, after BoringSSL | done: SHA-1 and SHA-2, HMAC, HKDF, AES-GCM, ChaCha20-Poly1305, X25519, ML-KEM-768, P-256, P-384, P-521, RSA |
| Certificates: reading them, and who may be trusted | done: finding a path to one of Chrome's 104 roots, with all of BoringSSL's and NIST's cases; names of hosts; public suffixes |
| TLS 1.3 and 1.2 | to come |
| Connections on Linux and GIOCONDA, names of hosts, proxies | to come |
| HTTP/1.1 and HTTP/2, with gzip, brotli and zstd | to come |
| Cookies with public suffixes, and a cache | to come |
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
