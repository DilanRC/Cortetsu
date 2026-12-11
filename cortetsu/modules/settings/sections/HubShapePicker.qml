import QtQuick
import "../controls"

// The Hub's shape (SurfaceRegistry.js, components: hub). The previews are
// the real Hub at the bottom of the small screen. No «Probar»: the Hub is
// always on screen, so a choice shows at once.
VariantPicker {
    component: "hub"
    objectPrefix: "hubShape"
    title: qsTr("Forma del Hub")
    options: [
        { value: "islands", placement: "bottom", label: qsTr("Islas"), detail: qsTr("Cada grupo flota en su propia isla") },
        { value: "band", placement: "bottom", label: qsTr("Clásica"), detail: qsTr("Una banda continua a lo largo del borde, con los grupos dentro") }
    ]
    previews: ({ islands: islandsPreview, band: bandPreview })
    previewScale: 0.4

    Component {
        id: islandsPreview
        HubSample {}
    }
    Component {
        id: bandPreview
        HubSample { banded: true }
    }
}
