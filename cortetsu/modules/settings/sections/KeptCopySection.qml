pragma ComponentBehavior: Bound

import QtQuick
import "../../"
import "../../../services"
import "../controls"

// The private copies that give back what an older version drops. Here only when
// there is something to do or to know; the rest of the time they say nothing.
SettingsGroup {
    id: root

    readonly property var copies: [CortetsuConfig.keptCopy, CortetsuContexts.keptCopy]
    readonly property bool pending: copies.some(copy => copy.state === "pending")
    readonly property bool damaged: copies.some(copy => copy.doubt === "damaged")
    readonly property bool other: copies.some(copy => copy.doubt === "profile")

    visible: pending || damaged || other || CortetsuConfig.lost.length > 0
    title: qsTr("Copia para volver de versión")
    icon: "history"
    detail: qsTr("Guarda lo que una versión anterior de Cortetsu no conoce y borraría")

    SettingActionRow {
        objectName: "keptRetry"
        visible: root.pending
        title: qsTr("Preferencias guardadas · copia pendiente")
        detail: qsTr("Tus cambios están a salvo. Si ahora volvieras a una versión anterior, al regresar podrías recibir una copia más vieja")
        detailMaxLines: 3
        actionLabel: qsTr("Guardar la copia")
        onActivated: root.copies.forEach(copy => copy.retry())
    }
    SettingActionRow {
        objectName: "keptOffered"
        visible: CortetsuConfig.offered !== null
        title: qsTr("Hay una copia de otro equipo o de otro usuario")
        detail: qsTr("Faltan ajustes en tus preferencias y esa copia los tiene. No se usa sin preguntarte")
        detailMaxLines: 3
        actionLabel: qsTr("Completar con ella")
        confirm: true
        onActivated: CortetsuConfig.useOffered()
    }
    SettingValueRow {
        objectName: "keptDoubt"
        visible: root.damaged || root.other || CortetsuConfig.lost.length > 0
        title: root.damaged ? qsTr("La copia estaba dañada y no se usó")
            : root.other ? qsTr("La copia de otro equipo o usuario está apartada")
            : qsTr("Parte de la copia no se entendió y no se usó")
        detail: root.damaged || root.other ? qsTr("Sigue en la carpeta compat del estado de Cortetsu, con «apartada» en el nombre")
            : qsTr("Se quedan con su valor de fábrica: %1").arg(CortetsuConfig.lost.join(", "))
        detailMaxLines: 3
        value: ""
    }
}
