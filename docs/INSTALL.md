# Install, test and uninstall

What you need, the install, the test ladder to follow before you arm it, and how to remove it.

[Back to the README](../README.md)

> **Check your hardware first.** Whether a Wake-on-LAN packet wakes a machine depends on its BIOS
> and its network card, and waking from power-off (S5) is less widely supported than waking from
> suspend (S3). A machine that sleeps and cannot be woken needs someone to press its power button.
> Follow [the test ladder](#test-before-you-arm) before you arm, and do the first tests with the
> machine within reach.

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

![Real output of the daemon in log-only mode on a test machine: three idle lines a minute apart, then WOULD SUSPEND at 1850 idle seconds, then BUSY once a hold is set.](images/screenshots/log-only-journal.png)

Each run writes one line: whether the machine is in use and why, the value of every signal, the
idle time, and what it did or would have done.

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

## Uninstall

```bash
sudo ./uninstall.sh            # keeps /etc/server-autosleep
sudo ./uninstall.sh --purge    # deletes it too
```

It stops the timer and removes the programs, the units and the bundled add-ons. Without `--purge`
it keeps your config, any key files and your own checks and hooks, so a later install picks them
up again. It always removes the `armed` file, so a later install starts log-only. Wake-on-LAN
stays switched on at the network card until the next boot.
