import QtQuick
import "../controls"

// How thick the Hub is (SurfaceRegistry.js, components: bar). The previews
// are the real Hub at the bottom of the small screen. No «Probar»: the Hub
// is always on screen, so a choice shows at once.
VariantPicker {
    component: "bar"
    objectPrefix: "barVariant"
    title: qsTr("Densidad del Hub")
    options: [
        { value: "standard", placement: "bottom", label: qsTr("Normal"), detail: qsTr("Controles amplios y el reloj con la fecha") },
        { value: "compact", placement: "bottom", label: qsTr("Compacta"), detail: qsTr("Un Hub más delgado: controles de 36 px y el reloj en una línea") }
    ]
    previews: ({ standard: standardPreview, compact: compactPreview })
    previewScale: 0.4

    Component {
        id: standardPreview
        HubSample {}
    }
    Component {
        id: compactPreview
        HubSample { compact: true }
    }
}
