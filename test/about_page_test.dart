import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reel_counter/about_page.dart';

const _channel = MethodChannel('reel_counter/native');

void main() {
  late List<MethodCall> calls;
  late bool canOpen;
  String? copied;

  Future<void> openAbout(WidgetTester tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'getVersion':
          return '1.0.0';
        case 'openUrl':
          return canOpen;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(_channel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(const MaterialApp(home: AboutPage()));
    await tester.pumpAndSettle();
  }

  List<Object?> opened() => [
        for (final c in calls)
          if (c.method == 'openUrl') (c.arguments as Map)['url'],
      ];

  Future<void> tapRow(WidgetTester tester, String title,
      {bool hold = false}) async {
    final row = find.widgetWithText(ListTile, title);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    hold ? await tester.longPress(row) : await tester.tap(row);
    await tester.pumpAndSettle();
  }

  setUp(() {
    calls = [];
    canOpen = true;
    copied = null;
  });

  testWidgets('shows which version is installed', (tester) async {
    await openAbout(tester);
    expect(find.text('Version 1.0.0'), findsOneWidget);
  });

  testWidgets('tapping GitHub opens the profile', (tester) async {
    await openAbout(tester);
    await tapRow(tester, 'GitHub');
    expect(opened(), ['https://github.com/Faheem299']);
    expect(copied, isNull);
  });

  testWidgets('tapping Email starts an email', (tester) async {
    await openAbout(tester);
    await tapRow(tester, 'Email');
    expect(opened(), ['mailto:fayazfaheem01@gmail.com']);
  });

  testWidgets('holding a row copies it instead', (tester) async {
    await openAbout(tester);
    await tapRow(tester, 'LinkedIn', hold: true);
    expect(opened(), isEmpty);
    expect(copied, 'linkedin.com/in/faheemfayazahammad/');
    expect(find.text('LinkedIn copied'), findsOneWidget);
  });

  testWidgets('copies the link when no app can open it', (tester) async {
    canOpen = false;
    await openAbout(tester);
    await tapRow(tester, 'GitHub');
    expect(copied, 'github.com/Faheem299');
    expect(find.text('No app to open it. GitHub copied.'), findsOneWidget);
  });
}
