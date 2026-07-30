#!/usr/bin/env bash
# Paginate a JQL search via /rest/api/3/search/jql (the classic /search is
# removed — HTTP 410) and write deduped, newline-delimited issue JSON to a file.
# Large result sets are written to disk, never dumped into a chat context.
#
# Usage: jira_search.sh '<jql>' <fields-csv> <out-file> [max-results-per-page]
#   jira_search.sh 'project = PROJ AND status = Done' 'summary,status' /tmp/issues.jsonl
set -uo pipefail
DIR="$(cd "${BASH_SOURCE%/*}" && pwd)"
# shellcheck disable=SC1091
source "$DIR/jira_env.sh" >/dev/null || exit 1

jql="${1:?usage: jira_search.sh '<jql>' <fields-csv> <out-file> [page-size]}"
fields="${2:-summary}"
out="${3:?output file required}"
page_size="${4:-100}"

: > "$out.raw"
token=""
total=0

while :; do
  body="{\"jql\":$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$jql"),\"maxResults\":$page_size,\"fields\":[$(printf '%s' "$fields" | sed 's/,/","/g;s/^/"/;s/$/"/')]"
  if [ -n "$token" ]; then
    body="${body},\"nextPageToken\":\"$token\""
  fi
  body="${body}}"

  resp="$(curl -s -u "$JIRA_EMAIL:$JIRA_TOKEN" -H "Content-Type: application/json" -H "Accept: application/json" \
    -X POST "$JIRA_BASE/rest/api/3/search/jql" --data "$body")"

  page_count="$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(len(d.get("issues",[])))' 2>/dev/null || echo 0)"
  [ "$page_count" = "0" ] && break

  printf '%s' "$resp" | python3 -c '
import json,sys
d = json.load(sys.stdin)
for issue in d.get("issues", []):
    print(json.dumps({"key": issue["key"], "fields": issue.get("fields", {})}))
' >> "$out.raw"

  new_token="$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("nextPageToken") or "")' 2>/dev/null)"
  has_more="$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); print("1" if d.get("isLast") is False else "0")' 2>/dev/null)"

  total=$((total + page_count))
  echo "jira_search: fetched $page_count (total $total)..." >&2

  [ "$has_more" = "1" ] && [ -n "$new_token" ] || break
  token="$new_token"
done

python3 -c "
import json
seen = set()
with open('$out.raw') as f, open('$out', 'w') as o:
    for line in f:
        rec = json.loads(line)
        if rec['key'] in seen:
            continue
        seen.add(rec['key'])
        o.write(json.dumps(rec) + '\n')
"
rm -f "$out.raw"
echo "jira_search: wrote $(wc -l < "$out" | tr -d ' ') deduped issues to $out" >&2
