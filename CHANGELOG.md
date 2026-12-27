# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). There is no numbered release yet:
install from `main`, or from a commit you choose.

## [Unreleased]

### Added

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
