# trust-me-bro-ai

> When a developer says "it works, trust me bro" — don't.
> This project is named after that line on purpose, because it does the exact opposite: **there is no "trust me bro", only proof by tests.** Write the test red first, then write code until it's green, and let a human review at every gate.

---

## Hey new hire (read this first)

Picture a fresh junior joining the team — just out of an intense TDD bootcamp, can recite "red first, green second, refactor third" in their sleep, but has never touched a real project. They don't know where this team puts its files, which commands to run, how it talks to the database, or how it calls other services.

**That junior is the AI driven by the skills in this project.**

Their strength is *rock-solid TDD discipline* — we force them to follow the playbook one stage at a time, no shortcuts. Their weakness is *no domain skill yet* — but they level up every task, because whenever they trip over something (a missed pattern, a broken reference, a naming mismatch) they jot it in their notebook (`self-learn`) and apply it next round.

---

## Purpose

`trust-me-bro-ai` is a **skill kit for AI agents** (Claude Code, Codex, OpenCode, Antigravity, ZCode) you drop into any repo to turn a one-line requirement into **tested, reviewed code** through a disciplined TDD process.

- **Real TDD** — every function gets a test that fails first, then code to make it pass.
- **A human gate at every stage** — the AI never accepts its own work; a human accepts or rejects.
- **A third opinion on request** — at the key gates you can call a `po` and / or `senior-dev` reviewer, each with its own textbooks and a fresh context. They suggest and ask, ranked by severity; you decide what gets fixed.
- **Knowledge split from procedure** — repo-specific facts (stack, structure, DB, downstream services) live in dedicated knowledge files; the how-to procedure stays generic, reusable skills.
- **Learns from real work** — trips get written down and applied next round (`self-learn`), like a junior who steadily levels up.

> This repo is *the kit itself* — it defines the shape of the skills and knowledge files, not a destination app. To use it, drop the `trust-me-bro-ai/` folder into that app's repo.

---

## What's new

- **v2.4.0** — `senior-dev` reviews reliability too (Google SRE book): can you tell it's broken (the four golden signals, a signal on every failure path), does it hold at peak load (a timeout on every call, capped retries with backoff, degrade instead of queueing, load test before a known peak), and can it come back (undo a bad release, warm up after a restart).
- **v2.3.0** — `create-pr` writes PRs that read in about 2 minutes (real events, impact in numbers, the repo's own title style); opt-in hooks in the installer, starting with `answer-style` — every message reminds the AI to lead with the conclusion, use the team's terms and keep technical detail for when it's needed.
- **v2.2.0** — `taskctl.py refs` checks how tasks refer to each other (a "task NN" that doesn't exist, a renumbered task, `depends_on` out of order, a file changed before it's created) before `define-task` / `create-task` pause; `define-task` can call the reviewers too.
- **v2.1.0** — reviewers run on Opus with high effort in Claude Code; `tdd-engineer` gets a model by the task's `effort` (`low` → Haiku, `med` → Sonnet, `high` → Opus).
- **v2.0.0** — one installer for five AI tools: a stub per skill (no more index — every tool lists every skill), agents `po` / `senior-dev` / `tdd-engineer` in each tool's own format; `execute-tdd` / `execute-issue` let you pick one context or a fresh `tdd-engineer` per task. *Upgrading from 1.x: run `install-tools.py --tools …` once after `update-kit`.*
- **v1.9.0** — `po` and `senior-dev` reviewers, offered before Stage 2, before Stage 4 and before acceptance (including a final code review).
- **v1.5.0** — scripting the mechanical steps: `generate-report.py` (programmatic `scenario.html` renderer — dynamic stage detection, escaped output, fn-tree preservation, structural self-check), `init-kit.py` (knowledge-target bootstrap from the `*-format.md` templates), `taskctl.py` (task scaffold / status / validate / deps — schema enforcement + deadlock detection), `export-requests.py` (api-test request definitions from authored tasks), `self-report.py` (self-learn entry writer with dedup). Every script is stdlib-only, idempotent, and documented in its skill.
- **v1.4.1** — a task's `command` binds to its own targets (a chain's command-carrying task counts as a gate); `define-task` evals cover per-task command authoring; new `release-kit` skill cuts a kit version and keeps the version marker truthful.
- **v1.3.0** — `sync-task` stores every remote handle instead of searching by issue number; `create-pr` documents Test Result / Reference artifacts; `update-kit` steps an installed kit one upstream version at a time (tracked in `.kit-version.json`).
- **v1.0.0** — the foundation: the 6-stage TDD loop, `self-learn`, and a human gate at every stage.
- **v1.1.0** — maintenance lane: turn a logged bug / tech-debt / hotfix into staged TDD fix tasks (`define-task` → `execute-issue`).
- **v1.2.0** — `sync-task`: push staged work to an external tracker (GitHub Projects) as a parent + sub-issues (opt-in).
- **v1.2.1** — `create-task` now self-reviews the design for anomalies before execute.
- **v1.2.2** — on sync, the syncing account is assigned to each task once it's `done`.

---

## Install

The kit is just the `trust-me-bro-ai/skills/` folder — Markdown the AI reads, nothing to build.

1. **Drop it in** — copy the `trust-me-bro-ai/` folder into the target repo.
2. **Install into your AI tools** — `python3 trust-me-bro-ai/skills/initialize/scripts/install-tools.py --tools claude,codex,…` (any of `claude`, `opencode`, `codex`, `antigravity`, `zcode`) writes one stub per skill into `.claude/skills/` + `.agents/skills/`, and the agents `po`, `senior-dev`, `tdd-engineer` into each chosen tool's own agent folder. Opt-in hooks: `--list-hooks` shows them, `--hooks answer-style,…` installs them (Claude Code, Codex). Re-run it without `--tools` / `--hooks` after a skill, agent or hook is added, removed or renamed (`update-kit` re-runs it for you).
   Codex runs a project hook only after you trust the project and approve the hook in `/hooks`.
3. **Bootstrap knowledge (once)** — run `initialize`; it scans the repo (light or full) and writes the knowledge files under `context/` + `tech-stack/`.
4. **(optional) Wire a tracker** — run `initialize-sync-task` to sync work to a board.

Then invoke `workflow` with a requirement.

---

## Usage — the skills & how to invoke them

Invoke a skill by just asking the agent in plain language (or `$skill-name`). It pauses for your review at each gate, and when it hits a wall (deadlock, failing test, a broken `assume`) it stops and asks instead of guessing. Work lives in `work/` — one folder per scenario/issue, committed and shareable.

### `workflow` — build a feature from a requirement
The full 6-stage loop — get-requirement → create-test-data → create-task (designs **and self-reviews** the call tree) → execute-tdd → api-test → acceptance-review — pausing for your review after every stage. Before Stage 2, before Stage 4 and before acceptance it asks whether to call the `po` / `senior-dev` reviewers; at the start of Stage 4 you pick whether tasks run in one context or each in a fresh `tdd-engineer`.

```
Hey, I've got a new requirement — kick off workflow for me. Here's what I need:
1. ...
2. ...
3. ...
```

…or point it at a file:

```
I dropped the requirement in ./docs/requirement.md — start workflow on it.
```

### `define-task` → `execute-issue` — fix a logged bug / tech-debt
`define-task` turns one logged issue into staged TDD fix tasks under `work/Issue/` — checking how the tasks refer to each other and offering a reviewer before it pauses; `execute-issue` then runs them (baseline check → red→green → regression gate). Open `self-learn/feed-back.html`, hit **Copy define-task prompt** on the issue, and paste it:

```
define-task: entry=<id> (tech-debt.js)
```

### `self-improve` — apply the AI's self-learned notes
Review the notebook in `self-learn/feed-back.html`, then paste its copy-prompt to apply a fix.

```
self-improve: entry=<id> (medium-learn.js), apply fix option 1
```

### `generate-report` — render the visual report
Rebuilds `scenario.html` — 6-stage progress, E2E flow, call tree, task cards.

```
Refresh the report for the current scenario.
```

### `create-pr` — draft a PR
Outputs copy-paste PR title + body (Problems / Solutions / Changes) that reads in about 2 minutes: Problems are the real events (it asks when it doesn't know them), impact is in numbers. It runs `gh pr create` / `gh pr edit` only when you ask.

```
Write the PR text for this branch.
```

### `po` / `senior-dev` — a third opinion
The stages offer them at their gates, but you can also ask directly. Each returns suggestions and questions ranked 🔴 / 🟡 / 🟢 / ❓ and never edits anything. `senior-dev` opens the code a change calls before judging it, and opens a code review with "production-ready" when nothing is 🔴.

```
Have senior-dev review this branch's diff.
```

### `update-kit` — move this kit to a newer version
Compares the installed `.kit-version.json` with the upstream tags, shows what each version fixed and added, then steps up **one version at a time** — asking before it overwrites anything you edited.

```
Is there a newer version of the kit? Walk me up to it.
```

### `graphify-map` — map the project (or several repos) into one knowledge graph (optional)
Checks Graphify is installed, asks whether you prefer it (default: prefer), then maps the project root into `graphify-out/` (`graph.json` + `GRAPH_REPORT.md` + HTML viz). Extra targets — GitHub URLs or sibling folders — merge into one cross-repo graph (`merge-graphs`, nodes tagged with `repo`). Later codebase questions query the graph first. Offered automatically at `initialize` Phase 0; re-runnable anytime.

```
Map this project with Graphify so I can query it.
```

_Examples are in English to match the docs — the agent takes any language, so ask however you'd naturally type._

---

## Components

Grouped the same as `create-skill/file-map.html` — the single source of truth for how every file connects.

| Group | What it does |
|---|---|
| **Control skill** (C0) | `create-skill` — the rules + format for writing/editing any skill, plus `file-map.html`. Read before editing a skill. |
| **Workflow control** (C1) | the `workflow` lead (state / routing / gating) + the six stage skills. The spine that turns a requirement into tested code. Opt-in plug-in `e2e-swimlane` draws the feature's swimlane first and cuts it into the scenario list Stage 1 picks from. |
| **Context** (C2) | repo knowledge other skills read: data dictionary, domain reference, gateway directory, error codes. |
| **Tech stack** (C3) | the technical manual: tech stack, code standards, testing guide, database schema, gateway contracts. |
| **generate-report** (C4) | renders `scenario.html` into an interactive view; re-runnable after any stage. |
| **initialize** (C5) | day-one bootstrap — installs the kit into the repo's AI tools (`install-tools.py`: skill stubs, agents, opt-in hooks), then fills the Context + Tech-stack files from the `*-format.md` templates. |
| **self-learn** (C6) | the notebook: `self-report` writes entries — `problem` (kit gap), `candidate` (promote a pattern into code standards), `issue` (app-code fix); `self-improve` applies fixes; reviewed in `feed-back.html`. |
| **Work output** (C7) | one folder per scenario/issue under `work/` — `scenario.html` / `issue.md` + test data + task queues. Committed and shared. |
| **maintenance** (C8) | the issue-fix pipeline: `define-task` stages TDD tasks from a logged issue, `execute-issue` runs them. Shared task tooling: `task-schema.md` + `taskctl.py` (scaffold / status / validate / deps / refs). |
| **agent-skill** (C9) | the playbooks agents follow: `default-tdd` (the `tdd-engineer`'s TDD procedure) and the reviewers `po` / `senior-dev` with their textbooks in `references/`. The agent definitions that point to them live in `initialize/agents/`. |
| **sync-task** (C10) | opt-in external-tracker sync: `initialize-sync-task` installs a per-board `sync-task-<name>` skill that pushes work as a parent + sub-issues. |
| **graphify-map** (C11) | opt-in knowledge-graph map (Graphify): checks the tool is installed, asks the user's preference (default prefer), then maps the repo — plus any extra GitHub URLs / sibling folders, merged into one cross-repo graph — into `graphify-out/`; later codebase questions query the graph first. |

Utilities: `create-pr` (PR text).

## Development

`scripts/selftest.sh` is the regression gauntlet for the 5 python tools — `generate-report`, `init-kit`, `taskctl`, `export-requests`, `self-report`. Run it after touching any tool script:

```bash
bash scripts/selftest.sh        # all tools, isolated temp dir; exit 0 = all pass
bash scripts/selftest.sh -v     # echo outputs on passing checks too
```

It exercises each tool's real CLI on generated fixtures (render + idempotence, 9-target bootstrap + boilerplate strip + dry-run, scaffold/validate/status/lane/deps, request export with `refId` preservation, self-report add/dedup) and never modifies the kit payload — `init-kit` runs against a copy, everything else on a throwaway temp dir.
