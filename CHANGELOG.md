# Ultimate Macro v1.3.3g: changes over v1.3.3d

Base: Ultimate Macro v1.3.3d with Strategy Lab. Everything below was added on top.
New features are off by default: if you already used the macro, nothing changes until you turn something on.

Manual in-game validation (developer package and source repository only) is in [docs/CHECKLIST-LOBBY.md](docs/CHECKLIST-LOBBY.md),
[docs/CHECKLIST-FEATURES.md](docs/CHECKLIST-FEATURES.md) and
[docs/CHECKLIST-STRATEGY-LAB.md](docs/CHECKLIST-STRATEGY-LAB.md).
The macro checklist passed in real matches on December 9, 2026 (105 of 105; its section 13, for 1.3.3f, and section 14, for 1.3.3g, came later).

## New in 1.3.3g (since 1.3.3f)

- The in-match retry waits (clone tower, Brawler reposition, Drop the Beat stun, DJ track "please wait") now follow the speed actually active in the match, including `Timescale=` steps and the end-of-strategy 2x boost.
- A `.strat` `Sleep(ms)` of 1000 ms or more now counts game time, so it shrinks at 1.5x and 2x. Shorter ones stay real-time UI pauses.
- With no timescale ticket active in the match, nothing changes.
- Stale notice guard: when the speed shortens a retry wait, the retry checks again that the previous on-screen notice (cannot place here, stunned, cooldown, no cash, "please wait") is gone, for at most the real time the speed saved. The total wait is never longer than before, so a notice that is still fading cannot be read as the result of the next try.
- Waits you give to commands (`CloneTower`, `ActivateRaiseTheDead`, `UseAbility`, `ActivateEnforcerVan`) follow the same rule as `Sleep(ms)`: 1000 ms or more is game time, shorter stays real time.
- The retry window of point abilities (cooldown + 10 s, up to 115 s) is game time too, so it shrinks with the speed.
- The visible abbreviation UM is now ULT everywhere it is shown, including the credit line of the main window.
- The recorder measures real time, and a recorded `Sleep` of 1000 ms or more replays as game time, so record at normal speed (1x).

## New in 1.3.3f (since the 1.3.3e test build)

### Macro
- **Wrong map notice**: at the end of a match, if the results screen shows a different map from the one the macro
  queued, the log says so and, with the currencies notice or a farming goal on, Discord adds an "Expected map" line.
  A name that is part of the expected one (Wrecked Battlefield for Wrecked Battlefield II, Crossroads for Retro
  Crossroads) does not count, since it may be a partial read. Nothing is stopped or restarted.
- **Map names in Discord**: Retro Crossroads and Wrecked Battlefield II, whose names contain another map's, are now
  named correctly in the end-of-match notice.
- **Administrator check at Start**: if Roblox runs as Administrator and the macro does not, Windows blocks the macro's
  clicks and keys. Start now warns about it and lets you cancel or start anyway. Unattended restarts only log it.
- **Hologram cooldown**: `CloneTower` only waits when the notice is about the Hologram Tower (another tower's cooldown
  no longer makes it wait).
- **Everything in English**: log lines, messages and docs.

### Strategy Lab
- **Upgrade steps**: Path is a Top / Bottom menu, and Last trunk level shows its default (4).
- **Automatic tower ID**: changing the slot of a placed tower renames an automatic ID (Electroshocker8 becomes
  Enforcer1) and its upgrades follow; one Ctrl+Z undoes it. Only IDs made of the tower's name and a number change;
  any other ID (MainDPS, for example) is kept. Pick on map remembers the last slot you used.
- **No-build zones in Issues**: a tower inside a no-build zone counts as a warning in Issues; clicking it selects the
  tower and centres the map on it.
- **Overwrite** stays red while there are unsaved changes, and its notice is shorter.
- Upgrade rows show "7/7" when the tower reaches its max level.
- Zooming out no longer leaves an empty strip next to the map.
- **Tower portraits** come from tds.wiki (the Fandom wiki is outdated): all 82 towers get their own image, Golden
  towers included. Wrong portraits synced with an older version are replaced on the next Sync.

## New features

### Main tab
- **Edit**: opens the loaded `.strat` in the editor.
- **Modifiers…**: a window to tick the strategy's modifiers; it saves into the `.strat` after making a backup copy.
- **Timescale** is now shown in Main and stays in sync with Settings.
- **Scroll Down for Map**: scrolls down the map list before looking for the chosen one.
- **Map selection for Hardcore**: picks the map in Hardcore too.
- **Restart on Loss Streak**: after N losses in a row (1-99, default 3) it closes and reopens Roblox instead of
  pressing Restart or Play Again. Off by default; in a party it only writes a line to the log.

### Settings
- **Scroll Delay**: pause between steps of the map scroll.
- **`Timescale=` steps in the `.strat`**: a strategy can change the game speed at a specific step.
- **2x after last step**: when the strategy's steps finish, it sets the match to 2x (only if the Timescale
  ticket was activated in that match).

### Discord
- **Per-event pings**, each with its own checkbox: Ping on Win, Ping on Loss, Ping on Loss Streak (with a
  configurable threshold) and a one-time notice when the Timescale tickets run out.

### Farming > Tools
- **Auto Skip**: a separate tool with Start (F3) and Stop (F4). It presses Skip only while Roblox is in the foreground and
  stops by itself if the main macro is running a strategy.

### Setup tab (new)
- **Environment checklist** (read-only): resolution, scale, taskbar, HDR, night light and the Roblox settings
  the macro needs (camera, graphics quality, FPS, full screen, UI navigation, text size).
- **Fix All…**: lists each change with its own checkbox and applies nothing without confirmation. It backs up the Roblox
  settings file before writing it and does not touch it while Roblox is open. The resolution change is unticked and asks for
  Keep/Revert for 15 s; if you do not answer, it goes back to the previous one.
- **Diagnostics**: Test Roblox Window, Test Lobby Detect and Test Tower UI. They only detect; they do not click.
- **Copy Report**: copies the status and the last log lines to the clipboard, with the webhook, VIP link, IDs and user
  paths masked.
- **Reset Config…**: shows what it deletes and what it keeps (webhook, VIP, language) and backs up `Settings.tds` first.
- **Welcome** on first launch, which only offers to open this tab.

### Credits
- **What's New** button with a summary of what was added.

## Strategy steps and maps

### New macro steps
- `PursuitPatrol`, `EnforcerReposition` and `ActivateEnforcerVan`.
- `UseAbility`: uses a tower ability with the key it has in TDS. The key in the step must be the same as the one
  in the game. Levels and cooldowns come from the wiki.

### Fixed macro steps
- `BrawlerReposition`, `ChangeTargets` and `SetDJTrack` no longer clash with automatic abilities.
- Consecutive upgrades of the same tower with different branches buy each branch where it belongs.
- No step repeats forever: it gives up, writes it to the log and the strategy continues. `UpgradeTower` after 10 minutes of
  buying nothing (it skips that tower's consecutive upgrades); `CloneTower` and `BrawlerReposition` after 10 minutes of
  retries; `ChangeTargets`, `SetDJTrack` and Drop the Beat after a fixed number of attempts.
- A misspelled target in `ChangeTargets` is logged and does not touch the tower. Names work in upper or lower case.
- A step on a tower that has not been placed yet is logged and skipped, instead of clicking in the corner.
- With Roblox minimized, the macro restores the window before working out the position. If it cannot, it does not place the tower and
  logs it, instead of clicking in the corner.
- `CloneTower`: the "no money", "stunned" and "cannot place here" notices used to be looked for in a box next to the mouse
  and only OCR read them; now they are looked for in the notice strip. "Cannot place here" is no longer mistaken for "stunned":
  after 5 attempts, moving the position slightly, it gives up instead of retrying for 10 minutes.

### Roblox chat
- With Auto Close Chat (on by default), the macro also checks whether the chat is open before each step (not before `Click`, `Send` or `Sleep`, which can be
  chained with a tower in hand) and in the lobby before pressing Ready as a party member. Only with Roblox
  in the foreground and at most once per second. If it cannot read the chat pixel, the strategy continues.

### Maps
- Added Abyssal Trench, Atlas Colosseum, Gilded Path and Summer Castle to the macro's list and to the Discord notices.

## Strategy Lab

Tested with automated tests and with a simulated interface. Inside Roblox only **Capture maps** (17 maps
saved and 54 locked) and **Capture zones** have been tested, on December 8, 2026. Everything else is still pending in the
checklist.

### Opening a strategy
- **Open** shows a list: Browse files…, a search box and the recent strategies, the ones in the same folder and the ones in
  the macro folder, with a ✓ on the open one. It asks before discarding unsaved changes. Ctrl+O still opens
  the Windows dialog.

### Editing a strategy
- **Steps**: the strategy as a list of readable steps. Add, reorder, duplicate, delete and change each step with a
  form, without writing code. Lines the Lab does not understand are kept as they are.
- **Pick on map**: the next click on the map fills in the step's position.
- **Strategy**: map, mode, loadout, modifiers and ability keys in one place.
- Changing a tower's ID updates all its steps; deleting it warns how many steps go with it.
- Undo and redo cover the list, the map and the code.

### Map
- Hacker clones, Enforcer and Brawler moves, Pursuit patrols and loose clicks drawn on the map.
- Range rings and footprints computed with the perspective of the macro's camera, including range bonus.
- **Capture zones**: saves where the game lets you build, per map and per layer (ground and cliff). It also reads what
  falls inside the range circle and warns if the tower in hand is of the other type.
- **Capture maps**: goes through the Sandbox maps and saves the image of each one and, if asked, its zones. You choose which maps;
  by default, the ones that do not have a capture yet. Locked maps are skipped, you can stop at any time and at the end it says what
  was saved and what was not.
- **Snap**: snaps the tower you drag to the others, to the zone limit and to the edge.
- **Tower catalog up to date** with tds.wiki (December 7, 2026): 82 towers, with ranges, max levels, branches and
  footprints corrected. New: Time Dilator, Pulse Trooper, Star Cannon and Golden Demoman.

### Saving and replaying
- Saving makes a backup copy, replaces the file without leaving it half written and warns if another application changed it.
- Capture and replay use the same camera alignment as the macro.
- **Replay in Sandbox** also runs clones, moves, patrols, abilities, `Click` and `Send`, says which steps it did not
  do and releases the keys if it is stopped.

### Roblox chat in the Lab
- The Lab closes the chat before Capture, calibration, replay and each map of Capture maps. In Capture zones
  it does not click, because there is a tower in hand. It respects Auto Close Chat.

### Known Strategy Lab limits
- A step written on the same line as `[Steps]` does not show in the list; it does show in Code and on the map.
- If a save is cut off (power loss), the strategy is recovered the next time the Lab is opened, not before.
- Zones saved with earlier versions have to be captured again.
- Mecha Base 6A and 6B cannot be tested in the replay.
- The replay tries up to 9 points per tower; the macro keeps trying longer.

## Stability and security

- **Safe exit**: when stopping, reloading or closing, the keys and buttons the macro had pressed are released. The
  log now goes to a rotating file (`%AppData%\Ultimate_Macro\Logs\macro.log`).
- **Roblox window by identity**: activating, measuring and closing are done on the player's exact window.
  Roblox Studio and other similarly named processes are never closed.
- **No blind clicks**: no clicks or keys are sent if Roblox is not the active window.
- **No endless loops in the lobby**: every wait has a time limit and is cancelled with F2. After 3 lobby failures in a row
  the macro stops with a notice instead of reloading forever.
- **Watchdog**: watches the pre-match phase with a limit per phase, asks for an orderly shutdown first and does not
  restart while Roblox is starting.
- **Roblox errors**: besides the "Disconnected" image, the watchdog reads Roblox dialogs with an error
  code (kicked, idle, same account on another device, join or teleport error) and restarts as it does with
  a disconnect. It only reads if those pixels belong to Roblox, requires the error code together with a dialog button
  (Leave or Reconnect) and acts after two readings in a row; chat and another window's title do not count. It recognizes the
  dialog in English and Spanish, and the reading has a time limit: the watchdog does not hang waiting for OCR.
- **Losses counted correctly**: the watchdog looks for "You Lost" before the Play Again button. If that button also shows when
  you lose, a loss could be counted as a win (in Discord and in the streak). If only Play Again is visible, without "You Lost"
  or the victory title, the loss streak is left untouched.
- **Watchdog watched**: during a match the macro checks every 15 s that the watchdog is still alive and, if not, launches it
  again. Without it the end of the match was not detected.
- **Screenshots for Discord**: only the Roblox window and only when it is in the foreground; never the desktop.
- **Secrets**: the webhook URL and the VIP link are not written to the log and do not appear in Copy Report.
- **Backups** in `%AppData%\Ultimate_Macro\Backups`, dated, keeping the 5 most recent.

## Fixes

- EquipTowers did not find the ITEMS button in windows shorter than 1080p (for example 1920x1009).
- ClickReady could fail to press with the Legacy/GDI search mode.
- Fixing a tower's position left a new `.before-placement-fix.bak` next to the `.strat` on every
  fix. Now it is a single copy per strategy and goes to the Backups folder.
- The Tools tools showed "variable never assigned" warnings when opening.
- Roblox's settings file was read wrongly if it started with a BOM.
- TryReconnect and map vetoes could repeat without a limit.
- The "already in the current rotation" notice was only read after waiting for the map change and could have gone away;
  now it is also read during the wait, and the macro votes instead of treating the lobby as failed.

## Interface

- App icon reframed and footer icons aligned.
- Uniform grid, margins and font sizes in Settings, Discord, Main, Record, Party and Credits.
- Text fields no longer show a light edge and center the text vertically.
- "Upgrade", "Bottom" and "Cancel" labels unified across the 11 languages.
- The Strategy Modifiers window uses the same style as the rest.

## Compatibility

- `Settings.tds` is shared with other variants of the macro. The new options use their own keys so they do not
  inherit values the user did not choose here.
- Roblox memory reading and an automatic updater are not included.
- Restart on Loss Streak, the reading of Roblox errors, the wrong map notice and the Administrator check are ideas from
  tds-modified-macro (IlMlN), rewritten on top of this code.

## For testers

- Automated tests (developer package and source repository only): `pwsh -NoProfile -File tests/run.ps1` (isolated logic and text contracts; they do not open the
  game).
- Pending more hours of real use: **Fix All > Apply Selected** (above all the resolution change) and
  **Reset Config**. Both make a backup before writing.
- Auto Skip does not pause while a strategy is being recorded in Record.
- Only the English look and 64-bit were checked.
- When reporting a bug: the checklist step (developer package) and the last ~40 lines of `macro.log` (or Copy Report).
