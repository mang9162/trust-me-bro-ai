---
name: execute-issue
description: "Runs one issue-fix folder's TDD tasks. Invoked pointed at a `work/Issue/<NN>-<slug>/` that define-task staged; drains its `Backlog/` in dependency order, running each task through its skill (`agent-skill/<task.type>/` handler, else `agent-skill/default-tdd`) — itself, or by spawning a `tdd-engineer` agent, in the mode the user picks at the start — and accepting by the task's own acceptance (red / green / all-green). It is the loop / dispatcher — it never works a task from its own understanding. Halts and asks the user on any blocking gap; there is no report, and when the queue is drained the run simply ends (no next stage)."
---

<!-- installed by trust-me-bro-ai install-tools — re-run it instead of editing this file -->

Read `trust-me-bro-ai/skills/maintenance/execute-issue/SKILL.md` and follow it.
