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

`cortetsu-system-update` (crate `cortetsu/system-update-rs`) actualiza el sistema desde Ajustes sin abrir una terminal: los repositorios oficiales y, con «Actualizar todo», también AUR (yay) y Flatpak. Cada actualización pide una sola contraseña, en el agente polkit de Cortetsu.

### Diagnóstico: por qué abría una terminal y pedía la contraseña varias veces (2026-12-15)

- «Actualizar todo», el botón principal, ejecutaba `yay -Syu` en una terminal (`UpdatesSection.runInTerminal`, con `CortetsuProcessLauncher.launchPersistent`). Era la única vía que incluía AUR. El actualizador nativo solo cubría «Solo repositorios oficiales», y sin instalar también caía en `sudo pacman -Syu` en una terminal. «Solo Flatpak» también abría una terminal.
- yay no pide root una vez: llama a `sudo` en cada paso privilegiado. Con un PKGBUILD de prueba y un `sudo` falso que solo registra, yay 13.1 hizo cinco llamadas para un único paquete: `pacman -S` (dependencias de compilación), `-D --asdeps`, `-U` (el paquete compilado), `-D --asexplicit` y `-R -s -u` (`--removemake`). Además está el `pacman -Syu` inicial.
- La marca de tiempo de `sudo` caduca a los 5 minutos y es por terminal. Una compilación larga, como quickshell-git, la deja caducar entre pasos, así que vuelve a pedir la contraseña. Cada `sudo` usa PAM directamente, no polkit, de modo que el agente de Cortetsu nunca participaba.

### Diseño: un único punto privilegiado

- Ajustes llama a `pkexec /usr/local/libexec/cortetsu/cortetsu-system-update start-all`. Es una acción polkit propia, `org.cortetsu.system-update.start-all` (`auth_admin`, sin `keep`), con `argv1` fijado. El agente de Cortetsu pide la contraseña una vez.
- `start-all` toma el usuario de `PKEXEC_UID`, comprueba que existe con `getent` y que no es root, y lanza la unidad transitoria `run all <uid>`. Con «Incluir AUR» apagado, Ajustes añade `no-aur` y la unidad es `run all-no-aur <uid>`: actualiza los repositorios sin ejecutar yay ni consultar AUR. Todo lo demás ocurre dentro de esa unidad, con esa única autorización:
  1. Repositorios con libalpm, como antes. Primero se descarga en una transacción propia (`DOWNLOAD_ONLY`) y después se instala.
  2. AUR: `yay -Sua` como el usuario, desde su carpeta personal y con el `PATH` mínimo de `setpriv --reset-env`, sin `~/.cargo/bin` ni `~/.local/bin`, mediante `setpriv --reuid --regid --init-groups --no-new-privs --reset-env`, con todos los menús respondidos. yay no recibe root: su `--sudo` es el propio helper en modo `priv`, que envía los argumentos de pacman por un socket de datagramas heredado como descriptor 3. La unidad (root) los valida y ejecuta `/usr/bin/pacman` ella misma.
  3. Flatpak: `flatpak update --system -y --noninteractive` como root.
- El puente (`bridge.rs`) solo admite `pacman -S|-D|-U|-R`, con `--noconfirm` obligatorio, `--config /etc/pacman.conf` como única configuración posible, las opciones exactas que usa yay y objetivos validados:
  - nombres con los caracteres de makepkg;
  - `-U` solo con rutas absolutas sin `..` a ficheros regulares `*.pkg.tar*` del usuario;
  - `-R` solo con paquetes instalados desde que empezó el paso AUR, vengan de un repositorio o del AUR. Lo que ya estaba y los nombres de grupo se rechazan.

  Se rechazan `--root`, `--dbpath`, `--overwrite`, `--hookdir`, `-dd`, `-y`, `-u` en `-S`, cualquier otro programa y `priv -v`. `-v` a secas termina bien sin hacer nada: con `sudoloop`, yay lo repite sin pausa hasta que sale bien. El socket no tiene ruta: solo pueden hablarle yay y lo que este lanza. Esto supone `kernel.yama.ptrace_scope` ≥ 1, el valor por defecto; con 0, cualquier proceso del usuario podría tomar el descriptor de yay con `ptrace` o `pidfd_getfd`. Un PKGBUILD ya tiene root de facto, porque root instala su paquete con sus scriptlets, igual que con `yay` y `sudo`.
- Sin root persistente: el puente vive mientras dura el paso AUR de esa unidad y desaparece con ella. No hay demonio, regla `NOPASSWD` ni ventana de tiempo.
- La primera vez, o cuando el helper instalado no coincide con el de esta versión, Ajustes ejecuta `pkexec <helper del usuario> install all`. Es la acción genérica de polkit: pide la contraseña de administrador y el agente de Cortetsu muestra la ruta. Esa orden copia el helper a `/usr/local/libexec/cortetsu/` y la política a `/usr/share/polkit-1/actions/`, ambos de root, y arranca la actualización con la misma contraseña. `setup-state` (usuario) compara byte a byte ambas copias con las de esta versión.
- Cancelar (`pkexec <helper> cancel`) usa la acción `org.cortetsu.system-update.cancel`, con `allow_active=yes`. Una parada no instala ni quita nada. Si llega después de los repositorios, AUR y Flatpak quedan sin actualizar, como al cerrar la terminal de un yay, y los paquetes de AUR pueden quedar enlazados a bibliotecas anteriores hasta la próxima actualización. Esa orden solo envía SIGTERM al proceso principal de la unidad, que lo trata como una marca y lo obedece donde es seguro:
  - durante la sincronización y la resolución;
  - al terminar la descarga, antes de instalar nada;
  - entre peticiones de yay: termina su grupo de procesos, pero si pacman está instalando, espera a que acabe;
  - durante Flatpak.

  Mientras pacman instala o corren los hooks, Ajustes muestra el botón desactivado y explica por qué.
- Resultado: `done`, `failed` (con el paso y el motivo; «Repositorios actualizados; AUR: …» si falló después de los repositorios; «¿Hay conexión a internet?» si no pudo sincronizar) o `cancelled`, más los paquetes que exigen reiniciar (kernel, NVIDIA, glibc, systemd, microcódigo, DKMS) o volver a iniciar sesión (Hyprland, aquamarine, mesa, Vulkan, Quickshell). El estado incluye las últimas 200 líneas de pacman, yay y flatpak. El registro completo queda en `/var/log/cortetsu-update.log`.

El helper trabaja con libalpm directamente (crates `alpm` y `alpm-utils`), la misma biblioteca sobre la que está construido pacman. Lee `pacman.conf` mediante `pacman-conf`, así que usa los mismos repositorios, mirrors, niveles de firma, `IgnorePkg`, `IgnoreGroup` y usuario de descarga. Ejecuta los hooks del sistema (`/usr/share/libalpm/hooks`: mkinitcpio, depmod, dkms…) y después los de `HookDir`, igual que pacman. `alpm-utils` sustituye esa lista y olvidaba `IgnoreGroup`; el helper corrige ambas cosas y una prueba lo comprueba. Con `XferCommand` definido se niega a actualizar, en lugar de ignorarlo en silencio. A las preguntas responde como `pacman --noconfirm` (reemplaza paquetes, importa claves, borra descargas corruptas y nunca elimina un paquete en conflicto), con una excepción deliberada: no instala un paquete ignorado aunque una dependencia lo pida. Como root solo acepta `start`, `start-all [no-aur]`, `cancel`, `install repo`, `install all [no-aur]` y `run [all|all-no-aur UID]`, cada una con esos argumentos exactos; las órdenes de lectura y `priv` se niegan.

- `plan` corre como usuario. Sincroniza una copia privada de las bases de datos de los repositorios en `$XDG_RUNTIME_DIR/cortetsu-checkup-db` (nunca en `/tmp`), como `checkupdates`, enlazada a la base local real. Un `flock` impide dos comprobaciones a la vez y permite borrar el `db.lck` que deja una comprobación interrumpida. Prepara la actualización completa sin bloquear nada y muestra cada paquete con versión instalada, versión nueva y tamaño de descarga. No toca el sistema.
- `history` corre como usuario. Agrupa por transacción el registro de pacman (`LogFile`, legible por todos), sea quien sea quien la lanzó: Ajustes, pacman o yay. Las 50 más recientes aparecen en Ajustes con su fecha, su origen, su resultado y cada paquete cambiado. Justo antes de confirmar cada actualización, Ajustes escribe en ese registro una línea `[CORTETSU]` que la identifica.
- `advisories [--refresh]` corre como usuario. Descarga la lista pública de Arch Linux Security Tracker (`security.archlinux.org/issues/all.json`) y marca como afectado un paquete instalado más antiguo que la corrección, o sin corrección publicada, la misma regla que `arch-audit`. La lista es la misma para todos, así que descargarla no revela nada del equipo. Los resúmenes de OSV (`cves CVE…`, `api.osv.dev/v1/vulns/<CVE>`) solo se piden al abrir un aviso, y solo los CVE de ese aviso. Pedir todos los CVE que afectan al equipo le diría a OSV qué tiene instalado y vulnerable. Cada identificador se valida (`CVE-AAAA-NNNN`) antes de entrar en la URL. La lista se guarda 6 horas en `$XDG_CACHE_HOME/cortetsu/security` y los resúmenes se guardan sin caducidad. Sin red, Ajustes muestra la última lista guardada e indica que lo es.
- `start` solo se ejecuta como root a través de `pkexec`. Rechaza si ya hay una actualización o si `db.lck` existe, y lanza la unidad transitoria `cortetsu-system-upgrade` con `systemd-run`. La actualización sigue aunque se cierre Ajustes o se reinicie el shell.
- `run` solo corre dentro de esa unidad (root e `INVOCATION_ID`). Sincroniza las bases de datos, prepara la actualización completa (`sysupgrade`) y la confirma con sus hooks, todo con libalpm. No acepta nombres de paquete, así que no puede pedirse una actualización parcial. Sigue el progreso por las llamadas de vuelta de libalpm (descarga, verificación, cada paquete, cada hook) y publica el estado en `/run/cortetsu-update/status.json`. La escritura es atómica y se renueva cada medio segundo, también durante hooks largos como DKMS. Los mensajes de libalpm quedan en `/var/log/cortetsu-update.log`.
- El porcentaje llega a 100 solo después de los hooks y de comprobar con las bases de datos sincronizadas que no queda nada pendiente (`IgnorePkg` e `IgnoreGroup` no cuentan). Ajustes avisa de los `.pacnew` creados y de los paquetes que requieren reinicio (kernel, NVIDIA, glibc, systemd, microcódigo, DKMS).
- Si el estado no cambia en 30 s, Ajustes lo muestra como «sin noticias», nunca como progreso.

### Volver atrás tras una actualización

El historial de Ajustes dice de cada transacción qué instantánea de snapper la precede,
qué paquetes cambiados desde este arranque esperan a que reinicies y qué `.pacnew`
siguen sin revisar. Sale del registro de pacman, donde los hooks de `snap-pac` escriben
sus números, y no pide contraseña. Sin `snap-pac` no aparece nada de esto.

- **Volver a como estaba**, dentro de la última transacción, copia
  `sudo snapper -c root undochange ANTES..DESPUÉS`. Cortetsu no la ejecuta. Deshace en la
  raíz lo que cambió entre las dos instantáneas; `/home` es otro subvolumen y no se toca.
  Las anteriores solo dicen su instantánea: deshacer una suelta mezclaría sus archivos
  con los de las posteriores, base de datos de pacman incluida.
- Si el equipo no arranca y `grub-btrfs` está activo, la instantánea se elige en el menú
  de GRUB.
- snapper borra las antiguas: una transacción vieja puede citar una que ya no existe.
- Si falla un hook en una actualización de Ajustes, el aviso dice cuál.

Instalación de la parte root: Ajustes la hace sola la primera vez que se pulsa Actualizar (`install`, arriba). A mano, o para el modo sin contraseña:

```bash
scripts/build-native.sh
sudo scripts/install-system-updater.sh --no-password
```

Sin `--no-password`, polkit pide autorización en cada actualización (`start` con `auth_admin_keep`, `start-all` con `auth_admin`). Con él, una regla permite **solo `start`** a miembros de `wheel` en una sesión local activa. `start-all` nunca entra en esa regla. yay lee la configuración y las cachés del usuario (`~/.config/yay`, `~/.cache/yay`, `~/.makepkg.conf`), que cualquier programa de la sesión puede cambiar, y root instala lo que compila. Sin contraseña, eso sería root para cualquiera de esos programas. El helper se copia a `/usr/local/libexec/cortetsu/`, propiedad de root: un helper modificable por el usuario detrás de polkit equivaldría a dar root. `sudo scripts/install-system-updater.sh --uninstall` lo retira todo. Cortetsu nunca ve ni guarda una contraseña y no usa `NOPASSWD`.

Con `--no-password`, cualquier programa de tu sesión puede lanzar una actualización completa de los repositorios (`-Syu`) cuando quiera, sin preguntarte. No puede elegir paquetes ni cambiar la configuración, pero sí el momento. Por eso el modo por defecto pide autorización.

**Parada y apagado.** La unidad `cortetsu-system-upgrade` corre con `KillMode=mixed` y `TimeoutStopSec=1h` (un hook colgado no bloquea el apagado para siempre), y mantiene un inhibidor de logind (`shutdown:sleep`, modo `block`). Una parada (Cancelar en Ajustes, o la unidad detenida) durante la sincronización, la resolución o la descarga cancela sin instalar nada. La descarga no se corta a la mitad: la parada surte efecto al terminar, y lo descargado queda en la caché. Desde que empieza la instalación se ignora, como hace pacman, y la transacción termina. Con el inhibidor puesto, `systemctl poweroff` sin privilegios se niega mientras dure; un apagado forzado (`poweroff -i` como root) para la unidad, que espera a que termine la transacción hasta una hora y luego la mata. Si `/var/lib/pacman/db.lck` existe sin ningún proceso conocido que lo use (pacman, paru, yay, pamac, pikaur, PackageKit o el propio actualizador), Ajustes lo dice en vez de esperar para siempre. Antes de borrarlo, comprueba con `pgrep -a pacman` y `systemctl status cortetsu-system-upgrade` que nada lo usa, y revisa `/var/log/pacman.log`.

**Avisos de la transacción.** Si un hook o un scriptlet informa de errores sin abortar la transacción (por ejemplo, `mkinitcpio`), el resultado es «Terminada con avisos». Ajustes muestra los mensajes antes de sugerir el reinicio, y también quedan en `/var/log/cortetsu-update.log`.

Prueba sin root: `scripts/features/test-system-update-alpm.sh` monta un sistema Arch desechable (base local propia y un repositorio `file://`). Comprueba `plan`, la actualización, el `.pacnew`, una dependencia rota, el historial y los avisos, estos últimos con respuestas grabadas. También cubre la cancelación tras la descarga, el modo «todo» con un yay y un pacman falsos (4 peticiones aceptadas y 3 rechazadas por el puente), un fallo de AUR, la cancelación durante AUR (el grupo de yay muere) y la falta de conexión. Con el yay 13.1 real, un PKGBUILD de prueba y un pacman falso, el puente aceptó las cinco peticiones de yay (`-S`, `-D -q --asdeps`, `-U`, `-D -q --asexplicit` y `-R -s -u`) y no rechazó ninguna. `scripts/features/test-settings-updates-runtime.py` ejecuta la sección real de Ajustes con dobles de `pkexec` y del helper. Comprueba instalar y arrancar con un solo `pkexec`, el progreso, el registro, cancelar con confirmación, `start-all`, el reinicio y la nueva sesión, el rechazo y la falta de conexión, y que no se abre ninguna terminal ni se ejecuta `sudo` o yay. `CORTETSU_UPDATE_TEST_DIR` solo tiene efecto sin root, así que nunca puede llevar la ejecución privilegiada a otra configuración. Tras cambiar el helper, Ajustes detecta que la copia de `/usr/local/libexec` es distinta y la reinstala en la siguiente actualización, con la misma contraseña.

Diagnóstico: `systemctl status cortetsu-system-upgrade`, `journalctl -u cortetsu-system-upgrade` y `/var/log/cortetsu-update.log`.
