// Kleine 3D-Klötzchen-Vorschau (Taste 3): Straßen, Gebäude als Klötze, Bäume und Viertel rund um die
// Kartenmitte. Three.js liegt lokal in vendor/three.min.js (kein CDN). Ziehen dreht, Rad zoomt.
"use strict";

const Vorschau3d = (() => {
  const RADIUS = 160; // Meter rund um die Kartenmitte
  let r3 = null, szene = null, kamera = null, cv = null, box = null;
  let sichtbar = false, winkel = 0.8, hoehe = 0.9, abstand = 190, schluesselAlt = "", timer = 0, geplant = false;
  const farbe = (f) => new THREE.Color(f);

  // Grobe Höhe je Modellart (die genauen Maße kennt nur Godot).
  function hoeheVon(key) {
    const [ordner, name] = key.split("/");
    if (name === "schornstein") return 42;
    if (ordner === "hochhaeuser") return name === "wohnturm" ? 55 : 38;
    if (name === "silos" || name === "gasometer" || name === "kuehlturm") return 26;
    if (ordner === "industrie" || ordner === "werkviertel" || ordner === "stadtbauten") return 12;
    if (ordner === "hinterhoefe" || ordner === "slums") return 6;
    return 15;
  }

  function strassenListe() {
    const weg = new Set(offen().filter((o) => o.op === "remove").map((o) => JSON.stringify(o.points)));
    const out = [];
    for (const e of S.netz.graph.edges) {
      if (!weg.has(JSON.stringify(e.points))) out.push({ pts: kantenPunkte(e), k: S.klassen[e.class] });
    }
    for (const o of offen()) if (o.op === "add") out.push({ pts: o.points, k: S.klassen[o.kind === "gleis" ? "TRACK" : o.class] });
    return out;
  }

  // Band entlang einer Linie als flaches Dreiecksnetz.
  function band(pts, breite, y, mat) {
    const pos = [];
    const l = [], r = [];
    for (let i = 0; i < pts.length; i++) {
      const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
      const d = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
      const n = [-(b[1] - a[1]) / d, (b[0] - a[0]) / d];
      l.push([pts[i][0] + (n[0] * breite) / 2, pts[i][1] + (n[1] * breite) / 2]);
      r.push([pts[i][0] - (n[0] * breite) / 2, pts[i][1] - (n[1] * breite) / 2]);
    }
    for (let i = 0; i + 1 < pts.length; i++) {
      for (const p of [l[i], r[i], l[i + 1], r[i], r[i + 1], l[i + 1]]) pos.push(p[0], y, p[1]);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
    g.computeVertexNormals();
    return new THREE.Mesh(g, mat);
  }

  function aufbauen() {
    geplant = false;
    if (!sichtbar || !S.netz || !r3) return;
    szene.clear();
    const m = karte.mitte;
    const nah = (pts) => pts.some((p) => Math.abs(p[0] - m[0]) < RADIUS * 1.2 && Math.abs(p[1] - m[1]) < RADIUS * 1.2);
    const grund = new THREE.Mesh(new THREE.PlaneGeometry(RADIUS * 3, RADIUS * 3).rotateX(-Math.PI / 2),
      new THREE.MeshBasicMaterial({ color: farbe(FARBE.GRASS) }));
    grund.position.set(m[0], -0.1, m[1]);
    szene.add(grund);
    const metal = new THREE.MeshBasicMaterial({ color: farbe(FARBE.METAL), side: THREE.DoubleSide });
    const steig = new THREE.MeshBasicMaterial({ color: farbe(FARBE.SIDEWALK), side: THREE.DoubleSide });
    for (const s of strassenListe()) {
      if (!nah(s.pts)) continue;
      szene.add(band(s.pts, s.k.road_width + 2 * s.k.sidewalk, 0.02, steig));
      szene.add(band(s.pts, s.k.road_width, 0.06, metal));
    }
    for (const v of Viertel.liste()) {
      const f = new THREE.Mesh(new THREE.PlaneGeometry(v.rect[2] - v.rect[0], v.rect[3] - v.rect[1]).rotateX(-Math.PI / 2),
        new THREE.MeshBasicMaterial({ color: farbe(Viertel.ARTEN[v.typ].farbe), transparent: true, opacity: 0.18 }));
      f.position.set((v.rect[0] + v.rect[2]) / 2, 0.04, (v.rect[1] + v.rect[3]) / 2);
      szene.add(f);
    }
    const kasten = new THREE.MeshBasicMaterial({ color: farbe(FARBE.NEON_VIOLET).multiplyScalar(0.5), side: THREE.DoubleSide });
    const kante = new THREE.LineBasicMaterial({ color: farbe(FARBE.NEON_CYAN) });
    for (const e of Gebaeude.eintraege()) {
      if (!nah(e.poly)) continue;
      const sh = new THREE.Shape(e.poly.map((p) => new THREE.Vector2(p[0], -p[1])));
      const g = new THREE.ExtrudeGeometry(sh, { depth: hoeheVon(e.key), bevelEnabled: false }).rotateX(-Math.PI / 2);
      szene.add(new THREE.Mesh(g, kasten), new THREE.LineSegments(new THREE.EdgesGeometry(g), kante));
    }
    const generiert = new THREE.MeshBasicMaterial({ color: farbe(FARBE.NEON_ORANGE).multiplyScalar(0.4), side: THREE.DoubleSide });
    for (const poly of Gebaeude.bestandAktiv()) {
      if (!nah(poly)) continue;
      const sh = new THREE.Shape(poly.map((p) => new THREE.Vector2(p[0], -p[1])));
      szene.add(new THREE.Mesh(new THREE.ExtrudeGeometry(sh, { depth: 14, bevelEnabled: false }).rotateX(-Math.PI / 2), generiert));
    }
    baeume(nah);
  }

  function baeume(nah) {
    const alle = [...Bepf.objects, ...Bepf.genCache.flat()].filter((o) => (o.key || "").startsWith("baeume/") &&
      Math.abs(o.x - karte.mitte[0]) < RADIUS * 1.2 && Math.abs(o.z - karte.mitte[1]) < RADIUS * 1.2).slice(0, 3000);
    if (!alle.length) return;
    const krone = new THREE.InstancedMesh(new THREE.ConeGeometry(2.4, 8, 6).translate(0, 4, 0),
      new THREE.MeshBasicMaterial({ color: farbe(FARBE.NEON_GREEN).multiplyScalar(0.6) }), alle.length);
    const mat = new THREE.Matrix4();
    alle.forEach((o, i) => { mat.makeTranslation(o.x, 0, o.z); krone.setMatrixAt(i, mat); });
    szene.add(krone);
  }

  function malen() {
    if (!sichtbar || !r3) return;
    const m = karte.mitte;
    kamera.position.set(m[0] + Math.cos(winkel) * Math.cos(hoehe) * abstand, Math.sin(hoehe) * abstand, m[1] + Math.sin(winkel) * Math.cos(hoehe) * abstand);
    kamera.lookAt(m[0], 0, m[1]);
    r3.render(szene, kamera);
  }

  // Bei Änderungen (Karte verschoben, Ops, Gebäude, Pflanzen, Viertel) kurz verzögert neu aufbauen.
  function pruefe() {
    if (!sichtbar) return;
    const k = [Math.round(karte.mitte[0] / 20), Math.round(karte.mitte[1] / 20), S.ops.length, S.angewendet, Gebaeude.anzahl(), Gebaeude.bestandAktiv().length,
      Bepflanzung.anzahl(), Viertel.liste().length].join("|");
    if (k !== schluesselAlt) {
      schluesselAlt = k;
      if (!geplant) { geplant = true; timer = setTimeout(() => { aufbauen(); malen(); }, 250); }
    } else malen();
  }

  function umschalten(an = !sichtbar) {
    sichtbar = an;
    box.hidden = !an;
    document.getElementById("vorschau3d-knopf").classList.toggle("aktiv", an);
    if (an) {
      if (!r3) start();
      schluesselAlt = "";
      zeichnen();
    }
  }

  function start() {
    if (typeof THREE === "undefined") { meldung("3D-Vorschau: three.js fehlt (vendor/three.min.js).", true); return; }
    try { r3 = new THREE.WebGLRenderer({ canvas: cv, antialias: true }); } catch (e) { meldung("3D-Vorschau: WebGL nicht verfügbar.", true); sichtbar = false; box.hidden = true; return; }
    r3.setPixelRatio(Math.min(2, window.devicePixelRatio || 1));
    r3.setSize(cv.clientWidth, cv.clientHeight, false);
    szene = new THREE.Scene();
    szene.background = farbe(FARBE.NIGHT_SKY);
    kamera = new THREE.PerspectiveCamera(50, cv.clientWidth / cv.clientHeight, 1, 4000);
  }

  function init() {
    Ops.stil(`#vorschau3d { left:12px; bottom:12px; width:340px; padding:6px; z-index:2; } #vorschau3d[hidden] { display:none; }
      #vorschau3d canvas { width:100%; height:220px; display:block; border-radius:8px; cursor:grab; } #vorschau3d small { display:block; opacity:.75; margin-top:3px; }`);
    box = document.createElement("div");
    box.id = "vorschau3d"; box.className = "schwebe"; box.hidden = true;
    box.innerHTML = '<canvas width="340" height="220"></canvas><small>3D-Klötzchen: Ziehen dreht, Rad zoomt · Mitte = Kartenmitte</small>';
    document.querySelector("main").appendChild(box);
    cv = box.querySelector("canvas");
    let zieh = null;
    cv.addEventListener("mousedown", (ev) => { zieh = [ev.clientX, ev.clientY]; });
    window.addEventListener("mouseup", () => { zieh = null; });
    window.addEventListener("mousemove", (ev) => {
      if (!zieh) return;
      winkel -= (ev.clientX - zieh[0]) * 0.01;
      hoehe = Math.max(0.15, Math.min(1.5, hoehe + (ev.clientY - zieh[1]) * 0.01));
      zieh = [ev.clientX, ev.clientY];
      malen();
    });
    cv.addEventListener("wheel", (ev) => { ev.preventDefault(); abstand = Math.max(40, Math.min(600, abstand * Math.exp(ev.deltaY * 0.001))); malen(); }, { passive: false });
    const orig = Werkzeuge.vorschau;
    Werkzeuge.vorschau = () => { orig(); pruefe(); };
    document.getElementById("vorschau3d-knopf").onclick = () => umschalten();
    window.addEventListener("keydown", (ev) => {
      if (ev.key === "3" && !Ops.imFeld(ev) && !ev.metaKey && !ev.ctrlKey) { umschalten(); ev.preventDefault(); }
    });
  }
  window.addEventListener("load", init);
  return { umschalten, aufbauen, malen, objekte: () => (szene ? szene.children.length : 0) };
})();
