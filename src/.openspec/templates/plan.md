<!--
  Template: plan.md
  Path:     .openspec/specs/<FEATURE>/plan.md
  Owner:    architect (mode: plan)
  Invoked:  /plan <FEATURE>
-->

# <FEATURE>: plan

> **Status**: DRAFT | REVIEWED | SIGNED_OFF
> **Author**: <architect>
> **Last updated**: <YYYY-MM-DD>
> **Spec**: [./spec.md](./spec.md)

---

## Slicing rationale

<Why these N slices, not more, not fewer. The single most
important section — a reader who only reads this should understand
the shape of the work.>

<2-3 paragraphs. Reference the functional requirements from the
spec by ID (FR-1, FR-2, ...).>

## Release order

<The merge order. This MUST be the same as `release_order` in
`harnessspec.yml` for this FEATURE.>

1. **<TASK-ID>** in `<repo>` — <one-line summary>
   - Touches FR-1, FR-2
   - Modifies shared contract: yes/no
2. **<TASK-ID>** in `<repo>` — <one-line summary>
   - Depends on: <TASK-ID from step 1>
3. ...

**Why this order**:
- Contract changes (openapi.yaml, types.ts) go first
- Backend code second (consumers depend on it)
- Web / mobile consumers third
- Docs last (they describe what was actually shipped)

## Risk register

<Anything that could blow up during merge. Be specific.>

| Risk | Likelihood | Mitigation |
|---|---|---|
| <risk> | low/med/high | <mitigation> |
| <risk> | low/med/high | <mitigation> |

## Tasks (summary)

<Mirrors `tasks.yaml`, but in human-readable form.>

### <TASK-ID>: <title>

- **Repo**: <name>
- **Owner**: <agent>
- **Depends on**: <list>
- **Allowed files**: <count> files
- **Estimated effort**: S / M / L

## Open questions for the human

<Anything the architect can't decide alone.>

- <question>
