# Entrega de 7.0

Qué lleva, qué datos toca, cómo se comprobó y cómo se vuelve. Los resultados de
las comprobaciones están al final, por corte.

## Qué está activo

| Estado | Piezas |
| --- | --- |
| Activo al actualizar | Permiso de compartir pantalla en cada petición, relectura de la batería antes de dormir, estado real de Gaming, red y ventanas, diagnóstico de Cortetsu, mapa de lo que puede hacer el equipo, «¿Por qué está así?», página de Privacidad, causas de pausa de los fondos |
| Disponible, vacío hasta que lo uses | Escenas, reglas, listas de fondos, etiquetas, salida de audio por aplicación, caducidad y exclusiones del portapapeles |
| Apagado de serie | Las integraciones, el resumen de partida y el fondo según el clima, igual que antes |
| Desde el siguiente inicio de sesión | La pausa del portapapeles |
| Aplazado | Lo de [LABORATORIOS.md](LABORATORIOS.md), PhoneBox a medida y el historial de decisiones en disco |

## Datos

| Archivo | Fase | Una versión anterior |
| --- | --- | --- |
| `~/.config/cortetsu/preferences.json` | P06, P10 | Lo lee. Al guardar quita lo que no conoce: la lista de fondos y el orden de las islas por pantalla |
| `~/.config/cortetsu/scenes.json` | P06 | No lo toca |
| `~/.config/cortetsu/rules.json` | P08 | No lo toca |
| `~/.local/state/cortetsu/contexts.json` | P06, P09, P11 | Lo lee. Pierde la escena y la salida de un contexto si lo guarda, y no apaga «Modo privado» si lo encendió Presentación |
| `~/.local/state/cortetsu/wallpaper/choice.json` y `lists.json` | P10 | No los toca |
| `~/.local/state/cortetsu/clipboard/expiry.json` | P11 | No lo toca: lo pendiente de borrar se queda en el historial |

Un archivo dañado o de una versión más nueva se conserva y se dice en Ajustes.

## Volver y avanzar

`python3 scripts/verification/rehearse-rollback.py` hace el recorrido entero con un
HOME desechable y el código de las dos versiones: preferencias de `23ee020d`, 7.0 con
una escena editada, una regla y un contexto activo, vuelta a `23ee020d`, y 7.0 otra vez.
También arranca con la carpeta de configuración sin permiso de escritura. Tema,
favoritos, contextos, escenas y reglas llegan al final. El cambio de generación en sí lo
prueba `scripts/features/test-cortetsu-build.py`.

En el portátil: `cortetsu rollback`, `hyprctl reload`, `cortetsu shell restart`, y cerrar
la sesión para que vuelva a guardarse el portapapeles
([PRIVACY.md](../../PRIVACY.md#revertir)).

## Sin comprobar en el equipo real

Lo que sigue pasa en pruebas aisladas o en un Hyprland anidado. Eso no es una
comprobación física.

| Qué | Hace falta | Qué mirar |
| --- | --- | --- |
| Batería crítica | Bajar del 3 % sin cargador | Un aviso, y dormir una sola vez |
| Escena con un monitor real | HDMI | Aplicar, desenchufar, volver a enchufar y deshacer |
| Salida de audio por aplicación | Dos salidas a la vez | La aplicación suena por la elegida |
| Compartir pantalla | Una llamada en el navegador | Pregunta cada vez, también la segunda |
| Pausa del portapapeles | Entrar de nuevo en la sesión | En pausa no entra nada; al reanudar, sí |
| Juego a pantalla completa | Un juego de Steam | El modo juego dice la verdad y al salir se conserva lo que cambió el juego |
| Expulsar una unidad | Un USB | Nombre correcto y quién la usa |

## Riesgos aceptados

- La caducidad del portapapeles reescribe el historial de `clipse` sin un candado común:
  `clipse` no ofrece ninguno. Una copia hecha en ese mismo instante puede perderse.
- La salida y la escena de un contexto no vuelven si el shell se reinicia con él activo.
- El orden de las islas del Hub se valida en dos sitios (`ScreenPrefs.js` y
  `SceneModel.js`); si cambia una lista hay que cambiar la otra.

## Resultados

Corte `13d75204`, el instalado el 2026-12-31 como `20261231-054915-1677750`.

| Prueba | Resultado |
| --- | --- |
| CI de ese commit | 5 de 5 en verde, con las comprobaciones de Quickshell |
| `static-checks.txt` | 178 pasadas, 0 fallos |
| `nested-regressions.py` | Todas pasan |
| `cortetsu realm qa` | 835 comprobaciones, 0 fallos, 220 capturas, ningún aviso sin clasificar |
| `test-launcher-window-nested.py` | Pasa: primer fotograma a 8 ms (7 antes) y completo a 69 ms (71 antes) |
| `rehearse-rollback.py` | Pasa, de `23ee020d` y vuelta |
| Instalación | `cortetsu verify` PASS; preferencias idénticas antes y después; ningún error de QML en el registro |

La revisión (thermos, un revisor) se hizo sobre el código hasta P11: cinco hallazgos
importantes corregidos, cada uno con su prueba. Los arreglos posteriores no han pasado
por un revisor independiente.

### Frente a la versión anterior

`bench-realm-shells.py` en A-B-A, con `23ee020d` a los dos lados. Medianas.

| | `23ee020d` | 7.0 | `23ee020d` otra vez |
| --- | --- | --- | --- |
| Barra visible (n=7) | 738 ms | 785 ms | 732 ms |
| CPU en los primeros 5 s (n=7) | 1369 ms | 1530 ms | 1351 ms |
| PSS tras arrancar (n=7) | 357 MiB | 372 MiB | 362 MiB |
| CPU en reposo, por minuto (n=3) | 31,7 ms | 30,1 ms | 30,6 ms |
| Despertares por segundo (n=3) | 2,5 | 2,5 | 2,3 |
| PSS en reposo (n=3) | 381 MiB | 383 MiB | 384 MiB |
| PSS tras abrir Ajustes (n=3) | 434 MiB | 448 MiB | 433 MiB |
| CPU por aviso con 1000 guardados (n=2) | 39,3 ms | 40,8 ms | 39,3 ms |

El arranque empeora: la barra tarda unos 50 ms más y los primeros 5 s gastan un 12 % más
de CPU. En reposo y con avisos no hay diferencia fuera del ruido. Quitar del arranque
las reglas, las escenas y la guarda del portapapeles no lo cambia (781 ms con ellas y sin
ellas, n=6), y medido por fases sube poco a poco. La causa exacta no se conoce.
