/**
 * Laboratory measurement of a production Next server.
 * Not a field Core Web Vitals sample. Prints timings only.
 */
import { spawn } from 'node:child_process';

const chrome =
  process.env.CHROME_PATH || 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const url = process.argv[2];
const width = Number(process.argv[3] || 1440);
const height = Number(process.argv[4] || 900);
if (!url) {
  console.error('usage: node measure-production-page.mjs <url> [width] [height]');
  process.exit(1);
}

const port = 9333 + Math.floor(Math.random() * 200);
const child = spawn(
  chrome,
  [
    '--headless=new',
    '--disable-gpu',
    `--remote-debugging-port=${port}`,
    `--window-size=${width},${height}`,
    '--user-data-dir=' + `E:/AuvoraPortable/LocalSecrets/chrome-measure-${port}`,
    'about:blank',
  ],
  { stdio: 'ignore' },
);

async function waitFor(ms) {
  await new Promise((resolve) => setTimeout(resolve, ms));
}

try {
  let version = null;
  for (let attempt = 0; attempt < 40; attempt += 1) {
    try {
      version = await fetch(`http://127.0.0.1:${port}/json/version`).then((response) =>
        response.json(),
      );
      break;
    } catch {
      await waitFor(250);
    }
  }
  if (!version?.webSocketDebuggerUrl) throw new Error('chrome-debug-unavailable');
  const targets = await fetch(`http://127.0.0.1:${port}/json/list`).then((response) =>
    response.json(),
  );
  const page = targets.find((target) => target.type === 'page');
  const socket = new WebSocket(page.webSocketDebuggerUrl);
  let id = 0;
  const pending = new Map();
  socket.addEventListener('message', (event) => {
    const message = JSON.parse(event.data);
    if (message.id && pending.has(message.id)) {
      pending.get(message.id)(message);
      pending.delete(message.id);
    }
  });
  await new Promise((resolve) => socket.addEventListener('open', resolve, { once: true }));
  function send(method, params = {}) {
    const messageId = ++id;
    socket.send(JSON.stringify({ id: messageId, method, params }));
    return new Promise((resolve) => pending.set(messageId, resolve));
  }
  await send('Emulation.setDeviceMetricsOverride', {
    width,
    height,
    deviceScaleFactor: 1,
    mobile: width < 768,
  });
  await send('Page.enable');
  await send('Runtime.enable');
  await send('Page.addScriptToEvaluateOnNewDocument', {
    source: `window.__lab = { lcp: null, cls: 0 };
      new PerformanceObserver((list) => {
        const entries = list.getEntries();
        const last = entries[entries.length - 1];
        if (last) window.__lab.lcp = last.startTime;
      }).observe({ type: 'largest-contentful-paint', buffered: true });
      new PerformanceObserver((list) => {
        for (const entry of list.getEntries()) {
          if (!entry.hadRecentInput) window.__lab.cls += entry.value;
        }
      }).observe({ type: 'layout-shift', buffered: true });`,
  });
  await send('Page.navigate', { url });
  const started = Date.now();
  let loaded = false;
  while (!loaded && Date.now() - started < 20000) {
    const state = await send('Runtime.evaluate', {
      expression: 'document.readyState',
      returnByValue: true,
    });
    loaded = state.result?.result?.value === 'complete';
    if (!loaded) await waitFor(250);
  }
  await waitFor(500);
  const result = await send('Runtime.evaluate', {
    expression: `(() => {
      const nav = performance.getEntriesByType('navigation')[0];
      const paints = performance.getEntriesByType('paint').map((entry) => [entry.name, Math.round(entry.startTime)]);
      return {
        waitForRequest: nav ? Math.round(nav.requestStart) : null,
        serverWait: nav ? Math.round(nav.responseStart - nav.requestStart) : null,
        ttfb: nav ? Math.round(nav.responseStart) : null,
        dcl: nav ? Math.round(nav.domContentLoadedEventEnd) : null,
        load: nav ? Math.round(nav.loadEventEnd) : null,
        lcp: window.__lab?.lcp == null ? null : Math.round(window.__lab.lcp),
        cls: window.__lab ? Number(window.__lab.cls.toFixed(3)) : null,
        paints,
      };
    })()`,
    returnByValue: true,
  });
  console.log(JSON.stringify({ url, width, height, ...(result.result?.result?.value ?? {}) }));
  socket.close();
} finally {
  child.kill();
}
