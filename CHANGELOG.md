# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow `VERSION`.
A release is source only: install it from its tag.

## [Unreleased]

## [0.1.0] - 2026-12-27

The first numbered release. It suspends an idle Linux machine and, if you turn it on, later powers it off, with
Wake-on-LAN to bring it back.

### Added

- The daemon (`autosleepd`), manual holds (`autosleep-hold`), a tmux status segment (`autosleep-statusline`) and a
  history check (`autosleep-selfcheck`). A new install only logs until you arm it.
- Your own checks and hooks, under a versioned contract ([docs/CONTRACT.md](docs/CONTRACT.md)).
- Four optional add-ons, managed with `autosleep-addon`: Claude Code, Jellyfin, Home Assistant and Uptime Kuma.
- A guide to keeping your own settings and plug-ins in a private overlay ([docs/OVERLAY.md](docs/OVERLAY.md)), with
  a working example in [examples/overlay/](examples/overlay/) that the gate tests.
- Security, support and contributing guides, a code of conduct, issue forms and a pull request template.
- The gate (`tools/check`) runs on every pull request.

### Changed

- The README is one short page with a real screenshot. The install, usage, settings and how-it-works text moved to
  pages under [docs/](docs/), unchanged, with screenshots of real output.
- The copyright line names One Development and the project's contributors.

### Fixed

- The installer copies the Uptime Kuma add-on's `package-lock.json` too, so npm installs the exact versions that were
  tested instead of the newest ones allowed.
