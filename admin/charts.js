// Small SVG charts for the dashboard, no chart library. Colours come from
// CSS custom properties in style.css (--series-1..4, --status-*), so light
// and dark modes swap in one place. Every chart has a hover tooltip and a
// legend or direct labels; the page also shows the numbers as tables.

import { fmtMinutes } from './stats.js';

export const esc = (s) =>
  String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

/** One shared tooltip that follows the pointer over any [data-tip] mark. */
export function attachTooltip(root) {
  let tip = document.getElementById('viz-tip');
  if (!tip) {
    tip = document.createElement('div');
    tip.id = 'viz-tip';
    tip.setAttribute('role', 'tooltip');
    document.body.appendChild(tip);
  }
  root.addEventListener('pointermove', (e) => {
    const t = e.target.closest('[data-tip]');
    if (!t) { tip.style.display = 'none'; return; }
    tip.innerHTML = t.getAttribute('data-tip');
    tip.style.display = 'block';
    const x = Math.min(e.clientX + 14, window.innerWidth - tip.offsetWidth - 8);
    tip.style.left = `${x}px`;
    tip.style.top = `${e.clientY + 14}px`;
  });
  const hide = () => { tip.style.display = 'none'; };
  root.addEventListener('pointerleave', hide);
  window.addEventListener('scroll', hide, { passive: true });
}

function legend(items) {
  return `<div class="legend">${items
    .map(([label, color]) => `<span><i style="background:${color}"></i>${esc(label)}</span>`)
    .join('')}</div>`;
}

/** Rounded-top bar path anchored to the baseline. */
function barPath(x, y, w, h, r) {
  if (h <= 0) return '';
  r = Math.min(r, w / 2, h);
  return `M${x},${y + h}V${y + r}Q${x},${y} ${x + r},${y}H${x + w - r}Q${x + w},${y} ${x + w},${y + r}V${y + h}Z`;
}

/**
 * Stacked daily bars. [rows] are {date, total, <key>: minutes...}; a row
 * with total null is a day with no data (drawn as a gap with a tick).
 * [keys] are [key, label, cssColor] bottom to top.
 */
export function stackedBars(rows, keys) {
  const W = 720, H = 220, L = 44, B = 24, T = 8;
  const max = Math.max(60, ...rows.map((r) => r.total ?? 0));
  const step = max > 600 ? 240 : max > 240 ? 120 : 60;
  const top = Math.ceil(max / step) * step;
  const y = (m) => T + (H - T - B) * (1 - m / top);
  const slot = (W - L) / rows.length;
  const bw = Math.max(4, Math.min(18, slot - 4));
  let svg = '';
  for (let m = 0; m <= top; m += step) {
    svg += `<line class="grid" x1="${L}" x2="${W}" y1="${y(m)}" y2="${y(m)}"/>`;
    svg += `<text class="tick" x="${L - 6}" y="${y(m) + 4}" text-anchor="end">${m / 60}h</text>`;
  }
  rows.forEach((r, i) => {
    const x = L + i * slot + (slot - bw) / 2;
    if (i % Math.ceil(rows.length / 8) === 0) {
      svg += `<text class="tick" x="${x + bw / 2}" y="${H - 6}" text-anchor="middle">${esc(r.date.slice(5))}</text>`;
    }
    if (r.total == null) {
      svg += `<line class="gap" x1="${x}" x2="${x + bw}" y1="${y(0)}" y2="${y(0)}" data-tip="${esc(r.date)}<br>No data saved"/>`;
      return;
    }
    let base = 0;
    const segs = keys.filter(([k]) => (r[k] ?? 0) > 0);
    segs.forEach(([k, , color], j) => {
      const v = r[k];
      const y0 = y(base + v), h = y(base) - y0;
      // 2px surface gap between stacked segments; only the top segment is rounded.
      const hh = Math.max(0, h - (j > 0 ? 2 : 0));
      svg += j === segs.length - 1
        ? `<path d="${barPath(x, y0, bw, hh, 4)}" fill="${color}"/>`
        : `<rect x="${x}" y="${y0}" width="${bw}" height="${hh}" fill="${color}"/>`;
      base += v;
    });
    const tip = `<b>${esc(r.date)}</b> · ${fmtMinutes(r.total)}<br>` +
      keys.map(([k, label]) => `${esc(label)}: ${fmtMinutes(r[k] ?? 0)}`).join('<br>');
    svg += `<rect class="hit" x="${L + i * slot}" y="${T}" width="${slot}" height="${H - T - B}" data-tip="${tip}"/>`;
  });
  svg += `<line class="axis" x1="${L}" x2="${W}" y1="${y(0)}" y2="${y(0)}"/>`;
  return legend(keys.map(([, label, color]) => [label, color])) +
    `<svg viewBox="0 0 ${W} ${H}" class="chart" role="img" aria-label="Daily screen time">${svg}</svg>`;
}

/** Horizontal bars for counts (one series, so no legend). */
export function hBars(entries, { color = 'var(--series-1)', unit = '' } = {}) {
  if (!entries.length) return '<p class="muted">Nothing yet.</p>';
  const max = Math.max(...entries.map(([, v]) => v));
  return `<div class="hbars">${entries
    .map(([label, v]) => `<div class="hbar" data-tip="${esc(label)}: ${v}${unit}">
      <span class="hbar-label">${esc(label)}</span>
      <span class="hbar-track"><span class="hbar-fill" style="width:${(v / max) * 100}%;background:${color}"></span></span>
      <span class="hbar-value">${v}${unit}</span></div>`)
    .join('')}</div>`;
}

const LEVELS = { Low: ['good', 'L'], Medium: ['warning', 'M'], High: ['critical', 'H'] };

/** One cell per day: the risk level as colour plus a letter (never colour alone). */
export function riskStrip(days) {
  if (!days.length) return '<p class="muted">No risk results synced yet.</p>';
  const cells = days
    .map((d) => {
      const [status, letter] = LEVELS[d.level] ?? ['none', '?'];
      const tip = `<b>${esc(d.date)}</b> · ${esc(d.level)} (${Number(d.score ?? 0).toFixed(2)})<br>` +
        `${esc(d.model)}${(d.reasons ?? []).map((r) => `<br>· ${esc(r)}`).join('')}`;
      return `<span class="risk-cell status-${status}" data-tip="${tip}">${letter}</span>`;
    })
    .join('');
  return `<div class="risk-strip">${cells}</div>` +
    legend([['Low', 'var(--status-good)'], ['Medium', 'var(--status-warning)'], ['High', 'var(--status-critical)']]);
}
