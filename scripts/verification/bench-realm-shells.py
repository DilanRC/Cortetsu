#!/usr/bin/env python3
"""Compare two desktop shells (Cortetsu, Caelestia) in isolated Agent Realms.

Host side: starts one realm per run with the same compositor, output size and
wallpaper, copies this file into the realm's HOME and runs it there with
`--inside`. The realm side starts the shell in its own PID namespace and
measures it; nothing here talks to the live session.

  bench-realm-shells.py start --shell cortetsu=WORKTREE --shell caelestia=PREFIX [-n 5]
  bench-realm-shells.py idle  --shell ... [-n 5] [--seconds 60] [--settle 300]
  bench-realm-shells.py panels --shell ... [-n 5]
  bench-realm-shells.py notify --shell ... [-n 5]
  bench-realm-shells.py open --shell ... [-n 10] [--after 2.6,9]
  bench-realm-shells.py pictures --shell ... [-n 20]
  bench-realm-shells.py cli   --shell ... [-n 30] --commands bench-realm-cli.json

WORKTREE is a `cortetsu realm build` result. PREFIX is a tree installed with
CMAKE_INSTALL_PREFIX=/workspace (bin, lib, etc/quickshell/caelestia), see
docs/roadmap/caelestia-comparativa.md. A label may repeat a kind: `cortetsu:after=DIR`.

start  ms from exec of `qs` to the first mapped bar layer (compositor event),
       to "Configuration Loaded" and to the first answered IPC call; CPU spent
       in the first 5 s. Default: warm, one discarded run first. --cold: page
       cache dropped before each run (sudo -n), as after a boot. --first: the
       realm's ~/.cache is also emptied, as the first start of an install.
       --qml-cache empty|corrupt|installed: state of Cortetsu's compiled QML
       before each run: none, damaged files, or what the installer leaves.
       A crash is handled as cortetsu-shell.service does: the cache is
       discarded and the shell starts again a second later (`restarts`).
idle   cgroup CPU, context switches, memory, processes spawned, GPU from sysfs.
panels memory of the shell after opening each main panel, and the peak.
notify CPU per notification (cgroup, notify-send included) with 0, 64, 300 and
       1000 already received (--history), the part spent in the shell
       process itself, and its memory. Every attempt starts from the same
       stored history, which is counted before measuring. --actions N: also
       the time from a click on a popup's action to its sender being told.
open   ms from asking for a view to its window or layer, the first time it is
       opened, each at --after seconds from the bar: while WarmUp still compiles
       and once it is done. Every sample is a new shell.
pictures  memory of the shell after each of N walks through the wallpaper
       library with 24 4K pictures, a broken one and one it may not read.
cli    wall time of common commands, processes and syscalls.

Every label of the result is a block with its `manifest`: what was built, with
which instrument and under which conditions, read before, during and after. This
file only collects: bench-compare.py decides whether two blocks can be compared.
"""
import argparse, collections, glob, hashlib, json, math, os, re, shutil, signal, socket, statistics, subprocess, sys, threading, time
from pathlib import Path

KINDS = {
    'cortetsu': {
        'shell': '/workspace/dist/runtime/shell.qml',
        'env': {'CORTETSU_RESOURCE_ROOT': '/workspace/cortetsu', 'QS_DISABLE_CRASH_HANDLER': '1',
                'PATH': '/home/agent/.local/bin:/usr/local/bin:/usr/bin'},
        'bar': 'cortetsu-bottom-hub',
        'wallpaper': ['ipc', 'cortetsu-wallpaper', 'set'],
        'panels': {'lanzador': ['drawers', 'toggle', 'launcher'],
                   'notificaciones': ['drawers', 'toggle', 'sidebar'],
                   'panel': ['drawers', 'toggle', 'dashboard'],
                   'ajustes': ['drawers', 'toggle', 'settings']},
        'views': {'ajustes': ['drawers', 'toggle', 'settings'], 'hardware': ['hardware', 'open'],
                  'fondos': ['wallpapermanager', 'open'], 'teclas': ['cheatsheet', 'toggle']},
    },
    'caelestia': {
        # Its CLI finds the shell as config "caelestia", so it runs from there.
        'shell': '/home/agent/.config/quickshell/caelestia/shell.qml',
        'env': {'QML_IMPORT_PATH': '/workspace/lib/qt6/qml', 'LD_LIBRARY_PATH': '/workspace/lib',
                'PATH': '/workspace/bin:/usr/local/bin:/usr/bin'},
        'bar': 'caelestia-drawers',
        'wallpaper': ['caelestia', 'wallpaper', 'set'],
        'panels': {'lanzador': ['drawers', 'toggle', 'launcher'],
                   'notificaciones': ['drawers', 'toggle', 'sidebar'],
                   'panel': ['drawers', 'toggle', 'dashboard'],
                   'ajustes': ['nexus', 'open']},
    },
}


def p95(xs):
    """Nearest rank: the 29th of 30."""
    return sorted(xs)[math.ceil(0.95 * len(xs)) - 1]


def observed(samples):
    """Mean of what was read, None when nothing was: absent is not zero."""
    xs = [x for x in samples if x is not None]
    return {'mean': statistics.mean(xs) if xs else None, 'read': len(xs), 'absent': len(samples) - len(xs)}


def summary(runs):
    out = {}
    for key in dict.fromkeys(k for r in runs for k in r):
        xs = [r[key] for r in runs if isinstance(r.get(key), (int, float))]
        if xs:
            out[key] = {'n': len(xs), 'median': round(statistics.median(xs), 1), 'p95': round(p95(xs), 1),
                        'stdev': round(statistics.stdev(xs), 1) if len(xs) > 1 else 0,
                        'min': round(min(xs), 1), 'max': round(max(xs), 1)}
    return out


# --- inside the realm ------------------------------------------------------

def rollup(pid):
    f = {}
    for line in Path(f'/proc/{pid}/smaps_rollup').read_text().splitlines()[1:]:
        k, _, v = line.partition(':')
        f[k] = int(v.split()[0]) / 1024
    return {'pss_mib': f['Pss'], 'own_heap_mib': f['Pss_Anon'] + f.get('SwapPss', 0), 'pss_file_mib': f['Pss_File']}


def cgroup():
    rel = Path('/proc/self/cgroup').read_text().strip().split('::')[1]
    return Path('/sys/fs/cgroup') / rel.lstrip('/')


def cpu_usec(cg):
    return int(re.search(r'usage_usec (\d+)', (cg / 'cpu.stat').read_text())[1])


def procs(exclude=()):
    return {int(p) for p in os.listdir('/proc') if p.isdigit()} - {1, os.getpid(), *exclude}


def switches():
    """Context switches of every thread, by process and thread name."""
    total = collections.Counter()
    for path in glob.glob('/proc/[0-9]*/task/*/status'):
        if path.split('/')[2] in ('1', str(os.getpid())):
            continue
        try:
            status = Path(path).read_text()
            name = Path(path).parents[2].joinpath('comm').read_text().strip() + '/' + status.split('\n', 1)[0][6:]
            total[name] += sum(int(x) for x in re.findall(r'ctxt_switches:\s+(\d+)', status))
        except OSError:
            pass
    return total


def gpu():
    busy = nvidia = None
    for card in Path('/sys/class/drm').glob('card[0-9]'):
        dev = card / 'device'
        driver = (dev / 'driver').resolve().name
        active = (dev / 'power/runtime_status').read_text().strip() == 'active'
        if driver == 'nvidia':
            nvidia = 100.0 * active
        elif active and (dev / 'gpu_busy_percent').exists():
            busy = int((dev / 'gpu_busy_percent').read_text())
    return busy, nvidia


class Shell:
    def __init__(self, kind):
        self.k = KINDS[kind]
        self.env = {**os.environ, **self.k['env']}

    def ipc(self, *args):
        return subprocess.run(['/usr/bin/qs', 'ipc', '--path', self.k['shell'], *args], env=self.env,
                              capture_output=True, text=True)

    def start(self):
        """Launch and return milliseconds to each milestone."""
        # A killed Caelestia leaves its lock. Every realm run has its own PID
        # namespace, so the next shell gets the same PID, takes the lock for a
        # live one and waits 5 s. In a session the PID differs and it does not.
        (Path(os.environ['XDG_RUNTIME_DIR']) / 'caelestia/shell.lock').unlink(missing_ok=True)
        base = os.environ['XDG_RUNTIME_DIR'] + '/hypr/' + os.environ['HYPRLAND_INSTANCE_SIGNATURE']
        events = socket.socket(socket.AF_UNIX); events.connect(base + '/.socket2.sock')
        marks, done = {}, threading.Event()

        def layers():
            buf = b''
            while not done.is_set():
                buf += events.recv(4096)
                now = time.monotonic()
                *lines, buf = buf.split(b'\n')
                for line in lines:
                    if line == b'openlayer>>' + self.k['bar'].encode():
                        marks.setdefault('bar', now)
                        return

        def log():
            for line in self.p.stdout:
                if 'Configuration Loaded' in line:
                    marks.setdefault('loaded', time.monotonic())
                elif 'Failed to load' in line or 'unavailable' in line:
                    sys.stderr.write(line)
        t0 = time.monotonic()
        self.p = subprocess.Popen(['/usr/bin/qs', '--no-color', '--path', self.k['shell']], env=self.env,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        for f in (layers, log):
            threading.Thread(target=f, daemon=True).start()
        restarts = 0
        while time.monotonic() - t0 < 30 and not {'bar', 'loaded'} <= marks.keys():
            if (self.p.poll() or 0) < 0 and restarts < 5:
                restarts += 1
                set_qml_cache('empty'); time.sleep(1)
                self.p = subprocess.Popen(self.p.args, env=self.env, stdout=subprocess.PIPE,
                                          stderr=subprocess.STDOUT, text=True)
                threading.Thread(target=log, daemon=True).start()
            time.sleep(0.002)
        while time.monotonic() - t0 < 30 and self.ipc('show').returncode:
            pass
        marks['ipc'] = time.monotonic()
        done.set()
        assert {'bar', 'loaded'} <= marks.keys(), f'el shell no arrancó: {sorted(marks)}'
        return {'restarts': restarts, **{f'{k}_ms': (v - t0) * 1000 for k, v in marks.items()}}

    def stop(self):
        kill_namespace()


def kill_namespace():
    # Only ever inside the realm's own PID namespace: bwrap is PID 1 there.
    assert Path('/proc/1/comm').read_text().strip() == 'bwrap'
    for pid in procs():
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    while True:
        try:
            if os.waitpid(-1, os.WNOHANG)[0] == 0:
                break
        except ChildProcessError:
            break
    time.sleep(0.5)


def clear_caches():
    for path in glob.glob('/home/agent/.cache/*'):
        shutil.rmtree(path, ignore_errors=True)


def set_qml_cache(state):
    """`installed` needs weston in the realm's PATH, like the installer."""
    cache = Path('/home/agent/.cache/quickshell/qmlcache')
    shutil.rmtree(cache, ignore_errors=True)
    if state == 'empty':
        return
    subprocess.run(['/workspace/cortetsu/bin/check-qml-compile.sh', '--warm', '/workspace/dist/runtime'],
                   check=True, stdout=subprocess.DEVNULL)
    if state != 'corrupt':
        return
    for i, f in enumerate(sorted(cache.iterdir())):
        data = bytearray(f.read_bytes())
        if i % 3 == 0:
            data = data[:len(data) // 2]
        elif i % 3 == 1:
            data[len(data) // 2:] = os.urandom(len(data) - len(data) // 2)
        else:
            data = bytearray(os.urandom(len(data)))
        f.write_bytes(data)


def inside(a):
    sh, runs = Shell(a.kind), []
    cg = cgroup()
    if a.mode == 'prepare':
        if a.kind == 'cortetsu':
            set_qml_cache('installed')  # the shell itself never writes it
        sh.start(); time.sleep(5)
        w = sh.k['wallpaper']
        r = sh.ipc('call', *w[1:], a.wallpaper) if w[0] == 'ipc' else subprocess.run([*w, a.wallpaper], env=sh.env)
        time.sleep(6)
        maps = Path(f'/proc/{sh.p.pid}/maps').read_text()
        runs.append({'wallpaper_rc': r.returncode,
                     'foreign_libs': sorted({m for m in re.findall(r'/usr/lib\S*[Cc]aelestia\S*', maps)})})
    elif a.mode == 'start':
        for i in range(a.n + (not a.cold)):
            if a.first:
                clear_caches()
            if a.qml_cache:
                set_qml_cache(a.qml_cache)
            u0 = cpu_usec(cg)
            try:
                run = sh.start()
            except AssertionError as error:
                # A start that fails is a result, not a sample to leave out.
                runs.append({'error': str(error)}); sh.stop()
                continue
            time.sleep(max(0, 5 - run['ipc_ms'] / 1000))
            run['cpu_5s_ms'] = (cpu_usec(cg) - u0) / 1000
            run |= rollup(sh.p.pid)
            sh.stop()
            if a.cold or i:
                runs.append(run)
    elif a.mode == 'idle':
        sh.start(); time.sleep(a.settle)
        for _ in range(a.n):
            before = seen = procs(); w0, u0, t0 = switches(), cpu_usec(cg), time.monotonic()
            self0 = time.process_time(); g = []
            while time.monotonic() - t0 < a.seconds:
                seen = seen | procs(); g.append(gpu()); time.sleep(0.2)
            dt = time.monotonic() - t0
            own = (time.process_time() - self0) * 1000
            igpu, dgpu = (observed([x[i] for x in g]) for i in (0, 1))
            woken = switches() - w0
            runs.append({'cpu_ms_per_min': ((cpu_usec(cg) - u0) / 1000 - own) * 60 / dt,
                         'wakeups_per_s': woken.total() / dt,
                         'threads': {k: round(v / dt, 2) for k, v in woken.most_common(12)}, **rollup(sh.p.pid),
                         'procs': len(before), 'spawned': len(seen - before),
                         'igpu_busy_pct': igpu['mean'], 'igpu_read': igpu['read'], 'igpu_absent': igpu['absent'],
                         'dgpu_awake_pct': dgpu['mean'], 'dgpu_read': dgpu['read'], 'dgpu_absent': dgpu['absent']})
    elif a.mode == 'notify':
        # Each attempt starts from the same history: it is made once per size,
        # its file is kept, and every attempt gets that file and a new shell.
        store = Path(sh.env.get('XDG_STATE_HOME', '/home/agent/.local/state')) / a.kind / 'notifs.json'

        def send(first, count, pause):
            for i in range(first, first + count):
                subprocess.run(['notify-send', '-a', f'App {i % 8}', '-t', '1000', f'Aviso {i}', 'Texto de prueba'], env=sh.env)
                time.sleep(pause)

        def shell_ms():
            f = Path(f'/proc/{sh.p.pid}/stat').read_text().rsplit(')', 1)[1].split()
            return (int(f[11]) + int(f[12])) * 1000 / os.sysconf('SC_CLK_TCK')

        def act(i):
            """ms from a click on the action of a popup to the sender being told. None: it never was."""
            sender = subprocess.Popen(['notify-send', '-a', 'Acción', '-t', '8000', '-A', 'ok=Aceptar', '-w', f'Pregunta {i}', 'Texto de prueba'],
                                      env=sh.env, stdout=subprocess.PIPE, text=True)
            time.sleep(0.8)
            t = time.monotonic()
            subprocess.run(['/home/agent/realm-input', 'click', '1641', '112', '1920', '1080', 'left'], env=sh.env, check=True, capture_output=True)
            try:
                told = sender.communicate(timeout=4)[0].strip() == 'ok'
            except subprocess.TimeoutExpired:
                sender.kill(); told = False
            ms = (time.monotonic() - t) * 1000
            # A popup under the pointer does not expire: the next ones would pile up below it.
            subprocess.run(['/home/agent/realm-input', 'move', '200', '800', '1920', '1080'], env=sh.env, check=True, capture_output=True)
            time.sleep(0.5)
            return ms if told else None

        def stored(wanted):
            """How many the file holds, once it stops short of `wanted` or gives up."""
            end, held = time.monotonic() + 30, 0
            while time.monotonic() < end:
                try:
                    data = json.loads(store.read_text())
                    held = len(data if isinstance(data, list) else data.get('notifications', data.get('items', [])))
                except (OSError, ValueError):
                    held = 0
                if held >= wanted:
                    break
                time.sleep(0.5)
            return held
        for history in map(int, a.history.split(',')):
            store.unlink(missing_ok=True)
            sh.start(); time.sleep(8)
            send(0, history, 0.01); time.sleep(12)
            held = stored(history)
            assert held == history, f'se pidieron {history} avisos y hay {held}'
            sh.stop()
            kept = store.read_bytes() if store.exists() else None
            samples, own, counts, pss, acted = [], [], [], [], []
            for _ in range(a.n):
                store.unlink(missing_ok=True)
                if kept is not None:
                    store.write_bytes(kept)
                sh.start(); time.sleep(12)
                counts.append(stored(history))
                idle0 = cpu_usec(cg); time.sleep(10); idle = (cpu_usec(cg) - idle0) / 10
                u0, t0, s0 = cpu_usec(cg), time.monotonic(), shell_ms()
                send(history, 10, 0.5); time.sleep(3)
                own.append((shell_ms() - s0) / 10)
                samples.append({'ms': ((cpu_usec(cg) - u0) - idle * (time.monotonic() - t0)) / 10000})
                pss.append(rollup(sh.p.pid)['pss_mib'])
                for i in range(a.actions):
                    acted.append(act(i))
                sh.stop()
            assert set(counts) == {history}, f'la población cambió entre intentos: {counts}'
            runs.append({'name': f'{history} guardados', **summary(samples)['ms'], 'history': counts,
                         'raw_ms': [x['ms'] for x in samples], 'raw_shell_ms': own, **({'raw_action_ms': acted} if acted else {}),
                         'shell_ms': statistics.median(own), 'pss_mib': statistics.median(pss)})
    elif a.mode == 'panels':
        for _ in range(a.n):
            sh.start(); time.sleep(8)
            run = {'reposo': rollup(sh.p.pid)['pss_mib']}
            for i in range(6):
                subprocess.run(['notify-send', '-a', ('Correo', 'Chat')[i % 2], f'Aviso {i + 1}', 'Texto de prueba'], env=sh.env)
            if a.shots:
                time.sleep(1); subprocess.run(['grim', '/home/agent/avisos.png'])
            for name, call in sh.k['panels'].items():
                r = sh.ipc('call', *call)
                assert r.returncode == 0, (name, r.stdout, r.stderr)
                time.sleep(3)
                run[name] = rollup(sh.p.pid)['pss_mib']
                if a.shots:
                    subprocess.run(['grim', f'/home/agent/{name}.png'])
                if call[1] == 'toggle':
                    sh.ipc('call', *call); time.sleep(1)
            run['pico_rss'] = int(re.search(r'VmHWM:\s+(\d+)', Path(f'/proc/{sh.p.pid}/status').read_text())[1]) / 1024
            sh.stop(); runs.append(run)
    elif a.mode == 'open':
        for after in map(float, a.after.split(',')):
            for _ in range(a.n):
                for name, call in sh.k['views'].items():
                    sh.start(); time.sleep(after)
                    events = socket.socket(socket.AF_UNIX); events.settimeout(15)
                    events.connect(f"{os.environ['XDG_RUNTIME_DIR']}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket2.sock")
                    t, seen = time.monotonic(), b''
                    asked = subprocess.Popen(['/usr/bin/qs', 'ipc', '--path', sh.k['shell'], 'call', *call], env=sh.env, stdout=subprocess.DEVNULL)
                    while b'openwindow>>' not in seen:
                        seen += events.recv(4096)
                    runs.append({f'{name} a {after:g} s': (time.monotonic() - t) * 1000})
                    assert asked.wait(10) == 0, call
                    events.close(); sh.stop()
    elif a.mode == 'pictures':
        walls = Path('/home/agent/Imágenes/Wallpapers'); walls.mkdir(parents=True, exist_ok=True)
        subprocess.run(['magick', '-size', '3840x2160', 'plasma:fractal', '-quality', '85', str(walls / 'muro-00.jpg')], check=True, timeout=60)
        picture = (walls / 'muro-00.jpg').read_bytes()
        for i in range(1, 24):
            (walls / f'muro-{i:02}.jpg').write_bytes(picture)
        (walls / 'muro-rota.jpg').write_bytes(picture[:900])
        (walls / 'muro-denegada.jpg').write_bytes(picture); (walls / 'muro-denegada.jpg').chmod(0)
        sh.start(); time.sleep(8)
        for _ in range(a.n):
            assert sh.ipc('call', 'wallpapermanager', 'open').returncode == 0
            time.sleep(0.8)
            for key in ['Tab'] * 3 + ['Down'] * 12 + ['Up'] * 12:
                subprocess.run(['wtype', '-k', key], env=sh.env, check=True); time.sleep(0.03)
            assert sh.ipc('call', 'wallpapermanager', 'close').returncode == 0
            time.sleep(1)
            runs.append(rollup(sh.p.pid))
        # MiB per walk over the second half, past the caches of the first visits.
        ys = [r['own_heap_mib'] for r in runs[len(runs) // 2:]]
        if len(ys) > 1:
            runs[-1]['slope_mib'] = statistics.linear_regression(range(len(ys)), ys).slope
        sh.stop()
    elif a.mode == 'cli':
        sh.start(); time.sleep(5)
        for name, cmd in json.loads(a.commands).items():
            times = []
            for _ in range(a.n + 3):
                t = time.monotonic(); r = subprocess.run(cmd, env=sh.env, capture_output=True)
                times.append((time.monotonic() - t) * 1000)
            tr = '/home/agent/strace.txt'
            subprocess.run(['/usr/bin/strace', '-f', '-qq', '-o', tr, *cmd], env=sh.env, capture_output=True)
            trace = Path(tr).read_text(errors='replace').splitlines()
            runs.append({'name': name, 'cmd': ' '.join(cmd), 'rc': r.returncode, **summary([{'ms': x} for x in times[3:]])['ms'],
                         'execs': sum('execve(' in l and l.rstrip().endswith('= 0') for l in trace), 'syscalls': len(trace)})
    kill_namespace()
    print('RESULT ' + json.dumps(runs))


# --- host ------------------------------------------------------------------

def first(pattern):
    for path in sorted(glob.glob(pattern)):
        try:
            return Path(path).read_text().strip()
        except OSError:
            pass


def conditions():
    return {'power_online': {Path(path).parent.name: first(path) for path in glob.glob('/sys/class/power_supply/*/online')},
            'platform_profile': first('/sys/firmware/acpi/platform_profile'),
            'governor': first('/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor'),
            'epp': first('/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference'),
            'nvidia': next((first(d + '/power/runtime_status') for d in glob.glob('/sys/bus/pci/drivers/nvidia/0*')), None),
            'load': os.getloadavg(), 'time': time.strftime('%FT%T%z')}


def environment():
    """What two series must share to be compared. None: could not be read."""
    def out(*cmd):
        try:
            return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout.strip().splitlines()[0]
        except (OSError, IndexError, subprocess.TimeoutExpired):
            return None
    return {'instrument': hashlib.sha256(Path(__file__).read_bytes()).hexdigest()[:16], 'kernel': os.uname().release,
            'packages': {p: out('pacman', '-Q', p) for p in ('qt6-base', 'qt6-declarative', 'quickshell', 'quickshell-git', 'hyprland', 'mesa')},
            **conditions()}


class Conditions:
    """What may change halfway through a block, read from sysfs every few
    seconds: it costs the same to both versions and starts no process."""
    def __init__(self, every=5):
        self.every, self.seen, self.stop = every, [], threading.Event()
        self.thread = threading.Thread(target=self.watch, daemon=True)

    def watch(self):
        while not self.stop.is_set():
            self.seen.append(conditions())
            self.stop.wait(self.every)

    def __enter__(self):
        self.thread.start()
        return self

    def __exit__(self, *_):
        self.stop.set(); self.thread.join()


# Not what is built or what builds it: they change without changing the shell.
NOT_INPUTS = ('docs/', '.realm-data/', '.codebase-memory/', '.github/', 'CLAUDE.md', 'AGENTS.md')


def digest(root, names):
    """One hash for the names and the contents of some files."""
    total = hashlib.sha256()
    for name in sorted(names):
        path = Path(root, name)
        data = os.readlink(path).encode() if path.is_symlink() else path.read_bytes() if path.is_file() else b'\0gone'
        total.update(name.encode() + b'\0' + hashlib.sha256(data).digest())
    return total.hexdigest()


def identity(tree):
    """What a tree holds and what was built from it. HEAD alone does not say:
    an edit that is not committed, or a new file, is built too."""
    def git(*args):
        r = subprocess.run(['git', '-C', str(tree), *args], capture_output=True, text=True)
        return r.stdout if r.returncode == 0 else None

    def inputs(names):
        return [n for n in names if n and not n.startswith(NOT_INPUTS)]
    listed, status = git('ls-files', '-zco', '--exclude-standard'), git('status', '--porcelain', '-z', '--untracked-files=all', '--no-renames')
    dirty = None if status is None else inputs(entry[3:] for entry in status.split('\0'))
    runtime, native = Path(tree, 'dist/runtime'), Path(tree, 'dist/native')
    try:
        built = json.loads((runtime / 'BUILD.json').read_text())
    except (OSError, ValueError):
        built = {}
    made = [str(f.relative_to(tree)) for root in (runtime, native) if root.is_dir()
            for f in root.rglob('*') if f.is_file() and f.name not in ('BUILD.json', 'BUILD_ID')]
    return {'source': {'sha': (git('rev-parse', 'HEAD') or '').strip() or None, 'tree': (git('rev-parse', 'HEAD^{tree}') or '').strip() or None,
                       'dirty': dirty, 'inputsDigest': None if listed is None else digest(tree, inputs(listed.split('\0')))},
            'build': {'artifactDigest': digest(tree, made) if made else None, 'generation': built.get('buildId'),
                      'revision': built.get('repositoryRevision')}}


def toolchain():
    def out(*cmd):
        try:
            return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout.strip() or None
        except (OSError, subprocess.TimeoutExpired):
            return None
    return {'rustc': out('rustc', '--version'), 'go': out('go', 'version')}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('mode', choices=['start', 'idle', 'panels', 'notify', 'open', 'pictures', 'cli', 'prepare'])
    ap.add_argument('--shell', action='append', default=[], metavar='LABEL=DIR')
    ap.add_argument('-n', type=int, default=5)
    ap.add_argument('--seconds', type=float, default=60); ap.add_argument('--settle', type=float, default=300)
    ap.add_argument('--history', default='0,64,300,1000', help='notify: already received at each step')
    ap.add_argument('--actions', type=int, default=0, help='notify: popups answered with a click after each attempt, at 1920x1080')
    ap.add_argument('--after', default='2.6,9', help='open: seconds from the bar')
    ap.add_argument('--size', default='1920x1080'); ap.add_argument('--wallpaper', help='image copied into each realm')
    ap.add_argument('--cold', action='store_true'); ap.add_argument('--first', action='store_true')
    ap.add_argument('--qml-cache', choices=['empty', 'corrupt', 'installed']); ap.add_argument('--shots', metavar='DIR')
    ap.add_argument('--commands', help='cli: JSON {label: {name: [argv]}}'); ap.add_argument('--out')
    ap.add_argument('--phase'); ap.add_argument('--case', help='bench the block belongs to, as B05')
    ap.add_argument('--inside', action='store_true', help=argparse.SUPPRESS); ap.add_argument('--kind', help=argparse.SUPPRESS)
    a = ap.parse_args()
    a.cold = a.cold or a.first
    if a.inside:
        try:
            return inside(a)
        finally:
            # A shell left behind would keep the realm, and this error, waiting.
            kill_namespace()
    repo = Path(__file__).resolve().parents[2]
    realm = str(repo / 'agent-realms/bin/agent-realm')
    before, tools = environment(), toolchain()
    commands = json.loads(Path(a.commands).read_text()) if a.commands else {}
    results = {}
    for item in a.shell:
        label, _, tree = item.partition('=')
        kind, name = label.split(':')[0], 'bench-' + label.replace(':', '-')
        width, height = a.size.split('x')
        subprocess.run([realm, 'start', name, '--width', width, '--height', height, '--ephemeral', '--lua',
                        '--workspace', tree, '--readonly-workspace'], check=True, stdout=subprocess.DEVNULL)
        try:
            home = Path.home() / '.local/share/cortetsu-agent-realms' / name / 'home'
            shutil.copy(__file__, home / 'bench.py')
            if a.actions:
                # The realm built it to start; only its supervisor can see it.
                shutil.copy(max(Path.home().glob('.cache/cortetsu-agent-realms/realm-input*'), key=os.path.getmtime), home / 'realm-input')
            wall = '/workspace/dist/runtime/assets/wallpaper.webp' if kind == 'cortetsu' else '/workspace/share/caelestia/wallpaper.webp'
            if a.wallpaper:
                wall = '/home/agent/wall' + Path(a.wallpaper).suffix
                shutil.copy(a.wallpaper, home / Path(wall).name)
            if kind == 'cortetsu':
                (home / '.local/bin').mkdir(parents=True, exist_ok=True)
                for helper in (Path(tree) / 'dist/native').iterdir():
                    (home / '.local/bin' / helper.name).symlink_to(f'/workspace/dist/native/{helper.name}')
                # These stay alive in a session. The realm has no system bus, so
                # they exit at once and the shell restarts them every second.
                for resident in ('dbus-monitor', 'systemd-inhibit', 'cortetsu-agents'):
                    path = home / '.local/bin' / resident
                    path.unlink(missing_ok=True)
                    path.write_text('#!/bin/sh\nexec sleep infinity\n'); path.chmod(0o755)
            else:
                # It locks after 180 s by default, before the idle samples start;
                # Cortetsu waits 15 min, so neither locks while measured.
                (home / '.config/caelestia').mkdir(parents=True, exist_ok=True)
                (home / '.config/caelestia/shell.json').write_text('{"general": {"idle": {"timeouts": []}}}')
                (home / '.config/quickshell').mkdir(parents=True, exist_ok=True)
                (home / '.config/quickshell/caelestia').symlink_to('/workspace/etc/quickshell/caelestia')

            def run(mode, *extra):
                r = subprocess.run([realm, 'run', name, '--', '/usr/bin/python3', '/home/agent/bench.py', mode, '--inside',
                                    '--kind', kind, *extra], capture_output=True, text=True)
                line = next((l for l in r.stdout.splitlines() if l.startswith('RESULT ')), None)
                if line is None:
                    sys.exit(f'{label}: {r.stdout[-2000:]}{r.stderr[-3000:]}')
                return json.loads(line[7:])
            block = {'schema': 1, 'phase': a.phase, 'case': a.case, 'block': label, **identity(tree),
                     'measurement': {'instrumentDigest': before['instrument'], 'mode': a.mode, 'size': a.size, 'cold': a.cold, 'first': a.first,
                                     'qmlCache': a.qml_cache, 'settle': a.settle if a.mode == 'idle' else None,
                                     'seconds': a.seconds if a.mode == 'idle' else None, 'unit': 'ms', 'clock': 'monotonic'}}
            block['build']['toolchain'] = tools
            entry = {'tree': tree, 'commit': block['source']['sha'], 'manifest': block, 'prepare': run('prepare', '--wallpaper', wall)[0]}
            cache = ['--qml-cache', a.qml_cache] if a.qml_cache and kind == 'cortetsu' else []
            opts = ['-n', str(a.n), '--seconds', str(a.seconds), '--settle', str(a.settle), '--history', a.history, '--after', a.after, '--actions', str(a.actions)]
            start = environment()
            with Conditions() as meanwhile:
                if a.mode == 'start' and a.cold:
                    runs = []
                    for _ in range(a.n):
                        subprocess.run(['sudo', '-n', 'sh', '-c', 'sync; echo 3 > /proc/sys/vm/drop_caches'], check=True)
                        runs += run('start', '-n', '1', '--cold', *(['--first'] if a.first else []), *cache)
                elif a.mode == 'cli':
                    runs = run('cli', *opts, '--commands', json.dumps(commands[kind]))
                elif a.mode != 'prepare':
                    runs = run(a.mode, *opts, *cache, *(['--shots', '1'] if a.shots else []))
                else:
                    runs = []
            failed = [r for r in runs if 'error' in r]
            block |= {'environment': {'before': start, 'during': meanwhile.seen, 'after': environment()}, 'excluded': failed,
                      'coverage': {'attempted': len(runs), 'valid': len(runs) - len(failed), 'missing': len(failed)}, 'decision': 'unmeasured'}
            if identity(tree) != {k: {x: y for x, y in block[k].items() if x != 'toolchain'} for k in ('source', 'build')}:
                block['source']['dirty'] = [*(block['source']['dirty'] or []), 'cambió durante la medida']
            if a.shots:
                for png in home.glob('*.png'):
                    Path(a.shots).mkdir(parents=True, exist_ok=True)
                    shutil.copy(png, Path(a.shots) / f'{label.replace(":", "-")}-{png.name}')
            entry['runs'] = runs
            if runs and 'name' not in runs[0]:
                entry['summary'] = summary(runs)
            results[label] = entry
        finally:
            subprocess.run([realm, 'stop', name], stdout=subprocess.DEVNULL)
    text = json.dumps({'mode': a.mode, 'cold': a.cold, 'first': a.first, 'qml_cache': a.qml_cache, 'size': a.size,
                       'environment': {'before': before, 'after': environment()}, 'results': results}, indent=1, ensure_ascii=False)
    if a.out:
        Path(a.out).write_text(text + '\n')
    for label, entry in results.items():
        print(label, 'prepare', entry['prepare'])
        for row in entry['runs'] if a.mode in ('cli', 'notify') else []:
            print(f"  {row['name']:<22} {row['median']:>8} p95 {row['p95']:>8} sd {row['stdev']:>6}  "
                  + (f"exec {row['execs']:>3}  sys {row['syscalls']:>6}  rc {row['rc']}" if a.mode == 'cli' else f"shell {row['shell_ms']:.1f} ms  PSS {row['pss_mib']:.0f} MiB"))
        if a.mode == 'idle':
            print('  despertares/s por hilo:', entry['runs'][-1]['threads'])
        for key, s in entry.get('summary', {}).items():
            print(f"  {key:<18} {s['median']:>8} p95 {s['p95']:>8} sd {s['stdev']:>6} ({s['min']}–{s['max']})")


if __name__ == '__main__':
    main()
