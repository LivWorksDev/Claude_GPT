#!/usr/bin/env bash
# tandem — discard all state for a target's Antigravity image thread.
# usage: agy-image-reset.sh <target>
# exit codes: 0 ok (also when there was nothing to reset) · 64 usage error

set -euo pipefail
SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
. "$SCRIPT_DIR/_common.sh"

[ $# -ge 1 ] || die "usage: agy-image-reset.sh <target>" 64
TARGET="$1"
ROLE="image"
state_init
STATE_DIR="$STATE_ROOT/state/image-antigravity"

KEY="$(target_key "$TARGET")"
[ -n "$KEY" ] || die "target produced an empty state key: '$TARGET'" 64

rm -f "$STATE_DIR/$KEY."*

HB="${HB_ROOT:-$STATE_ROOT}/state/current.json"
if [ -f "$HB" ] \
  && [ "$(jq -r '.role // ""' "$HB" 2>/dev/null)" = "image" ] \
  && [ "$(jq -r '.target // ""' "$HB" 2>/dev/null)" = "$TARGET" ]; then
  rm -f "$HB"
fi

printf 'tandem: Antigravity image state reset for "%s".\n' "$TARGET"
