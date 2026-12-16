pragma ComponentBehavior: Bound

import QtQuick
import "../../../theme"
import "../controls"

// How the launcher is laid out (SurfaceRegistry.js, components: launcher).
// The previews are drawings, not the launcher itself: the real view takes the
// keyboard and reads the machine as soon as it is built. «Probar el
// lanzador», below, shows the real one.
VariantPicker {
    component: "launcher"
    objectPrefix: "launcherVariant"
    title: qsTr("Estilo del lanzador")
    options: [
        { value: "standard", label: qsTr("Completo"), detail: qsTr("Cuadrícula, categorías y, si caben, columnas a los lados") },
        { value: "classic", label: qsTr("Clásico"), detail: qsTr("Solo el buscador y una lista, favoritos primero") }
    ]
    previews: ({ standard: standardPreview, classic: classicPreview })

    component Bar: Rectangle {
        radius: CortetsuDesign.radiusSmall
        color: Qt.alpha(CortetsuDesign.colorOnSurface, 0.16)
    }
    component Panel: Rectangle {
        radius: CortetsuDesign.radiusLarge
        color: CortetsuDesign.colorTetsu
        border.width: 2
        border.color: CortetsuDesign.colorOutlineVariant
        Accessible.ignored: true
    }

    Component {
        id: standardPreview
        Panel {
            width: 520
            height: 300
            // Navigation, then search over the grid, then the side column.
            Column {
                x: 14; y: 14; spacing: 12
                Repeater { model: 4; Bar { width: 80; height: 20 } }
            }
            Bar { x: 108; y: 14; width: 288; height: 28; color: CortetsuDesign.colorSecondaryContainer }
            Grid {
                x: 108; y: 58; columns: 4; spacing: 12
                Repeater { model: 12; Bar { width: 63; height: 64 } }
            }
            Column {
                x: 410; y: 14; spacing: 12
                Repeater { model: 3; Bar { width: 96; height: 82 } }
            }
        }
    }
    Component {
        id: classicPreview
        Panel {
            width: 250
            height: 300
            Column {
                x: 14; y: 14; spacing: 8
                Bar { width: 222; height: 28; color: CortetsuDesign.colorSecondaryContainer }
                Repeater {
                    model: 7
                    Row {
                        spacing: CortetsuDesign.spacingCompact
                        Bar { width: 24; height: 24 }
                        Bar { y: 7; width: 150; height: 10 }
                    }
                }
            }
        }
    }
}
