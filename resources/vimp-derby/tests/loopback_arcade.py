"""VI:MP wire smoke; no GTA renderer. Run from the resource folder, never with a public host."""
import argparse
import contextlib
import pathlib
import re
import shutil
import socket
import subprocess
import tempfile
import time

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--server-bin', required=True, type=pathlib.Path)
p.add_argument('--bot-bin', required=True, type=pathlib.Path)
p.add_argument('--lua', default='lua')
a = p.parse_args()
root = pathlib.Path(__file__).resolve().parents[1]
points = subprocess.check_output([a.lua, '-e', """dofile('config.lua')
for _,z in ipairs({Config.Garage.Zone, Config.Arenas[1].entry}) do print(('%f,%f,%f'):format(z.x,z.y,z.z)) end"""], cwd=root, text=True).splitlines()
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as tcp, socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as udp:
    tcp.bind(('127.0.0.1', 0))
    port = tcp.getsockname()[1]
    udp.bind(('127.0.0.1', port))
addr = '127.0.0.1:' + str(port)
with tempfile.TemporaryDirectory(prefix='derby-wire-') as tmp, contextlib.ExitStack() as stack:
    work = pathlib.Path(tmp)
    resources = work / 'resources'
    shutil.copytree(root, resources / 'vimp-derby', ignore=shutil.ignore_patterns('tests', '.git'))
    cfg = work / 'server.cfg'
    cfg.write_text('sv_master 0\nensure vimp-derby\n')
    def launch(name, exe, *args):
        f = stack.enter_context((work / (name + '.log')).open('w'))
        proc = subprocess.Popen([str(exe.resolve()), *args], cwd=work, stdin=subprocess.PIPE,
                                stdout=f, stderr=subprocess.STDOUT, text=True)
        def stop():
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(2)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
            proc.stdin.close()
        stack.callback(stop)
        return proc
    srv = launch('server', a.server_bin, '--bind', addr, '--cfg', str(cfg), '--resources', str(resources))
    def cmd(s):
        if srv.poll() is not None:
            raise RuntimeError((work / 'server.log').read_text(errors='replace')[-3000:])
        srv.stdin.write(s + '\n')
        srv.stdin.flush()
    def status(expr, seconds=6):
        end = time.monotonic() + seconds
        output = work / 'server.log'
        offset = output.stat().st_size
        while time.monotonic() < end:
            cmd('dd estado')
            time.sleep(.3)
            with output.open('rb') as f:
                f.seek(offset)
                text = f.read().decode(errors='replace')
            found = re.search(expr, text)
            if found:
                print('PASS', found.group(0), flush=True)
                return
        raise AssertionError(expr + '\n' + output.read_text(errors='replace')[-3500:])
    def bots(name, names, xyz):
        return launch(name, a.bot_bin, '--server', addr, '--names', names,
                      '--count', str(len(names.split(','))), '--radius', '0',
                      '--speed','0', '--center', xyz, '--seconds', '32')
    status(r'phase waiting, \d+s, 0 in queue, match none')
    garage = bots('garage', 'GarageQA', points[0])
    def connected(name):
        log = work / 'server.log'
        end = time.monotonic() + 7
        while time.monotonic() < end:
            if name in log.read_text(errors='replace'):
                print('PASS connected', name, flush=True)
                return
            time.sleep(.2)
        raise AssertionError('Bot did not connect: ' + name + '\n' + log.read_text(errors='replace')[-2000:])
    connected('GarageQA')
    time.sleep(1.4)
    status(r'phase waiting, \d+s, 0 in queue, match none')
    entrants = bots('pad', 'Pad1QA,Pad2QA', points[1])
    connected('Pad1QA')
    connected('Pad2QA')
    status(r'phase lobby, \d+s, 2 in queue, match none')
    cmd('ddadmin start')
    status(r'phase preparing, \d+s, 0 in queue, match [^\n]*, 2 alive')
    cmd('restart vimp-derby')
    status(r'phase waiting, \d+s, 0 in queue, match none')
    assert garage.poll() is None and entrants.poll() is None
    print('PASS three real bot connections; no GTA client/rendering tested.')
