/**
 * Laboratory timings for a local production server.
 * One Chrome process. The first navigation is cold. The second is warm.
 * serverWait is responseStart minus requestStart. It excludes browser startup.
 * Not a field Core Web Vitals sample.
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
    `--user-data-dir=E:/AuvoraPortable/LocalSecrets/chrome-measure-${port}`,
    'about:blank',
  ],
  { stdio: 'ignore' },
);

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

try {
  let version = null;
  for (let attempt = 0; attempt < 40 && !version; attempt += 1) {
    try {
      version = await fetch(`http://127.0.0.1:${port}/json/version`).then((response) =>
        response.json(),
      );
    } catch {
      await wait(250);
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
  const send = (method, params = {}) => {
    const messageId = ++id;
    socket.send(JSON.stringify({ id: messageId, method, params }));
    return new Promise((resolve) => pending.set(messageId, resolve));
  };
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
        const last = list.getEntries().at(-1);
        if (last) window.__lab.lcp = last.startTime;
      }).observe({ type: 'largest-contentful-paint', buffered: true });
      new PerformanceObserver((list) => {
        for (const entry of list.getEntries()) {
          if (!entry.hadRecentInput) window.__lab.cls += entry.value;
        }
      }).observe({ type: 'layout-shift', buffered: true });`,
  });

  async function sample(label) {
    await send('Page.navigate', { url });
    const started = Date.now();
    let ready = false;
    while (!ready && Date.now() - started < 20000) {
      const state = await send('Runtime.evaluate', {
        expression: 'document.readyState',
        returnByValue: true,
      });
      ready = state.result?.result?.value === 'complete';
      if (!ready) await wait(200);
    }
    await wait(400);
    const result = await send('Runtime.evaluate', {
      expression: `(() => {
        const nav = performance.getEntriesByType('navigation')[0];
        return {
          waitBeforeRequest: nav ? Math.round(nav.requestStart) : null,
          serverWait: nav ? Math.round(nav.responseStart - nav.requestStart) : null,
          lcp: window.__lab?.lcp == null ? null : Math.round(window.__lab.lcp),
          cls: window.__lab ? Number(window.__lab.cls.toFixed(3)) : null,
          devIndicator: !!document.querySelector('nextjs-portal'),
        };
      })()`,
      returnByValue: true,
    });
    console.log(JSON.stringify({ label, url, width, ...(result.result?.result?.value ?? {}) }));
  }

  await sample('cold');
  await sample('warm');
  socket.close();
} finally {
  child.kill();
}
