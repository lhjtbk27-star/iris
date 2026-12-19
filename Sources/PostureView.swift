import SwiftUI

struct PostureView: View {
    @ObservedObject var posture: PostureEngine
    @ObservedObject var bindings: BindingStore
    @State private var editingPosture: Posture?

    var body: some View {
        NavigationStack {
            ZStack {
                IrisBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        testCard
                        slotsCard
                        hapticsCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("姿势")
            .hardEdgeNavBar()
            .sheet(item: $editingPosture) { posture in
                ActionPickerView(posture: posture, bindings: bindings)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
        .onAppear { posture.start() }
    }

    /// 姿势测试：实时高亮当前识别结果
    private var testCard: some View {
        let current = posture.current
        let g = posture.gravity
        return VStack(alignment: .leading, spacing: 10) {
            Label("姿势测试", systemImage: "gyroscope")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("拿着手机摆姿势，这里实时显示识别结果：\(current.title)")
                .font(.callout)
            Text(String(format: "重力向量 x %.2f · y %.2f · z %.2f", g.x, g.y, g.z))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()),
                                GridItem(.flexible())], spacing: 8) {
                ForEach(Posture.slots) { posture in
                    Text(posture.title)
                        .font(.callout.weight(posture == current ? .bold : .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(posture == current
                                    ? Color.accentColor.opacity(0.18)
                                    : Color.primary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(posture == current ? Color.accentColor : .primary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .irisCard()
    }

    private var slotsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(Posture.slots.enumerated()), id: \.element.id) { index, posture in
                if index > 0 { Divider().padding(.leading, 64) }
                Button {
                    editingPosture = posture
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: posture.symbol)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.indigo.gradient,
                                        in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(posture.title)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(posture.hint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(bindings.action(for: posture).title)
                            .font(.callout)
                            .foregroundStyle(bindings.action(for: posture) == .unassigned
                                             ? .secondary : .primary)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                    .background(self.posture.current == posture
                                ? Color.accentColor.opacity(0.08) : .clear)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
        .irisCard()
    }

    private var hapticsCard: some View {
        Toggle(isOn: $bindings.hapticsEnabled) {
            VStack(alignment: .leading, spacing: 2) {
                Text("震动反馈").font(.body.weight(.medium))
                Text("语音震一下、视频震两下，不看屏幕也知道触发了哪个")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .irisCard()
    }
}

/// 每个姿势绑什么动作，完全由用户自己选（大纲定版，不写死）。
struct ActionPickerView: View {
    @Environment(\.dismiss) private var dismiss
    let posture: Posture
    @ObservedObject var bindings: BindingStore
    @State private var parameter: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(PostureAction.allCases.filter { $0 != .unassigned }) { action in
                        Button {
                            bindings.bindings[posture] = action
                            if !action.needsParameter {
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: action.symbol)
                                    .frame(width: 28)
                                Text(action.title)
                                    .foregroundStyle(.primary)
                                if action == .paymentWeChat {
                                    Text("核心接入中")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                }
                                Spacer()
                                if bindings.action(for: posture) == action {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                } header: {
                    Text("\(posture.title)时按动作按钮，做什么？")
                } footer: {
                    Text("只有平放→语音、立直→视频是推荐默认，其余姿势完全由你自己安排。")
                }

                if bindings.action(for: posture).needsParameter {
                    Section("参数") {
                        TextField(bindings.action(for: posture).parameterPrompt,
                                  text: $parameter)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("保存参数") {
                            bindings.parameters[posture] = parameter
                            dismiss()
                        }
                    }
                }

                Section {
                    Button("恢复为未设置", role: .destructive) {
                        bindings.bindings[posture] = .unassigned
                        dismiss()
                    }
                }
            }
            .navigationTitle(posture.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear {
                parameter = bindings.parameters[posture] ?? ""
            }
        }
    }
}
