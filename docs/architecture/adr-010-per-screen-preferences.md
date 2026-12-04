# ADR-010: excepciones por pantalla sobre las preferencias generales

## Estado

**ACCEPTED**, 3 de diciembre de 2026 (Settings 2.0, entrega final).

## Contexto

Hub, widgets y espacios ya tenían valores por monitor, cada uno con su mapa
propio y por nombre de conector. Caelestia ofrece una capa por pantalla
completa (`forScreen`) sin interfaz. Hacía falta una capa general con
herencia que sobreviva a conectar y desconectar, sin una segunda fuente de
verdad para cada ajuste.

## Decisión

1. `preferences.json` guarda `screens: { clave: { label, name, overrides } }`.
   La clave es `modelo + serie` del `ShellScreen` y, si no hay modelo, el
   conector. Un monitor cambiado de puerto conserva sus excepciones.
2. Solo pueden variar las rutas de `ScreenPrefs.SCOPED`, cuyos consumidores
   dibujan por pantalla: `overview.maxColumns`, `overview.cardSize`,
   `overview.previews`, `overview.scope`, `bottomHub.spacing`,
   `bottomHub.anchor`, `bottomHub.offset`, `bottomHub.position`,
   `workspacesShown`, y desde el 4 de diciembre de 2026 `osd.position`
   (`top`/`bottom` del mini OSD), `notifications.popups` (booleano: los
   avisos emergentes se dibujan en cada pantalla; apagarlo en una evita la
   copia duplicada, el aviso sigue en el historial y en las demás) y
   `transparencyEnabled` (lo leen `CortetsuSurface`, `CortetsuInkPanel` y
   `CortetsuIsland` con la pantalla de su ventana, `QsWindow.window.screen`).
   `osd.position` y `notifications.popups` no tienen control general: el
   valor general es `top` y `true`.
3. Los consumidores leen `CortetsuConfig.forScreen(pantalla, ruta)`: la
   excepción si existe, si no `globalValue(ruta)`. El valor general sigue
   siendo la única fuente cuando no hay excepción.
4. Una excepción vacía desaparece; una pantalla sin excepciones se borra.
   Las pantallas desconectadas se conservan hasta que el usuario las olvide.
5. El perfil visual exporta `screens`, `overview` e `iconTheme`; el
   validador nativo conoce las mismas rutas (la prueba
   `test-cortetsu-screen-prefs.py` lo compara). Un perfil anterior sin esas
   claves no las toca.

Los mapas por conector del Hub (`anchors`, `offsets`, `positions`) se
migraron en Hub 2.0: al ver una salida conectada, su entrada pasa a
`screens` como `bottomHub.anchor` / `offset` / `position` y sale del mapa;
una excepción ya existente gana. Las entradas de salidas no vistas se leen
tal cual hasta que aparecen. La API de `CortetsuConfig.bottomHub` y el IPC
siguen recibiendo el conector ([Hub 2.0](../roadmap/hub-2.0/ESPECIFICACION.md)).

## Consecuencias

- Añadir un ajuste por pantalla exige: la ruta en `SCOPED` y en
  `SCREEN_PATHS` (Rust), su caso en `globalValue` y que el consumidor use
  `forScreen`.
- Dos monitores idénticos sin número de serie comparten clave; Hyprland
  suele informarlo, y si no, se distinguen por conector.
- El arnés offscreen no tiene nombre ni modelo de pantalla: la prueba pasa
  una pantalla simulada a la sección.
