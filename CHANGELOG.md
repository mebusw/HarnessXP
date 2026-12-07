# Changelog

All notable changes to HarnessXP are documented here. The
format is based on [Keep a Changelog](https://keepachangelog.com/),
and this project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Documentation
- Update the author's website, GitHub, and LinkedIn links, and add
  his Scrum Alliance Certified Scrum Trainer (CST) and
  LIFT-certified FDE consultant credentials.

## [0.2.0] - 2026-12-07

### Fixed
- `merge-all.sh` now recognizes the canonical `**Verdict**: APPROVED`
  and `APPROVED_WITH_FOLLOWUPS` verdicts (older `## Verdict` forms
  still work); an unfilled verdict template is treated as ambiguous
  and not merged.
- `merge-all.sh` accepts a `<FEATURE>` filter, always processes the
  orchestrator last, supports local-only repos without an `origin`,
  and rolls back to the captured pre-merge SHA.
- `launch-agents.sh` runs `claude` serially (no recursion), skips
  umbrella tasks, rolls the task back to PROPOSED on launch failure,
  and passes `--dangerously-skip-permissions` only when opted in via
  `HX_CLAUDE_FLAGS`.
- `create-worktrees.sh`, `sync-shared.sh`, `sweep-worktrees.sh`, and
  `collect-handoff.sh` now write their Python output to temp files,
  so worktree/branch/repo maps are no longer empty on macOS bash 3.2.
- `bin/init` resolves the framework root correctly, `git init`s the
  orchestrator, creates each repo's `shared_target` directory, and
  makes an initial commit in every repo so worktrees inherit
  `.gitignore`.
- Review verdicts live under `.openspec/reviews/` (not
  `.openspec/registry/reviews/`), and the reviewer owns the
  IN_PROGRESS/REVIEWED transitions.
- Config schema uses `release_blocker`, `script_options.build_check`
  / `release_gate` / `agent_timeout`; the example config is
  `HarnessXP.yml.example`.

## [0.1.0] - 2026-06-28

### Added
- Initial open-source release of HarnessXP.
- A multi-repo Spec-Driven Development harness for multi-agent
  AI coding. One source of truth, N independent repos, M
  coordinated agents.
- 6 shell scripts in `src/.openspec/swarm/`:
  `create-worktrees.sh`, `sync-shared.sh`, `launch-agents.sh`,
  `merge-all.sh`, `collect-handoff.sh`, `sweep-worktrees.sh`
- 6 agent prompts in `src/.claude/agents/`:
  `architect`, `backend-coder`, `web-coder`, `mobile-coder`,
  `docs-writer`, `reviewer`
- 7 slash commands in `src/.claude/commands/`:
  `spec`, `plan`, `swarm`, `review`, `merge`, `status`,
  `hotfix`
- 5 templates in `src/.openspec/templates/`:
  `spec.md`, `plan.md`, `task.md`, `handoff.md`, `review.md`
- 3 registry examples in `src/.openspec/registry/`:
  `tasks.yaml`, `agents.yaml`, `contract-checklist.yaml`
- 3 JSON schemas in `schemas/`:
  `harnessxp.schema.json`, `tasks.schema.json`,
  `agents.schema.json`
- 10 docs in `docs/`:
  `quickstart.md`, `architecture.md`, `state-machine.md`,
  `commands.md`, `scripts.md`, `comparison.md`,
  `why-not-openspec.md`, `troubleshooting.md`, `agents.md`,
  `legacy-migration.md`
- Phantom-merge guard in `merge-all.sh` (4 lines of bash that
  save you from shipping stale code)
- 4 CLI tools in `bin/`:
  `init`, `install`, `sanitize`, `lint`
- 3-repo demo in `examples/multi-repo-demo/`
- Bilingual READMEs (English + Chinese)
- GitHub workflows, issue templates, PR template,
  CONTRIBUTING, CODE_OF_CONDUCT

### Changed
- **All 7 slash commands now have YAML frontmatter** (`description`,
  `argument-hint`, `allowed-tools`). Restores Claude Code menu hints
  and tool guardrails.
- **`/plan` now mandates the umbrella reviewer task** (`<FEATURE>-<N+1>`)
  as the last entry in `tasks.yaml`. The reviewer runs after all
  worker handoffs land, in a single pass, writing one verdict file
  per worker task. `launch-agents.sh` and `create-worktrees.sh`
  recognize the umbrella task's `branch: null` / `worktree: null`
  and skip worktree creation.
- **`/review` is now the fallback review path.** Used for old-style
  plans (no umbrella task), hotfix re-review, and manual review.
  Normal plans run the umbrella task automatically.
- **`/hotfix` is now a retrospective** (`<TASK-ID> <app-repo>
  <commit-sha> [-y]`). Takes an already-committed fix on a business
  repo's default branch and backfills the full audit trail
  (task spec + handoff + review + registry → MERGED). Default does
  not push; user must explicitly push.
- **File-naming rule documented** in `/merge` and the architect
  prompt: review / handoff files are always `<TASK-ID>.md`, no
  owner suffix. Owner info lives in the file body's `## Owner`
  section.
- **Agent subagent invocations are now explicit** in `/spec`,
  `/plan`, `/swarm`, `/review`, `/hotfix`: each command shows the
  full input contract (spec全文, plan-template, HarnessXP.yml,
  current registry) that the subagent receives.
- **`/swarm` documents umbrella reviewer dispatch** in step 8
  (the master controller dispatches it; `launch-agents.sh` only
  launches worker tasks).
