(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.BuildZones = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // Where a tower cannot be placed. With a tower in hand the game paints the map, placing = (1 - a) * under + a * C:
  //   a ground tower: the FORBIDDEN ground is salmon, C ~ (255, 133, 115), a ~ 0.66 to 0.87 depending on the capture
  //   a cliff tower:  the ALLOWED cliffs are green, C ~ (108, 235, 146), a ~ 0.39, and nothing else is painted
  // What is under the paint is the base or, inside the range circle of that tower, the base behind a veil: white over a valid
  // spot, red over an invalid one. The circle can cover nearly the whole screen. So every pixel of the capture with the tower
  // (placing) is compared with what the one without it (base) would look like in four ways: as it is, behind the veil, and
  // painted over each of these two. The closest one says painted or not, wherever the tower is and whatever its range. Towers,
  // enemies and text drawn over the ground look like none of them and are filled in from the nearest pixels that do.
  //
  // Only the CENTRE of the tower matters to the game: the footprint circle may overlap the zone.
  //
  // A mask is { width, height (client px), scale (client px per cell), w, h (cells), data (Uint8Array, 1 = forbidden),
  // coverage, plane } and, when some ground could not be observed, unknown (Uint8Array, 1 = nobody saw it: neither free nor
  // forbidden). Pure functions, no DOM; both captures are RGBA (or RGB with opts.channels = 3).

  const PLANES = ['ground', 'cliff'];
  // How much better than the paint with no veil at all the paint behind a veil has to fit to count as a veil sample (noise on
  // paint with a high blend must not make one).
  const PAINT_MARGIN = 8;
  const MAX_SIDE = 8192;
  const MAX_TEXT = 8e6;
  const PLAIN = 1;
  const PAINTED = 2;
  const PAINTS = {
    ground: { color: [255, 133, 115], blendMin: 0.5 },
    cliff: { color: [108, 235, 146], blendMin: 0.3 },
  };
  // Behind the white and the red veil: gain * base + offset, per channel. Measured on frames of the game over grass, stone,
  // sand and dark rock (95 % of the pixels within 12 levels).
  const VEILS = [
    { gain: [0.73, 0.78, 0.79], offset: [64, 55, 53] },
    { gain: [0.72, 0.89, 0.89], offset: [67, 8, 4] },
  ];

  function cellsFor(width, height, scale) {
    return { w: Math.ceil(width / scale), h: Math.ceil(height / scale) };
  }

  function makeMask(width, height, scale, data, plane) {
    const { w, h } = cellsFor(width, height, scale);
    let on = 0;
    for (let i = 0; i < data.length; i++) on += data[i] ? 1 : 0;
    return { width, height, scale, w, h, data, coverage: data.length ? on / data.length : 0, plane: PLANES.includes(plane) ? plane : 'ground' };
  }

  function emptyMask(width, height, scale, plane) {
    const { w, h } = cellsFor(width, height, scale);
    return makeMask(width, height, scale, new Uint8Array(w * h), plane);
  }

  // Mask from a function of client pixels (used by tests and by callers that already know the zone).
  function maskFromFunction(width, height, scale, fn, plane) {
    const { w, h } = cellsFor(width, height, scale);
    const data = new Uint8Array(w * h);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) data[y * w + x] = fn(Math.min(width - 1, x * scale + scale / 2), Math.min(height - 1, y * scale + scale / 2)) ? 1 : 0;
    return makeMask(width, height, scale, data, plane);
  }

  function validSize(n) {
    return Number.isInteger(n) && n >= 1 && n <= MAX_SIDE;
  }

  // Connected components (4-neighbourhood) of cells equal to `value`; returns {id, sizes}.
  function components(data, w, h, value) {
    const id = new Int32Array(w * h).fill(-1);
    const sizes = [];
    const stack = new Int32Array(w * h);
    for (let s = 0; s < w * h; s++) {
      if (data[s] !== value || id[s] !== -1) continue;
      const c = sizes.length;
      let top = 0;
      let n = 0;
      stack[top++] = s;
      id[s] = c;
      while (top) {
        const p = stack[--top];
        n++;
        const x = p % w;
        const y = (p - x) / w;
        if (x > 0 && data[p - 1] === value && id[p - 1] === -1) { id[p - 1] = c; stack[top++] = p - 1; }
        if (x < w - 1 && data[p + 1] === value && id[p + 1] === -1) { id[p + 1] = c; stack[top++] = p + 1; }
        if (y > 0 && data[p - w] === value && id[p - w] === -1) { id[p - w] = c; stack[top++] = p - w; }
        if (y < h - 1 && data[p + w] === value && id[p + w] === -1) { id[p + w] = c; stack[top++] = p + w; }
      }
      sizes.push(n);
    }
    return { id, sizes };
  }

  // An outline of the image: some channel changes more than 24 from 2 px before to 2 px after. Not for the 2 px at the sides.
  function isOutline(img, x, y, width, ch) {
    const i = (y * width + x) * ch;
    const right = 2 * ch;
    const down = right * width;
    for (let k = i; k < i + 3; k++) if (Math.abs(img[k + right] - img[k - right]) > 24 || Math.abs(img[k + down] - img[k - down]) > 24) return true;
    return false;
  }

  // Distance from pixel i of placing to the paint over the base behind veil v (as measured; -1 = no veil), blend in [aMin, aMax].
  function paintedOverVeil(base, placing, i, paint, aMin, aMax, v) {
    const u = [0, 0, 0];
    let ee = 0;
    let de = 0;
    for (let k = 0; k < 3; k++) {
      u[k] = v < 0 ? base[i + k] : VEILS[v].gain[k] * base[i + k] + VEILS[v].offset[k];
      ee += (paint[k] - u[k]) ** 2;
      de += (placing[i + k] - u[k]) * (paint[k] - u[k]);
    }
    const a = Math.min(aMax, Math.max(aMin, de / (ee || 1)));
    let r = 0;
    for (let k = 0; k < 3; k++) r += (placing[i + k] - u[k] - a * (paint[k] - u[k])) ** 2;
    return Math.sqrt(r);
  }

  // The veil of this capture: there is one tower in hand, so it is white or red, never both, and equally strong everywhere.
  // Knowing which one matters: green paint over light grass behind a red veil looks like the same grass behind a weak white
  // one. A sample of the pixels that changed along one of the two says which, and how strong (1 = as measured); not on the
  // outlines, where a camera a few pixels off changes everything. A pixel may also be the paint over a veil (paint, aMin, aMax):
  // it votes for that veil, so that paint seen through the red veil is not taken for the white one at half strength.
  // Returns { share (of the samples that can vote: not on an outline, over ground where a veil shows), gain, offset }.
  function findVeil(base, placing, width, height, ch, paint, aMin, aMax) {
    const strengths = VEILS.map(() => []);
    const votes = VEILS.map(() => 0);
    let samples = 0;
    for (let y = 2; y < height - 2; y += 3) for (let x = 2; x < width - 2; x += 3) {
      const i = (y * width + x) * ch;
      if (isOutline(base, x, y, width, ch)) continue;
      let which = -1;
      let strength = 0;
      let least = 12;
      let votable = false;
      for (let v = 0; v < VEILS.length; v++) {
        let ee = 0;
        let de = 0;
        let dd = 0;
        for (let k = 0; k < 3; k++) {
          const e = (VEILS[v].gain[k] - 1) * base[i + k] + VEILS[v].offset[k];
          const d = placing[i + k] - base[i + k];
          ee += e * e;
          de += d * e;
          dd += d * d;
        }
        if (ee >= 144) votable = true;
        if (dd < 64 || ee < 144 || de < 0.4 * ee || de > 1.5 * ee) continue;
        const r = Math.sqrt(Math.max(0, dd - (de * de) / ee));
        if (r < least) { least = r; which = v; strength = de / ee; }
      }
      let painted = false;
      let changed = 0;
      for (let k = 0; k < 3; k++) changed += (placing[i + k] - base[i + k]) ** 2;
      for (let v = 0; v < VEILS.length && changed >= 64; v++) {
        const r = paintedOverVeil(base, placing, i, paint, aMin, aMax, v);
        if (r < least && r + PAINT_MARGIN <= paintedOverVeil(base, placing, i, paint, aMin, aMax, -1)) { least = r; which = v; painted = true; }
      }
      if (votable) samples++;
      if (which < 0) continue;
      votes[which]++;
      if (!painted) strengths[which].push(strength);
    }
    const v = votes[1] > votes[0] ? 1 : 0;
    const sorted = strengths[v].sort((a, b) => a - b);
    const s = sorted.length ? sorted[sorted.length >> 1] : votes[v] ? 1 : 0;
    return { share: samples ? votes[v] / samples : 0, gain: VEILS[v].gain.map((g) => 1 + s * (g - 1)), offset: VEILS[v].offset.map((c) => s * c) };
  }

  // While a tower is in hand the game writes its keys (Place, Rotate, Cancel, Quick Place) after the mouse, over the void too:
  // white letters on boxes that darken what is behind. mouse { x, y } in client pixels, where it was in the capture.
  function keysShown(base, placing, width, height, ch, mouse) {
    if (!mouse || !Number.isFinite(mouse.x) || !Number.isFinite(mouse.y)) return false;
    const s = height / 1009;
    const [x0, x1] = [13, 104].map((v) => Math.round(mouse.x + v * s));
    const [y0, y1] = [26, 150].map((v) => Math.round(mouse.y + v * s));
    if (x0 < 0 || y0 < 0 || x1 > width || y1 > height) return false;
    let changed = 0;
    let letters = 0;
    for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) {
      const i = (y * width + x) * ch;
      if (Math.max(Math.abs(placing[i] - base[i]), Math.abs(placing[i + 1] - base[i + 1]), Math.abs(placing[i + 2] - base[i + 2])) <= 12) continue;
      changed++;
      if (Math.min(placing[i], placing[i + 1], placing[i + 2]) > 225) letters++;
    }
    const area = (x1 - x0) * (y1 - y0);
    // Measured: 0.34 to 0.80 changed and 0.04 letters. The boxes do not show on black, the letters do not count on white.
    return changed >= area * 0.3 || letters >= area * 0.02;
  }

  // detect(base, placing, width, height, opts) -> { ok, reason?, code?, mask, coverage, stats }
  // code 'unpainted': a tower was in hand and the game painted nothing; on some maps it never paints the ground.
  // opts: { scale = 2, plane = 'ground', channels = 4, mouse (see keysShown), color, blendMin (of the paint of the plane), blendMax = 1.05,
  //         residualTolerance = 18, margin = 8, fillCells = 40, paintReach (cliff 3, ground fillCells),
  //         minPlainVotes (cliff 2), minZoneCells = 12, minHoleCells = 24, minObservedPixels = 400,
  //         minCoverage = 0.003, minVeil = 0.005, minOther = 0.01, minCircle = 0.03, minKnown = 0.6, minKnownOutlines = 0.32 }
  function detect(base, placing, width, height, opts) {
    const o = opts || {};
    const scale = Number.isInteger(o.scale) && o.scale >= 1 && o.scale <= 8 ? o.scale : 2;
    const ch = o.channels === 3 ? 3 : 4;
    const plane = PLANES.includes(o.plane) ? o.plane : 'ground';
    const fail = (reason, stats) => ({ ok: false, reason, mask: validSize(width) && validSize(height) ? emptyMask(width, height, scale, plane) : null, coverage: 0, stats: stats || null });
    if (!validSize(width) || !validSize(height)) return fail('Invalid image size');
    const need = width * height * ch;
    if (!base || !placing || base.length < need || placing.length < need) return fail('The captures do not match the stated size');
    const paint = PAINTS[plane];
    const otherPaint = PAINTS[plane === 'ground' ? 'cliff' : 'ground'];
    const C = Array.isArray(o.color) && o.color.length === 3 ? o.color : paint.color;
    const aMin = o.blendMin ?? paint.blendMin;
    const aMax = o.blendMax ?? 1.05;
    const tol = o.residualTolerance ?? 18;
    // How much closer the best answer has to be: where paint would hardly show (ground of its own colour) nobody votes.
    const margin = o.margin ?? 8;
    const fillCells = o.fillCells ?? 40;
    const onGround = plane === 'ground';
    // Paint forbids the ground, so on the ground the cleanup fills more than it saw: that is the safe side. Paint ALLOWS the cliffs,
    // so there it must not: a tie goes to plain ground, paint reaches only a few cells past the pixels that showed it, and a hole
    // stays forbidden where plain ground was seen (at least minPlainVotes pixels in one cell, so that noise does not count) or
    // where nothing was seen at all.
    const paintReach = o.paintReach ?? (onGround ? fillCells : 3);
    const minPlainVotes = onGround ? Infinity : o.minPlainVotes ?? 2;
    const minPaint = o.minZoneCells ?? 12;
    const minHole = o.minHoleCells ?? 24;
    const minObserved = o.minObservedPixels ?? 400;
    const minCoverage = o.minCoverage ?? 0.003;
    const minVeil = o.minVeil ?? 0.005;
    // Without the paint asked for, the other one or a circle of this share of the screen tell that there was a tower. A view a
    // few pixels off, with no tower at all, gives up to 0.003 and 0.018.
    const minOther = o.minOther ?? 0.01;
    const minCircle = o.minCircle ?? 0.03;
    const minKnown = o.minKnown ?? 0.6;
    // Measured: 0.92 with a still camera, 0.34 to 0.47 when it is 4 to 6 px off, 0.21 to 0.31 from 12 px on.
    const minKnownOutlines = o.minKnownOutlines ?? 0.32;

    const { w, h } = cellsFor(width, height, scale);
    const paintCount = new Uint8Array(w * h);
    const plainCount = new Uint8Array(w * h);
    const veil = findVeil(base, placing, width, height, ch, C, aMin, aMax);
    // The base as it is and, when there is a veil, behind it.
    const under = new Float64Array(veil.share >= minVeil ? 6 : 3);

    let p0 = 0;
    let p1 = 0;
    let p2 = 0;
    let blend = 0;
    // Distance from the pixel to the closest colour that `color` gives over what is under it, with a blend in [lo, aMax].
    const paintedError = (color, lo) => {
      let best = Infinity;
      for (let v = 0; v < under.length; v += 3) {
        const e0 = color[0] - under[v];
        const e1 = color[1] - under[v + 1];
        const e2 = color[2] - under[v + 2];
        const d0 = p0 - under[v];
        const d1 = p1 - under[v + 1];
        const d2 = p2 - under[v + 2];
        const a = Math.min(aMax, Math.max(lo, (d0 * e0 + d1 * e1 + d2 * e2) / (e0 * e0 + e1 * e1 + e2 * e2 || 1)));
        const r = (d0 - a * e0) ** 2 + (d1 - a * e1) ** 2 + (d2 - a * e2) ** 2;
        if (r < best) { best = r; blend = a; }
      }
      return Math.sqrt(best);
    };
    let nPaint = 0;
    let nPlain = 0;
    let nOther = 0;
    let nKnown = 0; // not painted, with or without a veil; some of them do not vote
    let nOutline = 0;
    let nKnownOutline = 0;
    let sumA = 0;
    for (let y = 0; y < height; y++) {
      const row = (y / scale | 0) * w;
      for (let x = 0; x < width; x++) {
        const i = (y * width + x) * ch;
        p0 = placing[i];
        p1 = placing[i + 1];
        p2 = placing[i + 2];
        for (let k = 0; k < 3; k++) {
          under[k] = base[i + k];
          if (under.length > 3) under[k + 3] = veil.gain[k] * base[i + k] + veil.offset[k];
        }
        let plain = Infinity;
        for (let v = 0; v < under.length; v += 3) plain = Math.min(plain, (p0 - under[v]) ** 2 + (p1 - under[v + 1]) ** 2 + (p2 - under[v + 2]) ** 2);
        plain = Math.sqrt(plain);
        const painted = paintedError(C, aMin);
        const cell = row + (x / scale | 0);
        if (Math.min(plain, painted) > tol && paintedError(otherPaint.color, otherPaint.blendMin) <= tol) {
          nOther++;
          continue;
        }
        if (painted <= tol && painted + margin <= plain) {
          paintCount[cell]++;
          nPaint++;
          sumA += blend;
          continue;
        }
        const known = plain <= tol;
        if (known) {
          nKnown++;
          if (plain + margin <= painted) {
            plainCount[cell]++;
            nPlain++;
          }
        }
        if (x > 1 && y > 1 && x < width - 2 && y < height - 2 && isOutline(base, x, y, width, ch)) {
          nOutline++;
          if (known) nKnownOutline++;
        }
      }
    }
    const total = width * height;
    const stats = {
      zoneFraction: (onGround ? nPaint : nPlain) / total,
      freeFraction: (onGround ? nPlain : nPaint) / total,
      unknownFraction: 1 - (nPaint + nPlain) / total,
      meanBlend: nPaint ? sumA / nPaint : 0,
      veilFraction: veil.share,
      otherPaintFraction: nOther / total,
    };
    // Plain ground looks the same some pixels away, and paint hides what is under it: a camera that moved shows on the
    // outlines that are not painted.
    const outlinesMoved = nOutline >= total * 0.01 && nKnownOutline / nOutline < minKnownOutlines;
    if ((nKnown + nPaint + nOther) / total < minKnown || outlinesMoved) return fail('The camera moved between both captures', stats);
    if (nOther > nPaint && stats.otherPaintFraction >= minOther) {
      return fail(onGround ? 'A cliff tower was in hand (the cliffs are green). Hold a ground tower and capture again' : 'A ground tower was in hand (the path is red). Hold a cliff tower and capture again', stats);
    }
    if (nPaint / total < minCoverage) {
      // The circle shows that there was a tower: the message must not deny it.
      if (stats.veilFraction < minCircle && !keysShown(base, placing, width, height, ch, o.mouse)) return fail('No tower was being placed', stats);
      return { ...fail(onGround ? 'A tower was in hand, but the game painted no ground red. Some maps never show it; if this one does, hold a ground tower and capture again' : 'A tower was in hand, but no cliff is painted green: no cliff shows in this view', stats), code: 'unpainted' };
    }

    // Cell labels by vote, then the unknown ones take the label of the nearest known cell (bounded breadth-first fill).
    const label = new Uint8Array(w * h);
    const dist = new Int32Array(w * h).fill(-1);
    const queue = new Int32Array(w * h);
    let qh = 0;
    let qt = 0;
    for (let c = 0; c < w * h; c++) {
      const z = paintCount[c];
      const f = plainCount[c];
      if (z + f === 0) continue;
      label[c] = z > f || (z === f && onGround) ? PAINTED : PLAIN;
      dist[c] = 0;
      queue[qt++] = c;
    }
    while (qh < qt) {
      const p = queue[qh++];
      const dp = dist[p];
      if (dp >= (label[p] === PAINTED ? paintReach : fillCells)) continue;
      const x = p % w;
      const y = (p - x) / w;
      const visit = (n) => {
        if (dist[n] === -1) { dist[n] = dp + 1; label[n] = label[p]; queue[qt++] = n; }
      };
      if (x > 0) visit(p - 1);
      if (x < w - 1) visit(p + 1);
      if (y > 0) visit(p - w);
      if (y < h - 1) visit(p + w);
    }
    const data = new Uint8Array(w * h); // 1 = painted until the cleanup is done
    let unknownCells = 0;
    const unknown = new Uint8Array(w * h);
    for (let c = 0; c < w * h; c++) {
      data[c] = label[c] === PAINTED ? 1 : 0;
      // Further than fillCells from any evidence: nothing was observed there, so it must not read as "free".
      if (dist[c] === -1) { unknown[c] = 1; unknownCells++; }
    }

    // Cleanup: drop small specks of paint, fill small holes inside it (on cliffs not those with plain or unseen ground).
    const zc = components(data, w, h, 1);
    // Real paint has hundreds of pixels that obey the blend model; UI icons and sprites only graze it.
    const observed = new Float64Array(zc.sizes.length);
    for (let c = 0; c < w * h; c++) if (data[c]) observed[zc.id[c]] += paintCount[c];
    let paintedCells = 0;
    for (let c = 0; c < w * h; c++) {
      if (data[c] && (zc.sizes[zc.id[c]] < minPaint || observed[zc.id[c]] < minObserved)) {
        data[c] = 0;
        // On the ground paint forbids: what is too big to be noise and too small to be trusted must not read as "free".
        if (onGround && zc.sizes[zc.id[c]] >= minPaint) { unknown[c] = 1; unknownCells++; }
      }
      paintedCells += data[c];
    }
    if (!paintedCells) return fail(`The ${onGround ? 'forbidden' : 'green'} area was too small to trust (nothing left after cleanup)`, stats);
    const fc = components(data, w, h, 0);
    const touchesEdge = new Uint8Array(fc.sizes.length);
    for (let x = 0; x < w; x++) { touchesEdge[fc.id[x]] = 1; touchesEdge[fc.id[(h - 1) * w + x]] = 1; }
    for (let y = 0; y < h; y++) { touchesEdge[fc.id[y * w]] = 1; touchesEdge[fc.id[y * w + w - 1]] = 1; }
    const noFill = new Uint8Array(fc.sizes.length);
    for (let c = 0; c < w * h; c++) if (plainCount[c] >= minPlainVotes || (!onGround && unknown[c])) noFill[fc.id[c]] = 1;
    for (let c = 0; c < w * h; c++) {
      if (!data[c]) { const k = fc.id[c]; if (!touchesEdge[k] && !noFill[k] && fc.sizes[k] < minHole) data[c] = 1; }
    }
    // A small unobserved hole that was filled is painted: a cell has one state only.
    for (let c = 0; c < w * h; c++) if (data[c] && unknown[c]) { unknown[c] = 0; unknownCells--; }
    // Paint forbids the ground and allows the cliffs.
    if (!onGround) for (let c = 0; c < w * h; c++) data[c] = data[c] || unknown[c] ? 0 : 1;
    const mask = makeMask(width, height, scale, data, plane);
    if (unknownCells) mask.unknown = unknown;
    return { ok: true, mask, coverage: mask.coverage, stats };
  }

  // 'zone' | 'free' | 'unknown' (no evidence within the fill distance) | 'outside' (outside the
  // client, or bad input). isBlocked keeps its boolean answer for callers that only need it.
  function zoneState(mask, x, y) {
    if (!mask || !Number.isFinite(x) || !Number.isFinite(y) || x < 0 || y < 0 || x >= mask.width || y >= mask.height) return 'outside';
    const cell = Math.floor(y / mask.scale) * mask.w + Math.floor(x / mask.scale);
    if (mask.data[cell] === 1) return 'zone';
    return mask.unknown && mask.unknown[cell] === 1 ? 'unknown' : 'free';
  }

  // True when the pixel is inside the forbidden zone (outside the client, and unknown ground, answer false: use zoneState
  // to tell them apart from free).
  function isBlocked(mask, x, y) {
    if (!mask || !Number.isFinite(x) || !Number.isFinite(y) || x < 0 || y < 0 || x >= mask.width || y >= mask.height) return false;
    return mask.data[Math.floor(y / mask.scale) * mask.w + Math.floor(x / mask.scale)] === 1;
  }

  // Squared Euclidean distance transform (Felzenszwalb): distance of every cell to the nearest cell where src[i] === 1.
  function edt(src, w, h) {
    const INF = 1e12;
    const n = Math.max(w, h);
    const f = new Float64Array(n);
    const d = new Float64Array(n);
    const v = new Int32Array(n);
    const z = new Float64Array(n + 1);
    const out = new Float64Array(w * h);
    for (let i = 0; i < w * h; i++) out[i] = src[i] ? 0 : INF;
    const pass = (len, get, set) => {
      for (let i = 0; i < len; i++) f[i] = get(i);
      let k = 0;
      v[0] = 0;
      z[0] = -INF;
      z[1] = INF;
      for (let q = 1; q < len; q++) {
        let s;
        for (;;) {
          const p = v[k];
          s = (f[q] + q * q - (f[p] + p * p)) / (2 * q - 2 * p);
          if (s <= z[k] && k > 0) k--;
          else break;
        }
        if (s <= z[k]) { v[k] = q; z[k + 1] = INF; continue; }
        k++;
        v[k] = q;
        z[k] = s;
        z[k + 1] = INF;
      }
      k = 0;
      for (let q = 0; q < len; q++) {
        while (z[k + 1] < q) k++;
        const p = v[k];
        d[q] = (q - p) * (q - p) + f[p];
      }
      for (let i = 0; i < len; i++) set(i, d[i]);
    };
    for (let x = 0; x < w; x++) pass(h, (y) => out[y * w + x], (y, val) => { out[y * w + x] = val; });
    for (let y = 0; y < h; y++) pass(w, (x) => out[y * w + x], (x, val) => { out[y * w + x] = val; });
    return out;
  }

  const signedCache = new WeakMap();
  function signedField(mask) {
    let f = signedCache.get(mask);
    if (f) return f;
    const n = mask.w * mask.h;
    const inv = new Uint8Array(n);
    for (let i = 0; i < n; i++) inv[i] = mask.data[i] ? 0 : 1;
    const toFree = edt(inv, mask.w, mask.h); // for zone cells: distance to the nearest free cell
    const toZone = edt(mask.data, mask.w, mask.h);
    f = new Float32Array(n);
    for (let i = 0; i < n; i++) {
      if (mask.data[i]) f[i] = toFree[i] > 1e11 ? Infinity : (Math.sqrt(toFree[i]) - 0.5) * mask.scale;
      else f[i] = toZone[i] > 1e11 ? -Infinity : -(Math.sqrt(toZone[i]) - 0.5) * mask.scale;
    }
    signedCache.set(mask, f);
    return f;
  }

  // Signed distance in client pixels from (x, y) to the edge of the zone: positive inside it, negative outside.
  // +-Infinity when the mask has no edge at all; NaN for bad input and for ground nobody observed (unknown). A point
  // outside the client is never inside: it is negative, at least as far from the zone as it is from the client.
  function distanceToEdge(mask, x, y) {
    if (!mask || !Number.isFinite(x) || !Number.isFinite(y)) return NaN;
    const cx = Math.min(mask.w - 1, Math.max(0, Math.floor(x / mask.scale)));
    const cy = Math.min(mask.h - 1, Math.max(0, Math.floor(y / mask.scale)));
    const cell = cy * mask.w + cx;
    if (mask.unknown && mask.unknown[cell] === 1) return NaN;
    const d = signedField(mask)[cell];
    const out = (v, size) => (v < 0 ? -v : v >= size ? v - size + 1 : 0);
    const over = Math.hypot(out(x, mask.width), out(y, mask.height));
    return over > 0 ? Math.min(d, 0) - over : d;
  }

  // ---- Text form -----------------------------------------------------------------------------------------------------
  // BZ1;<width>x<height>;s<scale>;<plane>;<runs, comma separated>    every cell is free or forbidden
  //   a run is a length in base 36; they alternate free, zone, free, ... over the cells in row order (the first may be 0).
  // BZ2;<the same header>;<runs, comma separated>                    some ground was not observed
  //   a run is its state (0 free, 1 zone, 2 unknown) followed by its length in base 36.
  // A mask without unknown ground is still written as BZ1. lib\BuildZones.ahk checks both.

  function encode(mask, plane) {
    if (!mask || !mask.data || !validSize(mask.width) || !validSize(mask.height)) throw new TypeError('Invalid mask');
    const p = PLANES.includes(plane) ? plane : PLANES.includes(mask.plane) ? mask.plane : 'ground';
    const stateOf = (i) => (mask.data[i] ? 1 : mask.unknown && mask.unknown[i] ? 2 : 0);
    const runs = [];
    let three = false;
    for (let i = 0; i < mask.data.length; i++) {
      const s = stateOf(i);
      if (s === 2) three = true;
      const last = runs[runs.length - 1];
      if (last && last[0] === s) last[1]++;
      else runs.push([s, 1]);
    }
    const lengths = runs.map(([, n]) => n.toString(36));
    if (!three && runs.length && runs[0][0] === 1) lengths.unshift('0');
    const body = three ? runs.map(([s], i) => s + lengths[i]).join(',') : lengths.join(',');
    return `${three ? 'BZ2' : 'BZ1'};${mask.width}x${mask.height};s${mask.scale};${p};${body}`;
  }
  // Never throws: { ok: true, mask, plane } or { ok: false, reason }.
  function decode(text) {
    try {
      if (typeof text !== 'string' || text.length > MAX_TEXT) return { ok: false, reason: 'Not a zone text' };
      const parts = text.trim().split(';');
      if (parts.length !== 5) return { ok: false, reason: 'Not a zone text' };
      const three = parts[0] === 'BZ2';
      if (!three && parts[0] !== 'BZ1') return { ok: false, reason: `Unsupported version: ${parts[0].slice(0, 12)}` };
      const size = /^(\d{1,5})x(\d{1,5})$/.exec(parts[1]);
      const sc = /^s(\d)$/.exec(parts[2]);
      if (!size || !sc) return { ok: false, reason: 'Bad size' };
      const width = Number(size[1]);
      const height = Number(size[2]);
      const scale = Number(sc[1]);
      if (!validSize(width) || !validSize(height) || scale < 1 || scale > 8) return { ok: false, reason: 'Bad size' };
      if (!PLANES.includes(parts[3])) return { ok: false, reason: 'Bad plane' };
      const { w, h } = cellsFor(width, height, scale);
      const total = w * h;
      const runs = parts[4].split(',');
      if (runs.length > total + 1) return { ok: false, reason: 'Too many runs' };
      const data = new Uint8Array(total);
      const unknown = new Uint8Array(three ? total : 0);
      let unknownCells = 0;
      let pos = 0;
      let value = 0;
      for (const r of runs) {
        if (!(three ? /^[012][0-9a-z]{1,8}$/ : /^[0-9a-z]{1,8}$/).test(r)) return { ok: false, reason: 'Bad run' };
        if (three) value = Number(r[0]);
        const n = parseInt(three ? r.slice(1) : r, 36);
        if (pos + n > total) return { ok: false, reason: 'Runs exceed the mask size' };
        if (value === 1) data.fill(1, pos, pos + n);
        if (value === 2) { unknown.fill(1, pos, pos + n); unknownCells += n; }
        pos += n;
        if (!three) value ^= 1;
      }
      if (pos !== total) return { ok: false, reason: 'Runs do not cover the mask' };
      const mask = makeMask(width, height, scale, data, parts[3]);
      if (unknownCells) mask.unknown = unknown;
      return { ok: true, mask, plane: parts[3] };
    } catch (e) {
      return { ok: false, reason: 'Corrupt zone text' };
    }
  }

  // ---- Outline ---------------------------------------------------------------------------------------------------------

  function simplifyOpen(pts, eps) {
    if (pts.length < 3) return pts.slice();
    const keep = new Uint8Array(pts.length);
    keep[0] = 1;
    keep[pts.length - 1] = 1;
    const stack = [[0, pts.length - 1]];
    while (stack.length) {
      const [a, b] = stack.pop();
      const ax = pts[a][0];
      const ay = pts[a][1];
      const dx = pts[b][0] - ax;
      const dy = pts[b][1] - ay;
      const len = Math.hypot(dx, dy);
      let best = -1;
      let bi = -1;
      for (let i = a + 1; i < b; i++) {
        const dd = len ? Math.abs((pts[i][0] - ax) * dy - (pts[i][1] - ay) * dx) / len : Math.hypot(pts[i][0] - ax, pts[i][1] - ay);
        if (dd > best) { best = dd; bi = i; }
      }
      if (best > eps) { keep[bi] = 1; stack.push([a, bi], [bi, b]); }
    }
    return pts.filter((_, i) => keep[i]);
  }

  function simplifyLoop(pts, eps) {
    if (pts.length < 4) return pts;
    let far = 0;
    let fd = -1;
    for (let i = 1; i < pts.length; i++) {
      const dd = Math.hypot(pts[i][0] - pts[0][0], pts[i][1] - pts[0][1]);
      if (dd > fd) { fd = dd; far = i; }
    }
    const a = simplifyOpen(pts.slice(0, far + 1), eps);
    const b = simplifyOpen(pts.slice(far).concat([pts[0]]), eps);
    return a.concat(b.slice(1, -1));
  }

  // Outline of the zone as SVG path data (client pixels), one closed contour per boundary, simplified to `tolerance` px.
  // The contours follow cell edges, so they sit on the real border within half a cell. Use fill-rule="evenodd".
  function outlinePath(mask, opts) {
    if (!mask || !mask.data) return '';
    const tol = opts && Number.isFinite(opts.tolerance) ? opts.tolerance : 1.5;
    const { w, h, data, scale } = mask;
    const vw = w + 1;
    const out1 = new Int32Array(vw * (h + 1)).fill(-1);
    const out2 = new Int32Array(vw * (h + 1)).fill(-1);
    const add = (from, to) => { if (out1[from] === -1) out1[from] = to; else out2[from] = to; };
    const at = (x, y) => (x < 0 || y < 0 || x >= w || y >= h ? 0 : data[y * w + x]);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      if (!data[y * w + x]) continue;
      if (!at(x, y - 1)) add(y * vw + x, y * vw + x + 1);
      if (!at(x + 1, y)) add(y * vw + x + 1, (y + 1) * vw + x + 1);
      if (!at(x, y + 1)) add((y + 1) * vw + x + 1, (y + 1) * vw + x);
      if (!at(x - 1, y)) add((y + 1) * vw + x, y * vw + x);
    }
    const toPx = (v) => [Math.min(mask.width, (v % vw) * scale), Math.min(mask.height, Math.floor(v / vw) * scale)];
    const parts = [];
    for (let s = 0; s < out1.length; s++) {
      while (out1[s] !== -1 || out2[s] !== -1) {
        const loop = [];
        let cur = s;
        for (let guard = 0; guard <= out1.length * 2; guard++) {
          loop.push(toPx(cur));
          let next;
          if (out2[cur] !== -1) { next = out2[cur]; out2[cur] = -1; } else { next = out1[cur]; out1[cur] = -1; }
          if (next === -1 || next === undefined) break;
          cur = next;
          if (cur === s) break;
        }
        // Drop collinear vertices, then simplify.
        const cleaned = loop.filter((p, i) => {
          const a = loop[(i + loop.length - 1) % loop.length];
          const b = loop[(i + 1) % loop.length];
          return (p[0] - a[0]) * (b[1] - p[1]) - (p[1] - a[1]) * (b[0] - p[0]) !== 0;
        });
        const simple = simplifyLoop(cleaned.length >= 3 ? cleaned : loop, tol);
        if (simple.length >= 3) parts.push(`M${simple.map((p) => `${+p[0].toFixed(1)} ${+p[1].toFixed(1)}`).join('L')}Z`);
      }
    }
    return parts.join('');
  }

  return { detect, isBlocked, zoneState, distanceToEdge, encode, decode, outlinePath, maskFromFunction, emptyMask, PLANES };
});
