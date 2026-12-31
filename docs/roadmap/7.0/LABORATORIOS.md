# Laboratorios de 7.0

Una ficha por hipótesis. Ninguna cambió variables globales, controladores ni
dependencias, y ninguna condiciona la entrega. «Sin evaluar» quiere decir que no hay
código de ella en Cortetsu, ni siquiera apagado.

| Hipótesis | Decisión |
| --- | --- |
| [Compilar el QML de antemano](#compilar-el-qml-de-antemano) | Se queda la caché actual |
| [Índice de búsqueda FTS5](#índice-de-búsqueda-fts5) | Descartado |
| [Protocolos de Wayland nuevos](#protocolos-de-wayland-nuevos) | Aplazado; hay soporte, falta un uso |
| [Vídeo acelerado en los fondos](#vídeo-acelerado-en-los-fondos) | Se queda la política actual |
| [AOT, CXX-Qt](#sin-evaluar) | Sin evaluar |
| [Material con sombreadores propios](#sin-evaluar) | Sin evaluar |
| [SCX, eBPF, io_uring, kernel y recuperación de disco](#sin-evaluar) | Sin evaluar |

## Compilar el QML de antemano

- **Pregunta.** ¿Queda tiempo de compilación que valga otra técnica?
- **Dato.** Medido el 2026-12-21 en un realm, hasta la barra: 1275 ms con la caché
  presente y 1788 ms con ella vacía ([comparativa](../caelestia-comparativa.md)). La
  instalación ya deja la caché hecha, así que esos 513 ms solo aparecen si se pierde.
- **Decisión.** Se queda la caché. AOT ataca una parte que en el uso normal ya no
  está, y ata el binario a una versión exacta de Qt.
- **Se revisa si** el arranque en caliente empeora o Qt cambia el formato de la caché.

## Índice de búsqueda FTS5

- **Pregunta.** ¿Alguna lista del escritorio es tan grande que haga falta un índice?
- **Dato.** Filtro sin índice, en Node, con texto inventado y los tamaños máximos: 2048
  avisos, 1,5 ms de mediana y 4,8 ms de p95; 100 elementos del portapapeles, 0,3 y
  0,6 ms; 5000 rutas de fondos, 0,4 y 1,2 ms. El motor de JavaScript de Qt es más lento
  que Node, así que sirve de orden de magnitud y no de cifra del shell.
- **Decisión.** Descartado. Un índice sumaría una base de datos, escrituras y otra copia
  de lo que se borra o se excluye, justo lo que [Privacidad](../../PRIVACY.md) evita.
- **Se revisa si** se autoriza una biblioteca de miles de documentos.

## Protocolos de Wayland nuevos

Leído con `wayland-info` en la sesión real (Hyprland 0.57.2). Que el compositor lo
anuncie no dice que Quickshell lo use ni que sirva de algo.

| Protocolo | Lo anuncia Hyprland | Uso posible | Decisión |
| --- | --- | --- | --- |
| `wp_color_manager_v1` | sí | Gestión de color del shell | Aplazado: el panel es SDR y no hay queja |
| `ext_image_copy_capture_manager_v1` | sí | Miniaturas y capturas | Aplazado: lo de ahora respeta las ventanas privadas y está probado |
| `wp_security_context_manager_v1` | sí | Limitar lo que ve un ayudante | Aplazado: los ayudantes no hablan Wayland |
| `ext_background_effect_manager_v1` | sí | Desenfoque pedido por la propia ventana | Aplazado: las reglas de capa ya lo hacen |
| `wp_linux_drm_syncobj_manager_v1`, `wp_fifo_manager_v1`, `wp_commit_timing_manager_v1` | sí | Ritmo de fotogramas | Es cosa de Qt y de los juegos |
| Restauración de sesión | no | Devolver ventanas a su sitio | Nada que probar |

Sin prototipo: ninguno resolvía un problema de los recorridos de 7.0.

## Vídeo acelerado en los fondos

- **Pregunta.** ¿Gasta menos un fondo de vídeo si lo decodifica la gráfica?
- **Dato.** El motor solo admite `auto`, `nvdec-copy` y `no`. Los dos primeros usan la
  NVIDIA, que en batería debe seguir dormida ([mediciones de
  Orbital](../orbital-2.0/RENDIMIENTO.md)). No ofrece VA-API en la gráfica integrada.
- **Decisión.** Se queda la política actual: por software con la integrada.
- **No se midió** la energía de cada variante, ni por HDMI ni en batería. La medición de
  vatios de 4.0 salió no concluyente.
- **Se revisa si** el motor ofrece VA-API.

## Sin evaluar

AOT y CXX-Qt, un material con `ShaderEffect` y QSB, un backend gráfico distinto, SCX,
eBPF permanente, io_uring, cambios de kernel y recuperación de disco. Ningún recorrido
de 7.0 tenía un tiempo o un gasto que apuntara a ellos.
