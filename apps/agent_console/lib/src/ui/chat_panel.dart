import 'package:tongyu_agent_console/src/ui/desk_notice.dart';
import 'package:tongyu_agent_console/src/ui/error_banner.dart';
import 'package:tongyu_agent_console/src/ui/keenchat_color_icons.dart';
import 'package:tongyu_agent_console/src/ui/luminous_controls.dart';
import 'package:tongyu_agent_console/src/ui/workspace_layout.dart';
import 'package:tongyu_agent_console/src/ui/ai_assist_panel.dart';
import 'package:tongyu_agent_console/src/ui/mobile_canned_sheet.dart';
import 'dart:async';
import 'package:tongyu_agent_console/src/ui/reception_guidance.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';

import 'package:tongyu_agent_console/src/api/models.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/util/notice.dart';
import 'package:tongyu_agent_console/src/util/attachment_picker.dart';
import 'package:tongyu_agent_console/src/util/clipboard_image.dart';
import 'package:tongyu_agent_console/src/util/browser_chrome.dart';
import 'package:tongyu_agent_console/src/util/voice_recording.dart';
import 'package:tongyu_agent_console/src/ui/composer_emoji_panel.dart';
import 'package:tongyu_agent_console/src/ui/voice_recorder_button.dart';
import 'package:tongyu_agent_console/src/util/format.dart';
import 'package:tongyu_agent_console/src/util/labels.dart';
import 'package:tongyu_agent_console/src/util/voice_player.dart';
import 'package:tongyu_agent_console/src/util/web_emoji_font.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';

/// The middle pane: the conversation itself.
///
/// The composer is the whole point of the screen, so everything else is arranged
/// to keep it in place: the header is one row, the thread scrolls under it, and
/// the composer never moves or changes height as messages arrive.
class ChatPanel extends StatefulWidget {
  const ChatPanel({
    super.key,
    required this.workbench,
    required this.picker,
    this.onOpenProfile,
    this.onOpenAiAssist,
    this.onBack,
    this.assistDraft,
    this.showInlineAssist = false,
    this.showOnboardingGuide = false,
    this.onSimulateVisitor,
    this.onOpenIntegrations,
    this.onOpenKnowledge,
  });

  final WorkbenchController workbench;
  final AttachmentPicker picker;

  /// Opens the customer sidebar; null hides the affordance on layouts that
  /// always show it.
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenAiAssist;
  final VoidCallback? onBack;
  final ValueNotifier<AssistResult?>? assistDraft;
  final bool showInlineAssist;

  /// 当前工作空间尚无会话时展示「30 秒快速体验与接入向导」卡片。
  final bool showOnboardingGuide;

  /// 触发打开同源独立访客聊天页进行实时试聊。
  final VoidCallback? onSimulateVisitor;

  /// 跳转至「渠道与接入」复制网站挂件代码或 H5 链接。
  final VoidCallback? onOpenIntegrations;

  /// 跳转至「知识库」查看或编辑预置问答条目。
  final VoidCallback? onOpenKnowledge;

  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

/// 让深层的小组件（气泡里的复制按钮、附件卡等）也能弹会话内的小提示，
/// 不用把回调一层层传下去。
class _ChatTipScope extends InheritedWidget {
  const _ChatTipScope({required this.showTip, required super.child});

  final ValueChanged<String> showTip;

  static void show(BuildContext context, String message) {
    context
        .dependOnInheritedWidgetOfExactType<_ChatTipScope>()
        ?.showTip(message);
  }

  @override
  bool updateShouldNotify(_ChatTipScope oldWidget) => false;
}

class _ChatPanelState extends State<ChatPanel> {
  final _composer = TextEditingController();
  final _composerFocus = FocusNode();
  final _scroll = ScrollController();
  final _searchField = TextEditingController();

  /// Files chosen but not yet sent. They are attached to the next message, which
  /// is what a chat client is expected to do.
  final List<Attachment> _pending = <Attachment>[];

  bool _noteMode = false;
  int _blockFlash = 0;
  bool _isAiDraft = false;
  bool _sending = false;
  bool _uploading = false;
  String? _uploadError;

  /// Guards the async clipboard probe so a held-down Ctrl+V cannot start two
  /// uploads before the first one has set [_uploading].
  bool _pasteInFlight = false;
  WebImagePasteBinding? _webPaste;
  final Map<String, int> _voiceDurations = {};

  /// 会话区里的一句话提示（发送被拦截、发送失败、已转发等）。
  /// 统一走右下角通知宿主的轻提示档，不再单独维护浮层与计时。
  void _showTip(String message) {
    widget.workbench.noticeHub.show(NoticeItem(
      id: 'chat-tip-${DateTime.now().microsecondsSinceEpoch}',
      kind: NoticeKind.toast,
      title: message,
    ));
  }

  /// 标记解决后的轻提示：统一走右下角通知宿主，带「查看已结束」入口。
  void _showResolveToast() {
    widget.workbench.noticeHub.show(NoticeItem(
      id: 'resolve-${DateTime.now().microsecondsSinceEpoch}',
      kind: NoticeKind.toast,
      title: '已标记解决',
      icon: Icons.check_circle_rounded,
      accent: const Color(0xFF12B886),
      actionLabel: '查看已结束',
      onAction: () => widget.workbench.setFilter(QueueFilter.resolved),
    ));
  }

  Future<void> _attachVoice(RecordedVoice voice) async {
    final conversationId = widget.workbench.selectedId;
    if (conversationId == null) throw StateError('请先选择会话');
    final uploaded = await widget.workbench.api.upload(
        conversationId: conversationId,
        fileName: voice.fileName,
        bytes: voice.bytes,
        contentType: voice.contentType);
    if (!mounted || widget.workbench.selectedId != conversationId) {
      throw StateError('会话已切换，请重新录制');
    }
    setState(() {
      _pending.add(Attachment(
          id: uploaded.id,
          fileName: uploaded.fileName,
          contentType: uploaded.contentType,
          sizeBytes: uploaded.sizeBytes,
          url: uploaded.url));
      _voiceDurations[uploaded.id] = voice.duration.inMilliseconds;
    });
  }

  /// 松手即发送。上传失败留在输入区，不把半截语音塞进会话。
  Future<void> _sendRecorded(RecordedVoice voice) async {
    if (_sending || _uploading) return;
    setState(() {
      _uploading = true;
      _uploadError = null;
    });
    try {
      await _attachVoice(voice);
    } catch (error) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _uploadError = error is StateError ? error.message : '$error';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _uploading = false);
    await _send();
  }

  /// The conversation whose draft is currently in the composer, and whether the
  /// server's copy has been read yet. Until it has, an empty composer means "not
  /// loaded" rather than "nothing written", so a save would erase a draft the
  /// agent left on another device.
  String? _draftConversationId;
  bool _draftLoaded = false;
  Timer? _draftDebounce;

  bool _searchOpen = false;
  Timer? _searchDebounce;

  /// The message currently flashing after a jump from search or the pin bar.
  int? _flashSequence;
  Timer? _flashTimer;

  Timer? _typingThrottle;
  bool _typingSent = false;

  /// Set while the thread is being re-laid out, so the auto-scroll does not
  /// fight the agent's own scrolling.
  bool _stickToBottom = true;
  bool _userScrolling = false;
  bool _bottomScrollQueued = false;

  /// 上次已跟随的列表最大滚动范围；仅内容变长时再跳底，避免滚动中反复 jumpTo 闪屏。
  double? _lastStickMaxExtent;
  String? _scrollConversationId;
  String? _lastMessageId;
  Timer? _readTimer;

  @override
  void initState() {
    super.initState();
    // 打开会话立刻拉表情字体，历史气泡不等点表情菜单。
    if (kIsWeb) {
      unawaited(ensureWebEmojiFont());
    }
    _readTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final id = widget.workbench.selectedId;
      if (mounted && _stickToBottom && _scroll.hasClients && id != null) {
        unawaited(widget.workbench.markRead(id));
      }
    });
    _scroll.addListener(_onScroll);
    // 安装包在按键里读剪贴板。网页的截图只在 paste 事件里，不能事后再读。
    HardwareKeyboard.instance.addHandler(_onPasteKey);
    _webPaste = bindWebImagePaste(
      accept: () =>
          _composerFocus.hasFocus &&
          !_pasteInFlight &&
          _canAttachPastedImage(),
      onFiles: (files) {
        unawaited(_attachPastedFiles(files));
      },
    );
    widget.workbench.addListener(_onWorkbenchChanged);
    widget.assistDraft?.addListener(_adoptAssist);
    _onWorkbenchChanged();
  }

  void _adoptAssist() {
    final result = widget.assistDraft?.value;
    if (result == null) return;
    _adoptResult(result);
  }

  String? _assistInteractionId;
  void _adoptResult(AssistResult result) {
    _assistInteractionId =
        result.interactionId.isEmpty ? null : result.interactionId;
    _insertAssist(result.text);
  }

  void _insertAssist(String text) {
    setState(() {
      _noteMode = false;
      _isAiDraft = true;
      _composer.text = text;
      _composer.selection = TextSelection.collapsed(offset: text.length);
    });
    _onComposerChanged(text);
    _composerFocus.requestFocus();
  }

  @override
  void didUpdateWidget(covariant ChatPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assistDraft != widget.assistDraft) {
      oldWidget.assistDraft?.removeListener(_adoptAssist);
      widget.assistDraft?.addListener(_adoptAssist);
    }
  }

  @override
  void dispose() {
    _webPaste?.cancel();
    HardwareKeyboard.instance.removeHandler(_onPasteKey);
    _readTimer?.cancel();
    if (_draftLoaded && _draftConversationId != null && !_noteMode) {
      unawaited(widget.workbench.api.saveDraft(
          _draftConversationId!, _composer.text,
          assistInteractionId: _assistInteractionId));
    }
    _draftDebounce?.cancel();
    _flashTimer?.cancel();
    _searchDebounce?.cancel();
    widget.workbench.removeListener(_onWorkbenchChanged);
    widget.assistDraft?.removeListener(_adoptAssist);
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    _searchField.dispose();
    _typingThrottle?.cancel();
    super.dispose();
  }

  /// Keeps the composer in step with the open conversation: a draft is fetched
  /// when one is opened, and saved as it is typed. The controller is the only
  /// place that knows both the open thread and the half-written answer, so this
  /// is where the two are joined.
  void _onWorkbenchChanged() {
    final id = widget.workbench.selectedId;
    final messages = widget.workbench.messages;
    final lastId = messages.isEmpty ? null : messages.last.id;
    if (id != _scrollConversationId) {
      _scrollConversationId = id;
      _lastMessageId = null;
      _stickToBottom = true;
      _userScrolling = false;
      _lastStickMaxExtent = null;
      _scrollToBottom();
    }
    if (lastId != _lastMessageId) {
      _lastMessageId = lastId;
      _scrollToBottom();
    }
    if (id == _draftConversationId) {
      return;
    }
    unawaited(_syncDraft(id));
  }

  Future<void> _syncDraft(String? conversationId) async {
    _draftDebounce?.cancel();
    final previous = _draftConversationId;
    if (_draftLoaded && previous != null && !_noteMode) {
      unawaited(widget.workbench.api.saveDraft(previous, _composer.text,
          assistInteractionId: _assistInteractionId));
    }
    _draftConversationId = conversationId;
    _draftLoaded = false;
    _isAiDraft = false;
    _assistInteractionId = null;
    _noteMode = false;
    _composer.clear();
    if (conversationId == null) {
      _draftLoaded = true;
      return;
    }
    Map<String, dynamic> draftData = {};
    try {
      draftData = await widget.workbench.api.draftData(conversationId);
    } catch (_) {/* 草稿读取失败不阻断接待。 */}
    final draft = asString(draftData['content']);
    // The agent may have moved on while the request was in flight; adopting it
    // then would drop the text they are typing into the new thread.
    if (_draftConversationId != conversationId) {
      return;
    }
    if (_composer.text.isNotEmpty) {
      _draftLoaded = true;
      _scheduleDraftSave(_composer.text);
      return;
    }
    _composer.text = draft;
    final restoredAssist = asString(draftData['assistInteractionId']);
    _assistInteractionId = restoredAssist.isEmpty ? null : restoredAssist;
    _isAiDraft = _assistInteractionId != null;
    _composer.selection = TextSelection.collapsed(offset: draft.length);
    _draftLoaded = true;
    if (mounted) setState(() {});
  }

  void _scheduleDraftSave(String value) {
    // 内部备注不写入服务端草稿，也不落本机。
    if (!_draftLoaded || _noteMode) {
      return;
    }
    _draftDebounce?.cancel();
    final assistID = _assistInteractionId;
    final conversationId = _draftConversationId;
    _draftDebounce = Timer(const Duration(milliseconds: 350), () {
      if (conversationId != null) {
        unawaited(widget.workbench.api
            .saveDraft(conversationId, value, assistInteractionId: assistID)
            .catchError((Object _) {}));
      }
    });
  }

  void _onScroll() {
    if (!_userScrolling || !_scroll.hasClients) {
      return;
    }
    final distance = _scroll.position.maxScrollExtent - _scroll.position.pixels;
    final stick = distance < 80;
    if (stick != _stickToBottom) setState(() => _stickToBottom = stick);
  }

  /// Advances the thread to the newest message, but only when the agent was
  /// already at the bottom: reading history must not be interrupted by an
  /// incoming message.
  bool _onThreadNotification(Notification notification) {
    if (notification is UserScrollNotification && notification.depth == 0) {
      // 仅用户手势改变跟随状态；图片增高、窗口缩放不误判为翻历史。
      if (notification.direction != ScrollDirection.idle) {
        _userScrolling = true;
        _onScroll();
      } else {
        // 手势结束：先按落点更新贴底，再放开自动跟随，避免和 jumpTo 抢位置闪屏。
        _onScroll();
        _userScrolling = false;
      }
    }
    // 只有内容变长才贴底；用户拖动中绝不 jumpTo。
    if (notification is ScrollMetricsNotification &&
        notification.depth == 0 &&
        _stickToBottom &&
        !_userScrolling) {
      final max = notification.metrics.maxScrollExtent;
      final grew =
          _lastStickMaxExtent == null || max > _lastStickMaxExtent! + 0.5;
      _lastStickMaxExtent = max;
      if (grew) {
        _scrollToBottom();
      }
    }
    return false;
  }

  void _scrollToBottom({bool force = false}) {
    if (force && !_stickToBottom) setState(() => _stickToBottom = true);
    if (!_stickToBottom || _bottomScrollQueued || _userScrolling) return;
    _bottomScrollQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bottomScrollQueued = false;
      if (!mounted ||
          !_scroll.hasClients ||
          !_stickToBottom ||
          _userScrolling) {
        return;
      }
      final position = _scroll.position;
      _lastStickMaxExtent = position.maxScrollExtent;
      if ((position.maxScrollExtent - position.pixels).abs() > 0.5) {
        _scroll.jumpTo(position.maxScrollExtent);
      }
    });
  }

  Future<void> _pickImage({bool document = false, bool camera = false}) async {
    final conversationId = widget.workbench.selectedId;
    if (conversationId == null || _uploading) return;
    setState(() {
      _uploading = true;
      _uploadError = null;
    });
    try {
      final picked = document
          ? await widget.picker.pickFile()
          : camera
              ? await widget.picker.pickCamera()
              : await widget.picker.pickImage();
      if (picked == null) {
        return;
      }
      if (!mounted || widget.workbench.selectedId != conversationId) {
        return;
      }
      final uploaded = await widget.workbench.api.upload(
        conversationId: conversationId,
        fileName: picked.fileName,
        bytes: picked.bytes,
        contentType: picked.contentType,
      );
      if (!mounted || widget.workbench.selectedId != conversationId) return;
      setState(() {
        _pending.add(
          Attachment(
            id: uploaded.id,
            fileName: uploaded.fileName,
            contentType: uploaded.contentType,
            sizeBytes: uploaded.sizeBytes,
            url: uploaded.url,
          ),
        );
      });
    } catch (error) {
      if (mounted) setState(() => _uploadError = '上传失败：$error');
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  /// Ctrl+V / Cmd+V is seen before the TextField's own paste shortcut.
  ///
  /// Returning false is deliberate: text paste keeps Flutter's native behaviour
  /// (selection replacement, undo history, IME), and a bitmap on the clipboard
  /// is *additionally* queued as an attachment. A user pasting a sentence sees
  /// exactly what they saw before this feature existed.
  bool _onPasteKey(KeyEvent event) {
    // 网页走粘贴事件。这里再读会调到要权限的 clipboard.read，并且和事件各传一次。
    if (kIsWeb ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyV ||
        !supportsClipboardImagePaste) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        !(keyboard.isControlPressed || keyboard.isMetaPressed)) {
      return false;
    }
    if (!_composerFocus.hasFocus ||
        _pasteInFlight ||
        !_canAttachPastedImage()) {
      return false;
    }
    unawaited(_attachPastedImage());
    return false;
  }

  /// Mirrors the toolbar's disabled states: a pasted image is an attachment to
  /// the next public reply, so the same rules as 「发送图片」 apply.
  bool _canAttachPastedImage() {
    if (_uploading || _sending) return false;
    final workbench = widget.workbench;
    final conversation = workbench.selected;
    if (conversation == null || workbench.selectedId == null) return false;
    if (conversation.isHeldByOther(workbench.selfId) && !workbench.seesTeam) {
      return false;
    }
    if (!_noteMode &&
        conversation.publicReplyBlockReason(workbench.selfId) != null) {
      return false;
    }
    return true;
  }

  Future<void> _attachPastedImage() async {
    if (_pasteInFlight) return;
    _pasteInFlight = true;
    try {
      final files = await readNativeClipboardFiles();
      if (files.isNotEmpty) {
        await _uploadPastedFiles(files);
        return;
      }
      final image = await readClipboardImage();
      if (image == null) return;
      await _uploadPastedFiles([
        PastedClipboardFile(
          fileName: '',
          reportedType: image.contentType,
          bytes: image.bytes,
        ),
      ]);
    } catch (_) {
      // Clipboard probing is best-effort; native text paste already ran.
    } finally {
      _pasteInFlight = false;
    }
  }

  Future<void> _attachPastedFiles(List<PastedClipboardFile> files) async {
    if (_pasteInFlight || files.isEmpty) return;
    _pasteInFlight = true;
    try {
      await _uploadPastedFiles(files);
    } catch (_) {
      // 粘贴事件里的字节读失败时，不打断正在输入的文字。
    } finally {
      _pasteInFlight = false;
    }
  }

  Future<void> _uploadPastedFiles(List<PastedClipboardFile> files) async {
    if (!mounted || files.isEmpty) return;
    final conversationId = widget.workbench.selectedId;
    if (conversationId == null || !_canAttachPastedImage()) return;
    setState(() {
      _uploading = true;
      _uploadError = null;
    });
    try {
      for (final file in files) {
        if (!mounted || widget.workbench.selectedId != conversationId) return;
        final prepared = await _preparePastedFile(file);
        final uploaded = await widget.workbench.api.upload(
          conversationId: conversationId,
          fileName: prepared.fileName,
          bytes: prepared.bytes,
          contentType: prepared.contentType,
        );
        if (!mounted || widget.workbench.selectedId != conversationId) return;
        setState(() {
          _pending.add(Attachment(
            id: uploaded.id,
            fileName: uploaded.fileName,
            contentType: uploaded.contentType,
            sizeBytes: uploaded.sizeBytes,
            url: uploaded.url,
          ));
        });
      }
    } catch (error) {
      if (mounted) setState(() => _uploadError = '粘贴文件上传失败：$error');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<({String fileName, String contentType, Uint8List bytes})>
      _preparePastedFile(PastedClipboardFile file) async {
    var name = file.fileName.trim();
    var type = contentTypeForAttachment(name, file.reportedType);
    var bytes = file.bytes;
    if (type.startsWith('image/')) {
      final image = await normalizedClipboardImage(bytes);
      if (image != null) {
        bytes = image.bytes;
        type = image.contentType;
        if (name.isEmpty || !name.contains('.')) {
          name = _pastedImageName(image.extension);
        }
      }
    }
    if (name.isEmpty) name = _pastedImageName(_extensionForType(type));
    return (fileName: name, contentType: type, bytes: bytes);
  }

  String _extensionForType(String contentType) => switch (contentType) {
        'image/jpeg' => 'jpg',
        'image/gif' => 'gif',
        'image/webp' => 'webp',
        'application/pdf' => 'pdf',
        'text/plain' => 'txt',
        'application/zip' => 'zip',
        _ => 'bin',
      };

  String _pastedImageName(String extension) {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'paste-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}-'
        '${now.millisecond.toString().padLeft(3, '0')}.$extension';
  }

  /// 已结束或别人接待时，输入区换成常驻条，不再用右下角胶囊说同一句话。
  _ReplyBlock? _replyBlock(Conversation conversation, String selfId) {
    if (conversation.isResolved) {
      return const _ReplyBlock(
        '会话已结束，不能再回复',
        '访客再次咨询会开始新会话',
        canNote: true,
      );
    }
    if (conversation.isHeldByOther(selfId)) {
      final name = conversation.assigneeName.trim().isEmpty
          ? '其他客服'
          : conversation.assigneeName.trim();
      if (!widget.workbench.seesTeam) {
        return _ReplyBlock('该会话已交给「$name」', '你只能查看记录', canNote: false);
      }
      return _ReplyBlock(
        '该会话由「$name」接待中',
        '请先转派给自己后再回复',
        canNote: true,
      );
    }
    return null;
  }

  /// 输入区常驻说明。可领取会话改由底部接待坞提示，这里不再重复。
  String? _composerHint(Conversation conversation, String selfId) {
    if (_noteMode) {
      return null;
    }
    if (conversation.canClaim(selfId)) {
      return null;
    }
    if (conversation.isHeldByOther(selfId) || conversation.isResolved) {
      return null;
    }
    return null;
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (text.isEmpty && _pending.isEmpty) {
      return;
    }
    if (_sending) {
      return;
    }
    final workbench = widget.workbench;
    if (workbench.api.isOffline) {
      // 不做离线草稿：离线就是没发出去。文字留在输入框里，联网后自己再发，
      // 不再写本机草稿，也不承诺「已保存」。
      if (mounted) _showTip('当前离线，消息未发送；联网后再发送');
      return;
    }
    final conversation = workbench.selected;
    if (conversation != null &&
        conversation.isHeldByOther(workbench.selfId) &&
        !workbench.seesTeam) {
      _showTip('该会话已交给其他客服，只能查看记录');
      return;
    }
    // 未接待 / 他人会话 / 已结束时先提示、不清空输入，避免只看到「发送失败」。
    // 提示浮在消息区底部（见 _ChatTipCard），不再弹底部通栏黑条。
    if (!_noteMode && conversation != null) {
      final block = conversation.publicReplyBlockReason(workbench.selfId);
      if (block != null) {
        if (conversation.isResolved ||
            conversation.isHeldByOther(workbench.selfId)) {
          setState(() => _blockFlash++);
        } else {
          _showTip(block);
        }
        return;
      }
    }
    final attachments = List<Attachment>.of(_pending);
    // The quote is captured before the composer is cleared, so the bubble keeps
    // showing which message it answers.
    final quote = workbench.replyTo?.toQuote();
    final assistID = _noteMode ? null : _assistInteractionId;
    setState(() {
      _sending = true;
      _isAiDraft = false;
      _assistInteractionId = null;
      _pending.clear();
      _composer.clear();
    });
    _draftDebounce?.cancel();
    _stickToBottom = true;
    final ok = await workbench.send(
      content: text,
      attachments: attachments,
      private: _noteMode,
      quote: quote,
      metadata: {
        if (assistID != null && attachments.isEmpty)
          'assistInteractionId': assistID,
        if (attachments.length == 1 &&
            _voiceDurations.containsKey(attachments.first.id))
          'durationMs': _voiceDurations[attachments.first.id],
      },
    );
    if (!mounted) {
      return;
    }
    setState(() => _sending = false);
    if (ok) {
      _scrollToBottom(force: true);
    } else {
      // 优先展示服务端/拦截的具体原因；没有时再退回气泡重试引导。
      final reason = workbench.threadError?.trim();
      _showTip(
        reason != null && reason.isNotEmpty ? reason : '消息发送失败，可在气泡上重试',
      );
    }
  }

  /// Rewrites an existing message. The dialog starts from the current text so a
  /// correction is an edit rather than a retype.
  Future<void> _editMessage(ChatMessage message) async {
    final controller = TextEditingController(text: message.content);
    final next = await showDialog<String>(
      context: context,
      builder: (context) => LuminousDialog(
        title: '编辑消息',
        subtitle: '修改已发送给访客的回复内容',
        icon: Icons.edit_outlined,
        palette: KeenChatIconPalettes.inbox,
        width: 460,
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
          decoration: const InputDecoration(hintText: '修改后的内容'),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          LuminousPrimaryButton(
            label: '保存',
            onPressed: () => Navigator.of(context).pop(controller.text),
          ),
        ],
      ),
    );
    controller.dispose();
    final trimmed = next?.trim();
    if (trimmed == null || trimmed.isEmpty || trimmed == message.content) {
      return;
    }
    await widget.workbench.editMessage(message, trimmed);
  }

  /// Recalls a message. Confirmed first, because the transcript keeps a
  /// tombstone and the visitor sees the message disappear.
  Future<void> _recallMessage(ChatMessage message) async {
    final confirmed = await showLuminousConfirmDialog(
      context: context,
      title: '撤回这条消息？',
      message: '撤回后访客将看不到这条消息，会话记录里会留下“已撤回”的标记。',
      confirmLabel: '撤回',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (confirmed != true) {
      return;
    }
    await widget.workbench.deleteMessage(message);
  }

  /// The reaction picker. Ten emoji, matching the server's allow-list, so a
  /// choice can never come back as a validation error.
  Future<void> _pickReaction(ChatMessage message) async {
    final emoji = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final entry in kReactionLabels.entries)
                Tooltip(
                  message: entry.value,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(entry.key),
                    iconSize: 26,
                    icon: Text(entry.key),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (emoji == null) {
      return;
    }
    await widget.workbench.react(message, emoji);
  }

  void _toggleSearch() {
    _searchDebounce?.cancel();
    setState(() => _searchOpen = !_searchOpen);
    if (!_searchOpen) {
      _searchField.clear();
      widget.workbench.clearSearch();
      return;
    }
    widget.workbench.clearSearch();
  }

  /// Searches the open thread. The query is debounced at the call site, so a
  /// burst of typing produces one request rather than one per keystroke.
  Future<void> _runSearch(String value) async {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(widget.workbench.searchThread(value));
    });
  }

  /// Picks a conversation to forward a message into.
  ///
  /// The list is the queue the agent already has loaded rather than a fresh
  /// search endpoint, which is both cheaper and matches their mental model: the
  /// conversations they can see are the ones they can forward to.
  Future<void> _forwardMessage(ChatMessage message) async {
    final workbench = widget.workbench;
    final options = workbench.conversations
        .where((conversation) => conversation.id != message.conversationId)
        .toList(growable: false);
    final target = await showDialog<String>(
      context: context,
      builder: (context) => LuminousDialog(
        title: '转发到',
        subtitle: '选择要接收这条消息的会话',
        icon: Icons.forward_outlined,
        palette: KeenChatIconPalettes.channels,
        width: 440,
        scrollable: false,
        content: SizedBox(
          height: 360,
          child: options.isEmpty
              ? const Center(child: Text('当前列表里没有其它会话'))
              : ListView.builder(
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final conversation = options[index];
                    return ListTile(
                      dense: true,
                      leading: KeenChatColorBadge(
                        icon: conversation.isUnassigned
                            ? Icons.inbox_outlined
                            : Icons.support_agent,
                        palette: conversation.isUnassigned
                            ? KeenChatIconPalettes.knowledge
                            : KeenChatIconPalettes.inbox,
                        size: 30,
                        filled: false,
                        elevated: false,
                      ),
                      title: Text(
                        conversation.visitorName.isEmpty
                            ? shortId(conversation.id)
                            : conversation.visitorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        conversation.lastMessagePreview.isEmpty
                            ? conversation.subject
                            : conversation.lastMessagePreview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      onTap: () => Navigator.of(context).pop(conversation.id),
                    );
                  },
                ),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (target == null || !mounted) {
      return;
    }
    final ok = await workbench.forward(message, target);
    if (!mounted) {
      return;
    }
    _showTip(ok ? '已转发' : '转发失败，请稍后重试');
  }

  /// Tells the visitor the agent is typing. Throttled to one frame every few
  /// seconds: the indicator only needs to switch on.
  void _onComposerChanged(String value) {
    if (value.trim().isEmpty) _assistInteractionId = null;
    if (_isAiDraft && value.trim().isEmpty) setState(() => _isAiDraft = false);
    _scheduleDraftSave(value);
    final conversationId = widget.workbench.selectedId;
    if (conversationId == null || _noteMode) {
      return;
    }
    if (_typingSent || value.trim().isEmpty) {
      return;
    }
    _typingSent = true;
    widget.workbench.notifyVisitorTyping(conversationId);
    _typingThrottle?.cancel();
    _typingThrottle = Timer(const Duration(seconds: 4), () {
      _typingSent = false;
    });
  }

  bool _mobileAi = false;
  bool _mobileAiChecked = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_mobileAiChecked && MediaQuery.sizeOf(context).width < 760) {
      _mobileAiChecked = true;
      unawaited(_loadMobileAi());
    }
  }

  Future<void> _loadMobileAi() async {
    try {
      final data = await widget.workbench.api.entitlements();
      if (mounted)
        setState(() => _mobileAi = (data['features'] as Map?)?['ai'] == true);
    } catch (_) {/* 能力由后端确认，不把客服角色误当成套餐权限。 */}
  }

  void _showMobileAssist() {
    final id = widget.workbench.selectedId;
    if (id == null || !_mobileAi) return;
    _composerFocus.unfocus();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .78,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: widget.workbench.messages.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('AI 助手已开启。会话有消息后，可生成摘要、建议回复和翻译。'))
                : AiAssistPanel(
                    api: widget.workbench.api,
                    conversationId: id,
                    messages: widget.workbench.messages,
                    initiallyExpanded: true,
                    onAdopt: (result) {
                      _adoptResult(result);
                      Navigator.pop(ctx);
                    }),
          )),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.workbench,
      builder: (context, _) {
        final workbench = widget.workbench;
        final conversation = workbench.selected;
        if (conversation == null) {
          return _EmptyThread(
            showOnboardingGuide: widget.showOnboardingGuide,
            onSimulateVisitor: widget.onSimulateVisitor,
            onOpenIntegrations: widget.onOpenIntegrations,
            onOpenKnowledge: widget.onOpenKnowledge,
          );
        }
        final chat = Column(
          children: <Widget>[
            _ThreadHeader(
              conversation: conversation,
              workbench: workbench,
              searchOpen: _searchOpen,
              onOpenProfile: widget.onOpenProfile,
              onBack: widget.onBack,
              onOpenAssist: _mobileAi ? _showMobileAssist : null,
              onToggleSearch: _toggleSearch,
              onResolved: _showResolveToast,
            ),
            if (_searchOpen)
              _SearchBar(
                controller: _searchField,
                onChanged: _runSearch,
                onClose: _toggleSearch,
              ),
            if (workbench.searchQuery.isNotEmpty)
              _SearchResults(
                workbench: workbench,
                onJump: (hit) => _scrollToMessage(workbench, hit.sequence),
              ),
            if (workbench.pins.isNotEmpty)
              _PinBar(
                pins: workbench.pins,
                onJump: (message) =>
                    _scrollToMessage(workbench, message.sequence),
                onUnpin: workbench.togglePin,
              ),
            Expanded(
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    // 消息区浅灰底：对齐微信 / 腾讯 IM，和白底列表、白底输入区分层。
                    child: ColoredBox(
                      color: MediaQuery.sizeOf(context).width < 760 &&
                              Theme.of(context).brightness == Brightness.light
                          ? const Color(0xFFF2F3F5)
                          : RelayTheme.chatCanvas(Theme.of(context).colorScheme),
                      child: NotificationListener<Notification>(
                        onNotification: _onThreadNotification,
                        child: _MessageList(
                          key: ValueKey<String>(conversation.id),
                          workbench: workbench,
                          scroll: _scroll,
                          flashSequence: _flashSequence,
                          onRetry: workbench.retry,
                          onLoadOlder: workbench.loadOlder,
                          onQuote: workbench.quote,
                          onEdit: _editMessage,
                          onRecall: _recallMessage,
                          onReact: _pickReaction,
                          onPin: workbench.togglePin,
                          onForward: _forwardMessage,
                          showJumpToBottom: !_stickToBottom,
                          onJumpToBottom: () => _scrollToBottom(force: true),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (workbench.threadError != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width < 760 ? 12 : 24,
                  8,
                  MediaQuery.sizeOf(context).width < 760 ? 12 : 24,
                  0,
                ),
                child: ErrorBanner(
                  message: workbench.threadError!,
                  onDismiss: workbench.clearThreadError,
                ),
              ),
            if (_isAiDraft)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withAlpha(90),
                  border: Border(
                    top: BorderSide(
                      color:
                          Theme.of(context).colorScheme.primary.withAlpha(45),
                      width: 1,
                    ),
                    bottom: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      width: 0.5,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 14,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'AI 辅助生成草稿 · 请确认后发送',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () {
                        setState(() {
                          _isAiDraft = false;
                          _composer.clear();
                        });
                        _onComposerChanged('');
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.close_rounded,
                              size: 13,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '清除草稿',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!conversation.isResolved &&
                conversation.canClaim(workbench.selfId))
              ReceptionAction(
                conversation: conversation,
                busy: workbench.claiming,
                onWriteNote: () => setState(() => _noteMode = true),
                // 倒计时到 0 时服务端可能已把会话收回重派，重新读一次真实归属。
                onExpired: () {
                  unawaited(workbench.reloadSelected());
                  unawaited(workbench.refreshConversations(silent: true));
                  if (!mounted) return;
                  showDeskNotice(context, '接单已超时，会话正在重新分配');
                },
                onClaim: () async {
                  await workbench.claim();
                  if (mounted &&
                      workbench.selectedId == conversation.id &&
                      workbench.selected
                              ?.publicReplyBlockReason(workbench.selfId) ==
                          null) {
                    setState(() => _noteMode = false);
                    _composerFocus.requestFocus();
                  }
                },
              ),
            _Composer(
              controller: _composer,
              focusNode: _composerFocus,
              noteMode: _noteMode,
              sending: _sending,
              uploading: _uploading,
              pending: _pending,
              fileUrl: widget.workbench.api.fileUrl,
              uploadError: _uploadError,
              visitorTyping: workbench.visitorTyping,
              typingDraft: workbench.typingDraft,
              canned: workbench.cannedForSelection,
              supportsFiles: widget.picker.supportsArbitraryFiles,
              quote: workbench.replyTo,
              statusHint: _composerHint(conversation, workbench.selfId),
              blockTitle: _noteMode
                  ? null
                  : _replyBlock(conversation, workbench.selfId)?.title,
              blockDetail: _replyBlock(conversation, workbench.selfId)?.detail,
              onWriteNote: _replyBlock(conversation, workbench.selfId)?.canNote ==
                      true
                  ? () => setState(() => _noteMode = true)
                  : null,
              blockFlash: _blockFlash,
              lockPublicReply: (conversation.isHeldByOther(workbench.selfId) &&
                      !workbench.seesTeam) ||
                  (!_noteMode &&
                      conversation.publicReplyBlockReason(workbench.selfId) !=
                          null),
              aiOpen: false,
              aiPanel: null,
              onOpenSearch: () {
                if (!_searchOpen) {
                  _toggleSearch();
                }
              },
              onChanged: _onComposerChanged,
              onToggleNote: (value) {
                if (conversation.isHeldByOther(workbench.selfId) &&
                    !workbench.seesTeam) {
                  return;
                }
                setState(() {
                  _noteMode = value;
                });
              },
              onPickImage: () => _pickImage(),
              onPickCamera: () => _pickImage(camera: true),
              onPickFile: () => _pickImage(document: true),
              onHoldVoice: _sendRecorded,
              onVoiceError: (message) {
                if (mounted) setState(() => _uploadError = message);
              },
              voiceControl: VoiceRecorderButton(
                  key: ValueKey(conversation.id),
                  color: RelayTheme.magenta,
                  enabled: !_sending &&
                      !_uploading &&
                      !_noteMode &&
                      conversation.publicReplyBlockReason(workbench.selfId) ==
                          null,
                  onRecorded: _attachVoice),
              onClearQuote: () => workbench.quote(null),
              onRemovePending: (id) => setState(
                () => _pending.removeWhere((item) => item.id == id),
              ),
              onSend: _send,
            ),
          ],
        );
        // 复制等操作在气泡里也能弹小提示。
        return _ChatTipScope(showTip: _showTip, child: chat);
      },
    );
  }

  /// Scrolls to a message the agent picked out of the search panel or the pin
  /// bar and flashes it, which is what makes a hit in a long thread findable.
  void _scrollToMessage(WorkbenchController workbench, int sequence) {
    final index =
        workbench.messages.indexWhere((item) => item.sequence == sequence);
    if (index < 0) {
      // The message is outside the retained window. Older history is loaded on
      // demand, so the honest answer is that it is not loaded yet rather than
      // silently doing nothing.
      _showTip('这条消息不在已加载的范围内');
      return;
    }
    _stickToBottom = false;
    setState(() => _flashSequence = sequence);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) {
        return;
      }
      // Rows are laid out lazily, so an estimate is used only to get close; the
      // highlight is what confirms the right row was reached.
      final position = _scroll.position;
      final fraction =
          workbench.messages.isEmpty ? 0.0 : index / workbench.messages.length;
      _scroll.jumpTo((position.maxScrollExtent * fraction).clamp(
        0.0,
        position.maxScrollExtent,
      ));
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _flashSequence = null);
      }
    });
  }

  /// Called by the parent when a conversation is opened, so the thread starts at
  /// the newest message instead of the oldest.
  void jumpToBottom() => _scrollToBottom(force: true);
}

/// 会话面板未选中会话时的中心空态；针对尚无会话的新工作空间展示 3 步快速体验与接入向导。
class _EmptyThread extends StatelessWidget {
  const _EmptyThread({
    this.showOnboardingGuide = false,
    this.onSimulateVisitor,
    this.onOpenIntegrations,
    this.onOpenKnowledge,
  });

  final bool showOnboardingGuide;
  final VoidCallback? onSimulateVisitor;
  final VoidCallback? onOpenIntegrations;
  final VoidCallback? onOpenKnowledge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!showOnboardingGuide || onSimulateVisitor == null) {
      return ColoredBox(
        color: RelayTheme.chatCanvas(scheme),
        child: const Center(
          child: WorkspaceEmptyState(
            icon: Icons.chat_bubble_outline_rounded,
            title: '选择一个会话开始接待',
            description: '从左侧打开客户消息，或等待新进线。空闲时可以复习接待规范与接入说明。',
          ),
        ),
      );
    }

    return ColoredBox(
      color: RelayTheme.chatCanvas(scheme),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E7FF)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0F131B2E),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const KeenChatColorBadge(
                        icon: Icons.auto_awesome_rounded,
                        glyph: KeenChatGlyph.aiSparkle,
                        palette: KeenChatIconPalettes.inbox,
                        size: 40,
                        iconSize: 20,
                        radius: 12,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              '30 秒快速体验与接入向导',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF131B2E),
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '无需提前修改网站代码，现在就能先模拟访客测试 AI 自动接待与实时聊天',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _OnboardingStepTile(
                    step: '1',
                    title: '立即模拟访客发消息体验',
                    description:
                        '打开专属访客聊天窗发一句「你好 / Hello」，立即在本页听提示音、看 AI 秒回并体验人工接管。',
                    palette: KeenChatIconPalettes.inbox,
                    action: LuminousGradientButton(
                      label: '打开访客窗试聊',
                      icon: Icons.open_in_new_rounded,
                      compact: true,
                      onPressed: onSimulateVisitor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (onOpenKnowledge != null) ...[
                    _OnboardingStepTile(
                      step: '2',
                      title: '查看预置 AI 知识库与快捷话术',
                      description:
                          '系统已为您预置常见问答与快捷回复模板，可随时修改为自己的产品介绍与售后口径。',
                      palette: KeenChatIconPalettes.knowledge,
                      action: OutlinedButton(
                        onPressed: onOpenKnowledge,
                        child: const Text('打开知识库'),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (onOpenIntegrations != null)
                    _OnboardingStepTile(
                      step: onOpenKnowledge != null ? '3' : '2',
                      title: '复制网站挂件代码或 H5 专属链接',
                      description:
                          '两行代码挂到官网右下角，或直接复制免代码 H5 链接放到社媒主页与邮件中开始接单。',
                      palette: KeenChatIconPalettes.integration,
                      action: OutlinedButton(
                        onPressed: onOpenIntegrations,
                        child: const Text('去获取代码'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 新手快速上手卡片中的单个可执行步骤行。
class _OnboardingStepTile extends StatelessWidget {
  const _OnboardingStepTile({
    required this.step,
    required this.title,
    required this.description,
    required this.palette,
    required this.action,
  });

  final String step;
  final String title;
  final String description;
  final KeenChatIconPalette palette;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF8FF),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE2E7FF)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [palette.gradientStart, palette.gradientEnd],
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Text(
              step,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF131B2E),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          action,
        ],
      ),
    );
  }
}

/// The conversation header: who this is, what state the thread is in, and the
/// actions an agent takes on it.
class _ThreadHeader extends StatelessWidget {
  const _ThreadHeader({
    required this.conversation,
    required this.workbench,
    required this.searchOpen,
    required this.onToggleSearch,
    this.onOpenProfile,
    this.onBack,
    this.onOpenAssist,
    this.onResolved,
  });

  final Conversation conversation;
  final WorkbenchController workbench;
  final bool searchOpen;
  final VoidCallback onToggleSearch;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onBack;
  final VoidCallback? onOpenAssist;

  /// 标记解决成功后回调，用于在会话区浮一条小提示。
  final VoidCallback? onResolved;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 760;
    final status = MediaQuery.paddingOf(context).top;
    final sessionRating = workbench.detail?.conversation.id == conversation.id
        ? workbench.detail?.rating
        : null;
    final watchingOnly = conversation.isHeldByOther(workbench.selfId) &&
        !workbench.seesTeam;
    final barColor = theme.colorScheme.surface;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: BrowserChrome.overlayFor(barColor),
      child: Container(
        height: 58 + status,
        padding: EdgeInsets.fromLTRB(compact ? 4 : 20, status, 12, 0),
        decoration: BoxDecoration(
          color: barColor,
          border: Border(
            bottom: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
        child: Row(
          children: <Widget>[
            if (compact)
              IconButton(
                tooltip: '返回会话列表',
                visualDensity: VisualDensity.compact,
                onPressed: onBack ?? workbench.clearSelection,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
              ),
            if (!compact) ...<Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withOpacity(.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  conversation.title.trim().isEmpty
                      ? '客'
                      : conversation.title.trim().substring(0, 1),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary),
                ),
              ),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (MediaQuery.sizeOf(context).width >= 760) ...<Widget>[
                        const SizedBox(width: 8),
                        if (conversation.isResolved) ...<Widget>[
                          const _HeaderChip(
                              label: '已结束', tone: _ChipTone.neutral),
                          if (sessionRating != null) ...<Widget>[
                            const SizedBox(width: 6),
                            _HeaderChip(
                              label: '${sessionRating.score} 星',
                              tone: sessionRating.score <= 2
                                  ? _ChipTone.warn
                                  : sessionRating.score == 3
                                      ? _ChipTone.neutral
                                      : _ChipTone.info,
                            ),
                          ],
                        ] else if (conversation.isUnassigned)
                          const _HeaderChip(label: '待接待', tone: _ChipTone.warn)
                        else if (conversation.needsAcceptance)
                          _HeaderChip(
                            // 别人待确认时写清是谁，避免自己误点「确认接单」。
                            label: conversation.isHeldByOther(workbench.selfId)
                                ? '${conversation.assigneeName.isEmpty ? '其他客服' : conversation.assigneeName}待确认'
                                : '等待确认接单',
                            tone: _ChipTone.warn,
                          )
                        else
                          _HeaderChip(
                            label: conversation.assigneeName.isEmpty
                                ? '接待中'
                                : conversation.assigneeName,
                            tone: _ChipTone.info,
                          ),
                        if (conversation.priority > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          _HeaderChip(
                            label: conversation.priority >= 2 ? '高优先' : '优先',
                            tone: conversation.priority >= 2
                                ? _ChipTone.danger
                                : _ChipTone.warn,
                          ),
                        ],
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    MediaQuery.sizeOf(context).width < 760
                        ? (conversation.isResolved
                            ? (sessionRating == null
                                ? '已结束'
                                : '已结束 · ${sessionRating.score} 星')
                            : conversation.isUnassigned
                                ? '待接待'
                                : conversation.needsAcceptance
                                    ? (conversation
                                            .isHeldByOther(workbench.selfId)
                                        ? '${conversation.assigneeName.isEmpty ? '其他客服' : conversation.assigneeName}待确认'
                                        : '等待确认接单')
                                    : conversation.assigneeName.isEmpty
                                        ? '接待中'
                                        : '${conversation.assigneeName} · 接待中')
                        : [
                            'ID: ${shortId(conversation.id)}',
                            conversationSourceLabel(conversation.source),
                            if (conversation.visitorUnread > 0)
                              '访客未读 ${conversation.visitorUnread}',
                          ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (!watchingOnly &&
                !conversation.isResolved &&
                !conversation.isUnassigned &&
                !conversation.needsAcceptance &&
                MediaQuery.sizeOf(context).width >= 760)
              Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Semantics(
                    button: true,
                    label: '标记解决',
                    identifier: 'desk.resolve.mark',
                    child: OutlinedButton.icon(
                      key: const ValueKey('desk-resolve-mark'),
                      onPressed: () => _markResolved(context),
                      icon: KeenChatVectorIcon(
                        glyph: KeenChatGlyph.resolve,
                        color: theme.brightness == Brightness.dark
                            ? const Color(0xFF6EE7B7)
                            : RelayTheme.teal,
                        size: 15,
                      ),
                      label: const Text(
                        '标记解决',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: theme.brightness == Brightness.dark
                            ? const Color(0xFF0B3B2B)
                            : RelayTheme.resolveTint,
                        foregroundColor: theme.brightness == Brightness.dark
                            ? const Color(0xFF6EE7B7)
                            : RelayTheme.teal,
                        side: BorderSide(
                          color: theme.brightness == Brightness.dark
                              ? const Color(0xFF10B981).withAlpha(110)
                              : RelayTheme.resolveBorder,
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 8),
                        minimumSize: const Size(0, 34),
                        shape: const StadiumBorder(),
                        textStyle: RelayTheme.uiText(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )),
            // 接待入口改到底部操作坞，顶栏不再重复「开始接待」。
            if (!watchingOnly &&
                !conversation.isResolved &&
                MediaQuery.sizeOf(context).width >= 760)
              Padding(
                // Keep clear of top-bar notification bell hit area.
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: Semantics(
                  button: true,
                  label: '转交',
                  identifier: 'desk.transfer.open',
                  child: OutlinedButton.icon(
                    key: const ValueKey('desk-transfer-open'),
                    onPressed: () => _showTransfer(context),
                    icon: KeenChatVectorIcon(
                      glyph: KeenChatGlyph.transfer,
                      color: KeenChatIconPalettes.channels.foregroundOnSoft,
                      size: 15,
                    ),
                    label: const Text(
                      '转交',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: theme.brightness == Brightness.dark
                          ? theme.colorScheme.surfaceContainerLow
                          : Colors.white,
                      foregroundColor: theme.colorScheme.onSurfaceVariant,
                      side: BorderSide(color: theme.colorScheme.outlineVariant),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      minimumSize: const Size(0, 34),
                      shape: const StadiumBorder(),
                      textStyle: RelayTheme.uiText(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            if (onOpenProfile != null &&
                MediaQuery.sizeOf(context).width >= 760)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Tooltip(
                  message: '客户资料',
                  child: InkWell(
                    onTap: onOpenProfile,
                    borderRadius: BorderRadius.circular(9),
                    child: const KeenChat3dGlassIcon(
                      asset: KeenChat3dAsset.visitorProfile,
                      size: 32,
                    ),
                  ),
                ),
              ),
            if (MediaQuery.sizeOf(context).width >= 760)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Tooltip(
                  message: searchOpen ? '关闭搜索' : '搜索会话内容',
                  child: InkWell(
                    onTap: onToggleSearch,
                    borderRadius: BorderRadius.circular(9),
                    child: KeenChat3dGlassIcon(
                      asset: KeenChat3dAsset.searchGlass,
                      size: 32,
                      active: searchOpen,
                    ),
                  ),
                ),
              ),
            if (MediaQuery.sizeOf(context).width < 760 && onOpenAssist != null)
              TextButton.icon(
                  key: const ValueKey('mobile-ai-assist'),
                  onPressed: onOpenAssist,
                  icon: const KeenChatVectorIcon(
                    glyph: KeenChatGlyph.aiSparkle,
                    color: RelayTheme.indigo,
                    size: 17,
                  ),
                  label: const Text('AI'),
                  style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8))),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: PopupMenuButton<String>(
                tooltip: '更多操作',
                offset: const Offset(0, 38),
                onSelected: (value) {
                  switch (value) {
                    case 'profile':
                      onOpenProfile?.call();
                    case 'resolve':
                      _markResolved(context);
                    case 'pending':
                      workbench.setStatus('PENDING');
                    case 'priority0':
                      workbench.setPriority(0);
                    case 'priority1':
                      workbench.setPriority(1);
                    case 'priority2':
                      workbench.setPriority(2);
                    case 'transfer':
                      _showTransfer(context);
                    case 'tags':
                      _showTags(context);
                    case 'copy':
                      copyToClipboard(context, conversation.id, '会话 ID',
                          onCopied: () =>
                              _ChatTipScope.show(context, '会话 ID 已复制'));
                  }
                },
                itemBuilder: (context) => <PopupMenuEntry<String>>[
                  if (MediaQuery.sizeOf(context).width < 760 &&
                      onOpenProfile != null)
                    _buildConversationMenuItem(
                      value: 'profile',
                      icon: Icons.person_outline_rounded,
                      label: '客户资料',
                      palette: KeenChatIconPalettes.overview,
                    ),
                  if (!watchingOnly && !conversation.isResolved)
                    _buildConversationMenuItem(
                      key: const ValueKey('desk-menu-resolve'),
                      value: 'resolve',
                      icon: Icons.check_circle_outline_rounded,
                      label: '标记解决',
                      palette: KeenChatIconPalettes.groups,
                    ),
                  if (!watchingOnly) ...<PopupMenuEntry<String>>[
                    _buildConversationMenuItem(
                      value: 'pending',
                      icon: Icons.hourglass_bottom_rounded,
                      label: '标记等待中',
                      palette: KeenChatIconPalettes.knowledge,
                    ),
                    const PopupMenuDivider(height: 10),
                    _buildConversationMenuItem(
                      value: 'priority2',
                      icon: Icons.flag_rounded,
                      label: '优先级：高',
                      palette: KeenChatIconPalettes.enterprise,
                      selected: conversation.priority == 2,
                    ),
                    _buildConversationMenuItem(
                      value: 'priority1',
                      icon: Icons.flag_rounded,
                      label: '优先级：普通偏高',
                      palette: KeenChatIconPalettes.warning,
                      selected: conversation.priority == 1,
                    ),
                    _buildConversationMenuItem(
                      value: 'priority0',
                      icon: Icons.flag_outlined,
                      label: '优先级：普通',
                      palette: KeenChatIconPalettes.overview,
                      selected: conversation.priority == 0,
                    ),
                    const PopupMenuDivider(height: 10),
                    if (!conversation.isResolved)
                      _buildConversationMenuItem(
                        key: const ValueKey('desk-menu-transfer'),
                        value: 'transfer',
                        icon: Icons.swap_horiz_rounded,
                        label: '转交',
                        palette: KeenChatIconPalettes.channels,
                      ),
                    _buildConversationMenuItem(
                      value: 'tags',
                      icon: Icons.sell_outlined,
                      label: '编辑标签',
                      palette: KeenChatIconPalettes.ai,
                    ),
                  ],
                  _buildConversationMenuItem(
                    value: 'copy',
                    icon: Icons.content_copy_rounded,
                    label: '复制会话 ID',
                    palette: KeenChatIconPalettes.inbox,
                  ),
                ],
                child: const KeenChat3dGlassIcon(
                  asset: KeenChat3dAsset.moreActions,
                  size: 32,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建会话顶栏更多菜单的统一彩色条目。
  ///
  /// 左侧固定 24×24 柔底彩色图标徽章，右侧可选展示当前优先级勾选态，
  /// 保证菜单项左对齐一致并与 Luminous 视觉体系保持统一。
  PopupMenuItem<String> _buildConversationMenuItem({
    Key? key,
    required String value,
    required IconData icon,
    required String label,
    required KeenChatIconPalette palette,
    bool selected = false,
  }) {
    return PopupMenuItem<String>(
      key: key,
      value: value,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: palette.resolvedSoftBg,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 14, color: palette.foregroundOnSoft),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: RelayTheme.uiText(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? RelayTheme.indigo : RelayTheme.ink,
              ),
            ),
          ),
          if (selected)
            const Padding(
              padding: EdgeInsets.only(left: 8),
              child: Icon(
                Icons.check_rounded,
                size: 15,
                color: RelayTheme.indigo,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _markResolved(BuildContext context) async {
    await workbench.setStatus('RESOLVED');
    if (!context.mounted) {
      return;
    }
    // 结果走右下角胶囊，清掉可能还挂着的旧底部条。
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..clearMaterialBanners();
    onResolved?.call();
  }

  Future<void> _showTransfer(BuildContext context) async {
    final selected = await showDialog<(String, String)>(
      context: context,
      barrierColor: const Color(0x6B0C1D40),
      builder: (context) => _TransferDialog(workbench: workbench),
    );
    if (selected != null) {
      await workbench.transfer(selected.$1, note: selected.$2);
    }
  }

  Future<void> _showTags(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _TagDialog(workbench: workbench),
    );
  }
}

enum _ChipTone { neutral, info, warn, danger }

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.label, required this.tone});

  final String label;
  final _ChipTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (tone) {
      _ChipTone.neutral => scheme.outline,
      _ChipTone.info => scheme.primary,
      _ChipTone.warn => scheme.tertiary,
      _ChipTone.danger => scheme.error,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(color: color, fontSize: 10.5, height: 1.35),
      ),
    );
  }
}

/// The scrolling transcript.
class _MessageList extends StatelessWidget {
  const _MessageList({
    super.key,
    required this.workbench,
    required this.scroll,
    required this.flashSequence,
    required this.onRetry,
    required this.onLoadOlder,
    required this.onQuote,
    required this.onEdit,
    required this.onRecall,
    required this.onReact,
    required this.onPin,
    required this.onForward,
    required this.onJumpToBottom,
    required this.showJumpToBottom,
  });

  final WorkbenchController workbench;
  final ScrollController scroll;

  /// The sequence to flash, set after a jump from search or the pin bar.
  final int? flashSequence;

  final Future<bool> Function(ChatMessage) onRetry;
  final Future<void> Function() onLoadOlder;
  final ValueChanged<ChatMessage?> onQuote;
  final Future<void> Function(ChatMessage) onEdit;
  final Future<void> Function(ChatMessage) onRecall;
  final Future<void> Function(ChatMessage) onReact;
  final Future<void> Function(ChatMessage) onPin;
  final Future<void> Function(ChatMessage) onForward;
  final VoidCallback onJumpToBottom;
  final bool showJumpToBottom;

  @override
  Widget build(BuildContext context) {
    final messages = workbench.messages;
    final imageUrls = <String>[
      for (final message in messages)
        if (!message.isDeleted)
          for (final attachment in message.attachments)
            if (attachment.isImage) workbench.api.fileUrl(attachment.url),
    ];
    if (workbench.loadingThread && messages.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (messages.isEmpty) {
      final theme = Theme.of(context);
      return Center(
        child: Text(
          workbench.threadError ?? '还没有消息，发出第一条回复吧。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    // Day separators are derived from the transcript rather than stored, so a
    // conversation that spans weeks still reads as a timeline.
    final rows = <Widget>[];
    DateTime? lastDay;
    DateTime? lastTime;
    // The divider belongs at the first message this agent had not read, which is
    // the position it occupied when the thread was opened. It is inserted once
    // and only when both sides of it are actually loaded, so it never appears at
    // the very top of a window that simply started mid-thread.
    var dividerPlaced = !workbench.showUnreadDivider;
    for (final message in messages) {
      final day = DateTime(
        message.createdAt.year,
        message.createdAt.month,
        message.createdAt.day,
      );
      if (lastDay == null || day != lastDay) {
        rows.add(_DaySeparator(label: dayLabel(message.createdAt)));
        lastDay = day;
      }
      if (lastTime == null ||
          message.createdAt.difference(lastTime).inMinutes >= 5) {
        final local = message.createdAt.toLocal();
        rows.add(_DaySeparator(
            label:
                '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}'));
      }
      lastTime = message.createdAt;
      if (!dividerPlaced && message.sequence > workbench.readBoundary) {
        rows.add(const _UnreadDivider());
        dividerPlaced = true;
      }
      rows.add(
        _MessageBubble(
          message: message,
          selfId: workbench.selfId,
          fileUrl: workbench.api.fileUrl,
          imageUrls: imageUrls,
          receipt: workbench.receiptFor(message),
          flash: flashSequence != null && message.sequence == flashSequence,
          onRetry: () => onRetry(message),
          onQuote: () => onQuote(message),
          onEdit: () => onEdit(message),
          onRecall: () => onRecall(message),
          onReact: () => onReact(message),
          onPin: () => onPin(message),
          onForward: () => onForward(message),
        ),
      );
    }
    return Stack(
      children: <Widget>[
        ListView.builder(
          controller: scroll,
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width >= 760 ? 22 : 14,
            vertical: 16,
          ),
          itemCount: rows.length + (workbench.hasMoreHistory ? 1 : 0),
          itemBuilder: (context, index) {
            if (workbench.hasMoreHistory && index == 0) {
              return Center(
                child: workbench.loadingMore
                    ? const Padding(
                        padding: EdgeInsets.all(8),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : TextButton(
                        onPressed: onLoadOlder,
                        child: const Text('加载更早的消息'),
                      ),
              );
            }
            final offset = workbench.hasMoreHistory ? index - 1 : index;
            return rows[offset];
          },
        ),
        if (showJumpToBottom)
          Positioned(
              right: 16,
              bottom: 12,
              child: FilledButton.tonalIcon(
                onPressed: onJumpToBottom,
                icon: const Icon(Icons.arrow_downward, size: 16),
                label: const Text('回到最新消息'),
              )),
        if (workbench.visitorTyping)
          Positioned(
            left: 20,
            bottom: 10,
            child: _TypingHint(),
          ),
      ],
    );
  }
}

/// A "以下为新消息" rule, drawn at the message the agent had not read when the
/// thread was opened. It is derived from the transcript rather than from a stored
/// marker so it cannot drift as the list is re-paged.
class _UnreadDivider extends StatelessWidget {
  const _UnreadDivider();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: <Widget>[
          const Expanded(child: Divider(color: Colors.transparent)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '以下为新消息',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          Expanded(
            child: Divider(color: theme.colorScheme.error.withAlpha(120)),
          ),
        ],
      ),
    );
  }
}

/// The pin bar: the messages an agent keeps in view while scrolling.
class _PinBar extends StatelessWidget {
  const _PinBar({
    required this.pins,
    required this.onJump,
    required this.onUnpin,
  });

  final List<ChatMessage> pins;
  final ValueChanged<ChatMessage> onJump;
  final Future<void> Function(ChatMessage) onUnpin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: <Widget>[
          Icon(Icons.push_pin, size: 15, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 26,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: pins.length,
                separatorBuilder: (context, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final pin = pins[index];
                  return InkWell(
                    onTap: () => onJump(pin),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: <Widget>[
                          Text(
                            pin.isDeleted
                                ? '已撤回的消息'
                                : (pin.content.isEmpty
                                    ? '[${messageTypeLabel(pin.messageType)}]'
                                    : pin.content),
                            style: theme.textTheme.labelSmall,
                          ),
                          IconButton(
                            tooltip: '取消置顶',
                            onPressed: () => onUnpin(pin),
                            visualDensity: VisualDensity.compact,
                            iconSize: 14,
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The in-thread search field. The query is debounced by the caller so typing
/// does not issue a request per keystroke against the full-text index.
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.onChanged,
    required this.onClose,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: true,
              onChanged: onChanged,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 18),
                hintText: '搜索本会话的消息',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          IconButton(
            tooltip: '关闭搜索',
            onPressed: onClose,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// The search results, drawn above the transcript rather than inside it so a hit
/// does not have to be loaded to be readable.
class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.workbench, required this.onJump});

  final WorkbenchController workbench;
  final ValueChanged<SearchHit> onJump;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (workbench.searching) {
      return const LinearProgressIndicator(minHeight: 2);
    }
    final hits = workbench.searchHits;
    if (hits.isEmpty) {
      return Container(
        color: theme.colorScheme.surface,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          workbench.searchError ?? '没有找到包含该关键词的消息',
          style: theme.textTheme.labelSmall?.copyWith(
            color: workbench.searchError == null
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.error,
          ),
        ),
      );
    }
    return Container(
      constraints: const BoxConstraints(maxHeight: 190),
      color: theme.colorScheme.surface,
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: hits.length,
        separatorBuilder: (context, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final hit = hits[index];
          final fromVisitor = hit.senderType == 'VISITOR';
          return ListTile(
            dense: true,
            leading: Icon(
              fromVisitor ? Icons.person_outline : Icons.support_agent,
              size: 18,
            ),
            title: _HighlightedExcerpt(text: hit.excerpt),
            subtitle: Text(
              '${hit.senderName.isEmpty ? (fromVisitor ? '访客' : '客服') : hit.senderName}'
              ' · ${fullTime(hit.createdAt)}',
              style: theme.textTheme.labelSmall,
            ),
            onTap: () => onJump(hit),
          );
        },
      ),
    );
  }
}

/// Renders a server-built excerpt, turning the `<< >>` markers into a highlight.
///
/// The markers are escaped before they are interpreted, so a message that
/// literally contains `<<` cannot forge a highlight — only the delimiter the
/// server inserted can.
class _HighlightedExcerpt extends StatelessWidget {
  const _HighlightedExcerpt({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodySmall;
    final spans = <TextSpan>[];
    var index = 0;
    while (index < text.length) {
      final open = text.indexOf('<<', index);
      if (open < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      final close = text.indexOf('>>', open + 2);
      if (close < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (open > index) {
        spans.add(TextSpan(text: text.substring(index, open)));
      }
      spans.add(
        TextSpan(
          text: text.substring(open + 2, close),
          style: base?.copyWith(
            backgroundColor: theme.colorScheme.primaryContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      index = close + 2;
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _TypingHint extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '对方正在输入…',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

/// One message.
///
/// Four things can appear in a thread and each is framed differently so the
/// agent can tell them apart without reading: the visitor's messages (left),
/// their own (right, tinted), internal notes (full width, warning colour, never
/// sent to the customer) and system events (centred, subtle).
///
/// A recalled message keeps its place as a tombstone rather than disappearing,
/// so the transcript an agent scrolled past does not shift underneath them.
/// 单条消息气泡组件。
///
/// 桌面端支持鼠标悬停显示悬浮彩色操作胶囊（回复、表情回应、置顶、转发、编辑/撤回），
/// 平时隐藏以保持消息流清爽；移动端通过长按气泡呼出底部操作菜单。
class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    required this.message,
    required this.selfId,
    required this.fileUrl,
    required this.imageUrls,
    required this.receipt,
    required this.flash,
    required this.onRetry,
    required this.onQuote,
    required this.onEdit,
    required this.onRecall,
    required this.onReact,
    required this.onPin,
    required this.onForward,
  });

  final ChatMessage message;
  final String selfId;
  final String Function(String) fileUrl;

  /// 当前已加载记录里的图片，顺序与时间线一致。更早的要先翻出来才进这组。
  final List<String> imageUrls;
  final MessageReceipt receipt;

  /// True while this message is the target of a jump, which draws a brief
  /// highlight so the agent can see where they landed.
  final bool flash;

  final VoidCallback onRetry;
  final VoidCallback onQuote;
  final VoidCallback onEdit;
  final VoidCallback onRecall;
  final VoidCallback onReact;
  final VoidCallback onPin;
  final VoidCallback onForward;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  bool _hovered = false;

  ChatMessage get message => widget.message;
  String get selfId => widget.selfId;
  String Function(String) get fileUrl => widget.fileUrl;
  List<String> get imageUrls => widget.imageUrls;
  MessageReceipt get receipt => widget.receipt;
  bool get flash => widget.flash;
  VoidCallback get onRetry => widget.onRetry;
  VoidCallback get onQuote => widget.onQuote;
  VoidCallback get onEdit => widget.onEdit;
  VoidCallback get onRecall => widget.onRecall;
  VoidCallback get onReact => widget.onReact;
  VoidCallback get onPin => widget.onPin;
  VoidCallback get onForward => widget.onForward;

  /// The agent's own bubble keeps the reply bar and the quote control, but a
  /// system event or a note has none of them.
  bool get _mine => message.isMine(selfId);

  bool get _canEdit =>
      !message.isDeleted &&
      message.messageType == 'TEXT' &&
      message.attachments.isEmpty &&
      _mine;

  bool get _canRecall => !message.isDeleted && _mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDesktop = MediaQuery.sizeOf(context).width >= 760;
    // 自动回复走坐席侧气泡，不再与「已分配…」一类系统灰字混用。
    if (message.isAutomation) {
      return _AutomationReplyBubble(message: message, flash: flash);
    }
    if (message.isSystem ||
        (message.messageType == 'EVENT' && !message.isPrivate)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? theme.colorScheme.surfaceContainerHighest.withAlpha(110)
                  : const Color(0xFFF0F2FA),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              message.content,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }
    if (message.isPrivate) {
      return _NoteBubble(
        message: message,
        flash: flash,
        receipt: receipt,
        onRetry: onRetry,
      );
    }

    final isAgent = message.isFromAgent;
    // 坐席气泡统一采用品牌电光紫渐变配纯白文字，与纯白访客气泡清晰区分。
    final textColor = isAgent ? Colors.white : theme.colorScheme.onSurface;
    final showHoverBar =
        isDesktop && !message.isDeleted && message.sequence > 0;

    return MouseRegion(
      onEnter: isDesktop ? (_) => setState(() => _hovered = true) : null,
      onExit: isDesktop ? (_) => setState(() => _hovered = false) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment:
              isAgent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (message.isAi) ...<Widget>[
                    Icon(Icons.auto_awesome,
                        size: 12, color: theme.colorScheme.primary),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    isAgent
                        ? (message.senderName.isEmpty
                            ? '我'
                            : message.senderName)
                        : (message.senderName.isEmpty
                            ? '访客'
                            : message.senderName),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (message.isAi) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      'AI 自动回复',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                  if (message.isForwarded) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      '转发',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (message.isEdited) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      '已编辑',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (message.isPinned) ...<Widget>[
                    const SizedBox(width: 6),
                    Icon(Icons.push_pin,
                        size: 11, color: theme.colorScheme.primary),
                  ],
                  if (showHoverBar) ...[
                    const SizedBox(width: 8),
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 140),
                      opacity: _hovered ? 1 : 0,
                      child: IgnorePointer(
                        ignoring: !_hovered,
                        child: _BubbleActions(
                          isAgent: isAgent,
                          onQuote: onQuote,
                          onReact: onReact,
                          onPin: onPin,
                          onForward: onForward,
                          onEdit: _canEdit ? onEdit : null,
                          onRecall: _canRecall ? onRecall : null,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            _BubbleShell(
              flash: flash,
              isAgent: isAgent,
              onLongPress: message.isDeleted || message.sequence <= 0
                  ? null
                  : () {
                      final actions = <(String, IconData, KeenChatIconPalette, VoidCallback)>[
                        (
                          '复制消息',
                          Icons.copy_rounded,
                          KeenChatIconPalettes.overview,
                          () => copyToClipboard(
                              context, message.content, '消息内容',
                              onCopied: () =>
                                  _ChatTipScope.show(context, '消息内容已复制')),
                        ),
                        (
                          '引用回复',
                          Icons.reply_rounded,
                          KeenChatIconPalettes.inbox,
                          onQuote,
                        ),
                        (
                          '添加表情回应',
                          Icons.add_reaction_outlined,
                          KeenChatIconPalettes.knowledge,
                          onReact,
                        ),
                        (
                          '置顶消息',
                          Icons.push_pin_outlined,
                          KeenChatIconPalettes.warning,
                          onPin,
                        ),
                        (
                          '转发到其它会话',
                          Icons.forward_outlined,
                          KeenChatIconPalettes.groups,
                          onForward,
                        ),
                        if (_canEdit)
                          (
                            '编辑消息',
                            Icons.edit_outlined,
                            KeenChatIconPalettes.ai,
                            onEdit,
                          ),
                        if (_canRecall)
                          (
                            '撤回消息',
                            Icons.delete_outline_rounded,
                            KeenChatIconPalettes.enterprise,
                            onRecall,
                          ),
                      ];
                      showModalBottomSheet<void>(
                        context: context,
                        useSafeArea: true,
                        isScrollControlled: true,
                        shape: const RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.vertical(top: Radius.circular(20)),
                        ),
                        builder: (sheet) => SafeArea(
                          top: false,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 36,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 10),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.outlineVariant,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                                for (final item in actions)
                                  ListTile(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    leading: KeenChatColorBadge(
                                      icon: item.$2,
                                      palette: item.$3,
                                      size: 32,
                                      iconSize: 16,
                                      elevated: false,
                                    ),
                                    title: Text(
                                      item.$1,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    onTap: () {
                                      Navigator.pop(sheet);
                                      item.$4();
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (message.replyTo != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _QuoteBlock(
                        quote: message.replyTo!,
                        onSurface: isAgent,
                      ),
                    ),
                  if (message.isDeleted)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.block,
                          size: 14,
                          color: isAgent
                              ? Colors.white70
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '这条消息已被撤回',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
                            color: isAgent
                                ? Colors.white70
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    )
                  else ...<Widget>[
                    if (message.messageType == 'CARD' &&
                        message.metadata['card'] is Map)
                      _CommerceCard(
                          card: Map<String, dynamic>.from(
                              message.metadata['card'] as Map)),
                    if (message.attachments.isNotEmpty)
                      _Attachments(
                        attachments: message.attachments,
                        fileUrl: fileUrl,
                        imageUrls: imageUrls,
                        alignEnd: isAgent,
                        voiceDuration: message.voiceDuration,
                      ),
                    if (message.content.trim().isNotEmpty &&
                        !(message.messageType == 'CARD' &&
                            message.metadata['card'] is Map))
                      Padding(
                        padding: EdgeInsets.only(
                          top: message.attachments.isEmpty ? 0 : 8,
                        ),
                        child: MediaQuery.sizeOf(context).width < 760
                            ? Text(message.content,
                                style: withWebEmojiFallback(
                                    theme.textTheme.bodyMedium?.copyWith(
                                          color: textColor,
                                          fontSize: 15,
                                          height: 1.65,
                                        ) ??
                                        TextStyle(
                                            color: textColor,
                                            fontSize: 15,
                                            height: 1.65)))
                            : SelectableText(
                                message.content,
                                style: withWebEmojiFallback(theme
                                        .textTheme.bodyMedium
                                        ?.copyWith(color: textColor) ??
                                    TextStyle(color: textColor)),
                              ),
                      ),
                  ],
                ],
              ),
            ),
            // 气泡下方固定展示发送时间；坐席消息再跟投递/已读状态。
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 2, right: 2),
              child: _MessageStatusRow(
                sentAt: message.createdAt,
                receipt: receipt,
                alignEnd: isAgent,
                error: message.error,
                onRetry: receipt == MessageReceipt.failed ? onRetry : null,
              ),
            ),
            if (message.reactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _ReactionRow(reactions: message.reactions),
              ),
          ],
        ),
      ),
    );
  }
}

/// The rounded box a message sits in, so the bubble and the jump highlight are
/// defined once instead of at every call site.
class _CommerceCard extends StatelessWidget {
  const _CommerceCard({required this.card});
  final Map<String, dynamic> card;
  @override
  Widget build(BuildContext context) {
    final amount = card['amountMinor'];
    final price = amount is int && amount >= 0
        ? '${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}'
        : '';
    final image = Uri.tryParse('${card['imageUrl'] ?? ''}');
    final link = Uri.tryParse('${card['url'] ?? ''}');
    final order = card['kind'] == 'ORDER';
    return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (image != null && ['http', 'https'].contains(image.scheme))
            Image.network(image.toString(),
                height: 140,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.image_not_supported_outlined)),
          Text('${card['title'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          if (order) ...[
            SelectableText('订单号：${card['orderNumber'] ?? ''}'),
            Text('${card['status'] ?? ''}')
          ],
          SelectableText('${card['currency'] ?? ''} $price'),
          if (link != null && ['http', 'https'].contains(link.scheme))
            TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: link.toString()));
                  if (context.mounted) _ChatTipScope.show(context, '链接已复制');
                },
                child: Text('复制${order ? '订单' : '商品'}链接')),
        ]));
  }
}

/// 自动回复：坐席侧淡蓝气泡 +「自动回复」角标；多段文案首段加粗、其余作步骤。
class _AutomationReplyBubble extends StatelessWidget {
  const _AutomationReplyBubble({required this.message, required this.flash});

  final ChatMessage message;
  final bool flash;

  static const _productSenderNames = {
    'KeenChat AI 助手',
    '语聊助手',
    'KeenChat AI 客服',
    '语聊客服',
    'AI 助手',
    'AI助手',
    '客服助手',
  };

  static List<String> _paragraphs(String raw) => raw
      .split(RegExp(r'\n+'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  /// 跟嵌入入口标题一致；历史消息里的产品品牌名降级为「自动回复」。
  static String _senderLabel(ChatMessage message) {
    final meta = asString(message.metadata['senderName']).trim();
    if (meta.isNotEmpty && !_productSenderNames.contains(meta)) {
      return meta;
    }
    final name = message.senderName.trim();
    if (name.isNotEmpty && !_productSenderNames.contains(name)) {
      return name;
    }
    return '自动回复';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = _paragraphs(message.content);
    final title = parts.isEmpty ? message.content.trim() : parts.first;
    final steps = parts.length > 1 ? parts.sublist(1) : const <String>[];
    final ink = theme.colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4, right: 4),
            child: Text(
              _senderLabel(message),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          _BubbleShell(
            flash: flash,
            isAgent: true,
            softAgentTint: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '自动回复',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 10.5,
                    ),
                  ),
                ),
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w600,
                    height: 1.55,
                  ),
                ),
                if (steps.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 16,
                        thickness: 1,
                        color: theme.colorScheme.primary.withOpacity(0.08),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.only(top: 6, right: 8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withOpacity(0.45),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            steps[i],
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: ink.withOpacity(0.88),
                              height: 1.5,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 2),
            child: _MessageStatusRow(
              sentAt: message.createdAt,
              receipt: MessageReceipt.none,
              alignEnd: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// 消息气泡外壳容器。
///
/// 坐席常规消息默认使用电光紫品牌渐变配纯白文字，访客消息使用纯白浮雕卡片；
/// 当 [softAgentTint] 为 true（如自动回复步骤卡）时回退为浅薰衣草底配深色正文。
class _BubbleShell extends StatelessWidget {
  const _BubbleShell({
    required this.flash,
    required this.isAgent,
    required this.child,
    this.onLongPress,
    this.softAgentTint = false,
  });

  final bool flash;
  final bool isAgent;
  final Widget child;
  final VoidCallback? onLongPress;
  final bool softAgentTint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mobile = MediaQuery.sizeOf(context).width < 760;
    final bubbleColor = isAgent
        ? RelayTheme.agentBubble(scheme)
        : RelayTheme.visitorBubble(scheme);
    final light = scheme.brightness == Brightness.light;
    final useAgentGradient = isAgent && !softAgentTint;
    // 按内容收缩，只设最大宽度；短消息不再被撑成整行宽。
    return LayoutBuilder(builder: (context, constraints) {
      final maxBubble =
          (constraints.maxWidth * (mobile ? 0.84 : _bubbleWidthFactor))
              .clamp(96.0, 520.0);
      return Align(
        alignment: isAgent ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxBubble),
          child: GestureDetector(
              onLongPress: mobile ? onLongPress : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  gradient: useAgentGradient ? RelayTheme.actionGradient : null,
                  color: useAgentGradient
                      ? null
                      : (isAgent ? bubbleColor : (light ? Colors.white : bubbleColor)),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(isAgent ? 16 : 6),
                    bottomRight: Radius.circular(isAgent ? 6 : 16),
                  ),
                  border: Border.all(
                    color: flash
                        ? scheme.primary
                        : (useAgentGradient
                            ? Colors.transparent
                            : (isAgent
                                ? RelayTheme.indigo.withAlpha(36)
                                : (light
                                    ? const Color(0xFFE7EAF6)
                                    : scheme.outlineVariant.withAlpha(180)))),
                    width: flash ? 2 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: useAgentGradient
                          ? RelayTheme.indigo.withAlpha(light ? 56 : 70)
                          : const Color(0xFF131B2E)
                              .withAlpha(light ? 12 : 40),
                      blurRadius: useAgentGradient ? 16 : 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: useAgentGradient ? Colors.white : scheme.onSurface,
                  ),
                  child: child,
                ),
              )),
        ),
      );
    });
  }
}

/// The quote inside a reply. It is a snapshot taken when the reply was written,
/// so editing or recalling the original afterwards does not rewrite history.
class _QuoteBlock extends StatelessWidget {
  const _QuoteBlock({required this.quote, required this.onSurface});

  final QuotedMessage quote;
  final bool onSurface;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // onSurface=true 表示嵌在坐席渐变气泡内，引用条使用半透明纯白文字与描边。
    final color = onSurface
        ? Colors.white.withAlpha(235)
        : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: color.withAlpha(onSurface ? 180 : 120), width: 3),
        ),
        color: onSurface ? Colors.white.withAlpha(34) : color.withAlpha(20),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(6),
          bottomRight: Radius.circular(6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            quote.senderName.isEmpty
                ? (quote.senderType == 'VISITOR' ? '访客' : '客服')
                : quote.senderName,
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
          Text(
            quote.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontStyle: quote.isDeleted ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ],
      ),
    );
  }
}

/// The aggregated reactions under a bubble.
class _ReactionRow extends StatelessWidget {
  const _ReactionRow({required this.reactions});

  final List<MessageReaction> reactions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: <Widget>[
        for (final reaction in reactions)
          Tooltip(
            message: kReactionLabels[reaction.emoji] ?? reaction.emoji,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: reaction.mine
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: reaction.mine
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                ),
              ),
              child: Text(
                '${reaction.emoji} ${reaction.count}',
                style: withWebEmojiFallback(
                    theme.textTheme.labelSmall ?? const TextStyle()),
              ),
            ),
          ),
      ],
    );
  }
}

/// 桌面端气泡悬浮彩色操作胶囊。
///
/// 仅在鼠标悬停于消息气泡区域时显现，收纳引用、回应、置顶、转发与编辑/撤回操作。
class _BubbleActions extends StatelessWidget {
  const _BubbleActions({
    required this.isAgent,
    required this.onQuote,
    required this.onReact,
    required this.onPin,
    required this.onForward,
    this.onEdit,
    this.onRecall,
  });

  final bool isAgent;
  final VoidCallback onQuote;
  final VoidCallback onReact;
  final VoidCallback onPin;
  final VoidCallback onForward;
  final VoidCallback? onEdit;
  final VoidCallback? onRecall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    if (MediaQuery.sizeOf(context).width < 760) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1F2740) : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: dark
              ? theme.colorScheme.outlineVariant
              : const Color(0xFFE2E7FF),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF131B2E).withAlpha(18),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          KeenChatSoftIconButton(
            icon: Icons.reply_rounded,
            palette: KeenChatIconPalettes.inbox,
            tooltip: '引用回复',
            size: 24,
            iconSize: 13.5,
            onPressed: onQuote,
          ),
          const SizedBox(width: 3),
          KeenChatSoftIconButton(
            icon: Icons.add_reaction_outlined,
            palette: KeenChatIconPalettes.knowledge,
            tooltip: '添加回应',
            size: 24,
            iconSize: 13.5,
            onPressed: onReact,
          ),
          const SizedBox(width: 3),
          KeenChatSoftIconButton(
            icon: Icons.push_pin_outlined,
            palette: KeenChatIconPalettes.warning,
            tooltip: '置顶',
            size: 24,
            iconSize: 13.5,
            onPressed: onPin,
          ),
          const SizedBox(width: 3),
          KeenChatSoftIconButton(
            icon: Icons.forward_outlined,
            palette: KeenChatIconPalettes.groups,
            tooltip: '转发到其它会话',
            size: 24,
            iconSize: 13.5,
            onPressed: onForward,
          ),
          if (onEdit != null) ...[
            const SizedBox(width: 3),
            KeenChatSoftIconButton(
              icon: Icons.edit_outlined,
              palette: KeenChatIconPalettes.ai,
              tooltip: '编辑',
              size: 24,
              iconSize: 13.5,
              onPressed: onEdit,
            ),
          ],
          if (onRecall != null) ...[
            const SizedBox(width: 3),
            KeenChatSoftIconButton(
              icon: Icons.delete_outline_rounded,
              palette: KeenChatIconPalettes.enterprise,
              tooltip: '撤回',
              size: 24,
              iconSize: 13.5,
              onPressed: onRecall,
            ),
          ],
        ],
      ),
    );
  }
}

/// 消息时间 + 投递回执：发送中 / 未读 / 已送达 / 已读 / 发送失败。
class _MessageStatusRow extends StatelessWidget {
  const _MessageStatusRow({
    required this.sentAt,
    required this.receipt,
    required this.alignEnd,
    this.error,
    this.onRetry,
  });

  final DateTime sentAt;
  final MessageReceipt receipt;
  final bool alignEnd;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mute = theme.colorScheme.outline;
    final children = <Widget>[
      Text(
        clockTime(sentAt),
        style: theme.textTheme.labelSmall?.copyWith(color: mute),
      ),
    ];

    if (receipt == MessageReceipt.sending) {
      children.addAll([
        const SizedBox(width: 6),
        SizedBox(
          width: 10,
          height: 10,
          child: CircularProgressIndicator(
            strokeWidth: 1.6,
            color: mute,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          MessageReceipt.sending.label,
          style: theme.textTheme.labelSmall?.copyWith(color: mute),
        ),
      ]);
    } else if (receipt == MessageReceipt.failed) {
      children.addAll([
        const SizedBox(width: 6),
        Icon(Icons.error_outline, size: 13, color: theme.colorScheme.error),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Text(
            error?.isNotEmpty == true ? error! : MessageReceipt.failed.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        if (onRetry != null)
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 26),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('重试'),
          ),
      ]);
    } else if (receipt != MessageReceipt.none) {
      // 三态必须可辨：未读=单勾灰、已送达=双勾灰、已读=双勾主色 + 文案。
      final color =
          receipt == MessageReceipt.read ? theme.colorScheme.primary : mute;
      final icon = switch (receipt) {
        MessageReceipt.read => Icons.done_all,
        MessageReceipt.delivered => Icons.done_all,
        _ => Icons.done,
      };
      children.addAll([
        const SizedBox(width: 6),
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 3),
        Text(
          receipt.label,
          style: theme.textTheme.labelSmall?.copyWith(color: color),
        ),
      ]);
    }

    return Align(
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// An internal note. Rendered full width in a warning tone, because the one
/// mistake that matters here is an agent thinking they replied to the customer.
class _NoteBubble extends StatelessWidget {
  const _NoteBubble({
    required this.message,
    this.flash = false,
    this.receipt = MessageReceipt.none,
    this.onRetry,
  });

  final ChatMessage message;
  final bool flash;
  final MessageReceipt receipt;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.tertiary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: color
                  .withAlpha(theme.brightness == Brightness.dark ? 36 : 24),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: flash ? theme.colorScheme.primary : color.withAlpha(80),
                width: flash ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.sticky_note_2_outlined, size: 14, color: color),
                    const SizedBox(width: 6),
                    Text(
                      '内部备注',
                      style: theme.textTheme.labelSmall?.copyWith(color: color),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      message.senderName.isEmpty ? '同事' : message.senderName,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (message.isEdited) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        '已编辑',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                SelectableText(message.content,
                    style: withWebEmojiFallback(
                        theme.textTheme.bodySmall ?? const TextStyle())),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _MessageStatusRow(
              sentAt: message.createdAt,
              receipt: receipt == MessageReceipt.none
                  ? MessageReceipt.none
                  : receipt,
              alignEnd: false,
              error: message.error,
              onRetry: receipt == MessageReceipt.failed ? onRetry : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// 坐席端图片全屏预览：双指缩放，多张时左右切换，点遮罩或关闭退出。
void _openImagePreview(BuildContext context, List<String> urls, String url) {
  final gallery = urls.isEmpty ? <String>[url] : urls;
  var index = gallery.indexOf(url);
  if (index < 0) {
    gallery.add(url);
    index = gallery.length - 1;
  }
  showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.88),
    builder: (dialogContext) {
      return _ImageGalleryDialog(
        urls: List<String>.of(gallery),
        initialIndex: index,
      );
    },
  );
}

class _ImageGalleryDialog extends StatefulWidget {
  const _ImageGalleryDialog({required this.urls, required this.initialIndex});

  final List<String> urls;
  final int initialIndex;

  @override
  State<_ImageGalleryDialog> createState() => _ImageGalleryDialogState();
}

class _ImageGalleryDialogState extends State<_ImageGalleryDialog> {
  late int _index = widget.initialIndex;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= widget.urls.length) return;
    setState(() => _index = next);
  }

  @override
  Widget build(BuildContext context) {
    final multi = widget.urls.length > 1;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _step(-1);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          _step(1);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fill(
              child: Center(
                child: InteractiveViewer(
                  key: ValueKey(_index),
                  minScale: 0.8,
                  maxScale: 4,
                  child: Image.network(
                    widget.urls[_index],
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stack) => const Text(
                      '图片加载失败',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              ),
            ),
            if (multi)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.center,
                  child: IconButton(
                    tooltip: '上一张',
                    onPressed: _index > 0 ? () => _step(-1) : null,
                    icon: const Icon(Icons.chevron_left, color: Colors.white),
                    iconSize: 36,
                  ),
                ),
              ),
            if (multi)
              Positioned(
                right: 48,
                top: 0,
                bottom: 0,
                child: Align(
                  alignment: Alignment.center,
                  child: IconButton(
                    tooltip: '下一张',
                    onPressed: _index < widget.urls.length - 1
                        ? () => _step(1)
                        : null,
                    icon: const Icon(Icons.chevron_right, color: Colors.white),
                    iconSize: 36,
                  ),
                ),
              ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
            if (multi)
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: Text(
                  '${_index + 1} / ${widget.urls.length}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Image and file bubbles. Images are loaded straight from the authenticated
/// file endpoint with the session token in the query, which is why the console
/// does not need a separate image cache layer.
class _Attachments extends StatelessWidget {
  const _Attachments({
    required this.attachments,
    required this.fileUrl,
    required this.imageUrls,
    required this.alignEnd,
    this.voiceDuration,
  });

  final List<Attachment> attachments;
  final String Function(String) fileUrl;
  final List<String> imageUrls;
  final bool alignEnd;

  /// The duration the sending device measured. Audio the player has not buffered
  /// cannot report one, and a voice note that shows no length at all is unhelpful.
  final Duration? voiceDuration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final attachment in attachments)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: attachment.isImage
                ? Builder(
                    builder: (context) {
                      final url = fileUrl(attachment.url);
                      // 主工作台缩略图可点开全屏预览，与访客端灯箱对齐全链路体验。
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () =>
                              _openImagePreview(context, imageUrls, url),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                  maxWidth: 260, maxHeight: 260),
                              child: Image.network(
                                url,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stack) =>
                                    _FileChip(
                                  attachment: attachment,
                                  url: url,
                                ),
                                loadingBuilder: (context, child, progress) =>
                                    progress == null
                                        ? child
                                        : const SizedBox(
                                            width: 180,
                                            height: 120,
                                            child: Center(
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2),
                                            ),
                                          ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  )
                : attachment.isAudio
                    ? _VoiceNote(
                        url: fileUrl(attachment.url),
                        duration: voiceDuration,
                        onSurface: alignEnd,
                      )
                    : _FileChip(
                        attachment: attachment,
                        url: fileUrl(attachment.url),
                      ),
          ),
        if (attachments.length > 1)
          Text(
            '共 ${attachments.length} 个附件',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// A voice note: one tap to play, one tap to stop.
///
/// The player is a singleton across the whole console, so this widget only has
/// to remember whether *it* is the note that is playing, and reset when the
/// player moves on.
class _VoiceNote extends StatefulWidget {
  const _VoiceNote({
    required this.url,
    required this.onSurface,
    this.duration,
  });

  final String url;
  final bool onSurface;
  final Duration? duration;

  @override
  State<_VoiceNote> createState() => _VoiceNoteState();
}

class _VoiceNoteState extends State<_VoiceNote> {
  bool _playing = false;
  String? _error;

  @override
  void dispose() {
    // Leaving the thread while a note plays would otherwise keep the audio
    // going with no visible control anywhere on screen.
    if (_playing) {
      unawaited(VoicePlayer.instance.stop());
    }
    super.dispose();
  }

  Future<void> _toggle() async {
    final player = VoicePlayer.instance;
    if (!VoicePlayer.supported) {
      return;
    }
    if (_playing) {
      setState(() => _playing = false);
      await player.stop();
      return;
    }
    setState(() {
      _playing = true;
      _error = null;
    });
    try {
      await player.toggle(
        widget.url,
        onStopped: () {
          if (mounted) {
            setState(() => _playing = false);
          }
        },
      );
    } on Exception catch (failure) {
      if (mounted) {
        setState(() {
          _playing = false;
          _error = '$failure';
        });
      }
    }
  }

  /// How wide to draw the pill, so a long note reads as longer than a short one.
  double get _width {
    final seconds = widget.duration?.inSeconds ?? 1;
    return (72 + seconds.clamp(1, 30) * 4.0).clamp(72.0, 200.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = widget.onSurface
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;
    final canPlay = VoicePlayer.supported;
    final label = widget.duration == null
        ? '语音'
        : '${widget.duration!.inSeconds.clamp(1, 999)}″';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Tooltip(
          message: canPlay ? '' : '此平台不支持在客户端播放，请下载收听',
          child: InkWell(
            onTap: canPlay ? _toggle : null,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: _width,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: color.withAlpha(28),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withAlpha(70)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    !canPlay
                        ? Icons.download_outlined
                        : (_playing
                            ? Icons.stop_circle_outlined
                            : Icons.play_circle_outline),
                    size: 18,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _playing
                        ? LinearProgressIndicator(
                            minHeight: 3,
                            backgroundColor: color.withAlpha(40),
                            color: color,
                          )
                        : Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: color),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '播放失败，可下载后收听',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}

/// 图片留在会话里看。其它文件交给浏览器打开，PDF 和文本可以当场看，其余类型下载。
Future<void> _openAttachmentPreview(
  BuildContext context,
  Attachment attachment,
  String url,
  List<String> imageUrls,
) async {
  if (attachment.isImage) {
    _openImagePreview(context, imageUrls, url);
    return;
  }
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  final opened = await launchUrl(
    uri,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_blank',
  );
  if (!opened && context.mounted) {
    _ChatTipScope.show(context, '没有打开${attachment.fileName}');
  }
}

class _FileChip extends StatelessWidget {
  const _FileChip({required this.attachment, required this.url});

  final Attachment attachment;
  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _openAttachmentPreview(
          context,
          attachment,
          url,
          attachment.isImage ? [url] : const [],
        ),
        child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withAlpha(160),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            attachment.isVideo
                ? Icons.videocam_outlined
                : attachment.isAudio
                    ? Icons.audiotrack_outlined
                    : Icons.insert_drive_file_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  attachment.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  fileSize(attachment.sizeBytes),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '复制下载链接',
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            onPressed: () {
              // 复制成功的确认走会话内小提示，不再额外弹第二条 SnackBar。
              copyToClipboard(context, url, '下载链接',
                  onCopied: () => _ChatTipScope.show(
                      context, '下载链接已复制（含访问令牌）'));
            },
            icon: const Icon(Icons.link),
          ),
        ],
      ),
        ),
      ),
    );
  }
}

class _ReplyBlock {
  const _ReplyBlock(this.title, this.detail, {required this.canNote});

  final String title;
  final String detail;
  final bool canNote;
}

/// 不能再回复时贴在输入区的常驻条。再按发送只让这条闪一下。
class _BlockedReplyBar extends StatefulWidget {
  const _BlockedReplyBar({
    required this.title,
    required this.detail,
    required this.flash,
    this.onWriteNote,
  });

  final String title;
  final String detail;
  final int flash;
  final VoidCallback? onWriteNote;

  @override
  State<_BlockedReplyBar> createState() => _BlockedReplyBarState();
}

class _BlockedReplyBarState extends State<_BlockedReplyBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  @override
  void didUpdateWidget(covariant _BlockedReplyBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.flash != oldWidget.flash) {
      _flash.forward(from: 0).whenComplete(() {
        if (mounted) _flash.reverse();
      });
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  /// 构建已结束/只读会话的底部悬浮锁定卡片。
  ///
  /// 展示锁定图标、不可回复原因，以及直达内部备注模式的快捷按钮；
  /// 当用户重复触发发送时通过 [_flash] 触发暖色边框闪烁反馈。
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, _) {
        final hot = _flash.value > 0.01;
        return ColoredBox(
          color: dark ? theme.colorScheme.surface : RelayTheme.pageBg,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: hot
                    ? const Color(0xFFFFF4D6)
                    : (dark ? const Color(0xFF1A202E) : Colors.white),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hot
                      ? const Color(0xFFF59E0B)
                      : (dark
                          ? theme.colorScheme.outlineVariant
                          : const Color(0xFFE7EAF6)),
                ),
                boxShadow: dark
                    ? null
                    : [
                        BoxShadow(
                          color: const Color(0xFF131B2E).withAlpha(14),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: Row(
                children: [
                  const KeenChatColorBadge(
                    icon: Icons.lock_outline,
                    palette: KeenChatIconPalettes.warning,
                    size: 38,
                    iconSize: 19,
                    radius: 11,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (widget.detail.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              widget.detail,
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.onWriteNote != null) ...[
                    const SizedBox(width: 12),
                    LuminousGradientButton(
                      label: '写内部备注',
                      icon: Icons.add_rounded,
                      onPressed: widget.onWriteNote,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The composer.
class _Composer extends StatefulWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.noteMode,
    required this.sending,
    required this.uploading,
    required this.pending,
    required this.fileUrl,
    required this.uploadError,
    required this.visitorTyping,
    this.typingDraft = '',
    required this.canned,
    required this.supportsFiles,
    required this.quote,
    this.statusHint,
    this.blockTitle,
    this.blockDetail,
    this.onWriteNote,
    this.blockFlash = 0,
    this.lockPublicReply = false,
    this.aiOpen = false,
    this.aiPanel,
    this.onOpenSearch,
    required this.onChanged,
    required this.onToggleNote,
    required this.onPickImage,
    required this.onPickCamera,
    required this.onPickFile,
    required this.onHoldVoice,
    required this.onVoiceError,
    required this.voiceControl,
    required this.onClearQuote,
    required this.onRemovePending,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool noteMode;
  final bool sending;
  final bool uploading;
  final List<Attachment> pending;
  final String Function(String) fileUrl;
  final String? uploadError;
  final bool visitorTyping;

  /// 访客正在输入但尚未发送的实时草稿文本。
  final String typingDraft;
  final List<CannedResponse> canned;
  final bool supportsFiles;

  /// The message the next reply will quote, if the agent picked one.
  final ChatMessage? quote;

  /// 输入区常驻说明（他人会话 / 已解决等）。已改由 [blockTitle] 常驻条承接时为空。
  final String? statusHint;

  /// 不能公开回复时替换输入框的主句。备注模式仍显示输入框。
  final String? blockTitle;
  final String? blockDetail;
  final VoidCallback? onWriteNote;
  final int blockFlash;

  /// 为 true 时禁止公开回复的附件与语音（内部备注不受影响）。
  final bool lockPublicReply;

  /// AI 芯片是否展开；面板由父级传入，嵌在模式行下方。
  final bool aiOpen;
  final Widget? aiPanel;

  /// 移动端「+」面板里的「聊天记录」入口；桌面端搜索仍走标题栏图标。
  final VoidCallback? onOpenSearch;

  final ValueChanged<String> onChanged;
  final ValueChanged<bool> onToggleNote;
  final Future<void> Function() onPickImage;
  final Future<void> Function() onPickCamera;
  final Future<void> Function() onPickFile;
  final Future<void> Function(RecordedVoice voice) onHoldVoice;
  final ValueChanged<String> onVoiceError;
  final Widget voiceControl;
  final VoidCallback onClearQuote;
  final ValueChanged<String> onRemovePending;
  final Future<void> Function() onSend;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _emojiPortal = OverlayPortalController();
  final Object _emojiTapGroup = Object();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant _Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final blockTitle = widget.blockTitle;
    if (blockTitle != null && !widget.noteMode) {
      return _BlockedReplyBar(
        title: blockTitle,
        detail: widget.blockDetail ?? '',
        flash: widget.blockFlash,
        onWriteNote: widget.onWriteNote,
      );
    }
    final controller = widget.controller;
    final focusNode = widget.focusNode;
    final noteMode = widget.noteMode;
    final sending = widget.sending;
    final uploading = widget.uploading;
    final pending = widget.pending;
    final fileUrl = widget.fileUrl;
    final uploadError = widget.uploadError;
    final visitorTyping = widget.visitorTyping;
    final canned = widget.canned;
    final supportsFiles = widget.supportsFiles;
    final quote = widget.quote;
    final statusHint = widget.statusHint;
    final lockPublicReply = widget.lockPublicReply;
    // 已结束、他人接待等各有自己的原因；锁住输入时不要一律写成接待或转派。
    final lockedHint = (statusHint != null && statusHint.isNotEmpty)
        ? statusHint
        : '请先完成接待或转派后再回复客户';
    final aiPanel = widget.aiPanel;
    final onChanged = widget.onChanged;
    final onToggleNote = widget.onToggleNote;
    final onPickImage = widget.onPickImage;
    final onPickFile = widget.onPickFile;
    final voiceControl = widget.voiceControl;
    final onClearQuote = widget.onClearQuote;
    final onRemovePending = widget.onRemovePending;
    final onSend = widget.onSend;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 760;
    if (compact) return _MobileComposer(composer: widget);
    void insert(String text) {
      final selection = controller.selection;
      final start =
          selection.start < 0 ? controller.text.length : selection.start;
      final end = selection.end < 0 ? start : selection.end;
      controller.text = controller.text.replaceRange(start, end, text);
      controller.selection =
          TextSelection.collapsed(offset: start + text.length);
      onChanged(controller.text);
      focusNode.requestFocus();
    }

    final isDark = theme.brightness == Brightness.dark;
    // 解析斜杠快捷话术指令（以 "/" 开头时按关键词实时过滤）。
    final rawText = controller.text;
    final slashActive = !noteMode &&
        !lockPublicReply &&
        canned.isNotEmpty &&
        rawText.startsWith('/');
    final slashQuery = slashActive ? rawText.substring(1).trim().toLowerCase() : '';
    final slashMatches = slashActive
        ? canned
            .where((item) =>
                slashQuery.isEmpty ||
                item.title.toLowerCase().contains(slashQuery) ||
                item.content.toLowerCase().contains(slashQuery))
            .take(6)
            .toList(growable: false)
        : const <CannedResponse>[];

    return Container(
      color: isDark ? scheme.surface : RelayTheme.canvasLight,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (visitorTyping)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1F2740)
                    : const Color(0xFFF3F2FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFDCD8FF),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.more_horiz_rounded,
                    size: 16,
                    color: RelayTheme.indigo,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.typingDraft.isNotEmpty
                          ? '访客正在输入：${widget.typingDraft}'
                          : '访客正在输入…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFFC7D2FE)
                            : const Color(0xFF4338CA),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (slashMatches.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A202E) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? scheme.outlineVariant
                      : const Color(0xFFE2E7FF),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x18131B2E),
                    blurRadius: 16,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: slashMatches.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: scheme.outlineVariant.withAlpha(110),
                ),
                itemBuilder: (ctx, idx) {
                  final item = slashMatches[idx];
                  return InkWell(
                    onTap: () {
                      controller.text = item.content;
                      controller.selection =
                          TextSelection.collapsed(offset: item.content.length);
                      onChanged(controller.text);
                      focusNode.requestFocus();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF0FF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '/${item.title}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: RelayTheme.indigo,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.content,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: isDark ? scheme.surfaceContainerLow : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? scheme.outlineVariant : const Color(0xFFE2E7FF),
              ),
              boxShadow: RelayTheme.softShadow(theme.brightness),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 模式 Tab 与常用工具同一行，保持桌面输入卡片紧凑清晰。
              Row(
                children: [
                  _ComposerModeTab(
                    label: '回复客户',
                    selected: !noteMode,
                    tone: scheme.primary,
                    onTap: () => onToggleNote(false),
                  ),
                  const SizedBox(width: 6),
                  _ComposerModeTab(
                    label: '内部备注',
                    selected: noteMode,
                    tone: const Color(0xFFF97316),
                    onTap: () => onToggleNote(true),
                  ),
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: scheme.outlineVariant,
                  ),
                  OverlayPortal.overlayChildLayoutBuilder(
                    controller: _emojiPortal,
                    overlayChildBuilder: (context, info) {
                      return ComposerEmojiPopover(
                        info: info,
                        tapGroup: _emojiTapGroup,
                        onDismiss: _emojiPortal.hide,
                        onPick: insert,
                      );
                    },
                    child: TapRegion(
                      groupId: _emojiTapGroup,
                      child: KeenChatSoftIconButton(
                        tooltip: '表情',
                        icon: Icons.sentiment_satisfied_alt_rounded,
                        palette: KeenChatIconPalettes.knowledge,
                        onPressed: _emojiPortal.toggle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  KeenChatSoftIconButton(
                    tooltip: lockPublicReply
                        ? lockedHint
                        : supportsClipboardImagePaste
                            ? '发送图片（也可 $pasteShortcutLabel 粘贴文件）'
                            : '发送图片',
                    icon: Icons.image_rounded,
                    palette: KeenChatIconPalettes.overview,
                    onPressed: uploading || lockPublicReply ? null : onPickImage,
                  ),
                  if (supportsFiles) ...[
                    const SizedBox(width: 5),
                    KeenChatSoftIconButton(
                      tooltip: lockPublicReply ? lockedHint : '发送文件',
                      icon: Icons.attach_file_rounded,
                      palette: KeenChatIconPalettes.groups,
                      onPressed: uploading || lockPublicReply ? null : onPickFile,
                    ),
                  ],
                  const SizedBox(width: 4),
                  IconTheme(
                    data: const IconThemeData(color: Color(0xFFE11D48), size: 20),
                    child: voiceControl,
                  ),
              if (canned.isNotEmpty)
                _CannedMenu(
                  canned: canned,
                  onPick: (content) {
                    controller.text = content;
                    controller.selection =
                        TextSelection.collapsed(offset: content.length);
                    onChanged(content);
                    focusNode.requestFocus();
                  },
                ),
              const Spacer(),
              if (uploading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (aiPanel != null) ...[
            const SizedBox(height: 6),
            aiPanel,
          ],
          const SizedBox(height: 6),
          if (statusHint != null)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer.withAlpha(160),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline,
                      size: 16, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      statusHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (uploadError != null)
            Text(uploadError,
                style: TextStyle(color: scheme.error, fontSize: 12)),
          if (quote != null)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(children: [
                Icon(Icons.reply, size: 15, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '回复 ${quote.senderName.isEmpty ? '访客' : quote.senderName}：${quote.content}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: '取消引用',
                  onPressed: onClearQuote,
                  iconSize: 16,
                  icon: const Icon(Icons.close),
                )
              ]),
            ),
          if (pending.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final attachment in pending)
                  InputChip(
                    avatar: Icon(
                      attachment.isImage
                          ? Icons.image_outlined
                          : Icons.attach_file,
                      size: 16,
                    ),
                    label: Text(
                        '${attachment.fileName} · ${fileSize(attachment.sizeBytes)}'),
                    onPressed: () => _openAttachmentPreview(
                      context,
                      attachment,
                      fileUrl(attachment.url),
                      [
                        for (final item in pending)
                          if (item.isImage) fileUrl(item.url),
                      ],
                    ),
                    onDeleted: () => onRemovePending(attachment.id),
                  )
              ]),
            ),
          // 输入框加高；发送嵌在右下角小按钮，避免外侧等高蓝块。
          // 回复/备注共用同一套底色与边框，只改提示文案和按钮文案，避免切换时框体“变形”。
          Stack(
            children: [
              Shortcuts(
                shortcuts: const <ShortcutActivator, Intent>{
                  SingleActivator(LogicalKeyboardKey.enter): _SendIntent(),
                  SingleActivator(LogicalKeyboardKey.numpadEnter):
                      _SendIntent(),
                },
                child: Actions(
                  actions: <Type, Action<Intent>>{
                    _SendIntent: CallbackAction<_SendIntent>(onInvoke: (_) {
                      onSend();
                      return null;
                    })
                  },
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 4,
                    maxLines: 8,
                    onChanged: onChanged,
                    textInputAction: TextInputAction.newline,
                    keyboardType: TextInputType.multiline,
                    style: withWebEmojiFallback(
                        theme.textTheme.bodyMedium ?? const TextStyle()),
                    decoration: InputDecoration(
                      hintText: noteMode
                          ? '写一条内部备注，访客看不到'
                          : lockPublicReply
                              ? lockedHint
                              : visitorTyping
                                  ? '对方正在输入…'
                                  : supportsClipboardImagePaste
                                      ? '输入回复内容…（$pasteShortcutLabel 可粘贴文件）'
                                      : '输入回复内容…',
                      filled: true,
                      fillColor:
                          isDark ? scheme.surfaceContainerLow : RelayTheme.canvasLight,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isDark
                              ? scheme.outlineVariant
                              : const Color(0xFFE2E7FF),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isDark
                              ? scheme.outlineVariant
                              : const Color(0xFFE2E7FF),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            const BorderSide(color: RelayTheme.blue, width: 1.4),
                      ),
                      contentPadding: const EdgeInsets.fromLTRB(12, 12, 112, 12),
                      hintStyle: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.outline),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                bottom: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: sending ? null : RelayTheme.actionGradient,
                    color: sending ? RelayTheme.indigo : null,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: sending
                        ? null
                        : [
                            BoxShadow(
                              color: RelayTheme.indigo.withAlpha(88),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                  ),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.transparent,
                      disabledForegroundColor: Colors.white,
                      shadowColor: Colors.transparent,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: sending ? null : onSend,
                    child: sending
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            noteMode ? '保存备注' : '发送回复 ↑',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
      ),
        ],
      ),
    );
  }
}

/// 输入区模式切换：选中只靠字重与主色文字，不加色块底，避免彩色胶囊看起来歪。
class _ComposerModeTab extends StatelessWidget {
  const _ComposerModeTab({
    required this.label,
    required this.selected,
    required this.tone,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            height: 1.3,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? tone : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

// 手机输入区把 Home 条画进自身底色，页面下不再另留一条空带。
class _MobileComposer extends StatefulWidget {
  const _MobileComposer({required this.composer});
  final _Composer composer;
  @override
  State<_MobileComposer> createState() => _MobileComposerState();
}

class _MobileComposerState extends State<_MobileComposer> {
  bool _emojiOpen = false;
  bool _voiceMode = false;

  /// 移动端底部彩色九宫格扩展工具抽屉展开状态。
  bool _toolsOpen = false;

  @override
  void initState() {
    super.initState();
    widget.composer.focusNode.addListener(_focus);
  }

  @override
  void didUpdateWidget(covariant _MobileComposer old) {
    super.didUpdateWidget(old);
    if (old.composer.focusNode != widget.composer.focusNode) {
      old.composer.focusNode.removeListener(_focus);
      widget.composer.focusNode.addListener(_focus);
    }
  }

  /// 输入框获焦时自动收起语音、表情与工具抽屉，保证软键盘弹出空间完整。
  void _focus() {
    if (!mounted || !widget.composer.focusNode.hasFocus) return;
    if (_voiceMode || _emojiOpen || _toolsOpen) {
      setState(() {
        _voiceMode = false;
        _emojiOpen = false;
        _toolsOpen = false;
      });
    }
  }

  @override
  void dispose() {
    widget.composer.focusNode.removeListener(_focus);
    super.dispose();
  }

  /// 将选中的表情插入光标所在位置并保持输入框焦点。
  void _insert(String text) {
    final c = widget.composer;
    final selection = c.controller.selection;
    final start =
        selection.isValid ? selection.start : c.controller.text.length;
    final end = selection.isValid ? selection.end : start;
    c.controller.text = c.controller.text.replaceRange(start, end, text);
    c.controller.selection =
        TextSelection.collapsed(offset: start + text.length);
    c.onChanged(c.controller.text);
    c.focusNode.requestFocus();
  }

  /// 构建顶部紧凑型图标工具按钮，优先渲染自研双色调矢量图标并保留原有尺寸与提示语义。
  Widget _compactToolButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    Color? color,
  }) {
    final glyph = KeenChatIconPalettes.glyphForIconData(icon);
    final effectiveColor = color ?? const Color(0xFF646A73);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size(28, 28),
        fixedSize: const Size(28, 28),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: glyph != null
          ? KeenChatVectorIcon(
              glyph: glyph,
              color: effectiveColor,
              size: 17,
              strokeWidth: 1.8,
            )
          : Icon(icon, size: 18, color: effectiveColor),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.composer;
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final dark = s.brightness == Brightness.dark;
    final background = dark ? s.surface : RelayTheme.canvasLight;
    final blocked = c.uploading || c.lockPublicReply;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final voiceEnabled =
        !c.sending && !c.uploading && !c.noteMode && !c.lockPublicReply;
    final mutedIcon = dark ? const Color(0xFF9CA3AF) : const Color(0xFF646A73);

    return BrowserBottomChrome(
      color: background,
      child: Container(
        key: const ValueKey('mobile-composer'),
        padding: EdgeInsets.fromLTRB(10, 8, 10, 8 + bottomInset),
        color: background,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (c.statusHint != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, left: 4, right: 4),
                child: Text(
                  c.statusHint!,
                  style: TextStyle(fontSize: 12, color: s.onSurfaceVariant),
                ),
              ),
            if (c.uploadError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, left: 4),
                child: Text(c.uploadError!,
                    style: TextStyle(color: s.error, fontSize: 12)),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: dark ? s.surfaceContainerLow : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: dark ? s.outlineVariant : const Color(0xFFE2E7FF),
                ),
                boxShadow: RelayTheme.softShadow(theme.brightness),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 顶部一行集成模式切换与高频工具入口，取消九宫格抽屉。
                    SizedBox(
                      height: 34,
                      child: Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () => c.onToggleNote(false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: !c.noteMode
                                    ? RelayTheme.blueSoft
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '回复客户',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: !c.noteMode
                                      ? RelayTheme.blue
                                      : mutedIcon,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              c.onToggleNote(true);
                              setState(() => _voiceMode = false);
                              c.focusNode.requestFocus();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: c.noteMode
                                    ? const Color(0xFFFFF7ED)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '内部备注',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: c.noteMode
                                      ? const Color(0xFFF97316)
                                      : mutedIcon,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _compactToolButton(
                                      tooltip: '表情',
                                      icon: Icons
                                          .sentiment_satisfied_alt_outlined,
                                      color: _emojiOpen
                                          ? RelayTheme.blue
                                          : mutedIcon,
                                      onPressed: () {
                                        c.focusNode.unfocus();
                                        setState(() {
                                          _emojiOpen = !_emojiOpen;
                                          if (_emojiOpen) _voiceMode = false;
                                        });
                                      },
                                    ),
                                    _compactToolButton(
                                      tooltip: '相册',
                                      icon: Icons.photo_outlined,
                                      color: blocked ? s.outline : mutedIcon,
                                      onPressed:
                                          blocked ? null : c.onPickImage,
                                    ),
                                    _compactToolButton(
                                      tooltip: '拍摄',
                                      icon: Icons.photo_camera_outlined,
                                      color: blocked ? s.outline : mutedIcon,
                                      onPressed:
                                          blocked ? null : c.onPickCamera,
                                    ),
                                    if (c.supportsFiles)
                                      _compactToolButton(
                                        tooltip: '文件',
                                        icon: Icons.attach_file,
                                        color: blocked ? s.outline : mutedIcon,
                                        onPressed:
                                            blocked ? null : c.onPickFile,
                                      ),
                                    if (c.canned.isNotEmpty)
                                      _compactToolButton(
                                        tooltip: '常用回复',
                                        icon: Icons.bolt_outlined,
                                        color: RelayTheme.amber,
                                        onPressed: () {
                                          MobileCannedBottomSheet.show(
                                            context: context,
                                            canned: c.canned,
                                            onSelect: (selected) {
                                              c.controller.text = selected;
                                              c.controller.selection =
                                                  TextSelection.collapsed(
                                                      offset: selected.length);
                                              c.onChanged(selected);
                                              setState(() {
                                                _emojiOpen = false;
                                                _voiceMode = false;
                                              });
                                              c.focusNode.requestFocus();
                                            },
                                          );
                                        },
                                      ),
                                    if (c.onOpenSearch != null)
                                      _compactToolButton(
                                        tooltip: '聊天记录',
                                        icon: Icons.search,
                                        color: mutedIcon,
                                        onPressed: () {
                                          setState(() {
                                            _emojiOpen = false;
                                            _voiceMode = false;
                                          });
                                          c.onOpenSearch!();
                                        },
                                      ),
                                    _compactToolButton(
                                      tooltip: _voiceMode ? '键盘' : '语音',
                                      icon: _voiceMode
                                          ? Icons.keyboard_outlined
                                          : Icons.mic_none_outlined,
                                      color: voiceEnabled
                                          ? (_voiceMode
                                              ? RelayTheme.indigo
                                              : mutedIcon)
                                          : s.outline,
                                      onPressed: voiceEnabled
                                          ? () {
                                              final next = !_voiceMode;
                                              if (next) {
                                                c.focusNode.unfocus();
                                                setState(() {
                                                  _voiceMode = true;
                                                  _emojiOpen = false;
                                                  _toolsOpen = false;
                                                });
                                              } else {
                                                setState(
                                                    () => _voiceMode = false);
                                                c.focusNode.requestFocus();
                                              }
                                            }
                                          : null,
                                    ),
                                    _compactToolButton(
                                      tooltip: _toolsOpen ? '收起工具抽屉' : '更多工具',
                                      icon: _toolsOpen
                                          ? Icons.cancel_rounded
                                          : Icons.add_circle_outline_rounded,
                                      color: _toolsOpen
                                          ? RelayTheme.indigo
                                          : mutedIcon,
                                      onPressed: () {
                                        HapticFeedback.lightImpact();
                                        c.focusNode.unfocus();
                                        setState(() {
                                          _toolsOpen = !_toolsOpen;
                                          if (_toolsOpen) {
                                            _emojiOpen = false;
                                            _voiceMode = false;
                                          }
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (c.noteMode)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(children: [
                          const Expanded(
                            child: Text(
                              '内部备注 · 仅团队可见',
                              style: TextStyle(
                                  fontSize: 12, color: RelayTheme.violet),
                            ),
                          ),
                          TextButton(
                            onPressed: () => c.onToggleNote(false),
                            child: const Text('取消'),
                          ),
                        ]),
                      ),
                    if (c.quote != null)
                      Row(children: [
                        const Icon(Icons.reply, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '回复 ${c.quote!.senderName}：${c.quote!.content}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        IconButton(
                          tooltip: '取消引用',
                          onPressed: c.onClearQuote,
                          icon: const Icon(Icons.close, size: 16),
                        ),
                      ]),
                    if (c.pending.isNotEmpty)
                      Wrap(spacing: 6, children: [
                        for (final a in c.pending)
                          InputChip(
                            label: Text(a.fileName),
                            onPressed: () => _openAttachmentPreview(
                              context,
                              a,
                              c.fileUrl(a.url),
                              [
                                for (final item in c.pending)
                                  if (item.isImage) c.fileUrl(item.url),
                              ],
                            ),
                            onDeleted: () => c.onRemovePending(a.id),
                          ),
                      ]),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: _voiceMode
                              ? VoiceHoldButton(
                                  enabled: voiceEnabled,
                                  onRecorded: c.onHoldVoice,
                                  onError: c.onVoiceError,
                                )
                              : Container(
                                  constraints:
                                      const BoxConstraints(minHeight: 40),
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? s.surfaceContainerLow
                                        : RelayTheme.canvasLight,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: dark
                                          ? s.outlineVariant
                                          : const Color(0xFFE2E7FF),
                                    ),
                                  ),
                                  child: TextField(
                                    controller: c.controller,
                                    focusNode: c.focusNode,
                                    minLines: 1,
                                    maxLines: 5,
                                    onChanged: c.onChanged,
                                    textInputAction: TextInputAction.newline,
                                    keyboardType: TextInputType.multiline,
                                    style: withWebEmojiFallback(const TextStyle(
                                        fontSize: 15, height: 1.5)),
                                    decoration: InputDecoration(
                                      hintText: c.noteMode
                                          ? '添加内部备注…'
                                          : c.lockPublicReply
                                              ? ((c.statusHint != null &&
                                                      c.statusHint!.isNotEmpty)
                                                  ? c.statusHint!
                                                  : '请先完成接待或转派')
                                              : c.visitorTyping
                                                  ? '对方正在输入…'
                                                  : supportsClipboardImagePaste
                                                      ? '输入消息…（$pasteShortcutLabel 可粘贴文件）'
                                                      : '输入消息…',
                                      isDense: true,
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding: const EdgeInsets.fromLTRB(
                                          12, 9, 12, 9),
                                    ),
                                  ),
                                ),
                        ),
                        if (!_voiceMode) ...[
                          const SizedBox(width: 8),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: c.controller,
                            builder: (context, value, _) {
                              final busy = c.sending || c.uploading;
                              final hasPayload = value.text.trim().isNotEmpty ||
                                  c.pending.isNotEmpty;
                              final canSend =
                                  !busy && !c.lockPublicReply && hasPayload;
                              return Tooltip(
                                message: c.noteMode ? '保存备注' : '发送',
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: canSend || busy
                                        ? RelayTheme.actionGradient
                                        : null,
                                    color: canSend || busy
                                        ? null
                                        : s.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      foregroundColor: Colors.white,
                                      disabledBackgroundColor:
                                          Colors.transparent,
                                      disabledForegroundColor: busy
                                          ? Colors.white
                                          : s.onSurfaceVariant,
                                      shadowColor: Colors.transparent,
                                      minimumSize: const Size(64, 40),
                                      visualDensity: VisualDensity.standard,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      shape: const StadiumBorder(),
                                    ),
                                    onPressed: canSend ? c.onSend : null,
                                    child: busy
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            c.noteMode ? '保存' : '发送',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_emojiOpen)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ComposerEmojiPanel(onPick: _insert),
              ),
            if (_toolsOpen)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _buildMobileToolDrawer(
                  context: context,
                  blocked: blocked,
                  voiceEnabled: voiceEnabled,
                  dark: dark,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 构建移动端底部彩色触控工具抽屉（4 列大触控网格）。
  ///
  /// 将高频附件、话术、检索、内部备注与语音切换收纳到彩色微立体图标网格中，
  /// 提升手机单手操作效率与反馈感。
  Widget _buildMobileToolDrawer({
    required BuildContext context,
    required bool blocked,
    required bool voiceEnabled,
    required bool dark,
  }) {
    final c = widget.composer;
    final scheme = Theme.of(context).colorScheme;
    final items = <(String, IconData, KeenChatIconPalette, VoidCallback?)>[
      (
        '相册图片',
        Icons.photo_library_rounded,
        KeenChatIconPalettes.overview,
        blocked
            ? null
            : () {
                setState(() => _toolsOpen = false);
                c.onPickImage();
              },
      ),
      (
        '现场拍照',
        Icons.photo_camera_rounded,
        KeenChatIconPalettes.ai,
        blocked
            ? null
            : () {
                setState(() => _toolsOpen = false);
                c.onPickCamera();
              },
      ),
      if (c.supportsFiles)
        (
          '发送文件',
          Icons.folder_rounded,
          KeenChatIconPalettes.groups,
          blocked
              ? null
              : () {
                  setState(() => _toolsOpen = false);
                  c.onPickFile();
                },
        ),
      if (c.canned.isNotEmpty)
        (
          '快捷话术',
          Icons.bolt_rounded,
          KeenChatIconPalettes.knowledge,
          () {
            setState(() => _toolsOpen = false);
            MobileCannedBottomSheet.show(
              context: context,
              canned: c.canned,
              onSelect: (selected) {
                c.controller.text = selected;
                c.controller.selection =
                    TextSelection.collapsed(offset: selected.length);
                c.onChanged(selected);
                c.focusNode.requestFocus();
              },
            );
          },
        ),
      if (c.onOpenSearch != null)
        (
          '聊天记录',
          Icons.search_rounded,
          KeenChatIconPalettes.analytics,
          () {
            setState(() => _toolsOpen = false);
            c.onOpenSearch!();
          },
        ),
      (
        c.noteMode ? '回复客户' : '内部备注',
        c.noteMode ? Icons.reply_rounded : Icons.sticky_note_2_rounded,
        KeenChatIconPalettes.warning,
        () {
          c.onToggleNote(!c.noteMode);
          setState(() => _toolsOpen = false);
          c.focusNode.requestFocus();
        },
      ),
      (
        '语音输入',
        Icons.mic_rounded,
        KeenChatIconPalettes.enterprise,
        voiceEnabled
            ? () {
                c.focusNode.unfocus();
                setState(() {
                  _toolsOpen = false;
                  _emojiOpen = false;
                  _voiceMode = true;
                });
              }
            : null,
      ),
      (
        '快捷表情',
        Icons.sentiment_satisfied_alt_rounded,
        KeenChatIconPalettes.inbox,
        () {
          c.focusNode.unfocus();
          setState(() {
            _toolsOpen = false;
            _voiceMode = false;
            _emojiOpen = true;
          });
        },
      ),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      decoration: BoxDecoration(
        color: dark ? scheme.surfaceContainerLow : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? scheme.outlineVariant : const Color(0xFFE7EAF6),
        ),
      ),
      child: GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 8,
        childAspectRatio: 0.95,
        children: [
          for (final item in items)
            InkWell(
              onTap: item.$4 == null
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      item.$4!();
                    },
              borderRadius: BorderRadius.circular(14),
              child: Opacity(
                opacity: item.$4 == null ? 0.42 : 1,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    KeenChatColorBadge(
                      icon: item.$2,
                      palette: item.$3,
                      size: 44,
                      iconSize: 22,
                      radius: 13,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The Enter-to-send intent, kept as its own type so the shortcut cannot be
/// confused with anything else in the action map.
class _SendIntent extends Intent {
  const _SendIntent();
}

/// Quick replies, filtered to the open conversation's inbox.
class _CannedMenu extends StatelessWidget {
  const _CannedMenu({required this.canned, required this.onPick});

  final List<CannedResponse> canned;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '常用回复',
      icon: const KeenChatVectorIcon(
        glyph: KeenChatGlyph.canned,
        color: RelayTheme.amber,
        size: 18,
      ),
      onSelected: onPick,
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        for (final entry in canned)
          PopupMenuItem<String>(
            value: entry.content,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    entry.title,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.content,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Pick a colleague to hand the conversation to.
class _TransferDialog extends StatefulWidget {
  const _TransferDialog({required this.workbench});

  final WorkbenchController workbench;

  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  final _note = TextEditingController();
  String? _agentId;

  @override
  void initState() {
    super.initState();
    if (widget.workbench.agents.isEmpty) {
      widget.workbench.loadAgents();
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String _presenceLabel(AgentSummary agent) {
    switch (agent.presence.toUpperCase()) {
      case 'ONLINE':
        return '在线';
      case 'BUSY':
        return '忙碌';
      case 'AWAY':
        return '离开';
      default:
        return '离线';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final assigning = widget.workbench.selected?.isUnassigned == true;
    final title = assigning ? '分配会话' : '转交会话';
    final lead = assigning
        ? '选择继续跟进的同事，并填写备注。对方将看到完整会话记录。'
        : '选择继续跟进的同事，并填写转交备注。对方将看到完整会话记录。';

    return Semantics(
      identifier: 'desk.transfer.dialog',
      label: '转交会话',
      namesRoute: true,
      scopesRoute: true,
      explicitChildNodes: true,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Material(
            color: Colors.white.withOpacity(0.96),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: scheme.outlineVariant.withOpacity(0.95)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 4,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFF5B8CFF),
                        Color(0xFF845EF7),
                        Color(0xFF12B886),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                  child: ListenableBuilder(
                    listenable: widget.workbench,
                    builder: (context, _) {
                      final current = widget.workbench.selected?.assigneeId;
                      final candidates = widget.workbench.agents
                          .where((agent) => agent.id != current)
                          .toList(growable: false);
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            lead,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.7,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            assigning ? '分配给' : '转交给',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (candidates.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                '没有可分配的客服，请先给团队成员分配此客服入口。',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 200),
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: candidates.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (context, index) {
                                  final agent = candidates[index];
                                  final selected = _agentId == agent.id;
                                  return Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () =>
                                          setState(() => _agentId = agent.id),
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 160),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 10),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: selected
                                                ? const Color(0xFFB8C9FF)
                                                : scheme.outlineVariant,
                                          ),
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: selected
                                                ? const [
                                                    Color(0xFFE8EFFF),
                                                    Color(0xFFE0E9FF),
                                                  ]
                                                : const [
                                                    Color(0xFFFFFFFF),
                                                    Color(0xFFF7F9FF),
                                                  ],
                                          ),
                                          boxShadow: selected
                                              ? [
                                                  BoxShadow(
                                                    color:
                                                        const Color(0xFF635BFF)
                                                            .withOpacity(0.08),
                                                    blurRadius: 18,
                                                    offset: const Offset(0, 8),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 32,
                                              height: 32,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: RelayTheme.avatarTray(
                                                    agent.id),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                initials(agent.displayName),
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: RelayTheme.avatarInk(
                                                      agent.id),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    agent.displayName,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '客服 · ${_presenceLabel(agent)} · 接待中 ${agent.openConversations}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: scheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (selected)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFEDF2FF),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                ),
                                                child: const Text(
                                                  '已选',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: Color(0xFF635BFF),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          const SizedBox(height: 14),
                          Text(
                            '转交备注',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Semantics(
                            identifier: 'desk.transfer.note',
                            label: '转交备注',
                            textField: true,
                            child: TextField(
                              key: const ValueKey('desk-transfer-note'),
                              controller: _note,
                              minLines: 2,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                hintText: '说明转交原因，便于同事接手（选填）',
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('取消'),
                              ),
                              const SizedBox(width: 8),
                              Builder(builder: (context) {
                                final canConfirm = _agentId != null;
                                final label =
                                    assigning ? '确认分配' : '确认转交';
                                return DecoratedBox(
                                  decoration: BoxDecoration(
                                    // 没选同事时不要留蓝底。禁用文字是浅灰，叠在渐变上会看不见。
                                    color: canConfirm
                                        ? RelayTheme.blueDeep
                                        : scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: canConfirm
                                        ? RelayTheme.popShadow()
                                        : null,
                                  ),
                                  child: FilledButton(
                                    key: const ValueKey(
                                        'desk-transfer-confirm'),
                                    onPressed: canConfirm
                                        ? () => Navigator.of(context).pop(
                                              (_agentId!, _note.text.trim()),
                                            )
                                        : null,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      disabledBackgroundColor:
                                          Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      foregroundColor: Colors.white,
                                      disabledForegroundColor:
                                          scheme.onSurface,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    child: Text(
                                      label,
                                      style: TextStyle(
                                        color: canConfirm
                                            ? Colors.white
                                            : scheme.onSurface,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Edit the conversation's tags. Free text is allowed: a tenant's vocabulary is
/// theirs, and the server deduplicates by name.
class _TagDialog extends StatefulWidget {
  const _TagDialog({required this.workbench});

  final WorkbenchController workbench;

  @override
  State<_TagDialog> createState() => _TagDialogState();
}

class _TagDialogState extends State<_TagDialog> {
  late TextEditingController _input;
  late List<String> _selected;

  @override
  void initState() {
    super.initState();
    _input = TextEditingController();
    _selected =
        List<String>.of(widget.workbench.selected?.tags ?? const <String>[]);
    if (widget.workbench.tags.isEmpty) {
      widget.workbench.loadTags();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _add(String value) {
    final name = value.trim();
    if (name.isEmpty || _selected.contains(name)) {
      return;
    }
    setState(() => _selected = <String>[..._selected, name]);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('会话标签'),
      content: SizedBox(
        width: 380,
        child: ListenableBuilder(
          listenable: widget.workbench,
          builder: (context, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: _input,
                  decoration: const InputDecoration(
                    labelText: '添加标签',
                    hintText: '输入后回车',
                    suffixIcon: Icon(Icons.add),
                  ),
                  onSubmitted: _add,
                ),
                const SizedBox(height: 12),
                if (_selected.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final tag in _selected)
                        Chip(
                          label: Text(tag),
                          onDeleted: () => setState(
                            () => _selected = _selected
                                .where((item) => item != tag)
                                .toList(growable: false),
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
                Text(
                  '已有标签',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final tag in widget.workbench.tags)
                      ActionChip(
                        label: Text('${tag.name} (${tag.conversations})'),
                        onPressed: () => _add(tag.name),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            widget.workbench.setTags(_selected);
            Navigator.of(context).pop();
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// A conversation bubble is capped at a fraction of the pane width rather than a
/// fixed number of pixels: on a wide desktop the thread should still read as a
/// conversation, and on a phone the cap must not exceed the screen.
const double _bubbleWidthFactor = 0.68;
