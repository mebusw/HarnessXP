# How HarnessSpec compares

> A pragmatic comparison with the alternatives. If you're
> trying to decide whether to use HarnessSpec, read this.

---

## TL;DR

| If you have... | Use | Why |
|---|---|---|
| 1 repo, no cross-cutting contracts | Claude Code native | Lowest overhead |
| 1 repo, complex internal contracts | OpenSpec / spec-kit | Strongest SDD discipline in a single repo |
| 2-3 repos, no shared contracts | SuperXP / hand-rolled | Cheaper than full HarnessSpec |
| 2+ repos with shared contracts | **HarnessSpec** | This is what we built |
| 5+ repos with release coordination | **HarnessSpec** + custom agents | Add a release manager agent |

The deciding question is always: **"do I have cross-repo
contracts that change during a feature?"** If yes, HarnessSpec.
If no, you're paying for overhead you don't need.

---

## vs. Claude Code native

Claude Code is a single-agent tool. `CLAUDE.md` is the spec; the
agent reads it, writes the code, done. For a single repo, this
is excellent.

**HarnessSpec is what you reach for when the "one repo" is
actually three.**

| | Claude Code | HarnessSpec |
|---|---|---|
| Spec location | `CLAUDE.md` | orchestrator's `.openspec/` |
| Multi-repo | manual | built-in |
| Cross-repo contract sync | n/a | `sync-shared.sh` |
| State machine | ad-hoc | 4-state, tool-owned |
| Release coordination | none | `release_order` + gates |
| Phantom-merge guard | n/a | built-in |
| Setup cost | 0 | 30 min for the first repo, 5 min per additional |

---

## vs. OpenSpec / spec-kit

OpenSpec is excellent for a single repo with a strong
Spec-Driven Development discipline. It has a 4-state machine,
change proposals, and rich spec archives.

**HarnessSpec's contribution is multi-repo coordination.** If
you have 1 repo, use OpenSpec. If you have 3 repos that need
to ship together, OpenSpec doesn't help — the contract is in
one repo, the consumers in two others, and OpenSpec has no
mechanism to keep them in sync.

| | OpenSpec | HarnessSpec |
|---|---|---|
| Repos | 1 | N |
| Spec archive | strong, time-indexed | flat (`.openspec/specs/<FEATURE>/`) |
| State machine | 4-state | 4-state, with phantom-merge guard |
| Cross-repo | none | built-in |
| Agent prompts | 1 generic | 6 specialized |
| Scripts | minimal | 6, all hardened for bash 3.2 |
| When to use | 1 repo, complex internal | 2+ repos, cross-repo contracts |

OpenSpec's archive model (every change is a versioned proposal)
is great for compliance-heavy orgs. HarnessSpec skips it
because cross-repo features tend to evolve fast and the
archive becomes noise.

---

## vs. SuperXP

SuperXP is "extreme programming with AI agents" — a light
methodology for single-agent workflows. It emphasizes TDD and
small PRs.

| | SuperXP | HarnessSpec |
|---|---|---|
| Repos | 1 | N |
| TDD discipline | strong | inherited from your CI |
| Multi-agent | n/a | built-in |
| Spec-driven | light | strict |
| Cost | low | medium |

If you have 1 repo and a strong TDD culture, SuperXP is great.
HarnessSpec adds multi-repo coordination on top of similar
disciplines.

---

## vs. hand-rolled (your own bash + git)

Most teams that hit the "3 repos, 1 contract" wall roll their
own. Common patterns:
- A shared `contracts.json` checked into each repo
- A Slack bot that pings on contract changes
- A manual release runbook

This works for a while. Then you hit:
- The phantom-merge case (the bot merged but the branch tip
  isn't in main)
- The "who's working on this?" question (the bot doesn't know)
- The "what was the state when the agent died?" question (no
  state machine)

HarnessSpec is the answer to all three, in 6 shell scripts and
~1500 lines of agent prompts.

The cost of hand-rolling: ~2 engineer-months to build the same
machinery, and the bugs you discover in month 3 (we know; we
built this in month 3 of our own hand-rolled system).

---

## vs. enterprise spec tools (Jama, Polarion, etc.)

These are heavyweight ALM tools. They have:
- Strict change-control workflows
- Audit trails
- Compliance hooks (FDA, FAA, etc.)

HarnessSpec is **not** an ALM tool. It does not have audit
trails beyond git history. If you're in a regulated industry
where every change needs sign-off from a human, the answer is
"run HarnessSpec, then export the handoffs to your ALM tool"
— not "use the ALM tool to drive HarnessSpec".

---

## The "is it overkill?" test

Ask yourself these 3 questions. If 2+ are yes, HarnessSpec is
worth it.

1. Do you have 2+ repos that share an API surface?
2. Have you ever shipped a frontend change that broke because
   the backend contract changed and you didn't know?
3. Have you ever had a "the merge script said it was merged"
   incident where the branch tip wasn't actually in main?

If only #2 is yes, you might be fine with a single Slack
channel for contract changes. If #1 and #2 are yes,
HarnessSpec. If #3 is also yes, you need it yesterday.

---

## Migration paths

### From Claude Code native

You can adopt HarnessSpec incrementally. Start with the
orchestrator repo and one business repo. Move other repos in
as features need them.

### From OpenSpec

Run OpenSpec in each repo, with `shared/` symlinked to the
orchestrator's `.openspec/shared/`. The 4-state machine is the
same; the agent prompts are different.

### From hand-rolled

Replace your bash scripts with the 6 in `.openspec/swarm/`.
Replace your agent prompts (if you have any) with the 6 in
`.claude/agents/`. The rest of your tooling stays.

### From nothing

`bin/init` scaffolds the whole thing. See
[`docs/quickstart.md`](quickstart.md).
