#!/usr/bin/env bash
# Source this to export Jira creds without printing the token, and to get an
# expiry warning if one was recorded:
#   source ~/.agents/skills/jira/scripts/jira_env.sh
# Sets: JIRA_BASE, JIRA_EMAIL, JIRA_TOKEN, JIRA_CLOUDID
# Exits/returns non-zero (no creds) or 2 (creds present but expired).

CRED_FILE="$HOME/.jira/credentials"

if [ ! -f "$CRED_FILE" ]; then
  echo "jira_env: no credentials at $CRED_FILE — run jira_setup.sh first (see SKILL.md)." >&2
  return 1 2>/dev/null || exit 1
fi

# shellcheck disable=SC1090
set -a
source "$CRED_FILE"
set +a

if [ -z "${JIRA_EMAIL:-}" ] || [ -z "${JIRA_TOKEN:-}" ] || [ -z "${JIRA_BASE:-}" ]; then
  echo "jira_env: $CRED_FILE is malformed (missing JIRA_BASE/EMAIL/TOKEN)." >&2
  return 1 2>/dev/null || exit 1
fi

_status=0
if [ -n "${JIRA_TOKEN_EXPIRES:-}" ]; then
  _today_s=$(date -u +%s)
  _exp_s=$(date -u -j -f "%Y-%m-%d" "$JIRA_TOKEN_EXPIRES" +%s 2>/dev/null || date -u -d "$JIRA_TOKEN_EXPIRES" +%s 2>/dev/null)
  if [ -n "$_exp_s" ]; then
    _days_left=$(( (_exp_s - _today_s) / 86400 ))
    if [ "$_days_left" -lt 0 ]; then
      echo "jira_env: ⚠️  token expired on $JIRA_TOKEN_EXPIRES — run jira_setup.sh to reconnect." >&2
      _status=2
    elif [ "$_days_left" -le 7 ]; then
      echo "jira_env: ⚠️  token expires in $_days_left day(s) ($JIRA_TOKEN_EXPIRES) — regenerate soon at https://id.atlassian.com/manage-profile/security/api-tokens and rerun jira_setup.sh." >&2
    fi
  fi
fi

echo "jira_env: ready as $JIRA_EMAIL @ $JIRA_BASE (token ${#JIRA_TOKEN} chars)" >&2
return $_status 2>/dev/null || exit $_status
