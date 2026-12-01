---
name: default-tdd
description: "The default skill an engineer agent follows when its dispatcher (`execute-tdd` or `execute-issue`) hands it a task and no type-specific handler (`agent-skill/<task.type>/`) applies. It guides the agent to produce exactly that one task's artifact from the task's own fields + the project's standing conventions, run the task's command, and self-verify the result against the task's acceptance (red / green / compiles) before handing back. It is the playbook, not the engineer — the agent is the engineer; this skill is the procedure it follows for one task."
---

<!-- installed by trust-me-bro-ai install-tools — re-run it instead of editing this file -->

Read `trust-me-bro-ai/skills/agent-skill/default-tdd/SKILL.md` and follow it.
