# Cortetsu 7.2: plan

El encargo completo es el plan maestro de Dilan del 2027-01-01 (69 tareas, 55 pasos). No se
copia aquí: lo que pide cada requisito, su prueba y su estado están en
[MATRIZ.md](MATRIZ.md). Esta página da el orden y de qué depende cada fase.

| Fase | Qué entrega | Necesita |
| --- | --- | --- |
| F00 Referencia | Un banco que sabe qué árbol midió y cuándo dos medidas se pueden comparar | — |
| F01 Portapapeles | Copiar, borrar y caducar a la vez sin perder nada | F00 |
| F02 Bibliotecas | Escenas y reglas que conservan lo que no entienden | F00 |
| F03 Volver de versión | Una copia privada que se puede releer y de la que se sabe el dueño | F02 |
| F04 Escenas | Recuperarse también de dos cortes seguidos | F02, F03 |
| F05 Contextos | No mover nada sin la vuelta atrás guardada | F04 |
| F06 Lecturas vivas | Red y dispositivos que se van y vuelven sin datos inventados | F00, F05 |
| F07 Hub | Cabe en cualquier pantalla desde unos 340 px | F00 |
| F08 Diseño y movimiento | Texto legible sobre cualquier fondo y animaciones que se pueden cortar | F07 |
| F09 Búsqueda y Centro | Intro solo abre lo que se ve | F07, F08 |
| F10 Privacidad y energía | Grabar, compartir y bloquear sin restos | F00, F08 |
| F11 Juegos, audio y fondos | Vídeo sin destello negro; búsquedas que no se pisan | F06, F08, F10 |
| F12 Rendimiento | Medir contra 7.1 y quedarse solo con lo que mejora | F00 a F11 |
| F13 Entrega | Un solo corte probado, publicado, instalado y con vuelta atrás | Todas |

Cada fase se cierra con una prueba que falla sin el cambio, su fila en la matriz y su commit.
Cómo volver de cada una está en la matriz, columna de reversión.
