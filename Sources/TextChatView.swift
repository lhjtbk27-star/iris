import SwiftUI

/// 文字对话：火山方舟豆包大模型（OpenAI 兼容接口）。
/// 没填文字 Key / 接入点 ID 时如实提示，不假装回复。
struct TextChatView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var settings: SettingsStore
    @ObservedObject var history: HistoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var sending = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                IrisBackground()
                VStack(spacing: 0) {
                    messageList
                    if let errorText {
                        Text(errorText)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                    }
                    inputBar
                }
            }
            .navigationTitle("文字对话")
            .navigationBarTitleDisplayMode(.inline)
            .hardEdgeNavBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            app.activeCall = .voice
                        }
                    } label: {
                        Label("转语音", systemImage: "phone.fill")
                    }
                }
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if history.messages.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "text.bubble")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text("还没有对话。打字和 Iris 聊，或者平放手机长按动作按钮直接说话。")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 60)
                        .padding(.horizontal, 32)
                    }
                    ForEach(history.messages) { message in
                        bubble(message).id(message.id)
                    }
                    if sending {
                        HStack {
                            ProgressView()
                            Text("Iris 在想…").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                }
                .padding(16)
            }
            .onChange(of: history.messages.count) { _, _ in
                if let last = history.messages.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }

    private func bubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.role == "user" { Spacer(minLength: 48) }
            VStack(alignment: message.role == "user" ? .trailing : .leading, spacing: 4) {
                Text(message.text)
                    .font(.body)
                    .foregroundStyle(message.role == "user" ? .white : .primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(message.role == "user"
                                ? Color.accentColor
                                : Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 18))
                if message.source != "text" {
                    Text(message.source == "video" ? "来自视频通话" : "来自语音通话")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            if message.role != "user" { Spacer(minLength: 48) }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("和 Iris 说点什么…", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20))
            Button {
                send()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title)
            }
            .disabled(sending || input.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(12)
        .background(.bar)
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let key = KeychainStore.read(.textAPIKey)
        let modelID = settings.textModelID.trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, !modelID.isEmpty else {
            errorText = "文字对话核心接入中：先去设置填文字模型 Key 和火山方舟接入点 ID。"
            return
        }
        errorText = nil
        input = ""
        history.append(role: "user", text: text, source: "text")
        sending = true

        let recent = history.messages.suffix(20).map {
            ["role": $0.role, "content": $0.text]
        }
        var messages: [[String: String]] = [["role": "system", "content": settings.persona]]
        messages.append(contentsOf: recent)

        guard let url = URL(string: "https://ark.cn-beijing.volces.com/api/v3/chat/completions")
        else { sending = false; return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "model": modelID,
            "messages": messages,
        ])
        request.timeoutInterval = 60

        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                sending = false
                if let error {
                    errorText = "发送失败：\(error.localizedDescription)"
                    return
                }
                guard let data,
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else {
                    errorText = "文字模型返回了看不懂的内容，联调时检查接入点。"
                    return
                }
                if let choices = obj["choices"] as? [[String: Any]],
                   let message = choices.first?["message"] as? [String: Any],
                   let content = message["content"] as? String {
                    history.append(role: "assistant", text: content, source: "text")
                } else if let err = obj["error"] as? [String: Any] {
                    errorText = "文字模型错误：\(err["message"] as? String ?? "未知")"
                } else {
                    errorText = "文字模型没有返回内容。"
                }
            }
        }.resume()
    }
}
