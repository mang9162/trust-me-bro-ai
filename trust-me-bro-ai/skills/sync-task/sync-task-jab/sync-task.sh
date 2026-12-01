#!/usr/bin/env bash
#
# sync-task.sh — push one topic folder to GitHub as a parent issue + sub-issues
# on a Project board. Idempotent: re-running updates instead of duplicating.
#
# Branch auto-detected by the parent doc in the folder:
#   Issue    branch → <topic>/issue.md
#   Scenario branch → <topic>/scenario.html  (parent data in <script id="scenario-meta">)
#
# Every remote handle is written back — so a resync knows update-vs-create and never has
# to search the tracker for what it already created:
#   task   → `sync` field inside the task JSON
#   parent → issue.md: trailing HTML-comment marker  |  scenario: scenario-meta.sync
#
# Body FORMAT is owned by editable templates (edit these, not this script):
#   $SYNC_TEMPLATES/task-body.jq        — sub-issue body
#   $SYNC_TEMPLATES/scenario-parent.jq  — scenario parent body
#
# Usage:  sync-task.sh [--parent] <topic-folder | task.json>
#           <folder>        sync the whole topic (parent + every task)
#           <task.json>     update just that one task's card
#           --parent <dir>  sync only the parent (rollup from the tasks, don't touch their cards)
# Config: $SYNC_CONFIG    else <script-dir>/config.json      (see config.example.json)
#         config.parent_issue_prefix "<owner>/<repo>#" (optional) = only the repo SUGGESTED when asking which issue the topic parent nests under; the number is always asked
#         config.parent_type / config.task_type (optional) GitHub Issue Type names for the topic parent / each sub-issue
#         config.fields.sprint + sprint_value ("current" | iteration title) + sprint_apply_to (parent|all): set the Sprint once, only if the card has none
#         config.fields.priority + priority_value (option name) + priority_apply_to (parent|all): set the Priority once, only if the card has none
#         per-topic: scenario-meta.syncOptions {priority, parentType, taskType} (or env SYNC_PRIORITY / SYNC_PARENT_TYPE / SYNC_TASK_TYPE) override config.priority_value / parent_type / task_type
#         per-topic: syncOptions.parentIssue (or env SYNC_PARENT_ISSUE) = the issue the topic parent nests under; "" = none; unanswered = not nested (config.parent_issue_prefix is only the suggested repo)
#         config.label_apply_to / assign_apply_to (parent|tasks|all): which level gets the label (at creation) / the syncer as assignee (when done)
#         config.parent_rollup (true): the parent card gets Start / End rolled up from its tasks; parent_rollup_actual (true) adds Actual (sum of task hours)
# Tpls:   $SYNC_TEMPLATES else <script-dir>/templates
#
set -euo pipefail

# ---------------------------------------------------------------- args + deps
PARENT_ONLY=0
if [[ "${1:-}" == "--parent" ]]; then PARENT_ONLY=1; shift; fi
INPUT="${1:?usage: sync-task.sh [--parent] <topic-folder | task.json>}"
INPUT="${INPUT%/}"
# topic root = the folder holding issue.md / scenario.html at or above a path
find_topic_root() {
  local d; d=$(cd "$(dirname "$1")" 2>/dev/null && pwd) || return 1
  while [[ -n "$d" && "$d" != "/" ]]; do
    [[ -f "$d/issue.md" || -f "$d/scenario.html" ]] && { printf '%s' "$d"; return 0; }
    d=$(dirname "$d")
  done
  return 1
}
if [[ -d "$INPUT" ]]; then
  MODE=topic; TOPIC="$INPUT"
elif [[ -f "$INPUT" ]]; then
  MODE=task; TASK_FILE="$INPUT"
  TOPIC=$(find_topic_root "$INPUT") || { echo "no issue.md / scenario.html above $INPUT" >&2; exit 1; }
else
  echo "not a folder or file: $INPUT" >&2; exit 1
fi
[[ "$PARENT_ONLY" == 1 && "$MODE" == task ]] && { echo "--parent needs a topic folder, not a task file" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${SYNC_CONFIG:-$SCRIPT_DIR/config.json}"
TPL_DIR="${SYNC_TEMPLATES:-$SCRIPT_DIR/templates}"
[[ -f "$CONFIG" ]] || { echo "missing config: $CONFIG (copy config.example.json)" >&2; exit 1; }
[[ -f "$TPL_DIR/task-body.jq" ]] || { echo "missing template: $TPL_DIR/task-body.jq" >&2; exit 1; }

command -v gh >/dev/null || { echo "gh not found" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq not found" >&2; exit 1; }

PROJECT_NUMBER=$(jq -r '.project_number' "$CONFIG")
LABEL=$(jq -r '.label // ""' "$CONFIG")
START_FIELD=$(jq -r '.fields.start // ""' "$CONFIG")
END_FIELD=$(jq -r '.fields.end // ""' "$CONFIG")
ACTUAL_FIELD=$(jq -r '.fields.actual // ""' "$CONFIG")
SPRINT_FIELD=$(jq -r '.fields.sprint // ""' "$CONFIG")      # optional board Iteration field name (e.g. Sprint)
SPRINT_VALUE=$(jq -r '.sprint_value // ""' "$CONFIG")      # "current" = the iteration containing today, else an exact iteration title; "" = off
SPRINT_APPLY_TO=$(jq -r '.sprint_apply_to // "parent"' "$CONFIG")   # parent | all
SPRINT_ID=""; SPRINT_FID=""; SPRINT_TRIED=0
PRIORITY_FIELD=$(jq -r '.fields.priority // ""' "$CONFIG")   # optional board single-select field name (e.g. Priority)
PRIORITY_VALUE=$(jq -r '.priority_value // ""' "$CONFIG")   # the option NAME to set (e.g. "2"); "" = off
PRIORITY_APPLY_TO=$(jq -r '.priority_apply_to // "parent"' "$CONFIG")   # parent | all
ASSIGN_ON_DONE=$(jq -r '.assign_syncer_on_done // false' "$CONFIG")
LABEL_APPLY_TO=$(jq -r '.label_apply_to // "parent"' "$CONFIG")      # parent | tasks | all
ASSIGN_APPLY_TO=$(jq -r '.assign_apply_to // "tasks"' "$CONFIG")    # parent | tasks | all (only when assign_syncer_on_done)
PARENT_ROLLUP=$(jq -r '.parent_rollup // false' "$CONFIG")          # true = the parent card gets Start / End / Actual rolled up from its tasks
PARENT_ROLLUP_ACTUAL=$(jq -r '.parent_rollup_actual // false' "$CONFIG")   # true = ALSO roll the parent's Actual (sum of task hours) up; off by default
PARENT_PREFIX=$(jq -r '.parent_issue_prefix // ""' "$CONFIG")   # optional "<owner>/<repo>#" — a SUGGESTION only (the issue number is asked per topic)
PARENT_ISSUE=""   # the issue the topic parent nests under: set only from the per-topic answer (syncOptions.parentIssue / SYNC_PARENT_ISSUE)
PARENT_TYPE=$(jq -r '.parent_type // ""' "$CONFIG")   # optional GitHub Issue Type name for the topic parent (e.g. Scenario)
TASK_TYPE=$(jq -r '.task_type // ""' "$CONFIG")       # optional GitHub Issue Type name for each sub-issue (e.g. Task)
SYNCER_LOGIN=""
if [[ "$ASSIGN_ON_DONE" == true ]]; then
  SYNCER_LOGIN=$(gh api user --jq '.login' 2>/dev/null || true)
  [[ -n "$SYNCER_LOGIN" ]] || echo "warn: assign_syncer_on_done is on but the gh account couldn't be resolved — done tasks won't be assigned" >&2
fi

# ---------------------------------------------------------------- repo / owner
REMOTE_URL=$(git -C "$TOPIC" remote get-url origin)
SLUG=$(sed -E 's#(git@[^:]+:|https?://[^/]+/)##; s#\.git$##' <<<"$REMOTE_URL")
OWNER="${SLUG%%/*}"
REPO="${SLUG#*/}"
ROOT=$(git -C "$TOPIC" rev-parse --show-toplevel)

# ---------------------------------------------------------------- one-time lookups
PROJECT_VIEW=$(gh project view "$PROJECT_NUMBER" --owner "$OWNER" --format json)
PROJECT_ID=$(jq -r '.id' <<<"$PROJECT_VIEW")
BOARD_URL=$(jq -r '.url // ""' <<<"$PROJECT_VIEW")
FIELDS_JSON=$(gh project field-list "$PROJECT_NUMBER" --owner "$OWNER" --format json)
STATUS_FIELD_ID=$(jq -r '.fields[] | select(.name=="Status") | .id' <<<"$FIELDS_JSON")
[[ -n "$STATUS_FIELD_ID" ]] || { echo "board has no Status field" >&2; exit 1; }

status_option_id() {  # board option name -> option id (looked up by name, never hardcoded)
  jq -r --arg n "$1" '.fields[] | select(.name=="Status") | .options[] | select(.name==$n) | .id' <<<"$FIELDS_JSON"
}
status_board_name() {  # task status -> board option name via config.status_map
  jq -r --arg s "$1" '.status_map[$s] // .status_map.pending' "$CONFIG"
}
field_id() {  # board field name -> field id ("" if the board has no such field)
  jq -r --arg n "$1" '.fields[] | select(.name==$n) | .id' <<<"$FIELDS_JSON"
}
set_date() {  # $1=item  $2=board_field_name  $3=iso_datetime  (skips if unmapped/absent)
  local fid; [[ -n "$2" && -n "$3" ]] || return 0
  fid=$(field_id "$2"); [[ -n "$fid" ]] || return 0
  gh project item-edit --id "$1" --project-id "$PROJECT_ID" --field-id "$fid" --date "${3%%T*}" >/dev/null
}
set_actual() {  # $1=item  $2=started_iso  $3=finished_iso  -> writes duration in hours (min 0.01)
  local fid hours es ef; [[ -n "$ACTUAL_FIELD" && -n "$2" && -n "$3" ]] || return 0
  fid=$(field_id "$ACTUAL_FIELD"); [[ -n "$fid" ]] || return 0
  es=$(iso_epoch "$2"); ef=$(iso_epoch "$3"); [[ -n "$es" && -n "$ef" ]] || return 0
  hours=$(jq -rn --argjson s "$es" --argjson f "$ef" '(($f-$s)/3600 | (.*100|round)/100 | if . < 0.01 then 0.01 else . end)') || return 0
  gh project item-edit --id "$1" --project-id "$PROJECT_ID" --field-id "$fid" --number "$hours" >/dev/null
}
type_label() {  # raw task type -> display label used in the issue title  (edit to taste)
  case "$1" in
    unit-test)        echo "Unit Test" ;;
    integration-test) echo "Integration Test" ;;
    component-test)   echo "Component Test" ;;
    code-task)        echo "Code" ;;
    env-setup)        echo "ENV-Setup" ;;
    api-test)         echo "API Test" ;;
    interface)        echo "Interface" ;;
    error_code)       echo "Error Code" ;;
    regression)       echo "Regression" ;;
    *)                echo "$1" ;;
  esac
}

# ---------------------------------------------------------------- gh helpers
issue_num_from_url() { grep -oE '[0-9]+$' <<<"$1"; }
issue_db_id()       { gh api "repos/$OWNER/$REPO/issues/$1" --jq '.id'; }

create_issue() {  # $1=title  $2=body_file  [$3=label] -> prints issue URL
  local args=(--repo "$OWNER/$REPO" --title "$1" --body-file "$2")
  [[ -n "${3:-}" ]] && args+=(--label "$3")
  gh issue create "${args[@]}"
}
edit_issue() {  # $1=number  $2=title  $3=body_file
  gh issue edit "$1" --repo "$OWNER/$REPO" --title "$2" --body-file "$3" >/dev/null
}

sub_linked() {  # $1=parent_num  $2=child_db_id -> 0 if the child is already a sub-issue
  # match on the DATABASE id, never `.number`: an issue number is unique inside one repo
  # only. --paginate because the API pages at 30 and the newest child is on the last page.
  local ids; ids=$(gh api --paginate "repos/$OWNER/$REPO/issues/$1/sub_issues" --jq '.[].id')
  grep -qx "$2" <<<"$ids"
}
link_sub() {  # $1=parent_num  $2=child_num  (sub_issue_id must be the numeric db id, sent as integer)
  local cid; cid=$(issue_db_id "$2")
  if ! sub_linked "$1" "$cid"; then
    gh api --method POST "repos/$OWNER/$REPO/issues/$1/sub_issues" -F "sub_issue_id=$cid" >/dev/null
  fi
  # verify — the link API fails SILENTLY on a bad id type, so confirm it took
  sub_linked "$1" "$cid" || { echo "sub-issue link failed: #$2 (id $cid) -> #$1" >&2; exit 1; }
}

resolve_sprint() {  # fills SPRINT_FID / SPRINT_ID once (lazily); leaves them empty + warns if it cannot
  [[ "$SPRINT_TRIED" == 0 ]] || return 0; SPRINT_TRIED=1
  [[ -n "$SPRINT_FIELD" && -n "$SPRINT_VALUE" ]] || return 0
  local json
  json=$(gh api graphql -f query='query($p:ID!,$f:String!){ node(id:$p){ ... on ProjectV2{ field(name:$f){ ... on ProjectV2IterationField{ id configuration{ iterations{ id title startDate duration } } } } } } }' \
    -f p="$PROJECT_ID" -f f="$SPRINT_FIELD" 2>/dev/null) \
    || { echo "  warn: cannot read the '$SPRINT_FIELD' field — sprint not set" >&2; return 0; }
  SPRINT_FID=$(jq -r '.data.node.field.id // empty' <<<"$json")
  [[ -n "$SPRINT_FID" ]] || { echo "  warn: board has no iteration field '$SPRINT_FIELD' — sprint not set" >&2; return 0; }
  SPRINT_ID=$(jq -r --arg v "$SPRINT_VALUE" '
      .data.node.field.configuration.iterations as $it
      | if $v == "current"
        then ([$it[] | select((.startDate+"T00:00:00Z"|fromdateiso8601) <= now and now < ((.startDate+"T00:00:00Z"|fromdateiso8601) + .duration*86400))][0].id // empty)
        else ([$it[] | select(.title == $v)][0].id // empty) end' <<<"$json")
  [[ -n "$SPRINT_ID" ]] || echo "  warn: no active '$SPRINT_FIELD' iteration matches '$SPRINT_VALUE' — sprint not set" >&2
}
set_sprint() {  # $1=board item id — set the sprint ONLY if the card has none yet (never overrides a hand-moved sprint)
  [[ -n "$SPRINT_FIELD" && -n "$SPRINT_VALUE" ]] || return 0
  resolve_sprint; [[ -n "$SPRINT_ID" ]] || return 0
  local cur
  cur=$(gh api graphql -f query='query($i:ID!,$f:String!){ node(id:$i){ ... on ProjectV2Item{ fieldValueByName(name:$f){ ... on ProjectV2ItemFieldIterationValue{ iterationId } } } } }' \
    -f i="$1" -f f="$SPRINT_FIELD" --jq '.data.node.fieldValueByName.iterationId // ""' 2>/dev/null || echo "?")
  [[ -z "$cur" ]] || return 0   # already has a sprint (or could not read it) — leave it
  gh project item-edit --id "$1" --project-id "$PROJECT_ID" --field-id "$SPRINT_FID" --iteration-id "$SPRINT_ID" >/dev/null 2>&1 \
    || echo "  warn: could not set sprint on card $1 — set it by hand" >&2
}
set_priority() {  # $1=board item id — set the Priority option ONLY if the card has none yet (never overrides a hand-set one)
  [[ -n "$PRIORITY_FIELD" && -n "$PRIORITY_VALUE" ]] || return 0
  local fid oid cur
  fid=$(jq -r --arg n "$PRIORITY_FIELD" '.fields[] | select(.name==$n) | .id' <<<"$FIELDS_JSON")
  [[ -n "$fid" ]] || { echo "  warn: board has no field '$PRIORITY_FIELD' — priority not set" >&2; return 0; }
  oid=$(jq -r --arg n "$PRIORITY_FIELD" --arg v "$PRIORITY_VALUE" '.fields[] | select(.name==$n) | .options[]? | select(.name==$v) | .id' <<<"$FIELDS_JSON")
  [[ -n "$oid" ]] || { echo "  warn: '$PRIORITY_FIELD' has no option '$PRIORITY_VALUE' — priority not set" >&2; return 0; }
  cur=$(gh api graphql -f query='query($i:ID!,$f:String!){ node(id:$i){ ... on ProjectV2Item{ fieldValueByName(name:$f){ ... on ProjectV2ItemFieldSingleSelectValue{ optionId } } } } }' \
    -f i="$1" -f f="$PRIORITY_FIELD" --jq '.data.node.fieldValueByName.optionId // ""' 2>/dev/null || echo "?")
  [[ -z "$cur" ]] || return 0   # already has a value (or could not read it) — leave it
  gh project item-edit --id "$1" --project-id "$PROJECT_ID" --field-id "$fid" --single-select-option-id "$oid" >/dev/null 2>&1 \
    || echo "  warn: could not set priority on card $1 — set it by hand" >&2
}
applies() {  # $1=apply_to value  $2=level (parent|tasks) -> 0 if that level is included
  [[ "$1" == all || "$1" == "$2" ]]
}
iso_epoch() {  # ISO-8601 -> epoch seconds. Accepts "...Z" and any offset like "+07:00" / "+0000" (jq's fromdateiso8601 takes only plain "...Z")
  jq -rn --arg t "$1" '$t | sub("\\.[0-9]+";"") as $u
    | ($u[0:19] + "Z" | fromdateiso8601)
      - (($u[19:] | capture("(?<s>[+-])(?<h>[0-9]{2}):?(?<m>[0-9]{2})")? // null) as $o
         | if $o == null then 0 else (($o.h|tonumber)*3600 + ($o.m|tonumber)*60) * (if $o.s == "-" then -1 else 1 end) end)' 2>/dev/null
}
parent_label() { if applies "$LABEL_APPLY_TO" parent; then printf '%s' "$LABEL"; fi; }
task_label()   { if applies "$LABEL_APPLY_TO" tasks;  then printf '%s' "$LABEL"; fi; }
set_number() {  # $1=item  $2=board_field_name  $3=number  (skips if unmapped/absent)
  local fid; [[ -n "$2" && -n "$3" ]] || return 0
  fid=$(field_id "$2"); [[ -n "$fid" ]] || return 0
  gh project item-edit --id "$1" --project-id "$PROJECT_ID" --field-id "$fid" --number "$3" >/dev/null
}
parent_rollup() {  # $1=parent board item — Start = earliest task start, End = latest finish (only when everything is done), Actual (only if parent_rollup_actual) = sum of task hours
  # written with `if` (not `[[ ]] &&`): under `set -e` a false test as the last command would abort the whole sync
  if [[ "$PARENT_ROLLUP" != true ]]; then return 0; fi
  local row s f es ef smin="" fmax="" total=0 hours
  while IFS= read -r t; do
    if [[ -z "$t" ]]; then continue; fi
    s=$(jq -r '.startedAt // ""' "$t"); f=$(jq -r '.finishedAt // ""' "$t")
    es=""; ef=""
    if [[ -n "$s" ]]; then es=$(iso_epoch "$s"); fi
    if [[ -n "$f" ]]; then ef=$(iso_epoch "$f"); fi
    if [[ -n "$es" ]] && { [[ -z "$smin" ]] || [[ "$es" -lt "${smin%%|*}" ]]; }; then smin="$es|$s"; fi
    if [[ -n "$ef" ]] && { [[ -z "$fmax" ]] || [[ "$ef" -gt "${fmax%%|*}" ]]; }; then fmax="$ef|$f"; fi
    # same per-task hours as the task cards (min 0.01), so the parent equals the sum the board shows
    if [[ -n "$es" && -n "$ef" ]]; then total=$(jq -rn --argjson t "$total" --argjson s "$es" --argjson f "$ef" '$t + ((($f-$s)/3600*100|round)/100 | if . < 0.01 then 0.01 else . end)'); fi
  done < <(tasks_list)
  if [[ -n "$smin" ]]; then set_date "$1" "$START_FIELD" "${smin#*|}"; fi
  if [[ "$(rollup_status)" == done && -n "$fmax" ]]; then set_date "$1" "$END_FIELD" "${fmax#*|}"; fi
  if [[ "$PARENT_ROLLUP_ACTUAL" == true && -n "$ACTUAL_FIELD" && "$total" != 0 ]]; then
    hours=$(jq -rn --argjson t "$total" '($t*100|round)/100')
    set_number "$1" "$ACTUAL_FIELD" "$hours"
  fi
  return 0
}
set_issue_type() {  # $1=issue_number  $2=Issue Type name ("" = leave alone) — only writes when it differs; never aborts the sync
  [[ -n "${2:-}" ]] || return 0
  local cur; cur=$(gh api "repos/$OWNER/$REPO/issues/$1" --jq '.type.name // ""' 2>/dev/null || true)
  [[ "$cur" != "$2" ]] || return 0
  gh api --method PATCH "repos/$OWNER/$REPO/issues/$1" -f "type=$2" >/dev/null 2>&1 \
    || echo "  warn: could not set type '$2' on #$1 (is it an enabled Issue Type in the org?) — set it by hand" >&2
}
link_under_parent() {  # $1=topic_parent_num — nest it under the per-topic answer PARENT_ISSUE (never aborts the sync)
  [[ -n "$PARENT_ISSUE" ]] || return 0
  local po pr pn cid ids
  if [[ "$PARENT_ISSUE" =~ ^([^/]+)/([^#]+)#([0-9]+)$ ]]; then po="${BASH_REMATCH[1]}"; pr="${BASH_REMATCH[2]}"; pn="${BASH_REMATCH[3]}"
  else echo "  warn: parentIssue '$PARENT_ISSUE' is not <owner>/<repo>#<number> (issue number missing?) — skipped" >&2; return 0; fi
  cid=$(issue_db_id "$1")
  # match on the DATABASE id (an issue number is unique per repo only); --paginate for >30 children
  ids=$(gh api --paginate "repos/$po/$pr/issues/$pn/sub_issues" --jq '.[].id' 2>/dev/null) \
    || { echo "  warn: cannot read $PARENT_ISSUE (missing or no access) — not nested" >&2; return 0; }
  if ! grep -qx "$cid" <<<"$ids"; then
    gh api --method POST "repos/$po/$pr/issues/$pn/sub_issues" -F "sub_issue_id=$cid" >/dev/null 2>&1 \
      || { echo "  warn: could not nest #$1 under $PARENT_ISSUE (needs write access there) — nest it by hand" >&2; return 0; }
    ids=$(gh api --paginate "repos/$po/$pr/issues/$pn/sub_issues" --jq '.[].id' 2>/dev/null || true)
  fi
  if grep -qx "$cid" <<<"$ids"; then echo "  nested under $PARENT_ISSUE"
  else echo "  warn: nesting #$1 under $PARENT_ISSUE did not take — check by hand" >&2; fi
}

ensure_on_board() {  # $1=issue_url  $2=cached_item_id -> prints the board item id
  # never search the board for the card: the board is org-wide while issue numbers are
  # per-repo, so a search matches another repo's card. The id is kept on our side instead.
  [[ -z "${2:-}" ]] || { printf '%s' "$2"; return 0; }
  gh project item-add "$PROJECT_NUMBER" --owner "$OWNER" --url "$1" --format json | jq -r '.id'
}
set_status() {  # $1=item_id  $2=board_option_name  (item must already be on board)
  local opt; opt=$(status_option_id "$2")
  [[ -n "$opt" ]] || { echo "no Status option named '$2' on board" >&2; exit 1; }
  gh project item-edit --id "$1" --project-id "$PROJECT_ID" --field-id "$STATUS_FIELD_ID" \
    --single-select-option-id "$opt" >/dev/null
}
assign_syncer() {  # $1=issue_number — assign the syncing gh account (done tasks only, when enabled)
  [[ "$ASSIGN_ON_DONE" == true && -n "$SYNCER_LOGIN" ]] || return 0
  gh issue edit "$1" --repo "$OWNER/$REPO" --add-assignee "$SYNCER_LOGIN" >/dev/null 2>&1 \
    || echo "  warn: could not assign $SYNCER_LOGIN to #$1" >&2
}

# ---------------------------------------------------------------- body (from templates)
# Optional $SYNC_SUMMARIES = path to a JSON map the playbook (AI) writes at sync time; it is
# NOT stored in any file. Two kinds of key: a task `id` → a short `notes` summary string;
# the scenario name → an object keyed by round for the acceptance history
# ({ "<task-id>": "…", "<scenario>": { "1": "…", "2": "…" } }). Missing entry → raw shown, collapsed.
task_body() {  # $1=task_json  $2=rel_path -> stdout
  local sum=""
  if [[ -n "${SYNC_SUMMARIES:-}" && -f "${SYNC_SUMMARIES:-}" ]]; then
    sum=$(jq -r --arg id "$(jq -r '.id // ""' "$1")" '.[$id] // ""' "$SYNC_SUMMARIES")
  fi
  jq -r --arg rel "$2" --arg scenario "$SCENARIO_NAME" --arg summary "$sum" -f "$TPL_DIR/task-body.jq" "$1"
}

process_task() {  # $1=task_json
  local f="$1" rel tp title status status_name sync_id url num bodyfile item cached_item started finished
  rel="${f#"$ROOT"/}"
  tp=$(jq -r '.type // "task"' "$f")
  title="[$(type_label "$tp")] $(jq -r '.title // .id // "task"' "$f")"
  status=$(jq -r '.status // "pending"' "$f")
  status_name=$(status_board_name "$status")
  sync_id=$(jq -r '.sync.id // empty' "$f")
  bodyfile=$(mktemp); task_body "$f" "$rel" >"$bodyfile"

  if [[ -n "$sync_id" ]]; then
    edit_issue "$sync_id" "$title" "$bodyfile"; num="$sync_id"
    url="https://github.com/$OWNER/$REPO/issues/$num"
    UPDATED=$((UPDATED+1))
  else
    url=$(create_issue "$title" "$bodyfile" "$(task_label)")
    num=$(issue_num_from_url "$url")
    link_sub "$PARENT_NUM" "$num"
    jq --argjson s "{\"id\":$num,\"ref\":\"$REPO#$num\",\"url\":\"$url\"}" '.sync=$s' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
    CREATED=$((CREATED+1))
  fi
  rm -f "$bodyfile"
  set_issue_type "$num" "$TASK_TYPE"

  cached_item=$(jq -r '.sync.itemId // empty' "$f")
  item=$(ensure_on_board "$url" "$cached_item")
  if [[ "$item" != "$cached_item" ]]; then   # first time on the board — keep the handle
    jq --arg i "$item" --arg r "$REPO#$num" '.sync.itemId=$i | .sync.ref=$r' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
  fi
  if [[ "$SPRINT_APPLY_TO" == all ]]; then set_sprint "$item"; fi
  if [[ "$PRIORITY_APPLY_TO" == all ]]; then set_priority "$item"; fi
  set_status "$item" "$status_name"
  if [[ "$status" == done ]] && applies "$ASSIGN_APPLY_TO" tasks; then assign_syncer "$num"; fi
  started=$(jq -r '.startedAt // empty' "$f"); finished=$(jq -r '.finishedAt // empty' "$f")
  set_date "$item" "$START_FIELD" "$started"
  set_date "$item" "$END_FIELD" "$finished"
  set_actual "$item" "$started" "$finished"
  TASK_STATUSES+=("$status")
  echo "  task #$num  $(basename "$f")"
}

tasks_list() {  # emit task json paths, NN order
  if [[ "$KIND" == scenario ]]; then find "$TOPIC/02-Task" -type f -name '*.json' 2>/dev/null | sort
  else                                find "$TOPIC" -type f -name '*.json' 2>/dev/null | sort; fi
}

rollup_status() {  # parent status derived from child task statuses
  local all_done=1 any=0 s
  [[ ${#TASK_STATUSES[@]} -gt 0 ]] || { echo pending; return; }
  for s in "${TASK_STATUSES[@]}"; do
    [[ "$s" == done ]] || all_done=0
    [[ "$s" == pending ]] || any=1
  done
  if   [[ $all_done -eq 1 ]]; then echo done
  elif [[ $any -eq 1 ]];      then echo in_progress
  else                             echo pending; fi
}

# ---------------------------------------------------------------- parent: Issue branch
write_parent_marker() {  # $1=board item id (may be empty) — (re)write issue.md's trailing marker
  local doc="$TOPIC/issue.md"
  grep -v -E '<!-- sync: \{.*\} -->' "$doc" >"$doc.tmp" && mv "$doc.tmp" "$doc"
  printf '\n<!-- sync: {"id":%s,"ref":"%s","url":"%s","itemId":"%s","board":"%s"} -->\n' \
    "$PARENT_NUM" "$REPO#$PARENT_NUM" "$PARENT_URL" "${1:-}" "$BOARD_URL" >>"$doc"
}
parent_issue_md() {
  local doc="$TOPIC/issue.md" title marker sync_json bodyfile
  title="[Issue] $SCENARIO_NAME"
  marker=$(grep -oE '<!-- sync: \{.*\} -->' "$doc" | head -1 || true)
  bodyfile=$(mktemp)
  # strip both kit-internal markers from the pushed body: the sync marker and define-task's syncTarget
  grep -v -E '<!-- sync: \{.*\} -->|<!-- syncTarget: .* -->' "$doc" >"$bodyfile"
  printf '\n---\n_Synced from Trust me bro ai · %s_\n' "$SCENARIO_NAME" >>"$bodyfile"
  if [[ -n "$marker" ]]; then
    sync_json=$(sed -E 's/^<!-- sync: (.*) -->$/\1/' <<<"$marker")
    PARENT_NUM=$(jq -r '.id' <<<"$sync_json")
    PARENT_ITEM_CACHED=$(jq -r '.itemId // empty' <<<"$sync_json")   # read before overwriting
    edit_issue "$PARENT_NUM" "$title" "$bodyfile"
  else
    PARENT_NUM=$(issue_num_from_url "$(create_issue "$title" "$bodyfile" "$(parent_label)")")
  fi
  PARENT_URL="https://github.com/$OWNER/$REPO/issues/$PARENT_NUM"
  # write the handles we have now; main rewrites once more if the board hands back a new item id
  write_parent_marker "$PARENT_ITEM_CACHED"
  rm -f "$bodyfile"
}

# ---------------------------------------------------------------- parent: Scenario branch
meta_json() {  # extract the JSON inside <script id="scenario-meta">
  awk '/<script[^>]*id="scenario-meta"/{f=1;next} f&&/<\/script>/{f=0} f' "$TOPIC/scenario.html"
}
write_meta_sync() {  # $1=id  $2=url  $3=board item id (may be empty) — rebuild scenario.html's .sync
  local metaf; metaf=$(mktemp)
  meta_json | jq --argjson s "{\"id\":$1,\"ref\":\"$REPO#$1\",\"url\":\"$2\",\"itemId\":\"${3:-}\",\"board\":\"$BOARD_URL\"}" '.sync=$s' >"$metaf"
  awk -v METAF="$metaf" '
    /<script[^>]*id="scenario-meta"/{print; while((getline l < METAF)>0) print l; close(METAF); skip=1; next}
    skip&&/<\/script>/{skip=0; print; next}
    skip{next}
    {print}' "$TOPIC/scenario.html" >"$TOPIC/scenario.html.tmp" && mv "$TOPIC/scenario.html.tmp" "$TOPIC/scenario.html"
  rm -f "$metaf"
}
parent_scenario() {
  local title sync_id bodyfile url meta cat feature datatest testdata counts fndesign summary
  meta=$(meta_json)
  title="[Scenario] $SCENARIO_NAME"
  sync_id=$(jq -r '.sync.id // empty' <<<"$meta")
  PARENT_ITEM_CACHED=$(jq -r '.sync.itemId // empty' <<<"$meta")   # read before overwriting

  # --- gather the rich body's data (from the scenario folder) ---
  cat=$(jq -r '.category // ""' <<<"$meta")
  feature=""
  if [[ -n "$cat" ]]; then
    feature=$(sed -E "s/_$(printf '%s' "$cat" | tr '[:lower:]' '[:upper:]')_[0-9]+$//" <<<"$SCENARIO_NAME")
    [[ "$feature" == "$SCENARIO_NAME" ]] && feature=""
  fi
  datatest="$TOPIC/01-Testdata/Datatest.md"
  # keep only the section headings + tables (drop the intro prose); nest headings under ## Test Data
  testdata=""; [[ -f "$datatest" ]] && testdata=$(awk '/^## /{sub(/^## /,"### "); print ""; print; print ""; next} /^\|/{print}' "$datatest")
  counts=$(find "$TOPIC/02-Task" -type f -name '*.json' -exec jq -s \
    '{byType:(group_by(.type)|map({key:(.[0].type//"?"),value:length})|from_entries),mocks:([.[].uses.stubs//[]]|add//[]|unique|length)}' {} + 2>/dev/null)
  [[ -n "$counts" ]] || counts='{"byType":{},"mocks":0}'
  fndesign=$(grep -oE 'class="fn-node[^"]*">[^<]+' "$TOPIC/scenario.html" 2>/dev/null | sed -E 's/.*">//' | sed '/^$/d' || true)
  # acceptance-history summary — AI writes it into $SYNC_SUMMARIES keyed by the scenario name;
  # its value is an object keyed by round ({ "<scenario>": { "1": "...", "2": "..." } }); ephemeral
  summary="{}"
  if [[ -n "${SYNC_SUMMARIES:-}" && -f "${SYNC_SUMMARIES:-}" ]]; then
    summary=$(jq -c --arg k "$SCENARIO_NAME" '.[$k] // {}' "$SYNC_SUMMARIES")
  fi

  bodyfile=$(mktemp)
  printf '%s' "$meta" | jq -r \
    --arg scenario "$SCENARIO_NAME" --arg repo "$OWNER/$REPO" --arg feature "$feature" \
    --arg testdata "$testdata" --argjson counts "$counts" --arg fndesign "$fndesign" \
    --argjson summary "$summary" \
    -f "$TPL_DIR/scenario-parent.jq" >"$bodyfile"
  if [[ -n "$sync_id" ]]; then
    PARENT_NUM="$sync_id"; edit_issue "$PARENT_NUM" "$title" "$bodyfile"
  else
    url=$(create_issue "$title" "$bodyfile" "$(parent_label)"); PARENT_NUM=$(issue_num_from_url "$url")
  fi
  PARENT_URL="https://github.com/$OWNER/$REPO/issues/$PARENT_NUM"
  # write the handles we have now; main rewrites once more if the board hands back a new item id
  write_meta_sync "$PARENT_NUM" "$PARENT_URL" "$PARENT_ITEM_CACHED"
  rm -f "$bodyfile"
}

# ---------------------------------------------------------------- main
if   [[ -f "$TOPIC/issue.md" ]];      then KIND=issue
elif [[ -f "$TOPIC/scenario.html" ]]; then KIND=scenario
else echo "no issue.md or scenario.html in $TOPIC" >&2; exit 1; fi

# full scenario/topic name (used in body footer + parent title)
if [[ "$KIND" == scenario ]]; then
  SCENARIO_NAME=$(meta_json | jq -r '.scenario // "scenario"')
else
  SCENARIO_NAME=$(grep -m1 -E '^# ' "$TOPIC/issue.md" | sed -E 's/^#+ +//')
  [[ -n "$SCENARIO_NAME" ]] || SCENARIO_NAME=$(basename "$TOPIC")
fi

# ---- per-topic answers: Priority + Issue Types are decided PER TOPIC (asked by the playbook before the first sync),
#      not once for the whole board. Precedence: env SYNC_* > scenario-meta.syncOptions > config.json defaults. ----
OPTS='{}'
if [[ "$KIND" == scenario ]]; then
  OPTS=$(meta_json | jq -c '.syncOptions // {}')
  v=$(jq -r '.priority // empty' <<<"$OPTS");   if [[ -n "$v" ]]; then PRIORITY_VALUE="$v"; fi
  v=$(jq -r '.parentType // empty' <<<"$OPTS"); if [[ -n "$v" ]]; then PARENT_TYPE="$v"; fi
  v=$(jq -r '.taskType // empty' <<<"$OPTS");   if [[ -n "$v" ]]; then TASK_TYPE="$v"; fi
fi
if [[ -n "${SYNC_PRIORITY:-}" ]];    then PRIORITY_VALUE="$SYNC_PRIORITY"; fi
if [[ -n "${SYNC_PARENT_TYPE:-}" ]]; then PARENT_TYPE="$SYNC_PARENT_TYPE"; fi
if [[ -n "${SYNC_TASK_TYPE:-}" ]];   then TASK_TYPE="$SYNC_TASK_TYPE"; fi
# parent issue (the epic the topic parent nests under) is a per-topic ANSWER too. config.json's parent_issue_prefix is only
# the repo SUGGESTED when asking; without an answer the script does not nest and says so.
PARENT_SUGGESTED="$PARENT_PREFIX"; PARENT_ISSUE=""; PARENT_ANSWERED=0
if [[ "$KIND" == scenario ]]; then
  if [[ "$(jq -r 'has("parentIssue")' <<<"$OPTS")" == true ]]; then PARENT_ISSUE=$(jq -r '.parentIssue // ""' <<<"$OPTS"); PARENT_ANSWERED=1; fi
fi
if [[ -n "${SYNC_PARENT_ISSUE+x}" ]]; then PARENT_ISSUE="$SYNC_PARENT_ISSUE"; PARENT_ANSWERED=1; fi

CREATED=0; UPDATED=0; TASK_STATUSES=(); PARENT_ITEM_CACHED=""

# ---- single task: update just this one (must already be synced with the topic) ----
if [[ "$MODE" == task ]]; then
  if [[ -z "$(jq -r '.sync.id // empty' "$TASK_FILE")" ]]; then
    echo "task not synced yet (no .sync.id) — run a full topic sync first: sync-task.sh $TOPIC" >&2; exit 1
  fi
  echo "sync (single task, $KIND): $TASK_FILE  →  $OWNER/$REPO  project #$PROJECT_NUMBER"
  process_task "$TASK_FILE"
  echo "done: updated 1 task"
  exit 0
fi

# ---- topic: the parent (+ every task, unless --parent) ----
echo "sync ($KIND$([[ $PARENT_ONLY == 1 ]] && echo ', parent-only')): $TOPIC  →  $OWNER/$REPO  project #$PROJECT_NUMBER"
if [[ "$KIND" == issue ]]; then parent_issue_md; else parent_scenario; fi
echo "  parent #$PARENT_NUM"
PARENT_ITEM=$(ensure_on_board "$PARENT_URL" "$PARENT_ITEM_CACHED")
if [[ "$PARENT_ITEM" != "$PARENT_ITEM_CACHED" ]]; then   # first time on the board — keep the handle
  if [[ "$KIND" == issue ]]; then write_parent_marker "$PARENT_ITEM"
  else                            write_meta_sync "$PARENT_NUM" "$PARENT_URL" "$PARENT_ITEM"; fi
fi

set_sprint "$PARENT_ITEM"
set_priority "$PARENT_ITEM"
set_issue_type "$PARENT_NUM" "$PARENT_TYPE"
if [[ "$PARENT_ANSWERED" == 1 ]]; then
  link_under_parent "$PARENT_NUM"
else
  echo "  warn: no parent issue chosen for this topic — NOT nested. Ask the user which issue number${PARENT_SUGGESTED:+ (suggested repo: ${PARENT_SUGGESTED%#})}, save it as scenario-meta.syncOptions.parentIssue (\"<owner>/<repo>#<number>\", or \"\" for none), and run again." >&2
fi

while IFS= read -r taskfile; do
  [[ -n "$taskfile" ]] || continue
  if [[ "$PARENT_ONLY" == 1 ]]; then
    TASK_STATUSES+=("$(jq -r '.status // "pending"' "$taskfile")")   # rollup only — don't touch task cards
  else
    process_task "$taskfile"
  fi
done < <(tasks_list)

set_status "$PARENT_ITEM" "$(status_board_name "$(rollup_status)")"
parent_rollup "$PARENT_ITEM"
if [[ "$(rollup_status)" == done ]] && applies "$ASSIGN_APPLY_TO" parent; then assign_syncer "$PARENT_NUM"; fi
echo "done: created=$CREATED updated=$UPDATED  parent-status=$(rollup_status)"
