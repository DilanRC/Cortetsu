#!/usr/bin/env python3
"""Read-only idle baseline of cortetsu-shell (plan 4.0, F0).

Samples n windows of `--seconds` each: CPU from the service cgroup's
usage_usec, wakeups as context switches/s summed over every task of every
process in the cgroup (voluntary+nonvoluntary, a wakeup proxy), PSS of the
main `qs` from smaps_rollup (total, own heap = anon + swapped, and file-backed),
processes spawned during the window, and GPU from sysfs only: amdgpu busy
percent (whole desktop) and the share of samples the NVIDIA dGPU was awake.
A metric with no data (no such GPU) is left out of the summary.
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

def mean_of(xs):
    xs = [x for x in xs if x is not None]
    return statistics.mean(xs) if xs else None


def gpus():
    """Per GPU, the sysfs files read each sample: amdgpu's busy percent and the
    PCI runtime status. Never nvidia-smi: it wakes a suspended dGPU."""
    found = []
    for card in sorted(Path('/sys/class/drm').glob('card[0-9]*')):
        if '-' in card.name:  # connectors (card1-HDMI-A-1)
            continue
        dev = card / 'device'
        driver = (dev / 'driver').resolve().name if (dev / 'driver').exists() else '?'
        found.append((driver, dev / 'gpu_busy_percent', dev / 'power' / 'runtime_status'))
    return found


def read_text_or_none(path):
    try:
        return path.read_text().strip()
    except (OSError, UnicodeDecodeError):
        return None


def gpu_sample(found):
    """(busy, nvidia_awake). Busy is the mean gpu_busy_percent of the awake
    cards that have it (only amdgpu does); reading it resumes a suspended
    Radeon, so a sleeping card is never read."""
    busy, awake = [], []
    for driver, busy_file, status_file in found:
        active = read_text_or_none(status_file) == 'active'
        if driver == 'nvidia':
            awake.append(active)
        elif active and busy_file.exists():
            value = read_text_or_none(busy_file)
            if value is not None and value.isdigit():
                busy.append(int(value))
    return (statistics.mean(busy) if busy else None, any(awake) if awake else None)


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('-n', type=int, default=5); ap.add_argument('--seconds', type=float, default=60)
    a = ap.parse_args()
    cg = Path('/sys/fs/cgroup') / prop('ControlGroup').lstrip('/'); main_pid = int(prop('MainPID'))
    procs = lambda: {int(x) for x in (cg / 'cgroup.procs').read_text().split()}
    usage = lambda: int(next(l.split()[1] for l in (cg / 'cpu.stat').read_text().splitlines() if l.startswith('usage_usec')))
    runs = []; found = gpus()
    for _ in range(a.n):
        seen = procs(); start = procs(); u0 = usage(); w0 = switches(start); t0 = time.monotonic()
        busy_samples, awake_samples = [], []
        while time.monotonic() - t0 < a.seconds:
            seen |= procs()
            busy, awake = gpu_sample(found)
            busy_samples.append(busy)
            awake_samples.append(None if awake is None else 100.0 * awake)
            time.sleep(0.2)
        dt = time.monotonic() - t0; end = procs()
        runs.append({'cpu_ms_per_min': (usage() - u0) / 1000 / dt * 60,
                     'wakeups_per_s': (switches(start & end) - w0) / dt if start <= end else None,
                     **memory_mib(main_pid), 'spawned': len(seen - start),
                     # Whole desktop, not only the shell: the compositor and
                     # every client draw on the same iGPU.
                     'igpu_busy_pct': mean_of(busy_samples),
                     'dgpu_awake_pct': mean_of(awake_samples)})
    out = {'service_pid': main_pid, 'n': a.n, 'seconds': a.seconds, 'runs': runs, 'summary': {}}
    for k in ('cpu_ms_per_min', 'wakeups_per_s', 'pss_mib', 'own_heap_mib', 'pss_file_mib', 'spawned', 'igpu_busy_pct', 'dgpu_awake_pct'):
        xs = [r[k] for r in runs if r[k] is not None]
        if not xs:
            continue
        out['summary'][k] = {'median': statistics.median(xs), 'p95': p95(xs), 'min': min(xs), 'max': max(xs)}
    print(json.dumps(out, indent=1))

if __name__ == '__main__':
    main()
