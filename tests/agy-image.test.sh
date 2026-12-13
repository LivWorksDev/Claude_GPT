#!/usr/bin/env bash
# tandem — Antigravity (`agy`) image engine wrappers + stdlib PNG alpha check.
# Tests agy-image-start.sh, agy-image-resume.sh, agy-image-reset.sh,
# chroma-strip.sh --check (pure-Python stdlib fallback) and codex-doctor.sh
# reporting of the Antigravity image engine.
# shellcheck source=lib.sh
. "$TESTS_DIR/lib.sh"

TPL="$REPO_ROOT/skills/image/prompts/agy-generate.tpl"
REFINE_TPL="$REPO_ROOT/skills/image/prompts/agy-refine.tpl"
NUDGE_TPL="$REPO_ROOT/skills/image/prompts/nudge.tpl"
assert_file "$TPL"
assert_file "$REFINE_TPL"
assert_file "$NUDGE_TPL"

BRIEF="$SANDBOX/brief.md"
cat >"$BRIEF" <<'EOF'
asset: icon-test
engine: antigravity
output: assets/icon-test.png
size: 1024x1024
subject: shield icon
style: flat #0F172A and #06B6D4
transparency: yes
EOF

AGY_LOG="$SANDBOX/agy.argv"
install_agy_stub() {
  cat >"$SANDBOX/bin/agy" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
: "${AGY_STUB_LOG:?}"
printf '%s\n' "$@" >"$AGY_STUB_LOG"
rc="${AGY_STUB_RC:-0}"
if [ "$rc" -ne 0 ]; then
  printf 'agy stub error\n' >&2
  exit "$rc"
fi
cid="${AGY_STUB_CID:-conv-agy-111}"
status="${AGY_STUB_STATUS:-SUCCESS}"
resp="${AGY_STUB_RESPONSE:-IMAGE_READY: assets/icon-test.png}"
jq -cn \
  --arg cid "$cid" \
  --arg status "$status" \
  --arg resp "$resp" \
  '{conversation_id: $cid, status: $status, response: $resp,
    usage: {input_tokens: 1200, output_tokens: 150, thinking_tokens: 80, cache_read_tokens: 400}}'
EOF
  chmod +x "$SANDBOX/bin/agy"
}

# --- 1. usage errors (64) before dependency checks ---------------------------
rm -f "$SANDBOX/bin/agy"
run bash "$SCRIPTS/agy-image-start.sh"
assert_rc 64 "start without args"

run env TANDEM_IMAGE_AGY_EFFORT=bogus bash "$SCRIPTS/agy-image-start.sh" icon-test "$TPL" "$BRIEF"
assert_rc 64 "start with invalid TANDEM_IMAGE_AGY_EFFORT"

run env TANDEM_TURN_EFFORT=bogus bash "$SCRIPTS/agy-image-resume.sh" icon-test "$NUDGE_TPL"
assert_rc 64 "resume with invalid TANDEM_TURN_EFFORT"

# --- 2. missing agy -> exit 3 ------------------------------------------------
run bash "$SCRIPTS/agy-image-start.sh" icon-test "$TPL" "$BRIEF"
assert_rc 3 "start without agy in PATH"
assert_file_contains "$ERR" "agy CLI not found"

# --- 3. happy start: exact default model gemini-4-neon-high + effort high ----
install_agy_stub
run env AGY_STUB_LOG="$AGY_LOG" bash "$SCRIPTS/agy-image-start.sh" icon-test "$TPL" "$BRIEF"
assert_rc 0 "happy agy-image-start"
assert_file_contains "$OUT" "IMAGE_READY: assets/icon-test.png"
assert_file_contains "$OUT" "THREAD_ID: conv-agy-111"
assert_file_contains "$ERR" "model=gemini-4-neon-high effort=high"
assert_file_contains "$ERR" "USAGE:"

# Verify argv pinned gemini-4-neon-high, --effort high, --dangerously-skip-permissions, --output-format json
assert_file_contains "$AGY_LOG" "--model"
assert_file_contains "$AGY_LOG" "gemini-4-neon-high"
assert_file_contains "$AGY_LOG" "--effort"
assert_file_contains "$AGY_LOG" "high"
assert_file_contains "$AGY_LOG" "--dangerously-skip-permissions"
assert_file_contains "$AGY_LOG" "--output-format"
assert_file_contains "$AGY_LOG" "json"

STATE_DIR="$SANDBOX/project/.tandem/state/image-antigravity"
THREAD_FILE="$(echo "$STATE_DIR"/icon-test.*.thread)"
assert_file "$THREAD_FILE"
assert_eq "conv-agy-111" "$(cat "$THREAD_FILE")" "persisted conversation_id"

META1="$(echo "$STATE_DIR"/icon-test.*.t1.meta.json)"
assert_json "$META1" '.engine == "antigravity" and .model == "gemini-4-neon-high" and .effort == "high"'

OK1="$(echo "$STATE_DIR"/icon-test.*.t1.ok)"
assert_json "$OK1" '.turn == 1 and .thread_id == "conv-agy-111"'

# --- 4. duplicate start -> exit 2 -------------------------------------------
run env AGY_STUB_LOG="$AGY_LOG" bash "$SCRIPTS/agy-image-start.sh" icon-test "$TPL" "$BRIEF"
assert_rc 2 "duplicate start exits 2"

# --- 5. resume with refine + ephemeral TANDEM_TURN_EFFORT=low nudge ----------
NOTES="$SANDBOX/notes.md"
printf 'Make padlock brighter cyan.\n' >"$NOTES"
run env AGY_STUB_LOG="$AGY_LOG" bash "$SCRIPTS/agy-image-resume.sh" icon-test "$REFINE_TPL" "$NOTES"
assert_rc 0 "happy resume refine"
assert_file_contains "$AGY_LOG" "--conversation"
assert_file_contains "$AGY_LOG" "conv-agy-111"
assert_file_contains "$AGY_LOG" "gemini-4-neon-high"
assert_file_contains "$AGY_LOG" "high"

run env AGY_STUB_LOG="$AGY_LOG" TANDEM_TURN_EFFORT=low bash "$SCRIPTS/agy-image-resume.sh" icon-test "$NUDGE_TPL"
assert_rc 0 "nudge resume with TANDEM_TURN_EFFORT=low"
assert_file_contains "$ERR" "effort=low"
META3="$(echo "$STATE_DIR"/icon-test.*.t3.meta.json)"
assert_json "$META3" '.effort == "low" and .model == "gemini-4-neon-high"'

# --- 6. conversation mismatch guard -> exit 1 --------------------------------
run env AGY_STUB_LOG="$AGY_LOG" AGY_STUB_CID="conv-other-999" \
  bash "$SCRIPTS/agy-image-resume.sh" icon-test "$REFINE_TPL" "$NOTES"
assert_rc 1 "conversation mismatch fails closed"
assert_file_contains "$ERR" "resumed conversation conv-other-999 instead of conv-agy-111"

# --- 7. reset clears state and resume afterwards -> exit 2 -------------------
run bash "$SCRIPTS/agy-image-reset.sh" icon-test
assert_rc 0 "reset succeeds"
[ ! -f "$THREAD_FILE" ] || fail "thread file survived reset"

run env AGY_STUB_LOG="$AGY_LOG" bash "$SCRIPTS/agy-image-resume.sh" icon-test "$REFINE_TPL" "$NOTES"
assert_rc 2 "resume after reset exits 2"

# --- 8. doctor reports Antigravity Nano Banana 3 engine ----------------------
export CODEX_STUB_SCENARIO=ok
export CODEX_STUB_LOGIN_RC=0
run bash "$SCRIPTS/codex-doctor.sh"
assert_rc 0 "doctor with agy stub installed"
assert_file_contains "$OUT" "ok    antigravity (Nano Banana 3): agy available"
assert_file_contains "$OUT" "agy=gemini-4-neon-high/high"

# --- 9. chroma-strip.sh --check pure-Python stdlib PNG alpha check -----------
if command -v python3 >/dev/null 2>&1; then
  RGBA_PNG="$SANDBOX/rgba.png"
  OPAQUE_PNG="$SANDBOX/opaque.png"
  python3 - "$RGBA_PNG" "$OPAQUE_PNG" <<'PY'
import struct, sys, zlib

def write_png(path, ct, rows):
    def chunk(t, d):
        return struct.pack('>I4s', len(d), t) + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    raw = b''.join(b'\x00' + bytes(r) for r in rows)
    ihdr = struct.pack('>IIBBBBB', 2, 2, 8, ct, 0, 0, 0)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))

# 2x2 RGBA: two transparent pixels, two opaque pixels
write_png(sys.argv[1], 6, [[0,0,0,0, 10,20,30,255], [0,0,0,0, 10,20,30,255]])
# 2x2 RGBA: all opaque
write_png(sys.argv[2], 6, [[10,20,30,255, 10,20,30,255], [10,20,30,255, 10,20,30,255]])
PY
  run bash "$SCRIPTS/chroma-strip.sh" --check "$RGBA_PNG"
  assert_rc 0 "chroma-strip --check passes on transparent RGBA PNG"
  assert_file_contains "$OUT" "50% fully transparent"

  run bash "$SCRIPTS/chroma-strip.sh" --check "$OPAQUE_PNG"
  assert_rc 2 "chroma-strip --check fails on fully opaque RGBA PNG"
fi
