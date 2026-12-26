pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"
import "ClaudeStream.js" as Stream

// A conversation with Claude through the `claude` program of this user and its
// own session. It only talks: no tools, no MCP servers, no settings or hooks.
// Nothing runs until something is asked, and closing the panel does not stop an
// answer.
Singleton {
    id: root

    // { id, role: "user" | "claude", text }, the last answer without what is still coming.
    property var messages: []
    property string partial: ""
    property string error: ""
    property string model: "sonnet"
    // Being written, while the panel goes to a window or back.
    property string draft: ""
    // Of the program, to go on with it: here or in a terminal.
    property string session: ""
    // Not `talk.running`, which only says so once the program has started.
    property bool busy: false
    readonly property string folder: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu`

    function ask(text: string): bool {
        const words = text.trim();
        if (!words || busy)
            return false;
        add("user", words);
        send(words);
        return true;
    }

    // The last question again, after an error.
    function retry(): void {
        if (!busy && error)
            send(talk.words);
    }

    function add(role: string, text: string): void {
        messages = messages.concat([{ id: messages.length, role: role, text: text }]);
    }

    function send(words: string): void {
        error = "";
        partial = "";
        talk.ended = false;
        talk.stopped = false;
        talk.words = words;
        talk.command = ["claude", "-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
            "--tools", "", "--strict-mcp-config", "--setting-sources", "", "--model", model,
            "--system-prompt", `Hablas con la persona que usa este escritorio desde un panel pequeño. Responde en el idioma en que te escriba, breve y al grano, con Markdown sencillo y sin tablas. Aquí no tienes herramientas: no puedes leer archivos, abrir webs ni ejecutar nada; si hace falta, dilo y propón seguir en la terminal. Hoy es ${new Date().toISOString().slice(0, 10)}.`,
            ...(session ? ["--resume", session] : [])];
        talk.stdinEnabled = true;
        busy = true;
        talk.running = true;
    }

    function stop(): void {
        if (!busy)
            return;
        talk.stopped = true;
        talk.running = false;
    }

    function clear(): void {
        stop();
        messages = [];
        partial = "";
        error = "";
        session = "";
    }

    function openTerminal(): void {
        CortetsuProcessLauncher.launchPersistent([...CortetsuConfig.terminalCommand, "claude", ...(session ? ["--resume", session] : [])], folder, "claude");
    }

    function keep(text: string): void {
        partial = "";
        if (text.trim())
            add("claude", text.trim());
    }

    function end(row: var): void {
        if (talk.ended || talk.stopped)
            return;
        talk.ended = true;
        if (row.failed) {
            keep(partial);
            error = Stream.reason(row.answer, complaints.text);
            if (error === "gone")
                session = "";
            return;
        }
        keep(row.answer || partial);
        const last = messages[messages.length - 1];
        if (last.role === "claude" && !CortetsuShellState.allStates().some(state => state?.claude))
            CortetsuToaster.toast(qsTr("Claude ha respondido"), last.text.split("\n")[0].slice(0, 120), "forum");
    }

    // startup inventory: cortetsu:claude-talk (on demand)
    property Process talk: Process {
        property string words: ""
        property bool ended: false
        property bool stopped: false
        workingDirectory: root.folder
        // By its input: the question is not in the list of processes.
        onStarted: {
            write(words);
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                // What was still in the pipe when it was stopped.
                if (talk.stopped)
                    return;
                const row = Stream.read(line);
                if (row?.done)
                    root.end(row);
                else if (row?.session)
                    root.session = row.session;
                else if (row?.text)
                    root.partial += row.text;
            }
        }
        stderr: StdioCollector { id: complaints }
        // Also when the program is not there, which never starts nor exits.
        onRunningChanged: {
            if (running)
                return;
            root.busy = false;
            if (ended)
                return;
            ended = true;
            root.keep(root.partial);
            if (!stopped)
                root.error = Stream.reason("", complaints.text) || "missing";
        }
    }
}
