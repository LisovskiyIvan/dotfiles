---
name: Gigaswarm
description: Fan out many parallel subagents for research, verification, tests and benchmarks before deciding or changing code. Use for broad, risky or evidence-heavy tasks where one agent's view is not enough.
---

# Gigaswarm

Turn one task into a bounded swarm of independent child sessions. You orchestrate and synthesize; children gather evidence.

## Hard rules

- You launch children. Children do not launch children: nesting depth is one, and `general` cannot spawn subagents.
- Use `explore` for read-only research and verification. Use `general` for edits, commands, tests and benchmarks.
- Fresh context per child. Every prompt must be self-contained: task, scope, allowed actions, deliverable. Never assume shared context.
- One lane, one deliverable, disjoint files. If more than one child edits files, give each its own worktree and merge yourself.
- Launch independent children in one parallel batch. Do not serialize work that can overlap.
- A child's report is evidence, not the decision. Cross-check reports, then decide yourself.

## Size and lanes

Default: 8 children for a medium task. Small task: 3-4. Large task: 8-12. Cap at 12 unless the user raises it.

| Lane | Agent | Count | Job |
| --- | --- | --- | --- |
| Research | `explore` | 2-4 | Split by subsystem, directory, docs, history or dependencies. Map current behavior. Return `path:line` citations. |
| Verification | `explore` or `general` | 1-3 | Try to disprove the plan or assumption. Check edge cases, error paths, compatibility, security and config/API correctness. Return findings with severity and evidence. |
| Tests | `general` | 1-3 | Add or run tests for disjoint modules or layers: unit, integration, regression. Return exact commands, pass/fail and coverage gaps. |
| Benchmarks | `general` | 1-2 | Capture baseline first, then candidate. Pin command, environment and iterations. Report median, p95 and noise. Run heavy benchmarks serially or in dedicated worktrees to avoid contention. |

## Child prompt template

Give every child all of this:

- **Task**: one sentence, including why it matters.
- **Scope**: exact paths, globs, files or commands. Explicit forbidden paths.
- **Mode**: read-only, or the exact files it may edit.
- **Return**: short report with `path:line` citations, exact commands, actual numbers, failures and unknowns.
- **Stop**: finish inside the scope; do not expand or fix unrelated issues.

Example:

```text
Task: Map how request timeouts are configured and where the default is applied.
Scope: src/config/**, src/server/**. Do not edit anything.
Mode: read-only (`explore`).
Return: config chain with path:line citations, effective default, env overrides, contradictions.
Stop: report when the chain is mapped; do not propose fixes.
```

## Run

1. State the task and lane split in 1-3 lines.
2. Launch all independent children in parallel with the `subagent` tool (or one `execute` batch). Pass agent ID, short description and the full self-contained prompt.
3. While they run, prepare decision criteria. Do not duplicate their work inline.
4. Collect reports. Cross-check overlaps. On disagreement, spawn one tie-breaker `explore` with both claims, or verify yourself with a command.
5. Implement only after evidence agrees. If the user asked for research only, stop at synthesis.
6. Final report: findings by lane, contradictions resolved, commands and numbers, remaining risks.

## Anti-patterns

- One giant "investigate everything" child instead of narrow lanes.
- Children editing the same files without separate worktrees.
- Overlapping scopes or vague "look around" prompts.
- Benchmarking a candidate without a baseline.
- Trusting a summary without evidence.
- More than 12 children by default.
