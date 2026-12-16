---
name: desktop-confetti
description: Play Windows Desktop Confetti on request or consider a single celebration after a substantial completed task, verified difficult fix, breakthrough, discovery, milestone, thanks or playful moment. Skip routine answers and discussions of Desktop Confetti itself.
---

Use PowerShell on the interactive local Windows desktop. The command is `{{command}}` (shown as `confetti` below). Skip automatic effects in remote sessions, unattended tasks and subagents. Do not change settings to enable an effect. Never retry uncertain submissions.

## Manual playback

When explicitly requested, run `confetti play` once, overriding only requested options. Use `confetti --help` for the full list. Examples: `confetti play --type star --origin fireworks`, `confetti play --emoji '🎉' --duration 3`. Manual playback ignores event mode and cooldown.

## Automatic effects

Skip requests for quiet, unverified outcomes, bad news, repeated updates and routine work. Choose at most one event: breakthrough, discovery, complete (substantial task delivered), fixed (verified difficult fix), milestone, attention (approval), blocked (help), thanks, fun. Immediately before playback, run `confetti policy`. Only when remaining is zero and events includes the chosen event, proceed once.

In Codex, require a nonempty `$env:CODEX_THREAD_ID`. Use `confetti play --event complete --on-open "$env:CODEX_THREAD_ID"` with the chosen event. Scheduled means submitted only. Only the first pending effect per chat waits, up to 24 hours while Desktop Confetti runs. If the ID is missing or scheduling fails, skip; never fall back to immediate playback or react.

For other agents also require localAgents to be true. Use `confetti react --event complete` with the chosen event. Small moments: 8–24 particles for 1–2 seconds.

## Preferences

Inspect with `confetti config show`. Only on request use `confetti config set` or `confetti config reset`. Modes are quiet, reserved, natural, lively and custom; cooldown is in seconds.
