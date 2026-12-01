#!/usr/bin/env python3
"""Install the trust-me-bro-ai kit into the repo's AI tools.

Skills: one stub per kit skill, written to every folder below so each tool finds
every skill natively:

  .claude/skills/<name>/SKILL.md   Claude Code, OpenCode
  .agents/skills/<name>/SKILL.md   Codex, Antigravity, ZCode, OpenCode

A stub carries the skill's own name + description and points to the real
SKILL.md inside the kit. Only stubs carrying MARKER are written, refreshed or
removed by this script; any other skill folder is left alone. Idempotent,
stdlib only.

Usage (from anywhere):
  python3 trust-me-bro-ai/skills/initialize/scripts/install-tools.py [--dry-run]
"""
import argparse
import json
import pathlib
import shutil
import sys

MARKER = "<!-- installed by trust-me-bro-ai install-tools — re-run it instead of editing this file -->"
LEGACY_INDEX_MARKER = "run $skill-sync instead"
SKILL_DIRS = (".claude/skills", ".agents/skills")

SCRIPT = pathlib.Path(__file__).resolve()
KIT_ROOT = SCRIPT.parents[3]  # <repo>/trust-me-bro-ai
REPO_ROOT = SCRIPT.parents[4]


def read_frontmatter(path):
    text = path.read_text(encoding="utf-8")
    if not text.startswith("---\n"):
        return {}
    end = text.find("\n---", 4)
    if end == -1:
        return {}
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
    return fields


def kit_skills():
    skills = {}
    for path in sorted((KIT_ROOT / "skills").rglob("SKILL.md")):
        if "skill-evaluation" in path.parts:
            continue
        fm = read_frontmatter(path)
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
        f"{MARKER}\n\n"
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
                if MARKER not in have:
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
                if MARKER in text or LEGACY_INDEX_MARKER in text:
                    counts["removed"] += 1
                    print(f"  remove {rel}/{child.name}/")
                    if not dry_run:
                        shutil.rmtree(child)
        summary = ", ".join(f"{v} {k}" for k, v in counts.items() if v)
        print(f"{rel}: {summary or 'nothing to do'}")
        for name in skipped:
            print(f"  skip {rel}/{name}/ — a skill not installed by this script already uses the name")


def main():
    parser = argparse.ArgumentParser(description="Install the trust-me-bro-ai kit into the repo's AI tools.")
    parser.add_argument("--dry-run", action="store_true", help="show what would change, write nothing")
    args = parser.parse_args()
    skills = kit_skills()
    print(f"{len(skills)} kit skills under {KIT_ROOT.relative_to(REPO_ROOT)}/skills"
          + (" (dry run)" if args.dry_run else ""))
    install_skills(skills, args.dry_run)


if __name__ == "__main__":
    main()
