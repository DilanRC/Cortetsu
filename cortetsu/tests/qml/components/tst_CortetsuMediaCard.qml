import QtQuick
import QtTest
import "../../../components"

TestCase {
    id: testCase
    name: "CortetsuMediaCard"
    when: windowShown
    visible: true
    width: 640
    height: 320

    Component {
        id: playerFixture
        QtObject {
            property string trackTitle: "Canción"
            property string trackArtist: "Artista"
            property bool isPlaying: false
            property bool canGoPrevious: true
            property bool canGoNext: false
            property bool canTogglePlaying: true
            property var calls: []
            function previous() { calls = calls.concat("previous"); }
            function next() { calls = calls.concat("next"); }
            function togglePlaying() { calls = calls.concat("toggle"); }
        }
    }

    Component {
        id: cardFixture
        CortetsuMediaCard {
            id: card
            width: 420
            player: null
            property bool locked: false
            cover: Rectangle { objectName: "coverFace" }
            controlsBelow: true
            controls: CortetsuMediaTransport { player: card.player; locked: card.locked }
        }
    }

    Component {
        id: playFixture
        CortetsuMediaPlayButton { player: null }
    }

    function make(properties) {
        return createTemporaryObject(cardFixture, testCase, properties);
    }

    function test_text_follows_the_player() {
        const player = createTemporaryObject(playerFixture, testCase);
        const card = make({ player: player });
        compare(findChild(card, "mediaTitle").text, "Canción");
        compare(findChild(card, "mediaSubtitle").text, "Artista");
        player.trackTitle = "Otra";
        compare(findChild(card, "mediaTitle").text, "Otra");
    }

    function test_no_player_hides_the_controls() {
        const card = make({});
        const play = findChild(card, "mediaPlay");
        verify(play !== null);
        verify(!play.visible);
        card.player = createTemporaryObject(playerFixture, testCase);
        tryVerify(() => play.visible);
    }

    function test_cover_takes_the_callers_size() {
        const card = make({ coverSize: 96 });
        tryCompare(findChild(card, "coverFace"), "width", 96);
        card.coverVisible = false;
        verify(!findChild(card, "mediaCover").visible);
    }

    function test_controls_go_below_or_at_the_end() {
        const player = createTemporaryObject(playerFixture, testCase);
        const below = make({ player: player });
        const title = findChild(below, "mediaTitle");
        const play = findChild(below, "mediaPlay");
        tryVerify(() => play.mapToItem(below, 0, 0).y > title.mapToItem(below, 0, 0).y + title.height);
        const side = make({ player: player, controlsBelow: false });
        const sideTitle = findChild(side, "mediaTitle");
        const sidePlay = findChild(side, "mediaPlay");
        tryVerify(() => sidePlay.mapToItem(side, 0, 0).x >= sideTitle.mapToItem(side, 0, 0).x + sideTitle.width);
    }

    function test_each_button_follows_its_capability() {
        const player = createTemporaryObject(playerFixture, testCase);
        const card = make({ player: player });
        verify(!findChild(card, "mediaPrevious").disabled);
        verify(findChild(card, "mediaNext").disabled);
        verify(!findChild(card, "mediaPlay").disabled);
        player.canTogglePlaying = false;
        verify(findChild(card, "mediaPlay").disabled);
    }

    function test_buttons_drive_the_player() {
        const player = createTemporaryObject(playerFixture, testCase, { canGoNext: true });
        const card = make({ player: player });
        findChild(card, "mediaPrevious").clicked();
        findChild(card, "mediaPlay").clicked();
        findChild(card, "mediaNext").clicked();
        compare(player.calls, ["previous", "toggle", "next"]);
    }

    function test_locked_disables_everything() {
        const player = createTemporaryObject(playerFixture, testCase, { canGoNext: true });
        const card = make({ player: player, locked: true });
        for (const name of ["mediaPrevious", "mediaPlay", "mediaNext"])
            verify(findChild(card, name).disabled, name);
    }

    function test_each_button_reports_that_it_was_used() {
        const player = createTemporaryObject(playerFixture, testCase, { canGoNext: true });
        const card = make({ player: player });
        const transport = findChild(card, "mediaPlay").parent;
        let seen = [];
        transport.operated.connect(() => seen.push(player.calls.join(",")));
        findChild(card, "mediaPrevious").clicked();
        findChild(card, "mediaPlay").clicked();
        findChild(card, "mediaNext").clicked();
        compare(seen, ["previous", "previous,toggle", "previous,toggle,next"]);
    }

    function test_transport_can_leave_the_tab_order() {
        const player = createTemporaryObject(playerFixture, testCase);
        const card = make({ player: player });
        const transport = findChild(card, "mediaPlay").parent;
        transport.tabFocus = false;
        for (const name of ["mediaPrevious", "mediaPlay", "mediaNext"])
            verify(!findChild(card, name).activeFocusOnTab, name);
    }

    function test_empty_artist_can_give_up_its_line() {
        const player = createTemporaryObject(playerFixture, testCase, { trackArtist: "" });
        const card = make({ player: player });
        verify(findChild(card, "mediaSubtitle").visible);
        card.hideEmptySubtitle = true;
        verify(!findChild(card, "mediaSubtitle").visible);
        player.trackArtist = "Artista";
        verify(findChild(card, "mediaSubtitle").visible);
    }

    function test_play_button_names_what_it_does() {
        const player = createTemporaryObject(playerFixture, testCase);
        const button = createTemporaryObject(playFixture, testCase, { player: player });
        compare(button.icon, "play_arrow");
        compare(button.tooltipText, "Reproducir");
        player.isPlaying = true;
        compare(button.icon, "pause");
        compare(button.tooltipText, "Pausar");
    }
}
