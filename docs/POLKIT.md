# Agente polkit

Cortetsu es el agente de autenticación polkit de la sesión. Cuando una
aplicación pide privilegios (`pkexec`, montar discos, NetworkManager, systemd),
el shell abre un diálogo propio en la pantalla enfocada.

## Piezas

| Archivo | Papel |
|---|---|
| `cortetsu/modules/PolkitHost.qml` | `PolkitAgent` de Quickshell, ventana de capa y respaldo |
| `cortetsu/modules/polkit/PolkitDialog.qml` | Diálogo de un `AuthFlow`: mensaje, acción, usuario, campo y errores |
| `cortetsu/tests/qml/polkit/tst_PolkitDialog.qml` | Pruebas del diálogo con un `AuthFlow` falso |

## Comportamiento

- La pantalla se fija al empezar la petición; mover el puntero no traslada el diálogo.
- La ventana usa la capa `Overlay` con teclado exclusivo y espacio de nombres `cortetsu-polkit`.
- El diálogo muestra el `actionId` además del mensaje: el mensaje lo redacta la aplicación; el id dice qué se autoriza.
- Intro envía y vacía el campo. Escape o Cancelar cancelan la petición, también mientras el campo está desactivado. Una contraseña vacía no se envía.
- Si se desconecta el monitor de la petición, el diálogo pasa a la pantalla enfocada.
- polkit pide la contraseña alrededor de 1,5 s después de abrir el flujo. Hasta entonces el campo está desactivado; al llegar la petición recibe el foco.
- Tras una contraseña incorrecta, polkit vuelve a preguntar. El diálogo lo indica en bermellón y devuelve el foco al campo. Si PAM envía un mensaje propio (por ejemplo, el bloqueo de faillock), se muestra ese mensaje.
- Con varios usuarios administradores aparece «Cambiar usuario», que recorre las identidades.
- Con la sesión bloqueada, el diálogo queda debajo del Lock hasta desbloquear.

## Respaldo

polkit admite un solo agente por sesión. Si el shell no se registra en 5 s,
porque otro agente ocupa la sesión o el registro falla, arranca
`polkit-gnome-authentication-agent-1` una vez (`cortetsu:polkit-fallback` en el
inventario de arranque; `polkit-gnome` está declarado en `packages/arch.toml`). Si ya hay un agente, polkit-gnome falla al registrarse
y termina con código 1, así que no quedan procesos duplicados.

`execs.lua` ya no arranca polkit-gnome. En una sesión iniciada antes de este
cambio, polkit-gnome conserva el puesto hasta el siguiente inicio de sesión;
reiniciar solo el shell no basta.

## Verificación

- `qmltestrunner -input cortetsu/tests/qml/polkit`: 9 casos, dentro de `build-runtime.sh` y `build-regressions.sh`.
- Prueba real (2026-10-27): con polkit-gnome detenido, el agente se registró desde una unidad `systemd-run --user`. Recibió `org.freedesktop.policykit.exec` de `pkexec`. Al enviar una contraseña incorrecta, polkit devolvió `failed=true` y volvió a preguntar. Al cancelar, `pkexec` salió con 126.
- Con polkit-gnome activo, el registro falla con «An authentication agent already exists for the given subject». Es el caso que activa el respaldo.

Las pruebas con contraseñas incorrectas cuentan para `pam_faillock`. Con la
configuración por defecto (`deny=3`, `unlock_time=600`), tres fallos bloquean
la cuenta 10 minutos, también para `sudo` y para el Lock. No automatices
pruebas con contraseñas incorrectas en la sesión real.

## Actualizador nativo del sistema (Ajustes → Actualizaciones)

`cortetsu-system-update` (crate `cortetsu/system-update-rs`) actualiza los repositorios oficiales desde Ajustes sin abrir una terminal.

El helper trabaja con libalpm directamente (crates `alpm` y `alpm-utils`), la misma biblioteca sobre la que está construido pacman. Lee `pacman.conf` mediante `pacman-conf`, así que usa los mismos repositorios, mirrors, niveles de firma, `IgnorePkg`, `IgnoreGroup` y usuario de descarga. Ejecuta los hooks del sistema (`/usr/share/libalpm/hooks`: mkinitcpio, depmod, dkms…) y después los de `HookDir`, igual que pacman. `alpm-utils` sustituye esa lista y olvidaba `IgnoreGroup`; el helper corrige ambas cosas y una prueba lo comprueba. Con `XferCommand` definido se niega a actualizar, en lugar de ignorarlo en silencio. A las preguntas responde como `pacman --noconfirm` (reemplaza paquetes, importa claves, borra descargas corruptas y nunca elimina un paquete en conflicto), con una excepción deliberada: no instala un paquete ignorado aunque una dependencia lo pida. Como root solo acepta `start` y `run`; las órdenes de lectura se niegan.

- `plan` corre como usuario. Sincroniza una copia privada de las bases de datos de los repositorios en `$XDG_RUNTIME_DIR/cortetsu-checkup-db` (nunca en `/tmp`), como `checkupdates`, enlazada a la base local real. Un `flock` impide dos comprobaciones a la vez y permite borrar el `db.lck` que deja una comprobación interrumpida. Prepara la actualización completa sin bloquear nada y muestra cada paquete con versión instalada, versión nueva y tamaño de descarga. No toca el sistema.
- `history` corre como usuario. Agrupa por transacción el registro de pacman (`LogFile`, legible por todos), sea quien sea quien la lanzó: Ajustes, pacman o yay. Las 50 más recientes aparecen en Ajustes con su fecha, su origen, su resultado y cada paquete cambiado. Justo antes de confirmar cada actualización, Ajustes escribe en ese registro una línea `[CORTETSU]` que la identifica.
- `advisories [--refresh]` corre como usuario. Descarga la lista pública de Arch Linux Security Tracker (`security.archlinux.org/issues/all.json`) y marca como afectado un paquete instalado más antiguo que la corrección, o sin corrección publicada, la misma regla que `arch-audit`. La lista es la misma para todos, así que descargarla no revela nada del equipo. Los resúmenes de OSV (`cves CVE…`, `api.osv.dev/v1/vulns/<CVE>`) solo se piden al abrir un aviso, y solo los CVE de ese aviso. Pedir todos los CVE que afectan al equipo le diría a OSV qué tiene instalado y vulnerable. Cada identificador se valida (`CVE-AAAA-NNNN`) antes de entrar en la URL. La lista se guarda 6 horas en `$XDG_CACHE_HOME/cortetsu/security` y los resúmenes se guardan sin caducidad. Sin red, Ajustes muestra la última lista guardada e indica que lo es.
- `start` solo se ejecuta como root a través de `pkexec`. Rechaza si ya hay una actualización o si `db.lck` existe, y lanza la unidad transitoria `cortetsu-system-upgrade` con `systemd-run`. La actualización sigue aunque se cierre Ajustes o se reinicie el shell.
- `run` solo corre dentro de esa unidad (root e `INVOCATION_ID`). Sincroniza las bases de datos, prepara la actualización completa (`sysupgrade`) y la confirma con sus hooks, todo con libalpm. No acepta nombres de paquete, así que no puede pedirse una actualización parcial. Sigue el progreso por las llamadas de vuelta de libalpm (descarga, verificación, cada paquete, cada hook) y publica el estado en `/run/cortetsu-update/status.json`. La escritura es atómica y se renueva cada medio segundo, también durante hooks largos como DKMS. Los mensajes de libalpm quedan en `/var/log/cortetsu-update.log`.
- El porcentaje llega a 100 solo después de los hooks y de comprobar con las bases de datos sincronizadas que no queda nada pendiente (`IgnorePkg` e `IgnoreGroup` no cuentan). Ajustes avisa de los `.pacnew` creados y de los paquetes que requieren reinicio (kernel, NVIDIA, glibc, systemd, microcódigo, DKMS).
- Si el estado no cambia en 30 s, Ajustes lo muestra como «sin noticias», nunca como progreso. AUR y Flatpak siguen en terminal, como el usuario.

Instalación de la parte root (la ejecuta Dilan):

```bash
scripts/build-native.sh
sudo scripts/install-system-updater.sh --no-password
```

Sin `--no-password`, polkit pide autorización una vez (`auth_admin_keep`). Con él, una regla permite **solo esta acción** a miembros de `wheel` en una sesión local activa. El helper se copia a `/usr/local/libexec/cortetsu/`, propiedad de root: un helper modificable por el usuario detrás de polkit equivaldría a dar root. `sudo scripts/install-system-updater.sh --uninstall` lo retira todo. Cortetsu nunca ve ni guarda una contraseña y no usa `NOPASSWD`.

Con `--no-password`, cualquier programa de tu sesión puede lanzar una actualización completa (`-Syu`) como root cuando quiera, sin preguntarte. No puede elegir paquetes ni cambiar la configuración, pero sí el momento. Por eso el modo por defecto pide autorización.

**Parada y apagado.** La unidad `cortetsu-system-upgrade` corre con `KillMode=mixed` y `TimeoutStopSec=1h` (un hook colgado no bloquea el apagado para siempre), y mantiene un inhibidor de logind (`shutdown:sleep`, modo `block`). Una parada antes de que empiece la transacción (sincronizar y resolver) cancela sin cambiar nada. Desde que empieza, incluida la descarga de paquetes, se ignora, como hace pacman durante la instalación, y la transacción termina. Con el inhibidor puesto, `systemctl poweroff` sin privilegios se niega mientras dure; un apagado forzado (`poweroff -i` como root) para la unidad, que espera a que termine la transacción hasta una hora y luego la mata. Si `/var/lib/pacman/db.lck` existe sin ningún proceso conocido que lo use (pacman, paru, yay, pamac, pikaur, PackageKit o el propio actualizador), Ajustes lo dice en vez de esperar para siempre. Antes de borrarlo, comprueba con `pgrep -a pacman` y `systemctl status cortetsu-system-upgrade` que nada lo usa, y revisa `/var/log/pacman.log`.

**Avisos de la transacción.** Si un hook o un scriptlet informa de errores sin abortar la transacción (por ejemplo, `mkinitcpio`), el resultado es «Terminada con avisos». Ajustes muestra los mensajes antes de sugerir el reinicio, y también quedan en `/var/log/cortetsu-update.log`.

Prueba sin root: `scripts/features/test-system-update-alpm.sh` monta un sistema Arch desechable (base local propia y un repositorio `file://`) y comprueba `plan`, la actualización, el `.pacnew`, una dependencia rota, el historial y los avisos, estos últimos con respuestas grabadas. `CORTETSU_UPDATE_TEST_DIR` solo tiene efecto sin root, así que nunca puede llevar la ejecución privilegiada a otra configuración. Tras cambiar el helper, vuelve a instalarlo con `install-system-updater.sh`. La copia en `/usr/local/libexec` no se actualiza sola.

Diagnóstico: `systemctl status cortetsu-system-upgrade`, `journalctl -u cortetsu-system-upgrade` y `/var/log/cortetsu-update.log`.
