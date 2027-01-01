#!/usr/bin/env python3
"""cert_tests.py - make tests/cert_data.inc, test cases for certificates, from the BoringSSL of the pinned Chromium.
They include the Public Key Interoperability Test Suite of the NIST:
    tools/cert_tests.py [--check]
With --check it only says whether they are still the same. The original has the cases in many small files and in C++;
here they are one packed text, with every certificate in it once.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import base64
import gzip
import os
import re
import subprocess
import tempfile

import generate

PATH = os.path.join(generate.ROOT, 'tests/cert_data.inc')
# what is not supported: other purposes than TLS, and signatures that no browser accepts yet
LEFT_OUT = re.compile(r'MLS_CLIENT_AUTH|C2PA|mldsa|ml-dsa|mtc', re.I)


def checkout(folder):
    """the pki folder of BoringSSL, and only that"""
    with open(generate.ROOT + '/versions.sh', encoding='ascii') as f:
        commit = re.search(r'^BORINGSSL=(\w+)', f.read(), re.M)[1]

    def git(*args):
        subprocess.run(['git', '-C', folder, *args], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    git('init', '-q')
    git('remote', 'add', 'origin', 'https://github.com/google/boringssl')
    git('sparse-checkout', 'set', '--no-cone', '/pki/')
    git('fetch', '-q', '--depth', '1', '--filter=blob:none', 'origin', commit)
    git('checkout', '-q', 'FETCH_HEAD')


class Maker:
    def __init__(self, folder):
        self.folder = folder
        self.certs = {}
        self.cases = []

    def text(self, name):
        with open(os.path.join(self.folder, 'pki', name), encoding='latin-1') as f:
            return f.read()

    def code(self, name):
        """C++ without comments and what is switched off, and with strings that are in pieces put together"""
        text = re.sub(r'^\s*//.*$', '', self.text(name), flags=re.M)
        text = re.sub(r'^#if 0\n.*?^#endif', '', text, flags=re.M | re.S)
        return re.sub(r'"\s*\n\s*"', '', text)

    def pem(self, name):
        """the blocks of a file: what they are called, and their bytes"""
        blocks = re.findall(r'^-----BEGIN ([^-]*)-----\n(.*?)-----END \1-----', self.text('testdata/' + name),
                            re.M | re.S)
        return [(kind, base64.b64decode(data)) for kind, data in blocks]

    def cert(self, der):
        return self.certs.setdefault(der, 'c%d' % len(self.certs))

    def case(self, kind, name, **attributes):
        lines = ['Kind = ' + kind, 'Name = ' + name]
        for key, value in attributes.items():
            if isinstance(value, bytes):
                value = value.hex()
            lines.append('%s = %s' % (key, value.replace('\\', '\\\\').replace('\n', '\\n')))
        self.cases.append('\n'.join(lines))

    def chains(self):
        folder = 'testdata/verify_certificate_chain_unittest/'
        for name in re.findall(r'RunTest\(\s*"([^"]*)"', self.code('verify_certificate_chain_typed_unittest.h')):
            text = self.text(folder + name)
            chain = [cert for kind, cert in self.pem(folder[9:] + os.path.dirname(name) + '/' +
                                                     re.search(r'^chain: (.*)$', text, re.M)[1])
                     if kind == 'CERTIFICATE']
            if LEFT_OUT.search(name) or LEFT_OUT.search(text):
                continue
            fields = dict(re.findall(r'^(\w+): *(\S.*?) *$', text.split('expected_errors:')[0], re.M))
            self.case('chain', name, Certs=' '.join(map(self.cert, chain)), Trust=fields['last_cert_trust'],
                      Time=fields['utc_time'].replace('DEFAULT', '211005120000Z'), Purpose=fields['key_purpose'],
                      Digest=fields.get('digest_policy', 'ALLOW_SHA_1'),
                      Errors=text.split('\nexpected_errors:\n')[1])

    def pkits(self):
        def certificate(name):
            with open(os.path.join(self.folder, 'pki/testdata/nist-pkits/certs', name + '.crt'), 'rb') as f:
                return self.cert(f.read())
        code = self.code('testdata/nist-pkits/pkits_testcases-inl.h')
        for name, body in re.findall(r'WRAPPED_TYPED_TEST_P\(\w+,\s*(\w+)\) \{(.*?)\n\}', code, re.S):
            if re.search(r'cRLSignFalseTest[45]$', name):
                continue
            number = re.search(r'test_number = "([\d.]+)"', body)[1]
            # these are about lists of revoked certificates
            if re.match(r'4\.(4|5|14|15)\.', number):
                continue
            valid = 'should_validate = true' in body
            policies = re.search(r'SetUserConstrainedPolicySet\("(.*?)"\)', body)
            policies = policies[1] if policies else 'NIST-test-policy-1'
            if number in ('4.1.2', '4.1.3', '4.1.4', '4.1.5', '4.1.6'):
                policies = ''
            if number in ('4.1.4', '4.1.5', '4.13.34', '4.13.36'):
                valid = False
            initial = re.search(r'SetInitialPolicySet\("(.*?)"\)', body)
            errors = '' if valid else self.text(
                'testdata/verify_certificate_chain_unittest/pkits_errors/%s.txt' % number)
            names = re.findall('"(.*?)"', re.search(r'certs\[\] = \{(.*?)\}', body, re.S)[1])
            self.case('pkits', number, Certs=' '.join(certificate(name) for name in reversed(names)),
                      Valid=str(int(valid)),
                      Flags=''.join(str(int('SetInitial%s(true)' % flag in body)) for flag in
                                    ('ExplicitPolicy', 'PolicyMappingInhibit', 'InhibitAnyPolicy')),
                      Initial=initial[1] if initial else 'anyPolicy', Policies=policies, Errors=errors)

    def certificates(self):
        for name in re.findall(r'ParseCertificateFromFile\(\s*"([^"]*)"', self.code('parsed_certificate_unittest.cc')):
            blocks = dict(self.pem('parse_certificate_unittest/' + name))
            self.case('certificate', name, Der=blocks['CERTIFICATE'],
                      Errors=blocks.get('ERRORS', b'').decode('ascii'))

    def signatures(self):
        for result, name in re.findall(r'^TEST.*?RunTestCase\((SUCCESS|FAILURE), "([^"]*)"',
                                       self.code('verify_signed_data_unittest.cc'), re.M | re.S):
            if LEFT_OUT.search(name):
                continue
            blocks = dict(self.pem('verify_signed_data_unittest/' + name))
            self.case('signature', name, Key=blocks['PUBLIC KEY'], Algorithm=blocks['ALGORITHM'], Data=blocks['DATA'],
                      Signature=blocks['SIGNATURE'], Valid=str(int(result == 'SUCCESS')))

    def names(self):
        folder = 'verify_name_match_unittest/names/'
        for name in sorted(os.listdir(os.path.join(self.folder, 'pki/testdata', folder))):
            self.case('name', name[:-4], Der=self.pem(folder + name)[0][1])

    def constraints(self):
        """The test program is a list of files that are loaded and of questions about them."""
        code = self.code('name_constraints_unittest.cc')
        for name, body in re.findall(r'^TEST_P\(ParseNameConstraints,\s*(\w+)\) \{(.*?)^\}', code, re.M | re.S):
            loaded, value = {}, b''
            for part in re.finditer(r'''LoadTest(Name|NameConstraint|SubjectAltName)\(\s*"([^"]*)",\s*&(\w+)
                    |EXPECT_(?P<yes>TRUE|FALSE)\(\s*(?:name_constraints->IsPermitted(?P<one>DNSName|DirectoryName)
                    \(\s*(?P<what>"[^"]*"|SequenceValueFromString\(\w+\))\)
                    |IsPermittedCert\(\s*name_constraints\.get\(\),\s*(?P<subject>der::Input\(\)
                    |SequenceValueFromString\(\w+\)),
                    \s*(?P<san>san\.get\(\)|/\*subject_alt_names=\*/nullptr|nullptr)\))\)
                    ''', body, re.X | re.S):
                if part[1]:
                    data = self.pem('name_constraints_unittest/' + part[2])[0][1]
                    if part[1] == 'NameConstraint':
                        value = data
                    else:
                        loaded[part[3]] = data
                    continue

                def given(text):
                    known = re.search(r'\((\w+)\)', text)
                    return loaded[known[1]] if known else b''
                more = {}
                if part['one'] == 'DNSName':
                    more['Dns'] = part['what'][1:-1]
                elif part['one']:
                    more['Directory'] = given(part['what'])
                else:
                    more['Subject'] = given(part['subject'])
                    if part['san'].startswith('san'):
                        more['San'] = loaded['san']
                self.case('constraint', name, Constraints=value, Valid=str(int(part['yes'] == 'TRUE')), **more)

    def paths(self):
        """certificates that the tests of the path builder call by their names"""
        for name in sorted(os.listdir(os.path.join(self.folder, 'pki/testdata/path_builder_unittest'))):
            if name.endswith('.pem'):
                blocks = dict(self.pem('path_builder_unittest/' + name))
                self.case('path', name[11:-4], Certs=self.cert(blocks['CERTIFICATE']))
        for name in ('oldchain', 'rolloverchain', 'longrolloverchain'):
            blocks = self.pem('verify_certificate_chain_unittest/key-rollover/%s.pem' % name)
            self.case('path', name, Certs=' '.join(self.cert(cert) for kind, cert in blocks if kind == 'CERTIFICATE'))

    def whole(self):
        table = ['%s = %s' % (name, der.hex()) for der, name in self.certs.items()]
        return '\n'.join(table) + '\n\n' + '\n\n'.join(self.cases) + '\n'


def main():
    with tempfile.TemporaryDirectory() as folder:
        checkout(folder)
        maker = Maker(folder)
        maker.chains()
        maker.pkits()
        maker.certificates()
        maker.signatures()
        maker.names()
        maker.constraints()
        maker.paths()
        text = maker.whole()
    if generate.check:
        with open(PATH, encoding='ascii') as f:
            ours = ''.join(re.findall("'([^']*)'", f.read()))
        if gzip.decompress(base64.b64decode(ours)).decode('ascii') != text:
            generate.stale = True
            print('tests/cert_data.inc is not what BoringSSL gives')
    else:
        data = base64.b64encode(gzip.compress(text.encode('ascii'), 9, mtime=0)).decode('ascii')
        with open(PATH, 'w', encoding='ascii') as f:
            f.write('{ Made by tools/cert_tests.py from the tests of BoringSSL; do not edit. The certificates of the\n'
                    '  PKITS are from the NIST, which has put them in the public domain. Copyright 2015-2024 The\n'
                    '  Chromium Authors. Apache License 2.0, see licences/apache-2.0.txt. }\nconst\n'
                    '  kCertTests: AnsiString =\n'
                    '    %s;\n' % ' +\n    '.join("'%s'" % data[at:at + 110] for at in range(0, len(data), 110)))
    generate.finish('the test cases for certificates are those of BoringSSL')


main()
