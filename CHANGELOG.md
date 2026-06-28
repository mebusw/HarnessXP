# Changelog

All notable changes to HarnessSpec are documented here. The
format is based on [Keep a Changelog](https://keepachangelog.com/),
and this project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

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
  full input contract (spec全文, plan-template, harnessspec.yml,
  current registry) that the subagent receives.
- **`/swarm` documents umbrella task auto-dispatch** in step 8.

### Added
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
  `harnessspec.schema.json`, `tasks.schema.json`,
  `agents.schema.json`
- 9 docs in `docs/`:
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

## [0.1.0] - 2026-06-28

### Added
- Initial open-source release of HarnessSpec.
- A multi-repo Spec-Driven Development harness for multi-agent
  AI coding. One source of truth, N independent repos, M
  coordinated agents.
