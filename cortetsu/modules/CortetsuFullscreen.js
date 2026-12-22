.pragma library

// Whether one of `toplevels` (Hyprland lastIpcObjects) is fullscreen: state 2
// or 3; 1 is maximized. Callers pass the focused workspace's windows, so a
// game fullscreen on another monitor is not interrupted.
function hasFullscreen(toplevels) {
    return (toplevels ?? []).some(toplevel => (toplevel?.fullscreen ?? 0) > 1);
}

// The workspace a monitor shows: the special one, when open, covers the other.
function shownWorkspace(monitor, workspaces) {
    const special = monitor?.lastIpcObject?.specialWorkspace?.name ?? "";
    return special ? workspaces.find(workspace => workspace.name === special) : monitor?.activeWorkspace;
}
