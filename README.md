# Iris

姿势即意图的 AI 语音/视频助手（自用）。平放手机长按动作按钮进语音通话，
立直进视频通话看东西；其余姿势（左侧放、右侧放、垂下、屏幕朝下）
完全由你自己安排绑什么动作。

核心模型与大纲见 `../核心模型与大纲-v1.md`（已定版）。

## 当前状态：第一条竖链（0.1.0）

- ✅ 动作按钮意图「开始对话」→ 姿势采样判断（六姿势，稳定投票，临界默认语音）
- ✅ 三页：对话 / 姿势 / 设置；玻璃只在系统导航层，顶栏硬边
- ✅ 通话页：状态、字幕、静音、语音↔视频、前后摄（真实摄像头预览）、挂断、计时、失败重试
- ✅ 姿势配置：六槽位选动作并持久化，实时姿势测试读数，不同震动
- ✅ 没填 API Key 时是**明确标注的演示模式**，姿势→通话整条链可真机测
- ✅ 豆包实时客户端已按火山引擎文档实现（Seeduplex 语音 / SeedRealtime 1.0 视频帧），
  **但还没用真实 Key 联调过**，第一次填 Key 后以服务端返回为准修正
- ⚠️ 微信付款码、音色名：核心接入中（界面已如实标注）
- ⚠️ 图标是临时占位（光圈版），选定最终版后 `python3 scripts/replace_icon.py <图片>` 一键换

## 你要做的事（按顺序）

### 1. 建仓库并推代码
1. GitHub 新建仓库 `lhjtbk27-star/iris`（和 glasslight 一样）
2. 把本目录全部文件推上去（`Sources/`、`Resources/`、`project.yml`、
   `Iris.entitlements`、`README.md`、`scripts/`）
3. **workflow 要你自己粘贴**（集成权限推不了 `.github/workflows/*.yml`）：
   在仓库里新建文件 `.github/workflows/build-ipa.yml`，
   内容复制根目录的 `WORKFLOW-粘贴到GitHub.yml` 全文，提交

### 2. 出包安装
4. 仓库 Actions 页手动运行 `Build Iris IPA`（或推 main 自动跑）
5. 下载 artifact `Iris-unsigned-ipa`，企业签后装到 iPhone 17（和大玻璃同一套）
6. 构建日志里有一步校验图标是否真在包里，失败会直接红，不要装红的包

### 3. 绑动作按钮
7. 系统设置 → 动作按钮 → 快捷指令 → 选取「开始对话」
8. 测试：平放长按 → 应震一下进语音通话（演示模式会说话并标注）；
   立直长按 → 震两下进视频通话，能看到摄像头画面

### 4. 接豆包（之后）
9. 火山引擎注册/实名，开通豆包实时语音服务，在 API Key 管理创建 Key
10. Key 只填进 Iris 设置页（存钥匙串），不要发聊天里
11. 填好后通话自动从演示模式切到豆包；如报错，把通话页的错误原文截图回来修

## 结构

- `Sources/IrisApp.swift` — 入口，三标签 + 通话/文字呈现 + toast
- `Sources/AppState.swift` — 路由与动作执行（姿势触发、外部动作）
- `Sources/StartConversationIntent.swift` — 「开始对话」App Intent
- `Sources/PostureEngine.swift` — CoreMotion 六姿势分类、稳定采样、震动
- `Sources/Models.swift` — 姿势/动作模型、绑定与历史存储
- `Sources/Provider.swift` — 实时 Provider 协议 + 演示模式
- `Sources/DoubaoRealtimeClient.swift` — 豆包 WebSocket 客户端（未联调）
- `Sources/AudioEngine.swift` — 麦克风 16k 上行 / 24k 下行播放，系统 AEC
- `Sources/CameraManager.swift` — 摄像头预览 + ≤2 FPS JPEG 帧
- `Sources/CallView.swift` — 通话页与状态机
- `Sources/HomeView.swift` / `PostureView.swift` / `SettingsView.swift` / `TextChatView.swift`
- `Sources/KeychainStore.swift` — Key 只存钥匙串
- `project.yml` — XcodeGen 工程（iOS 26，未签名构建）

## 构建说明

本机 Linux 无 Xcode；构建走 GitHub Actions macOS runner 产出未签名 IPA，
与大玻璃同一条流水线。本地可跑 `sh scripts/verify.sh` 做结构校验。
