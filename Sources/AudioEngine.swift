import Foundation
import AVFoundation

/// 通话音频：麦克风 → 16kHz int16 PCM 分包上行；下行 24kHz PCM 播放。
/// 用 voiceChat 模式吃系统回声消除（AEC），避免 Iris 的声音被自己听见。
final class AudioEngine {
    var onMicChunk: ((Data) -> Void)?   // 每包 640 字节 = 20ms
    var muted = false

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var converter: AVAudioConverter?
    private var pending = Data()
    private var started = false

    private let micFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                          sampleRate: 16000, channels: 1,
                                          interleaved: true)!
    private let playFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                           sampleRate: 24000, channels: 1,
                                           interleaved: true)!

    func start() throws {
        guard !started else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat,
                                options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        // voiceChat 默认走听筒音量，强制外放扬声器
        try? session.overrideOutputAudioPort(.speaker)

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        converter = AVAudioConverter(from: inputFormat, to: micFormat)

        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            self?.handleMic(buffer)
        }

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: playFormat)
        engine.prepare()
        try engine.start()
        player.play()
        started = true
    }

    func stop() {
        guard started else { return }
        started = false
        engine.inputNode.removeTap(onBus: 0)
        player.stop()
        engine.stop()
        pending = Data()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: 上行

    private func handleMic(_ buffer: AVAudioPCMBuffer) {
        guard !muted, let converter else { return }
        let ratio = 16000.0 / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: micFormat, frameCapacity: capacity) else { return }
        var error: NSError?
        var fed = false
        converter.convert(to: out, error: &error) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0,
              let channel = out.int16ChannelData?[0] else { return }
        pending.append(Data(bytes: channel, count: Int(out.frameLength) * 2))
        while pending.count >= 640 {
            let chunk = pending.prefix(640)
            pending.removeFirst(640)
            onMicChunk?(Data(chunk))
        }
    }

    // MARK: 下行

    func playPCM24k(_ data: Data) {
        guard started, data.count >= 2 else { return }
        let frames = AVAudioFrameCount(data.count / 2)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: playFormat, frameCapacity: frames),
              let channel = buffer.int16ChannelData?[0] else { return }
        buffer.frameLength = frames
        data.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                memcpy(channel, base, Int(frames) * 2)
            }
        }
        // 下行音量偏小，整体增益 1.8 倍并限幅
        for i in 0..<Int(frames) {
            let v = Int32(channel[i]) * 18 / 10
            channel[i] = Int16(max(-32768, min(32767, v)))
        }
        player.scheduleBuffer(buffer, completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    /// 被打断时立刻清空已排队的播放。
    func flushPlayback() {
        player.stop()
        if started { player.play() }
    }
}
