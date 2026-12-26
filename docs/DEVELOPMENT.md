# Development, status and roadmap

The gate, the scrub check, the diagrams, and where the project stands.

[Back to the README](../README.md)

## Development

- `tools/check` is the gate: the syntax of every script and unit, the plug-in contract tests, the
  add-on tests, an install and uninstall into a staged folder, the overlay example, and the scrub check. It never runs the daemon and never touches the live system.
- `tools/scrub-check` fails if a tracked or staged file holds a private network address, a
  hardware address, a home directory, an email address, or a word from the local, untracked
  `.scrub-deny` list. `tools/scrub-check --all` also scans untracked files. Install it as a
  commit hook with `ln -s ../../tools/scrub-check .git/hooks/pre-commit`.
- The diagrams are drawn as `docs/states.svg` and `docs/workflow.svg`. The docs show PNG copies,
  so they look the same whatever fonts the reader has. After editing one, render it again:
  `rsvg-convert -w 2360 docs/states.svg -o docs/states.png`.

## Status and roadmap

In daily use on the maintainer's own server. There is no numbered release yet: install from `main`, or pin a commit.
Changes are listed in [CHANGELOG.md](../CHANGELOG.md).

Possible later work, not promised, and all of it open to contributors:

- numbered releases, and a distribution package;
- add-ons for other media servers and services;
- a list of hardware that is known to wake from suspend and from power-off.
