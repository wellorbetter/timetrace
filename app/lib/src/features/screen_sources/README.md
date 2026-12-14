# 限定应用的屏幕记忆来源

在开启的会话内从本机 Screenpipe 读取指定应用的 OCR，支持手选手机交接文件。

## 数据和操作

按开始时间与应用过滤，通过本机搜索接口分页读取 OCR，保留帧号、时间和文字。校验手选的单项 JSON。

不启动系统录屏或读取音频、图像、历史截图和任意文件。停止订阅不影响独立运行的采集软件。

## 连接

先根据 [Screenpipe 接口说明](https://docs.screenpi.pe/cli-reference) 自行配置本机 OCR 与保留策略。只调用回环地址 3030 的 /search，按应用全名精确复核。可选授权值通过进程环境 SCREENPIPE_API_KEY 提供。扫描以订阅时间为起点，回看最近两分钟以接收延迟完成的 OCR。超出该窗口的迟到帧可能遗漏。停止或退出后，另行管理 Screenpipe 的录制及原始文件。

手机交接使用 UTF-8 JSON 对象，包含 version 1、id、毫秒时间 at 及 text，最多 32000 个 UTF-16 代码单元。时间表示分享时间。

## 测试

在 Flutter 项目目录运行 `flutter test --no-pub test/features/screen_sources_test.dart`。仅用合成样本，实际设备和外部运行时另验。
