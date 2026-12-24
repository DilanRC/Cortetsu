pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../components"
import "../../../theme"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../CenterText.js" as Words

// The machines of the tailnet as its web lists them. Reading it touches
// nothing; connecting and disconnecting ask first.
CenterPage {
    id: root

    property string filter: ""
    property bool onlineOnly: false
    readonly property var net: status.data
    readonly property bool running: net?.state === "Running"
    readonly property var machines: net ? (net.self ? [net.self] : []).concat(net.machines.filter(one => one.id !== net.self?.id)) : []
    // The others first, the ones online before: this computer is rarely the one looked for.
    readonly property var ordered: [one => one.online && !one.self, one => !one.online && !one.self, one => one.self].reduce((all, kind) => all.concat(machines.filter(kind)), [])
    readonly property var shown: ordered.filter(one => (!onlineOnly || one.online) && (!filter || `${one.name} ${one.os} ${one.ips.join(" ")}`.toLowerCase().includes(filter.toLowerCase())))
    readonly property var machine: view === "machine" ? machines.find(one => one.id === ref.id) ?? null : null
    readonly property var words: ({ Running: qsTr("Conectada"), Stopped: qsTr("Desconectada"), NeedsLogin: qsTr("Falta iniciar sesión"), Starting: qsTr("Conectando"), NoState: qsTr("Sin arrancar") })

    client: status
    list: rows
    crumbs: machine ? [{ label: machine.name, ref }] : []
    function snapshot(): var { return { filter, onlineOnly, index: rows.currentIndex, y: rows.contentY }; }
    function restore(state: var): void { if (!state) return; root.filter = state.filter; root.onlineOnly = state.onlineOnly; field.text = state.filter; rows.restore(state); }

    CenterClient { id: status; center: root.center; section: "tailscale"; freshFor: 15; args: ["tailscale", "status"] }
    CenterClient { id: ping; center: root.center; freshFor: 0; args: [] }
    onMachineChanged: ping.args = []

    CortetsuSurface {
        id: card
        visible: status.ready
        width: parent.width
        height: visible ? 72 : 0
        radiusValue: CortetsuDesign.radiusLarge
        outlined: true
        CortetsuIcon { id: glyph; x: 20; anchors.verticalCenter: parent.verticalCenter; text: root.running ? "lan" : "link_off"; iconSize: CortetsuTypography.iconLargePx; color: root.running ? CortetsuDesign.colorSuccess : CortetsuDesign.colorOnSurfaceVariant }
        Column {
            anchors { left: glyph.right; leftMargin: 16; right: toggle.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
            CortetsuText { width: parent.width; text: root.words[root.net?.state] ?? root.net?.state ?? ""; textSize: CortetsuTypography.titleMediumPx; font.weight: Font.DemiBold }
            CortetsuText { width: parent.width; text: [root.net?.tailnet, qsTr("%1 en línea de %2").arg(root.machines.filter(one => one.online).length).arg(root.machines.length)].filter(text => text).join(" · "); textFormat: Text.PlainText; color: CortetsuDesign.colorOnSurfaceVariant; elide: Text.ElideRight }
        }
        CortetsuButton {
            id: toggle
            objectName: "tailscaleToggle"
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            active: !root.running
            icon: root.net?.state === "NeedsLogin" ? "login" : root.running ? "link_off" : "link"
            label: root.net?.state === "NeedsLogin" ? qsTr("Iniciar sesión") : root.running ? qsTr("Desconectar") : qsTr("Conectar")
            onClicked: root.net.state === "NeedsLogin" ? root.center.login("tailscale up") : root.center.plan(["tailscale", root.running ? "disconnect" : "connect"], { label, icon, section: "tailscale", danger: root.running, text: root.running ? qsTr("Tailscale desconectada") : qsTr("Tailscale conectada") })
        }
    }
    Flow {
        id: filters
        visible: status.ready
        anchors { top: card.bottom; topMargin: CortetsuDesign.spacingComfortable }
        width: parent.width
        spacing: CortetsuDesign.spacingCompact
        CenterFilter { id: field; width: Math.min(280, parent.width); placeholderText: qsTr("Nombre, sistema o IP"); onTextEdited: root.filter = text; onCleared: root.filter = ""; onDown: rows.forceActiveFocus(); onAccepted: rows.forceActiveFocus() }
        CortetsuButton { pill: true; active: root.onlineOnly; icon: "wifi"; label: qsTr("En línea"); onClicked: root.onlineOnly = !root.onlineOnly }
    }
    CenterList {
        id: rows
        objectName: "tailscaleList"
        anchors { top: filters.bottom; topMargin: CortetsuDesign.spacingStandard; bottom: parent.bottom; left: parent.left; right: panel.visible ? panel.left : parent.right; rightMargin: panel.visible ? CortetsuDesign.spacingSection : 0 }
        center: root.center
        client: status
        model: root.shown
        emptyIcon: "lan"
        emptyTitle: root.filter || root.onlineOnly ? qsTr("Ninguna máquina con este filtro") : qsTr("Ninguna máquina")
        emptyAction: root.filter || root.onlineOnly ? qsTr("Quitar el filtro") : ""
        onEmptyActivated: { root.filter = ""; root.onlineOnly = false; field.clear(); }
        delegate: CenterRow {
            required property var modelData
            icon: ({ android: "smartphone", ios: "smartphone", windows: "desktop_windows", macos: "laptop_mac" })[String(modelData.os).toLowerCase()] ?? "computer"
            iconColor: modelData.online ? CortetsuDesign.colorSuccess : CortetsuDesign.colorOnSurfaceVariant
            title: modelData.name
            detail: [modelData.os, modelData.ips[0]].filter(text => text).join(" · ")
            badge: modelData.self ? qsTr("Este equipo") : modelData.exitNode ? qsTr("Nodo de salida") : ""
            meta: modelData.online ? qsTr("En línea") : modelData.lastSeen ? qsTr("Vista %1").arg(Words.ago(modelData.lastSeen)) : qsTr("Sin conexión")
            selected: root.machine?.id === modelData.id
            onClicked: root.go(modelData.ref)
            function act(): void { root.center.copy(modelData.ips[0], modelData.name); }
            CortetsuButton { compact: true; icon: "content_copy"; tooltipText: qsTr("Copiar la IP (Espacio)"); onClicked: act() }
        }
    }
    Flickable {
        id: panel
        visible: !!root.machine
        width: 300
        anchors { top: rows.top; bottom: parent.bottom; right: parent.right }
        contentHeight: column.implicitHeight
        clip: true
        Column {
            id: column
            width: parent.width
            spacing: CortetsuDesign.spacingCompact
            CortetsuText { width: parent.width; text: root.machine?.name ?? ""; textFormat: Text.PlainText; textSize: CortetsuTypography.titleLargePx; font.weight: Font.DemiBold; wrapMode: Text.WrapAnywhere }
            Repeater {
                model: (root.machine?.ips ?? []).concat(root.machine?.dnsName ? [root.machine.dnsName] : [])
                CenterRow { required property string modelData; width: column.width; implicitHeight: 40; activeFocusOnTab: true; icon: "content_copy"; title: modelData; Accessible.name: qsTr("Copiar %1").arg(modelData); Keys.onReturnPressed: clicked(); onClicked: root.center.copy(modelData, qsTr("Dirección")) }
            }
            CortetsuFact { width: parent.width; visible: !!root.machine?.user; icon: "person"; label: qsTr("De"); value: root.machine?.user ?? "" }
            CortetsuFact { width: parent.width; visible: !!root.machine?.relay; icon: "swap_horiz"; label: qsTr("Repetidor"); value: root.machine?.relay ?? "" }
            CortetsuButton { width: parent.width; visible: !!root.machine && !root.machine.self; active: true; disabled: !root.running || ping.loading; icon: "network_ping"; label: ping.loading ? qsTr("Midiendo…") : qsTr("Medir la latencia"); onClicked: { const asked = ["tailscale", "ping", root.machine.ips[0]]; if (JSON.stringify(ping.args) === JSON.stringify(asked)) ping.reload(); else ping.args = asked; } }
            CortetsuText { width: parent.width; visible: text.length > 0; text: ping.error ? ping.error.message : ping.ready ? qsTr("%1 ms, por %2").arg(ping.data.latencyMs).arg(ping.data.via) : ""; wrapMode: Text.WordWrap; color: CortetsuDesign.colorOnSurfaceVariant }
        }
    }
}
