import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";

const repoDir = path.resolve(import.meta.dirname, "..");

function createFakeElement(id = "") {
  const listeners = {};
  const attrs = {};
  const classes = new Set();
  const styles = {};
  const children = [];
  return {
    id,
    value: "",
    checked: true,
    textContent: "",
    innerHTML: "",
    style: {
      setProperty(k, v) { styles[k] = v; },
      getPropertyValue(k) { return styles[k] || ""; }
    },
    classList: {
      add(...c) { c.forEach((x) => classes.add(x)); },
      remove(...c) { c.forEach((x) => classes.delete(x)); },
      toggle(c, force) {
        if (force === undefined) {
          classes.has(c) ? classes.delete(c) : classes.add(c);
        } else {
          force ? classes.add(c) : classes.delete(c);
        }
      },
      contains(c) { return classes.has(c); }
    },
    className: "",
    setAttribute(k, v) { attrs[k] = String(v); },
    getAttribute(k) { return attrs[k] ?? null; },
    addEventListener(evt, fn) { (listeners[evt] ||= []).push(fn); },
    click() { (listeners.click || []).forEach((fn) => fn({ stopPropagation() {}, preventDefault() {} })); },
    replaceChildren(...nodes) { children.splice(0, children.length, ...nodes); },
    querySelector() { return children[0] || createFakeElement(); },
    getBoundingClientRect() { return { width: 332, height: 260, top: 0, left: 0 }; }
  };
}

test("3-minute pause milestone triggers pauseMilestone3m and pause_ready mood", () => {
  const posted = [];
  const intervals = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };

  const presetFocus = createFakeElement("preset-focus");
  presetFocus.setAttribute("data-mode", "focus");
  presetFocus.setAttribute("data-minutes", "25");

  const presetPause = createFakeElement("preset-pause");
  presetPause.setAttribute("data-mode", "pause");
  presetPause.setAttribute("data-minutes", "0");

  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const document = {
    activeElement: null,
    documentElement: { lang: "en" },
    body: createFakeElement("body"),
    createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
    getElementById: getEl,
    querySelectorAll(sel) {
      if (sel === ".preset-btn") return [presetFocus, presetPause];
      return [];
    }
  };

  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };

  const windowObj = {
    webkit: {
      messageHandlers: {
        guardian: { postMessage(msg) { posted.push(msg); } }
      }
    }
  };

  const ctx = vm.createContext({
    window: windowObj,
    document,
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; },
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math,
    parseInt,
    Number,
    Boolean,
    String,
    Array,
    Object
  });
  ctx.window = ctx;
  ctx.window.webkit = windowObj.webkit;

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);
  ctx.BreakGuardianHost.applyHostState({ language: "fr" });

  // Start direct pause
  presetPause.click();
  getEl("btn-start").click();
  assert.equal(posted.some((m) => m.type === "startPause"), true);

  // Hover during pause at t = 60s -> must wake into listening
  const tick1s = intervals.find((i) => i.ms === 1000).fn;
  fakeNow += 60_000;
  tick1s();
  ctx.BreakGuardianHost.setProximity(true);
  assert.equal(getEl("pill-text").textContent, "Pause 01:00");
  assert.equal(getEl("pill-bunny-slot").firstMood || pillSprite.getAttribute("data-mood"), "listening");

  // Reach 180s -> pauseMilestone3m must fire ONCE and pill gets ✓, and hover STILL perks ears up even in pause_ready!
  fakeNow += 120_000;
  tick1s();
  tick1s();
  assert.equal(posted.filter((m) => m.type === "pauseMilestone3m").length, 1);
  assert.equal(getEl("pill-text").textContent, "Pause 03:00 ✓");
  assert.equal(pillSprite.getAttribute("data-mood"), "listening");
  ctx.BreakGuardianHost.setProximity(false);
  assert.equal(pillSprite.getAttribute("data-mood"), "pause_ready");

  // Start Focus -> rest is focus, hover perks ears up to listening
  ctx.BreakGuardianHost.openFromHost();
  presetFocus.click();
  getEl("btn-start").click();
  assert.equal(pillSprite.getAttribute("data-mood"), "focus");
  ctx.BreakGuardianHost.setProximity(true);
  assert.equal(pillSprite.getAttribute("data-mood"), "listening");
  ctx.BreakGuardianHost.setProximity(false);
  assert.equal(pillSprite.getAttribute("data-mood"), "focus");
});

test("no magnet distortion & detached companion matches hostMood without floating or sleeping randomly", () => {
  const html = fs.readFileSync(path.join(repoDir, "ui/index.html"), "utf8");
  assert.match(html, /id="nook-liquid-path"[^>]*d="M 12,0 L 244,0/);
  const appJs = fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8");
  assert.doesNotMatch(appJs, /updateLiquidPath/);
  const compHtml = fs.readFileSync(path.join(repoDir, "ui/companion.html"), "utf8");
  const compJs = fs.readFileSync(path.join(repoDir, "ui/companion.js"), "utf8");
  assert.doesNotMatch(compHtml + compJs, /ROAM_POOL|ambientFloat/);
  assert.match(compJs, /setProximity/);
});

test("bunny engine uses wide random intervals, burst sequences, and never resets timer on repeated setMood", () => {
  const sprite = createFakeElement("focus-bunny-sprite");
  const slot = createFakeElement("focus-slot");

  let nextId = 1;
  const timeouts = new Map();
  const ctx = vm.createContext({
    window: {},
    document: { createElement: () => sprite },
    setTimeout: (fn, ms) => {
      const id = nextId++;
      timeouts.set(id, { fn, ms });
      return id;
    },
    clearTimeout: (id) => { timeouts.delete(id); },
    setInterval: () => 0,
    clearInterval: () => {},
    WeakMap,
    Math
  });
  ctx.window = ctx;

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  const el = ctx.BreakGuardianBunny.mount(slot);
  ctx.BreakGuardianBunny.setMood(el, "focus");

  // Starts calmly on row 2 col 0 (10 rows -> 0% 22.2222%)
  assert.equal(sprite.style.backgroundPosition, "0% 22.2222%");

  // Repeated setMood(el, "focus") calls (like 1s render ticks) must NOT reset the organic timer
  const initialCount = timeouts.size;
  assert.equal(initialCount, 1);
  const [firstId] = timeouts.keys();
  ctx.BreakGuardianBunny.setMood(el, "focus");
  assert.equal(timeouts.has(firstId), true);

  const seenPositions = [];
  const restDelays = [];
  for (let i = 0; i < 60; i++) {
    assert.equal(timeouts.size, 1);
    const [id, entry] = timeouts.entries().next().value;
    timeouts.delete(id);
    if (sprite.style.backgroundPosition === "0% 22.2222%" && entry.ms >= 10000) {
      restDelays.push(entry.ms);
    }
    entry.fn();
    seenPositions.push(sprite.style.backgroundPosition);
  }

  assert.equal(restDelays.length >= 10, true);
  assert.equal(restDelays.every((ms) => ms >= 10000 && ms <= 56000), true);
  assert.equal(seenPositions.some((p) => p.endsWith("22.2222%") && p !== "0% 22.2222%"), true, "focus must trigger row-2 micro-hops/smiles");
  assert.equal(seenPositions.some((p) => p.endsWith("100%")), true, "focus must include ear-grooming micro-activity (row 9)");

  // Overtime waits patiently on row 8 col 2 (100% 88.8889%) and runs drawn foot taps (row 8 col 0 <-> col 1)
  ctx.BreakGuardianBunny.setMood(el, "overtime");
  assert.equal(sprite.style.backgroundPosition, "100% 88.8889%");
  const overtimeSeen = [];
  for (let i = 0; i < 60; i++) {
    const [id, entry] = timeouts.entries().next().value;
    timeouts.delete(id);
    entry.fn();
    overtimeSeen.push(sprite.style.backgroundPosition);
  }
  assert.equal(overtimeSeen.includes("0% 88.8889%"), true);
  assert.equal(overtimeSeen.includes("50% 88.8889%"), true);

  // Lunch carrot plays multi-bite bursts (croc-croc-croc) instead of a single bite
  ctx.BreakGuardianBunny.setMood(el, "lunch");
  assert.equal(sprite.style.backgroundPosition, "0% 66.6667%");
  const [lunchRestId, lunchRestEntry] = timeouts.entries().next().value;
  timeouts.delete(lunchRestId);
  assert.equal(lunchRestEntry.ms >= 10000 && lunchRestEntry.ms <= 56000, true);
  let lunchBurstFrames = 0;
  lunchRestEntry.fn();
  while (sprite.style.backgroundPosition !== "0% 66.6667%" && lunchBurstFrames < 25) {
    lunchBurstFrames += 1;
    const [id, entry] = timeouts.entries().next().value;
    timeouts.delete(id);
    entry.fn();
  }
  assert.equal(lunchBurstFrames >= 8, true, "lunch must execute multi-bite burst before returning to rest");

  // Tired mixes calm focus with sleepy nod/startle clusters (row 7 -> 77.7778%)
  ctx.BreakGuardianBunny.setMood(el, "tired");
  assert.equal(sprite.style.backgroundPosition, "0% 22.2222%");
  const tiredSeen = [];
  for (let i = 0; i < 16; i++) {
    const [id, entry] = timeouts.entries().next().value;
    timeouts.delete(id);
    entry.fn();
    tiredSeen.push(sprite.style.backgroundPosition);
  }
  assert.equal(tiredSeen.includes("50% 77.7778%"), true, "tired must nod off");
  assert.equal(tiredSeen.includes("100% 77.7778%"), true, "tired must startle awake");

  // Every organic mood starts on its base frame and returns to base frame after completing its sequence
  const persistentExpectations = [
    ["sleep", "0% 0%", 6500],
    ["pause", "0% 0%", 6500],
    ["listening", "50% 11.1111%", 2800],
    ["away", "0% 11.1111%", 4500],
    ["meeting", "0% 22.2222%", 8000],
    ["stretch", "0% 22.2222%", 8000]
  ];
  for (const [mood, restPos, minRest] of persistentExpectations) {
    ctx.BreakGuardianBunny.setMood(el, mood);
    assert.equal(sprite.style.backgroundPosition, restPos, `${mood} must start at ${restPos}`);
    assert.equal(timeouts.size, 1, `${mood} must use organic timeout scheduler`);
    const [id, entry] = timeouts.entries().next().value;
    assert.equal(entry.ms >= minRest, true, `${mood} rest delay (${entry.ms}ms) must be >= ${minRest}ms`);
    timeouts.delete(id);
    entry.fn();
    let safety = 0;
    while (sprite.style.backgroundPosition !== restPos && safety < 15) {
      safety += 1;
      const [sid, sentry] = timeouts.entries().next().value;
      timeouts.delete(sid);
      sentry.fn();
    }
    assert.equal(sprite.style.backgroundPosition, restPos, `${mood} must return to ${restPos} after sequence`);
  }

  // pause_ready (>= 3m pause) stays lively and runs via setInterval
  let intervalCalls = [];
  const ctxInterval = vm.createContext({
    window: {},
    document: { createElement: () => createFakeElement() },
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervalCalls.push({ fn, ms }); return intervalCalls.length; },
    clearInterval: () => {},
    WeakMap,
    Math
  });
  ctxInterval.window = ctxInterval;
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctxInterval);
  const el2 = ctxInterval.BreakGuardianBunny.mount(slot);
  ctxInterval.BreakGuardianBunny.setMood(el2, "pause_ready");
  assert.equal(intervalCalls.some((c) => c.ms === 260), true, "pause_ready must run energetically at 260ms");
});

test("lunch window (11:30-14:00), focus-to-lunch music cut + log, and 13:00 gentle prompt", () => {
  const posted = [];
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };

  const presetFocus = createFakeElement("preset-focus");
  presetFocus.setAttribute("data-mode", "focus");
  presetFocus.setAttribute("data-minutes", "25");

  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  // Simulate 12:15 local time (inside 11:30 - 14:00 lunch window)
  const noonDate = new Date();
  noonDate.setHours(12, 15, 0, 0);
  let fakeNow = noonDate.getTime();
  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };

  const document = {
    activeElement: null,
    documentElement: { lang: "en" },
    body: createFakeElement("body"),
    createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
    getElementById: getEl,
    querySelectorAll(sel) {
      if (sel === ".preset-btn") return [presetFocus];
      return [];
    }
  };

  const ctx = vm.createContext({
    window: {
      webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } }
    },
    document,
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);
  ctx.BreakGuardianHost.applyHostState({ language: "fr" });

  // Eat buttons must be visible at 12:15
  assert.equal(getEl("btn-eat-idle").classList.contains("is-hidden"), false);

  // Start Focus then click "Je vais manger" -> must cut music and enter lunch interstitial
  presetFocus.click();
  getEl("btn-start").click();
  assert.equal(getEl("btn-eat-active").classList.contains("is-hidden"), false);
  getEl("btn-eat-active").click();
  assert.equal(posted.some((m) => m.type === "stopForBreak"), true);
  assert.equal(pillSprite.getAttribute("data-mood"), "lunch");
  assert.equal(getEl("pill-text").textContent, "Log ?");

  // Save & Bon app' -> logs focus block, marks lunchDone, sleeps bunny, hides eat buttons
  getEl("interstitial-note").value = "Design review";
  getEl("btn-lunch-save-log").click();
  assert.equal(posted.some((m) => m.type === "completeInterstitial" && m.save === true && m.note === "Design review"), true);
  assert.equal(posted.some((m) => m.type === "lunchDone"), true);
  assert.equal(posted.some((m) => m.type === "goToSleep"), true);
  assert.equal(getEl("btn-eat-idle").classList.contains("is-hidden"), true);

  // 13:00 fallback trigger when not yet eaten (after temporary 2s happy fades)
  fakeNow += 2500;
  ctx.BreakGuardianHost.applyHostState({ lunchAvailable: true, lunchDoneToday: false, triggerLunch: true });
  assert.equal(getEl("pill-text").textContent, "Déj ?");
  assert.equal(pillSprite.getAttribute("data-mood"), "lunch");
  getEl("btn-lunch-later").click();
  assert.equal(posted.some((m) => m.type === "lunchSnooze"), true);
  assert.equal(getEl("pill-text").textContent, "Zzz");
});

test("adversarial edge cases: invalid preset fallback, stretch->landing, away resume, sleep shift, double-click & burrow", () => {
  const posted = [];
  const intervals = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };

  const presetBad = createFakeElement("preset-bad");
  presetBad.setAttribute("data-mode", "focus");
  presetBad.setAttribute("data-minutes", "abc");

  const presetPause = createFakeElement("preset-pause");
  presetPause.setAttribute("data-mode", "pause");
  presetPause.setAttribute("data-minutes", "0");

  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };

  const document = {
    activeElement: null,
    documentElement: { lang: "en" },
    body: createFakeElement("body"),
    createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
    getElementById: getEl,
    querySelectorAll(sel) {
      if (sel === ".preset-btn") return [presetBad, presetPause];
      return [];
    }
  };

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document,
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; },
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);
  ctx.BreakGuardianHost.applyHostState({ language: "fr" });

  const tick1s = intervals.find((i) => i.ms === 1000).fn;

  // 1. Invalid preset duration ("abc") must fallback safely to 50m (never NaN:NaN)
  presetBad.click();
  getEl("btn-start").click();
  assert.equal(getEl("pill-text").textContent, "50:00");
  assert.equal(posted.filter((m) => m.type === "startBlock").at(-1).minutes, 50);

  // 2. Stretch (-5m) AND Landing (0:00) must BOTH fire, and Mac sleep must NOT inflate elapsed time
  fakeNow += 30 * 60_000; // 10m worked + 20m Mac sleep wall-clock
  ctx.BreakGuardianHost.adjustForSystemSleep(1200); // 20m Mac sleep excluded -> 10m elapsed, 40m left
  tick1s();
  assert.equal(getEl("pill-text").textContent, "40:00");

  fakeNow += 35 * 60_000; // 45m worked -> 5m left -> stretch
  tick1s();
  assert.equal(posted.some((m) => m.type === "enterStretch"), true);

  fakeNow += 5 * 60_000; // 50m worked -> 0m left -> enterLanding MUST still fire
  tick1s();
  assert.equal(posted.some((m) => m.type === "enterLanding"), true);

  // 3. Away recovery must NOT credit idle time on resume, and double-click save must NOT duplicate logs
  ctx.BreakGuardianHost.enterAwayRecovery(300); // 5m away out of 50m -> 45m worked
  getEl("btn-away-resume").click();
  tick1s();
  assert.equal(getEl("pill-text").textContent, "05:00"); // 50 - 45 = 5m remaining

  ctx.BreakGuardianHost.enterAwayRecovery(300);
  posted.length = 0;
  getEl("btn-away-save").click();
  getEl("btn-away-save").click();
  assert.equal(posted.filter((m) => m.type === "completeInterstitial").length, 1);

  // 4. Cancel/sleep from pause logs endPause and resets idleChoiceMode back to focus
  getEl("btn-pause-sleep").click();
  assert.equal(posted.some((m) => m.type === "endPause" && m.next === "sleep"), true);
  assert.equal(getEl("card-state-badge").textContent, "Lapin au repos");

  // 5. Burrow (terrier) appears when companion is out, and notch hover does not leak listening mood to detached companion
  posted.length = 0;
  getEl("card-bunny-btn").click();
  assert.equal(getEl("pill-bunny-slot").classList.contains("is-hidden"), true);
  assert.equal(getEl("pill-burrow-img").classList.contains("is-hidden"), false);
  assert.equal(getEl("card-burrow-slot").classList.contains("is-hidden"), false);
  ctx.BreakGuardianHost.setProximity(true);
  const syncMsgs = posted.filter((m) => m.type === "companionSync");
  assert.equal(syncMsgs.every((m) => m.mood !== "listening"), true);
});

test("EN/FR language config switches pill, badges & placeholders cleanly", () => {
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const document = {
    activeElement: null,
    documentElement: { lang: "en" },
    body: createFakeElement("body"),
    createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
    getElementById: getEl,
    querySelectorAll() { return []; }
  };

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage() {} } } } },
    document,
    Date,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage() {} } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);

  // Default English
  ctx.BreakGuardianHost.setProximity(true);
  assert.equal(getEl("pill-text").textContent, "Ready?");
  assert.equal(getEl("card-state-badge").textContent, "Bunny resting");
  assert.equal(getEl("btn-start").textContent, "Start focus");

  // Live switch to French
  ctx.BreakGuardianHost.applyHostState({ language: "fr" });
  assert.equal(document.documentElement.lang, "fr");
  assert.equal(getEl("pill-text").textContent, "Prêt ?");
  assert.equal(getEl("card-state-badge").textContent, "Lapin au repos");
  assert.equal(getEl("btn-start").textContent, "C'est parti");
});

test("Netflix Still There check-in supports continue, craft mode, and countdown expiry", () => {
  const posted = [];
  const intervals = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll() { return []; }
    },
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; },
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);
  ctx.BreakGuardianHost.applyHostState({ language: "fr" });

  // Start 50m focus block
  getEl("btn-start").click();
  const tick1s = intervals.find((i) => i.ms === 1000).fn;

  // Trigger Still There? after 5m idle with 60s countdown
  ctx.BreakGuardianHost.enterStillThereCheckin(300, 60);
  assert.equal(getEl("still-there-box").classList.contains("is-hidden"), false);
  assert.equal(getEl("active-controls").classList.contains("is-hidden"), true);
  assert.equal(getEl("still-there-timer").textContent, "01:00");
  assert.equal(getEl("card-state-badge").textContent, "Toujours là ?");

  // Cannot accidentally collapse on hover-out or click-outside while prompt is active
  ctx.BreakGuardianHost.collapseIfNotTyping();
  ctx.BreakGuardianHost.collapse();
  assert.equal(getEl("island-root").classList.contains("is-expanded"), true);

  // Advance 15s and click Continue -> resets prompt cleanly
  fakeNow += 15_000;
  tick1s();
  assert.equal(getEl("still-there-timer").textContent, "00:45");
  getEl("btn-still-there-continue").click();
  const contMsg = posted.find((m) => m.type === "stillThereContinue");
  assert.ok(contMsg);
  assert.equal(contMsg.remaining, 45);
  assert.equal(getEl("still-there-box").classList.contains("is-hidden"), true);
  assert.equal(getEl("island-root").classList.contains("is-expanded"), false);

  // Trigger again and switch to Off-screen (Craft Mode)
  ctx.BreakGuardianHost.enterStillThereCheckin(300, 60);
  getEl("btn-still-there-craft").click();
  assert.equal(posted.some((m) => m.type === "stillThereCraftMode"), true);
  assert.equal(getEl("card-state-badge").textContent, "Focus · Hors ordi");

  // Countdown expiry emits stillThereExpired strictly ONCE
  ctx.BreakGuardianHost.enterStillThereCheckin(300, 15);
  posted.length = 0;
  fakeNow += 16_000;
  tick1s();
  tick1s();
  assert.equal(posted.filter((m) => m.type === "stillThereExpired").length, 1);

  // Post-hoc away recovery "I was off-screen" keeps full elapsed time and turns on craftMode
  ctx.BreakGuardianHost.enterStillThereCheckin(300, 60);
  getEl("btn-still-there-continue").click(); // back to normal focus (craftModeForBlock = false)
  // Start a clean 50m block at t=0, advance 10m (600s), enterAwayRecovery(360) -> awayFrozenElapsed = 240s (4m)
  getEl("btn-cancel-block").click();
  getEl("btn-start").click(); // default 50m block
  fakeNow += 600_000; // 10m elapsed
  tick1s();
  ctx.BreakGuardianHost.enterAwayRecovery(360); // 6m away -> frozen at 4m
  assert.equal(getEl("panel-away").classList.contains("is-hidden"), false);
  getEl("away-note").value = "Hobonichi craft";
  posted.length = 0;
  getEl("btn-away-craft").click();
  const craftResumeMsg = posted.find((m) => m.type === "resumeAfterAway");
  assert.ok(craftResumeMsg);
  assert.equal(craftResumeMsg.craftMode, true);
  assert.equal(craftResumeMsg.intent, "Hobonichi craft");
  assert.equal(getEl("card-state-badge").textContent, "Focus · Hors ordi");
  tick1s();
  assert.equal(getEl("pill-text").textContent, "40:00"); // 50m - 10m = 40m (kept the 6m!)
});

test("Pre-block Off-screen toggle sends craftMode flag on startBlock without mentioning Craft", () => {
  const posted = [];
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) {
      const el = createFakeElement(id);
      if (id === "offline-toggle") {
        const origAdd = el.addEventListener.bind(el);
        const changeListeners = [];
        el.addEventListener = (evt, fn) => {
          if (evt === "change") changeListeners.push(fn);
          origAdd(evt, fn);
        };
        el.toggle = (val) => {
          el.checked = Boolean(val);
          changeListeners.forEach((fn) => fn());
        };
      }
      elements.set(id, el);
    }
    return elements.get(id);
  };
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll() { return []; }
    },
    Date,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);
  ctx.BreakGuardianHost.applyHostState({ language: "fr" });

  // Default starts with craftMode: false, toggling Session hors ordi starts with craftMode: true
  getEl("offline-toggle").toggle(true);
  getEl("btn-start").click();
  const startMsg = posted.find((m) => m.type === "startBlock");
  assert.ok(startMsg);
  assert.equal(startMsg.craftMode, true);
  assert.equal(getEl("card-state-badge").textContent, "Focus · Hors ordi");
});

test("First-launch setup wizard, bottom-right gear settings, single-screen hiding & no forced Apple Music", () => {
  const posted = [];
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) {
      const el = createFakeElement(id);
      const origAdd = el.addEventListener.bind(el);
      const changeListeners = [];
      el.addEventListener = (evt, fn) => {
        if (evt === "change") changeListeners.push(fn);
        origAdd(evt, fn);
      };
      el.setChange = (val) => {
        el.value = val;
        changeListeners.forEach((fn) => fn());
      };
      elements.set(id, el);
    }
    return elements.get(id);
  };
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll() { return []; }
    },
    Date,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);

  // Fresh install host payload: 1 screen, no music app, needsSetup: true
  ctx.BreakGuardianHost.applyHostState({
    language: "en",
    hasMusicApp: false,
    musicAppBundleId: "",
    musicAppName: "",
    installedMusicApps: [{ bundleId: "com.spotify.client", name: "Spotify" }],
    dailyLogFormat: "none",
    obsidianDailyDir: "",
    eventLogPath: "/Users/test/.break-guardian/events.log",
    screenCount: 1,
    screenLabel: "Main",
    needsSetup: true
  });

  // Single screen MUST hide switch-screen button; setup wizard opens automatically (update row hidden during initial setup)
  assert.equal(getEl("btn-switch-screen").classList.contains("is-hidden"), true);
  assert.equal(getEl("panel-settings").classList.contains("is-hidden"), false);
  assert.equal(getEl("settings-update-row").classList.contains("is-hidden"), true);
  assert.equal(getEl("card-state-badge").textContent, "Welcome");
  assert.equal(getEl("idle-music-row").classList.contains("is-hidden"), true);

  // Switch preview language to FR inside wizard
  getEl("set-lang-fr").click();
  assert.equal(getEl("card-state-badge").textContent, "Bienvenue");

  // Choosing markdown without folder blocks save with inline error
  getEl("set-log-format").setChange("markdown");
  getEl("btn-settings-save").click();
  assert.equal(getEl("set-log-error").classList.contains("is-hidden"), false);
  assert.equal(posted.some((m) => m.type === "saveSettings"), false);

  // Pick folder + Spotify (via native callback & select), 5s background refresh must NOT wipe draft
  getEl("set-music-select").setChange("com.spotify.client");
  ctx.BreakGuardianHost.applyHostState({
    language: "en",
    hasMusicApp: false,
    screenCount: 2,
    screenIndex: 2,
    screenLabel: "Display 2"
  });
  assert.equal(getEl("card-state-badge").textContent, "Bienvenue");
  assert.equal(getEl("btn-switch-screen").classList.contains("is-hidden"), false);
  assert.equal(getEl("screen-count-chip").textContent, "2/2");

  ctx.BreakGuardianHost.applyPickedLogsDir("/Users/test/FocusLogs");
  getEl("btn-settings-save").click();

  const saved = posted.find((m) => m.type === "saveSettings");
  assert.ok(saved);
  assert.equal(saved.language, "fr");
  assert.equal(saved.musicAppBundleId, "com.spotify.client");
  assert.equal(saved.musicAppName, "Spotify");
  assert.equal(saved.dailyLogFormat, "markdown");
  assert.equal(saved.obsidianDailyDir, "/Users/test/FocusLogs");
  assert.equal(getEl("panel-settings").classList.contains("is-hidden"), true);
  assert.equal(getEl("idle-music-row").classList.contains("is-hidden"), false);

  // Open settings mid-focus via footer gear:
  // 1) Stays persistent on click-outside/collapse() and hover-out
  // 2) Save button is dimmed/disabled when no changes exist, enables on edit, re-dims if reverted!
  getEl("btn-start").click();
  getEl("btn-settings").click();
  assert.equal(getEl("panel-settings").classList.contains("is-hidden"), false);
  assert.equal(getEl("btn-settings-save").disabled, true);
  assert.equal(getEl("btn-settings-save").classList.contains("is-disabled"), true);

  ctx.BreakGuardianHost.collapseIfNotTyping();
  ctx.BreakGuardianHost.collapse();
  assert.equal(getEl("island-root").classList.contains("is-expanded"), true);
  assert.equal(getEl("panel-settings").classList.contains("is-hidden"), false);

  getEl("set-lang-en").click();
  assert.equal(getEl("card-state-badge").textContent, "Settings");
  assert.equal(getEl("btn-settings-save").disabled, false);
  assert.equal(getEl("btn-settings-save").classList.contains("is-disabled"), false);

  getEl("set-lang-fr").click();
  assert.equal(getEl("btn-settings-save").disabled, true);

  getEl("set-lang-en").click();
  getEl("btn-settings-cancel").click();
  assert.equal(getEl("panel-settings").classList.contains("is-hidden"), true);
  assert.equal(getEl("panel-active").classList.contains("is-hidden"), false);
  assert.equal(getEl("card-state-badge").textContent, "Focus actif");

  // Update available status shows gear dot and switches update button to Install v2.5.1
  ctx.BreakGuardianHost.applyHostState({
    updateStatus: {
      currentVersion: "2.5.0",
      latestVersion: "2.5.1",
      updateAvailable: true,
      state: "available",
      message: ""
    }
  });
  assert.equal(getEl("gear-update-dot").classList.contains("is-hidden"), false);
  getEl("btn-settings").click();
  assert.equal(getEl("settings-update-row").classList.contains("is-hidden"), false);
  assert.equal(getEl("btn-update-action").textContent, "Installer v2.5.1");
  getEl("btn-update-action").click();
  assert.equal(posted.some((m) => m.type === "installUpdate"), true);

  // Copy AI agent setup prompt emits copyAiSetupPrompt
  posted.length = 0;
  getEl("btn-copy-ai-prompt").click();
  assert.equal(posted.some((m) => m.type === "copyAiSetupPrompt"), true);
});

test("Chain next block without break from interstitial and show music warmup hint safely", () => {
  const posted = [];
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll() { return []; }
    },
    Date,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);

  ctx.BreakGuardianHost.applyHostState({ language: "fr", hasMusicApp: true, musicAppBundleId: "io.github.grapedjuice.ytm-rs", musicAppName: "ytm-rs" });
  getEl("intent-input").value = "Task 1";
  getEl("btn-start").click();
  getEl("btn-finish").click();
  assert.equal(getEl("panel-interstitial").classList.contains("is-hidden"), false);

  posted.length = 0;
  getEl("btn-next-block").click();
  const logged = posted.find((m) => m.type === "completeInterstitial");
  const nextReady = posted.find((m) => m.type === "prepareNextBlock");
  assert.ok(logged && logged.save === true && logged.note === "Task 1");
  assert.ok(nextReady);
  assert.equal(posted.some((m) => m.type === "startPause"), false);
  assert.equal(getEl("panel-idle").classList.contains("is-hidden"), false);
  assert.equal(getEl("island-root").classList.contains("is-expanded"), true);

  ctx.BreakGuardianHost.showMusicWarmupHint("ytm-rs");
  assert.equal(getEl("music-warmup-hint").classList.contains("is-hidden"), false);
  assert.match(getEl("music-warmup-hint").textContent, /ytm-rs/);
});

test("Tired bunny mood triggers at 90 min cumulative focus without break and resets after 3-min break; drink lasts >3s", () => {
  const intervals = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };

  const preset50 = createFakeElement("preset-50");
  preset50.setAttribute("data-mode", "focus");
  preset50.setAttribute("data-minutes", "50");

  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage() {} } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll(sel) { return sel === ".preset-btn" ? [preset50] : []; }
    },
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; },
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage() {} } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);

  const tick1s = intervals.find((i) => i.ms === 1000).fn;

  // Drink glass lasts longer (~4.8s)
  getEl("pill-water-btn").click();
  assert.equal(pillSprite.getAttribute("data-mood"), "drink");
  fakeNow += 3500;
  tick1s();
  ctx.BreakGuardianHost.applyHostState({});
  assert.equal(pillSprite.getAttribute("data-mood"), "drink");
  fakeNow += 2000;
  ctx.BreakGuardianHost.applyHostState({});
  assert.equal(pillSprite.getAttribute("data-mood"), "sleep");

  // Block 1: 50 min focus (finish at 50m -> still focus at 44m, then wrap up at 50m)
  preset50.click();
  getEl("btn-start").click();
  fakeNow += 44 * 60 * 1000;
  tick1s();
  assert.equal(pillSprite.getAttribute("data-mood"), "focus");
  fakeNow += 6 * 60 * 1000;
  tick1s();
  getEl("btn-finish").click();
  getEl("btn-next-block").click();

  // Block 2: another 50 min block chained without break -> at +39m (89m total) still focus; at +40m (90m total, 10m left) switches to tired!
  preset50.click();
  getEl("btn-start").click();
  fakeNow += 39 * 60 * 1000;
  tick1s();
  assert.equal(pillSprite.getAttribute("data-mood"), "focus");
  fakeNow += 60 * 1000;
  tick1s();
  assert.equal(pillSprite.getAttribute("data-mood"), "tired");

  // Take a real 3-min break -> resets cumulative counter back to focus
  getEl("btn-finish").click();
  getEl("btn-launch-pause").click();
  fakeNow += 180 * 1000;
  tick1s();
  assert.equal(pillSprite.getAttribute("data-mood"), "pause_ready");
  getEl("btn-resume-focus").click();
  preset50.click();
  getEl("btn-start").click();
  assert.equal(pillSprite.getAttribute("data-mood"), "focus");
});

test("Session persistence emits saveSessionState on transitions and restoreSession resumes active focus & pause across updates", () => {
  const posted = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;
  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll() { return []; }
    },
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);

  // Starting a block must emit saveSessionState with phase=focus and intent
  getEl("intent-input").value = "Design review";
  getEl("btn-start").click();
  const savedFocus = posted.filter((m) => m.type === "saveSessionState").pop();
  assert.ok(savedFocus);
  assert.equal(savedFocus.state.phase, "focus");
  assert.equal(savedFocus.state.intent, "Design review");

  // Simulate fresh boot after app update: restoreSession restores active block and advances timer
  const elements2 = new Map();
  const getEl2 = (id) => {
    if (!elements2.has(id)) elements2.set(id, createFakeElement(id));
    return elements2.get(id);
  };
  const pillSprite2 = createFakeElement("pill-bunny-sprite");
  let createdCount2 = 0;
  const ctx2 = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage() {} } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount2++ === 0 ? pillSprite2 : createFakeElement(); },
      getElementById: getEl2,
      querySelectorAll() { return []; }
    },
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx2.window = ctx2;
  ctx2.window.webkit = { messageHandlers: { guardian: { postMessage() {} } } };
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx2);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx2);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx2);

  fakeNow += 120 * 1000; // 2 min passed across update/restart
  ctx2.BreakGuardianHost.restoreSession({
    ...savedFocus.state,
    savedAtMs: fakeNow - 2000
  });
  assert.equal(pillSprite2.getAttribute("data-mood"), "focus");
  assert.equal(getEl2("intent-input").value, "Design review");
  assert.equal(getEl2("pill-text").textContent, "48:00");

  // Stale session (> 6h) must be ignored
  ctx2.BreakGuardianHost.restoreSession({
    phase: "pause",
    pauseStartMs: fakeNow - 8 * 3600 * 1000,
    savedAtMs: fakeNow - 7 * 3600 * 1000
  });
  assert.equal(pillSprite2.getAttribute("data-mood"), "focus");
});

test("MacBook notched screen wraps around 179x32 notch with compact wings and restores cleanly on external display", () => {
  const posted = [];
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll() { return []; }
    },
    Date,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);

  // Switch onto notched MacBook Built-in Retina Display (179x32)
  posted.length = 0;
  ctx.BreakGuardianHost.applyHostState({ hasNotch: true, notchWidth: 179, notchHeight: 32 });
  assert.equal(getEl("nook-wrapper").classList.contains("has-notch"), true);
  assert.equal(getEl("nook-wrapper").style.getPropertyValue("--notch-width"), "179px");
  assert.equal(getEl("nook-wrapper").style.getPropertyValue("--notch-height"), "32px");
  const notchResize = posted.filter((m) => m.type === "resize").at(-1);
  assert.ok(notchResize);
  assert.equal(notchResize.expanded, false);
  assert.equal(notchResize.anchorX, 26 + 32 + 179 * 0.5);
  assert.equal(notchResize.width, 26 + 32 + 179 + 52 + 26);
  assert.match(getEl("nook-liquid-path").getAttribute("d"), /^M 12,0 L /);

  // Wall must stay 100% immobile across hover wake and water clicks
  posted.length = 0;
  ctx.BreakGuardianHost.setProximity(true);
  getEl("pill-water-btn").click();
  assert.equal(posted.some((m) => m.type === "resize"), false, "Notched wall must never resize/shift on hover or water drink");

  // Expand on notched display -> centers at 180
  ctx.BreakGuardianHost.openFromHost();
  const expandedResize = posted.filter((m) => m.type === "resize").at(-1);
  assert.equal(expandedResize.expanded, true);
  assert.equal(expandedResize.width, 360);
  assert.equal(expandedResize.anchorX, 180);

  // Collapse and switch back to flat external display -> restores 256x40
  ctx.BreakGuardianHost.collapse();
  ctx.BreakGuardianHost.applyHostState({ hasNotch: false, notchWidth: 0, notchHeight: 0 });
  assert.equal(getEl("nook-wrapper").classList.contains("has-notch"), false);
  const flatResize = posted.filter((m) => m.type === "resize").at(-1);
  assert.equal(flatResize.width, 256);
  assert.equal(flatResize.height, 40);
  assert.equal(flatResize.anchorX, undefined);
});

test("bunny.js exposes data-row for stretch frames and companion preserves phase data-state on hover", () => {
  const timeouts = [];
  const sprite = createFakeElement("companion-bunny-sprite");
  const stage = createFakeElement("stage");
  const hoverPill = createFakeElement("hover-pill");
  const dockBtn = createFakeElement("dock-btn");
  const resetBtn = createFakeElement("reset-corner-btn");
  const slot = createFakeElement("bunny-slot");

  const byId = { "bunny-slot": slot, "hover-pill": hoverPill, "dock-btn": dockBtn, "reset-corner-btn": resetBtn };
  const ctx = vm.createContext({
    window: {},
    document: {
      documentElement: { lang: "en" },
      createElement() { return sprite; },
      getElementById(id) { return byId[id] || createFakeElement(id); },
      querySelector(sel) { return sel === ".stage" ? stage : null; },
      querySelectorAll() { return []; }
    },
    setTimeout(fn, ms) { timeouts.push({ fn, ms }); return timeouts.length; },
    clearTimeout() {},
    setInterval() { return 1; },
    clearInterval() {},
    Math, String, Boolean, Number, Array, Object
  });
  ctx.window = ctx;

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/companion.js"), "utf8"), ctx);

  // Sync to stretch phase: resting frame uses row 2, stretch burst switches to row 3
  ctx.CompanionHost.sync({ mood: "stretch", phase: "stretch", timer: "01:39" });
  assert.equal(stage.getAttribute("data-state"), "stretch");
  assert.equal(sprite.getAttribute("data-row"), "2");

  // Trigger rest wait -> stretch burst step 0 (row 3)
  timeouts.at(-1).fn();
  assert.equal(sprite.getAttribute("data-row"), "3");

  // Hovering switches mood to listening (row 1) while keeping data-state="stretch"
  ctx.CompanionHost.setProximity(true, true);
  assert.equal(stage.getAttribute("data-state"), "stretch");
  assert.equal(sprite.getAttribute("data-mood"), "listening");
  assert.equal(sprite.getAttribute("data-row"), "1");

  // Pause restores data-state="pause" (no tint filter)
  ctx.CompanionHost.sync({ mood: "pause", phase: "pause", timer: "00:12" });
  assert.equal(stage.getAttribute("data-state"), "pause");
});

test("Single 50m block entering overtime switches bunny to tired once 90m without break elapses", () => {
  const intervals = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const preset50 = createFakeElement("preset-50");
  preset50.setAttribute("data-mode", "focus");
  preset50.setAttribute("data-minutes", "50");
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };
  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage() {} } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll(sel) { return sel === ".preset-btn" ? [preset50] : []; }
    },
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; },
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage() {} } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);

  const tick1s = intervals.find((i) => i.ms === 1000).fn;
  preset50.click();
  getEl("btn-start").click();

  // At 55m (overtime, under 90m): mood stays overtime
  fakeNow += 55 * 60 * 1000;
  tick1s();
  assert.equal(pillSprite.getAttribute("data-mood"), "overtime");

  // At 90m (overtime, >= 90m without break): mood switches to overtime_tired (mixes normal + impatient + sleepy)
  fakeNow += 35 * 60 * 1000;
  tick1s();
  assert.equal(pillSprite.getAttribute("data-mood"), "overtime_tired");

  // Notched pause pill shows pure timer without "P " prefix
  ctx.BreakGuardianHost.applyHostState({ hasNotch: true, notchWidth: 179, notchHeight: 32 });
  getEl("btn-finish").click();
  getEl("btn-launch-pause").click();
  fakeNow += 50 * 1000;
  tick1s();
  assert.equal(getEl("pill-text").textContent, "00:50");
  fakeNow += 130 * 1000;
  tick1s();
  assert.equal(getEl("pill-text").textContent, "03:00 ✓");

  // Verify overtime_tired triggers all 3 animation families (tired row 7, impatient row 8, normal row 2/9)
  const seenRows = new Set();
  for (const r of [0.1, 0.5, 0.9]) {
    let t = null;
    const sp = createFakeElement("ot-sprite");
    const bunnyCtx = vm.createContext({
      window: {},
      document: { createElement: () => sp },
      setTimeout: (fn) => { t = fn; return 1; },
      clearTimeout() {},
      setInterval() { return 1; },
      clearInterval() {},
      Math: { ...Math, random: () => r, floor: Math.floor }
    });
    bunnyCtx.window = bunnyCtx;
    vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), bunnyCtx);
    const el = bunnyCtx.BreakGuardianBunny.mount(createFakeElement("slot"));
    bunnyCtx.BreakGuardianBunny.setMood(el, "overtime_tired");
    t();
    seenRows.add(el.getAttribute("data-row"));
  }
  assert.equal(seenRows.has("7"), true);
  assert.equal(seenRows.has("8"), true);
  assert.equal(seenRows.has("2") || seenRows.has("9"), true);
});

test("Free/Companion mode counts up with no alarms, runs in place, nods off at 90m, and supports sleep or finish-to-interstitial", () => {
  const posted = [];
  const intervals = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const preset50 = createFakeElement("preset-50");
  preset50.setAttribute("data-mode", "focus");
  preset50.setAttribute("data-minutes", "50");
  const presetFree = createFakeElement("preset-free");
  presetFree.setAttribute("data-mode", "free");
  presetFree.setAttribute("data-minutes", "0");
  const presetPause = createFakeElement("preset-pause");
  presetPause.setAttribute("data-mode", "pause");
  presetPause.setAttribute("data-minutes", "0");

  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };
  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll(sel) { return sel === ".preset-btn" ? [preset50, presetFree, presetPause] : []; }
    },
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; },
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);
  ctx.BreakGuardianHost.applyHostState({ language: "fr", hasMusicApp: true, musicEnabled: false });

  const tick1s = intervals.find((i) => i.ms === 1000).fn;

  // Selecting Free mode hides Off-screen row & updates badge
  presetFree.click();
  assert.equal(getEl("work-mode-row").classList.contains("is-hidden"), true);
  assert.equal(getEl("card-state-badge").textContent, "Mode Compagnon");
  assert.equal(getEl("card-subtitle").textContent, "Chrono libre · zéro alarme");

  // Starting Free mode emits startFree, hides progress bar, labels secondary button "Passer en dodo"
  getEl("intent-input").value = "Hobonichi soirée";
  getEl("btn-start").click();
  assert.equal(posted.some((m) => m.type === "startFree" && m.intent === "Hobonichi soirée"), true);
  assert.equal(getEl("active-progress-track").classList.contains("is-hidden"), true);
  assert.equal(getEl("btn-cancel-block").textContent, "Passer en dodo");
  assert.equal(pillSprite.getAttribute("data-mood"), "free");

  // Count-up at 42m10s -> never triggers stretch/landing/stillThere
  fakeNow += (42 * 60 + 10) * 1000;
  tick1s();
  assert.equal(getEl("pill-text").textContent, "42:10");
  assert.equal(getEl("active-timer").textContent, "42:10");
  assert.equal(posted.some((m) => m.type === "enterStretch" || m.type === "enterLanding"), false);

  // Still There & Away Recovery must be ignored in free mode
  ctx.BreakGuardianHost.enterStillThereCheckin(300, 60);
  assert.equal(getEl("still-there-box").classList.contains("is-hidden"), true);
  ctx.BreakGuardianHost.enterAwayRecovery(360);
  assert.equal(getEl("panel-away").classList.contains("is-hidden"), true);

  // At 95m -> pill formats cleanly as 1h35, timer as 1:35:00, subtitle warns 90 min+, and mood switches to free_tired (>= 90m)
  fakeNow += (52 * 60 + 50) * 1000; // total 95m00s
  tick1s();
  assert.equal(getEl("pill-text").textContent, "1h35");
  assert.equal(getEl("active-timer").textContent, "1:35:00");
  assert.equal(getEl("card-subtitle").textContent, "90 min+ sans pause");
  assert.equal(pillSprite.getAttribute("data-mood"), "free_tired");
  assert.equal(posted.some((m) => m.type === "enterStretch" || m.type === "enterLanding"), false);

  // Corrupted free snapshot with blockStartMs=0 falls back safely to sleep (never 57 years!)
  ctx.BreakGuardianHost.restoreSession({ phase: "free", blockStartMs: 0 });
  assert.equal(getEl("pill-text").textContent, "Zzz");
  // Restore valid 95m free session before testing finish-to-interstitial
  ctx.BreakGuardianHost.restoreSession({ phase: "free", intent: "Hobonichi soirée", blockStartMs: fakeNow - 95 * 60_000 });
  tick1s();

  // Finish free session -> enters interstitial just like a normal focus session (no overtime wording)
  getEl("btn-finish").click();
  assert.equal(getEl("panel-interstitial").classList.contains("is-hidden"), false);
  assert.equal(getEl("summary-duration").textContent, "95 min");
  assert.equal(getEl("summary-hint").textContent, "Session libre");
  assert.equal(getEl("interstitial-note").value, "Hobonichi soirée");

  posted.length = 0;
  getEl("btn-next-block").click();
  assert.equal(posted.some((m) => m.type === "completeInterstitial" && m.save === true && m.minutes === 95), true);
  assert.equal(posted.some((m) => m.type === "prepareNextBlock"), true);

  // Quick sleep ("Passer en dodo") from Free mode stops without logging
  presetFree.click();
  getEl("btn-start").click();
  fakeNow += 5 * 60_000;
  tick1s();
  posted.length = 0;
  getEl("btn-cancel-block").click();
  assert.equal(posted.some((m) => m.type === "cancelBlock"), true);
  assert.equal(posted.some((m) => m.type === "completeInterstitial"), false);
  assert.equal(getEl("pill-text").textContent, "Zzz");

  // Verify free mood runs (row 4) and grooms (row 9/2), and free_tired nods off (row 7) + runs (row 4)
  const freeRows = new Set();
  for (const r of [0.1, 0.7]) {
    let t = null;
    const sp = createFakeElement("free-sp");
    const bunnyCtx = vm.createContext({
      window: {},
      document: { createElement: () => sp },
      setTimeout: (fn) => { t = fn; return 1; },
      clearTimeout() {},
      setInterval() { return 1; },
      clearInterval() {},
      Math: { ...Math, random: () => r, floor: Math.floor }
    });
    bunnyCtx.window = bunnyCtx;
    vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), bunnyCtx);
    const el = bunnyCtx.BreakGuardianBunny.mount(createFakeElement("slot"));
    bunnyCtx.BreakGuardianBunny.setMood(el, "free");
    t();
    freeRows.add(el.getAttribute("data-row"));
  }
  assert.equal(freeRows.has("4"), true, "free mood must occasionally run (row 4)");
  assert.equal(freeRows.has("2") || freeRows.has("9"), true, "free mood must also groom/hop (row 2/9)");

  const freeTiredRows = new Set();
  for (const r of [0.1, 0.7, 0.95]) {
    let t = null;
    const sp = createFakeElement("ft-sp");
    const bunnyCtx = vm.createContext({
      window: {},
      document: { createElement: () => sp },
      setTimeout: (fn) => { t = fn; return 1; },
      clearTimeout() {},
      setInterval() { return 1; },
      clearInterval() {},
      Math: { ...Math, random: () => r, floor: Math.floor }
    });
    bunnyCtx.window = bunnyCtx;
    vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), bunnyCtx);
    const el = bunnyCtx.BreakGuardianBunny.mount(createFakeElement("slot"));
    bunnyCtx.BreakGuardianBunny.setMood(el, "free_tired");
    t();
    freeTiredRows.add(el.getAttribute("data-row"));
  }
  assert.equal(freeTiredRows.has("7"), true, "free_tired must nod off (row 7)");
  assert.equal(freeTiredRows.has("4"), true, "free_tired can still occasionally run (row 4)");
});

test("Lunch prompt never hijacks open launch card, skip-today dismisses cleanly, and pause resume emits endPause", () => {
  const posted = [];
  const intervals = [];
  let fakeNow = 1_700_000_000_000;
  const elements = new Map();
  const getEl = (id) => {
    if (!elements.has(id)) elements.set(id, createFakeElement(id));
    return elements.get(id);
  };
  const presetPause = createFakeElement("preset-pause");
  presetPause.setAttribute("data-mode", "pause");
  presetPause.setAttribute("data-minutes", "0");
  const pillSprite = createFakeElement("pill-bunny-sprite");
  let createdCount = 0;

  const DateShim = class extends Date {
    constructor(...args) { super(args.length ? args[0] : fakeNow); }
    static now() { return fakeNow; }
  };
  const ctx = vm.createContext({
    window: { webkit: { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } } },
    document: {
      activeElement: null,
      documentElement: { lang: "en" },
      body: createFakeElement("body"),
      createElement() { return createdCount++ === 0 ? pillSprite : createFakeElement(); },
      getElementById: getEl,
      querySelectorAll(sel) { return sel === ".preset-btn" ? [presetPause] : []; }
    },
    Date: DateShim,
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: (fn, ms) => { intervals.push({ fn, ms }); return intervals.length; },
    clearInterval: () => {},
    requestAnimationFrame: (fn) => fn(),
    Math, parseInt, Number, Boolean, String, Array, Object
  });
  ctx.window = ctx;
  ctx.window.webkit = { messageHandlers: { guardian: { postMessage(msg) { posted.push(msg); } } } };

  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/i18n.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/bunny.js"), "utf8"), ctx);
  vm.runInContext(fs.readFileSync(path.join(repoDir, "ui/app.js"), "utf8"), ctx);
  ctx.BreakGuardianHost.applyHostState({ language: "fr" });

  const tick1s = intervals.find((i) => i.ms === 1000).fn;

  // Start a pause, advance 4 min, click "Reprendre un focus" -> must emit endPause(4, idle) and open idle card
  presetPause.click();
  getEl("btn-start").click();
  fakeNow += 4 * 60_000;
  tick1s();
  posted.length = 0;
  getEl("btn-resume-focus").click();
  assert.equal(posted.some((m) => m.type === "endPause" && m.minutes === 4 && m.next === "idle"), true);
  assert.equal(getEl("panel-idle").classList.contains("is-hidden"), false);

  // While idle card is OPEN, triggerLunch MUST NOT hijack panel-idle into panel-lunch
  ctx.BreakGuardianHost.applyHostState({ lunchAvailable: true, lunchDoneToday: false, triggerLunch: true });
  assert.equal(getEl("panel-idle").classList.contains("is-hidden"), false);
  assert.equal(getEl("panel-lunch").classList.contains("is-hidden"), true);

  // Once collapsed, triggerLunch gently switches pill to "Déj ?"
  ctx.BreakGuardianHost.collapse();
  ctx.BreakGuardianHost.applyHostState({ lunchAvailable: true, lunchDoneToday: false, triggerLunch: true });
  assert.equal(getEl("pill-text").textContent, "Déj ?");

  // Clicking "Pas de pause déj aujourd'hui" dismisses lunch for the day and opens panel-idle ready to work
  ctx.BreakGuardianHost.openFromHost();
  posted.length = 0;
  getEl("btn-lunch-skip-today").click();
  assert.equal(posted.some((m) => m.type === "lunchDismiss"), true);
  assert.equal(getEl("panel-idle").classList.contains("is-hidden"), false);
  assert.equal(getEl("panel-lunch").classList.contains("is-hidden"), true);
  assert.equal(getEl("btn-eat-idle").classList.contains("is-hidden"), true);

  // Stale in-flight host payload within 3s must NOT revert lunchDoneToday or re-show eat buttons
  ctx.BreakGuardianHost.applyHostState({ lunchAvailable: true, lunchDoneToday: false, triggerLunch: true });
  assert.equal(getEl("btn-eat-idle").classList.contains("is-hidden"), true);
  assert.equal(getEl("panel-lunch").classList.contains("is-hidden"), true);

  // Footer update pill appears when updateAvailable=true, hides inside Settings, and clicking it opens Settings
  assert.equal(getEl("btn-footer-update").classList.contains("is-hidden"), true);
  ctx.BreakGuardianHost.applyHostState({
    updateStatus: { currentVersion: "2.7.1", latestVersion: "2.8.0", updateAvailable: true, state: "available", message: "" }
  });
  assert.equal(getEl("btn-footer-update").classList.contains("is-hidden"), false);
  assert.equal(getEl("footer-update-label").textContent, "↑ v2.8.0");
  getEl("btn-footer-update").click();
  assert.equal(getEl("panel-settings").classList.contains("is-hidden"), false);
  assert.equal(getEl("btn-footer-update").classList.contains("is-hidden"), true);
});
