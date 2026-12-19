import QtQuick
import QtTest
import "../../../modules/CortetsuToplevels.js" as Toplevels

TestCase {
    name: "CortetsuToplevels"

    readonly property string clients: JSON.stringify([
        { address: "0x564638307770", class: "com.anthropic.Claude" },
        { address: "0x5646381D1E80", class: "kitty" }
    ])

    function test_closed_window_is_not_live() {
        const live = Toplevels.liveAddresses(clients);
        // Addresses the shell kept after Steam and its launcher closed.
        verify(!Toplevels.isLive(live, "0x5646383c7e40"));
        verify(!Toplevels.isLive(live, "564638331270"));
    }

    function test_open_window_matches_either_address_form() {
        const live = Toplevels.liveAddresses(clients);
        verify(Toplevels.isLive(live, "0x564638307770"));
        verify(Toplevels.isLive(live, "564638307770"));
        verify(Toplevels.isLive(live, "5646381d1e80"));
    }

    function test_window_without_address_is_not_live() {
        const live = Toplevels.liveAddresses(clients);
        verify(!Toplevels.isLive(live, ""));
        verify(!Toplevels.isLive(live, undefined));
    }

    function test_no_windows_hides_every_leftover() {
        const live = Toplevels.liveAddresses("[]");
        verify(live !== null);
        verify(!Toplevels.isLive(live, "0x564638307770"));
    }

    function test_unusable_probe_is_told_apart_from_no_windows() {
        compare(Toplevels.liveAddresses(""), null);
        compare(Toplevels.liveAddresses("{\"error\":1}"), null);
        verify(Toplevels.isLive(null, "0x5646383c7e40"));
    }

    // --- urgency from raw events -----------------------------------------
    function test_urgent_event_marks_the_window_in_either_address_form() {
        const urgent = Toplevels.urgentAfter({}, "urgent", "564638307770");
        verify(Toplevels.isUrgent(urgent, "0x564638307770"));
        verify(Toplevels.isUrgent(urgent, "564638307770"));
        verify(!Toplevels.isUrgent(urgent, "0x5646381D1E80"));
    }

    function test_focus_or_close_clears_urgency() {
        const urgent = Toplevels.urgentAfter({}, "urgent", "abc");
        verify(!Toplevels.isUrgent(Toplevels.urgentAfter(urgent, "activewindowv2", "abc"), "0xabc"));
        verify(!Toplevels.isUrgent(Toplevels.urgentAfter(urgent, "closewindow", "abc"), "0xabc"));
        verify(Toplevels.isUrgent(Toplevels.urgentAfter(urgent, "activewindowv2", "def"), "0xabc"), "another window's focus keeps it");
    }

    function test_unrelated_events_return_the_same_object() {
        const urgent = Toplevels.urgentAfter({}, "urgent", "abc");
        verify(Toplevels.urgentAfter(urgent, "workspace", "2") === urgent);
        verify(Toplevels.urgentAfter(urgent, "activewindowv2", "") === urgent);
        verify(Toplevels.urgentAfter(urgent, "urgent", "abc") === urgent, "already urgent");
        verify(Toplevels.urgentAfter(urgent, "activewindowv2", "zzz") === urgent, "nothing to clear");
        verify(!Toplevels.isUrgent(null, "abc"));
    }

    // --- focus recency -----------------------------------------------------
    function test_recency_puts_the_focused_window_first_without_duplicates() {
        let order = [];
        for (const address of ["0xaa", "0xbb", "0xcc", "0xbb"])
            order = Toplevels.touchRecency(order, address);
        compare(order.join(), "bb,cc,aa");
        compare(Toplevels.recencyOf(order, "0xBB"), 0);
        compare(Toplevels.recencyOf(order, "aa"), 2);
        compare(Toplevels.recencyOf(order, "0xzz"), -1);
    }

    function test_recency_keeps_the_same_array_for_the_focused_window_and_bounds_its_size() {
        const order = Toplevels.touchRecency([], "0xaa");
        verify(Toplevels.touchRecency(order, "aa") === order);
        verify(Toplevels.touchRecency(order, "") === order);
        let big = [];
        for (let i = 0; i < 10; ++i)
            big = Toplevels.touchRecency(big, "0x" + i, 4);
        compare(big.length, 4);
        compare(big[0], "9");
    }

    function test_protocol_is_reported_not_guessed() {
        compare(Toplevels.protocolOf({ xwayland: true }), "xwayland");
        compare(Toplevels.protocolOf({ xwayland: false }), "wayland");
        compare(Toplevels.protocolOf({}), "unknown");
        compare(Toplevels.protocolOf(null), "unknown");
        compare(Toplevels.protocolOf({ xwayland: 1 }), "unknown");
    }

    function test_size_is_null_when_unknown() {
        compare(Toplevels.sizeOf({ size: [800, 600] }), { width: 800, height: 600 });
        for (const bad of [undefined, null, {}, { size: [] }, { size: [-1, -1] }, { size: [0, 10] }, { size: [1.5, 2] }])
            compare(Toplevels.sizeOf(bad), null, JSON.stringify(bad));
    }

    // --- focusPlan (UMB-03, HMIN-02) -----------------------------------
    function client(address, ws) {
        return { lastIpcObject: { address: address }, workspace: ws };
    }

    function test_focus_plan_skips_a_window_that_closed() {
        const live = Toplevels.liveAddresses(clients);
        compare(Toplevels.focusPlan(live, client("0x5646383c7e40", { id: 2, name: "2" }), 1), null);
        compare(Toplevels.focusPlan(Toplevels.liveAddresses("[]"), client("0x564638307770", { id: 2, name: "2" }), 1), null);
    }

    function test_focus_plan_switches_to_another_workspace_first() {
        const live = Toplevels.liveAddresses(clients);
        compare(Toplevels.focusPlan(live, client("0x564638307770", { id: 3, name: "3" }), 1),
                { address: "0x564638307770", workspace: 3 });
    }

    function test_focus_plan_does_not_reselect_the_focused_workspace() {
        const live = Toplevels.liveAddresses(clients);
        compare(Toplevels.focusPlan(live, client("0x564638307770", { id: 1, name: "1" }), 1),
                { address: "0x564638307770", workspace: null });
    }

    function test_focus_plan_names_a_special_workspace() {
        const live = Toplevels.liveAddresses(clients);
        compare(Toplevels.focusPlan(live, client("0x564638307770", { id: -99, name: "special:magic" }), 1),
                { address: "0x564638307770", workspace: "special:magic" });
        // Focused id is irrelevant for specials: they are toggled by name.
        compare(Toplevels.focusPlan(live, client("0x564638307770", { id: -99, name: "special:magic" }), -99).workspace, "special:magic");
    }

    function test_focus_plan_carries_a_name_the_parser_would_reject() {
        const live = Toplevels.liveAddresses(clients);
        // Hyprland's legacy parser rejects this name; focusWorkspace() returns
        // false and focusToplevel must stop there (not covered here: this only pins
        // that the plan itself does not filter the name).
        compare(Toplevels.focusPlan(live, client("0x564638307770", { id: -98, name: "special:a,b" }), 1).workspace, "special:a,b");
    }

    function test_focus_plan_lets_everything_through_without_a_live_list() {
        compare(Toplevels.focusPlan(null, client("0x5646383c7e40", { id: 2, name: "2" }), 1),
                { address: "0x5646383c7e40", workspace: 2 });
        compare(Toplevels.focusPlan(null, client("", { id: 2 }), 1), null);
        compare(Toplevels.focusPlan(null, null, 1), null);
        compare(Toplevels.focusPlan(null, client("0xaa", null), 1), { address: "0xaa", workspace: null });
    }
}
