import CoreAudio
import Foundation

/// The Mac's own speakers, via Core Audio. Only the built-in output is ever
/// touched: headphones in the jack, AirPods, or an external output play on.
enum Speakers {
    /// The current output device, when it is the built-in speakers (not headphones in the jack).
    static var builtInOutput: AudioDeviceID? {
        guard let id = defaultOutput,
              let transport: UInt32 = get(id, kAudioDevicePropertyTransportType, scope: kAudioObjectPropertyScopeGlobal),
              transport == kAudioDeviceTransportTypeBuiltIn
        else { return nil }
        // 'hdpn' is the headphone jack on the same built-in device.
        if let source: UInt32 = get(id, kAudioDevicePropertyDataSource), source == fourCC("hdpn") { return nil }
        return id
    }

    /// A stable name for a device, to find it again after a restart.
    static func uid(_ id: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    static func device(uid: String) -> AudioDeviceID? {
        allDevices.first { self.uid($0) == uid }
    }

    static func isMuted(_ id: AudioDeviceID) -> Bool? {
        (get(id, kAudioDevicePropertyMute) as UInt32?).map { $0 != 0 }
    }

    @discardableResult
    static func setMuted(_ id: AudioDeviceID, _ muted: Bool) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                                 mScope: kAudioDevicePropertyScopeOutput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    // MARK: Core Audio plumbing

    private static var defaultOutput: AudioDeviceID? {
        let id: AudioDeviceID? = get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
                                     scope: kAudioObjectPropertyScopeGlobal)
        return id == kAudioObjectUnknown ? nil : id
    }

    private static var allDevices: [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func get<T>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> T? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var size = UInt32(MemoryLayout<T>.size)
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, pointer) == noErr else { return nil }
        return pointer.pointee
    }

    private static func fourCC(_ s: String) -> UInt32 {
        s.utf8.reduce(0) { $0 << 8 | UInt32($1) }
    }
}
