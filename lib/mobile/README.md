# 移动端（Android / iOS）

该目录存放移动端 Flutter 业务代码，对接 `maccms-go` APP 接口，采用液态玻璃（Liquid Glass）视觉风格。

## 目录结构

- `app.dart`：移动端 `MaterialApp` 与主题入口。
- `mobile_main.dart`：Android/iOS 启动入口，由根目录 `lib/main.dart` 调起。
- `core/`：配置、存储、Session、API 客户端、数据模型。
- `theme/`：液态玻璃主题与配色。
- `widgets/`：通用玻璃组件、状态视图、海报卡片。

## 运行

在 `flutter/` 目录执行：

```bash
flutter pub get
flutter run
```

指定后端接口：

```bash
flutter run --dart-define=API_BASE_URL=http://域名/api
```

## 说明

- 默认目标平台：Android / iOS。
- API 基于 `maccms-go` 的 `/api/v1/*`
- 视频播放使用 `video_player`；当播放源需要解析时调用 `/v1/parse`。