import QtQuick
import Quickshell
import Quickshell.Io
import "../../modules"
import ".."

// The forecast (Open-Meteo, INT-INFO-01), opt-in: Integrations loads this file
// only while it is enabled, so without it there is no timer, cache or request.
// With no location set, it is the city of the time zone; the name of a pair of
// coordinates comes from OpenStreetMap only while INT-INFO-02 is enabled.
QtObject {
    id: root

    property string city: ""
    property string loc: ""
    property var cc: null
    property list<var> forecast: []
    property list<var> hourlyForecast: []
    property int requestGeneration: 0
    readonly property string requestGroup: "weather"
    property var cachedCities: ({})
    readonly property bool placeNames: CortetsuConfig.integrationEnabled("INT-INFO-02")

    // A request of this service's group: a reload cancels the ones in flight.
    // Failures are ignored, a page that is not JSON included (the sign-in page
    // of a public network, for instance); the next reload retries.
    function request(url: string, onData: var): void {
        Requests.get(url, text => {
            let data = null;
            try { data = JSON.parse(text); } catch (_) {}
            if (data)
                onData(data);
        }, () => {}, {}, requestGroup);
    }

    function reload(): void {
        const generation = ++requestGeneration;
        // Whatever is still in flight belongs to an older generation and its
        // answer would be dropped: stop the curl instead of waiting for it.
        Requests.cancel(requestGroup);
        const parsed = CortetsuRegional.parseLocationQuery(CortetsuRegional.weatherLocation);
        if (!parsed) {
            zone.running = true;
        } else if (parsed.type === "coords") {
            updateLocation(parsed.value, generation);
            fetchCity(parsed.value, generation);
        } else {
            request(CortetsuRegional.buildGeocodeUrl(parsed.value, "en"), data => {
                if (generation !== requestGeneration) return;
                const result = CortetsuRegional.parseGeocodeResponse(data);
                if (result) { city = result.name; updateLocation(`${result.lat},${result.lon}`, generation); }
            });
        }
    }

    function updateLocation(coords, generation): void {
        if (generation !== requestGeneration) return;
        if (loc === coords) fetchForecast();
        else loc = coords;
    }

    function fetchCity(coords, generation): void {
        if (!placeNames) { city = ""; return; }
        if (cachedCities[coords]) { city = cachedCities[coords]; return; }
        const [lat, lon] = coords.split(",").map(value => value.trim());
        request(CortetsuRegional.buildReverseGeocodeUrl(lat, lon, "en"), data => {
            if (generation !== requestGeneration) return;
            const name = CortetsuRegional.parseReverseGeocodeResponse(data);
            if (name) { city = name; cachedCities = Object.assign({}, cachedCities, { [coords]: name }); cache.setText(JSON.stringify(cachedCities)); }
        });
    }

    function fetchForecast(): void {
        if (!loc || loc.indexOf(",") < 0) return;
        const generation = requestGeneration;
        const [lat, lon] = loc.split(",").map(value => value.trim());
        request(CortetsuRegional.buildForecastUrl(lat, lon), data => {
            if (generation !== requestGeneration) return;
            const parsed = CortetsuRegional.parseForecastResponse(data);
            if (!parsed) return;
            cc = parsed.current;
            forecast = parsed.forecast.map(day => Object.assign({}, day, { icon: Weather.weatherIcon(day.weatherCode) }));
            hourlyForecast = parsed.hourlyForecast.map(hour => Object.assign({}, hour, { icon: Weather.weatherIcon(hour.weatherCode) }));
        });
    }

    onLocChanged: fetchForecast()
    // The cache holds only OpenStreetMap's answers: it is not even opened
    // without them, and then nothing else would start the first reload.
    onPlaceNamesChanged: if (!placeNames) reload()
    Component.onCompleted: if (!placeNames) reload()
    Component.onDestruction: Requests.cancel(requestGroup)

    // Read by the helper from the system's own tables, without the network.
    // startup inventory: cortetsu:weather-zone
    property Process zone: Process {
        command: ["cortetsu-worldclock", "here"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (CortetsuRegional.weatherLocation) return;
                let place = null;
                try { place = JSON.parse(text); } catch (_) {}
                root.city = CortetsuRegional.fixCityName(place?.city ?? "");
                if (place) root.updateLocation(`${place.lat},${place.lon}`, root.requestGeneration);
                else { root.loc = ""; root.cc = null; root.forecast = []; root.hourlyForecast = []; }
            }
        }
    }

    property Connections location: Connections {
        target: CortetsuRegional
        function onWeatherLocationChanged(): void { root.reload(); }
    }
    property Timer refreshTimer: Timer {
        interval: CortetsuConfig.weatherRefreshInterval
        running: true
        repeat: true
        onTriggered: root.reload()
    }
    property FileView cache: FileView {
        path: root.placeNames ? `${Quickshell.env("XDG_CACHE_HOME") || `${Quickshell.env("HOME")}/.cache`}/cortetsu/cities.json` : ""
        printErrors: false
        onLoaded: { try { root.cachedCities = JSON.parse(text()); } catch (_) { root.cachedCities = {}; } root.reload(); }
        onLoadFailed: if (root.placeNames) root.reload()
    }
}
