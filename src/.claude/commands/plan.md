---
description: 读 spec → 让 architect 写 plan + 拆 task + 更新 registry（含 app_repo 字段）+ 追加 umbrella reviewer task
argument-hint: "<FEATURE_ID>"
allowed-tools: Read, Write, Edit, Glob, Grep, Bash, TodoWrite, Agent
---

# /plan <FEATURE_ID>

把一个 spec 拆成可执行的 plan + tasks + registry 更新。
**不写业务代码。**

---

## 输入

- 必填参数 `<FEATURE_ID>`，例如 `USER_AUTH`、`PAYMENT`
- `.openspec/specs/<FEATURE_ID>/spec.md`（由 `/spec` 产生）
- `.openspec/templates/plan-template.md`、`task-template.md`
- 现有 `.openspec/registry/*.yaml`
- `HarnessXP.yml`（repo 列表 + `release_order`）

## 步骤

1. **读 spec**：`.openspec/specs/<FEATURE_ID>/spec.md`，不存在则报错并终止。
2. **检查既有产物**：
   - `.openspec/specs/<FEATURE_ID>/plan.md` 是否已存在
   - `.openspec/tasks/<FEATURE_ID>/` 是否已有 task 文件
   - `.openspec/registry/tasks.yaml` 是否已为本 FEATURE 写过 task
   - 若任一已存在，问用户：**替换 / 追加 / 终止**？默认建议终止，让用户先决定。
3. **加载 architect 角色**：把 `.claude/agents/architect.md` 作为 system 约束读入。Architect 的 §4.1（file-naming 规则）和 §4.2（umbrella task）必须照做。
4. **用 Agent 工具起一个 architect subagent**，输入包含：
   - spec 全文（cat 出来直接传）
   - `HarnessXP.yml` 全文
   - `.openspec/templates/plan-template.md` 和 `task-template.md` 全文
   - 当前 `.openspec/registry/agents.yaml` 和 `tasks.yaml`
   - 明确要求：每个 worker task 必须带 `app_repo: <repos[].name>`（来自 HarnessXP.yml 的 `repos[].name`，**不是** orchestrator 自己的目录名）
   - 明确要求：worker task 只能写一个 `app_repo`；混仓 task 一律拆
   - 明确要求：plan 末尾必须追加 `<FEATURE>-<N+1>` umbrella reviewer task（`owner: reviewer`, `app_repo: orchestrator`, `branch: null`, `worktree: null`, `depends_on: [<所有 worker task>]`）
5. **写文件**：architect subagent 的产物（plan.md、tasks.yaml 增量、每 task 一份 .md、umbrella task 文件）由主控 commit 到 `feat/<FEATURE>-plan` 分支并 merge 到 default。**不要**走 worktree（plan 本身是 orchestrator 内的普通 git 变更）。
6. **覆盖检查**：写完先看 `tasks.yaml` 是否符合 file-naming rule（无 `-arch.md` / `-api.md` / `-umbrella.md` 后缀）。任何带后缀的立即改掉。
7. **展示 + 签字**：给用户看 task 列表（按 `app_repo` 分组 + release_order），等用户 sign off 才 commit。

## Slicing 规则（architect 在 subagent 里要照做）

- 每个 worker task 只动 1 个 `app_repo`（混仓一律拆）。
- 每个 task 的 "Allowed files" ≤ 8 个文件。
- 跨仓契约改动（`shared/`）走在 release_order 最前面。
- backend 走在 web / mobile 之前。
- 文档 task 走在最后（或最前，如果是 reference-only）。
- task 数 ≤ 20。超过 → 提示用户拆 FEATURE。
- 1-line task → 合并到相邻 task，别单开。

## Umbrella reviewer task（必做）

Plan 末尾必须追加一个 reviewer-only task：

```yaml
- id: <FEATURE>-<N+1>
  title: Cross-cutting review of <FEATURE>
  feature: <FEATURE>
  owner: reviewer
  app_repo: orchestrator
  branch: null
  worktree: null
  task_file: .openspec/tasks/<FEATURE>/<FEATURE>-<N+1>-umbrella-review.md
  depends_on:
    - <FEATURE>-001
    - <FEATURE>-002
    # ... 列完所有 worker task
  status: PROPOSED
  shared_contracts_used: []
```

对应 task 文件 `.openspec/tasks/<FEATURE>/<FEATURE>-<N+1>-umbrella-review.md`
**名字本身带 `-umbrella-review` 后缀是允许的**（这是 task_file 的命名约定，不是 handoff/review 命名约定），
内容是 reviewer 的简报：列 worker task 列表、列要对照的 `shared/` 文件、列 verdict 输出位置。

`/swarm` 的主控会在所有 worker task 的 handoff 落盘后 dispatch reviewer subagent 跑这个 umbrella task
（`launch-agents.sh` 只启动 worker task），**不需要** 用户手动 `/review`。

## 不写 business code

Plan 阶段只产 plan.md / tasks.yaml / task 文件 / umbrella task 文件。
**不**写业务仓的 source，**不**改 `shared/`（contract mode 才改）。

## 何时拒绝

- spec.md 不存在 → 报错，提示先 `/spec <FEATURE_ID>`。
- spec.md 里 0 个 functional requirement → 让用户补 spec。
- `HarnessXP.yml` 里的 repos 不覆盖 spec 涉及的 area → 让用户 `bin/init --repo ...` 加仓。
- 同名 FEATURE 已有 PROPOSED / IN_PROGRESS task 且用户没明确说 "replace" → 默认拒绝。
- 计划拆出 > 20 个 task → 提示拆 FEATURE。

## 签字 + commit

sign off 后：

```bash
git checkout -b feat/<FEATURE>-plan
git add .openspec/specs/<FEATURE>/ .openspec/tasks/<FEATURE>/ .openspec/registry/tasks.yaml
git commit -m "<FEATURE>: plan + tasks + umbrella"
git push -u origin feat/<FEATURE>-plan
# 等 PR review（或直接 merge，per team policy）
```

merge 之后 `tasks.yaml` 在 default branch 上，**`/swarm` 才会读到**。
