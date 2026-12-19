// Ouverture d'un booster qui contient une usinée : le booster devient un bloc d'acier, le joueur l'usine
// à la meuleuse (étincelles, copeaux, découpe incandescente), le couvercle tombe et l'usinée sort en fumant.
// 1. Usinage.run({ pack, ac, buzz, hint, onOpened }) : le bloc d'acier est usiné, le couvercle tombe, puis onOpened()
//    (les autres cartes du booster sont alors distribuées normalement).
// 2. Usinage.emerge({ pack, card, ac, buzz, write, onReady }) : en dernier, l'usinée sort du bloc en fumant.
// Usinage.skip() termine la découpe d'un coup.
window.Usinage = (() => {
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const lerp = (a, b, k) => a + (b - a) * k;
const R = Math.random;
let cur = null;

/* ---------- Sons (générés, aucun fichier) ---------- */
function noiseBuf(a, dur) { const b = a.createBuffer(1, Math.round(a.sampleRate * dur), a.sampleRate), d = b.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1; return b; }
function snd(ac) {
  const a = ac(); if (!a) return null;
  const out = a.createGain(); out.gain.value = .9; out.connect(a.destination);
  const nb = noiseBuf(a, 2);
  const noise = (dur, f, type = "bandpass", q = 1) => { const s = a.createBufferSource(); s.buffer = nb; s.loop = true; const fl = a.createBiquadFilter(); fl.type = type; fl.frequency.value = f; fl.Q.value = q; const g = a.createGain(); g.gain.value = 0; s.connect(fl).connect(g).connect(out); s.start(); if (dur) s.stop(a.currentTime + dur); return { s, fl, g }; };
  const env = (g, t, peak, att, dec) => { g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(peak, t + att); g.gain.exponentialRampToValueAtTime(.0001, t + att + dec); };
  return {
    thud() { const t = a.currentTime, o = a.createOscillator(), g = a.createGain(); o.frequency.setValueAtTime(70, t); o.frequency.exponentialRampToValueAtTime(40, t + .4); o.connect(g).connect(out); env(g, t, .9, .01, .5); o.start(t); o.stop(t + .6);
      const n = noise(.4, 300, "lowpass"); env(n.g, t, .6, .005, .25); },
    grinder() { // moteur qui démarre, puis bruit réglé par la vitesse du doigt
      const t = a.currentTime, o = a.createOscillator(), og = a.createGain(), bp = a.createBiquadFilter();
      o.type = "sawtooth"; o.frequency.setValueAtTime(120, t); o.frequency.exponentialRampToValueAtTime(2300, t + .7);
      bp.type = "bandpass"; bp.frequency.value = 2300; bp.Q.value = 3; o.connect(bp).connect(og).connect(out); og.gain.setValueAtTime(.0001, t); og.gain.exponentialRampToValueAtTime(.05, t + .5); o.start();
      const hum = a.createOscillator(), hg = a.createGain(); hum.frequency.value = 180; hum.connect(hg).connect(out); hg.gain.value = .05; hum.start();
      const n = noise(0, 3500, "highpass", .7);
      return { set(k) { const tt = a.currentTime; n.g.gain.setTargetAtTime(.02 + .3 * k, tt, .05); og.gain.setTargetAtTime(.04 + .06 * k, tt, .05); o.frequency.setTargetAtTime(2100 + 500 * k, tt, .08); },
        stop() { const tt = a.currentTime; [n.g, og, hg].forEach(g => g.gain.setTargetAtTime(.0001, tt, .12)); o.frequency.setTargetAtTime(200, tt, .3); setTimeout(() => { try { o.stop(); hum.stop(); n.s.stop(); } catch (e) {} }, 1200); } };
    },
    clang() { const t = a.currentTime; [[523, .5], [1187, .35], [1873, .25], [2711, .18], [3950, .1]].forEach(([f, v]) => { const o = a.createOscillator(), g = a.createGain(); o.frequency.value = f; o.connect(g).connect(out); env(g, t, v, .004, 1.2 - f / 6000); o.start(t); o.stop(t + 1.5); }); this.thud(); },
    hiss() { const n = noise(3, 5000, "highpass"); env(n.g, a.currentTime, .22, .08, 2.4); },
    scratch(dur) { const n = noise(dur + .2, 2600, "bandpass", 2), t = a.currentTime; n.g.gain.setValueAtTime(0, t); for (let k = 0; k < dur; k += .11) n.g.gain.setValueAtTime(.05 + .07 * Math.random(), t + k); n.g.gain.setValueAtTime(0, t + dur); },
    chord() { const t = a.currentTime; [392, 494, 587, 784].forEach(f => { const o = a.createOscillator(), g = a.createGain(); o.type = "triangle"; o.frequency.value = f; o.connect(g).connect(out); env(g, t, .08, .02, 1.6); o.start(t); o.stop(t + 2); }); }
  };
}

/* ---------- Dessin ---------- */
function heat(a) { const s = [[255, 255, 230], [255, 200, 80], [255, 90, 20], [170, 20, 10], [40, 30, 30]], k = clamp(a) * (s.length - 1), i = Math.min(s.length - 2, Math.floor(k)), f = k - i; return s[i].map((v, j) => Math.round(lerp(v, s[i + 1][j], f))); }
const TEMP = [[255, 230, 160], [214, 160, 80], [140, 95, 120], [85, 105, 150], [150, 156, 168]];
function drawChip(g, c, hk) { // copeau de tournage en hélice, aux couleurs de l'acier chauffé
  const k = clamp(hk) * (TEMP.length - 1), i0 = Math.min(TEMP.length - 2, Math.floor(k)), f = k - i0;
  const base = TEMP[i0].map((v, j) => lerp(v, TEMP[i0 + 1][j], f)), col = b => `rgb(${base.map(v => Math.round(Math.min(255, v * b))).join(",")})`;
  const N = Math.round(c.tw * 14), len = c.s * 2.4, r = c.s * .42; g.lineCap = "round";
  for (const back of [true, false]) for (let i = 0; i < N; i++) {
    const a0 = i / N * c.tw * Math.PI * 2, a1 = (i + 1) / N * c.tw * Math.PI * 2; if ((Math.cos(a0) > 0) === back) continue;
    const wob = q => q + .06 * Math.sin(q * 23 + c.k * 9), x0 = wob(i / N) * len - len / 2, x1 = wob((i + 1) / N) * len - len / 2;
    const y0 = Math.sin(a0) * r * (1 - .25 * i / N), y1 = Math.sin(a1) * r * (1 - .25 * (i + 1) / N), face = Math.abs(Math.cos(a0));
    g.strokeStyle = col(back ? .45 : .7 + .6 * face); g.lineWidth = 1 + 2.6 * face; g.beginPath(); g.moveTo(x0, y0); g.lineTo(x1, y1); g.stroke();
  }
}
function drawGrinder(g, x, y, t, a, hot) {
  g.save(); g.globalAlpha = a; g.translate(x, y);
  g.fillStyle = "#2b2e34"; g.beginPath(); g.arc(0, 0, 58, Math.PI * .9, Math.PI * 2.1); g.lineTo(0, 0); g.fill();
  g.strokeStyle = "#4a4f58"; g.lineWidth = 2; g.beginPath(); g.arc(0, 0, 58, Math.PI * .9, Math.PI * 2.1); g.stroke();
  const r = 48, dg = g.createRadialGradient(0, 0, 6, 0, 0, r); dg.addColorStop(0, "#9aa0aa"); dg.addColorStop(.25, "#5b6068"); dg.addColorStop(.9, "#3a3e45"); dg.addColorStop(1, "#c8ccd2");
  g.fillStyle = dg; g.beginPath(); g.arc(0, 0, r, 0, 7); g.fill();
  g.strokeStyle = "rgba(255,255,255,.18)"; g.lineWidth = 2; for (let i = 0; i < 10; i++) { const an = t * 60 + i * Math.PI / 5; g.beginPath(); g.arc(0, 0, r * .72, an, an + .5); g.stroke(); }
  g.fillStyle = "#1a1c20"; g.beginPath(); g.arc(0, 0, 9, 0, 7); g.fill();
  const rr = (x, y, w, h, q) => { g.beginPath(); g.roundRect ? g.roundRect(x, y, w, h, q) : g.rect(x, y, w, h); };
  g.fillStyle = "#3a1d1d"; rr(14, -112, 30, 90, 10); g.fill(); g.fillStyle = "#c33"; rr(10, -124, 38, 22, 8); g.fill();
  if (hot) { const hg = g.createRadialGradient(0, r, 0, 0, r, 32); hg.addColorStop(0, "rgba(255,250,220,.95)"); hg.addColorStop(.3, "rgba(255,170,60,.6)"); hg.addColorStop(1, "rgba(255,100,20,0)"); g.globalCompositeOperation = "lighter"; g.fillStyle = hg; g.beginPath(); g.arc(0, r, 32, 0, 7); g.fill(); }
  g.restore();
}

/* ---------- La scène ---------- */
function run(o) {
  stop();
  const pack = o.pack, host = pack.closest("#opening") || document.body;
  const cv = document.createElement("canvas"); cv.className = "uz-canvas"; host.appendChild(cv);
  const g = cv.getContext("2d"), dpr = Math.min(2, window.devicePixelRatio || 1);
  const size = () => { cv.width = innerWidth * dpr; cv.height = innerHeight * dpr; };
  size(); addEventListener("resize", size);
  const S = snd(o.ac);
  const st = { phase: "steel", t0: performance.now(), t: 0, bins: new Float64Array(60).fill(-1), done: 0, sparks: [], chips: [], smoke: [],
    gx: null, gtx: null, lastX: null, lastT: 0, speed: 0, lastBuzz: 0, motor: null, hint: 0, cv, S, o, pack };
  cur = st;
  pack.classList.add("uz", "uz-steel");
  setTimeout(() => { if (cur !== st) return; S && S.thud(); o.buzz && o.buzz(120); st.shake = performance.now(); }, 950);
  setTimeout(() => { if (cur !== st || st.phase !== "steel") return; st.phase = "cut"; cv.classList.add("live"); o.hint && o.hint("Découpe le bloc ! Glisse le doigt le long du bord", "big"); st.hint = performance.now(); }, 1500);
  // Le doigt guide la meuleuse (n'importe où sur l'écran, seule la position horizontale compte)
  const move = e => { if (st.phase !== "cut") return; st.gtx = e.clientX; if (!st.motor && S) st.motor = S.grinder(); };
  const up = () => { st.gtx = null; };
  cv.addEventListener("pointerdown", e => { try { cv.setPointerCapture(e.pointerId); } catch (err) {} move(e); });
  cv.addEventListener("pointermove", move); cv.addEventListener("pointerup", up); cv.addEventListener("pointercancel", up);
  st.cleanup = () => { removeEventListener("resize", size); cv.remove(); };
  st.raf = requestAnimationFrame(function loop(now) { if (cur !== st) return; frame(st, g, now, dpr); st.raf = requestAnimationFrame(loop); });
  return st;
}
function rect(st) { return st.pack.getBoundingClientRect(); }
function finishCut(st) {
  if (st.phase !== "cut") return;
  st.phase = "cap"; st.capAt = performance.now(); st.cv.classList.remove("live");
  st.motor && st.motor.stop(); st.motor = null;
  st.o.hint && st.o.hint("");
  const p = st.pack, S = st.S, o = st.o;
  setTimeout(() => { p.classList.add("uz-capoff"); S && S.clang(); o.buzz && o.buzz([80, 40, 160]); st.shake = performance.now(); }, 250);
  setTimeout(() => { if (cur === st) { stop(); o.onOpened && o.onOpened(); } }, 1500);
}
// En dernier : l'usinée sort du bloc d'acier (déjà ouvert), encore chaude, puis refroidit et se fait dédicacer
function emerge(o) {
  stop();
  const pack = o.pack, host = pack.closest("#opening") || document.body;
  const cv = document.createElement("canvas"); cv.className = "uz-canvas"; host.appendChild(cv);
  const g = cv.getContext("2d"), dpr = Math.min(2, window.devicePixelRatio || 1);
  const size = () => { cv.width = innerWidth * dpr; cv.height = innerHeight * dpr; }; size(); addEventListener("resize", size);
  const S = snd(o.ac);
  const st = { phase: "rise", t: 0, bins: new Float64Array(60).fill(-1), done: 0, sparks: [], chips: [], smoke: [], gx: -9999, speed: 0, cv, S, o, pack, emerge: true };
  cur = st;
  const holder = document.createElement("div"); holder.className = "uz-card"; holder.appendChild(o.card);
  const heatEl = document.createElement("div"); heatEl.className = "uz-heat"; holder.appendChild(heatEl);
  pack.appendChild(holder); st.holder = holder;
  pack.classList.add("uz", "uz-steel", "uz-capoff", "uz-instant");
  st.cleanup = () => { removeEventListener("resize", size); cv.remove(); };
  st.raf = requestAnimationFrame(function loop(now) { if (cur !== st) return; frame(st, g, now, dpr); st.raf = requestAnimationFrame(loop); });
  setTimeout(() => { if (cur !== st) return; pack.classList.add("uz-rise"); st.rise = performance.now(); S && S.hiss(); o.buzz && o.buzz([60, 40, 60]); }, 700);
  setTimeout(() => { if (cur === st) pack.classList.add("uz-bodyoff"); }, 2400);
  setTimeout(() => { if (cur === st) pack.classList.add("uz-out", "uz-cool"); }, 2800);
  setTimeout(() => { if (cur !== st) return; st.phase = "write"; o.write && o.write(); S && S.scratch(1.4); }, 3600);
  setTimeout(() => { if (cur !== st) return; S && S.chord(); st.phase = "end"; o.onReady && o.onReady(); }, 5100);
}
function frame(st, g, now, dpr) {
  const dt = Math.min(.05, (now - (st.prev || now)) / 1000); st.prev = now; st.t += dt;
  const W = innerWidth, H = innerHeight, r = rect(st), cutY = r.top + r.height * .145, ground = r.bottom + 10;
  g.setTransform(dpr, 0, 0, dpr, 0, 0); g.clearRect(0, 0, W, H);
  // tremblements
  let sh = 0; if (st.shake) { const k = (now - st.shake) / 450; if (k < 1) sh = 10 * (1 - k); }
  if (st.phase === "cut") sh += clamp(st.speed / 900) * 2.5;
  const by = +(st.pack.dataset.uzTy || 0); // décalage de base (bloc posé en bas pendant la distribution)
  st.pack.style.translate = sh || by ? `${(Math.sin(now / 11) * sh).toFixed(1)}px ${(by + Math.cos(now / 13) * sh).toFixed(1)}px` : "";
  // meuleuse : suit le doigt en douceur ; sans doigt, elle attend à gauche du booster
  const rest = r.left - 70;
  if (st.gx == null) st.gx = r.left - 160;
  const target = st.phase === "cut" ? (st.gtx != null ? st.gtx : Math.min(st.gx, rest)) : r.right + 220;
  const nx = lerp(st.gx, target, 1 - Math.pow(.0001, dt));
  const v = (nx - st.gx) / Math.max(dt, 1e-3); st.speed = lerp(st.speed, Math.abs(v), .3); st.gx = nx;
  const onPack = st.gx > r.left - 4 && st.gx < r.right + 4, cutting = st.phase === "cut" && st.gtx != null && onPack && Math.abs(v) > 30;
  if (st.motor) st.motor.set(cutting ? clamp(st.speed / 700) : 0);
  if (cutting) {
    // la découpe avance sous le disque
    const b0 = Math.floor((st.gx - 10 - r.left) / r.width * 60), b1 = Math.ceil((st.gx + 10 - r.left) / r.width * 60);
    for (let b = Math.max(0, b0); b <= Math.min(59, b1); b++) if (st.bins[b] < 0) { st.bins[b] = st.t; st.done++; }
    if (now - st.lastBuzz > 110) { st.o.buzz && st.o.buzz(70); st.lastBuzz = now; }
    // étincelles et copeaux, selon la vitesse
    const n = Math.round(clamp(st.speed / 600, .3, 1.6) * 420 * dt), dir = v > 0 ? -1 : 1;
    for (let i = 0; i < n; i++) { const a = Math.PI * (dir < 0 ? 1.02 + R() * .5 : -.52 + R() * .5) + (R() - .5) * .3, sp = 380 + R() * 900, upw = R() < .35;
      st.sparks.push({ x: st.gx, y: cutY, vx: Math.cos(a) * sp * (upw ? .6 : 1), vy: upw ? -Math.abs(Math.sin(a) * sp) * .8 : Math.abs(Math.sin(a)) * sp * .5 - 120, age: 0, life: .3 + R() * .6, w: .8 + R() * 1.8 }); }
    if (R() < dt * 9) st.chips.push({ x: st.gx, y: cutY + 4, vx: dir * (70 + R() * 160), vy: -180 - R() * 220, age: 0, rot: R() * 6, vr: (R() - .5) * 18, s: 8 + R() * 7, tw: 3 + R() * 3, k: R(), rest: false });
    if (st.done >= 57) finishCut(st);
  }
  // rappel si le joueur ne fait rien
  if (st.phase === "cut" && st.done === 0 && now - st.hint > 4500) { st.o.hint && st.o.hint("Glisse ton doigt de gauche à droite pour découper le bloc", "big"); st.hint = now + 1e9; }
  // lueur de l'atelier
  const glowK = st.phase === "cut" ? clamp(st.done / 8) * (cutting ? 1 : .6) : st.phase === "cap" ? .6 : 0;
  if (glowK > 0) { const rg = g.createRadialGradient(st.gx, cutY, 0, st.gx, cutY, 320); rg.addColorStop(0, `rgba(255,140,40,${.22 * glowK})`); rg.addColorStop(1, "rgba(255,120,30,0)"); g.fillStyle = rg; g.fillRect(0, 0, W, H); }
  // trait de découpe incandescent (tant que le corps du bloc est là)
  if (!st.pack.classList.contains("uz-bodyoff")) for (let b = 0; b < 60; b++) { if (st.bins[b] < 0) continue; const age = (st.t - st.bins[b]) / 1.8, c = heat(age), x = r.left + b / 60 * r.width, w = r.width / 60 + .6;
    g.fillStyle = `rgb(${c})`; g.fillRect(x, cutY - 1.2, w, 2.4); const gl = clamp(1 - age * 1.4); if (gl > 0) { g.fillStyle = `rgba(${c},${.25 * gl})`; g.fillRect(x, cutY - 6, w, 12); } }
  // meuleuse
  const ga = st.emerge ? 0 : st.phase === "cut" ? clamp((st.t - 1.5) / .4) : clamp(1 - (now - (st.capAt || now)) / 500);
  if (ga > 0) drawGrinder(g, st.gx, cutY - 48, st.t, ga, cutting);
  // étincelles
  g.globalCompositeOperation = "lighter";
  st.sparks = st.sparks.filter(s => { s.age += dt; if (s.age > s.life) return false; s.vy += 1500 * dt; s.x += s.vx * dt; s.y += s.vy * dt;
    const k = s.age / s.life, c = heat(k * .75); g.strokeStyle = `rgba(${c},${1 - k * k})`; g.lineWidth = s.w * (1 - k * .5); g.beginPath(); g.moveTo(s.x, s.y); g.lineTo(s.x - s.vx * .026, s.y - s.vy * .026); g.stroke(); return true; });
  g.globalCompositeOperation = "source-over";
  // copeaux : tombent, rebondissent une fois, puis restent sur l'établi en refroidissant
  for (const c of st.chips) { c.age += dt; if (!c.rest) { c.vy += 1700 * dt; c.x += c.vx * dt; c.y += c.vy * dt; c.rot += c.vr * dt;
      if (c.y > ground) { c.y = ground; if (c.vy > 260) { c.vy = -c.vy * .35; c.vx *= .5; } else c.rest = true; } }
    g.save(); g.translate(c.x, c.y); g.rotate(c.rot); drawChip(g, c, c.age / 1.4); g.restore(); }
  // fumée qui s'échappe de l'usinée encore chaude
  if (st.rise && now - st.rise < 4200 && R() < dt * 30) { const hr = st.holder.getBoundingClientRect(); st.smoke.push({ x: hr.left + R() * hr.width, y: hr.top + R() * hr.height * .6, vx: (R() - .5) * 30, vy: -40 - R() * 60, s: 14 + R() * 26, age: 0, life: 1.5 + R() * 1.4 }); }
  st.smoke = st.smoke.filter(m => { m.age += dt; if (m.age > m.life) return false; m.x += m.vx * dt; m.y += m.vy * dt; const k = m.age / m.life, rr = m.s * (1 + k * 1.8), al = .08 * Math.sin(k * Math.PI);
    const mg = g.createRadialGradient(m.x, m.y, 0, m.x, m.y, rr); mg.addColorStop(0, `rgba(200,200,210,${al})`); mg.addColorStop(1, "rgba(200,200,210,0)"); g.fillStyle = mg; g.beginPath(); g.arc(m.x, m.y, rr, 0, 7); g.fill(); return true; });
}
// Tout accélérer (bouton « Tout révéler ») : la découpe se termine d'un coup
function skip() { const st = cur; if (!st) return; if (st.phase === "steel") { st.phase = "cut"; } if (st.phase === "cut") { st.bins.fill(st.t); st.done = 60; finishCut(st); } }
function stop() { const st = cur; if (!st) return; cur = null; cancelAnimationFrame(st.raf); st.motor && st.motor.stop(); st.cleanup && st.cleanup(); const by = +(st.pack.dataset.uzTy || 0); st.pack.style.translate = by ? `0 ${by}px` : ""; }
return { run, emerge, skip, stop, get active() { return !!cur; }, get phase() { return cur && cur.phase; } };
})();
