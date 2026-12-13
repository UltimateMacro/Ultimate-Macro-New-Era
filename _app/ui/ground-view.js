(function (root, factory) {
  const geometry = (root && root.GroundGeometry) || (typeof require === 'function' ? require('./ground-geometry.js') : null);
  const zones = (root && root.BuildZones) || (typeof require === 'function' ? require('./build-zones.js') : null);
  const api = factory(geometry, zones);
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.GroundView = api;
})(typeof window !== 'undefined' ? window : globalThis, function (G, Z) {
  'use strict';

  // The ground model of the editor, on top of ground-geometry.js and build-zones.js. It is the one place that decides
  // which rings, footprints, overlaps, keep-out discs, zones and snap results exist; app.js only draws what it returns.
  //
  // Everything is computed in CLIENT pixels of the image on screen (the reference client of the capture, or the canvas
  // when there is no image). The SVG layers of the editor use the client size as their viewBox, so a path in client
  // pixels lands exactly where the markers are: markers are placed in canvas pixels, the canvas is stretched over the
  // image, and toClient / fromClient are that same stretch.
  //
  // An item is { x, y (canvas pixels), footprint (studs), plane ('ground' | 'cliff' | 'both' | other), id? }.
  // No DOM, no state: pure functions.

  const MAX_HEIGHT = 300;
  const MIN_HEIGHT = 5;
  const TIGHT_PX = 1.5;
  const RING_POINTS = 96;
  const finite = (...v) => v.every((n) => typeof n === 'number' && Number.isFinite(n));
  const positive = (n) => finite(n) && n > 0;

  // Only 'ground' and 'cliff' exclude each other; 'both' (or anything unknown) is compared with everything.
  function planeOf(type) {
    const t = String(type == null ? '' : type).toLowerCase();
    return t === 'ground' || t === 'cliff' || t === 'both' ? t : undefined;
  }

  // The client of the image that is shown (its own size), else the canvas of the strategy.
  function referenceClient(canvas, imageClient) {
    if (imageClient && positive(imageClient.width) && positive(imageClient.height)) return { width: imageClient.width, height: imageClient.height };
    return { width: canvas.width, height: canvas.height };
  }

  // The camera height in studs: a calibration of this map and camera, else the estimate for its zoom.
  // info = the host's answer { cameraHeight, heightOrigin, residual, rings } or null; zoomSteps = steps closer of the map.
  function resolveHeight(info, zoomSteps) {
    const steps = Number(zoomSteps) > 0 ? 1 : 0;
    const d = steps ? G.DEFAULTS.cameraHeights.zoomedIn : G.DEFAULTS.cameraHeights.normal;
    const fallback = { value: d.value, origin: d.estimated ? 'estimated' : 'model', estimated: d.estimated };
    const h = info && Number(info.cameraHeight);
    const origin = info && String(info.heightOrigin || '');
    if (!(finite(h) && h >= MIN_HEIGHT && h <= MAX_HEIGHT)) return fallback;
    if (origin === 'calibrated') {
      const out = { value: h, origin: 'calibrated', estimated: false };
      if (finite(Number(info.residual)) && info.residual !== null && info.residual !== '') out.residual = Number(info.residual);
      if (finite(Number(info.rings)) && info.rings !== null && info.rings !== '') out.rings = Number(info.rings);
      return out;
    }
    return fallback;
  }

  // Forbidden zones are masks in client pixels: a mask made for another client size says nothing about this image.
  function usableZones(zones, client) {
    const out = {};
    if (!zones || !client) return out;
    for (const plane of ['ground', 'cliff']) {
      const m = zones[plane];
      if (m && m.width === client.width && m.height === client.height) out[plane] = m;
    }
    return out;
  }

  // What the zones say about the centre of a tower of this plane at (x, y) client px: { state, edge }, or null when there is
  // no zone for that plane. state = 'zone' | 'free' | 'unknown' | 'outside'; edge = distance in px to the edge of the zone,
  // NaN where nobody observed the ground (and when withEdge is not asked for: a snap tests thousands of points).
  // 'unknown' is its own answer: neither free nor forbidden.
  // A tower that fits both planes is free where one of them allows it and forbidden only where both forbid it.
  function zoneAt(zones, plane, x, y, withEdge) {
    if (!zones) return null;
    const look = (mask) => (mask ? { state: Z.zoneState(mask, x, y), edge: withEdge ? Math.abs(Z.distanceToEdge(mask, x, y)) : NaN } : null);
    const p = planeOf(plane);
    if (p !== 'both') return p ? look(zones[p]) : null;
    const seen = [look(zones.ground), look(zones.cliff)].filter(Boolean);
    if (!seen.length) return null;
    const open = seen.filter((s) => s.state === 'free' || s.state === 'outside');
    if (open.length) return { state: open[0].state, edge: Math.max(...open.map((s) => s.edge)) };
    if (seen.length === 2 && seen.every((s) => s.state === 'zone')) return { state: 'zone', edge: Math.min(...seen.map((s) => s.edge)) };
    return { state: 'unknown', edge: NaN };
  }

  // True only where the centre is known to be forbidden.
  function zoneBlocked(zones, plane, x, y) {
    return zoneAt(zones, plane, x, y)?.state === 'zone';
  }

  function create(options) {
    const o = options || {};
    const canvas = { width: o.canvas.width, height: o.canvas.height };
    const client = referenceClient(canvas, o.client);
    const cam = G.cameraFor({ width: client.width, height: client.height, cameraHeight: o.cameraHeight });
    const sx = client.width / canvas.width;
    const sy = client.height / canvas.height;
    const toClient = (p) => ({ x: p.x * sx, y: p.y * sy });
    const fromClient = (p) => ({ x: p.x / sx, y: p.y / sy });

    // An item in client pixels with the plane normalised.
    const inClient = (it) => {
      const c = toClient(it);
      return { x: c.x, y: c.y, footprint: it.footprint, plane: planeOf(it.plane), id: it.id };
    };

    function ring(point, studs, points) {
      const c = toClient(point);
      return G.circlePath(cam, c.x, c.y, studs, points || RING_POINTS);
    }

    function clearance(moving, others, opts) {
      return G.clearance(cam, inClient(moving), (others || []).map(inClient), opts);
    }

    function pair(a, b) {
      const r = G.clearance(cam, inClient(a), [inClient(b)]);
      const e = r.list[0];
      if (!e) return null;
      return { separation: e.separation, slackPx: e.slackPx, status: e.status, missing: e.separation < -1e-9 ? -e.separation : 0 };
    }

    // Pairs of towers that are not free, for the whole list (a, b are indexes into `items`, a < b).
    function pairs(items) {
      const list = [];
      const byIndex = new Map();
      let overlaps = 0;
      let tight = 0;
      const clientItems = (items || []).map(inClient);
      const put = (index, e) => {
        const cur = byIndex.get(index);
        if (!cur || e.separation < cur.separation) byIndex.set(index, e);
      };
      for (let i = 0; i < clientItems.length; i++) {
        const r = G.clearance(cam, clientItems[i], clientItems.slice(i + 1));
        for (const e of r.list) {
          if (e.status === 'free') continue;
          const entry = { a: i, b: i + 1 + e.index, separation: e.separation, slackPx: e.slackPx, status: e.status, missing: e.separation < -1e-9 ? -e.separation : 0 };
          list.push(entry);
          put(entry.a, entry);
          put(entry.b, entry);
          if (e.status === 'overlap') overlaps += 1;
          else tight += 1;
        }
      }
      return { list, byIndex, overlaps, tight };
    }

    // The non-free pairs of one tower with every other one (what a drag recomputes). Entries are { a < b }.
    function pairsFor(items, index) {
      const out = [];
      const clientItems = (items || []).map(inClient);
      const me = clientItems[index];
      if (!me) return out;
      const others = [];
      const where = [];
      clientItems.forEach((it, i) => {
        if (i === index) return;
        others.push(it);
        where.push(i);
      });
      const r = G.clearance(cam, me, others);
      for (const e of r.list) {
        if (e.status === 'free') continue;
        const j = where[e.index];
        out.push({ a: Math.min(index, j), b: Math.max(index, j), separation: e.separation, slackPx: e.slackPx, status: e.status, missing: e.separation < -1e-9 ? -e.separation : 0 });
      }
      return out;
    }

    // The closest comparable tower: { index (in `others`), separation (studs between the footprints, < 0 when they overlap) }.
    function nearest(item, others) {
      const r = G.clearance(cam, inClient(item), (others || []).map(inClient));
      return r.worst ? { index: r.worst.index, separation: r.worst.separation, slackPx: r.worst.slackPx, status: r.worst.status } : null;
    }

    // Discs (client pixels) where the centre of `moving` cannot be, around every comparable tower.
    function keepOut(moving, others, opts) {
      const m = { footprint: moving.footprint, plane: planeOf(moving.plane) };
      return G.keepOutPaths(cam, m, (others || []).map(inClient), opts);
    }

    // Is the centre inside a forbidden zone, and how far is the edge (px and studs)? null when there is no zone for it;
    // the distances are NaN where the state is 'unknown'. A tower of unknown plane is compared with the ground zone.
    function zoneInfo(item, zones) {
      const c = toClient(item);
      const at = zoneAt(usableZones(zones, client), planeOf(item.plane) || 'ground', c.x, c.y, true);
      if (!at) return null;
      const scale = G.localScale(cam, c.x, c.y);
      return { state: at.state, inZone: at.state === 'zone', edgePx: at.edge, edgeStuds: scale && Number.isFinite(at.edge) ? at.edge / scale.x : at.edge };
    }

    // Nearest valid place for a tower dropped at `target` (canvas px). The test is made on the representable position:
    // opts.quantize(canvasPoint) gives the canvas point the strategy can actually hold (its integer coordinates).
    // Returns { x, y (canvas), distance (client px), moved } or null when nothing is free within opts.maxRadiusPx.
    // Ground that was not observed is not offered as a free spot; a tower that was dropped on it may stay there.
    function snap(target, moving, others, zones, opts) {
      const o2 = opts || {};
      const use = usableZones(zones, client);
      // A missing footprint would make nearestFree give up and drop the zones with it: it counts as a point here.
      const m = { footprint: finite(moving.footprint) ? moving.footprint : 0, plane: planeOf(moving.plane) };
      // Same fallback as zoneInfo, for the zones only: collisions keep comparing m.plane (unknown = every plane).
      const zonePlane = m.plane || 'ground';
      const clientOthers = (others || []).map(inClient);
      const quantize = typeof o2.quantize === 'function' ? o2.quantize : (p) => p;
      const margin = (finite(o2.marginPx) ? o2.marginPx : TIGHT_PX) + 1e-6;
      const t = toClient(target);
      const toUnknown = zoneAt(use, zonePlane, t.x, t.y)?.state === 'unknown';
      const blocked = (cx, cy) => {
        const q = toClient(quantize(fromClient({ x: cx, y: cy })));
        if (!finite(q.x, q.y)) return true;
        const ground = zoneAt(use, zonePlane, q.x, q.y)?.state;
        if (ground === 'zone' || (ground === 'unknown' && !toUnknown)) return true;
        return G.clearance(cam, { x: q.x, y: q.y, footprint: m.footprint, plane: m.plane }, clientOthers, { tightPx: margin }).status !== 'free';
      };
      const r = G.nearestFree(cam, t, m, clientOthers, blocked, { maxRadiusPx: o2.maxRadiusPx, marginPx: margin });
      if (!r) return null;
      const q = quantize(fromClient({ x: r.x, y: r.y }));
      return { x: q.x, y: q.y, distance: r.distance, moved: r.moved };
    }

    return {
      canvas,
      client,
      cam,
      cameraHeight: cam.cameraHeight,
      toClient,
      fromClient,
      ring,
      clearance,
      pair,
      pairs,
      pairsFor,
      nearest,
      keepOut,
      zoneInfo,
      snap,
    };
  }

  return { create, referenceClient, resolveHeight, usableZones, zoneBlocked, planeOf };
});
