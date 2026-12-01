---
name: execute-issue
description: Runs one issue-fix folder's TDD tasks. Invoked pointed at a `work/Issue/<NN>-<slug>/` that define-task staged; drains its `Backlog/` in dependency order, running each task through its skill (`agent-skill/<task.type>/` handler, else `agent-skill/default-tdd`) — itself, or by spawning a `tdd-engineer` agent, in the mode the user picks at the start — and accepting by the task's own acceptance (red / green / all-green). It is the loop / dispatcher — it never works a task from its own understanding. Halts and asks the user on any blocking gap; there is no report, and when the queue is drained the run simply ends (no next stage).
---

# Execute Issue

## Purpose

Run the TDD tasks `define-task` staged for one issue fix. Invoked pointed at a single `work/Issue/<NN>-<slug>/` folder; drain that folder's `Backlog/` through the red→green loop, one task at a time in dependency order.

This skill is the **loop / dispatcher** for an issue fix. It never works a task from its own understanding: each task goes through an engineer skill — a type handler at `agent-skill/<task.type>/` if one exists, otherwise `agent-skill/default-tdd` — run either by this agent itself or by a spawned `tdd-engineer` agent (see *Choose the mode*), and the result is accepted against the task's own `acceptance`. The task carries everything needed (define-task's self-sufficiency bar).

## Procedure

### Choose the mode — once, at the start of the run

Check whether a `tdd-engineer` agent is installed (by `initialize`'s installer) and this tool can spawn it. Then ask the user to pick one mode, as a choice:

| mode | how each task runs | for it | against it |
|---|---|---|---|
| 1 — one context | you follow the task's skill yourself | fewest tokens | this context grows with every task; whoever wrote a test also writes the code that makes it pass |
| 2 — a fresh `tdd-engineer` per task | you spawn the agent for each task | faster; keeps this context small; you review the engineer's work, not your own | more tokens — each spawn loads the skill again |

No `tdd-engineer` available → say so and drop mode 2 from the choice: the user picks mode 1, or stops to install the agent first. Never stand in a generic agent for it.

### The loop

Build the queue from every task in the pointed-at `work/Issue/<NN>-<slug>/Backlog/` (define-task authored them — `00-check-test` first, a `regression` gate last), then repeat:

**1. Pick the next task** — scan by `NN` and take the **first** `pending` task whose `depends_on` are all `done`. Always the topmost runnable one.

- No `pending` left → **DRAINED** (see Stop & end).
- `pending` remain but none runnable (every one has an unmet or `failed` `depends_on`) → **DEADLOCK** (see Stop & end).

**2. Pre-flight checklist** — every task:

- [ ] `depends_on` are all `done`
- [ ] read the task in full (`contract` / `cases` / `pseudocode` / `targets` / `assume` / `command` / `acceptance`)
- [ ] confirm `assume` holds — the pre-state is really there. If it doesn't → **BLOCKED** (see Stop & end); don't guess the missing pre-state
- [ ] **`00-check-test`** — its `acceptance` is the project's existing suites all green **before any change is made**. A red baseline is a halt: new code on an already-broken baseline makes later failures impossible to attribute
- [ ] set `status` → `in_progress`; stamp `startedAt` = now (ISO 8601). Don't sync yet — one sync per task, at close-out

**3. Dispatch** — pick the engineer skill, then run it in the chosen mode. Either way the task goes through the skill, never from your own understanding of it.

- [ ] **skill** = the handler at `agent-skill/<task.type>/` if it exists (its type-specific format layers on top of the plain flow), otherwise `agent-skill/default-tdd`
- [ ] **mode 1** — follow the skill yourself on this one task: write the artifact, run the task's `command`, and **self-verify the result meets the task's `acceptance`**
- [ ] **mode 2** — spawn the `tdd-engineer` agent and hand it only the task file path, plus the handler path when one applies. Where the tool lets you pick the spawn's model (Claude Code), pick it by the task's `effort`: `low` → haiku, `med` → sonnet, `high` → opus. Its rules and report shape live in its own definition — don't repeat them in the prompt

**4. Wait** — in mode 2, for the engineer's report.

**5. Accept the result** — re-check the agent's result against the task's **own `acceptance`**. In mode 2, re-run the task's `command` yourself — it runs only that file or function — and judge by that run, not by the report alone:

- a **test task** is expected **RED** — a correctly-red test (e.g. a compile/import error because the function isn't written yet) is a **PASS**, not a failure. Don't "fix" it here; its paired code task turns it green.
- a **code task** is expected **GREEN**; a **`regression` / check task** is expected to run its whole suite green.
- matches `acceptance` → pass, continue.
- doesn't match → **FAILURE** (see Stop & end): set `status` → `failed`, stamp `finishedAt`, and **sync** the task (if set up — see *Sync to the board*).
- while accepting, look over the code/test the engineer wrote. If a coding pattern recurs and is **not** already a rule in `code-standards.md`, note the location where it appears; it feeds the `candidate` in step 6.

**6. Close-out checklist** — every task:

- [ ] set `status` → `done`; stamp `finishedAt` = now; **sync** the task (if set up — see *Sync to the board*)
- [ ] **every** non-blocking issue found this task → `self-report`: a recurring pattern that isn't a rule yet goes as a `candidate` (with its `places` list); other issues go as a `problem`

→ back to step 1.

### Sync to the board

Read the `<!-- syncTarget: <name> -->` marker in `issue.md` (define-task records which board it pushed to). Unset → skip (sync is opt-in). Set → push each task to that board **once, at close-out / failure** (steps 6 / 5) — the single sync carries its final `status`, `startedAt`, `finishedAt`, and actual time. Run its engine on the one task:

`sync-task/sync-task-<syncTarget>/sync-task.sh <that task's .json>`

It updates only that card (idempotent). **Don't** sync on pickup (`in_progress`) — one sync per task, not per transition.

### Stop & end

There is **no report** for an issue run — no `scenario.html` exists; status is read straight from the task files. So none of these refreshes anything — each halt just does its row's action and waits for the user. The core rule is *while a runnable task remains, run it* — these are the cases where the run is **done** or **can't proceed**.

| Outcome | When | Action |
| --- | --- | --- |
| **DRAINED** | no task left (step 1) | tell the user the run is done (all tasks green) and list this run's self-learn items (headlines + tier). **The run ends — there is no next stage**: the `regression` task already ran the full suite + api-test as its `command`. |
| **DEADLOCK** | tasks remain but none runnable — every `pending` has an unmet or `failed` `depends_on` (step 1) | do **6.1 Problems and Decisions**; tell the user which task is blocked and why; wait — don't guess |
| **BLOCKED** | an `assume` doesn't hold, or the command cannot produce its declared verdict because a prerequisite is unavailable (steps 2 / 5) | do **6.1 Problems and Decisions**; tell the user to supply/repair the missing pre-state; wait — don't guess it |
| **FAILURE — baseline red** | `00-check-test` actually completes before any dependency/source change and the existing suite is red (step 5) | invoke `self-report(kind: issue)` with the failing baseline evidence; do **6.1 Problems and Decisions**; tell the human and wait |
| **FAILURE** | any later task result ≠ that task's `acceptance` (step 5) | do **6.1 Problems and Decisions**; tell the human and wait — this is current issue work, not Tech Debt |

**6.1. Problems and Decisions** — before reporting DEADLOCK / BLOCKED / FAILURE, append one entry under the issue's single `## Problems and Decisions` section:

- `Timestamp` — ISO 8601
- `Task` — task id
- `Outcome` — DEADLOCK / BLOCKED / FAILURE
- `Problem` — what stopped the task
- `Evidence` — concise evidence, no secrets
- `Decision` — `Pending human decision`
- `Reason` — `Pending human decision`
- `Tech debt` — returned entry id; completed red `00-check-test` only

After the human decides, update `Decision` and `Reason` in the same entry. Do not add `Resume Context`, put error text in task JSON, or automatically retry / resume / re-plan.

### `self-report` is improve, not fix

`self-report` carries **non-blocking improvement** observations only — e.g. "this pattern keeps getting hand-written; promote it to a `code-standard`?" or "this type recurs and needs special handling; add an `agent-skill/<type>/` handler?". **Blocking** outcomes (DEADLOCK / BLOCKED / FAILURE above) are never silently logged — they halt the run and ask the user right away.

The exception is a completed red `00-check-test`: invoke `self-report(kind: issue)` because the baseline was broken before this issue made a change, record its id in `issue.md`, then halt. A missing prerequisite is BLOCKED; a later failure belongs to the current issue — neither becomes Tech Debt automatically.

## References

- bridge: `maintenance/define-task/SKILL.md` (`## Layout`) — owns the `work/Issue/<NN>-<slug>/Backlog/` folder layout this run drains (`00-check-test` first, `regression` last); execute-issue is pointed at one such folder, it does not author it.
- cross-ref: `tech-stack/code-standards.md` — checked while accepting (step 5) to see whether a recurring pattern is already a rule, before reporting it as a `candidate`.

## Trigger Skill

- `agent-skill/default-tdd` — the engineer skill the agent follows; the always-present default. A project may add a type-specific `agent-skill/<task.type>/` handler that overrides it for that type (step 3) — that handler is added to `file-map.html` only when it actually exists.
- `tdd-engineer` agent (no file-map edge) — spawned per task in mode 2 (step 3); its definition is `initialize/agents/tdd-engineer.md`, installed by `initialize`.
- self-report — non-blocking **improvement** observations (step 6): a recurring code pattern as a `candidate`, other issues as a `problem`; a completed red `00-check-test` is reported as pre-existing app-code Tech Debt (`kind: issue`).
- sync-task — at a task's close-out / failure, push that one task to the board named by `issue.md`'s `syncTarget` marker (define-task records it) via its `sync-task-*` engine; skipped when no sync-task skill is installed.

## Writes To

- define-task's task files in `work/Issue/<NN>-<slug>/Backlog/` — advances each task's `status` (`pending` → `in_progress` → `done` / `failed`) and stamps `startedAt` (pickup) / `finishedAt` (close-out) as the loop runs; touches no other field.
- define-task's `work/Issue/<NN>-<slug>/issue.md` — records blocking evidence and the human's decision / reason.

## Role & Boundary (Read Before Editing)

This skill owns the **issue-fix execution loop**: pointed at one `work/Issue/<NN>-<slug>/`, it drains that folder's `Backlog/` — pick the topmost runnable task, run the pre-flight / dispatch / close-out checklist, run the task through a skill (`agent-skill/<task.type>/` handler, else `agent-skill/default-tdd`) in the mode the user picked (itself, or a spawned `tdd-engineer`), and accept each task by its own `acceptance` (red / green / all-green). It does NOT author tasks (`define-task`), does NOT work a task from its own understanding (every task goes through the dispatched skill — run by this agent in mode 1, by a spawned `tdd-engineer` in mode 2), does NOT stage test data / seeds / stubs (anything needing them belongs to the workflow loop), and does NOT own the `work/Issue/` layout (`define-task`). It stamps `startedAt` / `finishedAt` and, when `issue.md` names a `syncTarget`, pushes each finished task to that board (`sync-task-*`), but does NOT own the sync mechanics (`sync-task`). There is no report and no stage handoff — a DRAINED run simply ends. On a blocking halt, it records the problem and the human's decision in `issue.md` and never resumes or re-plans automatically.

For anything outside this boundary, see the Responsibility map in `workflow/SKILL.md`.
