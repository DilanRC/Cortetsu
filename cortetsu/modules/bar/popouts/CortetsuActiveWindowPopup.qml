import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import Quickshell.Widgets
import "../../../utils"
import ".."
import "../.."
import "../../../components"
import "../../../theme"
import "../../WindowPrivacy.js" as WindowPrivacy

Item {
    id: root
    required property PopoutState popouts
    implicitWidth: 360
    implicitHeight: column.implicitHeight

    Column {
        id: column
        width: parent.width
        spacing: CortetsuDesign.spacingStandard

        CortetsuSurface {
            width: parent.width
            implicitHeight: header.implicitHeight + CortetsuDesign.spacingStandard * 2
            color: CortetsuDesign.colorSurfaceGlass
            radius: CortetsuDesign.radiusLarge

            RowLayout {
                id: header
                anchors.fill: parent
                anchors.margins: CortetsuDesign.spacingStandard
                spacing: CortetsuDesign.spacingStandard
                IconImage { Layout.preferredWidth: 32; Layout.preferredHeight: 32; source: Icons.getAppIcon(CortetsuHypr.activeToplevel?.lastIpcObject.class ?? "", "application-x-executable") }
                ColumnLayout {
                    Layout.fillWidth: true
                    CortetsuText { Layout.fillWidth: true; text: CortetsuHypr.activeToplevel ? WindowPrivacy.title(CortetsuHypr.activeToplevel.lastIpcObject?.class, CortetsuHypr.activeToplevel.title, CortetsuConfig.privateApps, qsTr("Ventana privada")) : qsTr("No hay ventana activa"); elide: Text.ElideRight }
                    CortetsuText { Layout.fillWidth: true; text: CortetsuHypr.activeToplevel?.lastIpcObject.class ?? qsTr("Escritorio"); color: CortetsuDesign.colorOnSurfaceVariant; elide: Text.ElideRight }
                }
                CortetsuButton { compact: true; icon: "open_in_full"; label: qsTr("Detalles"); onClicked: root.popouts.detachRequested("winfo") }
            }
        }

        ClippingWrapperRectangle {
            visible: preview.captureSource !== null
            width: parent.width
            height: 220
            color: CortetsuDesign.colorSurfaceGlass
            radius: CortetsuDesign.radiusLarge
            ScreencopyView { id: preview; anchors.fill: parent; captureSource: WindowPrivacy.source(CortetsuHypr.activeToplevel, CortetsuConfig.privateApps); live: visible }
        }
    }
}
