<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/banner-dark.svg">
  <img src="docs/images/banner-light.svg" alt="Server Auto Sleep: a yellow moon with two letters Z, and the words Your Linux server sleeps when nobody needs it" width="880">
</picture>

**Suspend an idle Linux server, power it off if it stays idle, wake it on LAN, and warn Claude Code sessions first.**

**[Try it log-only in five minutes](#quick-start)**

[How it works](docs/HOW-IT-WORKS.md) &nbsp;|&nbsp;
[Install](docs/INSTALL.md) &nbsp;|&nbsp;
[Docs](#documentation) &nbsp;|&nbsp;
[Make it yours](#make-it-yours) &nbsp;|&nbsp;
[Contribute](#contributing-and-community) &nbsp;|&nbsp;
[Sponsor](https://buymeacoffee.com/one.development)

</div>

Server Auto Sleep is a small daemon for a Linux home server or workstation that is only used some of the time. It
suspends the machine when nobody is using it, and a Wake-on-LAN packet brings it back in seconds.

![Real output of the daemon in log-only mode on a test machine. Three lines a minute apart say the machine is idle, with no SSH connections and a low load. At 1850 idle seconds it logs WOULD SUSPEND. A minute later a hold named backup is set and the line reads BUSY: keep-awake flag set.](docs/images/screenshots/log-only-journal.png)

## What it does

- **Saves power.** After 30 idle minutes the machine suspends and draws a few watts. A wake packet has it back in
  seconds, with nothing lost.
- **Starts safe.** It installs log-only: it writes what it would have done to the journal until you arm it.
- **Never sleeps on doubt.** An SSH session you are typing in, a heavy job or a hold keeps it awake, and a signal
  that cannot be read counts as "in use".
- **Can power off too.** If you turn it on, a machine that stays idle for two more hours powers off completely, and
  a wake packet cold-boots it.
- **Warns first.** Before a power-off there is a save window, every terminal gets a line saying why, and running
  Claude Code sessions can be asked to save their work.
- **Is easy to extend.** A check or a hook is any small program in a folder, and four add-ons come with it.

## Quick start

You need Linux with systemd, Python 3 and a wired network card that supports Wake-on-LAN.

```bash
git clone https://github.com/neil-bh/server-autosleep-core.git
cd server-autosleep-core
sudo ./install.sh              # installs log-only: nothing sleeps yet
journalctl -t autosleepd -f    # one line a minute: in use or idle, why, and what it would have done
```

Nothing sleeps until you arm it. When you like what you see, follow
[Test before you arm](docs/INSTALL.md#test-before-you-arm): whether a machine wakes depends on its BIOS and its
network card, so prove it with the machine within reach. The full install page is [docs/INSTALL.md](docs/INSTALL.md).

## Make it yours

This repository is the **core**: the whole product, with nothing in it that belongs to one person or one machine. Your
settings, your own checks and hooks and your choice of add-ons can live in a small private repository on top of it, an
**overlay**, which pins a core version and installs both together. You never need to fork the core just to customise it,
and you can still send improvements to the core by pull request while your overlay stays private.
[docs/OVERLAY.md](docs/OVERLAY.md) explains how that works, shows what the maintainer's own overlay contains, and
starts yours from a [working example](examples/overlay/).

## Documentation

| Page | What it answers |
|---|---|
| [How it works](docs/HOW-IT-WORKS.md) | What counts as "in use"? When does it suspend or power off? What are its safety nets and its limits? |
| [Install, test and uninstall](docs/INSTALL.md) | What do I need? How do I install it, prove that my hardware wakes, arm it, and remove it? |
| [Day-to-day use](docs/USAGE.md) | How do I hold it awake for a long job, show its state in tmux, and check that it really slept? |
| [Settings, add-ons and your own checks](docs/CONFIGURATION.md) | What does each config key do? What do the add-ons do? How do I write a check or a hook? |
| [Overlays](docs/OVERLAY.md) | How do I keep my own settings and plug-ins in a private repository on top of this one? |
| [Plug-in contract](docs/CONTRACT.md) | What exactly is a check or a hook given, and what happens when it fails? |
| [Development, status and roadmap](docs/DEVELOPMENT.md) | How do I run the gate? Where does the project stand, and what may come later? |

## Contributing and community

Help is welcome, whatever its size, and a report that says which hardware woke is as useful as code. Start with
[CONTRIBUTING.md](CONTRIBUTING.md); please follow the [Code of Conduct](CODE_OF_CONDUCT.md). Questions go to
[SUPPORT.md](SUPPORT.md) and Discussions, security reports to [SECURITY.md](SECURITY.md).

## Support the project

Server Auto Sleep is free and open source. If it saves you some electricity, you can
[buy me a coffee](https://buymeacoffee.com/one.development), which is the preferred way,
or [sponsor on GitHub](https://github.com/sponsors/neil-bh).
Sponsoring is optional and changes nothing about what you can use. A star, a bug report or a kind word in Discussions
helps as well.

## Licence

MIT: see [LICENSE](LICENSE). &copy; One Development and Server Auto Sleep contributors. Maintained by One Development.
Server Auto Sleep is not affiliated with, endorsed by or sponsored by Anthropic, Jellyfin, Home Assistant or Uptime
Kuma; those names are used only to describe what it works with, and belong to their owners.
