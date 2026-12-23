(function () {
  const stage = document.querySelector(".stage");
  const slot = document.getElementById("bunny-slot");
  const hoverPill = document.getElementById("hover-pill");
  const resetCornerBtn = document.getElementById("reset-corner-btn");
  const dockBtn = document.getElementById("dock-btn");
  const sprite = window.BreakGuardianBunny.mount(slot);
  const i18n = window.BreakGuardianI18N;

  let hostMood = "focus";
  let hostPhase = "focus";
  let hostLang = "en";
  let lastTimer = "Zzz";
  let isHovering = false;
  let isNear = false;

  function applyMood() {
    const keepMood = hostMood === "drink" || hostMood === "happy";
    const effectiveMood = (!keepMood && (isHovering || isNear)) ? "listening" : hostMood;
    stage.setAttribute("data-state", hostPhase);
    window.BreakGuardianBunny.setMood(sprite, effectiveMood);
  }

  function applyLanguage() {
    if (i18n) {
      i18n.applyStatic(hostLang);
      hoverPill.textContent = i18n.t(hostLang, "companionPillTimer", { timer: lastTimer });
    } else {
      hoverPill.textContent = lastTimer;
    }
  }

  applyMood();
  applyLanguage();

  stage.addEventListener("mouseenter", () => {
    isHovering = true;
    applyMood();
  });
  stage.addEventListener("mouseleave", () => {
    isHovering = false;
    stage.classList.remove("is-hovering");
    applyMood();
  });

  function postCompanion(payload) {
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.companion) {
      window.webkit.messageHandlers.companion.postMessage(payload);
    }
  }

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
      if (typeof payload.mood === "string" && payload.mood && payload.mood !== hostMood) {
        hostMood = payload.mood;
        applyMood();
      }
    },
    setProximity(near, hovering) {
      isNear = Boolean(near);
      if (hovering !== undefined) {
        isHovering = Boolean(hovering);
        stage.classList.toggle("is-hovering", isHovering);
      }
      applyMood();
    }
  };
})();
