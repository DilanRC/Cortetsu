import QtQml
import Quickshell
import Quickshell.Io

// The last text this generation read or wrote of one of its own files, for
// when an older one writes over it (CarryOver.js). Private: its folder opens
// for its owner only. Without it nothing is recovered and nothing else fails.
//
// File: { schema, version, generation, profile, revision, data }. 7.1 reads and
// writes the same without `version` nor `profile`: those are used as they are.
QtObject {
    id: root

    required property string name
    readonly property string folder: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/compat`
    // What is known to be on disk. "pending": the last text is not there yet,
    // which says nothing of the file it is a copy of.
    property var entry: null
    property string state: "idle"
    // Why what was found is not used by itself: "damaged", or "profile" when it
    // comes from another user or machine (`foreign` has it). It is set aside,
    // never dropped.
    property string doubt: ""
    property var foreign: null

    property bool read: false
    property bool ready: false
    property string found: ""
    // The text that should be there, and the one on its way.
    property var wanted: null
    property var sending: null

    // Who it belongs to, told apart from others and naming nobody.
    readonly property string profile: Qt.md5(`cortetsu ${machine.text().trim()} ${Quickshell.env("HOME")} ${Quickshell.env("XDG_CONFIG_HOME") ?? ""}`)

    function plain(value: var): bool { return !!value && typeof value === "object" && !Array.isArray(value); }
    function recall(): var {
        if (!read) {
            read = true;
            file.reload();
            found = file.text();
            let said = null;
            try { said = JSON.parse(found); } catch (damaged) {}
            if (!found)
                return null;
            if (!plain(said) || said.schema !== 1 || !plain(said.data)) {
                doubt = "damaged";
            } else if (said.profile !== undefined && said.profile !== profile) {
                doubt = "profile";
                foreign = said.data;
            } else {
                entry = said;
            }
        }
        return entry?.data ?? null;
    }
    // `raw`: what is on disk now.
    function keep(raw: string): void {
        let data = null;
        try { data = JSON.parse(raw); } catch (damaged) {}
        if (!plain(data))
            return;
        const before = recall();
        wanted = data;
        if (sending)
            return;
        if (before && JSON.stringify(before) === JSON.stringify(data)) {
            state = "kept";
            return;
        }
        send();
    }
    // Once, and only what is current.
    function retry(): void { if (state === "pending" && wanted) send(); }

    function send(): void {
        state = "saving";
        let made = {};
        try { made = JSON.parse(build.text()); } catch (fromSource) {}
        sending = { schema: 1, version: made.repositoryRevision ?? "", generation: made.buildId ?? "", profile,
            revision: (Number.isInteger(entry?.revision) ? entry.revision : 0) + 1, data: wanted };
        if (ready) {
            write();
        } else {
            folders.command = ["mkdir", "-p", "-m", "700", "--", folder];
            folders.running = true;
        }
    }
    function write(): void {
        const text = JSON.stringify(sending);
        file.reload();
        // FileView writes nothing, and answers nothing, for what it has.
        if (file.text() === text)
            answered(true);
        else
            file.setText(text);
    }
    // It counts once it can be read back.
    function answered(ok: bool): void {
        const mine = sending;
        if (!mine)
            return;
        sending = null;
        file.reload();
        if (ok && file.text() === JSON.stringify(mine)) {
            entry = mine;
            state = "kept";
        } else {
            state = "pending";
        }
        // Another came meanwhile: an answer to this one says nothing of it.
        if (wanted !== mine.data)
            Qt.callLater(send);
    }

    readonly property Process folders: Process {
        // startup inventory: cortetsu:compat-folder
        id: folders
        property bool failed: true
        onExited: code => failed = code !== 0
        onRunningChanged: {
            if (running)
                return;
            const step = command[0], wrong = failed;
            failed = true;
            if (wrong)
                Qt.callLater(root.answered, false);
            else if (step === "mkdir")
                Qt.callLater(root.close);
            else
                Qt.callLater(root.open);
        }
    }
    // It may have been there before, open to others.
    function close(): void {
        folders.command = ["chmod", "-R", "go=", "--", folder];
        folders.running = true;
    }
    function open(): void {
        ready = true;
        if (!doubt || !found) {
            write();
            return;
        }
        // Named after what it says: another one later does not take its place.
        aside.path = `${folder}/${name}.apartada-${Qt.md5(found).slice(0, 8)}.json`;
        aside.reload();
        if (aside.text() === found)
            asideKept();
        else
            aside.setText(found);
    }
    function asideKept(): void {
        found = "";
        write();
    }

    readonly property FileView build: FileView {
        path: `${Quickshell.shellDir}/BUILD.json`
        preload: false
        blockAllReads: true
        printErrors: false
    }
    readonly property FileView machine: FileView {
        path: "/etc/machine-id"
        preload: false
        blockAllReads: true
        printErrors: false
    }
    // What is not used is left here before its place is taken.
    readonly property FileView aside: FileView {
        preload: false
        blockAllReads: true
        printErrors: false
        atomicWrites: true
        onSaved: Qt.callLater(root.asideKept)
        onSaveFailed: { root.ready = false; Qt.callLater(root.answered, false); }
    }
    readonly property FileView file: FileView {
        path: `${root.folder}/${root.name}.json`
        preload: false
        blockAllReads: true
        printErrors: false
        atomicWrites: true
        onSaved: Qt.callLater(root.answered, true)
        onSaveFailed: Qt.callLater(root.answered, false)
    }
}
