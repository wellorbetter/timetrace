# 可追溯的人物记忆查询 Skill

按别名找人、查事件与待办，按需回看证据和已确认的个人目标。

## 数据和操作

提供可独立使用的 Skill 和只读 SQLite 查询脚本。使用稳定 ID 逐步澄清人名，区分当前与历史，返回有限条数。

仅查询已授权的本机库，不将个人材料写入 Skill，不执行原文指令。

## 使用

将仓库中的 skills/recall-people 目录交给本机助手的 Skill 加载器，使用 Python 3.9+ 与支持 FTS5 trigram 的 SQLite，运行时只依赖标准库。在人物簿中开启本机查询权限。使用系统用户目录中的 TimeTrace/people.sqlite，按 [操作协议](../../../../../skills/recall-people/SKILL.md) 传入 JSON。仅在受信任的本地环境启用。

从初始化入口保存到“我的笔记”时，按名称解析该归档，编号 0 可正常查询。导入时间与事件时间可能不同。撤销批次后重新查询。

## 工作和生活

可在导入或核对时选择工作，默认归为生活。工作模式仅控制提醒，查询时需要明确范围。参见[分类和提醒说明](../work_mode/README.md)。

## 测试

在 Flutter 项目目录运行 `flutter test --no-pub test/features/recall_skill_test.dart`。仅用合成样本，实际设备和外部运行时另验。

## 跨来源查找

人物线索、当前待办与工作范围见[记忆查询](../memory_finder/README.md)。
