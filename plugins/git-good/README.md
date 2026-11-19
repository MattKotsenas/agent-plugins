# git-good

Safety guardrails for git operations in AI-assisted development.

## What it does

One rule: **git history belongs to the user.** The skill enforces this through:

- **A decision gate** checked before every git command - a table mapping dangerous commands to safe alternatives
- **Commits:** visible review fixups, specific file staging, convention matching
- **PR publication:** fold explicitly marked fixups before opening or updating a PR while preserving ordinary commits
- **Conflicts:** three-way reads, surgical edits, no whole-file replacement
- **Work protection:** labelled, 90-day recovery records for history changes, backups for uncommitted work, authorization for publication

History recovery uses [`refs/agent/rewrites`](skills/git-good/references/recovery-journals.md), anchored at an empty root
commit. It creates no permanent per-operation branches. The journal survives linked-worktree removal.

Reference sections cover rebase checklists, conflict resolution maps, rerere cache management, and recovery procedures.

## What it doesn't do

No style opinions. No branch naming, commit message formats, PR templates, or merge-vs-rebase preferences. It checks
the user's existing conventions and follows them.

## Prerequisites

Git 2.52+ (`git reflog write` honors configured `user.name` and `user.email`).

The skill checks for `merge.conflictstyle = diff3` or `zdiff3` on the first git operation (required for three-way conflict markers).

## Installation

```
/plugin marketplace add MattKotsenas/agent-plugins
/plugin install git-good@agent-plugins
```

## How to use it

Agents _should_ automatically load the skill when appropriate. However, I recommend either invoking it directly before
a big merge or rebase so it is in recent context, or adding it to your custom instructions to load it on agent start.
