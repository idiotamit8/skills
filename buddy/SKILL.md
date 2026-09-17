---
name: buddy
description: Use when the user runs /buddy to delegate a task to a separate background subagent under its own Claude subscription, wants work done without spending the main session's own account/usage, or wants delegated work with per-response cost reported in Thai Baht.
argument-hint: "[--model <name>] [--effort low|medium|high|xhigh|max] <task>"
disable-model-invocation: true
---

# buddy

Delegates a task to "buddy" — a real `claude` CLI process authenticated under a second, dedicated Claude subscription, via a per-user OAuth token stored locally at `~/.buddy/credentials` (chmod 600, never committed to any repo). One setup covers every project on this machine. Only the credential is isolated from your main session — buddy's task transcripts land in the normal shared `~/.claude/projects/<cwd>/` tree like any other Claude Code session, so treat its task content with the same confidentiality as this session's own history.

Three steps, always in order. Do not skip Step 1 even for a short task — buddy starts with zero context from this conversation.

## Setup

If `~/.buddy/credentials` doesn't exist yet, or `buddy_env.sh` reports it's missing/malformed:

1. Tell the user to generate a token on buddy's **dedicated (second) Claude subscription** — not their main account — via `claude setup-token` (log into that second account first if needed).
2. Ask for the resulting token, and optionally a default `--model`/`--effort` (blank defaults to `claude-sonnet-4-6` / `high`).
3. Run setup via stdin so the token never touches argv/`ps`/shell history:

```bash
~/.agents/skills/buddy/scripts/buddy_setup.sh <<'EOF'
<pasted-token>
<model, or blank>
<effort, or blank>
EOF
```

This verifies the token against a real live call before saving — report the result to the user. To reconnect later (new token, rotated token, different account), just rerun it.

## Step 1 — Parse args, write handoff summary

If the `/buddy` arguments start with `--model <name>` and/or `--effort <level>` (low, medium, high, xhigh, max), extract them — they override the saved defaults for this call. Treat everything after as the task description.

Then write a self-contained summary of the task, the same way the `claude-handoff` skill does:

- Absolute paths for every file involved.
- Explicit inputs, outputs, and acceptance criteria — what "done" looks like.
- No references to "the file we discussed" or "above" — buddy cannot see this conversation.
- Reference existing artifacts (specs, issues, diffs) by path/URL instead of re-explaining them.
- **Redact secrets** — this summary becomes another process's prompt.

## Step 2 — Launch buddy

```bash
source ~/.agents/skills/buddy/scripts/buddy_env.sh   # exports CLAUDE_CODE_OAUTH_TOKEN/BUDDY_DEFAULT_MODEL/BUDDY_DEFAULT_EFFORT, unsets ANTHROPIC_API_KEY
BUDDY_SESSION_ID=$(uuidgen)

claude -p "<handoff summary>" \
  --session-id "$BUDDY_SESSION_ID" \
  --output-format json \
  --model "${parsed_model:-$BUDDY_DEFAULT_MODEL}" \
  --effort "${parsed_effort:-$BUDDY_DEFAULT_EFFORT}" \
  --allowedTools "<Read, Bash, etc. as the task needs>"
```

**`--allowedTools` is required for any task beyond a plain text reply.** Verified live: a task needing to Read a file completed cleanly in one shot with `--allowedTools Read` (`permission_denials: []`); without it, a headless `-p` run cannot answer an interactive permission prompt and will stall/fail instead of completing.

Prefer `-p --output-format json` over `claude --bg`: `--bg` gives no clean way to read back cost or a structured result (`claude agents`/`claude logs` don't expose it), while `-p` does, and `-r/--resume "$BUDDY_SESSION_ID"` continues the same conversation for Step 3 just as well.

## Step 3 — Two-way contact and cost

Don't fire-and-forget:

- To send a follow-up or answer a question buddy raises: `claude -p "<message>" --resume "$BUDDY_SESSION_ID" --output-format json` (same `--model`/`--effort` as Step 2). Repeat as needed.
- **After every response** (every `-p --output-format json` call), read `.total_cost_usd` from the JSON and convert it to Thai Baht at the fixed assumed rate of **1 USD = 32 THB** (not looked up — a deliberately fixed assumption; update it here if it drifts too far from reality) and report both, e.g. `Cost: $0.0842 (~2.69 THB @ 32 THB/USD)`.
- Verify the `.result` against Step 1's acceptance criteria before relaying it to the user — don't take buddy's self-reported "done" at face value.
- Relay the verified result (and cost) to the user; don't just say "buddy finished."

## Quick reference

| Action | Command |
|---|---|
| First-time / reconnect setup | `scripts/buddy_setup.sh` (stdin: token, model, effort) |
| Load env for a call | `source scripts/buddy_env.sh` |
| Start buddy | `claude -p "<summary>" --session-id "$BUDDY_SESSION_ID" --output-format json --allowedTools ...` |
| Continue buddy | `claude -p "<message>" --resume "$BUDDY_SESSION_ID" --output-format json` |
| Pick model/effort | `--model`/`--effort` flags, else the saved defaults from `buddy_env.sh` |
| Get cost | `.total_cost_usd` × 32 → THB (fixed assumed rate) |

## Common mistakes

- **Sending the OAuth token as a generic bearer/api-key to a raw HTTP endpoint** (e.g. `curl https://api.anthropic.com` directly, or any reverse proxy) — Anthropic rejects OAuth-token requests that don't self-identify as the real Claude Code client. A request like that reads as a persistent `rate_limit_error`/`authentication_error`, not an obvious "wrong token" error. Only a real `claude` CLI process can use this token — there is no HTTP-proxy path for it.
- **Expecting `claude --bg` + `claude agents`/`claude logs` to give you a cost figure** — they don't. Use `-p --output-format json` and read `.total_cost_usd`.
- **Omitting `--allowedTools` for a real task** — a headless `-p` run can't answer an interactive tool-permission prompt; it needs the tools it will use named up front.
- **Assuming buddy's task transcripts are private to it** — they land in this machine's normal shared `~/.claude/projects/` tree (verified live). Only the credential itself is isolated.
- **Skipping Step 1's summary "because the task is small"** — buddy has zero context regardless of task size.
