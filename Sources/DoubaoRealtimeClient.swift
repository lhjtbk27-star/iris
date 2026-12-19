import Foundation

/// 豆包实时对话客户端（火山引擎，原始 WebSocket JSON 协议，不依赖 SpeechEngineToB SDK）。
///
/// 依据火山引擎官方文档（2026-12 查）：
/// - 语音 Seeduplex：wss://openspeech.bytedance.com/api/v3/duplex/realtime/dialogue，model 固定 1.2.6.1
/// - 音视频 SeedRealtime 1.0：wss://openspeech.bytedance.com/api/v3/seedrealtime，model 固定 1.3.0.0，
///   视频帧事件 input_image_buffer.append，≤2 FPS，推荐 720p JPEG q75
/// - 鉴权头：X-Api-Key（控制台 API Key 管理获取）、X-Api-Connect-Id（每次连接唯一）
/// - 上行音频：input_audio_buffer.append，Base64 PCM 16kHz int16，20ms/640 字节一包，严格按实时节奏
/// - 静音保活：input_audio_mute.commit / input_audio_unmute.commit
/// - 下行：session.created、response.created/canceled/done、
///   response.output_audio.delta（Base64）、response.output_text.delta、
///   conversation.item.input_audio_transcription.delta、error
/// - 优雅关闭：先发 session.close 再断 WebSocket
///
/// ⚠️ 未用真实 Key 验证过：session 字段细节（输出格式、视频帧字段名、音色 extension）
/// 按文档结构推定，第一次真机联调时以服务端 error 事件为准修正。失败会如实显示，不假装接通。
final class DoubaoRealtimeClient: RealtimeProvider {
    var onEvent: ((ProviderEvent) -> Void)?
    let isDemo = false

    private let apiKey: String
    private var task: URLSessionWebSocketTask?
    private var mode: CallMode = .voice
    private var connected = false
    private var closedByUs = false
    private var connectTimeout: Timer?
    private var lastInstructions = ""
    private var retried = false
    private var frameCount = 0
    private var lastImage: Data?

    init(apiKey: String) {
        self.apiKey = apiKey
    }

    func connect(mode: CallMode, instructions: String) {
        self.mode = mode
        lastInstructions = instructions
        closedByUs = false
        let urlString = mode == .video
            ? "wss://openspeech.bytedance.com/api/v3/seedrealtime"
            : "wss://openspeech.bytedance.com/api/v3/duplex/realtime/dialogue"
        guard let url = URL(string: urlString) else {
            onEvent?(.failed("服务地址无效"))
            return
        }
        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Connect-Id")
        let task = URLSession.shared.webSocketTask(with: request)
        self.task = task
        task.resume()
        receiveLoop()
        sendSessionCreate(instructions: instructions)

        connectTimeout?.invalidate()
        connectTimeout = Timer.scheduledTimer(withTimeInterval: 25, repeats: false) { [weak self] _ in
            guard let self, !self.connected else { return }
            if !self.retried {
                self.retried = true
                self.onEvent?(.debug("连接超时，自动重试一次…"))
                self.task?.cancel(with: .goingAway, reason: nil)
                self.connect(mode: self.mode, instructions: self.lastInstructions)
            } else {
                self.onEvent?(.failed("连接豆包超时（已自动重试一次），请检查网络后重试"))
                self.disconnect()
            }
        }
    }

    private func sendSessionCreate(instructions: String) {
        var session: [String: Any] = [
            "model": mode == .video ? "1.3.0.0" : "1.2.6.1",
            "instructions": instructions,
            "audio": [
                "input": ["format": ["type": "pcm", "rate": 16000]],
                "output": ["format": ["type": "pcm_s16le", "rate": 24000]],
            ],
        ]
        if mode == .video {
            session["video"] = ["frame_format": "JPEG", "frame_rate": "2"]
        }
        send(["type": "session.create", "event_id": UUID().uuidString, "session": session])
    }

    func disconnect() {
        closedByUs = true
        connectTimeout?.invalidate()
        if connected {
            send(["type": "session.close", "event_id": UUID().uuidString])
        }
        // 给 session.close 一点时间再断，避免 ContextCanceled
        let task = self.task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            task?.cancel(with: .normalClosure, reason: nil)
        }
        self.task = nil
        connected = false
    }

    func setMuted(_ muted: Bool) {
        send(["type": muted ? "input_audio_mute.commit" : "input_audio_unmute.commit",
              "event_id": UUID().uuidString])
    }

    func sendAudioPCM16k(_ data: Data) {
        guard connected else { return }
        send(["type": "input_audio_buffer.append",
              "event_id": UUID().uuidString,
              "audio": data.base64EncodedString()])
    }

    func sendImageJPEG(_ data: Data) {
        guard mode == .video else { return }
        lastImage = data
        guard connected else { return }
        frameCount += 1
        send(["type": "input_image_buffer.append",
              "event_id": UUID().uuidString,
              "frame_id": "frame_\(frameCount)",
              "image": data.base64EncodedString()])
        if frameCount == 1 || frameCount % 10 == 0 {
            onEvent?(.debug("已发送视频帧 \(frameCount) 张（每张约 \(data.count / 1024)KB）"))
        }
    }

    // MARK: - 收发

    private func send(_ object: [String: Any]) {
        guard let task,
              let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { [weak self] error in
            if let error, !(self?.closedByUs ?? true) {
                self?.onEvent?(.failed("发送失败：\(error.localizedDescription)"))
            }
        }
    }

    private func receiveLoop() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                if !self.closedByUs {
                    self.onEvent?(.failed("连接断开：\(error.localizedDescription)"))
                }
            case .success(let message):
                if case .string(let text) = message {
                    self.handleEvent(text)
                }
                if !self.closedByUs {
                    self.receiveLoop()
                }
            }
        }
    }

    private func handleEvent(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return }

        switch type {
        case "session.created":
            connected = true
            onEvent?(.debug("会话已建立（\(mode == .video ? "视频" : "语音")通道）"))
            if mode == .video, let img = lastImage { sendImageJPEG(img) }
            connectTimeout?.invalidate()
            onEvent?(.connected)
            onEvent?(.listening)
        case "response.created":
            onEvent?(.speaking)
        case "response.canceled":
            onEvent?(.interrupted)
            onEvent?(.listening)
        case "response.done":
            onEvent?(.listening)
        case "response.output_audio.delta":
            if let b64 = obj["delta"] as? String,
               let audio = Data(base64Encoded: b64) {
                onEvent?(.audioChunk(audio))
            }
        case "response.output_text.delta":
            if let delta = obj["delta"] as? String, !delta.isEmpty {
                onEvent?(.assistantTranscript(delta))
            }
        case "conversation.item.input_audio_transcription.delta",
             "conversation.item.input_audio_transcription.completed":
            let transcript = (obj["delta"] as? String) ?? (obj["transcript"] as? String) ?? ""
            if !transcript.isEmpty {
                onEvent?(.userTranscript(transcript))
            }
        case "error":
            let message = extractErrorMessage(obj)
            if connected {
                onEvent?(.debug("服务端事件错误：\(message)"))
            } else {
                onEvent?(.failed("豆包返回错误：\(message)"))
            }
        default:
            break
        }
    }

    private func extractErrorMessage(_ obj: [String: Any]) -> String {
        if let err = obj["error"] as? [String: Any] {
            let code = err["code"].map { "\($0)" } ?? ""
            let msg = (err["message"] as? String) ?? ""
            return [code, msg].filter { !$0.isEmpty }.joined(separator: " ")
        }
        if let msg = obj["message"] as? String { return msg }
        return "未知错误（联调时看服务端原文）"
    }
}
