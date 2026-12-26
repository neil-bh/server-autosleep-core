# Contributing

Thank you for helping. This is a small project, and small, well-tested changes are welcome most. You do not need
to ask before fixing a bug or improving the docs; for something larger, or anything that changes the plug-in
contract, a config key or an option, open an idea issue or a thread in
[Discussions](https://github.com/neil-bh/server-autosleep-core/discussions) first, so nobody builds something that
cannot be merged. Please read the [Code of Conduct](CODE_OF_CONDUCT.md). Questions go to [SUPPORT.md](SUPPORT.md).

## Where help is wanted

- **Hardware reports**: which machines and network cards wake from suspend and from power-off, and which BIOS
  setting it took.
- **Add-ons** for other things that mean "in use", such as another media server, each with a test.
- **Other distributions**: it is developed on Ubuntu; a report that it works elsewhere is useful too.
- **Docs**: anything that confused you is worth a pull request.

## Core, add-on or your own overlay?

Something every user could want belongs here, in the daemon or as an add-on that is off until enabled. Something
that only makes sense on your machine belongs in your own [overlay](docs/OVERLAY.md).

## Before a pull request

```bash
tools/check      # syntax, the contract, add-on, SSH, hold and install tests, the overlay example, the scrub check
```

It needs Linux with Python 3, bash and git, takes under a minute, never runs the installed daemon and never
touches the live system. It cannot prove that a machine sleeps and wakes. For a change to that, install it
log-only, read the journal, then arm it, and say in the pull request what you saw.

`tools/scrub-check` fails if a file holds a private address, a hardware address, a home directory or an email
address. Run it on every commit with `ln -s ../../tools/scrub-check .git/hooks/pre-commit`.

## Pull requests

- One logical change per pull request, with a test for a change in behaviour. The pull request template has the
  checklist.
- Update the docs and add a line under "Unreleased" in `CHANGELOG.md` when behaviour, an option or a setting
  changes.
- Commit messages say what and why, in the present tense. LF line endings (`.editorconfig` sets these).

## Guidelines

- **Doubt means in use.** A built-in signal that cannot be read must keep the machine awake.
- A change to what [docs/CONTRACT.md](docs/CONTRACT.md) promises is a new contract version.
- Read [docs/learnings.md](docs/learnings.md) before you change how a signal is read: several odd-looking rules
  are there because the obvious one failed.
- Never commit keys, tokens or other secrets, and never a real host name or address in a test.

## Licence of contributions

By contributing you agree that your contribution is licensed under the [MIT licence](LICENSE) of this repository.
You keep your copyright; the project's notice is "One Development and Server Auto Sleep contributors".
