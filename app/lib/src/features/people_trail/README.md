# 人物脉络

在「人物与记忆」选择人物及生活或工作分区，点「人物脉络」。左侧从新到旧排列事件，窄屏改为上下排列。点节点可核对原文、时间和来源。只有明确关联的事件才有「查看原约定」或「查看变更」。相邻记录按该人物在当前分区的时间排列，不能当作同一次对话。

页面借用已打开的人物库，只读取所选事件的原文。不会为页面保存第二份原文，也不会发起模型请求。删除或移出分区后，再打开时不再引用对应事件。

验证使用内存数据库，运行 `flutter test test/features/people_trail_test.dart test/features/people_history_test.dart test/features/people_vault_test.dart`。
