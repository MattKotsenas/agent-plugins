# tuicr

Drive [tuicr](https://github.com/agavra/tuicr), the terminal code-review TUI, from a coding agent.
The [skill](skills/tuicr/SKILL.md) includes a Bash launcher for Rex and psmux/tmux, with PowerShell recipes for Windows.

## What it does

The human reviews the diff in the tuicr TUI; the agent works through the `tuicr review` CLI:

- **Open** each requested code or prose review in a sibling pane beside the agent in the same window.
  Ask before creating another window or rearranging existing panes.
- **Attach** through `tuicr review list`, matching the target and retaining its session JSON path.
- **Read** feedback with `tuicr review comments`; watch only when asked.
- **Add** agent-authored findings with `tuicr review add --username ...` only when requested.

## What it doesn't do

It does not drive the TUI for the user, submit reviews on their behalf, or replace `git diff`.

## Prerequisites

`tuicr` on PATH (`cargo install tuicr`). The review-reading loop works with or without a multiplexer; the
split-pane launch requires the agent's inherited anchor: `REX_BLOCK` in Rex or `TMUX_PANE` in psmux/tmux.
The Bash launcher uses `jq` for Rex.

## Installation

```
/plugin marketplace add MattKotsenas/agent-plugins
/plugin install tuicr@agent-plugins
```

## How to use it

Agents should load the skill when a review is requested. To make triggering reliable, invoke it directly when you
start a review ("let's review this in tuicr"), or add it to your custom instructions to load on agent start.
