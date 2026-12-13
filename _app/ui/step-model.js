(function (root, factory) {
  const text = typeof module === 'object' && module.exports ? require('./strat-text.js') : root && root.StrategyText;
  const api = factory(text);
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.StepModel = api;
})(typeof window !== 'undefined' ? window : globalThis, function (StrategyText) {
  'use strict';

  // Pure model of a .strat: text -> list of steps (parse) and one edit at a time on the text (apply). No DOM. Every edit
  // rewrites only the lines it touches: the rest of the document keeps its exact bytes and its own line endings.
  // The macro (Main.ahk) is the oracle: [Steps] is closed only by [Settings]; UpgradeTower / SetDJTrack are evaluated on
  // the RAW line (a commented-out one still runs); consecutive UpgradeTower of the same tower are one purchase; tower
  // IDs are keys of an AutoHotkey Map, which compares strings case-sensitively.

  const { splitLines, joinLines, detectNewline } = StrategyText;

  const TARGETS = ['First Enemy', 'Last Enemy', 'Strongest', 'Weakest', 'Closest', 'Farthest', 'Random'];
  const DJ_TRACKS = ['Purple', 'Red', 'Green'];
  const TIMESCALES = ['0x', '0.5x', '1x', '1.5x', '2x'];
  const ACTIVATE_SPEEDS = ['1.5x', '2x'];
  const MODIFIERS = ['Broke', 'Exploding', 'Flying', 'Fog', 'Glass', 'Healthy', 'Hidden', 'Inflation', 'Jailed', 'Limitation', 'Committed', 'Quarantine', 'Speedy'];
  // How many towers a player can have alive at once, in total (Tower Defense Simulator, solo): `base`, or `baseLimitation` when
  // the strategy has the Limitation modifier, plus 1 per level of the Re-enforcements skill (0 to `skillLevels`). The skill does
  // not change the limit of each tower type (placementLimit in data/towers.ini).
  // From the user's game knowledge, 2026-12-10, to verify in game; keep in step with the macro's constants (lib/TowerLimits.ahk).
  // baseConfirmed: false while the base totals are not confirmed in the game (a bundled strategy places 30 towers with Limitation
  // and needs no skill tree, so the real base may be 30). Unconfirmed, the texts say so and going over is only an info line;
  // set it to true once seen in the game to get the original texts and the warning. parse(text, { towerBaseConfirmed }) overrides it.
  const TOWER_LIMITS = Object.freeze({ base: 40, baseLimitation: 20, skillLevels: 10, baseConfirmed: false });
  const DIFFICULTIES = ['Easy', 'Casual', 'Intermediate', 'Molten', 'Fallen', 'Frost', 'Hardcore', 'Voidcore', 'Pizza Party', 'Badlands II', 'Polluted Wasteland II'];

  // ---------------------------------------------------------------- small helpers
  const trim = (s) => String(s ?? '').replace(/^[ \t]+|[ \t]+$/g, '');
  const stripComment = (line) => trim(String(line ?? '').replace(/\s*;.*$/, ''));
  const isInt = (v) => v !== '' && v !== null && v !== undefined && /^-?\d+$/.test(String(v).trim());
  const lc = (s) => String(s ?? '').toLowerCase();
  const num = (v) => (v === undefined || v === null || v === '' ? null : Number(v));
  const hasOwn = (o, k) => Object.prototype.hasOwnProperty.call(o, k);

  // ---------------------------------------------------------------- grammar (copy of the CommandCompat table rows)
  // Same expressions as lib\CommandCompat.ahk, in ExecuteStep order. The table is the source of truth; the test compares
  // these sources with the table the host sends. They are used to read the ARGUMENTS of a line (with match indices) and to
  // classify when the caller gives no CommandCompat.
  const RULES = [];
  const rule = (command, source, names, replay, rawSource) => RULES.push({ command, source, re: new RegExp(source, 'id'), names, replay, raw: rawSource ? new RegExp(rawSource, 'i') : null });
  rule('Timescale', '^Timescale\\s*=\\s*(.+)$', ['value'], false);
  rule('Timescale', '^(?:Set)?Timescale\\s*\\(\\s*(.+?)\\s*\\)$', ['value'], false);
  rule('ActivateTimescale', '^ActivateTimescale\\s*\\(\\s*(.+?)\\s*\\)$', ['value'], false);
  rule('PursuitPatrol', '^PursuitPatrol\\s*\\(\\s*([^,]+?)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)$', ['id', 'x', 'y'], true);
  rule('EnforcerReposition', '^EnforcerReposition\\s*\\(\\s*([^,]+?)\\s*,\\s*([^,]+?)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)$', ['id', 'towerId', 'x', 'y'], true);
  rule('ActivateEnforcerVan', '^ActivateEnforcerVan\\s*\\(\\s*(\\d*)\\s*\\)$', ['wait'], true);
  rule('SpawnTower', 'SpawnTower\\s*\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*,\\s*(\\d)\\s*,\\s*(.*?)\\s*\\)', ['x', 'y', 'slot', 'id'], true);
  const UPGRADE = 'UpgradeTower\\s*\\(\\s*([^,]+?)\\s*(?:,\\s*(false|true)\\s*)?(?:,\\s*(\\d+)\\s*)?(?:,\\s*(\\d+)\\s*)?(?:,\\s*(\\d+)\\s*)?\\s*\\)';
  rule('UpgradeTower', UPGRADE, ['id', 'skipOpen', 'amount', 'path', 'pathLevel'], true, UPGRADE);
  rule('CloneTower', 'CloneTower\\s*\\(\\s*([^,]+)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)', ['id', 'x', 'y', 'wait'], true);
  rule('ToggleAutoskip', '^ToggleAutoskip\\s*\\(\\s*\\)$', [], false);
  rule('ChangeTargets', 'ChangeTargets\\s*\\(\\s*([^,]+?)\\s*,\\s*([^)]+?)\\s*\\)', ['id', 'target'], false);
  rule('CloneTower', 'CloneTower\\s*\\(\\s*([^,]+)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)', ['id', 'x', 'y'], true);
  rule('ActivateRaiseTheDead', 'ActivateRaiseTheDead\\s*\\(\\s*(\\d+)\\s*\\)', ['wait'], false);
  rule('ActivateRaiseTheDead', 'ActivateRaiseTheDead\\s*\\(\\s*\\)', [], false);
  rule('BrawlerReposition', 'BrawlerReposition\\s*\\(\\s*([^,]+?)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)', ['id', 'x', 'y'], true);
  rule('SetDJTrack', 'SetDJTrack\\s*\\(\\s*(.+?)\\s*\\)', ['track'], false, 'SetDJTrack\\s*\\(\\s*([^\\s,)]+)\\s*\\)');
  rule('Click', '^Click\\s*\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*(?:,\\s*(.+?))?\\s*\\)$', ['x', 'y', 'button'], true);
  rule('Send', '^Send\\s*\\(\\s*"([^"]+)"\\s*,\\s*hold:=(\\d+)\\s*\\)$', ['key', 'ms'], true);
  rule('Sleep', '^Sleep\\s*\\(\\s*(\\d+)\\s*\\)$', ['ms'], true);
  rule('Commander', 'Commander\\s*:=\\s*true', [], false);
  rule('SellTower', 'SellTower\\s*\\(\\s*([^)]+?)\\s*\\)', ['id'], false);
  // Forms: (Name) (Name, wait) (Name, x, y) (Name, x, y, wait). Same expression as the table row.
  rule('UseAbility', '^UseAbility\\s*\\(\\s*([^,()]+?)((?:\\s*,\\s*\\d{1,9}){0,3})\\s*\\)$', ['ability', 'nums'], true);
  const SPATIAL_GUARD = /^(?:PursuitPatrol|EnforcerReposition|ActivateEnforcerVan)\b/i;
  const DECORATION = [/^-{3,}/, /^(?:title|author|desc|time|income)\s*=/i, /^={3,}/];

  // CommandCompatSkipsCommand: true when a line that holds a command the macro ran (hit, its match in step) holds another one
  // besides, which the macro skips without a word. A malformed one counts too.
  function localSkips(step, hit) {
    const rest = trim(`${step.slice(0, hit.index)} ${step.slice(hit.index + hit[0].length)}`);
    if (rest === '') return false;
    const known = (name) => lc(name) === 'settimescale' || RULES.some((r) => lc(r.command) === lc(name));
    for (const call of rest.matchAll(/([A-Za-z_][A-Za-z0-9_]*)\s*\(/g)) if (known(call[1])) return true;
    return RULES.some((r) => new RegExp(r.source, 'i').test(rest));
  }

  // Classification without CommandCompat (fallback): { class, command, step, warning }. It has no ability catalog, so a
  // UseAbility name is not judged here.
  function localClassifyLine(line) {
    const raw = trim(line);
    if (raw === '') return { class: 'blank', command: '', step: '', warning: '' };
    const step = stripComment(raw);
    const byStep = (s) => {
      if (DECORATION.some((p) => p.test(s))) return { class: 'decoration', command: '', step: '', warning: '' };
      if (/^\[[^\]]+\]/.test(s)) return { class: 'decoration', command: '', step: '', warning: '' };
      for (const r of RULES) {
        // ExecuteStep drops a line starting with a spatial name that did not match its full form, right before SpawnTower
        if (r.command === 'SpawnTower' && SPATIAL_GUARD.test(s)) return { class: 'ignored_by_macro', command: lc(/^\w+/.exec(s)[0]) === 'pursuitpatrol' ? 'PursuitPatrol' : lc(/^\w+/.exec(s)[0]) === 'enforcerreposition' ? 'EnforcerReposition' : 'ActivateEnforcerVan', reason: 'bad_arguments', step: s, warning: '' };
        const m = new RegExp(r.source, 'i').exec(s);
        if (m) {
          const warning = localSkips(s, m) ? 'other_command_skipped' : '';
          return { class: r.replay ? 'supported' : 'macro_only', command: r.command, step: m[0], warning };
        }
      }
      const name = /^([A-Za-z_][A-Za-z0-9_]*)/.exec(s);
      const known = name ? RULES.find((q) => lc(q.command) === lc(name[1]) || (lc(name[1]) === 'settimescale' && q.command === 'Timescale')) : null;
      return { class: 'ignored_by_macro', command: known ? known.command : '', reason: known ? 'bad_arguments' : 'unknown_command', step: s, warning: '' };
    };
    for (const r of RULES) {
      if (!r.raw) continue;
      const hit = r.raw.exec(raw);
      if (!hit) continue;
      let warning = '';
      if (step === '') warning = 'commented_command_runs';
      else if (!r.raw.test(step)) warning = 'commented_command_replaces';
      else if (byStep(step).command !== r.command || localSkips(step, r.raw.exec(step))) warning = 'other_command_skipped';
      return { class: r.replay ? 'supported' : 'macro_only', command: r.command, step: hit[0], warning };
    }
    if (step === '') return { class: 'comment', command: '', step: '', warning: '' };
    return byStep(step);
  }

  // ---------------------------------------------------------------- forms
  const T = (name, label, type, extra) => Object.assign({ name, label, type }, extra || {});
  const nameOfInt = (v) => String(Math.trunc(Number(v)));

  const FORMS = [];
  const form = (command, kind, group, label, hint, fields, defaults, build) => {
    FORMS.push({ command, kind, group, label, hint, fields, defaults, build });
  };

  form('SpawnTower', 'place', 'Towers', 'Place tower', 'Puts a tower from your loadout on the map.',
    [T('slot', 'Slot', 'slot', { min: 1, max: 5 }), T('point', 'Position', 'point'), T('id', 'Tower ID', 'text', { optional: true })],
    { slot: 1, x: 960, y: 540 },
    (a) => `SpawnTower(${nameOfInt(a.x)}, ${nameOfInt(a.y)}, ${nameOfInt(a.slot)}, ${a.id})`);

  form('UpgradeTower', 'upgrade', 'Towers', 'Upgrade tower', 'Buys upgrades for a tower. Optional: bottom path and the last trunk level.',
    [T('id', 'Tower', 'tower'), T('amount', 'Levels', 'int', { min: 1, max: 99 }),
      // ui 'branch': the step list shows it as Top / Bottom. The macro buys the bottom path only with 2; 0, 1 or no value buy the top.
      T('path', 'Path', 'int', { min: 0, max: 2, optional: true, ui: 'branch' }),
      T('pathLevel', 'Last trunk level', 'int', { min: 0, max: 9, optional: true, placeholder: 'Default: 4' }),
      T('skipOpen', 'Tower already open', 'bool', { optional: true })],
    { amount: 1, path: 0, pathLevel: null, skipOpen: false },
    (a) => {
      const amount = a.amount == null || a.amount === '' ? 1 : Number(a.amount);
      const path = a.path == null || a.path === '' ? 0 : Number(a.path);
      const pathLevel = a.pathLevel == null || a.pathLevel === '' ? null : Number(a.pathLevel);
      const skip = a.skipOpen === true || lc(a.skipOpen) === 'true';
      const tail = [];
      if (pathLevel !== null && path !== 0) tail.push(skip ? 'true' : 'false', amount, path, pathLevel);
      else if (path !== 0) tail.push(skip ? 'true' : 'false', amount, path);
      else if (amount !== 1) tail.push(skip ? 'true' : 'false', amount);
      else if (skip) tail.push('true');
      return `UpgradeTower(${[a.id, ...tail].join(', ')})`;
    });

  form('SellTower', 'sell', 'Towers', 'Sell tower', 'The macro sells the tower (the Sandbox replay does not).',
    [T('id', 'Tower', 'tower')], {}, (a) => `SellTower(${a.id})`);

  form('ChangeTargets', 'target', 'Towers', 'Change target', 'Cycles the tower targeting to the chosen mode.',
    [T('id', 'Tower', 'tower'), T('target', 'Target', 'choice', { choices: TARGETS })],
    { target: 'First Enemy' }, (a) => `ChangeTargets(${a.id}, ${a.target})`);

  form('CloneTower', 'spatial', 'Abilities', 'Clone tower', 'Hologram ability: clones a tower at a point.',
    [T('id', 'Tower', 'tower'), T('point', 'Position', 'point'), T('wait', 'Wait before (ms)', 'ms', { optional: true })],
    { wait: null },
    (a) => `CloneTower(${a.id}, ${nameOfInt(a.x)}, ${nameOfInt(a.y)}${Number(a.wait) > 0 ? ', ' + nameOfInt(a.wait) : ''})`);

  form('PursuitPatrol', 'spatial', 'Abilities', 'Move patrol', 'Moves the patrol area of a Pursuit.',
    [T('id', 'Pursuit', 'tower', { towerFilter: 'Pursuit' }), T('point', 'Position', 'point')], {},
    (a) => `PursuitPatrol(${a.id}, ${nameOfInt(a.x)}, ${nameOfInt(a.y)})`);

  form('EnforcerReposition', 'spatial', 'Abilities', 'Helicopter carry', 'An Enforcer helicopter carries a tower to a point.',
    [T('id', 'Enforcer', 'tower', { towerFilter: 'Enforcer' }), T('towerId', 'Carried tower', 'tower'), T('point', 'Position', 'point')], {},
    (a) => `EnforcerReposition(${a.id}, ${a.towerId}, ${nameOfInt(a.x)}, ${nameOfInt(a.y)})`);

  form('BrawlerReposition', 'spatial', 'Abilities', 'Move Brawler', 'Moves a Brawler with its reposition ability.',
    [T('id', 'Brawler', 'tower', { towerFilter: 'Brawler' }), T('point', 'Position', 'point')], {},
    (a) => `BrawlerReposition(${a.id}, ${nameOfInt(a.x)}, ${nameOfInt(a.y)})`);

  // In the macro the wait of these four commands is a pause BEFORE the action (Main.ahk CloneTower and ActivateRaiseTheDead,
  // SpatialActions ActivateEnforcerVan, AbilityActions UseAbility), not after it.
  form('ActivateEnforcerVan', 'ability', 'Abilities', 'SWAT Van', 'Uses the SWAT Van ability (bottom-path Enforcer, level 5+).',
    [T('wait', 'Wait before (ms)', 'ms', { optional: true })], { wait: null },
    (a) => `ActivateEnforcerVan(${Number(a.wait) > 0 ? nameOfInt(a.wait) : ''})`);

  form('ActivateRaiseTheDead', 'ability', 'Abilities', 'Raise the Dead', 'Presses the Raise the Dead key.',
    [T('wait', 'Wait before (ms)', 'ms', { optional: true })], { wait: null },
    (a) => `ActivateRaiseTheDead(${Number(a.wait) > 0 ? nameOfInt(a.wait) : ''})`);

  form('SetDJTrack', 'dj', 'Abilities', 'DJ track', 'Picks the DJ track. The tower must have the ID DJ.',
    [T('track', 'Track', 'choice', { choices: DJ_TRACKS })], { track: 'Green' }, (a) => `SetDJTrack("${a.track}")`);

  form('UseAbility', 'ability', 'Abilities', 'Use ability', 'Uses an ability from the catalog, optionally aimed at a point.',
    // the limits are AbilityParseStep's: coordinates up to 20000, wait up to 600000 ms
    [T('ability', 'Ability', 'choice', { choices: [] }), T('point', 'Aim at', 'point', { optional: true, max: 20000 }), T('wait', 'Wait before (ms)', 'ms', { optional: true, max: 600000 })],
    { wait: null },
    (a) => {
      const hasPoint = a.x != null && a.x !== '' && a.y != null && a.y !== '';
      const wait = Number(a.wait) > 0 ? nameOfInt(a.wait) : '';
      const parts = [a.ability];
      if (hasPoint) parts.push(nameOfInt(a.x), nameOfInt(a.y));
      if (wait) parts.push(wait);
      return `UseAbility(${parts.join(', ')})`;
    });

  form('Commander', 'commander', 'Match', 'Commander in loadout', 'Tells the macro a Commander is in the loadout.', [], {}, () => 'Commander := true');
  form('ToggleAutoskip', 'autoskip', 'Match', 'Toggle auto skip', 'Presses the auto skip toggle.', [], {}, () => 'ToggleAutoskip()');
  form('Timescale', 'timescale', 'Match', 'Game speed', 'Sets the game speed (needs a timescale ticket).',
    [T('value', 'Speed', 'choice', { choices: TIMESCALES })], { value: '2x' }, (a) => `Timescale=${a.value}`);
  // Spends the timescale ticket at this step (lib\Timescale.ahk). Only 1.5x and 2x: a ticket cannot be activated at another speed.
  form('ActivateTimescale', 'activatetimescale', 'Match', 'Activate x2',
    'Spends a timescale ticket at this step and goes to this speed, only if Timescale is on in the macro. Without this step the ticket is spent at the start of the match.',
    [T('value', 'Speed', 'choice', { choices: ACTIVATE_SPEEDS })], { value: '2x' }, (a) => `ActivateTimescale(${a.value})`);
  form('Sleep', 'wait', 'Match', 'Wait', 'Waits before the next step.', [T('ms', 'Time (ms)', 'ms', { min: 0 })], { ms: 1000 }, (a) => `Sleep(${nameOfInt(a.ms)})`);
  form('Click', 'click', 'Input', 'Click', 'Clicks a point of the 1920x1009 base screen.',
    [T('point', 'Position', 'point'), T('button', 'Button', 'choice', { choices: ['Left', 'Right'] })], { button: 'Left', x: 960, y: 540 },
    (a) => `Click(${nameOfInt(a.x)}, ${nameOfInt(a.y)}${lc(a.button) === 'right' ? ', Right' : ''})`);
  form('Send', 'key', 'Input', 'Hold key', 'Holds a key for some time.',
    [T('key', 'Key', 'key'), T('ms', 'Hold (ms)', 'ms', { min: 0 })], { key: 'w', ms: 500 }, (a) => `Send("${a.key}", hold:=${nameOfInt(a.ms)})`);
  form('Note', 'note', 'Notes', 'Note', 'A comment line. The macro skips it.', [T('text', 'Text', 'text')], { text: '' },
    (a) => (String(a.text ?? '').trim() === '' ? ';' : `; ${String(a.text).trim()}`));
  form('Separator', 'separator', 'Notes', 'Separator', 'A decorative line to split the strategy in parts.', [T('text', 'Title', 'text', { optional: true })], { text: '' },
    (a) => (String(a.text ?? '').trim() === '' ? '------------------------' : `------------------------ ( ${String(a.text).trim()} )`));

  const formOf = (command) => FORMS.find((f) => f.command === command) || null;

  function registerForm(next) {
    if (!next || !next.command) return false;
    const index = FORMS.findIndex((f) => f.command === next.command);
    if (index < 0) FORMS.push(Object.assign({ kind: 'ability', group: 'Abilities', label: next.command, hint: '', fields: [], defaults: {} }, next));
    else FORMS[index] = Object.assign({}, FORMS[index], next);
    return true;
  }

  const choiceValues = (field) => (field.choices || []).map((c) => (c && typeof c === 'object' ? String(c.value ?? c.id) : String(c)));

  // ---------------------------------------------------------------- ability names (lib\AbilityCatalog.ahk)
  // AbilityUnquote: one pair of matching quotes around the name goes. AbilityNormalize: letters and digits only, lowercase.
  function unquoteName(text) {
    let s = trim(text);
    if (s.length >= 2 && (s[0] === '"' || s[0] === "'") && s[s.length - 1] === s[0]) s = trim(s.slice(1, -1));
    return s;
  }
  const abilityKey = (text) => String(text ?? '').replace(/[^A-Za-z0-9]/g, '').toLowerCase();
  // AbilityFind over the catalog the host sent (id, aliases): the entry or null. A lone quote never names an ability.
  function findAbility(catalog, name) {
    const bare = unquoteName(name);
    if (/^["']|["']$/.test(bare)) return null;
    const key = abilityKey(bare);
    if (!key || !Array.isArray(catalog)) return null;
    return catalog.find((a) => abilityKey(a.id) === key || (Array.isArray(a.aliases) && a.aliases.some((x) => abilityKey(x) === key))) || null;
  }

  // ---------------------------------------------------------------- validation of values
  const idError = (id) => {
    const s = String(id ?? '');
    if (s === '') return 'The tower ID is empty';
    if (s !== s.trim()) return 'The tower ID cannot start or end with a space';
    if (/[,();\r\n]/.test(s)) return 'The tower ID cannot contain , ( ) ; or line breaks';
    return '';
  };

  // Returns { value } (canonical) or { error } for one value of one form field.
  function checkValue(f, key, value) {
    const label = f.label;
    // a value is text, a number or a boolean: an object or NaN would be written as "[object Object]" or "NaN"
    if ((value !== null && typeof value === 'object') || typeof value === 'function' || (typeof value === 'number' && !Number.isFinite(value))) return { error: `${label} is not valid` };
    const optionalEmpty = f.optional && (value === null || value === undefined || value === '');
    switch (f.type) {
      case 'tower': {
        const e = idError(value);
        return e ? { error: e } : { value: String(value) };
      }
      case 'towerName':
      case 'text': {
        const s = String(value ?? '');
        if (/[\r\n]/.test(s)) return { error: `${label} cannot contain line breaks` };
        if (f.name === 'id') {
          if (optionalEmpty) return { value: null };
          const e = idError(s);
          return e ? { error: e } : { value: s };
        }
        if (s === '' && !f.optional && f.name !== 'text') return { error: `${label} is empty` };
        return { value: s };
      }
      case 'slot':
      case 'int':
      case 'ms':
      case 'point': {
        if (optionalEmpty) return { value: null };
        if (!isInt(value)) return { error: `${key === 'x' || key === 'y' ? key.toUpperCase() : label} must be a whole number` };
        const n = Number(value);
        const min = f.type === 'ms' || f.type === 'point' ? Math.max(0, f.min ?? 0) : f.min;
        if (min !== undefined && n < min) return { error: `${key === 'x' || key === 'y' ? key.toUpperCase() : label} must be ${min} or more` };
        if (f.max !== undefined && n > f.max) return { error: `${key === 'x' || key === 'y' ? key.toUpperCase() : label} must be ${f.max} or less` };
        return { value: n };
      }
      case 'choice': {
        if (optionalEmpty) return { value: null };
        // a required choice is never empty: String(null) would pass the identifier check below and be written as "null"
        if (value === null || value === undefined || trim(value) === '') return { error: `${label} is missing` };
        const choices = choiceValues(f);
        if (!choices.length) {
          // Free text (the ability of UseAbility): what AbilityFind accepts. Quotes around the name, spaces, hyphens and the
          // apostrophe of "Warrior's Call" are fine; the macro cuts the argument at , ( ) and ;, and a lone quote is a typo.
          const s = trim(String(value));
          const bare = unquoteName(s);
          const ok = !/[,();\r\n]/.test(s) && abilityKey(bare) !== '' && !/^["']|["']$/.test(bare);
          return ok ? { value: s } : { error: `${label} is not valid` };
        }
        // speeds are written with or without the x (2 or 2x)
        const hit = choices.find((c) => lc(c) === lc(String(value).trim()) || (f.name === 'value' && lc(c) === `${lc(String(value).trim())}x`));
        return hit !== undefined ? { value: hit } : { error: `${label}: "${value}" is not one of ${choices.join(', ')}` };
      }
      case 'key': {
        const s = String(value ?? '');
        if (s === '' || /["\r\n]/.test(s)) return { error: 'The key is empty or has quotes or line breaks' };
        // the macro cuts a step at the first ";" (a comment), quotes or not, so Send(";", ...) would reach it as Send("
        if (s.includes(';')) return { error: 'The key cannot be ";": the macro reads it as the start of a comment' };
        return { value: s };
      }
      case 'bool':
        return { value: value === true || lc(value) === 'true' };
      default:
        return { value };
    }
  }

  const fieldOfKey = (fm, key) => fm.fields.find((f) => f.name === key || (f.type === 'point' && (key === 'x' || key === 'y'))) || null;

  // PlayStrategy searches UpgradeTower( and SetDJTrack( on the RAW line, comment included: a note or a separator that holds one
  // is not skipped, it buys the upgrade or changes the track. '' when the line is fine, otherwise the reason to refuse it.
  function commentRunsError(line) {
    const step = stripComment(line);
    const plainText = step === '' || DECORATION.some((p) => p.test(step));
    if (!plainText) return '';
    const hit = RULES.find((r) => r.raw && r.raw.test(line));
    return hit
      ? `The macro runs ${hit.command}(...) even when it is written in a comment, so this text would not be skipped. Reword it`
      : '';
  }

  // Validates a whole args object for build/insert: fills defaults, rejects missing required values.
  // `keep` (an edit of a line that exists): the arguments the line already has. The ones the edit does not change are taken as they
  // are, so a spelling the macro accepts (a quoted or aliased ability name) is not rejected by the stricter check of new values.
  function normalizeArgs(fm, args, keep) {
    if (fm.kind === 'note' || fm.kind === 'separator') {
      const why = commentRunsError(fm.build(Object.assign({}, fm.defaults || {}, args || {})));
      if (why) return { error: why };
    }
    const merged = Object.assign({}, fm.defaults || {}, args || {});
    const out = {};
    const empty = (v) => v === undefined || v === null || v === '';
    for (const f of fm.fields) {
      const keys = f.type === 'point' ? ['x', 'y'] : [f.name];
      if (f.type === 'point' && f.optional && empty(merged.x) !== empty(merged.y)) return { error: `${f.label}: give both X and Y, or neither` };
      for (const key of keys) {
        const v = merged[key];
        if (keep && hasOwn(keep, key) && sameValue(key, keep[key], v) && !(empty(v) && !f.optional)) {
          out[key] = empty(v) ? null : v;
          continue;
        }
        if ((v === undefined || v === null || v === '') && !f.optional) {
          if (f.type === 'text' && f.name === 'text') {
            out[key] = '';
            continue;
          }
          return { error: `${f.label} is missing` };
        }
        const r = checkValue(f, key, v);
        if (r.error) return { error: r.error };
        out[key] = r.value;
      }
    }
    return { args: out };
  }

  // ---------------------------------------------------------------- one line
  // Reads one step line. `item` = the CommandCompat item for it (or null: classify locally). Returns the public step data plus
  // private fields (_spans, _call) used by the editor.
  function readLine(line, item, nowarn) {
    const trimmed = trim(line);
    const cls = item || localClassifyLine(line);
    const out = { kind: 'raw', command: '', args: {}, text: trimmed, comment: '', runs: 'yes', issues: [], _spans: {}, _call: null, _form: null };
    const tail = (s) => {
      const i = line.indexOf(s);
      return i < 0 ? '' : line.slice(i + s.length);
    };
    const commentOf = (s) => trim(tail(s).replace(/^\s*;?/, ''));
    if (cls.class === 'blank') return null;
    if (cls.class === 'comment') {
      out.kind = 'note';
      out.args = { text: trimmed.replace(/^;+\s*/, '') };
      return out;
    }
    if (cls.class === 'decoration') {
      out.kind = /^(?:-{3,}|={3,})/.test(trimmed) ? 'separator' : 'note';
      out.args = { text: trimmed };
      return out;
    }
    out.runs = cls.class === 'supported' ? 'yes' : cls.class === 'macro_only' ? 'macro' : 'no';
    // UseAbility with a name or a point the macro drops: the line has the form of an ability, so it stays editable as one (the
    // fix is usually a different ability or point) while it is shown as a line the macro ignores.
    const ignoredAbility = cls.class === 'ignored_by_macro' && cls.command === 'UseAbility' && cls.reason === 'bad_arguments';
    if (cls.class === 'ignored_by_macro') {
      out.runs = 'no';
      const bad = cls.reason === 'bad_arguments' || (cls.command && cls.reason !== 'unknown_command');
      out.issues.push({
        code: 'not_understood',
        level: 'error',
        message: cls.command && bad ? `The macro ignores this line: ${cls.command} has the wrong arguments` : 'The macro does not know this command and skips the line',
      });
      if (!ignoredAbility) return out;
    }
    const stepText = cls.step || stripComment(trimmed);
    const pos = line.indexOf(stepText);
    let rules = RULES.filter((r) => r.command === cls.command);
    let parsed = null;
    if (pos >= 0) {
      for (const r of rules) {
        const m = r.re.exec(stepText);
        if (m && m.index === 0 && m[0].length === stepText.length) {
          parsed = { r, m };
          break;
        }
      }
    }
    const warn = cls.warning;
    if (warn === 'commented_command_replaces' || warn === 'other_command_skipped') {
      out.command = cls.command;
      out.issues.push({
        code: warn,
        level: 'warn',
        message: warn === 'other_command_skipped' ? `The macro runs only ${cls.command} on this line and skips the rest` : `The macro runs the ${cls.command} inside the comment`,
      });
      return out;
    }
    if (!parsed) {
      out.command = cls.command;
      if (ignoredAbility) return out;
      out.issues.push({ code: 'not_understood', level: 'warn', message: 'This line has more than one command or extra text: edit it as text' });
      return out;
    }
    const { r, m } = parsed;
    const fm = formOf(cls.command);
    if (!fm) {
      out.command = cls.command;
      return out;
    }
    out.kind = fm.kind;
    out.command = cls.command;
    out._form = fm;
    out._call = [pos, pos + stepText.length];
    if (cls.command === 'UseAbility') {
      const nums = (m[2].match(/\d+/g) || []).map(Number);
      out.args = { ability: trim(m[1]), x: null, y: null, wait: null };
      if (nums.length === 1) out.args.wait = nums[0];
      else if (nums.length >= 2) {
        out.args.x = nums[0];
        out.args.y = nums[1];
        if (nums.length === 3) out.args.wait = nums[2];
      }
    } else {
      const args = {};
      r.names.forEach((name, i) => {
        const raw = m[i + 1];
        const ix = m.indices[i + 1];
        if (raw === undefined) return;
        if (ix) out._spans[name] = [pos + ix[0], pos + ix[1]];
        if (name === 'skipOpen') args[name] = lc(raw) === 'true';
        else if (['x', 'y', 'slot', 'amount', 'path', 'pathLevel', 'ms', 'wait'].includes(name)) args[name] = raw === '' ? null : Number(raw);
        else if (name === 'id' || name === 'towerId' || name === 'key' || name === 'target' || name === 'value') args[name] = trim(raw);
        else if (name === 'track') args[name] = trim(raw).replace(/^[ "]+|[ "]+$/g, '');
        else if (name === 'button') args[name] = /right/i.test(raw) ? 'Right' : 'Left';
        else args[name] = raw;
      });
      if (cls.command === 'UpgradeTower') {
        if (args.skipOpen === undefined) args.skipOpen = false;
        if (args.amount === undefined) args.amount = 1;
        if (args.path === undefined) args.path = 0;
        if (args.pathLevel === undefined) args.pathLevel = null;
      }
      if (cls.command === 'Click' && args.button === undefined) args.button = 'Left';
      if (['ActivateEnforcerVan', 'ActivateRaiseTheDead', 'CloneTower'].includes(cls.command) && args.wait === undefined) args.wait = null;
      if (cls.command === 'Timescale' || cls.command === 'ActivateTimescale') args.value = String(args.value).replace(/^["' \t]+|["' \t]+$/g, '');
      out.args = args;
    }
    // The comment that ends the line (for a commented-out command that runs, the command itself is in the comment)
    out.comment = warn === 'commented_command_runs' ? '' : commentOf(stepText);
    if (warn === 'commented_command_runs' && !nowarn) {
      out.issues.push({ code: 'runs_although_commented', level: 'warn', message: 'Commented out, but the macro still runs it' });
    }
    return out;
  }

  // ---------------------------------------------------------------- document analysis
  const HEAD_SETTINGS = /^\[Settings\]/i;
  const HEAD_STEPS = /^\[Steps\]/i;
  const HEAD_ANY = /^\[[^\]]+\]/;

  const sameUpgrade = (a, b) =>
    a.args.id === b.args.id && Boolean(a.args.skipOpen) === Boolean(b.args.skipOpen) && Number(a.args.path) === Number(b.args.path) &&
    (Number(a.args.path) === 0 || (a.args.pathLevel ?? 4) === (b.args.pathLevel ?? 4));

  // Structure of the text: which lines are headings / steps / blank, the steps (grouped), settings and ctx-independent facts.
  function analyze(text, ctx) {
    ctx = ctx || {};
    const parts = splitLines(text);
    const lines = parts.lines;
    const n = lines.length;
    const nl = detectNewline(text);
    let items = null;
    if (typeof ctx.classify === 'function') {
      items = new Map();
      for (const it of ctx.classify(String(text ?? '')) || []) items.set(it.lineNo, it);
    }
    const kind = new Array(n).fill('other');
    // Main.ahk LoadStrategyFile switches the steps on at every [Steps] line and off at every [Settings] one, so a file can have
    // several blocks. region[i]: the line belongs to one of them (heading, step or blank); block[i]: which one (1, 2, ...).
    const region = new Array(n).fill(false);
    const block = new Array(n).fill(0);
    let blockNo = 0;
    let inSteps = false;
    let inSettings = false;
    let head = -1;
    let regionEnd = n;
    let settingsHead = -1;
    let settingsEnd = n;
    const settings = {};
    const settingLines = [];
    const rawLines = [];
    for (let i = 0; i < n; i += 1) {
      const t = trim(i === 0 ? lines[i].replace(/^\uFEFF/, '') : lines[i]);
      if (HEAD_SETTINGS.test(t)) {
        if (inSteps && head >= 0 && regionEnd === n) regionEnd = i;
        inSteps = false;
        inSettings = true;
        kind[i] = 'headingSettings';
        if (settingsHead < 0) settingsHead = i;
        continue;
      }
      if (HEAD_STEPS.test(t)) {
        inSteps = true;
        inSettings = false;
        kind[i] = 'headingSteps';
        if (head < 0) head = i;
        blockNo += 1;
        region[i] = true;
        block[i] = blockNo;
        continue;
      }
      if (inSteps) {
        if (HEAD_ANY.test(t)) inSettings = false;
        kind[i] = t === '' ? 'blank' : 'step';
        region[i] = true;
        block[i] = blockNo;
        continue;
      }
      if (HEAD_ANY.test(t)) {
        if (inSettings && settingsHead >= 0 && settingsEnd === n) settingsEnd = i;
        inSettings = false;
        kind[i] = 'headingOther';
        continue;
      }
      kind[i] = t === '' ? 'blank' : 'other';
      if (inSettings && t !== '') {
        const m = /^\s*([^=;[\s][^=]*?)\s*=(.*)$/.exec(lines[i]);
        if (m) {
          const key = m[1];
          const known = SETTINGS.find((s) => lc(s.key) === lc(key));
          const name = known ? known.key : key;
          if (!hasOwn(settings, name)) settings[name] = { value: trim(m[2]), line: i + 1 };
          settingLines.push({ index: i, name });
        }
      }
    }
    // end of the first [Settings] section (a heading of any kind, or a step-region start)
    if (settingsHead >= 0) {
      settingsEnd = n;
      for (let i = settingsHead + 1; i < n; i += 1) {
        const t = trim(lines[i]);
        if (HEAD_ANY.test(t)) {
          settingsEnd = i;
          break;
        }
      }
    }
    let lastNonBlank = head;
    const infos = new Map();
    const steps = [];
    let prev = null;
    for (let i = Math.max(head + 1, 0); head >= 0 && i < n; i += 1) {
      if (kind[i] !== 'step') continue;
      lastNonBlank = i;
      const info = readLine(lines[i], items ? items.get(i + 1) || null : null);
      if (!info) continue;
      info.index = i;
      info.block = block[i];
      info.explicitAmount = hasOwn(info._spans, 'amount');
      infos.set(i, info);
      const step = Object.assign({}, info, { lines: [i + 1], key: `L${i + 1}`, members: [info] });
      // blocks are never merged: upgrades on both sides of a [Settings] stay two purchases
      if (info.kind === 'upgrade' && prev && prev.kind === 'upgrade' && prev.block === info.block && prev.runs === info.runs && sameUpgrade(prev, step)) {
        prev.lines.push(i + 1);
        prev.members.push(info);
        prev.args = Object.assign({}, prev.args, { amount: Number(prev.args.amount) + Number(info.args.amount) });
        prev.issues = prev.issues.concat(info.issues.filter((x) => !prev.issues.some((y) => y.code === x.code)));
        continue;
      }
      if (info.kind === 'upgrade') step.count = Number(info.args.amount);
      steps.push(step);
      prev = step;
    }
    for (const s of steps) if (s.kind === 'upgrade') s.count = s.members.reduce((a, m) => a + Number(m.args.amount), 0);
    // a non-upgrade step in between breaks a group: handled by `prev` being replaced above
    const loadoutText = settings.requiredTowers ? settings.requiredTowers.value : '';
    const loadout = loadoutText === '' ? [] : loadoutText.split(',').map(trim);
    while (loadout.length && loadout[loadout.length - 1] === '') loadout.pop();
    return { parts, lines, kind, region, block, n, nl, head, regionEnd, lastNonBlank, steps, infos, settings, settingLines, settingsHead, settingsEnd, loadout, ctx };
  }

  // ---------------------------------------------------------------- settings table
  const toggle = (key, label, hint, on, off) => ({ key, label, type: 'toggle', hint, on, off });
  const SETTINGS = [
    { key: 'map', label: 'Map', type: 'text', hint: 'Map name, as the game shows it.' },
    { key: 'difficulty', label: 'Mode', type: 'choice', choices: DIFFICULTIES, hint: 'Game mode the macro joins.' },
    { key: 'requiredTowers', label: 'Loadout', type: 'towers', hint: 'Up to 5 towers. The order is the hotbar slot (1 to 5). Start a name with "G " for a golden tower.' },
    { key: 'modifiers', label: 'Modifiers', type: 'multi', choices: MODIFIERS, hint: 'Match modifiers the macro enables in the map menu.', split: (v) => splitModifiers(v), join: (list, previous) => joinModifiers(list, previous) },
    toggle('autoChain', 'Call of Arms', 'Use Call of Arms automatically.', 'ON', 'OFF'),
    toggle('autoCaravan', 'Support Caravan', 'Use Support Caravan automatically.', 'ON', 'OFF'),
    toggle('autoDropTheBeat', 'Drop the Beat', 'Use Drop the Beat automatically (needs a DJ at level 3).', 'ON', 'OFF'),
    toggle('autoSkip', 'Auto skip waves', 'Skip waves automatically.', 'ON', 'OFF'),
    toggle('abilitySpam', 'Ability spam', 'Keep using tower abilities.', 'ON', 'OFF'),
    toggle('moveEnabled', 'Walk after aligning', 'Walk after aligning the camera so the view is not blocked.', '1', '0'),
    { key: 'moveDirection', label: 'Walk direction', type: 'choice', choices: ['W', 'A', 'S', 'D'], hint: 'Key held to walk when walking is on.' },
    { key: 'moveDuration', label: 'Walk time (ms)', type: 'int', hint: 'How long the key is held. Default 750.' },
  ];

  function splitModifiers(value) {
    const list = Array.isArray(value) ? value : String(value ?? '').split(',');
    const out = [];
    for (const raw of list) {
      const item = trim(raw);
      if (item === '') continue;
      const full = MODIFIERS.find((m) => lc(m) === lc(item)) || (item.length === 3 ? MODIFIERS.find((m) => lc(m.slice(0, 3)) === lc(item)) : undefined);
      const name = full || item;
      if (!out.some((x) => lc(x) === lc(name))) out.push(name);
    }
    return out;
  }
  // The macro types each modifier into the map-menu search box (ApplyModifiers in Main.ahk), so a short code such as Gla works
  // as well as the full name. With the previous value, an item already in the file keeps the text it had; new ones get the
  // full name; an unknown code is never dropped.
  const joinModifiers = (list, previous) => {
    const before = String(previous ?? '').split(',').map(trim).filter(Boolean);
    const canon = (item) => splitModifiers([item])[0];
    return (list || []).map((name) => before.find((b) => lc(canon(b)) === lc(name)) || name).join(', ');
  };

  // ---------------------------------------------------------------- model
  // The type of a tower for the limit of the game: its name without the golden mark, in lower case.
  const towerTypeKey = (name) => lc(trim(trim(String(name ?? '')).replace(/^G\s+(?=\S)/i, '')));

  // The modifier names that mean Limitation, the way the macro reads them (IsLimitationModifier in lib/TowerLimits.ahk): lower
  // case and trimmed, at least 3 letters, and "limitation" starts with it ("Lim", "LIMIT" yes; "Li", "Limx" no).
  const isLimitation = (item) => {
    const n = lc(trim(item));
    return n.length >= 3 && 'limitation'.startsWith(n);
  };
  const hasLimitation = (value) => (Array.isArray(value) ? value : String(value ?? '').split(',')).some(isLimitation);

  // Towers alive, the way the macro counts them (Main.ahk SpawnTower/SellTower): every Place is one more alive tower and tracks its
  // ID (a repeated ID overwrites the tracked entry: the game has two towers, the macro follows one); a Sell of a tracked ID frees
  // one (of the type that was tracked) and untracks it; a Sell of an untracked ID frees nothing. `types` has no prototype: its
  // keys are tower names, which come from files.
  function towerTally(limitOf) {
    const tracked = new Map();
    const types = Object.create(null);
    const tally = {
      alive: 0,
      types,
      has: (id) => tracked.has(id),
      add(id, name) {
        const key = towerTypeKey(name);
        tracked.set(id, key);
        tally.alive += 1;
        if (!key) return null;
        const t = types[key] || (types[key] = { name: trim(trim(String(name)).replace(/^G\s+(?=\S)/i, '')), count: 0, limit: limitOf(name) });
        t.count += 1;
        return t;
      },
      remove(id) {
        if (!tracked.has(id)) return false;
        const key = tracked.get(id);
        tracked.delete(id);
        tally.alive -= 1;
        if (key) types[key].count -= 1;
        return true;
      },
    };
    return tally;
  }

  // What is alive right after the step at `line` (steps are the ones of parse, with their towerName): { total, types }, the same
  // counts parse makes for the whole strategy. Without a line, at the end.
  function towerCountsAt(steps, line, limitOf) {
    const tally = towerTally(typeof limitOf === 'function' ? limitOf : () => null);
    for (const s of steps || []) {
      if (line !== undefined && line !== null && s.lines[0] > line) break;
      if (s.kind === 'place') tally.add(s.args.id, s.towerName || '');
      else if (s.kind === 'sell') tally.remove(s.args.id);
    }
    return { total: tally.alive, types: tally.types };
  }

  // What the strategy needs in towers alive at once: the text the settings panel shows.
  function towerSummary(stats) {
    if (!stats || !stats.peak) return '';
    const head = `Towers: up to ${stats.peak} at once`;
    const sure = stats.baseConfirmed ? '' : ' (to confirm)';
    if (stats.overMax) {
      if (stats.baseConfirmed) return `${head} \u00b7 more than the game allows even with Re-enforcements ${TOWER_LIMITS.skillLevels}`;
      return `${head} \u00b7 more than ${stats.base}${stats.limitation ? ' with Limitation' : ''} plus Re-enforcements ${TOWER_LIMITS.skillLevels}${sure}`;
    }
    return stats.skill ? `${head} \u00b7 needs Re-enforcements ${stats.skill}${sure}` : head;
  }

  function towerNameFor(doc, ctx, id, slot) {
    ctx = ctx || {};
    const entry = slot >= 1 ? doc.loadout[slot - 1] : '';
    if (entry) return entry.replace(/^G\s+(?=\S)/i, '');
    const viaCtx = typeof ctx.towerNameOf === 'function' ? ctx.towerNameOf(id) : '';
    if (viaCtx) return String(viaCtx);
    const known = (ctx.knownTowers || []).filter((k) => lc(id).startsWith(lc(k).replace(/\s+/g, ''))).sort((a, b) => b.length - a.length)[0];
    if (known) return known;
    return String(id).replace(/\d+$/, '');
  }

  function parse(text, ctx) {
    ctx = ctx || {};
    const doc = analyze(text, ctx);
    const abilityCatalog = Array.isArray(ctx.abilities) ? ctx.abilities : null;
    const futureIds = new Set();
    for (const s of doc.steps) if (s.kind === 'place' && s.args.id) futureIds.add(s.args.id);
    const placed = new Map();
    const towers = [];
    const add = (s, code, level, message) => s.issues.push({ code, level, message });
    // Towers alive at once, in step order: Place adds one, Sell frees it (see towerTally). A line the Lab does not understand and
    // the clones of an ability are not Place steps, so they are not counted.
    const limitation = hasLimitation(doc.settings.modifiers ? doc.settings.modifiers.value : '');
    const base = limitation ? TOWER_LIMITS.baseLimitation : TOWER_LIMITS.base;
    const limitOf = (name) => {
      const n = typeof ctx.placementLimitOf === 'function' ? Number(ctx.placementLimitOf(name)) : NaN;
      return Number.isInteger(n) && n > 0 ? n : null;
    };
    const tally = towerTally(limitOf);
    let peak = 0;
    let peakStep = null;
    // ActivateTimescale: the first valid step spends the ticket; Timescale= steps before it find no ticket and are skipped.
    const validActivate = (s) => s.kind === 'activatetimescale' && ACTIVATE_SPEEDS.some((t) => t === lc(s.args.value) || t.replace(/x$/, '') === lc(s.args.value));
    const firstActivate = doc.steps.filter(validActivate).reduce((least, s) => (least === 0 || s.lines[0] < least ? s.lines[0] : least), 0);
    let activated = false;
    for (const s of doc.steps) {
      if (s.kind === 'place') {
        const id = s.args.id;
        const slot = s.args.slot;
        const name = towerNameFor(doc, ctx, id, slot);
        s.towerName = name;
        const old = placed.get(id);
        if (old && !old.soldLine) add(s, 'duplicate_id', 'error', `${id} is already placed at line ${old.line}`);
        // A captured no-build zone can be cut off, so a tower inside one is something to look at, not a mistake: a warning.
        if (typeof ctx.inNoBuildZone === 'function' && ctx.inNoBuildZone(s.lines[0])) add(s, 'in_no_build_zone', 'warn', 'In a no-build zone. A captured zone can be cut off, so check this spot.');
        const rec = { id, slot, name, line: s.lines[0], soldLine: 0, level: 0 };
        placed.set(id, rec);
        towers.push(rec);
        const t = tally.add(id, name);
        if (tally.alive > peak) {
          peak = tally.alive;
          peakStep = s;
        }
        if (t && t.limit !== null && t.count > t.limit) add(s, 'over_type_limit', 'warn', `${t.name}: ${t.count} at once here (the game allows ${t.limit}).`);
        continue;
      }
      if (s.kind === 'dj') {
        const rec = placed.get('DJ');
        if (!rec) add(s, futureIds.has('DJ') ? 'not_placed_yet' : 'unknown_tower', 'error', futureIds.has('DJ') ? 'The DJ is not placed yet' : 'The macro needs a tower with the ID DJ to change tracks');
        else if (rec.soldLine) add(s, 'already_sold', 'error', `DJ was sold at line ${rec.soldLine}`);
        if (!DJ_TRACKS.some((t) => lc(t) === lc(s.args.track))) add(s, 'invalid_value', 'warn', `Unknown DJ track "${s.args.track}"`);
        continue;
      }
      if (!s._form) continue;
      const refs = s._form.fields.filter((f) => f.type === 'tower').map((f) => s.args[f.name]).filter((v) => v !== undefined && v !== null);
      let main = null;
      for (const id of refs) {
        const rec = placed.get(id);
        if (!rec) add(s, futureIds.has(id) ? 'not_placed_yet' : 'unknown_tower', 'error', futureIds.has(id) ? `${id} is used before it is placed` : `There is no SpawnTower for ${id}`);
        else if (rec.soldLine) add(s, 'already_sold', 'error', `${id} was sold at line ${rec.soldLine}`);
        if (main === null) main = rec;
      }
      if (main) s.towerName = main.name;
      if (s.kind === 'target' && !TARGETS.some((t) => lc(t) === lc(s.args.target))) add(s, 'invalid_value', 'error', `Unknown target "${s.args.target}" (one of: ${TARGETS.join(', ')})`);
      if (s.kind === 'activatetimescale') {
        const speed = lc(s.args.value);
        if (!ACTIVATE_SPEEDS.some((t) => t === speed || t.replace(/x$/, '') === speed)) add(s, 'invalid_value', 'warn', `ActivateTimescale takes 1.5x or 2x, not "${s.args.value}"`);
        else if (activated) add(s, 'second_activate_timescale', 'warn', 'This step only changes the speed, if the ticket is active by now (the first Activate x2 spent it)');
        else activated = true;
      }
      if (s.kind === 'timescale' && firstActivate > 0 && s.lines[0] < firstActivate) add(s, 'timescale_before_activate', 'warn', 'The macro skips this step: the ticket is only activated later, at ActivateTimescale');
      if (s.kind === 'timescale' && !TIMESCALES.some((t) => t === lc(s.args.value) || t.replace(/x$/, '') === lc(s.args.value))) add(s, 'invalid_value', 'warn', `Unknown speed "${s.args.value}"`);
      if (s.kind === 'upgrade') {
        const rec = main && !main.soldLine ? main : null;
        s.levelBefore = rec ? rec.level : null;
        s.levelAfter = rec ? rec.level + s.count : null;
        if (rec) {
          rec.level += s.count;
          const max = typeof ctx.maxLevelOf === 'function' ? ctx.maxLevelOf(rec.name) : null;
          if (typeof max === 'number' && max > 0) s.maxLevel = max;
          // Only a soft warning: the maximum comes from local data and the game changes, so nothing is blocked.
          if (typeof max === 'number' && rec.level > max) add(s, 'over_max_level', 'warn', `${rec.name} maxes out at level ${max}`);
        }
      }
      if (s.kind === 'sell' && main) {
        // an ID placed twice is two towers but the macro tracks one: the first Sell frees it (see towerTally)
        tally.remove(refs[0]);
        if (!main.soldLine) main.soldLine = s.lines[0];
      }
      if (s.command === 'UseAbility') {
        const entry = abilityCatalog ? findAbility(abilityCatalog, s.args.ability) : null;
        // a line the macro already ignores carries its own issue; do not say the same twice
        const said = s.issues.some((i) => i.code === 'not_understood');
        if (abilityCatalog && !entry && !said) add(s, 'invalid_value', 'warn', `Unknown ability "${s.args.ability}"`);
        if (entry) {
          s.meta = { label: entry.label || entry.id, tower: entry.tower || '' };
          const aimed = s.args.x != null;
          if (entry.aim === 'point' && !aimed && !said) add(s, 'invalid_value', 'warn', 'This ability needs a target point');
          if (entry.aim === 'none' && aimed && !said) add(s, 'invalid_value', 'warn', 'This ability takes no target point');
        }
      }
    }
    // The total: the strategy needs the Re-enforcements level that covers its peak, and more than the base plus level 10 is not possible.
    const skill = Math.max(0, peak - base);
    const overMax = peak > base + TOWER_LIMITS.skillLevels;
    const baseConfirmed = typeof ctx.towerBaseConfirmed === 'boolean' ? ctx.towerBaseConfirmed : TOWER_LIMITS.baseConfirmed;
    const unsure = baseConfirmed ? '.' : ' (the base is not confirmed in the game yet).';
    if (overMax) {
      if (baseConfirmed) add(peakStep, 'over_total_limit', 'warn', `Up to ${peak} towers at once here: more than the game allows even with Re-enforcements ${TOWER_LIMITS.skillLevels} (the limit is ${base + TOWER_LIMITS.skillLevels}).`);
      else add(peakStep, 'over_total_limit', 'info', `Up to ${peak} towers at once here: more than ${base}${limitation ? ' with Limitation' : ''} plus Re-enforcements ${TOWER_LIMITS.skillLevels}${unsure}`);
    } else if (skill) {
      const rule = limitation
        ? `the limit is ${TOWER_LIMITS.baseLimitation} with Limitation (${TOWER_LIMITS.base} without)`
        : `the limit is ${TOWER_LIMITS.base} (${TOWER_LIMITS.baseLimitation} with Limitation)`;
      add(peakStep, 'needs_reenforcements', 'info', `Needs Re-enforcements ${skill}: up to ${peak} towers at once here; ${rule} plus 1 per Re-enforcements level${unsure}`);
    }
    const towerStats = { total: tally.alive, peak, peakLine: peakStep ? peakStep.lines[0] : 0, base, limitation, skill, overMax, baseConfirmed, types: tally.types, text: '' };
    towerStats.text = towerSummary(towerStats);
    for (const t of towers) t.sold = Boolean(t.soldLine);
    const publicTowers = towers.map((t) => ({ id: t.id, slot: t.slot, name: t.name, line: t.line, sold: t.sold }));
    const publicSteps = doc.steps.map((s) => {
      const out = {
        key: s.key, lines: s.lines, kind: s.kind, command: s.command, args: s.args, text: s.text, comment: s.comment, runs: s.runs, issues: s.issues,
      };
      if (s.kind === 'upgrade') {
        out.count = s.count;
        out.amounts = s.members.map((m) => Number(m.args.amount)); // levels of each line, aligned with `lines`
        out.levelBefore = s.levelBefore === undefined ? null : s.levelBefore;
        out.levelAfter = s.levelAfter === undefined ? null : s.levelAfter;
        if (s.maxLevel) out.maxLevel = s.maxLevel;
      }
      if (s.towerName) out.towerName = s.towerName;
      if (s.meta) out.meta = s.meta;
      return out;
    });
    return { newline: doc.nl, steps: publicSteps, towers: publicTowers, settings: doc.settings, loadout: doc.loadout, towerStats };
  }

  // ---------------------------------------------------------------- describe
  const secs = (ms) => {
    const n = Number(ms) || 0;
    if (n < 1000) return `${n} ms`;
    return `${Number((n / 1000).toFixed(3))} s`;
  };
  const at = (a) => `${a.x}, ${a.y}`;

  function describe(step) {
    const a = (step && step.args) || {};
    // the macro pauses BEFORE it clones / uses the ability, so the text says it waits first
    const waitText = a.wait ? `, after waiting ${secs(a.wait)}` : '';
    switch (step && step.kind) {
      case 'place':
        return { verb: 'Place', subject: a.id || '', detail: `${step.towerName && !lc(a.id).startsWith(lc(step.towerName)) ? step.towerName + ', ' : ''}slot ${a.slot} ${String.fromCharCode(183)} ${at(a)}` };
      case 'upgrade': {
        // Short, with the final level first: the row is cut at the end when the panel is narrow.
        const path = Number(a.path) === 2 ? ' \u00b7 bottom' : '';
        // At the top level of the tower the end reads "7/7", so the user sees the tower is maxed out.
        const top = step.maxLevel && step.levelAfter === step.maxLevel ? `${step.levelAfter}/${step.maxLevel}` : step.levelAfter;
        const lv = step.levelBefore != null && step.levelAfter != null ? `lv ${step.levelBefore} \u2192 ${top}` : `${step.count} level${step.count === 1 ? '' : 's'}`;
        return { verb: 'Upgrade', subject: a.id || '', detail: lv + path };
      }
      case 'sell':
        return { verb: 'Sell', subject: a.id || '', detail: '' };
      case 'target':
        return { verb: 'Target', subject: a.id || '', detail: a.target || '' };
      case 'dj':
        return { verb: 'DJ track', subject: '', detail: a.track || '' };
      case 'autoskip':
        return { verb: 'Toggle', subject: 'Auto skip', detail: '' };
      case 'wait':
        return { verb: 'Wait', subject: '', detail: secs(a.ms) };
      case 'key':
        return { verb: 'Hold', subject: a.key || '', detail: secs(a.ms) };
      case 'click':
        return { verb: 'Click', subject: '', detail: `${at(a)}${a.button === 'Right' ? ' (right button)' : ''}` };
      case 'commander':
        return { verb: 'Enable', subject: 'Commander', detail: '' };
      case 'activatetimescale':
        return { verb: 'Activate', subject: 'Timescale', detail: a.value || '' };
      case 'timescale':
        return { verb: 'Speed', subject: '', detail: a.value || '' };
      case 'separator':
        return { verb: 'Section', subject: '', detail: String(a.text || '').replace(/^[-=\s]+|[-=\s]+$/g, '').replace(/^\(\s*|\s*\)$/g, '') };
      case 'note':
        return { verb: 'Note', subject: '', detail: a.text || '' };
      case 'spatial':
        if (step.command === 'PursuitPatrol') return { verb: 'Patrol', subject: a.id || '', detail: `to ${at(a)}` };
        if (step.command === 'EnforcerReposition') return { verb: 'Carry', subject: a.towerId || '', detail: `with ${a.id} to ${at(a)}` };
        if (step.command === 'CloneTower') return { verb: 'Clone', subject: a.id || '', detail: `at ${at(a)}${waitText}` };
        return { verb: 'Move', subject: a.id || '', detail: `to ${at(a)}` };
      case 'ability':
        if (step.command === 'ActivateEnforcerVan') return { verb: 'Use', subject: 'SWAT Van', detail: a.wait ? `after waiting ${secs(a.wait)}` : '' };
        if (step.command === 'ActivateRaiseTheDead') return { verb: 'Use', subject: 'Raise the Dead', detail: a.wait ? `after waiting ${secs(a.wait)}` : '' };
        return {
          verb: 'Use',
          subject: (step.meta && step.meta.label) || unquoteName(a.ability) || '',
          detail: [step.meta && step.meta.tower, a.x != null ? `at ${at(a)}` : '', a.wait ? `after waiting ${secs(a.wait)}` : ''].filter(Boolean).join(', '),
        };
      default:
        return { verb: 'Edit as text', subject: '', detail: (step && step.text) || '' };
    }
  }

  // ---------------------------------------------------------------- editing machinery
  const fail = (error) => ({ error });

  const sameValue = (key, a, b) => {
    if (key === 'pathLevel') return (num(a) ?? 4) === (num(b) ?? 4);
    // 0, 1 and no value all buy the top path: a line that already buys it is left byte for byte as the user wrote it
    if (key === 'path') return (num(a) === 2) === (num(b) === 2);
    if (key === 'wait') return (num(a) ?? 0) === (num(b) ?? 0);
    if (key === 'skipOpen') return Boolean(a) === Boolean(b);
    if (key === 'value') return String(a).replace(/x$/i, '').toLowerCase() === String(b).replace(/x$/i, '').toLowerCase();
    if (key === 'track' || key === 'button' || key === 'target' || key === 'ability') return String(a ?? '') === String(b ?? '') || (key !== 'target' && lc(a) === lc(b));
    if (typeof a === 'number' || typeof b === 'number') return num(a) === num(b);
    return String(a ?? '') === String(b ?? '');
  };

  const fmt = (key, value, spanText) => {
    if (key === 'skipOpen') return value ? 'true' : 'false';
    if (key === 'track') return /^"/.test(spanText || '') ? `"${value}"` : String(value);
    if (typeof value === 'number') return String(value);
    return String(value);
  };

  // Rewrites the arguments of one parsed line. Only changed arguments are touched when they exist in the text; otherwise
  // the call is rebuilt in the canonical form. Returns { line } or { error }.
  function rewriteLine(line, info, patch) {
    const fm = info._form;
    if (!fm) return fail('This line is not a step with arguments: edit it as text');
    const changed = {};
    for (const key of Object.keys(patch)) {
      const f = fieldOfKey(fm, key);
      if (!f) return fail(`${fm.label} has no field "${key}"`);
      const r = checkValue(f, key, patch[key]);
      if (r.error) return fail(r.error);
      if (key === 'id' && r.value === null) return fail('The tower ID is empty');
      if (!sameValue(key, info.args[key], r.value)) changed[key] = r.value;
    }
    const keys = Object.keys(changed);
    if (!keys.length) return { line };
    // An argument that is emptied is removed from the call, never written: that needs the canonical form (build leaves out the
    // optional ones that are empty), so the in-place rewrite is only for values that exist.
    if (info.command !== 'UseAbility' && keys.every((k) => info._spans[k] && changed[k] !== null && changed[k] !== undefined)) {
      let out = line;
      keys
        .map((k) => [k, info._spans[k]])
        .sort((p, q) => q[1][0] - p[1][0])
        .forEach(([k, [s, e]]) => {
          out = out.slice(0, s) + fmt(k, changed[k], line.slice(s, e)) + out.slice(e);
        });
      return { line: out };
    }
    const merged = Object.assign({}, info.args, changed);
    const norm = normalizeArgs(fm, merged, info.args);
    if (norm.error) return fail(norm.error);
    const rebuilt = fm.build(Object.assign({}, merged, norm.args));
    return { line: line.slice(0, info._call[0]) + rebuilt + line.slice(info._call[1]) };
  }

  // `o` is the 1-based line of the input an entry came from (0 for a line the edit creates): it is what lineMap is built from,
  // so two lines with the same text never get mixed up.
  const entriesOf = (doc) => doc.lines.map((t, i) => ({ t, e: doc.parts.endings[i], o: i + 1 }));
  const identityMap = (n) => Array.from({ length: n + 1 }, (_, i) => i);
  const mapOf = (list, n) => {
    const map = new Array(n + 1).fill(0);
    list.forEach((x, i) => {
      if (x.o) map[x.o] = i + 1;
    });
    return map;
  };
  // lineMap[n] = where input line n (1-based, counted like splitLines) is in the output, 0 when it is gone; index 0 is unused.
  const composeMaps = (first, second) => first.map((to) => (to ? second[to] || 0 : 0));
  const lastTail = (list) => list[list.length - 1];

  // The last entry of a document has no line ending. When an edit moves it, the ending it gives up goes to the entry that
  // takes its place, so the text keeps ending without a line break and the inverse edit restores the exact bytes.
  function emit(list, tail) {
    if (!list.length) return '';
    const t = lastTail(list);
    if (t !== tail) {
      if (list.includes(tail)) {
        tail.e = t.e;
        t.e = '';
      } else t.e = '';
    }
    let out = '';
    for (const x of list) out += x.t + x.e;
    return out;
  }

  const ok = (text, focusLine, original, lineMap) => ({
    text,
    focusLine,
    changed: text !== original,
    error: null,
    lineMap: lineMap || identityMap(splitLines(original).lines.length),
  });

  function stepLineIndex(doc, n) {
    const i = Number(n) - 1;
    if (!Number.isInteger(i) || i < 0 || i >= doc.n) return { error: `Line ${n} does not exist` };
    if (doc.kind[i] !== 'step') return { error: `Line ${n} is not a step` };
    return { i };
  }

  const groupOf = (doc, lineNo) => doc.steps.find((s) => s.lines.includes(Number(lineNo))) || null;

  // One life of a tower: the placement at `line` and everything up to right before the next placement of the same ID.
  // earlier: for the first placement of that ID the life starts at the top, so it takes the steps that used the ID before it too.
  function lifeOf(doc, id, line, earlier) {
    const n = Number(line);
    const info = Number.isInteger(n) ? doc.infos.get(n - 1) : null;
    if (!info || info.kind !== 'place' || info.args.id !== id) return { error: `Line ${line} is not where ${id} is placed` };
    let end = doc.n;
    let first = true;
    for (const [j, other] of doc.infos) {
      if (other.kind !== 'place' || other.args.id !== id) continue;
      if (j < n - 1) first = false;
      else if (j > n - 1) {
        end = j;
        break;
      }
    }
    return { start: earlier && first ? 0 : n - 1, end };
  }

  // The steps of a tower: its placements and every step that names it, inside `life` (everything when it is null), as line
  // indexes; `raw` is the first line inside it that names the ID but is not understood (-1 when there is none).
  function towerMembers(doc, id, life) {
    const idx = [];
    let raw = -1;
    for (const [i, info] of doc.infos) {
      if (life && (i < life.start || i >= life.end)) continue;
      if ((info.kind === 'place' && info.args.id === id) || usesId(info, id)) idx.push(i);
      else if (raw < 0 && info.kind === 'raw' && wordRe(id).test(doc.lines[i])) raw = i;
    }
    return { idx, raw };
  }

  const wordRe = (id) => new RegExp(`(^|[^A-Za-z0-9_])${String(id).replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}($|[^A-Za-z0-9_])`);

  function refsOf(info) {
    if (!info._form) return [];
    const ids = info._form.fields.filter((f) => f.type === 'tower').map((f) => info.args[f.name]).filter((v) => v !== undefined && v !== null);
    return ids;
  }
  const usesId = (info, id) => refsOf(info).includes(id) || (info.kind === 'dj' && id === 'DJ');

  function allIds(doc) {
    const ids = new Set();
    for (const info of doc.infos.values()) {
      if (info.kind === 'place' && info.args.id) ids.add(info.args.id);
      refsOf(info).forEach((v) => ids.add(v));
    }
    return ids;
  }

  // The text an automatic ID starts with: the tower name without the golden mark and without spaces.
  function idBase(towerName) {
    const base = String(towerName || 'Tower').replace(/^G\s+(?=\S)/i, '').replace(/\s+/g, '');
    return base === '' ? 'Tower' : base;
  }

  // `omit`: an ID that does not count, such as the one of the placement whose ID is being replaced.
  function nextId(doc, towerName, extra, omit) {
    let base = idBase(towerName);
    const ids = allIds(doc);
    (extra || []).forEach((x) => ids.add(x));
    if (omit !== undefined && omit !== null) ids.delete(omit);
    let max = 0;
    if (/DJ/i.test(base)) {
      if (!ids.has('DJ')) return 'DJ';
      base = 'DJ';
      max = 1;
    }
    const re = new RegExp(`^${base.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(\\d+)$`, 'i');
    for (const id of ids) {
      const m = re.exec(id);
      if (m) max = Math.max(max, Number(m[1]));
    }
    return `${base}${max + 1}`;
  }

  // Where a new line goes: index (in the line array) to insert at.
  function insertionIndex(doc, after) {
    if (doc.head < 0) return { error: 'This file has no [Steps] section' };
    if (after === undefined || after === null) return { at: doc.lastNonBlank + 1 };
    const n = Number(after);
    if (!Number.isInteger(n) || n < 0) return { error: 'Invalid position' };
    if (n === 0 || n === doc.head + 1) return { at: doc.head + 1 };
    const i = n - 1;
    if (i >= doc.n || !doc.region[i]) return { error: `Line ${n} is outside the steps` };
    return { at: i + 1 };
  }

  const splitText = (s) => String(s).split(/\r?\n/);

  function doInsert(doc, text, at, newLines, focusOffset = 0) {
    const list = entriesOf(doc);
    const tail = lastTail(list);
    const fresh = newLines.map((t) => ({ t, e: doc.nl }));
    list.splice(at, 0, ...fresh);
    return ok(emit(list, tail), at + 1 + focusOffset, text, mapOf(list, doc.n));
  }

  function removeIndexes(doc, text, indexes) {
    const set = new Set(indexes);
    const list = entriesOf(doc);
    const tail = lastTail(list);
    const kept = list.filter((_, i) => !set.has(i));
    const focus = Math.min(Math.min(...indexes) + 1, Math.max(kept.length, 1));
    return ok(emit(kept, tail), focus, text, mapOf(kept, doc.n));
  }

  const MAX_AMOUNT = 99; // the "Levels" field of one UpgradeTower line

  // `only`: the lines of a group that was edited a moment ago. After the edit its lines may look like the neighbors' (same ID now),
  // and a fresh analysis would put them all in one group; the count change belongs to the lines that were edited.
  function setUpgradeCount(doc, text, lineNos, count, only) {
    const first = Array.isArray(lineNos) ? lineNos[0] : lineNos;
    let g;
    if (Array.isArray(only) && only.length) {
      const members = only.map((n) => doc.infos.get(Number(n) - 1));
      if (members.some((m) => !m || m.kind !== 'upgrade')) return fail(`Line ${first} is not an upgrade`);
      g = { kind: 'upgrade', lines: only.slice(), members, count: members.reduce((a, m) => a + Number(m.args.amount), 0) };
    } else {
      g = groupOf(doc, first);
    }
    if (!g || g.kind !== 'upgrade') return fail(`Line ${first} is not an upgrade`);
    const c = count === null || count === '' || typeof count === 'object' ? NaN : Number(count);
    if (!Number.isInteger(c) || c < 0) return fail('The count must be a whole number, 0 or more');
    if (c > 999) return fail('The count is too large');
    const cur = g.count;
    if (c === cur) return ok(text, g.lines[0], text);
    if (c === 0) return removeIndexes(doc, text, g.members.map((m) => m.index));
    const list = entriesOf(doc);
    const tail = lastTail(list);
    const members = g.members;
    const last = members[members.length - 1];
    const loose = members.every((m) => !m.explicitAmount);
    let problem = '';
    // Copies of the last line that together buy `total` levels (one line holds at most MAX_AMOUNT); null = one line of one level.
    const copiesOf = (info, total) => {
      const base = doc.lines[info.index].slice(0, info._call[1]);
      if (total === null) return [base];
      const lines = [];
      for (let left = total; left > 0; left -= MAX_AMOUNT) {
        const r = rewriteLine(base, Object.assign({}, info, { _call: [info._call[0], info._call[1]] }), { amount: Math.min(left, MAX_AMOUNT) });
        if (r.error || typeof r.line !== 'string') {
          problem = (r && r.error) || 'The upgrade line could not be built';
          return [];
        }
        lines.push(r.line);
      }
      return lines;
    };
    const drop = new Set();
    const insertAfter = [];
    if (loose) {
      if (c > cur) for (let k = 0; k < c - cur; k += 1) insertAfter.push(...copiesOf(last, null));
      else members.slice(members.length - (cur - c)).forEach((m) => drop.add(m.index));
    } else if (members.length === 1) {
      const r = rewriteLine(doc.lines[last.index], last, { amount: Math.min(c, MAX_AMOUNT) });
      if (r.error) return fail(r.error);
      list[last.index].t = r.line;
      if (c > MAX_AMOUNT) insertAfter.push(...copiesOf(last, c - MAX_AMOUNT));
    } else if (c > cur) {
      insertAfter.push(...copiesOf(last, c - cur));
    } else {
      let remaining = cur - c;
      for (let k = members.length - 1; k >= 0 && remaining > 0; k -= 1) {
        const m = members[k];
        const a = Number(m.args.amount);
        if (a <= remaining) {
          drop.add(m.index);
          remaining -= a;
        } else {
          const r = rewriteLine(doc.lines[m.index], m, { amount: a - remaining });
          if (r.error) return fail(r.error);
          list[m.index].t = r.line;
          remaining = 0;
        }
      }
    }
    if (problem) return fail(problem);
    const lastIndex = last.index;
    const out = [];
    list.forEach((entry, i) => {
      if (!drop.has(i)) out.push(entry);
      if (i === lastIndex) insertAfter.forEach((t) => out.push({ t, e: doc.nl, o: 0 }));
    });
    return ok(emit(out, tail), g.lines[0], text, mapOf(out, doc.n));
  }

  function applyUnsafe(text, op, ctx) {
    text = String(text ?? '');
    if (!op || typeof op !== 'object') return fail('Unknown edit');
    const doc = analyze(text, ctx);
    switch (op.type) {
      case 'insert': {
        const fm = formOf(op.command);
        if (!fm) return fail(`Unknown command "${op.command}"`);
        const args = Object.assign({}, op.args || {});
        if (fm.command === 'SpawnTower') {
          const slot = num(args.slot ?? fm.defaults.slot);
          if (args.id === undefined || args.id === null || args.id === '') {
            if (!Number.isInteger(slot)) return fail('Slot must be a whole number');
            args.id = nextId(doc, towerNameFor(doc, doc.ctx, '', slot) || 'Tower');
          }
        }
        const norm = normalizeArgs(fm, args);
        if (norm.error) return fail(norm.error);
        const line = fm.build(Object.assign({}, args, norm.args));
        if (/[\r\n]/.test(line)) return fail('The step cannot contain line breaks');
        const pos = insertionIndex(doc, op.after);
        if (pos.error) return fail(pos.error);
        return doInsert(doc, text, pos.at, [line]);
      }
      case 'insertText': {
        if (typeof op.text !== 'string') return fail('There is no text to insert');
        const pos = insertionIndex(doc, op.after);
        if (pos.error) return fail(pos.error);
        const pasted = splitText(op.text);
        for (const line of pasted) {
          const why = commentRunsError(line);
          if (why) return fail(why);
        }
        return doInsert(doc, text, pos.at, pasted);
      }
      case 'remove': {
        const nums = Array.isArray(op.lines) ? op.lines : [];
        if (!nums.length) return fail('Nothing to remove');
        const idx = [];
        for (const n of nums) {
          const r = stepLineIndex(doc, n);
          if (r.error) return fail(r.error);
          idx.push(r.i);
        }
        return removeIndexes(doc, text, idx);
      }
      case 'removeTower': {
        const id = String(op.id ?? '');
        // With a line (the SpawnTower that was chosen) only that life of the tower goes: from there to right before the next
        // placement of the same ID. Without it, every placement and every use, as always.
        const life = op.line === undefined || op.line === null ? null : lifeOf(doc, id, op.line, op.earlier === true);
        if (life && life.error) return fail(life.error);
        const { idx, raw } = towerMembers(doc, id, life);
        if (raw >= 0) return fail(`Line ${raw + 1} mentions ${id} but is not understood: fix it by hand first`);
        if (!idx.length) return fail(`There is no tower ${id}`);
        return removeIndexes(doc, text, idx);
      }
      case 'duplicate': {
        const idx = [];
        for (const n of op.lines || []) {
          const r = stepLineIndex(doc, n);
          if (r.error) return fail(r.error);
          idx.push(r.i);
        }
        if (!idx.length) return fail('Nothing to duplicate');
        idx.sort((p, q) => p - q);
        idx.splice(0, idx.length, ...new Set(idx));
        const taken = allIds(doc);
        const remap = new Map();
        const copies = [];
        for (const i of idx) {
          const info = doc.infos.get(i);
          let line = doc.lines[i];
          if (info && info.kind === 'place') {
            const slot = info.args.slot;
            const id = nextId(doc, towerNameFor(doc, doc.ctx, info.args.id, slot), [...taken]);
            taken.add(id);
            remap.set(info.args.id, id);
            const r = rewriteLine(line, info, { id });
            if (r.error) return fail(r.error);
            line = r.line;
          } else if (info && info._form) {
            const patch = {};
            for (const f of info._form.fields) if (f.type === 'tower' && remap.has(info.args[f.name])) patch[f.name] = remap.get(info.args[f.name]);
            if (Object.keys(patch).length) {
              const r = rewriteLine(line, info, patch);
              if (r.error) return fail(r.error);
              line = r.line;
            }
          }
          copies.push(line);
        }
        return doInsert(doc, text, idx[idx.length - 1] + 1, copies);
      }
      case 'pasteTower': {
        // A build taken by towerBuild, put down as a new tower at the end of the steps: one insertion, so one undo step.
        const build = op.build;
        if (!build || typeof build.place !== 'string' || !Array.isArray(build.upgrades) || build.upgrades.some((t) => typeof t !== 'string')) return fail('There is no copied tower to paste');
        const pos = insertionIndex(doc, undefined);
        if (pos.error) return fail(pos.error);
        const placeInfo = readLine(build.place, null);
        if (!placeInfo || placeInfo.kind !== 'place' || !placeInfo._form) return fail('The copied tower has no Place step');
        const slot = op.slot === undefined || op.slot === null ? placeInfo.args.slot : op.slot;
        const id = nextId(doc, towerNameFor(doc, doc.ctx, build.id, Number(slot)));
        const placed = rewriteLine(build.place, placeInfo, { id, x: op.x, y: op.y, slot });
        if (placed.error) return fail(placed.error);
        const lines = [placed.line];
        for (const t of build.upgrades) {
          const info = readLine(t, null);
          if (!info || info.kind !== 'upgrade' || !info._form || info.args.id !== build.id) return fail('The copied tower has a step that is not an upgrade of it');
          const r = rewriteLine(t, info, { id });
          if (r.error) return fail(r.error);
          lines.push(r.line);
        }
        return doInsert(doc, text, pos.at, lines);
      }
      case 'move': {
        const idx = [];
        for (const n of op.lines || []) {
          const r = stepLineIndex(doc, n);
          if (r.error) return fail(r.error);
          idx.push(r.i);
        }
        if (!idx.length) return fail('Nothing to move');
        // a line listed twice is moved once (it used to come out twice)
        idx.sort((p, q) => p - q);
        idx.splice(0, idx.length, ...new Set(idx));
        let target;
        if (op.before === null || op.before === undefined) target = doc.lastNonBlank + 1;
        else {
          const b = Number(op.before);
          if (!Number.isInteger(b) || b < 1 || b > doc.n + 1) return fail('Invalid position');
          target = b - 1;
          // the end of the file means "at the end"; the line right after a block of steps ([Settings] or another heading) means
          // the end of that block
          if (target === doc.n) target = doc.lastNonBlank + 1;
          else if (doc.kind[target] === 'headingSteps') return fail(`Line ${b} is outside the steps`);
          else if (!doc.region[target]) {
            if (!(target > 0 && doc.region[target - 1])) return fail(`Line ${b} is outside the steps`);
            while (target > 0 && doc.kind[target - 1] === 'blank') target -= 1;
          }
        }
        const moving = new Set(idx);
        const list = entriesOf(doc);
        const tail = lastTail(list);
        const block = idx.map((i) => list[i]);
        const anchor = target < list.length && !moving.has(target) ? list[target] : null;
        const rest = list.filter((_, i) => !moving.has(i));
        let at2;
        if (moving.has(target)) {
          // "before" one of the moved lines: put the block before the first line that stays after it
          let t = target;
          while (t < list.length && moving.has(t)) t += 1;
          at2 = t < list.length ? rest.indexOf(list[t]) : rest.length;
        } else at2 = anchor ? rest.indexOf(anchor) : rest.length;
        rest.splice(at2, 0, ...block);
        return ok(emit(rest, tail), at2 + 1, text, mapOf(rest, doc.n));
      }
      case 'update': {
        const r = stepLineIndex(doc, op.line);
        if (r.error) return fail(r.error);
        const g = groupOf(doc, op.line);
        const patch = Object.assign({}, op.args || {});
        const wantCount = hasOwn(patch, 'count') ? patch.count : hasOwn(patch, 'amount') && g && g.members.length > 1 ? patch.amount : undefined;
        delete patch.count;
        if (g && g.members.length > 1) delete patch.amount;
        const members = g ? g.members : [doc.infos.get(r.i)];
        const list = entriesOf(doc);
        const tail = lastTail(list);
        for (const m of members) {
          if (!m._form) return fail('This line is not a step with arguments: edit it as text');
          const w = rewriteLine(doc.lines[m.index], m, patch);
          if (w.error) return fail(w.error);
          list[m.index].t = w.line;
        }
        let out = emit(list, tail);
        let lineMap = mapOf(list, doc.n);
        if (wantCount !== undefined && g && g.kind === 'upgrade') {
          const doc2 = analyze(out, ctx);
          const r2 = setUpgradeCount(doc2, out, [g.lines[0]], wantCount, g.lines);
          if (r2.error) return r2;
          out = r2.text;
          lineMap = composeMaps(lineMap, r2.lineMap);
        }
        return ok(out, members[0].index + 1, text, lineMap);
      }
      case 'setSlot': {
        // The slot of a placement, and its ID with it when the ID is the one an insert would have given: <tower name><number>.
        // One edit, so one undo brings both back. An ID written by hand is never touched.
        const r = stepLineIndex(doc, op.line);
        if (r.error) return fail(r.error);
        const info = doc.infos.get(r.i);
        if (!info || info.kind !== 'place' || !info._form) return fail(`Line ${op.line} is not a tower placement`);
        const w = rewriteLine(doc.lines[r.i], info, { slot: op.slot });
        if (w.error) return fail(w.error);
        const list = entriesOf(doc);
        list[r.i].t = w.line;
        const slotText = joinList(list);
        const slot = num(op.slot);
        const id = info.args.id;
        const fromEntry = doc.loadout[Number(info.args.slot) - 1];
        const toEntry = doc.loadout[slot - 1];
        // Without the name of the tower in both slots there is nothing to compare or to name it by.
        if (!id || slot === Number(info.args.slot) || !fromEntry || !toEntry) return ok(slotText, r.i + 1, text);
        const fromBase = idBase(towerNameFor(doc, doc.ctx, id, Number(info.args.slot)));
        const toBase = idBase(towerNameFor(doc, doc.ctx, '', slot));
        const own = new RegExp(`^${fromBase.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\d+$`, 'i');
        const generated = own.test(id) || (/DJ/i.test(fromBase) && /^DJ(\d+)?$/i.test(id));
        if (!generated || fromBase.toLowerCase() === toBase.toLowerCase()) return ok(slotText, r.i + 1, text);
        // The placement itself does not count when numbering the new name.
        const to = nextId(doc, toBase, [], id);
        const renamed = applyUnsafe(slotText, { type: 'renameTower', from: id, to, line: r.i + 1 }, ctx);
        // A rename that cannot be done (a SetDJTrack needs the ID, a line that is not understood names it) keeps the old ID.
        return renamed.error ? ok(slotText, r.i + 1, text) : ok(renamed.text, r.i + 1, text);
      }
      case 'setText': {
        const i = Number(op.line) - 1;
        if (!Number.isInteger(i) || i < 0 || i >= doc.n) return fail(`Line ${op.line} does not exist`);
        if (!['step', 'blank'].includes(doc.kind[i]) && doc.kind[i] !== 'other') return fail(`Line ${op.line} is a section heading`);
        if (typeof op.text !== 'string') return fail('There is no text for the line');
        let s = op.text;
        if (/[\r\n]/.test(s)) return fail('A line cannot contain line breaks');
        // the byte order mark belongs to the file, not to the text of its first line
        if (i === 0 && doc.lines[0].startsWith('﻿')) s = '﻿' + s.replace(/^﻿/, '');
        if (s !== doc.lines[i]) {
          const why = commentRunsError(s);
          if (why) return fail(why);
        }
        const list = entriesOf(doc);
        list[i].t = s;
        return ok(joinList(list), i + 1, text);
      }
      case 'setUpgradeCount':
        return setUpgradeCount(doc, text, op.lines, op.count, op.only);
      case 'renameTower': {
        const from = String(op.from ?? '');
        const to = String(op.to ?? '');
        const e = idError(to);
        if (e) return fail(e);
        if (from === to) return ok(text, 0, text);
        const ids = allIds(doc);
        if (!ids.has(from)) return fail(`There is no tower ${from}`);
        if (ids.has(to)) return fail(`${to} is already used by another tower`);
        // With a line (the SpawnTower that was chosen) only that life of the tower is renamed (see removeTower).
        const life = op.line === undefined || op.line === null ? null : lifeOf(doc, from, op.line);
        if (life && life.error) return fail(life.error);
        // A SetDJTrack of that life (or anywhere, without a line) is what looks for the ID DJ.
        if (from === 'DJ' && [...doc.infos].some(([i, x]) => x.kind === 'dj' && (!life || (i >= life.start && i < life.end)))) return fail('The macro looks for the ID DJ when it changes tracks: keep that ID');
        const list = entriesOf(doc);
        let firstLine = 0;
        for (const [i, info] of doc.infos) {
          if (life && (i < life.start || i >= life.end)) continue;
          if (info.kind === 'raw' && wordRe(from).test(doc.lines[i])) return fail(`Line ${i + 1} mentions ${from} but is not understood: fix it by hand first`);
          if (!info._form) continue;
          const patch = {};
          for (const f of info._form.fields) if ((f.type === 'tower' || (info.kind === 'place' && f.name === 'id')) && info.args[f.name] === from) patch[f.name] = to;
          if (!Object.keys(patch).length) continue;
          const w = rewriteLine(doc.lines[i], info, patch);
          if (w.error) return fail(w.error);
          list[i].t = w.line;
          if (!firstLine) firstLine = i + 1;
        }
        return ok(joinList(list), firstLine, text);
      }
      case 'setting':
        return applySetting(doc, text, op);
      default:
        return fail(`Unknown edit "${op.type}"`);
    }
  }

  const joinList = (list) => list.reduce((a, x) => a + x.t + x.e, '');

  function applySetting(doc, text, op) {
    const def = SETTINGS.find((s) => s.key === op.key);
    if (!def) return fail(`Unknown setting "${op.key}"`);
    if (doc.settingsHead < 0) return fail('This file has no [Settings] section');
    const existing = doc.settings[def.key];
    const style = existing ? existing.value : '';
    let value;
    const v = op.value;
    switch (def.type) {
      case 'toggle': {
        const on = v === true || [lc(def.on), 'true', '1', 'on', 'yes'].includes(lc(v));
        const off = v === false || [lc(def.off), 'false', '0', 'off', 'no'].includes(lc(v));
        if (!on && !off) return fail(`${def.label} must be on or off`);
        value = on ? def.on : def.off;
        if (def.key === 'moveEnabled' && /^(true|false)$/i.test(style)) value = on ? 'true' : 'false';
        break;
      }
      case 'choice': {
        const s = trim(v);
        if (s === '' && ['moveDirection'].includes(def.key)) value = '';
        else {
          const hit = def.choices.find((c) => lc(c) === lc(s));
          if (!hit) return fail(`${def.label}: "${s}" is not one of ${def.choices.join(', ')}`);
          value = hit;
        }
        break;
      }
      case 'multi':
        // one setting is one line: a line break would start new lines in the file
        if (/[\r\n]/.test(Array.isArray(v) ? v.join(',') : String(v ?? ''))) return fail('Modifiers cannot contain line breaks');
        value = joinModifiers(splitModifiers(v), style);
        break;
      case 'towers': {
        const list = (Array.isArray(v) ? v : String(v ?? '').split(',')).map(trim);
        while (list.length && list[list.length - 1] === '') list.pop();
        if (list.length > 5) return fail('A loadout holds at most 5 towers');
        if (list.some((x) => x === '' || /[;\r\n]/.test(x))) return fail('Tower names cannot be empty or contain ; or line breaks');
        value = list.join(/,\S/.test(style) && !/, /.test(style) ? ',' : ', ');
        break;
      }
      case 'int': {
        const s = trim(v);
        if (s !== '' && !/^\d+$/.test(s)) return fail(`${def.label} must be a whole number`);
        value = s;
        break;
      }
      default: {
        const s = trim(v);
        if (/[\r\n]/.test(s)) return fail('A setting cannot contain line breaks');
        if (s === '') return fail(`${def.label} cannot be empty`);
        value = s;
      }
    }
    const list = entriesOf(doc);
    const tail = lastTail(list);
    if (existing) {
      if (existing.value === value) return ok(text, existing.line, text);
      const i = existing.line - 1;
      const m = /^(\s*[^=]*=\s*)(.*?)(\s*)$/.exec(doc.lines[i]);
      list[i].t = m[1] + value + m[3];
      return ok(emit(list, tail), existing.line, text);
    }
    let lastContent = doc.settingsHead;
    for (let i = doc.settingsHead + 1; i < doc.settingsEnd; i += 1) if (trim(doc.lines[i]) !== '') lastContent = i;
    list.splice(lastContent + 1, 0, { t: `${def.key}=${value}`, e: doc.nl, o: 0 });
    return ok(emit(list, tail), lastContent + 2, text, mapOf(list, doc.n));
  }

  const LEFTOVER = /(?:^|[(,=]\s*)(?:undefined|null|NaN|\[object Object\])\s*(?:[,)]|$)/;

  function apply(text, op, ctx) {
    const original = String(text ?? '');
    try {
      const r = applyUnsafe(original, op, ctx);
      if (r.error) return { text: original, focusLine: null, changed: false, error: r.error };
      // Last net: no edit writes a line whose argument is a JavaScript leftover (undefined, null, NaN). Every line it adds or
      // rewrites must come out of a valid constructor; if one does not, nothing is applied.
      if (r.changed) {
        const had = new Set(splitLines(original).lines);
        // Only the command counts: a comment, a note, a separator or free text is what the user wrote and may say null.
        // Lines outside [Steps] (settings) are written by the model itself and are checked whole.
        const doc = analyze(r.text, ctx);
        const bad = splitLines(r.text).lines.find((l, i) => {
          if (had.has(l)) return false;
          if (doc.kind[i] !== 'step') return LEFTOVER.test(l);
          const info = doc.infos.get(i);
          return !!(info && info.command && info.kind !== 'note' && info.kind !== 'separator' && LEFTOVER.test(stripComment(l)));
        });
        if (bad !== undefined) return { text: original, focusLine: null, changed: false, error: `The edit would write an invalid line (${trim(bad)}): nothing was changed` };
      }
      return r;
    } catch (err) {
      return { text: original, focusLine: null, changed: false, error: `Could not apply the edit: ${err && err.message ? err.message : err}` };
    }
  }

  // The lines that use the tower (not its placements). With { line } (a SpawnTower of that ID) only those of that life: up to right
  // before the next placement of the same ID, the same rule removeTower and renameTower follow.
  function referencesTo(text, id, options) {
    const doc = analyze(text, null);
    const out = [];
    const wanted = options && options.line !== undefined && options.line !== null ? lifeOf(doc, String(id), options.line) : null;
    if (wanted && wanted.error) return out;
    for (const [i, info] of doc.infos) {
      if (wanted && (i < wanted.start || i >= wanted.end)) continue;
      if (usesId(info, String(id))) out.push(i + 1);
    }
    return out;
  }

  // The lines that go with the tower placed at `line`: that placement and every step that names its ID, from there up to right
  // before the next placement of the same ID; for the first placement of the ID also the steps written before it. Steps that
  // carry no ID (UseAbility, a click) are not the tower's. [] when `line` is not a placement of `id`. This is what removeTower
  // with `earlier` removes: both read the same towerMembers.
  function towerLines(text, id, line) {
    const doc = analyze(text, null);
    const life = lifeOf(doc, String(id), line, true);
    if (life.error) return [];
    return towerMembers(doc, String(id), life).idx.map((i) => i + 1);
  }

  // The build of a tower, to copy it: the text of its placement and of every upgrade of that life, in their order, wherever
  // they are among the steps of other towers. Targets, abilities, clones and sells are not part of it, and neither is an
  // upgrade written after the tower's sell. sel.line is the selected step: a placement, or any step that names a tower (the
  // placement it belongs to); without it, or for a step that names none, the last placement. { build } or { error }.
  function towerBuild(text, sel, ctx) {
    const doc = analyze(text, ctx || null);
    const places = [];
    for (const [i, info] of doc.infos) if (info.kind === 'place') places.push(i);
    if (!places.length) return fail('No tower to copy.');
    const n = sel && Number.isInteger(Number(sel.line)) ? Number(sel.line) : 0;
    const chosen = n > 0 ? doc.infos.get(n - 1) : null;
    let at = places[places.length - 1];
    if (chosen && chosen.kind === 'place') at = n - 1;
    else if (chosen) {
      const named = refsOf(chosen)[0] ?? (chosen.kind === 'dj' ? 'DJ' : undefined);
      if (named !== undefined) {
        const mine = places.filter((i) => doc.infos.get(i).args.id === named);
        if (!mine.length) return fail(`There is no Place step for ${named} to copy.`);
        const before = mine.filter((i) => i < n - 1);
        at = before.length ? before[before.length - 1] : mine[0];
      }
    }
    const placeInfo = doc.infos.get(at);
    const id = placeInfo.args.id;
    const life = lifeOf(doc, id, at + 1, false);
    if (life.error) return fail(life.error);
    const { idx, raw } = towerMembers(doc, id, life);
    if (raw >= 0) return fail(`Line ${raw + 1} mentions ${id} but is not understood: fix it by hand first`);
    const sold = idx.find((i) => doc.infos.get(i).kind === 'sell');
    const upgrades = idx.filter((i) => doc.infos.get(i).kind === 'upgrade' && (sold === undefined || i < sold));
    const amountOf = (i) => {
      const a = Number(doc.infos.get(i).args.amount);
      return Number.isFinite(a) && a > 0 ? a : 1;
    };
    return {
      build: {
        id,
        slot: Number(placeInfo.args.slot),
        // The type of the tower, from the loadout of the strategy it was copied from: the slot number means nothing in another one.
        name: towerNameFor(doc, doc.ctx || {}, id, Number(placeInfo.args.slot)),
        // The loadout entry as written (golden mark included): a paste prefers the slot that says exactly this.
        entry: String(doc.loadout[Number(placeInfo.args.slot) - 1] ?? '').trim(),
        place: doc.lines[at],
        upgrades: upgrades.map((i) => doc.lines[i]),
        levels: upgrades.reduce((sum, i) => sum + amountOf(i), 0),
      },
    };
  }

  // The line after which a step for the tower placed at `line` goes: the last step of that life that names it before its sell,
  // or the placement. Whatever is written after the sell is about a tower that is gone, so a new step goes before it.
  // 0 when `line` is not a placement of `id`.
  function towerTail(text, id, line) {
    const doc = analyze(text, null);
    const life = lifeOf(doc, String(id), line, false);
    if (life.error) return 0;
    let last = Number(line);
    for (const [i, info] of doc.infos) {
      if (i <= life.start || i >= life.end || !usesId(info, String(id))) continue;
      if (info.kind === 'sell') break;
      last = Math.max(last, i + 1);
    }
    return last;
  }

  // The abilities of the catalog that belong to a tower type ("G Minigunner" is the golden Minigunner;
  // towerAliases are the other names the macro gives the same tower, e.g. "DJ" for "DJ Booth").
  function abilitiesOfTower(catalog, towerName) {
    const plain = (name) => String(name ?? '').trim().replace(/^G\s+(?=\S)/i, '').toLowerCase();
    const want = plain(towerName);
    if (!want || !Array.isArray(catalog)) return [];
    return catalog.filter((a) => plain(a.tower) === want || (Array.isArray(a.towerAliases) && a.towerAliases.some((n) => plain(n) === want)));
  }

  function nextTowerId(text, towerName) {
    return nextId(analyze(text, null), towerName);
  }

  return Object.freeze({
    FORMS,
    SETTINGS,
    TARGETS,
    DJ_TRACKS,
    MODIFIERS,
    TOWER_LIMITS,
    DIFFICULTIES,
    parse,
    towerTypeKey,
    towerCountsAt,
    towerSummary,
    describe,
    apply,
    registerForm,
    referencesTo,
    towerLines,
    towerTail,
    towerBuild,
    abilitiesOfTower,
    nextTowerId,
    splitModifiers,
    joinModifiers,
    _rules: RULES,
  });
});
