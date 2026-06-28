<!--
  Template: review.md
  Path:     .openspec/registry/reviews/<FEATURE>/<TASK-ID>.md
  Owner:    reviewer
  Invoked:  by /review <FEATURE>
  Read by:  merge-all.sh (greps **Verdict**: line), human
-->

# Review: <TASK-ID>

> **Feature**: <FEATURE>
> **Reviewer**: reviewer
> **Reviewed at**: <ISO timestamp>

**Verdict**: APPROVED | REQUEST_CHANGES | APPROVED_WITH_FOLLOWUPS

## Summary

<2-3 sentences: what this task did, and the headline judgment.>

## Checklist results

- File boundary: ✅ / ❌ <detail>
- Shared contract: ✅ / ❌ <detail>
- Verification: ✅ / ❌ <detail>
- Tests added: ✅ / ❌ <detail>
- Don't-do list: ✅ / ❌ <detail>
- Handoff quality: ✅ / ❌ <detail>

## Required changes (REQUEST_CHANGES only)

<Bullet per change. Cite `file:line` if possible. The worker will
re-run with this list appended to the task file.>

- <change>
- <change>

## Suggested follow-ups (APPROVED_WITH_FOLLOWUPS only)

<Non-blocking. Tracked in this file, not the state machine.>

- <follow-up>

## Nitpicks

<Style / naming / comment nits. Non-blocking.>

- <nit>
