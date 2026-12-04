#!/usr/bin/env bash
# Is there a newer Arch Linux snapshot whose quickshell was built for its Qt?
#
#     scripts/verification/arch-qt-abi-probe.sh [YYYY/MM/DD]
#
# Runs as root in an archlinux container (workflow "Arch Qt snapshot probe").
# Installs quickshell and Qt from the Arch Linux Archive snapshot of the given
# day (default: yesterday, UTC, the newest complete one), starts an empty
# offscreen shell and looks for Quickshell's own ABI warning ("built against
# Qt X but the system has updated to Qt Y"). It reports and never fails the
# build: a compatible snapshot is a ::notice:: to move ARCH_SNAPSHOT in
# calendar-pomodoro-ci.yml, an incompatible one a ::warning:: to keep it.
# Exit 2 only when the probe itself cannot run. Procedure: docs/TESTING.md.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
pinned="$(sed -n 's/^ *ARCH_SNAPSHOT: *//p' "$ROOT/.github/workflows/calendar-pomodoro-ci.yml")"
candidate="${1:-$(date -u -d yesterday +%Y/%m/%d)}"
[[ "$candidate" =~ ^[0-9]{4}/[0-9]{2}/[0-9]{2}$ ]] || { echo "bad date: $candidate" >&2; exit 2; }
summary="${GITHUB_STEP_SUMMARY:-/dev/stdout}"

printf 'Server=https://archive.archlinux.org/repos/%s/$repo/os/$arch\n' "$candidate" > /etc/pacman.d/mirrorlist
pacman -Syyuu --noconfirm --needed quickshell qt6-declarative >/dev/null || { echo "pacman failed for $candidate" >&2; exit 2; }
versions="$(pacman -Q qt6-base qt6-declarative quickshell)"
echo "$versions"

shell="$(mktemp -d)"
printf 'import Quickshell\nShellRoot {}\n' > "$shell/shell.qml"
export QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR="$shell"
log="$(timeout 15 qs -p "$shell" 2>&1 || true)"
grep -q "Configuration Loaded" <<<"$log" || { echo "$log"; echo "quickshell did not load an empty shell" >&2; exit 2; }
abi="$(grep -o 'Quickshell was built against Qt [^ ]* but the system has updated to Qt [^ ]*' <<<"$log" || true)"

{
    echo "## Arch Qt snapshot probe"
    echo
    echo "Pinned \`ARCH_SNAPSHOT\`: \`$pinned\`. Candidate snapshot: \`$candidate\`."
    echo
    echo '```'
    echo "$versions"
    echo '```'
    echo
} >> "$summary"
if [[ -n "$abi" ]]; then
    echo "::warning::$candidate is still incompatible ($abi). Keep ARCH_SNAPSHOT=$pinned."
    echo "Incompatible: $abi. Keep \`ARCH_SNAPSHOT: $pinned\`." >> "$summary"
elif [[ "$candidate" > "$pinned" ]]; then
    echo "::notice::$candidate is compatible. Move ARCH_SNAPSHOT from $pinned to $candidate and let CI confirm it (docs/TESTING.md)."
    echo "Compatible. Move \`ARCH_SNAPSHOT\` to \`$candidate\` in calendar-pomodoro-ci.yml and let the QML job confirm it." >> "$summary"
else
    echo "::notice::$candidate is compatible and not newer than the pinned $pinned."
    echo "Compatible, not newer than the pin." >> "$summary"
fi
