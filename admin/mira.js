// Mira's happy face, drawn like the app's MiraAvatar (lib/widgets/mira_pet.dart).
let n = 0;
export function miraSvg(title = 'Mira') {
  const g = `mira-body-${++n}`;
  return `<svg viewBox="0 0 100 100" role="img" aria-label="${title}">
  <defs><radialGradient id="${g}" cx="0.35" cy="0.3" r="0.8">
    <stop offset="0" stop-color="#f1efff"/><stop offset="1" stop-color="#8f88f0"/></radialGradient></defs>
  <path d="M36.7 31.5 Q13.9 4.9 13.9 42.9 Z M63.3 31.5 Q86.1 4.9 86.1 42.9 Z" fill="url(#${g})"/>
  <path d="M31 32.6 Q17.7 15.2 17.7 37.2 Z M69 32.6 Q82.3 15.2 82.3 37.2 Z" fill="#ffb3c7" fill-opacity=".8"/>
  <ellipse cx="50" cy="60" rx="39.9" ry="36.1" fill="url(#${g})"/>
  <ellipse cx="31" cy="69.2" rx="6.1" ry="3.4" fill="#ff8fab" fill-opacity=".45"/>
  <ellipse cx="69" cy="69.2" rx="6.1" ry="3.4" fill="#ff8fab" fill-opacity=".45"/>
  <circle cx="35.6" cy="57" r="6.5" fill="#fff"/><circle cx="64.4" cy="57" r="6.5" fill="#fff"/>
  <circle cx="35.6" cy="58.1" r="4.2" fill="#2d2a4a"/><circle cx="64.4" cy="58.1" r="4.2" fill="#2d2a4a"/>
  <circle cx="37.1" cy="56.2" r="1.3" fill="#fff"/><circle cx="65.9" cy="56.2" r="1.3" fill="#fff"/>
  <path d="M41.7 71.7 Q50 78.5 58.3 71.7" fill="none" stroke="#2d2a4a" stroke-width="3.4" stroke-linecap="round"/>
</svg>`;
}
