# Security

## What Server Auto Sleep does on your machine

- `autosleepd` runs **as root**, once a minute, from a systemd timer. It has to: it suspends the machine, sets
  the clock alarm and reads every user's connections. It opens no port and listens for nothing.
- It suspends or powers off only while `/etc/server-autosleep/armed` exists.
- **Checks and hooks run as root.** The daemon refuses a plug-in that is a symbolic link, that is not owned by
  root, or that someone else could write to, and the same goes for its folder. Anyone who can put a file in
  `checks.d/` or `hooks.d/` already has root. Read a plug-in before you install it.
- The core makes no network request. Three add-ons do, once you enable and configure them: `jellyfin` asks your
  Jellyfin server what is playing, `homeassistant` posts the power state to your webhook, and `kuma` signs in to
  your Uptime Kuma.
- `install.sh` runs `npm install` for the Uptime Kuma helper when npm is present, which downloads its one
  dependency from the npm registry as root.
- The `claude` add-on reads Claude Code's own session files, and types a warning into the tmux panes that run
  `claude` before a power-off.

## Keys

Add-on credentials stay on the machine: the Jellyfin key and `kuma.conf` in files that you create readable by
root only, and the Home Assistant webhook address in the config file, which every local user can read. Treat that
address as low value (it can only report a state), or tighten the file's mode. Never commit any of them, not even
to a private [overlay](docs/OVERLAY.md).

## Limits to know about

- A Wake-on-LAN packet carries no password: anyone on the same network can wake the machine.
- Holds belong to an owner to stop accidents, not people. Anyone who may run `autosleep-hold` with `sudo` can end
  any hold.
- Someone who can open an SSH connection, or raise the load, can keep the machine awake.

## Reporting a vulnerability

Please report privately, through a
[GitHub security advisory](https://github.com/neil-bh/server-autosleep-core/security/advisories/new) on this
repository (Security tab, "Report a vulnerability"). Do not open a public issue for it. Say which commit you
installed and how to reproduce it.

Only the newest commit on `main` is supported with fixes. This is a small project looked after in spare time:
expect a first answer within about a week. Anything that lets an ordinary user run code as root, or lets another
machine put this one to sleep, is treated as the most serious kind.

For everything that is not a vulnerability, see [SUPPORT.md](SUPPORT.md).
