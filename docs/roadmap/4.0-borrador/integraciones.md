# Integraciones de Cortetsu 4.0

El registro canónico es [integraciones-registro.csv](integraciones-registro.csv). Recoge los 75 candidatos del formulario de autorización de Dilan, con fecha 2026-12-07: 30 autorizados (`AUTHORIZED`) y 45 rechazados (`REJECTED`). [integraciones-check.py](integraciones-check.py) comprueba los conteos y que no haya intersecciones. También impide que el código cite un `INT-*` que no esté autorizado. `check-docs` lo ejecuta.

## Decisiones comunes

- **Activación:** el modelo está centralizado en `CortetsuConfig.enabledIntegrations`, una lista de IDs `INT-*`. Todas están desactivadas por defecto. Una integración desactivada no hace peticiones de red ni arranca procesos.
- **Interruptor en la sección de origen:** cada integración se activa desde la sección de Ajustes donde se usa. Por ejemplo, Arch Security está en Actualizar el sistema. No hay un panel aparte (requisito 15). Si llega a haber más de 3 activas, se añadirá una lista de solo lectura «Integraciones» en Ajustes que lea el mismo registro.
- **Helpers:** cada consulta externa es un helper en `cortetsu/bin` que devuelve JSON con `error`. Un fallo nunca se presenta como «sin datos». Cada helper se registra en `startup-components.json` como `on-demand`.
- **Sonda y parseo:** cada integración declara su propio `Process`, por simplicidad. El validador de inventario solo exige que el comando y el `qmlId` aparezcan en el archivo fuente. El contrato JSON `{<lista>, error}` se interpreta con `IntegrationProbe.js`. Cuando una tercera integración llegue a UpdatesSection, sus grupos se moverán a un archivo propio.

## Estado

| ID | Integración | Estado | Evidencia |
|---|---|---|---|
| INT-DEV-04 | Noticias de Arch | IMPLEMENTED_UNVERIFIED | `cortetsu-arch-news` y `test-arch-news.sh`. La ejecución real devolvió 5 noticias y la última actualización completa del 2026-12-03 en pacman.log. Falta la QA visual. |
| INT-DEV-07 | Arch Security | IMPLEMENTED_UNVERIFIED | `cortetsu-arch-security` y `test-arch-security.sh` (fixture, fallos de pacman, vercmp y forma). La ejecución real dio 21 avisos. Falta la QA visual de la sección en la sesión real. |

Coste: una descarga HTTPS comprimida de unos 0,9 MB, solo al pulsar «Buscar actualizaciones» o al activarla. Tarda menos de 1 s y no deja procesos residentes. Ninguno de los datos sale del equipo: la lista de paquetes se compara localmente.
