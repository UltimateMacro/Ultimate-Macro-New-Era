(() => {
  'use strict';

  const $ = (id) => document.getElementById(id);
  const StratText = window.StrategyText;
  if (!StratText) throw new Error('strat-text.js did not load.');
  const ReplayStatus = window.ReplayStatus;
  if (!ReplayStatus) throw new Error('replay-status.js did not load.');
  const MacroCoords = window.MacroCoords;
  if (!MacroCoords) throw new Error('macro-coords.js did not load.');
  const ActionMap = window.ActionMap;
  if (!ActionMap) throw new Error('action-map.js did not load.');
  const GroundGeometry = window.GroundGeometry;
  if (!GroundGeometry) throw new Error('ground-geometry.js did not load.');
  const BuildZones = window.BuildZones;
  if (!BuildZones) throw new Error('build-zones.js did not load.');
  const GroundView = window.GroundView;
  if (!GroundView) throw new Error('ground-view.js did not load.');
  const StepModel = window.StepModel;
  if (!StepModel) throw new Error('step-model.js did not load.');
  const StepList = window.StepList;
  if (!StepList) throw new Error('step-list.js did not load.');
  const AbilityKeys = window.AbilityKeys;
  if (!AbilityKeys) throw new Error('ability-keys.js did not load.');
  const Shortcuts = window.Shortcuts;
  if (!Shortcuts) throw new Error('shortcuts.js did not load.');
  const EditSession = window.EditSession;
  if (!EditSession) throw new Error('edit-session.js did not load.');

  const els = {
    titlebar: $('titlebar'),
    toolbar: $('toolbar'),
    workspace: $('workspace'),
    brandIcon: $('brandIcon'),
    brandFallback: $('brandFallback'),
    docName: $('docName'),
    docDirty: $('docDirty'),
    docMap: $('docMap'),
    winMinBtn: $('winMinBtn'),
    winMaxBtn: $('winMaxBtn'),
    winCloseBtn: $('winCloseBtn'),

    openBtn: $('openBtn'),
    openWrap: $('openWrap'),
    openMenu: $('openMenu'),
    openBrowseBtn: $('openBrowseBtn'),
    openSearch: $('openSearch'),
    openMenuList: $('openMenuList'),
    emptyOpenBtn: $('emptyOpenBtn'),
    saveCopyBtn: $('saveCopyBtn'),
    overwriteBtn: $('overwriteBtn'),
    undoBtn: $('undoBtn'),
    redoBtn: $('redoBtn'),
    modeVisualBtn: $('modeVisualBtn'),
    modeCodeBtn: $('modeCodeBtn'),
    codeView: $('codeView'),
    codeArea: $('codeArea'),
    codeGutter: $('codeGutter'),
    codeFileName: $('codeFileName'),
    codeIssue: $('codeIssue'),
    codeApplyBtn: $('codeApplyBtn'),
    codeRevertBtn: $('codeRevertBtn'),
    codeRefBtn: $('codeRefBtn'),
    codeRefSearch: $('codeRefSearch'),
    codeRefList: $('codeRefList'),
    replayStrategyBtn: $('replayStrategyBtn'),
    calibrationBtn: $('calibrationBtn'),

    mapPicker: $('mapPicker'),
    mapPickerBtn: $('mapPickerBtn'),
    mapPickerText: $('mapPickerText'),
    mapMenu: $('mapMenu'),
    mapSearch: $('mapSearch'),
    mapMenuList: $('mapMenuList'),
    importMapBtn: $('importMapBtn'),
    captureMapBtn: $('captureMapBtn'),
    respawnBtn: $('respawnBtn'),
    mapMissing: $('mapMissing'),
    mapMissingTitle: $('mapMissingTitle'),
    mapMissingBody: $('mapMissingBody'),
    mapMissingCaptureBtn: $('mapMissingCaptureBtn'),
    mapMissingImportBtn: $('mapMissingImportBtn'),
    mapMissingHideBtn: $('mapMissingHideBtn'),
    stageStrips: $('stageStrips'),
    openNotice: $('openNotice'),
    openNoticeBody: $('openNoticeBody'),
    recoverNotice: $('recoverNotice'),
    recoverNoticeBody: $('recoverNoticeBody'),
    recoverNoticeClose: $('recoverNoticeClose'),
    pickBar: $('pickBar'),
    pickTitle: $('pickTitle'),
    pickBody: $('pickBody'),
    pickCount: $('pickCount'),
    pickFields: $('pickFields'),
    pickAddBtn: $('pickAddBtn'),
    pickCancelBtn: $('pickCancelBtn'),
    displacedNotice: $('displacedNotice'),
    displacedNoticeBody: $('displacedNoticeBody'),
    displacedNoticeClose: $('displacedNoticeClose'),
    captureZonesBtn: $('captureZonesBtn'),
    rangeBonusInput: $('rangeBonusInput'),
    snapBtn: $('snapBtn'),
    zonesBtn: $('zonesBtn'),
    zonesInfo: $('zonesInfo'),
    zonesBar: $('zonesBar'),
    zonesBarTitle: $('zonesBarTitle'),
    zonesBarBody: $('zonesBarBody'),
    zonesSaveBtn: $('zonesSaveBtn'),
    zonesRetryBtn: $('zonesRetryBtn'),
    zonesDiscardBtn: $('zonesDiscardBtn'),
    zonesModal: $('zonesModal'),
    zonesCloseBtn: $('zonesCloseBtn'),
    zonesPlaneGround: $('zonesPlaneGround'),
    zonesPlaneCliff: $('zonesPlaneCliff'),
    zonesState: $('zonesState'),
    zonesCaptureBtn: $('zonesCaptureBtn'),
    zonesCountdownBtn: $('zonesCountdownBtn'),
    zonesCancelBtn: $('zonesCancelBtn'),
    zonesStateInfo: $('zonesStateInfo'),
    mapTourBtn: $('mapTourBtn'),
    mapTourModal: $('mapTourModal'),
    mapTourDialog: $('mapTourDialog'),
    shortcutsBtn: $('shortcutsBtn'),
    shortcutsModal: $('shortcutsModal'),
    shortcutsDialog: $('shortcutsDialog'),
    shortcutsBody: $('shortcutsBody'),
    shortcutsCloseBtn: $('shortcutsCloseBtn'),
    metaClear: $('metaClear'),
    saveNotice: $('saveNotice'),
    saveNoticeTitle: $('saveNoticeTitle'),
    saveNoticeBody: $('saveNoticeBody'),
    saveNoticeClose: $('saveNoticeClose'),

    layerSelect: $('layerSelect'),
    actionFilter: $('actionFilter'),
    fitBtn: $('fitBtn'),
    footprintBtn: $('footprintBtn'),
    rangeBtn: $('rangeBtn'),
    zoomLabel: $('zoomLabel'),
    macroRootBtn: $('macroRootBtn'),
    gameMenuWrap: $('gameMenuWrap'),
    gameMenuBtn: $('gameMenuBtn'),
    gameMenu: $('gameMenu'),
    moreMenuWrap: $('moreMenuWrap'),
    moreMenuBtn: $('moreMenuBtn'),
    moreMenu: $('moreMenu'),
    macroStatus: $('macroStatus'),

    viewport: $('viewport'),
    emptyState: $('emptyState'),
    world: $('world'),
    mapImage: $('mapImage'),
    zoneLayer: $('zoneLayer'),
    safeLayer: $('safeLayer'),
    rangeLayer: $('rangeLayer'),
    footprintLayer: $('footprintLayer'),
    ghostLayer: $('ghostLayer'),
    markerLayer: $('markerLayer'),
    calibrationLayer: $('calibrationLayer'),
    actionLayer: $('actionLayer'),
    viewportLoader: $('viewportLoader'),
    viewportLoaderText: $('viewportLoaderText'),

    xInput: $('xInput'),
    yInput: $('yInput'),
    applyXYBtn: $('applyXYBtn'),
    stageHint: $('stageHint'),
    stageHelp: $('stageHelp'),
    stageHelpBtn: $('stageHelpBtn'),
    stageHelpMenu: $('stageHelpMenu'),

    portrait: $('portrait'),
    portraitSkeleton: $('portraitSkeleton'),
    portraitFallback: $('portraitFallback'),
    selectedName: $('selectedName'),
    metaSlot: $('metaSlot'),
    metaId: $('metaId'),
    metaPlane: $('metaPlane'),
    metaRing: $('metaRing'),
    metaRange: $('metaRange'),
    metaStatus: $('metaStatus'),
    unitGrid: $('unitGrid'),
    actionGrid: $('actionGrid'),
    actionNotes: $('actionNotes'),

    footprintValue: $('footprintValue'),
    footprintInput: $('footprintInput'),
    syncFootprintBtn: $('syncFootprintBtn'),
    resetFootprintBtn: $('resetFootprintBtn'),
    portraitStatusBadge: $('portraitStatusBadge'),
    refreshSelectedBtn: $('refreshSelectedBtn'),
    syncPortraitsBtn: $('syncPortraitsBtn'),

    visualTools: $('visualTools'),
    stageTools: $('stageTools'),
    viewWrap: $('viewWrap'),
    viewBtn: $('viewBtn'),
    viewDot: $('viewDot'),
    zoomOutBtn: $('zoomOutBtn'),
    zoomInBtn: $('zoomInBtn'),
    railUnit: $('railUnit'),
    railUnitSummary: $('railUnitSummary'),
    railUnitToggle: $('railUnitToggle'),
    railUnitStatus: $('railUnitStatus'),
    railTabs: $('railTabs'),
    railBody: $('railBody'),
    tabSteps: $('tabSteps'),
    panelSteps: $('panelSteps'),
    stepList: $('stepList'),
    strategySettings: $('strategySettings'),
    abilityKeys: $('abilityKeys'),
    abilityKeysNote: $('abilityKeysNote'),
    tabPlacements: $('tabPlacements'),
    tabStrategy: $('tabStrategy'),
    placementHeading: $('placementHeading'),
    placementCount: $('placementCount'),
    panelPlacements: $('panelPlacements'),
    panelStrategy: $('panelStrategy'),
    lineCheck: $('lineCheck'),
    lineCheckCount: $('lineCheckCount'),
    lineCheckList: $('lineCheckList'),
    replaySkipped: $('replaySkipped'),
    replaySkippedCount: $('replaySkippedCount'),
    replaySkippedList: $('replaySkippedList'),

    replayBar: $('replayBar'),
    replayMessage: $('replayMessage'),
    replayPlacedCount: $('replayPlacedCount'),
    replayUpgradingCount: $('replayUpgradingCount'),
    replayUpgradedCount: $('replayUpgradedCount'),
    replayFailedCount: $('replayFailedCount'),
    placementRows: $('placementRows'),

    resolutionInfo: $('resolutionInfo'),
    mapInfo: $('mapInfo'),
    mapImageInfo: $('mapImageInfo'),
    geometryInfo: $('geometryInfo'),
    geometryConfidenceInfo: $('geometryConfidenceInfo'),
    healthInfo: $('healthInfo'),
    encodingInfo: $('encodingInfo'),
    fileInfo: $('fileInfo'),

    statusText: $('statusText'),
    summaryText: $('summaryText'),
    toastStack: $('toastStack'),

    calibrationMarkHud: $('calibrationMarkHud'),
    calibrationMarkProgress: $('calibrationMarkProgress'),
    calibrationMarkTower: $('calibrationMarkTower'),
    calibrationMarkInstruction: $('calibrationMarkInstruction'),
    calibrationUndoMarkBtn: $('calibrationUndoMarkBtn'),
    calibrationReturnBtn: $('calibrationReturnBtn'),

    confirmModal: $('confirmModal'),
    confirmDialog: $('confirmDialog'),
    confirmTitle: $('confirmTitle'),
    confirmBody: $('confirmBody'),
    confirmOkBtn: $('confirmOkBtn'),
    confirmCancelBtn: $('confirmCancelBtn'),

    calibrationModal: $('calibrationModal'),
    calibrationCloseBtn: $('calibrationCloseBtn'),
    calibrationBaselineBtn: $('calibrationBaselineBtn'),
    calibrationGoSandboxBtn: $('calibrationGoSandboxBtn'),
    calibrationManualBtn: $('calibrationManualBtn'),
    calibrationTowerSelect: $('calibrationTowerSelect'),
    calibrationMarkBtn: $('calibrationMarkBtn'),
    calibrationExportBtn: $('calibrationExportBtn'),
    calibrationReplayBtn: $('calibrationReplayBtn'),
    calibrationFolderBtn: $('calibrationFolderBtn'),
    calibrationSessionInfo: $('calibrationSessionInfo'),
    calibrationBaselineInfo: $('calibrationBaselineInfo'),
    calibrationManualInfo: $('calibrationManualInfo'),
    calibrationMarkCount: $('calibrationMarkCount'),
    calibrationScaleInfo: $('calibrationScaleInfo'),
    calibrationMacroInfo: $('calibrationMacroInfo'),
    calibrationRows: $('calibrationRows'),
    calibrationRangeInput: $('calibrationRangeInput'),
    calibrationSaveBtn: $('calibrationSaveBtn'),
    calibrationFitInfo: $('calibrationFitInfo'),
  };

  const state = {
    doc: null,
    activeSlot: 0,
    selectedIndex: -1,
    selectedActionIndex: -1,
    strategyMetadata: null,
    scale: 1,
    fitScale: 1,
    offsetX: 0,
    offsetY: 0,
    panning: null,
    dragging: null,
    pick: null,
    dirty: false,
    codeMode: false,
    codeEdited: false,
    codeBase: '',
    savedText: '',
    notCommitted: false,
    map: null,
    mapCatalog: [],
    selectedMap: '',
    macroRoot: '',
    portraitCache: new Map(),
    mapPayloadCache: new Map(),
    portraitStatus: { total: 0, available: 0, missing: [] },
    markerEls: [],
    footprintEls: [],
    rangeEls: [],
    layerShown: 0,
    actionDragging: null,
    actionModel: null,
    actionFilter: 'all',
    mapMissingReason: '',
    collisionSet: new Set(),
    collisionPairs: new Set(),
    tightSet: new Set(),
    zoneSet: new Set(),
    lastPickSlot: 0,
    pairInfo: null,
    calibrationWorld: null,
    view: null,
    viewId: 0,
    pathCache: new Map(),
    geometry: null,
    heightInfo: null,
    rangeBonus: 0,
    snapOn: true,
    zonesVisible: false,
    zonesBusy: false,
    zonesCountdownToken: 0,
    keepOutIndex: -1,
    keepOutTimer: 0,
    zones: { token: 0, byPlane: { ground: null, cliff: null }, status: { ground: 'none', cliff: 'none' }, detail: { ground: '', cliff: '' }, pending: null, saving: false, paths: new Map() },
    footprintsVisible: true,
    rangesVisible: false,
    cameraWarned: new Set(),
    // The calibration writes its marks into Details while it marks: what it found open or closed comes back after it.
    calibrationDetails: false,
    // The tab the user was on when the marks took over the panel.
    marksReturnPanel: '',
    detailsWasOpen: false,
    calibration: {
      open: false,
      marking: false,
      activeSlot: 1,
      marks: [],
      sessionPath: '',
      baselinePath: '',
      manualPath: '',
      clientWidth: 0,
      clientHeight: 0,
      autoPreparing: false,
      autoPreparedPath: '',
      macroVersion: '',
      cameraContract: '',
      solved: null,
      fit: null,
      baseUrl: '',
      manualUrl: '',
      basePixels: null,
      manualPixels: null,
      capture: null,
    },
    replay: { state: '', viewState: '', message: '', epoch: 0, runId: '', tracker: null, failedIds: new Set(), at: [], steps: new Map(), actions: new Map(), announced: new Map(), skipped: [], omitted: [], pollTimer: 0, calibrationToken: 0, calibrationTimer: 0 },
  };

  // Remembered between sessions (best effort: a blocked storage just means the defaults).
  const PREF = { bonus: 'strategyLab.rangeBonus', snap: 'strategyLab.snap', zones: 'strategyLab.zonesVisible', details: 'strategyLab.railDetails' };

  const COMMAND_REFERENCE = [
    {
      name: 'File layout',
      signature: '[Info] / [Settings] / [DO NOT EDIT] / [Steps]',
      summary:
        'A .strat file is plain text split into sections. [Settings] holds the run configuration, [DO NOT EDIT] stores the resolution the strategy was recorded at, and [Steps] holds one command per line, executed top to bottom. [Info] is optional and only describes the strategy in the macro list.',
      params: [
        ['[Info]', 'Optional. Shown on the strategy card in the macro. See the Info keys entry below.'],
        ['[Settings]', 'key = value lines. See the Settings keys entry below.'],
        [
          '[DO NOT EDIT]',
          'width and height of the Roblox client when the strategy was recorded. Every coordinate in [Steps] is scaled from these numbers, so changing them moves every placement.',
        ],
        [
          '[Steps]',
          'The command list. Blank lines are ignored, and anything after a ; on a line is treated as a comment.',
        ],
      ],
      example:
        '[Settings]\nmap=Crossroads\ndifficulty=Molten\nrequiredTowers=Minigunner, Commander\n\n[DO NOT EDIT]\nwidth=1920\nheight=1080\n\n[Steps]\nSleep(2000)\nSpawnTower(960, 540, 1, Mini1)',
    },
    {
      name: 'Settings keys',
      signature: '[Settings] key = value',
      summary:
        'The configuration the macro reads before a run starts. Unknown keys are ignored, and any key left out falls back to the default shown here.',
      params: [
        ['map', 'Map name exactly as TDS spells it, for example Crossroads.'],
        ['difficulty', 'Casual, Easy, Intermediate, Molten, Fallen, Hardcore, Voidcore, or an Arcade / Trial name.'],
        [
          'requiredTowers',
          'Comma separated loadout in hotbar order. Prefix a tower with G for the golden version and R for the regular one, for example G Minigunner. Slot n in SpawnTower is the n-th tower here.',
        ],
        ['modifiers', 'Comma separated match modifiers to apply in the map menu. Leave empty for none.'],
        ['autoChain', 'ON or OFF. Spams Call of Arms during the run.'],
        ['autoCaravan', 'ON or OFF. Spams Support Caravan.'],
        ['autoDropTheBeat', 'ON or OFF. Spams Drop the Beat.'],
        ['autoSkip', 'ON or OFF, default ON. Presses the wave skip button when it appears.'],
        ['abilitySpam', 'ON or OFF, default ON. Allows abilities to be used between steps.'],
        ['moveEnabled', 'true or false. Walk after aligning the camera so the view is not blocked.'],
        ['moveDirection', 'W, A, S or D. Which way to walk when moveEnabled is true.'],
        ['moveDuration', 'How long to hold that key, in milliseconds. Default 750.'],
      ],
      example:
        'requiredTowers=G Minigunner, Commander, DJ\nmodifiers=Fog\nautoChain=ON\nmoveEnabled=true\nmoveDirection=S\nmoveDuration=750',
    },
    {
      name: 'Info keys',
      signature: '[Info] key = value',
      summary:
        'Optional description shown on the strategy card inside the macro. Nothing here changes how the run is played, so it is safe to edit freely.',
      params: [
        ['title', 'Name shown on the card. Defaults to the file name.'],
        ['author', 'Who made the strategy. Defaults to You for local recordings.'],
        ['desc', 'One or two lines describing the strategy or what it needs.'],
        ['time', 'Roughly how long a run takes, for example 6-7 minutes.'],
        ['income', 'What a run pays out, for example up to 5,000 coins per hour.'],
      ],
      example:
        '[Info]\ntitle=Coin + Any Tower EXP Farm\nauthor=gall\ndesc=Modifiers recommended, timescale optional.\nincome=up to 5,000 coins per hour\ntime=6-7 minutes',
    },
    {
      name: 'SpawnTower',
      signature: 'SpawnTower(x, y, slot, towerID)',
      summary:
        'Places a tower from the hotbar on the map and gives it an id. Every later command that touches this tower refers to it by that id.',
      params: [
        [
          'x',
          'Horizontal position in pixels, measured from the left edge of the Roblox client at the resolution in [DO NOT EDIT].',
        ],
        ['y', 'Vertical position in pixels, measured from the top edge.'],
        ['slot', 'Hotbar slot, 1 to 5. Slot n is the n-th tower in requiredTowers.'],
        [
          'towerID',
          'A name of your choice, such as Mini1 or dj. It has to be unique in the file. UpgradeTower, SellTower, ChangeTargets, CloneTower, BrawlerReposition and PursuitPatrol all take this id.',
        ],
      ],
      note: 'This is the line the visual editor rewrites when a marker is dragged, so its x and y stay in sync with the map view.',
      example: 'SpawnTower(1063, 528, 1, Mini1)',
    },
    {
      name: 'UpgradeTower',
      signature: 'UpgradeTower(towerID [, skipOpen] [, amount] [, path] [, pathLevel])',
      summary:
        'Buys upgrades for a tower that is already placed. The macro opens the tower panel, waits until the upgrade is affordable and confirms each one.',
      params: [
        ['towerID', 'The id used in SpawnTower.'],
        [
          'skipOpen',
          'true or false, default false. Pass true when the tower panel is already open so the macro does not click the tower again.',
        ],
        ['amount', 'How many upgrades to buy in a row. Default 1.'],
        [
          'path',
          'Which path to buy on a tower that branches: 2 is the bottom path; 0, 1 or leaving it out is the top path. Steps shows it as Top or Bottom. Only needed for towers that branch.',
        ],
        [
          'pathLevel',
          'The LAST level of the trunk, before the branch: with path 2 (Bottom) the macro buys the bottom path once the next level is above it. Without it the macro uses 4; 0 means it never takes the branch. It only matters with path 2 (Top, that is 0 or 1, always buys the top path). The first level of the branch is pathLevel + 1.',
        ],
      ],
      example: 'UpgradeTower(Mini1)\nUpgradeTower(Mini1, false, 4)\nUpgradeTower(Ace1, false, 1, 2, 3)',
    },
    {
      name: 'SellTower',
      signature: 'SellTower(towerID)',
      summary: 'Sells a placed tower and frees its spot. The id stops being usable by later commands.',
      params: [['towerID', 'The id used in SpawnTower.']],
      example: 'SellTower(Scout1)',
    },
    {
      name: 'CloneTower',
      signature: 'CloneTower(towerID, x, y [, wait])',
      summary: 'Uses the Hologram ability to place a copy of an existing tower at a new spot.',
      params: [
        ['towerID', 'The tower to copy, by the id used in SpawnTower.'],
        ['x', 'Horizontal position of the clone, in the same pixel space as SpawnTower.'],
        ['y', 'Vertical position of the clone.'],
        ['wait', 'Optional milliseconds to wait before cloning. Default 0, and it is skipped while recording.'],
      ],
      example: 'CloneTower(Mini1, 1180, 553)\nCloneTower(Mini1, 1180, 553, 4000)',
    },
    {
      name: 'BrawlerReposition',
      signature: 'BrawlerReposition(towerID, x, y)',
      summary: 'Moves a placed Brawler to a new spot using its reposition ability.',
      params: [
        ['towerID', 'The Brawler, by the id used in SpawnTower.'],
        ['x', 'New horizontal position, in the same pixel space as SpawnTower.'],
        ['y', 'New vertical position.'],
      ],
      example: 'BrawlerReposition(Brawler1, 992, 604)',
    },
    {
      name: 'PursuitPatrol',
      signature: 'PursuitPatrol(towerID, x, y)',
      summary: 'Moves a Pursuit patrol area to a selected map location using the Patrol ability.',
      params: [
        ['towerID', 'The Pursuit, by the id used in SpawnTower.'],
        ['x', 'Horizontal position for the new patrol area.'],
        ['y', 'Vertical position for the new patrol area.'],
      ],
      note: 'Live QA confirms U enters the location-placement mode and success is verified by the Patrol icon entering cooldown plus visible patrol-area movement.',
      example: 'PursuitPatrol(Pursuit1, 760, 300)',
    },
    {
      name: 'EnforcerReposition',
      signature: 'EnforcerReposition(enforcerID, towerID, x, y)',
      summary:
        'Uses the Helicopter Reposition ability of a top path Enforcer to carry another placed tower to a new spot.',
      params: [
        ['enforcerID', 'The Enforcer running the ability, by the id used in SpawnTower. It has to be top path level 5 or higher.'],
        ['towerID', 'The tower being carried, by the id used in SpawnTower.'],
        ['x', 'New horizontal position of the carried tower, in the same pixel space as SpawnTower.'],
        ['y', 'New vertical position of the carried tower.'],
      ],
      example: 'EnforcerReposition(Enf1, Mini1, 1024, 512)',
    },
    {
      name: 'ActivateEnforcerVan',
      signature: 'ActivateEnforcerVan([wait])',
      summary:
        'Clicks the ready SWAT Van ability icon for a bottom path Enforcer and confirms the icon changed. The strategy needs a bottom path Enforcer at level 5 or higher, otherwise the step is skipped.',
      params: [
        ['wait', 'Optional milliseconds to wait before looking for and clicking the ready icon. Default 0, and it is skipped while recording.'],
      ],
      example: 'ActivateEnforcerVan()\nActivateEnforcerVan(3000)',
    },
    {
      name: 'ActivateRaiseTheDead',
      signature: 'ActivateRaiseTheDead([wait])',
      summary: 'Presses the Raise the Dead keybind, which revives the Necromancer skeletons.',
      params: [
        ['wait', 'Optional milliseconds to wait before pressing it. Default 0, and it is skipped while recording.'],
      ],
      example: 'ActivateRaiseTheDead()\nActivateRaiseTheDead(2500)',
    },
    {
      name: 'ChangeTargets',
      signature: 'ChangeTargets(towerID, target)',
      summary: 'Opens the tower panel and cycles its targeting until it matches the target asked for.',
      params: [
        ['towerID', 'The tower, by the id used in SpawnTower.'],
        [
          'target',
          'One of First Enemy, Last Enemy, Strongest, Weakest, Closest, Farthest or Random. Written without quotes.',
        ],
      ],
      example: 'ChangeTargets(Mini1, Strongest)',
    },
    {
      name: 'SetDJTrack',
      signature: 'SetDJTrack("track")',
      summary: 'Selects a track on the DJ Booth. The strategy has to place a tower with the id DJ first.',
      params: [
        [
          'track',
          'green, purple or red, in quotes. The macro matches the track by its colour icon, so any other value is refused at runtime.',
        ],
      ],
      example: 'SetDJTrack("green")',
    },
    {
      name: 'ToggleAutoskip',
      signature: 'ToggleAutoskip()',
      summary:
        'Presses the in-game autoskip toggle once. Use it to turn wave skipping off for a hard wave and on again afterwards.',
      params: [],
      example: 'ToggleAutoskip()',
    },
    {
      name: 'Click',
      signature: 'Click(x, y [, Right])',
      summary:
        'Clicks a point on screen. Useful for buttons the other commands do not cover. The macro and the Sandbox replay scale it the same way: from a fixed 1920×1009 base to the client size, whatever size the strategy was recorded at.',
      params: [
        ['x', 'Whole number, from the left edge on the 1920 wide base. This is not the strategy size used by SpawnTower.'],
        ['y', 'Whole number, from the top edge on the 1009 high base.'],
        ['Right', 'Optional. Add Right for a right click, anything else is a left click.'],
      ],
      example: 'Click(960, 540)\nClick(960, 540, Right)',
    },
    {
      name: 'Send',
      signature: 'Send("key", hold:=ms)',
      summary:
        'Holds a keyboard key down for a set time, then releases it. This is what the input recorder writes for movement and ability keys. Only this form is understood: Send("w") without hold:= is ignored by the macro. The Sandbox replay holds the key the same time (at most 30000 ms) and releases it even if Roblox loses focus.',
      params: [
        ['key', 'The key name in quotes, for example "w" or "space".'],
        ['hold', 'How long to hold it, in milliseconds. The hold:= part is required.'],
      ],
      example: 'Send("w", hold:=450)',
    },
    {
      name: 'Sleep',
      signature: 'Sleep(ms)',
      summary: 'Waits before running the next step. This is how a strategy lines up with the waves.',
      params: [['ms', 'Milliseconds to wait. 1000 is one second.']],
      example: 'Sleep(12000)',
    },
    {
      name: 'Commander',
      signature: 'Commander := true',
      summary:
        'Tells the macro a Commander is in the loadout so it handles the Call of Arms ability during the run. The recorder adds this line by itself when it sees a Commander.',
      params: [],
      example: 'Commander := true',
    },
  ];

  const SLOT_COLORS = [
    '#5a616b',
    '#3a86ff',
    '#e09334',
    '#3dd68c',
    '#9b8cff',
    '#e5484d',
    '#2fb6c4',
    '#c8752f',
    '#6e7bd9',
    '#c05c94',
  ];

  const clamp = (v, min, max) => Math.max(min, Math.min(max, v));
  const slotColor = (slot) => SLOT_COLORS[Math.abs(Number(slot) || 0) % SLOT_COLORS.length];

  function setStatus(text) {
    els.statusText.textContent = text;
    // A long message is clipped with an ellipsis in the bar; the whole text stays one hover away.
    els.statusText.title = String(text || '');
  }

  // ---- theme: the macro's active theme, read from the host (Default when it cannot be read) ----
  const THEME_WAIT_MS = 700;

  function revealPage() {
    document.documentElement.classList.remove('theme-pending');
  }

  async function fetchHostTheme() {
    if (!window.ahk || typeof ahk.GetMacroTheme !== 'function') return null;
    const raw = await ahk.GetMacroTheme();
    return typeof raw === 'string' ? JSON.parse(raw) : raw;
  }

  async function startTheme() {
    const Theme = window.StrategyTheme;
    if (!Theme) {
      revealPage();
      return;
    }
    // The page stays hidden until the theme is applied (or this timer runs out), so a non-default theme never flashes
    // the Default colours first.
    const timer = window.setTimeout(revealPage, THEME_WAIT_MS);
    try {
      window.StrategyTheme.applyTheme(await fetchHostTheme());
    } catch {
      window.StrategyTheme.applyDefault();
    } finally {
      window.clearTimeout(timer);
      revealPage();
    }
    window.StrategyTheme.bindRefresh(window, fetchHostTheme);
  }

  const SEPARATORS = /[\\/]+/;

  function pathTail(path, segments = 2) {
    const text = String(path || '');
    const parts = text.split(SEPARATORS).filter(Boolean);
    if (parts.length <= segments) return text;
    return '…\\' + parts.slice(-segments).join('\\');
  }

  function folderName(path) {
    const parts = String(path || '')
      .split(SEPARATORS)
      .filter(Boolean);
    return parts.length ? parts[parts.length - 1] : '';
  }

  function toast(text, kind = 'info', timeout = 2800, title = '') {
    if (!text) return;
    const node = document.createElement('div');
    node.className = `toast ${kind}`;
    node.textContent = String(text);
    if (title) node.title = String(title);
    els.toastStack.appendChild(node);
    requestAnimationFrame(() => node.classList.add('show'));
    window.setTimeout(() => {
      node.classList.remove('show');
      window.setTimeout(() => node.remove(), 200);
    }, timeout);
  }

  function notify(message, kind = 'error') {
    const text = String(message || '').trim();
    if (!text) return;
    setStatus(text);
    if (kind === 'recovered') {
      // It is about a file, not about the open strategy: it stays until it is dismissed.
      els.recoverNoticeBody.textContent = [els.recoverNotice.hidden ? '' : els.recoverNoticeBody.textContent, text].filter(Boolean).join(' ');
      els.recoverNotice.hidden = false;
      return;
    }
    toast(text, kind === 'warn' || kind === 'success' || kind === 'info' ? kind : 'error', 5600);
  }

  let pendingConfirm = null;
  let pendingConfirmDanger = false;
  let confirmBack = null;
  // Enter and Space while they are down; a question waits for the ones that were down when it opened to be released.
  const keysDown = new Set();
  let confirmWait = new Set();

  // With a dialog open, only the dialog has the keyboard. The calibration marks are made on the map: its dialog is hidden then.
  function syncBackdrop() {
    const asking = !els.confirmModal.hidden;
    const covered = asking || !els.zonesModal.hidden || !els.mapTourModal.hidden || !els.calibrationModal.hidden || !els.shortcutsModal.hidden;
    if (covered) closeMenus();
    for (const el of [els.titlebar, els.toolbar, els.workspace]) el.inert = covered;
    for (const el of [els.zonesModal, els.mapTourModal, els.calibrationModal, els.shortcutsModal, els.calibrationMarkHud]) el.inert = asking;
  }

  function askConfirm({ title, body, confirmLabel = 'Confirm', danger = false }) {
    settleConfirm(false);
    els.confirmTitle.textContent = title;
    els.confirmBody.textContent = body;
    els.confirmOkBtn.textContent = confirmLabel;
    els.confirmOkBtn.classList.toggle('danger', danger);
    els.confirmOkBtn.classList.toggle('primary', !danger);
    confirmBack = document.activeElement;
    confirmWait = new Set(keysDown);
    els.confirmModal.hidden = false;
    pendingConfirmDanger = danger;
    // The focus goes into the dialog before what is behind is inert, and to its button a moment later: the Enter that opened
    // the question must not answer it.
    els.confirmDialog.focus();
    syncBackdrop();
    // Destructive questions start on Cancel so a stray Enter never discards or overwrites.
    requestAnimationFrame(() => pendingConfirm && (danger ? els.confirmCancelBtn : els.confirmOkBtn).focus());
    return new Promise((resolve) => {
      pendingConfirm = resolve;
    });
  }

  function settleConfirm(answer) {
    if (!pendingConfirm) return;
    const resolve = pendingConfirm;
    pendingConfirm = null;
    els.confirmModal.hidden = true;
    syncBackdrop();
    const back = confirmBack;
    confirmBack = null;
    if (back && back !== document.body && back.isConnected) back.focus({ preventScroll: true });
    resolve(answer);
  }

  // The Game and More menus of the toolbar: one open at a time. Their items are the old buttons, with the same ids.
  const MENUS = [
    { btn: els.gameMenuBtn, menu: els.gameMenu, wrap: els.gameMenuWrap, items: [els.captureMapBtn, els.captureZonesBtn, els.mapTourBtn, els.respawnBtn, els.calibrationBtn] },
    { btn: els.moreMenuBtn, menu: els.moreMenu, wrap: els.moreMenuWrap, items: [els.importMapBtn, els.macroRootBtn] },
  ];

  function closeMenus(except) {
    for (const m of MENUS) {
      if (m === except || m.menu.hidden) continue;
      m.menu.hidden = true;
      m.btn.setAttribute('aria-expanded', 'false');
    }
    setViewPanel(false);
    toggleStageHelp(false);
    if (!els.mapMenu.hidden) toggleMapMenu(false);
    if (!els.openMenu.hidden) toggleOpenMenu(false);
  }

  // View is a panel, not a menu: it stays open while something inside changes. Opening it closes the menus and the map list,
  // and opening any of them closes it (closeMenus).
  function setViewPanel(open) {
    if (open) {
      closeMenus();
      if (!els.mapMenu.hidden) toggleMapMenu(false);
    }
    els.visualTools.hidden = !open;
    els.viewBtn.setAttribute('aria-expanded', String(open));
  }

  // The dot on View: something changes what the map shows compared with the normal view.
  function syncViewDot() {
    const parts = [];
    if (state.activeSlot) parts.push(`slot ${state.activeSlot} only`);
    if (state.actionFilter !== 'all') {
      const label = ActionMap.FILTERS.find((f) => f.id === state.actionFilter)?.label || state.actionFilter;
      parts.push(`actions: ${label}`);
    }
    if (state.rangeBonus) parts.push(`range bonus ${state.rangeBonus}%`);
    els.viewDot.hidden = !parts.length;
    els.viewBtn.title = parts.length ? `Filtered: ${parts.join(', ')}` : 'Footprints, ranges, snap, zones, layer and the actions drawn';
  }

  const menuItems = (m) => m.items.filter((el) => !el.disabled && !el.inert);

  function focusMenuItem(m, at) {
    const items = menuItems(m);
    if (items.length) (at === 'last' ? items[items.length - 1] : items[0]).focus();
  }

  function setMenu(m, open, at) {
    if (open) {
      closeMenus(m);
      if (!els.mapMenu.hidden) toggleMapMenu(false);
    }
    m.menu.hidden = !open;
    m.btn.setAttribute('aria-expanded', String(open));
    if (open && at) focusMenuItem(m, at);
  }

  // A dialog gives the focus back to the item that opened it: with its menu closed that is the menu button.
  function returnFocus(button) {
    const m = MENUS.find((x) => x.items.includes(button));
    (m && m.menu.hidden ? m.btn : button).focus();
  }

  // The Enter or Space that opened a menu from the keyboard, until it is released: Chromium repeats a held key as clicks,
  // and the first item (Capture sends keys to the game) must not take them.
  let menuOpenKey = '';

  // True when the key was a menu key (the caller then stops). Enter and Space are the buttons' own.
  function menuKey(ev) {
    if (ev.ctrlKey || ev.altKey || ev.metaKey) return false;
    const m = MENUS.find((x) => ev.target === x.btn || x.items.includes(ev.target));
    if (!m) return false;
    if (ev.key === 'Enter' || ev.key === ' ') {
      if (ev.repeat || (ev.target !== m.btn && menuOpenKey === ev.key)) {
        ev.preventDefault();
        return true;
      }
      if (ev.target === m.btn && m.menu.hidden) menuOpenKey = ev.key;
      return false;
    }
    const nav = /^(?:ArrowDown|ArrowUp|Home|End)$/.test(ev.key);
    if (ev.key === 'Tab') {
      if (ev.target !== m.btn) closeMenus();
      return false;
    }
    if (!nav || (ev.target === m.btn && /^(?:Home|End)$/.test(ev.key))) return false;
    ev.preventDefault();
    const items = menuItems(m);
    if (ev.target === m.btn) {
      setMenu(m, true, ev.key === 'ArrowUp' ? 'last' : 'first');
      return true;
    }
    if (!items.length) return true;
    const at = items.indexOf(ev.target);
    let next = items[0];
    if (ev.key === 'ArrowDown') next = items[(at + 1) % items.length];
    else if (ev.key === 'ArrowUp') next = items[at < 0 ? items.length - 1 : (at - 1 + items.length) % items.length];
    else if (ev.key === 'End') next = items[items.length - 1];
    next.focus();
    return true;
  }

  function busy(button, text) {
    if (!button) return () => { };
    // A menu item keeps its hint: only its name changes.
    const slot = button.querySelector?.('.mi-name') || button;
    const label = slot.textContent;
    const wasDisabled = button.disabled;
    button.classList.add('is-busy');
    button.disabled = true;
    if (text) slot.textContent = text;
    let restored = false;
    return () => {
      if (restored) return;
      restored = true;
      button.classList.remove('is-busy');
      slot.textContent = label;
      button.disabled = wasDisabled;
      syncControls();
    };
  }

  function setViewportLoading(active, text = 'Loading…') {
    els.viewportLoader.hidden = !active;
    els.viewportLoaderText.textContent = text;
  }

  function ensureHost() {
    if (!window.ahk) throw new Error('AHK host bridge is unavailable. Launch this UI through StrategyEditorHost.ahk.');
  }

  els.winMinBtn.addEventListener('click', () => {
    try {
      ahk.MinimizeWindow();
    } catch { }
  });
  els.winMaxBtn.addEventListener('click', toggleMaximize);
  els.winCloseBtn.addEventListener('click', requestClose);

  // The window's X goes through the same question as opening another file: raw code that was not applied counts too.
  async function requestClose() {
    const since = refusals;
    await confirmField();
    // An edit was refused: stay open with its reason on screen. The next X has nothing pending and closes. A value that
    // cannot be used (no refusal of the host) still goes on to the question.
    if (!(await settleEdits(since))) return;
    const confirmed = await confirmDiscard({
      title: 'Close Strategy Lab?',
      body: 'This strategy has unsaved changes, including any raw code edits that were not applied. They are lost unless you save a copy first.',
      confirmLabel: 'Close anyway',
    });
    if (!confirmed) return;
    try {
      ahk.CloseWindow();
    } catch { }
  }

  // Second barrier: if the page itself is being closed with changes, the browser asks.
  window.addEventListener('beforeunload', (ev) => {
    if (!state.doc || !(state.dirty || state.codeEdited)) return;
    ev.preventDefault();
    ev.returnValue = '';
  });

  function toggleMaximize() {
    try {
      ahk.ToggleMaximize();
    } catch { }
  }

  els.titlebar.addEventListener('pointerdown', (ev) => {
    if (ev.button !== 0 || ev.target.closest('.win-btn')) return;
    try {
      ahk.BeginWindowDrag();
    } catch { }
  });

  els.titlebar.addEventListener('dblclick', (ev) => {
    if (!ev.target.closest('.win-btn')) toggleMaximize();
  });

  async function chooseMacroRoot() {
    try {
      ensureHost();
      const chosen = await ahk.ChooseMacroRoot();
      if (!chosen) return;
      state.macroRoot = String(chosen);
      // Portraits, map images and zones may come from the other installation.
      clearPortraits();
      dropAllMapPayloads();
      zonesRead.key = '';
      await refreshMapCatalog(selectedMapName());
      if (state.doc && selectedMapName()) await loadSelectedMap({ silent: true });
      toast('Ultimate Macro folder linked.', 'success');
    } catch (err) {
      setStatus(`Macro folder selection failed: ${err.message || err}`);
      toast(`Could not link the macro folder: ${err.message || err}`, 'error');
    }
  }

  function renderMacroRoot() {
    els.macroStatus.textContent = state.macroRoot ? folderName(state.macroRoot) : 'Not detected';
    els.macroRootBtn.title = state.macroRoot
      ? `Reading maps from ${state.macroRoot}. Click to pick a different installation.`
      : 'Ultimate Macro was not detected. Click to pick the folder that contains Main.ahk and Resources.';
  }

  function documentMapName() {
    return String(state.doc?.mapCanonical || state.doc?.mapName || '').trim();
  }

  function selectedMapName() {
    return String(state.selectedMap || documentMapName()).trim();
  }

  // The only door to the cache of map images. Every write or drop of a key raises its version, so an answer that was
  // asked for before (a CommitOpen in flight) can tell that something newer happened and leave the cache alone.
  const mapVersions = new Map();
  const mapVersion = (key) => mapVersions.get(key) || 0;
  function bumpMapVersion(key) {
    mapVersions.set(key, mapVersion(key) + 1);
    return mapVersion(key);
  }
  function cacheMapPayload(key, text) {
    bumpMapVersion(key);
    state.mapPayloadCache.set(key, text);
  }
  function dropMapPayload(key) {
    bumpMapVersion(key);
    state.mapPayloadCache.delete(key);
  }
  function dropAllMapPayloads() {
    for (const key of new Set([...state.mapPayloadCache.keys(), ...mapVersions.keys()])) bumpMapVersion(key);
    state.mapPayloadCache.clear();
  }

  function openDocId() {
    return String(state.doc?.docId || '');
  }

  // What an answer of the host is about, noted BEFORE waiting for it. An answer that arrives when another strategy, map or
  // movement is on screen is not applied to it, and an image is only ever cached under the key it was asked for.
  function mapTicket(mapName = selectedMapName()) {
    return { docId: openDocId(), mapName, moveKey: mapMoveKey(mapName), key: mapCacheKey(mapName) };
  }

  function ticketIsCurrent(ticket) {
    return ticket.docId === openDocId() && ticket.moveKey === mapMoveKey() && ticket.mapName === selectedMapName();
  }

  // The codes of the host that need a clear instruction; any other answer shows its own reason.
  const HOST_CODE_TEXT = Object.freeze({
    replay_starting: 'Another replay is already starting. Wait for its window and try again.',
    replay_running: 'A Sandbox replay is running. Wait until it ends, or stop it with Esc, and try again. Roblox was not touched.',
    capture_running: 'A Roblox capture is running. Wait until it ends and try again. Roblox was not touched.',
    roblox_not_active: 'Roblox did not come to the front, so nothing was captured or saved. Click the Roblox window and try again.',
  });

  function hostErrorText(answer, fallback) {
    return HOST_CODE_TEXT[String(answer?.code || '')] || String(answer?.error || answer?.reason || '') || fallback;
  }

  function selectedMapEntry() {
    const name = selectedMapName();
    if (!name) return null;
    return (
      state.mapCatalog.find((m) => String(m.name) === name) || { name, cached: false, supported: false, difficulty: '' }
    );
  }

  async function refreshMapCatalog(preferred = '') {
    const ticket = mapTicket();
    try {
      ensureHost();
      const raw = await ahk.GetMapCatalog();
      const payload = raw ? JSON.parse(String(raw)) : { maps: [] };
      state.mapCatalog = Array.isArray(payload.maps) ? payload.maps : [];
      state.macroRoot = payload.macroRoot || '';
      renderMacroRoot();
      buildSettingsForm();
      // The list is for everybody; the map it was asked for only counts while that strategy and map are still there.
      buildMapMenu((ticketIsCurrent(ticket) && preferred) || selectedMapName());
    } catch (err) {
      setStatus(`Map catalog warning: ${err.message || err}`);
    }
  }

  function buildMapMenu(preferred = '') {
    const byName = new Map(state.mapCatalog.map((m) => [String(m.name), m]));

    const docMapName = documentMapName();
    if (docMapName && !byName.has(docMapName)) {
      const synthetic = { name: docMapName, category: 'Strategy', difficulty: '', supported: false, cached: false };
      state.mapCatalog.unshift(synthetic);
      byName.set(synthetic.name, synthetic);
    }

    if (preferred && byName.has(preferred)) state.selectedMap = preferred;
    else if (docMapName && byName.has(docMapName)) state.selectedMap = docMapName;
    else if (state.selectedMap && !byName.has(state.selectedMap)) state.selectedMap = '';

    renderMapMenu(els.mapSearch.value);
    renderMapPickerLabel();
    syncControls();
  }

  function renderMapMenu(query = '') {
    const q = String(query || '')
      .trim()
      .toLowerCase();
    const matches = state.mapCatalog.filter(
      (m) => !q || `${m.name} ${m.category || ''} ${m.difficulty || ''}`.toLowerCase().includes(q),
    );
    const groups = [
      ['Verified by installed macro', matches.filter((m) => m.supported)],
      ['Cached map library', matches.filter((m) => !m.supported && m.cached)],
      ['Known TDS maps', matches.filter((m) => !m.supported && !m.cached)],
    ];

    els.mapMenuList.replaceChildren();
    let count = 0;

    for (const [label, items] of groups) {
      if (!items.length) continue;
      const title = document.createElement('div');
      title.className = 'map-group';
      title.textContent = label;
      els.mapMenuList.appendChild(title);

      for (const m of [...items].sort((a, b) => String(a.name).localeCompare(String(b.name)))) {
        count++;
        const option = document.createElement('button');
        option.type = 'button';
        option.className = `map-option${String(m.name) === state.selectedMap ? ' active' : ''}`;
        option.setAttribute('role', 'option');
        option.setAttribute('aria-selected', String(String(m.name) === state.selectedMap));

        const name = document.createElement('span');
        name.className = 'map-option-name';
        name.textContent = m.name;
        option.appendChild(name);

        const tags = document.createElement('span');
        tags.className = 'map-tags';
        if (m.supported)
          tags.appendChild(
            mapTag(
              'verified',
              'verified',
              m.supportEvidence ? `Installed macro evidence: ${m.supportEvidence}` : 'Verified by the installed macro',
            ),
          );
        if (m.cached) tags.appendChild(mapTag('cached', 'cached', 'A map screenshot is cached locally'));
        if (m.difficulty) tags.appendChild(mapTag('', m.difficulty, ''));
        option.appendChild(tags);

        option.addEventListener('click', () => chooseMap(m.name));
        els.mapMenuList.appendChild(option);
      }
    }

    if (!count) {
      const empty = document.createElement('div');
      empty.className = 'map-empty';
      empty.textContent = q ? `No maps match “${query}”.` : 'No maps found.';
      els.mapMenuList.appendChild(empty);
    }
  }

  function mapTag(kind, text, title) {
    const tag = document.createElement('span');
    tag.className = `map-tag${kind ? ` ${kind}` : ''}`;
    tag.textContent = text;
    if (title) tag.title = title;
    return tag;
  }

  function renderMapPickerLabel() {
    const entry = selectedMapEntry();
    els.mapPickerText.textContent = entry ? entry.name : 'Choose map…';
    els.mapPickerBtn.title = entry ? `Map library entry: ${entry.name}` : 'Pick the map this strategy was recorded on';
  }

  function toggleMapMenu(force) {
    const open = typeof force === 'boolean' ? force : els.mapMenu.hidden;
    if (open) closeMenus();
    els.mapMenu.hidden = !open;
    els.mapPicker.classList.toggle('open', open);
    els.mapPickerBtn.setAttribute('aria-expanded', String(open));
    if (open) {
      renderMapMenu(els.mapSearch.value);
      requestAnimationFrame(() => els.mapSearch.focus());
    }
  }

  async function chooseMap(name) {
    if (String(name || '') !== selectedMapName()) {
      // The zones, their preview and the camera height are the ones of the map that goes away.
      resetZones();
      state.geometry = null;
    }
    state.selectedMap = String(name || '');
    state.mapMissingHidden = false;
    renderMapPickerLabel();
    renderMapMenu(els.mapSearch.value);
    toggleMapMenu(false);
    syncControls();
    renderDocBar();
    if ((await loadSelectedMap({ silent: false })) === null) return;
    await refreshGeometryForMap();
  }

  async function refreshGeometryForMap() {
    if (!state.doc || !window.ahk?.GetGeometry) return;
    const ticket = mapTicket();
    try {
      const raw = await ahk.GetGeometry(ticket.mapName, ticket.moveKey);
      if (!raw || !ticketIsCurrent(ticket)) return;
      applyGeometryPayload(JSON.parse(String(raw)));
    } catch { }
  }

  function applyGeometryPayload(payload) {
    if (!state.doc || !payload) return;
    state.geometry = payload;
    refreshGeometryVisuals();
    state.doc.placements.forEach((p, index) => updateMarkerPosition(index, state.markerEls[index], p));
    refreshActionGeometry();
  }

  // The captures and the marks of a calibration are pixels of their own image: over another one they measure nothing.
  function dropCalibration() {
    const cal = state.calibration;
    if (!cal.baseUrl && !cal.manualUrl && !cal.marks.length) return;
    const wasMarking = cal.marking;
    Object.assign(cal, { marking: false, marks: [], baselinePath: '', manualPath: '', baseUrl: '', manualUrl: '', basePixels: null, manualPixels: null, clientWidth: 0, clientHeight: 0, solved: null, fit: null, capture: null });
    endCalibrationWorld();
    if (wasMarking) {
      document.body.classList.remove('marking');
      els.calibrationMarkHud.hidden = true;
      restorePlacementSidebar();
    }
    renderCalibrationMarks();
    updateCalibrationControls();
    toast('The map image changed, so the captures and marks of the calibration were discarded. Start it again with a new baseline.', 'warn', 6500);
  }

  function clearMapVisual() {
    dropCalibration();
    state.map = null;
    els.mapImage.removeAttribute('src');
    els.mapImage.hidden = true;
    els.world.classList.add('no-map');
    els.mapImageInfo.textContent = 'Not cached';
    updateMapMissing();
  }

  // The designed "no map image" state: says why it is missing and offers the two ways to fix it by hand.
  function setMapMissing(reason) {
    state.mapMissingReason = String(reason || '');
    updateMapMissing();
  }

  function updateMapMissing() {
    const show = Boolean(state.doc) && !state.map && Boolean(state.mapMissingReason) && !state.mapMissingHidden;
    els.mapMissing.hidden = !show;
    if (!show) return;
    const name = selectedMapName();
    els.mapMissingTitle.textContent = name ? `No map image for ${name}` : 'No map selected';
    els.mapMissingBody.textContent = state.mapMissingReason;
    els.mapMissingCaptureBtn.disabled = !name;
    els.mapMissingImportBtn.disabled = !name;
  }

  const NO_MAP_NAME_TEXT = 'This strategy does not say which map it is for. Pick one in the Map list, then Capture or Import its image.';
  const noMapImageText = (mapName) =>
    `The Lab has no captured image of ${mapName} for this camera movement yet. Open the map in Roblox with your character just spawned and press Capture: the Lab aligns the camera and walks this strategy's opening move by itself, then takes the picture. You can also import a screenshot. Positions are still editable on the grid.`;
  const mapReadErrorText = (why) => `The map library could not be read: ${why}. You can still Capture or Import by hand.`;

  // No image for the selected map: whatever was on screen belongs to another one.
  function showNoMapImage(reason) {
    clearMapVisual();
    refreshGeometryVisuals();
    refreshZonesForMap();
    setMapMissing(reason);
  }

  // Reads the map library only (image of <map>__<moveKey>): it never captures and never sends input.
  // Returns true (shown), false (there is none) or null (the answer is about something that is no longer on screen).
  async function loadSelectedMap({ silent = false } = {}) {
    const mapName = selectedMapName();
    if (!mapName) {
      if (!silent) setStatus('Choose a map first.');
      return false;
    }
    const ticket = mapTicket(mapName);
    try {
      ensureHost();
      const cached = state.mapPayloadCache.get(ticket.key);
      if (cached) {
        setMapPayload(cached, { fromCache: true });
        return true;
      }

      if (!silent) setStatus(`Loading ${mapName} from the map library…`);
      setViewportLoading(true, `Loading ${mapName}…`);
      const data = window.ahk?.AutoLoadMapBackground
        ? await ahk.AutoLoadMapBackground(mapName, ticket.moveKey)
        : await ahk.LoadCachedMap(mapName, ticket.moveKey);
      // An image captured or imported while this one was being read is newer: it stays.
      if (data && !state.mapPayloadCache.has(ticket.key)) cacheMapPayload(ticket.key, String(data));
      if (!ticketIsCurrent(ticket)) return null;
      const text = state.mapPayloadCache.get(ticket.key);
      if (text) {
        setMapPayload(text);
        return true;
      }
      showNoMapImage(noMapImageText(mapName));
      if (!silent)
        setStatus(`No map image for ${mapName} yet. Use Capture with the map open and your character just spawned, or Import a screenshot.`);
      return false;
    } catch (err) {
      if (!ticketIsCurrent(ticket)) return null;
      showNoMapImage(mapReadErrorText(err.message || err));
      if (!silent) {
        setStatus(`Map load failed: ${err.message || err}`);
        toast(`Map load failed: ${err.message || err}`, 'error');
      }
      return false;
    } finally {
      if (ticketIsCurrent(ticket)) setViewportLoading(false);
    }
  }

  const MAP_TEMPLATE_MATCH_THRESHOLD = 0.8;

  function loadImageFromDataUrl(dataUrl) {
    return new Promise((resolve) => {
      if (!dataUrl) {
        resolve(null);
        return;
      }
      const image = new Image();
      image.onload = () => resolve(image);
      image.onerror = () => resolve(null);
      image.src = dataUrl;
    });
  }

  function grayscaleOf(image, width, height) {
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(width));
    canvas.height = Math.max(1, Math.round(height));
    const context = canvas.getContext('2d', { willReadFrequently: true });
    if (!context) return null;
    context.drawImage(image, 0, 0, canvas.width, canvas.height);
    const pixels = context.getImageData(0, 0, canvas.width, canvas.height).data;
    const data = new Float64Array(canvas.width * canvas.height);
    for (let i = 0; i < data.length; i++) {
      const offset = i * 4;
      data[i] = 0.299 * pixels[offset] + 0.587 * pixels[offset + 1] + 0.114 * pixels[offset + 2];
    }
    return { data, width: canvas.width, height: canvas.height };
  }

  function bestTemplateScore(frame, template) {
    if (!frame || !template) return 0;
    if (template.width > frame.width || template.height > frame.height) return 0;

    const count = template.data.length;
    let templateSum = 0;
    for (let i = 0; i < count; i++) templateSum += template.data[i];
    const templateMean = templateSum / count;
    let templateVariance = 0;
    for (let i = 0; i < count; i++) templateVariance += (template.data[i] - templateMean) ** 2;
    if (templateVariance <= 1e-6) return 0;
    const templateNorm = Math.sqrt(templateVariance);

    const scoreAt = (ox, oy) => {
      let sum = 0;
      for (let ty = 0; ty < template.height; ty++) {
        const frameRow = (oy + ty) * frame.width + ox;
        for (let tx = 0; tx < template.width; tx++) sum += frame.data[frameRow + tx];
      }
      const frameMean = sum / count;
      let cross = 0;
      let frameVariance = 0;
      for (let ty = 0; ty < template.height; ty++) {
        const frameRow = (oy + ty) * frame.width + ox;
        const templateRow = ty * template.width;
        for (let tx = 0; tx < template.width; tx++) {
          const f = frame.data[frameRow + tx] - frameMean;
          cross += f * (template.data[templateRow + tx] - templateMean);
          frameVariance += f * f;
        }
      }
      if (frameVariance <= 1e-6) return 0;
      return cross / (Math.sqrt(frameVariance) * templateNorm);
    };

    const maxX = frame.width - template.width;
    const maxY = frame.height - template.height;
    const coarse = Math.max(1, Math.round(Math.min(template.width, template.height) / 12));

    let best = { score: 0, x: 0, y: 0 };
    for (let oy = 0; oy <= maxY; oy += coarse) {
      for (let ox = 0; ox <= maxX; ox += coarse) {
        const score = scoreAt(ox, oy);
        if (score > best.score) best = { score, x: ox, y: oy };
      }
    }

    for (let oy = Math.max(0, best.y - coarse); oy <= Math.min(maxY, best.y + coarse); oy++) {
      for (let ox = Math.max(0, best.x - coarse); ox <= Math.min(maxX, best.x + coarse); ox++) {
        const score = scoreAt(ox, oy);
        if (score > best.score) best = { score, x: ox, y: oy };
      }
    }
    return best.score;
  }

  async function verifyCapturedMap(mapName, framePayload) {
    if (!window.ahk?.GetMapTemplate) return { verified: null, score: 0 };
    let templatePayload;
    try {
      const raw = await ahk.GetMapTemplate(mapName);
      if (!raw) return { verified: null, score: 0 };
      templatePayload = JSON.parse(String(raw));
    } catch {
      return { verified: null, score: 0 };
    }

    const [frameImage, templateImage] = await Promise.all([
      loadImageFromDataUrl(framePayload?.dataUrl),
      loadImageFromDataUrl(templatePayload?.dataUrl),
    ]);
    if (!frameImage || !templateImage) return { verified: null, score: 0 };

    const clientScale = frameImage.naturalHeight / 1009;
    const shortestTemplateSide = Math.min(templateImage.naturalWidth, templateImage.naturalHeight) * clientScale;
    const analysisWidth = clamp(
      Math.round((48 * frameImage.naturalWidth) / Math.max(1, shortestTemplateSide)),
      420,
      960,
    );
    const frameFactor = analysisWidth / frameImage.naturalWidth;
    const frame = grayscaleOf(
      frameImage,
      frameImage.naturalWidth * frameFactor,
      frameImage.naturalHeight * frameFactor,
    );
    const template = grayscaleOf(
      templateImage,
      templateImage.naturalWidth * clientScale * frameFactor,
      templateImage.naturalHeight * clientScale * frameFactor,
    );
    const score = bestTemplateScore(frame, template);
    return { verified: score >= MAP_TEMPLATE_MATCH_THRESHOLD, score };
  }

  // Opening a strategy only reads the library. It never aligns the camera and never sends an input: capturing is the
  // user's action (Capture), asked for on purpose.
  async function ensureMapBackground(mapName) {
    if (!mapName) {
      setMapMissing(NO_MAP_NAME_TEXT);
      return;
    }
    if ((await loadSelectedMap({ silent: true })) === false) announceNoMapImage(mapName);
  }

  function announceNoMapImage(mapName) {
    setStatus(`${mapName} has no map image for this movement yet. Open the map in Roblox with your character just spawned and press Capture, or Import a screenshot.`);
  }

  async function importSelectedMap() {
    const mapName = selectedMapName();
    if (!mapName) {
      setStatus('Choose a map first.');
      return;
    }
    const ticket = mapTicket(mapName);
    const done = busy(els.importMapBtn, 'Importing…');
    try {
      ensureHost();
      setViewportLoading(true, `Importing ${mapName}…`);
      const data = await ahk.ImportMap(mapName, ticket.moveKey);
      if (data) {
        const text = String(data);
        cacheMapPayload(ticket.key, text);
        if (ticketIsCurrent(ticket)) setMapPayload(text);
        await refreshMapCatalog(ticketIsCurrent(ticket) ? mapName : '');
        toast(`${mapName} imported into the local map library (not verified: it was not captured with the macro camera).`, 'success');
      } else {
        setStatus('No map was imported.');
      }
    } catch (err) {
      setStatus(`Import failed: ${err.message || err}`);
      toast(`Import failed: ${err.message || err}`, 'error');
    } finally {
      if (ticketIsCurrent(ticket)) setViewportLoading(false);
      done();
    }
  }

  async function captureRoblox() {
    endPick();
    const mapName = selectedMapName();
    if (!mapName) {
      setStatus('Choose a map first so the capture has a stable library name.');
      return;
    }
    const ticket = mapTicket(mapName);
    const done = busy(els.captureMapBtn, 'Capturing…');
    try {
      ensureHost();
      const text = String(state.doc?.text || '');
      const call = (o = {}) => ahk.CaptureRoblox(mapName, text, o.fresh === true, o.reuse === true);
      setViewportLoading(true, 'Checking the Roblox camera…');
      setStatus(`Checking the camera before capturing ${mapName}…`);
      const result = await handleCameraResult(await call(), call, 'Capture', () => ticketIsCurrent(ticket));
      if (result?.image) {
        const image = result.image;
        cacheMapPayload(ticket.key, JSON.stringify(image));
        if (!ticketIsCurrent(ticket)) {
          const note = `The capture of ${mapName} is in the map library. Another strategy, map or movement is open now, so it is not shown here.`;
          setStatus(note);
          toast(note, 'info', 6000);
          await refreshMapCatalog();
          return;
        }
        setMapPayload(image);
        await refreshMapCatalog(mapName);
        await refreshGeometryForMap();
        toast(`Lossless ${mapName} capture saved.`, 'success');
        const check = await verifyCapturedMap(mapName, image);
        if (check.verified === false) {
          toast(
            `That frame does not look like ${mapName} (${check.score.toFixed(2)}). It was kept in the library; if it is the wrong map, enter the match and capture again.`,
            'warn',
            6000,
          );
        }
      }
    } catch (err) {
      setStatus(`Capture failed: ${err.message || err}`);
      toast(`Capture failed: ${err.message || err}`, 'error');
    } finally {
      if (ticketIsCurrent(ticket)) setViewportLoading(false);
      done();
    }
  }

  // The host answers every capture or calibration with { ok, action, code, reason, image? }. The camera sequence walks
  // the character, so the host never runs it on its own: it asks, and the UI calls again with the user's answer.
  //   confirm_fresh   no valid session: has the character JUST appeared?  Yes -> call again with fresh
  //   confirm_reuse   a session matches: is the camera exactly as the Lab left it?  Yes -> call again with reuse
  //   refuse_respawn  the character already walked another way: press "I respawned", then ask again
  //   blocked         the map has no camera handler (camera blocked): it cannot be captured
  //   reuse / run_full  ready: the answer carries the image
  //   error           something failed; the reason and its code are shown
  // retry({ fresh, reuse }) repeats the same call; isCurrent() says whether what it was asked for is still on screen (when
  // it is not, nothing is asked and nothing else is sent). Returns the answer when it brings the image, otherwise null.
  async function handleCameraResult(raw, retry, label, isCurrent) {
    let result = null;
    try {
      result = JSON.parse(String(raw || ''));
    } catch { }
    if (!result || !(result.action || result.code || result.error)) {
      setStatus(`${label}: the editor did not get an answer from Roblox.`);
      return null;
    }
    const action = String(result.action || 'error');
    const reason = String(result.reason || result.error || '');
    const ready = action === 'reuse' || action === 'run_full';
    if (ready && result.image) return result;

    const dropped = () => {
      setStatus(`${label} stopped: what it was asked for is no longer open. Nothing else was sent to Roblox.`);
      return null;
    };
    const again = async (answers, loading) => {
      if (!isCurrent()) return dropped();
      setViewportLoading(true, loading);
      return handleCameraResult(await retry(answers), retry, label, isCurrent);
    };
    if (!isCurrent()) return dropped();

    setViewportLoading(false);
    if (ready) {
      const text = `${label} failed: the camera is ready, but no image came back. ${reason}`.trim();
      setStatus(text);
      toast(text, 'error', 7000);
      return null;
    }
    if (action === 'confirm_fresh') {
      const yes = await askConfirm({
        title: 'Has your character just appeared?',
        body: `${reason}\n\nThe camera sequence moves the camera and may walk your character. Continue only if your character JUST appeared (it has not moved or walked since it spawned). Nothing has been sent to Roblox yet.`,
        confirmLabel: 'Yes, it just appeared',
      });
      if (!yes) {
        setStatus(`${label} canceled; nothing was sent to Roblox.`);
        return null;
      }
      return again({ fresh: true }, 'Aligning the Roblox camera…');
    }
    if (action === 'confirm_reuse') {
      const yes = await askConfirm({
        title: 'Is the camera as the Lab left it?',
        body: `${reason}\n\nYes = continue without aligning again. No = nothing is sent; press “I respawned” and try again.`,
        confirmLabel: 'Yes, it is as it was left',
      });
      if (!yes) {
        setStatus(`${label} canceled; nothing was sent. Press “I respawned” and try again.`);
        toast('Nothing was sent. Press “I respawned” and try again.', 'info', 4800);
        return null;
      }
      return again({ reuse: true }, 'Checking the Roblox camera…');
    }
    if (action === 'refuse_respawn') {
      const yes = await askConfirm({
        title: 'Respawn your character first',
        body: `${reason}\n\nNothing was sent to Roblox. After your character respawned, confirm it here and the next question will ask whether it just appeared.`,
        confirmLabel: 'I respawned',
      });
      if (!yes) {
        setStatus(`${label} canceled; nothing was sent to Roblox.`);
        return null;
      }
      // Without the reset the host would only refuse again; the reason is already on screen.
      if (!(await respawnedCharacter())) return null;
      return again({}, 'Checking the Roblox camera…');
    }
    if (action === 'blocked') {
      setStatus(`${label}: camera blocked for this map. ${reason}`);
      toast(`${label} cannot be captured: camera blocked. ${reason}`, 'warn', 7000);
      return null;
    }
    const code = String(result.code || 'error');
    const text = `${label} failed: ${HOST_CODE_TEXT[code] || `${reason} (${code})`}`;
    setStatus(text);
    toast(text, 'error', 7000);
    return null;
  }

  // "I respawned": the session of the camera is forgotten, so the next capture asks again. The host answers "true" or
  // "false" (the session file could not be removed).
  async function respawnedCharacter() {
    let done = false;
    let why = '';
    try {
      ensureHost();
      done = String(await ahk.RespawnedCamera()).toLowerCase() === 'true';
    } catch (err) {
      why = `: ${err.message || err}`;
    }
    if (!done) {
      const text = `The camera session could not be reset${why}. Nothing was sent to Roblox; try “I respawned” again.`;
      setStatus(text);
      toast(text, 'error', 5600);
      return false;
    }
    setStatus('Camera session reset. The next capture or replay will ask whether your character just appeared.');
    return true;
  }

  // Functional warnings of the open strategy about the camera (shown once each): blocked map, a 1090 strategy without
  // the border of a capture, and raw-coordinate commands on a client that is not the one the strategy was made for.
  function cameraWarnings() {
    const d = state.doc;
    if (!d) return [];
    const out = [];
    const policy = d.cameraPolicy;
    if (policy && policy.blocked)
      out.push(`Camera blocked for ${d.mapName || 'this map'}: it cannot be captured or replayed. ${policy.reason || ''}`.trim());
    if (!state.calibrationWorld && Number(d.strategyHeight) === 1090 && windowBorder().approximate)
      out.push(
        'This strategy uses the window height (1090) and the image has no saved window border, so marker positions are approximate. Capture the map again to save the exact border.',
      );
    const rawNames = (d.spatialActions || []).map((a) => a.command).filter((c) => MacroCoords.commandRule(c).mode === 'raw');
    const cw = Number(state.map?.clientW) || 0;
    const ch = Number(state.map?.clientH) || 0;
    if (rawNames.length && cw > 0 && ch > 0) {
      const mismatch = MacroCoords.rawMismatch(Number(d.strategyWidth), Number(d.strategyHeight), cw, ch);
      if (mismatch.displaced) out.push(`${rawNames.length} raw-coordinate command${rawNames.length === 1 ? '' : 's'}: ${mismatch.reason}`);
    }
    return out;
  }

  function announceCameraWarnings() {
    const list = cameraWarnings();
    els.mapImageInfo.title = list.join('\n');
    for (const text of list) {
      if (state.cameraWarned.has(text)) continue;
      state.cameraWarned.add(text);
      toast(text, 'warn', 7000);
    }
  }

  function setMapPayload(jsonText, options = {}) {
    let payload;
    try {
      payload = typeof jsonText === 'string' ? JSON.parse(jsonText) : jsonText;
    } catch {
      return;
    }
    if (!payload || !payload.dataUrl) return;
    // A zone preview was detected on the image that was on screen: with another image it means nothing.
    if (state.zones.pending && state.map && state.map.dataUrl !== payload.dataUrl) discardZonesPending();
    if (payload.dataUrl !== state.calibration.baseUrl && payload.dataUrl !== state.calibration.manualUrl) dropCalibration();
    state.map = payload;
    mapSerial += 1;
    state.mapMissingReason = '';
    updateMapMissing();
    els.mapImage.src = payload.dataUrl;
    els.mapImage.hidden = false;
    els.world.classList.remove('no-map');
    const quality = payload.lossless ? 'lossless' : 'lossy';
    const label = payload.mapName || selectedMapName() || payload.name || 'Map';
    const imageState =
      payload.cameraState === 'outdated' ? ' • Outdated capture' : payload.cameraState === 'unverified' ? ' • not verified' : '';
    els.mapImageInfo.textContent = `${payload.format || 'image'} • ${quality} • ${payload.source || 'file'}${imageState}`;
    if (payload.cameraState === 'outdated') {
      setStatus(
        `Outdated capture of ${label}: it was not made with the camera, movement or zoom of this macro. It is shown for reference only; capture the map again.`,
      );
    } else if (payload.cameraState === 'unverified') {
      setStatus(`Map loaded: ${label} (${quality}) • not verified: it was not captured by the Lab, so alignment is not guaranteed.`);
    } else {
      setStatus(`Map loaded: ${label} (${quality})${options.fromCache ? ' • memory cache' : ''}.`);
    }
    setViewportLoading(false);
    renderDocBar();
    if (state.doc) {
      refreshGeometryVisuals();
      state.doc.placements.forEach((p, index) => updateMarkerPosition(index, state.markerEls[index], p));
      refreshActionGeometry();
      announceCameraWarnings();
      refreshZonesForMap();
    }
  }

  // Asks before unsaved work (including raw code edits that were never applied) is thrown away.
  async function confirmDiscard(options = {}) {
    if (!state.doc || !(state.dirty || state.codeEdited)) return true;
    return askConfirm({
      title: options.title || 'Discard unsaved changes?',
      body:
        options.body ||
        `${state.doc.name || 'This strategy'} has unsaved changes, including any raw code edits that were not applied. They are lost unless you save first.`,
      confirmLabel: options.confirmLabel || 'Discard changes',
      danger: true,
    });
  }

  function hasUnsavedWork() {
    return Boolean(state.doc) && (state.dirty || state.codeEdited);
  }

  // Everything that replacing the open document would lose, as one value that can be compared later.
  function workSnapshot() {
    return JSON.stringify([openDocId(), renderText(), state.codeEdited ? els.codeArea.value : null, halfTyped()]);
  }

  let openTurn = 0;
  // "Reading strategy…" is on screen for a read that may have been replaced: whoever ends the open must take it away.
  let readingShown = false;

  // Opens a file. The host only reads it (OpenStrategyPath) and the open document stays as it is until CommitOpen; what
  // the user did while the host was reading is asked about before it is replaced. Only the last request goes on.
  async function openFile(path) {
    const turn = ++openTurn;
    const superseded = () => turn !== openTurn;
    const wanted = String(path || '');
    const stay = () => {
      if (superseded()) return;
      if (readingShown) {
        readingShown = false;
        setViewportLoading(false);
      }
      setStatus(hasUnsavedWork() ? 'Open canceled. Your changes are still here.' : 'Open canceled.');
    };
    try {
      ensureHost();
      // The open file may turn out to be the same on disk, and then nothing is lost: that is known after reading it.
      let agreed = null;
      await confirmField();
      await settleEdits();
      if (superseded()) return undefined;
      if (!sameFilePath(wanted, state.doc?.path)) {
        agreed = workSnapshot();
        if (!(await confirmDiscard())) return stay();
        if (superseded()) return undefined;
      }

      setStatus('Opening strategy…');
      setViewportLoading(true, 'Reading strategy…');
      readingShown = true;
      const answer = parseHostJson(await ahk.OpenStrategyPath(wanted));
      if (superseded()) return undefined;
      readingShown = false;
      setViewportLoading(false);
      if (!answer.ok || !answer.doc) throw new Error(hostErrorText(answer, 'The strategy could not be read.'));

      const doc = answer.doc;
      const reload = sameFilePath(doc.path || wanted, state.doc?.path);
      const sameOnDisk = reload && String(doc.text ?? '') === state.savedText;
      if (sameOnDisk && !state.notCommitted) {
        setStatus(`${state.doc.name || 'This strategy'} is already open and did not change on disk.${hasUnsavedWork() ? ' Your unsaved changes are still here.' : ''}`);
        return undefined;
      }
      if (reload && !sameOnDisk) {
        agreed = workSnapshot();
        const yes = await askConfirm({
          title: 'This strategy changed on disk',
          body: `${state.doc.name || 'This strategy'} is open, and the file on disk is different from the version you opened or saved. Reloading it replaces what is open, with its undo history${hasUnsavedWork() ? ' and your unsaved changes' : ''}.`,
          confirmLabel: 'Reload from disk',
          danger: true,
        });
        if (!yes) return stay();
      }
      for (;;) {
        await confirmField();
        await settleEdits();
        if (superseded()) return undefined;
        if (!hasUnsavedWork() || workSnapshot() === agreed) break;
        agreed = workSnapshot();
        if (!(await confirmDiscard())) return stay();
      }
      await commitDocument(doc);
    } catch (err) {
      if (superseded()) return undefined;
      readingShown = false;
      setViewportLoading(false);
      setStatus(`Open failed: ${err.message || err}`);
      toast(`Open failed: ${err.message || err}`, 'error');
    }
    return undefined;
  }

  // The stamp the host put on a cached image ("" when there is none: it is then never used to save a read).
  function stampOf(text) {
    if (!text) return '';
    try {
      const stamp = (typeof text === 'string' ? JSON.parse(text) : text).stamp;
      return typeof stamp === 'string' ? stamp : '';
    } catch {
      return '';
    }
  }

  // The host and the interface change document in the same step: nothing may be awaited between CommitOpen and
  // loadStrategy. The image of the map comes with the answer (unless the stamp says the one in memory is current).
  async function commitDocument(doc) {
    // The key of the image of the document that is about to open, known before it is loaded: the host must be asked
    // first, and the stamp of the image already in memory goes with the question so it does not send it again.
    const wantedMap = String(doc.mapCanonical || doc.mapName || '').trim();
    const wantedKey = wantedMap ? `${wantedMap}|${mapMoveKey(wantedMap, doc)}` : '';
    const known = wantedKey ? state.mapPayloadCache.get(wantedKey) : undefined;
    // Noted now: if the version of this key moved when the answer arrives, a newer open, capture, import or tour got there first.
    const version = wantedKey ? bumpMapVersion(wantedKey) : 0;
    let answer;
    try {
      answer = Promise.resolve(ahk.CommitOpen(doc.docId, stampOf(known)));
    } catch (err) {
      answer = Promise.reject(err);
    }
    answer = answer.then(parseHostJson).catch((err) => ({ ok: false, code: 'bridge', error: String(err.message || err) }));
    let loadError = '';
    try {
      loadStrategy(doc, { mapWithCommit: true });
    } catch (err) {
      loadError = String(err.message || err);
    }
    const ticket = mapTicket();
    // The image in memory is painted at once; the host only says whether it is still the right one.
    let paintedFromCache = false;
    if (known && !loadError && ticket.key === wantedKey) {
      setMapPayload(known, { fromCache: true });
      paintedFromCache = Boolean(state.map);
    }
    if (ticket.mapName && !loadError && !paintedFromCache) setViewportLoading(true, `Loading ${ticket.mapName}…`);
    const commit = await answer;
    const map = commit.ok && commit.map ? (typeof commit.map === 'string' ? commit.map : JSON.stringify(commit.map)) : '';
    // Always under the key of the document that was asked for: after a failed load the ticket may be the previous one's.
    const newest = Boolean(wantedKey) && mapVersion(wantedKey) === version;
    if (map && newest) cacheMapPayload(wantedKey, map);
    // The host looked and there is no image for this map and movement: what is remembered is not true any more.
    else if (commit.ok && !commit.mapError && !commit.mapSame && newest) dropMapPayload(wantedKey);
    if (ticket.docId !== openDocId()) return;
    if (ticketIsCurrent(ticket)) setViewportLoading(false);

    if (!commit.ok || loadError) {
      state.notCommitted = true;
      const why = loadError || hostErrorText(commit, 'The host did not accept it.');
      els.openNoticeBody.textContent = `${why} Overwrite is blocked for this strategy: open it again to be able to save it.`;
      els.openNotice.hidden = false;
      setStatus(`The strategy was not opened completely: ${why}`);
      syncControls();
      if (loadError) return;
    }
    // Something newer than this answer is in the cache: what is on screen and in memory is the better one.
    if (!ticketIsCurrent(ticket) || (wantedKey && !newest)) return;
    if (map) setMapPayload(map);
    else if (!ticket.mapName) setMapMissing(NO_MAP_NAME_TEXT);
    else if (commit.ok && commit.mapSame === true) {
      // The host confirms the picture in memory; paint it only if something took it off meanwhile.
      const text = state.mapPayloadCache.get(ticket.key);
      if (!state.map && text) setMapPayload(text, { fromCache: true });
      else if (!state.map) await loadSelectedMap({ silent: true });
    } else if (!commit.ok) {
      if (!paintedFromCache) await loadSelectedMap({ silent: true });
    } else if (commit.mapError) {
      // The picture from this session is still the best there is: say what went wrong without taking it away.
      if (paintedFromCache && state.map) {
        setStatus(mapReadErrorText(commit.mapError));
        toast(mapReadErrorText(commit.mapError), 'warn', 6000);
      } else showNoMapImage(mapReadErrorText(commit.mapError));
    } else {
      showNoMapImage(noMapImageText(ticket.mapName));
      announceNoMapImage(ticket.mapName);
    }
  }

  // ---- the Open menu: Browse files…, a search box and the strategies of ahk.ListStrategies, grouped ----
  const OPEN_GROUPS = [
    ['recent', 'Recent'],
    ['folder', 'Same folder'],
    ['macro', 'Macro strategies'],
  ];
  // What the host said the last time (kept to show while the next answer comes), the opening it belongs to and the rows on screen.
  const openMenuState = { groups: null, unavailable: false, turn: 0, rows: [] };

  const normPath = (value) => String(value || '').replace(/\//g, '\\').toLowerCase();

  // A file that is in several groups is shown only in the first one (Recent, Same folder, Macro strategies).
  function openMenuGroups() {
    const seen = new Set();
    const out = [];
    for (const [id, fallback] of OPEN_GROUPS) {
      const group = (openMenuState.groups || []).find((g) => g && g.id === id);
      const items = [];
      for (const it of Array.isArray(group?.items) ? group.items : []) {
        const key = normPath(it && it.path);
        if (!key || seen.has(key)) continue;
        seen.add(key);
        items.push(it);
      }
      out.push({ label: String(group?.label || fallback), items });
    }
    return out;
  }

  function renderOpenMenu() {
    const q = els.openSearch.value.trim().toLowerCase();
    const list = els.openMenuList;
    list.replaceChildren();
    openMenuState.rows = [];
    const note = (text, role) => {
      const div = document.createElement('div');
      div.className = 'map-empty';
      if (role) div.setAttribute('role', role);
      div.textContent = text;
      list.appendChild(div);
    };
    if (openMenuState.unavailable) return note('The strategy list is not available.');
    if (!openMenuState.groups) return note('Loading…', 'status');
    let count = 0;
    for (const group of openMenuGroups()) {
      const items = group.items.filter((it) => !q || `${it.name || ''} ${it.map || ''}`.toLowerCase().includes(q));
      if (!items.length) continue;
      const title = document.createElement('div');
      title.className = 'map-group';
      title.textContent = group.label;
      list.appendChild(title);
      for (const it of items) {
        count++;
        const current = sameFilePath(it.path, state.doc?.path);
        const option = document.createElement('button');
        option.type = 'button';
        option.className = `map-option open-option${current ? ' active' : ''}`;
        option.setAttribute('role', 'option');
        option.setAttribute('aria-selected', String(current));
        if (current) option.setAttribute('aria-current', 'true');
        option.title = String(it.path || '');
        const mark = document.createElement('span');
        mark.className = 'open-mark';
        mark.setAttribute('aria-hidden', 'true');
        mark.textContent = current ? '✓' : '';
        option.appendChild(mark);
        const name = document.createElement('span');
        name.className = 'map-option-name';
        name.textContent = String(it.name || it.path);
        option.appendChild(name);
        const map = document.createElement('span');
        map.className = 'open-map';
        map.textContent = it.map ? String(it.map) : 'No map';
        option.appendChild(map);
        option.addEventListener('click', () => chooseStrategy(it));
        list.appendChild(option);
        openMenuState.rows.push({ el: option, item: it, current });
      }
    }
    if (!count) note(q ? 'No strategies match.' : 'No strategies found.');
  }

  // The list is asked for on every opening (the host keeps it cached). An answer that comes after a newer opening is dropped.
  async function loadOpenMenu() {
    const turn = ++openMenuState.turn;
    let groups = null;
    try {
      ensureHost();
      if (typeof ahk.ListStrategies !== 'function') throw new Error('no list');
      const answer = parseHostJson(await ahk.ListStrategies());
      if (answer.ok && Array.isArray(answer.groups)) groups = answer.groups;
    } catch { }
    if (turn !== openMenuState.turn) return;
    openMenuState.groups = groups || null;
    openMenuState.unavailable = !groups;
    if (els.openMenu.hidden) return;
    // The repaint replaces the rows: a focus that was on one goes to the row of the same file, or to the search.
    const had = openMenuState.rows.find((r) => r.el === document.activeElement);
    renderOpenMenu();
    if (had) (openMenuState.rows.find((r) => sameFilePath(r.item.path, had.item.path))?.el || els.openSearch).focus();
  }

  function toggleOpenMenu(force) {
    const open = typeof force === 'boolean' ? force : els.openMenu.hidden;
    if (open) closeMenus();
    els.openMenu.hidden = !open;
    els.openBtn.setAttribute('aria-expanded', String(open));
    if (!open) return;
    openMenuState.unavailable = false;
    els.openSearch.value = '';
    renderOpenMenu();
    requestAnimationFrame(() => {
      if (!els.openMenu.hidden) els.openSearch.focus();
    });
    loadOpenMenu();
  }

  // What the arrows walk, top to bottom: Browse files…, the search box and the rows.
  const openMenuRing = () => [els.openBrowseBtn, els.openSearch, ...openMenuState.rows.map((r) => r.el)];
  const inOpenMenu = (el) => el === els.openBtn || openMenuRing().includes(el) || els.openWrap.contains(el) || els.openMenu.contains(el);

  // True when the key was one of the menu's (the caller then stops). Enter and Space on a button are the button's own.
  function openMenuKey(ev) {
    if (ev.ctrlKey || ev.altKey || ev.metaKey) return false;
    const ring = openMenuRing();
    // The page itself or a dead spot of the menu (a group title, the background) must not leave the menu deaf to the keyboard.
    const t = ev.target;
    const loose = !els.openMenu.hidden && (!t || t === document.body || t === document.documentElement || (inOpenMenu(t) && t !== els.openBtn && !ring.includes(t)));
    if (loose && (ev.key === 'Escape' || ev.key === 'ArrowDown' || ev.key === 'ArrowUp')) {
      ev.preventDefault();
      if (ev.key === 'Escape') {
        toggleOpenMenu(false);
        els.openBtn.focus();
      } else els.openSearch.focus();
      return true;
    }
    if (ev.target === els.openBtn && els.openMenu.hidden) {
      if (ev.key !== 'ArrowDown' && ev.key !== 'ArrowUp') return false;
      ev.preventDefault();
      toggleOpenMenu(true);
      return true;
    }
    if (!ring.includes(ev.target) && ev.target !== els.openBtn) return false;
    if (ev.key === 'Escape') {
      ev.preventDefault();
      toggleOpenMenu(false);
      els.openBtn.focus();
      return true;
    }
    if (ev.key === 'ArrowDown' || ev.key === 'ArrowUp') {
      ev.preventDefault();
      const at = ring.indexOf(ev.target);
      const step = ev.key === 'ArrowDown' ? 1 : -1;
      ring[at < 0 ? 0 : (at + step + ring.length) % ring.length].focus();
      return true;
    }
    if (ev.key === 'Enter' && ev.target === els.openSearch) {
      // A held Enter must not open what the first one showed.
      if (ev.repeat) return true;
      if (openMenuState.rows.length === 1) {
        ev.preventDefault();
        chooseStrategy(openMenuState.rows[0].item);
      }
      return true;
    }
    return false;
  }

  // Same path as Open: requestOpen refuses while maps are being captured, then openFile asks about unsaved changes.
  async function chooseStrategy(it) {
    const current = sameFilePath(it && it.path, state.doc?.path);
    toggleOpenMenu(false);
    els.openBtn.focus();
    if (current || opening) return;
    opening = true;
    const done = busy(els.openBtn, 'Opening…');
    try {
      await requestOpen(String(it.path || ''));
    } catch (err) {
      setStatus(`Open failed: ${err.message || err}`);
      toast(`Open failed: ${err.message || err}`, 'error');
    } finally {
      opening = false;
      done();
      // busy() disabled the button that had the focus: it gets it back unless the user went somewhere else meanwhile
      if (!document.activeElement || document.activeElement === document.body) els.openBtn.focus();
    }
  }

  // One open from the user at a time (a row, Browse files… or Ctrl+O): a second busy() would keep "Opening…" and disabled.
  let opening = false;

  async function openStrategy() {
    if (opening) return;
    opening = true;
    toggleOpenMenu(false);
    const done = busy(els.openBtn, 'Opening…');
    try {
      ensureHost();
      const picked = await ahk.PickStrategyPath();
      if (!picked) {
        setStatus('Open canceled.');
        return;
      }
      await openFile(picked);
    } catch (err) {
      setStatus(`Open failed: ${err.message || err}`);
      toast(`Open failed: ${err.message || err}`, 'error');
    } finally {
      opening = false;
      done();
    }
  }

  // The host forwards every strategy opened from outside (--strategy, the macro's button): nothing was replaced yet.
  async function requestOpen(path) {
    if (mapTour?.running()) {
      notify('The strategy was not opened: the maps are being captured. Open it again when that ends.', 'warn');
      return;
    }
    await openFile(path);
  }

  // options.mapWithCommit: the image of the map comes with the answer of CommitOpen, so the library is not read here.
  function loadStrategy(payload, options = {}) {
    if (typeof payload === 'string') payload = JSON.parse(payload);
    if (!Array.isArray(payload.placements)) payload.placements = [];
    if (!Array.isArray(payload.requiredTowers)) payload.requiredTowers = [];
    payload.spatialActions = spatialActionsFromText(payload.text || '');

    // Whatever was being asked about the previous document (Overwrite, Close, Open) is answered "no".
    settleConfirm(false);
    hideSaveNotice();
    stopReplayPolling();
    stopCalibrationPolling();
    endPick();
    cancelDrags();
    // What was half typed belongs to the strategy that goes away: first so that nothing sends it, then with the new one painted.
    dropDrafts();
    closeZonesDialog();
    resetEditorMode();
    state.doc = payload;
    state.savedText = String(payload.text || '');
    pendingEdits.clear();
    state.notCommitted = false;
    els.openNotice.hidden = true;
    state.mapMissingReason = '';
    state.activeSlot = 0;
    state.selectedIndex = -1;
    state.selectedActionIndex = -1;
    state.dirty = false;
    state.map = null;
    state.cameraWarned = new Set();
    state.selectedMap = String(payload.mapCanonical || payload.mapName || '');
    state.collisionSet = new Set();
    state.collisionPairs = new Set();
    state.tightSet = new Set();
    state.zoneSet = new Set();
    state.pairInfo = null;
    state.view = null;
    state.calibrationWorld = null;
    state.geometry = payload.geometry || null;
    state.mapMissingHidden = false;
    clearKeepOut();
    resetZones();
    // A portrait depends on the tower and the macro folder, not on the document: only the ones that were not found are asked again.
    for (const [name, data] of [...state.portraitCache]) if (!data) state.portraitCache.delete(name);
    resetReplayState();
    payload.placements.forEach((p) => {
      p.replayFailed = false;
    });

    // A marking left half way: its panel goes back before its state is cleared (the new document has no marks to show).
    leaveMarksPanel();
    state.calibration.marking = false;
    state.calibration.marks = [];
    state.calibration.sessionPath = '';
    state.calibration.baselinePath = '';
    state.calibration.manualPath = '';
    state.calibration.clientWidth = 0;
    state.calibration.clientHeight = 0;
    state.calibration.autoPreparing = false;
    state.calibration.autoPreparedPath = '';
    state.calibration.macroVersion = '';
    state.calibration.cameraContract = '';
    state.calibration.solved = null;
    state.calibration.fit = null;
    state.calibration.baseUrl = '';
    state.calibration.manualUrl = '';
    state.calibration.basePixels = null;
    state.calibration.manualPixels = null;
    state.calibration.capture = null;
    document.body.classList.remove('marking');
    els.calibrationMarkHud.hidden = true;

    setViewportLoading(false);
    els.world.hidden = false;
    els.emptyState.hidden = true;
    els.viewport.classList.remove('is-empty');
    const world = worldSize();
    els.world.style.width = `${world.width}px`;
    els.world.style.height = `${world.height}px`;
    clearMapVisual();

    els.resolutionInfo.textContent = `${payload.strategyWidth} × ${payload.strategyHeight}${payload.hasExplicitDimensions === false ? ' • macro default' : ''}`;
    els.mapInfo.textContent = payload.mapName || '—';
    els.mapImageInfo.textContent = 'Not cached';
    els.encodingInfo.textContent = payload.encoding || '—';
    els.fileInfo.textContent = payload.path ? pathTail(payload.path) : '—';
    els.fileInfo.title = payload.path || '';
    rebuildView();
    renderGeometryInfo();

    buildLayerOptions();
    buildRanges();
    buildFootprints();
    buildMarkers();
    buildActionLayer();
    refreshLineCheck();
    applyLayerFilter();
    syncReplayRows();
    updateReplaySummary();
    recomputeCollisions();
    renderCalibrationMarks();
    updateCalibrationControls();
    clearSelection();
    updateMapMissing();
    session.reset();
    refreshSteps(true);
    dropDrafts();
    showRailPanel('steps');
    setDirty(false);
    renderDocBar();
    syncCodeEditor();
    requestAnimationFrame(() => fitWorld(true));

    const loadout = new Set(payload.requiredTowers.filter(Boolean).map((x) => String(x).toLowerCase())).size;
    setStatus(`Loaded ${payload.placements.length} placement${payload.placements.length === 1 ? '' : 's'}.`);
    if (loadout > 5)
      toast(`This strategy declares ${loadout} required towers; normal TDS loadouts hold 5.`, 'warn', 5200);
    if (payload.hasExplicitDimensions === false) {
      toast(
        'Strategy width/height metadata is missing. The macro reads it as 1920×1090 (window height), and so does this editor.',
        'info',
        6500,
      );
    }

    refreshPortraitStatus().then(updateHealth);
    populateCalibrationTowerOptions();
    syncControls();
    const ticket = mapTicket();
    const listed = refreshMapCatalog(documentMapName());
    if (!options.mapWithCommit) listed.then(() => ticketIsCurrent(ticket) && ensureMapBackground(ticket.mapName));

    if (String(payload.strategyLabMode || '').toLowerCase() === 'sandbox-calibration') {
      window.setTimeout(() => state.doc === payload && openCalibration({ autoPrepare: true }), 220);
    }
  }

  function renderDocBar() {
    const doc = state.doc;
    els.docName.textContent = doc?.name || 'No strategy loaded';
    els.docName.title = doc?.path || '';
    const map = selectedMapName();
    els.docMap.textContent = doc ? map || 'no map' : '';
  }

  function buildLayerOptions() {
    const options = [{ value: 0, label: 'All placements' }];
    const seen = new Set();
    for (const p of state.doc.placements) {
      const slot = Number(p.slot) || 0;
      if (slot <= 0 || seen.has(slot)) continue;
      seen.add(slot);
      const tower = state.doc.requiredTowers[slot - 1] || p.towerName || '';
      options.push({ value: slot, label: `Slot ${slot}${tower ? ` — ${tower}` : ''}` });
    }
    options.sort((a, b) => a.value - b.value);
    els.layerSelect.replaceChildren(
      ...options.map((o) => {
        const el = document.createElement('option');
        el.value = String(o.value);
        el.textContent = o.label;
        return el;
      }),
    );
    // The filter stays while its slot has a placement.
    if (!options.some((o) => o.value === state.activeSlot)) state.activeSlot = 0;
    els.layerSelect.value = String(state.activeSlot);
  }

  // ---- coordinates: the rules of the macro (macro-coords.js) ----
  // The canvas is the reference client of the strategy (W x 1009 for a window height of 1090). Markers are drawn with
  // MacroCoords.toCanvas and every drag or typed edit goes back through MacroCoords.fromCanvas, so what the editor shows
  // is where the macro lands the click, and moving a point and undoing it leaves the same numbers.
  function worldSize() {
    const d = state.doc;
    if (!d) return { width: 1920, height: 1009 };
    if (state.calibrationWorld) return state.calibrationWorld;
    return MacroCoords.canvasSize(Number(d.strategyWidth), Number(d.strategyHeight));
  }

  // The movement that counts on a map: the one of the strategy, except on the maps where the macro never applies it (Simplicity).
  // The one place of the interface that decides it, for the map that is asked about and not for the one of the document.
  function mapMoveKey(mapName = selectedMapName(), doc = state.doc) {
    const entry = state.mapCatalog.find((m) => String(m.name) === mapName);
    const own = String(doc?.mapCanonical || doc?.mapName || '').trim();
    const ignores = entry && 'ignoresMove' in entry ? entry.ignoresMove : mapName === own && doc?.cameraPolicy?.ignoresMove;
    return ignores ? 'nomove' : String(doc?.moveKey || 'nomove');
  }

  function mapCacheKey(mapName) {
    return `${mapName}|${mapMoveKey(mapName)}`;
  }

  // The window border the macro takes off a 1920x1090 strategy: the one saved with the capture, or approximate.
  function windowBorder() {
    const m = state.map;
    const x = m && m.borderX != null ? Number(m.borderX) : NaN;
    const y = m && m.borderY != null ? Number(m.borderY) : NaN;
    if (Number.isFinite(x) && Number.isFinite(y)) return { x, y, approximate: false };
    return { x: 8, y: 31, approximate: true };
  }

  function imageClientOptions() {
    return { clientW: Number(state.map?.clientW) || 0, clientH: Number(state.map?.clientH) || 0 };
  }

  function commandOf(p) {
    return String(p?.command || 'SpawnTower');
  }

  function strategyToCanvas(p) {
    const d = state.doc;
    if (!d || state.calibrationWorld) return { x: Number(p.x), y: Number(p.y) };
    const border = windowBorder();
    return MacroCoords.toCanvas(commandOf(p), Number(p.x), Number(p.y), Number(d.strategyWidth), Number(d.strategyHeight), border.x, border.y, imageClientOptions());
  }

  // A point of the canvas (already without the calibration offset) back to the numbers of the strategy.
  function canvasToStrategy(x, y, command = 'SpawnTower') {
    const d = state.doc;
    const size = worldSize();
    // The right and the bottom edge of the canvas are one pixel outside: the last valid one depends on the command.
    if (state.calibrationWorld) return { x: Math.round(clamp(Number(x), 0, size.width - 1)), y: Math.round(clamp(Number(y), 0, size.height - 1)) };
    const border = windowBorder();
    const client = [Number(d.strategyWidth), Number(d.strategyHeight), border.x, border.y, imageClientOptions()];
    const at = MacroCoords.fromCanvas(command, clamp(Number(x), 0, size.width), clamp(Number(y), 0, size.height), ...client);
    const b = MacroCoords.boundsFor(command, ...client);
    return b ? { x: clamp(at.x, b.minX, b.maxX), y: clamp(at.y, b.minY, b.maxY) } : at;
  }

  function displayPoint(p) {
    return strategyToCanvas(p);
  }

  function catalogFootprint(p) {
    return clamp(Number(p?.footprint) || 1.5, 0.25, 4);
  }
  function effectiveFootprint(p) {
    return clamp(Number(p?.footprintOverride ?? catalogFootprint(p)), 0.25, 4);
  }

  function rangeLevels(p) {
    const levels = Array.isArray(p?.rangeLevels) ? p.rangeLevels.map(Number).filter(Number.isFinite) : [];
    return levels;
  }

  function upgradeLevel(p) {
    const levels = rangeLevels(p);
    if (!levels.length) return 0;
    const requested = Number(p?.upgradeLevel ?? 0);
    return clamp(Math.round(Number.isFinite(requested) ? requested : 0), 0, levels.length - 1);
  }

  function rangeStuds(p) {
    const levels = rangeLevels(p);
    if (!levels.length) return Number(p?.rangeStuds) || 0;
    return levels[upgradeLevel(p)] || 0;
  }

  // The range the game panel shows: the base range plus the bonus of the tower's boosts (Range bonus %).
  function rangeShown(p) {
    const base = rangeStuds(p);
    if (!(base > 0)) return 0;
    return GroundGeometry.effectiveRange(base, state.rangeBonus) || base;
  }

  function rangeKnown(p) {
    const status = String(p?.rangeStatus || 'unknown').toLowerCase();
    return rangeStuds(p) > 0 && (status === 'wiki-exact' || status === 'wiki-partial');
  }

  // ---- ground model: GroundView decides what exists, this file only draws it ----
  const SVG_NS = 'http://www.w3.org/2000/svg';
  const TOWER_NAME = (p) => p?.towerName || `Slot ${p?.slot}`;

  function prefGet(key) {
    try {
      return window.localStorage ? window.localStorage.getItem(key) : null;
    } catch {
      return null;
    }
  }

  function prefSet(key, value) {
    try {
      if (window.localStorage) window.localStorage.setItem(key, String(value));
    } catch { }
  }

  function parseBonus(value) {
    const n = Number(value);
    return Number.isFinite(n) ? Math.round(clamp(n, 0, 100) * 10) / 10 : 0;
  }

  function svgEl(tag, className) {
    const el = document.createElementNS(SVG_NS, tag);
    if (className) el.setAttribute('class', className);
    return el;
  }

  // SVG shapes get their tooltip from a <title> child, not from the title attribute.
  function svgTip(el, text) {
    let t = el.firstChild;
    if (!t || String(t.tagName).toLowerCase() !== 'title') {
      t = svgEl('title');
      el.replaceChildren(t);
    }
    t.textContent = text;
  }

  // The client of the image on screen: its capture client, else its own size, else null (the canvas is used).
  function referenceClientNow() {
    const m = state.map;
    const w = Number(m?.clientW) || Number(els.mapImage?.naturalWidth) || 0;
    const h = Number(m?.clientH) || Number(els.mapImage?.naturalHeight) || 0;
    return w > 0 && h > 0 ? { width: w, height: h } : null;
  }

  function rebuildView() {
    if (!state.doc) {
      state.view = null;
      return;
    }
    state.heightInfo = GroundView.resolveHeight(state.geometry, state.geometry?.zoomInSteps);
    state.view = GroundView.create({ canvas: worldSize(), client: referenceClientNow(), cameraHeight: state.heightInfo.value });
    state.viewId += 1;
    state.pathCache = new Map();
    const box = `0 0 ${state.view.client.width} ${state.view.client.height}`;
    for (const layer of [els.zoneLayer, els.rangeLayer, els.safeLayer, els.footprintLayer, els.ghostLayer]) {
      layer.setAttribute('viewBox', box);
      layer.setAttribute('preserveAspectRatio', 'none');
    }
  }

  function renderGeometryInfo() {
    const h = state.heightInfo || GroundView.resolveHeight(null, 0);
    els.geometryInfo.textContent = `${h.value.toFixed(2)} studs`;
    if (h.origin === 'calibrated') {
      const res = Number.isFinite(h.residual) ? `${h.residual.toFixed(2)} px median error` : 'measured';
      els.geometryInfo.title = `Camera height measured by Calibration • ${res}${Number.isFinite(h.rings) ? ` • ${h.rings} rings` : ''}`;
      els.geometryConfidenceInfo.textContent = `calibrated${Number.isFinite(h.residual) ? ` • ${h.residual.toFixed(2)} px` : ''}`;
    } else if (h.origin === 'estimated') {
      els.geometryInfo.title = 'Estimated for the zoom of this map (one step closer). Run Calibration to measure it.';
      els.geometryConfidenceInfo.textContent = 'estimated (map zoom)';
    } else {
      els.geometryInfo.title = 'Height of the standard camera. Run Calibration to measure this client.';
      els.geometryConfidenceInfo.textContent = 'standard camera';
    }
    const warning = String(state.geometry?.warning || '');
    if (warning && !state.cameraWarned.has(warning)) {
      state.cameraWarned.add(warning);
      toast(warning, 'warn', 7000);
    }
  }

  // A tower the replay could not place is not on the map of the game, so it takes no room from the others (NaN). The one
  // in hand (`active`) is being put somewhere to fix that: it has its footprint, or it could not be spaced or snapped.
  function itemOf(p, id, active = false) {
    const at = strategyToCanvas(p);
    return { x: at.x, y: at.y, footprint: p.replayFailed && !active ? NaN : effectiveFootprint(p), plane: p.placementType, id };
  }

  // A ring around a tower as an SVG path in client pixels. Cached: moving one tower recomputes only that one.
  function ringPath(p, studs) {
    const view = state.view;
    if (!view || !(studs > 0)) return '';
    const at = strategyToCanvas(p);
    const key = `${state.viewId}|${at.x.toFixed(2)},${at.y.toFixed(2)}|${studs.toFixed(3)}`;
    let d = state.pathCache.get(key);
    if (d === undefined) {
      d = view.ring(at, studs) || '';
      if (state.pathCache.size > 6000) state.pathCache.clear();
      state.pathCache.set(key, d);
    }
    return d;
  }

  function zoneMasks() {
    return state.view ? GroundView.usableZones(state.zones.byPlane, state.view.client) : {};
  }

  function placementInZone(p, masks) {
    if (!state.view || !masks || !(masks.ground || masks.cliff)) return false;
    const at = state.view.toClient(strategyToCanvas(p));
    return GroundView.zoneBlocked(masks, p.placementType, at.x, at.y);
  }

  const fmt1 = (n) => (Math.round(n * 10) / 10).toString();
  const fmt2 = (n) => (Math.round(n * 100) / 100).toString();

  // "Tower #a and Tower #b: overlap, N studs more needed" / "touching".
  function pairText(e) {
    const ps = state.doc.placements;
    const who = `${TOWER_NAME(ps[e.a])} #${e.a + 1} and ${TOWER_NAME(ps[e.b])} #${e.b + 1}`;
    return e.status === 'overlap' ? `${who}: overlap, ${fmt2(e.missing)} studs more needed` : `${who}: touching, no room to spare`;
  }

  function recomputeCollisions(liveIndex = -1) {
    if (!state.doc) return;
    const placements = state.doc.placements;
    const view = state.view;
    let list = [];
    if (view) {
      const items = placements.map((p, i) => itemOf(p, undefined, state.dragging?.index === i));
      if (liveIndex >= 0 && state.pairInfo) {
        list = state.pairInfo.list.filter((e) => e.a !== liveIndex && e.b !== liveIndex);
        list.push(...view.pairsFor(items, liveIndex));
      } else {
        list = view.pairs(items).list;
      }
    }
    const overlap = new Set();
    const tight = new Set();
    const keys = new Set();
    const tightKeys = new Set();
    for (const e of list) {
      if (e.status === 'overlap') {
        overlap.add(e.a);
        overlap.add(e.b);
        keys.add(`${e.a}:${e.b}`);
      } else {
        tight.add(e.a);
        tight.add(e.b);
        tightKeys.add(`${e.a}:${e.b}`);
      }
    }
    for (const i of overlap) tight.delete(i);

    const masks = zoneMasks();
    const inZone = new Set(state.zoneSet);
    if (liveIndex >= 0) inZone.delete(liveIndex);
    else inZone.clear();
    (liveIndex >= 0 ? [liveIndex] : placements.map((_, i) => i)).forEach((i) => {
      if (placements[i] && placementInZone(placements[i], masks)) inZone.add(i);
    });

    state.pairInfo = { list, overlaps: keys.size, tight: tightKeys.size };
    state.collisionPairs = keys;
    state.collisionSet = overlap;
    state.tightSet = tight;
    state.zoneSet = inZone;
    syncZoneIssues(liveIndex);
    state.footprintEls.forEach((el, i) => {
      el?.classList.toggle('collision', overlap.has(i));
      el?.classList.toggle('tight', tight.has(i));
      el?.classList.toggle('in-zone', inZone.has(i));
    });
    state.markerEls.forEach((el, i) => el?.classList.toggle('in-zone', inZone.has(i)));
    updateSummary();
    updateHealth();
  }

  function buildRanges() {
    els.rangeLayer.replaceChildren();
    state.rangeEls = state.doc.placements.map((p, index) => {
      const el = svgEl('path', 'range');
      el.dataset.index = String(index);
      els.rangeLayer.appendChild(el);
      styleRange(index, el, p);
      return el;
    });
    updateRangeVisibility();
  }

  function rangeIsVisible(index) {
    if (!state.doc) return false;
    const p = state.doc.placements[index];
    if (!p || !(rangeStuds(p) > 0)) return false;
    if (state.activeSlot !== 0 && Number(p.slot) !== state.activeSlot) return false;
    return state.rangesVisible || index === state.selectedIndex;
  }

  function updateRangeVisibility() {
    state.rangeEls.forEach((el, index) => {
      if (!el) return;
      const visible = rangeIsVisible(index);
      el.classList.toggle('hidden', !visible);
      el.classList.toggle('selected', index === state.selectedIndex);
      if (visible) updateRangePosition(index, el);
    });
  }

  function styleRange(index, element, placement) {
    const p = placement || state.doc?.placements[index];
    const el = element || state.rangeEls[index];
    if (!p || !el) return;
    el.classList.toggle('estimated', !rangeKnown(p));
    updateRangePosition(index, el, p);
  }

  // Hidden rings are not computed: they get their path when they become visible.
  function updateRangePosition(index, element, placement) {
    const p = placement || state.doc?.placements[index];
    const el = element || state.rangeEls[index];
    if (!p || !el) return;
    const studs = rangeShown(p);
    if (!(studs > 0) || !rangeIsVisible(index)) return;
    el.setAttribute('d', ringPath(p, studs));
    const base = rangeStuds(p);
    const bonus = state.rangeBonus > 0 ? ` → ${fmt2(studs)} with +${fmt1(state.rangeBonus)}%` : '';
    svgTip(el, `${TOWER_NAME(p)} • range ${fmt2(base)}${bonus} studs at level ${upgradeLevel(p)}`);
  }

  // Everything that depends on the camera, the image or the zones: rebuild the view and redraw.
  function refreshGeometryVisuals() {
    if (!state.doc) return;
    rebuildView();
    state.doc.placements.forEach((p, index) => {
      updateFootprintPosition(index, state.footprintEls[index], p);
      updateRangePosition(index, state.rangeEls[index], p);
    });
    renderZones();
    recomputeCollisions();
    renderGeometryInfo();
    if (state.selectedIndex >= 0) renderSelectedMeta();
  }

  function buildFootprints() {
    els.footprintLayer.replaceChildren();
    state.footprintEls = state.doc.placements.map((p, index) => {
      const el = svgEl('path', 'footprint');
      el.dataset.index = String(index);
      el.addEventListener('pointerdown', markerPointerDown);
      els.footprintLayer.appendChild(el);
      styleFootprint(index, el, p);
      return el;
    });
    els.footprintLayer.classList.toggle('off', !state.footprintsVisible);
  }

  function styleFootprint(index, el, p) {
    el.classList.toggle('estimated', !p.footprintKnown);
    el.classList.toggle('cliff', p.placementType === 'cliff');
    el.classList.toggle('both', p.placementType === 'both');
    el.classList.toggle('replay-failed', Boolean(p.replayFailed));
    svgTip(el, `${TOWER_NAME(p)} • footprint ${effectiveFootprint(p).toFixed(2)} studs • ${Object.hasOwn(p, 'footprintOverride') ? 'custom' : p.footprintStatus || 'estimated'} • drag to move`);
    updateFootprintPosition(index, el, p);
  }

  function updateFootprintPosition(index, element, placement) {
    const p = placement || state.doc?.placements[index];
    const el = element || state.footprintEls[index];
    if (!p || !el) return;
    el.setAttribute('d', ringPath(p, effectiveFootprint(p)));
  }

  // ---- safe zone: discs where the centre of the tower in hand cannot go ----
  function clearKeepOut() {
    window.clearTimeout(state.keepOutTimer);
    state.keepOutTimer = 0;
    state.keepOutIndex = -1;
    els.safeLayer.replaceChildren();
    els.zoneLayer.classList.remove('active');
  }

  // The towers a tower in hand must stay clear of: all of them but itself (except = its index, -1 for a new one).
  function otherTowers(except) {
    const others = [];
    (state.doc?.placements || []).forEach((q, i) => {
      if (i !== except && !q.replayFailed) others.push(itemOf(q, i));
    });
    return others;
  }

  function drawKeepOut(p, except) {
    els.safeLayer.replaceChildren(
      ...state.view.keepOut(itemOf(p, except, true), otherTowers(except)).map((disc) => {
        const el = svgEl('path', 'keepout');
        el.setAttribute('d', disc.path);
        return el;
      }),
    );
    els.zoneLayer.classList.toggle('active', Boolean(zoneMasks().ground || zoneMasks().cliff));
  }

  function showKeepOut(index) {
    const p = state.doc?.placements[index];
    if (!state.view || !p) return;
    drawKeepOut(p, index);
    state.keepOutIndex = index;
  }

  // After a keyboard move, an Add, a right click or typed coordinates the discs show for a moment, then go away.
  function flashKeepOut(index) {
    showKeepOut(index);
    window.clearTimeout(state.keepOutTimer);
    state.keepOutTimer = window.setTimeout(() => {
      if (!state.dragging) clearKeepOut();
    }, 2500);
  }

  // Free room of the selected tower: to the closest tower on its plane, and to the edge of a no-build zone.
  function clearanceInfo(index) {
    const view = state.view;
    const ps = state.doc?.placements;
    const p = ps?.[index];
    if (!view || !p) return { text: '—', title: '' };
    const others = [];
    const where = [];
    ps.forEach((q, i) => {
      if (i === index || q.replayFailed) return;
      others.push(itemOf(q));
      where.push(i);
    });
    const parts = [];
    const near = view.nearest(itemOf(p, undefined, true), others);
    if (near) {
      const j = where[near.index];
      parts.push(near.separation >= 0 ? `${fmt2(near.separation)} studs free to ${TOWER_NAME(ps[j])} #${j + 1}` : `overlaps ${TOWER_NAME(ps[j])} #${j + 1} by ${fmt2(-near.separation)} studs`);
    } else {
      parts.push('no other tower on its plane');
    }
    const zi = view.zoneInfo(itemOf(p, undefined, true), state.zones.byPlane);
    if (!zi) parts.push('no no-build zones for this image');
    else if (zi.state === 'unknown' || Number.isNaN(zi.edgeStuds)) parts.push('no-build: unknown here');
    else if (!Number.isFinite(zi.edgeStuds)) parts.push(zi.inZone ? 'inside a no-build zone' : 'no no-build edge on this image');
    else parts.push(zi.inZone ? `inside a no-build zone (edge ${fmt1(zi.edgeStuds)} studs away)` : `${fmt1(zi.edgeStuds)} studs to the no-build edge`);
    return { text: parts.join(' • '), title: parts.join('\n') };
  }

  // Dropped at `target` (canvas px): the nearest valid centre, tested on the position the strategy can really hold.
  // Returns { x, y (canvas), moved } or null when nothing is free within reach. Never touches another tower.
  function snapTower(p, except, target, command) {
    const view = state.view;
    if (!view || !p) return null;
    const quantize = (pt) => {
      const s = canvasToStrategy(pt.x, pt.y, command);
      return strategyToCanvas({ x: s.x, y: s.y, command });
    };
    return view.snap(target, itemOf(p, undefined, true), otherTowers(except), state.zones.byPlane, { quantize, maxRadiusPx: 160 });
  }

  // ---- no-build zones: saved per map + movement + plane in the map library, never in the .strat ----
  const ZONE_PLANES = ['ground', 'cliff'];

  function resetZones() {
    state.zones.token += 1;
    state.zones.byPlane = { ground: null, cliff: null };
    state.zones.status = { ground: 'none', cliff: 'none' };
    state.zones.detail = { ground: '', cliff: '' };
    state.zones.pending = null;
    state.zones.paths = new Map();
    els.zonesBar.hidden = true;
    renderZones();
  }

  function zoneOutline(plane, mask) {
    const cached = state.zones.paths.get(plane);
    if (cached && cached.mask === mask) return cached.d;
    const d = BuildZones.outlinePath(mask);
    state.zones.paths.set(plane, { mask, d });
    return d;
  }

  function zonesSummary() {
    const st = state.zones.status;
    const usable = zoneMasks();
    const parts = ZONE_PLANES.filter((pl) => usable[pl]).map((pl) => pl);
    const other = ZONE_PLANES.filter((pl) => st[pl] === 'loaded' && !usable[pl]);
    const outdated = ZONE_PLANES.filter((pl) => st[pl] === 'outdated');
    const corrupt = ZONE_PLANES.filter((pl) => st[pl] === 'corrupt');
    const bits = [];
    if (parts.length) bits.push(`saved: ${parts.join(' + ')}`);
    if (other.length) bits.push(`${other.join(' + ')}: made for another image size`);
    if (outdated.length) bits.push(`${outdated.join(' + ')}: outdated, capture again`);
    if (corrupt.length) bits.push(`${corrupt.join(' + ')}: unreadable`);
    return { text: bits.length ? bits.join(' • ') : 'no zones', has: parts.length > 0 };
  }

  function renderZones() {
    const layer = els.zoneLayer;
    if (!layer) return;
    layer.replaceChildren();
    const usable = zoneMasks();
    for (const plane of ZONE_PLANES) {
      if (!usable[plane]) continue;
      const el = svgEl('path', plane === 'cliff' ? 'zone cliff' : 'zone');
      el.setAttribute('d', zoneOutline(plane, usable[plane]));
      layer.appendChild(el);
    }
    const pending = state.zones.pending;
    if (pending && pending.mask) {
      const el = svgEl('path', `zone pending${pending.plane === 'cliff' ? ' cliff' : ''}`);
      el.setAttribute('d', BuildZones.outlinePath(pending.mask));
      layer.appendChild(el);
    }
    layer.classList.toggle('off', !state.zonesVisible && !pending);
    const sum = zonesSummary();
    els.zonesInfo.textContent = sum.text;
    els.zonesInfo.title = sum.has
      ? 'Forbidden zones saved for this map. They take part in snapping and in the warnings.'
      : 'No no-build zones for this image. Use “Capture zones” while the map is open in Roblox.';
    els.zonesBtn.disabled = !sum.has && !pending;
    paintZonesToggle();
    if (els.zonesStateInfo) els.zonesStateInfo.textContent = sum.text;
  }

  // The look and the state read by a screen reader of the Zones switch come from the same place.
  function paintZonesToggle() {
    els.zonesBtn.classList.toggle('is-on', state.zonesVisible);
    els.zonesBtn.setAttribute('aria-pressed', String(state.zonesVisible));
  }

  // Reads the library only: asks the host for the zone of each plane and checks it against the image on screen.
  // The last read: for which map, movement, client size and image, with the token it ran under. The same question while
  // it is running is not asked again, nor (options.reuseDone) once it has answered. Anything that resets the zones moves
  // the token and ends it; a read that failed is forgotten so the next call tries again.
  let zonesRead = { key: '', token: -1, done: Promise.resolve(), settled: true };

  // A cheap name for the image on screen: the stamp of the host, else a number that rises with every image painted.
  let mapSerial = 0;
  function mapIdentity() {
    return state.map ? state.map.stamp || ('#' + mapSerial) : '';
  }

  async function refreshZonesForMap(options = {}) {
    const { mapName, moveKey } = mapTicket();
    const client = state.view ? state.view.client : worldSize();
    const key = `${mapName}|${moveKey}|${client.width}x${client.height}|${mapIdentity()}`;
    const same = zonesRead.key === key && zonesRead.token === state.zones.token;
    if (state.doc && mapName && same && (!zonesRead.settled || options.reuseDone)) return zonesRead.done;
    const token = ++state.zones.token;
    state.zones.byPlane = { ground: null, cliff: null };
    state.zones.status = { ground: 'none', cliff: 'none' };
    if (!state.doc || !mapName || !window.ahk?.LoadBuildZones) {
      renderZones();
      return undefined;
    }
    const entry = { key, token, done: null, settled: false };
    zonesRead = entry;
    entry.done = readZones(token, mapName, moveKey, client, entry).finally(() => {
      entry.settled = true;
    });
    return entry.done;
  }

  async function readZones(token, mapName, moveKey, client, entry) {
    for (const plane of ZONE_PLANES) {
      let r = null;
      try {
        r = JSON.parse(String(await ahk.LoadBuildZones(mapName, moveKey, plane, client.width, client.height)));
      } catch {
        r = null;
        entry.key = '';
      }
      // An answer that is not usable (nothing, or a failure that is not a corrupt file) is not worth reusing.
      if (!r || typeof r !== 'object' || (r.ok === false && !r.found)) entry.key = '';
      if (token !== state.zones.token) return;
      if (!r) continue;
      if (r.code === 'corrupt' || (r.ok === false && r.found)) {
        state.zones.status[plane] = 'corrupt';
        continue;
      }
      if (r.state === 'outdated') {
        state.zones.status[plane] = 'outdated';
        continue;
      }
      if (!r.found || r.state !== 'current' || !r.text) continue;
      const dec = BuildZones.decode(String(r.text));
      if (!dec.ok || dec.plane !== plane) {
        state.zones.status[plane] = 'corrupt';
        continue;
      }
      state.zones.byPlane[plane] = dec.mask;
      state.zones.status[plane] = 'loaded';
    }
    if (token !== state.zones.token) return;
    renderZones();
    recomputeCollisions();
    if (state.selectedIndex >= 0) renderSelectedMeta();
  }

  // PNG data URL -> RGBA pixels (the capture is lossless, so the pixels are exactly what Roblox showed).
  function pixelsOf(dataUrl) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.onload = () => {
        try {
          const w = img.naturalWidth || img.width;
          const h = img.naturalHeight || img.height;
          const canvas = document.createElement('canvas');
          canvas.width = w;
          canvas.height = h;
          const ctx = canvas.getContext('2d', { willReadFrequently: true });
          ctx.drawImage(img, 0, 0);
          resolve({ width: w, height: h, data: ctx.getImageData(0, 0, w, h).data });
        } catch (err) {
          reject(err);
        }
      };
      img.onerror = () => reject(new Error('The image could not be read.'));
      img.src = dataUrl;
    });
  }

  function zonesPlane() {
    return els.zonesPlaneCliff.checked ? 'cliff' : 'ground';
  }

  function renderZonesDialogState() {
    const plane = zonesPlane();
    const st = state.zones.status[plane];
    const usable = zoneMasks()[plane];
    const text = usable
      ? `A ${plane} zone is saved for this map. A new capture replaces it after you press Save.`
      : st === 'outdated'
        ? `The saved ${plane} zone was made with another camera. Capture it again.`
        : st === 'corrupt'
          ? `The saved ${plane} zone could not be read. Capture it again.`
          : `No ${plane} zone is saved for this map yet.`;
    const base = state.map && state.map.lossless && Number(state.map.clientW) > 0;
    els.zonesState.textContent = base ? text : `${text} The map must be captured first (a lossless capture of this client).`;
    els.zonesCaptureBtn.disabled = state.zonesBusy;
    els.zonesCountdownBtn.disabled = state.zonesBusy;
  }

  function openZonesDialog() {
    if (!state.doc || !selectedMapName()) {
      setStatus('Choose a map first so the zones belong to it.');
      return;
    }
    endPick();
    confirmField();
    els.zonesModal.hidden = false;
    renderZonesDialogState();
    els.zonesCaptureBtn.focus();
    syncBackdrop();
  }

  function closeZonesDialog() {
    state.zonesCountdownToken += 1;
    els.zonesCountdownBtn.textContent = 'Capture in 5 s';
    if (els.zonesModal.hidden) return;
    const hadFocus = els.zonesModal.contains(document.activeElement);
    els.zonesModal.hidden = true;
    syncBackdrop();
    if (hadFocus) returnFocus(els.captureZonesBtn);
  }

  function showZonesBar(title, body, { save = false } = {}) {
    els.zonesBar.hidden = false;
    els.zonesBarTitle.textContent = title;
    els.zonesBarBody.textContent = body;
    els.zonesBarBody.title = body;
    els.zonesSaveBtn.hidden = !save;
  }

  function discardZonesPending() {
    state.zones.pending = null;
    els.zonesBar.hidden = true;
    renderZones();
  }

  async function startZonesCountdown() {
    const token = ++state.zonesCountdownToken;
    for (let n = 5; n > 0; n--) {
      els.zonesCountdownBtn.textContent = `Capturing in ${n}…`;
      setStatus(`Zone capture in ${n} s: go to Roblox and hold the tower over free ground.`);
      await new Promise((resolve) => window.setTimeout(resolve, 1000));
      if (token !== state.zonesCountdownToken) return;
    }
    els.zonesCountdownBtn.textContent = 'Capture in 5 s';
    await captureZones();
  }

  // base: the pixels of the image of the map; placing: the ones of a capture with a tower in hand.
  // mouse: { x, y } of the pointer in the client when the capture was made (the host says it), to tell the tower from its letters.
  function detectZones(base, placing, plane, mouse) {
    if (placing.width !== base.width || placing.height !== base.height)
      return { ok: false, reason: 'The capture has another size than the map image. Capture the map again.' };
    const opts = Number.isFinite(mouse?.x) && Number.isFinite(mouse?.y) ? { plane, mouse: { x: mouse.x, y: mouse.y } } : { plane };
    const det = BuildZones.detect(base.data, placing.data, base.width, base.height, opts);
    if (!det.ok) return { ok: false, code: det.code, reason: String(det.reason || 'Nothing could be detected.') };
    return { ok: true, plane, mask: det.mask, text: BuildZones.encode(det.mask, plane), coverage: det.coverage, width: base.width, height: base.height };
  }

  // What was read before (or while) the zones on the disk change says nothing about them: it is not reused and it does
  // not paint (the token moves).
  function invalidateZoneReads() {
    zonesRead.key = '';
    state.zones.token += 1;
  }

  async function storeZones(mapName, moveKey, zones) {
    let reading = !zonesRead.settled;
    invalidateZoneReads();
    try {
      return JSON.parse(String(await ahk.SaveBuildZones(mapName, moveKey, zones.plane, zones.width, zones.height, zones.text)));
    } finally {
      // A read that began during the save may have seen the old file.
      reading = reading || !zonesRead.settled;
      invalidateZoneReads();
      // The reads that were cancelled would have filled the planes: do it again with the new file.
      if (reading && state.doc) refreshZonesForMap();
    }
  }

  // The camera is never aligned here: the host answers with a question (confirm_reuse) or refuses, and sends nothing.
  async function captureZones() {
    if (state.zonesBusy) return;
    const mapName = selectedMapName();
    const plane = zonesPlane();
    if (!mapName) {
      setStatus('Choose a map first so the zones belong to it.');
      return;
    }
    if (!state.map || !state.map.lossless || !(Number(state.map.clientW) > 0)) {
      setStatus('Capture the map first: the zones are compared with its saved lossless image.');
      toast('Capture the map first, then capture the zones.', 'warn', 5200);
      return;
    }
    const ticket = mapTicket(mapName);
    // The zones are compared with the image of this map and movement: with another one on screen they mean nothing.
    const dropped = () => {
      if (ticketIsCurrent(ticket)) return false;
      setStatus(`The zone capture of ${mapName} was dropped: another strategy, map or movement is open now.`);
      return true;
    };
    state.zonesBusy = true;
    renderZonesDialogState();
    try {
      ensureHost();
      const base = await pixelsOf(state.map.dataUrl);
      if (dropped()) return;
      const text = String(state.doc?.text || '');
      const call = (o = {}) => ahk.CaptureBuildZones(mapName, text, o.reuse === true, plane);
      setViewportLoading(true, 'Checking the Roblox camera…');
      setStatus(`Checking the camera before capturing the ${plane} zones…`);
      const result = await handleCameraResult(await call(), call, 'Zone capture', () => ticketIsCurrent(ticket));
      if (!result?.image || dropped()) return;
      const image = result.image;
      const placing = await pixelsOf(image.dataUrl);
      if (dropped()) return;
      const found = detectZones(base, placing, plane, image.mouse);
      if (!found.ok) {
        // The older preview is of another capture: it is not left on the map next to this answer.
        state.zones.pending = null;
        renderZones();
        showZonesBar('Zones not detected', found.reason);
        setStatus(`No zones: ${found.reason}`);
        closeZonesDialog();
        return;
      }
      state.zones.pending = { ...found, ticket };
      renderZones();
      showZonesBar('Zone preview', `${plane} no-build covers ${Math.round(found.coverage * 100)}% of the map. Save it, or Retry.`, { save: true });
      closeZonesDialog();
    } catch (err) {
      setStatus(`Zone capture failed: ${err.message || err}`);
      toast(`Zone capture failed: ${err.message || err}`, 'error');
    } finally {
      state.zonesBusy = false;
      if (ticketIsCurrent(ticket)) setViewportLoading(false);
      if (!els.zonesModal.hidden) renderZonesDialogState();
    }
  }

  async function saveZonesPending() {
    const pending = state.zones.pending;
    if (!pending || state.zones.saving) return;
    const { mapName, moveKey } = pending.ticket;
    state.zones.saving = true;
    els.zonesSaveBtn.disabled = true;
    try {
      ensureHost();
      const r = await storeZones(mapName, moveKey, pending);
      const current = ticketIsCurrent(pending.ticket);
      // The preview that was saved may not be the one on screen any more (a new capture, or it was dropped).
      const same = state.zones.pending === pending;
      if (!r.ok) {
        if (current && same) showZonesBar('Zones not saved', String(r.reason || 'The host did not save them.'));
        toast(`Zones of ${mapName} not saved: ${r.reason || r.code || 'error'}`, 'error', 6000);
        return;
      }
      if (!current) {
        setStatus(`Saved ${pending.plane} no-build zones for ${mapName}.`);
        return;
      }
      state.zones.byPlane[pending.plane] = pending.mask;
      state.zones.status[pending.plane] = 'loaded';
      if (same) {
        state.zones.pending = null;
        els.zonesBar.hidden = true;
      }
      state.zonesVisible = true;
      prefSet(PREF.zones, '1');
      renderZones();
      recomputeCollisions();
      if (state.selectedIndex >= 0) renderSelectedMeta();
      setStatus(`Saved ${pending.plane} no-build zones for ${mapName}.`);
      toast(`${pending.plane[0].toUpperCase()}${pending.plane.slice(1)} no-build zones saved.`, 'success', 2200);
    } catch (err) {
      toast(`Zones not saved: ${err.message || err}`, 'error');
    } finally {
      state.zones.saving = false;
      els.zonesSaveBtn.disabled = false;
    }
  }

  // ---- capture maps: the run over the maps of the Sandbox (map-tour.js). Each image and zone is of a map and a movement ----
  let mapTour = null;

  async function openMapTour() {
    if (!els.mapTourModal.hidden) return;
    if (historyBlocked()) {
      setStatus('Finish or close the calibration first, then capture the maps.');
      return;
    }
    const since = refusals;
    endPick();
    // What is being edited counts for the movements that are offered: it is settled before the list is read.
    if (!(await confirmField()) || !(await settleEdits(since)) || !(await applyCodeEdits())) return;
    if (historyBlocked() || !els.mapTourModal.hidden) return;
    mapTour ||= window.MapTour.create(els.mapTourDialog, {
      host: () => window.ahk,
      // The open strategy counts for the movements to capture, with what was not saved yet.
      doc: () => ({ text: String(state.doc?.text || ''), path: String(state.doc?.path || '') }),
      readZones: readTourZones,
      storeZones: storeTourZones,
      loadZones: loadTourZones,
      probe: { open: openTourProbe, save: saveTourProbe },
      onEnd: showTourImages,
      onClose: closeMapTour,
    });
    els.mapTourModal.hidden = false;
    mapTour.open();
    syncBackdrop();
    syncControls();
  }

  function closeMapTour() {
    els.mapTourModal.hidden = true;
    syncBackdrop();
    syncControls();
    returnFocus(els.mapTourBtn);
  }

  // Reads and stores are apart: the tour reads the ground twice before it writes anything.
  async function readTourZones({ plane, mapImage, towerImage }) {
    return detectZones(await pixelsOf(mapImage.dataUrl), await pixelsOf(towerImage.dataUrl), plane, towerImage.mouse);
  }

  function storeTourZones({ mapName, moveKey, found }) {
    return storeZones(mapName, moveKey, found);
  }

  // The zone that is saved for this map and movement, to see that a new capture does not replace it with much less.
  async function loadTourZones({ mapName, moveKey, plane, width, height }) {
    if (!window.ahk?.LoadBuildZones) return { ok: false };
    const r = JSON.parse(String(await ahk.LoadBuildZones(mapName, moveKey, plane, width, height)));
    if (!r || !r.found || r.state !== 'current' || !r.text) return { ok: false };
    const dec = BuildZones.decode(String(r.text));
    return dec.ok && dec.plane === plane ? { ok: true, mask: dec.mask, coverage: dec.mask.coverage } : { ok: false };
  }

  // The ground point by point, for a map whose ground the game does not paint: the points are chosen over the image of the map.
  async function openTourProbe({ mapImage }) {
    const base = await pixelsOf(mapImage.dataUrl);
    return window.ZoneProbe.create(base.width, base.height, { base, skip: window.ZoneProbe.defaultSkip(base.width, base.height) });
  }

  function saveTourProbe({ mapName, moveKey, width, height, mask }) {
    return storeZones(mapName, moveKey, { plane: 'ground', width, height, text: BuildZones.encode(mask, 'ground') });
  }

  // items: { name, moveKey } of what has a new image. The document is not touched: only what is behind it on screen.
  async function showTourImages(items, text) {
    for (const { name, moveKey } of items) dropMapPayload(`${name}|${moveKey}`);
    await refreshMapCatalog();
    if (items.some((i) => i.name === selectedMapName() && i.moveKey === mapMoveKey()) && (await loadSelectedMap({ silent: true }))) await refreshGeometryForMap();
    setStatus(text);
  }

  function buildMarkers() {
    els.markerLayer.replaceChildren();
    state.markerEls = state.doc.placements.map((p, index) => {
      const el = document.createElement('div');
      el.className = 'marker';
      el.dataset.index = String(index);
      el.tabIndex = 0;
      el.setAttribute('role', 'button');
      el.addEventListener('keydown', markerKeydown);
      el.style.background = slotColor(p.slot);
      el.textContent =
        String(p.towerId || index + 1)
          .replace(/[^0-9]+/g, '')
          .slice(-2) || String(index + 1);
      el.addEventListener('pointerdown', markerPointerDown);
      els.markerLayer.appendChild(el);
      updateMarkerPosition(index, el, p);
      return el;
    });
  }

  function updateMarkerPosition(index, el, p) {
    const marker = el || state.markerEls[index];
    const placement = p || state.doc?.placements[index];
    if (!marker || !placement) return;
    const dp = displayPoint(placement);
    marker.style.left = `${dp.x}px`;
    marker.style.top = `${dp.y}px`;
    marker.title = `${placement.towerName || `Slot ${placement.slot}`} • ${placement.x}, ${placement.y}`;
    marker.setAttribute('aria-label', `${placement.towerName || `Slot ${placement.slot}`}, ${placement.x}, ${placement.y}`);
  }

  // The letters of a marker: the step each one adds for the tower.
  const MARKER_STEPS = { u: 'UpgradeTower', t: 'ChangeTargets', a: 'UseAbility', c: 'CloneTower' };

  // Keyboard on a marker: Enter or Space selects it, the arrows move it one pixel (Shift: ten), Delete removes its placement
  // (Shift+Delete the tower with all its steps), U, T, A and C add an upgrade, a target change, an ability or a clone for it,
  // and Ctrl+Z undoes. A click on a marker leaves the keyboard on it (markerPointerDown), so these work right after it.
  function markerKeydown(ev) {
    const index = Number(ev.currentTarget.dataset.index);
    if (!state.doc || !Number.isInteger(index) || state.calibration.marking) return;
    if (ev.key === 'Enter' || ev.key === ' ') {
      ev.preventDefault();
      selectPlacement(index, false);
      return;
    }
    const addCommand = Object.hasOwn(MARKER_STEPS, ev.key.toLowerCase()) ? MARKER_STEPS[ev.key.toLowerCase()] : '';
    if (ev.key === 'Delete' || (!ev.shiftKey && addCommand)) {
      // Never with Ctrl, Alt or Meta, and not behind a dialog, over Code, while a point is being chosen or in a field.
      if (ev.ctrlKey || ev.altKey || ev.metaKey || (ev.key !== 'Delete' && ev.shiftKey)) return;
      if (state.codeMode || state.pick || dialogOpen() || els.workspace.inert || isTyping(ev.target) || ev.target instanceof HTMLSelectElement) return;
      ev.preventDefault();
      // Held down it would go on with the next tower.
      if (ev.repeat) return;
      if (state.selectedIndex !== index) selectPlacement(index, false);
      if (ev.key === 'Delete') deleteTowerOnMap(index, ev.shiftKey);
      else addStepForTower(index, addCommand);
      return;
    }
    const arrows = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
    const dir = arrows[ev.key];
    if (!dir) return;
    ev.preventDefault();
    if (state.selectedIndex !== index) selectPlacement(index, false);
    const p = state.doc.placements[index];
    const step = ev.shiftKey ? 10 : 1;
    // Arrows are exact: one strategy pixel, never snapped.
    if (movePlacement(index, p.x + dir[0] * step, p.y + dir[1] * step, `arrows-${p.lineNo}`)) {
      setStatus(`Moved ${p.towerName || `Slot ${p.slot}`} to (${p.x}, ${p.y}).`);
      flashKeepOut(index);
    }
  }


  // Delete: the placement goes alone (what used it stays and shows in Issues as loose). Shift+Delete: the tower with every
  // step of its life, as one change. Both go through the list, with its checks, so Ctrl+Z undoes them in one step.
  function deleteTowerOnMap(index, whole) {
    const line = Number(state.doc?.placements[index]?.lineNo);
    if (!line || historyBlocked()) return;
    if (whole) stepList.deleteTower(line);
    else stepList.deleteStep(line);
  }

  // U, T, A and C: a step for the tower, right after the last step of its life (or after its placement). A step that needs a
  // point (a clone, an ability that aims) asks for it on the map first; the first ability of the tower's type is
  // preselected, and a tower with none gets a status line and no step.
  function addStepForTower(index, command) {
    const p = state.doc?.placements[index];
    const id = String(p?.towerId || '');
    if (!p || !id || historyBlocked()) return;
    const after = StepModel.towerTail(steps.text, id, Number(p.lineNo));
    if (!after) return;
    // An ability step names no tower; it only goes where the tower's steps are.
    const args = command === 'UseAbility' ? {} : { id };
    let mineIds;
    if (command === 'UseAbility') {
      const mine = StepModel.abilitiesOfTower(abilities(), p.towerName);
      // An empty catalogue is a host problem, not a tower without abilities: the pick path reports it.
      if (!mine.length && abilities().length) {
        setStatus(`${p.towerName || `Slot ${p.slot}`} has no ability to use.`);
        return;
      }
      if (mine.length) {
        args.ability = mine[0].id;
        mineIds = mine.map((x) => x.id); // the choices of the pick bar: only this tower's, the macro skips the others
      }
    }
    stepList.addStep(command, { after, args, only: command === 'UseAbility' && args.ability ? mineIds : undefined });
  }

  function spatialActionsFromText(text) {
    if (!window.StrategySpatial?.parse) return [];
    return window.StrategySpatial.parse(text || '');
  }

  function placementByTowerId(towerId) {
    const wanted = String(towerId || '').trim().toLowerCase();
    if (!wanted || !state.doc) return null;
    return state.doc.placements.find((p) => String(p.towerId || '').trim().toLowerCase() === wanted) || null;
  }

  // ---- actions on the map (action-map.js draws; this file keeps the document, undo and saving) ----
  // The model gives each point a command, and the projection of the macro follows that command: SpawnTower, Pursuit and
  // Enforcer positions are scaled, CloneTower and BrawlerReposition are used raw, Click has its own base.
  function actionProject(point) {
    const command = point && point.from === 'action' ? point.command : 'SpawnTower';
    return displayPoint({ x: point.x, y: point.y, command });
  }

  const portraitLoads = new Set();
  // Raised whenever the cache is emptied: a portrait asked for before that may come from the other folder or be out of date.
  let portraitGen = 0;
  function clearPortraits() {
    portraitGen += 1;
    state.portraitCache.clear();
    portraitLoads.clear();
  }
  let actionRefreshQueued = false;

  function scheduleActionRefresh() {
    if (actionRefreshQueued) return;
    actionRefreshQueued = true;
    requestAnimationFrame(() => {
      actionRefreshQueued = false;
      if (!state.doc) return;
      refreshActionGeometry();
      if (!state.dragging && !state.actionDragging) refreshSteps(true);
    });
  }

  // The real portrait of the tower on its ghost, once the host has it; the initial letter until then.
  function portraitForMap(name) {
    const key = String(name || '');
    if (!key) return '';
    if (state.portraitCache.has(key)) return state.portraitCache.get(key) || '';
    if (!portraitLoads.has(key) && window.ahk?.GetPortrait) {
      portraitLoads.add(key);
      const gen = portraitGen;
      const keep = (value) => {
        if (gen === portraitGen) state.portraitCache.set(key, value);
      };
      Promise.resolve()
        .then(() => ahk.GetPortrait(key))
        .then((data) => keep(data ? String(data) : ''))
        .catch(() => keep(''))
        .finally(() => {
          if (gen === portraitGen) portraitLoads.delete(key);
          scheduleActionRefresh();
        });
    }
    return '';
  }

  function actionSelection() {
    const placement = state.selectedIndex >= 0 ? state.doc?.placements[state.selectedIndex] : null;
    return { actionIndex: state.selectedActionIndex, towerId: placement ? String(placement.towerId || '') : '' };
  }

  function actionMapOptions() {
    return {
      project: actionProject,
      portraitFor: portraitForMap,
      handlers: { pointerdown: actionPointerDown, select: (index) => selectAction(index, false), nudge: nudgeAction },
      selection: actionSelection(),
      filter: state.actionFilter,
      scale: () => state.scale,
      obstacles: towerObstacles,
      bounds: (s) => {
        const world = worldSize();
        return { w: world.width * s, h: world.height * s };
      },
    };
  }

  // Where the tower markers are on screen (px, relative to the layer): action labels never cover them.
  function towerObstacles(s) {
    return (state.doc?.placements || []).map((p) => {
      const d = displayPoint(p);
      const half = Math.max(13 * s, 6) + 1;
      return { x: d.x * s - half, y: d.y * s - half, w: half * 2, h: half * 2 };
    });
  }

  function buildActionLayer() {
    const doc = state.doc;
    state.actionModel = ActionMap.buildModel(doc?.spatialActions || [], doc?.placements || []);
    ActionMap.render(els.actionLayer, state.actionModel, actionMapOptions());
  }

  // Any change of a position (a placement or an action) can change where a link starts, so the model is rebuilt; the
  // drawing reuses its nodes, so focus and an ongoing drag survive.
  function refreshActionGeometry() {
    if (!state.doc) return;
    state.actionModel = ActionMap.buildModel(state.doc.spatialActions || [], state.doc.placements || []);
    ActionMap.render(els.actionLayer, state.actionModel, actionMapOptions());
    if (state.selectedActionIndex >= 0) paintActionDetail(state.selectedActionIndex);
  }

  function syncActionMapSelection() {
    ActionMap.applyState(els.actionLayer, { selection: actionSelection(), filter: state.actionFilter });
  }

  let lastActionScale = 0;
  function syncActionScale() {
    if (state.scale === lastActionScale) return;
    lastActionScale = state.scale;
    ActionMap.updatePositions(els.actionLayer);
  }

  function buildActionFilter() {
    els.actionFilter.replaceChildren(
      ...ActionMap.FILTERS.map((f) => {
        const el = document.createElement('option');
        el.value = f.id;
        el.textContent = f.label;
        return el;
      }),
    );
    els.actionFilter.value = state.actionFilter;
  }

  function nudgeAction(index, dx, dy) {
    const action = state.doc?.spatialActions?.[index];
    if (!action) return;
    if (moveAction(index, action.x + dx, action.y + dy, `arrows-${action.lineNo}`)) {
      setStatus(`${action.label} destination moved to (${action.x}, ${action.y}).`);
    }
  }

  // Details, at the foot of the right panel, exists only while something is selected (or the calibration is marking): its
  // one line says who it is without opening it, so the list keeps the height.
  function paintDetails(parts, status, tone) {
    if (state.calibrationDetails) return;
    setDetailsLine(parts, status, tone);
  }

  // Who it is goes in the line (it is cut with an ellipsis when it does not fit); the replay state is its own badge, never cut.
  function setDetailsLine(parts, status = '', tone = '') {
    const line = parts.filter(Boolean).join(' · ');
    els.railUnitSummary.textContent = line;
    els.railUnitStatus.textContent = status;
    els.railUnitStatus.className = `badge rail-unit-status ${tone}`.trim();
    els.railUnitStatus.hidden = !status;
    els.railUnitToggle.title = [line, status].filter(Boolean).join(' · ');
    els.railUnit.hidden = false;
  }

  function hideDetails() {
    if (state.calibrationDetails) return;
    els.railUnit.hidden = true;
    els.railUnitSummary.textContent = '';
    els.railUnitStatus.textContent = '';
    els.railUnitStatus.hidden = true;
    els.railUnitToggle.title = '';
  }

  function endCalibrationDetails() {
    if (!state.calibrationDetails) return;
    state.calibrationDetails = false;
    els.railUnit.open = state.detailsWasOpen;
    if (state.selectedIndex < 0 && state.selectedActionIndex < 0) hideDetails();
  }

  // Identity colour of the selected tower: the same value paints its marker, its row and its portrait ring.
  // With nothing selected Details is not shown at all (see paintDetails), so the list gets the room.
  function setSelectionFlag(on) {
    document.body.classList.toggle('has-selection', Boolean(on));
  }

  function setUnitColor(slot) {
    if (slot == null) {
      document.body.classList.remove('has-unit');
      document.body.style.removeProperty('--unit');
      return;
    }
    document.body.classList.add('has-unit');
    document.body.style.setProperty('--unit', slotColor(slot));
  }

  function selectedTowerName() {
    if (state.selectedIndex >= 0) return state.doc?.placements[state.selectedIndex]?.towerName || '';
    if (state.selectedActionIndex >= 0) return state.actionModel?.items[state.selectedActionIndex]?.towerName || '';
    return '';
  }

  const ACTION_STATUS_TEXT = { running: 'Running', success: 'Done', failed: 'Failed', skipped: 'Skipped', pending: 'Waiting' };

  function actionReplayOf(action) {
    if (!state.replay.state) return null;
    const replay = state.replay.actions.get(Number(action.lineNo));
    return { status: replay?.status || 'pending', reason: replay?.reason || '' };
  }

  // Right-hand panel for a selected action: where it starts, who does it, which lines say the same, and what is wrong.
  function paintActionDetail(index) {
    const info = state.actionModel ? ActionMap.describe(state.actionModel, index) : null;
    if (!info) return;
    const action = state.doc.spatialActions[index];
    els.selectedName.textContent = info.title;
    els.selectedName.title = action.command;
    const rows = info.rows.slice();
    const replay = actionReplayOf(action);
    if (replay) rows.push(['Replay', `${ACTION_STATUS_TEXT[replay.status] || replay.status}${replay.reason ? ` · ${ReplayStatus.reasonText(replay.reason)}` : ''}`]);
    const nodes = [];
    for (const [label, value] of rows) {
      const k = document.createElement('span');
      k.textContent = label;
      const v = document.createElement('strong');
      v.textContent = value;
      nodes.push(k, v);
    }
    els.actionGrid.replaceChildren(...nodes);
    els.actionGrid.hidden = false;
    els.unitGrid.hidden = true;
    els.actionNotes.replaceChildren(
      ...info.warnings.map((text) => {
        const box = document.createElement('div');
        box.className = 'notice is-warn';
        const body = document.createElement('span');
        body.className = 'notice-body';
        const title = document.createElement('span');
        title.className = 'notice-title';
        title.textContent = 'Check this line';
        const detail = document.createElement('span');
        detail.textContent = text;
        body.append(title, detail);
        box.appendChild(body);
        return box;
      }),
    );
    els.actionNotes.hidden = info.warnings.length === 0;
    paintDetails([info.title], replay ? ACTION_STATUS_TEXT[replay.status] || replay.status : '', replay ? { success: 'ok', failed: 'bad', running: 'warn' }[replay.status] || '' : '');
  }

  // Right-hand panel for a selected tower: which actions involve it (they are highlighted on the map).
  function paintTowerActions(placement) {
    const model = state.actionModel;
    const hits = model && placement ? model.involves.get(String(placement.towerId || '').trim().toLowerCase()) : null;
    if (!hits || !hits.length) {
      els.actionNotes.replaceChildren();
      els.actionNotes.hidden = true;
      return;
    }
    const kinds = { clone: 'clone', move: 'move', patrol: 'patrol', click: 'click', generic: 'other action' };
    const counts = new Map();
    for (const i of hits) {
      const type = model.items[i].type;
      counts.set(type, (counts.get(type) || 0) + 1);
    }
    const parts = [...counts].map(([type, n]) => `${n} ${kinds[type] || type}${n === 1 ? '' : 's'}`);
    const lines = hits.map((i) => model.items[i].lineNo).slice(0, 8);
    const p = document.createElement('p');
    p.className = 'unit-notes-line';
    p.textContent = `Used by ${hits.length} action${hits.length === 1 ? '' : 's'} (${parts.join(', ')}), highlighted on the map. Lines ${lines.join(', ')}${hits.length > lines.length ? ' …' : ''}.`;
    els.actionNotes.replaceChildren(p);
    els.actionNotes.hidden = false;
  }

  function showPlacementPanel() {
    els.unitGrid.hidden = false;
    els.actionGrid.hidden = true;
  }

  function lineCheckItem(lineNo, message, text, detail, kind) {
    const li = document.createElement('li');
    li.className = `lc-item lc-${kind}`;
    if (detail) li.title = detail;
    const head = document.createElement('span');
    head.className = 'lc-head';
    head.textContent = `Line ${lineNo} • ${message}`;
    const code = document.createElement('code');
    code.className = 'lc-text';
    code.textContent = text;
    li.append(head, code);
    return li;
  }

  // Lines of [Steps] the macro will ignore or the Sandbox replay will not run, plus the UpgradeTower branch warning.
  // It only describes lines: saving never touches them.
  function refreshLineCheck() {
    if (!els.lineCheck || !window.CommandCompat) return;
    // Without the host's table every line would look unknown: say nothing rather than flag everything.
    if (!CommandCompat.isConfigured()) {
      els.lineCheck.hidden = true;
      return;
    }
    const text = state.doc?.text || '';
    const flagged = state.doc ? CommandCompat.classifyText(text).filter((item) => CommandCompat.messageFor(item)) : [];
    const placements = state.doc?.placements || [];
    const warnings = state.doc
      ? CommandCompat.upgradeBranchWarnings(text, {
          pathTowers: state.strategyMetadata?.pathTowers || [],
          towerNameOf: (id) => placements.find((p) => String(p.towerId) === id)?.towerName || '',
        })
      : [];
    els.lineCheckList.replaceChildren();
    for (const item of flagged) {
      els.lineCheckList.appendChild(
        lineCheckItem(item.lineNo, CommandCompat.messageFor(item), item.text, CommandCompat.detailFor(item), item.class),
      );
    }
    for (const warning of warnings) {
      els.lineCheckList.appendChild(
        lineCheckItem(warning.lineNo, 'Branch level may not match', warning.message, warning.message, 'branch'),
      );
    }
    els.lineCheckCount.textContent = String(flagged.length + warnings.length);
    els.lineCheck.hidden = flagged.length + warnings.length === 0;
  }

  // The lines the last replay left out (class and reason come from the runner's status file).
  function renderReplaySkipped() {
    if (!els.replaySkipped || !window.CommandCompat) return;
    // Lines the runner left out, plus the placements this editor did not send (slot outside 1-5).
    const held = (state.replay.omitted || []).map((o) => ({
      lineNo: o.lineNo,
      text: o.text,
      class: 'ui_omitted',
      message: 'Not sent: slot outside 1-5',
      reason: `slot ${o.slot} is outside the Sandbox loadout (slots 1-5)`,
    }));
    const items = [...(state.replay.skipped || []), ...held];
    els.replaySkippedList.replaceChildren();
    for (const item of items) {
      const message = item.message || CommandCompat.messageFor(item) || item.class;
      els.replaySkippedList.appendChild(
        lineCheckItem(item.lineNo, message, item.text, item.reason ? `Reason: ${ReplayStatus.reasonText(item.reason)}` : '', item.class),
      );
    }
    els.replaySkippedCount.textContent = String(items.length);
    els.replaySkipped.hidden = items.length === 0;
  }

  // The colour square of a row: the identity colour of the slot (see td.c-unit in styles.css).
  function setRowOwner(tr, slot) {
    tr.style.setProperty('--unit', slotColor(slot));
    tr.dataset.owner = '1';
  }

  function clearActionSelection() {
    state.selectedActionIndex = -1;
  }

  async function selectAction(index, center = false) {
    if (!state.doc || index < 0 || index >= (state.doc.spatialActions?.length || 0)) return;
    if (state.selectedIndex >= 0) {
      state.markerEls[state.selectedIndex]?.classList.remove('selected');
      state.selectedIndex = -1;
      updateRangeVisibility();
    }
    clearActionSelection();
    state.selectedActionIndex = index;

    const action = state.doc.spatialActions[index];
    const owner = placementByTowerId(action.targetId);
    setUnitColor(owner ? owner.slot : null);
    setSelectionFlag(true);
    paintActionDetail(index);
    showCoords(action.x, action.y);
    updateFootprintControls(null);
    syncActionMapSelection();
    syncControls();
    if (center) ensureMarkerVisible(action);
    showInList(action.lineNo);
    await updatePortrait(selectedTowerName());
  }

  function moveAction(index, x, y, mergeKey = '') {
    return movePoint(state.doc?.spatialActions?.[index], x, y, mergeKey, () => paintAction(index));
  }

  function paintAction(index) {
    const action = state.doc.spatialActions[index];
    refreshActionGeometry();
    if (state.selectedActionIndex === index) showCoords(action.x, action.y);
  }

  function emptyRow(tbody, columns, text) {
    const tr = document.createElement('tr');
    tr.className = 'empty-row';
    const td = document.createElement('td');
    td.colSpan = columns;
    td.textContent = text;
    tr.appendChild(td);
    tbody.appendChild(tr);
  }

  function cell(text, className = '') {
    const td = document.createElement('td');
    if (className) td.className = className;
    td.textContent = text;
    return td;
  }

  function applyLayerFilter() {
    if (!state.doc) return;
    let visible = 0;
    state.doc.placements.forEach((p, i) => {
      const show = state.activeSlot === 0 || Number(p.slot) === state.activeSlot;
      state.markerEls[i]?.classList.toggle('hidden', !show);
      state.footprintEls[i]?.classList.toggle('hidden', !show);
      if (show) visible++;
    });
    updateRangeVisibility();
    syncViewDot();
    state.layerShown = visible;
    if (state.selectedIndex >= 0) {
      const p = state.doc.placements[state.selectedIndex];
      if (state.activeSlot !== 0 && Number(p.slot) !== state.activeSlot) clearSelection();
    }
    updateSummary();
  }

  function updateSummary() {
    if (!state.doc) {
      els.summaryText.textContent = '';
      els.summaryText.title = '';
      els.summaryText.hidden = true;
      return;
    }
    // Only the health counters above zero: the counts of placements and actions are in the panel.
    const overlaps = state.collisionPairs.size;
    const tight = state.pairInfo ? state.pairInfo.tight : 0;
    const inZone = state.zoneSet.size;
    const parts = [];
    if (overlaps) parts.push(`${overlaps} overlap${overlaps === 1 ? '' : 's'}`);
    if (tight) parts.push(`${tight} touching`);
    if (inZone) parts.push(`${inZone} in no-build zone${inZone === 1 ? '' : 's'}`);
    els.summaryText.textContent = parts.join(' · ');
    els.summaryText.hidden = !parts.length;
    const lines = [];
    for (const e of state.pairInfo?.list || []) lines.push(pairText(e));
    for (const i of state.zoneSet) lines.push(`${TOWER_NAME(state.doc.placements[i])} #${i + 1}: centre inside a no-build zone`);
    els.summaryText.title = lines.slice(0, 12).join('\n') + (lines.length > 12 ? `\n… and ${lines.length - 12} more` : '');
  }

  function updateHealth() {
    if (!state.doc) {
      els.healthInfo.textContent = '—';
      return;
    }
    const placements = state.doc.placements;
    const verified = placements.filter((p) => Boolean(p.footprintKnown)).length;
    const ranged = placements.filter((p) => rangeKnown(p)).length;
    const portraits = `${state.portraitStatus.available}/${state.portraitStatus.total}`;
    const pairs = state.collisionPairs.size;
    els.healthInfo.textContent = `${portraits} art • ${verified}/${placements.length} hitbox • ${ranged}/${placements.length} range • ${pairs} overlap${pairs === 1 ? '' : 's'}`;
    els.healthInfo.title = `Portraits ${portraits}; verified footprint data ${verified}/${placements.length}; verified range data ${ranged}/${placements.length}; overlapping hitbox pairs ${pairs}.`;
  }

  async function selectPlacement(index, center = false) {
    if (!state.doc || index < 0 || index >= state.doc.placements.length) return;
    clearActionSelection();
    if (state.selectedIndex >= 0) {
      state.markerEls[state.selectedIndex]?.classList.remove('selected');
    }
    state.selectedIndex = index;
    state.markerEls[index]?.classList.add('selected');
    updateRangeVisibility();
    clearKeepOut();

    const p = state.doc.placements[index];
    setUnitColor(p.slot);
    setSelectionFlag(true);
    showPlacementPanel();
    paintTowerActions(p);
    els.selectedName.textContent = p.towerName || `Slot ${p.slot}`;
    els.selectedName.title = p.towerName || '';
    renderSelectedMeta();
    showCoords(p.x, p.y);
    updateFootprintControls(p);
    syncActionMapSelection();
    syncControls();
    showInList(p.lineNo);
    await updatePortrait(p.towerName || '');
    if (center) ensureMarkerVisible(p);
  }

  function renderSelectedMeta() {
    const index = state.selectedIndex;
    if (index < 0 || !state.doc) return;
    const p = state.doc.placements[index];
    const overlapping = state.collisionSet.has(index);
    const status = replayStatus(p, index);

    els.metaSlot.textContent = `${p.slot} · #${index + 1}`;
    els.metaId.textContent = p.towerId || '—';
    els.metaPlane.textContent = String(p.placementType || 'unknown').toUpperCase();
    els.metaRing.textContent = `${effectiveFootprint(p).toFixed(2)} studs${overlapping ? ' · overlap' : ''}`;
    els.metaRing.title = `Footprint source: ${Object.hasOwn(p, 'footprintOverride') ? 'custom' : p.footprintStatus || 'estimated'}`;
    els.metaRing.className = overlapping ? 'bad' : state.zoneSet.has(index) || state.tightSet.has(index) ? 'warn' : '';
    const clear = clearanceInfo(index);
    els.metaClear.textContent = clear.text;
    els.metaClear.title = clear.title;
    const studs = rangeStuds(p);
    const levels = rangeLevels(p);
    const pathNum = Number(p.upgradePath || 0);
    const pathLabel = pathNum === 1 ? ' · path A' : pathNum === 2 ? ' · path B' : '';
    els.metaRange.textContent =
      studs > 0
        ? `${state.rangeBonus > 0 ? `${fmt2(studs)} → ${fmt2(rangeShown(p))}` : fmt2(studs)} studs · lvl ${upgradeLevel(p)}${levels.length ? `/${levels.length - 1}` : ''}${pathLabel}`
        : 'no data';
    els.metaRange.className = studs > 0 ? (rangeKnown(p) ? '' : 'warn') : 'warn';
    els.metaRange.title =
      studs > 0
        ? `${p.towerName || `Slot ${p.slot}`} range per level: ${levels.join(', ')} studs (${p.rangeStatus || 'unknown'}).${state.rangeBonus > 0 ? ` With +${fmt1(state.rangeBonus)}% range bonus: ${fmt2(rangeShown(p))} studs.` : ''} This strategy buys ${Number(p.upgrades) || 0} upgrade${Number(p.upgrades) === 1 ? '' : 's'}${pathNum ? ` on path ${pathNum === 1 ? 'A' : 'B'}` : ''}.`
        : 'The tower catalog has no published range for this tower.';
    els.metaStatus.textContent = replayStatusLabel(p, index);
    els.metaStatus.className =
      status === 'failed' || status === 'upgrade_failed'
        ? 'bad'
        : status === 'upgraded'
          ? 'ok'
          : status === 'placed' || status === 'upgrading'
            ? 'warn'
            : '';
    const plane = String(p.placementType || 'unknown');
    // The id usually says the type already (Operator4 for an Operator): then the id alone; otherwise "Type · ID".
    const type = p.towerName || '';
    const id = p.towerId || '';
    const who = id && type && !id.toLowerCase().startsWith(type.toLowerCase()) ? [type, id] : [id || type || `Slot ${p.slot}`];
    paintDetails([...who, `slot ${p.slot}`, plane.charAt(0).toUpperCase() + plane.slice(1)], els.metaStatus.textContent, els.metaStatus.className);
  }

  function clearSelection() {
    clearActionSelection();
    if (state.selectedIndex >= 0) {
      state.markerEls[state.selectedIndex]?.classList.remove('selected');
    }
    state.selectedIndex = -1;
    clearKeepOut();
    updateRangeVisibility();
    setUnitColor(null);
    setSelectionFlag(false);
    showPlacementPanel();
    els.actionNotes.replaceChildren();
    els.actionNotes.hidden = true;
    syncActionMapSelection();
    els.selectedName.textContent = 'Nothing selected';
    els.selectedName.title = '';
    for (const el of [
      els.metaSlot,
      els.metaId,
      els.metaPlane,
      els.metaRing,
      els.metaClear,
      els.metaRange,
      els.metaStatus,
    ]) {
      el.textContent = '—';
      el.className = '';
    }
    showCoords('', '');
    hideDetails();
    updateFootprintControls(null);
    els.portrait.style.display = 'none';
    els.portraitFallback.style.display = 'block';
    els.portraitSkeleton.hidden = true;
    syncControls();
    showInList(0);
  }

  function ensureMarkerVisible(p) {
    const rect = els.viewport.getBoundingClientRect();
    const dp = displayPoint(p);
    const sx = state.offsetX + dp.x * state.scale;
    const sy = state.offsetY + dp.y * state.scale;
    const pad = 60;
    if (sx < pad || sx > rect.width - pad || sy < pad || sy > rect.height - pad) centerOnPlacement(p);
  }

  // Puts the tower in the middle of the map view (a map that fits along an axis stays centred along it).
  function centerOnPlacement(p) {
    const rect = els.viewport.getBoundingClientRect();
    const dp = displayPoint(p);
    state.offsetX = rect.width / 2 - dp.x * state.scale;
    state.offsetY = rect.height / 2 - dp.y * state.scale;
    clampPan();
    applyWorldTransform();
  }

  // The issue of a tower in a no-build zone: select that tower and centre the map on it.
  function showZoneTower(step) {
    if (!state.doc || state.codeMode || state.calibrationWorld || !step) return;
    const index = state.doc.placements.findIndex((p) => Number(p.lineNo) === Number(step.lines[0]));
    if (index < 0) return;
    linked(() => selectPlacement(index));
    centerOnPlacement(state.doc.placements[index]);
  }

  async function updatePortrait(name) {
    els.portrait.style.display = 'none';
    els.portraitFallback.style.display = 'block';
    if (!name) {
      els.portraitSkeleton.hidden = true;
      return;
    }

    els.portraitSkeleton.hidden = false;
    const docId = openDocId();
    if (!state.portraitCache.has(name)) {
      const gen = portraitGen;
      try {
        ensureHost();
        const data = await ahk.GetPortrait(name);
        if (docId === openDocId() && gen === portraitGen) state.portraitCache.set(name, data ? String(data) : '');
      } catch {
        if (docId === openDocId() && gen === portraitGen) state.portraitCache.set(name, '');
      }
    }
    // The skeleton and the counters belong to what is selected now, not to the strategy this answer was asked for.
    if (docId !== openDocId()) return;
    els.portraitSkeleton.hidden = true;

    const stillSelected = selectedTowerName() === name;
    const src = state.portraitCache.get(name);
    if (src && stillSelected) {
      els.portrait.src = src;
      els.portrait.style.display = 'block';
      els.portraitFallback.style.display = 'none';
    }
    refreshPortraitStatus().then(updateHealth);
  }

  function applyPortraitStatus(payload) {
    const total = Number(payload?.total || 0);
    const available = Number(payload?.available || 0);
    const missing = Array.isArray(payload?.missing) ? payload.missing : [];
    state.portraitStatus = { total, available, missing };
    els.portraitStatusBadge.textContent = `${available}/${total}`;
    els.portraitStatusBadge.classList.toggle('complete', total > 0 && available >= total);
    els.portraitStatusBadge.title = missing.length
      ? `Missing: ${missing.join(', ')}`
      : total
        ? 'All loadout portraits are cached'
        : 'No strategy loaded';
  }

  async function refreshPortraitStatus() {
    if (!state.doc) {
      applyPortraitStatus({ total: 0, available: 0, missing: [] });
      return state.portraitStatus;
    }
    // The counters are the open strategy's: an answer for the one before is not applied on this one.
    const docId = openDocId();
    try {
      ensureHost();
      const raw = await ahk.GetPortraitStatus();
      if (docId !== openDocId()) return state.portraitStatus;
      applyPortraitStatus(raw ? JSON.parse(String(raw)) : null);
    } catch {
      if (docId !== openDocId() || !state.doc) return state.portraitStatus;
      applyPortraitStatus({ total: state.doc.requiredTowers.length, available: 0, missing: [] });
    }
    return state.portraitStatus;
  }

  async function refreshSelectedPortrait() {
    if (!state.doc || state.selectedIndex < 0) return;
    const name = state.doc.placements[state.selectedIndex].towerName || '';
    if (!name) return;
    const done = busy(els.refreshSelectedBtn, 'Fetching…');
    try {
      ensureHost();
      setStatus(`Refreshing the ${name} portrait…`);
      const data = await ahk.RefreshPortrait(name);
      state.portraitCache.delete(name);
      if (data) state.portraitCache.set(name, String(data));
      await updatePortrait(name);
      setStatus(data ? `${name} portrait refreshed.` : `Could not refresh ${name}; the previous portrait was kept.`);
      toast(
        data ? `${name} portrait refreshed.` : `${name} portrait could not be refreshed.`,
        data ? 'success' : 'warn',
      );
    } catch (err) {
      setStatus(`Portrait refresh failed: ${err.message || err}`);
    } finally {
      done();
    }
  }

  async function syncLoadoutPortraits() {
    if (!state.doc) return;
    const done = busy(els.syncPortraitsBtn, 'Repairing…');
    try {
      ensureHost();
      setStatus('Syncing missing portraits for this loadout…');
      const docId = openDocId();
      const raw = await ahk.SyncLoadoutPortraits();
      // The portraits belong to the macro folder, not to the document: they are asked for again even if it changed.
      clearPortraits();
      if (docId !== openDocId()) return;
      let payload = null;
      try {
        payload = raw ? JSON.parse(String(raw)) : null;
      } catch {
        payload = null;
      }
      if (payload) applyPortraitStatus(payload);
      else await refreshPortraitStatus();
      if (state.selectedIndex >= 0) await updatePortrait(state.doc.placements[state.selectedIndex].towerName || '');
      updateHealth();
      const missing = state.portraitStatus.missing;
      const ready = `${state.portraitStatus.available}/${state.portraitStatus.total}`;
      setStatus(
        missing.length
          ? `Portrait sync finished • ${ready} ready • missing: ${missing.join(', ')}.`
          : `Portraits ready • ${ready}.`,
      );
      toast(
        missing.length
          ? `Portrait repair finished: ${ready} ready.`
          : `All ${state.portraitStatus.total} loadout portraits are ready.`,
        missing.length ? 'warn' : 'success',
      );
    } catch (err) {
      setStatus(`Portrait sync failed: ${err.message || err}`);
    } finally {
      done();
    }
  }

  function updateFootprintControls(p) {
    const selected = p || (state.selectedIndex >= 0 ? state.doc?.placements[state.selectedIndex] : null);
    const enabled = Boolean(selected);
    const value = enabled ? effectiveFootprint(selected) : 1.5;

    els.footprintInput.disabled = !enabled;
    els.footprintInput.value = String(value);
    els.footprintValue.textContent = enabled ? value.toFixed(2) : '—';

    els.syncFootprintBtn.disabled = !enabled;
    els.syncFootprintBtn.title = enabled
      ? `Apply ${value.toFixed(2)} to every ${selected.towerName || `slot ${selected.slot}`} placement`
      : 'Select a placement first';
    els.resetFootprintBtn.disabled = !enabled || !Object.hasOwn(selected, 'footprintOverride');
    els.resetFootprintBtn.title = enabled
      ? `Reset to the catalog size (${catalogFootprint(selected).toFixed(2)})`
      : 'Select a placement first';
  }

  function setFootprint(index, value, reset = false) {
    if (!state.doc || index < 0 || index >= state.doc.placements.length) return;
    const p = state.doc.placements[index];
    if (reset) delete p.footprintOverride;
    else p.footprintOverride = Math.round(clamp(Number(value) || catalogFootprint(p), 0.25, 4) * 100) / 100;

    updateFootprintPosition(index);
    recomputeCollisions();
    updateFootprintControls(p);
    if (state.selectedIndex === index) renderSelectedMeta();
    updateHealth();
    setStatus(
      `${p.towerName || `Slot ${p.slot}`} placement footprint set to ${effectiveFootprint(p).toFixed(2)} studs for this editor session.`,
    );
  }

  function syncFootprintAcrossTower() {
    if (!state.doc || state.selectedIndex < 0) return;
    const selected = state.doc.placements[state.selectedIndex];
    const targetName = String(selected.towerName || '')
      .trim()
      .toLowerCase();
    const targetSlot = Number(selected.slot) || 0;
    const value = effectiveFootprint(selected);
    let count = 0;

    state.doc.placements.forEach((placement, index) => {
      const sameTower = targetName
        ? String(placement.towerName || '')
          .trim()
          .toLowerCase() === targetName
        : (Number(placement.slot) || 0) === targetSlot;
      if (!sameTower) return;
      placement.footprintOverride = value;
      updateFootprintPosition(index);
      count++;
    });

    recomputeCollisions();
    updateFootprintControls(selected);
    renderSelectedMeta();
    updateHealth();
    setStatus(
      `Synced footprint ${value.toFixed(2)} studs to ${count} ${selected.towerName || `slot ${selected.slot}`} placement${count === 1 ? '' : 's'}.`,
    );
  }

  function movePlacement(index, x, y, mergeKey = '') {
    return movePoint(state.doc?.placements[index], x, y, mergeKey, () => paintPlacement(index));
  }

  function paintPlacement(index) {
    const p = state.doc.placements[index];
    const failed = failedHere(p, index);
    if (Boolean(p.replayFailed) !== failed) {
      p.replayFailed = failed;
      updateReplaySummary();
    }
    updateMarkerPosition(index);
    updateFootprintPosition(index);
    state.footprintEls[index]?.classList.toggle('replay-failed', Boolean(p.replayFailed));
    updateRangePosition(index);
    syncReplayRows();
    refreshActionGeometry();
    recomputeCollisions(index);
    if (state.selectedIndex === index) {
      showCoords(p.x, p.y);
      renderSelectedMeta();
    }
  }

  // How far a point can go: the corners of the canvas in the numbers of its command. One that is already outside is not
  // brought in by itself: it can come closer, not go further.
  function moveLimits(item) {
    const d = state.doc;
    const border = windowBorder();
    const b = MacroCoords.boundsFor(commandOf(item), Number(d.strategyWidth), Number(d.strategyHeight), border.x, border.y, imageClientOptions());
    // A command without coordinates has nothing to move.
    if (!b) return null;
    return { minX: Math.min(b.minX, item.x), minY: Math.min(b.minY, item.y), maxX: Math.max(b.maxX, item.x), maxY: Math.max(b.maxY, item.y) };
  }

  // `mergeKey`: a run of arrow presses on the same step is one entry of the history. False: it could not be moved; null: it
  // is there already.
  function movePoint(item, x, y, mergeKey, paint) {
    // While the calibration view is open the numbers on screen are pixels of the captured client, not of the strategy.
    if (!item || state.calibrationWorld || state.dragging || state.actionDragging) return false;
    const limits = moveLimits(item);
    if (!limits) return false;
    const next = {
      x: Math.round(clamp(Number(x) || 0, limits.minX, limits.maxX)),
      y: Math.round(clamp(Number(y) || 0, limits.minY, limits.maxY)),
    };
    if (item.x === next.x && item.y === next.y) return null;
    const before = renderText();
    const old = { x: item.x, y: item.y };
    Object.assign(item, next);
    return recordMove(item, old, before, mergeKey, paint);
  }

  // A move is a change of the text or it did not happen: when the line cannot be rewritten the point goes back.
  function recordMove(item, old, before, mergeKey, paint) {
    const after = renderText();
    const moved = after !== before;
    if (!moved) Object.assign(item, old);
    paint();
    if (moved) {
      session.record({ before, after, focusLine: Number(item.lineNo), label: 'move', mergeKey });
    } else {
      const why = `Not moved: line ${item.lineNo} is written in a way the Lab cannot change. Edit it in Code.`;
      setStatus(why);
      toast(why, 'warn', 5600);
    }
    return moved;
  }

  // X and Y say where the selected point is until something else is typed in them. Typed is unsaved work, until it is confirmed
  // (Enter, Move) or the point is painted again.
  let shownCoords = ['', ''];
  const coordsTyped = () => [els.xInput, els.yInput].some((input, i) => String(input.value) !== shownCoords[i]);
  const selectedPoint = () => state.doc?.spatialActions?.[state.selectedActionIndex] || state.doc?.placements[state.selectedIndex];

  function showCoords(x, y) {
    const typed = coordsTyped();
    els.xInput.value = x;
    els.yInput.value = y;
    shownCoords = [String(els.xInput.value), String(els.yInput.value)];
    if (typed) refreshDirty();
  }

  // False when the numbers are not a place it can go to. keepBad: they stay in their field, to be corrected.
  function applyCoordinateInputs({ keepBad = false } = {}) {
    const selected = selectedPoint();
    if (!selected) return true;
    const raw = [els.xInput, els.yInput].map((input) => input.value.trim());
    const bad = raw.findIndex((v) => v === '' || !Number.isFinite(Number(v)));
    if (bad >= 0) {
      if (keepBad) [els.xInput, els.yInput][bad].focus();
      else showCoords(selected.x, selected.y);
      toast('X and Y must both be numbers.', 'warn');
      return false;
    }
    if (state.calibrationWorld) {
      showCoords(selected.x, selected.y);
      setStatus('Not moved: the map shows the calibration capture. Close the calibration first.');
      return false;
    }
    const isAction = state.selectedActionIndex >= 0;
    const moved = isAction ? moveAction(state.selectedActionIndex, ...raw) : movePlacement(state.selectedIndex, ...raw);
    if (moved) {
      setStatus(isAction ? `${selected.label} destination moved to (${selected.x}, ${selected.y}).` : `${selected.towerName || `Slot ${selected.slot}`} moved to (${selected.x}, ${selected.y}).`);
      if (!isAction) flashKeepOut(state.selectedIndex);
    } else showCoords(selected.x, selected.y);
    return moved !== false;
  }

  // What is typed in a field and not confirmed yet.
  const halfTyped = () => [...(coordsTyped() ? [`${els.xInput.value}, ${els.yInput.value}`] : []), ...stepList.drafts(), ...(settingsForm?.drafts() || [])];

  function dropDrafts() {
    stepList.dropDrafts();
    settingsForm?.dropDrafts();
  }

  // Before anything that needs the whole strategy (save, replay, Code, close, open): what is half typed is confirmed, as with
  // Enter, and its change awaited. False when it was not accepted: the reason is on screen.
  let confirming = null;
  async function confirmField() {
    if (!state.doc) return true;
    const docId = openDocId();
    if (coordsTyped() && !applyCoordinateInputs({ keepBad: true })) return false;
    const edits = [];
    for (const [view, panel] of [[stepList, 'steps'], [settingsForm, 'strategy']]) {
      confirming = edits;
      let ok = !view || view.commit();
      if (!ok && RAIL_PANELS.find(([name]) => name === panel)[2].hidden) {
        // It was left half typed behind another tab: the field can only take the focus on screen.
        showRailPanel(panel);
        ok = view.commit();
      }
      confirming = null;
      if (!ok) {
        setStatus('A field has a value that cannot be used yet. Correct it, or press Esc in it to leave it as it was.');
        return false;
      }
    }
    return (await Promise.all(edits)).every(Boolean) && docId === openDocId();
  }

  // ---- one history for every change of the text (edit-session.js) ----
  let lastApplied = null;

  function sayNotDone(message) {
    setStatus(message);
    toast(message, 'warn', 5600);
  }

  const session = EditSession.create({
    getText: renderText,
    getDocId: openDocId,
    parse: readEditedText,
    install: installEdit,
    applyOp: (text, op) => {
      const result = StepModel.apply(text, op, stepContext());
      lastApplied = { op, result };
      return result;
    },
    // applyCodeEdits records its own change, whoever calls it.
    flush: async () => (await applyCodeEdits({ silent: true })) && !state.codeEdited,
    onError: sayNotDone,
    onChange: () => {
      refreshSteps();
      followPick();
      refreshDirty();
      syncControls();
    },
    stepModel: StepModel,
  });

  // The tower in the hand is put down before another version of the document takes its place.
  let dragWaiters = [];
  function dragEnded() {
    const waiting = dragWaiters;
    dragWaiters = [];
    waiting.forEach((resolve) => resolve());
  }

  async function readEditedText(text, docId) {
    ensureHost();
    const answer = parseHostJson(await ahk.ParseStrategyText(text, docId));
    if (state.dragging || state.actionDragging) await new Promise((resolve) => dragWaiters.push(resolve));
    if (state.codeEdited) return { ok: false, code: 'code_edited', error: 'You typed in Code meanwhile, so that change was not made. Try again.' };
    return answer;
  }

  // The changes of the open document that the host has not answered yet: they are unsaved work already.
  const pendingEdits = new Set();

  // How many edits ended refused (or threw) since the page started. Callers compare it with what it was when they began.
  let refusals = 0;

  // Waits for them, also for the ones that come in meanwhile. False when another strategy was opened meanwhile, or when an
  // edit was refused during the wait: what is on screen is then the old value, and its reason is already in the status and
  // a toast. Asking again (nothing pending) goes on normally. since: `refusals` when the action began. An action that calls
  // confirmField first takes it before that, because an edit can be refused while the field is being confirmed.
  async function settleEdits(since = refusals) {
    const docId = openDocId();
    while (pendingEdits.size) {
      const waiting = [...pendingEdits];
      await session.idle();
      // idle() can answer before the edit's own continuation runs: wait for each verdict.
      await Promise.all(waiting.map((edit) => edit.verdict));
    }
    return docId === openDocId() && refusals === since;
  }

  async function trackEdit(start) {
    const edit = {};
    pendingEdits.add(edit);
    try {
      const running = start();
      // A refusal (not a discarded edit, not an empty history) is counted, unless opening another strategy forgot the edit.
      edit.verdict = Promise.resolve(running).then((result) => {
        if (pendingEdits.has(edit) && result && result.ok === false && !result.discarded && !result.empty) refusals += 1;
      }, () => {
        if (pendingEdits.has(edit)) refusals += 1;
      });
      refreshDirty();
      const result = await running;
      // Opening another strategy forgets the edits of the one before.
      return pendingEdits.has(edit) ? result : null;
    } finally {
      if (pendingEdits.delete(edit)) {
        refreshDirty();
        syncControls();
      }
    }
  }

  // Every change that is not a move on the map: an operation of the step list or of the settings form. meta.basis is the
  // text the user was looking at. True when it was made.
  async function applyStepOp(op, meta) {
    if (!state.doc) return false;
    const blocked = historyBlocked();
    if (blocked) setStatus('Nothing was changed: close the calibration or the dialog that is open first.');
    const complete = blocked ? null : op.type === 'insert' ? completeInsert(op) : op;
    const result = complete && (await trackEdit(() => session.run(complete, { basis: steps.text, ...meta })));
    if (complete && !result) return false;
    if (!complete || !result.ok) {
      stepList.restore();
      settingsForm?.restore();
      return false;
    }
    return true;
  }

  // While a capture is on screen the map is not the strategy, and a dialog covers it.
  function historyBlocked() {
    return Boolean(state.calibrationWorld) || state.calibration.marking || state.calibration.open || !els.zonesModal.hidden || !els.mapTourModal.hidden;
  }

  async function travel(move, can) {
    if (!state.doc || historyBlocked()) return;
    if (state.codeEdited) {
      // What was typed is the last change: it goes into the history first, or stays in the box with its reason.
      if (!(await settleEdits()) || !(await applyCodeEdits({ silent: true })) || state.codeEdited) return;
    }
    // A change that is on its way can be undone too: the history takes them in order.
    if (pendingEdits.size || can()) await trackEdit(move);
  }

  function undo() {
    return travel(session.undoResult, session.canUndo);
  }

  function redo() {
    return travel(session.redoResult, session.canRedo);
  }

  // What the host was last told with SetDirty, null when that may not have arrived. It closes without asking when it thinks
  // nothing is unsaved, so every change is sent at once (the calls arrive in order) and one that failed is sent again.
  let reportedDirty = false;
  let dirtyTurn = 0;
  const DIRTY_RETRY_MS = 400;

  function reportDirty() {
    if (reportedDirty === state.dirty || typeof window.ahk?.SetDirty !== 'function') return;
    const turn = ++dirtyTurn;
    reportedDirty = state.dirty;
    const failed = () => {
      window.clearTimeout(timer);
      // Only the last one matters: the host was told something newer.
      if (turn !== dirtyTurn) return;
      dirtyTurn += 1;
      reportedDirty = null;
      window.setTimeout(reportDirty, DIRTY_RETRY_MS);
    };
    // A host that never answers counts as a failure.
    const timer = window.setTimeout(failed, 3000);
    try {
      Promise.resolve(window.ahk?.SetDirty?.(state.dirty)).then(() => window.clearTimeout(timer), failed);
    } catch {
      failed();
    }
  }

  function refreshDirty() {
    setDirty(Boolean(state.doc) && (pendingEdits.size > 0 || halfTyped().length > 0 || StratText.hasUnsavedChanges(state.savedText, renderText(), state.codeEdited)));
  }

  function setDirty(value) {
    state.dirty = Boolean(value);
    els.docDirty.hidden = !state.dirty;
    // "Saved" is about the document as it was; a new change makes that notice stale. Warnings and errors stay.
    if (state.dirty && saveNoticeKind === 'ok') hideSaveNotice();
    els.saveCopyBtn.classList.toggle('is-dirty', state.dirty);
    els.overwriteBtn.classList.toggle('is-dirty', state.dirty);
    if (reportedDirty === state.dirty) return;
    reportDirty();
  }

  // The text of the strategy as it is now. A tower that is still in the hand is where it was picked up: nothing is saved,
  // replayed or edited from a drag that has not ended.
  function renderText() {
    if (!state.doc) return '';
    const settled = (list, drag) => (drag ? list.map((item, i) => (i === drag.index ? { ...item, x: drag.oldX, y: drag.oldY } : item)) : list);
    return StratText.renderStrategyText(
      state.doc.text,
      settled(state.doc.placements, state.dragging),
      settled(state.doc.spatialActions, state.actionDragging),
      window.StrategySpatial?.rewriteLine,
    );
  }

  function parseHostJson(raw) {
    if (raw && typeof raw === 'object') return raw;
    if (!raw) return { ok: false, code: 'no_answer', error: 'The host did not answer.' };
    try {
      const value = JSON.parse(String(raw));
      if (value && typeof value === 'object') return value;
    } catch { }
    return { ok: false, code: 'write_failed', error: 'The host sent an unreadable answer.' };
  }

  function sameFilePath(a, b) {
    const norm = (value) => String(value || '').replace(/\//g, '\\').toLowerCase();
    return Boolean(a) && norm(a) === norm(b);
  }

  // `text` is what was SENT to the host: it is what the file has now. Saving moves only that reference; the open document,
  // the text in the editor and the history stay, so whatever was done while the host was writing is an unsaved change.
  function markSaved(text) {
    state.savedText = text;
    refreshDirty();
    syncControls();
  }

  let saveNoticeKind = '';

  // The result of the last save, written next to the map: saved, saved with a warning, or not saved and why.
  function showSaveNotice(kind, title, body) {
    saveNoticeKind = kind;
    for (const k of ['ok', 'warn', 'bad']) els.saveNotice.classList.toggle(`is-${k}`, k === kind);
    els.saveNoticeTitle.textContent = title;
    els.saveNoticeBody.textContent = body || '';
    els.saveNotice.hidden = false;
  }

  function hideSaveNotice() {
    saveNoticeKind = '';
    els.saveNotice.hidden = true;
  }

  function announceSaved(result, what) {
    if (result.verified === false) {
      showSaveNotice(
        'warn',
        'Saved, but not verified',
        `${what} The file was replaced, but it could not be read back to check it. Open it again to be sure.`,
      );
    } else {
      // The normal success is the status bar plus a short toast; the strip stays for warnings and errors.
      hideSaveNotice();
    }
  }

  function announceNotSaved(message) {
    showSaveNotice('bad', 'Not saved', message);
  }

  const displacedPaths = new Set();

  // Another program saved the same file at that very moment and its version was kept in the backups. This strip is not
  // about the open document: it stays until it is dismissed.
  function noteDisplaced(result) {
    if (!result.displaced) return;
    displacedPaths.add(String(result.displaced));
    els.displacedNoticeBody.textContent = `Your version is in the file. The version the other program wrote was kept in: ${[...displacedPaths].join(' ; ')}`;
    els.displacedNotice.hidden = false;
  }

  function dismissDisplaced() {
    displacedPaths.clear();
    els.displacedNotice.hidden = true;
  }

  const NEWER_CHANGES_TEXT = 'Saved, with newer unsaved changes.';

  const STALE_DOCUMENT_TEXT = 'Another strategy was opened meanwhile. Nothing was saved.';

  function backupNote(result) {
    return result.backup ? ` The previous version was copied to ${result.backup}` : '';
  }

  // The file is saved; only the record that would repair an interrupted save is missing.
  function journalNote(result) {
    return result.journalError ? ` The recovery record of this save could not be kept (${result.journalError}); the file is fine.` : '';
  }

  // A save belongs to the strategy it was asked for. When another one is open by the time the host answers, the messages
  // name the file and nothing of the new document changes.
  function saveContext() {
    const docId = openDocId();
    const name = state.doc.name || 'The strategy';
    const sameDoc = () => Boolean(state.doc) && openDocId() === docId;
    return {
      docId,
      name,
      path: state.doc.path,
      sameDoc,
      about: (text) => (sameDoc() ? text : `${name}: ${text}`),
      changedSince: (text) => sameDoc() && (state.codeEdited || halfTyped().length > 0 || renderText() !== text),
    };
  }

  async function saveCopy() {
    const since = refusals;
    if (!state.doc || !(await confirmField()) || !(await settleEdits(since))) return;
    if (!(await applyCodeEdits())) return;
    const save = saveContext();
    const done = busy(els.saveCopyBtn, 'Saving…');
    try {
      ensureHost();
      const text = renderText();
      const result = parseHostJson(await ahk.SaveCopy(text, save.docId));
      noteDisplaced(result);
      if (result.ok) {
        const overOpenFile = sameFilePath(result.path, save.path);
        if (overOpenFile && save.sameDoc()) markSaved(text);
        const newer = save.changedSince(text);
        announceSaved(
          result,
          save.about(overOpenFile ? 'The open file was replaced.' : `A copy was written to ${pathTail(result.path, 3)}. The original is unchanged.`),
        );
        setStatus(`${newer ? `${NEWER_CHANGES_TEXT} ` : ''}Saved copy: ${result.path}.${backupNote(result)}${journalNote(result)}`);
        if (newer) toast(`${NEWER_CHANGES_TEXT} What you changed during the save is not in the file.`, 'warn', 6000, result.path);
        else if (result.verified !== false)
          toast(
            save.about(
              result.backup
                ? `Copy saved. The file it replaced was backed up in ${pathTail(result.backup, 3)}`
                : overOpenFile
                  ? 'Strategy saved over the open file.'
                  : 'Strategy copy saved. The original is unchanged.',
            ),
            'success',
            result.backup ? 6000 : 2800,
            result.path,
          );
      } else if (result.cancelled) {
        setStatus('Save canceled.');
      } else if (result.code === 'stale_document') {
        const message = save.about(result.error || STALE_DOCUMENT_TEXT);
        setStatus(message);
        announceNotSaved(message);
        toast(message, 'error', 7000);
      } else if (result.code === 'changed_on_disk') {
        const message = save.about(
          'That file changed on disk after this strategy was opened. Nothing was written. Save the copy under another name, or use Overwrite (it keeps a copy of the version on disk).',
        );
        setStatus(message);
        announceNotSaved(message);
        toast(message, 'error', 7000);
      } else {
        throw new Error(result.error || 'The strategy could not be written.');
      }
    } catch (err) {
      const message = save.about(String(err.message || err));
      setStatus(`Save failed: ${message}`);
      announceNotSaved(message);
      toast(`Save failed: ${message}`, 'error');
    } finally {
      done();
    }
  }

  async function overwrite() {
    if (!state.doc) return;
    if (state.notCommitted) {
      setStatus('Overwrite is blocked: this strategy was not opened completely. Open it again first.');
      return;
    }
    const since = refusals;
    if (!(await confirmField()) || !(await settleEdits(since)) || !(await applyCodeEdits())) return;
    const save = saveContext();
    const reencode = state.doc.roundTrip === false;
    const confirmed = await askConfirm({
      title: 'Overwrite the original strategy?',
      body:
        `${save.name} is rewritten in place. A verified copy of the current file is saved first in the Strategy Lab backups folder.` +
        (reencode
          ? ` This file cannot be written back exactly as it is: its text encoding will change when it is saved${state.doc.roundTripReason ? ` (${state.doc.roundTripReason})` : ''}.`
          : ''),
      confirmLabel: 'Overwrite',
      danger: true,
    });
    if (!confirmed) {
      setStatus('Overwrite canceled.');
      return;
    }
    if (!save.sameDoc()) {
      setStatus('Overwrite canceled: another strategy was opened. Nothing was saved.');
      return;
    }

    const done = busy(els.overwriteBtn, 'Saving…');
    try {
      ensureHost();
      const text = renderText();
      let result = parseHostJson(await ahk.OverwriteStrategy(text, false, save.docId));
      if (!result.ok && result.code === 'changed_on_disk') {
        if (!save.sameDoc()) throw new Error('it changed on disk after it was opened, and another strategy is open now. Nothing was written.');
        const again = await askConfirm({
          title: 'This strategy changed on disk',
          body: `${save.name} was modified outside Strategy Lab after you opened it. Overwriting replaces that newer version with your edits. A copy of the version that is on disk is saved first.`,
          confirmLabel: 'Overwrite anyway',
          danger: true,
        });
        if (!again || !save.sameDoc()) {
          setStatus('Overwrite canceled. The file on disk was not touched.');
          return;
        }
        result = parseHostJson(await ahk.OverwriteStrategy(text, true, save.docId));
      }
      noteDisplaced(result);
      if (result.ok) {
        if (save.sameDoc()) markSaved(text);
        const newer = save.changedSince(text);
        announceSaved(result, save.about('The original strategy was replaced.'));
        setStatus(`${newer ? NEWER_CHANGES_TEXT : save.sameDoc() ? 'Saved.' : `Saved ${save.name}.`}${backupNote(result)}${journalNote(result)}`);
        if (newer) toast(`${NEWER_CHANGES_TEXT} What you changed during the save is not in the file.`, 'warn', 6000, result.path || save.path);
        else if (result.verified !== false)
          // Short on purpose: the full path of the backup is in the status bar.
          toast(
            save.about(result.backup ? 'Saved over the original. Backup in Backups.' : 'Saved over the original.'),
            'success',
            result.backup ? 6000 : 2800,
            result.path || save.path,
          );
      } else if (result.cancelled) {
        setStatus('Overwrite canceled.');
      } else if (result.code === 'stale_document') {
        const message = save.about(result.error || STALE_DOCUMENT_TEXT);
        setStatus(message);
        announceNotSaved(message);
        toast(message, 'error', 7000);
      } else {
        throw new Error(result.error || 'The strategy could not be written.');
      }
    } catch (err) {
      const message = save.about(String(err.message || err));
      setStatus(`Overwrite failed: ${message}`);
      announceNotSaved(message);
      toast(`Overwrite failed: ${message}`, 'error');
    } finally {
      done();
    }
  }

  // The room Fit gives the map: a margin at the sides and, above and below, the floating controls.
  function mapRoom(rect) {
    const margin = 16;
    // The floating controls sit over the map: View at the top (12 px + 32 px) and the zoom pill at the bottom (12 px + 38 px),
    // each with a margin of 8 px, so Fit never leaves a corner of the map under one of them.
    // On a canvas too low for them (a small window, a short panel) they would leave the map one line: the plain margin then.
    const roomy = rect.height >= 320;
    const top = roomy ? 12 + 32 + 8 : margin;
    const bottom = roomy ? 12 + 38 + 8 : margin;
    return { margin, top, room: Math.max(1, rect.height - top - bottom) };
  }

  // Along an axis where the whole map fits in that room it stays centred, as Fit leaves it: zooming out around a corner cannot
  // open an empty strip at one side. A map larger than the room is not touched, so the wheel keeps the point under the pointer
  // where it is. Dragging the map stays free.
  function clampPan() {
    const rect = els.viewport.getBoundingClientRect();
    if (rect.width < 2 || rect.height < 2) return;
    const { margin, top, room } = mapRoom(rect);
    const world = worldSize();
    const shownW = world.width * state.scale;
    const shownH = world.height * state.scale;
    if (shownW <= rect.width - margin * 2 + 0.5) state.offsetX = (rect.width - shownW) / 2;
    if (shownH <= room + 0.5) state.offsetY = top + (room - shownH) / 2;
  }

  function fitWorld(reset = false) {
    if (!state.doc || state.codeMode) return;
    const rect = els.viewport.getBoundingClientRect();
    if (rect.width < 2 || rect.height < 2) return;
    const { margin, top, room } = mapRoom(rect);
    const world = worldSize();
    state.fitScale = Math.max(0.01, Math.min((rect.width - margin * 2) / world.width, room / world.height));
    if (reset || state.scale < state.fitScale) state.scale = state.fitScale;
    state.offsetX = (rect.width - world.width * state.scale) / 2;
    state.offsetY = top + (room - world.height * state.scale) / 2;
    applyWorldTransform();
  }

  // One notch of zoom (dir 1 in, -1 out) keeping the world point under (mouseX, mouseY) where it is.
  function zoomBy(dir, mouseX, mouseY) {
    const wx = (mouseX - state.offsetX) / state.scale;
    const wy = (mouseY - state.offsetY) / state.scale;
    const next = clamp(state.scale * (dir > 0 ? 1.12 : 1 / 1.12), state.fitScale, state.fitScale * 6);
    state.offsetX = mouseX - wx * next;
    state.offsetY = mouseY - wy * next;
    state.scale = next;
    clampPan();
    applyWorldTransform();
  }

  function applyWorldTransform() {
    els.world.style.transform = `translate3d(${state.offsetX}px, ${state.offsetY}px, 0) scale(${state.scale})`;
    els.zoomLabel.textContent = `${Math.round((state.scale / state.fitScale) * 100)}%`;
    syncMarkerNumbers();
    syncActionScale();
  }

  // The number inside a tower marker is at least 10 px on screen; the marker itself does not grow. When the marker is
  // too small for the digits (zoomed far out) the number shows only on hover, focus or selection.
  function syncMarkerNumbers() {
    const s = state.scale;
    els.markerLayer.style.setProperty('--mk-font', `${Math.min(24, Math.max(12, 10 / s))}px`);
    els.markerLayer.dataset.nums = s >= 0.5 ? 'on' : 'off';
  }

  function screenToWorld(clientX, clientY) {
    const rect = els.viewport.getBoundingClientRect();
    return {
      x: (clientX - rect.left - state.offsetX) / state.scale,
      y: (clientY - rect.top - state.offsetY) / state.scale,
    };
  }

  function worldToStrategy(clientX, clientY, command = 'SpawnTower') {
    const pt = screenToWorld(clientX, clientY);
    return canvasToStrategy(pt.x, pt.y, command);
  }

  // Where a tower dropped at the pointer ends up: the strategy numbers, snapped to the nearest valid spot unless Alt is held
  // or Snap is off. Only the tower in hand is considered; nothing else moves.
  function towerTarget(p, except, clientX, clientY, noSnap) {
    const pt = screenToWorld(clientX, clientY);
    const raw = canvasToStrategy(pt.x, pt.y, 'SpawnTower');
    if (noSnap || !state.snapOn || !state.view) return { target: raw, snapped: false, stuck: false };
    const r = snapTower(p, except, pt, 'SpawnTower');
    if (!r) return { target: raw, snapped: false, stuck: true };
    if (!r.moved) return { target: raw, snapped: false, stuck: false };
    return { target: canvasToStrategy(r.x, r.y, 'SpawnTower'), snapped: true, stuck: false };
  }

  function placementTarget(index, clientX, clientY, noSnap) {
    return towerTarget(state.doc.placements[index], index, clientX, clientY, noSnap);
  }

  function placeSelectedAtPointer(clientX, clientY, noSnap = false) {
    if (!state.doc) return;
    if (state.selectedActionIndex >= 0) {
      const index = state.selectedActionIndex;
      const action = state.doc.spatialActions[index];
      const target = worldToStrategy(clientX, clientY, commandOf(action));
      if (moveAction(index, target.x, target.y))
        setStatus(`${action.label} destination moved to (${target.x}, ${target.y}).`);
      return;
    }
    if (state.selectedIndex < 0) {
      setStatus('Select a placement or action first, then right-click the map to move it there.');
      toast('Select a placement or action first, then right-click the map.', 'info', 2600);
      return;
    }
    const index = state.selectedIndex;
    const p = state.doc.placements[index];
    const pick = placementTarget(index, clientX, clientY, noSnap);
    const target = pick.target;
    const from = { x: p.x, y: p.y };
    if (movePlacement(index, target.x, target.y)) {
      const overlap = state.collisionSet.has(index) ? ' • projected overlap' : '';
      const note = pick.snapped ? ' • snapped to the nearest free spot' : pick.stuck ? ' • no free spot nearby' : '';
      setStatus(`Placed ${p.towerName || `Slot ${p.slot}`} at (${target.x}, ${target.y})${overlap}${note}.`);
      flashKeepOut(index);
    } else if (from.x === target.x && from.y === target.y) {
      setStatus(`${p.towerName || `Slot ${p.slot}`} is already at (${target.x}, ${target.y}).`);
    }
  }

  // A drag belongs to the document it started on: its index means nothing in the next one. What it was moving goes back.
  function cancelDrags() {
    const tower = state.dragging;
    const action = state.actionDragging;
    state.dragging = null;
    state.actionDragging = null;
    state.panning = null;
    action?.node?.classList.remove('dragging');
    els.viewport.classList.remove('panning');
    if (tower && state.doc?.placements[tower.index]) {
      Object.assign(state.doc.placements[tower.index], { x: tower.oldX, y: tower.oldY });
      paintPlacement(tower.index);
      clearKeepOut();
    }
    if (action && state.doc?.spatialActions?.[action.index]) {
      Object.assign(state.doc.spatialActions[action.index], { x: action.oldX, y: action.oldY });
      paintAction(action.index);
    }
    if (tower || action) refreshSteps(true);
    dragEnded();
  }

  function markerPointerDown(ev) {
    // While the captured client is on screen the numbers are not the strategy's (movePlacement refuses them too).
    if (!state.doc || ev.button !== 0 || state.calibration.marking || state.calibrationWorld || state.pick) return;
    ev.preventDefault();
    ev.stopPropagation();
    const index = Number(ev.currentTarget.dataset.index);
    blurMarkerFocus();
    selectPlacement(index, false);
    // The keys of the tower need the focus here, but not yet: a field of the side panel confirms what is typed when it loses it,
    // and that applies the document again in the middle of this press (finishMarkerDrag gives it at the end of a click).
    const p = state.doc.placements[index];
    state.dragging = { pointerId: ev.pointerId, index, oldX: p.x, oldY: p.y };
    showKeepOut(index);
    ev.currentTarget.setPointerCapture(ev.pointerId);
  }

  function markerPointerMove(ev) {
    if (!state.dragging || ev.pointerId !== state.dragging.pointerId) return;
    const index = state.dragging.index;
    const p = state.doc.placements[index];
    const target = placementTarget(index, ev.clientX, ev.clientY, ev.altKey).target;
    if (p.x === target.x && p.y === target.y) return;
    p.x = target.x;
    p.y = target.y;
    paintPlacement(index);
    showLivePoint(p);
  }

  // The end of a drag: one entry of the history, or nothing when the point is back where it was.
  function settleDrag(item, drag, paint) {
    const old = { x: drag.oldX, y: drag.oldY };
    if (item.x === old.x && item.y === old.y) {
      // It is not in the hand any more.
      paint();
      refreshSteps(true);
      return false;
    }
    const now = { x: item.x, y: item.y };
    Object.assign(item, old);
    const before = renderText();
    Object.assign(item, now);
    const moved = recordMove(item, old, before, '', paint);
    if (!moved) refreshSteps(true);
    return moved;
  }

  function finishMarkerDrag(ev) {
    if (!state.dragging || ev.pointerId !== state.dragging.pointerId) return;
    const drag = state.dragging;
    state.dragging = null;
    const p = state.doc.placements[drag.index];
    clearKeepOut();
    if (settleDrag(p, drag, () => paintPlacement(drag.index))) {
      recomputeCollisions();
      const overlap = state.collisionSet.has(drag.index) ? ' • projected overlap' : '';
      setStatus(`Moved ${p.towerName || `Slot ${p.slot}`} to (${p.x}, ${p.y})${overlap}.`);
    }
    // The press cancelled the browser's own focus: the keyboard is put on the tower once the click or the drag is over.
    if (ev.type === 'pointerup') state.markerEls[drag.index]?.focus({ preventScroll: true });
    dragEnded();
  }

  // A press on the empty map or on an action handle is cancelled, so the browser leaves the keyboard on the tower clicked
  // before it: without this, Delete and the letters would still act on a tower that is no longer the selection.
  function blurMarkerFocus() {
    const el = document.activeElement;
    if (el && state.markerEls.includes(el)) el.blur();
  }

  function actionPointerDown(ev) {
    if (!state.doc || ev.button !== 0 || state.calibration.marking || state.calibrationWorld || state.pick) return;
    ev.preventDefault();
    ev.stopPropagation();
    const index = Number(ev.currentTarget.dataset.index);
    blurMarkerFocus();
    selectAction(index, false);
    const action = state.doc.spatialActions[index];
    state.actionDragging = { pointerId: ev.pointerId, index, oldX: action.x, oldY: action.y, node: ev.currentTarget };
    ev.currentTarget.classList.add('dragging');
    ev.currentTarget.setPointerCapture(ev.pointerId);
  }

  function actionPointerMove(ev) {
    if (!state.actionDragging || ev.pointerId !== state.actionDragging.pointerId) return;
    const index = state.actionDragging.index;
    const action = state.doc.spatialActions[index];
    const target = worldToStrategy(ev.clientX, ev.clientY, commandOf(action));
    if (action.x === target.x && action.y === target.y) return;
    action.x = target.x;
    action.y = target.y;
    paintAction(index);
    showLivePoint(action);
  }

  function finishActionDrag(ev) {
    if (!state.actionDragging || ev.pointerId !== state.actionDragging.pointerId) return;
    const drag = state.actionDragging;
    state.actionDragging = null;
    drag.node?.classList.remove('dragging');
    const action = state.doc.spatialActions[drag.index];
    if (settleDrag(action, drag, () => paintAction(drag.index))) setStatus(`${action.label} destination moved to (${action.x}, ${action.y}).`);
    dragEnded();
  }

  els.actionLayer.addEventListener('pointermove', actionPointerMove);
  els.actionLayer.addEventListener('pointerup', finishActionDrag);
  els.actionLayer.addEventListener('pointercancel', finishActionDrag);

  for (const layer of [els.markerLayer, els.footprintLayer]) {
    layer.addEventListener('pointermove', markerPointerMove);
    layer.addEventListener('pointerup', finishMarkerDrag);
    layer.addEventListener('pointercancel', finishMarkerDrag);
  }

  els.viewport.addEventListener('contextmenu', (ev) => {
    if (!state.doc || state.calibration.marking) return;
    ev.preventDefault();
    if (state.pick) {
      setStatus('Click the map to choose the point. Esc leaves without a change.');
      return;
    }
    const actionHandle = ev.target.closest('.action-handle');
    if (actionHandle) {
      const index = Number(actionHandle.dataset.index);
      if (Number.isInteger(index)) {
        selectAction(index, false);
        setStatus('Action selected. Right-click an empty map position to move its destination there.');
      }
      return;
    }
    const marker = ev.target.closest('.marker');
    if (marker) {
      const index = Number(marker.dataset.index);
      if (Number.isInteger(index)) {
        selectPlacement(index, false);
        setStatus('Selected. Right-click an empty map position to move it there.');
      }
      return;
    }
    placeSelectedAtPointer(ev.clientX, ev.clientY, ev.altKey);
  });

  els.viewport.addEventListener('pointerdown', (ev) => {
    if (state.calibration.marking && ev.button === 0) {
      ev.preventDefault();
      addCalibrationMark(ev.clientX, ev.clientY);
      return;
    }
    if (!state.doc || ev.button !== 0 || (!state.pick && ev.target.closest('.marker, .footprint, .action-handle'))) return;
    ev.preventDefault();
    els.viewport.setPointerCapture(ev.pointerId);
    state.panning = {
      pointerId: ev.pointerId,
      startX: ev.clientX,
      startY: ev.clientY,
      ox: state.offsetX,
      oy: state.offsetY,
      moved: false,
    };
    els.viewport.classList.add('panning');
  });

  els.viewport.addEventListener('pointermove', (ev) => {
    if (state.pick && !state.panning?.moved) paintGhost(ev);
    if (!state.panning || ev.pointerId !== state.panning.pointerId) return;
    const dx = ev.clientX - state.panning.startX;
    const dy = ev.clientY - state.panning.startY;
    if (Math.abs(dx) > 3 || Math.abs(dy) > 3) state.panning.moved = true;
    state.offsetX = state.panning.ox + dx;
    state.offsetY = state.panning.oy + dy;
    applyWorldTransform();
  });

  function finishPan(ev) {
    if (!state.panning || ev.pointerId !== state.panning.pointerId) return;
    const tapped = ev.type === 'pointerup' && !state.panning.moved;
    state.panning = null;
    els.viewport.classList.remove('panning');
    if (tapped && state.pick) {
      pickAt(ev);
      return;
    }
    if (tapped && !state.calibration.marking) blurMarkerFocus();
    if (tapped && (state.selectedIndex >= 0 || state.selectedActionIndex >= 0) && !state.calibration.marking) {
      clearSelection();
      setStatus('Selection cleared.');
    }
  }
  els.viewport.addEventListener('pointerup', finishPan);
  els.viewport.addEventListener('pointercancel', finishPan);
  els.viewport.addEventListener('pointerleave', () => els.ghostLayer.replaceChildren());

  els.viewport.addEventListener(
    'wheel',
    (ev) => {
      if (!state.doc) return;
      ev.preventDefault();
      const rect = els.viewport.getBoundingClientRect();
      zoomBy(ev.deltaY < 0 ? 1 : -1, ev.clientX - rect.left, ev.clientY - rect.top);
      if (state.pick) paintGhost(ev);
    },
    { passive: false },
  );
  // The + and - buttons are one notch of the wheel, around the centre of the map.
  const zoomFromCentre = (dir) => {
    if (!state.doc || state.codeMode) return;
    const rect = els.viewport.getBoundingClientRect();
    zoomBy(dir, rect.width / 2, rect.height / 2);
  };
  els.zoomInBtn.addEventListener('click', () => zoomFromCentre(1));
  els.zoomOutBtn.addEventListener('click', () => zoomFromCentre(-1));

  const replayId = (p, index) => String(p.towerId || `tower_${index + 1}`);
  const placeOf = (p) => `${p.x}, ${p.y}`;
  // A tower the replay could not place failed where it was then: moved somewhere else, by whatever means, it is corrected until
  // the next replay says so. The steps of a replay that is still followed are the same ones in the same order (replayShape).
  const movedSince = (p, index) => state.replay.at[index] !== undefined && state.replay.at[index] !== placeOf(p);
  const failedHere = (p, index) => state.replay.failedIds.has(replayId(p, index)) && !movedSince(p, index);

  function replayStatus(p, index) {
    if (p.replayFailed) return 'failed';
    const status = state.replay.steps.get(replayId(p, index)) || 'pending';
    return status === 'failed' && movedSince(p, index) ? 'pending' : status;
  }

  function replayStatusLabel(p, index) {
    switch (replayStatus(p, index)) {
      case 'upgraded':
        return 'Placed + upgraded';
      case 'upgrading':
        return 'Upgrading…';
      case 'upgrade_failed':
        return 'Placed • upgrade failed';
      case 'placed':
        return 'Placed';
      case 'failed':
        return 'Placement failed';
      default:
        return replayIsLive() ? 'Waiting' : 'Ready';
    }
  }

  const REPLAY_BAR_CLASSES = ['is-running', 'is-waiting', 'is-ok', 'is-partial', 'is-failed', 'is-rejected', 'is-silent'];

  // The state of the run, as the class the stylesheet colours: running, waiting for the user, ok, partial, failed,
  // rejected, no answer.
  function replayBarClass(view) {
    switch (view) {
      case 'launching':
      case 'running':
        return 'is-running';
      case 'confirming':
        return 'is-waiting';
      case 'success':
        return 'is-ok';
      case 'partial':
        return 'is-partial';
      case 'failed':
      case 'crashed':
        return 'is-failed';
      case 'refused':
      case 'cancelled':
        return 'is-rejected';
      case 'silent':
        return 'is-silent';
      default:
        return '';
    }
  }

  // A new document (or the calibration replay) starts with no trace of the previous strategy's replay.
  function resetReplayState() {
    const r = state.replay;
    r.state = '';
    r.viewState = '';
    r.message = '';
    r.failedIds = new Set();
    r.at = [];
    r.steps = new Map();
    r.actions = new Map();
    r.announced = new Map();
    r.skipped = [];
    r.omitted = [];
    renderReplaySkipped();
    syncReplayRows();
  }

  // What the last replay says about each line, for the rows of the step list. The list keeps the map by line number between
  // renders, so every place where the replay state or the line numbers change calls this (a map that is no longer true is
  // replaced by null, never left behind).
  let replayRowsShown = false;
  function replayEntries() {
    const doc = state.doc;
    if (!doc) return null;
    const entries = new Map();
    const live = Boolean(state.replay.state);
    const tones = { upgraded: 'ok', upgrading: 'warn', upgrade_failed: 'warn', failed: 'bad' };
    doc.placements.forEach((p, index) => {
      const status = replayStatus(p, index);
      if (!live && status === 'pending') return;
      const text = replayStatusLabel(p, index);
      entries.set(Number(p.lineNo), { text, tone: tones[status] || '', title: `${p.towerName || `Slot ${p.slot}`} • ${text}` });
    });
    for (const action of doc.spatialActions || []) {
      const replay = state.replay.actions.get(Number(action.lineNo));
      if (!replay && !live) continue;
      const status = replay?.status || 'pending';
      const text = ACTION_STATUS_TEXT[status] || status;
      const tone = { success: 'ok', failed: 'bad', running: 'warn' }[status] || '';
      const why = replay?.reason ? `${action.label} • ${status}: ${ReplayStatus.reasonText(replay.reason)}` : `${action.label} • ${status}`;
      entries.set(Number(action.lineNo), { text, tone, title: why });
    }
    // A line the host reports that is neither of the two (a wait, a key): its row carries the state like the others.
    state.replay.actions.forEach((replay, lineNo) => {
      if (entries.has(lineNo)) return;
      const text = ACTION_STATUS_TEXT[replay.status] || replay.status;
      const tone = { success: 'ok', failed: 'bad', running: 'warn' }[replay.status] || '';
      entries.set(lineNo, { text, tone, title: replay.reason ? `Line ${lineNo} • ${replay.status}: ${ReplayStatus.reasonText(replay.reason)}` : `Line ${lineNo} • ${replay.status}` });
    });
    return entries.size ? entries : null;
  }

  function syncReplayRows() {
    const entries = replayEntries();
    if (!entries && !replayRowsShown) return;
    replayRowsShown = Boolean(entries);
    stepList.setReplay(entries);
  }

  function refreshReplayViews() {
    (state.doc?.placements || []).forEach((p) => {
      p.replayFailed = false;
    });
    state.footprintEls.forEach((el) => el?.classList.remove('replay-failed'));
    syncReplayRows();
    updateReplaySummary();
    if (state.selectedIndex >= 0) renderSelectedMeta();
  }

  function updateReplaySummary() {
    if (!state.doc) return;
    const counts = { placed: 0, upgrading: 0, upgraded: 0, upgrade_failed: 0, failed: 0 };
    state.doc.placements.forEach((p, index) => {
      const status = replayStatus(p, index);
      if (Object.hasOwn(counts, status)) counts[status]++;
    });
    els.replayPlacedCount.textContent = String(
      counts.placed + counts.upgrading + counts.upgraded + counts.upgrade_failed,
    );
    els.replayUpgradingCount.textContent = String(counts.upgrading);
    els.replayUpgradedCount.textContent = String(counts.upgraded);
    els.replayFailedCount.textContent = String(counts.failed + counts.upgrade_failed);
    els.replayBar.hidden = !state.replay.state;
    const wanted = replayBarClass(state.replay.viewState || state.replay.state);
    for (const cls of REPLAY_BAR_CLASSES) els.replayBar.classList.toggle(cls, cls === wanted);
    els.replayMessage.textContent = state.replay.message || '';
  }

  function strategyReplayText() {
    if (!state.doc || !state.doc.placements.length) return { text: '', used: 0, skipped: 0, omitted: [] };
    const newline = state.doc.newline || '\r\n';
    const lines = renderText().replace(/\r/g, '').split('\n');
    let used = 0;
    let skipped = 0;
    const omitted = [];
    // The placements are the host's: it finds a SpawnTower the way the macro does ("SpawnTower (", "[Steps] SpawnTower(",
    // "SellTower(a) SpawnTower("), which a pattern anchored to the start of the line did not.
    for (const placement of state.doc.placements) {
      const index = Number(placement.lineNo) - 1;
      if (!Number.isInteger(index) || index < 0 || index >= lines.length) continue;
      const slot = Number(placement.slot) || 0;
      if (slot < 1 || slot > 5) {
        // The runner refuses a whole run over a slot outside 1-5, so the line is commented out here (same line number)
        // and remembered: a run that passes without it is shown as partial, never as a clean success.
        omitted.push({ lineNo: index + 1, text: lines[index], slot });
        lines[index] = `; [Strategy Lab replay skipped invalid slot ${slot}] ${lines[index]}`;
        skipped++;
      } else {
        used++;
      }
    }
    const text = lines.join(newline);
    return { text: used ? `${text}${text.endsWith(newline) ? '' : newline}` : '', used, skipped, omitted };
  }

  // A run that "succeeded" without the placements this editor held back is partial, and says which lines.
  function withLocalOmissions(view) {
    const omitted = state.replay.omitted || [];
    if (!view || view.state !== 'success' || !omitted.length) return view;
    const n = omitted.length;
    return {
      state: 'partial',
      terminal: true,
      severity: 'warn',
      message: `Sandbox replay PARTIAL (slot outside 1-5) • everything that was sent passed, but ${n} placement${n === 1 ? ' was' : 's were'} not sent because ${n === 1 ? 'its' : 'their'} slot is outside 1-5 (line${n === 1 ? '' : 's'} ${omitted.map((o) => o.lineNo).join(', ')}); see “Skipped in the last replay” in Steps.`,
    };
  }

  // The camera a capture is made with: the map and the walk the strategy has at that moment.
  function cameraSettings() {
    const d = state.doc;
    const duration = Number(d.moveDuration ?? 750);
    const geometryMap = documentMapName() || selectedMapName();
    // The key is decided for the map the capture is asked for: without a map in the strategy that is Sandbox, not the one picked.
    const keyMap = documentMapName() ? geometryMap : 'Sandbox';
    const moveKey = mapMoveKey(keyMap);
    return {
      mapName: d.mapName || 'Sandbox',
      geometryMap,
      keyMap,
      moveKey,
      moveEnabled: moveKey !== 'nomove' && /^(true|1)$/i.test(String(d.moveEnabled)),
      moveDirection: d.moveDirection || 'W',
      moveDuration: Number.isFinite(duration) ? duration : 750,
    };
  }

  // The replay repeats the camera of the capture the marks were made on, not the one the strategy has now.
  function replayHeaderLines(camera, width, height) {
    return [
      '[Settings]',
      `map=${camera.mapName}`,
      'difficulty=Sandbox',
      `requiredTowers=${(state.doc.requiredTowers || []).slice(0, 5).join(', ')}`,
      'strategyLabMode=sandbox-replay',
      'autoSkip=OFF',
      `moveEnabled=${camera.moveEnabled}`,
      `moveDirection=${camera.moveDirection}`,
      `moveDuration=${camera.moveDuration}`,
      '',
      '[DO NOT EDIT]',
      `width=${width}`,
      `height=${height}`,
      '',
      '[Steps]',
    ];
  }

  // The host answers { runId } or { ok: false, code, error }. An empty answer means it already said why by itself.
  function checkLaunched(launched) {
    if (!launched.runId && launched.code !== 'no_answer') throw new Error(hostErrorText(launched, 'the runner was not launched.'));
  }

  async function replayStrategyInSandbox() {
    closeMenus();
    endPick();
    const since = refusals;
    if (!state.doc || !(await confirmField()) || !(await settleEdits(since))) return;
    if (!(await applyCodeEdits())) return;
    const payload = strategyReplayText();
    if (!payload.text) {
      toast('This strategy has no placements in loadout slots 1-5 to replay.', 'warn', 3600);
      return;
    }
    const name = state.doc.name || 'the strategy';
    const at = state.doc.placements.map(placeOf);
    const epoch = state.replay.epoch;
    const done = busy(els.replayStrategyBtn, 'Launching…');
    try {
      ensureHost();
      const launched = parseHostJson(await ahk.ReplayStrategySandbox(payload.text));
      checkLaunched(launched);
      if (launched.runId) {
        // Only now: a launch that fails leaves what is known of the run before it.
        stopCalibrationPolling();
        if (epoch !== state.replay.epoch) {
          const note = `Sandbox replay launched for ${name} as it was when you pressed Replay. What is open changed since then, so its result is not shown here.`;
          setStatus(note);
          toast(note, 'warn', 6500);
          return;
        }
        resetReplayState();
        state.replay.at = at;
        state.replay.state = 'launching';
        state.replay.viewState = 'launching';
        state.replay.message = ReplayStatus.describe({ state: 'launching' }).message;
        state.replay.epoch++;
        state.replay.runId = String(launched.runId);
        state.replay.tracker = ReplayStatus.createTracker(state.replay.runId);
        state.replay.omitted = payload.omitted || [];
        renderReplaySkipped();
        refreshReplayViews();
        pollReplayStatus(state.replay.epoch);
        setStatus(`Sandbox replay runner launched for ${payload.used} placement${payload.used === 1 ? '' : 's'}.`);
        toast(
          payload.skipped
            ? `Replay launched • ${payload.skipped} placement${payload.skipped === 1 ? '' : 's'} outside slots 1-5 were skipped.`
            : 'Replay launched. Keep the Sandbox match open and clear existing towers first.',
          payload.skipped ? 'warn' : 'success',
          4800,
        );
      }
    } catch (err) {
      setStatus(`Sandbox replay failed to start: ${err.message || err}`);
      toast(`Sandbox replay failed: ${err.message || err}`, 'error');
    } finally {
      done();
    }
  }

  function replayIsLive() {
    return ['launching', 'confirming', 'running'].includes(state.replay.state);
  }

  function stopReplayPolling() {
    state.replay.epoch++;
    if (state.replay.pollTimer) window.clearTimeout(state.replay.pollTimer);
    state.replay.pollTimer = 0;
    state.replay.tracker = null;
  }

  function stopCalibrationPolling() {
    state.replay.calibrationToken++;
    if (state.replay.calibrationTimer) window.clearTimeout(state.replay.calibrationTimer);
    state.replay.calibrationTimer = 0;
  }

  // Counts for the final message (only the open strategy's placements and actions know them).
  function replayViewContext() {
    const placements = state.doc?.placements || [];
    return {
      upgraded: placements.filter((p, index) => replayStatus(p, index) === 'upgraded').length,
      failedPlacements: placements.filter((p, index) => state.replay.failedIds.has(replayId(p, index))).length,
      failedActions: [...state.replay.actions.values()].filter((action) => action.status === 'failed').length,
    };
  }

  // Polls until the run reaches a terminal state, the host stops answering for 20 s, or another run takes over.
  // Answers about a different runId are ignored by the tracker (they can never apply the previous run's result).
  async function pollReplayStatus(epoch) {
    const tracker = state.replay.tracker;
    if (!state.doc || !tracker || epoch !== state.replay.epoch || !window.ahk?.GetReplayStatus) return;
    let raw = '';
    try {
      raw = await ahk.GetReplayStatus();
    } catch {
      raw = '';
    }
    if (epoch !== state.replay.epoch) return;
    const step = tracker.observe(raw, Date.now());
    if (step.payload) applyReplayStatus(step.payload);
    if (step.action !== 'stop' && step.view) {
      state.replay.viewState = step.view.state;
      state.replay.message = step.view.message;
      updateReplaySummary();
    }
    if (step.action === 'stop') {
      state.replay.pollTimer = 0;
      const view = withLocalOmissions(step.payload ? ReplayStatus.describe(step.payload, replayViewContext()) : step.view);
      if (!step.payload) {
        state.replay.state = view.state;
        // The rows said Waiting for a run that is over.
        syncReplayRows();
      }
      state.replay.viewState = view.state;
      state.replay.message = view.message;
      updateReplaySummary();
      setStatus(view.message);
      if (view.state !== 'success') toast(view.message, view.severity === 'info' ? 'warn' : view.severity, 6500);
      return;
    }
    state.replay.pollTimer = window.setTimeout(() => pollReplayStatus(epoch), 700);
  }

  function applyReplayStatus(payload) {
    state.replay.state = String(payload.state || '');
    state.replay.failedIds = new Set(Array.isArray(payload.failed) ? payload.failed.map(String) : []);
    state.replay.steps = new Map(
      Array.isArray(payload.steps) ? payload.steps.map((s) => [String(s.id), String(s.status || 'pending')]) : [],
    );
    state.replay.actions = new Map(
      Array.isArray(payload.actions)
        ? payload.actions.map((action) => [Number(action.lineNo), {
            status: String(action.status || 'pending'),
            reason: String(action.reason || ''),
            command: String(action.command || ''),
          }])
        : [],
    );

    state.replay.skipped = Array.isArray(payload.skipped)
      ? payload.skipped.map((item) => ({
          lineNo: Number(item.lineNo) || 0,
          text: String(item.text || ''),
          class: String(item.class || ''),
          reason: String(item.reason || ''),
        }))
      : [];
    renderReplaySkipped();

    // A run that ended without finishing leaves rows in a transient state: show them as not confirmed.
    if (ReplayStatus.isTerminal(state.replay.state) && state.replay.state !== 'success') {
      state.replay.steps.forEach((status, id) => {
        if (status === 'upgrading') state.replay.steps.set(id, 'upgrade_failed');
      });
      state.replay.actions.forEach((action) => {
        if (action.status === 'running') {
          action.status = 'failed';
          action.reason = action.reason || 'interrupted';
        }
      });
    }

    let footprintsChanged = false;
    state.doc.placements.forEach((placement, index) => {
      const id = replayId(placement, index);
      const failed = failedHere(placement, index);
      if (placement.replayFailed !== failed) {
        placement.replayFailed = failed;
        state.footprintEls[index]?.classList.toggle('replay-failed', failed);
        footprintsChanged = true;
      }

      const status = state.replay.steps.get(id) || 'pending';
      if (status !== state.replay.announced.get(id)) {
        state.replay.announced.set(id, status);
        announceReplayStep(placement, index, status);
        if (index === state.selectedIndex) renderSelectedMeta();
      }
    });
    (state.doc.spatialActions || []).forEach((action, index) => {
      const replay = state.replay.actions.get(Number(action.lineNo));
      const key = `action:${action.lineNo}`;
      const status = replay?.status || 'pending';
      if (status === state.replay.announced.get(key)) return;
      state.replay.announced.set(key, status);
      // Like a tower: the detail of the selected action shows what the replay says now.
      if (index === state.selectedActionIndex) paintActionDetail(index);
    });

    if (footprintsChanged) recomputeCollisions();
    syncReplayRows();
    updateReplaySummary();

  }

  function announceReplayStep(placement, index, status) {
    const name = placement.towerName || `Tower ${index + 1}`;
    switch (status) {
      case 'placed':
        return toast(`${name} placed. Preparing upgrade…`, 'success');
      case 'upgrading':
        return toast(`${name} placed. Checking upgrade…`, 'success');
      case 'upgraded':
        return toast(`${name} placed and upgraded.`, 'success');
      case 'upgrade_failed':
        return toast(`${name} was placed, but the upgrade was not confirmed.`, 'warn');
      case 'failed':
        return toast(`${name} could not be placed.`, 'warn');
      default:
        return undefined;
    }
  }

  function openCalibration(options = {}) {
    endPick();
    confirmField();
    state.calibration.open = true;
    els.calibrationModal.hidden = false;
    els.calibrationCloseBtn.focus();
    syncBackdrop();
    resumeCalibrationWorld();
    populateCalibrationTowerOptions();
    renderCalibrationMarks();
    updateCalibrationControls();
    if (state.doc && !calibrationTowerCount()) {
      setStatus(
        'This strategy does not declare requiredTowers, so calibration has no tower ranges to measure against.',
      );
      toast('This strategy has no requiredTowers, so there is no published range to calibrate against.', 'warn', 5200);
    }
    if (options.autoPrepare === true) window.setTimeout(autoPrepareSandboxCalibration, 260);
  }

  function closeCalibration() {
    state.calibration.open = false;
    state.calibration.marking = false;
    const hadFocus = !els.calibrationModal.hidden && els.calibrationModal.contains(document.activeElement);
    els.calibrationModal.hidden = true;
    syncBackdrop();
    if (hadFocus) returnFocus(els.calibrationBtn);
    els.calibrationMarkHud.hidden = true;
    document.body.classList.remove('marking');
    endCalibrationWorld();
    restorePlacementSidebar();
    updateCalibrationControls();
  }

  // The map shows the captured client while calibrating. False when there is nothing captured to show.
  function applyCalibrationWorld() {
    const cal = state.calibration;
    if (!state.doc || !(cal.clientWidth > 0 && cal.clientHeight > 0)) return false;
    state.calibrationWorld = { width: cal.clientWidth, height: cal.clientHeight };
    els.world.style.width = `${cal.clientWidth}px`;
    els.world.style.height = `${cal.clientHeight}px`;
    els.resolutionInfo.textContent = `${cal.clientWidth} × ${cal.clientHeight} • captured`;
    return true;
  }

  // Closing the dialog leaves the view; opening it again with a capture in hand goes back to it, or the marks (pixels of
  // the capture) would be read as pixels of the strategy.
  function resumeCalibrationWorld() {
    if (state.calibrationWorld || !state.doc || !state.calibration.baseUrl) return;
    if (!applyCalibrationWorld()) return;
    refreshGeometryVisuals();
    state.doc.placements.forEach((p, index) => updateMarkerPosition(index, state.markerEls[index], p));
    refreshActionGeometry();
    requestAnimationFrame(() => fitWorld(true));
  }

  // Leaves the calibration view: the world, the markers and the rings go back to the document's own size.
  function endCalibrationWorld() {
    if (!state.calibrationWorld) return;
    state.calibrationWorld = null;
    if (!state.doc) return;
    const world = worldSize();
    els.world.style.width = `${world.width}px`;
    els.world.style.height = `${world.height}px`;
    els.resolutionInfo.textContent = `${state.doc.strategyWidth} × ${state.doc.strategyHeight}${state.doc.hasExplicitDimensions === false ? ' • macro default' : ''}`;
    refreshGeometryVisuals();
    state.doc.placements.forEach((p, index) => updateMarkerPosition(index, state.markerEls[index], p));
    refreshActionGeometry();
    requestAnimationFrame(() => fitWorld(true));
  }

  async function autoPrepareSandboxCalibration() {
    if (!state.doc || String(state.doc.strategyLabMode || '').toLowerCase() !== 'sandbox-calibration') return;
    const docId = openDocId();
    const docKey = String(state.doc.path || 'sandbox-calibration');
    if (state.calibration.autoPreparing || state.calibration.autoPreparedPath === docKey) return;

    state.calibration.autoPreparing = true;
    try {
      const ok = await captureCalibration('baseline', { auto: true, silentHost: true });
      if (docId !== openDocId()) return;
      if (ok) {
        state.calibration.autoPreparedPath = docKey;
        setStatus('Baseline ready. Go to Sandbox, place the five towers, then capture them.');
        toast('Baseline ready. Go to Sandbox and place the five towers.', 'success', 5200);
      } else {
        setStatus('Sandbox calibration is ready. Enter Sandbox, then click Re-align + baseline.');
        toast('Open Sandbox first, then use Re-align + baseline.', 'warn', 5000);
      }
    } finally {
      if (docId === openDocId()) state.calibration.autoPreparing = false;
      updateCalibrationControls();
    }
  }

  function populateCalibrationTowerOptions() {
    const towers = state.doc?.requiredTowers || [];
    const previous = Number(els.calibrationTowerSelect.value || state.calibration.activeSlot || 1);
    const options = towers.slice(0, 5).map((name, idx) => {
      const opt = document.createElement('option');
      opt.value = String(idx + 1);
      opt.textContent = `Slot ${idx + 1} — ${name || 'Unknown'}`;
      return opt;
    });
    if (!options.length) {
      const opt = document.createElement('option');
      opt.value = '1';
      opt.textContent = 'Open a calibration .strat first';
      options.push(opt);
    }
    els.calibrationTowerSelect.replaceChildren(...options);
    els.calibrationTowerSelect.value = String(clamp(previous, 1, options.length));
    state.calibration.activeSlot = Number(els.calibrationTowerSelect.value) || 1;
  }

  function calibrationTowerCount() {
    return Math.min(5, state.doc?.requiredTowers?.length || 0);
  }

  function updateCalibrationControls() {
    const cal = state.calibration;
    const hasDoc = Boolean(state.doc);
    const markCount = cal.marks.length;
    const expected = calibrationTowerCount();
    const complete = expected > 0 && markCount >= expected;

    els.calibrationBaselineBtn.disabled = !hasDoc;
    els.calibrationBaselineBtn.title = hasDoc
      ? 'Re-apply the verified Ultimate Macro camera pose and save a new clean baseline.'
      : 'Open a strategy first.';

    els.calibrationManualBtn.disabled = !hasDoc || !cal.baselinePath;
    els.calibrationManualBtn.title = cal.baselinePath
      ? 'Re-align the camera, capture your placed towers, then start guided marking.'
      : 'Capture the clean baseline first.';

    els.calibrationGoSandboxBtn.disabled = false;
    els.calibrationGoSandboxBtn.title =
      'Focus the Roblox window so you can enter Sandbox and place the calibration towers.';

    els.calibrationMarkBtn.disabled = !hasDoc || !cal.manualPath;
    els.calibrationMarkBtn.textContent = cal.marking
      ? 'Pause marking'
      : markCount > 0 && markCount < expected
        ? `Continue marking (${markCount}/${expected})`
        : complete
          ? 'Review marks'
          : 'Start guided marking';

    els.calibrationExportBtn.disabled = !complete;
    els.calibrationExportBtn.title = complete
      ? 'Export the complete calibration replay .strat.'
      : `Mark all ${expected || 5} tower centers first.`;
    els.calibrationReplayBtn.disabled = !complete;
    els.calibrationReplayBtn.title = complete
      ? 'Replay every calibrated placement in the open Sandbox match.'
      : `Mark all ${expected || 5} tower centers first.`;

    els.calibrationMarkCount.textContent = expected ? `${markCount}/${expected}` : String(markCount);
    const fit = cal.fit;
    els.calibrationScaleInfo.textContent = fit && fit.ok ? `${fit.cameraHeight.toFixed(2)} studs` : 'Not solved';
    els.calibrationScaleInfo.title = 'Camera height that makes the drawn range rings match the rings measured in the game.';
    els.calibrationFitInfo.textContent = fit
      ? fit.ok
        ? `median error ${fit.medianResidual.toFixed(2)} px • ${fit.rings.length} ring${fit.rings.length === 1 ? '' : 's'} • ${fit.count} points`
        : String(fit.reason || 'The fit was rejected')
      : markCount
        ? 'No range ring measured yet'
        : '—';
    els.calibrationSaveBtn.disabled = !(fit && fit.ok);
    els.calibrationSaveBtn.title = fit && fit.ok ? 'Save this camera height for the map and its camera.' : 'Only an accepted fit can be saved.';
    els.calibrationSessionInfo.textContent = cal.sessionPath ? pathTail(cal.sessionPath) : 'Not started';
    els.calibrationSessionInfo.title = cal.sessionPath;
    els.calibrationBaselineInfo.textContent = cal.baselinePath ? pathTail(cal.baselinePath) : '—';
    els.calibrationBaselineInfo.title = cal.baselinePath;
    els.calibrationManualInfo.textContent = cal.manualPath ? pathTail(cal.manualPath) : '—';
    els.calibrationManualInfo.title = cal.manualPath;
    els.calibrationMacroInfo.textContent = cal.macroVersion
      ? `${cal.macroVersion} • ${cal.cameraContract || 'verified'}`
      : 'Not verified';
    syncControls();
  }

  async function captureCalibration(stage, options = {}) {
    const cal = state.calibration;
    const button = stage === 'baseline' ? els.calibrationBaselineBtn : els.calibrationManualBtn;
    if (stage === 'manual' && !cal.baselinePath) {
      toast('Capture the clean baseline first; it is the camera reference for this session.', 'warn', 4600);
      return false;
    }

    const docId = openDocId();
    const camera = cameraSettings();
    const current = () => docId === openDocId() && camera.moveKey === mapMoveKey(camera.keyMap) && cal.open && (stage === 'baseline' || Boolean(cal.baselinePath));
    const done = busy(button, stage === 'baseline' ? 'Aligning…' : 'Capturing…');
    try {
      ensureHost();
      setViewportLoading(
        true,
        stage === 'baseline' ? 'Aligning the Roblox camera…' : 'Capturing the manual tower sample…',
      );
      setStatus(
        stage === 'baseline'
          ? 'Calibration: aligning the camera and capturing a clean baseline…'
          : 'Calibration: re-aligning the same camera and capturing your manual placements…',
      );

      const text = String(state.doc?.text || '');
      const call = (o = {}) =>
        ahk.CalibrationCapture(stage, camera.mapName, options.silentHost === true, text, o.fresh === true, o.reuse === true);
      const result = await handleCameraResult(await call(), call, 'Calibration capture', current);
      // Without an image the reason is already in the status bar.
      if (!result?.image) return false;
      if (!current()) {
        setStatus('The calibration capture was not used: its dialog was closed, the map image changed, or another strategy or movement is open now.');
        return false;
      }

      const payload = result.image;
      cal.capture = { ...camera, mapName: String(payload.mapName || camera.mapName) };
      if (payload.sessionPath) cal.sessionPath = payload.sessionPath;
      cal.clientWidth = Number(payload.clientWidth) || state.doc?.strategyWidth || 1920;
      cal.clientHeight = Number(payload.clientHeight) || state.doc?.strategyHeight || 1009;
      cal.macroVersion = String(payload.macroVersion || '');
      cal.cameraContract = String(payload.cameraContract || '');

      if (stage === 'baseline') {
        cal.baselinePath = payload.path || '';
        cal.baseUrl = String(payload.dataUrl || '');
        cal.manualUrl = '';
        cal.manualPath = '';
        cal.marks = [];
        // A fit belongs to the captures it was measured on.
        cal.fit = null;
        cal.solved = null;
        // The captured client is only a view of the map while calibrating. The document keeps its own size and
        // numbers: nothing of this is written into it, and endCalibrationWorld() puts the view back.
        applyCalibrationWorld();
        renderCalibrationMarks();
        requestAnimationFrame(() => fitWorld(true));
      } else {
        cal.manualPath = payload.path || '';
        cal.manualUrl = String(payload.dataUrl || '');
      }

      setMapPayload(payload);
      updateCalibrationControls();
      toast(
        stage === 'baseline'
          ? 'Baseline captured. Place your towers manually in Sandbox next.'
          : 'Manual tower sample captured after automatic camera re-alignment.',
        'success',
        3800,
      );

      if (stage === 'manual') window.setTimeout(() => current() && beginGuidedMarking({ restart: true }), 180);
      return true;
    } catch (err) {
      setStatus(`Calibration capture failed: ${err.message || err}`);
      if (!options.auto) toast(`Calibration capture failed: ${err.message || err}`, 'error');
      return false;
    } finally {
      if (docId === openDocId()) setViewportLoading(false);
      done();
    }
  }

  function firstUnmarkedCalibrationSlot(preferred = 1) {
    const total = calibrationTowerCount();
    if (!total) return 1;
    const marked = new Set(state.calibration.marks.map((m) => Number(m.slot)));
    const start = clamp(Number(preferred) || 1, 1, total);
    if (!marked.has(start)) return start;
    for (let slot = 1; slot <= total; slot++) {
      if (!marked.has(slot)) return slot;
    }
    return start;
  }

  function beginGuidedMarking(options = {}) {
    if (!state.doc) {
      toast('Open a calibration .strat first.', 'warn');
      return;
    }
    if (!state.calibration.manualPath) {
      toast('Capture the placed towers first so marking can use that exact screenshot.', 'warn', 4300);
      return;
    }
    const total = calibrationTowerCount();
    if (!total) {
      toast('This calibration strategy does not declare any loadout towers.', 'warn');
      return;
    }

    state.calibration.activeSlot =
      options.restart === true && !state.calibration.marks.length
        ? 1
        : firstUnmarkedCalibrationSlot(Number(els.calibrationTowerSelect.value || state.calibration.activeSlot || 1));
    els.calibrationTowerSelect.value = String(state.calibration.activeSlot);

    closeMenus();
    state.calibration.marking = true;
    state.calibration.open = false;
    els.calibrationModal.hidden = true;
    syncBackdrop();
    resumeCalibrationWorld();
    document.body.classList.add('marking');
    renderCalibrationMarkHud();
    renderCalibrationSidebar();
    updateCalibrationControls();
    requestAnimationFrame(() => fitWorld(true));
    setStatus(`Guided calibration: mark Slot ${state.calibration.activeSlot} on the captured image.`);
    toast('Click the CENTER of each tower. A visible range ring is measured to fit the camera height.', 'info', 4600);
  }

  function pauseGuidedMarkingAndReturn() {
    state.calibration.marking = false;
    document.body.classList.remove('marking');
    els.calibrationMarkHud.hidden = true;
    openCalibration();
    renderCalibrationMarks();
  }

  function toggleCalibrationMarking() {
    if (state.calibration.marking) pauseGuidedMarkingAndReturn();
    else beginGuidedMarking();
  }

  function renderCalibrationMarkHud() {
    if (!state.calibration.marking) {
      els.calibrationMarkHud.hidden = true;
      return;
    }
    const total = calibrationTowerCount();
    const slot = clamp(Number(state.calibration.activeSlot) || 1, 1, Math.max(1, total));
    const tower = state.doc?.requiredTowers?.[slot - 1] || `Slot ${slot}`;
    els.calibrationMarkHud.hidden = false;
    els.calibrationMarkProgress.textContent = `MARK ${Math.min(state.calibration.marks.length + 1, total)}/${total}`;
    els.calibrationMarkTower.textContent = `Slot ${slot} — ${tower}`;
    els.calibrationMarkInstruction.textContent =
      'Click the center of the tower. If its range ring is visible it is measured against the clean frame.';
  }

  function renderCalibrationSidebar() {
    if (!state.doc) return;
    const total = calibrationTowerCount();
    els.placementHeading.textContent = 'Marks';
    if (els.tabPlacements.hidden) state.marksReturnPanel = RAIL_PANELS.find(([, tab]) => tab.classList.contains('is-active'))?.[0] || 'steps';
    els.tabPlacements.hidden = false;
    els.placementCount.textContent = `${state.calibration.marks.length}/${total}`;
    showRailPanel('placements');
    els.placementRows.replaceChildren();

    for (let slot = 1; slot <= total; slot++) {
      const tower = state.doc.requiredTowers[slot - 1] || `Slot ${slot}`;
      const mark = state.calibration.marks.find((m) => Number(m.slot) === slot);
      const tr = document.createElement('tr');
      if (!mark) tr.className = 'mark-pending';
      setRowOwner(tr, slot);
      tr.appendChild(cell(String(slot), 'c-idx'));
      tr.appendChild(cell(tower, 'c-unit'));
      tr.appendChild(cell(mark ? String(mark.x) : '—', 'c-num'));
      tr.appendChild(cell(mark ? String(mark.y) : '—', 'c-num'));
      els.placementRows.appendChild(tr);
    }

    const slot = clamp(Number(state.calibration.activeSlot) || 1, 1, Math.max(1, total));
    els.selectedName.textContent = state.calibration.marking
      ? `Mark ${state.doc.requiredTowers[slot - 1] || `Slot ${slot}`}`
      : 'Calibration marks';
    els.metaSlot.textContent = String(slot);
    els.metaId.textContent = 'calibration';
    els.metaPlane.textContent = 'CLIENT';
    els.metaRing.textContent = 'catalog';
    els.metaRange.textContent = state.calibration.solved
      ? `${state.calibration.solved.cameraHeight.toFixed(2)} studs high`
      : 'measured on click';
    els.metaStatus.textContent = state.calibration.marking ? 'Marking' : 'Paused';
    // The card of the calibration is Details, open while the marks are made, with or without a selection.
    if (!state.calibrationDetails) {
      state.calibrationDetails = true;
      state.detailsWasOpen = els.railUnit.open;
    }
    els.railUnit.open = true;
    setDetailsLine(
      [
        'Calibration',
        state.calibration.marking ? `mark ${state.doc.requiredTowers[slot - 1] || `Slot ${slot}`}` : '',
        `slot ${slot}`,
        `${state.calibration.marks.length}/${total} recorded`,
        'CLIENT',
      ],
      els.metaStatus.textContent,
    );
  }

  // The panel the marks took over goes back to what it was: no Marks tab, Details as it was, the tab the user came from.
  function leaveMarksPanel() {
    endCalibrationDetails();
    const wasMarks = !els.tabPlacements.hidden;
    els.tabPlacements.hidden = true;
    els.placementRows.replaceChildren();
    // Only the end of the marking brings the user back; a map change while another tab is open leaves it as it is.
    if (wasMarks) {
      const back = state.marksReturnPanel;
      showRailPanel(back && back !== 'placements' ? back : 'steps');
    }
    state.marksReturnPanel = '';
  }

  function restorePlacementSidebar() {
    leaveMarksPanel();
    if (!state.doc) return;
    if (state.selectedIndex >= 0) selectPlacement(state.selectedIndex, false);
    else clearSelection();
  }

  function calibrationTowerCatalogEntry(slot) {
    if (!state.doc) return null;
    const bySlot = state.doc.placements.find((p) => Number(p.slot) === Number(slot));
    if (bySlot) return bySlot;
    const name = state.doc.requiredTowers?.[Number(slot) - 1];
    if (!name) return null;
    return state.doc.placements.find((p) => String(p.towerName || '') === String(name)) || null;
  }

  // The range the game panel shows for a slot's tower: the base range with the bonus of the Range bonus field.
  function calibrationDefaultRange(slot) {
    const sample = calibrationTowerCatalogEntry(slot);
    const base = sample ? rangeLevels(sample)[0] || Number(sample.rangeStuds) || 0 : 0;
    return base > 0 ? GroundGeometry.effectiveRange(base, state.rangeBonus) || 0 : 0;
  }

  async function calibrationPixels(which) {
    const cal = state.calibration;
    const key = which === 'base' ? 'basePixels' : 'manualPixels';
    const url = which === 'base' ? cal.baseUrl : cal.manualUrl;
    if (!url) return null;
    if (!cal[key] || cal[key].url !== url) cal[key] = { url, pixels: await pixelsOf(url) };
    return cal[key].pixels;
  }

  // The marks are in pixels of the captured client, whatever the document's own size is.
  function calibrationWorldSize() {
    const cal = state.calibration;
    return state.calibrationWorld || (cal.clientWidth > 0 && cal.clientHeight > 0 ? { width: cal.clientWidth, height: cal.clientHeight } : worldSize());
  }

  // The scale between the marks (world pixels) and the pixels of the captures.
  function calibrationImageScale(image) {
    const world = calibrationWorldSize();
    return { x: image.width / Math.max(1, world.width), y: image.height / Math.max(1, world.height) };
  }

  // Measures the outer edge of the range ring around a mark: the capture with the tower selected against the clean one.
  async function measureMarkRing(mark) {
    mark.edge = [];
    try {
      const [base, withRing] = await Promise.all([calibrationPixels('base'), calibrationPixels('manual')]);
      if (base && withRing && base.width === withRing.width && base.height === withRing.height && mark.rangeStuds > 0) {
        const k = calibrationImageScale(base);
        const cam = GroundGeometry.cameraFor({ width: base.width, height: base.height, cameraHeight: state.heightInfo?.value || GroundGeometry.DEFAULTS.cameraHeights.normal.value });
        mark.edge = GroundGeometry.ringEdge(base.data, withRing.data, base.width, base.height, [mark.x * k.x, mark.y * k.y], mark.rangeStuds, cam);
      }
    } catch {
      mark.edge = [];
    }
    if (!state.calibration.marks.includes(mark)) return;
    refitCalibration();
    renderCalibrationMarks();
  }

  // One camera height from every measured ring. Only an accepted fit can be saved.
  function refitCalibration() {
    const cal = state.calibration;
    const rings = cal.marks.filter((m) => Array.isArray(m.edge) && m.edge.length >= 6 && m.rangeStuds > 0);
    cal.marks.forEach((m) => {
      m.residual = null;
    });
    if (!rings.length) {
      cal.fit = null;
      cal.solved = null;
      return null;
    }
    // The rings were measured on the pixels of the base image, so the centres and the camera are in those units too.
    const img = cal.basePixels && cal.basePixels.pixels;
    const width = Number(img ? img.width : cal.clientWidth || state.doc?.strategyWidth || 1920);
    const height = Number(img ? img.height : cal.clientHeight || state.doc?.strategyHeight || 1009);
    const k = { x: width / Math.max(1, calibrationWorldSize().width), y: height / Math.max(1, calibrationWorldSize().height) };
    const cam0 = GroundGeometry.cameraFor({ width, height, cameraHeight: state.heightInfo?.value || GroundGeometry.DEFAULTS.cameraHeights.normal.value });
    const fit = GroundGeometry.fitHeight(
      cam0,
      rings.map((m) => ({ rangeStuds: m.rangeStuds, center: [m.x * k.x, m.y * k.y], edge: m.edge })),
    );
    cal.fit = fit;
    if (fit.ok && Array.isArray(fit.rings)) rings.forEach((m, i) => {
      m.residual = fit.rings[i] ? fit.rings[i].medianResidual : null;
    });
    cal.solved = fit.ok ? fit : null;
    return fit;
  }

  async function saveCalibration() {
    const cal = state.calibration;
    const fit = cal.fit;
    if (!fit || !fit.ok || !window.ahk?.SaveGeometry) {
      toast(fit && fit.reason ? `Not saved: ${fit.reason}.` : 'Measure at least one range ring first.', 'warn', 5200);
      return false;
    }
    const used = cal.marks.filter((m) => Array.isArray(m.edge) && m.edge.length >= 6).length;
    // The height belongs to the map and the movement of the capture it was measured on.
    const camera = cal.capture || cameraSettings();
    const ticket = { docId: openDocId(), mapName: camera.geometryMap, moveKey: camera.moveKey };
    const fields = {
      mapName: camera.geometryMap,
      moveKey: camera.moveKey,
      clientWidth: Number(cal.clientWidth) || 0,
      clientHeight: Number(cal.clientHeight) || 0,
      cameraHeight: Number(fit.cameraHeight.toFixed(3)),
      medianResidual: Number(fit.medianResidual.toFixed(3)),
      rings: used,
      points: fit.count,
      source: 'sandbox-calibration',
    };
    const payload = Object.entries(fields)
      .map(([key, value]) => `${key}=${value}`)
      .join('\n');
    const done = busy(els.calibrationSaveBtn, 'Saving…');
    try {
      const result = parseHostJson(await ahk.SaveGeometry(payload));
      if (!result.ok) throw new Error(hostErrorText(result, 'the host did not save it.'));
      if (ticketIsCurrent(ticket)) applyGeometryPayload(result.geometry);
      setStatus(`Camera height saved: ${fit.cameraHeight.toFixed(2)} studs (median error ${fit.medianResidual.toFixed(2)} px, ${used} ring${used === 1 ? '' : 's'}).`);
      toast('Calibration saved.', 'success', 2600);
      return true;
    } catch (err) {
      setStatus(`Calibration not saved: ${err.message || err}`);
      toast(`Calibration not saved: ${err.message || err}`, 'error', 6000);
      return false;
    } finally {
      done();
      updateCalibrationControls();
    }
  }

  function addCalibrationMark(clientX, clientY) {
    if (!state.doc || !state.calibration.marking) return;

    const pt = screenToWorld(clientX, clientY);
    const slot = Number(state.calibration.activeSlot || els.calibrationTowerSelect.value || 1);
    const tower = state.doc.requiredTowers[slot - 1] || `Slot ${slot}`;
    const x = Math.round(clamp(pt.x, 0, worldSize().width));
    const y = Math.round(clamp(pt.y, 0, worldSize().height));
    const typed = Number(els.calibrationRangeInput.value);
    const rangeStuds = Number.isFinite(typed) && typed > 0 ? typed : calibrationDefaultRange(slot);

    const mark = { slot, tower, x, y, rangeStuds, edge: [], residual: null };
    const existing = state.calibration.marks.findIndex((m) => Number(m.slot) === slot);
    if (existing >= 0) state.calibration.marks[existing] = mark;
    else state.calibration.marks.push(mark);
    state.calibration.marks.sort((a, b) => Number(a.slot) - Number(b.slot));
    els.calibrationRangeInput.value = '';
    refitCalibration();
    renderCalibrationMarks();
    measureMarkRing(mark);

    const total = calibrationTowerCount();
    if (state.calibration.marks.length >= total) {
      state.calibration.marking = false;
      document.body.classList.remove('marking');
      els.calibrationMarkHud.hidden = true;
      renderCalibrationSidebar();
      setStatus(`Calibration centers complete: ${total}/${total}. Review the fit in the dialog and press Save calibration.`);
      const docId = openDocId();
      window.setTimeout(() => docId === openDocId() && openCalibration(), 300);
      return;
    }

    const nextSlot = firstUnmarkedCalibrationSlot(slot + 1 <= total ? slot + 1 : 1);
    state.calibration.activeSlot = nextSlot;
    els.calibrationTowerSelect.value = String(nextSlot);
    renderCalibrationMarkHud();
    renderCalibrationSidebar();
    const nextTower = state.doc.requiredTowers[nextSlot - 1] || `Slot ${nextSlot}`;
    setStatus(`Recorded ${tower} at client-local (${x}, ${y}) • range ${rangeStuds ? fmt2(rangeStuds) : '?'} studs. Next: ${nextTower}.`);
  }

  function renderCalibrationMarks() {
    els.calibrationLayer.replaceChildren();
    els.calibrationRows.replaceChildren();

    state.calibration.marks.forEach((mark, index) => {
      const marker = document.createElement('div');
      marker.className = 'calibration-mark';
      marker.style.left = `${mark.x}px`;
      marker.style.top = `${mark.y}px`;
      marker.textContent = String(index + 1);
      marker.title = `${mark.tower} • Slot ${mark.slot} • ${mark.x}, ${mark.y}`;
      els.calibrationLayer.appendChild(marker);

      const tr = document.createElement('tr');
      tr.appendChild(cell(String(index + 1), 'c-idx'));
      tr.appendChild(cell(mark.tower));
      tr.appendChild(cell(String(mark.slot), 'c-slot'));
      tr.appendChild(cell(String(mark.x), 'c-num'));
      tr.appendChild(cell(String(mark.y), 'c-num'));
      tr.appendChild(cell(Number.isFinite(mark.residual) ? mark.residual.toFixed(2) : '—', 'c-num'));

      const action = document.createElement('td');
      action.className = 'c-act';
      const remove = document.createElement('button');
      remove.className = 'cal-remove';
      remove.type = 'button';
      remove.textContent = '×';
      remove.title = `Remove the ${mark.tower} mark`;
      remove.addEventListener('click', () => {
        state.calibration.marks = state.calibration.marks.filter((m) => m !== mark);
        state.calibration.activeSlot = Number(mark.slot) || 1;
        refitCalibration();
        renderCalibrationMarks();
      });
      action.appendChild(remove);
      tr.appendChild(action);
      els.calibrationRows.appendChild(tr);
    });

    if (!state.calibration.marks.length) emptyRow(els.calibrationRows, 7, 'No tower centers marked yet.');
    updateCalibrationControls();
    if (state.calibration.marking) {
      renderCalibrationMarkHud();
      renderCalibrationSidebar();
    }
  }

  function undoLastCalibrationMark() {
    if (!state.calibration.marks.length) {
      toast('There are no calibration marks to undo.', 'info');
      return;
    }
    const removed = state.calibration.marks.pop();
    state.calibration.activeSlot = Number(removed.slot) || 1;
    els.calibrationTowerSelect.value = String(state.calibration.activeSlot);
    refitCalibration();
    renderCalibrationMarks();
    setStatus(`Removed the ${removed.tower} mark. Mark Slot ${state.calibration.activeSlot} again.`);
  }

  function calibrationReplayText() {
    if (!state.doc) return '';
    const lines = replayHeaderLines(
      state.calibration.capture || cameraSettings(),
      state.calibration.clientWidth || state.doc.strategyWidth || 1920,
      state.calibration.clientHeight || state.doc.strategyHeight || 1009,
    );
    const perTower = new Map();
    state.calibration.marks.forEach((mark) => {
      const key =
        String(mark.tower || `slot${mark.slot}`)
          .replace(/[^A-Za-z0-9]+/g, '')
          .toLowerCase() || `slot${mark.slot}`;
      const n = (perTower.get(key) || 0) + 1;
      perTower.set(key, n);
      lines.push(`SpawnTower(${mark.x}, ${mark.y}, ${mark.slot}, cal_${key}_${n})`);
    });
    return `${lines.join('\r\n')}\r\n`;
  }

  async function exportCalibrationStrat() {
    const done = busy(els.calibrationExportBtn, 'Exporting…');
    try {
      ensureHost();
      const result = parseHostJson(await ahk.SaveCalibrationStrat(calibrationReplayText()));
      if (result.ok) {
        setStatus(`Calibration replay strategy exported: ${result.path}.${backupNote(result)}`);
        toast('Calibration replay .strat exported.', 'success');
      } else if (result.cancelled) {
        setStatus('Calibration replay export canceled.');
      } else {
        throw new Error(result.error || 'The calibration strategy could not be written.');
      }
    } catch (err) {
      setStatus(`Calibration export failed: ${err.message || err}`);
      toast(`Calibration export failed: ${err.message || err}`, 'error');
    } finally {
      done();
    }
  }

  async function replayCalibration() {
    const done = busy(els.calibrationReplayBtn, 'Launching…');
    const docId = openDocId();
    const epoch = state.replay.epoch;
    try {
      ensureHost();
      const launched = parseHostJson(await ahk.ReplayCalibrationStrat(calibrationReplayText()));
      checkLaunched(launched);
      if (launched.runId && (docId !== openDocId() || epoch !== state.replay.epoch)) {
        // Another strategy (or its own replay) is open now: the run is alive in the host, but it is not this one's to stop or show.
        const note = 'The calibration replay was launched, but another strategy is open now, so its result is not shown here.';
        setStatus(note);
        toast(note, 'warn', 6500);
        return;
      }
      if (launched.runId) {
        // The calibration run took the place of the other one and has its own result; the strategy's replay must not stay
        // "running" behind it. A launch that fails changes nothing.
        stopReplayPolling();
        stopCalibrationPolling();
        resetReplayState();
        refreshReplayViews();
        setStatus(
          'Calibration replay runner launched. It verifies the installed macro contract before placing anything.',
        );
        toast('Replay runner launched with the marked SpawnTower coordinates.', 'success', 4200);
        pollCalibrationReplay(String(launched.runId));
      }
    } catch (err) {
      setStatus(`Calibration replay failed to start: ${err.message || err}`);
      toast(`Replay failed to start: ${err.message || err}`, 'error');
    } finally {
      done();
    }
  }

  // The calibration replay has no strategy rows to update: it only reports how the run ended.
  function pollCalibrationReplay(runId) {
    if (!window.ahk?.GetReplayStatus) return;
    const tracker = ReplayStatus.createTracker(runId);
    const token = ++state.replay.calibrationToken;
    const tick = async () => {
      if (token !== state.replay.calibrationToken) return;
      let raw = '';
      try {
        raw = await ahk.GetReplayStatus();
      } catch {
        raw = '';
      }
      if (token !== state.replay.calibrationToken) return;
      const step = tracker.observe(raw, Date.now());
      if (step.action === 'stop') {
        state.replay.calibrationTimer = 0;
        const view = step.view;
        const message =
          view.state === 'success'
            ? 'Calibration replay SUCCESS • every supported command completed.'
            : view.message.replace(/^Sandbox replay/, 'Calibration replay');
        setStatus(message);
        if (view.state !== 'success') toast(message, view.severity === 'info' ? 'warn' : view.severity, 6500);
        return;
      }
      state.replay.calibrationTimer = window.setTimeout(tick, 700);
    };
    state.replay.calibrationTimer = window.setTimeout(tick, 700);
  }

  async function openCalibrationFolder() {
    try {
      ensureHost();
      const path = await ahk.OpenCalibrationFolder();
      if (path) {
        state.calibration.sessionPath = String(path);
        updateCalibrationControls();
      }
    } catch (err) {
      toast(`Could not open the calibration folder: ${err.message || err}`, 'error');
    }
  }

  async function focusSandbox() {
    try {
      ensureHost();
      const ok = await ahk.FocusRoblox();
      if (!ok) {
        toast('Roblox was not found. Open Sandbox first.', 'warn', 4000);
        return;
      }
      setStatus('Sandbox focused. Place the five test towers, then return to Strategy Lab.');
    } catch (err) {
      toast(`Could not focus Roblox: ${err.message || err}`, 'error');
    }
  }

  function renderCommandReference(query = '') {
    const q = String(query || '')
      .trim()
      .toLowerCase();
    const matches = COMMAND_REFERENCE.filter((cmd) => {
      if (!q) return true;
      const haystack = [cmd.name, cmd.signature, cmd.summary, cmd.note || '']
        .concat((cmd.params || []).map((pair) => `${pair[0]} ${pair[1]}`))
        .join(' ')
        .toLowerCase();
      return haystack.includes(q);
    });

    if (!matches.length) {
      const empty = document.createElement('div');
      empty.className = 'cmd-empty';
      empty.textContent = 'No command matches that filter.';
      els.codeRefList.replaceChildren(empty);
      return;
    }

    els.codeRefList.replaceChildren(
      ...matches.map((cmd) => {
        const box = document.createElement('details');
        box.className = 'cmd';
        if (q) box.open = true;

        const head = document.createElement('summary');
        head.textContent = cmd.signature;
        box.append(head);

        const body = document.createElement('div');
        body.className = 'cmd-body';

        const summary = document.createElement('p');
        summary.textContent = cmd.summary;
        body.append(summary);

        if (cmd.params && cmd.params.length) {
          const list = document.createElement('dl');
          list.className = 'cmd-params';
          for (const [name, description] of cmd.params) {
            const term = document.createElement('dt');
            term.textContent = name;
            const detail = document.createElement('dd');
            detail.textContent = description;
            list.append(term, detail);
          }
          body.append(list);
        }

        if (cmd.note) {
          const note = document.createElement('p');
          note.className = 'cmd-note';
          note.textContent = cmd.note;
          body.append(note);
        }

        if (cmd.example) {
          const example = document.createElement('pre');
          example.className = 'cmd-eg';
          example.textContent = cmd.example;
          body.append(example);
        }

        box.append(body);
        return box;
      }),
    );
  }

  // ---- steps, settings and ability keys: the strategy without its syntax (step-list.js, ability-keys.js) ----
  // What the list and the settings form are showing, and the text it was read from.
  const steps = { text: '', model: null };

  const listOf = (value) => (Array.isArray(value) ? value : []);
  const abilities = () => listOf(state.strategyMetadata?.abilities);
  const knownTowers = () => listOf(state.strategyMetadata?.towers).map(String);
  const formOf = (command) => StepModel.FORMS.find((f) => f.command === command) || null;
  const towerFields = (form) => (form?.fields || []).filter((f) => f.type === 'tower' && !f.optional);
  const stepAt = (line) => steps.model?.steps.find((s) => s.lines.includes(line)) || null;
  // "G Minigunner" is the golden version of the same tower; case and extra spaces do not matter ("DJ  Booth" is "DJ Booth").
  const plainName = (name) => String(name || '').trim().replace(/\s+/g, ' ').replace(/^G\s+(?=\S)/i, '').toLowerCase();

  // The tower a name stands for, by the catalog the host sent: its path towers (canonical, display, aliases) and the abilities (tower,
  // towerAliases: "DJ" is "DJ Booth"). The first name of a group is the one shown. A name the catalog does not know stands for itself,
  // without the golden mark (plainName). The host does not send the display name of every tower, so this is as far as the Lab can see.
  function towerIdentity(name) {
    const key = plainName(name);
    if (!key) return { key: '', label: '' };
    const groups = listOf(state.strategyMetadata?.pathTowers)
      .map((t) => [t.display || t.canonical, t.canonical, ...listOf(t.aliases)])
      .concat(abilities().map((a) => [a.tower, ...listOf(a.towerAliases)]));
    const group = groups.find((names) => names.some((n) => plainName(n) === key));
    if (!group || !plainName(group[0])) return { key, label: String(name).trim().replace(/^G\s+(?=\S)/i, '') };
    return { key: plainName(group[0]), label: String(group[0]).trim() };
  }

  const sameTower = (a, b) => {
    const x = towerIdentity(a).key;
    return Boolean(x) && x === towerIdentity(b).key;
  };

  function placementLimitOf(name) {
    const known = listOf(state.doc?.loadout).concat(listOf(state.doc?.placements)).find((t) => plainName(t.towerName) === plainName(name) && Number(t.placementLimit) > 0);
    return known ? Number(known.placementLimit) : null;
  }

  // The lines of the towers whose centre is in a no-build zone, as the map has them now.
  function zoneLines() {
    const lines = new Set();
    for (const i of state.zoneSet) {
      const line = Number(state.doc?.placements[i]?.lineNo);
      if (line) lines.add(line);
    }
    return lines;
  }

  const zoneKey = (lines) => [...lines].sort((a, b) => a - b).join(',');

  function stepContext(inZone = zoneLines()) {
    return {
      // A tower in a no-build zone is a warning in Issues: a captured zone can be cut off.
      inNoBuildZone: (line) => inZone.has(Number(line)),
      // Without the table of the host every line would look unknown.
      classify: window.CommandCompat?.isConfigured() ? window.CommandCompat.classifyText : undefined,
      towerNameOf: (id) => placementByTowerId(id)?.towerName || '',
      maxLevelOf: (name) => Number(listOf(state.doc?.loadout).find((t) => plainName(t.towerName) === plainName(name))?.maxLevel) || null,
      // How many of this tower can be alive at once (null: no limit, or the catalog does not know it): from the loadout or a placement.
      placementLimitOf: (name) => placementLimitOf(name),
      knownTowers: knownTowers(),
      abilities: abilities().length ? abilities() : undefined,
    };
  }

  const portraitUrls = new Map();

  // The list compares what it painted on every change, so it gets a short address and not the whole image.
  function portraitOf(name) {
    const listed = (state.doc?.requiredTowers || []).find((t) => plainName(t) === plainName(name)) || name;
    const data = portraitForMap(listed);
    if (!data) return null;
    if (!portraitUrls.has(data)) {
      let url = data;
      try {
        const [head, body] = data.split(',');
        url = URL.createObjectURL(new Blob([Uint8Array.from(atob(body), (c) => c.charCodeAt(0))], { type: /^data:([^;,]+)/.exec(head)[1] }));
      } catch { }
      portraitUrls.set(data, url);
    }
    return portraitUrls.get(data);
  }

  // The list and the map follow each other. What one of them selects because of the other is not reported back.
  let linking = false;
  let centerPicked = true;

  function linked(fn) {
    const before = linking;
    linking = true;
    try {
      return fn();
    } finally {
      linking = before;
    }
  }

  // From the map to the list. 0: nothing is selected on the map.
  function showInList(line) {
    if (!linking) linked(() => stepList.select(line ? `L${line}` : null));
  }

  function selectOnMap(line, center) {
    if (!line || state.codeMode) return false;
    const at = (list) => listOf(list).findIndex((item) => Number(item.lineNo) === line);
    if (at(state.doc.placements) >= 0) selectPlacement(at(state.doc.placements), center);
    else if (at(state.doc.spatialActions) >= 0) selectAction(at(state.doc.spatialActions), center);
    else return false;
    return true;
  }

  // The tower a step is about: the one it places or the first one it names.
  function towerOfStep(step) {
    if (!step) return '';
    if (step.kind === 'place') return String(step.args.id || '');
    if (step.kind === 'dj') return 'DJ';
    const field = towerFields(formOf(step.command))[0];
    return field ? String(step.args[field.name] || '') : '';
  }

  // From the list to the map: the point of the step, or else the tower it uses, as it was placed before that step.
  function followStep(step, center) {
    if (!state.doc || state.codeMode || state.calibrationWorld) return;
    linked(() => {
      if (step && selectOnMap(step.lines[0], center)) return noteHidden();
      const id = towerOfStep(step).toLowerCase();
      const placed = id ? state.doc.placements.filter((p) => String(p.towerId || '').toLowerCase() === id) : [];
      const tower = placed.filter((p) => Number(p.lineNo) < step.lines[0]).pop() || placed[0];
      if (tower) {
        selectPlacement(state.doc.placements.indexOf(tower), center);
        return noteHidden();
      }
      clearSelection();
      return undefined;
    });
  }

  function noteHidden() {
    const p = state.doc.placements[state.selectedIndex];
    if (p && state.activeSlot && Number(p.slot) !== state.activeSlot) setStatus(`${TOWER_NAME(p)} is hidden by the Layer filter. Choose All placements to see it.`);
  }

  // Selects the step written at a line in the list and on the map. What was just changed is never left behind a filter.
  function showStep(line, center) {
    const p = state.doc.placements.find((q) => Number(q.lineNo) === line);
    if (p && state.activeSlot && Number(p.slot) !== state.activeSlot) {
      state.activeSlot = 0;
      els.layerSelect.value = '0';
      applyLayerFilter();
    }
    centerPicked = center;
    stepList.focusLine(line);
    centerPicked = true;
    if (!stepList.selectedLines().includes(line)) linked(() => selectOnMap(line, center));
  }

  const onViewOp = (op, meta) => {
    const edit = applyStepOp(op, meta);
    if (confirming) confirming.push(edit);
    return edit;
  };
  const onTyping = () => refreshDirty();

  const stepList = StepList.create(els.stepList, {
    forms: StepModel.FORMS,
    settings: StepModel.SETTINGS,
    describe: StepModel.describe,
    colorOf: slotColor,
    portraitOf,
    onOp: onViewOp,
    onTyping,
    mayRemove: (text, op) => {
      const { error } = StepModel.apply(text, op, stepContext());
      if (error) sayNotDone(error);
      return !error;
    },
    onSelect: (step) => {
      if (!linking) followStep(step, centerPicked);
    },
    onPickPoint: startPick,
    onConfirm: askConfirm,
    onIssue: (step) => showZoneTower(step),
  });

  let settingsForm = null;
  let settingsFor = '';

  // The names it offers come from the host and are read when the form is created.
  function buildSettingsForm() {
    const suggestions = { towers: knownTowers(), maps: [...new Set(state.mapCatalog.map((m) => String(m.name)))] };
    const key = JSON.stringify(suggestions);
    if (settingsForm && key === settingsFor) return;
    settingsFor = key;
    settingsForm?.destroy();
    settingsForm = StepList.createSettings(els.strategySettings, { settings: StepModel.SETTINGS, suggestions, portraitOf, onOp: onViewOp, onTyping });
    settingsForm.render(steps.model, steps.text);
    refreshDirty();
  }

  // Issues count the towers in a no-build zone, which the map works out after the steps are read: the list is read again when
  // that set changes. Not while a tower is being dragged (its row is painted live and the drop reads everything again).
  // It always holds the zone lines the step model on screen was parsed with (set in refreshSteps), so a document that is loaded
  // again with the same lines is still read again once the map has its zones.
  let zoneIssuesSeen = '';

  // Everything that is read from the text of the strategy. `force`: the names, portraits or catalogs around it changed.
  function refreshSteps(force = false) {
    const text = renderText();
    if (!force && text === steps.text) return;
    steps.text = text;
    const inZone = zoneLines();
    zoneIssuesSeen = zoneKey(inZone);
    steps.model = state.doc ? StepModel.parse(text, stepContext(inZone)) : null;
    linked(() => stepList.render(steps.model, text));
    settingsForm?.render(steps.model, text);
    renderAbilityKeys();
  }

  function syncZoneIssues(liveIndex = -1) {
    if (!state.doc || liveIndex >= 0 || state.dragging) return;
    if (zoneKey(zoneLines()) === zoneIssuesSeen) return;
    refreshSteps(true);
  }

  let livePointQueued = false;

  // While a point is being dragged only its own row changes.
  function showLivePoint(item) {
    if (livePointQueued) return;
    livePointQueued = true;
    requestAnimationFrame(() => {
      livePointQueued = false;
      if (!steps.model || !(state.dragging || state.actionDragging)) return;
      const line = Number(item.lineNo);
      const live = steps.model.steps.map((s) => (s.lines[0] === line ? { ...s, args: { ...s.args, x: item.x, y: item.y } } : s));
      linked(() => stepList.render({ ...steps.model, steps: live }, steps.text));
    });
  }

  // ---- the keys of the abilities: they belong to the macro, not to the strategy ----
  const AUTO_ABILITIES = { autoChain: 'CallToArms', autoCaravan: 'SupportCaravan', autoDropTheBeat: 'DropTheBeat' };
  let keyData = { keys: {}, abilities: [], reserved: [] };
  let keyTurn = 0;
  let keysPainted = '';

  const abilityKeys = AbilityKeys.create(els.abilityKeys, {
    onConfirm: askConfirm,
    onSave: async (id, key) => {
      ensureHost();
      const answer = parseHostJson(await ahk.SetAbilityKey(id, key));
      if (answer.ok && answer.keys) {
        // The row that was edited shows it already: painting all of them again would take its focus away.
        keyTurn += 1;
        // Only the key that was saved: the table of an answer that came before another save does not know that one.
        const keys = { ...keyData.keys };
        if (answer.keys[id] != null && answer.keys[id] !== '') keys[id] = answer.keys[id];
        else delete keys[id];
        keyData = { ...keyData, keys };
        keysPainted = keysNow();
      }
      return answer;
    },
  });

  function usedAbilities() {
    const ids = new Map();
    for (const a of abilities()) for (const name of [a.id, ...listOf(a.aliases)]) ids.set(String(name).toLowerCase(), a.id);
    const used = new Set();
    for (const s of steps.model?.steps || []) {
      // The name of a UseAbility is read by step-model.js, as the macro does (quotes, spaces, aliases): it says which one it is.
      const id = s.command === 'UseAbility'
        ? s.meta && abilities().find((a) => (a.label || a.id) === s.meta.label && (a.tower || '') === s.meta.tower)?.id
        : ids.get(String(s.command || '').replace(/^Activate/, '').toLowerCase());
      if (id) used.add(id);
    }
    for (const [key, id] of Object.entries(AUTO_ABILITIES)) {
      if (/^(?:on|1|true|yes)$/i.test(String(steps.model?.settings[key]?.value || ''))) used.add(id);
    }
    return [...used].sort();
  }

  const keysNow = () => JSON.stringify([keyData, usedAbilities()]);

  function renderAbilityKeys() {
    if (keysPainted === keysNow()) return;
    keysPainted = keysNow();
    abilityKeys.render({ ...keyData, used: usedAbilities() });
  }

  async function loadAbilityKeys() {
    if (!window.ahk?.GetAbilityKeys) return;
    const turn = ++keyTurn;
    let answer;
    try {
      answer = parseHostJson(await ahk.GetAbilityKeys());
    } catch (err) {
      answer = { ok: false, error: String(err.message || err) };
    }
    if (turn !== keyTurn) return;
    els.abilityKeysNote.hidden = Boolean(answer.ok);
    els.abilityKeysNote.textContent = answer.ok ? '' : `The ability keys could not be read: ${answer.error || 'the host did not answer.'}`;
    if (answer.ok) keyData = { keys: answer.keys || {}, abilities: listOf(answer.abilities), reserved: listOf(answer.reserved) };
    // Without the list of the host it would say that the strategy uses no abilities.
    els.abilityKeys.hidden = !keyData.abilities.length;
    renderAbilityKeys();
  }

  // ---- adding a step that needs a tower or a point ----
  // The towers a step written after a line can use: placed before it, not sold, of the type it asks for. The selected one
  // goes first, then the last one placed.
  function towersFor(field, after = Infinity) {
    const standing = new Map();
    for (const s of steps.model?.steps || []) {
      if (s.lines[0] > after) break;
      if (s.kind === 'sell' || s.kind === 'place') standing.delete(s.args.id);
      if (s.kind === 'place') standing.set(s.args.id, s.towerName || '');
    }
    const types = [].concat(field.towerFilter || []).map(plainName);
    const list = [...standing].filter(([, name]) => !types.length || types.includes(plainName(name))).reverse();
    const mine = towerOfStep(stepAt(stepList.selectedLines()[0]));
    return list.sort((a, b) => Number(b[0] === mine) - Number(a[0] === mine)).map(([id, name]) => ({ id, name }));
  }

  function sayNoTower(field) {
    const why = field.towerFilter ? `This step needs a ${[].concat(field.towerFilter).join(' or ')} placed before it.` : 'Place a tower first: this step needs one before it.';
    setStatus(why);
    toast(why, 'warn', 4800);
  }

  // A step from the menu is added ready to run: with the selected tower, or the last one that fits.
  function completeInsert(op) {
    const args = { ...op.args };
    const taken = new Set();
    for (const field of towerFields(formOf(op.command))) {
      if (!args[field.name]) {
        const tower = towersFor(field, op.after).find((t) => !taken.has(t.id));
        if (!tower) {
          sayNoTower(field);
          return null;
        }
        args[field.name] = tower.id;
      }
      taken.add(args[field.name]);
    }
    return { ...op, args };
  }

  // What has to be said besides the point: [{ name, label, options: [{ value, label }] }].
  function pickChoices(pick) {
    if (pick.line) return [];
    if (pick.command === 'SpawnTower') {
      const named = state.doc.requiredTowers.slice(0, 5).map((name, i) => ({ value: String(i + 1), label: `${i + 1} · ${name}` })).filter((_, i) => state.doc.requiredTowers[i]);
      return [{ name: 'slot', label: 'Tower', options: named.length ? named : [1, 2, 3, 4, 5].map((n) => ({ value: String(n), label: `Slot ${n}` })) }];
    }
    if (pick.command === 'UseAbility') {
      const mine = new Set(state.doc.requiredTowers.map(plainName));
      const owned = (a) => [a.tower, ...listOf(a.towerAliases)].some((n) => mine.has(plainName(n)));
      const list = abilities().filter((a) => !pick.only || pick.only.includes(a.id)).sort((a, b) => Number(owned(b)) - Number(owned(a)));
      return [{ name: 'ability', label: 'Ability', options: list.map((a) => ({ value: a.id, label: `${a.label || a.id} · ${a.tower}` })) }];
    }
    return towerFields(pick.form).map((field) => ({
      name: field.name,
      label: field.label,
      field,
      options: towersFor(field, pick.after).map((t) => ({ value: t.id, label: t.name ? `${t.id} · ${t.name}` : t.id })),
    }));
  }

  // Keeps what was chosen while it is still possible. False when there is nothing to choose from.
  function settlePick(pick) {
    pick.choices = pickChoices(pick);
    const taken = new Set();
    for (const choice of pick.choices) {
      const free = choice.options.filter((o) => !taken.has(o.value));
      const value = String(pick.args[choice.name] ?? '');
      const next = free.some((o) => o.value === value) ? value : free[0]?.value;
      if (next === undefined) {
        if (choice.field) sayNoTower(choice.field);
        else setStatus('The ability catalog of the macro could not be read. Write this step in Code.');
        return false;
      }
      pick.args[choice.name] = next;
      taken.add(next);
    }
    return true;
  }

  // after, args: where the step goes and what it already says (from the keys of a tower); without them the selection decides.
  // paste: a build taken by StepModel.towerBuild (Ctrl+V): the pick is a Place tower one that ends in pasteTower, not in a step.
  // Its caller gives args.slot: the slot of the copied tower's type in THIS loadout (see pasteSlot).
  function startPick({ command, step, after, args, only, paste }) {
    const form = formOf(command);
    if (!state.doc || !form || state.codeMode || historyBlocked()) return;
    endPick();
    const selected = stepList.selectedLines();
    const pick = {
      command,
      form,
      line: step ? step.lines[0] : 0,
      after: step || paste ? undefined : after !== undefined ? after : selected.length ? Math.max(...selected) : undefined,
      basis: steps.text,
      args: step ? { ...step.args } : { ...form.defaults, x: undefined, y: undefined, ...args },
      only: step ? undefined : only,
      paste: paste || null,
      choices: [],
    };
    const tower = state.doc.placements[state.selectedIndex];
    // The slot used the last time comes first; without one, the slot of the selected tower. settlePick drops one that is not in the loadout.
    if (!step && !paste && command === 'SpawnTower') {
      if (state.lastPickSlot) pick.args.slot = state.lastPickSlot;
      else if (tower) pick.args.slot = tower.slot;
    }
    if (!settlePick(pick)) return;
    closeMenus();
    const what = step ? StepModel.describe(step) : null;
    els.pickTitle.textContent = paste ? `Paste ${paste.id}: choose the point` : step ? `New point for ${[what.verb, what.subject].filter(Boolean).join(' ')}` : `${form.label}: choose the point`;
    keepFit(() => {
      state.pick = pick;
      els.pickBar.hidden = false;
      els.viewport.classList.add('picking');
      stepList.setPicking(true);
      paintPickFields();
    });
    (els.pickFields.children[0]?.children[1] || els.pickCancelBtn).focus();
    // The counter is a live region of its own (it also speaks when the slot changes); the status line carries it too.
    paintPickStatus();
  }

  function paintPickStatus() {
    const counted = els.pickCount.textContent ? `${els.pickCount.textContent}. ` : '';
    setStatus(`${els.pickTitle.textContent}. ${counted}${state.pick?.paste ? 'Esc cancels.' : 'Esc leaves without a change.'}`);
  }

  // The bar takes room from the map: a map that was shown whole is still shown whole.
  function keepFit(change) {
    const whole = state.scale <= state.fitScale * 1.02;
    change();
    if (whole) fitWorld(true);
  }

  function paintPickFields() {
    const pick = state.pick;
    els.pickFields.replaceChildren(
      ...pick.choices.map((choice) => {
        const label = document.createElement('label');
        label.className = 'tb-field';
        const name = document.createElement('span');
        name.className = 'tb-key';
        name.textContent = choice.label;
        const select = document.createElement('select');
        select.append(
          ...choice.options.map((o) => {
            const option = document.createElement('option');
            option.value = o.value;
            option.textContent = o.label;
            return option;
          }),
        );
        select.value = String(pick.args[choice.name]);
        select.addEventListener('change', () => {
          pick.args[choice.name] = select.value;
          if (pick.command === 'SpawnTower' && choice.name === 'slot' && !pick.paste) state.lastPickSlot = Number(select.value) || 0;
          els.ghostLayer.replaceChildren();
          clearKeepOut();
          paintPickText();
          paintPickCount();
          paintPickStatus();
        });
        label.append(name, select);
        return label;
      }),
    );
    paintPickText();
    paintPickCount();
  }

  // Place tower (and the paste of a copied tower) says what the new tower adds up to, counted where it
  // goes: "Farm 4/10 · towers 18/20". A tower without a limit shows just its count ("Assassin 5"); past the base of the total
  // (40, or 20 with Limitation) it says the Re-enforcements skill is needed.
  function pickCountText(pick) {
    const stats = steps.model?.towerStats;
    const slot = Number(pick.args.slot);
    const name = String(state.doc?.requiredTowers?.[slot - 1] ?? '').trim().replace(/^G\s+(?=\S)/i, '');
    if (!stats || !name) return '';
    // Add step goes after the selected step, so the counts are those of that point (what the warning of the new line will say);
    // a paste, or no selection, goes to the end of the strategy.
    const here = !pick.paste && pick.after !== undefined ? StepModel.towerCountsAt(steps.model.steps, pick.after, placementLimitOf) : stats;
    const seen = here.types[StepModel.towerTypeKey(name)];
    const count = (seen ? seen.count : 0) + 1;
    const limit = seen ? seen.limit : placementLimitOf(name);
    const total = here.total + 1;
    // past the base the Re-enforcements skill is needed; past the base plus its 10 levels, no skill is enough
    const skill = total > stats.base + StepModel.TOWER_LIMITS.skillLevels ? ' \u00b7 over the limit' : total > stats.base ? ' + skill' : '';
    // the totals are not confirmed in the game yet: the part that depends on them says so, as the summary does
    const sure = skill && !stats.baseConfirmed ? ' (to confirm)' : '';
    return `${name} ${limit ? `${count}/${limit}` : count} \u00b7 towers ${total}/${stats.base}${skill}${sure}`;
  }

  function paintPickCount() {
    const pick = state.pick;
    const text = pick && pick.command === 'SpawnTower' && !pick.line ? pickCountText(pick) : '';
    // Always in the accessibility tree while the bar is shown (a hidden element can lose its first announcement); empty it shows nothing.
    els.pickCount.textContent = text;
  }

  // point: it needs one. either: it can do without. none: it takes none.
  function pickAim() {
    const { command, args, line } = state.pick;
    if (command !== 'UseAbility' || line) return 'point';
    return abilities().find((a) => a.id === args.ability)?.aim || 'either';
  }

  function paintPickText(note = '') {
    const aim = pickAim();
    els.pickAddBtn.textContent = aim === 'none' ? 'Add it' : aim === 'either' ? 'Add without a point' : 'Use the centre of the view';
    els.pickAddBtn.classList.toggle('primary', aim === 'none');
    if (aim === 'none') els.pickBody.textContent = 'This ability takes no point.';
    else els.pickBody.textContent = note || `Click the map. Drag to move the map${state.pick.command === 'SpawnTower' ? ', hold Alt to ignore Snap' : ''}.`;
  }

  // The towers whose step ends at the point: their footprint is shown there.
  const CARRIED = { CloneTower: 'id', BrawlerReposition: 'id', EnforcerReposition: 'towerId' };
  const PICKED_KEEP_OUT = -2;

  // Where the step would go with the pointer there: { target, tower (null when no tower lands there), except, note }.
  function pickTarget({ clientX, clientY, altKey }) {
    const { command, args, line } = state.pick;
    if (command !== 'SpawnTower') {
      const target = worldToStrategy(clientX, clientY, command);
      const carried = CARRIED[command] && placementByTowerId(args[CARRIED[command]]);
      return { target, tower: carried ? { ...carried, ...target, command } : null, except: -1, note: '' };
    }
    const except = line ? state.doc.placements.findIndex((p) => Number(p.lineNo) === line) : -1;
    const slot = Number(args.slot);
    const known = listOf(state.doc.loadout).find((t) => Number(t.slot) === slot) || state.doc.placements.find((p) => Number(p.slot) === slot);
    const tower = except >= 0 ? state.doc.placements[except] : { towerName: state.doc.requiredTowers[slot - 1] || '', ...known, slot, command, x: 0, y: 0, upgradeLevel: 0, replayFailed: false };
    const spot = towerTarget(tower, except, clientX, clientY, altKey);
    const there = { ...tower, ...spot.target };
    const items = otherTowers(except);
    const hit = state.view?.pairsFor([...items, itemOf(there, undefined, true)], items.length).find((e) => e.status === 'overlap');
    const other = hit ? items[hit.a === items.length ? hit.b : hit.a].id : -1;
    const note = hit
      ? `It would overlap ${TOWER_NAME(state.doc.placements[other])} #${other + 1}.`
      : placementInZone(there, zoneMasks())
        ? 'That is a no-build zone.'
        : spot.snapped
          ? 'Moved to the nearest free spot.'
          : '';
    return { target: spot.target, tower: there, except, overlap: Boolean(hit), zone: /no-build/.test(note), note };
  }

  function paintGhost(ev) {
    if (pickAim() === 'none') return;
    const spot = pickTarget(ev);
    const shapes = [];
    if (spot.tower) {
      const studs = rangeShown(spot.tower);
      if (studs > 0) {
        const range = svgEl('path', 'range selected');
        range.classList.toggle('estimated', !rangeKnown(spot.tower));
        range.setAttribute('d', ringPath(spot.tower, studs));
        shapes.push(range);
      }
      const footprint = svgEl('path', 'footprint');
      footprint.classList.toggle('collision', Boolean(spot.overlap));
      footprint.classList.toggle('in-zone', Boolean(spot.zone));
      footprint.setAttribute('d', ringPath(spot.tower, effectiveFootprint(spot.tower)));
      shapes.push(footprint);
    }
    els.ghostLayer.replaceChildren(...shapes);
    if (state.pick.command === 'SpawnTower' && state.view && state.keepOutIndex !== PICKED_KEEP_OUT) {
      drawKeepOut(spot.tower, spot.except);
      state.keepOutIndex = PICKED_KEEP_OUT;
    }
    paintPickText(`At ${spot.target.x}, ${spot.target.y}. ${spot.note || 'Click to choose it.'}`);
  }

  function pickAt(ev) {
    finishPick(pickAim() === 'none' ? {} : pickTarget(ev).target);
  }

  function pickWithoutPointer() {
    if (pickAim() !== 'point') {
      finishPick({});
      return;
    }
    const rect = els.viewport.getBoundingClientRect();
    pickAt({ clientX: rect.left + rect.width / 2, clientY: rect.top + rect.height / 2, altKey: false });
  }

  function finishPick(point) {
    const { command, line, after, basis, args, paste } = state.pick;
    if (line && stepAt(line)?.command !== command) {
      losePick();
      return;
    }
    // The upgrades of a copy belong to its tower type: another slot is refused, and the bar stays so the slot can be put back.
    if (paste && !pasteSlot(paste)) {
      endPick();
      sayNotDone(notInLoadout(paste));
      return;
    }
    if (paste && !sameTower(state.doc.requiredTowers[Number(args.slot) - 1], paste.name)) {
      sayNotDone(`The copy is ${/^[aeiou]/i.test(paste.name) ? 'an' : 'a'} ${paste.name}; pick its slot.`);
      return;
    }
    endPick();
    // It always goes to the end of the steps, so it has no line to follow and no basis to answer for.
    if (paste) {
      applyStepOp({ type: 'pasteTower', build: paste, slot: Number(args.slot) || undefined, x: point.x, y: point.y });
      return;
    }
    if (!line && command === 'SpawnTower' && Number(args.slot)) state.lastPickSlot = Number(args.slot);
    if (line) applyStepOp({ type: 'update', line, args: { x: point.x, y: point.y } }, { basis });
    else applyStepOp({ type: 'insert', ...(after === undefined ? {} : { after }), command, args: { ...args, ...(args.slot ? { slot: Number(args.slot) } : {}), ...point } }, { basis });
  }

  function endPick() {
    if (!state.pick) return;
    const hadFocus = els.pickBar.contains(document.activeElement);
    keepFit(() => {
      state.pick = null;
      els.pickBar.hidden = true;
      els.viewport.classList.remove('picking');
      els.ghostLayer.replaceChildren();
      clearKeepOut();
      stepList.setPicking(false);
    });
    // Back to the list it was started from.
    if (hadFocus) els.stepList.querySelector('button')?.focus({ preventScroll: true });
  }

  // ---- Ctrl+C and Ctrl+V: a tower's build (its placement and its upgrades) copied and put down as a new tower ----
  // The copy is kept here, in the editor: it is not the system clipboard, and loading another strategy does not clear it.
  let copiedBuild = null;

  // The tower of the selected step in the list (any step that names one), else the one selected on the map, else the last placed.
  function copyTower() {
    if (!state.doc) return;
    const listed = stepList.selectedLines()[0];
    const onMap = state.doc.placements[state.selectedIndex];
    const line = listed && towerOfStep(stepAt(listed)) ? listed : onMap ? Number(onMap.lineNo) : undefined;
    const { build, error } = StepModel.towerBuild(steps.text, { line }, stepContext());
    if (error) {
      if (error.startsWith('No tower')) setStatus(error);
      else sayNotDone(error);
      return;
    }
    // The name the catalog gives the tower, so a strategy that calls it another way ("DJ" and "DJ Booth") still finds it.
    copiedBuild = { ...build, name: towerIdentity(build.name).label || build.name };
    const what = build.levels ? `place and ${build.levels} upgrade${build.levels === 1 ? '' : 's'}` : 'place only';
    setStatus(`Copied ${build.id}: ${what}. Ctrl+V pastes it.`);
  }

  // The point is asked for exactly as Add step > Place tower does it (same bar, same Snap); the click ends in one pasteTower edit.
  function pasteTower() {
    if (!state.doc) return;
    if (!copiedBuild) {
      setStatus('Nothing copied yet: select a tower and press Ctrl+C.');
      return;
    }
    const slot = pasteSlot(copiedBuild);
    if (!slot) {
      sayNotDone(notInLoadout(copiedBuild));
      return;
    }
    startPick({ command: 'SpawnTower', paste: copiedBuild, args: { slot } });
  }

  const notInLoadout = (build) => `${build.name ? `${build.name} is` : 'This tower is'} not in this strategy's loadout: add it first, or copy another tower.`;

  // The slot of the copied tower's type in the loadout of the strategy that is open (the slot number of the copy means nothing in
  // another strategy); 0 when it is not there. Ranked: a slot that says the same as the copy (case and inner spaces aside), then a slot
  // of the same tower with the same golden state, then any slot of the same tower, by the catalog's name (see towerIdentity).
  // Every one of them is a slot finishPick accepts.
  function pasteSlot(build) {
    if (!towerIdentity(build.name).key) return 0;
    const names = state.doc.requiredTowers.slice(0, 5);
    const norm = (name) => String(name || '').trim().replace(/\s+/g, ' ').toLowerCase();
    const golden = (name) => /^G\s+(?=\S)/i.test(String(name || '').trim());
    const exact = norm(build.entry);
    const rank = [
      (name) => exact && norm(name) === exact,
      (name) => golden(name) === golden(build.entry),
      () => true
    ];
    for (const test of rank) {
      const found = names.findIndex((name) => sameTower(name, build.name) && test(name));
      if (found >= 0) return found + 1;
    }
    return 0;
  }

  // Whether Ctrl+C / Ctrl+V are the tower's: not in a field, a select, an editable element or Code (they keep the browser's
  // copy and paste), not with text selected in the page (native copy), not behind a dialog or while a point is being chosen.
  function towerClipboardKey(ev) {
    if (!state.doc || state.codeMode || state.pick || dialogOpen() || els.workspace.inert || ev.repeat) return false;
    const target = ev.target;
    if (isTyping(target) || target instanceof HTMLSelectElement || target?.isContentEditable) return false;
    return !(ev.key.toLowerCase() === 'c' && String(window.getSelection?.() ?? '') !== '');
  }

  function cancelPick() {
    endPick();
    setStatus('No point chosen. Nothing changed.');
  }

  function losePick() {
    endPick();
    sayNotDone('The step this point was for, or the one before it, is not there any more. Choose the point again.');
  }

  // The strategy changed while a point was being chosen (an undo, another step): the pick follows its step, or ends when it
  // cannot be told which one it is now. Called when the session knows the change.
  function followPick() {
    const pick = state.pick;
    if (!pick || pick.basis === steps.text) return;
    const line = pick.line && session.followLine(pick.line, pick.basis);
    const after = pick.after && session.followAfter(pick.after, pick.basis);
    if (line === null || after === null || (line && stepAt(line)?.command !== pick.command)) {
      losePick();
      return;
    }
    Object.assign(pick, { line, after, basis: steps.text });
    if (!settlePick(pick)) {
      endPick();
      return;
    }
    paintPickFields();
  }

  function showCodeIssue(message) {
    els.codeIssue.textContent = message || '';
    els.codeIssue.title = message || '';
    els.codeIssue.hidden = !message;
  }

  function updateCodeGutter() {
    const lines = els.codeArea.value.split('\n').length;
    if (Number(els.codeGutter.dataset.lines || 0) !== lines) {
      const numbers = new Array(lines);
      for (let i = 0; i < lines; i += 1) numbers[i] = String(i + 1);
      els.codeGutter.textContent = numbers.join('\n');
      els.codeGutter.dataset.lines = String(lines);
    }
    els.codeGutter.scrollTop = els.codeArea.scrollTop;
  }

  // The textarea has no CRs: unchanged lines keep their original ending, new ones use the document newline.
  function codeEditorText() {
    return StratText.mergeCodeEdit(state.codeBase, els.codeArea.value, state.doc?.newline || '\r\n');
  }

  function syncCodeEditor() {
    if (!state.doc) {
      els.codeArea.value = '';
      state.codeBase = '';
      els.codeFileName.textContent = '—';
      els.codeFileName.title = '';
    } else {
      state.codeBase = renderText();
      els.codeArea.value = state.codeBase;
      els.codeFileName.textContent = state.doc.path || state.doc.name || '—';
      els.codeFileName.title = state.doc.path || '';
    }
    state.codeEdited = false;
    showCodeIssue('');
    updateCodeGutter();
  }

  function onCodeInput() {
    if (!state.doc) return;
    const first = !state.codeEdited;
    state.codeEdited = true;
    setDirty(true);
    showCodeIssue('');
    updateCodeGutter();
    if (first) syncControls();
  }

  // The same steps at the same lines: what the last replay said about them is still about them.
  function replayShape(doc) {
    return JSON.stringify([doc.placements.map((p) => [p.lineNo, p.towerId]), (doc.spatialActions || []).map((a) => [a.lineNo, a.command])]);
  }

  // Puts an edited version of the open document on screen. What the edit is not about stays as it was: zoom, layer, tab,
  // selection, keyboard focus, footprint sizes, and the last replay while its steps are still there.
  // follow(line): where a line of the text before is now (0 when it is gone).
  function applyParsedDocument(payload, follow) {
    if (typeof payload === 'string') payload = JSON.parse(payload);
    if (!Array.isArray(payload.placements)) payload.placements = [];
    if (!Array.isArray(payload.requiredTowers)) payload.requiredTowers = [];
    payload.spatialActions = spatialActionsFromText(payload.text || '');

    const previous = state.doc;
    const sameSize =
      previous &&
      previous.strategyWidth === payload.strategyWidth &&
      previous.strategyHeight === payload.strategyHeight;
    const mapChanged = String(previous?.mapName || '') !== String(payload.mapName || '');
    // The movement that counts on the map that is chosen, not the raw one of the strategy (Simplicity ignores it).
    const chosenAfter = mapChanged ? String(payload.mapCanonical || payload.mapName || '').trim() : selectedMapName();
    const cameraChanged = mapChanged || mapMoveKey(selectedMapName(), previous) !== mapMoveKey(chosenAfter, payload);
    const sameTowers = String(previous.requiredTowers) === String(payload.requiredTowers);

    const selectedLine = Number((previous.placements[state.selectedIndex] || previous.spatialActions?.[state.selectedActionIndex])?.lineNo) || 0;
    const listedLines = stepList.selectedLines();
    const focused = [['markerEls', 'placements']]
      .map(([nodes, items]) => {
        const index = state[nodes].indexOf(document.activeElement);
        return { nodes, items, index, line: Number(previous[items]?.[index]?.lineNo) || 0 };
      })
      .find((f) => f.line);

    // The analysed text belongs to the document that was open when it was sent; keep its identity.
    if (!payload.docId && previous?.docId) payload.docId = previous.docId;
    cancelDrags();
    if (replayShape(previous) !== replayShape(payload)) {
      if (replayIsLive()) toast('The steps changed, so the replay that is running is no longer followed here.', 'warn', 5200);
      stopReplayPolling();
      resetReplayState();
    }
    state.doc = payload;
    state.selectedIndex = -1;
    state.selectedActionIndex = -1;
    state.collisionSet = new Set();
    state.collisionPairs = new Set();
    state.tightSet = new Set();
    state.zoneSet = new Set();
    state.pairInfo = null;
    if (mapChanged) {
      state.selectedMap = String(payload.mapCanonical || payload.mapName || '');
      state.mapMissingHidden = false;
    }
    // The payload brings the height of the strategy's own map, which may not be the one picked in the list.
    const ownGeometry = selectedMapName() === documentMapName() ? payload.geometry : null;
    state.geometry = ownGeometry || (cameraChanged ? null : state.geometry);
    if (cameraChanged) {
      // The image, the height and the zones on screen were made with the camera of the previous map or movement.
      closeZonesDialog();
      resetZones();
      setViewportLoading(false);
      state.mapMissingReason = '';
      clearMapVisual();
    }
    clearKeepOut();
    payload.placements.forEach((p, index) => {
      p.replayFailed = failedHere(p, index);
    });
    for (const old of previous.placements) {
      if (!Object.hasOwn(old, 'footprintOverride')) continue;
      const p = payload.placements.find((q) => Number(q.lineNo) === follow(Number(old.lineNo)));
      if (p) p.footprintOverride = old.footprintOverride;
    }

    els.world.style.width = `${worldSize().width}px`;
    els.world.style.height = `${worldSize().height}px`;
    els.resolutionInfo.textContent = `${payload.strategyWidth} × ${payload.strategyHeight}${payload.hasExplicitDimensions === false ? ' • macro default' : ''}`;
    els.mapInfo.textContent = payload.mapName || '—';
    els.encodingInfo.textContent = payload.encoding || '—';
    els.fileInfo.textContent = payload.path ? pathTail(payload.path) : '—';
    els.fileInfo.title = payload.path || '';
    rebuildView();
    renderGeometryInfo();

    buildLayerOptions();
    buildRanges();
    buildFootprints();
    buildMarkers();
    buildActionLayer();
    refreshLineCheck();
    applyLayerFilter();
    syncReplayRows();
    updateReplaySummary();
    recomputeCollisions();
    renderCalibrationMarks();
    updateCalibrationControls();
    linked(() => {
      clearSelection();
      refreshSteps(true);
      const lines = listedLines.map(follow).filter(Boolean);
      // When everything that was selected is gone, the list lands on the step that took its place.
      if (lines.length || !listedLines.length) stepList.selectLines(lines);
      if (selectedLine) selectOnMap(follow(selectedLine), false);
    });
    if (focused) {
      const line = follow(focused.line);
      const kept = line ? state[focused.nodes][payload[focused.items].findIndex((item) => Number(item.lineNo) === line)] : null;
      // The one that had the keyboard is gone (Delete, Shift+Delete, an undo): the one that took its place by index has it, else
      // the last one, else the step list. The page never gets it, so the keys keep working.
      const near = state[focused.nodes];
      (kept || near[Math.min(focused.index, near.length - 1)] || {
        // The list is behind another tab of the rail: the selected tab takes the keyboard instead (the tabs are not switched).
        focus: (opts) => (els.panelSteps.hidden ? RAIL_PANELS.find(([, , panel]) => !panel.hidden)?.[1] ?? els.tabSteps : { focus: () => stepList.focusList() }).focus(opts),
      }).focus({ preventScroll: true });
    }
    renderDocBar();
    if (!sameTowers) refreshPortraitStatus().then(updateHealth);
    populateCalibrationTowerOptions();

    if (cameraChanged) {
      const ticket = mapTicket();
      refreshMapCatalog(ticket.mapName).then(() => ticketIsCurrent(ticket) && ensureMapBackground(ticket.mapName));
      refreshGeometryForMap();
    }
    if (sameSize) applyWorldTransform();
    else requestAnimationFrame(() => fitWorld(true));
  }

  const EDIT_DONE = {
    insert: 'Step added',
    insertText: 'Steps added',
    duplicate: 'Duplicated',
    pasteTower: 'Tower pasted',
    move: 'Moved',
    remove: 'Deleted',
    removeTower: 'Tower deleted with its steps',
    renameTower: 'Tower renamed',
    setting: 'Setting changed',
    undo: 'Undone',
    redo: 'Done again',
  };

  // The first line that is different. `hint` is the step the change was about, when it can still be told apart.
  function changedLine(from, to, hint) {
    const a = StratText.splitLines(from).lines;
    const b = StratText.splitLines(to).lines;
    const first = b.findIndex((line, i) => line !== a[i]) + 1;
    // What comes back is what the user wants to see, not the step that was in its place.
    if (b.length > a.length || !hint) return first;
    return EditSession.translateLine(hint, from, to) || first;
  }

  // Where a line of `before` is in `after`, 0 when it is gone. A line that was rewritten in its place is still that line.
  function followLine(line, before, after) {
    if (!line) return 0;
    const same = StratText.splitLines(before).lines.length === StratText.splitLines(after).lines.length;
    return EditSession.translateLine(line, before, after) || (same ? line : 0);
  }

  // EditSession installs here the next version of the document: after an operation, an undo or a redo.
  function installEdit(doc, { text, focusLine, reason }) {
    const before = renderText();
    const { op, result } = reason === 'op' ? lastApplied : { op: { type: reason }, result: {} };
    const follow = (line) => (result.lineMap ? result.lineMap[line] || 0 : followLine(line, before, text));
    applyParsedDocument(doc, follow);
    if (state.codeMode) {
      const top = els.codeArea.scrollTop;
      syncCodeEditor();
      els.codeArea.scrollTop = top;
      updateCodeGutter();
    }

    let line = 0;
    if (op.type === 'undo') line = changedLine(before, text, focusLine);
    else if (op.type === 'redo') line = focusLine || changedLine(before, text, 0);
    else if (['insert', 'insertText', 'duplicate', 'pasteTower'].includes(op.type)) line = focusLine;
    if (line) {
      showStep(line, reason !== 'op');
    } else if (op.type === 'move') {
      const moved = op.lines.map(follow).filter(Boolean);
      const rows = steps.model.steps.filter((s) => s.lines.some((n) => moved.includes(n)));
      if (rows.length < 2) showStep(focusLine, false);
      else {
        linked(() => stepList.selectLines(moved, { reveal: true }));
        if (els.stepList.contains(document.activeElement)) els.stepList.querySelector(`[data-key="${rows[0].key}"]`)?.focus({ preventScroll: true });
      }
    } else if (op.type === 'remove' || op.type === 'removeTower') {
      followStep(stepAt(stepList.selectedLines()[0]), false);
    }

    const added = (op.type === 'insert' || op.type === 'pasteTower') && state.doc.placements.findIndex((p) => Number(p.lineNo) === focusLine);
    const trouble = added === false || added < 0 ? '' : state.collisionSet.has(added) ? ' It overlaps another tower.' : state.zoneSet.has(added) ? ' It is in a no-build zone.' : '';
    setStatus(`${EDIT_DONE[op.type] || 'Step changed'}.${trouble} ${reason === 'undo' ? 'Ctrl+Y does it again.' : 'Ctrl+Z undoes it.'}`);
  }

  let codeCheck = null;

  // Checks the raw text with the host and makes it the document, as one entry of the history. Callers that arrive together
  // (Apply, Save, Undo) share the same check.
  async function applyCodeEdits({ silent = false } = {}) {
    if (!state.doc || !state.codeEdited) return true;
    const docId = openDocId();
    if (codeCheck?.docId !== docId) {
      const check = { docId, dropped: false, release: null };
      check.done = checkCodeEdits(check, silent);
      codeCheck = check;
      check.done.finally(() => {
        if (codeCheck === check) codeCheck = null;
      });
    }
    return codeCheck.done;
  }

  // Its answer is about a text that is not wanted any more.
  function dropCodeCheck() {
    if (!codeCheck) return;
    codeCheck.dropped = true;
    codeCheck.release();
    codeCheck = null;
  }

  async function checkCodeEdits(check, silent) {
    const { docId } = check;
    const done = busy(els.codeApplyBtn, 'Checking…');
    check.release = done;
    try {
      ensureHost();
      const sent = codeEditorText();
      const sentValue = els.codeArea.value;
      const raw = await ahk.ParseStrategyText(sent, docId);
      if (check.dropped) return false;
      const result = typeof raw === 'string' ? JSON.parse(raw) : raw;
      // An answer about a document that is no longer the open one must not replace the new one.
      if (!state.doc || String(state.doc.docId || '') !== docId) {
        setStatus('Code not applied: another strategy was opened meanwhile.');
        return false;
      }
      if (!result || !result.ok) throw new Error(result?.error || 'The strategy text could not be read.');

      const before = renderText();
      applyParsedDocument(result.doc, (line) => followLine(line, before, sent));
      state.codeBase = sent;
      // Whatever was typed while the text was being checked is still an unapplied edit.
      state.codeEdited = els.codeArea.value !== sentValue;
      session.record({ before, after: renderText(), label: 'code' });
      refreshDirty();
      syncControls();
      showCodeIssue('');
      if (!silent) {
        setStatus(
          `Code applied: ${state.doc.placements.length} placement${state.doc.placements.length === 1 ? '' : 's'}.`,
        );
        toast('Code applied. The visual editor now matches the text.', 'success');
      }
      return true;
    } catch (err) {
      if (check.dropped) return false;
      const message = err.message || String(err);
      showCodeIssue(message);
      setStatus(`Code not applied: ${message}`);
      if (!silent) toast(`Code not applied: ${message}`, 'error', 5600);
      return false;
    } finally {
      done();
    }
  }

  async function revertCodeEdits() {
    if (!state.doc) return;
    dropCodeCheck();
    if (state.codeEdited) {
      const discard = await askConfirm({
        title: 'Discard the code edits?',
        body: 'The text in this box has edits that were not applied. Reverting reloads it from the strategy that is open and they are lost.',
        confirmLabel: 'Discard edits',
        danger: true,
      });
      if (!discard) {
        setStatus('Revert canceled. Your code edits are still here.');
        return;
      }
    }
    syncCodeEditor();
    refreshDirty();
    setStatus('Raw text reloaded from the strategy that is currently open.');
  }

  function paintEditorMode() {
    const code = state.codeMode;
    els.codeView.hidden = !code;
    els.viewport.hidden = code;
    els.modeCodeBtn.classList.toggle('is-on', code);
    els.modeVisualBtn.classList.toggle('is-on', !code);
    els.modeCodeBtn.setAttribute('aria-pressed', String(code));
    els.modeVisualBtn.setAttribute('aria-pressed', String(!code));
    document.body.classList.toggle('code-mode', code);
    // What Code mode dims cannot be reached with the keyboard either.
    for (const el of [els.visualTools, els.stageTools, els.stageHelp, els.mapPicker, els.importMapBtn, els.gameMenuBtn, ...MENUS[0].items, els.railUnit, els.railTabs, els.railBody, els.replayStrategyBtn]) el.inert = code;
    if (code) {
      closeMenus();
      toggleStageHelp(false);
    }
    els.stageHint.replaceChildren(
      // The "?" button on the map lists the gestures and keys of the shortcuts table (shortcuts.js), the same one as the dialog.
      ...(code ? Shortcuts.CODE_HINTS : Shortcuts.quickLines()).map((text) => {
        const li = document.createElement('li');
        li.textContent = text;
        return li;
      }),
    );
  }

  function toggleStageHelp(force) {
    const open = typeof force === 'boolean' ? force : els.stageHelpMenu.hidden;
    if (open) {
      closeMenus();
      if (!els.mapMenu.hidden) toggleMapMenu(false);
    }
    els.stageHelpMenu.hidden = !open;
    els.stageHelpBtn.setAttribute('aria-expanded', String(open));
  }

  function resetEditorMode() {
    state.codeMode = false;
    state.codeEdited = false;
    showCodeIssue('');
    paintEditorMode();
  }

  async function setEditorMode(mode) {
    const wantCode = mode === 'code';
    if (wantCode && !state.doc) return;
    if (state.codeMode === wantCode) return;

    const since = refusals;
    if (!(await confirmField()) || !(await settleEdits(since)) || state.codeMode === wantCode) return;
    if (!wantCode && !(await applyCodeEdits())) return;
    if (!wantCode && state.codeEdited) {
      setStatus('You kept typing while the code was checked. Apply it again before going back to Visual.');
      return;
    }

    state.codeMode = wantCode;
    paintEditorMode();

    if (wantCode) {
      endPick();
      cancelDrags();
      clearSelection();
      if (state.calibration.open || state.calibration.marking) closeCalibration();
      syncCodeEditor();
      els.codeArea.focus();
      setStatus('Raw editor. Edit the .strat text, then Apply or switch back to Visual.');
    } else {
      requestAnimationFrame(() => fitWorld(state.scale <= state.fitScale * 1.02));
      setStatus('Visual editor.');
    }
    syncControls();
  }

  const RAIL_PANELS = [
    ['steps', els.tabSteps, els.panelSteps],
    ['placements', els.tabPlacements, els.panelPlacements],
    ['strategy', els.tabStrategy, els.panelStrategy],
  ];

  function showRailPanel(which) {
    for (const [name, tab, panel] of RAIL_PANELS) {
      panel.hidden = name !== which;
      tab.classList.toggle('is-active', name === which);
      tab.setAttribute('aria-selected', String(name === which));
      // One tab in the Tab order; the arrows move between them (railTabs keydown).
      tab.setAttribute('tabindex', name === which ? '0' : '-1');
    }
    // The macro has its own window for these keys: what it saved since then is read again.
    if (which === 'strategy') loadAbilityKeys();
  }

  function syncControls() {
    const loaded = Boolean(state.doc);
    const selected = loaded && (state.selectedIndex >= 0 || state.selectedActionIndex >= 0);
    const mapName = selectedMapName();

    const visual = loaded && !state.codeMode;

    els.saveCopyBtn.disabled = !loaded;
    els.overwriteBtn.disabled = !loaded || state.notCommitted;
    const blocked = !loaded || historyBlocked();
    els.undoBtn.disabled = blocked || !(session.canUndo() || state.codeEdited);
    els.redoBtn.disabled = blocked || !session.canRedo();
    els.replayStrategyBtn.disabled = !loaded || !state.doc.placements.length;
    els.fitBtn.disabled = !visual;
    els.zoomInBtn.disabled = !visual;
    els.zoomOutBtn.disabled = !visual;
    els.rangeBtn.disabled = !visual;
    els.footprintBtn.disabled = !visual;
    els.snapBtn.disabled = !visual;
    els.rangeBonusInput.disabled = !visual;
    els.captureZonesBtn.disabled = !loaded || !mapName;
    els.layerSelect.disabled = !visual;
    els.actionFilter.disabled = !visual;
    els.modeVisualBtn.disabled = !loaded;
    els.modeCodeBtn.disabled = !loaded;
    els.codeApplyBtn.disabled = !loaded;
    els.codeRevertBtn.disabled = !loaded;
    els.importMapBtn.disabled = !mapName;
    els.captureMapBtn.disabled = !mapName;
    els.respawnBtn.disabled = false;
    els.calibrationBtn.disabled = !loaded;
    els.calibrationBtn.title = loaded
      ? 'Open the Sandbox coordinate and scale calibration lab'
      : 'Open a strategy first. Calibration measures the range circles of that strategy’s towers.';
    els.syncPortraitsBtn.disabled = !loaded;
    syncViewDot();

    els.xInput.disabled = !selected;
    els.yInput.disabled = !selected;
    els.applyXYBtn.disabled = !selected;
    els.refreshSelectedBtn.disabled = state.selectedIndex < 0 || !state.doc.placements[state.selectedIndex]?.towerName;
  }

  els.viewBtn.addEventListener('click', () => setViewPanel(els.visualTools.hidden));
  for (const m of MENUS) {
    m.btn.addEventListener('click', (ev) => {
      const open = m.menu.hidden;
      // Opened from the keyboard (no pointer detail) the focus goes in; with the mouse it stays on the button.
      setMenu(m, open, open && !ev.detail ? 'first' : '');
    });
    // Before the item's own listener: the dialog it opens remembers the focus, and it must not be a hidden item.
    for (const item of m.items) {
      item.addEventListener('click', () => {
        const hadFocus = m.items.includes(document.activeElement);
        closeMenus();
        if (hadFocus) m.btn.focus();
      });
    }
  }
  window.addEventListener('keyup', (ev) => {
    if (ev.key === menuOpenKey) menuOpenKey = '';
    keysDown.delete(ev.key);
    confirmWait.delete(ev.key);
  });
  window.addEventListener('blur', () => {
    menuOpenKey = '';
    keysDown.clear();
    confirmWait.clear();
  });
  // Tab (or anything else) taking the focus out of an open dropdown closes it.
  document.addEventListener('focusin', (ev) => {
    const to = ev.target;
    if (!to) return;
    const outside = (btn, menu, wrap) => to !== btn && !menu.contains(to) && !wrap.contains(to);
    for (const m of MENUS) if (!m.menu.hidden && outside(m.btn, m.menu, m.wrap)) setMenu(m, false);
    if (!els.visualTools.hidden && outside(els.viewBtn, els.visualTools, els.viewWrap)) setViewPanel(false);
    if (!els.mapMenu.hidden && outside(els.mapPickerBtn, els.mapMenu, els.mapPicker)) toggleMapMenu(false);
    if (!els.openMenu.hidden && !inOpenMenu(to)) toggleOpenMenu(false);
    if (!els.stageHelpMenu.hidden && outside(els.stageHelpBtn, els.stageHelpMenu, els.stageHelp)) toggleStageHelp(false);
  });
  document.addEventListener('pointerdown', (ev) => {
    for (const m of MENUS) {
      if (!m.menu.hidden && !m.wrap.contains(ev.target) && !m.menu.contains(ev.target)) setMenu(m, false);
    }
    if (!els.visualTools.hidden && !els.viewWrap.contains(ev.target) && !els.visualTools.contains(ev.target)) setViewPanel(false);
  }, true); // capture: a marker or an action of the map stops the event before a listener of the bubbling phase sees it

  els.openBtn.addEventListener('click', () => toggleOpenMenu());
  els.openBrowseBtn.addEventListener('click', openStrategy);
  els.openSearch.addEventListener('input', renderOpenMenu);
  els.emptyOpenBtn.addEventListener('click', openStrategy);
  els.saveCopyBtn.addEventListener('click', saveCopy);
  els.overwriteBtn.addEventListener('click', overwrite);
  els.undoBtn.addEventListener('click', undo);
  els.redoBtn.addEventListener('click', redo);
  els.replayStrategyBtn.addEventListener('click', replayStrategyInSandbox);
  els.modeVisualBtn.addEventListener('click', () => setEditorMode('visual'));
  els.modeCodeBtn.addEventListener('click', () => setEditorMode('code'));
  els.codeApplyBtn.addEventListener('click', () => applyCodeEdits());
  els.codeRevertBtn.addEventListener('click', revertCodeEdits);
  els.codeRefBtn.setAttribute('aria-pressed', String(!els.codeView.classList.contains('ref-off')));
  els.codeRefBtn.addEventListener('click', () => {
    const off = els.codeView.classList.toggle('ref-off');
    els.codeRefBtn.classList.toggle('is-on', !off);
    els.codeRefBtn.setAttribute('aria-pressed', String(!off));
  });
  els.codeArea.addEventListener('input', onCodeInput);
  els.codeArea.addEventListener('scroll', () => {
    els.codeGutter.scrollTop = els.codeArea.scrollTop;
  });
  els.codeRefSearch.addEventListener('input', () => renderCommandReference(els.codeRefSearch.value));
  els.calibrationBtn.addEventListener('click', () => openCalibration());

  els.mapPickerBtn.addEventListener('click', (ev) => {
    ev.stopPropagation();
    toggleMapMenu();
  });
  els.mapSearch.addEventListener('input', () => renderMapMenu(els.mapSearch.value));
  els.mapSearch.addEventListener('keydown', (ev) => {
    if (ev.key === 'Escape') {
      ev.preventDefault();
      toggleMapMenu(false);
      els.mapPickerBtn.focus();
    }
  });
  document.addEventListener('pointerdown', (ev) => {
    if (!els.mapPicker.contains(ev.target)) toggleMapMenu(false);
    if (!els.openMenu.hidden && !inOpenMenu(ev.target)) toggleOpenMenu(false);
  }, true);
  els.importMapBtn.addEventListener('click', importSelectedMap);
  els.captureMapBtn.addEventListener('click', captureRoblox);
  els.respawnBtn.addEventListener('click', async () => {
    if (await respawnedCharacter()) toast('Camera session reset.', 'success', 2600);
  });
  els.macroRootBtn.addEventListener('click', chooseMacroRoot);

  els.actionFilter.addEventListener('change', () => {
    state.actionFilter = els.actionFilter.value || 'all';
    syncViewDot();
    syncActionMapSelection();
    const label = ActionMap.FILTERS.find((f) => f.id === state.actionFilter)?.label || 'All';
    setStatus(state.actionFilter === 'off' ? 'Actions hidden on the map (the selected one stays visible).' : `Actions on the map: ${label}.`);
  });
  els.mapMissingCaptureBtn.addEventListener('click', captureRoblox);
  els.mapMissingHideBtn.addEventListener('click', () => {
    state.mapMissingHidden = true;
    updateMapMissing();
  });
  els.captureZonesBtn.addEventListener('click', openZonesDialog);
  els.zonesCloseBtn.addEventListener('click', closeZonesDialog);
  els.zonesCancelBtn.addEventListener('click', closeZonesDialog);
  els.zonesModal.addEventListener('pointerdown', (ev) => {
    if (ev.target === els.zonesModal) closeZonesDialog();
  });
  for (const radio of [els.zonesPlaneGround, els.zonesPlaneCliff]) radio.addEventListener('change', renderZonesDialogState);
  els.mapTourBtn.addEventListener('click', openMapTour);
  els.mapTourModal.addEventListener('pointerdown', (ev) => {
    // Not on the summary: the first click after a run is the one that goes back to the Lab.
    if (ev.target === els.mapTourModal && mapTour.phase() === 'setup') mapTour.requestClose();
  });
  els.zonesCaptureBtn.addEventListener('click', () => {
    // "Capture now" while the countdown runs: the countdown would capture a second time when it ends.
    state.zonesCountdownToken += 1;
    els.zonesCountdownBtn.textContent = 'Capture in 5 s';
    captureZones();
  });
  els.zonesCountdownBtn.addEventListener('click', startZonesCountdown);
  els.zonesSaveBtn.addEventListener('click', saveZonesPending);
  els.zonesRetryBtn.addEventListener('click', () => {
    state.zones.pending = null;
    renderZones();
    els.zonesBar.hidden = true;
    openZonesDialog();
  });
  els.zonesDiscardBtn.addEventListener('click', discardZonesPending);
  els.zonesBtn.addEventListener('click', () => {
    state.zonesVisible = !state.zonesVisible;
    prefSet(PREF.zones, state.zonesVisible ? '1' : '0');
    renderZones();
    setStatus(state.zonesVisible ? 'No-build zones shown.' : 'No-build zones hidden (they still count for snapping and warnings).');
  });
  els.snapBtn.addEventListener('click', () => {
    state.snapOn = !state.snapOn;
    prefSet(PREF.snap, state.snapOn ? '1' : '0');
    syncSnapButton();
    setStatus(state.snapOn ? 'Snap on: a dragged tower moves to the nearest free spot. Hold Alt to place it exactly.' : 'Snap off: towers go exactly where you drop them.');
  });
  els.rangeBonusInput.addEventListener('input', () => {
    state.rangeBonus = parseBonus(els.rangeBonusInput.value);
    prefSet(PREF.bonus, state.rangeBonus);
    syncViewDot();
    state.doc?.placements.forEach((p, index) => updateRangePosition(index));
    if (state.selectedIndex >= 0) renderSelectedMeta();
  });
  els.rangeBonusInput.addEventListener('change', () => {
    els.rangeBonusInput.value = String(state.rangeBonus);
  });
  els.calibrationSaveBtn.addEventListener('click', saveCalibration);
  els.mapMissingImportBtn.addEventListener('click', importSelectedMap);
  els.saveNoticeClose.addEventListener('click', hideSaveNotice);
  els.recoverNoticeClose.addEventListener('click', () => {
    els.recoverNotice.hidden = true;
  });
  els.pickCancelBtn.addEventListener('click', cancelPick);
  els.pickAddBtn.addEventListener('click', pickWithoutPointer);
  els.displacedNoticeClose.addEventListener('click', dismissDisplaced);
  els.layerSelect.addEventListener('change', () => {
    state.activeSlot = Number(els.layerSelect.value) || 0;
    applyLayerFilter();
    setStatus(
      `Layer: ${els.layerSelect.selectedOptions[0]?.textContent || 'All placements'} • ${state.layerShown} shown.`,
    );
  });
  els.fitBtn.addEventListener('click', () => fitWorld(true));
  // An image without a stored client size is measured when it has loaded: the rings follow its real size.
  els.mapImage.addEventListener('load', () => {
    if (state.doc && state.map && !(Number(state.map.clientW) > 0)) {
      refreshGeometryVisuals();
      refreshZonesForMap({ reuseDone: true });
    }
  });
  els.footprintBtn.addEventListener('click', () => {
    state.footprintsVisible = !state.footprintsVisible;
    els.footprintLayer.classList.toggle('off', !state.footprintsVisible);
    els.footprintBtn.classList.toggle('is-on', state.footprintsVisible);
    els.footprintBtn.setAttribute('aria-pressed', String(state.footprintsVisible));
    setStatus(
      state.footprintsVisible
        ? 'Placement footprints visible. Red marks a real hitbox overlap.'
        : 'Placement footprints hidden.',
    );
  });
  els.rangeBtn.addEventListener('click', () => {
    state.rangesVisible = !state.rangesVisible;
    els.rangeBtn.classList.toggle('is-on', state.rangesVisible);
    els.rangeBtn.setAttribute('aria-pressed', String(state.rangesVisible));
    updateRangeVisibility();
    setStatus(
      state.rangesVisible
        ? 'Every attack range shown. Ranges never trigger overlap warnings.'
        : 'Only the selected tower shows its attack range.',
    );
  });

  els.applyXYBtn.addEventListener('click', () => applyCoordinateInputs());
  for (const input of [els.xInput, els.yInput]) {
    input.addEventListener('input', refreshDirty);
    input.addEventListener('keydown', (ev) => {
      if (ev.key === 'Enter') {
        ev.preventDefault();
        applyCoordinateInputs();
      } else if (ev.key === 'Escape' && coordsTyped()) {
        ev.preventDefault();
        ev.stopPropagation();
        showCoords(selectedPoint()?.x ?? '', selectedPoint()?.y ?? '');
      }
    });
  }

  els.footprintInput.addEventListener('input', () => {
    if (state.selectedIndex >= 0) setFootprint(state.selectedIndex, els.footprintInput.value);
  });
  els.syncFootprintBtn.addEventListener('click', syncFootprintAcrossTower);
  els.resetFootprintBtn.addEventListener('click', () => {
    if (state.selectedIndex >= 0) setFootprint(state.selectedIndex, 0, true);
  });
  els.refreshSelectedBtn.addEventListener('click', refreshSelectedPortrait);
  els.syncPortraitsBtn.addEventListener('click', syncLoadoutPortraits);
  // Open or closed is remembered. The click comes before the browser flips it; the calibration's own opening is not a choice.
  els.railUnitToggle.addEventListener('click', () => {
    if (!state.calibrationDetails) prefSet(PREF.details, els.railUnit.open ? '0' : '1');
  });
  // Opening or closing Details moves the list: the active step stays in view. Scroll only: select() would shrink a multiple
  // selection, reopen a folded editor and empty the selection under a filter (and this event fires when code sets open too).
  els.railUnit.addEventListener('toggle', () => stepList.reveal());
  els.stageHelpBtn.addEventListener('click', () => toggleStageHelp());
  document.addEventListener('pointerdown', (ev) => {
    if (!els.stageHelpMenu.hidden && !els.stageHelp.contains(ev.target)) toggleStageHelp(false);
  }, true);

  for (const [name, tab] of RAIL_PANELS) tab.addEventListener('click', () => showRailPanel(name));
  showRailPanel('steps');
  // Arrows, Home and End go to the visible tabs (Marks is skipped while it is hidden) and open them.
  els.railTabs.addEventListener('keydown', (ev) => {
    if (ev.ctrlKey || ev.altKey || ev.metaKey || ev.shiftKey) return;
    const visible = RAIL_PANELS.filter(([, tab]) => !tab.hidden);
    const at = visible.findIndex(([, tab]) => tab === ev.target);
    if (at < 0) return;
    let next = -1;
    if (ev.key === 'ArrowRight') next = (at + 1) % visible.length;
    else if (ev.key === 'ArrowLeft') next = (at - 1 + visible.length) % visible.length;
    else if (ev.key === 'Home') next = 0;
    else if (ev.key === 'End') next = visible.length - 1;
    if (next < 0) return;
    ev.preventDefault();
    showRailPanel(visible[next][0]);
    visible[next][1].focus();
  });

  els.confirmOkBtn.addEventListener('click', () => settleConfirm(true));
  els.confirmCancelBtn.addEventListener('click', () => settleConfirm(false));
  els.confirmModal.addEventListener('pointerdown', (ev) => {
    if (ev.target === els.confirmModal) settleConfirm(false);
  });

  els.calibrationCloseBtn.addEventListener('click', closeCalibration);
  els.calibrationModal.addEventListener('pointerdown', (ev) => {
    if (ev.target === els.calibrationModal) closeCalibration();
  });
  els.calibrationBaselineBtn.addEventListener('click', () => captureCalibration('baseline'));
  els.calibrationManualBtn.addEventListener('click', () => captureCalibration('manual'));
  els.calibrationGoSandboxBtn.addEventListener('click', focusSandbox);
  els.calibrationMarkBtn.addEventListener('click', toggleCalibrationMarking);
  els.calibrationTowerSelect.addEventListener('change', () => {
    state.calibration.activeSlot = Number(els.calibrationTowerSelect.value) || 1;
    renderCalibrationMarkHud();
  });
  els.calibrationExportBtn.addEventListener('click', exportCalibrationStrat);
  els.calibrationReplayBtn.addEventListener('click', replayCalibration);
  els.calibrationFolderBtn.addEventListener('click', openCalibrationFolder);
  els.calibrationReturnBtn.addEventListener('click', pauseGuidedMarkingAndReturn);
  els.calibrationUndoMarkBtn.addEventListener('click', undoLastCalibrationMark);

  let resizeTimer = 0;
  window.addEventListener('resize', () => {
    if (!state.doc) return;
    window.clearTimeout(resizeTimer);
    resizeTimer = window.setTimeout(() => fitWorld(state.scale <= state.fitScale * 1.02), 90);
  });

  // A text box undoes its own typing. A list, a check box or a slider has nothing of its own to undo.
  function isTyping(node) {
    if (node instanceof HTMLTextAreaElement) return true;
    return node instanceof HTMLInputElement && !/^(?:checkbox|radio|range|button)$/i.test(node.type || '');
  }

  // A dialog (or the calibration marking) is on top of the document: its keys are not the document's.
  function dialogOpen() {
    return Boolean(pendingConfirm) || !els.zonesModal.hidden || !els.mapTourModal.hidden || !els.shortcutsModal.hidden || state.calibration.open || state.calibration.marking || Boolean(state.calibrationWorld);
  }

  // ---- navigation keys and the shortcut help ----
  // Ctrl+F: the search box of the step list takes the focus, from wherever it is, after showing the Steps tab if it is
  // behind another one. step-list.js has no call for it, so the box is found by its class. Code mode has no list to reach.
  function focusStepSearch() {
    const search = els.stepList.querySelector('.sl-search');
    if (!search || els.railBody.inert) return;
    if (els.panelSteps.hidden) showRailPanel('steps');
    search.focus();
    search.select();
  }

  // The keys of the macro are read again each time the help opens (the user may have changed them in the macro since).
  let shortcutsBack = null;
  let recordingTurn = 0;
  const RECORDING_KEYS_WAIT_MS = 5000;

  function paintShortcuts(answer) {
    Shortcuts.render(els.shortcutsBody, { recording: Shortcuts.recordingGroup(answer) });
  }

  async function loadRecordingKeys() {
    const turn = ++recordingTurn;
    if (!window.ahk?.GetRecordingKeys) {
      paintShortcuts({ ok: false, error: 'The macro settings could not be read.' });
      return;
    }
    // If the host never answers, the help would stay on "Reading the keys..." for good: after a wait it shows the failed
    // state instead. A late answer still repaints with the real keys (same turn guard).
    const stopWaiting = window.setTimeout(() => {
      if (turn === recordingTurn && !els.shortcutsModal.hidden) paintShortcuts({ ok: false, error: 'The macro keys could not be read: the macro did not answer.' });
    }, RECORDING_KEYS_WAIT_MS);
    let answer;
    try {
      answer = parseHostJson(await ahk.GetRecordingKeys());
    } catch (err) {
      answer = { ok: false, error: `The macro keys could not be read: ${String(err.message || err)}` };
    }
    window.clearTimeout(stopWaiting);
    if (turn !== recordingTurn || els.shortcutsModal.hidden) return;
    paintShortcuts(answer);
  }

  function openShortcuts() {
    if (dialogOpen()) return;
    shortcutsBack = document.activeElement;
    paintShortcuts({ loading: true });
    els.shortcutsModal.hidden = false;
    els.shortcutsBody.scrollTop = 0;
    syncBackdrop();
    els.shortcutsBody.focus();
    loadRecordingKeys();
  }

  function closeShortcuts() {
    if (els.shortcutsModal.hidden) return;
    recordingTurn += 1;
    els.shortcutsModal.hidden = true;
    syncBackdrop();
    const back = shortcutsBack;
    shortcutsBack = null;
    (back && back !== document.body && back.isConnected ? back : els.shortcutsBtn).focus({ preventScroll: true });
    // The opener may be something that cannot take the focus now (a menu item in a menu that closed): the keyboard button does.
    if (document.activeElement !== back) els.shortcutsBtn.focus({ preventScroll: true });
  }

  // Tab goes round between the list and Close; Ctrl combinations are not the document's while the help is open.
  function shortcutsKey(ev) {
    if (ev.key === 'Escape') {
      ev.preventDefault();
      closeShortcuts();
    } else if (ev.key === 'Tab') {
      const order = [els.shortcutsBody, els.shortcutsCloseBtn];
      const at = order.indexOf(ev.target);
      ev.preventDefault();
      order[(Math.max(at, 0) + (ev.shiftKey ? order.length - 1 : 1)) % order.length].focus();
    } else if ((ev.ctrlKey || ev.metaKey) && !(ev.key.toLowerCase() === 'c' && !ev.altKey && !ev.shiftKey)) {
      ev.preventDefault();
    }
  }

  els.shortcutsBtn.addEventListener('click', openShortcuts);
  els.shortcutsCloseBtn.addEventListener('click', closeShortcuts);
  // A click on the dim area around the dialog closes it, a click inside does not.
  els.shortcutsModal.addEventListener('click', (ev) => {
    if (ev.target === els.shortcutsModal) closeShortcuts();
  });

  // Before anything else sees it: Esc leaves the pick wherever the focus is.
  window.addEventListener(
    'keydown',
    (ev) => {
      // A held Enter or Space (Chromium repeats it as clicks) never presses a button, opens a summary or answers a dialog,
      // and a dialog ignores the key that was already down when it opened. Typing keeps its own Enter.
      if (ev.key === 'Enter' || ev.key === ' ') {
        keysDown.add(ev.key);
        if ((ev.repeat && !isTyping(ev.target)) || (pendingConfirm && confirmWait.has(ev.key))) {
          ev.preventDefault();
          ev.stopPropagation();
          return;
        }
      }
      // A step row or a marker that still has the focus behind a dialog must not delete or move with the arrows.
      if (dialogOpen() && /^(?:Delete|Arrow(?:Up|Down|Left|Right))$/.test(ev.key) && !ev.ctrlKey && !ev.altKey && !ev.metaKey && !ev.target?.closest?.('.modal') && !isTyping(ev.target) && !(ev.target instanceof HTMLSelectElement)) {
        ev.preventDefault();
        ev.stopPropagation();
        return;
      }
      if (ev.key !== 'Escape' || !state.pick || pendingConfirm || !els.shortcutsModal.hidden) return;
      ev.preventDefault();
      ev.stopPropagation();
      cancelPick();
    },
    true,
  );

  window.addEventListener('keydown', (ev) => {
    if (pendingConfirm) {
      if (ev.key === 'Escape') {
        ev.preventDefault();
        settleConfirm(false);
      } else if (ev.key === 'Enter' && ev.target !== els.confirmOkBtn && ev.target !== els.confirmCancelBtn) {
        // On a button of the dialog the browser presses that button. Anywhere else Enter means yes, except for a
        // destructive question, and it never reaches what is behind the dialog.
        ev.preventDefault();
        if (!pendingConfirmDanger) settleConfirm(true);
      }
      return;
    }
    // Whoever had the focus already used this key (a row of the step list, an ability key being chosen).
    if (ev.defaultPrevented) return;
    if (mapTour?.running()) {
      // Nothing is opened, saved, undone or closed until the run ends.
      if (ev.key === 'Escape' || ev.ctrlKey) ev.preventDefault();
      return;
    }
    if (!els.shortcutsModal.hidden) {
      shortcutsKey(ev);
      return;
    }
    if (ev.key === 'Escape') {
      // View takes the Escape when the focus is in it or nowhere (a click on a part of the panel that cannot take the focus
      // leaves it on the page); with the focus on another control the other rules (pausing the marking, cancelling a pick)
      // keep their order and View does not steal the focus.
      const nowhere = !ev.target || ev.target === document.body || ev.target === document.documentElement;
      if (!els.visualTools.hidden && (nowhere || ev.target === els.viewBtn || els.visualTools.contains(ev.target))) {
        ev.preventDefault();
        setViewPanel(false);
        els.viewBtn.focus();
        return;
      }
      const openMenu = MENUS.find((m) => !m.menu.hidden);
      if (openMenu) {
        ev.preventDefault();
        closeMenus();
        openMenu.btn.focus();
        return;
      }
      if (state.calibration.marking) {
        ev.preventDefault();
        pauseGuidedMarkingAndReturn();
        return;
      }
      if (!els.zonesModal.hidden) {
        ev.preventDefault();
        closeZonesDialog();
        return;
      }
      if (!els.mapTourModal.hidden) {
        ev.preventDefault();
        mapTour.requestClose({ key: true });
        return;
      }
      if (state.calibration.open) {
        ev.preventDefault();
        closeCalibration();
        return;
      }
      if (!els.mapMenu.hidden) {
        ev.preventDefault();
        toggleMapMenu(false);
        els.mapPickerBtn.focus();
        return;
      }
      if (!els.stageHelpMenu.hidden) {
        ev.preventDefault();
        toggleStageHelp(false);
        els.stageHelpBtn.focus();
        return;
      }
    }
    if (openMenuKey(ev)) return;
    if (menuKey(ev)) return;
    const inField =
      ev.target instanceof HTMLInputElement ||
      ev.target instanceof HTMLSelectElement ||
      ev.target instanceof HTMLTextAreaElement;
    const key = ev.key.toLowerCase();
    if (ev.ctrlKey && /^[eyzf]$/.test(key) && dialogOpen()) {
      // Ctrl+E would close the calibration and switch what is behind the dialog; Ctrl+Z, Ctrl+Y and Ctrl+F are the document's too.
      if (!isTyping(ev.target)) ev.preventDefault();
      return;
    }
    if (ev.ctrlKey && key === 'e') {
      ev.preventDefault();
      setEditorMode(state.codeMode ? 'visual' : 'code');
    } else if (ev.ctrlKey && key === 'o') {
      ev.preventDefault();
      openStrategy();
    } else if (ev.ctrlKey && key === 's') {
      ev.preventDefault();
      saveCopy();
    } else if (ev.ctrlKey && key === 'z' && !isTyping(ev.target)) {
      ev.preventDefault();
      undo();
    } else if (ev.ctrlKey && key === 'y' && !isTyping(ev.target)) {
      ev.preventDefault();
      redo();
    } else if (ev.ctrlKey && !ev.altKey && !ev.shiftKey && !ev.metaKey && (key === 'c' || key === 'v') && towerClipboardKey(ev)) {
      ev.preventDefault();
      if (key === 'c') copyTower();
      else pasteTower();
    } else if (ev.ctrlKey && !ev.altKey && !ev.shiftKey && key === 'f') {
      // The browser's own search has nothing to find in this page.
      ev.preventDefault();
      focusStepSearch();
    } else if ((key === '0' || (key === 'f' && !ev.altKey && !ev.metaKey && !ev.shiftKey)) && state.doc && !ev.ctrlKey && !inField && !els.workspace.inert) {
      ev.preventDefault();
      fitWorld(true);
    } else if (/^[+=-]$/.test(key) || ev.code === 'NumpadAdd' || ev.code === 'NumpadSubtract') {
      if (state.doc && !state.codeMode && !ev.ctrlKey && !ev.altKey && !ev.metaKey && !inField && !els.workspace.inert) {
        ev.preventDefault();
        zoomFromCentre(key === '-' || ev.code === 'NumpadSubtract' ? -1 : 1);
      }
    } else if (key === '?' && !ev.ctrlKey && !ev.altKey && !ev.metaKey && !inField && !els.workspace.inert) {
      ev.preventDefault();
      openShortcuts();
    }
  });

  function syncSnapButton() {
    els.snapBtn.classList.toggle('is-on', state.snapOn);
    els.snapBtn.setAttribute('aria-pressed', String(state.snapOn));
  }

  // Remembered between sessions: the range bonus, Snap and the Zones overlay.
  state.rangeBonus = parseBonus(prefGet(PREF.bonus));
  state.snapOn = prefGet(PREF.snap) !== '0';
  state.zonesVisible = prefGet(PREF.zones) === '1';
  els.rangeBonusInput.value = String(state.rangeBonus);
  syncViewDot();
  syncSnapButton();
  paintZonesToggle();
  els.footprintBtn.setAttribute('aria-pressed', String(state.footprintsVisible));
  els.rangeBtn.setAttribute('aria-pressed', String(state.rangesVisible));
  els.railUnit.open = prefGet(PREF.details) === '1';

  window.strategyLab = { loadStrategy, setMapPayload, notify, requestOpen };

  async function loadBrandIcon() {
    try {
      const data = await ahk.GetBrandIcon();
      if (!data) return;
      els.brandIcon.src = String(data);
      els.brandIcon.hidden = false;
      els.brandFallback.hidden = true;
    } catch { }
  }

  async function loadStrategyMetadata() {
    if (!window.StrategySpatial?.configure) throw new Error('Spatial action engine is unavailable.');
    const raw = await ahk.GetStrategyMetadata();
    const metadata = typeof raw === 'string' ? JSON.parse(raw) : raw;
    if (!metadata || Number(metadata.schemaVersion) !== 2 || !Array.isArray(metadata.actions)) {
      throw new Error('Strategy metadata registry is invalid.');
    }
    state.strategyMetadata = metadata;
    window.StrategySpatial.configure(metadata);
    if (window.CommandCompat) window.CommandCompat.configure(metadata.commandCompat);

    const upgrade = COMMAND_REFERENCE.find((entry) => entry.name === 'UpgradeTower');
    const pathLevel = upgrade?.params?.find((entry) => entry[0] === 'pathLevel');
    if (pathLevel) {
      // The metadata branchLevel is the FIRST level of the branch; the macro's pathLevel is the last level of the trunk.
      const summary = (metadata.pathTowers || [])
        .map((tower) => `${tower.display} ${Number(tower.branchLevel) - 1}`)
        .join(', ');
      pathLevel[1] =
        'The LAST level of the trunk, before the branch: with path 2 the macro buys the bottom path once the next level is above it. ' +
        `Right values for the known towers (their branch level minus 1): ${summary}. ` +
        'Without pathLevel the macro uses 4; 0 means it never takes the branch. It only matters with path 2 (Bottom): Top, that is 0 or 1, always buys the top path. ' +
        'Enforcer Bottom uses Z through levels 5–7; unverified post-branch families stop for QA instead of guessing.';
    }
    renderCommandReference();
    refreshLineCheck();
    // The catalog of the macro fills the list of "Use ability"; without it any name can still be typed in Code.
    const abilityForm = StepModel.FORMS.find((f) => f.command === 'UseAbility');
    if (abilityForm && abilities().length) {
      const choices = abilities().map((a) => ({ value: a.id, label: `${a.label || a.id} · ${a.tower}` }));
      StepModel.registerForm({ ...abilityForm, fields: abilityForm.fields.map((f) => (f.name === 'ability' ? { ...f, choices } : f)) });
    }
    buildSettingsForm();
    refreshSteps(true);
    loadAbilityKeys();
  }

  async function ready() {
    startTheme();
    buildActionFilter();
    buildSettingsForm();
    showRailPanel('steps');
    renderCommandReference();
    paintEditorMode();
    syncControls();
    setDirty(false);
    renderDocBar();
    try {
      await loadBrandIcon();
      await loadStrategyMetadata();
      await refreshMapCatalog('');
      if (window.ahk?.AppReady) await ahk.AppReady();
      setStatus(state.macroRoot ? `Ready. Macro detected: ${state.macroRoot}` : 'Ready. Open a .strat to begin.');
    } catch (err) {
      setStatus(`Host initialization warning: ${err.message || err}`);
    }
  }
  ready();
})();
