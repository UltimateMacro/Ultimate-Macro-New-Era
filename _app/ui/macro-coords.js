(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.MacroCoords = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // JavaScript twin of lib\MacroCameraCoords.ahk: the coordinate and movement rules of Ultimate Macro. Pure functions.
  // Both sides are tested against the same vector file (tests\support\macro-coords-vectors.txt), which comes from
  // running the macro's real sX / sY / ScaleX / ScaleY and the real movement block of LoadStrategyFile.
  //
  // A strategy without width / height is 1920x1090. A height of 1090 means "window height": the window border comes
  // off and the scale is 1009.

  const CLICK_BASE_W = 1920;
  const CLICK_BASE_H = 1009;

  // AutoHotkey's Round(): halves go away from zero (Math.round sends -2.5 to -2).
  function roundHalfAway(value) {
    const r = value < 0 ? -Math.round(-value) : Math.round(value);
    return r === 0 ? 0 : r;
  }

  // IsNumber() / Integer() as AutoHotkey v2 answers them for the text of a setting.
  const NUMBER = /^[ \t]*([+-]?)(?:(0[xX][0-9a-fA-F]+)|((?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?))[ \t]*$/;

  function ahkIsNumber(text) {
    return NUMBER.test(String(text ?? ''));
  }

  function ahkInteger(text) {
    const m = NUMBER.exec(String(text ?? ''));
    if (!m) return NaN;
    const sign = m[1] === '-' ? -1 : 1;
    const value = m[2] ? parseInt(m[2].slice(2), 16) : Math.trunc(Number(m[3]));
    const out = sign * value;
    return out === 0 ? 0 : out;
  }

  function normalizeSize(width, height) {
    const out = { width: 1920, height: 1090, defaultedWidth: true, defaultedHeight: true, invalid: false };
    const w = String(width ?? '').trim();
    const h = String(height ?? '').trim();
    if (w !== '') {
      if (ahkIsNumber(w)) {
        out.width = ahkInteger(w);
        out.defaultedWidth = false;
      } else out.invalid = true;
    }
    if (h !== '') {
      if (ahkIsNumber(h)) {
        out.height = ahkInteger(h);
        out.defaultedHeight = false;
      } else out.invalid = true;
    }
    return out;
  }

  // sX / sY of the macro. W, H = strategy size; cw, ch = client size; bx, by = window border.
  function stratToClientX(baseX, W, H, cw, bx) {
    if (W === 0) return baseX;
    let x = baseX;
    if (W === 1920 && H === 1090) x = x - (bx || 0);
    return roundHalfAway(x * (cw / W));
  }

  function stratToClientY(baseY, H, ch, by) {
    if (H === 0) return baseY;
    let y = baseY;
    let height = H;
    if (H === 1090) {
      y = y - (by || 0);
      height = 1009;
    }
    return roundHalfAway(y * (ch / height));
  }

  function stratToClient(x, y, W, H, cw, ch, bx = 0, by = 0) {
    return { x: stratToClientX(x, W, H, cw, bx), y: stratToClientY(y, H, ch, by) };
  }

  // The inverse (lib\BatchB.ahk, UpdateStrategyAfterRetry).
  function clientToStrat(px, py, W, H, cw, ch, bx = 0, by = 0) {
    let x = W ? roundHalfAway((px * W) / cw) : px;
    let y = H ? roundHalfAway((py * (H === 1090 ? 1009 : H)) / ch) : py;
    if (H === 1090) {
      if (W === 1920) x += bx;
      y += by;
    }
    return { x, y };
  }

  // scaled: SpawnTower, PursuitPatrol, EnforcerReposition. raw: CloneTower, BrawlerReposition (the macro does not scale
  // them). click: Click, fixed 1920x1009 base. none: no coordinates.
  function commandRule(command) {
    switch (String(command ?? '').trim().toLowerCase()) {
      case 'spawntower':
      case 'pursuitpatrol':
      case 'useability':
      case 'enforcerreposition':
        return { mode: 'scaled' };
      case 'clonetower':
      case 'brawlerreposition':
        return { mode: 'raw' };
      case 'click':
        return { mode: 'click', baseW: CLICK_BASE_W, baseH: CLICK_BASE_H };
      default:
        return { mode: 'none' };
    }
  }

  function commandToClient(command, x, y, W, H, cw, ch, bx = 0, by = 0) {
    const rule = commandRule(command);
    if (rule.mode === 'scaled') {
      const at = stratToClient(x, y, W, H, cw, ch, bx, by);
      return { x: at.x, y: at.y, mode: 'scaled' };
    }
    if (rule.mode === 'raw') return { x, y, mode: 'raw' };
    if (rule.mode === 'click') return { x: roundHalfAway(x * (cw / rule.baseW)), y: roundHalfAway(y * (ch / rule.baseH)), mode: 'click' };
    throw new Error(`${command} has no coordinates`);
  }

  // The client size a strategy was recorded for (1090 means a 1009 client). free: a size of 0 means "unscaled".
  function referenceClient(W, H) {
    // sY turns 1090 into 1009 whatever the width is, so each axis is read on its own.
    const height = H === 1090 ? 1009 : H;
    if (W === 0 || H === 0) return { width: W, height, free: true };
    return { width: W, height, free: false };
  }

  function rawMismatch(W, H, cw, ch) {
    const ref = referenceClient(W, H);
    const out = { displaced: false, expectedW: ref.width, expectedH: ref.height, clientW: cw, clientH: ch, reason: '' };
    if (ref.free) return out;
    if (cw !== ref.width || ch !== ref.height) {
      out.displaced = true;
      out.reason =
        `This strategy was made for a ${ref.width}x${ref.height} client but Roblox is ${cw}x${ch}; ` +
        'the macro uses these coordinates as they are, so they land displaced.';
    }
    return out;
  }

  function rawOffset(x, y, W, H, cw, ch, bx = 0, by = 0) {
    const at = stratToClient(x, y, W, H, cw, ch, bx, by);
    return { dx: x - at.x, dy: y - at.y };
  }

  // IniRead on a text: same answers as IniRead on a file (see MacroCameraIniRead in lib\MacroCameraCoords.ahk).
  function readIni(text, section, key, fallback = '') {
    const wantSection = String(section).trim().toLowerCase();
    const wantKey = String(key).trim().toLowerCase();
    let inside = false;
    let seen = false;
    for (const rawLine of String(text ?? '').split('\n')) {
      const line = rawLine.replace(/\r$/, '').trim();
      if (line === '') continue;
      if (line[0] === '[') {
        const close = line.indexOf(']');
        if (close > 0) {
          const name = line.slice(1, close).trim().toLowerCase();
          if (inside) return fallback;
          if (name === wantSection && !seen) {
            inside = true;
            seen = true;
          }
          continue;
        }
      }
      if (!inside || line[0] === ';') continue;
      const eq = line.indexOf('=');
      if (eq < 1) continue;
      if (line.slice(0, eq).trim().toLowerCase() !== wantKey) continue;
      let value = line.slice(eq + 1).trim();
      if (value.length >= 2 && (value[0] === '"' || value[0] === "'") && value[value.length - 1] === value[0]) value = value.slice(1, -1);
      return value;
    }
    return fallback;
  }

  function moveKeyOf(enabled, direction, duration) {
    if (!enabled) return 'nomove';
    return `${String(direction).toUpperCase()}${duration}`.replace(/[^A-Za-z0-9-]/g, '');
  }

  // LoadStrategyFile's parse of the initial movement. Returns { enabled, direction, duration, moveKey }.
  function parseMove(enabled, dir, dur, moveDown = 'false') {
    const e = String(enabled ?? '').trim();
    const d = String(dir ?? '').trim();
    const t = String(dur ?? '').trim();
    const down = String(moveDown ?? '').trim();
    let on;
    let direction;
    let duration;
    if (e !== '') {
      const lower = e.toLowerCase();
      on = lower === 'true' || lower === '1';
      direction = d !== '' && ['w', 'a', 's', 'd'].includes(d.toLowerCase()) && d.length === 1 ? d : 'W';
      duration = ahkIsNumber(t) ? ahkInteger(t) : 750;
    } else if (down.toLowerCase() === 'true') {
      on = true;
      direction = 'S';
      duration = 750;
    } else {
      on = false;
      direction = 'W';
      duration = 750;
    }
    return { enabled: on, direction, duration, moveKey: moveKeyOf(on, direction, duration) };
  }

  function moveFromText(stratText) {
    return parseMove(
      readIni(stratText, 'Settings', 'moveEnabled', ''),
      readIni(stratText, 'Settings', 'moveDirection', ''),
      readIni(stratText, 'Settings', 'moveDuration', ''),
      readIni(stratText, 'Settings', 'moveDown', 'false'),
    );
  }

  function sizeFromText(stratText) {
    return normalizeSize(readIni(stratText, 'DO NOT EDIT', 'width', ''), readIni(stratText, 'DO NOT EDIT', 'height', ''));
  }

  // ---- the editor's canvas (UI only, no AutoHotkey twin) ----
  // The canvas is the reference client of the strategy: W x (H == 1090 ? 1009 : H). A size of 0 is unscaled, so it shows
  // on the default 1920x1009 canvas. Markers use toCanvas and every drag or typed edit goes back through fromCanvas, so
  // the same macro rules apply in both directions. Raw and click points keep their fraction on the canvas: the only
  // rounding is the one that produces the file's integers (fromCanvas), so file -> canvas -> file is exact. opts { clientW, clientH } is the client of the image (raw commands).
  // Each axis follows its own dimension, as sX and sY do: 0 (or no number) on one axis does not touch the other.
  function canvasSize(W, H) {
    const ref = referenceClient(W, H);
    return { width: ref.width > 0 ? ref.width : CLICK_BASE_W, height: ref.height > 0 ? ref.height : CLICK_BASE_H };
  }

  // boundsFor(command, width, height, bx = 0, by = 0, opts = null) -> { minX, minY, maxX, maxY } | null
  // The limits of a point of `command` in the numbers of the strategy file, for a strategy of width x height (bx, by = window
  // border, opts { clientW, clientH } = client of the image). They are the corners of the canvas through fromCanvas, so:
  //   Click -> 1920x1009 whatever the strategy says; CloneTower / BrawlerReposition -> the unscaled client of the image
  //   (the canvas size without opts); the scaled commands -> the strategy (height 1090 adds the border, as the file does).
  // A dimension of 0 takes the default canvas size of that axis (1920 / 1009): it never clips to 0. null: no coordinates.
  function boundsFor(command, width, height, bx = 0, by = 0, opts = null) {
    if (commandRule(command).mode === 'none') return null;
    const W = Number(width);
    const H = Number(height);
    const size = canvasSize(W, H);
    const a = fromCanvas(command, 0, 0, W, H, bx, by, opts);
    // The max is the last valid pixel, not the width or the height. Raw and click numbers are pixels of their own grid
    // (the client of the image, the 1920x1009 base): the canvas edge would round up onto a pixel that is not there.
    const rule = commandRule(command);
    let last;
    if (rule.mode === 'raw') {
      const img = imageClient(size, opts);
      last = { x: img.w - 1, y: img.h - 1 };
    } else if (rule.mode === 'click') last = { x: rule.baseW - 1, y: rule.baseH - 1 };
    else last = fromCanvas(command, size.width - 1, size.height - 1, W, H, bx, by, opts);
    return { minX: Math.min(a.x, last.x), minY: Math.min(a.y, last.y), maxX: Math.max(a.x, last.x), maxY: Math.max(a.y, last.y) };
  }

  function imageClient(canvas, opts) {
    const w = Number(opts && opts.clientW);
    const h = Number(opts && opts.clientH);
    return { w: w > 0 ? w : canvas.width, h: h > 0 ? h : canvas.height };
  }

  function toCanvas(command, x, y, W, H, bx = 0, by = 0, opts = null) {
    const canvas = canvasSize(W, H);
    const rule = commandRule(command);
    if (rule.mode === 'scaled') return stratToClient(x, y, W, H, canvas.width, canvas.height, bx, by);
    if (rule.mode === 'raw') {
      const img = imageClient(canvas, opts);
      return { x: (x * canvas.width) / img.w, y: (y * canvas.height) / img.h };
    }
    if (rule.mode === 'click') {
      return { x: (x * canvas.width) / rule.baseW, y: (y * canvas.height) / rule.baseH };
    }
    return { x, y };
  }

  function fromCanvas(command, x, y, W, H, bx = 0, by = 0, opts = null) {
    const canvas = canvasSize(W, H);
    const rule = commandRule(command);
    if (rule.mode === 'scaled') {
      // clientToStrat mirrors the macro and leaves the point as it is for a size of 0; what reaches the file is whole.
      const at = clientToStrat(x, y, W, H, canvas.width, canvas.height, bx, by);
      return { x: roundHalfAway(at.x), y: roundHalfAway(at.y) };
    }
    if (rule.mode === 'raw') {
      const img = imageClient(canvas, opts);
      return { x: roundHalfAway((x * img.w) / canvas.width), y: roundHalfAway((y * img.h) / canvas.height) };
    }
    if (rule.mode === 'click') {
      return { x: roundHalfAway((x * rule.baseW) / canvas.width), y: roundHalfAway((y * rule.baseH) / canvas.height) };
    }
    return { x, y };
  }

  return {
    canvasSize,
    boundsFor,
    toCanvas,
    fromCanvas,
    roundHalfAway,
    ahkIsNumber,
    ahkInteger,
    normalizeSize,
    sizeFromText,
    stratToClient,
    clientToStrat,
    commandRule,
    commandToClient,
    referenceClient,
    rawMismatch,
    rawOffset,
    readIni,
    parseMove,
    moveFromText,
  };
});
