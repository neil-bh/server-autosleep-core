#!/bin/bash
# install.sh — install server-autosleep on this machine. Run with sudo.
#
#   sudo ./install.sh [--nic IFACE] [--root DIR]
#
#   --nic IFACE   the wired interface that receives the Wake-on-LAN packet. Default: the interface
#                 of the default route.
#   --root DIR    stage every file under DIR instead of / and start nothing (to inspect or package).
#
# Installs LOG-ONLY: with no 'armed' file in /etc/server-autosleep it only logs what it would do.
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
NIC=""; ROOT=""; OLD_NIC=""
while [ $# -gt 0 ]; do
  case "$1" in
    --nic)  NIC="${2:?--nic needs an interface name}"; shift 2 ;;
    --root) ROOT="${2:?--root needs a directory}"; shift 2 ;;
    *) echo "usage: sudo ./install.sh [--nic IFACE] [--root DIR]" >&2; exit 2 ;;
  esac
done
ROOT="${ROOT%/}"
if [ -z "$ROOT" ] && [ "$(id -u)" != 0 ]; then
  echo "install.sh: must run as root (try: sudo ./install.sh)" >&2; exit 1
fi
ETC="$ROOT/etc/server-autosleep"

echo "== network interface =="
if [ -f "$ETC/config" ]; then                        # a re-install keeps the interface already chosen
  OLD_NIC=$(sed -nE "s/^[[:space:]]*NIC[[:space:]]*=[[:space:]]*[\"']?([^\"'#[:space:]]+).*/\\1/p" "$ETC/config" | tail -n 1)
  [ -n "$NIC" ] || NIC="$OLD_NIC"
fi
if [ -z "$NIC" ]; then
  NIC=$(ip -o -4 route show default 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "dev") {print $(i + 1); exit}}')
fi
if [ -z "$NIC" ]; then
  echo "install.sh: could not find the default-route interface; name it with --nic IFACE" >&2; exit 1
fi
case "$NIC" in *[!A-Za-z0-9_.-]*) echo "install.sh: '$NIC' is not an interface name" >&2; exit 1 ;; esac
if [ ! -e "/sys/class/net/$NIC" ]; then
  echo "install.sh: no interface named '$NIC' on this machine (see: ip -br link)" >&2; exit 1
fi
echo "  using $NIC"
if [ -e "/sys/class/net/$NIC/wireless" ]; then
  echo "  ! $NIC is wireless: Wake-on-LAN almost never works over Wi-Fi. Use a wired interface (--nic)."
fi
if ! command -v ethtool >/dev/null 2>&1; then
  echo "  ! ethtool is not installed: install it, it is what arms Wake-on-LAN."
elif [ "$(id -u)" = 0 ]; then                        # only root can read the wake-on settings
  ethtool "$NIC" 2>/dev/null | grep -qE 'Supports Wake-on:.*g' \
    || echo "  ! $NIC does not report magic-packet wake ('g'). Do NOT arm until a wake from S3 and S5 is proven."
fi

echo "== binaries =="
install -d "$ROOT/usr/local/bin"
install -m 0755 "$SRC/autosleepd"           "$ROOT/usr/local/bin/autosleepd"
install -m 0755 "$SRC/autosleep-hold"       "$ROOT/usr/local/bin/autosleep-hold"
install -m 0755 "$SRC/autosleep-statusline" "$ROOT/usr/local/bin/autosleep-statusline"
install -m 0755 "$SRC/autosleep-selfcheck"  "$ROOT/usr/local/bin/autosleep-selfcheck"

echo "== systemd units =="
install -d "$ROOT/etc/systemd/system"
install -m 0644 "$SRC/systemd/server-autosleep.service"      "$ROOT/etc/systemd/system/server-autosleep.service"
install -m 0644 "$SRC/systemd/server-autosleep.timer"        "$ROOT/etc/systemd/system/server-autosleep.timer"
install -m 0644 "$SRC/systemd/server-autosleep-wol@.service" "$ROOT/etc/systemd/system/server-autosleep-wol@.service"

echo "== WoL persistence (networkd .link, primary) =="
install -d "$ROOT/etc/systemd/network"
sed "s/@NIC@/$NIC/" "$SRC/systemd/wol.link.in" > "$ROOT/etc/systemd/network/10-server-autosleep-wol.link"
chmod 0644 "$ROOT/etc/systemd/network/10-server-autosleep-wol.link"

echo "== sleep hook (resume: re-arm WoL + classify RTC-recheck vs user wake) =="
install -d "$ROOT/usr/lib/systemd/system-sleep"
install -m 0755 "$SRC/systemd/system-sleep-autosleep" "$ROOT/usr/lib/systemd/system-sleep/server-autosleep"

echo "== config dir (NO 'armed' file -> stays LOG-ONLY) =="
install -d -m 0755 "$ETC" "$ETC/checks.d" "$ETC/hooks.d"   # plug-ins: see docs/CONTRACT.md
if [ ! -f "$ETC/config" ]; then
  cat > "$ETC/config" <<EOF
# server-autosleep config — overrides the defaults in autosleepd (re-read each run).
# One KEY=VALUE per line; put a value with spaces in quotes.
NIC=$NIC               # the interface that receives the Wake-on-LAN packet
SUSPEND_IDLE=1800        # idle -> S3 suspend (fast to wake, a few watts)
# Two-stage S3 -> S5 (off until POWEROFF_IDLE below is set). Whether a magic packet wakes this
# machine from S5 depends on its BIOS and network card: prove a wake from S3 before you arm, and
# from S5 before you turn power-off on.
ESCALATE_AFTER=7200      # S3 dwell, then RTC-wake to re-check; still idle -> S5. 0 disables escalation
ESCALATE_GRACE=0         # extra dwell after the re-check wake before starting the S5 sequence. 0 == start
                         # at once (the is_busy check + the save-window below already give abort room)
ESCALATE_WARN_LEAD=120   # Claude save-window on the escalation path (~2 min): short, since sessions have
                         # been idle through the whole S3 dwell. Awake-fallback keeps POWEROFF_WARN_LEAD.
POWEROFF_IDLE=0          # 0 == suspend only, never power off. Set it (e.g. 10800) ONLY after a magic
                         # packet has woken this machine from S5: >0 enables the S5 escalation above, and
                         # is also the idle time for a fallback poweroff if a suspend never took
RESUME_GRACE=900
LOAD_THRESH=6.0
SSH_IDLE_GRACE=3600      # inbound SSH connection with no received data (no keystroke/tunnel byte)
                         # this long stops counting as "in use". 0 == any inbound SSH keeps it awake.
POWEROFF_WARN_LEAD=600   # the save window before an S5 cold poweroff from a machine that never
                         # suspended: hooks are told, and the poweroff waits at least this long (anyone
                         # can run 'autosleep-hold on' to cancel it). 0 == no window.
# Add-ons (Home Assistant, Jellyfin, Uptime Kuma) keep their settings in this file too:
# see 'autosleep-addon list' and the README.md of each under /usr/local/lib/server-autosleep/addons.
EOF
fi

# migrate: append keys added in later versions to a PRE-EXISTING config (the heredoc above
# only writes a brand-new file). Idempotent: only appends a key that isn't already set.
for kv in "NIC=$NIC"; do
  if ! grep -qE "^[[:space:]]*${kv%%=*}[[:space:]]*=" "$ETC/config"; then
    echo "$kv" >> "$ETC/config"
    echo "  + added ${kv%%=*} to the existing $ETC/config"
  fi
done
# --nic named a different interface from the one in the config: the config must follow, because the
# sleep hook re-arms Wake-on-LAN on the interface it reads there.
if [ -n "$OLD_NIC" ] && [ "$OLD_NIC" != "$NIC" ]; then
  sed -i -E "s|^([[:space:]]*NIC[[:space:]]*=[[:space:]]*)[\"']?[^\"'#[:space:]]+[\"']?|\\1$NIC|" "$ETC/config"
  echo "  + NIC changed in $ETC/config: $OLD_NIC -> $NIC"
fi

echo "== bundled add-ons (all OFF until 'autosleep-addon enable NAME') =="
LIB="$ROOT/usr/local/lib/server-autosleep"
install -d "$LIB/addons"
for d in "$SRC"/addons/*/; do
  n=$(basename "$d")
  rm -rf "$LIB/addons/$n"          # so a file dropped from a later release does not linger
  for sub in checks.d hooks.d; do
    [ -d "$d$sub" ] || continue
    install -d "$LIB/addons/$n/$sub"
    install -m 0755 "$d$sub"/* "$LIB/addons/$n/$sub/"
  done
  for f in "$d"README.md "$d"*.yaml "$d"*.example "$d"*.py; do
    [ -f "$f" ] && install -m 0644 "$f" "$LIB/addons/$n/"
  done
  echo "  + $n"
done
install -m 0755 "$SRC/autosleep-addon" "$ROOT/usr/local/bin/autosleep-addon"
# An enabled add-on is a COPY in the config directory: say which ones are now behind the bundled files.
for n in $(AUTOSLEEP_ADDONS_DIR="$LIB/addons" AUTOSLEEP_CONFIG_DIR="$ETC" "$SRC/autosleep-addon" list 2>/dev/null | awk '$2 == "changed" || $2 == "partial" {print $1}'); do
  echo "  ! add-on '$n' is enabled from an older or edited copy: run 'sudo autosleep-addon enable $n' to update it"
done

# The Uptime Kuma add-on's helper (Node). Installed either way; it does nothing without kuma.conf.
# The lock file goes with it, so npm installs the exact versions this commit was tested with.
install -m 0644 "$SRC/addons/kuma/package.json"      "$LIB/package.json"
install -m 0644 "$SRC/addons/kuma/package-lock.json" "$LIB/package-lock.json"
install -m 0644 "$SRC/addons/kuma/kuma-suppress.js"  "$LIB/kuma-suppress.js"
if [ -n "$ROOT" ]; then
  echo "  (staged: npm install not run)"
elif command -v npm >/dev/null 2>&1; then
  ( cd "$LIB" && npm install --omit=dev --no-audit --no-fund >/dev/null 2>&1 ) \
    && echo "  + npm deps for the Uptime Kuma add-on (socket.io-client) installed" \
    || echo "  ! npm install failed: the Uptime Kuma add-on will not work until its deps are present"
else
  echo "  (npm not found: fine unless you want the Uptime Kuma add-on)"
fi
cat > "$ROOT/usr/local/bin/autosleep-kuma-suppress" <<'EOF'
#!/bin/bash
exec node /usr/local/lib/server-autosleep/kuma-suppress.js "$@"
EOF
chmod 0755 "$ROOT/usr/local/bin/autosleep-kuma-suppress"
install -m 0644 "$SRC/addons/kuma/kuma.conf.example" "$ETC/kuma.conf.example"

if [ -n "$ROOT" ]; then
  echo
  echo "STAGED under $ROOT for interface $NIC. Nothing was enabled or started."
  exit 0
fi

echo "== enable (log-only) =="
systemctl daemon-reload
if [ -n "$OLD_NIC" ] && [ "$OLD_NIC" != "$NIC" ]; then
  systemctl disable --now "server-autosleep-wol@$(systemd-escape "$OLD_NIC").service" 2>/dev/null || true
fi
WOL_OK=1
systemctl enable --now "server-autosleep-wol@$(systemd-escape "$NIC").service" || WOL_OK=0
systemctl enable --now server-autosleep.timer

MODE=LOG-ONLY; [ -f "$ETC/armed" ] && MODE=ARMED
echo
if [ "$WOL_OK" = 0 ]; then
  echo "!! Wake-on-LAN could NOT be armed on $NIC (see: systemctl status 'server-autosleep-wol@*')."
  echo "!! The decisions are still logged, but DO NOT ARM: a machine that sleeps here may not wake."
fi
echo "DONE — server-autosleep is installed and ${MODE}."
echo "  watch:   journalctl -t autosleepd -f"
echo "  arm:     sudo touch $ETC/armed     (only after a wake from S3 is proven; see docs/INSTALL.md)"
echo "  disarm:  sudo rm $ETC/armed"
echo "  hold:    sudo autosleep-hold on|off|status   (one hold per owner; see docs/USAGE.md)"
