# 翻译功能展示图

README 与官网使用真实 SwiftUI 页面渲染的浅色 / 深色双窗口截图，沿用已有展示图的浅灰背景、圆角和阴影。没有重画应用界面，也没有使用真实剪贴板记录。

## 重新生成

在项目根目录运行（需要 Xcode 与 macOS 15+）：

```sh
CLIPLET_DOCUMENTATION_OUTPUT_DIR="$PWD/docs/images" \
TEST_RUNNER_CLIPLET_DOCUMENTATION_OUTPUT_DIR="$PWD/docs/images" \
xcodebuild test \
  -project Cliplet.xcodeproj \
  -scheme Cliplet \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/TestDerivedData \
  -only-testing:ClipletTests/TranslationDocumentationTests
```

Intel Mac 请将 `arch=arm64` 改为 `arch=x86_64`。未设置输出目录时，截图只保存在测试结果附件中，不会覆盖仓库图片。

## 文件与内容

| 文件（均位于 `docs/images/`） | 内容 | 像素尺寸 |
| --- | --- | --- |
| `nimclip-translation-themes.png` | 中文翻译窗口，浅色 / 深色 | 2240 × 1240 |
| `nimclip-translation-themes-en.png` | 英文翻译窗口，浅色 / 深色 | 2912 × 1240 |
| `nimclip-translation-settings-themes.png` | 中文翻译设置，上半页 / 下半页 | 3280 × 1400 |
| `nimclip-translation-settings-themes-en.png` | 英文翻译设置，上半页 / 下半页 | 3280 × 1400 |

翻译结果使用固定的演示原文和译文，不启动翻译请求或语言包下载；图片说明也标明了示例内容。英文翻译窗使用应用支持的较宽尺寸，以容纳较长的按钮和语言名称。设置截图保留实际窗口大小，左侧展示快捷键，右侧滚动至语言偏好和引擎权限区域；权限状态取自截图测试进程，可能因运行环境而不同。

设置测试使用内存数据库、专用剪贴板和暂停的快捷键注册器，不修改用户保存的设置。快捷键显示有断言保护，防止测试占位键混入正式展示图。

更新截图后请人工检查四张图片，并核对 `README.md`、`README_EN.md`、`docs/index.md` 的引用与图片尺寸。官网当前使用中文图并配中英文说明。
