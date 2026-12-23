#!/bin/bash
# uninstall.sh — remove server-autosleep from this machine. Run with sudo.
#
#   sudo ./uninstall.sh [--purge] [--root DIR]
#
#   --purge      also delete /etc/server-autosleep: your config, any key files you put there, and
#                the checks and hooks in checks.d/ and hooks.d/. Without it they are kept, so a
#                later install picks them up again.
#   --root DIR   remove the files staged under DIR by 'install.sh --root DIR'; touches no service.
#
# It always removes the 'armed' file, so a later install starts LOG-ONLY again. It removes only
# what install.sh put there. Wake-on-LAN stays as it is on the network card until the next boot.
set -euo pipefail
PURGE=0; ROOT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --purge) PURGE=1; shift ;;
    --root)  ROOT="${2:?--root needs a directory}"; shift 2 ;;
    *) echo "usage: sudo ./uninstall.sh [--purge] [--root DIR]" >&2; exit 2 ;;
  esac
done
ROOT="${ROOT%/}"
if [ -z "$ROOT" ] && [ "$(id -u)" != 0 ]; then
  echo "uninstall.sh: must run as root (try: sudo ./uninstall.sh)" >&2; exit 1
fi
ETC="$ROOT/etc/server-autosleep"

if [ -z "$ROOT" ]; then
  echo "== stop the timer and the Wake-on-LAN units =="
  systemctl disable --now server-autosleep.timer 2>/dev/null || true
  systemctl stop server-autosleep.service 2>/dev/null || true
  # every instance of the template, enabled or running (the instance name is the interface)
  { systemctl list-units --all --plain --no-legend 'server-autosleep-wol@*.service' 2>/dev/null | awk '{print $1}'
    for l in /etc/systemd/system/*.wants/server-autosleep-wol@*.service; do [ -L "$l" ] && basename "$l"; done
  } | sort -u | while IFS= read -r u; do
    [ -n "$u" ] || continue
    systemctl disable --now "$u" 2>/dev/null || true
    echo "  - $u"
  done
fi

echo "== programs, units and bundled add-ons =="
gone() {  # gone PATH... : remove each one that is there, and say so
  local p
  for p in "$@"; do
    if [ -e "$p" ] || [ -L "$p" ]; then rm -rf -- "$p"; echo "  - ${p#"$ROOT"}"; fi
  done
}
gone "$ROOT/usr/local/bin/autosleepd" \
     "$ROOT/usr/local/bin/autosleep-hold" \
     "$ROOT/usr/local/bin/autosleep-statusline" \
     "$ROOT/usr/local/bin/autosleep-selfcheck" \
     "$ROOT/usr/local/bin/autosleep-addon" \
     "$ROOT/usr/local/bin/autosleep-kuma-suppress" \
     "$ROOT/etc/systemd/system/server-autosleep.service" \
     "$ROOT/etc/systemd/system/server-autosleep.timer" \
     "$ROOT/etc/systemd/system/server-autosleep-wol@.service" \
     "$ROOT/etc/systemd/network/10-server-autosleep-wol.link" \
     "$ROOT/usr/lib/systemd/system-sleep/server-autosleep" \
     "$ROOT/usr/local/lib/server-autosleep" \
     "$ROOT/run/server-autosleep" \
     "$ETC/armed" \
     "$ETC/kuma.conf.example"

echo "== config =="
if [ "$PURGE" = 1 ]; then
  gone "$ETC"
elif [ -d "$ETC" ]; then
  rmdir "$ETC/checks.d" "$ETC/hooks.d" 2>/dev/null || true   # only if empty
  if rmdir "$ETC" 2>/dev/null; then
    echo "  - ${ETC#"$ROOT"} (was empty)"
  else
    echo "  kept ${ETC#"$ROOT"} (your config, keys and plug-ins). Delete it with: sudo ./uninstall.sh --purge"
  fi
fi

if [ -z "$ROOT" ]; then
  systemctl daemon-reload
  systemctl reset-failed 'server-autosleep*' 2>/dev/null || true
fi
echo
echo "DONE — server-autosleep is removed. This machine no longer suspends or powers off by itself."
