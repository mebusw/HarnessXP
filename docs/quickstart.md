# Quickstart: 5 minutes from `git clone` to first swarm

> You have N existing repos. You want to coordinate AI agents
> across them. This walks you through it.

---

## 0. Prerequisites

- macOS or Linux
- `git` ≥ 2.30
- `python3` ≥ 3.8 (for the YAML config files)
- `bash` ≥ 3.2 (any modern system; macOS ships with 3.2)
- [Claude Code](https://claude.com/claude-code) (for the agents;
  you can read this guide without it)

---

## 1. Clone the framework

```bash
git clone https://github.com/harnessspec/harnessspec.git
cd harnessspec
```

This repo is the framework. It is **not** your project. You will
copy parts of it into your project next.

---

## 2. Create a parent directory for your project

The orchestrator repo lives at the same level as your business
repos. The shape looks like:

```
~/work/
├── my-project/              ← orchestrator
│   ├── harnessspec.yml
│   ├── .openspec/
│   └── .claude/
├── my-project-backend/      ← business repo
├── my-project-web/          ← business repo
└── my-project-mobile/       ← business repo (if you have one)
```

```bash
mkdir ~/work/my-project
cd ~/work/my-project
```

(If your business repos are checked out elsewhere, just point the
init command at their paths.)

---

## 3. Run `bin/init`

```bash
~/work/harnessspec/bin/init \
  --name my-project \
  --repo backend:../my-project-backend:service:node \
  --repo web:../my-project-web:web:react \
  --repo mobile:../my-project-mobile:app:flutter
```

What this does:
- Creates `~/work/my-project/` as a git repo
- Copies `src/.openspec/` and `src/.claude/` into it
- Writes `harnessspec.yml` with the 3 repos declared
- Generates a `CLAUDE.md` in each business repo (so the agents
  know what to do there) — does this only if the path is local

The `--repo` flag takes 4 colon-separated fields:
`name:path:role:kind`

| Field   | Example                  | Meaning |
|---------|--------------------------|---------|
| name    | `backend`                | short ID, used in `tasks.yaml` |
| path    | `../my-project-backend`  | relative to the orchestrator |
| role    | `service`                | service / web / app / docs / ml / infra / library |
| kind    | `node`                   | stack hint, free-form |

---

## 4. Drop your shared contracts into the orchestrator

```bash
cd ~/work/my-project
mkdir -p .openspec/shared
cp ~/path/to/your/openapi.yaml .openspec/shared/
cp ~/path/to/your/types.ts .openspec/shared/
```

These are the **source of truth** for cross-repo types. The
orchestrator's architect owns them. Workers `sync-shared.sh` to
pull them into their own `shared/` symlink.

---

## 5. Sync to every business repo

```bash
bash .openspec/swarm/sync-shared.sh all
```

This creates a `shared/` symlink in each business repo (or copies
the files, depending on config) so workers can `import` from
`shared/` locally.

---

## 6. Start Claude Code and run the workflow

```bash
cd ~/work/my-project
claude
```

Inside Claude Code:

```
> /spec USER_AUTH
> /plan USER_AUTH
> /swarm USER_AUTH
> /review USER_AUTH
> /merge USER_AUTH
```

That's it. You now have N repos coordinated by one orchestrator,
with a 4-state machine, named-status files, and a release order.

---

## What each command does (one line)

| Command   | What happens |
|-----------|--------------|
| `/spec`   | Architect turns your brief into a testable `spec.md`. |
| `/plan`   | Architect slices the spec into N tasks across the repos. |
| `/swarm`  | Creates worktrees, dispatches subagents, waits for handoffs. |
| `/review` | Reviewer agent reads handoffs, runs verification, writes verdicts. |
| `/merge`  | Merges APPROVED tasks in `release_order`, with phantom-merge guard. |
| `/status` | Read-only summary of where every task is. |
| `/hotfix` | Skips the spec chain for true one-line prod fires. |

See [`docs/commands.md`](commands.md) for the full list and
[`docs/state-machine.md`](state-machine.md) for the 4-state model.

---

## What to read next

- [`docs/architecture.md`](architecture.md) — the topology and
  why each piece exists
- [`docs/legacy-migration.md`](legacy-migration.md) — if your
  business repos already have code (they do)
- [`docs/troubleshooting.md`](troubleshooting.md) — when
  something goes sideways
