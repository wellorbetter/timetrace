# TT-33 · 可追溯的人物记忆查询 Skill

对应[需求规格](SPEC.md)。

## 实施

提供可独立使用的 Skill 和只读 SQLite 查询脚本。使用稳定 ID 逐步澄清人名，区分当前与历史，返回有限条数。

## 验证

- A1　同名返回备选，短词、长词和时间过滤均可检索。
- A2　查询区分已替代和已完成事件，原文需单独请求。
- A3　撤权即停，查询不能修改数据，压缩上下文后可重新定位。

在 Flutter 项目目录运行 `flutter test --no-pub test/features/recall_skill_test.dart`。仅用合成样本，实际设备和外部运行时另验。
