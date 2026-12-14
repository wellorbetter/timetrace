# TT-34 · Android 手选截图和文字记忆

对应[需求规格](SPEC.md)。

## 实施

独立 Android 应用接入 ACTION_SEND 和 ML Kit 中文文字识别。端上规则提示承诺与改期，手动确认后用系统文件选择器写出交接文件。

## 验证

- A1　文字和图片分享走不同入口，不采集其他内容。
- A2　只对预览后的选区文字做规则建议，可取消导出。
- A3　单条交接文件由桌面解析，错误或非预期格式不写入。

在仓库根目录运行 `gradle -p mobile testDebugUnitTest assembleDebug`。仅用合成样本，实际设备和外部运行时另验。
