#!/usr/bin/env bash
# Compile shell.qml and every component it reaches in the real Quickshell
# engine, without instantiating anything. qmllint and qmltestrunner miss
# engine-only errors such as "Property value set multiple times", and they
# cannot load Quickshell's plugins; this check catches both. PanelWindow needs
# a Wayland backend, so the engine runs against a private headless weston.
#
# --warm compiles the generation in place instead of a copy, so that what Qt
# compiles stays in the user's QML disk cache and the first start after an
# installation finds it. Qt keys that cache by path: pass the path the shell is
# started with (.../cortetsu/current), not the generation it points to.
#
# --ensure warms only when that cache is missing or belongs to another
# generation, Qt or Quickshell. cortetsu-shell reads the cache but does not
# write it (QML_DISK_CACHE in shell.qml), so cortetsu-qml-cache.service runs
# this at every shell start and after every Qt update. The native bundle ships
# this script as cortetsu-qml-cache.
set -euo pipefail

usage() { printf 'usage: check-qml-compile.sh [--warm|--ensure] <runtime-root>\n' >&2; exit 2; }
WARM=false ENSURE=false
case "${1:-}" in
    --warm) WARM=true; shift ;;
    --ensure) WARM=true ENSURE=true; shift ;;
esac
[[ $# -eq 1 && -f "$1/shell.qml" ]] || usage
if [[ -d "$1/platform-rs" ]]; then
    printf 'ERROR: se recibió el árbol de fuentes Cortetsu; primero genera el runtime con build-runtime.sh --stage\n' >&2
    exit 2
fi
SOURCE="$(cd "$1" && pwd -L)"
if "$WARM" && [[ ! -f "$SOURCE/main.qml" ]]; then
    printf 'QML cache: %s no carga por file:, no hay nada que calentar\n' "$SOURCE"
    exit 0
fi
QS="${CORTETSU_QS:-qs}"
TIMEOUT="${CORTETSU_QML_COMPILE_TIMEOUT:-60}"
command -v "$QS" >/dev/null || { printf 'ERROR: falta quickshell (%s)\n' "$QS" >&2; exit 1; }
command -v weston >/dev/null || { printf 'ERROR: falta weston para compilar QML\n' >&2; exit 1; }

# The stamp lives inside the cache, so it goes away with it. Qt validates every
# file by itself: a wrong stamp costs time, never a wrong shell.
stamp="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/qmlcache/cortetsu.stamp"
cache_key() {
    readlink -f "$SOURCE"
    # shellcheck disable=SC2046 # library paths have no spaces
    stat -Lc '%n %Y %s' "$(command -v "$QS")" $(ldd "$(command -v "$QS")" 2>/dev/null | awk '$1 ~ /^libQt6(Qml|Quick|Core)\.so/ { print $3 }')
}
key=""
if "$WARM"; then
    if "$ENSURE"; then
        # An update replaces Qt library by library; wait for the whole set.
        for (( i = 0; i < 600; i++ )); do [[ -e "${CORTETSU_PACMAN_LOCK:-/var/lib/pacman/db.lck}" ]] || break; sleep 1; done
    fi
    key="$(cache_key)"
    if "$ENSURE" && [[ -f "$stamp" && "$(<"$stamp")" == "$key" ]]; then
        printf 'QML cache: al día (%s)\n' "$SOURCE"
        exit 0
    fi
    rm -f -- "$stamp"
fi

# A short runtime dir keeps Quickshell's IPC socket under the sun_path limit.
WORK="$(mktemp -d /tmp/cortetsu-qmlc.XXXXXX)"
pid=""
compositor=""
cleanup() {
    local p
    for p in $pid $compositor; do kill "$p" 2>/dev/null || true; wait "$p" 2>/dev/null || true; done
    rm -rf "$WORK"
}
trap cleanup EXIT

# The shim must sit in the config root so `qs.*` imports resolve there.
if "$WARM"; then
    mkdir "$WORK/root"
    TREE="$SOURCE"
    CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
else
    cp -a "$SOURCE" "$WORK/root"
    chmod -R u+w "$WORK/root"
    TREE="$WORK/root"
    CACHE_HOME="$WORK/cache"
fi
mkdir -m 700 "$WORK/run"

# shell.qml is not a valid type name, so expose it under one. Static
# references make Quickshell scan and compile the whole tree while loading
# the shim; no Component is ever created, so no service or process starts.
# Files loaded by `source:` string or Qt.resolvedUrl, from any file of the
# tree, are referenced here as well: nothing imports them.
# A composed generation keeps the shell in main.qml and loads it through a
# file: URL (cortetsu-platform compose-loader); check both routes, since the
# qs: one is its fallback.
shell="$TREE/shell.qml"
cached='[]'
if [[ -f "$TREE/main.qml" ]]; then
    shell="$TREE/main.qml"
    cached='["main.qml"'
fi
target=""
if ! "$WARM"; then
    cp "$shell" "$WORK/root/CortetsuCompileTarget.qml"
    target="property Component target: Component { CortetsuCompileTarget {} }"
fi
dynamic_files() {
    local file path
    (cd "$TREE" && { grep -rEo --include='*.qml' --exclude='__*' '(source: *|Qt\.resolvedUrl\()"[^":]+\.qml"' . || true; }) \
        | while IFS=: read -r file path; do
            path="${path%\"}"; path="${path##*\"}"
            realpath -ms --relative-base="$TREE" "$TREE/${file%/*}/$path"
        done | sort -u
}
imports="" references="" n=0
while IFS= read -r path; do
    [[ -f "$TREE/$path" ]] || { printf 'ERROR: el shell carga un archivo ausente: %s\n' "$path" >&2; exit 1; }
    n=$((n + 1))
    directory="."; [[ "$path" != */* ]] || directory="${path%/*}"
    type="${path##*/}"; type="${type%.qml}"
    if ! "$WARM"; then
        imports+="import \"$directory\" as Dynamic$n"$'\n'
        references+="    property Component dynamic$n: Component { Dynamic$n.$type {} }"$'\n'
    fi
    [[ "$cached" == '[]' ]] || cached+=", \"$path\""
done < <(dynamic_files)
[[ "$cached" == '[]' ]] || cached+=']'
cat > "$WORK/root/__cortetsu_compile_check.qml" <<QML
import QtQuick
import Quickshell
$imports
ShellRoot {
    $target
$references    Component.onCompleted: {
        for (const path of $cached) {
            const component = Qt.createComponent("file://$TREE/" + path, Component.PreferSynchronous);
            if (component.status !== Component.Ready) {
                console.error("Failed to load configuration");
                for (const line of component.errorString().trim().split("\n"))
                    console.error("caused by @" + line.replace("file://$TREE/", "").replace(/:(\d+)/, "[\$1]"));
                return;
            }
        }
        console.info("CORTETSU_COMPILE_OK");
    }
}
QML

env -i HOME="$HOME" PATH="$PATH" XDG_RUNTIME_DIR="$WORK/run" \
    weston --backend=headless --socket=cortetsu-qmlc >/dev/null 2>&1 &
compositor=$!
for (( i = 0; i < 100; i++ )); do [[ -S "$WORK/run/cortetsu-qmlc" ]] && break; sleep 0.05; done
[[ -S "$WORK/run/cortetsu-qmlc" ]] || { printf 'ERROR: weston headless no arrancó\n' >&2; exit 1; }

# Quickshell ignores Qt.quit(), so wait for the verdict in its log and stop
# only the process started here.
# Qt caches what it compiles from file: URLs. The path of a copy is unique, so
# its cache goes away with it.
env -i HOME="$HOME" PATH="$PATH" XDG_RUNTIME_DIR="$WORK/run" XDG_CACHE_HOME="$CACHE_HOME" \
    WAYLAND_DISPLAY=cortetsu-qmlc QT_QPA_PLATFORM=wayland "$QS" --no-color -p "$WORK/root/__cortetsu_compile_check.qml" >/dev/null 2>&1 &
pid=$!

verdict=""
log=""
for (( i = 0; i < TIMEOUT * 4; i++ )); do
    log="$(find "$WORK/run/quickshell" -name log.log -print -quit 2>/dev/null || true)"
    if [[ -n "$log" ]]; then
        if grep -aq CORTETSU_COMPILE_OK "$log"; then verdict=ok; break; fi
        if grep -aq 'Failed to load configuration' "$log"; then verdict=fail; break; fi
    fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.25
done

case "$verdict" in
    ok)
        # An installation or a rollback may have moved `current` meanwhile: with
        # no stamp the next --ensure compiles again.
        if "$WARM" && [[ "$(cache_key)" == "$key" ]]; then printf '%s\n' "$key" > "$stamp.$$" && mv -f -- "$stamp.$$" "$stamp"; fi
        printf 'QML compile: OK (%s)\n' "$SOURCE"
        ;;
    fail)
        sleep 0.5 # let the logger flush the whole "caused by" chain
        printf 'ERROR: QML compile failed for %s\n' "$SOURCE" >&2
        # The log mixes binary framing with text; keep the error chain only.
        grep -aoE 'caused by @[^ ]+: [[:print:]]+' "$log" \
            | sed -E 's/[^[:print:]].*$//' | tail -8 >&2
        exit 1
        ;;
    *)
        printf 'ERROR: QML compile check gave no verdict within %ss\n' "$TIMEOUT" >&2
        exit 1
        ;;
esac
