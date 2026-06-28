# Comment replies: prepared responses for likely pushback

> Use these when the same question comes up multiple times. They
> are honest answers, not marketing. If a question doesn't fit
> one of these, write a real response.

---

## "Why not just use OpenSpec / spec-kit?"

Honest answer: for a single repo, OpenSpec is excellent. Use it.

HarnessSpec's contribution is multi-repo coordination. Three things
it adds that OpenSpec doesn't have:

1. **A single source of truth for cross-repo contracts.** OpenSpec's
   spec lives in the repo it describes; if 3 repos share an API, you
   have 3 racing specs. HarnessSpec puts the contract in the
   orchestrator's `.openspec/shared/` and symlinks it into every
   consumer.
2. **A release order.** `release_order` in `harnessspec.yml` makes
   "merge backend first, then web, then mobile" explicit. OpenSpec
   has no concept of cross-repo merge ordering.
3. **A phantom-merge guard.** `git merge --no-ff` can exit 0 even
   when the merge target's HEAD has been reset. HarnessSpec's
   `merge-all.sh` re-verifies with `git merge-base --is-ancestor`
   after every merge. This is 4 lines of bash; it will save you
   once in the life of your project, and that one time pays for
   the framework.

There's a `docs/why-not-openspec.md` in the repo with the long
form. We're not anti-OpenSpec; we use its ideas. The two can
coexist (OpenSpec for the spec discipline inside each repo,
HarnessSpec for the cross-repo coordination).

---

## "How is this different from LangChain / CrewAI / AutoGen?"

Different layer. LangChain / CrewAI / AutoGen are **agent
orchestration frameworks** — they help you build a multi-agent
system. HarnessSpec is an **engineering process harness** — it
helps you ship multi-agent output across N git repos without
drift, phantom merges, or lost state.

You can use LangChain agents inside a HarnessSpec-managed repo.
They're orthogonal. The question LangChain answers is "how do my
agents talk to each other in-process?" The question HarnessSpec
answers is "how do my agents' commits land in the right repos in
the right order without breaking the contract?"

If you have 1 repo, you don't need HarnessSpec. If you have 2+
repos with shared contracts, LangChain doesn't help.

---

## "Why bash + python instead of pure python / pure go?"

macOS still ships bash 3.2. If you write the scripts in pure bash
4, they break on the laptops of ~30% of your users. We learned
this the hard way.

Pure python would work, but you'd lose the ability to chain
`git`, `gh`, and the user's existing shell pipeline naturally.
Pure go would mean distributing a binary, which is friction.

The compromise: bash for control flow (with a strict no-bash-4
rule), `python3 -c "..."` for YAML parsing and string
manipulation. It's ugly, but it works on every machine that has
`git` installed.

---

## "What about CI? Does HarnessSpec run tests?"

No. Each of your business repos has its own CI. HarnessSpec
doesn't replace it; it runs alongside it.

What HarnessSpec does add: an optional `build_check` per repo in
`harnessspec.yml`. After a merge, if the repo declares
`build_check: npm test`, the merge orchestrator runs that
command and halts on failure. This is a post-merge check, not a
replacement for your CI.

In practice: CI runs on every PR. `build_check` is the safety net
for "the merge succeeded but the target branch was red."

---

## "How do you handle secrets? API keys?"

Three layers:

1. **`.gitignore` excludes `.env`, `*.pem`, `*.key`, and other
   secret patterns.** Standard.
2. **`bin/sanitize` scans the framework's own files** for
   accidentally-pasted secrets. CI runs it on every PR.
3. **The reviewer agent's checklist includes "no secrets in the
   diff"** — `git diff main..HEAD | grep -E '(api_key|secret|
   token|password)\s*=\s*"[^"]{8,}"'`. If a worker commits a
   secret, the review rejects.

This is the same defense-in-depth as any other project. The
framework doesn't add new secret-management primitives; it
inherits yours.

---

## "What about 5+ repos? Does this scale?"

Yes, with one caveat. `release_order` becomes important at
3+ repos — at 5+ repos, you probably want a custom
`release-manager` agent that watches the orchestrator's state
and decides "OK, backend is merged and tested, time to merge
the 4 consumers."

The 4-state machine still works at N. The scripts still work at
N. What scales less well is the human review of every agent's
handoff — at 20 tasks across 5 repos, the human becomes the
bottleneck. The fix is more specialized agents (e.g. a
`security-reviewer` that only reviews auth changes) and tighter
`Allowed files` lists.

There's no fundamental limit. The framework has been used with
8 repos and 100+ tasks in a quarter. Beyond that, you'd want
multiple orchestrators (one per product line), each managing
its own N repos.

---

## "Is the multi-agent thing really different from one agent per repo?"

Yes, in two ways:

1. **Shared state.** All agents read from the same `tasks.yaml`
   and write to the same `shared/`. A change in the contract by
   the architect is visible to all consumers immediately (after
   `sync-shared.sh`). One agent per repo, in isolation, can't
   see this.
2. **Coordinated release order.** A single repo agent merges
   when it's done. A multi-agent system waits for the release
   order — the backend's contract change must land first, then
   the consumers can merge on top. This is the "release
   coordination" row in the comparison table; it's the hardest
   thing to add later.

If you only have 1 repo, you don't need multi-agent. If you
have 2+ repos, you can simulate the multi-agent thing with N
Claude Code instances talking over Slack, but you'll lose the
state machine and the release order.

---

## "Why MIT?"

Three reasons:

1. **The framework should outlive any one vendor.** If Anthropic
   disappears tomorrow, the code is still useful.
2. **The consulting is the business, not the framework.** See
   the README's "Commercial support" section.
3. **MIT is what serious engineering tools use.** PostgreSQL,
   Redis, nginx, React, Kubernetes. The pattern is well-known.

If you want to use HarnessSpec in a closed-source product, you
can. If you want to fork it and rebrand it, you can. We'd
appreciate a heads-up in Discussions, but it's not required.

---

## "What if I want to add my own agent role?"

Add a system prompt at `.claude/agents/<name>.md` (see the
existing 6 for the format) and append the agent to
`.openspec/registry/agents.yaml`:

```yaml
- name: ml-engineer
  prompt: .claude/agents/ml-engineer.md
  description: Trains and ships ML models.
```

Then use it as a task's `owner:` in `tasks.yaml`. The
`launch-agents.sh` script will pick it up.

The only constraints are the cross-repo write boundary and the
handoff convention. Beyond that, an agent can do whatever it
wants.

---

## "How do I migrate from my current setup?"

See `docs/legacy-migration.md`. The 6 iron rules. The short
version: it takes 14 days; don't try to skip the contract
audit; the first FEATURE after adoption should be "fill the
gaps from the audit", not a new product feature.

If your team is small (≤ 3 engineers) and you've never run a
multi-agent system before, expect the first month to be slower
than your current setup. The framework pays off when you have
3+ features in flight at the same time, which is when
"which repos have unreleased work for feature X?" stops being
answerable by Slack.
