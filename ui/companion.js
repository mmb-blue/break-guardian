(function () {
  const stage = document.querySelector(".stage");
  const slot = document.getElementById("bunny-slot");
  const hoverPill = document.getElementById("hover-pill");
  const resetCornerBtn = document.getElementById("reset-corner-btn");
  const dockBtn = document.getElementById("dock-btn");
  const i18n = window.BreakGuardianI18N;

  let species = "bunny";
  let sprite = window.BreakGuardianBunny.mount(slot);
  let hostMood = "focus";
  let hostPhase = "focus";
  let hostLang = "en";
  let lastTimer = "Zzz";
  let isHovering = false;
  let isNear = false;

  // Fox-only local one-shot state (pet / drinking)
  let foxActionMood = null;
  let foxActionToken = 0;
  let foxActionGuardTimer = null;
  let lastDrinkSeq = 0;
  let pendingFoxDrinkClick = false;
  let pendingFoxDrinkTimer = null;

  function postCompanion(payload) {
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.companion) {
      window.webkit.messageHandlers.companion.postMessage(payload);
    }
  }

  function clearFoxAction() {
    foxActionToken += 1;
    if (foxActionGuardTimer) {
      clearTimeout(foxActionGuardTimer);
      foxActionGuardTimer = null;
    }
    foxActionMood = null;
    pendingFoxDrinkClick = false;
    if (pendingFoxDrinkTimer) {
      clearTimeout(pendingFoxDrinkTimer);
      pendingFoxDrinkTimer = null;
    }
  }

  function applyTooltips() {
    if (!i18n) return;
    if (species === "fox") {
      const btnKey = hostMood === "water" ? "companionFoxWaterTitle" : "companionFoxBtnTitle";
      dockBtn.setAttribute("title", i18n.t(hostLang, btnKey));
      if (resetCornerBtn) {
        resetCornerBtn.setAttribute("title", i18n.t(hostLang, "companionResetTitle"));
        resetCornerBtn.setAttribute("aria-label", i18n.t(hostLang, "companionFoxResetAria"));
      }
      return;
    }
    dockBtn.setAttribute("title", i18n.t(hostLang, "companionBtnTitle"));
    if (resetCornerBtn) {
      resetCornerBtn.setAttribute("title", i18n.t(hostLang, "companionResetTitle"));
      resetCornerBtn.setAttribute("aria-label", i18n.t(hostLang, "companionResetAria"));
    }
  }

  function setSpecies(nextSpecies, initialMood) {
    const norm = (nextSpecies === "fox" && window.BreakGuardianFox) ? "fox" : "bunny";
    if (norm === species) return;

    if (species === "fox" && window.BreakGuardianFox && typeof window.BreakGuardianFox.unmount === "function") {
      window.BreakGuardianFox.unmount(sprite);
    } else if (window.BreakGuardianBunny && typeof window.BreakGuardianBunny.unmount === "function") {
      window.BreakGuardianBunny.unmount(sprite);
    }
    clearFoxAction();

    species = norm;
    stage.setAttribute("data-species", species);
    if (species === "fox") {
      sprite = window.BreakGuardianFox.mount(slot, initialMood || "chill");
    } else {
      sprite = window.BreakGuardianBunny.mount(slot);
    }
    applyTooltips();
  }

  function applyMood() {
    stage.setAttribute("data-state", hostPhase);
    stage.setAttribute("data-species", species);
    if (species === "fox") {
      if (foxActionMood) {
        applyTooltips();
        return;
      }
      // Proximity (100px) and hover NEVER switch the fox to listening
      window.BreakGuardianFox.setMood(sprite, hostMood || "chill", false, null);
      applyTooltips();
      return;
    }
    const keepMood = hostMood === "drink" || hostMood === "happy";
    const effectiveMood = (!keepMood && (isHovering || isNear)) ? "listening" : hostMood;
    window.BreakGuardianBunny.setMood(sprite, effectiveMood);
    applyTooltips();
  }

  function triggerFoxOneShot(mood) {
    if (species !== "fox" || !window.BreakGuardianFox) return;
    foxActionToken += 1;
    const myToken = foxActionToken;
    foxActionMood = mood;
    if (foxActionGuardTimer) clearTimeout(foxActionGuardTimer);

    const finish = () => {
      if (foxActionToken !== myToken) return;
      if (foxActionGuardTimer) {
        clearTimeout(foxActionGuardTimer);
        foxActionGuardTimer = null;
      }
      const finishedMood = foxActionMood;
      foxActionMood = null;
      if (finishedMood === "drinking") {
        pendingFoxDrinkClick = false;
        if (pendingFoxDrinkTimer) {
          clearTimeout(pendingFoxDrinkTimer);
          pendingFoxDrinkTimer = null;
        }
        postCompanion({ type: "foxDrinkDone", drinkSeq: lastDrinkSeq });
        if (hostMood === "drinking") {
          hostMood = "chill";
        }
      }
      applyMood();
    };

    foxActionGuardTimer = setTimeout(finish, 4500);
    window.BreakGuardianFox.setMood(sprite, mood, true, finish);
    applyTooltips();
  }

  function applyLanguage() {
    if (i18n) {
      i18n.applyStatic(hostLang);
      hoverPill.textContent = i18n.t(hostLang, "companionPillTimer", { timer: lastTimer });
    } else {
      hoverPill.textContent = lastTimer;
    }
    applyTooltips();
  }

  stage.setAttribute("data-species", species);
  applyMood();
  applyLanguage();

  const isNative = Boolean(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.companion);

  stage.addEventListener("mouseenter", () => {
    isHovering = true;
    if (!isNative) stage.classList.add("is-hovering");
    applyMood();
  });
  stage.addEventListener("mouseleave", () => {
    isHovering = false;
    stage.classList.remove("is-hovering");
    applyMood();
  });

  let dragState = null;
  let suppressNextClick = false;
  dockBtn.addEventListener("pointerdown", (e) => {
    if (e.button !== 0) return;
    suppressNextClick = false;
    dragState = {
      pointerId: e.pointerId,
      startX: e.screenX,
      startY: e.screenY,
      lastX: e.screenX,
      lastY: e.screenY,
      moved: false
    };
    if (typeof dockBtn.setPointerCapture === "function") {
      try { dockBtn.setPointerCapture(e.pointerId); } catch (_) {}
    }
    postCompanion({ type: "dragStart" });
  });
  dockBtn.addEventListener("pointermove", (e) => {
    if (!dragState || e.pointerId !== dragState.pointerId) return;
    if (!dragState.moved && Math.hypot(e.screenX - dragState.startX, e.screenY - dragState.startY) <= 4) {
      return;
    }
    dragState.moved = true;
    suppressNextClick = true;
    dockBtn.classList.add("is-dragging");
    dragState.lastX = e.screenX;
    dragState.lastY = e.screenY;
    postCompanion({ type: "dragMove" });
  });
  const endDrag = (e) => {
    if (!dragState || (e && e.pointerId !== undefined && e.pointerId !== dragState.pointerId)) return;
    dockBtn.classList.remove("is-dragging");
    const didMove = dragState.moved;
    if (didMove) {
      suppressNextClick = true;
      setTimeout(() => { suppressNextClick = false; }, 120);
      postCompanion({ type: "dragEnd" });
    }
    dragState = null;
  };
  dockBtn.addEventListener("pointerup", endDrag);
  dockBtn.addEventListener("pointercancel", endDrag);

  dockBtn.addEventListener("click", () => {
    if (suppressNextClick) {
      suppressNextClick = false;
      return;
    }
    if (species === "fox") {
      if (foxActionMood === "drinking" || pendingFoxDrinkClick) {
        return;
      }
      if (hostMood === "water") {
        pendingFoxDrinkClick = true;
        if (pendingFoxDrinkTimer) clearTimeout(pendingFoxDrinkTimer);
        pendingFoxDrinkTimer = setTimeout(() => {
          pendingFoxDrinkClick = false;
          pendingFoxDrinkTimer = null;
        }, 2500);
        hostMood = "drinking";
        triggerFoxOneShot("drinking");
        postCompanion({ type: "foxDrink" });
        return;
      }
      triggerFoxOneShot("pet");
      return;
    }
    postCompanion({ type: "dockBack" });
  });

  if (resetCornerBtn) {
    resetCornerBtn.addEventListener("click", (e) => {
      e.stopPropagation();
      isHovering = false;
      isNear = false;
      stage.classList.remove("is-hovering");
      applyMood();
      postCompanion({ type: "resetCorner" });
    });
  }

  window.CompanionHost = {
    sync(payload) {
      if (!payload || typeof payload !== "object") return;
      if (typeof payload.language === "string" && i18n) {
        const nextLang = i18n.normalize(payload.language);
        if (nextLang !== hostLang) {
          hostLang = nextLang;
          i18n.applyStatic(hostLang);
        }
      }

      const incomingSpecies = payload.species === "fox"
        ? "fox"
        : (payload.species === "bunny" ? "bunny" : species);
      const speciesChanged = incomingSpecies !== species;
      if (speciesChanged) {
        const initialMood = (typeof payload.mood === "string" && payload.mood)
          ? payload.mood
          : (incomingSpecies === "fox" ? "chill" : "focus");
        hostMood = initialMood;
        setSpecies(incomingSpecies, initialMood);
      }

      if (typeof payload.timer === "string" && payload.timer) {
        lastTimer = payload.timer;
        hoverPill.textContent = i18n
          ? i18n.t(hostLang, "companionPillTimer", { timer: lastTimer })
          : lastTimer;
      }
      if (typeof payload.phase === "string" && payload.phase) {
        hostPhase = payload.phase;
        stage.setAttribute("data-state", hostPhase);
      } else if (typeof payload.mood === "string" && payload.mood && payload.mood !== "listening") {
        hostPhase = payload.mood;
        stage.setAttribute("data-state", hostPhase);
      }

      const incomingDrinkSeq = typeof payload.drinkSeq === "number" ? payload.drinkSeq : lastDrinkSeq;
      if (species === "fox") {
        if (payload.mood === "drinking") {
          const isNewDrink = incomingDrinkSeq > lastDrinkSeq;
          if (isNewDrink) lastDrinkSeq = incomingDrinkSeq;
          hostMood = "drinking";
          if (pendingFoxDrinkClick) {
            pendingFoxDrinkClick = false;
            if (pendingFoxDrinkTimer) {
              clearTimeout(pendingFoxDrinkTimer);
              pendingFoxDrinkTimer = null;
            }
            applyTooltips();
            return;
          }
          if (isNewDrink || foxActionMood !== "drinking") {
            triggerFoxOneShot("drinking");
            return;
          }
          applyTooltips();
          return;
        }
        if (incomingDrinkSeq > lastDrinkSeq) lastDrinkSeq = incomingDrinkSeq;
        if (typeof payload.mood === "string" && payload.mood) {
          const moodChanged = payload.mood !== hostMood || speciesChanged;
          hostMood = payload.mood;
          if (moodChanged || !foxActionMood) {
            applyMood();
            return;
          }
        }
        applyTooltips();
        return;
      }

      if (typeof payload.mood === "string" && payload.mood && (payload.mood !== hostMood || speciesChanged)) {
        hostMood = payload.mood;
        applyMood();
      } else {
        applyTooltips();
      }
    },
    setProximity(near, hovering) {
      isNear = Boolean(near);
      if (hovering !== undefined) {
        isHovering = Boolean(hovering);
        stage.classList.toggle("is-hovering", isHovering);
      }
      applyMood();
    },
    resetLocalActions() {
      clearFoxAction();
      isHovering = false;
      isNear = false;
      stage.classList.remove("is-hovering");
      applyMood();
    }
  };
})();
