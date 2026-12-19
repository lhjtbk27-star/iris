import SwiftUI
import AVFoundation

enum CallState: Equatable {
    case connecting
    case listening
    case speaking
    case failed(String)
    case ended

    var label: String {
        switch self {
        case .connecting: return "连接中…"
        case .listening: return "在听你说"
        case .speaking: return "Iris 在说"
        case .failed: return "连接失败"
        case .ended: return "已挂断"
        }
    }
}

final class CallViewModel: ObservableObject {
    @Published var state: CallState = .connecting
    @Published var mode: CallMode
    @Published var muted = false
    @Published var captionsOn: Bool
    @Published var userCaption = ""
    @Published var assistantCaption = ""
    @Published var elapsed = 0
    @Published var isDemo = false
    @Published var debugText = ""

    let camera = CameraManager()
    private var provider: RealtimeProvider?
    private let audio = AudioEngine()
    private var timer: Timer?
    private var startedAt: Date?
    private let settings: SettingsStore
    private let history: HistoryStore
    private var savedToHistory = false

    init(mode: CallMode, settings: SettingsStore, history: HistoryStore) {
        self.mode = mode
        self.settings = settings
        self.history = history
        self.captionsOn = settings.captionsDefaultOn
    }

    func start() {
        // 演示模式也要先请求麦克风：否则系统从未询问过，
        // 系统设置里连麦克风开关都不会出现。
        if AVAudioApplication.shared.recordPermission == .undetermined {
            state = .connecting
            AVAudioApplication.requestRecordPermission { [weak self] _ in
                DispatchQueue.main.async { self?.begin() }
            }
            return
        }
        begin()
    }

    private func begin() {
        state = .connecting
        userCaption = ""
        assistantCaption = ""
        savedToHistory = false

        let key = KeychainStore.read(.realtimeAPIKey)
        let provider: RealtimeProvider = key.isEmpty
            ? MockProvider()
            : DoubaoRealtimeClient(apiKey: key)
        self.provider = provider
        isDemo = provider.isDemo

        provider.onEvent = { [weak self] event in
            DispatchQueue.main.async { self?.handle(event) }
        }

        if !provider.isDemo {
            audio.onMicChunk = { [weak self] chunk in
                self?.provider?.sendAudioPCM16k(chunk)
            }
            do {
                try audio.start()
            } catch {
                state = .failed("麦克风启动失败：\(error.localizedDescription)。请在设置里确认麦克风权限。")
                return
            }
        }

        if mode == .video {
            startCamera()
        }

        startedAt = Date()
        elapsed = 0
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let startedAt = self.startedAt else { return }
            self.elapsed = Int(Date().timeIntervalSince(startedAt))
        }

        provider.connect(mode: mode, instructions: settings.persona + (mode == .video
            ? "\n当前是视频通话，你能持续看到用户摄像头传来的画面。用户问画面里有什么时，直接根据你看到的画面回答，不要说看不到、不要让用户开摄像头。"
            : "\n当前是语音通话。"))
    }

    private func handle(_ event: ProviderEvent) {
        switch event {
        case .connected:
            if state == .connecting { state = .listening }
        case .listening:
            state = .listening
        case .speaking:
            state = .speaking
        case .userTranscript(let text):
            userCaption = text
        case .assistantTranscript(let text):
            // 豆包是增量 delta，演示模式是整句；长文本直接替换、短增量拼接
            if text.count > 24 {
                assistantCaption = text
            } else {
                assistantCaption += text
            }
        case .audioChunk(let data):
            audio.playPCM24k(data)
        case .interrupted:
            audio.flushPlayback()
        case .failed(let message):
            state = .failed(message)
            timer?.invalidate()
        case .debug(let text):
            debugText = text
        case .ended:
            if state != .ended { state = .ended }
        }
    }

    func retry() {
        teardown(keepState: true)
        start()
    }

    func toggleMute() {
        muted.toggle()
        audio.muted = muted
        provider?.setMuted(muted)
    }

    func switchMode() {
        let next: CallMode = mode == .voice ? .video : .voice
        teardown(keepState: true)
        mode = next
        start()
    }

    func switchCamera() {
        camera.switchCamera()
    }

    private func startCamera() {
        camera.onFrameJPEG = { [weak self] jpeg in
            self?.provider?.sendImageJPEG(jpeg)
        }
        camera.start(position: .back)
    }

    func hangUp() {
        guard state != .ended else { return }
        saveCaptionsToHistory()
        if elapsed > 0 {
            settings.totalCallSeconds += elapsed
        }
        teardown(keepState: false)
        state = .ended
    }

    private func saveCaptionsToHistory() {
        guard settings.historyShared, !savedToHistory else { return }
        savedToHistory = true
        let source = mode == .video ? "video" : "voice"
        history.append(role: "user", text: userCaption, source: source)
        history.append(role: "assistant", text: assistantCaption, source: source)
    }

    private func teardown(keepState: Bool) {
        provider?.disconnect()
        provider = nil
        audio.stop()
        camera.stop()
        timer?.invalidate()
        if !keepState {
            // 挂断后由界面关闭
        }
    }

    var elapsedText: String {
        String(format: "%02d:%02d", elapsed / 60, elapsed % 60)
    }
}

struct CallView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm: CallViewModel

    init(mode: CallMode, settings: SettingsStore, history: HistoryStore) {
        _vm = StateObject(wrappedValue: CallViewModel(
            mode: mode, settings: settings, history: history))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if vm.mode == .video {
                CameraPreview(session: vm.camera.session)
                    .ignoresSafeArea()
                LinearGradient(colors: [.black.opacity(0.45), .clear, .black.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            }

            VStack(spacing: 18) {
                header
                Spacer()
                if vm.mode == .voice {
                    OrbView(speaking: vm.state == .speaking,
                            listening: vm.state == .listening)
                    Spacer()
                }
                if vm.captionsOn {
                    captions
                }
                if case .failed(let message) = vm.state {
                    failureBox(message)
                }
                controls
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
        }
        .onAppear { vm.start() }
        .onDisappear { vm.hangUp() }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Iris")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
            Text("\(vm.mode.title) · \(vm.state.label) · \(vm.elapsedText)")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
            if vm.isDemo {
                Text("演示模式（未填 API Key）")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.orange.opacity(0.9), in: Capsule())
                    .foregroundStyle(.white)
            }
            if vm.mode == .video && vm.camera.permissionDenied {
                Text("摄像头权限未开启，去系统设置里允许 Iris 使用摄像头")
                    .font(.caption)
                    .foregroundStyle(.yellow)
            }
        }
    }

    private var captions: some View {
        VStack(spacing: 8) {
            if !vm.debugText.isEmpty {
                Text(vm.debugText)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
            }
            if !vm.userCaption.isEmpty {
                Text(vm.userCaption)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }
            if !vm.assistantCaption.isEmpty {
                Text(vm.assistantCaption)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(minHeight: 56)
        .padding(.horizontal, 8)
    }

    private func failureBox(_ message: String) -> some View {
        VStack(spacing: 12) {
            Text(message)
                .font(.callout)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Button("重试连接") { vm.retry() }
                .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
    }

    private var controls: some View {
        HStack(spacing: 22) {
            controlButton(symbol: vm.muted ? "mic.slash.fill" : "mic.fill",
                          label: vm.muted ? "取消静音" : "静音") {
                vm.toggleMute()
            }
            controlButton(symbol: vm.mode == .voice ? "video.fill" : "phone.fill",
                          label: vm.mode == .voice ? "转视频" : "转语音") {
                vm.switchMode()
            }
            if vm.mode == .video {
                controlButton(symbol: "arrow.triangle.2.circlepath.camera.fill",
                              label: "前后摄") {
                    vm.switchCamera()
                }
            }
            controlButton(symbol: vm.captionsOn ? "captions.bubble.fill" : "captions.bubble",
                          label: "字幕") {
                vm.captionsOn.toggle()
            }
            Button {
                vm.hangUp()
                dismiss()
            } label: {
                VStack(spacing: 6) {
                    Image(systemName: "phone.down.fill")
                        .font(.title2.weight(.semibold))
                        .frame(width: 62, height: 62)
                        .background(.red, in: Circle())
                        .foregroundStyle(.white)
                    Text("挂断")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
    }

    private func controlButton(symbol: String, label: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .frame(width: 56, height: 56)
                    .background(.white.opacity(0.18), in: Circle())
                    .foregroundStyle(.white)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }
}
