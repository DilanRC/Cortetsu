# Registro de comprobaciones

Generado por `scripts/verification/feature-contracts-index.py`; no editar a mano.
CI comprueba que está al día (`--check`, workflow «Cortetsu static validation»).

- **205** se ejecutan en CI en cada push y pull request.
- **12** solo se ejecutan en suites locales o en workflows manuales.
- **47** no tienen ejecución y están archivadas con su estado en
  [`archived-checks.txt`](../verification/archived-checks.txt).

Una comprobación nueva se registra en una suite o, con motivo, en el archivo de
archivadas; si no, `--check` falla. Cómo se ejecuta cada suite:
[docs/TESTING.md](../../docs/TESTING.md).

## En CI

| Comprobación | Dónde se ejecuta |
| --- | --- |
| `eval-cortetsu-calendar-controls.py` | CI: Cortetsu static validation |
| `eval-cortetsu-config.py` | CI: Cortetsu static validation |
| `eval-cortetsu-dashboard-typography.py` | CI: Cortetsu static validation |
| `eval-cortetsu-dashboard.py` | CI: Cortetsu static validation |
| `eval-cortetsu-evolving-branding.py` | CI: Cortetsu static validation |
| `eval-cortetsu-idle.py` | CI: Cortetsu static validation |
| `eval-cortetsu-input-ownership.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher-host.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher-identity.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher-wallpaper-apply.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher.py` | CI: Cortetsu static validation |
| `eval-cortetsu-screen-ownership.py` | CI: Cortetsu static validation |
| `eval-cortetsu-session-actions.py` | CI: Cortetsu static validation |
| `eval-cortetsu-state-boundary.py` | CI: Cortetsu static validation |
| `eval-cortetsu-system-cluster.py` | CI: Cortetsu static validation |
| `eval-cortetsu-tray-menu.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wall-utility-contract.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wallpaper-controls.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wallpaper-palette.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wave4-quick-settings-osd.py` | CI: Cortetsu static validation |
| `eval-first-party-host-boundaries.py` | CI: Cortetsu static validation |
| `eval-first-party-surface-imports.py` | CI: Cortetsu static validation |
| `eval-hypr-keybind-conflicts.py` | CI: Cortetsu static validation |
| `eval-keybind-editor.py` | CI: Cortetsu static validation |
| `eval-launcher-focus-runtime-contract.py` | CI: Cortetsu static validation |
| `eval-notification-dismiss-popup.py` | CI: Cortetsu static validation |
| `eval-osd-hover-contract.py` | CI: Cortetsu static validation |
| `eval-overview-popout-exclusivity.py` | CI: Cortetsu static validation |
| `eval-overview-spatial-bounds.py` | CI: Cortetsu static validation |
| `eval-panel-popout-exclusivity.py` | CI: Cortetsu static validation |
| `eval-shell-application-safety.py` | CI: Cortetsu static validation |
| `eval-super-e-dolphin.py` | CI: Cortetsu static validation |
| `eval-wallpaper-orbital.py` | CI: Cortetsu static validation |
| `scripts/verification/test-active-policy.py` | CI: Cortetsu native end-to-end |
| `test-ascension-motion.js` | CI: Cortetsu static validation; cortetsu test |
| `cortetsu/tests/test-battery-policy.node.js` | CI: Cortetsu static validation |
| `test-bottom-hub-target.py` | CI: Cortetsu static validation |
| `test-calendar-controller-state.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-calendar-polish.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-calendar-pomodoro-services.py` | CI: Cortetsu QML and native installation |
| `test-config-migration.py` | CI: Cortetsu static validation |
| `test-configure-launcher-wallpaper-actions.py` | CI: Cortetsu static validation |
| `test-connectivity-bluetooth-runtime.py` | CI: Cortetsu QML and native installation |
| `test-connectivity-bluetooth.mjs` | CI: Cortetsu static validation; cortetsu test |
| `test-connectivity-credential-flow.py` | CI: Cortetsu QML and native installation |
| `test-connectivity-wifi-policy.cjs` | CI: Cortetsu static validation; cortetsu test |
| `test-contentwindow-overview-base.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-context-model.node.js` | CI: Cortetsu static validation; cortetsu test |
| `test-controller-boundaries.py` | CI: Cortetsu static validation |
| `test-cortetsu-audio.py` | CI: Cortetsu static validation |
| `test-cortetsu-branding.py` | CI: Cortetsu static validation |
| `test-cortetsu-build.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-button-tooltip.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-calendar-controls.py` | CI: Cortetsu static validation |
| `test-cortetsu-calendar-keyboard-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-contexts-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-cross-language-ipc.py` | CI: Cortetsu native end-to-end |
| `test-cortetsu-dashboard-dismiss-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-dashboard-typography.py` | CI: Cortetsu static validation |
| `test-cortetsu-dashboard.py` | CI: Cortetsu static validation |
| `test-cortetsu-desktop-widgets-expansion-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-emoji.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-evolving-branding.py` | CI: Cortetsu static validation |
| `test-cortetsu-hardware-home-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-hover-controller.py` | CI: Cortetsu static validation |
| `test-cortetsu-hover-lifetime.py` | CI: Cortetsu static validation |
| `test-cortetsu-hub-controls-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-hub-islands-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-idle.py` | CI: Cortetsu static validation |
| `test-cortetsu-ink-material.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-input-ownership.py` | CI: Cortetsu static validation |
| `test-cortetsu-keyboards-devices-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-keyboards-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-launcher-apps-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-launcher-host.py` | CI: Cortetsu static validation |
| `test-cortetsu-launcher-identity.py` | CI: Cortetsu static validation |
| `test-cortetsu-launcher-mode-actions-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-launcher-wallpaper-apply.py` | CI: Cortetsu static validation |
| `test-cortetsu-launcher.py` | CI: Cortetsu static validation |
| `test-cortetsu-lock-card-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-lock.py` | CI: Cortetsu static validation |
| `test-cortetsu-native-popups.py` | CI: Cortetsu static validation |
| `test-cortetsu-network-dbus.py` | CI: Cortetsu static validation |
| `test-cortetsu-network-idle.py` | CI: Cortetsu static validation |
| `test-cortetsu-notice-cards-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-notification-actions.py` | CI: Cortetsu static validation |
| `test-cortetsu-notifications.py` | CI: Cortetsu static validation |
| `test-cortetsu-osd-focus.sh` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-cortetsu-osd-identity.py` | CI: Cortetsu static validation |
| `test-cortetsu-osd-state.py` | CI: Cortetsu static validation |
| `test-cortetsu-players.py` | CI: Cortetsu static validation |
| `test-cortetsu-policy-model.mjs` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-product-design-foundation.py` | CI: Cortetsu static validation |
| `test-cortetsu-quality.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-quick-settings-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `cortetsu/tests/test-cortetsu-realm.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-cortetsu-scheme.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-screen-prefs.py` | CI: Cortetsu static validation |
| `test-cortetsu-screenshare-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-service-popouts-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-session-host.py` | CI: Cortetsu static validation |
| `test-cortetsu-session-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-settings-fuzzy.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-cortetsu-settings-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-settings.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-sidebar-clear-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-spectrum-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-state-boundary.py` | CI: Cortetsu static validation |
| `test-cortetsu-surface-registry.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-system-cluster.py` | CI: Cortetsu static validation |
| `test-cortetsu-text-scale.py` | CI: Cortetsu static validation |
| `test-cortetsu-theme-reactive-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-tray-menu.py` | CI: Cortetsu static validation |
| `test-cortetsu-v2-bridge-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-v2-bridge.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-wall-utility-contract.py` | CI: Cortetsu static validation |
| `test-cortetsu-wallpaper-catalog-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-wallpaper-controls.py` | CI: Cortetsu static validation |
| `test-cortetsu-wallpaper-orbital-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-wallpaper-palette.py` | CI: Cortetsu static validation |
| `test-cortetsu-wave0-foundations.py` | CI: Cortetsu static validation |
| `test-cortetsu-wave4-quick-settings-osd.py` | CI: Cortetsu static validation |
| `test-cortetsu-window-style.py` | CI: Cortetsu static validation |
| `test-cortetsu-xdg-paths.py` | CI: Cortetsu static validation |
| `test-dashboard-wrapper.py` | CI: Cortetsu static validation |
| `test-diagnose-sad-wiring.py` | CI: Cortetsu static validation |
| `test-display-primary.py` | CI: Cortetsu static validation |
| `test-display-vibrance-service.py` | CI: Cortetsu QML and native installation; cortetsu test |
| `cortetsu/tests/test-feature-contracts.sh` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-first-party-host-boundaries.py` | CI: Cortetsu static validation |
| `test-first-party-surface-imports.py` | CI: Cortetsu static validation |
| `test-gamemode-helper.py` | CI: Cortetsu native owners |
| `test-global-shortcut-receivers.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-gpu-passive.py` | CI: Cortetsu native owners |
| `test-hardware-design.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-hardware-probe.py` | CI: Cortetsu native owners |
| `test-hub-button-focus-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-hypr-actions.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-hypr-event-policy.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-hypr-keybind-conflicts.py` | CI: Cortetsu static validation |
| `test-hypr-shell-layer-rules.cjs` | CI: Cortetsu static validation; cortetsu test |
| `test-hyprland-group-lock.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-hyprland-self-contained.py` | CI: Cortetsu static validation |
| `test-keep-awake.py` | CI: Cortetsu static validation |
| `test-keybinds-equivalence.py` | CI: Cortetsu native owners |
| `test-keybinds-preview.py` | CI: Cortetsu native owners |
| `test-keybinds-scope.py` | CI: Cortetsu native owners |
| `test-keybinds.py` | CI: Cortetsu native owners |
| `test-launcher-focus-runtime-contract.py` | CI: Cortetsu static validation |
| `test-launcher-fonts.py` | CI: Cortetsu static validation |
| `test-launcher-process-scope.py` | CI: Cortetsu static validation |
| `test-native-bottom-hub.py` | CI: Cortetsu static validation; build-regressions.sh |
| `scripts/verification/test-native-source.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-nested-gpu-quiet.py` | CI: Cortetsu QML and native installation |
| `test-notification-backend-boundary.py` | CI: Cortetsu static validation |
| `test-notification-dismiss-popup.py` | CI: Cortetsu static validation |
| `test-notification-history-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-notification-input-region-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-notification-input-region.py` | CI: Cortetsu static validation |
| `test-notification-owner.py` | CI: Cortetsu static validation |
| `test-notification-reconcile.mjs` | CI: Cortetsu static validation; build-regressions.sh |
| `test-notification-wrapper.py` | CI: Cortetsu static validation |
| `test-nvibrant.py` | CI: Cortetsu native owners |
| `test-orbital-playback-colours-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-orbital-workshop-provider.py` | CI: Cortetsu QML and native installation |
| `test-orbital-workshop-runtime.py` | CI: Cortetsu QML and native installation |
| `test-osd-hover-contract.py` | CI: Cortetsu static validation |
| `test-overview-design.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-overview-keys.node.js` | CI: Cortetsu static validation; cortetsu test |
| `test-overview-popout-exclusivity.py` | CI: Cortetsu static validation |
| `test-package-independence.py` | CI: Cortetsu static validation |
| `test-panel-popout-exclusivity.py` | CI: Cortetsu static validation |
| `test-patch-debt-audit.py` | CI: Cortetsu static validation |
| `test-performance-baseline.py` | CI: Cortetsu static validation |
| `test-polkit-cancel-faillock.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-power-auto-install-lifecycle.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-qml-compile-check.sh` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-qml-design-lint.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-qml-icon-image-thread.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-regional.node.js` | CI: Cortetsu static validation |
| `test-retained-surfaces-host.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-runtime-contract.py` | CI: Cortetsu static validation |
| `test-scheme-catalog.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-sddm-greeter-compositor.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-session-host.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-settings-bluetooth-devices.mjs` | CI: Cortetsu static validation; cortetsu test |
| `test-settings-display-layout.mjs` | CI: Cortetsu static validation; cortetsu test |
| `test-shell-adopt-scope.py` | CI: Cortetsu QML and native installation |
| `test-shell-lifecycle.py` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-shell-normalizer.py` | CI: Cortetsu static validation |
| `test-shell-reload-result.py` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-shell-state-screens.py` | CI: Cortetsu static validation |
| `test-shortcut-namespace.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-startup-inventory.py` | CI: Cortetsu static validation; build-regressions.sh |
| `cortetsu/tests/test-status-pill.sh` | CI: Cortetsu QML and native installation |
| `test-super-e-dolphin.py` | CI: Cortetsu static validation |
| `test-utilities-content.py` | CI: Cortetsu static validation |
| `test-v2-migration-unreadable.sh` | CI: Cortetsu static validation |
| `test-wallpaper-color-daemon.py` | CI: Cortetsu QML and native installation |
| `test-wallpaper-manager.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-wallpaper-search.node.js` | CI: Cortetsu static validation; cortetsu test |
| `test-wallpaper-service.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-weather-refresh.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-wire-sad-shell.py` | CI: Cortetsu native owners |
| `test-zero-caelestia-gate.py` | CI: Cortetsu static validation |

## Solo en suites locales o manuales

| Comprobación | Dónde se ejecuta |
| --- | --- |
| `test-connectivity-wifi-observation.sh` | cortetsu test |
| `test-connectivity-wifi-runtime.py` | build-regressions.sh |
| `test-cortetsu-hub-fullscreen-nested.py` | nested-regressions.py |
| `test-cortetsu-idle-runtime.py` | nested-regressions.py |
| `test-cortetsu-keyboard-state-runtime.py` | build-regressions.sh |
| `test-cortetsu-lock-runtime.py` | nested-regressions.py |
| `test-cortetsu-settings-visual.py` | CI: Settings visual matrix |
| `test-gamemode-runtime.py` | nested-regressions.py |
| `test-keybind-editor-runtime.py` | nested-regressions.py |
| `test-orbital-nested-playback.py` | nested-regressions.py |
| `scripts/verification/test-staged-assets.py` | build-regressions.sh |
| `cortetsu/tests/test-wallpaper-first-select.sh` | cortetsu test |

## Archivadas

- **manual**: se ejecuta a mano: necesita argumentos, hardware o una sesión real.
- **pendiente**: falla con el código actual; actualizarla al contrato vigente y registrarla, o borrarla.

| Comprobación | Estado | Motivo |
| --- | --- | --- |
| `eval-ascension-runtime.py` | manual | lee `hyprctl monitors` de una sesión Hyprland real |
| `eval-bottom-hub-design.py` | pendiente | FAIL: centro adaptativo, centro geometrico, foco al presionar |
| `eval-cortetsu-hardware-tabs.py` | pendiente | assert content.count("{ label:") == 10 |
| `eval-cortetsu-lock.py` | pendiente | assert "Qt.alpha(CortetsuDesign.colorSumi" in surface |
| `eval-cortetsu-native-design-system.py` | pendiente | assert all("CortetsuDesign" in p.read_text(encoding="utf-8") for p in owned if p.name != "StyledWindow.qml") |
| `eval-cortetsu-native-notification-center.py` | pendiente | assert sections == 2 |
| `eval-cortetsu-native-popups.py` | pendiente | assert all(token in tray for token in ("activeFocusOnTab", "Qt.Key_Right", "Qt.Key_Left", "Qt.Key_Escape", "focused: activeFocus", "outlined: activ… |
| `eval-cortetsu-osd-identity.py` | pendiente | assert "implicitWidth: 520" in content |
| `eval-cortetsu-osd.py` | pendiente | assert 'icon: CortetsuAudio.muted ? "volume_off" : "volume_up"' in content |
| `eval-cortetsu-power.py` | pendiente | AssertionError: ['OSD uses shared capability'] |
| `eval-cortetsu-process-launcher.py` | manual | enumera los scopes de `systemd --user` de la sesión real |
| `eval-cortetsu-product-design-foundation.py` | pendiente | assert "var motionPanelMs = 240" in design |
| `eval-cortetsu-progress-bar.py` | pendiente | assert "visible: root.value >= 0 \|\| root.visibleWhenUnavailable" in component |
| `eval-cortetsu-recorder.py` | pendiente | FAIL: sound records output and microphone, pid reuse guard, controlled lock contention |
| `eval-cortetsu-screenshot.py` | pendiente | FAIL: screenshot eval missing picker uses the owned capture helper, helper validates geometry, helper executes grim with argv, helper executes clip… |
| `eval-cortetsu-shell-ipc.py` | manual | llama por IPC al shell en ejecución (`cortetsu shell ipc`) |
| `eval-cortetsu-static-brand-surfaces.py` | pendiente | AssertionError: ['OSD is stable Ascended', 'OSD keeps brand color private', 'Dashboard uses renderer', 'Dashboard is stable Ascended', 'Dashboard k… |
| `eval-cortetsu-toasts.py` | pendiente | AssertionError: Toast eval failures: ['toast sits above the bar', 'toast can remain visible while BottomHub is hidden'] |
| `eval-cortetsu-wave0-foundations.py` | pendiente | FAIL: Wave 0 eval missing hub button exposes focus, battery profile supports keyboard, notification center has reusable empty states |
| `eval-display-transaction-lua.py` | pendiente | FAIL: Lua eval translation, safe monitor API, disable path, rollback uses executor |
| `eval-retained-surfaces-host.py` | pendiente | FAIL: drawer wrappers tolerate transient null state |
| `eval-scheme-catalog.py` | pendiente | assert "def write_hypr_scheme" in helper |
| `eval-stable-interaction-bounds.py` | pendiente | FAIL: battery profiles expose shared hover press |
| `test-bottom-hub-v3.py` | pendiente | FAIL: unbalanced } in cortetsu/modules/BottomHub.qml:1221 |
| `test-bottom-hub-v4.py` | pendiente | FAIL: falta tray separado de sistema y adaptable al segmento oculto: anchors.right: statusSegment.visible ? statusSegment.left : parent.right |
| `test-connectivity-original-nexus.py` | manual | exige `--runtime` con una generación construida |
| `test-connectivity-password-copy.py` | pendiente | intermitente en el job Arch: Quickshell escribe a veces un WARN del portal FileChooser y la prueba exige un log sin WARN. Hacerla estable y registrarla en qml-runtime-checks.txt |
| `test-connectivity-ui-wayland.py` | manual | exige `--runtime` y un compositor Wayland |
| `test-contentwindow-focusgrab-parity.py` | pendiente | assert "if (panels.popouts.isDetached \|\| panels.popouts.currentName === \"wirelesspassword\")" in focus_grab |
| `test-cortetsu-brightness.py` | pendiente | el fixture agota su plazo (BRIGHTNESS_FAIL deadline) en aislamiento y en el contenedor Arch de CI |
| `test-cortetsu-hypr-adapters.py` | pendiente | AssertionError: cortetsu/modules/settings/sections/BottomHubSection.qml |
| `test-cortetsu-native-design-system.py` | pendiente | AssertionError: CortetsuIcon.qml must source font sizes from CortetsuTypography |
| `test-cortetsu-native-notification-center.py` | pendiente | AssertionError: title: qsTr("Ahora") |
| `test-cortetsu-osd.py` | pendiente | AssertionError: readonly property string markPhase |
| `test-cortetsu-progress-bar.py` | pendiente | AssertionError: progress primitive contract missing: visible: root.value >= 0 \|\| root.visibleWhenUnavailable |
| `test-cortetsu-recorder.py` | pendiente | assert 'RECORDER = "gpu-screen-recorder"' in helper |
| `test-cortetsu-screen-state.py` | pendiente | AssertionError: function openAttachedControlNow(screen, mode, anchorCenter = -1): void { |
| `test-cortetsu-screenshot.py` | pendiente | assert "CortetsuShellState.screenshotActive" in (repo / "cortetsu/modules/osd/Wrapper.qml").read_text(encoding="utf-8") |
| `test-cortetsu-static-brand-surfaces.py` | pendiente | AssertionError: osd |
| `test-cortetsu-time.py` | pendiente | assert "precision: SystemClock.Minutes" in text |
| `test-cortetsu-toasts.py` | pendiente | assert "anchors.bottom: bottomHubView.top" in bottom_hub |
| `test-dashboard-host.py` | pendiente | assert "Time.hourStr" in source and "Weather.temp" in source and "Players.active" in source |
| `test-design-system-migration-status.py` | pendiente | AssertionError: runtime reintroduced inherited design component names: cortetsu/tests/qml/components/tst_StateLayer.qml: StateLayer |
| `test-desktop-import.py` | pendiente | assert "BLOCKED" in blocked.stdout and "private.conf" in blocked.stdout |
| `test-osd-host.py` | pendiente | assert "CortetsuInkLabel" in qsd and "CortetsuBrushStroke" in qsd |
| `test-retained-overlay-wiring.py` | pendiente | AssertionError: osd/Wrapper.qml |
| `test-stable-interaction-bounds.py` | pendiente | assert "scale: 1" in battery |
