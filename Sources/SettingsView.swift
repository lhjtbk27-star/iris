import SwiftUI
import AVFoundation
import UIKit

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var settings: SettingsStore
    @ObservedObject var history: HistoryStore
    @State private var realtimeKeyInput = ""
    @State private var textKeyInput = ""
    @State private var micStatus = "未知"
    @State private var cameraStatus = "未知"

    var body: some View {
        NavigationStack {
            ZStack {
                IrisBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        apiCard
                        personaCard
                        preferencesCard
                        guideCard
                        permissionCard
                        aboutCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("设置")
            .hardEdgeNavBar()
            .onAppear { refreshPermissions() }
        }
    }

    private var apiCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("豆包 API Key", systemImage: "key.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            keyRow(title: "实时语音 / 视频 Key",
                   saved: KeychainStore.hasValue(.realtimeAPIKey),
                   input: $realtimeKeyInput) {
                KeychainStore.save(realtimeKeyInput.trimmingCharacters(in: .whitespaces),
                                   for: .realtimeAPIKey)
                realtimeKeyInput = ""
                app.showToast("实时 Key 已存入钥匙串")
            }
            Text("在火山引擎控制台开通豆包实时语音服务后，在 API Key 管理里创建。没填时通话是演示模式。")
                .font(.caption).foregroundStyle(.secondary)

            Divider()

            keyRow(title: "文字模型 Key",
                   saved: KeychainStore.hasValue(.textAPIKey),
                   input: $textKeyInput) {
                KeychainStore.save(textKeyInput.trimmingCharacters(in: .whitespaces),
                                   for: .textAPIKey)
                textKeyInput = ""
                app.showToast("文字 Key 已存入钥匙串")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("文字模型接入点 ID").font(.callout.weight(.medium))
                TextField("火山方舟推理接入点 ID（ep-…）", text: $settings.textModelID)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
            Text("Key 只存在本机钥匙串，不显示明文，不要发到聊天里。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }

    private func keyRow(title: String, saved: Bool,
                        input: Binding<String>, save: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.callout.weight(.medium))
                Spacer()
                Text(saved ? "已保存" : "未填写")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(saved ? .green : .orange)
            }
            HStack(spacing: 10) {
                SecureField(saved ? "输入新 Key 可覆盖" : "粘贴 Key", text: input)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("保存", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(input.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var personaCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("角色人设", systemImage: "person.text.rectangle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            TextEditor(text: $settings.persona)
                .frame(minHeight: 84)
                .padding(8)
                .background(Color.primary.opacity(0.05),
                            in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 6) {
                Text("音色名（核心接入中）").font(.callout.weight(.medium))
                TextField("留空用豆包默认音色", text: $settings.voiceName)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                Text("音色字段先留着，联调确认服务端音色名后再真正发送，避免填错导致通话失败。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }

    private var preferencesCard: some View {
        VStack(spacing: 14) {
            Toggle(isOn: $settings.historyShared) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("对话历史互通").font(.body.weight(.medium))
                    Text("语音字幕和文字消息进同一条时间线")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider()
            Toggle(isOn: $settings.captionsDefaultOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("通话字幕默认开").font(.body.weight(.medium))
                    Text("通话页里随时可以再开关")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(18)
        .irisCard()
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("动作按钮设置引导", systemImage: "button.programmable")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            guideStep(1, "打开系统「设置 → 动作按钮」")
            guideStep(2, "滑到「快捷指令」，点「选取快捷指令」")
            guideStep(3, "选择 Iris 的「开始对话」")
            guideStep(4, "长按动作按钮测试：平放进语音，立直进视频")
            Text("锁屏时先看一眼手机让 Face ID 解锁，再长按动作按钮，就能直达通话。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }

    private func guideStep(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.accentColor, in: Circle())
            Text(text).font(.callout)
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("权限状态", systemImage: "lock.shield")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            permissionRow(title: "麦克风", status: micStatus)
            if micStatus == "未询问" {
                Button("请求麦克风权限") {
                    AVAudioApplication.requestRecordPermission { _ in
                        DispatchQueue.main.async { refreshPermissions() }
                    }
                }
                .font(.callout.weight(.semibold))
            }
            permissionRow(title: "摄像头", status: cameraStatus)
            if cameraStatus == "未询问" {
                Button("请求摄像头权限") {
                    AVCaptureDevice.requestAccess(for: .video) { _ in
                        DispatchQueue.main.async { refreshPermissions() }
                    }
                }
                .font(.callout.weight(.semibold))
            }
            Button("去系统设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.callout.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }

    private func permissionRow(title: String, status: String) -> some View {
        HStack {
            Text(title).font(.callout)
            Spacer()
            Text(status)
                .font(.callout.weight(.medium))
                .foregroundStyle(status == "已允许" ? .green : .orange)
        }
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("关于", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Iris 0.1.0 · 第一条竖链")
                .font(.callout.weight(.medium))
            Text("姿势即意图：平放说话，立直看东西。累计通话 \(settings.totalCallSeconds / 60) 分钟。")
                .font(.caption).foregroundStyle(.secondary)
            if !history.messages.isEmpty {
                Button("清空对话历史", role: .destructive) {
                    history.clear()
                    app.showToast("对话历史已清空")
                }
                .font(.callout)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }

    private func refreshPermissions() {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: micStatus = "已允许"
        case .denied: micStatus = "已拒绝"
        case .undetermined: micStatus = "未询问"
        @unknown default: micStatus = "未知"
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: cameraStatus = "已允许"
        case .denied, .restricted: cameraStatus = "已拒绝"
        case .notDetermined: cameraStatus = "未询问"
        @unknown default: cameraStatus = "未知"
        }
    }
}
