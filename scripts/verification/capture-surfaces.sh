#!/usr/bin/env bash
# Captures of every main surface in each theme, at several sizes and scales,
# inside one ephemeral realm. It is the before/after of a design change, not a
# gate: `cortetsu realm qa` decides whether a surface works.
#
#   scripts/verification/capture-surfaces.sh OUT_DIR [REV]
#
# CAPTURE_THEMES, CAPTURE_MODES (WxH@SCALE) and CAPTURE_SURFACES narrow it.
# Each capture also stores the layout audit (<name>.layout.json).
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$(realpath -m "${1:?uso: capture-surfaces.sh DIR [REV]}")"; rev="${2:-.}"
themes="${CAPTURE_THEMES:-$(jq -r 'keys_unsorted | join(" ")' "$root/cortetsu/theme/ThemePalettes.json")}"
modes="${CAPTURE_MODES:-1920x1080@1 1366x768@1 1920x1080@1.5 2560x1440@1}"
surfaces="${CAPTURE_SURFACES:-dashboard calendar launcher hardware settings wallpaperManager sidebar session overview center}"
realm="$root/cortetsu/bin/cortetsu-realm"
name="capture-$$"
mkdir -p "$out"
trap '"$realm" down --name "$name" >/dev/null 2>&1 || true' EXIT

"$realm" up "$rev" --name "$name" >/dev/null
in_realm() { "$realm" exec --name "$name" -- "$@"; }
ipc() { "$realm" ipc --name "$name" "$@"; }
output="$(in_realm hyprctl -j monitors | jq -r '.[0].name')"

for theme in $themes; do
    in_realm /bin/sh -c "mkdir -p ~/.config/cortetsu &&
        printf '{\"schema\":1,\"themeId\":\"$theme\",\"integrationsRevision\":2}\n' > ~/.config/cortetsu/preferences.json &&
        /workspace/dist/native/cortetsu-scheme theme $theme >/dev/null"
    "$realm" relaunch --name "$name" >/dev/null
    for mode in $modes; do
        size="${mode%@*}" scale="${mode#*@}"
        in_realm hyprctl eval "hl.monitor({ output = \"$output\", mode = \"$size@60\", position = \"0x0\", scale = $scale })" >/dev/null
        sleep 1.5
        for surface in $surfaces; do
            shot="$out/$theme-$size-${scale/./_}-$surface"
            ipc drawers toggle "$surface" >/dev/null || { echo "FAIL abrir $surface ($theme $mode)"; continue; }
            sleep 1.1
            "$realm" shot --name "$name" "$shot.png" >/dev/null || echo "FAIL captura $shot"
            ipc cortetsu-shell layoutAudit > "$shot.layout.json" 2>/dev/null || true
            ipc drawers toggle "$surface" >/dev/null || true
            sleep 0.5
        done
    done
done
find "$out" -name '*.png' | wc -l
