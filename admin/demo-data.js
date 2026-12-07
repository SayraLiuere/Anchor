// Made-up participants for index.html?demo: lets you check the layout without
// Firebase. Never mixed with real data (the page shows a "Demo data" banner
// and makes no Firebase calls in this mode).

function rng(seed) {
  let s = seed;
  return () => ((s = (s * 1103515245 + 12345) % 2147483648) / 2147483648);
}

const TRIG = ['boredom', 'stress', 'avoidance', 'reward', 'lateNight', 'urge'];

function participant(code, seed, days) {
  const r = rng(seed);
  const end = new Date('2026-12-06T00:00:00Z');
  const daily = [], logs = [], nudges = [], risk = [], labels = [];
  for (let i = days - 1; i >= 0; i--) {
    if (r() < 0.08) continue; // a missing day
    const date = new Date(end.getTime() - i * 86400000).toISOString().slice(0, 10);
    const social = Math.round(40 + r() * 140), video = Math.round(20 + r() * 120), games = Math.round(r() * 60);
    const total = social + video + games + Math.round(60 + r() * 120);
    daily.push({ date, total_min: total, social_min: social, video_min: video, games_min: games,
      unlocks: Math.round(40 + r() * 80), late_night_min: Math.round(r() * 90), opens: 100 });
    const score = Math.min(0.95, total / 700);
    risk.push({ date, level: score > 0.66 ? 'High' : score > 0.4 ? 'Medium' : 'Low', score,
      model: 'Random Forest (100 trees)', reasons: ['About ' + (total / 60).toFixed(1) + 'h of screen time a day'] });
    for (let k = 0; k < 1 + Math.floor(r() * 3); k++) {
      const hour = 8 + Math.floor(r() * 15);
      const t = TRIG[Math.floor(r() * TRIG.length)];
      const viaNudge = r() < 0.25, viaReview = !viaNudge && r() < 0.2;
      logs.push({ id: `${code}-${date}-${k}`, kind: r() < 0.85 ? 'episode' : 'checkIn',
        local_time: `${date}T${String(hour).padStart(2, '0')}:15:00.000+08:00`, timestamp: `${date}T${String(hour).padStart(2, '0')}:15:00Z`,
        mood_rating: 1 + Math.floor(r() * 5), perceived_stress: 1 + Math.floor(r() * 5), craving_intensity: 1 + Math.floor(r() * 5),
        trigger_category: viaNudge ? [] : [t], perceived_duration: Math.round(10 + r() * 50),
        continued_or_resisted: r() < 0.4 ? 'resisted' : 'continued', app_group: ['social', 'video', 'games'][Math.floor(r() * 3)],
        block_type: r() < 0.3 ? 'class' : null, ...(viaNudge ? { nudge_id: 'n', source: 'self' } : {}),
        ...(viaReview ? { source: 'review' } : {}) });
    }
    if (r() < 0.7) {
      const resp = r() < 0.6 ? (r() < 0.5 ? 'stopped' : 'kept_going') : null;
      nudges.push({ id: `${code}-n-${date}`, type: ['limit', 'session', 'heads_up', 'calendar'][Math.floor(r() * 4)],
        response: resp, left_within_10min: resp ? r() < 0.55 : undefined });
    }
    if (r() < 0.5) {
      const sug = TRIG[Math.floor(r() * 3)], shown = r() > 0.2;
      labels.push({ id: `${code}-l-${date}`, group: 'video', start: `${date}T21:00:00.000+08:00`, minutes: 20 + r() * 40,
        source: r() < 0.15 ? 'inferred' : 'user', suggested: sug, suggestion_shown: shown,
        answer: r() < 0.7 ? sug : TRIG[Math.floor(r() * TRIG.length)], worst: true });
    }
  }
  const last = new Date(end.getTime() - (seed % 3) * 86400000 * 2);
  return {
    user: { uid: `demo-${code}`, code, consent_at: '2026-11-20T09:00:00Z', consent_version: '1.0',
      last_sync_at: last.toISOString(), app_version: '1.0.0+1', data_schema: 11, timezone_name: '+08',
      preferences: { limits: { social: 60, video: 90, games: 60, total: 300 }, sessionMinutes: 30, reminderHour: 21 } },
    data: {
      daily, logs, nudges, risk_daily: risk, trigger_labels: labels,
      plans: [{ id: 'p1', trigger: 'boredom', action: 'take a short walk', active: true, times_offered: 4, times_helped: 2 },
        { id: 'p2', from_hour: 23, to_hour: 1, action: 'put the phone on the charger', active: true, times_offered: 2, times_helped: 1 }],
      blocks: [{ title: 'Data Mining', type: 'class', start: '09:00', end: '11:00', weekdays: [1, 3], quiet: false }],
      facts: [{ text: 'A walk helps when stressed', category: 'whatHelps' }],
      notes: [{ date: '2026-12-05', label: 'Gentle evening', type: 'plan' }],
      recaps: [],
    },
  };
}

export const demo = [participant('P01', 7, 30), participant('P02', 19, 24), participant('P03', 42, 12)];
