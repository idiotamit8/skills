# skills

Personal collection of Claude Code skills, published for reuse.

## Installing

Recommended — via [`skills`](https://github.com/vercel-labs/skills), the
shared agent-skills CLI (works for Claude Code, Cursor, and 70+ other agents;
also supports `list`/`update`/`remove`):

```bash
npx skills add idiotamit8/skills
```

Alternative — this repo's own installer (Claude Code only, no extra
dependency beyond Node): symlinks each `<name>/SKILL.md` folder straight into
`~/.claude/skills/`. Safe to rerun: no-ops if already installed, and backs up
(never deletes) anything unexpected already at that path.

```bash
npx github:idiotamit8/skills
```

Either way, start a new Claude Code session afterwards to pick up the
installed skill(s).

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
- **[grafana](grafana/SKILL.md)** — query a self-hosted Grafana instance and
  its Loki (logs) and Tempo (traces) datasources over the HTTP API, without a
  browser. Token lives in the macOS Keychain, never in a repo.
- **[pentest-scan-to-jira](pentest-scan-to-jira/SKILL.md)** — end-to-end
  pipeline for pentesting repos with Strix and landing results as an Excel
  tracker plus Jira epics/stories, including rate-limit handling for a Claude
  subscription OAuth token.

## Suggested additional skills

These are other people's repos, not part of this one — review each before
installing, same as you would any third-party dependency:

```bash
npx skills add mattpocock/skills           # Matt Pocock — general TS/engineering skill pack
npx skills add thananon/9arm-skills        # thananon — engineering + productivity skills (incl. the qwen-agent/9arm delegation flow)
npx skills add multica-ai/andrej-karpathy-skills   # CLAUDE.md behavior guide derived from Andrej Karpathy's LLM-coding-pitfalls notes
```
