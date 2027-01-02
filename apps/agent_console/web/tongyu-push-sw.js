// 安装、离线与推送共用同一个 worker；业务 API 和带令牌附件永不进入 Cache Storage。
const SHELL_VERSION = 'development';
const SHELL_CACHE = 'tongyu-shell-' + SHELL_VERSION;
let shellPaths = null;
async function paths() {
  if (shellPaths) return shellPaths;
  const cache = await caches.open(SHELL_CACHE);
  const response = await cache.match('/console/pwa-assets.json');
  shellPaths = new Set(response ? (await response.json()).assets : []);
  return shellPaths;
}
self.addEventListener('install', event => event.waitUntil((async () => {
  // 源码里的 development 只给本机预览接推送。正式包会换成发布号，仍要清单完整才安装。
  if (SHELL_VERSION === 'development') {
    await self.skipWaiting();
    return;
  }
  const response = await fetch('/console/pwa-assets.json', {cache:'no-store'});
  if (!response.ok) throw new Error('离线资源清单下载失败');
  const manifest = await response.clone().json();
  if (manifest.version !== SHELL_VERSION) throw new Error('发布版本不一致');
  const cache = await caches.open(SHELL_CACHE);
  // 完整下载成功才完成安装，避免页面半更新、离线时缺少主脚本或字体。
  await cache.addAll(manifest.assets.map(url => new Request(url, {cache:'reload'})));
  await cache.put('/console/pwa-assets.json',response);
  // 已有旧 worker 时停在 waiting，登录页和工作台才能弹出更新。
  // 首次安装没有 active worker，直接接管，避免第一打开一直等用户点更新。
  if (!self.registration.active) await self.skipWaiting();
})()));
self.addEventListener('activate', event => event.waitUntil((async () => {
  for (const name of await caches.keys()) {
    if (name.startsWith('tongyu-shell-') && name !== SHELL_CACHE) await caches.delete(name);
  }
  await self.clients.claim();
})()));
const alertCache = 'tongyu-android-alert-preferences';
const prefKey = '/console/.android-alerts';
self.addEventListener('message', event => {
  if (event.data?.type === 'ANDROID_ALERT_PREFS') {
    const prefs = {sound:event.data.sound !== false, quietUntil:Number(event.data.quietUntil)||0};
    event.waitUntil(caches.open(alertCache).then(cache =>
      cache.put(prefKey,new Response(JSON.stringify(prefs)))).catch(()=>{}));
  }
  if (event.data?.type === 'ACTIVATE_QUIET') {
    // 电脑版刷新时只让新版本接管。不广播重载，已打开的页面继续用到用户自己刷新。
    event.waitUntil(self.skipWaiting());
  }
  if (event.data?.type === 'ACTIVATE_UPDATE') {
    event.waitUntil((async () => {
      // 先接管再让页面刷新。先刷新时，新页面起来这份更新还在 waiting，提示会再出现。
      await self.skipWaiting();
      const pages = await self.clients.matchAll({type: 'window', includeUncontrolled: true});
      for (const page of pages) {
        let path = '';
        try { path = new URL(page.url).pathname; } catch (_) { continue; }
        if (path.startsWith('/console/')) page.postMessage({type: 'PWA_FORCE_RELOAD'});
      }
    })());
  }
  if (event.data?.type === 'SHELL_STATUS' && event.ports[0]) {
    event.waitUntil(caches.open(SHELL_CACHE).then(cache=>cache.match('/console/pwa-assets.json')).then(async marker=>{const manifest=marker?await marker.json():null;event.ports[0].postMessage({ready:!!marker,version:SHELL_VERSION,release:manifest?.release||{}});}));
  }
});
self.addEventListener('fetch', event => {
  const request=event.request, url=new URL(request.url);
  if (request.method!=='GET' || url.origin!==self.location.origin || !url.pathname.startsWith('/console/') || url.pathname==='/console/mobile-call.html' || url.searchParams.has('token')) return;
  // 新壳安装时的预取带着 reload。旧 worker 若把这类请求回成自己的缓存，新壳会装进旧入口，刷新后页面仍是旧的。
  if (request.cache==='reload' || request.cache==='no-store') return;
  // canvaskit.wasm 约 6MB。经 worker 转发会失去流式编译，每次打开都要等整包下完再编译。
  if (url.pathname.startsWith('/console/canvaskit/')) return;
  event.respondWith((async () => {
    const cache=await caches.open(SHELL_CACHE);
    if (request.mode==='navigate') {
      // 工作台唯一入口是 Flutter index；使用 /console/ 避免 Go FileServer 对 /console/index.html 返回 301 触发 Chrome ERR_FAILED。
      const entryPath='/console/';
      // 导航网络优先：避免旧壳长期挡住 Flutter 登录入口。
      try {
        const fresh=await fetch(entryPath, {cache:'no-store'});
        if (fresh.ok) {
          const body=await fresh.arrayBuffer();
          const headers=new Headers(fresh.headers);
          const clean=new Response(body, {status:fresh.status,statusText:fresh.statusText,headers});
          cache.put(entryPath, clean.clone()).catch(()=>{});
          return clean;
        }
      } catch (_) {}
      const entry=await cache.match(entryPath) || await cache.match('/console/index.html');
      if (entry) return new Response(entry.body, {status:entry.status,statusText:entry.statusText,headers:entry.headers});
      return fetch(request);
    }
    const allowed=await paths();
    if (allowed.has(url.pathname+url.search)) {
      const saved=await cache.match(request);
      if (saved) return saved;
    }
    return fetch(request);
  })());
});
// 锁屏按发送者和正文展示。控制符和双向文字符先清掉，避免把通知方向改掉或截断。
function noticeText(value, limit, fallback) {
  const clean = String(value || '').replace(/[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]/g, ' ').replace(/\s+/g, ' ').trim();
  const chars = Array.from(clean);
  if (!chars.length) return fallback;
  if (chars.length <= limit) return clean;
  return chars.slice(0, limit).join('') + '…';
}
self.addEventListener('push', event => {
  let data={};
  try {data=event.data.json();}catch(_){}
  const unread = typeof data.unread === 'number' && data.unread > 0 ? data.unread : (typeof data.badge === 'number' && data.badge > 0 ? data.badge : null);
  try {
    if (unread != null) {
      const p = navigator.setAppBadge?.(unread);
      if (p && typeof p.catch === 'function') p.catch(()=>{});
    } else {
      const p = navigator.setAppBadge?.();
      if (p && typeof p.catch === 'function') p.catch(()=>{});
    }
  } catch (_) {}
  event.waitUntil((async()=>{
    const options={};
    if(/Android/i.test(self.navigator?.userAgent||'')){
      const prefs=await caches.open(alertCache).then(c=>c.match(prefKey))
        .then(r=>r?.json()).catch(()=>null);
      const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true});
      const visible=windows.some(w=>w.visibilityState==='visible' && w.focused &&
        new URL(w.url).pathname.startsWith('/console/'));
      if(visible || prefs?.sound===false || prefs?.quietUntil>Date.now()){
        options.silent=true;
      }else{
        options.vibrate=[160,80,160];
        options.renotify=true;
      }
    }
    return self.registration.showNotification(noticeText(data.title, 48, '客户'), {
    ...options,
    body:noticeText(data.body, 120, '发来一条消息'),
    icon:'/console/icons/Icon-192.png?v=20261227a', badge:'/console/icons/Icon-192.png?v=20261227a',
    tag:typeof data.tag==='string'?data.tag:'tongyu-message',
    data:{url:typeof data.url==='string'&&data.url.startsWith('/console/')?data.url:'/console/?surface=agent'}
    });
  })());
});
self.addEventListener('notificationclick', event => {
  event.notification.close();
  const destination=new URL(event.notification.data?.url||'/console/?surface=agent',self.location.origin);
  if(destination.origin!==self.location.origin||!destination.pathname.startsWith('/console/'))return;
  event.waitUntil(self.clients.matchAll({type:'window',includeUncontrolled:true}).then(async windows=>{
    const existing=windows.find(w=>new URL(w.url).pathname.startsWith('/console/'));
    const ticketId=destination.searchParams.get('ticket');
    const targetId=ticketId?('ticket:'+ticketId):destination.searchParams.get('conversation');
    if(existing){if(targetId){existing.postMessage({type:'OPEN_CONVERSATION',id:targetId});}return existing.focus();}
    return self.clients.openWindow(destination.href);
  }));
});
