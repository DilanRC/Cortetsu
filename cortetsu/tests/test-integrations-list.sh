#!/usr/bin/env bash
# The read-only «Integraciones» list in Ajustes is kept by hand. Each linked row
# opens a page by id and reveals its switch by title; a typo or a renamed switch
# would land nowhere without any error, so both are pinned here.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
list="$root/modules/settings/sections/IntegrationsList.qml"
sections="$root/modules/settings/sections"
controller="$root/modules/settings/SettingsController.qml"
expected=15  # INT-* listed; update with integraciones.md. Wallhaven's switch is in Orbital

rows=$(grep -cE '^\s*\{id: "INT-[A-Z]+-[0-9]{2}"' "$list")
[ "$rows" -eq "$expected" ] || { echo "FAIL: $rows rows, expected $expected"; exit 1; }
if grep -rqF "INT-PERS-01" "$root/modules/settings"; then echo "FAIL: Wallhaven is only switched in Orbital"; exit 1; fi
while IFS=$'\t' read -r page title; do
    grep -qF "{ id: \"$page\"" "$controller" || { echo "FAIL: no Ajustes page «$page»"; exit 1; }
    grep -rqF "title: qsTr(\"$title\")" --include=*.qml --exclude=IntegrationsList.qml "$sections" \
        || { echo "FAIL: no switch titled «$title»"; exit 1; }
done < <(sed -nE 's/.*page: "([^"]+)", setting: qsTr\("([^"]+)"\).*/\1\t\2/p' "$list")
echo "PASS: every Integraciones row names an existing page and switch"
