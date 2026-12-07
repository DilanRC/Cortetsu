import QtQuick
import QtTest
import "../../../modules/CortetsuHyprEventPolicy.js" as HyprEventPolicy

TestCase {
    name: "CortetsuHyprEventPolicy"

    function test_native_title_and_focus_events_do_not_request_toplevel_refreshes() {
        for (const name of ["windowtitle", "activewindow", "windowtitlev2", "activewindowv2"]) {
            const plan = HyprEventPolicy.refreshPlan(name);
            compare(plan.refreshMonitors, false, name);
            compare(plan.refreshWorkspaces, false, name);
            compare(plan.refreshToplevels, false, name);
        }
    }

    function test_window_inventory_changes_refresh_toplevels_and_workspaces() {
        for (const name of ["openwindow", "closewindow", "movewindow"]) {
            const plan = HyprEventPolicy.refreshPlan(name);
            compare(plan.refreshMonitors, false, name);
            compare(plan.refreshWorkspaces, true, name);
            compare(plan.refreshToplevels, true, name);
        }
    }

    function test_workspace_and_focus_legacy_events_refresh_compositor_models() {
        for (const name of ["workspace", "moveworkspace", "activespecial", "focusedmon"]) {
            const plan = HyprEventPolicy.refreshPlan(name);
            compare(plan.refreshMonitors, true, name);
            compare(plan.refreshWorkspaces, true, name);
            compare(plan.refreshToplevels, false, name);
        }
    }

    function test_monitor_legacy_events_refresh_only_monitors() {
        for (const name of ["monitoradded", "monitorremoved"]) {
            const plan = HyprEventPolicy.refreshPlan(name);
            compare(plan.refreshMonitors, true, name);
            compare(plan.refreshWorkspaces, false, name);
            compare(plan.refreshToplevels, false, name);
        }
    }

    function test_fullscreen_pin_float_minimize_and_groups_refresh_toplevels() {
        for (const name of ["fullscreen", "pin", "changefloatingmode", "minimize", "windowgroup"]) {
            const plan = HyprEventPolicy.refreshPlan(name);
            compare(plan.refreshToplevels, true, name);
        }
    }

    function test_unrelated_or_invalid_events_do_not_trigger_queries() {
        for (const name of ["activelayout", "configreloaded", "", null, 7]) {
            const plan = HyprEventPolicy.refreshPlan(name);
            compare(plan.refreshMonitors, false);
            compare(plan.refreshWorkspaces, false);
            compare(plan.refreshToplevels, false);
        }
    }

    function test_fallback_stream_refreshes_events_quickshell_no_longer_applies() {
        compare(HyprEventPolicy.refreshPlan("activewindowv2", false).refreshToplevels, true);
        compare(HyprEventPolicy.refreshPlan("windowtitlev2", false).refreshToplevels, true);
        // The legacy aliases duplicate the v2 events, also in fallback.
        compare(HyprEventPolicy.refreshPlan("windowtitle", false).refreshToplevels, false);
        compare(HyprEventPolicy.refreshPlan("workspace", false).refreshMonitors, true);
        // Other v2 duplicates stay covered by their legacy event.
        for (const name of ["workspacev2", "focusedmonv2", "createworkspacev2"])
            compare(HyprEventPolicy.refreshPlan(name, false).refreshToplevels, false, name);
    }

    function test_parse_event_line_accepts_only_hyprland_frames() {
        compare(HyprEventPolicy.parseEventLine("workspace>>2"), { name: "workspace", data: "2" });
        compare(HyprEventPolicy.parseEventLine("openwindow>>a,1,c,t>>x").data, "a,1,c,t>>x");
        compare(HyprEventPolicy.parseEventLine("monitoradded>>"), { name: "monitoradded", data: "" });
        for (const bad of ["", ">>x", "no separator", "BAD>>y", "a b>>c", null, "x".repeat(65537)])
            compare(HyprEventPolicy.parseEventLine(bad), null, String(bad).slice(0, 20));
    }

    function test_monitor_of_event() {
        compare(HyprEventPolicy.monitorOf("focusedmon", "DP-1,3"), "DP-1");
        compare(HyprEventPolicy.monitorOf("focusedmonv2", "eDP-1,5"), "eDP-1");
        compare(HyprEventPolicy.monitorOf("monitoradded", "HDMI-A-1"), "HDMI-A-1");
        compare(HyprEventPolicy.monitorOf("monitoraddedv2", "2,HDMI-A-1,LG"), "HDMI-A-1");
        compare(HyprEventPolicy.monitorOf("monitorremovedv2", "2"), "");
        compare(HyprEventPolicy.monitorOf("moveworkspacev2", "4,4,DP-1"), "DP-1");
        compare(HyprEventPolicy.monitorOf("moveworkspace", "4,eDP-1"), "eDP-1");
        compare(HyprEventPolicy.monitorOf("moveworkspace", "4"), "");
        compare(HyprEventPolicy.monitorOf("workspace", "3"), "");
        compare(HyprEventPolicy.monitorOf("focusedmon", undefined), "");
    }
}
