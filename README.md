<p align="center">
  <img src="Assets/IconPreview.png" width="112" height="112" alt="LyricsBar 应用图标">
</p>
<h1 align="center">LyricsBar</h1>
<p align="center"><strong>把正在唱的那一句，放进 Mac 菜单栏。</strong></p>
<p align="center">
  <a href="https://github.com/zgdllt/LyricsBar/releases/latest/download/LyricsBar-macOS-universal.zip"><strong>下载 macOS 版</strong></a> ·
  <a href="https://github.com/zgdllt/LyricsBar/releases/latest">版本说明</a> ·
  <a href="https://github.com/zgdllt/LyricsBar/issues">反馈问题</a>
</p>
<p align="center">
  <a href="https://raw.githubusercontent.com/zgdllt/LyricsBar/main/Assets/LyricsBar-preview.mp4"><img src="Assets/LyricsBar-preview.gif" width="546" alt="菜单栏实录：左侧音符保持不动，上一句向上淡出，下一句从下方滑入并逐渐清晰"></a>
  <br>
  <sub>菜单栏实录 · 无声示例 · <a href="https://raw.githubusercontent.com/zgdllt/LyricsBar/main/Assets/LyricsBar-preview.mp4">查看 60 fps 原片（MP4）</a></sub>
</p>

LyricsBar 住在屏幕顶部，和 Wi-Fi、电池图标在同一排。写代码、看文档时，抬眼就能看到当前这句歌词。不弹歌词窗口，不占 Dock，也不用把播放器切到前台。

换行时，旧句向上淡出，新句从下方滑入。往回拖进度，歌词也会反向切换。长句会随演唱进度横向移动；开启系统的「减弱动态效果」后，歌词直接切换。

## 第一次使用

1. 下载 [LyricsBar-macOS-universal.zip](https://github.com/zgdllt/LyricsBar/releases/latest/download/LyricsBar-macOS-universal.zip)，解压后将 **LyricsBar.app** 拖到「应用程序」，双击打开。Apple Silicon 和 Intel Mac 用同一个包，无需安装 Homebrew。
2. 在菜单栏找到音符。想先看效果，点音符 → **预览换行动效**。示例没有声音，不会切歌。选 **返回正在播放** 即可退出预览。
3. 用网易云音乐等播放器放一首歌。前奏时显示歌名，第一句开始时自动切换为歌词。没有活动播放器时，只保留音符。

> 下载版采用本机签名（ad hoc），未经 Apple 公证。如果 macOS 提示无法验证开发者，请确认下载来源，尝试打开一次后，前往「系统设置 → 隐私与安全性」，找到 LyricsBar 并选择「仍要打开」。详见 [Apple 的操作说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

## 菜单栏里的操作

点击音符或歌词打开菜单。按住 <kbd>⌘</kbd> 拖动音符，可以调整它在菜单栏的位置。

| 想做什么 | 操作 |
| --- | --- |
| 给其他图标腾地方 | 选「紧凑」「标准」或「宽松」。菜单栏拥挤时也可关闭「显示播放按钮」。 |
| 不切回播放器就换歌 | 打开「显示播放按钮」，直接在歌词旁点上一首、播放 / 暂停、下一首。 |
| 歌词比歌声慢半拍 | 选「歌词提前 0.2 秒」；反之选「歌词推迟 0.2 秒」。每首歌单独记忆，可随时重置。 |
| 匹配到了不同的版本 | 选「为当前歌曲导入 LRC…」，导入带时间戳的 UTF-8 文件。移除副本后可恢复在线匹配，原文件会保留。 |
| 只用本地歌词 | 取消勾选「在线匹配歌词」。已导入的 LRC 仍然可用。 |

## 兼容性

**最低部署目标为 macOS 14.0 Sonoma。** 主程序和内置播放适配器都包含 `arm64` 与 `x86_64`。打包脚本会检查四个架构切片的最低系统版本。

| 范围 | 验证情况 |
| --- | --- |
| macOS 27.3.1 · Apple Silicon · 网易云音乐 3.1.15 | 实机验证了曲目识别、在线匹配和菜单栏同步显示。 |
| macOS 14 与 Intel Mac | 已检查部署目标和架构，尚未在这些环境中实机听歌验证。 |
| Apple Music、Spotify、QQ 音乐、TIDAL | 已接入桌面客户端识别，尚未逐一实测。实际同步取决于播放器向系统提供的曲目信息和进度。 |

LyricsBar 通过 [MediaRemote Adapter](https://github.com/ungive/mediaremote-adapter) 读取系统「正在播放」。它依赖 macOS 的非公开媒体接口和系统自带的 `/usr/bin/perl`，系统更新可能影响读取或控制播放。浏览器标签页和视频播放器不参与歌词匹配。

## 歌词从哪里来？

- **先看本地。** 为当前歌曲导入的 LRC 优先，副本保存在 `~/Library/Application Support/LyricsBar/`。歌词按行同步，不推测逐字时间。
- **再查在线服务。** 默认先查网易云音乐，找不到合适的同步歌词再查 [LRCLIB](https://lrclib.net/)。查询会把歌名、歌手发给相应服务，在本机比较候选曲目的名称、歌手和时长。不会上传音频或导入的 LRC。
- **跟随播放进度。** 播放器报告位置、速度和时间戳，应用据此计算下一句的时间。暂停时停在当前行，拖动进度后重新定位。

## 没看到歌词？

**找不到音符**　检查菜单栏管理工具是否折叠了 LyricsBar。如果是带刘海的 Mac，试试切到「访达」腾出菜单栏空间，再把音符拖到靠右的位置。

**只有音符**　先看控制中心的「正在播放」是不是目标音乐应用。如果刚看过网页视频，回到音乐应用暂停再继续播放。也可以用「预览换行动效」确认菜单栏显示正常。

**一直显示歌名**　点开菜单查看原因。如果播放器没有提供进度，就无法按时间换行；如果没匹配到同步歌词，可以选「重新匹配歌词」或导入对应版本的 LRC。

如果问题仍可复现，欢迎[提交 Issue](https://github.com/zgdllt/LyricsBar/issues/new)，附上 macOS 版本、芯片、播放器版本、菜单中的提示，以及预览动效是否正常。

## 从源码构建

准备好完整的 Xcode（含 Swift 5.9 或更新版本）和 CMake 3.15+。首次构建需要访问 GitHub 下载固定版本的适配器源码。

```sh
git clone https://github.com/zgdllt/LyricsBar.git
cd LyricsBar
xcrun swift test
Scripts/build.sh
open dist/LyricsBar.app
```

[打包脚本](Scripts/build.sh) 校验适配器源码的 SHA-256，编译通用框架和主程序，打包图标、播放脚本与许可证，并验证签名。请运行生成的 `.app`；直接执行 `swift run` 不会装配这些资源。

- [LyricCore](Sources/LyricCore) · 曲目匹配、播放时钟、LRC 解析与时间轴测试所用的核心逻辑。
- [LyricStrip.swift](Sources/LyricsBar/LyricStrip.swift) · 在原生 `NSStatusItem` 内绘制歌词、播放按钮与换行动效。
- [Icon.swift](Scripts/Icon.swift) · 在仓库根目录执行 `swift Scripts/Icon.swift` 可重新生成应用图标。

## 致谢

菜单栏歌词的设计灵感来自 [LyricsBlossom](https://lyricsblossom.theoscarshen.com/behind-the-scenes)。播放信息由 [MediaRemote Adapter](https://github.com/ungive/mediaremote-adapter/tree/ca788dc4375c50433e64c7891a8002eda2018a3d) 提供，遵循 [BSD 3-Clause 许可](MediaRemoteAdapter-LICENSE.txt)。感谢网易云音乐与 [LRCLIB](https://lrclib.net/docs) 提供歌词数据。LyricsBar 是独立项目，与上述播放器和服务没有隶属关系。
