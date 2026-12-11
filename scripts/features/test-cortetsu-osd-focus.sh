#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
registry="$root/cortetsu/modules/SurfaceRegistry.js"
window="$root/cortetsu/modules/drawers/ContentWindow.qml"
wrapper="$root/cortetsu/modules/osd/Wrapper.qml"
osd="$root/cortetsu/modules/osd"
grep -Fq '{ name: "osd", kind: "transient", exclusive: false, ownsKeyboard: true' "$registry"
grep -Fq 'enabled: focusGrab.active || panels.popouts.hasCurrent || (root.screenState?.osd ?? false)' "$window"
grep -Fq 'if (screenState?.osd || panels.popouts.isDetached' "$window"
grep -Fq 'return WlrKeyboardFocus.Exclusive;' "$window"
grep -Fq 'root.screenState.osd = false;' "$window"
grep -Fq 'root.showMini("volume")' "$wrapper"
grep -Fq 'root.showMini("brightness")' "$wrapper"
grep -Fq 'if (!screenState || screenState.osd' "$wrapper"
# Every variant of the mini OSD, and what they share, takes no pointer or keys.
for mini in "$osd/MiniReading.qml" "$osd/MiniGlyph.qml" "$osd/MiniSlider.qml" "$osd/MiniFloating.qml" "$osd/MiniMinimal.qml"; do
    # `! grep` would not stop the script under set -e: bash exempts it.
    if grep -Eq 'Keys\.|forceActiveFocus|activeFocusOnTab|MouseArea|TapHandler' "$mini"; then
        printf 'FAIL: %s takes pointer or keys\n' "${mini##*/}" >&2
        exit 1
    fi
done
printf '%s\n' 'PASS: the explicit OSD takes keyboard focus and Escape closes it'
