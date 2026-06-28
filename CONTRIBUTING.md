# Contributing to HarnessSpec

> Thanks for being here. This document is short on purpose.

---

## TL;DR

1. Open a Discussion first for non-trivial changes.
2. Fork, branch, PR.
3. Run `bin/sanitize` and `bin/lint` before committing.
4. Update `CHANGELOG.md` under `## [Unreleased]`.
5. Wait for review.

---

## When to open a Discussion first

If your change touches any of these, **open a Discussion before
writing code**:

- The 4-state machine (new states, new transitions, or changing
  who owns a transition)
- The cross-repo write boundary (loosening or tightening)
- A new agent role that has a different scope
- A new script that replaces or duplicates an existing one
- The shared contract format

These are load-bearing. We'd rather agree on direction than
reject a finished PR. A 30-minute discussion saves a 3-day PR.

For everything else (typos, new docs, new examples, bug
fixes), a PR is fine.

---

## Local setup

```bash
git clone https://github.com/harnessspec/harnessspec.git
cd harnessspec
# you can read the source without Claude Code, but to test the
# agents you need it: https://claude.com/claude-code
```

The framework repo is a working orchestrator. The
`examples/multi-repo-demo/` is a 3-repo playground you can
exercise end-to-end.

---

## Making a change

1. Branch from `main`:
   ```bash
   git checkout -b fix/<short-slug>
   # or feat/, refactor/, docs/
   ```

2. Make the change. Keep commits small and focused.

3. Before committing, run:
   ```bash
   bash bin/sanitize        # check for accidentally-pasted secrets
   bash bin/lint            # validate config + structure
   bash -n src/.openspec/swarm/<file>.sh   # if you touched a script
   ```

4. Update the relevant doc in `docs/`. If you change a script,
   update `docs/scripts.md`. If you add an agent, update
   `docs/agents.md`. If you add a command, update
   `docs/commands.md`.

5. Add a CHANGELOG entry:
   ```markdown
   ## [Unreleased]

   ### Added
   - <your change> (#<PR number>)
   ```

6. Open the PR. Use the template.

---

## Style

- **Bash**: bash 3.2 syntax. No `declare -A`, no `mapfile`. Use
  `python3 -c "..."` for YAML parsing.
- **Markdown**: sentence case for headings, code blocks for
  commands, one blank line before and after.
- **YAML**: 2-space indent, no tabs.
- **Agent prompts**: third person, "you do X" not "I do X".
  Each prompt should have a "What you never do" section.

Don't agonize over style. PRs that fix the style are welcome.

---

## What we will and won't accept

We will:
- Bug fixes, with or without tests
- New docs, new examples, new translations
- New agent roles that fit the existing boundary
- Performance improvements with a benchmark

We will discuss before accepting:
- Changes to the state machine
- Changes to the write boundary
- New mandatory scripts
- Removal of an existing feature

We will probably reject:
- New dependencies (we aim for `python3` + `bash` + `git` only)
- A SaaS integration (the framework is local-first)
- Anything that breaks bash 3.2

---

## Releasing

The maintainer handles releases. The flow is:
1. Bump version in `src/.openspec/CLAUDE.md` and
   `package.json` (if any)
2. Move `## [Unreleased]` to `## [X.Y.Z] - YYYY-MM-DD` in
   `CHANGELOG.md`
3. Tag `vX.Y.Z`
4. Announce in Discussions

You don't need to do this for your PR.

---

## Code of Conduct

See [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md). TL;DR: be
excellent to each other. The framework is for engineers under
pressure; the discussion should not be.
