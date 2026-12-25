# Tus scripts en los eventos del escritorio

Cortetsu puede ejecutar scripts tuyos cuando algo cambia. Viene apagado: se enciende
en **Ajustes → Automatización → Tus scripts**, que también enseña cuáles hay y por
qué se rechaza alguno.

## Usarlo

Al encenderlo se crean estas carpetas en `~/.config/cortetsu/hooks/`. Cada script
recibe `CORTETSU_EVENT` y las variables de su evento:

| Carpeta | Cuándo | Variables |
| --- | --- | --- |
| `context.d` | Cambia el contexto activo | `CORTETSU_CONTEXT`: `normal`, `gaming`, `battery` o el tuyo |
| `theme.d` | Cambian el tema, la paleta o el modo | `CORTETSU_THEME`, `CORTETSU_SCHEME`, `CORTETSU_MODE` (`light` o `dark`), `CORTETSU_PRIMARY` (color) |
| `monitors.d` | Se conecta o se quita un monitor | `CORTETSU_MONITORS`: nombres separados por comas |
| `job.d` | Termina una orden larga de fish | `CORTETSU_NAME`, `CORTETSU_SECONDS`, `CORTETSU_CODE`, `CORTETSU_FOLDER` |
| `update.d` | Termina la actualización del sistema de Ajustes | `CORTETSU_RESULT`: `done`, `failed` o `cancelled` |

Por ejemplo, `~/.config/cortetsu/hooks/monitors.d/10-sonido`:

```bash
#!/bin/sh
case "$CORTETSU_MONITORS" in
    *HDMI*) wpctl set-default "$(cat ~/.config/salida-hdmi)" ;;
esac
```

Hazlo ejecutable con `chmod u+x`. Quitarle ese permiso lo apaga sin borrarlo.
`cortetsu-hook run monitors monitors=eDP-1` lo prueba a mano.

## Qué garantiza

- **Orden.** Los de una carpeta van por nombre, uno tras otro. Si un evento se repite
  mientras sus scripts corren, espera su turno y no se pierde. Si hay varios esperando,
  el orden entre ellos no está asegurado.
- **Tiempo.** Cada uno tiene 30 segundos; después se corta con todo lo que haya
  lanzado. El escritorio no espera a ninguno. Para algo más largo, lanza otro
  programa con `setsid -f` o `systemd-run --user` y termina.
- **Solo lo tuyo.** Es código con tus permisos. No se ejecuta un archivo que sea de
  otro usuario o que otros puedan escribir, ni nada dentro de una carpeta así. Un
  enlace cuenta como el archivo al que apunta y la carpeta donde está.
- **No viaja.** `cortetsu config export` no lleva los scripts ni el interruptor, así que
  un paquete recibido no puede encenderlos.
- **Nada residente.** Entre eventos no queda ningún proceso, y apagado no se llama a
  `cortetsu-hook`.

Un script que falla, se corta o se rechaza se dice en un aviso con su última línea.
Todo lo que escriben queda en `~/.local/state/cortetsu/hooks/salida.log`, que empieza
de cero al pasar de 256 KiB.

## Límites

- Lo que ya había al arrancar el escritorio no es un cambio: no ejecuta nada.
- Un cambio y su vuelta en menos de 1,5 segundos no se notan.
- `job.d` solo funciona con «Avisar al terminar una orden larga» encendido, y con el
  mínimo de segundos que tenga. Recibe el nombre del programa, no sus argumentos.

Código: `desktop-runtime-rs/src/hooks.rs` y `modules/HookEvents.qml`. Prueba:
`scripts/features/test-user-hooks.py`.
