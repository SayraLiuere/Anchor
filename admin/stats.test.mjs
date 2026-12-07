// Run: node --test admin/stats.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  agreement, dailySeries, fmtMinutes, isRated, localTime, logSummary, nudgeSummary, sumAgreement,
  toCsv, toDate, triggerCounts,
} from './stats.js';

const log = (o) => ({
  kind: 'episode', mood_rating: 3, perceived_stress: 3, craving_intensity: 3,
  trigger_category: [], continued_or_resisted: 'continued', ...o,
});

test('ratings from notification and evening-review answers are left out', () => {
  assert.equal(isRated(log({})), true);
  assert.equal(isRated(log({ nudge_id: 'n1', source: 'self' })), false);
  assert.equal(isRated(log({ source: 'review' })), false);
  const s = logSummary([
    log({ mood_rating: 1, perceived_stress: 5, continued_or_resisted: 'resisted' }),
    log({ source: 'review' }),
    log({ kind: 'checkIn', mood_rating: 5, perceived_stress: 1 }),
  ]);
  assert.deepEqual([s.total, s.episodes, s.checkIns, s.rated], [3, 2, 1, 2]);
  assert.equal(s.resistRate, 0.5);
  assert.equal(s.meanMood, 3);
  assert.equal(s.meanStress, 3);
});

test('trigger counts, most common first', () => {
  const c = triggerCounts([
    log({ trigger_category: ['boredom', 'stress'] }), log({ trigger_category: ['boredom'] }),
  ]);
  assert.deepEqual(c, [['boredom', 2], ['stress', 1]]);
});

test('nudges per type: answers and leaving within 10 minutes', () => {
  const s = nudgeSummary([
    { type: 'limit', response: 'stopped', left_within_10min: true },
    { type: 'limit', response: 'kept_going', left_within_10min: false },
    { type: 'limit' },
    { type: 'calendar', response: 'in_class' },
  ]);
  assert.deepEqual(s[0], {
    type: 'limit', fired: 3, answered: 2, answers: { stopped: 1, kept_going: 1 }, followed: 2, left10: 1,
  });
  assert.equal(s[1].type, 'calendar');
});

test('agreement rate matches the app (AgreementStats)', () => {
  const l = (answer, suggested, shown, source = 'user') =>
    ({ answer, suggested, suggestion_shown: shown, source });
  const a = agreement([
    l('boredom', 'boredom', true), l('stress', 'boredom', true),
    l('boredom', 'boredom', false), l('stress', 'boredom', false), l('reward', 'reward', false),
    l('stress', undefined, false), l('boredom', 'boredom', false, 'inferred'),
  ]);
  assert.deepEqual([a.shown, a.accepted, a.blind, a.blindAgreed, a.inferred, a.noSuggestion], [2, 1, 3, 2, 1, 1]);
  assert.equal(a.acceptRate, 0.5);
  assert.ok(Math.abs(a.agreementRate - 2 / 3) < 1e-9);
  const both = sumAgreement([a, a]);
  assert.equal(both.blind, 6);
  assert.ok(Math.abs(both.agreementRate - 2 / 3) < 1e-9);
  assert.equal(agreement([]).agreementRate, null);
});

test('daily series: gaps stay gaps; "other" is the rest of the total', () => {
  const s = dailySeries([
    { date: '2026-12-06', total_min: 200, social_min: 90, video_min: 30, games_min: 0 },
  ], '2026-12-07', 3);
  assert.deepEqual(s.map((d) => d.date), ['2026-12-05', '2026-12-06', '2026-12-07']);
  assert.equal(s[0].total, null);
  assert.deepEqual(s[1], { date: '2026-12-06', total: 200, social: 90, video: 30, games: 0, other: 80 });
});

test('times, minutes and CSV', () => {
  assert.equal(localTime({ local_time: '2026-12-06T21:40:00.000+08:00' }), '2026-12-06 21:40');
  assert.equal(toDate({ toDate: () => new Date(0) }).getTime(), 0);
  assert.equal(toDate('nope'), null);
  assert.equal(fmtMinutes(87), '1h 27m');
  assert.equal(fmtMinutes(null), '–');
  assert.equal(toCsv([{ a: 'x,y', b: ['p', 'q'] }, { a: 'say "hi"' }], ['a', 'b']),
    'a,b\n"x,y",p|q\n"say ""hi""",');
});
