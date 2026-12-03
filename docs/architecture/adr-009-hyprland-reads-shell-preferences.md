# ADR-009: Hyprland lee el aspecto de las ventanas de `preferences.json`

## Estado

**ACCEPTED**, 3 de diciembre de 2026 (Settings 2.0).

## Contexto

Ajustes no controlaba cómo dibuja Hyprland las ventanas: separación, borde,
esquinas, opacidad, desenfoque, sombra y animaciones vivían en
`variables.lua`, sellado en la generación. Nebula lo resuelve con
`hl.config` en vivo desde la shell, que se pierde al recargar la config y
deja dos dueños para el mismo valor.

## Decisión

1. `preferences.json` (dueño: `CortetsuConfig`) guarda solo lo que el
   usuario cambió, en `windows`, más `motionScale` y `reducedMotion`.
2. `hyprland.lua` lee ese archivo antes de cargar sus módulos y escribe las
   claves conocidas sobre la tabla de `variables.lua`, con los mismos límites
   que `cortetsu/modules/WindowStyle.js`. Un archivo ilegible deja los valores
   de Cortetsu y avisa.
3. `services/HyprWindowStyle.qml` pide `hyprctl reload config-only` cuando
   una escritura que cambió esos valores llega al disco, o cuando llegan ya
   escritos (importación de perfil). Al arrancar no recarga: Hyprland ya leyó
   el mismo archivo.
4. `motionScale` multiplica los tokens `motion*Ms` de `CortetsuDesign` y la
   velocidad de cada `hl.animation`. «Reducir movimiento» apaga también las
   animaciones de Hyprland.

## Consecuencias

- Un solo dueño y un solo archivo; recargar Hyprland, promover o hacer
  rollback de una generación conserva la elección.
- Los límites existen dos veces (JS y Lua). `test-cortetsu-window-style.py`
  ejecuta el `hyprland.lua` real y falla si divergen o si los valores por
  defecto dejan de coincidir con `variables.lua`.
- El perfil visual nativo exporta e importa `windows` y `motionScale` y solo
  valida su forma; el saneado por rango ocurre en la shell y en Lua.
- `hyprctl reload config-only` vuelve a ejecutar todo el Lua (atajos
  incluidos). Es el mismo camino que ya usa `cortetsu-scheme set`.
