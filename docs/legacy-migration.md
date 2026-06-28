# Legacy migration: adopting HarnessSpec on existing code

> You have N business repos with working code. You want to put
> HarnessSpec on top. This is the most common adoption path and
> the most failure-prone. The 6 iron rules below are the ones
> we wish we'd known before we tried.

---

## The 6 iron rules

These are non-negotiable. Skip any one and you will spend
the next quarter untangling it.

1. **Freeze the baseline.** Use `/goal` to pin "what exists" vs
   "what's new."
2. **Reverse-engineer the contract.** `openapi.yaml` is derived
   from real routes, not from requirements docs.
3. **Sole-owner shared contracts.** `shared/` has one writer
   (architect). Everyone else syncs.
4. **Route ≠ implemented.** A route in `index.js` doesn't mean
   a model method exists. Audit the model layer.
5. **Tag the boundaries.** Use OpenAPI `tags` and description
   to mark "do not touch" — much harder to ignore than
   CLAUDE.md.
6. **Always do coverage audit.** Specs aren't done until you've
   checked every requirement maps to a spec.

Each rule has a "what to do" section below.

---

## Rule 1: Freeze the baseline

**The trap**: you start using HarnessSpec, and within a week
two "trivial" PRs land directly on `main` because the
orchestrator wasn't watching them. Now the baseline is unclear
and the orchestrator's view of the world is wrong.

**What to do**:
1. Before the first `/plan`, run `/goal` to mark every repo's
   `main` as "the baseline". This is a regular git tag:
   ```bash
   cd <repo>
   git tag baseline-pre-harnessspec
   git push --tags
   ```
2. From this point on, **every change goes through a
   HarnessSpec-managed branch**. Direct commits to `main`
   are off-limits.
3. If a hotfix is needed, use `/hotfix` — it skips the spec
   chain but still goes through the merge orchestrator.
4. The `baseline-pre-harnessspec` tag stays forever. It's the
   reference point for "what was there before".

The /goal command is intentionally not a script — it's a
human-only discipline. The framework can't enforce it because
the framework doesn't know which commits were "before".

---

## Rule 2: Reverse-engineer the contract

**The trap**: you write `openapi.yaml` from the requirements
doc. The requirements doc says the response is "user object".
The actual response is `{user: {id, name, avatar_url},
session: {token, expires_at}}`. Now your spec is wrong and
every consumer agent will be wrong too.

**What to do**:
1. **Inventory every route** in every service repo. List:
   method, path, request shape, response shape, status codes,
   auth requirements.
2. **Derive `openapi.yaml` from the routes**, not from the
   requirements. The source of truth is the code.
3. For each route, find a test (or write one) that captures
   the actual response shape. The test IS the spec.
4. Use a tool like `swagger-cli bundle` or
   `nestjs-swagger` / `flasgger` / `springdoc` to auto-generate
   from code annotations, where possible. Manual YAML is fine
   but error-prone.
5. **The first PR for the orchestrator** is "this openapi.yaml
   file, derived from the codebase, no behavior change." Get
   it reviewed by the team. It becomes the source of truth.

The reverse-engineering step takes a week. Resist the urge to
skip it. The cost of skipping is "every consumer agent's
handoff has `## Risks: contract drift`", and the cost of that
is redoing every consumer agent's task.

---

## Rule 3: Sole-owner shared contracts

**The trap**: backend agent updates `openapi.yaml` in the
backend repo; web agent updates `types.ts` in the web repo.
Now the orchestrator's `shared/` is out of sync, and the
backend's view of the contract is also the web's view. Race
city.

**What to do**:
1. **There is exactly one writer of `shared/`.** That's the
   architect agent. No one else.
2. Every other agent (backend, web, mobile) **reads** from
   `shared/` via `sync-shared.sh`. They do not edit.
3. If a backend agent discovers a contract bug, it does **not**
   fix the contract. It writes `## Risks: contract bug in
   <field>` in the handoff and exits. The architect picks it
   up.
4. The `shared/` symlink in each business repo is **read-only**
   for the workers. (We don't enforce this in git; we enforce
   it in the agent system prompts.)
5. The first time a worker touches `shared/`, the reviewer
   rejects with "scope creep: shared/" and the worker is
   re-dispatched. The cost of one rejected handoff is much
   less than the cost of contract drift.

This rule is enforced by convention, not code. The convention
holds because (a) the architect's system prompt says "you are
the only writer", (b) every worker's system prompt says "you
do not edit shared/", and (c) the reviewer's checklist has
"file boundary: only Allowed files" as the first item.

---

## Rule 4: Route ≠ implemented

**The trap**: you read `index.js` and see
`app.post('/api/users', createUser)`. You assume the createUser
function exists and works. The `createUser` function is a
stub that returns `res.json({})`. Your orchestrator says
"the API has a create user endpoint" and ships a UI for it
that fails in production.

**What to do**:
1. For every route in `openapi.yaml`, **find the handler** in
   the source code.
2. For every handler, **trace it to the model layer**. The
   handler might be 3 lines that just call `userService.create`,
   which is the actual implementation. The implementation is
   what matters.
3. For each model method, check: is it actually wired up? Does
   it have a test? Does it actually do what its name says?
4. The `contract-checklist.yaml` is the right place to record
   this. For each shared/ file, list the routes / fields and
   their verification status:
   ```yaml
   - file: shared/openapi.yaml
     routes:
       - path: /api/users
         method: POST
         handler: src/routes/users.ts:createUser
         model: src/models/user.ts:User.create
         verified: true
         verified_by: TEST-123
   ```
5. The "verified: false" entries are the gaps. Those gaps
   become tasks in the first FEATURE: "implement the missing
   handlers / model methods."

This audit is a 2-3 day exercise. It's the most important
adoption step. The first FEATURE after HarnessSpec adoption
should be "fill the gaps from the contract audit", not a
new feature. Otherwise the new feature ships on top of stubs.

---

## Rule 5: Tag the boundaries

**The trap**: a web agent decides the legacy `Button.tsx`
"looks bad" and refactors it. Now the visual regression test
fails and the user is unhappy. The agent's reasoning: "the
code was ugly." The framework's reasoning: that wasn't in
your "Allowed files".

**What to do**:
1. Use OpenAPI `tags` to mark groups of routes as
   "do not touch":
   ```yaml
   tags:
     - name: legacy
       description: |
         DO NOT MODIFY. These routes are pinned to the
         pre-HarnessSpec baseline. New work goes in
         the v2 tag group. See docs/legacy-migration.md
         rule 5.
   ```
2. The same idea applies to UI: use Storybook tags, or a
   `// @legacy` comment convention, to mark components that
   should not be refactored.
3. The agent system prompts should include a "do not refactor
   code outside your task" rule. The reviewer's checklist
   should include "no opportunistic refactoring".
4. After a quarter of stable HarnessSpec operation, the legacy
   tags can be removed one by one. Until then, they are
   load-bearing.

The reason tags work better than CLAUDE.md: they're
machine-readable. An agent reading `openapi.yaml` sees the
`legacy` tag and parses it. An agent reading CLAUDE.md
sees "be careful with legacy code" and may not parse it.

---

## Rule 6: Always do coverage audit

**The trap**: you write a spec with 12 functional
requirements. The plan slices them into 8 tasks. You merge all
8. The spec says "user can reset password via email" but no
task implements the reset endpoint. The spec is signed off but
the feature is incomplete.

**What to do**:
1. After `/plan <FEATURE>`, before `/swarm <FEATURE>`, do a
   coverage check:
   ```bash
   # For each FR-N in spec.md, is there a TASK-ID that
   # implements it? Print the gaps.
   python3 -c "
   import re, pathlib
   spec = pathlib.Path('.openspec/specs/<FEATURE>/spec.md').read_text()
   frs = re.findall(r'^(\\d+)\\.\\s\\*\\*FR-(\\d+)\\*\\*', spec, re.M)
   plan = pathlib.Path('.openspec/registry/tasks.yaml').read_text()
   for n, fid in frs:
       if f'FR-{fid}' not in plan:
           print(f'  ⚠ FR-{fid} not referenced in any task')
   "
   ```
2. The audit should be a script in your CI. It's 20 lines of
   python. It runs on every PR to the orchestrator.
3. If a FR is genuinely out of scope, **delete it from
   spec.md**. Don't leave it as "we'll get to it later".
4. If a FR is implicitly covered (e.g. a task implements FR-1
   and FR-2 together), update the task file to mention both
   FRs explicitly. The audit looks for the FR string, not for
   the right number of tasks.

This is the rule teams most often skip, and the one that
catches them at the worst time. The coverage audit is 30
lines of code. It will save you from a "wait, where's the
password reset?" demo.

---

## The migration sequence

Putting it all together, the order is:

1. **Day 1-2**: Initialize the orchestrator with `bin/init`.
   Generate `CLAUDE.md` in each business repo. Add the
   `baseline-pre-harnessspec` tag.
2. **Day 3-7**: Contract audit. Inventory routes, derive
   `openapi.yaml`, fill `contract-checklist.yaml` with
   verification status. **No new code yet.**
3. **Day 8-9**: Tag the legacy routes (OpenAPI `legacy` tag,
   `// @legacy` comments). Update the agents' system prompts
   to mention the boundary.
4. **Day 10-14**: Fill the gaps. The first FEATURE is
   "implement the missing handlers / model methods" — every
   `verified: false` route gets a task. No new product
   features yet.
5. **Day 15+**: Real features. New product work goes through
   the full spec → plan → swarm → review → merge chain.

The first 14 days feel slow. The 15th day feels fast. The
discipline from days 1-14 is what makes the 15th day safe.

---

## What the migration is NOT

- **It's not a rewrite.** HarnessSpec wraps your existing
  repos. You don't fork them. You don't re-architect them.
  The `baseline-pre-harnessspec` tag marks what was there
  before; everything after that tag is HarnessSpec-managed.
- **It's not a freeze on new features.** You can ship new
  product features in parallel with the migration. The
  migration is "wrap the existing repos"; the new features
  are "add new work via the wrapped repos." Both can happen
  at the same time, as long as new product features don't
  touch the legacy gaps.
- **It's not a one-time event.** The contract audit is a
  one-time event. The 6 iron rules are forever. The legacy
  tags get removed as the legacy code is rewritten. But
  "freeze the baseline" and "sole-owner shared" are permanent
  disciplines.

---

## What if the migration stalls?

Common reasons:
- The contract audit reveals more gaps than expected. Re-
  scope the first FEATURE. "Fill the gaps" should be 4-6
  tasks, not 40.
- A business repo doesn't have tests. The contract audit
  can't verify the routes without tests. Add a /hotfix task
  for "add minimal test for <route>" before continuing.
- The team can't agree on the orchestrator's owner. Pick a
  tech lead. The orchestrator is just a git repo; one person
  has merge rights.
- An existing PR is mid-review when you adopt HarnessSpec.
  Finish the PR on the side branch, merge it manually, then
  start using HarnessSpec for the next feature.

The migration is reversible up to the point where you've
deleted the legacy tags. After that, removing HarnessSpec
means "merge the orchestrator into one of the business repos"
or "keep all the repos and stop using the orchestrator". Both
are possible; neither is fun.
