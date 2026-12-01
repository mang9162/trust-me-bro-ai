---
name: execute-tdd
description: Stage-4 of workflow. The central TDD execution loop. Drains the Setup + Backlog tasks authored by create-task in dependency order; for each task it runs a pre-flight / dispatch / close-out checklist, runs it through a skill (the type handler at `agent-skill/<task.type>/` if one exists, otherwise `agent-skill/default-tdd`) — itself, or by spawning a `tdd-engineer` agent, in the mode the user picks at the start — then accepts the result against the task's own acceptance (red / green / compiles). Halts and asks the user on a blocking gap (deadlock, failure, an assume that doesn't hold); refreshes the report and pauses when the queue is drained, then hands off to Stage 5.
---

# Execute TDD

## Purpose

Stage 4. Take the atomic tasks create-task authored into `01-Setup/` + `02-Backlog/` and run them through the TDD red→green loop, one task at a time in dependency order.

This skill is the **central loop / dispatcher**. It never works a task from its own understanding: each task goes through a skill — a type-specific handler (`agent-skill/<task.type>/`) or, by default, `agent-skill/default-tdd` (the plain TDD procedure) — run either by this agent itself or by a spawned `tdd-engineer` agent (see *Choose the mode*), and the result is accepted against the task's own `acceptance`. The task carries everything needed (create-task's self-sufficiency bar).

## Procedure

### Choose the mode — once, at the start of the run

Check whether a `tdd-engineer` agent is installed (by `initialize`'s installer) and this tool can spawn it. Then ask the user to pick one mode, as a choice:

| mode | how each task runs | for it | against it |
|---|---|---|---|
| 1 — one context | you follow the task's skill yourself | fewest tokens | this context grows with every task; whoever wrote a test also writes the code that makes it pass |
| 2 — a fresh `tdd-engineer` per task | you spawn the agent for each task | faster; keeps this context small; you review the engineer's work, not your own | more tokens — each spawn loads the skill again |

No `tdd-engineer` available → say so and drop mode 2 from the choice: the user picks mode 1, or stops to install the agent first. Never stand in a generic agent for it.

### The loop

Build the queue from the Setup + Backlog tasks, then repeat:

**1. Pick the next task** — scan top→down (Setup before Backlog, then by `NN`) and take the **first** `pending` task whose `depends_on` are all `done`. Always the topmost runnable one.

- No `pending` left → **DRAINED** (loop done — see Stop & pause).
- `pending` remain but none is runnable (every one has an unmet or `failed` `depends_on`) → **DEADLOCK** (see Stop & pause).

**2. Pre-flight checklist** — every task, regardless of type:

- [ ] `depends_on` are all `done`
- [ ] read the task in full (`contract` / `cases` / `pseudocode` / `targets` / `assume` / `command` / `acceptance`)
- [ ] confirm `assume` holds — the pre-state is really there (e.g. `00-env-setup` seeded the data). If it doesn't → **BLOCKED** (see Stop & pause); don't guess the missing pre-state
- [ ] set `status` → `in_progress`; stamp `startedAt` = now (ISO 8601). Don't sync yet — one sync per task, at close-out

**3. Dispatch** — pick the skill, then run it in the chosen mode. Either way the task goes through the skill, never from your own understanding of it.

- [ ] **skill** = the handler at `agent-skill/<task.type>/` if it exists (its type-specific format layers on top of the plain flow), otherwise `agent-skill/default-tdd`

- [ ] **mode 1** — follow the skill yourself on this one task: write the artifact, run the task's `command`, and **self-verify the result meets the task's `acceptance`**
- [ ] **mode 2** — spawn the `tdd-engineer` agent and hand it only the task file path, plus the handler path when one applies. Where the tool lets you pick the spawn's model (Claude Code), pick it by the task's `effort`: `low` → haiku, `med` → sonnet, `high` → opus. Its rules and report shape live in its own definition — don't repeat them in the prompt

**4. Wait** — in mode 2, for the engineer's report.

**5. Accept the result** — re-check the agent's result against the task's **own `acceptance`** (the expected result it declares: red / green / compiles). In mode 2, re-run the task's `command` yourself — it runs only that file or function — and judge by that run, not by the report alone.

- A test task is expected to be **RED** — a correctly-red test (e.g. a compile/import error because the function isn't written yet) is a **PASS**, not a failure. Don't "fix" it here; its paired code task turns it green.
- matches `acceptance` → pass, continue.
- doesn't match → **FAILURE** (see Stop & pause): set `status` → `failed`, stamp `finishedAt`, and **sync** the task (if set up — see *Sync to the board*).
- while accepting, look over the code/test the engineer wrote — not just the run result. If a coding pattern recurs and is **not** already a rule in `code-standards.md`, note the location where the pattern appears in this task; it feeds the candidate in step 7 — self-report adds it to the candidate's accumulating `places` list (deduped) and scores from `places.length`. execute-tdd reports the location, never a score.

**6. Per-task review gate** — only when the user asked to review each task: pause here and report `{ task, actual vs acceptance, files / diff touched }`, wait for approval, then resume. If the user didn't ask → don't stop.

**7. Close-out checklist** — every task:

- [ ] set `status` → `done`; stamp `finishedAt` = now; **sync** the task (if set up — see *Sync to the board*)
- [ ] record the run result (actual vs `acceptance` — green / red-as-expected / compiles)
- [ ] update the central task / queue so the next pass (step 1) sees the latest status
- [ ] **every** non-blocking issue found this task → `self-report`: a recurring pattern from step 5 that isn't a rule yet goes as a `candidate` (with its `places` list); other issues go as a `problem`

→ back to step 1.

### Sync to the board

Read `scenario-meta.syncTarget`. Unset → skip (sync is opt-in). Set → at each task's **close-out / failure** (steps 7 / 5), run `sync-task-<syncTarget>` on that one task — the single sync carries its final `status`, `startedAt`, `finishedAt`, and actual time:

`sync-task/sync-task-<syncTarget>/sync-task.sh <that task's .json>`

It updates only that card (idempotent). **Don't** sync on pickup (`in_progress`) — one sync per task, not per transition.

### Skills every task goes through — `default-tdd` + type handlers

Whoever runs a task — this agent in mode 1, the `tdd-engineer` in mode 2 — follows one of these skills. Two kinds:

- **`agent-skill/default-tdd`** — the always-present default. Given only the task, the agent follows the task's `pseudocode`: a **test task** → write the test exactly as `cases` + `contract` specify, run `command`, confirm red per `acceptance`; a **code task** → implement the `contract` so the paired red test goes green; a **Setup task** (interface / error_code / seed / stub / env-setup) → produce the artifact `contract` / `targets` describe and verify with `command`. No design decisions are left open — the task already carries them.
- **`agent-skill/<task.type>/`** — an optional, type-specific handler (e.g. `agent-skill/integration-test/`). When present, it layers extra format/conventions for that type on top of the plain flow. Add one only when a type needs special handling (propose it via `self-report`).

### Stop & pause

Every halt/pause first refreshes the report (`generate-report` → `scenario.html`), then does the row's action. The core rule is *while a runnable task remains, run it* — these rows are the cases where the loop is **done** or **can't proceed**, so it never spins or guesses.

| Outcome | When | Action (after `generate-report`) |
| --- | --- | --- |
| **DRAINED** | no Setup/Backlog task left (step 1) | tell the user Stage 4 is done (Setup + Backlog green) and list the self-learn items recorded this stage (headlines + tier); Stage 5 (`api-test`) is next. No task-by-task dump. |
| **DEADLOCK** | tasks remain but none runnable — every `pending` has an unmet or `failed` `depends_on` (step 1) | ask the user which task is blocked and why; don't guess |
| **BLOCKED** | an `assume` doesn't hold (step 2) | ask the user to supply/repair the missing pre-state; don't guess it |
| **FAILURE** | result ≠ the task's `acceptance` (step 5) | set the task `failed`; ask the user — downstream depends on it, barrelling ahead spreads the break |
| **review gate** | user asked to review per task (step 6) | report `{ task, actual vs acceptance, diff }`; resume on approval (a pause, not a stop) |

Report refresh happens only at these points — **not on every task** (too heavy per iteration).

### `self-report` is improve, not fix

`self-report` carries **non-blocking improvement** observations only — e.g. "this pattern keeps getting hand-written across tasks; promote it to a `code-standard`?" or "this type recurs and needs special handling; add an `agent-skill/<type>/` handler?". **Blocking** outcomes (DEADLOCK / BLOCKED / FAILURE above) are never silently logged — they halt the loop and ask the user right away.

## References

- bridge: `skills/workflow/SKILL.md` (`## Layout`, `## Stages`) — owns the Setup / Backlog / Api-test folder paths and the stage gating; Stage 5 (`api-test`) follows a DRAINED queue.
- cross-ref: `tech-stack/code-standards.md` — checked while accepting (step 5) to see whether a recurring pattern is already a rule, before reporting it as a `candidate`.

## Trigger Skill

- `agent-skill/default-tdd` — the engineer skill the agent follows; the always-present default. A project may add a type-specific `agent-skill/<task.type>/` handler that overrides it for that type (step 3) — that handler is added to `file-map.html` only when it actually exists.
- `tdd-engineer` agent (no file-map edge) — spawned per task in mode 2 (step 3); its definition is `initialize/agents/tdd-engineer.md`, installed by `initialize`.
- generate-report — refresh `scenario.html` at every halt/pause (drained / deadlock / blocked / failure / review).
- self-report — non-blocking **improvement** observations (step 7): a recurring code pattern as a `candidate`, other issues as a `problem`. Silent, aggregated; blocking gaps ask the user instead.
- sync-task — at a task's close-out / failure, push that one task to `scenario-meta.syncTarget`'s board; skipped when no sync-task skill is installed.

## Writes To

- create-task's task files in `01-Setup/` / `02-Backlog/` — advances each task's `status` (`pending` → `in_progress` → `done` / `failed`) and stamps `startedAt` (pickup) / `finishedAt` (close-out) as the loop runs; touches no other field.

## Role & Boundary (Read Before Editing)

This skill owns Stage 4: the **central TDD execution loop** over Setup + Backlog — pick the topmost runnable task, run the pre-flight / dispatch / close-out checklist, run the task through a skill (`agent-skill/<task.type>/` handler, else `agent-skill/default-tdd`) in the mode the user picked (itself, or a spawned `tdd-engineer`), and accept each task by its own `acceptance` (red / green / compiles). It does NOT author tasks (`create-task`), does NOT work a task from its own understanding (every task goes through the dispatched skill — run by this agent in mode 1, by a spawned `tdd-engineer` in mode 2), does NOT run api-tests (`03-Api-test/` is `api-test` — a different loop), does NOT stage test data / seeds / stubs (`create-test-data`), does NOT run issue-fix tasks (`execute-issue`), and does NOT define folder paths or stage gating (`workflow`). Task `status` uses create-task's set — `pending` / `in_progress` / `done` / `failed`; a task that fails acceptance is set `failed` and halts the loop. It also stamps `startedAt` / `finishedAt` on the task and, when a `sync-task-*` skill exists, pushes each finished task to `scenario-meta.syncTarget`'s board — but does NOT own the sync mechanics or the board (`sync-task`). Blocking gaps (deadlock, failure, an `assume` that doesn't hold) stop the loop and ask the user; only non-blocking improvements go to `self-report`. For anything outside this boundary, see the Responsibility map in `workflow/SKILL.md`.
