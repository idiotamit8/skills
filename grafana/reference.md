# Grafana HTTP API reference (Loki + Tempo, headless)

Request/response shapes for querying any self-hosted Grafana and its Loki/Tempo
datasources from a shell. Primary sources only: grafana.com docs and the
`grafana/grafana`, `grafana/loki`, `grafana/tempo` source trees. Every claim is
linked.

Examples use `$GRAFANA_URL` and `$GRAFANA_TOKEN`. Inside this skill,
`~/.claude/skills/grafana/gcurl /path` is equivalent and pulls the token from the
Keychain — but it occupies curl's stdin, so pass bodies inline (`-d '{...}'`) or
from a file (`-d @body.json`), never `-d @-`.

Concrete UIDs below (`loki-bcrm-prod`, `tempo-bcrm-prod`) are the chococrm
production stack. **Datasource UIDs are per-instance** — discover them with
`GET /api/datasources` before assuming.

---

## 1. Cheat sheet

| Goal | Call |
|---|---|
| Is the base URL a Grafana? | `GET /api/health` |
| Is the token valid + authorized? | `GET /api/datasources` |
| List datasource UIDs | `GET /api/datasources` |
| Logs, native API (preferred) | `GET /api/datasources/proxy/uid/<loki-uid>/loki/api/v1/query_range` |
| Logs, Grafana-normalized | `POST /api/ds/query` with a Loki query object |
| Trace by ID | `GET /api/datasources/proxy/uid/<tempo-uid>/api/v2/traces/<id>` |
| TraceQL search | `GET /api/datasources/proxy/uid/<tempo-uid>/api/search?q=...` (proxy only — see §7.3) |

```bash
export GRAFANA_URL=https://grafana.chococrm.io
export GRAFANA_TOKEN="$(security find-generic-password -a "$USER" -s grafana-chococrm-token -w)"
AUTH=(-H "Authorization: Bearer $GRAFANA_TOKEN")
```

---

## 2. Do this first — mint a least-privilege token

### 2.1 UI path (the human does this; an agent must never mint or type a token)

Sign in → **Administration → Users and access → Service accounts → Add service
account** → enter a display name → **Create**; then **Add service account token**,
optionally **Set expiration date**, and copy it (shown once).
([Service accounts](https://grafana.com/docs/grafana/latest/administration/service-accounts/))

Role: **Viewer** is enough to run datasource queries — see §3.4.

Creating a service account requires Admin, or the roles `fixed:roles:reader` and
`fixed:serviceaccounts:creator`.
([same page](https://grafana.com/docs/grafana/latest/administration/service-accounts/))

### 2.2 API path (needs an existing admin token)

```bash
# 1. create the service account (role Viewer)
curl -sS "${AUTH[@]}" -H 'Content-Type: application/json' \
  -X POST "$GRAFANA_URL/api/serviceaccounts" \
  -d '{"name":"cli-readonly","role":"Viewer","isDisabled":false}'
# -> {"id":1,"name":"cli-readonly","login":"sa-cli-readonly","orgId":1,"role":"Viewer",...}

# 2. mint a token on it (secondsToLive 0 = never expires)
curl -sS "${AUTH[@]}" -H 'Content-Type: application/json' \
  -X POST "$GRAFANA_URL/api/serviceaccounts/1/tokens" \
  -d '{"name":"cli","secondsToLive":604800}'
# -> {"id":7,"name":"cli","key":"glsa_..."}
```

Bodies, responses and required permissions (`serviceaccounts:create`;
`serviceaccounts:write` scoped `serviceaccounts:id:*`) are from the
[Service account HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/serviceaccount/).
Default `secondsToLive` is 0 = never expires (same page).

Two server settings can force an expiry and make `secondsToLive: 0` a 400:
`[auth] api_key_max_seconds_to_live` (default `-1`, unlimited) and
`[service_accounts] token_expiration_day_limit` (unset by default)
([`conf/defaults.ini`](https://github.com/grafana/grafana/blob/main/conf/defaults.ini),
enforced in [`pkg/services/serviceaccounts/api/token.go`](https://github.com/grafana/grafana/blob/main/pkg/services/serviceaccounts/api/token.go)).

### 2.3 Verify — the two calls to run before anything else

```bash
# unauthenticated liveness: is this really a Grafana, and what version?
curl -sS "$GRAFANA_URL/api/health"
# -> {"commit":"087143285","database":"ok","version":"5.1.3"}

# authenticated: does the token work AND have datasource access?
curl -sS "${AUTH[@]}" "$GRAFANA_URL/api/datasources" | head -c 400
```

`/api/health` is registered as global middleware, not behind the authenticated
`/api` group, so it answers without a token; it returns 503 if the database is
unreachable, and omits `version`/`commit` when `Anonymous.HideVersion` is set
([`apiHealthHandler`](https://github.com/grafana/grafana/blob/main/pkg/api/http_server.go);
[Other HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/other/)).
Because it needs no token, **it proves nothing about auth** — use
`/api/datasources` for that.

---

## 3. Auth reference

### 3.1 Header forms

```
Authorization: Bearer <token>
```

Grafana's API-key authn client also accepts HTTP Basic with the literal username
`api_key` and the token as the password
([`getTokenFromRequest`](https://github.com/grafana/grafana/blob/main/pkg/services/authn/clients/api_key.go)).

### 3.2 Token format

`satokengen.New("sa")` produces `gl` + `sa` + `_` + a 32-char random secret + `_`
+ a CRC32 checksum in hex — i.e. `glsa_<32>_<8hex>`. The checksum is verified
locally before any DB lookup, so a malformed token fails fast as "Invalid API key"
([`pkg/components/satokengen/tokengen.go`](https://github.com/grafana/grafana/blob/main/pkg/components/satokengen/tokengen.go);
`ServiceID = "sa"` in
[`pkg/services/serviceaccounts/api/token.go`](https://github.com/grafana/grafana/blob/main/pkg/services/serviceaccounts/api/token.go)).

### 3.3 Legacy API keys — what actually still works

- Service accounts "replace API keys as the primary way to authenticate
  applications that interact with Grafana"
  ([Service accounts](https://grafana.com/docs/grafana/latest/administration/service-accounts/)).
- **Grafana v10** auto-migrates every API key to a service account and hides the
  API keys screen: "When you upgrade to Grafana v10, Grafana will automatically
  migrate all API keys to service accounts and hide the API keys screen that was
  under the Admin section" — "Your existing API tokens will remain fully
  functional"
  ([Breaking changes v10.0](https://grafana.com/docs/grafana/latest/breaking-changes/breaking-changes-v10-0/)).
- In current source, the old base64 `eyJrIjoi…` key format is still *decoded*
  (`getFromTokenLegacy`), but `validateApiKey` rejects any key not backed by a
  service account: *"plain API keys are no longer supported so an error is
  returned if the api key doesn't belong to a service account"*
  ([`pkg/services/authn/clients/api_key.go`](https://github.com/grafana/grafana/blob/main/pkg/services/authn/clients/api_key.go)).

**Practical answer:** mint a service account token. A pre-v10 API key string only
still works if the v10 migration attached it to a service account; anything not
attached is rejected. Grafana Cloud additionally removed API-key creation and
auto-migrated the remainder
([What's new, 2025-02-10](https://grafana.com/whats-new/2025-02-10-api-keys-fully-deprecated-and-automatically-migrated-to-service-accounts/)).

### 3.4 Roles — how little is enough

Both query paths are gated by exactly one permission, `datasources:query`:

```go
apiRoute.Post("/ds/query", ..., authorize(ac.EvalPermission(datasources.ActionQuery)), ...)
datasourceRoute.Any("/proxy/uid/:uid/*", ..., authorize(ac.EvalPermission(datasources.ActionQuery)), ...)
```
([`pkg/api/api.go`](https://github.com/grafana/grafana/blob/main/pkg/api/api.go))

`GET /api/datasources` needs `datasources:read`
([Data source HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/data_source/)).

**Viewer is sufficient.** When a datasource is created, Grafana grants the
built-in Viewer and Editor roles a managed `Query` permission on it — which
expands to `datasources:read` + `datasources:query`
([`{BuiltinRole: "Viewer", Permission: "Query"}` in
`pkg/services/datasources/service/datasource.go`](https://github.com/grafana/grafana/blob/main/pkg/services/datasources/service/datasource.go);
`DatasourceQueryActions` in
[`ossaccesscontrol/datasource.go`](https://github.com/grafana/grafana/blob/main/pkg/services/accesscontrol/ossaccesscontrol/datasource.go),
whose comment says this "ensures that Viewers and Editors maintain query access
to a data source"). It is gated by `rbac.permissions_on_creation`.

On Enterprise/Cloud RBAC, the equivalent fixed role is `fixed:datasources:reader`
= `datasources:read` + `datasources:query`, described as "Read and query data
sources"
([RBAC role definitions](https://grafana.com/docs/grafana/latest/administration/roles-and-permissions/access-control/rbac-fixed-basic-role-definitions/)).
Per-datasource permissions there can still deny a Viewer a specific datasource —
that page is labelled *Available in Grafana Enterprise and Grafana Cloud*.

Do **not** use Editor/Admin for a read-only agent.

### 3.5 Org selection

A token belongs to exactly one org. `validateApiKey` returns
`api-key.organization-mismatch` — "API key does not belong to the requested
organization" — when the request's org differs
([`api_key.go`](https://github.com/grafana/grafana/blob/main/pkg/services/authn/clients/api_key.go)).

Grafana resolves the request org, in order: the `/apis/.../namespaces/<ns>` path
segment → the `orgId` (or legacy `targetOrgId`) query param → the
`X-Grafana-Org-Id` header; if none are present the token's own org is used
([`orgIDFromRequest`, `orgIDHeaderName = "X-Grafana-Org-Id"` in
`pkg/services/authn/authnimpl/service.go`](https://github.com/grafana/grafana/blob/main/pkg/services/authn/authnimpl/service.go)).

**So: omit `X-Grafana-Org-Id`.** Sending it with anything other than the token's
own org turns a working call into a 401. Only set it if you know the numeric org
id and it matches.

### 3.6 SSO / OAuth-protected Grafana

The API-key authn client is registered unconditionally, with no config gate:

```go
authnSvc.RegisterClient(clients.ProvideAPIKey(apikeyService, tracer))
```
([`pkg/services/authn/authnimpl/registration.go`](https://github.com/grafana/grafana/blob/main/pkg/services/authn/authnimpl/registration.go))

and `func (s *APIKey) IsEnabled(context.Context) bool { return true }`; its
`Test()` fires on any request whose `Authorization` header looks like a key
([`api_key.go`](https://github.com/grafana/grafana/blob/main/pkg/services/authn/clients/api_key.go)).
Session/OAuth clients are registered separately and conditionally.

**Conclusion: configuring OAuth/SAML/LDAP or `disable_login_form` on Grafana does
not disable token auth on `/api/*`.** The login wall you hit in a browser is the
frontend's session flow, which the token path never enters.

What *can* still block you is outside Grafana:

- an **external** reverse proxy / identity-aware proxy (oauth2-proxy, Cloudflare
  Access, an ingress auth annotation) that intercepts `/api/*` before Grafana. A
  401/403 whose body is HTML rather than Grafana's `{"message":...}` JSON is the
  tell. Fixing that needs a server-side bypass for the API path — ask whoever
  operates the stack.
- Grafana's own `[auth.proxy]`, which trusts a header identity
  ([Configure authentication](https://grafana.com/docs/grafana/latest/setup-grafana/configure-security/configure-authentication/)).
  Not verified from primary sources: whether a given `[auth.proxy]` setup
  short-circuits the API-key client. Check the instance's config if tokens fail
  while the UI works.

---

## 4. Discovering datasources

```bash
curl -sS "${AUTH[@]}" "$GRAFANA_URL/api/datasources" \
  | python3 -c 'import json,sys;[print(f"{d[\"uid\"]:24} {d[\"type\"]:12} {d[\"name\"]}") for d in json.load(sys.stdin)]'

curl -sS "${AUTH[@]}" "$GRAFANA_URL/api/datasources/uid/loki-bcrm-prod"
```

`GET /api/datasources` returns at most 5000 entries; each object carries `id`,
`uid`, `name`, `type`, `access`, `url`, `isDefault`, `jsonData`.
`GET /api/datasources/uid/:uid` returns one
([Data source HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/data_source/)).

The `type` field is what you put in `datasource.type` for `/api/ds/query`
(`"loki"`, `"tempo"`).

---

## 5. The two query paths

### 5.1 `POST /api/ds/query` — unified, Grafana-normalized

Body is `dtos.MetricRequest`:

```go
type MetricRequest struct {
    From    string             `json:"from"`    // epoch ms, or relative "now-1h"
    To      string             `json:"to"`
    Queries []*simplejson.Json `json:"queries"`
    Debug   bool               `json:"debug"`
}
```
([`pkg/api/dtos/models.go`](https://github.com/grafana/grafana/blob/main/pkg/api/dtos/models.go))

Per-query fields Grafana itself consumes, with the defaults it applies:

| Field | Default | Source |
|---|---|---|
| `refId` | `"A"` | `query.Get("refId").MustString("A")` |
| `datasource.uid` | required — resolves the datasource | `getDataSourceFromQuery` |
| `maxDataPoints` | `100` | `MustInt64(100)` |
| `intervalMs` | `1000` | `MustInt64(1000)` |
| `queryType` | `""` | `MustString("")` |

([`parseMetricRequest` in `pkg/services/query/query.go`](https://github.com/grafana/grafana/blob/main/pkg/services/query/query.go);
also documented on the [Data source HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/data_source/) page.)
Everything else in the query object is passed through verbatim to the datasource
backend as its own model.

A per-query `timeRange: {from, to}` overriding the global `from`/`to` is only
honoured when the request carries `X-Query-V2: true`; otherwise the global range
applies and `timeRange` is stripped
([`getTimeRange` / `queryToJson`, same file](https://github.com/grafana/grafana/blob/main/pkg/services/query/query.go)).

**Response envelope** — results keyed by `refId`, each holding Grafana data
frames:

```json
{ "results": { "A": { "frames": [ { "schema": { "refId": "A", "fields": [] },
                                    "data":   { "values": [] } } ] } } }
```
([Data source HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/data_source/))

`frames[].schema.fields[i]` describes column *i*; `frames[].data.values[i]` is
that column's array — the JSON is **column-oriented**, so row *r* is
`values[*][r]`.

**Status codes:** 200 only if every query succeeded. If any single query errored,
the whole response is **400** while still carrying per-`refId` results — so parse
the body on 400 rather than treating it as a request-format error
([`toJsonStreamingResponse` in `pkg/api/ds_query.go`](https://github.com/grafana/grafana/blob/main/pkg/api/ds_query.go)).
403 = "Access denied to data source", 404 = "Data source not found"
(`handleQueryMetricsError`, same file).

### 5.2 The datasource proxy — raw Loki/Tempo API

```
ANY /api/datasources/proxy/uid/:uid/*
```

"Proxies all calls to the actual data source identified by the `uid`"
([Data source HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/data_source/)).
Grafana attaches the datasource's own auth/headers (basic auth, `X-Scope-OrgID`
for multi-tenant Loki, TLS) and forwards the rest of the path unchanged. You send
only your Grafana token.

Registered unconditionally in current Grafana — no feature flag
([`pkg/api/api.go`](https://github.com/grafana/grafana/blob/main/pkg/api/api.go)).

**The older numeric-ID form `/api/datasources/proxy/:id/*` is gated.** It is only
registered when the experimental feature toggle `datasourceLegacyIdApi` is on,
whose registry entry is `Expression: "false"`, `RequiresRestart: true`
([`pkg/services/featuremgmt/registry.go`](https://github.com/grafana/grafana/blob/main/pkg/services/featuremgmt/registry.go);
route block in [`api.go`](https://github.com/grafana/grafana/blob/main/pkg/api/api.go)).
It is also marked `Deprecated: true` in the swagger comments
([`pkg/api/dataproxy.go`](https://github.com/grafana/grafana/blob/main/pkg/api/dataproxy.go)).
**Always use the UID form.**

### 5.3 Which to use

| | `/api/ds/query` | proxy |
|---|---|---|
| Response | Grafana data frames (column-oriented) | the datasource's own JSON |
| Loki logs | works | works, simpler to read |
| Tempo trace by ID | works (`queryType: "traceId"`) | works, returns OTLP JSON |
| Tempo TraceQL **search** | **not supported** (§6.3) | works |
| Loki label/series introspection | no | yes |

For a CLI agent the **proxy is usually the better tool**: the payloads are the
documented Loki/Tempo shapes, and there is no frame de-columnising step. Use
`/api/ds/query` when you want Grafana's normalization, mixed datasources, or
server-side expressions.

---

## 6. Loki

### 6.1 Native API through the proxy (preferred)

```bash
LOKI="$GRAFANA_URL/api/datasources/proxy/uid/loki-bcrm-prod"
END=$(date +%s)000000000                 # nanoseconds
START=$(( END - 3600000000000 ))         # 1h earlier

curl -sS -G "${AUTH[@]}" "$LOKI/loki/api/v1/query_range" \
  --data-urlencode 'query={service_name="bcrm-mk-one-api"} |= `Exception`' \
  --data-urlencode "start=$START" \
  --data-urlencode "end=$END" \
  --data-urlencode 'limit=200' \
  --data-urlencode 'direction=backward'
```

Parameters: `query` (required), `limit` (default 100, streams only), `start`
(default 1h ago), `end` (default now), `since`, `step` (matrix only), `interval`,
`direction` (`forward`|`backward`, default `backward`)
([Loki HTTP API](https://grafana.com/docs/loki/latest/reference/loki-http-api/)).

Timestamps accept nanosecond Unix epoch, floating-point Unix seconds, or
RFC3339 / RFC3339Nano (same page). **Nanoseconds** is what Grafana itself sends —
see §6.2.

Response:

```json
{"status":"success",
 "data":{"resultType":"streams",
         "result":[{"stream":{"service_name":"bcrm-mk-one-api"},
                    "values":[["1690000000000000000","log line"]]}],
         "stats":{}}}
```

`resultType` is `streams` for log queries and `matrix` for metric queries.
Stream values are `[nanosecond-epoch-as-string, line]`; matrix values are
`[second-epoch-as-number, "value"]` (same page).

Introspection:

```bash
curl -sS -G "${AUTH[@]}" "$LOKI/loki/api/v1/labels" --data-urlencode "start=$START"
curl -sS -G "${AUTH[@]}" "$LOKI/loki/api/v1/label/service_name/values"
curl -sS -G "${AUTH[@]}" "$LOKI/loki/api/v1/series" \
  --data-urlencode 'match[]={service_namespace="bcrm.mk-one"}'
```

`/labels` and `/label/{name}/values` default to the last **6 hours**; `/series`
requires at least one `match[]` selector (same page).

`X-Scope-OrgID` is only needed when talking to a multi-tenant Loki *directly*; via
the proxy Grafana supplies whatever the datasource is configured with (same page).

### 6.2 Loki through `/api/ds/query`

```bash
curl -sS "${AUTH[@]}" -H 'Content-Type: application/json' \
  -X POST "$GRAFANA_URL/api/ds/query" -d '{
  "from": "now-1h",
  "to":   "now",
  "queries": [{
    "refId": "A",
    "datasource": { "uid": "loki-bcrm-prod", "type": "loki" },
    "expr": "{service_name=\"bcrm-mk-one-api\"} |= `Exception`",
    "queryType": "range",
    "direction": "backward",
    "maxLines": 200
  }]
}'
```

Loki query-object fields, from the generated schema `LokiDataQuery`:
`expr` (required), `legendFormat`, `maxLines`, `step`, `refId`, `hide`,
`queryType`, plus deprecated `resolution`/`range`/`instant`
([`pkg/tsdb/loki/kinds/dataquery/types_dataquery_gen.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/loki/kinds/dataquery/types_dataquery_gen.go)).
`direction`, `supportingQueryType` and `scopes` are added on top by
`QueryJSONModel`
([`pkg/tsdb/loki/loki.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/loki/loki.go)).

Values: `queryType` ∈ `range` | `instant` (missing ⇒ `range`); `direction` ∈
`forward` | `backward` | `scan` (missing ⇒ `backward`; `scan` is treated as
`backward`) — anything else is an error
([`parse_query.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/loki/parse_query.go)).

What the backend actually sends to Loki — useful for reasoning about units:
`start`/`end` as `UnixNano()`, `step` as `"<n>ms"`, `limit` = `maxLines`,
`direction`; `queryType: range` → `/loki/api/v1/query_range`, `instant` →
`/loki/api/v1/query`
([`pkg/tsdb/loki/api.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/loki/api.go)).

`maxDataPoints` (default 100) feeds the `step` calculation, so leaving it at the
default coarsens metric queries. Set it explicitly (e.g. 1000) for range metrics;
it does not cap log lines — `maxLines` does.

### 6.3 Filtering by trace ID

With OTLP ingestion, Loki stores the OTel `LogRecord.TraceId` as **structured
metadata** named `trace_id`, hex-encoded (and `span_id`, `severity_text`,
`severity_number`, `flags` likewise)
([`pkg/loghttp/push/otlplabels/labels.go`](https://github.com/grafana/loki/blob/main/pkg/loghttp/push/otlplabels/labels.go)).
That matches the doc rule: "Everything under LogRecord except `LogRecord.Body`,
`LogRecord.TimeUnixNano` and sometimes `LogRecord.ObservedTimestamp`" becomes
structured metadata
([Loki OTel format considerations](https://github.com/grafana/loki/blob/main/docs/sources/shared/otel.md)).

Structured metadata is filtered with a plain label-filter expression — **no
parser needed** — and the Loki docs use `trace_id` as their own example:

```logql
{job="example"} | pod="myservice-abc1234-56789" | trace_id="0242ac120002"
```
([Structured metadata](https://github.com/grafana/loki/blob/main/docs/sources/get-started/labels/structured-metadata.md))

Three filtering strategies, in order of preference:

```logql
# 1. structured metadata (OTLP-ingested logs) — cheapest and exact
{service_name="bcrm-mk-one-api"} | trace_id="<TRACEID>"

# 2. trace id embedded in a JSON/logfmt line
{service_name="bcrm-mk-one-api"} | json | trace_id="<TRACEID>"
{service_name="bcrm-mk-one-api"} | logfmt | trace_id="<TRACEID>"

# 3. fallback — substring grep of the raw line, works regardless of shape
{service_name="bcrm-mk-one-api"} |= "<TRACEID>"
```

Line filters (`|=`, `!=`, `|~`, `!~`) match the raw line; parsers (`| json`,
`| logfmt`, `| pattern`, `| regexp`) extract fields that downstream label filters
can test
([LogQL log queries](https://grafana.com/docs/loki/latest/query/log_queries/)).

If unsure which applies, run strategy 3 once and inspect the returned
`stream` object — structured metadata is "extracted automatically for each
returned log line and added to the labels returned for the query"
([Structured metadata](https://github.com/grafana/loki/blob/main/docs/sources/get-started/labels/structured-metadata.md)),
so the key name shows up in the response.

Note the OTLP dot→underscore rule: `service.name` becomes the Loki label
`service_name`, `service.namespace` → `service_namespace`. `service.name` and
`service.namespace` are in the default 17 resource attributes promoted to index
labels ([Loki OTel doc](https://github.com/grafana/loki/blob/main/docs/sources/shared/otel.md)).

---

## 7. Tempo

### 7.1 Trace by ID through the proxy

```bash
TEMPO="$GRAFANA_URL/api/datasources/proxy/uid/tempo-bcrm-prod"
TRACE_ID=4bf92f3577b34da6a3ce929d0e0e4736

curl -sS "${AUTH[@]}" -H 'Accept: application/json' \
  "$TEMPO/api/v2/traces/$TRACE_ID"

# narrow to a window (unix SECONDS) so Tempo skips unrelated blocks
curl -sS "${AUTH[@]}" \
  "$TEMPO/api/v2/traces/$TRACE_ID?start=$(( $(date +%s) - 3600 ))&end=$(date +%s)"
```

`GET /api/traces/<traceid>` (v1) and `GET /api/v2/traces/<traceid>` both take
optional `start`/`end` in **unix epoch seconds**; without them Tempo searches all
backend blocks. Default response is OpenTelemetry JSON;
`Accept: application/protobuf` gives OTLP proto
([Tempo HTTP API](https://grafana.com/docs/tempo/latest/api_docs/)).
There is also `Accept: application/vnd.grafana.llm`, which the Tempo docs
explicitly say is "subject to change" and not for programmatic use — don't build
on it.

Prefer v2 and fall back to v1 on 404 — exactly what Grafana's own Tempo backend
does: it starts at `TraceRequestApiVersionV2` and retries v1 if the response is
`http.StatusNotFound`
([`pkg/tsdb/tempo/trace.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/tempo/trace.go)).

**404 semantics:** Tempo's trace-by-ID combiner treats 404 as a valid, non-error
outcome and returns *404 with no body* when the trace is not found —
"404 is a valid response code. if all downstream jobs return 404 then it will
return 404 with no body"
([`modules/frontend/combiner/trace_by_id.go`](https://github.com/grafana/tempo/blob/main/modules/frontend/combiner/trace_by_id.go)).
Distinguish it from Grafana's own 404 by the body: a bad datasource UID yields
`{"message":"Unable to find datasource"}` (§9).

### 7.2 Trace by ID through `/api/ds/query`

```bash
curl -sS "${AUTH[@]}" -H 'Content-Type: application/json' \
  -X POST "$GRAFANA_URL/api/ds/query" -d "{
  \"from\": \"now-6h\", \"to\": \"now\",
  \"queries\": [{
    \"refId\": \"A\",
    \"datasource\": { \"uid\": \"tempo-bcrm-prod\", \"type\": \"tempo\" },
    \"queryType\": \"traceId\",
    \"query\": \"$TRACE_ID\"
  }]
}"
```

`queryType: "traceId"` with the trace ID in `query`; the backend errors with
"trace id is required" if `query` is empty
([`trace.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/tempo/trace.go)).
The Tempo query model's fields (`query`, `queryType`, `limit`, `spss`,
`minDuration`, `maxDuration`, `filters`, `step`, …) and the `TempoQueryType`
values (`traceql`, `traceqlSearch`, `serviceMap`, `upload`, `nativeSearch`,
`traceId`, `clear`) are in
[`pkg/tsdb/tempo/kinds/dataquery/types_dataquery_gen.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/tempo/kinds/dataquery/types_dataquery_gen.go).
Note the Grafana time range is converted to seconds (`TimeRange.From.Unix()`) for
the Tempo call ([`trace.go`](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/tempo/trace.go)).

The result is a Grafana trace **data frame**, not OTLP JSON. If you want the raw
spans, use the proxy.

### 7.3 TraceQL search — proxy only

```bash
curl -sS -G "${AUTH[@]}" "$TEMPO/api/search" \
  --data-urlencode 'q={ resource.service.name = "bcrm-mk-one-api" && status = error }' \
  --data-urlencode "start=$(( $(date +%s) - 3600 ))" \
  --data-urlencode "end=$(date +%s)" \
  --data-urlencode 'limit=20'
```

Parameters: `q` (TraceQL, URL-encoded), or `tags` (logfmt) with optional
`minDuration`/`maxDuration` in Go duration syntax; `start`/`end` in **unix epoch
seconds**; `limit` (default 20); `spss`, spans per span-set (default 3)
([Tempo HTTP API](https://grafana.com/docs/tempo/latest/api_docs/)).

Response:

```json
{"traces":[{"traceID":"2f3e0cee77ae5dc9c17ade3689eb2e54",
            "rootServiceName":"shop-backend",
            "rootTraceName":"update-billing",
            "startTimeUnixNano":"1684778327699392724",
            "durationMs":557,
            "spanSets":[{"spans":[{"spanID":"563d623c76514f8e",
                                   "startTimeUnixNano":"1684778327735077898",
                                   "durationNanos":"446979497",
                                   "attributes":[{"key":"status",
                                                  "value":{"stringValue":"error"}}]}],
                         "matched":1}]}],
 "metrics":{"totalBlocks":13}}
```
([Tempo HTTP API](https://grafana.com/docs/tempo/latest/api_docs/))

> **Do not try TraceQL search via `/api/ds/query`.** Grafana's Tempo backend
> routes `queryType: "traceql"` to `runTraceQlQuery`, which only handles *metrics*
> queries (detected by a `| rate(`/`count_over_time(`/… regex) and otherwise calls
> `runTraceQlQuerySearch`, whose entire body is
> `return nil, fmt.Errorf("backend TraceQL search queries are not supported")`
> ([`pkg/tsdb/tempo/traceql_query.go` @ v12.0.0](https://github.com/grafana/grafana/blob/v12.0.0/pkg/tsdb/tempo/traceql_query.go)).
> The Grafana UI does search over a streaming gRPC path the HTTP API does not
> expose. Use the proxy.

Tag discovery: `GET /api/v2/search/tags` with optional `scope`
(`resource|span|intrinsic|event|link|instrumentation`), `q`, `start`, `end`,
`limit` ([Tempo HTTP API](https://grafana.com/docs/tempo/latest/api_docs/)).

Health: `GET /api/echo` returns 200 `echo` when the query frontend is up;
`GET /ready` when ready for traffic (same page). Both work through the proxy and
are a good way to prove the Tempo datasource is reachable.

### 7.4 Reading a span

Trace-by-ID responses are OpenTelemetry JSON, so the nesting is
`resourceSpans[] → scopeSpans[] → spans[]` (v1 calls the outer array `batches`),
with `resource.attributes[]` on the outer level and `attributes[]`,
`startTimeUnixNano`, `endTimeUnixNano`, `status` on each span. Duration is
`endTimeUnixNano - startTimeUnixNano` — OTLP carries no duration field.

> Not verified against a primary source: the exact top-level key Tempo emits
> (`batches` vs `resourceSpans`) for each of v1/v2. The Tempo docs say "mostly
> compatible OpenTelemetry JSON" without printing the envelope
> ([Tempo HTTP API](https://grafana.com/docs/tempo/latest/api_docs/)). Handle both:
> `.batches // .resourceSpans`.

**Errors on a span.** In TraceQL the intrinsic is `span:status` with values
`error`, `ok` or `unset`, so `{ status = error }` selects failing spans
([Construct TraceQL queries](https://grafana.com/docs/tempo/latest/traceql/construct-traceql-queries/)).
Other useful intrinsics from that page: `span:name`, `span:duration`,
`span:kind`, `span:id`, `span:parentID`, `trace:duration`, `trace:rootName`,
`trace:rootService`, `event:name`. Resource attributes are addressed as
`resource.service.name`, e.g. `{ resource.service.name = "frontend" }`.
In the `/api/search` response, a matched span's status surfaces as an attribute
entry `{"key":"status","value":{"stringValue":"error"}}` (see §7.3 sample).

---

## 8. Worked example — trace ID → trace + correlated logs

```bash
#!/usr/bin/env bash
set -euo pipefail
: "${GRAFANA_URL:?}" "${GRAFANA_TOKEN:?}"
TRACE_ID="${1:?usage: trace <trace-id>}"
LOKI_UID=loki-bcrm-prod
TEMPO_UID=tempo-bcrm-prod
SERVICE=bcrm-mk-one-api

AUTH=(-H "Authorization: Bearer $GRAFANA_TOKEN")
NOW_S=$(date +%s)
FROM_S=$(( NOW_S - 6*3600 ))                  # Tempo: seconds
FROM_NS=$(( FROM_S * 1000000000 ))            # Loki:  nanoseconds
TO_NS=$(( NOW_S * 1000000000 ))

echo "── trace $TRACE_ID ──"
curl -sS "${AUTH[@]}" -H 'Accept: application/json' \
  "$GRAFANA_URL/api/datasources/proxy/uid/$TEMPO_UID/api/v2/traces/$TRACE_ID?start=$FROM_S&end=$NOW_S" \
  -o /tmp/trace.json -w '%{http_code}\n'
# 404 + empty body -> trace not in Tempo (retention, or outside the window)
# 404 + {"message":"Unable to find datasource"} -> wrong UID

python3 - /tmp/trace.json <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for rs in d.get("batches") or d.get("resourceSpans") or []:
    res = {a["key"]: list(a["value"].values())[0] for a in rs.get("resource", {}).get("attributes", [])}
    for ss in rs.get("scopeSpans") or rs.get("instrumentationLibrarySpans") or []:
        for s in ss.get("spans", []):
            dur_ms = (int(s["endTimeUnixNano"]) - int(s["startTimeUnixNano"])) / 1e6
            status = (s.get("status") or {}).get("code", "STATUS_CODE_UNSET")
            flag = "ERR" if "ERROR" in str(status) else "   "
            print(f'{flag} {dur_ms:9.2f}ms  {res.get("service.name","?")}  {s["name"]}  span={s["spanId"]}')
PY

echo "── logs for $TRACE_ID ──"
# structured-metadata filter first (OTLP ingestion puts TraceId in `trace_id`);
# if it returns nothing, fall back to a raw line grep.
for EXPR in "{service_name=\"$SERVICE\"} | trace_id=\"$TRACE_ID\"" \
            "{service_name=\"$SERVICE\"} |= \"$TRACE_ID\""; do
  OUT=$(curl -sS -G "${AUTH[@]}" \
    "$GRAFANA_URL/api/datasources/proxy/uid/$LOKI_UID/loki/api/v1/query_range" \
    --data-urlencode "query=$EXPR" \
    --data-urlencode "start=$FROM_NS" --data-urlencode "end=$TO_NS" \
    --data-urlencode 'limit=500' --data-urlencode 'direction=forward')
  COUNT=$(printf '%s' "$OUT" | python3 -c 'import json,sys;print(sum(len(s["values"]) for s in json.load(sys.stdin)["data"]["result"]))')
  [ "$COUNT" -gt 0 ] && { printf '%s' "$OUT" | python3 -c '
import json,sys,datetime
for st in json.load(sys.stdin)["data"]["result"]:
    for ts, line in st["values"]:
        t = datetime.datetime.fromtimestamp(int(ts)/1e9).isoformat(timespec="milliseconds")
        print(t, line)
' | sort; break; }
done
```

Notes on the correlation:

- The two systems use **different time units in the same script** — Tempo seconds,
  Loki nanoseconds. That is the single most common cause of a silently empty
  result. See §9.
- Widen the Loki window a little around the trace: log timestamps come from
  `LogRecord.TimeUnixNano` while the span window comes from the span clock
  ([Loki OTel doc](https://github.com/grafana/loki/blob/main/docs/sources/shared/otel.md)).
- Reverse direction (logs → trace): pull `trace_id` out of the returned
  `stream` object of a matching log line, then feed it to the Tempo call.

---

## 9. Gotchas

### 9.1 Time units per endpoint

| Endpoint | `from`/`start` unit | Source |
|---|---|---|
| `POST /api/ds/query` (`from`/`to`) | epoch **milliseconds**, or relative `now-5m` | [Data source HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/data_source/) |
| Loki `/loki/api/v1/query_range` | **nanoseconds** (also float seconds, RFC3339) | [Loki HTTP API](https://grafana.com/docs/loki/latest/reference/loki-http-api/) |
| Loki `/labels`, `/label/*/values`, `/series` | **nanoseconds** | same |
| Loki stream values in the response | ns epoch, **as a string** | same |
| Loki matrix values in the response | **seconds**, as a number | same |
| Tempo `/api/traces/:id`, `/api/v2/traces/:id` | **seconds** | [Tempo HTTP API](https://grafana.com/docs/tempo/latest/api_docs/) |
| Tempo `/api/search`, `/api/v2/search/tags` | **seconds** | same |
| Tempo response timestamps | `startTimeUnixNano` — **nanoseconds, as a string** | same |

### 9.2 Limits that produce an empty result rather than an error

Loki (`limits_config`, defaults from
[`docs/sources/shared/configuration.md`](https://github.com/grafana/loki/blob/main/docs/sources/shared/configuration.md)):

| Setting | Default | Effect |
|---|---|---|
| `max_entries_limit_per_query` | `5000` | caps returned lines |
| `max_query_length` | `30d1h` | longer ranges are rejected |
| `max_query_lookback` | `0s` (off) | when set, older data is silently out of range |
| `max_query_series` | `500` | metric queries error out past this |
| `query_timeout` | `1m` | |
| `retention_period` | `0s` (off) | when set, older data is deleted |
| `max_structured_metadata_size` / `..._entries_count` | 64KB / 128 | oversized attributes (e.g. `exception.stacktrace`) are **rejected at ingest** with HTTP 400 — the log line never arrives ([Loki OTel doc](https://github.com/grafana/loki/blob/main/docs/sources/shared/otel.md)) |

Also: `/loki/api/v1/query_range` defaults `limit` to 100 and the range to the last
hour; `/labels` defaults to the last 6 hours
([Loki HTTP API](https://grafana.com/docs/loki/latest/reference/loki-http-api/)).

Tempo (`query_frontend.search`, defaults from
[Tempo configuration](https://grafana.com/docs/tempo/latest/configuration/)):

| Setting | Default | Effect |
|---|---|---|
| `max_duration` | `168h` (7d) | "The maximum allowed time range for a search. 0 disables this limit." |
| `default_result_limit` | `20` | used when `limit` is absent |
| `max_result_limit` | `262144` | ceiling on `limit` |
| `compaction.block_retention` | `336h` (14d) | traces older than this are gone |

Grafana: `[dataproxy] timeout` defaults to 30 seconds — a slow Loki/Tempo query
through the proxy dies there, not at the datasource
([Configure Grafana](https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/)).

Grafana OSS has **no documented global rate limit on `/api/*`**; the only
request-rate settings in the configuration reference are
`log_endpoint_requests_per_second_limit` / `log_endpoint_burst_limit` for the
frontend log-ingestion endpoint (same page). Any limit you actually hit is likely
from a fronting proxy, not Grafana.

### 9.3 Failure responses

| Status | Body | Meaning |
|---|---|---|
| 401 | `{"message":"Invalid API key"}` | malformed token, or CRC check failed ([`api_key.go`](https://github.com/grafana/grafana/blob/main/pkg/services/authn/clients/api_key.go)) |
| 401 | `{"message":"Expired API key"}` / `"Revoked API key"` | expired / revoked (same file) |
| 401 | `{"message":"API key does not belong to the requested organization"}` | you sent a mismatched `X-Grafana-Org-Id` or `orgId` (same file) |
| 401 | HTML, or a redirect to an IdP | an **external** proxy intercepted the call — not Grafana (§3.6) |
| 403 | `{"message":"Access denied to datasource"}` (proxy) / `"Access denied to data source"` (`/ds/query`) | authenticated but missing `datasources:query` ([`datasourceproxy.go`](https://github.com/grafana/grafana/blob/main/pkg/services/datasourceproxy/datasourceproxy.go), [`ds_query.go`](https://github.com/grafana/grafana/blob/main/pkg/api/ds_query.go)) |
| 400 | `{"message":"UID is invalid"}` | the UID failed Grafana's short-UID format check ([`datasourceproxy.go`](https://github.com/grafana/grafana/blob/main/pkg/services/datasourceproxy/datasourceproxy.go)) |
| 404 | `{"message":"Unable to find datasource"}` (proxy) / `"Data source not found"` (`/ds/query`) | **wrong UID** (same files) |
| 404 | *empty body* | reached Tempo; the **trace does not exist** in the searched blocks ([`trace_by_id.go`](https://github.com/grafana/tempo/blob/main/modules/frontend/combiner/trace_by_id.go)) |
| 400 | `{"results":{...}}` with per-refId errors | `/api/ds/query` — at least one query failed; **parse the body** ([`ds_query.go`](https://github.com/grafana/grafana/blob/main/pkg/api/ds_query.go)) |
| 200 | `{"status":"success","data":{"result":[]}}` | Loki reached, nothing matched — check units, range, retention |

Rule of thumb: **404 with a JSON `message` is Grafana; 404 with an empty body is
the datasource.**

---

## 10. Version- and config-dependent behaviour

Check these against the instance (`GET /api/health` gives the version) before
trusting a claim:

| Behaviour | Depends on |
|---|---|
| `/api/datasources/proxy/uid/:uid/*` | Always registered in current Grafana, no flag ([`api.go`](https://github.com/grafana/grafana/blob/main/pkg/api/api.go)) |
| `/api/datasources/proxy/:id/*` (numeric) | Feature toggle `datasourceLegacyIdApi`, experimental, `Expression: "false"`, `RequiresRestart: true` ([`registry.go`](https://github.com/grafana/grafana/blob/main/pkg/services/featuremgmt/registry.go)) |
| `/api/ds/query` implementation | Toggle `queryServiceRewrite` rewrites it to `/apis/datasource.grafana.app/v0alpha1/.../query`; toggle `queryService` registers that route ([`ds_query.go`](https://github.com/grafana/grafana/blob/main/pkg/api/ds_query.go), [`registry.go`](https://github.com/grafana/grafana/blob/main/pkg/services/featuremgmt/registry.go)). Request shape is unchanged, but error bodies may differ |
| Per-query `timeRange` in `/api/ds/query` | Only with `X-Query-V2: true` ([`query.go`](https://github.com/grafana/grafana/blob/main/pkg/services/query/query.go)) |
| Viewer can query datasources | `rbac.permissions_on_creation` including `datasource` at the time the datasource was created ([`datasource.go`](https://github.com/grafana/grafana/blob/main/pkg/services/datasources/service/datasource.go)); Enterprise per-datasource permissions can override |
| Token expiry is mandatory | `[auth] api_key_max_seconds_to_live`, `[service_accounts] token_expiration_day_limit` ([`defaults.ini`](https://github.com/grafana/grafana/blob/main/conf/defaults.ini)) |
| `/api/health` reveals version | `Anonymous.HideVersion` ([`http_server.go`](https://github.com/grafana/grafana/blob/main/pkg/api/http_server.go)) |
| `/api/*` long-term | "Starting in Grafana 13, `/api` endpoints are being deprecated in favor of the `/apis` route… Legacy APIs are not being disabled and remain fully accessible and operative, but `/api` routes will no longer be updated." ([`docs/sources/shared/developers/deprecated-apis.md`](https://github.com/grafana/grafana/blob/main/docs/sources/shared/developers/deprecated-apis.md)) |
| Loki label names | The OTLP→Loki mapping (`default_resource_attributes_as_index_labels`) is per-tenant configurable ([Loki OTel doc](https://github.com/grafana/loki/blob/main/docs/sources/shared/otel.md)) — always confirm with `/loki/api/v1/labels` |

Tempo and Loki datasource backends were extracted from the `grafana/grafana`
tree after v12; source links for them are pinned to the **v12.0.0** tag. Behaviour
may have changed in later releases — re-check against the plugin repo if a field
does not behave as documented here.

---

## 11. Not verified against a primary source

- The exact top-level JSON key of Tempo's trace-by-ID response (`batches` vs
  `resourceSpans`) for v1 and v2 — handle both (§7.4).
- Whether Grafana's `[auth.proxy]` can pre-empt the API-key authn client (§3.6).
- Whether `/api/ds/query` under the `queryServiceRewrite` toggle returns
  byte-identical error bodies to the legacy handler.
- Precise release numbers for the Grafana Cloud API-key sunset milestones; the
  What's-new page states the migration happened but does not version it
  ([What's new](https://grafana.com/whats-new/2025-02-10-api-keys-fully-deprecated-and-automatically-migrated-to-service-accounts/)).
- Nothing here was tested against a live Grafana instance — this is documentation
  and source research only.
