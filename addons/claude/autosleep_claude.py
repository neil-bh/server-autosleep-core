"""autosleep_claude — the Claude Code add-on for server-autosleep, as one library.

Three plug-ins use it (see the files beside it):
  checks.d/60-claude   a Claude session in a tmux pane has a real turn in its transcript lately
  checks.d/61-sess     a Claude session has a real event in its activity log, or says it is busy
  hooks.d/10-claude    before an S5 power-off, type a "save your work" message into every Claude
                       session, again to any session that appears during the window (asking the
                       daemon to restart the window for it), and once more as the machine goes.

Both checks are extra catches that fail open ('on-error: ignore') and are left out inside a save
window ('in-save-window: skip'): there, activity is the answer to the warning, not use.

Settings, in <config dir>/config (all optional):
  CLAUDE_ACTIVITY_IDLE  300    s. First check: how recent a transcript turn counts. 0 = check off.
  CLAUDE_EVENT_IDLE     600    s. Second check: how recent an activity-log event counts. 0 = off.
  CLAUDE_BUSY_MAX       21600  s. A "busy" session file older than this no longer counts. 0 = no limit.
  CLAUDE_USER_HOME      ""     Whose ~/.claude to read. "" = every user who owns a tmux server.
  NAME, HOST, HOLD_CMD         Used in the message text (the daemon's own keys).
"""
import datetime, glob, json, os, pwd, re, socket, stat, subprocess, sys, time

CONF_DIR = os.environ.get("AUTOSLEEP_CONFIG_DIR", "/etc/server-autosleep")
STATE_DIR = os.environ.get("AUTOSLEEP_STATE_DIR", "/run/server-autosleep")
CFG = {"CLAUDE_ACTIVITY_IDLE": 300, "CLAUDE_EVENT_IDLE": 600, "CLAUDE_BUSY_MAX": 21600, "CLAUDE_USER_HOME": "",
       "NAME": "server-autosleep", "HOST": "", "HOLD_CMD": "autosleep-hold"}

def load_config():
    """KEY=VALUE from the daemon's config file, by the daemon's rules (last one wins)."""
    try:
        for line in open(os.path.join(CONF_DIR, "config")):
            m = re.match(r"""\s*([A-Z0-9_]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s#]\S*))""", line)
            if m and m.group(1) in CFG:
                k = m.group(1); v = next(g for g in m.groups()[1:] if g is not None)
                CFG[k] = type(CFG[k])(v) if isinstance(CFG[k], int) else v
    except (OSError, ValueError):
        pass

def log(msg):
    if os.environ.get("AUTOSLEEP_NO_SYSLOG"):
        return
    try:
        import syslog
        syslog.openlog("autosleep-claude"); syslog.syslog(msg)
    except Exception:
        pass

def _fmt_dur(secs):
    """'27 min', '1h05m', '2h30m'."""
    secs = max(0, int(secs))
    if secs < 3600:
        return f"{secs // 60} min"
    h, m = divmod(secs // 60, 60)
    return f"{h}h{m:02d}m"

# ---- finding Claude sessions, and whether they are working -------------------
def _tmux_sockets():
    """Every live tmux server socket under /tmp/tmux-*/ (one dir per uid; the 'default' socket
    plus any custom-named ones). The daemon runs as ROOT, and a bare `tmux` only reaches the
    CURRENT uid's socket (root's own, which usually doesn't even exist) — so each user's server
    must be addressed explicitly with `-S <socket>`, else their Claude sessions are invisible
    and the save-warning silently reaches nobody."""
    socks = []
    try:
        dirs = glob.glob(os.environ.get("AUTOSLEEP_TMUX_DIRS", "/tmp/tmux-*"))   # the variable is for tests
    except Exception:
        return socks
    for d in dirs:
        try:
            for name in os.listdir(d):
                p = os.path.join(d, name)
                try:
                    if stat.S_ISSOCK(os.stat(p).st_mode):
                        socks.append(p)
                except Exception:
                    pass
        except Exception:
            pass
    return socks

def claude_panes():
    """Tokens ("<socket>\\t<pane_id>") for every tmux pane whose foreground command is EXACTLY
    'claude' — a running Claude Code session (never a shell/editor pane) — across ALL users'
    tmux servers. The daemon is root, so each server socket is queried explicitly via -S (see
    _tmux_sockets); a bare `tmux` would see only root's own (usually-absent) server. [] on total
    failure (best-effort; the caller fails open and keeps deferring rather than powering off
    blind). A per-socket error is logged and skipped, not fatal."""
    panes = []
    for sock in _tmux_sockets():
        try:
            out = subprocess.run(["tmux", "-S", sock, "list-panes", "-a", "-F",
                                  "#{pane_id}\t#{pane_current_command}"],
                                 capture_output=True, text=True, timeout=1).stdout
        except Exception as e:
            log(f"[S5] claude-pane scan failed for {sock} ({e!r})")
            continue
        panes.extend(_claude_pane_tokens(sock, out))
    return panes

def _claude_pane_tokens(sock, listing):
    """Tokens for the claude panes in one server's `list-panes -a` output, each pane ONCE.
    `list-panes -a` prints a pane once per SESSION showing its window, and a web
    terminal that attaches through a grouped session shows the same window again, so a pane being
    viewed that way is listed twice. s5_ready() already put the tokens in a set, so the S5 warning was
    never typed twice for this reason; what this fixes is every other caller seeing one pane as two
    (the activity count and its log line), and it keeps that true for any future caller."""
    tokens, seen = [], set()
    for line in listing.splitlines():
        parts = line.split("\t")
        if len(parts) == 2 and parts[1].strip() == "claude":
            pane_id = parts[0].strip()
            if pane_id not in seen:
                seen.add(pane_id)
                tokens.append(f"{sock}\t{pane_id}")
    return tokens

_ACTIVITY_TYPES = ("user", "assistant")   # transcript rows that mean REAL work (a turn), not bookkeeping

def _last_real_activity(jsonl_path):
    """Epoch of the most recent GENUINE message (a user/assistant turn) in a Claude transcript, or
    None. Scans only the TAIL (transcripts reach MBs) backward for the newest real row, IGNORING the
    harness's idle bookkeeping rows (system / file-history-snapshot / permission-mode / bridge-session
    / last-prompt / queue-operation / attachment). Those bookkeeping rows keep advancing the file's
    mtime on an idle-but-open session, so keying on mtime (the old behaviour) made an idle session
    read 'actively working' and held the box awake. Genuine work — interactive OR a quiet autonomous
    tool loop — always emits user/assistant turns, so it's still caught."""
    try:
        with open(jsonl_path, "rb") as f:
            f.seek(0, 2); size = f.tell()
            f.seek(max(0, size - 131072))                       # 128 KB tail comfortably covers recent turns
            lines = f.read().decode("utf-8", "replace").splitlines()
    except OSError:
        return None
    for line in reversed(lines):                                # newest first -> first real turn is the latest
        if '"user"' not in line and '"assistant"' not in line:  # cheap skip before the JSON parse
            continue
        try:
            row = json.loads(line)
        except ValueError:
            continue                                            # partial line from the seek, or garbage
        if row.get("type") in _ACTIVITY_TYPES and row.get("timestamp"):
            try:
                return datetime.datetime.fromisoformat(str(row["timestamp"]).replace("Z", "+00:00")).timestamp()
            except (ValueError, TypeError):
                return None
    return None

def claude_active_count(idle_thresh):
    """(n, detail) -- n = number of claude panes whose OWN session had a REAL user/assistant turn
    within idle_thresh seconds (see _last_real_activity), i.e. actively working even with zero
    keystrokes. A quiet long autonomous job (a Bash/Workflow tool loop, nobody typing) reads as idle
    to ssh_active_count/loadavg1 -- this is the signal that catches it, so `autosleep-hold` stops
    being the only thing standing between that job and a mid-run suspend. Keys on the last real TURN,
    NOT the transcript file mtime: an idle-but-open session still gets periodic bookkeeping writes
    that would otherwise read as 'active' and hold the box awake indefinitely (fixed 2026-08-16).
    Best-effort per-pane: any single pane erroring (bad cwd, no matching project dir, tmux hiccup) is
    skipped, never fatal -- fails toward UNDER-counting (idle). This function does NOT fail-safe-busy
    on error the way the other is_busy() blocks do -- see the caller."""
    active = 0
    total = 0
    now = time.time()
    for token in claude_panes():
        total += 1
        try:
            sock, pane_id = token.split("\t", 1)
            cwd = subprocess.run(
                ["tmux", "-S", sock, "display-message", "-p", "-t", pane_id, "#{pane_current_path}"],
                capture_output=True, text=True, timeout=1,
            ).stdout.strip()
            if not cwd:
                continue
            home = CFG["CLAUDE_USER_HOME"] or pwd.getpwuid(os.stat(sock).st_uid).pw_dir
            pdir = os.path.join(home, ".claude/projects", cwd.replace("/", "-"))
            files = glob.glob(os.path.join(pdir, "*.jsonl"))
            if not files:
                continue
            newest = max(files, key=os.path.getmtime)
            last_act = _last_real_activity(newest)
            if last_act is not None and (now - last_act) < idle_thresh:
                active += 1
        except Exception:
            continue
    return active, f"{active}/{total} panes active <{idle_thresh}s"

_EVENT_TYPES = ("UserPromptSubmit", "Tool", "SubagentStart", "SubagentStop", "Stop")
# Activity-log events that mean a session is DOING something. Deliberately not: Notification
# ("waiting for input" fires on an idle session), SessionStart/SessionEnd, Msg, AgentDone, and
# PreCompact/Compact (a session can be compacted while idle). Same lesson as _last_real_activity:
# never key on the file's mtime, only on rows that mean work.

def _scan_activity_log(path):
    """(last_real, waiting) from the tail of one activity log.
    last_real: epoch of the newest real event (see _EVENT_TYPES), or None.
    waiting: the short session ids ("sid") whose NEWEST row is a Notification, i.e. sessions that
    are stopped at a permission prompt or a question, waiting for a person."""
    try:
        with open(path, "rb") as f:
            f.seek(0, 2); size = f.tell()
            f.seek(max(0, size - 32768))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except OSError:
        return None, set()
    last_real, newest_ev = None, {}
    for line in reversed(lines):                       # newest first
        try:
            row = json.loads(line)
        except ValueError:
            continue
        if not isinstance(row, dict):
            continue
        sid = row.get("sid")
        if isinstance(sid, str) and sid not in newest_ev:
            newest_ev[sid] = row.get("ev")
        if last_real is None and row.get("ev") in _EVENT_TYPES:
            try:
                last_real = float(row["ts"])
            except (KeyError, TypeError, ValueError):
                pass
    return last_real, {sid for sid, ev in newest_ev.items() if ev == "Notification"}

def _stat_start(stat_text):
    """Start time (clock ticks since boot) from the text of /proc/<pid>/stat: field 22, counted
    after the LAST ')' because the command name (field 2) may itself contain spaces and brackets."""
    return stat_text.rsplit(")", 1)[1].split()[19]

def _proc_start(pid):
    """Start time of a live process (see _stat_start), or None if there is no such process."""
    try:
        with open(f"/proc/{int(pid)}/stat") as f:
            return _stat_start(f.read())
    except (OSError, IndexError, ValueError, TypeError):
        return None

def _claude_homes():
    """The home directories to look in for Claude Code session files: CLAUDE_USER_HOME if set, else
    the home of every user who owns a running tmux server. [] on any error (the caller fails open)."""
    if CFG["CLAUDE_USER_HOME"]:
        return [CFG["CLAUDE_USER_HOME"]]
    homes = []
    for sock in _tmux_sockets():
        try:
            h = pwd.getpwuid(os.stat(sock).st_uid).pw_dir
        except (OSError, KeyError):
            continue
        if h not in homes:
            homes.append(h)
    return homes

def claude_session_count(event_idle, busy_max, now=None):
    """(n, detail) -- n = Claude sessions in use by either rule:
      * its activity log (<home>/.local/state/claude-activity/<project-id>.jsonl) has a real event
        newer than event_idle seconds;
      * a session file (<home>/.claude/sessions/<pid>.json) says status "busy", its process is alive
        (and is the same process: start time matches), that status is younger than busy_max, and
        the session is not stopped waiting for a person (its newest activity row is a Notification:
        a permission prompt or a question keeps the turn open, so the status stays "busy", but
        nothing is running and S3 loses nothing).
    Stale files, dead pids and idle sessions count for nothing, so an open-but-idle session never
    holds the box awake. Best-effort per file; like claude_active_count this does NOT fail-safe-busy."""
    now = time.time() if now is None else now
    homes = _claude_homes()
    recent = 0
    waiting = set()
    for path in [p for h in homes for p in glob.glob(os.path.join(h, ".local/state/claude-activity", "*.jsonl"))]:
        ts, w = _scan_activity_log(path)
        waiting |= w
        if ts is not None and 0 <= (now - ts) < event_idle:
            recent += 1
    busy = 0
    for path in [p for h in homes for p in glob.glob(os.path.join(h, ".claude/sessions", "*.json"))]:
        try:
            with open(path) as f:
                d = json.load(f)
            if not isinstance(d, dict) or d.get("status") != "busy":
                continue
            start = _proc_start(d.get("pid"))
            if start is None:
                continue                                  # process gone: a stale file
            if d.get("procStart") is not None and str(d["procStart"]) != start:
                continue                                  # pid reused by another process
            since = float(d.get("statusUpdatedAt") or d.get("updatedAt") or 0) / 1000.0
            if busy_max > 0 and (now - since) > busy_max:
                continue                                  # "busy" for too long to believe
            if str(d.get("sessionId") or "")[:8] in waiting:
                continue                                  # stopped at a prompt, waiting for a person
            busy += 1
        except Exception:
            continue
    return max(recent, busy), f"{recent} recent<{event_idle}s,{busy} busy"


# ---- the save warning --------------------------------------------------------
def messages(lead):
    """(warning, final): the two texts typed into a Claude session."""
    host = CFG["HOST"] or os.environ.get("AUTOSLEEP_HOST") or socket.gethostname()
    warning = (f"[{CFG['NAME']}] This box ({host}) is about to POWER OFF to S5 (full cold boot) "
               f"in about {_fmt_dur(lead)} to save power — it has been idle. SAVE your working state to "
               "memory NOW: write the key state and next steps to your memory dir plus a MEMORY.md "
               "pointer, so you can resume cleanly after the cold boot. If you need MORE time — a large "
               f"save, or active work that must keep the box up — run `sudo {CFG['HOLD_CMD']} on <hours>` to "
               "cancel this poweroff. Wake after poweroff is via Wake-on-LAN; tmux restarts fresh.")
    final = (f"[{CFG['NAME']}] This box ({host}) is POWERING OFF to S5 (full cold boot) NOW "
             "to save power — the save window has elapsed. SAVE your working state to memory "
             "IMMEDIATELY: write the key state and next steps to your memory dir plus a MEMORY.md "
             "pointer, so you can resume cleanly after the cold boot. If you need more time, run "
             f"`sudo {CFG['HOLD_CMD']} on <hours>` right now — this may be your last chance before "
             "poweroff. Wake after poweroff is via Wake-on-LAN; tmux restarts fresh.")
    return warning, final

TYPE_FOR = 4.0   # s. The hook stops typing after this and carries on next cycle; the daemon kills it at 6.

def warn(panes, msg, deadline, done=None):
    """Type msg into each pane and press Enter, on that pane's own tmux server (-S: root cannot
    reach a user's server otherwise). Sent literally (send-keys -l), one tmux call a pane, each
    given 1 s. Stops at `deadline` (time.monotonic). Calls done(pane) after each one typed.
    Never raises. -> the panes it did not get to."""
    left = list(panes)
    while left and time.monotonic() < deadline:
        tok = left.pop(0)
        sock, _, pane = tok.partition("\t")
        if pane:
            try:
                subprocess.run(["tmux", "-S", sock, "send-keys", "-t", pane, "-l", msg, ";", "send-keys", "-t", pane, "Enter"],
                               check=False, timeout=1, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except Exception:
                pass                                 # a stuck server: it had its second; the pane still counts as tried
        if done:
            done(tok)
    return left

def _note_file(): return os.path.join(STATE_DIR, "s5_claude_panes")   # s5_*: the daemon removes it when the pending power-off ends

def _read_note():
    """{"warned": [...], "pending": [...]} for this window, or None if there is no usable note."""
    try:
        n = json.loads(open(_note_file()).read())
        return {"warned": set(n["warned"]), "pending": [p for p in n["pending"] if isinstance(p, str)]}
    except Exception:
        return None

def _write_note(note):
    tmp = _note_file() + ".tmp"
    with open(tmp, "w") as f:
        f.write(json.dumps({"warned": sorted(note["warned"]), "pending": note["pending"]}))
    os.replace(tmp, _note_file())

def hook(event):
    """The hooks.d entry point. So that no session is powered off un-warned:
      * the first time a pending power-off is shown ('s5-window-open'), warn EVERY session;
      * on later cycles, a session not yet warned (it started during the window, or was missed)
        gets the warning first, then everyone else gets it again, and the daemon is asked
        ('delay') to start a full window from now, unless it has said the cap is reached;
      * typing stops after TYPE_FOR seconds. Who has been typed to is noted pane by pane, so the
        next cycle carries on with the rest (nobody is typed to twice for it) and asks for a
        full window from then;
      * 's5-final': one last "it is happening now" message to every session, whenever a save
        window was held (with the window switched off nothing was promised, so nothing is said)."""
    t0 = time.monotonic()
    load_config()
    if event == "s5-window-open":
        try:
            lead = int(os.environ.get("AUTOSLEEP_LEAD_SECONDS", "0"))
        except ValueError:
            lead = 0
        if lead <= 0:
            return 0
        can_delay = os.environ.get("AUTOSLEEP_CAN_DELAY", "1") != "0"
        first = os.environ.get("AUTOSLEEP_WINDOW_AGE", "0") == "0"
        panes = set(claude_panes())
        note = _read_note()
        ask = False
        if note is None:                             # nobody warned yet in this window (or the note was lost)
            note = {"warned": set(), "pending": sorted(panes)}
            ask = not first                          # the window was already running: they need a full one
            log(f"[S5] warning {len(panes)} Claude session(s) to save before poweroff (window >={lead}s)")
        elif note["pending"]:                        # last cycle ran out of time: carry on
            note["pending"] = [p for p in note["pending"] if p in panes]
            ask = True
        else:
            new = panes - note["warned"]
            if new and can_delay:                    # the newcomers first, then a reminder to the rest
                note["pending"] = sorted(new) + sorted(panes - new)
                ask = True
                log(f"[S5] {len(new)} new Claude session(s) appeared: warning all, asking for a fresh save window (>={lead}s)")
        if note["pending"]:
            _write_note(note)
            def done(tok):
                note["pending"].remove(tok); note["warned"].add(tok); _write_note(note)
            rest = warn(list(note["pending"]), messages(lead)[0], t0 + TYPE_FOR, done)
            if rest:
                ask = True
                log(f"[S5] out of time with {len(rest)} Claude session(s) still to warn: carrying on next cycle")
        else:
            _write_note(note)
        if ask and can_delay:
            print("delay")
        return 0
    if event == "s5-final":
        if "AUTOSLEEP_WINDOW_AGE" not in os.environ:
            return 0                                 # no save window was held: nothing was promised
        panes = sorted(claude_panes())
        if panes:
            rest = warn(panes, messages(0)[1], t0 + TYPE_FOR)
            log(f"[S5] re-warned {len(panes) - len(rest)} of {len(panes)} Claude session(s) on the poweroff cycle (final save nudge)")
        return 0
    return 0

# ---- the two checks ----------------------------------------------------------
def check_active():
    load_config()
    if CFG["CLAUDE_ACTIVITY_IDLE"] <= 0:
        print("off"); return 0
    n, detail = claude_active_count(CFG["CLAUDE_ACTIVITY_IDLE"])
    print(detail)
    if n > 0:
        print(f"{n} Claude session(s) actively working (transcript activity)"); return 1
    return 0

def check_sessions():
    load_config()
    if CFG["CLAUDE_EVENT_IDLE"] <= 0:
        print("off"); return 0
    n, detail = claude_session_count(CFG["CLAUDE_EVENT_IDLE"], CFG["CLAUDE_BUSY_MAX"])
    print(detail)
    if n > 0:
        print(f"{n} Claude session(s) in use (activity log / busy status)"); return 1
    return 0
