#!/usr/bin/env bash
# Post a work-session log (typically drafted via the post-mortem skill) as a
# Jira comment. Accepts a bare issue key or a full card URL.
#
# Stdin: {"sections": [{"heading": "Root Cause", "text": "..."},
#                       {"heading": "Fix", "text": "..."}, ...]}
#
# Usage: jira_log_session.sh <PROJ-123 | https://.../browse/PROJ-123> <<'EOF'
#   {"sections": [...]}
#   EOF
set -uo pipefail
DIR="$(cd "${BASH_SOURCE%/*}" && pwd)"
# shellcheck disable=SC1091
source "$DIR/jira_env.sh" >/dev/null || exit 1

ref="${1:?usage: jira_log_session.sh <issue-key-or-url>}"
key="$(printf '%s' "$ref" | grep -oE '[A-Z][A-Z0-9]+-[0-9]+' | tail -1)"
if [ -z "$key" ]; then
  echo "jira_log_session: couldn't find an issue key (e.g. PROJ-123) in '$ref'." >&2
  exit 1
fi

payload_file="$(mktemp)"
cat > "$payload_file"

body_json="$(python3 -c '
import json, sys
sys.path.insert(0, sys.argv[2])
from adf_build import build as build_adf

payload = json.load(open(sys.argv[1]))
doc = build_adf(payload.get("sections", []))
print(json.dumps({"body": doc}))
' "$payload_file" "$DIR")"
rc=$?
rm -f "$payload_file"

if [ $rc -ne 0 ] || [ -z "$body_json" ]; then
  echo "jira_log_session: failed to build comment payload (bad/missing JSON on stdin)." >&2
  exit 1
fi

tmp_body="$(mktemp)"
printf '%s' "$body_json" > "$tmp_body"
resp="$("$DIR/jira.sh" -X POST -H "Content-Type: application/json" \
  "$JIRA_BASE/rest/api/3/issue/$key/comment" --data "@$tmp_body")"
rm -f "$tmp_body"

echo "$resp"
echo "jira_log_session: posted to $JIRA_BASE/browse/$key" >&2
