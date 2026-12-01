#!/usr/bin/env python3
"""Install the trust-me-bro-ai kit into the repo's AI tools.

Skills — one stub per kit skill, written to every folder below so each tool
finds every skill natively (agent playbooks under agent-skill/ are left out;
they are reached through the agents):

  .claude/skills/<name>/SKILL.md   Claude Code, OpenCode
  .agents/skills/<name>/SKILL.md   Codex, Antigravity, ZCode, OpenCode

Agents — one file per source in initialize/agents/, in each chosen tool's own
folder and format (the source body is the agent's system prompt):

  claude       .claude/agents/<name>.md
  opencode     .opencode/agents/<name>.md
  codex        .codex/agents/<name>.toml
  antigravity  .agents/agents/<name>.md
  zcode        .zcode/agents/<name>.md

A source's `model` / `effort` fields are Claude Code values and go into the
Claude Code file only; the other tools keep their session's model.

Hooks — opt-in, from the list in initialize/hooks/hooks.json (--list-hooks
shows it). --hooks picks them; each is written into the chosen tools that
support hooks (Claude Code: .claude/settings.json, Codex: .codex/hooks.json),
next to any hooks the repo already has.

--tools picks the tools for agents and hooks; without it, the tools that
already hold agents written by this script are refreshed. Without --hooks, the
hooks already installed are refreshed. Only files carrying the install
marker are written, refreshed or removed; anything else is left alone.
Idempotent, stdlib only.

Usage (from anywhere):
  python3 trust-me-bro-ai/skills/initialize/scripts/install-tools.py [--tools claude,codex,...] [--hooks answer-style,...] [--dry-run]
  python3 trust-me-bro-ai/skills/initialize/scripts/install-tools.py --list-hooks
"""
import argparse
import json
import pathlib
import shutil
import sys

MARKER_TEXT = "installed by trust-me-bro-ai install-tools — re-run it instead of editing this file"
SKILL_MARKER = f"<!-- {MARKER_TEXT} -->"
LEGACY_INDEX_MARKER = "run $skill-sync instead"
SKILL_DIRS = (".claude/skills", ".agents/skills")

SCRIPT = pathlib.Path(__file__).resolve()
KIT_ROOT = SCRIPT.parents[3]  # <repo>/trust-me-bro-ai
REPO_ROOT = SCRIPT.parents[4]
AGENT_SOURCES = KIT_ROOT / "skills" / "initialize" / "agents"
HOOK_DIR = KIT_ROOT / "skills" / "initialize" / "hooks"
HOOK_PATH = f"{KIT_ROOT.name}/skills/initialize/hooks/"  # marks a hook command as ours
HOOK_FILES = {"claude": ".claude/settings.json", "codex": ".codex/hooks.json"}


def split_frontmatter(text):
    if not text.startswith("---\n"):
        return {}, text
    end = text.find("\n---", 4)
    if end == -1:
        return {}, text
    fields, lines, i = {}, text[4:end].splitlines(), 0
    while i < len(lines):
        line = lines[i]
        i += 1
        if not line or line[0] in " #\t" or ":" not in line:
            continue
        key, _, value = line.partition(":")
        value = value.strip()
        if value in (">", "|", ">-", "|-"):
            block = []
            while i < len(lines) and (not lines[i] or lines[i][0] in " \t"):
                block.append(lines[i].strip())
                i += 1
            value = " ".join(b for b in block if b)
        elif len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        fields[key.strip()] = value
    body = text[end + 4:].lstrip("\n")
    return fields, body


# ---------- skills ----------

def kit_skills():
    skills = {}
    for path in sorted((KIT_ROOT / "skills").rglob("SKILL.md")):
        if "skill-evaluation" in path.parts or "agent-skill" in path.parts:
            continue
        fm, _ = split_frontmatter(path.read_text(encoding="utf-8"))
        name, desc = fm.get("name"), fm.get("description")
        if not name or not desc:
            print(f"warn: {path.relative_to(REPO_ROOT)} has no name/description — skipped")
            continue
        if name in skills:
            sys.exit(f"error: two kit skills are named '{name}': "
                     f"{skills[name]['path']} and {path.relative_to(REPO_ROOT)}")
        skills[name] = {"description": desc, "path": path.relative_to(REPO_ROOT).as_posix()}
    return skills


def stub_text(name, skill):
    return (
        "---\n"
        f"name: {name}\n"
        f"description: {json.dumps(skill['description'], ensure_ascii=False)}\n"
        "---\n\n"
        f"{SKILL_MARKER}\n\n"
        f"Read `{skill['path']}` and follow it.\n"
    )


def install_skills(skills, dry_run):
    for rel in SKILL_DIRS:
        base = REPO_ROOT / rel
        counts = {"added": 0, "updated": 0, "unchanged": 0, "removed": 0}
        skipped = []
        for name, skill in skills.items():
            target = base / name / "SKILL.md"
            want = stub_text(name, skill)
            if target.exists():
                have = target.read_text(encoding="utf-8")
                if MARKER_TEXT not in have:
                    skipped.append(name)
                    continue
                if have == want:
                    counts["unchanged"] += 1
                    continue
                counts["updated"] += 1
            else:
                counts["added"] += 1
            if not dry_run:
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(want, encoding="utf-8")
        if base.is_dir():
            for child in sorted(base.iterdir()):
                skill_md = child / "SKILL.md"
                if not skill_md.is_file() or child.name in skills:
                    continue
                text = skill_md.read_text(encoding="utf-8")
                if MARKER_TEXT in text or LEGACY_INDEX_MARKER in text:
                    counts["removed"] += 1
                    print(f"  remove {rel}/{child.name}/")
                    if not dry_run:
                        shutil.rmtree(child)
        report(rel, counts, skipped)


# ---------- agents ----------

def agent_sources():
    agents = {}
    for path in sorted(AGENT_SOURCES.glob("*.md")):
        fm, body = split_frontmatter(path.read_text(encoding="utf-8"))
        name, desc = fm.get("name"), fm.get("description")
        if not name or not desc or not body.strip():
            print(f"warn: {path.relative_to(REPO_ROOT)} needs name, description and a body — skipped")
            continue
        agents[name] = {"description": desc, "prompt": body.rstrip() + "\n",
                        "claude": [f"{k}: {fm[k]}" for k in ("model", "effort") if fm.get(k)]}
    return agents


def md_agent(fields, claude=False):
    def render(name, agent):
        lines = ["---", f"# {MARKER_TEXT}"]
        for key in fields + (agent["claude"] if claude else []):
            if key == "name":
                lines.append(f"name: {name}")
            elif key == "description":
                lines.append(f"description: {json.dumps(agent['description'], ensure_ascii=False)}")
            else:
                lines.append(key)
        return "\n".join(lines) + "\n---\n\n" + agent["prompt"]
    return render


def toml_agent(name, agent):
    prompt = agent["prompt"]
    if "'''" in prompt:
        sys.exit(f"error: agent '{name}' prompt contains ''' — cannot write it as a TOML literal string")
    return (
        f"# {MARKER_TEXT}\n"
        f"name = {json.dumps(name)}\n"
        f"description = {json.dumps(agent['description'], ensure_ascii=False)}\n"
        f"developer_instructions = '''\n{prompt}'''\n"
    )


TOOLS = {
    "claude": (".claude/agents", ".md", md_agent(["name", "description"], claude=True)),
    "opencode": (".opencode/agents", ".md", md_agent(["description", "mode: subagent"])),
    "codex": (".codex/agents", ".toml", toml_agent),
    "antigravity": (".agents/agents", ".md", md_agent(["name", "description"])),
    "zcode": (".zcode/agents", ".md", md_agent(["name", "description"])),
}


def installed_tools():
    found = []
    for tool, (rel, ext, _) in TOOLS.items():
        base = REPO_ROOT / rel
        if base.is_dir() and any(MARKER_TEXT in p.read_text(encoding="utf-8")
                                 for p in base.glob(f"*{ext}") if p.is_file()):
            found.append(tool)
    return found


def install_agents(agents, tools, dry_run):
    for tool in tools:
        rel, ext, render = TOOLS[tool]
        base = REPO_ROOT / rel
        counts = {"added": 0, "updated": 0, "unchanged": 0, "removed": 0}
        skipped = []
        for name, agent in agents.items():
            target = base / f"{name}{ext}"
            want = render(name, agent)
            if target.exists():
                have = target.read_text(encoding="utf-8")
                if MARKER_TEXT not in have:
                    skipped.append(name)
                    continue
                if have == want:
                    counts["unchanged"] += 1
                    continue
                counts["updated"] += 1
            else:
                counts["added"] += 1
            if not dry_run:
                base.mkdir(parents=True, exist_ok=True)
                target.write_text(want, encoding="utf-8")
        if base.is_dir():
            for path in sorted(base.glob(f"*{ext}")):
                if path.stem in agents or not path.is_file():
                    continue
                if MARKER_TEXT in path.read_text(encoding="utf-8"):
                    counts["removed"] += 1
                    print(f"  remove {rel}/{path.name}")
                    if not dry_run:
                        path.unlink()
        report(f"{rel} ({tool})", counts, skipped)


# ---------- hooks ----------

def hook_list():
    path = HOOK_DIR / "hooks.json"
    return {h["name"]: h for h in json.loads(path.read_text(encoding="utf-8"))} if path.exists() else {}


def hook_command(hook):
    return ('cat "${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel)}/'
            f'{HOOK_PATH}{hook["prints"]}"')


def ours(handler):
    return isinstance(handler, dict) and HOOK_PATH in str(handler.get("command", ""))


def installed_hooks(hooks):
    by_cmd = {hook_command(h): name for name, h in hooks.items()}
    found = set()
    for rel in HOOK_FILES.values():
        path = REPO_ROOT / rel
        if not path.is_file():
            continue
        for groups in json.loads(path.read_text(encoding="utf-8")).get("hooks", {}).values():
            for group in groups:
                for handler in group.get("hooks", []):
                    if ours(handler) and handler.get("command") in by_cmd:
                        found.add(by_cmd[handler["command"]])
    return sorted(found)


def install_hooks(hooks, chosen, tools, dry_run):
    for tool in tools:
        if tool not in HOOK_FILES:
            print(f"hooks ({tool}): not supported yet — skipped")
            continue
        path = REPO_ROOT / HOOK_FILES[tool]
        data = json.loads(path.read_text(encoding="utf-8")) if path.is_file() else {}
        before = json.dumps(data, sort_keys=True)
        events = data.setdefault("hooks", {})
        for event in list(events):
            kept = []
            for group in events[event]:
                group["hooks"] = [h for h in group.get("hooks", []) if not ours(h)]
                if group["hooks"]:
                    kept.append(group)
            events[event] = kept
        for name in chosen:
            hook = hooks[name]
            events.setdefault(hook["event"], []).append(
                {"hooks": [{"type": "command", "command": hook_command(hook)}]})
        for event in [e for e, groups in events.items() if not groups]:
            del events[event]
        if not events:
            del data["hooks"]
        changed = json.dumps(data, sort_keys=True) != before
        print(f"{HOOK_FILES[tool]} ({tool}): {', '.join(chosen) or 'no kit hooks'}"
              + (" — updated" if changed else " — unchanged"))
        if changed and not dry_run:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def report(label, counts, skipped):
    summary = ", ".join(f"{v} {k}" for k, v in counts.items() if v)
    print(f"{label}: {summary or 'nothing to do'}")
    for name in skipped:
        print(f"  skip {label.split(' ')[0]}/{name} — something not installed by this script already uses the name")


def main():
    parser = argparse.ArgumentParser(description="Install the trust-me-bro-ai kit into the repo's AI tools.")
    parser.add_argument("--tools", help=f"comma-separated, any of: {', '.join(TOOLS)}")
    parser.add_argument("--hooks", help="comma-separated hook names — see --list-hooks")
    parser.add_argument("--list-hooks", action="store_true", help="list the kit's hooks and exit")
    parser.add_argument("--dry-run", action="store_true", help="show what would change, write nothing")
    args = parser.parse_args()

    hooks = hook_list()
    if args.list_hooks:
        for name, hook in hooks.items():
            print(f"{name} ({hook['event']}): {hook['description']}")
        return

    if args.tools:
        tools = [t.strip() for t in args.tools.split(",") if t.strip()]
        unknown = [t for t in tools if t not in TOOLS]
        if unknown:
            sys.exit(f"error: unknown tool(s): {', '.join(unknown)} — choose from {', '.join(TOOLS)}")
    else:
        tools = installed_tools()

    skills = kit_skills()
    note = " (dry run)" if args.dry_run else ""
    print(f"{len(skills)} kit skills under {KIT_ROOT.relative_to(REPO_ROOT)}/skills{note}")
    install_skills(skills, args.dry_run)

    agents = agent_sources()
    if not tools:
        print(f"agents: no tool chosen — pass --tools (any of: {', '.join(TOOLS)})")
        return
    print(f"{len(agents)} agents for: {', '.join(tools)}{note}")
    install_agents(agents, tools, args.dry_run)

    if args.hooks is not None:
        chosen = [h.strip() for h in args.hooks.split(",") if h.strip()]
        unknown = [h for h in chosen if h not in hooks]
        if unknown:
            sys.exit(f"error: unknown hook(s): {', '.join(unknown)} — see --list-hooks")
    else:
        chosen = installed_hooks(hooks)
    install_hooks(hooks, chosen, tools, args.dry_run)


if __name__ == "__main__":
    main()
