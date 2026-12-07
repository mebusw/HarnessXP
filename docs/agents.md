# Agent roles reference

> The 6 agent roles that ship with HarnessXP. Each one is a
> markdown file under `.claude/agents/`. Edit them to fit your
> team. This document summarizes the role, the boundary, and
> the typical failure modes.

---

## 1. `architect`

**Owns**: `.openspec/shared/`, `.openspec/specs/`,
`.openspec/registry/tasks.yaml`, `.openspec/tasks/`,
`.openspec/registry/contract-checklist.yaml`

**Does not own**: any business repo, any handoff, any review

**Modes**:
- `spec` — turns a brief into `spec.md`
- `plan` — slices `spec.md` into N tasks across repos
- `contract` — edits `shared/` files

**Iron rule**: sole-owner of `shared/`. Two writers race; one
writer + N readers is correct.

See `.claude/agents/architect.md`.

---

## 2. `backend-coder`

**Owns**: the files in the task's "Allowed files" list, the
worker's worktree, the worker's handoff

**Does not own**: `shared/`, any other business repo, the
orchestrator, the task's own `status:` field

**The 7 steps** (cd, cat task, read shared, write code, run
test, write handoff, commit + push). Same for web and mobile.

**Failure modes**:
- Test command fails after 3 retries → handoff `BLOCKED_ON_BUG`, exit
- Shared contract shape doesn't match → handoff `## Risks`, exit
- "Allowed files" is empty → reject the task, exit

See `.claude/agents/backend-coder.md`.

---

## 3. `web-coder`

**Same as backend-coder, with these adds**:
- Don't pull in a new dependency without listing it
- Don't change the design system (colors, spacing)
- Don't skip the type check (`tsc --noEmit`)
- If the task changes visible UI, include a screenshot or text
  dump of the rendered state

**Failure modes** (in addition to backend's):
- `tsc` fails on a file you didn't touch → pre-existing,
  `## Risks`, continue
- Need to add a new env var → `## Risks: needs <VAR>`, exit

See `.claude/agents/web-coder.md`.

---

## 4. `mobile-coder`

**Same as backend-coder, with these adds**:
- Don't change Gradle / Podfile / pubspec.yaml without
  listing it
- Don't bump the SDK version
- Don't add a new platform channel (Flutter) or native
  module (RN) without architect sign-off
- Don't skip the analyzer (`flutter analyze` / `swift build`
  / `gradle assemble`)
- Don't commit `build/` / `.dart_tool/` / `Pods/`

**Test evidence** (paste last 20 lines of the test output):
- `flutter test --reporter expanded`
- `xcodebuild test ...`
- `./gradlew test`
- `npm test -- --watchAll=false`

See `.claude/agents/mobile-coder.md`.

---

## 5. `docs-writer`

**Owns**: the docs repo, the worker's worktree, the worker's
handoff

**Does not own**: API reference source (code repos generate
it), `shared/`, other business repos

**Adds**:
- Don't promise features that don't exist (use "planned")
- Match the audience (end-user / admin / developer voice)
- Every code example must actually work
- Link, don't paste
- Update the TOC / sidebar / nav if you add a page

**When the task is "API reference"**: read the backend's
controller / handler, extract params / response / errors, write
the page. Cite file paths.

See `.claude/agents/docs-writer.md`.

---

## 6. `reviewer`

**Owns**: `.openspec/reviews/<FEATURE>/<TASK-ID>.md`, plus the
`status:` field of the tasks it reviewed (`IN_PROGRESS` →
`REVIEWED` on approval, back to `IN_PROGRESS` on
`REQUEST_CHANGES`)

**Does not own**: the worker's code, any status outside its
review batch, any other repo

**The 6-point checklist**:
1. File boundary (only "Allowed files" touched)
2. Shared contract conformance (matches `shared/`)
3. Verification command (output is success)
4. Tests added (for new behavior)
5. Don't-do list (no new deps, no SDK bumps, no force-push,
   no secrets)
6. Handoff quality (has all 4 sections)

**Verdict**: `APPROVED` | `REQUEST_CHANGES` |
`APPROVED_WITH_FOLLOWUPS`. The first `**Verdict**:` line is
what `merge-all.sh` greps for.

**Self-review guard**: cannot review a task you wrote. The
launch contract records `owner` in the handoff; reviewer
refuses if `owner: reviewer`.

**Calibration**: target 80% first-pass approval, <10% rework.

See `.claude/agents/reviewer.md`.

---

## Custom agents

You can add custom agents by:
1. Writing `.claude/agents/<name>.md` (the system prompt)
2. Appending the agent to `.openspec/registry/agents.yaml`:
   ```yaml
   - name: ml-engineer
     prompt: .claude/agents/ml-engineer.md
     description: Trains and ships ML models.
   ```
3. Using the new agent as a task's `owner:` in
   `tasks.yaml`

Common custom agents teams add:
- `security-reviewer` — has a different verdict format, halts
  all merges on a SECURITY_ISSUE verdict
- `data-engineer` — owns dbt / Airflow / Spark repos
- `infra-coder` — owns Terraform / Helm
- `i18n-writer` — owns locale files

The framework doesn't care what the agent does, as long as:
- It has a system prompt
- It writes to its handoff file
- It respects the cross-repo write boundary
- It doesn't self-assign MERGED verdicts (that's the reviewer's
  job)
