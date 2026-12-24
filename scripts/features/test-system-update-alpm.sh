#!/usr/bin/env bash
# cortetsu-system-update through libalpm, on a throwaway Arch system of its
# own: one package "cortetsu-probe" installed at 1.0, a file:// repository
# with 2.0, and a pacman.conf pointing at both. No root: the helper honours
# CORTETSU_UPDATE_TEST_DIR only without root, and libalpm needs root only for
# chroot (scriptlets, hooks), which the probe package does not have.
#
# It checks plan (the same list pacman would show), the full upgrade (files
# replaced, local database at 2.0, a .pacnew for a modified backup file,
# state done at 100, no warnings), the history, the advisories from recorded
# answers and a broken repository (state failed, with the reason). Hooks and
# scriptlets need root (chroot), so the warnings of a failing hook are covered
# by the unit tests of progress.rs only.
#
# jq, not python3: `cortetsu test` runs this and the CLI does not need Python.
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/../.." && pwd)
for tool in makepkg repo-add pacman-conf jq; do
    command -v "$tool" >/dev/null && continue
    # CI must never pass by skipping.
    [[ ${CORTETSU_REQUIRE_ALPM:-} == 1 ]] && { echo "FAIL: $tool not installed"; exit 1; }
    echo "SKIP: $tool not installed"; exit 0
done
# Always rebuild (incremental): an old target/debug binary must not pass.
if [[ -z ${CORTETSU_SYSTEM_UPDATE_BIN:-} ]]; then
    cargo build -q --locked --manifest-path "$repo_root/cortetsu/system-update-rs/Cargo.toml"
fi
binary=${CORTETSU_SYSTEM_UPDATE_BIN:-$repo_root/cortetsu/system-update-rs/target/debug/cortetsu-system-update}

# check JSON FILTER MESSAGE [JQ_ARGS...]: fails with the JSON unless FILTER
# is true. Values go in as --arg, never spliced into the filter.
check() {
    local json=$1 filter=$2 message=$3
    shift 3
    jq -e "$@" "$filter" >/dev/null <<<"$json" || { printf 'FAIL: %s\n%s\n' "$message" "$json"; exit 1; }
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
root=$work/root
mkdir -p "$root/var/lib/pacman/local" "$root/cache" "$root/hooks" "$root/gnupg" "$root/etc" \
    "$root/usr/share/cortetsu-probe" "$work/repo" "$work/build"

# A package at a version, with a backup file, built by makepkg.
build() {
    local version=$1 depends=${2:-}
    local dir=$work/build/$version
    mkdir -p "$dir"
    cat >"$dir/PKGBUILD" <<EOF
pkgname=cortetsu-probe
pkgver=$version
pkgrel=1
pkgdesc="Cortetsu updater test package"
arch=(any)
license=(GPL-3.0-or-later)
backup=(etc/cortetsu-probe.conf)
depends=($depends)
package() {
    install -Dm644 /dev/stdin "\$pkgdir/usr/share/cortetsu-probe/version" <<<"$version"
    install -Dm644 /dev/stdin "\$pkgdir/etc/cortetsu-probe.conf" <<<"setting=$version"
}
EOF
    (cd "$dir" && PKGDEST=$work/repo SRCDEST=$dir BUILDDIR=$dir makepkg -f --nodeps --noconfirm >/dev/null 2>&1)
}

# 1.0 as if installed: its files and its local database entry.
printf '9\n' >"$root/var/lib/pacman/local/ALPM_DB_VERSION"
entry=$root/var/lib/pacman/local/cortetsu-probe-1.0-1
mkdir -p "$entry"
printf '1.0\n' >"$root/usr/share/cortetsu-probe/version"
printf 'setting=1.0\n' >"$root/etc/cortetsu-probe.conf"
original=$(md5sum "$root/etc/cortetsu-probe.conf" | cut -d' ' -f1)
cat >"$entry/desc" <<EOF
%NAME%
cortetsu-probe

%VERSION%
1.0-1

%ARCH%
any

%INSTALLDATE%
1

%REASON%
0

EOF
cat >"$entry/files" <<EOF
%FILES%
etc/
etc/cortetsu-probe.conf
usr/
usr/share/
usr/share/cortetsu-probe/
usr/share/cortetsu-probe/version

%BACKUP%
etc/cortetsu-probe.conf	$original

EOF
# Changed by the user since: 2.0 must not overwrite it.
printf 'setting=mine\n' >"$root/etc/cortetsu-probe.conf"

build 2.0
repo-add -q "$work/repo/probe.db.tar.gz" "$work/repo"/cortetsu-probe-2.0-1-any.pkg.tar.* >/dev/null

cat >"$work/pacman.conf" <<EOF
[options]
RootDir = $root
DBPath = $root/var/lib/pacman/
CacheDir = $root/cache/
LogFile = $root/pacman.log
GPGDir = $root/gnupg/
HookDir = $root/hooks/
Architecture = auto
SigLevel = Never
DisableSandbox

[probe]
Server = file://$work/repo
EOF

export CORTETSU_UPDATE_TEST_DIR=$work XDG_RUNTIME_DIR=$work/runtime
mkdir -p "$XDG_RUNTIME_DIR"

plan=$("$binary" plan)
check "$plan" '.error == ""' "plan reported an error"
check "$plan" '[.packages[] | [.name, .from, .to]] == [["cortetsu-probe", "1.0-1", "2.0-1"]]' "plan lists the probe 1.0 -> 2.0"
check "$plan" '.packages[0].repo == "probe"' "plan names the repository"
check "$plan" '.download > 0 and .download == .packages[0].size' "plan download is the package size"
[[ $(cat "$root/usr/share/cortetsu-probe/version") == 1.0 ]] || { echo "plan changed the system"; exit 1; }

# A failed earlier run left a .part larger than the package: resuming it is
# impossible, so run must drop it instead of failing on every retry.
mkdir -p "$root/cache"
head -c 1048576 /dev/zero >"$root/cache/$(basename "$work/repo"/cortetsu-probe-2.0-1-any.pkg.tar.*).part"
"$binary" run || : # the checks below report a failed run with its status
status=$(<"$work/status.json")
check "$status" '.state == "done" and .phase == "done" and .percent == 100' "run ends done at 100"
compgen -G "$root/cache/*.part" >/dev/null && { echo "FAIL: a stale .part survived the run"; exit 1; }
check "$status" '[.packages[].name] == ["cortetsu-probe"]' "run lists the probe"
check "$status" '.bytes == .download and .download > 0' "run counts the whole download"
check "$status" '.warnings == []' "a clean run has no warnings"
check "$status" '.pacnew == [$root + "/etc/cortetsu-probe.conf.pacnew"]' "run reports the .pacnew" --arg root "$root"
[[ $(<"$root/usr/share/cortetsu-probe/version") == 2.0 ]] || { echo "FAIL: files not upgraded"; exit 1; }
[[ $(<"$root/etc/cortetsu-probe.conf") == setting=mine ]] || { echo "FAIL: a changed backup file is kept"; exit 1; }
[[ $(<"$root/etc/cortetsu-probe.conf.pacnew") == setting=2.0 ]] || { echo "FAIL: .pacnew content"; exit 1; }
[[ -e $root/var/lib/pacman/local/cortetsu-probe-2.0-1/desc ]] || { echo "FAIL: local database not at 2.0"; exit 1; }
grep -qF "upgraded cortetsu-probe (1.0-1 -> 2.0-1)" "$root/pacman.log" || { echo "FAIL: pacman.log"; exit 1; }

# The history names Ajustes and the package it changed, newest first.
history=$("$binary" history)
check "$history" '.error == ""' "history reported an error"
check "$history" '.transactions[0] | .command == "Ajustes" and .result == "completed"' "history names Ajustes"
check "$history" '.transactions[0].changes == [{"op": "upgraded", "name": "cortetsu-probe", "from": "1.0-1", "to": "2.0-1"}]' "history lists the change"

# Advisories, from recorded answers (no network in a test system): the
# installed 2.0 is older than the fix 2.1, 1.0-era groups are left out.
mkdir -p "$work/fixtures"
cat >"$work/fixtures/all.json" <<'EOF2'
[{"name": "AVG-9001", "packages": ["cortetsu-probe"], "status": "Vulnerable", "severity": "High",
  "type": "arbitrary code execution", "affected": "2.0-1", "fixed": "2.1-1", "issues": ["CVE-2099-0001"], "advisories": []},
 {"name": "AVG-9002", "packages": ["cortetsu-probe"], "status": "Fixed", "severity": "Low",
  "type": "x", "affected": "0.9-1", "fixed": "1.5-1", "issues": [], "advisories": []}]
EOF2
printf '{"id": "CVE-2099-0001", "summary": "Probe overflow"}' >"$work/fixtures/CVE-2099-0001"
advisories=$("$binary" advisories)
check "$advisories" '.error == "" and (.stale | not)' "advisories reported an error"
check "$advisories" '[.advisories[].avg] == ["AVG-9001"]' "only the group affecting 2.0"
check "$advisories" '.advisories[0].packages == [{"name": "cortetsu-probe", "installed": "2.0-1", "upgradeable": false}]' "the affected package"
check "$advisories" '.advisories[0].cves == [{"id": "CVE-2099-0001", "summary": ""}]' "OSV is asked only on request"
cves=$("$binary" cves CVE-2099-0001 'CVE-2099-{1,2}')
check "$cves" '. == {"summaries": {"CVE-2099-0001": "Probe overflow"}, "error": ""}' "cves: valid id only"
check "$("$binary" advisories)" '.advisories[0].cves == [{"id": "CVE-2099-0001", "summary": "Probe overflow"}]' "summaries cached from then on"
every=$("$binary" advisories --all)
check "$every" '[.advisories[].avg] == ["AVG-9001", "AVG-9002"]' "--all keeps every group"
check "$every" '.advisories[1].packages == [{"name": "cortetsu-probe", "installed": "2.0-1", "upgradeable": false, "affected": false}]' "--all says what is not affected"
check "$("$binary" cve CVE-2099-0001)" '.error == "" and .record.summary == "Probe overflow"' "the whole OSV record"
check "$("$binary" cve CVE-2099-0002)" '.record == null and .error != ""' "an unknown CVE says why"

# Up to date: done, nothing changed.
"$binary" run
check "$(<"$work/status.json")" '.state == "done" and .packages == []' "up to date: done, nothing changed"

# 3.0 needs a package no repository has: failed, with the reason, nothing changed.
rm -f "$work/repo"/*.pkg.tar.* "$work/repo"/probe.*
build 3.0 cortetsu-missing
repo-add -q "$work/repo/probe.db.tar.gz" "$work/repo"/cortetsu-probe-3.0-1-any.pkg.tar.* >/dev/null
if "$binary" run; then echo "a broken upgrade must fail"; exit 1; fi
status=$(<"$work/status.json")
check "$status" '.state == "failed" and .phase == "failed"' "a broken upgrade fails"
check "$status" '(.error | contains("cortetsu-missing")) and (.error | contains("necesita"))' "the reason names the missing package"
[[ $(cat "$root/usr/share/cortetsu-probe/version") == 2.0 ]] || { echo "a failed upgrade changed files"; exit 1; }


# A stop during the download (the test hook stands for `cancel`): the
# packages stay in the cache, nothing is installed, state cancelled.
rm -f "$work/repo"/*.pkg.tar.* "$work/repo"/probe.*
build 4.0
repo-add -q "$work/repo/probe.db.tar.gz" "$work/repo"/cortetsu-probe-4.0-1-any.pkg.tar.* >/dev/null
CORTETSU_UPDATE_TEST_STOP_AFTER_DOWNLOAD=1 "$binary" run
status=$(<"$work/status.json")
check "$status" '.state == "cancelled" and .phase == "cancelled" and .steps.repo == "cancelled"' "a stop after the download cancels"
check "$status" '.error | contains("no cambió")' "the cancel says nothing changed"
compgen -G "$root/cache/cortetsu-probe-4.0-1-*.pkg.tar.*" >/dev/null || { echo "FAIL: the download is not kept in the cache"; exit 1; }
[[ $(<"$root/usr/share/cortetsu-probe/version") == 2.0 ]] || { echo "FAIL: a cancelled upgrade installed"; exit 1; }

# A repository without `Usage = Upgrade`, listed first, has a newer version:
# pacman -Syu leaves it alone, so the run below is done, not «quedan
# paquetes pendientes».
mkdir -p "$work/held"
build 5.0
mv "$work/repo"/cortetsu-probe-5.0-* "$work/held/"
repo-add -q "$work/held/held.db.tar.gz" "$work/held"/cortetsu-probe-5.0-1-any.pkg.tar.* >/dev/null
sed -i "s|^\[probe\]|[held]\nServer = file://$work/held\nUsage = Sync Search Install\n\n&|" "$work/pacman.conf"

# «Actualizar todo»: the repositories, then yay (a fake, as this user) whose
# root requests go through `priv` to the run, which checks them and runs a
# fake pacman; then a fake flatpak. Every answer the bridge gave is recorded.
uid=$(id -u)
mkdir -p "$work/aur"
aurpkg=$work/aur/cortetsu-aur-1-1-any.pkg.tar.zst
printf 'x' >"$aurpkg"
cat >"$work/fake-pacman" <<'EOF2'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$CORTETSU_UPDATE_TEST_DIR/pacman-calls"
# -S and -U leave the package in the local database, as pacman would.
put() {
    mkdir -p "$PROBE_DB/$1-1-1"
    printf '%%NAME%%\n%s\n\n%%VERSION%%\n1-1\n\n' "$1" >"$PROBE_DB/$1-1-1/desc"
    printf '%%FILES%%\n' >"$PROBE_DB/$1-1-1/files"
}
case $1 in
-S) for t in "${@:2}"; do [[ $t == -* || $t == /* ]] || put "${t##*/}"; done ;;
-U) put cortetsu-aur ;;
esac
echo "fake pacman $1"
EOF2
cat >"$work/fake-yay" <<'EOF2'
#!/usr/bin/env bash
# The helper's own bridge, as yay calls it: --sudo PROGRAM --sudoflags WORD.
while [[ $# -gt 0 ]]; do
    case $1 in --sudo) sudo=$2; shift ;; --sudoflags) flags=$2; shift ;; esac
    shift
done
answers=$CORTETSU_UPDATE_TEST_DIR/bridge-answers
[[ -S /proc/self/fd/3 || $(readlink /proc/self/fd/3) == socket:* ]] || { echo "no fd 3"; exit 9; }
[[ $(readlink /proc/self/fd/0) == /dev/null ]] || { echo "stdin is not /dev/null"; exit 9; }
ask() { "$sudo" "$flags" pacman "$@"; echo "$? $*" >>"$answers"; }
case ${FAKE_YAY:-ok} in
ok)
    echo -e "\e[1m:: compilando cortetsu-aur\e[0m"
    ask -S --noconfirm --config /etc/pacman.conf -- extra/cowsay
    ask -D --asdeps -q --noconfirm --config /etc/pacman.conf -- cowsay
    ask -U --noconfirm --config /etc/pacman.conf -- "$AURPKG"
    ask -S --noconfirm --root /tmp/evil -- cowsay
    ask -R -s -u --noconfirm --config /etc/pacman.conf -- cortetsu-probe
    ask -R -s -u --noconfirm --config /etc/pacman.conf -- base-devel
    # A make dependency from the AUR (-U) next to one from a repository (-S).
    ask -R -s -u --noconfirm --config /etc/pacman.conf -- cortetsu-aur cowsay
    "$sudo" "$flags" -v; echo "$? priv -v" >>"$answers"
    # sudoloop: yay repeats this one in a tight loop until it succeeds.
    "$sudo" -v; echo "$? -v" >>"$answers"
    exit 0 ;;
fail) echo "error: no se pudo compilar cortetsu-aur"; exit 1 ;;
hang) echo "compilando sin fin"; sleep 60; touch "$CORTETSU_UPDATE_TEST_DIR/hang-survived"; exit 0 ;;
esac
EOF2
printf '#!/usr/bin/env bash\necho "Nothing to do."\n' >"$work/fake-flatpak"
chmod +x "$work/fake-pacman" "$work/fake-yay" "$work/fake-flatpak"
export CORTETSU_UPDATE_TEST_YAY=$work/fake-yay CORTETSU_UPDATE_TEST_PACMAN=$work/fake-pacman \
    CORTETSU_UPDATE_TEST_FLATPAK=$work/fake-flatpak AURPKG=$aurpkg PROBE_DB=$root/var/lib/pacman/local

"$binary" run all "$uid" || : # the checks report a failed run
status=$(<"$work/status.json")
check "$status" '.state == "done" and .mode == "all" and .percent == 100' "all: done at 100"
check "$status" '.steps == {"repo": "done", "aur": "done", "flatpak": "done"}' "all: every step done"
[[ $(<"$root/usr/share/cortetsu-probe/version") == 4.0 ]] || { echo "FAIL: all did not upgrade the repositories"; exit 1; }
check "$status" '.log | index(":: compilando cortetsu-aur") != null' "yay's output, without colours, is in the log"
check "$status" '.log | index("Nothing to do.") != null' "flatpak's output is in the log"
expected=$(printf '%s\n' \
    "0 -S --noconfirm --config /etc/pacman.conf -- extra/cowsay" \
    "0 -D --asdeps -q --noconfirm --config /etc/pacman.conf -- cowsay" \
    "0 -U --noconfirm --config /etc/pacman.conf -- $aurpkg" \
    "1 -S --noconfirm --root /tmp/evil -- cowsay" \
    "1 -R -s -u --noconfirm --config /etc/pacman.conf -- cortetsu-probe" \
    "1 -R -s -u --noconfirm --config /etc/pacman.conf -- base-devel" \
    "0 -R -s -u --noconfirm --config /etc/pacman.conf -- cortetsu-aur cowsay" \
    "1 priv -v" \
    "0 -v")
[[ $(stat -c %a "$work/status.json") == 640 ]] || { echo "FAIL: the AUR build output is readable by every user"; exit 1; }
[[ $(<"$work/bridge-answers") == "$expected" ]] || { printf 'FAIL: bridge answers\n%s\n' "$(<"$work/bridge-answers")"; exit 1; }
[[ $(wc -l <"$work/pacman-calls") == 4 ]] || { printf 'FAIL: pacman ran for a refused request\n%s\n' "$(<"$work/pacman-calls")"; exit 1; }
grep -q -- '--root' "$work/pacman-calls" && { echo "FAIL: --root reached pacman"; exit 1; }

# INT-DEV-05 off: the same run without the AUR step; yay never starts.
rm -f "$work/bridge-answers"
"$binary" run all-no-aur "$uid"
status=$(<"$work/status.json")
check "$status" '.state == "done" and .mode == "all" and .steps == {"repo": "done", "aur": "off", "flatpak": "done"}' "all-no-aur: the AUR is off, not missing, flatpak runs"
[[ ! -e $work/bridge-answers ]] || { echo "FAIL: all-no-aur ran yay"; exit 1; }

# yay fails: the repositories stay done, the run fails naming the AUR.
rm -f "$work/bridge-answers"
if FAKE_YAY=fail "$binary" run all "$uid"; then echo "FAIL: a failed AUR step must fail the run"; exit 1; fi
status=$(<"$work/status.json")
check "$status" '.state == "failed" and .steps.repo == "done" and .steps.aur == "failed" and .steps.flatpak == "done"' "AUR failure is reported, flatpak still runs"
check "$status" '(.error | startswith("Repositorios actualizados")) and (.error | contains("AUR: yay terminó con el código 1"))' "the error says what was done and what failed"

# Cancel while yay builds: its process group ends, the run says cancelled.
FAKE_YAY=hang "$binary" run all "$uid" &
run_pid=$!
for _ in $(seq 100); do
    jq -e '.phase == "aur" and .cancellable' "$work/status.json" >/dev/null 2>&1 && break
    sleep 0.1
done
kill -TERM "$run_pid"
wait "$run_pid" || :
status=$(<"$work/status.json")
check "$status" '.state == "cancelled" and .steps.aur == "cancelled" and .steps.flatpak == "cancelled"' "cancel during AUR"
check "$status" '.error | contains("repositorios quedaron actualizados")' "the cancel says the repositories are done"
sleep 1
[[ -e $work/hang-survived ]] && { echo "FAIL: yay outlived the cancel"; exit 1; }

# No network: the databases cannot sync; the reason says so, nothing changes.
sed -i "s|^Server = .*|Server = file://$work/offline|" "$work/pacman.conf"
if "$binary" run all "$uid"; then echo "FAIL: an offline run must fail"; exit 1; fi
status=$(<"$work/status.json")
check "$status" '.state == "failed" and .steps == {"repo": "failed", "aur": "skipped", "flatpak": "skipped"}' "offline: failed before the AUR, the rest never started"
check "$status" '.error | contains("conexión")' "offline: the reason mentions the connection"

echo "PASS: libalpm plan and upgrade on a test system: same list, files and database replaced, .pacnew kept, broken dependency reported, history names Ajustes, advisories matched, cancel after download, all mode with the AUR bridge (what this run installed can be removed, nothing else), sudoloop, AUR failure, cancel during AUR, offline"
