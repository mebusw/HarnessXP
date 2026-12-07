# Why not just use OpenSpec?

> A direct comparison, written for the engineer who's already
> using OpenSpec and wondering what HarnessXP adds. The
> short version: HarnessXP is OpenSpec + multi-repo
> coordination + a phantom-merge guard.

---

## What OpenSpec gives you

OpenSpec is excellent. For a single repo, it has:
- A 4-state change proposal lifecycle (proposed → approved →
  applied → archived)
- Strong spec archives (every change is a timestamped file)
- A consistent `/spec` / `/plan` / `/apply` flow
- A focus on spec discipline that is rare in AI coding tools

If you have 1 repo, use OpenSpec. It's battle-tested, the
docs are good, and the spec archive is genuinely useful.

---

## What OpenSpec doesn't give you

Multi-repo coordination. Specifically:

1. **No cross-repo source of truth.** OpenSpec's spec lives
   inside the repo it describes. If 3 repos share an API, you
   have 3 specs, and they race.
2. **No release order.** OpenSpec applies changes one repo at
   a time, with no concept of "this repo's change must land
   before that repo's change."
3. **No phantom-merge guard.** `openspec apply` doesn't re-
   verify that the merge actually committed.
4. **No agent specialization.** OpenSpec has one generic
   agent. The backend agent and the mobile agent get the same
   system prompt.
5. **No macOS bash 3.2 compat.** OpenSpec's scripts use bash
   4+ features and break on default macOS shells.

These are the 5 things HarnessXP adds. If you don't need
any of them, OpenSpec is the right choice.

---

## The cross-repo source of truth

This is the single biggest difference. In OpenSpec:

```
backend/
├── openspec/
│   └── specs/
│       └── auth.yaml         ← spec lives here
└── src/auth.ts

web/
└── (no spec; web dev reads the backend's source code)
```

When the backend agent changes the auth contract, the web
agent has to either:
- Read the backend's source code (slow, error-prone)
- Be told by a human (creates a coordination tax)
- Use OpenSpec's archive view (only sees the backend's
  changes, not the corresponding frontend changes)

In HarnessXP:

```
orchestrator/
└── .openspec/
    ├── shared/
    │   └── auth.yaml         ← single source of truth
    └── specs/USER_AUTH/
        ├── spec.md
        └── plan.md

backend/
└── shared → ../../../orchestrator/.openspec/shared

web/
└── shared → ../../../orchestrator/.openspec/shared
```

When the architect changes `auth.yaml`, both backend and web
agents `sync-shared.sh` and see the new shape. The contract
has **one writer** (the architect) and **N readers** (the
workers). Race-free.

---

## The release order

OpenSpec's apply step is per-repo. There's no concept of
"merge backend, then web, then docs, in that order." You
either:
- Apply all changes in one go (no order)
- Apply one at a time, manually coordinating

In HarnessXP, `release_order` in `HarnessXP.yml` makes the
order explicit. The `merge-all.sh` script walks the order, with
optional `release_blocker: true` + `RELEASE_GATE=1` halts between
repos. This is the **2nd** thing you discover you needed, after
you've shipped a frontend change before the backend change and
broken prod.

---

## The phantom-merge guard

This is the 3rd thing you discover you needed, and the most
embarrassing. `git merge --no-ff` can exit 0 even when the
target's HEAD has been reset. The branch tip is in the working
tree, the merge succeeds, the script logs success — but the
commit isn't in `default`. Next deploy ships stale code.

HarnessXP's `merge-all.sh` re-verifies with
`git merge-base --is-ancestor <feature-sha> <default-sha>`
after every merge. If the verification fails, the merge is
rolled back. This is 4 lines of bash. It will save you once
in the life of your project, and that one time pays for the
framework.

---

## The agent specialization

OpenSpec's agent prompt is generic. The same agent that writes
Go also writes React. This works for simple tasks. For complex
ones, the agent doesn't know that:
- Backend agents should not edit `shared/`
- Web agents should not pull in a new charting lib without
  asking
- Mobile agents should not bump the SDK version

HarnessXP has 6 specialized agents (architect, backend-coder,
web-coder, mobile-coder, docs-writer, reviewer) with explicit
"you may not do X" rules. The agents are smaller, more
disciplined, and produce more consistent output.

---

## The macOS compat thing

This is the unsexy reason. OpenSpec's scripts use bash 4
features. macOS still ships bash 3.2 (because Apple refuses
to switch to GPL v3). If you write scripts in bash 4 syntax
(`declare -A`, `mapfile`, etc.), they break on the laptops of
30% of your users.

HarnessXP's scripts work on bash 3.2. They've been tested on
the default macOS shell. The convention is: bash for control
flow, `python3 -c "..."` for YAML parsing. Ugly, but it works
everywhere.

---

## When to use which

| Situation | Use |
|---|---|
| 1 repo, no cross-cutting concerns | OpenSpec |
| 1 repo, complex internal contracts | OpenSpec |
| 2-3 repos, no shared contracts | OpenSpec per repo |
| 2+ repos with shared API surface | **HarnessXP** |
| 5+ repos with release coordination | **HarnessXP** + custom release-manager agent |
| 1 repo, regulated industry | OpenSpec + your ALM tool |

There's nothing wrong with using both: OpenSpec for the spec
discipline inside each repo, HarnessXP for the cross-repo
coordination. The two are complementary, not competing.

---

## A migration path: from OpenSpec to HarnessXP

If you already have OpenSpec in N repos and want to add
multi-repo coordination:

1. Pick one repo to be the orchestrator. Move its
   `openspec/specs/` to `.openspec/specs/`.
2. Move your shared contracts to that orchestrator's
   `.openspec/shared/`.
3. In each other repo, run `sync-shared.sh` to copy the
   orchestrator's `.openspec/shared/` into `shared/`.
4. Replace your apply flow with HarnessXP's `/swarm` +
   `/review` + `/merge`.
5. Keep OpenSpec's archive if you like it; it's a separate
   folder. The 4-state machine in HarnessXP is for tasks,
   not for proposals.

The two can coexist. Most teams run OpenSpec for the spec
discipline and HarnessXP for the cross-repo coordination.
