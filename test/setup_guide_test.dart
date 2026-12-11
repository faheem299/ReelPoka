import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reel_counter/setup_guide.dart';

const _channel = MethodChannel('reel_counter/native');

/// Answers the guide's questions the way the Android side would.
class FakePhone {
  String brand = 'Google';
  bool mayBeRestricted = false;
  bool switchOn = false;
  final calls = <String>[];

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    switch (call.method) {
      case 'getSetupInfo':
        return {'brand': brand, 'sdk': 34, 'mayBeRestricted': mayBeRestricted};
      case 'isServiceEnabled':
        return switchOn;
    }
    return null;
  }
}

/// What Android tells Flutter when the app goes to the background or returns.
Future<void> lifecycle(WidgetTester tester, AppLifecycleState state) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.lifecycle.name,
      SystemChannels.lifecycle.codec.encodeMessage(state.toString()),
      (_) {},
    );

void main() {
  late FakePhone phone;

  setUp(() => phone = FakePhone());

  /// Opens the guide from a button, like the home page does. Returns what
  /// the guide closed with (null while it's open).
  Future<List<bool?>> openGuide(WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, phone.handle);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null));
    final results = <bool?>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(await Navigator.push<bool>(
              context,
              MaterialPageRoute(builder: (_) => const SetupGuidePage()))),
          child: const Text('Turn on'),
        ),
      ),
    ));
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    return results;
  }

  /// Whether the "Open app info" button can be pressed.
  bool appInfoEnabled(WidgetTester tester) => tester
      .widget<ButtonStyleButton>(find.ancestor(
        of: find.text('Open app info'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ))
      .enabled;

  testWidgets('shows the steps, and the button opens the switch',
      (tester) async {
    await openGuide(tester);
    expect(find.text('Open the switch'), findsOneWidget);
    expect(find.text('Turn on Reelpoka'), findsOneWidget);
    expect(find.text('Come back here'), findsOneWidget);
    expect(find.text('Counting is off for now'), findsOneWidget);

    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(phone.calls, contains('openAccessibilitySettings'));
  });

  testWidgets('tells people where their phone lists the app', (tester) async {
    phone.brand = 'samsung';
    await openGuide(tester);
    expect(find.textContaining('under Installed apps'), findsOneWidget);
  });

  test('names the right list for each brand', () {
    expect(accessibilityListName('samsung'), 'Installed apps');
    expect(accessibilityListName('Xiaomi'), 'Downloaded apps');
    expect(accessibilityListName('Google'), 'Downloaded apps');
    expect(accessibilityListName('vivo'), 'Downloaded apps or Installed apps');
    expect(accessibilityListName(''), 'Downloaded apps or Installed apps');
  });

  testWidgets('no restricted-settings help where it cannot apply',
      (tester) async {
    await openGuide(tester);
    expect(find.textContaining('Restricted setting'), findsNothing);
    expect(find.text('Open app info'), findsNothing);
  });

  testWidgets('installed from a file: try the switch first, then unblock it',
      (tester) async {
    phone.mayBeRestricted = true;
    await openGuide(tester);

    // Android only offers "Allow restricted settings" in App info after the
    // switch has been tried once, so trying it has to come first.
    final tryIt = find.text('Try the switch');
    final unblock = find.text('Unblock it');
    expect(tryIt, findsOneWidget);
    expect(unblock, findsOneWidget);
    expect(tester.getTopLeft(tryIt).dy, lessThan(tester.getTopLeft(unblock).dy));

    // App info opened before that has no ⋮ option, so its button waits.
    expect(appInfoEnabled(tester), isFalse);
    expect(find.text('Do step 1 first'), findsOneWidget);

    await tester.ensureVisible(find.text('Open settings').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings').first);
    await tester.pump();
    expect(phone.calls, contains('openAccessibilitySettings'));

    expect(appInfoEnabled(tester), isTrue);
    expect(find.text('Do step 1 first'), findsNothing);
    await tester.ensureVisible(find.text('Open app info'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open app info'));
    await tester.pump();
    expect(phone.calls, contains('openAppInfo'));
  });

  testWidgets('installed from a file: names the way through Settings too',
      (tester) async {
    phone.mayBeRestricted = true;
    await openGuide(tester);
    // Some phones' App info, opened from an app, may still lack ⋮.
    expect(find.textContaining('Settings → Apps → Reelpoka'), findsOneWidget);
  });

  testWidgets('notices the switch going on by itself, then closes with true',
      (tester) async {
    final results = await openGuide(tester);
    expect(find.text("You're all set"), findsNothing);

    phone.switchOn = true; // turned on in Settings
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text("You're all set"), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(results, [true]);
  });

  testWidgets('checks straight away when coming back from Settings',
      (tester) async {
    await openGuide(tester);
    phone.switchOn = true;
    phone.calls.clear();

    await lifecycle(tester, AppLifecycleState.paused); // off in Settings
    await lifecycle(tester, AppLifecycleState.resumed); // back
    await tester.pumpAndSettle();
    expect(phone.calls, contains('isServiceEnabled'));
    expect(find.text("You're all set"), findsOneWidget);
  });

  testWidgets('already on: says so right away', (tester) async {
    phone.switchOn = true;
    await openGuide(tester);
    expect(find.text("You're all set"), findsOneWidget);
  });
}
