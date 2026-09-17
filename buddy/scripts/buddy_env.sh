#!/usr/bin/env bash
# Source this to export buddy's OAuth token + defaults without printing the
# token, and unset anything that would shadow it:
#   source ~/.agents/skills/buddy/scripts/buddy_env.sh
# Sets: CLAUDE_CODE_OAUTH_TOKEN, BUDDY_DEFAULT_MODEL, BUDDY_DEFAULT_EFFORT
# Unsets: ANTHROPIC_API_KEY (it outranks the OAuth token if both are set)

CRED_FILE="$HOME/.buddy/credentials"

if [ ! -f "$CRED_FILE" ]; then
  echo "buddy_env: no credentials at $CRED_FILE — run buddy_setup.sh first (see SKILL.md)." >&2
  return 1 2>/dev/null || exit 1
fi

# shellcheck disable=SC1090
set -a
source "$CRED_FILE"
set +a

if [ -z "${BUDDY_OAUTH_TOKEN:-}" ]; then
  echo "buddy_env: $CRED_FILE is malformed (missing BUDDY_OAUTH_TOKEN)." >&2
  return 1 2>/dev/null || exit 1
fi

export CLAUDE_CODE_OAUTH_TOKEN="$BUDDY_OAUTH_TOKEN"
export BUDDY_DEFAULT_MODEL="${BUDDY_DEFAULT_MODEL:-claude-sonnet-4-6}"
export BUDDY_DEFAULT_EFFORT="${BUDDY_DEFAULT_EFFORT:-high}"
unset ANTHROPIC_API_KEY

echo "buddy_env: ready (model=$BUDDY_DEFAULT_MODEL effort=$BUDDY_DEFAULT_EFFORT, token ${#CLAUDE_CODE_OAUTH_TOKEN} chars)" >&2
