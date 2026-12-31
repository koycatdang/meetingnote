import AVFoundation
import CoreAudio

/// The chosen microphone through AVAudioEngine, or the default one when none is chosen or the chosen one is not there.
/// Audio comes with the system uptime of its first sample.
class MicCapture {
    private var engine = AVAudioEngine()
    private var observer: NSObjectProtocol?
    private var watch: Devices.Watch?
    private var current: String?
    private var tapped = false
    var onStarted: (() -> Void)?     // running again after a change
    var uid = "" { didSet { if uid != oldValue, watch != nil { restart() } } }
    var onAudio: (([Float], Double) -> Void)?
    var onError: ((String) -> Void)?

    private var wanted: AudioDevice? { Devices.microphones.first { $0.id == uid } ?? Devices.defaultInput }

    /// Even when this throws, a microphone plugged in later is picked up, until `stop`.
    func start() throws {
        watch = Devices.Watch { [weak self] in
            guard let self, self.wanted?.id != self.current else { return }
            self.restart()
        }
        try run()
    }

    private func restart() {
        halt()
        do { try run(); onStarted?() } catch { Log.write("mic: \(Log.code(error))"); onError?("Mic bị ngắt: \(error.localizedDescription)") }
    }

    private var pulse = Pulse()
    /// Starts again when no audio, not even silence, has come for a while. Call it now and then while recording.
    func revive() { if watch != nil, pulse.stalled() { Log.write("mic: no audio, restarting"); restart() } }
    /// The Mac just woke up: devices may be there in name only.
    func wake() { if watch != nil { restart() } }

    private func run() throws {
        guard var d = wanted else { throw AppError(L("Không tìm thấy micro")) }
        engine = AVAudioEngine()        // a used engine keeps the old device's format
        if d.id != Devices.defaultInput?.id {
            var o = d.object
            let s = AudioUnitSetProperty(engine.inputNode.audioUnit!, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &o, 4)
            if s != noErr {
                guard let def = Devices.defaultInput else { throw AppError(L("Không mở được micro \(d.name)")) }
                onError?(L("Không mở được micro \(d.name), đang dùng \(def.name)."))
                engine = AVAudioEngine(); d = def
            }
        }
        let f = engine.inputNode.outputFormat(forBus: 0)
        guard f.sampleRate > 0, let r = Resampler(f) else { throw AppError(L("Không mở được micro \(d.name)")) }
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: f) { [weak self] b, t in
            let at = t.isHostTimeValid ? AVAudioTime.seconds(forHostTime: t.hostTime) : ProcessInfo.processInfo.systemUptime - Double(b.frameLength) / f.sampleRate
            self?.pulse.beat()
            self?.onAudio?(r.convert(b), at)
        }
        engine.prepare()
        tapped = true
        try engine.start()
        current = d.id; Log.write("mic started, \(Int(f.sampleRate)) Hz")
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, !self.engine.isRunning else { return }
            self.restart()
        }
    }

    private func halt() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil; current = nil
        if tapped { engine.inputNode.removeTap(onBus: 0); engine.stop(); tapped = false }
    }

    func stop() { watch = nil; halt() }
}

/// Notices that a source has stopped delivering. Each fruitless restart doubles the wait before the next.
final class Pulse {
    private let lock = NSLock()
    private var last = ProcessInfo.processInfo.systemUptime, wait = 5.0
    func beat() { lock.withLock { last = ProcessInfo.processInfo.systemUptime; wait = 5 } }
    func stalled() -> Bool {
        lock.withLock {
            let now = ProcessInfo.processInfo.systemUptime
            guard now - last > wait else { return false }
            last = now; wait = min(60, wait * 2)
            return true
        }
    }
}

/// Everything the Mac plays (Teams, Zoom, a browser), through a Core Audio process tap; follows the default output.
class SystemCapture {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "system.audio", qos: .userInitiated)
    private var listener: AudioObjectPropertyListenerBlock?
    private var outUID = ""
    var onAudio: (([Float], Double) -> Void)?
    var onError: ((String) -> Void)?

    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private func check(_ s: OSStatus, _ what: String) throws {
        if s != noErr { throw AppError(L("Không ghi được âm thanh máy (\(what), lỗi \(Int(s)))")) }
    }

    /// Opening waits for as long as macOS is asking the user for permission, so it stays off the main thread.
    private let control = DispatchQueue(label: "system.audio.control", qos: .userInitiated)

    /// `done` gets the error, if any, on the control queue.
    func start(_ done: @escaping (Error?) -> Void) {
        control.async { [self] in
            do { try open() } catch { close(); done(error); return }
            let l: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self else { return }
                // macOS tells of one change several times
                guard Devices.defaultOutput?.id != self.outUID else { return }
                self.reopen()
            }
            listener = l; pulse.beat(); Log.write("system audio started")
            var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, control, l)
            done(nil)
        }
    }

    private func reopen() {
        close()
        do { try open(); Log.write("system audio reopened") } catch { close(); Log.write("system audio: \(Log.code(error))"); onError?(error.localizedDescription) }
    }

    private var pulse = Pulse()
    /// See `MicCapture.revive`.
    func revive() { control.async { [self] in if listener != nil, pulse.stalled() { Log.write("system audio: nothing delivered"); reopen() } } }
    func wake() { control.async { [self] in if listener != nil { reopen() } } }

    func stop() {
        control.async { [self] in
            if let l = listener {
                var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
                AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, control, l)
            }
            listener = nil
            close()
        }
    }

    private func open() throws {
        var out = AudioObjectID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
        try check(AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &out), L("thiết bị ra"))
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        a = Self.address(kAudioDevicePropertyDeviceUID)
        try check(AudioObjectGetPropertyData(out, &a, 0, nil, &size, &uid), L("mã thiết bị"))
        outUID = uid!.takeRetainedValue() as String

        let d = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        d.uuid = UUID(); d.name = "MeetingNote"; d.isPrivate = true; d.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(d, &tap), L("tạo tap"))

        var asbd = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        a = Self.address(kAudioTapPropertyFormat)
        try check(AudioObjectGetPropertyData(tap, &a, 0, nil, &size, &asbd), L("định dạng"))
        guard let format = AVAudioFormat(streamDescription: &asbd), format.commonFormat == .pcmFormatFloat32, let r = Resampler(format) else {
            throw AppError(L("Định dạng âm thanh máy không hỗ trợ"))
        }

        let agg: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MeetingNote", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outUID, kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: d.uuid.uuidString]],
        ]
        try check(AudioHardwareCreateAggregateDevice(agg as CFDictionary, &device), L("thiết bị gộp"))
        try check(AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { [weak self] _, input, time, _, _ in
            // the output device's own inputs, if any (a headset), come first; the tap is the last stream
            let all = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let want = format.isInterleaved ? 1 : Int(format.channelCount)
            guard all.count >= want else { return }
            let list = AudioBufferList.allocate(maximumBuffers: want)
            defer { free(list.unsafeMutablePointer) }
            for i in 0..<want { list[i] = all[all.count - want + i] }
            guard let b = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: list.unsafePointer) else { return }
            let host = time.pointee.mFlags.contains(.hostTimeValid) ? time.pointee.mHostTime : mach_absolute_time()
            self?.pulse.beat()
            self?.onAudio?(r.convert(b), AVAudioTime.seconds(forHostTime: host))
        }, L("bộ đọc"))
        try check(AudioDeviceStart(device, proc), L("bắt đầu"))
    }

    private func close() {
        if device != kAudioObjectUnknown {
            if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        outUID = ""; proc = nil; device = AudioObjectID(kAudioObjectUnknown); tap = AudioObjectID(kAudioObjectUnknown)
    }
}

/// One recorded channel: keeps it on the meeting's clock, writes it, and feeds the recognizer.
final class Channel {
    let speaker: String
    private let queue: DispatchQueue
    private let t0: TimeInterval
    private var samples = 0
    private var ended = false       // a capture may still deliver a little after the end
    private var writer: AudioWriter?
    private var rec: Listener
    private let make: (Lang, Double) throws -> Listener
    var onError: ((Error) -> Void)?      // the audio file could not be written
    private(set) var peak: Float = 0     // loudest sample so far: 0 means the source is silent or not permitted
    private(set) var level: Float = 0
    private(set) var heard = 0.0         // when it last was not silent, as system uptime

    init(speaker: String, t0: TimeInterval, lang: Lang, audio: URL?, make: @escaping (Lang, Double) throws -> Listener) throws {
        self.speaker = speaker; self.t0 = t0; self.make = make
        queue = DispatchQueue(label: "channel.\(speaker)", qos: .userInitiated)
        rec = try make(lang, 0)
        writer = try audio.map(AudioWriter.init)
        writer?.onError = { [weak self] in self?.onError?($0) }
    }

    /// `time`: the system uptime of the first sample.
    func push(_ pcm: [Float], _ time: Double) {
        queue.async { [self] in
            if ended { return }
            // a device change or a late start leaves a hole: fill it, so that both channels stay in step
            let hole = Int((time - t0) * 16000) - samples
            if hole > 8000 { add([Float](repeating: 0, count: hole)) }
            add(pcm)
            level = pcm.reduce(0) { max($0, abs($1)) }
            peak = max(peak, level)
            if level > 1e-4 { heard = time }
        }
    }

    private func add(_ pcm: [Float]) {
        samples += pcm.count
        writer?.write(pcm)
        rec.push(pcm)
    }

    func sync() { queue.async { [self] in writer?.sync() } }
    func waitUntilIdle() { queue.sync {}; rec.waitUntilIdle() }

    func switchTo(_ lang: Lang, failed: @escaping (Error) -> Void) {
        queue.async { [self] in
            do {
                let next = try make(lang, Double(samples) / 16000)
                rec.finish {}
                rec = next
            } catch { failed(error) }
        }
    }

    func finish(_ done: @escaping () -> Void) {
        queue.async { [self] in
            ended = true
            writer?.close(); writer = nil
            rec.finish(done)
        }
    }
}
