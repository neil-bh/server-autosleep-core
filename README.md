# Server Auto Sleep

Suspend an idle Linux server, power it off if it stays idle, wake it on LAN, and warn Claude Code
sessions first.

**Status: work in progress. Not installable yet.** The code is being lifted out of a single-machine
setup; machine-specific values are still being turned into configuration, and the integrations
(Claude Code, Jellyfin, Uptime Kuma, Home Assistant) are being moved behind a plug-in contract.

## What it will do

- **Suspend (S3)** after a period with no use: SSH input, system load, a manual hold, and optional checks.
- **Power off (S5)** if the machine is still idle after a further dwell. The real-time clock wakes it
  from suspend to re-check first, so a machine that fails to power off is never left stranded awake
  unnoticed.
- **Wake on LAN** from either state, re-armed on every resume.
- **Warn first**: running Claude Code sessions get a save window before a power-off.
- **Log-only mode** until you arm it, so you can watch its decisions before it acts.

Whether power-off wake works depends on the BIOS and the network card. Test it on your hardware
before arming.

## Development

- `tools/check` is the gate: syntax of every tracked script and unit, the signal tests, and the
  scrub check.
- `tools/scrub-check` fails if a tracked or staged file holds a private address, a hardware address,
  a home directory, an email address, or a word from the local, untracked `.scrub-deny` list.
  `tools/scrub-check --all` also scans untracked files. Install it as a commit hook with
  `ln -s ../../tools/scrub-check .git/hooks/pre-commit`.

## Licence

MIT. See `LICENSE`.
