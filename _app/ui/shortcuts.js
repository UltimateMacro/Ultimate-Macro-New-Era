(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.Shortcuts = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // The one table the shortcut help is made from: the dialog, the "?" popover on the map and the group of the macro's
  // recording keys all read it, and app.js carries no list of its own. An entry is { keys | plain, action, quick? }:
  //   keys   the alternatives, each one a key or an array of keys pressed together:
  //          ['F', '0'] is "F or 0", [['Shift', 'Delete']] is "Shift + Delete"
  //   plain  a gesture or a path through the menus, shown as text and not as keycaps
  //   action what it does, written in lower case after a colon ("Mouse wheel: zoom"); the dialog capitalises it
  //   quick  also listed in the small "?" popover on the map
  // Every key listed here has to work: when a handler changes, this table changes with it.
  const GROUPS = [
    {
      id: 'tower',
      title: 'On the map (click a tower first)',
      entries: [
        { keys: ['Delete'], action: 'delete only its Place step' },
        { keys: [['Shift', 'Delete']], action: 'delete the whole tower in one undo step' },
        { keys: ['U'], action: 'add an upgrade for the tower' },
        { keys: ['T'], action: 'add a target change for the tower' },
        { keys: ['A'], action: "add one of the tower's abilities" },
        { keys: ['C'], action: 'add a clone of the tower' },
        { keys: ['Arrow keys'], action: 'move the selected tower or action 1 px', quick: true },
        { keys: [['Shift', 'Arrow keys']], action: 'move the selected tower or action 10 px', quick: true },
      ],
    },
    {
      id: 'steps',
      title: 'In the step list',
      entries: [
        { keys: ['Delete'], action: 'delete the selected steps (Ctrl+Z brings them back)' },
        { keys: [['Alt', 'Up'], ['Alt', 'Down']], action: 'move the selected steps up or down' },
        { keys: [['Ctrl', 'D']], action: 'duplicate the selected steps' },
        { keys: ['Up', 'Down'], action: 'go to the previous or next step' },
      ],
    },
    {
      id: 'file',
      title: 'Edit and files',
      entries: [
        { keys: [['Ctrl', 'Z']], action: 'undo the last change' },
        { keys: [['Ctrl', 'Y']], action: 'redo the change you undid' },
        { keys: [['Ctrl', 'S']], action: 'save a copy of the strategy' },
        { keys: [['Ctrl', 'O']], action: 'open a strategy file' },
        { keys: [['Ctrl', 'C']], action: 'copy the selected tower (place and upgrades)' },
        { keys: [['Ctrl', 'V']], action: 'paste it at a point on the map' },
        { keys: [['Ctrl', 'E']], action: 'switch between Visual and Code' },
      ],
    },
    {
      id: 'navigate',
      title: 'Moving around',
      entries: [
        { plain: 'Mouse wheel', action: 'zoom', quick: true },
        { plain: 'Drag the map', action: 'pan', quick: true },
        { plain: 'Drag a tower or an action', action: 'move it', quick: true },
        { plain: 'Alt while dragging', action: 'ignore Snap', quick: true },
        { plain: 'Right-click an empty spot', action: 'move the selected tower or action there', quick: true },
        { keys: ['F', '0'], action: 'fit the whole map', quick: true },
        { keys: ['+', '-'], action: 'zoom in or out' },
        { keys: [['Ctrl', 'F']], action: 'find a step in the list' },
        { keys: ['?'], action: 'show these shortcuts' },
      ],
    },
  ];

  // What the "?" popover on the map says in Code mode.
  const CODE_HINTS = ['Ctrl+E switches back to Visual', 'Apply parses the text', 'Save writes it to a .strat'];

  // The keys of the macro that work while it records a strategy, in the order of its settings page. name and section are
  // the macro's own (Main.ahk reads them from Settings.tds, lib\RecordingKeys.ahk reads them for the Lab); default is what
  // the macro uses when the file has no value. ctrl: the macro presses the key together with Ctrl and stores it bare.
  // RecordAbilityKey is new in 1.4.3 and its default (Ctrl+A) lives in this one constant.
  const RECORD_ABILITY_DEFAULT = '^a';
  const RECORDING_KEYS = [
    { section: 'RecordingHotkeys', name: 'PlaceTowerKey', default: 'f', label: 'place tower' },
    { section: 'RecordingHotkeys', name: 'UpgradeTowerKey', default: '^u', label: 'upgrade tower' },
    { section: 'RecordingHotkeys', name: 'AlignCameraKey', default: '^t', label: 'align camera' },
    { section: 'RecordingHotkeys', name: 'ChangeDJTrackKey', default: '^d', label: 'change DJ track' },
    { section: 'RecordingHotkeys', name: 'SellTowerKey', default: '^x', label: 'sell tower' },
    { section: 'RecordingHotkeys', name: 'DeleteTowerRecordingKey', default: '^b', label: 'delete record' },
    { section: 'RecordingHotkeys', name: 'RecordInputsKey', default: '^+e', label: 'record inputs' },
    { section: 'RecordingHotkeys', name: 'HoloKey', default: '^!h', label: 'hologram tower' },
    { section: 'RecordingHotkeys', name: 'ChangeTargetsKey', default: '^vkC0', label: 'change targets' },
    { section: 'RecordingHotkeys', name: 'RecordAbilityKey', default: RECORD_ABILITY_DEFAULT, label: 'record an ability' },
    { section: 'Hotkeys', name: 'Repo', default: 'L', label: 'Brawler reposition', ctrl: true },
    { section: 'Hotkeys', name: 'RaiseTheDead', default: 'V', label: 'Raise the Dead', ctrl: true },
  ];

  // ---- AutoHotkey hotkey strings -> readable keys ----
  // ^ Ctrl, + Shift, ! Alt, # Win lead the key; ~ $ * < > change how the macro listens and are not part of the key.
  const PREFIX = '^+!#<>*~$';
  const MODIFIER = { '^': 'Ctrl', '+': 'Shift', '!': 'Alt', '#': 'Win' };

  function keyName(raw) {
    const vk = /^vk([0-9a-f]{2})$/i.exec(raw);
    if (vk) {
      const code = parseInt(vk[1], 16);
      if (code === 0xc0) return '`';
      if ((code >= 0x30 && code <= 0x39) || (code >= 0x41 && code <= 0x5a)) return String.fromCharCode(code);
      return `vk${vk[1].toUpperCase()}`;
    }
    if (raw.length === 1) return raw.toUpperCase();
    return raw[0].toUpperCase() + raw.slice(1);
  }

  // '^+e' -> ['Ctrl', 'Shift', 'E']. A lone '+' or '^+' ends in the plus key itself.
  function parseHotkey(text) {
    let rest = String(text == null ? '' : text).trim();
    const parts = [];
    while (rest.length > 1 && PREFIX.includes(rest[0])) {
      const name = MODIFIER[rest[0]];
      if (name && !parts.includes(name)) parts.push(name);
      rest = rest.slice(1);
    }
    if (!rest) return [];
    parts.push(keyName(rest));
    return parts;
  }

  const formatHotkey = (text) => parseHotkey(text).join('+');

  // ---- the table as text ----
  const alternatives = (entry) => (Array.isArray(entry.keys) ? entry.keys : [entry.keys]).map((alt) => (Array.isArray(alt) ? alt : [alt]));
  const keysText = (entry) => (entry.plain ? entry.plain : alternatives(entry).map((alt) => alt.join(' + ')).join(' or '));
  const line = (entry) => `${keysText(entry)}: ${entry.action}`;
  const quickLines = () => GROUPS.flatMap((group) => group.entries.filter((e) => e.quick).map(line));
  const capFirst = (text) => text.charAt(0).toUpperCase() + text.slice(1);

  // The macro's keys as a group of the same shape. answer is what ahk.GetRecordingKeys() said, already parsed: { ok, error,
  // keys } with the value of each key that is set. Without a usable answer, or for a key that is not set, the default is
  // shown and marked.
  function recordingGroup(answer) {
    if (answer && typeof answer === 'object' && answer.loading === true) {
      const entries = RECORDING_KEYS.map((k) => ({ keys: [parseHotkey((k.ctrl ? '^' : '') + k.default)], action: k.label, isDefault: false }));
      return { id: 'recording', title: 'Macro recording keys', note: 'Used in the macro while it records a strategy. Reading the keys from the macro settings...', entries };
    }
    const read = answer && typeof answer === 'object' && answer.ok === true && answer.keys && typeof answer.keys === 'object' ? answer.keys : null;
    const entries = RECORDING_KEYS.map((k) => {
      const set = read && typeof read[k.name] === 'string' ? read[k.name].trim() : '';
      return { keys: [parseHotkey((k.ctrl ? '^' : '') + (set || k.default))], action: k.label, isDefault: !set };
    });
    let note = 'Used in the macro while it records a strategy. ';
    if (read) note += 'A key marked (default) is not set in the macro settings, so the macro uses its default.';
    else {
      const why = answer && typeof answer.error === 'string' && answer.error.trim() ? answer.error.trim() : 'The macro settings could not be read.';
      note += /default/i.test(why) ? why : `${why} The keys shown are the defaults.`;
    }
    return { id: 'recording', title: 'Macro recording keys', note, entries };
  }

  // ---- the dialog's body ----
  function render(rootEl, options = {}) {
    const doc = rootEl.ownerDocument || globalThis.document;
    const el = (tag, className, text) => {
      const node = doc.createElement(tag);
      if (className) node.className = className;
      if (text !== undefined) node.textContent = text;
      return node;
    };
    const keycaps = (entry) => {
      const dt = el('dt', 'sc-keys');
      alternatives(entry).forEach((alt, i) => {
        if (i) dt.appendChild(el('span', 'sc-or', ' or '));
        const combo = el('span', 'sc-combo');
        alt.forEach((key, j) => {
          if (j) combo.appendChild(el('span', 'sc-plus', '+'));
          combo.appendChild(el('kbd', 'sc-key', key));
        });
        dt.appendChild(combo);
      });
      return dt;
    };
    const wrap = el('div', 'sc-groups');
    const groups = options.recording ? [...GROUPS, options.recording] : GROUPS;
    for (const group of groups) {
      const section = el('section', 'sc-group');
      const heading = el('h3', 'sc-title', group.title);
      heading.id = `sc-title-${group.id}`;
      section.setAttribute('aria-labelledby', heading.id);
      section.appendChild(heading);
      if (group.note) section.appendChild(el('p', 'sc-note', group.note));
      const list = el('dl', 'sc-list');
      for (const entry of group.entries) {
        const row = el('div', 'sc-row');
        const dt = entry.plain ? el('dt', 'sc-keys sc-plain', entry.plain) : keycaps(entry);
        const dd = el('dd', 'sc-action', capFirst(entry.action));
        if (entry.isDefault) dd.appendChild(el('span', 'sc-default', ' (default)'));
        row.append(dt, dd);
        list.appendChild(row);
      }
      section.appendChild(list);
      wrap.appendChild(section);
    }
    rootEl.replaceChildren(wrap);
  }

  return { GROUPS, CODE_HINTS, RECORDING_KEYS, RECORD_ABILITY_DEFAULT, parseHotkey, formatHotkey, keysText, line, quickLines, recordingGroup, render };
});
