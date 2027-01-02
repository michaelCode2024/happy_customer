import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tongyu_agent_console/src/api/tongyu_api.dart';
import 'package:tongyu_agent_console/src/state/workbench_controller.dart';
import 'package:tongyu_agent_console/src/util/message_alert_stub.dart';
import 'package:tongyu_agent_console/src/util/push_bridge_stub.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tongyu/alerts');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    setMessageQuietUntil(null);
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('Android 未授权时不显示后台已开，手动关闭区别于退出账号', () async {
    final api = TongYuApi(server: 'https://example.invalid');
    addTearDown(api.close);
    var enabled = false;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'backgroundEnabled') return enabled;
      if (call.method == 'enableBackground') return '已开启';
      return null;
    });
    await enableBackgroundPush(api, automatic: true);
    expect(calls.first.arguments['automatic'], isTrue);
    rememberDeskAlerts();
    expect(deskAlertsGranted, isFalse);
    enabled = true;
    await enableBackgroundPush(api);
    expect(deskAlertsGranted, isTrue);
    await disableBackgroundPush(api);
    expect(deskAlertsGranted, isFalse);
    expect(calls.last.arguments['userDisabled'], isTrue);
    await disableBackgroundAlerts();
    expect(calls.last.arguments['userDisabled'], isFalse);
  });

  testWidgets('Android 免打扰期间收到新消息不弹卡片，恢复后只提示下一条', (tester) async {
    var sequence = 1;
    final api = TongYuApi(
      server: 'https://example.invalid',
      client: MockClient((req) async {
        final body = req.url.path.endsWith('/conversations')
            ? {
                'items': [
                  {
                    'id': 'c1',
                    'visitorName': '访客',
                    'assigneeId': 'a',
                    'lastSequence': sequence
                  }
                ]
              }
            : {
                'items': [
                  {
                    'id': 'm$sequence',
                    'conversationId': 'c1',
                    'sequence': sequence,
                    'senderType': 'VISITOR',
                    'content': '消息$sequence'
                  }
                ],
                'lastSequence': sequence
              };
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    );
    final controller =
        WorkbenchController(api: api, selfId: 'a', visitorAlert: (_, __) {});
    addTearDown(api.close);
    addTearDown(controller.dispose);
    await controller.refreshConversations();
    setMessageQuietUntil(DateTime.now().add(const Duration(minutes: 10)));
    sequence++;
    await controller.refreshConversations(silent: true);
    await tester.pump();
    expect(controller.noticeHub.isEmpty, isTrue);
    setMessageQuietUntil(null);
    sequence++;
    await controller.refreshConversations(silent: true);
    await tester.pump();
    expect(controller.noticeHub.items.single.id, 'm3');
  });
}
