---
name: desktop-confetti
description: Play confetti, emoji or text effects on a local Mac, or manage Desktop Confetti settings. Check live preferences for milestones, discoveries, long tasks, fixes, requests for help or approval, thanks and playful moments. Discussing or editing the app alone does not trigger playback.
---

Use the local executable `"$HOME/.local/bin/confetti"` (shown below as `confetti`). It starts the app in the background if needed. Run `confetti --help` for all options.

## Manual playback

When the user explicitly requests an effect, run `confetti play` once. Override only the requested settings. Each call adds a new burst without changing preferences. Do not retry if confirmation is missing.

```sh
confetti play --emoji '🌸✨' --origin top --duration 4 --screen cursor
confetti play --pairs '{"🥚":"🐣","🌱":"🌸"}' --count 80
confetti play --emoji 'YAY' --color '#FF3366' --origin ring
```

- Types: confetti, star, heart, flower, balloon, sparkle, custom.
- Origins: sides, center, top, fireworks, meteor, ring.
- Use 1–600 particles per display, 1–10 seconds, size 0.5–2.5 and screen all or cursor.
- Pass text as a separate quoted argument. Use --emoji for 1–32 characters, and optionally --on-hit for a single replacement character.
- Use --pairs for a JSON object with up to 32 single-character mappings. Omit --emoji and --on-hit when using pairs.
- Text colors can be fixed, random or quoted hex. Color emoji retain their own colors.

## Automatic effects

Skip routine answers, repeated updates, unverified outcomes and requests for quiet. Pick at most one event per occasion. Always run `"$HOME/.local/bin/confetti" policy` immediately beforehand. Proceed only if the event appears in `events` and `remaining` is zero. The cooldown applies across agents. Never change settings or retry to bypass a restriction.

- breakthrough for a major success, discovery for a welcome surprise.
- complete for a substantial task delivered, fixed for a difficult issue verified as resolved.
- thanks for explicit appreciation, fun for playful conversation.
- milestone for a significant step, attention for a pending decision, blocked for needed assistance. Keep prompts subtle and avoid celebrating bad news.

In Codex, use only the current thread ID. Example for an eligible verified fix:

```sh
if [ -n "$CODEX_THREAD_ID" ]; then
  "$HOME/.local/bin/confetti" play --event fixed --on-open "$CODEX_THREAD_ID" --pairs '{"🐛":"🦋"}' --count 24 --duration 2 --screen cursor
fi
```

Use 8–24 particles for 1–2 seconds for small moments. The first pending effect per thread waits up to 24 hours. Scheduled means submitted. The app checks preferences again before playback. If the ID is missing or scheduling fails, skip. Never use react or immediate playback as a fallback in Codex.

In other interactive agents on the local Mac, require `localAgents` to be true as well. Skip remote sessions, unattended tasks and subagents. Use `"$HOME/.local/bin/confetti" react --event fixed --count 24 --duration 2` with the matching event. This plays immediately.

## Saved settings

Use `confetti config show` to inspect settings. Save only on request with `confetti config set` and playback options or --shortcut ctrl+opt+cmd+space. Saved counts range from 10 to 600. Use --pairs '{}' to clear pairs. Run `confetti config reset` only when asked to reset everything.

Modes are quiet, reserved, natural, lively and custom. Example: `confetti config set --mode custom --events fixed,thanks --cooldown 300`. Cooldown is in seconds.
