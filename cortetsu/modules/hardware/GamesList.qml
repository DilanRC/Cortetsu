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

    // How it was played. An older entry, or one that ended without the shell,
    // does not say.
    function how(game: var): string {
        const seen = game.context;
        if (!seen)
            return qsTr("sin datos de cómo se jugó");
        // The same reasons as the notice at the end of the game (games.rs, words).
        // A list that came through a model is no Array to Array.isArray.
        const reasons = { window: qsTr("el tamaño de la ventana"), limit: qsTr("el límite de FPS"), profile: qsTr("el perfil de energía"), power: qsTr("la corriente") };
        const named = Array.from(game.changed ?? []).map(key => reasons[key] ?? "").filter(Boolean);
        const changed = named.length > 0 ? qsTr("no se compara con la anterior: cambió %1").arg(named.join(", ")) : "";
        return [seen.window, seen.limit ? qsTr("límite de %1 FPS").arg(seen.limit) : "",
            ({ "power-saver": qsTr("Ahorro"), balanced: qsTr("Equilibrado"), performance: qsTr("Rendimiento") })[seen.profile] ?? "",
            seen.power === "battery" ? qsTr("con batería") : "", changed].filter(Boolean).join(" · ");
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
                Number.isFinite(modelData.low_fps) ? qsTr("1 % peor: %1").arg(Math.round(modelData.low_fps)) : "", Format.celsius(modelData.temp_c),
                Format.duration(modelData.seconds), CortetsuRegional.formatDate(new Date(modelData.ended * 1000), "dayMonth", false), root.how(modelData)])
        }
    }
}
