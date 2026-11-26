// TabsManager Bridge: connects this browser to the TabsManager Mac app.
//
// The browser starts the app's helper (native messaging host "com.tabsmanager.bridge"),
// which relays messages to the app. This script sends the full list of tabs whenever it
// changes, and carries out the app's commands: activate, close and open.

const HOST = "com.tabsmanager.bridge";
const PUSH_DELAY_MS = 150;
const MAX_RETRY_MS = 60000;

let port = null;
let retryMs = 1000;
let pushTimer = null;

function connect() {
  port = browser.runtime.connectNative(HOST);
  port.onMessage.addListener((message) => {
    retryMs = 1000; // the app answered, so the helper works
    handle(message);
  });
  port.onDisconnect.addListener(() => {
    // The helper is not installed, or it exited. Try again later, slower each time.
    port = null;
    setTimeout(connect, retryMs);
    retryMs = Math.min(retryMs * 2, MAX_RETRY_MS);
  });
  schedulePush(0);
}

async function snapshot() {
  const windows = await browser.windows.getAll({ populate: true, windowTypes: ["normal"] });
  return windows.map((window) => ({
    id: window.id,
    focused: window.focused,
    tabs: window.tabs.map((tab) => ({
      id: tab.id,
      index: tab.index,
      title: tab.title || "",
      url: tab.url || "",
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
    window = await browser.windows.getLastFocused({ windowTypes: ["normal"] });
  } catch {
    window = null;
  }
  for (const [index, url] of urls.entries()) {
    const active = index === urls.length - 1;
    try {
      if (window) {
        await browser.tabs.create({ url, windowId: window.id, active });
      } else {
        window = await browser.windows.create({ url });
      }
    } catch (error) {
      failures.push(`${url}: ${error.message || error}`);
    }
  }
  if (window) await browser.windows.update(window.id, { focused: true });
  return failures;
}

async function handle(message) {
  try {
    switch (message.type) {
      case "snapshot":
        await push();
        return;
      case "activate": {
        const tab = await browser.tabs.update(message.tabId, { active: true });
        await browser.windows.update(tab.windowId, { focused: true });
        reply(message.id, true);
        return;
      }
      case "close":
        await browser.tabs.remove(message.tabIds);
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
browser.tabs.onCreated.addListener(onChange);
browser.tabs.onRemoved.addListener(onChange);
browser.tabs.onActivated.addListener(onChange);
browser.tabs.onMoved.addListener(onChange);
browser.tabs.onAttached.addListener(onChange);
browser.tabs.onDetached.addListener(onChange);
browser.tabs.onUpdated.addListener(onChange, { properties: ["url", "title", "hidden"] });
browser.windows.onCreated.addListener(onChange);
browser.windows.onRemoved.addListener(onChange);

connect();
