pragma ComponentBehavior: Bound

import QtQml
import Quickshell
import Quickshell.Io
import "StoredFile.js" as Stored

// One JSON file of the user's that is never written over blindly. It is
// written only when what is on disk is what was read; a write counts when it
// can be read back; and what could not be understood stays where it is, with
// the readable part saved beside it if somebody asks.
QtObject {
    id: root

    required property string path
    // The last text known to be on disk. `missing`: there is no file, which is
    // not the same as a file with nothing in it.
    property string base: ""
    property bool missing: false
    readonly property bool busy: sending !== null || queued !== null
    // "" or why the last write or copy did not happen: "failed", "conflict".
    property string problem: ""
    // The readable part saved beside the file, or "".
    property string copy: ""

    // reason: "" (`base` holds the text), "denied" or "unreadable".
    signal opened(string reason)
    signal saved(string text)
    signal refused(string reason)
    signal adopted()

    property var sending: null
    property var queued: null
    property bool started: false

    // What is on disk this instant. Small files, and only around a write.
    function peek(): var {
        probe.reason = "";
        probe.reload();
        // Asking for the text is what loads it, and says if it could not.
        const text = probe.text();
        return { missing: probe.reason === "missing", reason: probe.reason === "missing" ? "" : probe.reason, text: probe.reason ? "" : text };
    }
    function same(disk: var): bool { return !disk.reason && disk.missing === missing && disk.text === base; }

    function reread(): void {
        problem = "";
        started = false;
        file.reload();
    }
    // The answer is saved(text) or refused(reason). Several in a row become
    // two: the one on its way and the last.
    function write(text: string): void {
        if (busy) {
            queued = text;
            return;
        }
        problem = "";
        const disk = peek();
        if (!same(disk)) {
            refuse(disk.reason ? "failed" : "conflict");
            return;
        }
        // FileView says nothing when the text is the same.
        if (!missing && text === base) {
            saved(text);
            return;
        }
        sending = text;
        file.setText(text);
    }
    function refuse(reason: string): void {
        sending = null;
        queued = null;
        problem = reason;
        refused(reason);
    }
    function settle(): void {
        if (sending === null)
            return;
        const text = sending;
        const disk = peek();
        if (disk.reason || disk.missing || disk.text !== text) {
            refuse(disk.reason ? "failed" : "conflict");
            return;
        }
        base = text;
        missing = false;
        sending = null;
        saved(text);
        // Not from inside FileView's own signal: it would tell this end again.
        if (queued !== null)
            Qt.callLater(next);
    }
    function next(): void {
        const text = queued;
        queued = null;
        if (text !== null)
            write(text);
    }

    // Waits for what was sent, for who cannot go on without it: whether it is
    // on disk. saved() and refused() are told from in here.
    function flush(): bool {
        while (busy) {
            if (sending === null)
                next();
            else
                file.waitForJob();
        }
        return problem === "";
    }

    // The readable part, in a new private file. The original is not touched.
    function saveCopy(text: string): void { keep("recuperada", text); }
    // Goes on with `text`, after leaving the original beside, byte by byte.
    function adopt(text: string): void {
        if (missing)
            refuse("conflict");
        else
            keep("original", text);
    }
    function keep(word: string, text: string): void {
        if (put.running || put.body !== null || busy)
            return;
        problem = "";
        if (!same(peek())) {
            refuse("conflict");
            return;
        }
        put.body = text;
        put.word = word;
        put.target = "";
        // It makes the file, with a name nobody has and for its owner only.
        put.command = ["mktemp", "--suffix=.json", `${Stored.beside(path, word, new Date())}-XXXX`];
        put.running = true;
    }

    readonly property Process put: Process {
        id: put
        // startup inventory: cortetsu:recovery-copy
        property var body: null
        property string word: ""
        property string target: ""
        readonly property bool original: word === "original"
        stdinEnabled: true
        stdout: StdioCollector { id: made }
        onStarted: {
            if (target && !original)
                write(body);
            stdinEnabled = false;
        }
        onExited: code => {
            stdinEnabled = true;
            if (code !== 0)
                Qt.callLater(root.kept, false);
            else if (!target)
                Qt.callLater(root.fill);
            else
                Qt.callLater(root.kept, true);
        }
    }
    function fill(): void {
        put.target = made.text.trim();
        put.command = put.original ? ["cp", "--", path, put.target] : ["dd", `of=${put.target}`, "status=none"];
        put.running = true;
    }
    function kept(ok: bool): void {
        const text = put.body;
        put.body = null;
        if (!ok) {
            refuse("failed");
        } else if (put.original) {
            adopted();
            write(text);
        } else {
            copy = put.target;
        }
    }
    readonly property FileView probe: FileView {
        property string reason: ""
        path: root.path
        preload: false
        // Also while it is being read again: the text before is of no use here.
        blockAllReads: true
        printErrors: false
        onLoadFailed: error => reason = error === FileViewError.FileNotFound ? "missing" : error === FileViewError.PermissionDenied ? "denied" : "unreadable"
    }
    readonly property FileView file: FileView {
        path: root.path
        blockLoading: false
        atomicWrites: true
        printErrors: false
        onLoaded: root.open("")
        onLoadFailed: error => root.open(error === FileViewError.FileNotFound ? "missing" : error === FileViewError.PermissionDenied ? "denied" : "unreadable")
        onSaved: root.settle()
        onSaveFailed: {
            root.refuse("failed");
            // So that the same text can be sent again.
            Qt.callLater(reload);
        }
    }
    function open(reason: string): void {
        if (started)
            return;
        started = true;
        missing = reason === "missing";
        base = reason ? "" : file.text();
        opened(missing ? "" : reason);
    }
}
