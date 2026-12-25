#!/usr/bin/env python3
"""reference.py - ask the real Chromium 150 how the pages in tests/pages look.

    tools/reference.py            writes tests/expected/<page>.png and .json
    tools/reference.py --check    only says whether they are still the same

The .json has the place and size of every box: tag, id, x, y, width, height.
Chromium comes from Google's builds for testing, the font Ahem from
Chromium's own tests; both are fetched once, into build/ and upstream/.
They serve for comparison only: nothing of them goes into BLAISE.
Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
"""
import base64, functools, http.server, json, os, subprocess, sys, tempfile, threading, urllib.request, zipfile
from pathlib import Path

TOP = Path(__file__).resolve().parent.parent
PINS = dict(l.strip().split('=', 1) for l in open(TOP / 'versions.sh') if '=' in l and not l.startswith('#'))
WIDTH, HEIGHT = 800, 600
AHEM = 'third_party/blink/web_tests/external/wpt/fonts/Ahem.ttf'
BOXES = """document.fonts.ready.then(() => JSON.stringify(
  [...document.querySelectorAll('body, body *')].map(e => {
    const r = e.getBoundingClientRect();
    return [e.localName, e.id, r.x, r.y, r.width, r.height];
  })))"""


def browser():
    folder = TOP / 'build' / ('chromium-' + PINS['REFERENCE'])
    exe = folder / 'chrome-headless-shell-linux64' / 'chrome-headless-shell'
    if not exe.exists():
        folder.mkdir(parents=True, exist_ok=True)
        url = f'https://storage.googleapis.com/chrome-for-testing-public/{PINS["REFERENCE"]}/linux64/chrome-headless-shell-linux64.zip'
        urllib.request.urlretrieve(url, folder / 'chrome.zip')
        with zipfile.ZipFile(folder / 'chrome.zip') as z:
            for i in z.infolist():
                z.extract(i, folder)
                if i.external_attr >> 16:
                    os.chmod(folder / i.filename, i.external_attr >> 16 & 0o777)
    return exe


class Chromium:
    """talks to the browser through a pair of pipes: JSON, with a 0 after each message"""
    def __init__(self, exe):
        self.home = tempfile.TemporaryDirectory()
        toread, out = os.pipe()
        back, towrite = os.pipe()
        def pipes():
            # by way of numbers that are surely free, as one may be the other's
            a, b = os.dup2(toread, 100), os.dup2(towrite, 101)
            os.dup2(a, 3)
            os.dup2(b, 4)
        self.p = subprocess.Popen(
            [exe, '--remote-debugging-pipe', '--no-sandbox', '--disable-gpu', '--hide-scrollbars',
             '--force-device-scale-factor=1', f'--user-data-dir={self.home.name}', 'about:blank'],
            preexec_fn=pipes, close_fds=False, stderr=subprocess.DEVNULL)
        os.close(toread)
        os.close(towrite)
        self.out, self.back, self.n, self.session = out, open(back, 'rb'), 0, None

    def read(self):
        data = bytearray()
        while (c := self.back.read(1)) != b'\0':
            if not c:
                sys.exit('reference.py: Chromium has stopped')
            data += c
        return json.loads(data)

    def call(self, method, **params):
        self.n += 1
        message = {'id': self.n, 'method': method, 'params': params}
        if self.session:
            message['sessionId'] = self.session
        os.write(self.out, json.dumps(message).encode() + b'\0')
        while True:
            m = self.read()
            if m.get('id') == self.n:
                if 'error' in m:
                    sys.exit(f'reference.py: {method}: {m["error"]}')
                return m['result']
            if m.get('method') == 'Page.loadEventFired':
                self.loaded = True

    def page(self, url):
        if not self.session:
            target = self.call('Target.createTarget', url='about:blank')['targetId']
            self.session = self.call('Target.attachToTarget', targetId=target, flatten=True)['sessionId']
            self.call('Page.enable')
            self.call('Emulation.setDeviceMetricsOverride', width=WIDTH, height=HEIGHT, deviceScaleFactor=1, mobile=False)
        self.loaded = False
        self.call('Page.navigate', url=url)
        while not self.loaded:
            if self.read().get('method') == 'Page.loadEventFired':
                self.loaded = True
        boxes = json.loads(self.call('Runtime.evaluate', expression=BOXES, awaitPromise=True)['result']['value'])
        return boxes, base64.b64decode(self.call('Page.captureScreenshot', format='png')['data'])


def main():
    check = sys.argv[1:] == ['--check']
    if sys.argv[1:] and not check:
        sys.exit(__doc__)
    font = subprocess.run([TOP / 'tools/upstream.sh', AHEM], check=True, capture_output=True, text=True).stdout.strip()

    class Pages(http.server.SimpleHTTPRequestHandler):
        def translate_path(self, path):
            return str(TOP / font) if path == '/Ahem.ttf' else super().translate_path(path)
        def log_message(self, *a):
            pass

    web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Pages, directory=TOP / 'tests/pages'))
    threading.Thread(target=web.serve_forever, daemon=True).start()
    c, bad = Chromium(browser()), 0
    try:
        for f in sorted((TOP / 'tests/pages').glob('*.html')):
            boxes, picture = c.page(f'http://127.0.0.1:{web.server_address[1]}/{f.name}')
            text = '[\n' + ',\n'.join(json.dumps(b) for b in boxes) + '\n]\n'
            j, p = (TOP / 'tests/expected' / (f.stem + e) for e in ('.json', '.png'))
            if check:
                same = j.exists() and j.read_text() == text and p.exists() and p.read_bytes() == picture
                print('ok  ' if same else 'FAIL', f.name)
                bad += not same
            else:
                j.write_text(text)
                p.write_bytes(picture)
                print(f'{f.name}: {len(boxes)} boxes')
    finally:
        c.p.kill()
        c.p.wait()
    sys.exit(bad > 0)


main()
