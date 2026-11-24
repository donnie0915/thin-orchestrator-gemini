# thin-orchestrator-gemini

[thin-orchestrator](https://github.com/donnie0915/thin-orchestrator)（Claude Code 版）的 Antigravity（`agy`）改写版：
**主会话只规划、写 brief、做验收；便宜的 worker 子代理负责仓库探索、实现、测试、调试。**
成本规则与原版一致：只在实现循环很长时才委派、同一工作区只有一个 writer、派发后等待而不轮询、一次批量验收、返工用 `send_message` 发给同一个 worker。

## 模型分工（Gemini 4）

| 角色 | 模型 | 备注 |
| --- | --- | --- |
| 主会话：规划 / 验收 | **Neon**（默认 high，疑难用 xhigh） | AI Pro 即可用；账号有 AI Ultra 时，最难的架构、跨代码库深度排错用 **Carbon** |
| worker：实现 / 测试 / 调试 | **Hydrogen**（`hydrogen-builder`） | 快速执行者，默认 high |
| 可选：事实敏感的复查、合规检查 | **Argon** | 幻觉最少、偏保守；subagent 钉不到 Argon，要另开一个只读 `agy --model gemini-4-argon-*` 会话 |

价格和效果判断以你自己的笔记为准，本 skill 不写价格。

## 里面有什么

这是一个 agy **插件**（agy 的自定义 subagent 只从插件的 `agents/` 目录加载，所以 skill 和 worker 打成一个插件）：

```
plugin.json
agents/hydrogen-builder.md                      # worker：subagent: true，model: flash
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

> 用 thin-orchestrator-gemini：<任务描述>。你只做规划和验收，实现派给 hydrogen-builder。

skill 自带"规模门槛"：改动不到 3 个文件、或一次写完就能交的小任务，主会话会直接做，不派 worker。

## 与 Claude Code 版的差别

| Claude Code | Antigravity |
| --- | --- |
| `~/.claude/agents/flash-builder.md`，`model: sonnet` | 插件里的 `agents/hydrogen-builder.md`。`model` **只认档位** `flash` / `pro` / `inherit`；写具体 id（如 `gemini-4-hydrogen-high`）会被加载器拒绝（`Invalid model tier`），整个 agent 被跳过 |
| `disallowedTools: Agent` | `tools:` 白名单里不放 `invoke_subagent` / `define_subagent` |
| Agent 工具 + `subagent_type` | `invoke_subagent`，`TypeName: hydrogen-builder`，`Workspace: inherit` |
| SendMessage 返工 | `send_message`，Recipient 填 worker 的 conversation id |
| `isolation: "worktree"` | `Workspace: "branch"`（新的隔离克隆） |
| worker 完成自动通知 | worker 用 `send_message` 回报；agent 文件里要求它全程不发进度、结束时发且只发一份报告 |
| 无 | 不要用 `run_workflow`、`/swarm`、`define_subagent`，除非用户明确要求 |

## 档位实测（Google AI Pro 账号，agy 1.5.16）

读 subagent 对话记录 `brain/<id>/.system_generated/logs/transcript.jsonl` 里每步的 `model` 字段：

| agent 的 `model:` | worker 实际运行的模型 |
| --- | --- |
| `flash` | `gemini-4-hydrogen-tiered-high`（Hydrogen，high） |
| `pro` | `gemini-4-hydrogen-tiered-xhigh`（Hydrogen，xhigh） |
| `inherit` | 与主会话相同（实测主会话为 `gemini-4-neon-low` 时 worker 也是它） |

所以 `hydrogen-builder` 用 `flash`。想让 worker 用 xhigh 就改成 `pro`；档位到模型的映射由 Google 决定，换账号或版本后请用同样的方法再核对。
