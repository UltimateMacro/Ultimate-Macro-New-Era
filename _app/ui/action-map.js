(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.ActionMap = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // Visual model and SVG drawing for the spatial actions of a .strat (CloneTower, BrawlerReposition,
  // EnforcerReposition, PursuitPatrol, Click and any future kind from the metadata).
  //  - Pure part: buildModel, highlight, isVisible, visibleGroups, layoutLabels, arrowPoints, describe. No DOM.
  //  - Drawing part: render, updatePositions, applyState, destroy. It never edits the document: dragging and keyboard
  //    nudges are reported through handlers and the caller changes, undoes and saves.
  // Every text that comes from the .strat enters through textContent / setAttribute, never innerHTML.

  const SVG_NS = 'http://www.w3.org/2000/svg';
  const HIT_RADIUS = 14; // screen px: 28 px hit zone, above the 24 px minimum
  const BOX_HALF = 14; // marker footprint used to keep labels off the symbols
  const LABEL_H = 20;

  const FILTERS = Object.freeze([
    Object.freeze({ id: 'all', label: 'All' }),
    Object.freeze({ id: 'clones', label: 'Clones' }),
    Object.freeze({ id: 'moves', label: 'Moves' }),
    Object.freeze({ id: 'patrol', label: 'Patrol' }),
    Object.freeze({ id: 'clicks', label: 'Clicks' }),
    Object.freeze({ id: 'off', label: 'Off' }),
  ]);
  const LAYER_OF_TYPE = { clone: 'clones', move: 'moves', patrol: 'patrol', click: 'clicks', generic: 'other' };
  const VERB_OF_TYPE = { clone: 'Clone', move: 'Move', patrol: 'Patrol', click: 'Click' };

  // ---------------------------------------------------------------- pure model

  function stripQuotes(value) {
    let text = String(value == null ? '' : value).trim();
    if (text.length >= 2 && (text[0] === '"' || text[0] === "'") && text[text.length - 1] === text[0]) {
      text = text.slice(1, -1).trim();
    }
    return text;
  }

  function normId(value) {
    return stripQuotes(value).toLowerCase();
  }

  function typeOfKind(kind) {
    const text = String(kind || '');
    if (text === 'spawn-clone') return 'clone';
    if (text.startsWith('move-')) return 'move';
    if (text === 'select-location') return 'patrol';
    if (text === 'raw-click') return 'click';
    return 'generic';
  }

  function layerOf(item) {
    return LAYER_OF_TYPE[item && item.type] || 'other';
  }

  function pushTo(map, key, value) {
    const list = map.get(key);
    if (list) list.push(value);
    else map.set(key, [value]);
  }

  function formatLines(lines, max) {
    const shown = lines.slice(0, max).join(', ');
    return lines.length > max ? `${shown} … +${lines.length - max} more` : shown;
  }

  function buildModel(actions, placements, options) {
    const list = Array.isArray(actions) ? actions : [];
    const towers = Array.isArray(placements) ? placements : [];
    const opts = options || {};

    const byId = new Map();
    const byName = new Map();
    towers.forEach((p, i) => {
      const id = normId(p && p.towerId);
      if (id) pushTo(byId, id, i);
      const name = normId(p && p.towerName);
      if (name) pushTo(byName, name, i);
    });

    // Process by line so that "earlier commands win" even if the caller hands the array in another order.
    const order = list.map((_, i) => i);
    const lineKey = (i) => {
      const n = Number(list[i] && list[i].lineNo);
      return Number.isFinite(n) ? n : Infinity;
    };
    order.sort((a, b) => lineKey(a) - lineKey(b) || a - b);

    const moved = new Map(); // normalized tower id -> {x, y, ...} where it stands after the moves seen so far
    const items = new Array(list.length);

    function lookup(id) {
      const hits = byId.get(id) || [];
      return { status: hits.length === 1 ? 'ok' : hits.length ? 'ambiguous' : 'unknown', count: hits.length, index: hits[0] };
    }
    function positionOf(id, found) {
      if (!id || found.status === 'ambiguous') return null;
      if (moved.has(id)) return moved.get(id);
      if (found.status !== 'ok') return null;
      const p = towers[found.index];
      return { x: Number(p.x), y: Number(p.y), from: 'placement', index: found.index };
    }

    order.forEach((index, rank) => {
      const a = list[index] || {};
      const type = typeOfKind(a.kind);
      const tid = normId(a.targetId);
      const aid = normId(a.actorId);
      const target = { x: Number(a.x), y: Number(a.y), from: 'action', command: a.command, index };
      const item = {
        index,
        order: rank + 1,
        lineNo: a.lineNo,
        command: String(a.command || ''),
        kind: String(a.kind || ''),
        type,
        layer: LAYER_OF_TYPE[type],
        typeLabel: String(a.label || a.command || 'Action'),
        targetId: stripQuotes(a.targetId),
        actorId: stripQuotes(a.actorId),
        towerName: '',
        x: Number(a.x),
        y: Number(a.y),
        target,
        origin: null,
        executor: null,
        provider: String(a.providerTower || ''),
        warnings: [],
        label: '',
        group: -1,
      };

      if (type !== 'click' && (type !== 'generic' || tid)) {
        const found = lookup(tid);
        const p = found.status === 'ok' ? towers[found.index] : null;
        item.towerName = p ? String(p.towerName || '') : '';
        item.origin = positionOf(tid, found);
        if (found.status === 'unknown') {
          item.warnings.push({ code: 'unknown-tower', text: tid ? `unknown tower "${stripQuotes(a.targetId)}"` : 'unknown tower' });
        } else if (found.status === 'ambiguous') {
          item.warnings.push({
            code: 'ambiguous-tower',
            text: `unknown tower "${stripQuotes(a.targetId)}" (id used by ${found.count} placements)`,
          });
        }
        // Only a move of a named tower to a real point moves it: an empty id or a bad point must not become anyone's origin.
        if (type === 'move' && tid && found.status !== 'ambiguous' && Number.isFinite(target.x) && Number.isFinite(target.y)) moved.set(tid, target);

        if (type === 'move' && aid && aid !== tid) {
          const ex = lookup(aid);
          const exTower = ex.status === 'ok' ? towers[ex.index] : null;
          item.executor = {
            source: 'explicit',
            id: stripQuotes(a.actorId),
            name: exTower ? String(exTower.towerName || '') : '',
            point: positionOf(aid, ex),
            count: 1,
          };
          if (ex.status !== 'ok') {
            item.warnings.push({
              code: 'unknown-executor',
              text: `unknown tower "${stripQuotes(a.actorId)}"${ex.status === 'ambiguous' ? ` (id used by ${ex.count} placements)` : ''} as the one that moves it`,
            });
          }
        } else if (type === 'clone' && item.provider) {
          // CloneTower names only the cloned tower; the Hacker that does it is not in the line.
          const hits = byName.get(normId(item.provider)) || [];
          if (hits.length === 1) {
            const h = towers[hits[0]];
            item.executor = {
              source: 'provider',
              id: String(h.towerId || ''),
              name: String(h.towerName || ''),
              point: positionOf(normId(h.towerId), lookup(normId(h.towerId))),
              count: 1,
            };
          } else if (hits.length > 1) {
            item.executor = { source: 'provider-multiple', id: '', name: item.provider, point: null, count: hits.length };
          } else {
            item.executor = { source: 'provider-none', id: '', name: item.provider, point: null, count: 0 };
            item.warnings.push({ code: 'no-provider', text: `no ${item.provider} placed` });
          }
        } else if (item.provider) {
          item.executor = { source: 'self', id: item.targetId, name: item.towerName || item.provider, point: null, count: 1 };
        }
      }

      const verb = VERB_OF_TYPE[type];
      if (type === 'click') item.label = `${item.order} · Click`;
      else if (type === 'generic') item.label = `${item.order} · ${item.typeLabel}${item.targetId ? ` ${item.targetId}` : ''}`;
      else item.label = `${item.order} · ${verb} ${item.targetId || '?'}`;
      items[index] = item;
    });

    // Groups: same command, tower, destination, origin and executor. Only the line differs.
    const groups = [];
    const byKey = new Map();
    order.forEach((index) => {
      const item = items[index];
      const o = item.origin;
      const key = [
        item.command.toLowerCase(),
        normId(item.targetId),
        item.executor && item.executor.source === 'explicit' ? normId(item.executor.id) : '',
        item.x,
        item.y,
        o ? `${Math.round(o.x)},${Math.round(o.y)}` : '-',
      ].join('|');
      let group = byKey.get(key);
      if (!group) {
        group = {
          index: groups.length,
          key,
          type: item.type,
          layer: item.layer,
          command: item.command,
          targetId: item.targetId,
          x: item.x,
          y: item.y,
          indices: [],
          lines: [],
          count: 0,
          label: item.label,
          warnings: item.warnings,
        };
        byKey.set(key, group);
        groups.push(group);
      }
      group.indices.push(index);
      group.lines.push(item.lineNo);
      group.count += 1;
      item.group = group.index;
    });
    for (const group of groups) {
      if (group.count > 1) group.label = `${group.label} ×${group.count}`;
    }

    const involves = new Map();
    for (const item of items) {
      const ids = new Set([normId(item.targetId), normId(item.actorId)]);
      if (item.executor && item.executor.source === 'provider') ids.add(normId(item.executor.id));
      for (const id of ids) if (id) pushTo(involves, id, item.index);
    }

    const counts = { total: items.length, clones: 0, moves: 0, patrol: 0, clicks: 0, other: 0 };
    for (const item of items) counts[item.layer] += 1;

    return { items, groups, order, involves, counts, options: opts };
  }

  // The short name the map labels use (Clone, Move, Patrol, Click, or the label of a future action).
  function shortName(item) {
    return VERB_OF_TYPE[item && item.type] || String((item && item.typeLabel) || 'Action');
  }

  function isVisible(entry, filter) {
    const f = filter || 'all';
    if (f === 'off') return false;
    if (f === 'all') return true;
    return (entry && entry.layer) === f;
  }

  function visibleGroups(model, filter, keepGroup) {
    return model.groups.filter((g) => g.index === keepGroup || isVisible(g, filter));
  }

  // Which groups stand out. mode 'action': one selected line (plus its origin and executor); 'tower': every action that
  // involves the tower; 'none': nothing selected (nothing dimmed).
  function highlight(model, selection) {
    const sel = selection || {};
    const idx = Number.isInteger(sel.actionIndex) ? sel.actionIndex : -1;
    const item = idx >= 0 ? model.items[idx] : null;
    if (item) {
      return {
        mode: 'action',
        groups: new Set([item.group]),
        selectedGroup: item.group,
        selectedIndex: idx,
        origin: item.origin,
        executor: item.executor,
        item,
      };
    }
    const tid = normId(sel.towerId);
    const hits = tid ? model.involves.get(tid) : null;
    if (hits && hits.length) {
      return { mode: 'tower', groups: new Set(hits.map((i) => model.items[i].group)), selectedGroup: -1, selectedIndex: -1, origin: null, executor: null, item: null };
    }
    return { mode: 'none', groups: new Set(), selectedGroup: -1, selectedIndex: -1, origin: null, executor: null, item: null };
  }

  function describeExecutor(item) {
    const ex = item.executor;
    if (!ex) return '—';
    if (ex.source === 'explicit' || ex.source === 'provider') return `${ex.id}${ex.name ? ` (${ex.name})` : ''}`;
    if (ex.source === 'provider-multiple') return `One of ${ex.count} ${ex.name} towers placed (the line does not say which)`;
    if (ex.source === 'provider-none') return `No ${ex.name} placed`;
    return 'The tower itself';
  }

  // Text for the detail panel: rows of [label, value] plus the lines that share the marker.
  function describe(model, index) {
    const item = model.items[index];
    if (!item) return null;
    const group = model.groups[item.group];
    const rows = [['Action', item.typeLabel]];
    // An ability has no tower id: the tower that provides it is the one to show.
    if (item.type !== 'click') rows.push(['Tower', item.targetId ? `${item.targetId}${item.towerName ? ` (${item.towerName})` : ''}` : item.provider || 'unknown']);
    if (item.type === 'move' || item.type === 'clone') {
      rows.push(['From', item.origin ? `${Math.round(item.origin.x)}, ${Math.round(item.origin.y)}` : 'unknown']);
    }
    if (item.type === 'patrol') rows.push(['Pursuit at', item.origin ? `${Math.round(item.origin.x)}, ${Math.round(item.origin.y)}` : 'unknown']);
    rows.push(['To', `${item.x}, ${item.y}`]);
    if (item.executor && item.executor.source !== 'self') rows.push([item.type === 'clone' ? 'Done by' : 'Moved by', describeExecutor(item)]);
    if (group.count > 1) rows.push([`Same action ×${group.count}`, `lines ${formatLines(group.lines, 12)}`]);
    else rows.push(['Line', String(item.lineNo)]);
    return {
      title: item.label,
      groupTitle: group.label,
      rows,
      lines: group.lines.slice(),
      members: group.indices.slice(),
      warnings: item.warnings.map((w) => w.text),
    };
  }

  function ariaText(model, group) {
    const item = model.items[group.indices[0]];
    const parts = [group.label];
    parts.push(`destination ${group.x}, ${group.y}`);
    if (item.origin && (item.type === 'move' || item.type === 'clone')) {
      parts.push(`from ${Math.round(item.origin.x)}, ${Math.round(item.origin.y)}`);
    }
    if (group.count > 1) parts.push(`${group.count} identical lines: ${formatLines(group.lines, 6)}`);
    else parts.push(`line ${item.lineNo}`);
    for (const w of item.warnings) parts.push(`warning: ${w.text}`);
    return parts.join(', ');
  }

  // items: [{id, x, y, w, h, priority, prefer}] with x,y = marker centre in screen px. priority 2 = forced (always
  // shown), 1 = placed first (least overlap when nothing is free), 0 = only when it fits. `prefer` is the side this
  // label had last time: it is tried first, so a label only moves when it has to.
  // options: {half, obstacles: [{x, y, w, h}] (top-left, screen px: the tower markers, never covered), bounds: {w, h}
  // (the map, labels stay inside it)}.
  // Returns Map id -> {side, dx, dy} (top-left of the label relative to the centre), or null for a hidden label.
  function layoutLabels(items, options) {
    const cell = 64;
    // A point that is not finite or lies absurdly far away never enters the placement: it would walk millions of grid
    // cells. Its label is simply not shown (the marker and the table row still work).
    const sane = (r) => [r.x, r.y].every((n) => Number.isFinite(n) && Math.abs(n) <= 1e5) && [r.w, r.h].every((n) => Number.isFinite(n) && n >= 0 && n <= 4096);
    const half = (options && options.half) || BOX_HALF;
    const gap = 3;
    const bounds = options && options.bounds && options.bounds.w > 0 && options.bounds.h > 0 ? options.bounds : null;
    const grid = new Map();
    const overlap = (r, o) => {
      const ix = Math.min(r.x + r.w, o.x + o.w) - Math.max(r.x, o.x);
      const iy = Math.min(r.y + r.h, o.y + o.h) - Math.max(r.y, o.y);
      return ix > 0 && iy > 0 ? ix * iy : 0;
    };
    // Covered area of r by what is already on the grid (each rectangle counted once).
    const covered = (r) => {
      let total = 0;
      const seen = new Set();
      for (let cx = Math.floor(r.x / cell); cx <= Math.floor((r.x + r.w) / cell); cx++) {
        for (let cy = Math.floor(r.y / cell); cy <= Math.floor((r.y + r.h) / cell); cy++) {
          const bucket = grid.get(`${cx},${cy}`);
          if (!bucket) continue;
          for (const o of bucket) {
            if (seen.has(o)) continue;
            seen.add(o);
            total += overlap(r, o);
          }
        }
      }
      return total;
    };
    const outside = (r) => (bounds ? r.w * r.h - overlap(r, { x: 0, y: 0, w: bounds.w, h: bounds.h }) : 0);
    const add = (r) => {
      for (let cx = Math.floor(r.x / cell); cx <= Math.floor((r.x + r.w) / cell); cx++) {
        for (let cy = Math.floor(r.y / cell); cy <= Math.floor((r.y + r.h) / cell); cy++) {
          const k = `${cx},${cy}`;
          const bucket = grid.get(k);
          if (bucket) bucket.push(r);
          else grid.set(k, [r]);
        }
      }
    };
    for (const o of (options && options.obstacles) || []) if (sane(o)) add({ x: o.x, y: o.y, w: o.w, h: o.h });
    const usable = items.filter((it) => sane({ x: it.x, y: it.y, w: it.w, h: it.h }));
    for (const it of usable) add({ x: it.x - half, y: it.y - half, w: half * 2, h: half * 2 });

    const result = new Map();
    for (const it of items) if (!usable.includes(it)) result.set(it.id, null);
    const ranked = usable.map((it, i) => ({ it, i })).sort((a, b) => (b.it.priority || 0) - (a.it.priority || 0) || a.i - b.i);
    for (const { it } of ranked) {
      const w = it.w;
      const h = it.h;
      const sides = [
        ['right', half + gap, -h / 2],
        ['left', -half - gap - w, -h / 2],
        ['top', -w / 2, -half - gap - h],
        ['bottom', -w / 2, half + gap],
      ];
      const at = sides.findIndex((s) => s[0] === it.prefer);
      if (at > 0) sides.unshift(sides.splice(at, 1)[0]);
      // First side with no collision and inside the map; otherwise the one that covers the least.
      let chosen = null;
      let best = null;
      for (const [side, dx0, dy0] of sides) {
        let dx = dx0;
        let dy = dy0;
        // Next to the map edge the label slides along its side instead of leaving the map.
        if (bounds && w <= bounds.w && h <= bounds.h) {
          if (side === 'right' || side === 'left') dy = Math.min(Math.max(it.y + dy, 0), bounds.h - h) - it.y;
          else dx = Math.min(Math.max(it.x + dx, 0), bounds.w - w) - it.x;
        }
        const r = { x: it.x + dx, y: it.y + dy, w, h };
        const cost = covered(r) + outside(r) * 50;
        if (cost === 0) {
          chosen = { side, dx, dy };
          break;
        }
        if (!best || cost < best.cost) best = { side, dx, dy, cost };
      }
      if (!chosen && (it.priority || 0) >= 1 && best) chosen = { side: best.side, dx: best.dx, dy: best.dy };
      if (chosen) {
        add({ x: it.x + chosen.dx, y: it.y + chosen.dy, w, h });
        result.set(it.id, chosen);
      } else {
        result.set(it.id, null);
      }
    }
    return result;
  }

  // Arrow head of a move, in map units for a layer drawn at `scale` screen px per map unit. Sizes are screen px.
  function arrowPoints(from, to, scale, shape) {
    const s = Number(scale) > 0 ? Number(scale) : 1;
    const back = (shape && shape.back) || 16;
    const len = (shape && shape.len) || 10;
    const halfWidth = (shape && shape.half) || 5.5;
    const dx = to.x - from.x;
    const dy = to.y - from.y;
    const dist = Math.hypot(dx, dy);
    if (!(dist * s > back + len + 4)) return null;
    const ux = dx / dist;
    const uy = dy / dist;
    const tip = { x: to.x - (ux * back) / s, y: to.y - (uy * back) / s };
    const base = { x: tip.x - (ux * len) / s, y: tip.y - (uy * len) / s };
    const px = (-uy * halfWidth) / s;
    const py = (ux * halfWidth) / s;
    return { tip, base, left: { x: base.x + px, y: base.y + py }, right: { x: base.x - px, y: base.y - py } };
  }

  // ---------------------------------------------------------------- drawing

  const states = new WeakMap();

  function sc(n) {
    return String(Math.round(n * 100000) / 100000);
  }

  function fmt(n) {
    return String(Math.round(n * 1000) / 1000);
  }

  function mk(doc, name, cls, attrs) {
    const node = doc.createElementNS(SVG_NS, name);
    if (cls) node.setAttribute('class', cls);
    if (attrs) for (const k of Object.keys(attrs)) node.setAttribute(k, String(attrs[k]));
    return node;
  }

  function estimateWidth(text, pad) {
    return Math.ceil(String(text).length * 6.6) + (pad == null ? 14 : pad);
  }

  // The pill is as wide as the text really is: measured with a canvas when there is one (it also works for nodes that
  // are not displayed yet), estimated otherwise. Same font as .am-ink in action-map.css.
  const INK_FONT = '700 12px "Segoe UI", Tahoma, Arial, sans-serif';
  const measurers = new WeakMap();

  function measuredWidth(doc, text) {
    try {
      let ctx = measurers.get(doc);
      if (ctx === undefined) {
        const canvas = typeof doc.createElement === 'function' ? doc.createElement('canvas') : null;
        ctx = canvas && typeof canvas.getContext === 'function' ? canvas.getContext('2d') : null;
        measurers.set(doc, ctx || null);
      }
      if (ctx) {
        ctx.font = INK_FONT;
        const w = ctx.measureText(String(text)).width;
        if (Number.isFinite(w) && w > 0) return w;
      }
    } catch (_) {
      /* fall back to the estimate */
    }
    return null;
  }

  function pillWidth(doc, text, pad) {
    const w = measuredWidth(doc, text);
    return w == null ? estimateWidth(text, pad) : Math.ceil(w) + (pad == null ? 14 : pad);
  }

  function initState(layer) {
    const doc = layer.ownerDocument || (typeof document !== 'undefined' ? document : null);
    if (!doc) throw new Error('action-map: no document to draw in.');
    if (typeof layer.replaceChildren === 'function') layer.replaceChildren();
    const rootG = mk(doc, 'g', 'am-root');
    const defs = mk(doc, 'defs');
    defs.appendChild(mk(doc, 'clipPath', null, { id: 'am-clip-sq' })).appendChild(mk(doc, 'rect', null, { x: -10, y: -10, width: 20, height: 20, rx: 3 }));
    defs.appendChild(mk(doc, 'clipPath', null, { id: 'am-clip-round' })).appendChild(mk(doc, 'circle', null, { r: 10 }));
    const links = mk(doc, 'g', 'am-links');
    const markers = mk(doc, 'g', 'am-markers');
    const focus = mk(doc, 'g', 'am-focus');
    const labels = mk(doc, 'g', 'am-labels', { 'aria-hidden': 'true' });
    rootG.append(defs, links, markers, focus, labels);
    layer.appendChild(rootG);
    const st = { layer, doc, rootG, links, markers, focus, labels, byKey: new Map(), entryOfIndex: [], model: null, opts: {}, hover: -1, scale: 1, sides: new Map() };
    states.set(layer, st);
    return st;
  }

  function buildSymbol(doc, type) {
    const sym = mk(doc, 'g', 'am-sym');
    const twice = (build) => {
      const halo = build();
      halo.setAttribute('class', 'am-halo-shape');
      const shape = build();
      shape.setAttribute('class', 'am-shape');
      sym.append(halo, shape);
      return shape;
    };
    const parts = {};
    if (type === 'clone') {
      twice(() => mk(doc, 'rect', null, { x: -13, y: -13, width: 26, height: 26, rx: 5 }));
      parts.image = mk(doc, 'image', 'am-portrait am-off', { x: -10, y: -10, width: 20, height: 20, 'clip-path': 'url(#am-clip-sq)', preserveAspectRatio: 'xMidYMid slice' });
      parts.initial = mk(doc, 'text', 'am-ink', { 'text-anchor': 'middle', y: 5 });
      sym.append(parts.initial, parts.image);
    } else if (type === 'move') {
      twice(() => mk(doc, 'circle', null, { r: 13 }));
      parts.image = mk(doc, 'image', 'am-portrait am-off', { x: -10, y: -10, width: 20, height: 20, 'clip-path': 'url(#am-clip-round)', preserveAspectRatio: 'xMidYMid slice' });
      parts.initial = mk(doc, 'text', 'am-ink', { 'text-anchor': 'middle', y: 5 });
      sym.append(parts.initial, parts.image);
    } else if (type === 'patrol') {
      twice(() => mk(doc, 'polygon', null, { points: '0,-16 16,0 0,16 -16,0' }));
      sym.appendChild(mk(doc, 'path', 'am-glyph', { d: 'M-3.5 8 V-8 M-3.5 -8 L7 -4 L-3.5 0' }));
    } else if (type === 'click') {
      twice(() => mk(doc, 'circle', null, { r: 8 }));
      sym.appendChild(mk(doc, 'path', 'am-cross', { d: 'M0 -15 V-5 M0 5 V15 M-15 0 H-5 M5 0 H15' }));
    } else {
      twice(() => mk(doc, 'polygon', null, { points: '-7,-13 7,-13 14,0 7,13 -7,13 -14,0' }));
      sym.appendChild(mk(doc, 'circle', 'am-glyph-dot', { r: 3.2 }));
    }
    return { sym, parts };
  }

  function createEntry(st, group) {
    const doc = st.doc;
    const e = { type: group.type, rep: -1, group, item: null };
    e.linkG = mk(doc, 'g', `am-link-group am-${group.type}`);
    e.linkHalo = mk(doc, 'line', 'am-link-halo');
    e.link = mk(doc, 'line', 'am-link');
    e.headHalo = mk(doc, 'polygon', 'am-head-halo');
    e.head = mk(doc, 'polygon', 'am-head');
    e.execHalo = mk(doc, 'line', 'am-exec-halo');
    e.exec = mk(doc, 'line', 'am-exec');
    e.linkG.append(e.execHalo, e.exec, e.linkHalo, e.link, e.headHalo, e.head);

    e.el = mk(doc, 'g', `am-item am-${group.type}`);
    const built = buildSymbol(doc, group.type);
    e.sym = built.sym;
    e.image = built.parts.image || null;
    e.initial = built.parts.initial || null;
    e.ring = mk(doc, 'g', 'am-focus-ring');
    e.ring.append(mk(doc, 'circle', 'am-ring-halo', { r: 19 }), mk(doc, 'circle', 'am-ring-line', { r: 19 }));
    e.badge = mk(doc, 'g', 'am-badge am-off');
    e.badgeBg = mk(doc, 'rect', 'am-badge-bg', { y: -8, height: 16, rx: 8 });
    e.badgeText = mk(doc, 'text', 'am-ink am-badge-text', { 'text-anchor': 'middle', y: 4 });
    e.badge.append(e.badgeBg, e.badgeText);
    e.warn = mk(doc, 'g', 'am-warn am-off');
    e.warn.append(mk(doc, 'polygon', 'am-warn-shape', { points: '0,-7 7,6 -7,6' }), mk(doc, 'path', 'am-warn-mark', { d: 'M0 -2 V2 M0 4 V4.2' }));
    e.hit = mk(doc, 'circle', 'action-handle', { r: HIT_RADIUS, tabindex: '0', role: 'button', 'aria-pressed': 'false' });
    e.title = mk(doc, 'title');
    e.hit.appendChild(e.title);
    e.el.append(e.ring, e.sym, e.badge, e.warn, e.hit);

    e.label = mk(doc, 'g', `am-label-group am-${group.type} am-off`);
    e.labelBg = mk(doc, 'rect', 'am-label-bg', { y: 0, height: LABEL_H, rx: 4 });
    e.labelText = mk(doc, 'text', 'am-label am-ink', { x: 7, y: 14 });
    e.label.append(e.labelBg, e.labelText);

    e.hit.addEventListener('pointerdown', (ev) => {
      const h = st.opts.handlers;
      if (h && typeof h.pointerdown === 'function') h.pointerdown(ev);
    });
    e.hit.addEventListener('pointerenter', () => setHover(st, e));
    e.hit.addEventListener('pointerleave', () => setHover(st, null));
    e.hit.addEventListener('focus', () => setHover(st, e));
    e.hit.addEventListener('blur', () => setHover(st, null));
    e.hit.addEventListener('keydown', (ev) => onKey(st, e, ev));

    st.links.appendChild(e.linkG);
    st.markers.appendChild(e.el);
    st.labels.appendChild(e.label);
    return e;
  }

  function removeEntry(e) {
    for (const node of [e.linkG, e.el, e.label]) if (node.parentNode) node.parentNode.removeChild(node);
  }

  function onKey(st, e, ev) {
    const h = st.opts.handlers || {};
    const sel = (st.opts.selection || {}).actionIndex;
    const members = e.group.indices;
    const current = members.includes(sel) ? sel : e.rep;
    const stop = () => {
      if (typeof ev.preventDefault === 'function') ev.preventDefault();
    };
    const step = ev.shiftKey ? 10 : 1;
    const arrows = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
    if (ev.key === 'Enter' || ev.key === ' ') {
      stop();
      if (typeof h.select === 'function') h.select(current);
    } else if (arrows[ev.key]) {
      stop();
      if (typeof h.select === 'function' && current !== sel) h.select(current);
      if (typeof h.nudge === 'function') h.nudge(current, arrows[ev.key][0] * step, arrows[ev.key][1] * step);
    } else if ((ev.key === 'PageDown' || ev.key === 'PageUp') && members.length > 1) {
      stop();
      const at = Math.max(0, members.indexOf(current));
      const next = members[(at + (ev.key === 'PageDown' ? 1 : members.length - 1)) % members.length];
      if (typeof h.select === 'function') h.select(next);
    }
  }

  function setHover(st, e) {
    const next = e ? e.group.index : -1;
    if (st.hover === next) return;
    st.hover = next;
    layoutAllLabels(st);
  }

  // The node of a group answers for the selected line when it belongs to the group, otherwise for the first one, so
  // pointer and keyboard moves never act on a sibling line.
  function retarget(st, e) {
    const sel = (st.opts.selection || {}).actionIndex;
    e.rep = Number.isInteger(sel) && e.group.indices.includes(sel) ? sel : e.group.indices[0];
    e.hit.dataset.index = String(e.rep);
    e.el.dataset.index = String(e.rep);
  }

  function fillEntry(st, e, group) {
    const model = st.model;
    const item = model.items[group.indices[0]];
    e.group = group;
    e.item = item;
    retarget(st, e);
    const text = ariaText(model, group);
    e.hit.setAttribute('aria-label', text);
    e.title.textContent = text;
    if (group.count > 1) {
      const t = `×${group.count}`;
      const w = Math.max(20, pillWidth(st.doc, t, 8));
      e.badgeText.textContent = t;
      e.badgeText.setAttribute('x', fmt(w / 2));
      e.badgeBg.setAttribute('width', fmt(w));
      e.badge.setAttribute('transform', `translate(${fmt(6)} ${fmt(-26)})`);
      e.badge.classList.remove('am-off');
    } else {
      e.badge.classList.add('am-off');
    }
    e.warn.setAttribute('transform', 'translate(11 12)');
    if (item.warnings.length) e.warn.classList.remove('am-off');
    else e.warn.classList.add('am-off');
    if (e.initial) {
      const name = item.towerName || item.targetId;
      e.initial.textContent = name ? String(name).trim().charAt(0).toUpperCase() : '?';
    }
    if (e.image) {
      let src = '';
      if (typeof st.opts.portraitFor === 'function' && item.towerName) {
        try {
          src = st.opts.portraitFor(item.towerName) || '';
        } catch (_) {
          src = '';
        }
      }
      if (src) {
        e.image.setAttribute('href', String(src));
        e.image.classList.remove('am-off');
      } else {
        e.image.removeAttribute('href');
        e.image.classList.add('am-off');
      }
    }
    // The "xN" lives in the badge only: the label says what the action is, once.
    e.labelText.textContent = item.label;
    e.labelW = pillWidth(st.doc, item.label, 14);
    e.labelBg.setAttribute('width', String(e.labelW));
  }

  function scaleOf(st) {
    const raw = typeof st.opts.scale === 'function' ? st.opts.scale() : st.opts.scale;
    const n = Number(raw);
    return Number.isFinite(n) && n > 0.001 ? n : 1;
  }

  function project(st, point) {
    let p = null;
    if (typeof st.opts.project === 'function') {
      try {
        p = st.opts.project(point);
      } catch (_) {
        p = null;
      }
    }
    if (p && Number.isFinite(Number(p.x)) && Number.isFinite(Number(p.y))) return { x: Number(p.x), y: Number(p.y) };
    return { x: Number(point.x) || 0, y: Number(point.y) || 0 };
  }

  function setLine(node, a, b) {
    node.setAttribute('x1', fmt(a.x));
    node.setAttribute('y1', fmt(a.y));
    node.setAttribute('x2', fmt(b.x));
    node.setAttribute('y2', fmt(b.y));
  }

  function setPoly(node, pts) {
    node.setAttribute('points', pts.map((p) => `${fmt(p.x)},${fmt(p.y)}`).join(' '));
  }

  function positionEntry(st, e, s) {
    const item = e.item;
    const inv = 1 / s;
    const T = project(st, item.target);
    const O = item.origin ? project(st, item.origin) : null;
    const X = item.executor && item.executor.point ? project(st, item.executor.point) : null;
    e.T = T;
    e.O = O;
    e.X = X;
    e.el.setAttribute('transform', `translate(${fmt(T.x)} ${fmt(T.y)}) scale(${sc(inv)})`);

    const off = (node) => node.classList.add('am-off');
    const on = (node) => node.classList.remove('am-off');
    [e.linkHalo, e.link, e.headHalo, e.head, e.execHalo, e.exec].forEach(off);
    const far = (a, b) => Math.hypot(a.x - b.x, a.y - b.y) * s >= 4;
    if (O && far(O, T) && item.type !== 'click') {
      const kind = item.type === 'move' ? 'solid' : item.type === 'clone' ? 'dash' : 'dot';
      e.link.setAttribute('data-style', kind);
      e.linkHalo.setAttribute('data-style', kind);
      let end = T;
      if (item.type === 'move') {
        const arrow = arrowPoints(O, T, s);
        if (arrow) {
          end = arrow.base;
          setPoly(e.head, [arrow.tip, arrow.left, arrow.right]);
          setPoly(e.headHalo, [arrow.tip, arrow.left, arrow.right]);
          on(e.head);
          on(e.headHalo);
        }
      }
      setLine(e.linkHalo, O, end);
      setLine(e.link, O, end);
      on(e.linkHalo);
      on(e.link);
    }
    if (X && item.executor.source === 'explicit') {
      const to = O || T;
      if (far(X, to)) {
        setLine(e.execHalo, X, to);
        setLine(e.exec, X, to);
        on(e.execHalo);
        on(e.exec);
      }
    }
  }

  function layoutAllLabels(st) {
    const hl = st.hl || highlight(st.model, st.opts.selection);
    const s = st.scale;
    const inv = 1 / s;
    const entries = [];
    for (const e of st.byKey.values()) {
      if (e.hidden) {
        e.label.classList.add('am-off');
        continue;
      }
      let priority = 0;
      if (hl.mode !== 'none' && hl.groups.has(e.group.index)) priority = 1;
      if (e.group.index === hl.selectedGroup || e.group.index === st.hover) priority = 2;
      entries.push({ e, id: e.group.index, x: e.T.x * s, y: e.T.y * s, w: e.labelW, h: LABEL_H, priority, prefer: st.sides.get(e.group.key) });
    }
    // Tower markers (given by the caller, in screen px) are never covered, and labels stay inside the map.
    const obstacles = typeof st.opts.obstacles === 'function' ? st.opts.obstacles(s) : st.opts.obstacles;
    const bounds = typeof st.opts.bounds === 'function' ? st.opts.bounds(s) : st.opts.bounds;
    const placed = layoutLabels(entries, { half: BOX_HALF, obstacles: obstacles || [], bounds });
    for (const it of entries) {
      // The label is in its own layer, so the marker's hover/focus opacity rule does not reach it.
      it.e.label.classList.toggle('am-hot', it.e.group.index === st.hover);
      const spot = placed.get(it.id);
      if (!spot) {
        it.e.label.classList.add('am-off');
        continue;
      }
      st.sides.set(it.e.group.key, spot.side);
      it.e.label.setAttribute('transform', `translate(${fmt(it.e.T.x + spot.dx * inv)} ${fmt(it.e.T.y + spot.dy * inv)}) scale(${sc(inv)})`);
      it.e.label.classList.remove('am-off');
    }
  }

  function ringPill(st, T, cls, text, dy) {
    const doc = st.doc;
    const inv = 1 / st.scale;
    const g = mk(doc, 'g', cls, { transform: `translate(${fmt(T.x)} ${fmt(T.y)}) scale(${sc(inv)})` });
    g.append(mk(doc, 'circle', 'am-ring-halo', { r: 18 }), mk(doc, 'circle', 'am-ring-line am-ring-dash', { r: 18 }));
    if (text) {
      const w = pillWidth(st.doc, text, 14);
      const pill = mk(doc, 'g', 'am-pill', { transform: `translate(${fmt(-w / 2)} ${dy})` });
      pill.append(mk(doc, 'rect', 'am-label-bg', { width: w, height: LABEL_H, rx: 4 }));
      const t = mk(doc, 'text', 'am-label am-ink', { x: 7, y: 14 });
      t.textContent = text;
      pill.appendChild(t);
      g.appendChild(pill);
    }
    return g;
  }

  function drawFocus(st) {
    const f = st.focus;
    while (f.firstChild) f.removeChild(f.firstChild);
    const hl = st.hl;
    if (!hl || hl.mode !== 'action') return;
    const e = [...st.byKey.values()].find((x) => x.group.index === hl.selectedGroup);
    if (!e || !e.T) return;
    const doc = st.doc;
    const inv = 1 / st.scale;
    const typeClass = `am-${e.group.type}`;
    const wrap = mk(doc, 'g', `am-focus-wrap ${typeClass}`);
    const sel = mk(doc, 'g', 'am-sel-ring', { transform: `translate(${fmt(e.T.x)} ${fmt(e.T.y)}) scale(${sc(inv)})` });
    sel.append(mk(doc, 'circle', 'am-ring-halo', { r: 21 }), mk(doc, 'circle', 'am-ring-line', { r: 21 }));
    wrap.appendChild(sel);
    if (e.O && (e.item.type === 'move' || e.item.type === 'clone' || e.item.type === 'patrol')) {
      wrap.appendChild(ringPill(st, e.O, 'am-origin', e.item.type === 'patrol' ? 'Pursuit' : `From ${e.item.targetId || '?'}`, 22));
    }
    if (e.X) wrap.appendChild(ringPill(st, e.X, 'am-executor', `By ${e.item.executor.id}`, 22));
    f.appendChild(wrap);
  }

  function applyClasses(st) {
    const hl = highlight(st.model, st.opts.selection);
    st.hl = hl;
    const filter = st.opts.filter || 'all';
    for (const e of st.byKey.values()) {
      const gi = e.group.index;
      retarget(st, e);
      const selected = hl.selectedGroup === gi;
      const related = hl.mode !== 'none' && hl.groups.has(gi);
      const hidden = !selected && !isVisible(e.group, filter);
      e.hidden = hidden;
      const dim = hl.mode !== 'none' && !related;
      for (const node of [e.el, e.linkG]) {
        node.classList.toggle('am-hidden', hidden);
        node.classList.toggle('am-dim', dim);
        node.classList.toggle('am-related', related && !selected);
        node.classList.toggle('am-selected', selected);
      }
      // The label and the xN badge step back with their marker (still legible, see action-map.css).
      e.label.classList.toggle('am-dim', dim);
      e.hit.classList.toggle('selected', selected);
      e.hit.setAttribute('aria-pressed', selected ? 'true' : 'false');
    }
  }

  function refreshAll(st) {
    st.scale = scaleOf(st);
    for (const e of st.byKey.values()) positionEntry(st, e, st.scale);
    applyClasses(st);
    drawFocus(st);
    layoutAllLabels(st);
  }

  // opts: {project(point) -> {x,y} in map units, portraitFor(towerName) -> image src or '', handlers:{pointerdown(ev),
  // select(index), nudge(index, dx, dy)}, selection:{actionIndex, towerId}, filter, scale (screen px per map unit)}.
  // Reuses the DOM nodes of the previous call, so focus and an ongoing pointer capture survive a rebuild; the node that
  // carries the selected action stays with it when the group splits.
  function render(layer, model, opts) {
    const st = states.get(layer) || initState(layer);
    st.model = model;
    st.opts = Object.assign({}, st.opts, opts || {});
    const items = model.items;
    const prio = Number.isInteger((st.opts.selection || {}).actionIndex) ? st.opts.selection.actionIndex : -1;

    const oldByKey = st.byKey;
    const oldByRep = new Map();
    for (const e of oldByKey.values()) oldByRep.set(e.rep, e);
    const claimed = new Set();
    const claims = new Array(model.groups.length).fill(null);
    if (prio >= 0 && items[prio]) {
      const gi = items[prio].group;
      const e = oldByRep.get(prio);
      if (e && e.type === model.groups[gi].type) {
        claims[gi] = e;
        claimed.add(e);
      }
    }
    model.groups.forEach((g, gi) => {
      if (claims[gi]) return;
      const e = oldByKey.get(g.key);
      if (e && !claimed.has(e) && e.type === g.type) {
        claims[gi] = e;
        claimed.add(e);
      }
    });
    for (const e of oldByKey.values()) if (!claimed.has(e)) removeEntry(e);

    const next = new Map();
    st.entryOfIndex = new Array(items.length);
    model.groups.forEach((g, gi) => {
      const e = claims[gi] || createEntry(st, g);
      fillEntry(st, e, g);
      next.set(g.key, e);
      for (const i of g.indices) st.entryOfIndex[i] = e;
    });
    st.byKey = next;
    st.hover = -1;
    refreshAll(st);
    return st.entryOfIndex;
  }

  // Cheap call for zoom/pan/projection changes: opts may override scale and project.
  function updatePositions(layer, opts) {
    const st = states.get(layer);
    if (!st || !st.model) return;
    if (opts) st.opts = Object.assign({}, st.opts, opts);
    refreshAll(st);
  }

  // Cheap call for selection or filter changes (no rebuild).
  function applyState(layer, state) {
    const st = states.get(layer);
    if (!st || !st.model) return;
    st.opts = Object.assign({}, st.opts, state || {});
    applyClasses(st);
    drawFocus(st);
    layoutAllLabels(st);
  }

  function destroy(layer) {
    const st = states.get(layer);
    if (!st) return;
    if (st.rootG.parentNode) st.rootG.parentNode.removeChild(st.rootG);
    states.delete(layer);
  }

  return Object.freeze({
    FILTERS,
    HIT_RADIUS,
    buildModel,
    highlight,
    isVisible,
    visibleGroups,
    layerOf,
    shortName,
    describe,
    layoutLabels,
    arrowPoints,
    render,
    updatePositions,
    applyState,
    destroy,
  });
});
