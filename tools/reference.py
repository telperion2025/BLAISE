#!/usr/bin/env python3
"""reference.py - ask the real Chromium 150 how the pages in tests/pages look.

    tools/reference.py            writes tests/expected/<page>.png and .json
    tools/reference.py --check    only says whether they are still the same
    tools/reference.py --browser  fetches Chromium and says where it is

The .json has the place and size of every box: tag, id, x, y, width, height.
Chromium comes from Google's builds for testing, the fonts from Chromium's
own tests; both are fetched once, into build/ and upstream/.
They serve for comparison; only tools/breaks.sh takes ICU's data from it.
Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
"""
import base64, functools, hashlib, http.server, io, json, os, struct, subprocess, sys, tarfile, tempfile, threading
import urllib.request, zipfile, zlib
from pathlib import Path

TOP = Path(__file__).resolve().parent.parent
PINS = dict(l.strip().split('=', 1) for l in open(TOP / 'versions.sh') if '=' in l and not l.startswith('#'))
# the size of the window. PAGE_SIZE=1200x3000 is another, for tests/page_boxes.pas and page_picture.pas too
WIDTH, HEIGHT = map(int, os.environ.get('PAGE_SIZE', '800x600').split('x'))
AHEM = 'third_party/blink/web_tests/external/wpt/fonts/Ahem.ttf'
TEST_FONTS = 'third_party/test_fonts/fontconfig/fonts.conf'
# how letters are smoothed is not to depend on the settings of this computer
SMOOTHING = """
  <match target="pattern">
    <edit name="antialias" mode="assign"><bool>true</bool></edit>
    <edit name="hinting" mode="assign"><bool>false</bool></edit>
    <edit name="hintstyle" mode="assign"><const>hintnone</const></edit>
    <edit name="rgba" mode="assign"><const>none</const></edit>
  </match>
</fontconfig>"""
# all is laid out once more, as what arrives late can leave traces. Then once letters are there and
# colours have changed. What moves for ever would look different each time, so it is shown as if it had no
# animation: those come with milestone 4
BOXES = """(h => {
  if (!h || !h.style) return;
  const old = h.getAttribute('style'), focused = document.activeElement;
  h.style.display = 'none';
  h.getBoundingClientRect();
  if (old === null) h.removeAttribute('style'); else h.setAttribute('style', old);
  h.getBoundingClientRect();
  if (focused && focused !== document.activeElement) focused.focus();
})(document.documentElement),
document.getAnimations().filter(a => a.effect.getComputedTiming().endTime === Infinity).forEach(a => a.cancel()),
Promise.all([document.fonts.ready, ...document.getAnimations().filter(
    a => a instanceof CSSTransition).map(a => a.finished)]).then(() => JSON.stringify(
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


def upstream(path):
    """a file of Chromium's source"""
    return TOP / subprocess.run([TOP / 'tools/upstream.sh', path], check=True, capture_output=True, text=True).stdout.strip()


def fonts():
    """the folder with the fonts that Chromium's own tests use"""
    name, wanted = PINS['TEST_FONTS'].split(':')
    folder = TOP / 'build' / ('fonts-' + name[:12])
    if not folder.exists():
        (TOP / 'build').mkdir(exist_ok=True)
        data = urllib.request.urlopen('https://storage.googleapis.com/chromium-fonts/' + name).read()
        if hashlib.sha256(data).hexdigest() != wanted:
            sys.exit('reference.py: the fonts for tests are not those that versions.sh names')
        part = Path(str(folder) + '.part')
        with tarfile.open(fileobj=io.BytesIO(data)) as tar:
            tar.extractall(part, filter='data')
        part.rename(folder)
    return folder


def font_settings(cache):
    """what fontconfig is to read: Chromium's own for its tests, the order in
    tests/fonts.txt, as it would otherwise depend on this computer, and SMOOTHING"""
    text = upstream(TEST_FONTS).read_text()
    for old, new in (('/fontconfig_caches', cache), ('/test_fonts', str(fonts())), ('</fontconfig>', SMOOTHING)):
        if text.count(old) != 1:
            sys.exit(f'reference.py: {TEST_FONTS} has not one {old}')
        text = text.replace(old, new)
    lines = [l.split('\t') for l in open(TOP / 'tests/fonts.txt') if l.startswith('font\t')]
    names = dict.fromkeys(l[2].strip() for l in lines)
    order = ''.join(f'<edit name="family" mode="append_last"><string>{n}</string></edit>' for n in names)
    return text.replace('</fontconfig>', f'<match target="pattern">{order}</match></fontconfig>')


def pixels(png):
    """width, bytes in a dot, and the rows of a PNG as Chromium writes them"""
    at, data = 8, b''
    while at < len(png):
        size, kind = struct.unpack('>I4s', png[at:at + 8])
        body = png[at + 8:at + 8 + size]
        if kind == b'IHDR':
            width, height, depth, colour = struct.unpack('>IIBB', body[:10])
        elif kind == b'IDAT':
            data += body
        at += size + 12
    n = {2: 3, 6: 4}[colour]
    raw, stride, rows = zlib.decompress(data), width * n, []
    above = bytearray(stride)
    low, high = (int.from_bytes(bytes([b]) * stride) for b in (127, 128))
    for y in range(height):
        how, row = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        if how == 2:
            # all bytes at once, their highest bits apart
            a, b = int.from_bytes(row), int.from_bytes(above)
            row, how = bytearray(((a & low) + (b & low) ^ (a ^ b) & high).to_bytes(stride)), 0
        for i in range(stride) if how else ():
            a, b, c = row[i - n] if i >= n else 0, above[i], above[i - n] if i >= n else 0
            if how == 4:
                near = [abs(b - c), abs(a - c), abs(a + b - 2 * c)]
                a = (a, b, c)[near.index(min(near))]
            row[i] = row[i] + (0, a, b, (a + b) // 2, a)[how] & 255
        rows.append(bytes(row))
        above = row
    return width, n, rows


def difference(old, new):
    """'' when two pictures are the same, or where they are not"""
    (w, n, a), (w2, n2, b) = pixels(old), pixels(new)
    if (w, n, len(a)) != (w2, n2, len(b)):
        return 'the picture has another size'
    dots = [(x, y) for y in range(len(a)) if a[y] != b[y] for x in range(w) if a[y][x * n:x * n + n] != b[y][x * n:x * n + n]]
    if not dots:
        return ''
    x, y = dots[0]
    return (f'{len(dots)} dots of the picture, x {min(d[0] for d in dots)} to {max(d[0] for d in dots)}, y {min(d[1] for d in dots)} to '
            f'{max(d[1] for d in dots)}; at {x},{y} {a[y][x * n:x * n + n].hex()} is now {b[y][x * n:x * n + n].hex()}')


class Chromium:
    """talks to the browser through a pair of pipes: JSON, with a 0 after each message"""
    def __init__(self, exe):
        self.home = tempfile.TemporaryDirectory()
        settings = self.home.name + '/fonts.conf'
        with open(settings, 'w') as f:
            f.write(font_settings(self.home.name + '/fonts'))
        toread, out = os.pipe()
        back, towrite = os.pipe()
        def pipes():
            # by way of numbers that are surely free, as one may be the other's
            a, b = os.dup2(toread, 100), os.dup2(towrite, 101)
            os.dup2(a, 3)
            os.dup2(b, 4)
        # not by way of a proxy either
        surroundings = {k: v for k, v in os.environ.items() if not k.lower().endswith('_proxy')}
        surroundings['FONTCONFIG_FILE'] = settings
        self.p = subprocess.Popen(
            [exe, '--remote-debugging-pipe', '--no-sandbox', '--disable-gpu', '--hide-scrollbars',
             '--force-device-scale-factor=1', '--disable-lcd-text', '--font-render-hinting=none',
             # as if there were a mouse, whatever this computer has: styles can ask for that
             '--blink-settings=primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4',
             # what arrives late is not to be drawn on its own, as edges can then look a little different each time
             '--disable-partial-raster',
             # one picture may be made smaller from another that is ready: that is not to be a matter of luck
             '--num-raster-threads=1',
             # pages may ask for things elsewhere, and are to get nothing
             '--no-proxy-server', '--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1',
             f'--user-data-dir={self.home.name}', 'about:blank'],
            preexec_fn=pipes, close_fds=False, env=surroundings, stderr=subprocess.DEVNULL)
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

    def page(self, url, scripts=True, quickly=False):
        """its boxes and its picture. quickly: the picture may be a large file"""
        if not self.session:
            target = self.call('Target.createTarget', url='about:blank')['targetId']
            self.session = self.call('Target.attachToTarget', targetId=target, flatten=True)['sessionId']
            self.call('Page.enable')
            self.call('Emulation.setDeviceMetricsOverride', width=WIDTH, height=HEIGHT, deviceScaleFactor=1, mobile=False)
            self.call('Emulation.setScriptExecutionDisabled', value=not scripts)
        self.loaded = False
        self.call('Page.navigate', url=url)
        while not self.loaded:
            if self.read().get('method') == 'Page.loadEventFired':
                self.loaded = True
        # it hovers over what is in the corner
        self.call('Input.dispatchMouseEvent', type='mouseMoved', x=WIDTH + 100, y=HEIGHT + 100)
        boxes = json.loads(self.call('Runtime.evaluate', expression=BOXES, awaitPromise=True)['result']['value'])
        return boxes, base64.b64decode(self.call('Page.captureScreenshot', format='png', optimizeForSpeed=quickly)['data'])


def main():
    if sys.argv[1:] == ['--browser']:
        print(browser())
        return
    check = sys.argv[1:] == ['--check']
    if sys.argv[1:] and not check:
        sys.exit(__doc__)
    font = upstream(AHEM)

    class Pages(http.server.SimpleHTTPRequestHandler):
        def translate_path(self, path):
            return str(font) if path == '/Ahem.ttf' else super().translate_path(path)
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
                if not (j.exists() and p.exists()):
                    wrong = ['there is no reference yet']
                else:
                    was, now = j.read_text().splitlines(), text.splitlines()
                    wrong = [f'box {a} is now {b}' for a, b in zip(was, now) if a != b]
                    wrong += ['another number of boxes'] * (len(was) != len(now)) + [difference(p.read_bytes(), picture)]
                wrong = [w for w in wrong if w]
                print('FAIL' if wrong else 'ok  ', f.name, *wrong, sep='\n     ' if wrong else ' ')
                bad += bool(wrong)
            else:
                j.write_text(text)
                p.write_bytes(picture)
                print(f'{f.name}: {len(boxes)} boxes')
    finally:
        c.p.kill()
        c.p.wait()
    sys.exit(bad > 0)


if __name__ == '__main__':
    main()
