# Cortetsu 6.0: rápido, con voz y con mano propia

Misión abierta el 2026-12-25. Dilan pidió en un solo mensaje iconos únicos por tema,
velocidad, arreglar la grabación, un aviso de audio mejor, widgets y barras de audio
más avanzados, gestos editables, energía en juegos, mejor transparencia, una isla con
lo que suena, hablar con Claude sin abrir la aplicación, capturas como las de
Caelestia y limpiar el portátil. Este es el encargo detallado.

## De dónde sale

Visto o medido el 2026-12-25 sobre `9ab21e73`:

| Hallazgo | Evidencia |
| --- | --- |
| El botón de grabar relee el estado a los 300 ms y el grabador lo escribe pasado 1 s: graba y el botón sigue diciendo «Grabar» | `CortetsuRecorder.qml`, `recorder.rs` |
| Una grabación iniciada con el atajo no aparece nunca en el Hub, y el atajo no la detiene | `keybinds.lua`, prueba nueva |
| `ydotool` agota sus cinco intentos antes de que la sesión tenga permiso sobre `/dev/uinput` | `journalctl`, `Linger=yes` |
| Detrás del Centro de hardware se lee la ventana de abajo sin desenfocar | Captura de Dilan |
| El visualizador pinta un rectángulo por barra: 6 s de CPU por minuto con 60 barras | `Visualiser.qml` |
| El aviso de lo que suena es un texto con una nota, sin carátula ni controles, apagado de serie | `Players.qml` |
| Los gestos están escritos a mano en `gestures.lua`: cuatro, sin editor | `gestures.lua`, `docs/KEYBINDS.md` |
| Anotar una captura abre otra aplicación (`swappy`) | `AreaPicker.qml` |
| 33 worktrees de agentes, 109 GB, todos ya en `main` | `git worktree list` |
| `plocate-updatedb` ocupa el disco 4 min 15 s tras arrancar y Docker retrasa 14 s el arranque | `systemd-analyze blame` |

Referencias miradas: Caelestia 2.6 y su PR 2296 (selector y anotaciones), end-4,
Noctalia, DankMaterialShell, HyDE y Ambxst; en el Workshop, los fondos sensibles al
audio con más suscriptores: Perfect Wallpaper, Customizable Module Visualizer, Audio
Visualizer, Simplistic Audio Visualizer, Audio Visualizer Bass Clock y Monstercat
Audio Visualizer. De ellos se toma la idea, no el código ni el arte.

## Olas

Cada ola se publica sola, con la CI en verde, y cada punto lleva una prueba que falla
sin el cambio.

1. **Lo que falla.** Grabación con un solo estado para botón, lanzador y atajo; el
   atajo alterna; un fallo dice su motivo. `ydotool` espera a la sesión.
2. **Transparencia.** Nada legible detrás de un panel: desenfoque en todas las capas de
   Cortetsu y un mínimo de opacidad donde el compositor no desenfoca.
3. **Isla de sonido.** Una isla del Hub con carátula, título y espectro mientras hay
   algo que suena o está en pausa. Clic: pausa. Rueda: pista. Clic derecho: el panel
   completo. Al cambiar de pista se despliega unos segundos: ese es el aviso nuevo.
   El aviso emergente opcional lleva la carátula.
4. **Visualizador.** Seis formas: barras, espejo, onda, puntos, anillo y horizonte. Las mismas en el
   fondo, en el reproductor y en un widget con la carátula en el centro. Medido con 60
   barras a 30 Hz, un sombreador gasta 25 ms/s de CPU y los rectángulos 28: no compensa
   añadir una dependencia para compilarlo.
5. **Gestos.** Página en Ajustes para añadir, cambiar y quitar gestos de tres, cuatro
   y cinco dedos, con las acciones de Cortetsu y de Hyprland. Se ve la configuración
   antes de aplicarla y se vuelve a la de serie con un botón.
6. **Capturas.** Flecha, línea, rectángulo, elipse, lápiz, marcador, texto, número y
   pixelado sobre la propia captura, con deshacer. `swappy` deja de hacer falta.
7. **Iconos propios.** Un trazado dibujado para Cortetsu y una mano por tema: el mismo
   esqueleto con pincel, puntada, filo o esmalte. Lo que no esté dibujado sigue en
   Material Symbols.
8. **Claude a mano.** Un panel pequeño para preguntar, con la sesión de Claude Code que
   ya existe. Solo conversa: no ejecuta órdenes ni toca archivos.
9. **Juegos y portátil.** Lo que gasta sin verse se para con un juego delante, medido en
   vatios y fotogramas; arranque más corto con lo que Dilan apruebe como administrador.

## Límites

- Nada nuevo corre en reposo. Apagado es cero procesos y cero temporizadores.
- La memoria y los despertares en reposo no suben frente a `451a0b1c`.
- Energía solo con `powerprofilesctl`: ni gobernadores, ni relojes, ni límites de GPU.
- El panel de Claude no envía nada hasta que Dilan escribe y pulsa Intro, y dice qué
  modelo contesta.
- Codex: se guarda en la vault lo que sirve y se borra solo tras confirmarlo Dilan.
- Instalar en la sesión real se pregunta al cerrar.

## Estado

Instalado el 2026-12-25 (`9eee2040`). Queda uso real: gestos con dedos y una partida.

| Ola | Estado |
| --- | --- |
| 1 | Publicada (`56934327`): cuatro pruebas del ayudante y una del shell; `ydotool` activo |
| 2 | Publicada: desenfoque por zonas y opacidad mínima por tema, vista en un realm sobre texto |
| 3 y 4 | Publicadas: isla, reproductor, seis formas y widget, vistos en un realm con música de prueba |
| Gestos | Publicados (`7d3bae17`): se eligen en Ajustes. El 2026-12-25 los de serie respondieron en la sesión real a un touchpad virtual (`uinput`): escritorio, espacio especial y menú de sesión. Sin probar con dedos reales |
| Capturas | Publicadas: dibujar, señalar y tapar antes de guardar, exactas a escala 1,25. En 4K, sin aceleración gráfica: 21 ms por movimiento del trazo y 0,85 s en guardar |
| Lanzador | Publicado: orden por parecido, acentos, iniciales y aproximación real |
| Claude | Publicado: panel con `SUPER+Y`, sin herramientas, visto en un realm con un `claude` falso. Con el real (Haiku): primera letra en 1,36 s y respuesta en 2,08 s; recuerda la conversación. Se puede anclar como ventana en la esquina, en todos los escritorios |
| Juegos | Publicado: Gaming pide «Rendimiento» con el cargador. Medido con vkmark a 1600×900 en la AMD, dentro de un Hyprland anidado, tres veces cada uno: mediana de 326 FPS sin él y 453 con él. Sin medir en un juego |
| Iconos por tema | Hechos: 415 dibujos y dieciséis manos. Todo icono en uso tiene el suyo, y una prueba lo exige |
| Arranque del shell | De 1,26 a 0,85 s (medianas de 7 intercaladas en un realm, una pantalla, perfil equilibrado) y de 388 a 381 MiB de PSS. Se construían dos lanzadores y dos paneles por pantalla, y uno de cada no se veía nunca; lo cerrado se compila después de arrancar |
| Widgets | Agenda, Concentración, tres caras del reloj, clima por horas y gráfica de red |
| Ventanas | Hardware, el Centro, Orbital, Teclados y la hoja de atajos son ventanas normales, como Ajustes. Los popouts del Hub y Claude se anclan. El launcher sigue igual |
| Otros dotfiles | Repasados: lector de QR y de texto, selector de color, no molestar y fondos de vídeo ya estaban. Buscar por imagen (Lens) queda fuera: envía la captura a un tercero |
