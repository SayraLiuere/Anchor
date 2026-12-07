// Anchor admin dashboard: read-only views of the study's cloud data.
// Sign-in is an admin account (docs/firebase_setup.md step 5); the
// Firestore rules let admins read everything and write nothing.

import { miraSvg } from './mira.js';
import { attachTooltip, esc, hBars, riskStrip, stackedBars } from './charts.js';
import {
  agreement, dailySeries, fmtMinutes, hoursSince, isRated, localTime, logSummary, nudgeSummary, pct,
  sumAgreement, toCsv, toDate, triggerCounts,
} from './stats.js';

const COLLECTIONS = [
  'daily', 'logs', 'nudges', 'risk_daily', 'trigger_labels', 'plans', 'blocks', 'facts', 'notes', 'recaps',
];
const TRIGGERS = {
  boredom: 'Boredom', stress: 'Stress', avoidance: 'Avoidance', reward: 'Reward-seeking',
  lateNight: 'Late-night', urge: 'Notification / urge', other: 'Other',
};
const main = document.getElementById('main');
const bar = document.getElementById('session');
document.getElementById('brand-mark').innerHTML = miraSvg();
// Firebase JS SDK (loaded only when not in demo mode).
const SDK = 'https://www.gstatic.com/firebasejs/10.12.2';
let fb = {};
let db, auth;
let signedIn = false; // an admin is signed in (or demo mode)

// ---------- Start-up ----------

async function start() {
  if (new URLSearchParams(location.search).has('demo')) return startDemo();
  let config;
  try {
    ({ firebaseConfig: config } = await import('./firebase-config.js'));
  } catch {
    main.innerHTML = `<div class="card"><h2>Not set up yet</h2>
      <p>Copy <code>admin/firebase-config.example.js</code> to <code>admin/firebase-config.js</code>
      and paste your web app's config (docs/firebase_setup.md, step 7).</p></div>`;
    return;
  }
  const [a, au, fs] = await Promise.all([
    import(`${SDK}/firebase-app.js`), import(`${SDK}/firebase-auth.js`), import(`${SDK}/firebase-firestore.js`),
  ]);
  fb = { ...a, ...au, ...fs };
  const { initializeApp, getAuth, getFirestore, onAuthStateChanged } = fb;
  const app = initializeApp(config);
  auth = getAuth(app);
  db = getFirestore(app);
  attachTooltip(main);
  onAuthStateChanged(auth, (user) => {
    signedIn = false;
    if (user) checkAdmin(user); else showSignIn();
  });
  window.addEventListener('hashchange', route);
}

function showSignIn(message = '') {
  bar.innerHTML = '';
  main.innerHTML = `<form class="card signin" id="signin">
      <span class="signin-mira">${miraSvg()}</span>
      <h2>Researcher sign-in</h2>
      <p class="muted" style="text-align:center;margin:-8px 0 0">Read-only access to the Anchor study</p>
      <label>Email <input name="email" type="email" autocomplete="username" required></label>
      <label>Password <input name="password" type="password" autocomplete="current-password" required></label>
      <button type="submit">Sign in</button>
      <p class="error" role="alert">${esc(message)}</p>
    </form>`;
  document.getElementById('signin').addEventListener('submit', async (e) => {
    e.preventDefault();
    const f = new FormData(e.target);
    e.target.querySelector('button').disabled = true;
    try {
      await fb.signInWithEmailAndPassword(auth, f.get('email'), f.get('password'));
    } catch (err) {
      showSignIn(err.code === 'auth/invalid-credential' ? 'Wrong email or password.' : err.message);
    }
  });
}

async function checkAdmin(user) {
  bar.innerHTML = `<span>${esc(user.email)}</span> <button id="out">Sign out</button>`;
  document.getElementById('out').onclick = () => { cache.clear(); users = null; fb.signOut(auth); };
  let admin = null;
  let error = null;
  try {
    admin = await fb.getDoc(fb.doc(db, 'admins', user.uid));
  } catch (err) {
    error = err;
  }
  if (!admin?.exists()) {
    const why = error
      ? `Firestore refused the check (<code>${esc(error.code ?? error.message)}</code>). If it says
         <code>permission-denied</code>, publish <code>firebase/firestore.rules</code> (step 3).`
      : `No document <code>admins/${esc(user.uid)}</code> in project <code>${esc(db.app.options.projectId)}</code>.
         The document ID itself must be this UID (not a field inside an auto-ID document), and
         the collection must be named <code>admins</code> exactly.`;
    main.innerHTML = `<div class="card"><h2>Not an admin account</h2>
      <p>This account can't read study data (docs/firebase_setup.md, step 5).</p>
      <p>Your UID: <code>${esc(user.uid)}</code></p>
      <p>${why}</p></div>`;
    return;
  }
  signedIn = true;
  route();
}

/** index.html?demo: made-up participants, no Firebase calls at all. */
async function startDemo() {
  const { demo } = await import('./demo-data.js');
  users = demo.map((p) => p.user);
  for (const p of demo) cache.set(p.user.uid, p.data);
  signedIn = true;
  bar.innerHTML = '<span class="badge status-warning">Demo data, not real participants</span>';
  attachTooltip(main);
  window.addEventListener('hashchange', route);
  route();
}

// ---------- Data (read-only, cached for the session) ----------

let users = null;
const cache = new Map(); // uid -> {collection: [docs]}

async function loadUsers() {
  if (!users) {
    const snap = await fb.getDocs(fb.collection(db, 'users'));
    users = snap.docs.map((d) => ({ uid: d.id, ...d.data() }))
      .sort((a, b) => String(a.code).localeCompare(String(b.code), undefined, { numeric: true }));
  }
  return users;
}

async function loadParticipant(uid) {
  if (!cache.has(uid)) {
    const entries = await Promise.all(COLLECTIONS.map(async (c) => {
      const snap = await fb.getDocs(fb.collection(db, 'users', uid, c));
      return [c, snap.docs.map((d) => ({ id: d.id, ...d.data() }))];
    }));
    cache.set(uid, Object.fromEntries(entries));
  }
  return cache.get(uid);
}

// ---------- Routing ----------

function route() {
  if (!signedIn) return;
  const m = location.hash.match(/^#\/p\/(.+)$/);
  (m ? showParticipant(decodeURIComponent(m[1])) : showOverview()).catch((err) => {
    main.innerHTML = `<div class="card error">Could not load: ${esc(err.message)}</div>`;
  });
}

const loading = () => { main.innerHTML = '<p class="muted">Loading…</p>'; };
const fmtDate = (v) => { const d = toDate(v); return d ? d.toLocaleString() : '–'; };
const tile = (label, value, sub = '') =>
  `<div class="tile"><div class="tile-label">${esc(label)}</div><div class="tile-value">${esc(value)}</div>` +
  `<div class="tile-sub">${esc(sub)}</div></div>`;

function table(cols, rows, empty = 'Nothing yet.') {
  if (!rows.length) return `<p class="muted">${esc(empty)}</p>`;
  return `<div class="table-wrap"><table><thead><tr>${cols.map((c) => `<th>${esc(c)}</th>`).join('')}</tr></thead>
    <tbody>${rows.map((r) => `<tr>${r.map((v) => `<td>${v}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
}

// ---------- Overview ----------

async function showOverview() {
  loading();
  const list = await loadUsers();
  const data = await Promise.all(list.map((u) => loadParticipant(u.uid)));
  const now = new Date();
  const rows = list.map((u, i) => {
    const d = data[i];
    const logs = logSummary(d.logs);
    const nudges = d.nudges.length;
    const answered = d.nudges.filter((n) => n.response).length;
    const a = agreement(d.trigger_labels);
    const risk = [...d.risk_daily].sort((x, y) => x.date.localeCompare(y.date)).at(-1);
    const h = hoursSince(u.last_sync_at, now);
    return { u, d, logs, nudges, answered, a, risk, stale: h == null || h > 48, h };
  });
  const all = sumAgreement(rows.map((r) => r.a));
  const nudgeTotal = rows.reduce((s, r) => s + r.nudges, 0);
  const answeredTotal = rows.reduce((s, r) => s + r.answered, 0);

  main.innerHTML = `
    <h1>Study overview</h1>
    <div class="tiles">
      ${tile('Participants', list.length, `${rows.filter((r) => !r.stale).length} synced in the last 48 h`)}
      ${tile('Logs', rows.reduce((s, r) => s + r.logs.total, 0), `${rows.reduce((s, r) => s + r.logs.episodes, 0)} episodes`)}
      ${tile('Days of screen time', rows.reduce((s, r) => s + r.d.daily.length, 0), 'saved complete days')}
      ${tile('Nudges answered', pct(nudgeTotal ? answeredTotal / nudgeTotal : null), `${answeredTotal} of ${nudgeTotal}`)}
      ${tile('Review agreement', pct(all.agreementRate), `${all.blindAgreed} of ${all.blind} hidden suggestions`)}
      ${tile('Suggestion accepted', pct(all.acceptRate), `${all.accepted} of ${all.shown} shown`)}
    </div>
    <div class="card">
      <h2>Participants</h2>
      ${table(
        ['Code', 'Consent', 'Last sync', 'App', 'Days', 'Logs', 'Resisted', 'Nudges answered', 'Agreement', 'Latest risk'],
        rows.map((r) => [
          `<a href="#/p/${encodeURIComponent(r.u.uid)}">${esc(r.u.code)}</a>`,
          esc(fmtDate(r.u.consent_at)),
          `<span class="${r.stale ? 'warn' : ''}">${esc(fmtDate(r.u.last_sync_at))}${r.stale ? ' ⚠' : ''}</span>`,
          esc(r.u.app_version ?? '–'),
          r.d.daily.length,
          r.logs.total,
          pct(r.logs.resistRate),
          r.nudges ? `${r.answered} / ${r.nudges}` : '–',
          r.a.blind ? `${pct(r.a.agreementRate)} (n=${r.a.blind})` : '–',
          r.risk ? `<span class="badge status-${{ Low: 'good', Medium: 'warning', High: 'critical' }[r.risk.level] ?? 'none'}">${esc(r.risk.level)}</span> ${esc(r.risk.date)}` : '–',
        ]),
        'No participants have synced yet.',
      )}
      <p class="muted">⚠ = no sync in the last 48 hours. Agreement = hidden evening-review suggestions the participant matched on their own.</p>
      <button id="dl-all">Download everything (JSON)</button>
    </div>`;
  document.getElementById('dl-all').onclick = () =>
    download('anchor_study.json', JSON.stringify(list.map((u, i) => ({ user: u, ...data[i] })), jsonDates, 2), 'application/json');
}

// ---------- One participant ----------

async function showParticipant(uid) {
  loading();
  const u = (await loadUsers()).find((x) => x.uid === uid);
  if (!u) { main.innerHTML = '<div class="card">Participant not found. <a href="#/">Back</a></div>'; return; }
  const d = await loadParticipant(uid);
  const logs = [...d.logs].sort((a, b) => (toDate(b.timestamp) ?? 0) - (toDate(a.timestamp) ?? 0));
  const s = logSummary(logs);
  const lastDay = [...d.daily].map((x) => x.date).sort().at(-1) ?? new Date().toISOString().slice(0, 10);
  const series = dailySeries(d.daily, lastDay, 30);
  const withData = series.filter((r) => r.total != null);
  const avg = withData.length ? withData.reduce((a, r) => a + r.total, 0) / withData.length : null;
  const risk = [...d.risk_daily].sort((a, b) => a.date.localeCompare(b.date)).slice(-30);
  const a = agreement(d.trigger_labels);
  const prefs = u.preferences ?? {};

  main.innerHTML = `
    <p><a href="#/">← All participants</a></p>
    <h1>${esc(u.code)}</h1>
    <p class="muted">Consent ${esc(fmtDate(u.consent_at))} (v${esc(u.consent_version ?? '?')}) · last sync ${esc(fmtDate(u.last_sync_at))}
      · app ${esc(u.app_version ?? '–')} · data schema ${esc(u.data_schema ?? '–')} · ${esc(u.timezone_name ?? '')}</p>
    <div class="tiles">
      ${tile('Avg screen time', fmtMinutes(avg), `${withData.length} of the last 30 days saved`)}
      ${tile('Logs', s.total, `${s.episodes} episodes · ${s.checkIns} check-ins`)}
      ${tile('Resisted', pct(s.resistRate), 'of episodes')}
      ${tile('Mood · stress · urge', [s.meanMood, s.meanStress, s.meanUrge].map((x) => (x == null ? '–' : x.toFixed(1))).join(' · '), `from ${s.rated} rated logs`)}
      ${tile('Review agreement', pct(a.agreementRate), `${a.blindAgreed} of ${a.blind} hidden · ${a.inferred} inferred`)}
    </div>

    <div class="card"><h2>Screen time, last 30 days</h2>
      ${stackedBars(series, [
        ['social', 'Social', 'var(--series-1)'], ['video', 'Video', 'var(--series-2)'],
        ['games', 'Games', 'var(--series-3)'], ['other', 'Other apps', 'var(--series-4)'],
      ])}
      <details><summary>Table</summary>${table(['Date', 'Total', 'Social', 'Video', 'Games', 'Unlocks', 'Late night'],
        [...d.daily].sort((x, y) => y.date.localeCompare(x.date)).map((x) => [esc(x.date), fmtMinutes(x.total_min),
          fmtMinutes(x.social_min), fmtMinutes(x.video_min), fmtMinutes(x.games_min), x.unlocks ?? '–', fmtMinutes(x.late_night_min)]))}
      </details>
    </div>

    <div class="card"><h2>Risk level, last 30 results</h2>${riskStrip(risk)}</div>

    <div class="grid2">
      <div class="card"><h2>Triggers</h2>${hBars(triggerCounts(logs).map(([t, n]) => [TRIGGERS[t] ?? t, n]))}</div>
      <div class="card"><h2>Nudges</h2>${table(['Type', 'Fired', 'Answered', 'Answers', 'Left within 10 min'],
        nudgeSummary(d.nudges).map((n) => [esc(n.type), n.fired, n.answered,
          esc(Object.entries(n.answers).map(([k, v]) => `${k} ${v}`).join(', ') || '–'),
          n.followed ? `${n.left10} / ${n.followed}` : '–']), 'No nudges yet.')}</div>
    </div>

    <div class="card"><h2>Logs</h2>
      ${table(['When (local)', 'Kind', 'Triggers', 'Mood', 'Stress', 'Urge', 'Minutes', 'Outcome', 'App group', 'Block', 'Source'],
        logs.map((l) => {
          const r = isRated(l);
          return [esc(localTime(l)), l.kind === 'episode' ? 'Episode' : 'Check-in',
            esc((l.trigger_category ?? []).map((t) => TRIGGERS[t] ?? t).join(', ') || '–'),
            r ? l.mood_rating : '–', r ? l.perceived_stress : '–', r ? l.craving_intensity : '–',
            l.kind === 'episode' ? (l.perceived_duration ?? '–') : '', l.kind === 'episode' ? esc(l.continued_or_resisted) : '',
            esc(l.app_group ?? '–'), esc(l.block_type ?? '–'),
            esc(l.nudge_id ? 'notification' : l.source ?? 'log sheet')];
        }), 'No logs yet.')}
      <p class="muted">Ratings show "–" for answers given on a notification or in the evening review (no sliders were shown).</p>
    </div>

    <div>
      <div class="card"><h2>Evening review</h2>
        <p>Suggestion accepted: <b>${pct(a.acceptRate)}</b> (${a.accepted} of ${a.shown} shown) ·
          Agreement when hidden: <b>${pct(a.agreementRate)}</b> (${a.blindAgreed} of ${a.blind})</p>
        ${table(['Session start', 'Group', 'Minutes', 'Source', 'Suggested', 'Shown', 'Answer'],
          [...d.trigger_labels].sort((x, y) => String(y.start).localeCompare(String(x.start))).map((l) => [
            esc(String(l.start ?? '').slice(0, 16).replace('T', ' ')), esc(l.group), Math.round(l.minutes ?? 0),
            esc(l.source), esc(TRIGGERS[l.suggested] ?? l.suggested ?? '–'), l.suggestion_shown ? 'yes' : 'no',
            esc(TRIGGERS[l.answer] ?? l.answer)]), 'No evening reviews yet.')}
      </div>
      <div class="card"><h2>If-then plans</h2>
        ${table(['If', 'Then', 'Active', 'Brought up', 'Resisted'],
          d.plans.map((p) => [
            esc(p.trigger ? `feeling ${TRIGGERS[p.trigger] ?? p.trigger}` : `${p.from_hour}:00–${p.to_hour}:00`) +
              (p.block_type ? ` during ${esc(p.block_type)}` : ''),
            esc(p.action), p.active ? 'yes' : 'paused', p.times_offered ?? 0, p.times_helped ?? 0]), 'No plans yet.')}
      </div>
    </div>

    <div class="grid2">
      <div class="card"><h2>Schedule blocks</h2>
        ${table(['Title', 'Type', 'Time', 'Days', 'Quiet'],
          d.blocks.map((b) => [esc(b.title), esc(b.type), `${esc(b.start)}–${esc(b.end)}`,
            esc((b.weekdays ?? []).map((w) => 'MTWTFSS'[w - 1]).join('')), b.quiet ? 'yes' : '']), 'No blocks.')}
      </div>
      <div class="card"><h2>Settings</h2>
        ${table(['Setting', 'Value'], Object.entries(prefs).map(([k, v]) => [esc(k), esc(typeof v === 'object' ? JSON.stringify(v) : v)]))}
      </div>
    </div>

    <div class="grid2">
      <div class="card"><h2>Facts Mira remembers</h2>
        ${table(['Fact', 'Category'], d.facts.map((f) => [esc(f.text), esc(f.category)]), 'None shared.')}
        <p class="muted">Private facts never leave the phone.</p>
      </div>
      <div class="card"><h2>Day notes</h2>
        ${table(['Date', 'Label', 'Type'], d.notes.map((n) => [esc(n.date), esc(n.label), esc(n.type)]), 'None shared.')}
        <p class="muted">Health notes never leave the phone.</p>
      </div>
    </div>

    <div class="card"><h2>Download ${esc(u.code)}'s data</h2>
      <p>${COLLECTIONS.map((c) => `<button data-csv="${c}" ${d[c].length ? '' : 'disabled'}>${c}.csv (${d[c].length})</button>`).join(' ')}</p>
    </div>`;

  main.querySelectorAll('[data-csv]').forEach((b) => {
    b.onclick = () => {
      const c = b.dataset.csv;
      const rows = d[c].map((x) => (c === 'daily' ? { ...x, hours: JSON.stringify(x.hours ?? []) } : x));
      download(`${u.code}_${c}.csv`, toCsv(rows), 'text/csv');
    };
  });
}

// ---------- Helpers ----------

function jsonDates(_k, v) {
  return v && typeof v === 'object' && typeof v.toDate === 'function' ? v.toDate().toISOString() : v;
}

function download(name, text, type) {
  const url = URL.createObjectURL(new Blob([text], { type }));
  const a = Object.assign(document.createElement('a'), { href: url, download: name });
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

start();
