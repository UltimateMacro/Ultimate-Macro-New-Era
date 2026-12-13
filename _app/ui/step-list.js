(function (root, factory) {
  const api = factory(root);
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.StepList = api;
})(typeof window !== 'undefined' ? window : globalThis, function (root) {
  'use strict';

  // The step view of Strategy Lab: it paints a StepModel (see step-model.js) as the order of the match and reports
  // what the user wants to change as operations. It keeps no copy of the document: after onOp the caller renders the
  // new model with render(model, text), where text is the one the model was read from. onOp(op, { basis }) gives back the
  // text the line numbers of `op` belong to, as EditSession.run takes it: a field can be left after other edits moved them.
  // Everything is built with createElement/textContent; no data is ever turned into markup.
  //
  // ARIA: the list is a grid (not a listbox) because a row holds controls (stepper, fields, buttons) and an option
  // may not contain interactive children. Rows carry aria-selected and aria-expanded; one row is the tab stop and the
  // arrows move between rows (roving tabindex), so 300 rows are one Tab stop, not 600.

  const SVG_NS = 'http://www.w3.org/2000/svg';
  const GROUP_ORDER = ['Towers', 'Abilities', 'Match', 'Input', 'Notes'];
  const DRAG_THRESHOLD = 4;
  const EDGE = 40;

  let instances = 0;

  // ---------- small DOM helpers ----------
  function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
  }
  function attrs(n, map) {
    for (const k of Object.keys(map)) n.setAttribute(k, map[k]);
    return n;
  }
  const ICONS = {
    grip: 'M6 3.5h.01M10 3.5h.01M6 8h.01M10 8h.01M6 12.5h.01M10 12.5h.01',
    plus: 'M8 3v10M3 8h10',
    minus: 'M3 8h10',
    up: 'M4 10l4-4 4 4',
    down: 'M4 6l4 4 4-4',
    copy: 'M5.5 5.5h7v8h-7z M3.5 10.5v-8h7',
    trash: 'M3 4.5h10M6.5 4.5V3h3v1.5M4.5 4.5l.6 8.5h5.8l.6-8.5',
    warn: 'M8 2.5l6 10.5H2z M8 6.8v3 M8 11.6h.01',
    info: 'M8 2.2a5.8 5.8 0 1 0 0 11.6a5.8 5.8 0 0 0 0-11.6z M8 7.4v3.6 M8 5.2h.01',
    error: 'M8 2.2a5.8 5.8 0 1 0 0 11.6a5.8 5.8 0 0 0 0-11.6z M8 5v3.6 M8 10.8h.01',
    target: 'M8 2v3M8 11v3M2 8h3M11 8h3 M8 6.6a1.4 1.4 0 1 0 0 2.8a1.4 1.4 0 0 0 0-2.8z',
    x: 'M4 4l8 8M12 4l-8 8',
    search: 'M7 2.8a4.2 4.2 0 1 0 0 8.4a4.2 4.2 0 0 0 0-8.4z M10.2 10.2L13.5 13.5',
    clock: 'M8 2.5a5.5 5.5 0 1 0 0 11a5.5 5.5 0 0 0 0-11z M8 5v3.2l2 1.3',
    bolt: 'M9 2L4.5 9H8l-1 5 4.5-7H8z',
    dot: 'M8 6.5a1.5 1.5 0 1 0 0 3a1.5 1.5 0 0 0 0-3z',
    place: 'M8 14s4.5-3.8 4.5-7.5a4.5 4.5 0 1 0-9 0C3.5 10.2 8 14 8 14z M8 5.4a1.2 1.2 0 1 0 0 2.4a1.2 1.2 0 0 0 0-2.4z',
    upgrade: 'M8 13V3.5 M4 7.5l4-4 4 4',
    move: 'M8 2v12M2 8h12 M6 4l2-2 2 2M6 12l2 2 2-2M4 6L2 8l2 2M12 6l2 2-2 2',
    click: 'M5 2.5l7 5.5-3 .7 1.8 3.5-1.5.8-1.8-3.5L5 12z',
  };
  function icon(name) {
    const svg = document.createElementNS(SVG_NS, 'svg');
    attrs(svg, { viewBox: '0 0 16 16', width: '16', height: '16', 'aria-hidden': 'true', focusable: 'false', class: 'sl-ic' });
    const p = document.createElementNS(SVG_NS, 'path');
    p.setAttribute('d', ICONS[name] || ICONS.dot);
    svg.appendChild(p);
    return svg;
  }
  const KIND_ICON = { place: 'place', upgrade: 'upgrade', target: 'target', wait: 'clock', ability: 'bolt', dj: 'bolt', autoskip: 'bolt', spatial: 'move', click: 'click' };
  // A note (level info) is shown on its row but is not an issue: it is not counted and the Issues filter skips it.
  const hasIssue = (step) => (step.issues || []).some((i) => i.level !== 'info');
  // Steps that name a tower nobody places (the unknown_tower issue). One that is used before its tower is placed
  // (not_placed_yet) only has to move, so it is not loose.
  const isLoose = (step) => (step.issues || []).some((i) => i.code === 'unknown_tower');
  const looseLines = (steps) => [...new Set((Array.isArray(steps) ? steps : []).filter(isLoose).flatMap((s) => s.lines))].sort((a, b) => a - b);

  // The type chips: Utility is every step that is not a placement, an upgrade or a target change.
  const KINDS = [['', 'All'], ['place', 'Place'], ['upgrade', 'Upgrade'], ['target', 'Target'], ['utility', 'Utility']];
  const kindOf = (step) => (step.kind === 'place' || step.kind === 'upgrade' || step.kind === 'target' ? step.kind : 'utility');

  // label: visible text (may be '' for an icon-only button, then aria is required)
  function button(label, iconName, cls, onClick, extra) {
    const b = el('button', cls);
    b.setAttribute('type', 'button');
    if (iconName) b.appendChild(icon(iconName));
    if (label) b.appendChild(el('span', 'sl-label', label));
    if (extra) attrs(b, extra);
    if (onClick) b.addEventListener('click', onClick);
    return b;
  }
  function upTo(node, stop, test) {
    for (let n = node; n && n !== stop; n = n.parentNode) if (test(n)) return n;
    return null;
  }
  const isField = (n) => !!n && (n.tagName === 'INPUT' || n.tagName === 'SELECT' || n.tagName === 'TEXTAREA');
  const isInteractive = (n) => !!n && (isField(n) || n.tagName === 'BUTTON' || n.tagName === 'LABEL' || n.tagName === 'A');
  const num = (v) => (v === undefined || v === null || v === '' ? null : Number(v));
  const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
  function safe(fn, fallback) {
    try {
      const v = typeof fn === 'function' ? fn() : undefined;
      return v === undefined ? fallback : v;
    } catch (e) {
      return fallback;
    }
  }

  // Rebuilds the options only when they changed, so an unchanged model creates no elements.
  function fillSelect(sel, items, current) {
    const cur = current == null ? '' : String(current);
    const have = items.some((i) => i.value === cur);
    const all = have || cur === '' ? items : [...items, { value: cur, label: `${cur} (unknown)` }];
    const sig = JSON.stringify(all);
    if (sel._sig !== sig) {
      sel._sig = sig;
      sel.replaceChildren();
      for (const i of all) {
        const o = el('option', '', i.label);
        o.value = i.value;
        sel.appendChild(o);
      }
    }
    sel.value = cur;
  }

  const ON_VALUES = new Set(['on', '1', 'true', 'yes']);
  const isOn = (v) => ON_VALUES.has(String(v).toLowerCase());

  // ---------- numeric / text commit ----------
  // Whole-number parse shared by the step fields and the settings form. A bad value never produces an operation.
  function parseWhole(raw, f) {
    const s = String(raw).trim();
    if (s === '') return f.optional ? { ok: true, value: null } : { ok: false, why: 'Enter a value.' };
    if (!/^-?\d+$/.test(s)) return { ok: false, why: 'Use a whole number: digits only, no decimals.' };
    const n = Number(s);
    if (!Number.isSafeInteger(n)) return { ok: false, why: 'That number is too large.' };
    const min = f.min != null ? f.min : 0;
    const max = f.max != null ? f.max : null;
    if (n < min || (max != null && n > max)) return { ok: false, why: max != null ? `Use a value from ${min} to ${max}.` : `Use a value of ${min} or more.` };
    return { ok: true, value: n };
  }

  // A field in use shows what the user chose or is typing, not what the model says. It belongs to the step it had when it got
  // the focus, even if a render puts another one on its row: what it sends goes to that step, and the field is painted with the
  // rest of its row again on leaving. `inputs` is one control, or several that are one value (its texts, joined by a line break).
  // o: { at(): whose value it is, next(at): the same owner as it is painted now, null when it is gone, current(at): its value now
  // as text, null when it is gone, write(text) }.
  function bindField(inputs, o) {
    const list = [].concat(inputs);
    let held = null; // { at, was } while it has the focus; was: the last value of the model it knows
    let sent = []; // { raw, value }: what was confirmed and is not in the model yet, oldest first
    let late = false;
    let parked = false; // it lost the focus to another window or to a dialog, half written: it is still in use
    const read = () => list.map((n) => n.value).join('\n');
    const write = o.write || ((text) => text.split('\n').forEach((v, i) => { list[i].value = v; }));
    const own = () => {
      if (held) return held;
      const at = o.at();
      return { at, was: o.current(at) };
    };
    const kept = () => (sent.length ? sent[sent.length - 1].raw : own().was);
    const paint = () => {
      late = false;
      sent = [];
      write(o.current(o.at()));
    };
    const leave = () => {
      held = null;
      if (late) paint();
    };
    const within = (ev) => list.length > 1 && list.includes(ev.relatedTarget);
    list.forEach((n) => n.addEventListener('focus', (ev) => {
      if (held && (parked || within(ev))) {
        parked = false;
        return;
      }
      leave();
      held = own();
    }));
    return {
      read,
      write,
      kept,
      leave,
      within,
      park() { parked = true; },
      // Another document is painted: nothing that was chosen or typed in the one before goes on.
      drop() {
        held = null;
        parked = false;
        paint();
        if (list.includes(document.activeElement)) held = own();
      },
      send(raw, value, commit) {
        const { at, was } = own();
        const previous = sent.length ? sent[sent.length - 1].value : was;
        const text = [].concat(value).map((v) => (v == null ? '' : String(v))).join('\n');
        if (text === previous) {
          write(kept());
          return;
        }
        sent.push({ raw, value: text });
        commit(value, at, previous);
      },
      // The model was painted again. `failed`: something that was sent was not applied.
      sync(failed) {
        if (!held) {
          if (list.includes(document.activeElement) && !failed) late = true;
          else paint();
          return;
        }
        late = true;
        let gone = false;
        if (failed) {
          // Trying again has to start from what is painted now: the step it had, or else the one of its row.
          const next = o.next(held.at);
          gone = next === null;
          held.at = next || o.at();
        }
        const now = o.current(held.at);
        if (now === null || (now === held.was && !failed)) return;
        const idle = gone || read() === kept();
        // One of the values that were sent: the ones after it are still on their way. Any other: it was undone or changed elsewhere.
        const i = failed ? -1 : sent.findIndex((x) => x.value === now);
        sent = i < 0 ? [] : sent.slice(i + 1);
        held.was = now;
        if (idle && !sent.length) write(now);
      },
    };
  }

  // Going to look at another window, or answering a dialog, is not giving up what is half written.
  const onlyAway = ({ relatedTarget: to }) => (to ? !!(to.closest && to.closest('[aria-modal="true"]')) : typeof document.hasFocus === 'function' && !document.hasFocus());

  // Confirm with Enter or on leaving the field, Esc restores. o: what bindField takes and { parse(text), commit(value, at,
  // previous), say(text), back(): move focus on after Enter, stay: keep focus in the field after a valid Enter, typing(): what
  // is half written changed }.
  function bindCommit(inputs, o) {
    const list = [].concat(inputs);
    const f = bindField(inputs, o);
    let typed = false;
    const typing = (on) => {
      typed = on;
      if (o.typing) o.typing();
    };
    const run = (keepBad) => {
      const raw = f.read();
      const kept = f.kept();
      if (raw === kept) {
        o.say('');
        return true;
      }
      const res = o.parse(raw);
      if (!res.ok) {
        o.say(`${res.why} Kept ${kept.trim() === '' ? 'the old value' : kept.replace('\n', ', ')}.`);
        if (!keepBad) f.write(kept);
        return false;
      }
      o.say('');
      f.send(raw, res.value, o.commit);
      return true;
    };
    list.forEach((input) => {
      input.addEventListener('input', () => typing(true));
      input.addEventListener('keydown', (ev) => {
        if (ev.key === 'Enter') {
          ev.preventDefault();
          ev.stopPropagation();
          const ok = run(true);
          typing(!ok);
          if (ok && !o.stay && o.back) o.back();
        } else if (ev.key === 'Escape') {
          ev.stopPropagation();
          f.write(f.kept());
          o.say('');
          typing(false);
          if (o.back) o.back();
        }
      });
      input.addEventListener('blur', (ev) => {
        if (f.within(ev)) return;
        const away = onlyAway(ev);
        const half = !run(away) && away;
        if (half) f.park();
        else f.leave();
        typing(half);
      });
    });
    return {
      ...f,
      // What is typed and not confirmed, null when there is nothing.
      draft: () => (typed && f.read() !== f.kept() ? f.read() : null),
      // As Enter does, without moving the focus: false when the value is not valid, and then it is in the field.
      confirm() {
        const ok = run(true);
        typing(!ok);
        if (!ok && !list.includes(document.activeElement)) list[0].focus();
        return ok;
      },
      drop() {
        typed = false;
        o.say('');
        f.drop();
      },
    };
  }
  // A select is sent on change and keeps the focus afterwards. o: what bindField takes, items() and commit.
  function bindSelect(sel, o) {
    const f = bindField(sel, { ...o, write: (text) => fillSelect(sel, o.items(), text) });
    sel.addEventListener('change', () => f.send(sel.value, sel.value, o.commit));
    sel.addEventListener('blur', f.leave);
    return f;
  }

  // What a view says of its fields: fields() are what bindCommit and bindSelect give, or the same functions.
  const draftsOf = (fields) => ({
    drafts: () => fields().map((f) => (f.draft ? f.draft() : null)).filter((v) => v !== null),
    commit: () => fields().every((f) => !f.draft || f.draft() === null || f.confirm()),
    dropDrafts: () => fields().forEach((f) => f.drop()),
  });

  // A setting that is a list is sent whole, so the next change starts from the last list that was sent, not from the one that is
  // painted: the ones before may still be on their way. read(): the list of the model.
  function sentLists(read) {
    let sent = [];
    let was = '';
    return {
      last: () => (sent.length ? sent[sent.length - 1] : read()),
      add: (list) => { sent.push(list); },
      clear: () => { sent = []; },
      // The model was painted again. One of the lists: the ones after it are on their way. Any other: it was undone or changed elsewhere.
      sync(failed) {
        const now = JSON.stringify(read());
        const i = failed ? -1 : sent.findIndex((x) => JSON.stringify(x) === now);
        if (i >= 0) sent = sent.slice(i + 1);
        else if (failed || now !== was) sent = [];
        was = now;
      },
    };
  }

  // ---------- the step list ----------
  function create(rootEl, options) {
    const opts = options || {};
    const inst = (instances += 1);
    let uid = 0;
    const S = {
      replay: null,
      model: null,
      text: null,
      steps: [],
      towers: new Map(),
      rows: new Map(),
      order: [],
      sel: new Set(),
      anchor: null,
      active: null,
      collapsed: false,
      filters: { tower: '', issues: false, text: '', kind: '' },
      picking: false,
      wantField: false,
      afterDelete: null,
      drag: null,
      emptyKind: '',
      towerSig: '',
      statusText: '',
      destroyed: false,
    };
    const forms = () => (Array.isArray(opts.forms) ? opts.forms : []);
    const formOf = (command) => (command ? forms().find((f) => f.command === command) || null : null);
    const isDivider = (s) => s.kind === 'separator' || s.kind === 'note';
    const filtersOn = () => !!(S.filters.tower || S.filters.issues || S.filters.text || S.filters.kind);

    // Its listeners on the element it was given, which outlives it.
    const onRoot = [];
    const listen = (type, fn) => {
      rootEl.addEventListener(type, fn);
      onRoot.push([type, fn]);
    };

    // ----- skeleton -----
    rootEl.classList.add('sl');
    rootEl.replaceChildren();
    const toolbar = el('div', 'sl-toolbar');
    const addBtn = button('Add step', 'plus', 'btn primary sl-add', () => (S.menuOpen ? closeMenu(true) : openMenu()), { 'aria-haspopup': 'dialog', 'aria-expanded': 'false' });
    const search = attrs(el('input', 'sl-search'), { type: 'search', placeholder: 'Find a step', 'aria-label': 'Find a step', autocomplete: 'off' });
    const towerSel = attrs(el('select', 'sl-tower-filter'), { 'aria-label': 'Filter by tower' });
    const issuesBtn = button('Issues', 'warn', 'btn tiny sl-issues-filter', () => {
      S.filters.issues = !S.filters.issues;
      refilter();
    }, { 'aria-pressed': 'false' });
    const issuesCount = el('span', 'sl-count-chip', '0');
    issuesBtn.appendChild(issuesCount);
    const status = attrs(el('span', 'sl-status'), { role: 'status' });
    const row1 = el('div', 'sl-tb-row');
    row1.append(addBtn, search);
    const row2 = el('div', 'sl-tb-row');
    row2.append(towerSel, issuesBtn);
    const kindBar = attrs(el('div', 'sl-kinds'), { role: 'group', 'aria-label': 'Filter by step type' });
    const kindChips = KINDS.map(([value, label]) => {
      const b = button('', null, 'btn tiny sl-kind', () => {
        if (S.filters.kind === value) return;
        S.filters.kind = value;
        refilter();
      }, { 'aria-pressed': value === '' ? 'true' : 'false' });
      b.dataset.kind = value;
      b._label = label;
      b._count = el('span', 'sl-count-chip', '0');
      b.append(el('span', 'sl-label', label), b._count);
      return b;
    });
    kindBar.append(...kindChips);
    toolbar.append(row1, kindBar, row2, status);

    const multibar = el('div', 'sl-multibar');
    multibar.hidden = true;
    multibar.setAttribute('role', 'toolbar');
    multibar.setAttribute('aria-label', 'Selected steps');
    const multiCount = el('span', 'sl-multi-count');
    const mbUp = button('Move up', 'up', 'btn tiny quiet', () => actMove(-1));
    const mbDown = button('Move down', 'down', 'btn tiny quiet', () => actMove(1));
    const mbDup = button('Duplicate', 'copy', 'btn tiny quiet', () => actDuplicate());
    const mbDel = button('Delete', 'trash', 'btn tiny quiet', () => actDelete());
    const mbClear = button('Clear', 'x', 'btn tiny quiet', () => clearSelection(true));
    multibar.append(multiCount, mbUp, mbDown, mbDup, mbDel, mbClear);

    // Issues only: the steps of towers that are not placed anywhere go in one click (and one undo).
    const looseBar = el('div', 'sl-loose');
    looseBar.hidden = true;
    const looseBtn = button('', 'trash', 'btn tiny danger sl-loose-btn', () => actRemoveLoose());
    const looseLabel = el('span', 'sl-label');
    looseBtn.appendChild(looseLabel);
    const looseText = el('span', 'sl-loose-text', 'These steps name a tower that is never placed.');
    looseBar.append(looseText, looseBtn);

    const pickBanner = attrs(el('div', 'sl-pick', 'Click the map to set the point.'), { role: 'status' });
    pickBanner.hidden = true;

    const scroll = el('div', 'sl-scroll');
    const grid = attrs(el('div', 'sl-grid'), { role: 'grid', 'aria-label': 'Strategy steps', 'aria-multiselectable': 'true', 'aria-describedby': `sl${inst}-help` });
    const help = el('p', 'sr-only', 'Up and Down arrows move between steps, Enter opens a step, Delete removes it, Control D duplicates it, Alt with Up or Down moves it, Escape closes it.');
    help.id = `sl${inst}-help`;
    const empty = el('div', 'sl-empty');
    empty.hidden = true;
    const drop = attrs(el('div', 'sl-drop'), { 'aria-hidden': 'true' });
    drop.hidden = true;
    scroll.append(grid, empty, drop);
    rootEl.append(toolbar, multibar, looseBar, pickBanner, help, scroll);

    let menuEl = null;
    S.menuOpen = false;

    // ----- view data -----
    function towerRef(step, form) {
      if (form) for (const f of form.fields || []) if (f.type === 'tower' && step.args && step.args[f.name]) return String(step.args[f.name]);
      const a = step.args || {};
      return a.id ? String(a.id) : a.towerId ? String(a.towerId) : '';
    }
    function viewOf(step, numberOf) {
      const form = formOf(step.command);
      const d = safe(() => opts.describe(step), null) || { verb: step.command || step.kind, subject: '', detail: step.text || '' };
      const tid = towerRef(step, form);
      const tower = tid ? S.towers.get(tid) : null;
      const slot = step.kind === 'place' && step.args && step.args.slot != null ? Number(step.args.slot) : tower ? tower.slot : null;
      const color = slot != null ? safe(() => opts.colorOf(slot), null) : null;
      const name = tower ? tower.name : step.kind === 'place' && S.model ? (S.model.loadout || [])[slot - 1] || '' : '';
      const portrait = name ? safe(() => opts.portraitOf(name), null) : null;
      return { form, d, tid, slot, color, portrait, num: numberOf, tag: step.runs === 'macro' ? 'macro only' : step.runs === 'no' ? 'not understood' : '' };
    }
    const signature = (step, v) => JSON.stringify([step.kind, step.command, step.args, step.runs, step.count, step.levelBefore, step.levelAfter, step.issues, step.comment, step.text, step.lines, v.d, v.color, v.portrait, v.num, v.tag]);

    // towerFilter may be a predicate, a tower name or a list of names
    function towerAllowed(filter, t) {
      if (typeof filter === 'function') return !!filter(t);
      const names = Array.isArray(filter) ? filter : filter ? [filter] : [];
      return names.length === 0 || names.some((n) => String(n).toLowerCase() === String(t.name).toLowerCase());
    }
    const namesTower = (step, id) => (step.kind === 'dj' && id === 'DJ') || ((formOf(step.command) || {}).fields || []).some((f) => f.type === 'tower' && step.args[f.name] === id);
    // The lines that removeTower deletes with this placement: the steps that use it, up to the next placement of the same ID.
    function usersOf(id, place) {
      if (S.text !== null && root.StepModel) return root.StepModel.referencesTo(S.text, id, { line: place.lines[0] });
      const from = S.steps.indexOf(place) + 1;
      const next = S.steps.findIndex((s, i) => i >= from && s.kind === 'place' && s.args.id === id);
      return S.steps.slice(from, next < 0 ? S.steps.length : next).filter((s) => namesTower(s, id)).flatMap((s) => s.lines);
    }

    // ----- ops -----
    // basis: the text the lines of `op` belong to, when it is not the painted one.
    function emit(op, basis = S.text) {
      if (S.model && opts.onOp) opts.onOp(op, basis === null ? undefined : { basis });
    }
    // The same document as when `text` and `model` were painted? A caller that gives no text is told by the model.
    const isPainted = (text, model) => (text === null ? S.text === null && S.model === model : S.text === text);
    // What a field in use needs to know of the step of its row: whose value it has, and that value now (value(step)), null when
    // the step is gone. Only to show it: what is sent follows its line in the queue, with the maps of the changes.
    function ownerOf(rec, value) {
      const text = (step) => { const v = value(step); return v == null ? '' : String(v); };
      return {
        at: () => ({ step: rec.step, text: S.text }),
        current(at) {
          if (at.step === rec.step) return text(at.step);
          const step = stepNow(at);
          return step ? text(step) : null;
        },
        next(at) {
          const step = stepNow(at);
          return step ? { step, text: S.text } : null;
        },
      };
    }
    function stepNow({ step, text }) {
      let line = step.lines[0];
      if (text !== S.text && text !== null && S.text !== null && root.EditSession) {
        const size = (x) => x.split(/\r?\n/).length;
        // A line that is not found was rewritten in its place, if no line was added or removed.
        line = root.EditSession.translateLine(line, text, S.text) || (size(text) === size(S.text) ? line : 0);
      }
      return S.steps.find((s) => s.lines.includes(line) && s.command === step.command) || null;
    }
    const setCount = (v, at) => emit({ type: 'setUpgradeCount', lines: at.step.lines, count: v, exact: true }, at.text);
    const setArgs = (args, at) => emit({ type: 'update', line: at.step.lines[0], args }, at.text);
    // The steps of a tower name it by ID, so they change with it.
    const setTowerId = (v, at, previous) => emit({ type: 'renameTower', from: previous, to: v == null ? '' : v, line: at.step.lines[0] }, at.text);
    const selectedSteps = () => S.steps.filter((s) => S.sel.has(s.key));
    const linesOf = (steps) => [...new Set(steps.flatMap((s) => s.lines))].sort((a, b) => a - b);

    function actDuplicate() {
      const steps = selectedSteps();
      if (steps.length) emit({ type: 'duplicate', lines: linesOf(steps) });
    }
    function moveBefore(dir) {
      const idx = S.steps.map((s, i) => (S.sel.has(s.key) ? i : -1)).filter((i) => i >= 0);
      if (!idx.length || filtersOn()) return undefined;
      if (dir < 0) {
        const first = idx[0];
        return first === 0 ? undefined : S.steps[first - 1].lines[0];
      }
      const last = idx[idx.length - 1];
      if (last >= S.steps.length - 1) return undefined;
      const after = S.steps[last + 2];
      return after ? after.lines[0] : null;
    }
    function actMove(dir) {
      const before = moveBefore(dir);
      if (before === undefined) return;
      emit({ type: 'move', lines: linesOf(selectedSteps()), before });
    }
    // cascade: false deletes just these steps, whatever uses them (the tower of a placement is not asked about).
    // land: false leaves nothing selected afterwards instead of the step that took the place (a delete that came from the map).
    function actDelete(steps = selectedSteps(), { cascade = true, land = true } = {}) {
      if (!steps.length) return undefined;
      const { text, model } = S;
      const index = land ? S.order.findIndex((r) => r.key === steps[0].key) : -1;
      const picked = linesOf(steps);
      if (!cascade && text !== null && opts.mayRemove && !opts.mayRemove(text, { type: 'remove', lines: picked })) return undefined;
      const towers = [];
      const others = new Set();
      // The lines that are not understood and go too name nobody afterwards.
      const raws = steps.filter((s) => s.kind === 'raw').flatMap((s) => s.lines);
      const without = text === null ? null : text.split('\n').map((l, i) => (raws.includes(i + 1) ? l.replace(/[^\r]+/, '') : l)).join('\n');
      for (const s of steps) {
        if (!cascade || s.kind !== 'place') continue;
        const id = towerRef(s, formOf(s.command));
        // The same refusal whether the tower goes alone or with other steps.
        if (id && without !== null && opts.mayRemove && !opts.mayRemove(without, { type: 'removeTower', id, line: s.lines[0] })) return undefined;
        const users = id ? usersOf(id, s) : [];
        const outside = users.filter((n) => !picked.includes(n));
        if (outside.length) towers.push({ id, line: s.lines[0], lines: [...s.lines, ...users] });
        outside.forEach((n) => others.add(n));
      }
      // Always one operation, so one undo brings all of it back.
      const finish = () => {
        // The key of a row that goes is the key of the row that takes its place: it must not stay selected.
        if (index < 0) clearSelection(false);
        S.afterDelete = index < 0 ? null : { index };
        const [tower] = towers;
        if (towers.length === 1 && picked.every((n) => tower.lines.includes(n))) emit({ type: 'removeTower', id: tower.id, line: tower.line }, text);
        else emit({ type: 'remove', lines: [...picked, ...others].sort((a, b) => a - b) }, text);
      };
      if (!towers.length) {
        finish();
        return undefined;
      }
      const total = others.size;
      const title = towers.length === 1 ? `Delete ${towers[0].id}?` : `Delete ${towers.length} towers?`;
      const body = `${plural(total, 'other step')} use ${towers.length === 1 ? 'this tower' : 'these towers'} and will be deleted with ${towers.length === 1 ? 'it' : 'them'}.`;
      const ask = opts.onConfirm ? opts.onConfirm({ title, body, confirmLabel: `Delete tower and ${plural(total, 'step')}`, danger: true }) : Promise.resolve(true);
      return Promise.resolve(ask).then((ok) => {
        if (!ok || S.destroyed) return;
        // What was confirmed is what was counted then.
        if (isPainted(text, model)) finish();
        else setStatus('The steps changed meanwhile, so nothing was deleted. Try again.');
      });
    }
    function actRemoveLoose() {
      const lines = looseLines(S.steps);
      if (!S.model || !lines.length) return;
      const op = { type: 'remove', lines };
      if (S.text !== null && opts.mayRemove && !opts.mayRemove(S.text, op)) return;
      // Rows are keyed by line number: what stays selected would name whichever step slides into its line.
      clearSelection(false);
      emit(op);
    }
    const stepAtLine = (line) => S.steps.find((s) => s.lines.includes(Number(line))) || null;
    // From the map: the step written at `line` goes alone, wherever the filters have the row.
    function deleteStep(line) {
      const step = stepAtLine(line);
      if (!step || !S.model) return false;
      actDelete([step], { cascade: false, land: false });
      return true;
    }
    // From the map: the tower placed at `line` with every step of its life, as one operation (one undo).
    function deleteTower(line) {
      const place = stepAtLine(line);
      const id = place && place.kind === 'place' ? towerRef(place, formOf(place.command)) : '';
      if (!id || !S.model) return false;
      const op = { type: 'removeTower', id, line: place.lines[0], earlier: true };
      if (S.text !== null && opts.mayRemove && !opts.mayRemove(S.text, op)) return false;
      // As a delete from the map: nothing is selected afterwards, so a Delete in the list cannot take an unrelated step.
      clearSelection(false);
      emit(op);
      return true;
    }
    // From the map: a step of `command` after `after` with these arguments. A step that needs a point asks for it first.
    function addStep(command, o = {}) {
      const form = formOf(command);
      if (!S.model || !form) return false;
      const args = { ...(o.args || {}) };
      const place = o.after === undefined || o.after === null ? {} : { after: o.after };
      const pointField = (form.fields || []).find((f) => f.type === 'point');
      if (pointField) {
        if (!opts.onPickPoint) return false;
        opts.onPickPoint({ command: form.command, field: pointField.name, step: null, ...place, args, ...(o.only ? { only: o.only } : {}) });
        return true;
      }
      emit({ type: 'insert', ...place, command: form.command, args: { ...(form.defaults || {}), ...args } });
      return true;
    }
    // quiet: the line only repeats what the chips and Issues say, so it is not shown (the text stays for the tests and for later).
    function setStatus(text, quiet) {
      status.hidden = !!quiet || text === '';
      if (text === S.statusText) return;
      S.statusText = text;
      status.textContent = text;
    }

    // ----- selection -----
    function recOf(node) {
      const r = upTo(node, rootEl, (n) => n.dataset && n.dataset.key !== undefined);
      return r ? S.rows.get(r.dataset.key) || null : null;
    }
    function reportSelect() {
      const rec = S.active && S.sel.has(S.active) ? S.rows.get(S.active) : null;
      if (opts.onSelect) opts.onSelect(rec ? rec.step : null);
    }
    function setSel(keys, active, emitSel) {
      S.sel = new Set(keys);
      S.active = active;
      S.afterDelete = null;
      S.wantField = false;
      syncAll();
      if (emitSel) reportSelect();
    }
    function clearSelection(emitSel) {
      S.collapsed = false;
      setSel([], S.active, emitSel);
    }
    function choose(rec, mode) {
      const key = rec.key;
      if (mode === 'toggle') {
        const next = new Set(S.sel);
        if (next.has(key)) next.delete(key);
        else next.add(key);
        S.anchor = key;
        S.collapsed = false;
        setSel(next, key, true);
      } else if (mode === 'range' && S.anchor && S.rows.has(S.anchor)) {
        const a = S.order.indexOf(S.rows.get(S.anchor));
        const b = S.order.indexOf(rec);
        const [lo, hi] = a < b ? [a, b] : [b, a];
        S.collapsed = false;
        setSel(S.order.slice(lo, hi + 1).map((r) => r.key), key, true);
      } else {
        const same = S.sel.size === 1 && S.sel.has(key);
        S.anchor = key;
        S.collapsed = same ? !S.collapsed : false;
        setSel([key], key, true);
      }
    }

    // ----- rows -----
    function buildDivider(step) {
      const rec = { key: step.key, shape: 'div', sig: '', step, inner: [], sel: false, open: false, tab: null };
      const row = el('div', 'sl-divider');
      row.setAttribute('role', 'row');
      row.dataset.key = step.key;
      row.setAttribute('tabindex', '-1');
      const cell = attrs(el('div', 'sl-div-cell'), { role: 'gridcell' });
      rec.line = el('span', 'sl-rule');
      rec.label = el('span', 'sl-div-label');
      cell.append(rec.line, rec.label, el('span', 'sl-rule'));
      row.appendChild(cell);
      rec.el = row;
      return rec;
    }
    function patchDivider(rec, step) {
      const bare = (t) => t.replace(/^[\s\-=_*~]+|[\s\-=_*~]+$/g, '').replace(/^\(\s*([\s\S]*?)\s*\)$/, '$1').trim();
      const text = step.kind === 'note' ? step.comment || step.text.replace(/^\s*(\/\/+|#+|;+)\s*/, '') : bare(step.text);
      rec.label.textContent = text;
      rec.label.hidden = text === '';
      rec.el.classList.toggle('is-bare', text === '');
      rec.el.classList.toggle('is-note', step.kind === 'note');
      rec.el.setAttribute('aria-label', step.kind === 'note' ? `Note: ${text}` : text ? `Divider: ${text}` : 'Divider');
    }

    function buildRow(step) {
      const rec = { key: step.key, shape: 'step', n: (uid += 1), sig: '', step, inner: [], sel: false, open: false, tab: null, inline: null, detail: null };
      const row = el('div', 'sl-row');
      row.setAttribute('role', 'row');
      row.dataset.key = step.key;
      row.setAttribute('tabindex', '-1');
      const cell = (cls) => attrs(el('div', cls), { role: 'gridcell' });
      rec.numCell = cell('sl-cell sl-handle');
      rec.num = el('span', 'sl-num');
      rec.numCell.setAttribute('title', 'Drag to reorder. Keyboard: Alt+Up or Alt+Down.');
      rec.numCell.appendChild(rec.num);
      rec.markCell = cell('sl-cell sl-mark');
      rec.swatch = el('span', 'sl-swatch');
      rec.img = attrs(el('img', 'sl-portrait'), { alt: '' });
      rec.img.addEventListener('error', () => {
        rec.img.hidden = true;
        rec.glyph.hidden = false;
      });
      rec.glyph = el('span', 'sl-glyph');
      rec.swatch.append(rec.img, rec.glyph);
      rec.markCell.appendChild(rec.swatch);
      rec.textCell = cell('sl-cell sl-text');
      rec.verb = el('span', 'sl-verb');
      rec.subj = el('span', 'sl-subj');
      rec.det = el('span', 'sl-det');
      rec.tag = el('span', 'sl-tag');
      rec.rep = el('span', 'sl-replay');
      rec.rep.hidden = true;
      rec.repText = el('span', 'sl-replay-text');
      // The reason, for a screen reader only: clipped, not display:none, so it is still read.
      rec.repWhy = el('span', 'sl-sr');
      rec.repWhy.hidden = true;
      rec.rep.append(rec.repText, rec.repWhy);
      rec.l1 = el('div', 'sl-l1');
      rec.l1.append(rec.verb, ' ', rec.subj);
      rec.l2 = el('div', 'sl-l2');
      rec.l2.append(rec.det, ' ', rec.tag, ' ', rec.rep);
      rec.textCell.append(rec.l1, ' ', rec.l2);
      rec.ctlCell = cell('sl-cell sl-ctl');
      rec.lineCell = cell('sl-cell sl-line');
      rec.lineCell.hidden = true;
      rec.issue = el('div', 'sl-issue');
      rec.issue.hidden = true;
      rec.msg = attrs(el('div', 'sl-msg'), { role: 'alert' });
      rec.msg.hidden = true;
      rec.lineCell.append(rec.issue, rec.msg);
      rec.detailCell = cell('sl-cell sl-detail');
      rec.detailCell.hidden = true;
      row.append(rec.numCell, rec.markCell, rec.textCell, rec.ctlCell, rec.lineCell, rec.detailCell);
      rec.el = row;
      return rec;
    }
    const say = (rec, text) => {
      rec.msg.textContent = text;
      rec.msg.hidden = !text;
      refreshLine(rec);
    };
    function refreshLine(rec) {
      rec.lineCell.hidden = rec.issue.hidden && rec.msg.hidden;
    }
    const registerInner = (rec, node) => {
      rec.inner.push(node);
      node.setAttribute('tabindex', rec.tab ? '0' : '-1');
    };
    const backToRow = (rec) => () => {
      if (rec.el.focus) rec.el.focus({ preventScroll: true });
    };

    function inlineSpec(step, view) {
      const form = view.form;
      if (step.kind === 'upgrade') return { type: 'upgrade' };
      if (!form) return null;
      if (step.kind === 'wait') {
        const f = form.fields.find((x) => x.type === 'ms');
        if (f) return { type: 'ms', field: f };
      }
      if (step.kind === 'dj' || step.kind === 'target') {
        const f = form.fields.find((x) => x.type === 'choice');
        if (f) return { type: 'choice', field: f };
      }
      return null;
    }
    const BRANCHES = [{ value: 'top', label: 'Top' }, { value: 'bottom', label: 'Bottom' }];
    const choiceList = (f) => (f.choices || []).map((c) => (typeof c === 'object' ? { value: String(c.value), label: String(c.label != null ? c.label : c.value) } : { value: String(c), label: String(c) }));

    function buildInline(rec, step, view) {
      rec.inner = rec.inner.filter((n) => !rec.ctlCell.contains(n));
      rec.ctlCell.replaceChildren();
      rec.inline = null;
      const spec = inlineSpec(step, view);
      // The CSS keeps the text clear of the floating controls by this width class.
      if (spec) rec.el.setAttribute('data-ctl', spec.type);
      else rec.el.removeAttribute('data-ctl');
      if (!spec) return;
      const inline = { type: spec.type, field: spec.field };
      if (spec.type === 'upgrade') {
        const box = el('div', 'sl-stepper');
        box.setAttribute('role', 'group');
        box.setAttribute('aria-label', 'Upgrade count');
        const minus = button('', 'minus', 'btn quiet sl-step-btn', () => emit({ type: 'setUpgradeCount', lines: rec.step.lines, count: Math.max(1, (rec.step.count || 1) - 1) }), { 'aria-label': 'One fewer upgrade' });
        const plus = button('', 'plus', 'btn quiet sl-step-btn', () => emit({ type: 'setUpgradeCount', lines: rec.step.lines, count: (rec.step.count || 1) + 1 }), { 'aria-label': 'One more upgrade' });
        const input = attrs(el('input', 'sl-n'), { type: 'text', inputmode: 'numeric', 'aria-label': 'Upgrade count', autocomplete: 'off' });
        const binder = bindCommit(input, {
          ...ownerOf(rec, (s) => s.count || 1),
          parse: (raw) => parseWhole(raw, { min: 1, max: 99 }),
          commit: setCount,
          say: (t) => say(rec, t),
          back: backToRow(rec),
          stay: true,
          typing: opts.onTyping,
        });
        box.append(minus, input, plus);
        rec.ctlCell.appendChild(box);
        [minus, input, plus].forEach((n) => registerInner(rec, n));
        Object.assign(inline, { minus, binder, entry: input });
      } else if (spec.type === 'ms') {
        const f = spec.field;
        const input = attrs(el('input', 'sl-n sl-ms'), { type: 'text', inputmode: 'numeric', 'aria-label': f.label || 'Time in milliseconds', autocomplete: 'off' });
        const binder = bindCommit(input, {
          ...ownerOf(rec, (s) => s.args[f.name]),
          parse: (raw) => parseWhole(raw, { min: f.min != null ? f.min : 0, max: f.max, optional: f.optional }),
          commit: (v, at) => setArgs({ [f.name]: v }, at),
          say: (t) => say(rec, t),
          back: backToRow(rec),
          stay: true,
          typing: opts.onTyping,
        });
        rec.ctlCell.append(input, el('span', 'sl-unit', 'ms'));
        registerInner(rec, input);
        inline.binder = binder;
        inline.entry = input;
      } else {
        const f = spec.field;
        const sel = attrs(el('select', 'sl-pick-sel'), { 'aria-label': f.label || 'Option' });
        inline.binder = bindSelect(sel, { ...ownerOf(rec, (s) => s.args[f.name]), items: () => choiceList(f), commit: (v, at) => setArgs({ [f.name]: v }, at) });
        rec.ctlCell.appendChild(sel);
        registerInner(rec, sel);
        inline.entry = sel;
      }
      rec.inline = inline;
    }
    function syncInline(rec, step) {
      const inl = rec.inline;
      if (!inl) return;
      if (inl.type === 'upgrade') {
        inl.minus.disabled = (step.count || 1) <= 1;
        inl.minus.setAttribute('title', inl.minus.disabled ? 'One upgrade is the minimum. Use Delete to remove the step.' : 'One fewer upgrade');
      }
      inl.binder.sync(S.restoring);
    }

    // The replay state of a row. The caller words it. A row grouping several lines shows the worst of those that are in
    // the map: bad, then warn, then pending (no tone), and ok only when all of them are ok; the first line wins a tie.
    // When the lines differ, the text carries how many are ok ("pending · 2/3").
    const TONE_RANK = { bad: 3, warn: 2, ok: 0 };
    const rankOf = (tone) => (tone in TONE_RANK ? TONE_RANK[tone] : 1);
    function replayFor(rec) {
      if (!S.replay || rec.shape !== 'step') return null;
      const list = [];
      for (const line of rec.step.lines || []) {
        const e = S.replay.get(line);
        if (e && e.text) list.push(e);
      }
      if (!list.length) return null;
      let best = list[0];
      for (const e of list) if (rankOf(e.tone) > rankOf(best.tone)) best = e;
      const same = list.every((e) => e.text === best.text && (e.tone || '') === (best.tone || ''));
      if (same) return best;
      const done = list.filter((e) => e.tone === 'ok').length;
      return { ...best, text: `${best.text} · ${done}/${list.length}` };
    }
    // Touches the DOM only when what it shows changed, so a replay that reports every step costs nothing per row.
    function paintReplay(rec) {
      if (rec.shape !== 'step') return;
      const e = replayFor(rec);
      const sig = e ? JSON.stringify([e.text, e.tone || '', e.title || '']) : '';
      if (sig === rec.repSig) return;
      rec.repSig = sig;
      rec.rep.hidden = !e;
      rec.repText.textContent = e ? String(e.text) : '';
      rec.repWhy.textContent = e && e.title ? String(e.title) : '';
      rec.repWhy.hidden = !(e && e.title);
      if (e) {
        rec.rep.setAttribute('data-tone', e.tone || '');
        if (e.title) rec.rep.setAttribute('title', String(e.title));
        else rec.rep.removeAttribute('title');
      } else {
        rec.rep.removeAttribute('data-tone');
        rec.rep.removeAttribute('title');
      }
    }
    function setReplay(entries) {
      if (S.destroyed) return;
      S.replay = entries instanceof Map ? entries : null;
      for (const rec of S.rows.values()) paintReplay(rec);
    }

    function patchStep(rec, step, view) {
      const d = view.d;
      rec.num.textContent = String(view.num);
      rec.verb.textContent = d.verb || '';
      rec.subj.textContent = d.subject || '';
      rec.det.textContent = d.detail || '';
      rec.subj.hidden = !d.subject;
      rec.det.hidden = !d.detail;
      rec.tag.textContent = view.tag;
      rec.tag.hidden = !view.tag;
      rec.tag.setAttribute('title', step.runs === 'macro' ? 'The macro runs this step; the replay skips it.' : step.runs === 'no' ? 'The macro does not understand this line, so it will not run it.' : '');
      rec.textCell.setAttribute('title', [d.verb, d.subject, d.detail].filter(Boolean).join(' '));
      rec.swatch.style.setProperty('--slot', view.color || 'transparent');
      rec.swatch.classList.toggle('has-slot', !!view.color);
      if (view.portrait) {
        rec.img.setAttribute('src', view.portrait);
        rec.img.hidden = false;
      } else {
        rec.img.hidden = true;
      }
      // With a portrait the bold verb says the type; without one the square carries the icon of the type.
      rec.glyph.replaceChildren(icon(KIND_ICON[step.kind] || 'dot'));
      rec.glyph.hidden = !!view.portrait;
      const issues = step.issues || [];
      // An error first, then a warning; a note (level info, such as the Re-enforcements a strategy needs) is the last to show.
      const worst = issues.find((i) => i.level === 'error') || issues.find((i) => i.level === 'warn') || issues[0];
      rec.issue.hidden = !worst;
      rec.issue.replaceChildren();
      if (worst) {
        const look = worst.level === 'error' ? 'error' : worst.level === 'info' ? 'info' : 'warn';
        rec.issue.className = `sl-issue is-${look}`;
        rec.issue.append(icon(look), el('span', 'sl-issue-text', issues.length > 1 ? `${worst.message} (+${issues.length - 1} more)` : worst.message));
        rec.issue.setAttribute('title', issues.map((i) => i.message).join('\n'));
      }
      if (worst && issues.some((i) => i.code === 'in_no_build_zone')) rec.issue.setAttribute('data-link', 'map');
      else rec.issue.removeAttribute('data-link');
      refreshLine(rec);
      const wantInline = JSON.stringify([step.kind, step.command, step.kind === 'upgrade' ? 'u' : '']);
      if (rec.inlineSig !== wantInline) {
        rec.inlineSig = wantInline;
        buildInline(rec, step, view);
      }
      syncInline(rec, step);
      if (rec.open) syncDetail(rec, step, view);
    }

    // ----- detail form -----
    function buildDetail(rec, step, view) {
      const cell = rec.detailCell;
      cell.replaceChildren();
      const d = { command: step.command, kind: step.kind, ctl: [], first: null, syncs: [], binders: [] };
      const form = view.form;
      const addCtl = (n) => {
        d.ctl.push(n);
        if (!d.first) d.first = n;
      };
      const fieldsBox = el('div', 'sl-fields');
      const labelFor = (text, node, cls) => {
        node.id = `sl${inst}-${rec.n}-${(uid += 1)}`;
        const l = el('label', cls || 'sl-flabel', text);
        l.setAttribute('for', node.id);
        return l;
      };
      const wrap = (cls) => el('div', `sl-field ${cls || ''}`.trim());

      const typed = (inputs, value, parse, commit) => {
        const binder = bindCommit(inputs, { ...ownerOf(rec, value), parse, commit, say: (t) => say(rec, t), back: backToRow(rec), stay: true, typing: opts.onTyping });
        d.binders.push(binder);
        d.syncs.push(() => binder.sync(S.restoring));
      };
      const numberInput = (w, labelText, name, placeholder) => {
        const input = attrs(el('input', 'sl-input sl-num-input'), { type: 'text', inputmode: 'numeric', autocomplete: 'off', 'data-field': name });
        if (placeholder) input.setAttribute('placeholder', placeholder);
        w.append(labelFor(labelText, input), input);
        addCtl(input);
        return input;
      };
      const numeric = (w, f, name, value, commit, labelText) => typed(numberInput(w, labelText, name, f.placeholder), value, (raw) => parseWhole(raw, f), commit);
      const textual = (w, f, value, commit, labelText, cls) => {
        const input = attrs(el('input', `sl-input ${cls || ''}`.trim()), { type: 'text', autocomplete: 'off', spellcheck: 'false' });
        w.append(labelFor(labelText, input), input);
        addCtl(input);
        typed(input, value, (raw) => (raw.trim() === '' && !f.optional && !f.allowEmpty ? { ok: false, why: 'This field cannot be empty.' } : { ok: true, value: raw.trim() === '' ? null : raw.trim() }), commit);
        return input;
      };

      // What the row already edits (count, time, choice) is not repeated here: each value has one control.
      const onRow = inlineSpec(step, view);
      if (form && step.kind !== 'raw') {
        if (form.hint) cell.appendChild(el('p', 'sl-hint', form.hint));
        for (const f of form.fields || []) {
          if (step.kind === 'upgrade' && f.name === 'amount') continue;
          if (onRow && onRow.field === f) continue;
          const w = wrap(f.type === 'point' || f.type === 'text' ? 'is-wide' : '');
          const label = f.label || f.name;
          if (f.type === 'point') {
            const group = attrs(el('div', 'sl-point'), { role: 'group', 'aria-label': label });
            w.append(el('span', 'sl-flabel', label), group);
            const limits = (axis) => {
              const max = axis === 'x' ? f.maxX : f.maxY;
              return { min: f.min, max: max != null ? max : f.max, optional: f.optional };
            };
            const axes = ['x', 'y'].map((axis) => {
              const sub = el('div', 'sl-axis');
              group.appendChild(sub);
              return { axis, input: numberInput(sub, axis.toUpperCase(), `${f.name}.${axis}`) };
            });
            if (f.optional) {
              // Half a point is not a step, so the two are one value: confirmed with Enter in either, or on leaving both.
              typed(axes.map((a) => a.input), (s) => axes.map((a) => (s.args[a.axis] != null ? s.args[a.axis] : '')).join('\n'), (raw) => {
                const both = raw.split('\n').map((v, i) => parseWhole(v, limits(axes[i].axis)));
                const bad = both.find((r) => !r.ok);
                if (bad) return bad;
                const value = both.map((r) => r.value);
                return (value[0] === null) === (value[1] === null) ? { ok: true, value } : { ok: false, why: 'Give both X and Y, or neither.' };
              }, ([x, y], at) => setArgs({ x, y }, at));
            } else axes.forEach(({ axis, input }) => typed(input, (s) => s.args[axis], (raw) => parseWhole(raw, limits(axis)), (v, at) => setArgs({ [axis]: v }, at)));
            const pickBtn = button('Pick on map', 'target', 'btn tiny sl-pick-btn', () => {
              if (opts.onPickPoint) opts.onPickPoint({ command: rec.step.command, field: f.name, step: rec.step });
            }, { 'aria-pressed': 'false' });
            group.appendChild(pickBtn);
            addCtl(pickBtn);
            d.pickBtn = pickBtn;
          } else if ((f.type === 'int' || f.type === 'ms') && f.ui !== 'branch') {
            numeric(w, f, f.name, (s) => s.args[f.name], (v, at) => setArgs({ [f.name]: v }, at), label);
          } else if (f.type === 'choice' || f.type === 'tower' || f.type === 'slot' || f.ui === 'branch') {
            const sel = attrs(el('select', 'sl-select'), { 'data-field': f.name });
            w.append(labelFor(label, sel), sel);
            const items = () => {
              if (f.ui === 'branch') return BRANCHES;
              if (f.type === 'choice') return choiceList(f);
              if (f.type === 'tower') {
                const list = S.model ? S.model.towers || [] : [];
                return list.filter((t) => towerAllowed(f.towerFilter, t)).map((t) => ({ value: t.id, label: `${t.id} · ${t.name}${t.sold ? ' (sold)' : ''}` }));
              }
              const lo = f.min != null ? f.min : 1;
              const hi = f.max != null ? f.max : 5;
              const out = [];
              for (let n = lo; n <= hi; n += 1) out.push({ value: String(n), label: S.model && S.model.loadout && S.model.loadout[n - 1] ? `${n} · ${S.model.loadout[n - 1]}` : String(n) });
              return out;
            };
            // The branch of an upgrade is a number in the file: 2 is the bottom path, and 0, 1 or no value buy the top one. The select
            // only changes it when the side changes, so a line that already buys the top path is never rewritten.
            const value = f.ui === 'branch' ? (s) => (Number(s.args[f.name]) === 2 ? 'bottom' : 'top') : (s) => s.args[f.name];
            const commit = (v, at) => {
              if (f.ui === 'branch') setArgs({ [f.name]: v === 'bottom' ? 2 : 1 }, at);
              // The ID that was made from the tower name follows the slot, in the same edit (the model decides which IDs those are).
              else if (f.type === 'slot' && at.step.kind === 'place') emit({ type: 'setSlot', line: at.step.lines[0], slot: Number(v) }, at.text);
              else setArgs({ [f.name]: f.type === 'slot' ? Number(v) : v }, at);
            };
            const binder = bindSelect(sel, { ...ownerOf(rec, value), items, commit });
            addCtl(sel);
            d.binders.push(binder);
            d.syncs.push(() => binder.sync(S.restoring));
          } else if (f.type === 'bool') {
            const box = attrs(el('input', 'sl-check'), { type: 'checkbox', 'data-field': f.name });
            const l = labelFor(label, box, 'sl-check-label');
            w.append(box, l);
            box.addEventListener('change', () => setArgs({ [f.name]: box.checked }, { step: rec.step, text: S.text }));
            addCtl(box);
            d.syncs.push(() => { box.checked = isOn(rec.step.args[f.name]); });
          } else if (f.type === 'towerName') {
            const input = textual(w, f, (s) => s.args[f.name], (v, at) => setArgs({ [f.name]: v }, at), label);
            input.setAttribute('data-field', f.name);
            const list = el('datalist');
            list.id = `sl${inst}-${rec.n}-names-${f.name}`;
            const names = [...new Set([...(S.model && S.model.towers ? S.model.towers.map((t) => t.name) : []), ...(S.model && S.model.loadout ? S.model.loadout : []), ...(f.choices || [])])];
            names.forEach((nm) => { const o = el('option'); o.value = nm; list.appendChild(o); });
            input.setAttribute('list', list.id);
            w.appendChild(list);
          } else {
            const commit = step.kind === 'place' && f.name === 'id' ? setTowerId : (v, at) => setArgs({ [f.name]: v }, at);
            const input = textual(w, f, (s) => s.args[f.name], commit, label, f.type === 'key' ? 'sl-key' : '');
            input.setAttribute('data-field', f.name);
          }
          fieldsBox.appendChild(w);
        }
        if (fieldsBox.children.length) cell.appendChild(fieldsBox);
      } else {
        const w = wrap('is-wide');
        textual(w, { allowEmpty: step.kind === 'note' || step.kind === 'separator' }, (s) => s.text, (v, at) => emit({ type: 'setText', line: at.step.lines[0], text: v == null ? '' : v }, at.text), step.kind === 'raw' ? 'Line as text' : 'Line', 'sl-raw');
        fieldsBox.appendChild(w);
        cell.appendChild(fieldsBox);
      }
      const actions = el('div', 'sl-actions');
      // Icon-only so the four fit one row in a 300 px panel; the name is the aria-label and the title.
      d.up = button('', 'up', 'btn tiny quiet sl-move', () => actMove(-1), { 'aria-label': 'Move up', title: 'Move up' });
      d.down = button('', 'down', 'btn tiny quiet sl-move', () => actMove(1), { 'aria-label': 'Move down', title: 'Move down' });
      const dup = button('Duplicate', 'copy', 'btn tiny quiet', () => actDuplicate());
      const del = button('Delete', 'trash', 'btn tiny quiet danger-quiet', () => actDelete());
      actions.append(dup, del, d.up, d.down);
      [dup, del, d.up, d.down].forEach((b) => d.ctl.push(b));
      cell.appendChild(actions);
      rec.detail = d;
      syncDetail(rec, step, view);
    }
    function syncDetail(rec, step, view) {
      const d = rec.detail;
      if (!d || d.command !== step.command || d.kind !== step.kind) {
        if (rec.open) buildDetail(rec, step, view);
        return;
      }
      d.syncs.forEach((fn) => fn());
      const mb = moveBefore(-1);
      d.up.disabled = mb === undefined || S.sel.size !== 1;
      d.down.disabled = moveBefore(1) === undefined || S.sel.size !== 1;
      const why = filtersOn() ? 'Reordering is off while a filter is on.' : '';
      d.up.setAttribute('title', why || 'Move up');
      d.down.setAttribute('title', why || 'Move down');
      if (d.pickBtn) d.pickBtn.setAttribute('aria-pressed', S.picking ? 'true' : 'false');
    }

    // ----- state of a row (selected, open, tab stop) -----
    function syncRow(rec) {
      const sel = S.sel.has(rec.key);
      const open = sel && S.sel.size === 1 && !S.collapsed && rec.shape === 'step';
      const tab = S.active && S.rows.has(S.active) ? S.active === rec.key : rec === S.order[0];
      if (rec.sel !== sel) {
        rec.sel = sel;
        rec.el.classList.toggle('is-sel', sel);
        rec.el.setAttribute('aria-selected', sel ? 'true' : 'false');
      }
      if (rec.tab !== tab) {
        rec.tab = tab;
        rec.el.setAttribute('tabindex', tab ? '0' : '-1');
        rec.inner.forEach((n) => n.setAttribute('tabindex', tab ? '0' : '-1'));
      }
      if (rec.shape !== 'step') return;
      if (rec.open !== open) {
        rec.open = open;
        rec.el.classList.toggle('is-open', open);
        rec.el.setAttribute('aria-expanded', open ? 'true' : 'false');
        rec.detailCell.hidden = !open;
        if (open) buildDetail(rec, rec.step, rec.view);
        else {
          rec.detailCell.replaceChildren();
          rec.detail = null;
          say(rec, '');
        }
      }
    }
    function syncAll() {
      S.order.forEach(syncRow);
      if (S.order.length === 0 && S.sel.size) S.sel = new Set();
      const n = S.sel.size;
      multibar.hidden = n < 2;
      if (n >= 2) {
        multiCount.textContent = `${n} selected`;
        mbUp.disabled = moveBefore(-1) === undefined;
        mbDown.disabled = moveBefore(1) === undefined;
        const why = filtersOn() ? 'Reordering is off while a filter is on.' : '';
        mbUp.setAttribute('title', why);
        mbDown.setAttribute('title', why);
      }
      if (n === 1) {
        const rec = S.rows.get([...S.sel][0]);
        if (rec && rec.open && rec.detail) syncDetail(rec, rec.step, rec.view);
      }
    }

    // ----- render -----
    function refreshTowerSelect() {
      const towers = S.model && S.model.towers ? S.model.towers : [];
      const sig = JSON.stringify(towers.map((t) => [t.id, t.name]));
      if (sig === S.towerSig) return;
      S.towerSig = sig;
      const items = [{ value: '', label: 'All towers' }, ...towers.map((t) => ({ value: t.id, label: `${t.id} · ${t.name}` }))];
      if (S.filters.tower && !towers.some((t) => t.id === S.filters.tower)) S.filters.tower = '';
      fillSelect(towerSel, items, S.filters.tower);
    }
    function showEmpty(kind) {
      if (S.emptyKind === kind) {
        empty.hidden = kind === '';
        return;
      }
      S.emptyKind = kind;
      empty.replaceChildren();
      empty.hidden = kind === '';
      if (kind === 'none') {
        empty.append(el('p', 'sl-empty-title', 'No strategy open'), el('p', 'sl-empty-text', 'Open a .strat file to see its steps here.'));
      } else if (kind === 'steps') {
        empty.append(el('p', 'sl-empty-title', 'This strategy has no steps yet'), el('p', 'sl-empty-text', 'Add the first step to start the order of the match.'), button('Add step', 'plus', 'btn primary', () => openMenu()));
      } else if (kind === 'filter') {
        empty.append(el('p', 'sl-empty-title', 'No steps match'), el('p', 'sl-empty-text', 'Nothing fits the current filters.'), button('Clear filters', 'x', 'btn', () => {
          S.filters = { tower: '', issues: false, text: '', kind: '' };
          search.value = '';
          towerSel.value = '';
          refilter();
        }));
      }
    }
    function removeRec(rec) {
      if (rec.el.parentNode) rec.el.parentNode.removeChild(rec.el);
      S.rows.delete(rec.key);
    }

    function render(model, source) {
      if (S.destroyed) return;
      const active = typeof document !== 'undefined' ? document.activeElement : null;
      const hadFocus = !!active && rootEl.contains(active);
      const focusKey = hadFocus ? (recOf(active) || {}).key : null;
      const prevStep = S.sel.size === 1 && S.active ? S.rows.get(S.active) : null;
      const prevSig = prevStep ? prevStep.sig : null;
      const hadSel = S.sel.size > 0;
      const text = typeof source === 'string' ? source : null;
      const changed = !isPainted(text, model || null);
      // The rows are the same elements with other steps: what is being dragged is not what was taken any more.
      if (changed) endDrag(false);
      if (!model) closeMenu(false);

      S.model = model || null;
      S.text = text;
      S.steps = model && Array.isArray(model.steps) ? model.steps : [];
      S.towers = new Map((model && model.towers ? model.towers : []).map((t) => [t.id, t]));
      refreshTowerSelect();

      const items = [];
      let n = 0;
      let issueCount = 0;
      let total = 0;
      const kinds = { place: 0, upgrade: 0, target: 0, utility: 0 };
      const q = S.filters.text.trim().toLowerCase();
      const on = filtersOn();
      for (const step of S.steps) {
        const numbered = !isDivider(step);
        if (numbered) {
          n += 1;
          total += 1;
          kinds[kindOf(step)] += 1;
        }
        if (hasIssue(step)) issueCount += 1;
        const view = viewOf(step, numbered ? n : 0);
        if (on) {
          if (!numbered) continue;
          if (S.filters.tower && view.tid !== S.filters.tower) continue;
          if (S.filters.kind && kindOf(step) !== S.filters.kind) continue;
          if (S.filters.issues && !hasIssue(step)) continue;
          if (q && ![view.d.verb, view.d.subject, view.d.detail, step.comment, step.text].join(' ').toLowerCase().includes(q)) continue;
        }
        items.push({ step, view });
      }

      const wanted = [];
      const keep = new Set();
      for (const { step, view } of items) {
        const shape = isDivider(step) ? 'div' : 'step';
        let rec = S.rows.get(step.key);
        if (rec && rec.shape !== shape) {
          removeRec(rec);
          rec = null;
        }
        if (!rec) {
          rec = shape === 'div' ? buildDivider(step) : buildRow(step);
          S.rows.set(step.key, rec);
        }
        rec.step = step;
        rec.view = view;
        const sig = signature(step, view);
        if (sig !== rec.sig) {
          rec.sig = sig;
          if (shape === 'div') patchDivider(rec, step);
          else patchStep(rec, step, view);
        }
        if (shape === 'step') paintReplay(rec);
        keep.add(step.key);
        wanted.push(rec);
      }
      let cursor = grid.firstChild;
      for (const rec of wanted) {
        if (rec.el === cursor) cursor = cursor.nextSibling;
        else grid.insertBefore(rec.el, cursor);
      }
      while (cursor) {
        const next = cursor.nextSibling;
        grid.removeChild(cursor);
        cursor = next;
      }
      for (const key of [...S.rows.keys()]) if (!keep.has(key)) S.rows.delete(key);
      S.order = wanted;

      // selection: drop what vanished; after a delete, land on the step that took its place
      const alive = [...S.sel].filter((k) => keep.has(k));
      let reselect = false;
      let landed = null;
      if (alive.length !== S.sel.size) S.sel = new Set(alive);
      if (S.active && !keep.has(S.active)) S.active = alive.length ? alive[alive.length - 1] : null;
      const landing = changed ? S.afterDelete : null;
      if (changed) S.afterDelete = null;
      if (landing && wanted.length) {
        const target = wanted[Math.min(landing.index, wanted.length - 1)];
        S.collapsed = true;
        S.sel = new Set([target.key]);
        S.active = target.key;
        S.anchor = target.key;
        reselect = true;
        landed = target;
      }
      syncAll();
      if (S.sel.size === 1) {
        const rec = S.rows.get([...S.sel][0]);
        if (rec && rec.open) syncDetail(rec, rec.step, rec.view);
      }

      // states and counters
      showEmpty(!model ? 'none' : !S.steps.length ? 'steps' : !wanted.length ? 'filter' : '');
      grid.hidden = wanted.length === 0;
      addBtn.disabled = !model;
      issuesCount.textContent = String(issueCount);
      issuesBtn.setAttribute('aria-pressed', S.filters.issues ? 'true' : 'false');
      // Only when Issues is the whole view: with another filter on, what it removes would not be what is shown.
      const loose = S.filters.issues && !S.filters.tower && !S.filters.text && !S.filters.kind ? S.steps.filter(isLoose).length : 0;
      looseBar.hidden = loose === 0;
      if (loose) {
        looseLabel.textContent = `Remove ${plural(loose, 'loose step')}`;
        looseText.textContent = loose === 1 ? '1 step names a tower that is never placed.' : `${loose} steps name a tower that is never placed.`;
      }
      else if (active && looseBar.contains(active)) issuesBtn.focus();
      for (const b of kindChips) {
        const value = b.dataset.kind;
        const count = value === '' ? total : kinds[value];
        b._count.textContent = String(count);
        const name = value === '' ? `All steps: ${count}` : `${b._label}, ${plural(count, 'step')}`;
        b.setAttribute('aria-label', name);
        b.setAttribute('title', name);
        b.setAttribute('aria-pressed', S.filters.kind === value ? 'true' : 'false');
        b.disabled = !model;
      }
      const summary = !model ? '' : on ? `Showing ${wanted.length} of ${total} steps. Reordering is off while a filter is on.` : `${plural(total, 'step')}${issueCount ? `, ${plural(issueCount, 'issue')}` : ''}`;
      setStatus(summary, !!model && !on && total > 0);
      if (S.picking) pickBanner.hidden = false;

      if (hadFocus) {
        const cur = document.activeElement;
        if (landed && !toolbar.contains(active)) landed.el.focus({ preventScroll: true });
        else if (!cur || !rootEl.contains(cur)) {
          const rec = (focusKey && S.rows.get(focusKey)) || (S.active && S.rows.get(S.active)) || null;
          if (rec) rec.el.focus({ preventScroll: true });
        }
      }
      if (reselect || (hadSel && S.sel.size === 0) || (S.sel.size === 1 && prevSig !== null && S.rows.get([...S.sel][0]) && S.rows.get([...S.sel][0]).sig !== prevSig)) reportSelect();
    }

    // ----- filters -----
    function refilter() {
      S.collapsed = S.collapsed && S.sel.size === 1;
      render(S.model, S.text);
    }
    search.addEventListener('input', () => {
      S.filters.text = search.value;
      refilter();
    });
    towerSel.addEventListener('change', () => {
      S.filters.tower = towerSel.value;
      refilter();
    });

    // ----- add menu -----
    function afterLine() {
      const steps = selectedSteps();
      if (!steps.length) return undefined;
      return Math.max(...steps[steps.length - 1].lines);
    }
    function chooseForm(form) {
      closeMenu(false);
      if (!S.model) return;
      const after = afterLine();
      const place = after !== undefined ? { after } : {};
      const pointField = (form.fields || []).find((f) => f.type === 'point');
      if (pointField) {
        if (opts.onPickPoint) opts.onPickPoint({ command: form.command, field: pointField.name, step: null, ...place });
        return;
      }
      S.wantField = true;
      emit({ type: 'insert', ...place, command: form.command, args: { ...(form.defaults || {}) } });
    }
    function buildMenu() {
      menuEl = attrs(el('div', 'sl-menu'), { role: 'dialog', 'aria-label': 'Add step' });
      menuEl.hidden = true;
      const input = attrs(el('input', 'sl-menu-search'), { type: 'search', placeholder: 'Search step types', 'aria-label': 'Search step types', autocomplete: 'off' });
      const list = el('div', 'sl-menu-list');
      const emptyMsg = el('p', 'sl-menu-empty', 'No step type matches.');
      emptyMsg.hidden = true;
      menuEl.append(input, list, emptyMsg);
      menuEl._input = input;
      menuEl._list = list;
      menuEl._empty = emptyMsg;
      input.addEventListener('input', filterMenu);
      menuEl.addEventListener('keydown', (ev) => {
        if (ev.key === 'Escape') {
          ev.preventDefault();
          ev.stopPropagation();
          closeMenu(true);
          return;
        }
        if (ev.key !== 'ArrowDown' && ev.key !== 'ArrowUp') return;
        const items = [];
        for (const box of menuEl._list.children) for (const b of box.children) if (b.classList.contains('sl-menu-item') && !b.hidden) items.push(b);
        if (!items.length) return;
        ev.preventDefault();
        const at = items.indexOf(ev.target);
        const next = ev.key === 'ArrowDown' ? (at < 0 ? 0 : Math.min(items.length - 1, at + 1)) : at <= 0 ? -1 : at - 1;
        if (next < 0) input.focus();
        else items[next].focus();
      });
      toolbar.appendChild(menuEl);
    }
    function fillMenu() {
      menuEl._list.replaceChildren();
      const groups = new Map();
      for (const f of forms()) {
        const g = f.group || 'Match';
        if (!groups.has(g)) groups.set(g, []);
        groups.get(g).push(f);
      }
      const names = [...GROUP_ORDER.filter((g) => groups.has(g)), ...[...groups.keys()].filter((g) => !GROUP_ORDER.includes(g))];
      for (const g of names) {
        const box = attrs(el('div', 'sl-menu-group'), { role: 'group', 'aria-label': g });
        box.appendChild(attrs(el('div', 'sl-menu-group-title', g), { 'aria-hidden': 'true' }));
        for (const f of groups.get(g)) {
          const b = el('button', 'sl-menu-item');
          b.setAttribute('type', 'button');
          b.dataset.search = `${f.label} ${f.hint || ''} ${f.command}`.toLowerCase();
          b.append(el('span', 'sl-menu-name', f.label || f.command), el('span', 'sl-menu-hint', f.hint || ''));
          b.addEventListener('click', () => chooseForm(f));
          box.appendChild(b);
        }
        menuEl._list.appendChild(box);
      }
    }
    function filterMenu() {
      const q = menuEl._input.value.trim().toLowerCase();
      let any = false;
      for (const box of menuEl._list.children) {
        let shown = 0;
        for (const b of box.children) {
          if (!b.classList.contains('sl-menu-item')) continue;
          const hit = !q || b.dataset.search.includes(q);
          b.hidden = !hit;
          if (hit) shown += 1;
        }
        box.hidden = shown === 0;
        if (shown) any = true;
      }
      menuEl._empty.hidden = any;
    }
    function onDocDown(ev) {
      if (!S.menuOpen) return;
      if (upTo(ev.target, null, (n) => n === menuEl || n === addBtn)) return;
      closeMenu(false);
    }
    function openMenu(command) {
      if (!S.model) return;
      if (command) {
        const f = forms().find((x) => x.command === command);
        if (f) chooseForm(f);
        return;
      }
      if (!menuEl) buildMenu();
      fillMenu();
      menuEl._input.value = '';
      filterMenu();
      menuEl.hidden = false;
      S.menuOpen = true;
      addBtn.setAttribute('aria-expanded', 'true');
      document.addEventListener('mousedown', onDocDown);
      menuEl._input.focus();
    }
    function closeMenu(refocus) {
      if (!S.menuOpen) return;
      S.menuOpen = false;
      menuEl.hidden = true;
      addBtn.setAttribute('aria-expanded', 'false');
      document.removeEventListener('mousedown', onDocDown);
      if (refocus) addBtn.focus();
    }

    // ----- mouse and keyboard -----
    function rowFocus(rec, mode) {
      choose(rec, mode);
      showRow(rec);
    }
    // The arrows, Home and End: at the end of the list they stay on the same row, and choosing it again would close its form.
    function walkTo(rec, range) {
      if (!range && S.sel.size === 1 && S.sel.has(rec.key)) showRow(rec);
      else rowFocus(rec, range ? 'range' : 'single');
    }
    function showRow(rec) {
      rec.el.focus({ preventScroll: true });
      if (rec.el.scrollIntoView) rec.el.scrollIntoView({ block: 'nearest' });
    }
    // The first field of the open form, or the control of the row when the form has none (a wait has only its time).
    const entryOf = (rec) => (rec.detail && rec.detail.first) || (rec.inline && rec.inline.entry) || null;
    function focusFirstField(rec) {
      if (S.collapsed || !S.sel.has(rec.key) || S.sel.size !== 1) {
        S.collapsed = false;
        setSel([rec.key], rec.key, false);
      }
      const first = entryOf(rec);
      if (first) first.focus();
    }
    listen('click', (ev) => {
      if (S.suppressClick) return;
      if (upTo(ev.target, rootEl, (n) => n === menuEl)) return;
      const rec = recOf(ev.target);
      if (!rec) return;
      if (upTo(ev.target, rec.el, isInteractive) || upTo(ev.target, rec.el, (n) => n === rec.detailCell)) return;
      rowFocus(rec, ev.shiftKey ? 'range' : ev.ctrlKey || ev.metaKey ? 'toggle' : 'single');
      // The issue of a tower that is in a no-build zone leads to it on the map.
      if (opts.onIssue && upTo(ev.target, rec.el, (n) => n === rec.issue) && (rec.step.issues || []).some((i) => i.code === 'in_no_build_zone')) opts.onIssue(rec.step, 'in_no_build_zone');
    });
    listen('keydown', (ev) => {
      const t = ev.target;
      if (upTo(t, rootEl, (n) => n === menuEl)) return;
      if (isField(t)) {
        // Text fields handle their own Esc (restore). Selects, checkboxes and the search box get it here.
        if (ev.key === 'Escape') {
          const owner = recOf(t);
          if (owner) owner.el.focus({ preventScroll: true });
          else if (t === search && search.value) {
            search.value = '';
            S.filters.text = '';
            refilter();
          }
        }
        return;
      }
      const rec = recOf(t);
      if (!rec) return;
      const mod = ev.ctrlKey || ev.metaKey;
      const key = ev.key;
      if (key === 'ArrowDown' || key === 'ArrowUp') {
        if (ev.altKey) {
          ev.preventDefault();
          if (!S.sel.has(rec.key)) choose(rec, 'single');
          actMove(key === 'ArrowUp' ? -1 : 1);
          return;
        }
        const at = S.order.indexOf(rec) + (key === 'ArrowDown' ? 1 : -1);
        const next = S.order[Math.max(0, Math.min(S.order.length - 1, at))];
        ev.preventDefault();
        if (next) walkTo(next, ev.shiftKey);
      } else if (key === 'Home' || key === 'End') {
        ev.preventDefault();
        const next = key === 'Home' ? S.order[0] : S.order[S.order.length - 1];
        if (next) walkTo(next, ev.shiftKey);
      } else if (t === rec.el && key === 'Enter') {
        ev.preventDefault();
        if (!S.sel.has(rec.key) || S.sel.size !== 1) choose(rec, 'single');
        if (rec.shape === 'step') focusFirstField(rec);
      } else if (t === rec.el && key === ' ') {
        ev.preventDefault();
        rowFocus(rec, 'toggle');
      } else if (key === 'Delete' && S.sel.size) {
        ev.preventDefault();
        // Held down it would go on with the step that takes the place; on a button of another row it is not about the selection.
        if (!ev.repeat && (t === rec.el || S.sel.has(rec.key))) actDelete();
      } else if (mod && (key === 'd' || key === 'D') && S.sel.size) {
        ev.preventDefault();
        actDuplicate();
      } else if (key === 'Escape') {
        if (S.sel.size === 1 && !S.collapsed && S.rows.get([...S.sel][0]).shape === 'step') {
          S.collapsed = true;
          syncAll();
          rec.el.focus({ preventScroll: true });
        } else if (S.sel.size) clearSelection(true);
      }
    });

    // ----- drag to reorder -----
    function dropIndex(y) {
      for (let i = 0; i < S.order.length; i += 1) {
        const r = S.order[i].el.getBoundingClientRect();
        if (y < r.top + r.height / 2) return i;
      }
      return S.order.length;
    }
    function updateDrop() {
      const dg = S.drag;
      if (!dg || !dg.active) return;
      const idx = dropIndex(dg.y);
      const marks = dg.keys.map((k) => S.order.indexOf(S.rows.get(k))).sort((a, b) => a - b);
      const contiguous = marks[marks.length - 1] - marks[0] + 1 === marks.length;
      const noop = contiguous && idx >= marks[0] && idx <= marks[marks.length - 1] + 1;
      dg.target = null;
      if (noop || !S.order.length) {
        drop.hidden = true;
        return;
      }
      let before = null;
      for (let i = idx; i < S.order.length; i += 1) {
        if (!dg.keys.includes(S.order[i].key)) {
          before = S.order[i].step.lines[0];
          break;
        }
      }
      dg.target = { before };
      const sr = scroll.getBoundingClientRect();
      const ref = idx < S.order.length ? S.order[idx].el.getBoundingClientRect().top : S.order[S.order.length - 1].el.getBoundingClientRect().bottom;
      drop.style.top = `${ref - sr.top + scroll.scrollTop}px`;
      drop.hidden = false;
    }
    function autoscroll() {
      const dg = S.drag;
      if (!dg || !dg.active) return;
      const sr = scroll.getBoundingClientRect();
      let v = 0;
      if (dg.y < sr.top + EDGE) v = -Math.ceil((sr.top + EDGE - dg.y) / 4);
      else if (dg.y > sr.bottom - EDGE) v = Math.ceil((dg.y - (sr.bottom - EDGE)) / 4);
      if (v) {
        scroll.scrollTop += Math.max(-24, Math.min(24, v));
        updateDrop();
      }
      if (typeof requestAnimationFrame === 'function') dg.raf = requestAnimationFrame(autoscroll);
    }
    function endDrag(commit) {
      const dg = S.drag;
      if (!dg) return;
      document.removeEventListener('pointermove', onDragMove);
      document.removeEventListener('pointerup', onDragUp);
      document.removeEventListener('pointercancel', onDragCancel);
      document.removeEventListener('keydown', onDragKey);
      if (dg.raf && typeof cancelAnimationFrame === 'function') cancelAnimationFrame(dg.raf);
      S.drag = null;
      drop.hidden = true;
      rootEl.classList.remove('is-dragging');
      S.order.forEach((r) => r.el.classList.remove('is-drag'));
      if (dg.active) {
        S.suppressClick = true;
        setTimeout(() => { S.suppressClick = false; }, 0);
        if (commit && dg.target) {
          const steps = dg.keys.map((k) => S.rows.get(k)).filter(Boolean).map((r) => r.step);
          emit({ type: 'move', lines: linesOf(steps), before: dg.target.before });
        }
      }
    }
    function onDragMove(ev) {
      const dg = S.drag;
      if (!dg) return;
      dg.y = ev.clientY;
      if (!dg.active) {
        if (Math.abs(ev.clientY - dg.y0) < DRAG_THRESHOLD) return;
        dg.active = true;
        // Close the open form first: the rows must not move under the pointer while dragging.
        S.collapsed = true;
        if (!S.sel.has(dg.rec.key)) {
          S.anchor = dg.rec.key;
          setSel([dg.rec.key], dg.rec.key, true);
        } else syncAll();
        dg.keys = S.steps.filter((s) => S.sel.has(s.key)).map((s) => s.key);
        rootEl.classList.add('is-dragging');
        dg.keys.forEach((k) => { const r = S.rows.get(k); if (r) r.el.classList.add('is-drag'); });
        if (typeof requestAnimationFrame === 'function') dg.raf = requestAnimationFrame(autoscroll);
      }
      updateDrop();
    }
    function onDragUp() { endDrag(true); }
    function onDragCancel() { endDrag(false); }
    function onDragKey(ev) {
      if (ev.key === 'Escape') {
        ev.preventDefault();
        endDrag(false);
      }
    }
    listen('pointerdown', (ev) => {
      if (S.destroyed || S.drag || (ev.button != null && ev.button > 0) || filtersOn() || S.picking) return;
      const handle = upTo(ev.target, rootEl, (n) => n.classList && n.classList.contains('sl-handle'));
      const rec = handle ? recOf(handle) : null;
      if (!rec) return;
      S.drag = { rec, y0: ev.clientY, y: ev.clientY, active: false, keys: [], target: null };
      document.addEventListener('pointermove', onDragMove);
      document.addEventListener('pointerup', onDragUp);
      document.addEventListener('pointercancel', onDragCancel);
      document.addEventListener('keydown', onDragKey);
    });

    // ----- api -----
    function select(key) {
      if (key == null || !S.rows.has(key)) {
        S.collapsed = false;
        setSel([], S.active, false);
        return;
      }
      S.collapsed = false;
      S.anchor = key;
      setSel([key], key, false);
      const rec = S.rows.get(key);
      if (rec.el.scrollIntoView) rec.el.scrollIntoView({ block: 'nearest' });
    }
    // Scroll only: no selection, no editor, no focus. A row a filter hides is not there to show.
    function reveal() {
      const rec = S.active && S.sel.has(S.active) ? S.rows.get(S.active) : null;
      if (rec && rec.el.scrollIntoView) rec.el.scrollIntoView({ block: 'nearest' });
    }
    function focusLine(n) {
      let rec = null;
      for (const r of S.order) {
        if (r.step.lines.includes(n)) {
          rec = r;
          break;
        }
      }
      const wantField = S.wantField;
      S.wantField = false;
      if (!rec) return;
      const inside = !!document.activeElement && rootEl.contains(document.activeElement);
      S.collapsed = false;
      S.anchor = rec.key;
      setSel([rec.key], rec.key, true);
      if (rec.el.scrollIntoView) rec.el.scrollIntoView({ block: 'nearest' });
      const first = wantField ? entryOf(rec) : null;
      if (first) first.focus();
      else if (inside || wantField) rec.el.focus({ preventScroll: true });
    }
    // The keyboard goes to the list when what had it is gone: the row that has the tab stop, else the first, else Add step.
    function focusList() {
      const rec = S.order.find((r) => r.tab) || S.order[0];
      if (rec) rec.el.focus({ preventScroll: true });
      else addBtn.focus();
    }
    const selectedLines = () => linesOf(selectedSteps());
    // Carries the selection to the rows that own these lines: no echo, and an open or closed form stays as it was.
    function selectLines(lines, o) {
      const want = new Set(lines);
      const recs = S.order.filter((r) => r.step.lines.some((n) => want.has(n)));
      S.sel = new Set(recs.map((r) => r.key));
      if (recs.length && !S.sel.has(S.active)) {
        S.active = recs[0].key;
        S.anchor = recs[0].key;
      }
      syncAll();
      if (o && o.reveal && recs.length && recs[0].el.scrollIntoView) recs[0].el.scrollIntoView({ block: 'nearest' });
    }
    // An operation was not applied: the controls go back to what the model says, and nothing is expected from the next
    // render. What the user is still typing stays.
    function restore() {
      S.wantField = false;
      S.afterDelete = null;
      S.restoring = true;
      for (const rec of S.order) {
        if (rec.shape !== 'step') continue;
        syncInline(rec, rec.step);
        if (rec.open && rec.detail) syncDetail(rec, rec.step, rec.view);
      }
      S.restoring = false;
    }
    function setPicking(on) {
      if (S.destroyed) return;
      S.picking = !!on;
      pickBanner.hidden = !S.picking;
      rootEl.classList.toggle('is-picking', S.picking);
      S.order.forEach((r) => { if (r.open && r.detail) syncDetail(r, r.step, r.view); });
    }
    function destroy() {
      S.destroyed = true;
      endDrag(false);
      closeMenu(false);
      // First the state: a field that loses the focus because it is taken away has nothing to send.
      Object.assign(S, { model: null, text: null, steps: [], order: [], active: null, anchor: null, afterDelete: null, wantField: false });
      [S.towers, S.rows, S.sel].forEach((x) => x.clear());
      onRoot.splice(0).forEach(([type, fn]) => rootEl.removeEventListener(type, fn));
      rootEl.replaceChildren();
      rootEl.classList.remove('sl', 'is-picking', 'is-dragging');
    }

    const fields = () => S.order.flatMap((r) => [...(r.inline ? [r.inline.binder] : []), ...(r.detail ? r.detail.binders : [])]);
    render(null);
    return { render, select, selectLines, selectedLines, restore, setPicking, focusLine, focusList, openAdd: openMenu, deleteStep, deleteTower, addStep, setReplay, reveal, destroy, ...draftsOf(fields) };
  }

  // ---------- settings form ----------
  function splitList(value, sep) {
    return String(value == null ? '' : value).split(sep).map((s) => s.trim()).filter(Boolean);
  }

  function createSettings(rootEl, options) {
    const opts = options || {};
    const inst = (instances += 1);
    let seq = 0;
    rootEl.classList.add('sl-settings');
    rootEl.replaceChildren();
    const defs = Array.isArray(opts.settings) ? opts.settings : [];
    let model = null;
    const syncs = [];
    const fields = [];
    const moveDeps = [];
    const emit = (key, value) => { if (model && opts.onOp) opts.onOp({ type: 'setting', key, value }); };
    const valueOf = (key) => (model && model.settings && model.settings[key] ? String(model.settings[key].value) : '');
    let restoring = false;
    const ownerOf = (current) => ({ at: () => true, next: (at) => at, current });
    const sectionOf = (d) => (d.type === 'toggle' ? 'Switches' : /^move/i.test(d.key) ? 'Start movement' : 'Match');
    const sections = new Map();
    const groupFor = (name) => {
      if (!sections.has(name)) {
        const box = el('section', 'sl-sgroup');
        box.appendChild(el('h3', 'sl-sgroup-title', name));
        sections.set(name, box);
      }
      return sections.get(name);
    };
    const ids = (d) => `sl${inst}-s${(seq += 1)}-${d.key}`;

    for (const d of defs) {
      const w = el('div', `sl-field sl-setting is-${d.type}`);
      const msg = attrs(el('div', 'sl-msg'), { role: 'alert' });
      msg.hidden = true;
      const say = (t) => { msg.textContent = t; msg.hidden = !t; };
      const id = ids(d);
      const hint = d.hint ? el('p', 'sl-hint', d.hint) : null;
      if (d.type === 'choice') {
        const sel = attrs(el('select', 'sl-select'), { id });
        sel.dataset.setting = d.key;
        if (/^move(Direction|Duration)/.test(d.key)) moveDeps.push(sel);
        w.append(attrs(el('label', 'sl-flabel', d.label), { for: id }), sel);
        const items = (d.choices || []).map((c) => ({ value: String(c), label: String(c) }));
        const binder = bindSelect(sel, { ...ownerOf(() => valueOf(d.key)), items: () => items, commit: (v) => emit(d.key, v) });
        fields.push(binder);
        syncs.push(() => binder.sync(restoring));
      } else if (d.type === 'toggle') {
        const box = attrs(el('input', 'sl-check'), { type: 'checkbox', id });
        box.dataset.setting = d.key;
        w.append(box, attrs(el('label', 'sl-check-label', d.label), { for: id }));
        box.addEventListener('change', () => {
          const old = valueOf(d.key);
          const word = /^(on|off)$/i.test(old) || old === '';
          emit(d.key, word ? (box.checked ? 'ON' : 'OFF') : box.checked ? '1' : '0');
        });
        syncs.push(() => { box.checked = isOn(valueOf(d.key)); });
        if (d.key === 'moveEnabled') syncs.push(() => { moveDeps.forEach((x) => { x.disabled = !box.checked; }); });
      } else if (d.type === 'multi') {
        // The file may hold values the form does not list (or abbreviations the entry's split() resolves): they are
        // kept, shown as checked boxes, and only change when the user ticks or unticks them.
        const set = attrs(el('div', 'sl-multi'), { role: 'group', 'aria-label': d.label });
        w.append(el('span', 'sl-flabel', d.label), set);
        const listOf = () => {
          const raw = valueOf(d.key);
          const names = typeof d.split === 'function' ? d.split(raw) : splitList(raw, ',');
          return Array.isArray(names) ? names.map(String) : [];
        };
        const joinList = (list) => (typeof d.join === 'function' ? d.join(list) : list.join(', '));
        const choices = (d.choices || []).map(String);
        const sent = sentLists(listOf);
        const chip = (value, cls) => {
          const cid = `${id}-${(seq += 1)}`;
          const b = attrs(el('input', 'sl-check'), { type: 'checkbox', id: cid });
          b.dataset.setting = d.key;
          b.dataset.choice = value;
          const lab = el('span', cls || 'sl-chip');
          lab.append(b, attrs(el('label', 'sl-check-label', value), { for: cid }));
          b.addEventListener('change', () => {
            const rest = sent.last().filter((v) => b.checked || v !== value);
            const next = b.checked && !rest.includes(value) ? [...rest, value] : rest;
            sent.add(next);
            emit(d.key, joinList(next));
          });
          return { b, lab };
        };
        const boxes = choices.map((c) => { const x = chip(c); set.appendChild(x.lab); return x.b; });
        const extraBox = el('span', 'sl-extra');
        set.appendChild(extraBox);
        let extraSig = '';
        const paint = () => {
          const cur = sent.last();
          const have = new Set(cur);
          boxes.forEach((b) => { b.checked = have.has(b.dataset.choice); });
          const extras = cur.filter((v) => !choices.includes(v));
          const sig = JSON.stringify(extras);
          if (sig === extraSig) return;
          extraSig = sig;
          extraBox.replaceChildren();
          for (const v of extras) {
            const x = chip(v, 'sl-chip is-extra');
            x.b.checked = true;
            extraBox.appendChild(x.lab);
          }
        };
        fields.push({ drop: () => { sent.clear(); paint(); } });
        syncs.push(() => { sent.sync(restoring); paint(); });
      } else if (d.type === 'towers') {
        const set = attrs(el('div', 'sl-slots'), { role: 'group', 'aria-label': d.label });
        w.append(el('span', 'sl-flabel', d.label), set);
        const slotCtl = [];
        const names = (d.choices && d.choices.length ? d.choices : (opts.suggestions && opts.suggestions.towers) || []).map(String);
        const useSelect = !!(d.choices && d.choices.length);
        const list = el('datalist');
        list.id = `${id}-names`;
        names.forEach((c) => { const o = el('option'); o.value = c; list.appendChild(o); });
        w.appendChild(list);
        // A slot is its position, so an empty one in the middle is shown where it is; at the end it is just not there.
        const bySlot = (names) => {
          const list = names.map((v) => v.trim());
          while (list.length && list[list.length - 1] === '') list.pop();
          return list;
        };
        const listOf = () => bySlot(valueOf(d.key).split(','));
        const sayGap = (cur) => {
          const gap = cur.indexOf('') + 1;
          say(gap ? `Slot ${gap} is empty. Auto equip does not skip it, so the towers after it may end up in another slot. Choose a tower for it.` : '');
        };
        const sent = sentLists(listOf);
        // A slot: { ctl, write(name), shown: what was last painted or confirmed in it, waiting: it is confirmed, but not sent
        // because another slot is empty }.
        const kept = (i) => sent.last()[i] || '';
        const isTyped = (s) => s.ctl.value !== s.shown;
        const put = (s, name) => {
          s.write(name);
          s.shown = s.ctl.value;
        };
        const listWith = (i, name) => bySlot(slotCtl.map((s, j) => (j === i ? name : s.waiting ? s.shown.trim() : kept(j))));
        const typing = () => { if (opts.onTyping) opts.onTyping(); };
        const note = () => {
          const gap = slotCtl.some((s) => s.waiting) ? listWith().indexOf('') + 1 : 0;
          if (gap) say(`Slot ${gap} is empty. The towers are saved when it has one too.`);
          else sayGap(sent.last());
        };
        const giveUp = (i) => {
          slotCtl[i].waiting = false;
          put(slotCtl[i], kept(i));
        };
        // A hole is never written: auto equip would look for a tower without a name there and take the first one it finds.
        const confirm = (i, keepBad) => {
          const s = slotCtl[i];
          const name = s.ctl.value.trim();
          if (name === kept(i).trim()) {
            if (s.waiting) {
              giveUp(i);
              note();
            } else put(s, kept(i));
            return true;
          }
          const next = listWith(i, name);
          if (name === '' && i < next.length) {
            if (!keepBad) giveUp(i);
            say(`Slot ${i + 1} cannot be empty while there are towers after it. Choose another tower for it, or remove the ones after it first.`);
            return false;
          }
          s.shown = s.ctl.value;
          s.waiting = next.includes('');
          if (!s.waiting) {
            slotCtl.forEach((x) => { x.waiting = false; });
            if (next.join() !== sent.last().join()) {
              sent.add(next);
              emit(d.key, next.join(','));
            }
          }
          note();
          return !s.waiting;
        };
        const addSlot = (i) => {
          const line = el('div', 'sl-slot');
          const img = attrs(el('img', 'sl-portrait sl-slot-img'), { alt: '' });
          img.classList.add('is-blank');
          img.addEventListener('error', () => img.classList.add('is-blank'));
          const cid = `${id}-${i}`;
          let ctl;
          if (useSelect) {
            ctl = attrs(el('select', 'sl-select'), { id: cid });
          } else {
            ctl = attrs(el('input', 'sl-input'), { type: 'text', id: cid, autocomplete: 'off', list: list.id });
            ctl.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') { ev.preventDefault(); confirm(i); typing(); } });
          }
          const options = [{ value: '', label: 'Empty' }, ...names.map((c) => ({ value: c, label: c }))];
          const slot = { ctl, img, line, shown: '', waiting: false, write: useSelect ? (name) => fillSelect(ctl, options, name) : (name) => { ctl.value = name; } };
          ctl.addEventListener('keydown', (ev) => {
            if (ev.key !== 'Escape' || !(slot.waiting || isTyped(slot))) return;
            ev.stopPropagation();
            giveUp(i);
            note();
            typing();
          });
          // The browser sends it before every blur too, also when the window is the one that loses the focus.
          ctl.addEventListener('change', (ev) => { confirm(i, onlyAway(ev)); typing(); });
          ctl.addEventListener('blur', (ev) => { confirm(i, onlyAway(ev)); typing(); });
          ctl.setAttribute('aria-label', `${d.label}: slot ${i + 1}`);
          ctl.dataset.setting = d.key;
          ctl.dataset.slot = String(i + 1);
          line.append(el('span', 'sl-slot-num', String(i + 1)), img, ctl);
          set.appendChild(line);
          ctl.addEventListener('input', () => { note(); typing(); });
          slotCtl.push(slot);
        };
        const paint = () => {
          const cur = sent.last();
          const want = Math.max(5, cur.length);
          while (slotCtl.length < want) addSlot(slotCtl.length);
          while (slotCtl.length > want && slotCtl[slotCtl.length - 1].ctl !== document.activeElement) set.removeChild(slotCtl.pop().line);
          slotCtl.forEach((s, i) => {
            if (!s.waiting && !isTyped(s)) put(s, kept(i));
            const url = kept(i) ? safe(() => opts.portraitOf(kept(i)), null) : null;
            if (url) s.img.setAttribute('src', url);
            s.img.classList.toggle('is-blank', !url);
          });
          note();
        };
        fields.push({
          draft() {
            const half = slotCtl.filter((s) => s.waiting || isTyped(s));
            return half.length ? half.map((s) => `${s.ctl.dataset.slot} ${s.ctl.value}`).join('\n') : null;
          },
          // A tower that waits for the hole before it is only in the way while its slot is the one in use.
          confirm() {
            const ready = (s) => s.waiting && (s.ctl === document.activeElement || !listWith().includes(''));
            const i = slotCtl.findIndex((s, j) => (isTyped(s) || ready(s)) && !confirm(j, true));
            typing();
            if (i >= 0) slotCtl[i].ctl.focus();
            return i < 0;
          },
          drop() {
            sent.clear();
            slotCtl.forEach((s, i) => giveUp(i));
            paint();
          },
        });
        syncs.push(() => { sent.sync(restoring); paint(); });
      } else {
        const isInt = d.type === 'int';
        const input = attrs(el('input', 'sl-input'), { type: 'text', id, autocomplete: 'off' });
        if (isInt) { input.setAttribute('inputmode', 'numeric'); input.className = 'sl-input sl-num-input'; }
        input.dataset.setting = d.key;
        const maps = d.key === 'map' && opts.suggestions && Array.isArray(opts.suggestions.maps) ? opts.suggestions.maps : null;
        if (maps) {
          const dl = el('datalist');
          dl.id = `${id}-options`;
          maps.forEach((m) => { const o = el('option'); o.value = String(m); dl.appendChild(o); });
          input.setAttribute('list', dl.id);
          w.appendChild(dl);
        }
        if (/^move(Direction|Duration)/.test(d.key)) moveDeps.push(input);
        w.append(attrs(el('label', 'sl-flabel', d.label), { for: id }), input);
        const binder = bindCommit(input, {
          ...ownerOf(() => valueOf(d.key)),
          parse: (raw) => (isInt ? parseWhole(raw, { min: d.min != null ? d.min : 0, max: d.max }) : { ok: true, value: raw.trim() }),
          commit: (v) => emit(d.key, String(v)),
          say,
          back: () => {},
          stay: true,
          typing: opts.onTyping,
        });
        fields.push(binder);
        syncs.push(() => binder.sync(restoring));
      }
      if (hint) w.appendChild(hint);
      w.appendChild(msg);
      groupFor(sectionOf(d)).appendChild(w);
    }
    // What the strategy needs in towers alive at once (it depends on the loadout, the steps and the modifiers): under the match settings.
    const need = el('p', 'sl-hint sl-tower-need');
    need.dataset.role = 'tower-need';
    need.hidden = true;
    groupFor('Match').appendChild(need);
    ['Match', 'Switches', 'Start movement'].forEach((name) => { if (sections.has(name)) rootEl.appendChild(sections.get(name)); });

    return {
      render(next) {
        model = next || null;
        rootEl.classList.toggle('is-empty', !model);
        need.textContent = model && model.towerStats ? model.towerStats.text || '' : '';
        need.hidden = !need.textContent;
        syncs.forEach((fn) => fn());
      },
      // A change was not applied: the controls go back to the model (what is still being typed stays).
      restore() {
        restoring = true;
        syncs.forEach((fn) => fn());
        restoring = false;
      },
      destroy() {
        model = null;
        rootEl.replaceChildren();
        rootEl.classList.remove('sl-settings');
      },
      ...draftsOf(() => fields),
    };
  }

  return Object.freeze({ create, createSettings, parseWhole, looseLines });
});
