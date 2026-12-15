# 可重复运行的记忆助手评测集与评测工具

用合成输入比较端上决策、召回、跨应用提醒与授权隔离的效果，每轮保留分项结果和失败定位。

## 使用与约束

在 TimeTrace 根目录运行以下命令。需要 Git、Python 3.9+、Flutter、已缓存的离线依赖和包含对应工具的助手仓库。输入路径为助手仓库目录，示例假设它和 TimeTrace 同级。

```sh
bash eval/memory/run.sh ../amadeus-desktop --report ../baseline.json
bash eval/memory/run.sh ../amadeus-desktop --working-prompts --compare ../baseline.json --report ../candidate.json
(cd eval/memory && python3 -B -m unittest test_score)
```

首次生成的报告要放在两个仓库外。为避免覆盖，只能写到新文件。默认模式从两仓 HEAD 归档加载实现，读取评测目录当前的用例与脚本。工作区模式只把当前已有的提示词文件覆盖到临时归档，适合修改 SP 后复测。不会复制应用设置、数据库或个人文件。默认不请求模型。模拟 HTTP 服务器仅绑定临时回环端口。

离线与协议共 50 项。20 项召回、10 项离线提取、9 项主动选择、5 项收件箱和撤销、6 项模拟工具协议。用例检查必需与禁止出现的内容。返回值 0 表示本次全部通过，1 表示存在失败，2 表示运行环境、输入或报告有问题。报告记录每项结果、失败编号、提交和提示词及用例摘要值。相同用例及模式的旧报告可比较新增失败和修复。禁止把模拟结果当作真实模型效果。

**可选的本地模型评测**　只有自行准备并允许本地 Ollama 后才手动使用 `--local-model`。以 qwen3:0.6b 单独运行 10 项提取和 5 项工具选择。直接核对模型输出，不用离线结果补分。只发送合成问题和公开 SP。未调用模型或超时的结果无法通过。不会下载模型或访问外部模型。模型评测不验证端到端识别准确率、真实界面或通知到达率。

不读取真实用户库、聊天或屏幕，不连接外部模型或安装服务，不提交运行日志。

## 离线查看和联测

在浏览器中打开 [view.html](view.html)，选择 `--report` 生成的 JSON 文件。可按编号、分组和结果筛选。使用 `--compare` 时可筛选修复或新增失败。查看器仅在当前页面读取，不上传也不保存文件。

默认命令还会运行两项独立联测，分别覆盖人物查询和配对事项。两项都使用提交归档中的真实客户端以及合成资料，失败会终止运行，不并入 50 项得分。另可在应用目录执行 `flutter test --no-pub test/features/memory/decision_flow_test.dart`，验证搜索、修正、确认跟进和完成。参见[模块总览和成本估算](../../docs/memory/README.md)。

在应用目录执行 `flutter test --no-pub test/features/browsing/presentation/recap_button_test.dart` 可单独检查日记候选交互。该组使用模拟请求，覆盖展开候选后滚回顶部再次整理，结果与 50 项评测分开记录。

## 维护

以本机命令运行固定数据集和真实产品代码。分别报告离线结果、模拟模型协议和可选的本地模型效果。验证评分器能识别错误。

使用合成输入执行 `bash eval/memory/run.sh ../amadeus-desktop`。
