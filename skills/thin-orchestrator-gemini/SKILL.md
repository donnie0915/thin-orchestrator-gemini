---
name: thin-orchestrator-gemini
description: 用于较大的多文件功能、重构、迁移或按已有计划实施：主会话（Gemini 4 Neon，账号有 Ultra 时用 Carbon）负责设计、写任务说明和最终验收，helium-builder 子代理（Gemini Helium）负责仓库探索、实现、测试和调试。一句话能改完的小修改、纯问答、用户明确要求不委派时跳过。helium-builder 自身不得使用本 skill。
---

# 主会话规划，helium-builder 实现，主会话验收

本 skill 只规定工作流。主会话用哪个模型由用户在启动或 `/model` 里选；`agents/helium-builder.md` **故意省略** `model` 字段
（frontmatter 中写任何档位——包括 `flash` 或 `inherit`——都会覆盖调用参数），由主会话在调用 `invoke_subagent` 时显式传入 `Model: "Gemini Helium (High)"` 指定 worker 模型。

## 模型分工

| 角色 | 模型 | 说明 |
| --- | --- | --- |
| 主会话：规划 / 验收 | Gemini 4 **Neon**（默认 high，疑难用 xhigh） | AI Pro 可用的主力。账号有 AI Ultra 时，最难的架构、跨代码库深度排错改用 **Carbon** |
| worker：实现 / 测试 / 调试 | **Gemini Helium**（`helium-builder`，派发时显式指定 `Model: "Gemini Helium (High)"`） | 快速执行者，疑难实现可选 `Gemini Helium (XHigh)` |
| 可选：事实敏感的复查、合规检查 | Gemini 4 **Argon** | 幻觉最少、偏保守。若当前模型目录不含 Argon，另开一个 `--model gemini-4-argon-*` 的只读会话，把 diff 和验收标准交给它（见 verification.md 第 5 节） |

不要在 skill 里估价或承诺省多少钱；要衡量成本，用实际用量记录。

## 流程形状

主会话的 token 只花在杠杆最高的地方：架构、验收标准、实质风险、最终验收。
契约定好之后，helium-builder 负责范围内的仓库探索、实现、测试、调试和常规浏览器/视觉 QA。

一个正常阶段的根会话形状：**一次规划 → 一次派发给一个 worker → 一次等待 → 一次批量验收 → 一次最终回复**。
这是形状，不是跳过证据或在结果没对之前就停下的理由。只有具体阻塞或架构、安全、生产风险才增加主会话的工作。
不要为了"看进度"产生任何根会话活动。

## 1. 判断规模

读相关的仓库指引和当前请求，保留已有的工作。判断是：直接小修、有边界的构建、还是大型多阶段项目。
派发前先过这道门槛，**两条都满足才派 worker**：

- 预计改动 3 个文件以上，或要新建一个完整的模块/页面；
- 实现过程需要**反复**读仓库文件、跑测试、看报错再改，而不是一次写完就交。

任一条不满足，主会话直接做完，不要走这套委派流程。委派有固定开销（worker 全新上下文、写 brief、验收整个 patch），
会吃掉便宜模型的单价优势；省钱只发生在实现循环本身很长的任务上。

较大的构建，先说清楚主会话负责什么、helium-builder 实现什么。

沿用用户已有的授权和决策。用户明确要求"规划并实现"，就已授权范围内的流程，不需要每个阶段再问一次。
只问仓库里无法确定的实质性产品/风险决策。只要求规划时，不实现。

## 2. 确认 worker 可用

helium-builder 是本 skill 所在插件（`thin-orchestrator-gemini`）带的 subagent 类型。派发时调用 `invoke_subagent`，
`TypeName` 填 `helium-builder`，并**显式传 `Model: "Gemini Helium (High)"`**（不可省略，否则会继承主会话模型）；
如果工具报 `subagent "helium-builder" not found`，插件没装好或被禁用
（`agy plugin list` / `agy plugin enable thin-orchestrator-gemini`）。此时完成规划后停下，报告原因。
**不要**用 `self`、`research` 或 `define_subagent` 现定义一个来代替：`self` 默认继承主会话的模型且没有 worker 的约束提示词，省成本与隔离边界的前提就没了。

## 3. 先设计，再拆分

读 [references/planning.md](references/planning.md)。已有批准的设计/spec 和阶段计划就复用
（项目自带的计划都算），不另写一份竞争性的 spec，也不强迫迁移框架。

新工作写一份规模适当的设计：目标、非目标、仓库证据、重要的备选方案、接口、失败行为、风险、验收标准。
共享契约先于依赖它的实现。架构、鉴权/安全、多租户、支付、密钥、影响生产的决策由主会话做，
不要用一句含糊的"把它做出来"丢给 worker。

## 4. 阶段计划与可执行 brief

默认产物目录：`docs/agent-work/<feature>/`（项目已有约定则沿用）。模板按需使用：
[spec](templates/spec.md)、[task-brief](templates/task-brief.md)、
[task-report](templates/task-report.md)、[checkpoint](templates/checkpoint.md)。

写按依赖排序的阶段计划。契约稳定时，每个阶段优先一个端到端的垂直 bundle。
每个 worker 任务要有：精确契约、有边界的文件范围、可测试的结果、验证命令。
写 brief 前读 [references/verification.md](references/verification.md)：验证必须包含至少一条**行为证据**
（不只是能编译）；项目有 `docs/agent-work/VERIFY.md` 就引用它而不重抄，没有或缺本模块时让 worker 顺带补充；
默认要求**最小改动**。
内部的探索、实现、测试、调试、常规 UI 验证留给 worker；主会话不在计划里写完整实现。
清晰契约之内的长任务没问题，但不要让它跨越未知的架构边界。

只在真实的依赖或独立验收边界拆任务，不为了进度可见性、不为每个函数或每个五分钟步骤拆。
先完成早期阶段，等前面的接口稳定后再细化后面的 brief。

## 5. 派发后放手

读 [references/execution.md](references/execution.md)。

- 派发前记录 baseline：`git status --porcelain`、分支/HEAD、未跟踪文件清单（非 Git 目录则记录相关文件快照）。
- 调用 `invoke_subagent`：`TypeName: "helium-builder"`，`Model: "Gemini Helium (High)"`（疑难实现可选 `"Gemini Helium (XHigh)"`，**禁止省略 `Model`**），`Workspace: "inherit"`，prompt 写完整 brief，再加最少必要的共享上下文：
  契约、任务 ID、工作目录、baseline、依赖产物、报告路径。worker **看不到**本会话历史，决策必须写进 brief。
  不转发整段对话、不重复做仓库调查、不转发冗长日志。**记下返回的 conversation id**：返工要用它。
- 默认当前工作区只有**一个** writer。worker 持有的路径主会话不改。
  只有计划明确标注为独立、写入范围不重叠的任务，才允许第二个 writer，并且要用 `Workspace: "branch"`（新的隔离克隆）。
- 派发后等 worker 的 `send_message` 报告。不读它的 transcript、不轮询、不索要进度、不打断健康的运行、不做重叠的仓库工作。
  等待期间可以做不重叠的事，或直接结束本回合。等待时间长本身不说明它卡住了。
- 返工或补充信息**必须**用 `send_message`（Recipient 填该 worker 的 conversation id）发给同一个 worker，
  **禁止为同一个任务包另调一次 `invoke_subagent`**：新 worker 要重新付一遍全新上下文的固定开销，还会丢掉上一轮已经建立的理解。
  只有确实无关的新任务包才开新 worker。

## 6. 审查实际结果

读 [references/review.md](references/review.md)。worker 完成等于**待审**，不等于已接受。
对照记录的 baseline 审查实际 patch，包括未跟踪的新文件和既有改动。检查工作区状态之前，不要把 HEAD 当 baseline。

在**一次**批量审查里用两个视角：规格符合度，然后是代码质量/安全。看实际 diff 和 worker 的证据。
只在证据缺失、失败有可能、或风险需要独立确认时做针对性抽查。不要例行重跑整套测试，也不要重复已有产物的视觉 QA。
抽查手段按从便宜到贵的顺序选：读 worker 的证据 → 跑它给出的验证命令 → 读关键代码。
**主会话不要自己写验证代码、参考实现或对拍脚本**——那是实现工作，用主会话的单价写一次性脚本是最贵的做法。
确实需要独立实现来交叉验证时，把这件事也写成 brief 派给 worker，主会话只判断对比结果。

两个视角都通过、相关验证都成功才接受。需要修改时，把所有精确到文件的问题一次性用 `send_message` 发给同一个 worker。
默认最多一轮返工，然后接受，或明确重新评估范围和风险。第二轮只留给下面"高风险例外"里的实质未决问题。
同一类审查问题第二次出现时，按 verification.md 第 4 节向用户提议一条硬规则（lint/架构测试/测试），而不是加文字说明。

## 7. 集成、checkpoint、收尾

主会话按顺序集成已接受的依赖，遵守用户已有的 Git 权限。阶段完成不是自动 commit、合并、push、部署
或执行生产迁移的理由。共享工作区的修改已经在工作区里，不要虚构一次分支合并。

只在真实的集成边界、且能比 worker 已接受的证据多覆盖一些时，才跑跨任务检查。
在有意义的可恢复边界（不是每个回合）更新计划和一份简短的 `CHECKPOINT.md`：已接受的工作、当前 diff/工作区、
契约决策、待办任务、worker 名称与 conversation id、审查状态、确切的恢复动作。

最终回复说明：做了什么、实际通过了什么、遗留限制。不要根据任务数或耗时估算省了多少钱。

## 不要用的东西

`run_workflow`（workflow 脚本）、`/swarm` 和 swarm 工具、`define_subagent`：**除非用户明确要求，否则不用**。
它们各自再开一批 agent，每个都单独消耗额度，和"一个 writer、一次等待、一次验收"的形状相反。

## 高风险例外

只在证据显示存在实质风险时，才扩大主会话的调查、检查或返工轮次：架构、认证/授权、支付、多租户、密钥、
破坏性迁移、生产行为、高影响的共享基础设施。扩大时说明理由。
高风险不是轮询进度、重复实现或例行重跑的理由。
需要深度挑错时，优先用 verification.md 第 5 节的只读对抗式复查，而不是主会话自己深挖。
