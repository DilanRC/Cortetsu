pragma Singleton

import QtQuick
import Quickshell
import "../modules"

// What the shell shows of the forecast. It asks nothing itself: the requests,
// their timer and their cache live in integrations/WeatherFeed.qml.
Singleton {
    id: root

    // WeatherFeed while Open-Meteo (INT-INFO-01) is enabled, null otherwise.
    readonly property var feed: Integrations.weather
    readonly property bool available: feed !== null
    readonly property int refreshInterval: feed?.refreshTimer.interval ?? 0
    readonly property string city: feed?.city ?? ""
    readonly property string loc: feed?.loc ?? ""
    readonly property var cc: feed?.cc ?? null
    readonly property list<var> forecast: feed?.forecast ?? []
    readonly property list<var> hourlyForecast: feed?.hourlyForecast ?? []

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

    function reload(): void { feed?.reload(); }
}
