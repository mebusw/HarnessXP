---
description: 跨仓 merge：按 app_repo 分组，每仓独立 rebase+merge，按 release_order 顺序；含 phantom-merge guard
argument-hint: "<FEATURE_ID> [--no-gate]"
allowed-tools: Read, Bash, Glob, Grep, Agent, TodoWrite
---

# /merge — merge every APPROVED task

> Usage: `/merge <FEATURE_ID>` or `/merge <FEATURE_ID> --no-gate`

You are running the merge orchestration flow. This is the most
load-bearing command — it owns the `REVIEWED → MERGED` transition
and the phantom-merge guard.

## What this command does

For every task with `APPROVED` (or `APPROVED_WITH_FOLLOWUPS`) in its
verdict file, in the `release_order` declared in `HarnessXP.yml`:

1. Rebase the feature branch onto the repo's current default.
2. Merge `--no-ff` (preserve the feature branch in history).
3. **Phantom-merge guard**: verify with
   `git merge-base --is-ancestor <feature-sha> <default-sha>`.
   If false, roll back. (Defends against the failure mode where
   `git merge` exits 0 but the branch tip is not actually in
   default — silent corruption of release state.)
4. Optional build_check per repo (configurable in
   `HarnessXP.yml`).
5. Cleanup the worktree (only on MERGED, never on conflict).
6. Append `--- Merged at: <sha> ---` to the handoff file.
7. Update `tasks.yaml`: REVIEWED → MERGED, add `last_verification`.

If `RELEASE_GATE=1` is set (opt-in; the config default is `0`),
the script halts after each repo marked `release_blocker: true` in
`HarnessXP.yml` and asks the user to run a smoke test before
continuing. Use `RELEASE_GATE=0` (or `--no-gate`) to skip.

## Pre-flight

1. `/review <FEATURE>` has been run. Verdict files exist.
2. The repos are clean (`git status` returns nothing).
3. The user is OK with merges to default branches happening.

## File-naming rule (load-bearing)

`review` and `handoff` files are **always** named `<TASK-ID>.md`.
No owner suffix. The following patterns are forbidden:

- ❌ `<TASK-ID>-arch.md`
- ❌ `<TASK-ID>-api.md` / `-backend.md` / `-web.md` / `-mp.md` / `-admin.md`
- ❌ `<TASK-ID>-review.md` / `-umbrella.md` / `-doc.md`

If a verdict file has a non-canonical name (e.g.
`USER_AUTH-001-reviewer.md`), it is ignored and the task is
skipped because `merge-all.sh` looks only for `<TASK-ID>.md`. The
owner info goes in the file body as a `## Owner` section, not in
the filename. This rule is what makes `collect-handoff.sh` and
`merge-all.sh` glob patterns simple (`<TASK-ID>.md`).

## Steps

1. Show the user the upcoming merge plan: which repos, in what
   order, which tasks. Get explicit confirmation.
2. Run the merge:
   ```bash
   bash .openspec/swarm/merge-all.sh <FEATURE>
   # or, to skip the per-repo gate:
   RELEASE_GATE=0 bash .openspec/swarm/merge-all.sh <FEATURE>
   ```
3. On rebase conflict: see `.openspec/swarm/merge-conflict.md`.
   The worktree is intentionally left mid-rebase. Resolve per
   the decision matrix, then re-run the script.
4. On phantom-merge guard failure: the script rolls back
   automatically. Investigate before re-running.

## Output

- N merges across N repos, all in the order from `release_order`
- `tasks.yaml` updated: REVIEWED → MERGED for each
- Handoff files annotated with `--- Merged at: <sha> ---`
- A summary log on stdout

## When to refuse

- No APPROVED verdicts. Tell the user to run `/review` first.
- A `RELEASE_GATE` repo has unverified changes since the last
  successful build. The script will refuse; the user must
  either run the build or pass `--no-gate`.
- `HarnessXP.yml`'s `release_order` is empty or has cycles.

## Recovery from a failed merge

The script is idempotent for `MERGED` tasks: re-running it
processes only the ones still in `REVIEWED`. For a partial-failure
where some repos merged and others didn't, just re-run — the
already-MERGED ones are skipped.

For a phantom-merge guard trip, see
`.openspec/swarm/merge-conflict.md` §6.
