pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"

Singleton {
    id: root

    property string city: ""
    property string loc: ""
    property var cc: null
    property list<var> forecast: []
    property list<var> hourlyForecast: []
    property int requestGeneration: 0
    readonly property string requestGroup: "weather"
    property var cachedCities: ({})
    readonly property int refreshInterval: refreshTimer.interval

    readonly property string icon: cc ? weatherIcon(cc.weatherCode) : "󰖐"
    // The sky in words, from the WMO code: the provider's text is English.
    readonly property string description: cc ? weatherText(cc.weatherCode, cc.weatherDesc) : qsTr("Sin pronóstico")
    function weatherText(code, fallback): string {
        const c = Number(code);
        if (c === 0) return qsTr("Despejado");
        if (c === 1) return qsTr("Mayormente despejado");
        if (c === 2) return qsTr("Parcialmente nublado");
        if (c === 3) return qsTr("Nublado");
        if ([45, 48].includes(c)) return qsTr("Niebla");
        if ([51, 53, 55, 56, 57].includes(c)) return qsTr("Llovizna");
        if ([61, 63, 65, 66, 67].includes(c)) return qsTr("Lluvia");
        if ([80, 81, 82].includes(c)) return qsTr("Chubascos");
        if ([71, 73, 75, 77, 85, 86].includes(c)) return qsTr("Nieve");
        if ([95, 96, 99].includes(c)) return qsTr("Tormenta");
        return String(fallback ?? "") || qsTr("Sin pronóstico");
    }
    readonly property string temp: formatTemp(cc?.tempC)
    readonly property string feelsLike: formatTemp(cc?.feelsLikeC)
    readonly property int humidity: cc?.humidity ?? 0
    readonly property real windSpeed: cc?.windSpeed ?? 0
    readonly property string sunrise: cc ? Qt.formatDateTime(new Date(cc.sunrise), CortetsuRegional.clockPattern) : "--:--"
    readonly property string sunset: cc ? Qt.formatDateTime(new Date(cc.sunset), CortetsuRegional.clockPattern) : "--:--"

    function formatTemp(value): string { return CortetsuRegional.formatTemperature(value); }
    function weatherIcon(code): string {
        if ([0, 1].includes(Number(code))) return "󰖙";
        if ([2, 3].includes(Number(code))) return "󰖐";
        if ([45, 48].includes(Number(code))) return "󰖑";
        if ([51, 53, 55, 56, 57].includes(Number(code))) return "󰖗";
        if ([61, 63, 65, 66, 67, 80, 81, 82].includes(Number(code))) return "󰖖";
        if ([71, 73, 75, 77, 85, 86].includes(Number(code))) return "󰖘";
        if ([95, 96, 99].includes(Number(code))) return "󰖓";
        return "󰖐";
    }

    // A request of this service's group: a reload cancels the ones in flight.
    // Failures are ignored; the next reload retries.
    function request(url: string, onSuccess: var): void {
        Requests.get(url, onSuccess, () => {}, {}, requestGroup);
    }

    function reload(): void {
        const generation = ++requestGeneration;
        // Whatever is still in flight belongs to an older generation and its
        // answer would be dropped: stop the curl instead of waiting for it.
        Requests.cancel(requestGroup);
        const parsed = CortetsuRegional.parseLocationQuery(CortetsuRegional.weatherLocation);
        if (!parsed) {
            request(CortetsuRegional.buildIpLookupUrl(), text => {
                if (generation !== requestGeneration || CortetsuRegional.weatherLocation) return;
                const located = CortetsuRegional.parseIpLookupResponse(JSON.parse(text));
                if (located) { city = located.city; updateLocation(`${located.lat},${located.lon}`, generation); }
            });
        } else if (parsed.type === "coords") {
            updateLocation(parsed.value, generation);
            fetchCity(parsed.value, generation);
        } else {
            request(CortetsuRegional.buildGeocodeUrl(parsed.value, "en"), text => {
                if (generation !== requestGeneration) return;
                const result = CortetsuRegional.parseGeocodeResponse(JSON.parse(text));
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
        if (cachedCities[coords]) { city = cachedCities[coords]; return; }
        const [lat, lon] = coords.split(",").map(value => value.trim());
        request(CortetsuRegional.buildReverseGeocodeUrl(lat, lon, "en"), text => {
            if (generation !== requestGeneration) return;
            const name = CortetsuRegional.parseReverseGeocodeResponse(JSON.parse(text));
            if (name) { city = name; cachedCities = Object.assign({}, cachedCities, { [coords]: name }); cache.setText(JSON.stringify(cachedCities)); }
        });
    }

    function fetchForecast(): void {
        if (!loc || loc.indexOf(",") < 0) return;
        const generation = requestGeneration;
        const [lat, lon] = loc.split(",").map(value => value.trim());
        request(CortetsuRegional.buildForecastUrl(lat, lon), text => {
            if (generation !== requestGeneration) return;
            const parsed = CortetsuRegional.parseForecastResponse(JSON.parse(text));
            if (!parsed) return;
            cc = parsed.current;
            forecast = parsed.forecast.map(day => Object.assign({}, day, { icon: weatherIcon(day.weatherCode) }));
            hourlyForecast = parsed.hourlyForecast.map(hour => Object.assign({}, hour, { icon: weatherIcon(hour.weatherCode) }));
        });
    }

    onLocChanged: fetchForecast()
    Connections { target: CortetsuRegional; function onWeatherLocationChanged(): void { root.reload(); } }
    Timer {
        id: refreshTimer
        interval: CortetsuConfig.weatherRefreshInterval
        running: true
        repeat: true
        onTriggered: root.reload()
    }
    FileView {
        id: cache
        path: `${Quickshell.env("XDG_CACHE_HOME") || `${Quickshell.env("HOME")}/.cache`}/cortetsu/cities.json`
        printErrors: false
        onLoaded: { try { root.cachedCities = JSON.parse(text()); } catch (_) { root.cachedCities = {}; } root.reload(); }
        onLoadFailed: root.reload()
    }
}
