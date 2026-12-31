import AVFoundation
import AudioToolbox

let asrFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!

/// Converts any PCM stream to 16 kHz mono float, keeping resampler state between calls.
final class Resampler {
    private let conv: AVAudioConverter
    private let mono: AVAudioFormat
    init?(_ f: AVAudioFormat) {
        guard f.channelCount > 0, let m = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: f.sampleRate, channels: 1, interleaved: false),
              let c = AVAudioConverter(from: m, to: asrFormat) else { return nil }
        mono = m; conv = c
    }

    /// `b` must be float PCM (interleaved or not); its channels are averaged.
    func convert(_ b: AVAudioPCMBuffer) -> [Float] {
        let n = Int(b.frameLength), ch = Int(b.format.channelCount)
        guard n > 0, let src = b.floatChannelData, let m = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: b.frameLength) else { return [] }
        m.frameLength = b.frameLength
        let dst = m.floatChannelData![0]
        for i in 0..<n {
            var s: Float = 0
            for c in 0..<ch { s += b.format.isInterleaved ? src[0][i * ch + c] : src[c][i] }
            dst[i] = s / Float(ch)
        }
        guard let out = AVAudioPCMBuffer(pcmFormat: asrFormat, frameCapacity: AVAudioFrameCount(Double(n) * 16000 / mono.sampleRate) + 64) else { return [] }
        var fed = false
        conv.convert(to: out, error: nil) { _, st in
            if fed { st.pointee = .noDataNow; return nil }
            fed = true; st.pointee = .haveData; return m
        }
        return Array(UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength)))
    }
}

/// `from`: seconds to skip.
func readAudio(_ url: URL, from: Double = 0, _ body: ([Float]) -> Void) throws {
    let f = try AVAudioFile(forReading: url)
    if from > 0 { f.framePosition = min(f.length, AVAudioFramePosition(from * f.processingFormat.sampleRate)) }
    guard let r = Resampler(f.processingFormat), let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 48000) else {
        throw AppError(L("Không đọc được định dạng âm thanh"))
    }
    while f.framePosition < f.length {
        try f.read(into: b)
        if b.frameLength == 0 { break }
        body(r.convert(b))
    }
}

/// Records 16 kHz mono audio. While recording it is a bare AAC stream (.aac), readable however abruptly the app or the
/// Mac stops; closing it turns it into the .m4a asked for.
final class AudioWriter {
    private var file: AVAudioFile?
    private let raw: URL
    private var unsynced = 0
    private var failed = false
    var onError: ((Error) -> Void)?      // the first failure only

    init(_ url: URL) throws {
        raw = url.deletingPathExtension().appendingPathExtension("aac")
        file = try AVAudioFile(forWriting: raw, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16000,
                                                           AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32000],
                               commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    func write(_ pcm: [Float]) {
        guard let file, !pcm.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: asrFormat, frameCapacity: AVAudioFrameCount(pcm.count)) else { return }
        b.frameLength = b.frameCapacity
        pcm.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: pcm.count) }
        do { try file.write(from: b) } catch { if !failed { failed = true; onError?(error) } }
        unsynced += pcm.count
        if unsynced > 16000 * 4 { sync() }
    }

    /// Onto the disk itself, so that a power cut takes only the last seconds.
    func sync() {
        unsynced = 0
        let fd = open(raw.path, O_RDONLY)
        if fd >= 0 { fsync(fd); Darwin.close(fd) }
    }

    func close() {
        guard file != nil else { return }
        file = nil
        do { try Self.finalize(raw) } catch { Log.write("audio kept as .aac: \(Log.code(error))") }
    }

    /// Moves the packets of a bare .aac into an .m4a beside it, without encoding again, then removes the .aac.
    @discardableResult
    static func finalize(_ raw: URL) throws -> URL {
        func check(_ s: OSStatus) throws { if s != noErr { throw AppError(L("Không đóng được file âm thanh (lỗi \(Int(s)))")) } }
        let out = raw.deletingPathExtension().appendingPathExtension("m4a")
        let part = raw.deletingPathExtension().appendingPathExtension("part")
        try? FileManager.default.removeItem(at: part)
        var i: AudioFileID?, o: AudioFileID?
        try check(AudioFileOpenURL(raw as CFURL, .readPermission, kAudioFileAAC_ADTSType, &i))
        defer { AudioFileClose(i!) }
        var f = AudioStreamBasicDescription(), n = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check(AudioFileGetProperty(i!, kAudioFilePropertyDataFormat, &n, &f))
        var total: Int64 = 0
        do {
            try check(AudioFileCreateWithURL(part as CFURL, kAudioFileM4AType, &f, .eraseFile, &o))
            defer { if let o { AudioFileClose(o) } }
            var size: UInt32 = 0
            if AudioFileGetPropertyInfo(i!, kAudioFilePropertyMagicCookieData, &size, nil) == noErr, size > 0 {
                var cookie = [UInt8](repeating: 0, count: Int(size))
                try check(AudioFileGetProperty(i!, kAudioFilePropertyMagicCookieData, &size, &cookie))
                try check(AudioFileSetProperty(o!, kAudioFilePropertyMagicCookieData, size, cookie))
            }
            var data = [UInt8](repeating: 0, count: 256 * 1024)
            var descs = [AudioStreamPacketDescription](repeating: .init(), count: 256)
            while true {
                var bytes = UInt32(data.count), packets = UInt32(descs.count)
                let s = AudioFileReadPacketData(i!, false, &bytes, &descs, total, &packets, &data)
                // the last packet of a stream cut short is not whole: keep everything before it
                if packets == 0 { break }
                try check(AudioFileWritePackets(o!, false, bytes, descs, total, &packets, data))
                total += Int64(packets)
                if s != noErr { break }
            }
            guard total > 0 else { throw AppError(L("File âm thanh trống")) }
            // the encoder's own lead-in, so that playing starts at the meeting's first sample
            let lead: Int64 = 2112
            if total * 1024 > lead {
                var t = AudioFilePacketTableInfo(mNumberValidFrames: total * 1024 - lead, mPrimingFrames: Int32(lead), mRemainderFrames: 0)
                AudioFileSetProperty(o!, kAudioFilePropertyPacketTableInfo, UInt32(MemoryLayout.size(ofValue: t)), &t)
            }
            let s = AudioFileClose(o!); o = nil
            try check(s)
        } catch { try? FileManager.default.removeItem(at: part); throw error }
        // only a file that opens and is as long as what was recorded replaces it
        guard let back = try? AVAudioFile(forReading: part), abs(back.length - total * 1024) < 16000 else {
            try? FileManager.default.removeItem(at: part); throw AppError(L("File âm thanh đóng lại không đúng"))
        }
        try? FileManager.default.removeItem(at: out)
        try FileManager.default.moveItem(at: part, to: out)
        try FileManager.default.removeItem(at: raw)
        return out
    }
}
