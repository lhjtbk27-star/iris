import Foundation
import Combine
import SwiftUI
import AVFoundation
import UIKit

/// 全局路由与动作执行：动作按钮意图、首页入口、姿势绑定都汇到这里。
final class AppState: ObservableObject {
    @Published var selectedTab = 0
    @Published var activeCall: CallMode?
    @Published var showTextChat = false
    @Published var toast: String?

    @Published var bindings = BindingStore()
    @Published var settings = SettingsStore()
    @Published var history = HistoryStore()
    @Published var postureEngine = PostureEngine()

    private var toastTimer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    init() {
        // 嵌套 ObservableObject 的变化默认不会通知父级，
        // 界面只观察 AppState 时姿势读数/绑定会“冻住”不刷新。
        // 把四个子 store 的 objectWillChange 转发出来。
        for publisher in [bindings.objectWillChange, settings.objectWillChange,
                          history.objectWillChange, postureEngine.objectWillChange] {
            publisher
                .sink { [weak self] _ in self?.objectWillChange.send() }
                .store(in: &cancellables)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleIntentNotification),
            name: StartConversationIntent.notificationName, object: nil)
    }

    // MARK: 意图入口（动作按钮 / 快捷指令 / Siri）

    @objc private func handleIntentNotification() {
        runPostureTrigger()
    }

    /// App 冷启动时意图可能先于界面运行，用 UserDefaults 时间戳兜底检查。
    func checkPendingIntent() {
        let ts = UserDefaults.standard.double(forKey: StartConversationIntent.pendingKey)
        guard ts > 0, Date().timeIntervalSince1970 - ts < 30 else { return }
        UserDefaults.standard.removeObject(forKey: StartConversationIntent.pendingKey)
        runPostureTrigger()
    }

    /// 姿势即意图：采样稳定姿势 → 查绑定 → 执行。
    func runPostureTrigger() {
        postureEngine.sampleStablePosture { [weak self] posture in
            guard let self else { return }
            let action = self.bindings.action(for: posture)
            Haptics.play(for: action, enabled: self.bindings.hapticsEnabled)
            self.execute(action, posture: posture)
        }
    }

    func execute(_ action: PostureAction, posture: Posture? = nil) {
        switch action {
        case .voiceCall:
            activeCall = .voice
        case .videoCall:
            activeCall = .video
        case .textChat:
            selectedTab = 0
            showTextChat = true
        case .flashlight:
            toggleFlashlight()
        case .paymentAlipay:
            openURLString("alipay://platformapi/startapp?appId=20000056",
                          failure: "没能打开支付宝付款码，请确认已安装支付宝")
        case .paymentWeChat:
            showToast("微信付款码核心接入中，先用支付宝或手动打开微信")
        case .openApp:
            let param = posture.flatMap { bindings.parameters[$0] } ?? ""
            if param.isEmpty {
                showToast("这个姿势的打开 App 还没填 URL Scheme，去姿势页设置")
            } else {
                openURLString(param, failure: "打不开这个链接：\(param)")
            }
        case .runShortcut:
            let name = posture.flatMap { bindings.parameters[$0] } ?? ""
            if name.isEmpty {
                showToast("这个姿势还没填快捷指令名字，去姿势页设置")
            } else {
                let encoded = name.addingPercentEncoding(
                    withAllowedCharacters: .urlQueryAllowed) ?? name
                openURLString("shortcuts://run-shortcut?name=\(encoded)",
                              failure: "没能运行快捷指令「\(name)」")
            }
        case .none:
            showToast("这个姿势设为无动作")
        case .unassigned:
            let name = posture?.title ?? "这个姿势"
            showToast("\(name)还没设置动作，去姿势页给它安排一个")
            selectedTab = 1
        }
    }

    // MARK: 外部动作

    private func toggleFlashlight() {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
            showToast("这台设备没有手电筒")
            return
        }
        do {
            try device.lockForConfiguration()
            device.torchMode = device.torchMode == .on ? .off : .on
            device.unlockForConfiguration()
            showToast(device.torchMode == .on ? "手电筒已打开" : "手电筒已关闭")
        } catch {
            showToast("手电筒开关失败：\(error.localizedDescription)")
        }
    }

    private func openURLString(_ string: String, failure: String) {
        guard let url = URL(string: string) else {
            showToast(failure)
            return
        }
        UIApplication.shared.open(url) { [weak self] ok in
            if !ok { self?.showToast(failure) }
        }
    }

    func showToast(_ message: String) {
        toast = message
        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(withTimeInterval: 3.2, repeats: false) { [weak self] _ in
            self?.toast = nil
        }
    }
}
