#!/usr/bin/env bash
# tandem — status line renderer.
#
# Claude Code pipes a JSON session snapshot on stdin (model, effort, context
# window, cost, workspace) and prints whatever this script writes to stdout
# below the prompt. Line 1 is always the session; line 2 belongs to whichever
# implementation is in flight or has just finished — the Codex heartbeat
# written by codex-start.sh / codex-resume.sh, or the durable Opus attempt
# state the implement skill writes to .tandem/state/implement-claude/.
#
# Contract: never fail, never block. Any missing field, absent .tandem/ tree or
# missing jq degrades to a shorter line instead of an error — a status line
# that errors or hangs simply disappears from the UI.
#
# Cost contract: at rest, one refresh is THIS bash plus exactly ONE jq — in
# any project, with or without .tandem/, with or without attempt history. With
# dozens of sessions refreshing, every extra process multiplies, so:
#   - no `cat`, `date`, `git`, `basename`, `dirname`, `stat` on the hot path:
#     builtins only (`read`, `printf -v`, `[ -nt ]`, parameter expansion);
#   - helpers leave their result in GLOBALS instead of printing it, because a
#     `$(…)` is a fork;
#   - the payload, the heartbeat and the attempt state are parsed by ONE jq;
#   - the attempt's mtime comes from a mirror cache (see op_mtime) instead of a
#     `stat` per file per refresh.
# Exceptions, all outside the steady state: a second jq when the session's
# real roots differ from $PWD and hold different state; the live Codex
# activity (`tail | jq`) while a turn is running; and the mirror cache rebuild
# (touch, stat, mv, rm) twice per implement turn.
#
# install (project or user settings.json):
#   "statusLine": { "type": "command", "refreshInterval": 15,
#                   "command": "${CLAUDE_PLUGIN_ROOT}/scripts/statusline.sh" }

set -uo pipefail

INPUT=""
IFS= read -r -d '' INPUT || true

# Colours: 256-colour SGR, honouring NO_COLOR. Kept as variables so the layout
# below stays readable.
if [ -n "${NO_COLOR:-}" ]; then
  R='' DIM='' BOLD='' CYAN='' GREEN='' YELLOW='' RED='' GREY='' MAGENTA=''
else
  R=$'\033[0m' DIM=$'\033[2m' BOLD=$'\033[1m'
  CYAN=$'\033[38;5;44m' GREEN=$'\033[38;5;78m' YELLOW=$'\033[38;5;179m'
  RED=$'\033[38;5;168m' GREY=$'\033[38;5;245m' MAGENTA=$'\033[38;5;140m'
fi
SEP="${GREY} · ${R}"

command -v jq >/dev/null 2>&1 || { printf '%s\n' "${GREY}tandem: jq not found${R}"; exit 0; }

# --- path and git helpers (builtins only, results in globals) ---------------

path_norm() {
  # path_norm <path> -> PATH_NORM. Lexical normalisation: `.`, `..` and `//`
  # are resolved without touching the disk (the same answer `cd … && pwd`
  # gives in bash's default logical mode). A relative path is taken from $PWD.
  local p="$1" out="" seg rest
  case "$p" in /*) : ;; *) p="$PWD/$p" ;; esac
  rest="$p/"
  while [ -n "$rest" ]; do
    seg="${rest%%/*}"
    rest="${rest#*/}"
    case "$seg" in
      '' | .) : ;;
      ..) out="${out%/*}" ;;
      *) out="$out/$seg" ;;
    esac
  done
  PATH_NORM="${out:-/}"
}

git_find() {
  # git_find <dir> -> GIT_DIR_FOUND. Walks up from <dir> looking for `.git`:
  # a directory holding HEAD, or a `gitdir: <path>` file (linked worktrees and
  # submodules; a relative path is resolved against the directory holding the
  # file). Empty when <dir> does not exist or is not inside a repository.
  local d line
  GIT_DIR_FOUND=""
  [ -n "$1" ] || return 1
  path_norm "$1"
  d="$PATH_NORM"
  [ -d "$d" ] || return 1
  [ "$d" = "/" ] && d=""
  while :; do
    if [ -d "$d/.git" ]; then
      if [ -f "$d/.git/HEAD" ]; then
        GIT_DIR_FOUND="$d/.git"
        return 0
      fi
    elif [ -f "$d/.git" ]; then
      line=""
      IFS= read -r line 2>/dev/null <"$d/.git" || [ -n "$line" ] || return 1
      case "$line" in
        "gitdir: "?*) line="${line#gitdir: }" ;;
        *) return 1 ;;
      esac
      case "$line" in /*) : ;; *) line="${d:-}/$line" ;; esac
      [ -d "$line" ] || return 1
      GIT_DIR_FOUND="$line"
      return 0
    fi
    [ -n "$d" ] || return 1
    d="${d%/*}"
  done
}

git_branch() {
  # git_branch <dir> -> BRANCH. `ref: refs/heads/<X>` gives <X> (slashes and
  # all); a detached HEAD, a ref outside refs/heads/ or no repository at all
  # give nothing — what `git symbolic-ref --quiet --short HEAD` failing meant.
  local head=""
  BRANCH=""
  git_find "$1" || return 0
  IFS= read -r head 2>/dev/null <"$GIT_DIR_FOUND/HEAD" || [ -n "$head" ] || return 0
  case "$head" in
    "ref: refs/heads/"?*) BRANCH="${head#ref: refs/heads/}" ;;
  esac
  return 0
}

git_main() {
  # git_main <dir> -> GIT_MAIN, the main checkout of the repository <dir> is
  # in (what `git rev-parse --git-common-dir` + dirname used to give). A
  # linked worktree's gitdir carries a `commondir` file (relative to the gitdir
  # unless absolute); without one the gitdir IS the common dir.
  local common c=""
  GIT_MAIN=""
  git_find "$1" || return 1
  common="$GIT_DIR_FOUND"
  if [ -f "$GIT_DIR_FOUND/commondir" ]; then
    IFS= read -r c 2>/dev/null <"$GIT_DIR_FOUND/commondir" || [ -n "$c" ] || return 1
    [ -n "$c" ] || return 1
    case "$c" in /*) common="$c" ;; *) common="$GIT_DIR_FOUND/$c" ;; esac
  fi
  path_norm "$common"
  GIT_MAIN="${PATH_NORM%/*}"
  [ -n "$GIT_MAIN" ] || GIT_MAIN="/"
  return 0
}

state_is() {
  # state_is <f|d|j> <path> — the existence test, picked without an eval.
  # 'j' means "a directory that actually CONTAINS at least one *.json": the
  # dual-root fallback must resolve on real candidates, because an EMPTY
  # implement-claude/ in a linked worktree would otherwise mask the main
  # checkout's perfectly valid attempt state.
  case "$1" in
    f) [ -f "$2" ] ;;
    d) [ -d "$2" ] ;;
    j)
      [ -d "$2" ] || return 1
      local _j
      for _j in "$2"/*.json; do
        [ -f "$_j" ] && return 0
      done
      return 1
      ;;
    *) return 1 ;;
  esac
}

state_path() {
  # state_path <f|d|j> <path under .tandem/> <project dir> <current dir>
  # -> STATE_PATH. State normally lives in the session's project dir; when the
  # session itself runs inside a linked worktree, fall back to the main
  # checkout (resolved through the common git dir), where codex-start/resume
  # and the implement skill write it. Empty when there is none.
  local kind="$1" rel="$2" cand
  STATE_PATH=""
  for cand in "$3" "$4"; do
    [ -n "$cand" ] || continue
    if state_is "$kind" "$cand/.tandem/$rel"; then
      STATE_PATH="$cand/.tandem/$rel"
      return 0
    fi
  done
  [ -n "$4" ] || return 1
  git_main "$4" || return 1
  state_is "$kind" "$GIT_MAIN/.tandem/$rel" || return 1
  STATE_PATH="$GIT_MAIN/.tandem/$rel"
}

resolve_state() {
  # resolve_state <project dir> <current dir> -> HB_FILE, OP_FILE. The
  # heartbeat path and the NEWEST attempt file. "Newest" is `-nt` (a builtin,
  # zero processes) instead of one `stat` per file; ties keep the first file
  # of the glob. Under bash 5 `-nt` sees nanoseconds, so two attempts written
  # within the same second may now be told apart where the old second-
  # resolution comparison kept the first one — accepted.
  local c
  HB_FILE="" OP_FILE=""
  if state_path f state/current.json "$1" "$2"; then HB_FILE="$STATE_PATH"; fi
  if state_path j state/implement-claude "$1" "$2"; then
    for c in "$STATE_PATH"/*.json; do
      [ -f "$c" ] || continue
      if [ -z "$OP_FILE" ] || [ "$c" -nt "$OP_FILE" ]; then OP_FILE="$c"; fi
    done
  fi
}

read_state() {
  # read_state <file|""> -> STATE_RAW, the raw text (builtin read). Anything
  # over 64 KiB is treated as corrupt: it has to cross to jq as an argument,
  # and an enormous file must not hit ARG_MAX — nor break "never fail".
  STATE_RAW=""
  [ -n "$1" ] || return 0
  IFS= read -r -d '' -n 65537 STATE_RAW 2>/dev/null <"$1" || true
  [ "${#STATE_RAW}" -le 65536 ] || STATE_RAW=""
  return 0
}

# --- the single jq ------------------------------------------------------------
# Fields are joined with the unit separator (\x1f), NOT @tsv: tab is IFS
# whitespace, so consecutive tabs collapse and an empty field would silently
# shift every field after it one position left.
#
# Three sources, three INDEPENDENT blocks: the payload (stdin), the heartbeat
# ($hb) and the attempt state ($op), each wrapped in its own try/catch and
# serialized INSIDE it to a FIXED number of fields. A source of the wrong
# shape (`[]`, `{"role":[]}`, `"x"`, `42`) degrades to that source's "no data"
# values and can never erase or shift the others. Every field is converted
# explicitly before the join (string as is, number via tostring, anything else
# the field's "no data" value), so the join itself cannot fail. `line($n)`
# keeps what the old one-jq-per-source transport kept: only the first text
# line of the source's serialization, padded back to $n fields.
#
# Token fields sit at the END of the heartbeat block on purpose: a heartbeat
# written by an older version simply has none, and the missing values degrade
# to empty instead of shifting every field after them (the v0.5.0 bug this
# transport exists to prevent). They cross only when they really are JSON
# numbers. NOW (`now | floor`) replaces `date +%s` and works under bash 3.2,
# which has no EPOCHSECONDS. A trailing "ok" proves the line arrived whole.
# shellcheck disable=SC2016 # a jq program: its $vars are jq's, not the shell's
JQ_DEFS='
def str($nd): if type == "string" then . elif type == "number" then tostring else $nd end;
def line($n): join("\u001f") | (split("\n")[0] // "") | split("\u001f")
              | (. + [range(0; $n) | ""])[0:$n] | join("\u001f");
def blank($n): [range(0; $n) | ""] | join("\u001f");
def payload:
  try ( [ ((.model.display_name // .model.id // "?") | str("?")),
          ((.effort.level // "") | str("")),
          ((.context_window.used_percentage // "") | str("")),
          ((.cost.total_cost_usd // 0) | str("")),
          ((.workspace.project_dir // .cwd // "") | str("")),
          ((.workspace.current_dir // .cwd // "") | str("")),
          (if .thinking.enabled then "1" else "" end)
        ] | line(7) )
  catch ([ "?", "", "", "", "", "", "" ] | join("\u001f"));
def hb:
  if $hb == "" then blank(14) else
  try ( $hb | fromjson
        | [ ((.role // "?") | str("?")), ((.model // "?") | str("?")),
            ((.effort // "") | str("")), ((.sandbox // "") | str("")),
            ((.target // "") | str("")), ((.turn // 0) | str("")),
            ((.pid // 0) | str("")), ((.started_at // 0) | str("")),
            ((.updated_at // 0) | str("")), ((.status // "?") | str("")),
            ((.verdict // "") | str("")), ((.events // "") | str("")),
            (if (.tokens_in | type) == "number" then (.tokens_in | tostring) else "" end),
            (if (.tokens_out | type) == "number" then (.tokens_out | tostring) else "" end)
          ] | line(14) )
  catch blank(14) end;
def op:
  if $op == "" then blank(3) else
  try ( $op | fromjson
        | if type == "object"
             and ((.status | type) == "string")
             and (((.last_sentinel | type) == "string")
                  or ((.last_sentinel | type) == "null"))
          then [ "1", .status, (.last_sentinel // "") ]
          else [ "", "", "" ] end
        | line(3) )
  catch blank(3) end;
'

parse_state() {
  # parse_state <hb raw> <op raw> -> HB_*, OP_OK/OP_STATUS/OP_SENTINEL, NOW.
  # The rescue pass: a second jq over the state alone, only when the session's
  # real roots hold different state from what $PWD suggested.
  local out ok=""
  out="$(exec jq -nr --arg hb "$1" --arg op "$2" \
    "$JQ_DEFS"' [ (now | floor | tostring), hb, op, "ok" ] | join("\u001f")' 2>/dev/null)"
  IFS=$'\x1f' read -r NOW HB_ROLE HB_MODEL HB_EFFORT HB_SANDBOX HB_TARGET HB_TURN HB_PID HB_START HB_UPDATED HB_STATUS HB_VERDICT HB_EVENTS HB_TOK_IN HB_TOK_OUT OP_OK OP_STATUS OP_SENTINEL ok <<EOF
$out
EOF
  if [ "$ok" != "ok" ]; then
    HB_ROLE="" HB_MODEL="" HB_EFFORT="" HB_SANDBOX="" HB_TARGET="" HB_TURN=""
    HB_PID="" HB_START="" HB_UPDATED="" HB_STATUS="" HB_VERDICT="" HB_EVENTS=""
    HB_TOK_IN="" HB_TOK_OUT="" OP_OK="" OP_STATUS="" OP_SENTINEL="" NOW=""
  fi
}

# Roots first guess: Claude Code runs the command in the session's directory,
# so the state is read from $PWD BEFORE the jq that reveals the real
# project_dir / current_dir. The guess only affects the cost, never the
# output: if the real roots resolve to different state, it is read again and
# parsed by a second jq.
GUESS_DIR="$PWD"
resolve_state "$GUESS_DIR" "$GUESS_DIR"
read_state "$HB_FILE"; HB_RAW="$STATE_RAW"
read_state "$OP_FILE"; OP_RAW="$STATE_RAW"
READ_HB="$HB_FILE" READ_OP="$OP_FILE"

JQ_OUT="$(exec jq -r --arg hb "$HB_RAW" --arg op "$OP_RAW" \
  "$JQ_DEFS"' [ payload, (now | floor | tostring), hb, op, "ok" ] | join("\u001f")' \
  2>/dev/null <<<"$INPUT")"
JQ_OK=""
IFS=$'\x1f' read -r MODEL EFFORT CTX_PCT COST PROJECT_DIR CUR_DIR THINKING NOW HB_ROLE HB_MODEL HB_EFFORT HB_SANDBOX HB_TARGET HB_TURN HB_PID HB_START HB_UPDATED HB_STATUS HB_VERDICT HB_EVENTS HB_TOK_IN HB_TOK_OUT OP_OK OP_STATUS OP_SENTINEL JQ_OK <<EOF
$JQ_OUT
EOF
if [ "$JQ_OK" != "ok" ]; then
  # The jq itself failed (a payload that is not JSON at all): the defaults of
  # an empty payload. Without roots there is no state to show either.
  MODEL="?" EFFORT="" CTX_PCT="" COST="" PROJECT_DIR="" CUR_DIR="" THINKING=""
  HB_ROLE="" HB_MODEL="" HB_EFFORT="" HB_SANDBOX="" HB_TARGET="" HB_TURN=""
  HB_PID="" HB_START="" HB_UPDATED="" HB_STATUS="" HB_VERDICT="" HB_EVENTS=""
  HB_TOK_IN="" HB_TOK_OUT="" OP_OK="" OP_STATUS="" OP_SENTINEL="" NOW=""
fi
[ -n "${MODEL:-}" ] || MODEL="?"

if [ "$PROJECT_DIR" != "$GUESS_DIR" ] || [ "$CUR_DIR" != "$GUESS_DIR" ]; then
  resolve_state "$PROJECT_DIR" "$CUR_DIR"
  if [ "$HB_FILE" != "$READ_HB" ] || [ "$OP_FILE" != "$READ_OP" ]; then
    if [ -n "$HB_FILE$OP_FILE" ]; then
      read_state "$HB_FILE"; HB_RAW="$STATE_RAW"
      read_state "$OP_FILE"; OP_RAW="$STATE_RAW"
      parse_state "$HB_RAW" "$OP_RAW"
    else
      HB_ROLE="" HB_MODEL="" HB_EFFORT="" HB_SANDBOX="" HB_TARGET="" HB_TURN=""
      HB_PID="" HB_START="" HB_UPDATED="" HB_STATUS="" HB_VERDICT="" HB_EVENTS=""
      HB_TOK_IN="" HB_TOK_OUT="" OP_OK="" OP_STATUS="" OP_SENTINEL=""
    fi
  fi
fi
case "${NOW:-}" in '' | *[!0-9]*) NOW=0 ;; esac

# --- line 1: the session ----------------------------------------------------
LINE1="${CYAN}${BOLD}◈ ${MODEL}${R}"
[ -n "${EFFORT:-}" ] && LINE1="${LINE1} ${MAGENTA}${EFFORT}${R}"
[ -n "${THINKING:-}" ] && LINE1="${LINE1}${MAGENTA}✳${R}"

if [ -n "${CTX_PCT:-}" ]; then
  PCT="${CTX_PCT%%.*}"
  case "$PCT" in '' | *[!0-9]*) PCT=0 ;; esac
  # 10-cell gauge; colour tracks urgency, not decoration.
  if [ "$PCT" -ge 80 ]; then CTX_COL="$RED"
  elif [ "$PCT" -ge 60 ]; then CTX_COL="$YELLOW"
  else CTX_COL="$GREEN"; fi
  FILLED=$((PCT / 10))
  [ "$FILLED" -gt 10 ] && FILLED=10
  BAR=""
  i=0
  while [ "$i" -lt 10 ]; do
    if [ "$i" -lt "$FILLED" ]; then BAR="${BAR}▓"; else BAR="${BAR}░"; fi
    i=$((i + 1))
  done
  LINE1="${LINE1}${SEP}${CTX_COL}ctx ${PCT}% ${BAR}${R}"
fi

if [ -n "${COST:-}" ] && [ "$COST" != "0" ]; then
  # printf -v leaves "0.00" behind when the value is not a number; appending
  # the raw value reproduces what `$(printf … || printf '%s' …)` printed.
  COST_FMT=""
  printf -v COST_FMT '%.2f' "$COST" 2>/dev/null || COST_FMT="${COST_FMT}${COST}"
  LINE1="${LINE1}${SEP}${GREY}\$${COST_FMT}${R}"
fi

if [ -n "${CUR_DIR:-}" ]; then
  # basename: the last component, ignoring trailing slashes; "/" stays "/".
  DIR_NAME="$CUR_DIR"
  while [ "${#DIR_NAME}" -gt 1 ] && [ "${DIR_NAME%/}" != "$DIR_NAME" ]; do
    DIR_NAME="${DIR_NAME%/}"
  done
  [ "$DIR_NAME" = "/" ] || DIR_NAME="${DIR_NAME##*/}"
  LINE1="${LINE1}${SEP}${GREY}${DIR_NAME}${R}"
  git_branch "$CUR_DIR"
  [ -n "$BRANCH" ] && LINE1="${LINE1} ${GREY}⑂ ${BRANCH}${R}"
fi

printf '%s\n' "$LINE1"

# --- line 2: the Codex gate, or the Opus attempt ----------------------------
# Two sources can claim this row: the Codex heartbeat (a turn in flight or just
# finished) and the durable Opus attempt state the implement skill writes. The
# rule is "a LIVE Codex turn always wins; between states that are NOT live, the
# newest one does". Absolute priority for any renderable heartbeat would make
# the Opus row invisible exactly when it matters: the pipeline runs the Sol
# plan-review and the implementation back to back, so a lingering terminal
# heartbeat — or an orphaned one, which never ages out — would cover every
# future attempt.

# --- candidate 1: the Codex heartbeat ---------------------------------------
# Parsed and CLASSIFIED, never rendered on the spot except when it is live: a
# heartbeat that is absent, corrupt or aged out simply stops being a candidate,
# and that must not exit — the Opus attempt below may still have something to
# say.
HB_ELIGIBLE=0 HB_LIVE=0
case "${HB_UPDATED:-0}" in '' | *[!0-9]*) HB_UPDATED=0 ;; esac
case "${HB_START:-0}" in '' | *[!0-9]*) HB_START=0 ;; esac
# A corrupt pid must degrade silently: `-gt` on a non-number prints an
# "integer expression expected" to stderr, which surfaces in the UI as noise.
case "${HB_PID:-0}" in '' | *[!0-9]*) HB_PID=0 ;; esac

if [ -n "${HB_STATUS:-}" ]; then
  # A finished turn stays a candidate for a while, then stops cluttering the
  # prompt; a running one is exempt however old its timestamp is.
  if [ "$HB_STATUS" != "running" ] && [ $((NOW - HB_UPDATED)) -gt 900 ]; then
    HB_ELIGIBLE=0
  else
    HB_ELIGIBLE=1
    # A 'running' heartbeat whose process is gone means the turn was killed
    # without the EXIT guard firing (SIGKILL, terminal closed). Show it as
    # unknown rather than pretending Codex is still working. A pid of 0 — or
    # a corrupt one, sanitized to 0 — is UNKNOWN, not dead: only a pid that
    # is provably gone demotes the turn, everything else keeps the absolute
    # priority of a live one.
    if [ "$HB_STATUS" = "running" ] && [ "${HB_PID:-0}" -gt 0 ] \
       && ! kill -0 "$HB_PID" 2>/dev/null; then
      HB_STATUS="orphaned"
    elif [ "$HB_STATUS" = "running" ]; then
      HB_LIVE=1
    fi
  fi
fi

# --- candidate 2: the durable Opus attempt state ----------------------------
# `.tandem/state/implement-claude/<slug>.json` is rewritten by the implement
# skill on every launch and every continuation, so it carries presence and
# outcome — never live activity, which would have to be invented. The newest
# file by mtime is the attempt this session is about, and the slug is simply
# its name: attempt state uses the plain slug, not the checksummed target key
# of the Codex thread state.
#
# Skipped entirely while a live Codex turn holds the row. A status that is not
# a string, or a sentinel that is neither a string nor null, is corruption and
# only removes this candidate from the selection (the jq block above returns
# an empty OP_OK). It must NEVER exit — one broken historical file would
# otherwise suppress a perfectly valid Codex heartbeat.
OP_JSON="" OP_MTIME="" OP_SLUG=""
OP_ELIGIBLE=0 OP_STALE=0

op_stat() {
  # op_stat <file> -> MT, mtime in epoch seconds, BSD flavour then GNU.
  # Neither branch can be trusted by its exit status alone: GNU's `stat -f` is
  # --file-system and cheerfully prints a mount point, so a result only counts
  # when it is a plain number. Empty means "no clock available" — a visible
  # degradation (the entry renders without its window), never a crash.
  MT="$(exec stat -f %m "$1" 2>/dev/null)"
  case "$MT" in '' | *[!0-9]*) MT="$(exec stat -c %Y "$1" 2>/dev/null)" ;; esac
  case "$MT" in '' | *[!0-9]*) MT="" ;; esac
  return 0
}

op_mtime() {
  # op_mtime <attempt file> -> OP_MTIME, through a MIRROR CACHE next to it:
  # `.statusline-mtime.<M>`, whose CONTENT is the attempt's path and whose OWN
  # mtime is a copy of the attempt's (`touch -r`); <M> is that mtime in
  # seconds. Valid (all builtins) when there is exactly one such file, its
  # content is this attempt, and the attempt is neither -nt nor -ot than it —
  # so a change in EITHER direction (a rewrite, or a date moved back with
  # `touch -t`) invalidates it. Rebuilt only when invalid: the path goes to a
  # per-pid temp file, `touch -r` copies the mtime, `stat` reads it FROM THE
  # TEMP FILE (the published value is the mirror's own, coherent by
  # construction even if the attempt changes meanwhile — the next refresh then
  # sees the mismatch), `mv` publishes it and the stale mirror is removed.
  # Two or more mirrors (a race) or an unwritable directory: a direct `stat`
  # for this refresh, and the extra mirrors are cleared so the next one
  # rebuilds.
  local f="$1" dir="${1%/*}" c n=0 cache="" content="" m tmp
  OP_MTIME=""
  for c in "$dir"/.statusline-mtime.*; do
    [ -f "$c" ] || continue
    n=$((n + 1))
    cache="$c"
  done
  if [ "$n" -eq 1 ]; then
    IFS= read -r -d '' content 2>/dev/null <"$cache" || true
    m="${cache##*/.statusline-mtime.}"
    if [ "$content" = "$f" ] && ! [ "$f" -nt "$cache" ] && ! [ "$f" -ot "$cache" ]; then
      case "$m" in
        '' | *[!0-9]*) : ;;
        *) OP_MTIME="$m"; return 0 ;;
      esac
    fi
  fi
  if [ "$n" -le 1 ]; then
    tmp="$dir/.statusline-mtime-tmp.$$"
    if { printf '%s' "$f" >"$tmp"; } 2>/dev/null; then
      if touch -r "$f" "$tmp" 2>/dev/null; then
        op_stat "$tmp"
        if [ -n "$MT" ] && mv -f "$tmp" "$dir/.statusline-mtime.$MT" 2>/dev/null; then
          OP_MTIME="$MT"
          if [ -n "$cache" ] && [ "$cache" != "$dir/.statusline-mtime.$MT" ]; then
            rm -f "$cache" 2>/dev/null
          fi
          return 0
        fi
      fi
      rm -f "$tmp" 2>/dev/null
    fi
  else
    rm -f "$dir"/.statusline-mtime.* 2>/dev/null
  fi
  op_stat "$f"
  OP_MTIME="$MT"
  return 0
}

if [ "$HB_LIVE" != "1" ] && [ -n "$OP_FILE" ]; then
  OP_JSON="$OP_FILE"
  if [ "${OP_OK:-}" = "1" ]; then
    case "$OP_STATUS" in
      running | terminal) OP_ELIGIBLE=1 ;;
    esac
  fi
  OP_SLUG="${OP_JSON##*/}"
  OP_SLUG="${OP_SLUG%.json}"
  # The clock is only needed by a candidate that can actually compete.
  [ "$OP_ELIGIBLE" = "1" ] && op_mtime "$OP_JSON"
fi

# Visibility windows, from the mtime of the JSON: a finished attempt ages out
# like a finished Codex turn (900 s), while a 'running' one that nothing ever
# closed is indistinguishable from a dead session after two hours — the longest
# attempt observed is ~25 min — and says so in grey instead of faking work.
if [ "$OP_ELIGIBLE" = "1" ] && [ -n "$OP_MTIME" ]; then
  OP_AGE=$((NOW - OP_MTIME))
  if [ "$OP_STATUS" = "terminal" ] && [ "$OP_AGE" -gt 900 ]; then
    OP_ELIGIBLE=0
  elif [ "$OP_STATUS" = "running" ] && [ "$OP_AGE" -gt 7200 ]; then
    OP_STALE=1
  fi
fi

# --- the winner -------------------------------------------------------------
# A live Codex turn wins outright. Otherwise the newest timestamp does: the
# JSON's mtime against the heartbeat's updated_at. Both clocks have second
# resolution and the pipeline's hand-over is immediate, so an exact tie goes to
# a 'running' Opus attempt (the state that has just been born) and to Codex in
# every other case (stable order: when in doubt, the existing path). With no
# mtime at all there is nothing to compare, so an eligible heartbeat keeps the
# row and the Opus attempt only renders when it is alone.
WINNER=""
if [ "$HB_LIVE" = "1" ]; then
  WINNER="codex"
elif [ "$OP_ELIGIBLE" = "1" ] && [ "$HB_ELIGIBLE" = "1" ]; then
  if [ -z "$OP_MTIME" ]; then
    WINNER="codex"
  elif [ "$OP_MTIME" -gt "$HB_UPDATED" ]; then
    WINNER="opus"
  elif [ "$OP_MTIME" -lt "$HB_UPDATED" ]; then
    WINNER="codex"
  elif [ "$OP_STATUS" = "running" ]; then
    WINNER="opus"
  else
    WINNER="codex"
  fi
elif [ "$OP_ELIGIBLE" = "1" ]; then
  WINNER="opus"
elif [ "$HB_ELIGIBLE" = "1" ]; then
  WINNER="codex"
fi

# --- line 2, the Opus attempt ------------------------------------------------
# Presence and outcome only. There is no live activity to show: the file
# changes exactly twice per turn, and anything in between would be invented.
if [ "$WINNER" = "opus" ]; then
  if [ "$OP_STALE" = "1" ]; then
    OP_ICON="⚠" OP_COL="$GREY" OP_WHAT="sin señal"
  elif [ "$OP_STATUS" = "running" ]; then
    OP_ICON="⚒" OP_COL="$YELLOW" OP_WHAT="running"
  else
    OP_WHAT="$OP_SENTINEL"
    case "$OP_SENTINEL" in
      IMPLEMENTATION_COMPLETE) OP_ICON="✓" OP_COL="$GREEN" ;;
      IMPLEMENTATION_PARTIAL)  OP_ICON="↺" OP_COL="$YELLOW" ;;
      *)                       OP_ICON="·" OP_COL="$GREY" ;;
    esac
  fi
  LINE2="${OP_COL}${OP_ICON} opus implement${R}"
  [ -n "$OP_WHAT" ] && LINE2="${LINE2}${SEP}${OP_COL}${OP_WHAT}${R}"
  [ -n "$OP_SLUG" ] && LINE2="${LINE2}${SEP}${DIM}${OP_SLUG}${R}"
  printf '%s\n' "$LINE2"
  exit 0
fi

# --- line 2, the Codex turn --------------------------------------------------
[ "$WINNER" = "codex" ] || exit 0

case "$HB_STATUS" in
  running)   ICON="⚙" COL="$YELLOW" ;;
  done)
    case "$HB_VERDICT" in
      APPROVED | IMPLEMENTATION_COMPLETE | IMAGE_READY) ICON="✓" COL="$GREEN" ;;
      REVISE | IMPLEMENTATION_PARTIAL)    ICON="↺" COL="$YELLOW" ;;
      REQUEST_CHANGES | NEEDS_REWORK | IMAGE_BLOCKED) ICON="✗" COL="$RED" ;;
      *)                                  ICON="✓" COL="$GREEN" ;;
    esac ;;
  failed)    ICON="✗" COL="$RED" ;;
  orphaned)  ICON="⚠" COL="$GREY" ;;
  *)         ICON="·" COL="$GREY" ;;
esac

LINE2="${COL}${ICON} codex ${HB_MODEL}${R}${SEP}${COL}${HB_ROLE}${R}"
[ -n "${HB_EFFORT:-}" ] && LINE2="${LINE2} ${GREY}${HB_EFFORT}${R}"
[ "${HB_TURN:-0}" != "0" ] && LINE2="${LINE2}${SEP}${GREY}t${HB_TURN}${R}"
[ -n "${HB_SANDBOX:-}" ] && LINE2="${LINE2}${SEP}${GREY}${HB_SANDBOX}${R}"

# Live activity while running: the last meaningful item event in the NDJSON
# says what Codex is doing right now. tail -c bounds the read (single events
# can be huge); fromjson? tolerates the partial first line that produces.
#
# The discriminator is `.type` INSIDE the item: that is what codex-cli 0.144.4
# really emits (see the archived streams and scripts/_common.sh:stream_milestones)
# and what the mcp transport's adapter produces. Reading only the stale
# `.item_type` kept this block permanently silent on real turns while the
# fixtures — which carried the old name — stayed green. `.item_type` remains as
# a compatibility read for older archived streams.
if [ "$HB_STATUS" = "running" ] && [ -n "${HB_EVENTS:-}" ] && [ -f "$HB_EVENTS" ]; then
  ACT="$(tail -c 100000 "$HB_EVENTS" 2>/dev/null | jq -Rrs '
    [ split("\n")[] | fromjson?
      | select(.type == "item.started" or .type == "item.updated"
               or .type == "item.completed")
      | .item
      | (.type // .item_type // "") as $it
      | if $it == "command_execution" then
          "exec \((.command // "?") | gsub("\\s+"; " ") | .[0:40])"
        elif $it == "file_change" then
          ((.changes // []) as $c
           | if ($c | length) == 1 then "edit \(($c[0].path // "?") | split("/") | last)"
             elif ($c | length) > 1 then "edit \($c | length) files"
             else "edit" end)
        elif $it == "reasoning" then "thinking…"
        elif $it == "agent_message" then "writing reply…"
        elif $it == "web_search" then "searching web…"
        else empty end ]
    | last // empty' 2>/dev/null || true)"
  [ -n "$ACT" ] && LINE2="${LINE2}${SEP}${COL}${ACT}${R}"
fi

# Elapsed while running; total duration once finished.
if [ "$HB_START" -gt 0 ]; then
  if [ "$HB_STATUS" = "running" ]; then EL=$((NOW - HB_START)); else EL=$((HB_UPDATED - HB_START)); fi
  [ "$EL" -lt 0 ] && EL=0
  if [ "$EL" -ge 60 ]; then ELAPSED="$((EL / 60))m$((EL % 60))s"; else ELAPSED="${EL}s"; fi
  LINE2="${LINE2}${SEP}${COL}${ELAPSED}${R}"
fi

# What the turn cost, once it is over. Both values must be plain non-negative
# integers or the whole segment disappears — a string, a decimal, a negative or
# a corrupt field is sanitized away exactly like the pid and the timestamps
# above, before any arithmetic can print "integer expression expected" into the
# UI. 'running' never shows them: the heartbeat carries null by contract.
hb_tok_ok() {
  # hb_tok_ok <value> — a decimal integer bash can safely do arithmetic on.
  case "${1:-}" in
    '' | *[!0-9]*) return 1 ;;
  esac
  # 16+ digits would overflow bash's signed arithmetic and print nonsense.
  [ "${#1}" -le 15 ] || return 1
  return 0
}

hb_tok_human() {
  # hb_tok_human <integer> -> TOK_HUMAN: 999 · 1.2k · 12k · 1.5M, at most one
  # decimal. Integer arithmetic only: bash 3.2 ships no bc and no floating
  # point. A global, not a `$(…)`: that would be a fork per refresh.
  local n=$((10#$1)) d
  if [ "$n" -lt 1000 ]; then
    TOK_HUMAN="$n"
  elif [ "$n" -lt 1000000 ]; then
    d=$(((n % 1000) / 100))
    if [ "$n" -ge 10000 ] || [ "$d" -eq 0 ]; then TOK_HUMAN="$((n / 1000))k"
    else TOK_HUMAN="$((n / 1000)).${d}k"; fi
  else
    d=$(((n % 1000000) / 100000))
    if [ "$n" -ge 10000000 ] || [ "$d" -eq 0 ]; then TOK_HUMAN="$((n / 1000000))M"
    else TOK_HUMAN="$((n / 1000000)).${d}M"; fi
  fi
}

if { [ "$HB_STATUS" = "done" ] || [ "$HB_STATUS" = "failed" ]; } \
   && hb_tok_ok "${HB_TOK_IN:-}" && hb_tok_ok "${HB_TOK_OUT:-}"; then
  hb_tok_human "$HB_TOK_IN"
  TOK_IN_H="$TOK_HUMAN"
  hb_tok_human "$HB_TOK_OUT"
  LINE2="${LINE2}${SEP}${GREY}${TOK_IN_H}→${TOK_HUMAN}${R}"
fi

if [ -n "${HB_VERDICT:-}" ] && [ "$HB_STATUS" != "running" ]; then
  LINE2="${LINE2}${SEP}${COL}${HB_VERDICT}${R}"
fi
[ "$HB_STATUS" = "orphaned" ] && LINE2="${LINE2}${SEP}${GREY}no process${R}"

if [ -n "${HB_TARGET:-}" ]; then
  # basename, as for the directory on line 1.
  SHORT="$HB_TARGET"
  while [ "${#SHORT}" -gt 1 ] && [ "${SHORT%/}" != "$SHORT" ]; do
    SHORT="${SHORT%/}"
  done
  [ "$SHORT" = "/" ] || SHORT="${SHORT##*/}"
  SHORT="${SHORT%.plan.md}"
  LINE2="${LINE2}${SEP}${DIM}${SHORT}${R}"
fi

printf '%s\n' "$LINE2"
