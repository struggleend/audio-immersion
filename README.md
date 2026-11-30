# AudioImmersion（极简英语熏听 iOS App）

一款专为英语启蒙“熏听（磨耳朵）”设计的轻量化 iOS 音频播放器。支持直接从 **iCloud Drive** 导入音频文件或整个文件夹，提供息屏后台播放、单曲连播 N 遍、变速不变调、睡眠定时渐弱关闭以及每日熏听时长统计。

## 核心功能（MVP V1.0）

- **iCloud Drive 导入与管理**
  - 支持单选/多选音频文件导入（`mp3`、`m4a`、`wav`、`aac`、`flac`）。
  - 支持直接导入整个 iCloud 文件夹，自动按目录生成专辑并按自然数字排序（如 `2.mp3` 排在 `10.mp3` 前）。
  - 默认通过 Security-Scoped Bookmark 引用 iCloud 原文件（省手机空间，播放时按需自动从 iCloud 下载），也支持在设置中开启“导入时拷贝到本地”以保证纯离线稳播。
  - 支持文件夹一键增量刷新，iCloud 中新增音频可快速同步。
- **熏听核心播放引擎**
  - 支持后台/息屏稳定播放、锁屏控制中心与蓝牙耳机/车载切歌。
  - 熏听专属循环模式：顺序播放、列表循环、单曲循环、**单曲连播 N 遍（2/3/5 遍）自动下一首**。
  - 变速不变调（`0.75x` / `0.85x` / `1.0x` / `1.25x` / `1.5x`）。
  - 睡眠定时关闭（10/15/30/45/60 分钟、播完当前曲目、播完当前队列）+ 结束前 5 秒音量渐弱。
  - 自动记住每个专辑与每首曲目的上次播放位置，支持儿童防误触锁。
- **自定义熏听歌单 & 时长统计**
  - 自由组合不同专辑的曲目为“晨起歌单”“睡前歌单”等日常熏听列表。
  - 自动统计今日熏听时长、累计总时长、连续打卡天数及近 7 日柱状图。

## 环境要求与运行方式

- **macOS** + **Xcode 15.0+**
- **iOS 17.0+**（建议真机测试 iCloud Drive 导入与后台播放）

### 方式一：直接打开 Xcode 工程
1. 克隆本仓库后，直接双击打开 `AudioImmersion.xcodeproj`。
2. 在 Xcode 的 **Signing & Capabilities** 中选择你的 Apple Developer Team，并确保 Bundle Identifier 唯一。
3. 确认已启用：
   - **iCloud**（勾选 `iCloud Documents`）
   - **Background Modes**（勾选 `Audio, AirPlay, and Picture in Picture`）
4. 连接真机或选择模拟器，点击 **Run (`Cmd + R`)**。

### 方式二：使用 XcodeGen 重新生成工程
```bash
brew install xcodegen
xcodegen generate
open AudioImmersion.xcodeproj
```

## 目录结构

- `AudioImmersion/Models/`：SwiftData 数据模型（`Album`、`Track`、`Playlist`、`ListeningSession`）与播放设置
- `AudioImmersion/Services/`：iCloud 书签管理、文件/文件夹导入、`AVPlayer` 播放引擎与统计服务
- `AudioImmersion/Views/`：书架、专辑详情、歌单、迷你/全屏播放器、睡眠定时与统计界面
- `docs/feature-checklist.md`：完整功能实现清单与 V1.1/V2.0 演进路线
