# Getting help

- **A question or an idea:** start a thread in this repository's
  [Discussions](https://github.com/neil-bh/server-autosleep-core/discussions).
- **Installing or using it:** [docs/INSTALL.md](docs/INSTALL.md) has the install and the test ladder,
  [docs/CONFIGURATION.md](docs/CONFIGURATION.md) the settings, and the [README](README.md) lists every page.
- **It never sleeps, or slept when it should not have:** `journalctl -t autosleepd` has one line a minute with the
  reason and the value of every signal. `autosleep-selfcheck` lists the sleeps, power-offs and wakes.
- **It does not wake:** work through [Test before you arm](docs/INSTALL.md#test-before-you-arm). The usual causes are a
  BIOS setting ("Wake-on-LAN", "deep sleep", "ErP") and a wireless card.
- **Your own check or hook does not run:** [docs/CONTRACT.md](docs/CONTRACT.md) lists the reasons the daemon
  refuses one, and the journal names the file.
- **Something does not work:** open a
  [bug report](https://github.com/neil-bh/server-autosleep-core/issues/new/choose).
- **A security problem:** do not open a public issue; follow [SECURITY.md](SECURITY.md).

Please leave out host names, IP and MAC addresses, user names, webhook addresses, keys and tokens.

This is a small project looked after in spare time. Answers may take a few days; a clear report with the journal
lines and the exact steps gets the quickest one.
