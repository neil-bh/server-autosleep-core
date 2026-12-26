# Day-to-day use

Holding the machine awake, the status bar segment, and checking that it really slept.

[Back to the README](../README.md)

## Holding it awake

```bash
sudo autosleep-hold on         # 12 hours
sudo autosleep-hold on 3       # 3 hours
sudo autosleep-hold on inf     # until you turn it off
sudo autosleep-hold off
sudo autosleep-hold status
```

A hold ends by itself when its time is up, so a forgotten one cannot keep the machine awake for
ever. Holds live in `/run`, so they do not survive a reboot. A hold set during a save window
cancels the power-off.

**Each hold has an owner.** The machine stays awake while any hold is in force, and `off` ends
only your own, so one job or session cannot end another's by accident. A second `on` from the
same owner replaces that owner's time and leaves the others alone.

```bash
sudo autosleep-hold status               # every hold, its owner and the time left
sudo autosleep-hold on 6 --as backup     # a hold named "backup"
sudo autosleep-hold off --as backup      # end that one
sudo autosleep-hold off --all            # end every hold
```

![Real output of autosleep-hold on a test machine. Two holds are set, one named backup for 3 hours and one named render for 6 hours. Status lists both and marks backup as yours. Turning backup off leaves the machine held by render; turning render off ends the last hold.](images/screenshots/hold.png)

Without `--as`, the owner is the first of these that is set:

1. `AUTOSLEEP_HOLD_OWNER` in the environment of the shell, script or session that runs the
   command. It is found even though `sudo` clears the environment.
2. The name of the tmux session the command is run in.
3. Your user name.

So two tmux sessions each get their own hold with no extra typing, and a script can name its own
with `--as`. Owners stop accidents, not people: anyone who may run the command can pass `--as`
or `--all`.

## Status bar

`autosleep-statusline` prints a short segment for the tmux status bar:

```
set -g status-right '#(/usr/local/bin/autosleep-statusline) %H:%M'
```

![Real output of autosleep-statusline in four states: Awake Hold for 4h0m and Awake Hold with no end in amber, Idle 5m with S3 in 25m and Idle 45m in blue.](images/screenshots/statusline.png)

| Shows | Meaning |
|---|---|
| `⏻ Awake Hold for 3h51m` | A hold is set, with the time left. |
| `⏻ Awake Hold ∞` | A hold with no end. |
| `⏻ Idle 5m → S3 in 25m` | Idle, counting down to the suspend. |
| `⏻ Idle 45m` | Idle past the suspend point; the next run acts on it. |
| `⏻ → S5 (off) in 1m` | A save window is open: counting down to a power-off. Connect to cancel it. |
| `⏻ Busy` | Something is keeping it awake. The journal says what. |
| nothing | No run yet since boot. |

## Did it really sleep?

```bash
autosleep-selfcheck                    # the last 24 hours
autosleep-selfcheck --since yesterday
autosleep-selfcheck --boot             # this boot only
```

It reads the journal and lists each suspend, power-off and resume, with a count of each, so you
can see whether the machine went down and came back.
