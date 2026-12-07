// Pure calculations for the admin dashboard (no Firebase, no DOM), so they
// can be tested with `node --test admin/stats.test.mjs`. Field names follow
// docs/database_design.html and lib/services/cloud_sync.dart.

/** Firestore Timestamp, ISO string or Date -> Date (or null). */
export function toDate(v) {
  if (v == null) return null;
  if (v instanceof Date) return v;
  if (typeof v.toDate === 'function') return v.toDate();
  if (typeof v === 'string') {
    const d = new Date(v);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  if (typeof v.seconds === 'number') return new Date(v.seconds * 1000);
  return null;
}

/** The participant's local wall-clock time of a log ("2026-12-06 21:40"). */
export function localTime(log) {
  const s = log.local_time;
  if (typeof s === 'string' && s.length >= 16) return s.slice(0, 10) + ' ' + s.slice(11, 16);
  const d = toDate(log.timestamp);
  return d ? d.toISOString().slice(0, 16).replace('T', ' ') : '';
}

/**
 * False for answers given without the rating sliders (notification buttons,
 * D2/D3; evening review, D5): their mood, stress and urge are defaults.
 * Same rule as LogEntry.rated in the app.
 */
export function isRated(log) {
  return log.nudge_id == null && log.source !== 'nudge' && log.source !== 'review';
}

const mean = (xs) => (xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : null);

/** Headline numbers for a participant's logs. */
export function logSummary(logs) {
  const episodes = logs.filter((l) => l.kind === 'episode');
  const rated = logs.filter(isRated);
  return {
    total: logs.length,
    episodes: episodes.length,
    checkIns: logs.length - episodes.length,
    resistRate: episodes.length
      ? episodes.filter((l) => l.continued_or_resisted === 'resisted').length / episodes.length
      : null,
    meanMood: mean(rated.map((l) => l.mood_rating)),
    meanStress: mean(rated.map((l) => l.perceived_stress)),
    meanUrge: mean(rated.map((l) => l.craving_intensity)),
    rated: rated.length,
  };
}

/** Trigger -> count, most common first. */
export function triggerCounts(logs) {
  const counts = new Map();
  for (const l of logs) for (const t of l.trigger_category ?? []) counts.set(t, (counts.get(t) ?? 0) + 1);
  return [...counts.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]));
}

/**
 * Per nudge type: how many fired, how many were answered, the answers, and
 * how often the user left the app within 10 minutes (D3 follow-up).
 */
export function nudgeSummary(nudges) {
  const byType = new Map();
  for (const n of nudges) {
    const t = n.type ?? 'unknown';
    if (!byType.has(t)) byType.set(t, { type: t, fired: 0, answered: 0, answers: {}, followed: 0, left10: 0 });
    const s = byType.get(t);
    s.fired++;
    if (n.response) {
      s.answered++;
      s.answers[n.response] = (s.answers[n.response] ?? 0) + 1;
    }
    if (n.left_within_10min != null) {
      s.followed++;
      if (n.left_within_10min) s.left10++;
    }
  }
  return [...byType.values()].sort((a, b) => b.fired - a.fired);
}

/**
 * Evening review (D5): how often the user's own answer matched the history's
 * suggestion. Shown: accepted the suggestion. Hidden (about 1 in 5): picked
 * the same trigger on their own - the agreement rate. Same rule as
 * AgreementStats in lib/services/review.dart.
 */
export function agreement(labels) {
  const r = { shown: 0, accepted: 0, blind: 0, blindAgreed: 0, inferred: 0, noSuggestion: 0 };
  for (const l of labels) {
    if (l.source === 'inferred') { r.inferred++; continue; }
    if (l.source !== 'user') continue;
    if (l.suggested == null) { r.noSuggestion++; continue; }
    const same = l.suggested === l.answer;
    if (l.suggestion_shown) {
      r.shown++;
      if (same) r.accepted++;
    } else {
      r.blind++;
      if (same) r.blindAgreed++;
    }
  }
  r.acceptRate = r.shown ? r.accepted / r.shown : null;
  r.agreementRate = r.blind ? r.blindAgreed / r.blind : null;
  return r;
}

/** Adds up several agreement() results (study-wide). */
export function sumAgreement(list) {
  const r = { shown: 0, accepted: 0, blind: 0, blindAgreed: 0, inferred: 0, noSuggestion: 0 };
  for (const a of list) for (const k of Object.keys(r)) r[k] += a[k];
  r.acceptRate = r.shown ? r.accepted / r.shown : null;
  r.agreementRate = r.blind ? r.blindAgreed / r.blind : null;
  return r;
}

/** Screen-time groups drawn in the daily chart; the rest is "other apps". */
export const chartGroups = ['social', 'video', 'games'];

/**
 * The last [days] days ending at [end] ("yyyy-mm-dd"), oldest first, with
 * minutes per chart group and "other" (total minus those). Missing days are
 * present with null so gaps show as gaps, not as zero use.
 */
export function dailySeries(daily, end, days = 30) {
  const byDate = new Map(daily.map((d) => [d.date, d]));
  const out = [];
  const last = new Date(end + 'T00:00:00Z');
  for (let i = days - 1; i >= 0; i--) {
    const date = new Date(last.getTime() - i * 86400000).toISOString().slice(0, 10);
    const d = byDate.get(date);
    if (!d) { out.push({ date, total: null }); continue; }
    const parts = Object.fromEntries(chartGroups.map((g) => [g, d[`${g}_min`] ?? 0]));
    const named = chartGroups.reduce((a, g) => a + parts[g], 0);
    out.push({ date, total: d.total_min ?? 0, ...parts, other: Math.max(0, (d.total_min ?? 0) - named) });
  }
  return out;
}

/** "1h 27m" / "45m". */
export function fmtMinutes(m) {
  if (m == null) return '–';
  const r = Math.round(m);
  return r >= 60 ? `${Math.floor(r / 60)}h ${r % 60}m` : `${r}m`;
}

export function pct(x) {
  return x == null ? '–' : `${Math.round(x * 100)}%`;
}

/** Rows -> CSV text. Values that are arrays are joined with "|". */
export function toCsv(rows, columns) {
  const cell = (v) => {
    if (v == null) return '';
    if (Array.isArray(v)) v = v.join('|');
    if (v instanceof Date) v = v.toISOString();
    if (typeof v === 'object' && typeof v.toDate === 'function') v = v.toDate().toISOString();
    if (typeof v === 'object') v = JSON.stringify(v);
    const s = String(v);
    return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const cols = columns ?? [...new Set(rows.flatMap((r) => Object.keys(r)))];
  return [cols.join(','), ...rows.map((r) => cols.map((c) => cell(r[c])).join(','))].join('\n');
}

/** Hours since the last sync; null when never synced. */
export function hoursSince(v, now = new Date()) {
  const d = toDate(v);
  return d ? (now.getTime() - d.getTime()) / 3600000 : null;
}
