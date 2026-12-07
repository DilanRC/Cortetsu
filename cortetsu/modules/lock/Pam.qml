pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs.modules
import qs.services

// Authentication of the session lock: the password through PAM plus the
// optional fingerprint and face factors.
//
// Security invariant: the lock is released in releaseAfterSuccess() and
// nowhere else, and only after PAM itself reported success. Failures, errors,
// aborts and unavailable factors never reach that path.
Scope {
    id: root

    enum PamState {
        None,
        Error,
        MaxTries,
        Failed
    }

    required property WlSessionLock lock

    readonly property alias passwd: passwd

    property int state
    property string buffer
    // PAM accepted; the surface plays its transition before the lock opens.
    property bool successPending: false
    // True from Enter until PAM answers.
    readonly property bool checking: passwd.active

    // An attempt was rejected (also when the state does not change).
    signal flashMsg
    signal authenticationSucceeded

    function handleKey(event: KeyEvent): void {
        if (passwd.active || successPending)
            return;

        const submit = event.key === Qt.Key_Enter || event.key === Qt.Key_Return;

        // Enter on an empty field asks for the face factor, if there is one.
        if (submit && buffer.length === 0 && howdy.canAttempt && !howdy.active) {
            howdy.start();
            return;
        }
        if (state === Pam.MaxTries)
            return;

        // Typing a password takes over from the face factor.
        if (howdy.active)
            howdy.abort();

        if (submit) {
            passwd.start();
        } else if (event.key === Qt.Key_Backspace) {
            buffer = (event.modifiers & Qt.ControlModifier) ? "" : buffer.slice(0, -1);
        } else if (/^[^\x00-\x1F\x7F-\x9F]+$/.test(event.text)) {
            buffer += event.text;
        }
    }

    function releaseAfterSuccess(): void {
        if (!successPending)
            return;
        successPending = false;
        fprint.abort();
        howdy.abort();
        root.lock.locked = false;
    }

    // Only PamResult.Success may call this.
    function accept(): void {
        root.successPending = true;
        root.authenticationSucceeded();
    }

    // A rejection resets every factor's visible state except a lockout.
    function clearTransientState(): void {
        for (const holder of [root, fprint, howdy])
            if (holder.state !== Pam.MaxTries)
                holder.state = Pam.None;
    }

    function restartFprint(): void {
        fprint.reset();
        if (fprint.canAttempt)
            fprint.start();
        else
            fprint.abort();
    }

    PamContext {
        id: passwd

        config: "passwd"
        configDirectory: Quickshell.shellPath("assets/pam.d")

        onResponseRequiredChanged: {
            if (!responseRequired)
                return;
            respond(root.buffer);
            root.buffer = "";
        }

        onCompleted: result => {
            if (result === PamResult.Success) {
                root.accept();
                return;
            }
            root.clearTransientState();
            if (result === PamResult.Error)
                root.state = Pam.Error;
            else if (result === PamResult.MaxTries)
                root.state = Pam.MaxTries;
            else if (result === PamResult.Failed)
                root.state = Pam.Failed;
            root.flashMsg();
            passwdSettle.restart();
        }
    }

    Timer {
        id: passwdSettle

        interval: 4000
        onTriggered: {
            if (root.state !== Pam.MaxTries)
                root.state = Pam.None;
        }
    }

    Factor {
        id: fprint

        pamConfig: "fprint"
        probe: ["fprintd-list", Quickshell.env("USER")]
        retryOnFail: true
        enabled: CortetsuConfig.lockEnableFprint
        maxTries: CortetsuConfig.lockMaxFprintTries
        onProbed: root.restartFprint()
    }

    Factor {
        id: howdy

        pamConfig: "howdy"
        probe: ["which", "howdy"]
        enabled: CortetsuConfig.lockEnableHowdy
        maxTries: CortetsuConfig.lockMaxHowdyTries
    }

    Connections {
        function onResumed(): void {
            if (howdy.canAttempt && !howdy.active && CortetsuConfig.lockTriggerHowdyOnWake)
                howdy.start();
        }

        target: CortetsuSession
    }

    // A fresh secure lock starts from a clean slate.
    Connections {
        function onSecureChanged(): void {
            if (!root.lock.secure)
                return;
            fprint.checkAvailable();
            howdy.checkAvailable();
            fprint.reset();
            howdy.reset();
            root.buffer = "";
            root.state = Pam.None;
            root.successPending = false;
        }

        target: root.lock
    }

    Connections {
        function onLockEnableFprintChanged(): void {
            root.restartFprint();
        }

        function onLockEnableHowdyChanged(): void {
            if (!CortetsuConfig.lockEnableHowdy && howdy.active)
                howdy.abort();
        }

        target: CortetsuConfig
    }

    // A non-password factor: a PAM conversation that can be tried repeatedly
    // up to `maxTries`, and only while its helper program exists.
    component Factor: Scope {
        id: factor

        required property string pamConfig
        // argv that exits 0 when the factor is installed and usable.
        required property var probe
        required property bool enabled
        required property int maxTries
        property bool retryOnFail: false

        property bool available: false
        property int tries: 0
        property int errorTries: 0
        property int state: Pam.None
        readonly property bool canAttempt: available && enabled && root.lock.secure && tries < maxTries
        readonly property bool active: conversation.active

        signal probed

        function checkAvailable(): void {
            probeProc.running = true;
        }

        function start(): void {
            conversation.start();
        }

        function abort(): void {
            conversation.abort();
        }

        function reset(): void {
            tries = 0;
            errorTries = 0;
            state = Pam.None;
        }

        PamContext {
            id: conversation

            config: factor.pamConfig
            configDirectory: Quickshell.shellPath("assets/pam.d")

            onCompleted: result => {
                // A factor that is not known to be installed decides nothing.
                if (!factor.available)
                    return;
                if (result === PamResult.Success) {
                    root.accept();
                    return;
                }
                root.clearTransientState();
                if (result === PamResult.Error) {
                    factor.state = Pam.Error;
                    factor.errorTries++;
                    if (factor.errorTries < 5) {
                        conversation.abort();
                        errorRetry.restart();
                    }
                } else if (result === PamResult.MaxTries || result === PamResult.Failed) {
                    factor.tries++;
                    if (factor.tries < factor.maxTries) {
                        factor.state = Pam.Failed;
                        if (factor.retryOnFail)
                            conversation.start();
                    } else {
                        factor.state = Pam.MaxTries;
                        conversation.abort();
                    }
                }
                root.flashMsg();
                settle.restart();
            }
        }

        Timer {
            id: errorRetry

            interval: 800
            onTriggered: conversation.start()
        }

        Timer {
            id: settle

            interval: 4000
            onTriggered: {
                if (factor.state !== Pam.MaxTries)
                    factor.state = Pam.None;
                factor.errorTries = 0;
            }
        }

        Process {
            id: probeProc

            command: factor.probe
            onExited: code => { // qmllint disable signal-handler-parameters
                factor.available = code === 0;
                factor.probed();
            }
        }
    }
}
