# Desarrollo y contribución

Cómo trabajar en el repositorio. Pruebas y CI: [TESTING.md](TESTING.md).
Arquitectura: [ARCHITECTURE.md](ARCHITECTURE.md). Instalación y rollback:
[RUNTIME.md](RUNTIME.md).

## Preparar el entorno

Dependencias por grupos en `packages/arch.toml` (Rust, Go, Hyprland,
Quickshell, Qt 6); `cortetsu doctor` informa lo que falta.

```bash
scripts/build-native.sh     # compila los crates Rust y el coordinador Go; no instala
cortetsu test               # regresiones locales
cortetsu install            # solo cuando el cambio afecta al runtime instalado
```

Una generación de prueba sin promoverla:
`STAGED=$(cortetsu/bin/build-runtime.sh --stage)` y
`scripts/verification/build-regressions.sh "$STAGED"`.

## Reglas de trabajo

- `main` es el estado estable. Commits atómicos; nada de `git push`, fusión o
  despliegue sin autorización expresa de Dilan.
- No editar `/etc/xdg/quickshell/caelestia` ni una generación construida: se
  corrige el checkout y se reconstruye.
- Un cambio de código lleva su prueba de regresión, que falla sin el arreglo,
  registrada en una suite ([TESTING.md](TESTING.md#registro-de-comprobaciones)).
- Los procesos que inicia el QML se declaran en
  `cortetsu/desktop-runtime-rs/src/startup-components.json` con su marcador
  `// startup inventory:` en el QML; `test-startup-inventory.py` lo exige.
- `CortetsuDesign.qml` se genera desde `cortetsu/platform-rs`
  (`cortetsu theme compile`); se edita la plantilla, no el archivo generado.
- Solo documentación, pruebas o CI: no reinstalar.

## Sesión real

El portátil es también el equipo de uso diario de Dilan.

- Nunca inyectar teclas en la sesión real; cerrar superficies por IPC.
- Nada que mate procesos fuera de un namespace aislado o de un Hyprland
  anidado (`nested-regressions.py`).
- La QA física se hace en un espacio vacío, sin capturar ventanas personales;
  se aborta si Dilan vuelve a usar el equipo. Lo que ya está verificado
  físicamente consta en [CONTINUATION.md](CONTINUATION.md) y no se repite.

## Documentación

Una fuente por tema, listada en el [índice](README.md). Al cambiar algo:

1. Actualizar el documento del tema, no crear otro paralelo.
2. Estado, pendientes y siguiente misión van solo en
   [CONTINUATION.md](CONTINUATION.md); las narrativas de sesión y los informes
   cerrados, en [history/](history/).
3. Los documentos generados (`scripts/features/INDEX.md`, [IPC.md](IPC.md),
   [qml-inventory.md](architecture/qml-inventory.md)) se regeneran con su script,
   nunca a mano.
4. `python3 scripts/verification/check-docs.py` debe pasar antes de commitear;
   CI lo ejecuta.
5. Una decisión de arquitectura nueva es un ADR en `architecture/`; si sustituye
   a otro, el anterior cambia su estado a «Superseded por ADR-NNN».

## Reglas para agentes

Estas reglas son el contrato del repositorio para asistentes de código. El
[AGENTS.md](../AGENTS.md) de la raíz solo enruta hacia la documentación y no
repite estas reglas; no hay otros archivos de instrucciones en el repositorio.

- Responder y documentar en español; conservar identificadores y citas.
- Comprobar el estado real (rama, HEAD, diff, generación instalada) antes de
  afirmar nada, y no declarar `DONE` sin evidencia
  ([estados](TESTING.md#estados-de-certificación)).
- Conservar cambios ajenos: no añadir al commit los archivos de
  `.codebase-memory/` ni nada fuera de la tarea.
- Seguir las reglas de sesión real de arriba sin excepción.
- Al terminar una misión, actualizar [CONTINUATION.md](CONTINUATION.md) en
  lugar de añadir un informe nuevo en la raíz de `docs/`.
