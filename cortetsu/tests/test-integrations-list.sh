#!/usr/bin/env bash
# Every integration has one home: a section of the Integrations Center
# (modules/center/CenterNav.js), or Orbital for Wallhaven. An INT-* that the
# code reads but no section claims could be turned on and never off.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
nav="$root/modules/center/CenterNav.js"

claimed="$(sed -nE 's/^ *\{ id: .*ids: \[([^]]*)\].*/\1/p' "$nav" | grep -oE 'INT-[A-Z]+-[0-9]{2}' | sort)"
[ -z "$(uniq -d <<<"$claimed")" ] || { echo "FAIL: two sections claim $(uniq -d <<<"$claimed")"; exit 1; }
used="$(grep -rhoE 'INT-[A-Z]+-[0-9]{2}' --include=*.qml "$root/modules" "$root/services" | sort -u)"
missing="$(comm -13 <(printf '%s\nINT-PERS-01\n' "$claimed" | sort) <(printf '%s\n' "$used"))"
[ -z "$missing" ] || { echo "FAIL: no section of the Center has $missing"; exit 1; }
if grep -rqF "INT-PERS-01" "$root/modules/settings" "$root/modules/center"; then
    echo "FAIL: Wallhaven is only switched in Orbital"; exit 1
fi
echo "PASS: every integration has one section, and Wallhaven is in Orbital"
