pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../modules/BatteryPolicy.js" as BatteryPolicy

Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool devicePresent: !!root.device
    readonly property bool ready: root.device?.ready === true
    readonly property bool laptopBattery: root.device?.isLaptopBattery === true
    // Out of range is unreadable, never «empty»: -1, not 0.
    readonly property real value: {
        const raw = Number(root.device?.percentage);
        return root.ready && Number.isFinite(raw) && raw >= 0
            ? Math.min(1, raw)
            : -1;
    }
    readonly property bool available: root.value >= 0
    // `isPresent`: UPower keeps the last level of a battery that has gone.
    readonly property bool hasBattery: root.laptopBattery && root.available && root.device?.isPresent !== false
    readonly property int percent: root.hasBattery ? Math.round(root.value * 100) : -1
    readonly property bool onBattery: UPower.onBattery === true
    readonly property bool charging: root.hasBattery && [
        UPowerDeviceState.Charging,
        UPowerDeviceState.FullyCharged,
        UPowerDeviceState.PendingCharge
    ].includes(root.device?.state)
    // What the Hub draws: "charging" only while UPower says Charging,
    // "plugged" on AC without charging (full, or held by a charge limit),
    // "discharging" on battery, "none" without a laptop battery. `charging`
    // above also counts full and pending as charging and stays for the lock.
    readonly property string batteryState: !root.hasBattery ? "none"
        : root.device?.state === UPowerDeviceState.Charging ? "charging"
        : !root.onBattery ? "plugged" : "discharging"
    readonly property bool critical: root.hasBattery && root.onBattery && root.value <= 0.2
    // The power profile by its power-profiles-daemon name.
    readonly property string profile: PowerProfiles.profile === PowerProfile.PowerSaver ? "power-saver"
        : PowerProfiles.profile === PowerProfile.Performance ? "performance" : "balanced"

    function setProfile(name: string): void {
        if (name === "performance" && !PowerProfiles.hasPerformanceProfile)
            return;
        PowerProfiles.profile = name === "power-saver" ? PowerProfile.PowerSaver
            : name === "performance" ? PowerProfile.Performance : PowerProfile.Balanced;
    }

    // The level read from UPower now, not from the properties cached above:
    // they keep their last value when UPower goes away. `verified` always
    // answers once per verify(); a read that fails or does not answer in 3 s
    // is { available: false }. The call starts UPower if it is not running.
    signal verified(reading: var)
    function verify(): void {
        if (!liveProbe.running)
            liveProbe.running = true;
    }
    // startup inventory: cortetsu:battery-live-read
    Process {
        id: liveProbe
        // Two answers, one per line: the display device and OnBattery.
        command: ["sh", "-c", "busctl --system --timeout=3 --json=short call org.freedesktop.UPower /org/freedesktop/UPower/devices/DisplayDevice org.freedesktop.DBus.Properties GetAll s org.freedesktop.UPower.Device && busctl --system --timeout=3 --json=short get-property org.freedesktop.UPower /org/freedesktop/UPower org.freedesktop.UPower OnBattery"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { id: liveText }
        onExited: code => Qt.callLater(() => root.verified(code === 0 ? BatteryPolicy.liveReading(liveText.text) : { available: false, onBattery: false, percent: -1 }))
    }

    readonly property int timeToFull: Number(root.device?.timeToFull) || 0
    readonly property int timeToEmpty: Number(root.device?.timeToEmpty) || 0
}
