import AppKit
import AudioToolbox
import IOKit.pwr_mgt

@MainActor @Observable final class Controls {
    static let shared = Controls()
    private(set) var awake = false
    @ObservationIgnored private var hold: IOPMAssertionID = 0
    func setAwake(_ on: Bool) {
        guard on != awake else { return }
        if on { awake = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Mensola: keep the Mac awake" as CFString, &hold) == kIOReturnSuccess }
        else { IOPMAssertionRelease(hold); awake = false }
    }
    /// Returns what went wrong, if anything.
    func toggleDark() async -> String? {
        let r = await run("/usr/bin/osascript", ["-e", "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"])
        return r.ok ? nil : r.err.contains("-1743") ? "Allow Mensola to control System Events in System Settings > Privacy & Security > Automation." : "Could not switch the appearance."
    }
    func screenshot() { Task { await run("/usr/sbin/screencapture", ["-i", "-c"]) } }
    func displayOff() { Task { await run("/usr/bin/pmset", ["displaysleepnow"]) } }
}

/// The volume of the current output, 0 to 1. Nil when the device has none, as with many HDMI screens.
enum Volume {
    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress { AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain) }
    private static var device: AudioDeviceID? {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal), d = AudioDeviceID(0), n = UInt32(MemoryLayout<AudioDeviceID>.size)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &d) == noErr && d != 0 ? d : nil
    }
    static func get() -> Double? {
        guard let d = device else { return nil }
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput), v = Float32(0), n = UInt32(MemoryLayout<Float32>.size), can = DarwinBoolean(false)
        guard AudioObjectHasProperty(d, &a), AudioObjectIsPropertySettable(d, &a, &can) == noErr, can.boolValue, AudioObjectGetPropertyData(d, &a, 0, nil, &n, &v) == noErr else { return nil }
        return Double(v)
    }
    static func set(_ to: Double) {
        guard let d = device else { return }
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput), v = Float32(min(1, max(0, to)))
        AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        var m = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput), off = UInt32(0); if AudioObjectHasProperty(d, &m) { AudioObjectSetPropertyData(d, &m, 0, nil, UInt32(MemoryLayout<UInt32>.size), &off) }
    }
}
