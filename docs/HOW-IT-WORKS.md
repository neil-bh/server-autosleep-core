# How Server Auto Sleep works

What it does each minute, what counts as "in use", how it decides to suspend or power off, and what it cannot do.

[Back to the README](../README.md)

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

## The short version

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/how-it-works-dark.svg">
  <img src="images/how-it-works-light.svg" alt="Three steps: once a minute it asks whether the machine is in use; after 30 idle minutes it suspends; if you turn it on, a machine still idle two hours later powers off after a save window. A Wake-on-LAN packet brings it back." width="880">
</picture>

- A systemd timer runs the checks **once a minute**. Any sign of use keeps the machine awake:
  [What counts as "in use"](#what-counts-as-in-use).
- After 30 idle minutes it **suspends**. With power-off on, a clock alarm wakes it two hours later to look again, and
  if it is still idle it **powers off** after a short save window: [How it decides](#how-it-decides).
- **Any wake packet brings it back**: from another computer, a phone app, a router or Home Assistant.

![The three power states: awake, suspended (S3) and powered off (S5). An idle machine suspends after 30 minutes. With power-off turned on, a clock alarm wakes it two hours later, and if it is still idle it powers off after a short save window. A Wake-on-LAN packet wakes it from either state.](states.png)

## What counts as "in use"

Any one of these keeps the machine awake:

- **A hold you set by hand**: `sudo autosleep-hold on`. See [Holding it awake](USAGE.md#holding-it-awake).
- **An inbound SSH connection that is receiving input.** A connection counts while it has
  received real data (your typing, a file copy, a tunnel) within `SSH_IDLE_GRACE`, one hour as
  installed. Output going the other way does not count, and neither do keepalive packets, so a
  terminal left open overnight does not keep the machine up.
- **Load.** A 1-minute load average above `LOAD_THRESH` (6.0), which means a real heavy job.
- **Your own checks.** Any program you put in `/etc/server-autosleep/checks.d/`. See
  [Your own checks and hooks](CONFIGURATION.md#your-own-checks-and-hooks).
- **Add-ons you enable**, such as Jellyfin playing something or a Claude Code session at work.

Idle means none of these, so a quiet job that nobody is typing at reads as idle: a download, a
long sleep in a script, a detached tmux session waiting on something. Set a hold for those, or
write a check that recognises the job.

## How it decides

![The decision each minute and a worked example. If the machine is in use it stays awake. After 30 idle minutes it suspends. With power-off turned on, a clock alarm wakes it two hours later; if it is still idle a save window opens and then it powers off. The example follows one afternoon: log out at 14:00, suspend at 14:30, alarm at 16:30, power-off at 16:32, wake at 18:10.](workflow.png)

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

## Honest limits

- **Your hardware decides whether it wakes.** Nothing here can fix a BIOS or a network card that ignores the packet.
- **Wired networks only**, in practice: Wake-on-LAN almost never works over Wi-Fi.
- **"Idle" is about input and load.** A quiet job that nobody is typing at reads as idle: set a hold or write a check.
- **A power-off ends every running program.** The save window warns; it does not save anything for you.
- **A wake packet has no password.** Anyone on your network can wake the machine.
- **The tests never suspend anything.** The gate checks decisions; only your own test ladder proves sleep and wake.
