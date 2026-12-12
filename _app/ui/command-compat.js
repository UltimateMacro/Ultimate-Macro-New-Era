(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.CommandCompat = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // Classifies the lines of [Steps] with the same table the Sandbox runner uses (lib\CommandCompat.ahk). The host sends
  // that table inside the strategy metadata (`commandCompat`); nothing here lists a command by itself. Pure functions:
  // no DOM, no host calls, and no way to change the text: a line is only ever described, never rewritten or removed.

  const CLASSES = Object.freeze(['blank', 'comment', 'decoration', 'supported', 'macro_only', 'ignored_by_macro']);
  const MESSAGES = Object.freeze({
    ignored_by_macro: 'The macro will ignore this line',
    macro_only: 'Not replayed in Sandbox',
  });
  const DEFAULT_PATH_LEVEL = 4;

  let rows = [];
  let decoration = [];
  let sectionDecoration = [];
  let warnings = {};
  let abilities = null; // null while the table carries no catalog: a UseAbility name is then not judged

  // AutoHotkey's Trim only removes spaces and tabs.
  const trim = (text) => String(text ?? '').replace(/^[ \t]+|[ \t]+$/g, '');
  // PCRE's \s (the macro's regular expressions) is ASCII white space only; JavaScript's also takes U+00A0, U+FEFF and the
  // Unicode spaces. Every expression that comes from the table is rewritten with the PCRE class, so both read a line alike.
  const ASCII_WS = ' \\t\\n\\x0B\\f\\r';
  const WS = `[${ASCII_WS}]`;
  function pcreSource(source) {
    let out = '';
    let inClass = false;
    for (let i = 0; i < source.length; i += 1) {
      const c = source[i];
      if (c === '\\') {
        const next = source[i + 1] ?? '';
        i += 1;
        if (next === 's') out += inClass ? ASCII_WS : WS;
        else if (next === 'S' && !inClass) out += `[^${ASCII_WS}]`;
        else out += c + next;
        continue;
      }
      if (c === '[' && !inClass) inClass = true;
      else if (c === ']' && inClass) inClass = false;
      out += c;
    }
    return out;
  }
  const pcre = (source) => new RegExp(pcreSource(String(source)), 'i');
  const COMMENT = new RegExp(`${WS}*;.*$`);
  const stripComment = (line) => trim(String(line ?? '').replace(COMMENT, ''));
  const CALL_NAME = new RegExp(`([A-Za-z_][A-Za-z0-9_]*)${WS}*\\(`, 'g');

  function configure(compat) {
    const source = compat && Array.isArray(compat.rows) ? compat : { rows: [], decoration: [] };
    rows = source.rows.map((row) =>
      Object.freeze({
        command: String(row.command || ''),
        kind: String(row.kind || 'step'),
        regex: row.regex ? pcre(row.regex) : null,
        rawRegex: row.rawRegex ? pcre(row.rawRegex) : null,
        macro: Boolean(row.macro),
        replay: Boolean(row.replay),
        replayKind: String(row.replayKind || ''),
        handler: String(row.handler || ''),
        syntax: String(row.syntax || ''),
        note: String(row.note || ''),
        reason: String(row.reason || ''),
        aliases: Array.isArray(row.aliases) ? row.aliases.map(String) : [],
      }),
    );
    decoration = (Array.isArray(source.decoration) ? source.decoration : []).map(pcre);
    sectionDecoration = (Array.isArray(source.sectionDecoration) ? source.sectionDecoration : []).map(pcre);
    warnings = source.warnings && typeof source.warnings === 'object' ? source.warnings : {};
    abilities = Array.isArray(source.abilities) ? readAbilities(source.abilities) : null;
    return rows.length;
  }

  // AbilityNormalize / AbilityUnquote / AbilityFind of lib\AbilityCatalog.ahk: letters and digits only, lowercase; one pair of
  // matching quotes may surround the name; an unbalanced quote is a typo, not a name.
  const abilityKey = (text) => String(text ?? '').replace(/[^A-Za-z0-9]/g, '').toLowerCase();
  function readAbilities(list) {
    const byName = new Map();
    for (const entry of list) {
      for (const name of [entry && entry.id, ...(Array.isArray(entry && entry.aliases) ? entry.aliases : [])]) {
        const key = abilityKey(name);
        if (key && !byName.has(key)) byName.set(key, { aim: String(entry.aim || '') });
      }
    }
    return byName;
  }

  function findAbility(name) {
    let bare = trim(name);
    if (bare.length >= 2 && (bare[0] === '"' || bare[0] === "'") && bare[bare.length - 1] === bare[0]) bare = trim(bare.slice(1, -1));
    if (/^["']|["']$/.test(bare)) return null;
    return abilities.get(abilityKey(bare)) || null;
  }

  // AbilityParseStep (lib\AbilityCatalog.ahk) on a line that already matched the UseAbility expression: false when the macro
  // drops it (unknown name; a point for an ability that takes none or none for one that needs it; numbers out of range).
  function abilityRuns(match) {
    if (!abilities) return true;
    const entry = findAbility(match[1]);
    if (!entry) return false;
    const nums = (match[2].match(/\d+/g) || []).map(Number);
    const hasPoint = nums.length >= 2;
    if (entry.aim === 'point' && !hasPoint) return false;
    if (entry.aim === 'none' && hasPoint) return false;
    const [x = 0, y = 0, wait = 0] = hasPoint ? nums : [0, 0, nums[0] || 0];
    return !(x > 20000 || y > 20000 || wait > 600000);
  }

  function knownName(name) {
    const wanted = String(name).toLowerCase();
    for (const row of rows) {
      if (row.kind !== 'step') continue;
      if (row.command.toLowerCase() === wanted) return row.command;
      if (row.aliases.some((alias) => alias.toLowerCase() === wanted)) return row.command;
    }
    return '';
  }

  const result = (cls, command = '', reason = '', row = null, step = '', warning = '', section = 'steps') => ({
    class: cls,
    command,
    reason,
    row,
    step,
    warning,
    section,
  });

  // true when a line that PlayStrategy takes holds another command besides the one it runs (hit, its match in step): that
  // one is skipped without a word. A malformed one counts too: whoever wrote "UpgradeTower(A) SpawnTower(1, 2, 3)" expected both.
  function skipsCommand(step, hit) {
    const rest = trim(`${step.slice(0, hit.index)} ${step.slice(hit.index + hit[0].length)}`);
    if (rest === '') return false;
    for (const call of rest.matchAll(CALL_NAME)) if (knownName(call[1])) return true;
    // the forms without parentheses (Commander := true)
    return rows.some((row) => row.kind === 'step' && row.regex && row.regex.test(rest));
  }

  // ExecuteStep (Main.ahk) on a line whose comment is already stripped, in the macro's own order.
  function classifyStep(step, section) {
    for (const row of rows) {
      if (row.kind === 'guard' && row.regex && row.regex.test(step)) {
        // SpatialMalformedStep: the whole line is dropped, whatever else it says.
        const name = /^([A-Za-z_][A-Za-z0-9_]*)/.exec(step);
        return result('ignored_by_macro', name ? knownName(name[1]) : '', 'bad_arguments', null, step, '', section);
      }
      const hit = row.kind === 'step' && row.regex ? row.regex.exec(step) : null;
      if (!hit) continue;
      if (row.command === 'UseAbility' && !abilityRuns(hit)) return result('ignored_by_macro', row.command, 'bad_arguments', null, step, '', section);
      // ExecuteStep returns after the first row that matches (unanchored ones match anywhere in the line), so a second command
      // on the line is skipped without a word; the step is then the call the macro ran.
      const warning = skipsCommand(step, hit) ? 'other_command_skipped' : '';
      // The call itself even with a note after it: an unanchored row also matches inside the line.
      const shown = hit[0];
      return row.replay
        ? result('supported', row.command, '', row, shown, warning, section)
        : result('macro_only', row.command, row.reason, row, shown, warning, section);
    }
    if (decoration.some((pattern) => pattern.test(step))) return result('decoration', '', '', null, '', '', section);
    if (section !== 'steps' && sectionDecoration.some((pattern) => pattern.test(step))) {
      return result('decoration', '', '', null, '', '', section);
    }
    const name = /^([A-Za-z_][A-Za-z0-9_]*)/.exec(step);
    const known = name ? knownName(name[1]) : '';
    return known
      ? result('ignored_by_macro', known, 'bad_arguments', null, step, '', section)
      : result('ignored_by_macro', '', 'unknown_command', null, step, '', section);
  }

  // Classifies one line of the steps the way the macro treats it: { class, command, reason, row, step, warning, section }.
  // `line` is the RAW line, comment included: PlayStrategy (Main.ahk) searches UpgradeTower( and SetDJTrack( on it BEFORE
  // ExecuteStep strips the comment, and runs that command whatever else the line holds. `step` is the text the macro acts on.
  function classify(line, section = 'steps') {
    const raw = trim(line);
    if (raw === '') return result('blank', '', '', null, '', '', section);
    const step = stripComment(raw);

    for (const row of rows) {
      if (row.kind !== 'step' || !row.rawRegex) continue;
      const hit = row.rawRegex.exec(raw);
      if (!hit) continue;
      const inStep = row.rawRegex.exec(step);
      let warning = '';
      if (step === '') warning = 'commented_command_runs';
      else if (!inStep) warning = 'commented_command_replaces';
      else if (classifyStep(step, section).command !== row.command || skipsCommand(step, inStep)) warning = 'other_command_skipped';
      return row.replay
        ? result('supported', row.command, '', row, hit[0], warning, section)
        : result('macro_only', row.command, row.reason, row, hit[0], warning, section);
    }

    if (step === '') return result('comment', '', '', null, '', '', section);
    return classifyStep(step, section);
  }

  // The short warning shown next to a line ('' when the line needs none).
  function warningText(code, command, detail) {
    const entry = warnings[code];
    return entry ? String((detail ? entry.detail : entry.message) || '').split('{command}').join(command || '') : '';
  }

  function messageFor(item) {
    if (!item) return '';
    if (item.warning) return warningText(item.warning, item.command, false) || item.warning;
    return MESSAGES[item.class] || '';
  }

  // The longer explanation (tooltip / list detail).
  function detailFor(item) {
    if (!item) return '';
    if (item.warning) {
      const why = warningText(item.warning, item.command, true) || item.warning;
      return item.class === 'macro_only' && item.row && item.row.note ? `${why} ${item.row.note}` : why;
    }
    if (item.class === 'macro_only') return (item.row && item.row.note) || MESSAGES.macro_only;
    if (item.class !== 'ignored_by_macro') return '';
    const syntax = rows.find((row) => row.command === item.command && row.syntax)?.syntax;
    if (item.reason === 'bad_arguments' && syntax) return `${item.command} is only understood as ${syntax}.`;
    if (item.reason === 'unknown_command') return 'This is not a command the macro knows, so it is skipped without an error.';
    return MESSAGES.ignored_by_macro;
  }

  // The lines the macro loads as steps, as Main.ahk LoadStrategyFile does: they start at a line that begins with [Steps] and
  // stop ONLY at one that begins with [Settings] (prefix match, either case). Every other heading after [Steps] belongs to
  // the steps: its lines are read, and run when they hold a command. The [Steps] line is a step too: it is listed only when
  // the macro runs something on it, so a plain heading stays out. Each item: { lineNo, text, class, command, reason, row, warning, step, section }.
  function classifyText(text) {
    const items = [];
    let inSteps = false;
    let section = '';
    String(text ?? '')
      .replace(/\r/g, '')
      .split('\n')
      .forEach((line, index) => {
        const trimmed = trim(line);
        if (/^\[Settings\]/i.test(trimmed)) {
          inSteps = false;
          return;
        }
        if (/^\[Steps\]/i.test(trimmed)) {
          inSteps = true;
          section = 'steps';
          if (!['supported', 'macro_only'].includes(classify(line, section).class)) return;
        }
        if (!inSteps) return;
        const heading = /^\[([^\]]+)\]/.exec(trimmed);
        if (heading) section = trim(heading[1]).toLowerCase();
        items.push({ lineNo: index + 1, text: trimmed, ...classify(line, section) });
      });
    return items;
  }

  function summarize(items) {
    const counts = Object.fromEntries(CLASSES.map((name) => [name, 0]));
    for (const item of items || []) counts[item.class] = (counts[item.class] || 0) + 1;
    return counts;
  }

  const normalizeTower = (name) =>
    String(name ?? '')
      .trim()
      .replace(/\d+$/, '')
      .replace(/[^A-Za-z0-9]/g, '')
      .toLowerCase();

  function findPathTower(pathTowers, name) {
    const key = normalizeTower(name);
    if (!key) return null;
    for (const tower of pathTowers || []) {
      const names = [tower.canonical, tower.display, ...(tower.aliases || [])];
      if (names.some((candidate) => normalizeTower(candidate) === key)) return tower;
    }
    return null;
  }

  // ctx: { pathTowers: metadata.pathTowers, towerNameOf: (towerId) => tower name }.
  // In the macro pathLevel is the LAST level of the trunk: UpgradeTower buys the branch key when nextLevel > pathLevel.
  // The metadata branchLevel is the FIRST level of the branch, so the right pathLevel is branchLevel - 1. Without pathLevel
  // the macro uses 4 and pathLevel 0 means it never enters the branch. With path 0 or 1 it buys the top path whatever
  // pathLevel says, so only path 2 can go wrong. A tower without branch data is never guessed at.
  function upgradeBranchWarnings(text, ctx) {
    const warnings = [];
    const upgradeRow = rows.find((row) => row.command === 'UpgradeTower' && row.regex);
    if (!upgradeRow || !ctx || !Array.isArray(ctx.pathTowers) || typeof ctx.towerNameOf !== 'function') return warnings;
    for (const item of classifyText(text)) {
      if (item.command !== 'UpgradeTower' || item.class !== 'supported') continue;
      const match = upgradeRow.regex.exec(item.step || stripComment(item.text));
      if (!match) continue;
      const [, towerId, skipOpen, amount, path, pathLevel] = match;
      if (path === undefined || Number(path) !== 2) continue;
      const tower = findPathTower(ctx.pathTowers, ctx.towerNameOf(towerId.trim()));
      if (!tower || !Number.isFinite(Number(tower.branchLevel)) || Number(tower.branchLevel) <= 0) continue;
      const name = tower.display || tower.canonical;
      const expected = Number(tower.branchLevel) - 1;
      const given = pathLevel !== undefined;
      const effective = given ? Number(pathLevel) : DEFAULT_PATH_LEVEL;
      if (effective === expected) continue;
      const fix = `UpgradeTower(${towerId.trim()}, ${skipOpen || 'false'}, ${amount || 1}, ${path}, ${expected})`;
      const used = given ? `pathLevel ${effective}` : `the default ${effective}`;
      const effect =
        effective === 0
          ? `pathLevel 0 means the macro never enters the branch: it buys the top path every time`
          : `with ${used} the macro buys the top path up to level ${effective} and the bottom path only from level ${effective + 1}`;
      warnings.push({
        lineNo: item.lineNo,
        towerId: towerId.trim(),
        tower: name,
        branchLevel: Number(tower.branchLevel),
        expectedPathLevel: expected,
        effectivePathLevel: effective,
        message:
          `${name}'s branch starts at level ${tower.branchLevel}, so pathLevel (the last level of the trunk) should be ${expected}; ` +
          `${effect}. Use ${fix}.`,
      });
    }
    return warnings;
  }

  return Object.freeze({
    CLASSES,
    MESSAGES,
    configure,
    isConfigured: () => rows.length > 0,
    classify,
    classifyText,
    messageFor,
    detailFor,
    summarize,
    upgradeBranchWarnings,
  });
});
