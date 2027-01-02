// Run with node --test test/android_push_client.test.cjs
const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const source = fs.readFileSync(require.resolve('../web/push-client.js'), 'utf8');
const settle = () => new Promise(resolve => setImmediate(resolve));

function harness(failures = 1) {
  const window = new EventTarget(), document = new EventTarget();
  document.visibilityState = 'visible';
  const timers = new Map(), saves = [], notices = [];
  let subscription = null, calls = 0;
  window.Notification = {permission: 'granted'};
  window.isSecureContext = true;
  window.PushManager = class {};
  const registration = {
    active: {state:'activated'},
    async showNotification(title) { notices.push(title); },
    pushManager: {
      async getSubscription() { return subscription; },
      async subscribe(options) {
        assert.equal(options.applicationServerKey.length, 65);
        if (++calls <= failures) throw new DOMException('Registration failed - push service error', 'AbortError');
        subscription = {
          endpoint: 'https://fcm.googleapis.com/test',
          toJSON() { return {endpoint:this.endpoint, keys:{}}; },
          async unsubscribe() { subscription = null; return true; },
        };
        return subscription;
      }
    }
  };
  const navigator = {userAgent:'Android Chrome', onLine:true, serviceWorker:{
    getRegistration: async () => registration, ready:Promise.resolve(registration)
  }};
  const localStorage = {getItem:()=>null};
  const api = 'https://example.test';
  vm.runInNewContext(source, {
    window, document, navigator, URL, Uint8Array, atob, AbortSignal, Event,
    Notification:window.Notification, location:new URL(api+'/console/'),
    localStorage,
    setTimeout(fn,ms) { timers.set(fn,ms);return fn; },
    clearTimeout(fn) { timers.delete(fn); },
    async fetch(url,options) {
      if (url.endsWith('/key')) return {ok:true,json:async()=>({publicKey:Buffer.from([4,...Array(64).fill(1)]).toString('base64url')})};
      if (options.method==='PUT') saves.push(options.headers.Authorization);
      return {ok:true,json:async()=>({status:'OK'})};
    }
  });
  return {window,localStorage,document,timers,saves,notices,registration,calls:()=>calls,
    prepare:(token='a')=>window.tongyuPreparePush(api,token),
    enable:()=>window.tongyuEnablePush(api,'a'),
    disable:()=>window.tongyuDisablePush(api,'a'),
    state:()=>window.tongyuPushStatus().stage,
    online:()=>window.dispatchEvent(new Event('online'))};
}

test('Android 注册失败时保留在线提醒，恢复网络只保存一次', async () => {
  const h=harness();
  await h.prepare();
  assert.equal(h.calls(),0);
  const first=h.enable();
  assert.equal(h.prepare(),first);
  assert.equal(h.enable(),first);
  await assert.rejects(first,/自动重试/);
  h.window.tongyuShowDeskNotice('来信','test','tongyu-test','id');
  await settle();
  assert.deepEqual(h.notices,['来信']);
  let recovered=0;
  h.window.addEventListener('tongyu-push-recovered',()=>recovered++);
  h.online();h.online();await settle();
  assert.deepEqual(h.saves,['Bearer a']);
  assert.equal(recovered,1);
  assert.equal(h.state(),'enabled');
  assert.equal(h.timers.size,0);
});

test('切换账号、退出或关闭通知后不再重试', async () => {
  for (const mode of ['switch','clear','disable']) {
    const h=harness();
    await h.prepare();await assert.rejects(h.enable());
    if (mode==='switch') await h.prepare('b');
    if (mode==='clear') await h.window.tongyuClearPush();
    if (mode==='disable') await h.disable();
    h.online();await settle();
    assert.equal(h.calls(),1);
    assert.deepEqual(h.saves,[]);
    assert.equal(h.timers.size,0);
  }
});

test('后台不打扰，回到前台继续有限次数的重试', async () => {
  const h=harness(10);
  await h.prepare();await assert.rejects(h.enable());
  h.document.visibilityState='hidden';h.online();await settle();
  assert.equal(h.calls(),1);
  h.document.visibilityState='visible';
  h.document.dispatchEvent(new Event('visibilitychange'));await settle();
  for (let i=0;i<5;i++) {h.online();await settle();}
  assert.equal(h.calls(),4);
  assert.equal(h.timers.size,0);
  assert.equal(h.state(),'error');
});

test('已撤销系统权限时不重新请求授权', async () => {
  const h=harness();
  await h.prepare();await assert.rejects(h.enable());
  h.window.Notification.permission='default';
  h.online();await settle();
  assert.equal(h.calls(),1);
  assert.equal(h.timers.size,0);
});

test('旧账号迟到的订阅结果不能绑定到新账号', async () => {
  const h=harness();
  await h.prepare();
  let done;
  h.registration.pushManager.subscribe=()=>new Promise(resolve=>{done=resolve;});
  const pending=h.enable();
  assert.ok([...h.timers.values()].includes(45000));
  await h.prepare('b');
  done({toJSON:()=>({endpoint:'late',keys:{}})});
  await assert.rejects(pending,/账号已切换/);
  assert.deepEqual(h.saves,[]);
  assert.equal(h.state(),'ready');
});

test('明确关闭提醒后，站点残留订阅不会被自动重新绑定', async () => {
  const h=harness(0);
  await h.prepare();await h.enable();
  h.localStorage.getItem=()=>'off';
  await h.prepare();
  assert.equal(h.state(),'ready');
  assert.deepEqual(h.saves,['Bearer a']);
});
