---
name: jira
description: Use when the user wants to connect Claude to Jira Cloud, set up or refresh a Jira API token, or search/read/create/update/comment on/transition Jira issues via the REST API. Triggers include "/jira", "connect to Jira", "set up Jira", "my Jira token expired", 401 from a Jira call, or any request to query/bulk-edit Jira issues.
---

# Jira

Talks to Jira Cloud's REST API v3 using a per-user API token stored locally at
`~/.jira/credentials` (chmod 600, never committed to any repo). One setup
covers every project on this machine.

## First use / reconnecting

If `~/.jira/credentials` doesn't exist yet, or `jira_env.sh` reports 401/expired,
walk the user through setup **conversationally** — don't just dump a script at them:

1. Ask for their **org base URL** (e.g. `https://yourteam.atlassian.net`).
2. Tell them to create a token at **https://id.atlassian.com/manage-profile/security/api-tokens**
   (log in with the Jira account they want to act as), then paste it here.
   Mention the token owner must be the same account they give as the email below —
   using a different account's email against someone else's token 401s.
3. Ask for the **account email** that owns the token.
4. Ask if they set an **expiry date** on the token (optional — enables proactive
   expiry warnings; skip if unsure).
5. Run setup via stdin so the token never touches argv/`ps`/shell history:
   ```bash
   ~/.agents/skills/jira/scripts/jira_setup.sh <<'EOF'
   https://yourteam.atlassian.net
   user@example.com
   <pasted-token>
   2027-01-15
   EOF
   ```
   (Leave line 4 blank if no expiry was set.) The script verifies the
   credentials against `/rest/api/3/myself` before saving — report the result
   (connected as X, or the specific auth error) back to the user.

To reconnect later (new token, rotated token, different org), just rerun the
same command — it overwrites the file.

## Making calls

```bash
source ~/.agents/skills/jira/scripts/jira_env.sh   # exports JIRA_BASE/EMAIL/TOKEN/CLOUDID, warns near expiry
~/.agents/skills/jira/scripts/jira.sh -s "$JIRA_BASE/rest/api/3/myself"
```

`jira.sh` is a thin curl wrapper: it sources the env, adds Basic auth +
`Accept: application/json`, prints the response body, and surfaces a clear
message on 401 (expired/invalid/wrong-owner token) or 410 (removed endpoint).
Pass any curl args through it.

## Common operations

| Task | Call |
|---|---|
| Who am I | `jira.sh -s "$JIRA_BASE/rest/api/3/myself"` |
| Get an issue | `jira.sh -s "$JIRA_BASE/rest/api/3/issue/PROJ-123"` |
| Search (JQL) | see `jira_search.sh` below — do **not** use `/rest/api/3/search`, it's removed (410) |
| Create issue | `jira.sh -X POST -H "Content-Type: application/json" "$JIRA_BASE/rest/api/3/issue" --data '{"fields":{"project":{"key":"PROJ"},"summary":"...","issuetype":{"name":"Task"}}}'` |
| Update fields | `jira.sh -X PUT -H "Content-Type: application/json" "$JIRA_BASE/rest/api/3/issue/PROJ-123?notifyUsers=false" --data '{"fields":{"summary":"New title"}}'` (204 = success) |
| Add comment | `jira.sh -X POST -H "Content-Type: application/json" "$JIRA_BASE/rest/api/3/issue/PROJ-123/comment" --data '{"body":{"type":"doc","version":1,"content":[{"type":"paragraph","content":[{"type":"text","text":"..."}]}]}}'` |
| List transitions | `jira.sh -s "$JIRA_BASE/rest/api/3/issue/PROJ-123/transitions"` |
| Do a transition | `jira.sh -X POST -H "Content-Type: application/json" "$JIRA_BASE/rest/api/3/issue/PROJ-123/transitions" --data '{"transition":{"id":"31"}}'` |
| Discover fields | `jira.sh -s "$JIRA_BASE/rest/api/3/field"` or `.../issue/PROJ-123/editmeta` |

Always pass `?notifyUsers=false` on bulk edits to avoid spamming watchers.
Split unrelated field updates into separate PUTs so one rejected field
doesn't block the others.

## Searching (JQL, paginated)

```bash
~/.agents/skills/jira/scripts/jira_search.sh 'project = PROJ AND status = Done' 'summary,status,updated' /tmp/proj_done.jsonl
```

Writes one deduped JSON object per line to the output file — never dump large
result sets into chat context, `jq`/`grep` the file instead. Uses
`/rest/api/3/search/jql` with `nextPageToken` paging (the old `startAt`-based
`/search` endpoint returns HTTP 410). Rank-ordered JQL can repeat one issue at
a page boundary; this script dedupes by key automatically.

## Token expiry & re-notification

- If an expiry date was recorded during setup, every `source jira_env.sh`
  checks it and warns when ≤7 days remain or once it's passed.
- Without a recorded expiry, `jira.sh` still catches a 401 reactively and
  tells the user to rerun `jira_setup.sh`.
- Regenerating: https://id.atlassian.com/manage-profile/security/api-tokens →
  revoke the old one only after the new one is saved and verified.

## Security notes

- The token lives only in `~/.jira/credentials` (mode 600), never in a repo,
  never in argv, never printed. If the user is in a project directory with a
  `.gitignore`, no extra entry is needed — the credential is outside the repo
  entirely.
- Never send the token anywhere but the org's own `*.atlassian.net` (or
  configured base URL) domain.
