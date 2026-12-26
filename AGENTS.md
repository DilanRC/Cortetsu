# Cortetsu: entrada para agentes

Escritorio Hyprland/Quickshell con runtime nativo Rust y Go. Este archivo solo
enruta: el contenido vive en `docs/`. Una fuente por tema.

## Dónde estoy

- Repositorio de Dilan. Rama estable: `main`. Idioma de trabajo: español.
- Estado, generación instalada y pendientes: [docs/CONTINUATION.md](docs/CONTINUATION.md).
- Qué viene y qué queda fuera: [docs/ROADMAP.md](docs/ROADMAP.md).
- Índice de toda la documentación: [docs/README.md](docs/README.md).

## Adónde voy según la tarea

| Tarea | Lee |
| --- | --- |
| Cambiar código o abrir una contribución | [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) |
| Pruebas, CI y estados `DONE` | [docs/TESTING.md](docs/TESTING.md) |
| Instalar, verificar o revertir una generación | [docs/RUNTIME.md](docs/RUNTIME.md) |
| Entender la arquitectura | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Plan 4.0, fases e integraciones | [docs/roadmap/4.0-borrador/README.md](docs/roadmap/4.0-borrador/README.md) |
| QA física en el portátil | [docs/PHYSICAL_QA.md](docs/PHYSICAL_QA.md) |
| Una superficie concreta (Hub, Ajustes, Orbital, launcher) | tabla «Superficies y componentes» de [docs/README.md](docs/README.md) |

## Reglas

Las reglas para agentes y las de la sesión real son las de
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md#reglas-para-agentes). No se copian
aquí. Dos recordatorios: Claude puede publicar en `main` e instalar sin preguntar
solo con las condiciones del
[permiso fijo](docs/DEVELOPMENT.md#permiso-fijo-de-claude), y nadie toca
`.codebase-memory/`.

## Estructura

| Carpeta | Contenido |
| --- | --- |
| `cortetsu/` | Shell QML, servicios y crates Rust/Go |
| `docs/` | Documentación vigente; lo cerrado está en `docs/history/` y `docs/evidence/` |
| `scripts/` | Verificación, integración y pruebas (`scripts/verification/check-docs.py` es el gate de documentación) |
| `config/`, `dotfiles/`, `profiles/`, `packages/` | Configuración, dotfiles, perfiles y dependencias |
| `agent-realms/` | Realms de agentes ([AGENT_REALMS.md](docs/AGENT_REALMS.md)) |
