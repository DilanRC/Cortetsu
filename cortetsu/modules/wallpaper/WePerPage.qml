import QtQuick
import "WeTheme.js" as We

// «Fondos por página», first in the filter column of Instalados and Workshop.
// 10, 15 or 30: Steam serves pages of 30, so every option splits one evenly.
WeFieldset {
    id: root

    property int perPage: 15
    signal chosen(int count)

    title: qsTr("Fondos por página:")
    WeCombo {
        objectName: "wePerPage"
        accessibleName: qsTr("Fondos por página")
        model: [10, 15, 30].map(count => ({ key: count, label: String(count) }))
        current: String(root.perPage)
        onActivated: key => root.chosen(Number(key))
    }
}
