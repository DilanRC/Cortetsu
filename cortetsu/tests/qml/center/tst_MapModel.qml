import QtQuick
import QtTest
import "../../../modules/center/MapModel.js" as Mercator

TestCase {
    name: "MapModel"

    function test_the_way_there_and_back() {
        for (const [lat, lon] of [[9.93, -84.08], [-33.9, 151.2], [0, 0], [78, 15]]) {
            const at = Mercator.project(lat, lon, 11);
            const back = Mercator.unproject(at.x, at.y, 11);
            fuzzyCompare(back.lat, lat, 1e-6);
            fuzzyCompare(back.lon, lon, 1e-6);
        }
        compare(Mercator.project(0, 0, 2).x, 512);
    }
    // San José, Costa Rica, at zoom 10: https://tile.openstreetmap.org/10/272/483.png
    function test_the_known_tile() {
        const at = Mercator.project(9.9281, -84.0907, 10);
        compare(Math.floor(at.x / 256), 272);
        compare(Math.floor(at.y / 256), 483);
    }
    function test_an_order_never_asks_for_more_than_thirty() {
        const view = Mercator.cover(10, -84, 12, 3800, 2100);
        verify((view.x1 - view.x0 + 1) * (view.y1 - view.y0 + 1) <= 30);
        const middle = Mercator.project(10, -84, 12);
        verify(view.x0 * 256 <= middle.x && (view.x1 + 1) * 256 >= middle.x);
        verify(view.y0 * 256 <= middle.y && (view.y1 + 1) * 256 >= middle.y);
    }
    function test_the_edges_of_the_world() {
        const view = Mercator.cover(84, 179, 2, 900, 700);
        verify(view.x0 >= 0 && view.y0 >= 0 && view.x1 <= 3 && view.y1 <= 3);
        compare(Mercator.wrap(190), -170);
        compare(Mercator.clampZoom(40), 17);
    }
}
