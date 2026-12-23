# Plug-in contract, version 1

`autosleepd` can be extended without editing it. A **check** adds a reason to stay awake. A **hook**
is told when the machine is about to sleep, about to power off, or back up.

This document is the contract. `tools/test-contract` tests the rules in it, and the gate runs that
test. Anything not written here may change. A change to what is written here is a new contract
version, and a new major version of the project.

## Where plug-ins live

| | Directory | Config key |
|---|---|---|
| Checks | `/etc/server-autosleep/checks.d/` | `CHECKS_DIR` |
| Hooks | `/etc/server-autosleep/hooks.d/` | `HOOKS_DIR` |

A plug-in is a regular file with an execute bit, in any language. Files run in name order, so
start names with two digits: `20-backup-running`. A name that starts with `.` or ends with `~` is
ignored. To turn a plug-in off, remove its execute bit.

The daemon runs as root, so it refuses a plug-in that someone else could have changed: the file
and its directory must be owned by root (or by the user the daemon runs as) and must not be
writable by group or others, and the file must not be a symbolic link. A refused check counts as an
error that means busy, whatever its header says. A refused hook is not run. Both are logged. The
same goes for a plug-in directory that exists but cannot be read; only a directory that does not
exist means "no plug-ins".

## What every plug-in is given

No arguments for a check; the event name as the only argument for a hook. Standard input is empty,
standard error is discarded, the working directory is `/`. The environment is exactly this, plus
the extra variables listed for hooks:

| Variable | Value |
|---|---|
| `AUTOSLEEP_CONTRACT` | `1`, the version of this contract |
| `AUTOSLEEP_CONFIG_DIR` | the config directory |
| `AUTOSLEEP_STATE_DIR` | the state directory (cleared at every boot) |
| `AUTOSLEEP_HOST` | this machine's name |
| `AUTOSLEEP_ARMED` | `1` if the daemon is armed, `0` if it only logs |
| `PATH` | `/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin` |
| `LANG` | `C.UTF-8` |

**Time and background work.** The daemon waits for the plug-in itself to exit, not for its output
to close. A plug-in runs in its own process group, and the whole group is killed as soon as the
plug-in exits or runs past its time limit, so nothing it started in the background survives it. To
start work that must outlive the plug-in, hand it to systemd: `systemd-run --no-block <command>`.

Only the first 4 KB of standard output is read.

## Checks

Every cycle (once a minute), and once more just before the daemon acts, each check is asked: is this
machine in use?

| Exit status | Meaning |
|---|---|
| `0` | not in use |
| `1` | in use: stay awake |
| anything else, killed for running over, could not start | error |

A check written in Python must catch its own errors and exit `2`: an uncaught Python error exits
`1`, which says busy.

**Output.** Blank lines are skipped. The first line of standard output is the detail shown in the journal line as
`name=detail`, where `name` is the file name without its leading digits and extension (the whole
file name if that short name is already taken by another check or a built-in one). When the
check says busy, an optional second line is the reason shown in full; without it the reason is
`check name: detail`. Lines are cut to 160 characters and `|` becomes `/`.

**Extra variable.** `AUTOSLEEP_IN_SAVE_WINDOW` is `1` while a power-off save window is open, else `0`.

**Header.** A check that is a script may set three things in comment lines within its first 40
lines. Each is optional.

```
# on-error: ignore
# in-save-window: skip
# timeout: 3
```

| Line | Values | Default | Meaning |
|---|---|---|---|
| `on-error` | `busy`, `ignore` | `busy` | What an error means. `busy` keeps the machine awake and says so in the journal. `ignore` sits the check out for this cycle. Use `ignore` only for a signal that is a bonus on top of others. |
| `in-save-window` | `run`, `skip` | `run` | `skip` leaves the check out while a power-off save window is open. Use it for a signal that the warning itself would trip (a session that reacts to being warned must not cancel the power-off that warned it). |
| `timeout` | seconds | `PLUGIN_TIMEOUT` (3) | How long this check may run. |

A line for one of these three keys with anything else after the colon (a value not in this table, a
unit, a trailing comment) is an error that means busy, whatever `on-error` says, and the check is
not run. A mistyped header can never quietly change what a check means.

**Order.** The first busy answer wins and later checks are not run. The built-in order is: manual
hold, media playback, SSH input, load, Claude Code sessions. A check whose file name sorts before
`50` runs before the SSH and load checks; all others run after the built-in ones.

**Time limit for all checks together:** 5 seconds a pass, counting only the time the checks themselves run. A check that gets less time than its own
limit is cut short at the end of the pass, and one that gets no time is an error.

### Example

```sh
#!/bin/sh
# /etc/server-autosleep/checks.d/20-backup-running
# on-error: ignore
if pgrep -x restic >/dev/null; then
  echo "restic running"
  exit 1
fi
echo "no backup"
exit 0
```

## Hooks

A hook is run with one argument, the event:

| Event | When | `AUTOSLEEP_STATE` |
|---|---|---|
| `pre-suspend` | Armed, just before suspending. The wake alarm for the re-check is already set. | `asleep-s3` |
| `s5-window-open` | Armed, once a cycle while a power-off is pending. The first call has `AUTOSLEEP_WINDOW_AGE=0`. | not set |
| `s5-final` | Armed, just before powering off. | `off-s5` |
| `resume` | The machine is up: after a boot, and after a wake that it stays up from. Also in log-only mode. | `online` |

Extra variables: `AUTOSLEEP_EVENT` (always); `AUTOSLEEP_DETAIL` and `AUTOSLEEP_IDLE_SECONDS` for
`pre-suspend` and `s5-final`; `AUTOSLEEP_DETAIL` for `resume`; `AUTOSLEEP_WINDOW_AGE` (seconds
since this power-off first became due), `AUTOSLEEP_LEAD_SECONDS` (the length of the save window)
and `AUTOSLEEP_CAN_DELAY` (`1`, or `0` once asking for time is no use) for `s5-window-open`.
`s5-final` also gets `AUTOSLEEP_WINDOW_AGE` when a save window was held for this power-off.

**The save window.** Before any power-off the daemon waits one save window (`ESCALATE_WARN_LEAD`
seconds after a sleep, `POWEROFF_WARN_LEAD` when the machine never suspended), with or without
hooks, and shows the pending power-off to the hooks every cycle. With the window set to `0` there
is no wait and no `s5-window-open` event. A hook that needs to remember something about a window
(who it has warned, say) may keep it in a file named `s5_<something>` in `AUTOSLEEP_STATE_DIR`:
the daemon removes every `s5_*` file there when the pending power-off ends, whichever way.

**A hook can never stop the machine going down, and can slow it by seconds at most.** Each hook may
run for `PLUGIN_TIMEOUT` (3) seconds, and the hooks in one run of the daemon share 10 seconds of running time: 10 for all
`resume` hooks, and 10 for all the others, so a `resume` hook that keeps failing cannot use up the
time of the hooks for a power-off. A hook that fails, hangs or is skipped for lack of time is logged and otherwise
ignored. A hook may set its own limit with a `# timeout: N` line, as a check does;
the 10 seconds for all hooks still holds. Keep hooks short; for slow work see "Time and background work" above.

**`resume` is repeated until it works.** A hook is run with `resume` every cycle until it has exited
`0` once, then not again until the next sleep or boot. So a hook whose far end is briefly out of
reach should exit non-zero and will get another go a minute later. The wake that the daemon gives
itself to re-check before powering off does not count as `resume` unless the machine stays up.

**Asking for time before a power-off.** At `s5-window-open` a hook may print a line:

```
delay
delay 90
```

`delay` asks that the power-off wait one full save window from now; `delay N` asks for `N` seconds.
Only a hook that then exits `0` is listened to. The daemon grants it within two limits:

- never more than one save window from the moment of asking; a larger `N` is cut to that;
- not at all once the power-off has been pending longer than one save window plus 30 minutes: it
  then goes ahead whatever anyone asks. So a hook that asks every cycle can hold the power-off for
  one save window plus 30 minutes, and one cycle.

A hook that wants more than that should set a hold (`autosleep-hold on <hours>`), which is the
supported way to keep the machine up.

### Example

```sh
#!/bin/sh
# /etc/server-autosleep/hooks.d/50-notify
case "$1" in
  pre-suspend|s5-final) msg="$AUTOSLEEP_HOST going down ($AUTOSLEEP_STATE)" ;;
  resume)               msg="$AUTOSLEEP_HOST is back" ;;
  *)                    exit 0 ;;
esac
curl -fsS -m 3 -d "$msg" https://ntfy.example.com/my-topic >/dev/null
```
