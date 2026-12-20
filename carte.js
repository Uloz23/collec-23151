// Rendu des cartes de la Collec' 23-151, partagé par l'appli (index.html) et le jeu (duel.html).
// Utilisation : const R = CarteRendu({ total: () => nombre de cartes, hasAudio: carte => bool, RLABEL }); R.cardEl(carte, version)
window.CarteRendu = function (ctx) {
const RLABEL = ctx.RLABEL;
const hasAudio = c => ctx.hasAudio ? ctx.hasAudio(c) : !!c.audio;
const CARDS = { get length() { return ctx.total(); } };
/* ================= Illustrations provisoires ================= */
let uidc = 0;
// Assombrit une couleur #rrggbb (f = 0 noir, 1 inchangée)
const shade = (hex, f) => { const n = parseInt(hex.slice(1), 16); return "#" + [16, 8, 0].map(k => Math.round(((n >> k) & 255) * f).toString(16).padStart(2, "0")).join(""); };
const ART = {
  gadz: (u, h) => `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><radialGradient id="g${u}" cx=".5" cy=".38" r=".75"><stop offset="0" stop-color="hsl(${h} 45% 40%)"/><stop offset="1" stop-color="hsl(${h} 55% 11%)"/></radialGradient></defs><rect width="400" height="300" fill="url(#g${u})"/><circle cx="200" cy="120" r="50" fill="#1a1012"/><path d="M78 300 C86 206 140 182 200 182 C260 182 314 206 322 300 Z" fill="#1a1012"/><path d="M172 186 L200 232 L228 186" fill="none" stroke="hsl(${h} 40% 70%)" stroke-width="5" opacity=".45"/><text x="200" y="138" text-anchor="middle" font-size="52" font-family="Georgia,serif" fill="hsl(${h} 45% 65%)" opacity=".55">?</text></svg>`,
  trad: (u, h, c = {}) => `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><radialGradient id="g${u}" cx=".5" cy=".5" r=".7"><stop offset="0" stop-color="${c.bg || `hsl(${h} 55% 32%)`}"/><stop offset="1" stop-color="${c.bg ? shade(c.bg, .28) : `hsl(${h} 60% 9%)`}"/></radialGradient></defs><rect width="400" height="300" fill="url(#g${u})"/><g stroke="#f1dfae" stroke-opacity=".12" stroke-width="2">${Array.from({length: 18}, (_, i) => { const a = i * Math.PI / 9; return `<line x1="200" y1="150" x2="${200 + Math.cos(a) * 320}" y2="${150 + Math.sin(a) * 320}"/>`; }).join("")}</g><path d="M150 85 h28 v102 h102 v28 h-130 Z" fill="none" stroke="${c.fg || "#d4b26a"}" stroke-width="8" stroke-linejoin="round"/><circle cx="200" cy="150" r="96" fill="none" stroke="${c.fg || "#d4b26a"}" stroke-opacity=".35" stroke-width="2"/></svg>`,
  chant: (u, h, c = {}) => `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><linearGradient id="g${u}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c.bg ? shade(c.bg, .35) : `hsl(${h} 50% 14%)`}"/><stop offset="1" stop-color="${c.bg || `hsl(${h} 45% 30%)`}"/></linearGradient></defs><rect width="400" height="300" fill="url(#g${u})"/><g stroke="${c.fg || "#f1dfae"}" stroke-opacity=".5" stroke-width="2">${[0,1,2,3,4].map(i => `<path d="M-10 ${110 + i * 16} C120 ${80 + i * 16} 280 ${150 + i * 16} 410 ${115 + i * 16}"/>`).join("")}</g><g fill="${c.fg || "#f1dfae"}"><ellipse cx="110" cy="150" rx="14" ry="10" transform="rotate(-20 110 150)"/><rect x="121" y="88" width="4" height="60"/><ellipse cx="200" cy="168" rx="14" ry="10" transform="rotate(-20 200 168)"/><rect x="211" y="106" width="4" height="60"/><ellipse cx="270" cy="150" rx="14" ry="10" transform="rotate(-20 270 150)"/><rect x="281" y="88" width="4" height="60"/><path d="M125 88 L215 106 L215 118 L125 100 Z"/></g></svg>`,
  manip: (u, h, c = {}) => `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><radialGradient id="g${u}" cx=".5" cy=".55" r=".75"><stop offset="0" stop-color="${c.bg || `hsl(${h} 70% 38%)`}"/><stop offset="1" stop-color="${c.bg ? shade(c.bg, .25) : `hsl(${h} 60% 9%)`}"/></radialGradient></defs><rect width="400" height="300" fill="url(#g${u})"/><g fill="#f1dfae" opacity=".18">${Array.from({length: 14}, (_, i) => `<circle cx="${(i * 73) % 400}" cy="${(i * 131) % 300}" r="${2 + (i % 4)}"/>`).join("")}</g><path d="M150 70 h100 l-14 160 h-72 Z" fill="rgba(241,223,174,.12)" stroke="#f1dfae" stroke-width="5" stroke-linejoin="round"/><path d="M158 128 h84 l-9 100 h-66 Z" fill="${c.fg || "#d4b26a"}" opacity=".85"/><g fill="#fff6dc" opacity=".8"><circle cx="185" cy="190" r="4"/><circle cx="210" cy="165" r="3"/><circle cx="200" cy="205" r="2.5"/><circle cx="222" cy="198" r="3"/></g><rect x="150" y="62" width="100" height="14" rx="4" fill="#fff6dc" opacity=".85"/></svg>`,
  tabagn: (u, h, c = {}) => `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><linearGradient id="g${u}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c.bg ? shade(c.bg, .35) : `hsl(${h} 45% 14%)`}"/><stop offset="1" stop-color="${c.bg || `hsl(${h} 50% 32%)`}"/></linearGradient></defs><rect width="400" height="300" fill="url(#g${u})"/><g fill="#1a1012"><rect x="60" y="150" width="280" height="110"/><path d="M50 152 L200 80 L350 152 Z"/><rect x="185" y="50" width="30" height="50"/></g><g fill="${c.fg || "#d4b26a"}" opacity=".8">${[0,1,2,3,4,5].map(k => `<rect x="${82 + k * 42}" y="175" width="18" height="26"/><rect x="${82 + k * 42}" y="216" width="18" height="26"/>`).join("")}</g><path d="M0 262 H400 V300 H0 Z" fill="#120b0c"/></svg>`,
  bordels: u => `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><linearGradient id="s${u}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0a1022"/><stop offset=".65" stop-color="#3b1b38"/><stop offset="1" stop-color="#7a2d3a"/></linearGradient><linearGradient id="r${u}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#24304f"/><stop offset="1" stop-color="#0c1224"/></linearGradient><radialGradient id="l${u}" cx=".72" cy=".24" r=".35"><stop offset="0" stop-color="#f1dfae" stop-opacity=".45"/><stop offset="1" stop-color="#f1dfae" stop-opacity="0"/></radialGradient></defs><rect width="400" height="300" fill="url(#s${u})"/><rect width="400" height="300" fill="url(#l${u})"/><g fill="#f1dfae"><circle cx="40" cy="30" r="1.2"/><circle cx="92" cy="58" r="1"/><circle cx="150" cy="22" r="1.4"/><circle cx="210" cy="48" r="1"/><circle cx="350" cy="40" r="1.2"/><circle cx="380" cy="90" r="1"/><circle cx="20" cy="95" r="1"/></g><circle cx="288" cy="72" r="30" fill="#f1dfae"/><circle cx="302" cy="64" r="27" fill="#1a1530"/><path d="M0 175 L0 150 L28 150 L28 138 L44 138 L44 150 L70 150 L70 128 L78 120 L86 128 L86 150 L120 150 L120 142 L150 142 L150 150 L400 150 L400 175 Z" fill="#1b1220"/><g fill="#3a2430"><rect x="140" y="160" width="260" height="12"/><path d="M150 172 h250 v20 h-250 Z"/></g><g fill="#0f1426"><path d="M162 192 a14 14 0 0 1 28 0 Z"/><path d="M204 192 a14 14 0 0 1 28 0 Z"/><path d="M246 192 a14 14 0 0 1 28 0 Z"/><path d="M288 192 a14 14 0 0 1 28 0 Z"/><path d="M330 192 a14 14 0 0 1 28 0 Z"/><path d="M372 192 a14 14 0 0 1 28 0 Z"/></g><g fill="#d4b26a"><circle cx="176" cy="157" r="2"/><circle cx="218" cy="157" r="2"/><circle cx="260" cy="157" r="2"/><circle cx="302" cy="157" r="2"/><circle cx="344" cy="157" r="2"/><circle cx="386" cy="157" r="2"/></g><rect x="0" y="192" width="400" height="60" fill="url(#r${u})"/><g stroke="#f1dfae" stroke-linecap="round" opacity=".55"><path d="M262 205 h40" stroke-width="2"/><path d="M270 216 h26" stroke-width="1.6"/><path d="M276 228 h16" stroke-width="1.3"/></g><path d="M0 252 Q200 236 400 252 L400 300 L0 300 Z" fill="#2a0f18"/><g stroke="#4a1a26" stroke-width="3" stroke-linecap="round"><path d="M10 300 L70 256"/><path d="M80 300 L120 255"/><path d="M150 300 L172 254"/><path d="M220 300 L226 253"/><path d="M290 300 L280 254"/><path d="M360 300 L334 256"/></g><g fill="#5e1424"><circle cx="52" cy="270" r="4"/><circle cx="60" cy="266" r="4"/><circle cx="56" cy="274" r="4"/><circle cx="300" cy="272" r="4"/><circle cx="308" cy="268" r="4"/><circle cx="304" cy="277" r="4"/></g></svg>`
};

const esc = s => String(s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const pad = n => String(n).padStart(3, "0");

/* Génération d'un Gadz : P1 = les 1ères années actuelles. Elle se recalcule à chaque rentrée de septembre. */
function pOf(card) {
  let m = /(\d{3})/.exec(card.sub || "");
  if (!m) { const m2 = /(\d{2})\s*$/.exec(card.sub || ""); if (!m2) return null; m = [0, "2" + m2[1]]; }
  const now = new Date();
  const firstYears = 200 + (now.getFullYear() - 2000) - (now.getMonth() < 8 ? 1 : 0); // 226 pour 2026-2027
  return firstYears - Number(m[1]) + 1;
}
function textSize(t) {
  const n = t.length + 22 * (t.split("\n").length - 1); // une ligne sautée compte comme du texte
  return n <= 22 ? "t-xs" : n <= 48 ? "t-s" : n <= 80 ? "t-m" : n <= 125 ? "t-l" : "t-xl";
}
function textboxHTML(card) {
  const gadz = card.type === "Gadz" && !card.kind; // un proche (Za, Zon…) n'a pas de Pn
  if (!gadz && !card.text) return `<div class="textbox empty"></div>`; // cadre vide : distingue la normale de la textless
  const p = gadz ? pOf(card) : null;
  const sz = card.text ? textSize(card.text) : "";
  if (p) return `<div class="textbox gadz ${sz}"><div class="pn">${card.viscrit ? "Viscrit" : p === 1 ? ".onscrit" : p === 2 ? "Ancien" : "P" + p}</div>${card.text ? `<p class="pn-sub">${esc(card.text)}</p>` : ""}</div>`;
  return `<div class="textbox ${sz}"><p>${esc(card.text)}</p></div>`;
}
// Fond neutre des Gadz sans photo
const GADZ_DEFAULT = { normale: "assets/gadz-defaut-normale.jpg", textless: "assets/gadz-defaut-textless.jpg?v=2" };
const photoOf = c => c.photo || (c.type === "Gadz" && !c.kind ? GADZ_DEFAULT : null);
// Étoiles des dorées : surtout sur le cadre or, quelques-unes sur l'image
function sparklesHTML() {
  let h = "";
  for (let i = 0; i < 13; i++) {
    const edge = i < 8, side = i % 4;
    const x = edge ? (side === 0 ? 3 : side === 1 ? 97 : 5 + Math.random() * 90) : 15 + Math.random() * 70;
    const y = edge ? (side === 2 ? 2 : side === 3 ? 98 : 5 + Math.random() * 90) : 12 + Math.random() * 60;
    h += `<i class="${i % 3 ? "s" : ""}" style="left:${x.toFixed(1)}%;top:${y.toFixed(1)}%;--d:${(1.8 + Math.random() * 1.8).toFixed(2)}s;--w:${(-Math.random() * 3).toFixed(2)}s"></i>`;
  }
  return `<div class="sparkles" aria-hidden="true">${h}</div>`;
}
/* ================= Rarissime : acier noir gravé, logo frappé, dédicace ================= */
// Image de la version pleine carte : photo full art, sinon photo normale, sinon le dessin par défaut
function fullSrc(card, u) {
  const ph = photoOf(card), gadz = card.type === "Gadz" && !card.kind;
  if (ph && ph.noFull) return gadz ? GADZ_DEFAULT.textless : null;
  if (ph) return ph.textless || ph.normale;
  return null;
}
function artDataUri(card, u) {
  const svg = ART[card.art](u, card.hue, { bg: card.colors.bg, fg: card.colors.fg }).replace("<svg ", '<svg xmlns="http://www.w3.org/2000/svg" ');
  return "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg);
}
// Hasard « à graine » : le même exemplaire a toujours sa dédicace au même endroit, sur tous les téléphones
function seeded(seed) { let a = seed >>> 0; return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const W = 560, H = 800; // repère de l'image (proportions du cadre de la carte)
function dedicationSVG(card, copy, u) {
  if (!copy) return "";
  const d = new Date(copy.at || Date.now()), dd = n => String(n).padStart(2, "0");
  // une usinée gagnée lors d'un événement (ex. « Noël 26 ») est signée à l'encre dorée, avec le nom de l'événement
  const tag = copy.tag ? String(copy.tag) : "", ink = tag ? "#d9a21b" : "#e3212f";
  const l1 = String(copy.by || "?"), l2 = tag ? `n° ${copy.num} · ${tag}` : `n° ${copy.num} · ${dd(d.getDate())}.${dd(d.getMonth() + 1)}.${String(d.getFullYear()).slice(2)}`;
  const rnd = seeded(card.id * 7919 + copy.num * 104729);
  let best = null;
  for (let k = 0; k < 60; k++) {
    const size = 56 + rnd() * 14, cx = 95 + rnd() * 370, cy = 180 + rnd() * 300, rot = -14 + rnd() * 20;
    const w = Math.max(l1.length * size * .56, l2.length * size * .46 * .55) + 30, h = size * 1.55;
    const x0 = cx - w / 2, y0 = cy - size * .85;
    if (x0 < 30 || x0 + w > W - 30 || y0 < 145 || y0 + h > 530) continue;
    // le sujet est presque toujours au centre, en haut : on n'écrit pas dessus
    if (Math.pow((cx - 280) / 175, 2) + Math.pow((cy + size * .2 - 290) / 205, 2) < 1) continue;
    best = { size, cx, cy, rot, w }; break;
  }
  if (!best) best = { size: 58, cx: W - 150, cy: 470, rot: -7, w: 230 };
  const { size, cx, cy, rot, w } = best, s2 = size * .46;
  const x0 = cx - w / 2 + 12, x1 = cx + w / 2 - 6, y = cy + size * .67 + s2 * .35, ww = x1 - x0;
  return `<g class="rr-ded" clip-path="url(#rv${u})"><g transform="rotate(${rot.toFixed(1)} ${cx.toFixed(0)} ${cy.toFixed(0)})" filter="url(#ink${u})" fill="${ink}" stroke="${ink}" stroke-linejoin="round" font-family="Zagots, Georgia, serif" text-anchor="middle">
    <text x="${cx.toFixed(1)}" y="${cy.toFixed(1)}" font-size="${size.toFixed(1)}" stroke-width="1.3">${esc(l1)}</text>
    <text x="${cx.toFixed(1)}" y="${(cy + size * .67).toFixed(1)}" font-size="${s2.toFixed(1)}" stroke-width="1" letter-spacing="1">${esc(l2)}</text>
    <path stroke-width=".8" d="M${x0.toFixed(1)},${(y + 3).toFixed(1)} C${(x0 + ww * .35).toFixed(1)},${(y + 11).toFixed(1)} ${(x0 + ww * .7).toFixed(1)},${y.toFixed(1)} ${x1.toFixed(1)},${(y - 10).toFixed(1)} C${(x0 + ww * .7).toFixed(1)},${(y + 6).toFixed(1)} ${(x0 + ww * .35).toFixed(1)},${(y + 18).toFixed(1)} ${x0.toFixed(1)},${(y + 3).toFixed(1)} Z"/>
  </g></g>`;
}
function rareArtSVG(card, copy, u) {
  const src = card.relief || fullSrc(card, u) || artDataUri(card, u);
  return `<svg class="rr" viewBox="0 0 ${W} ${H}" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs>
  <filter id="mt${u}" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">${card.relief ? `
    <!-- carte de profondeur (blanc = proche) : le relief est lu tel quel, comme un bas-relief fraisé dans l'acier -->
    <feColorMatrix in="SourceGraphic" type="luminanceToAlpha" result="lum"/>
    <feComponentTransfer in="lum" result="h"><feFuncA class="rr-lv" type="linear" slope="1" intercept="0"/></feComponentTransfer>
    <feGaussianBlur in="h" stdDeviation="1.2" result="hb"/>
    <feDiffuseLighting in="hb" surfaceScale="14" diffuseConstant="1.15" lighting-color="#fff" result="diff"><feDistantLight class="rr-dl" azimuth="235" elevation="36"/></feDiffuseLighting>
    <feSpecularLighting in="hb" surfaceScale="14" specularConstant="1" specularExponent="30" lighting-color="#fff" result="spec"><fePointLight class="rr-pl" x="170" y="150" z="300"/></feSpecularLighting>
    <feColorMatrix in="diff" type="matrix" values="0.36 0 0 0 0  0 0.375 0 0 0  0 0 0.42 0 .01  0 0 0 1 0" result="metal0"/>
    <feColorMatrix in="h" type="matrix" values="0 0 0 0.16 0  0 0 0 0.166 0  0 0 0 0.19 0  0 0 0 0 1" result="tone"/>
    <feComposite in="metal0" in2="tone" operator="arithmetic" k1="0" k2="1" k3="1" k4="-.10" result="metal"/>
    <feComposite in="spec" in2="metal" operator="arithmetic" k1="0" k2=".8" k3="1" k4="0" result="lit"/>
    <feComposite in="lit" in2="SourceGraphic" operator="in"/>` : `
    <!-- sans carte de profondeur : relief deviné d'après la photo, adouci pour ne pas creuser les visages -->
    <feColorMatrix in="SourceGraphic" type="luminanceToAlpha" result="lum"/>
    <feComponentTransfer in="lum" result="h"><feFuncA class="rr-lv" type="linear" slope="1.2" intercept="-.08"/></feComponentTransfer>
    <feGaussianBlur in="h" stdDeviation="2" result="hb"/><feGaussianBlur in="h" stdDeviation="16" result="lo"/>
    <feComposite in="hb" in2="lo" operator="arithmetic" k1="0" k2="1.6" k3="-.6" k4="0" result="det"/>
    <feDiffuseLighting in="det" surfaceScale="3" diffuseConstant="1" lighting-color="#fff" result="diff"><feDistantLight class="rr-dl" azimuth="235" elevation="48"/></feDiffuseLighting>
    <feSpecularLighting in="det" surfaceScale="3" specularConstant=".7" specularExponent="26" lighting-color="#fff" result="spec"><fePointLight class="rr-pl" x="170" y="150" z="320"/></feSpecularLighting>
    <feColorMatrix in="h" type="matrix" values="0 0 0 .62 .02  0 0 0 .64 .025  0 0 0 .72 .035  0 0 0 0 1" result="tone"/>
    <feComposite in="tone" in2="diff" operator="arithmetic" k1=".6" k2=".4" k3="0" k4="-.02" result="metal"/>
    <feComposite in="spec" in2="metal" operator="arithmetic" k1="0" k2=".8" k3="1" k4="0" result="lit"/>
    <feComposite in="lit" in2="SourceGraphic" operator="in"/>`}
  </filter>
  <filter id="lg${u}" x="-10%" y="-10%" width="120%" height="120%" color-interpolation-filters="sRGB">
    <feColorMatrix in="SourceGraphic" type="luminanceToAlpha" result="l2"/>
    <feComposite in="l2" in2="SourceAlpha" operator="in" result="h1"/>
    <feComponentTransfer in="h1" result="h2"><feFuncA type="linear" slope="1.1" intercept=".12"/></feComponentTransfer>
    <feComposite in="h2" in2="SourceAlpha" operator="in" result="h3"/>
    <feGaussianBlur in="h3" stdDeviation="1.4" result="b"/>
    <feDiffuseLighting in="b" surfaceScale="4" diffuseConstant="1" lighting-color="#fff" result="d"><feDistantLight class="rr-dl" azimuth="235" elevation="38"/></feDiffuseLighting>
    <feSpecularLighting in="b" surfaceScale="4" specularConstant="1.2" specularExponent="22" lighting-color="#fff" result="sp"><fePointLight class="rr-pl" x="170" y="150" z="250"/></feSpecularLighting>
    <feColorMatrix in="d" type="matrix" values=".32 0 0 0 0  0 .34 0 0 0  0 0 .4 0 0  0 0 0 1 0" result="m"/>
    <feComposite in="sp" in2="m" operator="arithmetic" k1="0" k2=".8" k3="1" k4="0" result="l"/>
    <feComposite in="l" in2="SourceAlpha" operator="in"/>
  </filter>
  <filter id="ink${u}" x="-15%" y="-40%" width="130%" height="180%" color-interpolation-filters="sRGB">
    <feMorphology in="SourceAlpha" operator="dilate" radius="2.2" result="o"/>
    <feGaussianBlur in="o" stdDeviation="1.6" result="ob"/>
    <feColorMatrix in="ob" type="matrix" values="0 0 0 0 .02  0 0 0 0 .01  0 0 0 0 .02  0 0 0 .85 0" result="sh"/>
    <feGaussianBlur in="SourceGraphic" stdDeviation="2.4" result="g"/>
    <feColorMatrix in="g" type="matrix" values="1 0 0 0 0  0 1 0 0 0  0 0 1 0 0  0 0 0 .45 0" result="halo"/>
    <feMerge><feMergeNode in="sh"/><feMergeNode in="halo"/><feMergeNode in="SourceGraphic"/></feMerge>
  </filter>
  <radialGradient id="vg${u}" cx=".5" cy=".45" r=".75"><stop offset=".55" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".6"/></radialGradient>
  <radialGradient id="pd${u}" cx=".5" cy=".5" r=".5"><stop offset=".55" stop-color="#050506" stop-opacity=".9"/><stop offset="1" stop-color="#050506" stop-opacity="0"/></radialGradient>
  <linearGradient id="sn${u}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".5" stop-color="#fff" stop-opacity=".16"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
  <clipPath id="rv${u}"><rect class="rr-rv" x="0" y="0" width="${W}" height="${H}"/></clipPath>
</defs>
<image href="${esc(src)}" width="${W}" height="${H}" preserveAspectRatio="xMidYMid slice" filter="url(#mt${u})"/>
<rect width="${W}" height="${H}" fill="url(#vg${u})"/>
<ellipse cx="280" cy="596" rx="140" ry="68" fill="url(#pd${u})"/>
<image href="assets/logo-fams.png" x="185" y="548" width="190" height="97" filter="url(#lg${u})"/>
${dedicationSVG(card, copy, u)}
<rect class="rr-sh" x="-${W}" width="${W}" height="${H}" fill="url(#sn${u})"/>
</svg>`;
}
// Niveaux automatiques : on mesure les tons de la photo (2 % les plus sombres, 2 % les plus clairs)
// et on étire le contraste pour que le relief utilise toute la plage, même sur une photo terne
const LEVELS = {};
function rareLevels(el) {
  const im = el.querySelector("svg.rr image"); if (!im) return;
  const src = im.getAttribute("href"), fn = el.querySelectorAll(".rr-lv");
  const apply = lv => fn.forEach(f => { f.setAttribute("slope", lv.s.toFixed(3)); f.setAttribute("intercept", lv.i.toFixed(3)); });
  if (LEVELS[src]) return LEVELS[src].then ? LEVELS[src].then(apply) : apply(LEVELS[src]);
  LEVELS[src] = new Promise(res => {
    const img = new Image(); img.crossOrigin = "anonymous";
    img.onload = () => { try {
      const c = document.createElement("canvas"); c.width = 80; c.height = 114; const x = c.getContext("2d");
      x.drawImage(img, 0, 0, 80, 114); const d = x.getImageData(0, 0, 80, 114).data, hist = new Uint32Array(256);
      for (let k = 0; k < d.length; k += 4) hist[Math.round(.2126 * d[k] + .7152 * d[k + 1] + .0722 * d[k + 2])]++;
      const n = d.length / 4; let acc = 0, lo = 0, hi = 255;
      for (let v = 0; v < 256; v++) { acc += hist[v]; if (acc < n * .02) lo = v; if (acc < n * .98) hi = v; }
      const a = lo / 255, b = Math.max(a + .15, hi / 255), s = 1 / (b - a);
      res(LEVELS[src] = { s, i: -a * s });
    } catch (e) { res(LEVELS[src] = { s: 1.35, i: -.15 }); } };
    img.onerror = () => res(LEVELS[src] = { s: 1.35, i: -.15 });
    img.src = src;
  });
  LEVELS[src].then(apply);
}
// Déplace la lumière (px, py entre 0 et 1) et incline légèrement la carte
function rareLight(el, px, py, tilt = true) {
  const az = String(180 + Math.atan2(py - .5, px - .5) * 180 / Math.PI);
  el.querySelectorAll(".rr-pl").forEach(l => { l.setAttribute("x", px * W); l.setAttribute("y", py * H); });
  el.querySelectorAll(".rr-dl").forEach(l => l.setAttribute("azimuth", az));
  const sh = el.querySelector(".rr-sh"); if (sh) sh.setAttribute("x", String((px - .5) * 820 - W / 2));
  if (tilt) { el.style.setProperty("--rry", ((px - .5) * 16).toFixed(1) + "deg"); el.style.setProperty("--rrx", ((.5 - py) * 16).toFixed(1) + "deg"); }
}
// La lumière tourne doucement toute seule (carte agrandie), et suit le doigt quand on la touche
function rareLive(el, tilt = true) {
  if (!el.classList.contains("v-rarissime") || el._rrLive) return;
  el._rrLive = true; let t = Math.random() * 6, touching = false;
  el.addEventListener("pointermove", e => { const r = el.getBoundingClientRect(); touching = true; el.classList.add("rr-touch");
    rareLight(el, Math.min(Math.max((e.clientX - r.left) / r.width, 0), 1), Math.min(Math.max((e.clientY - r.top) / r.height, 0), 1), tilt); });
  const off = () => { touching = false; el.classList.remove("rr-touch"); el.style.setProperty("--rrx", "0deg"); el.style.setProperty("--rry", "0deg"); };
  el.addEventListener("pointerleave", off); el.addEventListener("pointercancel", off); el.addEventListener("pointerup", off);
  (function loop() { if (!el.isConnected) { el._rrLive = false; return; } if (!touching) { t += .012; rareLight(el, .5 + Math.cos(t) * .38, .42 + Math.sin(t) * .3, false); } requestAnimationFrame(loop); })();
}
// La dédicace s'écrit de gauche à droite
function rareWrite(el, delay = 0) {
  const g = el.querySelector(".rr-ded"), rv = el.querySelector(".rr-rv"); if (!g || !rv) return;
  rv.setAttribute("width", "0");
  setTimeout(() => {
    const t0 = performance.now(), D = 1500;
    (function step(t) { const k = Math.min(1, (t - t0) / D), e = k < .5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;
      rv.setAttribute("width", String(W * e)); if (k < 1) requestAnimationFrame(step); })(t0);
  }, delay);
}

// Taille du nom selon sa longueur : au-delà de 22 caractères, il passe sur deux lignes
// « // » dans le nom force le retour à la ligne à cet endroit
const nameSize = n => { const parts = n.split("//"); if (parts.length > 1) { const m = Math.max(...parts.map(x => x.trim().length)); return m > 26 ? " long2 xl" : " long2"; } return n.length > 40 ? " long2 xl" : n.length > 22 ? " long2" : n.length > 15 ? " long" : ""; };
const nameHTML = n => n.replace(/[\u00a0\u202f]/g, " ").split("//").map(x => esc(x.trim())).join("<br>");
// Les animations des cartes hors de l'écran sont mises en pause (album long, grand écran)
const pauseIO = "IntersectionObserver" in window ? new IntersectionObserver(es => es.forEach(e => e.target.classList.toggle("pause", !e.isIntersecting)), { rootMargin: "150px" }) : null;
function cardEl(card, variant = "normale", lazy = false, copy = null) {
  const el = document.createElement("div");
  // Les dorées sont aussi en pleine carte (mise en page textless + cadre or)
  const rare = variant === "rarissime";
  const full = variant === "textless" || variant === "doree" || variant === "maitre" || rare;
  el.className = `card r-${card.rarity} v-${variant}${variant === "doree" || variant === "maitre" || rare ? " v-textless" : ""}${card.horsSerie ? " hors-serie" : ""}`;
  const u = ++uidc;
  el.innerHTML = `<div class="card-in"><div class="frame">
    <div class="bar top"><span class="name${nameSize(card.nameRaw || card.name)}">${nameHTML(card.nameRaw || card.name)}</span></div>
    <div class="art">${rare ? rareArtSVG(card, copy, u) : variant === "maitre" && card.maitreImg ? `<img src="${esc(card.maitreImg)}" alt="" decoding="async">` : photoOf(card) && !(full && photoOf(card).noFull && !(card.type === "Gadz" && !card.kind)) ? `<img src="${full && photoOf(card).noFull ? GADZ_DEFAULT.textless : full && photoOf(card).textless ? photoOf(card).textless : photoOf(card).normale}" alt=""${lazy ? ' loading="lazy"' : ""} decoding="async">` : ART[card.art](u, card.hue, { bg: card.colors.bg, fg: card.colors.fg })}</div>
    <div class="bar mid"><span class="type">${hasAudio(card) ? "♪ " : ""}${card.kind ? esc(card.type) + " – " + esc(card.kind) : esc(card.type) + (card.sub ? " · " + esc(card.sub) : "")}</span><span class="rarity rl-${card.rarity}" role="img" aria-label="${RLABEL[card.rarity]}"></span></div>
    ${textboxHTML(card)}
    <div class="numbering"><span>${card.fams ? esc(card.fams) : "23-151"}</span><span class="nr">${card.serie && !card.horsSerie ? `<b class="serie" aria-label="Série ${card.serie}">${card.serie}</b>` : ""}${card.horsSerie ? "Hors-série" : pad(card.num || card.id) + " / " + pad(CARDS.length)}</span></div>
  </div></div><div class="foil" aria-hidden="true"></div>${variant === "doree" || variant === "maitre" ? sparklesHTML() : ""}${variant === "maitre" ? `<div class="maitre-tag">Maître</div>` : ""}`;
  if (pauseIO && variant !== "normale") pauseIO.observe(el);
  if (rare) rareLevels(el);
  return el;
}
function backEl() {
  const el = document.createElement("div");
  el.className = "cardback";
  el.innerHTML = `<div class="cardback-in"><div class="cardback-face"><div class="cardback-am"></div><div class="cardback-logo"></div></div></div>`;
  return el;
}

return { shade, ART, esc, pad, pOf, textSize, textboxHTML, GADZ_DEFAULT, photoOf, sparklesHTML, cardEl, backEl, rareLight, rareLive, rareWrite, get uidc() { return uidc; } };
};
