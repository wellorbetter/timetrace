# TT-36 · 拆分记忆导入的解析、存储与交互

对应[需求规格](SPEC.md)。

## 实施

把文件解码和按来源解析放在纯数据模块，批次管理独立于页面，页面只选取文件、预览和确认。

## 验证

- A1　各种模拟格式可独立解析。
- A2　原入口及取消和批量撤销仍可用。
- A3　撤销后授权助手不再查到原批次。

以虚构数据执行 `flutter test --no-pub test/features/memory_import_test.dart test/features/recall_skill_test.dart`。实机和持续集成单独验收。
