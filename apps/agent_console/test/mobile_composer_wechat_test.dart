import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/theme.dart';
import 'package:tongyu_agent_console/src/ui/chat_panel.dart';
import 'package:tongyu_agent_console/src/util/attachment_picker.dart';

class _Picker implements AttachmentPicker {
  @override
  bool get supportsArbitraryFiles => true;
  @override
  Future<PickedAttachment?> pickImage() async => null;
  @override
  Future<PickedAttachment?> pickCamera() async => null;
  @override
  Future<PickedAttachment?> pickFile() async => null;
}

/// 手机输入栏按微信形态统一：左语音、中输入框、右「+」，有内容时「+」换成绿色「发送」。
/// 访客端（packages/widget）用同一组数值，这里锁住高度与底边，防止两端再次长歪。
void main() {
  Future<void> pumpPhone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final conversation = {
      'id': 'c1',
      'visitorId': 'v1',
      'visitorName': '微信栏验收',
      'status': 'OPEN',
      'assigneeId': 'a1',
      'acceptedAt': '2026-10-15T00:00:00Z'
    };
    final api = TongYuApi(
        server: 'http://localhost',
        client: MockClient((request) async {
          Object body = {'items': []};
          if (request.url.path.endsWith('/conversations')) {
            body = {
              'items': [conversation]
            };
          }
          if (request.url.path.endsWith('/c1')) {
            body = {'conversation': conversation};
          }
          if (request.url.path.endsWith('/messages')) {
            body = {
              'lastSequence': 1,
              'items': [
                {
                  'id': 'm1',
                  'conversationId': 'c1',
                  'sequence': 1,
                  'senderType': 'VISITOR',
                  'messageType': 'TEXT',
                  'content': '在吗'
                }
              ]
            };
          }
          return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
        }));
    final workbench = WorkbenchController(api: api, selfId: 'a1');
    await workbench.refreshConversations();
    await workbench.select('c1');
    await tester.pumpWidget(MaterialApp(
        theme: RelayTheme.light(),
        home: Scaffold(
            body: ChatPanel(
                workbench: workbench,
                picker: _Picker(),
                assistDraft: ValueNotifier(null),
                onOpenProfile: () {}))));
    await tester.pumpAndSettle();
    // 控制器会调度“送达回执”定时器，推进假时钟把它跑完，避免测试结束时仍有 pending timer。
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mobile-composer')), findsOneWidget);
  }

  /// 输入框外框：带 minHeight 40 的圆角输入容器。
  final inputBox = find.byWidgetPredicate((w) =>
      w is Container &&
      w.constraints != null &&
      w.constraints!.minHeight == 40);
  final sendButton =
      find.ancestor(of: find.text('发送'), matching: find.byType(FilledButton));

  testWidgets('空输入直接展示工具栏与常驻禁用发送按钮', (tester) async {
    await pumpPhone(tester);
    expect(find.byTooltip('表情'), findsOneWidget);
    expect(find.byTooltip('相册'), findsOneWidget);
    expect(find.byTooltip('语音'), findsOneWidget);
    expect(inputBox, findsOneWidget);
    expect(sendButton, findsOneWidget);
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNull);
  });

  testWidgets('输入内容后发送按钮启用并呈现主色渐变', (tester) async {
    await pumpPhone(tester);
    await tester.enterText(find.byType(TextField), '你好');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(sendButton).onPressed, isNotNull);
    final send = tester.getRect(sendButton);
    final box = tester.getRect(inputBox);
    expect(send.height, greaterThanOrEqualTo(40));
    expect(send.bottom, box.bottom);
    final chrome = tester.widget<DecoratedBox>(find
        .ancestor(of: find.text('发送'), matching: find.byType(DecoratedBox))
        .first);
    expect((chrome.decoration as BoxDecoration).gradient,
        RelayTheme.actionGradient);
  });

  testWidgets('点击表情图标直接展开表情面板并插入输入框', (tester) async {
    await pumpPhone(tester);
    await tester.tap(find.byTooltip('表情'));
    await tester.pumpAndSettle();
    expect(find.text('常用表情符号'), findsNothing);
    expect(find.text('😊 常用表情符号'), findsOneWidget);
    expect(find.text('😀'), findsAtLeastNWidgets(1));
    await tester.tap(find.text('😀').first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        contains('😀'));
  });

  testWidgets('点击顶部聊天记录图标直接唤起会话搜索栏', (tester) async {
    await pumpPhone(tester);
    expect(find.byTooltip('聊天记录'), findsOneWidget);
    await tester.tap(find.byTooltip('聊天记录'));
    await tester.pumpAndSettle();
    expect(find.text('搜索本会话的消息'), findsOneWidget);
    expect(find.byTooltip('关闭搜索'), findsOneWidget);
  });

  testWidgets('语音模式切换为按住说话并隐藏发送按钮', (tester) async {
    await pumpPhone(tester);
    await tester.tap(find.byTooltip('语音'));
    await tester.pumpAndSettle();
    expect(find.text('按住 说话'), findsOneWidget);
    expect(find.byTooltip('键盘'), findsOneWidget);
    expect(find.text('发送'), findsNothing);
  });
}
