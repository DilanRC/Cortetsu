#!/usr/bin/env python3
"""Read-only idle baseline of cortetsu-shell (plan 4.0, F0).

Samples n windows of `--seconds` each: CPU from the service cgroup's
usage_usec, wakeups as context switches/s summed over every task of every
process in the cgroup (voluntary+nonvoluntary, a wakeup proxy), PSS of the
main `qs` from smaps_rollup (total, own heap = anon + swapped, and file-backed), and processes spawned during the window.
Never sends input, signals or IPC to the shell. Prints JSON with median/p95.
"""
import argparse, json, os, statistics, subprocess, time
from pathlib import Path

def prop(name):
    return subprocess.run(['systemctl', '--user', 'show', '-p', name, '--value', 'cortetsu-shell.service'],
                          capture_output=True, text=True, check=True).stdout.strip()

def switches(pids):
    total = 0
    for pid in pids:
        for task in Path(f'/proc/{pid}/task').glob('*'):
            try:
                for line in (task / 'status').read_text().splitlines():
                    if line.startswith(('voluntary_ctxt_switches', 'nonvoluntary_ctxt_switches')):
                        total += int(line.split()[1])
            except OSError:
                pass
    return total

def rollup_kib(pid):
    fields = {}
    for line in Path(f'/proc/{pid}/smaps_rollup').read_text().splitlines():
        key, _, rest = line.partition(':')
        if rest.strip().endswith('kB'):
            fields[key] = int(rest.split()[0])
    if 'Pss' not in fields:
        raise RuntimeError('no Pss')
    return fields

def memory_mib(pid):
    # Pss alone moves with memory pressure: swapped-out pages leave it and
    # reclaimed library pages are re-shared. The shell's own heap is
    # Pss_Anon + SwapPss, which does not depend on what else is running.
    f = rollup_kib(pid)
    if 'Pss_Anon' not in f:
        raise RuntimeError('no Pss_Anon')
    return {'pss_mib': f['Pss'] / 1024,
            'own_heap_mib': (f['Pss_Anon'] + f.get('SwapPss', 0)) / 1024,
            'pss_file_mib': f.get('Pss_File', 0) / 1024}

def p95(xs):
    s = sorted(xs)
    return s[min(len(s) - 1, round(0.95 * (len(s) - 1)))]

def main():
    ap = argparse.ArgumentParser(); ap.add_argument('-n', type=int, default=5); ap.add_argument('--seconds', type=float, default=60)
    a = ap.parse_args()
    cg = Path('/sys/fs/cgroup') / prop('ControlGroup').lstrip('/'); main_pid = int(prop('MainPID'))
    procs = lambda: {int(x) for x in (cg / 'cgroup.procs').read_text().split()}
    usage = lambda: int(next(l.split()[1] for l in (cg / 'cpu.stat').read_text().splitlines() if l.startswith('usage_usec')))
    runs = []
    for _ in range(a.n):
        seen = procs(); start = procs(); u0 = usage(); w0 = switches(start); t0 = time.monotonic()
        while time.monotonic() - t0 < a.seconds:
            seen |= procs(); time.sleep(0.2)
        dt = time.monotonic() - t0; end = procs()
        runs.append({'cpu_ms_per_min': (usage() - u0) / 1000 / dt * 60,
                     'wakeups_per_s': (switches(start & end) - w0) / dt if start <= end else None,
                     **memory_mib(main_pid), 'spawned': len(seen - start)})
    out = {'service_pid': main_pid, 'n': a.n, 'seconds': a.seconds, 'runs': runs, 'summary': {}}
    for k in ('cpu_ms_per_min', 'wakeups_per_s', 'pss_mib', 'own_heap_mib', 'pss_file_mib', 'spawned'):
        xs = [r[k] for r in runs if r[k] is not None]
        out['summary'][k] = {'median': statistics.median(xs), 'p95': p95(xs), 'min': min(xs), 'max': max(xs)}
    print(json.dumps(out, indent=1))

if __name__ == '__main__':
    main()
