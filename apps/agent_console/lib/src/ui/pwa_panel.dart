import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../api/tongyu_api.dart';
import '../util/pwa_bridge.dart';
import 'desk_bar.dart';
import 'desk_notice.dart';
import 'keenchat_color_icons.dart';

/// 安装、离线就绪和版本更新使用同一个入口，避免把浏览器权限误当成已开启。
class PwaPanel extends StatefulWidget {
  const PwaPanel(
      {super.key,
      this.api,
      this.onReconnect,
      this.settingsOnly = false,
      this.hideUpdateBanner = false,
      this.autoPrompt = true});
  final TongYuApi? api;
  final bool settingsOnly;
  final bool hideUpdateBanner;

  /// 根上已经会弹出更新框。工作台这一条只留横幅，避免两个入口同时各弹一次。
  final bool autoPrompt;
  final Future<void> Function()? onReconnect;
  @override
  State<PwaPanel> createState() => _PwaPanelState();
}

class _PwaPanelState extends State<PwaPanel> {
  Timer? _timer;
  Map<String, dynamic> _status = {};
  bool _busy = false;
  bool _prompting = false;
  bool _offline = false;
  @override
  void initState() {
    super.initState();
    _status = pwaStatus();
    _offline = browserOffline || (widget.api?.isOffline ?? false);
    if (kIsWeb &&
        !widget.settingsOnly &&
        Uri.base.queryParameters['install'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(pwaAction('consumeInstallRequest'));
        if (mounted && pwaStatus()['installed'] != true) _installation();
      });
    }
    if (widget.autoPrompt) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _offerUpdate());
    }
    if (kIsWeb)
      _timer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (!mounted) return;
        final wasBrowserOffline = _status['offline'] == true;
        setState(() {
          _status = pwaStatus();
          _offline = browserOffline || (widget.api?.isOffline ?? false);
        });
        if (widget.autoPrompt) unawaited(_offerUpdate());
        if (wasBrowserOffline && !browserOffline) unawaited(_reconnect());
      });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _offerUpdate() async {
    if (!mounted ||
        widget.settingsOnly ||
        _prompting ||
        _status['update'] != true ||
        ModalRoute.of(context)?.isCurrent != true) return;
    _prompting = true;
    try {
      if (await pwaAction('claimUpdatePrompt') == 'show' && mounted)
        await _confirmUpdate();
    } finally {
      _prompting = false;
    }
  }

  Future<void> _confirmUpdate() async {
    // 更新说明来自等待激活的 worker，避免把当前版本说明配到下一个版本。
    final raw = pwaStatus()['updateRelease'];
    final release = raw is Map ? raw : const {};
    final version = (release['version'] ?? '').toString();
    final rawNotes = release['notes'];
    final notes =
        rawNotes is List ? rawNotes.whereType<String>().toList() : <String>[];
    final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (c) => PopScope(
            canPop: false,
            child: AlertDialog(
                title: const Text('KeenChat有新版本'),
                content: SizedBox(
                    width: 400,
                    child: SingleChildScrollView(
                        child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (version.isNotEmpty)
                          Text('版本 $version',
                              style: Theme.of(c).textTheme.titleSmall),
                        const SizedBox(height: 12),
                        if (notes.isEmpty) const Text('新版本已下载，可以立即更新。'),
                        for (final note in notes)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text('• $note')),
                        const SizedBox(height: 12),
                        const Text(
                            '页面将重新加载。尚未发送的附件需要重新选择；正在录音时请先完成录音。'),
                      ],
                    ))),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('立即更新')),
                ])));
    if (ok != true || !mounted) return;
    // 更新期间先占住提示，避免另一个入口把同一个更新框再打开。
    await pwaAction('holdUpdate');
    var handedOff = false;
    try {
      if (!mounted) return;
      final message = await pwaAction('update');
      handedOff = message == '正在更新…';
      if (mounted && message.isNotEmpty) {
        showDeskNotice(context, message);
      }
    } finally {
      if (!handedOff) await pwaAction('releaseUpdate');
    }
  }

  Future<void> _reconnect() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // 联网后先重新鉴权，权限撤销时不能继续把旧数据冒充最新状态。
      await widget.api?.me();
      await widget.onReconnect?.call();
    } catch (_) {
      if (mounted)
        showDeskNotice(context, '暂时无法同步，请检查网络后重试',
            icon: Icons.error_outline, accent: const Color(0xFFE03131));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _action(String action) async {
    final message = await pwaAction(action);
    if (mounted && message.isNotEmpty)
      showDeskNotice(context, message);
  }

  void _installation() {
    final status = pwaStatus();
    if (status['installed'] == true) return;
    final ios = status['ios'] == true;
    final embedded = status['embedded'] == true;
    final android = status['android'] == true;
    final steps = embedded
        ? ['点击当前浏览器右上角菜单', '选择在系统浏览器中打开，苹果建议使用 Safari', '在浏览器中重新点击添加到桌面']
        : ios
            ? [
                '点击浏览器的分享按钮（方框向上箭头）',
                '选择「添加到主屏幕」，如未看到请向下滚动菜单',
                '如有「作为 Web App 打开」请保持开启，再点击「添加」',
                '回到主屏幕，点击「KeenChat」图标打开'
              ]
            : android
                ? [
                    '点击下方「继续安装」，在浏览器弹窗中确认',
                    '如没有弹窗，打开浏览器右上角菜单，选择「安装应用」或「添加到主屏幕」',
                    '安装完成后，从主屏幕的「KeenChat」图标打开'
                  ]
                : [
                    '点击下方「继续安装」，在浏览器弹窗中确认',
                    '如没有弹窗，使用地址栏安装图标或浏览器菜单中的「安装应用」；建议使用 Chrome 或 Edge',
                    '安装完成后，从桌面或应用列表打开「KeenChat」'
                  ];
    showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(ios ? '将KeenChat添加到主屏幕' : '安装KeenChat应用'),
              content: SizedBox(
                  width: 400,
                  child: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(embedded
                            ? '当前为应用内浏览器，请先切换到系统浏览器。'
                            : ios
                                ? '苹果需要你在浏览器菜单里确认，网页无法替你完成添加。'
                                : '由浏览器完成安装，无需下载安装包。'),
                        const SizedBox(height: 16),
                        for (var i = 0; i < steps.length; i++)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                        radius: 12,
                                        child: Text('${i + 1}',
                                            style:
                                                const TextStyle(fontSize: 12))),
                                    const SizedBox(width: 12),
                                    Expanded(child: Text(steps[i])),
                                  ])),
                        const Text('已添加过？直接从桌面图标打开即可，无需重复安装。'),
                      ]))),
              actions: [
                if (!ios && !embedded)
                  FilledButton(
                      onPressed: () async {
                        // 保留这次点击的用户激活，直接调用浏览器安装；无弹窗时保留操作步骤。
                        final result = await pwaAction('install');
                        if (mounted && ctx.mounted)
                          showDialog<void>(
                              context: ctx,
                              builder: (c) => AlertDialog(
                                      title: const Text('安装提示'),
                                      content: Text(result),
                                      actions: [
                                        TextButton(
                                            onPressed: () => Navigator.pop(c),
                                            child: const Text('知道了'))
                                      ]));
                      },
                      child: const Text('继续安装')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('知道了')),
              ],
            ));
  }

  // ignore: unused_element
  void _details() => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
            title: const Text('安装与离线使用'),
            content: const SizedBox(
                width: 420,
                child: SingleChildScrollView(
                    child: Text(
                        'iPhone / iPad：使用 Safari 打开工作台，点「分享 → 添加到主屏幕」，然后从桌面图标打开。\n\n'
                        '安卓 / 电脑：点击「安装应用」，或使用浏览器菜单中的安装入口。\n\n'
                        '首次联网打开后，可在个人设置 → 外观与通知中确认「离线资源已就绪」。离线只能查看本账号最近查看过的会话文字；没发出去的消息不会保存本机草稿，未缓存的会话与附件仍需联网。\n\n'
                        '应用会在联网启动、回到前台和持续使用时自动检查更新，并在后台下载。新版本就绪后会提示；点击「更新应用」后才会重载，无需重新添加桌面图标。也可点击下方「检查更新」。\n\n'
                        '离线时不会保存草稿，也不会自动补发消息；联网后先同步会话，确认回复仍适用再发送。首次登录、AI、附件上传、群聊和管理操作需要联网。\n\n'
                        '会话快照最多保留 24 小时，并有容量限制；退出账号会清理本账号离线数据。未发送的文字不会留在本机。浏览器或系统清理存储后，需重新联网准备。\n\n'
                        '后台通知需登录后在消息中心主动开启，并允许系统通知；iPhone / iPad 需 iOS 16.4 及以上和主屏幕应用。断网期间不能接收新消息。'))),
            actions: [
              TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    unawaited(_action('persist'));
                  },
                  child: const Text('申请保留本机数据')),
              if (pwaStatus()['installed'] != true)
                TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _installation();
                    },
                    child: const Text('添加到桌面')),
              TextButton(
                  onPressed: () => _action('checkUpdate'),
                  child: const Text('检查更新')),
              if (widget.api != null)
                TextButton(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                          context: ctx,
                          builder: (c) => AlertDialog(
                                  title: const Text('清理本账号离线数据？'),
                                  content:
                                      const Text('本机的会话快照将删除，服务端消息不受影响。'),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(c, false),
                                        child: const Text('取消')),
                                    TextButton(
                                        onPressed: () => Navigator.pop(c, true),
                                        child: const Text('清理'))
                                  ]));
                      if (confirmed == true)
                        await widget.api?.offlineStore?.clear(retire: false);
                    },
                    child: const Text('清理离线数据')),
              TextButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
            ],
          ));

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const SizedBox.shrink();
    final update = _status['update'] == true;

    if (widget.settingsOnly) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: scheme.primary.withAlpha(10),
          onTap: () async {
            await _action('checkUpdate');
            if (!mounted) return;
            setState(() => _status = pwaStatus());
            if (_status['update'] != true) return;
            await _confirmUpdate();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                const KeenChatColorBadge(
                  icon: Icons.system_update_alt_rounded,
                  palette: KeenChatIconPalettes.overview,
                  size: 32,
                  iconSize: 16,
                  radius: 9,
                  elevated: false,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        '系统更新',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        update ? '新版本已就绪，可立即更新' : '检查并安装网页版新版本',
                        style: TextStyle(
                          fontSize: 12,
                          color: update
                              ? const Color(0xFF635BFF)
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                update
                    ? const Icon(Icons.circle,
                        size: 10, color: Color(0xFF635BFF))
                    : Icon(Icons.chevron_right_rounded,
                        size: 20, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      );
    }

    // 仅在有新版本就绪时才展示热更新条
    if (!update || widget.hideUpdateBanner) {
      return const SizedBox.shrink();
    }

    return DeskBar(
      tone: DeskBarTone.info,
      message: 'KeenChat 工作台新版本已就绪，点击「立即更新」即可应用',
      actionLabel: '立即更新',
      onAction: _confirmUpdate,
    );
  }
}
