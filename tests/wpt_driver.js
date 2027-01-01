/* wpt_driver - what tests ask of the mouse, the keys and the browser itself, for resources/testdriver.js of the web
   platform tests. In place of the file testdriver-vendor.js that a browser under WebDriver gets from their runner.
   Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. */
"use strict";

(function () {
  const driver = window.test_driver_internal;
  const input = window.__wpt_input;
  driver.in_automation = true;

  const names = {
    "\uE003": ["Backspace", "Backspace"], "\uE004": ["Tab", "Tab"], "\uE005": ["Clear", ""],
    "\uE006": ["Enter", "Enter"], "\uE007": ["Enter", "Enter"], "\uE008": ["Shift", "ShiftLeft", 1],
    "\uE009": ["Control", "ControlLeft", 1], "\uE00A": ["Alt", "AltLeft", 1], "\uE00B": ["Pause", ""],
    "\uE00C": ["Escape", "Escape"], "\uE00D": [" ", "Space"], "\uE00E": ["PageUp", "PageUp"],
    "\uE00F": ["PageDown", "PageDown"], "\uE010": ["End", "End"], "\uE011": ["Home", "Home"],
    "\uE012": ["ArrowLeft", "ArrowLeft"], "\uE013": ["ArrowUp", "ArrowUp"], "\uE014": ["ArrowRight", "ArrowRight"],
    "\uE015": ["ArrowDown", "ArrowDown"], "\uE016": ["Insert", "Insert"], "\uE017": ["Delete", "Delete"],
    "\uE018": [";", "Semicolon"], "\uE019": ["=", "Equal"], "\uE024": ["*", "NumpadMultiply", 3],
    "\uE025": ["+", "NumpadAdd", 3], "\uE027": ["-", "NumpadSubtract", 3], "\uE028": [".", "NumpadDecimal", 3],
    "\uE029": ["/", "NumpadDivide", 3], "\uE03D": ["Meta", "MetaLeft", 1], "\uE050": ["Shift", "ShiftRight", 2],
    "\uE051": ["Control", "ControlRight", 2], "\uE052": ["Alt", "AltRight", 2], "\uE053": ["Meta", "MetaRight", 2],
    " ": [" ", "Space"], "\n": ["Enter", "Enter"], "\r": ["Enter", "Enter"], "\t": ["Tab", "Tab"],
    "`": ["`", "Backquote"], "~": ["~", "Backquote"], "-": ["-", "Minus"], "_": ["_", "Minus"], "=": ["=", "Equal"],
    "+": ["+", "Equal"], "[": ["[", "BracketLeft"], "{": ["{", "BracketLeft"], "]": ["]", "BracketRight"],
    "}": ["}", "BracketRight"], "\\": ["\\", "Backslash"], "|": ["|", "Backslash"], ";": [";", "Semicolon"],
    ":": [":", "Semicolon"], "'": ["'", "Quote"], "\"": ["\"", "Quote"], ",": [",", "Comma"], "<": ["<", "Comma"],
    ".": [".", "Period"], ">": [">", "Period"], "/": ["/", "Slash"], "?": ["?", "Slash"],
  };
  const shifted = { "!": 1, "@": 2, "#": 3, "$": 4, "%": 5, "^": 6, "&": 7, "*": 8, "(": 9, ")": 0 };
  for (let i = 0; i < 10; i++)
    names[String.fromCharCode(0xE01A + i)] = [String(i), "Numpad" + i, 3];
  for (let i = 1; i <= 12; i++)
    names[String.fromCharCode(0xE030 + i)] = ["F" + i, "F" + i];

  const flags = { Shift: 1, Control: 2, Alt: 4, Meta: 8 };
  /* held for all that comes after it */
  let held = 0;

  function describe(key) {
    if (names[key]) return names[key];
    if (/^[0-9]$/.test(key)) return [key, "Digit" + key];
    if (/^[a-zA-Z]$/.test(key)) return [key, "Key" + key.toUpperCase()];
    if (key in shifted) return [key, "Digit" + shifted[key]];
    return [key, ""];
  }

  function press(context, key, isDown) {
    let [name, code, location] = describe(key);
    if (name in flags) held = isDown ? held | flags[name] : held & ~flags[name];
    if ((held & 1) && /^[a-z]$/.test(name)) name = name.toUpperCase();
    input(context, isDown ? "keydown" : "keyup", name, code, location || 0, held);
  }

  function wait(time) {
    return new Promise(resolve => setTimeout(resolve, time));
  }

  /* the runner is another program, so the page goes on for a while before anything happens */
  async function begin() {
    await wait(1);
  }

  /* and what was done is on the screen when it answers */
  async function finish() {
    await new Promise(resolve => {
      let isDone = false;
      const end = () => { if (!isDone) { isDone = true; resolve(); } };
      requestAnimationFrame(() => setTimeout(end, 0));
      setTimeout(end, 50);
    });
  }

  function windowOf(element) {
    const view = element.ownerDocument.defaultView;
    if (!view) throw new Error("Browsing context for element was detached");
    return view;
  }

  /* the middle of the part that can be seen */
  function middle(element) {
    const view = windowOf(element);
    const box = element.getClientRects()[0] || element.getBoundingClientRect();
    const left = Math.max(0, Math.min(box.left, box.right)), right = Math.min(view.innerWidth, Math.max(box.left, box.right));
    const top = Math.max(0, Math.min(box.top, box.bottom)), bottom = Math.min(view.innerHeight, Math.max(box.top, box.bottom));
    return [Math.floor((left + right) / 2), Math.floor((top + bottom) / 2)];
  }

  function pointer(context, what, state, button, action) {
    input(context, what, state.type, state.number, state.x, state.y, button, state.buttons, held, action.width || 1,
      action.height || 1, action.pressure || 0, action.tangentialPressure || 0, action.tiltX || 0, action.tiltY || 0,
      action.twist || 0);
  }

  const bit = [1, 4, 2, 8, 16];
  /* where each is, until the next sequence */
  const states = {};
  let count = 0;

  driver.action_sequence = async function (sources, context = null) {
    await begin();
    context = context || window;
    let ticks = 0;
    for (const source of sources) {
      ticks = Math.max(ticks, source.actions.length);
      if (source.type !== "pointer") continue;
      const type = (source.parameters && source.parameters.pointerType) || "mouse";
      const old = states[source.id];
      if (!old || old.type !== type)
        states[source.id] = { type, number: type === "mouse" ? 0 : count++, x: 0, y: 0, buttons: 0 };
    }
    for (let tick = 0; tick < ticks; tick++) {
      let time = 0;
      for (const source of sources) {
        const action = source.actions[tick];
        if (!action) continue;
        time = Math.max(time, action.duration || 0);
        const state = states[source.id];
        switch (action.type) {
          case "keyDown": press(context, action.value, true); break;
          case "keyUp": press(context, action.value, false); break;
          case "pointerMove": {
            let x = action.x || 0, y = action.y || 0, view = context;
            const origin = action.origin;
            if (origin === "pointer") {
              x += state.x; y += state.y;
            } else if (origin && typeof origin === "object") {
              const place = middle(origin);
              x += place[0]; y += place[1];
              view = windowOf(origin);
            }
            state.x = x; state.y = y;
            if (view !== context) {
              const place = input(view, "place", x, y), corner = input(context, "place", 0, 0);
              state.x = place[0] - corner[0]; state.y = place[1] - corner[1];
            }
            if (state.type !== "touch" || state.buttons) pointer(context, "pointermove", state, -1, action);
            break;
          }
          case "pointerDown": {
            const button = action.button || 0;
            state.buttons |= bit[button];
            pointer(context, "pointerdown", state, button, action);
            break;
          }
          case "pointerUp": {
            const button = action.button || 0;
            if (!(state.buttons & bit[button])) break;
            state.buttons &= ~bit[button];
            pointer(context, "pointerup", state, button, action);
            break;
          }
          case "pointerCancel":
            state.buttons = 0;
            pointer(context, "pointercancel", state, -1, action);
            break;
          case "scroll": {
            let x = action.x || 0, y = action.y || 0, view = context;
            if (action.origin && typeof action.origin === "object") {
              const place = middle(action.origin);
              x += place[0]; y += place[1];
              view = windowOf(action.origin);
            }
            input(view, "wheel", x, y, action.deltaX || 0, action.deltaY || 0, held);
            break;
          }
        }
      }
      await wait(Math.max(time, 1));
    }
    await finish();
  };

  driver.click = async function (element, coords) {
    await begin();
    const view = windowOf(element);
    const state = states.click = states.click || { type: "mouse", number: 0, x: 0, y: 0, buttons: 0 };
    state.x = coords.x; state.y = coords.y;
    pointer(view, "pointermove", state, -1, {});
    state.buttons = 1;
    pointer(view, "pointerdown", state, 0, {});
    state.buttons = 0;
    pointer(view, "pointerup", state, 0, {});
    await finish();
  };

  driver.send_keys = async function (element, keys) {
    await begin();
    const view = windowOf(element);
    if (element.localName === "input" && element.type === "file")
      throw new Error("files are not implemented");
    let root = element.getRootNode();
    if (root.activeElement !== element) {
      element.focus();
      if (element.setSelectionRange && element.value) {
        try { element.setSelectionRange(element.value.length, element.value.length); } catch (e) {}
      }
    }
    const before = held;
    for (const key of keys) {
      if (key === "\uE000") { held = 0; continue; }
      const isModifier = describe(key)[0] in flags;
      const isUpper = /^[A-Z~!@#$%^&*()_+{}|:"<>?]$/.test(key) && !(held & 1);
      if (isUpper) press(view, "\uE008", true);
      press(view, key, true);
      if (!isModifier) press(view, key, false);
      if (isUpper) press(view, "\uE008", false);
    }
    for (const [name, key] of [["Shift", "\uE008"], ["Control", "\uE009"], ["Alt", "\uE00A"], ["Meta", "\uE03D"]])
      if ((held & flags[name]) && !(before & flags[name])) press(view, key, false);
    await finish();
  };

  driver.delete_all_cookies = async function (context = null) {
    await begin();
    __wpt_cookies("delete");
  };

  // as WebDriver has them: https://w3c.github.io/webdriver/#cookies
  driver.get_all_cookies = async function (context = null) {
    await begin();
    return __wpt_cookies("all", (context || window).location.hostname).map(
      ([name, value, domain, path, secure, httpOnly, expiry, sameSite]) => {
        const cookie = { name, value, domain, path, secure, httpOnly, sameSite };
        if (expiry !== null) cookie.expiry = expiry;
        return cookie;
      });
  };

  driver.get_named_cookie = async function (name, context = null) {
    return (await driver.get_all_cookies(context)).find(cookie => cookie.name === name);
  };

  driver.get_window_rect = async function (context = null) {
    await begin();
    return { x: 0, y: 0, width: outerWidth, height: outerHeight };
  };

  driver.set_permission = async function () { await begin(); };
  driver.set_storage_access = async function () { await begin(); };
  driver.bidi.permissions.set_permission = async function () { await begin(); };
})();
