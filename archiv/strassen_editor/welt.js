// Weltkarte als Hintergrund (resources/world/world_map.json + heightmap.f32):
// Gelände, Gewässer, Landnutzung, Bezirke, Weltstraßen, Orte. Je Ebene schaltbar.
"use strict";

const Welt = (() => {
  let daten = null;
  let relief = null; // Canvas mit schattiertem Gelände
  let meta = null;
  const LAND = {
    field: "#3a2c18", meadow: "#1d3322", forest: "#17301f", dead: "#2b2a26", waste: "#3a2a1c", salt: "#6d6458",
  };
  const BEZIRK = {
    center: "#22e7ff", core: "#ff2fd0", docks: "#22e7ff", housing: "#a05cff", industry: "#ff6a2a",
    rich: "#ffe14a", slum: "#6d6458", suburb: "#7cff4f",
  };
  const STRASSE = { highway: ["#ffe14a", 12], road: ["#c9c2e8", 6], track: ["#6d6458", 3],
    rail: ["#ff8bf0", 4], cable: ["#22e7ff", 2], closed: ["#3a3448", 4] };

  async function laden() {
    try {
      const r = await fetch("/api/welt");
      if (!r.ok) return;
      daten = await r.json();
      meta = daten.heightmap;
      const h = await fetch("/api/hoehe");
      if (h.ok) relief = reliefBild(new Float32Array(await h.arrayBuffer()), meta);
      zeichnen();
    } catch (_) { /* ohne Server keine Weltkarte */ }
  }

  // Höhen -> Farbe mit Hangschattierung (Licht von Nordwest).
  function reliefBild(hoehe, m) {
    const n = m.size, c = document.createElement("canvas");
    c.width = n; c.height = n;
    const ctx = c.getContext("2d"), img = ctx.createImageData(n, n);
    const stufen = [[0, [15, 21, 23]], [0.25, [21, 30, 34]], [0.45, [26, 35, 49]], [0.65, [37, 50, 70]],
      [0.85, [52, 68, 94]], [1, [154, 166, 196]]];
    for (let j = 0; j < n; j++) {
      for (let i = 0; i < n; i++) {
        const k = j * n + i, v = hoehe[k];
        const t = (v - m.min) / (m.max - m.min);
        let farbe = stufen[0][1];
        for (let s = 1; s < stufen.length; s++) {
          if (t <= stufen[s][0]) {
            const a = stufen[s - 1], b = stufen[s], f = (t - a[0]) / (b[0] - a[0]);
            farbe = a[1].map((x, q) => x + (b[1][q] - x) * f);
            break;
          }
        }
        const dx = (hoehe[k + (i < n - 1 ? 1 : 0)] - hoehe[k - (i > 0 ? 1 : 0)]);
        const dz = (hoehe[k + (j < n - 1 ? n : 0)] - hoehe[k - (j > 0 ? n : 0)]);
        const licht = Math.max(0.55, Math.min(1.45, 1 - (dx + dz) * 0.02));
        img.data.set([farbe[0] * licht, farbe[1] * licht, farbe[2] * licht, 255], k * 4);
      }
    }
    ctx.putImageData(img, 0, 0);
    return c;
  }

  function zeichne(ebenen) {
    if (!daten) return;
    const c = karte.ctx;
    if (ebenen.gelaende && relief) {
      const s = meta.cell * meta.size;
      c.imageSmoothingEnabled = true;
      c.drawImage(relief, meta.origin[0], meta.origin[1], s, s);
    }
    if (ebenen.landnutzung) {
      for (const l of daten.land_use) flaeche(l.polygon, LAND[l.kind] || "#1d3322", 0.75);
    }
    if (ebenen.bezirke) {
      for (const d of daten.districts) {
        if (!d.polygon) continue;
        flaeche(d.polygon, BEZIRK[d.kind] || "#a05cff", 0.08);
        karte.polygon(d.polygon, BEZIRK[d.kind] || "#a05cff");
      }
    }
    if (ebenen.gewaesser) {
      for (const l of daten.lakes) flaeche(l.polygon, l.toxic ? "#3a4a1c" : "#1d5f80", 1);
      for (const r of daten.rivers) karte.linie(r.points, "#1d5f80", r.width || 20, 1);
    }
    if (ebenen.weltstrassen) {
      for (const r of daten.roads) {
        const [farbe, breite] = STRASSE[r.kind] || ["#c9c2e8", 5];
        karte.linie(r.points, farbe, breite, 1, r.kind === "rail" ? [6, 4] : null);
      }
    }
  }

  // Beschriftungen zuletzt, damit sie über allem liegen.
  function beschriften(ebenen) {
    if (!daten) return;
    if (ebenen.bezirke) for (const d of daten.districts) if (d.center) karte.text(d.center, d.name, "#bbbbcc");
    if (ebenen.orte) {
      for (const s of daten.settlements) { karte.kreis(s.pos, 0, "#e8e2ff", true, 3); karte.text(s.pos, s.name, "#e8e2ff"); }
      for (const p of daten.pois) { karte.kreis(p.pos, 0, "#ffe14a", true, 2.5); karte.text(p.pos, p.name, "#ffe14a"); }
      for (const [name, st] of Object.entries(daten.cities)) karte.text(st.center, name.toUpperCase(), "#ff2fd0");
    }
  }

  function flaeche(punkte, farbe, alpha) {
    if (!punkte || punkte.length < 3) return;
    const c = karte.ctx;
    c.globalAlpha = alpha;
    c.beginPath();
    c.moveTo(punkte[0][0], punkte[0][1]);
    for (const p of punkte.slice(1)) c.lineTo(p[0], p[1]);
    c.closePath();
    c.fillStyle = farbe;
    c.fill();
    c.globalAlpha = 1;
  }

  const ausdehnung = () => (daten ? daten.extent.max : 5000);

  return { laden, zeichne, beschriften, ausdehnung };
})();
