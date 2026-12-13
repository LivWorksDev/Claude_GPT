#!/usr/bin/env bash
# tandem — resume an EXISTING Antigravity (`agy`) image thread, re-pinning
# model and effort.
#
# usage: agy-image-resume.sh <target> <prompt-template.tpl> [extra-file] [notes-file]
#   target  kebab-case asset label previously started with agy-image-start.sh
#
# env: TANDEM_IMAGE_AGY_MODEL   model override (default: gemini-4-neon-high)
#      TANDEM_IMAGE_AGY_EFFORT  effort override (default: high; low|medium|high|xhigh|max)
#      TANDEM_TURN_EFFORT       optional per-invocation effort override (e.g. low
#                               for nudge turns), validated fail-closed before
#                               dependency checks or state mutation.
#      TANDEM_EXEC_TIMEOUT_SECONDS  per-turn watchdog (default: 540s)
#
# exit codes: 0 ok · 1 agy failure · 2 no thread yet (start instead)
#             3 missing dependency · 64 usage error

set -euo pipefail
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
. "$SCRIPT_DIR/_common.sh"

[ $# -ge 2 ] || die "usage: agy-image-resume.sh <target> <template.tpl> [extra-file] [notes-file]" 64
TARGET="$1" TPL="$2" EXTRA_FILE="${3:-}" NOTES_FILE="${4:-}"

exec_timeout_validate image

AGY_MODEL="${TANDEM_IMAGE_AGY_MODEL:-$(tandem_default_model image-antigravity)}"
AGY_EFFORT="${TANDEM_IMAGE_AGY_EFFORT:-high}"
case "$AGY_EFFORT" in
  low | medium | high | xhigh | max) : ;;
  *)
    die "TANDEM_IMAGE_AGY_EFFORT is not a valid agy effort: '$AGY_EFFORT' (expected: low, medium, high, xhigh or max)" 64
    ;;
esac

case "${TANDEM_TURN_EFFORT+set}" in
  set)
    case "$TANDEM_TURN_EFFORT" in
      low | medium | high | xhigh | max) AGY_EFFORT="$TANDEM_TURN_EFFORT" ;;
      *)
        die "TANDEM_TURN_EFFORT is not a valid agy effort: '$TANDEM_TURN_EFFORT' (expected: low, medium, high, xhigh or max)" 64
        ;;
    esac
    ;;
esac

command -v agy >/dev/null 2>&1 \
  || die "agy CLI not found in PATH. Install Google Antigravity CLI (agy)." 3
need_jq

ROLE="image"
CODEX_MODEL="$AGY_MODEL"
CODEX_EFFORT="$AGY_EFFORT"
CODEX_SANDBOX="antigravity"
state_init
STATE_DIR="$STATE_ROOT/state/image-antigravity"
mkdir -p "$STATE_DIR"

KEY="$(target_key "$TARGET")"
[ -n "$KEY" ] || die "target produced an empty state key: '$TARGET'" 64
THREAD_FILE="$STATE_DIR/$KEY.thread"
TURN_FILE="$STATE_DIR/$KEY.turn"
LAST_FILE="$STATE_DIR/$KEY.last.txt"

if [ ! -f "$THREAD_FILE" ]; then
  printf 'tandem: no Antigravity image thread exists for "%s" yet — use agy-image-start.sh first.\n' "$TARGET" >&2
  exit 2
fi
THREAD_ID="$(tr -d '[:space:]' <"$THREAD_FILE")"
[ -n "$THREAD_ID" ] || die "thread file is empty: $THREAD_FILE — reset and start over" 1

EXTRA="$(read_optional_file "$EXTRA_FILE")"
NOTES="$(read_optional_file "$NOTES_FILE")"

TURN="$(cat "$TURN_FILE" 2>/dev/null || printf '0')"
case "$TURN" in '' | *[!0-9]*) TURN=0 ;; esac
TURN=$((10#$TURN + 1))
printf '%s\n' "$TURN" >"$TURN_FILE"
PROMPT_FILE="$STATE_DIR/$KEY.t$TURN.prompt.txt"
MSG_FILE="$STATE_DIR/$KEY.t$TURN.reply.txt"
RESP_FILE="$STATE_DIR/$KEY.t$TURN.response.json"
EVENTS_FILE="$RESP_FILE"

load_prompt "$TPL" >"$PROMPT_FILE"
rm -f "$MSG_FILE" "$RESP_FILE"

META_JSON="$(jq -n \
  --arg role "$ROLE" \
  --arg engine "antigravity" \
  --arg model "$AGY_MODEL" \
  --arg effort "$AGY_EFFORT" \
  --arg sandbox "$CODEX_SANDBOX" \
  '{role: $role, engine: $engine, model: $model, effort: $effort, sandbox: $sandbox}' 2>/dev/null || true)"
if [ -n "$META_JSON" ]; then
  usage_persist "$STATE_DIR/$KEY.t$TURN.meta.json" "$META_JSON" || true
fi

printf 'tandem: resuming antigravity image thread %s — engine=antigravity model=%s effort=%s turn=%s\n' \
  "$THREAD_ID" "$AGY_MODEL" "$AGY_EFFORT" "$TURN" >&2

TURN_JOB=0
TURN_GROUP=0
TURN_PENDING_SIG=0
RC_FILE=""
TIMEOUT_MARK=""

turn_lifecycle_guard() {
  local rc=$? g
  if [ "${TURN_JOB:-0}" -gt 0 ] 2>/dev/null; then
    g="${TURN_GROUP:-0}"
    kill -0 -- -"$TURN_JOB" 2>/dev/null && g=1
    kill_group_term_kill "$TURN_JOB" "$g" 1
    wait "$TURN_JOB" 2>/dev/null || true
    TURN_JOB=0
  fi
  [ "${HB_ACTIVE:-0}" = "1" ] && hb_write failed
  exit "$rc"
}

hb_begin
trap 'turn_lifecycle_guard' EXIT

set +e
RC_FILE="$STATE_ROOT/tmp/agy-image-$KEY.t$TURN.$$.rc"
TIMEOUT_MARK="$RC_FILE.timeout"
rm -f "$RC_FILE" "$TIMEOUT_MARK"
trap 'TURN_PENDING_SIG=130' INT
trap 'TURN_PENDING_SIG=143' TERM
set -m
(
  cd "$PROJECT_DIR"
  PROMPT_TEXT="$(cat "$PROMPT_FILE")"
  agy \
    --conversation "$THREAD_ID" \
    --model "$AGY_MODEL" \
    --effort "$AGY_EFFORT" \
    --dangerously-skip-permissions \
    --output-format json \
    --print-timeout "${EXEC_TIMEOUT}s" \
    -p "$PROMPT_TEXT" \
    >"$RESP_FILE" 2>"$RESP_FILE.stderr"
  printf '%s' "$?" >"$RC_FILE"
) &
TURN_JOB=$!
set +m
if kill -0 -- -"$TURN_JOB" 2>/dev/null; then TURN_GROUP=1; fi
trap 'exit 130' INT
trap 'exit 143' TERM
[ "$TURN_PENDING_SIG" -ne 0 ] && exit "$TURN_PENDING_SIG"
exec_deadline_wait "$TURN_JOB" "$TURN_GROUP" "$EXEC_TIMEOUT" "$TIMEOUT_MARK"
wait "$TURN_JOB" 2>/dev/null || true
TURN_JOB=0
set -e

USAGE_JSON="$(jq -c 'select(type == "object") | .usage | select(type == "object")' "$RESP_FILE" 2>/dev/null || true)"
if [ -n "$USAGE_JSON" ]; then
  usage_persist "$STATE_DIR/$KEY.t$TURN.usage.json" "$USAGE_JSON" || true
  HB_TOKENS_IN="$(usage_number "$USAGE_JSON" input_tokens)"
  HB_TOKENS_OUT="$(usage_number "$USAGE_JSON" output_tokens)"
  printf 'USAGE: %s\n' "$USAGE_JSON" >&2
fi

if [ -f "$TIMEOUT_MARK" ]; then
  rm -f "$RC_FILE" "$TIMEOUT_MARK"
  die "no answer within ${EXEC_TIMEOUT}s for antigravity image — the per-turn watchdog expired and the turn's process group was reaped; adjust TANDEM_EXEC_TIMEOUT_SECONDS if this deadline is too short" 1
fi
rc="$(cat "$RC_FILE" 2>/dev/null || true)"
rm -f "$RC_FILE" "$TIMEOUT_MARK"
case "$rc" in
  '' | *[!0-9]*)
    die "agy did not publish a numeric exit code — see $RESP_FILE.stderr" 1
    ;;
esac

if [ "$rc" -ne 0 ]; then
  printf 'tandem: agy resume failed (exit %s). Last stderr lines:\n' "$rc" >&2
  tail -n 20 "$RESP_FILE.stderr" >&2 || true
  die "full logs: $RESP_FILE and $RESP_FILE.stderr" 1
fi

STATUS="$(jq -r 'select(type == "object") | .status // empty' "$RESP_FILE" 2>/dev/null || true)"
if [ -n "$STATUS" ] && [ "$STATUS" != "SUCCESS" ]; then
  die "agy returned non-SUCCESS status '$STATUS' — see $RESP_FILE" 1
fi

jq -r 'select(type == "object") | .response // empty' "$RESP_FILE" >"$MSG_FILE" 2>/dev/null || true
[ -s "$MSG_FILE" ] || die "agy exited 0 but produced no final response — see $RESP_FILE" 1

GOT_ID="$(jq -r 'select(type == "object") | .conversation_id // empty' "$RESP_FILE" 2>/dev/null || true)"
if [ -n "$GOT_ID" ] && [ "$GOT_ID" != "$THREAD_ID" ]; then
  die "agy resumed conversation $GOT_ID instead of $THREAD_ID — state is stale. Run agy-image-reset.sh and start over." 1
fi

cp "$MSG_FILE" "$LAST_FILE"
turn_receipt_write "$STATE_DIR/$KEY.t$TURN.ok" "$TURN" "$THREAD_ID" "$MSG_FILE" || true
hb_end "done" "$(hb_verdict "$MSG_FILE")"

printf '\n--- antigravity reply (%s, effort %s, turn %s) ---\n' "$AGY_MODEL" "$AGY_EFFORT" "$TURN"
cat "$MSG_FILE"
printf '\n--- end ---\nTHREAD_ID: %s\n' "$THREAD_ID"
