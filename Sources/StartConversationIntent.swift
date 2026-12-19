import Foundation
import AppIntents

/// 「开始对话」意图：绑到动作按钮的快捷指令就调用它。
/// alwaysAllowed 让它在锁屏也能触发；打开 App 后由 App 判姿势、执行绑定动作。
/// 未解锁时系统停在 Face ID，解锁后 App 进前台自动继续（checkPendingIntent）。
struct StartConversationIntent: AppIntent {
    static var title: LocalizedStringResource = "开始对话"
    static var description = IntentDescription(
        "打开 Iris，按当前手机姿势开始语音通话、视频通话或你为该姿势安排的动作。")
    static var openAppWhenRun: Bool = true
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    static let notificationName = Notification.Name("iris.startConversation")
    static let pendingKey = "iris.pendingIntentTimestamp"

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.pendingKey)
        NotificationCenter.default.post(name: Self.notificationName, object: nil)
        return .result()
    }
}

struct IrisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartConversationIntent(),
            phrases: [
                "用 \(.applicationName) 开始对话",
                "\(.applicationName) 开始对话",
            ],
            shortTitle: "开始对话",
            systemImageName: "waveform.circle.fill"
        )
    }
}
