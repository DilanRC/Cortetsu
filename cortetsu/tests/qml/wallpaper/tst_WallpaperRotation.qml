import QtQuick
import QtTest
import "../../../modules/wallpaper/WallpaperRotation.js" as Rotation

// The policy of the automatic wallpaper rotation: intervals, when it is due,
// why it waits, and the random order that never repeats until it is spent.
TestCase {
    name: "WallpaperRotation"

    readonly property var images: ["/w/a.png", "/w/b.jpg", "/w/c.webp", "/w/d.png"]

    // A random source that walks a fixed list, so a pick is predictable.
    function source(values) {
        let i = 0;
        return () => values[i++ % values.length];
    }

    function test_intervals() {
        compare(Rotation.INTERVALS.map(item => item.id).join(), "off,15m,30m,1h,3h,1d");
        compare(Rotation.intervalSeconds("off"), 0);
        compare(Rotation.intervalSeconds("15m"), 900);
        compare(Rotation.intervalSeconds("3h"), 10800);
        compare(Rotation.intervalSeconds("1d"), 86400);
        compare(Rotation.intervalSeconds("2h"), 0);
        compare(Rotation.sanitiseInterval("1h"), "1h");
        compare(Rotation.sanitiseInterval("cada hora"), "off");
        compare(Rotation.sanitiseInterval(undefined), "off");
    }

    function test_state_survives_damage() {
        compare(JSON.stringify(Rotation.sanitiseState("{not json")), JSON.stringify({ played: [], last: 0 }));
        compare(JSON.stringify(Rotation.sanitiseState(null)), JSON.stringify({ played: [], last: 0 }));
        compare(JSON.stringify(Rotation.sanitiseState({ played: "x", last: "y" })), JSON.stringify({ played: [], last: 0 }));
        const state = Rotation.sanitiseState('{"played":["/a",5,"","/a","/b"],"last":123.9}');
        compare(JSON.stringify(state.played), JSON.stringify(["/a", "/b"]));
        compare(state.last, 123);
        compare(Rotation.sanitiseState({ played: [], last: -4 }).last, 0);
    }

    function test_due() {
        const state = { played: [], last: 1000 };
        verify(!Rotation.due(state, 1899, 900));
        verify(Rotation.due(state, 1900, 900));
        verify(Rotation.due(state, 99999, 900));
        verify(!Rotation.due(state, 99999, 0), "off is never due");
        verify(!Rotation.due({ played: [], last: 0 }, 99999, 900), "never armed is never due");
        verify(Rotation.due(state, 500, 900), "a clock that went back a lot must not freeze it");
        verify(!Rotation.due(state, 941, 900), "a step back of under a minute is not a reason to change");
        verify(!Rotation.due(state, 1000, 900));
        verify(Rotation.due(state, 940, 900), "a minute back or more counts");
    }

    function test_arming_starts_the_clock_once() {
        const fresh = Rotation.arm({ played: ["/a"], last: 0 }, 5000.7);
        compare(fresh.last, 5000);
        compare(fresh.played.length, 1);
        compare(Rotation.arm({ played: [], last: 42 }, 5000).last, 42);
    }

    function test_why_it_waits() {
        compare(Rotation.pauseReason({}), "");
        compare(Rotation.pauseReason({ disabled: true, locked: true }), "Fondo desactivado");
        compare(Rotation.pauseReason({ locked: true }), "Escritorio bloqueado");
        compare(Rotation.pauseReason({ gameMode: true }), "Modo juego activo");
        compare(Rotation.pauseReason({ fullscreen: true }), "Pantalla completa");
        compare(Rotation.pauseReason({ animated: true }), "Fondo animado activo");
        compare(Rotation.pauseReason({ weather: true }), "Fondo según el clima activo");
        compare(Rotation.pauseReason({ applying: true }), "Aplicando otro fondo");
        compare(Rotation.pauseReason({ locked: true, gameMode: true, fullscreen: true }), "Escritorio bloqueado");
    }

    function test_pool_keeps_images_only() {
        const paths = ["/w/b.png", "/w/a.JPG", "/w/clima/lluvia.png", "/w/notes.txt", "/w/a.JPG", "/w/c.tiff", 7, null];
        compare(JSON.stringify(Rotation.pool(paths, "/w")), JSON.stringify(["/w/a.JPG", "/w/b.png", "/w/c.tiff"]));
        compare(Rotation.pool(paths, "/w").length, 3);
        compare(Rotation.pool(undefined, "/w").length, 0);
    }

    function test_a_trailing_slash_does_not_let_the_weather_folder_in() {
        const paths = ["/w/a.png", "/w/clima/lluvia.png", "/w/clima/sol.png"];
        for (const dir of ["/w", "/w/", "/w//"])
            compare(JSON.stringify(Rotation.pool(paths, dir)), JSON.stringify(["/w/a.png"]), dir);
    }

    function test_a_symlinked_folder_compares_by_its_real_path() {
        // The scan lists /home/u/Img/walls; select writes /data/walls.
        compare(Rotation.canonical("/home/u/Img/walls/a.png", "/home/u/Img/walls", "/data/walls"), "/data/walls/a.png");
        compare(Rotation.canonical("/home/u/Img/walls/sub/b.png", "/home/u/Img/walls/", "/data/walls/"), "/data/walls/sub/b.png");
        compare(Rotation.canonical("/data/walls/a.png", "/home/u/Img/walls", "/data/walls"), "/data/walls/a.png");
        compare(Rotation.canonical("/home/u/Img/walls2/a.png", "/home/u/Img/walls", "/data/walls"), "/home/u/Img/walls2/a.png");
        compare(Rotation.canonical("/x/a.png", "/home/u/walls", ""), "/x/a.png", "unknown real folder: as it is");
        compare(Rotation.canonical("/x/a.png", "/x", "/x"), "/x/a.png");
    }

    function test_a_big_pool_is_handled_without_quadratic_work() {
        const many = [];
        for (let i = 0; i < 20000; i++)
            many.push("/w/img" + i + ".png");
        const start = Date.now();
        const ready = Rotation.pool(many, "/w");
        compare(ready.length, 20000);
        const next = Rotation.pick(ready, ready.slice(0, 4000), ready[0], () => 0.5);
        verify(next !== null && !ready.slice(0, 4000).includes(next.path));
        verify(Date.now() - start < 2000, "20000 images took " + (Date.now() - start) + " ms");
    }

    function test_a_round_never_repeats_and_then_starts_again() {
        let played = [];
        let current = "/w/a.png";
        const seen = [];
        // Always the first of what remains: the order is the sorted pool.
        for (let i = 0; i < 3; i++) {
            const next = Rotation.pick(images, played, current, () => 0);
            verify(next !== null);
            verify(!seen.includes(next.path), next.path + " repeated inside the round");
            verify(next.path !== current);
            seen.push(next.path);
            played = next.played;
            current = next.path;
        }
        compare(seen.join(), "/w/b.jpg,/w/c.webp,/w/d.png");
        compare(Rotation.progress(images, played).seen, 4);
        // Spent: a new round, and the image on screen is not offered again.
        const again = Rotation.pick(images, played, current, () => 0);
        compare(again.path, "/w/a.png");
        compare(JSON.stringify(again.played), JSON.stringify(["/w/d.png", "/w/a.png"]));
    }

    function test_the_random_source_picks_among_what_remains() {
        // Remaining are b, c, d (a is on screen).
        compare(Rotation.pick(images, [], "/w/a.png", () => 0).path, "/w/b.jpg");
        compare(Rotation.pick(images, [], "/w/a.png", () => 0.5).path, "/w/c.webp");
        compare(Rotation.pick(images, [], "/w/a.png", () => 0.99).path, "/w/d.png");
        compare(Rotation.pick(images, [], "/w/a.png", () => 1).path, "/w/d.png", "1 must not run off the end");
        compare(Rotation.pick(images, [], "/w/a.png", () => -3).path, "/w/b.jpg");
        const real = Rotation.pick(images, [], "/w/a.png");
        verify(["/w/b.jpg", "/w/c.webp", "/w/d.png"].includes(real.path));
    }

    function test_images_gone_from_the_folder_leave_the_round() {
        const next = Rotation.pick(images, ["/w/gone.png", "/w/b.jpg"], "/w/a.png", () => 0);
        compare(next.path, "/w/c.webp");
        compare(JSON.stringify(next.played), JSON.stringify(["/w/b.jpg", "/w/a.png", "/w/c.webp"]));
    }

    function test_nothing_else_to_show() {
        compare(Rotation.pick([], [], "/w/a.png", () => 0), null);
        compare(Rotation.pick(["/w/a.png"], [], "/w/a.png", () => 0), null);
        compare(Rotation.pick(["/w/a.png"], [], "", () => 0).path, "/w/a.png");
        compare(Rotation.pick(["/w/a.png", "/w/b.png"], ["/w/b.png"], "/w/a.png", () => 0).path, "/w/b.png");
    }

    function test_a_manual_change_counts_as_shown() {
        // The user picked c by hand: it is not offered again this round.
        const next = Rotation.pick(images, ["/w/a.png"], "/w/c.webp", () => 0);
        compare(next.path, "/w/b.jpg");
        compare(Rotation.pick(images, next.played, next.path, () => 0).path, "/w/d.png");
    }
}
