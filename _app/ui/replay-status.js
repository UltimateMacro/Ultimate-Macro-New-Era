(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.ReplayStatus = api;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  'use strict';

  // Pure decision logic for the Sandbox replay status: which states end the polling, what to tell the user and
  // when to give up on a host that stopped answering. No DOM and no host calls, so node can test it.

  // `crashed` is deduced by the host (runner process gone while the state file is not terminal); the others are
  // written by the runner itself.
  const TERMINAL_STATES = Object.freeze(['success', 'partial', 'failed', 'cancelled', 'refused', 'crashed']);
  const SILENCE_LIMIT_MS = 20000;
  const MAX_MESSAGE = 240;

  const REASON_TEXT = Object.freeze({
    handler_registry_invalid: 'the replay handler registry is invalid',
    no_arguments: 'no strategy file was passed to the runner',
    strat_not_found: 'the replay strategy file was not found',
    parse_failed: 'the replay strategy could not be read',
    no_spawn_steps: 'the strategy has no SpawnTower steps',
    invalid_slot: 'a SpawnTower step uses a slot outside 1-5',
    contract_unverified: 'the installed macro camera/coordinate contract could not be verified',
    unknown_profile: 'the installed macro camera is not one this Lab knows how to drive',
    respawn_needed: 'your character already walked another way: respawn it, press "I respawned" and run again',
    map_blocked: 'this map has no camera handler (camera blocked), so it cannot be captured or replayed',
    move_too_long: 'the initial movement is longer than the safe limit; nothing was sent',
    camera_failed: 'the camera could not be aligned',
    walk_unconfirmed: 'the character did not end up where the macro expects it after its walk (the picture of the map was not found); respawn it and run again',
    client_unusable: 'the Roblox client size is not usable',
    coord_mode: 'the coordinate mode is not Client; nothing was sent',
    focus_recovered: 'another window was in front of Roblox for a moment, so what was being done then is not trusted; anything held down was released',
    session_locked: 'the old camera session file could not be removed, so nothing was sent',
    no_roblox: 'Roblox was not found; enter Sandbox first',
    invalid_client_rect: 'the Roblox client rectangle is not usable',
    no_dialogs_mode: 'the runner was started in no-dialogs (test) mode',
    roblox_not_active: 'Roblox lost focus and could not be brought back',
    roblox_closed: 'the Roblox window was closed',
    user_declined: 'the confirmation was declined',
    user_escape: 'stopped with Esc or F2',
    runner_exited: 'the runner closed before finishing',
    replaced: 'another replay was launched and replaced this one',
    steps_skipped: 'some lines were not run by the replay (see the skipped list)',
    commands_failed: 'one or more supported commands failed',
    launch_timeout: 'the runner did not reach its confirmation window in time and was stopped',
    confirmation_timeout: 'the confirmation window was not answered in time and the replay was cancelled',
    runner_stopped_by_host: 'the previous runner did not stop in time and was ended by the editor',
    window_closed: 'the runner was closed because the replay was stopped or launched again',
    session_ending: 'Windows was shutting down or signing out',
    runtime_error: 'the runner stopped on an unexpected error (see the replay log)',
    launch_failed: 'the runner could not be started',
    interrupted: 'the run ended while this step was in progress',

    // Lines of the strategy the runner could not use.
    replay_could_not_read_arguments: 'the replay could not read the values of this line',
    metadata_marks_action_unsupported: 'the replay does not support this action in Sandbox',
    missing_required_arguments: 'this line is missing a value it needs',
    invalid_spatial_coordinates: 'the coordinates of this line are not valid',
    invalid_wait_argument: 'the wait time of this line is not valid',
    invalid_path: 'the upgrade path of this line is not valid',
    path_level_conflicts_with_macro: 'the macro would buy another upgrade path with the pathLevel of this line',
    path_policy_qa_required: 'the replay does not know which upgrade key this tower needs at this level',
    registered_handler_missing: 'the replay has no code to run this action',
    handler_error: 'the action stopped on an unexpected error',

    // Placing and upgrading.
    retry_exhausted: 'no attempt to place the tower worked',
    unconfirmed: 'the game never confirmed that the tower was placed',
    tower_panel_stuck: 'a tower panel stayed open and could not be closed',
    tower_panel_closed: 'the tower panel closed before the upgrade',
    tower_not_placed: 'that tower is not placed',
    upgrade_panel_not_stable: 'the tower panel did not stay open',
    upgrade_button_not_found: 'the upgrade button was not found in the tower panel',
    upgrade_not_affordable: 'there was not enough cash for the upgrade in time',
    upgrade_hotkey_missing: 'the upgrade key of the macro is not set',

    // Keys and clicks.
    click_outside_client: 'the click falls outside the Roblox window',
    invalid_key: 'the key of this line is not one the replay can send',
    hold_too_long: 'the key is held longer than the safe limit; nothing was sent',

    // Abilities that act on the map.
    source_tower_not_placed: 'the tower that does the action is not placed',
    source_or_target_not_placed: 'the tower that does the action, or the one it moves, is not placed',
    source_does_not_match_registered_provider: 'the tower of this line is not of the type that has this ability',
    source_not_top_path_level_5: 'the Enforcer is not at level 5 of the top path',
    registered_provider_not_placed: 'no placed tower has this ability',
    explicit_provider_not_eligible: 'the tower of this line cannot use this ability yet',
    ambiguous_visual_provider: 'several placed towers have this ability and the game icon does not say which one is used',
    clone_target_not_placed: 'the tower to clone is not placed',
    hacker_cannot_clone_hacker: 'a Hacker cannot clone another Hacker',
    ability_stack_not_available: 'the ability icons were not on screen',
    ability_icon_not_ready: 'the ability icon was not ready',
    ability_icon_click_failed: 'the ability icon did not react to the click',
    ready_icon_not_found: 'the ability icon was not found ready',
    ready_icon_click_failed: 'the ability icon did not react to the click',
    ready_icon_state_unchanged: 'the ability icon did not change after it was used',
    hologram_ready_icon_not_found: 'the Hologram icon was not found ready',
    hologram_ready_icon_click_failed: 'the Hologram icon did not react to the click',
    hologram_cooldown: 'Hologram was still on cooldown',
    reposition_ready_icon_not_found: 'the Reposition icon was not found ready',
    reposition_ready_icon_click_failed: 'the Reposition icon did not react to the click',
    reposition_cooldown: 'Reposition was still on cooldown',
    pursuit_patrol_cooldown_or_ready_icon_not_found: 'the Patrol icon was not found ready, or it was still on cooldown',
    pursuit_patrol_ready_icon_click_failed: 'the Patrol icon did not react to the click',
    ability_mode_not_entered: 'the game did not enter the mode to pick a place',
    mode_transition_not_observed: 'the screen did not change after the ability was used',
    ordinary_tower_panel_opened: 'the click opened the panel of a tower instead of using the ability',
    tracked_target_not_confirmed: 'the target tower could not be found on screen',
    cannot_be_moved_there: 'the game said that the tower cannot be moved there',
    cannot_place_here: 'the game said that nothing can be placed there',
    rejection_not_cleared: 'an earlier message of the game ("cannot place" or "stunned") stayed on screen',
    destination_rejected: 'the game rejected the destination and the points next to it',
    destination_not_confirmed: 'the game did not show that the destination was accepted',
    positive_contract_not_satisfied: 'nothing on screen proved that the action worked',

    // UseAbility.
    ability_tower_not_placed: 'no tower with this ability is placed',
    ability_level_too_low: 'the tower has not reached the level this ability needs',
    ability_wrong_path: 'the tower was upgraded on the other path',
    ability_key_not_set: 'the key of this ability is not set in the macro',
    ability_key_not_usable: 'the key set for this ability is not one the replay can send',
    ability_point_outside_client: 'the point of the ability falls outside the Roblox window',
    ability_stunned: 'the tower was stunned',
    ability_too_much_movement: 'too much was moving around the point to see the mode to pick a place, so the key was not pressed',
    screen_not_read: 'the screen could not be read to see the mode to pick a place, so nothing was clicked',
    key_sent_not_verified: 'the key was sent; the game shows nothing that proves it worked',
  });

  function isTerminal(state) {
    return TERMINAL_STATES.includes(String(state ?? ''));
  }

  function oneLine(text) {
    const clean = String(text ?? '').replace(/[\r\n\t]+/g, ' ').replace(/\s{2,}/g, ' ').trim();
    return clean.length > MAX_MESSAGE ? clean.slice(0, MAX_MESSAGE - 3) + '...' : clean;
  }

  function plural(n, word) {
    return `${n} ${word}${n === 1 ? '' : 's'}`;
  }

  function detail(payload, fallback) {
    const message = oneLine(payload && payload.message);
    if (message) return message;
    const reason = oneLine(payload && payload.reason);
    if (!reason) return fallback;
    // A code this interface does not know is shown as it is, so it can be searched for in the log.
    return Object.hasOwn(REASON_TEXT, reason.split(':')[0]) ? reasonText(reason) : reason;
  }

  // The text of a reason. Some carry details after a colon ("ability_wrong_path:Ace Pilot:needs_top"), and a reason that was
  // a sentence arrives with underscores for spaces.
  function reasonText(value) {
    const reason = oneLine(value);
    if (Object.hasOwn(REASON_TEXT, reason)) return REASON_TEXT[reason];
    const at = reason.indexOf(':');
    const code = at > 0 ? reason.slice(0, at) : '';
    if (!Object.hasOwn(REASON_TEXT, code)) return reason.replace(/_/g, ' ');
    const details = reason.slice(at + 1).replace(/:(?=\S)/g, ', ').replace(/_/g, ' ').trim();
    return details ? `${REASON_TEXT[code]} (${details})` : REASON_TEXT[code];
  }

  // ctx: counts the UI knows about the open strategy ({ upgraded, failedPlacements, failedActions }).
  function describe(payload, ctx) {
    const state = String((payload && payload.state) || '');
    const c = ctx || {};
    const terminal = isTerminal(state);
    let severity = 'info';
    let message;
    switch (state) {
      case 'success':
        severity = 'success';
        message = `Sandbox replay SUCCESS • ${plural(c.upgraded || 0, 'tower')} upgraded; all supported actions passed.`;
        break;
      case 'partial': {
        severity = 'warn';
        const skipped = Array.isArray(payload && payload.skipped) ? payload.skipped : [];
        const notReplayed = skipped.filter((item) => item.class === 'macro_only').length;
        const ignored = skipped.filter((item) => item.class === 'ignored_by_macro').length;
        const omissions = `${plural(skipped.length, 'line')} skipped (${notReplayed} not replayed in Sandbox, ${ignored} ignored by the macro)`;
        if (payload && payload.reason === 'steps_skipped') {
          // Everything it could run passed; the lines it left out are the whole story.
          message = `Sandbox replay PARTIAL (lines skipped) • ${omissions}; see “Skipped in the last replay” in Steps.`;
        } else {
          const placements = Number.isFinite(c.failedPlacements) ? c.failedPlacements : (Array.isArray(payload && payload.failed) ? payload.failed.length : 0);
          const actions = Number.isFinite(c.failedActions)
            ? c.failedActions
            : (Array.isArray(payload && payload.actions) ? payload.actions.filter((item) => item && item.status === 'failed').length : 0);
          const counts = placements || actions ? ` (${placements} placement, ${actions} action)` : '';
          message = `Sandbox replay PARTIAL • one or more supported commands failed${counts}; see the replay log for details.`;
          if (skipped.length) message += ` Also ${omissions}.`;
        }
        break;
      }
      case 'failed':
        severity = 'error';
        message = `Sandbox replay FAILED • ${detail(payload, 'see the live console and the replay log for the runtime error.')}`;
        break;
      case 'refused':
        severity = 'warn';
        message = `Sandbox replay REFUSED • ${detail(payload, 'the runner refused to start.')}`;
        break;
      case 'cancelled':
        severity = 'warn';
        message = `Sandbox replay CANCELLED • ${detail(payload, 'it was stopped before finishing.')}`;
        break;
      case 'crashed':
        severity = 'error';
        message = `Sandbox replay runner stopped unexpectedly (crashed) • ${detail(payload, 'the process ended without reporting a result.')}`;
        break;
      case 'confirming':
        message = 'Replay runner is waiting for your confirmation.';
        break;
      case 'launching':
        message = 'Replay runner launched • waiting for its confirmation window.';
        break;
      default:
        message = 'Sandbox replay running…';
        break;
    }
    return { state, terminal, severity, message };
  }

  function parse(raw) {
    if (typeof raw !== 'string' || raw === '') return null;
    try {
      const value = JSON.parse(raw);
      return value && typeof value === 'object' && !Array.isArray(value) ? value : null;
    } catch {
      return null;
    }
  }

  // One tracker per launched replay. observe() takes the raw host answer and the current time in ms and returns:
  //   { action: 'continue' | 'stop', payload: <accepted status or null>, view: <describe() result, only on stop> }
  // Answers that are empty, malformed or belong to another runId are silence: they never reach the UI state, and
  // 20 s of uninterrupted silence ends the polling with an explicit message.
  function createTracker(runId, ctxProvider) {
    const wanted = String(runId ?? '');
    let silentSince = null;
    return {
      observe(raw, now) {
        const payload = parse(raw);
        const stale = payload && wanted !== '' && payload.runId !== undefined && String(payload.runId) !== wanted;
        if (!payload || stale) {
          if (silentSince === null) silentSince = now;
          if (now - silentSince >= SILENCE_LIMIT_MS) {
            return {
              action: 'stop',
              payload: null,
              view: {
                state: 'silent',
                terminal: true,
                severity: 'error',
                message: 'Sandbox replay status unavailable • the editor host is not responding; stopped checking.',
              },
            };
          }
          return { action: 'continue', payload: null };
        }
        silentSince = null;
        const view = describe(payload, typeof ctxProvider === 'function' ? ctxProvider(payload) : ctxProvider);
        return view.terminal ? { action: 'stop', payload, view } : { action: 'continue', payload, view };
      },
    };
  }

  return Object.freeze({ TERMINAL_STATES, SILENCE_LIMIT_MS, REASON_TEXT, reasonText, isTerminal, describe, createTracker });
});
