#!/bin/bash
# overlay/install.sh — install the pinned Server Auto Sleep core, then this overlay on top of it.
#
#   sudo overlay/install.sh            install or update
#   overlay/install.sh --root DIR      stage everything under DIR and start nothing
#
# It never creates the 'armed' file: a first install only logs what it would do, and an armed
# machine stays armed. Taking a check or hook out of the overlay does not remove the installed copy.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=""
case "${1:-}" in
  "") [ "$(id -u)" = 0 ] || { echo "overlay/install.sh: must run as root (try: sudo overlay/install.sh)" >&2; exit 1; } ;;
  --root) ROOT="${2:?--root needs a directory}"; ROOT="${ROOT%/}" ;;
  *) echo "usage: sudo overlay/install.sh [--root DIR]" >&2; exit 2 ;;
esac
ETC="$ROOT/etc/server-autosleep"

# 1. The pin. CORE_DIR may be relative to the overlay repository.
[ -f "$HERE/CORE" ] || { echo "overlay/install.sh: no overlay/CORE file (the pin): nothing changed" >&2; exit 1; }
CORE_DIR=$(sed -n 's/^CORE_DIR=//p' "$HERE/CORE")
CORE_REF=$(sed -n 's/^CORE_REF=//p' "$HERE/CORE")
CORE_DIR=$(cd "$HERE/.." && cd "$CORE_DIR" && pwd)
# sudo runs this as root, and git refuses another user's repository unless it is told that it is safe.
core_git() { git -c safe.directory="$CORE_DIR" -c safe.directory="$CORE_DIR/.git" -C "$CORE_DIR" "$@"; }
core_git cat-file -e "$CORE_REF^{commit}" 2>/dev/null \
  || { echo "overlay/install.sh: '$CORE_REF' is not a commit in $CORE_DIR: nothing changed" >&2; exit 1; }

# 2. Export exactly that commit, so uncommitted edits in the core checkout are never installed.
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
core_git archive "$CORE_REF" | tar -x -C "$TMP"

# 3. Settings: this overlay's config is the whole config file. The previous one is kept beside it.
#    It goes in before the core's installer, which leaves an existing config alone and adds NIC to it.
install -d -m 0755 "$ETC"
[ ! -f "$ETC/config" ] || cp -p "$ETC/config" "$ETC/config.previous"
install -m 0644 "$HERE/config" "$ETC/config"
"$TMP/install.sh" ${ROOT:+--root "$ROOT"}

# 4. Bundled add-ons, copied from the core that was just installed.
while read -r name; do
  case "$name" in ""|"#"*) continue ;; esac
  AUTOSLEEP_ADDONS_DIR="$ROOT/usr/local/lib/server-autosleep/addons" AUTOSLEEP_CONFIG_DIR="$ETC" \
    "$ROOT/usr/local/bin/autosleep-addon" enable "$name"
done < "$HERE/addons"

# 5. Your own checks and hooks. The daemon refuses links and files others can write, so these are copies.
for sub in checks.d hooks.d; do
  for f in "$HERE/$sub"/*; do
    [ -f "$f" ] || continue
    install -m 0755 "$f" "$ETC/$sub/"
    echo "  + $sub/$(basename "$f")"
  done
done
echo "$CORE_REF" > "$ROOT/usr/local/lib/server-autosleep/CORE_VERSION"
echo "DONE: core $CORE_REF plus this overlay$([ -z "$ROOT" ] || echo ", staged under $ROOT")."
