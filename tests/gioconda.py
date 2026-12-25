#!/usr/bin/env python3
"""gioconda.py - run a program of BLAISE on Gioconda, in QEMU.

    GIOCONDA=folder tests/gioconda.py x86_64|aarch64 [program [arguments]]

GIOCONDA is the folder with Gioconda's source, with the image made by its own
build.sh and tools/mkimage.sh. The program, by default the unit tests that
build.sh has made, gets there by the network. Ends with the program's result.
Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
"""
import functools, http.server, os, shlex, sys, threading, time

if 'GIOCONDA' not in os.environ or len(sys.argv) < 2:
    sys.exit(__doc__)
sys.path.insert(0, os.environ['GIOCONDA'] + '/tests')
from vm import VM

arch = sys.argv[1]
top = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
program = os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else f'{top}/build/gioconda-{arch}/unittests')
folder, name = os.path.split(program)


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Quiet, directory=folder))
threading.Thread(target=web.serve_forever, daemon=True).start()

result = 1
vm = VM(arch)
try:
    vm.login(timeout=120)
    vm.sh('mkdir /tmp/b; cd /tmp/b')
    for _ in range(60):
        if '10.0.2.15' in vm.sh('ifconfig'):
            break
        time.sleep(1)
    else:
        sys.exit('gioconda.py: no network there')
    vm.sh(f'fetch http://10.0.2.2:{web.server_address[1]}/{name}', 120)
    vm.sh(f'chmod 755 {name}')
    out = vm.sh(f'./{name} {shlex.join(sys.argv[3:])}; echo result $?', 600)
    text, _, code = out.rpartition('result ')
    print(text, end='')
    result = int(code)
finally:
    vm.stop()
sys.exit(result)
