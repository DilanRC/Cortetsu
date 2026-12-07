# Cortetsu

> Dotfiles personal para CachyOS/Arch: Hyprland, Quickshell, Qt 6/QML y un escritorio rápido, reversible y visualmente coherente.

**Cortetsu** combina Cortés con *tetsu* (鉄, hierro/acero): una identidad propia inspirada en disciplina samurái, tinta sumi, acero ennegrecido, índigo y bermellón. La referencia es estética y de producto; no depende de la identidad de ningún shell upstream.

## Qué es

Una plataforma de dotfiles que construye el escritorio como un sistema versionado:

1. **shell runtime**: generación inmutable de Quickshell;
2. **dotfiles runtime**: configuración de usuario inmutable y hasheada;
3. **helpers runtime**: generación inmutable de ejecutables Rust/Go y launchers;
4. **system generation**: fija shell, dotfiles y helpers con manifiestos y hashes;
5. **profile**: selección declarativa de capacidades y paquetes;
6. **doctor**: comprobación del sistema antes de asumir que una función existe.

`cortetsu rollback` restaura shell, dotfiles y helpers de la generación anterior. El instalador, su recuperación y los helpers de primera parte no requieren Python. El coordinador Go observa la sesión; cada dominio de automatización requiere activación expresa.

## Principios

- cero escrituras sobre el runtime del paquete en `/etc`;
- generaciones de usuario inmutables con `current`, `previous` y rollback verificable;
- archivos preexistentes respaldados antes de ser adoptados;
- namespace activo exclusivamente `cortetsu-*` / `CORTETSU_*`;
- nada de `sh -c` en QML;
- paneles ocultos sin polling continuo;
- procesos y telemetría compartidos en vez de duplicados por vista;
- secretos fuera del repositorio mediante Secret Service;
- cambios críticos con staging, hashes, pruebas y verificación real;
- historial anterior preservado sólo como procedencia, nunca como dependencia activa.

## Stack

- CachyOS / Arch Linux, Hyprland con configuración Lua;
- Quickshell 0.3.x sobre Qt 6 / QML para la interfaz;
- Rust para CLI, estado, helpers y recuperación; Go para coordinación y políticas;
- PipeWire/WirePlumber, NetworkManager, UPower y systemd --user para integración del sistema.

Cortetsu se distribuye bajo GPL-3.0-or-later. Unos pocos archivos derivan de Caelestia Shell `v2.4.0` y conservan su licencia GPL-3.0-only con cabecera SPDX; la lista exacta y las bibliotecas de terceros están en [docs/PROVENANCE.md](docs/PROVENANCE.md). El shell no depende de ningún paquete de Caelestia: el constructor compone el runtime solo desde este repositorio.

## Superficies

- Bottom Hub: dock/taskbar contextual por monitor, en 8 anclajes ([BOTTOM-HUB.md](docs/BOTTOM-HUB.md));
- Overview: ventanas y espacios con vistas previas;
- Ajustes (`Super+I`): [SETTINGS.md](docs/SETTINGS.md);
- Orbital: fondos estáticos y animados de Steam con un supervisor Rust por monitor ([ORBITAL.md](docs/roadmap/cortetsu-3.0/ORBITAL.md));
- Contextos: Universidad, Desarrollo, Gaming, Batería y los propios ([CONTEXTS.md](docs/CONTEXTS.md));
- Hardware Center, Display Manager, Launcher, notificaciones, Clipboard, calendario y Pomodoro.

## Uso

```bash
cortetsu install    # compila y promueve una generación; no reinicia el shell
cortetsu verify
cortetsu rollback
cortetsu test       # regresiones locales
cortetsu help
```

Instalación, adopción, rollback y recolección: [docs/RUNTIME.md](docs/RUNTIME.md).

## Documentación

- [Índice de documentación](docs/README.md): una fuente por tema.
- [Estado y continuidad](docs/CONTINUATION.md): generación instalada, pendientes y siguiente misión.
- [Hoja de ruta](docs/ROADMAP.md).
- [Desarrollo y contribución](docs/DEVELOPMENT.md), incluidas las reglas para agentes.
- [Pruebas, CI y certificación](docs/TESTING.md).
- [Procedencia](docs/PROVENANCE.md) e [historial](docs/history/).
