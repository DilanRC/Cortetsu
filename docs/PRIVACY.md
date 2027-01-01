# Privacidad

**Ajustes → Apps y servicios → Privacidad** reúne qué se guarda, qué se oculta y qué
permisos hay dados. Cada dato dice quién lo sabe. Donde ningún programa informa al
shell pone «Sin información», nunca «nada».

## Qué ve el shell y qué no

| Dato | Lo dice | Límite |
| --- | --- | --- |
| Micrófono en uso | PipeWire | Un programa que abra el dispositivo por su cuenta no aparece |
| Grabación | La grabadora de Cortetsu | Otra grabadora no aparece |
| Cámara | Nadie | «Sin información» |
| Pantalla compartida | Nadie | El portal no dice cuándo termina: «Sin información» |
| Ventanas privadas | Hyprland | Si rechaza la regla, se dice que se siguen viendo |
| Permisos | El portal (`PermissionStore`) | Una aplicación fuera de Flatpak puede no pedirlos |

«Volver a leer» pregunta otra vez al portal: un permiso retirado desaparece. Cortetsu
solo los lee. Se quitan con `flatpak permission-remove` o en la propia aplicación.

## Modo privado

Los avisos dicen quién y no qué, y el panel del portapapeles muestra «Texto oculto» o
«Imagen oculta», sin miniatura, también para el lector de pantalla. Buscar no mira el
contenido, porque el número de resultados lo delataría. El ojo del panel lo enseña
hasta cerrarlo. Se enciende aquí, en los ajustes rápidos o con el contexto
Presentación, que al salir lo deja como estaba.

El bloqueo solo enseña el nombre de la aplicación que avisó. Lo copiado no sale ahí.

## Portapapeles

- **Retención.** Clipse guarda hasta `maxHistory` elementos en `~/.config/clipse`, sin
  cifrar y sin fecha de borrado.
- **Pausa.** Lo copiado no entra en el historial. Dura hasta reanudarla o cerrar
  sesión. Necesita que vigile `cortetsu-privacy`, que arranca con la sesión: tras
  instalar esta versión funciona desde el siguiente inicio de sesión, y el botón lo dice.
  No se usa `clipse -pause`: con clipse 1.2.1, en una prueba aislada, paró a los
  vigilantes y no volvió a arrancarlos.
- **Caducar.** `E` borra del historial un elemento a los 10 minutos, con su imagen. Lo
  reconoce por su contenido, así que pegarlo antes no lo salva. No vacía el
  portapapeles: si es lo último que copiaste, `Ctrl+V` aún lo pega. Con el equipo
  suspendido se borra como mucho cinco minutos después de volver.
- **Copiar mientras algo caduca.** Clipse reescribe el historial entero con cada copia,
  y borrar, fijar o caducar también. `cortetsu-privacy` hace todo eso de uno en uno, así
  que una copia hecha en ese instante no se pierde: espera su turno hasta 5 segundos,
  imágenes grandes incluidas, sin frenar a la aplicación de la que copiaste. Si no lo
  consigue no se guarda, y el panel dice «Historial ocupado». Nunca se escribe sin turno.
  Con clipse vigilando por su cuenta
  (hasta el próximo inicio de sesión) o abierto en una terminal, esa garantía no existe:
  lo vencido espera y el panel dice «Caducidad pendiente» y por qué.
- **Una imagen que no se puede leer** conserva su caducidad hasta que se pueda. Si la
  lista de caducidades se daña, el panel lo dice y al marcar otro elemento empieza una
  nueva; la dañada queda al lado, como `expiry.json.damaged`.
- **Exclusiones.** Clipse compara cada una con la clase de la ventana que está delante
  al copiar; basta un trozo, sin distinguir mayúsculas. No reconoce una web dentro
  del navegador ni un programa que copia en segundo plano. Para eso está la pausa.
- **Contraseñas.** Lo marcado con `x-kde-passwordManagerHint` no entra.

## Qué deja escrito

| Archivo | Contiene |
| --- | --- |
| `$XDG_RUNTIME_DIR/cortetsu/clipboard-pause.json` | Hasta cuándo dura la pausa |
| `~/.local/state/cortetsu/clipboard/expiry.json` | Huella SHA-256 y hora de lo que caduca; se borra con ello |
| `$XDG_RUNTIME_DIR/cortetsu/clipboard-store.json` | Si la última copia de texto o de imagen no se guardó: motivo, hora y cuántas van |
| `$XDG_RUNTIME_DIR/cortetsu/clipboard-watch-*.lock` | Nada: impide que dos arranques escuchen lo mismo |
| `~/.local/state/cortetsu/clipboard/history.lock` | Nada: es el turno para cambiar el historial |

El ayudante contesta con cuentas y horas, nunca con lo copiado.

```bash
cortetsu-privacy status
```

## Comprobarlo

`scripts/features/test-privacy-runtime.py` usa el ayudante, el panel y la página reales
con un D-Bus privado, y concede y retira un permiso en un `xdg-permission-store` de
verdad. Los casos del ayudante están en `desktop-runtime-rs/tests/contracts.rs`.

## Revertir

Con la generación anterior vuelve `clipse -listen` en el siguiente inicio de sesión.
**Cierra la sesión al volver**: si ya habías entrado con 7.0, lo que escucha el
portapapeles llama a `cortetsu-privacy`, que esa generación no trae, y lo que copies no
se guarda hasta entrar otra vez. «Modo privado» se queda como esté: si lo encendió
Presentación, apágalo en Ajustes.
El historial no cambia de sitio ni de formato. Las exclusiones añadidas quedan en
`~/.config/clipse/config.json`, en `excludedApps`.

## PhoneBox

Decisión del 2026-12-31 (7.0, P11): cero cambios. PhoneBox está instalado en
`~/.local/share/PhoneBox` como servicio de usuario (`phonebox.service`) que se
arranca solo. No trae entrada de escritorio, así que no sale en el lanzador ni hay
una ventana suya a la que poner una regla. Su interfaz es la del teléfono. Crear una entrada para un servicio que ya
está en marcha no quita ningún paso. Cortetsu no lee su configuración ni su estado,
y sin teléfono no hace nada de más.
Se revisa si PhoneBox trae una entrada propia o si aparece una tarea que se repita.
