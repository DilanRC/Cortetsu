# Cortetsu 5.0

**En marcha desde el 2026-12-24**, por encargo de Dilan, en el orden recomendado al
final. El estado de cada pieza:

| Pieza | Estado |
| --- | --- |
| 1.1 Aviso de cierre inesperado | Instalada el 2026-12-24; apagada de serie |
| 1.2 Red de seguridad de la actualización | Instalada el 2026-12-24 |
| 2.1 Trabajo largo | Implementada y probada; sin instalar |
| 2.2 «Te espera» | Implementada y probada; sin instalar |
| 3.1 Texto y QR de la pantalla | Implementada y probada; sin instalar |
| 3.2 Ventanas privadas al compartir | Implementada y probada; sin instalar |
| 3.3 Últimos 30 segundos | Implementada y probada; sin instalar |
| 4.1 Espacio de proyecto | Implementada y probada; sin instalar |
| 4.2 Sesiones de tmux | Implementada y probada; sin instalar |
| 4.3 Puerto con nombre | Implementada y probada; sin instalar |
| 5.1 Resumen de la partida | Implementada y probada; sin instalar |
| 5.2 Quién usa la GPU | Implementada y probada; sin instalar |
| 5.3 Recorte vivo | Cancelada tras medirla |
| 6.1 Ganchos propios | Implementada y probada; sin instalar |
| 6.2 Portal cautivo | Implementada y probada; sin instalar |

Idea central: el escritorio ya enseña el estado del equipo. 5.0 lo conecta con el
trabajo: qué ha fallado, qué ha terminado, qué te espera y en qué proyecto estás.

## Punto de partida

- **Cerrado:** 4.0 completa (F0 a F5), señales a cualquier proceso, arranque sin
  caché e integraciones apagadas de verdad ([CONTINUATION.md](../../CONTINUATION.md)).
- **Descartado, sigue así:** biblioteca de juegos, Gaming Center, Cortetsu Updater,
  fondos Web y edición de EDID ([ROADMAP.md](../../ROADMAP.md#fuera-de-alcance)).
- **Equipo, comprobado:** `tesseract` (solo idiomas `spa` y `osd`), `zbarimg`,
  `gpu-screen-recorder`, `tmux`, `docker` (activo), `snapper` con `snap-pac`,
  `mangohud`, `gamescope` y `ollama` instalados; raíz en btrfs; 14 GiB de RAM.
  Blender no está instalado como paquete.

### Proyectos revisados

Estado leído de la API de GitHub el 2026-12-24.

| Proyecto | Último push | Licencia | Nota |
| --- | --- | --- | --- |
| [caelestia-dots/shell](https://github.com/caelestia-dots/shell) | 2026-12-24 | GPL-3.0 | Ya medido en la [comparativa](../caelestia-comparativa.md) |
| [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) | 2026-12-06 | GPL-3.0 | |
| [snowarch/iNiR](https://github.com/snowarch/iNiR) | 2026-12-23 | GPL-3.0 | niri y otros |
| [HyDE](https://github.com/HyDE-Project/HyDE) | 2026-12-11 | GPL-3.0 | Sustituye a `prasanthrangan/hyprdots`, sin cambios desde 2025-03 |
| [ML4W](https://github.com/mylinuxforwork/dotfiles) | 2026-12-20 | GPL-3.0 | Nada nuevo para este equipo |
| [JaKooLit](https://github.com/JaKooLit/Hyprland-Dots) | 2026-02-22 | GPL-3.0 | Diez meses sin cambios; no se toma nada |
| [Noctalia](https://github.com/noctalia-dev/noctalia) | 2026-12-24 | MIT | Reescrito en C++; sus plugins ya se evaluaron en la [matriz 4.0](../4.0-borrador/Cortetsu-4.0-matriz-Noctalia-r1.csv) |
| [DankMaterialShell](https://github.com/duxlabs-dev/dux-shell) | 2026-12-24 | MIT | Ahora `duxlabs-dev/dux-shell` |
| [Ax-Shell](https://github.com/Axenide/Ax-Shell) | 2026-01-29 | AGPL-3.0 | Archivado; sigue en [Ambxst](https://github.com/Axenide/Ambxst) (2026-12-24, AGPL-3.0) |
| [Omarchy](https://github.com/omacom/omarchy) | 2026-12-24 | MIT | Antes `basecamp/omarchy` |
| [niri](https://github.com/niri-wm/niri) | 2026-12-24 | GPL-3.0 | Compositor |
| [elephant](https://github.com/abenz1267/elephant) | 2026-12-10 | GPL-3.0 | Proveedores del lanzador Walker |

Solo se toman ideas, para reimplementarlas. No se copia código ni recursos.

## Reglas para todas las fases

- **Todo lo nuevo y opcional viene apagado**, y apagado cumple la regla de las
  integraciones: ni procesos, ni temporizadores, ni QML cargado, ni interfaz salvo
  su interruptor. Cada función entra con su caso en una prueba como
  `test-integrations-disabled.py`.
- **Presupuesto con todo apagado:** el banco de la
  [comparativa](../caelestia-comparativa.md), en la misma tanda que el control, no
  empeora. Referencias: barra en caliente 1036 ms, 2,8 despertares/s, 49 ms de CPU
  por minuto en reposo y 410 MiB de PSS. Se admite el ruido de la medición (p95 del
  control), no más.
- **Presupuesto con una función encendida:** el de su fase, medido por separado.
- **Terminado** significa: prueba que falla si se revierte, `cortetsu realm qa` sin
  fallos, CI en verde, presupuesto medido, documentación y rollback probado.

Esfuerzo: S (hasta un día), M (varios días), L (más de una semana).

## Fase 1. Lo que falla, lo dice

Poco riesgo y valor diario. Va primero porque también sirve para desarrollar el resto.

| | 1.1 Aviso de cierre inesperado | 1.2 Red de seguridad de la actualización |
| --- | --- | --- |
| Qué hace | Avisa cuando un programa se cae, con «Ver traza» y «Diagnosticar»: prepara el informe y abre tu agente en una terminal, sin enviarlo por su cuenta | Tras actualizar, dice qué instantánea la precede, qué quedó a medias (`.pacnew`, hooks fallidos, reinicio pendiente) y cómo volver |
| Origen | Omarchy, [`omarchy-crash-watch`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-crash-watch) y [`omarchy-agent-crash`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-agent-crash) | Omarchy, [`omarchy-snapshot`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-snapshot) y [`omarchy-update-analyze-logs`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-update-analyze-logs) |
| Cortetsu hoy | Lista unidades fallidas (`FailedUnits.qml`); una caída normal pasa sin aviso | El actualizador ya ejecuta los hooks, `snap-pac` incluido; no muestra la instantánea |
| Valor | Alto: Unity, juegos con Proton y tus propios programas | Alto: Arch y btrfs, y la copia ya existe |
| Esfuerzo | M | S-M |
| Riesgo | Bajo. Agrupar repeticiones; la traza puede contener datos privados, se enseña antes de compartir | Bajo. Solo informa; volver atrás es siempre una acción tuya con contraseña |
| Reposo | 0 despertares: vigila la carpeta de volcados con inotify en vez de seguir el journal | 0 |
| Dependencias | `systemd-coredump` | `snapper`, `snap-pac` |
| Licencia de origen | MIT | MIT |

**Terminado:** una caída provocada en un realm avisa una sola vez en menos de 5 s, y
una actualización simulada enseña el número de su instantánea. **Presupuesto
encendida:** 0 despertares/s añadidos y menos de 3 MiB.

**Cómo quedó.** El aviso se enciende en Ajustes › Notificaciones y viene apagado; está
descrito en [NOTIFICATIONS.md](../../NOTIFICATIONS.md#cierres-inesperados). La red de
seguridad son datos nuevos en una página que ya existía y por eso no lleva interruptor:
[POLKIT.md](../../POLKIT.md#volver-atrás-tras-una-actualización). Los números de las
instantáneas salen del registro de pacman, que cualquiera puede leer: preguntar a
`snapper` exigiría la contraseña. Coste medido del aviso encendido, en un shell de
prueba: 0 despertares/s añadidos y 0,01 MiB.

**Límite.** Los hooks fallidos solo se conocen en lo que actualiza Ajustes: pacman no
los escribe en su registro.

## Fase 2. Trabajo largo y agentes

| | 2.1 Trabajo largo (idea propia) | 2.2 «Te espera» (agentes) |
| --- | --- | --- |
| Qué hace | Una compilación, un render o una descarga que dura más de N segundos avisa al acabar si no estás mirando esa terminal: resultado, duración y botón para volver a ella. Mientras corre, puede impedir la suspensión | El Hub indica qué sesión de Claude Code o Codex espera una respuesta y un clic te lleva a su ventana |
| Origen | Propia; Fish ya mide la duración de cada orden | Omarchy, familia [`omarchy-agent-*`](https://github.com/omacom/omarchy/tree/e576be78d9/bin), y las filas `claude-companion` de la matriz 4.0 |
| Cortetsu hoy | Nada | Nada. En 4.0 quedó como «requiere autorización». Motivo nuevo: con los hooks locales de cada CLI no hacen falta ni red ni API |
| Valor | Muy alto: desarrollo, 3D y automatización | Alto si trabajas con varias sesiones |
| Esfuerzo | S-M | M |
| Riesgo | Bajo. El nombre de la orden puede ser privado: no se guarda en el historial | Medio. Instala un hook en la configuración de otro programa: con vista previa, copia y desinstalación |
| Reposo | 0: lo dispara la propia shell | 0: lo disparan los hooks |
| Dependencias | Fish | Los CLI ya instalados |
| Licencia de origen | – | MIT |

**Terminado:** `sleep` con código 0 y con error avisan solo sin foco; el foco vuelve a
la ventana correcta entre dos monitores; al desinstalar, la configuración ajena queda
idéntica byte a byte. **Presupuesto encendida:** menos de 5 ms añadidos por orden de
Fish y ningún proceso residente.

**Cómo quedó 2.1.** Descrita en [NOTIFICATIONS.md](../../NOTIFICATIONS.md#órdenes-largas).
kitty ya sabe si tiene el foco y volver a su pestaña, así que el gancho de Fish solo le
manda el aviso: 5 µs por orden corta y 0,25 ms por una larga. **Fuera:** impedir la
suspensión mientras corre. Fish no sabe de antemano qué orden será larga, y protegerlas
todas costaría un proceso por orden.

**Cómo quedó 2.2.** Descrita en [NOTIFICATIONS.md](../../NOTIFICATIONS.md#agentes-que-te-esperan).
La señal aparece en el Hub en 0,1 s y cada gancho cuesta unos 4 ms sin hacer esperar al
agente. **Límite:** varias sesiones en una misma ventana cuentan como una.

## Fase 3. Captura que se aprovecha

| | 3.1 Texto y QR de la pantalla | 3.2 Ventanas privadas al compartir | 3.3 Últimos 30 segundos |
| --- | --- | --- | --- |
| Qué hace | Seleccionas una zona y su texto, o el contenido del QR, va al portapapeles tras verlo | Marcas aplicaciones que salen en negro al compartir pantalla, y No molestar se activa mientras dura | En un juego, un atajo guarda lo que acaba de pasar |
| Origen | Omarchy, [`omarchy-capture-text`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-capture-text) y [`omarchy-capture-qr`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-capture-qr) | niri, [`block-out-from`](https://github.com/niri-wm/niri/blob/7ad955d730/docs/wiki/Screencasting.md); en Hyprland es la regla [`no_screen_share`](https://wiki.hypr.land/configuring/core/rules/window-rules/) | Filas `SCR-01` y `DND-01` de la matriz 4.0 |
| Cortetsu hoy | Selector de zona y anotación; sin OCR | Selector de qué compartir, sin exclusiones | `gpu-screen-recorder` ya graba; sin búfer |
| Valor | Alto: errores, vídeos y documentos | Alto si compartes pantalla | Medio-alto |
| Esfuerzo | S | S-M | M |
| Riesgo | Bajo. Un QR nunca se abre solo | Bajo. También oculta esas ventanas en tus capturas; hay que decirlo | Medio. GPU ocupada mientras juegas |
| Reposo | 0: solo al usarlo | 0: lo aplica Hyprland | 0 apagado; encendido, el coste de codificar |
| Dependencias | `tesseract` (falta `tesseract-data-eng`), `zbar` | Ninguna | `gpu-screen-recorder` |
| Licencia de origen | MIT | GPL-3.0 | MIT |

**Terminado:** un texto y un QR conocidos se leen exactos a escala 1 y 1,5; una captura
por el portal muestra en negro la ventana marcada; el búfer se detiene al salir del
juego. **Presupuesto encendida:** OCR de una zona de 800×200 en menos de 1 s; el búfer,
menos del 3 % de fotogramas en un juego medido con MangoHud, o no se entrega.

**Cómo quedó 3.1.** Descrita en [UTILITY-SHORTCUTS.md](../../UTILITY-SHORTCUTS.md#leer-texto-y-códigos-qr).
Es un botón más en la tarjeta de una captura, así que no lleva interruptor: sin pulsarlo
no corre nada. La prueba arrastra una zona con texto y QR conocidos a escala 1 y 1,5 y
compara el portapapeles con lo dibujado.

**Cómo quedó 3.2.** Descrita en [SCREENSHARE.md](../../SCREENSHARE.md#ventanas-privadas).
No molestar al compartir ya existía desde la 4.0 (Automatización). **Límite:** la
grabadora de Cortetsu sí graba esas ventanas.

**Cómo quedó 3.3.** Descrita en [GAME_MODE.md](../../GAME_MODE.md#guardar-los-últimos-30-segundos),
con sus medidas; viene apagada. A 60 imágenes por segundo en la HDMI perdía un 4,4 % de
los FPS, por encima del límite, así que ahí graba a 30: 1,7 %. **Límite:** medido con
vkmark, no con un juego comercial.

## Fase 4. El proyecto como unidad

| | 4.1 Espacio de proyecto | 4.2 Sesiones de tmux | 4.3 Puerto con nombre (idea propia) |
| --- | --- | --- | --- |
| Qué hace | `>proy` abre el conjunto (editor, terminal en su carpeta, navegador) en un espacio libre, y otra vez lo trae de vuelta | El lanzador lista las sesiones y enfoca la terminal que ya la tiene, o abre una | «Puertos en escucha» dice qué contenedor y qué proyecto está detrás, con abrir, copiar la dirección y parar |
| Origen | elephant, proveedor [`nirisessions`](https://github.com/abenz1267/elephant/tree/a35b3b54ae/internal/providers/nirisessions); reabrir y volver es propio | DankMaterialShell, [`MuxService.qml`](https://github.com/duxlabs-dev/dux-shell/blob/2b510ccd3a/quickshell/Services/MuxService.qml) | Propia |
| Cortetsu hoy | `>proy` abre un IDE con el proyecto | Nada (`TMX-01` quedó como candidata) | Proceso y puerto, sin contenedor |
| Valor | Muy alto: cambias de trabajo de una vez | Medio | Medio-alto con Docker |
| Esfuerzo | L | S | S |
| Riesgo | Medio. Hyprland no garantiza qué ventana abre cada programa; si no se reconoce, se deja donde salió | Bajo | Medio. El socket de Docker equivale a root: solo lectura, salvo «parar» con confirmación |
| Reposo | 0 | 0: consulta al abrir | 0: consulta al abrir, sin arrancar Docker |
| Dependencias | Ninguna | `tmux` | `docker` |
| Licencia de origen | GPL-3.0 | MIT | – |

**Terminado:** abrir dos veces un proyecto no duplica ventanas; funciona con los dos
monitores y tras desconectar uno; sin Docker en marcha, la página no lo arranca.
**Presupuesto encendida:** la lista de proyectos sigue abriendo en menos de 120 ms.

**Cómo quedó 4.1.** Descrita en [LAUNCHER_MIGRATION.md](../../LAUNCHER_MIGRATION.md#project-space);
viene apagada. La lista abre en 16 ms. De paso, `>proy` volvía vacío en este equipo:
VS Code 1.151 movió su historial de sitio, y ahora se lee del nuevo.
**Límite:** una ventana que tarda más de 25 s, o que no se reconoce, se queda donde salió.

**Cómo quedó 4.2.** Descrita en [LAUNCHER_MIGRATION.md](../../LAUNCHER_MIGRATION.md#tmux-sessions-tmux).
Cuelga de «Ventanas abiertas» y solo consulta al escribir `>tmux`.

**Cómo quedó 4.3.** Descrita en [HARDWARE_CENTER.md](../../HARDWARE_CENTER.md#listening-ports).
Son datos nuevos en una página que ya existía, así que no lleva interruptor: 32 ms por
lectura con contenedores reales, y no conecta si Docker no está en marcha.

## Fase 5. Juegos, GPU y experimentos

Lo de más riesgo o valor menos claro. Cada punto empieza con una medición que puede cancelarlo.

| | 5.1 Resumen de la partida | 5.2 Quién usa la GPU | 5.3 Recorte vivo |
| --- | --- | --- | --- |
| Qué hace | Al cerrar un juego: FPS medios, 1 % peor, temperatura y diferencia con la vez anterior | Qué procesos mantienen despierta la NVIDIA y cuánta VRAM ocupan (Orbital, `ollama`, un render), con acción para liberarla antes de jugar | Un trozo de una ventana siempre visible: el progreso de un render o un log |
| Origen | iNiR, [`GamePerformanceService.qml`](https://github.com/snowarch/iNiR/blob/a2d353216e/services/GamePerformanceService.qml) | Propia. DankMaterialShell enseña el proceso que más la usa, pero solo con una GPU ([`GpuPane.qml`](https://github.com/duxlabs-dev/dux-shell/blob/2b510ccd3a/quickshell/Modules/ProcessList/GpuPane.qml)) | iNiR, [`LivePins.qml`](https://github.com/snowarch/iNiR/blob/a2d353216e/services/LivePins.qml) |
| Cortetsu hoy | Lee un CSV de MangoHud si escribes su ruta | Enseña el estado de energía de la GPU, no el motivo | Vistas previas de ventana, sin recorte |
| Valor | Medio-alto | Alto: batería, 3D y juegos | Medio |
| Esfuerzo | M | M | M-L |
| Riesgo | Bajo. Solo lee el registro | Medio. Consultar NVML despierta la GPU: hay que leer `/proc` y `sysfs` | Alto. Captura continua: puede gastar más de lo que aporta |
| Reposo | 0 | 0 con la página cerrada | Alto mientras esté fijado |
| Dependencias | `mangohud` | Ninguna | Ninguna |
| Licencia de origen | GPL-3.0 | – | GPL-3.0 |

**Terminado:** 5.1 coincide con el cálculo del CSV; 5.2 no cambia `runtime_status` en
12 lecturas con la GPU suspendida. **Se cancela 5.3** si un recorte de 400×200 a 5
fotogramas por segundo cuesta más del 2 % de un núcleo o impide suspender la NVIDIA.

**Cómo quedó 5.1.** Descrita en [GAME_MODE.md](../../GAME_MODE.md); viene apagada. Con
vkmark y MangoHud reales, los FPS medios y el 1 % peor coinciden con el cálculo hecho
aparte sobre el CSV, y al apagarla `MangoHud.conf` queda idéntico.

**Cómo quedó 5.2.** Descrita en [HARDWARE_CENTER.md](../../HARDWARE_CENTER.md#who-uses-the-nvidia-card).
Son datos nuevos en la página Gaming, sin interruptor: 0,10 s por lectura y solo al
abrirla. **Límite:** las 12 lecturas con la GPU suspendida son simuladas; con el monitor
HDMI conectado, la NVIDIA de este equipo no llega a dormirse.

**Por qué se canceló 5.3.** No por el coste: 0,47 % de un núcleo el recorte y 0,5 % el
compositor, sin abrir la NVIDIA. Al pasar a otro escritorio, kitty deja de dibujar y el
recorte se queda en la última imagen, también con la regla `render_unfocused` de
Hyprland. Solo sería fiel con la ventana ya a la vista. Para saber que algo largo acabó
está 2.1. Medido en un Hyprland anidado.

## Fase 6. Automatización abierta

| | 6.1 Ganchos propios | 6.2 Portal cautivo |
| --- | --- | --- |
| Qué hace | Ejecuta tus scripts de `~/.config/cortetsu/hooks/<evento>.d/` al cambiar de contexto, de tema o de monitores, al terminar un trabajo largo o al actualizar | En una red con inicio de sesión web, avisa y abre la página |
| Origen | Omarchy, [`omarchy-hook`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-hook) | Omarchy, [`omarchy-network-captive-portal`](https://github.com/omacom/omarchy/blob/e576be78d9/bin/omarchy-network-captive-portal) |
| Cortetsu hoy | Automatización y contextos con acciones fijas | Nada |
| Valor | Alto para automatizar sin tocar el shell | Medio, en redes públicas |
| Esfuerzo | M | S |
| Riesgo | Medio. Es código tuyo con tu usuario: solo archivos tuyos y no escribibles por otros, con tiempo límite y sin viajar en `cortetsu config export` | Bajo. Usa la comprobación de NetworkManager, que hace una petición de red |
| Reposo | 0 | 0 en Cortetsu |
| Dependencias | Ninguna | NetworkManager |
| Licencia de origen | MIT | MIT |

Va al final porque sus eventos salen de las fases anteriores. **Terminado:** un gancho
colgado se corta y no retrasa el shell; uno escribible por otros se rechaza y se dice.
**Presupuesto encendida:** ningún proceso residente.

**Cómo quedó 6.1.** Descrita en [HOOKS.md](../../HOOKS.md); viene apagada. Un script
colgado se corta a los 30 s con todo lo que haya lanzado.

**Cómo quedó 6.2.** Descrita en [NOTIFICATIONS.md](../../NOTIFICATIONS.md#redes-que-piden-iniciar-sesión).
Usa la comprobación que NetworkManager ya hacía, así que no añade peticiones ni
interruptor. **Límite:** probada con una red simulada; falta una red pública real.

## Descartado

| Idea | De | Por qué |
| --- | --- | --- |
| Plugins de terceros | Noctalia, DankMaterialShell | Código ajeno dentro del shell, con arranque y memoria imprevisibles. Los ganchos (6.1) cubren la necesidad fuera del proceso |
| Panel de chat con IA | end-4, Ambxst, iNiR | Ya usas agentes en su terminal; añade claves, red y memoria. «Te espera» aporta más |
| Isla dinámica, marcos y mascotas | DankMaterialShell, Ambxst, iNiR | Decorativo; el Hub ya cumple esa función |
| Tiempo de uso por aplicación | iNiR, DankMaterialShell | Registro continuo de lo que haces a cambio de poco |
| Vigilar la memoria de Qt | iNiR, `MemoryPressureService.qml` | Medido en la sesión real tras 3 horas: 20 MiB de montón de JavaScript. No hay acumulación que vigilar |
| Perfiles de configuración completos | DankMaterialShell | Los contextos ya cambian un conjunto y lo deshacen |
| Destino de captura cambiante | niri | Exige apoyo del compositor que Hyprland no ofrece |
| Más compositores | Noctalia, DankMaterialShell, iNiR | Multiplica las pruebas sin beneficio para ti |

## Las cinco recomendaciones

1. **Trabajo largo (2.1).** Lo mejor por esfuerzo: sirve igual para compilar, renderizar
   y automatizar, y no cuesta nada en reposo.
2. **Aviso de cierre inesperado (1.1).** Hoy una caída pasa sin aviso, y conecta con los
   agentes que ya usas.
3. **Texto y QR de la pantalla (3.1).** Un día de trabajo sobre el selector que ya existe;
   las herramientas están instaladas.
4. **Espacio de proyecto (4.1).** Es lo más ambicioso y lo que más cambia el día a día.
   Conviene hacerlo después de 1 y 2, porque reutiliza su «volver a la ventana».
5. **Quién usa la GPU (5.2).** En un portátil híbrido responde una pregunta real: por
   qué está despierta la NVIDIA. No la vi resuelta para dos GPU en los proyectos revisados.

Para empezar propongo las fases 1 y 2 juntas: comparten avisos y foco, y ninguna añade
un proceso residente.
