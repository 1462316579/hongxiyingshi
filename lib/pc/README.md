# PC 端（Windows / macOS / Linux）

该目录用于 Flutter 桌面端代码。当前阶段仅保留占位入口，暂不开发业务功能。

## 当前状态

- 根入口 `lib/main.dart` 在 Windows/macOS/Linux 上会启动 `PcApp` 占位页。
- Android/iOS 移动端业务在 `lib/mobile/`。
- TV 端为原生工程，位于 `lib/tv/`，不参与 Flutter 编译。

## 后续规划

- 复用 `lib/mobile/core` 中与平台无关的 API/模型能力。
- 按桌面交互重做布局、导航和播放器控制。
