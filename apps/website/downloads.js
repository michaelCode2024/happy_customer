(function () {
  'use strict';

  var ARROW_ICON_SVG =
    '<span class="ks-arr-solid ks-arr-ext"><svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17 17 7M9 7h8v8"/></svg></span>';
  var DOWNLOAD_ICON_SVG =
    '<span class="ks-arr-solid ks-arr-dl"><svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v11m0 0-4-4m4 4 4-4M5 19h14"/></svg></span>';

  var DOWNLOADS_COPY = {
    en: {
      docTitle: 'Client Downloads · KeenChat AI Support',
      skip: 'Skip to content',
      heroEyebrow: 'KEENCHAT CLIENT · MOBILE AGENT WORKBENCH',
      heroTitle: 'Support on the go,<br><span class="ks-text-gradient">every message answered</span>.',
      heroLead: 'Carry your AI support workbench in your pocket. View visitor chats, draft AI-assisted replies, and stay online with your team.',
      pt1: 'Live Visitor Chats',
      pt2: 'AI Reply Copilot',
      pt3: 'Multi-Device Sync',
      heroCta1: 'Choose Your Device',
      heroCta2: 'Open Web Console',
      scanBrand: 'KeenChat <span>AI Support</span>',
      scanTitle: 'Scan with phone to start',
      scanDesc: 'Scan QR with your camera<br>Android 1-tap install · iOS Add to Home Screen',
      platEyebrow: 'OFFICIAL CLIENTS & PLUGINS',
      platTitle: 'Pick the client that fits your workflow.',
      platPill: 'Already have an account? Install and sign in',
      deskTitle: 'Desktop Workbench',
      deskSub: 'Windows · macOS · Linux standalone app',
      deskTag: 'Desktop',
      deskDesc: 'Install as a standalone desktop window in Chrome or Edge with Ctrl+V screenshot paste, desktop push alerts, and 7-day offline draft caching.',
      deskMeta: 'Zero Installer · Auto-Update',
      deskBtn: 'Launch / Install Desktop App',
      deskHint: 'Open in Chrome or Edge and click the Install icon in the address bar to pin KeenChat to your taskbar or Dock.',
      deskDet1Sum: 'What desktop capabilities are included?',
      deskDet1Body: 'Runs in a dedicated chromeless window with clipboard screenshot paste (Ctrl+V / Cmd+V), system sound/push notifications, and multi-tenant workspace switching.',
      andMetaMode: 'Instant Web App',
      andTitle: 'Android Client',
      andSub: 'Install once, reply anywhere',
      andTag: 'Android',
      andDesc: 'Download or add the KeenChat mobile workbench, sign in with your workspace account or Google, and assist customers on mobile.',
      andDet1Sum: 'Installation & Push Alerts',
      andDet1Body: 'After installing or adding to home screen, sign in and enable background alerts in the notification center to receive live visitor messages.',
      andDet2Sum: 'Package Verification',
      iosTitle: 'iPhone / iPad',
      iosSub: 'Add to Home Screen for 1-tap launch',
      iosTag: 'iOS',
      iosDesc: 'No App Store download needed. Open KeenChat in Safari and add it to your Home Screen to use like a native app.',
      iosUrlLabel: 'KeenChat Console URL',
      copy: 'Copy',
      copied: 'Copied',
      longPressCopy: 'Hold to copy',
      iosOpen: 'Open KeenChat & Add to Home Screen',
      iosHint: 'Copy and paste into Safari; if using an in-app browser, open in Safari first.',
      iosStep1: 'Open the console URL above in Safari',
      iosStep2: 'Tap Share <svg class="share-symbol" viewBox="0 0 24 24" fill="none" aria-label="Share"><path d="M12 15V3m-4 4 4-4 4 4M7 10H4v11h16V10h-3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>, then choose "Add to Home Screen"',
      iosStep3: 'Tap "Add" and launch KeenChat from your home screen',
      iosDet1Sum: 'Do I need the App Store?',
      iosDet1Body: 'No. Simply follow the steps above to add it to your Home Screen—no provisioning profile needed.',
      iosDet2Sum: 'How do updates work?',
      iosDet2Body: 'No need to re-add the icon. KeenChat checks for updates automatically when opened online.',
      wpTitle: 'WordPress / WooCommerce Plugin',
      wpSub: 'v1.1.1 · 1-click site integration',
      wpTag: 'Plugin',
      wpDesc: 'Connect directly to a Telegram Bot for free bilingual chat, or enter your KeenChat Cloud Inbox Key for AI knowledge base & agent handoff.',
      wpBtn: 'Download WordPress Plugin (v1.1.1 .zip)',
      wpNote: 'Upload and activate the ZIP in WordPress Admin · Plugins · Add New · Upload Plugin.',
      wpDetSum: '3-Step Setup',
      wpDetBody: '1. Upload and activate the ZIP plugin; 2. Go to Settings · KeenChat, choose KeenChat Cloud (default https://chat.kitspry.com), and paste your Inbox Key; 3. Save to show the live chat widget.',
      guideTitle: 'Add on iPhone in 3 visual steps',
      guideLead: 'Copy or open the console URL above in Safari, then follow the steps below.',
      guideCap1: '<b>1</b>Tap the Share button at the bottom or top',
      guideCap2: '<b>2</b>Scroll up and tap "Add to Home Screen"',
      guideCap3: '<b>3</b>Tap "Add" in the top right to finish',
      guideNote: 'Safari visual guide: menu placement may vary slightly by iOS version. After adding, open KeenChat from your Home Screen and sign in.',
      mockBadge: 'Agent Workspace',
      mockLoginTitle: 'Sign in to Console',
      mockLoginSub: 'Welcome back. Sign in to assist your customers.',
      mockSlug: 'Workspace Slug',
      mockUser: 'Email / Username',
      mockPass: 'Password',
      mockSignIn: 'Sign In',
      mockOr: 'Other sign-in methods',
      mockTipShare: 'Tap Share',
      mockAppTitle: 'KeenChat AI Support',
      mockMenuCopy: 'Copy',
      mockMenuBookmark: 'Add Bookmark',
      mockMenuFav: 'Add to Favorites',
      mockMenuAddHome: 'Add to Home Screen',
      mockMenuEdit: 'Edit Actions…',
      mockTipScroll: 'Scroll and tap "Add to Home Screen"',
      mockCancel: 'Cancel',
      mockConfirmTitle: 'Add to Home Screen',
      mockAdd: 'Add',
      mockWebApp: 'Open as Web App',
      mockSwitchNote: 'Keep this toggle enabled if shown.',
      mockTipAdd: 'Tap "Add" in the top right',
      offTitle: 'Keep drafting offline, send once back online.',
      offSub: 'Sign in online before first offline use.',
      off1Sum: 'What works offline?',
      off1Body: 'Open the console to view recently opened text threads and edit local text drafts. Snapshots stay up to 24h and drafts up to 7 days.',
      off2Sum: 'What happens when reconnected?',
      off2Body: 'The app syncs the latest threads. Drafts remain for your confirmation and are never sent automatically.',
      off3Sum: 'How are data and updates managed?',
      off3Body: 'Cache is isolated by workspace and account and cleared on sign-out. Save drafts before applying new app updates.',
      hlpTitle: 'Ready? Turn on message alerts.',
      hlpSub: 'Check these quick settings after installation.',
      hlp1Sum: 'How to enable sound alerts?',
      hlp1Body: 'Click the speaker icon in the console, pick a voice/chime option, and click "Test Sound".',
      hlp2Sum: 'Where to view unread notifications?',
      hlp2Body: 'Click the bell icon to open the Notification Center, jump to threads, or mark all as read.',
      hlp3Sum: 'Not receiving background push?',
      hlp3Body: 'Ensure you are signed in with background alerts enabled and OS/browser notifications allowed (iOS 16.4+ required when launched from Home Screen).',
      webLead: 'On a desktop computer? No download needed—start in your browser.',
      webCta: 'Open Web Console',
      pwaBtn: 'Open Web / Add to Home Screen',
      pwaInfo: 'No APK needed—open in Chrome / Edge to install to your home screen with native-like alerts',
      pwaStatus: '<a href="/console/?surface=agent">Open Web Console now</a>',
      apkBtn: 'Download Android APK',
      apkVersionPrefix: 'Version ',
      apkUpdatedPrefix: ' · Updated ',
      dialogTitle: 'How to use KeenChat on iPhone?',
      dialogIntroEmbedded: 'You are in an in-app browser. Copy the URL below and open it in Safari to add.',
      dialogIntroSafari: 'Open the console URL in iPhone Safari, then add it to your Home Screen.',
      dialogSteps: [
        'Open the console URL above in Safari.',
        'Tap Share (square with upward arrow) and choose "Add to Home Screen".',
        'Keep "Open as Web App" enabled if shown, then tap "Add".',
        'Launch the KeenChat icon from your Home Screen and sign in.'
      ],
      dialogNote: 'Already added? Just open KeenChat from your Home Screen.',
      dialogOpen: 'Open KeenChat Console',
      dialogClose: 'Got it'
    },
    zh: {
      docTitle: '客户端下载 · KeenChat AI 客服',
      skip: '跳转到正文',
      heroEyebrow: 'KEENCHAT CLIENT · 移动坐席工作台',
      heroTitle: '服务随行，<br><span class="ks-text-gradient">每一条消息都有回应</span>。',
      heroLead: '把智能客服工作台放进口袋，随时查看客户消息、协同 AI 辅助回复，与团队保持实时在线。',
      pt1: '实时客户消息',
      pt2: 'AI 接待辅助',
      pt3: '多端无缝协同',
      heroCta1: '选择你的设备',
      heroCta2: '直接打开网页版',
      scanBrand: 'KeenChat <span>AI 客服</span>',
      scanTitle: '手机扫一扫，立即开始',
      scanDesc: '使用手机相机扫描二维码<br>安卓一键安装 · 苹果添加到主屏幕',
      platEyebrow: 'OFFICIAL CLIENTS & PLUGINS',
      platTitle: '按你的工作终端，选择最顺手的安装方式。',
      platPill: '已有企业账号？安装后直接登录',
      deskTitle: '电脑桌面端工作台',
      deskSub: 'Windows · macOS · Linux 独立应用窗口',
      deskTag: '桌面端',
      deskDesc: '通过 Chrome / Edge 一键安装为桌面独立应用，支持快捷键 Ctrl+V 直接粘贴截图、桌面消息弹窗与离线 7 天草稿缓存，联网自动热更新。',
      deskMeta: '免安装包 · 自动更新',
      deskBtn: '启动 / 安装桌面应用',
      deskHint: '在 Chrome / Edge 打开工作台后，点地址栏右侧「安装」图标即可固定到任务栏或程序坞。',
      deskDet1Sum: '桌面端支持哪些快捷能力？',
      deskDet1Body: '支持无浏览器地址栏的独立窗口运行、截图后直接 Ctrl+V / Cmd+V 发送图片、系统声音与桌面通知播报，以及多租户坐席切换。',
      andMetaMode: 'Web App 即时安装',
      andTitle: 'Android 客户端',
      andSub: '安装即用，随时接上服务',
      andTag: '安卓',
      andDesc: '下载或直接添加 KeenChat 移动工作台，使用企业账号或 Google 登录，在手机上随时接待与跟进客户。',
      andDet1Sum: '安装与消息提醒',
      andDet1Body: '安装或添加到桌面后，登录工作台并在消息中心开启后台提醒与系统通知，值班期间即可实时收到访客消息。',
      andDet2Sum: '安装包安全校验',
      iosTitle: 'iPhone / iPad 使用',
      iosSub: '添加到主屏幕，下次一点就开',
      iosTag: '苹果',
      iosDesc: '无需下载安装包。用 Safari 打开 KeenChat，添加到主屏幕后，就能像原生 App 一样使用。',
      iosUrlLabel: 'KeenChat 工作台地址',
      copy: '复制',
      copied: '已复制',
      longPressCopy: '长按复制',
      iosOpen: '打开 KeenChat，添加到主屏幕',
      iosHint: '复制后可粘贴到 Safari；微信等内置浏览器请先用 Safari 打开。',
      iosStep1: '在 Safari 打开上方工作台地址',
      iosStep2: '点分享 <svg class="share-symbol" viewBox="0 0 24 24" fill="none" aria-label="方框向上箭头"><path d="M12 15V3m-4 4 4-4 4 4M7 10H4v11h16V10h-3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>，选择「添加到主屏幕」',
      iosStep3: '点「添加」，以后从桌面打开 KeenChat',
      iosDet1Sum: '需要去 App Store 下载吗？',
      iosDet1Body: '不用。按上面的步骤添加到主屏幕即可，也不需要安装描述文件。',
      iosDet2Sum: '以后怎么更新？',
      iosDet2Body: '不用重新添加图标。联网打开 KeenChat 会自动检查更新，有新版本时按提示更新即可。',
      wpTitle: 'WordPress / WooCommerce 插件',
      wpSub: 'v1.1.1 · 独立站一键装机接待',
      wpTag: '插件',
      wpDesc: '支持直连 Telegram Bot 免费双语接待，或填入 KeenChat 云工作台 Inbox Key 启用 AI 知识库与坐席协同。',
      wpBtn: '下载 WordPress 插件包 (v1.1.1 .zip)',
      wpNote: 'WordPress 后台「插件 · 安装插件 · 上传插件」上传压缩包并启用。',
      wpDetSum: '3 步接入方法',
      wpDetBody: '1. 上传启用 ZIP 插件包；2. 进入「设置 · KeenChat」选择 KeenChat Cloud（默认 https://chat.kitspry.com）并填入 Inbox Key；3. 保存后前台立即出现客服挂件。',
      guideTitle: '苹果手机，跟着图示三步添加',
      guideLead: '先复制或打开上方工作台地址，用 Safari 打开后，再按下面的步骤操作。',
      guideCap1: '<b>1</b>点击底部或顶部分享按钮',
      guideCap2: '<b>2</b>向上滑动选择「添加到主屏幕」',
      guideCap3: '<b>3</b>点击右上角「添加」完成安装',
      guideNote: 'Safari 操作指引：不同 iOS 版本的菜单位置可能略有差异。添加完成后，从桌面的「KeenChat」图标直接打开并登录。',
      mockBadge: '坐席工作台',
      mockLoginTitle: '登录工作台',
      mockLoginSub: '欢迎回来，登录后继续接待你的客户。',
      mockSlug: '企业标识',
      mockUser: '用户名',
      mockPass: '密码',
      mockSignIn: '登录',
      mockOr: '其他登录方式',
      mockTipShare: '点这里分享',
      mockAppTitle: 'KeenChat AI 客服',
      mockMenuCopy: '拷贝',
      mockMenuBookmark: '添加书签',
      mockMenuFav: '添加到个人收藏',
      mockMenuAddHome: '添加到主屏幕',
      mockMenuEdit: '编辑操作…',
      mockTipScroll: '向上滑动菜单，选择「添加到主屏幕」',
      mockCancel: '取消',
      mockConfirmTitle: '添加到主屏幕',
      mockAdd: '添加',
      mockWebApp: '作为 Web App 打开',
      mockSwitchNote: '如有此开关，请保持开启。',
      mockTipAdd: '点击右上角「添加」完成安装',
      offTitle: '断网也能继续整理，联网后再确认发送。',
      offSub: '首次使用请先联网登录。',
      off1Sum: '离线能做什么？',
      off1Body: '打开工作台，查看本账号最近查看过的会话文字，继续编辑并保存文字草稿。会话快照最多保留 24 小时，本机草稿最多保留 7 天，并有本机容量限制；没有缓存的会话和附件需要联网。',
      off2Sum: '恢复网络后会怎样？',
      off2Body: '应用重新同步最新会话。草稿保留供你确认，不会自动发送给客户。首次登录、消息发送、AI、附件上传、群聊及管理操作仍需联网。',
      off3Sum: '数据与版本如何管理？',
      off3Body: '缓存按企业和账号隔离，退出时清理本账号离线数据。可在“安装与离线”中清理缓存或申请保留本机数据；新版本就绪后，先保存草稿再点击更新。系统清理存储后需重新联网准备。',
      hlpTitle: '准备好了？别忘了开启消息提醒。',
      hlpSub: '完成安装后，再检查这几个小设置。',
      hlp1Sum: '如何开启声音提醒？',
      hlp1Body: '点击工作台喇叭，选择“语音：播报发送者名称”，再点击“测试提示音”。首次使用请先点击页面开启声音。',
      hlp2Sum: '在哪里查看未读消息？',
      hlp2Body: '点击铃铛打开消息中心，查看未读通知；点击通知进入对应会话，也可一键标记全部已读。',
      hlp3Sum: '收不到后台通知怎么办？',
      hlp3Body: '先确认已登录并开启后台提醒，再检查系统通知、网络与免打扰设置。在消息中心开启后台提醒并允许通知；苹果需 iOS / iPadOS 16.4 及以上，并从主屏幕图标打开。断网不能接收新消息，提醒受系统设置影响。',
      webLead: '正在使用电脑？无需下载，打开浏览器即可开始接待。',
      webCta: '进入网页版工作台',
      pwaBtn: '打开网页版 / 添加到手机桌面',
      pwaInfo: '无需单独下载 APK，使用 Chrome / Edge 打开即可一键安装到手机桌面，享受原生级消息通知',
      pwaStatus: '<a href="/console/?surface=agent">立即进入网页版工作台</a>',
      apkBtn: '下载安卓安装包',
      apkVersionPrefix: '版本 ',
      apkUpdatedPrefix: ' · 更新于 ',
      dialogTitle: 'iPhone 怎么使用 KeenChat？',
      dialogIntroEmbedded: '当前是应用内浏览器。请复制下方地址，粘贴到 Safari 打开后再添加。',
      dialogIntroSafari: '请用 iPhone 的 Safari 打开工作台地址，再添加到主屏幕。',
      dialogSteps: [
        '在 Safari 中打开上方工作台地址。',
        '点击分享按钮（方框向上箭头），向下找到「添加到主屏幕」。',
        '如有「作为 Web App 打开」，保持开启，再点右上角「添加」。',
        '回到手机桌面，点击「KeenChat」图标，使用企业账号登录。'
      ],
      dialogNote: '已经添加过？直接从桌面打开 KeenChat，不用重复操作。',
      dialogOpen: '打开 KeenChat 工作台',
      dialogClose: '知道了'
    },
    es: {
      docTitle: 'Descargas · KeenChat AI',
      skip: 'Ir al contenido',
      heroEyebrow: 'CLIENTE KEENCHAT · CONSOLA MÓVIL',
      heroTitle: 'Soporte en movimiento,<br><span class="ks-text-gradient">cada mensaje respondido</span>.',
      heroLead: 'Lleva tu consola de soporte IA en el bolsillo. Responde consultas, usa borradores IA y mantente conectado con tu equipo.',
      pt1: 'Chats en vivo',
      pt2: 'Asistente IA',
      pt3: 'Sincronización multidispositivo',
      heroCta1: 'Elige tu dispositivo',
      heroCta2: 'Abrir versión web',
      scanBrand: 'KeenChat <span>Soporte IA</span>',
      scanTitle: 'Escanea con tu móvil',
      scanDesc: 'Escanea el código QR con tu cámara<br>Android 1 toque · iOS Añadir a pantalla de inicio',
      platEyebrow: 'ELIGE TU DISPOSITIVO',
      platTitle: 'La misma consola, acceso más rápido.',
      platPill: '¿Ya tienes cuenta? Instala e inicia sesión',
      andTitle: 'Cliente Android',
      andSub: 'Instala una vez, responde en cualquier lugar',
      andTag: 'Android',
      andDesc: 'Descarga o añade la consola móvil KeenChat e inicia sesión con tu cuenta o Google para atender clientes desde el móvil.',
      andDet1Sum: 'Instalación y alertas',
      andDet1Body: 'Tras instalarla, inicia sesión y activa las alertas en segundo plano en el centro de notificaciones.',
      deskTitle: 'Consola de Escritorio',
      deskSub: 'Windows · macOS · Linux ventana dedicada',
      deskTag: 'Escritorio',
      deskDesc: 'Instala en Chrome o Edge como app de escritorio independiente con pegado Ctrl+V de capturas, alertas nativas y borradores offline por 7 días.',
      deskMeta: 'Sin instalador · Auto-actualizable',
      deskBtn: 'Abrir / Instalar App Escritorio',
      deskHint: 'Abre en Chrome o Edge y pulsa el icono Instalar en la barra de direcciones para fijarlo en tu barra de tareas.',
      deskDet1Sum: '¿Qué funciones incluye la versión de escritorio?',
      deskDet1Body: 'Ventana independiente sin barra de direcciones, pegado de capturas Ctrl+V, alertas de sonido y cambio entre múltiples espacios.',
      andMetaMode: 'Web App Instantánea',
      andDet2Sum: 'Verificación del paquete',
      iosTitle: 'iPhone / iPad',
      iosSub: 'Añadir a pantalla de inicio',
      iosTag: 'iOS',
      iosDesc: 'Sin App Store. Abre KeenChat en Safari y añádelo a tu pantalla de inicio para usarlo como app nativa.',
      iosUrlLabel: 'URL de la consola KeenChat',
      copy: 'Copiar',
      copied: 'Copiado',
      longPressCopy: 'Mantén para copiar',
      iosOpen: 'Abrir KeenChat y añadir a inicio',
      iosHint: 'Copia y pega en Safari; si estás en un navegador interno, ábrelo primero en Safari.',
      iosStep1: 'Abre la URL de arriba en Safari',
      iosStep2: 'Pulsa Compartir <svg class="share-symbol" viewBox="0 0 24 24" fill="none" aria-label="Compartir"><path d="M12 15V3m-4 4 4-4 4 4M7 10H4v11h16V10h-3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg> y elige "Añadir a pantalla de inicio"',
      iosStep3: 'Pulsa "Añadir" y abre KeenChat desde tu inicio',
      iosDet1Sum: '¿Necesito el App Store?',
      iosDet1Body: 'No. Solo sigue los pasos anteriores para añadirlo a la pantalla de inicio.',
      iosDet2Sum: '¿Cómo se actualiza?',
      iosDet2Body: 'No hace falta volver a añadirlo; KeenChat busca actualizaciones automáticamente al abrirse.',
      wpTitle: 'Plugin WordPress / WooCommerce',
      wpSub: 'v1.1.1 · Integración en 1 clic',
      wpTag: 'Plugin',
      wpDesc: 'Conecta directamente un Bot de Telegram gratis o ingresa tu Inbox Key de KeenChat Cloud para usar la base de conocimiento IA.',
      wpBtn: 'Descargar Plugin WordPress (v1.1.1 .zip)',
      wpNote: 'Sube y activa el archivo ZIP en WordPress · Plugins · Añadir nuevo · Subir plugin.',
      wpDetSum: 'Configuración en 3 pasos',
      wpDetBody: '1. Sube y activa el ZIP; 2. Ve a Ajustes · KeenChat e ingresa tu Inbox Key; 3. Guarda para mostrar el widget.',
      guideTitle: 'Añade en iPhone en 3 pasos visuales',
      guideLead: 'Abre la URL de arriba en Safari y sigue estas indicaciones.',
      guideCap1: '<b>1</b>Pulsa el botón Compartir',
      guideCap2: '<b>2</b>Desliza y elige "Añadir a pantalla de inicio"',
      guideCap3: '<b>3</b>Pulsa "Añadir" arriba a la derecha',
      guideNote: 'Guía visual de Safari. Una vez añadido, abre el icono de KeenChat e inicia sesión.',
      mockBadge: 'Consola de Agentes',
      mockLoginTitle: 'Iniciar sesión',
      mockLoginSub: 'Bienvenido de nuevo. Atiende a tus clientes.',
      mockSlug: 'Espacio de trabajo',
      mockUser: 'Usuario / Correo',
      mockPass: 'Contraseña',
      mockSignIn: 'Entrar',
      mockOr: 'Otros métodos',
      mockTipShare: 'Pulsa Compartir',
      mockAppTitle: 'KeenChat Soporte IA',
      mockMenuCopy: 'Copiar',
      mockMenuBookmark: 'Añadir marcador',
      mockMenuFav: 'Añadir a favoritos',
      mockMenuAddHome: 'Añadir a pantalla de inicio',
      mockMenuEdit: 'Editar acciones…',
      mockTipScroll: 'Elige "Añadir a pantalla de inicio"',
      mockCancel: 'Cancelar',
      mockConfirmTitle: 'Añadir a inicio',
      mockAdd: 'Añadir',
      mockWebApp: 'Abrir como App Web',
      mockSwitchNote: 'Mantén este interruptor activo si aparece.',
      mockTipAdd: 'Pulsa "Añadir" arriba',
      offTitle: 'Redacta sin conexión y envía al reconectar.',
      offSub: 'Inicia sesión con conexión antes del primer uso sin red.',
      off1Sum: '¿Qué funciona sin conexión?',
      off1Body: 'Consulta hilos recientes en texto y guarda borradores locales hasta por 7 días.',
      off2Sum: '¿Qué ocurre al volver la red?',
      off2Body: 'La app sincroniza los chats; tus borradores quedan listos para confirmar antes de enviar.',
      off3Sum: '¿Cómo se gestionan datos y versiones?',
      off3Body: 'La caché se aísla por cuenta y se limpia al cerrar sesión.',
      hlpTitle: '¿Listo? Activa las alertas de mensajes.',
      hlpSub: 'Revisa estos ajustes tras instalar.',
      hlp1Sum: '¿Cómo activar alertas de sonido?',
      hlp1Body: 'Pulsa el altavoz en la consola y prueba el tono de aviso.',
      hlp2Sum: '¿Dónde ver mensajes sin leer?',
      hlp2Body: 'Pulsa la campana para abrir el centro de notificaciones.',
      hlp3Sum: '¿No llegan notificaciones en segundo plano?',
      hlp3Body: 'Verifica las alertas en segundo plano y los permisos del sistema (iOS 16.4+ desde pantalla de inicio).',
      webLead: '¿En un ordenador? No descargues nada, abre el navegador.',
      webCta: 'Abrir Consola Web',
      pwaBtn: 'Abrir Web / Añadir a inicio',
      pwaInfo: 'Sin APK necesario: abre en Chrome / Edge para instalar con notificaciones nativas',
      pwaStatus: '<a href="/console/?surface=agent">Abrir consola web ahora</a>',
      apkBtn: 'Descargar APK Android',
      apkVersionPrefix: 'Versión ',
      apkUpdatedPrefix: ' · Actualizado ',
      dialogTitle: '¿Cómo usar KeenChat en iPhone?',
      dialogIntroEmbedded: 'Estás en un navegador interno. Copia la URL y ábrela en Safari.',
      dialogIntroSafari: 'Abre la URL de la consola en Safari y añádela a tu pantalla de inicio.',
      dialogSteps: [
        'Abre la URL de arriba en Safari.',
        'Pulsa Compartir y elige "Añadir a pantalla de inicio".',
        'Mantén "Abrir como app web" si aparece y pulsa "Añadir".',
        'Abre el icono de KeenChat desde tu inicio e inicia sesión.'
      ],
      dialogNote: '¿Ya lo añadiste? Ábrelo directamente desde tu pantalla de inicio.',
      dialogOpen: 'Abrir Consola KeenChat',
      dialogClose: 'Entendido'
    },
    ja: {
      docTitle: 'クライアントダウンロード · KeenChat AI',
      skip: '本文へスキップ',
      heroEyebrow: 'KEENCHAT CLIENT · モバイル対応画面',
      heroTitle: 'どこからでも、<br><span class="ks-text-gradient">すべての問い合わせに即応</span>。',
      heroLead: 'AI サポート画面をポケットに。移動中でも顧客メッセージの確認や AI 返信アシストでチームと連携できます。',
      pt1: 'リアルタイム受信',
      pt2: 'AI 返信アシスト',
      pt3: 'マルチ端末同期',
      heroCta1: '端末を選択',
      heroCta2: 'Web 版をすぐ開く',
      scanBrand: 'KeenChat <span>AI サポート</span>',
      scanTitle: 'スマホでスキャンして開始',
      scanDesc: 'カメラで QR コードを読み取り<br>Android ワンタップ導入 · iOS ホーム画面追加',
      platEyebrow: 'CHOOSE YOUR DEVICE',
      platTitle: '使い慣れた画面を、もっと手軽に。',
      platPill: 'アカウントをお持ちの方はインストール後にログイン',
      andTitle: 'Android クライアント',
      deskTitle: 'デスクトップ管理画面',
      deskSub: 'Windows · macOS · Linux 専用ウィンドウ',
      deskTag: 'デスクトップ',
      deskDesc: 'Chrome / Edge からワンクリックで独立ウィンドウ化。Ctrl+V 画像貼り付け、デスクトップ通知、7日間のオフライン下書き保存に対応します。',
      deskMeta: '自動更新対応',
      deskBtn: 'デスクトップ版を起動 / 導入',
      deskHint: 'Chrome / Edge で開いた後、アドレスバー右側のインストールアイコンからタスクバーや Dock に固定できます。',
      deskDet1Sum: 'デスクトップ版の主な機能は？',
      deskDet1Body: '独立アプリウィンドウ、Ctrl+V スクリーンショット送信、システム通知音、複数ワークスペース切替に対応します。',
      andMetaMode: '即時インストール Web App',
      andSub: '入れてすぐ使えるモバイル対応',
      andTag: 'Android',
      andDesc: 'KeenChat モバイル環境を導入し、企業アカウントまたは Google でログインしていつでも接客できます。',
      andDet1Sum: 'インストールと通知設定',
      andDet1Body: '導入後、通知センターでバックグラウンド通知とシステム通知を許可すると即時受信できます。',
      andDet2Sum: 'パッケージ検証',
      iosTitle: 'iPhone / iPad',
      iosSub: 'ホーム画面に追加してワンタップ起動',
      iosTag: 'iOS',
      iosDesc: 'App Store 不要。Safari で KeenChat を開き、ホーム画面に追加するとアプリのように使えます。',
      iosUrlLabel: 'KeenChat ワークスペース URL',
      copy: 'コピー',
      copied: 'コピー済み',
      longPressCopy: '長押しでコピー',
      iosOpen: 'KeenChat を開いてホーム画面へ追加',
      iosHint: 'コピーして Safari に貼り付けてください。アプリ内ブラウザの場合は Safari で開いてください。',
      iosStep1: '上の URL を Safari で開く',
      iosStep2: '共有 <svg class="share-symbol" viewBox="0 0 24 24" fill="none" aria-label="共有"><path d="M12 15V3m-4 4 4-4 4 4M7 10H4v11h16V10h-3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg> をタップし「ホーム画面に追加」を選択',
      iosStep3: '「追加」をタップして完了',
      iosDet1Sum: 'App Store からの入手は必要ですか？',
      iosDet1Body: '不要です。上記手順でホーム画面に追加するだけで利用できます。',
      iosDet2Sum: 'アップデート方法は？',
      iosDet2Body: '再追加は不要です。オンライン起動時に自動で確認されます。',
      wpTitle: 'WordPress / WooCommerce プラグイン',
      wpSub: 'v1.1.1 · ワンクリック導入',
      wpTag: 'プラグイン',
      wpDesc: 'Telegram Bot との無料連携、または KeenChat Cloud の Inbox Key 入力で AI ナレッジ接客を有効化できます。',
      wpBtn: 'WordPress プラグインを入手 (v1.1.1 .zip)',
      wpNote: 'WordPress 管理画面「プラグイン · 新規追加 · プラグインのアップロード」から有効化してください。',
      wpDetSum: '3 ステップ導入',
      wpDetBody: '1. ZIP をアップロードして有効化；2. 設定 · KeenChat で Inbox Key を入力；3. 保存するとサイトに表示されます。',
      guideTitle: 'iPhone での追加手順（3 ステップ）',
      guideLead: '上の URL を Safari で開いてから進めてください。',
      guideCap1: '<b>1</b>共有ボタンをタップ',
      guideCap2: '<b>2</b>「ホーム画面に追加」を選択',
      guideCap3: '<b>3</b>右上の「追加」をタップ',
      guideNote: 'Safari 操作ガイドです。追加後はホーム画面のアイコンからログインしてください。',
      mockBadge: '対応ワークベンチ',
      mockLoginTitle: 'コンソールにログイン',
      mockLoginSub: 'おかえりなさい。顧客対応を始めましょう。',
      mockSlug: 'ワークスペース ID',
      mockUser: 'ユーザー名',
      mockPass: 'パスワード',
      mockSignIn: 'ログイン',
      mockOr: 'その他のログイン',
      mockTipShare: '共有をタップ',
      mockAppTitle: 'KeenChat AI サポート',
      mockMenuCopy: 'コピー',
      mockMenuBookmark: 'ブックマークを追加',
      mockMenuFav: 'お気に入りに追加',
      mockMenuAddHome: 'ホーム画面に追加',
      mockMenuEdit: 'アクションを編集…',
      mockTipScroll: '「ホーム画面に追加」を選択',
      mockCancel: 'キャンセル',
      mockConfirmTitle: 'ホーム画面に追加',
      mockAdd: '追加',
      mockWebApp: 'Web App として開く',
      mockSwitchNote: 'このスイッチがある場合はオンにしてください。',
      mockTipAdd: '右上の「追加」をタップ',
      offTitle: 'オフラインで下書き、オンラインで送信。',
      offSub: '初回はオンラインでログインしてください。',
      off1Sum: 'オフラインでできることは？',
      off1Body: '最近開いた会話テキストの閲覧と下書き保存（最大7日間）が可能です。',
      off2Sum: '再接続後はどうなりますか？',
      off2Body: '最新状態に同期されます。下書きが自動送信されることはありません。',
      off3Sum: 'データと更新の管理は？',
      off3Body: 'キャッシュはアカウントごとに分離され、ログアウト時に削除されます。',
      hlpTitle: '準備完了？通知設定も確認しましょう。',
      hlpSub: 'インストール後のチェック項目です。',
      hlp1Sum: '音声通知を有効にするには？',
      hlp1Body: '画面上のスピーカーアイコンから通知音を選択しテストできます。',
      hlp2Sum: '未読通知はどこで確認できますか？',
      hlp2Body: 'ベルアイコンから通知センターを開けます。',
      hlp3Sum: 'バックグラウンド通知が届かない場合は？',
      hlp3Body: 'ログイン状態と OS の通知許可を確認してください（iOS 16.4 以降が必要）。',
      webLead: 'PC をご利用中ですか？ダウンロード不要でブラウザからすぐ使えます。',
      webCta: 'Web 版管理画面を開く',
      pwaBtn: 'Web 版を開く / ホーム画面へ追加',
      pwaInfo: 'APK 不要：Chrome / Edge で開くだけでデスクトップやホーム画面に追加できます',
      pwaStatus: '<a href="/console/?surface=agent">今すぐ Web 版管理画面へ</a>',
      apkBtn: 'Android APK をダウンロード',
      apkVersionPrefix: 'バージョン ',
      apkUpdatedPrefix: ' · 更新日 ',
      dialogTitle: 'iPhone での KeenChat 利用方法',
      dialogIntroEmbedded: 'アプリ内ブラウザで開いています。下の URL をコピーして Safari で開いてください。',
      dialogIntroSafari: 'iPhone の Safari で管理画面 URL を開き、ホーム画面に追加してください。',
      dialogSteps: [
        '上の URL を Safari で開きます。',
        '共有ボタンをタップし「ホーム画面に追加」を選びます。',
        '「Web App として開く」をオンのまま右上の「追加」を押します。',
        'ホーム画面の KeenChat アイコンからログインします。'
      ],
      dialogNote: '追加済みの方はホーム画面から直接開けます。',
      dialogOpen: 'KeenChat 管理画面を開く',
      dialogClose: '了解'
    },
    ko: {
      docTitle: '클라이언트 다운로드 · KeenChat AI',
      skip: '본문으로 건너뛰기',
      heroEyebrow: 'KEENCHAT CLIENT · 모바일 상담원 콘솔',
      heroTitle: '언제 어디서나,<br><span class="ks-text-gradient">모든 고객 문의에 즉시 응답</span>.',
      heroLead: 'AI 고객지원 콘솔을 주머니 속에. 이동 중에도 고객 메시지를 확인하고 AI 답변 보조로 팀과 실시간 협업하세요.',
      pt1: '실시간 고객 메시지',
      pt2: 'AI 답변 보조',
      pt3: '멀티 기기 동기화',
      heroCta1: '기기 선택',
      heroCta2: '웹 버전 바로 열기',
      scanBrand: 'KeenChat <span>AI 고객지원</span>',
      scanTitle: '휴대폰으로 스캔해 시작하기',
      scanDesc: '카메라로 QR 코드를 스캔하세요<br>Android 원터치 설치 · iOS 홈 화면 추가',
      platEyebrow: 'CHOOSE YOUR DEVICE',
      platTitle: '익숙한 워크스페이스를 더 빠르게.',
      platPill: '이미 계정이 있으신가요? 설치 후 바로 로그인',
      andTitle: 'Android 클라이언트',
      deskTitle: '데스크톱 워크벤치',
      deskSub: 'Windows · macOS · Linux 독립 앱 창',
      deskTag: '데스크톱',
      deskDesc: 'Chrome / Edge에서 독립 데스크톱 앱으로 설치해 Ctrl+V 스크린샷 붙여넣기, 데스크톱 알림, 7일 오프라인 초안을 바로 사용할 수 있습니다.',
      deskMeta: '자동 업데이트',
      deskBtn: '데스크톱 앱 실행 / 설치',
      deskHint: 'Chrome / Edge에서 연 뒤 주소창 오른쪽 설치 아이콘을 누르면 작업 표시줄이나 Dock에 고정됩니다.',
      deskDet1Sum: '데스크톱 앱은 어떤 기능을 지원하나요?',
      deskDet1Body: '독립 창 실행, Ctrl+V 스크린샷 바로 전송, 시스템 알림음 및 멀티 테넌트 전환을 지원합니다.',
      andMetaMode: '즉시 설치 Web App',
      andSub: '설치 후 언제든 바로 응대',
      andTag: 'Android',
      andDesc: 'KeenChat 모바일 앱을 설치하거나 추가하고 기업 계정 또는 Google로 로그인해 고객을 응대하세요.',
      andDet1Sum: '설치 및 알림 설정',
      andDet1Body: '설치 후 로그인하여 알림 센터에서 백그라운드 및 시스템 알림을 켜세요.',
      andDet2Sum: '패키지 보안 검증',
      iosTitle: 'iPhone / iPad',
      iosSub: '홈 화면에 추가해 바로 실행',
      iosTag: 'iOS',
      iosDesc: 'App Store 다운로드 없이 Safari에서 KeenChat을 열고 홈 화면에 추가하면 네이티브 앱처럼 사용할 수 있습니다.',
      iosUrlLabel: 'KeenChat 콘솔 주소',
      copy: '복사',
      copied: '복사됨',
      longPressCopy: '길게 눌러 복사',
      iosOpen: 'KeenChat 열고 홈 화면에 추가',
      iosHint: '복사 후 Safari에 붙여넣으세요. 인앱 브라우저라면 먼저 Safari로 여세요.',
      iosStep1: 'Safari에서 위 콘솔 주소 열기',
      iosStep2: '공유 <svg class="share-symbol" viewBox="0 0 24 24" fill="none" aria-label="공유"><path d="M12 15V3m-4 4 4-4 4 4M7 10H4v11h16V10h-3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg> 누르고 "홈 화면에 추가" 선택',
      iosStep3: '"추가"를 눌러 홈 화면에서 실행',
      iosDet1Sum: 'App Store에서 받아야 하나요?',
      iosDet1Body: '아니요. 위 단계대로 홈 화면에 추가하면 바로 사용할 수 있습니다.',
      iosDet2Sum: '업데이트는 어떻게 하나요?',
      iosDet2Body: '다시 추가할 필요 없이 온라인 실행 시 자동으로 업데이트를 확인합니다.',
      wpTitle: 'WordPress / WooCommerce 플러그인',
      wpSub: 'v1.1.1 · 원클릭 사이트 연동',
      wpTag: '플러그인',
      wpDesc: 'Telegram Bot 무료 양방향 연동 또는 KeenChat Cloud Inbox Key 입력으로 AI 지식 베이스를 활성화하세요.',
      wpBtn: 'WordPress 플러그인 다운로드 (v1.1.1 .zip)',
      wpNote: 'WordPress 관리자 · 플러그인 · 새로 추가 · 플러그인 업로드에서 활성화하세요.',
      wpDetSum: '3단계 연동 방법',
      wpDetBody: '1. ZIP 업로드 및 활성화; 2. 설정 · KeenChat에서 Inbox Key 입력; 3. 저장하면 즉시 위젯이 표시됩니다.',
      guideTitle: 'iPhone에서 그림으로 3단계 추가',
      guideLead: '먼저 위 주소를 Safari로 연 뒤 아래 순서를 따라 하세요.',
      guideCap1: '<b>1</b>공유 버튼 탭',
      guideCap2: '<b>2</b>"홈 화면에 추가" 선택',
      guideCap3: '<b>3</b>우측 상단 "추가" 탭',
      guideNote: 'Safari 안내 예시입니다. 추가 후 홈 화면 아이콘으로 로그인하세요.',
      mockBadge: '상담원 워크스페이스',
      mockLoginTitle: '콘솔 로그인',
      mockLoginSub: '다시 오신 것을 환영합니다.',
      mockSlug: '워크스페이스 ID',
      mockUser: '사용자 이름',
      mockPass: '비밀번호',
      mockSignIn: '로그인',
      mockOr: '다른 로그인 방법',
      mockTipShare: '공유 버튼 탭',
      mockAppTitle: 'KeenChat AI 고객지원',
      mockMenuCopy: '복사',
      mockMenuBookmark: '책갈피 추가',
      mockMenuFav: '즐겨찾기에 추가',
      mockMenuAddHome: '홈 화면에 추가',
      mockMenuEdit: '동작 편집…',
      mockTipScroll: '"홈 화면에 추가" 선택',
      mockCancel: '취소',
      mockConfirmTitle: '홈 화면에 추가',
      mockAdd: '추가',
      mockWebApp: '웹 앱으로 열기',
      mockSwitchNote: '이 스위치가 보이면 켜 두세요.',
      mockTipAdd: '우측 상단 "추가" 탭',
      offTitle: '오프라인에서도 초안 작성, 온라인 복구 시 전송.',
      offSub: '첫 사용 전 온라인 로그인을 완료하세요.',
      off1Sum: '오프라인에서 무엇을 할 수 있나요?',
      off1Body: '최근 본 대화 텍스트 확인 및 로컬 초안 저장(최대 7일)이 가능합니다.',
      off2Sum: '네트워크가 복구되면 어떻게 되나요?',
      off2Body: '최신 대화가 동기화되며 초안은 확인 후 직접 전송할 수 있습니다.',
      off3Sum: '데이터와 버전 관리는 어떻게 되나요?',
      off3Body: '캐시는 계정별로 격리되며 로그아웃 시 삭제됩니다.',
      hlpTitle: '준비되셨나요? 메시지 알림을 켜세요.',
      hlpSub: '설치 후 아래 설정을 확인하세요.',
      hlp1Sum: '소리 알림은 어떻게 켜나요?',
      hlp1Body: '콘솔 스피커 아이콘을 눌러 알림음을 선택하고 테스트하세요.',
      hlp2Sum: '읽지 않은 메시지는 어디서 보나요?',
      hlp2Body: '종 아이콘을 눌러 알림 센터에서 확인할 수 있습니다.',
      hlp3Sum: '백그라운드 알림이 오지 않나요?',
      hlp3Body: '로그인 및 OS/브라우저 알림 권한을 확인하세요(iOS 16.4+ 필요).',
      webLead: 'PC를 사용 중이신가요? 다운로드 없이 브라우저에서 바로 시작하세요.',
      webCta: '웹 콘솔 열기',
      pwaBtn: '웹 열기 / 홈 화면에 추가',
      pwaInfo: 'APK 없이 Chrome / Edge에서 열어 홈 화면에 바로 설치할 수 있습니다',
      pwaStatus: '<a href="/console/?surface=agent">지금 웹 콘솔 열기</a>',
      apkBtn: 'Android APK 다운로드',
      apkVersionPrefix: '버전 ',
      apkUpdatedPrefix: ' · 업데이트 ',
      dialogTitle: 'iPhone에서 KeenChat 사용 방법',
      dialogIntroEmbedded: '인앱 브라우저입니다. 아래 주소를 복사해 Safari에서 열어주세요.',
      dialogIntroSafari: 'iPhone Safari에서 콘솔 주소를 열고 홈 화면에 추가하세요.',
      dialogSteps: [
        'Safari에서 위 콘솔 주소를 엽니다.',
        '공유 버튼을 누르고 "홈 화면에 추가"를 선택합니다.',
        '"웹 앱으로 열기"를 유지한 채 오른쪽 위 "추가"를 누릅니다.',
        '홈 화면의 KeenChat 아이콘을 눌러 로그인합니다.'
      ],
      dialogNote: '이미 추가했다면 홈 화면에서 바로 열면 됩니다.',
      dialogOpen: 'KeenChat 콘솔 열기',
      dialogClose: '확인'
    },
    pt: {
      docTitle: 'Downloads · KeenChat AI',
      skip: 'Ir para o conteúdo',
      heroEyebrow: 'CLIENTE KEENCHAT · CONSOLE MÓVEL',
      heroTitle: 'Suporte em movimento,<br><span class="ks-text-gradient">cada mensagem respondida</span>.',
      heroLead: 'Leve seu console de suporte IA no bolso. Veja chats, use rascunhos com IA e mantenha sua equipe online.',
      pt1: 'Chats ao vivo',
      pt2: 'Copiloto IA',
      pt3: 'Sincronia multidispositivo',
      heroCta1: 'Escolha seu dispositivo',
      heroCta2: 'Abrir versão web',
      scanBrand: 'KeenChat <span>Suporte IA</span>',
      scanTitle: 'Escaneie com o celular',
      scanDesc: 'Escaneie o QR Code com a câmera<br>Android 1 toque · iOS Adicionar à Tela de Início',
      platEyebrow: 'ESCOLHA SEU DISPOSITIVO',
      platTitle: 'O mesmo console, mais rápido de abrir.',
      platPill: 'Já tem conta? Instale e faça login',
      andTitle: 'Cliente Android',
      andSub: 'Instale uma vez, atenda de qualquer lugar',
      deskTitle: 'Console Desktop',
      deskSub: 'Windows · macOS · Linux app dedicado',
      deskTag: 'Desktop',
      deskDesc: 'Instale no Chrome ou Edge como aplicativo independente com Ctrl+V para colar capturas, alertas nativos e rascunhos offline por 7 dias.',
      deskMeta: 'Sem instalador · Auto-update',
      deskBtn: 'Abrir / Instalar App Desktop',
      deskHint: 'Abra no Chrome ou Edge e clique no ícone Instalar na barra de endereços para fixar na barra de tarefas.',
      deskDet1Sum: 'Quais recursos estão disponíveis no desktop?',
      deskDet1Body: 'Janela dedicada sem barra de endereço, colagem rápida Ctrl+V, notificações sonoras e troca entre espaços de trabalho.',
      andMetaMode: 'Web App Instantâneo',
      andTag: 'Android',
      andDesc: 'Baixe ou adicione o console móvel KeenChat e entre com sua conta ou Google para atender clientes pelo celular.',
      andDet1Sum: 'Instalação e alertas',
      andDet1Body: 'Após instalar, faça login e ative alertas em segundo plano na central de notificações.',
      andDet2Sum: 'Verificação do pacote',
      iosTitle: 'iPhone / iPad',
      iosSub: 'Adicione à Tela de Início',
      iosTag: 'iOS',
      iosDesc: 'Sem App Store. Abra o KeenChat no Safari e adicione à Tela de Início para usar como app nativo.',
      iosUrlLabel: 'URL do Console KeenChat',
      copy: 'Copiar',
      copied: 'Copiado',
      longPressCopy: 'Segure para copiar',
      iosOpen: 'Abrir KeenChat e adicionar à tela',
      iosHint: 'Copie e cole no Safari; se estiver em navegador interno, abra no Safari primeiro.',
      iosStep1: 'Abra a URL acima no Safari',
      iosStep2: 'Toque em Compartilhar <svg class="share-symbol" viewBox="0 0 24 24" fill="none" aria-label="Compartilhar"><path d="M12 15V3m-4 4 4-4 4 4M7 10H4v11h16V10h-3" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg> e escolha "Adicionar à Tela de Início"',
      iosStep3: 'Toque em "Adicionar" e abra o KeenChat pela tela inicial',
      iosDet1Sum: 'Precisa baixar na App Store?',
      iosDet1Body: 'Não. Basta seguir os passos acima para adicionar à Tela de Início.',
      iosDet2Sum: 'Como funcionam as atualizações?',
      iosDet2Body: 'Não precisa readicionar; o KeenChat verifica atualizações automaticamente ao abrir.',
      wpTitle: 'Plugin WordPress / WooCommerce',
      wpSub: 'v1.1.1 · Integração em 1 clique',
      wpTag: 'Plugin',
      wpDesc: 'Conecte diretamente um Bot do Telegram grátis ou informe sua Inbox Key do KeenChat Cloud para usar a base de IA.',
      wpBtn: 'Baixar Plugin WordPress (v1.1.1 .zip)',
      wpNote: 'Envie e ative o ZIP em WordPress · Plugins · Adicionar novo · Enviar plugin.',
      wpDetSum: 'Configuração em 3 passos',
      wpDetBody: '1. Envie e ative o ZIP; 2. Vá em Configurações · KeenChat e cole sua Inbox Key; 3. Salve para exibir o widget.',
      guideTitle: 'Adicione no iPhone em 3 passos visuais',
      guideLead: 'Abra a URL acima no Safari e siga as etapas abaixo.',
      guideCap1: '<b>1</b>Toque em Compartilhar',
      guideCap2: '<b>2</b>Escolha "Adicionar à Tela de Início"',
      guideCap3: '<b>3</b>Toque em "Adicionar" no topo direito',
      guideNote: 'Guia visual do Safari. Após adicionar, abra o ícone KeenChat e faça login.',
      mockBadge: 'Espaço de Agente',
      mockLoginTitle: 'Entrar no Console',
      mockLoginSub: 'Bem-vindo de volta. Continue atendendo seus clientes.',
      mockSlug: 'Identificador',
      mockUser: 'Usuário / E-mail',
      mockPass: 'Senha',
      mockSignIn: 'Entrar',
      mockOr: 'Outros métodos',
      mockTipShare: 'Toque em Compartilhar',
      mockAppTitle: 'KeenChat Suporte IA',
      mockMenuCopy: 'Copiar',
      mockMenuBookmark: 'Adicionar favorito',
      mockMenuFav: 'Adicionar aos favoritos',
      mockMenuAddHome: 'Adicionar à Tela de Início',
      mockMenuEdit: 'Editar ações…',
      mockTipScroll: 'Escolha "Adicionar à Tela de Início"',
      mockCancel: 'Cancelar',
      mockConfirmTitle: 'Adicionar à Tela',
      mockAdd: 'Adicionar',
      mockWebApp: 'Abrir como Web App',
      mockSwitchNote: 'Mantenha ativado se aparecer.',
      mockTipAdd: 'Toque em "Adicionar"',
      offTitle: 'Rascunhe offline, envie quando reconectar.',
      offSub: 'Faça login online antes do primeiro uso offline.',
      off1Sum: 'O que funciona offline?',
      off1Body: 'Veja conversas recentes em texto e salve rascunhos locais por até 7 dias.',
      off2Sum: 'O que acontece ao reconectar?',
      off2Body: 'O app sincroniza os chats; seus rascunhos ficam salvos para você confirmar o envio.',
      off3Sum: 'Como dados e versões são gerenciados?',
      off3Body: 'O cache é isolado por conta e limpo ao sair.',
      hlpTitle: 'Pronto? Ative os alertas de mensagens.',
      hlpSub: 'Confira estes ajustes rápidos após instalar.',
      hlp1Sum: 'Como ativar alertas sonoros?',
      hlp1Body: 'Clique no alto-falante no console para escolher e testar o som.',
      hlp2Sum: 'Onde ver mensagens não lidas?',
      hlp2Body: 'Clique no sino para abrir a central de notificações.',
      hlp3Sum: 'Sem notificações em segundo plano?',
      hlp3Body: 'Confirme alertas em segundo plano e permissões do sistema (iOS 16.4+ via Tela de Início).',
      webLead: 'No computador? Sem download—abra direto no navegador.',
      webCta: 'Abrir Console Web',
      pwaBtn: 'Abrir Web / Adicionar à Tela',
      pwaInfo: 'Sem APK: abra no Chrome / Edge para instalar com notificações nativas',
      pwaStatus: '<a href="/console/?surface=agent">Abrir console web agora</a>',
      apkBtn: 'Baixar APK Android',
      apkVersionPrefix: 'Versão ',
      apkUpdatedPrefix: ' · Atualizado ',
      dialogTitle: 'Como usar o KeenChat no iPhone?',
      dialogIntroEmbedded: 'Você está em um navegador interno. Copie a URL abaixo e abra no Safari.',
      dialogIntroSafari: 'Abra a URL do console no Safari do iPhone e adicione à Tela de Início.',
      dialogSteps: [
        'Abra a URL acima no Safari.',
        'Toque em Compartilhar e escolha "Adicionar à Tela de Início".',
        'Mantenha "Abrir como Web App" se aparecer e toque em "Adicionar".',
        'Abra o ícone KeenChat na tela inicial e faça login.'
      ],
      dialogNote: 'Já adicionou? Abra diretamente pela sua Tela de Início.',
      dialogOpen: 'Abrir Console KeenChat',
      dialogClose: 'Entendi'
    }
  };

  var currentDict = DOWNLOADS_COPY.en;
  var currentLang = 'en';
  var cachedRelease = null;
  var deferredInstallPrompt = null;

  /**
   * 监听浏览器原生 PWA 安装事件，供桌面端卡片按钮直接唤起系统安装对话框。
   */
  window.addEventListener('beforeinstallprompt', function (event) {
    event.preventDefault();
    deferredInstallPrompt = event;
  });

  var desktopBtn = document.getElementById('desktop-install');
  if (desktopBtn) {
    desktopBtn.addEventListener('click', function (event) {
      if (!deferredInstallPrompt) return;
      event.preventDefault();
      var promptEvent = deferredInstallPrompt;
      deferredInstallPrompt = null;
      promptEvent.prompt();
    });
  }

  /**
   * 构造携带当前 `?lang=` 参数的工作台安装链接。
   * @returns {string} 完整工作台安装 URL
   */
  function buildInstallHref() {
    var u = new URL('/console/?surface=agent&install=1', location.origin);
    u.searchParams.set('lang', currentLang);
    return u.href;
  }

  /**
   * 同步页面与 iPhone 实景引导中的动态域名展示。
   */
  function syncLiveHostPreview() {
    var isLocal = /^(127\.0\.0\.1|localhost)$/i.test(location.hostname || '');
    var hostLabel = isLocal ? 'chat.kitspry.com' : (location.host || 'chat.kitspry.com');
    var fullConsole = (isLocal ? 'https://chat.kitspry.com' : location.origin) + '/console/';
    document.querySelectorAll('[data-live-host]').forEach(function (el) {
      el.textContent = hostLabel;
    });
    document.querySelectorAll('[data-live-url]').forEach(function (el) {
      el.textContent = fullConsole;
    });
  }

  /**
   * 根据发布清单与当前语言渲染 Android 卡片按钮、矢量图标及校验信息。
   */
  function renderAndroidState() {
    var button = document.querySelector('#android-download');
    var info = document.querySelector('#android-info');
    var statusEl = document.querySelector('#android-status');
    if (!button || !info || !statusEl) return;

    var labelEl = button.querySelector('.js-btn-label');
    var iconEl = button.querySelector('.js-btn-icon');

    var setBtnContent = function (text, iconSvg) {
      if (labelEl) labelEl.textContent = text;
      else button.textContent = text;
      if (iconEl) iconEl.innerHTML = iconSvg;
    };

    var setPwaFallback = function () {
      button.href = buildInstallHref();
      button.removeAttribute('aria-disabled');
      setBtnContent(currentDict.pwaBtn, ARROW_ICON_SVG);
      info.textContent = currentDict.pwaInfo;
      statusEl.innerHTML = currentDict.pwaStatus;
      var statusLink = statusEl.querySelector('a');
      if (statusLink) statusLink.href = '/console/?surface=agent&lang=' + currentLang;
    };

    if (!cachedRelease || cachedRelease.pwaOnly || !cachedRelease.android || !cachedRelease.android.url) {
      setPwaFallback();
      return;
    }
    try {
      var apk = new URL(cachedRelease.android.url, location.origin);
      if (
        apk.origin !== location.origin ||
        !apk.pathname.startsWith('/downloads/') ||
        !apk.pathname.endsWith('.apk')
      ) {
        setPwaFallback();
        return;
      }
      button.href = apk.href;
      button.removeAttribute('aria-disabled');
      setBtnContent(currentDict.apkBtn, DOWNLOAD_ICON_SVG);
      var build = cachedRelease.android.buildNumber
        ? ' · build ' + cachedRelease.android.buildNumber
        : '';
      info.textContent =
        currentDict.apkVersionPrefix + cachedRelease.android.version + build + currentDict.apkUpdatedPrefix + cachedRelease.android.updatedAt;
      var notes = Array.isArray(cachedRelease.android.notes)
        ? cachedRelease.android.notes.filter(Boolean)
        : [];
      var status = [];
      if (cachedRelease.android.force || cachedRelease.android.minBuildNumber)
        status.push('Update required');
      if (notes.length) status.push(notes.join('; '));
      if (cachedRelease.android.sha256)
        status.push('SHA-256: ' + cachedRelease.android.sha256);
      if (status.length) statusEl.textContent = status.join(' · ');
    } catch (_) {
      setPwaFallback();
    }
  }

  syncLiveHostPreview();

  if (window.TongyuSiteLang) {
    window.TongyuSiteLang.init({
      copy: DOWNLOADS_COPY,
      onApply: function (lang, dict) {
        currentLang = lang;
        currentDict = dict || DOWNLOADS_COPY.en;
        var installHref = buildInstallHref();
        var host = document.getElementById('apple-url-host');
        var openLink = document.getElementById('pwa-install');
        if (host) host.title = installHref;
        if (openLink) openLink.href = installHref;
        syncLiveHostPreview();
        renderAndroidState();
      }
    });
  }

  (async function () {
    try {
      const response = await fetch('/downloads/release.json', { cache: 'no-store' });
      if (response.ok) cachedRelease = await response.json();
    } catch (_) {}
    renderAndroidState();
  })();

  (function () {
    const host = document.getElementById('apple-url-host');
    const copyBtn = document.getElementById('apple-url-copy');
    const openLink = document.getElementById('pwa-install');
    const full = document.getElementById('apple-url-full');
    const isLocalHost = /^(127\.0\.0\.1|localhost)$/i.test(location.hostname || '');
    let hostLabel = isLocalHost ? 'chat.kitspry.com' : (location.host || 'chat.kitspry.com');
    try {
      if (!isLocalHost) hostLabel = new URL(buildInstallHref()).host;
    } catch (_) {}
    if (host) {
      host.textContent = hostLabel;
      host.title = buildInstallHref();
    }
    if (openLink) openLink.href = buildInstallHref();

    async function copyAddress(button) {
      if (!button) return;
      const installHref = buildInstallHref();
      try {
        await navigator.clipboard.writeText(installHref);
        button.textContent = currentDict.copied;
        window.setTimeout(() => {
          button.textContent = currentDict.copy;
        }, 2000);
      } catch (_) {
        if (full) {
          full.hidden = false;
          full.textContent = installHref;
        }
        button.textContent = currentDict.longPressCopy;
      }
    }

    if (copyBtn) {
      copyBtn.addEventListener('click', () => copyAddress(copyBtn));
    }

    if (!openLink) return;
    openLink.addEventListener('click', (event) => {
      const ios =
        /iPad|iPhone|iPod/.test(navigator.userAgent) ||
        (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
      const embedded =
        /MicroMessenger|QQ\/|FBAN|FBAV|Instagram|Line\//i.test(
          navigator.userAgent
        );
      const standalone =
        matchMedia('(display-mode: standalone)').matches ||
        navigator.standalone === true;
      if (standalone || (ios && !embedded)) return;
      event.preventDefault();
      const installHref = buildInstallHref();
      const dialog = document.createElement('dialog');
      dialog.className = 'pwa-install-dialog';
      const heading = document.createElement('h2');
      heading.textContent = currentDict.dialogTitle;
      const intro = document.createElement('p');
      intro.textContent = embedded
        ? currentDict.dialogIntroEmbedded
        : currentDict.dialogIntroSafari;
      dialog.append(heading, intro);

      const card = document.createElement('div');
      card.className = 'apple-url-card dialog-url-card';
      card.innerHTML =
        '<div class="apple-url-label">' + currentDict.iosUrlLabel + '</div>' +
        '<div class="apple-url-row">' +
        '<p class="apple-url-host"></p>' +
        '<button type="button" class="apple-url-copy">' + currentDict.copy + '</button>' +
        '</div>' +
        '<p class="apple-url-full" hidden></p>';
      const dialogHost = card.querySelector('.apple-url-host');
      dialogHost.textContent = hostLabel;
      dialogHost.title = installHref;
      const dialogCopy = card.querySelector('.apple-url-copy');
      const dialogFull = card.querySelector('.apple-url-full');
      dialogCopy.addEventListener('click', async () => {
        try {
          await navigator.clipboard.writeText(installHref);
          dialogCopy.textContent = currentDict.copied;
          window.setTimeout(() => {
            dialogCopy.textContent = currentDict.copy;
          }, 2000);
        } catch (_) {
          dialogFull.hidden = false;
          dialogFull.textContent = installHref;
          dialogCopy.textContent = currentDict.longPressCopy;
        }
      });
      dialog.append(card);

      if (!ios && !standalone) {
        const qr = document.createElement('img');
        qr.src = '/website/download-qr.svg?v=20261204b';
        qr.alt = 'QR Code';
        qr.className = 'apple-guide-qr';
        qr.width = 144;
        qr.height = 144;
        dialog.append(qr);
      }

      const steps = document.createElement('ol');
      for (const line of currentDict.dialogSteps) {
        const item = document.createElement('li');
        item.textContent = line;
        steps.append(item);
      }
      const note = document.createElement('p');
      note.className = 'pwa-install-note';
      note.textContent = currentDict.dialogNote;
      const actions = document.createElement('div');
      actions.className = 'pwa-install-actions';
      const close = document.createElement('button');
      close.type = 'button';
      close.className = 'pwa-dialog-close';
      close.textContent = currentDict.dialogClose;
      close.onclick = () => dialog.close();
      if (!embedded) {
        const next = document.createElement('a');
        next.className = 'ks-btn-primary ks-btn-sm';
        next.href = installHref;
        next.textContent = currentDict.dialogOpen;
        actions.append(next);
      }
      actions.append(close);
      dialog.append(steps, note, actions);
      document.body.append(dialog);
      dialog.addEventListener('close', () => dialog.remove(), { once: true });
      dialog.showModal();
    });
  })();
})();
