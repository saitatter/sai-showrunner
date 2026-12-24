import { createServer } from 'node:http';
import { existsSync, readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve, join, extname, sep } from 'node:path';
import { launchChromium } from './chromium-launcher.mjs';
const root = resolve(import.meta.dirname, '../..');
const dist = join(root, 'packages/showrunner-obs-overlay/dist/obs-overlay');
if (!existsSync(join(dist, 'overlay.html'))) throw new Error('Build the overlay before running the browser smoke test.');
const dockToken = 'isolated-browser-smoke-token';
const dockMessages = [
  {identity:'twitch:channel:1', profile:{userId:'same-id',name:'Twitch Viewer',login:'viewer',avatarUrl:'https://static-cdn.jtvnw.net/avatar.png',badges:[{title:'Moderator',role:'moderator',imageUrl:'https://static-cdn.jtvnw.net/badge.png'},{title:'VIP',role:'vip'}]}, quickActions:[{id:'pinMessage',label:'Pin message'},{id:'warnUser',label:'Warn user'}], platform:'twitch', viewerId:'same-id', viewerName:'Twitch Viewer', message:'Hello from Twitch', parts:[{text:'Hello '},{text:'from',imageUrl:'https://static-cdn.jtvnw.net/probe.png'},{text:' '},{text:'Twitch',imageUrl:'https://static-cdn.jtvnw.net/missing.png'}], isOwner:false, deleted:false},
  {identity:'youtube:live:2', quickActions:[{id:'deleteMessage',label:'Delete message'}], platform:'youtube', viewerId:'same-id', viewerName:'<b>YouTube Viewer</b>', message:'<script>window.chatXss=true</script>', parts:[{text:'<script>window.chatXss=true</script>',imageUrl:'javascript:window.chatXss=true'}], isOwner:false, deleted:false},
];
let dockPreferences = {version:1,fontSize:14,font:'system',timestamps:false,newestFirst:false,alternatingRows:false,platformIcons:true,roleBadges:true,animatedEmotes:true,hideCommands:false,preventIgnoredCommands:false,ignoredUsers:[],highlightedUsers:[],highlightedRoles:[],highlightTerms:[],ignoreRules:[]};
const dockRequests = [];
let overlayChatRows = [];
let overlayChatReads = 0;
const server = createServer(async (request, response) => {
  const pathname = decodeURIComponent(new URL(request.url, 'http://localhost').pathname).replace(/^\/overlays(?=\/assets\/)/, '');
  if (pathname === '/overlays/smoke/chat/browser-chat') {
    overlayChatReads++;
    response.setHeader('Content-Type', 'application/json');
    response.end(JSON.stringify({version:1,messages:overlayChatRows.filter(row=>!row.expiresAt || row.expiresAt>Date.now()).map(({expiresAt,...row})=>({...row,...(expiresAt?{expiresInMs:expiresAt-Date.now()}: {})}))})); return;
  }
  if (pathname.startsWith('/api/')) {
    if (request.headers['x-showrunner-chat'] !== dockToken) {response.writeHead(401); response.end(); return;}
    response.setHeader('Content-Type', 'application/json');
    if (pathname === '/api/chat') {response.end(JSON.stringify({actions:[{id:'global',label:'Global probe',scope:'global',platforms:['twitch'],icon:'play',color:'green'},{id:'message',label:'Message probe',scope:'message',platforms:['twitch'],icon:'chat',color:'default'},{id:'event',label:'Event probe',scope:'event',platforms:['twitch'],icon:'star',color:'blue'}],events:[{eventId:'follow-1',eventType:'follow',platform:'twitch',viewerId:'follower',viewerName:'Follower',message:'<b>safe event text</b>',time:'2026-01-01T00:00:00Z'}], messages:dockMessages, preferences:dockPreferences, completions:{twitch:[{text:'!hello',label:'!hello - Hello',kind:'command'},{text:'!hi',label:'!hi - Hello',kind:'command'},{text:'/pause',label:'/pause',kind:'action'},{text:'/resume',label:'/resume',kind:'action'},{text:'\u{1f600}',label:':smile:',kind:'emote'}],youtube:[{text:'\u{1f600}',label:':smile:',kind:'emote'}]}, emotes:[{name:':smile:',text:'😀'}]})); return;}
    let body = ''; for await (const chunk of request) body += chunk;
    dockRequests.push({path:pathname, ...JSON.parse(body)});
    if (pathname === '/api/preferences') dockPreferences = JSON.parse(body);
    if (pathname === '/api/profile') {response.end(JSON.stringify({profile:dockMessages.find(m=>m.identity===JSON.parse(body).identity)?.profile,status:'loaded'})); return;}
    if (pathname === '/api/send-many') {
      const targets = JSON.parse(body).targets;
      response.end(JSON.stringify(targets.kick
        ? targets.twitch ? {ok:false,delivered:{twitch:true,youtube:false,kick:false}}
          : {ok:true,delivered:Object.fromEntries(Object.keys(targets).map(name=>[name,true]))}
        : {ok:false,delivered:{twitch:true,youtube:false}})); return;
    }
    response.end(JSON.stringify({ok:true})); return;
  }
  const file = pathname.startsWith('/assets/') ? resolve(dist, '.' + pathname) : join(dist, pathname === '/chat-dock' ? 'chat-dock.html' : 'overlay.html');
  if (!file.startsWith(dist + sep) || !existsSync(file)) {response.writeHead(404); response.end(); return;}
  response.setHeader('Content-Type', {'.js':'text/javascript', '.css':'text/css', '.html':'text/html'}[extname(file)] ?? 'application/octet-stream');
  response.end(readFileSync(file));
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
let browserSession;
let socket;
const pending = new Map();
let id = 0;
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
async function send(method, params = {}) {
  const requestId = ++id;
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {pending.delete(requestId); reject(new Error(`CDP timeout: ${method}`));}, 10000);
    pending.set(requestId, {resolve, reject, timer}); socket.send(JSON.stringify({id: requestId, method, params}));
  });
}
async function evaluate(expression) {
  const result = await send('Runtime.evaluate', {expression, awaitPromise: true, returnByValue: true});
  if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails));
  return result.result.value;
}
try {
  browserSession = await launchChromium();
  const port = browserSession.port;
  const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  socket = new WebSocket(targets.find(target => target.type === 'page').webSocketDebuggerUrl);
  await new Promise((resolve,reject) => {socket.addEventListener('open', resolve, {once:true}); socket.addEventListener('error', reject, {once:true});});
  const errors = [];
  socket.addEventListener('message', event => {
    const message = JSON.parse(event.data);
    if (message.id && pending.has(message.id)) {
      const handler = pending.get(message.id); pending.delete(message.id); clearTimeout(handler.timer);
      message.error ? handler.reject(new Error(JSON.stringify(message.error))) : handler.resolve(message.result);
    } else if (message.method === 'Fetch.requestPaused') {
      void send('Fetch.fulfillRequest', {requestId:message.params.requestId,
        responseCode:message.params.request.url.endsWith('/missing.png') ? 404 : 200,
        responseHeaders:[{name:'Content-Type',value:'image/png'}],
        body:message.params.request.url.endsWith('/missing.png') ? '' : 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGPYNfX/fwAHqQNOBH0anwAAAABJRU5ErkJggg=='}).catch(error => errors.push(String(error)));
    } else if (message.method === 'Runtime.exceptionThrown') errors.push(message.params.exceptionDetails);
    else if (message.method === 'Runtime.consoleAPICalled' && message.params.type === 'error') errors.push(message.params.args);
  });
  await send('Runtime.enable'); await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', {width:640,height:360,deviceScaleFactor:1,mobile:false});
  await send('Page.navigate', {url:`http://127.0.0.1:${server.address().port}/overlays/smoke?demo=1`});
  for (let attempt = 0; !(await evaluate('Boolean(window.showRunnerOverlayRuntime)')); attempt++) {
    if (attempt > 100) throw new Error('Built overlay did not initialize.'); await pause(100);
  }
  const fixture = JSON.parse(readFileSync(join(root, 'test/fixtures/visual-parity/resources.json'), 'utf8')).overlays['parity-overlay'];
  const config = {...fixture, size:{width:640,height:360}, widgets:[{...fixture.widgets[0],size:{width:400,height:80}},
    {id:'browser-shader',plugin:'overlays',widget:'shaderLayer',name:'Shader',visible:true,locked:false,
     position:{x:0,y:120},size:{width:320,height:180},config:{preset:'aurora'}}]};
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_setConfig', [${JSON.stringify(config)}])`);
  await pause(250);
  const proof = await evaluate(`(() => {
    const canvas = document.querySelector('.shader-layer__canvas');
    const gl = canvas?.getContext('webgl2') || canvas?.getContext('webgl');
    const label = document.querySelector('[data-widget-id="${fixture.widgets[0].id}"]');
    return {widgets:document.querySelectorAll('.overlay-widget').length, label:label?.innerText,
      canvasWidth:canvas?.width,canvasHeight:canvas?.height,webglReady: Boolean(gl && !gl.isContextLost()),
      renderer:gl?.getParameter(gl.RENDERER),
      shaderLinked:Boolean(window.showRunnerOverlayRuntime.instances.get('browser-shader')?.widget.renderer?.program)};
  })()`);
  if (proof.widgets !== 2 || !proof.label?.includes('LIVE') || !proof.webglReady || !proof.shaderLinked || !proof.canvasWidth || !proof.canvasHeight) {
    throw new Error(`DOM/WebGL rendering failed: ${JSON.stringify(proof)}`);
  }
  config.widgets[0].config.message = 'Browser update verified';
  config.widgets = [config.widgets[0]];
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_setConfig', [${JSON.stringify(config)}])`);
  if (!(await evaluate(`document.querySelectorAll('.overlay-widget').length === 1 && document.body.innerText.includes('Browser update verified') && !document.querySelector('canvas')`))) throw new Error('Widget update/removal failed.');
  config.widgets[0] = {...config.widgets[0],widget:'bar',config:{value:50,target:100}};
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_setConfig', [${JSON.stringify(config)}])`);
  if (!(await evaluate(`document.querySelectorAll('.overlay-widget').length === 1 && Boolean(document.querySelector('.outer-bar')) && !document.body.innerText.includes('Browser update verified')`))) throw new Error('Same-ID widget type replacement did not remount its renderer.');
  overlayChatRows = [
    {id:'chat-twitch',platform:'twitch',displayName:'<b>Viewer</b>',message:'<script>window.overlayChatXss=true</script>',badges:['subscriber']},
    {id:'chat-youtube',platform:'youtube',displayName:'YouTube Viewer',message:'Unified feed probe',badges:['member']},
  ];
  config.widgets = [{id:'browser-chat',plugin:'overlays',widget:'chatFeed',name:'Unified chat',visible:true,locked:false,
    position:{x:0,y:0},size:{width:640,height:300},config:{source:'unifiedChat',platform:'all',fadeTime:0,maxMessages:2,orientation:'vertical'}}];
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_setConfig', [${JSON.stringify(config)}])`);
  for (let attempt=0; !(await evaluate(`document.querySelectorAll('.chat-feed__message').length === 2`)); attempt++) {
    if(attempt>100) throw new Error('Unified Chat Feed did not load its configured snapshot.'); await pause(50);
  }
  if (await evaluate(`Boolean(window.overlayChatXss) || Boolean(document.querySelector('.chat-feed script, .chat-feed b'))`)) throw new Error('Overlay chat interpreted user HTML.');
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_broadcast', ['showrunner_chat_message', {id:'manual',displayName:'Manual',message:'Must not mix automation messages'}])`);
  if (await evaluate(`document.body.innerText.includes('Must not mix automation messages')`)) throw new Error('Unified mode mixed automation messages.');
  mkdirSync(join(root, '.tmp/overlay-browser'), {recursive:true});
  const chatFeedCapture = await send('Page.captureScreenshot', {format:'png'});
  writeFileSync(join(root, '.tmp/overlay-browser/unified-chat-feed.png'), Buffer.from(chatFeedCapture.data,'base64'));
  overlayChatRows = [overlayChatRows[1]];
  for (let attempt=0; !(await evaluate(`document.querySelectorAll('.chat-feed__message').length === 1 && document.body.innerText.includes('Unified feed probe')`)); attempt++) {
    if(attempt>100) throw new Error('Chat deletion did not replace the overlay snapshot.'); await pause(50);
  }
  overlayChatRows = [{...overlayChatRows[0],expiresAt:Date.now()+2500}];
  for (let attempt=0; !(await evaluate(`document.querySelectorAll('.chat-feed__message').length === 0`)); attempt++) {
    if(attempt>120) throw new Error('Chat message did not expire from the overlay.'); await pause(50);
  }
  overlayChatRows = [{id:'kick-overlay',platform:'kick',displayName:'Kick Viewer',message:'Kick overlay proof',badges:['moderator']}];
  for (let attempt=0; !(await evaluate(`document.querySelector('.chat-feed__message[data-platform="kick"]')?.textContent.includes('Kick overlay proof')`)); attempt++) {
    if(attempt>100) throw new Error('Kick chat did not render in the unified overlay.'); await pause(50);
  }
  if (!(await evaluate(`getComputedStyle(document.querySelector('.chat-feed__message[data-platform="kick"]')).borderLeftColor === 'rgb(83, 252, 24)'`))) throw new Error('Kick overlay color was not distinct.');
  const kickOverlayCapture = await send('Page.captureScreenshot', {format:'png'});
  writeFileSync(join(root, '.tmp/overlay-browser/unified-chat-kick.png'), Buffer.from(kickOverlayCapture.data,'base64'));
  config.widgets[0].config.source = 'automation';
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_setConfig', [${JSON.stringify(config)}])`);
  const readsAfterSourceChange = overlayChatReads;
  await pause(1200);
  if (overlayChatReads !== readsAfterSourceChange) throw new Error('Chat widget kept polling after source changed.');
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_broadcast', ['showrunner_chat_message', {id:'manual',displayName:'Manual',message:'Automation feed retained'}])`);
  config.widgets[0].config.showBadges = false;
  await evaluate(`window.showRunnerOverlayRuntime.handleRequest('overlays_setConfig', [${JSON.stringify(config)}])`);
  if (!(await evaluate(`document.body.innerText.includes('Automation feed retained')`))) throw new Error('Chat style update cleared automation history.');
  await evaluate('window.showRunnerOverlayRuntime.stop()');
  if (await evaluate(`document.querySelectorAll('.overlay-widget').length`)) throw new Error('Runtime stop leaked widget elements.');
  if (errors.length) throw new Error(`Browser exceptions: ${JSON.stringify(errors)}`);
  mkdirSync(join(root, '.tmp/overlay-browser'), {recursive:true});
  writeFileSync(join(root, '.tmp/overlay-browser/report.json'), JSON.stringify({...proof, updated:true, stopped:true},null,2));
  console.log('Browser DOM, WebGL, update, removal and shutdown passed:', JSON.stringify(proof));
  await send('Fetch.enable', {patterns:[{urlPattern:'https://static-cdn.jtvnw.net/*'}]});
  await send('Page.navigate', {url:`http://127.0.0.1:${server.address().port}/chat-dock#${dockToken}`});
  for (let attempt = 0; !(await evaluate('document.querySelectorAll("article").length === 2')); attempt++) {
    if (attempt > 100) throw new Error('Chat dock did not load shared history.'); await pause(100);
  }
  for (let attempt=0; !(await evaluate('document.querySelector("article img.emote")?.naturalWidth > 0 && document.querySelectorAll("article img.emote").length === 1')); attempt++) {
    if(attempt>100) throw new Error('Rich emote image or failed-image text fallback did not render: ' + await evaluate('JSON.stringify([...document.querySelectorAll("article img")].map(i=>({src:i.src,width:i.naturalWidth,complete:i.complete})))')); await pause(50);
  }
  if (await evaluate('Boolean(window.chatXss) || document.querySelector("article b") !== null')) throw new Error('Chat dock interpreted a message or user name as HTML.');
  if (!(await evaluate(`[...document.querySelectorAll('.role-badge')].some(badge => badge.textContent === '\\u{1F48E}')`))) throw new Error('Role badge without an image lost its symbol.');
  await evaluate(`document.querySelectorAll('article').forEach(row => { row.dataset.kept = 'yes' })`);
  await evaluate(`document.querySelector('#filter').value='twitch'; document.querySelector('#filter').dispatchEvent(new Event('change'))`);
  if (!(await evaluate('document.querySelectorAll("article").length === 1 && document.querySelector("article").textContent.includes("Twitch Viewer")'))) throw new Error('Chat dock platform filter failed.');
  await evaluate(`document.querySelector('#platform').value='youtube'; document.querySelector('#message').value='Browser dock message'; document.querySelector('#composer').requestSubmit()`);
  for (let attempt = 0; dockRequests.length !== 1; attempt++) {
    if (attempt > 100) throw new Error('Chat dock composer did not send.'); await pause(100);
  }
  if (dockRequests[0].platform !== 'youtube' || dockRequests[0].message !== 'Browser dock message') throw new Error('Chat dock sent to the wrong platform.');
  for (let attempt = 0; !(await evaluate('!document.querySelector("#composer button").disabled')); attempt++) {
    if (attempt > 100) throw new Error('Chat dock composer did not finish sending.'); await pause(100);
  }
  await evaluate(`document.querySelector('#message').value=':smi'; document.querySelector('#message').setSelectionRange(4,4); document.querySelector('#message').dispatchEvent(new Event('input')); document.querySelector('#emotes button').click()`);
  if (!(await evaluate(`document.querySelector('#message').value === '😀 '`))) throw new Error('Chat dock emote autocomplete failed.');
  await evaluate(`const menu=document.querySelector('article select'); menu.value='reply'; menu.dispatchEvent(new Event('change'))`);
  if (!(await evaluate(`document.querySelector('#platform').value === 'twitch' && document.querySelector('#message').value === '@Twitch Viewer '`))) throw new Error('Chat dock reply target failed.');
  await evaluate(`document.querySelector('#message').value='!h'; document.querySelector('#message').setSelectionRange(2,2); document.querySelector('#message').dispatchEvent(new Event('input'))`);
  if (!(await evaluate(`document.querySelectorAll('#emotes button').length === 2`))) throw new Error('Managed command aliases missing from dock menu.');
  await evaluate(`document.querySelector('#message').dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowDown',bubbles:true})); document.querySelector('#message').dispatchEvent(new KeyboardEvent('keydown',{key:'Tab',bubbles:true}))`);
  if (!(await evaluate(`document.querySelector('#message').value === '!hi '`))) throw new Error('Dock keyboard command completion failed.');
  await evaluate(`document.querySelector('#message').value='/pause'; document.querySelector('#composer').requestSubmit()`);
  await pause(50);
  dockMessages.push({identity:'twitch:channel:late',quickActions:[{id:'pinMessage',label:'Pin message'}],platform:'twitch',viewerId:'late',viewerName:'Late',message:'Incoming during pause',isOwner:false,deleted:false});
  await pause(1100);
  if (await evaluate(`document.querySelector('#messages').textContent.includes('Incoming during pause')`)) throw new Error('Paused dock rendered new arrivals.');
  if (!(await evaluate(`document.querySelector('article').dataset.kept === 'yes'`))) throw new Error('Chat dock rebuilt a message that did not change.');
  await evaluate(`document.querySelector('#message').value='/resume'; document.querySelector('#composer').requestSubmit()`);
  await pause(50);
  if (!(await evaluate(`document.querySelector('#messages').textContent.includes('Incoming during pause')`))) throw new Error('Resumed dock did not show arrivals.');
  if (dockRequests.length !== 1) throw new Error('Local slash actions leaked to provider send endpoint.');
  await evaluate(`document.querySelector('#preferences-toggle').click(); document.querySelector('#font-size').value='18'; document.querySelector('#newest-first').checked=true; document.querySelector('#save-preferences').click()`);
  for (let attempt=0; dockPreferences.fontSize !== 18; attempt++) { if(attempt>100) throw new Error('Dock preferences did not save.'); await pause(50); }
  await pause(1100);
  if (!(await evaluate(`document.querySelector('#messages').style.fontSize === '18px' && document.querySelector('article').textContent.includes('Incoming during pause')`))) throw new Error('Dock preferences did not sync font and history direction.');
  await evaluate(`document.querySelector('#global-actions button').click()`);
  for (let attempt=0; !dockRequests.some(r=>r.path==='/api/configured-action' && r.id==='global'); attempt++) { if(attempt>100) throw new Error('Global chat action failed.'); await pause(50); }
  await evaluate(`const actions=document.querySelector('article select'); actions.value='configured:message'; actions.dispatchEvent(new Event('change'))`);
  for (let attempt=0; !dockRequests.some(r=>r.id==='message'); attempt++) { if(attempt>100) throw new Error('Message chat action failed.'); await pause(50); }
  if (dockRequests.find(r=>r.id==='message').identity !== 'twitch:channel:late') throw new Error('Message action used wrong context.');
  await evaluate(`document.querySelector('#view').value='events'; document.querySelector('#view').dispatchEvent(new Event('change'))`);
  if (!(await evaluate(`document.querySelector('article').textContent.includes('Follower') && !document.querySelector('article b')`))) throw new Error('Public event feed failed HTML safety.');
  await evaluate(`document.querySelector('article button').click()`);
  for (let attempt=0; !dockRequests.some(r=>r.id==='event'); attempt++) { if(attempt>100) throw new Error('Event chat action failed.'); await pause(50); }
  if (dockRequests.find(r=>r.id==='event').eventId !== 'follow-1') throw new Error('Event action used wrong context.');
  await evaluate(`document.querySelector('#view').value='messages'; document.querySelector('#view').dispatchEvent(new Event('change')); window.confirm=()=>true; window.prompt=()=> 'Respect the rules'; const moderation=[...document.querySelectorAll('article select')].find(s=>s.querySelector('option[value="warnUser"]')); moderation.value='warnUser'; moderation.dispatchEvent(new Event('change'))`);
  for (let attempt=0; !dockRequests.some(r=>r.path==='/api/action' && r.action==='warnUser'); attempt++) {
    if(attempt>100) throw new Error('Native warning shortcut did not dispatch from the dock.'); await pause(50);
  }
  const warning = dockRequests.find(r=>r.path==='/api/action' && r.action==='warnUser');
  if (warning.reason !== 'Respect the rules' || warning.identity !== 'twitch:channel:1') throw new Error('Warning lost its target or required reason.');
  await evaluate(`const profileAction=[...document.querySelectorAll('article select')].find(s=>s.closest('article').textContent.includes('Twitch Viewer')); profileAction.value='profile'; profileAction.dispatchEvent(new Event('change'))`);
  for (let attempt=0; !(await evaluate(`document.querySelector('dialog')?.open && document.querySelector('dialog .profile-avatar')?.naturalWidth > 0 && document.querySelector('dialog .badge')?.naturalWidth > 0`)); attempt++) {
    if(attempt>100) throw new Error('Public profile avatar and badges did not render.'); await pause(50);
  }
  if (!(await evaluate(`document.querySelector('dialog').textContent.includes('twitch: same-id') && !document.querySelector('dialog script')`))) throw new Error('Profile identity or HTML safety failed.');
  const profileCapture = await send('Page.captureScreenshot', {format:'png'});
  writeFileSync(join(root, '.tmp/overlay-browser/chat-user-profile.png'), Buffer.from(profileCapture.data, 'base64'));
  await evaluate(`document.querySelector('dialog button').click()`);
  const previousSends = dockRequests.length;
  await evaluate(`document.querySelector('#platform').value='all'; document.querySelector('#account').value='bot'; document.querySelector('#message').value='Multi-platform probe'; document.querySelector('#composer').requestSubmit()`);
  for (let attempt=0; !(await evaluate(`!document.querySelector('#composer button').disabled && document.querySelector('#status').textContent.includes('youtube: failed')`)); attempt++) {
    if(attempt>100) throw new Error('Partial chat delivery did not preserve retry state.'); await pause(50);
  }
  if (JSON.stringify(dockRequests[previousSends]?.targets) !== JSON.stringify({twitch:'bot',youtube:'broadcaster'})) throw new Error('Multi-send lost sender accounts.');
  if (!(await evaluate(`document.querySelector('#message').value === 'Multi-platform probe' && document.querySelector('#platform').value === 'youtube'`))) throw new Error('Partial delivery cleared draft or retained successful destination.');
  await evaluate(`document.querySelector('#composer').requestSubmit()`);
  for (let attempt=0; !(await evaluate(`!document.querySelector('#composer button').disabled && document.querySelector('#message').value === ''`)); attempt++) {
    if(attempt>100) throw new Error('Failed-destination retry did not finish.'); await pause(50);
  }
  if (dockRequests[previousSends+1]?.platform !== 'youtube' || dockRequests[previousSends+1]?.account !== 'broadcaster') throw new Error('Retry repeated a successful platform or used the wrong account.');
  dockMessages.push({identity:'kick:7:3',platform:'kick',viewerId:'8',viewerName:'Kick Viewer',message:'Kick dock proof',quickActions:[{id:'timeout',label:'Timeout for 60 seconds'},{id:'unban',label:'Unban user'}],isOwner:false,deleted:false});
  await evaluate(`document.querySelector('#filter').value='kick'; document.querySelector('#filter').dispatchEvent(new Event('change')); document.querySelector('#platform').value='kick'; document.querySelector('#platform').dispatchEvent(new Event('change'))`);
  for (let attempt=0; !(await evaluate(`document.querySelector('article')?.textContent.includes('Kick dock proof')`)); attempt++) {
    if(attempt>100) throw new Error('Kick dock history/filter failed.'); await pause(50);
  }
  if (!(await evaluate(`!document.querySelector('#kick-account').hidden && document.querySelector('#account').hidden`))) throw new Error('Kick sender control used Twitch account.');
  const kickSends = dockRequests.length;
  await evaluate(`document.querySelector('#kick-account').value='bot'; document.querySelector('#message').value='Kick bot probe'; document.querySelector('#composer').requestSubmit()`);
  for (let attempt=0; !(await evaluate(`!document.querySelector('#composer button').disabled && document.querySelector('#message').value === ''`)); attempt++) {
    if(attempt>100) throw new Error('Kick bot send did not finish.'); await pause(50);
  }
  if (dockRequests[kickSends]?.platform !== 'kick' || dockRequests[kickSends]?.account !== 'bot') throw new Error('Kick bot send lost account selection.');
  const tripleSends = dockRequests.length;
  await evaluate(`document.querySelector('#platform').value='every'; document.querySelector('#platform').dispatchEvent(new Event('change')); document.querySelector('#message').value='Three platforms'; document.querySelector('#composer').requestSubmit()`);
  for (let attempt=0; !(await evaluate(`!document.querySelector('#composer button').disabled && document.querySelector('#platform').value === 'youtube+kick'`)); attempt++) {
    if(attempt>100) throw new Error('Three-platform send did not retain exactly two failed destinations.'); await pause(50);
  }
  if (JSON.stringify(Object.keys(dockRequests[tripleSends]?.targets ?? {})) !== JSON.stringify(['twitch','youtube','kick'])) throw new Error('Three-platform selection omitted a provider.');
  await evaluate(`document.querySelector('#composer').requestSubmit()`);
  for (let attempt=0; !(await evaluate(`!document.querySelector('#composer button').disabled && document.querySelector('#message').value === ''`)); attempt++) {
    if(attempt>100) throw new Error('Two failed destinations did not retry successfully.'); await pause(50);
  }
  if (JSON.stringify(dockRequests[tripleSends+1]?.targets) !== JSON.stringify({youtube:'broadcaster',kick:'bot'})) throw new Error('Retry repeated Twitch or lost the Kick bot.');
  await send('Emulation.setDeviceMetricsOverride', {width:360,height:760,deviceScaleFactor:1,mobile:false});
  if (!(await evaluate(`document.documentElement.scrollWidth <= innerWidth && document.querySelector('#message').getBoundingClientRect().width >= 150 && document.querySelector('#preferences-toggle').getBoundingClientRect().right <= innerWidth`))) throw new Error('Narrow dock composer overflows or collapses the message field.');
  const screenshot = await send('Page.captureScreenshot', {format:'png'});
  writeFileSync(join(root, '.tmp/overlay-browser/chat-dock.png'), Buffer.from(screenshot.data, 'base64'));
  if (errors.length) throw new Error(`Chat dock browser exceptions: ${JSON.stringify(errors)}`);
  console.log('Chat dock history, HTML safety, platform filter, composer, emote/command keyboard completion, local pause/resume and reply passed.');
} finally {
  socket?.close();
  for (const entry of pending.values()) clearTimeout(entry.timer);
  try { await browserSession?.close(); }
  finally { await new Promise(resolve => server.close(resolve)); }
}
