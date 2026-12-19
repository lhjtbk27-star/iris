import SwiftUI

struct HomeView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var posture: PostureEngine
    @ObservedObject var bindings: BindingStore
    @ObservedObject var history: HistoryStore

    var body: some View {
        NavigationStack {
            ZStack {
                IrisBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        postureCard
                        entriesCard
                        if let last = history.messages.last {
                            continueCard(last)
                        } else {
                            guideCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("Iris")
            .hardEdgeNavBar()
        }
        .onAppear { posture.start() }
    }

    private var postureCard: some View {
        let current = posture.current
        let action = current == .unknown ? PostureAction.voiceCall
                                         : bindings.action(for: current)
        return VStack(alignment: .leading, spacing: 10) {
            Label("当前姿势", systemImage: "gyroscope")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(current.title)
                    .font(.largeTitle.weight(.bold))
                Text(current.hint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(current == .unknown
                 ? "临界姿势：此刻按动作按钮默认进语音通话"
                 : "此刻按动作按钮 → \(action.title)")
                .font(.callout.weight(.medium))
            Button {
                app.runPostureTrigger()
            } label: {
                Label("模拟按一次动作按钮", systemImage: "button.programmable")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }

    private var entriesCard: some View {
        VStack(spacing: 0) {
            entryRow(symbol: "text.bubble.fill", tint: .blue,
                     title: "文字对话", subtitle: "打字和 Iris 聊") {
                app.showTextChat = true
            }
            Divider().padding(.leading, 64)
            entryRow(symbol: "phone.fill", tint: .green,
                     title: "语音通话", subtitle: "平放姿势的默认动作") {
                app.activeCall = .voice
            }
            Divider().padding(.leading, 64)
            entryRow(symbol: "video.fill", tint: .purple,
                     title: "视频通话", subtitle: "立直姿势的默认动作，看东西") {
                app.activeCall = .video
            }
        }
        .padding(.vertical, 6)
        .irisCard()
    }

    private func entryRow(symbol: String, tint: Color, title: String,
                          subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func continueCard(_ last: ChatMessage) -> some View {
        Button {
            app.showTextChat = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Label("继续上次对话", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(last.text)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .irisCard()
        }
        .buttonStyle(.plain)
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("把 Iris 绑到动作按钮", systemImage: "button.programmable")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("设置 → 动作按钮 → 快捷指令 → 选择「开始对话」。之后长按动作按钮，平放进语音、立直进视频。")
                .font(.callout)
            Button("看详细步骤") { app.selectedTab = 2 }
                .font(.callout.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }
}
