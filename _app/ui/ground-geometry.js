(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.GroundGeometry = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // Ground geometry of the game camera: where a circle on the floor (a range ring, a tower footprint) lands on the
  // screen. Pure functions, no DOM.
  //
  // Model, measured on a real match (1920x1009 client): a pinhole camera pitched PITCH degrees below the horizon, vertical
  // field of view FOV, optical centre at the centre of the client, over a flat floor at height h studs under the camera.
  //   f = (H / 2) / tan(FOV / 2)        v = y - H / 2        q(v) = sin(pitch) + (v / f) cos(pitch)
  //   floor point under pixel (x, y):  X = (x - W / 2) h / (f q) ... see toGround
  //   local scale in px per stud: horizontal (f / h) q, vertical (f / h) q^2
  // So a circle on the floor is NOT an ellipse centred on its marker: it is a conic whose far side is smaller.

  const DEG = Math.PI / 180;
  const HORIZON_EPS = 1e-6;
  const TIGHT_PX = 1.5;

  const DEFAULTS = Object.freeze({
    pitchDeg: 80,
    fovDeg: 70,
    // Camera height over the floor in studs. 'zoomedIn' (one zoom step closer, e.g. Cataclysm) is an ESTIMATE from
    // touching towers; refine it with fitHeight() on a real ring capture.
    cameraHeights: Object.freeze({
      normal: Object.freeze({ value: 44.35, estimated: false }),
      zoomedIn: Object.freeze({ value: 36.0, estimated: true }),
    }),
    cameraHeight: 44.35,
  });

  function pick(value, fallback, name, check) {
    const v = value === undefined || value === null ? fallback : value;
    if (typeof v !== 'number' || !Number.isFinite(v) || !check(v)) throw new RangeError(`Invalid ${name}: ${String(value)}`);
    return v;
  }

  function cameraFor(options) {
    const o = options || {};
    const width = pick(o.width, undefined, 'width', (v) => v > 0);
    const height = pick(o.height, undefined, 'height', (v) => v > 0);
    const h = pick(o.cameraHeight, DEFAULTS.cameraHeight, 'cameraHeight', (v) => v > 0);
    const pitchDeg = pick(o.pitchDeg, DEFAULTS.pitchDeg, 'pitchDeg', (v) => v > 0 && v < 90);
    const fovDeg = pick(o.fovDeg, DEFAULTS.fovDeg, 'fovDeg', (v) => v > 0 && v < 180);
    const f = height / 2 / Math.tan((fovDeg * DEG) / 2);
    return Object.freeze({
      width,
      height,
      cameraHeight: h,
      pitchDeg,
      fovDeg,
      f,
      st: Math.sin(pitchDeg * DEG),
      ct: Math.cos(pitchDeg * DEG),
      cx: width / 2,
      cy: height / 2,
    });
  }

  const finite = (...v) => v.every((n) => typeof n === 'number' && Number.isFinite(n));

  // Pixel -> floor point {x: right, y: forward} in studs, origin under the camera. null above the horizon.
  function toGround(cam, x, y) {
    if (!finite(x, y)) return null;
    const u = (x - cam.cx) / cam.f;
    const v = (y - cam.cy) / cam.f;
    const q = cam.st + v * cam.ct;
    if (!(q > HORIZON_EPS)) return null;
    const k = cam.cameraHeight / q;
    return { x: u * k, y: (cam.ct - v * cam.st) * k };
  }

  // Floor point -> pixel. Exact inverse of toGround.
  function toImage(cam, X, Y) {
    if (!finite(X, Y)) return null;
    const z = Y * cam.ct + cam.cameraHeight * cam.st;
    if (!(z > HORIZON_EPS)) return null;
    const yd = cam.cameraHeight * cam.ct - Y * cam.st;
    return { x: cam.cx + (cam.f * X) / z, y: cam.cy + (cam.f * yd) / z };
  }

  // Pixels per stud at a pixel: {x: along the row, y: along the column}.
  function localScale(cam, x, y) {
    if (!finite(x, y)) return null;
    const q = cam.st + ((y - cam.cy) / cam.f) * cam.ct;
    if (!(q > HORIZON_EPS)) return null;
    const s = (cam.f / cam.cameraHeight) * q;
    return { x: s, y: s * q };
  }

  // Distance on the floor, in studs, between two pixels.
  function distance(cam, a, b) {
    const ga = a && toGround(cam, a.x, a.y);
    const gb = b && toGround(cam, b.x, b.y);
    return ga && gb ? Math.hypot(ga.x - gb.x, ga.y - gb.y) : null;
  }

  // Points (pixels) of the circle of radius radiusStuds on the floor around pixel (cx, cy). [] when it cannot be drawn.
  function circlePoints(cam, cx, cy, radiusStuds, n) {
    const count = Number.isInteger(n) && n >= 3 ? n : 96;
    const g = toGround(cam, cx, cy);
    if (!g || !finite(radiusStuds) || radiusStuds < 0) return [];
    const out = [];
    for (let i = 0; i < count; i++) {
      const a = (2 * Math.PI * i) / count;
      const p = toImage(cam, g.x + radiusStuds * Math.cos(a), g.y + radiusStuds * Math.sin(a));
      if (!p) return [];
      out.push(p);
    }
    return out;
  }

  // Closed SVG path for <path d>; '' when the circle cannot be drawn.
  function circlePath(cam, cx, cy, radiusStuds, n) {
    const pts = circlePoints(cam, cx, cy, radiusStuds, n);
    if (pts.length < 3) return '';
    return pts.map((p, i) => `${i ? 'L' : 'M'}${p.x.toFixed(2)} ${p.y.toFixed(2)}`).join('') + 'Z';
  }

  // The range shown by the panel: base range plus the tree/aura bonus, rounded to 2 decimals like the panel.
  function effectiveRange(base, bonusPercent) {
    if (!finite(base) || base < 0) return null;
    const bonus = finite(bonusPercent) ? bonusPercent : 0;
    return Math.round(base * (1 + bonus / 100) * 100) / 100;
  }

  // Towers only collide on the same plane (ground / cliff). 'both' touches either; an unknown plane is compared.
  function comparable(a, b) {
    if (!a || !b || a === 'both' || b === 'both') return true;
    return a === b;
  }

  function normMoving(m) {
    if (typeof m === 'number') return { footprint: m, plane: undefined };
    return { footprint: m && m.footprint, plane: m && m.plane };
  }

  // Separation (studs between footprint edges) of a moving tower against every comparable tower.
  //   moving = {x, y, footprint, plane?}   others = [{x, y, footprint, plane?, id?}]
  // status: 'overlap' (the game refuses), 'tight' (< tightPx of slack: may fail after rounding), 'free'.
  function clearance(cam, moving, others, opts) {
    const tightPx = opts && finite(opts.tightPx) ? opts.tightPx : TIGHT_PX;
    const list = [];
    const gm = moving && toGround(cam, moving.x, moving.y);
    if (gm && finite(moving.footprint)) {
      const sm = localScale(cam, moving.x, moving.y);
      (others || []).forEach((o, index) => {
        if (!o || !finite(o.footprint) || !comparable(moving.plane, o.plane)) return;
        const go = toGround(cam, o.x, o.y);
        if (!go) return;
        const separation = Math.hypot(gm.x - go.x, gm.y - go.y) - (moving.footprint + o.footprint);
        const slackPx = separation * sm.x;
        const status = separation < -1e-9 ? 'overlap' : slackPx < tightPx ? 'tight' : 'free';
        list.push({ index, id: o.id, separation, slackPx, status });
      });
    }
    let worst = null;
    for (const e of list) if (!worst || e.separation < worst.separation) worst = e;
    return { status: worst ? worst.status : 'free', worst, list };
  }

  // Forbidden disc for the CENTRE of the moving tower around each other tower (radius = footprintA + footprintB).
  function keepOutPaths(cam, movingFootprint, others, opts) {
    const m = normMoving(movingFootprint);
    const n = opts && opts.points;
    const out = [];
    if (!finite(m.footprint)) return out;
    (others || []).forEach((o, index) => {
      if (!o || !finite(o.footprint) || !comparable(m.plane, o.plane)) return;
      const d = circlePath(cam, o.x, o.y, m.footprint + o.footprint, n);
      if (d) out.push({ index, id: o.id, path: d });
    });
    return out;
  }

  const offsetCache = new Map();
  function offsetsFor(radius) {
    let list = offsetCache.get(radius);
    if (list) return list;
    const dx = [];
    const dy = [];
    const items = [];
    for (let y = -radius; y <= radius; y++) for (let x = -radius; x <= radius; x++) {
      const d = x * x + y * y;
      if (d <= radius * radius) items.push([d, x, y]);
    }
    items.sort((a, b) => a[0] - b[0] || a[2] - b[2] || a[1] - b[1]);
    for (const it of items) { dx.push(it[1]); dy.push(it[2]); }
    list = { dx: Int16Array.from(dx), dy: Int16Array.from(dy), d2: Int32Array.from(items.map((i) => i[0])) };
    if (offsetCache.size > 8) offsetCache.clear();
    offsetCache.set(radius, list);
    return list;
  }

  // Nearest INTEGER pixel to `point` (rounded first) where the moving tower does not overlap any comparable tower, keeps
  // marginPx of slack, is inside the client and is not blocked. The test is always run on the final integer pixel.
  //   isBlocked(x, y) -> true when the tower centre cannot stand there (or null).
  //   opts: { maxRadiusPx = 120, marginPx = 1 }
  // Returns { x, y, distance, moved } or null when nothing is free inside maxRadiusPx.
  function nearestFree(cam, point, movingFootprint, others, isBlocked, opts) {
    const o = opts || {};
    const maxR = Math.max(0, Math.min(400, Math.floor(finite(o.maxRadiusPx) ? o.maxRadiusPx : 120)));
    const marginPx = finite(o.marginPx) ? Math.max(0, o.marginPx) : 1;
    const m = normMoving(movingFootprint);
    if (!point || !finite(point.x, point.y, m.footprint)) return null;
    const obstacles = [];
    for (const t of others || []) {
      if (!t || !finite(t.footprint) || !comparable(m.plane, t.plane)) continue;
      const g = toGround(cam, t.x, t.y);
      if (g) obstacles.push(g.x, g.y, t.footprint + m.footprint);
    }
    const px = Math.round(point.x);
    const py = Math.round(point.y);
    const { dx, dy, d2 } = offsetsFor(maxR);
    const { f, st, ct, cx, cy, cameraHeight: h } = cam;
    for (let i = 0; i < dx.length; i++) {
      const x = px + dx[i];
      const y = py + dy[i];
      if (x < 0 || y < 0 || x >= cam.width || y >= cam.height) continue;
      const v = (y - cy) / f;
      const q = st + v * ct;
      if (!(q > HORIZON_EPS)) continue;
      const k = h / q;
      const gx = ((x - cx) / f) * k;
      const gy = (ct - v * st) * k;
      const margin = marginPx / ((f / h) * q);
      let ok = true;
      for (let j = 0; j < obstacles.length; j += 3) {
        if (Math.hypot(gx - obstacles[j], gy - obstacles[j + 1]) < obstacles[j + 2] + margin) { ok = false; break; }
      }
      if (ok && typeof isBlocked === 'function' && isBlocked(x, y)) ok = false;
      if (ok) return { x, y, distance: Math.sqrt(d2[i]), moved: x !== px || y !== py };
    }
    return null;
  }

  // ---- Calibration -------------------------------------------------------------------------------------------------

  const asPoint = (c) => (Array.isArray(c) ? { x: c[0], y: c[1] } : c);

  function solve(A, b) {
    const n = b.length;
    const M = A.map((row, i) => row.concat([b[i]]));
    for (let c = 0; c < n; c++) {
      let p = c;
      for (let r = c + 1; r < n; r++) if (Math.abs(M[r][c]) > Math.abs(M[p][c])) p = r;
      if (Math.abs(M[p][c]) < 1e-12) return null;
      [M[c], M[p]] = [M[p], M[c]];
      for (let r = c + 1; r < n; r++) {
        const k = M[r][c] / M[c][c];
        for (let j = c; j <= n; j++) M[r][j] -= k * M[c][j];
      }
    }
    const x = new Array(n);
    for (let r = n - 1; r >= 0; r--) {
      let s = M[r][n];
      for (let j = r + 1; j < n; j++) s -= M[r][j] * x[j];
      x[r] = s / M[r][r];
    }
    return x;
  }

  const median = (a) => {
    if (!a.length) return NaN;
    const s = a.slice().sort((x, y) => x - y);
    const i = s.length >> 1;
    return s.length % 2 ? s[i] : (s[i - 1] + s[i]) / 2;
  };

  // Estimate the camera height from ring captures by robust least squares: each ring is {rangeStuds, center: [x, y],
  // edge: [[x, y], ...]}; the centres are refined too (with a weak prior on the given ones). Residuals are radial errors
  // in pixels. opts: { maxMedianPx = 3, minPoints = 24, minRingPoints = 6, priorPx = 3 }.
  // Returns { ok, reason?, cameraHeight, scaleCenter, medianResidual, p90Residual, heightStdErr, count, rings }.
  function fitHeight(cam0, rings, opts) {
    const o = opts || {};
    const maxMedian = finite(o.maxMedianPx) ? o.maxMedianPx : 3;
    const minPoints = finite(o.minPoints) ? o.minPoints : 24;
    const minRing = finite(o.minRingPoints) ? o.minRingPoints : 6;
    const prior = 1 / (finite(o.priorPx) && o.priorPx > 0 ? o.priorPx : 3);
    const fail = (reason) => ({ ok: false, reason, cameraHeight: null, medianResidual: null, rings: [] });
    if (!cam0 || !Array.isArray(rings)) return fail('No rings were given');
    const use = [];
    for (const r of rings) {
      const c = r && asPoint(r.center);
      if (!r || !finite(r.rangeStuds) || r.rangeStuds <= 0 || !c || !finite(c.x, c.y) || !Array.isArray(r.edge)) continue;
      const edge = r.edge.map(asPoint).filter((p) => p && finite(p.x, p.y));
      if (edge.length >= minRing) use.push({ R: r.rangeStuds, c0: c, edge });
    }
    const total = use.reduce((s, r) => s + r.edge.length, 0);
    if (!use.length || total < minPoints) return fail(`Too few ring points (${total}, need ${minPoints})`);

    const base = { width: cam0.width, height: cam0.height, pitchDeg: cam0.pitchDeg, fovDeg: cam0.fovDeg };
    const np = 1 + 2 * use.length;
    const BAD = 1e3;
    function residuals(p) {
      let cam;
      try { cam = cameraFor({ ...base, cameraHeight: p[0] }); } catch (e) { return null; }
      const r = [];
      use.forEach((ring, i) => {
        const gc = toGround(cam, p[1 + 2 * i], p[2 + 2 * i]);
        for (const e of ring.edge) {
          const ge = gc && toGround(cam, e.x, e.y);
          if (!ge) { r.push(BAD); continue; }
          const dx = ge.x - gc.x;
          const dy = ge.y - gc.y;
          const d = Math.hypot(dx, dy) || 1e-9;
          const s = localScale(cam, e.x, e.y);
          r.push((d - ring.R) * Math.hypot((s.x * dx) / d, (s.y * dy) / d));
        }
      });
      use.forEach((ring, i) => {
        r.push((p[1 + 2 * i] - ring.c0.x) * prior);
        r.push((p[2 + 2 * i] - ring.c0.y) * prior);
      });
      return r;
    }
    // Huber with k = 2 px: huber() is its IRLS weight, rho() its loss. The step is accepted on the same loss the
    // weights come from (w * x^2 is not that loss: it is 2|x| beyond k, the loss is 4|x| - 4).
    const huber = (x) => (Math.abs(x) <= 2 ? 1 : 2 / Math.abs(x));
    const rho = (x) => (Math.abs(x) <= 2 ? x * x : 4 * Math.abs(x) - 4);
    const lossOf = (r) => r.reduce((s, x) => s + rho(x), 0);

    let p = [cam0.cameraHeight];
    for (const r of use) p.push(r.c0.x, r.c0.y);
    let r0 = residuals(p);
    if (!r0) return fail('Invalid starting camera');
    let lambda = 1e-2;
    let cost = lossOf(r0);
    let JtWJ = null;
    for (let it = 0; it < 60; it++) {
      const J = [];
      for (let k = 0; k < np; k++) {
        const eps = k === 0 ? 1e-4 * p[0] : 0.01;
        const q = p.slice();
        q[k] += eps;
        const rq = residuals(q);
        if (!rq) return fail('Invalid camera while fitting');
        J.push(rq.map((v, i) => (v - r0[i]) / eps));
      }
      const w = r0.map(huber);
      const A = [];
      const g = [];
      for (let a = 0; a < np; a++) {
        A.push(new Array(np).fill(0));
        let s = 0;
        for (let i = 0; i < r0.length; i++) s += J[a][i] * w[i] * r0[i];
        g.push(-s);
      }
      for (let a = 0; a < np; a++) for (let b = a; b < np; b++) {
        let s = 0;
        for (let i = 0; i < r0.length; i++) s += J[a][i] * w[i] * J[b][i];
        A[a][b] = A[b][a] = s;
      }
      JtWJ = A.map((row) => row.slice());
      let improved = false;
      for (let tries = 0; tries < 8 && !improved; tries++) {
        const D = A.map((row, i) => row.map((v, j) => (i === j ? v + lambda * (v + 1e-9) : v)));
        const step = solve(D, g);
        if (!step) { lambda *= 10; continue; }
        const cand = p.map((v, i) => v + step[i]);
        const rc = residuals(cand);
        const cc = rc ? lossOf(rc) : Infinity;
        if (cc < cost) {
          const gain = cost - cc;
          p = cand; r0 = rc; cost = cc; lambda = Math.max(1e-7, lambda / 3); improved = true;
          if (gain < 1e-9 * (1 + cost)) it = 1e9;
        } else lambda *= 4;
      }
      if (!improved) break;
    }
    const nEdge = total;
    const edgeRes = r0.slice(0, nEdge).map(Math.abs);
    const med = median(edgeRes);
    const sorted = edgeRes.slice().sort((a, b) => a - b);
    const p90 = sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * 0.9))];
    let stdErr = null;
    if (JtWJ) {
      const sigma2 = cost / Math.max(1, nEdge - np);
      const e = new Array(np).fill(0);
      e[0] = 1;
      const col = solve(JtWJ.map((row, i) => row.map((v, j) => (i === j ? v + 1e-9 : v))), e);
      if (col && col[0] > 0) stdErr = Math.sqrt(col[0] * sigma2);
    }
    const h = p[0];
    const camFit = cameraFor({ ...base, cameraHeight: h });
    let pos = 0;
    const perRing = use.map((ring, i) => {
      const res = edgeRes.slice(pos, pos + ring.edge.length);
      pos += ring.edge.length;
      return { rangeStuds: ring.R, center: { x: p[1 + 2 * i], y: p[2 + 2 * i] }, count: ring.edge.length, medianResidual: median(res) };
    });
    const out = {
      ok: true,
      cameraHeight: h,
      scaleCenter: (camFit.f / h) * camFit.st,
      medianResidual: med,
      p90Residual: p90,
      heightStdErr: stdErr,
      count: nEdge,
      rings: perRing,
    };
    if (!(h > 5 && h < 300)) { out.ok = false; out.reason = `Implausible camera height (${h.toFixed(1)})`; }
    else if (!(med <= maxMedian)) { out.ok = false; out.reason = `Residual too large (${med.toFixed(2)} px median)`; }
    return out;
  }

  // Detect the outer edge of a range ring from two RGBA captures (same camera): `base` without the ring, `withRing` with
  // it. The game's ring is a dashed white outline with a light fill, so the edge is where the (brighter) difference stops.
  // For each of 72 floor directions the radial profile of the mean RGB difference is scanned for its steepest fall.
  // Returns [[x, y], ...] in pixels (empty when there is no ring or too little contrast).
  // opts: { rays = 72, searchStuds = 1, minContrast = 14, minPoints = 12 }
  function ringEdge(base, withRing, width, height, approxCenter, rangeStuds, cam, opts) {
    const o = opts || {};
    const rays = Number.isInteger(o.rays) && o.rays >= 8 ? o.rays : 72;
    const search = finite(o.searchStuds) && o.searchStuds > 0 ? o.searchStuds : 1;
    const minContrast = finite(o.minContrast) ? o.minContrast : 14;
    const minPoints = finite(o.minPoints) ? o.minPoints : 12;
    const c = approxCenter && asPoint(approxCenter);
    if (!base || !withRing || !cam || !c || !finite(c.x, c.y, rangeStuds, width, height) || rangeStuds <= 0) return [];
    if (base.length < width * height * 4 || withRing.length < width * height * 4) return [];
    const g = toGround(cam, c.x, c.y);
    if (!g) return [];
    const W = 8; // samples on each side of the edge
    const step = 0.5; // pixels along the ray
    const diff = (x, y) => {
      const xi = Math.round(x);
      const yi = Math.round(y);
      if (xi < 0 || yi < 0 || xi >= width || yi >= height) return null;
      const i = (yi * width + xi) * 4;
      const d = (withRing[i] - base[i] + withRing[i + 1] - base[i + 1] + withRing[i + 2] - base[i + 2]) / 3;
      return d < -60 ? -60 : d > 60 ? 60 : d;
    };
    const out = [];
    for (let j = 0; j < rays; j++) {
      const a = (2 * Math.PI * j) / rays;
      const ux = Math.cos(a);
      const uy = Math.sin(a);
      // Pixels per stud along this ray, to step in half pixels.
      const p0 = toImage(cam, g.x + rangeStuds * ux, g.y + rangeStuds * uy);
      const p1 = toImage(cam, g.x + (rangeStuds + 0.1) * ux, g.y + (rangeStuds + 0.1) * uy);
      if (!p0 || !p1) continue;
      const pxPerStud = Math.hypot(p1.x - p0.x, p1.y - p0.y) / 0.1;
      if (!(pxPerStud > 0.5)) continue;
      const ds = step / pxPerStud;
      const n = Math.floor((2 * search) / ds);
      const prof = [];
      const pos = [];
      let valid = true;
      for (let i = 0; i <= n && valid; i++) {
        const k = -search + i * ds;
        const p = toImage(cam, g.x + (rangeStuds + k) * ux, g.y + (rangeStuds + k) * uy);
        const d = p && diff(p.x, p.y);
        if (d === null || d === undefined) { valid = false; break; }
        prof.push(d);
        pos.push(p);
      }
      if (!valid || prof.length < 2 * W + 3) continue;
      let best = -Infinity;
      let bi = -1;
      for (let i = W; i < prof.length - W; i++) {
        let a1 = 0;
        let a2 = 0;
        for (let t = 1; t <= W; t++) { a1 += prof[i - t]; a2 += prof[i + t]; }
        const gr = (a1 - a2) / W;
        if (gr > best) { best = gr; bi = i; }
      }
      if (bi < 0 || best < minContrast) continue;
      const sd = (from, to) => {
        let s = 0;
        let s2 = 0;
        const cnt = to - from;
        if (cnt < 2) return 0;
        for (let i = from; i < to; i++) { s += prof[i]; s2 += prof[i] * prof[i]; }
        return Math.sqrt(Math.max(0, s2 / cnt - (s / cnt) * (s / cnt)));
      };
      if (sd(bi + 1, prof.length) > 7 || sd(0, bi - W + 1) > 12) continue;
      out.push([Math.round(pos[bi].x * 10) / 10, Math.round(pos[bi].y * 10) / 10]);
    }
    return out.length >= minPoints ? out : [];
  }

  return {
    DEFAULTS,
    cameraFor,
    toGround,
    toImage,
    localScale,
    distance,
    circlePoints,
    circlePath,
    effectiveRange,
    clearance,
    keepOutPaths,
    nearestFree,
    fitHeight,
    ringEdge,
  };
});
