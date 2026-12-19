# Cortetsu Display Manager

The display manager lives in **Settings → Sistema → Pantalla**
(views in `cortetsu/modules/settings/display/`, the logic that runs the tools in
`cortetsu/services/Display*.qml`). There is no separate editor surface:
`Super+Shift+O`, the IPC target `display` (`qs ipc call display open`) and the
launcher's "Pantallas" action keep the `displayManager` surface key, and
`modules/display/Wrapper.qml` turns that request into Settings opened on that
page on the same screen.

## Page

| File | Role |
|---|---|
| `DisplayPage.qml` | Composition: arrangement, selected output, brightness and colour, apply, diagnostics, saved arrangements. |
| `DisplayModel.qml` | Live inventory (`cortetsu-display-probe`), the proposal being edited, dry run (`cortetsu-display-plan`). |
| `DisplayTransaction.qml` | Preview 15 s → Conservar / Revertir → Guardar, through `cortetsu-display-transaction` and `cortetsu-display-persist`. |
| `DisplayArrangement.qml` | Outputs drawn to scale; click selects, drag moves with edge snapping, Left/Right change the selection. |
| `DisplayPresetStore.qml` | Named arrangements (`cortetsu-display-presets`); loading one only fills the proposal. |
| `DisplayLayout.js` | Pure helpers (modes, resolutions, rates, rotation, snapping, reflow, quick layouts, duplicates), tested by `scripts/features/test-settings-display-layout.mjs`. |

What the page offers is what the probe reports. Resolutions and refresh rates
are the output's own `available_modes`; VRR appears only where
`vrr_capable` is `true`; HDR, wide gamut and 10-bit stay hidden while the probe
reports them as unknown. Saturation is offered on every output Hyprland has
active; NVIDIA outputs also offer Digital Vibrance through nVibrant.

Previsualizar first runs the dry-run planner and previews only an accepted
proposal. Changing the proposal after Conservar requires a new preview before
Guardar is offered.

## Duplicar una salida

«Modo de proyección» (Settings → Sistema → Pantalla) lista, además de Extender y
Solo portátil/externa, una opción «Duplicar `<origen>` en `<destino>`» por cada
par de salidas encendidas, con origen y destino a la vista. Es un campo más de
la propuesta (`mirror` en la salida destino, con el nombre del origen), así que
se valida con el planificador, se prueba con la cuenta atrás de la vista previa,
se conserva con Conservar, lo revierte el temporizador o Revertir, y Guardar lo
escribe en `hypr-user.lua`. La barra de aplicación dice «Vista previa: duplicar
HDMI-A-1 en eDP-1»; el lienzo marca la salida duplicada («eDP-1 · duplica
HDMI-A-1»). Elegir Extender, Solo portátil o Solo externa, o apagar una de las
dos salidas, quita el duplicado.

- Una salida cubre a otra solo si lo pides: un solapamiento sin `mirror` sigue
  siendo un aviso del planificador; entre origen y destino de un duplicado no hay aviso.
- Rechazado antes de aplicar (nada cambia, no queda diario): origen o destino que
  Hyprland no conoce, una salida que se duplica a sí misma, un origen apagado, una
  salida apagada que duplica, una cadena (el origen ya duplica otra, lo que cubre
  también A en B con B en A).
- Clave de Hyprland 0.57 (Lua): `hl.monitor({ output = destino, mirror = origen })`.
  Hyprland no valida el nombre (`mirror = "NOPE"` o uno mismo responde `ok` y no
  hace nada), por eso la validación es del planificador. Quitarlo exige
  `mirror = ""` explícito: una regla sin la clave conserva el duplicado anterior
  (control en `test-display-mirror-nested.py`); el plan lo emite cuando la
  salida duplica ahora y la propuesta no. Todo va en el mismo `hyprctl eval`.
- `hyprctl monitors` informa `mirrorOf` como el **id** del origen (`none` si no
  duplica) y, mientras duplica, el destino informa la **posición del origen**. La
  sonda traduce el id al nombre (`mirror_of`) y devuelve la posición de la regla
  desde `$XDG_RUNTIME_DIR/cortetsu-display-mirror.json` (la escribe `execute`, la
  borra al dejar de duplicar), de modo que la propuesta siguiente, la reversión y
  «dejar de duplicar» no mueven el destino al origen. La verificación lee el
  espejo por nombre y no compara la posición de un duplicado.
- Una clave `mirror` en el candidato dice lo que se quiere (`""` = dejar de duplicar);
  un candidato **sin** la clave (perfil de color, vista previa parcial) hereda el
  duplicado vivo de esa salida y no lo corta. La página manda siempre la clave
  (`withExplicitMirror` en `DisplayLayout.js`) y toda instantánea del plan
  (`candidate_from_snapshot`, la que restaura al revertir) también.
- Apagar una salida limpia su duplicado (`disabled = true, mirror = ""`; en
  `hypr-user.lua` la regla de una salida apagada no lleva `mirror`). Medido: una
  salida apagada informa `mirrorOf = none`, pero Hyprland conserva el duplicado
  oculto y lo devuelve al reencenderla sin la clave. Por eso «Solo externa» →
  «Extender» no deja espejo residual.
- Guardar (`persist`) con un duplicado vivo lo escribe y sobrevive al `reload`;
  guardar «sin duplicado» quita la clave y el duplicado. Un `hyprctl reload` con
  un duplicado **sin guardar** lo pierde (Hyprland relee las reglas); `workspaces
  sync`, que recarga, vuelve a aplicar el candidato (con su duplicado) antes de
  verificar y, si falla, restaura lo que había en vivo.
- La posición de la regla de un destino sale de `cortetsu-display-mirror.json` y,
  sin él (reinicio de sesión), del `position` de su bloque en `hypr-user.lua`.
  El estado conserva a los duplicados que un plan no nombra y un fallo al
  escribirlo hace fallar (y revertir) la vista previa. En la sonda el orden es
  `lid_overlay` y después `mirror_overlay`, que no toca la salida apagada por la tapa.
- Tapa (`cortetsu-display-transaction lid`): si el destino es el panel interno, la
  tapa lo apaga como siempre y al abrir vuelve duplicando (la regla guardada lleva
  el origen); si el origen ya no existe al despertar, el panel vuelve solo. Si una
  salida duplica el panel, cerrar la tapa **no** lo apaga (`an output duplicates the
  internal panel`): es su única fuente.
- Hotplug: al irse el origen Hyprland suelta el duplicado y el destino queda activo
  y solo; al volver la salida con el mismo nombre el duplicado regresa (la regla
  sobrevive a la salida). Medido en salidas headless; con HDMI real, sin verificar.

## Saturation per output

- **Every output, any GPU** (eDP-1 and DP-1 on AMD, HDMI-A-1 on NVIDIA):
  `cortetsu-display-vibrance` generates the screen shader Hyprland runs on
  every output. The shader receives `wl_output` (the Hyprland monitor id),
  so it holds one strength per output: `-100` greys out, `0` leaves colour
  untouched, `16` is the default (the strength of the hand-written shader
  it replaced), `100` is the maximum. Dull colours move most; saturated ones
  are protected. The profile lives in `~/.local/state/cortetsu/vibrance.json`;
  the shader in `screen-shader.glsl` next to it, which `hypr-user.lua` names
  so a Hyprland reload reads the same thing (no screen shader until the
  `hyprland.start` hook writes it the first time). A change sets a content-hashed copy through
  `hyprctl eval`, because only a new path makes Hyprland recompile, and is
  verified with `getoption`. Hyprland startup, `monitor.added` and
  `monitor.removed` run `apply`, since monitor ids change on hotplug. No
  extra render pass: the screen shader already ran on every output.
- **Why not a colour matrix**: `hyprland-ctm-control-v1` rejects negative
  coefficients, so a CTM can lower saturation but never raise it, and only
  one client may hold it (hyprsunset does). Hyprland's `sdrsaturation` only
  applies in HDR mode.
- **NVIDIA outputs, in addition**: nVibrant writes Digital Vibrance through
  the NVIDIA driver. `cortetsu-nvibrant status` reads sysfs only (never runs
  nvibrant, never wakes the dGPU) and reports `value` (what the profile wants)
  apart from `applied` (what nvibrant echoed in this boot). nvibrant has no
  read-back, so "confirmado" means "echoed in this boot". It cannot reach
  AMD outputs. `nvibrant-bin` comes from the AUR (`yay -S nvibrant-bin`,
  not `pacman`); 1.3.1 bundles the exact `615.78.08` build.

## Safety model

`cortetsu-display-probe` is read-only.

`cortetsu-display-plan` is dry-run only and always reports `"applied": false`.

The preview transaction follows this sequence:

1. validate the whole candidate again;
2. snapshot the currently live layout;
3. write a runtime transaction state under `$XDG_RUNTIME_DIR`;
4. apply only the generated `hyprctl keyword monitor ...` commands;
5. verify output presence, scale and position;
6. start a detached watchdog;
7. automatically restore the snapshot after 15 seconds unless `Keep` is pressed;
8. restore immediately when `Revert` is pressed or when application/verification fails.

The watchdog runs in its own process group, independent of QML, so closing Settings or restarting the shell during a preview does not defeat the timeout rollback.

`Conservar` keeps the arrangement for the current Hyprland session. `Guardar` is offered only for the exact proposal that was previewed and kept; `cortetsu-display-persist` then writes it to Cortetsu's managed monitor block with a backup and verification, and never touches the user's own Lua outside that block.

No normal Display Manager action edits EDID data, creates arbitrary modelines, overclocks a GPU, writes color calibration blindly or leaves an unconfirmed monitor layout permanent.

## Files

- `cortetsu/bin/cortetsu-display-probe`, `-plan`, `-transaction`, `-persist`, `-presets` (native owner: `hardware-runtime-rs/src/display.rs`)
- `cortetsu/modules/DisplayController.qml` (shortcut, IPC)
- `cortetsu/modules/display/Wrapper.qml` (redirect to Settings)
- `cortetsu/modules/settings/display/` (the page) and `cortetsu/services/DisplayModel.qml`, `DisplayTransaction.qml`, `DisplayPresetStore.qml`, `DisplayLayout.js`

## Open and verify

It ships with the shell (`scripts/cortetsu install`). Open it with
`Super+Shift+O`, `qs ipc call display open` or Settings → Sistema → Pantalla.

```fish
node scripts/features/test-settings-display-layout.mjs   # arrangement helpers
python3 scripts/features/test-cortetsu-settings-runtime.py  # includes the "display" scenario
python3 scripts/integration/ws2_run.py LOG -- python3 scripts/features/test-display-mirror-nested.py  # Duplicar, nested
~/.local/bin/cortetsu-display-probe | jq
~/.local/bin/cortetsu-display-transaction status | jq
```

The runtime harness drives the page against display tool doubles with a real
preview deadline: dry run, preview with countdown, Conservar, Guardar and
Revertir.
