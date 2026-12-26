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

- `main` es el estado estable. Commits atómicos. Quien no tenga el
  [permiso fijo](#permiso-fijo-de-claude) no hace `git push`, fusión ni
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

## Permiso fijo de Claude

Dilan lo autorizó el 2026-12-26 para este repositorio y su portátil. Claude, en
una sesión local, puede sin preguntar:

- hacer commit y `git push` a `main` del trabajo encargado, con las pruebas del
  cambio en verde;
- si cambia el runtime instalado, instalarlo con `cortetsu install` y adoptarlo (`hyprctl reload` y
  `cortetsu shell restart`).

Para instalar se tiene que cumplir todo:

1. La CI está en verde para el commit que se instala, y el árbol no tiene otros
   cambios en `cortetsu/`, `config/`, `dotfiles/` ni `scripts/`.
2. Hay una generación anterior a la que volver con `cortetsu rollback`.
3. `hyprctl locked` dice `false`, y `hyprctl clients -j` no muestra ventanas
   `steam_app_*` ni a pantalla completa. Si no, se deja sin instalar y se dice.
4. Después, `cortetsu verify` pasa y el registro del shell no trae errores
   nuevos. Si falla, se vuelve a la generación anterior y se cuenta.

Al terminar, Claude dice qué instaló y cómo revertirlo. Sigue haciendo falta
preguntar para escribir en cuentas de Dilan, borrar datos, publicar una versión (incluido
tocar `publish-cortetsu-v2.0.0.yml`, que la publica con el push), reescribir la historia de Git, desactivar una protección y reiniciar o apagar el
equipo.

## Reglas para agentes

Estas reglas son el contrato del repositorio para asistentes de código. El
[AGENTS.md](../AGENTS.md) de la raíz solo enruta hacia la documentación y no
repite estas reglas; no hay otros archivos de instrucciones en el repositorio.

- Responder y documentar en español; conservar identificadores y citas.
- En la sesión real, `hyprctl clients -j` sin `-a` ni `all`: con una ventana oculta
  (Steam en la bandeja) esa consulta tumbó Hyprland 0.57.2 y cerró la sesión.
- Comprobar el estado real (rama, HEAD, diff, generación instalada) antes de
  afirmar nada, y no declarar `DONE` sin evidencia
  ([estados](TESTING.md#estados-de-certificación)).
- Conservar cambios ajenos: no añadir al commit los archivos de
  `.codebase-memory/` ni nada fuera de la tarea.
- Seguir las reglas de sesión real de arriba sin excepción.
- Al terminar una misión, actualizar [CONTINUATION.md](CONTINUATION.md) en
  lugar de añadir un informe nuevo en la raíz de `docs/`.
