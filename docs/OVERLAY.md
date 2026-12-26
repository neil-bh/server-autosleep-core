# Customising Server Auto Sleep with an overlay

Server Auto Sleep is published as a **core**: this repository. It is the whole product, and it holds nothing that
belongs to one person or one machine. Everything that is yours (your settings, your own checks and hooks, the
add-ons you turn on) can live in a second, private repository that sits on top of the core: an **overlay**. You
never have to fork the core or edit its files to make it yours.

You do not need one to use Server Auto Sleep: installing it and editing `/etc/server-autosleep/config` is enough.
An overlay pays off when you want that setup in version control, repeatable, and tested against a core version you
chose.

## How the core works

A systemd timer runs `autosleepd` once a minute. It asks whether the machine is in use, and if it has been idle
for long enough it suspends it and, if you allow it, later powers it off. The [README](../README.md#how-it-works)
has the full picture. What matters here is where the core reads something from outside itself:

| The core reads | From | When absent |
|---|---|---|
| settings | `/etc/server-autosleep/config`, one `KEY=VALUE` per line, read again on every run | the daemon's built-in defaults: it suspends only and never powers off |
| your checks ("is it in use?") | executable files in `/etc/server-autosleep/checks.d/` | only the built-in signals count |
| your hooks (told about sleep, power-off and wake) | executable files in `/etc/server-autosleep/hooks.d/` | nobody is told |
| bundled add-ons | copied into those two folders by `autosleep-addon enable NAME` | all off |
| add-on keys | files that you create, such as `/etc/server-autosleep/jellyfin.key` and `kuma.conf` | that add-on does nothing |
| permission to act | the file `/etc/server-autosleep/armed` | it only logs what it would do |
| the name in messages | the config keys `HOST` and `SERVICE_TITLE` | the hostname, and "Server Auto Sleep" |

These are the core's **extension points**. The rules for checks and hooks are a versioned contract,
[CONTRACT.md](CONTRACT.md), with a test for them in the gate. The [CHANGELOG](../CHANGELOG.md) says when an
extension point changes.

## What an overlay is

A small private git repository of your own, holding only your differences from the core:

- **a pin**: the exact core commit your overlay is tested against;
- **your values** for the core's settings;
- **your additions**: checks and hooks that only make sense on your machine, and the list of add-ons you use;
- **one install script** that puts the pinned core and your differences together.

An overlay holds no copy of the core's code. If you need the core itself to behave differently, that is a change to
the core: open an issue or a pull request ([CONTRIBUTING.md](../CONTRIBUTING.md)), and everyone gets it.

If you work with a coding agent such as Claude Code, the overlay is also the place to run it: a session opened in
your overlay repository can write your checks, change your settings and move the pin, and the core stays as
published. Its instructions and notes about your machine stay in the private repository too.

## How an overlay is applied over the core

In the order that [the example's install script](../examples/overlay/overlay/install.sh) does it:

1. **Pin and export.** The overlay names a core commit. The script exports exactly that commit to a temporary folder
   and installs from there, so uncommitted edits, or a core checkout that somebody updated, never reach the machine.
2. **Overwrite the settings.** The overlay's `config` becomes `/etc/server-autosleep/config`. An earlier file that
   differs is kept beside it under a dated name, the script names the settings you are dropping, and a failure later on
   puts the earlier file back. If your `config` names no network card (`NIC`), the one already installed is kept. Any
   other key you leave out gets the daemon's built-in default.
3. **Install the core** with its own `install.sh`: programs, systemd units and the bundled add-ons, all off.
4. **Add on.** The add-ons you listed are enabled, then your own checks and hooks are copied into `checks.d/` and
   `hooks.d/`; only the executable ones are run. They must be copies, not links: the daemon refuses a symbolic link, and any file that someone other
   than root could change. Files run in name order. A check can add a reason to stay awake; it cannot overrule a
   built-in one. To replace a bundled check, switch the original off (leave its add-on out, or use its setting) and
   add yours under a name of its own.

**What an overlay must not overwrite:** the programs in `/usr/local/bin`, the systemd units and the files under
`/usr/local/lib/server-autosleep`. The next install replaces them. It should not create the `armed` file either:
arming is a decision for a person who has [tested the wake](../README.md#test-before-you-arm).

## Example: the maintainer's own overlay

The maintainer runs Server Auto Sleep through a private overlay. It is not published, but this is what it holds, as
a model for yours:

| In the overlay | What it does |
|---|---|
| `overlay/install.sh` | Holds the pinned core commit and the settings for a new machine: which network card wakes it, the idle times, whether power-off is on, and how much traffic makes a port-forwarding SSH connection count as use. It installs the pinned core, enables all four add-ons and copies in the check below. It leaves an existing config alone, keeps an armed machine armed, and disarms it if Wake-on-LAN is not switched on at the card. |
| `overlay/checks.d/62-sess-activity` | A check of its own. It reads an activity log that only that machine has, to tell a coding session that is working from one that is waiting for a person. It reuses the `claude` add-on's library and takes the place of one of that add-on's checks, which a setting switches off. |
| `overlay/tools/test-sess-activity` | Tests for that check, including that it can say "not in use". |
| `homeassistant/` | The maintainer's own version of the `homeassistant` add-on's package: a wake button, sensors and a dashboard card. |
| `reconnect/` | A small companion service that has nothing to do with the core: it opens the owner's work sessions again after a cold boot. An overlay is a good home for such things. |
| `tools/check` | The overlay's gate: the syntax of every file, the tests above, and that the pinned commit exists in the core. |
| `docs/` | Private notes: decisions, plans and the state of that machine. |

Keys are not in it. The Jellyfin key, the Uptime Kuma login and the webhook address exist only on the machine, and the
installer says which ones to add by hand.

The example in this repository differs in three ways. The pin has a file of its own, and the config is overwritten on
every install, so the repository is always the truth. And it does not disarm a machine whose Wake-on-LAN is off at the
card: the core's installer prints a warning if it could not switch it on, so read what it says.

## Start your own overlay

[`examples/overlay/`](../examples/overlay/) is a small working overlay. Copy it into a repository of your own beside
the core:

```bash
git clone https://github.com/neil-bh/server-autosleep-core.git
mkdir my-autosleep-overlay && cd my-autosleep-overlay && git init
cp -r ../server-autosleep-core/examples/overlay/. .
printf 'CORE_DIR=../server-autosleep-core\nCORE_REF=%s\n' \
  "$(git -C ../server-autosleep-core rev-parse HEAD)" > overlay/CORE
```

Then:

1. Edit `overlay/config`, list the add-ons you want in `overlay/addons`, and put your own checks and hooks in
   `overlay/checks.d/` and `overlay/hooks.d/`. The example check, `20-backup-running`, is there to be replaced.
   If the machine already runs Server Auto Sleep, start from its config:
   `cp /etc/server-autosleep/config overlay/config`, and take out any line that holds a key or a webhook address.
2. Look before you install. This stages every file and starts nothing:

   ```bash
   overlay/install.sh --root /tmp/autosleep-staged
   ```
3. Install, and watch what it decides:

   ```bash
   sudo overlay/install.sh
   journalctl -t autosleepd -f
   ```

A first install only logs. Follow [Test before you arm](../README.md#test-before-you-arm) before you create the
`armed` file.

Keep the overlay **private** if it holds host names, addresses or anything else about your systems, and keep keys out
of it altogether. A setting that is itself a secret, such as `HA_STATE_WEBHOOK`, needs care with this example,
because the config is overwritten on every install: have your copy of `install.sh` add that line from a root-only file
on the machine.

## Updating to a new core version

1. `git -C ../server-autosleep-core pull`, and read the core's [CHANGELOG](../CHANGELOG.md) for changes to the
   extension points.
2. Move the pin: put the new commit in `overlay/CORE`.
3. Stage it with `--root` if you want to look first, then run `sudo overlay/install.sh`. Enabled add-ons are refreshed
   from the new core at the same time.
4. Read the journal for a few minutes: the machine keeps its armed state, so an armed machine stays armed.
5. To go back, restore the previous pin and run the install script again.

A check, hook or add-on that you take out of the overlay stays installed until you remove it: delete the file from
`/etc/server-autosleep/checks.d/` or `hooks.d/`, or run `sudo autosleep-addon disable NAME`.

## Contributing to the core while keeping your overlay private

Having an overlay does not stop you contributing, and contributing never exposes your overlay. The two live in
separate repositories, and a pull request to the core contains core files only.

**Which repository does a change belong in?**

| The change | Where it goes |
|---|---|
| A fix or feature anyone running the product would want | the core, by pull request |
| A new setting, hook or extension point your overlay needs | the core, by pull request, so every overlay can use it |
| Your addresses, names, branding, choices and small personal commands | your overlay |

A quick test: if the change names your machine, your people or your accounts, it is overlay. If a stranger would
benefit from it, it is core.

**How to work on a core change with your overlay in place**

1. Fork the core on GitHub and make a branch in your fork.
2. Point your overlay's pin at a commit on that branch, run your install script, and use the change on your own setup.
3. Run the core's own checks against the plain core, with no overlay applied, as [CONTRIBUTING.md](../CONTRIBUTING.md)
   describes. A change must work for someone who has no overlay at all.
4. Open the pull request from your fork. Leave your overlay out of it: describe your use case in words, without your
   host names or other private values.
5. When it is merged, move your pin to the merged commit on the upstream core and install again. Your overlay is back
   on the public core, now with your change in it.

If the core is missing something your overlay needs, please do not patch your copy of the core: local patches are lost
at the next update. Open an issue or a pull request for the extension point instead.
