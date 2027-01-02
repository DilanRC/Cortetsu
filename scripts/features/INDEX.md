# Registro de comprobaciones

Generado por `scripts/verification/feature-contracts-index.py`; no editar a mano.
CI comprueba que está al día (`--check`, workflow «Cortetsu static validation»).

- **315** se ejecutan en CI en cada push y pull request.
- **65** solo se ejecutan en suites locales o en workflows manuales.
- **5** no tienen ejecución y están archivadas con su estado en
  [`archived-checks.txt`](../verification/archived-checks.txt).

Una comprobación nueva se registra en una suite o, con motivo, en el archivo de
archivadas; si no, `--check` falla. Cómo se ejecuta cada suite:
[docs/TESTING.md](../../docs/TESTING.md).

## En CI

| Comprobación | Dónde se ejecuta |
| --- | --- |
| `eval-bottom-hub-design.py` | CI: Cortetsu static validation |
| `eval-cortetsu-calendar-controls.py` | CI: Cortetsu static validation |
| `eval-cortetsu-config.py` | CI: Cortetsu static validation |
| `eval-cortetsu-dashboard-typography.py` | CI: Cortetsu static validation |
| `eval-cortetsu-dashboard.py` | CI: Cortetsu static validation |
| `eval-cortetsu-evolving-branding.py` | CI: Cortetsu static validation |
| `eval-cortetsu-hardware-tabs.py` | CI: Cortetsu static validation |
| `eval-cortetsu-idle.py` | CI: Cortetsu static validation |
| `eval-cortetsu-input-ownership.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher-host.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher-identity.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher-wallpaper-apply.py` | CI: Cortetsu static validation |
| `eval-cortetsu-launcher.py` | CI: Cortetsu static validation |
| `eval-cortetsu-power.py` | CI: Cortetsu static validation |
| `eval-cortetsu-screen-ownership.py` | CI: Cortetsu static validation |
| `eval-cortetsu-session-actions.py` | CI: Cortetsu static validation |
| `eval-cortetsu-state-boundary.py` | CI: Cortetsu static validation |
| `eval-cortetsu-system-cluster.py` | CI: Cortetsu static validation |
| `eval-cortetsu-tray-menu.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wall-utility-contract.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wallpaper-controls.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wallpaper-palette.py` | CI: Cortetsu static validation |
| `eval-cortetsu-wave4-quick-settings-osd.py` | CI: Cortetsu static validation |
| `eval-display-transaction-lua.py` | CI: Cortetsu static validation |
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
| `cortetsu/tests/test-alarm-service.py` | CI: Cortetsu QML and native installation |
| `test-ascension-motion.js` | CI: Cortetsu static validation; cortetsu test |
| `test-audio-routes-runtime.py` | CI: Cortetsu QML and native installation |
| `test-battery-live-read-runtime.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-battery-policy.node.js` | CI: Cortetsu static validation |
| `test-bench-compare.py` | CI: Cortetsu static validation |
| `test-bench-instrument.py` | CI: Cortetsu static validation |
| `test-bottom-hub-target.py` | CI: Cortetsu static validation |
| `test-bottom-hub-v3.py` | CI: Cortetsu static validation |
| `test-bottom-hub-v4.py` | CI: Cortetsu static validation |
| `test-calendar-controller-state.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-calendar-polish.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-calendar-pomodoro-services.py` | CI: Cortetsu QML and native installation |
| `test-captive-portal.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-carry-over.node.js` | CI: Cortetsu static validation |
| `test-center-proof.py` | CI: Cortetsu static validation |
| `test-center-routes.py` | CI: Cortetsu QML and native installation |
| `test-center-window.py` | CI: Cortetsu QML and native installation |
| `test-config-migration.py` | CI: Cortetsu static validation |
| `test-configure-launcher-wallpaper-actions.py` | CI: Cortetsu static validation |
| `test-connectivity-bluetooth-runtime.py` | CI: Cortetsu QML and native installation |
| `test-connectivity-bluetooth.mjs` | CI: Cortetsu static validation; cortetsu test |
| `test-connectivity-credential-flow.py` | CI: Cortetsu QML and native installation |
| `test-connectivity-password-copy.py` | CI: Cortetsu QML and native installation |
| `test-connectivity-selection-runtime.py` | CI: Cortetsu QML and native installation |
| `test-connectivity-wifi-policy.cjs` | CI: Cortetsu static validation; cortetsu test |
| `test-contentwindow-focusgrab-parity.py` | CI: Cortetsu static validation |
| `test-contentwindow-overview-base.py` | CI: Cortetsu static validation |
| `test-context-durability-runtime.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-context-model.node.js` | CI: Cortetsu static validation; cortetsu test |
| `test-controller-boundaries.py` | CI: Cortetsu static validation |
| `test-cortetsu-alarm-card-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-audio.py` | CI: Cortetsu static validation |
| `test-cortetsu-bar-variants-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-branding.py` | CI: Cortetsu static validation |
| `test-cortetsu-brightness.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-build.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-button-tooltip.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-calendar-controls.py` | CI: Cortetsu static validation |
| `test-cortetsu-calendar-keyboard-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-capture-edit-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-claude-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-cli-json.py` | CI: Cortetsu static validation |
| `test-cortetsu-contexts-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-cross-language-ipc.py` | CI: Cortetsu native end-to-end |
| `test-cortetsu-dashboard-dismiss-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-dashboard-typography.py` | CI: Cortetsu static validation |
| `test-cortetsu-dashboard.py` | CI: Cortetsu static validation |
| `test-cortetsu-desktop-widgets-expansion-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-emoji.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-evolving-branding.py` | CI: Cortetsu static validation |
| `test-cortetsu-file-chooser-e2e.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-file-chooser-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-first-frame-contract.py` | CI: Cortetsu static validation |
| `test-cortetsu-gesture-shortcuts-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-gestures.py` | CI: Cortetsu static validation |
| `test-cortetsu-glass.py` | CI: Cortetsu static validation |
| `test-cortetsu-hardware-home-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-hardware-io-layout.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-hardware-volumes-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-hover-controller.py` | CI: Cortetsu static validation |
| `test-cortetsu-hover-lifetime.py` | CI: Cortetsu static validation |
| `test-cortetsu-hub-controls-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-hub-islands-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-hub-shape-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-hypr-adapters.py` | CI: Cortetsu static validation |
| `test-cortetsu-hypr-stream-check-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-icon-names.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-idle.py` | CI: Cortetsu static validation |
| `test-cortetsu-image-decoding.py` | CI: Cortetsu static validation |
| `test-cortetsu-ink-material.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-input-ownership.py` | CI: Cortetsu static validation |
| `test-cortetsu-kblayout-switch-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-keyboards-devices-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-keyboards-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-launcher-apps-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-launcher-host.py` | CI: Cortetsu static validation |
| `test-cortetsu-launcher-identity.py` | CI: Cortetsu static validation |
| `test-cortetsu-launcher-mode-actions-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-launcher-reuse-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-launcher-variants-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-launcher-wallpaper-apply.py` | CI: Cortetsu static validation |
| `test-cortetsu-launcher.py` | CI: Cortetsu static validation |
| `test-cortetsu-lock-card-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-lock-motion-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-lock-variants-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-lock.py` | CI: Cortetsu static validation |
| `test-cortetsu-masked-layers-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-media-island-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-native-design-system.py` | CI: Cortetsu static validation |
| `test-cortetsu-native-notification-center.py` | CI: Cortetsu static validation |
| `test-cortetsu-native-popups.py` | CI: Cortetsu static validation |
| `test-cortetsu-network-dbus.py` | CI: Cortetsu static validation |
| `test-cortetsu-network-idle.py` | CI: Cortetsu static validation |
| `test-cortetsu-notice-cards-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-notification-actions.py` | CI: Cortetsu static validation |
| `test-cortetsu-notification-variants-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-notifications.py` | CI: Cortetsu static validation |
| `test-cortetsu-osd-focus.sh` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-cortetsu-osd-identity.py` | CI: Cortetsu static validation |
| `test-cortetsu-osd-state.py` | CI: Cortetsu static validation |
| `test-cortetsu-osd-variants-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-osd.py` | CI: Cortetsu static validation |
| `test-cortetsu-panel-edge-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-players.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-policy-model.mjs` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-product-design-foundation.py` | CI: Cortetsu static validation |
| `test-cortetsu-progress-bar.py` | CI: Cortetsu static validation |
| `test-cortetsu-quality.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-quick-settings-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `cortetsu/tests/test-cortetsu-realm.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-cortetsu-recorder-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-recorder.py` | CI: Cortetsu static validation |
| `test-cortetsu-requests-cancel-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-rules-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-scenes-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-scheme.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-screen-prefs.py` | CI: Cortetsu static validation |
| `test-cortetsu-screen-state.py` | CI: Cortetsu static validation |
| `test-cortetsu-screenshare-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-screenshot.py` | CI: Cortetsu static validation |
| `test-cortetsu-service-popouts-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-session-host.py` | CI: Cortetsu static validation |
| `test-cortetsu-session-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-settings-fuzzy.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-cortetsu-settings-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-settings.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-sidebar-clear-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-spectrum-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-state-boundary.py` | CI: Cortetsu static validation |
| `test-cortetsu-static-brand-surfaces.py` | CI: Cortetsu static validation |
| `test-cortetsu-surface-registry.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-cortetsu-switcher-variants-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-system-cluster.py` | CI: Cortetsu static validation |
| `test-cortetsu-telemetry-cost-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-text-scale.py` | CI: Cortetsu static validation |
| `test-cortetsu-theme-catalog.py` | CI: Cortetsu static validation |
| `test-cortetsu-theme-reactive-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-cortetsu-time.py` | CI: Cortetsu static validation |
| `test-cortetsu-toasts.py` | CI: Cortetsu static validation |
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
| `test-cortetsu-worldclock-card-runtime.py` | CI: Cortetsu QML and native installation |
| `test-cortetsu-xdg-paths.py` | CI: Cortetsu static validation |
| `test-crash-notice.py` | CI: Cortetsu QML and native installation |
| `test-dashboard-host.py` | CI: Cortetsu static validation |
| `test-dashboard-wrapper.py` | CI: Cortetsu static validation |
| `test-design-system-migration-status.py` | CI: Cortetsu static validation |
| `test-desktop-import.py` | CI: Cortetsu native owners |
| `test-diagnose-sad-wiring.py` | CI: Cortetsu static validation |
| `test-display-primary.py` | CI: Cortetsu static validation |
| `test-display-vibrance-service.py` | CI: Cortetsu QML and native installation; cortetsu test |
| `cortetsu/tests/test-feature-contracts.sh` | CI: Cortetsu QML and native installation; cortetsu test |
| `cortetsu/tests/test-file-chooser-glob.node.js` | CI: Cortetsu static validation |
| `test-first-party-host-boundaries.py` | CI: Cortetsu static validation |
| `test-first-party-surface-imports.py` | CI: Cortetsu static validation |
| `test-game-summary.py` | CI: Cortetsu QML and native installation |
| `test-gamemode-helper.py` | CI: Cortetsu native owners |
| `test-global-shortcut-receivers.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-gpu-passive.py` | CI: Cortetsu native owners |
| `test-guarded-file-runtime.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-hardware-capabilities.node.js` | CI: Cortetsu static validation |
| `test-hardware-design.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-hardware-probe.py` | CI: Cortetsu native owners |
| `test-hub-button-focus-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `cortetsu/tests/test-hub-layout.node.js` | CI: Cortetsu static validation |
| `test-hypr-actions.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-hypr-event-policy.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-hypr-keybind-conflicts.py` | CI: Cortetsu static validation |
| `test-hypr-late-answer-runtime.py` | CI: Cortetsu QML and native installation |
| `test-hypr-shell-layer-rules.cjs` | CI: Cortetsu static validation; cortetsu test |
| `test-hyprland-group-lock.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-hyprland-self-contained.py` | CI: Cortetsu static validation |
| `test-integrations-disabled.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-keep-awake.py` | CI: Cortetsu static validation |
| `test-kept-copy-runtime.py` | CI: Cortetsu QML and native installation |
| `test-keybinds-equivalence.py` | CI: Cortetsu native owners |
| `test-keybinds-preview.py` | CI: Cortetsu native owners |
| `test-keybinds-scope.py` | CI: Cortetsu native owners |
| `test-keybinds.py` | CI: Cortetsu native owners |
| `test-launcher-focus-runtime-contract.py` | CI: Cortetsu static validation |
| `test-launcher-fonts.py` | CI: Cortetsu static validation |
| `test-launcher-process-scope.py` | CI: Cortetsu static validation |
| `test-launcher-project-plan-runtime.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-library-corpus.node.js` | CI: Cortetsu static validation |
| `test-library-drafts-runtime.py` | CI: Cortetsu QML and native installation |
| `test-lid-monitor-runtime.py` | CI: Cortetsu QML and native installation |
| `test-lid-status-runtime.py` | CI: Cortetsu QML and native installation |
| `test-long-jobs.py` | CI: Cortetsu QML and native installation |
| `test-native-bottom-hub.py` | CI: Cortetsu static validation; build-regressions.sh |
| `scripts/verification/test-native-source.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-nested-gpu-quiet.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-net-traffic.node.js` | CI: Cortetsu static validation |
| `test-network-usage-runtime.py` | CI: Cortetsu QML and native installation |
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
| `test-orbital-quality-runtime.py` | CI: Cortetsu QML and native installation |
| `test-orbital-query-cancel-runtime.py` | CI: Cortetsu QML and native installation |
| `test-orbital-stop-runtime.py` | CI: Cortetsu QML and native installation |
| `test-orbital-workshop-provider.py` | CI: Cortetsu QML and native installation |
| `test-orbital-workshop-runtime.py` | CI: Cortetsu QML and native installation |
| `test-osd-host.py` | CI: Cortetsu static validation |
| `test-osd-hover-contract.py` | CI: Cortetsu static validation |
| `test-overview-design.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-overview-keys.node.js` | CI: Cortetsu static validation; cortetsu test |
| `test-overview-popout-exclusivity.py` | CI: Cortetsu static validation |
| `test-package-independence.py` | CI: Cortetsu static validation |
| `test-panel-popout-exclusivity.py` | CI: Cortetsu static validation |
| `test-patch-debt-audit.py` | CI: Cortetsu static validation |
| `test-performance-baseline.py` | CI: Cortetsu static validation |
| `test-polkit-cancel-faillock.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-popout-close-runtime.py` | CI: Cortetsu QML and native installation |
| `test-power-auto-install-lifecycle.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-project-recents.node.js` | CI: Cortetsu static validation |
| `cortetsu/tests/test-qml-compile-check.sh` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-qml-design-lint.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-qml-icon-image-thread.py` | CI: Cortetsu static validation |
| `test-qml-self-writing-handlers.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-reading-contract.node.js` | CI: Cortetsu static validation |
| `cortetsu/tests/test-regional.node.js` | CI: Cortetsu static validation |
| `test-retained-overlay-wiring.py` | CI: Cortetsu static validation |
| `test-retained-surfaces-host.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-rule-model.node.js` | CI: Cortetsu static validation |
| `cortetsu/tests/test-runtime-contract.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-scene-model.node.js` | CI: Cortetsu static validation |
| `test-scene-recovery-runtime.py` | CI: Cortetsu QML and native installation |
| `test-scheme-catalog.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-sddm-greeter-compositor.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-session-host.py` | CI: Cortetsu static validation; build-regressions.sh |
| `test-settings-bluetooth-devices.mjs` | CI: Cortetsu static validation; cortetsu test |
| `test-settings-display-layout.mjs` | CI: Cortetsu static validation; cortetsu test |
| `test-settings-updates-runtime.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-shell-adopt-scope.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-shell-diagnosis.node.js` | CI: Cortetsu static validation |
| `test-shell-lifecycle.py` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-shell-live-env-runtime.py` | CI: Cortetsu QML and native installation |
| `test-shell-normalizer.py` | CI: Cortetsu static validation |
| `test-shell-reload-result.py` | CI: Cortetsu QML and native installation; cortetsu test |
| `test-shell-state-screens.py` | CI: Cortetsu static validation |
| `test-shortcut-namespace.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-signal-setup.sh` | CI: Cortetsu static validation; cortetsu test |
| `test-stable-interaction-bounds.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-stable-selection.node.js` | CI: Cortetsu static validation |
| `cortetsu/tests/test-startup-inventory.py` | CI: Cortetsu static validation; build-regressions.sh |
| `cortetsu/tests/test-status-pill.sh` | CI: Cortetsu QML and native installation |
| `test-super-e-dolphin.py` | CI: Cortetsu static validation |
| `test-surfaces-over-video-runtime.py` | CI: Cortetsu QML and native installation |
| `test-system-update-alpm.sh` | CI: Cortetsu native owners; cortetsu test |
| `test-user-hooks.py` | CI: Cortetsu QML and native installation |
| `test-v2-migration-unreadable.sh` | CI: Cortetsu static validation |
| `test-wallpaper-color-daemon.py` | CI: Cortetsu QML and native installation |
| `cortetsu/tests/test-wallpaper-lists.node.js` | CI: Cortetsu static validation |
| `test-wallpaper-manager.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-wallpaper-search.node.js` | CI: Cortetsu static validation; cortetsu test |
| `test-wallpaper-service.py` | CI: Cortetsu static validation |
| `cortetsu/tests/test-we-theme-contrast.node.js` | CI: Cortetsu static validation |
| `cortetsu/tests/test-weather-refresh.py` | CI: Cortetsu QML and native installation; build-regressions.sh |
| `test-weather-wallpaper-runtime.py` | CI: Cortetsu QML and native installation |
| `test-wire-sad-shell.py` | CI: Cortetsu native owners |
| `test-zero-caelestia-gate.py` | CI: Cortetsu static validation |

## Solo en suites locales o manuales

| Comprobación | Dónde se ejecuta |
| --- | --- |
| `test-app-keys-nested.py` | nested-regressions.py |
| `cortetsu/tests/test-arch-news.sh` | cortetsu test |
| `test-center-ambient.py` | build-regressions.sh |
| `test-center-google.py` | build-regressions.sh |
| `test-center-helper.py` | build-regressions.sh |
| `test-center-home.py` | build-regressions.sh |
| `test-center-system.py` | build-regressions.sh |
| `test-compositor-cut-nested.py` | nested-regressions.py |
| `cortetsu/tests/test-config-sync.sh` | cortetsu test |
| `test-connectivity-wifi-observation.sh` | cortetsu test |
| `test-connectivity-wifi-runtime.py` | build-regressions.sh |
| `test-cortetsu-clipboard-copy-runtime.py` | build-regressions.sh |
| `test-cortetsu-file-chooser-window-runtime.py` | nested-regressions.py |
| `test-cortetsu-hub-fullscreen-nested.py` | nested-regressions.py |
| `test-cortetsu-idle-runtime.py` | nested-regressions.py |
| `test-cortetsu-keyboard-state-runtime.py` | build-regressions.sh |
| `test-cortetsu-launcher-projects.py` | build-regressions.sh |
| `test-cortetsu-launcher-providers-runtime.py` | build-regressions.sh |
| `test-cortetsu-lock-runtime.py` | nested-regressions.py |
| `test-cortetsu-notification-groups-runtime.py` | build-regressions.sh |
| `test-cortetsu-settings-visual.py` | CI: Settings visual matrix |
| `test-cortetsu-switcher-runtime.py` | nested-regressions.py |
| `test-daily-keys-nested.py` | nested-regressions.py |
| `test-desktop-keyboard-nested.py` | nested-regressions.py |
| `test-display-lid-nested.py` | nested-regressions.py |
| `test-display-mirror-nested.py` | nested-regressions.py |
| `test-display-monitor-batch-nested.py` | nested-regressions.py |
| `test-display-shortcut-nested.py` | nested-regressions.py |
| `test-early-open-nested.py` | nested-regressions.py |
| `test-game-replay-nested.py` | nested-regressions.py |
| `test-gamemode-runtime.py` | nested-regressions.py |
| `cortetsu/tests/test-github.sh` | cortetsu test |
| `test-hub-fold-nested.py` | nested-regressions.py |
| `cortetsu/tests/test-integrations-list.sh` | cortetsu test |
| `test-integrations-simulated.py` | build-regressions.sh |
| `test-keybind-editor-runtime.py` | nested-regressions.py |
| `test-launcher-window-nested.py` | nested-regressions.py |
| `test-lock-keys-nested.py` | nested-regressions.py |
| `test-lock-private-nested.py` | nested-regressions.py |
| `test-long-jobs-nested.py` | nested-regressions.py |
| `test-mixed-scale-nested.py` | nested-regressions.py |
| `test-motion-interrupted-nested.py` | nested-regressions.py |
| `test-orbital-first-frame-nested.py` | nested-regressions.py |
| `test-orbital-library-nested.py` | nested-regressions.py |
| `test-orbital-nested-playback.py` | nested-regressions.py |
| `test-privacy-runtime.py` | build-regressions.sh |
| `test-private-windows-nested.py` | nested-regressions.py |
| `test-project-space-nested.py` | nested-regressions.py |
| `test-qml-geometry-debt.py` | build-regressions.sh |
| `test-recording-hub-nested.py` | nested-regressions.py |
| `test-scenes-nested.py` | nested-regressions.py |
| `test-screen-differences-nested.py` | nested-regressions.py |
| `test-screen-text-nested.py` | nested-regressions.py |
| `test-session-dismiss-nested.py` | nested-regressions.py |
| `scripts/verification/test-staged-assets.py` | build-regressions.sh |
| `test-surface-cycles-nested.py` | nested-regressions.py |
| `test-surface-windows-nested.py` | nested-regressions.py |
| `cortetsu/tests/test-system-updates.sh` | cortetsu test |
| `cortetsu/tests/test-vercel.sh` | cortetsu test |
| `test-waiting-agents-nested.py` | nested-regressions.py |
| `test-waiting-agents.py` | build-regressions.sh |
| `test-wallpaper-dim-runtime.py` | build-regressions.sh |
| `cortetsu/tests/test-wallpaper-first-select.sh` | cortetsu test |
| `test-wallpaper-rotation-runtime.py` | build-regressions.sh |
| `cortetsu/tests/test-weather-wallpaper.node.js` | cortetsu test |

## Archivadas

- **manual**: se ejecuta a mano: necesita argumentos, hardware o una sesión real.
- **pendiente**: falla con el código actual; actualizarla al contrato vigente y registrarla, o borrarla.

| Comprobación | Estado | Motivo |
| --- | --- | --- |
| `eval-ascension-runtime.py` | manual | lee `hyprctl monitors` de una sesión Hyprland real |
| `eval-cortetsu-process-launcher.py` | manual | enumera los scopes de `systemd --user` de la sesión real |
| `eval-cortetsu-shell-ipc.py` | manual | llama por IPC al shell en ejecución (`cortetsu shell ipc`) |
| `test-connectivity-original-nexus.py` | manual | exige `--runtime` con una generación construida |
| `test-connectivity-ui-wayland.py` | manual | exige `--runtime` y un compositor Wayland |
