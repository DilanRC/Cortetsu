.pragma library

function emptyPlan() {
    return { refreshMonitors: false, refreshWorkspaces: false, refreshToplevels: false };
}

// selfParsed: Quickshell's own event stream is alive and already applies
// these events. When Cortetsu's fallback stream delivers them instead
// (UMB-02), nothing else will, so they become toplevel refreshes.
function refreshPlan(name, selfParsed = true) {
    const plan = emptyPlan();
    if (typeof name !== "string")
        return plan;

    // Quickshell consumes windowtitlev2 and activewindowv2 itself. Hyprland
    // also emits these legacy aliases when a focused window's title changes;
    // refreshing j/clients for either alias duplicates that model update.
    if (name === "windowtitle" || name === "activewindow" || name.endsWith("v2")) {
        plan.refreshToplevels = !selfParsed && ["windowtitlev2", "activewindowv2"].includes(name);
        return plan;
    }

    if (["workspace", "moveworkspace", "activespecial", "focusedmon"].includes(name)) {
        plan.refreshMonitors = true;
        plan.refreshWorkspaces = true;
    } else if (["openwindow", "closewindow", "movewindow"].includes(name)) {
        plan.refreshWorkspaces = true;
        plan.refreshToplevels = true;
    } else if (name.includes("mon")) {
        plan.refreshMonitors = true;
    } else if (name.includes("workspace")) {
        plan.refreshWorkspaces = true;
    } else if (name.includes("window") || name.includes("group")
               || ["pin", "fullscreen", "changefloatingmode", "minimize"].includes(name)) {
        plan.refreshToplevels = true;
    }
    return plan;
}

// One line of Hyprland's .socket2: "name>>data". Anything else is dropped.
function parseEventLine(line) {
    if (typeof line !== "string" || line.length > 65536)
        return null;
    const split = line.indexOf(">>");
    if (split <= 0)
        return null;
    const name = line.slice(0, split);
    return /^[a-z0-9]+$/.test(name) ? { name, data: line.slice(split + 2) } : null;
}

// What a focus event says is in front: focusedmon "NAME,WORKSPACE" ("?" when
// it has none) and workspace "NAME", which names no monitor. A workspace's
// name may have commas.
function focusOf(name, data) {
    const text = String(data ?? "");
    if (name === "workspace")
        return { monitor: "", workspace: text };
    const comma = text.indexOf(",");
    const workspace = comma < 0 ? "" : text.slice(comma + 1);
    return { monitor: comma < 0 ? text : text.slice(0, comma), workspace: workspace === "?" ? "" : workspace };
}

// Whether the model shows something else. What is not known contradicts nothing.
function contradicts(said, monitor, workspace) {
    const other = (a, b) => !!a && !!b && a !== b;
    return !!said && (other(said.monitor, monitor) || other(said.workspace, workspace));
}

// SPWS-03: the monitor an event is about, so freshness is kept per monitor.
// Hyprland's formats: focusedmon "NAME,WS", focusedmonv2 "NAME,WSID",
// monitoradded/monitorremoved "NAME", their v2 forms "ID,NAME,DESC",
// moveworkspace "WS,MON" and moveworkspacev2 "ID,WS,MON".
function monitorOf(name, data) {
    const fields = String(data ?? "").split(",");
    if (name === "moveworkspace" || name === "moveworkspacev2")
        return fields.length >= 2 ? fields[fields.length - 1] : "";
    if (name === "focusedmon" || name === "focusedmonv2" || name === "monitoradded" || name === "monitorremoved")
        return fields[0] || "";
    if (name === "monitoraddedv2" || name === "monitorremovedv2")
        return fields.length >= 2 ? fields[1] : "";
    return "";
}
