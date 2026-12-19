# TT-38 · 承诺核对、暂存与端上记忆提取

[需求规格](SPEC.md)

## 实施顺序

1. 先将提取与更正 SP 拆为资源。
2. 端上去重和限额，显式启用后让本地模型解释含义，离线时保守建议。
3. SQLite 保存手选暂存和已确认元数据，批量导入只产生待核对建议。
4. 用核对页完成确认、纠正和取消。

## 验证

- A1　一次分享重启可恢复，确认、撤销、丢弃后不重复出现。
- A2　模拟模型、禁用、超额、错误与否定句均保留人工核对能力。
- A3　改期、责任方、截止时间和撤销影响当前待办，保留原始依据。

使用虚构输入运行 `flutter test --no-pub test/features/memory_inbox_test.dart test/features/local_jev_test.dart test/features/people_history_test.dart`。系统设备和实际模型另验。
