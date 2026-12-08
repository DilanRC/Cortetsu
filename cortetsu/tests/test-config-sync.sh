#!/usr/bin/env bash
# INT-PERS-04: only preferences travel, without machine keys; import keeps
# this machine's keys and backs up first; restore undoes it (also a file the
# import created); foreign, malformed, other-schema or keybind bundles change
# nothing; a symlinked file is never replaced. Temporary dirs only.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export CORTETSU_CONFIG_DIR="$tmp/a" CORTETSU_CONFIG_BACKUPS="$tmp/backups"
run() { bash "$root/cortetsu/bin/cortetsu-config-sync" "$@"; }
fail() { echo "FAIL: $*"; exit 1; }
[[ -z $(run backups) ]] || fail "no backups dir lists nothing"
mkdir -p "$tmp/a"
echo '{"schema":1,"reducedMotion":true,"screens":{"DP-1":1},"gpuType":"nvidia"}' > "$tmp/a/preferences.json"
echo '{"binds":[{"exec":"x"}]}' > "$tmp/a/keybinds.json"
echo '{"secret":"x"}' > "$tmp/a/calendar-auth.json"
run export "$tmp/bundle.json" >/dev/null
jq -e '.schema==1 and (.files|keys)==["preferences.json"] and .files["preferences.json"]=={"schema":1,"reducedMotion":true}' "$tmp/bundle.json" >/dev/null || fail "export: $(cat "$tmp/bundle.json")"
[[ $(stat -c %a "$tmp/bundle.json") == 600 ]] || fail "bundle mode"

# Another machine: its screens survive, everything else comes from the bundle.
export CORTETSU_CONFIG_DIR="$tmp/b"; mkdir -p "$tmp/b"
echo '{"schema":1,"reducedMotion":false,"screens":{"eDP-1":2},"other":1}' > "$tmp/b/preferences.json"
run import "$tmp/bundle.json" >/dev/null
jq -e '.=={"schema":1,"reducedMotion":true,"screens":{"eDP-1":2}}' "$tmp/b/preferences.json" >/dev/null || fail "import merge: $(cat "$tmp/b/preferences.json")"
[[ $(run backups | wc -l) == 1 ]] || fail "import makes one backup"
run restore >/dev/null
jq -e '.other==1 and .reducedMotion==false' "$tmp/b/preferences.json" >/dev/null || fail "restore undoes the import"

# A machine without preferences: restore removes what the import created.
export CORTETSU_CONFIG_DIR="$tmp/c" CORTETSU_CONFIG_BACKUPS="$tmp/backups-c"
run import "$tmp/bundle.json" >/dev/null
[[ -f "$tmp/c/preferences.json" ]] || fail "import creates the file"
run restore >/dev/null
[[ ! -e "$tmp/c/preferences.json" ]] || fail "restore removes a file the import created"

export CORTETSU_CONFIG_DIR="$tmp/b" CORTETSU_CONFIG_BACKUPS="$tmp/backups"
before=$(cat "$tmp/b/preferences.json")
for bad in '{"schema":1,"kind":"cortetsu-config","files":{"keybinds.json":{}}}' \
           '{"schema":1,"kind":"cortetsu-config","files":{"preferences.json":{"schema":2}}}' \
           '{"schema":1,"kind":"cortetsu-config","files":{"preferences.json":[]}}' 'not json'; do
    printf '%s\n' "$bad" > "$tmp/bad.json"
    ! run import "$tmp/bad.json" 2>/dev/null || fail "accepted: $bad"
done
[[ $(cat "$tmp/b/preferences.json") == "$before" ]] || fail "a rejected bundle changed files"
! run restore .. 2>/dev/null || fail "restore id .. accepted"
mv "$tmp/b/preferences.json" "$tmp/real.json"; ln -s "$tmp/real.json" "$tmp/b/preferences.json"
! run import "$tmp/bundle.json" 2>/dev/null || fail "symlink replaced"
[[ -L "$tmp/b/preferences.json" ]] || fail "symlink kept"
echo "PASS: config sync moves preferences only, keeps machine keys and restores"
