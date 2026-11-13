#!/usr/bin/env bash
# What one status line refresh COSTS. With refreshInterval in seconds and
# dozens of sessions, every process per refresh multiplies: at rest a refresh
# is bash plus exactly one jq, in every scenario below.
#
# Two independent measurements:
#   - processes, by the consecutive-PID method: macOS hands out PIDs in order,
#     so the PIDs consumed between two probes are the processes the refresh
#     created. Other processes on a busy machine can only ADD to the count, so
#     the minimum over several single runs is the honest figure. On Darwin a
#     control that cannot be measured is a FAILURE (the environment must be
#     seen, not pass green); elsewhere, without consecutive PIDs, the PID part
#     is skipped.
#   - jq invocations, deterministically: a jq wrapper at the front of PATH
#     logs each call and execs the real one.
# Plus a dependency check: with PATH reduced to bash + jq the render is
# byte-for-byte the full-PATH render.
# shellcheck source=lib.sh
. "$TESTS_DIR/lib.sh"

TRIES=60
SL="$SCRIPTS/statusline.sh"
NOW="$(date +%s)"
BACK_DIR="$SANDBOX/project"

# --- the counting jq ---------------------------------------------------------
JQLOG="$SANDBOX/jq.log"
JQWRAP="$SANDBOX/jqwrap"
mkdir -p "$JQWRAP"
printf '#!/bin/sh\nprintf "jq\\n" >>"%s"\nexec "%s" "$@"\n' "$JQLOG" "$(command -v jq)" >"$JQWRAP/jq"
chmod +x "$JQWRAP/jq"

# jq_runs <dir> <payload file> <script> -> JQ_RUNS for one render from <dir>.
jq_runs() {
  : >"$JQLOG"
  ( cd "$1" && PATH="$JQWRAP:$PATH" bash "$3" <"$2" >/dev/null 2>"$ERR" ) \
    || fail "render failed in $1"
  JQ_RUNS="$(wc -l <"$JQLOG" | tr -d ' ')"
}

# --- the PID probe -----------------------------------------------------------
# `exec` inside the substitution: under bash 3.2 a plain $(sh …) forks twice.
pid_probe() { PROBE="$(exec sh -c 'echo $$')"; }

# procs <dir> <payload file> <cmd…> -> PROCS, the minimum over up to $TRIES
# single runs. It stops early once the minimum reaches $STOP: noise can only
# inflate a run, never deflate it, so a run at the cap proves the cap.
procs() {
  local dir="$1" pl="$2" i=0 a d min=999
  shift 2
  cd "$dir" || fail "cannot cd to $dir"
  while [ "$i" -lt "$TRIES" ]; do
    pid_probe; a="$PROBE"
    "$@" <"$pl" >/dev/null 2>&1
    pid_probe
    d=$((PROBE - a - 1))
    if [ "$d" -ge 1 ] && [ "$d" -lt "$min" ]; then min="$d"; fi
    if [ "$min" -le "$STOP" ]; then break; fi
    i=$((i + 1))
  done
  cd "$BACK_DIR" || fail "cannot cd back"
  PROCS="$min"
}

MEASURE=1
STOP=1
printf '{}' >"$SANDBOX/empty.payload"
procs "$SANDBOX" "$SANDBOX/empty.payload" bash -c :
if [ "$PROCS" != "1" ]; then
  if [ "$(uname -s)" = "Darwin" ]; then
    fail "PID probe: a bash that does nothing must cost 1 process, measured $PROCS after $TRIES runs — the machine is too busy to measure, and that must be seen"
  fi
  note "no consecutive PIDs on $(uname -s) (control = $PROCS): process counts skipped, jq counts still enforced"
  MEASURE=0
fi

# check <label> <dir> <payload file> <script> [jq runs, default 1] — the
# process cap is bash + its jq runs: 2 at rest, 3 in the rare $PWD case.
check() {
  local label="$1" dir="$2" pl="$3" script="$4" want_jq="${5:-1}" cap
  cap=$((want_jq + 1))
  jq_runs "$dir" "$pl" "$script"
  assert_eq "$want_jq" "$JQ_RUNS" "jq invocations: $label"
  assert_eq "0" "$(wc -c <"$ERR" | tr -d ' ')" "stderr: $label"
  if [ "$MEASURE" = "1" ]; then
    STOP="$cap"
    procs "$dir" "$pl" bash "$script"
    note "$label: $PROCS processes, $JQ_RUNS jq"
    [ "$PROCS" -le "$cap" ] || fail "$label: $PROCS processes per refresh (cap $cap)"
  fi
}

payload_for() {
  # payload_for <dir> <file> — a payload whose roots are <dir>.
  statusline_payload ".workspace.project_dir=$1" ".workspace.current_dir=$1" >"$2"
}

stamp() {
  date -r "$1" +%Y%m%d%H%M.%S 2>/dev/null || date -d "@$1" +%Y%m%d%H%M.%S 2>/dev/null
}

# --- 1. no git, no .tandem/ ----------------------------------------------------
PLAIN="$SANDBOX/plain"
mkdir -p "$PLAIN"
payload_for "$PLAIN" "$SANDBOX/plain.payload"
check "no git, no .tandem" "$PLAIN" "$SANDBOX/plain.payload" "$SL"

# --- 2. a git repo without .tandem/ ------------------------------------------
REPO="$SANDBOX/repo"
make_repo "$REPO"
printf 'x\n' >"$REPO/f.txt"
commit_all "$REPO"
payload_for "$REPO" "$SANDBOX/repo.payload"
check "git repo, no .tandem" "$REPO" "$SANDBOX/repo.payload" "$SL"

# --- 3. .tandem/ with a finished heartbeat and 50 attempts (warm cache) -------
TAN="$SANDBOX/tan"
make_repo "$TAN"
printf '.tandem/\n' >"$TAN/.gitignore"
commit_all "$TAN"
IMPL="$TAN/.tandem/state/implement-claude"
mkdir -p "$IMPL"
OLD="$(stamp "$((NOW - 2000))")"
i=1
while [ "$i" -le 50 ]; do
  printf '{"status":"terminal","last_sentinel":"IMPLEMENTATION_COMPLETE"}\n' >"$IMPL/a$i.json"
  touch -t "$OLD" "$IMPL/a$i.json"
  i=$((i + 1))
done
write_hb "$TAN/.tandem/state/current.json" "status=done" "verdict=APPROVED" \
  "updated_at=$NOW" "started_at=$((NOW - 70))"
payload_for "$TAN" "$SANDBOX/tan.payload"
( cd "$TAN" && bash "$SL" <"$SANDBOX/tan.payload" >"$OUT" 2>"$ERR" )
assert_file_contains "$OUT" "✓ codex gpt-5.6-sol"
check "heartbeat + 50 attempts, warm cache" "$TAN" "$SANDBOX/tan.payload" "$SL"

# --- 4. a linked worktree whose state lives in the main checkout --------------
MAIN="$SANDBOX/main"
WT="$SANDBOX/wt"
make_repo "$MAIN"
printf '.tandem/\n' >"$MAIN/.gitignore"
commit_all "$MAIN"
git -C "$MAIN" worktree add -q -b tandem/demo "$WT" >/dev/null 2>&1 || fail "git worktree add failed"
write_hb "$MAIN/.tandem/state/current.json" "status=done" "verdict=APPROVED" \
  "updated_at=$NOW" "started_at=$((NOW - 70))"
payload_for "$WT" "$SANDBOX/wt.payload"
( cd "$WT" && bash "$SL" <"$SANDBOX/wt.payload" >"$OUT" 2>"$ERR" )
assert_file_contains "$OUT" "⑂ tandem/demo"
assert_file_contains "$OUT" "✓ codex gpt-5.6-sol"
check "worktree, state in the main checkout" "$WT" "$SANDBOX/wt.payload" "$SL"

# --- 5. a finished heartbeat that wins WITH tokens ---------------------------
TOK="$SANDBOX/tok"
mkdir -p "$TOK"
write_hb "$TOK/.tandem/state/current.json" "status=done" "verdict=APPROVED" \
  "updated_at=$NOW" "started_at=$((NOW - 70))" "tokens_in=123456" "tokens_out=1500000" \
  "turn=3" "target=docs/plans/demo.plan.md"
payload_for "$TOK" "$SANDBOX/tok.payload"
( cd "$TOK" && bash "$SL" <"$SANDBOX/tok.payload" >"$OUT" 2>"$ERR" )
assert_file_contains "$OUT" "123k→1.5M"
assert_file_contains "$OUT" "1m10s"
check "finished heartbeat with tokens" "$TOK" "$SANDBOX/tok.payload" "$SL"

# --- the rare case: $PWD is not the session's root -> exactly one more jq ----
check "PWD differs from the roots" "$SANDBOX" "$SANDBOX/tan.payload" "$SL" 2

# --- 6. the shim, warm cache -> statusline.sh ----------------------------------
PLUGIN="$SANDBOX/plugin"
mkdir -p "$PLUGIN"
cp -R "$REPO_ROOT/scripts" "$PLUGIN/scripts"
run bash "$PLUGIN/scripts/statusline-install.sh" install
assert_rc 0 "install the shim"
SHIM="$CLAUDE_CONFIG_DIR/tandem-statusline.sh"
REG="$CLAUDE_CONFIG_DIR/plugins/installed_plugins.json"
mkdir -p "${REG%/*}"
jq -n --arg p "$REPO_ROOT" '{plugins: {"tandem@market": [{scope: "user", installPath: $p}]}}' >"$REG"
( cd "$TAN" && bash "$SHIM" <"$SANDBOX/tan.payload" >/dev/null 2>&1 )
check "shim, warm cache" "$TAN" "$SANDBOX/tan.payload" "$SHIM"

# --- 7. a registry without tandem: cached as @baked, then as @none ------------
jq -n '{plugins: {"other@market": [{scope: "user", installPath: "/nope"}]}}' >"$REG"
( cd "$TAN" && bash "$SHIM" <"$SANDBOX/tan.payload" >/dev/null 2>&1 )
assert_eq "@baked" "$(head -n 1 "$CLAUDE_CONFIG_DIR/.tandem-statusline.path")" "cache @baked"
check "shim, no tandem entry, BAKED" "$TAN" "$SANDBOX/tan.payload" "$SHIM"
rm -rf "$PLUGIN"
( cd "$TAN" && bash "$SHIM" <"$SANDBOX/tan.payload" >/dev/null 2>&1 )
assert_eq "@none" "$(head -n 1 "$CLAUDE_CONFIG_DIR/.tandem-statusline.path")" "cache @none"
check "shim, no tandem entry, minimal render" "$TAN" "$SANDBOX/tan.payload" "$SHIM"

# --- dependencies: PATH reduced to bash + jq renders the same bytes -----------
MINI="$SANDBOX/mini"
mkdir -p "$MINI"
ln -sf "$(command -v bash)" "$MINI/bash"
ln -sf "$(command -v jq)" "$MINI/jq"
same_render() {
  # same_render <label> <dir> <payload file>
  local full mini
  full="$(cd "$2" && bash "$SL" <"$3" 2>&1)"
  mini="$(cd "$2" && PATH="$MINI" "$MINI/bash" "$SL" <"$3" 2>&1)"
  [ -n "$full" ] || fail "$1: empty render"
  assert_eq "$full" "$mini" "render with PATH = bash + jq: $1"
}
same_render "no git" "$PLAIN" "$SANDBOX/plain.payload"
same_render "git repo" "$REPO" "$SANDBOX/repo.payload"
same_render "50 attempts, warm cache" "$TAN" "$SANDBOX/tan.payload"
same_render "worktree" "$WT" "$SANDBOX/wt.payload"
same_render "tokens" "$TOK" "$SANDBOX/tok.payload"
