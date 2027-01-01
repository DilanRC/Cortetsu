# Documentación de Cortetsu

Una fuente por tema. Lo que no está aquí es histórico ([history/](history/)) o
evidencia de una entrega cerrada.

## Empezar

| Tema | Documento |
| --- | --- |
| Qué es Cortetsu | [README](../README.md) |
| Estado, generación instalada, pendientes y siguiente misión | [CONTINUATION.md](CONTINUATION.md) |
| Hoja de ruta | [ROADMAP.md](ROADMAP.md) |
| Cortetsu 4.0: plan, fases e integraciones | [roadmap/4.0-borrador/README.md](roadmap/4.0-borrador/README.md) |
| Temas 2.0: doce temas nuevos e iconos | [roadmap/temas-2.0/README.md](roadmap/temas-2.0/README.md) |
| Cortetsu 5.0: fases y estado | [roadmap/5.0-borrador/README.md](roadmap/5.0-borrador/README.md) |
| Cortetsu 7.0: fases y estado | [roadmap/7.0/README.md](roadmap/7.0/README.md) |
| Cortetsu 7.1: fases, decisiones e informe | [roadmap/7.1/README.md](roadmap/7.1/README.md), [INFORME.md](roadmap/7.1/INFORME.md) |
| Cortetsu 7.2: fases, decisiones, medidas e informe | [roadmap/7.2/README.md](roadmap/7.2/README.md), [INFORME.md](roadmap/7.2/INFORME.md) |
| Entrada para agentes (solo enruta) | [AGENTS.md](../AGENTS.md) |
| Desarrollo, contribución y reglas para agentes | [DEVELOPMENT.md](DEVELOPMENT.md) |
| Pruebas, CI, registro de comprobaciones y certificación | [TESTING.md](TESTING.md), [registro generado](../scripts/features/INDEX.md) |

## Arquitectura

| Tema | Documento |
| --- | --- |
| Arquitectura vigente del shell | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Dirección de producto | [CORTETSU_ARCHITECTURE.md](CORTETSU_ARCHITECTURE.md), [PRODUCT.md](../PRODUCT.md) |
| Runtime nativo Rust/Go (contrato, schema 2) | [migration/NATIVE-RUNTIME.md](migration/NATIVE-RUNTIME.md) |
| Decisiones | [ADR-006](architecture/adr-006-hypr-screens-adapters.md), [ADR-007](architecture/adr-007-cortetsu-ipc-socket.md), [ADR-008](architecture/adr-008-premium-sobria.md), [ADR-009](architecture/adr-009-hyprland-reads-shell-preferences.md), [ADR-010](architecture/adr-010-per-screen-preferences.md), [ADR-011](architecture/adr-011-signal-helper.md), [ADR-012](architecture/adr-012-reading-contract.md) |
| Estado de superficies, propiedad de pantallas | [qml-surface-inventory.md](architecture/qml-surface-inventory.md), [SCREEN_STATE_MIGRATION.md](SCREEN_STATE_MIGRATION.md) |
| Quién escribe y confirma cada ajuste | [responsibility-map.md](architecture/responsibility-map.md) |
| Trabajo que el shell repite (generado) | [work-census.md](architecture/work-census.md) |
| Inventario QML (generado) | [qml-inventory.md](architecture/qml-inventory.md) |
| IPC del shell (generado) | [IPC.md](IPC.md) |
| Deuda de parches upstream | [patch-debt-status.md](architecture/patch-debt-status.md) |
| Rendimiento | [PERFORMANCE.md](PERFORMANCE.md), [línea base](PERFORMANCE_BASELINE_2026-09-04.md), [comparación con Caelestia](roadmap/caelestia-comparativa.md) |

## Instalar, configurar y operar

| Tema | Documento |
| --- | --- |
| Generaciones, instalación, adopción, rollback, recolección | [RUNTIME.md](RUNTIME.md) |
| Plataforma de dotfiles y perfiles | [DOTFILES_PLATFORM.md](DOTFILES_PLATFORM.md) |
| Importadores | [HYPRLAND_IMPORT.md](HYPRLAND_IMPORT.md), [FISH_IMPORT.md](FISH_IMPORT.md), [DESKTOP_IMPORT.md](DESKTOP_IMPORT.md) |
| Atajos | [KEYBINDS.md](KEYBINDS.md), [UTILITY-SHORTCUTS.md](UTILITY-SHORTCUTS.md), [SWITCHER.md](SWITCHER.md) (Alt+Tab) |
| Tema, colores e identidad | [THEMING.md](THEMING.md), [IDENTITY.md](IDENTITY.md) |
| Energía, inactividad, modo juego | [POWER_AND_IDLE.md](POWER_AND_IDLE.md), [GAME_MODE.md](GAME_MODE.md) |
| Tus scripts en los eventos del escritorio | [HOOKS.md](HOOKS.md) |
| Polkit, secretos, compartir pantalla, selector de archivos | [POLKIT.md](POLKIT.md), [SECRET-PROMPTS.md](SECRET-PROMPTS.md), [SCREENSHARE.md](SCREENSHARE.md), [FILE_CHOOSER.md](FILE_CHOOSER.md) |
| QA física en el portátil | [PHYSICAL_QA.md](PHYSICAL_QA.md) |
| Agent Realms (`cortetsu realm`) | [AGENT_REALMS.md](AGENT_REALMS.md), [agent-realms/](../agent-realms/README.md) |

## Superficies y componentes

| Superficie | Documento |
| --- | --- |
| Hub | [BOTTOM-HUB.md](BOTTOM-HUB.md) |
| Escenas: widgets y Hub por pantalla | [SCENES.md](SCENES.md) |
| Reglas, «¿Por qué está así?» e historial | [RULES.md](RULES.md) |
| Ajustes | [SETTINGS.md](SETTINGS.md), [matriz Settings 2.0](roadmap/settings-2.0/MATRIZ_COMPARATIVA.md) |
| Orbital (fondos) | [ORBITAL.md](roadmap/cortetsu-3.0/ORBITAL.md), [contrato](roadmap/cortetsu-3.0/ORBITAL_CONTRATO.md), [motores](roadmap/cortetsu-3.0/ORBITAL_MOTORES.md), [estado 2.0](roadmap/orbital-2.0/ESTADO.md), [rendimiento](roadmap/orbital-2.0/RENDIMIENTO.md) |
| Wallpaper Manager y Wall Utility | [WALLPAPER_MANAGER.md](WALLPAPER_MANAGER.md) |
| Contextos | [CONTEXTS.md](CONTEXTS.md) |
| Privacidad, pausa y caducidad del portapapeles | [PRIVACY.md](PRIVACY.md) |
| Notificaciones | [NOTIFICATIONS.md](NOTIFICATIONS.md) |
| Centro de Integraciones | [INTEGRATIONS_CENTER.md](INTEGRATIONS_CENTER.md) |
| Launcher | [LAUNCHER_MIGRATION.md](LAUNCHER_MIGRATION.md) |
| Hardware Center | [HARDWARE_CENTER.md](HARDWARE_CENTER.md) |
| Display Manager | [DISPLAY_MANAGER.md](DISPLAY_MANAGER.md) |
| Conectividad (Wi-Fi, Bluetooth) | [connectivity/ARCHITECTURE.md](connectivity/ARCHITECTURE.md), [validación](connectivity/VALIDATION.md) |
| Teclados | [KEYBOARDS.md](KEYBOARDS.md) |
| Audio y ecualizador | [AUDIO_EQ.md](AUDIO_EQ.md) |
| Calendario, regional, portapapeles | [CALENDAR.md](CALENDAR.md), [REGIONAL.md](REGIONAL.md), [CLIPBOARD_QML.md](CLIPBOARD_QML.md) |

## Diseño

| Tema | Documento |
| --- | --- |
| Sistema de diseño: tokens, componentes y reglas. **Única fuente** | [DESIGN.md](../DESIGN.md) |
| Auditoría, investigación y recorridos medidos | [AUDITORIA-2026-12-24.md](design/AUDITORIA-2026-12-24.md) |
| Decisiones y referencias de diseño 3.0 | [DECISIONES_DISENO.md](roadmap/cortetsu-3.0/DECISIONES_DISENO.md), [referencias](roadmap/cortetsu-3.0/REFERENCIAS_END4_CAELESTIA_NEBULA.md) |

## Historia y migraciones

| Tema | Documento |
| --- | --- |
| Procedencia y licencias | [PROVENANCE.md](PROVENANCE.md) |
| Versiones publicadas | [v2.0.0](releases/v2.0.0.md), [v2.1.0](releases/v2.1.0.md) |
| Migración al runtime nativo (2.0) | [STATUS-2026-10-22.md](migration/STATUS-2026-10-22.md), [IMPLEMENTATION](migration/IMPLEMENTATION-2026-10-22.md), [RC F10–F11](migration/RC-2.0-F10-F11.md), [estabilización](migration/stabilization/README.md), fases `migration/F*` |
| Cierre de Cortetsu 3.0, sesiones y planes | [history/cortetsu-3.0/](history/cortetsu-3.0/), [history/plans/](history/plans/) |
| Informes de QA y validación cerrados | [history/reports/](history/reports/) |
| Documentos de diseño anteriores a 2026-12-24 | [history/design/](history/design/) |
| Caelestia y CaeRice | [history/caelestia/](history/caelestia/), [MIGRATION_FROM_CAERICE.md](history/MIGRATION_FROM_CAERICE.md) |
