---
name: sync-task-jab
description: Push staged work (work/Issue, work/Scenario) to the "Jab Board" GitHub Projects board (#46). Invoke the sync-task-* skill for the board you want.
---

# sync-task-jab

Push a staged topic folder to **Jab Board** — GitHub Projects #46, owner `myorder-intelligence`. Idempotent: re-run to update instead of duplicating. `sync-task.sh`, `templates/`, and `config.json` in this folder are this skill's own copy — a sibling `sync-task-*` skill may target another board or even another vendor. To change a setting (board field names, status names, sprint / priority behaviour, parent issue, stages) edit `config.json` in this folder — everything this skill needs is here.

## Procedure

### 0. Stage gate (when a workflow stage opened this skill)

The workflow stage skills open `sync-task-jab` at their sync point without checking which stages the team wants. **You know which stage opened you** (1 get-requirement, 2 create-test-data, 3 create-task, 4 execute-tdd, 5 api-test, 6 acceptance-review). Before anything else read the stages to sync at: `scenario-meta.syncOptions.stages` of the topic if set, else `config.json`'s `sync_stages`. If that list exists and does **not** include the calling stage → **do nothing**, say "stage N is not in the sync list — skipped" and stop. No list anywhere → continue (every stage). Invoked by hand (no calling stage) → continue.

### 1. Preflight

`gh` is logged in (`gh auth status`) with `repo` + `project` scopes — the setup added them; if a `gh` call later fails on auth, re-run `gh auth refresh -s project,read:project --hostname github.com`. `gh` + `jq` on PATH.

### 2. Pick what to sync

Two shapes — the engine auto-detects which:

- **A whole topic** (first sync, or a full resync) — walks the parent + every task:
  - **Issue** (from `define-task`) → `work/Issue/<NN>-<slug>/` — parent `issue.md`, tasks under `Backlog/`.
  - **Scenario** (from the workflow) → `work/Scenario/<…>/<NN>-<NAME>/` — parent `scenario.html` (its `scenario-meta`), tasks under `02-Task/{01-Setup,02-Backlog,03-Api-test}/`.
- **A single task** (one `*.json` task file) — updates just that task's card. For when `execute-tdd` / `execute-issue` finishes a task and pushes its new `status` (+ times) back one at a time, instead of resyncing the whole topic. The task must already be synced (its topic was synced once first).

### 3. Summarize long text (optional)

Long text shows as a short human summary above the raw (kept collapsed). Write summaries into one JSON map, save it to a temp file, and pass it as `SYNC_SUMMARIES` (step 4). It is NOT stored in any file. Two kinds of key:

- **task notes** — for any task whose `notes` are long, key by task `id`: `{ "<task-id>": "1–2 line summary" }`.
- **acceptance history** (parent sync) — key by the scenario name; its value is an object keyed by round, one line per acceptance round: `{ "<scenario-name>": { "1": "…", "2": "…" } }`. The parent issue renders these as a per-round list above the raw history.

A task or round with no entry just shows its raw text.

### 3b. Ask per topic (before the FIRST sync of a topic)

Priority and Issue Types belong to the topic, not the board. Before the first full sync of a scenario / issue, **ask the user** — and never reuse the answer from another topic:

- **Priority** — which option of the board's Priority field (list its options).
- **Parent issue** — which issue the topic's parent should be **nested under** (an epic / roadmap item). `config.json`'s `parent_issue_prefix` only suggests the **repo** (e.g. `myorder-intelligence/.workspace-jab#`) — **always ask the user for the issue number**, never assume one. Assemble `<owner>/<repo>#<number>` (any repo is fine), or take `""` for none. Before saving, check it exists and is readable: `gh issue view <number> --repo <owner>/<repo>`; nesting needs write access there. **Never nest without an answer** — the engine skips nesting and prints a warning when none is recorded.
- **Parent type** and **sub-task type** — which GitHub Issue Type each gets (list the org's types).
- **Stages to sync at** — which workflow stages push to the board (1 get-requirement, 2 create-test-data, 3 create-task, 4 execute-tdd, 5 api-test, 6 acceptance-review). Show `config.json`'s `sync_stages` as the recommendation (default `[3, 4, 5, 6]`); if 4 or 5 is chosen, 3 must be included.

Record the answers on the topic so every later run — including single-task pushes from `execute-tdd` / `api-test` — uses them: in the scenario's `scenario-meta`, e.g. `"syncOptions": {"priority": "2", "parentIssue": "<owner>/<repo>#<number>", "parentType": "Scenario", "taskType": "Task", "stages": [3, 4, 5, 6]}` (these are the values chosen for one scenario, as an example — not defaults; any key may be left out = not set, except `parentIssue`: left out = not nested, `""` = deliberately none; `stages` falls back to `config.json`'s `sync_stages`). For a one-off run you may pass `SYNC_PRIORITY` / `SYNC_PARENT_TYPE` / `SYNC_TASK_TYPE` in the environment instead. Skip the question when `syncOptions` already holds the answer.

### 4. Run the engine

From this skill's folder, pass the topic folder **or** a single task file:

```sh
[SYNC_SUMMARIES=<map.json>] ./sync-task.sh <topic-folder>   # whole topic
[SYNC_SUMMARIES=<map.json>] ./sync-task.sh <task.json>      # just that one task
```

It reads `config.json` + `templates/` next to it and `owner/repo` from `git remote`. A topic run creates the parent issue + one sub-issue per task, links them, and puts them on the board; a task run updates only that card.

If the topic's `syncOptions.parentIssue` holds an issue (`<owner>/<repo>#<number>`, may be in another repo), a topic run also nests the topic's parent issue under it (e.g. an epic), once — a re-run sees it is already nested and does nothing. Not answered = not nested, with a warning; `""` = deliberately none. `config.json`'s `parent_issue_prefix` is only the repo suggested when asking. A nesting problem (bad value, no access) only warns; it never stops the sync.

If `config.json` sets `parent_type` / `task_type` (GitHub Issue Type names), the topic parent / each sub-issue is given that type — written only when it differs from what the issue already has. Empty = leave the type alone. A bad name only warns; it never stops the sync.

If `config.json` sets `fields.sprint` and `sprint_value` (`current` = the sprint whose dates contain today, or an exact iteration title), the topic parent (and every sub-task when `sprint_apply_to` is `all`) is put into that sprint — **once, only when the card has no sprint yet**, so a sprint moved by hand is never overwritten. Empty = no sprints. A bad name or no matching sprint only warns; it never stops the sync.

If `config.json` sets `fields.priority` and `priority_value` (an option name of that field), the topic parent (and every sub-task when `priority_apply_to` is `all`) gets that Priority — **once, only when the card has none yet**. Empty = no priority. A missing field or option only warns; it never stops the sync.

**Actual.** A task's Actual = `finishedAt − startedAt` in hours, read with any timezone offset (`Z`, `+00:00`, `+07:00`), minimum `0.01`. With `parent_rollup_actual` the parent gets the sum of its tasks' Actual. Stamp `startedAt` when the task really starts, or every card shows 0.01.

**Which level gets what.** `label_apply_to` and `assign_apply_to` (`parent` / `tasks` / `all`) choose where the label (set when the issue is created) and the syncing account as assignee (when done) go. With `parent_rollup: true` the parent card also gets Start (earliest task start) and End (latest finish, once every task is done), computed from the task files; add `parent_rollup_actual: true` to also give it Actual (sum of task hours — off by default). The per-task Actual is `fields.actual` and works on its own. Time stamps in either `...Z` or `...+00:00` form are understood.

**Which stages sync.** See *Stage gate* (step 0) above.

**Re-running is the sync loop** — every run is idempotent (a synced task is updated in place, never duplicated, via the `sync` id written back into each task / the parent doc). Run it again whenever the state changes: a full topic run to refresh everything, or a single-task run right after `execute-tdd` / `execute-issue` advances one task.

### Handles are stored, never searched for

Each sync writes back every handle it got from GitHub — the issue number (`id`), the repo-qualified `ref`, the issue `url`, and the board card's `itemId` — into the task JSON's `sync` field / the parent doc's marker. The next run reuses them instead of looking anything up.

Never find something by issue number: a Projects board belongs to the **org** and holds cards from many repos, but an issue number is unique **within one repo** — the same number exists in every sibling repo, so a number match lands on the wrong repo's card or sub-issue. Sub-issues are matched by their **database id**; a board card is only ever found by the stored `itemId`, or, if a lookup is truly unavoidable, by `.content.url`. Reading a paged list (`sub_issues` returns 30 per page) needs `--paginate`, or the newest entries are missed.

### 5. Verify

The script prints created/updated counts + the parent issue number. Open the board to check. On any error it stops and prints why (it never half-writes a topic) — fix and re-run.

## References
- cross-ref: `maintenance/task-schema.md` — the task fields the body renders (`status`, `startedAt` / `finishedAt`, …).

## Writes To
- (no file-map edge) the GitHub repo + Jab Board board — creates/updates the parent issue, sub-issues, and their board items.
- (no file-map edge) each synced task JSON + the parent doc (`issue.md` / `scenario-meta`) — writes back the `sync` handles (`id`, `ref`, `url`, `itemId`, board url on the parent) so a re-run updates in place without searching.

## Role & Boundary (Read Before Editing)
This skill pushes staged work to the **Jab Board** board only (vendor: GitHub Projects); sibling `sync-task-*` skills push to other boards / vendors. It does NOT author or execute tasks (`create-task` / `define-task` / `execute-tdd` / `execute-issue`) or set up the board (`initialize-sync-task`). For anything outside this boundary, see the Responsibility map in `workflow/SKILL.md`.
