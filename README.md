# skills

Personal collection of Claude Code skills, published for reuse.

## Installing

Fastest way — installs every skill in this repo, no clone needed:

```bash
npx github:idiotamit8/skills
```

This symlinks each `<name>/SKILL.md` folder into `~/.claude/skills/`. Safe to
rerun: it no-ops if already installed, and backs up (never deletes) anything
unexpected already at that path. Start a new Claude Code session afterwards
to pick up the installed skill(s).

Manual alternative — each top-level folder is a self-contained skill
(`<name>/SKILL.md` + optional `scripts/`):

```bash
git clone https://github.com/idiotamit8/skills ~/skills-repo
ln -s ~/skills-repo/jira ~/.claude/skills/jira   # repeat per skill you want
```

## Available skills

- **[jira](jira/SKILL.md)** — connect Claude to Jira Cloud (per-user API token
  stored locally, never committed), then search/read/create/update/comment on/
  transition issues via the REST API. Invoke with `/jira`.
