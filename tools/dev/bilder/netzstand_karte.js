// Übersichtskarte "Netzstand": Weltkarte aus tools/dev/karten/weltkarte_daten.js mit dem
// heutigen Straßenplan (resources/city/street_plan.json) darin. Zeigt, was im
// Spiel gebaut ist und was nur geplant ist.
// Aufruf: node tools/dev/bilder/netzstand_karte.js  -> docs/referenz/netzstand_karte.svg
'use strict';
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..', '..', '..');
const W = require(path.join(ROOT, 'tools', 'dev', 'karten', 'weltkarte_daten.js'));
const plan = JSON.parse(fs.readFileSync(path.join(ROOT, 'resources/city/street_plan.json'), 'utf8'));

const HALF = 5000, PX = 1000, S = PX / (2 * HALF);
const X = (x) => ((x + HALF) * S).toFixed(1);
const Y = (z) => ((z + HALF) * S).toFixed(1);
const pts = (p) => p.map((q) => X(q[0]) + ',' + Y(q[1])).join(' ');
const out = [];
const w = (s) => out.push(s);
const BUILT = ['MAIN', 'BOULEVARD', 'COLLECTOR', 'GRID', 'HIGHWAY', 'RAMP'];

w(`<svg xmlns="http://www.w3.org/2000/svg" width="${PX + 300}" height="${PX}" viewBox="0 0 ${PX + 300} ${PX}" font-family="Helvetica,Arial,sans-serif">`);
w(`<rect width="${PX + 300}" height="${PX}" fill="#0a0910"/>`);
// Gelände als Höhenstufen (100 m Raster)
const STEP = 100;
for (let z = -HALF; z < HALF; z += STEP) {
  for (let x = -HALF; x < HALF; x += STEP) {
    const h = W.H(x + STEP / 2, z + STEP / 2);
    const t = Math.max(0, Math.min(1, (h - 120) / 900));
    const c = Math.round(14 + t * 70), b = Math.round(18 + t * 90);
    w(`<rect x="${X(x)}" y="${Y(z)}" width="${STEP * S + 0.3}" height="${STEP * S + 0.3}" fill="rgb(${c},${c + 4},${b})"/>`);
  }
}
for (const L of W.LAKE_POLY) w(`<polygon points="${pts(L.p)}" fill="#1d5f80" opacity="0.9"/>`);
for (const R of W.RIV) if (R.s) w(`<polyline points="${pts(R.s)}" fill="none" stroke="#22e7ff" stroke-width="${R.creek ? 1 : 3}" opacity="0.7"/>`);
// Stadtteile
for (const d of W.DISTRICTS) {
  const p = d.pts || (d.rect ? W.rectPts(d.rect) : W.blob(...d.blob));
  const col = W.KIND[d.k].color;
  w(`<polygon points="${pts(p)}" fill="${col}" fill-opacity="0.10" stroke="${col}" stroke-opacity="0.6" stroke-width="1" stroke-dasharray="4 3"/>`);
  if (!d.inner && d.name.indexOf('Mitte') < 0) {
    const c = W.centroid(p);
    w(`<text x="${X(c[0])}" y="${Y(c[1])}" fill="${col}" font-size="10" text-anchor="middle" opacity="0.9">${d.name}</text>`);
  }
}
// Mockup-Straßen (nur geplant)
const STY = {
  highway: ['#ffe14a', 4, ''], road: ['#c9c2e8', 2, '6 4'], track: ['#b8a0ff', 1.2, '2 3'],
  closed: ['#c6ff2a', 1.5, '1 3'], rail: ['#ff8bf0', 1.5, '8 3'], cable: ['#ffd34a', 1.5, '3 3'],
};
for (const r of W.ROADS) {
  const [c, sw, da] = STY[r.k];
  w(`<polyline points="${pts(r.pts)}" fill="none" stroke="${c}" stroke-width="${sw}" ${da ? `stroke-dasharray="${da}"` : ''} opacity="0.85"/>`);
}
// Straßenplan der Stadt: gebaut (Autoklassen) und im Plan, aber noch nicht gebaut
w(`<rect x="${X(-452)}" y="${Y(-452)}" width="${904 * S}" height="${904 * S}" fill="#0a0910" opacity="0.6" stroke="#ff2fd0" stroke-width="1.5"/>`);
for (const r of plan.roads) {
  const built = BUILT.includes(r.class);
  const p = r.points.map((q) => [q[0], q.length > 2 ? q[2] : q[1]]);
  w(`<polyline points="${pts(p)}" fill="none" stroke="${built ? '#ff2fd0' : '#7cff4f'}" stroke-width="${built ? 1.4 : 0.8}" ${built ? '' : 'stroke-dasharray="2 2"'}/>`);
}
for (const p of W.PLACES) w(`<circle cx="${X(p.p[0])}" cy="${Y(p.p[1])}" r="4" fill="${p.ghost ? '#555' : '#ffc070'}"/><text x="${+X(p.p[0]) + 6}" y="${+Y(p.p[1]) + 3}" fill="#e8e2ff" font-size="9">${p.name}</text>`);
for (const l of W.LABELS.filter((l) => l.s >= 240)) w(`<text x="${X(l.p[0])}" y="${Y(l.p[1])}" fill="${l.c}" font-size="${l.s >= 400 ? 22 : 15}" font-weight="700" text-anchor="middle" opacity="0.8">${l.t}</text>`);
// Legende
const LX = PX + 20;
const leg = [
  ['#ff2fd0', 3, '', 'Gebaut: Autostraßen Neontal-Mitte, Südstraße, A1-Stück'],
  ['#7cff4f', 2, '2 2', 'Im Plan, noch nicht gebaut: Gassen, Wohnstr.'],
  ['#7cff4f', 2, '2 2', '(Park-, Schotter-, Waldwege gebaut, ohne Autos)'],
  ['#ffe14a', 4, '', 'Nur Mockup: Autobahn A1 Kronbahn'],
  ['#c9c2e8', 2, '6 4', 'Nur Mockup: Landstraßen'],
  ['#b8a0ff', 1.2, '2 3', 'Nur Mockup: Feldwege'],
  ['#c6ff2a', 1.5, '1 3', 'Nur Mockup: gesperrt (Sperrzone)'],
  ['#ff8bf0', 1.5, '8 3', 'Nur Mockup: Bahn'],
  ['#ffd34a', 1.5, '3 3', 'Nur Mockup: Seilbahn Kronhöhe'],
];
w(`<text x="${LX}" y="40" fill="#e8e2ff" font-size="16" font-weight="700">Netzstand 2026-11-18</text>`);
w(`<text x="${LX}" y="60" fill="#bbbbcc" font-size="11">Welt 10 × 10 km, 1 px = 10 m</text>`);
leg.forEach(([c, sw, da, t], i) => {
  const y = 95 + i * 26;
  w(`<line x1="${LX}" y1="${y}" x2="${LX + 30}" y2="${y}" stroke="${c}" stroke-width="${sw}" ${da ? `stroke-dasharray="${da}"` : ''}/>`);
  w(`<text x="${LX + 38}" y="${y + 4}" fill="#e8e2ff" font-size="11">${t}</text>`);
});
w(`<text x="${LX}" y="${95 + leg.length * 26 + 10}" fill="#bbbbcc" font-size="11">Gelände hell = hoch (120–1 020 m)</text>`);
w('</svg>');
const file = path.join(ROOT, 'docs/referenz/netzstand_karte.svg');
fs.writeFileSync(file, out.join('\n'));
console.log('geschrieben:', file, out.length, 'Elemente');
