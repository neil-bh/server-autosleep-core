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

CONF="$ETC/config"
stop() { echo "overlay/install.sh: $*: nothing changed" >&2; exit 1; }
nic_in() { [ ! -f "$1" ] || sed -nE "s/^[[:space:]]*NIC[[:space:]]*=[[:space:]]*[\"']?([^\"'#[:space:]]+).*/\1/p" "$1" | tail -n 1; }
keys_in() { sed -nE 's/^[[:space:]]*([A-Z0-9_]+)[[:space:]]*=.*/\1/p' "$1" | sort -u; }

# 1. The pin. CORE_DIR may be relative to the overlay repository.
[ -f "$HERE/CORE" ] || stop "no overlay/CORE file (the pin)"
CORE_DIR=$(sed -n 's/^CORE_DIR=//p' "$HERE/CORE")
CORE_REF=$(sed -n 's/^CORE_REF=//p' "$HERE/CORE")
CORE_DIR=$(cd "$HERE/.." && cd "$CORE_DIR" && pwd -P) || stop "cannot open CORE_DIR"
# sudo runs this as root, and git refuses another user's repository unless it is told that it is safe.
core_git() { git -c safe.directory="$CORE_DIR" -c safe.directory="$CORE_DIR/.git" -C "$CORE_DIR" "$@"; }
core_git cat-file -e "$CORE_REF^{commit}" || stop "cannot read commit '$CORE_REF' in $CORE_DIR"

# 2. Export exactly that commit, so uncommitted edits in the core checkout are never installed.
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/core"
core_git archive "$CORE_REF" | tar -x -C "$TMP/core"

# 3. Look at everything that could be wrong before anything is changed.
ADDONS=()
while read -r name _ || [ -n "$name" ]; do
  case "$name" in ""|"#"*) continue ;; esac
  [ -d "$TMP/core/addons/$name" ] || stop "overlay/addons names '$name', which is not a bundled add-on"
  ADDONS+=("$name")
done < "$HERE/addons"
# The wake-up card: the overlay's NIC, else the one already installed, else the core's installer picks.
OLD_NIC=$(nic_in "$CONF"); NIC=$(nic_in "$HERE/config")
cp "$HERE/config" "$TMP/config"
[ -z "$(tail -c 1 "$TMP/config")" ] || echo >> "$TMP/config"      # a last line with no newline
if [ -z "$NIC" ] && [ -n "$OLD_NIC" ]; then NIC="$OLD_NIC"; echo "NIC=$NIC" >> "$TMP/config"; fi
[ -z "$NIC" ] || [ -e "/sys/class/net/$NIC" ] || stop "no network interface named '$NIC'"
if [ -n "$OLD_NIC" ] && [ "$OLD_NIC" != "$NIC" ]; then
  echo "! the wake-up card changes from $OLD_NIC to $NIC: test a wake again before you rely on it"
fi

# 4. Settings: this overlay's config is the whole config file. An earlier one that differs is kept under a
#    dated name, and is put back if a later step fails. The file keeps its mode.
MODE=0644; HAD=0
if [ -f "$CONF" ]; then
  HAD=1; MODE=$(stat -c %a "$CONF"); cp -p "$CONF" "$TMP/config.before"
  if ! cmp -s "$CONF" "$TMP/config"; then
    KEPT="$CONF.$(date +%Y%m%d-%H%M%S)"
    cp -p --backup=numbered "$CONF" "$KEPT"
    echo "  the earlier config is kept as $KEPT"
    dropped=$(comm -23 <(keys_in "$CONF") <(keys_in "$TMP/config") | xargs)
    [ -z "$dropped" ] || echo "  ! settings in it that this overlay does not have: $dropped"
  fi
fi
finish() {
  rc=$?
  if [ "$rc" -ne 0 ]; then
    if [ "$HAD" = 1 ]; then cp -p "$TMP/config.before" "$CONF"; else rm -f "$CONF"; fi
    echo "overlay/install.sh: FAILED. The earlier config is back in place; the core or its add-ons may be partly installed: fix the problem and run this again." >&2
  fi
  rm -rf "$TMP"
}
trap finish EXIT
install -d -m 0755 "$ETC"
install -m "$MODE" "$TMP/config" "$CONF"

# 5. The core, by its own installer. It leaves an existing config alone, and adds NIC if there is none.
if [ -n "$OLD_NIC" ] && [ "$OLD_NIC" != "$NIC" ]; then
  # The installer must see the old card in the config, so that it switches that card's wake unit off.
  sed -i -E "s|^([[:space:]]*NIC[[:space:]]*=[[:space:]]*)[\"']?[^\"'#[:space:]]+[\"']?|\1$OLD_NIC|" "$CONF"
fi
bash "$TMP/core/install.sh" ${NIC:+--nic "$NIC"} ${ROOT:+--root "$ROOT"}

# 6. Bundled add-ons, copied from the core that was just installed.
for name in ${ADDONS[@]+"${ADDONS[@]}"}; do
  AUTOSLEEP_ADDONS_DIR="$ROOT/usr/local/lib/server-autosleep/addons" AUTOSLEEP_CONFIG_DIR="$ETC" \
    bash "$ROOT/usr/local/bin/autosleep-addon" enable "$name"
done

# 7. Your own checks and hooks. The daemon refuses links and files others can write, so these are copies.
#    Only an executable file is run: a library, a note or a check you switched off stays not executable.
for sub in checks.d hooks.d; do
  for f in "$HERE/$sub"/*; do
    [ -f "$f" ] || continue
    mode=0644; [ ! -x "$f" ] || mode=0755
    install -m "$mode" "$f" "$ETC/$sub/"
    echo "  + $sub/$(basename "$f")$([ "$mode" = 0755 ] || echo " (not executable: not run)")"
  done
done
echo "$CORE_REF" > "$ROOT/usr/local/lib/server-autosleep/CORE_VERSION"
echo "DONE: core $CORE_REF plus this overlay$([ -z "$ROOT" ] || echo ", staged under $ROOT")."
