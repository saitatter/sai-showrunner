// Renders the built OBS chat dock in Chromium against a busy fixture chat and
// reports renderer time, transferred bytes and rows that survived ten polls.
import { createServer } from 'node:http';
import { existsSync, readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { resolve, join, extname, sep } from 'node:path';
import { launchChromium } from '../overlay_registry/chromium-launcher.mjs';
const root = resolve(import.meta.dirname, '../..');
const dist = join(root, 'packages/showrunner-obs-overlay/dist/obs-overlay');
if (!existsSync(join(dist, 'chat-dock.html'))) throw new Error('Run yarn overlay:build first.');
const emotes = Array.from({length: 3000}, (_, i) => ({name: `emote${i}`, text: `emote${i}`, platform: 'twitch', provider: '7tv', imageUrl: `https://cdn.7tv.app/emote/${i}/1x.webp`}));
const completions = Object.fromEntries(['twitch', 'youtube', 'kick'].map(name => [name, emotes.map(e => ({text: e.text, label: e.name, kind: 'emote'}))]));
const preferences = {version: 1, fontSize: 14, font: 'system', timestamps: false, newestFirst: false, alternatingRows: false, platformIcons: true, roleBadges: true};
let next = 0, revision = 0, busy = true, bytes = 0, polls = 0;
const messages = [];
const add = () => {
  const n = next++;
  messages.push({identity: `twitch:c:${n}`, platform: 'twitch', viewerId: `${n % 50}`, viewerName: `Viewer ${n % 50}`, message: `hello number ${n}`,
    parts: [{text: 'hello'}, {text: ' '}, {text: 'number'}, {text: ' '}, {text: `${n}`}], isOwner: false, deleted: false, highlighted: false,
    profile: {userId: `${n % 50}`, name: `Viewer ${n % 50}`, login: '', badges: [{title: 'moderator', role: 'moderator'}]},
    quickActions: ['deleteMessage', 'pinMessage', 'unpinMessage', 'timeout', 'ban', 'unban', 'warnUser', 'addVip', 'addModerator'].map(id => ({id, label: id})),
    time: new Date(1.7e12 + n * 1000).toISOString()});
  if (messages.length > 500) messages.shift();
  revision++;
};
for (let i = 0; i < 500; i++) add();
const server = createServer((request, response) => {
  const pathname = new URL(request.url, 'http://localhost').pathname.replace(/^\/overlays(?=\/assets\/)/, '');
  if (pathname === '/api/chat') {
    polls++;
    if (busy) add();
    // Mirrors ChatDockHttpHandler: unchanged chats and known catalogs are not resent.
    const etag = `"${revision}"`;
    response.setHeader('Cache-Control', 'no-store');
    response.setHeader('ETag', etag);
    if (request.headers['if-none-match'] === etag) { response.writeHead(304); response.end(); return; }
    const catalog = request.headers['x-showrunner-catalog'] === '1' ? {} : {completions, emotes};
    const body = JSON.stringify({preferences, events: [], actions: [], messages, catalog: 1, ...catalog});
    bytes += body.length;
    response.setHeader('Content-Type', 'application/json');
    response.end(body); return;
  }
  const file = pathname.startsWith('/assets/') ? resolve(dist, '.' + pathname) : join(dist, 'chat-dock.html');
  if (!file.startsWith(dist + sep) || !existsSync(file)) { response.writeHead(404); response.end(); return; }
  response.setHeader('Content-Type', {'.js': 'text/javascript', '.css': 'text/css', '.html': 'text/html'}[extname(file)] ?? 'application/octet-stream');
  response.end(readFileSync(file));
});
await new Promise(done => server.listen(0, '127.0.0.1', done));
const browser = await launchChromium();
const pending = new Map();
let id = 0, socket;
const send = (method, params = {}) => new Promise((done, fail) => { pending.set(++id, {done, fail}); socket.send(JSON.stringify({id, method, params})); });
const evaluate = async expression => {
  const result = await send('Runtime.evaluate', {expression, awaitPromise: true, returnByValue: true});
  if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails));
  return result.result.value;
};
const metrics = async () => Object.fromEntries((await send('Performance.getMetrics')).metrics.map(m => [m.name, m.value]));
const until = async count => { while (polls < count) await new Promise(done => setTimeout(done, 50)); await new Promise(done => setTimeout(done, 300)); };
const report = [];
try {
  const targets = await (await fetch(`http://127.0.0.1:${browser.port}/json/list`)).json();
  socket = new WebSocket(targets.find(t => t.type === 'page').webSocketDebuggerUrl);
  await new Promise((done, fail) => { socket.onopen = done; socket.onerror = fail; });
  socket.onmessage = event => {
    const message = JSON.parse(event.data);
    const handler = pending.get(message.id);
    if (!handler) return;
    pending.delete(message.id);
    message.error ? handler.fail(new Error(JSON.stringify(message.error))) : handler.done(message.result);
  };
  await send('Performance.enable'); await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', {width: 400, height: 800, deviceScaleFactor: 1, mobile: false});
  await send('Page.navigate', {url: `http://127.0.0.1:${server.address().port}/chat-dock#benchmark`});
  await until(3);
  for (const scenario of ['one new message per poll', 'quiet chat']) {
    busy = scenario !== 'quiet chat';
    await until(polls + 2);
    await evaluate(`document.querySelectorAll('#messages article').forEach(row => { row.dataset.kept = '1' })`);
    const from = await metrics(), start = polls, startBytes = bytes;
    await until(polls + 10);
    const to = await metrics(), count = polls - start;
    const row = {scenario, polls: count,
      rendererMsPerPoll: +(((to.TaskDuration - from.TaskDuration) * 1000) / count).toFixed(1),
      kilobytesPerPoll: Math.round((bytes - startBytes) / count / 1024),
      rowsKept: await evaluate(`document.querySelectorAll('#messages article[data-kept]').length`)};
    report.push(row);
    console.log('SHOWRUNNER_CHAT_DOCK_BENCHMARK ' + JSON.stringify(row));
  }
} finally {
  socket?.close();
  await browser.close();
  server.closeAllConnections(); server.close();
}
mkdirSync(join(root, '.tmp/benchmarks'), {recursive: true});
writeFileSync(join(root, '.tmp/benchmarks/chat-dock.json'), JSON.stringify(report, null, 2) + '\n');
