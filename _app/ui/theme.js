(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.StrategyTheme = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // Active macro theme -> CSS custom properties.
  //
  // The host sends { id, name, scheme, colors } (see lib/MacroTheme.ahk). Everything here is split in two halves:
  //   * pure functions (sanitizeTheme, deriveTokens, contrastPairs ...) that never touch the DOM;
  //   * applyTheme / applyDefault / bindRefresh, the only functions that write to a document.
  // The base colours of a theme are never edited. Only the derived tokens (text, borders, focus, states) are nudged
  // until each pair reaches its minimum contrast, and every nudge is reported in `adjusted`.

  const ROLES = [
    'background',
    'secondary',
    'chrome',
    'surface',
    'button',
    'hover',
    'border',
    'accent',
    'text',
    'muted',
    'error',
    'input',
    'inputText',
    'selected',
  ];

  // The macro's own fallbacks (lib/Appearance.ahk): the look of the "default" theme.
  const DEFAULT_COLORS = Object.freeze({
    background: '121212',
    secondary: '181818',
    chrome: '0A0A0A',
    surface: '202020',
    button: '0E0E0F',
    hover: '222222',
    border: '333333',
    accent: '3A86FF',
    text: 'FFFFFF',
    muted: '888888',
    error: 'FF4D4D',
    input: '181818',
    inputText: 'E2E4E7',
    selected: '314662',
  });

  const ID_RE = /^[a-z0-9][a-z0-9_-]{0,39}$/i;
  const HEX_RE = /^[0-9a-f]{6}$/i;
  const MIN_TEXT = 4.5;
  const MIN_COMPONENT = 3;

  // Status colours have no theme role (except `error`), so they follow the scheme.
  const STATUS_BASE = Object.freeze({
    dark: { ok: '3DD68C', warn: 'E09334' },
    light: { ok: '1B7F4B', warn: '9A5B00' },
  });

  // Map action symbols are painted on a captured game image, not on the theme background, so their palette does not
  // follow the theme: Okabe-Ito based tones (distinct under red-green colour blindness) over a dark halo.
  const ACTION_BASE = Object.freeze({
    clone: '56B4E9',
    move: 'E69F00',
    patrol: 'CC79A7',
    click: 'F2F2F2',
    halo: '0A0A0A',
    ink: '0A0A0A',
  });
  const ACTION_TONES = ['clone', 'move', 'patrol', 'click'];

  // ---- colour maths (WCAG 2.x relative luminance, sRGB) ----

  function parseHex(hex) {
    const text = String(hex ?? '').replace(/^#/, '');
    if (!HEX_RE.test(text)) return null;
    return [0, 2, 4].map((i) => Number.parseInt(text.slice(i, i + 2), 16));
  }

  function toHex(rgb) {
    return rgb
      .map((v) => Math.max(0, Math.min(255, Math.round(v))))
      .map((v) => v.toString(16).padStart(2, '0'))
      .join('')
      .toUpperCase();
  }

  function luminance(hex) {
    const rgb = parseHex(hex);
    if (!rgb) return 0;
    const [r, g, b] = rgb.map((v) => {
      const c = v / 255;
      return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  function contrast(a, b) {
    const la = luminance(a);
    const lb = luminance(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
  }

  // t = 0 -> a, t = 1 -> b (plain sRGB channels, like color-mix(in srgb)).
  function mix(a, b, t) {
    const x = parseHex(a);
    const y = parseHex(b);
    if (!x || !y) return String(a).toUpperCase();
    return toHex(x.map((v, i) => v + (y[i] - v) * t));
  }

  function schemeOf(background) {
    // Light when black text would read better on it than white text.
    return contrast(background, '000000') > contrast(background, 'FFFFFF') ? 'light' : 'dark';
  }

  // Moves `fg` toward white or black (whichever needs the smaller move) until it reaches `min` against every
  // surface. Returns the colour unchanged when it already passes.
  function readable(fg, surfaces, min) {
    const start = toHex(parseHex(fg) || [0, 0, 0]);
    const worst = (hex) => Math.min(...surfaces.map((s) => contrast(hex, s)));
    if (worst(start) >= min) return start;
    let best = null;
    for (const pole of ['FFFFFF', '000000']) {
      for (let step = 1; step <= 100; step += 1) {
        const candidate = mix(start, pole, step / 100);
        if (worst(candidate) >= min) {
          if (!best || step < best.step) best = { step, hex: candidate };
          break;
        }
      }
    }
    if (best) return best.hex;
    return worst('FFFFFF') >= worst('000000') ? 'FFFFFF' : '000000';
  }

  // ---- validation ----

  function isPlainObject(value) {
    return value !== null && typeof value === 'object' && !Array.isArray(value);
  }

  // Returns { theme, valid, reason }. Anything wrong -> the default theme, never a throw.
  function sanitizeTheme(payload) {
    const fallback = (reason) => ({ theme: defaultTheme(), valid: false, reason });
    if (!isPlainObject(payload)) return fallback('payload is not an object');
    const id = payload.id;
    if (typeof id !== 'string' || (id.toLowerCase() !== 'default' && !ID_RE.test(id))) return fallback('invalid id');
    if (!isPlainObject(payload.colors)) return fallback('colors missing');
    const colors = { ...DEFAULT_COLORS };
    for (const [role, value] of Object.entries(payload.colors)) {
      if (!ROLES.includes(role)) continue;
      if (typeof value !== 'string' || !HEX_RE.test(value)) return fallback(`bad hex for ${role}`);
      colors[role] = value.toUpperCase();
    }
    const name = typeof payload.name === 'string' && payload.name.trim() && payload.name.length <= 80 ? payload.name : id;
    // The host's scheme is advisory: the background decides, so a stale value can never produce dark text on dark.
    return { theme: { id: id.toLowerCase(), name, scheme: schemeOf(colors.background), colors }, valid: true, reason: '' };
  }

  function defaultTheme() {
    return {
      id: 'default',
      name: 'Default',
      scheme: schemeOf(DEFAULT_COLORS.background),
      colors: { ...DEFAULT_COLORS },
    };
  }

  // ---- derived tokens ----

  function deriveTokens(colors, scheme) {
    const c = { ...DEFAULT_COLORS, ...colors };
    const adjusted = [];
    const fit = (name, base, surfaces, min) => {
      const out = readable(base, surfaces, min);
      if (out !== toHex(parseHex(base) || [0, 0, 0])) adjusted.push(name);
      return out;
    };

    const bg = c.background;
    const status = STATUS_BASE[scheme === 'light' ? 'light' : 'dark'];
    // One text colour is shared by every flat surface, so every surface must be readable with the same pole (white on a
    // dark background, black on a light one). A surface on the other side (surface=FFFFFF on a black background) is
    // pulled toward the background until it is; the nudge is reported in `adjusted`.
    const pole = schemeOf(bg) === 'light' ? '000000' : 'FFFFFF';
    const poleOk = (hex) => contrast(pole, hex) >= MIN_TEXT;
    // A status tint is a faint wash of the colour over a surface; it weakens until the shared text colour still reads on it.
    const tint = (color, over) => {
      let out = mix(over, color, 0.14);
      for (let step = 6; !poleOk(out) && step >= 0; step -= 1) out = mix(over, color, step * 0.02);
      return out;
    };
    const settle = (name, base, tinted) => {
      const passes = (hex) => poleOk(hex) && (!tinted || [status.ok, status.warn, c.error].every((t) => poleOk(tint(t, hex))));
      let out = toHex(parseHex(base) || parseHex(bg));
      for (let step = 1; !passes(out) && step <= 50; step += 1) out = mix(base, bg, step / 50);
      if (out !== toHex(parseHex(base) || parseHex(bg))) adjusted.push(name);
      return out;
    };
    const panel = settle('secondary', c.secondary, true);
    const surface = settle('surface', c.surface, false);
    const button = settle('button', c.button, false);
    const hover = settle('hover', c.hover, false);
    // Chrome, input and selected carry their own text, but accent, focus and border colours are shared with the flat surfaces.
    const chrome = settle('chrome', c.chrome, false);
    const input = settle('input', c.input, false);
    const selected = settle('selected', c.selected, false);
    const tints = {
      ok: tint(status.ok, panel),
      warn: tint(status.warn, panel),
      bad: tint(c.error, panel),
    };
    const tintsOnBg = {
      ok: tint(status.ok, bg),
      warn: tint(status.warn, bg),
      bad: tint(c.error, bg),
    };
    const flatSurfaces = [bg, panel, surface, button, hover];
    const textSurfaces = [...flatSurfaces, ...Object.values(tints), ...Object.values(tintsOnBg)];

    const vars = {};
    vars.bg = bg;
    vars.panel = panel;
    vars.chrome = chrome;
    vars.surface = surface;
    vars.ctl = button;
    vars['ctl-hover'] = hover;
    vars.input = input;
    vars.selected = selected;
    vars.accent = c.accent;

    vars.text = fit('text', c.text, textSurfaces, MIN_TEXT);
    vars['text-2'] = fit('text-2', mix(vars.text, bg, 0.12), textSurfaces, MIN_TEXT);
    vars.muted = fit('muted', c.muted, textSurfaces, MIN_TEXT);
    vars['input-text'] = fit('input-text', c.inputText, [input], MIN_TEXT);
    // Hint text of a field is drawn on the field's own background, not on the flat surfaces muted is fitted to.
    vars.placeholder = fit('placeholder', c.muted, [input], MIN_TEXT);
    vars['on-selected'] = fit('on-selected', c.inputText, [selected], MIN_TEXT);
    vars['chrome-text'] = fit('chrome-text', c.text, [chrome], MIN_TEXT);
    vars['chrome-muted'] = fit('chrome-muted', c.muted, [chrome], MIN_TEXT);
    vars['chrome-hover'] = mix(chrome, vars['chrome-text'], 0.16);
    vars['chrome-hover'] = contrast(vars['chrome-text'], vars['chrome-hover']) >= MIN_TEXT ? vars['chrome-hover'] : chrome;

    const accentSurfaces = [bg, panel, surface, button, hover, selected];
    vars['accent-text'] = fit('accent-text', c.accent, accentSurfaces, MIN_TEXT);
    vars.focus = fit('focus', c.accent, [...accentSurfaces, chrome, input], MIN_COMPONENT);
    vars['on-accent'] = contrast(c.accent, '000000') >= contrast(c.accent, 'FFFFFF') ? '000000' : 'FFFFFF';
    const lift = mix(c.accent, vars['on-accent'] === '000000' ? 'FFFFFF' : '000000', 0.14);
    vars['accent-hover'] = contrast(vars['on-accent'], lift) >= MIN_TEXT ? lift : c.accent;

    const edgeSurfaces = [bg, panel, chrome, surface, input];
    vars['ctl-line'] = fit('ctl-line', c.border, edgeSurfaces, MIN_COMPONENT);
    vars['ctl-line-hover'] = fit('ctl-line-hover', mix(vars['ctl-line'], vars.text, 0.35), edgeSurfaces, MIN_COMPONENT);
    vars['rule-strong'] = c.border;
    vars.rule = mix(bg, c.border, 0.6);
    vars.disabled = mix(vars.muted, button, 0.45);

    for (const key of ['ok', 'warn']) {
      vars[key] = fit(key, status[key], [...textSurfaces, tints[key], tintsOnBg[key]], MIN_TEXT);
      vars[`${key}-bg`] = tints[key];
    }
    vars.bad = fit('bad', c.error, [...textSurfaces, tints.bad, tintsOnBg.bad], MIN_TEXT);
    vars['bad-bg'] = tints.bad;

    const halo = ACTION_BASE.halo;
    vars['act-halo'] = halo;
    for (const tone of ACTION_TONES) vars[`act-${tone}`] = fit(`act-${tone}`, ACTION_BASE[tone], [halo], MIN_COMPONENT);
    vars['act-ink'] = fit('act-ink', ACTION_BASE.ink, ACTION_TONES.map((t) => vars[`act-${t}`]), MIN_TEXT);

    const out = {};
    for (const [key, value] of Object.entries(vars)) out[key] = `#${value.toUpperCase()}`;
    return { vars: out, adjusted };
  }

  // The pairs the stylesheet relies on, as [name, foreground token, background token, minimum]. Tests measure these
  // for every real theme, and also check the stylesheet only pairs tokens that are listed (or implied) here.
  function contrastPairs(tokens) {
    const v = tokens.vars || tokens;
    const pairs = [];
    const add = (name, fg, bgs, min) => {
      for (const bg of bgs) pairs.push({ name: `${fg} on ${bg}`, group: name, fg, bg, min, ratio: contrast(v[fg], v[bg]) });
    };
    const flat = ['bg', 'panel', 'surface', 'ctl', 'ctl-hover'];
    const flatAndTints = [...flat, 'ok-bg', 'warn-bg', 'bad-bg'];
    add('text', 'text', flatAndTints, MIN_TEXT);
    add('text', 'text-2', flatAndTints, MIN_TEXT);
    add('text', 'muted', flatAndTints, MIN_TEXT);
    add('text', 'input-text', ['input'], MIN_TEXT);
    add('text', 'placeholder', ['input'], MIN_TEXT);
    add('text', 'on-selected', ['selected'], MIN_TEXT);
    add('text', 'chrome-text', ['chrome'], MIN_TEXT);
    add('text', 'chrome-muted', ['chrome'], MIN_TEXT);
    add('text', 'chrome-text', ['chrome-hover'], MIN_TEXT);
    add('text', 'accent-text', [...flat, 'selected'], MIN_TEXT);
    add('text', 'on-accent', ['accent', 'accent-hover'], MIN_TEXT);
    add('text', 'ok', [...flatAndTints], MIN_TEXT);
    add('text', 'warn', [...flatAndTints], MIN_TEXT);
    add('text', 'bad', [...flatAndTints], MIN_TEXT);
    add('component', 'focus', [...flat, 'selected', 'chrome', 'input'], MIN_COMPONENT);
    add('component', 'ctl-line', ['bg', 'panel', 'chrome', 'surface', 'input'], MIN_COMPONENT);
    add('component', 'ctl-line-hover', ['bg', 'panel', 'chrome', 'surface', 'input'], MIN_COMPONENT);
    add('component', 'act-clone', ['act-halo'], MIN_COMPONENT);
    add('component', 'act-move', ['act-halo'], MIN_COMPONENT);
    add('component', 'act-patrol', ['act-halo'], MIN_COMPONENT);
    add('component', 'act-click', ['act-halo'], MIN_COMPONENT);
    add('text', 'act-ink', ['act-clone', 'act-move', 'act-patrol', 'act-click'], MIN_TEXT);
    return pairs;
  }

  function resolveTheme(payload) {
    const { theme, valid, reason } = sanitizeTheme(payload);
    const tokens = deriveTokens(theme.colors, theme.scheme);
    return { theme, valid, reason, vars: tokens.vars, adjusted: tokens.adjusted };
  }

  // ---- DOM side ----

  const appliedSignature = new WeakMap();

  // A theme change repaints everything in one frame: while it is applied the page carries "theme-switching", which the
  // stylesheet uses to switch every transition off, so no control animates from the old colour to the new one.
  // Only the latest call per root may remove the class, or an earlier call would end the suspension too soon.
  const switchingToken = new WeakMap();
  function suspendTransitions(rootEl, view) {
    if (!rootEl.classList || !view || typeof view.requestAnimationFrame !== 'function') return;
    const token = (switchingToken.get(rootEl) || 0) + 1;
    switchingToken.set(rootEl, token);
    rootEl.classList.add('theme-switching');
    view.requestAnimationFrame(() =>
      view.requestAnimationFrame(() => {
        if (switchingToken.get(rootEl) === token) rootEl.classList.remove('theme-switching');
      }));
  }

  function applyResolved(resolved, doc) {
    const rootEl = doc?.documentElement;
    if (!rootEl) return resolved;
    const signature = JSON.stringify(resolved.vars);
    const changed = appliedSignature.get(rootEl) !== signature;
    appliedSignature.set(rootEl, signature);
    if (changed) suspendTransitions(rootEl, doc.defaultView);
    for (const [key, value] of Object.entries(resolved.vars)) rootEl.style.setProperty(`--${key}`, value);
    rootEl.style.colorScheme = resolved.theme.scheme;
    rootEl.setAttribute('data-theme', resolved.theme.id);
    rootEl.setAttribute('data-scheme', resolved.theme.scheme);
    return resolved;
  }

  // An invalid payload (or no answer) leaves the theme already on screen alone: Default only when nothing is applied yet.
  function applyTheme(payload, doc) {
    const target = doc ?? (typeof document !== 'undefined' ? document : null);
    const resolved = resolveTheme(payload);
    const rootEl = target?.documentElement;
    if (!resolved.valid && rootEl && appliedSignature.has(rootEl)) return resolved;
    return applyResolved(resolved, target);
  }

  function applyDefault(doc) {
    return applyResolved(resolveTheme(null), doc ?? (typeof document !== 'undefined' ? document : null));
  }

  // Re-reads the theme every time the window regains focus. `fetchTheme` may return the payload or a promise of it;
  // a failed read keeps what is on screen.
  // Reads are numbered: an answer that is not the newest, or that arrives after the cleanup, is dropped.
  function bindRefresh(win, fetchTheme, doc) {
    const target = doc ?? win.document;
    let latest = 0;
    const run = () => {
      const mine = ++latest;
      try {
        Promise.resolve(fetchTheme())
          .then((payload) => {
            if (mine === latest) applyTheme(payload, target);
          })
          .catch(() => {});
      } catch {
        /* keep the current theme */
      }
    };
    win.addEventListener('focus', run);
    return () => {
      latest += 1;
      win.removeEventListener('focus', run);
    };
  }

  return {
    ROLES,
    DEFAULT_COLORS,
    MIN_TEXT,
    MIN_COMPONENT,
    parseHex,
    luminance,
    contrast,
    mix,
    schemeOf,
    readable,
    sanitizeTheme,
    defaultTheme,
    deriveTokens,
    contrastPairs,
    resolveTheme,
    applyTheme,
    applyDefault,
    bindRefresh,
  };
});
