import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reel_counter/intro.dart';
import 'package:reel_counter/main.dart';

// Samples the pose across the whole animation.
List<MascotPose> _poses() =>
    [for (var i = 0; i <= 200; i++) mascotPoseAt(i / 200)];

void expectNeutral(MascotPose p) {
  expect(p.hop, closeTo(0, 1e-9));
  expect(p.squash, closeTo(0, 1e-9));
  expect(p.leftAntenna, closeTo(0, 1e-9));
  expect(p.rightAntenna, closeTo(0, 1e-9));
  expect(p.eyeOpen, closeTo(1, 1e-9));
}

void main() {
  group('mascotPoseAt', () {
    test('starts exactly in the logo pose, so the splash hands off without a jump',
        () {
      expectNeutral(mascotPoseAt(0));
    });

    test('ends at rest, so the fade into the app has no snap', () {
      expectNeutral(mascotPoseAt(1));
    });

    test('hops off the ground part way through', () {
      final highest = _poses().map((p) => p.hop).reduce((a, b) => a < b ? a : b);
      expect(highest, lessThan(-20)); // negative = up, in logo units (512 wide)
    });

    test('blinks: the eyes nearly close once', () {
      final mostClosed =
          _poses().map((p) => p.eyeOpen).reduce((a, b) => a < b ? a : b);
      expect(mostClosed, lessThan(0.2));
    });

    test('wiggles both antennae', () {
      double peak(double Function(MascotPose) f) =>
          _poses().map((p) => f(p).abs()).reduce((a, b) => a > b ? a : b);
      expect(peak((p) => p.leftAntenna), greaterThan(0.1));
      expect(peak((p) => p.rightAntenna), greaterThan(0.1));
    });
  });

  group('IntroScreen', () {
    Future<List<int>> pumpIntro(WidgetTester tester) async {
      final calls = <int>[];
      await tester.pumpWidget(
        MaterialApp(home: IntroScreen(onDone: () => calls.add(1))),
      );
      return calls;
    }

    testWidgets('calls onDone once when the animation finishes', (tester) async {
      final calls = await pumpIntro(tester);
      await tester.pump(introDuration - const Duration(milliseconds: 50));
      expect(calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, hasLength(1));
      await tester.pump(const Duration(seconds: 2));
      expect(calls, hasLength(1));
    });

    testWidgets('shows the app name', (tester) async {
      await pumpIntro(tester);
      await tester.pump(introDuration);
      expect(find.text('Reelpoka'), findsOneWidget);
    });

    testWidgets('the background is black', (tester) async {
      await pumpIntro(tester);
      final page = tester.widget<Material>(find
          .descendant(
              of: find.byType(IntroScreen), matching: find.byType(Material))
          .first);
      expect(page.color, const Color(0xFF000000));
    });

    testWidgets('the app name is drawn without the yellow debug underline',
        (tester) async {
      await pumpIntro(tester);
      final name = tester.widget<RichText>(find.descendant(
        of: find.byType(IntroScreen),
        matching: find.byType(RichText),
      ));
      expect(name.text.style?.decoration, isNot(TextDecoration.underline));
    });

    testWidgets('a tap skips it, and onDone still fires only once', (tester) async {
      final calls = await pumpIntro(tester);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byType(IntroScreen));
      expect(calls, hasLength(1));
      await tester.pump(introDuration);
      expect(calls, hasLength(1));
    });

    testWidgets('skips straight away when the phone has animations turned off',
        (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      final calls = await pumpIntro(tester);
      await tester.pump();
      expect(calls, hasLength(1));
    });
  });

  testWidgets('the app opens on the intro, then shows the login screen',
      (tester) async {
    // The app asks Android for the saved theme; answer "nothing saved".
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('reel_counter/native'),
      (call) async => null,
    );

    await tester.pumpWidget(const ReelCounterApp());
    expect(find.byType(IntroScreen), findsOneWidget);
    expect(find.text('Welcome back.'), findsNothing);

    await tester.pump(introDuration + const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.byType(IntroScreen), findsNothing);
    expect(find.text('Welcome back.'), findsOneWidget);
  });
}
