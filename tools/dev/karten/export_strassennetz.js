// Exportiert den heutigen Straßenplan (resources/city/street_plan.json) für die
// Ebene "Straßennetz (Spiel)" der Weltkarte (mockup/weltkarte.html).
// Aufruf: node tools/dev/karten/export_strassennetz.js -> mockup/weltkarte_strassennetz.js
'use strict';
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const plan = JSON.parse(fs.readFileSync(path.join(ROOT, 'resources/city/street_plan.json'), 'utf8'));

const r1 = (v) => Math.round(v * 10) / 10;
const xz = (q) => [r1(q[0]), r1(q.length > 2 ? q[2] : q[1])];
const line = (r) => ({ k: r.class || 'TRACK', n: r.name || '', p: r.points.map(xz) });
const data = {
  roads: plan.roads.map(line),
  tracks: plan.tracks.map((t) => ({ ...line(t), k: 'TRACK' })),
  bridges: plan.bridges.map((b) => ({ ...line(b), k: 'BRIDGE' })),
  plazas: plan.plazas.map((p) => ({
    n: p.name, c: xz(p.center), rx: p.kind === 'rund' ? p.radius : p.rx,
    ry: p.kind === 'rund' ? p.radius : p.ry, a: p.angle_deg || 0,
  })),
};
const out = '// Erzeugt von tools/dev/karten/export_strassennetz.js aus resources/city/street_plan.json. Nicht von Hand ändern.\n'
  + 'const STRASSENNETZ=' + JSON.stringify(data) + ';\n';
fs.writeFileSync(path.join(ROOT, 'mockup', 'weltkarte_strassennetz.js'), out);
console.log(`Straßennetz: ${data.roads.length} Straßen, ${data.tracks.length} Gleise, ${data.plazas.length} Plätze`);
