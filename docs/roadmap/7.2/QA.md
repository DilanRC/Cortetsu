# Cortetsu 7.2: pruebas

Qué comprueba cada clase de prueba y qué no. Una clase no sustituye a otra.

| Clase | Cómo se ejecuta | Qué no dice |
| --- | --- | --- |
| Estática y modelos | `run-checks.sh scripts/verification/static-checks.txt` | Cómo se ve ni si Hyprland responde así |
| QML sin pantalla | `run-checks.sh scripts/verification/qml-runtime-checks.txt` y los grupos de `qmltestrunner` | Foco entre ventanas, capas y escala |
| Hyprland anidado | `nested-regressions.py` | La gráfica, el teclado y las cuentas del equipo |
| Realm | `cortetsu realm qa` y `bench-realm-shells.py` | Batería, HDMI, suspensión real |
| Equipo | Lista H1 a H10 de [INFORME.md](INFORME.md) | Solo la hace Dilan |

## Pruebas anidadas

Todas necesitan Wayland, Hyprland y Quickshell, y un escritorio vacío en `eDP-1`. Ninguna
usa cuentas ni sale a la red. Las que no encuentran un programa dicen `SKIP`, que no es
un aprobado.

| Prueba | Escala | Programas | Qué es real y qué es doble |
| --- | --- | --- | --- |
| `test-cortetsu-lock-runtime.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-cortetsu-idle-runtime.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-gamemode-runtime.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-keybind-editor-runtime.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-cortetsu-switcher-runtime.py` | 1 | kitty | Hyprland y shell reales; datos sintéticos |
| `test-cortetsu-switcher-runtime.py --variant icons` | 1 | kitty | Hyprland y shell reales; datos sintéticos |
| `test-compositor-cut-nested.py` | 1 | kitty | Hyprland y shell reales; datos sintéticos |
| `test-orbital-nested-playback.py` | 1 | — | motor de Orbital instalado, dos fondos de Steam |
| `test-orbital-library-nested.py` | 1 | — | ayudante de Orbital doble |
| `test-orbital-first-frame-nested.py` | 1 | ffmpeg | motor de Orbital; vídeos sintéticos |
| `test-cortetsu-file-chooser-window-runtime.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-cortetsu-hub-fullscreen-nested.py` | 1 | kitty | Hyprland y shell reales; datos sintéticos |
| `test-launcher-window-nested.py` | 1 | kitty | Hyprland y shell reales; datos sintéticos |
| `test-mixed-scale-nested.py` | la que pida `CORTETSU_TEST_SCALES` | — | Hyprland y shell reales; datos sintéticos |
| `test-display-monitor-batch-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-display-lid-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-display-mirror-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-display-shortcut-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-session-dismiss-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-lock-keys-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-daily-keys-nested.py` | 1 | kitty, clipse, wl-copy | clipse y wl-clipboard |
| `test-app-keys-nested.py` | 1 | — | programas instalados, sin red ni cuentas |
| `test-long-jobs-nested.py` | 1 | kitty | kitty |
| `test-waiting-agents-nested.py` | 1 | kitty | kitty; agentes simulados |
| `test-surface-windows-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-screen-text-nested.py` | la que pida `CORTETSU_TEST_SCALES` | wl-copy | OCR y QR reales |
| `test-motion-interrupted-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-recording-hub-nested.py` | la que pida `CORTETSU_TEST_SCALES` | wl-copy | grabador doble |
| `test-private-windows-nested.py` | 1 | kitty | portal y PipeWire privados |
| `test-project-space-nested.py` | 1 | kitty, tmux | kitty y tmux privados |
| `test-game-replay-nested.py` | 1 | kitty | grabador doble |
| `test-scenes-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-surface-cycles-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-desktop-keyboard-nested.py` | la que pida `CORTETSU_TEST_SCALES` | — | Hyprland y shell reales; datos sintéticos |
| `test-early-open-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-lock-private-nested.py` | 1 | — | red, letra y reproductor simulados |
| `test-screen-differences-nested.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
| `test-hub-fold-nested.py --scales 1,1.5` | 1,1.5 | — | Hyprland y shell reales; datos sintéticos |
| `test-hub-fold-nested.py --scales 1.25,2` | 1.25,2 | — | Hyprland y shell reales; datos sintéticos |
| `bench-osd-lock-latency.py` | 1 | — | Hyprland y shell reales; datos sintéticos |
