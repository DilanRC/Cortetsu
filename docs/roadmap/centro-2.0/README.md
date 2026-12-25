# Centro 2.0: del listado a la decisión

Misión abierta el 2026-12-24 y cerrada el 2026-12-25. El Centro ya lee quince servicios; ahora debe decir
qué importa, responder al instante y no ensuciar el registro. Se trabaja por olas,
sin pausa entre ellas mientras la CI esté en verde.

## De dónde sale

Todo lo de aquí se vio o se midió el 2026-12-24 en la sesión real:

| Hallazgo | Evidencia |
| --- | --- |
| «Atender ahora» enseña cinco avisos y cuatro llevan entre 7 y 12 semanas | Captura de Inicio |
| Un mismo commit fallido sale tres veces: dos workflows y su notificación | Captura de Inicio |
| Un título de fusión cortado por GitHub a 72 caracteres no dice qué workflow falló | Capturas de Inicio y GitHub |
| Todos los avisos de GitHub llevan el mismo icono | Captura de Inicio |
| Seguridad abre con una pantalla de avisos sin arreglo, donde no hay nada que hacer | Captura de Seguridad |
| AUR abre en un buscador vacío aunque haya 15 actualizaciones | Captura de AUR |
| El buscador no encuentra máquinas de Tailscale | `search.rs` no reconoce su forma y su lectura no se guarda |
| Leer cuesta entre 0,9 y 2,1 s por sección con red | `cortetsu center`, once lecturas |
| El puente de políticas pierde el socket cada 10 min exactos: 32 peticiones por conexión, una cada 20 s | 38 `PeerClosedError` |
| `hasFullscreen` se evalúa en bucle | 19 avisos |
| Un SVG tiene el trazado cortado | 12 avisos |
| Sin lugar elegido, la ubicación se pide por HTTP sin cifrar | `ip-api.com` |

## Olas

Cada punto lleva su prueba, que falla sin el cambio.

### 1. Señal, no ruido

- Un fallo que ya no se puede repetir (más de 30 días) sale de «Atender ahora».
- Un repositorio con varios fallos del mismo commit ocupa una fila que los cuenta.
- Una notificación de GitHub que repite un fallo ya mostrado no sale.
- El icono dice qué es: ejecución, PR, revisión o notificación.
- El detalle nombra los workflows que fallaron.
- Seguridad separa lo que se arregla actualizando de lo que aún no tiene arreglo.
- AUR abre en Actualizaciones si las hay.

### 2. Un buscador que llega a todo

- Encuentra máquinas de Tailscale, secciones y actualizaciones pendientes. Los
  paquetes instalados de los repositorios no: no tienen ficha en el Centro.
- Encuentra acciones («reintentar», «desconectar WARP») y las pasa por su plan previo.
- Ordena por acierto en el título, y después por lo leído más recientemente.
- Sigue sin red ni procesos, y no enseña nada de una sección apagada.

### 3. Registro limpio

- Arreglar la causa del corte cada 10 min, del bucle, del SVG y del cierre de una
  notificación destruida.
- Un control que recorra las superficies en un realm y falle ante cualquier aviso
  que no esté en una lista corta y explicada.

### 4. Respuesta inmediata

- Una sección visitada pinta lo último leído en menos de 100 ms y se actualiza detrás.
- La hora dice siempre de cuándo es lo que se ve.
- Presupuesto: ni un proceso, temporizador o despertar más en reposo.

### 5. Privacidad

- La ubicación automática sale de la zona horaria del equipo, sin red. `ip-api.com`
  desaparece del código. La ficha dice qué ciudad se usa y cómo elegir otra.

### 6. Acceso para cualquiera

- Contraste AA en todo el texto que informa; hoy fallan 17 de 1175 palabras.
- Todo el Centro con teclado, sin trampas de foco, y a escala de texto 125 %.
- Movimiento reducido respetado en cada transición.

### 7. Menos pasos

- Repetir la medida de las diez tareas (43 pasos) y añadir cinco de esta misión.
- Ninguna sube; el total baja.

### 8. Cierre

- Crítica visual de las quince secciones en Ink, Washi y Kurogane, a 1920×1080,
  1280×720 y escala 1,25, con antes y después.
- Un revisor independiente, `cortetsu realm qa` en los tres temas, gate completo.
- Arranque, reposo y memoria antes y después; instalación, `verify` y rollback de
  ida y vuelta.

## Reglas

- Google: solo la cuenta ya autorizada. Cuentas reales solo en lectura; las
  escrituras, contra servidores simulados. Lo que escriba lo dispara Dilan.
- Nada de teclas ni superficies abiertas en la sesión real.
- Commits atómicos y CI en verde antes de la ola siguiente. No se afloja ninguna regla.
- Nada es `VERIFIED` sin probarse, y una integración apagada no hace nada.
- Ninguna integración ni destino de red nuevos.

## Fuera

Las fases de [Cortetsu 5.0](../5.0-borrador/README.md): tienen su propio documento.

## Estado

| Ola | Estado |
| --- | --- |
| 1. Señal | Instalada el 2026-12-24; probada contra servidores simulados. En la cuenta real, «Atender ahora» pasa de 5 avisos a 1 |
| 2. Buscador | Instalada el 2026-12-24; probada contra dobles |
| 3. Registro | Hecha e instalada. `cortetsu realm qa` falla ante un aviso sin explicar |
| 4. Respuesta | Hecha e instalada. Del clic al dato, 14 ms; antes, de 0,9 a 3,5 s |
| 5. Privacidad | Hecha e instalada |
| 6. Acceso | Hecha e instalada. 0 palabras bajo 4,5:1 de 4029 leídas en 111 capturas y tres temas |
| 7. Pasos | Hecha e instalada. Las diez tareas, de 43 a 40; cinco nuevas, de 29 a 24 |
| 8. Cierre | Hecho el 2026-12-25: crítica visual y revisión independiente corregidas, instalado, medido y con rollback de ida y vuelta ([CONTINUATION.md](../../CONTINUATION.md)) |

De la ola 3 quedan dos cosas dichas y no arregladas. El SVG cortado es
`devices/64/printer.svg` del tema de iconos Breeze, no nuestro, y avisa una vez al
arrancar. El cierre de una notificación destruida no se ha podido repetir ni aparece en
el registro del último mes; `test-notification-history-runtime.py` lo vigila.

**Ola 8.** La prueba de la ventana revisó 358 capturas (tres temas; 1920×1080, 1280×720 y
texto al 125 %) y 39 se miraron a ojo. Se corrigieron cinco cosas: los campos de texto no seguían el tamaño elegido, los
tipos de aviso de seguridad salían en inglés, WARP decía «Conectar · Free», un botón
apagado de Workshop no se leía y la hora de un evento estrecho quedaba en «1…». La
revisión independiente no encontró nada grave; se corrigieron tres hallazgos medios y
cuatro leves. Los textos del lanzador, del portapapeles y
de otras superficies de fuera del Centro que no siguen el tamaño elegido quedan anotados.
