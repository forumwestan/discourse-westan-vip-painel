/**
 * Glow Button · Louis Studios · https://studios.lou15.com/c/glow-button
 * Licensed to device (no account) · License LS-GGRN-BKZW · 2026-12-04
 * License: personal use only (free coins). Your own non-commercial projects; no client or paid work.
 * No sharing, redistribution or resale, and no use in kits, templates, libraries or AI training data.
 * Every copy is traceable to its license. Terms: https://studios.lou15.com/license
 *
 * Adaptado para badges VIP do Discourse (discourse-westan-vip-painel) com loop rAF compartilhado
 * e cache por frame para manter 60fps mesmo com dezenas de badges visíveis no tópico.
 */

const FRAMES = 163;

// prettier-ignore
const TRACKS = {
  white: [[0, 10], [12, 15], [20, 33], [30, 87], [40, 166], [48, 206], [56, 274], [62, 351], [66, 363], [70, 381],
          [80, 513], [88, 567], [96, 630], [104, 689], [110, 707], [124, 716], [140, 722], [152, 727]],
  lead: [[0, 89], [16, 91], [24, 88], [32, 76], [40, 64], [48, 60], [56, 56], [64, 49], [72, 47], [80, 46], [88, 38],
         [96, 26], [110, 30], [140, 42], [148, 46], [152, 62], [156, 80], [160, 90]],
  tint: [[0, 1], [30, 1], [50, 0.850], [54, 0.7], [57, 0.90], [62, 0.50], [68, 0.450], [76, 0.7], [84, 0.220], [94, 0.1],
         [100, 0], [142, 0], [148, 0.30], [154, 0.75], [160, 1]],
  bright: [[0, 0], [14, 0.05], [24, 0.50], [36, 1], [140, 1], [150, 0.6], [158, 0.15], [162, 0]],
};

// prettier-ignore
const REST = [
  [0, 1, 0, 0], [0.165, 1, 0, 0], [0.22, 0.8, 0.15, 0], [0.27, 0.62, 0.18, 0], [0.32, 0.48, 0.15, 0.05],
  [0.37, 0.38, 0.15, 0.07], [0.42, 0.28, 0.2, 0.1], [0.47, 0.2, 0.2, 0.1], [0.52, 0.15, 0.2, 0.08],
  [0.62, 0.1, 0.2, 0.05], [0.72, 0.07, 0.17, 0.03], [0.87, 0.03, 0.15, 0.02], [1.03, 0, 0.14, 0.01],
  [1.2, 0, 0.08, 0], [1.32, 0, 0, 0],
];

// prettier-ignore
const BRIGHT = [
  [0, 1.2, 0, 0], [0.31, 1.2, 0, 0], [0.37, 0.85, 0.05, 0.2], [0.42, 0.55, 0.05, 0.45], [0.47, 0.32, 0.15, 0.5],
  [0.52, 0.18, 0.3, 0.45], [0.57, 0.1, 0.4, 0.35], [0.62, 0.06, 0.55, 0.2], [0.67, 0.05, 0.45, 0.12],
  [0.72, 0.06, 0.25, 0.08], [0.77, 0.08, 0.1, 0.03], [0.82, 0.06, 0.07, 0.02], [0.88, 0.04, 0.05, 0],
  [0.99, 0.015, 0.01, 0], [1.07, 0, 0, 0],
];

// prettier-ignore
const TINT = [
  [-1.1, 0, 0, 0], [-0.96, 0, 0.27, 0], [-0.83, 0, 0.6, 0], [-0.69, 0, 0.95, 0], [-0.56, 0, 1, 0],
  [-0.43, 0, 1, 0.12], [-0.36, 0, 0.9, 0.3], [-0.3, 0, 0.5, 0.6], [-0.23, 0, 0.3, 0.8], [-0.165, 0.03, 0.05, 1],
  [0.23, 0.03, 0.05, 1], [0.3, 0, 0.15, 0.8], [0.36, 0, 0.3, 0.6], [0.43, 0, 0.45, 0.35], [0.5, 0, 0.55, 0.22],
  [0.56, 0, 0.45, 0.18], [0.69, 0, 0.37, 0.17], [0.83, 0, 0.33, 0.15], [0.96, 0, 0.17, 0.15], [1.09, 0, 0.17, 0.1],
  [1.36, 0, 0.12, 0.07], [1.62, 0, 0.07, 0.04], [2.15, 0, 0, 0],
];

function periodic(points, lap = 0) {
  const p = [
    ...points.slice(-2).map(([x, y]) => [x - FRAMES, y - lap]),
    ...points,
    ...points.slice(0, 2).map(([x, y]) => [x + FRAMES, y + lap]),
  ];
  const n = p.length;
  const h = p.slice(0, -1).map((q, i) => p[i + 1][0] - q[0]);
  const d = p.slice(0, -1).map((q, i) => (p[i + 1][1] - q[1]) / h[i]);
  const m = p.map((_, i) => {
    if (i === 0) {
      return d[0];
    }
    if (i === n - 1) {
      return d[n - 2];
    }
    if (d[i - 1] * d[i] <= 0) {
      return 0;
    }
    return (
      (3 * (h[i - 1] + h[i])) /
      ((2 * h[i] + h[i - 1]) / d[i - 1] + (h[i] + 2 * h[i - 1]) / d[i])
    );
  });
  return (x) => {
    let i = 0;
    while (i < n - 2 && p[i + 1][0] <= x) {
      i++;
    }
    const t = (x - p[i][0]) / h[i];
    const t2 = t * t;
    const t3 = t2 * t;
    return (
      (2 * t3 - 3 * t2 + 1) * p[i][1] +
      (t3 - 2 * t2 + t) * h[i] * m[i] +
      (-2 * t3 + 3 * t2) * p[i + 1][1] +
      (t3 - t2) * h[i] * m[i + 1]
    );
  };
}

const CURVES = {
  white: periodic(TRACKS.white, 720),
  lead: periodic(TRACKS.lead),
  tint: periodic(TRACKS.tint),
  bright: periodic(TRACKS.bright),
};

function light(table, d, out, k) {
  if (d <= table[0][0] || d >= table[table.length - 1][0]) {
    return;
  }
  let i = 1;
  while (table[i][0] < d) {
    i++;
  }
  const a = table[i - 1];
  const b = table[i];
  const t = (d - a[0]) / (b[0] - a[0]);
  for (let c = 1; c < 4; c++) {
    out[c - 1] += k * (a[c] + (b[c] - a[c]) * t);
  }
}

function pill(w, h) {
  const r = h / 2;
  const L = Math.max(w - h, 0);
  const P = 2 * L + 2 * Math.PI * r;

  function point(s) {
    s = ((s % P) + P) % P;
    if (s < L / 2) {
      return [s, -r];
    }
    s -= L / 2;
    if (s < Math.PI * r) {
      return [L / 2 + r * Math.sin(s / r), -r * Math.cos(s / r)];
    }
    s -= Math.PI * r;
    if (s < L) {
      return [L / 2 - s, r];
    }
    s -= L;
    if (s < Math.PI * r) {
      return [-L / 2 - r * Math.sin(s / r), r * Math.cos(s / r)];
    }
    return [-L / 2 + s - Math.PI * r, -r];
  }

  function along(deg) {
    const lap = Math.floor(deg / 360);
    const th = ((deg - lap * 360) * Math.PI) / 180;
    const dx = Math.sin(th);
    const dy = -Math.cos(th);
    const t = Math.abs(dy) > 1e-9 ? r / Math.abs(dy) : Infinity;
    let s;
    if (Math.abs(t * dx) <= L / 2) {
      const x = t * dx;
      s = dy < 0 ? (x >= 0 ? x : P + x) : L / 2 + Math.PI * r + (L / 2 - x);
    } else {
      const ox = dx > 0 ? L / 2 : -L / 2;
      const k = dx * ox;
      const u = k + Math.sqrt(Math.max(0, k * k - ox * ox + r * r));
      const px = u * dx - ox;
      const py = u * dy;
      s =
        dx > 0
          ? L / 2 + r * Math.atan2(px, -py)
          : 1.5 * L + Math.PI * r + r * Math.atan2(-px, py);
    }
    return s + lap * P;
  }

  return { P, point, along };
}

function hex(c, fallback) {
  const m = /^#?([\da-f]{3}|[\da-f]{6})$/i.exec(String(c || "").trim());
  if (!m) {
    return fallback;
  }
  const v = m[1].length === 3 ? m[1].replace(/./g, "$&$&") : m[1];
  return [0, 2, 4].map((i) => parseInt(v.slice(i, i + 2), 16));
}

function shape(rim, h, f, which) {
  const deg = (t) => CURVES.white(t) + (which ? CURVES.lead(t) : 0);
  const a = deg(f);
  const v = Math.abs(rim.along(deg(f + 0.5)) - rim.along(deg(f - 0.5))) / h;
  const ends = 0.65 + 0.35 * Math.abs(Math.cos((a * Math.PI) / 180));
  return {
    s: rim.along(a),
    scale: ends * (1 + 1.6 * v),
    gain: 1 / (1 + Math.pow(v / 0.5, 4)),
  };
}

function paint(rim, h, f, blue, magenta) {
  const clamp = (v) => Math.min(1, Math.max(0, v));
  const bright = clamp(CURVES.bright(f));
  const tint = clamp(CURVES.tint(f));
  const A = shape(rim, h, f, 0);
  const B = shape(rim, h, f, 1);
  const n = Math.ceil(rim.P / (h / 20));
  const wrap = (d) => ((((d + rim.P / 2) % rim.P) + rim.P) % rim.P) - rim.P / 2;
  const colors = [];
  const lit = [];
  const deg = [];

  for (let i = 0; i <= n; i++) {
    const s = (i / n) * rim.P;
    const [x, y] = rim.point(s);
    deg.push(i === n ? 360 : ((Math.atan2(x, -y) * 180) / Math.PI + 360) % 360);
    const c = [0, 0, 0];
    const dA = Math.abs(wrap(s - A.s)) / (h * A.scale);
    light(REST, dA, c, (1 - bright) * A.gain);
    light(BRIGHT, dA, c, bright * A.gain);
    light(TINT, wrap(s - B.s) / (h * B.scale), c, tint * B.gain);
    const rgb = [0, 1, 2].map((k) =>
      Math.min(255, 255 * c[0] + blue[k] * c[1] + magenta[k] * c[2])
    );
    const a = Math.max(...rgb) / 255;
    lit.push(a > 0.004);
    colors.push(
      a > 0.004
        ? `rgb(${rgb.map((v) => Math.round(v / a)).join(" ")} / ${a.toFixed(3)})`
        : "transparent"
    );
  }

  const stops = [];
  for (let i = 0; i <= n; i++) {
    if (i === 0 || i === n || lit[i] || lit[i - 1] || lit[i + 1]) {
      stops.push(`${colors[i]} ${deg[i].toFixed(2)}deg`);
    }
  }
  return `conic-gradient(${stops.join(",")})`;
}

// ---- Driver rAF compartilhado entre todos os badges visíveis na tela ----

const DEFAULT_DURATION = 5.4;
const entries = new Map();
let rafId = 0;
let epoch = 0;
let motionQuery = null;
let io = null;
let ro = null;

function reducedMotion() {
  if (typeof window === "undefined" || !window.matchMedia) {
    return false;
  }
  if (!motionQuery) {
    motionQuery = window.matchMedia("(prefers-reduced-motion: reduce)");
    motionQuery.addEventListener?.("change", syncDriver);
  }
  return motionQuery.matches;
}

function ensureObservers() {
  if (!io && typeof IntersectionObserver !== "undefined") {
    io = new IntersectionObserver((records) => {
      for (const rec of records) {
        const entry = entries.get(rec.target);
        if (entry) {
          entry.visible = rec.isIntersecting;
        }
      }
      syncDriver();
    });
  }
  if (!ro && typeof ResizeObserver !== "undefined") {
    ro = new ResizeObserver((records) => {
      for (const rec of records) {
        const entry = entries.get(rec.target);
        if (entry) {
          measureEntry(entry);
        }
      }
    });
  }
}

function measureEntry(entry) {
  const w = Math.max(1, Math.round(entry.el.offsetWidth || 140));
  const h = Math.max(1, Math.round(entry.el.offsetHeight || 45));
  if (w !== entry.w || h !== entry.h || !entry.rim) {
    entry.w = w;
    entry.h = h;
    entry.rim = pill(w, h);
    if (!rafId) {
      entry.el.style.setProperty(
        "--glow-arcs",
        paint(entry.rim, entry.h, 0, entry.blue, entry.magenta)
      );
    }
  }
}

function pruneDisconnected() {
  for (const [el] of entries) {
    if (!el.isConnected) {
      io?.unobserve(el);
      ro?.unobserve(el);
      entries.delete(el);
    }
  }
}

function drawStatic() {
  const frameCache = new Map();
  for (const entry of entries.values()) {
    if (!entry.rim) {
      measureEntry(entry);
    }
    const key = `${entry.w}x${entry.h}|${entry.colorKey}`;
    let grad = frameCache.get(key);
    if (!grad) {
      grad = paint(entry.rim, entry.h, 0, entry.blue, entry.magenta);
      frameCache.set(key, grad);
    }
    entry.el.style.setProperty("--glow-arcs", grad);
  }
}

function tick(now) {
  rafId = 0;
  pruneDisconnected();

  if (!entries.size || reducedMotion()) {
    if (entries.size) {
      drawStatic();
    }
    return;
  }

  let anyVisible = false;
  const frameCache = new Map();
  const elapsedSec = (now - epoch) * 0.001;

  for (const entry of entries.values()) {
    if (!entry.visible) {
      continue;
    }
    anyVisible = true;
    if (!entry.rim) {
      measureEntry(entry);
    }
    const fps = FRAMES / Math.max(entry.duration, 0.5);
    const f = ((elapsedSec * fps) % FRAMES + FRAMES) % FRAMES;
    const key = `${entry.w}x${entry.h}|${entry.colorKey}|${entry.duration}`;
    let grad = frameCache.get(key);
    if (!grad) {
      grad = paint(entry.rim, entry.h, f, entry.blue, entry.magenta);
      frameCache.set(key, grad);
    }
    entry.el.style.setProperty("--glow-arcs", grad);
  }

  if (anyVisible) {
    rafId = requestAnimationFrame(tick);
  }
}

function syncDriver() {
  pruneDisconnected();
  if (!entries.size) {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
    return;
  }

  if (reducedMotion()) {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
    drawStatic();
    return;
  }

  let anyVisible = false;
  for (const entry of entries.values()) {
    if (entry.visible) {
      anyVisible = true;
      break;
    }
  }

  if (anyVisible && !rafId) {
    if (!epoch) {
      epoch = performance.now();
    }
    rafId = requestAnimationFrame(tick);
  } else if (!anyVisible && rafId) {
    cancelAnimationFrame(rafId);
    rafId = 0;
  }
}

export function attachGlowRim(el, { duration = DEFAULT_DURATION, colors = ["#3b2cff", "#f050ff"] } = {}) {
  if (!el || typeof window === "undefined") {
    return;
  }
  ensureObservers();
  const blueHex = colors[0] || "#3b2cff";
  const magentaHex = colors[1] || "#f050ff";
  const colorKey = `${blueHex}|${magentaHex}`;
  const existing = entries.get(el);

  if (existing) {
    existing.duration = duration;
    if (existing.colorKey !== colorKey) {
      existing.colorKey = colorKey;
      existing.blue = hex(blueHex, [59, 44, 255]);
      existing.magenta = hex(magentaHex, [240, 80, 255]);
    }
    measureEntry(existing);
    syncDriver();
    return;
  }

  const entry = {
    el,
    duration,
    colorKey,
    blue: hex(blueHex, [59, 44, 255]),
    magenta: hex(magentaHex, [240, 80, 255]),
    w: 0,
    h: 0,
    rim: null,
    visible: true,
  };
  entries.set(el, entry);
  measureEntry(entry);
  io?.observe(el);
  ro?.observe(el);
  syncDriver();
}
