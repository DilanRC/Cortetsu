pragma Singleton

import QtQml
import Quickshell
import Quickshell.Services.UPower

Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool devicePresent: !!root.device
    readonly property bool ready: root.device?.ready === true
    readonly property bool laptopBattery: root.device?.isLaptopBattery === true
    readonly property real value: {
        const raw = Number(root.device?.percentage);
        return root.ready && Number.isFinite(raw)
            ? Math.max(0, Math.min(1, raw))
            : -1;
    }
    readonly property bool available: root.value >= 0
    readonly property bool hasBattery: root.laptopBattery && root.available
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

    readonly property int timeToFull: Number(root.device?.timeToFull) || 0
    readonly property int timeToEmpty: Number(root.device?.timeToEmpty) || 0
}
