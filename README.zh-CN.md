# thin-orchestrator-gemini

[English](README.md) | 简体中文

**贵的模型动脑，快的模型动手。**

[thin-orchestrator](https://github.com/donnie0915/thin-orchestrator)（Claude Code 版）的 [Google Antigravity](https://antigravity.google/)（`agy`）原生插件改写版，把较大的编码任务拆给两档 Gemini 模型：

- **主会话**（Gemini 4 Neon；最难的架构与排错可用 Carbon）：负责设计、写任务说明（brief）、审查实际 diff，并决定是否验收。
- **`helium-builder` 子代理**（Gemini Helium）：负责仓库探索、实现、跑测试、调试，并在结束时交回一份完成报告。

主会话的 token 只花在杠杆最高的地方：架构、验收标准、实质风险和最终裁决。冗长的"改代码 → 跑测试 → 修错误"循环交给 Gemini Helium 去跑。

## 工作流程

```text
 你 ──▶ 主会话（Gemini 4 Neon / Carbon）
           │ 1. 判断规模——值不值得委派？
           │ 2. 设计 + 写一份精确的 brief
           │ 3. 派发「一个」helium-builder（Model: "Gemini Helium (High)"），然后等待
           ▼
         helium-builder（Gemini Helium）
           │ 探索 → 实现 → 测试 → 修复 → … → send_message（交回一份报告）
           ▼
         主会话
           │ 4. 一次批量审查：规格符合度 + 质量/安全
           │ 5. 验收；或把所有问题一次性发回「同一个」worker（默认最多一轮返工）
           ▼
         最终回复：做了什么、实际通过了什么、还剩什么
```

一个正常阶段就是：**一次规划 → 一次派发 → 一次等待 → 一次审查 → 一次回复。**

## 模型分工（Gemini）

| 角色 | 模型 | 备注 |
| --- | --- | --- |
| 主会话：规划 / 验收 | Gemini 4 **Neon**（默认 `high`，疑难用 `xhigh`） | AI Pro 即可用；账号有 AI Ultra 时，最难的架构、跨代码库深度排错用 **Carbon** |
| worker：实现 / 测试 / 调试 | **Gemini Helium**（`helium-builder`） | 快速执行者，派发时显式指定 `Model: "Gemini Helium (High)"`（疑难可选 `XHigh`） |
| 可选：事实敏感的复查、合规检查 | Gemini 4 **Argon** | 幻觉最少、偏保守；若当前模型目录不含 Argon，另开一个只读 `agy --model gemini-4-argon-*` 会话 |

价格和效果判断以你自己的实际用量记录为准，本 skill 不估价、不承诺省多少钱。

## 什么时候委派，什么时候不委派

委派有固定开销（worker 全新上下文、写 brief、审查整个 patch），只有**两条都满足**才派 worker：

1. 预计改动 **3 个以上文件**，或要新建一个完整的模块/页面；
2. 实现过程需要**反复**读仓库、跑测试、看报错再修，而不是一次写完就交。

任一条不满足，主会话直接做完。省成本只发生在实现循环本身很长的任务上。

## 核心规则

- **同一工作区默认只有一个 writer。** 只有计划明确标注为独立且写入路径不重叠的任务，才允许第二个 writer，并必须使用 `Workspace: "branch"`（隔离克隆）。
- **派发后放手等待。** 不轮询、不读 worker transcript、不催进度、不做重叠修改。
- **返工必须发给同一个 worker**（通过 `send_message` 填它的 conversation ID），禁止为同一个任务包另开新 worker。
- **完成 ≠ 验收。** 只有主会话能判定 accepted；对照派发前记录的 baseline 审查实际 diff（含未跟踪的新文件），并要求提供**行为证据**（不只是"能编译"）。
- **验证按从便宜到贵选：** 读 worker 证据 → 跑它给出的验证命令 → 读关键代码；主会话不自己写一次性验证脚本或参考实现。
- **不找替代品。** 如果 `helium-builder` 不可用或被禁用，规划完就停下报原因，不用 `self`、`research` 或 `define_subagent` 代替。
- **不引入额外编排框架。** 除非用户明确要求，不用 `run_workflow`、`/swarm` 或 `define_subagent`。
- **不自动执行 Git 或生产动作。** 没有明确授权，不 commit、merge、push、部署或做生产迁移。
- **高风险例外。** 认证/授权、支付、密钥、多租户、破坏性迁移与生产行为可扩大审查范围或追加只读对抗式复查。

## 安装

### 直接从 GitHub 安装（推荐）

```bash
agy plugin install https://github.com/donnie0915/thin-orchestrator-gemini
```

### 从本地克隆安装

```bash
git clone https://github.com/donnie0915/thin-orchestrator-gemini.git
cd thin-orchestrator-gemini
./install.sh               # 装到 ~/.gemini/config/plugins/thin-orchestrator-gemini/ 并启用
./install.sh /path/to/home # 装到另一个 HOME（例如隔离账号的 home）
```

`install.sh` 做的事等价于手工：

1. 复制 `plugin.json`、`agents/`、`skills/` 到 `~/.gemini/config/plugins/thin-orchestrator-gemini/`；
2. 执行 `agy plugin validate ~/.gemini/config/plugins/thin-orchestrator-gemini`（应显示 `skills 1 · agents 1`）；
3. 执行 `agy plugin enable thin-orchestrator-gemini`（即 `~/.gemini/config/config.json` 里 `plugins.thin-orchestrator-gemini.enabled = true`）。

安装后新开一个 `agy` 会话即可生效。只想给某个项目用时，也可以把 `skills/thin-orchestrator-gemini/` 单独放进项目的 `.agents/skills/`，但 `helium-builder` 子代理仍需保持插件启用。

## 使用

在 `agy` 里选 **Gemini Neon**（`/model`），然后直接描述较大的任务（或用 `/thin-orchestrator-gemini` 显式调用）：

> 用 thin-orchestrator-gemini：<任务描述>。你只做规划和验收，实现派给 helium-builder。

如果某次想全程留在主会话处理，直接说明"不要委派"即可。

## 目录结构

```text
plugin.json                                     # 插件清单
agents/
  helium-builder.md                             # worker：subagent: true，故意省略 model
skills/thin-orchestrator-gemini/
  SKILL.md                                      # 核心流程
  references/                                   # planning.md, execution.md, review.md, verification.md
  templates/                                    # spec.md, task-brief.md, task-report.md, checkpoint.md
install.sh                                      # 本地安装与校验脚本
```

任务产物默认放在目标项目的 `docs/agent-work/<feature>/`（配合增量维护的 `docs/agent-work/VERIFY.md`），项目已有约定时沿用项目约定。

## 与 Claude Code 版的差别

| Claude Code（`thin-orchestrator`） | Antigravity（`thin-orchestrator-gemini`） |
| --- | --- |
| `~/.claude/agents/flash-builder.md`，`model: sonnet` | 插件里的 `agents/helium-builder.md`。frontmatter 的 `model` **只认档位** `inherit` / `flash_lite` / `flash` / `pro`，写具体模型名（如 `gemini-helium-high` 或 `Gemini Helium (High)`）会被加载器拒绝（`Invalid model tier`），整个 agent 被跳过；且 frontmatter 中一旦写了 `model`（无论是 `flash` 还是 `inherit`），都会**覆盖**调用时传入的 `Model` 参数。因此 agent **故意省略 `model` 字段**，派发时由 `invoke_subagent` 显式传 `Model: "Gemini Helium (High)"` |
| `disallowedTools: Agent` | `tools:` 白名单里不放 `invoke_subagent` / `define_subagent` |
| `Agent` 工具 + `subagent_type` | `invoke_subagent`，`TypeName: "helium-builder"`，`Model: "Gemini Helium (High)"`，`Workspace: "inherit"` |
| `SendMessage` 返工 | `send_message`，`Recipient` 填 worker 的 conversation ID |
| `isolation: "worktree"` | `Workspace: "branch"`（新的隔离克隆） |
| worker 完成自动通知 | worker 用 `send_message` 回报；agent 文件里要求它全程不发进度、结束时发且只发一份报告 |
| 无 | 不要用 `run_workflow`、`/swarm`、`define_subagent`，除非用户明确要求 |

## 模型指定实测（`agy 1.6.3`）

读 subagent 对话记录 `brain/<id>/.system_generated/logs/transcript.jsonl` 里每步的 `model` 字段：

| agent 的 `model:` | `invoke_subagent` 的 `Model` 参数 | worker 实际运行的模型 |
| --- | --- | --- |
| `flash` | 省略或 `"Gemini Helium (High)"` | `gemini-4-hydrogen-tiered-high`（`flash` 仍映射 Hydrogen 且覆盖调用参数） |
| `inherit` | `"Gemini Helium (High)"` | 与主会话相同（实测主会话为 `gemini-4-neon-low` 时仍跑它，同样覆盖调用参数） |
| **省略不写** | `"Gemini Helium (High)"` | **`gemini-helium-high`**（实测主会话为 `gemini-4-neon-low` 时生效） |
| **省略不写** | 省略 | 与主会话相同（因此派发时**不要省略** `Model` 参数） |

因此 `helium-builder` 故意不写 `model:`，由 `SKILL.md` 强制主会话派发时传 `Model: "Gemini Helium (High)"`。想让 worker 用更高思考深度时，改传 `Model: "Gemini Helium (XHigh)"` 即可；档位与覆盖行为可能随 `agy` 版本变化，升级后请用同样的方法检查 `transcript.jsonl` 核对。

## License

[MIT](LICENSE)
