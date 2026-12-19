import SwiftUI

@main
struct IrisApp: App {
    @StateObject private var app = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .bottom) {
                TabView(selection: $app.selectedTab) {
                    Tab("对话", systemImage: "waveform.circle", value: 0) {
                        HomeView(posture: app.postureEngine, bindings: app.bindings, history: app.history)
                    }
                    Tab("姿势", systemImage: "gyroscope", value: 1) {
                        PostureView(posture: app.postureEngine, bindings: app.bindings)
                    }
                    Tab("设置", systemImage: "gearshape", value: 2) {
                        SettingsView(settings: app.settings, history: app.history)
                    }
                }
                .tabBarMinimizeBehavior(.never)

                if let toast = app.toast {
                    Text(toast)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.82), in: Capsule())
                        .padding(.bottom, 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: app.toast)
            .environmentObject(app)
            .fullScreenCover(item: $app.activeCall) { mode in
                CallView(mode: mode, settings: app.settings, history: app.history)
                    .environmentObject(app)
            }
            .sheet(isPresented: $app.showTextChat) {
                TextChatView(settings: app.settings, history: app.history)
                    .environmentObject(app)
            }
            .onAppear {
                app.postureEngine.start()
                app.checkPendingIntent()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    app.postureEngine.start()
                    app.checkPendingIntent()
                }
            }
        }
    }
}
