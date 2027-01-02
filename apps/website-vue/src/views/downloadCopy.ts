// The same labels drive the platform picker, installation guide and FAQ.
type Copy = {
  desktop: string; mobile: string; title: string; subtitle: string
  web: string; workspace: string; qr: string; scan: string; close: string; copy: string; copied: string
  android: string; ios: string; guide: string; faq: string
  features: string[]
  androidSteps: string[]; iosSteps: string[]; desktopSteps: string[]
  notifications: string; account: string
}

export const downloadCopy: Record<'zh'|'en'|'es'|'ja'|'ko'|'pt', Copy> = {
  zh: {
    desktop:'电脑端安装', mobile:'移动端', title:'客户端', subtitle:'随时接待访客，手机与电脑同步会话。',
    web:'打开网页版', workspace:'打开工作台', scan:'扫码下载', close:'关闭', qr:'放大二维码', copy:'复制电脑端链接', copied:'链接已复制',
    android:'下载 Android 安装包', ios:'获取 iOS 描述文件', guide:'安装指南', faq:'常见问题',
    features:['即时会话','消息提醒','双语互译'],
    androidSteps:['下载 APK','安装 KeenChat','登录并开启通知'],
    iosSteps:['在 Safari 中打开','在设置中查看','从主屏幕打开'],
    desktopSteps:['用 Chrome 或 Edge 打开工作台','在地址栏或浏览器菜单中选择安装应用','确认安装，从桌面启动 KeenChat'],
    notifications:'如何开启新消息提醒？', account:'手机和电脑使用哪个账号？'
  },
  en: {
    desktop:'Desktop setup',mobile:'Mobile',title:'Apps',subtitle:'Keep conversations in sync on your phone and computer.',
    web:'Open web app',workspace:'Open workspace',scan:'Scan to download', close:'Close', qr:'Enlarge QR code',copy:'Copy desktop link',copied:'Link copied',
    android:'Download Android APK',ios:'Get iOS profile',guide:'Setup',faq:'FAQ',
    features:['Live chat','Alerts','Translation'],
    androidSteps:['Download APK','Install KeenChat','Sign in and enable alerts'],
    iosSteps:['Open in Safari','Review in Settings','Open from Home Screen'],
    desktopSteps:['Open the workspace in Chrome or Edge','Choose Install app in the address bar or browser menu','Confirm and launch KeenChat from your desktop'],
    notifications:'How do I enable alerts?',account:'Which account should I use?'
  },
  es: {
    desktop:'Instalación en PC',mobile:'Móvil',title:'Apps',subtitle:'Sincroniza tus chats entre el móvil y el ordenador.',
    web:'Abrir versión web',workspace:'Abrir consola',scan:'Escanea para descargar', close:'Cerrar', qr:'Ampliar QR',copy:'Copiar enlace para PC',copied:'Enlace copiado',
    android:'Descargar APK de Android',ios:'Obtener perfil para iOS',guide:'Instalación',faq:'Preguntas frecuentes',
    features:['Chats','Avisos','Traducción'],
    androidSteps:['Descarga el APK','Instala KeenChat','Inicia sesión y activa los avisos'],
    iosSteps:['Abre Safari','Revisa el perfil en Ajustes','Abre desde la pantalla de inicio'],
    desktopSteps:['Abre la consola en Chrome o Edge','Elige Instalar aplicación en la barra o el menú','Confirma y abre KeenChat desde el escritorio'],
    notifications:'¿Cómo activo los avisos?',account:'¿Qué cuenta utilizo?'
  },
  ja: {
    desktop:'PC へのインストール',mobile:'モバイル',title:'アプリ',subtitle:'スマホとパソコンで会話を同期できます。',
    web:'ウェブ版を開く',workspace:'管理画面を開く',scan:'スキャンしてダウンロード', close:'閉じる', qr:'QR コードを拡大',copy:'PC 用リンクをコピー',copied:'コピーしました',
    android:'Android APK をダウンロード',ios:'iOS プロファイルを取得',guide:'設定ガイド',faq:'よくある質問',
    features:['チャット','通知','翻訳'],
    androidSteps:['APK をダウンロード','KeenChat をインストール','ログインして通知を許可'],
    iosSteps:['Safari で開く','設定でプロファイルを確認','ホーム画面から開く'],
    desktopSteps:['Chrome または Edge で管理画面を開く','アドレスバーまたはメニューでインストールを選択','確認後、デスクトップから起動'],
    notifications:'通知を有効にするには？',account:'どのアカウントを使いますか？'
  },
  ko: {
    desktop:'PC 설치',mobile:'모바일',title:'앱',subtitle:'모바일과 PC에서 대화를 동기화하세요.',
    web:'웹 버전 열기',workspace:'상담 화면 열기',scan:'스캔하여 다운로드', close:'닫기', qr:'QR 코드 확대',copy:'PC 링크 복사',copied:'복사됨',
    android:'Android APK 다운로드',ios:'iOS 프로파일 받기',guide:'설치 안내',faq:'자주 묻는 질문',
    features:['채팅','알림','번역'],
    androidSteps:['APK 다운로드','KeenChat 설치','로그인 후 알림 허용'],
    iosSteps:['Safari로 열기','설정에서 프로파일 검토','홈 화면에서 열기'],
    desktopSteps:['Chrome 또는 Edge에서 상담 화면 열기','주소창이나 메뉴에서 앱 설치 선택','확인 후 데스크톱에서 실행'],
    notifications:'알림을 켜려면 어떻게 하나요?',account:'어떤 계정을 사용하나요?'
  },
  pt: {
    desktop:'Instalação no PC',mobile:'Móvel',title:'Apps',subtitle:'Sincronize as conversas no celular e no computador.',
    web:'Abrir versão web',workspace:'Abrir painel',scan:'Leia para baixar', close:'Fechar', qr:'Ampliar QR',copy:'Copiar link para PC',copied:'Link copiado',
    android:'Baixar APK para Android',ios:'Obter perfil iOS',guide:'Instalação',faq:'Perguntas frequentes',
    features:['Chat','Alertas','Tradução'],
    androidSteps:['Baixe o APK','Instale o KeenChat','Entre e ative os alertas'],
    iosSteps:['Abra no Safari','Confira o perfil nos Ajustes','Abra pela tela de início'],
    desktopSteps:['Abra o painel no Chrome ou Edge','Escolha Instalar app na barra ou no menu','Confirme e abra o KeenChat na área de trabalho'],
    notifications:'Como ativar alertas?',account:'Qual conta devo usar?'
  }
}
