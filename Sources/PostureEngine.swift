import Foundation
import CoreMotion
import UIKit

/// 姿势识别：CoreMotion 重力向量 → 六姿势。
/// 重力向量在设备坐标系里指向地心：
/// 平放屏幕朝上 ≈ (0,0,-1)，立直 ≈ (0,-1,0)，垂下 ≈ (0,1,0)，
/// 屏幕朝下 ≈ (0,0,1)，横放时 x 分量占主导。
enum PostureClassifier {
    /// 主导轴阈值。平放手持底部对嘴时手机是斜的，阈值不能太高。
    static let threshold: Double = 0.55

    static func classify(gravityX x: Double, y: Double, z: Double) -> Posture {
        let ax = abs(x), ay = abs(y), az = abs(z)
        let dominant = max(ax, ay, az)
        guard dominant >= threshold else { return .unknown }
        if dominant == az {
            return z < 0 ? .faceUp : .faceDown
        }
        if dominant == ay {
            return y < 0 ? .portrait : .upsideDown
        }
        // x 占主导：顶部朝左时设备 x 轴朝上，重力为 -x
        return x < 0 ? .landscapeLeft : .landscapeRight
    }
}

/// 实时姿势引擎：首页/姿势页的实时读数 + 触发时的稳定采样。
final class PostureEngine: ObservableObject {
    @Published var current: Posture = .unknown
    @Published var gravity: (x: Double, y: Double, z: Double) = (0, 0, 0)

    private let motion = CMMotionManager()
    private var running = false
    private var lastGravityPublish = Date.distantPast

    func start() {
        guard !running, motion.isDeviceMotionAvailable else { return }
        running = true
        motion.deviceMotionUpdateInterval = 1.0 / 30.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let g = data?.gravity else { return }
            let p = PostureClassifier.classify(gravityX: g.x, y: g.y, z: g.z)
            if p != self.current { self.current = p }
            // 重力读数节流到约 10Hz 再发布，避免 30fps 全界面重绘
            let now = Date()
            if now.timeIntervalSince(self.lastGravityPublish) > 0.1 {
                self.lastGravityPublish = now
                self.gravity = (g.x, g.y, g.z)
            }
        }
    }

    func stop() {
        running = false
        motion.stopDeviceMotionUpdates()
    }

    /// 触发时采样：约 240ms 内取多次读数投票，抗手抖。
    /// 判不出（临界）时按大纲默认回退到平放→语音，避免误开摄像头。
    func sampleStablePosture(completion: @escaping (Posture) -> Void) {
        start()
        var votes: [Posture: Int] = [:]
        var ticks = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); completion(.faceUp); return }
            ticks += 1
            let g = self.gravity
            let p = PostureClassifier.classify(gravityX: g.x, y: g.y, z: g.z)
            if p != .unknown { votes[p, default: 0] += 1 }
            if ticks >= 6 {
                t.invalidate()
                if let best = votes.max(by: { $0.value < $1.value })?.key {
                    completion(best)
                } else {
                    completion(.faceUp) // 临界默认语音（大纲定版）
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
    }
}

// MARK: - 震动反馈（每个模式不同，不看屏幕也知道触发了哪个）

enum Haptics {
    static func play(for action: PostureAction, enabled: Bool) {
        guard enabled else { return }
        switch action {
        case .voiceCall:
            impact(.medium, count: 1)
        case .videoCall:
            impact(.medium, count: 2)
        case .textChat:
            impact(.light, count: 1)
        case .flashlight, .paymentAlipay, .paymentWeChat, .openApp, .runShortcut:
            impact(.rigid, count: 1)
        case .none, .unassigned:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, count: Int) {
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.prepare()
        for i in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.18) {
                gen.impactOccurred()
            }
        }
    }
}
