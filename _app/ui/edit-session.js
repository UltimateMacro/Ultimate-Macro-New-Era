(function (root, factory) {
  const api = factory(root);
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.EditSession = api;
})(typeof window !== 'undefined' ? window : globalThis, function (root) {
  'use strict';

  // Serializes every structural change of the open document (step operations, undo, redo) and keeps one history of
  // full texts. No DOM. The host re-reads each new text (parse) before it is installed, so an operation must start from
  // the text that is on screen when it starts, never from the one that was there when it was requested.
  // Line numbers in an operation belong to the text the user saw when the operation was requested. Every change the
  // session installs or records is kept as { before, after, map }, so a queued operation can follow its lines through
  // the changes that landed in between instead of hitting whatever sits on that line number now. `map` is the lineMap of
  // StepModel.apply (map[n] = where line n is now, 0 = gone), SAME when no line moved, or null when only the texts can tell.

  const MERGE_WINDOW_MS = 800;
  const LOG_LIMIT = 1000;
  const DISCARDED = Object.freeze({ ok: false, error: 'The document changed; the edit was discarded.', discarded: true });
  const STALE_MESSAGE = 'That step changed while the previous edit was being applied. Try again.';

  const SAME = 'same';

  // The lines of splitLines in strat-text.js: a loose CR does not end one.
  const linesOf = (text) => String(text).split(/\r?\n/);

  // Where line `n` (1-based) of `before` is in `after`; null when it vanished or cannot be told apart.
  // Outside the changed zone it is exact; inside, only a content that is unique in both zones is followed. Next to equal
  // lines the zone has no single place (which of two twins was removed?): to keep a selection any of them will do, but an
  // operation would hit the wrong one, so with `strict` the zone takes in every place it could have.
  function translateLine(n, before, after, strict) {
    const a = linesOf(before);
    const b = linesOf(after);
    const max = Math.min(a.length, b.length);
    let p = 0;
    while (p < max && a[p] === b[p]) p += 1;
    let same = 0;
    while (same < max && a[a.length - 1 - same] === b[b.length - 1 - same]) same += 1;
    const top = strict && a.length !== b.length ? Math.min(p, max - same) : p;
    const s = Math.min(same, max - p);
    if (n <= top) return n;
    if (n > a.length - s) return n + (b.length - a.length);
    const content = a[n - 1];
    const oldZone = a.slice(top, a.length - s);
    const newZone = b.slice(top, b.length - s);
    const inOld = oldZone.filter((x) => x === content).length;
    const idx = newZone.indexOf(content);
    if (inOld !== 1 || idx < 0 || newZone.indexOf(content, idx + 1) >= 0) return null;
    return top + idx + 1;
  }

  // A change that brings no map (a drag, the arrows, X and Y) rewrites lines in their place when their number is the same.
  // Code typed by hand can also swap them: a changed line that shows up at another place means there is no such map.
  // Typed code ('code') never rewrites a line "in place": a changed line may be another step, so it has no place (0) and
  // only the equal lines keep theirs.
  function mapOfTexts(before, after, label) {
    const a = linesOf(before);
    const b = linesOf(after);
    if (a.length !== b.length) return null;
    const at = a.map((_, i) => i).filter((i) => a[i] !== b[i]);
    const old = new Set(at.map((i) => a[i]));
    if (at.some((i) => old.has(b[i]))) return null;
    return label === 'code' && at.length ? [0].concat(a.map((x, i) => (x === b[i] ? i + 1 : 0))) : SAME;
  }
  const checkedMap = (map, before) => (Array.isArray(map) && map.length === linesOf(before).length + 1 ? map : null);
  function inverseMap(map, after) {
    if (!Array.isArray(map)) return map;
    const out = new Array(linesOf(after).length + 1).fill(0);
    for (let n = 1; n < map.length; n += 1) if (map[n]) out[map[n]] = n;
    return out;
  }
  function joinMaps(first, second) {
    if (first === SAME || !second) return second;
    if (second === SAME || !first) return first;
    return first.map((n) => (n ? second[n] : 0));
  }
  function lineAfter(n, change) {
    if (change.map === SAME) return n;
    return change.map ? change.map[n] || null : translateLine(n, change.before, change.after, true);
  }

  const isLine = (v) => Number.isInteger(v) && v > 0;

  // Applies one change to the line numbers of an operation. `after: 0`, `before: null` and absent fields stay.
  function translateOp(op, change) {
    const out = Object.assign({}, op);
    const one = (v) => (isLine(v) ? lineAfter(v, change) : v);
    let ok = true;
    if (Array.isArray(op.lines)) {
      const mapped = op.lines.map(one);
      if (op.type === 'setUpgradeCount') {
        // A group keeps the lines that survive: the others were folded into it or dropped by an earlier change.
        const kept = mapped.filter((v) => v !== null);
        if (kept.length === 0) ok = false;
        out.lines = kept;
      } else {
        if (mapped.some((v) => v === null)) ok = false;
        out.lines = mapped;
      }
    }
    for (const key of ['line', 'after', 'before']) {
      if (hasOwn(op, key) && isLine(op[key])) {
        const v = one(op[key]);
        if (v === null) ok = false;
        out[key] = v;
      }
    }
    return ok ? out : null;
  }
  const hasOwn = (o, k) => Object.prototype.hasOwnProperty.call(o, k);

  function create(opts) {
    const o = opts || {};
    const limit = o.limit > 0 ? o.limit : 200;
    const now = typeof o.now === 'function' ? o.now : () => Date.now();
    const noop = () => {};

    let undoStack = [];
    let redoStack = [];
    let histDoc = o.getDocId();
    let generation = 0;
    let tail = Promise.resolve();
    let count = 0;
    let idleWaiters = [];
    // Every text change since the document opened, oldest first; logStart is the absolute index of log[0].
    let log = [];
    let logStart = 0;

    const changed = () => { try { (o.onChange || noop)(); } catch (_) { /* a listener must not break the queue */ } };
    const fail = (message, code) => {
      try { (o.onError || noop)(message, code); } catch (_) { /* same */ }
      return { ok: false, error: message, code };
    };
    const logEnd = () => logStart + log.length;
    const dropLog = () => { logStart += log.length; log = []; };
    function logChange(before, after, map) {
      if (before === after) return;
      log.push({ before, after, map });
      const extra = log.length - LOG_LIMIT;
      if (extra > 0) { log.splice(0, extra); logStart += extra; }
    }
    // Position in the log of a text that was on screen: after the change that produced it. null = not there.
    function locate(text) {
      for (let i = log.length - 1; i >= 0; i -= 1) {
        if (log[i].after === text) return logStart + i + 1;
        if (log[i].before === text) return logStart + i;
      }
      return null;
    }

    function stepModel() {
      if (o.stepModel) return o.stepModel;
      if (root && root.StepModel) return root.StepModel;
      try { return require('./step-model.js'); } catch (_) { return null; }
    }
    // Levels bought by exactly these lines (the group the user saw, followed to this text); null when one is not an upgrade.
    function countOver(text, lines) {
      try {
        if (typeof o.countOf === 'function') return o.countOf(text, lines[0]);
        const sm = stepModel();
        if (!sm) return null;
        const want = new Set(lines);
        let sum = 0;
        let seen = 0;
        for (const s of sm.parse(text).steps) {
          if (s.kind !== 'upgrade') continue;
          s.lines.forEach((n, i) => { if (want.has(n)) { sum += s.amounts[i]; seen += 1; } });
        }
        return seen === want.size ? sum : null;
      } catch (_) { return null; }
    }

    // A new document starts with a clean history: entries of the old one would restore the wrong text.
    function syncDoc() {
      const id = o.getDocId();
      if (id !== histDoc) {
        histDoc = id;
        undoStack = [];
        redoStack = [];
        dropLog();
        changed();
      }
      return id;
    }

    function enqueue(fn) {
      const docId = syncDoc();
      const gen = generation;
      const stale = () => gen !== generation || docId !== o.getDocId();
      count += 1;
      const p = tail.then(async () => {
        try {
          if (stale()) return DISCARDED;
          return await fn(docId, stale);
        } catch (err) {
          return fail(`Could not apply the edit: ${err && err.message ? err.message : err}`, 'exception');
        } finally {
          count -= 1;
          if (count === 0) { const w = idleWaiters; idleWaiters = []; w.forEach((f) => f()); }
        }
      });
      tail = p;
      return p;
    }

    async function readDoc(text, docId) {
      try {
        const res = await o.parse(text, docId);
        if (!res || res.ok === false || !res.doc) return { error: (res && res.error) || 'The host could not read the text.', code: res && res.code };
        return { doc: res.doc };
      } catch (err) {
        return { error: err && err.message ? err.message : String(err), code: 'parse_failed' };
      }
    }

    function push(entry) {
      undoStack.push(entry);
      if (undoStack.length > limit) undoStack.splice(0, undoStack.length - limit);
      redoStack = [];
    }

    // Follows `op` (lines of text `from`, which sits at log position `pos`) to the current text. null = stale.
    function follow(op, from, pos, current) {
      if (from === current) return op;
      if (pos === null || pos < logStart) return null;
      const changes = log.slice(pos - logStart);
      let text = from;
      let cur = op;
      for (const ch of changes) {
        if (ch.before !== text) return null;
        cur = translateOp(cur, ch);
        if (!cur) return null;
        text = ch.after;
      }
      return text === current ? pastNewUpgrades(op, withNewUpgrades(op, cur, from, current, changes), from, current, changes) : null;
    }

    // `after` the last line of a group goes behind the whole group as it is now: upgrades a queued + added to it come first.
    function pastNewUpgrades(asked, op, from, current, changes) {
      const sm = stepModel();
      if (!sm || !isLine(asked.after) || !isLine(op.after) || changes.some((ch) => !ch.map)) return op;
      const groups = (text) => sm.parse(text).steps.filter((s) => s.kind === 'upgrade');
      if (!groups(from).some((g) => g.lines[g.lines.length - 1] === asked.after)) return op;
      const now = (n) => changes.reduce((line, ch) => line && lineAfter(line, ch), n);
      const old = new Set(linesOf(from).map((_, i) => now(i + 1)));
      const g = groups(current).find((x) => x.lines.includes(op.after));
      if (!g) return op;
      let n = op.after;
      while (g.lines.includes(n + 1) && !old.has(n + 1)) n += 1;
      return n === op.after ? op : Object.assign({}, op, { after: n });
    }

    // An upgrade added by an edit that was still waiting (a fast +) is part of the group it was added to: what was asked for
    // the whole group takes it too, or it would stay behind on its own. `asked` is the operation in `from`, `op` in `current`.
    function withNewUpgrades(asked, op, from, current, changes) {
      const sm = stepModel();
      if (!sm || !Array.isArray(op.lines) || changes.some((ch) => !ch.map)) return op;
      const groups = (text) => sm.parse(text).steps.filter((s) => s.kind === 'upgrade').map((s) => s.lines);
      const now = (n) => changes.reduce((line, ch) => line && lineAfter(line, ch), n);
      const mine = new Set(groups(from).filter((g) => g.every((n) => asked.lines.includes(n))).flat().map(now));
      if (!mine.size) return op;
      const old = new Set(linesOf(from).map((_, i) => now(i + 1)));
      const lines = new Set(op.lines);
      for (const group of groups(current)) {
        let own = false;
        for (const n of group) {
          if (old.has(n)) own = mine.has(n);
          else if (own) lines.add(n);
        }
      }
      return Object.assign({}, op, { lines: [...lines].sort((a, b) => a - b) });
    }

    // runOpts.basis: the text the line numbers of `op` belong to (default: the one on screen).
    function run(op, runOpts) {
      syncDoc();
      const current = o.getText();
      const basis = runOpts && typeof runOpts.basis === 'string' ? runOpts.basis : current;
      let pos = basis === current ? logEnd() : locate(basis);
      // A count stepped from the painted group is relative to that group: five fast + presses add five. One that was typed
      // (op.exact) is the final number, and so is 0: none is left.
      let delta = null;
      if (op && op.type === 'setUpgradeCount' && !op.exact && Number(op.count) !== 0 && Array.isArray(op.lines) && op.lines.length) {
        const c0 = countOver(basis, op.lines);
        if (c0 !== null && Number.isInteger(Number(op.count))) delta = Number(op.count) - c0;
      }
      return enqueue(async (docId, stale) => {
        const t0 = o.getText();
        const end0 = logEnd();
        let flushed = false;
        try { flushed = (await o.flush()) !== false; } catch (_) { flushed = false; }
        if (stale()) return DISCARDED;
        // What the flush applied is a change like any other: the part it did not record itself is recorded here.
        record({ before: logEnd() > end0 ? log[log.length - 1].after : t0, after: o.getText(), label: 'code' });
        if (!flushed) return fail('Apply the code changes first.', 'flush_failed');
        // An edit sent from inside install() is older than the log entry of its own text.
        if (pos === null) pos = locate(basis);
        let from = basis;
        let followed = op;
        // One retry: a map drag (record) may land while the host is reading.
        for (let attempt = 0; attempt < 2; attempt += 1) {
          const before = o.getText();
          const readPos = logEnd();
          followed = follow(followed, from, pos, before);
          if (!followed) return fail(STALE_MESSAGE, 'stale_line');
          let mine = followed;
          if (op && op.type === 'setUpgradeCount' && before !== basis) {
            // Only the lines the user saw (and what a queued + added to them): a neighbor that became adjacent is not theirs.
            mine = Object.assign({}, mine, { only: mine.lines });
            const cur = delta !== null ? countOver(before, mine.lines) : null;
            if (cur !== null) mine = Object.assign({}, mine, { count: Math.max(1, cur + delta) });
          }
          const r = o.applyOp(before, mine) || {};
          if (r.error) return fail(r.error, 'op_error');
          if (typeof r.text !== 'string' || r.text === before) return { ok: true, changed: false };
          const read = await readDoc(r.text, docId);
          if (stale()) return DISCARDED;
          if (read.error) return fail(read.error, read.code);
          if (o.getText() !== before) {
            if (attempt === 0) { from = before; pos = readPos; continue; }
            return fail('The text changed while the edit was being applied. Try again.', 'text_changed');
          }
          o.install(read.doc, { text: r.text, focusLine: r.focusLine, reason: 'op' });
          const map = checkedMap(r.lineMap, before);
          logChange(before, r.text, map);
          push({ before, after: r.text, map, focusLine: r.focusLine, label: op && op.type, time: now() });
          changed();
          return { ok: true, changed: true };
        }
        return fail('The text changed while the edit was being applied. Try again.', 'text_changed');
      });
    }

    function step(dir) {
      const undoing = dir === 'undo';
      const stack = () => (undoing ? undoStack : redoStack);
      const last = () => stack()[stack().length - 1];
      return enqueue(async (docId, stale) => {
        const entry = last();
        if (!entry) return { ok: false, empty: true };
        const expected = undoing ? entry.after : entry.before;
        const target = undoing ? entry.before : entry.after;
        const mismatch = () => fail(`The text changed outside the history; cannot ${dir}.`, 'history_mismatch');
        if (o.getText() !== expected) return mismatch();
        const read = await readDoc(target, docId);
        if (stale()) return DISCARDED;
        if (read.error) return fail(read.error, read.code);
        // The same text is not enough: two changes can go and come back while the host reads.
        if (o.getText() !== expected || last() !== entry) return mismatch();
        o.install(read.doc, { text: target, focusLine: entry.focusLine, reason: dir });
        logChange(expected, target, undoing ? inverseMap(entry.map, entry.after) : entry.map);
        stack().pop();
        (undoing ? redoStack : undoStack).push(entry);
        changed();
        return { ok: true };
      });
    }

    function record(entry) {
      syncDoc();
      const e = entry || {};
      if (typeof e.before !== 'string' || typeof e.after !== 'string' || e.before === e.after) return false;
      const map = checkedMap(e.map, e.before) || mapOfTexts(e.before, e.after, e.label);
      logChange(e.before, e.after, map);
      const t = now();
      const last = undoStack[undoStack.length - 1];
      if (e.mergeKey && last && last.mergeKey === e.mergeKey && last.after === e.before && t - last.time < MERGE_WINDOW_MS) {
        last.after = e.after;
        last.map = joinMaps(last.map, map);
        last.focusLine = e.focusLine;
        last.time = t;
        redoStack = [];
        if (last.before === last.after) undoStack.pop();
      } else {
        push({ before: e.before, after: e.after, map, focusLine: e.focusLine, label: e.label, mergeKey: e.mergeKey, time: t });
      }
      changed();
      return true;
    }

    // Where line `line` of the text `basis` is now, or null when it is gone or the history cannot say for sure. Only exact
    // maps count (never the guess from texts), and a text that came back more than once must give the same answer each time.
    function followLine(line, basis) {
      return place(line, basis).line;
    }

    // The same for the line a new step goes after: behind the upgrades that were added to its group meanwhile.
    function followAfter(line, basis) {
      const at = place(line, basis);
      return at.changes ? pastNewUpgrades({ after: line }, { after: at.line }, basis, o.getText(), at.changes).after : at.line;
    }

    // { line, changes: the ones in between, when there are }
    function place(line, basis) {
      syncDoc();
      const nowhere = { line: null };
      const current = o.getText();
      if (typeof basis !== 'string' || !isLine(line) || line > linesOf(basis).length) return nowhere;
      if (basis === current) return { line };
      const starts = new Set();
      log.forEach((ch, i) => {
        if (ch.after === basis) starts.add(logStart + i + 1);
        if (ch.before === basis) starts.add(logStart + i);
      });
      let found = nowhere;
      for (const pos of starts) {
        let n = line;
        let text = basis;
        const changes = log.slice(pos - logStart);
        for (const ch of changes) {
          if (n === null || ch.before !== text || !ch.map) { n = null; break; }
          n = lineAfter(n, ch);
          text = ch.after;
        }
        if (text !== current || n === null) return nowhere;
        if (found !== nowhere && found.line !== n) return nowhere;
        found = { line: n, changes };
      }
      return found;
    }

    return {
      run,
      record,
      followLine,
      followAfter,
      undo: () => step('undo').then((r) => r.ok === true),
      redo: () => step('redo').then((r) => r.ok === true),
      // The whole outcome, so the caller can tell a refusal from an empty history.
      undoResult: () => step('undo'),
      redoResult: () => step('redo'),
      canUndo: () => { syncDoc(); return undoStack.length > 0; },
      canRedo: () => { syncDoc(); return redoStack.length > 0; },
      pending: () => count,
      idle: () => (count === 0 ? Promise.resolve() : new Promise((resolve) => idleWaiters.push(resolve))),
      reset() {
        generation += 1;
        undoStack = [];
        redoStack = [];
        histDoc = o.getDocId();
        dropLog();
        changed();
      },
    };
  }

  return Object.freeze({ create, translateLine });
});
