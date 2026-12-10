# Integraciones de Cortetsu 4.0

El registro canónico es [integraciones-registro.csv](integraciones-registro.csv). Recoge los 75 candidatos del formulario de autorización de Dilan, con fecha 2026-12-07: 30 autorizados (`AUTHORIZED`) y 45 rechazados (`REJECTED`). [integraciones-check.py](integraciones-check.py) comprueba los conteos y que no haya intersecciones. También impide que el código cite un `INT-*` que no esté autorizado. `check-docs` lo ejecuta.

## Decisiones comunes

- **Activación:** el modelo está centralizado en `CortetsuConfig.enabledIntegrations`, una lista de IDs `INT-*`. Todas están desactivadas por defecto. Una integración desactivada no hace peticiones de red ni arranca procesos. La regla vale para las integraciones con interruptor; las funciones nativas sin él quedan fuera del registro (los avisos de seguridad descargan el tracker como mucho cada 6 h sin enviar la lista de paquetes, y OSV solo se consulta al abrir un aviso). Si se quisiera apagarlas, el interruptor iría en `UpdatesAdvisories`, no en un segundo helper.
- **Interruptor en la sección de origen:** cada integración se activa desde la sección de Ajustes donde se usa. Por ejemplo, Noticias de Arch está en Actualizar el sistema. No hay un panel aparte (requisito 15). Con más de 3 integraciones disponibles, Avanzado › Sincronización e integraciones muestra una lista de solo lectura «Integraciones» (`IntegrationsList.qml`): dice si cada una está activa y lleva a su interruptor. La lista se mantiene a mano: una integración nueva con interruptor añade ahí su fila.
- **Google Tasks** se activa desde Calendario, la superficie donde se ven las tareas, y no desde Ajustes. Ahí mismo se pide el permiso cuando falta. La lista «Integraciones» de Ajustes la muestra sin enlace.
- **Deuda de Tasks:** si `calendar.rs` supera las 1000 líneas o llega otro proveedor de Google, la paginación triple (`calendar_list`, `events`, `tasks`) pasará a una sola función, y el booleano `tasks` a un `Scope`. Las tareas se separarán en `tasks.rs`.
- **Helpers:** cada consulta externa de una integración opt-in es un helper en `cortetsu/bin` que devuelve JSON con `error`. Un fallo nunca se presenta como «sin datos». Cada helper se registra en `startup-components.json` como `on-demand`.
- **Sonda y parseo:** cada integración declara su propio `Process`, por simplicidad. El validador de inventario solo exige que el comando y el `qmlId` aparezcan en el archivo fuente. El contrato JSON `{<lista>, error}` se interpreta con `IntegrationProbe.js`. Las integraciones de Actualizar el sistema viven en `UpdatesIntegrations.qml`, hoy solo Noticias de Arch.

## Estado

| ID | Integración | Estado | Evidencia |
|---|---|---|---|
| INT-DEV-01 | GitHub | IMPLEMENTED_UNVERIFIED | `cortetsu-github poll` y `test-github.sh`, que cubre el primer sondeo sin avisos, un solo aviso por elemento y la apertura de la URL web. Usa la sesión de `gh` sin guardar ningún token nuevo. Se activa en Ajustes → Notificaciones. Falta la QA real de las notificaciones. |
| INT-DEV-02 | Vercel | IMPLEMENTED_UNVERIFIED | `cortetsu-vercel poll` y `test-vercel.sh` (primer sondeo sin avisos, un aviso por despliegue, solo cuentan 7 días, errores de la API como error). Usa la sesión del CLI `vercel` sin guardar ningún token nuevo, como GitHub con `gh`; el registro pedía Secret Service, pero no hace falta un secreto propio. La ejecución real devolvió 0 fallidos en 7 días. Se activa en Ajustes → Notificaciones. Falta la QA de un aviso real. |
| INT-PROD-02 | Google Tasks | IMPLEMENTED_UNVERIFIED | `cortetsu-calendar sync --tasks` (`calendar.rs`) muestra en Calendario las tareas con fecha como entradas de todo el día. El permiso `tasks.readonly` solo se pide con `authorize --tasks`. Un 401 o 403 se muestra como «Autorizar Google Tasks», nunca como «sin tareas». Cubierto por el test unitario de `normalize_task`. Falta la prueba con una cuenta real, que necesita tu consentimiento en el navegador. |
| INT-DEV-04 | Noticias de Arch | IMPLEMENTED_UNVERIFIED | `cortetsu-arch-news` y `test-arch-news.sh`. La ejecución real devolvió 5 noticias y la última actualización completa del 2026-12-03 en pacman.log. Falta la QA visual. |
| INT-PERS-03 | Fondos según clima | IMPLEMENTED_UNVERIFIED | `WeatherWallpaper.qml` y `WeatherWallpaperRule.js`, con `test-weather-wallpaper.node.js` (cielos WMO, noche con caída al día, sin repetir, sin carpeta no cambia nada). Reutiliza el pronóstico de `Weather.qml`, sin peticiones propias; desactivada ni siquiera crea `Weather`. Se activa en Ajustes → Fondo. Falta la QA de un cambio de cielo real. |
| INT-PERS-04 | Sincronización de configuraciones | IMPLEMENTED_UNVERIFIED | `cortetsu config export FICHERO`, `import FICHERO`, `restore [ID]` y `backups` (`cortetsu-config-sync`), con `test-config-sync.sh`. Solo viaja `preferences.json`, sin las claves propias de la máquina (`screens`, `displayCalibration`, `gpuType`), que se conservan al importar. Se rechazan otro `schema`, los ficheros que no estén en la lista y los enlaces simbólicos. Antes de importar o restaurar se guarda una copia en `~/.local/state/cortetsu/config-backups/`. Después, la CLI pide al shell que relea el fichero (`ipc call config reload`); si no puede, avisa de reiniciarlo. `keybinds.json` queda fuera porque sus atajos ejecutan comandos y un bundle recibido correría código. `power-auto.json` queda fuera porque su servicio no lo relee. No hay interruptor: no hace nada hasta que lo ejecutas. Falta una importación real entre dos equipos. |
| INT-PERS-01 | Wallhaven | IMPLEMENTED_UNVERIFIED | `cortetsu-orbital wallhaven browse/download` (`orbital_wallhaven.rs`, 3 tests: ids y hosts estrictos, búsqueda solo SFW con orden en lista blanca, ítems de hosts ajenos descartados). Vista `WallhavenBrowser.qml` en Orbital › Descubrir; se activa en Ajustes → Fondo. Sin cuenta ni clave. Falta la QA visual y una descarga real. |

## Ya cubiertas por funciones nativas

Nueve autorizadas ya las cubre el escritorio; el [registro](integraciones-registro.csv) da la fuente de cada una. Arch Security (INT-DEV-07) y OSV (INT-DEV-06) son los avisos de seguridad del actualizador nativo (`cortetsu-system-update advisories` y `cves`). Al fusionar `main` se retiró el helper opt-in `cortetsu-arch-security`, que duplicaba esos avisos.

## Autorizadas sin justificar

Estas integraciones están autorizadas, pero no aportan nada en este equipo: falta la herramienta que integrarían. No se implementan para no añadir código muerto. Cada una se reevalúa cuando su condición cambie. El motivo exacto está en el registro.

| ID | Integración | Condición para reevaluar |
|---|---|---|
| INT-DISP-01 | KDE Connect | Instalar KDE Connect |
| INT-DISP-02 | ADB / scrcpy | Instalar scrcpy |
| INT-DISP-03 | LocalSend | Instalar LocalSend |
| INT-DISP-04 | Syncthing | Instalar Syncthing |
| INT-DISP-06 | Home Assistant | Dar la URL de una instancia |
| INT-SEG-01 | Bitwarden | Instalar `rbw` o `bw` |
| INT-SEG-03 | Handy | Instalar Handy y verificar su interfaz |
