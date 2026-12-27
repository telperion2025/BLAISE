# Milestone 5: the network

Pages, pictures and scripts come over the network: HTTP and TLS, cookies, and a cache. It is reached when 50 chosen public sites load and can be read.

| Part | State |
| --- | --- |
| Hashes, ciphers, curves and signatures, after BoringSSL | done: SHA-1 and SHA-2, HMAC, HKDF, AES-GCM, ChaCha20-Poly1305, X25519, ML-KEM-768, P-256, P-384, P-521, RSA |
| Certificates: reading them, and who may be trusted | to come |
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
