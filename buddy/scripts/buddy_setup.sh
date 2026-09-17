#!/usr/bin/env bash
# Interactive-safe buddy credential setup. Reads 3 lines from stdin so the
# OAuth token never appears in argv/ps or shell history:
#   line 1: Claude Code OAuth token from `claude setup-token` on buddy's
#           dedicated (second) subscription — sk-ant-oat01-...
#   line 2: default model, or blank for claude-sonnet-4-6
#   line 3: default effort (low/medium/high/xhigh/max), or blank for high
#
# Usage:
#   ./buddy_setup.sh <<'EOF'
#   sk-ant-oat01-...
#   claude-sonnet-4-6
#   high
#   EOF
set -uo pipefail

DEFAULT_MODEL="claude-sonnet-4-6"
DEFAULT_EFFORT="high"
CRED_DIR="$HOME/.buddy"
CRED_FILE="$CRED_DIR/credentials"

IFS= read -r token
IFS= read -r model || model=""
IFS= read -r effort || effort=""

token="$(printf '%s' "$token" | tr -d '\r\n')"
model="$(printf '%s' "$model" | tr -d '\r\n')"
effort="$(printf '%s' "$effort" | tr -d '\r\n')"

[ -z "$model" ] && model="$DEFAULT_MODEL"
[ -z "$effort" ] && effort="$DEFAULT_EFFORT"

if [ -z "$token" ]; then
  echo "buddy_setup: an OAuth token is required (line 1)." >&2
  exit 1
fi
case "$token" in
  sk-ant-oat*) ;;
  sk-ant-api*)
    echo "buddy_setup: that looks like a metered API key (sk-ant-api...), not an OAuth token." >&2
    echo "  buddy expects a subscription OAuth token from 'claude setup-token' (sk-ant-oat...)." >&2
    exit 1
    ;;
  *) echo "buddy_setup: warning — token doesn't look like sk-ant-oat... (continuing anyway)" >&2 ;;
esac

echo "buddy_setup: verifying token against a live call ($model, effort=$effort) ..." >&2
verify_output="$(CLAUDE_CODE_OAUTH_TOKEN="$token" env -u ANTHROPIC_API_KEY claude -p "Reply with exactly the word: ok" \
  --model "$model" --effort "$effort" --output-format json 2>&1)"

is_error="$(printf '%s' "$verify_output" | python3 -c 'import json,sys
try:
    print(json.load(sys.stdin).get("is_error", True))
except Exception:
    print(True)' 2>/dev/null)"

if [ "$is_error" != "False" ]; then
  echo "buddy_setup: verification FAILED." >&2
  echo "  $verify_output" >&2
  echo "  - Check the token is a valid, unexpired OAuth token for the intended account." >&2
  echo "  - Check the model name is correct/available on that account (404 = unrecognized_model)." >&2
  exit 1
fi

mkdir -p "$CRED_DIR"
umask 077
{
  echo "BUDDY_OAUTH_TOKEN=$token"
  echo "BUDDY_DEFAULT_MODEL=$model"
  echo "BUDDY_DEFAULT_EFFORT=$effort"
} > "$CRED_FILE"
chmod 600 "$CRED_FILE"

echo "buddy_setup: verified and saved to $CRED_FILE (chmod 600)" >&2
echo "buddy_setup: default model=$model effort=$effort" >&2
