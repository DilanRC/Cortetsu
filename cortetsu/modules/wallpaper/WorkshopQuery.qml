import QtQuick
import Quickshell
import Quickshell.Io

// One `cortetsu-orbital workshop browse` query: the page, then one `thumb`
// line per thumbnail as it lands in the helper's cache. Nothing runs until
// run() is called; a second run() while one is in flight restarts it with the
// new arguments (typing and filter changes coalesce). Used by the Workshop
// grid and by each row of Descubrir.
Item {
    id: root

    property string helper: Quickshell.env("HOME") + "/.local/bin/cortetsu-orbital"
    property var args: []
    property var items: []
    property var thumbs: ({})
    property int pages: 0
    property real total: 0
    property bool stale: false
    property bool loading: false
    property bool pending: false
    property string errorCode: ""
    property string errorText: ""
    // The page arrived (not the thumbnails): the owner resets its scroll.
    signal pageLoaded()

    visible: false

    function run(): void {
        if (browse.running) {
            root.pending = true;
            browse.running = false;
            return;
        }
        root.pending = false;
        root.loading = true;
        root.errorCode = "";
        root.errorText = "";
        browse.command = [root.helper].concat(root.args);
        browse.running = true;
    }

    // startup inventory: cortetsu:orbital-workshop-browse (on open only)
    Process {
        id: browse
        stdout: SplitParser {
            onRead: line => {
                // Stopped for another one: what it still had to say is not the answer.
                if (root.pending) return;
                let message;
                try { message = JSON.parse(line); } catch (_) { return; }
                if (message.event === "page") {
                    root.items = message.items || [];
                    root.pages = message.pages || 0;
                    root.total = message.total || 0;
                    root.stale = message.stale === true;
                    const thumbs = {};
                    for (const item of root.items) if (item.thumbnail) thumbs[item.id] = item.thumbnail;
                    root.thumbs = thumbs;
                    root.loading = false;
                    root.pageLoaded();
                    if (message.warning) { root.errorCode = message.warning.code; root.errorText = message.warning.message; }
                } else if (message.event === "thumb") {
                    const thumbs = Object.assign({}, root.thumbs);
                    thumbs[message.id] = message.path;
                    root.thumbs = thumbs;
                } else if (message.event === "error") {
                    root.errorCode = message.code;
                    root.errorText = message.message;
                    root.loading = false;
                }
            }
        }
        onExited: code => {
            if (root.pending) { Qt.callLater(root.run); return; }
            root.loading = false;
            if (code !== 0 && !root.errorCode) {
                root.errorCode = "runtime";
                root.errorText = qsTr("El runtime de Orbital no respondió");
            }
        }
    }
}
