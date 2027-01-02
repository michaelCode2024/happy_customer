import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tongyu_agent_console/src/ui/browser_back_page_route.dart';
import 'package:tongyu_agent_console/src/util/browser_history.dart';

void main() {
  test('非 Web 的 History 门闸可安全调用且不影响监听', () async {
    final gate = BrowserHistoryGate();
    var hits = 0;
    final sub = gate.listen(() {
      hits++;
      return true;
    });
    gate.push('conversation/c1');
    gate.syncAfterLocalPop();
    gate.drain();
    await Future<void>.delayed(Duration.zero);
    expect(hits, 0);
    await sub.cancel();
  });

  testWidgets('浏览器回退瞬时卸掉当前页，不播第二段转场', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      home: const Text('home'),
    ));
    key.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('child')),
    );
    await tester.pumpAndSettle();
    expect(find.text('child'), findsOneWidget);

    final popped = await popNavigatorWithoutTransition(key.currentState!);
    await tester.pump();

    expect(popped, isTrue);
    expect(find.text('home'), findsOneWidget);
    expect(find.text('child', skipOffstage: false), findsNothing);
  });

  testWidgets('浏览器专用路由回退也只卸一层', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      home: const Text('home'),
    ));
    final route = BrowserBackPageRoute<void>(
      builder: (_) => const Text('child'),
    );
    key.currentState!.push(route);
    await tester.pumpAndSettle();

    route.popFromBrowser();
    await tester.pump();
    await tester.pump();

    expect(find.text('home'), findsOneWidget);
    expect(find.text('child', skipOffstage: false), findsNothing);
  });
  for (final custom in [false, true]) {
    testWidgets('禁止返回时保留当前页面和动画 custom=$custom', (tester) async {
      final key = GlobalKey<NavigatorState>();
      final allow = ValueNotifier(false);
      addTearDown(allow.dispose);
      await tester.pumpWidget(MaterialApp(
        navigatorKey: key,
        home: const Text('home'),
      ));
      Widget page(BuildContext context) => ValueListenableBuilder<bool>(
            valueListenable: allow,
            builder: (_, canPop, child) => PopScope<void>(
              canPop: canPop,
              child: const Text('guarded'),
            ),
          );
      final route = custom
          ? BrowserBackPageRoute<void>(builder: page)
          : MaterialPageRoute<void>(builder: page);
      final navigator = key.currentState!;
      navigator.push(route);
      await tester.pumpAndSettle();
      final originalDuration = route.reverseTransitionDuration;
      await popNavigatorWithoutTransition(navigator);
      await tester.pumpAndSettle();
      expect(route.isCurrent, isTrue);
      expect(route.animation!.isCompleted, isTrue);
      expect(route.reverseTransitionDuration, originalDuration);
      expect(find.text('guarded'), findsOneWidget);
      allow.value = true;
      await tester.pump();
      expect(await popNavigatorWithoutTransition(navigator), isTrue);
      await tester.pump();
      expect(find.text('guarded', skipOffstage: false), findsNothing);
      expect(await popNavigatorWithoutTransition(navigator), isFalse);
    });
  }

  testWidgets('浏览器返回优先关闭页内历史，再返回上级页面', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: key,
      home: const Text('home'),
    ));
    final route = MaterialPageRoute<void>(builder: (_) => const Text('child'));
    final navigator = key.currentState!;
    navigator.push(route);
    await tester.pumpAndSettle();
    var removed = false;
    route.addLocalHistoryEntry(
        LocalHistoryEntry(onRemove: () => removed = true));
    await popNavigatorWithoutTransition(navigator);
    await tester.pumpAndSettle();
    expect(removed, isTrue);
    expect(route.isCurrent, isTrue);
    expect(route.animation!.isCompleted, isTrue);
    await popNavigatorWithoutTransition(navigator);
    await tester.pump();
    expect(find.text('child', skipOffstage: false), findsNothing);
  });
}
