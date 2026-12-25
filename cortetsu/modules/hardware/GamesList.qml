pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../../components"
import "../../services"
import "../../theme"
import "Format.js" as Format

// The last games and how each one went (GameLogs.qml keeps them).
Column {
    id: root

    property var games: []
    spacing: CortetsuDesign.spacingCompact

    function read(text: string): void {
        let all = [];
        try { all = JSON.parse(text); } catch (_) { }
        root.games = (Array.isArray(all) ? all : []).filter(game => Number.isFinite(game?.fps)).slice(0, 8);
    }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/games/history.json`
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.read(text())
    }

    CortetsuSectionHeader { title: qsTr("Últimas partidas") }
    CortetsuText {
        visible: root.games.length === 0
        width: root.width
        wrapMode: Text.Wrap
        text: qsTr("Aparecerán aquí al terminar un juego abierto con MangoHud")
        color: CortetsuDesign.colorOnSurfaceVariant
    }
    Repeater {
        model: root.games
        delegate: CortetsuText {
            required property var modelData
            objectName: "game"
            width: root.width
            wrapMode: Text.Wrap
            text: Format.join([modelData.game, qsTr("%1 FPS").arg(Math.round(modelData.fps)),
                qsTr("1 % peor: %1").arg(Math.round(modelData.low_fps)), Format.celsius(modelData.temp_c),
                Format.duration(modelData.seconds), CortetsuRegional.formatDate(new Date(modelData.ended * 1000), "dayMonth", false)])
        }
    }
}
