import 'package:flutter/material.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';

/// 通语控制台主题：v2 活力改版（B 高密高效 + 视觉活力）。
///
/// 主蓝 #3263ff、正文 #0c1d40、弱文 #637b9e；
/// 辅色青绿 / 琥珀 / 浅紫 / 品红；渐变主按钮与蓝色发光。
class RelayTheme {
  const RelayTheme._();

  /// 品牌主色（KitSpry Luminous Stripe Edition）。
  static const Color seed = Color(0xFF635BFF);
  static const Color blue = Color(0xFF635BFF);
  static const Color indigo = Color(0xFF635BFF);
  static const Color blueSoft = Color(0xFFF2F3FF);
  static const Color blueDeep = Color(0xFF5347EE);
  static const Color blueGlow = Color(0x33635BFF);

  /// 正文与弱文。
  static const Color ink = Color(0xFF131B2E);
  static const Color muted = Color(0xFF55607A);

  /// 辅色与语义按钮色。
  static const Color teal = Color(0xFF059669);
  static const Color tealSoft = Color(0xFFECFDF5);
  static const Color resolveTint = Color(0xFFECFDF5);
  static const Color resolveBorder = Color(0xFFA7F3D0);
  static const Color amber = Color(0xFFF59F00);
  static const Color amberSoft = Color(0xFFFFF4DF);
  static const Color violet = Color(0xFF7928CA);
  static const Color violetSoft = Color(0xFFF2F3FF);
  static const Color magenta = Color(0xFFE64980);
  static const Color magentaSoft = Color(0xFFFFF0F6);

  /// 表面与描边。
  static const Color canvasLight = Color(0xFFFAF8FF);
  static const Color pageBg = Color(0xFFFAF8FF);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceLowLight = Color(0xFFF2F3FF);
  static const Color surfaceLavender = Color(0xFFF2F3FF);
  static const Color borderLight = Color(0xFFE2E7FF);
  static const Color borderStrongLight = Color(0xFFD0D7F7);
  static const Color inkLight = ink;
  static const Color inkMutedLight = muted;

  /// 会话列表选中行。
  static const Color listSelectedLight = Color(0xFFF2F3FF);
  static const Color listSelectedDark = Color(0xFF1E283D);

  /// 侧栏宽轨与折叠轨宽度。
  static const double agentSidebarWidth = 244;
  static const double agentRailWidth = 68;
  static const double platformRailWidth = 220;
  static const Color railBackgroundLight = Color(0xFFFFFFFF);
  static const Color railBorderLight = Color(0xFFE2E7FF);

  /// 消息区画布。
  static const Color chatCanvasLight = Color(0xFFFAF8FF);
  static const Color chatCanvasDark = Color(0xFF111418);

  /// 坐席 / 访客气泡。
  static const Color agentBubbleLight = Color(0xFFECEBFF);
  static const Color agentBubbleDark = Color(0xFF635BFF);
  static const Color visitorBubbleLight = Color(0xFFFFFFFF);
  static const Color visitorBubbleDark = Color(0xFF2A2F38);

  /// 语义色。
  static const Color success = teal;
  static const Color warning = amber;
  static const Color tertiary = Color(0xFF8492A6);

  /// 圆角基准。
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 18;

  /// 主按钮渐变：高对比饱和紫蓝，确保纯白文字清晰可读。
  static const LinearGradient actionGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF635BFF), Color(0xFF4F46E5)],
    stops: [0.0, 1.0],
  );

  /// 访客多色头像柔和底色：避开品牌紫蓝，使访客与坐席头像在会话流中清晰区分。
  static Color avatarTray(String seed, {bool soft = true}) {
    final palettes = soft
        ? const [
            Color(0xFFDBEAFE),
            Color(0xFFD1FAE5),
            Color(0xFFFEF3C7),
            Color(0xFFFFE4E6),
            Color(0xFFCCFBF1),
          ]
        : const [
            Color(0xFF1D4ED8),
            Color(0xFF047857),
            Color(0xFFB45309),
            Color(0xFFBE123C),
            Color(0xFF0F766E),
          ];
    var h = 0;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return palettes[h % palettes.length];
  }

  /// 访客头像文字高对比色，与 [avatarTray] 柔和底色一一对应。
  static Color avatarInk(String seed) {
    const inks = [
      Color(0xFF1D4ED8),
      Color(0xFF047857),
      Color(0xFFB45309),
      Color(0xFFBE123C),
      Color(0xFF0F766E),
    ];
    var h = 0;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return inks[h % inks.length];
  }

  static const LinearGradient tealGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF10B981), Color(0xFF006C4A)],
  );

  static const LinearGradient loginHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF635BFF),
      Color(0xFF5347EE),
      Color(0xFF6B21A8),
      Color(0xFF7928CA),
    ],
    stops: [0.0, 0.35, 0.78, 1.0],
  );

  static const LinearGradient workspaceWash = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFAF8FF), Color(0xFFF2F3FF), Color(0xFFFAF8FF)],
    stops: [0.0, 0.4, 1.0],
  );

  static List<BoxShadow> softShadow(Brightness brightness) => [
        BoxShadow(
          color: brightness == Brightness.dark
              ? Colors.black.withOpacity(0.35)
              : const Color(0x0D131B2E),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
        BoxShadow(
          color: brightness == Brightness.dark
              ? Colors.black.withOpacity(0.2)
              : const Color(0x07131B2E),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> cardShadow(Brightness brightness) => [
        BoxShadow(
          color: brightness == Brightness.dark
              ? Colors.black.withOpacity(0.4)
              : const Color(0x0F131B2E),
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
        BoxShadow(
          color: brightness == Brightness.dark
              ? Colors.black.withOpacity(0.2)
              : const Color(0x07131B2E),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> popShadow([Color color = blue]) => [
        BoxShadow(
          color: color.withOpacity(0.22),
          blurRadius: 40,
          offset: const Offset(0, 14),
        ),
      ];

  static List<BoxShadow> agentBubbleShadow() => [
        BoxShadow(
          color: blue.withOpacity(0.20),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
    );
    return _base(scheme.copyWith(
      primary: seed,
      primaryContainer: blueSoft,
      onPrimary: Colors.white,
      onPrimaryContainer: blueDeep,
      secondary: muted,
      secondaryContainer: const Color(0xFFEEF2F8),
      tertiary: violet,
      tertiaryContainer: violetSoft,
      surface: surfaceLight,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF7F9FD),
      surfaceContainer: const Color(0xFFF1F4FA),
      surfaceContainerHigh: const Color(0xFFEBEFF7),
      surfaceContainerHighest: surfaceLowLight,
      outlineVariant: borderLight,
      outline: muted,
      onSurface: ink,
      onSurfaceVariant: muted,
      error: const Color(0xFFE5484D),
    ));
  }

  static ThemeData dark() {
    // Light-only product: keep the method for MaterialApp wiring,
    // but never expose a dark palette to agents.
    return light();
  }

  // Web CanvasKit 必须用本地清单字体；系统名与 Plus Jakarta（仅 CSS @font-face）
  // Skia 都看不见，写进 fallback 只会触发 gstatic 拉片、国内闪方框。
  static const List<String> _fontFamily = <String>[
    'SportsChinese',
  ];

  // ChatEmoji 由 web_emoji_font.dart 首屏后注册；KeenChatJP / KeenChatKR 补齐日韩增补字形。
  static const List<String> _cjkFallback = <String>[
    'SportsChinese',
    'KeenChatJP',
    'KeenChatKR',
    'ChatEmoji',
  ];

  static ThemeData _base(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final textTheme = ThemeData(
      brightness: scheme.brightness,
      useMaterial3: true,
      colorScheme: scheme,
    ).textTheme.apply(
          fontFamily: _fontFamily.first,
          fontFamilyFallback: _cjkFallback,
        );

    final baseTypography = Typography.material2021(colorScheme: scheme);
    // 统一中英文排版几何度量，避免 Locale 在 zh/en 间切换时因 dense/englishLike 差异引发整页行高跳动。
    final unifiedTypography = Typography(
      black: baseTypography.black,
      white: baseTypography.white,
      englishLike: baseTypography.dense,
      dense: baseTypography.dense,
      tall: baseTypography.dense,
    );

    final radius = BorderRadius.circular(radiusLg);

    // 不要把 fontFamily 挂到 ThemeData 根上：CanvasKit 会让 Material Icons
    // 跟着走中文字体栈，图标变空白。中文只通过 textTheme 注入。
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      typography: unifiedTypography,
      textTheme: textTheme.copyWith(
        titleLarge: textTheme.titleLarge?.copyWith(
            fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleMedium: textTheme.titleMedium
            ?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
        titleSmall: textTheme.titleSmall
            ?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600),
        bodyMedium: textTheme.bodyMedium?.copyWith(fontSize: 13, height: 1.55),
        bodySmall: textTheme.bodySmall?.copyWith(fontSize: 12, height: 1.5),
        labelMedium: textTheme.labelMedium
            ?.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
        labelSmall: textTheme.labelSmall?.copyWith(fontSize: 11),
        headlineSmall: textTheme.headlineSmall?.copyWith(
          fontSize: 25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      primaryTextTheme: textTheme,
      iconTheme: IconThemeData(size: 20, color: scheme.onSurfaceVariant),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(56, 34),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          // 按钮会用这份 textStyle 换掉默认字体。不带中文字体时，中文标签在 CanvasKit 上是空的。
          textStyle: _buttonText(13, FontWeight.w500),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(68, 34),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          elevation: 0.5,
          shadowColor: const Color(0x14131B2E),
          textStyle: _buttonText(13, FontWeight.w500),
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8)),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: scheme.outlineVariant, width: 1.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
        trackColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.selected)) {
            return seed;
          }
          return isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
        }),
        trackOutlineColor:
            const WidgetStatePropertyAll<Color>(Colors.transparent),
        trackOutlineWidth: const WidgetStatePropertyAll<double>(0),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd)),
        side: BorderSide(color: scheme.outlineVariant),
        showCheckmark: false,
        labelStyle: _buttonText(12, FontWeight.w500),
        backgroundColor: scheme.surface,
        selectedColor: scheme.primaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      ),
      fontFamilyFallback: _cjkFallback,
      scaffoldBackgroundColor: isDark ? const Color(0xFF0F1218) : canvasLight,
      appBarTheme: AppBarTheme(
        toolbarHeight: 54,
        titleSpacing: 16,
        shape: Border(
            bottom: BorderSide(color: scheme.outlineVariant.withOpacity(0.85))),
        scrolledUnderElevation: 0,
        backgroundColor:
            isDark ? const Color(0xFF171B22) : Colors.white.withOpacity(0.92),
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: BrowserChrome.overlayFor(
            isDark ? const Color(0xFF171B22) : Colors.white),
        elevation: 0,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          fontFamily: _fontFamily.first,
          fontFamilyFallback: _cjkFallback,
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: isDark ? const Color(0xFF171B22) : railBackgroundLight,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.primary, size: 22),
        unselectedIconTheme:
            IconThemeData(color: scheme.onSurfaceVariant, size: 22),
        labelType: NavigationRailLabelType.none,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF171B22) : Colors.white,
        indicatorColor: scheme.primaryContainer,
        height: 60,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: seed,
          foregroundColor: Colors.white,
          minimumSize: const Size(68, 34),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: _buttonText(13, FontWeight.w600),
          elevation: 1,
          shadowColor: const Color(0x38584EF2),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8)),
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface.withOpacity(0.96),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: blueGlow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: scheme.outlineVariant.withOpacity(0.9)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? const Color(0xFF171B22) : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 16,
        shadowColor: const Color(0x24131B2E),
        titleTextStyle: TextStyle(
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
          fontFamily: _fontFamily.first,
          fontFamilyFallback: _cjkFallback,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? const Color(0xFF1B2232) : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x26131B2E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        textStyle: uiText(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: scheme.outlineVariant,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashFactory: NoSplash.splashFactory,
        labelStyle: uiText(fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: uiText(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStatePropertyAll(scheme.surfaceContainerLow),
        headingRowHeight: 36,
        dataRowMinHeight: 42,
        dataRowMaxHeight: 52,
        horizontalMargin: 14,
        columnSpacing: 16,
        headingTextStyle: uiText(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
        dataTextStyle: uiText(fontSize: 13, color: scheme.onSurface),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(_buttonText(13, FontWeight.w500)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radiusMd)),
          ),
          side:
              WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
        ),
      ),
      visualDensity: VisualDensity.compact,
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 1,
        color: scheme.outlineVariant,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        hintStyle: TextStyle(
          fontSize: 13,
          color: scheme.onSurfaceVariant.withAlpha(160),
        ),
        labelStyle: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        helperStyle: TextStyle(
          fontSize: 11.5,
          color: scheme.onSurfaceVariant.withAlpha(170),
        ),
        errorMaxLines: 2,
        filled: true,
        fillColor: isDark ? const Color(0xFF1F2430) : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        dense: true,
        visualDensity: VisualDensity.compact,
      ),
      // 桌面大屏下 SnackBar 默认贴底居中，容易挡住输入框；加边距并允许关闭。
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
        insetPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd)),
      ),
      tooltipTheme:
          const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
    );
  }

  /// 按钮的 textStyle 会整份替换默认字体。中文必须写在这里，不能只靠 textTheme。
  static TextStyle _buttonText(double size, FontWeight weight) => TextStyle(
        fontFamily: _fontFamily.first,
        fontFamilyFallback: _cjkFallback,
        fontSize: size,
        fontWeight: weight,
      );

  /// 下拉框的 style 同样整份替换默认字体。只写字号和颜色时，网页上的中文是方框。
  static TextStyle uiText({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
  }) =>
      TextStyle(
        fontFamily: _fontFamily.first,
        fontFamilyFallback: _cjkFallback,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
      );

  /// 代码块用等宽字体排英文；中文不在这套字体里，必须回落到中文字体。
  static TextStyle codeText({
    double fontSize = 12,
    double height = 1.55,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: _cjkFallback,
        fontSize: fontSize,
        height: height,
        color: color,
      );

  static Color chatCanvas(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? chatCanvasDark : chatCanvasLight;

  static Color agentBubble(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? agentBubbleDark : agentBubbleLight;

  static Color visitorBubble(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
          ? visitorBubbleDark
          : visitorBubbleLight;

  static Color listSelected(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
          ? listSelectedDark
          : listSelectedLight;

  static Color tagTint(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
          ? scheme.secondaryContainer.withAlpha(120)
          : scheme.secondaryContainer.withAlpha(180);
}
