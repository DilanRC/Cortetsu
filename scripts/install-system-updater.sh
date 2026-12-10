#!/usr/bin/env bash
# Install the root part of Cortetsu's system updater. Run it with sudo:
#
#   sudo scripts/install-system-updater.sh [--no-password] [BINARY]
#   sudo scripts/install-system-updater.sh --uninstall
#
# It copies the helper to a root-owned path (a user-writable helper behind
# polkit would hand root to anything running as the user), the polkit
# action, and with --no-password the rule that lets wheel members in an
# active local session start the upgrade without a password. BINARY
# defaults to dist/native/cortetsu-system-update (scripts/build-native.sh).
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER=/usr/local/libexec/cortetsu/cortetsu-system-update
POLICY=/usr/share/polkit-1/actions/org.cortetsu.system-update.policy
RULE=/etc/polkit-1/rules.d/50-cortetsu-system-update.rules
[[ $EUID -eq 0 ]] || { echo "Ejecútalo con sudo" >&2; exit 1; }
if [[ ${1:-} == --uninstall ]]; then
    rm -f -- "$HELPER" "$POLICY" "$RULE"
    rmdir --ignore-fail-on-non-empty /usr/local/libexec/cortetsu 2>/dev/null || true
    echo "Actualizador nativo desinstalado"; exit 0
fi
no_password=false
if [[ ${1:-} == --no-password ]]; then no_password=true; shift; fi
binary="${1:-$REPO/dist/native/cortetsu-system-update}"
[[ -f $binary && -x $binary ]] || { echo "No existe $binary; ejecuta antes scripts/build-native.sh" >&2; exit 1; }
install -d -o root -g root -m 0755 /usr/local/libexec/cortetsu
install -o root -g root -m 0755 "$binary" "$HELPER"
install -o root -g root -m 0644 "$REPO/config/polkit/org.cortetsu.system-update.policy" "$POLICY"
if $no_password; then
    install -o root -g root -m 0644 "$REPO/config/polkit/50-cortetsu-system-update.rules" "$RULE"
else
    rm -f -- "$RULE"
fi
echo "Instalado: $HELPER"
$no_password && echo "Sin contraseña para miembros de wheel en sesión local activa" || echo "polkit pedirá autorización (auth_admin_keep)"
