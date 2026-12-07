# Procedencia y atribución

Cortetsu combina trabajo propio, adaptación del shell base e ideas estudiadas en otros dotfiles. Este registro evita perder la procedencia durante refactors y migraciones.

## Identidad Cortetsu

- autor y propietario: Dilan Rodríguez Cortés;
- nombre: marca inventada a partir de `Cortés` + *tetsu* (鉄, hierro);
- función: identidad independiente para el dotfiles y la plataforma de escritorio;
- relación con upstreams: técnica, no nominal.

## Caelestia

- repositorio: `caelestia-dots/shell`, tag `v2.4.0`, commit `24aa15eefdb146350d2548c0a015b04eddbd1008`;
- licencia observada: GPL-3.0 (ADR-L1: los derivados quedan GPL-3.0-only);
- función histórica: base del shell durante la transición a Cortetsu;
- estado: el antiguo árbol vendorizado (directorio `base` bajo `cortetsu`) se retiró el 2026-12-06. Ningún paquete ni checkout de Caelestia participa en la construcción del runtime.

Los archivos que siguen conservan código de esa revisión. Llevan la cabecera `SPDX-License-Identifier: GPL-3.0-only` (los de texto) y viven en la misma ruta del runtime que tenían en ese árbol. «Líneas distintas» cuenta las líneas `<`/`>` de `diff` contra la revisión fijada, medido al retirarse `base/`.

| Archivo | Tipo | Líneas distintas |
|---|---|---|
| `cortetsu/modules/bar/popouts/Content.qml` | adaptation | 116 |
| `cortetsu/modules/bar/popouts/PopoutState.qml` | adaptation | 11 |
| `cortetsu/modules/bar/popouts/kblayout/KbLayoutModel.qml` | adaptation | 5 |
| `cortetsu/modules/lock/Pam.qml` | adaptation | 61 |
| `cortetsu/services/VPN.qml` | adaptation | 71 |
| `cortetsu/utils/Searcher.qml` | vendor | 0 |
| `cortetsu/utils/Strings.qml` | vendor | 0 |
| `cortetsu/assets/wrap_term_launch.sh` | adaptation | 2 |
| `cortetsu/assets/pam.d/passwd` | adaptation | 4 |
| `cortetsu/assets/pam.d/fprint`, `howdy` | vendor | 0 |
| `cortetsu/assets/dino.png` (estado vacío de notificaciones) | vendor | 0 |
| `cortetsu/assets/wallpaper.webp` (fondo de reserva) | vendor | 0 |

`cortetsu/modules/bar/SystemTrayIdentity.js` vivía bajo `base/` pero no existe en la revisión upstream: es código propio. `assets/logo.svg` no tenía consumidores y se eliminó.

Los archivos de Caelestia no deben presentarse como código original de Cortetsu. Para dejar de depender de ellos hay que reescribirlos (tipo `behaviour`), no renombrarlos.

## Bibliotecas JavaScript de terceros

Llegaron con la base de Caelestia y se conservan intactas, con su aviso de licencia en la cabecera:

| Archivo | Origen | Licencia |
|---|---|---|
| `cortetsu/utils/scripts/fzf.js` | `ajitid/fzf-for-js` | BSD-3-Clause |
| `cortetsu/utils/scripts/fuzzysort.js` | `farzher/fuzzysort` | MIT |

## uthman_dotfiles

- repositorio: `codetesla51/uthman_dotfiles`;
- función: referencia de producto y prototipos Quickshell;
- componentes estudiados o usados como inspiración:
  - `StatusPill.qml`;
  - `ClipboardPanel.qml`;
  - `SystemMonitor.qml`;
  - `BatteryPanel.qml`;
  - `KeybindsPanel.qml`;
  - patrón de temas dinámicos y panel de control.

### Estado de los portes

| Familia Cortetsu | Fuente conceptual | Tipo de adaptación |
|---|---|---|
| Status Pill | `StatusPill.qml` | reescritura para servicios, tokens e iconos del shell base |
| Clipboard | `ClipboardPanel.qml` | flujo funcional reescrito sobre Clipse, FileView y ContentWindow |
| Hardware Center | `SystemMonitor.qml`, `BatteryPanel.qml`, `KeybindsPanel.qml` | inspiración y expansión en subsistema multipágina |
| futuro Control Center | panel web y módulos de Uthman | referencia de alcance; no porte directo |

Los nuevos portes deben registrar el commit fuente exacto antes de copiar o adaptar código sustancial.

## Reglas para futuras incorporaciones

Cada incorporación debe documentar:

```text
source_repository
source_commit
source_path
license_observed
files_or_behaviour_adapted
destination_paths
adaptation_type
```

Tipos permitidos:

- `idea`: sólo se adopta el concepto;
- `behaviour`: se reproduce el comportamiento con implementación propia;
- `adaptation`: se transforma código identificable;
- `vendor`: se conserva código externo casi intacto.

Las adaptaciones y vendors requieren revisar la licencia de la revisión exacta y conservar los avisos aplicables. Ante una licencia ausente o ambigua, no se debe copiar código nuevo hasta resolver la procedencia.

## Código propio

Se consideran áreas desarrolladas específicamente para el proyecto, sin perjuicio de las APIs y componentes base usados:

- infraestructura de patches, preflight, normalizadores y validadores semánticos;
- Display Manager transaccional;
- Wallpaper Manager orbital y su modelo determinístico;
- integración multipantalla del Bottom Hub;
- helpers de telemetría, energía y persistencia;
- reconciliación y recuperación del runtime;
- futura capa de perfiles, generaciones, acciones y escenas de Cortetsu.

El repositorio se distribuye bajo GPL-3.0-or-later (`LICENSE`). Las incorporaciones GPL-3.0-only conservan esa licencia en sus archivos con la cabecera SPDX. El código GPL-2.0-only es incompatible y solo admite el tipo `idea` o `behaviour`. Este documento no sustituye los avisos de licencia de cada dependencia.
