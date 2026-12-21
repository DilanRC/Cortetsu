pragma Singleton

import QtQuick
import Quickshell
import "../modules"

// Compatibility surface for upstream modules while migration continues.
// All backend access is owned by CortetsuHypr and Quickshell.Hyprland.
Singleton {
    id: root

    readonly property var toplevels: CortetsuHypr.toplevels
    readonly property var workspaces: CortetsuHypr.workspaces
    readonly property var monitors: CortetsuHypr.monitors
    readonly property bool usingLua: CortetsuHypr.usingLua
    readonly property var activeToplevel: CortetsuHypr.activeToplevel
    readonly property var focusedWorkspace: CortetsuHypr.focusedWorkspace
    readonly property var focusedMonitor: CortetsuHypr.focusedMonitor
    readonly property int activeWsId: CortetsuHypr.activeWsId
    readonly property bool keyboardKnown: CortetsuHypr.keyboardKnown
    readonly property bool capsLock: CortetsuHypr.capsLock
    readonly property bool numLock: CortetsuHypr.numLock
    readonly property string kbLayoutFull: CortetsuHypr.kbLayoutFull
    readonly property string kbLayout: CortetsuHypr.kbLayout

    function dispatch(request: string): void { CortetsuHypr.dispatch(request); }
    function focusWorkspace(workspace: var): bool { return CortetsuHypr.focusWorkspace(workspace); }
    function toggleSpecialWorkspace(name: string): bool { return CortetsuHypr.toggleSpecialWorkspace(name); }
    function focusWindow(address: string): bool { return CortetsuHypr.focusWindow(address); }
    function closeWindow(address: string): bool { return CortetsuHypr.closeWindow(address); }
    function toggleFloat(address: string): bool { return CortetsuHypr.toggleFloat(address); }
    function togglePin(address: string): bool { return CortetsuHypr.togglePin(address); }
    function killWindow(address: string): bool { return CortetsuHypr.killWindow(address); }
    function moveWindow(address: string, workspace: var, follow: bool): bool { return CortetsuHypr.moveWindow(address, workspace, follow); }
    function moveCursor(x: real, y: real): bool { return CortetsuHypr.moveCursor(x, y); }
    function setDpms(on: bool): bool { return CortetsuHypr.setDpms(on); }
    function exitHyprland(): bool { return CortetsuHypr.exitHyprland(); }
    function monitorFor(screen): var { return CortetsuHypr.monitorFor(screen); }
    function isTaskbarToplevel(client): bool { return CortetsuHypr.isTaskbarToplevel(client); }
}
