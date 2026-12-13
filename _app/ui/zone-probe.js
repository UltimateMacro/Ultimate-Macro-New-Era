(function (root, factory) {
  const api = factory(root);
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.ZoneProbe = api;
})(typeof window !== 'undefined' ? window : globalThis, function (root) {
  'use strict';

  // Where a tower cannot go, found by asking the game point by point. With a ground tower in hand the game outlines it white
  // when it can be placed and red when it cannot, so lib\SandboxProbe.ahk moves the mouse over the screen without a click and
  // reads which one it is. This module chooses the points and builds the mask from the answers. Pure functions, no DOM.
  //
  // A state per point: v = a tower can be placed, x = it cannot (red), n = no tower showed up (no map there: it cannot either),
  // ? = it could not be told.
  //
  // The points are the nodes of one grid every `fine` px. The screen is cut into cells of `coarse` px, each with the nodes of its
  // corners; a cell whose known nodes (corners, sides or inside) do not all agree on "can" against "cannot" is cut into four,
  // down to `fine`. A finer neighbour that finds something on the side it shares with a cell cuts that cell too. A cell that is
  // still mixed at `fine` is forbidden. A '?' never cuts a cell, but a cell with one inside, and no point that forbids it, is not
  // free either: nobody saw that ground (mask.unknown).
  //
  // What this finds, and what it does not. The diagonal of a coarse cell is 40 * 1.41 = 56.6 px, so a strip at least 57 px wide
  // (the paths are 75) always has a node inside any cell it crosses, and no cell that it touches comes out free, whatever its angle
  // and its place among the nodes. An obstacle that touches no node is not found: a rock of radius 28 between four nodes comes out
  // free. We look for the path, and the game does not paint the rocks either. The error of an edge, at most `fine` px and on the
  // safe side, is only for what touches some node.
  //
  // Some grounds are white or red by themselves (snow, a red floor) and a count of colours there would invent an answer. With the
  // capture of the map without any tower (opts.base, required) the points whose square of 51 px already has that much white or red
  // are never asked: they are doubtful from the start, like the '?' that the reading gives for the same reason
  // (lib\SandboxProbe.ahk). The same for the points over the interface of the match (opts.skip, see defaultSkip).
  //
  // Order: the points of a round come in the order of a bit reversal of the grid, so that any first part of them is spread over
  // the whole screen; two in a row are more than 64 px apart whenever the set allows. After about 150 points without a single v or
  // x the probe stops: there is no tower in hand. A point answered n or ? whose known neighbours all answered something else is
  // asked once more when its level is done: next() hands it as [x, y, 1], and the reader waits for it the full time.

  const BZ = (root && root.BuildZones) || (typeof require === 'function' ? require('./build-zones.js') : null);

  const CODES = { v: 1, x: 2, n: 3, '?': 4 };
  const CHARS = ['', 'v', 'x', 'n', '?'];
  const MARGIN = 2;
  const APART = 64;
  const MIN_VALID = 0.02;
  const MAX_UNREAD = 0.1;
  const SCALE = 2;
  const EARLY = 150;
  // The square that is read around a point, the colours that count (the same as in lib\SandboxProbe.ahk) and how many pixels of
  // them a ground may have by itself before a point there is doubtful. An outline has 170 to 264.
  const HALF = 25;
  const BUSY = 80;
  const isWhite = (r, g, b) => r > 235 && g > 235 && b > 235;
  const isRed = (r, g, b) => r > 200 && g < 70 && b < 70;

  function validSize(n) {
    return Number.isInteger(n) && n >= 1 && n <= 8192;
  }

  // Where a node of the grid is in the client: 2 px from the border at most, so that the tower is not cut off by it.
  function clampPixel(v, size) {
    const lo = MARGIN;
    const hi = size - 1 - MARGIN;
    return hi < lo ? Math.floor((size - 1) / 2) : Math.min(hi, Math.max(lo, v));
  }

  // The interface of the game over the map, measured in a client of 1920 x 1009: Return to Lobby and its icons, the bar of towers
  // and the money, life, wave and time, the list of players and Settings, the buttons at the top left, the version.
  const INTERFACE = [[0, 910, 345, 1009], [605, 920, 1270, 1009], [640, 25, 1335, 100], [1545, 0, 1920, 150], [0, 0, 225, 65], [1630, 965, 1920, 1009]];
  function defaultSkip(width, height) {
    return INTERFACE.map(([l, t, r, b]) => ({ l: (l * width) / 1920, t: (t * height) / 1009, r: (r * width) / 1920, b: (b * height) / 1009 }));
  }

  // Bit reversal of the grid position: the first points are spread over the screen, whatever their number.
  function spreadKey(i, j) {
    let key = 0;
    for (let b = 0; b < 14; b++) key = key * 4 + ((i >> b) & 1) * 2 + ((j >> b) & 1);
    return key;
  }

  // Cells of the quadtree are { i, j, s, i1, j1 }: origin and side in grid units, and the far corner, cut at the grid.
  function create(width, height, opts) {
    const o = opts || {};
    const fine = o.fine === undefined ? 10 : o.fine;
    const coarse = o.coarse === undefined ? 40 : o.coarse;
    if (!validSize(width) || !validSize(height)) throw new RangeError('Invalid client size');
    if (!Number.isInteger(fine) || fine < 4) throw new RangeError('fine must be an integer of at least 4');
    const ratio = coarse / fine;
    if (!Number.isInteger(ratio) || ratio < 1 || (ratio & (ratio - 1)) !== 0) throw new RangeError('coarse must be fine times a power of two');
    if (!o.base) throw new RangeError('base (the capture of the map without a tower) is required');

    const ux = Math.ceil(width / fine);
    const uy = Math.ceil(height / fine);
    const nw = ux + 1;
    const nh = uy + 1;
    // Where the lines of the grid are in pixels, and the first line that is at the same pixel (the last ones can be, after the margin).
    const X = [];
    const Y = [];
    const cx = [];
    const cy = [];
    for (let i = 0; i < nw; i++) { X.push(clampPixel(i * fine, width)); cx.push(i > 0 && X[i] === X[i - 1] ? cx[i - 1] : i); }
    for (let j = 0; j < nh; j++) { Y.push(clampPixel(j * fine, height)); cy.push(j > 0 && Y[j] === Y[j - 1] ? cy[j - 1] : j); }
    const nid = (i, j) => cy[j] * nw + cx[i];
    const state = new Uint8Array(nw * nh);
    const preset = new Uint8Array(nw * nh); // doubtful from the start, never asked
    const level = new Uint8Array(nw * nh); // the side of the cell that asked for the node first
    const retried = new Uint8Array(nw * nh);
    const byPixel = new Map();
    for (let j = 0; j < nh; j++) for (let i = 0; i < nw; i++) if (cx[i] === i && cy[j] === j) byPixel.set(Y[j] * width + X[i], j * nw + i);
    const pointOf = (id) => [X[id % nw], Y[(id - (id % nw)) / nw]];

    presetFromBase(o.base);
    presetFromSkip(o.skip || []);

    // Summed-area tables of the white and the red pixels of the base: the count in any square costs four reads.
    function presetFromBase(base) {
      const ch = base.channels === 3 ? 3 : 4;
      if (!base.data || base.width !== width || base.height !== height || base.data.length < width * height * ch) throw new RangeError('base must match the client size');
      const sw = width + 1;
      const white = new Int32Array(sw * (height + 1));
      const red = new Int32Array(sw * (height + 1));
      for (let y = 0; y < height; y++) {
        let rw = 0;
        let rr = 0;
        for (let x = 0; x < width; x++) {
          const i = (y * width + x) * ch;
          const r = base.data[i];
          const g = base.data[i + 1];
          const b = base.data[i + 2];
          if (isWhite(r, g, b)) rw++;
          else if (isRed(r, g, b)) rr++;
          white[(y + 1) * sw + x + 1] = white[y * sw + x + 1] + rw;
          red[(y + 1) * sw + x + 1] = red[y * sw + x + 1] + rr;
        }
      }
      const sum = (t, x0, y0, x1, y1) => t[y1 * sw + x1] - t[y0 * sw + x1] - t[y1 * sw + x0] + t[y0 * sw + x0];
      for (const id of byPixel.values()) {
        const [x, y] = pointOf(id);
        const x0 = Math.max(0, x - HALF);
        const y0 = Math.max(0, y - HALF);
        const x1 = Math.min(width, x + HALF + 1);
        const y1 = Math.min(height, y + HALF + 1);
        const limit = BUSY * Math.min(1, ((x1 - x0) * (y1 - y0)) / ((2 * HALF + 1) ** 2));
        if (sum(white, x0, y0, x1, y1) >= limit || sum(red, x0, y0, x1, y1) >= limit) { state[id] = 4; preset[id] = 1; }
      }
    }

    // A point whose square of 51 px touches a rectangle { l, t, r, b } of the client is not asked.
    function presetFromSkip(rects) {
      for (const id of byPixel.values()) {
        const [x, y] = pointOf(id);
        if (rects.some((q) => x >= q.l - HALF && x <= q.r + HALF && y >= q.t - HALF && y <= q.b + HALF)) { state[id] = 4; preset[id] = 1; }
      }
    }

    let leaves = [];
    const cell = (i, j, s) => ({ i, j, s, i1: Math.min(ux, i + s), j1: Math.min(uy, j + s) });
    for (let j = 0; j < uy; j += ratio) for (let i = 0; i < ux; i += ratio) leaves.push(cell(i, j, ratio));

    let answered = 0;
    let readAnswers = 0;
    let towerSeen = false;
    let retries = 0;
    let splits = 0;
    let dirty = true;
    let sealed = false; // a point was corrected after the reading: the cells stay as they were
    let pending = [];
    let again = [];
    let againSet = new Set();
    let shown = 0;

    // What the nodes of a cell say, over the closed box: 1 = can, 2 = cannot, 4 = doubtful; added (3 = can and cannot).
    function verdict(c) {
      let seen = 0;
      for (let j = c.j; j <= c.j1; j++) for (let i = c.i; i <= c.i1; i++) {
        const v = state[nid(i, j)];
        if (v === 1) seen |= 1;
        else if (v === 2 || v === 3) seen |= 2;
        else if (v === 4) seen |= 4;
      }
      return seen;
    }

    function refine() {
      for (let loop = true; loop;) {
        loop = false;
        const next = [];
        for (const c of leaves) {
          if (c.s > 1 && (verdict(c) & 3) === 3) {
            const h = c.s / 2;
            for (const [di, dj] of [[0, 0], [h, 0], [0, h], [h, h]]) if (c.i + di < ux && c.j + dj < uy) next.push(cell(c.i + di, c.j + dj, h));
            splits++;
            loop = true;
          } else next.push(c);
        }
        leaves = next;
      }
    }

    // A node that says n or ? when every neighbour of its level that is known says something else.
    function isolated(id) {
      const s = level[id];
      const i = id % nw;
      const j = (id - i) / nw;
      let known = 0;
      for (const [di, dj] of [[-1, -1], [0, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [0, 1], [1, 1]]) {
        const ni = i + di * s;
        const nj = j + dj * s;
        if (ni < 0 || nj < 0 || ni > ux || nj > uy) continue;
        const v = state[nid(ni, nj)];
        if (!v || preset[nid(ni, nj)]) continue;
        if (v === state[id]) return false;
        known++;
      }
      return known > 0;
    }

    // Brings the cells, the list of the nodes that nobody has answered and the ones to ask again up to date.
    function sync() {
      if (!dirty) return;
      // No new points are asked once the reading is over: a cell with a corrected corner stays whole and comes out forbidden.
      if (!sealed) refine();
      const wanted = new Set();
      for (const c of leaves) for (const [i, j] of [[c.i, c.j], [c.i1, c.j], [c.i, c.j1], [c.i1, c.j1]]) {
        const id = nid(i, j);
        if (!state[id]) {
          wanted.add(id);
          if (!level[id] || c.s < level[id]) level[id] = c.s;
        }
      }
      pending = [...wanted];
      let deepest = 0;
      for (const id of pending) deepest = Math.max(deepest, level[id]);
      // the ones of a level that is over: nothing of that level or of a bigger one is waiting
      again = [];
      for (const id of byPixel.values()) {
        if (preset[id] || retried[id] || (state[id] !== 3 && state[id] !== 4) || !level[id] || level[id] <= deepest) continue;
        if (isolated(id)) again.push(id);
      }
      againSet = new Set(again);
      dirty = false;
    }

    // Nodes in the order of the bit reversal, taken so that two in a row are more than APART px from each other whenever any is left
    // that is. Answers the ids.
    function spread(ids, limit) {
      const keyed = ids.map((id) => [spreadKey(id % nw, (id - (id % nw)) / nw), id]).sort((a, b) => a[0] - b[0]).map((k) => k[1]);
      const n = keyed.length;
      const take = Math.min(n, limit);
      const used = new Uint8Array(n);
      const out = [];
      let at = 0;
      let last = null;
      while (out.length < take) {
        let pick = -1;
        let first = -1;
        for (let k = 0; k < n; k++) {
          const idx = (at + k) % n;
          if (used[idx]) continue;
          if (first < 0) first = idx;
          const p = pointOf(keyed[idx]);
          if (!last || (p[0] - last[0]) ** 2 + (p[1] - last[1]) ** 2 > APART * APART) { pick = idx; break; }
        }
        if (pick < 0) pick = first;
        used[pick] = 1;
        last = pointOf(keyed[pick]);
        out.push(keyed[pick]);
        at = (pick + 1) % n;
      }
      return out;
    }

    function aborted() {
      return readAnswers >= EARLY && !towerSeen;
    }

    function next(limit) {
      if (aborted()) return [];
      sync();
      const n = Number.isFinite(limit) ? Math.max(0, Math.floor(limit)) : pending.length + again.length;
      if (!n) return [];
      return spread(pending.concat(again), n).map((id) => (againSet.has(id) ? pointOf(id).concat(1) : pointOf(id)));
    }

    function toStates(states, length) {
      const list = typeof states === 'string' ? Array.from(states) : Array.from(states || []);
      if (list.length !== length) throw new RangeError('points and states must have the same length');
      return list.map((s) => CODES[s] || CODES['?']);
    }

    function answer(points, states) {
      sync();
      const codes = toStates(states, points.length);
      for (let k = 0; k < points.length; k++) {
        const id = byPixel.get(Math.round(points[k][1]) * width + Math.round(points[k][0]));
        if (id === undefined || preset[id]) continue;
        if (!state[id]) {
          answered++;
          readAnswers++;
        } else if (againSet.has(id) && !retried[id]) {
          // the second look replaces the first one
          retried[id] = 1;
          retries++;
        } else continue; // answered already: it says nothing new
        state[id] = codes[k];
        if (codes[k] === 1 || codes[k] === 2) towerSeen = true;
        dirty = true;
      }
    }

    // A rough count of the points that are still to come: a cell not yet read splits about as often as the ones read so far did,
    // and every split asks for about four nodes and the cells under it.
    function progress() {
      sync();
      if (!pending.length && !again.length) return 1;
      let settledCells = 0;
      const sizes = new Map();
      for (const c of leaves) {
        if (c.s === 1) continue;
        const corners = [[c.i, c.j], [c.i1, c.j], [c.i, c.j1], [c.i1, c.j1]];
        if (corners.some(([i, j]) => !state[nid(i, j)])) sizes.set(c.s, (sizes.get(c.s) || 0) + 1);
        else settledCells++;
      }
      const rate = Math.min(0.5, Math.max(0.05, (splits + 1) / (splits + settledCells + 8)));
      const cost = (s) => (s <= 1 ? 0 : rate * (4 + 4 * cost(s / 2)));
      let future = 0;
      for (const [s, count] of sizes) future += count * cost(s);
      const estimate = answered + pending.length + again.length + future;
      shown = Math.max(shown, Math.min(0.99, answered / estimate));
      return shown;
    }

    // The mask, from what the cells say. A failure has no mask: an empty one would read as all free.
    function result() {
      sync();
      const read = [0, 0, 0, 0];
      let skipped = 0;
      for (let id = 0; id < state.length; id++) {
        if (preset[id]) skipped++;
        else if (state[id]) read[state[id] - 1]++;
      }
      const total = read[0] + read[1] + read[2] + read[3];
      const stats = { points: total, valid: read[0], invalid: read[1], none: read[2], unread: read[3], skipped, doubtful: skipped + read[3], retried: retries, unknownArea: 0, cells: leaves.length, splits };
      const fail = (reason) => ({ ok: false, reason, mask: null, stats });
      if (aborted()) return fail(`No tower in hand: none of the first ${readAnswers} points showed an outline`);
      if (pending.length || again.length) return fail('The probe has not finished: points are still to be read');
      if (!total || read[0] < total * MIN_VALID) return fail('Fewer than 2% of the probed points accept a tower: the reading did not work');
      if (read[3] > total * MAX_UNREAD) return fail('More than 10% of the probed points could not be read');

      const owner = new Int32Array(ux * uy);
      const kind = new Uint8Array(leaves.length); // 0 free, 1 forbidden, 2 nobody saw it, or doubtful
      leaves.forEach((c, k) => {
        const v = verdict(c);
        kind[k] = v & 2 ? 1 : v & 4 || v === 0 ? 2 : 0;
        for (let j = c.j; j < c.j1; j++) for (let i = c.i; i < c.i1; i++) owner[j * ux + i] = k;
      });
      const at = (x, y) => kind[owner[Math.min(uy - 1, Math.floor(y / fine)) * ux + Math.min(ux - 1, Math.floor(x / fine))]];
      const mask = BZ.maskFromFunction(width, height, SCALE, (x, y) => at(x, y) === 1, 'ground');
      const unknown = new Uint8Array(mask.w * mask.h);
      let unseen = 0;
      for (let cy2 = 0; cy2 < mask.h; cy2++) for (let cx2 = 0; cx2 < mask.w; cx2++) {
        if (at(Math.min(width - 1, cx2 * SCALE + SCALE / 2), Math.min(height - 1, cy2 * SCALE + SCALE / 2)) === 2) { unknown[cy2 * mask.w + cx2] = 1; unseen++; }
      }
      if (unseen) mask.unknown = unknown;
      stats.unknownArea = unseen / (mask.w * mask.h);
      return { ok: true, mask, stats };
    }

    // Points already answered, to be read again at the end; spread over the screen and always the same ones.
    function check(count) {
      const ids = [];
      for (let id = 0; id < state.length; id++) if (state[id] >= 1 && state[id] <= 3 && !preset[id]) ids.push(id);
      const n = Math.min(Math.max(0, Math.floor(count) || 0), ids.length);
      const chosen = [];
      for (let k = 0; k < n; k++) chosen.push(ids[Math.floor(((k + 0.5) * ids.length) / n)]);
      return n ? spread(chosen, n).map(pointOf) : [];
    }

    // The share of the points whose new answer says the same as the first one about "can" against "cannot". A '?' never does.
    function agree(points, states) {
      const codes = toStates(states, points.length);
      if (!points.length) return 0;
      let same = 0;
      for (let k = 0; k < points.length; k++) {
        const id = byPixel.get(Math.round(points[k][1]) * width + Math.round(points[k][0]));
        const was = id === undefined ? 0 : state[id];
        if (!was || was === 4 || codes[k] === 4) continue;
        if ((was === 1) === (codes[k] === 1)) same++;
      }
      return same / points.length;
    }

    // The second reading of the points of check(): where one reading says v and the other x, the point is x (what is forbidden wins).
    // n and ? never change a state. Returns how many points changed.
    function amend(points, states) {
      const codes = toStates(states, points.length);
      let changed = 0;
      for (let k = 0; k < points.length; k++) {
        const id = byPixel.get(Math.round(points[k][1]) * width + Math.round(points[k][0]));
        if (id === undefined || preset[id] || state[id] !== 1 || codes[k] !== 2) continue;
        state[id] = 2;
        changed++;
      }
      if (changed) {
        sealed = true;
        dirty = true;
      }
      return changed;
    }

    return { next, answer, progress, result, check, agree, amend, width, height, fine, coarse };
  }

  return { create, defaultSkip, CHARS, MIN_VALID, MAX_UNREAD, APART, HALF, BUSY, EARLY };
});
