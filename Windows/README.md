# Desktop Confetti · Windows

基于 [macOS 版 2c17d9b](https://github.com/LvDingzhou/DesktopConfetti/tree/2c17d9bbce867916bebddf05caac609d8d556f10) 的 Windows 移植。面向 Windows 10/11 x64、.NET Framework 4.8。请将两个 EXE 和 ConfettiCore.dll 放在同一目录。

## 桌面

运行 DesktopConfetti.exe。点 Play now 试播，设置自动保存。Hide to tray 隐藏到托盘，再次双击程序可召回。左击托盘图标或按 Ctrl+Alt+Space 播放，重复触发可叠加。右击可以打开设置或退出。关闭设置窗口会退出整个应用，也会取消未播放的请求。

七种形状、六种发射方式。Custom 可以输入文字、选表情或多选悬停替换配对。Clear selection 回到单组。多字符按原版拆成单个粒子。Apple 与 Windows 的字形不同：Windows 通过 DirectWrite / Direct2D 使用 Segoe UI Emoji，支持范围随系统版本变化。

## 动画

../core/confetti.cpp 是两端共用的轨迹与互动核心，Flight.cs 负责 Windows 适配：保留左下角坐标、每粒子 91 个位置、46 个旋转及翻转采样。Overlay.cs 负责屏幕快照、鼠标扫掠、悬停变换、流星渐变尾迹与双环光晕。使用 Windows 工作区外的任务栏替代 Dock，隐藏任务栏时没有固定堆积面。显示器布局和窗口在每次发射时采样。

Composition.cs 使用 Direct3D 11 上传预渲染图像并向 DirectComposition 提交关键帧，不在 WPF 的每帧回调中推进轨迹。默认使用硬件设备，创建失败时尝试 WARP。WPF 用于设置面板和承载透明窗口。真实显示帧率受显示器、DWM 和驱动影响。

## 命令行（PowerShell 7.3+）

在解压目录执行 `.\install-cli.ps1`，脚本复制两个程序及共享核心 DLL到 %LOCALAPPDATA%\Programs\DesktopConfetti\bin，加入当前用户 PATH。重启已有终端和代理以刷新环境。卸载 PATH 项使用 `.\install-cli.ps1 -RemoveFromPath`。无需安装也可以在解压目录用 `.\confetti.exe`。

    confetti --help
    confetti play
    confetti play --type star --origin meteor --screen cursor
    confetti play --emoji '完成了' --origin ring --color '#FFB020'
    confetti play --pairs '{"🥚":"🐣","🌱":"🌸"}' --origin top --count 80
    confetti config show
    confetti config set --duration 4 --size 1.2 --screen all
    confetti config set --shortcut Ctrl+Alt+Space
    confetti config reset

命令行会按需启动后台托盘，通过当前用户、当前会话的命名管道通讯。播放提交后返回 JSON，不等待动画结束，兼容 --async。一次性参数不会覆盖设置。永久设置保存在 %LOCALAPPDATA%\DesktopConfetti\settings.json。快捷键支持 ctrl、alt/opt、shift、win/cmd；系统保留组合可能注册失败。

## 连接本地代理

点 Install skills and rules，核对目标（悬停显示路径），再点 Install 并重启对应客户端。支持原版 19 个目标。只有点击安装才写入所选客户端的 Skill 和适用的全局规则。更新前备份不同的文件，保留受管区块外的内容；遇到冲突会停止该客户端的安装。安装的 Skill 引用当前程序旁的 confetti.exe，移动目录后需重新安装。

    confetti policy
    confetti config set --mode custom --events complete,fixed --cooldown 300
    confetti play --event complete --on-open "$env:CODEX_THREAD_ID"
    confetti react --event fixed

Quiet 仅手动，Reserved 仅重大突破，Natural 另含发现、长任务完成、修复和感谢，Lively 开放九种事件，Custom 可选。右侧按钮调整冷却，默认为 300 秒。快捷键与手动播放不受限。其他代理的 react 默认关闭，需主动勾选 Allow instant effects from other agents。

Codex 的 --on-open 需要本机 CODEX_THREAD_ID、可读的 session_index.jsonl 和唯一聊天标题。仅在有等待请求时核对前台 Codex 窗口；对通用标题使用 UI Automation 确认文档或选中项。无法确认时不播放。每个聊天只保留第一条请求，最长 24 小时，退出程序即取消。scheduled 表示已提交，不代表已播放。播放前复查策略。是否调用取决于代理加载规则及工具权限。

## 构建与验证

    .\build.ps1 -Test
    ..\build\windows\Tests.exe --session

构建需要 CMake 3.21+、Visual Studio 2022 C++ 桌面工具和 .NET Framework 4.8。可选 -Zig 指定 Zig 可执行文件替代 CMake/MSVC。第二行仅在本机前台 Codex 聊天运行，会播放一次测试动画。
