#!/usr/bin/env node
/*
 * autosleep-kuma-suppress — pause/resume the Uptime Kuma monitors of services on this box.
 *
 * WHY: the box suspends (S3) and powers off (S5) when idle (see autosleepd).
 * Any Uptime Kuma monitor pointed at a service it hosts (a media server, say)
 * therefore reads "down" every time the box sleeps — a false
 * alarm. autosleepd calls this on each power transition to PAUSE
 * those monitors before the box goes down and RESUME them when it comes back, so a
 * DOWN only alerts when the box is actually meant to be up.
 *
 * Uptime Kuma has no REST API for pause/resume — it is socket.io only — so this
 * speaks the same socket.io protocol Kuma's own web UI uses (louislam/uptime-kuma
 * v2). No Kuma container restart is involved (that would blip every other
 * monitor); this is a live pause, exactly like clicking Pause in the UI.
 *
 * Usage:  autosleep-kuma-suppress <pause|resume|status|probe>
 *   pause/resume  act on every monitor matching the selection (tag and/or name)
 *   status        list the matching monitors and their active flag (no change)
 *   probe         connect UNAUTHENTICATED and print Kuma's version (transport test)
 *
 * Config: /etc/server-autosleep/kuma.conf (mode 600, KEY=VALUE — see kuma.conf.example).
 *   Absent / no creds -> no-op, exit 0 (the feature stays dark until configured).
 *
 * Contract (it runs on autosleepd's suspend/poweroff critical path):
 *   - NEVER hangs: a hard self-timeout abandons the run and exits 0.
 *   - NEVER a hard failure that could wedge the daemon: an unreachable or
 *     misconfigured Kuma is logged and treated as a no-op (fail-open).
 */
'use strict';
const fs = require('fs');

const CONF = process.env.AUTOSLEEP_KUMA_CONF ||
  `${process.env.AUTOSLEEP_CONFIG_DIR || '/etc/server-autosleep'}/kuma.conf`;
const HARD_TIMEOUT_MS = parseInt(process.env.AUTOSLEEP_KUMA_TIMEOUT_MS || '12000', 10);
const action = (process.argv[2] || '').toLowerCase();

function log(msg) { try { process.stderr.write(`[autosleep-kuma-suppress] ${msg}\n`); } catch (e) {} }
function done(code) { process.exit(code); }

if (!['pause', 'resume', 'status', 'probe'].includes(action)) {
  log('usage: autosleep-kuma-suppress <pause|resume|status|probe>');
  done(2);
}

// Fail-open hard stop: whatever happens downstream, never run past this.
const hardStop = setTimeout(() => {
  log(`hard timeout (${HARD_TIMEOUT_MS}ms) — abandoning, fail-open`);
  done(3);   // 3 = couldn't act (see exit-code contract at bottom)
}, HARD_TIMEOUT_MS);
hardStop.unref();

// ---- config -------------------------------------------------------------
function parseConf(path) {
  let raw;
  try { raw = fs.readFileSync(path, 'utf8'); } catch (e) { return null; }
  const cfg = {};
  for (const line of raw.split(/\r?\n/)) {
    const s = line.trim();
    if (!s || s.startsWith('#')) continue;
    const i = s.indexOf('=');
    if (i < 0) continue;
    const k = s.slice(0, i).trim();
    let v = s.slice(i + 1).trim();
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) v = v.slice(1, -1);
    cfg[k] = v;
  }
  return cfg;
}

let cfg = parseConf(CONF);
if (cfg === null) {
  if (action === 'probe') { cfg = {}; }        // probe needs no config — use defaults
  else { log(`config ${CONF} absent/unreadable — feature dark, no-op`); done(3); }
}

const url = (cfg.KUMA_URL || 'http://127.0.0.1:3001').replace(/\/+$/, '');
const user = cfg.KUMA_USER || '';
const pass = cfg.KUMA_PASS || '';
const totp = cfg.KUMA_TOTP || '';
const tagWanted = (cfg.KUMA_TAG || 'autosleep').trim();
const namesWanted = (cfg.KUMA_NAMES || '')
  .split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
const transports = cfg.KUMA_TRANSPORT ? [cfg.KUMA_TRANSPORT] : ['websocket'];

if (action !== 'probe' && (!user || !pass)) {
  log(`KUMA_USER/KUMA_PASS not set in ${CONF} — feature dark, no-op`);
  done(3);
}

// ---- socket.io ----------------------------------------------------------
let io;
try { ({ io } = require('socket.io-client')); }
catch (e) { log(`socket.io-client not installed (${e.message}) — no-op`); done(3); }

const socket = io(url, { transports, reconnection: false, timeout: 6000, forceNew: true });

let finished = false;
function finish(code, msg) {
  if (finished) return;
  finished = true;
  if (msg) log(msg);
  try { socket.close(); } catch (e) {}
  clearTimeout(hardStop);
  setTimeout(() => done(code), 50); // let the disconnect flush
}

socket.on('connect_error', (e) => finish(3, `connect_error: ${e && e.message} — fail-open`));
socket.io.on('error', (e) => finish(3, `transport error: ${e && e.message} — fail-open`));

// Kuma emits 'info' (version etc.) right after connect, before login.
socket.on('info', (i) => {
  if (action === 'probe') {
    const v = (i && i.version) ? `v${i.version}` : 'reachable (v2, no version in info)';
    finish(0, `Kuma ${v} at ${url} — connected OK (tz ${i && i.serverTimezone})`);
  }
});

let monitorList = null;
socket.on('monitorList', (list) => { monitorList = list; tryProceed(); });

let loggedIn = false;
socket.on('connect', () => {
  if (action === 'probe') return; // only want the 'info' event
  socket.emit('login', { username: user, password: pass, token: totp }, (res) => {
    if (!res || !res.ok) {
      const why = res && res.tokenRequired
        ? '2FA required — set KUMA_TOTP (or use an admin account without 2FA)'
        : (res && res.msg) || 'unknown';
      finish(3, `login failed: ${why} — fail-open`);
      return;
    }
    loggedIn = true;
    tryProceed();
  });
});

function matches(mon) {
  if (!mon) return false;
  if (namesWanted.length && namesWanted.some((n) => (mon.name || '').toLowerCase().includes(n))) return true;
  if (tagWanted && Array.isArray(mon.tags) && mon.tags.some((t) => t && (t.name === tagWanted))) return true;
  return false;
}

let proceeding = false;
function tryProceed() {
  if (proceeding || !loggedIn || monitorList === null) return;
  proceeding = true;

  const mons = Object.values(monitorList).filter(matches);
  if (!mons.length) {
    finish(0, `no monitors matched (tag='${tagWanted}', names=[${namesWanted.join(',')}]) — nothing to ${action}`);
    return;
  }

  if (action === 'status') {
    for (const m of mons) log(`#${m.id} "${m.name}" active=${m.active}`);
    finish(0, `status: ${mons.length} monitor(s) matched`);
    return;
  }

  const evt = action === 'pause' ? 'pauseMonitor' : 'resumeMonitor';
  let pending = mons.length;
  let failures = 0;
  for (const m of mons) {
    socket.emit(evt, m.id, (res) => {
      if (!res || !res.ok) { failures++; log(`${action} #${m.id} "${m.name}" failed: ${res && res.msg}`); }
      else { log(`${action}d #${m.id} "${m.name}"`); }
      if (--pending === 0) finish(failures ? 1 : 0, `${action}: ${mons.length - failures}/${mons.length} ok`);
    });
  }
}

/* Exit codes: 0 = applied (or nothing to do / status / probe); 1 = partial (some
 *   monitors failed); 2 = bad usage; 3 = couldn't act (Kuma unreachable, login
 *   failed, missing creds/deps, or hard timeout — always fail-open). autosleepd
 *   advances its dedup stamp only on rc 0, so rc 1/3 retries the next awake cycle. */
