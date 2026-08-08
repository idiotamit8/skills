#!/usr/bin/env bash
# Authenticated curl wrapper for the Tempo Cloud REST API v4.
# Tempo is a separate Atlassian Marketplace app with its OWN token (Bearer,
# not Basic auth like Jira) — see jira_env.sh / SKILL.md's "Tempo" section.
# Usage:
#   tempo.sh -s "https://api.tempo.io/4/worklogs?limit=1"
#   tempo.sh -X POST -H "Content-Type: application/json" \
#     "https://api.tempo.io/4/worklogs" --data '{...}'
set -uo pipefail   # not -e: a non-2xx response must still print/return, not abort
DIR="$(cd "${BASH_SOURCE%/*}" && pwd)"
# shellcheck disable=SC1091
source "$DIR/jira_env.sh" >/dev/null
_env_status=$?
if [ $_env_status -eq 1 ]; then
  exit 1
fi
if [ -z "${TEMPO_TOKEN:-}" ]; then
  echo "tempo.sh: no TEMPO_TOKEN in ~/.jira/credentials. Generate one in Jira:" >&2
  echo "  Apps -> Tempo -> Settings -> API Integration -> New Token, then add a" >&2
  echo "  'TEMPO_TOKEN=<token>' line to ~/.jira/credentials." >&2
  exit 1
fi

_tmp="$(mktemp)"
_code="$(curl -s -o "$_tmp" -w '%{http_code}' -H "Authorization: Bearer $TEMPO_TOKEN" -H "Accept: application/json" "$@")"
cat "$_tmp"
rm -f "$_tmp"
echo

if [ "$_code" = "401" ]; then
  echo "tempo.sh: ⚠️  401 Unauthorized — TEMPO_TOKEN is invalid/revoked. Regenerate under Tempo -> Settings -> API Integration." >&2
fi
[ "$_code" -lt 400 ] 2>/dev/null
