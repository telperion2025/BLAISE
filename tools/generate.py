"""generate.py - what the tools share that make parts of BLAISE from the files of
the pinned Chromium: to fetch them, and to write or check what is made."""
import difflib, itertools, json, os, re, subprocess, sys, textwrap

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLINK = 'third_party/blink/renderer/'
check = sys.argv[1:] == ['--check']
stale = False


def fetch(path, folder=BLINK):
    """the text of a file of Chromium"""
    where = subprocess.run([ROOT + '/tools/upstream.sh', folder + path], check=True, stdout=subprocess.PIPE, text=True)
    with open(os.path.join(ROOT, where.stdout.strip()), encoding='utf-8') as f:
        return f.read()


def write(name, text, folder=BLINK):
    global stale
    path = os.path.join(ROOT, 'src', folder, name)
    if check:
        with open(path, encoding='ascii') as f:
            ours = f.read()
        if ours != text:
            stale = True
            print(name, 'is not what Chromium gives')
            lines = difflib.unified_diff(ours.split('\n'), text.split('\n'), 'ours', 'given', lineterm='', n=0)
            for line in itertools.islice(lines, 20):
                print(line[:200])
        return
    with open(path, 'w', encoding='ascii') as f:
        f.write(text)


def json5(text):
    """Blink's files use little of what JSON5 has over JSON"""
    text = re.sub(r'"(?:[^"\\]|\\.)*"|//[^\n]*', lambda m: '' if m[0].startswith('//') else m[0], text)
    text = re.sub(r'"(?:[^"\\]|\\.)*"|\b[A-Za-z_]\w*(?=\s*:)', lambda m: m[0] if m[0][0] == '"' else f'"{m[0]}"', text)
    return json.loads(re.sub(r',(\s*[\]}])', r'\1', text))


def listing(items):
    return textwrap.fill(', '.join(items), 116, initial_indent='    ', subsequent_indent='    ', break_on_hyphens=False)


HEAD = f'{{ Made by tools/{os.path.basename(sys.argv[0])} from Chromium 150.0.7871.323, %s.\n  Do not change it by hand. }}\n'


def finish(message):
    """at the end of each tool"""
    if check:
        if stale:
            sys.exit(1)
        print(message)
