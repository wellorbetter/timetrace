# TT-39 · 按零散线索找回记录与每日准备事项

[需求规格](SPEC.md)

## 实施顺序

1. 按范围查询当前记录、承诺与更正历史。
2. 默认生活，手动选工作后再查询工作资料。
3. 每日回顾内展示要准备的事和待确认入口。
4. 同步更新使用说明和目标。

## 验证

- A1　忘记人名时仍能按关键词查到已导入和更正后的记录，能展开原文。
- A2　工作资料按主动或手动范围隔离，待办按约定时间排序。
- A3　查询 Skill 支持跨人检索，撤权、删除和模糊条件不会返回越权记录。

使用虚构输入运行 `flutter test --no-pub test/features/memory_finder_test.dart test/features/recall_skill_test.dart test/features/daily_review_test.dart`。系统设备和实际模型另验。
