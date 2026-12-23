# thin-orchestrator-gemini

English | [简体中文](README.zh-CN.md)

**Your expensive model thinks. Your fast model types.**

A [Google Antigravity](https://antigravity.google/) (`agy`) plugin port of [thin-orchestrator](https://github.com/donnie0915/thin-orchestrator) (originally for Claude Code) that splits larger coding tasks between two Gemini tiers:

- **Main session** (Gemini 4 Neon, or Carbon for the hardest architecture/debugging) — designs, writes the task brief, reviews the actual diff, and decides whether to accept.
- **`helium-builder` subagent** (Gemini Helium) — explores the repo, implements, runs tests, debugs, and hands back one report.

The main session's tokens go only where leverage is highest: architecture, acceptance criteria, real risk, and the final verdict. The long, noisy edit → test → fix loop runs on Gemini Helium.

## How it works

```text
 you ──▶ main session (Gemini 4 Neon / Carbon)
           │ 1. size the work — is delegation worth the overhead?
           │ 2. design + write one precise brief
           │ 3. dispatch ONE helium-builder (Model: "Gemini Helium (High)"), then wait
           ▼
         helium-builder (Gemini Helium)
           │ explore → implement → test → fix → … → send_message (one report)
           ▼
         main session
           │ 4. one batched review: spec compliance + quality/security
           │ 5. accept, or send all fixes back to the SAME worker (max ~1 round)
           ▼
         final reply: what was done, what actually passed, what's left
```

A normal phase is: **one plan → one dispatch → one wait → one review → one reply.**

## Model roles (Gemini)

| Role | Model | Notes |
| --- | --- | --- |
| Main session: plan / review | Gemini 4 **Neon** (default `high`, `xhigh` for hard tasks) | Mainstay on AI Pro; use **Carbon** on AI Ultra for the hardest architecture or cross-codebase debugging |
| Worker: implement / test / debug | **Gemini Helium** (`helium-builder`) | Fast executor; dispatched explicitly with `Model: "Gemini Helium (High)"` (`XHigh` for tough builds) |
| Optional: fact-sensitive / compliance review | Gemini 4 **Argon** | Lowest hallucination, conservative; if Argon isn't in your active model catalog, run a separate read-only `agy --model gemini-4-argon-*` session |

This skill does not estimate prices or promise percentage savings — track actual usage to measure cost.

## When it delegates — and when it doesn't

Delegation has a fixed overhead: a fresh worker context, writing the brief, and reviewing the entire patch. The skill only delegates when **both** hold:

1. The change touches **3+ files**, or creates a whole new module/page; and
2. Implementation needs **repeated** read → test → fix cycles, rather than a single write.

Otherwise the main session handles it directly. Savings only appear when the implementation loop itself is long.

## Key rules

- **One writer per workspace.** A second parallel writer is allowed only for explicitly independent tasks with non-overlapping paths, using `Workspace: "branch"` (an isolated clone).
- **Hands off while waiting.** No polling, no reading worker transcripts, no progress nudges, no overlapping edits.
- **Rework goes to the same worker** via `send_message` (using its conversation ID) — never spawn a fresh worker for the same task bundle.
- **Done ≠ accepted.** Only the main session can accept. Review the actual diff against a recorded baseline, including untracked files, and require **behavioral evidence** (not just "it compiles").
- **Cheap verification first:** read worker evidence → run its verification commands → read key code. The main session does not write throwaway reference scripts.
- **No substitutes.** If `helium-builder` is missing or disabled, stop after planning instead of falling back to `self`, `research`, or `define_subagent`.
- **No extra orchestration frameworks.** Do not use `run_workflow`, `/swarm`, or `define_subagent` unless explicitly requested.
- **No automatic Git or production actions.** No commit, merge, push, deploy, or production migrations without explicit user approval.
- **High-risk exception.** Auth, payments, secrets, multi-tenancy, destructive migrations, and production behavior justify deeper scrutiny or an adversarial read-only review.

## Install

### Directly from GitHub (recommended)

```bash
agy plugin install https://github.com/donnie0915/thin-orchestrator-gemini
```

### From a local clone

```bash
git clone https://github.com/donnie0915/thin-orchestrator-gemini.git
cd thin-orchestrator-gemini
./install.sh               # installs to ~/.gemini/config/plugins/thin-orchestrator-gemini/ and enables it
./install.sh /path/to/home # installs to another HOME (e.g. an isolated agy profile)
```

`install.sh` is equivalent to:

1. Copying `plugin.json`, `agents/`, and `skills/` into `~/.gemini/config/plugins/thin-orchestrator-gemini/`;
2. Running `agy plugin validate ~/.gemini/config/plugins/thin-orchestrator-gemini` (should report `skills 1 · agents 1`);
3. Running `agy plugin enable thin-orchestrator-gemini` (`plugins.thin-orchestrator-gemini.enabled = true` in `~/.gemini/config/config.json`).

Start a new `agy` session after installing so the skill and `helium-builder` subagent are loaded. If you want the skill scoped to a single repo, you can copy `skills/thin-orchestrator-gemini/` into that project's `.agents/skills/`, while keeping the plugin enabled for the `helium-builder` subagent.

## Usage

Select **Gemini Neon** in `agy` (`/model`), then describe a larger task (or invoke `/thin-orchestrator-gemini` explicitly):

> Use thin-orchestrator-gemini: plan and implement CSV export for the orders page with tests. Keep planning and review in the main session and delegate implementation to helium-builder.

To keep everything in the main session for a specific request, say so (e.g. "don't delegate").

## Layout

```text
plugin.json                                     # plugin manifest
agents/
  helium-builder.md                             # worker: subagent: true, intentionally omits `model`
skills/thin-orchestrator-gemini/
  SKILL.md                                      # core workflow
  references/                                   # planning.md, execution.md, review.md, verification.md
  templates/                                    # spec.md, task-brief.md, task-report.md, checkpoint.md
install.sh                                      # local installer + validator
```

Work artifacts default to `docs/agent-work/<feature>/` in your project (with an incremental `docs/agent-work/VERIFY.md`), unless the project already has its own convention.

## Differences from the Claude Code edition

| Claude Code (`thin-orchestrator`) | Antigravity (`thin-orchestrator-gemini`) |
| --- | --- |
| `~/.claude/agents/flash-builder.md`, `model: sonnet` | Bundled `agents/helium-builder.md`. Frontmatter `model` **only accepts tiers** (`inherit` / `flash_lite` / `flash` / `pro`); specific model names like `gemini-helium-high` or `Gemini Helium (High)` are rejected (`Invalid model tier`) and the loader skips the agent. Worse, setting **any** frontmatter `model` (even `flash` or `inherit`) overrides the `Model` argument on `invoke_subagent`. Therefore `helium-builder.md` **intentionally omits `model`**, and the skill passes `Model: "Gemini Helium (High)"` explicitly on dispatch |
| `disallowedTools: Agent` | `tools:` allowlist omits `invoke_subagent` and `define_subagent` |
| `Agent` tool + `subagent_type` | `invoke_subagent` with `TypeName: "helium-builder"`, `Model: "Gemini Helium (High)"`, `Workspace: "inherit"` |
| `SendMessage` for rework | `send_message` with `Recipient` set to the worker's conversation ID |
| `isolation: "worktree"` | `Workspace: "branch"` (new isolated clone) |
| Automatic completion callback | Worker reports back via `send_message` exactly once upon completion (no progress chatter) |
| N/A | Avoid `run_workflow`, `/swarm`, and `define_subagent` unless explicitly requested |

## Model pinning measurements (`agy 1.6.3`)

Verified by inspecting the `model` field of each turn in the subagent's `brain/<id>/.system_generated/logs/transcript.jsonl`:

| Frontmatter `model:` in agent `.md` | `Model` argument on `invoke_subagent` | Actual model executed by worker |
| --- | --- | --- |
| `flash` | omitted or `"Gemini Helium (High)"` | `gemini-4-hydrogen-tiered-high` (`flash` still maps to Hydrogen and overrides the call arg) |
| `inherit` | `"Gemini Helium (High)"` | Same as main session (verified as `gemini-4-neon-low`; also overrides the call arg) |
| **omitted** | `"Gemini Helium (High)"` | **`gemini-helium-high`** (verified from a `gemini-4-neon-low` main session) |
| **omitted** | omitted | Same as main session (therefore **never omit** `Model` when dispatching) |

For tougher implementation bundles, pass `Model: "Gemini Helium (XHigh)"`. Tier mapping and override rules may change across `agy` releases — re-check `transcript.jsonl` after upgrading.

## License

[MIT](LICENSE)
