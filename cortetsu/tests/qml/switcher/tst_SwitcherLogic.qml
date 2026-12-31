import QtQuick
import QtTest
import "../../../modules/switcher/SwitcherLogic.js" as Logic

TestCase {
    name: "SwitcherLogic"

    function win(address, cls, extra) {
        return Object.assign({ address, class: cls, initialClass: cls, title: cls, workspaceId: 1, workspaceName: "1",
            monitor: "eDP-1", pid: 100, focusHistoryID: 5, urgent: false, audio: false }, extra || {});
    }

    function addresses(records) {
        return records.map(r => r.address);
    }

    // --- order and initial selection --------------------------------------
    function test_order_puts_the_shells_own_recency_first() {
        const list = [win("a", "kitty", { recency: 2 }), win("b", "kitty", { recency: 0 }), win("c", "kitty", { recency: 1 })];
        compare(addresses(Logic.order(list)).join(), "b,c,a");
    }

    function test_order_falls_back_to_focus_history_for_unseen_windows() {
        const list = [win("old", "x", { focusHistoryID: 4, recency: -1 }), win("seen", "x", { recency: 3, focusHistoryID: 9 }),
            win("older", "x", { focusHistoryID: 7 })];
        // Seen by the shell beats any history id; the rest follow it.
        compare(addresses(Logic.order(list)).join(), "seen,old,older");
    }

    function test_order_is_stable_for_ties_and_missing_history() {
        const list = [win("a", "x", { focusHistoryID: NaN }), win("b", "x", { focusHistoryID: NaN }), win("c", "x", { focusHistoryID: 0 })];
        compare(addresses(Logic.order(list)).join(), "c,a,b");
        compare(Logic.order(null).length, 0);
    }

    function test_initial_index_is_the_previous_window() {
        compare(Logic.initialIndex(4, false), 1);
        compare(Logic.initialIndex(2, false), 1);
    }

    function test_initial_index_with_one_or_no_window() {
        compare(Logic.initialIndex(1, false), 0);
        compare(Logic.initialIndex(1, true), 0);
        compare(Logic.initialIndex(0, false), -1);
    }

    function test_shift_alt_tab_opens_on_the_oldest_window() {
        compare(Logic.initialIndex(5, true), 4);
    }

    function test_step_wraps_both_ways() {
        compare(Logic.step(3, 1, 4), 0);
        compare(Logic.step(0, -1, 4), 3);
        compare(Logic.step(-1, 1, 4), 1);
        compare(Logic.step(0, 1, 0), -1);
    }

    // --- letters and same app -----------------------------------------------
    function test_letter_jumps_to_the_next_app_starting_with_it_cyclically() {
        const list = [win("1", "kitty"), win("2", "firefox"), win("3", "Kate"), win("4", "firefox")];
        compare(Logic.letterJump(list, 0, "f"), 1);
        compare(Logic.letterJump(list, 1, "f"), 3);
        compare(Logic.letterJump(list, 3, "f"), 1, "wraps past the end");
        compare(Logic.letterJump(list, 0, "k"), 2, "the class is compared without case");
    }

    function test_letter_matches_the_app_name_of_a_reverse_dns_class() {
        const list = [win("1", "kitty"), win("2", "org.kde.dolphin"), win("3", "com.anthropic.Claude")];
        compare(Logic.letterJump(list, 0, "d"), 1);
        compare(Logic.letterJump(list, 0, "c"), 2);
        compare(Logic.letterJump(list, 0, "o"), 1, "the full class counts too");
    }

    function test_letter_without_match_or_a_lone_match_keeps_the_selection() {
        const list = [win("1", "kitty"), win("2", "firefox")];
        compare(Logic.letterJump(list, 0, "z"), -1);
        compare(Logic.letterJump(list, 1, "f"), 1, "the selected window is its own only match");
        compare(Logic.letterJump(list, 0, "ff"), -1);
    }

    function test_same_app_cycles_only_windows_of_the_selected_class() {
        const list = [win("1", "kitty"), win("2", "firefox"), win("3", "kitty"), win("4", "kitty"), win("5", "Firefox")];
        compare(Logic.sameApp(list, 0, 1), 2);
        compare(Logic.sameApp(list, 2, 1), 3);
        compare(Logic.sameApp(list, 3, 1), 0, "wraps");
        compare(Logic.sameApp(list, 0, -1), 3);
        compare(Logic.sameApp(list, 1, 1), 4, "the class is compared without case");
    }

    function test_same_app_with_a_single_window_stays() {
        compare(Logic.sameApp([win("1", "kitty"), win("2", "firefox")], 0, 1), 0);
        compare(Logic.sameApp([], 0, 1), 0);
    }

    // --- closing and moving ---------------------------------------------------
    function test_closing_the_selected_window_selects_its_successor() {
        const list = [win("1", "a"), win("2", "b"), win("3", "c")];
        const result = Logic.afterClose(list, 1, 1);
        compare(addresses(result.records).join(), "1,3");
        compare(result.index, 1);
    }

    function test_closing_the_last_window_selects_the_new_last() {
        const result = Logic.afterClose([win("1", "a"), win("2", "b"), win("3", "c")], 2, 2);
        compare(result.index, 1);
    }

    function test_closing_an_earlier_window_keeps_the_same_window_selected() {
        const result = Logic.afterClose([win("1", "a"), win("2", "b"), win("3", "c")], 2, 0);
        compare(result.index, 1);
        compare(result.records[result.index].address, "3");
    }

    function test_closing_a_later_window_keeps_the_selection() {
        const result = Logic.afterClose([win("1", "a"), win("2", "b"), win("3", "c")], 0, 2);
        compare(result.index, 0);
    }

    function test_windows_that_close_by_themselves() {
        const list = [win("1", "a"), win("2", "b"), win("3", "c"), win("4", "d")];
        let result = Logic.withoutGone(list, 2, record => !["1", "3"].includes(record.address));
        compare(addresses(result.records).join(), "2,4");
        compare(result.records[result.index].address, "4", "the next one takes the place");
        result = Logic.withoutGone(list, 1, record => record.address !== "4");
        compare(result.records[result.index].address, "2");
        compare(Logic.withoutGone(list, 1, () => false).index, -1);
    }

    function test_closing_the_only_window_leaves_nothing() {
        const result = Logic.afterClose([win("1", "a")], 0, 0);
        compare(result.records.length, 0);
        compare(result.index, -1);
    }

    function test_closing_out_of_range_changes_nothing() {
        const list = [win("1", "a")];
        const result = Logic.afterClose(list, 0, 5);
        compare(result.records.length, 1);
        compare(result.index, 0);
    }

    function test_moving_a_window_updates_only_its_record() {
        const list = [win("1", "a"), win("2", "b")];
        const moved = Logic.withWorkspace(list, 1, 15, "HDMI-A-1");
        compare(moved[0].workspaceId, 1);
        compare(moved[1].workspaceId, 15);
        compare(moved[1].monitor, "HDMI-A-1");
        compare(list[1].workspaceId, 1, "the input is not changed");
        compare(Logic.withWorkspace(list, 0, 7, "")[0].monitor, "eDP-1", "an unknown monitor is kept");
    }

    // --- reconcileWorkspace (F3 I-5) --------------------------------------
    function live(address, id, monitor) {
        return { address, workspaceId: id, workspaceName: String(id), monitor: monitor || "eDP-1" };
    }

    function test_reconcile_keeps_an_accepted_move() {
        const list = Logic.withWorkspace([win("0xa", "x"), win("0xb", "x")], 1, 3, "eDP-1");
        verify(Logic.reconcileWorkspace(list, [live("0xa", 1), live("0xb", 3)]) === list, "same array when nothing differs");
    }

    function test_reconcile_undoes_a_move_hyprland_refused() {
        const list = Logic.withWorkspace([win("0xa", "x"), win("0xb", "x")], 1, 3, "HDMI-A-1");
        const fixed = Logic.reconcileWorkspace(list, [live("0xa", 1), live("0xb", 1)]);
        compare(fixed[1].workspaceId, 1);
        compare(fixed[1].workspaceName, "1");
        compare(fixed[1].monitor, "eDP-1");
        compare(fixed[0], list[0], "the other records are untouched");
        compare(list[1].workspaceId, 3, "the input is not changed");
    }

    function test_reconcile_follows_a_move_to_another_workspace_than_asked() {
        const list = Logic.withWorkspace([win("0xa", "x")], 0, 3, "eDP-1");
        compare(Logic.reconcileWorkspace(list, [live("0xA", 5, "DP-1")])[0].workspaceId, 5);
    }

    function test_reconcile_leaves_a_window_that_closed_in_between() {
        const list = Logic.withWorkspace([win("0xa", "x"), win("0xb", "x")], 1, 3, "eDP-1");
        verify(Logic.reconcileWorkspace(list, [live("0xa", 1)]) === list);
        verify(Logic.reconcileWorkspace(list, []) === list);
        compare(Logic.reconcileWorkspace(null, null).length, 0);
        verify(Logic.reconcileWorkspace(list, null) === list);
    }

    function test_workspace_badge_is_the_number_or_s_for_special() {
        compare(Logic.workspaceBadge(win("1", "a", { workspaceId: 12, workspaceName: "12" })), "12");
        compare(Logic.workspaceBadge(win("1", "a", { workspaceId: -99, workspaceName: "special:magic" })), "S");
    }

    // --- audio ---------------------------------------------------------------
    function test_audio_matches_by_process_id() {
        verify(Logic.matchAudio([{ pid: 4242, binary: "other" }], win("1", "mpv", { pid: 4242 })));
        verify(!Logic.matchAudio([{ pid: 4243, binary: "other" }], win("1", "mpv", { pid: 4242 })));
    }

    function test_audio_falls_back_to_the_binary_name_ignoring_case() {
        verify(Logic.matchAudio([{ pid: 1, binary: "Firefox" }], win("1", "firefox", { pid: 4242 })));
        verify(Logic.matchAudio([{ pid: 1, binary: "dolphin" }], win("1", "org.kde.dolphin", { pid: 4242 })));
        verify(!Logic.matchAudio([{ pid: 1, binary: "spotify" }], win("1", "firefox", { pid: 4242 })));
    }

    function test_audio_ignores_unusable_ids_and_empty_names() {
        verify(!Logic.matchAudio([{ pid: NaN, binary: "" }], win("1", "mpv", { pid: NaN })));
        verify(!Logic.matchAudio([{ pid: 0, binary: "" }], win("1", "mpv", { pid: 0 })));
        verify(!Logic.matchAudio([], win("1", "mpv")));
        verify(!Logic.matchAudio(null, win("1", "mpv")));
    }

    function test_a_browser_with_a_separate_audio_process_does_not_match() {
        // The documented limit: chromium plays from its audio service process,
        // whose pid and binary name belong to no window.
        verify(!Logic.matchAudio([{ pid: 9001, binary: "chrome" }], win("1", "google-chrome", { pid: 8000 })));
    }

    // --- keys ----------------------------------------------------------------
    readonly property int alt: Qt.AltModifier
    readonly property int shift: Qt.ShiftModifier

    function test_alt_release_confirms() {
        compare(Logic.keyAction(Qt.Key_Alt, Qt.NoModifier, "", 64).type, "release");
    }

    function test_enter_confirms_and_escape_cancels_with_or_without_alt() {
        for (const mods of [Qt.NoModifier, alt]) {
            compare(Logic.keyAction(Qt.Key_Return, mods, "", 36).type, "commit");
            compare(Logic.keyAction(Qt.Key_Enter, mods, "", 104).type, "commit");
            compare(Logic.keyAction(Qt.Key_Escape, mods, "", 9).type, "cancel");
        }
    }

    function test_any_other_key_without_alt_means_alt_is_gone() {
        for (const key of [Qt.Key_A, Qt.Key_Tab, Qt.Key_Left, Qt.Key_Q, Qt.Key_1, Qt.Key_Space])
            compare(Logic.keyAction(key, Qt.NoModifier, "x", 0).type, "altGone", `key ${key}`);
        compare(Logic.keyAction(Qt.Key_Tab, shift, "", 23).type, "altGone", "Shift alone is not Alt");
    }

    function test_tab_backtab_and_arrows_move_the_selection() {
        compare(Logic.keyAction(Qt.Key_Tab, alt, "", 23).delta, 1);
        compare(Logic.keyAction(Qt.Key_Tab, alt | shift, "", 23).delta, -1);
        compare(Logic.keyAction(Qt.Key_Backtab, alt | shift, "", 23).delta, -1);
        compare(Logic.keyAction(Qt.Key_Backtab, alt, "", 23).delta, -1);
        compare(Logic.keyAction(Qt.Key_Right, alt, "", 114).delta, 1);
        compare(Logic.keyAction(Qt.Key_Left, alt, "", 113).delta, -1);
        compare(Logic.keyAction(Qt.Key_Tab, alt, "", 23).type, "step");
        compare(Logic.keyAction(Qt.Key_Down, alt, "", 116).type, "row");
        compare(Logic.keyAction(Qt.Key_Down, alt, "", 116).delta, 1);
        compare(Logic.keyAction(Qt.Key_Up, alt, "", 111).delta, -1);
    }

    function test_grave_is_the_same_app_key_by_symbol_or_by_scan_code() {
        compare(Logic.keyAction(Qt.Key_QuoteLeft, alt, "`", 49).type, "sameApp");
        // latam names the physical key left of 1 differently; the scan code still says grave.
        compare(Logic.keyAction(Qt.Key_Bar, alt, "|", 49).type, "sameApp");
        compare(Logic.keyAction(Qt.Key_QuoteLeft, alt | shift, "~", 49).delta, -1);
        compare(Logic.keyAction(Qt.Key_QuoteLeft, alt, "`", 49).delta, 1);
    }

    function test_q_closes_and_digits_move() {
        compare(Logic.keyAction(Qt.Key_Q, alt, "q", 24).type, "close");
        const one = Logic.keyAction(Qt.Key_1, alt, "1", 10);
        compare(one.type, "move");
        compare(one.slot, 0);
        compare(Logic.keyAction(Qt.Key_9, alt, "9", 18).slot, 8);
        compare(Logic.keyAction(Qt.Key_0, alt, "0", 19).slot, 9, "0 is the tenth");
    }

    function test_letters_jump_by_text_or_by_key() {
        const a = Logic.keyAction(Qt.Key_B, alt, "b", 56);
        compare(a.type, "letter");
        compare(a.letter, "b");
        compare(Logic.keyAction(Qt.Key_B, alt, "", 56).letter, "b", "no text: the key code");
        compare(Logic.keyAction(Qt.Key_N, alt, "ñ", 57).letter, "ñ");
    }

    function test_other_chords_do_nothing() {
        compare(Logic.keyAction(Qt.Key_A, alt | Qt.ControlModifier, "a", 38).type, "none");
        compare(Logic.keyAction(Qt.Key_A, alt | Qt.MetaModifier, "a", 38).type, "none");
        compare(Logic.keyAction(Qt.Key_F5, alt, "", 71).type, "none");
        compare(Logic.keyAction(Qt.Key_1, alt | shift, "!", 10).type, "none");
    }
}
