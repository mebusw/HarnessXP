---
description: 跨仓一致性 Review（fallback 路径）— 拉所有业务仓最新分支 + 对照契约 + 写 review file。仅用于不含 umbrella reviewer task 的 plan、hotfix 重审、或手动 review
argument-hint: "<FEATURE_ID> [TASK-ID]"
allowed-tools: Read, Write, Edit, Glob, Grep, Bash, Agent, TodoWrite
---

# /review <FEATURE_ID> [TASK-ID]

跨仓一致性 Review。**Fallback 路径**。每个任务的 review file 落在
orchestrator 的 `.openspec/reviews/<FEATURE>/<TASK-ID>.md`。

---

## 何时用本命令

> **正常 plan 流程不需要跑本命令。** 正常 plan 应该在末尾追加
> `<FEATURE>-<N+1>` umbrella reviewer task（见 `/plan` 的 §"Umbrella
> reviewer task"），由 **`/swarm` 的主控** 在所有 worker handoff 落盘后
> dispatch reviewer 一次写完所有 verdict files + 同步 `status: REVIEWED`。
> `launch-agents.sh` 只启动 worker task，并会跳过 umbrella task。
>
> **手动调 `/review` 会重复写文件 + 覆盖 handoff 末尾的
> `## Status: REQUEST_CHANGES` 段。**

`/review <FEATURE_ID>` 适用于以下情况：

| 场景 | 是否允许 `/review` |
| --- | --- |
| 老式 plan（plan 里**没**有 `FEATURE-<N+1>` umbrella task） | ✅ 允许 |
| hotfix 后重审（REQUEST_CHANGES → APPROVED 后需要刷新 review file） | ✅ 允许 |
| 手动 review 路径（不通过 umbrella task 自动化） | ✅ 允许 |
| 正常 plan（含 umbrella task） | ❌ 跑 umbrella task 即可，**不要**再调本命令 |
| 还没 `/swarm`（无 handoff） | ❌ 报"无 handoff 可 review"并退出 |

---

## 步骤

1. **加载 registry** + 检查每个 task 的 review / handoff 文件
   （**review / handoff 文件必须用 `<TASK-ID>.md` 命名，不带 owner 后缀**。
   `-arch.md` / `-api.md` / `-web.md` / `-mp.md` / `-admin.md` / `-doc.md` /
   `-review.md` 一律不用。owner 信息落文件正文 `## Owner` 段。
   umbrella task file 本身**可以**用 `-umbrella-review.md` 后缀，那是
   task_file 的命名约定，不是 verdict 命名约定）。
2. **前置校验**（避免无 review 误合）：
   - 对每个待 review task，验证 `tasks.yaml` 里
     `status: IN_PROGRESS`（**不是** REVIEWED 也不是 MERGED；umbrella
     task 在 handoff 落盘前不会自己翻 status）
   - 验证 `.openspec/handoff/<FEATURE>/<TASK-ID>.md` 存在
   - 验证 `.openspec/handoff/<FEATURE>/<TASK-ID>.md` 末尾的
     `## Status:` 是 `READY_FOR_REVIEW`（不是 `BLOCKED` / `BLOCKED_ON_BUG`）
   - 任一不满足：打 `↷ <TASK-ID>: <reason>, skipping` 并继续 review 其他 task
3. **加载 reviewer 角色**：把 `.claude/agents/reviewer.md` 作为 system
   约束读入。Reviewer 的 6-point checklist + verdict 三态
   （APPROVED / REQUEST_CHANGES / APPROVED_WITH_FOLLOWUPS）必须照做。
4. **用 Agent 工具起 reviewer subagent**，输入包含：
   - 本 FEATURE 下所有 IN_PROGRESS task 的列表
   - 每个 task 的 task_file 全文
   - 每个 task 的 handoff 全文
   - `HarnessXP.yml` 全文（看 repo role）
   - 当前 `.openspec/registry/tasks.yaml`
   - 明确要求：每个 task 写一份 `.openspec/reviews/<FEATURE>/<TASK-ID>.md`
   - 明确要求：verdict 文件第一行必须是 `**Verdict**: <APPROVED|REQUEST_CHANGES|APPROVED_WITH_FOLLOWUPS>`（merge-all.sh 靠 grep 这一行决定是否合）
5. **同步 status**（reviewer 负责，主控只校验）：reviewer subagent
   写完 verdict 后**自己**更新 `tasks.yaml` 中它刚 review 的 task：
   - `APPROVED` / `APPROVED_WITH_FOLLOWUPS` → `REVIEWED`
   - `REQUEST_CHANGES` → `IN_PROGRESS`（让 worker 看到重审）
   主控在 subagent 返回后检查这几个 task 的 status 是否已按 verdict
   更新；没更新就报错，不要替它改。

---

## 输出

- `.openspec/reviews/<FEATURE>/<TASK-ID>.md` × N（一个 task 一份）
- `tasks.yaml` 中对应 task 的 `status:` 字段更新

## 不写 business code

reviewer 只读 handoff + diff + 跑 test，**不**改业务仓 source。
verdict 文件落 `.openspec/reviews/`，**不**落业务仓。

## 何时拒绝

- 本 FEATURE 含 umbrella task 且已 `status: REVIEWED` → 拒绝（不要重复 review）。
- 任一 task 还没 `READY_FOR_REVIEW` 的 handoff → 跳过该 task 继续 review 其他；全都没 handoff → 报"无 handoff 可 review"并退出。
- 用户给了 `<TASK-ID>` 但该 task 不在本 FEATURE → 报错。
