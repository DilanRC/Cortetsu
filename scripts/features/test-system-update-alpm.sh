#!/usr/bin/env bash
# cortetsu-system-update through libalpm, on a throwaway Arch system of its
# own: one package "cortetsu-probe" installed at 1.0, a file:// repository
# with 2.0, and a pacman.conf pointing at both. No root: the helper honours
# CORTETSU_UPDATE_TEST_DIR only without root, and libalpm needs root only for
# chroot (scriptlets, hooks), which the probe package does not have.
#
# It checks plan (the same list pacman would show), the full upgrade (files
# replaced, local database at 2.0, a .pacnew for a modified backup file,
# state done at 100) and a broken repository (state failed, with the reason).
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/../.." && pwd)
binary=${CORTETSU_SYSTEM_UPDATE_BIN:-$repo_root/cortetsu/system-update-rs/target/debug/cortetsu-system-update}
[[ -x $binary ]] || cargo build -q --manifest-path "$repo_root/cortetsu/system-update-rs/Cargo.toml"
for tool in makepkg repo-add pacman-conf; do
    command -v "$tool" >/dev/null || { echo "SKIP: $tool not installed"; exit 0; }
done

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
python3 - "$plan" <<'EOF'
import json, sys
plan = json.loads(sys.argv[1])
assert plan["error"] == "", plan
assert [(p["name"], p["from"], p["to"]) for p in plan["packages"]] == [("cortetsu-probe", "1.0-1", "2.0-1")], plan
assert plan["download"] > 0 and plan["download"] == plan["packages"][0]["size"], plan
EOF
[[ $(cat "$root/usr/share/cortetsu-probe/version") == 1.0 ]] || { echo "plan changed the system"; exit 1; }

"$binary" run
python3 - "$work/status.json" "$root" <<'EOF'
import json, pathlib, sys
status = json.loads(pathlib.Path(sys.argv[1]).read_text())
root = pathlib.Path(sys.argv[2])
assert status["state"] == "done" and status["phase"] == "done" and status["percent"] == 100, status
assert [p["name"] for p in status["packages"]] == ["cortetsu-probe"], status
assert status["bytes"] == status["download"] > 0, status
assert status["pacnew"] == [str(root / "etc/cortetsu-probe.conf.pacnew")], status
assert (root / "usr/share/cortetsu-probe/version").read_text() == "2.0\n"
assert (root / "etc/cortetsu-probe.conf").read_text() == "setting=mine\n", "a changed backup file is kept"
assert (root / "etc/cortetsu-probe.conf.pacnew").read_text() == "setting=2.0\n"
assert (root / "var/lib/pacman/local/cortetsu-probe-2.0-1/desc").exists()
log = (root / "pacman.log").read_text()
assert "upgraded cortetsu-probe (1.0-1 -> 2.0-1)" in log, log
EOF

# The history names Ajustes and the package it changed, newest first.
python3 - "$("$binary" history)" <<'EOF2'
import json, sys
h = json.loads(sys.argv[1])
assert h["error"] == "", h
first = h["transactions"][0]
assert first["command"] == "Ajustes" and first["result"] == "completed", first
assert first["changes"] == [{"op": "upgraded", "name": "cortetsu-probe", "from": "1.0-1", "to": "2.0-1"}], first
EOF2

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
python3 - "$("$binary" advisories)" <<'EOF2'
import json, sys
a = json.loads(sys.argv[1])
assert a["error"] == "" and not a["stale"], a
assert [g["avg"] for g in a["advisories"]] == ["AVG-9001"], a
g = a["advisories"][0]
assert g["packages"] == [{"name": "cortetsu-probe", "installed": "2.0-1", "upgradeable": False}], g
assert g["cves"] == [{"id": "CVE-2099-0001", "summary": ""}], "OSV is asked only on request"
EOF2
python3 - "$("$binary" cves CVE-2099-0001 'CVE-2099-{1,2}')" "$("$binary" advisories)" <<'EOF2'
import json, sys
c = json.loads(sys.argv[1])
assert c == {"summaries": {"CVE-2099-0001": "Probe overflow"}, "error": ""}, c
a = json.loads(sys.argv[2])
assert a["advisories"][0]["cves"] == [{"id": "CVE-2099-0001", "summary": "Probe overflow"}], "cached from then on"
EOF2

# Up to date: done, nothing changed.
"$binary" run
python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); assert s["state"]=="done" and s["packages"]==[], s' "$work/status.json"

# 3.0 needs a package no repository has: failed, with the reason, nothing changed.
rm -f "$work/repo"/*.pkg.tar.* "$work/repo"/probe.*
build 3.0 cortetsu-missing
repo-add -q "$work/repo/probe.db.tar.gz" "$work/repo"/cortetsu-probe-3.0-1-any.pkg.tar.* >/dev/null
if "$binary" run; then echo "a broken upgrade must fail"; exit 1; fi
python3 - "$work/status.json" <<'EOF'
import json, sys
s = json.load(open(sys.argv[1]))
assert s["state"] == "failed" and s["phase"] == "failed", s
assert "cortetsu-missing" in s["error"] and "necesita" in s["error"], s
EOF
[[ $(cat "$root/usr/share/cortetsu-probe/version") == 2.0 ]] || { echo "a failed upgrade changed files"; exit 1; }

echo "PASS: libalpm plan and upgrade on a test system: same list, files and database replaced, .pacnew kept, broken dependency reported, history names Ajustes, advisories matched"
