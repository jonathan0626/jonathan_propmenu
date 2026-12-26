"use strict";

const el = id => document.getElementById(id);
const input = el("propId");
const keys = new Set();
const camera = ["w", "a", "s", "d", "q", "e"];
let session = null;
let loading = false;
let closing = false;
let timer;
let cameraEpoch;
let sequence = 0;

async function send(name, fields = {}) {
  const response = await fetch(`https://${GetParentResourceName()}/${name}`, {
    method: "POST",
    headers: {"Content-Type": "application/json"},
    body: JSON.stringify({session, ...fields}),
  });
  if (!response.ok) throw new Error("NUI request failed");
  return response.json();
}

function message(text = "") {
  el("error").textContent = text;
  el("error").hidden = !text;
}

function pending(value) {
  loading = value;
  input.readOnly = value;
  el("submit").disabled = value;
  el("submit").textContent = value ? "載入中…" : "開始預覽";
}

function reset() {
  clearInterval(timer);
  keys.clear();
  cameraEpoch = undefined;
  sequence = 0;
  session = null;
  closing = false;
  pending(false);
  el("menu").hidden = el("preview").hidden = true;
  el("rotate").disabled = false;
  el("control-error").hidden = true;
  message();
}

function countdown(duration, remaining = duration) {
  clearInterval(timer);
  const until = Date.now() + remaining;
  const tick = () => {
    const left = Math.max(0, until - Date.now());
    el("timer").textContent = Math.ceil(left / 1000) + " s";
    el("progress").style.width = (left / duration) * 100 + "%";
    // The client owns expiry and releases focus even if the browser stalls.
    if (!left) clearInterval(timer);
  };
  tick();
  timer = setInterval(tick, 100);
}

window.addEventListener("message", ({data}) => {
  if (!Number.isSafeInteger(data?.session)) return;
  if (data.action === "show") {
    if (session === data.session) return;
    reset();
    session = data.session;
    input.value = data.propId || "";
    el("menu").hidden = false;
    input.focus();
  } else if (data.session === session) {
    if (data.action === "hidePreviewPanel") reset();
    if (data.action === "showPreviewPanel" && !closing) {
      if (cameraEpoch != null && data.cameraEpoch <= cameraEpoch) return;
      cameraEpoch = data.cameraEpoch;
      sequence = 0;
      keys.clear();
      pending(false);
      input.blur();
      el("menu").hidden = true;
      el("model").textContent = data.propId;
      el("preview").hidden = false;
      countdown(data.durationMs > 0 ? data.durationMs : 15000, data.remainingMs);
    }
  }
});

el("form").addEventListener("submit", async event => {
  event.preventDefault();
  if (session === null || loading || closing || el("menu").hidden) return;
  const propId = input.value.trim();
  if (!/^[A-Za-z0-9_.-]{1,100}$/.test(propId)) {
    message("請輸入 1 至 100 個英數字、底線、連字號或句點。");
    input.focus();
    return;
  }
  const id = session;
  pending(true);
  message();
  const result = await send("previewProp", {propId}).catch(() => null);
  if (session !== id || closing || el("menu").hidden) return;
  if (result?.status !== "ok") {
    pending(false);
    message(result?.message || "無法開始預覽，請稍後再試。");
    input.focus();
  }
});

async function closePanel() {
  if (session === null || closing) return;
  const id = session;
  closing = true;
  const result = await send("cancelPreview").catch(() => null);
  if (id !== session) return;
  if (result?.status === "ok") reset();
  else {
    closing = false;
    if (!el("menu").hidden) {
      pending(false);
      message("關閉失敗，請再按一次 Esc。");
    }
  }
}

el("cancel").addEventListener("click", closePanel);
el("close").addEventListener("click", closePanel);
el("rotate").addEventListener("click", async () => {
  if (session === null || closing || el("preview").hidden || el("rotate").disabled) return;
  const id = session;
  el("rotate").disabled = true;
  const result = await send("rotateProp").catch(() => null);
  if (session !== id) return;
  el("rotate").disabled = false;
  el("control-error").textContent = "旋轉失敗，請再試一次。";
  el("control-error").hidden = result?.status === "ok";
});

// Forward only state changes. Movement uses the game frame clock.
function updateKeys() {
  send("cameraKeys", {cameraEpoch, sequence: ++sequence, keys: [...keys]}).catch(() => {});
}

window.addEventListener("keydown", event => {
  if (session === null || closing) return;
  if (event.key === "Escape") {
    event.preventDefault();
    if (!event.repeat) closePanel();
    return;
  }
  if (el("preview").hidden || event.altKey || event.ctrlKey || event.metaKey) return;
  const key = event.key.toLowerCase();
  if (!camera.includes(key)) return;
  event.preventDefault();
  if (!keys.has(key)) {
    keys.add(key);
    updateKeys();
  }
});

window.addEventListener("keyup", event => {
  if (keys.delete(event.key.toLowerCase())) updateKeys();
});

window.addEventListener("blur", () => {
  if (keys.size) {
    keys.clear();
    updateKeys();
  }
});

// Request the active scene only after all listeners can receive its state.
if (typeof GetParentResourceName === "function") send("ready").catch(() => {});
