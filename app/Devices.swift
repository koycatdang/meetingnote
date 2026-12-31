import CoreAudio
import Foundation

struct AudioDevice: Identifiable, Hashable {
    let id: String          // the device's UID, the same across restarts
    let object: AudioObjectID
    let name: String
}

enum Devices {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func string(_ o: AudioObjectID, _ s: AudioObjectPropertySelector) -> String? {
        var a = address(s), v: Unmanaged<CFString>?, n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v?.takeRetainedValue() as String? : nil
    }

    private static func number(_ o: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var a = address(s, scope), v: UInt32 = 0, n: UInt32 = 4
        return AudioObjectGetPropertyData(o, &a, 0, nil, &n, &v) == noErr ? v : nil
    }

    private static func device(_ o: AudioObjectID) -> AudioDevice? {
        guard let uid = string(o, kAudioDevicePropertyDeviceUID), let name = string(o, kAudioObjectPropertyName) else { return nil }
        return AudioDevice(id: uid, object: o, name: name)
    }

    static var microphones: [AudioDevice] {
        var a = address(kAudioHardwarePropertyDevices), n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &n) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / 4)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &n, &ids) == noErr else { return [] }
        return ids.filter { o in
            var s = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput), k: UInt32 = 0
            return AudioObjectGetPropertyDataSize(o, &s, 0, nil, &k) == noErr && k > 0
        }.compactMap(device).filter { $0.name != "MeetingNote" }    // our own aggregate for the system's sound
    }

    static var defaultInput: AudioDevice? { number(system, kAudioHardwarePropertyDefaultInputDevice).flatMap(device) }
    static var defaultOutput: AudioDevice? { number(system, kAudioHardwarePropertyDefaultOutputDevice).flatMap(device) }

    /// Whether the sound certainly comes out of the Mac's own speakers. A headphone jack shares the built-in device on
    /// some Macs and is told apart by its data source.
    static var builtInSpeakers: Bool {
        guard let o = defaultOutput?.object, number(o, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeBuiltIn else { return false }
        return number(o, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput).map { $0 != 0x6864_706e } ?? true   // 'hdpn'
    }

    /// Calls back on the main queue when a device comes or goes, or a default changes. Keep the token.
    final class Watch {
        private let block: AudioObjectPropertyListenerBlock
        private static let what = [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice]
        init(_ changed: @escaping () -> Void) {
            block = { _, _ in changed() }
            for s in Self.what { var a = address(s); AudioObjectAddPropertyListenerBlock(system, &a, .main, block) }
        }
        deinit { for s in Self.what { var a = address(s); AudioObjectRemovePropertyListenerBlock(system, &a, .main, block) } }
    }
}
