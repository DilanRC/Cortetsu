import QtQuick
import QtTest
import "../../../modules/CortetsuFullscreen.js" as Fullscreen

// OMEN, Fn+Esc and idle hold check the focused workspace's windows
// (CortetsuHypr.focusedFullscreen) for a fullscreen one.
TestCase {
    name: "OmenFullscreen"

    function windows(...states) {
        return states.map(fullscreen => ({ fullscreen }));
    }

    function test_normal_windows_open_the_center() {
        verify(!Fullscreen.hasFullscreen(windows(0, 0)));
        verify(!Fullscreen.hasFullscreen(windows()));
    }

    function test_maximized_window_is_not_fullscreen() {
        verify(!Fullscreen.hasFullscreen(windows(1)));
    }

    function test_fullscreen_game_blocks_the_key() {
        verify(Fullscreen.hasFullscreen(windows(0, 2)));
        verify(Fullscreen.hasFullscreen(windows(3)));
    }

    function test_unknown_state_never_blocks() {
        verify(!Fullscreen.hasFullscreen(undefined));
        verify(!Fullscreen.hasFullscreen([null, {}]));
    }

    function test_open_special_workspace_covers_the_other() {
        const game = { name: "1" }, special = { name: "special:notes" };
        const monitor = name => ({ activeWorkspace: game, lastIpcObject: { specialWorkspace: { name } } });
        compare(Fullscreen.shownWorkspace(monitor(""), [game, special]), game);
        compare(Fullscreen.shownWorkspace(monitor("special:notes"), [game, special]), special);
        compare(Fullscreen.shownWorkspace(monitor("special:gone"), [game]), undefined);
        compare(Fullscreen.shownWorkspace(null, [game]), undefined);
    }
}
