(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.AbilityKeys = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // "Ability keys": where the user tells the macro which key TDS gave to each tower ability. The host stores them in
  // [Hotkeys] of the macro settings; this panel only captures, shows and reports. Everything is built with
  // createElement/textContent: ability names come from the catalog and the host, never trusted as HTML.

  const NAMED = {
    ' ': 'Space', Enter: 'Enter', Insert: 'Insert', Home: 'Home', End: 'End', PageUp: 'PgUp', PageDown: 'PgDn',
    ArrowUp: 'Up', ArrowDown: 'Down', ArrowLeft: 'Left', ArrowRight: 'Right', Pause: 'Pause', ScrollLock: 'ScrollLock',
    PrintScreen: 'PrintScreen',
  };
  const NUMPAD = { NumpadAdd: 'NumpadAdd', NumpadSubtract: 'NumpadSub', NumpadMultiply: 'NumpadMult', NumpadDivide: 'NumpadDiv', NumpadDecimal: 'NumpadDot', NumpadEnter: 'NumpadEnter' };
  const MODIFIERS = new Set(['Shift', 'Control', 'Alt', 'AltGraph', 'Meta', 'OS', 'CapsLock', 'NumLock', 'Dead', 'Process']);

  // KeyboardEvent -> { key } | { cancel } | { clear } | { leave } (Tab: let focus move on) | { ignore } (a lone modifier)
  // | { error }. The key is named the way the macro presses it (AutoHotkey key names); the host validates it again.
  function keyFromEvent(ev) {
    const key = String(ev.key || '');
    const code = String(ev.code || '');
    if (key === 'Escape') return { cancel: true };
    if (key === 'Tab') return { leave: true };
    if (key === 'Delete' || key === 'Backspace') return { clear: true };
    if (MODIFIERS.has(key) && key !== 'Dead') return { ignore: true };
    if (ev.ctrlKey || ev.altKey || ev.metaKey) return { error: 'Press the key on its own, without Ctrl, Alt or Windows.' };
    if (/^Numpad\d$/.test(code)) return { key: code };
    if (NUMPAD[code]) return { key: NUMPAD[code] };
    if (/^F(?:[1-9]|1\d|2[0-4])$/.test(key)) return { key };
    if (NAMED[key]) return { key: NAMED[key] };
    if (key.length === 1) {
      if (/[A-Za-z]/.test(key)) return { key: key.toLowerCase() };
      if (ev.shiftKey) return { error: 'Release Shift: the key is pressed on its own.' };
      return { key };
    }
    return { error: 'That key is not supported as an ability key.' };
  }

  function show(key) {
    const text = String(key || '');
    if (!text) return 'Not set';
    return text.length === 1 ? text.toUpperCase() : text;
  }

  function levelText(ability) {
    const level = Number(ability.minLevel) > 0 ? `level ${ability.minLevel}+` : 'any level';
    const side = ability.path === 1 ? ', top path' : ability.path === 2 ? ', bottom path' : '';
    return level + side;
  }

  function create(rootEl, options = {}) {
    const doc = rootEl.ownerDocument || globalThis.document;
    const el = (tag, className, text) => {
      const node = doc.createElement(tag);
      if (className) node.className = className;
      if (text !== undefined) node.textContent = text;
      return node;
    };

    let abilities = [];
    let keys = {};
    let used = new Set();
    let reserved = [];
    const status = new Map(); // id -> { kind: 'saving' | 'ok' | 'error', text }
    const rows = new Map(); // id -> element refs
    const saving = new Set(); // from the moment it is asked until the host answers
    let listening = '';
    let returnTo = ''; // the last one that lost the focus because it was disabled to save
    let alive = true;

    const wrap = el('div', 'ak');
    const intro = el('p', 'ak-intro', 'TDS hands out ability keys on its own, and in "Automatic" they change between matches. In TDS open Settings > Keybinds, pin each ability to a key, then set the same key here.');
    const usedHead = el('h3', 'ak-head', 'Used in this strategy');
    const usedNote = el('p', 'ak-note');
    const usedList = el('ul', 'ak-list ak-used');
    const usedEmpty = el('p', 'ak-empty', 'This strategy uses no tower abilities.');
    const more = el('details', 'ak-more');
    const moreSummary = el('summary');
    const search = el('input', 'ak-search');
    search.setAttribute('type', 'search');
    search.setAttribute('aria-label', 'Search abilities');
    search.setAttribute('placeholder', 'Search ability or tower');
    const moreList = el('ul', 'ak-list ak-rest');
    const noMatch = el('p', 'ak-empty', 'No abilities match.');
    const macroKeys = el('details', 'ak-macro');
    const macroSummary = el('summary', '', 'Keys reserved by TDS and the macro');
    const macroList = el('ul', 'ak-reserved');
    more.append(moreSummary, search, moreList, noMatch);
    macroKeys.append(macroSummary, macroList);
    wrap.append(intro, usedHead, usedNote, usedList, usedEmpty, more, macroKeys);
    rootEl.replaceChildren(wrap);

    function conflict(id, key) {
      const wanted = String(key).toLowerCase();
      for (const item of reserved) {
        if (String(item.key).toLowerCase() === wanted) return item.reason || `The macro already uses that key for ${item.label}.`;
      }
      for (const other of abilities) {
        if (other.id !== id && String(keys[other.id] || '').toLowerCase() === wanted) return `That key is already used by ${other.label}.`;
      }
      return '';
    }

    function paintRow(id) {
      const r = rows.get(id);
      if (!r) return;
      const ability = r.ability;
      const key = keys[id] || '';
      const state = status.get(id);
      if (r.btn) {
        const isListening = listening === id;
        // A used ability without a key says "Set key" with a warning icon (drawn by CSS on .is-needed); the full sentence
        // lives in the title and the accessible name instead of being repeated in the row.
        const needed = used.has(id) && !key && !isListening;
        const warning = 'Needs a key: UseAbility steps for it are skipped.';
        r.btn.textContent = isListening ? 'Press a key…' : key ? show(key) : needed ? 'Set key' : 'Not set';
        r.btn.classList.toggle('is-listening', isListening);
        r.btn.classList.toggle('is-empty', !key && !isListening);
        r.btn.classList.toggle('is-needed', needed);
        if (needed) r.btn.setAttribute('title', warning);
        else r.btn.removeAttribute('title');
        r.btn.setAttribute('aria-pressed', isListening ? 'true' : 'false');
        r.btn.setAttribute('aria-label', `${ability.label} key: ${key ? show(key) : 'not set'}. ${needed ? warning + ' ' : ''}${isListening ? 'Press the new key; Escape cancels, Delete removes.' : 'Press Enter to change.'}`);
        r.btn.disabled = saving.has(id);
      } else {
        r.fixed.textContent = show(key);
      }
      let kind = '';
      let text = '';
      if (state) {
        kind = state.kind;
        text = state.text;
      }
      r.status.textContent = text;
      r.status.dataset.kind = kind;
      r.status.hidden = !text;
      r.li.dataset.state = kind;
    }

    function paintAll() {
      for (const id of rows.keys()) paintRow(id);
      const missing = abilities.filter((a) => used.has(a.id) && !a.macroOwned && !keys[a.id]).length;
      usedNote.textContent = missing === 0 ? '' : missing === 1 ? '1 ability used here has no key yet.' : `${missing} abilities used here have no key yet.`;
      usedNote.hidden = missing === 0;
    }

    async function commit(id, key) {
      if (saving.has(id)) return;
      const ability = abilities.find((a) => a.id === id);
      if (!ability) return;
      saving.add(id);
      returnTo = id;
      if (key === '' && used.has(id) && typeof options.onConfirm === 'function') {
        paintRow(id);
        let yes = false;
        try {
          yes = await options.onConfirm({
            title: 'Remove this key?',
            body: `${ability.label} is used in this strategy. Without a key, its UseAbility steps are skipped.`,
            confirmLabel: 'Remove key',
            danger: true,
          });
        } catch (error) {
          // A question without an answer is a no.
        }
        if (!alive) return;
        if (!yes) {
          saving.delete(id);
          paintAll();
          const r = rows.get(id);
          if (returnTo === id && r && r.btn) r.btn.focus();
          return;
        }
      }
      status.set(id, { kind: 'saving', text: 'Saving…' });
      paintAll();
      let result;
      try {
        result = await options.onSave(id, key);
      } catch (error) {
        result = { ok: false, error: 'The key could not be saved.' };
      }
      saving.delete(id);
      if (!alive) return;
      if (result && result.ok) {
        // Only its own key: the others in the answer may be older than a save that was answered before this one.
        const saved = result.keys && result.keys[id] != null ? String(result.keys[id]) : key;
        keys = { ...keys, [id]: saved };
        status.set(id, { kind: 'ok', text: key ? 'Saved' : 'Key removed' });
      } else {
        status.set(id, { kind: 'error', text: String((result && result.error) || 'The key could not be saved.') });
      }
      paintAll();
      // If the user is somewhere else by now, taking the focus back would also cancel the key they are setting there.
      const r = rows.get(id);
      const at = doc.activeElement;
      if (returnTo === id && r && r.btn && !listening && (!at || at === doc.body)) r.btn.focus();
    }

    function stopListening(id, refocus) {
      if (listening !== id) return;
      listening = '';
      paintRow(id);
      const r = rows.get(id);
      if (refocus && r && r.btn) r.btn.focus();
    }

    function onKeydown(id, ev) {
      if (saving.has(id)) return;
      if (listening !== id) {
        if (ev.key === 'Enter' || ev.key === ' ') {
          ev.preventDefault();
          startListening(id);
        }
        return;
      }
      const hit = keyFromEvent(ev);
      if (hit.ignore) return;
      if (hit.leave) {
        stopListening(id, false);
        return;
      }
      ev.preventDefault();
      if (hit.cancel) {
        stopListening(id, false);
        return;
      }
      if (hit.error) {
        listening = '';
        status.set(id, { kind: 'error', text: hit.error });
        paintAll();
        return;
      }
      const key = hit.clear ? '' : hit.key;
      listening = '';
      paintRow(id);
      if (key) {
        const clash = conflict(id, key);
        if (clash) {
          status.set(id, { kind: 'error', text: clash });
          paintAll();
          return;
        }
      }
      commit(id, key);
    }

    function startListening(id) {
      if (saving.has(id)) return;
      const previous = listening;
      listening = id;
      status.delete(id);
      if (previous) paintRow(previous);
      paintAll();
    }

    function buildRow(ability) {
      const li = el('li', 'ak-row');
      li.dataset.id = ability.id;
      const text = el('div', 'ak-text');
      const name = el('span', 'ak-name', ability.label);
      const metaText = ability.macroOwned
        ? `${ability.tower} · ${levelText(ability)} · Set in the macro settings`
        : `${ability.tower} · ${levelText(ability)}`;
      const meta = el('span', 'ak-meta', metaText);
      text.append(name, meta);
      const refs = { li, ability, status: el('p', 'ak-status') };
      refs.status.setAttribute('aria-live', 'polite');
      if (ability.macroOwned) {
        refs.fixed = el('span', 'ak-fixed');
        li.append(text, refs.fixed, refs.status);
      } else {
        const btn = el('button', 'ak-key');
        btn.setAttribute('type', 'button');
        btn.addEventListener('click', () => (listening === ability.id ? stopListening(ability.id, false) : startListening(ability.id)));
        btn.addEventListener('keydown', (ev) => onKeydown(ability.id, ev));
        // The button of a row that was made again can still lose the focus: that is not leaving the key.
        btn.addEventListener('blur', () => { if (rows.get(ability.id) === refs) stopListening(ability.id, false); });
        refs.btn = btn;
        li.append(text, btn, refs.status);
      }
      rows.set(ability.id, refs);
      return li;
    }

    function applySearch() {
      const needle = search.value.trim().toLowerCase();
      let shown = 0;
      for (const ability of abilities) {
        if (used.has(ability.id)) continue;
        const r = rows.get(ability.id);
        const hay = `${ability.label} ${ability.tower} ${ability.id} ${keys[ability.id] || ''}`.toLowerCase();
        r.li.hidden = needle !== '' && !hay.includes(needle);
        if (!r.li.hidden) shown += 1;
      }
      noMatch.hidden = shown !== 0;
    }

    search.addEventListener('input', applySearch);

    function render(data = {}) {
      abilities = Array.isArray(data.abilities) ? data.abilities.map((a) => ({ ...a, macroOwned: Boolean(a.macroOwned) })) : [];
      keys = { ...(data.keys || {}) };
      used = new Set(Array.isArray(data.used) ? data.used : []);
      reserved = Array.isArray(data.reserved) ? data.reserved : [];
      // Every row is made again: the key in use is still in use, and what was said about the others is over.
      const inUse = [...rows.keys()].find((id) => rows.get(id).btn && rows.get(id).btn === doc.activeElement);
      const heard = listening;
      for (const id of [...status.keys()]) if (!saving.has(id)) status.delete(id);
      returnTo = '';
      rows.clear();
      listening = '';
      usedList.replaceChildren();
      moreList.replaceChildren();
      macroList.replaceChildren();
      let others = 0;
      let usedCount = 0;
      for (const ability of abilities) {
        const li = buildRow(ability);
        if (used.has(ability.id)) {
          usedList.appendChild(li);
          usedCount += 1;
        } else {
          moreList.appendChild(li);
          others += 1;
        }
      }
      for (const item of reserved) {
        const li = el('li', 'ak-reserved-row');
        const reason = el('span', '', item.label);
        if (item.reason) reason.setAttribute('title', item.reason);
        li.append(el('kbd', 'ak-cap', show(item.key)), reason);
        macroList.appendChild(li);
      }
      usedEmpty.hidden = usedCount !== 0;
      usedList.hidden = usedCount === 0;
      moreSummary.textContent = `Other abilities (${others})`;
      macroKeys.hidden = reserved.length === 0;
      if (usedCount === 0) more.setAttribute('open', '');
      const now = inUse && rows.get(inUse) && rows.get(inUse).btn;
      if (now && heard === inUse) listening = heard;
      paintAll();
      applySearch();
      if (now) now.focus({ preventScroll: true });
    }

    function destroy() {
      alive = false;
      rootEl.replaceChildren();
    }

    return { render, destroy };
  }

  return { create, keyFromEvent };
});
