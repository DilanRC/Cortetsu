#!/usr/bin/env bash
# The build gate must reject an engine-only QML error that qmllint accepts.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHECK="$REPO/cortetsu/bin/check-qml-compile.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/ok" "$WORK/bad"
printf 'import QtQuick\nimport Quickshell\nShellRoot { Item { x: 1 } }\n' > "$WORK/ok/shell.qml"
# Same shape as the clipboard regression: one property assigned twice.
printf 'import QtQuick\nimport Quickshell\nShellRoot { Item {\n x: 1\n x: 1\n } }\n' > "$WORK/bad/shell.qml"

"$CHECK" "$WORK/ok" >/dev/null
if output="$("$CHECK" "$WORK/bad" 2>&1)"; then
    printf 'FAIL: duplicated property compiled\n' >&2; exit 1
fi
grep -q 'Property value set multiple times' <<<"$output" \
    || { printf 'FAIL: unexpected diagnostic:\n%s\n' "$output" >&2; exit 1; }

# A file shell.qml loads only through Loader.source must be compiled too.
mkdir -p "$WORK/dynamic/modules"
printf 'import QtQuick\nimport Quickshell\nShellRoot { Loader { active: false; source: "modules/Late.qml" } }\n' \
    > "$WORK/dynamic/shell.qml"
printf 'import QtQuick\nItem {\n y: 1\n y: 1\n}\n' > "$WORK/dynamic/modules/Late.qml"
if output="$("$CHECK" "$WORK/dynamic" 2>&1)"; then
    printf 'FAIL: broken Loader.source target compiled\n' >&2; exit 1
fi
grep -q 'Late.qml.*Property value set multiple times' <<<"$output" \
    || { printf 'FAIL: unexpected Loader diagnostic:\n%s\n' "$output" >&2; exit 1; }
printf 'import QtQuick\nItem { y: 1 }\n' > "$WORK/dynamic/modules/Late.qml"
"$CHECK" "$WORK/dynamic" >/dev/null
# The same from any other file, by source: or Qt.resolvedUrl(), relative to it.
mkdir -p "$WORK/dynamic/modules/deep"
printf 'import QtQuick\nLoader { active: false; source: "deep/One.qml"; Component.onCompleted: if (active) setSource(Qt.resolvedUrl("deep/Two.qml"), {}) }\n' \
    > "$WORK/dynamic/modules/Late.qml"
for broken in One Two; do
    printf 'import QtQuick\nItem { y: 1 }\n' | tee "$WORK/dynamic/modules/deep/One.qml" > "$WORK/dynamic/modules/deep/Two.qml"
    "$CHECK" "$WORK/dynamic" >/dev/null
    printf 'import QtQuick\nItem {\n y: 1\n y: 1\n}\n' > "$WORK/dynamic/modules/deep/$broken.qml"
    if output="$("$CHECK" "$WORK/dynamic" 2>&1)"; then
        printf 'FAIL: broken %s.qml, loaded by URL from another file, compiled\n' "$broken" >&2; exit 1
    fi
    grep -q "$broken.qml.*Property value set multiple times" <<<"$output" \
        || { printf 'FAIL: unexpected diagnostic:\n%s\n' "$output" >&2; exit 1; }
    rm "$WORK/dynamic/modules/deep/$broken.qml"
    ! "$CHECK" "$WORK/dynamic" >/dev/null 2>&1 || { printf 'FAIL: missing %s.qml accepted\n' "$broken" >&2; exit 1; }
done

# A composed generation loads main.qml by file: URL. An import of a single
# file only resolves through qs:, so the check has to try both routes.
mkdir -p "$WORK/cached/modules"
printf 'import QtQuick\nimport Quickshell\nShellRoot { LazyLoader { source: "file://" + Quickshell.shellDir + "/main.qml"; active: true } }\n' \
    > "$WORK/cached/shell.qml"
printf 'import QtQuick\nItem { y: 1 }\n' > "$WORK/cached/modules/Card.qml"
printf 'import QtQuick\nimport Quickshell\nimport "modules"\nimport "modules/Card.qml"\nShellRoot { Card {} }\n' > "$WORK/cached/main.qml"
if output="$("$CHECK" "$WORK/cached" 2>&1)"; then
    printf 'FAIL: main.qml that only loads through qs: compiled\n' >&2; exit 1
fi
grep -q 'caused by @main.qml' <<<"$output" || { printf 'FAIL: unexpected diagnostic:\n%s\n' "$output" >&2; exit 1; }
sed -i '/Card.qml/d' "$WORK/cached/main.qml"
"$CHECK" "$WORK/cached" >/dev/null

# --ensure writes the cache when it is missing, does nothing while it matches,
# and writes it again after a change of generation or of Quickshell/Qt.
export XDG_CACHE_HOME="$WORK/xdg" CORTETSU_PACMAN_LOCK="$WORK/db.lck"
CACHE="$XDG_CACHE_HOME/quickshell/qmlcache"
mkdir -p "$WORK/gen" "$WORK/bin"
cp -a "$WORK/cached" "$WORK/gen/a"; cp -a "$WORK/cached" "$WORK/gen/b"
ln -s gen/a "$WORK/current"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
idle() { [[ "$("$CHECK" --ensure "$WORK/current")" == *"al día"* ]] || fail "$1"; }
warms() { [[ "$("$CHECK" --ensure "$WORK/current")" == *"compile: OK"* ]] || fail "$1"; ls "$CACHE"/*.qmlc >/dev/null; }
warms 'missing cache not written'; idle 'matching cache compiled again'
rm -rf "$XDG_CACHE_HOME"; warms 'deleted ~/.cache not detected'
ln -sfn gen/b "$WORK/current"; warms 'another generation not detected'; idle 'second generation'
cp "$(readlink -f "$(command -v qs)")" "$WORK/bin/qs"
CORTETSU_QS="$WORK/bin/qs" warms 'another Quickshell not detected'
# A package update is over only when pacman drops its lock.
touch "$CORTETSU_PACMAN_LOCK"
( sleep 2; rm -f "$CORTETSU_PACMAN_LOCK" ) &
warms 'lock'; [[ ! -e "$CORTETSU_PACMAN_LOCK" ]] || fail 'compiled during a package update'
# Nor does one whose generation changed while it compiled.
printf '#!/bin/sh\nln -sfn gen/a "%s/current"\nexec qs "$@"\n' "$WORK" > "$WORK/bin/qs-moves"
chmod +x "$WORK/bin/qs-moves"
rm -rf "$XDG_CACHE_HOME"; CORTETSU_QS="$WORK/bin/qs-moves" "$CHECK" --ensure "$WORK/current" >/dev/null
[[ ! -e "$CACHE/cortetsu.stamp" ]] || fail 'stamp of a generation that is no longer the current one'
# A failed compilation leaves no stamp behind.
printf 'import QtQuick\nItem { y: 1; y: 2 }\n' > "$WORK/gen/b/modules/Card.qml"
ln -sfn gen/a "$WORK/current"; warms 'back to a'; ln -sfn gen/b "$WORK/current"
! "$CHECK" --ensure "$WORK/current" 2>/dev/null || fail 'broken generation accepted'
[[ ! -e "$CACHE/cortetsu.stamp" ]] || fail 'stamp kept after a failure'
printf 'QML compile check: PASS\n'
