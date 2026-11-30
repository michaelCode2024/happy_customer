/* 手机和电脑都在新版本下载完成后提示立即更新，不能选稍后。 */
(function(){
  let installEvent=null, registration=null, failure='', updating=false, reloading=false, shellReady=false, waitingVersion='', waitingRelease={};
  const ios=()=>/iPad|iPhone|iPod/.test(navigator.userAgent)||(navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1);
  const desktop=()=>!ios()&&!/Android/i.test(navigator.userAgent);
  const embedded=()=>/MicroMessenger|QQ\/|FBAN|FBAV|Instagram|Line\//i.test(navigator.userAgent);
  const installed=()=>matchMedia('(display-mode: standalone)').matches||matchMedia('(display-mode: fullscreen)').matches||navigator.standalone===true;
  const installChanged=()=>window.dispatchEvent(new CustomEvent('tongyu:installchange'));
  // iOS 26 主屏幕：启动瞬间采样贴边实色；冷启动采样条先压在启动遮罩上，首帧后再降回画布下。
  let chromeReady=false;
  function placeSafariTints(){
    if(!ios())return;
    const standalone=installed();
    if(standalone)document.documentElement.classList.add('tongyu-ios-standalone');
    else document.documentElement.classList.remove('tongyu-ios-standalone');
    const topTint=document.getElementById('safari-top-tint');
    const bottomTint=document.getElementById('safari-bottom-tint');
    const z=standalone&&!chromeReady?'100000':'0';
    if(topTint){
      topTint.style.display=standalone?'none':'none';
      topTint.style.height='0px';
      topTint.style.zIndex='0';
      if(!topTint.style.backgroundColor)topTint.style.backgroundColor='#ffffff';
    }
    if(bottomTint){
      // Home 条要跟 tab 栏同色：有栏时采样条铺满安全区并压在画布上。
      // 独立模式不能整段藏起来，否则系统会采到脚手架底色并锁住。
      const raw=readSafeBottom();
      if(standalone&&raw>=8)lockedBottomInset=raw;
      const vv=window.visualViewport;
      const keyboard=vv?Math.max(0,window.innerHeight-vv.height-(vv.offsetTop||0)):0;
      const inset=lockedBottomInset>=8?lockedBottomInset:(raw>=8?raw:12);
      // 有贴底栏时铺满 Home 条，颜色由栏同步；没有栏时只留采样高度，避免整条盖住页面底色。
      let height=0;
      if(standalone&&keyboard<80){
        height=window.tongyuHasBottomBar?Math.min(40,inset):12;
      }
      bottomTint.style.display=height>0?'block':'none';
      bottomTint.style.height=height+'px';
      bottomTint.style.zIndex=standalone?'100000':'0';
      if(!bottomTint.style.backgroundColor)bottomTint.style.backgroundColor='#ffffff';
    }
  }
  let lockedBottomInset=0;
  function readSafeBottom(){
    if(!document.body)return 0;
    let probe=document.getElementById('tongyu-safe-bottom-probe');
    if(!probe){
      probe=document.createElement('div');
      probe.id='tongyu-safe-bottom-probe';
      probe.setAttribute('aria-hidden','true');
      probe.style.cssText='position:fixed;visibility:hidden;pointer-events:none;padding-bottom:env(safe-area-inset-bottom,0px)';
      document.body.appendChild(probe);
    }
    return parseFloat(getComputedStyle(probe).paddingBottom)||0;
  }
  window.tongyuPlaceSafariTints=placeSafariTints;
  if(ios())placeSafariTints();
  window.addEventListener('flutter-first-frame',()=>{chromeReady=true;placeSafariTints();},{once:true});
  window.addEventListener('resize',placeSafariTints);
  window.addEventListener('orientationchange',placeSafariTints);
  window.visualViewport?.addEventListener('resize',placeSafariTints);
  window.addEventListener('beforeinstallprompt',event=>{event.preventDefault();installEvent=event;installChanged();});
  window.addEventListener('appinstalled',()=>{installEvent=null;installChanged();});
  const ready= async()=>{
    if(!isSecureContext||!('serviceWorker' in navigator))throw new Error('当前浏览器不支持 PWA，请使用 HTTPS 和支持的浏览器');
    const path=location.pathname||'/';
    const scope=(path==='/console'||path.startsWith('/console/'))?'/console/':new URL('.',location.href).pathname;
    const workerScope=scope.endsWith('/')?scope:scope+'/';
    const existing=await navigator.serviceWorker.getRegistration(workerScope);
    try { registration=await navigator.serviceWorker.register(workerScope+'tongyu-push-sw.js',{scope:workerScope,updateViaCache:'none'}); }
    catch(error) { if(!existing)throw error; registration=existing; }
    registration.addEventListener('updatefound',()=>{
      const worker=registration.installing;
      worker?.addEventListener('statechange',()=>{
        if(worker.state==='redundant')failure='离线资源准备失败，请联网后重试';
      });
    });
    if(navigator.onLine) registration.update().catch(()=>{});
    return registration;
  };
  window.tongyuPwaReady=ready();
  window.tongyuPwaReady.catch(error=>{failure=error.message;});
  const promptedVersions=new Set();
  function checkWaiting(){
    if(!registration?.waiting){waitingVersion='';waitingRelease={};return;}
    const channel=new MessageChannel();
    channel.port1.onmessage=event=>{waitingVersion=event.data?.version||'';waitingRelease=event.data?.release||{};channel.port1.close();};
    registration.waiting.postMessage({type:'SHELL_STATUS'},[channel.port2]);
    setTimeout(()=>channel.port1.close(),2000);
  }
  async function checkShell(){
    checkWaiting();
    const controller=navigator.serviceWorker?.controller;
    if(!controller){shellReady=false;return;}
    const channel=new MessageChannel();
    channel.port1.onmessage=event=>{shellReady=event.data?.ready===true;channel.port1.close();};
    controller.postMessage({type:'SHELL_STATUS'},[channel.port2]);
    setTimeout(()=>channel.port1.close(),2000);
  }
  setInterval(checkShell,3000);checkShell();
  function reloadForUpdate(){
    if(reloading)return;
    reloading=true;
    location.reload();
  }
  navigator.serviceWorker?.addEventListener('controllerchange',()=>{if(updating)reloadForUpdate();});
  navigator.serviceWorker?.addEventListener('message',event=>{
    if(event.data?.type==='PWA_FORCE_RELOAD'){updating=true;reloadForUpdate();}
  });
  window.tongyuPwaStatus=()=>JSON.stringify({supported:!!navigator.serviceWorker&&isSecureContext,offline:!navigator.onLine,
    installed:installed(),canInstall:!!installEvent,ready:shellReady,
    update:!!registration?.waiting,updateVersion:waitingVersion,updateRelease:waitingRelease,error:failure,ios:ios(),desktop:desktop(),embedded:embedded(),android:/Android/i.test(navigator.userAgent)});
  window.tongyuPwaAction=async action=>{
    if(action==='holdUpdate'){updating=true;return '';}
    if(action==='releaseUpdate'){if(!reloading)updating=false;return '';}
    if(action==='claimUpdatePrompt'){
      // 工作台每 2 秒领一次。同一份已下载的壳只弹一次，否则对话框关掉就会马上再开。
      if(updating||reloading||!registration?.waiting)return '';
      const version=waitingVersion;
      if(!version)return '';
      if(promptedVersions.has(version))return '';
      const key='tongyu.update.prompt.'+version;
      try{
        if(sessionStorage.getItem(key)){promptedVersions.add(version);return '';}
        sessionStorage.setItem(key,'1');
      }catch(e){}
      promptedVersions.add(version);
      return 'show';
    }
    if(action==='consumeInstallRequest'){
      const url=new URL(location.href);url.searchParams.delete('install');history.replaceState(history.state,'',url);return '';
    }
    if(action==='install'){
      if(installed())return '已作为应用打开';
      if(installEvent){const event=installEvent;installEvent=null;try{await event.prompt();const choice=await event.userChoice;return choice.outcome==='accepted'?'请完成浏览器的安装确认，然后从桌面图标打开KeenChat':'已取消安装，可稍后在个人设置中重新安装';}finally{installChanged();}}
      return /iPad|iPhone|iPod/.test(navigator.userAgent)||(navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1)?'请在 Safari 中点「分享 → 添加到主屏幕」，如有「作为 Web App 打开」请保持开启':'请使用浏览器菜单中的「安装KeenChat」或「安装应用」；首次访问请等待离线资源准备完成';
    }
    if(action==='checkUpdate'){
      const reg=await window.tongyuPwaReady;await reg.update();
      if(desktop())return reg.waiting?'新版本已下载，点击「立即更新」':reg.installing?'正在下载新版本，完成后会显示更新提示':'当前没有可用更新';
      return reg.waiting?'新版本已下载，点击「更新应用」':reg.installing?'正在下载新版本，完成后会显示更新提示':'当前没有可用更新';
    }
    if(action==='update'){
      const reg=await window.tongyuPwaReady;
      if(reg.waiting){updating=true;reg.waiting.postMessage({type:'ACTIVATE_UPDATE'});return '正在更新…';}
      await reg.update();return '已检查更新；有新版本时会显示更新入口';
    }
    if(action==='retry'){failure='';if(!registration)registration=await ready();await registration.update();return '已重新检查离线资源与更新';}
    if(action==='persist'){
      if(!navigator.storage?.persist)return '当前浏览器不提供持久存储申请；系统仍可能清理本机缓存';
      return await navigator.storage.persist()?'已获准保留本机数据':'浏览器未授予持久存储；系统仍可能清理缓存';
    }
    return '';
  };
  window.tongyuSetBadge=count=>{try{if(count>0){const p=navigator.setAppBadge?.(count);if(p&&typeof p.catch==='function')p.catch(()=>{});}else{const p=navigator.clearAppBadge?.();if(p&&typeof p.catch==='function')p.catch(()=>{});}}catch(_){}};
  window.addEventListener('online',()=>registration?.update().catch(()=>{}));
  setInterval(()=>{if(document.visibilityState==='visible'&&navigator.onLine)registration?.update().catch(()=>{});},2*60*1000);
  document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible'&&navigator.onLine)registration?.update().catch(()=>{});});
})();
