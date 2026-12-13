(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.MapTour = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // "Capture maps": goes over the maps of the Sandbox and saves the image of each one and, when asked for, its no-build zones.
  // The host does one step at a time (SandboxTour* of StrategyEditorHost.ahk, lib\SandboxTour.ahk) and this file decides which one
  // comes next (runTour) and shows it (create). Nothing here waits with a timer: Roblox covers the page, and a browser holds back
  // the timers of a page that is not seen.

  const PLANES = ['ground', 'cliff'];
  const PARTS = [
    { key: 'image', tag: 'IMG', label: 'Map image' },
    { key: 'ground', tag: 'GND', label: 'Ground zones' },
    { key: 'cliff', tag: 'CLF', label: 'Cliff zones' },
  ];
  const DIFFICULTIES = ['Very Easy', 'Easy', 'Normal', 'Hard', 'Insane', 'Special'];
  const MAX_IN_A_ROW = 3;

  // After these the next map would end the same way, or nobody knows what Roblox has in front. Any other code is about one map.
  const ENDS_ALL = new Set([
    'panel_not_opened', 'wrong_tab', 'list_empty', 'panel_not_closed', 'panel_unknown', 'focus_lost', 'roblox_closed', 'coord_mode',
    'ocr_failed', 'unsafe_click', 'cancelled', 'no_tour', 'contract_unverified', 'no_answer',
    // Of the point by point: the size of the client is the same for every map. point_outside, bad_points and not_aligned are about one.
    'client_size', 'client_scale',
  ]);

  // What BuildZones.detect answers (code) when the tower was in hand and the game painted nothing: an answer, not a failure.
  // The zone is then 'none' with this code, which is where a later check of the ground hooks in.
  const UNPAINTED = 'unpainted';
  // The ground point by point (ZoneProbe): points per call, points read again, and the share of them that must read the same.
  const PROBE_BATCH = 150;
  const PROBE_CHECK = 40;
  const PROBE_AGREE = 0.95;
  // From how much of the screen unread, or of the points doubtful, the saved ground carries a note. The interface of the game alone
  // makes about a tenth of the points doubtful, so a quarter is already something about the map.
  const NOTE_UNKNOWN = 0.02;
  const NOTE_DOUBTFUL = 0.25;
  // Two readings of the ground are the same when the forbidden cells they share are this much of the cells either one forbids; a new
  // ground that covers less than this share of the saved one is not written over it.
  const SAME_ZONE = 0.9;
  const KEEP_SHARE = 0.85;
  // Nothing painted is not proof that there is nothing to paint: the tower of the slot may not be a ground one.
  const NONE_TEXT = { ground: 'the game did not paint the ground; check that a ground tower is in that slot of the loadout', cliff: 'no cliffs in this view' };

  const NEEDS_PASS = 'Nothing happened when it was clicked: community maps need the Sandbox Plus+ gamepass.';
  const PASS_GROUP = 'Community · Sandbox Plus+';
  const ALREADY_LOADED = 'It seems to be the map that is already loaded, so loading it changes nothing. Load another map in the game, or choose another map too, and try again.';

  // In the order of the summary: what needs the user first.
  const STATES = {
    failed: { label: 'Failed', tone: 'bad' },
    partial: { label: 'Partly saved', tone: 'warn' },
    stopped: { label: 'Stopped', tone: '' },
    unpainted: { label: 'Ground not painted', tone: '' },
    saved: { label: 'Saved', tone: 'ok' },
    unlisted: { label: 'Not listed', tone: '' },
    locked: { label: 'Locked', tone: '' },
    notrun: { label: 'Not run', tone: '' },
  };
  const COUNTED = ['saved', 'unpainted', 'partial', 'failed', 'stopped', 'locked', 'unlisted', 'notrun'];
  const AGAIN = ['failed', 'partial', 'stopped', 'unpainted', 'notrun'];
  const FILTERS = [
    { id: 'all', label: 'All', states: COUNTED },
    { id: 'problems', label: 'Problems', states: ['failed', 'partial', 'stopped'] },
    { id: 'unpainted', label: 'Ground not painted', states: ['unpainted'] },
    { id: 'saved', label: 'Saved', states: ['saved'] },
    { id: 'locked', label: 'Locked or not listed', states: ['locked', 'unlisted'] },
    { id: 'notrun', label: 'Not run', states: ['notrun'] },
  ];

  const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
  const sentence = (text) => {
    const t = String(text || '').trim();
    return !t || /[.!?]$/.test(t) ? t : `${t}.`;
  };

  // ---- what can be captured ----

  // An element of the list is a map with one movement: the key of its row, of its results and of its retries.
  const idOf = (item) => (!item.moveKey || item.moveKey === 'nomove' ? item.name : `${item.name}|${item.moveKey}`);

  const pct = (share) => `${Math.round(share * 100)}%`;
  const coverOf = (read) => (Number.isFinite(read.coverage) ? read.coverage : (read.mask && read.mask.coverage) || 0);

  // Whether two masks (BuildZones) forbid the same cells: shared / either >= SAME_ZONE. Two empty ones agree; another size does not.
  function sameZone(a, b) {
    if (!a || !b || !a.data || !b.data || a.width !== b.width || a.height !== b.height || a.data.length !== b.data.length) return false;
    let shared = 0;
    let either = 0;
    for (let i = 0; i < a.data.length; i += 1) {
      const x = a.data[i] === 1;
      const y = b.data[i] === 1;
      if (x && y) shared += 1;
      if (x || y) either += 1;
    }
    return either === 0 || shared / either >= SAME_ZONE;
  }

  // Two painted readings that are the same ground, as one: a cell that either of them forbids is forbidden, so a stretch that the game
  // painted in only one of them is not lost. The later reading itself when the other adds nothing, forbidden or unseen. Without
  // an encoder for the text (BuildZones) nothing is invented: the fuller reading is saved.
  function unionOf(later, earlier) {
    const a = later.mask;
    const b = earlier.mask;
    const fuller = coverOf(later) >= coverOf(earlier) ? later : earlier;
    const zones = (typeof window !== 'undefined' ? window : globalThis).BuildZones;
    if (!a.data || !b.data || a.data.length !== b.data.length) return fuller;
    const data = new Uint8Array(a.data.length);
    let on = 0;
    let more = false;
    for (let i = 0; i < data.length; i += 1) {
      data[i] = a.data[i] === 1 || b.data[i] === 1 ? 1 : 0;
      on += data[i];
      // what only the other one forbids, or only the other one could not see
      if (data[i] ? a.data[i] !== 1 : b.unknown && b.unknown[i] && !(a.unknown && a.unknown[i])) more = true;
    }
    if (!more) return later;
    if (!zones || typeof zones.encode !== 'function') return fuller;
    const mask = { width: a.width, height: a.height, scale: a.scale, w: a.w, h: a.h, plane: a.plane || later.plane || 'ground', data, coverage: on / data.length };
    if (a.unknown || b.unknown) {
      const unknown = new Uint8Array(data.length);
      let any = false;
      for (let i = 0; i < data.length; i += 1) {
        if (!data[i] && ((a.unknown && a.unknown[i]) || (b.unknown && b.unknown[i]))) {
          unknown[i] = 1;
          any = true;
        }
      }
      if (any) mask.unknown = unknown;
    }
    try {
      return { ...later, mask, coverage: mask.coverage, text: zones.encode(mask, mask.plane) };
    } catch {
      return fuller;
    }
  }

  const seconds = (ms) => `${Number((ms / 1000).toFixed(2))} s`;

  // "Walks S for 1 s": what the camera does at the start of the map. '' for no walk.
  function moveText(item) {
    return item.moveKey && item.moveKey !== 'nomove' && item.direction ? `Walks ${item.direction} for ${seconds(item.duration)}` : '';
  }

  // The discreet line under a name: { text (clipped), title (whole) } or null. A map without a walk says so only when it has others.
  function walkLine(item, others) {
    const head = moveText(item) || (others ? 'No walk' : '');
    if (!head) return null;
    const shown = [];
    for (const strat of item.strats) {
      if (shown.length && [...shown, strat].join(', ').length > 40) break;
      shown.push(strat);
    }
    const tail = (names) => (names.length ? ` · ${names.join(', ')}` : '');
    return { text: head + tail(shown) + (shown.length < item.strats.length ? '…' : ''), title: head + tail(item.strats) };
  }

  function readList(answer) {
    const maps = (Array.isArray(answer.maps) ? answer.maps : [])
      .filter((m) => m && m.name)
      .map((m) => {
        const item = {
          name: String(m.name),
          moveKey: String(m.moveKey || 'nomove'),
          direction: String(m.direction || ''),
          duration: Number(m.duration) || 0,
          strats: (Array.isArray(m.strats) ? m.strats : []).map(String),
          walk: Number(m.walkSeconds) || 0,
          difficulty: String(m.difficulty || 'Other'),
          image: Boolean(m.image),
          ground: Boolean(m.ground),
          cliff: Boolean(m.cliff),
          blocked: Boolean(m.blocked),
          pass: Boolean(m.pass),
          reason: String(m.reason || ''),
        };
        return { id: idOf(item), ...item };
      })
      .sort((a, b) => a.name.localeCompare(b.name) || (a.moveKey === 'nomove' ? -1 : b.moveKey === 'nomove' ? 1 : a.moveKey.localeCompare(b.moveKey)));
    return { maps, stopKeys: readKeys(answer), problem: answer.canStart === false ? String(answer.reason || 'The maps cannot be captured on this computer.') : '' };
  }

  function readKeys(answer) {
    return Array.isArray(answer.stopKeys) ? answer.stopKeys.map(String).filter(Boolean) : [];
  }

  // slots: { ground, cliff } with the slot of the tower, nothing for the zones that are not wanted.
  function isMissing(map, slots) {
    return !map.image || PLANES.some((plane) => slots[plane] && !map[plane]);
  }

  // The maps that need the pass are left out of both scopes: most people do not have it, and they are ticked by hand.
  function namesOf(maps, scope, slots) {
    return maps.filter((m) => !m.blocked && !m.pass && (scope === 'all' || isMissing(m, slots))).map((m) => m.id || idOf(m));
  }

  function sameSlot(slots) {
    return Boolean(slots.ground) && slots.ground === slots.cliff ? `The ground tower and the cliff tower cannot both be in slot ${slots.ground}. Change one of them.` : '';
  }

  // Why the run cannot start, or ''.
  function whyNot({ count, scope, slots }) {
    if (sameSlot(slots)) return sameSlot(slots);
    if (count) return '';
    return scope === 'missing' ? 'Every map already has what is ticked. Choose “All maps” to capture them again.' : 'Choose at least one map.';
  }

  const PROBE_COST = 'Plus about 6 min for each map whose ground the game does not paint.';

  // Seconds for a map that can be played: loading it, the shield of the character, the camera and the capture; walk = the seconds
  // of walking of all of them (the movement of the strategy, the route of Simplicity). The ground is read a second time (and a third
  // now and then): about 2-3 s more for each map.
  function estimateText(count, zones, walk = 0, probe = false, ground = false) {
    const minutes = (each) => Math.max(1, Math.round((count * each + walk) / 60));
    const low = minutes(25 + 5 * zones + (ground ? 2 : 0));
    const high = minutes(40 + 10 * zones + (ground ? 3 : 0));
    const time = `about ${low === high ? low : `${low}–${high}`} min`;
    const more = probe && zones ? ` ${PROBE_COST}` : '';
    if (count === 1) return `1 map · ${time}.${more}`;
    return `${plural(count, 'map')} · ${time} if all of them are unlocked; most locked maps are skipped in a few seconds.${more}`;
  }

  // ---- the run ----

  // Every answer of the host is { ok, action, code, reason, ... } as text. A call that fails is an answer too.
  async function askHost(host, name, args) {
    let raw;
    try {
      raw = await host[name](...args);
    } catch (err) {
      return { ok: false, code: 'no_answer', reason: `Strategy Lab could not talk to its host (${name}): ${sentence((err && err.message) || err)}` };
    }
    try {
      const value = JSON.parse(String(raw));
      if (value && typeof value === 'object') return value;
    } catch { }
    return { ok: false, code: 'no_answer', reason: `The host of Strategy Lab did not answer (${name}).` };
  }

  // Two elements of the same map are not one after the other when there are others: the second would find its map already loaded.
  function spread(items) {
    const rest = [...items];
    const out = [];
    while (rest.length) {
      const last = out.length ? out[out.length - 1].name : '';
      const at = rest.findIndex((i) => i.name !== last);
      out.push(...rest.splice(at < 0 ? 0 : at, 1));
    }
    return out;
  }

  // job  { host, items ({ name, moveKey } each; or names, without movement), pass (the names that need the Sandbox Plus+ pass),
  //        probe ({ open({ mapImage }) -> ZoneProbe, save({ mapName, moveKey, width, height, mask }) -> { ok, code, reason } }; without it a
  //        ground that is not painted stays so), bridges (names known to be unlocked, to go through when a map has to be loaded again), seen (the maps that earlier
  //        runs loaded) and loaded (the one that is loaded now, '' when it is not known), slots,
  //        readZones({ plane, mapImage, towerImage }) -> what detecting gives { ok, code, reason, plane, mask, coverage, width, height, text }
  //        (code 'unpainted' = the game painted nothing), storeZones({ mapName, moveKey, found }) -> { ok, code, reason } with a read that was ok,
  //        loadZones({ mapName, moveKey, plane, width, height }) -> { ok, mask, coverage } of the zone that is saved, or { ok: false } (optional),
  //        stopped() -> bool,
  //        The cliffs are read and stored at once. The ground is read before the cliffs and again after them, and a third time when those
  //        two do not agree (sameZone); what is stored is the later one of a pair that agrees. See settleGround.
  //        onBegin(answer), onStep('load' | 'bridge' | 'image' | 'ground' | 'cliff' | 'probe', name, item, bridge name),
  //        onProbe(progress 0..1, item) after each batch of the probe, onResult(result, done, total) }
  // Returns { results, end: { kind: 'done' | 'stopped' | 'aborted' | 'refused', reason }, note, seen, loaded }. Nothing is thrown, and the tour of
  // the host is always ended.
  //   result { name, moveKey, state (STATES), reason, image: saved?, zones: { plane: { state: 'saved' | 'none' | 'failed' | 'notrun' | 'kept' | 'unsure', code, reason, probed, note } } }
  //   'kept': the ground that was saved covers clearly more than the new one, so it stays. 'unsure': the ground was saved but not confirmed.
  async function runTour(job) {
    const ask = (name, ...args) => askHost(job.host, name, args);
    const tell = (name, ...args) => job[name] && job[name](...args);
    const queue = spread((job.items || (job.names || []).map((name) => ({ name }))).map((i) => ({ ...i, moveKey: i.moveKey || 'nomove' })));
    const total = queue.length;
    const slots = job.slots || {};
    const planes = PLANES.filter((plane) => slots[plane]);
    const results = [];
    const needsPass = new Set(job.pass || []);
    const waited = new Set(); // the elements that were put off
    const crossed = new Set(); // the ones that already went through another map
    const seen = [...(job.seen || [])]; // the maps that were loaded, in this run or an earlier one: they are unlocked
    let loaded = job.loaded || ''; // the map that is loaded now
    let unsure = false; // a load ended without an answer: nobody knows what is loaded
    let loads = 0;
    let row = 0;
    let end = null;
    let note = '';
    let current = null;

    const blank = (item, state, reason = '') => ({ name: item.name, moveKey: item.moveKey, state, reason, image: false, zones: {} });
    const keep = (result) => {
      current = null;
      results.push(result);
    };
    const halted = () => {
      if (!end && job.stopped && job.stopped()) end = { kind: 'stopped', reason: '' };
      return Boolean(end);
    };
    const refused = (answer) => {
      if (answer.code === 'cancelled') end = { kind: 'stopped', reason: sentence(answer.reason) };
      else if (ENDS_ALL.has(answer.code)) end = { kind: 'aborted', reason: sentence(answer.reason || answer.code) };
    };
    const lost = (item, answer, reason = answer.reason) => {
      refused(answer);
      return end && end.kind === 'stopped' ? blank(item, 'stopped') : blank(item, 'failed', sentence(reason || answer.code || 'It failed without a reason'));
    };
    // What a bridge that ended the run leaves for the element that was waiting for it.
    const gone = (item) => (!end ? null : end.kind === 'stopped' ? blank(item, 'stopped') : blank(item, 'failed', end.reason));

    // A load that failed for any other reason than "that map is not there / not unlocked / unchanged" may have clicked all the same.
    const unknown = (answer) => {
      if (!/^(?:locked|no_results|no_change)$/.test(answer.code || '')) {
        unsure = true;
        loaded = '';
      }
    };

    // Loads another map, so that the next load of `name` changes the scenery. A couple of them at most, unlocked ones and not of the
    // community. What it does is neither a result nor a failure. true = it went through one.
    async function bridge(name, item) {
      const options = [...new Set([...seen].reverse().concat(job.bridges || []))].filter((other) => other !== name && !needsPass.has(other));
      for (const other of options.slice(0, 2)) {
        if (halted()) return false;
        tell('onStep', 'bridge', name, item, other);
        const answer = await ask('SandboxTourGoTo', other);
        if (answer.ok) {
          loads += 1;
          loaded = other;
          unsure = false;
          seen.push(other);
          return true;
        }
        unknown(answer);
        refused(answer);
        if (end) return false;
      }
      return false;
    }

    // The result of an element, or null when it has to wait until another map is loaded.
    async function capture(item) {
      const { name, moveKey } = item;
      const id = idOf(item);
      tell('onStep', 'load', name, item);
      // The map that is loaded does not load again: it goes through another one first.
      if (name === loaded) {
        crossed.add(id);
        await bridge(name, item);
        if (end) return gone(item);
        tell('onStep', 'load', name, item);
      }
      let went = await ask('SandboxTourGoTo', name);
      // Only while nothing was loaded, or for the one that was loaded last, can this be the map that is already loaded.
      if (!went.ok && went.code === 'no_change' && (unsure || !(loads > 0 && name !== loaded))) {
        if (loads === 0 && queue.some((other) => other.name !== name) && !waited.has(id)) {
          waited.add(id);
          return null;
        }
        if (!crossed.has(id)) {
          crossed.add(id);
          if (await bridge(name, item)) {
            tell('onStep', 'load', name, item);
            went = await ask('SandboxTourGoTo', name);
          } else if (end) return gone(item);
        }
      }
      if (!went.ok) {
        unknown(went);
        // Its reason only matters when the panel was left open.
        const left = went.panelClosed === false ? sentence(went.reason) : '';
        if (went.code === 'locked') return blank(item, 'locked', left);
        if (went.code === 'no_results') return blank(item, 'unlisted', left);
        if (went.code !== 'no_change') return lost(item, went);
        // Later, "no change" is the answer for this map.
        if (loads > 0 && name !== loaded && !unsure) return needsPass.has(name) ? blank(item, 'locked', NEEDS_PASS) : lost(item, went);
        return lost(item, went, ALREADY_LOADED);
      }
      loads += 1;
      loaded = name;
      unsure = false;
      seen.push(name);
      if (halted()) return blank(item, 'stopped');

      tell('onStep', 'image', name, item);
      const shot = await ask('SandboxTourCapture', name, moveKey);
      if (!shot.ok) return lost(item, shot);
      if (!shot.image || !shot.image.dataUrl) return lost(item, shot, `The camera was ready, but no image came back. ${shot.reason || ''}`);

      const result = { ...blank(item, 'saved'), image: true };
      const camera = { blind: false };
      let first = null; // the first reading of the ground: it is settled after the cliffs, with a second one
      for (const plane of planes) {
        if (camera.blind || halted()) {
          result.zones[plane] = { state: 'notrun', reason: '' };
          continue;
        }
        tell('onStep', plane, name, item);
        const got = await grab(item, plane, shot.image, camera);
        if (got.lost !== undefined) {
          result.zones[plane] = got.lost === '' ? { state: 'notrun', reason: '' } : { state: 'failed', reason: got.lost };
        } else if (plane === 'ground' && (got.read.ok || got.read.code === UNPAINTED)) {
          first = got.read;
        } else {
          result.zones[plane] = await zonesOf(item, plane, got.read);
        }
      }
      if (first) result.zones.ground = await settleGround(item, shot.image, first, camera);
      // After the cliffs, so that a probe that fails does not cost them. Only when the ground is the only thing left to know.
      const ground0 = result.zones.ground;
      if (job.probe && ground0 && ground0.code === UNPAINTED && !end && !halted() && !camera.blind && !planes.some((plane) => /^(?:failed|notrun)$/.test(result.zones[plane].state))) {
        result.zones.ground = (await probeGround(item, shot.image)) || ground0;
      }
      const problem = planes.map((plane) => result.zones[plane]).find((z) => /^(?:failed|kept|unsure)$/.test(z.state));
      if (planes.some((plane) => /^(?:failed|notrun|kept|unsure)$/.test(result.zones[plane].state))) result.state = 'partial';
      if (problem) result.reason = problem.reason;
      // A ground that was asked for and came back empty is not "saved": the slot may hold another kind of tower. The cliffs say it as they did.
      const ground = result.zones.ground;
      if (result.state === 'saved' && ground && ground.code === UNPAINTED) result.state = 'unpainted';
      return result;
    }

    // The ground, asked point by point. A zone to put in the result, or null when the user stopped it: nothing half done is saved.
    async function probeGround(item, mapImage) {
      const { name, moveKey } = item;
      const slot = slots.ground;
      const fail = (reason) => ({ state: 'failed', reason: sentence(reason) });
      // One call of the host: the states (a string as long as the points), or the zone that this step ends with.
      async function read(sonda, pts) {
        const text = pts.map((p) => p.join(',')).join(';');
        const got = await ask('SandboxTourProbe', name, moveKey, slot, sonda.width, sonda.height, text);
        if (!got.ok) {
          refused(got);
          return { zone: end && end.kind === 'stopped' ? null : fail(got.reason || got.code || 'The host could not read the points') };
        }
        if (typeof got.states !== 'string' || got.states.length !== pts.length) return { zone: fail(`The host answered ${typeof got.states === 'string' ? got.states.length : 'no'} states for ${pts.length} points.`) };
        return { states: got.states };
      }
      try {
        tell('onStep', 'probe', name, item);
        const sonda = await job.probe.open({ mapImage });
        for (;;) {
          if (halted()) return null;
          const pts = sonda.next(PROBE_BATCH);
          if (!pts.length) break;
          const got = await read(sonda, pts);
          if (!got.states) return got.zone;
          sonda.answer(pts, got.states);
          tell('onProbe', sonda.progress(), item);
        }
        // It costs no tower to know that the probe failed: the second reading is only for one that worked.
        let r = sonda.result();
        if (!r.ok) {
          const stats = r.stats || {};
          const none = stats.valid === 0 || /no tower in hand/i.test(r.reason || '');
          return fail(none ? `No point accepted the tower: slot ${slot} probably holds a cliff tower or none. Put a ground tower there and try again.` : r.reason || 'The probe could not tell the ground');
        }
        const again = sonda.check(PROBE_CHECK);
        if (!again.length) return fail('There was no point to read a second time, so the ground was not saved.');
        const second = await read(sonda, again);
        if (!second.states) return second.zone;
        if (sonda.agree(again, second.states) < PROBE_AGREE) return fail('The second reading of some points did not match the first one, so the ground was not saved. Try again.');
        // A point that read free and then forbidden is forbidden: the mask is made again with it.
        if (sonda.amend(again, second.states)) {
          r = sonda.result();
          if (!r.ok) return fail(r.reason || 'The probe could not tell the ground');
        }
        if (halted()) return null;
        const less = await clearlyLess(item, sonda.width, sonda.height, r.mask && r.mask.coverage, true);
        if (less) return { state: 'kept', reason: less, probed: true };
        const saved = await job.probe.save({ mapName: name, moveKey, width: sonda.width, height: sonda.height, mask: r.mask });
        if (!saved || !saved.ok) return fail((saved && (saved.reason || saved.code)) || 'The ground could not be saved');
        return { state: 'saved', reason: '', probed: true, note: probeNote(r.stats) };
      } catch (err) {
        return fail((err && err.message) || err);
      }
    }

    // One capture of the zones of a plane, read. { read } with what readZones answered, or { lost } with why the host could not make it
    // ('' = the user stopped it). The host takes the camera as moved after a capture that failed, and would refuse the next one.
    async function grab(item, plane, mapImage, camera) {
      const held = await ask('SandboxTourZones', item.name, item.moveKey, slots[plane], plane);
      if (held.ok && held.image && held.image.dataUrl) {
        try {
          return { read: (await job.readZones({ plane, mapImage, towerImage: held.image })) || { ok: false, reason: 'Nothing could be read.' } };
        } catch (err) {
          return { read: { ok: false, reason: String((err && err.message) || err) } };
        }
      }
      camera.blind = true;
      refused(held);
      return { lost: end && end.kind === 'stopped' ? '' : sentence(held.reason || held.code || 'No image came back') };
    }

    // The ground from its readings: a first one, a second after the cliffs and a third when those two do not agree. Two readings
    // agree when they forbid the same cells (sameZone). A reading nobody confirmed is saved only when the user did not stop the run, and
    // the map is then "Partly saved" with the reason. A ground that is painted only in part and the same way every time cannot be seen.
    async function settleGround(item, mapImage, first, camera) {
      const reads = [first];
      let miss; // why a reading could not be made ('' = the user stopped it)
      const another = async () => {
        if (halted() || camera.blind) {
          miss = end && end.kind === 'stopped' ? '' : 'A capture of the cliffs failed before, so the camera could not be put back for another reading of the ground.';
          return;
        }
        tell('onStep', 'ground', item.name, item);
        const got = await grab(item, 'ground', mapImage, camera);
        if (got.lost !== undefined) miss = got.lost;
        else if (got.read.ok || got.read.code === UNPAINTED) reads.push(got.read);
        else miss = sentence(got.read.reason || 'It could not be read');
      };
      // The latest pair that agrees, as [the later one, the other]: both painted and the same zone, or both not painted.
      const pair = () => {
        for (let i = reads.length - 1; i > 0; i -= 1) {
          for (let j = i - 1; j >= 0; j -= 1) {
            if (reads[i].ok && reads[j].ok ? sameZone(reads[i].mask, reads[j].mask) : !reads[i].ok && !reads[j].ok) return [reads[i], reads[j]];
          }
        }
        return null;
      };
      await another();
      if (miss === undefined && !pair()) await another();
      if (miss === '') return { state: 'notrun', reason: '' };
      const agreed = pair();
      if (agreed) return zonesOf(item, 'ground', agreed[0].ok ? unionOf(agreed[0], agreed[1]) : agreed[0]);
      const painted = reads.filter((r) => r.ok);
      // Not painted in any reading that could be made: it is "not painted", whatever kept the next one from being made.
      if (!painted.length) return zonesOf(item, 'ground', reads[reads.length - 1]);
      // Nobody confirmed this one, so a stop of the user that came while it was read leaves it unsaved.
      if (halted() && end.kind === 'stopped') return { state: 'notrun', reason: '' };
      const shares = painted.map(coverOf);
      const fullest = painted[shares.indexOf(Math.max(...shares))];
      let doubt;
      if (painted.length > 1) {
        const list = shares.map(pct);
        doubt = `The game painted the ground differently each time (${list.slice(0, -1).join(', ')} and ${list.at(-1)}); the fullest one was saved. Capture this map again.`;
      } else {
        doubt = `The ground was saved, but it could not be confirmed with another reading: ${miss || 'it was painted in only one of the readings.'} Capture this map again.`;
      }
      const zone = await zonesOf(item, 'ground', fullest);
      return zone.state === 'saved' ? { state: 'unsure', reason: doubt } : zone;
    }

    // Whether what was read covers clearly less than the ground saved for this map and movement: the sentence that says so, or ''.
    async function clearlyLess(item, width, height, now, probed) {
      if (!job.loadZones || !Number.isFinite(now)) return '';
      let before;
      try {
        const got = await job.loadZones({ mapName: item.name, moveKey: item.moveKey, plane: 'ground', width, height });
        before = got && got.ok ? (Number.isFinite(got.coverage) ? got.coverage : got.mask && got.mask.coverage) : NaN;
      } catch {
        before = NaN;
      }
      if (!(before > 0) || now >= KEEP_SHARE * before) return '';
      // A map that is not painted has no "path that was painted in part" and nothing to capture by hand: the probe says its own thing.
      if (probed) return `Ground zones (point by point): the new reading covers clearly less than the saved one (${pct(now)} against ${pct(before)}), so the saved one was kept. Capture this map again.`;
      return `Ground zones: the new capture covers clearly less than the saved one (${pct(now)} against ${pct(before)}), so the saved one was kept. The game may have painted only part of the path: capture this map again. If the new one is right, capture the ground zones of this map by hand.`;
    }

    // What came of a reading: saved, kept (the ground that was saved covers much more), or what it could not be. A reading that was
    // made is worth saving even when the run was stopped meanwhile.
    async function zonesOf(item, plane, read) {
      if (!read.ok) {
        const none = read.code === UNPAINTED;
        return { state: none ? 'none' : 'failed', code: none ? UNPAINTED : '', reason: sentence(read.reason || 'They could not be saved') };
      }
      if (plane === 'ground') {
        const less = await clearlyLess(item, read.width, read.height, coverOf(read));
        if (less) return { state: 'kept', reason: less };
      }
      let answer;
      try {
        answer = await job.storeZones({ mapName: item.name, moveKey: item.moveKey, found: read });
      } catch (err) {
        answer = { ok: false, reason: String((err && err.message) || err) };
      }
      if (answer && answer.ok) return { state: 'saved', reason: '' };
      return { state: 'failed', code: '', reason: sentence((answer && answer.reason) || 'They could not be saved') };
    }

    try {
      const begun = await ask('SandboxTourBegin');
      if (!begun.ok) {
        end = { kind: 'refused', reason: sentence(begun.reason || begun.code || 'The host did not let it start') };
        queue.length = 0;
      } else {
        tell('onBegin', begun);
      }
      while (queue.length && !halted()) {
        current = queue.shift();
        const result = await capture(current);
        if (!result) {
          queue.push(current);
          current = null; // it is in the queue: whatever throws next must not make it a result too
          continue;
        }
        keep(result);
        tell('onResult', result, results.length, total);
        // A locked map says nothing about the others: with most of them locked, real failures would never be in a row. A map whose
        // ground is not painted has its image: the capture worked.
        // A ground that was kept or not confirmed is an answer of the game, not a capture that failed.
        const missed = Object.values(result.zones).some((z) => /^(?:failed|notrun)$/.test(z.state));
        if (result.state === 'saved' || result.state === 'unpainted' || (result.state === 'partial' && !missed)) row = 0;
        else if (result.state === 'failed' || result.state === 'partial') row += 1;
        if (!end && row >= MAX_IN_A_ROW && queue.length) end = { kind: 'aborted', reason: `Three maps in a row failed, so the rest would probably fail too. The last reason: ${result.reason}` };
      }
    } catch (err) {
      end = { kind: 'aborted', reason: `Strategy Lab failed during the capture: ${sentence((err && err.message) || err)}` };
      if (current) keep(blank(current, 'failed', end.reason));
    } finally {
      const closed = await ask('SandboxTourEnd');
      if (!closed.ok) note = `Strategy Lab could not confirm that it let go of Roblox: ${sentence(closed.reason || closed.code)}`;
      // The host let go but could not cancel the tower in hand: the user has to press its key in Roblox.
      else if (closed.code === 'tower_in_hand') note = sentence(closed.reason);
    }
    for (const item of queue) results.push(blank(item, 'notrun'));
    return { results, end: end || { kind: 'done', reason: '' }, note, seen, loaded };
  }

  // What the probe could not see, for the ground that was saved. '' when it is within what the interface of the game explains.
  function probeNote(stats) {
    const s = stats || {};
    const percent = (share) => `${Math.round(share * 100)}%`;
    const notes = [];
    if (s.unknownArea >= NOTE_UNKNOWN) notes.push(`About ${percent(s.unknownArea)} of the screen could not be checked.`);
    const asked = (s.points || 0) + (s.skipped || 0);
    if (asked && s.doubtful / asked >= NOTE_DOUBTFUL) notes.push(`About ${percent(s.doubtful / asked)} of the points were doubtful (white or red ground).`);
    return notes.join(' ');
  }

  // ---- what is said about it ----

  function detailOf(result) {
    if (result.state === 'locked') return result.reason || 'Not unlocked in the game.';
    if (result.state === 'unlisted') return result.reason || 'Not in the Maps list of this game mode.';
    if (result.state === 'stopped') return 'Stopped before its image was saved.';
    if (result.state === 'notrun') return '';
    if (!result.image) return result.reason;
    const zones = PARTS.filter((part) => result.zones[part.key]).map((part) => [part, result.zones[part.key]]);
    const named = (part, z) => (z.probed ? `${part.label} (point by point)` : part.label);
    // The list of the parts first; what the probe could not read goes after it, as a sentence of its own.
    if (result.state === 'saved' || result.state === 'unpainted') {
      const list = ['Map image', ...zones.map(([part, z]) => (z.state === 'none' ? NONE_TEXT[part.key] : named(part, z)))].join(' · ');
      const notes = zones.map(([, z]) => z.note).filter(Boolean);
      return notes.length ? `${list}. ${notes.join(' ')}` : list;
    }
    const said = (part, z) => ({ saved: 'saved.', none: `${NONE_TEXT[part.key]}.`, notrun: 'not captured.' }[z.state] || z.reason);
    // A ground that was kept says it in its own words, which already name the zones.
    const line = (part, z) => (z.state === 'kept' ? z.reason : `${named(part, z)}: ${said(part, z)}${z.note ? ` ${z.note}` : ''}`);
    return ['Map image: saved.', ...zones.map(([part, z]) => line(part, z))].join(' ');
  }

  function countsOf(results) {
    return COUNTED.map((state) => [results.filter((r) => r.state === state).length, STATES[state].label.toLowerCase()])
      .filter(([n]) => n)
      .map(([n, label]) => `${n} ${label}`)
      .join(', ');
  }

  // The elements (map and movement) that are worth another try.
  function againOf(results) {
    return results.filter((r) => AGAIN.includes(r.state)).map(idOf);
  }

  function summaryOf(results, end, note) {
    const counts = countsOf(results);
    const any = (...states) => results.some((r) => states.includes(r.state));
    const said = (tone, title, text) => ({ tone, title, text: [text, counts && `${counts}.`, note].filter(Boolean).join(' ') });
    if (end.kind === 'refused') return said('is-bad', 'The capture did not start', end.reason);
    if (end.kind === 'aborted') return said('is-bad', 'The capture had to stop', end.reason);
    if (end.kind === 'stopped') return said('', 'Capture stopped', `${end.reason} What was saved stays saved.`.trim());
    if (any('failed', 'partial')) return said('is-warn', 'Capture finished with problems', '');
    if (any('saved', 'unpainted')) return said(note || any('unpainted') ? 'is-warn' : 'is-ok', 'Maps captured', '');
    return said('', 'Nothing was captured', 'No map of the list can be played now.');
  }

  // ---- the dialog ----

  const STEP_TEXT = { load: 'Loading the map', image: 'Aligning the camera and saving the image', ground: 'Capturing the ground zones', cliff: 'Capturing the cliff zones', probe: 'Checking the ground point by point' };
  const PROBE_LABEL = 'Point by point when the game does not paint it';
  // The keys that stop a run are pressed more than once, and the last one arrives when the Lab is already in front.
  const KEY_PAUSE_MS = 1500;

  // dialog: the empty <section role="dialog" aria-labelledby="mapTourTitle">; whoever creates this shows and hides it.
  // options { host() -> window.ahk, doc() -> { text, path } of the open strategy (its movement counts too), readZones, storeZones, loadZones
  //           and probe (see runTour),
  //           onEnd(the elements { name, moveKey } with a new image, text), onClose() }
  function create(dialog, options) {
    const doc = dialog.ownerDocument || globalThis.document;
    const el = (tag, className, text) => {
      const node = doc.createElement(tag);
      if (className) node.className = className;
      if (text !== undefined) node.textContent = text;
      return node;
    };
    const attrs = (node, values) => {
      for (const [key, value] of Object.entries(values)) node.setAttribute(key, value);
      return node;
    };
    const tree = (node, ...children) => {
      node.append(...children);
      return node;
    };
    const button = (className, text, onClick) => {
      const node = attrs(el('button', className, text), { type: 'button' });
      node.addEventListener('click', onClick);
      return node;
    };
    const input = (type, onChange, values = {}) => {
      const node = attrs(el('input'), { type, ...values });
      if (onChange) node.addEventListener('change', onChange);
      return node;
    };
    const notice = (tone, role) => {
      const node = el('div', `notice ${tone}`.trim());
      if (role) node.setAttribute('role', role);
      const title = el('span', 'notice-title');
      const text = el('span');
      const body = tree(el('span', 'notice-body'), title, text);
      node.append(body);
      return { node, body, title, text };
    };

    let phase = 'setup';
    let maps = [];
    let keys = [];
    let listed = false;
    let problem = ''; // what keeps every run from starting
    let token = 0;
    let scope = 'missing';
    let chosen = new Set();
    let groups = [];
    let results = new Map();
    let last = { end: { kind: 'done', reason: '' }, note: '' };
    let filter = 'all';
    let stopping = false;
    let endedAt = 0;
    let known = { seen: [], loaded: '' }; // what the runs before loaded: the maps that are unlocked, and the one that is loaded now

    // ---- head and foot ----
    const title = attrs(el('h2', '', 'Capture maps'), { id: 'mapTourTitle', tabindex: '-1' });
    const closeX = attrs(button('win-btn win-close', '', () => requestClose()), { title: 'Close', 'aria-label': 'Close' });
    const meta = attrs(el('p', 'mt-meta'), { id: 'mapTourMeta' });
    const cancelBtn = button('btn', 'Cancel', () => requestClose());
    const startBtn = attrs(button('btn primary', 'Start capture', () => start()), { 'aria-describedby': 'mapTourMeta' });
    const stopBtn = button('btn danger', 'Stop capture', () => stop());
    const backBtn = button('btn', 'Back to setup', () => open());
    const againBtn = button('btn', '', () => go(againOf([...results.values()])));
    const doneBtn = button('btn primary', 'Close', () => requestClose());
    const live = attrs(el('div', 'sr-only'), { 'aria-live': 'polite', 'aria-atomic': 'true' });

    // ---- setup ----
    const trouble = notice('is-bad', 'alert');
    const reloadBtn = button('btn', 'Try again', () => load());
    trouble.node.append(reloadBtn);

    const before = notice('');
    before.title.textContent = 'Before you start';
    const keyLine = el('li');
    before.text.remove();
    before.body.append(tree(
      el('ol', 'mt-steps'),
      el('li', '', 'Enter Sandbox, open its panel with the C key and choose a mode in Gamemodes.'),
      el('li', '', 'Open the Maps tab once, then close the panel.'),
      el('li', '', 'Once it starts, do not touch the mouse or the keyboard: the Lab uses them in Roblox.'),
      keyLine,
    ));

    const zone = {};
    const zoneRow = (plane, label, slot) => {
      const box = input('checkbox', () => {
        if (scope === 'missing') chosen = new Set(namesOf(maps, scope, slots()));
        paint();
      });
      const pick = attrs(el('select'), { 'aria-label': `Loadout slot of the ${plane} tower` });
      for (let n = 1; n <= 5; n += 1) {
        const option = el('option', '', String(n));
        option.value = String(n);
        pick.append(option);
      }
      pick.value = slot;
      pick.addEventListener('change', () => paint());
      zone[plane] = { box, pick };
      return tree(el('div', 'mt-opt'), tree(el('label', 'mt-check'), box, el('span', '', label)), tree(el('span', 'mt-slot'), attrs(el('span', 'tb-key', 'Slot'), { 'aria-hidden': 'true' }), pick));
    };
    const imageBox = input('checkbox');
    imageBox.checked = true;
    imageBox.disabled = true;
    // Under the ground: the game does not paint it on some maps, and then it is asked for point by point.
    const probeBox = input('checkbox', () => paint());
    probeBox.checked = true;
    const clash = notice('is-warn', 'alert');
    const slotNote = el('p', 'mt-note', 'For the zones, have a ground tower and a cliff tower in those slots of your loadout.');
    const probeCost = attrs(el('span', 'mt-note', 'About 6 min per map · no clicks'), { id: 'mapTourProbeCost' });
    probeBox.setAttribute('aria-describedby', 'mapTourProbeCost');
    const subRow = tree(el('div', 'mt-opt is-sub'), tree(el('label', 'mt-check'), probeBox, el('span', '', PROBE_LABEL)), probeCost);
    // The host may not offer the probe. The row is left out as well as hidden: .mt-opt.is-sub sets its display, which a [hidden] would not beat.
    subRow.hidden = !options.probe;
    const what = tree(
      el('fieldset', 'mt-what'),
      el('legend', 'tb-key', 'What to capture'),
      tree(el('div', 'mt-opt'), tree(el('label', 'mt-check'), imageBox, el('span', '', 'Map image')), el('span', 'mt-note', 'Always')),
      zoneRow('ground', 'Ground zones', '1'),
      ...(options.probe ? [subRow] : []),
      zoneRow('cliff', 'Cliff zones', '2'),
      slotNote,
      clash.node,
    );

    const scopes = [['missing', 'Maps without captures'], ['all', 'All maps'], ['custom', 'Choose maps']].map(([id, label]) => {
      const radio = input('radio', () => setScope(id), { name: 'mapTourScope', value: id });
      return { id, radio, node: tree(el('label', 'mt-check'), radio, el('span', '', label)) };
    });
    const scopeNote = el('p', 'mt-note');
    const search = attrs(input('search'), { placeholder: 'Search maps…', 'aria-label': 'Search maps', autocomplete: 'off' });
    search.addEventListener('input', () => paint());
    const showing = attrs(el('select'), { 'aria-label': 'Maps shown in the list' });
    for (const [value, label] of [['all', 'Show all'], ['missing', 'Without captures'], ['complete', 'With captures']]) {
      const option = el('option', '', label);
      option.value = value;
      showing.append(option);
    }
    showing.value = 'all';
    showing.addEventListener('change', () => paint());
    const allBtn = attrs(button('btn quiet', 'Select all', () => choose(shownMaps(), true)), { title: 'Select every map shown in the list' });
    const noneBtn = attrs(button('btn quiet', 'Clear', () => choose(shownMaps(), false)), { title: 'Clear every map shown in the list' });
    const empty = el('p', 'mt-empty');
    const groupList = el('div', 'mt-groups');
    const setup = tree(
      el('div', 'mt-setup'),
      trouble.node,
      tree(el('div', 'mt-config'), before.node, what),
      tree(
        el('div', 'mt-maps'),
        tree(el('fieldset', 'mt-scope'), el('legend', 'tb-key', 'Maps to capture'), ...scopes.map((s) => s.node)),
        scopeNote,
        tree(el('div', 'mt-tools'), search, showing, allBtn, noneBtn),
        tree(attrs(el('div', 'mt-list'), { role: 'group', 'aria-label': 'Maps' }), empty, groupList),
      ),
    );

    // ---- running ----
    const stepText = el('span');
    const mapText = el('p', 'mt-map');
    const bar = attrs(el('progress', 'mt-bar'), { 'aria-label': 'Maps done' });
    const place = el('span');
    const tally = el('span');
    // The second bar, only while the ground is checked point by point. The time left is read from the clock when a batch comes back:
    // the page is covered by Roblox, and a timer would not run.
    const probeMeter = attrs(el('progress', 'mt-bar'), { 'aria-label': 'Checking the ground' });
    const probeText = el('span', 'mt-note');
    const probeRow = tree(el('div', 'mt-probe'), probeMeter, probeText);
    let probeSince = 0;
    const probeShow = (done) => {
      probeMeter.max = 1;
      probeMeter.value = done;
      const left = done >= 0.02 && done < 1 ? Math.max(1, Math.round(((Date.now() - probeSince) * (1 - done)) / done / 60000)) : 0;
      probeText.textContent = `${Math.round(done * 100)}%${left ? ` · about ${left} min left` : ''}`;
      probeMeter.setAttribute('aria-valuetext', probeText.textContent);
    };
    probeRow.hidden = true;
    const hands = notice('is-warn');
    hands.title.textContent = 'Do not touch the mouse or the keyboard';
    const running = tree(
      el('div', 'mt-run'),
      tree(el('p', 'mt-step'), attrs(el('span', 'spinner'), { 'aria-hidden': 'true' }), stepText),
      mapText,
      bar,
      probeRow,
      tree(el('div', 'mt-figures'), place, tally),
      hands.node,
    );

    // ---- summary ----
    const outcome = notice('');
    outcome.node.setAttribute('tabindex', '-1');
    const filterBtns = FILTERS.map((f) => ({ ...f, node: button('seg-btn', '', () => {
      filter = f.id;
      paintSummary();
    }) }));
    const resultList = el('ul', 'mt-results');
    const summary = tree(
      el('div', 'mt-summary'),
      outcome.node,
      tree(attrs(el('div', 'seg mt-filters'), { role: 'group', 'aria-label': 'Results shown' }), ...filterBtns.map((f) => f.node)),
      tree(attrs(el('div', 'mt-list'), { role: 'region', 'aria-label': 'Results', tabindex: '0' }), resultList),
    );

    dialog.replaceChildren(
      tree(el('header', 'dialog-head'), title, closeX),
      tree(el('div', 'dialog-body mt-body'), setup, running, summary),
      tree(el('footer', 'mt-foot'), meta, tree(el('div', 'mt-actions'), cancelBtn, startBtn, stopBtn, backBtn, againBtn, doneBtn)),
      live,
    );

    // Whether this run asks for the ground point by point: the option, with the ground zones.
    const probing = () => Boolean(options.probe) && zone.ground.box.checked && probeBox.checked;

    function slots() {
      return Object.fromEntries(PLANES.filter((plane) => zone[plane].box.checked).map((plane) => [plane, Number(zone[plane].pick.value)]));
    }

    function setPhase(next, focusOn) {
      phase = next;
      setup.hidden = next !== 'setup';
      running.hidden = next !== 'running';
      summary.hidden = next !== 'summary';
      cancelBtn.hidden = startBtn.hidden = next !== 'setup';
      stopBtn.hidden = next !== 'running';
      backBtn.hidden = doneBtn.hidden = next !== 'summary';
      againBtn.hidden = true;
      closeX.disabled = next === 'running';
      if (next !== 'setup') meta.textContent = '';
      if (focusOn) focusOn.focus();
    }

    // "Press <kbd> or <kbd> to stop.", with the keys that the host says.
    function keyText(node, after, without) {
      if (!keys.length) {
        node.replaceChildren(without);
        return;
      }
      const parts = keys.flatMap((key, i) => [i ? ' or ' : 'Press ', el('kbd', 'mt-key', key)]);
      node.replaceChildren(...parts, after);
    }

    // ---- setup: the list ----
    async function load() {
      const turn = ++token;
      listed = false;
      problem = '';
      maps = [];
      chosen = new Set();
      scope = 'missing';
      search.value = '';
      showing.value = 'all';
      buildList();
      say(trouble, '', '');
      paint();
      const open = (options.doc && options.doc()) || {};
      const answer = await askHost(options.host(), 'SandboxTourList', [String(open.text || ''), String(open.path || '')]);
      if (turn !== token) return;
      if (!answer.ok) {
        say(trouble, 'The list of maps could not be read', sentence(answer.reason || answer.code));
        reloadBtn.hidden = false;
        paint();
        return;
      }
      const list = readList(answer);
      listed = true;
      maps = list.maps;
      problem = list.problem;
      if (list.stopKeys.length) keys = list.stopKeys;
      if (problem) {
        say(trouble, 'The maps cannot be captured yet', sentence(problem));
        reloadBtn.hidden = false;
      }
      chosen = new Set(namesOf(maps, scope, slots()));
      buildList();
      paint();
    }

    function say(target, heading, text) {
      target.title.textContent = heading;
      target.text.textContent = text;
      target.node.hidden = !heading && !text;
      if (target === trouble) reloadBtn.hidden = true;
    }

    // The name of an element, with the discreet line of its walk and the strategies that use it when it has one.
    function labelOf(item, nameClass = 'mt-name') {
      const line = walkLine(item, maps.filter((m) => m.name === item.name).length > 1);
      const walk = line && attrs(el('span', 'mt-walk', line.text), { title: line.title });
      return tree(el('span', 'mt-id'), el('span', nameClass, item.name), ...(walk ? [walk] : []));
    }

    function tagOf(map, part) {
      const full = `${part.label}: ${map[part.key] ? 'saved' : 'not saved'}`;
      const node = attrs(el('span', `badge mt-tag${map[part.key] ? ' ok' : ''}`), { title: full });
      return tree(node, attrs(el('span', '', part.tag), { 'aria-hidden': 'true' }), el('span', 'sr-only', full));
    }

    function buildList() {
      const rank = (name) => (DIFFICULTIES.includes(name) ? DIFFICULTIES.indexOf(name) : DIFFICULTIES.length);
      const open = maps.filter((m) => !m.blocked && !m.pass);
      const names = [...new Set(open.map((m) => m.difficulty))].sort((a, b) => rank(a) - rank(b) || a.localeCompare(b));
      const sections = names.map((name) => [name, open.filter((m) => m.difficulty === name)]);
      const passed = maps.filter((m) => !m.blocked && m.pass);
      if (passed.length) sections.push([PASS_GROUP, passed]);
      const blocked = maps.filter((m) => m.blocked);
      if (blocked.length) sections.push(['Not supported', blocked]);
      groups = sections.map(([name, items], g) => {
        const locked = items[0].blocked;
        const folded = locked || items[0].pass;
        const list = attrs(el('ul', 'mt-rows'), { id: `mapTourGroup${g}` });
        const rows = items.map((map, i) => {
          if (locked) {
            const node = tree(el('li', 'mt-row is-off'), el('span', 'mt-name', map.name), el('span', 'mt-detail', sentence(map.reason)));
            list.append(node);
            return { map, node, box: null };
          }
          const id = `mapTourHas${g}-${i}`;
          const box = input('checkbox', () => choose([map], box.checked), { 'aria-describedby': id });
          const node = tree(
            el('li', 'mt-row'),
            tree(el('label', 'mt-pick'), box, labelOf(map)),
            tree(attrs(el('span', 'mt-tags'), { id }), ...PARTS.map((part) => tagOf(map, part))),
          );
          list.append(node);
          return { map, node, box };
        });
        const count = el('span', 'mt-count');
        let unfolded = !folded;
        const fold = attrs(button('mt-fold', '', () => {
          unfolded = fold.getAttribute('aria-expanded') !== 'true';
          showFold();
        }), { 'aria-controls': `mapTourGroup${g}` });
        // A search opens the folded groups: otherwise what it finds there would be hidden.
        const showFold = () => {
          const on = unfolded || Boolean(search.value.trim());
          fold.setAttribute('aria-expanded', String(on));
          list.hidden = !on;
        };
        showFold();
        fold.append(el('span', 'mt-group-name', name), count);
        const all = locked ? null : input('checkbox', () => choose(rows.filter((r) => !r.node.hidden).map((r) => r.map), all.checked), { 'aria-label': `All ${name} maps` });
        const head = el('div', 'mt-group-head');
        head.append(...(all ? [tree(el('label', 'mt-group-box'), all)] : []), tree(el('h3', 'mt-group-title'), fold));
        const node = tree(el('section', 'mt-group'), head, list);
        return { node, rows, count, all, showFold };
      });
      groupList.replaceChildren(...groups.map((g) => g.node));
    }

    function shownMaps() {
      return groups.flatMap((g) => g.rows).filter((r) => r.box && !r.node.hidden).map((r) => r.map);
    }

    function setScope(next) {
      scope = next;
      if (scope !== 'custom') chosen = new Set(namesOf(maps, scope, slots()));
      paint();
    }

    function choose(items, on) {
      scope = 'custom';
      for (const map of items) {
        if (on) chosen.add(map.id);
        else chosen.delete(map.id);
      }
      paint();
    }

    function paint() {
      const wanted = slots();
      const needle = search.value.trim().toLowerCase();
      let seen = 0;
      for (const group of groups) {
        for (const r of group.rows) {
          const fits = showing.value === 'all' || (!r.map.blocked && isMissing(r.map, wanted) === (showing.value === 'missing'));
          r.node.hidden = !fits || !`${r.map.name} ${r.map.strats.join(' ')}`.toLowerCase().includes(needle);
          if (r.box) r.box.checked = chosen.has(r.map.id);
        }
        const shown = group.rows.filter((r) => !r.node.hidden);
        const picked = shown.filter((r) => chosen.has(r.map.id)).length;
        group.node.hidden = !shown.length;
        group.showFold();
        seen += shown.length;
        group.count.textContent = group.all ? `${picked} of ${shown.length}` : String(shown.length);
        if (group.all) {
          group.all.checked = picked > 0 && picked === shown.length;
          group.all.indeterminate = picked > 0 && picked < shown.length;
        }
      }
      empty.hidden = seen > 0;
      empty.textContent = listed ? 'No maps match.' : trouble.node.hidden ? 'Reading the maps…' : '';
      for (const s of scopes) s.radio.checked = s.id === scope;
      scopeNote.textContent = {
        missing: 'The ones that miss something ticked in “What to capture”. Community maps (Sandbox Plus+) are left out.',
        all: 'The images and zones you already have are replaced by the new ones. Community maps (Sandbox Plus+) are left out.',
        custom: 'Tick them in the list. What a map already has is replaced.',
      }[scope];
      for (const plane of PLANES) zone[plane].pick.disabled = !zone[plane].box.checked;
      probeBox.disabled = !zone.ground.box.checked;
      subRow.classList.toggle('is-idle', probeBox.disabled);
      keyText(keyLine, ' to stop it at any moment.', 'The keys that stop it are shown here when it starts.');
      const clashing = sameSlot(wanted);
      if (clash.text.textContent !== clashing) say(clash, '', clashing);
      // One of the two: in the smallest window both do not fit.
      clash.node.hidden = !clashing;
      slotNote.hidden = Boolean(clashing);
      const why = whyNot({ count: chosen.size, scope, slots: wanted });
      startBtn.disabled = !listed || Boolean(problem) || Boolean(why);
      if (phase === 'setup') meta.textContent = !listed || problem ? '' : clashing ? 'Change the slots to start.' : why || estimateText(chosen.size, Object.keys(wanted).length, maps.filter((m) => chosen.has(m.id)).reduce((sum, m) => sum + m.walk, 0), probing(), Boolean(wanted.ground));
    }

    // ---- the run ----
    function start() {
      if (phase !== 'setup' || startBtn.disabled) return;
      results = new Map();
      go(maps.filter((m) => chosen.has(m.id)).map((m) => m.id));
    }

    // ids: the elements (map and movement) to capture, as the list names them.
    async function go(ids) {
      const items = ids.map((id) => maps.find((m) => m.id === id)).filter(Boolean);
      if (phase === 'running' || !items.length) return;
      const from = phase;
      const now = new Map(); // the results of this run, for the figures
      stopping = false;
      stopBtn.disabled = false;
      stopBtn.textContent = 'Stop capture';
      say(trouble, '', '');
      const figures = () => {
        bar.max = items.length;
        bar.value = now.size;
        place.textContent = `Map ${Math.min(now.size + 1, items.length)} of ${items.length}`;
        tally.textContent = countsOf([...now.values()]);
      };
      const handsText = () => keyText(hands.text, ' to stop. The Lab comes back when it ends.', 'The Lab comes back when it ends.');
      stepText.textContent = 'Starting';
      mapText.textContent = '';
      probeRow.hidden = true;
      figures();
      handsText();
      setPhase('running', stopBtn);
      live.textContent = `Capturing ${plural(items.length, 'map')}.`;
      const report = await runTour({
        host: options.host(),
        items,
        pass: maps.filter((m) => m.pass).map((m) => m.name),
        bridges: [...new Set(maps.filter((m) => m.image && !m.pass && !m.blocked).map((m) => m.name))],
        seen: known.seen,
        loaded: known.loaded,
        slots: slots(),
        readZones: options.readZones,
        storeZones: options.storeZones,
        loadZones: options.loadZones,
        probe: probing() ? options.probe : undefined,
        stopped: () => stopping,
        onBegin: (answer) => {
          const said = readKeys(answer);
          if (said.length) keys = said;
          handsText();
        },
        onStep: (step, name, item, other) => {
          probeRow.hidden = step !== 'probe';
          if (step === 'probe') {
            probeSince = Date.now();
            probeShow(0);
          }
          if (!stopping) stepText.textContent = step === 'bridge' ? `Loading ${other} first, so that this map loads again` : STEP_TEXT[step];
          const walk = item && moveText(item);
          mapText.textContent = walk ? `${name} · ${walk.toLowerCase()}` : name;
        },
        onProbe: (done) => probeShow(Math.min(1, Math.max(0, Number(done) || 0))),
        onResult: (result, done, total) => {
          now.set(idOf(result), result);
          figures();
          live.textContent = `Map ${done} of ${total}: ${result.name}, ${STATES[result.state].label.toLowerCase()}.`;
        },
      });
      probeRow.hidden = true;
      endedAt = Date.now();
      known = { seen: report.seen, loaded: report.loaded };
      if (report.end.kind === 'refused' && from === 'setup') {
        setPhase('setup', startBtn);
        say(trouble, 'The capture did not start', [report.end.reason, report.note].filter(Boolean).join(' '));
        paint();
        return;
      }
      for (const result of report.results) results.set(idOf(result), result);
      last = report;
      filter = 'all';
      const said = paintSummary();
      setPhase('summary', outcome.node);
      paintAgain();
      const fresh = report.results.filter((r) => r.image).map((r) => ({ name: r.name, moveKey: r.moveKey }));
      if (options.onEnd) options.onEnd(fresh, `${said.title}. ${said.text}`);
    }

    function stop() {
      if (phase !== 'running' || stopping) return;
      stopping = true;
      stopBtn.disabled = true;
      stopBtn.textContent = 'Stopping…';
      stepText.textContent = 'Stopping';
      // The step that is running answers "cancelled"; if this call fails, the run ends after it all the same.
      askHost(options.host(), 'SandboxTourStop', []);
    }

    // ---- the summary ----
    function paintSummary() {
      const all = [...results.values()];
      const said = summaryOf(all, last.end, last.note);
      outcome.node.className = `notice ${said.tone}`.trim();
      outcome.title.textContent = said.title;
      outcome.text.textContent = said.text;
      const states = Object.keys(STATES);
      const order = [...all].sort((a, b) => states.indexOf(a.state) - states.indexOf(b.state));
      for (const f of filterBtns) {
        const count = all.filter((r) => f.states.includes(r.state)).length;
        f.node.textContent = `${f.label} (${count})`;
        f.node.hidden = !count;
        f.node.classList.toggle('is-on', f.id === filter);
        f.node.setAttribute('aria-pressed', String(f.id === filter));
      }
      const wanted = FILTERS.find((f) => f.id === filter).states;
      resultList.replaceChildren(...order.filter((r) => wanted.includes(r.state)).map((r) => tree(
        el('li', 'mt-result'),
        labelOf(maps.find((m) => m.id === idOf(r)) || { ...r, strats: [] }),
        el('span', 'mt-detail', detailOf(r)),
        el('span', `badge ${STATES[r.state].tone}`.trim(), STATES[r.state].label),
      )));
      return said;
    }

    function paintAgain() {
      const all = [...results.values()];
      const count = againOf(all).length;
      againBtn.hidden = !count;
      againBtn.textContent = `${all.some((r) => r.state === 'notrun') ? 'Run the rest' : 'Retry failed'} (${count})`;
    }

    // ---- open and close ----
    function open() {
      if (phase === 'running') return;
      // Between runs the user may have played: the unlocked maps are still known, the loaded one is not.
      known = { seen: known.seen, loaded: '' };
      setPhase('setup', title);
      load();
    }

    // key: it was asked for with the keyboard.
    function requestClose({ key = false } = {}) {
      if (phase === 'running' || (key && phase === 'summary' && Date.now() - endedAt < KEY_PAUSE_MS)) return;
      token += 1;
      options.onClose();
    }

    setPhase('setup');
    return { open, requestClose, running: () => phase === 'running', phase: () => phase };
  }

  return { create, runTour, readList, namesOf, whyNot, estimateText, sameZone, detailOf, summaryOf, againOf };
});
