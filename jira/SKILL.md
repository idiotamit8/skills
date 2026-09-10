---
name: jira
description: Use when the user wants to connect Claude to Jira Cloud, set up or refresh a Jira API token, open/create a Jira card, or search/read/update/comment on/transition Jira issues via the REST API. Also use right after a coding task/debugging session has just been completed and verified, to suggest logging the session to Jira. Triggers include "/jira", "connect to Jira", "set up Jira", "open a card/ticket", "log this to jira", "my Jira token expired", 401 from a Jira call, or any request to query/bulk-edit Jira issues.
---

# Jira

Talks to Jira Cloud's REST API v3 using a per-user API token stored locally at
`~/.jira/credentials` (chmod 600, never committed to any repo). One setup
covers every project on this machine.

## First use / reconnecting

If `~/.jira/credentials` doesn't exist yet, or `jira_env.sh` reports 401/expired,
walk the user through setup **conversationally** — don't just dump a script at them:

1. Ask for their **org base URL** — suggest `https://chococard.atlassian.net`
   (the chococrm org) as the default, but still let them confirm or override
   it for a different org. Blank input to `jira_setup.sh` falls back to that
   default automatically.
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
| Create a subtask | Same as "Create issue" plus `"parent":{"key":"PROJ-100"}` and the subtask issue-type id (see below) |
| Log work | `jira.sh -X POST -H "Content-Type: application/json" "$JIRA_BASE/rest/api/3/issue/PROJ-123/worklog?notifyUsers=false" --data '{"timeSpentSeconds":1200,"started":"2026-08-07T09:00:00.000+0700"}'` (201 = success) |

Always pass `?notifyUsers=false` on bulk edits to avoid spamming watchers.
Split unrelated field updates into separate PUTs so one rejected field
doesn't block the others. Any field that appears on the create screen
(check `createmeta`, see below) can be set directly in the initial `POST
/issue` call — dates, assignee, custom fields — no separate PUT needed
afterward. Transition ids are per-project workflow, not global — always run
"List transitions" first rather than assuming an id (e.g. `31`) carries over
from another project.

## Opening a card (chococrm conventions)

For chococrm (`chococard.atlassian.net`, project `BTIP` unless told otherwise),
follow this field-by-field routine instead of the generic one-liner above.
**Always show the full draft — summary, description, dates, priority — and
get an explicit go-ahead before creating**, the same way you would before
opening a GitHub issue: it's visible to the whole team and triggers
notifications.

| Field | Rule |
|---|---|
| **Issue type** | **Story** if the requirement needs multiple people/roles to complete; **Task** if it's one person's work, doable in one sitting. Ask if it's ambiguous which one applies. |
| **Start date** (`customfield_10427` on BTIP) | Default to today (card creation date) — **unless** the summary/description names a specific date/timestamp/duration (see below), which wins. |
| **Due date** (`duedate`) | Ask the user. If they don't have one in mind, suggest one from scope (table below) and let them confirm/adjust — **unless** the summary/description names a specific date/timestamp/duration, which wins over the suggestion. |
| **Delivery date** (`customfield_10554` on BTIP) | Leave blank at creation — this is the user's to fill in later, never set it here. |
| **Summary** | Must start `[<app-name>], [<role>], [<scope>]` then a short description. See format below. |
| **Description** | Structured, plain-language, see template below. |
| **Priority** | Suggest from the impact/urgency table below, state the one-line reasoning, let the user confirm/override, then set it. Don't set it silently. |

**Summary format:** `[<app-name>], [<role>], [<scope>] <short description>`

- `app-name` — the repo/service the work is against, e.g. `mkone-api`. Infer from the current project if obvious; otherwise ask.
- `role` — the discipline doing the work, e.g. `Backend`, `Frontend`, `DevOps`, `QA`.
- `scope` — the nature of the engagement: `CR` (change request), `Support`, `Meeting`, `Onsite`, or similar. Ask if it isn't clear from context.
- Example: `[mkone-api], [Backend], [CR] Add pagination to /transactions endpoint`

Still calibrate the trailing description against 3–5 recent summaries from the
same project (`jira_search.sh 'project = BTIP ORDER BY created DESC' summary /tmp/recent.jsonl`,
then read the file) so tone and length match what the team already writes.

**Timestamp/duration override:** if the summary or the user's request names an
explicit date, time, or duration — *"Onsite visit 2026-08-10"*, *"Support call
14:00–16:00 Aug 5"*, *"3-day workshop Aug 10–12"* — parse it and use it
directly for start date (and due date, for ranges/durations) instead of
"today" or the scope-based suggestion. An explicit date always wins over a guess.

**Due-date suggestion by scope:**

| Scope | Suggested due date |
|---|---|
| Tiny (typo, copy tweak, one-line config) | +1 business day |
| Small (isolated bug fix, single endpoint/field) | +2–3 business days |
| Medium (new feature in one service, multi-file) | +5 business days (~1 week) |
| Large (cross-service, migration, multiple reviewers) | +10 business days (~2 weeks) |

**Priority suggestion (impact × urgency):**

| Situation | Priority |
|---|---|
| Production down, blocks all users, or data-loss risk | Highest |
| Customer-visible bug with no workaround, or blocks a whole team | High |
| Standard bug/feature, workaround exists | Medium |
| Cosmetic or low-traffic-path issue | Low |
| Nice-to-have, no urgency | Lowest |

**Description template** — borrows **to-tickets**'s "what to build" +
acceptance-criteria framing for Expected Result, and **management-talk**'s
impact-first, plain-language, no-code-identifiers rule for Issue/Impact:

- **Issue** — what's wrong or needed, in plain language (no stack traces, no file paths).
- **Impact** — who/what is affected and how badly, in product/customer terms.
- **Steps to Reproduce** — bugs only; a short numbered list, minimal repro.
- **Proposed Improvement** — how to address it.
- **Expected Result** — what "done" looks like, acceptance-criteria style.

Build and create the card with `jira_create_card.sh`, which turns these plain
sections into the Atlassian Document Format the API requires (no hand-rolled
ADF JSON needed):

```bash
~/.agents/skills/jira/scripts/jira_create_card.sh <<'EOF'
{
  "project": "BTIP",
  "issuetype": "Bug",
  "summary": "Login button unresponsive on Safari 17",
  "sections": {
    "issue": "Clicking Login on Safari 17 does nothing; no network request fires.",
    "impact": "Blocks all Safari 17 users from signing in (~15% of traffic).",
    "reproduce": ["Open the app in Safari 17", "Click Login", "Observe no request fires and no error shows"],
    "improvement": "Add a Safari-specific fallback for the button's click handler.",
    "expected_result": "Clicking Login on Safari 17 triggers the auth request and redirects, same as Chrome/Firefox."
  },
  "start_date": "2026-07-31",
  "start_date_field": "customfield_10427",
  "due_date": "2026-08-03",
  "priority": "High"
}
EOF
```

Omit `sections.reproduce` entirely for non-bug cards. Omit `delivery_date_field`
(or leave off any `delivery_date` value) so delivery date stays blank. Field
IDs above are BTIP's; for a different chococrm project, confirm with
`jira.sh -s "$JIRA_BASE/rest/api/3/issue/createmeta?projectKeys=<KEY>&issuetypeNames=<TYPE>&expand=projects.issuetypes.fields"` first.

### Bulk & scripted operations (chococrm)

For programmatic work (backfills, bulk subtask creation, worklog logging) —
as opposed to the one-card interactive flow above — skip the confirmation
step per item and work off a plan file instead: **collect** current state
via `jira_search.sh` → **plan** (per issue, include a field only if it's
currently empty) → **apply** the writes, logging pass/fail per issue.
Re-running the same plan is safe once applied fields are excluded from it.

Known custom-field ids (`customfield_*` ids are shared across the whole
site, but a field only appears on a given project/issue-type's create/edit
screen if `createmeta`/`editmeta` lists it — check before assuming reuse):

| Meaning | Field id | Project seen on |
|---|---|---|
| Start date | `customfield_10427` | BTIP, PLM |
| Due date | `duedate` (system) | all |
| Delivery date | `customfield_10554` | BTIP, PLM |
| Man-hours | `customfield_11314` | BTIP |
| Point Task | `customfield_10576` | BTIP, PLM |
| Rank (board order) | `customfield_10128` | BTIP |
| Sprint | `customfield_10127` | BTIP |

Gotchas learned the hard way:
- `overrideScreenSecurity=true` 403s for API-token users (Connect/Forge
  only) — don't bother with it. A plain PUT/POST still writes a custom
  field that's off-screen per `editmeta`/`createmeta`.
- Date fields take `YYYY-MM-DD`. To derive one from an ISO timestamp like
  `2026-03-02T11:26:51.070+0700`, take the first 10 characters.
- Editing an issue bumps its own `updated` timestamp — if a value you're
  about to write is derived from `updated`, read it **before** you write.
- **Log the session**, regardless of which project directory you're running
  from: `~/Documents/GitHub/jira-cleaner` is the audit trail for AI-driven
  chococrm Jira/Tempo work. Write the script(s) used, the plan/results, and
  any raw pulls into `jira-cleaner/log/<slug>/` for a recurring job (reused
  every run) or `jira-cleaner/log/<YYYY-MM-DD>-<slug>/` for a one-off — see
  that repo's `CLAUDE.md` for the full convention.

## mng-point: parsing a manager's point/subtask shorthand (chococrm)

Managers sometimes paste a flat list instead of a structured request, e.g.:

```
NT
[point]
- https://chococard.atlassian.net/browse/BNT-4406 45m
- https://chococard.atlassian.net/browse/BNT-4398 45m

[point,subtask]
https://chococard.atlassian.net/browse/BNT-4408
- [support] Config seq privilege category 0.5Hr
```

How to parse it:

- A team/person heading line (e.g. "NT", "Dhip") is just a grouping label —
  not a field to set anywhere.
- **`[point]`** + a bare issue link + a duration = **backfill only, no new
  subtask.** That link already *is* the card being logged for — typically
  already a Sub-task or Task, already Done, with an existing worklog whose
  `timespent` matches the stated duration exactly (check this — it's the
  tell that confirms "backfill" rather than "create"). Just set Man-hours
  and Point Task on that same card.
- **`[point,subtask]`** (equivalently a bullet tagged `[Subtask]`) + a parent
  issue link followed by bulleted `<title> <duration>` lines = **create a
  new Sub-task** under that parent for each bullet, assigned to the person
  named at the top of the message. "The mentioned parent" is normally the
  link line the bullets are grouped under — but also check the bullet text
  itself for an explicit issue key (e.g. "from BTIP-2614 Drop history...")
  since that can be the *actual* intended parent even when grouped under a
  different heading link (an Epic, say). If the two disagree, ask which one
  wins rather than silently picking.
- Duration shorthand: `45m` = 0.75h, `0.5Hr`/`1Hr`/`2Hr` = literal hours.
  This value is **Man-hours** (`customfield_11314`).
- **Point Task (`customfield_10576`) is NOT the same number as Man-hours.**
  It's a coarser effort/complexity estimate. This team's stated conversion:
  **1 hour ≈ 2–3 points** (use the midpoint, 2.5×, rounded), cross-checked
  against "1 new API ≈ 4–6 points". Compute `point_task = round(man_hours *
  2.5)` and show the resulting table for confirmation before writing —
  don't assume the fields are equal just because other flows in this repo
  (see `jira-cleaner`'s `fill-manhours` skill) copy one into the other —
  that's backfilling a value that's already known to be shared, not sizing
  brand-new work from scratch.
- `[support]` / `[Support]`-tagged items have a **minimum Point Task of
  2**, even when the hours-based formula rounds lower.
- Drop any `<@numericid>` mention tag pasted into the text — it's a
  Discord-style mention, not meaningful inside Jira. Ask who it refers to
  rather than pasting the raw ID into a field.
- This site **does** allow a Sub-task to be created with an Epic as its
  parent (confirmed via the API, even though that's non-standard Jira
  hierarchy) — don't assume it needs redirecting to a child Story unless
  the user says so; try it and report back if it's ever rejected.
- **Nickname → accountId when `/user/search` and `/user/picker` come up
  empty** (common for Thai nicknames not in `displayName`): find a card the
  person is already known to be on and read its `assignee` block instead.
- Always show the full backfill/create table (cards, titles, hours, points)
  and get an explicit go-ahead before writing — this is a multi-card,
  team-visible bulk operation, same rule as the interactive card-creation
  flow above.

## Searching (JQL, paginated)

```bash
~/.agents/skills/jira/scripts/jira_search.sh 'project = PROJ AND status = Done' 'summary,status,updated' /tmp/proj_done.jsonl
```

Writes one deduped JSON object per line to the output file — never dump large
result sets into chat context, `jq`/`grep` the file instead. Uses
`/rest/api/3/search/jql` with `nextPageToken` paging (the old `startAt`-based
`/search` endpoint returns HTTP 410). Rank-ordered JQL can repeat one issue at
a page boundary; this script dedupes by key automatically.

## Logging a work session (post-mortem → Jira)

Right after a coding task or debugging session is **completed and verified**
(tests pass, fix confirmed), proactively offer to log it:

1. **Ask**: "Want me to log this session to the Jira card?" Don't post anything
   without an explicit yes.
2. **Ask for the card**: request the Jira board or card URL/key if it isn't
   already known this session. A board URL alone doesn't identify one card —
   if that's what's given, ask which specific card on that board to log
   against. Extract the issue key (`PROJ-123`) from whatever URL is pasted.
3. **Draft with `/post-mortem`**: invoke the post-mortem skill to produce the
   root-cause/mechanism/fix/validation write-up for the session that just
   happened — that skill already targets an engineer audience, which is the
   right register for a Jira comment.
4. **Convert to sections**: turn the post-mortem's `##` headings into a
   `{"heading":..., "text":...}` list (see `jira_log_session.sh` below).
5. **Show the draft, get explicit go-ahead** ("post it" / "go ahead"), then
   post it as a comment on the card — never post without that confirmation.

```bash
~/.agents/skills/jira/scripts/jira_log_session.sh PROJ-123 <<'EOF'
{
  "sections": [
    {"heading": "Root Cause", "text": "..."},
    {"heading": "Fix", "text": "..."},
    {"heading": "Validation", "text": "..."}
  ]
}
EOF
```

Accepts either a bare issue key or a full card URL as the first argument.

## Tempo (time tracking app)

Tempo is a separate Atlassian Marketplace app with its **own token and API**
(`https://api.tempo.io/4`, Bearer auth) — not the same credential as Jira
itself. If the org has Tempo installed, its worklogs are the *same*
underlying Jira worklogs (Tempo layers billable time + custom attributes on
top), so for plain time-logging the native "Log work" call above is simpler
(Basic auth, no extra token, no id lookup) and shows up in Tempo too. Reach
for Tempo's own API only when you need Tempo-only data — billable seconds,
work attributes, cross-project Tempo reports.

- **Token:** a `TEMPO_TOKEN=...` line in `~/.jira/credentials` (same file as
  the Jira token — `jira_env.sh` exports it automatically if present).
  Generate one in Jira under Apps → Tempo → Settings → API Integration → New
  Token. No email needed; Tempo auth is just the bearer token.
- **Wrapper:** `~/.agents/skills/jira/scripts/tempo.sh` (same pattern as
  `jira.sh`, but Bearer instead of Basic auth).

| Task | Call |
|---|---|
| List worklogs | `tempo.sh -s "https://api.tempo.io/4/worklogs?limit=20&from=2026-08-01&to=2026-08-31"` |
| Get one worklog | `tempo.sh -s "https://api.tempo.io/4/worklogs/jira/<jiraWorklogId>"` |
| Create a worklog | `tempo.sh -X POST -H "Content-Type: application/json" "https://api.tempo.io/4/worklogs" --data '{"issueId":20042,"authorAccountId":"<accountId>","timeSpentSeconds":1200,"startDate":"2026-08-07","startTime":"09:00:00","description":"..."}'` |

Gotcha that causes a 400 almost every time: **`issueId` is the numeric Jira
issue id, not the issue key** (`PROJ-123`). Look it up first:
`jira.sh -s "$JIRA_BASE/rest/api/3/issue/PROJ-123?fields=id"`. `authorAccountId`
is the same Jira `accountId` from "Who am I" above — Tempo doesn't have its
own user identity.

## Token expiry & re-notification

- If an expiry date was recorded during setup, every `source jira_env.sh`
  checks it and warns when ≤7 days remain or once it's passed.
- Without a recorded expiry, `jira.sh` still catches a 401 reactively and
  tells the user to rerun `jira_setup.sh`.
- Regenerating: https://id.atlassian.com/manage-profile/security/api-tokens →
  revoke the old one only after the new one is saved and verified.

## Security notes

- Both tokens (Jira and, if set, `TEMPO_TOKEN`) live only in
  `~/.jira/credentials` (mode 600), never in a repo, never in argv, never
  printed. If the user is in a project directory with a `.gitignore`, no
  extra entry is needed — the credential is outside the repo entirely.
- Never send the token anywhere but the org's own `*.atlassian.net` (or
  configured base URL) domain.
