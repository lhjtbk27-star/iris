import Foundation
import SwiftUI

// MARK: - 姿势（六个槽位，核心模型定版）

enum Posture: String, CaseIterable, Codable, Identifiable {
    case faceUp        // 平放：手持、屏幕朝上、底部话筒对嘴
    case portrait      // 立直：后摄朝前
    case landscapeLeft // 左侧放
    case landscapeRight// 右侧放
    case upsideDown    // 垂下 / 倒置
    case faceDown      // 屏幕朝下
    case unknown       // 临界 / 判不出

    var id: String { rawValue }

    /// 六个可配置槽位（不含 unknown）
    static var slots: [Posture] {
        [.faceUp, .portrait, .landscapeLeft, .landscapeRight, .upsideDown, .faceDown]
    }

    var title: String {
        switch self {
        case .faceUp: return "平放"
        case .portrait: return "立直"
        case .landscapeLeft: return "左侧放"
        case .landscapeRight: return "右侧放"
        case .upsideDown: return "垂下"
        case .faceDown: return "屏幕朝下"
        case .unknown: return "临界姿势"
        }
    }

    var hint: String {
        switch self {
        case .faceUp: return "手持、屏幕朝上、底部对嘴"
        case .portrait: return "竖起来，后置镜头朝前"
        case .landscapeLeft: return "横过来，顶部朝左"
        case .landscapeRight: return "横过来，顶部朝右"
        case .upsideDown: return "倒过来，顶部朝下"
        case .faceDown: return "屏幕朝下扣着"
        case .unknown: return "角度在两个姿势之间"
        }
    }

    var symbol: String {
        switch self {
        case .faceUp: return "iphone.gen3.radiowaves.left.and.right"
        case .portrait: return "iphone.gen3"
        case .landscapeLeft: return "iphone.gen3.landscape"
        case .landscapeRight: return "iphone.gen3.landscape"
        case .upsideDown: return "arrow.up.and.down.text.horizontal"
        case .faceDown: return "iphone.slash"
        case .unknown: return "questionmark.circle"
        }
    }
}

// MARK: - 姿势绑定的动作（大纲菜单，不写死任何默认之外的映射）

enum PostureAction: String, CaseIterable, Codable, Identifiable {
    case unassigned   // 未设置（其余姿势的初始状态）
    case none         // 无动作
    case voiceCall    // 语音通话
    case videoCall    // 视频通话
    case textChat     // 文字对话
    case flashlight   // 手电筒
    case paymentAlipay// 付款码（支付宝）
    case paymentWeChat// 付款码（微信，核心接入中）
    case openApp      // 打开 App（URL Scheme，参数自填）
    case runShortcut  // 运行快捷指令（名字自填）

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unassigned: return "未设置"
        case .none: return "无动作"
        case .voiceCall: return "语音通话"
        case .videoCall: return "视频通话"
        case .textChat: return "文字对话"
        case .flashlight: return "手电筒"
        case .paymentAlipay: return "付款码（支付宝）"
        case .paymentWeChat: return "付款码（微信）"
        case .openApp: return "打开 App"
        case .runShortcut: return "运行快捷指令"
        }
    }

    var symbol: String {
        switch self {
        case .unassigned: return "minus.circle.dashed"
        case .none: return "nosign"
        case .voiceCall: return "phone.fill"
        case .videoCall: return "video.fill"
        case .textChat: return "text.bubble.fill"
        case .flashlight: return "flashlight.on.fill"
        case .paymentAlipay: return "qrcode"
        case .paymentWeChat: return "qrcode.viewfinder"
        case .openApp: return "arrow.up.forward.app.fill"
        case .runShortcut: return "bolt.fill"
        }
    }

    /// 需要用户填参数的动作
    var needsParameter: Bool { self == .openApp || self == .runShortcut }
    var parameterPrompt: String {
        switch self {
        case .openApp: return "URL Scheme，如 alipay:// 或 weixin://"
        case .runShortcut: return "快捷指令的名字"
        default: return ""
        }
    }
}

// MARK: - 通话模式

enum CallMode: String, Identifiable {
    case voice
    case video
    var id: String { rawValue }
    var title: String { self == .voice ? "语音通话" : "视频通话" }
}

// MARK: - 绑定存储（UserDefaults 持久化）

final class BindingStore: ObservableObject {
    @Published var bindings: [Posture: PostureAction] {
        didSet { save() }
    }
    @Published var parameters: [Posture: String] {
        didSet { save() }
    }
    @Published var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics) }
    }

    private enum Keys {
        static let bindings = "iris.bindings.v1"
        static let parameters = "iris.parameters.v1"
        static let haptics = "iris.hapticsEnabled"
    }

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Keys.bindings),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            var map: [Posture: PostureAction] = [:]
            for (k, v) in decoded {
                if let p = Posture(rawValue: k), let a = PostureAction(rawValue: v) {
                    map[p] = a
                }
            }
            bindings = map
        } else {
            // 只有两个推荐默认，其余未设置（用户定版，不写死）
            bindings = [.faceUp: .voiceCall, .portrait: .videoCall]
        }
        if let data = defaults.data(forKey: Keys.parameters),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            var map: [Posture: String] = [:]
            for (k, v) in decoded {
                if let p = Posture(rawValue: k) { map[p] = v }
            }
            parameters = map
        } else {
            parameters = [:]
        }
        hapticsEnabled = defaults.object(forKey: Keys.haptics) as? Bool ?? true
    }

    func action(for posture: Posture) -> PostureAction {
        bindings[posture] ?? .unassigned
    }

    private func save() {
        let defaults = UserDefaults.standard
        let b = Dictionary(uniqueKeysWithValues: bindings.map { ($0.key.rawValue, $0.value.rawValue) })
        if let data = try? JSONEncoder().encode(b) {
            defaults.set(data, forKey: Keys.bindings)
        }
        let p = Dictionary(uniqueKeysWithValues: parameters.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(p) {
            defaults.set(data, forKey: Keys.parameters)
        }
    }
}

// MARK: - 设置（非密钥部分）

final class SettingsStore: ObservableObject {
    @Published var persona: String {
        didSet { UserDefaults.standard.set(persona, forKey: "iris.persona") }
    }
    @Published var voiceName: String {
        didSet { UserDefaults.standard.set(voiceName, forKey: "iris.voiceName") }
    }
    @Published var textModelID: String {
        didSet { UserDefaults.standard.set(textModelID, forKey: "iris.textModelID") }
    }
    @Published var historyShared: Bool {
        didSet { UserDefaults.standard.set(historyShared, forKey: "iris.historyShared") }
    }
    @Published var captionsDefaultOn: Bool {
        didSet { UserDefaults.standard.set(captionsDefaultOn, forKey: "iris.captionsDefaultOn") }
    }
    @Published var totalCallSeconds: Int {
        didSet { UserDefaults.standard.set(totalCallSeconds, forKey: "iris.totalCallSeconds") }
    }

    init() {
        let d = UserDefaults.standard
        persona = d.string(forKey: "iris.persona")
            ?? "你是 Iris，一个自然、简洁的中文语音助手。说话像真人聊天，不要长篇大论；看画面时直接说你看到什么。"
        voiceName = d.string(forKey: "iris.voiceName") ?? ""
        textModelID = d.string(forKey: "iris.textModelID") ?? ""
        historyShared = d.object(forKey: "iris.historyShared") as? Bool ?? true
        captionsDefaultOn = d.object(forKey: "iris.captionsDefaultOn") as? Bool ?? true
        totalCallSeconds = d.integer(forKey: "iris.totalCallSeconds")
    }
}

// MARK: - 对话历史（文字与语音字幕同一条时间线，可关）

struct ChatMessage: Identifiable, Codable, Equatable {
    var id = UUID()
    var role: String          // "user" / "assistant"
    var text: String
    var date = Date()
    var source: String = "text" // text / voice / video
}

final class HistoryStore: ObservableObject {
    @Published var messages: [ChatMessage] {
        didSet { save() }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: "iris.history.v1"),
           let decoded = try? JSONDecoder().decode([ChatMessage].self, from: data) {
            messages = decoded
        } else {
            messages = []
        }
    }

    func append(role: String, text: String, source: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        messages.append(ChatMessage(role: role, text: trimmed, source: source))
        if messages.count > 500 { messages.removeFirst(messages.count - 500) }
    }

    func clear() { messages = [] }

    private func save() {
        if let data = try? JSONEncoder().encode(messages) {
            UserDefaults.standard.set(data, forKey: "iris.history.v1")
        }
    }
}
