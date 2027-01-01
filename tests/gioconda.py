#!/usr/bin/env python3
"""gioconda.py - run a program of BLAISE on Gioconda, in QEMU.

    GIOCONDA=folder tests/gioconda.py x86_64|aarch64 [program [arguments]]

GIOCONDA is the folder with Gioconda's source, with the image made by its own
build.sh and tools/mkimage.sh. The program, by default the unit tests that
build.sh has made, gets there by the network. Ends with the program's result.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""
import functools, http.server, os, shlex, sys, threading, time

if 'GIOCONDA' not in os.environ or len(sys.argv) < 2:
    sys.exit(__doc__)
# Gioconda's own tests know how to start it in QEMU
sys.path.insert(0, os.environ['GIOCONDA'] + '/tests')
from vm import VM

arch = sys.argv[1]
top = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
program = os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else f'{top}/build/gioconda-{arch}/unittests')
folder, name = os.path.split(program)


# a web server that does not write down each request
class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


# port 0: the system chooses one that is free
web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Quiet, directory=folder))
threading.Thread(target=web.serve_forever, daemon=True).start()

# this counts as a failure until the program has given a result
result = 1
vm = VM(arch)
try:
    vm.login(timeout=120)
    vm.sh('mkdir /tmp/b; cd /tmp/b')
    # the network there needs a moment to come up
    for _ in range(60):
        if '10.0.2.15' in vm.sh('ifconfig'):
            break
        time.sleep(1)
    else:
        sys.exit('gioconda.py: no network there')
    # 10.0.2.2 is this computer, as seen from within QEMU
    vm.sh(f'fetch http://10.0.2.2:{web.server_address[1]}/{name}', 400)
    vm.sh(f'chmod 755 {name}')
    # the shell writes the program's result behind all that the program writes
    out = vm.sh(f'./{name} {shlex.join(sys.argv[3:])}; echo result $?', 600)
    text, _, code = out.rpartition('result ')
    print(text, end='')
    result = int(code)
# also after a mistake, so that no QEMU stays behind
finally:
    vm.stop()
sys.exit(result)
