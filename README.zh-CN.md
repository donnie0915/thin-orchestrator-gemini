# thin-orchestrator-gemini

[thin-orchestrator](https://github.com/donnie0915/thin-orchestrator)（Claude Code 版）的 Antigravity（`agy`）改写版：
**主会话只规划、写 brief、做验收；便宜的 worker 子代理负责仓库探索、实现、测试、调试。**
成本规则与原版一致：只在实现循环很长时才委派、同一工作区只有一个 writer、派发后等待而不轮询、一次批量验收、返工用 `send_message` 发给同一个 worker。

## 模型分工（Gemini）

| 角色 | 模型 | 备注 |
| --- | --- | --- |
| 主会话：规划 / 验收 | Gemini 4 **Neon**（默认 high，疑难用 xhigh） | AI Pro 即可用；账号有 AI Ultra 时，最难的架构、跨代码库深度排错用 **Carbon** |
| worker：实现 / 测试 / 调试 | **Gemini Helium**（`helium-builder`） | 快速执行者，派发时显式指定 `Model: "Gemini Helium (High)"`（疑难可选 `XHigh`） |
| 可选：事实敏感的复查、合规检查 | Gemini 4 **Argon** | 幻觉最少、偏保守；若当前模型目录不含 Argon，另开一个只读 `agy --model gemini-4-argon-*` 会话 |

价格和效果判断以你自己的笔记为准，本 skill 不写价格。

## 里面有什么

这是一个 agy **插件**（agy 的自定义 subagent 从插件的 `agents/` 目录加载，skill 和 worker 打成一个插件分发）：

```
plugin.json
agents/helium-builder.md                        # worker：subagent: true，故意省略 model（由调用方显式指定 Gemini Helium）
skills/thin-orchestrator-gemini/SKILL.md        # 流程 + references/ + templates/
```

## 安装

```bash
./install.sh               # 装到 ~/.gemini/config/plugins/thin-orchestrator-gemini/ 并启用
./install.sh /path/to/home # 装到另一个 HOME（例如 CodeHark 某个账号的隔离 home）
```

脚本做的事等价于手工：

1. 复制到 `~/.gemini/config/plugins/thin-orchestrator-gemini/`；
2. `agy plugin validate ~/.gemini/config/plugins/thin-orchestrator-gemini`（应显示 `skills 1 · agents 1`）；
3. `agy plugin enable thin-orchestrator-gemini`（即 `~/.gemini/config/config.json` 里 `plugins.thin-orchestrator-gemini.enabled = true`）。

只想给某个项目用时，也可以把 skill 单独放进项目的 `.agents/skills/thin-orchestrator-gemini/`，但 worker 仍必须来自插件。

## 使用

在 `agy` 里选 Neon（`/model`），然后说：

> 用 thin-orchestrator-gemini：<任务描述>。你只做规划和验收，实现派给 helium-builder。

skill 自带"规模门槛"：改动不到 3 个文件、或一次写完就能交的小任务，主会话会直接做，不派 worker。

## 与 Claude Code 版的差别

| Claude Code | Antigravity |
| --- | --- |
| `~/.claude/agents/flash-builder.md`，`model: sonnet` | 插件里的 `agents/helium-builder.md`。frontmatter 的 `model` **只认档位** `inherit` / `flash_lite` / `flash` / `pro`，写具体模型名（如 `gemini-helium-high` 或 `Gemini Helium (High)`）会被加载器拒绝（`Invalid model tier`），整个 agent 被跳过；且 frontmatter 中一旦写了 `model`（无论是 `flash` 还是 `inherit`），都会**覆盖**调用时传入的 `Model` 参数。因此 agent **故意省略 `model` 字段**，派发时由 `invoke_subagent` 显式传 `Model: "Gemini Helium (High)"` |
| `disallowedTools: Agent` | `tools:` 白名单里不放 `invoke_subagent` / `define_subagent` |
| Agent 工具 + `subagent_type` | `invoke_subagent`，`TypeName: "helium-builder"`，`Model: "Gemini Helium (High)"`，`Workspace: "inherit"` |
| SendMessage 返工 | `send_message`，Recipient 填 worker 的 conversation id |
| `isolation: "worktree"` | `Workspace: "branch"`（新的隔离克隆） |
| worker 完成自动通知 | worker 用 `send_message` 回报；agent 文件里要求它全程不发进度、结束时发且只发一份报告 |
| 无 | 不要用 `run_workflow`、`/swarm`、`define_subagent`，除非用户明确要求 |

## 模型指定实测（agy 1.6.3）

读 subagent 对话记录 `brain/<id>/.system_generated/logs/transcript.jsonl` 里每步的 `model` 字段：

| agent 的 `model:` | `invoke_subagent` 的 `Model` 参数 | worker 实际运行的模型 |
| --- | --- | --- |
| `flash` | 省略或 `"Gemini Helium (High)"` | `gemini-4-hydrogen-tiered-high`（`flash` 仍映射 Hydrogen 且覆盖调用参数） |
| `inherit` | `"Gemini Helium (High)"` | 与主会话相同（实测主会话为 `gemini-4-neon-low` 时仍跑它，同样覆盖调用参数） |
| **省略不写** | `"Gemini Helium (High)"` | **`gemini-helium-high`**（实测主会话为 `gemini-4-neon-low` 时生效） |
| **省略不写** | 省略 | 与主会话相同（因此派发时**不要省略** `Model` 参数） |

因此 `helium-builder` 故意不写 `model:`，由 `SKILL.md` 强制主会话派发时传 `Model: "Gemini Helium (High)"`。想让 worker 用更高思考深度时，改传 `Model: "Gemini Helium (XHigh)"` 即可；档位与覆盖行为可能随 `agy` 版本变化，升级后请用同样的方法检查 `transcript.jsonl` 核对。
