---
name: api-test
description: "Stage-5 of workflow. Author the `03-Api-test/` tasks into the project's api-test files and run them, one task at a time in dependency order — the agent running this skill authors each file itself, no dispatch to an engineer agent. Accepts each task against its own `acceptance`; halts and asks the user on a blocking gap (deadlock, failure, an `assume` that doesn't hold); refreshes the report and pauses for Stage 6 when the queue is drained."
---

<!-- installed by trust-me-bro-ai install-tools — re-run it instead of editing this file -->

Read `trust-me-bro-ai/skills/workflow/Stage-5/api-test/SKILL.md` and follow it.
