(function (global) {
  const STRINGS = {
    en: {
      // Static HTML & Aria
      openPillAria: "Open Break Guardian",
      pillWaterTitle: "Drank a glass of water (+1)",
      switchScreenTitle: "Switch display (or right-click pill)",
      switchScreenAria: "Switch display",
      presetCustomSub: "Custom",
      presetFreeSub: "Free",
      presetPauseTitle: "Break",
      durationLabel: "Duration (min)",
      focusIntentPlaceholder: "Block intent (optional)...",
      pauseIntentPlaceholder: "Break intent (optional)...",
      musicWithBlock: "Music with block",
      cutMusic: "Stop music",
      startBlockBtn: "Start focus block",
      startPauseBtn: "Start break",
      eatBtn: "Lunch break",
      musicQuickLabel: "Pause music",
      musicPlayLabel: "Play music",
      cancelTitle: "Cancel without logging",
      cancelBtn: "Cancel",
      finishBtn: "Finish -> Break",
      summaryHintDefault: "Block completed",
      focusLogPlaceholder: "What did you finish? (optional)",
      sleepInsteadBtn: "Rest",
      launchPauseBtn: "Start break",
      skipLogBtn: "Skip",
      saveLunchLogBtn: "Save & Lunch",
      pauseRunningDefault: "Break running",
      pauseSleepTitle: "End break and let bunny rest",
      pauseSleepBtn: "Go to sleep",
      resumeFocusBtn: "Back to focus",
      awayDefaultSummary: "Session paused at 20 min",
      awayNotePlaceholder: "What were you up to? (optional)",
      awaySaveBtn: "Save -> Break",
      awayResumeBtn: "Resume block",
      stillTherePromptTitle: "Still there?",
      stillThereCopy: "No keyboard or mouse activity for {min} min — still working?",
      stillThereContinueBtn: "Yes, still here",
      stillThereCraftBtn: "Switch to Off-screen",
      stillTherePauseBtn: "Pause",
      workModeOffline: "Off-screen session",
      workModeOfflineTitle: "Keep timer & music running without idle auto-pause",
      badgeStillThere: "Still there?",
      subStillThere: "Auto-pause in {sec}s",
      pillStillThere: "Here? {sec}s",
      badgeFocusCraft: "Focus · Off-screen",
      lunchCopy: "It's past 1 PM and you haven't logged a lunch break yet.",
      lunchLaterBtn: "Later",
      lunchDoneBtn: "Taking lunch",
      cardWaterLabel: "+1 glass",
      footerMain: "Main",

      // Settings & First-Launch Setup
      settingsBtnTitle: "Settings",
      settingsBtnAria: "Settings",
      badgeWelcome: "Welcome",
      subWelcome: "Quick setup (10 sec)",
      badgeSettings: "Settings",
      subSettings: "Language, music & logs",
      settingsLangLabel: "Language",
      settingsMusicLabel: "Music player",
      settingsMusicNone: "None (disabled)",
      settingsBrowseAppBtn: "Browse…",
      settingsLogsLabel: "Daily session logs",
      logFmtNone: "Timeline only (~/.break-guardian/events.log)",
      logFmtMarkdown: "Markdown folder (YYYY-MM-DD.md)",
      logFmtObsidian: "Obsidian Daily Notes",
      logFmtJsonl: "JSONL (scripts / Notion)",
      settingsDirPlaceholder: "Choose a destination folder...",
      settingsChooseDirBtn: "Choose…",
      settingsDirRequired: "Please choose a folder for daily logs.",
      settingsOpenLogsBtn: "Open logs ↗",
      settingsSaveBtn: "Save",
      settingsSaveStartBtn: "Save & start",
      settingsSkipBtn: "Skip",
      updateCheckBtn: "Check updates",
      updateCheckingBtn: "Checking…",
      updateInstallBtn: "Update v{ver}",
      updateInstallingBtn: "Updating…",
      updateUpToDate: "v{ver} · Up to date",
      updateAvailableText: "v{ver} available (current v{cur})",
      updateErrorText: "v{cur} · Check failed",

      // Dynamic pill & header states
      pillWake: "Ready?",
      pillSleep: "Zzz",
      pillLunch: "Lunch?",
      pillAway: "Break {min}m",
      pillInterstitialLunch: "Log?",
      pillInterstitial: "Wrap-up",
      pillPause: "Break {mmss}{suffix}",
      pillMicPrefix: "Mic · ",
      bunnyRecallTitle: "Call bunny back into the notch",
      bunnyPopOutTitle: "Pop bunny out onto your desktop",
      musicOpenTitle: "Open {app} to change music",

      badgeSleepPause: "Start a break",
      badgeSleep: "Bunny resting",
      subSleep: "Quiet until you start",
      badgeFocusMic: "Focus · Mic active",
      badgeFocus: "Focusing",
      badgeStretch: "Wind-down",
      subStretch: "Less than 5 min remaining",
      badgeOvertime: "Landing mode",
      subOvertime: "Gentle overtime (+{mmss})",
      badgeInterLunch: "Log before lunch",
      badgeInter: "Wrap-up",
      subInterLunch: "Save your block before breaking",
      subInter: "Focus log + Break intent",
      badgePauseReady: "Break · 3 min ✓",
      subPauseReady: "Rest complete — ready when you are",
      badgePause: "On a break",
      subPause: "Open break timer",
      badgeAway: "Away detected",
      subAway: "Away ~{min} min",
      badgeLunch: "Lunch break?",
      subLunch: "Gentle check-in",
      sessionFallback: "Session {min} min",
      pauseFreeFallback: "Free break",
      summaryOver: "{total} min (incl. +{over}m landing)",
      summarySimple: "{total} min",
      summaryHintLunch: "Before lunch",
      summaryHintDone: "Block completed",
      awaySummary: "Away ~{away} min · Paused at {worked} min",

      // Companion
      companionPillDefault: "Zzz · dock back",
      companionPillTimer: "{timer} · dock back",
      companionBtnTitle: "Click to dock bunny back (or drag to move)"
    },
    fr: {
      openPillAria: "Ouvrir Break Guardian",
      pillWaterTitle: "J'ai bu un verre d'eau (+1)",
      switchScreenTitle: "Changer d'écran (ou clic droit sur la pilule)",
      switchScreenAria: "Changer d'écran",
      presetCustomSub: "Libre",
      presetFreeSub: "Libre",
      presetPauseTitle: "Pause",
      durationLabel: "Durée (min)",
      focusIntentPlaceholder: "Intention du bloc (optionnel)…",
      pauseIntentPlaceholder: "Intention de ma pause… (optionnel)",
      musicWithBlock: "Musique avec le bloc",
      cutMusic: "Couper la musique",
      startBlockBtn: "Démarrer le bloc",
      startPauseBtn: "Lancer la pause",
      eatBtn: "Je vais manger",
      musicQuickLabel: "Pause musique",
      musicPlayLabel: "Play musique",
      cancelTitle: "Annuler sans logger",
      cancelBtn: "Annuler",
      finishBtn: "J'ai fini → Pause",
      summaryHintDefault: "Bloc bouclé",
      focusLogPlaceholder: "Ce que j'ai fait… (log Focus, optionnel)",
      sleepInsteadBtn: "Dormir",
      launchPauseBtn: "Lancer la pause",
      skipLogBtn: "Passer",
      saveLunchLogBtn: "Enregistrer & Bon app'",
      pauseRunningDefault: "Pause en cours",
      pauseSleepTitle: "Couper la pause et endormir le lapin",
      pauseSleepBtn: "Passer en dodo",
      resumeFocusBtn: "Reprendre un focus",
      awayDefaultSummary: "Session figée à 20 min",
      awayNotePlaceholder: "Ce que j'ai fait… (optionnel)",
      awaySaveBtn: "Enregistrer → Pause",
      awayResumeBtn: "Reprendre le bloc",
      stillTherePromptTitle: "Toujours là ?",
      stillThereCopy: "Aucune activité clavier/souris depuis {min} min — tu continues ?",
      stillThereContinueBtn: "Oui, je continue",
      stillThereCraftBtn: "Passer hors ordi",
      stillTherePauseBtn: "Mettre en pause",
      workModeOffline: "Session hors ordi",
      workModeOfflineTitle: "Garde le timer et la musique actifs sans veille auto",
      badgeStillThere: "Toujours là ?",
      subStillThere: "Pause auto dans {sec}s",
      pillStillThere: "Là ? {sec}s",
      badgeFocusCraft: "Focus · Hors ordi",
      lunchCopy: "Il est passé 13h et aucune pause déj n'a encore été lancée aujourd'hui.",
      lunchLaterBtn: "Plus tard",
      lunchDoneBtn: "Je vais manger",
      cardWaterLabel: "+1 verre",
      footerMain: "Principal",

      // Settings & First-Launch Setup
      settingsBtnTitle: "Réglages",
      settingsBtnAria: "Réglages",
      badgeWelcome: "Bienvenue",
      subWelcome: "Réglage rapide (10 sec)",
      badgeSettings: "Réglages",
      subSettings: "Langue, musique & logs",
      settingsLangLabel: "Langue",
      settingsMusicLabel: "App de musique",
      settingsMusicNone: "Aucune (désactivé)",
      settingsBrowseAppBtn: "Choisir…",
      settingsLogsLabel: "Journal quotidien",
      logFmtNone: "Timeline seule (~/.break-guardian/events.log)",
      logFmtMarkdown: "Dossier Markdown (YYYY-MM-DD.md)",
      logFmtObsidian: "Obsidian Daily Notes",
      logFmtJsonl: "JSONL (scripts / Notion)",
      settingsDirPlaceholder: "Choisir un dossier de destination…",
      settingsChooseDirBtn: "Dossier…",
      settingsDirRequired: "Choisis d'abord un dossier pour enregistrer les logs.",
      settingsOpenLogsBtn: "Ouvrir mes logs ↗",
      settingsSaveBtn: "Enregistrer",
      settingsSaveStartBtn: "Enregistrer et démarrer",
      settingsSkipBtn: "Passer",
      updateCheckBtn: "Mises à jour",
      updateCheckingBtn: "Vérification…",
      updateInstallBtn: "Installer v{ver}",
      updateInstallingBtn: "Mise à jour…",
      updateUpToDate: "v{ver} · À jour",
      updateAvailableText: "v{ver} dispo (actuelle v{cur})",
      updateErrorText: "v{cur} · Échec vérif",

      pillWake: "Prêt ?",
      pillSleep: "Zzz",
      pillLunch: "Déj ?",
      pillAway: "Pause {min}m",
      pillInterstitialLunch: "Log ?",
      pillInterstitial: "Entre-deux",
      pillPause: "Pause {mmss}{suffix}",
      pillMicPrefix: "Micro · ",
      bunnyRecallTitle: "Rappeler le lapin dans son terrier",
      bunnyPopOutTitle: "Sortir le lapin sur l'écran",
      musicOpenTitle: "Ouvrir {app} pour changer de playlist",

      badgeSleepPause: "Lancer une pause",
      badgeSleep: "Lapin au repos",
      subSleep: "Aucun rappel subi",
      badgeFocusMic: "Focus · Micro actif",
      badgeFocus: "Focus actif",
      badgeStretch: "Pré-atterrissage",
      subStretch: "Fin de bloc dans moins de 5 min",
      badgeOvertime: "Mode Atterrissage",
      subOvertime: "Temps de rab bienveillant (+{mmss})",
      badgeInterLunch: "Log avant le déjeuner",
      badgeInter: "Entre-deux",
      subInterLunch: "Sauve ton bloc avant de couper",
      subInter: "Log Focus + Intention de pause",
      badgePauseReady: "Pause · 3 min ✓",
      subPauseReady: "Coupure validée — prêt pour la suite",
      badgePause: "Pause en cours",
      subPause: "Chronomètre libre",
      badgeAway: "Absence détectée",
      subAway: "Absente ~{min} min",
      badgeLunch: "Pause déjeuner ?",
      subLunch: "Rappel doux",
      sessionFallback: "Session {min} min",
      pauseFreeFallback: "Pause libre",
      summaryOver: "{total} min (dont +{over}m atterrissage)",
      summarySimple: "{total} min",
      summaryHintLunch: "Avant déjeuner",
      summaryHintDone: "Bloc bouclé",
      awaySummary: "Absence ~{away} min · Figé à {worked} min",

      companionPillDefault: "Zzz · rentrer",
      companionPillTimer: "{timer} · rentrer",
      companionBtnTitle: "Cliquer pour faire rentrer le lapin (ou glisser pour déplacer)"
    }
  };

  function normalize(lang) {
    return typeof lang === "string" && lang.trim().toLowerCase().startsWith("fr") ? "fr" : "en";
  }

  function t(lang, key, vars) {
    const dict = STRINGS[normalize(lang)] || STRINGS.en;
    let out = dict[key] ?? STRINGS.en[key] ?? key;
    if (vars && typeof vars === "object") {
      for (const [k, v] of Object.entries(vars)) {
        out = out.split(`{${k}}`).join(String(v));
      }
    }
    return out;
  }

  function applyStatic(lang) {
    const norm = normalize(lang);
    if (typeof document === "undefined") return norm;
    if (document.documentElement) {
      document.documentElement.lang = norm;
    }
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      el.textContent = t(norm, el.getAttribute("data-i18n"));
    });
    document.querySelectorAll("[data-i18n-placeholder]").forEach((el) => {
      el.setAttribute("placeholder", t(norm, el.getAttribute("data-i18n-placeholder")));
    });
    document.querySelectorAll("[data-i18n-title]").forEach((el) => {
      el.setAttribute("title", t(norm, el.getAttribute("data-i18n-title")));
    });
    document.querySelectorAll("[data-i18n-aria]").forEach((el) => {
      el.setAttribute("aria-label", t(norm, el.getAttribute("data-i18n-aria")));
    });
    return norm;
  }

  global.BreakGuardianI18N = { normalize, t, applyStatic };
})(window);
