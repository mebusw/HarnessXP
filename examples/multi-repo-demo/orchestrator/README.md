# Orchestrator for the multi-repo demo

This is the **orchestrator repo** for the 3-repo demo. It owns
the spec, the plan, the tasks registry, and the shared
contracts.

## Layout

```
orchestrator/
├── HarnessXP.yml          # lists the 3 business repos
├── .openspec/
│   ├── shared/
│   │   └── openapi.yaml     # the source of truth
│   ├── specs/
│   │   └── TASK_DEMO/       # the demo feature
│   │       ├── spec.md
│   │       └── plan.md
│   ├── tasks/
│   │   └── TASK_DEMO/       # per-task briefs
│   ├── registry/
│   │   ├── tasks.yaml       # state machine
│   │   └── agents.yaml      # agent registry
│   └── CLAUDE.md            # the cross-repo constitution
└── CLAUDE.md
```

The `.claude/` and `.openspec/swarm/` folders are NOT here in
the demo. In a real project, you would `cp -r` the
`src/.openspec/` and `src/.claude/` from the framework into
this orchestrator. The demo skips that to keep the example
small.

## Try it

The 3 business repos (backend, web, mobile) are siblings of
this orchestrator. To run the full demo, first copy the
framework into this orchestrator (the swarm scripts resolve
the orchestrator from their own location, so running the
framework's copies directly would act on the wrong tree):

```bash
# 0. From this orchestrator dir, install the framework
cp -r ../../../src/.openspec .
cp -r ../../../src/.claude .

# 1. Set up the 3 business repos
(cd ../backend && npm install && npm start) &
(cd ../web && npm install && npm run dev) &
(cd ../mobile && flutter pub get && flutter run) &

# 2. From this orchestrator dir, sync shared contracts
bash .openspec/swarm/sync-shared.sh all

# 3. Run a sample feature
claude
> /spec TASK_DEMO
> /plan TASK_DEMO
> /swarm TASK_DEMO
> /review TASK_DEMO
> /merge TASK_DEMO
```
