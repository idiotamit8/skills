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
  tracker, Jira epics/stories, and/or a Confluence report tree, including
  rate-limit handling for a Claude subscription OAuth token.
- **[chococrm-docs](chococrm-docs/SKILL.md)** — produce ChocoCRM's official
  house-format DOCX documents (policies, standards, procedures, evidence
  packs) with the correct cover page, control tables and Markdown→DOCX
  converter.
- **[buddy](buddy/SKILL.md)** — delegate a task to a background subagent
  running under its own, separate Claude subscription (per-user OAuth token
  stored locally, never committed), with two-way follow-ups and per-response
  cost reported in Thai Baht. Invoke with `/buddy`.

## Revision history

| Date | Skill | Change |
|---|---|---|
| 2026-09-17 | buddy | Added — delegates to a second Claude subscription via `claude setup-token`, `~/.buddy/credentials` (chmod 600), `--model`/`--effort` passthrough with saved defaults (`claude-sonnet-4-6`/`high`), per-response cost in THB (fixed 1 USD = 32 THB). |
| 2026-09-10 | jira | Added manager point/subtask shorthand parsing (backfill vs. create, Man-hours vs. Point Task conversion) |
| 2026-09-03 | chococrm-docs | Added — house DOCX template, style rules, Markdown→DOCX converter |
| 2026-09-03 | pentest-scan-to-jira | Added optional Confluence posting phase; hardened secret redaction (Discord-token shape, long hex runs, JSON-escaped values, Azure connection strings) |
| 2026-08-28 | grafana, pentest-scan-to-jira | Published to repo |
| 2026-08-08 | jira | Added Tempo app support, subtask/worklog/bulk patterns, jira-cleaner audit-trail routing |
| 2026-07-31 | jira | Initial skill added; npx installer; companion-skill suggestions |

## Suggested additional skills

These are other people's repos, not part of this one — review each before
installing, same as you would any third-party dependency:

```bash
npx skills add mattpocock/skills           # Matt Pocock — general TS/engineering skill pack
npx skills add thananon/9arm-skills        # thananon — engineering + productivity skills (incl. the qwen-agent/9arm delegation flow)
npx skills add multica-ai/andrej-karpathy-skills   # CLAUDE.md behavior guide derived from Andrej Karpathy's LLM-coding-pitfalls notes
```
