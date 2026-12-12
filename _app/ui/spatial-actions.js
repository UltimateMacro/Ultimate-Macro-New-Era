(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.StrategySpatial = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // The macro finds these anywhere in a line (ExecuteStep in Main.ahk), so they also run on the line of a heading:
  // "[Steps] CloneTower(...)". The others must begin the line.
  const RUNS_AFTER_HEADING = new Set(['clonetower', 'brawlerreposition']);

  let actionByCommand = new Map();
  let abilityByName = null; // Map of normalized id/alias -> ability; null while the host has not sent the catalog

  function toInt(value) {
    const number = Number(value);
    return Number.isFinite(number) ? Math.round(number) : 0;
  }

  function cleanId(value) {
    const text = String(value || '').trim();
    if (text.length >= 2) {
      const first = text[0];
      const last = text[text.length - 1];
      if ((first === '"' && last === '"') || (first === "'" && last === "'")) return text.slice(1, -1);
    }
    return text;
  }

  // Letters and digits only, as AbilityNormalize does in lib/AbilityCatalog.ahk: "Air-Drop" and AirDrop are the same name.
  function abilityKey(value) {
    return cleanId(value).replace(/[^A-Za-z0-9]/g, '').toLowerCase();
  }

  function readAbilities(list) {
    if (!Array.isArray(list)) return null;
    const byName = new Map();
    for (const ability of list) {
      for (const name of [ability?.id, ...(Array.isArray(ability?.aliases) ? ability.aliases : [])]) {
        const key = abilityKey(name);
        if (key && !byName.has(key)) byName.set(key, ability);
      }
    }
    return byName;
  }

  function configure(metadata) {
    abilityByName = readAbilities(metadata?.abilities);
    const actions = Array.isArray(metadata) ? metadata : metadata?.actions;
    const next = new Map();
    for (const raw of Array.isArray(actions) ? actions : []) {
      const command = String(raw?.command || '').trim();
      if (!command) continue;
      const entry = Object.freeze({
        command,
        label: String(raw.label || command),
        kind: String(raw.kind || 'spatial'),
        editorMode: String(raw.editorMode || 'nonspatial'),
        xArg: toInt(raw.xArg),
        yArg: toInt(raw.yArg),
        actorArg: toInt(raw.actorArg),
        targetArg: toInt(raw.targetArg),
        waitArg: toInt(raw.waitArg),
        replayHandler: String(raw.replayHandler || 'unsupported'),
        runtimeHandler: String(raw.runtimeHandler || 'unsupported'),
        replaySupport: String(raw.replaySupport || 'unsupported'),
        providerTower: String(raw.providerTower || ''),
        providerMinLevel: toInt(raw.providerMinLevel),
        providerPath: toInt(raw.providerPath),
        unsupportedReason: String(raw.unsupportedReason || ''),
        menuPolicy: String(raw.menuPolicy || 'unchanged'),
        activationPolicy: String(raw.activationPolicy || ''),
        successEvidence: String(raw.successEvidence || 'none'),
        rejectionEvidence: String(raw.rejectionEvidence || 'none'),
        manualQa: String(raw.manualQa || 'required'),
      });
      if (entry.editorMode === 'spatial' && entry.xArg > 0 && entry.yArg > 0) {
        next.set(command.toLowerCase(), entry);
      }
    }
    actionByCommand = next;
    return actionDefinitions();
  }

  function actionDefinitions() {
    return Array.from(actionByCommand.values());
  }

  function parseInvocation(line) {
    const text = String(line || '');
    const head = text.match(/^\s*(\[[^\]]*\]\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*\(/);
    if (!head || (head[1] && !RUNS_AFTER_HEADING.has(head[2].toLowerCase()))) return null;

    const open = head[0].length - 1;
    let quote = '';
    let depth = 0;
    let close = -1;
    for (let i = open + 1; i < text.length; i++) {
      const char = text[i];
      if (quote) {
        if (char === quote) {
          if (text[i + 1] === quote) i++;
          else quote = '';
        } else if (char === '\\') {
          i++;
        }
        continue;
      }
      if (char === '"' || char === "'") {
        quote = char;
      } else if (char === '(' || char === '[' || char === '{') {
        depth++;
      } else if (char === ')' && depth === 0) {
        close = i;
        break;
      } else if (char === ')' || char === ']' || char === '}') {
        depth--;
      }
    }
    if (close < 0 || !/^\s*(?:;.*)?$/.test(text.slice(close + 1))) return null;

    const args = [];
    let start = open + 1;
    quote = '';
    depth = 0;
    for (let i = start; i < close; i++) {
      const char = text[i];
      if (quote) {
        if (char === quote) {
          if (text[i + 1] === quote) i++;
          else quote = '';
        } else if (char === '\\') {
          i++;
        }
        continue;
      }
      if (char === '"' || char === "'") {
        quote = char;
      } else if (char === '(' || char === '[' || char === '{') {
        depth++;
      } else if (char === ')' || char === ']' || char === '}') {
        depth--;
      } else if (char === ',' && depth === 0) {
        const end = i;
        args.push({ start, end, raw: text.slice(start, end), value: text.slice(start, end).trim() });
        start = i + 1;
      }
    }
    args.push({ start, end: close, raw: text.slice(start, close), value: text.slice(start, close).trim() });
    if (args.length === 1 && args[0].value === '') args.length = 0;
    return { text, command: head[2], open, close, args };
  }

  function argument(invocation, position) {
    return position > 0 && position <= invocation.args.length ? invocation.args[position - 1].value : '';
  }

  // UseAbility(Name, x, y[, wait]). With a single number that number is the wait, so there is no point; a line the macro
  // would drop (unknown name, a point on an ability that takes none, numbers it does not accept) has no marker either.
  function parseAbility(invocation, definition, lineNo) {
    const { args } = invocation;
    if (args.length !== 3 && args.length !== 4) return null;
    const numbers = args.slice(1).map((arg) => arg.value);
    if (!numbers.every((value) => /^\d{1,9}$/.test(value))) return null;
    const [x, y, wait = ''] = numbers;
    if (Number(x) > 20000 || Number(y) > 20000 || Number(wait) > 600000) return null;
    const name = args[0].value;
    const ability = abilityByName ? abilityByName.get(abilityKey(name)) : null;
    if (abilityByName && (!ability || ability.aim === 'none')) return null;
    return {
      ...definition,
      label: String(ability?.label || cleanId(name) || definition.label),
      providerTower: String(ability?.tower || ''),
      providerMinLevel: toInt(ability?.minLevel),
      providerPath: toInt(ability?.path),
      abilityId: String(ability?.id || cleanId(name)),
      lineNo,
      actorId: '',
      targetId: '',
      x: toInt(x),
      y: toInt(y),
      wait,
    };
  }

  function parseLine(line, lineNo) {
    const invocation = parseInvocation(line);
    if (!invocation) return null;
    const definition = actionByCommand.get(invocation.command.toLowerCase());
    if (!definition) return null;
    if (definition.command === 'UseAbility') return parseAbility(invocation, definition, lineNo);
    const xText = argument(invocation, definition.xArg);
    const yText = argument(invocation, definition.yArg);
    if (!/^-?\d+(?:\.\d+)?$/.test(xText) || !/^-?\d+(?:\.\d+)?$/.test(yText)) return null;

    const actorId = cleanId(argument(invocation, definition.actorArg));
    const targetId = cleanId(argument(invocation, definition.targetArg));
    return {
      ...definition,
      lineNo,
      actorId,
      targetId,
      x: toInt(xText),
      y: toInt(yText),
      wait: argument(invocation, definition.waitArg),
    };
  }

  function parse(text) {
    const actions = [];
    const lines = String(text || '').replace(/\r/g, '').split('\n');
    // As LoadStrategyFile in Main.ahk: only [Settings] ends the steps, by how the line begins, and the line of [Steps] is one.
    let inSteps = false;
    lines.forEach((line, index) => {
      if (/^\uFEFF?[ \t]*\[Settings\]/i.test(line)) inSteps = false;
      if (/^\uFEFF?[ \t]*\[Steps\]/i.test(line)) inSteps = true;
      if (!inSteps) return;
      const action = parseLine(line, index + 1);
      if (action) actions.push(action);
    });
    return actions;
  }

  function rewriteArgument(text, span, value) {
    const leading = span.raw.match(/^\s*/)?.[0] || '';
    const trailing = span.raw.match(/\s*$/)?.[0] || '';
    return text.slice(0, span.start) + leading + String(value) + trailing + text.slice(span.end);
  }

  function rewriteLine(line, action) {
    let text = String(line || '');
    const invocation = parseInvocation(text);
    if (!invocation || invocation.command.toLowerCase() !== String(action?.command || '').toLowerCase()) return text;
    const definition = actionByCommand.get(invocation.command.toLowerCase());
    if (!definition) return text;
    const replacements = [
      { position: definition.xArg, value: toInt(action?.x) },
      { position: definition.yArg, value: toInt(action?.y) },
    ].sort((a, b) => b.position - a.position);
    for (const replacement of replacements) {
      const span = invocation.args[replacement.position - 1];
      if (!span) return String(line || '');
      // Same value as the one parsed (parse rounds with toInt): leave the argument exactly as written (612.5, 0612...).
      const current = span.value;
      if (/^-?\d+(?:\.\d+)?$/.test(current) && toInt(current) === replacement.value) continue;
      text = rewriteArgument(text, span, replacement.value);
    }
    return text;
  }

  return Object.freeze({ configure, actionDefinitions, parse, parseLine, parseInvocation, rewriteLine, cleanId });
});
