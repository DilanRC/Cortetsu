//! Orbital 2.2: one linux-wallpaperengine process for several monitors.
//!
//! The engine takes `--screen-root A --bg X --screen-root B --bg Y` in one
//! process; fps, hwdec, layer, volume, assets, properties and the fullscreen
//! pause are global to it. Measured, one process on two monitors costs about
//! 28 % less RSS than two (docs/roadmap/orbital-2.0/RENDIMIENTO.md).
//!
//! Every Output keeps its own phase, generation, cover and pause reason. What
//! is shared is the process, held in an `Arc<Owned>` by each member: it dies
//! when the last member lets go, so `Owned` stays its only owner. A process
//! cannot change its screens, so whenever the set of members changes, the
//! rest go back through the static cover and a new process (cover, spawn,
//! reveal), which leaves no gap on any monitor.
//!
//! `settle` runs after every request and tick and does two things:
//! - restarts members whose process serves a monitor that left it (changed,
//!   paused, stopped, failed or disconnected), and merges same-key members
//!   that run apart;
//! - spawns the processes of the members that are covered and ready, one per
//!   key, waiting briefly for peers whose cover is still pending.

use super::*;

/// Leading arguments `renderer_args` emits per screen:
/// `--screen-root M --bg ROOT --scaling MODE`.
const SCREEN_BLOCK: usize = 6;

/// What the engine takes once per process. Two outputs may share a process
/// only when this matches. Scaling is per screen and stays out; the location
/// joins the key only when properties exist, because `--set-property` is
/// global and its names belong to one project.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Key {
    backend: String,
    assets: String,
    fps: u16,
    gpu: String,
    pause_fullscreen: bool,
    particles: bool,
    parallax: bool,
    properties: BTreeMap<String, Value>,
    location: Option<String>,
}

/// `effective` is what the renderer will run, after the audio decision. The
/// engine opens one audio stream per screen for a video, so a process with
/// sound would play it once per monitor: whoever has sound runs alone, and
/// only muted selections can share (measured, see RENDIMIENTO.md).
pub(super) fn key(effective: &Selection) -> Option<Key> {
    (!audible(effective)).then(|| Key {
        backend: effective.backend.clone(),
        assets: effective.assets.clone(),
        fps: effective.fps,
        gpu: effective.gpu.clone(),
        pause_fullscreen: effective.pause_fullscreen,
        particles: effective.particles,
        parallax: effective.parallax,
        properties: effective.properties.clone(),
        location: (!effective.properties.is_empty()).then(|| effective.location.clone()),
    })
}

/// One command for several monitors: the first command with the screen block
/// of every other one right after its own.
fn merge(commands: Vec<Command>) -> Result<Command> {
    let mut commands = commands.into_iter();
    let lead = commands.next().ok_or("no renderer command to start")?;
    let mut args: Vec<OsString> = lead.get_args().map(OsString::from).collect();
    let mut at = SCREEN_BLOCK;
    for command in commands {
        let block: Vec<OsString> = command
            .get_args()
            .take(SCREEN_BLOCK)
            .map(OsString::from)
            .collect();
        if block.len() != SCREEN_BLOCK || block[0] != "--screen-root" {
            return Err("unexpected renderer arguments for a shared process".into());
        }
        args.splice(at..at, block);
        at += SCREEN_BLOCK;
    }
    if args.get(..1) != Some(&[OsString::from("--screen-root")]) {
        return Err("unexpected renderer arguments for a shared process".into());
    }
    let mut merged = Command::new(lead.get_program());
    merged.args(args);
    for (name, value) in lead.get_envs() {
        match value {
            Some(value) => merged.env(name, value),
            None => merged.env_remove(name),
        };
    }
    Ok(merged)
}

/// `out` presents with the process `pid` and has not started to leave it.
fn serves(out: &Output, pid: u32) -> bool {
    out.child.as_ref().is_some_and(|c| c.pid() == pid)
        && (out.covered || matches!(out.phase, Phase::Applying | Phase::Active))
}

/// Outputs of one key: the active ones with their process, and how many are
/// about to start.
struct Candidates<'a> {
    key: &'a Key,
    running: Vec<(&'a String, u32)>,
    incoming: usize,
}

#[derive(Debug, Default, PartialEq)]
pub(super) struct Plan {
    /// Active outputs that must go through cover, new process and reveal.
    pub rebuild: Vec<String>,
    /// Outputs that start one process together.
    pub launch: Vec<Vec<String>>,
}

impl Session {
    pub(super) fn plan(&self) -> Plan {
        let mut rebuild: Vec<String> = Vec::new();
        // A process still serves a monitor that is no longer its member.
        for (name, out) in &self.outputs {
            if out.phase != Phase::Active || out.selection.is_none() {
                continue;
            }
            let Some(process) = &out.child else { continue };
            let left = process.screens.iter().any(|other| {
                other != name
                    && !self
                        .outputs
                        .get(other)
                        .is_some_and(|o| serves(o, process.pid()))
            });
            if left {
                rebuild.push(name.clone());
            }
        }
        // Same key, separate processes (or one still to start): restart them
        // together so they end up in one.
        let mut keyed: Vec<Candidates> = Vec::new();
        for (name, out) in &self.outputs {
            let Some(key) = &out.group else { continue };
            let active = out.phase == Phase::Active && out.selection.is_some();
            let pid = out.child.as_ref().map(|c| c.pid());
            let incoming = out.phase == Phase::Preparing && !out.covered && out.command.is_some();
            if !active && !incoming {
                continue;
            }
            let at = match keyed.iter().position(|c| c.key == key) {
                Some(at) => at,
                None => {
                    keyed.push(Candidates {
                        key,
                        running: Vec::new(),
                        incoming: 0,
                    });
                    keyed.len() - 1
                }
            };
            match (active, pid) {
                (true, Some(pid)) => keyed[at].running.push((name, pid)),
                _ => keyed[at].incoming += 1,
            }
        }
        for Candidates {
            running, incoming, ..
        } in keyed
        {
            let mut pids: Vec<u32> = running.iter().map(|(_, pid)| *pid).collect();
            pids.sort_unstable();
            pids.dedup();
            if pids.len() > 1 || (!pids.is_empty() && incoming > 0) {
                rebuild.extend(running.into_iter().map(|(name, _)| name.clone()));
            }
        }
        rebuild.sort();
        rebuild.dedup();

        let mut launch: Vec<Vec<String>> = Vec::new();
        let mut waited: Vec<&Key> = Vec::new();
        for (name, out) in &self.outputs {
            if out.phase != Phase::Preparing
                || !out.covered
                || out.child.is_some()
                || out.command.is_none()
            {
                continue;
            }
            let Some(key) = &out.group else {
                launch.push(vec![name.clone()]);
                continue;
            };
            if waited.contains(&key) {
                continue;
            }
            // A peer whose cover has not been confirmed yet is worth a short
            // wait; past the cover timeout it starts on its own later.
            let pending = self.outputs.values().any(|o| {
                o.phase == Phase::Preparing
                    && !o.covered
                    && o.command.is_some()
                    && o.group.as_ref() == Some(key)
                    && o.since.elapsed() < COVER_TIMEOUT
            });
            if pending {
                waited.push(key);
                continue;
            }
            let members: Vec<String> = self
                .outputs
                .iter()
                .filter(|(_, o)| {
                    o.phase == Phase::Preparing
                        && o.covered
                        && o.child.is_none()
                        && o.command.is_some()
                        && o.group.as_ref() == Some(key)
                })
                .map(|(name, _)| name.clone())
                .collect();
            waited.push(key);
            launch.push(members);
        }
        Plan { rebuild, launch }
    }

    /// Every renderer process this session owns.
    pub(super) fn renderer_pids(&self) -> Vec<u64> {
        self.outputs
            .values()
            .filter_map(|o| o.child.as_ref().map(|c| u64::from(c.pid())))
            .collect()
    }

    pub(super) fn settle(&mut self) {
        self.settle_with(Owned::spawn);
    }

    fn settle_with(&mut self, spawn: impl Fn(Command, BTreeSet<String>) -> Result<Owned>) {
        for name in self.plan().rebuild {
            let Some(selection) = self.outputs.get(&name).and_then(|o| o.selection.clone()) else {
                continue;
            };
            if let Err(error) = self.begin(&name, selection) {
                let generation = self.next_generation();
                if let Some(out) = self.outputs.get_mut(&name) {
                    out.fail(generation, "restore", error);
                }
            }
        }
        // After the restarts: the members just sent back to Preparing are
        // peers whose cover is pending.
        for members in self.plan().launch {
            self.launch(&members, &spawn);
        }
    }

    fn launch(
        &mut self,
        members: &[String],
        spawn: &impl Fn(Command, BTreeSet<String>) -> Result<Owned>,
    ) {
        let commands: Vec<Command> = members
            .iter()
            .filter_map(|name| self.outputs.get_mut(name)?.command.take())
            .collect();
        let started = merge(commands)
            .and_then(|command| spawn(command, members.iter().cloned().collect()))
            .map(Arc::new);
        for name in members {
            let Some(out) = self.outputs.get_mut(name) else {
                continue;
            };
            match &started {
                Ok(process) => {
                    out.child = Some(process.clone());
                    out.since = Instant::now();
                }
                Err(error) => {
                    let generation = out.generation;
                    out.fail(generation, "spawn", error);
                }
            }
        }
    }
}

#[cfg(test)]
impl Owned {
    /// A stand-in process in its own group, for tests that never reach the engine.
    fn fake(screens: &[&str]) -> Self {
        let child = Command::new("sleep")
            .arg("600")
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .process_group(0)
            .spawn()
            .unwrap();
        Self {
            child,
            stderr: Arc::new(Mutex::new(Vec::new())),
            screens: screens.iter().map(|s| s.to_string()).collect(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn muted() -> Selection {
        Selection {
            location: "/w/a".into(),
            assets: "/assets".into(),
            muted: true,
            ..Selection::default()
        }
    }

    fn command(monitor: &str, selection: &Selection) -> Command {
        let entry = json!({"type": "video", "entrypoint": "/w/a.mp4", "properties": {}});
        let mut command = Command::new("/engine");
        command.args(
            renderer_args(
                monitor,
                Path::new(&selection.location),
                Path::new("/assets"),
                selection,
                &entry,
            )
            .unwrap(),
        );
        command
    }

    fn args(command: &Command) -> Vec<String> {
        command
            .get_args()
            .map(|a| a.to_string_lossy().into_owned())
            .collect()
    }

    fn session(outputs: Vec<(&str, Output)>) -> Session {
        Session {
            context: ContextProfiles::default(),
            context_baseline: BTreeMap::new(),
            context_attempted: BTreeMap::new(),
            runtime: PathBuf::new(),
            preview: None,
            outputs: outputs
                .into_iter()
                .map(|(name, out)| (name.to_string(), out))
                .collect(),
            lost: BTreeMap::new(),
            tick_failures: 0,
            prefs: Preferences::default(),
            path: PathBuf::new(),
            battery: false,
            hold: false,
            game: false,
            locked: false,
            last_heartbeat: Instant::now(),
            generation: 1,
            last_tick: common::now(),
            last_snapshot: String::new(),
        }
    }

    /// An output in the state `begin` leaves it, its cover not yet confirmed.
    fn preparing(monitor: &str, selection: &Selection) -> Output {
        let mut out = Output::default();
        out.transition(2, Phase::Preparing);
        out.group = key(selection);
        out.command = Some(command(monitor, selection));
        out.selection = Some(selection.clone());
        out
    }

    fn covered(mut out: Output) -> Output {
        out.covered = true;
        out
    }

    fn active(selection: &Selection, process: &Arc<Owned>) -> Output {
        let mut out = Output::default();
        out.transition(3, Phase::Active);
        out.covered = true;
        out.group = key(selection);
        out.selection = Some(selection.clone());
        out.child = Some(process.clone());
        out
    }

    fn alive(pid: u32) -> bool {
        // The leader is reaped by Owned::drop, so a dead group has no /proc entry.
        Path::new(&format!("/proc/{pid}")).exists()
    }

    #[test]
    fn the_key_is_what_the_engine_takes_once_per_process() {
        let base = muted();
        let same = |change: fn(&mut Selection)| {
            let mut other = base.clone();
            change(&mut other);
            key(&other) == key(&base)
        };
        // Per screen or per wallpaper: they still share.
        assert!(same(|s| s.scaling = "fit".into()));
        assert!(same(|s| s.location = "/w/b".into()));
        assert!(same(|s| s.volume = 40));
        assert!(same(|s| s.restore_on_start = false));
        // Global to the process: they do not.
        assert!(!same(|s| s.fps = 60));
        assert!(!same(|s| s.gpu = "system".into()));
        assert!(!same(|s| s.assets = "/other".into()));
        assert!(!same(|s| s.pause_fullscreen = false));
        assert!(!same(|s| s.particles = false));
        assert!(!same(|s| s.parallax = false));
        assert!(!same(|s| s.backend = "other".into()));
        // Properties are global, so they only match for the same project.
        let with = |location: &str, value: i32| Selection {
            location: location.into(),
            properties: BTreeMap::from([("speed".to_string(), json!(value))]),
            ..base.clone()
        };
        assert_eq!(key(&with("/w/a", 1)), key(&with("/w/a", 1)));
        assert_ne!(key(&with("/w/a", 1)), key(&with("/w/b", 1)));
        assert_ne!(key(&with("/w/a", 1)), key(&with("/w/a", 2)));
    }

    #[test]
    fn whoever_plays_sound_runs_alone() {
        let loud = Selection {
            location: "/w/a".into(),
            assets: "/assets".into(),
            ..Selection::default()
        };
        assert_eq!(key(&loud), None);
        assert!(key(&muted()).is_some());
        // Through the sound decision `begin` makes: the first audible monitor
        // keeps the sound and runs alone, the next one is muted and may share.
        let mut owner = Output::default();
        owner.transition(1, Phase::Active);
        owner.selection = Some(loud.clone());
        let outputs = BTreeMap::from([("DP-1".to_string(), owner)]);
        assert!(owns_audio(&outputs, "DP-1", &loud));
        assert_eq!(key(&loud), None);
        assert!(!owns_audio(&outputs, "eDP-1", &loud));
        let quiet = Selection {
            muted: true,
            ..loud
        };
        assert!(key(&quiet).is_some());
    }

    #[test]
    fn a_shared_command_lists_every_screen_before_the_global_options() {
        let selection = muted();
        let merged = merge(vec![
            command("DP-1", &selection),
            command(
                "eDP-1",
                &Selection {
                    scaling: "fit".into(),
                    ..selection.clone()
                },
            ),
        ])
        .unwrap();
        let a = args(&merged);
        assert_eq!(
            a[..12],
            [
                "--screen-root",
                "DP-1",
                "--bg",
                "/w/a",
                "--scaling",
                "fill",
                "--screen-root",
                "eDP-1",
                "--bg",
                "/w/a",
                "--scaling",
                "fit"
            ]
        );
        assert_eq!(a[12..], args(&command("DP-1", &selection))[6..]);
        // One monitor is the command itself; nothing is invented for none.
        assert_eq!(
            args(&merge(vec![command("DP-1", &selection)]).unwrap()),
            args(&command("DP-1", &selection))
        );
        assert!(merge(Vec::new()).is_err());
        let mut odd = Command::new("/engine");
        odd.args(["--layer", "background"]);
        assert!(merge(vec![command("DP-1", &selection), odd]).is_err());
    }

    #[test]
    fn covered_monitors_with_one_key_start_one_process() {
        let selection = muted();
        let mut s = session(vec![
            ("DP-1", covered(preparing("DP-1", &selection))),
            ("eDP-1", covered(preparing("eDP-1", &selection))),
        ]);
        assert_eq!(
            s.plan().launch,
            vec![vec!["DP-1".to_string(), "eDP-1".to_string()]]
        );
        let starts = std::cell::RefCell::new(Vec::new());
        s.settle_with(|command, screens| {
            starts.borrow_mut().push(args(&command));
            let names: Vec<&str> = screens.iter().map(String::as_str).collect();
            Ok(Owned::fake(&names))
        });
        assert_eq!(starts.borrow().len(), 1);
        assert_eq!(
            starts.borrow()[0]
                .iter()
                .filter(|a| *a == "--screen-root")
                .count(),
            2
        );
        let pids: Vec<_> = s
            .outputs
            .values()
            .map(|o| o.child.as_ref().unwrap().pid())
            .collect();
        assert_eq!(pids[0], pids[1]);
        assert!(s.outputs.values().all(|o| o.command.is_none()));
        // Each keeps its own phase: nothing became Active by sharing.
        assert!(s.outputs.values().all(|o| o.phase == Phase::Preparing));
    }

    #[test]
    fn a_monitor_waits_briefly_for_a_peer_that_is_not_covered_yet() {
        let selection = muted();
        let mut s = session(vec![
            ("DP-1", covered(preparing("DP-1", &selection))),
            ("eDP-1", preparing("eDP-1", &selection)),
        ]);
        assert!(s.plan().launch.is_empty());
        // Past the cover timeout the covered one goes alone; the other later.
        s.outputs.get_mut("eDP-1").unwrap().since = Instant::now() - COVER_TIMEOUT * 2;
        assert_eq!(s.plan().launch, vec![vec!["DP-1".to_string()]]);
    }

    #[test]
    fn different_keys_or_sound_never_share() {
        let quiet = muted();
        let fast = Selection { fps: 60, ..muted() };
        let loud = Selection {
            location: "/w/a".into(),
            assets: "/assets".into(),
            ..Selection::default()
        };
        let s = session(vec![
            ("A", covered(preparing("A", &quiet))),
            ("B", covered(preparing("B", &fast))),
            ("C", covered(preparing("C", &loud))),
        ]);
        let mut launch = s.plan().launch;
        launch.sort();
        assert_eq!(
            launch,
            vec![
                vec!["A".to_string()],
                vec!["B".to_string()],
                vec!["C".to_string()]
            ]
        );
    }

    #[test]
    fn a_member_that_changes_sends_the_others_back_through_the_cover() {
        let selection = muted();
        let process = Arc::new(Owned::fake(&["DP-1", "eDP-1"]));
        let mut s = session(vec![
            ("DP-1", active(&selection, &process)),
            ("eDP-1", active(&selection, &process)),
        ]);
        assert_eq!(s.plan(), Plan::default());
        // eDP-1 starts another wallpaper (begin: Preparing, old process held).
        let other = Selection { fps: 60, ..muted() };
        let mut leaving = preparing("eDP-1", &other);
        leaving.child = Some(process.clone());
        s.outputs.insert("eDP-1".into(), leaving);
        assert_eq!(s.plan().rebuild, vec!["DP-1".to_string()]);
        // Even if its cover was confirmed first, the process still serves it.
        s.outputs.get_mut("eDP-1").unwrap().child = None;
        assert_eq!(s.plan().rebuild, vec!["DP-1".to_string()]);
    }

    #[test]
    fn pausing_stopping_failing_or_losing_one_member_restarts_only_the_rest() {
        let selection = muted();
        for leave in ["paused", "stopped", "error", "gone"] {
            let process = Arc::new(Owned::fake(&["A", "B", "C"]));
            let mut s = session(vec![
                ("A", active(&selection, &process)),
                ("B", active(&selection, &process)),
                ("C", active(&selection, &process)),
            ]);
            let b = s.outputs.get_mut("B").unwrap();
            match leave {
                "paused" => b.transition(4, Phase::Paused),
                "stopped" => b.transition(4, Phase::Stopped),
                "error" => b.fail(4, "surface-lost", "gone"),
                _ => {
                    s.outputs.remove("B");
                }
            }
            assert_eq!(s.plan().rebuild, vec!["A", "C"], "{leave}");
        }
    }

    #[test]
    fn one_member_that_is_not_active_waits_to_be_restarted() {
        let selection = muted();
        let process = Arc::new(Owned::fake(&["A", "B"]));
        let mut s = session(vec![
            ("A", active(&selection, &process)),
            ("B", active(&selection, &process)),
        ]);
        s.outputs
            .get_mut("B")
            .unwrap()
            .transition(4, Phase::Stopped);
        // A is revealing (Applying): it is restarted once it is Active.
        s.outputs.get_mut("A").unwrap().phase = Phase::Applying;
        assert!(s.plan().rebuild.is_empty());
        s.outputs.get_mut("A").unwrap().phase = Phase::Active;
        assert_eq!(s.plan().rebuild, vec!["A"]);
    }

    #[test]
    fn same_key_apart_or_arriving_restarts_together() {
        let selection = muted();
        let one = Arc::new(Owned::fake(&["A"]));
        let two = Arc::new(Owned::fake(&["B"]));
        let s = session(vec![
            ("A", active(&selection, &one)),
            ("B", active(&selection, &two)),
        ]);
        assert_eq!(s.plan().rebuild, vec!["A", "B"]);
        // A newcomer with the key of a running process brings it along.
        let s = session(vec![
            ("A", active(&selection, &one)),
            ("B", preparing("B", &selection)),
        ]);
        assert_eq!(s.plan().rebuild, vec!["A"]);
        // A different key, or sound, leaves the neighbour alone.
        let fast = Selection { fps: 60, ..muted() };
        let s = session(vec![
            ("A", active(&selection, &one)),
            ("B", preparing("B", &fast)),
        ]);
        assert!(s.plan().rebuild.is_empty());
        // Already together: nothing to do.
        let both = Arc::new(Owned::fake(&["A", "B"]));
        let s = session(vec![
            ("A", active(&selection, &both)),
            ("B", active(&selection, &both)),
        ]);
        assert_eq!(s.plan(), Plan::default());
    }

    #[test]
    fn a_process_serving_a_neighbour_is_ours_not_foreign() {
        let selection = muted();
        let process = Arc::new(Owned::fake(&["A", "B"]));
        let mut gone = active(&selection, &process);
        gone.child = None;
        let s = session(vec![("A", gone), ("B", active(&selection, &process))]);
        assert_eq!(s.renderer_pids(), vec![u64::from(process.pid())]);
    }

    #[test]
    fn the_process_dies_with_its_last_member() {
        let selection = muted();
        let process = Arc::new(Owned::fake(&["A", "B"]));
        let pid = process.pid();
        let mut s = session(vec![
            ("A", active(&selection, &process)),
            ("B", active(&selection, &process)),
        ]);
        drop(process);
        s.outputs.get_mut("A").unwrap().child = None;
        assert!(alive(pid), "B still presents with it");
        s.outputs.remove("B");
        assert!(!alive(pid), "the last member leaves, the process goes");
    }

    #[test]
    fn a_failed_spawn_fails_every_member_and_keeps_none_of_it() {
        let selection = muted();
        let mut s = session(vec![
            ("A", covered(preparing("A", &selection))),
            ("B", covered(preparing("B", &selection))),
        ]);
        s.settle_with(|_, _| Err("no engine".into()));
        for out in s.outputs.values() {
            assert_eq!(out.phase, Phase::Error);
            assert_eq!(out.error.as_ref().unwrap()["code"], "spawn");
            assert!(out.child.is_none());
        }
    }
}
