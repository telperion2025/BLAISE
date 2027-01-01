#!/usr/bin/env python3
"""crypto_tests.py - make tests/crypto_data.inc, test vectors for ciphers, hashes and curves, from the BoringSSL of the
pinned Chromium, which has many of them from Wycheproof:
    tools/crypto_tests.py [--check]
With --check it only says whether they are still the same. The files are long, so they are packed, and of the longest
only some of the tests are taken: every so many, and all that have a word in them that is looked for.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import base64
import gzip
import os
import re

import generate

CRYPTO = 'crypto/'
WYCHEPROOF = 'third_party/wycheproof_testvectors/'
# what the test calls it, the file, and of how many tests one is taken
FILES = [
    ('hmac', CRYPTO + 'hmac/hmac_tests.txt', 1),
    ('hkdf_sha256', WYCHEPROOF + 'hkdf_sha256_test.txt', 1),
    ('hmac_sha384', WYCHEPROOF + 'hmac_sha384_test.txt', 1),
    ('aes_128_gcm', CRYPTO + 'cipher/test/aes_128_gcm_tests.txt', 1),
    ('aes_256_gcm', CRYPTO + 'cipher/test/aes_256_gcm_tests.txt', 1),
    ('chacha20_poly1305', CRYPTO + 'cipher/test/chacha20_poly1305_tests.txt', 1),
    ('poly1305', CRYPTO + 'poly1305/poly1305_tests.txt', 1),
    ('wycheproof_aes_gcm', WYCHEPROOF + 'aes_gcm_test.txt', 1),
    ('wycheproof_chacha20_poly1305', WYCHEPROOF + 'chacha20_poly1305_test.txt', 1),
    ('x25519', WYCHEPROOF + 'x25519_test.txt', 3),
    ('ecdh', CRYPTO + 'ecdh/ecdh_tests.txt', 3),
    ('ecdh_p256', WYCHEPROOF + 'ecdh_secp256r1_test.txt', 3),
    ('ecdsa_p256', WYCHEPROOF + 'ecdsa_secp256r1_sha256_test.txt', 2),
    ('ecdsa_p384', WYCHEPROOF + 'ecdsa_secp384r1_sha384_test.txt', 4),
    ('ecdsa_p521', WYCHEPROOF + 'ecdsa_secp521r1_sha512_test.txt', 8),
    ('rsa_2048_sha256', WYCHEPROOF + 'rsa_signature_2048_sha256_test.txt', 1),
    ('rsa_4096_sha512', WYCHEPROOF + 'rsa_signature_4096_sha512_test.txt', 6),
    ('rsa_pss_2048_sha256', WYCHEPROOF + 'rsa_pss_2048_sha256_mgf1_32_test.txt', 1),
    ('rsa_pss_3072_sha256', WYCHEPROOF + 'rsa_pss_3072_sha256_mgf1_32_test.txt', 2),
    ('keccak', CRYPTO + 'fipsmodule/keccak/keccak_tests.txt', 12),
    ('mlkem768_keygen', CRYPTO + 'mlkem/mlkem768_keygen_tests.txt', 20),
    ('mlkem768_encap', CRYPTO + 'mlkem/mlkem768_encap_tests.txt', 20),
    ('mlkem768_decap', CRYPTO + 'mlkem/mlkem768_decap_tests.txt', 40),
]
# a line that everything after it depends on, and what the tests do not read
KEEP = re.compile(r'\[(?!publicKey\.(?:modulus|publicExponent|uncompressed|wx|wy|type|keySize)|publicKeyAsn)')
DROP = re.compile(r'#|\[|flags = ')


def trimmed(text, every):
    """the tests as blocks of lines with an empty line between them"""
    blocks, count = [], 0
    for block in re.split(r'\n\s*\n', text):
        lines = block.split('\n')
        heads = [line for line in lines if KEEP.match(line)]
        body = [line for line in lines if line and not DROP.match(line)]
        if heads:
            blocks.append('\n'.join(heads))
        if body:
            if count % every == 0:
                blocks.append('\n'.join(body))
            count += 1
    return '\n\n'.join(blocks) + '\n'


def packed(text):
    data = base64.b64encode(gzip.compress(text.encode('ascii'), 9, mtime=0)).decode('ascii')
    return ' +\n      '.join("'%s'" % data[at:at + 110] for at in range(0, len(data), 110))


def main():
    path = os.path.join(generate.ROOT, 'tests/crypto_data.inc')
    texts = [(name, trimmed(generate.fetch(file, 'third_party/boringssl/src/'), every)) for name, file, every in FILES]
    if generate.check:
        # another zlib packs otherwise, so what is inside is compared
        with open(path, encoding='ascii') as f:
            ours = re.findall(r"\(Name: '(\w+)';\s*Packed_: ([^)]*)\)", f.read())
        ours = [(name, gzip.decompress(base64.b64decode(''.join(re.findall("'(.*?)'", data)))).decode('ascii'))
                for name, data in ours]
        if ours != texts:
            generate.stale = True
            print('tests/crypto_data.inc is not what BoringSSL gives')
    else:
        with open(path, 'w', encoding='ascii') as f:
            f.write('{ Made by tools/crypto_tests.py from the test vectors of BoringSSL; do not edit. Some of them\n'
                    '  are from Wycheproof. Copyright 2014 The BoringSSL Authors and Google LLC. Apache License 2.0, see\n'
                    '  licences/apache-2.0.txt. }\nconst\n  kCryptoTests: array[0..%d] of TCryptoTests = (\n%s);\n' %
                    (len(texts) - 1, ',\n'.join("    (Name: '%s';\n      Packed_: %s)" % (name, packed(text))
                                                for name, text in texts)))
    generate.finish('the test vectors are those of BoringSSL')


main()
