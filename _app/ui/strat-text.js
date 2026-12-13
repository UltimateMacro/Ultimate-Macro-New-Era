(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.StrategyText = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // Pure text helpers. A .strat may mix CRLF and LF; nothing here normalizes line endings, so a line that was not
  // edited always comes back with exactly the bytes it had.

  function splitLines(text) {
    const source = String(text ?? '');
    const lines = [];
    const endings = [];
    let start = 0;
    for (;;) {
      const nl = source.indexOf('\n', start);
      if (nl < 0) {
        lines.push(source.slice(start));
        endings.push('');
        break;
      }
      if (nl > start && source[nl - 1] === '\r') {
        lines.push(source.slice(start, nl - 1));
        endings.push('\r\n');
      } else {
        lines.push(source.slice(start, nl));
        endings.push('\n');
      }
      start = nl + 1;
    }
    return { lines, endings };
  }

  function joinLines(parts) {
    let out = '';
    for (let i = 0; i < parts.lines.length; i += 1) out += parts.lines[i] + (parts.endings[i] || '');
    return out;
  }

  // Same rule as the host: CRLF anywhere means CRLF is the document newline (used for lines that did not exist).
  function detectNewline(text) {
    return String(text ?? '').includes('\r\n') ? '\r\n' : '\n';
  }

  // Where the placement of a line is. The host calls a line a placement when the macro's own expression finds the call in it
  // (ExecuteStep does not anchor it: "SpawnTower (1, 2, 1, a)", "[Steps] SpawnTower(...)" and "SellTower(a) SpawnTower(...)"
  // all run it), and also shows the ones the macro ignores when the whole step is a plain call with a negative coordinate.
  // Both are found here, in the part of the line before a comment (the macro cuts the step at ";").
  const MACRO_SPAWN = /(SpawnTower\s*\(\s*)(\d+)(\s*,\s*)(\d+)(\s*,\s*\d\s*,\s*.*?\s*\))/i;
  const PLAIN_SPAWN = /^(\s*(?:\[Steps\]\s*)?SpawnTower\s*\(\s*)(-?\d+)(\s*,\s*)(-?\d+)(.*)$/i;

  function spawnParts(line) {
    const cut = line.search(/\s*;/);
    const head = cut < 0 ? line : line.slice(0, cut);
    const tail = cut < 0 ? '' : line.slice(cut);
    let m = MACRO_SPAWN.exec(head);
    if (m) {
      const end = m.index + m[0].length;
      return { before: head.slice(0, m.index), pre: m[1], x: m[2], sep: m[3], y: m[4], after: m[5] + head.slice(end) + tail };
    }
    m = PLAIN_SPAWN.exec(head);
    if (m) return { before: '', pre: m[1], x: m[2], sep: m[3], y: m[4], after: m[5] + tail };
    return null;
  }

  // { line, matched }: matched is false when the line holds no placement this can move (the line comes back as it was).
  function rewriteSpawnTowerLineChecked(line, x, y) {
    const parts = spawnParts(line);
    if (!parts) return { line, matched: false };
    // Leave the line alone when the numbers did not change (keeps odd formatting such as 007 as is).
    if (Number(parts.x) === Number(x) && Number(parts.y) === Number(y)) return { line, matched: true };
    return { line: `${parts.before}${parts.pre}${x}${parts.sep}${y}${parts.after}`, matched: true };
  }

  function rewriteSpawnTowerLine(line, x, y) {
    return rewriteSpawnTowerLineChecked(line, x, y).line;
  }

  // Applies tower moves (and optional spatial-action rewrites) to the original text, and says which placements it could not
  // rewrite: { text, unmatched: [{ lineNo, reason }] } with reason "line_out_of_range" or "no_spawn_call" (the line has no
  // SpawnTower call to move). A caller that moved a tower and finds it in `unmatched` must tell the user the text did not change.
  // Only the lines that changed are touched; every line ending stays as it was.
  function renderStrategyTextReport(text, placements, actions, rewriteAction) {
    const parts = splitLines(text);
    const lines = parts.lines;
    const unmatched = [];
    for (const placement of placements || []) {
      const index = Number(placement.lineNo) - 1;
      if (!Number.isInteger(index) || index < 0 || index >= lines.length) {
        unmatched.push({ lineNo: placement.lineNo, reason: 'line_out_of_range' });
        continue;
      }
      const rewritten = rewriteSpawnTowerLineChecked(lines[index], placement.x, placement.y);
      if (!rewritten.matched) unmatched.push({ lineNo: placement.lineNo, reason: 'no_spawn_call' });
      lines[index] = rewritten.line;
    }
    if (typeof rewriteAction === 'function') {
      for (const action of actions || []) {
        const index = Number(action.lineNo) - 1;
        if (!Number.isInteger(index) || index < 0 || index >= lines.length) continue;
        lines[index] = rewriteAction(lines[index], action);
      }
    }
    return { text: joinLines(parts), unmatched };
  }

  function renderStrategyText(text, placements, actions, rewriteAction) {
    return renderStrategyTextReport(text, placements, actions, rewriteAction).text;
  }

  // Work budget (diagonal steps + snake steps) of the line diff. 250k lines with a couple of edits need a few thousand;
  // a completely different 5 MB document would need billions, so it stops here and falls back to pairing by position.
  const DIFF_STEP_BUDGET = 3000000;
  const DIFF_MAX_D = 3000;

  // Myers O(ND) diff over two arrays of lines. Returns the matched pairs [indexInA, indexInB] in order, or null when the
  // budget is exhausted (the caller then pairs lines by position).
  function matchLines(a, b) {
    const n = a.length;
    const m = b.length;
    if (n === 0 || m === 0) return [];
    const dMax = Math.min(n + m, DIFF_MAX_D);
    const offset = dMax + 1;
    const v = new Int32Array(2 * dMax + 3);
    const trace = [];
    let steps = 0;
    for (let d = 0; d <= dMax; d += 1) {
      trace.push(v.slice(offset - d - 1, offset + d + 2));
      for (let k = -d; k <= d; k += 2) {
        let x;
        if (k === -d || (k !== d && v[offset + k - 1] < v[offset + k + 1])) x = v[offset + k + 1];
        else x = v[offset + k - 1] + 1;
        let y = x - k;
        while (x < n && y < m && a[x] === b[y]) {
          x += 1;
          y += 1;
          steps += 1;
        }
        v[offset + k] = x;
        steps += 1;
        if (x >= n && y >= m) return backtrack(trace, n, m, d);
      }
      if (steps > DIFF_STEP_BUDGET) return null;
    }
    return null;
  }

  function backtrack(trace, n, m, dEnd) {
    const matches = [];
    let x = n;
    let y = m;
    for (let d = dEnd; d >= 1; d -= 1) {
      const vd = trace[d];
      const at = (k) => vd[k + d + 1];
      const k = x - y;
      const prevK = k === -d || (k !== d && at(k - 1) < at(k + 1)) ? k + 1 : k - 1;
      const prevX = at(prevK);
      const prevY = prevX - prevK;
      while (x > prevX && y > prevY) {
        x -= 1;
        y -= 1;
        matches.push([x, y]);
      }
      x = prevX;
      y = prevY;
    }
    while (x > 0 && y > 0) {
      x -= 1;
      y -= 1;
      matches.push([x, y]);
    }
    return matches.reverse();
  }

  // The lines as a textarea shows them: a loose CR (not followed by LF) is a line break there, and keeps its byte as the
  // line's ending, so an untouched line still comes back as it was. (The host drops every CR, so it never rejects these.)
  function splitDisplayLines(text) {
    const source = String(text ?? '');
    const lines = [];
    const endings = [];
    const rule = /\r\n|\r|\n/g;
    let start = 0;
    let match;
    while ((match = rule.exec(source))) {
      lines.push(source.slice(start, match.index));
      endings.push(match[0]);
      start = match.index + match[0].length;
    }
    lines.push(source.slice(start));
    endings.push('');
    return { lines, endings };
  }

  // A textarea loses every CR. Rebuilds the text from the edited value: lines shared with the base text (common
  // prefix and suffix, then a bounded line diff of what is left in the middle) keep their original ending exactly;
  // a changed line keeps the ending of the base line it replaces and lines that did not exist use `newline`.
  function mergeCodeEdit(baseText, editedValue, newline) {
    const eol = newline === '\n' ? '\n' : '\r\n';
    const base = splitDisplayLines(baseText);
    const edited = String(editedValue ?? '').split(/\r\n|\r|\n/);
    const n = base.lines.length;
    const m = edited.length;
    const limit = Math.min(n, m);

    let prefix = 0;
    while (prefix < limit - 1 && base.lines[prefix] === edited[prefix]) prefix += 1;
    let suffix = 0;
    while (suffix < limit - prefix && base.lines[n - 1 - suffix] === edited[m - 1 - suffix]) suffix += 1;

    // ending[i] for each edited line: undefined = not decided yet
    const ending = new Array(m);
    const fromBase = (j) => base.endings[j] || eol;
    for (let i = 0; i < prefix; i += 1) ending[i] = base.endings[i];
    for (let i = 0; i < suffix; i += 1) ending[m - 1 - i] = base.endings[n - 1 - i];

    const bMid = base.lines.slice(prefix, n - suffix);
    const eMid = edited.slice(prefix, m - suffix);
    const matches = matchLines(bMid, eMid);
    // Gaps between matches: the k-th unmatched edited line takes the ending of the k-th unmatched base line of the same
    // gap (a changed line keeps its ending); the rest are new lines. Without a diff the whole middle is one gap.
    const pairs = matches || [];
    let bi = 0;
    let ei = 0;
    const flushGap = (bEnd, eEnd) => {
      for (let k = 0; ei + k < eEnd; k += 1) {
        const i = prefix + ei + k;
        ending[i] = bi + k < bEnd ? fromBase(prefix + bi + k) : eol;
      }
    };
    for (const [ma, mb] of pairs) {
      flushGap(ma, mb);
      ending[prefix + mb] = fromBase(prefix + ma);
      bi = ma + 1;
      ei = mb + 1;
    }
    flushGap(bMid.length, eMid.length);

    let out = '';
    for (let i = 0; i < m; i += 1) out += edited[i] + (i === m - 1 ? '' : ending[i] || eol);
    return out;
  }

  // Dirty means "differs from what was last loaded or saved" (or raw code edits are pending), so undoing a move can
  // never hide an applied code edit that was not saved.
  function hasUnsavedChanges(savedText, currentText, rawEdited) {
    return Boolean(rawEdited) || String(savedText ?? '') !== String(currentText ?? '');
  }

  return Object.freeze({
    splitLines,
    joinLines,
    detectNewline,
    rewriteSpawnTowerLine,
    rewriteSpawnTowerLineChecked,
    renderStrategyText,
    renderStrategyTextReport,
    mergeCodeEdit,
    hasUnsavedChanges,
  });
});
