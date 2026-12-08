import QtQuick
import QtTest
import "../../../services/LyricsCache.js" as LyricsCache

TestCase {
    name: "LyricsCache"

    function test_store_keeps_the_most_recent_tracks() {
        let state = { cache: {}, order: [] };
        for (let i = 0; i < 14; ++i)
            state = LyricsCache.store(state.cache, state.order, `t${i}`, { lines: [] });
        compare(state.order.length, 12);
        verify(!("t0" in state.cache));
        verify(!("t1" in state.cache));
        state = LyricsCache.store(state.cache, state.order, "t2", { lines: [1] });
        compare(state.order[state.order.length - 1], "t2");
        compare(Object.keys(state.cache).length, 12);
    }

    function test_a_failure_is_retried_after_the_window() {
        const failed = LyricsCache.failure(1000);
        verify(LyricsCache.needsLookup(null, 0));
        verify(!LyricsCache.needsLookup(failed, 1000 + LyricsCache.RETRY_MS - 1));
        verify(LyricsCache.needsLookup(failed, 1000 + LyricsCache.RETRY_MS));
        verify(LyricsCache.needsLookup({ failed: true, at: undefined }, 5));
    }

    function test_a_failed_exit_renews_an_old_failure() {
        const old = LyricsCache.failure(0);
        verify(LyricsCache.failsOnExit(undefined, 1));
        verify(LyricsCache.failsOnExit(old, 1), "a new failure replaces the old one");
        verify(!LyricsCache.failsOnExit(old, 0));
        verify(!LyricsCache.failsOnExit({ source: "lrclib", lines: [] }, 1), "a real answer is kept");
        // Renewed at 10 min, it is not looked up again until 15 min.
        const renewed = LyricsCache.failure(10 * 60 * 1000);
        verify(LyricsCache.needsLookup(old, 10 * 60 * 1000));
        verify(!LyricsCache.needsLookup(renewed, 14 * 60 * 1000));
    }

    function test_a_real_answer_is_kept_and_replaces_a_failure() {
        const none = { source: "lrclib", synced: false, lines: [] };
        verify(!LyricsCache.needsLookup(none, 1e12));
        verify(!LyricsCache.replaceable(none));
        verify(LyricsCache.replaceable(LyricsCache.failure(0)));
        verify(LyricsCache.replaceable(undefined));
    }
}
