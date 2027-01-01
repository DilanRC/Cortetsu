# Cortetsu 7.1: lo mismo, más firme y más rápido al arrancar

Misión abierta el 2026-12-31 con el plan maestro de Dilan (14 fases, F00 a F13). Esta
página dice qué cambia. Las pruebas, las medidas y lo que falta están en
[INFORME.md](INFORME.md). Lo descartado, en [DECISIONES.md](DECISIONES.md).

Se instaló el 2026-12-31 como `20261231-212919-698180`, con el código de `711c16ef`.

| Fase | Qué cambia para quien lo usa | Estado |
| --- | --- | --- |
| F00 Referencia | El banco ya no cuenta como cero lo que no pudo leer | Hecho |
| F01 Datos | Una biblioteca de escenas o reglas dañada se recupera en vez de pisarse ([SCENES.md](../../SCENES.md), [RULES.md](../../RULES.md)) | Hecho |
| F02 Portapapeles | Copiar, borrar, fijar y caducar a la vez no pierde nada ([PRIVACY.md](../../PRIVACY.md)) | Hecho; falta verlo al volver a entrar en la sesión |
| F03 Red | El total de tráfico no se inventa mientras una interfaz no se conoce | Hecho |
| F04 Escenas | Una escena está hecha cuando está en el disco, y siempre se puede volver | Hecho; falta con un HDMI real |
| F05 Contextos y reglas | Un contexto se comprueba antes de mover nada y se deshace también tras reiniciar | Hecho |
| F06 Volver atrás | Regresar de una versión anterior devuelve los ajustes que ella no conocía | Hecho |
| F07 Arranque y memoria | Lo que se abre se lee al abrirlo ([PERFORMANCE.md](../../PERFORMANCE.md)) | Hecho |
| F08 Privacidad y sueño | Con la sesión bloqueada no sale ni entra nada privado | Hecho; faltan una llamada real y una batería crítica |
| F09 Diseño y teclado | El peligro se lee en los 16 temas y el teclado no se pierde al borrar una fila | Hecho |
| F10 Encontrar y retomar | «Más» en un Hub estrecho; Intro no abre lo que ocupa el sitio de otra cosa | Hecho |
| F11 Hardware, audio y fondos | Elegir un fondo a mano gana a lo que estaba en camino | Hecho; faltan USB, audio, HDMI y un juego reales |
| F12 Decisiones | Cada tecnología descartada tiene su dato y su condición | Hecho |
| F13 Entrega | Comprobaciones sobre un solo corte, comparación con 7.0 e informe | Hecho, con CI 5 de 5 |
