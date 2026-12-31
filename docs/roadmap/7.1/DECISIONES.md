# Decisiones de 7.1

Lo que se deja fuera y cuándo volver a mirarlo. Completa los
[laboratorios de 7.0](../7.0/LABORATORIOS.md), que siguen vigentes. Nada de esto tiene
código, preferencia ni proceso en Cortetsu, y 7.1 no añade ninguna dependencia.

| Tarea | Decisión | Dato | Se revisa si |
| --- | --- | --- | --- |
| P04.05 Presión y batería | No actuar | [Traza inventada](#presión-y-batería) | Hay un ahorro medido en el equipo y una regla que no oscile |
| P11.04 PhoneBox | Cero cambios | Ningún archivo de `cortetsu/`, `config/`, `dotfiles/` ni `packages/` lo nombra | PhoneBox trae una entrada propia |
| P11.05 PhoneBox a medida, Connect | No se hace | No hay una tarea que se repita | Dilan señala una y se cuentan sus pasos antes y después |
| P12.01 AOT, CXX-Qt | No se adopta | El coste estaba en compilar lo que nadie abría; leerlo al abrirlo lo quita ([medida](../../PERFORMANCE.md)) | El arranque con caché vuelve a pasar de 738 ms y lo domina la compilación |
| P12.02 Sombreadores propios, otro backend | No se adopta | Ninguna vista pasa su presupuesto por dibujar | Una vista lo pasa y un prototipo baja su p95 sin perder contraste |
| P12.03 Vídeo con la gráfica, buffers | Se queda la política actual | El motor no ofrece VA-API en la integrada | El motor la ofrece y se mide menos energía total |
| P12.04 FTS5 | Descartado | 500 fondos: buscar tarda 10 ms y la vista se construye en 72 ms | Una biblioteca real pasa su presupuesto y se puede borrar su índice |
| P12.05 Protocolos, SCX, eBPF, io_uring, kernel | Descartado | Ningún recorrido de 7.1 los pide | Aparece un recorrido con su medida |
| Historial de decisiones en disco | Descartado | Para volver atrás basta la operación a medias, que sí se guarda | Un problema entre sesiones no se explica con ella |

## Presión y batería

1155 segundos inventados: calma, una ráfaga de 15 s, cinco minutos cerca del umbral,
recuperación, un minuto sin dato y cuatro sin corriente. Es una simulación: no leyó
`/proc` ni UPower.

| Respuesta | Cambios de modo | Qué pasa |
| --- | --- | --- |
| La actual: no actúa | 0 | Nada que oscile |
| Umbral del 20 % | 260 | Cambia de modo cada pocos segundos junto al umbral |
| Entrar al 20 %, salir al 10 %, 10 s seguidos | 2 | Actúa solo en la ráfaga, que ya terminaba, y no en la presión sostenida |

Una regla molesta y la otra llega cuando no hace falta. Sin un ahorro medido, ninguna
entra.

## Arquitectura

- **Lo que se abre se lee al abrirlo.** Panel, calendario, centro de control y cada
  página de Ajustes son archivos que el motor lee con `setSource`; `WarmUp.qml` compila
  después de arrancar los que se usan a diario. Un archivo cargado así se nombra entero
  (`Qt.resolvedUrl("pages/WifiPage.qml")`): es lo que ven el control de compilación y
  quien lo busca.
- **El foco se pide cuando la capa lo suelta.** Hyprland da por activa una ventana
  pedida mientras una capa tiene el teclado, y no se lo entrega. `CortetsuHypr.focusWindow`
  espera, 400 ms como mucho.
- **Al borrar una fila, el teclado pasa a la vecina.** `FocusKeeper.qml`, uno por página.
- **Volver a una versión anterior.** Esa versión borra las claves que no conoce. La copia
  privada las devuelve al regresar; no se sabe a qué versión se va, así que se reconoce
  al volver, por lo que falta.
- **Leer la red con `nmcli` se queda.** Son unos 30 ms fuera del hilo del shell.
