# Cortetsu 7.0: un escritorio que se explica y se deshace

Misión abierta el 2026-12-31 con el plan maestro de Dilan (14 fases, P00 a P13). Aquí
está qué se hizo, con qué prueba y qué quedó fuera. Lo que no aparece como hecho no lo
está.

| Fase | Qué cambia para quien lo usa | Estado |
| --- | --- | --- |
| P00 Punto de partida | Inventario de ejecución, mapa de responsabilidades y rollback que rechaza una reserva sin metadatos | Hecho |
| P01 Privacidad y batería | Cada petición de compartir pantalla pregunta; la batería se relee antes de dormir | Hecho |
| P02 Estados reales | Modo juego, Wi-Fi, tráfico y ventanas dicen lo que hay, no lo que se pidió | Hecho |
| P03 Contrato común | Mismas palabras para lecturas y peticiones en Juego y Wi-Fi ([ADR-012](../../architecture/adr-012-reading-contract.md)) | Hecho |
| P04 Trabajo por demanda | Censo de repeticiones, consumidores idempotentes y «Diagnóstico de Cortetsu» | Hecho |
| P05 Lenguaje visual | Las marcas de peligro se leen sobre cristal en los 16 temas; diez cambios seguidos no dejan nada abierto | Hecho |
| P06 Escenas | El escritorio de cada pantalla se guarda, se prueba, se deshace y se comparte ([SCENES.md](../../SCENES.md)) | Hecho |
| P07 Encontrar y retomar | El lanzador entiende «batería», «monitor» o «por qué», no cambia la fila elegida y dice qué abriría un proyecto antes de abrirlo ([LAUNCHER_MIGRATION.md](../../LAUNCHER_MIGRATION.md)) | Hecho |
| P08 Reglas y motivos | Reglas que se prueban sin cambiar nada, quién manda en cada ajuste e historial que se borra ([RULES.md](../../RULES.md)) | Hecho |
| P09 Hardware y audio | Qué puede hacer el equipo y qué falta, unidades que no se confunden al cambiarlas, salida de audio por aplicación y partidas que solo se comparan si se jugaron igual ([HARDWARE_CENTER.md](../../HARDWARE_CENTER.md)) | Hecho |
| P10 Fondos y capturas | Quién eligió el fondo, listas por escena, el clima respeta lo que eliges, todas las causas de pausa a la vez y grabaciones cortadas que se dicen ([WALLPAPER_MANAGER.md](../../WALLPAPER_MANAGER.md)) | Hecho |
| P11 Integraciones y privacidad | Una página con lo que se guarda, se oculta y se permite, portapapeles que se pausa y caduca, el Centro dice qué está probado y PhoneBox se queda como está ([PRIVACY.md](../../PRIVACY.md)) | Hecho |
| P12 Laboratorios | Cuatro hipótesis decididas con datos, ninguna adoptada, y el resto sin evaluar ni código dentro ([LABORATORIOS.md](LABORATORIOS.md)) | Hecho |
| P13 Entrega | Validación sobre un solo corte, comparación con la versión anterior, ensayo de vuelta e instalación ([ENTREGA.md](ENTREGA.md)) | Hecho; faltan las comprobaciones con hardware real |
