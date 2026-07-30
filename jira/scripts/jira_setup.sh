#!/usr/bin/env bash
# Interactive-safe Jira credential setup. Reads 3-4 lines from stdin so the
# token never appears in argv/ps or shell history:
#   line 1: org base URL (e.g. https://yourteam.atlassian.net) — blank defaults
#           to https://chococard.atlassian.net (the chococrm org)
#   line 2: account email (the one that owns the API token)
#   line 3: API token
#   line 4: expiry date YYYY-MM-DD, or blank if unknown
#
# Usage:
#   ./jira_setup.sh <<'EOF'
#   https://yourteam.atlassian.net
#   you@example.com
#   ATCTT3xFfGN0...
#   2027-01-15
#   EOF
set -uo pipefail

DEFAULT_BASE_URL="https://chococard.atlassian.net"
CRED_DIR="$HOME/.jira"
CRED_FILE="$CRED_DIR/credentials"

IFS= read -r base_url
IFS= read -r email
IFS= read -r token
IFS= read -r expires || expires=""

base_url="${base_url%/}"
[ -z "$base_url" ] && base_url="$DEFAULT_BASE_URL"
email="$(printf '%s' "$email" | tr -d '\r\n')"
token="$(printf '%s' "$token" | tr -d '\r\n')"
expires="$(printf '%s' "$expires" | tr -d '\r\n')"

if [ -z "$base_url" ] || [ -z "$email" ] || [ -z "$token" ]; then
  echo "jira_setup: base URL, email, and token are all required." >&2
  exit 1
fi
case "$base_url" in
  https://*.atlassian.net) ;;
  *) echo "jira_setup: warning — base URL doesn't look like https://yourorg.atlassian.net (continuing anyway)" >&2 ;;
esac

echo "jira_setup: verifying credentials against $base_url ..." >&2
auth_check="$(curl -s -o /tmp/jira_setup_myself.$$ -w '%{http_code}' \
  -u "$email:$token" -H "Accept: application/json" \
  "$base_url/rest/api/3/myself")"
body="$(cat /tmp/jira_setup_myself.$$ 2>/dev/null)"
rm -f /tmp/jira_setup_myself.$$

if [ "$auth_check" != "200" ]; then
  echo "jira_setup: verification FAILED (HTTP $auth_check)." >&2
  echo "  - 401 usually means wrong email/token pair, or the token was revoked." >&2
  echo "  - Double-check the email is the one that OWNS the token (not just any org member)." >&2
  echo "  body: ${body:0:300}" >&2
  exit 1
fi

display_name="$(printf '%s' "$body" | sed -n 's/.*"displayName":"\([^"]*\)".*/\1/p')"

cloud_id="$(curl -s "$base_url/_edge/tenant_info" | sed -n 's/.*"cloudId":"\([^"]*\)".*/\1/p')"

mkdir -p "$CRED_DIR"
umask 077
{
  echo "JIRA_BASE=$base_url"
  echo "JIRA_EMAIL=$email"
  echo "JIRA_TOKEN=$token"
  echo "JIRA_CLOUDID=${cloud_id:-}"
  echo "JIRA_TOKEN_EXPIRES=${expires:-}"
} > "$CRED_FILE"
chmod 600 "$CRED_FILE"

echo "jira_setup: connected as ${display_name:-$email} ($base_url)" >&2
echo "jira_setup: credentials saved to $CRED_FILE (chmod 600)" >&2
if [ -n "$expires" ]; then
  echo "jira_setup: will warn when token nears expiry on $expires" >&2
else
  echo "jira_setup: no expiry recorded — you'll only be warned reactively on a 401" >&2
fi
