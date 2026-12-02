# TV 端（原生 Android / Android TV）

该目录为原生 Android TV 项目，面向电视/盒子遥控器交互。UI 布局参考 `SMTVCESHI` 的 TV 结构（顶部栏、推荐大卡+网格、分类/设置页、详情/播放流程），视觉风格采用与 Flutter 移动端一致的**液态玻璃**材质（渐变背景、半透明玻璃卡片、焦点高亮描边）。

## 技术栈

- Kotlin + AndroidX AppCompat / RecyclerView / Fragment
- OkHttp + Gson 对接 `maccms-go` APP API（`/api/v1/*`）
- Glide 图片加载（外链图片通过 `/v1/image?url=` 代理）
- 系统 `VideoView` / `MediaPlayer` 播放（HLS/MP4），播放前按需调用 `/v1/parse`；画面比例由自定义 `CompatibleVideoView` 的 `onMeasure` 处理

## 目录

- `app/src/main/java/hongxi/flutter/tv/api/`：API 客户端与业务接口
- `app/src/main/java/hongxi/flutter/tv/data/`：数据模型
- `app/src/main/java/hongxi/flutter/tv/ui/`：Main/Detail/Player/Search/Settings Activity
- `app/src/main/res/layout/`：TV 布局（参考 SMTVCESHI 结构重建）
- `app/src/main/res/drawable/`：液态玻璃背景、卡片、焦点选择器

## 默认接口

默认 API：`http://154.37.212.194:2005/api`（可在设置页修改，存储于 SharedPreferences）。

## 播放器（TV 遥控器适配）

- 根菜单与 SMTVCESHI 对齐：**选集列表、清晰度、倍速播放、视频解码、画面比例、偏好设置、跳过片头、跳过片尾、播放内核**。
- 播放/暂停：确认键；菜单键呼出播放器菜单，菜单打开时再按菜单键或返回键关闭。
- 控制栏显示时，按上下方向键也可呼出播放器菜单，兼容没有菜单键的遥控器。
- 快进/快退：左右方向键，每次 10 秒。
- 上一集/下一集：控制栏隐藏时按上下方向键（偏好设置为「上下键切换选集」时）；播放结束自动下一集。
- 选集列表：对应详情接口 `play_list[].episodes`。
- 清晰度：对应详情接口 `play_list` 中的各条播放线路（`show`/`player`/`source` 作为名称），切换后保持当前播放进度。
- 倍速播放：0.5x ~ 2.0x（Android 6.0+ 生效）。
- 视频解码：软解码 / 硬解码；当前系统 `VideoView` 固定硬解，选择会记忆并提示。
- 画面比例：原始比例 / 4:3 缩放 / 16:9 缩放 / 全屏拉伸 / 等比缩放 / 全屏裁剪。
- 偏好设置：上下键切换选集 / 上下键调节音量（控制栏隐藏时生效）。
- 跳过片头/片尾：默认 90 / 60 秒，可在 0~300 秒间选择，保存到 SharedPreferences 后自动 seek/切集。
- 播放内核：自动 / 系统 / IJK / EXO / 阿里；当前仅内置系统播放器，选择会记忆并回退到系统内核。
- 菜单选择后自动关闭；子菜单按返回键回到根菜单，根菜单按返回键关闭。
- 播放器不包含评论和弹幕功能。
- 播放历史自动上报 `/v1/user/history`。

## 构建

在 `flutter/lib/tv` 目录：

```bash
JAVA_HOME=/usr/lib/jvm/jdk-17.0.21.1-oracle-x64 \
ANDROID_HOME=$HOME/.local/share/android-sdk \
./gradlew :app:assembleDebug
```

生成 `app/build/outputs/apk/debug/app-debug.apk`。本机已用 Android SDK 34 + Gradle 8.7 + JDK 17 验证构建通过。
