<!--
  Template: handoff.md
  Path:     .openspec/handoff/<FEATURE>/<TASK-ID>.md
  Owner:    the worker (the agent that did the work)
  Invoked:  by the worker at the end of its 7-step flow
  Read by:  the reviewer, the merge orchestrator, the human
-->

# <TASK-ID>: handoff

> **Feature**: <FEATURE>
> **Owner**: <agent>
> **Repo**: <repo>
> **Branch**: <branch>
> **Status**: <READY_FOR_REVIEW | BLOCKED | BLOCKED_ON_BUG>

---

## Status: <one of the three above>

## What I did

<2-5 sentences summarizing the change.>

### Files touched

- `<path>` (+<N> / -<M>)
- `<path>` (+<N> / -<M>)

### Shared contract

<If the task involved `shared/`, describe what changed. Otherwise
write "no shared contract changes".>

## How to verify

<The exact command + the actual output (last 30 lines is enough).>

```bash
<command>
```

```
<output>
```

## Risks

<Anything the reviewer should know. Be honest — surprises here
are better than surprises in the merge.>

- <risk or "none">

## Open questions

<Anything the architect should clarify.>

- <question or "none">

---

<!--
  After MERGED, merge-all.sh appends:

  --- Merged at: <sha> ---
  Merged by: merge-all.sh
  Release order index: <N of M>
-->
