---
description: 按 registry 在多个业务仓里创建 worktree 并启动 Subagent；umbrella reviewer task 由主控在所有 worker 完成后 dispatch
argument-hint: "<FEATURE_ID> [-p|--parallel]"
allowed-tools: Read, Bash, Glob, Grep, Agent, TodoWrite
---

# /swarm <FEATURE_ID> [-p|--parallel]

读取 registry，给每个任务在它**自己业务仓**里创建 worktree，然后启动对应的 Subagent。

- 不带参数：调度所有 pending 任务
- 第一个参数（如 `USER_AUTH`）：只调度该 Feature
- `-p` / `--parallel`：并行启动（开 tmux 窗口），不带则串行

---

## 步骤

1. **加载 registry**：
   - `.openspec/registry/agents.yaml`
   - `.openspec/registry/tasks.yaml`
   - `HarnessXP.yml`（看 repos + release_order）
2. **拓扑排序**：按 `depends_on` 排序，确认无环。
3. **过滤 pending 任务**：
   - 只挑本 FEATURE 的 `status: PROPOSED` 任务
   - 排除 worker task 之外的 `app_repo: orchestrator`（如 umbrella task 走步骤 8）
4. **创建 worktree**（按 app_repo 分组）：
   ```bash
   bash .openspec/swarm/create-worktrees.sh <FEATURE>
   ```
5. **拉取跨仓契约**（关键：业务仓 `shared/` 副本必须有最新契约）：
   ```bash
   bash .openspec/swarm/sync-shared.sh all
   ```
6. **串行 / 并行启动**：
   ```bash
   # 串行
   bash .openspec/swarm/launch-agents.sh <FEATURE>
   # 并行
   bash .openspec/swarm/launch-agents.sh --parallel <FEATURE>
   ```
   `launch-agents.sh` 做的事：
   - `PROPOSED` → `IN_PROGRESS`（atomic yaml edit）
   - 按 `app_repo` 解析出 worktree 绝对路径
   - 按 `owner` 加载 `.claude/agents/<owner>.md` 作为 system prompt
   - 注入环境变量（`APP_REPO` / `WORKTREE_BASE` / `ORCHESTRATOR_ROOT` / `HANDOFF_DIR` / `REVIEW_DIR` / `SHARED_DIR`）
   - 在 worktree 内启动 `claude`（串行）或开 tmux 窗口（`--parallel`），传入：
     - task_file 路径与"Allowed files"约束
     - 对应 agent 的 system prompt
     - 当前 `.openspec/registry/tasks.yaml`
     - `HarnessXP.yml` 全文
     - 明确要求：worker 只写 task_file "Allowed files" 列出的文件，**不**碰 `.openspec/shared/`
   - 轮询 `.openspec/handoff/<FEATURE>/<TASK-ID>.md` 直到出现
   - 超时（`AGENT_TIMEOUT`，默认 1800s）→ 回滚 `status: PROPOSED` 让下次再 dispatch
   - 跳过 umbrella / retroactive task（`branch: null` / `worktree: null`）
7. **报告**：列每个 task 的最终 status、handoff 路径、任何失败。不要自动 merge。
8. **Umbrella reviewer dispatch**（如果 plan 里有 `<FEATURE>-<N+1>` umbrella task）：
   - **主控（本命令）** 在所有 worker handoff 落盘后 dispatch reviewer subagent；
     `launch-agents.sh` **不会**启动 umbrella task（它只跑 worker task）
   - reviewer subagent 输入：
     - 本 FEATURE 所有 worker task 的 task_file 全文
     - 所有 worker task 的 handoff 全文
     - reviewer 的 system prompt
     - 明确要求：每个 worker task 写一份 verdict file 到 `.openspec/reviews/<FEATURE>/<TASK-ID>.md`
   - reviewer subagent 写完 verdict 后**自己**同步 `tasks.yaml` 中它刚
     review 的 task（reviewer 拥有这些 task 的 `status:` 字段）：
     - `APPROVED` / `APPROVED_WITH_FOLLOWUPS` → `REVIEWED`
     - `REQUEST_CHANGES` → `IN_PROGRESS`
   - 主控在 reviewer 返回后校验这些 task 的 status；没按 verdict 更新
     就报错，不要替它改
   - 用户**不需要**手动调 `/review`（除非走的是老式 plan）

## Pre-flight

- plan 已 merge（`tasks.yaml` 在 default branch 上有本 FEATURE 的任务）
- 所有 task 的 `depends_on` 在 `tasks.yaml` 里都能找到
- 所有 task 的 `app_repo` ∈ `HarnessXP.yml` 的 `repos[].name`
- 业务仓都在 default branch（worktree fork 必须基于 default）

## 何时拒绝

- 无 PROPOSED 任务 → 提示先跑 `/plan <FEATURE_ID>`。
- 任务 `app_repo` 不在 `HarnessXP.yml` → halt，plan 写错了。
- 老 worktree 残留 → 提示先 `sweep-worktrees.sh --dry-run` 看，决定清理或续跑。
- 业务仓不在 default branch → 提示先 `git checkout <default>`。
- 拓扑有环（`depends_on` 死锁）→ halt。

## 恢复

`launch-agents.sh` 中途 halt：

```bash
bash .openspec/swarm/collect-handoff.sh <FEATURE_ID>   # 已完成的
bash .openspec/swarm/collect-handoff.sh --missing      # 卡住的
```

然后重跑 `launch-agents.sh <FEATURE_ID>`：只 dispatch 剩下的 `PROPOSED`（超时或启动失败回滚的任务会再次变为 PROPOSED）。

## 输出

- N 个 worktree（每 worker task 一个）
- N 个 handoff 文件（`.openspec/handoff/<FEATURE>/<TASK-ID>.md`）
- `tasks.yaml` 更新：`PROPOSED` → `IN_PROGRESS` → `REVIEWED`（worker 完 + umbrella reviewer 完）
- N 个 verdict 文件（如 umbrella 跑了）

## 不写 business code

`/swarm` 是 orchestration flow，**不**写业务仓 source。worker subagent 才写。
主控只负责调脚本 + 监督状态。
