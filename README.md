# skills

Personal collection of Claude Code skills, published for reuse.

## Installing a skill

Each top-level folder is a self-contained skill (`<name>/SKILL.md` + optional
`scripts/`). To install one for yourself:

```bash
git clone <this-repo-url> ~/skills-repo
ln -s ~/skills-repo/jira ~/.claude/skills/jira   # repeat per skill you want
```

Claude Code picks up any skill symlinked (or copied) into `~/.claude/skills/`.
Restart Claude Code (or start a new session) after installing.

## Available skills

- **[jira](jira/SKILL.md)** — connect Claude to Jira Cloud (per-user API token
  stored locally, never committed), then search/read/create/update/comment on/
  transition issues via the REST API. Invoke with `/jira`.
