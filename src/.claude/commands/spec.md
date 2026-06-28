---
description: 把用户口述需求落成结构化 spec，存到 .openspec/specs/<FEATURE_ID>/spec.md
argument-hint: "<FEATURE_ID> [brief]"
allowed-tools: Read, Write, Edit, Glob, Grep, Bash, TodoWrite, AskUserQuestion
---

# /spec <FEATURE_ID> [brief]

把用户口述的需求落成结构化 spec，存到 `.openspec/specs/<FEATURE_ID>/spec.md`。
**不**拆任务、**不**写计划、**不**碰任何业务仓。

---

## 输入

- 必填参数 `<FEATURE_ID>`，例如 `USER_AUTH`、`PAYMENT`
- 可选第二参数 `[brief]`：用户对话上下文里的 feature 描述（解决什么问题 / 大致形态 / 链接）
- 已有产物：`.openspec/templates/spec.md`（spec 模板）
- 上下文：`.openspec/registry/` 现有 tasks（看是否有同 FEATURE 重复）

## 步骤

1. **加载 spec 模板**：
   ```bash
   cat .openspec/templates/spec.md
   ```
2. **预检**：
   - `.openspec/specs/<FEATURE_ID>/spec.md` 是否已存在？已存在则问用户 **replace / 追加 / 终止**。
   - `harnessspec.yml` 是否存在？不存在则报"先跑 `bin/init`"。
3. **澄清问题**：brief 太薄则问 1-3 个澄清问题（6W：who/what/when/where/why/how，
   大多数 brief 缺 "who" 和 "out of scope"）。
4. **加载 architect 角色**：把 `.claude/agents/architect.md` 作为 system 约束读入，
   按 §3 "Mode: spec" 执行。
5. **用 Agent 工具起一个 architect subagent**，输入包含：
   - 用户的 brief 全文
   - `.openspec/templates/spec.md` 全文
   - 当前 `.openspec/registry/tasks.yaml`（看是否有同 FEATURE 重复）
   - 明确要求：spec 必含 Goal / Users & scenarios / Functional requirements / Out of scope / Open questions / References 6 段
   - 明确要求：每个 FR 必带可独立 ship 的 acceptance criteria
   - 明确要求：spec 末必须给出 1-3 句的"summary line"（主控要在 spec.md 顶部 commit 后打印给用户）
6. **写文件**：architect subagent 写 `.openspec/specs/<FEATURE_ID>/spec.md`，主控在 orchestrator 本地 commit。
7. **展示 + 签字**：把 spec 全文 + summary line 给用户，等 sign off。
8. **commit + merge**（spec 是 orchestrator 内的普通 git 变更，**不**走 worktree）：
   ```bash
   git checkout -b feat/<FEATURE_ID>-spec
   git add .openspec/specs/<FEATURE_ID>/spec.md
   git commit -m "<FEATURE_ID>: spec"
   git push -u origin feat/<FEATURE_ID>-spec
   # 等 PR review（或直接 merge，per team policy）
   ```

## 不写 business code

spec 阶段**不**拆任务（plan 阶段才拆）、**不**改 `shared/`（contract mode 才改）、
**不**碰业务仓。

## 何时拒绝

- brief 是 "fix bug X"（无 scope）→ 引导走 `/hotfix <TASK-ID> <app-repo> <commit-sha>`。
- brief 只涉及 1 个仓且无 cross-repo coupling → 提示 HarnessSpec overkill，用 Claude Code native。
- brief 长过 1 段 → 让用户先拆。
- `harnessspec.yml` 不存在 → 报"先跑 `bin/init`"。
- `.openspec/specs/<FEATURE_ID>/spec.md` 已存在且用户没明确说 "replace" → 终止。

## 输出

- `.openspec/specs/<FEATURE_ID>/spec.md`（artifact）
- 1 个 commit + merge 到 orchestrator default
- 用户面 1 行 summary："spec written: 4 functional requirements, 2 open questions"
