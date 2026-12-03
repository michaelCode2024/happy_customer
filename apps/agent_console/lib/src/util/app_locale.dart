import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 全局 6 语种控制器（`en` / `zh` / `es` / `ja` / `ko` / `pt`）。
///
/// 通过轻量级 [ValueNotifier] 广播语言变化，供工作台、手机端与设置页实时响应。
class AppLocale {
  AppLocale._();

  static const String _prefKey = 'tongyu.ui_lang';

  /// 受支持的 6 语种元数据列表（代码、本地显示名、简码、Flutter Locale）。
  static const List<
      ({String code, String label, String tag, Locale locale})> supported = [
    (code: 'en', label: 'English', tag: 'EN', locale: Locale('en', 'US')),
    (code: 'zh', label: '简体中文', tag: 'ZH', locale: Locale('zh', 'CN')),
    (code: 'es', label: 'Español', tag: 'ES', locale: Locale('es', 'ES')),
    (code: 'ja', label: '日本語', tag: 'JA', locale: Locale('ja', 'JP')),
    (code: 'ko', label: '한국어', tag: 'KO', locale: Locale('ko', 'KR')),
    (code: 'pt', label: 'Português', tag: 'PT', locale: Locale('pt', 'BR')),
  ];

  static final ValueNotifier<String> current = ValueNotifier<String>('zh');

  /// 当前界面是否为简体中文模式。
  static bool get isZh => current.value == 'zh';

  /// 当前界面是否为非中文模式（用于兼容旧版双语分支，避免非中文态回落中文）。
  static bool get isEn => current.value != 'zh';

  /// 将外部语言标识规范化为受支持的 6 语种代码；未识别时默认返回 `zh`。
  static String normalize(String? raw, {String fallback = 'zh'}) {
    final clean = (raw ?? '').trim().toLowerCase();
    if (clean.startsWith('en')) return 'en';
    if (clean.startsWith('zh')) return 'zh';
    if (clean.startsWith('es')) return 'es';
    if (clean.startsWith('ja')) return 'ja';
    if (clean.startsWith('ko')) return 'ko';
    if (clean.startsWith('pt')) return 'pt';
    return fallback;
  }

  /// 返回当前语言对应的 Flutter [Locale]。
  static Locale get flutterLocale {
    final code = current.value;
    for (final item in supported) {
      if (item.code == code) return item.locale;
    }
    return const Locale('zh', 'CN');
  }

  /// 按当前界面语言返回对应文本；`es`/`ja`/`ko`/`pt` 优先命中词典并平滑回退至英文。
  static String tr(String zh, String en) {
    final code = current.value;
    if (code == 'zh') return zh;
    if (code == 'en') return en;
    return _i18nMap[code]?[en] ?? en;
  }

  /// 从 URL 参数或本地存储恢复上次选择的界面语言。
  static Future<void> restore() async {
    if (kIsWeb) {
      final q = Uri.base.queryParameters['lang']?.trim().toLowerCase();
      final parsed = normalize(q, fallback: '');
      if (parsed.isNotEmpty) {
        current.value = parsed;
        return;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = normalize(prefs.getString(_prefKey), fallback: '');
      if (saved.isNotEmpty) {
        current.value = saved;
      }
    } catch (_) {
      // 无 SharedPreferences 模拟环境的无头测试保持默认语言。
    }
  }

  /// 切换并持久化当前界面语言（`en` / `zh` / `es` / `ja` / `ko` / `pt`）。
  static Future<void> setLang(String lang) async {
    final normalized = normalize(lang);
    if (current.value == normalized) return;
    current.value = normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, normalized);
    } catch (_) {}
  }

  /// 在中文与英文之间快速切换（兼容旧版快捷键或单按钮入口）。
  static Future<void> toggle() => setLang(isZh ? 'en' : 'zh');
}

/// 核心坐席端文案多语种映射表（以英文键映射到西/日/韩/葡，未收录项自动回退英文）。
const Map<String, Map<String, String>> _i18nMap = {
  'es': {
    'AI Service Desk': 'Mesa de Ayuda IA',
    'AI Support & Console': 'Soporte IA y Consola',
    'AI Support Workspace · Online': 'Espacio de Soporte IA · En línea',
    'Agent Workspace': 'Espacio de Agentes',
    'Console': 'Consola',
    'Console · Sign In': 'Consola · Iniciar sesión',
    'Agent Sign In →': 'Acceder como Agente →',
    'Continue with Google': 'Continuar con Google',
    'Google Sign-In': 'Iniciar con Google',
    'Sign In': 'Iniciar sesión',
    'Sign Out': 'Cerrar sesión',
    'Email / Username': 'Correo / Usuario',
    'Enter your email or username': 'Ingresa tu correo o usuario',
    'Password': 'Contraseña',
    'Enter your password': 'Ingresa tu contraseña',
    'Already have a workspace? Sign in': '¿Ya tienes un espacio? Inicia sesión',
    'Create 7-Day Free Trial': 'Crear prueba gratis de 7 días',
    '7-Day Free Trial Ready': 'Prueba gratis de 7 días lista',
    'Chats': 'Chats',
    'Conversations': 'Conversaciones',
    'Desk': 'Mesa',
    'AI Knowledge': 'Conocimiento IA',
    'Knowledge': 'Conocimiento',
    'KB': 'Base IA',
    'Automation': 'Automatización',
    'Channels': 'Canales',
    'Channels & Integrations': 'Canales e Integraciones',
    'Analytics': 'Analítica',
    'Settings': 'Configuración',
    'More': 'Más',
    'Billing ›': 'Facturación ›',
    'Inboxes': 'Bandejas',
    'Groups': 'Grupos',
    'Team': 'Equipo',
    'Account Security': 'Seguridad de la cuenta',
    'Appearance': 'Apariencia',
    'Appearance & Language': 'Apariencia e Idioma',
    'Interface Language': 'Idioma de la interfaz',
    'Account, plan & language': 'Cuenta, plan e idioma',
    'Expand sidebar': 'Expandir barra lateral',
    'Collapse sidebar': 'Contraer barra lateral',
    'Embed': 'Integración',
    'Developers': 'Desarrolladores',
    'API Docs': 'Documentación API',
    'API Keys': 'Claves API',
    'Audit Log': 'Registro de auditoría',
    'Web Widget': 'Widget Web',
    'H5 Link': 'Enlace H5',
    'App WebView': 'App WebView',
    'Live Support': 'Soporte en Vivo',
    'Live Visitor Preview': 'Vista previa en vivo',
    'Save': 'Guardar',
    'Save Changes': 'Guardar cambios',
    'Saving...': 'Guardando...',
    'Saved': 'Guardado',
    'Cancel': 'Cancelar',
    'Confirm': 'Confirmar',
    'Close': 'Cerrar',
    'Delete': 'Eliminar',
    'Edit': 'Editar',
    'Retry': 'Reintentar',
    'Reset': 'Restablecer',
    'Done': 'Listo',
    'Copied': 'Copiado',
    'Copy Embed Code': 'Copiar código',
    'Copy Link': 'Copiar enlace',
    'Preview': 'Vista previa',
    'Search': 'Buscar',
    'Send': 'Enviar',
    'Online': 'En línea',
    'Offline': 'Desconectado',
    'Live': 'Activo',
    'Ready': 'Listo',
    'Active': 'Activo',
    'Paused': 'Pausado',
    'Default': 'Predeterminado',
    'Handoff': 'Transferencia',
    'Human Agent': 'Agente humano',
    'Human Handoff': 'Pase a humano',
    'Welcome': 'Bienvenida',
    'FAQ': 'Preguntas frecuentes',
    'Quick Links': 'Accesos rápidos',
    'Bottom Menu': 'Menú inferior',
    'Header': 'Encabezado',
    'Window Title': 'Título de ventana',
    'Add Card': 'Añadir tarjeta',
    'Add Menu': 'Añadir menú',
    'Add Quick Link': 'Añadir acceso rápido',
    'Add Webhook': 'Añadir Webhook',
    'Send Test Message': 'Enviar mensaje de prueba',
    'Save & Connect Webhook': 'Guardar y conectar Webhook',
    'Switch language': 'Cambiar idioma',
    'EN': 'ES',
  },
  'ja': {
    'AI Service Desk': 'AI サポートデスク',
    'AI Support & Console': 'AI サポート＆管理画面',
    'AI Support Workspace · Online': 'AI サポートワークスペース · オンライン',
    'Agent Workspace': 'オペレーター画面',
    'Console': '管理画面',
    'Console · Sign In': '管理画面 · ログイン',
    'Agent Sign In →': 'オペレーターログイン →',
    'Continue with Google': 'Google で続行',
    'Google Sign-In': 'Google ログイン',
    'Sign In': 'ログイン',
    'Sign Out': 'ログアウト',
    'Email / Username': 'メール / ユーザー名',
    'Enter your email or username': 'メールまたはユーザー名を入力',
    'Password': 'パスワード',
    'Enter your password': 'パスワードを入力',
    'Already have a workspace? Sign in': 'すでにアカウントをお持ちですか？ログイン',
    'Create 7-Day Free Trial': '7 日間無料トライアルを開始',
    '7-Day Free Trial Ready': '7 日間無料トライアル利用可能',
    'Chats': 'チャット',
    'Conversations': '会話一覧',
    'Desk': '対応画面',
    'AI Knowledge': 'AI ナレッジ',
    'Knowledge': 'ナレッジ',
    'KB': 'ナレッジ',
    'Automation': '自動化',
    'Channels': 'チャネル',
    'Channels & Integrations': 'チャネルと連携',
    'Analytics': '分析レポート',
    'Settings': '設定',
    'More': 'その他',
    'Billing ›': '契約・請求 ›',
    'Inboxes': '受信トレイ',
    'Groups': 'グループ',
    'Team': 'チーム',
    'Account Security': 'アカウント保護',
    'Appearance': '外観設定',
    'Appearance & Language': '外観と言語',
    'Interface Language': '表示言語',
    'Account, plan & language': 'アカウント・プラン・言語',
    'Expand sidebar': 'サイドバーを展開',
    'Collapse sidebar': 'サイドバーを折りたたむ',
    'Embed': '導入・埋め込み',
    'Developers': '開発者向け',
    'API Docs': 'API ドキュメント',
    'API Keys': 'API キー',
    'Audit Log': '監査ログ',
    'Web Widget': 'Web ウィジェット',
    'H5 Link': 'H5 リンク',
    'App WebView': 'アプリ内 WebView',
    'Live Support': 'オンラインサポート',
    'Live Visitor Preview': '訪問者プレビュー',
    'Save': '保存',
    'Save Changes': '変更を保存',
    'Saving...': '保存中...',
    'Saved': '保存済み',
    'Cancel': 'キャンセル',
    'Confirm': '確定',
    'Close': '閉じる',
    'Delete': '削除',
    'Edit': '編集',
    'Retry': '再試行',
    'Reset': 'リセット',
    'Done': '完了',
    'Copied': 'コピー済み',
    'Copy Embed Code': '埋め込みコードをコピー',
    'Copy Link': 'リンクをコピー',
    'Preview': 'プレビュー',
    'Search': '検索',
    'Send': '送信',
    'Online': 'オンライン',
    'Offline': 'オフライン',
    'Live': '稼働中',
    'Ready': '利用可能',
    'Active': '有効',
    'Paused': '一時停止',
    'Default': 'デフォルト',
    'Handoff': '有人引き継ぎ',
    'Human Agent': '有人オペレーター',
    'Human Handoff': '有人対応へ切替',
    'Welcome': 'ウェルカム',
    'FAQ': 'よくある質問',
    'Quick Links': 'クイックリンク',
    'Bottom Menu': '下部メニュー',
    'Header': 'ヘッダー',
    'Window Title': 'ウィンドウタイトル',
    'Add Card': 'カードを追加',
    'Add Menu': 'メニューを追加',
    'Add Quick Link': 'クイックリンクを追加',
    'Add Webhook': 'Webhook を追加',
    'Send Test Message': 'テストメッセージを送信',
    'Save & Connect Webhook': '保存して Webhook 接続',
    'Switch language': '言語を切り替え',
    'EN': 'JA',
  },
  'ko': {
    'AI Service Desk': 'AI 고객지원 데스크',
    'AI Support & Console': 'AI 고객지원 및 콘솔',
    'AI Support Workspace · Online': 'AI 지원 워크스페이스 · 온라인',
    'Agent Workspace': '상담원 워크스페이스',
    'Console': '콘솔',
    'Console · Sign In': '콘솔 · 로그인',
    'Agent Sign In →': '상담원 로그인 →',
    'Continue with Google': 'Google로 계속하기',
    'Google Sign-In': 'Google 로그인',
    'Sign In': '로그인',
    'Sign Out': '로그아웃',
    'Email / Username': '이메일 / 사용자명',
    'Enter your email or username': '이메일 또는 사용자명을 입력하세요',
    'Password': '비밀번호',
    'Enter your password': '비밀번호를 입력하세요',
    'Already have a workspace? Sign in': '이미 워크스페이스가 있나요? 로그인',
    'Create 7-Day Free Trial': '7일 무료 체험 시작',
    '7-Day Free Trial Ready': '7일 무료 체험 준비됨',
    'Chats': '채팅',
    'Conversations': '대화 목록',
    'Desk': '상담 데스크',
    'AI Knowledge': 'AI 지식베이스',
    'Knowledge': '지식베이스',
    'KB': '지식',
    'Automation': '자동화',
    'Channels': '채널',
    'Channels & Integrations': '채널 및 연동',
    'Analytics': '통계 분석',
    'Settings': '설정',
    'More': '더보기',
    'Billing ›': '결제 및 요금제 ›',
    'Inboxes': '수신함',
    'Groups': '그룹',
    'Team': '팀',
    'Account Security': '계정 보안',
    'Appearance': '화면 꾸미기',
    'Appearance & Language': '화면 및 언어',
    'Interface Language': '인터페이스 언어',
    'Account, plan & language': '계정, 요금제 및 언어',
    'Expand sidebar': '사이드바 펼치기',
    'Collapse sidebar': '사이드바 접기',
    'Embed': '설치 및 연동',
    'Developers': '개발자',
    'API Docs': 'API 문서',
    'API Keys': 'API 키',
    'Audit Log': '감사 로그',
    'Web Widget': '웹 위젯',
    'H5 Link': 'H5 링크',
    'App WebView': '앱 WebView',
    'Live Support': '실시간 상담',
    'Live Visitor Preview': '방문자 실시간 미리보기',
    'Save': '저장',
    'Save Changes': '변경사항 저장',
    'Saving...': '저장 중...',
    'Saved': '저장됨',
    'Cancel': '취소',
    'Confirm': '확인',
    'Close': '닫기',
    'Delete': '삭제',
    'Edit': '편집',
    'Retry': '다시 시도',
    'Reset': '초기화',
    'Done': '완료',
    'Copied': '복사됨',
    'Copy Embed Code': '설치 코드 복사',
    'Copy Link': '링크 복사',
    'Preview': '미리보기',
    'Search': '검색',
    'Send': '전송',
    'Online': '온라인',
    'Offline': '오프라인',
    'Live': '연결됨',
    'Ready': '준비됨',
    'Active': '활성',
    'Paused': '일시정지',
    'Default': '기본값',
    'Handoff': '상담원 연결',
    'Human Agent': '상담원',
    'Human Handoff': '상담원 인계',
    'Welcome': '환영 메시지',
    'FAQ': '자주 묻는 질문',
    'Quick Links': '빠른 링크',
    'Bottom Menu': '하단 메뉴',
    'Header': '상단 헤더',
    'Window Title': '채팅창 제목',
    'Add Card': '카드 추가',
    'Add Menu': '메뉴 추가',
    'Add Quick Link': '빠른 링크 추가',
    'Add Webhook': 'Webhook 추가',
    'Send Test Message': '테스트 메시지 보내기',
    'Save & Connect Webhook': '저장 및 Webhook 연결',
    'Switch language': '언어 변경',
    'EN': 'KO',
  },
  'pt': {
    'AI Service Desk': 'Central de Suporte IA',
    'AI Support & Console': 'Suporte IA e Console',
    'AI Support Workspace · Online': 'Ambiente de Suporte IA · Online',
    'Agent Workspace': 'Console do Agente',
    'Console': 'Console',
    'Console · Sign In': 'Console · Entrar',
    'Agent Sign In →': 'Entrar como Agente →',
    'Continue with Google': 'Continuar com Google',
    'Google Sign-In': 'Entrar com Google',
    'Sign In': 'Entrar',
    'Sign Out': 'Sair',
    'Email / Username': 'E-mail / Usuário',
    'Enter your email or username': 'Digite seu e-mail ou usuário',
    'Password': 'Senha',
    'Enter your password': 'Digite sua senha',
    'Already have a workspace? Sign in': 'Já tem um ambiente? Entrar',
    'Create 7-Day Free Trial': 'Iniciar teste grátis de 7 dias',
    '7-Day Free Trial Ready': 'Teste grátis de 7 dias pronto',
    'Chats': 'Conversas',
    'Conversations': 'Conversas',
    'Desk': 'Atendimento',
    'AI Knowledge': 'Base de Conhecimento IA',
    'Knowledge': 'Conhecimento',
    'KB': 'Base IA',
    'Automation': 'Automação',
    'Channels': 'Canais',
    'Channels & Integrations': 'Canais e Integrações',
    'Analytics': 'Relatórios',
    'Settings': 'Configurações',
    'More': 'Mais',
    'Billing ›': 'Faturamento ›',
    'Inboxes': 'Caixas de entrada',
    'Groups': 'Grupos',
    'Team': 'Equipe',
    'Account Security': 'Segurança da conta',
    'Appearance': 'Aparência',
    'Appearance & Language': 'Aparência e Idioma',
    'Interface Language': 'Idioma da interface',
    'Account, plan & language': 'Conta, plano e idioma',
    'Expand sidebar': 'Expandir barra lateral',
    'Collapse sidebar': 'Recolher barra lateral',
    'Embed': 'Integração',
    'Developers': 'Desenvolvedores',
    'API Docs': 'Docs API',
    'API Keys': 'Chaves API',
    'Audit Log': 'Log de auditoria',
    'Web Widget': 'Widget Web',
    'H5 Link': 'Link H5',
    'App WebView': 'App WebView',
    'Live Support': 'Atendimento ao Vivo',
    'Live Visitor Preview': 'Prévia do Visitante',
    'Save': 'Salvar',
    'Save Changes': 'Salvar alterações',
    'Saving...': 'Salvando...',
    'Saved': 'Salvo',
    'Cancel': 'Cancelar',
    'Confirm': 'Confirmar',
    'Close': 'Fechar',
    'Delete': 'Excluir',
    'Edit': 'Editar',
    'Retry': 'Tentar novamente',
    'Reset': 'Redefinir',
    'Done': 'Concluído',
    'Copied': 'Copiado',
    'Copy Embed Code': 'Copiar código',
    'Copy Link': 'Copiar link',
    'Preview': 'Prévia',
    'Search': 'Pesquisar',
    'Send': 'Enviar',
    'Online': 'Online',
    'Offline': 'Offline',
    'Live': 'Ativo',
    'Ready': 'Pronto',
    'Active': 'Ativo',
    'Paused': 'Pausado',
    'Default': 'Padrão',
    'Handoff': 'Transferência',
    'Human Agent': 'Agente humano',
    'Human Handoff': 'Transferir para humano',
    'Welcome': 'Boas-vindas',
    'FAQ': 'Perguntas frequentes',
    'Quick Links': 'Atalhos rápidos',
    'Bottom Menu': 'Menu inferior',
    'Header': 'Cabeçalho',
    'Window Title': 'Título da janela',
    'Add Card': 'Adicionar cartão',
    'Add Menu': 'Adicionar menu',
    'Add Quick Link': 'Adicionar atalho',
    'Add Webhook': 'Adicionar Webhook',
    'Send Test Message': 'Enviar mensagem de teste',
    'Save & Connect Webhook': 'Salvar e conectar Webhook',
    'Switch language': 'Alterar idioma',
    'EN': 'PT',
  },
};

/// 彩色圆形国旗矢量徽章组件（支持 6 语种：`en` / `zh` / `es` / `ja` / `ko` / `pt`）。
///
/// 基于 [CustomPaint] 纯矢量绘制 6 国高饱和度彩色旗帜圆章，
/// 不依赖系统 Emoji 字体，在 Windows、Web CanvasKit、iOS 与 Android 均能清晰呈现。
class LanguageFlagBadge extends StatelessWidget {
  /// 创建一个彩色国旗圆章。
  ///
  /// [code] 支持 `'en'` / `'zh'` / `'es'` / `'ja'` / `'ko'` / `'pt'`，[size] 默认 20px。
  const LanguageFlagBadge({
    super.key,
    required this.code,
    this.size = 20,
  });

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final normalized = AppLocale.normalize(code, fallback: 'en');
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black.withAlpha(24), width: 0.7),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18131B2E),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        size: Size.square(size),
        painter: _LanguageFlagPainter(normalized),
      ),
    );
  }
}

class _LanguageFlagPainter extends CustomPainter {
  const _LanguageFlagPainter(this.code);

  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    canvas.scale(size.width / 24.0, size.height / 24.0);

    switch (code) {
      case 'zh':
        _paintCn(canvas);
        break;
      case 'es':
        _paintEs(canvas);
        break;
      case 'ja':
        _paintJa(canvas);
        break;
      case 'ko':
        _paintKo(canvas);
        break;
      case 'pt':
        _paintPt(canvas);
        break;
      case 'en':
      default:
        _paintUs(canvas);
        break;
    }

    canvas.restore();
  }

  /// 绘制中国五星红旗。
  void _paintCn(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 24, 24),
      Paint()..color = const Color(0xFFDE2910),
    );
    final gold = Paint()..color = const Color(0xFFFFDE00);
    _drawStar(canvas, const Offset(7.2, 8.2), 3.4, gold, rotation: -math.pi / 2);
    _drawStar(canvas, const Offset(12.8, 4.6), 1.15, gold, rotation: -0.35);
    _drawStar(canvas, const Offset(14.8, 7.2), 1.15, gold, rotation: 0.15);
    _drawStar(canvas, const Offset(14.4, 10.6), 1.15, gold, rotation: 0.55);
    _drawStar(canvas, const Offset(12.2, 12.8), 1.15, gold, rotation: -0.15);
  }

  /// 绘制美国星条旗。
  void _paintUs(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 24, 24),
      Paint()..color = Colors.white,
    );
    final red = Paint()..color = const Color(0xFFB22234);
    const stripeH = 24.0 / 7.0;
    for (var i = 0; i < 7; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, i * stripeH, 24, stripeH), red);
    }
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 12.6, stripeH * 4),
      Paint()..color = const Color(0xFF3C3B6E),
    );
    final white = Paint()..color = Colors.white;
    for (final row in [2.6, 5.8, 9.0]) {
      for (final col in [2.8, 6.3, 9.8]) {
        canvas.drawCircle(Offset(col, row), 0.78, white);
      }
    }
    for (final row in [4.2, 7.4]) {
      for (final col in [4.5, 8.0]) {
        canvas.drawCircle(Offset(col, row), 0.78, white);
      }
    }
  }

  /// 绘制西班牙红黄红国旗。
  void _paintEs(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 24, 24),
      Paint()..color = const Color(0xFFAA151B),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 6.0, 24, 12.0),
      Paint()..color = const Color(0xFFF1BF00),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(5.2, 9.2, 3.4, 5.6),
        const Radius.circular(0.9),
      ),
      Paint()..color = const Color(0xFFAA151B),
    );
  }

  /// 绘制日本白底红日国旗。
  void _paintJa(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 24, 24),
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      const Offset(12, 12),
      5.6,
      Paint()..color = const Color(0xFFBC002D),
    );
  }

  /// 绘制韩国太极旗（白底 + 红蓝太极圆 + 四角八卦线）。
  void _paintKo(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 24, 24),
      Paint()..color = Colors.white,
    );
    const center = Offset(12, 12);
    const r = 5.0;
    // 上半红圆
    canvas.drawCircle(center, r, Paint()..color = const Color(0xFFCD2E3A));
    // 下半蓝半圆 + S 形太极曲线
    final blue = Paint()..color = const Color(0xFF0047A0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      0,
      math.pi,
      true,
      blue,
    );
    canvas.drawCircle(
      const Offset(12 - r / 2, 12),
      r / 2,
      Paint()..color = const Color(0xFFCD2E3A),
    );
    canvas.drawCircle(const Offset(12 + r / 2, 12), r / 2, blue);

    final bar = Paint()
      ..color = const Color(0xFF111827)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    // 左上
    canvas.drawLine(const Offset(3.8, 5.0), const Offset(6.8, 6.8), bar);
    canvas.drawLine(const Offset(3.0, 6.6), const Offset(6.0, 8.4), bar);
    // 右上
    canvas.drawLine(const Offset(17.2, 6.8), const Offset(20.2, 5.0), bar);
    canvas.drawLine(const Offset(18.0, 8.4), const Offset(21.0, 6.6), bar);
    // 左下
    canvas.drawLine(const Offset(3.0, 17.4), const Offset(6.0, 15.6), bar);
    canvas.drawLine(const Offset(3.8, 19.0), const Offset(6.8, 17.2), bar);
    // 右下
    canvas.drawLine(const Offset(18.0, 15.6), const Offset(21.0, 17.4), bar);
    canvas.drawLine(const Offset(17.2, 17.2), const Offset(20.2, 19.0), bar);
  }

  /// 绘制巴西绿底黄菱蓝球国旗。
  void _paintPt(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 24, 24),
      Paint()..color = const Color(0xFF009C3B),
    );
    final diamond = Path()
      ..moveTo(12, 3.2)
      ..lineTo(21.2, 12)
      ..lineTo(12, 20.8)
      ..lineTo(2.8, 12)
      ..close();
    canvas.drawPath(diamond, Paint()..color = const Color(0xFFFFDF00));
    canvas.drawCircle(
      const Offset(12, 12),
      4.4,
      Paint()..color = const Color(0xFF002776),
    );
    final band = Path()
      ..moveTo(8.0, 11.2)
      ..quadraticBezierTo(12.0, 9.6, 16.0, 12.8);
    canvas.drawPath(
      band,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  void _drawStar(
    Canvas canvas,
    Offset center,
    double outerR,
    Paint paint, {
    double rotation = -math.pi / 2,
  }) {
    final innerR = outerR * 0.4;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = rotation + i * (math.pi / 5);
      final pt = Offset(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LanguageFlagPainter oldDelegate) =>
      oldDelegate.code != code;
}

/// 统一 6 语种彩色国旗语言切换弹出按钮，用于登录顶栏、桌面侧栏、手机端顶栏与导航页。
class LanguageSwitchButton extends StatelessWidget {
  /// 创建一个 6 语种语言切换按钮。
  ///
  /// [lightOnDark] 为 true 时适配深色背景，[compact] 为 true 时使用紧凑宽度以适配侧栏与手机顶栏，
  /// [flat] 为 true 时移除独立胶囊描边与投影，用于桌面端顶栏工具区以减轻视觉堆叠感。
  const LanguageSwitchButton({
    super.key,
    this.lightOnDark = false,
    this.compact = false,
    this.flat = false,
  });

  final bool lightOnDark;
  final bool compact;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, lang, _) {
        final currentCode = AppLocale.normalize(lang);
        final currentMeta = AppLocale.supported.firstWhere(
          (item) => item.code == currentCode,
          orElse: () => AppLocale.supported.first,
        );
        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        final fg = lightOnDark
            ? Colors.white
            : (dark
                ? theme.colorScheme.onSurface
                : const Color(0xFF334155));
        final chevColor = lightOnDark
            ? Colors.white.withOpacity(0.85)
            : const Color(0xFF64748B);
        final border = lightOnDark
            ? Colors.white.withOpacity(0.30)
            : (dark
                ? theme.colorScheme.outlineVariant
                : const Color(0xFFE2E7FF));
        final bg = flat
            ? Colors.transparent
            : (lightOnDark
                ? Colors.white.withOpacity(0.16)
                : (dark ? theme.colorScheme.surfaceContainerHigh : Colors.white));
        final labelText = compact
            ? (currentCode == 'zh' ? '中文' : currentMeta.tag)
            : currentMeta.label;

        return PopupMenuButton<String>(
          tooltip: AppLocale.tr('切换界面语言', 'Switch language'),
          offset: const Offset(0, 42),
          elevation: 10,
          shadowColor: const Color(0x26131B2E),
          color: dark ? theme.colorScheme.surfaceContainerHigh : Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: dark
                  ? theme.colorScheme.outlineVariant
                  : const Color(0xFFE2E7FF),
            ),
          ),
          menuPadding: const EdgeInsets.symmetric(vertical: 6),
          onSelected: AppLocale.setLang,
          itemBuilder: (context) => AppLocale.supported
              .map(
                (item) => _LanguageMenuEntry(
                  code: item.code,
                  label: item.label,
                  tag: item.tag,
                  selected: item.code == currentCode,
                  dark: dark,
                ),
              )
              .toList(growable: false),
          child: Container(
            height: compact ? 30 : 34,
            padding: EdgeInsets.only(
              left: flat ? 6 : (compact ? 7 : 8),
              right: flat ? 4 : (compact ? 7 : 9),
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(flat ? 8 : 999),
              border: flat ? null : Border.all(color: border),
              boxShadow: (lightOnDark || flat)
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x0D131B2E),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LanguageFlagBadge(
                  code: currentCode,
                  size: flat ? 16 : (compact ? 17 : 19),
                ),
                SizedBox(width: compact ? 5 : 6),
                Text(
                  labelText,
                  style: TextStyle(
                    fontSize: flat ? 12 : (compact ? 11.5 : 12.5),
                    fontWeight: FontWeight.w600,
                    color: fg,
                    height: 1.1,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: compact ? 14 : 16,
                  color: chevColor,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 自定义圆角语言菜单项，替代原生 `PopupMenuItem` 以消除整行直角灰底高亮。
class _LanguageMenuEntry extends PopupMenuEntry<String> {
  /// 创建一条带国旗徽章、地区标签与圆角悬停态的语言选项。
  ///
  /// [code] 为受支持的 6 语种代码，[selected] 为 true 时展示浅蓝圆角选中态与右侧对勾。
  const _LanguageMenuEntry({
    required this.code,
    required this.label,
    required this.tag,
    required this.selected,
    this.dark = false,
  });

  final String code;
  final String label;
  final String tag;
  final bool selected;
  final bool dark;

  @override
  double get height => 44;

  @override
  bool represents(String? value) => value == code;

  @override
  State<_LanguageMenuEntry> createState() => _LanguageMenuEntryState();
}

class _LanguageMenuEntryState extends State<_LanguageMenuEntry> {
  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final dark = widget.dark;
    final selectedBg = dark ? const Color(0xFF283148) : const Color(0xFFEEF0FF);
    final hoverBg = dark ? const Color(0xFF232B3E) : const Color(0xFFF4F5FF);
    final activeText = dark ? const Color(0xFFA5B4FC) : const Color(0xFF5347EE);
    final normalText = dark ? const Color(0xFFF1F5F9) : const Color(0xFF131B2E);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Material(
        color: selected ? selectedBg : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: selected ? Colors.transparent : hoverBg,
          focusColor: hoverBg,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () => Navigator.pop<String>(context, widget.code),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LanguageFlagBadge(code: widget.code, size: 20),
                    const SizedBox(width: 9),
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? activeText : normalText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? (dark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E7FF))
                            : (dark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        widget.tag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: selected
                              ? activeText
                              : (dark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                if (selected)
                  Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: dark
                        ? const Color(0xFFA5B4FC)
                        : const Color(0xFF635BFF),
                  )
                else
                  const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 内嵌式 6 语种语言选择器，带彩色国旗圆章，用于设置页与手机「更多」页直接切换。
class LanguageInlineSelector extends StatelessWidget {
  /// 创建一个带彩色国旗徽章的 6 语种语言选择器。
  const LanguageInlineSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return ValueListenableBuilder<String>(
      valueListenable: AppLocale.current,
      builder: (context, lang, _) {
        final currentCode = AppLocale.normalize(lang);
        Widget chip(String code, String label) {
          final selected = currentCode == code;
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            focusColor: Colors.transparent,
            hoverColor: Colors.transparent,
            onTap: () => AppLocale.setLang(code),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: selected
                    ? (dark ? const Color(0xFF283148) : Colors.white)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: selected
                    ? Border.all(color: scheme.primary.withAlpha(90))
                    : Border.all(color: Colors.transparent),
                boxShadow: selected && !dark
                    ? const [
                        BoxShadow(
                          color: Color(0x12131B2E),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LanguageFlagBadge(code: code, size: 18),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: dark
                ? scheme.surfaceContainerHighest
                : const Color(0xFFF2F3FF),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: scheme.outlineVariant.withAlpha(120)),
          ),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: AppLocale.supported
                .map((item) => chip(item.code, item.label))
                .toList(growable: false),
          ),
        );
      },
    );
  }
}
