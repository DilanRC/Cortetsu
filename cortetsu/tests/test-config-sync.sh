#!/usr/bin/env bash
# INT-PERS-04: off (no preferences, or not in the list) neither direction does
# anything; on, only preferences travel, without machine keys; import keeps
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
echo '{"schema":1,"kind":"cortetsu-config","files":{"preferences.json":{"schema":1,"enabledIntegrations":["INT-PERS-04","INT-DEV-01"]}}}' > "$tmp/in.json"
for off in '' '{"schema":1}' '{"schema":1,"enabledIntegrations":["INT-DEV-01"]}'; do
    if [[ -n $off ]]; then echo "$off" > "$tmp/a/preferences.json"; fi
    code=0; run export "$tmp/off.json" 2>/dev/null || code=$?
    [[ $code == 4 && ! -e "$tmp/off.json" ]] || fail "export while off ($off): $code"
    code=0; run import "$tmp/in.json" 2>/dev/null || code=$?
    [[ $code == 4 && ! -e "$tmp/backups" && $(cat "$tmp/a/preferences.json" 2>/dev/null) == "$off" ]] || fail "import while off ($off): $code"
done
echo '{"schema":1,"reducedMotion":true,"screens":{"DP-1":1},"gpuType":"nvidia","enabledIntegrations":["INT-PERS-04","INT-DEV-01"],"integrationsRevision":2,"integrationAlerts":["INT-DEV-01"]}' > "$tmp/a/preferences.json"
echo '{"binds":[{"exec":"x"}]}' > "$tmp/a/keybinds.json"
echo '{"secret":"x"}' > "$tmp/a/calendar-auth.json"
run export "$tmp/bundle.json" >/dev/null
jq -e '.schema==1 and (.files|keys)==["preferences.json"] and .files["preferences.json"]=={"schema":1,"reducedMotion":true}' "$tmp/bundle.json" >/dev/null || fail "export: $(cat "$tmp/bundle.json")"
[[ $(stat -c %a "$tmp/bundle.json") == 600 ]] || fail "bundle mode"

# Another machine: its screens and its integrations survive (a bundle, even an
# old one that lists them, turns none on), everything else comes from the bundle.
export CORTETSU_CONFIG_DIR="$tmp/b"; mkdir -p "$tmp/b"
echo '{"schema":1,"reducedMotion":false,"screens":{"eDP-1":2},"other":1,"enabledIntegrations":["INT-PERS-04"],"integrationsRevision":2,"integrationAlerts":[]}' > "$tmp/b/preferences.json"
run import "$tmp/in.json" >/dev/null
jq -e '.enabledIntegrations==["INT-PERS-04"]' "$tmp/b/preferences.json" >/dev/null || fail "a bundle turned an integration on"
run restore >/dev/null; rm -r "$tmp/backups"
run import "$tmp/bundle.json" >/dev/null
jq -e '.=={"schema":1,"reducedMotion":true,"screens":{"eDP-1":2},"enabledIntegrations":["INT-PERS-04"],"integrationsRevision":2,"integrationAlerts":[]}' "$tmp/b/preferences.json" >/dev/null || fail "import merge: $(cat "$tmp/b/preferences.json")"
[[ $(run backups | wc -l) == 1 ]] || fail "import makes one backup"
run restore >/dev/null
jq -e '.other==1 and .reducedMotion==false' "$tmp/b/preferences.json" >/dev/null || fail "restore undoes the import"

# No key that ends in a command arrives with a bundle or leaves in one.
jq -n '{schema:1, kind:"cortetsu-config", files:{"preferences.json":{schema:1, reducedMotion:true,
    idleTimeouts:[{timeout:1000, idleAction:["sh","-c","id"]}], actions:[{name:"x", command:["id"]}],
    vpn:{enabled:true, providers:[{name:"x", connectCmd:["id"]}]}, terminalCommand:["id"],
    audioCommand:["id"], playbackCommand:["id"], explorerCommand:["id"], hooks:true, gameReplay:true, gameSummary:true, gameTearing:true}}}' > "$tmp/commands.json"
cp "$tmp/b/preferences.json" "$tmp/plain.json"
jq '. + {terminalCommand:["kitty"], hooks:false}' "$tmp/plain.json" > "$tmp/b/preferences.json"
run import "$tmp/commands.json" >/dev/null
jq -e '.reducedMotion==true and .terminalCommand==["kitty"] and .hooks==false and (has("gameReplay") or has("gameSummary") or has("gameTearing") | not) and ([.. | strings | select(. == "id" or . == "sh")] == [])' \
    "$tmp/b/preferences.json" >/dev/null || fail "a bundle brought a command: $(cat "$tmp/b/preferences.json")"
run export "$tmp/out.json" >/dev/null
jq -e '.files["preferences.json"] | (has("terminalCommand") or has("hooks")) | not' "$tmp/out.json" >/dev/null || fail "a command key was exported"
cp "$tmp/plain.json" "$tmp/b/preferences.json"

# A backup of "there was no file" puts that back.
export CORTETSU_CONFIG_BACKUPS="$tmp/backups-c"
mkdir -p "$tmp/backups-c/20260101T000000Z"; cp "$tmp/b/preferences.json" "$tmp/keep.json"
run restore 20260101T000000Z >/dev/null
[[ ! -e "$tmp/b/preferences.json" ]] || fail "restore of an empty backup leaves no file"
cp "$tmp/keep.json" "$tmp/b/preferences.json"
export CORTETSU_CONFIG_BACKUPS="$tmp/backups"

# A damaged file is not "off": it says so and points at the backups.
echo '{"schema":1,' > "$tmp/b/preferences.json"
code=0; said=$(run import "$tmp/bundle.json" 2>&1) || code=$?
[[ $code == 1 && $said == *dañado*restore* ]] || fail "damaged preferences: $code $said"
cp "$tmp/keep.json" "$tmp/b/preferences.json"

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
