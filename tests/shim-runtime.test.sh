#!/usr/bin/env bash
# The generated shim is what actually runs on every status line refresh, so it
# is EXECUTED here in all four resolution configurations. It must always exit 0:
# the plugin's cache path changes on every update and tandem may be uninstalled
# entirely, and neither may leave the user without a status line.
# shellcheck source=lib.sh
. "$TESTS_DIR/lib.sh"

# Install from a COPY of the plugin so the baked path can be deleted without
# touching the checkout.
PLUGIN="$SANDBOX/plugin"
mkdir -p "$PLUGIN"
cp -R "$REPO_ROOT/scripts" "$PLUGIN/scripts"

SHIM="$CLAUDE_CONFIG_DIR/tandem-statusline.sh"
run bash "$PLUGIN/scripts/statusline-install.sh" install
assert_rc 0 "install from the plugin copy"
assert_file_contains "$SHIM" "$PLUGIN/scripts/statusline.sh"

PAYLOAD="$(statusline_payload)"
render() {
  printf '%s' "$PAYLOAD" | bash "$SHIM" >"$OUT" 2>"$ERR"
  RC=$?
  assert_rc 0 "$1"
}

REG_DIR="$CLAUDE_CONFIG_DIR/plugins"
REG="$REG_DIR/installed_plugins.json"

# --- 1. TANDEM_STATUSLINE_SCRIPT wins over everything ------------------------
printf '#!/usr/bin/env bash\ncat >/dev/null\nprintf "OVERRIDE LINE\\n"\n' \
  >"$SANDBOX/override.sh"
export TANDEM_STATUSLINE_SCRIPT="$SANDBOX/override.sh"
render "env override"
assert_file_contains "$OUT" "OVERRIDE LINE"

# An override pointing at nothing falls through instead of dying.
export TANDEM_STATUSLINE_SCRIPT="$SANDBOX/absent.sh"
render "override pointing at a missing file"
assert_file_contains "$OUT" "◈ Claude Fable 5"
unset TANDEM_STATUSLINE_SCRIPT

# --- 2. the installed-plugins registry ---------------------------------------
INSTALLED="$SANDBOX/installed"
mkdir -p "$INSTALLED/scripts" "$REG_DIR"
printf '#!/usr/bin/env bash\ncat >/dev/null\nprintf "REGISTRY LINE\\n"\n' \
  >"$INSTALLED/scripts/statusline.sh"
jq -n --arg p "$INSTALLED" \
  '{plugins: {"other@market": [{installPath: "/nope"}],
              "tandem@market": [{installPath: $p}]}}' >"$REG"
render "registry"
assert_file_contains "$OUT" "REGISTRY LINE"

# A registry entry whose path no longer has the script is skipped, not trusted.
jq -n '{plugins: {"tandem@market": [{installPath: "/gone"}]}}' >"$REG"
render "stale registry entry"
assert_file_contains "$OUT" "◈ Claude Fable 5"

# Registry entries for other plugins are ignored.
jq -n --arg p "$INSTALLED" '{plugins: {"notandem@market": [{installPath: $p}]}}' >"$REG"
render "registry without a tandem entry"
assert_file_contains "$OUT" "◈ Claude Fable 5"

# A corrupt registry is survivable.
printf 'not json\n' >"$REG"
render "corrupt registry"
assert_file_contains "$OUT" "◈ Claude Fable 5"
rm -f "$REG"

# --- 3. BAKED: the path the installer ran from -------------------------------
render "baked path"
assert_file_contains "$OUT" "◈ Claude Fable 5"
assert_file_contains "$OUT" "ctx 42%"

# --- 4. nothing resolves -> the built-in minimal render ----------------------
rm -rf "$PLUGIN"
render "tandem uninstalled"
assert_file_contains "$OUT" "◈ Claude Fable 5 · ctx 42%"
assert_eq "1" "$(wc -l <"$OUT" | tr -d ' ')" "minimal render is one line"

# The minimal render also copes with a payload that has no context window…
printf '%s' "$(statusline_payload '.context_window=__DELETE__')" \
  | bash "$SHIM" >"$OUT" 2>"$ERR"
assert_rc 0 "minimal render without a context window"
assert_file_contains "$OUT" "◈ Claude Fable 5"
assert_not_contains "$OUT" "ctx"

# …and with no usable payload at all.
printf 'garbage' | bash "$SHIM" >"$OUT" 2>"$ERR"
assert_rc 0 "minimal render with garbage on stdin"
printf '' | bash "$SHIM" >"$OUT" 2>"$ERR"
assert_rc 0 "minimal render with empty stdin"

# --- 5. without jq the shim still exits 0 ------------------------------------
MINBIN="$(make_minbin)"
printf '%s' "$PAYLOAD" | env PATH="$MINBIN" bash "$SHIM" >"$OUT" 2>"$ERR"
assert_rc 0 "no jq, nothing to resolve"
assert_eq "0" "$(wc -c <"$OUT" | tr -d ' ')" "no jq means no output"

# --- 6. the resolution cache: no jq of its own on a warm refresh --------------
# A jq wrapper at the front of PATH logs every invocation, so "the shim ran no
# jq" is counted, not inferred. The fake plugin scripts below never call jq, so
# with them every logged jq is the shim's own resolution.
mkdir -p "$PLUGIN"
cp -R "$REPO_ROOT/scripts" "$PLUGIN/scripts"
run bash "$PLUGIN/scripts/statusline-install.sh" install
assert_rc 0 "reinstall for the cache cases"
CACHE="$CLAUDE_CONFIG_DIR/.tandem-statusline.path"
assert_no_file "$CACHE"

JQLOG="$SANDBOX/jq.log"
JQWRAP="$SANDBOX/jqwrap"
mkdir -p "$JQWRAP"
printf '#!/bin/sh\nprintf "jq\\n" >>"%s"\nexec "%s" "$@"\n' "$JQLOG" "$(command -v jq)" >"$JQWRAP/jq"
chmod +x "$JQWRAP/jq"

# crender <label> — render through the shim with the counting jq; JQ_RUNS is
# the number of jq invocations of THIS render.
crender() {
  : >"$JQLOG"
  printf '%s' "$PAYLOAD" | PATH="$JQWRAP:$PATH" bash "$SHIM" >"$OUT" 2>"$ERR"
  RC=$?
  assert_rc 0 "$1"
  JQ_RUNS="$(wc -l <"$JQLOG" | tr -d ' ')"
}

fake_plugin() {
  # fake_plugin <dir> <line> — an installed plugin whose statusline prints <line>.
  mkdir -p "$1/scripts"
  printf '#!/usr/bin/env bash\ncat >/dev/null\nprintf "%s\\n"\n' "$2" >"$1/scripts/statusline.sh"
}

V1="$SANDBOX/v1"
V2="$SANDBOX/v2"
fake_plugin "$V1" "V1 LINE"
fake_plugin "$V2" "V2 LINE"
mkdir -p "$REG_DIR"
jq -n --arg p "$V1" '{plugins: {"tandem@market": [{scope: "user", installPath: $p}]}}' >"$REG"

# Cold: one jq to resolve, and the cache is written.
crender "cold cache"
assert_file_contains "$OUT" "V1 LINE"
assert_eq "1" "$JQ_RUNS" "jq runs on a cold cache"
assert_file "$CACHE"
assert_eq "$V1/scripts/statusline.sh" "$(head -n 1 "$CACHE")" "cached target"

# Warm: no jq at all.
crender "warm cache"
assert_file_contains "$OUT" "V1 LINE"
assert_eq "0" "$JQ_RUNS" "jq runs on a warm cache"

# The registry rewritten with other content IN THE SAME SECOND (its old mtime
# copied back): validity is by content, so it re-resolves.
touch -r "$REG" "$SANDBOX/reg.stamp"
jq -n --arg p "$V2" '{plugins: {"tandem@market": [{scope: "user", installPath: $p}]}}' >"$REG"
touch -r "$SANDBOX/reg.stamp" "$REG"
crender "registry rewritten in the same second"
assert_file_contains "$OUT" "V2 LINE"
assert_eq "1" "$JQ_RUNS" "jq runs after the registry changed"
crender "warm again"
assert_eq "0" "$JQ_RUNS" "jq runs once warm again"

# The cached target disappears: the cache is not trusted, the registry is
# resolved again and, with its only entry dead, BAKED takes over.
rm -f "$V2/scripts/statusline.sh"
crender "dead cached path"
assert_file_contains "$OUT" "◈ Claude Fable 5"
assert_not_contains "$OUT" "V2 LINE"
assert_eq "@baked" "$(head -n 1 "$CACHE")" "cache after a dead path"
fake_plugin "$V2" "V2 LINE"

# The registry deleted: a cache that still names a live target is NOT used.
jq -n --arg p "$V1" '{plugins: {"tandem@market": [{scope: "user", installPath: $p}]}}' >"$REG"
crender "registry back"
assert_file_contains "$OUT" "V1 LINE"
rm -f "$REG"
crender "registry deleted"
assert_not_contains "$OUT" "V1 LINE"
assert_file_contains "$OUT" "◈ Claude Fable 5"

# --- 7. scope "user" first, then the rest in registry order -------------------
# The bug: a project-local install of an older version, listed first, painted
# every session of the account.
jq -n --arg old "$V1" --arg new "$V2" \
  '{plugins: {"tandem@local": [{scope: "local", installPath: $old}],
              "tandem@market": [{scope: "project", installPath: $old},
                                {scope: "user", installPath: $new}]}}' >"$REG"
crender "user scope preferred"
assert_file_contains "$OUT" "V2 LINE"
# Without a user entry, plain registry order.
jq -n --arg old "$V1" --arg new "$V2" \
  '{plugins: {"tandem@local": [{scope: "local", installPath: $old}],
              "tandem@market": [{scope: "project", installPath: $new}]}}' >"$REG"
crender "registry order without a user entry"
assert_file_contains "$OUT" "V1 LINE"
# A dead user entry falls through to the next candidate.
rm -rf "$V2"
jq -n --arg old "$V1" --arg new "$V2" \
  '{plugins: {"tandem@local": [{scope: "local", installPath: $old}],
              "tandem@market": [{scope: "user", installPath: $new}]}}' >"$REG"
crender "dead user entry"
assert_file_contains "$OUT" "V1 LINE"

# --- 8. a registry without tandem: the result is cached too -------------------
# With BAKED: `@baked`, and from then on the only jq is the status line's own.
jq -n '{plugins: {"other@market": [{scope: "user", installPath: "/nope"}]}}' >"$REG"
crender "no tandem entry, cold"
assert_file_contains "$OUT" "◈ Claude Fable 5"
assert_eq "@baked" "$(head -n 1 "$CACHE")" "cache without a tandem entry"
crender "no tandem entry, warm (BAKED)"
assert_file_contains "$OUT" "◈ Claude Fable 5"
assert_eq "1" "$JQ_RUNS" "jq runs with @baked warm (the status line's own)"

# BAKED disappears: @baked is no longer valid, it re-resolves to @none, and the
# minimal render's jq is then the only one.
rm -rf "$PLUGIN"
crender "BAKED gone"
assert_file_contains "$OUT" "◈ Claude Fable 5 · ctx 42%"
assert_eq "2" "$JQ_RUNS" "jq runs when BAKED disappears (resolve + minimal render)"
assert_eq "@none" "$(head -n 1 "$CACHE")" "cache once BAKED is gone"
crender "no tandem entry, warm (minimal render)"
assert_file_contains "$OUT" "◈ Claude Fable 5 · ctx 42%"
assert_eq "1" "$JQ_RUNS" "jq runs with @none warm (the minimal render's own)"

# --- 9. a fallback never outlives the script it replaced ----------------------
# The cache records the higher-priority candidates that were missing; when one
# comes back WITHOUT the registry changing, the cache stops being valid.
# BAKED returns under an unchanged registry: @none → BAKED again.
fake_plugin "$PLUGIN" "BAKED LINE"
crender "BAKED restored, registry unchanged"
assert_file_contains "$OUT" "BAKED LINE"
assert_eq "@baked" "$(head -n 1 "$CACHE")" "cache once BAKED is back"
crender "BAKED restored, warm"
assert_file_contains "$OUT" "BAKED LINE"
assert_eq "0" "$JQ_RUNS" "jq runs with @baked warm after a restore"

# A registry target that is missing at resolution time and returns later,
# again with the registry untouched: @baked → the registry target.
V3="$SANDBOX/v3"
jq -n --arg p "$V3" '{plugins: {"tandem@market": [{scope: "user", installPath: $p}]}}' >"$REG"
crender "registry target missing"
assert_file_contains "$OUT" "BAKED LINE"
assert_eq "@baked" "$(head -n 1 "$CACHE")" "cache while the registry target is missing"
fake_plugin "$V3" "V3 LINE"
crender "registry target restored, registry unchanged"
assert_file_contains "$OUT" "V3 LINE"
assert_eq "$V3/scripts/statusline.sh" "$(head -n 1 "$CACHE")" "cache once the target is back"

# A lower-priority target resolved while the user entry is missing: the user
# entry returning wins again.
V4="$SANDBOX/v4"
jq -n --arg u "$V4" --arg l "$V1" \
  '{plugins: {"tandem@market": [{scope: "local", installPath: $l},
                                {scope: "user", installPath: $u}]}}' >"$REG"
crender "user entry missing, local resolved"
assert_file_contains "$OUT" "V1 LINE"
fake_plugin "$V4" "V4 LINE"
crender "user entry restored"
assert_file_contains "$OUT" "V4 LINE"
