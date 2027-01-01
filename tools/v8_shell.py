"""v8_shell.py - what the tools share that compare BLAISE with V8 itself: its shell d8, of the version in versions.sh
and built with V8's own checks, and the scripts of V8's tests. Both are fetched when they are first needed.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import os
import re
import subprocess
import tarfile
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# which versions, is written down only there
with open(ROOT + '/versions.sh') as f:
    PINS = dict(re.findall(r'^(V8|D8)=(\S+)', f.read(), re.M))


def download(url, path):
    subprocess.run(['curl', '-fsSL', '--retry', '5', '--retry-all-errors', '-o', path, url], check=True)


def shell():
    """the path of d8"""
    # a folder for each version, so that a new one is noticed
    folder = '%s/build/d8-%s' % (ROOT, PINS['D8'])
    if not os.path.exists(folder):
        os.makedirs(folder + '.part', exist_ok=True)
        archive = folder + '.zip'
        # a build with V8's own checks switched on
        download('https://storage.googleapis.com/chromium-v8/official/canary/v8-linux64-dbg-%s.zip' % PINS['D8'],
                 archive)
        with zipfile.ZipFile(archive) as z:
            # only what the shell needs to run
            for name in z.namelist():
                if re.fullmatch(r'd8|[\w+-]+\.so|icudtl\.dat|snapshot_blob\.bin', name):
                    z.extract(name, folder + '.part')
        os.chmod(folder + '.part/d8', 0o755)
        os.remove(archive)
        # the folder gets its name only when all is in it
        os.rename(folder + '.part', folder)
    return folder + '/d8'


def scripts():
    """the paths of the scripts in V8's folder test, in order"""
    folder = '%s/upstream/v8-tests-%s' % (ROOT, PINS['V8'][:12])
    if not os.path.exists(folder):
        os.makedirs(folder + '.part', exist_ok=True)
        archive = folder + '.tar.gz'
        download('https://codeload.github.com/v8/v8/tar.gz/' + PINS['V8'], archive)
        # of the whole source only the scripts of the tests
        with tarfile.open(archive) as tar:
            for member in tar:
                m = re.match(r'[^/]+/test/(.*\.m?js)$', member.name)
                if m and member.isfile():
                    member.name = m[1]
                    tar.extract(member, folder + '.part', filter='data')
        os.remove(archive)
        os.rename(folder + '.part', folder)
    return sorted(os.path.join(where, name) for where, _, names in os.walk(folder) for name in names)
