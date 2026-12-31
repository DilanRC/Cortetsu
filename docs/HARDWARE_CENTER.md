# Cortetsu Hardware Center

Branch: `feature/hardware-center`

## Goal

Native, theme-adaptive hardware dashboard opened with `Super+H`. It is a normal
window of the desktop (`SurfaceWindowsHost.qml`): it can be moved, tiled or left
on another workspace, and no other surface closes it. `Super+H`, Escape, its X
or the window manager do. On a workspace nobody sees, it stops measuring.

## Resource model

- `HardwareController.qml` is always loaded and only tracks open/close state.
- `hardware/Wrapper.qml` creates `Content.qml` the first time it opens on a
  screen and keeps it. `WarmUp.qml` compiles it once the shell is up. The page
  shown is created on demand and destroyed when another tab is selected.
- `hardware/HardwareTelemetry.qml` is the only source of main telemetry. It owns
  the probe process, its timer, the reading and the histories; pages bind to it
  and start nothing themselves.
- Main telemetry samples every 1500 ms while the panel is visible and not at all
  while it is closed. The last reading and its histories are kept for reopening.
- A sample carries the five most active processes. Only the Processes page asks
  for the whole table, which is about 98 % of a full sample (125 KB against 4 KB).
- `status` is `loading`, `live`, `stale` (a run failed, an older reading is still
  shown) or `error` (no run has produced a reading). A run that outlives four
  intervals is ended and reported as a failure.
- Power and Energy pages use an on-demand power helper only while those pages exist.
- Automatic AC/battery switching is separate and **disabled by default**. It
  starts `cortetsu-power-auto.service` only after explicit user opt-in on page 7.

## Pages

1. **Resumen** — the verdict first, then the machine. See "Summary page" below.
2. **Rendimiento** — CPU, memory, network, disk and one graph per GPU, each with its scale and min/average/max. The newest sample sits at the right edge and a short history starts there instead of being stretched. CPU cycles Total → Núcleo 0 → Núcleo 1…; memory toggles cache/swap.
3. **Procesos** — sortable table (CPU, RSS, PID, name) over every readable process, multi-term search, list freeze, `Up`/`Down`/`PageUp`/`PageDown` selection and a detail panel with Pausar/Reanudar, Interrumpir, Terminar and Forzar cierre. Each acts at once, on any process of any user, with no confirmation and no password; see [Signals to any process](#señales-a-procesos-ajenos). When the selected process ends, the selection stays empty until you choose another row, so the second press of a double click reaches nobody. The RSS column shows resident bytes from `statm` (MiB with one decimal, GiB with two above 1 GiB) or, in percentage mode, their share of RAM; neither is derived from the other. The detail panel adds a memory breakdown for the selected process only, all from one `smaps_rollup` read: the exact RSS, PSS, private pages (`Private_Clean + Private_Dirty`), anonymous PSS (`Pss_Anon`), swap (`Swap` of `smaps_rollup`, which includes swapped shared memory) and THP (`AnonHugePages`), each with a tooltip. RSS, PSS and swap overlap or exclude each other in different ways and are never added together. A field the kernel does not give (another user's process, a kernel thread) reads «No disponible», never 0. A zombie (state Z) has already exited and only waits for its parent to collect its status: no signal reaches it, so the four actions are disabled and the panel names the parent PID. It leaves the list when the parent reaps it or exits. The selection keys act on the list once it has focus (click a row or `Tab` to it); from the search field they do nothing.
4. **Sensores** — temperatures against their limits, load per core, fan RPM and battery readings. A sensor the machine does not expose says so instead of showing zero.
5. **E/S** — root filesystem, block devices with throughput, IOPS and totals, and the network interface with rates, totals, IPv4, MAC and Wi-Fi data.
   Under the network card sits **Unidades extraíbles** (F5 H-1): USB sticks, SD cards and other removable volumes with label, filesystem, size, mount point and use, and **Montar**, **Desmontar** and **Expulsar** without root. See [Removable volumes](#removable-volumes). That panel sits under the network card, together with **Puertos en escucha** (F5 H-3): see [Listening ports](#listening-ports).
6. **Energía** — Power Profiles choice (three options, the active one marked), CPU driver/governor/EPP/platform profile, AC and battery state, and one panel per GPU.
7. **Automatización** — optional AC/battery/low-battery profile rules, the low-battery threshold, current state and the last five events. Disabled until explicitly enabled.
8. **Consumo** — battery/CPU/GPU power figures and their histories, battery energy and health, and the estimated remaining or charge time when the kernel exposes enough data.
9. **Arranque** — inventory of XDG autostart, user/system systemd units, Hyprland Lua startup callbacks and Cortetsu-owned processes, filtered by source and state chips. XDG user entries and manageable user units can be disabled for future logins; system units and source-owned entries are read only.
10. **Sistema** — what the machine is: manufacturer, model, SKU, board, chassis and BIOS read once from `/sys/class/dmi/id` (world-readable; the serial number is root-only and not read), the OS from `/etc/os-release`, and kernel, host, uptime, CPU, memory, GPUs and screens from the shared reading. **Copiar información** puts it on the clipboard as `label: value` lines, missing facts left out. `Fn+Esc` opens the center here.

### Icons of processes and services

Procesos, «Mayor consumo», «Quién usa la NVIDIA», the failed units and Arranque
put an icon beside each name. `services/ProcessIcon.js` decides it:

1. An installed application shows its own icon. The match is by exact name (the
   program, its folder, a script behind a shell or Electron, Steam's `AppId`)
   against the desktop entries, never by resemblance.
2. Cortetsu's own programs show the Cortetsu mark.
3. Anything else shows a Material glyph for what it does: audio, network, keys,
   disks, containers, kernel threads and so on. A program it does not know shows
   the terminal; a unit it does not know, the settings glyph.

In Arranque, a Cortetsu component that runs someone else's program (`nmcli
monitor`, `cava`) shows the glyph of that program: the source filter already
says whose it is.

`services/ProcessIcons.qml` indexes the entries once per finished scan.
`CortetsuAppIcon` falls back to the glyph when an icon file cannot be read.
To teach it a subject, add a line to `KINDS`; for a helper whose name does not
contain its application's, add it to `ALIASES`. **Puertos en escucha** keeps its
own icon, which tells whether the port is exposed.

Every page is built from the same three pieces: `Panel.qml` (the glass
surface), `FactRow.qml` (label and value, "No disponible" when the value is
empty) and `HistoryGraph.qml`. Values go through `Format.js`, so an unknown
reading never renders as `0` or `NaN`. Lists that follow a reading use an
index or a keyed `ScriptModel`, so rows update in place.

Keyboard: `1`–`9` switches to pages 1–9, `0` opens Sistema, `R` refreshes main telemetry and `Esc` closes.
`Tab` walks the header buttons, the tabs and then every block of the page in
reading order; `Enter`, `Return` or `Space` activates the focused one.
There is also an explicit close button. Clicking empty space inside the panel does
not close it; only clicking outside the panel, `Esc`, the close button or
`Super+H` closes/toggles it.

The page shown belongs to the seat, not to a screen (`CortetsuShellState.hardwarePage`):
the center reopens where it was left and on any monitor. `Fn+Esc`
(`cortetsu:hardwareSystem`) opens it on Sistema, switches to Sistema when it
shows another page, and closes it when it already shows Sistema. Like OMEN it
does nothing over a fullscreen window on the focused monitor, and a second
report within 400 ms is dropped (`Navigation.js`: `pageAction`, `acceptPress`).
IPC: `qs ipc call hardwarePage show system` (no fullscreen guard) and
`hardwarePage current`.

Arranque scans when its page opens or when **Actualizar** is selected. It shows
system services read only and keeps XDG global files untouched by writing a
user override. User systemd toggles affect the next login; an active process is
left running. Active user services offer a separate **Detener ahora** action
with explicit confirmation. Every successful action is re-scanned and recorded
without copying command arguments into the history.

Cortetsu process starts are declared by component in
`cortetsu/bin/cortetsu-startup`, with startup phase, condition, command and live
execution state kept separately. The drift test covers bound `running` states,
`Component.onCompleted` starts, startup timers, detached commands and helper
calls reached from those startup callbacks. Each producer marks its registry
entry in QML. Dynamic commands that cannot be matched exactly show an unknown
execution state. On-demand queries stay labeled as on-demand and are excluded
from autostart counts.
`enabled` is persistent and `enabled-runtime` is temporary. `linked` and
`linked-runtime` only make a unit available through a symlink; they do not
enable automatic start, so Arranque labels them as linked and groups them with
special, non-toggleable states. `static`, `indirect`, `generated`, `transient`
and `alias` are also non-toggleable. Target relationships are shown as
installation configuration only for `enabled` or `enabled-runtime` units.
`TriggeredBy` shows possible socket/timer/path activators without claiming they
caused a past run. Startup inventory refreshes on demand and Hardware Center
telemetry polling stops when the panel closes.

For read-only systemd inspection, use `show`, `is-enabled`, `list-unit-files`,
`cat` and `list-dependencies`. Never use `systemctl enable --dry-run` or
`systemctl disable --dry-run` as read-only checks; those operations can change
unit symlinks.

Keybind changes are written only to the user's Caelestia files. Every change
creates a snapshot under `~/.local/share/cortetsu/upstream/snapshots/keybinds/`.
If Hyprland rejects the reload or the new combination is missing, the helper
restores the previous files automatically.

## Summary page

It answers four questions in this order: is everything fine, how is the machine
now, does anything need attention, and where to go to act on it.

1. **Verdict.** `Health.js` evaluates the reading against fixed limits and
   returns a level and a list of issues. Each issue names the metric, its value
   and the page that explains it; the page owns the wording. The strip reads
   "Todo en orden" when nothing is flagged, and otherwise lists each issue as a
   row that opens its page. A reading that stopped updating is announced there
   with a retry.
2. **Load.** CPU usage with temperature, frequency, load average and the last
   two minutes of history, then one row per detected GPU.
3. **Capacity.** Memory and root disk as levels: how full, how much, what is left.
4. **Busiest processes.** Up to five, with CPU and resident memory.
5. **Context.** Power profile and battery, active network and its rates, fan speeds.

Every block opens the page that explains it. The destination is named on hover
and on keyboard focus.

Limits, as `[warning, critical]`:

| Metric | Limit | Opens |
| --- | --- | --- |
| CPU temperature | 90 / 97 °C | Sensores |
| GPU temperature, per GPU | 85 / 92 °C | Sensores |
| Memory in use | 90 / 96 % | Procesos |
| Root disk in use | 90 / 96 % | E/S |
| Battery while discharging | 20 / 10 % | Energía |

Two more kinds of issue come from `cortetsu-hardware-probe --health`, see
[Disk health and failed services](#disk-health-and-failed-services). They are
not fixed limits: the drive's own SMART verdict and thresholds decide.

They sit above what this laptop reaches under ordinary load. A missing sensor is
never an issue, and a missing reading is never drawn as zero: the figure is left
out and the rest of the line closes up.

Updates are incremental. A new reading changes bound properties; the page, the
GPU rows and the process rows are not rebuilt. Issue rows are created only when
the number of issues changes.

States: first reading (loading), no reading (error with retry), stale (last
reading dimmed, retry in the verdict strip) and live.

## Telemetry

`~/.local/bin/cortetsu-hardware-probe [--top-processes N] [--process-detail PID:START_TICKS]` provides:

- One reading alone: `--gpus`, `--cpu-temp` (hottest package sensor) or `--disk`
  (the root filesystem in bytes, by `statvfs`). With `--watch SECONDS` (0.1 to
  3600) the same process prints one JSON line per period and ends when its reader
  goes away; the shell's `services/WatchProcess.qml` hosts it only while a view
  shows the reading. `--watch` with anything else exits 2.
- CPU total/per-core usage, average frequency, package temperature and governor.
- RAM used/available/cache/buffers plus swap.
- Root filesystem usage.
- Physical block-device throughput, IOPS and cumulative read/write totals, with model/serial where exposed by sysfs.
- AMD telemetry from `/sys/class/drm`. A reading the driver does not expose (load, temperature, VRAM, draw) is `null`, never 0.
- Other PCI display controllers in `/sys/class/drm` (Intel, unknown vendors) are listed with whatever sysfs exposes. Cards without a PCI vendor and display class (simpledrm, vkms, DisplayLink/evdi) are not GPUs and are skipped.
- NVIDIA telemetry from `nvidia-smi`, only when an NVIDIA display device exists and at least one is awake. A suspended dGPU is shown «En reposo» without querying it (querying would wake it); an awake one `nvidia-smi` cannot read stays listed as `unavailable` («Sin lectura»).
- A sysfs root other than `/sys` (`CORTETSU_SYSFS_ROOT`, used by tests and Agent Realms GPU scenarios) marks the whole reading `simulated`; the Resumen banner then says «Datos simulados».
- Battery percentage/status/power.
- Active network interface, RX/TX rates/totals, IPv4/MAC and Wi-Fi SSID/signal/link bitrate when available.
- Exposed fan RPM values.
- All readable `/proc` processes with instantaneous CPU deltas, RAM, user, state, threads, parent PID, elapsed time and command line. The UI performs filtering/sorting locally so PID/name/command searches can find idle processes too. With `--top-processes N` only the N most active are emitted; every process is still scanned so the next sample has correct deltas. `process_count` always reports the number scanned.
- Each process row carries `rss_bytes` (resident pages from `/proc/PID/statm`: one cheap read per row. The kernel documents it as possibly approximate; on 7.3.1-cachyos it matched `smaps_rollup` `Rss` byte for byte in every sample of the 2026-11-11 validation. The `rss` field of `/proc/PID/stat` drifts more and is only a fallback), `mem` (that size as a share of `MemTotal`, rounded to 0.1 %) and `start_ticks` (start time since boot, field 22 of `stat`).
- `--process-detail PID:START_TICKS` adds `process_detail` for that one process: `rss_bytes`, `pss_bytes`, `pss_anon_bytes`, `pss_file_bytes`, `pss_shmem_bytes`, `private_bytes`, `swap_bytes`, `swap_pss_bytes`, `anon_huge_bytes` from one `smaps_rollup` read (`rss_bytes` and `swap_bytes` fall back to `VmRSS`/`VmSwap` of `status` when the rollup cannot be read; `VmSwap` omits swapped shared memory), plus `smaps` (`ok`, `denied`, `empty`, `unavailable`) and `status`. When the PID no longer exists, or exists with another start time (reused PID), `status` is `gone` or `replaced` and no figures are sent. The start time is checked again after reading, so a PID reused during the read is not reported. Unknown fields are `null`. Without the option `process_detail` is `null`. Hardware Center passes it only from the Processes page, for the selected row, at most once every 5 s per process, on the probe run it already makes: no extra process and no `smaps_rollup` walk for other rows.
- Host, kernel, uptime and load average.

`~/.local/bin/cortetsu-hardware-power` provides:

- `powerprofilesctl` backend/current/available/degraded state.
- AC sources and battery energy, health, voltage, draw and runtime estimates.
- CPU scaling driver, governor, EPP, frequency range, ACPI platform profile and package power if hwmon exposes it.
- AMD runtime/performance/power state.
- NVIDIA P-state, clocks, temperature, draw and power limit when available.

All unavailable fields degrade to `null`/empty values rather than aborting the UI.

## Safe power controls

Manual and automatic profile changes are strictly limited to:

- `power-saver`
- `balanced`
- `performance`

Hardware Center does not write governors, EPP, platform profiles, GPU clocks,
voltages or GPU power limits directly. It delegates supported profile changes to
`powerprofilesctl` and verifies the resulting profile.

## Automatic power rules

Automation uses:

- `~/.local/bin/cortetsu-power-auto`
- `~/.local/bin/cortetsu-power-auto-control`
- `~/.config/systemd/user/cortetsu-power-auto.service`
- `~/.config/cortetsu/power-auto.json`
- `~/.local/state/cortetsu/power-auto-events.jsonl`

Defaults:

- AC: `performance`
- Battery: `balanced`
- Battery <= 25%: `power-saver`
- Poll: 4 seconds
- Enabled: `false`

`Apply current rule once` works while automation is disabled and does not enable
the background service. Event history is capped by the watcher and can be cleared
from the UI.

## btop relationship

The interaction model takes inspiration from btop resource histories, process
filter/sort/detail/signal controls, network auto-scaling, disk I/O and sensors.
No btop C++/terminal UI source is vendored or launched. Cortetsu uses its own
`/proc`/`/sys` collectors and native QML.

Reference: https://github.com/aristocratos/btop

## Theme

The UI reads `CortetsuDesign.*` tokens and `CortetsuTypography.js` sizes, so it
follows the active scheme without a reload. No independent accent palette is
maintained.

## Install / update

First installation:

```fish
cd ~/Cortetsu
git switch feature/hardware-center
git pull --ff-only
bash scripts/features/install-hardware-center.sh
```

Development update after native integration already exists:

```fish
cd ~/Cortetsu
git pull --ff-only
bash scripts/features/update-hardware-center.sh
```

Both paths validate telemetry/helpers. The full installer snapshots native files
before changing them. Neither path enables automatic power switching by itself.

## Validation / diagnostics

Repository + helper validation:

```fish
python3 scripts/features/validate-hardware-center.py
```

Summary page behaviour, with a scripted probe and no access to this machine's
readings (set `CORTETSU_RENDER_DIR` to keep a PNG of each state):

```fish
python3 scripts/features/test-cortetsu-hardware-home-runtime.py
```

Live installation, hashes, probes, IPC, systemd and QML log check:

```fish
python3 scripts/features/diagnose-hardware-center.py
```

The feature is considered merge-ready when validation is `OK`, live hashes match,
all eight pages open without QML errors, process controls work on a disposable
process, profile switching verifies, and Auto remains opt-in across an update.

## Qué puede hacer este equipo

**Hardware → Sistema** dice, para ocho funciones (volúmenes, red, batería, NVIDIA, modo
juego y otras), si está lista, se inicia al usarla, está parada, sin permiso, en reposo,
no instalada o sin comprobar, y el paso siguiente de cada una. Que falte un programa,
que su servicio esté parado y que polkit no lo autorice son respuestas distintas.

`cortetsu-hardware-probe --capabilities` lo lee al abrir la página y al pulsar
actualizar. No inicia servicios ni despierta la NVIDIA: el estado de la tarjeta sale de
sysfs. Cada tarjeta gráfica dice también qué salidas tiene conectadas.

## Señales a procesos ajenos

Pausar, Interrumpir, Terminar and Forzar cierre in Procesos, and `cortetsu kill`, send one signal to one process, whoever owns it. The decision and what it accepts are in [ADR-011](architecture/adr-011-signal-helper.md).

- **Path.** The client opens a pidfd, checks the start time and signals with its own permissions. Only when the kernel answers `EPERM` does it write `PID START_TICKS SIGNAL` to `/run/cortetsu-signal.sock`. systemd holds that socket and starts `cortetsu-signal-helper` on the first connection; the helper exits after 30 s without clients, and renews itself every two minutes in use; if someone pauses it, systemd ends it after three, and a request whose client stopped waiting is dropped (`result=abandoned`), never delivered late. No `pkexec`, no `sudo`, no polkit dialog.
- **Who may ask.** One UID, written in the unit when it is installed. The socket is `0600` and owned by that user, so another user cannot even connect. The helper checks `SO_PEERCRED` again: anyone else who gets through, such as root, gets `denied`. Any program running as that user can use it.
- **What it can do.** `STOP`, `CONT`, `INT`, `TERM` or `KILL`, to one PID. No command, path or free argument reaches it. The helper runs with your UID plus `CAP_KILL` and no other capability: it is not a root process, and your other processes cannot trace it.
- **Reused PIDs.** The pidfd is opened before the start time is read, so the signal either reaches the process the client named or nobody (`replaced`, `gone`).
- **No protected targets, one refused request.** Hyprland, systemd and the shell get the signal like any other. Only `INT` to PID 1 is refused (`refused`), by the client and by the helper: systemd reboots the machine when it gets it.
- **Journal.** `journalctl -t cortetsu-signal` has one line per signal: signal, PID, name and result, plus the UID that asked when the helper sent it. Signals to your own processes are logged too.
- **CLI.** `cortetsu kill <pid|nombre> [--signal TERM|KILL|INT|STOP|CONT] [--all] [--json]`. TERM is the default; the `SIG` prefix and lower case are accepted. A name matches whole (the kernel's 15-byte name, or the program's file name when it is longer), and several matches need `--all`. An argument made only of digits is a PID.

  | Exit | Meaning |
  | --- | --- |
  | 0 | sent (with `--all`, to every match still alive) |
  | 1 | no such process, or it had already ended |
  | 2 | usage, including a signal outside the five |
  | 3 | several processes have that name and `--all` is missing |
  | 4 | the process is not yours and the helper is missing or refused |
  | 5 | the PID became another process; nothing was sent |
  | 6 | any other failure |
  | 7 | `INT` to PID 1: refused, because it would reboot the machine |

  `--json` prints `{"ok", "signal", "processes": [{"pid", "name", "outcome", "via"}]}`, or `{"ok": false, "error", "message"}` with `matches` when the name is ambiguous.
- **Installing and removing.** `cortetsu install` puts it in place and `cortetsu rollback` takes it out: see [RUNTIME.md](RUNTIME.md#servicio-de-señales).

Other actions of the center that need permissions were left as they are: the memory breakdown and the listening-port owner of other users' processes are not readable, system units in Arranque are read only, and mounting or ejecting a volume is decided by polkit without a dialog (`denied`).

Tests: `cargo test` in `cortetsu/signal-rs` (the real helper behind a socket: the five signals, another UID, anything else in the request, a reused PID, `INT` to PID 1, an ended process, a silent client, idle exit), `cargo test --test kill` in `cortetsu/hardware-runtime-rs` (names, ambiguity, exit codes), `cortetsu/tests/test-signal-setup.sh` (install, removal and rollback on a temporary tree) and `scripts/features/test-cortetsu-hardware-home-runtime.py` (one press, one signal; nothing after the process ends).

## Removable volumes

The E/S page lists what a person can pull out and acts on it, with no root.

- **Source.** `cortetsu-hardware-probe --volumes` runs `lsblk --json -b` and classifies the tree (`cortetsu/hardware-runtime-rs/src/volumes.rs`). UDisks2 is only D-Bus-activatable on this machine and would add a client for the same facts; `udisksctl` is used for the actions, which is where polkit decides.
- **What is a removable volume.** A partition (or a bare disk with a filesystem) of a drive that reports `RM`, sits on the `usb` bus, or is an `mmcblk` device that reports hotplug. Left out: any tree with a system path mounted at or under `/`(exact), `/boot`, `/efi`, `/home`, `/usr`, `/var` (so `/var/lib/docker` too), `/etc`, `/nix`, `/opt`, `/srv`, `/root`, `/sysroot`, `/run/archiso` or `/run/initramfs`, or swap (a system or live USB is never offered; `/run/media/...`, where udisks mounts sticks, is fine), any tree containing LVM or RAID (it can span the system disk), internal SATA/NVMe disks even if they report hotplug, loop devices, size 0 (an empty card reader), and anything with no mountable filesystem (no filesystem, a locked LUKS container, LVM/RAID members). An unlocked LUKS device is listed as `cifrado`; unlocking itself is not part of this panel.
- **Actions.** `cortetsu-hardware-probe --volume mount|unmount|eject:/dev/NAME`. The probe reads lsblk again and refuses (`not-removable`) any device the classifier no longer lists, so a stale row cannot reach another disk; it then runs `udisksctl mount|unmount|power-off -b DEVICE --no-user-interaction` by argv, never through a shell, with `LC_ALL=C` so it can classify the error. **Expulsar** unmounts every mounted volume of the same drive, runs `udisksctl lock` on each open LUKS container, reads lsblk again to check that `/dev/NAME` is still the same drive (major:minor, serial, model, size) and removable, and only then powers it off. It stops at the first failure and the message says what was already unmounted («X desmontado; Y sigue en uso»). A multi-slot reader shows each slot as its own disk on one USB host; powering one off powers all, so the eject is **refused** while another slot has something mounted («Desmonta las otras ranuras primero»). That is the safest choice; it never unmounts a slot the person did not pick. A drive udisks cannot power off ends as `unmounted` (safe to pull).
- **Identity.** Each row carries the drive's identity (serial, or filesystem UUID when there is none). The panel sends it back with the order (`--volume … --identity ID`); if `/dev/NAME` now belongs to another drive, the probe answers `replaced` and does nothing.
- **Errors in Spanish.** udisks answers become `busy`, `denied`, `already-mounted`, `not-mounted`, `unsupported`, `unavailable`, `failed`; the panel turns each into a sentence that names the volume.
- **Keyboard.** In the list: Up/Down (or K/J) choose, Intro or Space mounts or unmounts, `E` ejects (a drive with anything mounted asks first: press again within 4 s, or Tab to the button; a held key does not repeat Intro, Space or E), `A` refreshes. The buttons are real Tab stops.
- **Updates.** The list is read when the page opens, after each action, with **Actualizar** and when `udevadm monitor --subsystem-match=block` reports an event (coalesced; events that keep coming never postpone it, and refreshes are at least 2 s apart). The monitor runs only while the E/S page is on screen and idle otherwise; nothing polls. Mounts made by another program do not raise a udev event, so they show up on the next refresh.
- **States.** Buscando (loading), vacío (no removable volume), error (lsblk failed; never shown as an empty list) and the list.
- **Limits.** An SD slot that reports neither `RM` nor hotplug is not offered (safe default; widen `removable_drive` if a laptop needs it). Locking a LUKS device after ejecting is left to udisks.

Tests: `cargo test` in `cortetsu/hardware-runtime-rs` (classifier on real lsblk shapes, outcomes, argv, refusal of non-removable devices, eject order; `lsblk` and `udisksctl` are doubles), `cortetsu/tests/qml/hardware/tst_Volumes.qml` (parsers and texts) and `scripts/features/test-cortetsu-hardware-volumes-runtime.py` (the real panel and probe in Quickshell, offscreen, with `lsblk`, `udisksctl` and `udevadm` doubles; no real device is touched).

## Disk health and failed services

The summary banner also flags a disk that SMART says is in trouble and systemd
units that failed (F5 H-2). Nothing needs root and nothing changes system state.

- **Probe.** `cortetsu-hardware-probe --health` (`cortetsu/hardware-runtime-rs/src/health.rs`) prints `{disks, units, errors}` and always exits 0; a source that failed is named in `errors` and the rest still answers. It takes about 60 ms here. `HardwareHealthProbe.qml` runs it when the summary page opens, then every 10 minutes while it stays open, never more than once a minute, never with the page closed. A failed run keeps the previous answer, so a hiccup does not hide a real alert; an answer that is not the expected shape is an error, never "no problems" (`Health.parseProbe`).
- **NVMe through UDisks2 on the system bus.** The probe uses `busctl` (no D-Bus client crate): `NVMe.Controller` properties `SmartCriticalWarning`, `SmartTemperature`, `SmartPowerOnHours`, and the method `SmartGetAttributes` (`percent_used`, `media_errors`, `wctemp`, `cctemp`). Measured on this machine as an ordinary user: all of it answers without polkit and without enabling anything. `SmartUpdate` and the self-test methods are never called (they need authorisation and wake the drive). `SmartGetAttributes` does read the drive live, which is why the cadence above is slow.
- **SATA through `Drive.Ata`.** `SmartFailing`, `SmartNumAttributesFailing` and `SmartNumBadSectors` when SMART is supported and enabled. UDisks2 publishes no temperature limit for ATA, so ATA temperature raises nothing. Not measurable here (the only other disk is a USB stick without SMART): the ATA path is covered by fixtures only.
- **Degradation.** If UDisks2 or `busctl` is missing, each NVMe controller still reports its hwmon temperature against the limits the device declares (`temp1_max`, `temp1_crit`) and `errors.disks` says why. hwmon is matched to the UDisks2 drive by serial, so a disk is never listed twice. Drives with no SMART (USB sticks, card readers) are not listed.
- **Alerts and where the limit comes from.**

| Alert | Level | Rule |
| --- | --- | --- |
| `smart-warning` | critical | `SmartCriticalWarning` has any flag (spare, temperature, degraded, read-only, volatile memory) |
| `wear` | warning / critical | `percent_used` ≥ 90 / ≥ 100 |
| `media-errors` | warning, then info | `media_errors` > 0 and above the last value this user saw (see lifetime counters) |
| `temperature` | warning / critical | current ≥ `wctemp` / ≥ `cctemp` of the drive, else hwmon `temp1_max` / `temp1_crit`; a limit of 0 means "not declared" and never flags |
| `smart-failing` (ATA) | critical | `SmartFailing` or any failing attribute |
| `bad-sectors` (ATA) | warning, then info | `SmartNumBadSectors` > 0 and above the last value seen |

  Temperatures are compared in hundredths of a degree (the Samsung here declares 84.85 °C, and hwmon reads millidegrees). The live temperature is hwmon's when there is one, since `SmartTemperature` is only as fresh as `SmartUpdated`. The issue opens the E/S page.
- **Lifetime counters.** `media_errors` and bad sectors only ever grow, so a drive with one old error would be flagged forever. The probe keeps the last value it told this user about in `$XDG_STATE_HOME/cortetsu/hardware-health.json` (per drive id): the first non-zero value warns once, the same value afterwards is `info` (recorded, not shown), and it warns again only when it rises. A lower value (a replaced drive) never warns. Because "warns once" means the warning shows for one probe run, an error that appears while Hardware Center is closed shows at the next opening and is gone at the following probe; the journal and `nvme smart-log` keep the history.
- **Freshness of SMART.** The probe does the live `SmartGetAttributes` read first and then reads the properties, so `SmartUpdated` (Unix seconds, in `smart_updated`) normally is seconds old. If it is 0 or older than 7 days (`smart_stale`), or the live read failed (`partial`: wear and media errors unknown), the banner does not say "Todo en orden": it says «Sin avisos en lo comprobado» and names «SMART sin lectura reciente (MODELO)» or «Desgaste y errores de MODELO no comprobados». When everything was checked, the summary line adds «SMART de las HH:MM».
- **What was not checked.** The probe's `errors` and its status decide it. No answer yet or a failed first run: «Salud del disco no comprobada · Servicios no comprobados». UDisks2 unreadable: only the first. `systemctl` failing for either scope: «Servicios no comprobados». A run that fails after an earlier success keeps the old answer and the strip says «Salud del disco y servicios: datos de las HH:MM». A real issue still takes the headline («Conviene revisar», «Requiere atención ahora»); the unchecked part is appended to the line under it.
- **Time budget.** The probe sets a 20 s deadline for all its commands (`CORTETSU_HEALTH_DEADLINE_MS` overrides it, for tests); a hung bus ends the run with `errors.disks`/`units_*`. The page also gives up on a run after 30 s and marks the answer old.
- **Interface detection.** A drive is NVMe if `GetAll` of `NVMe.Controller` returns a non-empty answer, ATA if `Drive.Ata` does; an error or an empty answer means "not that kind". Pairing UDisks2 drives with hwmon controllers uses the serial and, when the drive has none, the controller name that UDisks2 puts last in `SortKey` (`00coldplug/00fixed/nvme0`), so a serial-less NVMe is not listed twice.
- **Side effect of reading.** `busctl tree org.freedesktop.UDisks2` activates `udisksd` if it was not running (it is D-Bus-activatable), and `SmartGetAttributes` reads the drive live. Both happen only while the summary page is open, at most once a minute.
- **Failed services.** `systemctl --failed --output=json --no-pager` for the system and for `--user`, with unit name and description. One issue, «N servicios fallidos» (warning), lists the first names; activating the row opens the list in place (it does not navigate), up to four rows at a time (fewer in a short window: the strip may take at most 40 % of the page height, always at least one row, and the rest is counted) with «y N más · systemctl --failed los lista todos». A row can only be read: **copy the name** to the clipboard, or **open its journal** (`journalctl [--user] -e -u NAME`) in the configured terminal by argv through `wrap_term_launch.sh` and `cortetsu-launch-persistent`. Nothing restarts, stops or resets a unit. Names are checked twice (the probe and `Health.logCommand`) against systemd's alphabet with no leading dash, so a name can never be read as an option.
- **Ignored on purpose** (counted in `units.ignored`, not shown): `run-r…`/`run-u…` (systemd-run), `app-*.service`/`app-*.scope` (an application of the session that crashed), any `*.scope` (sessions, terminals) and `dbus-:…@N.service` (broker activations). They fail whenever a program crashes and would teach the user to ignore the strip. Widen `NOISY_UNIT` in `health.rs` if a unit of that shape matters.
- **Limits.** Without UDisks2 there is no wear, media-error or SMART verdict, only temperature. A unit that is `failed` stays in the list until `systemctl reset-failed` (add `--user` for user units), a restart that succeeds, or a reboot; this panel will not do any of that. **The journal needs rights:** `journalctl -u` for a system unit shows «No journal files were opened due to insufficient permissions» to a user outside the `systemd-journal`, `adm` or `wheel` groups, and journalctl exits at once, so the terminal may close before the message can be read (the launch is by argv, with no shell to keep it open); add the user to one of those groups, or read it with `journalctl -u NAME` in a terminal you opened yourself. User units (`--user`) are always readable. The first reading appears with the first probe run, a fraction of a second after the summary opens.
- **Startup inventory.** `cortetsu:hardware-health` (conditional; on demand while the summary page is open).

Tests: `cargo test --test health` in `cortetsu/hardware-runtime-rs` (captured UDisks2 replies of the real NVMe with the serial replaced, `systemctl` output shapes, thresholds at both sides of every limit, degradation, the ATA path; `busctl` and `systemctl` are doubles), `cortetsu/tests/qml/hardware/tst_HardwareHealth.qml` (parser, issues, `logCommand`) and `tst_HealthBanner.qml` (the banner with a captured answer: texts, list toggling by keyboard, copy and journal requests as signals only).

## Listening ports

The E/S page shows what accepts connections on this machine, under the network
card (F5 H-3), and which container or project is behind each port. It stops nothing but a
container, after a second press, and no root is needed.

- **Source.** `cortetsu-hardware-probe --ports` (`cortetsu/hardware-runtime-rs/src/ports.rs`) reads `/proc/net/{tcp,tcp6,udp,udp6}` directly. `ss -ltunp` was the alternative: it reads the same tables through netlink and, without root, hides the process of other users' sockets just the same, so it would only add a dependency and a text format. A missing `tcp6`/`udp6` (IPv6 off) is normal; only all four unreadable is an error.
- **What counts.** TCP in state `0A` (LISTEN). UDP has no listen state: a socket bound and not connected is state `07` (a connected one is `01`), so connected UDP (a DHCP client, a QUIC flow) is left out. Addresses are decoded from the kernel's per-word little-endian hex; IPv4-mapped `::ffff:a.b.c.d` is kept as such.
- **Reach.** `all` (`0.0.0.0`, `::`) and `specific` (one non-loopback address, reachable from the network) count as **expuestos** and come first, marked with the `public` icon and the words «Todas las interfaces» or «Solo 192.168.x.x»; `loopback` (`127/8`, `::1`, mapped loopback) is «Solo este equipo». Inside a group the order is port, then protocol.
- **Owner.** `/proc/<pid>/fd` is only readable for the user's own processes, so only those are scanned (directory owner = current uid), mapping `socket:[inode]` to PID, `comm` and start time (lowest PID when a socket is shared). Only inodes of sockets with the user's own uid are looked for, and the scan stops once all are found. A socket nobody of yours holds is named by the uid column the kernel gives it: «Sistema» below uid 1000, «Otro usuario» above, never with a PID; a socket of your uid that no process of yours holds (it exited, or lives in another namespace) is «Proceso tuyo no localizado». Rows identical in protocol, address, port, PID and uid collapse (`SO_REUSEPORT`). At most 500 rows (`truncated`).
- **Container.** A port published by Docker is held by a root process that says nothing. If a `dockerd` is alive (`/run/docker.pid`), the probe asks it over its local socket (`GET /containers/json`) and names the container. It never connects otherwise: `docker.socket` would start Docker. Without permission on the socket, the row stays as before.
- **Project.** The folder of the Compose project for a container; for your own process, the Git repository under your home where it runs. The process name stays beside it.
- **Service names.** First name `/etc/services` gives for the port and protocol; none when the file is missing.
- **Actions.** **Abrir** (`O`) opens `http://localhost:port` (or the specific address) in the browser, for TCP only. **Parar** (`P`) takes the place of **Proceso** when a container is behind: the first press asks, the second, within 4 s, sends `POST /containers/ID/stop`, and the row says whether it stopped, was already gone, was refused or failed. **Copiar** puts only `address:port` (IPv6 in brackets) on the clipboard. **Proceso** (Intro) opens the owner in the Procesos page, selected, and exists only for your own processes. PID and start time travel together: the page waits up to 4 s for the full process list to hold the PID, and says «El proceso ya no existe» if it never shows up or shows with another start time (a reused PID). Killing stays in Procesos, which checks the process identity before any signal.
- **Height.** Under the network card, **Puertos** and **Unidades extraíbles** (back in the right column, as before H-3) share what is left: each takes its natural height when both fit; otherwise a list that needs less than half keeps its need and the other takes the rest; otherwise the space splits in proportion to need. Each keeps at least 220 px (a list with nothing to show, like an empty volumes panel, takes only its own ~208 px and leaves the rest to the other). Below 760 px of page the network card keeps only what matters (SSID in its label, speeds, signal, IPv4) so the lists still fit: at 1080 px of screen (674 px of page) with four disks, a network that is up and both lists full, the page does not scroll. At 768 px (550) and 600 px (382) the lists cannot both fit, so the page, a `Flickable`, scrolls as a safety net: panels clip their own content, size the list from what the label, messages and buttons leave, and a list that takes the keyboard focus scrolls its panel into view. `scripts/features/test-cortetsu-hardware-io-layout.py` measures it with the real page at 1080, 768 and 600 px, with and without volumes.
- **Keyboard.** In the list: Up/Down (or K/J) choose, `C` copies, `O` opens, `P` stops a container (twice), Intro opens the process, `A` refreshes. A held key only moves.
- **Updates.** Read when the page opens, with **Actualizar**, and every 5 s only while the page is visible; the timer is off otherwise and the page is destroyed when Hardware Center hides, so nothing runs at rest. A failed refresh after a good one keeps the list and says so. States: Leyendo (loading), vacío, error (never shown as an empty list) and the list.
- **Limits.** Ports a container does not publish are not seen, and neither are other container engines; `/proc/net` is the caller's network namespace. A socket opened and closed between refreshes is missed. Sockets of other users show no process by design. The firewall is not consulted: «expuesto» means bound to a reachable address, not that a firewall lets traffic in.
- **Startup inventory.** `cortetsu:hardware-ports` (conditional; while the E/S page is visible) and `cortetsu:hardware-container-stop` (on demand).

Tests: `cargo test` in `cortetsu/hardware-runtime-rs` (unit tests on anonymized real `/proc/net` tables in `tests/fixtures/ports`: IPv4, IPv6, mapped, loopback, all interfaces, UDP, malformed lines, ordering, owners, cap; `cortetsu/hardware-runtime-rs/tests/ports.rs` runs the probe on a temporary proc tree), `cortetsu/tests/qml/hardware/tst_Ports.qml` (parser and texts) `tst_PortsPanel.qml` (states, selection, keys, copy and jump as signals only) and the home runtime test (a jump to a reused PID is refused).

## Who uses the NVIDIA card

Gaming answers why the card is awake. `cortetsu-hardware-probe --gpu-users` lists
the programs that have it open, the memory of each one and the monitors it draws; a
row opens the program in Procesos. It is read when the page opens and with
**Actualizar**, never in between.

Asking the driver wakes the card, so the probe reads only what the kernel knows:
`power/runtime_status`, the connectors in `/sys/class/drm`, and `/proc/PID/fd` for
`/dev/nvidiaN` or a DRM node of that card. `nvidia-smi pmon` runs only when the card
was already awake: it adds the memory and the programs of other users. `/dev/nvidiactl`
alone does not count, because asking about the card opens it too.

- **Detener los fondos animados** stops Orbital; **Liberar los modelos de Ollama** runs
  `ollama stop` for each loaded model, and only if Ollama is running.
- With a monitor connected to the card it cannot sleep, whatever closes. The page
  says so instead of blaming a program.
- `cortetsu/hardware-runtime-rs/tests/gpu.rs` reads a sleeping card twelve times and checks that `nvidia-smi` never
  ran. That uses a simulated `/proc` and `/sys`: on this laptop the HDMI output keeps
  the card awake while it is connected.
