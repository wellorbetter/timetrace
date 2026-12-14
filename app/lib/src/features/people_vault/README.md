# 人物记忆与原文索引

在独立本机库保存人物、关系、原文和经过确认的事件。

## 数据和操作

使用 SQLite 和 FTS5 trigram 按人物 ID、时间和文字检索，短词走子串匹配。改期以新事件替代旧事件，原记录保留历史标记。

不扫描现有数据库，不导入通讯录，不隐式授权助手。

## 测试

在 Flutter 项目目录运行 `flutter test --no-pub test/features/people_vault_test.dart`。仅用合成样本，实际设备和外部运行时另验。
