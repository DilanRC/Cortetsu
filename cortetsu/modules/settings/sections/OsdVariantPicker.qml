pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../osd" as Osd
import "../controls"

// How the volume and brightness indicator is drawn (SurfaceRegistry.js,
// components: miniOsd). «Probar» shows the real one on the focused screen
// without changing any level. The default comes first and says so; where
// the capsule and the pill sit is per screen (Pantallas, osd.position).
VariantPicker {
    id: picker
    component: "miniOsd"
    objectPrefix: "osdVariant"
    title: qsTr("Estilo del indicador")
    // ponytail: marked here, not in VariantPicker, while only the OSD moved
    // its default; move it there when another picker needs it.
    function described(value: string, detail: string): string {
        return value === picker.fallback ? qsTr("Predeterminado. %1").arg(detail) : detail;
    }
    options: [
        { value: "floating", placement: "right", label: qsTr("Flotante"), detail: described("floating", qsTr("Vertical, en el borde derecho, solo el nivel")) },
        { value: "capsule", placement: "top", label: qsTr("Cápsula"), detail: described("capsule", qsTr("En el centro del borde de arriba o de abajo, con el nombre de lo que cambia")) },
        { value: "minimal", placement: "topRight", label: qsTr("Mínima"), detail: described("minimal", qsTr("Pequeña: el icono y la cifra, la píldora se llena. Puede ir en una esquina")) }
    ]
    previews: ({ capsule: capsulePreview, floating: floatingPreview, minimal: minimalPreview })
    tryIt: () => CortetsuShellState.previewMiniOsd("volume")
    tryTooltip: qsTr("Mostrar el indicador de volumen ahora")
    cannotTry: qsTr("No se puede mostrar ahora: hay una ventana a pantalla completa, el centro de control está abierto o ninguna pantalla tiene el foco.")

    // A sample reading, the same for all, so only the drawing differs.
    Component {
        id: capsulePreview
        Osd.MiniSlider {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
    Component {
        id: floatingPreview
        Osd.MiniFloating {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
    Component {
        id: minimalPreview
        Osd.MiniMinimal {
            kind: "volume"
            value: 0.62
            maximum: 1
            available: true
            muted: false
            Accessible.ignored: true
        }
    }
}
