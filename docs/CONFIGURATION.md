# Settings, add-ons and your own checks

Every key in the config file, the four bundled add-ons, and how to write a check or a hook.

[Back to the README](../README.md)

## Settings

`/etc/server-autosleep/config` holds one `KEY=VALUE` per line and is read again on every run, so a
change takes effect within a minute.

| Key | As installed | Meaning |
|---|---|---|
| `NIC` | set by the installer | The network card that receives the wake packet. |
| `SUSPEND_IDLE` | `1800` | Idle seconds before it suspends. |
| `POWEROFF_IDLE` | `0` | `0`: never power off. Above `0`: power-off is on, and this is also the idle time after which a machine that failed to suspend powers off. |
| `ESCALATE_AFTER` | `7200` | Seconds asleep before the clock alarm wakes it to look again. |
| `ESCALATE_GRACE` | `0` | Extra seconds to wait after the alarm wake before the save window opens. |
| `ESCALATE_WARN_LEAD` | `120` | The save window (seconds) before a power-off that follows a sleep. |
| `POWEROFF_WARN_LEAD` | `600` | The save window before a power-off from a machine that never suspended. `0`: no window. |
| `RESUME_GRACE` | `900` | Seconds after a wake or boot in which nothing happens. |
| `LOAD_THRESH` | `6.0` | 1-minute load average above which the machine is in use. |
| `SSH_IDLE_GRACE` | `3600` | Seconds without real input after which an SSH connection stops counting. `0`: any open connection counts. |
| `SSH_ACTIVE_BYTES` | `200` | Bytes a minute at or below which an SSH connection is treated as keepalive only. |
| `SSH_TUNNEL_ACTIVE_BYTES` | `0` | The same figure for a connection that only forwards ports, with no shell or command behind it. Set it when a program polls through a tunnel all day and keeps the machine awake: the journal line shows `tunnels=` and `tunnel-max=`, the busiest tunnel's bytes a minute, so you can pick a figure above the idle polling. `0`: tunnels are judged like any other connection. Mind the cost: typing through this machine as a jump host (`ssh -J`), or using an app over a forwarded port, is also a connection with nothing behind it, and reads as idle below the figure. Set a hold for that, or keep the figure low. |
| `BROADCAST` | `1` | `0` turns off the line sent to every terminal. |
| `SERVICE_TITLE` | `Server Auto Sleep` | The name at the start of that line. |
| `HOST` | the hostname | The machine's name in messages and in what add-ons are told. |
| `PLUGIN_TIMEOUT` | `3` | Seconds a check or hook may run before it is stopped. |

## Add-ons

Four add-ons come with it. All are off until you turn them on:

```bash
autosleep-addon list
sudo autosleep-addon enable jellyfin
sudo autosleep-addon disable jellyfin
```

| Add-on | What it does |
|---|---|
| [`claude`](../addons/claude/README.md) | A [Claude Code](https://claude.com/claude-code) session that is working counts as in use, and before a power-off every session is asked to save its work. |
| [`jellyfin`](../addons/jellyfin/README.md) | The machine stays awake while Jellyfin has something playing or paused. |
| [`homeassistant`](../addons/homeassistant/README.md) | A wake button for Home Assistant, and a sensor that knows whether the machine is asleep or off. |
| [`kuma`](../addons/kuma/README.md) | Pauses the machine's Uptime Kuma monitors before a sleep, so a planned sleep is not reported as an outage. Needs Node.js. |

Each add-on's README lists its settings. Enabling one copies its files into the config directory,
so run `enable` again after an upgrade; the installer tells you when a copy is behind.

## Your own checks and hooks

A **check** is a program in `/etc/server-autosleep/checks.d/` that answers "is the machine in
use?" with its exit code: `0` for no, `1` for yes. This one keeps the machine awake while a backup
runs:

```bash
#!/bin/sh
# /etc/server-autosleep/checks.d/20-backup-running
pgrep -x restic >/dev/null && exit 1
exit 0
```

A **hook** is a program in `/etc/server-autosleep/hooks.d/` that is told when the machine is
about to suspend (`pre-suspend`), when a save window opens (`s5-window-open`), when it is about to
power off (`s5-final`), and when it is back (`resume`). A hook can ask for a power-off to wait; the
total wait is capped at the save window plus 30 minutes.

Plug-ins must be owned by root and not writable by anyone else, because the daemon runs them as
root. The full rules are in [docs/CONTRACT.md](CONTRACT.md): what a plug-in is given, how long
it may run, and what happens when it fails. That contract is versioned and tested.
