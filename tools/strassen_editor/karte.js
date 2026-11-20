// Ansicht (Verschieben/Zoomen) und Zeichnen der Karte.
// Welt: x nach rechts, z nach unten (Draufsicht wie im Godot-Regelbild).
"use strict";

// Farben aus NeonPalette (src/core/neon_palette.gd).
const FARBE = {
  NIGHT_SKY: "#07040f", FOG: "#1a0b33", SIDEWALK: "#2a2536", CURB: "#3a3448",
  METAL: "#38404d", WATER: "#0b2233", GRASS: "#131c18", MARKING_WHITE: "#bbbbcc",
  NEON_PINK: "#ff2fd0", NEON_CYAN: "#22e7ff", NEON_YELLOW: "#ffe14a",
  NEON_GREEN: "#7cff4f", NEON_ORANGE: "#ff6a2a", NEON_VIOLET: "#a05cff",
};
const KLASSEN_FARBE = {
  MAIN: FARBE.NEON_PINK, BOULEVARD: FARBE.NEON_ORANGE, COLLECTOR: FARBE.NEON_YELLOW,
  GRID: FARBE.NEON_CYAN, RESIDENTIAL: FARBE.MARKING_WHITE, LANE: FARBE.NEON_VIOLET,
  HIGHWAY: FARBE.NEON_GREEN, RAMP: FARBE.NEON_GREEN, TRACK: FARBE.MARKING_WHITE,
};
const ROT = FARBE.NEON_PINK; // Verstöße

class Karte {
  constructor(canvas) {
    this.canvas = canvas;
    this.ctx = canvas.getContext("2d");
    this.skala = 1; // Pixel je Meter
    this.mitte = [0, 0]; // Weltpunkt in Bildmitte
  }

  groesse() {
    const r = this.canvas.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    if (this.canvas.width !== Math.round(r.width * dpr)) {
      this.canvas.width = Math.round(r.width * dpr);
      this.canvas.height = Math.round(r.height * dpr);
    }
    this.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    return [r.width, r.height];
  }

  einpassen(halb) {
    const [w, h] = this.groesse();
    if (w < 10 || h < 10) return;
    this.skala = Math.min(w, h) / (halb * 2.2);
    this.mitte = [0, 0];
    this.geladen = true;
  }

  zuWelt(px, py) {
    const [w, h] = this.groesse();
    return [(px - w / 2) / this.skala + this.mitte[0], (py - h / 2) / this.skala + this.mitte[1]];
  }

  zuBild(p) {
    const r = this.canvas.getBoundingClientRect();
    return [(p[0] - this.mitte[0]) * this.skala + r.width / 2,
      (p[1] - this.mitte[1]) * this.skala + r.height / 2];
  }

  zoom(faktor, px, py) {
    const vorher = this.zuWelt(px, py);
    this.skala = Math.max(0.02, Math.min(40, this.skala * faktor));
    const nachher = this.zuWelt(px, py);
    this.mitte = [this.mitte[0] + vorher[0] - nachher[0], this.mitte[1] + vorher[1] - nachher[1]];
  }

  schieben(dx, dy) {
    this.mitte = [this.mitte[0] - dx / this.skala, this.mitte[1] - dy / this.skala];
  }

  // Welt-Transformation setzen: danach zeichnet man in Metern.
  welt() {
    const [w, h] = this.groesse();
    const dpr = window.devicePixelRatio || 1;
    const s = this.skala * dpr;
    this.ctx.setTransform(s, 0, 0, s, (w / 2 - this.mitte[0] * this.skala) * dpr,
      (h / 2 - this.mitte[1] * this.skala) * dpr);
  }

  leeren() {
    const [w, h] = this.groesse();
    this.ctx.fillStyle = FARBE.NIGHT_SKY;
    this.ctx.fillRect(0, 0, w, h);
  }

  // Polylinie mit Breite in Metern (mind. [minPx] Pixel).
  linie(punkte, farbe, breiteM, minPx = 1, strich = null) {
    if (punkte.length < 2) return;
    const c = this.ctx;
    c.beginPath();
    c.moveTo(punkte[0][0], punkte[0][1]);
    for (let i = 1; i < punkte.length; i++) c.lineTo(punkte[i][0], punkte[i][1]);
    c.strokeStyle = farbe;
    c.lineWidth = Math.max(breiteM, minPx / this.skala);
    c.lineJoin = "round";
    c.lineCap = "round";
    c.setLineDash(strich ? strich.map((v) => v / this.skala) : []);
    c.stroke();
    c.setLineDash([]);
  }

  // Straße als Band: Gehweg, Fahrbahn, Mittellinie in Klassenfarbe.
  strasse(punkte, klasse, alpha = 1) {
    const c = this.ctx;
    c.globalAlpha = alpha;
    const fahr = klasse.road_width;
    if (klasse.sidewalk > 0) this.linie(punkte, FARBE.SIDEWALK, fahr + 2 * klasse.sidewalk);
    this.linie(punkte, FARBE.METAL, fahr, 1.5);
    this.linie(punkte, KLASSEN_FARBE[klasse.name] || FARBE.MARKING_WHITE, 0, 1);
    c.globalAlpha = 1;
  }

  kreis(p, radiusM, farbe, fuellen = false, minPx = 3) {
    const c = this.ctx;
    c.beginPath();
    c.arc(p[0], p[1], Math.max(radiusM, minPx / this.skala), 0, Math.PI * 2);
    if (fuellen) { c.fillStyle = farbe; c.fill(); }
    else { c.strokeStyle = farbe; c.lineWidth = 1.5 / this.skala; c.stroke(); }
  }

  rechteck(r, farbe, fuellen = true) {
    const c = this.ctx;
    if (fuellen) { c.fillStyle = farbe; c.fillRect(r[0], r[1], r[2] - r[0], r[3] - r[1]); }
    else {
      c.strokeStyle = farbe; c.lineWidth = 1 / this.skala;
      c.strokeRect(r[0], r[1], r[2] - r[0], r[3] - r[1]);
    }
  }

  polygon(punkte, farbe) {
    if (punkte.length < 3) return;
    const c = this.ctx;
    c.beginPath();
    c.moveTo(punkte[0][0], punkte[0][1]);
    for (const p of punkte.slice(1)) c.lineTo(p[0], p[1]);
    c.closePath();
    c.strokeStyle = farbe; c.lineWidth = 1 / this.skala;
    c.stroke();
  }

  ellipse(m, rx, ry, winkelGrad, farbe) {
    const c = this.ctx;
    c.beginPath();
    c.ellipse(m[0], m[1], rx, ry, (winkelGrad * Math.PI) / 180, 0, Math.PI * 2);
    c.fillStyle = farbe;
    c.fill();
  }

  text(p, s, farbe) {
    const c = this.ctx;
    c.save();
    c.setTransform(1, 0, 0, 1, 0, 0);
    const [x, y] = this.zuBild(p);
    const dpr = window.devicePixelRatio || 1;
    c.font = `${11 * dpr}px ui-monospace, monospace`;
    c.fillStyle = farbe;
    c.fillText(s, x * dpr + 6 * dpr, y * dpr - 6 * dpr);
    c.restore();
  }
}
