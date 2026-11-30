// TabsManager Bridge: connects this browser to the TabsManager Mac app.
//
// The browser starts the app's helper (native messaging host "com.tabsmanager.bridge"),
// which relays messages to the app. This script sends the full list of tabs whenever it
// changes, and carries out the app's commands: activate, close and open.
//
// One script for both families: Firefox and Zen run it as a persistent background page
// (`browser`), Chromium browsers as a Manifest V3 service worker (`chrome`).

const api = globalThis.browser ?? globalThis.chrome;
// Recent Chromium also defines `browser`, so test for a Gecko-only API instead.
const isGecko = typeof api.runtime.getBrowserInfo === "function";
const HOST = "com.tabsmanager.bridge";
const PUSH_DELAY_MS = 150;
const MAX_RETRY_MS = 10000; // keep the app's Restore wait (12 s) above this

let port = null;
let retryMs = 1000;
let retryTimer = null;
let pushTimer = null;

function connect() {
  if (port) return;
  clearTimeout(retryTimer);
  port = api.runtime.connectNative(HOST);
  port.onMessage.addListener((message) => {
    retryMs = 1000; // the app answered, so the helper works
    handle(message);
  });
  port.onDisconnect.addListener((closed) => {
    // The helper is not installed, or the app quit. Try again later, slower each time.
    // Reading the error marks it handled (Chromium logs unchecked ones as extension errors).
    void (closed?.error ?? api.runtime.lastError);
    port = null;
    retryTimer = setTimeout(connect, retryMs);
    retryMs = Math.min(retryMs * 2, MAX_RETRY_MS);
  });
  schedulePush(0);
}

async function snapshot() {
  const windows = await api.windows.getAll({ populate: true, windowTypes: ["normal"] });
  return windows.map((window) => ({
    id: window.id,
    focused: window.focused,
    tabs: window.tabs.map((tab) => ({
      id: tab.id,
      index: tab.index,
      title: tab.title || "",
      url: tab.url || tab.pendingUrl || "",
      active: tab.active,
      hidden: Boolean(tab.hidden),
    })),
  }));
}

async function push() {
  if (!port) return;
  const windows = await snapshot();
  port?.postMessage({ type: "tabs", windows });
}

function schedulePush(delay = PUSH_DELAY_MS) {
  clearTimeout(pushTimer);
  pushTimer = setTimeout(() => push().catch((error) => console.error(error)), delay);
}

function reply(id, ok, error) {
  if (port && id !== undefined) port.postMessage({ type: "reply", id, ok, error: error || null });
}

async function openURLs(urls) {
  const failures = [];
  let window = null;
  try {
    window = await api.windows.getLastFocused({ windowTypes: ["normal"] });
  } catch {
    window = null;
  }
  for (const [index, url] of urls.entries()) {
    const active = index === urls.length - 1;
    try {
      if (window) {
        await api.tabs.create({ url, windowId: window.id, active });
      } else {
        window = await api.windows.create({ url });
      }
    } catch (error) {
      failures.push(`${url}: ${error.message || error}`);
    }
  }
  if (window) await api.windows.update(window.id, { focused: true });
  return failures;
}

async function handle(message) {
  try {
    switch (message.type) {
      case "snapshot":
        await push();
        return;
      case "activate": {
        const tab = await api.tabs.update(message.tabId, { active: true });
        await api.windows.update(tab.windowId, { focused: true });
        reply(message.id, true);
        return;
      }
      case "close":
        await api.tabs.remove(message.tabIds);
        reply(message.id, true);
        return;
      case "open": {
        const failures = await openURLs(message.urls);
        reply(message.id, failures.length === 0, failures.join("\n"));
        return;
      }
      default:
        reply(message.id, false, `Unknown command ${message.type}`);
    }
  } catch (error) {
    reply(message.id, false, String(error.message || error));
  }
}

const onChange = () => schedulePush();
api.tabs.onCreated.addListener(onChange);
api.tabs.onRemoved.addListener(onChange);
api.tabs.onActivated.addListener(onChange);
api.tabs.onMoved.addListener(onChange);
api.tabs.onAttached.addListener(onChange);
api.tabs.onDetached.addListener(onChange);
if (isGecko) {
  api.tabs.onUpdated.addListener(onChange, { properties: ["url", "title", "hidden"] });
} else {
  // Chromium has no update filter; skip loading-progress events.
  api.tabs.onUpdated.addListener((_tabId, change) => {
    if (change.url !== undefined || change.title !== undefined) onChange();
  });
}
api.windows.onCreated.addListener(onChange);
api.windows.onRemoved.addListener(onChange);

// A Manifest V3 service worker is stopped when idle. An open native port keeps it running,
// but while the app is not running there is no port: wake up every 30 s to reconnect.
if (api.alarms) {
  api.alarms.create("reconnect", { periodInMinutes: 0.5 });
  api.alarms.onAlarm.addListener(() => connect());
}

connect();
