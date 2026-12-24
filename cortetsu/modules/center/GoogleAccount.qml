pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../components"
import "../../theme"
import "../CortetsuTypography.js" as CortetsuTypography

// The Google session of Calendar and Tasks: whose it is, what it may do, and
// the two ways to change that. Reading is asked for first; writing, apart.
Column {
    id: root
    required property var center
    readonly property var session: status.data

    spacing: CortetsuDesign.spacingCompact
    CenterClient { id: status; center: root.center; args: ["calendar", "status"]; freshFor: 5 }
    Connections { target: root.center; function onAuthorized(): void { status.reload(); } }

    CortetsuDivider { width: parent.width }
    CortetsuText { text: qsTr("Cuenta de Google"); textSize: CortetsuTypography.titleSmallPx; font.weight: Font.DemiBold; topPadding: CortetsuDesign.spacingCompact }
    CortetsuText {
        width: parent.width
        text: !root.session ? qsTr("Leyendo…") : !root.session.signedIn ? qsTr("Sin sesión") : root.session.account ?? qsTr("Con sesión; la cuenta se sabrá al leer el calendario")
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    CortetsuText {
        width: parent.width
        visible: root.session?.signedIn === true
        text: root.session?.canWrite ? qsTr("Puede leer, y crear y borrar lo que tú confirmes.") : qsTr("Solo puede leer.")
        textSize: CortetsuTypography.labelMediumPx
        color: CortetsuDesign.colorOnSurfaceVariant
        wrapMode: Text.WordWrap
    }
    CortetsuButton { width: parent.width; visible: root.session?.signedIn === false; active: true; icon: "login"; label: qsTr("Iniciar sesión con Google"); onClicked: root.center.authorize(false) }
    CortetsuButton { width: parent.width; visible: root.session?.signedIn === true && !(root.session.canWrite && (root.session.canWriteTasks || !root.center.sectionOn("tasks"))); icon: "edit_calendar"; label: qsTr("Permitir crear y editar"); tooltipText: qsTr("Abre Google en el navegador para pedir ese permiso"); onClicked: root.center.authorize(true) }
    CortetsuButton { width: parent.width; visible: root.session?.signedIn === true; danger: true; icon: "logout"; label: out.armed ? qsTr("Pulsa otra vez para salir") : qsTr("Cerrar sesión"); onClicked: if (out.armed) root.center.signOut(); else out.arm() }
    Timer { id: out; property bool armed: false; interval: 4000; onTriggered: armed = false; function arm(): void { armed = true; restart(); } }
}
