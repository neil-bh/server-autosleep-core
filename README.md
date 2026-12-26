<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/banner-dark.svg">
  <img src="docs/images/banner-light.svg" alt="Server Auto Sleep: a yellow moon with two letters Z, and the words Your Linux server sleeps when nobody needs it" width="880">
</picture>

**Suspend an idle Linux server, power it off if it stays idle, wake it on LAN, and warn Claude Code sessions first.**

**[Try it log-only in five minutes](#quick-start)**

[How it works](#how-it-works) &nbsp;|&nbsp;
[Install](#install) &nbsp;|&nbsp;
[Make it yours](#make-it-yours) &nbsp;|&nbsp;
[Contribute](#contributing-and-community) &nbsp;|&nbsp;
[Sponsor](https://github.com/sponsors/neil-bh)

</div>

## What it is, and why it exists

A home server that draws 100 W or more while nobody uses it is mostly heating the room. Server Auto Sleep suspends it
after 30 idle minutes, so it draws a few watts and is back within seconds of a wake packet. If you turn the second
stage on, a machine that stays idle for two more hours powers off completely, and a wake packet cold-boots it.

| | |
|---|---|
| **It installs log-only** | Until you arm it, it only writes what it would have done to the journal. |
| **It suspends only, as installed** | Power-off is a setting you turn on after you have proved that your hardware wakes from it. |
| **It never sleeps on doubt** | A built-in signal that cannot be read counts as "in use". |
| **It warns before a power-off** | Hooks are told, running Claude Code sessions can be asked to save their work, and every terminal gets a line saying what is about to happen and why. |
| **It is easy to extend** | A check or a hook is any small program in a folder, and four add-ons come with it. |

> **Check your hardware first.** Whether a Wake-on-LAN packet wakes a machine depends on its BIOS
> and its network card, and waking from power-off (S5) is less widely supported than waking from
> suspend (S3). A machine that sleeps and cannot be woken needs someone to press its power button.
> Follow [the test ladder](#test-before-you-arm) before you arm, and do the first tests with the
> machine within reach.

## How it works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/how-it-works-dark.svg">
  <img src="docs/images/how-it-works-light.svg" alt="Three steps: once a minute it asks whether the machine is in use; after 30 idle minutes it suspends; if you turn it on, a machine still idle two hours later powers off after a save window. A Wake-on-LAN packet brings it back." width="880">
</picture>

- A systemd timer runs the checks **once a minute**. Any sign of use keeps the machine awake:
  [What counts as "in use"](#what-counts-as-in-use).
- After 30 idle minutes it **suspends**. With power-off on, a clock alarm wakes it two hours later to look again, and
  if it is still idle it **powers off** after a short save window: [How it decides](#how-it-decides).
- **Any wake packet brings it back**: from another computer, a phone app, a router or Home Assistant.

![The three power states: awake, suspended (S3) and powered off (S5). An idle machine suspends after 30 minutes. With power-off turned on, a clock alarm wakes it two hours later, and if it is still idle it powers off after a short save window. A Wake-on-LAN packet wakes it from either state.](docs/states.png)

## Make it yours

This repository is the **core**: the whole product, with nothing in it that belongs to one person or one machine. Your
settings, your own checks and hooks and your choice of add-ons can live in a small private repository on top of it, an
**overlay**, which pins a core version and installs both together. You never need to fork the core just to customise it,
and you can still send improvements to the core by pull request while your overlay stays private.
[docs/OVERLAY.md](docs/OVERLAY.md) explains how that works, shows what the maintainer's own overlay contains, and
starts yours from a [working example](examples/overlay/).

## Quick start

```bash
git clone https://github.com/neil-bh/server-autosleep-core.git
cd server-autosleep-core
sudo ./install.sh              # installs log-only: nothing sleeps yet
journalctl -t autosleepd -f    # one line a minute: in use or idle, why, and what it would have done
```

When you like what you see, follow [Test before you arm](#test-before-you-arm).

## What you need

- Linux with systemd, and Python 3.
- A wired network card that supports magic-packet wake, with Wake-on-LAN enabled in the BIOS.
  It almost never works over Wi-Fi.
- `ethtool`, `rtcwake` (util-linux) and `ss` (iproute2). Most distributions have the last two
  already.
- Something else on the same network to send the wake packet: another computer with `wakeonlan`
  or `etherwake`, a phone app, a router, or Home Assistant.

## Install

```bash
git clone https://github.com/neil-bh/server-autosleep-core.git
cd server-autosleep-core
sudo ./install.sh              # or: sudo ./install.sh --nic eno1
```

The installer picks the network card of the default route unless you name one with `--nic`. It
warns if the card is wireless or does not report magic-packet wake. It enables Wake-on-LAN on the
card (and again after every resume), starts a timer that runs the checks once a minute, and
leaves the service **log-only**. Running it again upgrades the programs and keeps your config.

`sudo ./install.sh --root DIR` stages every file under `DIR` and starts nothing, to inspect or
package it.

Watch what it decides:

```bash
journalctl -t autosleepd -f
```

Each run writes one line: whether the machine is in use and why, the value of every signal, the
idle time, and what it did or would have done.

## What counts as "in use"

Any one of these keeps the machine awake:

- **A hold you set by hand**: `sudo autosleep-hold on`. See [Holding it awake](#holding-it-awake).
- **An inbound SSH connection that is receiving input.** A connection counts while it has
  received real data (your typing, a file copy, a tunnel) within `SSH_IDLE_GRACE`, one hour as
  installed. Output going the other way does not count, and neither do keepalive packets, so a
  terminal left open overnight does not keep the machine up.
- **Load.** A 1-minute load average above `LOAD_THRESH` (6.0), which means a real heavy job.
- **Your own checks.** Any program you put in `/etc/server-autosleep/checks.d/`. See
  [Your own checks and hooks](#your-own-checks-and-hooks).
- **Add-ons you enable**, such as Jellyfin playing something or a Claude Code session at work.

Idle means none of these, so a quiet job that nobody is typing at reads as idle: a download, a
long sleep in a script, a detached tmux session waiting on something. Set a hold for those, or
write a check that recognises the job.

## How it decides

![The decision each minute and a worked example. If the machine is in use it stays awake. After 30 idle minutes it suspends. With power-off turned on, a clock alarm wakes it two hours later; if it is still idle a save window opens and then it powers off. The example follows one afternoon: log out at 14:00, suspend at 14:30, alarm at 16:30, power-off at 16:32, wake at 18:10.](docs/workflow.png)

| State | When | Power | Wake |
|---|---|---|---|
| Awake | in use, or not idle for long enough | full | |
| Suspended (S3) | idle for `SUSPEND_IDLE` (30 min) | a few watts | wake packet, back in seconds, nothing lost |
| Powered off (S5) | only with power-off on: still idle `ESCALATE_AFTER` (2 h) into the sleep | about 0 W | wake packet, cold boot of a minute or so |

With power-off on, the machine sets its real-time clock alarm when it suspends. Two hours later
the alarm wakes it and the same checks run again. If it is in use, it stays up. If it is still
idle, a short save window opens and then it powers off. A wake packet that arrives before the alarm
cancels the alarm, so during the day you keep the fast resume and only pay for a cold boot when
the machine was clearly abandoned.

The safety nets:

- **Log-only until armed.** Nothing happens unless `/etc/server-autosleep/armed` exists.
- **Doubt means in use.** An error reading a built-in signal keeps the machine awake.
- **A second look.** Use is checked again in the instant before it suspends or powers off.
- **Grace after a wake.** Nothing happens for `RESUME_GRACE` (15 min) after a wake or a boot, so
  a machine you have just woken cannot go straight back down.
- **A save window before every power-off**: 2 minutes after a sleep, 10 minutes if the machine
  never suspended. Any use in the window cancels the power-off.
- **A dead-man's wake.** With power-off on, the clock alarm also protects against a network card
  that lost its wake setting: the machine is stranded asleep for two hours at most.
- **An announcement.** Just before it acts, every logged-in terminal gets a line with the reason,
  and the same line goes to the journal.

## Test before you arm

Do these in order, with the machine within reach. Keep a second machine ready to send the wake
packet. Find the server's MAC address with `ip -br link`.

1. **Watch it log-only for a day.** In `journalctl -t autosleepd`, your SSH session should always
   read as in use, and `WOULD SUSPEND` should appear only when the machine really was idle. Tune
   `LOAD_THRESH` if a background job trips it.
2. **Suspend by hand and wake it.** Run `sudo systemctl suspend`, then send a wake packet from the
   second machine: `wakeonlan <MAC address>`. It should be back within seconds. Do it twice: the
   second wake proves that Wake-on-LAN was switched back on after the first resume.
3. **Arm it, suspend only.** `sudo touch /etc/server-autosleep/armed`. Leave it idle for 30
   minutes and check that it suspends by itself and wakes on a packet.
   `autosleep-selfcheck` then shows the sleep and the resume from the journal.

Stop here if suspend is all you want. To add power-off:

4. **Power off by hand and wake it.** Run `sudo systemctl poweroff`, wait until the machine is
   fully off, then send the wake packet. If it does not boot, look in the BIOS for a Wake-on-LAN
   setting and for a "deep sleep" or "ErP" power-saving setting, which cuts power to the network
   card when the machine is off. Do not go on until this works every time.
5. **Turn power-off on.** In `/etc/server-autosleep/config` set `POWEROFF_IDLE=10800`. The next
   suspend sets the clock alarm, and a machine still idle two hours later powers off.
6. **Watch one full cycle.** To see it without the wait, shorten the times for the test
   (`SUSPEND_IDLE=60`, `ESCALATE_AFTER=120`, `POWEROFF_IDLE=600`, `RESUME_GRACE=0`), log out, and
   follow the journal afterwards with `autosleep-selfcheck`. Then put the real values back.

To stop it acting at any time: `sudo rm /etc/server-autosleep/armed`. To go back to suspend only:
`POWEROFF_IDLE=0`.

## Holding it awake

```bash
sudo autosleep-hold on         # 12 hours
sudo autosleep-hold on 3       # 3 hours
sudo autosleep-hold on inf     # until you turn it off
sudo autosleep-hold off
sudo autosleep-hold status
```

A hold ends by itself when its time is up, so a forgotten one cannot keep the machine awake for
ever. Holds live in `/run`, so they do not survive a reboot. A hold set during a save window
cancels the power-off.

**Each hold has an owner.** The machine stays awake while any hold is in force, and `off` ends
only your own, so one job or session cannot end another's by accident. A second `on` from the
same owner replaces that owner's time and leaves the others alone.

```bash
sudo autosleep-hold status               # every hold, its owner and the time left
sudo autosleep-hold on 6 --as backup     # a hold named "backup"
sudo autosleep-hold off --as backup      # end that one
sudo autosleep-hold off --all            # end every hold
```

Without `--as`, the owner is the first of these that is set:

1. `AUTOSLEEP_HOLD_OWNER` in the environment of the shell, script or session that runs the
   command. It is found even though `sudo` clears the environment.
2. The name of the tmux session the command is run in.
3. Your user name.

So two tmux sessions each get their own hold with no extra typing, and a script can name its own
with `--as`. Owners stop accidents, not people: anyone who may run the command can pass `--as`
or `--all`.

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
| [`claude`](addons/claude/README.md) | A [Claude Code](https://claude.com/claude-code) session that is working counts as in use, and before a power-off every session is asked to save its work. |
| [`jellyfin`](addons/jellyfin/README.md) | The machine stays awake while Jellyfin has something playing or paused. |
| [`homeassistant`](addons/homeassistant/README.md) | A wake button for Home Assistant, and a sensor that knows whether the machine is asleep or off. |
| [`kuma`](addons/kuma/README.md) | Pauses the machine's Uptime Kuma monitors before a sleep, so a planned sleep is not reported as an outage. Needs Node.js. |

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
root. The full rules are in [docs/CONTRACT.md](docs/CONTRACT.md): what a plug-in is given, how long
it may run, and what happens when it fails. That contract is versioned and tested.

## Status bar

`autosleep-statusline` prints a short segment for the tmux status bar:

```
set -g status-right '#(/usr/local/bin/autosleep-statusline) %H:%M'
```

| Shows | Meaning |
|---|---|
| `⏻ Awake Hold for 3h51m` | A hold is set, with the time left. |
| `⏻ Awake Hold ∞` | A hold with no end. |
| `⏻ Idle 5m → S3 in 25m` | Idle, counting down to the suspend. |
| `⏻ Idle 45m` | Idle past the suspend point; the next run acts on it. |
| `⏻ → S5 (off) in 1m` | A save window is open: counting down to a power-off. Connect to cancel it. |
| `⏻ Busy` | Something is keeping it awake. The journal says what. |
| nothing | No run yet since boot. |

## Did it really sleep?

```bash
autosleep-selfcheck                    # the last 24 hours
autosleep-selfcheck --since yesterday
autosleep-selfcheck --boot             # this boot only
```

It reads the journal and lists each suspend, power-off and resume, with a count of each, so you
can see whether the machine went down and came back.

## Uninstall

```bash
sudo ./uninstall.sh            # keeps /etc/server-autosleep
sudo ./uninstall.sh --purge    # deletes it too
```

It stops the timer and removes the programs, the units and the bundled add-ons. Without `--purge`
it keeps your config, any key files and your own checks and hooks, so a later install picks them
up again. It always removes the `armed` file, so a later install starts log-only. Wake-on-LAN
stays switched on at the network card until the next boot.

## Development

- `tools/check` is the gate: the syntax of every script and unit, the plug-in contract tests, the
  add-on tests, an install and uninstall into a staged folder, the overlay example, and the scrub check. It never runs the daemon and never touches the live system.
- `tools/scrub-check` fails if a tracked or staged file holds a private network address, a
  hardware address, a home directory, an email address, or a word from the local, untracked
  `.scrub-deny` list. `tools/scrub-check --all` also scans untracked files. Install it as a
  commit hook with `ln -s ../../tools/scrub-check .git/hooks/pre-commit`.
- The diagrams are drawn as `docs/states.svg` and `docs/workflow.svg`. The README shows PNG copies,
  so they look the same whatever fonts the reader has. After editing one, render it again:
  `rsvg-convert -w 2360 docs/states.svg -o docs/states.png`.

## Honest limits

- **Your hardware decides whether it wakes.** Nothing here can fix a BIOS or a network card that ignores the packet.
- **Wired networks only**, in practice: Wake-on-LAN almost never works over Wi-Fi.
- **"Idle" is about input and load.** A quiet job that nobody is typing at reads as idle: set a hold or write a check.
- **A power-off ends every running program.** The save window warns; it does not save anything for you.
- **A wake packet has no password.** Anyone on your network can wake the machine.
- **The tests never suspend anything.** The gate checks decisions; only your own test ladder proves sleep and wake.

## Status and roadmap

In daily use on the maintainer's own server. There is no numbered release yet: install from `main`, or pin a commit.
Changes are listed in [CHANGELOG.md](CHANGELOG.md).

Possible later work, not promised, and all of it open to contributors:

- numbered releases, and a distribution package;
- add-ons for other media servers and services;
- a list of hardware that is known to wake from suspend and from power-off.

## Contributing and community

Help is welcome, whatever its size, and a report that says which hardware woke is as useful as code. Start with
[CONTRIBUTING.md](CONTRIBUTING.md); please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Questions go to
[SUPPORT.md](SUPPORT.md) and Discussions, security reports to [SECURITY.md](SECURITY.md).

## Support the project

Server Auto Sleep is free and open source. If it saves you some electricity, you can
[sponsor the project](https://github.com/sponsors/neil-bh) with the **Sponsor** button at the top of the page.
Sponsoring is optional and changes nothing about what you can use. A star, a bug report or a kind word in Discussions
helps as well.

## Licence

MIT: see [LICENSE](LICENSE). &copy; One Development and Server Auto Sleep contributors. Maintained by One Development.
Server Auto Sleep is not affiliated with, endorsed by or sponsored by Anthropic, Jellyfin, Home Assistant or Uptime
Kuma; those names are used only to describe what it works with, and belong to their owners.
