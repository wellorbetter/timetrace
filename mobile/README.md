# Android 手选截图和文字记忆

通过系统分享接收一段文字或一张图，在手机上识别中文并预览，按需导出单条给桌面。

## 数据和操作

独立 Android 应用接入 ACTION_SEND 和 ML Kit 中文文字识别。端上规则提示承诺与改期，手动确认后用系统文件选择器写出交接文件。

不持续截屏，不读相册或通知列表，无后台同步。只保存用户选择导出的文字。

## 分享流程

使用 JDK 17、Android SDK 35 和 Gradle 8.11.1 构建。安装后，从系统分享菜单选择 TimeTrace 手记。支持单张图片或纯文字，可在预览里纠正 [ML Kit 中文识别](https://developers.google.com/ml-kit/vision/text-recognition/v2/android) 结果，删去无关部分。首次构建会下载包含模型的依赖，应用移除了网络权限。手机只做规则提示，编辑后需主动导出一份明文文件。请选设备上的文件夹，转移后自行决定是否删除。

在电脑的记忆历史中选择“人物与记忆 → 导入手机记录”，核对人物、摘要和旧约定。若交接内容是改期，确认时选中原约定。人物簿和查询工具可通过新记录的 replaces 字段核对旧事件编号。两端共用虚构的 src/test/resources/fixture.json 验证字段格式。在 app 下运行 `flutter test --no-pub test/features/mobile_share_test.dart`。

## 测试

在仓库根目录运行 `gradle -p mobile testDebugUnitTest assembleDebug`。仅用合成样本，实际设备和外部运行时另验。
