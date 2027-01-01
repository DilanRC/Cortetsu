from pathlib import Path
import re

repo = Path(__file__).resolve().parents[2]
helper = (repo / "cortetsu/bin/cortetsu-record").read_text(encoding="utf-8")
module = (repo / "cortetsu/modules/CortetsuRecorder.qml").read_text(encoding="utf-8")
hub = (repo / "cortetsu/modules/BottomHub.qml").read_text(encoding="utf-8")
cli = (repo / "scripts/cortetsu").read_text(encoding="utf-8")
keybinds = (repo / "dotfiles/home/.config/hypr/hyprland/keybinds.lua").read_text(encoding="utf-8")

# The helper is the native owner now (desktop-runtime-rs/src/recorder.rs);
# its behaviour runs in tests/contracts.rs::recorder_owns_process_and_preserves_output.
assert "All behavior lives in the generation's native owner" in helper
native = (repo / "cortetsu/desktop-runtime-rs/src/recorder.rs").read_text(encoding="utf-8")
assert '"gpu-screen-recorder"' in native and '"default_output"' in native and '"default_input"' in native
assert "fn starttime(pid: u32)" in native and 'state["starttime"]' in native, "PID reuse guard"
assert "busy: another Cortetsu recording operation is active" in native and "Ok(75)" in native
contracts = (repo / "cortetsu/desktop-runtime-rs/tests/contracts.rs").read_text(encoding="utf-8")
assert "fn recorder_owns_process_and_preserves_output()" in contracts
assert 'ask("start"' in module
assert 'ask("pause")' in module
assert 'ask("stop", ' in module and "--session=" in module and '"--session="' in native, "a stop names its recording"
# The state file is watched while it exists, and only then.
assert re.search(r"onLoaded: \{\s*watchChanges = true;", module) and re.search(r"onLoadFailed: \{\s*watchChanges = false;", module)
assert module.count("watchChanges = ") == 2 and "watchChanges:" not in module and "stateFile.reload()" in module
assert 'execDetached' not in module, "the shell waits for what it asked"
assert 'command: ["cortetsu-record", "status"]' in module
# The recording tile lives in the full OSD.
card = (repo / "cortetsu/modules/osd/FullContent.qml").read_text(encoding="utf-8")
assert not re.search(r"(?<!Cortetsu)Recorder\.(running|paused)", card)
assert "CortetsuRecorder." in card
assert 'Timer { interval: 2000' not in module
assert "CortetsuRecorder.running" in hub and "CortetsuRecorder.stop()" in hub
assert "record) record_cmd" in cli
assert 'create_bind(vars.kbRecord, hl.dsp.exec_cmd("cortetsu-record toggle"))' in keybinds
assert 'create_bind(vars.kbRecordSound, hl.dsp.exec_cmd("cortetsu-record toggle -s"))' in keybinds
assert 'create_bind(vars.kbRecordRegion, hl.dsp.global("cortetsu:recordRegion"))' in keybinds
assert 'caelestia record' not in keybinds
print("PASS: recorder status and stop use the owned exact-process contract")
