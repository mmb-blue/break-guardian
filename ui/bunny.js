(function (global) {
  const SPRITE_ROWS = 10;
  const instances = new WeakMap();

  const randInt = (min, max) => min + Math.floor(Math.random() * (max - min + 1));

  function buildSequenceBurst(row, pairs, tailFrame) {
    const steps = [];
    for (let i = 0; i < pairs.length; i++) {
      steps.push(pairs[i]);
    }
    if (tailFrame) steps.push(tailFrame);
    return steps;
  }

  function buildFocusNormalSteps() {
    const roll = Math.random();
    if (roll < 0.45) {
      return [
        { row: 9, col: 0, ms: 460 },
        { row: 9, col: 1, ms: 340 },
        { row: 9, col: 0, ms: 250 },
        { row: 9, col: 1, ms: 360 },
        { row: 9, col: 2, ms: 620 }
      ];
    }
    if (roll < 0.75) {
      return [
        { row: 2, col: 1, ms: 420 },
        { row: 2, col: 2, ms: 480 }
      ];
    }
    return [{ row: 2, col: 2, ms: 520 }];
  }

  function buildTiredSteps() {
    const nods = randInt(2, 3);
    const steps = [{ row: 7, col: 0, ms: randInt(950, 1400) }];
    for (let i = 0; i < nods; i++) {
      steps.push({ row: 7, col: 1, ms: randInt(1000, 1450) });
      steps.push({ row: 7, col: 2, ms: randInt(480, 650), cls: "is-startle" });
      if (i < nods - 1) {
        steps.push({ row: 7, col: 0, ms: randInt(1100, 1900) });
      }
    }
    steps.push({ row: 2, col: 2, ms: 550 });
    return steps;
  }

  function buildRunSteps() {
    const bounds = randInt(2, 4);
    const steps = [{ row: 4, col: 0, ms: 260 }];
    for (let i = 0; i < bounds; i++) {
      steps.push({ row: 4, col: 1, ms: 220 });
      steps.push({ row: 4, col: 2, ms: 240 });
      if (i < bounds - 1) {
        steps.push({ row: 4, col: 0, ms: 200 });
      }
    }
    steps.push({ row: 2, col: 2, ms: 540 });
    return steps;
  }

  function buildOvertimeSteps() {
    const taps = randInt(3, 5);
    const steps = [{ row: 8, col: 0, ms: 720 }];
    for (let i = 0; i < taps; i++) {
      steps.push({ row: 8, col: 1, ms: 210 });
      steps.push({ row: 8, col: 0, ms: 230 });
    }
    steps.push({ row: 8, col: 2, ms: 900 });
    return steps;
  }

  const MOOD_PROGRAMS = {
    sleep: {
      base: { row: 0, col: 0 },
      restMs: [6500, 18000],
      pickSteps: () => [{ row: 0, col: Math.random() < 0.5 ? 1 : 2, ms: randInt(580, 760) }]
    },
    pause: {
      base: { row: 0, col: 0 },
      restMs: [6500, 18000],
      pickSteps: () => [{ row: 0, col: Math.random() < 0.5 ? 1 : 2, ms: randInt(580, 760) }]
    },
    listening: {
      base: { row: 1, col: 1 },
      restMs: [2800, 7500],
      pickSteps: () => [{ row: 1, col: Math.random() < 0.5 ? 0 : 2, ms: randInt(460, 650) }]
    },
    away: {
      base: { row: 1, col: 0 },
      restMs: [4500, 12000],
      pickSteps: () => [{ row: 1, col: Math.random() < 0.45 ? 1 : 2, ms: 540 }]
    },
    focus: {
      base: { row: 2, col: 0 },
      restMs: [10000, 56000],
      pickSteps: buildFocusNormalSteps
    },
    meeting: {
      base: { row: 2, col: 0 },
      restMs: [8000, 22000],
      pickSteps: () => [{ row: 2, col: 2, ms: 400 }]
    },
    tired: {
      base: { row: 2, col: 0 },
      restMs: [15000, 44000],
      pickSteps: buildTiredSteps
    },
    free: {
      base: { row: 2, col: 0 },
      restMs: [10000, 42000],
      pickSteps: () => {
        const roll = Math.random();
        if (roll < 0.36) return buildRunSteps();
        return buildFocusNormalSteps();
      }
    },
    free_tired: {
      base: { row: 2, col: 0 },
      restMs: [12000, 32000],
      pickSteps: () => {
        const roll = Math.random();
        if (roll < 0.62) return buildTiredSteps();
        if (roll < 0.82) return buildRunSteps();
        return buildFocusNormalSteps();
      }
    },
    stretch: {
      base: { row: 2, col: 0 },
      restMs: [8000, 18000],
      pickSteps: () => [
        { row: 3, col: 0, ms: 720 },
        { row: 3, col: 1, ms: 1350 },
        { row: 3, col: 2, ms: 1150 },
        { row: 3, col: 0, ms: 500 }
      ]
    },
    overtime: {
      base: { row: 8, col: 2 },
      restMs: [10000, 42000],
      pickSteps: () => (Math.random() < 0.68 ? buildOvertimeSteps() : [{ row: 2, col: 2, ms: 620 }])
    },
    overtime_tired: {
      base: { row: 8, col: 2 },
      restMs: [10000, 26000],
      pickSteps: () => {
        const roll = Math.random();
        if (roll < 0.42) return buildTiredSteps();
        if (roll < 0.80) return buildOvertimeSteps();
        return buildFocusNormalSteps();
      }
    },
    lunch: {
      base: { row: 6, col: 0 },
      restMs: [10000, 56000],
      pickSteps: () => {
        const bites = randInt(4, 6);
        const pairs = [];
        for (let i = 0; i < bites; i++) {
          pairs.push({ row: 6, col: 1, ms: 190 });
          pairs.push({ row: 6, col: 2, ms: 210 });
        }
        return buildSequenceBurst(6, pairs, { row: 6, col: 2, ms: 460 });
      }
    },
    pause_ready: { row: 4, seq: [0, 1, 2, 1], ms: 260 },
    happy:       { row: 4, seq: [0, 1, 2, 1], ms: 320 },
    drink:       { row: 5, seq: [0, 1, 0, 1, 2], ms: 900 }
  };

  function applySpriteCell(el, row, col, cls = "") {
    const x = col * 50; // 3 cols -> 0%, 50%, 100%
    const y = +(row * (100 / (SPRITE_ROWS - 1))).toFixed(4); // 10 rows -> 0%..100%
    el.style.backgroundPosition = `${x}% ${y}%`;
    el.setAttribute("data-row", String(row));
    el.classList.remove("is-startle");
    if (cls) el.classList.add(cls);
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

  function runSteps(el, state, steps, done) {
    const token = state.token;
    let idx = 0;
    const next = () => {
      if (instances.get(el)?.token !== token) return;
      if (idx >= steps.length) {
        done();
        return;
      }
      const s = steps[idx++];
      applySpriteCell(el, s.row, s.col, s.cls || "");
      state.timeout = setTimeout(next, s.ms);
    };
    next();
  }

  function scheduleProgramCycle(el, state, prog) {
    const token = state.token;
    applySpriteCell(el, prog.base.row, prog.base.col);
    const waitMs = randInt(prog.restMs[0], prog.restMs[1]);
    state.timeout = setTimeout(() => {
      if (instances.get(el)?.token !== token) return;
      const steps = prog.pickSteps();
      runSteps(el, state, steps, () => scheduleProgramCycle(el, state, prog));
    }, waitMs);
  }

  function startLoop(el, mood) {
    const state = instances.get(el) || { mood: null, timer: null, timeout: null, step: 0, token: 0 };
    if (state.mood === mood && (state.timer || state.timeout)) return;

    clearTimers(state);
    state.token += 1;
    const cfg = MOOD_PROGRAMS[mood] || MOOD_PROGRAMS.sleep;
    state.mood = mood;
    state.step = 0;

    if (cfg.pickSteps) {
      instances.set(el, state);
      scheduleProgramCycle(el, state, cfg);
    } else {
      applySpriteCell(el, cfg.row, cfg.seq[0]);
      state.timer = setInterval(() => {
        state.step += 1;
        applySpriteCell(el, cfg.row, cfg.seq[state.step % cfg.seq.length]);
      }, cfg.ms);
      instances.set(el, state);
    }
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
    unmount(el) {
      if (!el) return;
      const state = instances.get(el);
      if (!state) return;
      clearTimers(state);
      state.token += 1;
      instances.delete(el);
    },
    setMood(el, mood) {
      if (!el) return;
      el.setAttribute("data-mood", mood);
      startLoop(el, mood);
    }
  };
})(window);
