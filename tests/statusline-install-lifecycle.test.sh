#!/usr/bin/env bash
# statusline-install.sh writes into the USER's config, so every refusal has to
# be exact: it never clobbers a foreign statusLine without --force, and it never
# touches anything at all when settings.json is corrupt.
# shellcheck source=lib.sh
. "$TESTS_DIR/lib.sh"

SHIM="$CLAUDE_CONFIG_DIR/tandem-statusline.sh"
SETTINGS="$CLAUDE_CONFIG_DIR/settings.json"
BACKUP="$SETTINGS.tandem-backup"
INSTALL="$SCRIPTS/statusline-install.sh"

# --- status on a virgin config ----------------------------------------------
run bash "$INSTALL" status
assert_rc 0 "status, nothing installed"
assert_file_contains "$OUT" "shim:     not installed"
assert_file_contains "$OUT" "settings: no statusLine configured"
assert_file_contains "$OUT" "source:   $REPO_ROOT/scripts/statusline.sh"

# --- install ------------------------------------------------------------------
run bash "$INSTALL" install
assert_rc 0 "install"
assert_file "$SHIM"
[ -x "$SHIM" ] || fail "the shim is not executable"
assert_file_contains "$SHIM" "tandem status line shim"
assert_file_contains "$SHIM" "$REPO_ROOT/scripts/statusline.sh"
assert_json "$SETTINGS" '.statusLine.type == "command"'
assert_json "$SETTINGS" '.statusLine.command == "'"$SHIM"'"'
assert_json "$SETTINGS" '.statusLine.refreshInterval == 15'
assert_file "$BACKUP"
assert_file_contains "$OUT" "tandem: status line installed."
assert_file_contains "$OUT" "Restart Claude Code"

run bash "$INSTALL" status
assert_rc 0 "status after install"
assert_file_contains "$OUT" "shim:     present"
assert_file_contains "$OUT" "settings: statusLine -> tandem shim"

# --- reinstalling is idempotent and preserves unrelated settings -------------
jq '.model = "opus" + ""' "$SETTINGS" >"$SANDBOX/s.json" && mv "$SANDBOX/s.json" "$SETTINGS"
run bash "$INSTALL" install
assert_rc 0 "reinstall"
assert_json "$SETTINGS" '.statusLine.command == "'"$SHIM"'"'
assert_json "$SETTINGS" '.model == "opus"'

# --- an existing numeric refreshInterval is the user's choice: kept ----------
jq '.statusLine.refreshInterval = 7' "$SETTINGS" >"$SANDBOX/s.json" && mv "$SANDBOX/s.json" "$SETTINGS"
run bash "$INSTALL" install
assert_rc 0 "reinstall over an existing interval"
assert_json "$SETTINGS" '.statusLine.refreshInterval == 7'
run bash "$INSTALL" status
assert_file_contains "$OUT" "interval: 7"
# …but a non-numeric one is not an interval: it becomes 15.
jq '.statusLine.refreshInterval = "2"' "$SETTINGS" >"$SANDBOX/s.json" && mv "$SANDBOX/s.json" "$SETTINGS"
run bash "$INSTALL" install
assert_rc 0 "reinstall over a non-numeric interval"
assert_json "$SETTINGS" '.statusLine.refreshInterval == 15'

# --- install deletes the shim's resolution cache ------------------------------
printf '@none\n{}' >"$CLAUDE_CONFIG_DIR/.tandem-statusline.path"
run bash "$INSTALL" install
assert_rc 0 "reinstall with a resolution cache"
assert_no_file "$CLAUDE_CONFIG_DIR/.tandem-statusline.path"

# --- "ours" is strict: a command that merely MENTIONS tandem-statusline is foreign
jq '.statusLine = {type:"command", command:"/opt/x/tandem-statusline-wrapper.sh", refreshInterval: 5}' \
  "$SETTINGS" >"$SANDBOX/s.json" && mv "$SANDBOX/s.json" "$SETTINGS"
cp "$SETTINGS" "$SANDBOX/wrapper.before"
run bash "$INSTALL" install
assert_rc 2 "a foreign wrapper that mentions tandem-statusline"
assert_file_contains "$ERR" "already has a statusLine that is not tandem's"
if ! cmp -s "$SETTINGS" "$SANDBOX/wrapper.before"; then
  fail "settings.json was modified by a refused install (wrapper)"
fi
run bash "$INSTALL" status
assert_file_contains "$OUT" "statusLine present but NOT tandem's"
# --force replaces it, keeping its numeric interval.
run bash "$INSTALL" install --force
assert_rc 0 "install --force over the wrapper"
assert_json "$SETTINGS" '.statusLine.command == "'"$SHIM"'"'
assert_json "$SETTINGS" '.statusLine.refreshInterval == 5'

# --- a foreign statusLine is refused with exit 2 -----------------------------
jq '.statusLine = {type:"command", command:"/opt/other/line.sh"}' "$SETTINGS" \
  >"$SANDBOX/s.json" && mv "$SANDBOX/s.json" "$SETTINGS"
cp "$SETTINGS" "$SANDBOX/settings.before"
rm -f "$SHIM"

run bash "$INSTALL" install
assert_rc 2 "foreign statusLine"
assert_file_contains "$ERR" "already has a statusLine that is not tandem's"
assert_file_contains "$ERR" "re-run with --force to replace it"
assert_no_file "$SHIM"
if ! cmp -s "$SETTINGS" "$SANDBOX/settings.before"; then
  fail "settings.json was modified by a refused install"
fi

# --- --force replaces it and keeps a backup ----------------------------------
run bash "$INSTALL" install --force
assert_rc 0 "install --force"
assert_json "$SETTINGS" '.statusLine.command == "'"$SHIM"'"'
assert_file "$SHIM"
assert_json "$BACKUP" '.statusLine.command == "/opt/other/line.sh"'

# --- a corrupt settings.json changes NOTHING ---------------------------------
# Regression: write_shim used to run BEFORE the validation, so the shim was
# rewritten while the die() claimed "nothing was changed".
rm -f "$SHIM"
printf '{ this is not json\n' >"$SETTINGS"
cp "$SETTINGS" "$SANDBOX/corrupt.before"

run bash "$INSTALL" install
assert_rc 1 "corrupt settings"
assert_file_contains "$ERR" "is not valid JSON — fix it by hand first (nothing was changed)"
assert_no_file "$SHIM"
if ! cmp -s "$SETTINGS" "$SANDBOX/corrupt.before"; then
  fail "a corrupt settings.json was modified"
fi

# …and with --force too: --force is about foreign status lines, not about
# overwriting broken JSON.
run bash "$INSTALL" install --force
assert_rc 1 "corrupt settings with --force"
assert_no_file "$SHIM"
if ! cmp -s "$SETTINGS" "$SANDBOX/corrupt.before"; then
  fail "a corrupt settings.json was modified under --force"
fi

# --- uninstall ----------------------------------------------------------------
printf '{}\n' >"$SETTINGS"
run bash "$INSTALL" install
assert_rc 0 "reinstall over a clean settings"
run bash "$INSTALL" uninstall
assert_rc 0 "uninstall"
assert_no_file "$SHIM"
assert_json "$SETTINGS" 'has("statusLine") | not'
assert_file_contains "$OUT" "statusLine entry removed"
assert_file_contains "$OUT" "shim removed"

# Uninstalling twice is harmless.
run bash "$INSTALL" uninstall
assert_rc 0 "uninstall twice"
assert_file_contains "$OUT" "not tandem's — left untouched"

# A foreign statusLine is left alone by uninstall.
jq '.statusLine = {type:"command", command:"/opt/other/line.sh"}' "$SETTINGS" \
  >"$SANDBOX/s.json" && mv "$SANDBOX/s.json" "$SETTINGS"
run bash "$INSTALL" uninstall
assert_rc 0 "uninstall with a foreign statusLine"
assert_json "$SETTINGS" '.statusLine.command == "/opt/other/line.sh"'
run bash "$INSTALL" status
assert_file_contains "$OUT" "statusLine present but NOT tandem's"

# uninstall leaves the strict-foreign wrapper alone too.
jq '.statusLine = {type:"command", command:"/opt/x/tandem-statusline-wrapper.sh"}' "$SETTINGS" \
  >"$SANDBOX/s.json" && mv "$SANDBOX/s.json" "$SETTINGS"
run bash "$INSTALL" uninstall
assert_rc 0 "uninstall with a foreign wrapper"
assert_file_contains "$OUT" "not tandem's — left untouched"
assert_json "$SETTINGS" '.statusLine.command == "/opt/x/tandem-statusline-wrapper.sh"'

# --- upgrade: every account under $HOME, only the ones with OUR line ----------
# Four accounts — ours (an old shim, an old interval), foreign, without a status
# line, corrupt — plus $CLAUDE_CONFIG_DIR, which lives outside $HOME here and
# holds the foreign wrapper from above.
A_OURS="$HOME/.claude"
A_FOREIGN="$HOME/.claude-foreign"
A_NONE="$HOME/.claude-none"
A_CORRUPT="$HOME/.claude-corrupt"
mkdir -p "$A_OURS" "$A_FOREIGN" "$A_NONE" "$A_CORRUPT"
printf '#!/usr/bin/env bash\n# OLD SHIM\n' >"$A_OURS/tandem-statusline.sh"
printf '@none\n{}' >"$A_OURS/.tandem-statusline.path"
jq -n --arg c "$A_OURS/tandem-statusline.sh" \
  '{model: "opus", statusLine: {type: "command", command: $c, refreshInterval: 2}}' \
  >"$A_OURS/settings.json"
jq -n '{statusLine: {type: "command", command: "/opt/x/tandem-statusline-wrapper.sh"}}' \
  >"$A_FOREIGN/settings.json"
jq -n '{model: "sonnet"}' >"$A_NONE/settings.json"
printf '{ broken\n' >"$A_CORRUPT/settings.json"
for a in "$A_FOREIGN" "$A_NONE" "$A_CORRUPT"; do cp "$a/settings.json" "$a/settings.before"; done
cp "$SETTINGS" "$SANDBOX/config-dir.before"

run bash "$INSTALL" upgrade
assert_rc 0 "upgrade"
assert_file_contains "$OUT" "$A_OURS: actualizada"
assert_file_contains "$OUT" "$A_FOREIGN: ajena, no se toca"
assert_file_contains "$OUT" "$A_NONE: sin línea de estado"
assert_file_contains "$OUT" "$A_CORRUPT: settings.json corrupto, no se toca"
assert_file_contains "$OUT" "$CLAUDE_CONFIG_DIR: ajena, no se toca"
# Ours: a regenerated shim, its cache gone, the interval it already had kept,
# unrelated settings preserved and a backup taken.
assert_file_contains "$A_OURS/tandem-statusline.sh" "tandem status line shim"
assert_file_contains "$A_OURS/tandem-statusline.sh" "$REPO_ROOT/scripts/statusline.sh"
assert_not_contains "$A_OURS/tandem-statusline.sh" "OLD SHIM"
assert_no_file "$A_OURS/.tandem-statusline.path"
assert_json "$A_OURS/settings.json" '.statusLine.command == "'"$A_OURS/tandem-statusline.sh"'"'
assert_json "$A_OURS/settings.json" '.statusLine.refreshInterval == 2'
assert_json "$A_OURS/settings.json" '.model == "opus"'
assert_file "$A_OURS/settings.json.tandem-backup"
# The others: byte-for-byte untouched, and no shim planted in them.
for a in "$A_FOREIGN" "$A_NONE" "$A_CORRUPT"; do
  if ! cmp -s "$a/settings.json" "$a/settings.before"; then
    fail "upgrade modified $a/settings.json"
  fi
  assert_no_file "$a/tandem-statusline.sh"
done
if ! cmp -s "$SETTINGS" "$SANDBOX/config-dir.before"; then
  fail "upgrade modified the foreign \$CLAUDE_CONFIG_DIR settings"
fi

# --- upgrade: a failing account is reported, untouched, and does not stop the rest
# Failure injected into write_shim only (its `chmod +x`), for ONE account: the
# bug was that `upgrade_one … || …` ran with errexit ignored all the way down,
# so a failed shim still reached settings_set and printed "actualizada".
A_BROKEN="$HOME/.claude-broken"
# An account of ours that sorts AFTER the broken one: a failure must not end
# the loop before it is reached.
A_LATER="$HOME/.claude-zlater"
mkdir -p "$A_BROKEN" "$A_LATER" "$SANDBOX/failbin"
jq -n --arg c "$A_LATER/tandem-statusline.sh" \
  '{statusLine: {type: "command", command: $c}}' >"$A_LATER/settings.json"
printf '#!/usr/bin/env bash\n# OLD SHIM\n' >"$A_LATER/tandem-statusline.sh"
jq -n --arg c "$A_BROKEN/tandem-statusline.sh" \
  '{statusLine: {type: "command", command: $c, refreshInterval: 7}, keep: 1}' \
  >"$A_BROKEN/settings.json"
cp "$A_BROKEN/settings.json" "$SANDBOX/broken.before"
cat >"$SANDBOX/failbin/chmod" <<EOF
#!/bin/sh
case "\$*" in *"$A_BROKEN"*) exit 1 ;; esac
exec /bin/chmod "\$@"
EOF
/bin/chmod +x "$SANDBOX/failbin/chmod"
printf '#!/usr/bin/env bash\n# OLD SHIM\n' >"$A_OURS/tandem-statusline.sh"
PATH="$SANDBOX/failbin:$PATH" run bash "$INSTALL" upgrade
assert_rc 1 "upgrade with one failing account"
assert_file_contains "$ERR" "$A_BROKEN: ERROR al actualizar"
assert_not_contains "$OUT" "$A_BROKEN: actualizada"
if ! cmp -s "$A_BROKEN/settings.json" "$SANDBOX/broken.before"; then
  fail "a failed upgrade still rewrote $A_BROKEN/settings.json"
fi
assert_no_file "$A_BROKEN/settings.json.tandem-backup"
# The other account carried on.
assert_file_contains "$OUT" "$A_OURS: actualizada"
assert_not_contains "$A_OURS/tandem-statusline.sh" "OLD SHIM"
assert_file_contains "$OUT" "$A_LATER: actualizada"
assert_not_contains "$A_LATER/tandem-statusline.sh" "OLD SHIM"
assert_json "$A_LATER/settings.json" '.statusLine.refreshInterval == 15'
rm -rf "$A_BROKEN" "$A_LATER"

# --- usage ---------------------------------------------------------------------
# `--force` alone is not an action: it lands in $1 and must be rejected.
run bash "$INSTALL" --force
assert_rc 64 "--force alone"
assert_file_contains "$ERR" "usage: statusline-install.sh [install|uninstall|status] [--force]"

run bash "$INSTALL" reinstall
assert_rc 64 "unknown action"

# jq is a hard dependency here.
MINBIN="$(make_minbin)"
run env PATH="$MINBIN" bash "$INSTALL" status
assert_rc 3 "jq missing"
assert_file_contains "$ERR" "jq not found"
