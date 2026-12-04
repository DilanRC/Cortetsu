#!/usr/bin/env bash
# Current native runtime UI checks. Historical interpreter tests live in the
# explicitly separate developer-regressions.sh frozen-oracle runner.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
STAGING="${1:?usage: build-regressions.sh STAGED_RUNTIME}"
python3 "$REPO/scripts/verification/test-native-source.py"
python3 "$REPO/cortetsu/tests/test-startup-inventory.py"
python3 "$REPO/scripts/verification/test-staged-assets.py" "$STAGING"
python3 "$REPO/scripts/features/test-cortetsu-ink-material.py"
for suite in hardware hypr surfaces calendar pomodoro policy polkit prompt; do
    QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input "$REPO/cortetsu/tests/qml/$suite"
done
python3 "$REPO/scripts/features/test-native-bottom-hub.py" --runtime "$STAGING/modules/BottomHub.qml"
python3 "$REPO/scripts/features/test-cortetsu-hub-controls-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-notice-cards-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-sidebar-clear-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-quick-settings-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-service-popouts-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-hub-islands-runtime.py"
python3 "$REPO/scripts/features/test-hub-button-focus-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-button-tooltip.py"
python3 "$REPO/scripts/features/test-cortetsu-dashboard-dismiss-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-lock-card-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-session-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-settings-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-theme-reactive-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-launcher-apps-runtime.py"
python3 "$REPO/scripts/features/test-connectivity-wifi-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-launcher-mode-actions-runtime.py"
python3 "$REPO/scripts/features/test-orbital-playback-colours-runtime.py"
dbus-run-session -- python3 "$REPO/scripts/features/test-notification-input-region-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-desktop-widgets-expansion-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-contexts-runtime.py"
python3 "$REPO/scripts/features/test-session-host.py"
# Redesigned surfaces stay at zero design-lint findings (phase 3).
mapfile -t redesigned < <(grep -Ev '^(#|$)' "$REPO/scripts/verification/redesigned-surfaces.txt" | sed "s|^|$REPO/|")
python3 "$REPO/scripts/verification/qml-design-lint.py" --strict "${redesigned[@]}"
python3 "$REPO/scripts/features/test-cortetsu-surface-registry.py"
python3 "$REPO/scripts/features/test-hypr-actions.py"
python3 "$REPO/scripts/features/test-hypr-event-policy.py"
python3 "$REPO/scripts/features/test-qml-design-lint.py"
# The whole shell holds at zero findings too; an exception names its reason inline.
python3 "$REPO/scripts/verification/qml-design-lint.py" --strict
python3 "$REPO/scripts/features/test-cortetsu-quality.py"
python3 "$REPO/scripts/features/test-cortetsu-settings.py"
python3 "$REPO/cortetsu/tests/test-weather-refresh.py"
python3 "$REPO/scripts/features/test-cortetsu-keyboard-state-runtime.py"
python3 "$REPO/scripts/features/test-cortetsu-v2-bridge.py"
python3 "$REPO/scripts/features/test-polkit-cancel-faillock.py"
node "$REPO/scripts/features/test-cortetsu-policy-model.mjs"
node "$REPO/scripts/features/test-notification-reconcile.mjs"
python3 "$REPO/scripts/features/test-cortetsu-v2-bridge-runtime.py"
python3 "$REPO/scripts/features/test-notification-history-runtime.py"
