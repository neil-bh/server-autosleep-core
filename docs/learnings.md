# Learnings: server-autosleep

Hard-won lessons, newest first, symptom, cause, fix/rule, evidence.
Search here before debugging.

## 2026-12-04: Jellyfin playback detection was silently off
- **Symptom:** `media=ERR(HTTPError)` on every cycle (noted 2026-11-19). The check fails open, so playback never held the box awake.
- **Cause:** Jellyfin 12.1 answers 401 to the `X-Emby-Token` header.
- **Rule:** send `Authorization: MediaBrowser Token="<key>"`. A persistent `ERR(...)` on a fail-open signal is a broken signal, not noise.
- **Evidence:** same key against `/Sessions`: old header 401, new header 200; `media_streaming()` from the deployed copy returns (E4). Not seen with something actually playing.

## 2026-11-19: a session file saying "busy" does not mean work is happening
- **Symptom (caught in review, before deploy):** the new busy rule would have held the box awake for up to 6 h behind a session stopped at a permission prompt.
- **Cause:** `~/.claude/sessions/<pid>.json` sets `status: busy` and `statusUpdatedAt` when a turn starts and does not refresh them while it runs, so a turn waiting on a person looks the same as one running a long tool.
- **Rule:** a busy status is believed only for a limited time (`CLAUDE_BUSY_MAX`, one hour), because nothing in the session file tells a waiting session from a working one. A setup with its own record of which sessions are waiting can pass them to `claude_session_count(waiting=...)` and afford a longer limit. Also: `tmux list-panes -a` lists a pane once per session showing its window, so a grouped viewer session (a web terminal attached to the same window) doubles it.
- **Evidence:** `tools/test-claude-signal` (E2); root readback from the deployed copy (E4).

## 2026-08-16: idle-but-open Claude sessions held the box awake for days
- **Symptom:** the box never suspended with several sessions open; `ad-hoc` counted ACTIVE off a write 0.8 min old while its last real turn was 3 days earlier.
- **Cause:** `claude_active_count()` used the transcript file mtime, and the harness writes bookkeeping rows (`system`, `file-history-snapshot`, `permission-mode`, `bridge-session`, `last-prompt`, …) into idle transcripts.
- **Rule:** `_last_real_activity()` tail-reads the transcript (128 KB) and takes the newest `user`/`assistant` row's timestamp. Never go back to mtime.

## 2026-07-13: the S5 warning cancelled its own poweroff, forever
- **Symptom:** the box never powered off and re-warned every cycle, burning a Claude turn each time (found 2026-07-11).
- **Cause:** injecting the `[server-autosleep] about to POWER OFF` text makes the pane write its transcript, which read as busy and cancelled the poweroff that sent it.
- **Rule:** inside a save-window, `is_busy(ignore_claude=…)` with `_s5_window_active()` treats transcript activity as the reply to our own warning. The decision log shows `claude=suppressed(S5-window)`. Human SSH input, load and `autosleep-hold on` still abort.

## 2026-07-04: the final poweroff nudge read as a broken promise
- **Cause:** the poweroff-cycle call reused the window-opening "in about {lead}" text seconds before `poweroff`.
- **Rule:** `notify_claude_shutdown(final=True)` for the last call in `s5_ready()`.

## 2026-07-04: resumes left no record
- **Cause:** `/run/server-autosleep/*` is wiped by the very S5 event you want to audit, and the sleep hook logged nothing.
- **Rule:** `system-sleep-autosleep` logs via `logger -t autosleep-sleephook`; `autosleep-selfcheck` rebuilds S3/S5 history from `journalctl` alone. `log()` emits every line twice (print + syslog), so count the syslog-tagged copy only.

## 2026-06: the save-warning reached nobody because the daemon is root
- **Cause:** a bare `tmux` from root talks to root's socket (`/tmp/tmux-0`, usually absent), not the user's (`/tmp/tmux-<uid>/default`).
- **Rule:** scan `/tmp/tmux-*/` and use `tmux -S <socket>`. `wall` and `ss` are fine as root.
