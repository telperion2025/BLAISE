#!/usr/bin/env python3
"""net.py - make the tables of the network from the pinned Chromium: the endings
of names under which anybody may have one, the errors, and the roots of trust.
tools/net.py [--check]
With --check it only says whether they are still the same."""
import base64, hashlib, re

from generate import HEAD, fetch, finish, write


def pascal(data):
    """bytes as a constant string of Pascal"""
    lines = []
    for i in range(0, len(data), 114):
        lines.append("'" + data[i:i + 114].replace("'", "''") + "'")
    return ' +\n    '.join(lines)


# ---- names of domains ----

# 1 is an exception, 2 a wildcard and 4 private, as they are in the original
names = []
for line in fetch('net/base/registry_controlled_domains/effective_tld_names.gperf', '').split('%%')[1].split('\n'):
    if line:
        name, kind = line.split(', ')
        names.append((name, kind))
names.sort()
text = ''.join(f'{name} {kind};' for name, kind in names)
HEADER = HEAD % 'effective_tld_names.gperf'
write('net.effective_tld_names.inc', HEADER + f"""{{ The data is Mozilla's Public Suffix List, under the Mozilla Public License 2.0,
  see licences/mpl-2.0.txt. }}

const
  {{ Sorted by bytes. Behind each a space, the sum of 1 for an exception, 2 for a
    wildcard and 4 for a private one, and a semicolon. }}
  kEffectiveTldNames: AnsiString =
    {pascal(text)};
""", 'net/base/')

# ---- errors ----

errors = re.findall(r'^NET_ERROR\((\w+), (-\d+)\)', fetch('net/base/net_error_list.h', ''), re.M)
# in the order of their numbers
errors.sort(key=lambda e: -int(e[1]))
write('net.net_error_list.inc', HEAD % 'net_error_list.h' + '\nconst\n  OK = 0;\n' +
      ''.join(f'  ERR_{name} = {value};\n' for name, value in errors) +
      f'\n  kErrors: array[0..{len(errors) - 1}] of TErrorName = (\n    ' +
      ',\n    '.join(f"(Value: ERR_{name}; Name: 'ERR_{name}')" for name, value in errors) + ');\n', 'net/base/')

# ---- roots ----

certs = {}
texts = fetch('net/data/ssl/chrome_root_store/root_store.certs', '')
for block in re.findall(r'^-----BEGIN CERTIFICATE-----\n(.*?)-----END', texts, re.M | re.S):
    der = base64.b64decode(block)
    certs[hashlib.sha256(der).hexdigest()] = der

store = re.sub(r'^\s*#.*$', '',
               fetch('net/data/ssl/chrome_root_store/root_store.textproto', ''), flags=re.M)
MAJOR = 150
rows = []
for body in re.findall(r'^trust_anchors \{\n(.*?)^\}', store, re.M | re.S):
    limits = []
    for limit in re.findall(r'^  constraints: \{\n(.*?)^  \}', body, re.M | re.S):
        fields = dict(re.findall(r'^ +(\w+): "?(\w+)"?$', limit, re.M))
        # what is only for other versions of Chromium
        if int(fields.pop('min_version', 0)) > MAJOR or int(fields.pop('max_version_exclusive', 1000)) <= MAJOR:
            limits.append(None)
            continue
        limits.append(int(fields.pop('sct_not_after_sec')))
        assert not fields, fields
    fields = dict(re.findall(r'^  (\w+): "?(\w+)', body, re.M))
    known = {'sha256_hex', 'crs_root_id', 'ev_policy_oids', 'eutl', 'constraints', 'trust_anchor_id',
             'enforce_anchor_expiry', 'enforce_anchor_constraints'}
    assert set(fields) <= known, set(fields) - known
    # if all of them are for others, no chain is good
    ours = [s for s in limits if s is not None]
    assert len(ours) == (1 if limits else 0), limits
    der = certs[fields['sha256_hex']]
    rows.append(f"    (EnforceExpiry: {'enforce_anchor_expiry' in fields}; "
                f"EnforceConstraints: {'enforce_anchor_constraints' in fields}; "
                f"SctNotAfter: {ours[0] if ours else 0};\n    Certificate:\n    "
                + pascal(base64.b64encode(der).decode()) + ')')
write('net.chrome_root_store.inc', HEAD % 'root_store.textproto and root_store.certs' + f"""
const
  kChromeRootStoreVersion = {re.search(r'version_major: (\d+)', store)[1]};
  kChromeRoots: array[0..{len(rows) - 1}] of TChromeRoot = (
{(',' + chr(10)).join(rows)});
""", 'net/cert/')

finish('the tables of the network are those of Chromium')
