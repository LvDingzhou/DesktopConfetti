# Desktop Confetti

Launch confetti across your Mac or Windows desktop with a keyboard shortcut, a terminal command, or a local AI agent. Particles land on window edges, collect on the Dock or taskbar, and scatter as you move the pointer. Try hovering over a falling egg to hatch a chick.

[Download for Apple silicon](https://github.com/LvDingzhou/DesktopConfetti/releases/latest/download/DesktopConfetti-arm64.zip) · [Releases](https://github.com/LvDingzhou/DesktopConfetti/releases) · [Agent setup](#connect-an-agent) · [Build from source](#build-from-source)

## Quick start

**Windows 10/11 x64:** Get `DesktopConfetti-Windows-x64.zip` from [Releases](https://github.com/LvDingzhou/DesktopConfetti/releases) when available, extract the whole folder and launch `DesktopConfetti.exe`. Press **Ctrl + Alt + Space**. See the [Windows guide](Windows/README.md) for CLI installation, shortcuts and agent setup. Releases through v1.20 are Mac-only.

**macOS 14+ (Apple silicon):**

1. Unzip the download, move **DesktopConfetti.app** to Applications, and open it. The release targets macOS 14 or later on Apple silicon. It is ad hoc signed and has not been notarized by Apple. If macOS blocks the download, you can build from source below.
2. Press **Control + Option + Command + Space** or click **Play now**. Press again to add another burst while the first one is still moving.
3. Pick a shape or choose **Custom** for text, emoji, and hover pairs. Select multiple pairs to mix them in a single effect. Each particle keeps its own transformation.

The six launch styles are Sides, Center, Rain, Fireworks, Meteors, and Ring. Adjust the count, size, duration, displays, and keyboard shortcut in the app.

## Terminal

On launch the app creates a link at `~/.local/bin/confetti` if that path is free. If you move the app later, check the link before using the CLI.

```sh
export PATH="$HOME/.local/bin:$PATH"
confetti play
confetti play --pairs '{"🥚":"🐣","🌱":"🌸"}' --origin top --count 80
confetti play --emoji 'YAY' --color random --origin ring --duration 3
confetti play --type star --origin meteor --screen cursor
confetti --help
```

Playback options apply to one burst. To save preferences, use the app or the following commands.

```sh
confetti config show
confetti config set --mode custom --events fixed,thanks --cooldown 300
confetti config set --mode natural
confetti policy
```

## Connect an agent

1. Open **Install skills and rules**. Choose your local agents or use **Select detected** to select existing configuration folders. Review the selection before continuing. **Select all** creates folders even for clients you do not use.
2. Click **Install**, then restart the selected clients. No MCP server or separate skill download is needed.
3. In a local session with terminal access, ask “Use Desktop Confetti to make flower petals fall for three seconds.”

The installer checks the CLI link, copies the [skill](skills/desktop-confetti/SKILL.md), and adds rules where supported. It backs up changed files beside the originals as `.bak` files and preserves text outside the managed rule block. Identical files are left alone. Multiple clients may read a shared folder. Remote sandboxes and browser-only chats cannot control your desktop directly.

### Automatic effects

Agents query `confetti policy` before an effect. The app rechecks the current mode and cooldown at playback. The default interval is five minutes across all clients. Manual requests and shortcuts remain available in every mode.

| Mode | Eligible events |
| --- | --- |
| Quiet | None |
| Reserved | Major breakthroughs |
| Natural (default) | Breakthroughs, discoveries, long tasks, hard fixes, and thanks |
| Lively | Natural plus milestones, requests for approval or help, and playful moments |
| Custom | Any subset of the nine events |

**Codex** uses the [thread rules](Resources/Interaction.md) and `confetti play --event fixed --on-open "$CODEX_THREAD_ID"`. The helper checks the active Codex window title against the local session index. It needs macOS Accessibility permission and a unique title. Only the first pending effect per thread waits, for up to 24 hours. A scheduled response confirms submission only.

**Other local agents** use [instant effects](Resources/LocalInteraction.md) via `confetti react --event fixed`. Enable **Allow instant effects from other agents** to opt in. This sets `localAgents` to true and can allow effects while another window is active. Skill-only clients decide when to load the skill. Installation checks file placement. Actual invocation depends on client version, tool permissions, and which instructions the client loads.

### Installation paths

Each folder below receives `skills/desktop-confetti/SKILL.md`. Rule paths are relative to that folder. If the app inherits `CODEX_HOME`, it uses that directory for Codex. Other clients use the default paths shown here.

| Client | Folder | Global rules |
| --- | --- | --- |
| Codex | ~/.codex | AGENTS.md or an existing AGENTS.override.md |
| [Claude Code](https://code.claude.com/docs/en/skills) | ~/.claude | CLAUDE.md |
| [Gemini CLI](https://geminicli.com/docs/cli/skills/) | ~/.gemini | GEMINI.md |
| [GitHub Copilot CLI](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-command-reference) and [VS Code](https://code.visualstudio.com/docs/agents/reference/agent-skills-reference) | ~/.copilot | copilot-instructions.md |
| [OpenCode](https://opencode.ai/docs/skills/) | ~/.config/opencode | AGENTS.md |
| [Google Antigravity](https://antigravity.google/docs/skills/) | ~/.gemini/config | GEMINI.md |
| [Kiro](https://kiro.dev/docs/skills/) | ~/.kiro | steering/desktop-confetti.md |
| Windsurf (legacy) | ~/.codeium/windsurf | memories/global_rules.md |
| [Qwen Code](https://qwenlm.github.io/qwen-code-docs/en/users/features/skills/) | ~/.qwen | QWEN.md |
| [Kimi Code](https://www.kimi.com/code/docs/en/kimi-code-cli/customization/skills.html) | ~/.kimi-code | AGENTS.md |
| [Pi](https://github.com/badlogic/pi-mono/tree/main/packages/coding-agent) | ~/.pi/agent | AGENTS.md |
| [Cursor](https://cursor.com/docs/context/skills) | ~/.cursor | Skill only |
| [TRAE China](https://docs.trae.cn/work_skills) / Global | ~/.trae-cn / ~/.trae | Skill only |
| [Cline](https://docs.cline.bot/features/skills) | ~/.cline | Skill only |
| [OpenClaw](https://docs.openclaw.ai/skills) | ~/.openclaw | Skill only |
| Hermes Agent | ~/.hermes | Skill only |
| [Devin Local](https://docs.devin.ai/desktop/devin-local/customizations) | ~/.config/devin | Skill only |
| Shared Agent Skills | ~/.agents | Skill only |

## Build from source

Both apps call the same C++17 library in [core](core) through a C ABI. It computes trajectories in bottom-left coordinates, collisions, rotation and flip keyframes, pointer interactions, event masks, cooldowns and playback-option bounds. Platform adapters own window discovery, drawing, shortcuts, storage and agent installation. macOS links the core into Swift and Windows loads it as an x64 DLL.

### macOS

Use Xcode command line tools and a macOS SDK. The script builds and ad hoc signs for the host architecture. Quit other copies before testing.

```sh
TEST=1 ./build.sh
open build/DesktopConfetti.app
```

### Windows

Use PowerShell, CMake 3.21+, Visual Studio 2022 with Desktop development with C++ and .NET Framework 4.8. From the repository root:

```powershell
./Windows/build.ps1 -Test
./build/windows/DesktopConfetti.exe
```

### Review and release

Pull requests targeting main run both builds and tests. Download the two archives from the Actions run and test the same commit on both desktops before merging. Verify all six launch styles, cursor and multi-display modes, hover pairs, window and Dock/taskbar interaction, repeated bursts, shortcut changes and CLI playback.

After merging, push one new version tag on main (`vMAJOR.MINOR` or `vMAJOR.MINOR.PATCH`). The release job verifies ancestry and waits for both builds, then publishes the macOS arm64 and Windows x64 ZIPs and SHA-256 checksums together. Branch builds and manual runs never publish a release.
