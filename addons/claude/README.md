# Claude Code add-on

For a machine that runs [Claude Code](https://claude.com/claude-code) sessions in tmux.

- **Two extra "in use" checks.** A session that is working keeps the machine awake even when
  nobody is typing: `claude=` looks at each tmux pane running `claude` for a real turn in its
  transcript in the last 5 minutes; `sess=` looks for a live session whose own status file
  (`~/.claude/sessions/`) says `busy`, which also catches a session that is not in tmux.
- **A save warning before a power-off.** A cold power-off loses the tmux server and every session
  in it. When one is pending, the add-on types a message into every Claude session asking it to
  save its state, and the daemon holds the power-off for the save window. A session that appears
  during the window is warned too and gets a full window (up to the daemon's 30-minute cap). Each
  session gets a last "it is happening now" message as the machine goes. A sleep (S3) loses
  nothing and is never warned.

`sudo autosleep-addon enable claude`

Settings, in `/etc/server-autosleep/config` (all optional):

| Key | Default | Meaning |
|---|---|---|
| `CLAUDE_ACTIVITY_IDLE` | `300` | Seconds a transcript turn counts for. `0` turns the first check off. |
| `CLAUDE_SESSION_CHECK` | `1` | `0` turns the second check off. |
| `CLAUDE_BUSY_MAX` | `3600` | A `busy` status older than this no longer counts. A session stopped at a question still says `busy`, so this is also how long an unanswered question can keep the machine up. |
| `CLAUDE_USER_HOME` | empty | Whose `~/.claude` to read. Empty: every user who owns a tmux server. |
| `POWEROFF_WARN_LEAD` | `600` | The daemon's save window (seconds) when the machine never suspended. |
| `ESCALATE_WARN_LEAD` | `120` | The daemon's save window after a sleep. |

Both checks are left out while a save window is open: a warned session writes to its transcript,
and counting that as use would cancel the very power-off that caused it. Both give way on an
error, so a problem here never keeps the machine up; the hold command
(`autosleep-hold on <hours>`) is the reliable way to keep it awake, and the warning says so.

What it does goes to the journal: `journalctl -t autosleep-claude`.
