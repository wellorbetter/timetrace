# 低成本的端上事件判断

对新增文字给出忽略、收录、更新或提醒建议，保留人工确认。

## 数据和操作

先做空白归一和连续去重。默认离线使用保守规则。显式启用模型后优先加载 `assets/prompts/memory-extract.md` 和 `memory-reflect.md`，预算用尽或推理失败再使用离线建议。启用本地模型后只向本机 Ollama 请求结构化候选，限制输入和每次会话调用次数。

不自动下载模型、不调用云端、不把模型建议当成事实或直接发通知。

## 测试

在 Flutter 项目目录运行 `flutter test --no-pub test/features/local_jev_test.dart`。仅用合成样本，实际设备和外部运行时另验。
