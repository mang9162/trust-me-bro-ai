---
name: execute-tdd
description: "Stage-4 of workflow. The central TDD execution loop. Drains the Setup + Backlog tasks authored by create-task in dependency order; for each task it runs a pre-flight / dispatch / close-out checklist, runs it through a skill (the type handler at `agent-skill/<task.type>/` if one exists, otherwise `agent-skill/default-tdd`) — itself, or by spawning a `tdd-engineer` agent, in the mode the user picks at the start — then accepts the result against the task's own acceptance (red / green / compiles). Halts and asks the user on a blocking gap (deadlock, failure, an assume that doesn't hold); refreshes the report and pauses when the queue is drained, then hands off to Stage 5."
---

<!-- installed by trust-me-bro-ai install-tools — re-run it instead of editing this file -->

Read `trust-me-bro-ai/skills/workflow/Stage-4/execute-tdd/SKILL.md` and follow it.
