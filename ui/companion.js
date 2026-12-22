(function () {
  const stage = document.querySelector(".stage");
  const slot = document.getElementById("bunny-slot");
  const hoverPill = document.getElementById("hover-pill");
  const dockBtn = document.getElementById("dock-btn");
  const sprite = window.BreakGuardianBunny.mount(slot);
  const i18n = window.BreakGuardianI18N;

  let hostMood = "focus";
  let hostLang = "en";
  let lastTimer = "Zzz";
  let isHovering = false;
  let isNear = false;

  function applyMood() {
    const keepMood = hostMood === "drink" || hostMood === "happy";
    const effectiveMood = (!keepMood && (isHovering || isNear)) ? "listening" : hostMood;
    window.BreakGuardianBunny.setMood(sprite, effectiveMood);
  }

  function applyLanguage() {
    if (i18n) {
      i18n.applyStatic(hostLang);
      hoverPill.textContent = i18n.t(hostLang, "companionPillTimer", { timer: lastTimer });
    } else {
      hoverPill.textContent = `${lastTimer} · dock back`;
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

  let downPos = null;
  dockBtn.addEventListener("mousedown", (e) => {
    downPos = { x: e.screenX, y: e.screenY };
  });
  dockBtn.addEventListener("click", (e) => {
    // Only dock back if user didn't drag the bunny across the screen
    if (downPos && Math.hypot(e.screenX - downPos.x, e.screenY - downPos.y) > 5) {
      return;
    }
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.companion) {
      window.webkit.messageHandlers.companion.postMessage({ type: "dockBack" });
    }
  });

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
          : `${lastTimer} · dock back`;
      }
      if (typeof payload.mood === "string" && payload.mood && payload.mood !== hostMood) {
        hostMood = payload.mood;
        applyMood();
      }
    },
    setProximity(near, hovering) {
      isNear = Boolean(near);
      if (hovering !== undefined) {
        stage.classList.toggle("is-hovering", Boolean(hovering));
      }
      applyMood();
    }
  };
})();
