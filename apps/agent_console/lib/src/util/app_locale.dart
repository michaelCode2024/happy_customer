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

  /// 各界面语言对应的展示币种与对美元参考汇率表。
  static const Map<
      String,
      ({
        String code,
        String symbol,
        double rateFromUsd,
        bool zeroDecimals,
      })> _currencyByLang = {
    'en': (code: 'USD', symbol: '\$', rateFromUsd: 1.0, zeroDecimals: false),
    'zh': (code: 'CNY', symbol: '¥', rateFromUsd: 7.25, zeroDecimals: false),
    'es': (code: 'EUR', symbol: '€', rateFromUsd: 0.92, zeroDecimals: false),
    'ja': (code: 'JPY', symbol: '¥', rateFromUsd: 152.0, zeroDecimals: true),
    'ko': (code: 'KRW', symbol: '₩', rateFromUsd: 1400.0, zeroDecimals: true),
    'pt': (code: 'BRL', symbol: 'R\$', rateFromUsd: 5.80, zeroDecimals: false),
  };

  /// 返回当前界面语言对应的币种代码、符号与对美元汇率配置。
  static ({String code, String symbol, double rateFromUsd, bool zeroDecimals})
      get currencySpec =>
          _currencyByLang[current.value] ?? _currencyByLang['en']!;

  /// 返回当前界面语言对应的三位币种代码（如 `USD`、`CNY`）。
  static String get currencyCode => currencySpec.code;

  /// 返回当前界面语言对应的货币符号（如 `\$`、`¥`、`€`、`₩`、`R\$`）。
  static String get currencySymbol => currencySpec.symbol;

  /// 按当前界面语言将美元基准价换算并格式化为本地货币金额字符串。
  ///
  /// 人民币、欧元、日元、韩元、巴西雷亚尔等非美元币种在金额较大或零小数货币下
  /// 自动取整，避免出现琐碎小数位。
  static String formatLocalFromUsd(double usdAmount,
      {bool roundLargeWhole = true}) {
    final spec = currencySpec;
    final converted = usdAmount * spec.rateFromUsd;
    if (spec.code == 'USD') {
      return '${spec.symbol}${_formatGroupedDecimal(converted, maxDecimals: 2)}';
    }
    if (spec.zeroDecimals || (roundLargeWhole && converted.abs() >= 100)) {
      return '${spec.symbol}${_formatGroupedInt(converted.round())}';
    }
    return '${spec.symbol}${_formatGroupedDecimal(converted, maxDecimals: 2)}';
  }

  /// 将美元或等值稳定币金额格式化为带千分位分隔符的紧凑数字字符串。
  static String formatUsdtAmount(double usdAmount) =>
      _formatGroupedDecimal(usdAmount, maxDecimals: 2);

  /// 将整数格式化为千分位逗号分隔字符串。
  static String _formatGroupedInt(int value) {
    final neg = value < 0;
    final raw = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(raw[i]);
    }
    return neg ? '-$buf' : '$buf';
  }

  /// 将浮点数格式化为千分位分隔且去除末尾多余零的字符串。
  static String _formatGroupedDecimal(double value, {int maxDecimals = 2}) {
    final fixed = value.toStringAsFixed(maxDecimals);
    final parts = fixed.split('.');
    final intVal = int.tryParse(parts[0]) ?? 0;
    final intStr = _formatGroupedInt(intVal);
    if (parts.length < 2) return intStr;
    var frac = parts[1].replaceFirst(RegExp(r'0+$'), '');
    if (frac.isEmpty) return intStr;
    return '$intStr.$frac';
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

  static const Map<String, Map<String, String>> _subLabels = {
    'zh': {
      'en': '英语',
      'zh': '',
      'es': '西班牙语',
      'ja': '日语',
      'ko': '韩语',
      'pt': '葡萄牙语',
    },
    'en': {
      'en': '',
      'zh': 'Chinese',
      'es': 'Spanish',
      'ja': 'Japanese',
      'ko': 'Korean',
      'pt': 'Portuguese',
    },
    'es': {
      'en': 'Inglés',
      'zh': 'Chino',
      'es': '',
      'ja': 'Japonés',
      'ko': 'Coreano',
      'pt': 'Portugués',
    },
    'ja': {
      'en': '英語',
      'zh': '中国語',
      'es': 'スペイン語',
      'ja': '',
      'ko': '韓国語',
      'pt': 'ポルトガル語',
    },
    'ko': {
      'en': '영어',
      'zh': '중국어',
      'es': '스페인어',
      'ja': '일본어',
      'ko': '',
      'pt': '포르투갈어',
    },
    'pt': {
      'en': 'Inglês',
      'zh': 'Chinês',
      'es': 'Espanhol',
      'ja': 'Japonês',
      'ko': 'Coreano',
      'pt': '',
    },
  };

  /// 返回目标语种在当前界面语言下的副标签名称；若与主标签同语种则返回空串。
  static String subLabel(String targetCode, [String? uiLang]) {
    final active = normalize(uiLang ?? current.value);
    final target = normalize(targetCode);
    return _subLabels[active]?[target] ?? '';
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
    'Agent Sign In': 'Acceder como Agente',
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
    'Billing': 'Facturación',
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
    'FREE': 'GRATIS',
    'PRO': 'PRO',
    'CLOUD': 'NUBE',
    'PRIVATE': 'PRIVADO',
    'Away': 'Ausente',
    'Notification Center': 'Centro de notificaciones',
    'Desktop & Alert Settings': 'Ajustes de alertas y sonido',
    'All': 'Todos',
    'Unread': 'No leídos',
    'Mark all read': 'Marcar todo leído',
    'Mute 1h': 'Silenciar 1h',
    'DND On · Turn Off': 'No molestar · Desactivar',
    'Sound: On': 'Sonido: Activo',
    'Sound: Off': 'Sonido: Inactivo',
    'Push: On': 'Aviso: Activo',
    'Push: Off': 'Aviso: Inactivo',
    'Send Test Alert': 'Enviar alerta de prueba',
    'AI Live Test Bench': 'Banco de pruebas IA',
    'Check Match (Free)': 'Solo coincidencia (Gratis)',
    'AI Simulated Reply': 'Respuesta simulada IA',
    'Submitting...': 'Enviando...',
    'Loading data...': 'Cargando datos...',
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
    ' · Internal Note': ' · Nota interna',
    '\$titleName Messages': 'Mensajes de \$titleName',
    '\${assigned.length} assigned agents': '\${assigned.length} agentes asignados',
    '\${widget.inboxName} · Conversations': '\${widget.inboxName} · Conversaciones',
    '/ mo': '/ mes',
    '/ yr': '/ año',
    '12 mo': '12 meses',
    '15% annual discount applied': '15% de descuento anual aplicado',
    '2-Way Telegram Support Bridge': 'Puente de soporte bidireccional Telegram',
    'AI Services': 'Servicios IA',
    'Access URL': 'URL de acceso',
    'Action': 'Acción',
    'Active Seats': 'Asientos activos',
    'Add Item': 'Añadir elemento',
    'Add the bot as admin to your support group; enable Topics if needed.': 'Añade el bot como administrador a tu grupo de soporte; activa Temas si es necesario.',
    'Add to Support Group': 'Añadir al grupo de soporte',
    'Annual -15%': 'Anual -15%',
    'Anonymous chat works out of the box. Upgrade to Enterprise for signed user identity.': 'El chat anónimo funciona de inmediato. Actualiza a Enterprise para identidad de usuario firmada.',
    'Appearance Requires Upgrade': 'Apariencia requiere actualización',
    'Approx.': 'Aprox.',
    'iOS & Apps': 'iOS / Apps',
    'Assets': 'Recursos',
    'Assign Support Agents': 'Asignar agentes de soporte',
    'Assistant': 'Asistente',
    'Audit platform operations and quota changes': 'Auditar operaciones de plataforma y cambios de cuota',
    'Authenticated Visitor Identity': 'Identidad de visitante autenticada',
    'Auto-reply is paused; message goes to agents.': 'La respuesta automática está pausada; el mensaje pasa a los agentes.',
    'Bottom Custom Menu': 'Menú inferior personalizado',
    'Checkout URL copied': 'URL de pago copiada',
    'Click launcher button to open chat': 'Haz clic en el botón flotante para abrir el chat',
    'Configure menu': 'Configurar menú',
    'Configure service settings, AI, and security': 'Configurar servicio, IA y seguridad',
    'Connecting you to an agent.': 'Conectándote con un agente.',
    'Contact Support': 'Contactar soporte',
    'Create Bot': 'Crear Bot',
    'Create Key': 'Crear clave',
    'Create a bot via @BotFather and copy the Bot Token.': 'Crea un bot con @BotFather y copia el Bot Token.',
    'Create an isolated topic thread per visitor in Telegram supergroups.': 'Crea un hilo de tema aislado por visitante en supergrupos de Telegram.',
    'Credentials': 'Credenciales',
    'Current': 'Actual',
    'Dedicated server · Unlimited seats': 'Servidor dedicado · Asientos ilimitados',
    'Description': 'Descripción',
    'Direct mobile web link': 'Enlace web móvil directo',
    'Discard & Switch': 'Descartar y cambiar',
    'Dismiss': 'Ocultar',
    'Displayed in new conversations with title, description and action.': 'Se muestra en conversaciones nuevas con título, descripción y acción.',
    'Edit Item': 'Editar elemento',
    'Edits sync live. Click questions, cards, links or type below to test.': 'Los cambios se sincronizan en vivo. Haz clic en preguntas, tarjetas o escribe abajo para probar.',
    'Embed inside native App': 'Incrustar en App nativa',
    'Embed snippet copied to clipboard': 'Código de inserción copiado al portapapeles',
    'Enable Forum Topics': 'Activar temas de foro',
    'Enter the Chat ID, click Save & Connect, then send a test message.': 'Ingresa el Chat ID, haz clic en Guardar y conectar, y envía un mensaje de prueba.',
    'Enterprise Active': 'Enterprise activo',
    'Enterprise Only': 'Solo Enterprise',
    'Enterprise PRO': 'Enterprise PRO',
    'Fallback': 'Respaldo',
    'Flexible monthly billing · upgrade anytime': 'Facturación mensual flexible · actualiza cuando quieras',
    'Floating widget on site': 'Widget flotante en el sitio',
    'Got it': 'Entendido',
    'Group chat: issue short-lived member tickets from your backend.': 'Chat grupal: emite tickets de miembro de corta duración desde tu backend.',
    'H5': 'H5 móvil',
    'Hello, how does this work?': 'Hola, ¿cómo funciona esto?',
    'Hi there! How can we help you today?': '¡Hola! ¿En qué podemos ayudarte hoy?',
    'Hide password': 'Ocultar contraseña',
    'Image URL (optional)': 'URL de imagen (opcional)',
    'Inbox: ': 'Bandeja: ',
    'Inspect tenant workspaces, usage, and platform activity': 'Inspeccionar espacios de trabajo, uso y actividad',
    'Install Code': 'Código de instalación',
    'Instant RAG drafts from your knowledge base.': 'Borradores RAG instantáneos desde tu base de conocimiento.',
    'Instant USDT · USDC Activation': 'Activación instantánea USDT · USDC',
    'Issue short-lived visitor identity tickets from your backend to bind logged-in users.': 'Emite tickets de identidad de corta duración desde tu backend para vincular usuarios.',
    'Item': 'Elemento',
    'Item Reply': 'Respuesta rápida',
    'Keep Editing': 'Seguir editando',
    'Keyword': 'Palabra clave',
    'Language': 'Idioma',
    'Link': 'Enlace',
    'List': 'Lista',
    'Listening for on-chain payment automatically · Overpaid amount extends validity': 'Detectando pago on-chain automáticamente · El excedente extiende la vigencia',
    'Live omnichannel inbox & AI assist': 'Bandeja omnicanal en vivo y asistencia IA',
    'Load More': 'Cargar más',
    'Logs': 'Registros',
    'Manage plans, team seats, inboxes, assets, and audit logs': 'Gestionar planes, equipo, bandejas, recursos y registros',
    'Manage platform administrator profile and security': 'Gestionar perfil y seguridad del administrador',
    'Manage tenant plans, quotas, and expirations': 'Gestionar planes, cuotas y vencimientos de inquilinos',
    'Manage tenant workspaces & policies.': 'Gestionar espacios de trabajo y políticas.',
    'Manage tenant workspaces, agent seats, and service status': 'Gestionar espacios, agentes y estado del servicio',
    'Manage workspace configuration and service status.': 'Gestionar configuración del espacio y estado del servicio.',
    'Managed Cloud': 'Nube gestionada',
    'Management': 'Gestión',
    'Matched · \$ruleTitle': 'Coincidencia · \$ruleTitle',
    'Menu': 'Menú',
    'Message recalled': 'Mensaje retirado',
    'Minimize widget': 'Minimizar widget',
    'Mobile apps': 'Apps móviles',
    'Modern support hub connecting web widgets, H5, and 2-way Telegram threads with AI knowledge drafts.': 'Centro de soporte moderno que conecta widgets web, H5 e hilos bidireccionales de Telegram con borradores IA.',
    'Monthly': 'Mensual',
    'Monthly AI Replies': 'Respuestas IA mensuales',
    'Monthly Messages': 'Mensajes mensuales',
    'Multi-Tenant': 'Multitenant',
    'Multi-chain USDT/USDC settlement; validity extends automatically upon confirmation': 'Liquidación multicadena USDT/USDC; la vigencia se extiende automáticamente al confirmar',
    'Muted': 'Silenciado',
    'Need custom seats or dedicated deployment? Contact KeenChat Support': '¿Necesitas asientos personalizados o despliegue dedicado? Contacta a soporte de KeenChat',
    'Need help?': '¿Necesitas ayuda?',
    'New Tenant': 'Nuevo inquilino',
    'New here? Start 7-day free trial': '¿Nuevo aquí? Inicia una prueba gratis de 7 días',
    'No API keys yet': 'Aún no hay claves API',
    'No Fallback': 'Sin respaldo',
    'No agents yet': 'Aún no hay agentes',
    'No conversations yet': 'Aún no hay conversaciones',
    'No expiration': 'Sin vencimiento',
    'No inbox yet.': 'Aún no hay bandeja. Crea una en Gestión → Bandejas.',
    'No items configured yet.': 'Aún no hay elementos configurados.',
    'No keyword matched and no fallback configured.': 'No coincidió ninguna palabra clave ni hay respaldo configurado.',
    'No messages yet': 'Aún no hay mensajes',
    'No subscription orders yet': 'Aún no hay órdenes de suscripción',
    'Notifications · \$_unread unread': 'Notificaciones · \$_unread sin leer',
    'OR WORKSPACE CREDENTIALS': 'O CREDENCIALES DEL ESPACIO',
    'Offline Reply': 'Respuesta sin conexión',
    'Omnichannel': 'Omnicanal',
    'On-chain payment confirmed. Plan activated.': 'Pago on-chain confirmado. Plan activado.',
    'One account for your': 'Una cuenta para tu',
    'Open Checkout': 'Abrir pasarela de pago',
    'Open Integrations': 'Abrir integraciones',
    'Open Link': 'Abrir enlace',
    'Open widget': 'Abrir widget',
    'Opens URL: \$value': 'Abre URL: \$value',
    'Opens configured URL': 'Abre la URL configurada',
    'Order': 'Orden',
    'Order No': 'N.º de orden',
    'Orders appear here once you complete a checkout above': 'Las órdenes aparecerán aquí cuando completes un pago arriba',
    'Organization': 'Organización',
    'Overview': 'Resumen',
    'Paid': 'Pagado',
    'Password (min 8 chars)': 'Contraseña (mín. 8 caracteres)',
    'Password must be at least 8 characters': 'La contraseña debe tener al menos 8 caracteres',
    'Checkout Ready': 'Caja de pago lista',
    'Checkout Order Ready · Complete Payment': 'Orden lista · Completa el pago',
    'Pending': 'Pendiente',
    'Plans': 'Planes',
    'Plans & Billing': 'Planes y facturación',
    'Plans & Quotas': 'Planes y cuotas',
    'Platform & Tenant Ops': 'Operaciones de plataforma',
    'Platform Settings': 'Configuración de plataforma',
    'Please enter a valid email': 'Ingresa un correo válido',
    'Please enter a workspace name': 'Ingresa un nombre de espacio',
    'Please enter password': 'Ingresa la contraseña',
    'Please enter server URL': 'Ingresa la URL del servidor',
    'Please enter username': 'Ingresa el usuario',
    'Please enter valid title and http/https URLs': 'Ingresa un título y URLs http/https válidas',
    'Please enter workspace slug': 'Ingresa el identificador del espacio',
    'Please enter your email': 'Ingresa tu correo',
    'Preferences': 'Preferencias',
    'Preset reply sent': 'Respuesta predefinida enviada',
    'Profile & Preferences': 'Perfil y preferencias',
    'Purchase This Plan': 'Comprar este plan',
    'Push visitor messages to Telegram and reply directly back in real time.': 'Envía mensajes de visitantes a Telegram y responde directamente en tiempo real.',
    'Quota & Health': 'Cuotas y estado',
    'Realtime connected, new messages arrive instantly': 'Tiempo real conectado, los mensajes llegan al instante',
    'Realtime disconnected, retrying automatically': 'Tiempo real desconectado, reintentando automáticamente',
    'Receive real-time message and delivery events on your server.': 'Recibe eventos de mensajes y entregas en tiempo real en tu servidor.',
    'Received Reply': 'Respuesta recibida',
    'Recent subscription checkout orders and settlement status': 'Órdenes recientes de suscripción y estado de liquidación',
    'Recommended': 'Recomendado',
    'Refresh': 'Actualizar',
    'Renew Current Plan': 'Renovar plan actual',
    'Reply': 'Respuesta',
    'Reply Content': 'Contenido de respuesta',
    'Resolved': 'Resuelto',
    'Review active quotas, upgrade or renew with USDT/USDC, and track billing history': 'Revisa cuotas activas, actualiza o renueva con USDT/USDC y consulta tu historial',
    'Rich Cards': 'Tarjetas enriquecidas',
    'Save & Verify': 'Guardar y verificar',
    'Saved & registered Telegram 2-way Webhook!': '¡Guardado y Webhook bidireccional de Telegram registrado!',
    'Saved (\$_tgMaskedToken) — leave blank to keep': 'Guardado (\$_tgMaskedToken) — déjalo vacío para mantenerlo',
    'Saved and live for new visitors': 'Guardado y activo para nuevos visitantes',
    'Secure sign-in for authorized accounts.': 'Inicio de sesión seguro para cuentas autorizadas.',
    'Select Language': 'Seleccionar idioma',
    'Select agents authorized to handle conversations for this inbox.': 'Selecciona los agentes autorizados para atender esta bandeja.',
    'Selected item': 'Elemento seleccionado',
    'Self-Hosted Kit': 'Kit autohospedado',
    'Self-Serve Upgrade & Renewal': 'Actualización y renovación',
    'Send Reply': 'Enviar respuesta',
    'Send test message': 'Enviar mensaje de prueba',
    'Server Connection': 'Conexión del servidor',
    'Server URL': 'URL del servidor',
    'Service Card': 'Tarjeta de servicio',
    'Service Links': 'Enlaces de servicio',
    'Service Subtitle': 'Subtítulo del servicio',
    'Shared across Web, H5 and App, synced with Automation Smart Menu.': 'Compartido entre Web, H5 y App, sincronizado con el menú inteligente.',
    'Show password': 'Mostrar contraseña',
    'Shown above the visitor composer for quick replies or handoff.': 'Se muestra sobre el cuadro de texto del visitante para respuestas rápidas o transferencia.',
    'Sign in quickly with your linked Google account.': 'Inicia sesión rápido con tu cuenta de Google vinculada.',
    'Sign in to Console': 'Iniciar sesión en Consola',
    'Sign in with an authorized account.': 'Inicia sesión con una cuenta autorizada.',
    'Sign in with your linked Google account in one click, or enter your workspace slug, username, and password.': 'Inicia sesión en un clic con tu Google vinculado, o ingresa el identificador de espacio, usuario y contraseña.',
    'Sign-In Help': 'Ayuda de acceso',
    'Signing in…': 'Iniciando sesión…',
    'Sim: Offline': 'Sim: Sin conexión',
    'Sim: Online': 'Sim: En línea',
    'Sound alerts muted · tap to enable or configure': 'Alertas de sonido silenciadas · toca para activar o configurar',
    'Sound alerts on · tap to mute or configure': 'Alertas de sonido activadas · toca para silenciar o configurar',
    'Start Free Trial & Get Embed Code': 'Iniciar prueba gratis y obtener código',
    'Starter': 'Inicial',
    'Status & Setup Guide': 'Estado y guía de configuración',
    'Subscribe Now': 'Suscribirse ahora',
    'Subscription & Renewal Orders': 'Órdenes de suscripción y renovación',
    'Suggested Questions': 'Preguntas sugeridas',
    'Support': 'Soporte',
    'Switching inbox will discard unsaved window changes.': 'Cambiar de bandeja descartará los cambios sin guardar.',
    'Syncing': 'Sincronizando',
    'Target Chat / Group ID': 'ID de chat o grupo destino',
    'Target URL': 'URL destino',
    'Telegram Bridge Active': 'Puente Telegram activo',
    'Telegram Bridge Paused': 'Puente Telegram pausado',
    'Telegram configuration saved': 'Configuración de Telegram guardada',
    'Tenants': 'Inquilinos',
    'Tenants & Accounts': 'Inquilinos y cuentas',
    'Test Handoff': 'Probar transferencia',
    'Test Msg': 'Mensaje prueba',
    'Test message sent to your Telegram!': '¡Mensaje de prueba enviado a tu Telegram!',
    'Title': 'Título',
    'Today 09:41': 'Hoy 09:41',
    'Track live seats & AI usage telemetry.': 'Monitorea asientos activos y uso de IA en tiempo real.',
    'Trial ends': 'Fin de prueba',
    'Trial · Upgrade': 'Prueba · Actualizar',
    'Type to test reply…': 'Escribe para probar la respuesta…',
    'Typically replies in 1 min': 'Suele responder en 1 min',
    'Typically replies in a minute': 'Suele responder en un minuto',
    'Unassigned': 'Sin asignar',
    'Unlimited seats · Fully managed cloud': 'Asientos ilimitados · Nube totalmente gestionada',
    'Unsaved Changes': 'Cambios sin guardar',
    'Upgrade to Flagship or Enterprise to customize quick links, rich cards and menus.': 'Actualiza a Flagship o Enterprise para personalizar enlaces rápidos, tarjetas y menús.',
    'Upgrade to This Tier': 'Actualizar a este plan',
    'Uses current cloud origin by default': 'Usa el origen cloud actual por defecto',
    'Valid until': 'Válido hasta',
    'View Details': 'Ver detalles',
    'View History': 'Ver historial',
    'Visitor': 'Visitante',
    'Waiting for a human agent to join…': 'Esperando a que se una un agente humano…',
    'Web': 'Web',
    'Web, H5 & Telegram 2-way live sync.': 'Sincronización bidireccional en vivo para Web, H5 y Telegram.',
    'Webhook URL': 'URL del Webhook',
    'Webhooks': 'Webhooks',
    'Welcome Rich Cards': 'Tarjetas de bienvenida',
    'Welcome back. Sign in to assist your customers.': 'Bienvenido de nuevo. Inicia sesión para atender a tus clientes.',
    'Welcome to \$_displayTitle': 'Bienvenido a \$_displayTitle',
    'Window Identity & Team': 'Identidad de ventana y equipo',
    'Work Email': 'Correo laboral',
    'Workspace': 'Espacio',
    'Workspace / Site Name': 'Nombre del espacio / sitio',
    'Workspace Account': 'Cuenta del espacio',
    'Workspace Seats & Billing': 'Asientos y facturación',
    'Workspace Slug': 'Identificador del espacio',
    'Your 7-day trial is active (1 seat, 100 messages/mo, 20 AI replies). Paste the snippet before </body> on your site to test live chat immediately:': 'Tu prueba de 7 días está activa (1 asiento, 100 mensajes/mes, 20 respuestas IA). Pega este código antes de </body> en tu sitio para probar el chat en vivo ahora:',
    'agent': 'agente',
    'e.g. My Brand Site': 'ej. Mi Sitio Oficial',
    'e.g. demo': 'ej. demo',
    'kitspry.com': 'kitspry.com',
    'mo': 'mes',
    'name@company.com': 'nombre@empresa.com',
    '· Manage': '· Gestionar',
    'Other sign-in methods': 'Otros métodos de acceso',
    'Trial': 'Prueba',
    'Growth': 'Crecimiento',
    'Enterprise': 'Empresarial',
    'Team Monthly Plan': 'Plan Mensual de Equipo',
    'Managed Cloud (Annual)': 'Cloud Administrado (Anual)',
    'Private VPS (Annual)': 'VPS Privado (Anual)',
    'Flexible monthly billing · fast team onboarding': 'Suscripción mensual flexible · arranque rápido para equipos',
    'Web/H5 live chat, AI knowledge base & Open API': 'Chat en vivo Web/H5 + base de conocimiento IA y API abierta',
    'Instant Telegram notifications & 2-way replies': 'Notificaciones en vivo y respuesta bidireccional en Telegram',
    'Unlimited seats · \$0 per-seat tax (~\$66.6/mo)': 'Asientos ilimitados · €0 por agente (~€23/mes)',
    '24/7 AI Knowledge Base Auto-Reply & Agent Copilot': 'Atención IA 24/7 con base de conocimiento + copiloto',
    '2-Way Telegram live replies & up to 3 domains': 'Respuestas bidireccionales en Telegram y hasta 3 dominios',
    'Dedicated Private VPS deployment · 100% data ownership': 'Despliegue en servidor dedicado · 100% soberanía de datos',
    'Unlimited seats & domains · Verified Visitor SSO': 'Asientos y dominios ilimitados · SSO verificado de visitantes',
    '100% White-Label, S3 storage & dedicated onboarding': 'Marca blanca total, archivo S3 y soporte de entrega 1 a 1',
  },
  'ja': {
    'AI Service Desk': 'AI サポートデスク',
    'AI Support & Console': 'AI サポート＆管理画面',
    'AI Support Workspace · Online': 'AI サポートワークスペース · オンライン',
    'Agent Workspace': 'オペレーター画面',
    'Console': '管理画面',
    'Console · Sign In': '管理画面 · ログイン',
    'Agent Sign In': 'オペレーターログイン',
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
    'Billing': '契約・請求',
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
    'FREE': '無料版',
    'PRO': 'プロ版',
    'CLOUD': 'クラウド版',
    'PRIVATE': '専用版',
    'Away': '離席中',
    'Notification Center': '通知センター',
    'Desktop & Alert Settings': 'デスクトップ通知とサウンド設定',
    'All': 'すべて',
    'Unread': '未読',
    'Mark all read': 'すべて既読',
    'Mute 1h': '1時間ミュート',
    'DND On · Turn Off': 'ミュート中 · 解除',
    'Sound: On': 'サウンド: オン',
    'Sound: Off': 'サウンド: オフ',
    'Push: On': 'バックグラウンド通知: オン',
    'Push: Off': 'バックグラウンド通知: オフ',
    'Send Test Alert': 'テスト通知を送信',
    'AI Live Test Bench': 'AI 応答テスト',
    'Check Match (Free)': 'ヒット確認（無料）',
    'AI Simulated Reply': 'AI 模擬回答',
    'Submitting...': '送信中…',
    'Loading data...': '読み込み中…',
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
    ' · Internal Note': ' · 内部メモ',
    '\$titleName Messages': '\$titleName のメッセージ',
    '\${assigned.length} assigned agents': '\${assigned.length} 名の担当エージェント',
    '\${widget.inboxName} · Conversations': '\${widget.inboxName} · 会話履歴',
    '/ mo': '/ 月',
    '/ yr': '/ 年',
    '12 mo': '12か月',
    '15% annual discount applied': '年払い15%割引適用済み',
    '2-Way Telegram Support Bridge': 'Telegram 双方向サポート連携',
    'AI Services': 'AI サービス',
    'Access URL': 'アクセス URL',
    'Action': 'アクション',
    'Active Seats': 'アクティブ席数',
    'Add Item': '項目を追加',
    'Add the bot as admin to your support group; enable Topics if needed.': 'サポートグループに Bot を管理者として追加し、必要に応じてトピックを有効にしてください。',
    'Add to Support Group': 'サポートグループに追加',
    'Annual -15%': '年払い -15%',
    'Anonymous chat works out of the box. Upgrade to Enterprise for signed user identity.': '匿名チャットはすぐ利用できます。署名付きユーザー認証には Enterprise へアップグレードしてください。',
    'Appearance Requires Upgrade': '外観のカスタマイズにはアップグレードが必要です',
    'Approx.': '約',
    'iOS & Apps': 'iOS / アプリ',
    'Assets': 'チーム素材',
    'Assign Support Agents': '担当エージェントを割り当て',
    'Assistant': 'アシスタント',
    'Audit platform operations and quota changes': 'プラットフォーム操作とクォータ変更を監査',
    'Authenticated Visitor Identity': 'ログイン済み訪問者認証',
    'Auto-reply is paused; message goes to agents.': '自動応答は一時停止中です。メッセージは担当者へ送信されます。',
    'Bottom Custom Menu': '下部カスタムメニュー',
    'Checkout URL copied': '決済 URL をコピーしました',
    'Click launcher button to open chat': '右下のチャットボタンをクリックして開きます',
    'Configure menu': 'メニューを設定',
    'Configure service settings, AI, and security': 'サービス設定・AI・セキュリティを管理',
    'Connecting you to an agent.': '担当者におつなぎしています。',
    'Contact Support': 'サポートに連絡',
    'Create Bot': 'Bot を作成',
    'Create Key': 'キーを作成',
    'Create a bot via @BotFather and copy the Bot Token.': '@BotFather で Bot を作成し、Bot Token をコピーします。',
    'Create an isolated topic thread per visitor in Telegram supergroups.': 'Telegram スーパーグループで訪問者ごとに独立したトピックを作成します。',
    'Credentials': 'アカウント',
    'Current': '現在のプラン',
    'Dedicated server · Unlimited seats': '専用サーバー · 席数無制限',
    'Description': '説明',
    'Direct mobile web link': 'モバイル Web 直接リンク',
    'Discard & Switch': '破棄して切り替え',
    'Dismiss': '閉じる',
    'Displayed in new conversations with title, description and action.': '新規会話の開始時にタイトル・説明・ボタン付きで表示されます。',
    'Edit Item': '項目を編集',
    'Edits sync live. Click questions, cards, links or type below to test.': '編集はリアルタイムで反映されます。質問やカードをクリックするか入力して試せます。',
    'Embed inside native App': 'ネイティブアプリ内に埋め込み',
    'Embed snippet copied to clipboard': '埋め込みコードをクリップボードにコピーしました',
    'Enable Forum Topics': 'フォーラムトピックを有効化',
    'Enter the Chat ID, click Save & Connect, then send a test message.': 'Chat ID を入力して「保存して接続」を押し、テストメッセージを送信してください。',
    'Enterprise Active': 'Enterprise 有効',
    'Enterprise Only': 'Enterprise 限定',
    'Enterprise PRO': 'Enterprise PRO',
    'Fallback': 'フォールバック',
    'Flexible monthly billing · upgrade anytime': '柔軟な月払い · いつでもアップグレード可能',
    'Floating widget on site': 'サイト上のフローティングウィジェット',
    'Got it': '了解しました',
    'Group chat: issue short-lived member tickets from your backend.': 'グループチャット：バックエンドから短期メンバーチケットを発行します。',
    'H5': 'モバイル H5',
    'Hello, how does this work?': 'こんにちは、これはどのように使いますか？',
    'Hi there! How can we help you today?': 'こんにちは！本日はどのようなご用件でしょうか？',
    'Hide password': 'パスワードを隠す',
    'Image URL (optional)': '画像 URL（任意）',
    'Inbox: ': '受信トレイ: ',
    'Inspect tenant workspaces, usage, and platform activity': 'テナント環境・利用量・プラットフォーム状況を確認',
    'Install Code': '設置コード',
    'Instant RAG drafts from your knowledge base.': 'ナレッジベースから即座に AI 返信案を生成します。',
    'Instant USDT · USDC Activation': 'USDT · USDC 即時有効化',
    'Issue short-lived visitor identity tickets from your backend to bind logged-in users.': 'バックエンドから短期訪問者チケットを発行し、ログイン済みユーザーを連携します。',
    'Item': '項目',
    'Item Reply': '定型返信',
    'Keep Editing': '編集を続ける',
    'Keyword': 'キーワード一致',
    'Language': '言語',
    'Link': 'リンクを開く',
    'List': '通常価格',
    'Listening for on-chain payment automatically · Overpaid amount extends validity': 'オンチェーン着金を自動監視中 · 過払い分は有効期限に自動加算されます',
    'Live omnichannel inbox & AI assist': 'リアルタイム統合受信箱 & AI アシスト',
    'Load More': 'さらに読み込む',
    'Logs': '操作ログ',
    'Manage plans, team seats, inboxes, assets, and audit logs': 'プラン・チーム席・受信箱・素材・監査ログを一括管理',
    'Manage platform administrator profile and security': 'プラットフォーム管理者のプロフィールとセキュリティを管理',
    'Manage tenant plans, quotas, and expirations': 'テナントのプラン・クォータ・有効期限を管理',
    'Manage tenant workspaces & policies.': 'テナント環境と権限ポリシーを管理します。',
    'Manage tenant workspaces, agent seats, and service status': 'テナント環境・担当席・サービス稼働状況を管理',
    'Manage workspace configuration and service status.': 'ワークスペース設定とサービス稼働状況を管理します。',
    'Managed Cloud': 'マネージドクラウド',
    'Management': '企業管理',
    'Matched · \$ruleTitle': '一致 · \$ruleTitle',
    'Menu': 'メニュー',
    'Message recalled': 'メッセージを取り消しました',
    'Minimize widget': 'ウィジェットを最小化',
    'Mobile apps': 'モバイルアプリ',
    'Modern support hub connecting web widgets, H5, and 2-way Telegram threads with AI knowledge drafts.': 'Web ウィジェット・H5・Telegram 双方向スレッドを AI ナレッジ下書きでつなぐ次世代サポートハブ。',
    'Monthly': '月払い',
    'Monthly AI Replies': '月間 AI 返信数',
    'Monthly Messages': '月間メッセージ数',
    'Multi-Tenant': 'マルチテナント',
    'Multi-chain USDT/USDC settlement; validity extends automatically upon confirmation': 'マルチチェーン USDT/USDC 決済に対応、承認後に有効期限が自動延長されます',
    'Muted': 'ミュート',
    'Need custom seats or dedicated deployment? Contact KeenChat Support': 'カスタム席数や専用環境をご希望ですか？KeenChat サポートまでご連絡ください',
    'Need help?': 'お困りですか？',
    'New Tenant': '新規テナント',
    'New here? Start 7-day free trial': '初めての方はこちら：7日間無料トライアルを開始',
    'No API keys yet': 'API キーがありません',
    'No Fallback': 'フォールバック未設定',
    'No agents yet': 'メンバーがいません',
    'No conversations yet': 'このチャネルの会話はまだありません',
    'No expiration': '無期限',
    'No inbox yet.': '受信トレイがありません。企業管理から作成してください。',
    'No items configured yet.': '項目が未設定です。右上から追加できます。',
    'No keyword matched and no fallback configured.': 'キーワードに一致せず、フォールバック応答も未設定です。',
    'No messages yet': 'メッセージはまだありません',
    'No subscription orders yet': '購読注文履歴はまだありません',
    'Notifications · \$_unread unread': '通知センター · \$_unread 件未読',
    'OR WORKSPACE CREDENTIALS': 'またはワークスペースアカウント',
    'Offline Reply': 'オフライン応答',
    'Omnichannel': 'オムニチャネル',
    'On-chain payment confirmed. Plan activated.': 'オンチェーン決済が確認され、プランが有効化されました。',
    'One account for your': '1つのアカウントで',
    'Open Checkout': '決済ページを開く',
    'Open Integrations': '連携設定を開く',
    'Open Link': 'リンクを開く',
    'Open widget': 'ウィジェットを開く',
    'Opens URL: \$value': 'URL を開く: \$value',
    'Opens configured URL': '設定された URL を開きます',
    'Order': '注文',
    'Order No': '注文番号',
    'Orders appear here once you complete a checkout above': '上で決済を開始すると、ここに注文履歴が表示されます',
    'Organization': '組織管理',
    'Overview': '概要',
    'Paid': '支払い済み',
    'Password (min 8 chars)': 'パスワード（8文字以上）',
    'Password must be at least 8 characters': 'パスワードは8文字以上である必要があります',
    'Checkout Ready': '決済の準備完了',
    'Checkout Order Ready · Complete Payment': '決済準備完了 · お支払いを完了してください',
    'Pending': '支払い待ち',
    'Plans': 'プラン',
    'Plans & Billing': 'プランと請求',
    'Plans & Quotas': 'プランとクォータ',
    'Platform & Tenant Ops': 'プラットフォーム運用管理',
    'Platform Settings': 'プラットフォーム設定',
    'Please enter a valid email': '有効なメールアドレスを入力してください',
    'Please enter a workspace name': 'ワークスペース名を入力してください',
    'Please enter password': 'パスワードを入力してください',
    'Please enter server URL': 'サーバー URL を入力してください',
    'Please enter username': 'ユーザー名を入力してください',
    'Please enter valid title and http/https URLs': 'タイトルと有効な http/https URL を入力してください',
    'Please enter workspace slug': 'ワークスペース識別子を入力してください',
    'Please enter your email': 'メールアドレスを入力してください',
    'Preferences': '個人設定',
    'Preset reply sent': '定型応答を送信しました',
    'Profile & Preferences': 'プロフィールと表示設定',
    'Purchase This Plan': 'このプランを購入',
    'Push visitor messages to Telegram and reply directly back in real time.': '訪問者のメッセージを Telegram へ即時転送し、グループ内からそのまま返信できます。',
    'Quota & Health': 'クォータと稼働状況',
    'Realtime connected, new messages arrive instantly': 'リアルタイム接続済み・新着メッセージは即時届きます',
    'Realtime disconnected, retrying automatically': 'リアルタイム未接続・自動再接続中です',
    'Receive real-time message and delivery events on your server.': 'メッセージや配信ステータスのリアルタイムイベントをサーバーで受信します。',
    'Received Reply': '受信時自動応答',
    'Recent subscription checkout orders and settlement status': '最近のサブスクリプション注文と確定状況',
    'Recommended': 'おすすめ',
    'Refresh': '更新',
    'Renew Current Plan': '現在のプランを更新',
    'Reply': '返信内容',
    'Reply Content': '返信テキスト',
    'Resolved': '完了',
    'Review active quotas, upgrade or renew with USDT/USDC, and track billing history': '利用枠の確認、USDT/USDC でのアップグレード・更新、請求履歴を確認できます',
    'Rich Cards': 'リッチカード',
    'Save & Verify': '保存して接続テスト',
    'Saved & registered Telegram 2-way Webhook!': '保存して Telegram 双方向 Webhook を登録しました！',
    'Saved (\$_tgMaskedToken) — leave blank to keep': '保存済み (\$_tgMaskedToken) — 変更しない場合は空欄',
    'Saved and live for new visitors': '保存完了、新しい訪問者から即時反映されます',
    'Secure sign-in for authorized accounts.': '承認済みアカウント向けの安全なサインイン。',
    'Select Language': '言語を選択',
    'Select agents authorized to handle conversations for this inbox.': 'この受信トレイの対応を担当するエージェントを選択してください。',
    'Selected item': '選択された項目',
    'Self-Hosted Kit': 'セルフホスト版',
    'Self-Serve Upgrade & Renewal': 'セルフアップグレード・更新',
    'Send Reply': '返信を送信',
    'Send test message': 'テストメッセージを送信',
    'Server Connection': 'サーバー接続設定',
    'Server URL': 'サーバー URL',
    'Service Card': 'サービスカード',
    'Service Links': 'サービスリンク',
    'Service Subtitle': 'サービスサブタイトル',
    'Shared across Web, H5 and App, synced with Automation Smart Menu.': 'Web・H5・App で共通利用され、自動応答のスマートメニューと同期します。',
    'Show password': 'パスワードを表示',
    'Shown above the visitor composer for quick replies or handoff.': '訪問者の入力欄の上に表示され、定型質問や担当者への切替に使えます。',
    'Sign in quickly with your linked Google account.': '連携済みの Google アカウントですぐにログインできます。',
    'Sign in to Console': 'コンソールにログイン',
    'Sign in with an authorized account.': '承認済みアカウントでログインしてください。',
    'Sign in with your linked Google account in one click, or enter your workspace slug, username, and password.': '連携済み Google アカウントでワンクリックログイン、または識別子・ユーザー名・パスワードを入力してください。',
    'Sign-In Help': 'ログインヘルプ',
    'Signing in…': '認証中…',
    'Sim: Offline': '模擬: オフライン',
    'Sim: Online': '模擬: オンライン',
    'Sound alerts muted · tap to enable or configure': '通知音はミュート中 · タップして有効化または設定',
    'Sound alerts on · tap to mute or configure': '通知音オン · タップしてミュートまたは設定',
    'Start Free Trial & Get Embed Code': '無料トライアルを開始して埋め込みコードを取得',
    'Starter': 'スターター',
    'Status & Setup Guide': '接続状態と設定手順',
    'Subscribe Now': '今すぐ申し込む',
    'Subscription & Renewal Orders': '購読・更新の注文履歴',
    'Suggested Questions': 'よくある質問',
    'Support': 'サポート',
    'Switching inbox will discard unsaved window changes.': '受信トレイを切り替えると未保存の変更は破棄されます。',
    'Syncing': '接続中',
    'Target Chat / Group ID': '通知先グループ / Chat ID',
    'Target URL': 'リンク先 URL',
    'Telegram Bridge Active': 'Telegram 連携有効',
    'Telegram Bridge Paused': 'Telegram 連携停止中',
    'Telegram configuration saved': 'Telegram 設定を保存しました',
    'Tenants': 'テナント',
    'Tenants & Accounts': 'テナント・アカウント',
    'Test Handoff': '転送テスト',
    'Test Msg': 'テスト送信',
    'Test message sent to your Telegram!': 'Telegram にテストメッセージを送信しました！',
    'Title': 'タイトル',
    'Today 09:41': '今日 09:41',
    'Track live seats & AI usage telemetry.': '稼働中の席数と AI 利用状況をリアルタイムで追跡します。',
    'Trial ends': 'トライアル終了',
    'Trial · Upgrade': '体験版 · アップグレード',
    'Type to test reply…': '入力して応答をテスト…',
    'Typically replies in 1 min': '通常 1 分以内に返信',
    'Typically replies in a minute': '通常 1 分以内に返信',
    'Unassigned': '未割り当て',
    'Unlimited seats · Fully managed cloud': '席数無制限 · フルマネージドクラウド',
    'Unsaved Changes': '未保存の変更があります',
    'Upgrade to Flagship or Enterprise to customize quick links, rich cards and menus.': 'クイックリンク・リッチカード・下部メニューのカスタマイズには上位プランが必要です。',
    'Upgrade to This Tier': 'このプランにアップグレード',
    'Uses current cloud origin by default': '既定で現在のクラウド環境に接続します',
    'Valid until': '有効期限',
    'View Details': '詳細を見る',
    'View History': '履歴を見る',
    'Visitor': '訪問者',
    'Waiting for a human agent to join…': '担当者が参加するまでお待ちください…',
    'Web': 'Web',
    'Web, H5 & Telegram 2-way live sync.': 'Web・H5・Telegram の双方向リアルタイム同期。',
    'Webhook URL': 'Webhook URL',
    'Webhooks': 'Webhook',
    'Welcome Rich Cards': 'ウェルカムカード',
    'Welcome back. Sign in to assist your customers.': 'おかえりなさい。ログインして顧客対応を始めましょう。',
    'Welcome to \$_displayTitle': '\$_displayTitle へようこそ',
    'Window Identity & Team': 'ウィンドウ外観と対応チーム',
    'Work Email': '仕事用メール',
    'Workspace': 'ワークスペース',
    'Workspace / Site Name': '企業・サイト名',
    'Workspace Account': 'ワークスペースアカウント',
    'Workspace Seats & Billing': 'ワークスペース席数と請求',
    'Workspace Slug': 'ワークスペース識別子',
    'Your 7-day trial is active (1 seat, 100 messages/mo, 20 AI replies). Paste the snippet before </body> on your site to test live chat immediately:': '7日間無料トライアルが有効です（1席・月100通・AI応答20回）。下のコードをサイトの </body> 直前に貼り付けるとすぐテストできます：',
    'agent': '担当者',
    'e.g. My Brand Site': '例: My Brand Site',
    'e.g. demo': '例: demo',
    'kitspry.com': 'kitspry.com',
    'mo': 'か月',
    'name@company.com': 'name@company.com',
    '· Manage': '· 管理',
    'Other sign-in methods': 'その他のログイン方法',
    'Trial': 'トライアル',
    'Growth': 'グロース',
    'Enterprise': 'エンタープライズ',
    'Team Monthly Plan': 'チーム月額プラン',
    'Managed Cloud (Annual)': 'マネージドクラウド (年額)',
    'Private VPS (Annual)': 'プライベート VPS (年額)',
    'Flexible monthly billing · fast team onboarding': '柔軟な月額契約 · チームの迅速な立ち上げに最適',
    'Web/H5 live chat, AI knowledge base & Open API': 'Web/H5 ライブチャット + AI ナレッジ＆公開 API',
    'Instant Telegram notifications & 2-way replies': 'Telegram 即時通知＆双方向リアルタイム返信',
    'Unlimited seats · \$0 per-seat tax (~\$66.6/mo)': '席数無制限・追加席課金 ¥0（月換算約 ¥3,785）',
    '24/7 AI Knowledge Base Auto-Reply & Agent Copilot': '24 時間 AI 自動応答＋オペレーター補助',
    '2-Way Telegram live replies & up to 3 domains': 'Telegram 双方向返信＆最大 3 ドメイン対応',
    'Dedicated Private VPS deployment · 100% data ownership': '専有サーバーフル導入 · 100% データ主権',
    'Unlimited seats & domains · Verified Visitor SSO': '席数・ドメイン無制限 · SSO 訪問者認証',
    '100% White-Label, S3 storage & dedicated onboarding': '完全ホワイトラベル・S3 保管・専任オンボーディング',
  },
  'ko': {
    'AI Service Desk': 'AI 고객지원 데스크',
    'AI Support & Console': 'AI 고객지원 및 콘솔',
    'AI Support Workspace · Online': 'AI 지원 워크스페이스 · 온라인',
    'Agent Workspace': '상담원 워크스페이스',
    'Console': '콘솔',
    'Console · Sign In': '콘솔 · 로그인',
    'Agent Sign In': '상담원 로그인',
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
    'Billing': '결제 및 요금제',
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
    'FREE': '무료',
    'PRO': '프로',
    'CLOUD': '클라우드',
    'PRIVATE': '프라이빗',
    'Away': '자리 비움',
    'Notification Center': '알림 센터',
    'Desktop & Alert Settings': '데스크톱 및 알림 설정',
    'All': '전체',
    'Unread': '읽지 않음',
    'Mark all read': '모두 읽음',
    'Mute 1h': '1시간 방해 금지',
    'DND On · Turn Off': '방해 금지 중 · 해제',
    'Sound: On': '소리: 켜짐',
    'Sound: Off': '소리: 꺼짐',
    'Push: On': '백그라운드 알림: 켜짐',
    'Push: Off': '백그라운드 알림: 꺼짐',
    'Send Test Alert': '테스트 알림 보내기',
    'AI Live Test Bench': 'AI 응답 테스트',
    'Check Match (Free)': '검색 확인(무료)',
    'AI Simulated Reply': 'AI 모의 답변',
    'Submitting...': '제출 중…',
    'Loading data...': '데이터 불러오는 중…',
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
    ' · Internal Note': ' · 내부 메모',
    '\$titleName Messages': '\$titleName 메시지',
    '\${assigned.length} assigned agents': '\${assigned.length}명의 담당 상담원',
    '\${widget.inboxName} · Conversations': '\${widget.inboxName} · 대화 내역',
    '/ mo': '/ 월',
    '/ yr': '/ 년',
    '12 mo': '12개월',
    '15% annual discount applied': '연간 결제 15% 할인 적용됨',
    '2-Way Telegram Support Bridge': 'Telegram 양방향 고객지원 브리지',
    'AI Services': 'AI 서비스',
    'Access URL': '접속 URL',
    'Action': '동작',
    'Active Seats': '활성 좌석',
    'Add Item': '항목 추가',
    'Add the bot as admin to your support group; enable Topics if needed.': '지원 그룹에 봇을 관리자로 추가하고 필요 시 토픽 기능을 활성화하세요.',
    'Add to Support Group': '지원 그룹에 추가',
    'Annual -15%': '연간 -15%',
    'Anonymous chat works out of the box. Upgrade to Enterprise for signed user identity.': '익명 채팅은 즉시 사용할 수 있습니다. 서명된 사용자 식별이 필요하면 Enterprise로 업그레이드하세요.',
    'Appearance Requires Upgrade': '외관 설정은 업그레이드가 필요합니다',
    'Approx.': '약',
    'iOS & Apps': 'iOS / 앱 다운로드',
    'Assets': '팀 자산',
    'Assign Support Agents': '담당 상담원 지정',
    'Assistant': '어시스턴트',
    'Audit platform operations and quota changes': '플랫폼 작업 및 할당량 변경 감사',
    'Authenticated Visitor Identity': '인증된 방문자 식별',
    'Auto-reply is paused; message goes to agents.': '자동 응답이 일시 중지되어 메시지가 상담원에게 전달됩니다.',
    'Bottom Custom Menu': '하단 사용자 지정 메뉴',
    'Checkout URL copied': '결제 URL이 복사되었습니다',
    'Click launcher button to open chat': '우측 하단 런처 버튼을 클릭해 채팅을 여세요',
    'Configure menu': '메뉴 설정',
    'Configure service settings, AI, and security': '서비스 설정, AI 및 보안 구성',
    'Connecting you to an agent.': '상담원에게 연결하고 있습니다.',
    'Contact Support': '고객지원 문의',
    'Create Bot': '봇 만들기',
    'Create Key': '키 생성',
    'Create a bot via @BotFather and copy the Bot Token.': '@BotFather에서 봇을 생성하고 Bot Token을 복사하세요.',
    'Create an isolated topic thread per visitor in Telegram supergroups.': 'Telegram 슈퍼그룹에서 방문자별로 독립된 토픽 스레드를 생성합니다.',
    'Credentials': '계정 정보',
    'Current': '현재 플랜',
    'Dedicated server · Unlimited seats': '전용 서버 · 무제한 좌석',
    'Description': '설명',
    'Direct mobile web link': '모바일 웹 직접 링크',
    'Discard & Switch': '변경 취소 후 전환',
    'Dismiss': '닫기',
    'Displayed in new conversations with title, description and action.': '새 대화 시작 시 제목, 설명 및 작업 버튼과 함께 표시됩니다.',
    'Edit Item': '항목 편집',
    'Edits sync live. Click questions, cards, links or type below to test.': '수정 사항이 실시간 반영됩니다. 질문, 카드, 링크를 클릭하거나 아래에 입력해 테스트하세요.',
    'Embed inside native App': '네이티브 앱 내부에 임베드',
    'Embed snippet copied to clipboard': '임베드 코드가 클립보드에 복사되었습니다',
    'Enable Forum Topics': '포럼 토픽 활성화',
    'Enter the Chat ID, click Save & Connect, then send a test message.': 'Chat ID를 입력하고 저장 및 연결을 클릭한 뒤 테스트 메시지를 보내세요.',
    'Enterprise Active': 'Enterprise 활성화됨',
    'Enterprise Only': 'Enterprise 전용',
    'Enterprise PRO': 'Enterprise PRO',
    'Fallback': '기본 응답',
    'Flexible monthly billing · upgrade anytime': '유연한 월간 결제 · 언제든 업그레이드 가능',
    'Floating widget on site': '사이트 내 플로팅 위젯',
    'Got it': '확인',
    'Group chat: issue short-lived member tickets from your backend.': '그룹 채팅: 백엔드에서 단기 멤버 티켓을 발급하세요.',
    'H5': '모바일 H5',
    'Hello, how does this work?': '안녕하세요, 이건 어떻게 사용하나요?',
    'Hi there! How can we help you today?': '안녕하세요! 오늘 무엇을 도와드릴까요?',
    'Hide password': '비밀번호 숨기기',
    'Image URL (optional)': '이미지 URL(선택)',
    'Inbox: ': '받은함: ',
    'Inspect tenant workspaces, usage, and platform activity': '테넌트 워크스페이스, 사용량 및 플랫폼 활동 확인',
    'Install Code': '설치 코드',
    'Instant RAG drafts from your knowledge base.': '지식 베이스에서 즉시 RAG 답변 초안을 생성합니다.',
    'Instant USDT · USDC Activation': 'USDT · USDC 즉시 활성화',
    'Issue short-lived visitor identity tickets from your backend to bind logged-in users.': '백엔드에서 단기 방문자 신원 티켓을 발급해 로그인 사용자를 연동하세요.',
    'Item': '항목',
    'Item Reply': '항목 응답',
    'Keep Editing': '계속 편집',
    'Keyword': '키워드 일치',
    'Language': '언어',
    'Link': '링크 열기',
    'List': '정가',
    'Listening for on-chain payment automatically · Overpaid amount extends validity': '온체인 결제를 자동으로 감지하는 중 · 초과 결제 금액은 유효기간으로 자동 연장됩니다',
    'Live omnichannel inbox & AI assist': '실시간 옴니채널 받은함 및 AI 지원',
    'Load More': '더 불러오기',
    'Logs': '로그',
    'Manage plans, team seats, inboxes, assets, and audit logs': '플랜, 팀 좌석, 받은함, 자산 및 감사 로그 관리',
    'Manage platform administrator profile and security': '플랫폼 관리자 프로필 및 보안 관리',
    'Manage tenant plans, quotas, and expirations': '테넌트 플랜, 할당량 및 만료일 관리',
    'Manage tenant workspaces & policies.': '테넌트 워크스페이스 및 정책을 관리합니다.',
    'Manage tenant workspaces, agent seats, and service status': '테넌트 워크스페이스, 상담원 좌석 및 서비스 상태 관리',
    'Manage workspace configuration and service status.': '워크스페이스 구성 및 서비스 상태를 관리합니다.',
    'Managed Cloud': '매니지드 클라우드',
    'Management': '기업 관리',
    'Matched · \$ruleTitle': '일치 · \$ruleTitle',
    'Menu': '메뉴',
    'Message recalled': '메시지가 회수되었습니다',
    'Minimize widget': '위젯 최소화',
    'Mobile apps': '모바일 앱',
    'Modern support hub connecting web widgets, H5, and 2-way Telegram threads with AI knowledge drafts.': '웹 위젯, H5 및 Telegram 양방향 스레드를 AI 지식 초안과 연결하는 현대적 고객지원 허브입니다.',
    'Monthly': '월간',
    'Monthly AI Replies': '월간 AI 응답',
    'Monthly Messages': '월간 메시지',
    'Multi-Tenant': '멀티 테넌트',
    'Multi-chain USDT/USDC settlement; validity extends automatically upon confirmation': '멀티체인 USDT/USDC 정산 지원, 확인 시 유효기간이 자동 연장됩니다',
    'Muted': '음소거',
    'Need custom seats or dedicated deployment? Contact KeenChat Support': '맞춤형 좌석이나 전용 구축이 필요하신가요? KeenChat 지원팀에 문의하세요',
    'Need help?': '도움이 필요하신가요?',
    'New Tenant': '새 테넌트',
    'New here? Start 7-day free trial': '처음이신가요? 7일 무료 체험 시작하기',
    'No API keys yet': 'API 키가 아직 없습니다',
    'No Fallback': '기본 응답 미설정',
    'No agents yet': '상담원이 아직 없습니다',
    'No conversations yet': '아직 대화가 없습니다',
    'No expiration': '만료 없음',
    'No inbox yet.': '받은함이 없습니다. 관리 → 받은함에서 먼저 생성하세요.',
    'No items configured yet.': '설정된 항목이 없습니다.',
    'No keyword matched and no fallback configured.': '일치하는 키워드가 없으며 기본 응답도 설정되지 않았습니다.',
    'No messages yet': '메시지가 아직 없습니다',
    'No subscription orders yet': '구독 주문 내역이 없습니다',
    'Notifications · \$_unread unread': '알림 · \$_unread개 읽지 않음',
    'OR WORKSPACE CREDENTIALS': '또는 워크스페이스 계정 로그인',
    'Offline Reply': '오프라인 응답',
    'Omnichannel': '옴니채널',
    'On-chain payment confirmed. Plan activated.': '온체인 결제가 확인되어 플랜이 활성화되었습니다.',
    'One account for your': '하나의 계정으로',
    'Open Checkout': '결제창 열기',
    'Open Integrations': '연동 설정 열기',
    'Open Link': '링크 열기',
    'Open widget': '위젯 열기',
    'Opens URL: \$value': 'URL 열기: \$value',
    'Opens configured URL': '설정된 URL을 엽니다',
    'Order': '주문',
    'Order No': '주문 번호',
    'Orders appear here once you complete a checkout above': '위에서 결제를 시작하면 주문이 여기에 표시됩니다',
    'Organization': '조직 관리',
    'Overview': '개요',
    'Paid': '결제 완료',
    'Password (min 8 chars)': '비밀번호(최소 8자)',
    'Password must be at least 8 characters': '비밀번호는 최소 8자 이상이어야 합니다',
    'Checkout Ready': '결제 준비 완료',
    'Checkout Order Ready · Complete Payment': '결제 준비 완료 · 결제를 완료하세요',
    'Pending': '대기 중',
    'Plans': '플랜',
    'Plans & Billing': '플랜 및 결제',
    'Plans & Quotas': '플랜 및 할당량',
    'Platform & Tenant Ops': '플랫폼 및 테넌트 운영',
    'Platform Settings': '플랫폼 설정',
    'Please enter a valid email': '올바른 이메일을 입력하세요',
    'Please enter a workspace name': '워크스페이스 이름을 입력하세요',
    'Please enter password': '비밀번호를 입력하세요',
    'Please enter server URL': '서버 URL을 입력하세요',
    'Please enter username': '사용자 이름을 입력하세요',
    'Please enter valid title and http/https URLs': '제목과 올바른 http/https URL을 입력하세요',
    'Please enter workspace slug': '워크스페이스 슬러그를 입력하세요',
    'Please enter your email': '이메일을 입력하세요',
    'Preferences': '환경설정',
    'Preset reply sent': '사전 설정 응답 전송됨',
    'Profile & Preferences': '프로필 및 환경설정',
    'Purchase This Plan': '이 플랜 구매',
    'Push visitor messages to Telegram and reply directly back in real time.': '방문자 메시지를 Telegram으로 실시간 전달하고 바로 답장할 수 있습니다.',
    'Quota & Health': '할당량 및 상태',
    'Realtime connected, new messages arrive instantly': '실시간 연결됨, 새 메시지가 즉시 도착합니다',
    'Realtime disconnected, retrying automatically': '실시간 연결 끊김, 자동 재시도 중',
    'Receive real-time message and delivery events on your server.': '서버에서 실시간 메시지 및 전송 이벤트를 수신하세요.',
    'Received Reply': '수신 시 응답',
    'Recent subscription checkout orders and settlement status': '최근 구독 결제 주문 및 정산 상태',
    'Recommended': '추천',
    'Refresh': '새로고침',
    'Renew Current Plan': '현재 플랜 갱신',
    'Reply': '답장 내용',
    'Reply Content': '답장 내용',
    'Resolved': '해결됨',
    'Review active quotas, upgrade or renew with USDT/USDC, and track billing history': '활성 할당량을 확인하고 USDT/USDC로 업그레이드 또는 갱신하며 결제 내역을 추적하세요',
    'Rich Cards': '리치 카드',
    'Save & Verify': '저장 및 확인',
    'Saved & registered Telegram 2-way Webhook!': '저장 및 Telegram 양방향 Webhook 등록 완료!',
    'Saved (\$_tgMaskedToken) — leave blank to keep': '저장됨 (\$_tgMaskedToken) — 유지하려면 비워 두세요',
    'Saved and live for new visitors': '저장되었으며 새 방문자에게 즉시 적용됩니다',
    'Secure sign-in for authorized accounts.': '승인된 계정을 위한 안전한 로그인.',
    'Select Language': '언어 선택',
    'Select agents authorized to handle conversations for this inbox.': '이 받은함의 대화를 담당할 상담원을 선택하세요.',
    'Selected item': '선택한 항목',
    'Self-Hosted Kit': '자체 호스팅 키트',
    'Self-Serve Upgrade & Renewal': '셀프 업그레이드 및 갱신',
    'Send Reply': '답장 보내기',
    'Send test message': '테스트 메시지 보내기',
    'Server Connection': '서버 연결 설정',
    'Server URL': '서버 URL',
    'Service Card': '서비스 카드',
    'Service Links': '서비스 링크',
    'Service Subtitle': '서비스 부제목',
    'Shared across Web, H5 and App, synced with Automation Smart Menu.': '웹, H5 및 앱에서 공유되며 자동화 스마트 메뉴와 동기화됩니다.',
    'Show password': '비밀번호 표시',
    'Shown above the visitor composer for quick replies or handoff.': '방문자 입력창 위에 표시되어 빠른 응답 또는 상담원 연결에 사용됩니다.',
    'Sign in quickly with your linked Google account.': '연동된 Google 계정으로 빠르게 로그인하세요.',
    'Sign in to Console': '콘솔에 로그인',
    'Sign in with an authorized account.': '승인된 계정으로 로그인하세요.',
    'Sign in with your linked Google account in one click, or enter your workspace slug, username, and password.': '연동된 Google 계정으로 원클릭 로그인하거나 워크스페이스 슬러그, 사용자 이름 및 비밀번호를 입력하세요.',
    'Sign-In Help': '로그인 도움말',
    'Signing in…': '로그인 중…',
    'Sim: Offline': '시뮬레이션: 오프라인',
    'Sim: Online': '시뮬레이션: 온라인',
    'Sound alerts muted · tap to enable or configure': '소리 알림 음소거됨 · 탭하여 켜거나 설정',
    'Sound alerts on · tap to mute or configure': '소리 알림 켜짐 · 탭하여 음소거 또는 설정',
    'Start Free Trial & Get Embed Code': '무료 체험 시작 및 임베드 코드 받기',
    'Starter': '스타터',
    'Status & Setup Guide': '상태 및 설정 가이드',
    'Subscribe Now': '지금 구독하기',
    'Subscription & Renewal Orders': '구독 및 갱신 주문 내역',
    'Suggested Questions': '추천 질문',
    'Support': '고객지원',
    'Switching inbox will discard unsaved window changes.': '받은함을 전환하면 저장하지 않은 변경 사항이 삭제됩니다.',
    'Syncing': '동기화 중',
    'Target Chat / Group ID': '대상 채팅 / 그룹 ID',
    'Target URL': '대상 URL',
    'Telegram Bridge Active': 'Telegram 브리지 활성',
    'Telegram Bridge Paused': 'Telegram 브리지 일시 중지',
    'Telegram configuration saved': 'Telegram 설정이 저장되었습니다',
    'Tenants': '테넌트',
    'Tenants & Accounts': '테넌트 및 계정',
    'Test Handoff': '연결 테스트',
    'Test Msg': '테스트 메시지',
    'Test message sent to your Telegram!': 'Telegram으로 테스트 메시지를 보냈습니다!',
    'Title': '제목',
    'Today 09:41': '오늘 09:41',
    'Track live seats & AI usage telemetry.': '실시간 좌석 및 AI 사용량 통계를 추적합니다.',
    'Trial ends': '체험 종료',
    'Trial · Upgrade': '체험판 · 업그레이드',
    'Type to test reply…': '입력해 응답을 테스트하세요…',
    'Typically replies in 1 min': '보통 1분 이내 응답',
    'Typically replies in a minute': '보통 1분 이내 응답',
    'Unassigned': '미배정',
    'Unlimited seats · Fully managed cloud': '무제한 좌석 · 완전 관리형 클라우드',
    'Unsaved Changes': '저장하지 않은 변경 사항',
    'Upgrade to Flagship or Enterprise to customize quick links, rich cards and menus.': '빠른 링크, 리치 카드 및 메뉴를 맞춤 설정하려면 Flagship 또는 Enterprise로 업그레이드하세요.',
    'Upgrade to This Tier': '이 플랜으로 업그레이드',
    'Uses current cloud origin by default': '기본적으로 현재 클라우드 주소를 사용합니다',
    'Valid until': '유효기간',
    'View Details': '세부 정보 보기',
    'View History': '기록 보기',
    'Visitor': '방문자',
    'Waiting for a human agent to join…': '상담원이 참여할 때까지 기다리는 중…',
    'Web': '웹',
    'Web, H5 & Telegram 2-way live sync.': '웹, H5 및 Telegram 양방향 실시간 동기화.',
    'Webhook URL': 'Webhook URL',
    'Webhooks': '웹훅',
    'Welcome Rich Cards': '환영 리치 카드',
    'Welcome back. Sign in to assist your customers.': '다시 오신 것을 환영합니다. 로그인해 고객 응대를 시작하세요.',
    'Welcome to \$_displayTitle': '\$_displayTitle에 오신 것을 환영합니다',
    'Window Identity & Team': '창 외관 및 담당 팀',
    'Work Email': '업무용 이메일',
    'Workspace': '워크스페이스',
    'Workspace / Site Name': '워크스페이스 / 사이트 이름',
    'Workspace Account': '워크스페이스 계정',
    'Workspace Seats & Billing': '워크스페이스 좌석 및 결제',
    'Workspace Slug': '워크스페이스 슬러그',
    'Your 7-day trial is active (1 seat, 100 messages/mo, 20 AI replies). Paste the snippet before </body> on your site to test live chat immediately:': '7일 무료 체험이 활성화되었습니다(1석, 월 100건, AI 응답 20회). 사이트의 </body> 앞에 아래 코드를 붙여넣어 즉시 라이브 채팅을 테스트하세요:',
    'agent': '상담원',
    'e.g. My Brand Site': '예: 내 브랜드 사이트',
    'e.g. demo': '예: demo',
    'kitspry.com': 'kitspry.com',
    'mo': '개월',
    'name@company.com': 'name@company.com',
    '· Manage': '· 관리',
    'Other sign-in methods': '다른 로그인 방식',
    'Trial': '체험판',
    'Growth': '그로스',
    'Enterprise': '엔터프라이즈',
    'Team Monthly Plan': '팀 월간 플랜',
    'Managed Cloud (Annual)': '매니지드 클라우드 (연간)',
    'Private VPS (Annual)': '프라이빗 VPS (연간)',
    'Flexible monthly billing · fast team onboarding': '유연한 월간 구독 · 빠른 팀 도입에 최적화',
    'Web/H5 live chat, AI knowledge base & Open API': '웹/H5 실시간 채팅 + AI 지식베이스 및 오픈 API',
    'Instant Telegram notifications & 2-way replies': 'Telegram 실시간 알림 및 양방향 답장',
    'Unlimited seats · \$0 per-seat tax (~\$66.6/mo)': '좌석 무제한 · 좌석당 과금 ₩0 (월 약 ₩34,860)',
    '24/7 AI Knowledge Base Auto-Reply & Agent Copilot': '24시간 AI 자동 응대 + 상담원 코파일럿',
    '2-Way Telegram live replies & up to 3 domains': 'Telegram 양방향 응답 및 최대 3개 도메인 지원',
    'Dedicated Private VPS deployment · 100% data ownership': '독립 서버 전체 구축 · 100% 데이터 주권',
    'Unlimited seats & domains · Verified Visitor SSO': '좌석·도메인 무제한 · 서버 검증 방문자 SSO',
    '100% White-Label, S3 storage & dedicated onboarding': '100% 화이트라벨, S3 보관 및 1:1 전담 구축 지원',
  },
  'pt': {
    'AI Service Desk': 'Central de Suporte IA',
    'AI Support & Console': 'Suporte IA e Console',
    'AI Support Workspace · Online': 'Ambiente de Suporte IA · Online',
    'Agent Workspace': 'Console do Agente',
    'Console': 'Console',
    'Console · Sign In': 'Console · Entrar',
    'Agent Sign In': 'Entrar como Agente',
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
    'Billing': 'Faturamento',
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
    'FREE': 'GRÁTIS',
    'PRO': 'PRO',
    'CLOUD': 'NUVEM',
    'PRIVATE': 'PRIVADO',
    'Away': 'Ausente',
    'Notification Center': 'Central de notificações',
    'Desktop & Alert Settings': 'Alertas e som da área de trabalho',
    'All': 'Todos',
    'Unread': 'Não lidos',
    'Mark all read': 'Marcar tudo como lido',
    'Mute 1h': 'Silenciar 1h',
    'DND On · Turn Off': 'Não perturbe · Desativar',
    'Sound: On': 'Som: Ligado',
    'Sound: Off': 'Som: Desligado',
    'Push: On': 'Aviso: Ligado',
    'Push: Off': 'Aviso: Desligado',
    'Send Test Alert': 'Enviar alerta de teste',
    'AI Live Test Bench': 'Bancada de testes IA',
    'Check Match (Free)': 'Verificar acerto (Grátis)',
    'AI Simulated Reply': 'Resposta simulada IA',
    'Submitting...': 'Enviando...',
    'Loading data...': 'Carregando dados...',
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
    ' · Internal Note': ' · Nota interna',
    '\$titleName Messages': 'Mensagens de \$titleName',
    '\${assigned.length} assigned agents': '\${assigned.length} agentes atribuídos',
    '\${widget.inboxName} · Conversations': '\${widget.inboxName} · Conversas',
    '/ mo': '/ mês',
    '/ yr': '/ ano',
    '12 mo': '12 meses',
    '15% annual discount applied': '15% de desconto anual aplicado',
    '2-Way Telegram Support Bridge': 'Ponte de suporte bidirecional Telegram',
    'AI Services': 'Serviços de IA',
    'Access URL': 'URL de acesso',
    'Action': 'Ação',
    'Active Seats': 'Assentos ativos',
    'Add Item': 'Adicionar item',
    'Add the bot as admin to your support group; enable Topics if needed.': 'Adicione o bot como administrador ao seu grupo de suporte; ative Tópicos se necessário.',
    'Add to Support Group': 'Adicionar ao grupo de suporte',
    'Annual -15%': 'Anual -15%',
    'Anonymous chat works out of the box. Upgrade to Enterprise for signed user identity.': 'O chat anônimo funciona de imediato. Faça upgrade para Enterprise para identidade assinada.',
    'Appearance Requires Upgrade': 'Aparência requer upgrade',
    'Approx.': 'Aprox.',
    'iOS & Apps': 'iOS / Apps',
    'Assets': 'Recursos',
    'Assign Support Agents': 'Atribuir agentes de suporte',
    'Assistant': 'Assistente',
    'Audit platform operations and quota changes': 'Auditar operações da plataforma e alterações de cota',
    'Authenticated Visitor Identity': 'Identidade de visitante autenticada',
    'Auto-reply is paused; message goes to agents.': 'A resposta automática está pausada; a mensagem vai para os agentes.',
    'Bottom Custom Menu': 'Menu inferior personalizado',
    'Checkout URL copied': 'URL de checkout copiada',
    'Click launcher button to open chat': 'Clique no botão flutuante para abrir o chat',
    'Configure menu': 'Configurar menu',
    'Configure service settings, AI, and security': 'Configurar serviço, IA e segurança',
    'Connecting you to an agent.': 'Conectando você a um agente.',
    'Contact Support': 'Contatar suporte',
    'Create Bot': 'Criar Bot',
    'Create Key': 'Criar chave',
    'Create a bot via @BotFather and copy the Bot Token.': 'Crie um bot via @BotFather e copie o Bot Token.',
    'Create an isolated topic thread per visitor in Telegram supergroups.': 'Crie um tópico isolado por visitante em supergrupos do Telegram.',
    'Credentials': 'Credenciais',
    'Current': 'Atual',
    'Dedicated server · Unlimited seats': 'Servidor dedicado · Assentos ilimitados',
    'Description': 'Descrição',
    'Direct mobile web link': 'Link web móvel direto',
    'Discard & Switch': 'Descartar e trocar',
    'Dismiss': 'Dispensar',
    'Displayed in new conversations with title, description and action.': 'Exibido em novas conversas com título, descrição e ação.',
    'Edit Item': 'Editar item',
    'Edits sync live. Click questions, cards, links or type below to test.': 'As edições sincronizam ao vivo. Clique em perguntas, cartões ou digite abaixo para testar.',
    'Embed inside native App': 'Incorporar no App nativo',
    'Embed snippet copied to clipboard': 'Código de incorporação copiado',
    'Enable Forum Topics': 'Ativar tópicos de fórum',
    'Enter the Chat ID, click Save & Connect, then send a test message.': 'Insira o Chat ID, clique em Salvar e conectar e envie uma mensagem de teste.',
    'Enterprise Active': 'Enterprise ativo',
    'Enterprise Only': 'Apenas Enterprise',
    'Enterprise PRO': 'Enterprise PRO',
    'Fallback': 'Fallback',
    'Flexible monthly billing · upgrade anytime': 'Cobrança mensal flexível · faça upgrade quando quiser',
    'Floating widget on site': 'Widget flutuante no site',
    'Got it': 'Entendi',
    'Group chat: issue short-lived member tickets from your backend.': 'Chat em grupo: emita tickets de membro de curta duração pelo backend.',
    'H5': 'H5 móvel',
    'Hello, how does this work?': 'Olá, como isso funciona?',
    'Hi there! How can we help you today?': 'Olá! Como podemos ajudar hoje?',
    'Hide password': 'Ocultar senha',
    'Image URL (optional)': 'URL da imagem (opcional)',
    'Inbox: ': 'Caixa: ',
    'Inspect tenant workspaces, usage, and platform activity': 'Inspecionar espaços de trabalho, uso e atividade',
    'Install Code': 'Código de instalação',
    'Instant RAG drafts from your knowledge base.': 'Rascunhos RAG instantâneos da sua base de conhecimento.',
    'Instant USDT · USDC Activation': 'Ativação instantânea USDT · USDC',
    'Issue short-lived visitor identity tickets from your backend to bind logged-in users.': 'Emita tickets de identidade de curta duração pelo backend para vincular usuários.',
    'Item': 'Item',
    'Item Reply': 'Resposta do item',
    'Keep Editing': 'Continuar editando',
    'Keyword': 'Palavra-chave',
    'Language': 'Idioma',
    'Link': 'Link',
    'List': 'Tabela',
    'Listening for on-chain payment automatically · Overpaid amount extends validity': 'Monitorando pagamento on-chain automaticamente · Valor excedente estende a validade',
    'Live omnichannel inbox & AI assist': 'Caixa omnichannel ao vivo e assistência IA',
    'Load More': 'Carregar mais',
    'Logs': 'Registros',
    'Manage plans, team seats, inboxes, assets, and audit logs': 'Gerenciar planos, equipe, caixas, recursos e logs',
    'Manage platform administrator profile and security': 'Gerenciar perfil e segurança do administrador',
    'Manage tenant plans, quotas, and expirations': 'Gerenciar planos, cotas e vencimentos de inquilinos',
    'Manage tenant workspaces & policies.': 'Gerenciar espaços de trabalho e políticas.',
    'Manage tenant workspaces, agent seats, and service status': 'Gerenciar espaços, agentes e status do serviço',
    'Manage workspace configuration and service status.': 'Gerenciar configuração do espaço e status do serviço.',
    'Managed Cloud': 'Nuvem gerenciada',
    'Management': 'Gestão',
    'Matched · \$ruleTitle': 'Correspondência · \$ruleTitle',
    'Menu': 'Menu',
    'Message recalled': 'Mensagem recolhida',
    'Minimize widget': 'Minimizar widget',
    'Mobile apps': 'Apps móveis',
    'Modern support hub connecting web widgets, H5, and 2-way Telegram threads with AI knowledge drafts.': 'Central de suporte moderna conectando widgets web, H5 e Telegram bidirecional com rascunhos de IA.',
    'Monthly': 'Mensal',
    'Monthly AI Replies': 'Respostas IA mensais',
    'Monthly Messages': 'Mensagens mensais',
    'Multi-Tenant': 'Multi-Tenant',
    'Multi-chain USDT/USDC settlement; validity extends automatically upon confirmation': 'Liquidação multichain USDT/USDC; validade estendida automaticamente após confirmação',
    'Muted': 'Silenciado',
    'Need custom seats or dedicated deployment? Contact KeenChat Support': 'Precisa de assentos personalizados ou servidor dedicado? Contate o suporte KeenChat',
    'Need help?': 'Precisa de ajuda?',
    'New Tenant': 'Novo inquilino',
    'New here? Start 7-day free trial': 'Novo por aqui? Comece o teste grátis de 7 dias',
    'No API keys yet': 'Nenhuma chave API ainda',
    'No Fallback': 'Sem fallback',
    'No agents yet': 'Nenhum agente ainda',
    'No conversations yet': 'Nenhuma conversa ainda',
    'No expiration': 'Sem expiração',
    'No inbox yet.': 'Nenhuma caixa ainda. Crie uma em Gestão → Caixas.',
    'No items configured yet.': 'Nenhum item configurado ainda.',
    'No keyword matched and no fallback configured.': 'Nenhuma palavra-chave correspondeu e nenhum fallback está configurado.',
    'No messages yet': 'Nenhuma mensagem ainda',
    'No subscription orders yet': 'Nenhum pedido de assinatura ainda',
    'Notifications · \$_unread unread': 'Notificações · \$_unread não lidas',
    'OR WORKSPACE CREDENTIALS': 'OU CREDENCIAIS DO ESPAÇO',
    'Offline Reply': 'Resposta offline',
    'Omnichannel': 'Omnichannel',
    'On-chain payment confirmed. Plan activated.': 'Pagamento on-chain confirmado. Plano ativado.',
    'One account for your': 'Uma conta para seu',
    'Open Checkout': 'Abrir checkout',
    'Open Integrations': 'Abrir integrações',
    'Open Link': 'Abrir link',
    'Open widget': 'Abrir widget',
    'Opens URL: \$value': 'Abre URL: \$value',
    'Opens configured URL': 'Abre a URL configurada',
    'Order': 'Pedido',
    'Order No': 'N.º do pedido',
    'Orders appear here once you complete a checkout above': 'Os pedidos aparecerão aqui assim que você concluir um checkout acima',
    'Organization': 'Organização',
    'Overview': 'Visão geral',
    'Paid': 'Pago',
    'Password (min 8 chars)': 'Senha (mín. 8 caracteres)',
    'Password must be at least 8 characters': 'A senha deve ter pelo menos 8 caracteres',
    'Checkout Ready': 'Checkout pronto',
    'Checkout Order Ready · Complete Payment': 'Pedido pronto · Conclua o pagamento',
    'Pending': 'Pendente',
    'Plans': 'Planos',
    'Plans & Billing': 'Planos e cobrança',
    'Plans & Quotas': 'Planos e cotas',
    'Platform & Tenant Ops': 'Operações da plataforma',
    'Platform Settings': 'Configurações da plataforma',
    'Please enter a valid email': 'Insira um e-mail válido',
    'Please enter a workspace name': 'Insira um nome para o espaço',
    'Please enter password': 'Insira a senha',
    'Please enter server URL': 'Insira a URL do servidor',
    'Please enter username': 'Insira o usuário',
    'Please enter valid title and http/https URLs': 'Insira um título e URLs http/https válidas',
    'Please enter workspace slug': 'Insira o identificador do espaço',
    'Please enter your email': 'Insira seu e-mail',
    'Preferences': 'Preferências',
    'Preset reply sent': 'Resposta predefinida enviada',
    'Profile & Preferences': 'Perfil e preferências',
    'Purchase This Plan': 'Comprar este plano',
    'Push visitor messages to Telegram and reply directly back in real time.': 'Envie mensagens de visitantes para o Telegram e responda diretamente em tempo real.',
    'Quota & Health': 'Cotas e saúde',
    'Realtime connected, new messages arrive instantly': 'Tempo real conectado, novas mensagens chegam na hora',
    'Realtime disconnected, retrying automatically': 'Tempo real desconectado, tentando reconectar',
    'Receive real-time message and delivery events on your server.': 'Receba eventos de mensagens e entrega em tempo real no seu servidor.',
    'Received Reply': 'Resposta recebida',
    'Recent subscription checkout orders and settlement status': 'Pedidos recentes de assinatura e status de liquidação',
    'Recommended': 'Recomendado',
    'Refresh': 'Atualizar',
    'Renew Current Plan': 'Renovar plano atual',
    'Reply': 'Resposta',
    'Reply Content': 'Conteúdo da resposta',
    'Resolved': 'Resolvido',
    'Review active quotas, upgrade or renew with USDT/USDC, and track billing history': 'Revise cotas ativas, faça upgrade ou renove com USDT/USDC e acompanhe o histórico',
    'Rich Cards': 'Cartões ricos',
    'Save & Verify': 'Salvar e verificar',
    'Saved & registered Telegram 2-way Webhook!': 'Salvo e Webhook bidirecional do Telegram registrado!',
    'Saved (\$_tgMaskedToken) — leave blank to keep': 'Salvo (\$_tgMaskedToken) — deixe em branco para manter',
    'Saved and live for new visitors': 'Salvo e ativo para novos visitantes',
    'Secure sign-in for authorized accounts.': 'Login seguro para contas autorizadas.',
    'Select Language': 'Selecionar idioma',
    'Select agents authorized to handle conversations for this inbox.': 'Selecione os agentes autorizados a atender esta caixa.',
    'Selected item': 'Item selecionado',
    'Self-Hosted Kit': 'Kit auto-hospedado',
    'Self-Serve Upgrade & Renewal': 'Upgrade e renovação',
    'Send Reply': 'Enviar resposta',
    'Send test message': 'Enviar mensagem de teste',
    'Server Connection': 'Conexão do servidor',
    'Server URL': 'URL do servidor',
    'Service Card': 'Cartão de serviço',
    'Service Links': 'Links de serviço',
    'Service Subtitle': 'Subtítulo do serviço',
    'Shared across Web, H5 and App, synced with Automation Smart Menu.': 'Compartilhado entre Web, H5 e App, sincronizado com o menu inteligente.',
    'Show password': 'Mostrar senha',
    'Shown above the visitor composer for quick replies or handoff.': 'Exibido acima do campo do visitante para respostas rápidas ou transferência.',
    'Sign in quickly with your linked Google account.': 'Entre rapidamente com sua conta Google vinculada.',
    'Sign in to Console': 'Entrar no Console',
    'Sign in with an authorized account.': 'Entre com uma conta autorizada.',
    'Sign in with your linked Google account in one click, or enter your workspace slug, username, and password.': 'Entre em um clique com sua conta Google vinculada ou insira identificador, usuário e senha.',
    'Sign-In Help': 'Ajuda de acesso',
    'Signing in…': 'Entrando…',
    'Sim: Offline': 'Sim: Offline',
    'Sim: Online': 'Sim: Online',
    'Sound alerts muted · tap to enable or configure': 'Alertas sonoros silenciados · toque para ativar ou configurar',
    'Sound alerts on · tap to mute or configure': 'Alertas sonoros ativos · toque para silenciar ou configurar',
    'Start Free Trial & Get Embed Code': 'Iniciar teste grátis e obter código',
    'Starter': 'Inicial',
    'Status & Setup Guide': 'Status e guia de configuração',
    'Subscribe Now': 'Assinar agora',
    'Subscription & Renewal Orders': 'Pedidos de assinatura e renovação',
    'Suggested Questions': 'Perguntas sugeridas',
    'Support': 'Suporte',
    'Switching inbox will discard unsaved window changes.': 'Trocar de caixa descartará as alterações não salvas.',
    'Syncing': 'Sincronizando',
    'Target Chat / Group ID': 'ID do chat / grupo destino',
    'Target URL': 'URL de destino',
    'Telegram Bridge Active': 'Ponte Telegram ativa',
    'Telegram Bridge Paused': 'Ponte Telegram pausada',
    'Telegram configuration saved': 'Configuração do Telegram salva',
    'Tenants': 'Inquilinos',
    'Tenants & Accounts': 'Inquilinos e contas',
    'Test Handoff': 'Testar transferência',
    'Test Msg': 'Msg teste',
    'Test message sent to your Telegram!': 'Mensagem de teste enviada para seu Telegram!',
    'Title': 'Título',
    'Today 09:41': 'Hoje 09:41',
    'Track live seats & AI usage telemetry.': 'Acompanhe assentos ativos e uso de IA em tempo real.',
    'Trial ends': 'Fim do teste',
    'Trial · Upgrade': 'Teste · Upgrade',
    'Type to test reply…': 'Digite para testar a resposta…',
    'Typically replies in 1 min': 'Costuma responder em 1 min',
    'Typically replies in a minute': 'Costuma responder em um minuto',
    'Unassigned': 'Não atribuído',
    'Unlimited seats · Fully managed cloud': 'Assentos ilimitados · Nuvem totalmente gerenciada',
    'Unsaved Changes': 'Alterações não salvas',
    'Upgrade to Flagship or Enterprise to customize quick links, rich cards and menus.': 'Faça upgrade para Flagship ou Enterprise para personalizar atalhos, cartões e menus.',
    'Upgrade to This Tier': 'Fazer upgrade para este plano',
    'Uses current cloud origin by default': 'Usa a origem cloud atual por padrão',
    'Valid until': 'Válido até',
    'View Details': 'Ver detalhes',
    'View History': 'Ver histórico',
    'Visitor': 'Visitante',
    'Waiting for a human agent to join…': 'Aguardando um agente humano entrar…',
    'Web': 'Web',
    'Web, H5 & Telegram 2-way live sync.': 'Sincronização bidirecional ao vivo para Web, H5 e Telegram.',
    'Webhook URL': 'URL do Webhook',
    'Webhooks': 'Webhooks',
    'Welcome Rich Cards': 'Cartões de boas-vindas',
    'Welcome back. Sign in to assist your customers.': 'Bem-vindo de volta. Entre para atender seus clientes.',
    'Welcome to \$_displayTitle': 'Bem-vindo ao \$_displayTitle',
    'Window Identity & Team': 'Identidade da janela e equipe',
    'Work Email': 'E-mail corporativo',
    'Workspace': 'Espaço',
    'Workspace / Site Name': 'Nome do espaço / site',
    'Workspace Account': 'Conta do espaço',
    'Workspace Seats & Billing': 'Assentos e cobrança',
    'Workspace Slug': 'Identificador do espaço',
    'Your 7-day trial is active (1 seat, 100 messages/mo, 20 AI replies). Paste the snippet before </body> on your site to test live chat immediately:': 'Seu teste de 7 dias está ativo (1 assento, 100 mensagens/mês, 20 respostas IA). Cole o código antes de </body> no seu site para testar agora:',
    'agent': 'agente',
    'e.g. My Brand Site': 'ex. Meu Site Oficial',
    'e.g. demo': 'ex. demo',
    'kitspry.com': 'kitspry.com',
    'mo': 'mês',
    'name@company.com': 'nome@empresa.com',
    '· Manage': '· Gerenciar',
    'Other sign-in methods': 'Outros métodos de login',
    'Trial': 'Teste',
    'Growth': 'Crescimento',
    'Enterprise': 'Empresarial',
    'Team Monthly Plan': 'Plano Mensal de Equipe',
    'Managed Cloud (Annual)': 'Cloud Gerenciado (Anual)',
    'Private VPS (Annual)': 'VPS Privado (Anual)',
    'Flexible monthly billing · fast team onboarding': 'Assinatura mensal flexível · início rápido para equipes',
    'Web/H5 live chat, AI knowledge base & Open API': 'Chat ao vivo Web/H5 + base de conhecimento IA e API aberta',
    'Instant Telegram notifications & 2-way replies': 'Notificações instantâneas e resposta bidirecional no Telegram',
    'Unlimited seats · \$0 per-seat tax (~\$66.6/mo)': 'Assentos ilimitados · R\$0 por agente (~R\$144/mês)',
    '24/7 AI Knowledge Base Auto-Reply & Agent Copilot': 'Atendimento IA 24/7 com base de conhecimento + copiloto',
    '2-Way Telegram live replies & up to 3 domains': 'Respostas bidirecionais no Telegram e até 3 domínios',
    'Dedicated Private VPS deployment · 100% data ownership': 'Implantação em servidor dedicado · 100% soberania de dados',
    'Unlimited seats & domains · Verified Visitor SSO': 'Assentos e domínios ilimitados · SSO verificado de visitantes',
    '100% White-Label, S3 storage & dedicated onboarding': 'White-label completo, arquivo S3 e suporte 1 a 1',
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
            ? Colors.white.withValues(alpha: 0.85)
            : const Color(0xFF64748B);
        final border = lightOnDark
            ? Colors.white.withValues(alpha: 0.30)
            : (dark
                ? theme.colorScheme.outlineVariant
                : const Color(0xFFE2E7FF));
        final bg = flat
            ? Colors.transparent
            : (lightOnDark
                ? Colors.white.withValues(alpha: 0.16)
                : (dark ? theme.colorScheme.surfaceContainerHigh : Colors.white));
        final labelText = currentMeta.label;

        return PopupMenuButton<String>(
          tooltip: AppLocale.tr('切换界面语言', 'Switch language'),
          offset: const Offset(0, 42),
          elevation: 10,
          shadowColor: const Color(0x26131B2E),
          color: dark ? theme.colorScheme.surfaceContainerHigh : Colors.white,
          surfaceTintColor: Colors.transparent,
          constraints: const BoxConstraints(minWidth: 256),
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
                  subLabel: AppLocale.subLabel(item.code, currentCode),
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
                  softWrap: false,
                  overflow: TextOverflow.fade,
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
  /// 创建一条带国旗徽章、双语标签与圆角悬停态的语言选项。
  ///
  /// [code] 为受支持的 6 语种代码，[subLabel] 为当前界面语言下的译名（同语种时为空），
  /// [selected] 为 true 时展示浅蓝圆角选中态与右侧对勾。
  const _LanguageMenuEntry({
    required this.code,
    required this.label,
    required this.subLabel,
    required this.selected,
    this.dark = false,
  });

  final String code;
  final String label;
  final String subLabel;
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
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? activeText : normalText,
                      ),
                    ),
                    if (widget.subLabel.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        widget.subLabel,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: selected
                              ? activeText.withValues(alpha: 0.85)
                              : (dark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF94A3B8)),
                        ),
                      ),
                    ],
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
          final sub = AppLocale.subLabel(code, currentCode);
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            splashFactory: NoSplash.splashFactory,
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
                    : (dark
                        ? const Color(0x00283148)
                        : const Color(0x00FFFFFF)),
                borderRadius: BorderRadius.circular(10),
                border: selected
                    ? Border.all(color: scheme.primary.withAlpha(90))
                    : Border.all(
                        color: dark
                            ? const Color(0x00283148)
                            : const Color(0x00FFFFFF),
                      ),
                boxShadow: !dark
                    ? [
                        BoxShadow(
                          color: selected
                              ? const Color(0x12131B2E)
                              : const Color(0x00131B2E),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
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
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(width: 5),
                    Text(
                      sub,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant.withAlpha(180),
                      ),
                    ),
                  ],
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
