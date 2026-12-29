(function () {
  const isNative = Boolean(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.guardian);
  if (!isNative) {
    document.body.classList.add("browser-preview");
  }

  const root = document.getElementById("island-root");
  const pillView = document.getElementById("pill-view");
  const pillText = document.getElementById("pill-text");
  const pillWaterBtn = document.getElementById("pill-water-btn");
  const pillWaterCount = document.getElementById("pill-water-count");
  const nookLiquidSvg = document.getElementById("nook-liquid-svg");
  const nookLiquidPath = document.getElementById("nook-liquid-path");

  const cardStateBadge = document.getElementById("card-state-badge");
  const cardSubtitle = document.getElementById("card-subtitle");
  const btnSwitchScreen = document.getElementById("btn-switch-screen");
  const screenCountChip = document.getElementById("screen-count-chip");
  const cardWaterBtn = document.getElementById("card-water-btn");
  const cardWaterBadge = document.getElementById("card-water-badge");
  const btnSettings = document.getElementById("btn-settings");
  const gearUpdateDot = document.getElementById("gear-update-dot");
  const btnFooterUpdate = document.getElementById("btn-footer-update");
  const footerUpdateLabel = document.getElementById("footer-update-label");

  const panelIdle = document.getElementById("panel-idle");
  const panelActive = document.getElementById("panel-active");
  const panelInterstitial = document.getElementById("panel-interstitial");
  const panelPause = document.getElementById("panel-pause");
  const panelAway = document.getElementById("panel-away");
  const panelLunch = document.getElementById("panel-lunch");
  const panelSettings = document.getElementById("panel-settings");

  const setLangEn = document.getElementById("set-lang-en");
  const setLangFr = document.getElementById("set-lang-fr");
  const setMusicSelect = document.getElementById("set-music-select");
  const btnPickMusic = document.getElementById("btn-pick-music");
  const setLogFormat = document.getElementById("set-log-format");
  const setLogDirRow = document.getElementById("set-log-dir-row");
  const setLogDirInput = document.getElementById("set-log-dir-input");
  const btnPickLogDir = document.getElementById("btn-pick-log-dir");
  const setLogError = document.getElementById("set-log-error");
  const setEventLogHint = document.getElementById("set-event-log-hint");
  const btnCopyAiPrompt = document.getElementById("btn-copy-ai-prompt");
  const btnOpenEventLog = document.getElementById("btn-open-event-log");
  const settingsUpdateRow = document.getElementById("settings-update-row");
  const setUpdateStatus = document.getElementById("set-update-status");
  const btnUpdateAction = document.getElementById("btn-update-action");
  const btnQuitApp = document.getElementById("btn-quit-app");
  const btnSettingsCancel = document.getElementById("btn-settings-cancel");
  const btnSettingsSave = document.getElementById("btn-settings-save");

  const idleMusicRow = document.getElementById("idle-music-row");
  const interstitialMusicRow = document.getElementById("interstitial-music-row");

  const presetBtns = Array.from(document.querySelectorAll(".preset-btn"));
  const workModeRow = document.getElementById("work-mode-row");
  const offlineToggle = document.getElementById("offline-toggle");
  const intentInput = document.getElementById("intent-input");
  const musicToggle = document.getElementById("music-toggle");
  const musicToggleLabel = document.getElementById("music-toggle-label");
  const btnStart = document.getElementById("btn-start");

  const btnEatIdle = document.getElementById("btn-eat-idle");
  const btnEatActive = document.getElementById("btn-eat-active");
  const btnEatPause = document.getElementById("btn-eat-pause");

  const activeTimer = document.getElementById("active-timer");
  const activeIntent = document.getElementById("active-intent");
  const activeProgressTrack = document.getElementById("active-progress-track");
  const progressFill = document.getElementById("progress-fill");
  const activeControls = document.getElementById("active-controls");
  const btnCancelBlock = document.getElementById("btn-cancel-block");
  const stillThereBox = document.getElementById("still-there-box");
  const stillThereTimer = document.getElementById("still-there-timer");
  const stillThereCopy = document.getElementById("still-there-copy");
  const stillThereFill = document.getElementById("still-there-fill");
  const btnMusicToggleLive = document.getElementById("btn-music-toggle-live");

  const summaryDuration = document.getElementById("summary-duration");
  const summaryHint = document.getElementById("summary-hint");
  const interstitialNote = document.getElementById("interstitial-note");
  const interstitialPauseIntent = document.getElementById("interstitial-pause-intent");
  const interstitialPauseFields = document.getElementById("interstitial-pause-fields");
  const interstitialLunchActions = document.getElementById("interstitial-lunch-actions");
  const pauseCutMusicToggle = document.getElementById("pause-cut-music-toggle");

  const pauseTimer = document.getElementById("pause-timer");
  const pauseIntentDisplay = document.getElementById("pause-intent-display");
  const btnPauseMusicToggle = document.getElementById("btn-pause-music-toggle");

  const awaySummaryText = document.getElementById("away-summary-text");
  const awayNote = document.getElementById("away-note");

  const pillBunnySlot = document.getElementById("pill-bunny-slot");
  const pillBurrowImg = document.getElementById("pill-burrow-img");
  const cardView = document.getElementById("card-view");
  const cardBunnyBtn = document.getElementById("card-bunny-btn");
  const cardBunnySlot = document.getElementById("card-bunny-slot");
  const cardBurrowSlot = document.getElementById("card-burrow-slot");
  const btnOpenMusic = document.getElementById("btn-open-music");
  const btnOpenMusicInter = document.getElementById("btn-open-music-inter");
  const musicWarmupHint = document.getElementById("music-warmup-hint");
  const pillBunny = window.BreakGuardianBunny.mount(pillBunnySlot);
  const cardBunny = window.BreakGuardianBunny.mount(cardBunnySlot);

  let hoverCloseTimer = null;
  let drinkRenderTimer = null;
  let happyRenderTimer = null;
  let warmupHintTimer = null;
  let copyAiTimer = null;
  let sessionPersistReady = false;
  let lastSavedSessionJson = "";
  let inputPersistTimer = null;
  let lastCompanionSyncKey = "";

  const state = {
    language: "en",
    phase: "sleep", // sleep | focus | free | stretch | overtime | interstitial | pause | away | lunch
    idleChoiceMode: "focus", // focus | free | pause
    workMode: "screen", // screen | offline
    expanded: false,
    hovering: false,
    companionOut: false,
    companionOutBeforeFree: null,
    lastLocalCompanionAt: 0,
    drinkingUntil: 0,
    drinkSeq: 0,
    happyUntil: 0,
    lastLocalWaterAt: 0,
    lastDrinkTimestampMs: 0,
    lastLocalMusicAt: 0,
    lastLocalLunchAt: 0,

    selectedMinutes: 50,
    musicEnabled: true,
    musicPlaying: false,
    musicAppBundleId: "",
    musicAppName: "Music",
    hasMusicApp: true,
    installedMusicApps: [],
    dailyLogFormat: "none",
    obsidianDailyDir: "",
    eventLogPath: "~/.break-guardian/events.log",
    inMeeting: false,
    waterCount: 0,
    screenCount: 1,
    screenIndex: 1,
    screenLabel: "Main",
    hasNotch: false,
    notchWidth: 0,
    notchHeight: 0,
    updateStatus: {
      currentVersion: "2.8.2",
      latestVersion: "2.8.2",
      updateAvailable: false,
      state: "idle",
      message: ""
    },
    lunchAvailable: false,
    lunchDoneToday: false,
    pinnedByRecovery: false,

    settingsOpen: false,
    isSetupMode: false,
    setupHandled: false,
    savedLanguage: "en",
    settingsDraft: {
      language: "en",
      musicAppBundleId: "",
      musicAppName: "",
      dailyLogFormat: "none",
      obsidianDailyDir: ""
    },

    stillThereActive: false,
    stillThereIdleMinutes: 5,
    stillThereTotalSeconds: 60,
    stillThereRemainingSeconds: 60,
    stillTherePromptStartMs: 0,
    stillThereExpiredSent: false,
    craftModeForBlock: false,

    blockStartMs: 0,
    targetSeconds: 3000,
    elapsedSeconds: 0,
    focusSecondsSinceBreak: 0,
    sleepEnteredAtMs: 0,
    preSignalMinutes: 5,
    stretchSignaled: false,
    landingSignaled: false,
    completedMinutes: 0,
    completedSeconds: 0,
    completedFromFree: false,
    pendingLunchFromFocus: false,

    freeIdleSeconds: 0,
    freeSleepIdleSeconds: 300,
    freeActiveStreakSeconds: 0,
    foxSinceWaterSeconds: 0,
    foxWaterPromptActive: false,
    foxWaterPromptSeconds: 0,
    lastFreeTickMs: 0,
    lastFreeStartAt: 0,

    awayWorkedMinutes: 0,
    awayDurationMinutes: 5,
    awayFrozenElapsed: 0,

    pauseStartMs: 0,
    pauseElapsedSeconds: 0,
    pauseIntent: "",
    pauseMilestoneNotified: false
  };

  function sendToHost(payload) {
    if (isNative) {
      window.webkit.messageHandlers.guardian.postMessage(payload);
    }
  }

  function isAnyInputFocused() {
    const active = document.activeElement;
    return active && (active.tagName === "INPUT" || active.tagName === "TEXTAREA" || active.tagName === "SELECT");
  }

  function isPinnedOpen() {
    return state.pinnedByRecovery || state.stillThereActive || state.settingsOpen;
  }

  function clearStillThereState() {
    state.stillThereActive = false;
    state.stillThereExpiredSent = false;
  }

  const nookWrapper = document.getElementById("nook-wrapper");
  const DEFAULT_NOOK_SVG_PATH = "M 12,0 L 244,0 C 235.6,0 230,5.6 230,14 C 230,22 224.5,27 216,27 L 40,27 C 31.5,27 26,22 26,14 C 26,5.6 20.4,0 12,0 Z";
  let lastSentSizeKey = "";

  function applyNotchVars() {
    nookWrapper.classList.toggle("has-notch", state.hasNotch);
    if (state.hasNotch) {
      const notchW = Math.max(120, Math.round(state.notchWidth || 179));
      const notchH = Math.max(24, Math.round(state.notchHeight || 32));
      const wrapH = Math.max(40, notchH + 8);
      nookWrapper.style.setProperty("--notch-width", `${notchW}px`);
      nookWrapper.style.setProperty("--notch-height", `${notchH}px`);
      nookWrapper.style.setProperty("--notch-wrapper-height", `${wrapH}px`);
      return { notchW, notchH, wrapH };
    }
    nookWrapper.style.setProperty("--notch-width", "0px");
    nookWrapper.style.setProperty("--notch-height", "0px");
    nookWrapper.style.setProperty("--notch-wrapper-height", "40px");
    return { notchW: 0, notchH: 0, wrapH: 40 };
  }

  function syncWindowSize() {
    const { notchW, notchH, wrapH } = applyNotchVars();
    if (!state.expanded) {
      if (state.hasNotch) {
        const leftWing = 32;
        const rightWing = 52;
        const innerW = leftWing + notchW + rightWing;
        const totalW = 26 + innerW + 26;
        const totalH = wrapH;
        const xL = 26;
        const xR = 26 + innerW;
        const midY = Math.round(notchH * 0.5);
        const pathD = `M 12,0 L ${xR + 14},0 C ${xR + 5.6},0 ${xR},5.6 ${xR},${midY} C ${xR},${notchH - 4} ${xR - 4},${notchH} ${xR - 10},${notchH} L ${xL + 10},${notchH} C ${xL + 4},${notchH} ${xL},${notchH - 4} ${xL},${midY} C ${xL},5.6 ${xL - 5.6},0 12,0 Z`;
        nookWrapper.style.width = `${totalW}px`;
        nookWrapper.style.height = `${totalH}px`;
        root.style.width = `${innerW}px`;
        if (nookLiquidSvg) {
          nookLiquidSvg.setAttribute("width", String(totalW));
          nookLiquidSvg.setAttribute("height", String(totalH));
          nookLiquidSvg.setAttribute("viewBox", `0 0 ${totalW} ${totalH}`);
        }
        if (nookLiquidPath) {
          nookLiquidPath.setAttribute("d", pathD);
        }
        const anchorX = 26 + leftWing + notchW * 0.5;
        const key = `${totalW}|${totalH}|0|${anchorX}`;
        if (key === lastSentSizeKey) return;
        lastSentSizeKey = key;
        sendToHost({ type: "resize", width: totalW, height: totalH, expanded: false, anchorX });
        return;
      }

      nookWrapper.style.width = "";
      nookWrapper.style.height = "";
      root.style.width = "";
      if (nookLiquidSvg) {
        nookLiquidSvg.setAttribute("width", "256");
        nookLiquidSvg.setAttribute("height", "40");
        nookLiquidSvg.setAttribute("viewBox", "0 0 256 40");
      }
      if (nookLiquidPath) {
        nookLiquidPath.setAttribute("d", DEFAULT_NOOK_SVG_PATH);
      }
      const key = "256|40|0";
      if (key === lastSentSizeKey) return;
      lastSentSizeKey = key;
      sendToHost({ type: "resize", width: 256, height: 40, expanded: false });
      return;
    }

    nookWrapper.style.width = "";
    nookWrapper.style.height = "";
    root.style.width = "";
    const measureAndSend = () => {
      const h = Math.ceil(root.getBoundingClientRect().height) + 4;
      const finalH = Math.max(200, h);
      const anchorPart = state.hasNotch ? "|180" : "";
      const key = `360|${finalH}|1${anchorPart}`;
      if (key === lastSentSizeKey) return;
      lastSentSizeKey = key;
      const msg = { type: "resize", width: 360, height: finalH, expanded: true };
      if (state.hasNotch) msg.anchorX = 180;
      sendToHost(msg);
    };
    // Measure synchronously after layout reflow so panel expands cleanly with zero rAF stall
    measureAndSend();
  }

  function formatMMSS(sec) {
    const abs = Math.max(0, Math.floor(sec));
    const m = Math.floor(abs / 60);
    const s = abs % 60;
    return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
  }

  function formatElapsedTimer(sec) {
    const abs = Math.max(0, Math.floor(sec));
    if (abs < 3600) return formatMMSS(abs);
    const h = Math.floor(abs / 3600);
    const m = Math.floor((abs % 3600) / 60);
    const s = abs % 60;
    return `${h}:${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
  }

  function formatElapsedPill(sec) {
    const abs = Math.max(0, Math.floor(sec));
    if (abs < 3600) return formatMMSS(abs);
    const h = Math.floor(abs / 3600);
    const m = Math.floor((abs % 3600) / 60);
    return `${h}h${String(m).padStart(2, "0")}`;
  }

  function isLunchWindowNow() {
    const now = new Date();
    const mins = now.getHours() * 60 + now.getMinutes();
    return mins >= 11 * 60 + 30 && mins < 14 * 60 && !state.lunchDoneToday;
  }

  const TIRED_THRESHOLD_SECONDS = 90 * 60;
  const FOX_TIRED_THRESHOLD_SECONDS = 115 * 60;
  const FOX_WATER_INTERVAL_SECONDS = 50 * 60;
  const FOX_WATER_TIMEOUT_SECONDS = 10 * 60;
  const FOX_DRINK_MS = 2700;
  const BUNNY_DRINK_MS = 4800;
  const REST_RESET_SECONDS = 180;
  const FREE_AUTO_SLEEP_SECONDS = 60 * 60;

  function computeVisualState() {
    if (state.inMeeting && ["focus", "free", "stretch", "overtime"].includes(state.phase)) {
      return "meeting";
    }
    if (state.phase === "pause" && state.pauseElapsedSeconds >= 180) {
      return "pause_ready";
    }
    return state.phase;
  }

  function currentCompanionSpecies() {
    return state.phase === "free" ? "fox" : "bunny";
  }

  function currentFoxMood() {
    const now = Date.now();
    if (now < state.drinkingUntil) return "drinking";
    if (state.inMeeting) return "meeting";
    if (!state.craftModeForBlock && state.freeIdleSeconds >= state.freeSleepIdleSeconds) {
      return "sleep";
    }
    if (state.foxWaterPromptActive) return "water";
    if (state.freeActiveStreakSeconds >= FOX_TIRED_THRESHOLD_SECONDS) return "tired";
    if (state.freeActiveStreakSeconds >= TIRED_THRESHOLD_SECONDS) return "impatient";
    return "chill";
  }

  function currentBunnyMood({ ignoreHover = false } = {}) {
    const now = Date.now();
    if (now < state.drinkingUntil) return "drink";
    if (now < state.happyUntil) return "happy";
    if (!ignoreHover && state.hovering) return "listening";
    if (state.inMeeting && ["focus", "free", "stretch", "overtime"].includes(state.phase)) return "meeting";
    if (state.phase === "sleep") return "sleep";
    if (state.phase === "interstitial") return state.pendingLunchFromFocus ? "lunch" : "happy";
    if (state.phase === "pause") {
      return state.pauseElapsedSeconds >= 180 ? "pause_ready" : "pause";
    }
    if (state.phase === "free") {
      const isTired = state.freeActiveStreakSeconds >= TIRED_THRESHOLD_SECONDS;
      return isTired ? "free_tired" : "free";
    }
    if (state.phase === "focus" || state.phase === "overtime") {
      const isTired = (state.focusSecondsSinceBreak + state.elapsedSeconds) >= TIRED_THRESHOLD_SECONDS;
      if (!isTired) return state.phase;
      return state.phase === "overtime" ? "overtime_tired" : "tired";
    }
    return state.phase; // stretch | away | lunch
  }

  function currentCompanionMood() {
    return state.phase === "free" ? currentFoxMood() : currentBunnyMood({ ignoreHover: true });
  }

  const i18n = window.BreakGuardianI18N;
  function tr(key, vars) {
    return i18n ? i18n.t(state.language, key, vars) : key;
  }

  function populateMusicOptions(selectedBundleId) {
    if (!setMusicSelect || typeof setMusicSelect.replaceChildren !== "function") return;
    const opts = [];
    const noneOpt = document.createElement("option");
    noneOpt.value = "";
    noneOpt.textContent = tr("settingsMusicNone");
    opts.push(noneOpt);

    (state.installedMusicApps || []).forEach((item) => {
      if (!item || !item.bundleId) return;
      const opt = document.createElement("option");
      opt.value = item.bundleId;
      opt.textContent = item.name || item.bundleId;
      opts.push(opt);
    });
    setMusicSelect.replaceChildren(...opts);
    setMusicSelect.value = selectedBundleId || "";
  }

  function hasSettingsChanges() {
    if (state.isSetupMode) return true;
    const curLang = state.savedLanguage || "en";
    const curMusic = state.hasMusicApp ? (state.musicAppBundleId || "").trim() : "";
    const curFmt = state.dailyLogFormat || "none";
    const curDir = curFmt === "none" ? "" : (state.obsidianDailyDir || "").trim();

    const draftLang = state.settingsDraft.language || "en";
    const draftMusic = (state.settingsDraft.musicAppBundleId || "").trim();
    const draftFmt = state.settingsDraft.dailyLogFormat || "none";
    const draftDir = draftFmt === "none" ? "" : (state.settingsDraft.obsidianDailyDir || "").trim();

    return draftLang !== curLang || draftMusic !== curMusic || draftFmt !== curFmt || draftDir !== curDir;
  }

  function openSettings({ setupMode = false } = {}) {
    state.savedLanguage = state.language;
    state.settingsDraft = {
      language: state.language,
      musicAppBundleId: state.hasMusicApp ? state.musicAppBundleId : "",
      musicAppName: state.hasMusicApp ? state.musicAppName : "",
      dailyLogFormat: state.dailyLogFormat || "none",
      obsidianDailyDir: state.obsidianDailyDir || ""
    };
    state.isSetupMode = Boolean(setupMode);
    state.settingsOpen = true;
    state.expanded = true;
    populateMusicOptions(state.settingsDraft.musicAppBundleId);
    if (setLogFormat) setLogFormat.value = state.settingsDraft.dailyLogFormat;
    if (setLogDirInput) setLogDirInput.value = state.settingsDraft.obsidianDailyDir;
    if (setLogError) setLogError.classList.add("is-hidden");
    render();
  }

  function closeSettingsDiscard() {
    if (!state.settingsOpen) return;
    if (state.isSetupMode) {
      state.setupHandled = true;
      state.language = state.settingsDraft.language;
      syncLanguageUI(true);
      sendToHost({ type: "dismissSetup", language: state.language });
      state.settingsOpen = false;
      state.isSetupMode = false;
      render();
      return;
    }
    if (state.language !== state.savedLanguage) {
      state.language = state.savedLanguage;
      syncLanguageUI(true);
    }
    state.settingsOpen = false;
    render();
  }

  function applyIdleModeCopy() {
    if (state.idleChoiceMode === "pause") {
      intentInput.placeholder = tr("pauseIntentPlaceholder");
      musicToggleLabel.textContent = tr("cutMusic");
      btnStart.textContent = tr("startPauseBtn");
    } else if (state.idleChoiceMode === "free") {
      intentInput.placeholder = tr("freeIntentPlaceholder");
      musicToggleLabel.textContent = tr("musicWithBlock");
      btnStart.textContent = tr("startFreeBtn");
    } else {
      intentInput.placeholder = tr("focusIntentPlaceholder");
      musicToggleLabel.textContent = tr("musicWithBlock");
      btnStart.textContent = tr("startBlockBtn");
    }
  }

  function syncLanguageUI(forceStatic = false) {
    if (i18n && forceStatic) {
      i18n.applyStatic(state.language);
    }
    applyIdleModeCopy();
  }

  function resetIdleToFocusMode() {
    state.idleChoiceMode = "focus";
    state.workMode = "screen";
    presetBtns.forEach((b) => {
      b.classList.toggle("is-selected", b.getAttribute("data-mode") === "focus" && b.getAttribute("data-minutes") === "50");
    });
    if (offlineToggle) offlineToggle.checked = false;
    if (workModeRow) workModeRow.classList.remove("is-hidden");
    state.selectedMinutes = 50;
    musicToggle.checked = state.musicEnabled;
    btnStart.classList.remove("primary-pause-cta");
    btnStart.classList.remove("primary-free-cta");
    applyIdleModeCopy();
  }

  function render() {
    nookWrapper.classList.toggle("is-collapsed-mode", !state.expanded);
    root.classList.toggle("is-collapsed", !state.expanded);
    root.classList.toggle("is-expanded", state.expanded);
    pillView.setAttribute("aria-expanded", String(state.expanded));
    cardView.setAttribute("aria-hidden", String(!state.expanded));

    const visualState = computeVisualState();
    root.setAttribute("data-state", visualState);

    const mood = currentBunnyMood();
    window.BreakGuardianBunny.setMood(pillBunny, mood);
    window.BreakGuardianBunny.setMood(cardBunny, mood);

    const isFree = state.phase === "free";
    const showBurrow = state.companionOut || isFree;
    pillBunnySlot.classList.toggle("is-hidden", showBurrow);
    pillBurrowImg.classList.toggle("is-hidden", !showBurrow);
    cardBunnySlot.classList.toggle("is-hidden", showBurrow);
    cardBurrowSlot.classList.toggle("is-hidden", !showBurrow);
    cardBunnyBtn.classList.toggle("is-burrow", state.companionOut);
    const bunnyBtnLabel = isFree
      ? (state.companionOut ? tr("foxHideTitle") : tr("foxShowTitle"))
      : (state.companionOut ? tr("bunnyRecallTitle") : tr("bunnyPopOutTitle"));
    cardBunnyBtn.setAttribute("title", bunnyBtnLabel);
    cardBunnyBtn.setAttribute("aria-label", bunnyBtnLabel);

    btnSwitchScreen.classList.toggle("is-hidden", state.screenCount <= 1);
    screenCountChip.textContent = `${state.screenIndex}/${Math.max(1, state.screenCount)}`;
    btnSwitchScreen.setAttribute("title", `${tr("switchScreenTitle")} · ${state.screenLabel}`);
    btnSettings.classList.toggle("is-active", state.settingsOpen);
    const hasUpdate = Boolean(state.updateStatus && state.updateStatus.updateAvailable);
    gearUpdateDot.classList.toggle("is-hidden", !hasUpdate);
    if (btnFooterUpdate) {
      const showFooterUpdate = hasUpdate && !state.settingsOpen;
      btnFooterUpdate.classList.toggle("is-hidden", !showFooterUpdate);
      if (showFooterUpdate && footerUpdateLabel) {
        const latVer = state.updateStatus.latestVersion || state.updateStatus.currentVersion || "2.8.2";
        footerUpdateLabel.textContent = tr("footerUpdatePill", { ver: latVer });
      }
    }

    const musicLabel = `${state.musicAppName} ↗`;
    const musicTitle = tr("musicOpenTitle", { app: state.musicAppName });
    idleMusicRow.classList.toggle("is-hidden", !state.hasMusicApp);
    interstitialMusicRow.classList.toggle("is-hidden", !state.hasMusicApp);
    btnMusicToggleLive.classList.toggle("is-hidden", !state.hasMusicApp);
    btnPauseMusicToggle.classList.toggle("is-hidden", !state.hasMusicApp);
    btnOpenMusic.textContent = musicLabel;
    btnOpenMusic.setAttribute("title", musicTitle);
    btnOpenMusic.classList.toggle("is-hidden", !state.hasMusicApp);
    btnOpenMusicInter.textContent = musicLabel;
    btnOpenMusicInter.setAttribute("title", musicTitle);
    btnOpenMusicInter.classList.toggle("is-hidden", !state.hasMusicApp);

    pillWaterCount.textContent = state.waterCount;
    cardWaterBadge.textContent = state.waterCount;

    // Collapsed pill text (keep timer visible even when mic is active, zero emojis)
    if (state.phase === "sleep") {
      pillText.textContent = state.hovering ? tr("pillWake") : tr("pillSleep");
    } else if (state.phase === "lunch") {
      pillText.textContent = tr("pillLunch");
    } else if (state.phase === "away") {
      pillText.textContent = tr("pillAway", { min: state.awayWorkedMinutes });
    } else if (state.phase === "interstitial") {
      pillText.textContent = state.pendingLunchFromFocus ? tr("pillInterstitialLunch") : tr("pillInterstitial");
    } else if (state.phase === "pause") {
      const suffix = state.pauseElapsedSeconds >= 180 ? " ✓" : "";
      if (state.hasNotch) {
        pillText.textContent = `${formatMMSS(state.pauseElapsedSeconds)}${suffix}`;
      } else {
        pillText.textContent = tr("pillPause", { mmss: formatMMSS(state.pauseElapsedSeconds), suffix });
      }
    } else if (state.phase === "free") {
      const elapsedPill = formatElapsedPill(state.elapsedSeconds);
      if (state.hasNotch) {
        pillText.textContent = elapsedPill;
      } else {
        pillText.textContent = state.inMeeting ? `${tr("pillMicPrefix")}${elapsedPill}` : elapsedPill;
      }
    } else if (state.phase === "overtime") {
      const overMin = Math.max(1, Math.floor((state.elapsedSeconds - state.targetSeconds) / 60));
      if (state.hasNotch) {
        pillText.textContent = state.stillThereActive
          ? `${state.stillThereRemainingSeconds}s`
          : `+${overMin}m`;
      } else {
        pillText.textContent = state.stillThereActive
          ? tr("pillStillThere", { sec: state.stillThereRemainingSeconds })
          : `${state.inMeeting ? tr("pillMicPrefix") : ""}+${overMin}m`;
      }
    } else {
      const rem = Math.max(0, state.targetSeconds - state.elapsedSeconds);
      if (state.hasNotch) {
        pillText.textContent = state.stillThereActive
          ? `${state.stillThereRemainingSeconds}s`
          : formatMMSS(rem);
      } else {
        pillText.textContent = state.stillThereActive
          ? tr("pillStillThere", { sec: state.stillThereRemainingSeconds })
          : (state.inMeeting ? `${tr("pillMicPrefix")}${formatMMSS(rem)}` : formatMMSS(rem));
      }
    }

    // Expanded panels
    const inActiveBlock = !state.settingsOpen && ["focus", "free", "stretch", "overtime"].includes(state.phase);
    panelIdle.classList.toggle("is-hidden", state.settingsOpen || state.phase !== "sleep");
    panelActive.classList.toggle("is-hidden", !inActiveBlock);
    activeControls.classList.toggle("is-hidden", !inActiveBlock || state.stillThereActive);
    stillThereBox.classList.toggle("is-hidden", !inActiveBlock || !state.stillThereActive);
    panelInterstitial.classList.toggle("is-hidden", state.settingsOpen || state.phase !== "interstitial");
    panelPause.classList.toggle("is-hidden", state.settingsOpen || state.phase !== "pause");
    panelAway.classList.toggle("is-hidden", state.settingsOpen || state.phase !== "away");
    panelLunch.classList.toggle("is-hidden", state.settingsOpen || state.phase !== "lunch");
    panelSettings.classList.toggle("is-hidden", !state.settingsOpen);

    interstitialPauseFields.classList.toggle("is-hidden", state.pendingLunchFromFocus);
    interstitialLunchActions.classList.toggle("is-hidden", !state.pendingLunchFromFocus);

    // Eat button availability (11:30 - 14:00 unless already eaten)
    const showEat = !state.settingsOpen && (state.lunchAvailable || isLunchWindowNow());
    btnEatIdle.classList.toggle("is-hidden", !showEat);
    btnEatActive.classList.toggle("is-hidden", !showEat || state.stillThereActive);
    btnEatPause.classList.toggle("is-hidden", !showEat);

    // Header copy (real product info only, zero emojis)
    if (state.settingsOpen) {
      cardStateBadge.textContent = state.isSetupMode ? tr("badgeWelcome") : tr("badgeSettings");
      cardSubtitle.textContent = state.isSetupMode ? tr("subWelcome") : tr("subSettings");
      setLangEn.classList.toggle("is-selected", state.settingsDraft.language === "en");
      setLangFr.classList.toggle("is-selected", state.settingsDraft.language === "fr");
      const showDir = state.settingsDraft.dailyLogFormat !== "none";
      setLogDirRow.classList.toggle("is-hidden", !showDir);
      setEventLogHint.textContent = state.eventLogPath || "~/.break-guardian/events.log";
      btnSettingsCancel.textContent = state.isSetupMode ? tr("settingsSkipBtn") : tr("cancelBtn");
      btnSettingsSave.textContent = state.isSetupMode ? tr("settingsSaveStartBtn") : tr("settingsSaveBtn");
      const canSave = hasSettingsChanges();
      btnSettingsSave.disabled = !canSave;
      btnSettingsSave.classList.toggle("is-disabled", !canSave);

      settingsUpdateRow.classList.toggle("is-hidden", state.isSetupMode);
      const upd = state.updateStatus || {};
      const curVer = upd.currentVersion || "2.8.2";
      const latVer = upd.latestVersion || curVer;
      if (upd.state === "installing") {
        setUpdateStatus.textContent = tr("updateAvailableText", { ver: latVer, cur: curVer });
        btnUpdateAction.textContent = tr("updateInstallingBtn");
        btnUpdateAction.disabled = true;
        btnUpdateAction.classList.remove("is-highlight");
      } else if (upd.state === "checking") {
        setUpdateStatus.textContent = `v${curVer}`;
        btnUpdateAction.textContent = tr("updateCheckingBtn");
        btnUpdateAction.disabled = true;
        btnUpdateAction.classList.remove("is-highlight");
      } else if (upd.updateAvailable) {
        setUpdateStatus.textContent = tr("updateAvailableText", { ver: latVer, cur: curVer });
        btnUpdateAction.textContent = tr("updateInstallBtn", { ver: latVer });
        btnUpdateAction.disabled = false;
        btnUpdateAction.classList.add("is-highlight");
      } else if (upd.state === "up_to_date") {
        setUpdateStatus.textContent = tr("updateUpToDate", { ver: curVer });
        btnUpdateAction.textContent = tr("updateCheckBtn");
        btnUpdateAction.disabled = false;
        btnUpdateAction.classList.remove("is-highlight");
      } else if (upd.state === "error") {
        setUpdateStatus.textContent = tr("updateErrorText", { cur: curVer });
        btnUpdateAction.textContent = tr("updateCheckBtn");
        btnUpdateAction.disabled = false;
        btnUpdateAction.classList.remove("is-highlight");
      } else {
        setUpdateStatus.textContent = `v${curVer}`;
        btnUpdateAction.textContent = tr("updateCheckBtn");
        btnUpdateAction.disabled = false;
        btnUpdateAction.classList.remove("is-highlight");
      }
    } else if (state.phase === "sleep") {
      applyIdleModeCopy();
      if (workModeRow) {
        workModeRow.classList.toggle("is-hidden", state.idleChoiceMode === "pause");
      }
      if (state.idleChoiceMode === "pause") {
        cardStateBadge.textContent = tr("badgeSleepPause");
        cardSubtitle.textContent = tr("subSleep");
      } else if (state.idleChoiceMode === "free") {
        cardStateBadge.textContent = tr("badgeSleepFree");
        cardSubtitle.textContent = tr("subSleepFree");
      } else {
        cardStateBadge.textContent = tr("badgeSleep");
        cardSubtitle.textContent = tr("subSleep");
      }
    } else if (inActiveBlock && state.stillThereActive) {
      cardStateBadge.textContent = tr("badgeStillThere");
      cardSubtitle.textContent = tr("subStillThere", { sec: state.stillThereRemainingSeconds });
    } else if (state.phase === "free") {
      const foxMood = currentFoxMood();
      cardStateBadge.textContent = state.inMeeting
        ? tr("badgeFreeMic")
        : (state.craftModeForBlock ? tr("badgeFreeCraft") : tr("badgeFree"));
      if (foxMood === "sleep") {
        cardSubtitle.textContent = tr("subFreeSleep");
      } else if (foxMood === "water") {
        cardSubtitle.textContent = tr("subFreeWater");
      } else if (foxMood === "tired") {
        cardSubtitle.textContent = tr("subFreeTired");
      } else if (foxMood === "impatient") {
        cardSubtitle.textContent = tr("subFreeImpatient");
      } else {
        cardSubtitle.textContent = tr("subSleepFree");
      }
    } else if (state.phase === "focus") {
      cardStateBadge.textContent = state.inMeeting
        ? tr("badgeFocusMic")
        : (state.craftModeForBlock ? tr("badgeFocusCraft") : tr("badgeFocus"));
      cardSubtitle.textContent = intentInput.value.trim() || `${Math.round(state.targetSeconds / 60)} min`;
    } else if (state.phase === "stretch") {
      cardStateBadge.textContent = tr("badgeStretch");
      cardSubtitle.textContent = tr("subStretch");
    } else if (state.phase === "overtime") {
      const overSec = Math.max(0, state.elapsedSeconds - state.targetSeconds);
      cardStateBadge.textContent = tr("badgeOvertime");
      cardSubtitle.textContent = tr("subOvertime", { mmss: formatMMSS(overSec) });
    } else if (state.phase === "interstitial") {
      cardStateBadge.textContent = state.pendingLunchFromFocus ? tr("badgeInterLunch") : tr("badgeInter");
      cardSubtitle.textContent = state.pendingLunchFromFocus ? tr("subInterLunch") : tr("subInter");
    } else if (state.phase === "pause") {
      if (state.pauseElapsedSeconds >= 180) {
        cardStateBadge.textContent = tr("badgePauseReady");
        cardSubtitle.textContent = state.pauseIntent || tr("subPauseReady");
      } else {
        cardStateBadge.textContent = tr("badgePause");
        cardSubtitle.textContent = state.pauseIntent || tr("subPause");
      }
    } else if (state.phase === "away") {
      cardStateBadge.textContent = tr("badgeAway");
      cardSubtitle.textContent = tr("subAway", { min: state.awayDurationMinutes });
    } else if (state.phase === "lunch") {
      cardStateBadge.textContent = tr("badgeLunch");
      cardSubtitle.textContent = tr("subLunch");
    }

    // Active Focus / Free timer
    if (["focus", "free", "stretch", "overtime"].includes(state.phase)) {
      if (state.phase === "free") {
        activeTimer.textContent = formatElapsedTimer(state.elapsedSeconds);
        activeIntent.textContent = intentInput.value.trim() || tr("freeSessionFallback");
        if (activeProgressTrack) activeProgressTrack.classList.add("is-hidden");
        if (btnCancelBlock) {
          btnCancelBlock.textContent = tr("pauseSleepBtn");
          btnCancelBlock.setAttribute("title", tr("freeSleepTitle"));
        }
      } else {
        if (activeProgressTrack) activeProgressTrack.classList.remove("is-hidden");
        if (btnCancelBlock) {
          btnCancelBlock.textContent = tr("cancelBtn");
          btnCancelBlock.setAttribute("title", tr("cancelTitle"));
        }
        if (state.phase === "overtime") {
          const overSec = Math.max(0, state.elapsedSeconds - state.targetSeconds);
          activeTimer.textContent = `+${formatMMSS(overSec)}`;
        } else {
          activeTimer.textContent = formatMMSS(Math.max(0, state.targetSeconds - state.elapsedSeconds));
        }
        activeIntent.textContent = intentInput.value.trim() || tr("sessionFallback", { min: Math.round(state.targetSeconds / 60) });
        const pct = Math.min(100, (state.elapsedSeconds / Math.max(1, state.targetSeconds)) * 100);
        progressFill.style.width = `${pct}%`;
      }
      btnMusicToggleLive.textContent = state.musicPlaying ? tr("musicQuickLabel") : tr("musicPlayLabel");

      if (state.stillThereActive) {
        stillThereTimer.textContent = formatMMSS(state.stillThereRemainingSeconds);
        stillThereCopy.textContent = tr("stillThereCopy", { min: state.stillThereIdleMinutes });
        const stPct = Math.max(0, Math.min(100, (state.stillThereRemainingSeconds / Math.max(1, state.stillThereTotalSeconds)) * 100));
        stillThereFill.style.width = `${stPct}%`;
      }
    }

    // Active Pause timer
    if (state.phase === "pause") {
      pauseTimer.textContent = formatMMSS(state.pauseElapsedSeconds);
      pauseIntentDisplay.textContent = state.pauseIntent || tr("pauseFreeFallback");
      btnPauseMusicToggle.textContent = state.musicPlaying ? tr("musicQuickLabel") : tr("musicPlayLabel");
    }

    if (state.companionOut) {
      const species = currentCompanionSpecies();
      const companionMood = currentCompanionMood();
      const timerLabel = pillText.textContent;
      const syncKey = `${species}|${companionMood}|${visualState}|${timerLabel}|${state.drinkSeq}`;
      if (syncKey !== lastCompanionSyncKey) {
        lastCompanionSyncKey = syncKey;
        sendToHost({
          type: "companionSync",
          species,
          mood: companionMood,
          phase: visualState,
          timer: timerLabel,
          drinkSeq: state.drinkSeq
        });
      }
    } else {
      lastCompanionSyncKey = "";
    }
    syncWindowSize();
    persistSessionState();
  }

  function buildSessionSnapshot() {
    return {
      phase: state.phase,
      intent: intentInput ? intentInput.value : "",
      interstitialNote: interstitialNote ? interstitialNote.value : "",
      interstitialPauseIntent: interstitialPauseIntent ? interstitialPauseIntent.value : "",
      awayNote: awayNote ? awayNote.value : "",
      blockStartMs: state.blockStartMs,
      targetSeconds: state.targetSeconds,
      craftModeForBlock: Boolean(state.craftModeForBlock),
      musicEnabled: Boolean(state.musicEnabled),
      stretchSignaled: Boolean(state.stretchSignaled),
      landingSignaled: Boolean(state.landingSignaled),
      completedMinutes: state.completedMinutes,
      completedSeconds: state.completedSeconds,
      completedFromFree: Boolean(state.completedFromFree),
      pendingLunchFromFocus: Boolean(state.pendingLunchFromFocus),
      focusSecondsSinceBreak: state.focusSecondsSinceBreak,
      sleepEnteredAtMs: state.sleepEnteredAtMs,
      pauseStartMs: state.pauseStartMs,
      pauseIntent: state.pauseIntent,
      pauseMilestoneNotified: Boolean(state.pauseMilestoneNotified),
      awayWorkedMinutes: state.awayWorkedMinutes,
      awayDurationMinutes: state.awayDurationMinutes,
      awayFrozenElapsed: state.awayFrozenElapsed,
      companionOut: Boolean(state.companionOut),
      companionOutBeforeFree: state.companionOutBeforeFree === null ? null : Boolean(state.companionOutBeforeFree),
      freeActiveStreakSeconds: state.freeActiveStreakSeconds,
      foxSinceWaterSeconds: state.foxSinceWaterSeconds,
      foxWaterPromptActive: Boolean(state.foxWaterPromptActive),
      foxWaterPromptSeconds: state.foxWaterPromptSeconds,
      lunchDoneToday: Boolean(state.lunchDoneToday)
    };
  }

  function persistSessionState() {
    if (!sessionPersistReady) return;
    const snap = buildSessionSnapshot();
    const json = JSON.stringify(snap);
    if (json === lastSavedSessionJson) return;
    lastSavedSessionJson = json;
    sendToHost({ type: "saveSessionState", state: snap });
  }

  function scheduleInputPersist() {
    clearTimeout(inputPersistTimer);
    inputPersistTimer = setTimeout(persistSessionState, 250);
  }

  [intentInput, interstitialNote, interstitialPauseIntent, awayNote].forEach((el) => {
    if (el) el.addEventListener("input", scheduleInputPersist);
  });

  function setExpanded(next) {
    state.expanded = next;
    render();
  }

  function triggerDrink() {
    const now = Date.now();
    state.waterCount += 1;
    state.drinkSeq += 1;
    state.lastLocalWaterAt = now;
    state.lastDrinkTimestampMs = now;
    state.foxWaterPromptActive = false;
    state.foxWaterPromptSeconds = 0;
    state.foxSinceWaterSeconds = 0;
    const durationMs = state.phase === "free" ? FOX_DRINK_MS : BUNNY_DRINK_MS;
    state.drinkingUntil = now + durationMs;
    sendToHost({ type: "drink", count: state.waterCount });
    render();
    clearTimeout(drinkRenderTimer);
    drinkRenderTimer = setTimeout(() => {
      if (Date.now() >= state.drinkingUntil) {
        state.drinkingUntil = 0;
      }
      render();
    }, durationMs + 50);
  }

  function restoreCompanionAfterFree() {
    const restoreOut = Boolean(state.companionOutBeforeFree);
    state.companionOutBeforeFree = null;
    state.freeIdleSeconds = 0;
    state.foxWaterPromptActive = false;
    state.foxWaterPromptSeconds = 0;
    state.companionOut = restoreOut;
    state.lastLocalCompanionAt = Date.now();
    lastCompanionSyncKey = "";
    if (restoreOut) {
      const mood = currentBunnyMood({ ignoreHover: true });
      const phase = computeVisualState();
      sendToHost({
        type: "toggleCompanion",
        out: true,
        species: "bunny",
        mood,
        phase,
        timer: pillText.textContent,
        drinkSeq: state.drinkSeq
      });
    } else {
      sendToHost({ type: "toggleCompanion", out: false, species: "bunny" });
    }
  }

  function tuckCompanionToSleep() {
    state.companionOutBeforeFree = null;
    state.freeIdleSeconds = 0;
    state.foxWaterPromptActive = false;
    state.foxWaterPromptSeconds = 0;
    lastCompanionSyncKey = "";
    if (state.companionOut) {
      state.companionOut = false;
      state.lastLocalCompanionAt = Date.now();
      sendToHost({ type: "toggleCompanion", out: false, species: "bunny" });
    }
  }

  function autoSleepFromFree({ fromHost = false, reason = "idle_60m", idleSeconds = FREE_AUTO_SLEEP_SECONDS } = {}) {
    if (state.phase !== "free") return;
    clearStillThereState();
    state.craftModeForBlock = false;
    state.focusSecondsSinceBreak = 0;
    state.musicPlaying = false;
    state.lastLocalMusicAt = Date.now();
    tuckCompanionToSleep();
    resetIdleToFocusMode();
    state.phase = "sleep";
    state.sleepEnteredAtMs = Date.now();
    state.expanded = false;
    if (!fromHost) {
      sendToHost({
        type: "freeAutoSleep",
        reason,
        idleSeconds: Math.max(FREE_AUTO_SLEEP_SECONDS, Math.floor(idleSeconds || 0))
      });
    }
    render();
  }

  function startFocusBlock() {
    if (state.sleepEnteredAtMs > 0 && (Date.now() - state.sleepEnteredAtMs) >= REST_RESET_SECONDS * 1000) {
      state.focusSecondsSinceBreak = 0;
    }
    state.sleepEnteredAtMs = 0;

    const mins = Number.isFinite(state.selectedMinutes) && state.selectedMinutes > 0
      ? Math.max(1, Math.min(180, state.selectedMinutes))
      : 50;

    state.targetSeconds = mins * 60;
    state.elapsedSeconds = 0;
    state.blockStartMs = Date.now();
    state.stretchSignaled = false;
    state.landingSignaled = false;
    state.pendingLunchFromFocus = false;
    state.completedFromFree = false;
    state.pinnedByRecovery = false;
    clearStillThereState();
    state.craftModeForBlock = state.workMode === "offline";
    state.happyUntil = 0;
    state.phase = "focus";
    state.expanded = false;

    const intent = intentInput.value.trim();
    const useMusic = Boolean(state.hasMusicApp && state.musicEnabled);
    if (useMusic) {
      state.musicPlaying = true;
      state.lastLocalMusicAt = Date.now();
    }
    sendToHost({
      type: "startBlock",
      minutes: mins,
      intent,
      musicEnabled: useMusic,
      craftMode: state.craftModeForBlock
    });
    render();
  }

  function startFreeSession() {
    if (state.sleepEnteredAtMs > 0 && (Date.now() - state.sleepEnteredAtMs) >= REST_RESET_SECONDS * 1000) {
      state.focusSecondsSinceBreak = 0;
    }
    state.sleepEnteredAtMs = 0;

    const now = Date.now();
    state.targetSeconds = 0;
    state.elapsedSeconds = 0;
    state.blockStartMs = now;
    state.lastFreeTickMs = now;
    state.lastFreeStartAt = now;
    state.stretchSignaled = false;
    state.landingSignaled = false;
    state.pendingLunchFromFocus = false;
    state.completedFromFree = false;
    state.pinnedByRecovery = false;
    clearStillThereState();
    state.craftModeForBlock = state.workMode === "offline";
    state.happyUntil = 0;
    state.freeIdleSeconds = 0;
    state.freeActiveStreakSeconds = Math.max(0, state.focusSecondsSinceBreak);
    state.foxWaterPromptActive = false;
    state.foxWaterPromptSeconds = 0;

    if (state.lastDrinkTimestampMs > 0) {
      const sinceLastSec = Math.floor((now - state.lastDrinkTimestampMs) / 1000);
      state.foxSinceWaterSeconds = (sinceLastSec >= 0 && sinceLastSec < FOX_WATER_INTERVAL_SECONDS)
        ? sinceLastSec
        : 0;
    } else {
      state.foxSinceWaterSeconds = 0;
    }

    if (state.companionOutBeforeFree === null) {
      state.companionOutBeforeFree = Boolean(state.companionOut);
    }
    state.companionOut = true;
    state.lastLocalCompanionAt = now;
    lastCompanionSyncKey = "";

    state.phase = "free";
    state.expanded = false;

    const intent = intentInput.value.trim();
    const useMusic = Boolean(state.hasMusicApp && state.musicEnabled);
    if (useMusic) {
      state.musicPlaying = true;
      state.lastLocalMusicAt = now;
    }
    sendToHost({
      type: "startFree",
      intent,
      musicEnabled: useMusic,
      craftMode: state.craftModeForBlock
    });
    sendToHost({
      type: "toggleCompanion",
      out: true,
      species: "fox",
      mood: currentFoxMood(),
      phase: computeVisualState(),
      timer: "00:00",
      drinkSeq: state.drinkSeq
    });
    render();
  }

  function startPauseSession({ pauseIntent, cutMusic }) {
    state.phase = "pause";
    state.pauseStartMs = Date.now();
    state.pauseElapsedSeconds = 0;
    state.pauseIntent = pauseIntent || "";
    state.pauseMilestoneNotified = false;
    state.pinnedByRecovery = false;
    clearStillThereState();
    state.craftModeForBlock = false;
    state.happyUntil = 0;
    state.expanded = false;

    if (cutMusic) {
      const hadMusic = state.musicEnabled || state.musicPlaying;
      state.musicPlaying = false;
      state.lastLocalMusicAt = Date.now();
      sendToHost({ type: "stopForBreak", musicWasEnabled: hadMusic });
    } else {
      sendToHost({ type: "restoreVolumeOnly" });
    }

    sendToHost({
      type: "startPause",
      intent: state.pauseIntent
    });
    render();
  }

  function finishBlockToInterstitial(forLunch = false) {
    if (!["focus", "free", "stretch", "overtime"].includes(state.phase)) return;
    const wasFree = state.phase === "free";
    clearStillThereState();
    state.craftModeForBlock = false;
    state.completedFromFree = wasFree;
    if (wasFree) {
      state.focusSecondsSinceBreak = state.freeActiveStreakSeconds;
      state.completedSeconds = 0;
    } else {
      state.completedSeconds = Math.max(0, state.elapsedSeconds);
    }
    state.completedMinutes = Math.max(1, Math.round(state.elapsedSeconds / 60));
    const overMin = wasFree ? 0 : Math.max(0, Math.floor((state.elapsedSeconds - state.targetSeconds) / 60));
    summaryDuration.textContent = overMin > 0
      ? tr("summaryOver", { total: state.completedMinutes, over: overMin })
      : tr("summarySimple", { total: state.completedMinutes });
    summaryHint.textContent = forLunch
      ? tr("summaryHintLunch")
      : (wasFree ? tr("summaryHintFree") : tr("summaryHintDone"));

    state.pendingLunchFromFocus = forLunch;
    state.pinnedByRecovery = true;
    interstitialNote.value = intentInput.value.trim();
    interstitialPauseIntent.value = "";
    pauseCutMusicToggle.checked = true;

    if (forLunch) {
      const hadMusic = state.musicEnabled || state.musicPlaying;
      state.musicPlaying = false;
      state.lastLocalMusicAt = Date.now();
      sendToHost({ type: "stopForBreak", musicWasEnabled: hadMusic });
    } else {
      sendToHost({ type: "restoreVolumeOnly" });
    }

    state.phase = "interstitial";
    state.expanded = true;
    if (wasFree) {
      restoreCompanionAfterFree();
    }
    render();
  }

  function completeLunchAndSleep(saveLog) {
    if (state.phase === "sleep") return;
    const focusNote = saveLog ? interstitialNote.value.trim() : "";
    if (state.pendingLunchFromFocus && saveLog) {
      sendToHost({
        type: "completeInterstitial",
        save: true,
        minutes: state.completedMinutes,
        note: focusNote
      });
    }
    state.lunchDoneToday = true;
    state.lunchAvailable = false;
    state.lastLocalLunchAt = Date.now();
    state.pendingLunchFromFocus = false;
    state.pinnedByRecovery = false;
    const hadMusic = state.musicEnabled || state.musicPlaying;
    state.musicPlaying = false;
    state.lastLocalMusicAt = Date.now();

    intentInput.value = "";
    interstitialNote.value = "";
    if (state.completedFromFree) {
      tuckCompanionToSleep();
    }
    resetIdleToFocusMode();
    sendToHost({ type: "stopForBreak", musicWasEnabled: hadMusic });
    sendToHost({ type: "lunchDone" });
    sendToHost({ type: "goToSleep" });

    state.phase = "sleep";
    state.focusSecondsSinceBreak = 0;
    state.sleepEnteredAtMs = Date.now();
    state.happyUntil = Date.now() + 2000;
    state.expanded = false;
    render();
    clearTimeout(happyRenderTimer);
    happyRenderTimer = setTimeout(render, 2050);
  }

  function handleEatClick() {
    if (["focus", "free", "stretch", "overtime"].includes(state.phase)) {
      finishBlockToInterstitial(true);
      return;
    }
    completeLunchAndSleep(false);
  }

  // Proximity wake & magnetic pull are driven by AppKit; root.mouseleave keeps fallback collapse
  root.addEventListener("mouseenter", () => {
    clearTimeout(hoverCloseTimer);
  });

  root.addEventListener("mouseleave", () => {
    if (isNative || !state.expanded || isPinnedOpen()) return;
    clearTimeout(hoverCloseTimer);
    hoverCloseTimer = setTimeout(() => {
      if (state.expanded && !isPinnedOpen() && !isAnyInputFocused()) {
        setExpanded(false);
      }
    }, 280);
  });

  // Fallback click or keyboard Enter/Space on pill opens immediately
  pillView.addEventListener("click", () => {
    state.hovering = false;
    setExpanded(true);
  });

  pillView.addEventListener("keydown", (e) => {
    if (e.key === "Enter" || e.key === " ") {
      e.preventDefault();
      state.hovering = false;
      setExpanded(true);
    }
  });

  if (typeof document.addEventListener === "function") {
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape" && state.expanded) {
        if (state.settingsOpen && !state.isSetupMode) {
          closeSettingsDiscard();
        } else {
          window.BreakGuardianHost.collapse();
        }
      }
    });
  }

  pillView.addEventListener("contextmenu", (e) => {
    e.preventDefault();
    sendToHost({ type: "switchScreen" });
  });

  btnSwitchScreen.addEventListener("click", () => {
    sendToHost({ type: "switchScreen" });
  });

  btnSettings.addEventListener("click", () => {
    if (state.settingsOpen) {
      closeSettingsDiscard();
    } else {
      openSettings({ setupMode: false });
    }
  });

  if (btnFooterUpdate) {
    btnFooterUpdate.addEventListener("click", () => {
      if (!state.settingsOpen) {
        openSettings({ setupMode: false });
      }
    });
  }

  const selectSettingsLang = (lang) => {
    const norm = i18n ? i18n.normalize(lang) : lang;
    state.settingsDraft.language = norm;
    state.language = norm;
    syncLanguageUI(true);
    populateMusicOptions(state.settingsDraft.musicAppBundleId);
    render();
  };
  setLangEn.addEventListener("click", () => selectSettingsLang("en"));
  setLangFr.addEventListener("click", () => selectSettingsLang("fr"));

  setMusicSelect.addEventListener("change", () => {
    const bid = setMusicSelect.value || "";
    state.settingsDraft.musicAppBundleId = bid;
    const match = (state.installedMusicApps || []).find((a) => a.bundleId === bid);
    state.settingsDraft.musicAppName = match ? match.name : "";
    render();
  });

  btnPickMusic.addEventListener("click", () => sendToHost({ type: "pickMusicApp" }));

  setLogFormat.addEventListener("change", () => {
    state.settingsDraft.dailyLogFormat = setLogFormat.value || "none";
    setLogError.classList.add("is-hidden");
    render();
  });

  btnPickLogDir.addEventListener("click", () => sendToHost({ type: "pickLogsDir" }));
  if (btnCopyAiPrompt) {
    btnCopyAiPrompt.addEventListener("click", () => {
      sendToHost({ type: "copyAiSetupPrompt" });
      btnCopyAiPrompt.textContent = tr("settingsCopyAiDone");
      btnCopyAiPrompt.classList.add("is-highlight");
      clearTimeout(copyAiTimer);
      copyAiTimer = setTimeout(() => {
        btnCopyAiPrompt.textContent = tr("settingsCopyAiBtn");
        btnCopyAiPrompt.classList.remove("is-highlight");
      }, 1800);
    });
  }
  btnOpenEventLog.addEventListener("click", () => sendToHost({ type: "openEventLog" }));
  btnUpdateAction.addEventListener("click", () => {
    const upd = state.updateStatus || {};
    if (upd.state === "checking" || upd.state === "installing") return;
    if (upd.updateAvailable) {
      sendToHost({ type: "installUpdate" });
    } else {
      sendToHost({ type: "checkUpdates" });
    }
  });
  if (btnQuitApp) {
    btnQuitApp.addEventListener("click", () => sendToHost({ type: "quitApp" }));
  }
  btnSettingsCancel.addEventListener("click", closeSettingsDiscard);

  btnSettingsSave.addEventListener("click", () => {
    if (!hasSettingsChanges()) return;
    const fmt = state.settingsDraft.dailyLogFormat || "none";
    const dir = (state.settingsDraft.obsidianDailyDir || "").trim();
    if (fmt !== "none" && !dir) {
      setLogError.classList.remove("is-hidden");
      render();
      return;
    }
    setLogError.classList.add("is-hidden");

    const bid = (state.settingsDraft.musicAppBundleId || "").trim();
    const bName = (state.settingsDraft.musicAppName || "").trim();
    state.language = state.settingsDraft.language;
    state.savedLanguage = state.language;
    state.musicAppBundleId = bid;
    state.musicAppName = bName;
    state.hasMusicApp = Boolean(bid);
    state.musicEnabled = Boolean(bid);
    musicToggle.checked = state.musicEnabled;
    state.dailyLogFormat = fmt;
    state.obsidianDailyDir = fmt === "none" ? "" : dir;
    state.settingsOpen = false;
    state.isSetupMode = false;
    state.setupHandled = true;

    syncLanguageUI(true);
    sendToHost({
      type: "saveSettings",
      language: state.language,
      musicAppBundleId: bid,
      musicAppName: bName,
      dailyLogFormat: fmt,
      obsidianDailyDir: state.obsidianDailyDir
    });
    render();
  });

  cardBunnyBtn.addEventListener("click", () => {
    state.companionOut = !state.companionOut;
    state.lastLocalCompanionAt = Date.now();
    lastCompanionSyncKey = "";
    const species = currentCompanionSpecies();
    const mood = currentCompanionMood();
    const phase = computeVisualState();
    sendToHost({
      type: "toggleCompanion",
      out: state.companionOut,
      species,
      mood,
      phase,
      timer: pillText.textContent,
      drinkSeq: state.drinkSeq
    });
    render();
  });

  pillWaterBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    triggerDrink();
  });
  cardWaterBtn.addEventListener("click", triggerDrink);

  // Idle preset switching (Focus presets, Free/Companion mode, Direct Pause mode)
  presetBtns.forEach((btn) => {
    btn.addEventListener("click", () => {
      presetBtns.forEach((b) => b.classList.remove("is-selected"));
      btn.classList.add("is-selected");
      const mode = btn.getAttribute("data-mode");
      const val = btn.getAttribute("data-minutes");

      if (mode === "pause") {
        state.idleChoiceMode = "pause";
        musicToggle.checked = false;
        btnStart.classList.add("primary-pause-cta");
        btnStart.classList.remove("primary-free-cta");
        applyIdleModeCopy();
      } else if (mode === "free") {
        state.idleChoiceMode = "free";
        musicToggle.checked = state.musicEnabled;
        btnStart.classList.remove("primary-pause-cta");
        btnStart.classList.add("primary-free-cta");
        applyIdleModeCopy();
      } else {
        state.idleChoiceMode = "focus";
        state.selectedMinutes = parseInt(val, 10) || 50;
        musicToggle.checked = state.musicEnabled;
        btnStart.classList.remove("primary-pause-cta");
        btnStart.classList.remove("primary-free-cta");
        applyIdleModeCopy();
      }
      render();
    });
  });

  musicToggle.addEventListener("change", () => {
    if (state.idleChoiceMode === "focus" || state.idleChoiceMode === "free") {
      state.musicEnabled = musicToggle.checked;
      sendToHost({ type: "setMusicPref", enabled: state.musicEnabled });
    }
  });

  if (offlineToggle) {
    offlineToggle.checked = false;
    offlineToggle.addEventListener("change", () => {
      state.workMode = offlineToggle.checked ? "offline" : "screen";
    });
  }

  document.getElementById("btn-open-music").addEventListener("click", () => sendToHost({ type: "openMusicApp" }));
  document.getElementById("btn-open-music-inter").addEventListener("click", () => sendToHost({ type: "openMusicApp" }));

  btnStart.addEventListener("click", () => {
    if (state.idleChoiceMode === "pause") {
      const pIntent = intentInput.value.trim();
      const cutMusic = Boolean(state.hasMusicApp && musicToggle.checked);
      intentInput.value = "";
      startPauseSession({ pauseIntent: pIntent, cutMusic });
    } else if (state.idleChoiceMode === "free") {
      startFreeSession();
    } else {
      startFocusBlock();
    }
  });

  function toggleLiveMusic() {
    state.musicPlaying = !state.musicPlaying;
    state.lastLocalMusicAt = Date.now();
    sendToHost({ type: "toggleMusic", playing: state.musicPlaying });
    render();
  }

  btnMusicToggleLive.addEventListener("click", toggleLiveMusic);
  btnPauseMusicToggle.addEventListener("click", toggleLiveMusic);

  document.getElementById("btn-cancel-block").addEventListener("click", () => {
    if (!["focus", "free", "stretch", "overtime"].includes(state.phase)) return;
    const wasFree = state.phase === "free";
    if (wasFree) {
      state.focusSecondsSinceBreak = state.freeActiveStreakSeconds;
    }
    clearStillThereState();
    state.craftModeForBlock = false;
    sendToHost({ type: "cancelBlock" });
    resetIdleToFocusMode();
    state.phase = "sleep";
    state.sleepEnteredAtMs = Date.now();
    state.expanded = false;
    if (wasFree) {
      tuckCompanionToSleep();
    }
    render();
  });

  document.getElementById("btn-still-there-continue").addEventListener("click", () => {
    if (!state.stillThereActive) return;
    const rem = state.stillThereRemainingSeconds;
    clearStillThereState();
    state.expanded = false;
    sendToHost({ type: "stillThereContinue", remaining: rem });
    render();
  });

  document.getElementById("btn-still-there-craft").addEventListener("click", () => {
    if (!state.stillThereActive) return;
    clearStillThereState();
    state.craftModeForBlock = true;
    state.expanded = false;
    sendToHost({ type: "stillThereCraftMode" });
    render();
  });

  document.getElementById("btn-still-there-pause").addEventListener("click", () => {
    if (!state.stillThereActive) return;
    clearStillThereState();
    sendToHost({ type: "stillTherePauseNow" });
  });

  document.getElementById("btn-finish").addEventListener("click", () => finishBlockToInterstitial(false));

  document.getElementById("btn-launch-pause").addEventListener("click", () => {
    if (state.phase !== "interstitial") return;
    const focusNote = interstitialNote.value.trim();
    const pIntent = interstitialPauseIntent.value.trim();
    const cutMusic = pauseCutMusicToggle.checked;

    sendToHost({
      type: "completeInterstitial",
      save: true,
      minutes: state.completedMinutes,
      note: focusNote
    });

    intentInput.value = "";
    interstitialNote.value = "";
    interstitialPauseIntent.value = "";
    state.focusSecondsSinceBreak += state.completedSeconds;
    state.completedSeconds = 0;
    startPauseSession({ pauseIntent: pIntent, cutMusic });
  });

  const btnNextBlock = document.getElementById("btn-next-block");
  if (btnNextBlock) {
    btnNextBlock.addEventListener("click", () => {
      if (state.phase !== "interstitial" || state.pendingLunchFromFocus) return;
      const focusNote = interstitialNote.value.trim();
      sendToHost({
        type: "completeInterstitial",
        save: true,
        minutes: state.completedMinutes,
        note: focusNote
      });
      intentInput.value = "";
      interstitialNote.value = "";
      interstitialPauseIntent.value = "";
      state.focusSecondsSinceBreak += state.completedSeconds;
      state.completedSeconds = 0;
      state.pinnedByRecovery = false;
      resetIdleToFocusMode();
      state.phase = "sleep";
      state.sleepEnteredAtMs = 0;
      state.expanded = true;
      sendToHost({ type: "prepareNextBlock" });
      render();
      if (intentInput && typeof intentInput.focus === "function") {
        intentInput.focus();
      }
    });
  }

  document.getElementById("btn-sleep-instead").addEventListener("click", () => {
    if (state.phase !== "interstitial") return;
    const focusNote = interstitialNote.value.trim();
    sendToHost({
      type: "completeInterstitial",
      save: Boolean(focusNote),
      minutes: state.completedMinutes,
      note: focusNote
    });
    if (pauseCutMusicToggle.checked) {
      const hadMusic = state.musicEnabled || state.musicPlaying;
      state.musicPlaying = false;
      state.lastLocalMusicAt = Date.now();
      sendToHost({ type: "stopForBreak", musicWasEnabled: hadMusic });
    } else {
      sendToHost({ type: "restoreVolumeOnly" });
    }
    intentInput.value = "";
    interstitialNote.value = "";
    interstitialPauseIntent.value = "";
    state.focusSecondsSinceBreak += state.completedSeconds;
    state.completedSeconds = 0;
    state.pinnedByRecovery = false;
    tuckCompanionToSleep();
    resetIdleToFocusMode();
    state.phase = "sleep";
    state.sleepEnteredAtMs = Date.now();
    state.happyUntil = Date.now() + 1800;
    state.expanded = false;
    sendToHost({ type: "goToSleep" });
    render();
    clearTimeout(happyRenderTimer);
    happyRenderTimer = setTimeout(render, 1850);
  });

  document.getElementById("btn-lunch-save-log").addEventListener("click", () => completeLunchAndSleep(true));
  document.getElementById("btn-lunch-skip-log").addEventListener("click", () => completeLunchAndSleep(false));

  document.getElementById("btn-resume-focus").addEventListener("click", () => {
    if (state.phase !== "pause") return;
    const pauseMins = Math.max(0, Math.round(state.pauseElapsedSeconds / 60));
    if (state.pauseElapsedSeconds >= REST_RESET_SECONDS) {
      state.focusSecondsSinceBreak = 0;
    }
    state.pauseStartMs = 0;
    state.pauseElapsedSeconds = 0;
    state.phase = "sleep";
    state.sleepEnteredAtMs = 0;
    resetIdleToFocusMode();
    state.expanded = true;
    sendToHost({ type: "endPause", minutes: pauseMins, next: "idle" });
    render();
  });

  document.getElementById("btn-pause-sleep").addEventListener("click", () => {
    if (state.phase !== "pause") return;
    const pauseMins = Math.max(0, Math.round(state.pauseElapsedSeconds / 60));
    if (state.pauseElapsedSeconds >= REST_RESET_SECONDS) {
      state.focusSecondsSinceBreak = 0;
    }
    state.pauseStartMs = 0;
    state.pauseElapsedSeconds = 0;
    resetIdleToFocusMode();
    state.phase = "sleep";
    state.sleepEnteredAtMs = Date.now();
    state.expanded = false;
    sendToHost({ type: "endPause", minutes: pauseMins, next: "sleep" });
    sendToHost({ type: "goToSleep" });
    render();
  });

  // Away recovery actions
  document.getElementById("btn-away-save").addEventListener("click", () => {
    if (state.phase !== "away") return;
    const note = awayNote.value.trim();
    sendToHost({
      type: "completeInterstitial",
      save: true,
      minutes: state.awayWorkedMinutes,
      note
    });
    if (state.awayDurationMinutes * 60 >= REST_RESET_SECONDS) {
      state.focusSecondsSinceBreak = 0;
    }
    awayNote.value = "";
    intentInput.value = "";
    startPauseSession({ pauseIntent: "", cutMusic: state.musicEnabled || state.musicPlaying });
  });

  function resumeFromAway({ craftMode = false } = {}) {
    if (state.phase !== "away") return;
    state.pinnedByRecovery = false;
    const nextElapsed = craftMode && state.blockStartMs > 0
      ? Math.max(state.awayFrozenElapsed, Math.floor((Date.now() - state.blockStartMs) / 1000))
      : state.awayFrozenElapsed;
    state.blockStartMs = Date.now() - nextElapsed * 1000;
    state.elapsedSeconds = nextElapsed;
    const rem = state.targetSeconds - state.elapsedSeconds;
    state.phase = rem <= 0 ? "overtime" : (rem <= state.preSignalMinutes * 60 ? "stretch" : "focus");
    state.stretchSignaled = state.phase === "stretch" || state.phase === "overtime";
    state.landingSignaled = state.phase === "overtime";
    state.craftModeForBlock = Boolean(craftMode);
    if (craftMode) {
      const recoveredIntent = awayNote.value.trim();
      if (recoveredIntent) intentInput.value = recoveredIntent;
    }
    awayNote.value = "";
    state.expanded = false;
    sendToHost({
      type: "resumeAfterAway",
      phase: state.phase,
      intent: intentInput.value.trim(),
      minutes: Math.round(state.targetSeconds / 60),
      craftMode: Boolean(craftMode)
    });
    render();
  }

  document.getElementById("btn-away-resume").addEventListener("click", () => {
    resumeFromAway({ craftMode: false });
  });

  const btnAwayCraft = document.getElementById("btn-away-craft");
  if (btnAwayCraft) {
    btnAwayCraft.addEventListener("click", () => {
      resumeFromAway({ craftMode: true });
    });
  }

  document.getElementById("btn-away-cancel").addEventListener("click", () => {
    if (state.phase !== "away") return;
    if (state.awayDurationMinutes * 60 >= REST_RESET_SECONDS) {
      state.focusSecondsSinceBreak = 0;
    }
    awayNote.value = "";
    intentInput.value = "";
    state.pinnedByRecovery = false;
    resetIdleToFocusMode();
    state.phase = "sleep";
    state.sleepEnteredAtMs = Date.now();
    state.expanded = false;
    sendToHost({ type: "cancelBlock" });
    render();
  });

  btnEatIdle.addEventListener("click", handleEatClick);
  btnEatActive.addEventListener("click", handleEatClick);
  btnEatPause.addEventListener("click", handleEatClick);
  document.getElementById("btn-lunch-done").addEventListener("click", handleEatClick);

  document.getElementById("btn-lunch-later").addEventListener("click", () => {
    sendToHost({ type: "lunchSnooze" });
    state.phase = "sleep";
    state.expanded = false;
    render();
  });

  const btnLunchSkipToday = document.getElementById("btn-lunch-skip-today");
  if (btnLunchSkipToday) {
    btnLunchSkipToday.addEventListener("click", () => {
      state.lunchDoneToday = true;
      state.lunchAvailable = false;
      state.lastLocalLunchAt = Date.now();
      resetIdleToFocusMode();
      state.phase = "sleep";
      state.expanded = true;
      sendToHost({ type: "lunchDismiss" });
      render();
    });
  }

  intentInput.addEventListener("keydown", (e) => {
    if (e.key === "Enter") btnStart.click();
  });
  interstitialPauseIntent.addEventListener("keydown", (e) => {
    if (e.key === "Enter") document.getElementById("btn-launch-pause").click();
  });
  interstitialNote.addEventListener("keydown", (e) => {
    if (e.key === "Enter" && state.pendingLunchFromFocus) completeLunchAndSleep(true);
  });
  awayNote.addEventListener("keydown", (e) => {
    if (e.key === "Enter") document.getElementById("btn-away-save").click();
  });

  // 1-second timer tick (Focus countdown, Free count-up + fox life clocks, OR Pause count-up)
  setInterval(() => {
    if (state.phase === "free") {
      const now = Date.now();
      const dtSec = state.lastFreeTickMs > 0 ? Math.max(0, Math.floor((now - state.lastFreeTickMs) / 1000)) : 0;
      state.lastFreeTickMs = now;
      state.elapsedSeconds = Math.max(0, Math.floor((now - state.blockStartMs) / 1000));

      const canTrackIdle = !state.craftModeForBlock && !state.inMeeting;
      if (canTrackIdle && state.freeIdleSeconds >= FREE_AUTO_SLEEP_SECONDS) {
        autoSleepFromFree({ fromHost: false, reason: "idle_60m", idleSeconds: state.freeIdleSeconds });
        return;
      }
      const isFoxSleeping = canTrackIdle && state.freeIdleSeconds >= state.freeSleepIdleSeconds;

      if (canTrackIdle && state.freeIdleSeconds >= REST_RESET_SECONDS) {
        state.freeActiveStreakSeconds = 0;
        state.focusSecondsSinceBreak = 0;
        if (state.foxWaterPromptActive) {
          state.foxWaterPromptActive = false;
          state.foxWaterPromptSeconds = 0;
        }
      } else if (!isFoxSleeping && dtSec > 0) {
        state.freeActiveStreakSeconds += dtSec;
        state.foxSinceWaterSeconds += dtSec;
      }

      if (!isFoxSleeping && !state.inMeeting) {
        if (!state.foxWaterPromptActive && state.foxSinceWaterSeconds >= FOX_WATER_INTERVAL_SECONDS) {
          state.foxWaterPromptActive = true;
          state.foxWaterPromptSeconds = 0;
        } else if (state.foxWaterPromptActive && dtSec > 0) {
          state.foxWaterPromptSeconds += dtSec;
          if (state.foxWaterPromptSeconds >= FOX_WATER_TIMEOUT_SECONDS) {
            state.foxWaterPromptActive = false;
            state.foxWaterPromptSeconds = 0;
            state.foxSinceWaterSeconds = 0;
          }
        }
      }
      render();
      return;
    }

    if (["focus", "stretch", "overtime"].includes(state.phase)) {
      state.elapsedSeconds = Math.floor((Date.now() - state.blockStartMs) / 1000);
      const remaining = state.targetSeconds - state.elapsedSeconds;

      if (state.stillThereActive) {
        const promptElapsed = Math.max(0, Math.floor((Date.now() - state.stillTherePromptStartMs) / 1000));
        state.stillThereRemainingSeconds = Math.max(0, state.stillThereTotalSeconds - promptElapsed);
        if (state.stillThereRemainingSeconds === 0 && !state.stillThereExpiredSent) {
          state.stillThereExpiredSent = true;
          sendToHost({ type: "stillThereExpired" });
        }
      }

      if (remaining <= 0 && state.phase !== "overtime") {
        state.phase = "overtime";
        state.musicPlaying = false;
        state.lastLocalMusicAt = Date.now();
        if (!state.landingSignaled) {
          state.landingSignaled = true;
          sendToHost({ type: "enterLanding" });
        }
      } else if (remaining > 0 && remaining <= state.preSignalMinutes * 60 && state.phase === "focus") {
        state.phase = "stretch";
        if (!state.stretchSignaled) {
          state.stretchSignaled = true;
          sendToHost({ type: "enterStretch" });
        }
      }
      render();
      return;
    }

    if (state.phase === "pause") {
      state.pauseElapsedSeconds = Math.floor((Date.now() - state.pauseStartMs) / 1000);
      if (state.pauseElapsedSeconds >= REST_RESET_SECONDS) {
        state.focusSecondsSinceBreak = 0;
      }
      if (!state.pauseMilestoneNotified && state.pauseElapsedSeconds >= 180) {
        state.pauseMilestoneNotified = true;
        sendToHost({ type: "pauseMilestone3m" });
      }
      render();
    }
  }, 1000);

  // Host -> UI events
  window.BreakGuardianHost = {
    applyHostState(payload) {
      if (typeof payload.language === "string" && i18n && !state.settingsOpen) {
        const nextLang = i18n.normalize(payload.language);
        if (nextLang !== state.language) {
          state.language = nextLang;
          syncLanguageUI(true);
        }
      }
      if (typeof payload.waterCount === "number" && Date.now() - state.lastLocalWaterAt > 3000) {
        state.waterCount = payload.waterCount;
      }
      if (typeof payload.lastDrinkTimestampMs === "number" && payload.lastDrinkTimestampMs > state.lastDrinkTimestampMs && Date.now() - state.lastLocalWaterAt > 3000) {
        state.lastDrinkTimestampMs = payload.lastDrinkTimestampMs;
        if (state.phase === "free") {
          state.foxWaterPromptActive = false;
          state.foxWaterPromptSeconds = 0;
          state.foxSinceWaterSeconds = 0;
        }
      }
      if (typeof payload.musicEnabled === "boolean" && (state.idleChoiceMode === "focus" || state.idleChoiceMode === "free")) {
        state.musicEnabled = payload.musicEnabled;
        musicToggle.checked = payload.musicEnabled;
      }
      if (typeof payload.musicPlaying === "boolean" && Date.now() - state.lastLocalMusicAt > 6000) {
        state.musicPlaying = payload.musicPlaying;
      }
      if (typeof payload.musicAppBundleId === "string") {
        state.musicAppBundleId = payload.musicAppBundleId.trim();
      }
      if (typeof payload.musicAppName === "string") {
        state.musicAppName = payload.musicAppName.trim();
      }
      if (typeof payload.hasMusicApp === "boolean") state.hasMusicApp = payload.hasMusicApp;
      if (Array.isArray(payload.installedMusicApps)) {
        state.installedMusicApps = payload.installedMusicApps;
        if (state.settingsOpen) {
          populateMusicOptions(state.settingsDraft.musicAppBundleId);
        }
      }
      if (typeof payload.dailyLogFormat === "string") state.dailyLogFormat = payload.dailyLogFormat;
      if (typeof payload.obsidianDailyDir === "string") state.obsidianDailyDir = payload.obsidianDailyDir;
      if (typeof payload.eventLogPath === "string" && payload.eventLogPath.trim()) {
        state.eventLogPath = payload.eventLogPath.trim();
      }
      if (typeof payload.preSignalMinutes === "number" && payload.preSignalMinutes > 0) {
        state.preSignalMinutes = payload.preSignalMinutes;
      }
      if (typeof payload.companionOut === "boolean" && Date.now() - state.lastLocalCompanionAt > 2000) {
        state.companionOut = payload.companionOut;
      }
      if (typeof payload.inMeeting === "boolean") state.inMeeting = payload.inMeeting;
      if (typeof payload.freeSleepIdleSeconds === "number" && payload.freeSleepIdleSeconds >= 30) {
        state.freeSleepIdleSeconds = Math.floor(payload.freeSleepIdleSeconds);
      }
      if (typeof payload.freeIdleSeconds === "number" && state.phase === "free" && Date.now() - state.lastFreeStartAt > 2000) {
        state.freeIdleSeconds = Math.max(0, Math.floor(payload.freeIdleSeconds));
        if (!state.craftModeForBlock && !state.inMeeting && state.freeIdleSeconds >= REST_RESET_SECONDS) {
          state.freeActiveStreakSeconds = 0;
          state.focusSecondsSinceBreak = 0;
          state.foxWaterPromptActive = false;
          state.foxWaterPromptSeconds = 0;
        }
      }
      if (typeof payload.screenCount === "number") state.screenCount = Math.max(1, payload.screenCount);
      if (typeof payload.screenIndex === "number") state.screenIndex = Math.max(1, payload.screenIndex);
      if (typeof payload.screenLabel === "string") state.screenLabel = payload.screenLabel;
      if (typeof payload.hasNotch === "boolean") state.hasNotch = payload.hasNotch;
      if (typeof payload.notchWidth === "number") state.notchWidth = Math.max(0, payload.notchWidth);
      if (typeof payload.notchHeight === "number") state.notchHeight = Math.max(0, payload.notchHeight);
      if (payload.updateStatus && typeof payload.updateStatus === "object") {
        state.updateStatus = { ...state.updateStatus, ...payload.updateStatus };
      }
      const lunchGraceExpired = Date.now() - state.lastLocalLunchAt > 2000;
      if (lunchGraceExpired && typeof payload.lunchAvailable === "boolean") state.lunchAvailable = payload.lunchAvailable;
      if (lunchGraceExpired && typeof payload.lunchDoneToday === "boolean") state.lunchDoneToday = payload.lunchDoneToday;
      if (typeof payload.craftModeForBlock === "boolean") state.craftModeForBlock = payload.craftModeForBlock;
      if (lunchGraceExpired && payload.triggerLunch && state.phase === "sleep" && !state.expanded && !state.settingsOpen && !isAnyInputFocused()) {
        state.phase = "lunch";
      }
      if (payload.needsSetup && !state.setupHandled && !state.settingsOpen) {
        openSettings({ setupMode: true });
        return;
      }
      if (state.phase === "free" && !state.craftModeForBlock && !state.inMeeting && state.freeIdleSeconds >= FREE_AUTO_SLEEP_SECONDS) {
        autoSleepFromFree({ fromHost: false, reason: "idle_60m", idleSeconds: state.freeIdleSeconds });
        return;
      }
      render();
    },
    applyPickedMusicApp(bundleId, name) {
      if (!bundleId) return;
      const list = Array.isArray(state.installedMusicApps) ? [...state.installedMusicApps] : [];
      if (!list.some((item) => item && item.bundleId === bundleId)) {
        list.push({ bundleId, name: name || bundleId });
      }
      state.installedMusicApps = list;
      state.settingsDraft.musicAppBundleId = bundleId;
      state.settingsDraft.musicAppName = name || bundleId;
      populateMusicOptions(bundleId);
      render();
    },
    applyPickedLogsDir(dirPath) {
      if (!dirPath) return;
      state.settingsDraft.obsidianDailyDir = dirPath;
      if (setLogDirInput) setLogDirInput.value = dirPath;
      if (setLogError) setLogError.classList.add("is-hidden");
      render();
    },
    adjustForSystemSleep(sleptSeconds) {
      const sleptMs = Math.max(0, Number(sleptSeconds) || 0) * 1000;
      if (sleptMs <= 0) return;
      const now = Date.now();
      if (["focus", "free", "stretch", "overtime"].includes(state.phase)) {
        if (state.phase === "free" && !state.craftModeForBlock && sleptSeconds >= FREE_AUTO_SLEEP_SECONDS) {
          autoSleepFromFree({ fromHost: false, reason: "system_sleep_60m", idleSeconds: sleptSeconds });
          return;
        }
        state.blockStartMs = Math.min(now, state.blockStartMs + sleptMs);
        if (state.phase === "free") {
          state.lastFreeTickMs = now;
          if (sleptSeconds >= REST_RESET_SECONDS) {
            state.freeActiveStreakSeconds = 0;
            state.focusSecondsSinceBreak = 0;
            state.foxWaterPromptActive = false;
            state.foxWaterPromptSeconds = 0;
          }
        }
      } else if (state.phase === "pause") {
        state.pauseStartMs = Math.min(now, state.pauseStartMs + sleptMs);
      } else if (state.phase === "sleep" && sleptSeconds >= REST_RESET_SECONDS) {
        state.focusSecondsSinceBreak = 0;
      }
      render();
    },
    enterStillThereCheckin(idleSeconds, countdownSeconds) {
      if (!["focus", "stretch", "overtime"].includes(state.phase)) return;
      const totalSec = Math.max(15, Number(countdownSeconds) || 60);
      state.stillThereActive = true;
      state.stillThereIdleMinutes = Math.max(1, Math.round((Number(idleSeconds) || 300) / 60));
      state.stillThereTotalSeconds = totalSec;
      state.stillThereRemainingSeconds = totalSec;
      state.stillTherePromptStartMs = Date.now();
      state.stillThereExpiredSent = false;
      state.expanded = true;
      render();
    },
    dismissStillThereCheckin() {
      if (!state.stillThereActive) return;
      clearStillThereState();
      render();
    },
    enterAwayRecovery(idleSeconds) {
      if (!["focus", "stretch", "overtime"].includes(state.phase)) return;
      clearStillThereState();
      state.craftModeForBlock = false;
      const workedSec = Math.max(60, state.elapsedSeconds - idleSeconds);
      state.awayFrozenElapsed = workedSec;
      state.awayWorkedMinutes = Math.max(1, Math.round(workedSec / 60));
      state.awayDurationMinutes = Math.max(1, Math.round(idleSeconds / 60));
      state.musicPlaying = false;
      state.lastLocalMusicAt = Date.now();
      state.pinnedByRecovery = true;
      awayNote.value = intentInput.value.trim();
      awaySummaryText.textContent = tr("awaySummary", {
        away: state.awayDurationMinutes,
        worked: state.awayWorkedMinutes
      });
      state.phase = "away";
      state.expanded = true;
      render();
    },
    collapseIfNotTyping() {
      if (state.expanded && !isPinnedOpen() && !isAnyInputFocused()) {
        state.expanded = false;
        render();
      }
    },
    collapse() {
      if (state.stillThereActive || state.settingsOpen) return;
      if (state.expanded) {
        if (document.activeElement && document.activeElement.blur) {
          document.activeElement.blur();
        }
        state.pinnedByRecovery = false;
        state.expanded = false;
        render();
      }
    },
    setProximity(wake) {
      if (state.expanded) return;
      const nextHover = Boolean(wake);
      if (state.hovering !== nextHover) {
        state.hovering = nextHover;
        render();
      }
    },
    openFromHost() {
      if (!state.expanded) {
        state.hovering = false;
        setExpanded(true);
      }
    },
    setCompanionOut(out) {
      state.companionOut = Boolean(out);
      state.lastLocalCompanionAt = Date.now();
      lastCompanionSyncKey = "";
      render();
    },
    autoSleepFromFree(fromHost = true) {
      autoSleepFromFree({ fromHost: Boolean(fromHost) });
    },
    triggerWaterFromCompanion() {
      triggerDrink();
    },
    notifyFoxDrinkDone(seq) {
      if (state.phase !== "free") return;
      if (typeof seq === "number" && seq > 0 && seq !== state.drinkSeq) return;
      state.drinkingUntil = 0;
      clearTimeout(drinkRenderTimer);
      render();
    },
    showMusicWarmupHint(appName) {
      state.musicPlaying = false;
      state.lastLocalMusicAt = Date.now();
      if (musicWarmupHint) {
        musicWarmupHint.textContent = tr("musicWarmupHint", { app: appName || state.musicAppName || "Music" });
        musicWarmupHint.classList.remove("is-hidden");
        clearTimeout(warmupHintTimer);
        warmupHintTimer = setTimeout(() => {
          musicWarmupHint.classList.add("is-hidden");
        }, 6000);
      }
      render();
    },
    restoreSession(snap) {
      if (!snap || typeof snap !== "object") return;
      const savedAtMs = Number(snap.savedAtMs) || 0;
      if (savedAtMs > 0 && (Date.now() - savedAtMs) > 6 * 3600 * 1000) return;

      const allowedPhases = new Set(["sleep", "focus", "free", "stretch", "overtime", "pause", "interstitial", "away"]);
      const nextPhase = allowedPhases.has(snap.phase) ? snap.phase : "sleep";

      if (intentInput && typeof snap.intent === "string") intentInput.value = snap.intent;
      if (interstitialNote && typeof snap.interstitialNote === "string") interstitialNote.value = snap.interstitialNote;
      if (interstitialPauseIntent && typeof snap.interstitialPauseIntent === "string") interstitialPauseIntent.value = snap.interstitialPauseIntent;
      if (awayNote && typeof snap.awayNote === "string") awayNote.value = snap.awayNote;

      if (typeof snap.targetSeconds === "number" && snap.targetSeconds >= 60) state.targetSeconds = snap.targetSeconds;
      if (typeof snap.blockStartMs === "number") state.blockStartMs = snap.blockStartMs;
      if (typeof snap.craftModeForBlock === "boolean") state.craftModeForBlock = snap.craftModeForBlock;
      if (typeof snap.musicEnabled === "boolean") state.musicEnabled = snap.musicEnabled;
      if (typeof snap.stretchSignaled === "boolean") state.stretchSignaled = snap.stretchSignaled;
      if (typeof snap.landingSignaled === "boolean") state.landingSignaled = snap.landingSignaled;
      if (typeof snap.completedMinutes === "number") state.completedMinutes = snap.completedMinutes;
      if (typeof snap.completedSeconds === "number") state.completedSeconds = snap.completedSeconds;
      if (typeof snap.completedFromFree === "boolean") state.completedFromFree = snap.completedFromFree;
      if (typeof snap.pendingLunchFromFocus === "boolean") state.pendingLunchFromFocus = snap.pendingLunchFromFocus;
      if (typeof snap.focusSecondsSinceBreak === "number" && snap.focusSecondsSinceBreak >= 0) {
        state.focusSecondsSinceBreak = snap.focusSecondsSinceBreak;
      }
      if (typeof snap.sleepEnteredAtMs === "number") state.sleepEnteredAtMs = snap.sleepEnteredAtMs;
      if (typeof snap.pauseStartMs === "number") state.pauseStartMs = snap.pauseStartMs;
      if (typeof snap.pauseIntent === "string") state.pauseIntent = snap.pauseIntent;
      if (typeof snap.pauseMilestoneNotified === "boolean") state.pauseMilestoneNotified = snap.pauseMilestoneNotified;
      if (typeof snap.awayWorkedMinutes === "number") state.awayWorkedMinutes = snap.awayWorkedMinutes;
      if (typeof snap.awayDurationMinutes === "number") state.awayDurationMinutes = snap.awayDurationMinutes;
      if (typeof snap.awayFrozenElapsed === "number") state.awayFrozenElapsed = snap.awayFrozenElapsed;
      if (typeof snap.companionOut === "boolean") state.companionOut = snap.companionOut;
      if (typeof snap.companionOutBeforeFree === "boolean") {
        state.companionOutBeforeFree = snap.companionOutBeforeFree;
      } else {
        state.companionOutBeforeFree = null;
      }
      if (typeof snap.freeActiveStreakSeconds === "number" && snap.freeActiveStreakSeconds >= 0) {
        state.freeActiveStreakSeconds = snap.freeActiveStreakSeconds;
      }
      if (typeof snap.foxSinceWaterSeconds === "number" && snap.foxSinceWaterSeconds >= 0) {
        state.foxSinceWaterSeconds = snap.foxSinceWaterSeconds;
      }
      if (typeof snap.foxWaterPromptActive === "boolean") state.foxWaterPromptActive = snap.foxWaterPromptActive;
      if (typeof snap.foxWaterPromptSeconds === "number" && snap.foxWaterPromptSeconds >= 0) {
        state.foxWaterPromptSeconds = snap.foxWaterPromptSeconds;
      }
      if (typeof snap.lunchDoneToday === "boolean" && snap.lunchDoneToday) state.lunchDoneToday = true;

      state.phase = nextPhase;
      if (["focus", "free", "stretch", "overtime"].includes(state.phase) && !(state.blockStartMs > 0)) {
        state.phase = "sleep";
      } else if (state.phase === "pause" && !(state.pauseStartMs > 0)) {
        state.phase = "sleep";
      }

      if (state.phase === "free" && !state.craftModeForBlock && savedAtMs > 0 && (Date.now() - savedAtMs) >= FREE_AUTO_SLEEP_SECONDS * 1000) {
        state.phase = "sleep";
        state.companionOut = false;
        state.companionOutBeforeFree = null;
        state.focusSecondsSinceBreak = 0;
        state.sleepEnteredAtMs = Date.now();
      } else if (state.phase === "free" && state.blockStartMs > 0) {
        state.elapsedSeconds = Math.max(0, Math.floor((Date.now() - state.blockStartMs) / 1000));
        state.targetSeconds = 0;
        state.lastFreeTickMs = Date.now();
        if (typeof snap.freeActiveStreakSeconds !== "number" && state.elapsedSeconds > 0) {
          state.freeActiveStreakSeconds = state.focusSecondsSinceBreak + state.elapsedSeconds;
        }
      } else if (["focus", "stretch", "overtime"].includes(state.phase) && state.blockStartMs > 0) {
        state.elapsedSeconds = Math.max(0, Math.floor((Date.now() - state.blockStartMs) / 1000));
        const rem = state.targetSeconds - state.elapsedSeconds;
        if (rem <= 0) {
          state.phase = "overtime";
          state.stretchSignaled = true;
          state.landingSignaled = true;
        } else if (rem <= state.preSignalMinutes * 60) {
          state.phase = "stretch";
          state.stretchSignaled = true;
        } else {
          state.phase = "focus";
        }
      } else if (state.phase === "pause" && state.pauseStartMs > 0) {
        state.pauseElapsedSeconds = Math.max(0, Math.floor((Date.now() - state.pauseStartMs) / 1000));
      } else if (state.phase === "interstitial") {
        state.pinnedByRecovery = true;
        summaryDuration.textContent = tr("summarySimple", { total: state.completedMinutes || 1 });
        summaryHint.textContent = state.pendingLunchFromFocus
          ? tr("summaryHintLunch")
          : (state.completedFromFree ? tr("summaryHintFree") : tr("summaryHintDone"));
        state.expanded = true;
      } else if (state.phase === "away") {
        state.pinnedByRecovery = true;
        awaySummaryText.textContent = tr("awaySummary", { away: state.awayDurationMinutes, worked: state.awayWorkedMinutes });
        state.expanded = true;
      }

      sessionPersistReady = true;
      lastCompanionSyncKey = "";
      lastSavedSessionJson = JSON.stringify(buildSessionSnapshot());
      render();
    }
  };

  render();
  sessionPersistReady = true;
})();
