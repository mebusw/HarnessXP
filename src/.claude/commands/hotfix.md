---
description: P0 hotfix 追溯式补全 — 直接 commit 到业务仓 master 后，按 swarm 协议补登记完整 audit trail（task spec + handoff + review + registry → MERGED）
argument-hint: "<TASK-ID> <app-repo> <commit-sha> [-y]"
allowed-tools: Read, Write, Edit, Glob, Grep, Bash, TodoWrite
---

# /hotfix <TASK-ID> <app-repo> <commit-sha> [-y]

**P0 hotfix 追溯式补全**：把已经直接 commit 到业务仓 default 分支的修复，
按 swarm 协议补登记完整 audit trail（task spec + handoff + review + registry → MERGED）。

> ⚠️ **本命令专为"来不及走正规 `/plan → /swarm → /review → /merge` 流程"**的 P0 hotfix 设计。
> 严禁把 normal-flow 任务伪装成 hotfix 走本命令 —— 会绕过 reviewer 的质量门。
> 如果 reviewer 不同意 hotfix 的修复方案，**撤销该 commit** 并走正规流程。

---

## 适用场景

> **判断口径**：下表**所有** ✅ 必须全打勾。任一打 ❌ → 走正规 `/plan → /swarm → /review → /merge`。

| 触发条件 | 是否允许 `/hotfix` |
| --- | --- |
| bug 阻断 P0 业务（支付 / 登录 / 报名 / 订单等） | ✅ |
| 改动 ≤ 5 个文件 | ✅ |
| 不跨仓（只动 1 个业务仓） | ✅ |
| 不动 `.openspec/shared/` 跨仓契约 | ✅ |
| 不动 `.openspec/specs/` 业务规格 | ✅ |
| 不引入新依赖（`package.json` / `pubspec.yaml` / `pubspec.lock` 都不动） | ✅ |
| 不动 `package.json` 依赖段（test script 可加） | ✅ |
| 上述任一不满足 | ❌ **必须**走正规 `/plan → /swarm → /review → /merge` |

---

## 步骤

### 1. 加载模板 + 验证前置

```bash
cat .openspec/templates/task.md
cat .openspec/templates/handoff.md
cat .openspec/templates/review.md
```

校验输入：

- `<TASK-ID>` 格式 `<FEATURE>-<N>`（如 `USER_AUTH-008`）
- `<app-repo>` ∈ `harnessspec.yml` 的 `repos[].name`，**且不是 orchestrator 自己**
  （orchestrator 仓不走 hotfix；orchestrator 改动走普通 PR）
- `<commit-sha>` 是 40 位 hex，且
  ```bash
  cd ../<app-repo> && git log -1 --format=%H <commit-sha>
  ```
  必须命中

不带 `-y` → 走交互模式：每步前 `AskUserQuestion` 确认。

### 2. 写 task spec

**文件**：`<orch_root>/.openspec/tasks/<FEATURE>/<TASK-ID>.md`

> **harness 关键**：所有 `.openspec/` 下的文件必须用 `Write` 工具的**绝对路径**
> 创建（`$ROOT/.openspec/...`），因为业务仓 worktree 里没 `.openspec/`。

必须含的段：

- `## Owner`：标 hotfix 实际修改者（一般用业务仓的 coder agent）
- `## Worktree`：标 `无（retroactive in-tree）`
- `## Depends On`：用 `git log` 查 hotfix commit 的 previous commit，找到该 feature 的前置 task
- `## Goal`：3-5 行讲清楚修了什么
- `## Allowed Files` / `## Forbidden Files`：**严格**从 commit diff 解析出来
  ```bash
  cd ../<app-repo> && git show --name-only --format= <commit-sha>
  ```
- `## Acceptance Criteria`：从 commit diff + commit message 拆出来（每条用 `[x]` 表示已完成）
- `## Output`：4 个文件（spec/handoff/review 在 orchestrator + commit sha）
- `## Notes (retroactive path 说明)`：**必填**，含「正规流程 vs 本次实际」对比表 + 未来同类场景判断依据

### 3. 写 handoff

**文件**：`<orch_root>/.openspec/handoff/<FEATURE>/<TASK-ID>.md`

按 `handoff.md` template 填写，特别注意：

- 顶部 ⚠️ 段 disclose retroactive 性质 + 引用 task 文件 Notes 段
- §1 Summary of changes：表格列每个 diff 文件的 lines changed
  ```bash
  cd ../<app-repo> && git show --stat <commit-sha>
  ```
- §1 内含「改前/改后」关键 code block（commit message 可能已含，但 handoff 必须自包含）
- §2 Test results：**必须**有反向验证（`git stash` → 跑测试看 fail → `git stash pop` → 全 pass）
  如果反向验证不可能（因为 hotfix 已经在 master），用 deploy 环境 + `git revert` 在 staging 上做
- §5 Git 操作段：贴 `git log --oneline -2` + `git show --stat` 真实输出
- 文末 `--- Merged at: <commit-sha> (<app-repo> default, retroactive) ---`

### 4. 写 review

**文件**：`<orch_root>/.openspec/registry/reviews/<FEATURE>/<TASK-ID>.md`

> **verdict 强制 APPROVED**（retroactive 决策已落地；如果 reviewer 不同意修复方案，
> 撤销该 commit 并走正规流程，不写 review）。

按 `review.md` template 填写，必填项：

- 顶部 ⚠️ 段 disclose retroactive + 引用 task/handoff
- 6 维度表（File boundary / Shared contract / Verification / Tests added / Don't-do / Handoff）全 PASS
- Findings：
  - 🔴 Blocking：无
  - 🟡 Non-blocking：建议 ≥ 1 条（流程治理 / commit message 命名 / 后续回归测试等）
  - 🟢 Praise：≥ 1 条（说明 hotfix 做对了什么）
- Decision: `**Verdict**: APPROVED（retroactive）` + 6 条理由清单
- Next Steps：标"已 merged at <commit-sha>" + 列同步动作

### 5. 追加 registry

**文件**：`.openspec/registry/tasks.yaml`

在对应 FEATURE 段尾插入：

```yaml
- id: <TASK-ID>
  title: <hotfix 标题，从 commit message 第一行取>
  feature: <FEATURE>
  owner: <业务仓的 coder agent>
  app_repo: <app-repo>
  branch: null          # retroactive: 无独立 branch
  worktree: null        # retroactive: 无 worktree
  task_file: .openspec/tasks/<FEATURE>/<TASK-ID>.md
  depends_on:
    - <前置 task id>
  status: MERGED
  summary: <一句话 hotfix 修了什么 + retroactive 字样>
```

> 校验：`python3 -c "import yaml; data = yaml.safe_load(open('.openspec/registry/tasks.yaml')); print([t for t in data if t['id'] == '<TASK-ID>'])"` 必须能解析。

### 6. 交叉指引（可选但推荐）

如果该 hotfix 补完了**前置 task 漏掉的一侧**（典型：前置 task 只改收件方，本 hotfix 补发件方），
**追加 §Follow-up 段**到前置 task 的 handoff 文件末尾（用 `Edit` + `replace_all=false`，
**不能**改既有内容）：

```bash
HANDOFF="<orch_root>/.openspec/handoff/<FEATURE>/<PREV-TASK-ID>.md"
# 找到文末 "--- Merged at:" 行，紧跟其后追加 §Follow-up
```

### 7. commit（不 push）

```bash
git add \
  .openspec/tasks/<FEATURE>/<TASK-ID>.md \
  .openspec/handoff/<FEATURE>/<TASK-ID>.md \
  .openspec/registry/reviews/<FEATURE>/<TASK-ID>.md \
  .openspec/handoff/<FEATURE>/<PREV-TASK-ID>.md \   # 上一条可选
  .openspec/registry/tasks.yaml
git commit -m "chore(orchestrator): <TASK-ID> retroactive backfill (hotfix <app-repo> <commit-sha>)

<一段讲清 root cause + 修复>

本次补登记（orchestrator）：
  - tasks/<FEATURE>/<TASK-ID>.md
  - handoff/<FEATURE>/<TASK-ID>.md
  - reviews/<FEATURE>/<TASK-ID>.md
  - handoff/<FEATURE>/<PREV-TASK-ID>.md §Follow-up
  - registry/tasks.yaml 追加 <TASK-ID>

retroactive 路径判断依据：<一句串 4 个核心 ✅ 条件>"
```

**默认不 push**。等用户显式说 `git push` 才推。

### 8. 打印总览

```
[/hotfix] <TASK-ID> retroactive backfill complete
  spec:     .openspec/tasks/<FEATURE>/<TASK-ID>.md
  handoff:  .openspec/handoff/<FEATURE>/<TASK-ID>.md
  review:   .openspec/registry/reviews/<FEATURE>/<TASK-ID>.md (APPROVED, retroactive)
  registry: tasks.yaml 追加 1 entry（status: MERGED）
  commit:   <sha> chore(orchestrator): <TASK-ID> retroactive backfill
  push:     ⏸  等待用户显式确认
```

---

## 何时拒绝

- `<TASK-ID>` 格式不对（不是 `<FEATURE>-<N>`）→ 报错退出
- `<app-repo>` 不在 `harnessspec.yml` 的 repos 里，或就是 orchestrator 自己 → 报错退出
- `<commit-sha>` 不存在 / 不是 40 位 hex / 在 `<app-repo>` 找不到 → 报错退出
- 改动 > 5 文件（`git show --name-only <commit-sha> | wc -l` > 5）→ 报错"请走正规 `/plan → /swarm` 流程"
- 跨仓（diff 含多仓）→ 报错"跨仓 hotfix 风险太高，必须走正规流程"
- 既有 `<TASK-ID>` 已存在 → 报错，请先决定是覆盖（**不允许**）还是选新 TASK-ID
- 动到 `.openspec/shared/` 或 `.openspec/specs/` → 报错
- 引入新依赖 → 报错
- 动到 `package.json` / `pubspec.yaml` 依赖段 → 报错

---

## 下一步

| 场景 | 动作 |
| --- | --- |
| push 到 origin | `git push origin main`（用户显式要求时才推） |
| 把 dev/staging 验证截图归档 | 存到 `.openspec/handoff/<FEATURE>/<TASK-ID>-evidence/` |
| 流程治理 | 在 review file 的 🟡 Non-blocking 段提一个「未来 `/hotfix` 模板化」建议 |
| 类似 hotfix 复现 | 直接 `/hotfix <TASK-ID> <app-repo> <commit-sha>` 复用本流程 |

---

## 安全

- 本命令**只**写 `.openspec/` 4 类文件（task/handoff/review/registry），不碰业务仓
- 不修改业务仓的 working tree（hotfix commit 已落地，不可改）
- 不 push 到 origin（需用户显式确认）
- 不允许「先 hotfix 后改 /hotfix 文件」—— 顺序锁死：先落业务仓 commit，再走本命令补登记
- 不允许生成 4 类文件以外的产物（避免 retroactive 命令被滥用为「随便写点东西」的工具）
- **不**走 reviewer 质量门外的业务逻辑：verdict 强制 APPROVED 是在 hotfix 修复方案已落地的前提下；
  如果 reviewer 不同意修复方案，**撤销该 commit** + 走正规 `/plan → /swarm`。
