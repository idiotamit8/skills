#!/usr/bin/env bash
# Create a Jira card from a structured JSON payload on stdin. Builds the
# Atlassian Document Format (ADF) description from plain-text sections so
# callers never hand-roll ADF JSON.
#
# Stdin contract (all text fields are plain strings, not ADF):
# {
#   "project": "BTIP",
#   "issuetype": "Bug",
#   "summary": "Short, action-oriented title",
#   "sections": {
#     "issue": "What's wrong / what's needed, in plain language.",
#     "impact": "Who/what is affected and how badly.",
#     "reproduce": ["Step 1", "Step 2", "Step 3"],   // omit for non-bugs
#     "improvement": "Proposed fix or approach.",
#     "expected_result": "What done looks like / acceptance criteria."
#   },
#   "start_date": "2026-07-31",
#   "start_date_field": "customfield_10427",         // omit to skip
#   "due_date": "2026-08-07",                          // omit to skip
#   "delivery_date_field": "customfield_10554",       // present but no value
#                                                       // below -> left blank
#   "priority": "High"                                 // omit to skip
# }
#
# Usage: jira_create_card.sh <<'EOF' ... EOF
set -uo pipefail
DIR="$(cd "${BASH_SOURCE%/*}" && pwd)"
# shellcheck disable=SC1091
source "$DIR/jira_env.sh" >/dev/null || exit 1

payload_file="$(mktemp)"
cat > "$payload_file"

fields_json="$(python3 -c '
import json, sys

payload = json.load(open(sys.argv[1]))

def para(text):
    return {"type": "paragraph", "content": [{"type": "text", "text": text}]}

def heading(text):
    return {"type": "heading", "attrs": {"level": 3}, "content": [{"type": "text", "text": text}]}

def bullet_list(items):
    return {
        "type": "orderedList",
        "attrs": {"order": 1},
        "content": [
            {"type": "listItem", "content": [para(item)]} for item in items
        ],
    }

LABELS = [
    ("issue", "Issue"),
    ("impact", "Impact"),
    ("reproduce", "Steps to Reproduce"),
    ("improvement", "Proposed Improvement"),
    ("expected_result", "Expected Result"),
]

sections = payload.get("sections", {})
content = []
for key, label in LABELS:
    val = sections.get(key)
    if not val:
        continue
    content.append(heading(label))
    if key == "reproduce":
        content.append(bullet_list(val))
    else:
        content.append(para(val))

if not content:
    content = [para("(no description provided)")]

fields = {
    "project": {"key": payload["project"]},
    "issuetype": {"name": payload.get("issuetype", "Task")},
    "summary": payload["summary"],
    "description": {"type": "doc", "version": 1, "content": content},
}

start_field = payload.get("start_date_field")
if start_field and payload.get("start_date"):
    fields[start_field] = payload["start_date"]

if payload.get("due_date"):
    fields["duedate"] = payload["due_date"]

# delivery_date_field is intentionally NOT set here unless the caller also
# supplies "delivery_date" — the chococrm convention is to leave it blank
# at creation time for the user to fill in later.
delivery_field = payload.get("delivery_date_field")
if delivery_field and payload.get("delivery_date"):
    fields[delivery_field] = payload["delivery_date"]

priority = payload.get("priority")
if priority:
    fields["priority"] = {"name": priority}

print(json.dumps({"fields": fields}))
' "$payload_file")"
rc=$?
rm -f "$payload_file"

if [ $rc -ne 0 ] || [ -z "$fields_json" ]; then
  echo "jira_create_card: failed to build issue payload (bad/missing JSON on stdin — need at least project, summary)." >&2
  exit 1
fi

tmp_body="$(mktemp)"
printf '%s' "$fields_json" > "$tmp_body"
resp="$("$DIR/jira.sh" -X POST -H "Content-Type: application/json" \
  "$JIRA_BASE/rest/api/3/issue" --data "@$tmp_body")"
rm -f "$tmp_body"

key="$(printf '%s' "$resp" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print(d.get("key",""))
except Exception:
    pass' 2>/dev/null)"

echo "$resp"
if [ -n "$key" ]; then
  echo "jira_create_card: created $JIRA_BASE/browse/$key" >&2
fi
