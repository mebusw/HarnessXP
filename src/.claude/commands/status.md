---
description: 一张表看全：所有 task / worktree / handoff / review / branch 的当前状态
argument-hint: "[FEATURE_ID] [--all]"
allowed-tools: Read, Bash, Glob, Grep
---

# /status — show the swarm's state

> Usage: `/status` or `/status <FEATURE_ID>` or `/status --all`

Read-only. Shows what's happening across the orchestrator and
business repos.

## What this command does

Aggregates:

- `tasks.yaml` (per-task state)
- `.openspec/handoff/` (what's been written)
- `.openspec/registry/reviews/` (verdicts)
- `git log` on each repo's default branch (recent merges)
- Active worktrees

into a single human-readable summary.

## Steps

1. Parse `tasks.yaml`. For each task, know its `id`, `feature`,
   `status`, `depends_on`.
2. Walk `.openspec/handoff/` and count handoffs per FEATURE.
3. Walk `.openspec/registry/reviews/` and tally verdicts.
4. For each repo in `harnessspec.yml`, show:
   - Current HEAD on default branch
   - Last 3 commits
   - Active worktrees (`git worktree list`)
5. Compose the report.

## Output format

```
FEATURE: USER_AUTH (4 tasks)

  TASK-001  PROPOSED      owner=backend-coder  repo=backend
  TASK-002  IN_PROGRESS   owner=web-coder       repo=web        handoff: ✅
  TASK-003  REVIEWED      owner=mobile-coder    repo=mobile     handoff: ✅ review: pending
  TASK-004  MERGED        owner=docs-writer     repo=docs       merged at: a1b2c3d

  Handoffs: 3/4
  Reviews:  0 approved, 0 changes, 3 pending
  Worktrees: 3 active (backend, web, mobile)

REPO STATUS
  backend   main @ 8f3a2b1  (+0 ahead, 0 worktrees)
  web       main @ 2c91d4e  (+0 ahead, 1 worktree: wt-002)
  mobile    main @ 4b7e6f0  (+0 ahead, 1 worktree: wt-003)
  docs      main @ 1d2a8c5  (+0 ahead, 0 worktrees)
```

If `--all` is passed, do this for every FEATURE in `tasks.yaml`,
not just the named one (or all if no name).

## When to use this

- Before `/merge` to confirm the state machine is in a mergeable
  position.
- After a session interrupt, to figure out where you left off.
- During a swarm run, to monitor progress in another terminal.
- When a stakeholder asks "what's the state of feature X?".

## Related commands

- `bash .openspec/swarm/collect-handoff.sh <FEATURE>` — handoff
  inventory only
- `bash .openspec/swarm/collect-handoff.sh --missing` — tasks
  stuck IN_PROGRESS without a handoff
- `git -C <repo> worktree list` — worktree inventory per repo
