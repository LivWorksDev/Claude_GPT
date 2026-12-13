#!/usr/bin/env bash
# tandem — diagnose the toolchain. Reports every problem found (does not stop
# at the first one) and exits non-zero if anything is broken.
#
# usage: codex-doctor.sh [--smoke] [--autonomous]
#   --smoke  ALSO spend one REAL codex turn per UNIQUE configured model (three
#            with the default policy) to prove the model names still resolve —
#            a deprecation found here costs a one-line turn instead of half a
#            long run. It NEVER runs without the flag: a diagnostic must not
#            spend the user's quota unasked.
#   --autonomous  ALSO run the free, cold preflight for an unattended run. It
#                 spends no model turns and may be combined with --smoke.
#
# env: TANDEM_DOCTOR_SMOKE_TIMEOUT_SECONDS  per-model watchdog for --smoke
#      (default 120; a positive integer of seconds, anything else is a usage
#      error). Ignored without the flag.
#
# exit codes: 0 all good · 1 problems found · 64 usage error
#
# This script deliberately does NOT source _common.sh: its `set -euo pipefail`
# would abort the diagnosis at the first failure, and reporting everything is
# the whole point. It sources only _pins.sh and _models.sh, which by contract
# have no shell side effects: the first carries the argv policy block the
# --smoke turns share with the real wrappers, the second the default model of
# every seat — so the policy shown here and the models smoked here are the ones
# the wrappers really run.

set -uo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_pins.sh
. "$SCRIPT_DIR/_pins.sh"
# shellcheck source=_models.sh
. "$SCRIPT_DIR/_models.sh"

# --- arguments ---------------------------------------------------------------
# With no arguments the autonomous section is absent, preserving the default
# diagnosis; anything unknown is a usage error before a single line is printed.
usage() { printf 'usage: codex-doctor.sh [--smoke] [--autonomous]\n' >&2; }

SMOKE=0
AUTONOMOUS=0
while [ $# -gt 0 ]; do
  case "$1" in
    --smoke) SMOKE=1 ;;
    --autonomous) AUTONOMOUS=1 ;;
    *)
      printf 'tandem: unknown argument: %s\n' "$1" >&2
      usage
      exit 64
      ;;
  esac
  shift
done

# The watchdog override is validated only when it can matter: without --smoke
# nothing is launched, and a stray value in the environment must not turn the
# default diagnosis into a usage error.
SMOKE_TIMEOUT="${TANDEM_DOCTOR_SMOKE_TIMEOUT_SECONDS:-120}"
if [ "$SMOKE" -eq 1 ]; then
  case "$SMOKE_TIMEOUT" in
    '' | *[!0-9]*) SMOKE_TIMEOUT_BAD=1 ;;
    *) SMOKE_TIMEOUT_BAD=0; [ "$((10#$SMOKE_TIMEOUT))" -gt 0 ] || SMOKE_TIMEOUT_BAD=1 ;;
  esac
  if [ "$SMOKE_TIMEOUT_BAD" -eq 1 ]; then
    printf 'tandem: TANDEM_DOCTOR_SMOKE_TIMEOUT_SECONDS must be a positive integer of seconds (got: "%s")\n' \
      "$SMOKE_TIMEOUT" >&2
    usage
    exit 64
  fi
fi

fail=0
ok()   { printf '  ok    %s\n' "$1"; }
bad()  { printf '  FAIL  %s\n' "$1"; fail=1; }
warn() { printf '  WARN  %s\n' "$1"; }
info() { printf '        %s\n' "$1"; }

# --- Claude Code version, for the critical agent type's `effort: xhigh` -------
# The frontmatter `effort` field exists since Claude Code 2.1.78, but the VALUE
# `xhigh` only since 2.1.111: an older install accepts agents/implementer-critical.md
# and quietly runs it at the default effort, which would turn this plugin's
# central guarantee into a lie. Parsing and comparison are pure bash — no awk,
# no sed — so the check keeps working on a minimal PATH.
CRITICAL_MIN_CLAUDE="2.1.111"

# claude_dotted <text> — the version <text> announces, under a criterion that is
# deliberately strict. The sentence below is ONE unwrapped line on purpose: the
# skill-critical-contract test asserts it verbatim here AND in gate 3 of
# skills/implement/SKILL.md, so the two prose copies of this rule cannot drift
# apart. Prints nothing and returns 1 when the criterion is not met.
#
# CRITERION: the version is ONLY a strict three-component dotted token N.N.N taken from the first digit-leading token; a trailing non-numeric suffix is trimmed; build numbers, dates, two or four components are undeterminable — never assume new, no later token is rescued.
#
# So "2.1.111 (Claude Code)" and "2.1.111-beta" are 2.1.111, while
# "Claude Code build 123 version 2.1.110" is undeterminable: rescuing the
# 2.1.110 behind the build number would let any ambiguous format certify itself.
claude_dotted() {
  local rest="$1" tok a r b c
  while [ -n "$rest" ]; do
    tok="${rest%%[[:space:]]*}"
    case "$tok" in
      [0-9]*)
        # This token DECIDES: strict or undeterminable, no further scanning.
        tok="${tok%%[!0-9.]*}"
        case "$tok" in
          *.*.*) : ;;
          *) return 1 ;;
        esac
        a="${tok%%.*}"
        r="${tok#*.}"
        b="${r%%.*}"
        c="${r#*.}"
        # A fourth component leaves a dot in c, so it fails here too.
        case "$a" in '' | *[!0-9]*) return 1 ;; esac
        case "$b" in '' | *[!0-9]*) return 1 ;; esac
        case "$c" in '' | *[!0-9]*) return 1 ;; esac
        printf '%s.%s.%s' "$a" "$b" "$c"
        return 0
        ;;
    esac
    case "$rest" in
      *[[:space:]]*) rest="${rest#*[[:space:]]}" ;;
      *) rest="" ;;
    esac
  done
  return 1
}

# version_ge <have> <want> — dotted versions compared FIELD BY FIELD as decimal
# integers, because "2.1.111" is newer than "2.1.99" and a string comparison
# says the opposite. BOTH operands are validated WHOLE before anything is
# compared: exactly three non-empty decimal fields, nothing else. Validating one
# field at a time inside the loop would be no validation at all — "3.bad" and
# "3.0.0.7" win on the first field and return before the garbage behind it is
# ever looked at. Anything that is not a strict N.N.N returns false: fail closed,
# and no zero-fill (a missing field is a broken version, not a 0).
version_ge() {
  local hrest="$1" wrest="$2" h w v i=1
  for v in "$hrest" "$wrest"; do
    case "$v" in
      *[!0-9.]* | *.*.*.* | .* | *. | *..*) return 1 ;;
      *.*.*) : ;;
      *) return 1 ;;
    esac
  done
  while [ "$i" -le 3 ]; do
    h="${hrest%%.*}"
    w="${wrest%%.*}"
    case "$hrest" in *.*) hrest="${hrest#*.}" ;; *) hrest="" ;; esac
    case "$wrest" in *.*) wrest="${wrest#*.}" ;; *) wrest="" ;; esac
    if [ "$((10#$h))" -gt "$((10#$w))" ]; then return 0; fi
    if [ "$((10#$h))" -lt "$((10#$w))" ]; then return 1; fi
    i=$((i + 1))
  done
  return 0
}

printf 'tandem doctor\n\n'

# codex binary
if ! command -v codex >/dev/null 2>&1; then
  bad "codex CLI not found in PATH"
  info "install: npm install -g @openai/codex@latest"
elif ! ver="$(codex --version 2>/dev/null)"; then
  bad "codex is in PATH but cannot run (missing/removed native binary)"
  info "repair: npm install -g @openai/codex@latest"
else
  ok "codex runs: $ver"
  # login
  if codex login status >/dev/null 2>&1; then
    ok "codex is logged in"
  else
    bad "codex is not logged in"
    info "run: codex login   (or: codex login --device-auth)"
  fi
fi

# jq
if command -v jq >/dev/null 2>&1; then
  ok "jq available: $(jq --version 2>/dev/null)"
else
  bad "jq not found (needed to capture thread ids)"
  info "install: brew install jq"
fi

# git
if command -v git >/dev/null 2>&1; then
  ok "git available"
else
  bad "git not found"
fi

# status line (optional integration — informational, never a FAIL)
printf '\nstatus line:\n'
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
# "Installed" means exactly what statusline-install.sh writes: a command
# statusLine whose command IS this account's shim path (not merely a command
# that mentions "tandem-statusline").
if [ -x "$CLAUDE_DIR/tandem-statusline.sh" ] \
  && jq -e --arg shim "$CLAUDE_DIR/tandem-statusline.sh" \
       '(.statusLine | type) == "object"
        and .statusLine.type == "command" and .statusLine.command == $shim' \
       "$CLAUDE_DIR/settings.json" >/dev/null 2>&1; then
  ok "installed (shim + settings.json)"
else
  info "not installed — /tandem:statusline, or:"
  info "bash \"$SCRIPT_DIR/statusline-install.sh\""
fi

# image generation (optional — dual engine: Antigravity Nano Banana 3 and
# Codex gpt-image-2; informational, never a FAIL)
printf '\nimage generation (tandem:image):\n'
if command -v agy >/dev/null 2>&1; then
  ok "antigravity (Nano Banana 3): agy available (native RGBA transparency, model=${TANDEM_IMAGE_AGY_MODEL:-$(tandem_default_model image-antigravity)} effort=${TANDEM_IMAGE_AGY_EFFORT:-high})"
else
  info "antigravity (Nano Banana 3): agy not in PATH (only Codex gpt-image-2 available)"
fi
if command -v python3 >/dev/null 2>&1 && python3 -c 'import PIL.Image' >/dev/null 2>&1; then
  ok "codex chroma-key backend: python3 + Pillow (graded alpha + despill)"
elif command -v magick >/dev/null 2>&1 || command -v convert >/dev/null 2>&1; then
  ok "codex chroma-key backend: ImageMagick (binary alpha — install Pillow for cleaner sprite edges)"
else
  info "codex chroma-key backend: none (transparent renders under Codex report IMAGE_BLOCKED; Antigravity uses native RGBA)"
  info "install for Codex transparency: pip3 install Pillow   (or: brew install imagemagick)"
fi

# model policy (mirrors _common.sh resolve_role)
printf '\nmodel policy (override via env):\n'
info "review/ask:  model=${TANDEM_REVIEW_MODEL:-$(tandem_default_model review)} effort=${TANDEM_REVIEW_EFFORT:-xhigh} sandbox=read-only (pinned)"
# The council has two machine-pinned seats, both at the level of the effort
# profile chosen per run (exploratorio = high, estandar = xhigh, critico = max).
# The Codex one is resolve_role's `council` role, whose effort council.sh astra
# exports per turn; the Claude one lives ONLY in the frontmatter of
# agents/council-fable{-high,-xhigh,}.md (their offline twins are held equal by
# the suite), so it is read from there instead of being restated here — a
# second literal would report a seat nobody runs the day the pin moves.
council_fm() {
  # council_fm <file> <key> — one frontmatter value, trimmed and unquoted.
  [ -f "$1" ] || return 0
  sed -n "2,/^---/{s/^$2:[[:space:]]*//p;}" "$1" 2>/dev/null | head -n 1 \
    | tr -d '\r"'"'" | sed -e 's/[[:space:]]*$//'
}
council_agent_file="$SCRIPT_DIR/../agents/council-fable.md"
council_seat_model="$(council_fm "$council_agent_file" model)"
council_seat_effort="$(council_fm "$council_agent_file" effort)"
council_seat_xhigh="$(council_fm "$SCRIPT_DIR/../agents/council-fable-xhigh.md" effort)"
council_seat_high="$(council_fm "$SCRIPT_DIR/../agents/council-fable-high.md" effort)"
info "council:     model=${TANDEM_COUNCIL_MODEL:-$(tandem_default_model council)} effort=per profile (exploratorio=high estandar=xhigh critico=max) sandbox=read-only (pinned) · claude seat=${council_seat_model:-?}/${council_seat_high:-?},${council_seat_xhigh:-?},${council_seat_effort:-?} (agents/council-fable{-high,-xhigh,}.md)"
case "${TANDEM_COUNCIL_EFFORT+set}" in
  set) warn "TANDEM_COUNCIL_EFFORT='$TANDEM_COUNCIL_EFFORT' is set — the council preflight FAILs on it (the effort profile decides Astra's effort)" ;;
esac
# Default only when UNSET: a set-but-empty selector is a config error, not opus.
implementer="${TANDEM_IMPLEMENTER-opus}"
case "$implementer" in
  "")
    bad "TANDEM_IMPLEMENTER is set but empty — expected opus or sol"
    ;;
  opus)
    info "implementer: opus — Claude Opus 5 subagent (default; harness tool allowlist, Bash has no OS sandbox)"
    if [ "${TANDEM_CRITICAL:-0}" = "1" ]; then
      info "TANDEM_CRITICAL=1 (agent type tandem:implementer-critical, frontmatter effort=xhigh; review remains mandatory)"
      # Mirror of tandem:implement's gate 3. CLAUDE_CODE_EFFORT_LEVEL takes
      # precedence over the agent type's frontmatter effort, so a defined value
      # other than xhigh means the attempt runs as "critical" at a degraded
      # effort — announced here instead of discovered never.
      case "${CLAUDE_CODE_EFFORT_LEVEL+set}" in
        set)
          if [ "$CLAUDE_CODE_EFFORT_LEVEL" = "xhigh" ]; then
            ok "CLAUDE_CODE_EFFORT_LEVEL=xhigh (agrees with the critical agent type's effort)"
          else
            bad "CLAUDE_CODE_EFFORT_LEVEL='$CLAUDE_CODE_EFFORT_LEVEL' overrides the critical agent type's frontmatter effort: xhigh — the attempt would run as critical at a degraded effort; tandem:implement's preflight will STOP the run"
            info "fix, any of: unset CLAUDE_CODE_EFFORT_LEVEL · set it to exactly xhigh · run with TANDEM_IMPLEMENTER=sol"
          fi
          ;;
      esac
      # Version gate: without it the whole guarantee would be false on installs
      # between 2.1.78 (frontmatter effort) and 2.1.111 (the value xhigh).
      # Only under CRITICAL + opus: nobody else pays for this check.
      claude_raw=""
      claude_ver=""
      if command -v claude >/dev/null 2>&1; then
        claude_raw="$(claude --version 2>/dev/null)" || claude_raw=""
        claude_ver="$(claude_dotted "$claude_raw")" || claude_ver=""
      fi
      if [ -z "$claude_ver" ]; then
        bad "Claude Code version is undeterminable (no 'claude' in PATH, or 'claude --version' did not print a strict N.N.N dotted version) — the critical agent type's effort xhigh needs Claude Code >= $CRITICAL_MIN_CLAUDE and cannot be confirmed here"
        info "fix, any of: install/repair the claude CLI so 'claude --version' answers · update Claude Code · run with TANDEM_IMPLEMENTER=sol · drop TANDEM_CRITICAL"
      elif version_ge "$claude_ver" "$CRITICAL_MIN_CLAUDE"; then
        ok "Claude Code $claude_ver >= $CRITICAL_MIN_CLAUDE (the critical agent type's effort xhigh is supported)"
      else
        bad "Claude Code $claude_ver < $CRITICAL_MIN_CLAUDE — the frontmatter effort field is accepted but the VALUE xhigh is not, so the critical agent type would run at the default effort"
        info "fix, any of: update Claude Code · run with TANDEM_IMPLEMENTER=sol · drop TANDEM_CRITICAL"
      fi
    else
      info "TANDEM_CRITICAL=0 (1 selects the tandem:implementer-critical agent type, frontmatter effort=xhigh; review remains mandatory)"
    fi
    # CLAUDE_CODE_SUBAGENT_MODEL takes precedence over the agent type's
    # `model: opus`, so any other value silently swaps the implementer's model.
    # tandem:implement's preflight is fail-closed about it and STOPS the run —
    # discovering that mid-pipeline is exactly what this line prevents. Under
    # `sol` the check does not apply: that transport uses no subagent.
    case "${CLAUDE_CODE_SUBAGENT_MODEL+set}" in
      set)
        if [ "$CLAUDE_CODE_SUBAGENT_MODEL" = "opus" ]; then
          ok "CLAUDE_CODE_SUBAGENT_MODEL=opus (agrees with the implementer subagent)"
        else
          bad "CLAUDE_CODE_SUBAGENT_MODEL='$CLAUDE_CODE_SUBAGENT_MODEL' overrides the implementer subagent's model: opus — tandem:implement's preflight will STOP the run"
          info "fix, any of: unset CLAUDE_CODE_SUBAGENT_MODEL · set it to exactly opus · run with TANDEM_IMPLEMENTER=sol"
        fi
        ;;
    esac
    ;;
  sol)
    if [ "${TANDEM_CRITICAL:-0}" = "1" ]; then
      impl_effort="${TANDEM_IMPLEMENT_EFFORT:-xhigh}"
    else
      impl_effort="${TANDEM_IMPLEMENT_EFFORT:-high}"
    fi
    info "implementer: sol — Codex CLI transport"
    info "implement:   model=${TANDEM_IMPLEMENT_MODEL:-$(tandem_default_model implement)} effort=$impl_effort sandbox=workspace-write (pinned)"
    # EFFECTIVE effort, never a promise: TANDEM_IMPLEMENT_EFFORT wins over
    # CRITICAL, so announcing "raises to xhigh" while the run will spend `low`
    # is propaganda, not diagnosis.
    if [ -n "${TANDEM_IMPLEMENT_EFFORT:-}" ]; then
      info "TANDEM_CRITICAL=${TANDEM_CRITICAL:-0}, but TANDEM_IMPLEMENT_EFFORT takes precedence — this run implements at effort $impl_effort"
    elif [ "${TANDEM_CRITICAL:-0}" = "1" ]; then
      info "TANDEM_CRITICAL=1 — Sol implements at effort xhigh (effective)"
    else
      info "TANDEM_CRITICAL=0 (1 raises Sol implementation effort to xhigh)"
    fi
    ;;
  *)
    bad "TANDEM_IMPLEMENTER=$implementer is invalid — expected opus or sol"
    ;;
esac
info "image:       model=${TANDEM_IMAGE_MODEL:-$(tandem_default_model image)} effort=${TANDEM_IMAGE_EFFORT:-high} sandbox=workspace-write (pinned) · agy=${TANDEM_IMAGE_AGY_MODEL:-$(tandem_default_model image-antigravity)}/${TANDEM_IMAGE_AGY_EFFORT:-high} (Nano Banana 3)"
case "${TANDEM_WEB_SEARCH+set}" in
  set)
    case "$TANDEM_WEB_SEARCH" in
      off)
        info "web_search:  write seats=off (pinned always) · read-only seats=off (TANDEM_WEB_SEARCH=off)"
        ;;
      on)
        info "web_search:  write seats=off (pinned always) · read-only seats=on (TANDEM_WEB_SEARCH=on)"
        ;;
      *)
        bad "TANDEM_WEB_SEARCH='$TANDEM_WEB_SEARCH' is invalid — every wrapper would exit 64 (expected: off or on)"
        ;;
    esac
    ;;
  *)
    info "web_search:  write seats=off (pinned always) · read-only seats=on (default; TANDEM_WEB_SEARCH=off closes them)"
    ;;
esac
# The swarm semaphore's dials are VALIDATED here, not merely displayed: a bad
# value makes EVERY seat of a run die with a usage error, and discovering that
# one seat at a time is exactly what a preflight exists to prevent. Same rules
# as codex-swarm.sh — expanded without `:` so set-but-empty is a config error,
# and normalized with 10# because `08`/`09` are not octal to anyone but bash.
ultra_conc="${TANDEM_ULTRA_CONCURRENCY-4}"
ultra_slot_timeout="${TANDEM_ULTRA_SLOT_TIMEOUT-1800}"
ultra_dial_ok() {
  # ultra_dial_ok <value> — true when it is a positive decimal integer.
  case "$1" in
    '' | *[!0-9]*) return 1 ;;
  esac
  [ "$((10#$1))" -ge 1 ] || return 1
  return 0
}
if ultra_dial_ok "$ultra_conc"; then
  ultra_conc="$((10#$ultra_conc))"
else
  bad "TANDEM_ULTRA_CONCURRENCY='$ultra_conc' is not a positive integer — every swarm seat would exit 64"
fi
if ultra_dial_ok "$ultra_slot_timeout"; then
  ultra_slot_timeout="$((10#$ultra_slot_timeout))"
else
  bad "TANDEM_ULTRA_SLOT_TIMEOUT='$ultra_slot_timeout' is not a positive integer — every swarm seat would exit 64"
fi
info "ultra seats: judge=${TANDEM_ULTRA_JUDGE_MODEL:-$(tandem_default_model ultra-judge)}/${TANDEM_ULTRA_JUDGE_EFFORT:-xhigh} worker=${TANDEM_ULTRA_WORKER_MODEL:-$(tandem_default_model ultra-worker)}/${TANDEM_ULTRA_WORKER_EFFORT:-high} scout=${TANDEM_ULTRA_SCOUT_MODEL:-$(tandem_default_model ultra-scout)}/${TANDEM_ULTRA_SCOUT_EFFORT:-high} sandbox=read-only (pinned) concurrency=$ultra_conc slot_timeout=${ultra_slot_timeout}s"
info "TANDEM_AUTONOMOUS=${TANDEM_AUTONOMOUS:-0} (1 replaces human gates with APPROVED+green-gate policy; commits stay on the tandem branch, never push/merge)"
if [ "${TANDEM_AUTONOMOUS:-0}" = "1" ] && [ -z "${TANDEM_PROMOTE_REVIEWS:-}" ]; then
  bad "TANDEM_AUTONOMOUS=1 but TANDEM_PROMOTE_REVIEWS is unset — autonomous runs must not ask mid-run; set it to 0 or 1"
fi

# --- autonomous preflight (--autonomous only) --------------------------------
# Deliberately independent from tandem:run's own fail-fast checks: this is a
# cold, optional answer to "is this session ready?", not a replacement gate.
if [ "$AUTONOMOUS" -eq 1 ]; then
  printf '\nautonomous preflight (--autonomous):\n'

  # The global check above is intentionally left at its existing contract
  # (active autonomous + unset only). The cold preflight is the strict check:
  # it applies before TANDEM_AUTONOMOUS is enabled and accepts only {0,1}.
  case "${TANDEM_PROMOTE_REVIEWS+set}" in
    set)
      case "$TANDEM_PROMOTE_REVIEWS" in
        1) ok "TANDEM_PROMOTE_REVIEWS=1 — review record always written" ;;
        0) ok "TANDEM_PROMOTE_REVIEWS=0 — review record never written" ;;
        *) bad "TANDEM_PROMOTE_REVIEWS='$TANDEM_PROMOTE_REVIEWS' is invalid — autonomous runs must not ask mid-run; set it to 0 or 1" ;;
      esac
      ;;
    *)
      bad "TANDEM_PROMOTE_REVIEWS is unset — autonomous runs must not ask mid-run; set it to 0 or 1"
      ;;
  esac

  autonomous_root="${CLAUDE_PROJECT_DIR:-$PWD}"
  autonomous_root_physical=""
  if [ -d "$autonomous_root" ]; then
    autonomous_root_physical="$(CDPATH='' cd -- "$autonomous_root" 2>/dev/null && pwd -P)" || autonomous_root_physical=""
  fi

  # A clean status without HEAD is vacuous: plan-approve.sh will require HEAD
  # after the plan phase has already spent its turns. Certify both conditions,
  # anchored to the project the run will use rather than the caller's cwd.
  if ! command -v git >/dev/null 2>&1; then
    bad "autonomous tree: git is not available — cannot verify HEAD or cleanliness"
  elif [ -z "$autonomous_root_physical" ]; then
    bad "autonomous tree: project directory '$autonomous_root' does not exist or cannot be resolved"
  elif autonomous_inside="$(git -C "$autonomous_root" rev-parse --is-inside-work-tree 2>/dev/null)" \
    && [ "$autonomous_inside" = "true" ]; then
    autonomous_has_head=0
    if git -C "$autonomous_root" rev-parse --verify HEAD >/dev/null 2>&1; then
      autonomous_has_head=1
    else
      bad "autonomous tree: HEAD is missing in '$autonomous_root' — an unborn repository cannot launch the run"
    fi

    autonomous_status=""
    if autonomous_status="$(git -C "$autonomous_root" status --porcelain 2>/dev/null)"; then
      if [ -n "$autonomous_status" ]; then
        autonomous_dirty_count=0
        while IFS= read -r autonomous_entry; do
          [ -n "$autonomous_entry" ] || continue
          autonomous_dirty_count=$((autonomous_dirty_count + 1))
        done <<<"$autonomous_status"
        bad "autonomous tree: $autonomous_dirty_count uncommitted entr$( [ "$autonomous_dirty_count" -eq 1 ] && printf 'y' || printf 'ies' ) in '$autonomous_root' — commit or stash before launching"
      elif [ "$autonomous_has_head" -eq 1 ]; then
        ok "autonomous tree=clean — HEAD present in $autonomous_root"
      fi
    else
      bad "autonomous tree: git status failed in '$autonomous_root' — cleanliness cannot be verified"
    fi
  else
    bad "autonomous tree: '$autonomous_root' is not a git repository"
  fi

  case "$implementer" in
    opus | sol) ok "implementer=$implementer" ;;
    *) bad "implementer=$implementer — invalid (expected opus or sol; see model policy above)" ;;
  esac
  if [ "${TANDEM_CRITICAL:-0}" = "1" ]; then
    ok "critical=1"
  else
    ok "critical=0"
  fi

  case "${TANDEM_WORKTREE+set}" in
    set)
      if [ "$TANDEM_WORKTREE" = "1" ]; then
        ok "worktree=worktree"
      else
        bad "TANDEM_WORKTREE='$TANDEM_WORKTREE' is invalid — expected unset (in-place) or 1 (worktree)"
      fi
      ;;
    *) ok "worktree=in-place" ;;
  esac

  case "${TANDEM_WEB_SEARCH+set}" in
    set)
      case "$TANDEM_WEB_SEARCH" in
        off) ok "web_search=off" ;;
        on) ok "web_search=on" ;;
        *) bad "web_search=$TANDEM_WEB_SEARCH — invalid (expected default, off or on; see model policy above)" ;;
      esac
      ;;
    *) ok "web_search=default" ;;
  esac

  case "${TANDEM_TRANSPORT+set}" in
    set)
      if [ "$TANDEM_TRANSPORT" = "exec" ]; then
        ok "transport=exec"
      else
        bad "TANDEM_TRANSPORT='$TANDEM_TRANSPORT' would make the autonomous plan review exit 64 on its first launch — unset it or set it to exec"
      fi
      ;;
    *) ok "transport=exec (default)" ;;
  esac

  case "${TANDEM_AUTONOMOUS+set}" in
    set)
      case "$TANDEM_AUTONOMOUS" in
        0) ok "autonomous=ready (not enabled — export TANDEM_AUTONOMOUS=1 to launch unattended)" ;;
        1) ok "autonomous=1 (active — unattended policy enabled)" ;;
        *) bad "TANDEM_AUTONOMOUS='$TANDEM_AUTONOMOUS' is invalid — expected unset, 0 or 1; another value would launch interactively" ;;
      esac
      ;;
    *) ok "autonomous=ready (not enabled — export TANDEM_AUTONOMOUS=1 to launch unattended)" ;;
  esac

  case "${TANDEM_EXEC_TIMEOUT_SECONDS+set}" in
    set)
      if ultra_dial_ok "$TANDEM_EXEC_TIMEOUT_SECONDS"; then
        ok "TANDEM_EXEC_TIMEOUT_SECONDS=$TANDEM_EXEC_TIMEOUT_SECONDS"
      else
        bad "TANDEM_EXEC_TIMEOUT_SECONDS='$TANDEM_EXEC_TIMEOUT_SECONDS' is invalid — expected a positive decimal integer; the first launch would exit 64"
      fi
      ;;
    *) ok "TANDEM_EXEC_TIMEOUT_SECONDS=role defaults" ;;
  esac

  case "${TANDEM_TURN_EFFORT+set}" in
    set)
      case "$TANDEM_TURN_EFFORT" in
        minimal | low | medium | high | xhigh | max | ultra)
          bad "TANDEM_TURN_EFFORT='$TANDEM_TURN_EFFORT' must be unset — valid values are ephemeral per invocation; a global export would degrade substantive round 2+ resumes"
          ;;
        *)
          bad "TANDEM_TURN_EFFORT='$TANDEM_TURN_EFFORT' must be unset — this invalid value would make every round 2+ resume exit 64"
          ;;
      esac
      ;;
    *) ok "TANDEM_TURN_EFFORT=unset (substantive resumes keep the role effort)" ;;
  esac

  case "${TANDEM_CODEX_CWD+set}" in
    set)
      if [ -z "$TANDEM_CODEX_CWD" ]; then
        bad "TANDEM_CODEX_CWD='' is invalid — the first wrapper launch would exit 64"
      elif [ ! -d "$TANDEM_CODEX_CWD" ]; then
        bad "TANDEM_CODEX_CWD='$TANDEM_CODEX_CWD' is not an existing directory — the first wrapper launch would exit 64"
      else
        autonomous_codex_cwd_physical="$(CDPATH='' cd -- "$TANDEM_CODEX_CWD" 2>/dev/null && pwd -P)" || autonomous_codex_cwd_physical=""
        # This physical equivalence is the autonomous preflight's own rule.
        # codex_cwd_validate intentionally passes the literal path through and
        # does not normalize it; string equality here would reject safe symlinks.
        if [ -n "$autonomous_root_physical" ] \
          && [ "$autonomous_codex_cwd_physical" = "$autonomous_root_physical" ]; then
          ok "TANDEM_CODEX_CWD=$TANDEM_CODEX_CWD — resolves to the project root"
        else
          bad "TANDEM_CODEX_CWD='$TANDEM_CODEX_CWD' resolves outside the project root — the plan reviewer would inspect a different repository"
        fi
      fi
      ;;
    *) ok "TANDEM_CODEX_CWD=unset (launch skills pin it inline)" ;;
  esac

  # Always a WARN, never an ok: this session layer is invisible to tandem.
  warn "permission prompts for this Claude Code session cannot be inspected or changed by tandem"
  info "before launching unattended, configure the session permissions for every command the run will use"
  info "use /permissions or settings to allowlist them so no prompt waits for a human"
fi

# --- model smoke (--smoke only) ----------------------------------------------
# "Is this model name still a model?" — asked with the cheapest possible real
# turn, one per UNIQUE configured model. It is NOT a pipeline test: no
# codex-start.sh, no threads, nothing under .tandem/ (a phantom thread here
# would show up in codex-show/codex-reset forever). The isolation is total
# because a turn that only has to answer "OK" needs no context at all:
# --ephemeral (no orphan session files), a private temp working root, the
# wrappers' full pin block from _pins.sh and no web search.

SMOKE_MODELS=()

# smoke_add <model> — appends unless already present (bash 3.2: no associative
# arrays). Deduplication is the point: with the default policy five roles name
# three distinct models, and the user pays per model, not per role.
smoke_add() {
  local m="$1" x
  [ -n "$m" ] || return 0
  for x in ${SMOKE_MODELS[@]+"${SMOKE_MODELS[@]}"}; do
    [ "$x" = "$m" ] && return 0
  done
  SMOKE_MODELS+=("$m")
  return 0
}

# smoke_watchdog <pid> <seconds> <marker> <group> — kills a turn that never
# answers, taking the whole process group down when the turn leads one (same
# pattern as tests/run.sh). Touches <marker> so the caller can tell a timeout
# apart from an exit code.
smoke_watchdog() {
  local pid="$1" secs="$2" marker="$3" group="$4" i=0
  while [ "$i" -lt "$secs" ]; do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 1
    i=$((i + 1))
  done
  kill -0 "$pid" 2>/dev/null || return 0
  : >"$marker"
  if [ "$group" = "1" ]; then
    kill -TERM -- -"$pid" 2>/dev/null
    sleep 2
    kill -KILL -- -"$pid" 2>/dev/null
  else
    kill -TERM "$pid" 2>/dev/null
    sleep 2
    kill -KILL "$pid" 2>/dev/null
  fi
  return 0
}

# smoke_run_one <model> — ONE real turn. Sets SMOKE_RC and SMOKE_TIMEDOUT and
# leaves the reply in $SMOKE_REPLY, the stderr in $SMOKE_ERR. No effort override
# on purpose: `minimal` is not supported by the default models, and forcing an
# effort could report a healthy model as retired — the exact false negative the
# smoke exists to prevent. Every model runs at its own deterministic default
# (the user's config is ignored anyway).
# The group of the turn currently in flight, for the signal cleanup: an
# interrupted doctor must never orphan the isolated codex group it started.
SMOKE_ACTIVE_PID=0
SMOKE_ACTIVE_GROUP=0

smoke_cleanup() {
  local pid="${SMOKE_ACTIVE_PID:-0}" group="${SMOKE_ACTIVE_GROUP:-0}"
  if [ "$pid" -gt 0 ]; then
    # The GROUP is what must die, checked independently of the leader: during
    # the watchdog's TERM->KILL grace the leader is often already gone while a
    # TERM-resistant descendant keeps the group alive — gating the group kill
    # on leader liveness would orphan exactly that descendant.
    if [ "$group" = "1" ] && kill -0 -- -"$pid" 2>/dev/null; then
      kill -TERM -- -"$pid" 2>/dev/null
      sleep 1
      kill -KILL -- -"$pid" 2>/dev/null
    elif kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null
      sleep 1
      kill -KILL "$pid" 2>/dev/null
    fi
  fi
  SMOKE_ACTIVE_PID=0
  [ -n "${SMOKE_TMP:-}" ] && rm -rf "$SMOKE_TMP" 2>/dev/null
  return 0
}

smoke_run_one() {
  local model="$1" pid wd group=0
  # Pre-delete like the wrappers do: a stale reply from the previous model must
  # never be read as this one's answer.
  rm -f "$SMOKE_REPLY" "$SMOKE_MARK"
  : >"$SMOKE_ERR"
  # Job control only around the fork, so the turn leads its OWN process group
  # and the watchdog cannot take this script down with it.
  # With TANDEM_WEB_SEARCH=off CODEX_PINS already carries the same literal as
  # the explicit pin below; the duplicate is harmless (last wins, identical
  # value) and keeps every smoke seat capability-free in every environment.
  set -m
  codex exec \
    --skip-git-repo-check --color never \
    --model "$model" \
    --sandbox "$CODEX_SANDBOX" \
    "${CODEX_PINS[@]}" \
    -c web_search=disabled \
    --ephemeral \
    --output-last-message "$SMOKE_REPLY" \
    - <"$SMOKE_PROMPT" >/dev/null 2>"$SMOKE_ERR" &
  pid=$!
  set +m
  if kill -0 -- -"$pid" 2>/dev/null; then group=1; fi
  SMOKE_ACTIVE_PID="$pid"
  SMOKE_ACTIVE_GROUP="$group"
  smoke_watchdog "$pid" "$SMOKE_TIMEOUT" "$SMOKE_MARK" "$group" &
  wd=$!
  SMOKE_RC=0
  # 2>/dev/null on `wait` itself: when the watchdog kills the group, bash would
  # otherwise print its own "Terminated: 15 <the whole command line>" job notice
  # into the middle of the diagnosis. The exit code still arrives, and the FAIL
  # line below says what happened in one readable sentence.
  wait "$pid" 2>/dev/null || SMOKE_RC=$?
  if [ -f "$SMOKE_MARK" ]; then
    # The watchdog fired: let it FINISH its TERM→KILL sequence. Killing it the
    # moment the group leader dies on TERM would skip the KILL that reaps
    # TERM-resistant descendants, and those would outlive the diagnosis.
    wait "$wd" 2>/dev/null
  else
    kill "$wd" 2>/dev/null
    wait "$wd" 2>/dev/null
  fi
  SMOKE_ACTIVE_PID=0
  SMOKE_TIMEDOUT=0
  [ -f "$SMOKE_MARK" ] && SMOKE_TIMEDOUT=1
  return 0
}

# smoke_model_error <stderr-file> — true only for model-not-available SEMANTICS.
# Never the mere presence of the model name: auth, quota and network errors
# quote it too, and calling those "the model is gone" would send the user
# chasing a deprecation that never happened.
smoke_model_error() {
  LC_ALL=C grep -E -i -q \
    -e 'model[^[:cntrl:]]{0,60}(not found|not_found|unknown|unsupported|not supported|does not exist|no longer|deprecated|retired|unavailable|not available|no access)' \
    -e '(unknown|unsupported|unrecognized|invalid|deprecated|retired) model' \
    -e 'model_not_found' \
    "$1" 2>/dev/null
}

smoke_show_stderr() {
  local l
  tail -n 5 "$1" 2>/dev/null | while IFS= read -r l; do
    [ -n "$l" ] || continue
    info "stderr: $l"
  done
  return 0
}

# smoke_report <model> — reads the outcome of the last smoke_run_one.
smoke_report() {
  local model="$1"
  if [ "$SMOKE_TIMEDOUT" = "1" ]; then
    bad "model $model: no reply within ${SMOKE_TIMEOUT}s — turn killed (NOT a model-availability failure)"
    info "action: check connectivity and 'codex login'; raise TANDEM_DOCTOR_SMOKE_TIMEOUT_SECONDS if the model is simply slow"
  elif [ "$SMOKE_RC" -eq 0 ] && [ -s "$SMOKE_REPLY" ]; then
    ok "model $model answers"
  elif smoke_model_error "$SMOKE_ERR"; then
    bad "model $model is not available — the CLI/API rejected the model NAME itself (renamed, retired or not enabled for this account)"
    info "action: point the matching TANDEM_*_MODEL override at a supported model, or update the Codex CLI"
    smoke_show_stderr "$SMOKE_ERR"
  else
    bad "model $model: the turn failed (exit $SMOKE_RC) — NOT a model-availability failure (auth, network or quota)"
    info "action: re-run 'codex login', check connectivity, then repeat --smoke"
    smoke_show_stderr "$SMOKE_ERR"
  fi
  return 0
}

if [ "$SMOKE" -eq 1 ]; then
  printf '\nmodel smoke (--smoke):\n'

  smoke_add "${TANDEM_REVIEW_MODEL:-$(tandem_default_model review)}"
  # implement only under sol: the opus transport spends no codex turn at all, so
  # smoking its model would verify a name this run never launches.
  if [ "$implementer" = "sol" ]; then
    smoke_add "${TANDEM_IMPLEMENT_MODEL:-$(tandem_default_model implement)}"
  fi
  smoke_add "${TANDEM_IMAGE_MODEL:-$(tandem_default_model image)}"
  smoke_add "${TANDEM_ULTRA_JUDGE_MODEL:-$(tandem_default_model ultra-judge)}"
  smoke_add "${TANDEM_ULTRA_WORKER_MODEL:-$(tandem_default_model ultra-worker)}"
  smoke_add "${TANDEM_ULTRA_SCOUT_MODEL:-$(tandem_default_model ultra-scout)}"
  # Last on purpose: with the default policy the council's Codex seat IS Astra,
  # already in the set, so it costs no extra turn — and appending it here keeps
  # the order of every other model's turn exactly where it was.
  smoke_add "${TANDEM_COUNCIL_MODEL:-$(tandem_default_model council)}"

  # The cost warning comes BEFORE anything is launched — the user must be able
  # to read what this is about to spend even if the first turn hangs.
  info "about to spend ${#SMOKE_MODELS[@]} REAL codex turns — one per unique configured model: ${SMOKE_MODELS[*]}"
  info "each turn: --ephemeral, private temp working root, no web search, no effort override, ${SMOKE_TIMEOUT}s watchdog"

  smoke_ready=1
  if ! command -v codex >/dev/null 2>&1; then
    bad "smoke not run: codex CLI not found in PATH"
    smoke_ready=0
  else
    # Capability probe, never a pipeline: `--help | grep -q` would make grep
    # close the pipe early, and pipefail would then read SIGPIPE as "the flag is
    # missing" and skip the smoke on a perfectly capable CLI. The exit status
    # counts too: help text scraped out of a FAILED probe proves nothing, and
    # launching real turns on unproven capability is exactly what the probe
    # exists to prevent.
    smoke_help_rc=0
    smoke_help="$(codex exec --help 2>/dev/null)" || smoke_help_rc=$?
    if [ "$smoke_help_rc" -ne 0 ]; then
      bad "smoke not run: 'codex exec --help' failed (rc $smoke_help_rc) — cannot verify --ephemeral support"
      info "nothing was launched; repair the CLI first: npm install -g @openai/codex@latest"
      smoke_ready=0
    else
      case "$smoke_help" in
        *--ephemeral*) : ;;
        *)
          bad "smoke not run: this codex CLI has no 'exec --ephemeral' flag"
          info "a diagnostic turn must not leave orphan session files behind, so nothing was launched"
          info "upgrade: npm install -g @openai/codex@latest"
          smoke_ready=0
          ;;
      esac
    fi
  fi

  if [ "$smoke_ready" -eq 1 ]; then
    SMOKE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/tandem-smoke.XXXXXX" 2>/dev/null)"
    if [ -z "${SMOKE_TMP:-}" ] || [ ! -d "$SMOKE_TMP" ]; then
      bad "smoke not run: could not create a private temp directory under ${TMPDIR:-/tmp}"
      smoke_ready=0
    else
      # EXIT covers the normal path; INT/TERM cover an interrupted doctor —
      # both must reap the isolated codex group of the turn in flight, not just
      # the temp directory.
      trap 'smoke_cleanup' EXIT
      trap 'smoke_cleanup; exit 130' INT
      trap 'smoke_cleanup; exit 143' TERM
    fi
  fi

  if [ "$smoke_ready" -eq 1 ]; then
    SMOKE_CWD="$SMOKE_TMP/cwd"
    SMOKE_REPLY="$SMOKE_TMP/reply.txt"
    SMOKE_ERR="$SMOKE_TMP/stderr.txt"
    SMOKE_PROMPT="$SMOKE_TMP/prompt.txt"
    SMOKE_MARK="$SMOKE_TMP/timedout"
    mkdir -p "$SMOKE_CWD"
    printf 'Reply with exactly: OK\n' >"$SMOKE_PROMPT"

    # The ONE `--cd` comes from codex_pins (the CLI rejects two of them), so the
    # working root is fixed HERE, before the helper runs, and any inherited
    # TANDEM_CODEX_CWD — empty or not — is overwritten: the smoke never runs
    # over the user's repo.
    TANDEM_CODEX_CWD="$SMOKE_CWD"
    CODEX_SANDBOX="read-only"
    codex_pins

    for smoke_model in "${SMOKE_MODELS[@]}"; do
      smoke_run_one "$smoke_model"
      smoke_report "$smoke_model"
    done
  fi
fi

if [ "$fail" -ne 0 ]; then
  printf '\ntandem doctor: problems found — fix the FAIL lines above.\n'
  exit 1
fi
printf '\ntandem doctor: all good.\n'
