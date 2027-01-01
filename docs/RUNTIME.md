# Runtime versionado de Cortetsu

Cortetsu nunca escribe `/etc/xdg/quickshell/caelestia`. El constructor compone el runtime solo desde `cortetsu/` (módulos, componentes, servicios, utilidades, tema, datos y assets), ejecuta gates en staging y sólo entonces promueve una generación. `docs/PROVENANCE.md` registra la procedencia y licencia de los archivos derivados de terceros.

```text
~/.local/share/cortetsu/builds/<build-id>
~/.config/quickshell/cortetsu/current
~/.config/quickshell/cortetsu/previous
~/.config/quickshell/cortetsu/legacy-previous   # sólo snapshot pre-v2, si existe
```

Variables canónicas:

```text
CORTETSU_DATA_ROOT
CORTETSU_RUNTIME_ROOT
```

No existen fallbacks activos a variables CaeRice.

El flujo construye desde el repositorio en `.staging-*`, genera `BUILD.json`, convierte la salida en una ruta inmutable y conmuta `current` mediante symlink temporal + `mv -T`.

## Generaciones

`current` y `previous` sólo son válidos cuando contienen `BUILD_ID`, `BUILD.json`, `provenance.json`, `composition.json`, `wall-utility.json` y los módulos esenciales (`is_managed_generation` en `scripts/cortetsu`), y cuando el manifiesto sellado coincide con los archivos. El rollback rechaza cualquier destino que no lo cumpla y no mueve ningún puntero. `scripts/verification/release-inventory.py` dice qué generación está instalada, de qué commit sale y con qué Qt, Hyprland, kernel y pantallas corre.

Durante la migración única a v2, un runtime pretransaccional puede conservarse en `legacy-previous`. Es un snapshot archivado para diagnóstico y nunca participa en rollback automático.

## Rollback

```bash
cortetsu rollback
hyprctl reload && cortetsu shell restart   # adopta la generación recuperada
```

`cortetsu-rollback` hace lo mismo. El rollback retira además el [servicio de señales](#servicio-de-señales).

El rollback comparte el lock del constructor y conmuta enlaces atómicamente. El instalador coloca únicamente helpers `cortetsu-*`, la CLI, el wrapper de Caelestia, configuración Hyprland, bridge de temas y unidades systemd de usuario.

### Tus ajustes al ir y volver

Una generación anterior escribe solo las claves que conoce. Para que lo nuevo no se pierda si
guarda, esta deja una copia de `preferences.json` y de `contexts.json` en
`$XDG_STATE_HOME/cortetsu/compat/` (carpeta `700`, sin nada del portapapeles), con la
generación y la revisión de Git que la escribieron, su número y una huella que distingue tu
usuario y tu equipo sin nombrarlos. Se renueva en cada guardado y cuenta cuando se puede
volver a leer. Las copias de 7.1 no llevan huella y se usan igual.

Al volver, en el primer arranque:

| Situación | Resultado |
| --- | --- |
| La versión antigua no conocía la clave | Vuelve la de la copia |
| La conocía y la cambió o la vació | Se queda lo que hizo |
| Borró un contexto propio, o los ajustes de una pantalla | Sigue borrado |
| La copia está dañada, o una clave no es del tipo que toca | Arranca con lo que dice tu archivo. La dañada se aparta |
| La copia es de otro usuario o de otro equipo | Se aparta y Ajustes pregunta si completar con ella |
| El contexto sigue activo | Recupera lo que cambió, su escena y su salida de audio |
| Cerró el contexto sin devolver un ajuste que no conocía, como el modo privado | Se queda como estaba, con aviso, y Ajustes → Contextos pregunta si devolverlo |

`scenes.json`, `rules.json` y la caducidad del portapapeles no los toca una versión que no los
conoce. Si la copia no se puede guardar, tus preferencias sí lo están: Ajustes dice
«Preferencias guardadas · copia pendiente», y Mantenimiento → Perfiles y recuperación la
reintenta. Una copia apartada queda en la misma carpeta, como
`preferences.apartada-1a2b3c4d.json` o `contexts.apartada-….json`; una nueva no pisa las de antes. Hay un límite: si la copia se quedó atrás y justo entonces vuelves
de versión, al regresar recibes la última que se guardó. Si falta espacio al volver, lo recuperado vale en la sesión, Ajustes dice que no se
guardó y la copia sigue ahí. Borrar la carpeta solo quita esta recuperación. Lo comprueba
`scripts/verification/rehearse-rollback.py`, con 7.1, 7.0 y su base.

## Ciclo de vida y recuperación

`cortetsu-shell.service` (unidad de usuario) es el único dueño del proceso `qs`. No lances `qs -d` ni uses `pkill -x qs`: un shell fuera de la unidad no se recupera y deja helpers sin dueño.

```bash
cortetsu shell reload                         # recarga QML en el mismo proceso
cortetsu shell restart                        # proceso nuevo, cgroup limpio
```

`reload`, `restart` y `disable` se niegan con la pantalla bloqueada: el bloqueo lo dibuja el shell y, sin él, Hyprland deja la sesión cerrada en una pantalla negra sin campo de contraseña. `systemctl --user restart cortetsu-shell` no lo comprueba. `LockedHint` de logind no sirve para saberlo; `cortetsu shell ipc lock isLocked`, sí. Si el shell cae bloqueado, `cortetsu shell ipc lock lock` repone el campo. Si el shell no responde en 3 s, `restart` y `disable` siguen adelante.

El `shell.qml` de una generación solo carga `main.qml`, el shell, por una URL `file:`. Así Qt guarda el QML compilado en `~/.cache/quickshell/qmlcache` y lo reutiliza; por las URL `qs:` de Quickshell lo compilaba entero en cada arranque. La caché se valida por el contenido de cada archivo y la versión de Qt, y se guarda por ruta (`…/cortetsu/current`), así que sirve de una generación a otra.

El shell solo lee esa caché (`QML_DISK_CACHE=aot,qmlc-read` en `shell.qml`). La escribe `cortetsu-qml-cache`, fuera del arranque:

| Cuándo | Quién la escribe |
| --- | --- |
| `cortetsu install` y `cortetsu rollback` | la propia orden, con `--warm`, antes de terminar |
| Arranque del shell con la caché borrada o de otra generación | `cortetsu-qml-cache.service`, con `--ensure` y prioridad mínima |
| Actualización de Qt o Quickshell | `cortetsu-qml-cache.path` lanza el mismo servicio, que espera a que pacman suelte su candado |

`--ensure` compara `qmlcache/cortetsu.stamp` (generación, Qt y Quickshell) y termina si coincide. La caché se puede borrar sin riesgo: solo el arranque siguiente compila. `journalctl --user -u cortetsu-qml-cache` dice cuándo se rehízo.

Las superficies cerradas (Ajustes, Hardware, Orbital, portapapeles, teclados, atajos, Claude, el editor de widgets y los paneles del Hub) se cargan por URL al abrirlas, y `modules/WarmUp.qml` las compila de una en una, sin crear nada, a los 2,5 s de arrancar. Una superficie nueva que se cargue así se añade a esa lista: `test-dashboard-wrapper.py` falla si falta.

Qt no comprueba el cuerpo de esos archivos: uno dañado tira `qs` con SIGSEGV. Por eso la unidad la borra tras una caída por señal (`ExecStopPost`) y el reinicio automático arranca limpio. Si `main.qml` no carga por esa vía, el journal muestra `CORTETSU_SHELL_UNCACHED` y el shell arranca por `qs:`. Si tampoco carga, muestra `CORTETSU_SHELL_EMPTY` y `cortetsu shell reload` reinicia la unidad.

La unidad arranca Quickshell con `QS_DISABLE_CRASH_HANDLER=1` y `Restart=on-failure`. El gestor de fallos de Quickshell reinicia con `execve` dentro del mismo PID, así que los helpers de la imagen anterior (`nmcli monitor`, el inhibidor de suspensión) seguían vivos sin dueño y el fork del volcado quedaba zombi. Sin él, un fallo termina la unidad, systemd mata el cgroup entero y la relanza en un segundo. La evidencia queda en `coredumpctl list qs` y `journalctl --user -u cortetsu-shell`.

Si cae Hyprland, systemd relanza el shell antes de que exista el compositor nuevo. `ExecStartPre` espera, como mucho 50 intentos cada 0,2 s, a que responda la `HYPRLAND_INSTANCE_SIGNATURE` del entorno de usuario. Sin esa espera, `qs` se quedaba con la firma muerta: se veía bien, pero no cambiaba de espacio y el journal repetía `ConnectionRefusedError`. Si aun así ocurre, `cortetsu shell restart` lo arregla.

Comprobación tras un fallo: `systemctl --user status cortetsu-shell` debe mostrar un único `qs` y sus helpers bajo el cgroup de la unidad, y `ps -eo stat,ppid,comm | awk '$1 ~ /Z/'` no debe listar hijos de `qs`. `scripts/features/test-shell-lifecycle.py` fija el contrato de la unidad.

## Saludo de SDDM en el portátil híbrido

Síntoma: tras arrancar queda una tty sin pantalla de inicio de sesión y hay que ejecutar `systemctl restart sddm`. En el journal, `sddm` registra `Greeter stopped` un segundo después de `Greeter session started successfully`.

Causa: Weston (el compositor del saludo) elige la tarjeta DRM por su cuenta. Si en ese instante no puede tomar la AMD (`Could not take device: Device or resource busy`), usa la NVIDIA, cuyo único conector es el HDMI externo. Sin monitor conectado no hay salida que activar, Weston termina y SDDM no vuelve a lanzar el saludo.

`config/sddm/cortetsu-greeter-compositor` lanza Weston con `--drm-device` apuntando a la tarjeta que tiene el conector eDP (los números `cardN` cambian entre arranques) y lo reintenta hasta seis veces si muere en menos de cinco segundos. Es configuración del sistema y `cortetsu install` no la toca:

```bash
sudo scripts/install-sddm-greeter.sh            # instala y cambia CompositorCommand en /etc/sddm.conf
sudo scripts/install-sddm-greeter.sh --remove   # lo deshace
```

Queda una copia en `/etc/sddm.conf.cortetsu-backup`. Cada reintento se registra en `journalctl -b -u sddm` con el prefijo `cortetsu-greeter-compositor`.

## Migración v2

`scripts/migrate-cortetsu-v2.sh` es idempotente. Antes de retirar nombres instalados antiguos crea un backup timestamped en `~/.local/share/cortetsu/migrations/`, migra Calendar/Pomodoro al namespace XDG de Cortetsu, migra el secreto de Calendar sin imprimirlo y conserva el opt-in del servicio de energía.

## Procesos legacy

`cortetsu legacy-processes scan` audita launchers y procesos visibles de los daemons legacy. `migrate` respalda y reemplaza referencias de Pomodoro y wallpaper-color cuando los helpers Cortetsu existen. La implementación usa el contrato `scheme.json` que consume el runtime actual; la frontera con el generador upstream queda documentada en el helper. Esta operación no envía señales, no usa `pkill` y no mata grupos de procesos.

## Capas de una generación de sistema

```text
# Shell
~/.local/share/cortetsu/builds/<build-id>
~/.config/quickshell/cortetsu/current
~/.config/quickshell/cortetsu/previous

# Dotfiles
~/.local/share/cortetsu/dotfiles/builds/<build-id>
~/.local/share/cortetsu/dotfiles/current
~/.local/share/cortetsu/dotfiles/previous

# Helpers
~/.local/share/cortetsu/helpers/builds/<build-id>/HELPERS.json
~/.local/share/cortetsu/helpers/current
~/.local/share/cortetsu/helpers/previous

# Sistema completo
~/.local/share/cortetsu/system/builds/<build-id>/SYSTEM.json
~/.local/share/cortetsu/system/current
~/.local/share/cortetsu/system/previous
```

`SYSTEM.json` schema 2 fija las rutas y los hashes de shell, dotfiles y helpers. `cortetsu verify` comprueba archivos, manifiestos, enlaces activos y launchers; `cortetsu-rescue verify` funciona también sin QML, Go ni checkout. `/etc/xdg/quickshell/caelestia` es referencia de solo lectura.

## Instalar y adoptar

`cortetsu install` compila el bundle Rust/Go, construye shell y dotfiles y promueve una generación schema 2 bajo journal recuperable. Conserva un checkpoint de la instalación anterior, incluso si utilizaba schema 1. No reinicia ni recarga el shell ni reinicia `cortetsu-power-auto`: así las aplicaciones abiertas conservan sus superficies Wayland y su bandeja y la instalación no reaplica reglas energéticas a la sesión. Para adoptar la generación del shell sin cerrar Quickshell, usa `cortetsu shell reload`; para adoptar la de power-auto, reinícialo explícitamente con `systemctl --user restart cortetsu-power-auto.service`. En una migración con opt-in previo, la unidad nueva queda habilitada pero no se inicia y la unidad antigua se deshabilita sin detener un proceso activo. Para cambiar explícitamente al daemon nuevo: `systemctl --user stop caerice-power-auto.service && systemctl --user start cortetsu-power-auto.service`. Las operaciones que detienen, reinician o deshabilitan el shell requieren una orden explícita.

## Servicio de señales

La parte privilegiada de `cortetsu kill` y de las acciones de Procesos ([qué hace y para quién](HARDWARE_CENTER.md#señales-a-procesos-ajenos)). Vive fuera de las generaciones, en tres archivos de root:

```text
/usr/local/libexec/cortetsu/cortetsu-signal-helper
/etc/systemd/system/cortetsu-signal.socket
/etc/systemd/system/cortetsu-signal.service
```

```bash
cortetsu signal-helper install   # lo que hace cortetsu install al terminar
cortetsu signal-helper status
cortetsu signal-helper remove    # desinstalación: no deja nada con privilegios
```

`cortetsu install` usa `sudo -n`; si sudo pide contraseña, toma la de la variable `CORTETSU_SUDO_PASS`, que pasa por una tubería y no llega a argumentos, registros ni compiladores. Sin ninguna de las dos, la instalación termina igual, con un aviso, y las señales solo alcanzan tus procesos.

Todo rollback lo retira, también si la generación recuperada lo admite: `cortetsu rollback`, `cortetsu system rollback`, `cortetsu-platform system rollback` y `cortetsu-rescue rollback`. Volver a tenerlo es `cortetsu signal-helper install`, o la ruta que imprime el rollback si la CLI recuperada es anterior a esa orden. Si el rollback se hizo pero el servicio no se pudo retirar, el código de salida es 3 y el error dice cómo quitarlo. Una instalación con otro `HOME` u otra carpeta de datos (pruebas, realms) no toca el sistema.

## Recolección de generaciones (`cortetsu gc`)

`cortetsu generations --json` prints the promoted and rollback layers for a
script. `-j`/`--json` also works with `status`, `dotfiles status`,
`shell status`, `version`, `config backups` and `doctor`; an action refuses it
instead of running.

Cortetsu stores immutable generations in four coordinated layers:

- `~/.local/share/cortetsu/builds`: shell runtimes;
- `~/.local/share/cortetsu/dotfiles/builds`: dotfiles generations;
- `~/.local/share/cortetsu/helpers/builds`: native executable bundles;
- `~/.local/share/cortetsu/system/builds`: promotion metadata linking all components.

`current` is the active generation. `previous` is the rollback generation. A
system generation is retained together with the shell, dotfiles and helper generations
named by its `SYSTEM.json`; deleting any of those references would make the
rollback contract invalid.

Collection is always a separate, explicit operation. `cortetsu install`
never deletes generations: after promoting, it only prints what a collection
would remove at that moment.

```bash
cortetsu gc                      # read-only plan (default); prints PLAN_ID
cortetsu gc --keep 8             # same, with a larger retention window
cortetsu gc --apply --keep 5 --plan-id <PLAN_ID>             # delete that plan
cortetsu gc --apply --keep 5 --plan-id <PLAN_ID> --archive   # archive first
```

Every generation listed by the plan carries its retention reason:
`current` and `previous` (always kept), `additional` (the newest `--keep`
system generations beyond those two), `referenced` (shell, dotfiles and helper
components of a retained system generation) and `pinned`. Each deletion
candidate is listed by name with its size, plus `TOTAL_RECLAIM`.

`--apply` takes every generation lock without waiting (`install.lock`,
`build.lock`, `system/system.lock`, `helpers/helpers.lock`, `gc.lock`) and refuses if an install,
build, promotion or rollback is running. Under those locks it recomputes the
plan; if its `PLAN_ID` differs from the approved one (a new promotion, a pin,
a moved link, a different `--keep`) nothing is deleted and the plan must be
reviewed again. Drift between layers, broken or outside links, invalid
metadata and unsafe paths abort before any deletion.

`gc-backups/<stamp>/` holds metadata only (plan, links, `BUILD.json`,
`MANIFEST.json`, `SYSTEM.json` of the kept generations). It is **not** a copy
of deleted generations. With `--archive`, a verified `tar.gz` of each deleted
generation is written to `gc-backups/<stamp>/archives/<layer>/` first; the
run aborts before writing anything if free space is below the allocated size
being collected plus 16 MiB, and aborts before deleting if an archive does not
list every file of its generation.

Recovering an archived generation is a manual, separate step; Cortetsu never
restores history on its own:

```bash
tar -tzf ~/.local/share/cortetsu/gc-backups/<stamp>/archives/shell/<name>.tar.gz   # inspect
tar -xzf .../archives/shell/<name>.tar.gz -C ~/.local/share/cortetsu/builds/
tar -xzf .../archives/dotfiles/<name>.tar.gz -C ~/.local/share/cortetsu/dotfiles/builds/
tar -xzf .../archives/helpers/<name>.tar.gz -C ~/.local/share/cortetsu/helpers/builds/
tar -xzf .../archives/system/<name>.tar.gz -C ~/.local/share/cortetsu/system/builds/
cortetsu gc   # the restored generations must appear without INVALID entries
```

Pointing `current` or `previous` at a restored generation is a deliberate
rollback decision; restore the system generation together with the shell,
dotfiles and helpers generations its `SYSTEM.json` names. `cortetsu system gc` and
`cortetsu dotfiles gc` no longer delete anything, because a single layer cannot
see the references held by the others.

Manual pins are one generation name per file:

```text
~/.local/share/cortetsu/pins/shell.txt
~/.local/share/cortetsu/pins/dotfiles.txt
~/.local/share/cortetsu/pins/helpers.txt
~/.local/share/cortetsu/pins/system.txt
```

Blank lines and `#` comments are ignored. A pin must name an existing
generation. Rollback remains available with `cortetsu rollback`.
