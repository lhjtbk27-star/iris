import Foundation
import AVFoundation

// MARK: - 实时对话 Provider 抽象
// 第一版只有豆包一个实现；千问/Gemini/OpenAI 以后按同一协议接入，通话页不改。

enum ProviderEvent {
    case connected
    case listening
    case speaking
    case userTranscript(String)       // 用户说话字幕（增量或整句）
    case assistantTranscript(String)  // Iris 说话字幕
    case audioChunk(Data)             // 下行 PCM（24kHz / int16 / 单声道）
    case interrupted                  // 被用户打断，清空播放队列
    case failed(String)               // 诚实失败，带原因
    case ended
    case debug(String)                // 诊断信息（帧计数/服务端事件），界面小字显示
}

protocol RealtimeProvider: AnyObject {
    var onEvent: ((ProviderEvent) -> Void)? { get set }
    var isDemo: Bool { get }
    func connect(mode: CallMode, instructions: String)
    func disconnect()
    func setMuted(_ muted: Bool)
    func sendAudioPCM16k(_ data: Data)   // 16kHz int16 单声道，20ms=640 字节一包
    func sendImageJPEG(_ data: Data)     // 视频帧，≤2 FPS
}

// MARK: - 演示模式（没填 API Key 时）
// 明确标注演示：姿势→通话整条链可真机测，但不连任何模型、不假装是豆包。

final class MockProvider: NSObject, RealtimeProvider, AVSpeechSynthesizerDelegate {
    var onEvent: ((ProviderEvent) -> Void)?
    let isDemo = true

    private let synth = AVSpeechSynthesizer()
    private var timers: [Timer] = []
    private var mode: CallMode = .voice
    private var muted = false
    private var turn = 0

    private let script: [(String, String)] = [
        ("", "你好，我是 Iris。这是演示模式，还没有填 API Key，所以我还不能真正听你说话。"),
        ("", "你现在测的是姿势到通话这条链：平放进语音，立直进视频，判得对不对、震动对不对。"),
        ("", "等你在设置里填好火山引擎的 Key，这里就会换成豆包实时对话。"),
    ]

    override init() {
        super.init()
        synth.delegate = self
    }

    func connect(mode: CallMode, instructions: String) {
        self.mode = mode
        turn = 0
        schedule(after: 0.7) { [weak self] in
            guard let self else { return }
            self.onEvent?(.connected)
            self.speakNext()
        }
    }

    private func speakNext() {
        guard turn < script.count else {
            onEvent?(.listening)
            onEvent?(.assistantTranscript("（演示结束，挂断即可。填好 Key 后这里是真对话。）"))
            return
        }
        let line = script[turn].1
        turn += 1
        onEvent?(.speaking)
        onEvent?(.assistantTranscript(line))
        let utterance = AVSpeechUtterance(string: line)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synth.speak(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                           didFinish utterance: AVSpeechUtterance) {
        onEvent?(.listening)
        schedule(after: 1.2) { [weak self] in self?.speakNext() }
    }

    func disconnect() {
        timers.forEach { $0.invalidate() }
        timers = []
        synth.stopSpeaking(at: .immediate)
        onEvent?(.ended)
    }

    func setMuted(_ muted: Bool) {
        self.muted = muted
        if muted { synth.pauseSpeaking(at: .word) }
        else { synth.continueSpeaking() }
    }

    func sendAudioPCM16k(_ data: Data) { /* 演示模式不处理上行音频 */ }
    func sendImageJPEG(_ data: Data) { /* 演示模式不处理视频帧 */ }

    private func schedule(after seconds: TimeInterval, _ block: @escaping () -> Void) {
        let t = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in block() }
        timers.append(t)
    }
}
