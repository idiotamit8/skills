---
name: grafana
description: Query a self-hosted Grafana instance and its Loki (logs) and Tempo (traces) datasources from the CLI via the HTTP API, without a browser. Use when investigating a production incident, chasing a trace ID, reading application logs, or when a Grafana Explore/dashboard URL is pasted and its contents are needed. Also use when asked to connect to, authenticate against, or set up access to Grafana.
---

# Grafana over HTTP

Read Grafana headlessly. The web UI is not usable from a sandboxed browser (asset
bundles get blocked, and SSO redirects to a login wall) — the API with a service
account token is the working path.

## Connect

Credentials live in the macOS Keychain, never in a repo or a plaintext dotfile.

**One-time setup — the user runs this, not the agent:**

1. Grafana -> Administration -> Users and access -> Service accounts -> **Add service account**
2. Role **Viewer**, then **Add service account token**, copy it (shown once)
3. Store it:

   ```bash
   security add-generic-password -U -a "$USER" -s grafana-chococrm-token -w
   ```

   Paste the token at the prompt. `-w` with no value prompts instead of taking it
   as an argument, so the token stays out of shell history and `ps`.

**Never mint, paste, or type the token on the user's behalf.** Entering credentials
is theirs to do. If no token is stored, stop and ask — do not work around it.

## Use

`gcurl` (in this skill's directory) wraps curl with auth. It reads the token from
the Keychain and passes it via a curl config on stdin, so it never lands in `ps`.
Any argument starting with `/` is resolved against `$GRAFANA_URL`.

```bash
~/.claude/skills/grafana/gcurl /api/health
```

Overrides, when pointing at a different instance:

| Variable | Default |
|---|---|
| `GRAFANA_URL` | `https://grafana.chococrm.io` |
| `GRAFANA_KEYCHAIN_SERVICE` | `grafana-chococrm-token` |
| `GRAFANA_TOKEN` | falls back to the Keychain |

Because the token occupies curl's stdin, `-d @-` will not work. Pass request
bodies inline (`-d '{...}'`) or from a file (`-d @body.json`).

Sanity-check auth before anything else. `/api/health` needs no token, so it proves
only that the host is a Grafana — use `/api/datasources`, which exercises the token
*and* the permission it needs, and hands back the UIDs in the same call:

```bash
~/.claude/skills/grafana/gcurl /api/datasources
```

`401` means the token is wrong or expired. `403` means it authenticated but lacks
`datasources:query` — fix with a datasource-scoped read permission rather than
promoting the account to Editor.

Grafana's own SSO does **not** block token auth; the API-key client is registered
unconditionally. So a `401` whose body is HTML rather than Grafana's JSON
`{"message":...}` means an *external* identity-aware proxy is intercepting
`/api/*` — that needs a server-side allowlist and is a question for whoever
operates the stack.

## Query

Datasource UIDs are per-instance. Discover them with `GET /api/datasources`
rather than assuming. For the chococrm production stack they are
`loki-bcrm-prod` (logs) and `tempo-bcrm-prod` (traces).

Time units differ three ways in a single investigation — `/api/ds/query` takes
epoch **milliseconds**, Loki's native API **nanoseconds**, Tempo's **seconds**.

See **`reference.md`** in this directory for the request and response shapes:
`/api/ds/query`, the datasource proxy routes, LogQL range queries, TraceQL search
and trace-by-ID lookup, per-endpoint time units, and what each failure code means.
It opens with a cheat-sheet table; §8 is a worked trace-ID-to-correlated-logs
example. §11 lists what could not be verified against a primary source.

## Reading a pasted Explore URL

Grafana Explore URLs carry the whole query in the `panes` query parameter as
URL-encoded JSON: datasource UID, the expression, the time range as epoch
milliseconds, and often a focused `spanId`. Decode it and reissue the query
through the API instead of trying to load the page.

## Watch out

- **Absent logs are not proof of absence.** Batched exporters (Serilog's OTLP
  sink, OpenTelemetry's `BatchExportProcessor`) lose their pending buffer when a
  process is killed. A crash can erase the very exception that caused it. Treat a
  gap as evidence of a hard process death, and read the last lines *before* it.
- Time ranges differ per endpoint — Grafana's `/api/ds/query` and the native
  Loki/Tempo APIs do not agree on units. Check `reference.md`.
- An out-of-retention or out-of-range query returns empty, not an error.
- **TraceQL search does not work through `/api/ds/query`** — the backend returns
  `backend TraceQL search queries are not supported`. Search must go through the
  datasource proxy to Tempo's native `/api/search`. Trace-by-ID works on both.
- Use only the **UID** proxy route (`/api/datasources/proxy/uid/:uid/*`). The
  numeric-ID form now sits behind an experimental, default-off feature toggle.
- A `404` with body `{"message":"Unable to find datasource"}` is a wrong UID; a
  `404` with an **empty body** means Tempo genuinely has no such trace.
- Keep the token Viewer-scoped. This skill is for reading; it should never be
  used to mutate dashboards, datasources, or alert rules.
