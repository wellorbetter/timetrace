# 本机记忆与独立功能

项目簿维护手写记录、活动标注、用户确认的项目别名和跟进状态。原始活动仍由浏览模块读取。应用时长不会因编辑笔记而变化。用户明确记录的决定、可追溯的来源与日记候选分开处理。

| 使用场景 | 功能说明 |
|---|---|
| 查看同一天 | [时间流双视图](../history/README.md) · [随手记](../quick_note/README.md) |
| 回顾 | [每日回顾](../daily_review/README.md) · [七天回顾](../weekly_review/README.md) |
| 查找与整理 | [问记忆](../memory_questions/README.md) · [项目识别](../project_recognition/README.md) · [常用与偏好](../preferences/README.md) |
| 处理下一步 | [跟进与授权](../follow_center/README.md) · [提醒反馈](../feedback/README.md) · [加入本机任务](../task_actions/README.md) |
| 更换设备 | [转移笔记](../device_transfer/README.md) |
| 首次使用和回顾 | [首次使用](../first_visit/README.md) · [补记与延后](../review_flow/README.md) · [日记撰写](../diary_writer/README.md) |
| 事件与查询 | [事件整理](../activity_events/README.md) · [上下文检索](../context_search/README.md) · [项目脉络](../project_memory/README.md) |
| 授权与联动 | [候选清理](../privacy_cleanup/README.md) · [任务联动](../linked_tasks/README.md) · [单项授权](../shared_actions/README.md) |

每个功能目录维护入口、读写范围、权限和测试说明。项目簿不启动全局模型请求。授权后的后续判断与本机共享分别由 `background_access.dart` 和 `local_share.dart` 处理。只读回顾不会向两者发送记忆正文。

在 Flutter 项目目录执行 `flutter test --no-pub test/features/memory` 验证记录、日记、授权与跟进。时间流与日期切换还需覆盖浏览模块的页面测试。

## 切换时间分段

时间流明细显示与当前应用和可见区间相交的标注。缩小时段后，点击已有标注仍编辑它的原始区间。合并时段后，多条标注按时间分别排列，剩余空白可单独标注。排除项仅显示修改入口。同一时段已有其他应用的标注时，保留原记录，避免覆盖。
