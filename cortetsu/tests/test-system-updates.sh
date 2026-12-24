#!/usr/bin/env bash
# SYSUP-03/AU2-01: each source reports its own failure; a failed AUR query
# is never "no updates". Fake checkupdates/yay on PATH, no network.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
bin=$(mktemp -d); trap 'rm -rf "$bin"' EXIT
run() { # repo_code repo_out yay_code yay_out yay_err [flatpak_code flatpak_out]
    printf '#!/bin/sh\nprintf "%%b" "%s"\nexit %s\n' "$2" "$1" > "$bin/checkupdates"
    printf '#!/bin/sh\nprintf "%%b" "%s"\nprintf "%%b" "%s" >&2\nexit %s\n' "$4" "$5" "$3" > "$bin/yay"
    printf '#!/bin/sh\nprintf "%%b" "%s"\nexit %s\n' "${7:-}" "${6:-0}" > "$bin/flatpak"
    chmod +x "$bin/checkupdates" "$bin/yay" "$bin/flatpak"
    PATH="$bin:/usr/bin:/bin" bash "$root/cortetsu/bin/cortetsu-system-updates" ${SKIP:+--skip-repo} ${NOAUR:+--skip-aur}
}
# jq, not python3: the CLI that runs this suite does not need Python.
check() { jq -e "$2" <<<"$1" >/dev/null || { echo "FAIL: $3: $1"; exit 1; }; }
check "$(run 2 '' 1 '' '')" '.repo==[] and .aur==[] and .repoError=="" and .aurError==""' "nothing pending"
check "$(run 0 'linux 1 -> 2\n' 0 'yay-bin 1 -> 2\n' '')" '.repo[0].to=="2" and .aur[0].name=="yay-bin"' "updates"
check "$(run 1 '' 1 '' 'error: failed to get AUR info\n')" '.repoError!="" and .aurError!="" and .aur==[]' "both sources failed"
check "$(run 2 '' 1 '' ' -> Missing AUR Packages:  foo\n')" '.aurError==""' "foreign-package warning is not an error"
check "$(run 2 '' 1 '' 'dial tcp: lookup aur.archlinux.org: no such host\n')" '.aurError!=""' "network failure without the word error"
check "$(run 2 '' 1 '' 'warning: something minor\n')" '.aurError==""' "warnings alone are not a failure"
check "$(run 2 '' 3 '' '')" '.aurError|contains("3")' "unexpected yay exit"
check "$(run 2 '' 1 '' '' 0 'org.app.X\t1.2\tstable\norg.rt.Y\t\t24.08\n')" '[.flatpak[].to]==["1.2","24.08"] and .hasFlatpak' "flatpak updates"
check "$(run 2 '' 1 '' '' 1 '')" '.flatpak==[] and (.flatpakError|contains("1"))' "flatpak failure"
# Ajustes reads the repositories with cortetsu-system-update plan: a broken
# checkupdates must not surface here when --skip-repo is passed.
check "$(SKIP=1 run 1 '' 0 'yay-bin 1 -> 2\n' '')" '.repo==[] and .repoError=="" and .aur[0].name=="yay-bin"' "skip repo"
# INT-DEV-05 off: yay is not even run, and its absence is not an error.
check "$(NOAUR=1 run 2 '' 0 "yay-bin 1 -> 2\n\$(touch $bin/yay-ran)" '')" '.aur==[] and .aurError=="" and .hasYay==false' "skip aur"
[[ ! -e "$bin/yay-ran" ]] || { echo "FAIL: --skip-aur ran yay"; exit 1; }
run 2 '' 0 "yay-bin 1 -> 2\n\$(touch $bin/yay-ran)" '' >/dev/null
[[ -e "$bin/yay-ran" ]] || { echo "FAIL: the probe for yay does not work"; exit 1; }
# Turning the integration off mid-check (SIGTERM) stops yay too.
printf '#!/bin/sh\necho $$ > "%s/yay-pid"\nexec sleep 30\n' "$bin" > "$bin/yay"
PATH="$bin:/usr/bin:/bin" bash "$root/cortetsu/bin/cortetsu-system-updates" --skip-repo >/dev/null & helper=$!
for _ in $(seq 50); do [[ -s "$bin/yay-pid" ]] && break; sleep 0.1; done
kill "$helper"; code=0; wait "$helper" || code=$?
[[ $code == 143 ]] || { echo "FAIL: stopped with $code"; exit 1; }
for _ in $(seq 30); do kill -0 "$(<"$bin/yay-pid")" 2>/dev/null || break; sleep 0.1; done
! kill -0 "$(<"$bin/yay-pid")" 2>/dev/null || { echo "FAIL: yay outlives the check"; exit 1; }
echo "PASS: system updates report per-source failures"
