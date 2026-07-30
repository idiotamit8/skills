#!/usr/bin/env bash
# Authenticated curl wrapper for Jira Cloud REST API v3.
# Usage:
#   jira.sh -s "$JIRA_BASE/rest/api/3/myself"
#   jira.sh -X PUT -H "Content-Type: application/json" \
#     "$JIRA_BASE/rest/api/3/issue/PROJ-1?notifyUsers=false" \
#     --data '{"fields":{"summary":"New summary"}}'
set -uo pipefail   # not -e: a non-2xx response must still print/return, not abort
DIR="$(cd "${BASH_SOURCE%/*}" && pwd)"
# shellcheck disable=SC1091
source "$DIR/jira_env.sh" >/dev/null
_env_status=$?
if [ $_env_status -eq 1 ]; then
  exit 1
fi

_tmp="$(mktemp)"
_code="$(curl -s -o "$_tmp" -w '%{http_code}' -u "$JIRA_EMAIL:$JIRA_TOKEN" -H "Accept: application/json" "$@")"
cat "$_tmp"
rm -f "$_tmp"
echo

if [ "$_code" = "401" ]; then
  echo "jira.sh: ⚠️  401 Unauthorized — token is invalid, revoked, or expired, or $JIRA_EMAIL doesn't own it. Run jira_setup.sh to reconnect." >&2
elif [ "$_code" = "410" ]; then
  echo "jira.sh: 410 Gone — you're likely hitting a removed endpoint (e.g. the old /rest/api/3/search; use /rest/api/3/search/jql instead)." >&2
fi
[ "$_code" -lt 400 ] 2>/dev/null
