# Knight Studio

[![三平台构建](https://github.com/qimingme/knight-studio/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/qimingme/knight-studio/actions/workflows/build.yml)　[最新版与 SHA-256 校验值](https://github.com/qimingme/knight-studio/releases/latest)

Flutter 3.50.3 国际象棋练习应用，支持 Windows x64、macOS Apple Silicon 和 Intel、Android arm64。离线对练与复盘使用官方 Stockfish 18。

## 使用

- [Windows x64](https://github.com/qimingme/knight-studio/releases/latest/download/KnightStudio-Windows-x64.zip) 解压完整目录，打开 chess_studio.exe。引擎、数据目录和动态链接库需要与程序一起保留。
- [macOS 通用版](https://github.com/qimingme/knight-studio/releases/latest/download/KnightStudio-macOS-universal.zip) 支持 Apple Silicon 和 Intel。应用采用本地签名，未经 Apple 公证，首次运行可能需要在系统的「隐私与安全性」中确认打开。
- [Android arm64](https://github.com/qimingme/knight-studio/releases/latest/download/KnightStudio-Android-arm64.apk) 正式版使用固定发布签名。若此前安装了开发签名版，先在「棋谱 → 更多 → 导出练习备份」保存数据，再卸载旧版、安装正式版并恢复备份。后续正式版可直接覆盖升级。
- 「偏好设置 → 检查更新」会查询 GitHub 最新正式版，发现新版后点击「查看并下载」可打开发布页。自动检查默认关闭，开启后每 24 小时至多自动查询一次。更新检查只请求版本跳转地址，棋谱保存在本机。用户自行选择下载和安装时间。
- 在「对弈」选择 AI 难度与颜色，或切换本地双人设置时限和每步加秒。对局面板右上角可导出 PGN 或保存返回。首页的续局卡片显示最近练习的未完棋局。打开存档后，点击「继续对局」才会启动计时或 AI 应手。
- 点击右上角的太阳或月亮切换主题。点旁边的调节按钮可设置棋盘配色、棋子和坐标。默认配色为月影蓝，也可以选胡桃木、雾霾蓝、鼠尾草和深橡木。大棋盘在边框上显示坐标，小棋盘在格内显示。棋手旁显示吃掉的棋子和领先的子力分，按兵 1、马象 3、车 5、后 9 计算。
- 新对局面板的「导入棋谱或局面」可以打开单局 PGN 文件、粘贴 PGN 或输入 FEN。FEN 练习由你执当前轮走方，沿用所选 AI 难度。对局或复盘的分享按钮可以复制当前局面 FEN 和主线 PGN。
- 「棋谱」按标题、棋手、日期、开局、着法或笔记查找，支持用空格组合关键词。点击星标收藏，点击铅笔或长按棋谱可重命名。「笔记」筛选列出留有复盘笔记的棋局，点击笔记摘要可直接跳到对应局面。
- 在「棋谱」右上角的更多菜单中选择「导出练习备份」，将全部棋谱、时钟、收藏、提示、笔记、分析、分支、错题订正和专项训练进度存为一个 JSON 文件。换设备时，选择「从备份恢复」核对数量后合并。用建局时间识别同一棋局，重复棋局完整保留本机版本，专项训练进度取并集。设备偏好和联网设置由本机控制。恢复中断后可再次选择同一备份。
- 复盘可自动播放，支持 1 倍和 2 倍速。点击胜率曲线或着法可定位局面，手动跳转会停止播放。AI 对局结束后可换色再战。
- 「复盘重点」按走棋方胜率损失排序，AI 对练聚焦自己的回合。点选着法可查看实战和最佳建议，符合错题条件时点「练习这一步」直接订正。点笔记图标记录思路，可随时修改或删除。
- 「引擎推演」从所选着法之前的局面开始，使用本地 Stockfish 搜索 20 万节点。箭头指向下一步建议，可逐手浏览最多 8 手的主要变化。关闭推演后继续原局分析。
- 「统计」可点最近 10 局的赛果进入复盘，也可点选胜率损失最大的局面针对性复习。
- 「训练」含 6 道一步将杀、6 道两步将杀和 12 条支持执白、执黑的开局路线。两步杀会检查对方所有合法防守，接受其他同样有效的首着。解题后可查看战术要点。「统计」按颜色、难度、日期查看 AI 对练的进步情况。主线提示使用率按使用过提示的着法数计算。
- 「训练 → 错题本」收录已分析的 AI 对练中玩家的失误，以及双人对弈中双方的失误。筛选条件为走棋方损失至少 10 个百分点、且实战着法与引擎首选不同。系统会优先显示未订正的题目。独立走出首选着法或直接将死就能标记为已订正。查看答案后可跟练，再点重试进行独立订正。
- 桌面快捷键包括 F 翻转棋盘、H 提示、Ctrl+Z 或 Command+Z 撤销。复盘时可用左右方向键逐手浏览、Home 和 End 跳到首尾、空格键播放或暂停。
- 每局棋和偏好设置分别保存在系统应用支持目录下的 practice 文件夹，采用 JSON 快照。单局 PGN 只交换标准棋谱主线和赛果，内部分析与提示记录保留在本地。
- 默认所有计算都在本机进行。开启云端分析后，提示与即时评估向 Lichess cloud-eval 提交 FEN。未收录、断网或超时后自动使用本地 Stockfish，并在一分钟后允许重试。AI 走棋与整局复盘均使用本地引擎。

## 从源码构建

在 Windows 上使用 Flutter 3.50.3、Visual Studio C++ 桌面工具、JDK 21、Android SDK 36 和 NDK 28.2.13676358。Android Lint 需要 JDK 21，应用的 Java 和 Kotlin 字节码目标为 17。首次构建先在项目根目录运行以下命令，脚本会下载校验 Stockfish 官方发布文件。

~~~powershell
.\tool\stockfish.ps1
flutter pub get
.\tool\windows_plugins.ps1
flutter test --no-pub
flutter build windows --release --no-pub
flutter build apk --release --target-platform android-arm64 --no-pub
~~~

若 Windows 未启用开发者模式，首次 pub get 在创建插件符号链接时可能提示权限不足。依赖下载完成后运行 windows_plugins.ps1 创建目录联接，再执行上面的 --no-pub 命令。

在 macOS 安装 Flutter 和 Xcode，执行以下命令。Runner 的构建步骤调用 macos/stockfish.sh，自动校验、合并并签名两种架构的引擎。首次获取依赖和引擎需联网。

~~~sh
flutter pub get
flutter build macos --release
~~~

## 自动构建与发布

向 main 推送、提交拉取请求或手动运行 [Build and release](https://github.com/qimingme/knight-studio/actions/workflows/build.yml) 会构建三平台。Windows 还执行格式检查、静态分析和包含真实引擎的 Flutter 测试。Actions 构建产物保留 7 天，Android 构建产物使用开发签名。正式版请使用 Releases。

维护者在 pubspec.yaml 递增版本号和 Android 构建号，提交并推送 main。在已配置发布签名的 Windows 主机上，从干净的 main 运行下列命令。需要 PowerShell 7.3+、已登录的 GitHub CLI、JDK 21 和 Android SDK Build Tools。

~~~powershell
./tool/release.ps1
~~~

脚本推送匹配版本的 vX.Y.Z 标签。Actions 校验标签、测试和打包，全部通过后将三个平台的构建产物存入发布草稿。脚本等待构建完成，核对提交和文件摘要，在本机签署该次构建的 Android APK，替换草稿中的开发版 APK，核对最终 APK 和 SHA256SUMS.txt 后公开发布。签名文件和 Windows 用户加密的密码保存在发布机的 %LOCALAPPDATA%/KnightStudio/signing 目录。中断后可用 `./tool/release.ps1 -RunId <运行编号>` 继续成功的标签构建。

## 引擎与资源

- 应用内嵌 Cormorant Garamond 字体，使用 [SIL Open Font License 1.1](assets/CormorantGaramond-OFL.txt)。
- Stockfish 18 使用 GPLv3。完整对应源码和官方发布包见 [sf_18](https://github.com/official-stockfish/Stockfish/releases/tag/sf_18)，协议文本在 [assets/Stockfish-GPL.txt](assets/Stockfish-GPL.txt)。
- 棋规使用 [dartchess](https://github.com/lichess-org/dartchess)，棋盘和 Cburnett 棋子使用 [chessground](https://github.com/lichess-org/flutter-chessground)。开源许可可在应用偏好设置中查看。
- 本项目自编的 12 道战术题数据按 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) 提供。
- 普通局面的参考胜率采用 [Lichess 换算公式](https://lichess.org/page/accuracy)。复盘每局面 60000 节点，按走棋方损失的 5、10、20 个百分点分级。
