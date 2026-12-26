(function (global) {
  // 3 columns x 10 rows quadruped mouthless fox sprite sheet (assets/fox-sprites.png)
  // Row 0: sleep     (curled soft cloud — gentle breathing shift)
  // Row 1: chill     (sitting serene on 4 paws, gentle head tilt, soft blink)
  // Row 2: pet       (brief tender closed eyes, tiny heart, serene smile)
  // Row 3: water     (quadruped beside pastel water bowl -> leans down to lap -> happy smile)
  // Row 4: eat       (reserved from tame-guardian — unused in Break Guardian)
  // Row 5: play_star (quadruped spots floor star -> gentle paw boop -> cozy cheek nuzzle on floor)
  // Row 6: impatient (joyful play bow: front paws low, butt high, tail wag left <-> right -> hopeful seated tilt)
  // Row 7: tired     (seated fighting sleep: droopy ears -> nods off -> startled wake-up .is-startle)
  // Row 8: groom     (ear & cheek washing with front paw -> fresh perked settle)
  // Row 9: stretch   (lazy calm floor stretch -> cozy seated settle)
  const SPRITE_ROWS = 10;
  const instances = new WeakMap();

  const randInt = (min, max) => min + Math.floor(Math.random() * (max - min + 1));

  function buildGroomSteps() {
    return [
      { row: 8, col: 0, ms: 440 },
      { row: 8, col: 1, ms: 340 },
      { row: 8, col: 0, ms: 260 },
      { row: 8, col: 1, ms: 360 },
      { row: 8, col: 2, ms: 720 }
    ];
  }

  function buildStretchSteps() {
    return [
      { row: 9, col: 0, ms: 620 },
      { row: 9, col: 1, ms: 1450 },
      { row: 9, col: 0, ms: 460 },
      { row: 9, col: 2, ms: 800 }
    ];
  }

  function buildPlayStarSteps() {
    return [
      { row: 5, col: 0, ms: 460 },
      { row: 5, col: 1, ms: 360 },
      { row: 5, col: 0, ms: 260 },
      { row: 5, col: 1, ms: 380 },
      { row: 5, col: 2, ms: 1250 }
    ];
  }

  function buildBlinkSteps() {
    if (Math.random() < 0.45) {
      return [
        { row: 1, col: 2, ms: 220 },
        { row: 1, col: 0, ms: 180 },
        { row: 1, col: 2, ms: 260 }
      ];
    }
    return [{ row: 1, col: 2, ms: 300 }];
  }

  // Living autonomous calm chill: grooming, stretch, head tilt, spontaneous solo star play, blinks
  function buildChillSteps() {
    const roll = Math.random();
    if (roll < 0.24) return buildGroomSteps();
    if (roll < 0.40) return buildStretchSteps();
    if (roll < 0.62) {
      if (Math.random() < 0.55) {
        return [
          { row: 1, col: 1, ms: 1250 },
          { row: 1, col: 2, ms: 300 }
        ];
      }
      return [
        { row: 6, col: 2, ms: 1250 },
        { row: 1, col: 2, ms: 280 }
      ];
    }
    if (roll < 0.73) return buildPlayStarSteps();
    if (roll < 0.81) {
      return [
        { row: 2, col: 0, ms: 620 },
        { row: 2, col: 2, ms: 850 }
      ];
    }
    return buildBlinkSteps();
  }

  // Joyful play-bow break invitation at 90 min (zero guilt/grumpiness)
  function buildImpatientSteps() {
    const wags = randInt(3, 4);
    const steps = [];
    for (let i = 0; i < wags; i++) {
      steps.push({ row: 6, col: 0, ms: 240 });
      steps.push({ row: 6, col: 1, ms: 240 });
    }
    steps.push({ row: 6, col: 2, ms: 1450 });
    return steps;
  }

  // Seated fighting sleep at 115 min (droopy ears -> nod off -> startled wake-up)
  function buildTiredSteps() {
    const nods = randInt(2, 3);
    const steps = [{ row: 7, col: 0, ms: randInt(850, 1150) }];
    for (let i = 0; i < nods; i++) {
      steps.push({ row: 7, col: 1, ms: randInt(950, 1300) });
      steps.push({ row: 7, col: 2, ms: randInt(520, 680), cls: "is-startle" });
      if (i < nods - 1) {
        steps.push({ row: 7, col: 0, ms: randInt(900, 1450) });
      }
    }
    steps.push({ row: 7, col: 0, ms: 650 });
    return steps;
  }

  // Quadruped lapping from water bowl (2 soft laps -> content smile, ~2.64s)
  function buildDrinkingSteps() {
    return [
      { row: 3, col: 0, ms: 460 },
      { row: 3, col: 1, ms: 440 },
      { row: 3, col: 0, ms: 260 },
      { row: 3, col: 1, ms: 480 },
      { row: 3, col: 2, ms: 1000 }
    ];
  }

  // Tender pet reaction (~2.17s)
  function buildPetSteps() {
    return [
      { row: 2, col: 0, ms: 500 },
      { row: 2, col: 1, ms: 950 },
      { row: 2, col: 2, ms: 720 }
    ];
  }

  const MOOD_PROGRAMS = {
    sleep: {
      base: { row: 0, col: 0 },
      restMs: [5500, 13000],
      pickSteps: () => [
        { row: 0, col: 1, ms: 1100 },
        { row: 0, col: 2, ms: 1200 }
      ]
    },
    chill: {
      base: { row: 1, col: 0 },
      restMs: [3600, 9200],
      pickSteps: buildChillSteps
    },
    // Sober meeting presence: calm blinks only (zero play_star, zero play bow, zero distractions)
    meeting: {
      base: { row: 1, col: 0 },
      restMs: [6000, 14000],
      pickSteps: buildBlinkSteps
    },
    groom: {
      base: { row: 1, col: 0 },
      restMs: [4000, 8000],
      pickSteps: buildGroomSteps
    },
    stretch: {
      base: { row: 1, col: 0 },
      restMs: [4000, 8000],
      pickSteps: buildStretchSteps
    },
    pet: {
      base: { row: 1, col: 0 },
      once: buildPetSteps,
      hold: { row: 2, col: 2 }
    },
    water: {
      base: { row: 3, col: 0 },
      restMs: [4500, 10000],
      pickSteps: () => [{ row: 3, col: 2, ms: 900 }]
    },
    drinking: {
      base: { row: 3, col: 0 },
      once: buildDrinkingSteps,
      hold: { row: 3, col: 2 }
    },
    play_star: {
      base: { row: 1, col: 0 },
      once: buildPlayStarSteps,
      hold: { row: 5, col: 2 }
    },
    impatient: {
      base: { row: 1, col: 0 },
      restMs: [5500, 13000],
      pickSteps: buildImpatientSteps
    },
    tired: {
      base: { row: 7, col: 0 },
      restMs: [5500, 13000],
      pickSteps: buildTiredSteps
    }
  };

  function applySpriteCell(el, row, col, cls) {
    const x = col * 50; // 3 cols -> 0%, 50%, 100%
    const y = Number((row * (100 / (SPRITE_ROWS - 1))).toFixed(4)); // 10 rows -> 0%..100%
    el.style.backgroundPosition = `${x}% ${y}%`;
    el.setAttribute("data-row", String(row));
    el.classList.remove("is-startle");
    if (cls) {
      if (typeof el.offsetWidth === "number") void el.offsetWidth;
      el.classList.add(cls);
    }
  }

  function clearTimers(state) {
    if (state.timeout) {
      clearTimeout(state.timeout);
      state.timeout = null;
    }
  }

  function runSteps(el, state, steps, done) {
    const token = state.token;
    let idx = 0;
    function next() {
      const cur = instances.get(el);
      if (!cur || cur.token !== token) return;
      if (idx >= steps.length) {
        done();
        return;
      }
      const s = steps[idx++];
      applySpriteCell(el, s.row, s.col, s.cls || "");
      state.timeout = setTimeout(next, s.ms);
    }
    next();
  }

  function scheduleCycle(el, state, prog, isFirst) {
    const token = state.token;
    applySpriteCell(el, prog.base.row, prog.base.col, "");
    const waitMs = isFirst ? randInt(1600, 3200) : randInt(prog.restMs[0], prog.restMs[1]);
    state.timeout = setTimeout(() => {
      const cur = instances.get(el);
      if (!cur || cur.token !== token) return;
      const steps = prog.pickSteps();
      runSteps(el, state, steps, () => {
        scheduleCycle(el, state, prog, false);
      });
    }, waitMs);
  }

  function startLoop(el, mood, forceRestart, onComplete) {
    const state = instances.get(el) || { mood: null, timeout: null, token: 0 };
    if (!forceRestart && state.mood === mood && state.timeout) return;

    clearTimers(state);
    state.token += 1;
    const myToken = state.token;
    const cfg = MOOD_PROGRAMS[mood] || MOOD_PROGRAMS.chill;
    state.mood = mood;
    instances.set(el, state);

    if (cfg.pickSteps) {
      scheduleCycle(el, state, cfg, true);
    } else if (cfg.once) {
      runSteps(el, state, cfg.once(), () => {
        const cur = instances.get(el);
        if (!cur || cur.token !== myToken) return;
        state.timeout = null;
        if (cfg.hold) {
          applySpriteCell(el, cfg.hold.row, cfg.hold.col, "");
        }
        if (typeof onComplete === "function") {
          onComplete();
        }
      });
    }
  }

  global.BreakGuardianFox = {
    DRINKING_DURATION_MS: 2640,
    PET_DURATION_MS: 2170,
    mount(container, initialMood = "chill") {
      const el = document.createElement("div");
      el.className = "fox-sprite";
      el.setAttribute("data-mood", initialMood);
      el.setAttribute("aria-hidden", "true");
      container.replaceChildren(el);
      startLoop(el, initialMood, true, null);
      return el;
    },
    unmount(el) {
      if (!el) return;
      const state = instances.get(el);
      if (!state) return;
      clearTimers(state);
      state.token += 1;
      instances.delete(el);
    },
    setMood(el, mood, forceRestart = false, onComplete = null) {
      if (!el) return;
      el.setAttribute("data-mood", mood);
      startLoop(el, mood, Boolean(forceRestart), onComplete);
    }
  };
})(window);
