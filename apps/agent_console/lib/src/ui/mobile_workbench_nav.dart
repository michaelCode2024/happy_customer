import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tongyu_agent_console/src/realtime/console_socket.dart';
import 'package:tongyu_agent_console/src/state/session_controller.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/notification_center.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/util/app_locale.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart'
    if (dart.library.html) 'package:tongyu_agent_console/src/util/message_alert_web.dart';

/// 移动端专属顶部应用栏（MobileTopAppBar）：
/// 提供客服身份头像与在线状态指示、租户工作空间、连接状态与通知/声音控制。
class MobileTopAppBar extends StatelessWidget implements PreferredSizeWidget {
  const MobileTopAppBar({
    super.key,
    required this.session,
    required this.workbench,
    required this.title,
    required this.onNotificationConversation,
    this.onShowQueue,
    this.onTapAvatar,
  });

  final SessionController session;
  final WorkbenchController workbench;
  final String title;
  final ValueChanged<String> onNotificationConversation;
  final VoidCallback? onShowQueue;
  final VoidCallback? onTapAvatar;

  @override
  Size get preferredSize => const Size.fromHeight(WbTokens.mobileHeaderHeight);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final agent = session.agent;

    final status = MediaQuery.paddingOf(context).top;
    return WorkspaceHeaderBackground(
      child: Container(
        height: preferredSize.height + status,
        padding: EdgeInsets.only(top: status, left: 12, right: 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isDark
                  ? theme.colorScheme.outlineVariant.withAlpha(50)
                  : const Color(0xFFE8EEF5),
              width: 0.8,
            ),
          ),
        ),
        child: Row(
          children: [
            // 坐席头像与在线状态
            InkWell(
              onTap: onTapAvatar,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(4.0),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF701CEB), Color(0xFF641BCF)],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: RelayTheme.blue.withAlpha(50),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        (agent?.displayName.isNotEmpty ?? false)
                            ? agent!.displayName.characters.first
                            : '座',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: workbench.socketState == SocketState.open
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? theme.colorScheme.surface
                                : Colors.white,
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            // 标题与租户空间
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                          child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? theme.colorScheme.onSurface
                              : RelayTheme.ink,
                        ),
                      )),
                      if (workbench.queued > 0) ...[
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: onShowQueue,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF4E5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFFFFD8A8),
                                width: 0.6,
                              ),
                            ),
                            child: Text(
                              '${workbench.queued} 待领',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFD97706),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    session.tenant?.name ?? AppLocale.tr('工作空间', 'Workspace'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color:
                          isDark ? theme.colorScheme.outline : RelayTheme.muted,
                    ),
                  ),
                ],
              ),
            ),
            // 语言切换保留在「更多」，会话顶栏只放接待时常用的操作。
            messageSoundButton(
              api: session.api,
              onTestInAppPush: workbench.previewInAppPush,
              mobileToolbar: true,
            ),
            NotificationCenter(
              mobileToolbar: true,
              api: session.api,
              onConversation: onNotificationConversation,
              listenable: workbench,
              revisionGetter: () => workbench.ticketRevision,
            ),
          ],
        ),
      ),
    );
  }
}

/// 移动端专属底部导航栏（MobileBottomNavBar）：
/// 契合手机单手操作的经典 4 栏布局，支持红点/未读数字角标和原生触感反馈。
class MobileBottomNavBar extends StatelessWidget {
  const MobileBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.unreadCount,
    this.showKnowledge = true,
    this.showTickets = true,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final int unreadCount;
  final bool showKnowledge;
  final bool showTickets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    // Home 条画在栏内，背景铺到底，图标停在安全距离之上。
    final barColor = isDark ? theme.colorScheme.surface : Colors.white;

    return BrowserBarChrome.bottom(
      color: barColor,
      child: Container(
        decoration: BoxDecoration(
          color: barColor,
          border: Border(
            top: BorderSide(
              color: isDark
                  ? theme.colorScheme.outlineVariant.withAlpha(50)
                  : const Color(0xFFE8EEF5),
              width: 0.8,
            ),
          ),
        ),
        // 按钮的触控高度保持一致，系统手势区只增加背景，不挤压标签。
        constraints: BoxConstraints(minHeight: 64 + bottomPadding),
        padding: EdgeInsets.only(top: 3, bottom: 3 + bottomPadding),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(
              index: 0,
              label: AppLocale.tr('会话', 'Chats'),
              asset: 'assets/icons/nav_chat.png',
              badgeCount: unreadCount,
            ),
            if (showTickets)
              _buildNavItem(
                index: 1,
                label: AppLocale.tr('工单', 'Tickets'),
                asset: 'assets/icons/nav_tickets.png',
              ),
            if (showKnowledge)
              _buildNavItem(
                index: showTickets ? 2 : 1,
                label: AppLocale.tr('知识库', 'KB'),
                asset: 'assets/icons/nav_knowledge.png',
              ),
            _buildNavItem(
              index: 1 + (showKnowledge ? 1 : 0) + (showTickets ? 1 : 0),
              label: AppLocale.tr('更多', 'More'),
              asset: 'assets/icons/nav_more.png',
            ),
          ],
        ),
      ),
    );
  }

  Widget _navIcon(String asset, bool selected) {
    final image = Image.asset(asset,
        width: selected ? 29 : 26,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.high);
    if (selected) return image;
    // 保留图标内部的白色笔画和明暗层次，避免纯色蒙版把票据和书页涂成实心。
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        .24, .60, .06, 0, 6,
        .24, .60, .06, 0, 16,
        .24, .60, .06, 0, 36,
        0, 0, 0, 1, 0,
      ]),
      child: image,
    );
  }

  /// 构建底部导航项，选中态采用淡紫胶囊高亮框配双色调矢量图标与粗体文字。
  Widget _buildNavItem({
    required int index,
    required String label,
    required String asset,
    int? badgeCount,
  }) {
    final selected = currentIndex == index;
    return Expanded(
      child: Semantics(
          selected: selected,
          button: true,
          child: InkWell(
            onTap: () {
              if (!selected) {
                HapticFeedback.lightImpact();
                onTap(index);
              }
            },
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: SizedBox(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 56,
                            height: 36,
                            decoration: BoxDecoration(
                                color: selected
                                    ? RelayTheme.blueSoft
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(24)),
                            alignment: Alignment.center,
                            child: _navIcon(asset, selected)),
                        if (badgeCount != null && badgeCount > 0)
                          Positioned(
                            top: -1,
                            right: -3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4.5, vertical: 1),
                              constraints: const BoxConstraints(
                                  minWidth: 16, minHeight: 16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF3B30),
                                borderRadius: BorderRadius.circular(99),
                                border:
                                    Border.all(color: Colors.white, width: 1.2),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                badgeCount > 99 ? '99+' : '$badgeCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 14 / 12,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? RelayTheme.indigo
                            : const Color(0xFF55607A),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )),
    );
  }
}

/// 手机底栏「更多」入口项：按业务分组展示，点进各功能页。
class MobileMoreEntry {
  const MobileMoreEntry({
    required this.label,
    required this.group,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String group;
  final IconData icon;
  final VoidCallback onTap;
}

/// 手机「更多」枢纽页：替代原来的 bottom sheet，做成完整页面更像原生 App。
class MobileMoreHubPage extends StatelessWidget {
  const MobileMoreHubPage({
    super.key,
    required this.entries,
    this.agentName,
    this.tenantName,
    this.onOpenSettings,
    this.onSignOut,
    this.header,
  });

  final List<MobileMoreEntry> entries;
  final String? agentName;
  final String? tenantName;
  final VoidCallback? onOpenSettings;

  /// 点击底部独立「退出登录」卡片时的确认回调。
  final VoidCallback? onSignOut;

  /// 页顶附加入口（如网页版「系统更新」），避免埋进设置子页后找不到。
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark || BrowserChrome.fixedStatusBar
        ? theme.scaffoldBackgroundColor
        : const Color(0xFFF2F4F8);
    final card = isDark ? theme.colorScheme.surface : Colors.white;

    // 按 group 保序聚合，同一组内顺序与菜单配置一致。
    final groups = <String, List<MobileMoreEntry>>{};
    for (final e in entries) {
      (groups[e.group.isEmpty ? '其它' : e.group] ??= []).add(e);
    }

    return BrowserBarChrome.top(
      color: bg,
      child: ColoredBox(
        color: bg,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLocale.tr('更多', 'More'),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 22,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const LanguageSwitchButton(compact: true),
                    ],
                  ),
                ),
              ),
            ),
            if (agentName?.isNotEmpty == true || tenantName?.isNotEmpty == true)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Material(
                    color: card,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      onTap: onOpenSettings,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 4),
                      leading: CircleAvatar(
                        backgroundColor: RelayTheme.blueSoft,
                        foregroundColor: RelayTheme.indigo,
                        child: Text(agentName?.isNotEmpty == true
                            ? agentName!.characters.first
                            : '客'),
                      ),
                      title: Text(
                          agentName?.isNotEmpty == true
                              ? agentName!
                              : tenantName!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      subtitle: tenantName?.isNotEmpty == true &&
                              agentName?.isNotEmpty == true
                          ? Text(tenantName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13, color: RelayTheme.muted))
                          : null,
                      trailing: onOpenSettings == null
                          ? null
                          : const Icon(Icons.chevron_right_rounded,
                              color: RelayTheme.muted),
                    ),
                  ),
                ),
              ),
            if (header != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Material(
                    color: card,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: header,
                  ),
                ),
              ),
            for (final entry in groups.entries) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                  child: Text(
                    entry.key,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: card,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.value.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: 60,
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.55),
                            ),
                          _MoreHubTile(entry: entry.value[i]),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (onOpenSettings != null && !entries.any((e) => e.label == '设置'))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Material(
                    color: card,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: _MoreHubTile(
                      entry: MobileMoreEntry(
                        label: '设置',
                        group: '个人设置',
                        icon: Icons.settings_outlined,
                        onTap: onOpenSettings!,
                      ),
                    ),
                  ),
                ),
              ),
            if (onSignOut != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: isDark
                          ? const Color(0xFFFDA4AF)
                          : const Color(0xFFCB2948),
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: onSignOut,
                    child: Text(AppLocale.tr('退出登录', 'Sign Out')),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

class _MoreHubTile extends StatelessWidget {
  const _MoreHubTile({required this.entry});

  final MobileMoreEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedGlyph = KeenChatIconPalettes.glyphForIconData(entry.icon);
    final palette = switch (resolvedGlyph) {
      KeenChatGlyph.groups => KeenChatIconPalettes.groups,
      KeenChatGlyph.stats => KeenChatIconPalettes.analytics,
      KeenChatGlyph.integrations => KeenChatIconPalettes.integration,
      KeenChatGlyph.automation => KeenChatIconPalettes.ai,
      KeenChatGlyph.channels => KeenChatIconPalettes.channels,
      KeenChatGlyph.enterprise => KeenChatIconPalettes.enterprise,
      KeenChatGlyph.settings => KeenChatIconPalettes.settings,
      _ => KeenChatIconPalettes.inbox,
    };
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        entry.onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            KeenChatColorBadge(
              icon: entry.icon,
              glyph: resolvedGlyph,
              palette: palette,
              size: 32,
              iconSize: 17,
              radius: 9,
              filled: true,
              elevated: false,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                entry.label,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 15.5,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
            ),
          ],
        ),
      ),
    );
  }
}
