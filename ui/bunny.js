(function (global) {
  const SPRITE_ANIMS = {
    sleep:       { row: 0, seq: [0, 1, 2], organic: { restMin: 3200, restRange: 3000, advanceChance: 0.45, advanceMs: 550, blinkMs: 600 } },
    listening:   { row: 1, seq: [1, 0, 2], organic: { restMin: 1800, restRange: 2200, advanceChance: 0.50, advanceMs: 480, blinkMs: 520 } },
    focus:       { row: 2, seq: [0, 1, 2], organic: { restMin: 3600, restRange: 3800, advanceChance: 0.38, advanceMs: 420, blinkMs: 340 } },
    meeting:     { row: 2, seq: [0, 1, 2], organic: { restMin: 4000, restRange: 4000, advanceChance: 0,    advanceMs: 0,   blinkMs: 320 } },
    stretch:     { row: 3, seq: [0, 1, 1], organic: { restMin: 2600, restRange: 2600, advanceChance: 0.50, advanceMs: 650, blinkMs: 650 } },
    overtime:    { row: 4, seq: [0, 1, 2], organic: { restMin: 3200, restRange: 3600, advanceChance: 0.25, advanceMs: 380, blinkMs: 360 } },
    away:        { row: 1, seq: [0, 1, 2], organic: { restMin: 3600, restRange: 3600, advanceChance: 0.40, advanceMs: 520, blinkMs: 520 } },
    pause:       { row: 0, seq: [0, 1, 2], organic: { restMin: 3000, restRange: 2800, advanceChance: 0.45, advanceMs: 520, blinkMs: 580 } },
    pause_ready: { row: 4, seq: [0, 1, 2, 1], ms: 260 },
    happy:       { row: 4, seq: [0, 1, 2, 1], ms: 320 },
    drink:       { row: 5, seq: [0, 1, 2, 1], ms: 340 },
    lunch:       { row: 6, seq: [0, 1, 2], organic: { restMin: 2600, restRange: 2800, advanceChance: 0.55, advanceMs: 480, blinkMs: 520 } }
  };

  const SPRITE_ROWS = 7;
  const instances = new WeakMap();

  function applyFrame(el, cfg, step) {
    const col = cfg.seq[step % cfg.seq.length];
    const x = col * 50; // 3 cols -> 0%, 50%, 100%
    const y = +(cfg.row * (100 / (SPRITE_ROWS - 1))).toFixed(4); // 7 rows -> 0%..100%
    el.style.backgroundPosition = `${x}% ${y}%`;
  }

  function clearTimers(state) {
    if (state.timer) {
      clearInterval(state.timer);
      state.timer = null;
    }
    if (state.timeout) {
      clearTimeout(state.timeout);
      state.timeout = null;
    }
  }

  function scheduleOrganicStep(el, state, cfg) {
    const token = state.token;
    const o = cfg.organic;
    const restMs = o.restMin + Math.floor(Math.random() * o.restRange);
    state.timeout = setTimeout(() => {
      if (instances.get(el)?.token !== token) return;

      // Pick ONE random micro-movement (hop/advance OR eyes/head), never chained back-to-back
      const doAdvance = o.advanceChance > 0 && Math.random() < o.advanceChance;
      const actionStep = doAdvance ? 1 : 2;
      const actionMs = doAdvance ? o.advanceMs : o.blinkMs;
      applyFrame(el, cfg, actionStep);

      state.timeout = setTimeout(() => {
        if (instances.get(el)?.token !== token) return;
        applyFrame(el, cfg, 0);
        scheduleOrganicStep(el, state, cfg);
      }, actionMs);
    }, restMs);
  }

  function startLoop(el, mood) {
    const state = instances.get(el) || { mood: null, timer: null, timeout: null, step: 0, token: 0 };
    if (state.mood === mood && (state.timer || state.timeout)) return;

    clearTimers(state);
    state.token += 1;
    const cfg = SPRITE_ANIMS[mood] || SPRITE_ANIMS.sleep;
    state.mood = mood;
    state.step = 0;
    applyFrame(el, cfg, 0);

    if (cfg.organic) {
      scheduleOrganicStep(el, state, cfg);
    } else {
      state.timer = setInterval(() => {
        state.step += 1;
        applyFrame(el, cfg, state.step);
      }, cfg.ms);
    }

    instances.set(el, state);
  }

  global.BreakGuardianBunny = {
    mount(container) {
      const el = document.createElement("div");
      el.className = "bunny-sprite";
      el.setAttribute("data-mood", "sleep");
      el.setAttribute("aria-hidden", "true");
      container.replaceChildren(el);
      startLoop(el, "sleep");
      return el;
    },
    setMood(el, mood) {
      if (!el) return;
      el.setAttribute("data-mood", mood);
      startLoop(el, mood);
    }
  };
})(window);
