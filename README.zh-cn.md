# HarnessXP

[EN](README.md) | 简体中文

> **面向多仓的 Spec-Driven Development 多智能体AI编程驾驭框架。**
> 一个真相源，N 个独立仓，M 个协同 agent。


[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

---

## 蓝图

Harness Engineering      ← 方法论

HarnessXP                ← 开源框架

Specification Gravity    ← 核心理论

AI-Native Harness Engineering for Polyrepo & Polyglot Development              ← 愿景

## 它解决的问题

真实的工程组织很少只在一个仓里。微服务、移动端、后台管理、共用库——
每一个都有自己的发版节奏、CI、团队。把 AI 编码 agent 放到这个环境里，
3 个失败模式立刻出现：

1. **跨仓契约漂移**：后端 agent 改了 API 字段，前端 agent 不知道，
   e2e 测试在生产环境挂。
2. **没人拥有的状态**：spec 在仓 A，代码在仓 B，review 在仓 C，
   状态在某人脑子里。没人能回答"feature X 现在什么状态？"
3. **幽灵 merge**：merge 命令 exit 0，但 branch tip 实际没进 main。
   下次部署发的是旧代码。

**HarnessXP** 是一个**驾驭框架**（harness）——一组约定、脚本、agent
prompt——让多仓 AI 编码变得可控。它不发明新语言，是包在你仓外的
"操作纪律"。

---

## 3 张图说清

| | 单仓（Claude Code 原生） | 单仓（OpenSpec） | **多仓（HarnessXP）** |
|---|---|---|---|
| 仓数 | 1 | 1 | **N（你来定）** |
| Spec 落在 | `CLAUDE.md` | `.openspec/` | **独立的 orchestrator 仓** |
| Agent 工作在 | 仓内 | 仓内 | **每个 agent 各自的仓** |
| 跨仓契约 | n/a | n/a | **单一真相源 + sync** |
| 状态机 | 临时约定 | 4 态 | **4 态强制推进** |
| Release 协调 | 无 | 无 | **按顺序 + gate** |

> HarnessXP 是"我的项目其实有 3 个仓"时的解药。

---

## 5 分钟上手

```bash
# 1. 拉框架
git clone https://github.com/mebusw/HarnessXP.git
cd HarnessXP

# 2. 初始化新项目（在干净父目录）
mkdir my-project && cd my-project
../HarnessXP/bin/init \
  --name my-project \
  --repo backend:../backend:api-server:service \
  --repo web:../web:web-frontend:web \
  --repo mobile:../mobile:mobile-app:app

# 3. 把你的共享契约放进 orchestrator 的 shared/
cd orchestrator
# （把 openapi.yaml / types.ts / config.schema.json 丢进 .openspec/shared/）

# 4. 同步契约到所有业务仓
bash .openspec/swarm/sync-shared.sh all

# 5. 启动 spec-driven workflow
claude
> /spec USER_AUTH
> /plan USER_AUTH
> /swarm USER_AUTH
> /merge USER_AUTH
```

完事。N 个仓被 1 个 orchestrator 协调，有 4 态状态机、有命名规范、
有 release 顺序。

---

## 什么时候用

✅ **适合 HarnessXP**：
- 你有 2+ 个仓需要一起（或按序）发版
- 不同团队负责不同仓但共享 API
- 你已经被"agent 写的代码漂离 spec"咬过
- 你需要随时能回答"feature X 在哪些仓还有未发版的工作？"

❌ **不适合 HarnessXP**：
- 你是单仓——直接用 `CLAUDE.md` + Claude Code 原生
- 跨仓改动 < 10%——开销不值
- 业务仓之间没有共享契约

---

## 为什么是 HarnessXP（而不是 OpenSpec / Superpowers）

最简短的回答：HarnessXP 是 OpenSpec 跨不了仓、Superpowers 又太重
之后，自然长出来的框架。

### 起源

一开始是为了迁移和统一，用 OpenSpec 把 spec 集中起来。单仓跑得很好。
然后撞墙：3 个业务代码仓共享 API 契约，外加一个调度 / 编排 agent 仓
（`swarm-orchestrator`）。OpenSpec 完全不认"跨仓"这件事——spec 漂、
契约竞态、没人能答出"feature X 现在什么状态"。

后来在 GPT 的帮忙下，基于 OpenSpec 的 spec 纪律，自己搞出一套跨仓 SDD。
再往后，改代码过程中 bug 不断——一半时间花在 debug agent 生成的代码上，
而不是在 spec 本身上。命令越来越多、脚本越来越厚，最后相当于自己
搞出来一套 openspec commands，区别是**天生为跨仓设计**。

这里开源的**只是 orchestrator 和跨仓结构**——作为 SDD / Harness
Engineering 框架。3 个业务代码仓留在内部。

### 为什么不直接用 OpenSpec

OpenSpec 在单仓场景下非常出色。它给不了你的是**多仓协同**：

1. **没有跨仓的单一真相源**。spec 落在它描述的那个仓里。3 个仓共享
   API，你就有 3 份 spec，它们会竞态。
2. **没有 release 顺序**。一次只能 apply 一个仓，没有任何"这个仓先
   合、那个仓再合"的概念。
3. **没有幽灵 merge 防御**。`openspec apply` 不会复核 merge 真的落库了。
4. **没有 agent 专精**。一个通用 agent 什么都写。
5. **不兼容 macOS bash 3.2**。脚本用了 bash 4+ 特性，默认 macOS shell
   上跑不起来。

完整对比（含跨仓真相源的代码示例）见
[`docs/why-not-openspec.md`](docs/why-not-openspec.md)。

### 为什么不直接用 Superpowers

Superpowers 我们也试过。两条理由弃用：

1. **对日常工作循环太重**。完成一个 task 的时间显著拉长。brainstorming
   这套仪式适合 design 阶段，但 brainstorm 完应该直接出 spec，
   而不是再开一次会。
2. **spec 约束过多**。Superpowers spec 的约束密度对日常编码来说有点
   过分了。配上 `opsx-apply` 或 `superpowers:execute-plan`，写出来的
   代码一堆 bug，理解与排查的成本非常高。

OpenSpec 的设计其实已经走完了，弱点在 executor。HarnessXP 把
OpenSpec 的 spec 纪律留下，把 executor 换成更小的、专精的 agent。

### 哪些开源、哪些不开源

这个仓里**只**包含：

- orchestrator 框架（`swarm-orchestrator`）及其 commands / scripts
- 跨仓结构（orchestrator + N 个业务仓）
- 6 个 agent prompt + 7 个 slash command
- 文档和 3 仓 example

**不**包含：

- 当时用来开发对照的 3 个业务代码仓
- 这些仓的内部契约
- 任何公司特定配置

> 大型组织都是要定制的。框架是骨架，肌肉由你的团队填。

---

## 跟同类对比

| | Claude Code 原生 | OpenSpec / spec-kit | SuperPower | **HarnessXP** |
|---|---|---|---|---|
| 多仓 | ❌ | ❌ | ❌ | **✅** |
| SDD 纪律 | 松 | 严（单仓） | 轻 | **严（多仓）** |
| 状态机 | 临时 | 4 态 | 3 态 | **4 态，按 skill 切片** |
| 幽灵 merge 防御 | n/a | n/a | n/a | **✅（内置）** |
| 跨仓契约 sync | 手动 | n/a | n/a | **✅（sync-shared.sh）** |
| Release gate | n/a | n/a | n/a | **✅（RELEASE_GATE=1）** |
| Session 中断恢复 | n/a | n/a | n/a | **✅（SESSION_INTERRUPT）** |
| 100% 本地 | ✅ | ✅ | ✅ | **✅** |
| 不依赖 Claude Code | ❌ | ❌ | ✅（Codex） | **❌（只支持 Claude Code）** |

---

## 盒子里有什么

```
HarnessXP/
├── bin/                  CLI 工具（init, install, sanitize, lint）
├── src/                  框架本体（装到你的 orchestrator 里）
│   ├── .claude/          7 个 slash command + 6 个 agent prompt
│   ├── .openspec/        6 个 shell 脚本 + 5 个模板 + 3 个 registry 示例
│   ├── templates/        业务仓 CLAUDE.md 模板
│   └── CLAUDE.md         跨仓宪法
├── docs/                 9 篇长文档
├── schemas/              JSON schema 校验
├── examples/             3 仓 demo（backend + web + mobile）
└── .github/              CI + issue 模板
```

---

## 4 态状态机

每个 task 严格走这 4 态，**每个迁移由**一个**工具负责**：

```
PROPOSED ──▶ IN_PROGRESS ──▶ REVIEWED ──▶ MERGED
   ▲              │              │
   │              │              ▼
   └──────────────┴────────── IN_PROGRESS (拒绝 → 重做)
```

| 状态迁移 | 谁负责 | 在哪 |
|---|---|---|
| (创建) → PROPOSED | `/plan` | `commands/plan.md` |
| PROPOSED → IN_PROGRESS | `launch-agents.sh` | `swarm/launch-agents.sh` |
| REVIEWED → IN_PROGRESS（回滚） | `/review` REQUEST_CHANGES | `commands/review.md` |
| IN_PROGRESS → REVIEWED | reviewer agent | `agents/reviewer.md` |
| REVIEWED → MERGED | `merge-all.sh` | `swarm/merge-all.sh` |

**为啥要切片？** 因为在多 agent 系统里，主控**根本记不住**这 4 个迁移。
每个迁移由持有正确上下文的那个工具负责。这是 3 仓 100+ task
跑下来得到的教训。

---

## 在遗留代码上接入 HarnessXP

如果你的 N 个业务仓已经有一堆代码，先读
[`docs/legacy-migration.md`](docs/legacy-migration.md)。6 条铁律：

1. **冻结基线**。用 `/goal` 钉住"哪些是已有、哪些是新增"。
2. **反推契约**。`openapi.yaml` 从真实路由推，不从需求文档推。
3. **共享契约独占 owner**。`shared/` 只一个 writer（architect），
   其他人 sync。
4. **路由 ≠ 已实现**。`index.js` 挂了不等于 model 有方法。审计 model 层。
5. **用 tag 标边界**。OpenAPI `tags` + description 标"不要碰"——比
   CLAUDE.md 更难被忽略。
6. **永远做覆盖率审计**。spec 写完不算完，要对照原始需求一条条核。

---

## 商业支持 & 咨询

HarnessXP 是开源的。它也是一个真实的产品类别：每个多仓团队最终
都需要一个踩过这些坑的专家（幽灵 merge、契约漂移、session 中断、
macOS bash 3.2 不兼容、命名 fallback 腐烂）。框架给你纪律，我们给
你上手速度。

**Jacky Shen**（[个人网站](https://jackyshen.com) · [GitHub](https://github.com/mebusw) ·
[LinkedIn](https://www.linkedin.com/in/shenjacky/)）是 Scrum Alliance
认证的 CST（Certified Scrum Trainer）敏捷讲师，也是国际 LIFT 认证的
FDE 顾问。提供：

- **2 天驻场工作坊**——你的团队走的时候 HarnessXP 已经在你仓里跑起来
- **架构 review**——半天，看你现有多仓 SDD 设置
- **按小时 troubleshooting**——swarm 走偏时

📧 联系我：开一个带 `consulting` 标签的 issue，或发邮件
[support@HarnessXP.org](mailto:support@HarnessXP.org)（占位）

> 框架免费，经验不免费。这是有意为之。

---

## 贡献

欢迎 PR。见 [`CONTRIBUTING.md`](CONTRIBUTING.md)。先读
[`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)。

重大变更请先开 Discussion 讨论——状态机和跨仓写边界是承载性设计，
宁愿先对齐方向再写代码，也不要写完一个 PR 被拒。

---

## License

MIT。见 [`LICENSE`](LICENSE)。
